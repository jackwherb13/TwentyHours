-- Script (RunContext = Server): ReplicatedStorage/JayModules/RacNE2Openings  (added by Grok Bot, Dec 16 2026)
-- Gabe 6:55 PM (photo under the "LINN GYM | ROOM N1 N2" sign, Lynn Gym Hallway 2): "All of these doors are open but
-- can still not be seen through." The closet units along the hallway's east side (Workspace.GameAdditions.LynnClosets,
-- authored in the place, not by any script here) open onto a solid wall: RacRooms' FunctionalTraining shell wall
-- (x ~115..116) and/or other parts fill the closets' insides.
-- This script never edits another script's file. At runtime it finds every hinged unit in that hallway strip,
-- empties the unit's own interior volume (behind its frame, inside its bounding box) of every part that is not
-- the unit itself: box Parts are split around the volume, meshes/unions under 30 studs are carved with
-- GeometryService:SubtractAsync, and originals go to ServerStorage.RacNE2Displaced (never destroyed).
-- Then it checks each unit again by brute force (CanQuery ignored, our own NE2 parts INCLUDED) and prints
-- NE2|SEETHRU <unit> OPEN or STILL <paths>. No lights, nothing named with "door", everything anchored.

local ServerStorage = game:GetService("ServerStorage")
local GeometryService = nil
pcall(function() GeometryService = game:GetService("GeometryService") end)

-- the hallway strip in front of the office (east side of Lynn Gym Hallway 2); the office's own wall face is x 119.69
-- NE2 debug log flag (Dec 21 2026): chatty NE2 debug prints are off by default. Turn them back on with
-- workspace attribute NE2Debug = true (Studio: Workspace > Attributes), or set NE2_DEBUG = true here.
local NE2_DEBUG = false
local function dbg(...)
	if NE2_DEBUG or workspace:GetAttribute("NE2Debug") == true then print(...) end
end
local STRIP = { x0 = 108, x1 = 119.6, z0 = -104, z1 = -48 }
local REAL_WALL_X = 119.6 -- never cut at or past the building's wall in front of the office
local MESH_MAX = 30
local CSG_TIMEOUT = 10

local t0 = os.clock()
local function ready()
	return workspace:GetAttribute("RacRoomsReady") and (workspace:GetAttribute("RacNE2Ready")
		or (workspace:FindFirstChild("RAC_Tour") and workspace.RAC_Tour:FindFirstChild("NorthEast2") and workspace.RAC_Tour.NorthEast2:GetAttribute("NE2Ready")))
end
while not ready() and os.clock() - t0 < 150 do task.wait(0.5) end
task.wait(2) -- let RacNorthEast2Jay and the room builders finish their own passes
print(("NE2|OPENINGS start after %.1fs (ready=%s)"):format(os.clock() - t0, tostring(ready() and true or false)))

local store = ServerStorage:FindFirstChild("RacNE2Displaced")
if not store then store = Instance.new("Folder"); store.Name = "RacNE2Displaced"; store.Parent = ServerStorage end
local tour = workspace:FindFirstChild("RAC_Tour")
local ne2 = tour and tour:FindFirstChild("NorthEast2")

local function isChar(p)
	local m = p:FindFirstAncestorOfClass("Model")
	while m do
		if m:FindFirstChildOfClass("Humanoid") then return true end
		m = m:FindFirstAncestorOfClass("Model")
	end
	return false
end
local function worldBox(p)
	local cf, s = p.CFrame, p.Size
	local r, u, l = cf.RightVector, cf.UpVector, cf.LookVector
	local h = Vector3.new(
		math.abs(r.X) * s.X / 2 + math.abs(u.X) * s.Y / 2 + math.abs(l.X) * s.Z / 2,
		math.abs(r.Y) * s.X / 2 + math.abs(u.Y) * s.Y / 2 + math.abs(l.Y) * s.Z / 2,
		math.abs(r.Z) * s.X / 2 + math.abs(u.Z) * s.Y / 2 + math.abs(l.Z) * s.Z / 2)
	return cf.Position - h, cf.Position + h
end
-- exact oriented-box vs world-aligned box (separating axis), CanQuery/CanCollide ignored
local function obbOverlap(p, bmin, bmax)
	local c = (bmin + bmax) / 2
	local hav = { (bmax.X - bmin.X) / 2, (bmax.Y - bmin.Y) / 2, (bmax.Z - bmin.Z) / 2 }
	local A = { Vector3.xAxis, Vector3.yAxis, Vector3.zAxis }
	local cf = p.CFrame
	local B = { cf.XVector, cf.YVector, cf.ZVector }
	local hbv = { p.Size.X / 2, p.Size.Y / 2, p.Size.Z / 2 }
	local T = cf.Position - c
	local axes = { A[1], A[2], A[3], B[1], B[2], B[3] }
	for i = 1, 3 do for j = 1, 3 do local x = A[i]:Cross(B[j]); if x.Magnitude > 1e-4 then table.insert(axes, x.Unit) end end end
	for _, L in ipairs(axes) do
		local ra, rb = 0, 0
		for i = 1, 3 do ra += hav[i] * math.abs(A[i]:Dot(L)); rb += hbv[i] * math.abs(B[i]:Dot(L)) end
		if math.abs(T:Dot(L)) > ra + rb + 1e-3 then return false end
	end
	return true
end
local function describe(p)
	local mn, mx = worldBox(p)
	return ("%s (%s %.1fx%.1fx%.1f x %.2f..%.2f y %.2f..%.2f z %.2f..%.2f collide=%s query=%s transp=%.2f color %d,%d,%d)"):format(p:GetFullName(), p.ClassName,
		p.Size.X, p.Size.Y, p.Size.Z, mn.X, mx.X, mn.Y, mx.Y, mn.Z, mx.Z, tostring(p.CanCollide), tostring(p.CanQuery), p.Transparency,
		math.floor(p.Color.R * 255 + 0.5), math.floor(p.Color.G * 255 + 0.5), math.floor(p.Color.B * 255 + 0.5))
end
local function isPlainBox(p)
	return p.ClassName == "Part" and p.Shape == Enum.PartType.Block and not p:FindFirstChildWhichIsA("DataModelMesh")
end
local function aligned(p)
	for _, v in ipairs({ p.CFrame.RightVector, p.CFrame.UpVector, p.CFrame.LookVector }) do
		if math.max(math.abs(v.X), math.abs(v.Y), math.abs(v.Z)) < 0.9995 then return false end
	end
	return true
end
local displaced = 0
local function splitAround(p, cmin, cmax)
	local mn, mx = worldBox(p)
	local lo = { math.max(mn.X, cmin.X), math.max(mn.Y, cmin.Y), math.max(mn.Z, cmin.Z) }
	local hi = { math.min(mx.X, cmax.X), math.min(mx.Y, cmax.Y), math.min(mx.Z, cmax.Z) }
	for i = 1, 3 do if lo[i] >= hi[i] - 0.01 then return nil end end
	local a, b = { mn.X, mn.Y, mn.Z }, { mx.X, mx.Y, mx.Z }
	local keep = {}
	for i = 1, 3 do
		if lo[i] - a[i] > 0.05 then local bb, bt = table.clone(a), table.clone(b); bt[i] = lo[i]; table.insert(keep, { bb, bt }) end
		if b[i] - hi[i] > 0.05 then local bb, bt = table.clone(a), table.clone(b); bb[i] = hi[i]; table.insert(keep, { bb, bt }) end
		a[i], b[i] = lo[i], hi[i]
	end
	local parent = p.Parent
	for _, bx in ipairs(keep) do
		local q = p:Clone()
		for _, ch in ipairs(q:GetChildren()) do
			if ch:IsA("JointInstance") or ch:IsA("WeldConstraint") or ch:IsA("Constraint") then ch:Destroy() end
		end
		q.Anchored = true
		q.Size = Vector3.new(bx[2][1] - bx[1][1], bx[2][2] - bx[1][2], bx[2][3] - bx[1][3])
		q.CFrame = CFrame.new((bx[1][1] + bx[2][1]) / 2, (bx[1][2] + bx[2][2]) / 2, (bx[1][3] + bx[2][3]) / 2)
		q:SetAttribute("RacNE2SplitFrom", p:GetFullName())
		q.Parent = parent
	end
	p:SetAttribute("RacNE2From", p:GetFullName())
	p.Parent = store
	displaced += 1
	return #keep
end
local function csg(p, cmin, cmax)
	if not GeometryService then return false, "no GeometryService" end
	local cutter = Instance.new("Part")
	cutter.Anchored = true; cutter.CanCollide = false; cutter.CanQuery = false; cutter.CanTouch = false; cutter.Transparency = 1
	cutter.Size = cmax - cmin; cutter.CFrame = CFrame.new((cmin + cmax) / 2)
	local st = { done = false }
	task.spawn(function()
		local ok, r = pcall(function()
			return GeometryService:SubtractAsync(p, { cutter }, { CollisionFidelity = Enum.CollisionFidelity.PreciseConvexDecomposition, SplitApart = false })
		end)
		if ok and type(r) == "table" then r = r[1] end
		if st.done then if ok and typeof(r) == "Instance" then r:Destroy() end return end
		st.done, st.ok, st.r = true, ok, r
	end)
	local t = os.clock()
	while not st.done and os.clock() - t < CSG_TIMEOUT do task.wait(0.05) end
	cutter:Destroy()
	if not st.done then st.done = true; return false, "timeout" end
	if not st.ok or typeof(st.r) ~= "Instance" then return false, tostring(st.r) end
	local res = st.r
	res.Name = p.Name; res.Anchored = true
	res.CanCollide = p.CanCollide; res.CanTouch = p.CanTouch; res.CastShadow = p.CastShadow
	res.CollisionGroup = p.CollisionGroup; res.Transparency = p.Transparency
	pcall(function() res.CanQuery = p.CanQuery end)
	if not p:IsA("MeshPart") then pcall(function() res.UsePartColor = true end); res.Color = p.Color; res.Material = p.Material end
	for _, ch in ipairs(p:GetChildren()) do
		if ch:IsA("SurfaceAppearance") or ch:IsA("Decal") or ch:IsA("Texture") then pcall(function() ch:Clone().Parent = res end) end
	end
	res:SetAttribute("RacNE2CutFrom", p:GetFullName())
	res.Parent = p.Parent
	p.Parent = store
	displaced += 1
	return true, "carved"
end
-- does part p have real geometry inside the volume? box Parts: exact. Others: rays with CanQuery switched on for p.
local function geometryIn(p, vmin, vmax, axis)
	if isPlainBox(p) then return obbOverlap(p, vmin, vmax) and 1 or 0 end
	if not obbOverlap(p, vmin, vmax) then return 0 end
	local q = p.CanQuery
	pcall(function() p.CanQuery = true end)
	local rp = RaycastParams.new()
	rp.FilterType = Enum.RaycastFilterType.Include
	rp.FilterDescendantsInstances = { p }
	rp.RespectCanCollide = false
	local hits = 0
	for _, fy in ipairs({ 0.15, 0.4, 0.65, 0.85 }) do
		for _, fw in ipairs({ 0.15, 0.5, 0.85 }) do
			local y = vmin.Y + (vmax.Y - vmin.Y) * fy
			local o, d
			if axis == "X" then
				local z = vmin.Z + (vmax.Z - vmin.Z) * fw
				o, d = Vector3.new(vmin.X - 0.02, y, z), Vector3.new(vmax.X - vmin.X + 0.04, 0, 0)
			else
				local x = vmin.X + (vmax.X - vmin.X) * fw
				o, d = Vector3.new(x, y, vmin.Z - 0.02), Vector3.new(0, 0, vmax.Z - vmin.Z + 0.04)
			end
			if workspace:Raycast(o, d, rp) or workspace:Raycast(o + d, -d, rp) then hits += 1 end
		end
	end
	pcall(function() p.CanQuery = q end)
	return hits
end

---------------------------------------------------------------- 1) find the hinged units in the strip
local function isLeafName(n)
	n = string.lower(n)
	return string.find(n, "door", 1, true) or string.find(n, "leaf", 1, true) or string.find(n, "slab", 1, true) or string.find(n, "window", 1, true) or string.find(n, "panel", 1, true)
end
local units = {}
local seen = {}
local function addUnit(m, why)
	if seen[m] or not m:IsA("Model") or m:FindFirstChildOfClass("Humanoid") then return end
	if ne2 and m:IsDescendantOf(ne2) then return end
	local ok, cf, size = pcall(function() local c, s = m:GetBoundingBox(); return c, s end)
	if not ok then return end
	local mn, mx = cf.Position - size / 2, cf.Position + size / 2
	-- world-aligned bbox of the model (its pivot may be rotated)
	local amin, amax = Vector3.new(math.huge, math.huge, math.huge), Vector3.new(-math.huge, -math.huge, -math.huge)
	for _, d in ipairs(m:GetDescendants()) do
		if d:IsA("BasePart") then local a, b = worldBox(d); amin = amin:Min(a); amax = amax:Max(b) end
	end
	if amin.X == math.huge then return end
	local c = (amin + amax) / 2
	if c.X < STRIP.x0 or c.X > STRIP.x1 + 1 or c.Z < STRIP.z0 or c.Z > STRIP.z1 then return end
	seen[m] = true
	table.insert(units, { m = m, amin = amin, amax = amax, why = why })
end
local ga = workspace:FindFirstChild("GameAdditions")
local lc = ga and ga:FindFirstChild("LynnClosets")
if lc then for _, u in ipairs(lc:GetChildren()) do addUnit(u, "LynnClosets") end end
-- any other model in the strip that carries a hinged leaf (frame + leaf), e.g. a RacRooms entry
for _, d in ipairs(workspace:GetDescendants()) do
	if d:IsA("BasePart") and isLeafName(d.Name) and not isChar(d) then
		local a, b = worldBox(d)
		local c = (a + b) / 2
		if c.X > STRIP.x0 and c.X < STRIP.x1 + 1 and c.Z > STRIP.z0 and c.Z < STRIP.z1 and (b.Y - a.Y) > 5 then
			local m = d:FindFirstAncestorWhichIsA("Model")
			if m and m ~= workspace and not (lc and m:IsDescendantOf(lc) and m.Parent ~= lc) then addUnit(m, "leaf " .. d.Name) end
		end
	end
end
dbg(("NE2|OPENINGS %d unit(s) in the hallway strip x %.0f..%.1f z %.0f..%.0f"):format(#units, STRIP.x0, STRIP.x1, STRIP.z0, STRIP.z1))

---------------------------------------------------------------- 2) empty each unit's interior
local all = {}
for _, d in ipairs(workspace:GetDescendants()) do
	if d:IsA("BasePart") and not d:IsA("Terrain") and not isChar(d) then table.insert(all, d) end
end
for _, u in ipairs(units) do
	local amin, amax = u.amin, u.amax
	local sx, sz = amax.X - amin.X, amax.Z - amin.Z
	-- the unit opens toward the hallway (-X); its inside runs from the frame plane to the back of its box, never past the real wall
	local axis = (sz >= sx * 0.6 or amin.X < STRIP.x1) and "X" or "Z"
	local vmin, vmax
	if axis == "X" then
		local fx = amin.X - 0.6 -- include anything standing in the opening in front of the frame plane (a wall slab poking out)
		local bx = math.min(math.max(amax.X - 0.3, fx + 2.5), REAL_WALL_X)
		vmin = Vector3.new(fx, amin.Y + 0.25, amin.Z + 0.4)
		vmax = Vector3.new(bx, math.min(amax.Y - 0.5, amin.Y + 7.6), amax.Z - 0.4)
	else
		vmin = Vector3.new(amin.X + 0.4, amin.Y + 0.25, amin.Z + 0.35)
		vmax = Vector3.new(amax.X - 0.4, math.min(amax.Y - 0.5, amin.Y + 7.6), amax.Z - 0.3)
	end
	dbg(("NE2|SEETHRU-UNIT %s (%s) box x %.2f..%.2f y %.2f..%.2f z %.2f..%.2f | inside x %.2f..%.2f y %.2f..%.2f z %.2f..%.2f"):format(
		u.m:GetFullName(), u.why, amin.X, amax.X, amin.Y, amax.Y, amin.Z, amax.Z, vmin.X, vmax.X, vmin.Y, vmax.Y, vmin.Z, vmax.Z))
	for _, d in ipairs(u.m:GetDescendants()) do
		if d:IsA("BasePart") then dbg("NE2|SEETHRU-PART " .. describe(d)) end
	end
	u.vmin, u.vmax, u.axis = vmin, vmax, axis
	for _, p in ipairs(all) do
		if p.Parent and not p:IsDescendantOf(u.m) and not (ne2 and p:IsDescendantOf(ne2)) and (p.Transparency < 0.95 or p.CanCollide) then
			local g = geometryIn(p, vmin, vmax, axis)
			if g > 0 then
				local desc = describe(p)
				local mx = math.max(p.Size.X, p.Size.Y, p.Size.Z)
				local mn0, mx0 = worldBox(p)
				if mx0.Y < vmin.Y + 0.35 then
					dbg(("NE2|SEETHRU-KEEP %s floor-level, left"):format(desc))
				elseif isPlainBox(p) and aligned(p) then
					local n = splitAround(p, vmin, vmax)
					dbg(("NE2|SEETHRU-CUT %s -> split, %s piece(s) kept, original in ServerStorage.RacNE2Displaced"):format(desc, tostring(n)))
				elseif mx <= MESH_MAX then
					local ok, why = csg(p, vmin, vmax)
					dbg(("NE2|SEETHRU-CUT %s -> SubtractAsync %s"):format(desc, ok and "carved, original displaced" or ("FAILED " .. why)))
				else
					dbg(("NE2|SEETHRU-BIG %s has geometry in the unit (%d ray hits), over %d studs, not cut"):format(desc, g, MESH_MAX))
				end
			end
		end
	end
end

---------------------------------------------------------------- 3) verify every unit, our own NE2 parts included
local fresh = {}
for _, d in ipairs(workspace:GetDescendants()) do
	if d:IsA("BasePart") and not d:IsA("Terrain") and not isChar(d) then table.insert(fresh, d) end
end
for _, u in ipairs(units) do
	local still = {}
	local vmin = u.vmin + Vector3.new(0.05, 0.3, 0.05)
	local vmax = u.vmax - Vector3.new(0.05, 0.05, 0.05)
	for _, p in ipairs(fresh) do
		if p.Parent and not p:IsDescendantOf(u.m) and (p.Transparency < 0.95 or p.CanCollide) then
			local g = geometryIn(p, vmin, vmax, u.axis)
			if g > 0 then table.insert(still, p:GetFullName() .. ((ne2 and p:IsDescendantOf(ne2)) and " (ours)" or "") .. (isPlainBox(p) and "" or (" (" .. g .. " ray hits)"))) end
		end
	end
	-- the unit's own parts standing in its inside (a back panel behind the leaf) are reported, not removed
	local own = {}
	for _, p in ipairs(u.m:GetDescendants()) do
		if p:IsA("BasePart") and p.Transparency < 0.95 and not isLeafName(p.Name) then
			local a, b = worldBox(p)
			local spanW = u.axis == "X" and (math.min(b.Z, vmax.Z) - math.max(a.Z, vmin.Z)) / (vmax.Z - vmin.Z) or (math.min(b.X, vmax.X) - math.max(a.X, vmin.X)) / (vmax.X - vmin.X)
			local spanH = (math.min(b.Y, vmax.Y) - math.max(a.Y, vmin.Y)) / (vmax.Y - vmin.Y)
			if obbOverlap(p, vmin, vmax) and spanW > 0.7 and spanH > 0.7 then table.insert(own, p:GetFullName()) end
		end
	end
	if #own > 0 then dbg(("NE2|SEETHRU-OWNPANEL %s its own part(s) fill the inside: %s (not removed; place-authored unit)"):format(u.m:GetFullName(), table.concat(own, ", "))) end
	if #still == 0 and #own == 0 then
		dbg(("NE2|SEETHRU %s OPEN (inside x %.2f..%.2f z %.2f..%.2f is empty; brute force, CanQuery ignored, our parts included)"):format(u.m:GetFullName(), vmin.X, vmax.X, vmin.Z, vmax.Z))
	else
		local all2 = table.clone(still)
		for _, s in ipairs(own) do table.insert(all2, s .. " (unit's own)") end
		dbg(("NE2|SEETHRU %s STILL %s"):format(u.m:GetFullName(), table.concat(all2, ", ")))
	end
end
dbg(("NE2|OPENINGS done: %d unit(s), %d original(s) displaced, %.1fs"):format(#units, displaced, os.clock() - t0))
