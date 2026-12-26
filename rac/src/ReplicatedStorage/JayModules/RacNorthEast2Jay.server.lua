-- RacNorthEast2Jay (server): brute-force cleanup of Jay's office in Room NorthEast 2.
-- Separate file; does NOT edit RacNorthEast2.server.lua. Runs after that script sets NE2Ready.
-- 1) logs every BasePart near Jay's doorway via GetDescendants (sees CanQuery=false parts), ours included
-- 2) moves/splits/CSG-cuts parts that intrude into the office, Jay's office or Jay's doorway
--    (originals go to ServerStorage.RacNE2Displaced; nothing destroyed; building meshes over 30 studs only reported)
-- 3) checks Jay's four walls; fills a side only if nothing solid is there
-- 4) when the keypad opens the slab, swings it through the opening to lie flat on Jay's side of the north wall
-- No lights, no Neon, no glowing GUI. Dan/Jay AI, sounds, death quotes untouched.

local ServerStorage = game:GetService("ServerStorage")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
-- static files (Dec 17 2026): keys what this script builds (NE2Key "J:..."); Static.bind("J") at the end copies Gabe's edits
local Static = require(script.Parent:WaitForChild("RacNE2Static"))
-- NE2 debug log flag (Dec 21 2026): chatty NE2 debug prints go through dbg, off by default.
-- Turn them back on with workspace attribute NE2Debug = true, or S.DEBUG = true in RacNE2Static.
local dbg = Static.dbg
local Instance = Static.keyed("J")

local tour = workspace:WaitForChild("RAC_Tour", 180)
if not tour then warn("NE2J|ABORT no Workspace.RAC_Tour") return end
local ne2 = tour:WaitForChild("NorthEast2", 180)
if not ne2 then warn("NE2J|ABORT no RAC_Tour.NorthEast2") return end
local tw0 = os.clock()
while not (ne2:GetAttribute("NE2Ready") or workspace:GetAttribute("RacNE2Ready")) and os.clock() - tw0 < 150 do
	task.wait(0.5)
end
print(("NE2J|START ready=%s after %.1fs"):format(tostring(ne2:GetAttribute("NE2Ready") or workspace:GetAttribute("RacNE2Ready") or false), os.clock() - tw0))
task.wait(1)

local store = ServerStorage:FindFirstChild("RacNE2Displaced")
if not store then store = Instance.new("Folder"); store.Name = "RacNE2Displaced"; store.Parent = ServerStorage end

---------------------------------------------------------------- geometry
Instance.section("j1") -- static-file key block (RacNE2Static)
local remotes = ReplicatedStorage:FindFirstChild("RacNE2Remotes")
local function attr(n, d)
	local v = remotes and remotes:GetAttribute(n)
	return type(v) == "number" and v or d
end
local JB = { minX = attr("JayMinX", 118.5), maxX = attr("JayMaxX", 134.5), minZ = attr("JayMinZ", -122.5), maxZ = attr("JayMaxZ", -107.12) }
local y0 = attr("JayFloorY", 0)
local jayRoom = ne2:FindFirstChild("JayOffice")
local entry = jayRoom and jayRoom:FindFirstChild("JayEntry")
local slab = entry and entry:FindFirstChild("Slab")
local openedAtStart = remotes ~= nil and remotes:GetAttribute("Opened") == true
local slabClosed = (slab and not openedAtStart) and slab.CFrame or nil
local doorX, doorW, northZ = 126.0, 5.0, JB.maxZ + 1.72 -- 7:01 PM: doorway moved +3 (X 123.5..128.5); the slab position below still wins
if slabClosed then
	local x = slabClosed.Position.X
	if x > JB.minX and x < JB.maxX then
		doorX = x
		doorW = slab.Size.X + 0.15
		northZ = math.clamp(slabClosed.Position.Z - 0.24, JB.maxZ + 0.3, JB.maxZ + 1.8)
	end
end
local OFF = { minX = 120.9, maxX = 154.9, minZ = northZ, maxZ = -54.6 }
dbg(("NE2J|GEOM jay x %.2f..%.2f z %.2f..%.2f floor %.2f | doorway x %.2f..%.2f wall z %.2f..%.2f | office x %.1f..%.1f z %.2f..%.1f | slab %s opened=%s")
	:format(JB.minX, JB.maxX, JB.minZ, JB.maxZ, y0, doorX - doorW / 2, doorX + doorW / 2, JB.maxZ, northZ, OFF.minX, OFF.maxX, OFF.minZ, OFF.maxZ,
		slab and slab:GetFullName() or "MISSING", tostring(openedAtStart)))

local function box(x0, x1, ya, yb, z0, z1) return { x0 = x0, x1 = x1, y0 = ya, y1 = yb, z0 = z0, z1 = z1 } end
local ZONES = {
	{ name = "office", b = box(OFF.minX, OFF.maxX, y0 + 0.05, y0 + 8.45, OFF.minZ, OFF.maxZ), need = 0.35 },
	{ name = "jayOffice", b = box(JB.minX, JB.maxX, y0 + 0.05, y0 + 8.45, JB.minZ, JB.maxZ), need = 0.35 },
	{ name = "doorway", b = box(doorX - doorW / 2, doorX + doorW / 2, y0 + 0.05, y0 + 7.4, JB.maxZ - 0.05, northZ + 0.05), need = 0.1 },
}
-- just -X of the doorway on the office side, where Gabe's screenshot shows the dark block (dark grey parts only)
local LEFTSTRIP = box(math.min(119.0, doorX - doorW / 2 - 1.5), doorX - doorW / 2, y0 + 0.05, y0 + 8.45, northZ, northZ + 4)
local SCAN = box(114, 137, y0 - 1, y0 + 14, -125, -98)
local MESHBOX = box(115, 126, y0 - 1, y0 + 14, -106, -98) -- parent's building-mesh test region

local function aabb(p)
	local cf, s = p.CFrame, p.Size
	local r, u, l = cf.RightVector, cf.UpVector, cf.LookVector
	local hx = math.abs(r.X) * s.X / 2 + math.abs(u.X) * s.Y / 2 + math.abs(l.X) * s.Z / 2
	local hy = math.abs(r.Y) * s.X / 2 + math.abs(u.Y) * s.Y / 2 + math.abs(l.Y) * s.Z / 2
	local hz = math.abs(r.Z) * s.X / 2 + math.abs(u.Z) * s.Y / 2 + math.abs(l.Z) * s.Z / 2
	local h = Vector3.new(hx, hy, hz)
	return cf.Position - h, cf.Position + h
end
local function pen(mn, mx, b)
	return math.min(math.min(mx.X, b.x1) - math.max(mn.X, b.x0), math.min(mx.Y, b.y1) - math.max(mn.Y, b.y0), math.min(mx.Z, b.z1) - math.max(mn.Z, b.z0))
end
local function isChar(p)
	local m = p:FindFirstAncestorOfClass("Model")
	while m do
		if m:FindFirstChildOfClass("Humanoid") then return true end
		m = m:FindFirstAncestorOfClass("Model")
	end
	return false
end
local function isDarkGrey(c)
	local mx, mn = math.max(c.R, c.G, c.B), math.min(c.R, c.G, c.B)
	return mx < 0.5 and (mx - mn) < 0.09
end
local function maxDim(p) return math.max(p.Size.X, p.Size.Y, p.Size.Z) end
local function isMeshy(p) return p:IsA("MeshPart") or p:IsA("PartOperation") end
local function rgb(c) return ("%d,%d,%d"):format(math.floor(c.R * 255 + 0.5), math.floor(c.G * 255 + 0.5), math.floor(c.B * 255 + 0.5)) end
local function desc(p, mn, mx)
	local rx, ry, rz = p.CFrame:ToOrientation()
	return ("%s %s size %.2fx%.2fx%.2f pos %.2f,%.2f,%.2f rot %.0f,%.0f,%.0f transp %.2f collide %s query %s color %s mat %s aabb x %.2f..%.2f y %.2f..%.2f z %.2f..%.2f")
		:format(p:GetFullName(), p.ClassName, p.Size.X, p.Size.Y, p.Size.Z, p.Position.X, p.Position.Y, p.Position.Z,
			math.deg(rx), math.deg(ry), math.deg(rz), p.Transparency, tostring(p.CanCollide), tostring(p.CanQuery), rgb(p.Color), p.Material.Name,
			mn.X, mx.X, mn.Y, mx.Y, mn.Z, mx.Z)
end

local function scanAll()
	local foreign, ours = {}, {}
	for i, d in ipairs(workspace:GetDescendants()) do
		if i % 5000 == 0 then task.wait() end
		if d:IsA("BasePart") and not d:IsA("Terrain") then
			local mn, mx = aabb(d)
			if pen(mn, mx, SCAN) > 0 then
				if d:IsDescendantOf(ne2) then
					table.insert(ours, { p = d, mn = mn, mx = mx })
				elseif not isChar(d) then
					table.insert(foreign, { p = d, mn = mn, mx = mx })
				end
			end
		end
	end
	return foreign, ours
end

local KEEP_OURS = { Slab = true, Lever = true, Jamb = true, Header = true, Keypad = true, KeypadLed = true, RoomSign = true }
-- zones a part intrudes into (nil = none) and why
local function intrusion(h, own)
	local p, mn, mx = h.p, h.mn, h.mx
	local visible = p.Transparency < 0.95
	local hgt = mx.Y - mn.Y
	local horiz = math.max(mx.X - mn.X, mx.Z - mn.Z)
	local hitZones, why = {}, {}
	for _, z in ipairs(ZONES) do
		local d = pen(mn, mx, z.b)
		if d >= z.need then
			if own then
				-- our own build: only a dark, tall part in the doorway counts (furniture inside rooms is by design)
				if z.name == "doorway" and visible and isDarkGrey(p.Color) and hgt >= 2.5 then
					table.insert(hitZones, z.b); table.insert(why, ("own dark in doorway %.2f"):format(d))
				end
			elseif z.name == "doorway" then
				if visible or p.CanCollide then table.insert(hitZones, z.b); table.insert(why, ("doorway %.2f"):format(d)) end
			elseif visible and hgt >= 2.5 and horiz >= 1.2 then
				table.insert(hitZones, z.b); table.insert(why, ("%s %.2f"):format(z.name, d))
			end
		end
	end
	local ds = pen(mn, mx, LEFTSTRIP)
	if ds >= 0.2 and visible and isDarkGrey(p.Color) and hgt >= 2.5 then
		table.insert(hitZones, LEFTSTRIP); table.insert(why, ("leftOfDoorway dark %.2f"):format(ds))
	end
	if #hitZones == 0 then return nil end
	if own and KEEP_OURS[p.Name] then return nil end
	return hitZones, table.concat(why, ", ")
end

---------------------------------------------------------------- 1) log
Instance.section("j2") -- static-file key block (RacNE2Static)
local foreign, ours = scanAll()
dbg(("NE2J|SCAN %d foreign part(s), %d NE2 part(s) in x %d..%d z %d..%d"):format(#foreign, #ours, SCAN.x0, SCAN.x1, SCAN.z0, SCAN.z1))
for _, h in ipairs(foreign) do
	local tag = (isDarkGrey(h.p.Color) and " DARKGREY" or "") .. ((isMeshy(h.p) and maxDim(h.p) > 30) and " BIGMESH" or "")
	dbg("NE2J|ALL " .. desc(h.p, h.mn, h.mx) .. tag)
end
-- our own parts: every one near the doorway, plus any large dark one anywhere in the scan box
local NEAR = box(doorX - doorW / 2 - 6, doorX + doorW / 2 + 2, y0 - 0.5, y0 + 9, JB.maxZ - 4, northZ + 6)
for _, h in ipairs(ours) do
	local p = h.p
	local big = (h.mx.Y - h.mn.Y) >= 2.5 and math.max(h.mx.X - h.mn.X, h.mx.Z - h.mn.Z) >= 1.0
	local dark = isDarkGrey(p.Color) and p.Transparency < 0.95
	if pen(h.mn, h.mx, NEAR) > 0 or (big and dark) then
		dbg("NE2J|OURS " .. desc(p, h.mn, h.mx) .. ((big and dark) and " LARGE-DARK" or ""))
	end
end
-- building mesh pieces around the doorway (parent's suspect #1) and Plane3_22 (suspect #2)
local bld = tour:FindFirstChild("1st_fl__weight_area__uvd_v3_2")
if bld then
	local n = 0
	for _, d in ipairs(bld:GetDescendants()) do
		if d:IsA("BasePart") then
			local mn, mx = aabb(d)
			if pen(mn, mx, MESHBOX) > 0 then n += 1; dbg("NE2J|MESHPC " .. desc(d, mn, mx) .. (isDarkGrey(d.Color) and " DARKGREY" or "")) end
		end
	end
	dbg(("NE2J|MESHPC %d piece(s) of %s overlap x 115..126 z -106..-98"):format(n, bld:GetFullName()))
else
	dbg("NE2J|MESHPC building model 1st_fl__weight_area__uvd_v3_2 not found under RAC_Tour")
end
for _, d in ipairs(workspace:GetDescendants()) do
	if d.Name == "Plane3_22" then
		if d:IsA("BasePart") then local mn, mx = aabb(d); dbg("NE2J|PLANE3_22 " .. desc(d, mn, mx))
		elseif d:IsA("Model") then local cf, s = d:GetBoundingBox(); dbg(("NE2J|PLANE3_22 %s Model bbox %.2fx%.2fx%.2f at %.2f,%.2f,%.2f"):format(d:GetFullName(), s.X, s.Y, s.Z, cf.X, cf.Y, cf.Z)) end
	end
end

---------------------------------------------------------------- 2) remove / split / cut intruders
Instance.section("j3") -- static-file key block (RacNE2Static)
local function aligned(p)
	return p:IsA("Part") and p.Shape == Enum.PartType.Block and p.CFrame.RightVector:Dot(Vector3.xAxis) > 0.9995 and p.CFrame.UpVector:Dot(Vector3.yAxis) > 0.9995
end
local function subtract(a, b)
	local amn, amx = a[1], a[2]
	local bmn = Vector3.new(math.max(b.x0, amn.X), math.max(b.y0, amn.Y), math.max(b.z0, amn.Z))
	local bmx = Vector3.new(math.min(b.x1, amx.X), math.min(b.y1, amx.Y), math.min(b.z1, amx.Z))
	if bmx.X <= bmn.X or bmx.Y <= bmn.Y or bmx.Z <= bmn.Z then return { a } end
	local out = {}
	local function add(m0, m1) table.insert(out, { m0, m1 }) end
	if bmn.X > amn.X then add(amn, Vector3.new(bmn.X, amx.Y, amx.Z)) end
	if bmx.X < amx.X then add(Vector3.new(bmx.X, amn.Y, amn.Z), amx) end
	if bmn.Y > amn.Y then add(Vector3.new(bmn.X, amn.Y, amn.Z), Vector3.new(bmx.X, bmn.Y, amx.Z)) end
	if bmx.Y < amx.Y then add(Vector3.new(bmn.X, bmx.Y, amn.Z), Vector3.new(bmx.X, amx.Y, amx.Z)) end
	if bmn.Z > amn.Z then add(Vector3.new(bmn.X, bmn.Y, amn.Z), Vector3.new(bmx.X, bmx.Y, bmn.Z)) end
	if bmx.Z < amx.Z then add(Vector3.new(bmn.X, bmn.Y, bmx.Z), Vector3.new(bmx.X, bmx.Y, amx.Z)) end
	return out
end
local function displace(p, why)
	local from = p:GetFullName()
	p:SetAttribute("RacNE2JFrom", from)
	p.CanCollide = false
	p.Parent = store
	dbg(("NE2J|MOVED %s (%s) -> ServerStorage.RacNE2Displaced"):format(from, why))
end
local function splitOut(h, zones, why)
	local p = h.p
	local boxes = { { h.mn, h.mx } }
	for _, z in ipairs(zones) do
		local nxt = {}
		for _, bx in ipairs(boxes) do
			for _, q in ipairs(subtract(bx, z)) do table.insert(nxt, q) end
		end
		boxes = nxt
	end
	local kept = 0
	local parent, from = p.Parent, p:GetFullName()
	for _, bx in ipairs(boxes) do
		local s = bx[2] - bx[1]
		if s.X >= 0.05 and s.Y >= 0.05 and s.Z >= 0.05 then
			local q = p:Clone()
			for _, c in ipairs(q:GetChildren()) do
				if c:IsA("JointInstance") or c:IsA("WeldConstraint") or c:IsA("Attachment") or c:IsA("Constraint") then c:Destroy() end
			end
			q.Anchored = true
			q.Size = s
			q.CFrame = CFrame.new((bx[1] + bx[2]) / 2)
			q:SetAttribute("RacNE2JSplitFrom", from)
			q.Parent = parent
			kept += 1
		end
	end
	p:SetAttribute("RacNE2JFrom", from)
	p.CanCollide = false
	p.Parent = store
	dbg(("NE2J|SPLIT %s (%s): %d outside piece(s) kept, original -> ServerStorage.RacNE2Displaced"):format(from, why, kept))
end
-- CSG: subtract the room/doorway volumes it intrudes into (those volumes must be empty anyway)
local function csgCut(p, zones, why)
	local negs = {}
	for _, z in ipairs(zones) do
		local n = Instance.new("Part")
		n.Anchored = true
		n.Size = Vector3.new(z.x1 - z.x0, z.y1 - z.y0, z.z1 - z.z0)
		n.CFrame = CFrame.new((z.x0 + z.x1) / 2, (z.y0 + z.y1) / 2, (z.z0 + z.z1) / 2)
		table.insert(negs, n)
	end
	local res
	local ok, err = pcall(function()
		res = p:SubtractAsync(negs, Enum.CollisionFidelity.PreciseConvexDecomposition, Enum.RenderFidelity.Precise)
	end)
	for _, n in ipairs(negs) do n:Destroy() end
	if not ok or not res then
		dbg(("NE2J|CSGFAIL %s (%s): %s"):format(p:GetFullName(), why, tostring(err)))
		return false
	end
	local from = p:GetFullName()
	res.Name = p.Name
	res.Anchored = true
	res.CanCollide = p.CanCollide
	res.CanQuery = p.CanQuery
	res.CanTouch = p.CanTouch
	res.CastShadow = p.CastShadow
	res.Transparency = p.Transparency
	res.UsePartColor = false
	res:SetAttribute("RacNE2JCutFrom", from)
	res.Parent = p.Parent
	p:SetAttribute("RacNE2JFrom", from)
	p.CanCollide = false
	p.Parent = store
	dbg(("NE2J|CSGCUT %s (%s): room volume subtracted, original -> ServerStorage.RacNE2Displaced"):format(from, why))
	return true
end

local handled, meshLeft = {}, {}
for _, h in ipairs(foreign) do
	local zones, why = intrusion(h, false)
	if zones then
		local p = h.p
		dbg("NE2J|BLOB? " .. desc(p, h.mn, h.mx) .. " | " .. why .. (isDarkGrey(p.Color) and " DARKGREY" or ""))
		table.insert(handled, p:GetFullName())
		if aligned(p) then
			splitOut(h, zones, why)
		elseif isMeshy(p) and maxDim(p) > 30 then
			table.insert(meshLeft, p:GetFullName())
			dbg(("NE2J|MESH %s is over 30 studs (%s); not cut, report it"):format(p:GetFullName(), why))
		elseif isMeshy(p) and maxDim(p) > 8 then
			if not csgCut(p, zones, why) then table.insert(meshLeft, p:GetFullName()) end
		else
			displace(p, why)
		end
	end
end
for _, h in ipairs(ours) do
	local zones, why = intrusion(h, true)
	if zones and h.p.Parent then
		dbg("NE2J|BLOB? (ours) " .. desc(h.p, h.mn, h.mx) .. " | " .. why)
		table.insert(handled, h.p:GetFullName())
		displace(h.p, why)
	end
end

---------------------------------------------------------------- our own JayWall* walls must sit outside the room
Instance.section("j4") -- static-file key block (RacNE2Static)
local grime = Color3.fromRGB(200, 190, 166)
local function P(name, size, cf)
	local p = Instance.new("Part")
	p.Name = name; p.Size = size; p.CFrame = cf
	p.Anchored = true; p.CanCollide = true
	p.Color = grime; p.Material = Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth; p.BottomSurface = Enum.SurfaceType.Smooth
	p:SetAttribute("RacProp", true)
	p.Parent = jayRoom or ne2
	return p
end
local WALL_T, WALL_TOP = 0.5, y0 + 10.5
local function buildSide(side, tag)
	local L = {}
	local h = WALL_TOP - y0
	local yc = y0 + h / 2
	if side == "maxX" then
		table.insert(L, P("JayWallFix" .. tag .. "_maxX", Vector3.new(WALL_T, h, JB.maxZ - JB.minZ + 2 * WALL_T), CFrame.new(JB.maxX + WALL_T / 2, yc, (JB.minZ + JB.maxZ) / 2)))
	elseif side == "minX" then
		table.insert(L, P("JayWallFix" .. tag .. "_minX", Vector3.new(WALL_T, h, JB.maxZ - JB.minZ + 2 * WALL_T), CFrame.new(JB.minX - WALL_T / 2, yc, (JB.minZ + JB.maxZ) / 2)))
	elseif side == "minZ" then
		table.insert(L, P("JayWallFix" .. tag .. "_minZ", Vector3.new(JB.maxX - JB.minX + 2 * WALL_T, h, WALL_T), CFrame.new((JB.minX + JB.maxX) / 2, yc, JB.minZ - WALL_T / 2)))
	else -- maxZ: inside the shared wall's thickness, leaving the doorway open
		local a0, a1 = JB.minX - WALL_T, doorX - doorW / 2 - 0.3
		local b0, b1 = doorX + doorW / 2 + 0.3, JB.maxX + WALL_T
		local zc = JB.maxZ + WALL_T / 2
		if a1 - a0 > 0.1 then table.insert(L, P("JayWallFix" .. tag .. "_maxZa", Vector3.new(a1 - a0, h, WALL_T), CFrame.new((a0 + a1) / 2, yc, zc))) end
		if b1 - b0 > 0.1 then table.insert(L, P("JayWallFix" .. tag .. "_maxZb", Vector3.new(b1 - b0, h, WALL_T), CFrame.new((b0 + b1) / 2, yc, zc))) end
		local hh = WALL_TOP - (y0 + 7.8)
		table.insert(L, P("JayWallFix" .. tag .. "_maxZtop", Vector3.new(doorW + 0.6, hh, WALL_T), CFrame.new(doorX, y0 + 7.8 + hh / 2, zc)))
	end
	for _, p in ipairs(L) do
		dbg(("NE2J|WALLBUILT %s size %.2fx%.2fx%.2f at %.2f,%.2f,%.2f"):format(p:GetFullName(), p.Size.X, p.Size.Y, p.Size.Z, p.Position.X, p.Position.Y, p.Position.Z))
	end
end
for _, h in ipairs(ours) do
	local p = h.p
	if p.Parent and string.sub(p.Name, 1, 7) == "JayWall" and string.sub(p.Name, 1, 10) ~= "JayWallFix" then
		local bad = {}
		for _, z in ipairs(ZONES) do
			local d = pen(h.mn, h.mx, z.b)
			if d >= 0.1 then table.insert(bad, ("%s %.2f"):format(z.name, d)) end
		end
		if #bad > 0 then
			local side = (p.Name == "JayWallWest" and "maxX") or (p.Name == "JayWallEast" and "minX") or (p.Name == "JayWallSouth" and "minZ") or "maxZ"
			dbg("NE2J|OURWALL wrong " .. desc(p, h.mn, h.mx) .. " intrudes " .. table.concat(bad, ", "))
			displace(p, "our wall intruded")
			buildSide(side, "R")
		else
			dbg("NE2J|OURWALL ok " .. desc(p, h.mn, h.mx))
		end
	end
end

---------------------------------------------------------------- 3) Jay's four walls
Instance.section("j5") -- static-file key block (RacNE2Static)
local function contains(p, pt)
	local l = p.CFrame:PointToObjectSpace(pt)
	local s = p.Size / 2
	return math.abs(l.X) <= s.X and math.abs(l.Y) <= s.Y and math.abs(l.Z) <= s.Z
end
local function wallCoverage(side, solids)
	local n, ok, mesh = 0, 0, 0
	for k = 0, 10 do
		local f = 0.05 + 0.9 * k / 10
		for _, yy in ipairs({ 1, 4, 7 }) do
			local pts = {}
			for _, off in ipairs({ 0.05, 0.3, 0.6 }) do
				local pt
				if side == "maxX" then pt = Vector3.new(JB.maxX + off, y0 + yy, JB.minZ + (JB.maxZ - JB.minZ) * f)
				elseif side == "minX" then pt = Vector3.new(JB.minX - off, y0 + yy, JB.minZ + (JB.maxZ - JB.minZ) * f)
				elseif side == "minZ" then pt = Vector3.new(JB.minX + (JB.maxX - JB.minX) * f, y0 + yy, JB.minZ - off)
				else pt = Vector3.new(JB.minX + (JB.maxX - JB.minX) * f, y0 + yy, JB.maxZ + off) end
				table.insert(pts, pt)
			end
			local inDoorway = side == "maxZ" and math.abs(pts[1].X - doorX) < doorW / 2 + 0.4 and yy < 7.5
			if not inDoorway then
				n += 1
				local solid, viaMesh = false, false
				for _, h in ipairs(solids) do
					for _, pt in ipairs(pts) do
						if contains(h.p, pt) then
							if isMeshy(h.p) then viaMesh = true else solid = true end
							break
						end
					end
					if solid then break end
				end
				if solid then ok += 1 elseif viaMesh then mesh += 1 end
			end
		end
	end
	return n, ok, mesh
end
local function solidsNow()
	local f2, o2 = scanAll()
	local s = {}
	for _, h in ipairs(f2) do if h.p.Transparency < 0.5 then table.insert(s, h) end end
	for _, h in ipairs(o2) do if h.p.Transparency < 0.5 and h.p.Name ~= "Slab" then table.insert(s, h) end end
	return s, f2, o2
end
local solids = solidsNow()
for _, side in ipairs({ "minX", "maxX", "minZ", "maxZ" }) do
	local n, ok, mesh = wallCoverage(side, solids)
	local verdict = ok >= n * 0.85 and "solid" or (ok + mesh >= n * 0.85 and "mesh bounds only (unverified)" or "MISSING -> building")
	dbg(("NE2J|WALLCHECK %s solid %d/%d meshOnly %d -> %s"):format(side, ok, n, mesh, verdict))
	if ok + mesh < n * 0.85 then buildSide(side, "") end
end

---------------------------------------------------------------- doorway pathfinding tag
Instance.section("j6") -- static-file key block (RacNE2Static)
if slab then
	local pm = slab:FindFirstChildOfClass("PathfindingModifier")
	if not pm then
		pm = Instance.new("PathfindingModifier")
		pm.Label = "RacNE2JayEntry"
		pm.PassThrough = true
		pm.Parent = slab
		dbg("NE2J|PATH added PassThrough modifier to the slab")
	else
		pm.PassThrough = true
		dbg("NE2J|PATH slab PassThrough true")
	end
end

---------------------------------------------------------------- 4) verify with a fresh brute-force scan
Instance.section("j7") -- static-file key block (RacNE2Static)
do
	local s2, f2, o2 = solidsNow()
	local still = {}
	for _, h in ipairs(f2) do
		if intrusion(h, false) then table.insert(still, h.p:GetFullName() .. ((isMeshy(h.p) and maxDim(h.p) > 30) and " [big mesh]" or "")) end
	end
	for _, h in ipairs(o2) do
		if intrusion(h, true) then table.insert(still, h.p:GetFullName() .. " [ours]") end
	end
	if #still == 0 then
		dbg(("NE2J|VERIFY blob GONE (%d intruder(s) handled: %s)"):format(#handled, #handled > 0 and table.concat(handled, "; ") or "none found by this scan"))
	else
		dbg("NE2J|VERIFY blob STILL " .. table.concat(still, "; "))
	end
	local block = {}
	local dz = ZONES[3].b
	for _, h in ipairs(f2) do
		if pen(h.mn, h.mx, dz) >= 0.05 and (h.p.Transparency < 0.95 or h.p.CanCollide) then table.insert(block, h.p:GetFullName()) end
	end
	for _, h in ipairs(o2) do
		if pen(h.mn, h.mx, dz) >= 0.05 and h.p.Transparency < 0.95 and not KEEP_OURS[h.p.Name] then table.insert(block, h.p:GetFullName() .. " [ours]") end
	end
	dbg(#block == 0 and "NE2J|VERIFY doorway CLEAR (server-side parts; only the slab sits in it until the code opens it)" or ("NE2J|VERIFY doorway BLOCKED " .. table.concat(block, "; ")))
	for _, side in ipairs({ "minX", "maxX", "minZ", "maxZ" }) do
		local n, ok, mesh = wallCoverage(side, s2)
		dbg(("NE2J|VERIFY wall %s solid %d/%d meshOnly %d"):format(side, ok, n, mesh))
	end
end

---------------------------------------------------------------- 5) slab: swing through the opening, end flat on Jay's side of the north wall
Instance.section("j8") -- static-file key block (RacNE2Static)
if slab and slabClosed and remotes then
	local w = slab.Size.X
	local hingeX = doorX + doorW / 2
	local goalZ = JB.maxZ - 0.12 - slab.Size.Z / 2 - 0.02
	local pivot = Vector3.new(hingeX + 0.175, slabClosed.Position.Y, (slabClosed.Position.Z + goalZ) / 2)
	local function at(a)
		return CFrame.new(pivot) * CFrame.Angles(0, -math.pi * a, 0) * CFrame.new(-pivot) * slabClosed
	end
	local done = false
	local function swing()
		if done then return end
		done = true
		task.wait()
		TweenService:Create(slab, TweenInfo.new(0.03), { CFrame = slab.CFrame }):Play() -- cancels the main script's tween
		task.wait(0.05)
		local nv = Instance.new("NumberValue")
		nv.Name = "NE2JSwing"
		nv.Parent = script
		nv.Changed:Connect(function(v) slab.CFrame = at(v) end)
		local tw = TweenService:Create(nv, TweenInfo.new(1.4, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut), { Value = 1 })
		tw:Play()
		task.delay(0.3, function() slab.CanCollide = false end)
		tw.Completed:Wait()
		slab.CFrame = at(1)
		local mn, mx = aabb(slab)
		local flat = mx.Z <= JB.maxZ + 0.01 and mn.Z >= JB.maxZ - 0.6 and mn.X >= hingeX + 0.3 and mx.X <= JB.maxX
		dbg(("NE2J|SLAB open x %.2f..%.2f z %.2f..%.2f (Jay-side wall face z %.2f) -> %s"):format(mn.X, mx.X, mn.Z, mx.Z, JB.maxZ,
			flat and "flat on Jay's north wall, clear of the opening" or "NOT FLAT"))
	end
	if remotes:GetAttribute("Opened") then
		task.spawn(swing)
	else
		remotes:GetAttributeChangedSignal("Opened"):Connect(function()
			if remotes:GetAttribute("Opened") then task.spawn(swing) end
		end)
	end
	dbg(("NE2J|SLAB hooked: hinge x %.2f, will open to x %.2f..%.2f z %.2f"):format(hingeX, hingeX + 0.425, hingeX + 0.425 + w, goalZ))
elseif slab then
	dbg("NE2J|SLAB already open when this script started; left as is")
else
	dbg("NE2J|SLAB not found")
end

Static.bind("J", ne2) -- static files: copy Gabe's Studio edits onto what this script built
