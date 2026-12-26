-- Script (RunContext = Server): ReplicatedStorage/JayModules/RacNorthEast2Measure  (added by Grok Bot, Dec 16 2026, 8:10 PM)
-- Measurement only. It hides nothing, builds nothing and leaves every property as it found it.
-- Why: EditableMesh is off for this experience, so the plan is hide-and-rebuild. Before hiding any RAC building chunk
-- we need to know which chunk draws the hallway wall at the office entrance and what else that chunk draws.
-- Prints:
--   NE2|CHUNK      every RAC_Tour building chunk: size, position, rotation, world bounds, mesh, collision settings
--   NE2|FACEGRID   per chunk, which of 110 rays across the entrance face (x 110 -> 124.5, z -71.4..-66.7, y 0.4..7.6) hit it
--   NE2|DRAWS      per chunk, a 2-stud sample of floor 1: floor cells (down rays), ceiling cells (up rays), wall hits
--   NE2|GAP        real openings in the building meshes around the office (rays both ways, every height clear)
--   NE2|MEASURE done
-- Caveat (printed too): rays hit the chunks' collision hulls (PreciseConvexDecomposition), not their drawn triangles.
-- No lights, no GUI, no Lighting changes, no names containing the d-word.
-- Off: measurement only. The office build does not read these rays, and the scan briefly flips CanQuery on the building chunks.
if true then
	return
end

-- NE2 debug log flag (Dec 21 2026): chatty NE2 debug prints are off by default. Turn them back on with
-- workspace attribute NE2Debug = true (Studio: Workspace > Attributes), or set NE2_DEBUG = true here.
local NE2_DEBUG = false
local function dbg(...)
	if NE2_DEBUG or workspace:GetAttribute("NE2Debug") == true then print(...) end
end
local root = workspace:WaitForChild("RAC_Tour", 120)
if not root then print("NE2|MEASURE no Workspace.RAC_Tour after 120 s") return end
task.wait(8) -- let RacNorthEast2 and the floor scripts finish first

local building = root:FindFirstChild("1st_fl__weight_area__uvd_v3_2#2068")
if not building then print("NE2|MEASURE no building model 1st_fl__weight_area__uvd_v3_2#2068; nothing measured, nothing changed") return end
local chunks = {}
for _, p in ipairs(root:GetDescendants()) do
	if p:IsA("BasePart") then
		local s = p.Size
		-- 8:20 PM: only the building model. Scanning every RAC_Tour part (1269 parts) made this script hit the
		-- execution-time limit before it restored CanQuery.
		if p:IsDescendantOf(building) and math.max(s.X, s.Y, s.Z) >= 15 and not p:IsDescendantOf(workspace.Terrain) then
			table.insert(chunks, p)
		end
	end
end
table.sort(chunks, function(a, b) return a:GetFullName() < b:GetFullName() end)

local function bounds(p)
	local cf, hs = p.CFrame, p.Size / 2
	local ext = Vector3.new(
		math.abs(cf.XVector.X) * hs.X + math.abs(cf.YVector.X) * hs.Y + math.abs(cf.ZVector.X) * hs.Z,
		math.abs(cf.XVector.Y) * hs.X + math.abs(cf.YVector.Y) * hs.Y + math.abs(cf.ZVector.Y) * hs.Z,
		math.abs(cf.XVector.Z) * hs.X + math.abs(cf.YVector.Z) * hs.Y + math.abs(cf.ZVector.Z) * hs.Z)
	return cf.Position - ext, cf.Position + ext
end
local function short(p)
	return (p.Name:gsub("^1st_fl__weight_area__uvd_v2__", ""))
end

for _, p in ipairs(chunks) do
	local a, b = bounds(p)
	local rx, ry, rz = p.CFrame:ToOrientation()
	local mesh = p:IsA("MeshPart") and p.MeshId or p.ClassName
	local fid = p:IsA("MeshPart") and tostring(p.CollisionFidelity) or "-"
	dbg(("NE2|CHUNK %s size %.2fx%.2fx%.2f pos %.2f,%.2f,%.2f rot %.0f,%.0f,%.0f bounds x %.2f..%.2f y %.2f..%.2f z %.2f..%.2f mesh %s transp %.2f collide %s query %s touch %s fidelity %s"):format(
		p:GetFullName(), p.Size.X, p.Size.Y, p.Size.Z, p.Position.X, p.Position.Y, p.Position.Z,
		math.deg(rx), math.deg(ry), math.deg(rz), a.X, b.X, a.Y, b.Y, a.Z, b.Z, tostring(mesh), p.Transparency,
		tostring(p.CanCollide), tostring(p.CanQuery), tostring(p.CanTouch), fid))
end
dbg("NE2|MEASURE note: every ray below hits collision hulls (PreciseConvexDecomposition), not drawn triangles; a hull can fill a concave spot the mesh leaves open, and a ray that starts inside a hull does not see that hull")

local oldQ = {}
local restored = false
local function restoreQ()
	if restored then return end
	restored = true
	local bad = 0
	for _, p in ipairs(chunks) do
		pcall(function() p.CanQuery = oldQ[p] end)
		if p.CanQuery ~= oldQ[p] then bad += 1 end
	end
	dbg(("NE2|MEASURE CanQuery restored on %d chunk(s), %d mismatch(es)"):format(#chunks, bad))
end
game:BindToClose(restoreQ)
for _, p in ipairs(chunks) do oldQ[p] = p.CanQuery; pcall(function() p.CanQuery = true end) end
local ok, err = pcall(function()
	local function params(list)
		local rp = RaycastParams.new()
		rp.FilterType = Enum.RaycastFilterType.Include
		rp.FilterDescendantsInstances = list
		rp.RespectCanCollide = false
		return rp
	end
	local rpAll = params(chunks)

	-- 1. entrance face grid, per chunk
	for _, c in ipairs(chunks) do
		local rp = params({ c })
		local n, tot = 0, 0
		local mnx, mxx, mny, mxy, mnz, mxz = math.huge, -math.huge, math.huge, -math.huge, math.huge, -math.huge
		for iy = 0, 9 do
			local y = 0.4 + iy * 0.8
			for iz = 0, 10 do
				local z = -71.4 + iz * 0.47
				tot += 1
				local h = workspace:Raycast(Vector3.new(110, y, z), Vector3.new(14.5, 0, 0), rp)
				if h then
					n += 1
					mnx, mxx = math.min(mnx, h.Position.X), math.max(mxx, h.Position.X)
					mny, mxy = math.min(mny, y), math.max(mxy, y)
					mnz, mxz = math.min(mnz, z), math.max(mxz, z)
				end
			end
		end
		if n > 0 then
			dbg(("NE2|FACEGRID officeEntrance %s hits %d/%d first-hit x %.2f..%.2f over y %.1f..%.1f z %.2f..%.2f"):format(short(c), n, tot, mnx, mxx, mny, mxy, mnz, mxz))
		else
			dbg(("NE2|FACEGRID officeEntrance %s hits 0/%d"):format(short(c), tot))
		end
	end

	-- 2. what each chunk draws on floor 1 (x 100..166, z -124..-24, 2-stud cells)
	for _, c in ipairs(chunks) do
		local rp = params({ c })
		local fl, ce, cells = 0, 0, 0
		local fy0, fy1, cy0, cy1 = math.huge, -math.huge, math.huge, -math.huge
		local fx0, fx1, fz0, fz1 = math.huge, -math.huge, math.huge, -math.huge
		local cx0, cx1, cz0, cz1 = math.huge, -math.huge, math.huge, -math.huge
		for x = 101, 165, 2 do
			task.wait()
			for z = -123, -25, 2 do
				cells += 1
				local d = workspace:Raycast(Vector3.new(x, 7.9, z), Vector3.new(0, -9, 0), rp)
				if d and d.Position.Y < 1.5 then
					fl += 1
					fy0, fy1 = math.min(fy0, d.Position.Y), math.max(fy1, d.Position.Y)
					fx0, fx1, fz0, fz1 = math.min(fx0, x), math.max(fx1, x), math.min(fz0, z), math.max(fz1, z)
				end
				local u = workspace:Raycast(Vector3.new(x, 0.5, z), Vector3.new(0, 12, 0), rp)
				if u and u.Position.Y > 6 then
					ce += 1
					cy0, cy1 = math.min(cy0, u.Position.Y), math.max(cy1, u.Position.Y)
					cx0, cx1, cz0, cz1 = math.min(cx0, x), math.max(cx1, x), math.min(cz0, z), math.max(cz1, z)
				end
			end
		end
		local wh, wx = 0, {}
		for _, y in ipairs({ 1.5, 6 }) do
			for z = -123, -25, 1 do
				local o = Vector3.new(99, y, z)
				for _ = 1, 30 do
					if o.X >= 167 then break end
					local h = workspace:Raycast(o, Vector3.new(167 - o.X, 0, 0), rp)
					if not h then break end
					wh += 1
					local k = math.floor(h.Position.X + 0.5)
					wx[k] = (wx[k] or 0) + 1
					o = h.Position + Vector3.new(0.3, 0, 0)
				end
			end
		end
		local top = {}
		for k, v in pairs(wx) do if v >= 6 then table.insert(top, { k, v }) end end
		table.sort(top, function(a, b) return a[2] > b[2] end)
		local tl = {}
		for i = 1, math.min(10, #top) do table.insert(tl, ("x%d:%d"):format(top[i][1], top[i][2])) end
		dbg(("NE2|DRAWS %s floor %d/%d cells%s | ceiling %d/%d cells%s | wall hits along x at y 1.5/6: %d, busiest x %s"):format(short(c),
			fl, cells, fl > 0 and (" y %.2f..%.2f x %d..%d z %d..%d"):format(fy0, fy1, fx0, fx1, fz0, fz1) or "",
			ce, cells, ce > 0 and (" y %.2f..%.2f x %d..%d z %d..%d"):format(cy0, cy1, cx0, cx1, cz0, cz1) or "",
			wh, #tl > 0 and table.concat(tl, " ") or "-"))
	end

	-- 3. real openings in the building meshes around the office (both ray directions clear at every height)
	local heights = { 0.8, 2.5, 4.5, 6.5 }
	local function clear(a, b)
		return workspace:Raycast(a, b - a, rpAll) == nil and workspace:Raycast(b, a - b, rpAll) == nil
	end
	local function scan(face, from, to, step, mk)
		local runs, s0, last = {}, nil, nil
		local t = from
		while t <= to + 1e-6 do
			if math.floor((t - from) / step) % 40 == 0 then task.wait() end
			local allClear = true
			for _, y in ipairs(heights) do
				local a, b = mk(t, y)
				if not clear(a, b) then allClear = false break end
			end
			if allClear then
				if not s0 then s0 = t end
				last = t
			elseif s0 then
				table.insert(runs, { s0, last }); s0 = nil
			end
			t += step
		end
		if s0 then table.insert(runs, { s0, last }) end
		local n = 0
		for _, r in ipairs(runs) do
			local w = r[2] - r[1] + step
			if w >= 2 then
				n += 1
				dbg(("NE2|GAP %s %.2f..%.2f width %.2f (clear both ways at y 0.8/2.5/4.5/6.5)"):format(face, r[1], r[2], w))
			end
		end
		dbg(("NE2|GAPSCAN %s done, %d opening(s) at least 2 studs wide"):format(face, n))
	end
	-- office west wall / hallway face (hallway x 110 <-> office x 124), along z
	scan("west(hallway) z", -105, -55, 0.25, function(z, y) return Vector3.new(110, y, z), Vector3.new(124, y, z) end)
	-- office north wall (z -54.6), along x
	scan("north z-54.6 x", 121, 154, 0.25, function(x, y) return Vector3.new(x, y, -60), Vector3.new(x, y, -49) end)
	-- office south wall (z -105.4), along x
	scan("south z-105.4 x", 121, 154, 0.25, function(x, y) return Vector3.new(x, y, -100), Vector3.new(x, y, -111) end)
	-- office east wall (x 154.9), along z
	scan("east x154.9 z", -105, -55, 0.25, function(z, y) return Vector3.new(150, y, z), Vector3.new(160, y, z) end)
	-- the hallway's own west side, for reference (x 103 <-> 110)
	scan("hallway-west x103 z", -122, -55, 0.25, function(z, y) return Vector3.new(110, y, z), Vector3.new(101, y, z) end)
end)
restoreQ()
print(("NE2|MEASURE done %s, %d chunk(s)"):format(ok and "ok" or ("ERROR " .. tostring(err)), #chunks))
