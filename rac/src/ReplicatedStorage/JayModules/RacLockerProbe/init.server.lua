-- RacLockerProbe (WOR-29): temporary read-only Play-time QA probe for the two volleyball locker rooms.
-- Studio only. Runs once, 30 s after ReplicatedStorage attribute RacGameStarted turns true.
-- Creates no instances and changes no properties. Prints only issues:
--   RACLOCKERQA|<CATEGORY>|<fullName>|pos|size|detail      (max 40 lines per category)
--   RACLOCKERQA|SUMMARY|float=|clip=|overlap=|dup=|neon=|light=|block=|scanned=|ms=   (full totals)

local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

if not RunService:IsStudio() then
	return
end

-- Off: read-only locker QA scan. Nothing in the game reads RACLOCKERQA.
if true then
	return
end

-------------------------------------------------------------------- config
local DELAY_AFTER_START = 30
local CAP = 40

-- Room volumes (from the GameAdditions locker models: floors X -22.78..-11.50 and -11.09..-0.31,
-- Z 3.73..33.03; floor top Y 0.09, ceiling Y 8.42) plus the entry lobby X -12.85..-6.57, Z 28.0..33.6.
local FLOOR_Y = 0.09
local ROOMS = {
	{ name = "mens", x0 = -23.0, x1 = -11.3, z0 = 3.5, z1 = 28.2 },
	{ name = "womens", x0 = -11.2, x1 = -0.05, z0 = 3.5, z1 = 28.2 },
	{ name = "lobby", x0 = -13.3, x1 = -6.1, z0 = 28.0, z1 = 33.7 },
	{ name = "mensN", x0 = -23.0, x1 = -13.3, z0 = 28.2, z1 = 33.3 },
	{ name = "womensN", x0 = -6.1, x1 = -0.05, z0 = 28.2, z1 = 33.3 },
}
local BOX_Y0, BOX_Y1 = -1.5, 9.2

-- Walkway polylines (XZ), corridor 3 wide (1.5 each side), band 2..6 studs above the floor.
local AISLES = {
	{ name = "mens", pts = { { -17.12, 5.0 }, { -17.12, 26.5 }, { -13.05, 30.25 }, { -9.71, 31.6 } } },
	{ name = "womens", pts = { { -5.66, 5.0 }, { -5.66, 26.5 }, { -6.37, 30.25 }, { -9.71, 31.6 } } },
	{ name = "entrance", pts = { { -9.71, 31.0 }, { -9.71, 34.3 } } },
}
local AISLE_HALF_W = 1.5
local AISLE_Y0, AISLE_Y1 = FLOOR_Y + 2.0, FLOOR_Y + 6.0

local FLOAT_GAP = 0.3
local WALL_TOUCH = 0.1
local CLIP_DEPTH = 0.15
local OVERLAP_FRAC = 0.15
local DUP_EPS = 0.01

-------------------------------------------------------------------- small helpers
local function fmtV(v: Vector3): string
	return string.format("%.2f,%.2f,%.2f", v.X, v.Y, v.Z)
end

local function ownerOf(inst: Instance): string
	local cur: Instance? = inst
	local top: Instance? = nil
	while cur and cur.Parent and not cur.Parent:IsA("Workspace") and cur.Parent ~= game do
		cur = cur.Parent
	end
	top = cur
	local n = top and top.Name or "?"
	if inst:FindFirstAncestor("RacDetails") or n == "RacDetails" then
		return "RacDetails(worker 2)"
	end
	return n
end

local function inCharacter(inst: Instance): boolean
	local cur: Instance? = inst
	while cur and cur ~= Workspace do
		if cur:IsA("Model") and (cur :: Model):FindFirstChildOfClass("Humanoid") then
			return true
		end
		cur = cur.Parent
	end
	return false
end

-- Oriented box record
type Box = {
	p: BasePart,
	cf: CFrame,
	size: Vector3,
	half: Vector3,
	min: Vector3,
	max: Vector3,
	visible: boolean,
	wall: boolean,
	room: string,
}

local function worldAABB(cf: CFrame, size: Vector3): (Vector3, Vector3)
	local r, u, l = cf.RightVector, cf.UpVector, cf.LookVector
	local hx, hy, hz = size.X / 2, size.Y / 2, size.Z / 2
	local ex = math.abs(r.X) * hx + math.abs(u.X) * hy + math.abs(l.X) * hz
	local ey = math.abs(r.Y) * hx + math.abs(u.Y) * hy + math.abs(l.Y) * hz
	local ez = math.abs(r.Z) * hx + math.abs(u.Z) * hy + math.abs(l.Z) * hz
	local c = cf.Position
	return Vector3.new(c.X - ex, c.Y - ey, c.Z - ez), Vector3.new(c.X + ex, c.Y + ey, c.Z + ez)
end

local function shapeOf(p: BasePart): string
	if p:IsA("Part") then
		return tostring((p :: Part).Shape)
	elseif p:IsA("WedgePart") then
		return "Wedge"
	elseif p:IsA("CornerWedgePart") then
		return "CornerWedge"
	elseif p:IsA("MeshPart") then
		local id = (p :: MeshPart).MeshId
		return "Mesh:" .. (if id ~= "" then id else p.Name)
	elseif p:IsA("UnionOperation") then
		return "Union"
	end
	return p.ClassName
end

-- point inside oriented box (with optional margin)
local function insideOBB(b: Box, pt: Vector3, margin: number): boolean
	local lp = b.cf:PointToObjectSpace(pt)
	return math.abs(lp.X) <= b.half.X + margin and math.abs(lp.Y) <= b.half.Y + margin and math.abs(lp.Z) <= b.half.Z + margin
end

local function aabbOverlap(a: Box, b: Box, m: number): boolean
	return a.min.X - m <= b.max.X and b.min.X - m <= a.max.X
		and a.min.Y - m <= b.max.Y and b.min.Y - m <= a.max.Y
		and a.min.Z - m <= b.max.Z and b.min.Z - m <= a.max.Z
end

-- SAT overlap test between two oriented boxes, with margin m added to both (touch within m)
local function obbOverlap(a: Box, b: Box, m: number): boolean
	if not aabbOverlap(a, b, m) then
		return false
	end
	local ax = { a.cf.RightVector, a.cf.UpVector, a.cf.LookVector }
	local bx = { b.cf.RightVector, b.cf.UpVector, b.cf.LookVector }
	local ah = { a.half.X + m, a.half.Y + m, a.half.Z + m }
	local bh = { b.half.X + m, b.half.Y + m, b.half.Z + m }
	local d = b.cf.Position - a.cf.Position
	local axes = {}
	for i = 1, 3 do
		table.insert(axes, ax[i])
		table.insert(axes, bx[i])
	end
	for i = 1, 3 do
		for j = 1, 3 do
			local c = ax[i]:Cross(bx[j])
			if c.Magnitude > 1e-4 then
				table.insert(axes, c.Unit)
			end
		end
	end
	for _, L in ipairs(axes) do
		local ra = 0
		for i = 1, 3 do
			ra += ah[i] * math.abs(ax[i]:Dot(L))
		end
		local rb = 0
		for j = 1, 3 do
			rb += bh[j] * math.abs(bx[j]:Dot(L))
		end
		if math.abs(d:Dot(L)) > ra + rb then
			return false
		end
	end
	return true
end

-- fraction of the smaller box's volume that lies inside the other (grid sampling)
local function overlapFraction(a: Box, b: Box): number
	local va = a.size.X * a.size.Y * a.size.Z
	local vb = b.size.X * b.size.Y * b.size.Z
	local s, o = a, b
	if vb < va then
		s, o = b, a
	end
	local N = 8
	local inside = 0
	local total = 0
	for i = 1, N do
		for j = 1, N do
			for k = 1, N do
				local lp = Vector3.new(
					((i - 0.5) / N - 0.5) * s.size.X,
					((j - 0.5) / N - 0.5) * s.size.Y,
					((k - 0.5) / N - 0.5) * s.size.Z
				)
				total += 1
				if insideOBB(o, s.cf:PointToWorldSpace(lp), 0) then
					inside += 1
				end
			end
		end
	end
	return inside / total
end

-- penetration depth estimate: how deep the prop reaches past the wall's near face, along the wall's thin axis
local function clipDepth(prop: Box, wall: Box): number
	-- thin axis of wall in its local frame
	local axes = { wall.cf.RightVector, wall.cf.UpVector, wall.cf.LookVector }
	local halves = { wall.half.X, wall.half.Y, wall.half.Z }
	local t = 1
	for i = 2, 3 do
		if halves[i] < halves[t] then
			t = i
		end
	end
	local n = axes[t]
	-- prop extent along n
	local pax = { prop.cf.RightVector, prop.cf.UpVector, prop.cf.LookVector }
	local ph = { prop.half.X, prop.half.Y, prop.half.Z }
	local ext = 0
	for i = 1, 3 do
			ext += ph[i] * math.abs(pax[i]:Dot(n))
	end
	local d = (prop.cf.Position - wall.cf.Position):Dot(n)
	local side = if d >= 0 then 1 else -1
	-- distance from prop's near edge (side facing away) ... penetration = how far the prop crosses into the wall slab
	local nearEdge = side * d - ext -- signed: prop edge closest to wall centre, measured from wall centre toward prop side
	local depth = halves[t] - nearEdge
	-- also limited by how far the prop extends past the far face
	local farEdge = side * d + ext
	local through = farEdge + halves[t]
	depth = math.min(depth, through)
	return depth
end

local function isDescendantOfEither(a: Instance, b: Instance): boolean
	return a:IsDescendantOf(b) or b:IsDescendantOf(a)
end

local function sameModelPair(a: Instance, b: Instance): boolean
	-- parent/child pairs inside the same model
	if a.Parent == b or b.Parent == a then
		return true
	end
	return false
end

local function isWallLike(p: BasePart, mn: Vector3, mx: Vector3): boolean
	if p:FindFirstAncestor("_Collision") then
		return true
	end
	local n = string.lower(p.Name)
	if string.find(n, "wall", 1, true) or string.find(n, "liner", 1, true) or string.find(n, "jamb", 1, true) then
		return true
	end
	local sx, sy, sz = mx.X - mn.X, mx.Y - mn.Y, mx.Z - mn.Z
	if sy >= 6 and math.min(sx, sz) <= 1.0 and math.max(sx, sz) >= 3 then
		return true
	end
	return false
end

-------------------------------------------------------------------- collection
local function collect(): ({ Box }, number)
	local seen: { [BasePart]: boolean } = {}
	local boxes: { Box } = {}
	local scanned = 0
	local params: OverlapParams? = nil
	pcall(function()
		params = OverlapParams.new()
		if params then
			params.RespectCanCollide = false
		end
	end)
	for _, r in ipairs(ROOMS) do
		local c = Vector3.new((r.x0 + r.x1) / 2, (BOX_Y0 + BOX_Y1) / 2, (r.z0 + r.z1) / 2)
		local s = Vector3.new(r.x1 - r.x0, BOX_Y1 - BOX_Y0, r.z1 - r.z0)
		for _, p in ipairs(Workspace:GetPartBoundsInBox(CFrame.new(c), s, params :: any)) do
			if not seen[p] and not p:IsA("Terrain") and p ~= Workspace.Terrain then
				seen[p] = true
				scanned += 1
				local hasLight = false
				for _, ch in ipairs(p:GetChildren()) do
					if ch:IsA("Light") then
						hasLight = true
						break
					end
				end
				local neon = p.Material == Enum.Material.Neon
				local helper = p.Transparency >= 1 and not p.CanCollide
				if not inCharacter(p) and not (helper and not neon and not hasLight) then
					local mn, mx = worldAABB(p.CFrame, p.Size)
					table.insert(boxes, {
						p = p,
						cf = p.CFrame,
						size = p.Size,
						half = p.Size / 2,
						min = mn,
						max = mx,
						visible = p.Transparency < 1,
						wall = isWallLike(p, mn, mx),
						room = r.name,
					})
				end
			end
		end
	end
	return boxes, scanned
end

-------------------------------------------------------------------- analysis (pure over Box list)
local function analyze(boxes: { Box })
	local issues: { [string]: { string } } = { FLOAT = {}, CLIP = {}, OVERLAP = {}, DUP = {}, NEON = {}, LIGHT = {}, BLOCK = {} }
	local function add(cat: string, inst: Instance, pos: Vector3, size: Vector3?, detail: string)
		table.insert(issues[cat], string.format("RACLOCKERQA|%s|%s|%s|%s|%s|owner=%s", cat, inst:GetFullName(), fmtV(pos),
			if size then fmtV(size) else "-", detail, ownerOf(inst)))
	end

	local visible: { Box } = {}
	for _, b in ipairs(boxes) do
		if b.visible then
			table.insert(visible, b)
		end
	end

	-- NEON + LIGHT
	for _, b in ipairs(boxes) do
		if b.visible and b.p.Material == Enum.Material.Neon then
			add("NEON", b.p, b.cf.Position, b.size, "material=Neon transp=" .. string.format("%.2f", b.p.Transparency))
		end
		for _, ch in ipairs(b.p:GetDescendants()) do
			if ch:IsA("Light") and (ch :: Light).Enabled then
				add("LIGHT", ch, b.cf.Position, b.size, ch.ClassName .. " on " .. b.p.Name)
			end
		end
	end
	-- lights parented to non-part containers inside the rooms
	for _, r in ipairs(ROOMS) do
		local _ = r
	end

	-- DUP
	local dupSeen: { [string]: Box } = {}
	for _, b in ipairs(visible) do
		local c = b.cf.Position
		local key = string.format("%.2f|%.2f|%.2f|%.2f|%.2f|%.2f|%s", c.X, c.Y, c.Z, b.size.X, b.size.Y, b.size.Z, shapeOf(b.p))
		-- exact bucket plus neighbour check for boundary cases
		local match: Box? = nil
		for _, o in ipairs(visible) do
			if o ~= b and (o.cf.Position - c).Magnitude <= DUP_EPS * 1.7321 + 1e-6 then
				if math.abs(o.cf.Position.X - c.X) <= DUP_EPS and math.abs(o.cf.Position.Y - c.Y) <= DUP_EPS and math.abs(o.cf.Position.Z - c.Z) <= DUP_EPS
					and math.abs(o.size.X - b.size.X) <= DUP_EPS and math.abs(o.size.Y - b.size.Y) <= DUP_EPS and math.abs(o.size.Z - b.size.Z) <= DUP_EPS
					and shapeOf(o.p) == shapeOf(b.p) then
					match = o
					break
				end
			end
		end
		if match then
			local ka, kb = b.p:GetFullName(), match.p:GetFullName()
			local pk = if ka < kb then ka .. "#" .. kb else kb .. "#" .. ka
			if not dupSeen[pk] then
				dupSeen[pk] = b
				add("DUP", b.p, c, b.size, "same as " .. match.p:GetFullName())
			end
		end
		local _ = key
	end

	-- FLOAT
	for _, b in ipairs(visible) do
		local bottom = b.min.Y
		local supported = false
		local why = ""
		-- resting on / near the floor
		if bottom <= FLOOR_Y + FLOAT_GAP and bottom >= FLOOR_Y - 1.5 then
			supported = true
		end
		-- large structural slabs (floors, ceilings) are not props
		local sx, sz = b.max.X - b.min.X, b.max.Z - b.min.Z
		if sx * sz > 40 and (b.max.Y - b.min.Y) <= 1.6 then
			supported = true
		end
		if b.wall then
			supported = true
		end
		if not supported then
			-- underside sample points (world), rays straight down up to FLOAT_GAP
			local pts = {}
			local hxu, hzu = b.size.X * 0.4, b.size.Z * 0.4
			for _, ox in ipairs({ 0, -hxu, hxu }) do
				for _, oz in ipairs({ 0, -hzu, hzu }) do
					local wp = b.cf:PointToWorldSpace(Vector3.new(ox, -b.half.Y, oz))
					table.insert(pts, wp)
				end
			end
			for _, o in ipairs(visible) do
				if o ~= b and not supported then
					-- supporter below: its top within FLOAT_GAP under our bottom, footprint overlap
					if o.max.Y >= bottom - FLOAT_GAP and o.min.Y < bottom + 0.05
						and o.max.X > b.min.X + 0.02 and o.min.X < b.max.X - 0.02
						and o.max.Z > b.min.Z + 0.02 and o.min.Z < b.max.Z - 0.02 then
						for _, wp in ipairs(pts) do
							for _, dy in ipairs({ 0.02, 0.1, 0.2, FLOAT_GAP }) do
								local q = Vector3.new(wp.X, wp.Y - dy, wp.Z)
								if insideOBB(o, q, 0.02) or (dy == FLOAT_GAP and false) then
									supported = true
									break
								end
							end
							if supported then
								break
							end
						end
						if not supported and o.max.Y >= bottom - 0.05 and obbOverlap(b, o, 0.02) then
							-- touching/overlapping supporter directly beneath
							if o.cf.Position.Y < b.cf.Position.Y then
								supported = true
							end
						end
					end
					-- wall-mounted or ceiling-mounted or attached: touching another part within WALL_TOUCH
					if not supported and aabbOverlap(b, o, WALL_TOUCH) and obbOverlap(b, o, WALL_TOUCH) then
						if o.wall or o.cf.Position.Y > b.cf.Position.Y or isDescendantOfEither(b.p, o.p)
							or (b.p.Parent ~= nil and b.p.Parent == o.p.Parent and b.p.Parent ~= Workspace) then
							supported = true
							why = "mounted"
						end
					end
				end
			end
		end
		if not supported then
			add("FLOAT", b.p, b.cf.Position, b.size, string.format("bottom Y %.2f, no support within %.1f below", bottom, FLOAT_GAP))
		end
		local _ = why
	end

	-- CLIP
	for _, b in ipairs(visible) do
		if not b.wall then
			for _, w in ipairs(boxes) do
				if w ~= b and w.wall and (w.visible or w.p:FindFirstAncestor("_Collision")) then
					if not isDescendantOfEither(b.p, w.p) and aabbOverlap(b, w, -0.01) and obbOverlap(b, w, -0.01) then
						local depth = clipDepth(b, w)
						local thin = math.min(b.size.X, b.size.Y, b.size.Z)
						local trim = thin <= 0.2 and depth <= thin + 0.05 -- coplanar trim lying on the wall face
						if depth > CLIP_DEPTH and not trim then
							add("CLIP", b.p, b.cf.Position, b.size, string.format("into %s depth %.2f", w.p:GetFullName(), depth))
							break
						end
					end
				end
			end
		end
	end

	-- OVERLAP
	for i = 1, #visible do
		local a = visible[i]
		for j = i + 1, #visible do
			local c = visible[j]
			if not a.wall and not c.wall and not sameModelPair(a.p, c.p) and aabbOverlap(a, c, -0.01) and obbOverlap(a, c, -0.01) then
				-- skip exact duplicates (reported as DUP)
				local dup = (a.cf.Position - c.cf.Position).Magnitude <= 0.02 and (a.size - c.size).Magnitude <= 0.02
				if not dup then
					local f = overlapFraction(a, c)
					if f > OVERLAP_FRAC then
						add("OVERLAP", a.p, a.cf.Position, a.size, string.format("with %s %.0f%% of smaller", c.p:GetFullName(), f * 100))
					end
				end
			end
		end
	end

	-- BLOCK
	local function segDist(px: number, pz: number, ax: number, az: number, bx: number, bz: number): number
		local dx, dz = bx - ax, bz - az
		local L2 = dx * dx + dz * dz
		local t = if L2 > 0 then math.clamp(((px - ax) * dx + (pz - az) * dz) / L2, 0, 1) else 0
		local qx, qz = ax + t * dx, az + t * dz
		return math.sqrt((px - qx) ^ 2 + (pz - qz) ^ 2)
	end
	for _, b in ipairs(boxes) do
		if b.p.CanCollide and b.p.Transparency < 1 or (b.p.CanCollide and b.p:FindFirstAncestor("_Collision") == nil and b.p.Transparency >= 1 and false) then
			if b.max.Y > AISLE_Y0 and b.min.Y < AISLE_Y1 then
				-- floor slabs and ceilings excluded by the band; check horizontal distance from part to polyline
				local hit: string? = nil
				for _, aisle in ipairs(AISLES) do
					for s = 1, #aisle.pts - 1 do
						local A, Bp = aisle.pts[s], aisle.pts[s + 1]
						-- sample the segment, test distance from samples to the part OBB (XZ), conservative
						local len = math.sqrt((Bp[1] - A[1]) ^ 2 + (Bp[2] - A[2]) ^ 2)
						local steps = math.max(1, math.ceil(len / 0.25))
						for k = 0, steps do
							local t = k / steps
							local x = A[1] + (Bp[1] - A[1]) * t
							local z = A[2] + (Bp[2] - A[2]) * t
							-- closest point on part: check a small ring of offsets within corridor half width
							local ymid = (math.max(AISLE_Y0, b.min.Y) + math.min(AISLE_Y1, b.max.Y)) / 2
							local inside = false
							for _, off in ipairs({ { 0, 0 }, { AISLE_HALF_W, 0 }, { -AISLE_HALF_W, 0 }, { 0, AISLE_HALF_W }, { 0, -AISLE_HALF_W }, { 1, 1 }, { -1, 1 }, { 1, -1 }, { -1, -1 } }) do
								local q = Vector3.new(x + off[1], ymid, z + off[2])
								if insideOBB(b, q, 0) then
									inside = true
									break
								end
							end
							if not inside then
								-- part centre projected: if part overlaps corridor
								local lp = b.cf:PointToObjectSpace(Vector3.new(x, ymid, z))
								local cx = math.clamp(lp.X, -b.half.X, b.half.X)
								local cz = math.clamp(lp.Z, -b.half.Z, b.half.Z)
								local wp = b.cf:PointToWorldSpace(Vector3.new(cx, lp.Y, cz))
								if math.sqrt((wp.X - x) ^ 2 + (wp.Z - z) ^ 2) <= AISLE_HALF_W and math.abs(b.cf.RightVector.Y) < 0.01 and math.abs(b.cf.LookVector.Y) < 0.01 then
									inside = true
								end
							end
							if inside then
								hit = aisle.name
								break
							end
						end
						if hit then
							break
						end
					end
					if hit then
						break
					end
				end
				if hit then
					-- ignore floors (thin, low) 
					if not (b.max.Y <= AISLE_Y0 + 0.05) then
						add("BLOCK", b.p, b.cf.Position, b.size, "in " .. hit .. " walkway (3 wide, Y " .. string.format("%.2f..%.2f", AISLE_Y0, AISLE_Y1) .. ")")
					end
				end
			end
		end
	end
	return issues
end

local function report(issues, scanned: number, ms: number)
	local order = { "FLOAT", "CLIP", "OVERLAP", "DUP", "NEON", "LIGHT", "BLOCK" }
	for _, cat in ipairs(order) do
		local list = issues[cat]
		table.sort(list)
		for i = 1, math.min(CAP, #list) do
			print(list[i])
		end
	end
	print(string.format("RACLOCKERQA|SUMMARY|float=%d|clip=%d|overlap=%d|dup=%d|neon=%d|light=%d|block=%d|scanned=%d|ms=%d",
		#issues.FLOAT, #issues.CLIP, #issues.OVERLAP, #issues.DUP, #issues.NEON, #issues.LIGHT, #issues.BLOCK, scanned, ms))
end

local function runProbe()
	local t0 = os.clock()
	local boxes, scanned = collect()
	local issues = analyze(boxes)
	report(issues, scanned, math.floor((os.clock() - t0) * 1000 + 0.5))
end

-------------------------------------------------------------------- scheduling: once, 30 s after RacGameStarted
local started = false
local function schedule()
	if started then
		return
	end
	started = true
	task.delay(DELAY_AFTER_START, function()
		local ok, err = pcall(runProbe)
		if not ok then
			warn("RACLOCKERQA|ERROR|" .. tostring(err))
		end
	end)
end

-- Wait for the attribute however it arrives: already true, flipped later, or created later.
task.spawn(function()
	while ReplicatedStorage:GetAttribute("RacGameStarted") ~= true do
		task.wait(0.5)
	end
	schedule()
end)
if ReplicatedStorage:GetAttribute("RacGameStarted") == true then
	schedule()
end
