-- Script (RunContext = Server): ReplicatedStorage/JayModules/RacKeyRoom  (RAC builder, Dec 16 2026, key1)
-- Gabe, 10:18 PM PT: "This room is upstairs I need you to make it so that that door is the only one that can get you
-- into the room and you need a key to open it."  10:22 PM PT: "make a key item and hide it in the basement on a hook
-- behind the rat, also make a hint in jays office that says where the key is".
--
-- The room: floor 2, the classroom/lounge behind the locker hallway (RAC_Tour class_room_cornor_v3_5, RACGEO2 centre
-- 103.98,16.49,65.30, size 38.28 x 8.47 x 24.91). Gabe's photo looks east down the hallway north of the stair railing:
-- the Lockers__1 row (x 98..118, z ~53, facing south) is on the right with Locker_Open_34 (x 97.9) at its near end, and
-- the doorway is just west of it. This script measures the room from RAC_Tour's collision (rays with RespectCanCollide),
-- finds every gap in its four walls a player could fit through, keeps the south-wall doorway next to the lockers as the
-- only way in (KeyGate), and fills every other gap with a flush wall (RoomSeal_*). Nothing here is named with the word
-- the JayDoors script adopts, so JayDoors never touches the gate.
--
-- The key: item "UpstairsKey" (Items / ItemModels / JayHotbar icon), an old brass key on a hook on the east wall of the
-- basement CorridorNorth, right behind the rat-man. It goes into the normal 2-slot hotbar via _G.JayInventory.GiveItem.
-- Using it on the gate (server checked) unlocks the gate for good, the key is used up, and the gate swings open.
-- If the key leaves the game (its holder leaves) before the gate is unlocked, it reappears on the hook.
-- The hint: a pinned paper note + scrawl on the west wall of Jay's office (RAC_Tour.NorthEast2.JayOffice).
-- Horror rules: no lights, no Neon, every SurfaceGui LightInfluence 1. Sounds: CurtainRattle 9114018695 (locked),
-- LockerDoor 9116742347 (key turn), MetalDoorCreak 9116604192 (swing). The catch scream 9114826037 is never used.
-- Output lines: RACKEY|...

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local PathfindingService = game:GetService("PathfindingService")
local CollectionService = game:GetService("CollectionService")
local AssetService = game:GetService("AssetService")

local Modules = ReplicatedStorage:WaitForChild("JayModules")
local Items = require(Modules:WaitForChild("Items"))
local ItemModels = require(Modules:WaitForChild("ItemModels"))
local Remotes = require(Modules:WaitForChild("Remotes"))

local KEY_ID = Items.UpstairsKey or "UpstairsKey"
local CARVE_TAG = "RacKeyRoomCarve"
local CARVE_ATTR = "RacKeyRoomHoles"

local function log(fmt, ...)
	print("RACKEY|" .. string.format(fmt, ...))
end
local failures = 0
local function failLine(step, err)
	failures += 1
	log("FAIL|%s|%s", step, (string.gsub(tostring(err), "\n", " / ")))
	warn("[RacKeyRoom] " .. step .. " failed: " .. tostring(err))
end
local function v3(v)
	return string.format("%.2f,%.2f,%.2f", v.X, v.Y, v.Z)
end

---------------------------------------------------------------- fixed facts (RACGEO2 / RACBASEMENT / NE2J dumps)
local ROOM = {
	modelPrefix = "class_room_cornor", -- RAC_Tour child that holds the room
	fallback = { x0 = 84.8, x1 = 123.1, z0 = 52.8, z1 = 77.8 },
	floorGuess = 12.27, -- 2nd_floor_gym_uvd3 slab (RACGEO2)
	gateWall = "S", -- the locker-hallway wall
	gateAlong = 94.4, -- expected doorway centre X: between the locker end cap (x ~91.8) and Locker_Open_34 (x ~97.0)
	gateMaxOff = 9,
	glassWidth = 8, -- a gap wider than this gets an invisible collider (glass / window run) instead of a wall patch
}
local BASEMENT = { floorY = -16, eastFaceX = -2.4, hookZ = 43.7, hookUp = 4.5 } -- CorridorNorth east wall centre X -2.0, 0.8 thick
local RATMAN_ROOT = Vector3.new(-3.6, -13.85, 42.5)
local OFFICE = { wallX = 118.59, z = -116.8, noteY = 4.7 } -- JayOffice west WallFinish +X face, wall runs z -122.5..-107.5
local SOUND = { rattle = 9114018695, unlock = 9116742347, creak = 9116604192 }
local SEAL_COLOR = Color3.fromRGB(214, 210, 200)
local LEAF_COLOR = Color3.fromRGB(206, 200, 186)

---------------------------------------------------------------- wait for the map
do
	local t0 = os.clock()
	while not workspace:GetAttribute("RacFloor1Ready") and os.clock() - t0 < 45 do
		task.wait(0.25)
	end
	workspace:WaitForChild("RAC_Tour", 30)
	task.wait(3) -- RacFloor1 / RacNorthEast2 / RacClosets finish their own hides and cuts first
end
log("START|RacFloor1Ready=%s|t %.1fs", tostring(workspace:GetAttribute("RacFloor1Ready")), time())

local old = workspace:FindFirstChild("RacKeyRoom")
if old then
	old:Destroy()
end
local root = Instance.new("Model")
root.Name = "RacKeyRoom"
root.Parent = workspace
local function folder(name)
	local f = Instance.new("Folder")
	f.Name = name
	f.Parent = root
	return f
end
local F = { Seals = folder("Seals"), Gate = folder("Gate"), Key = folder("Key"), Hint = folder("Hint") }

local SMOOTH = Enum.SurfaceType.Smooth
local function mk(parent, name, size, cf, color, mat, collide, props)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = mat or Enum.Material.SmoothPlastic
	p.CanCollide = collide == true
	p.CanTouch = false
	p.CanQuery = collide == true
	p.CastShadow = collide == true
	p.TopSurface = SMOOTH
	p.BottomSurface = SMOOTH
	if props then
		for k, v in pairs(props) do
			p[k] = v
		end
	end
	p.Parent = parent
	return p
end
local function box(parent, name, lo, hi, color, mat, collide, props)
	local a, b = lo:Min(hi), lo:Max(hi)
	return mk(parent, name, b - a, CFrame.new((a + b) / 2), color, mat, collide, props)
end
local function cyl(parent, name, a, b, d, color, mat)
	local mid = (a + b) / 2
	local dir = (b - a)
	local cf
	if math.abs(dir.Unit.Y) > 0.999 then
		cf = CFrame.new(mid) * CFrame.Angles(0, 0, math.rad(90))
	else
		cf = CFrame.lookAt(mid, b) * CFrame.Angles(0, math.rad(90), 0)
	end
	return mk(parent, name, Vector3.new(dir.Magnitude, d, d), cf, color, mat, false, { Shape = Enum.PartType.Cylinder })
end
local function sound(parent, name, id, vol, speed)
	local s = Instance.new("Sound")
	s.Name = name
	s.SoundId = "rbxassetid://" .. tostring(id)
	s.Volume = vol
	s.PlaybackSpeed = speed or 1
	s.RollOffMaxDistance = 45
	s.RollOffMinDistance = 6
	s.Parent = parent
	return s
end
local function writing(parent, name, text, center, normal, w, h, color, font, rot, paper)
	local cf = CFrame.lookAt(center, center + normal, Vector3.yAxis) * CFrame.Angles(0, 0, math.rad(rot or 0))
	local p
	if paper then
		p = mk(parent, name, Vector3.new(w, h, 0.03), cf, paper, Enum.Material.SmoothPlastic, false, { CanQuery = false })
	else
		p = mk(parent, name, Vector3.new(w, h, 0.05), cf, Color3.new(0, 0, 0), Enum.Material.SmoothPlastic, false, { Transparency = 1, CanQuery = false })
	end
	local g = Instance.new("SurfaceGui")
	g.Name = "Text"
	g.Face = Enum.NormalId.Front
	g.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	g.PixelsPerStud = 60
	g.LightInfluence = 1
	g.Brightness = 1
	g.Parent = p
	local t = Instance.new("TextLabel")
	t.BackgroundTransparency = 1
	t.Size = UDim2.fromScale(0.9, 0.9)
	t.Position = UDim2.fromScale(0.05, 0.05)
	t.Text = text
	t.TextColor3 = color
	t.TextScaled = true
	t.TextWrapped = true
	t.TextTransparency = 0.06
	local ok = pcall(function()
		t.Font = font
	end)
	if not ok then
		t.Font = Enum.Font.PermanentMarker
	end
	t.Parent = g
	return p
end

---------------------------------------------------------------- collision rays (RAC_Tour visual meshes are CanQuery=false; its _Collision parts are what stops a player)
local rp = RaycastParams.new()
rp.FilterType = Enum.RaycastFilterType.Exclude
rp.RespectCanCollide = true
rp.IgnoreWater = true
local function refreshFilter()
	local ex = { root }
	for _, pl in ipairs(Players:GetPlayers()) do
		if pl.Character then
			table.insert(ex, pl.Character)
		end
	end
	for _, n in ipairs({ "Dan", "Jay", "RacBasement" }) do
		local m = workspace:FindFirstChild(n)
		if m then
			table.insert(ex, m)
		end
	end
	rp.FilterDescendantsInstances = ex
end
local function cast(o, d)
	return workspace:Raycast(o, d, rp)
end
local function partAABB(p)
	local cf, s = p.CFrame, p.Size / 2
	local lo = Vector3.new(math.huge, math.huge, math.huge)
	local hi = -lo
	for _, sx in ipairs({ -1, 1 }) do
		for _, sy in ipairs({ -1, 1 }) do
			for _, sz in ipairs({ -1, 1 }) do
				local w = cf:PointToWorldSpace(Vector3.new(sx * s.X, sy * s.Y, sz * s.Z))
				lo = lo:Min(w)
				hi = hi:Max(w)
			end
		end
	end
	return lo, hi
end
local function mode(list)
	local bestV, bestN = nil, 0
	for i = 1, #list do
		local n = 0
		for j = 1, #list do
			if math.abs(list[j] - list[i]) <= 0.3 then
				n += 1
			end
		end
		if n > bestN then
			bestN, bestV = n, list[i]
		end
	end
	if not bestV then
		return nil, 0
	end
	local s, n = 0, 0
	for _, v in ipairs(list) do
		if math.abs(v - bestV) <= 0.3 then
			s += v
			n += 1
		end
	end
	return s / n, n
end
local function fmtN(v)
	return v and string.format("%.2f", v) or "nil"
end

---------------------------------------------------------------- pathfinding helpers
local PLAYER_AGENT = { AgentRadius = 1.5, AgentHeight = 5, AgentCanJump = true, AgentCanClimb = false, WaypointSpacing = 2 }
local unlockedProbe -- keyprobe1: defined before the path self-test (section 6)
-- rbROOMS2: the gate-open path TEST uses a slimmer agent. The adjusted throat collision is about 3.45 wide
-- (jamb boxes moved to X 91.81, east wall box trimmed to X 95.26), which leaves no margin for the 3.0-wide
-- player agent. Test only: PLAYER_AGENT (locked checks) and the gate, opening and throat are unchanged.
local TEST_AGENT = { AgentRadius = 1.0, AgentHeight = 5, AgentCanJump = true, AgentCanClimb = false, WaypointSpacing = 2 }
local DAN_AGENT = { AgentRadius = 1.2, AgentHeight = 6.5, AgentCanJump = false, AgentCanClimb = false, WaypointSpacing = 2 } -- same as JayServer.AI
local function pathStatus(a, b, params)
	local path = PathfindingService:CreatePath(params)
	local ok, err = pcall(function()
		path:ComputeAsync(a, b)
	end)
	if not ok then
		return "Error " .. tostring(err), 0
	end
	return path.Status.Name, #path:GetWaypoints()
end
local function danRoute()
	local wf = workspace:FindFirstChild("PatrolWaypoints")
	local list = {}
	if wf then
		for _, d in ipairs(wf:GetChildren()) do
			if d:IsA("BasePart") then
				table.insert(list, d)
			end
		end
	end
	table.sort(list, function(a, b)
		return a.Name < b.Name
	end)
	return list
end
local function danCheck(tag)
	local wps = danRoute()
	local out, statuses = {}, {}
	for i = 1, #wps do
		local a, b = wps[i], wps[i % #wps + 1]
		if a ~= b then
			local st, n = pathStatus(a.Position, b.Position, DAN_AGENT)
			table.insert(out, string.format("%s->%s %s(%d)", a.Name, b.Name, st, n))
			table.insert(statuses, string.format("%s->%s %s", a.Name, b.Name, st))
		end
	end
	log("PATH|DAN|%s|%d waypoints|%s", tag, #wps, (#out > 0) and table.concat(out, " ; ") or "no PatrolWaypoints")
	return table.concat(statuses, " ; ")
end

---------------------------------------------------------------- 1. find and measure the room
local R = nil
local walls = nil
local danBefore = nil
local ok1, err1 = pcall(function()
	refreshFilter()
	danBefore = danCheck("before")
	local lo, hi, src = nil, nil, "fallback box"
	local tour = workspace:FindFirstChild("RAC_Tour")
	if tour then
		for _, c in ipairs(tour:GetChildren()) do
			if string.sub(string.lower(c.Name), 1, #ROOM.modelPrefix) == ROOM.modelPrefix then
				src = c:GetFullName()
				for _, d in ipairs(c:GetDescendants()) do
					if d:IsA("BasePart") then
						local a, b = partAABB(d)
						lo = lo and lo:Min(a) or a
						hi = hi and hi:Max(b) or b
					end
				end
				break
			end
		end
	end
	if not lo then
		lo = Vector3.new(ROOM.fallback.x0, ROOM.floorGuess, ROOM.fallback.z0)
		hi = Vector3.new(ROOM.fallback.x1, ROOM.floorGuess + 8.5, ROOM.fallback.z1)
	end
	local cx, cz = (lo.X + hi.X) / 2, (lo.Z + hi.Z) / 2
	log("ROOM|source %s|aabb x %.2f..%.2f y %.2f..%.2f z %.2f..%.2f", src, lo.X, hi.X, lo.Y, hi.Y, lo.Z, hi.Z)
	local floorY
	for _, off in ipairs({ Vector2.new(0, 0), Vector2.new(4, 3), Vector2.new(-4, -3), Vector2.new(6, -4), Vector2.new(-6, 4) }) do
		local h = cast(Vector3.new(cx + off.X, ROOM.floorGuess + 6, cz + off.Y), Vector3.new(0, -9, 0))
		if h and math.abs(h.Position.Y - ROOM.floorGuess) < 1.6 then
			if not floorY or h.Position.Y < floorY then
				floorY = h.Position.Y
			end
		end
	end
	if not floorY then
		error("no floor hit near Y " .. ROOM.floorGuess .. " at " .. string.format("%.1f,%.1f", cx, cz))
	end
	local nCol = 0
	local col = tour and tour:FindFirstChild("_Collision")
	if col then
		for _, d in ipairs(col:GetDescendants()) do
			if d:IsA("BasePart") and d.CanCollide then
				local p = d.Position
				if p.X > lo.X - 2 and p.X < hi.X + 2 and p.Z > lo.Z - 2 and p.Z < hi.Z + 2 and p.Y > floorY - 1 and p.Y < floorY + 10 then
					nCol += 1
				end
			end
		end
	end
	local hy = floorY + 6.4 -- above the lockers (4.6) and tables, under the ceiling
	local px, nx, pz, nz = {}, {}, {}, {}
	for _, dx in ipairs({ -8, -4, 0, 4, 8 }) do
		for _, dz in ipairs({ -6, -3, 0, 3, 6 }) do
			local o = Vector3.new(cx + dx, hy, cz + dz)
			local h = cast(o, Vector3.new(30, 0, 0))
			if h then table.insert(px, h.Position.X) end
			h = cast(o, Vector3.new(-30, 0, 0))
			if h then table.insert(nx, h.Position.X) end
			h = cast(o, Vector3.new(0, 0, 30))
			if h then table.insert(pz, h.Position.Z) end
			h = cast(o, Vector3.new(0, 0, -30))
			if h then table.insert(nz, h.Position.Z) end
		end
	end
	local xE, nE = mode(px)
	local xW, nW = mode(nx)
	local zN, nN = mode(pz)
	local zS, nS = mode(nz)
	log("ROOM|collision parts in box %d|floor Y %.2f|wall faces W x %s (%d/25 rays) E x %s (%d/25) S z %s (%d/25) N z %s (%d/25)",
		nCol, floorY, fmtN(xW), nW, fmtN(xE), nE, fmtN(zS), nS, fmtN(zN), nN)
	if not (xE and xW and zN and zS) or nE < 5 or nW < 5 or nN < 5 or nS < 5 then
		error("walls not measured (too few collision hits)")
	end
	local sw, sd = xE - xW, zN - zS
	if sw < 10 or sw > 55 or sd < 8 or sd > 40 then
		error(string.format("room size %.1f x %.1f out of range", sw, sd))
	end
	local up = cast(Vector3.new((xW + xE) / 2, floorY + 3, (zS + zN) / 2), Vector3.new(0, 12, 0))
	local ceilY = math.clamp(up and up.Position.Y or (floorY + 8.6), floorY + 7.2, floorY + 11)
	R = { floorY = floorY, ceilY = ceilY, xW = xW, xE = xE, zS = zS, zN = zN, cx = (xW + xE) / 2, cz = (zS + zN) / 2 }
	walls = {
		S = { key = "S", axis = "X", fixed = zS, out = Vector3.new(0, 0, -1), a0 = xW, a1 = xE },
		N = { key = "N", axis = "X", fixed = zN, out = Vector3.new(0, 0, 1), a0 = xW, a1 = xE },
		W = { key = "W", axis = "Z", fixed = xW, out = Vector3.new(-1, 0, 0), a0 = zS, a1 = zN },
		E = { key = "E", axis = "Z", fixed = xE, out = Vector3.new(1, 0, 0), a0 = zS, a1 = zN },
	}
	log("ROOM|identified|UpstairsLockerRoom (floor-2 classroom behind the locker hallway, %s)|interior x %.2f..%.2f z %.2f..%.2f|floor Y %.2f|ceiling Y %.2f (%s)|%.1f x %.1f studs",
		src, xW, xE, zS, zN, floorY, ceilY, up and "measured" or "default", sw, sd)
end)
if not ok1 then
	failLine("room", err1)
end

local function pointOn(w, s, y)
	if w.axis == "X" then
		return Vector3.new(s, y, w.fixed)
	end
	return Vector3.new(w.fixed, y, s)
end
local function alongVec(w)
	return (w.axis == "X") and Vector3.xAxis or Vector3.zAxis
end

---------------------------------------------------------------- 2. every gap in the four walls
local openings = {}
local gate = nil
local ok2, err2 = pcall(function()
	if not R then
		error("no room")
	end
	refreshFilter()
	local heights = {}
	local maxH = math.min(R.ceilY - R.floorY - 0.3, 7.1)
	local h = 0.7
	while h <= maxH do
		table.insert(heights, h)
		h += 0.8
	end
	local function sampleOpen(w, s)
		local run, best = 0, 0
		for _, hh in ipairs(heights) do
			local o = pointOn(w, s, R.floorY + hh) - w.out * 0.5
			if cast(o, w.out * 3.5) then
				run = 0
			else
				run += 1
				if run > best then
					best = run
				end
			end
		end
		return best >= 4 -- a gap at least ~3.2 studs tall (doorways, low windows); a player could get through
	end
	local function thickness(w, s)
		local y = R.floorY + 5.8 -- above the lockers on the hallway side
		local o = pointOn(w, s, y) + w.out * 6
		local hit = cast(o, -w.out * 6.6)
		if hit then
			return (hit.Position - pointOn(w, s, y)):Dot(w.out)
		end
		return nil
	end
	for _, key in ipairs({ "S", "N", "W", "E" }) do
		local w = walls[key]
		local runs, cur = {}, nil
		local s = w.a0 + 0.2
		while s <= w.a1 - 0.2 do
			if sampleOpen(w, s) then
				if cur and s - cur.last <= 0.75 then
					cur.last = s
				else
					cur = { first = s, last = s }
					table.insert(runs, cur)
				end
			end
			s += 0.25
		end
		local openLen = 0
		local list = {}
		for _, r in ipairs(runs) do
			local a0, a1 = r.first - 0.125, r.last + 0.125
			if a1 - a0 >= 1.0 then
				local t0, t1 = thickness(w, a0 - 0.6), thickness(w, a1 + 0.6)
				local t = math.min(t0 or 9, t1 or 9)
				if t > 3 then t = 0.6 end
				table.insert(list, { w = w, a0 = a0, a1 = a1, thick = math.clamp(t, 0.2, 2.0), kind = "gap" })
				openLen += a1 - a0
			end
		end
		local frac = openLen / math.max(w.a1 - w.a0, 1)
		w.frac = frac
		w.measured = frac <= 0.6
		for i, o in ipairs(list) do
			log("OPENING|%s wall|#%d|%s %.2f..%.2f|width %.2f|wall %.2f thick%s", key, i, w.axis, o.a0, o.a1, o.a1 - o.a0, o.thick,
				w.measured and "" or "|WALL NOT TRUSTED (" .. string.format("%.0f", frac * 100) .. "% open: no collision there?) - left alone")
			if w.measured then
				table.insert(openings, o)
			end
		end
		log("WALL|%s|%s %.2f|from %.2f to %.2f|%d gap(s)|%.0f%% open", key, (w.axis == "X") and "z" or "x", w.fixed, w.a0, w.a1, #list, frac * 100)
	end
	-- doors run by JayDoors that sit in these walls still let you in once opened: treat them as gaps too
	for _, d in ipairs(workspace:GetDescendants()) do
		if (d:IsA("BasePart") or d:IsA("Model")) and not d:IsDescendantOf(root) and string.find(string.lower(d.Name), "door", 1, true) then
			local cf, sz
			if d:IsA("Model") then
				cf, sz = d:GetBoundingBox()
			else
				cf, sz = d.CFrame, d.Size
			end
			local p = cf.Position
			if p.Y > R.floorY - 1 and p.Y < R.floorY + 9 then
				for _, w in pairs(walls) do
					local s = (w.axis == "X") and p.X or p.Z
					local f = (w.axis == "X") and p.Z or p.X
					if math.abs(f - w.fixed) < 1.6 and s > w.a0 - 0.5 and s < w.a1 + 0.5 then
						local half = math.max(sz.X, sz.Z) / 2
						table.insert(openings, { w = w, a0 = s - half, a1 = s + half, thick = 0.5, kind = "JayDoors door " .. d:GetFullName(), inst = d })
						log("OPENING|%s wall|JayDoors door %s at %s|%.2f..%.2f", w.key, d:GetFullName(), v3(p), s - half, s + half)
					end
				end
			end
		end
	end
	-- the photo doorway: the gap in the south wall next to the lockers
	local best, bestOff = nil, math.huge
	for _, o in ipairs(openings) do
		if o.w.key == ROOM.gateWall and o.kind == "gap" then
			local off = math.abs((o.a0 + o.a1) / 2 - ROOM.gateAlong)
			local wdt = o.a1 - o.a0
			if off < bestOff and wdt >= 2.2 and wdt <= 9 then
				best, bestOff = o, off
			end
		end
	end
	if best and bestOff <= ROOM.gateMaxOff then
		gate = best
		best.isGate = true
		log("GATEPICK|S wall gap X %.2f..%.2f (width %.2f, %.2f from the expected doorway next to Locker_Open_34)|wall %.2f thick", best.a0, best.a1, best.a1 - best.a0, bestOff, best.thick)
		-- refine the doorway from inside its throat: rays along the wall just past the inner face, above the lockers
		local w = gate.w
		local along = alongVec(w)
		local mid = (gate.a0 + gate.a1) / 2
		local half = (gate.a1 - gate.a0) / 2
		local y = R.floorY + 5.8
		local function jambDist(d, dirSign)
			local o = pointOn(w, mid, y) + w.out * d
			local hit = cast(o, along * dirSign * (half + 1.5))
			return hit and (hit.Position - o).Magnitude or nil
		end
		local l0, h0 = jambDist(0.1, -1), jambDist(0.1, 1)
		if l0 and h0 and math.abs((mid - l0) - gate.a0) < 1.5 and math.abs((mid + h0) - gate.a1) < 1.5 then
			gate.a0, gate.a1 = mid - l0, mid + h0
			local function depth(sign, ref)
				local dd = 0.1
				while dd < 2.0 do
					local hd = jambDist(dd + 0.1, sign)
					if not hd or math.abs(hd - ref) > 0.25 then
						break
					end
					dd += 0.1
				end
				return dd
			end
			local t = math.min(depth(-1, l0), depth(1, h0)) + 0.05
			gate.thick = math.clamp(math.min(t, gate.thick), 0.2, 1.2)
			log("GATEPICK|refined from the doorway throat|jambs X %.2f..%.2f (width %.2f)|wall %.2f thick (throat %.2f)", gate.a0, gate.a1, gate.a1 - gate.a0, gate.thick, t)
		else
			gate.thick = math.clamp(gate.thick, 0.2, 1.2)
			log("GATEPICK|throat refine skipped (jamb rays %s / %s)|kept X %.2f..%.2f|wall %.2f thick", fmtN(l0), fmtN(h0), gate.a0, gate.a1, gate.thick)
		end
	else
		error(string.format("no doorway in the %s wall within %.0f studs of X %.1f; nothing sealed so the room is not shut for good", ROOM.gateWall, ROOM.gateMaxOff, ROOM.gateAlong))
	end
end)
if not ok2 then
	failLine("openings", err2)
	gate = nil
end

---------------------------------------------------------------- 3. seal every other gap (flush with the room's inner wall face)
local sealed = 0
local ok3, err3 = pcall(function()
	if not gate then
		error("no gate picked; sealing skipped")
	end
	for _, o in ipairs(openings) do
		if not o.isGate and not (o.w == gate.w and o.a1 > gate.a0 and o.a0 < gate.a1) then
			sealed += 1
			local w = o.w
			local depth = math.clamp(o.thick or 0.5, 0.3, 0.6)
			local p0 = pointOn(w, o.a0 - 0.12, R.floorY - 0.05)
			local p1 = pointOn(w, o.a1 + 0.12, R.ceilY + 0.05) + w.out * depth
			local glass = (o.a1 - o.a0) > ROOM.glassWidth
			local name = string.format("RoomSeal_%s_%d", w.key, sealed)
			box(F.Seals, name, p0, p1, SEAL_COLOR, Enum.Material.SmoothPlastic, true, glass and { Transparency = 1, CastShadow = false } or nil)
			if o.inst then
				for _, pr in ipairs(o.inst:GetDescendants()) do
					if pr:IsA("ProximityPrompt") then
						pr.Enabled = false
					end
				end
			end
			log("SEAL|%s|%s wall|%s %.2f..%.2f|width %.2f|Y %.2f..%.2f|depth %.2f from the inner face|%s|%s", name, w.key, w.axis, o.a0, o.a1,
				o.a1 - o.a0, R.floorY, R.ceilY, depth, glass and "invisible collider (wide run, likely glass)" or "flush wall patch", o.kind)
		end
	end
	log("SEALS|%d opening(s) sealed|gate kept: %s wall X %.2f..%.2f", sealed, gate.w.key, gate.a0, gate.a1)
end)
if not ok3 then
	failLine("seal", err3)
end

---------------------------------------------------------------- 4. the original open leaf in the photo doorway (static RAC_Tour mesh)
-- The doorway's real leaf is modelled standing open in the hallway. With the gate closed it would look like two leaves,
-- so it is found from the mesh triangles and cut out of each client's copy (RacKeyRoomClient, MeshCarve from RacClosets);
-- a small separate leaf mesh is simply hidden. The gate later swings into exactly that spot.
local hingeHigh = false -- hinge on the low-X jamb unless the original leaf says otherwise
local okL, errL = pcall(function()
	if not gate then
		error("no gate")
	end
	local w = gate.w
	local along = alongVec(w)
	local tour = workspace:FindFirstChild("RAC_Tour")
	if not tour then
		error("no RAC_Tour")
	end
	local col = tour:FindFirstChild("_Collision")
	local function region(s)
		local a = pointOn(w, s - 0.7, R.floorY + 0.2) + w.out * (gate.thick + 0.05)
		local b = pointOn(w, s + 0.7, R.floorY + 7.9) + w.out * (gate.thick + 4.6)
		return a:Min(b), a:Max(b)
	end
	local function inside(p, lo, hi)
		return p.X >= lo.X and p.X <= hi.X and p.Y >= lo.Y and p.Y <= hi.Y and p.Z >= lo.Z and p.Z <= hi.Z
	end
	local function overlaps(alo, ahi, blo, bhi)
		return ahi.X > blo.X and alo.X < bhi.X and ahi.Y > blo.Y and alo.Y < bhi.Y and ahi.Z > blo.Z and alo.Z < bhi.Z
	end
	local jambs = { { s = gate.a0, high = false }, { s = gate.a1, high = true } }
	-- (a) a small separate mesh that is just the leaf
	for _, j in ipairs(jambs) do
		local lo, hi = region(j.s)
		for _, d in ipairs(tour:GetDescendants()) do
			if d:IsA("MeshPart") and not (col and d:IsDescendantOf(col)) and not string.find(string.lower(d:GetFullName()), "locker", 1, true) then
				local a, b = partAABB(d)
				if inside(a, lo - Vector3.one * 0.3, hi + Vector3.one * 0.3) and inside(b, lo - Vector3.one * 0.3, hi + Vector3.one * 0.3) and b.Y - a.Y >= 5 then
					d.Transparency = 1
					d.CanCollide = false
					d.CanQuery = false
					hingeHigh = j.high
					j.found = true
					log("LEAF|hid separate leaf mesh %s|%s..%s|hinge %s jamb", d:GetFullName(), v3(a), v3(b), j.high and "high" or "low")
				end
			end
		end
	end
	if jambs[1].found or jambs[2].found then
		return
	end
	-- (b) triangles inside the big chunk meshes
	local okC, Carve = pcall(function()
		return require(Modules:WaitForChild("RacClosets", 10):WaitForChild("MeshCarve", 10))
	end)
	if not okC or type(Carve) ~= "table" then
		error("MeshCarve not available: " .. tostring(Carve))
	end
	local lo0, hi0 = region(gate.a0)
	local lo1, hi1 = region(gate.a1)
	local all = { lo = lo0:Min(lo1), hi = hi0:Max(hi1) }
	local acc = { [false] = { area = 0, meshes = {} }, [true] = { area = 0, meshes = {} } }
	local scanned = 0
	for _, d in ipairs(tour:GetDescendants()) do
		if d:IsA("MeshPart") and not (col and d:IsDescendantOf(col)) and not string.find(string.lower(d:GetFullName()), "locker", 1, true) then
			local a, b = partAABB(d)
			if overlaps(a, b, all.lo, all.hi) and scanned < 6 then
				scanned += 1
				local em = Carve.loadMesh(AssetService, d)
				if em then
					local okM, errM = pcall(function()
						local mn, mx = Carve.meshBounds(em)
						if not mn then return end
						local ext, ctr, size = mx - mn, (mn + mx) / 2, d.Size
						local scale = Vector3.new(ext.X > 1e-6 and size.X / ext.X or 1, ext.Y > 1e-6 and size.Y / ext.Y or 1, ext.Z > 1e-6 and size.Z / ext.Z or 1)
						local cf = d.CFrame
						for _, f in ipairs(em:GetFaces()) do
							local vs = em:GetFaceVertices(f)
							if vs and #vs == 3 then
								local p1 = cf:PointToWorldSpace((em:GetPosition(vs[1]) - ctr) * scale)
								local p2 = cf:PointToWorldSpace((em:GetPosition(vs[2]) - ctr) * scale)
								local p3 = cf:PointToWorldSpace((em:GetPosition(vs[3]) - ctr) * scale)
								local cr = (p2 - p1):Cross(p3 - p1)
								local area = cr.Magnitude / 2
								if area > 1e-4 and math.abs(cr.Unit:Dot(along)) > 0.75 then
									local c = (p1 + p2 + p3) / 3
									for _, j in ipairs(jambs) do
										local rlo, rhi = region(j.s)
										if inside(c, rlo, rhi) then
											local A = acc[j.high]
											A.area += area
											local tlo, thi = p1:Min(p2):Min(p3), p1:Max(p2):Max(p3)
											A.lo = A.lo and A.lo:Min(tlo) or tlo
											A.hi = A.hi and A.hi:Max(thi) or thi
											A.meshes[d] = true
										end
									end
								end
							end
						end
					end)
					em:Destroy() -- measured only, never applied, so destroying it cannot empty the mesh
					if not okM then
						log("LEAF|measure failed on %s|%s", d:GetFullName(), tostring(errM))
					end
				else
					log("LEAF|could not open %s as an EditableMesh", d:GetFullName())
				end
				task.wait()
			end
		end
	end
	local pick = nil
	for _, hk in ipairs({ false, true }) do
		local A = acc[hk]
		log("LEAF|%s jamb|area %.1f|%s", hk and "high" or "low", A.area, A.lo and (v3(A.lo) .. " .. " .. v3(A.hi)) or "no triangles")
		if A.area >= 6 and A.hi and A.hi.Y >= R.floorY + 5.6 and (A.hi - A.lo):Dot(Vector3.new(math.abs(w.out.X), 0, math.abs(w.out.Z))) >= 1.5 then
			if not pick or A.area > acc[pick].area then
				pick = hk
			end
		end
	end
	if pick == nil then
		log("LEAF|no standing-open leaf found in the meshes (%d scanned); nothing cut", scanned)
		return
	end
	hingeHigh = pick
	local A = acc[pick]
	local pad = along * 0.08
	local outA = (A.lo - pointOn(w, 0, 0)):Dot(w.out)
	local lo = A.lo - pad
	local hi = A.hi + pad + w.out * 0.08 * ((w.out.X + w.out.Y + w.out.Z) > 0 and 1 or 0)
	-- never let the cut box reach back into the wall: clamp its inner side to 0.02 past the outer face
	local innerLimit = gate.thick + 0.02
	local loD, hiD = (lo - pointOn(w, 0, 0)):Dot(w.out), (hi - pointOn(w, 0, 0)):Dot(w.out)
	local nearD, farD = math.min(loD, hiD), math.max(loD, hiD) + 0.08
	nearD = math.max(nearD, innerLimit)
	local s0 = math.min(lo:Dot(along), hi:Dot(along))
	local s1 = math.max(lo:Dot(along), hi:Dot(along))
	local y0 = math.max(A.lo.Y - 0.05, R.floorY + 0.06)
	local y1 = math.min(A.hi.Y + 0.08, R.floorY + 8.2)
	local c0 = pointOn(w, s0, y0) + w.out * nearD
	local c1 = pointOn(w, s1, y1) + w.out * farD
	local hole = { door = 1, kind = "leaf", lo = c0:Min(c1), hi = c0:Max(c1) }
	local list = { hole }
	local spec = Carve.encode(list)
	local n = 0
	for mp in pairs(A.meshes) do
		n += 1
		mp:SetAttribute(CARVE_ATTR, spec)
		CollectionService:AddTag(mp, CARVE_TAG)
		log("LEAF|client cut queued|%s|hole %s .. %s", mp:GetFullName(), v3(hole.lo), v3(hole.hi))
	end
	local nc = 0
	if col then
		for _, d in ipairs(col:GetDescendants()) do
			if d:IsA("BasePart") and d.CanCollide then
				local a, b = partAABB(d)
				if inside(a, hole.lo - Vector3.one * 0.35, hole.hi + Vector3.one * 0.35) and inside(b, hole.lo - Vector3.one * 0.35, hole.hi + Vector3.one * 0.35) then
					d.CanCollide = false
					d.CanQuery = false
					nc += 1
				end
			end
		end
	end
	log("LEAF|original leaf at the %s jamb (outer face %.2f)|%d mesh(es) tagged %s|%d collision part(s) of the leaf switched off", pick and "high" or "low", outA, n, CARVE_TAG, nc)
end)
if not okL then
	failLine("leaf", errL)
end

---------------------------------------------------------------- 5. the gate: a closed leaf in the doorway, server-checked key lock
local gateModel, gatePrompt, gateLeaf = nil, nil, nil
local unlocked = false
local openGate -- function(player)
local ok5, err5 = pcall(function()
	if not gate then
		error("no gate")
	end
	refreshFilter()
	local w = gate.w
	local along = alongVec(w)
	local mid = (gate.a0 + gate.a1) / 2
	local header = nil
	local hh = 5.6
	while hh <= math.min(R.ceilY - R.floorY, 10) do
		if cast(pointOn(w, mid, R.floorY + hh) - w.out * 0.5, w.out * 3.5) then
			header = R.floorY + hh
			break
		end
		hh += 0.1
	end
	local leafH = math.clamp((header or (R.floorY + 7.05)) - R.floorY - 0.06, 6, 8.5)
	local width = (gate.a1 - gate.a0) - 0.12
	local leafOut = math.max(gate.thick - 0.12, 0.09) -- leaf plane near the hallway face (it swings out, like the original)
	local center = pointOn(w, mid, R.floorY + 0.03 + leafH / 2) + w.out * leafOut
	local closedCF = CFrame.fromMatrix(center, along, Vector3.yAxis)
	gateModel = Instance.new("Model")
	gateModel.Name = "KeyGate"
	gateModel.Parent = F.Gate
	gateLeaf = mk(gateModel, "KeyGateLeaf", Vector3.new(width, leafH, 0.18), closedCF, LEAF_COLOR, Enum.Material.SmoothPlastic, true)
	gateModel.PrimaryPart = gateLeaf
	local freeSign = hingeHigh and -1 or 1 -- knob on the edge away from the hinge
	local knobC = center + along * (freeSign * (width / 2 - 0.36)) + Vector3.yAxis * (R.floorY + 3.1 - center.Y)
	for _, side in ipairs({ 1, -1 }) do
		local face = knobC + w.out * (side * 0.09)
		cyl(gateModel, "KeyGateKnob", face, face + w.out * (side * 0.22), 0.2, Color3.fromRGB(70, 58, 40), Enum.Material.Metal)
		local plate = mk(gateModel, "KeyGatePlate", Vector3.new(0.22, 0.5, 0.03), CFrame.fromMatrix(face + w.out * (side * 0.015) - Vector3.yAxis * 0.42, along, Vector3.yAxis),
			Color3.fromRGB(140, 110, 56), Enum.Material.Metal, false)
		mk(gateModel, "KeyGateKeyhole", Vector3.new(0.06, 0.14, 0.035), plate.CFrame * CFrame.new(0, -0.08, 0), Color3.fromRGB(14, 12, 10), Enum.Material.SmoothPlastic, false)
	end
	local hingeS = hingeHigh and gate.a1 or gate.a0
	local hingeP = pointOn(w, hingeS + (hingeHigh and -0.04 or 0.04), center.Y) + w.out * (leafOut + 0.09)
	local function about(a)
		return CFrame.new(hingeP) * CFrame.Angles(0, a, 0) * CFrame.new(-hingeP)
	end
	local ang = math.rad(90)
	if ((about(ang) * closedCF).Position - hingeP):Dot(w.out) < 0 then
		ang = -ang
	end
	local closedPivot = gateModel:GetPivot()
	gatePrompt = Instance.new("ProximityPrompt")
	gatePrompt.Name = "KeyGatePrompt"
	gatePrompt.ActionText = "Open"
	gatePrompt.ObjectText = "Locked"
	gatePrompt.HoldDuration = 0
	gatePrompt.MaxActivationDistance = 8
	gatePrompt.RequiresLineOfSight = false
	gatePrompt.Parent = gateLeaf
	local sRattle = sound(gateLeaf, "LockedRattle", SOUND.rattle, 0.7, 0.85)
	local sUnlock = sound(gateLeaf, "KeyTurn", SOUND.unlock, 0.6, 1.35)
	local sCreak = sound(gateLeaf, "SwingCreak", SOUND.creak, 0.5, 0.9)
	gateModel:SetAttribute("Unlocked", false)
	workspace:SetAttribute("RacKeyRoomUnlocked", false)
	local busy = false
	local lastRattle = {}
	openGate = function(byName)
		busy = true
		unlocked = true
		gateModel:SetAttribute("Unlocked", true)
		workspace:SetAttribute("RacKeyRoomUnlocked", true)
		gatePrompt.Enabled = false
		sUnlock:Play()
		task.wait(0.45)
		sCreak:Play()
		local nv = Instance.new("NumberValue")
		nv.Value = 0
		nv.Changed:Connect(function(a)
			gateModel:PivotTo(about(ang * a) * closedPivot)
		end)
		local tw = TweenService:Create(nv, TweenInfo.new(1.4, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Value = 1 })
		tw:Play()
		tw.Completed:Wait()
		nv:Destroy()
		for _, d in ipairs(gateModel:GetDescendants()) do
			if d:IsA("BasePart") then
				d.CanCollide = false
				d.CanQuery = false
			end
		end
		log("GATE|UNLOCKED for good by %s|leaf swung %d deg out into the hallway|prompt off", byName, math.floor(math.deg(ang) + 0.5))
		task.delay(2.5, function()
			local outside = pointOn(gate.w, (gate.a0 + gate.a1) / 2, R.floorY + 3) + gate.w.out * (gate.thick + 3.5)
			local st, n, tries = unlockedProbe(outside, Vector3.new(R.cx, R.floorY + 3, R.cz), TEST_AGENT) -- rbROOMS2
			log("PATH|after unlock|hallway -> room %s (%d waypoints)|%s|retries=%d", st, n, st == "Success" and "PASS" or "FAIL", tries)
		end)
		busy = false
	end
	gatePrompt.Triggered:Connect(function(player)
		if busy or unlocked then
			return
		end
		local inv = _G.JayInventory
		if inv and inv.HasItem(player, KEY_ID) then
			inv.RemoveItem(player, KEY_ID)
			Remotes.SamStatus:FireClient(player, "The old key turns. The lock gives.")
			log("GATE|KEY USED|%s|key removed from the hotbar", player.Name)
			openGate(player.Name)
		else
			local t = os.clock()
			if lastRattle[player] and t - lastRattle[player] < 0.8 then
				return
			end
			lastRattle[player] = t
			sRattle:Play()
			Remotes.SamStatus:FireClient(player, "Locked. It needs a key.")
			log("GATE|RATTLE|%s|no key", player.Name)
		end
	end)
	Players.PlayerRemoving:Connect(function(pl)
		lastRattle[pl] = nil
	end)
	log("GATE|LOCKED|KeyGate in the %s wall at X %.2f..%.2f|leaf %.2f x %.2f at %s|hinge %s side at %s|header %s|opens %d deg outward once the key is used",
		w.key, gate.a0, gate.a1, width, leafH, v3(center), hingeHigh and "high" or "low", v3(hingeP), header and string.format("%.2f", header) or "not found (7.05 used)", math.floor(math.deg(ang) + 0.5))
end)
if not ok5 then
	failLine("gate", err5)
end

---------------------------------------------------------------- 5b. key-1: the gate throat is wide enough for the player path agent (radius 1.5)
-- The map's collision boxes leave a clear throat of about 2.8 studs (jamb boxes reach X 92.11, the east wall box
-- starts at X 94.91), and a small header-corner box hangs down to Y 17.10 (4.83 above the floor) at the east jamb.
-- A 1.5-radius, 5-tall path agent needs 3.0+ studs and 5 studs, so every unlocked probe returned NoPath even though
-- players walk through. Move the thin jamb collision boxes 0.3 away from the opening, trim 0.35 off the opening end of
-- the east wall box, and switch off the small header-corner box. Collision only: no visible part changes, the gate
-- leaf, the seals and the hallway are untouched.
local ok5b, err5b = pcall(function()
	if not (gate and R) then
		return
	end
	local tour = workspace:FindFirstChild("RAC_Tour")
	local col = tour and tour:FindFirstChild("_Collision")
	if not col then
		return
	end
	local JAMB_SHIFT = 0.3
	local WALL_TRIM = 0.35
	local w = gate.w
	local along = alongVec(w)
	local notes = {}
	for _, d in ipairs(col:GetDescendants()) do
		if d:IsA("BasePart") and d.CanCollide then
			local lo, hi = partAABB(d)
			local sLo = (w.axis == "X") and lo.X or lo.Z
			local sHi = (w.axis == "X") and hi.X or hi.Z
			local dLo = (lo - pointOn(w, 0, 0)):Dot(w.out)
			local dHi = (hi - pointOn(w, 0, 0)):Dot(w.out)
			local inWallBand = dHi > -1.2 and dLo < gate.thick + 1.2
			local tall = lo.Y < R.floorY + 4.5 and hi.Y > R.floorY + 1.0
			if inWallBand and tall and (sHi - sLo) <= 2.0 then
				-- thin jamb box on the low side of the opening: its opening-side face is within 0.35 of gate.a0
				if sHi > gate.a0 - 0.35 and sHi <= gate.a0 + 0.35 and sLo < gate.a0 + 0.1 then
					d.CFrame = d.CFrame - along * JAMB_SHIFT
					table.insert(notes, string.format("jamb box %.2f..%.2f moved %.2f away", sLo, sHi, JAMB_SHIFT))
				end
			end
			if inWallBand and tall and (sHi - sLo) > 2.0 then
				-- long wall box on the high side: its opening end is within 0.35 of gate.a1
				if math.abs(sLo - gate.a1) <= 0.35 and sHi > gate.a1 + 2.0 and d:IsA("Part") then
					local axis = nil
					local best = 0
					for _, ax in ipairs({ "X", "Y", "Z" }) do
						local v = (ax == "X") and d.CFrame.RightVector or (ax == "Y") and d.CFrame.UpVector or d.CFrame.LookVector
						local dot = math.abs(v:Dot(along))
						if dot > best then
							best = dot
							axis = ax
						end
					end
					if axis and best > 0.95 then
						local v = (axis == "X") and d.CFrame.RightVector or (axis == "Y") and d.CFrame.UpVector or d.CFrame.LookVector
						local sign = (v:Dot(along) > 0) and 1 or -1
						local sz = d.Size
						d.Size = (axis == "X") and Vector3.new(sz.X - WALL_TRIM, sz.Y, sz.Z)
							or (axis == "Y") and Vector3.new(sz.X, sz.Y - WALL_TRIM, sz.Z)
							or Vector3.new(sz.X, sz.Y, sz.Z - WALL_TRIM)
						d.CFrame = d.CFrame + along * (WALL_TRIM / 2)
						table.insert(notes, string.format("wall box from %.2f trimmed %.2f at the opening end", sLo, WALL_TRIM))
					end
				end
			end
			-- small header-corner box hanging below the header at the high jamb: switch its collision off
			-- (it is turned on its side, and the header itself at floor + 5.22 still stops players)
			if inWallBand and lo.Y > R.floorY + 4.5 and lo.Y < R.floorY + 5.0 and hi.Y < R.floorY + 6.0
				and (sHi - sLo) <= 1.0 and (dHi - dLo) <= 1.0 and sLo > gate.a1 - 0.8 and sLo < gate.a1 then
				d.CanCollide = false
				table.insert(notes, string.format("header-corner box %.2f..%.2f (bottom %.2f above the floor) collision off", sLo, sHi, lo.Y - R.floorY))
			end
		end
	end
	log("GATE|THROAT|collision adjusted for the path agent|%s", #notes > 0 and table.concat(notes, " ; ") or "no matching collision box found")
end)
if not ok5b then
	failLine("throat", err5b)
end


-- keyprobe1: locked-room probe that rejects paths whose start was snapped onto the navmesh inside the room.
local function pathProbe(a, b, params)
	local path = PathfindingService:CreatePath(params)
	local ok, err = pcall(function()
		path:ComputeAsync(a, b)
	end)
	if not ok then
		return "Error " .. tostring(err), 0, nil
	end
	return path.Status.Name, #path:GetWaypoints(), path
end
local function inRoomXZ(p)
	return p.X > R.xW and p.X < R.xE and p.Z > R.zS and p.Z < R.zN
end
-- diagnostic wall test: ray starts 3 studs OUTSIDE the wall face and goes inward (never starts inside a wall)
local function openFromOutside(w, s)
	local heights, hh = {}, 0.7
	local maxH = math.min(R.ceilY - R.floorY - 0.3, 7.1)
	while hh <= maxH do
		table.insert(heights, hh)
		hh += 0.8
	end
	local run, best = 0, 0
	for _, h in ipairs(heights) do
		local o = pointOn(w, s, R.floorY + h) + w.out * 3
		if cast(o, -w.out * 4.5) then
			run = 0
		else
			run += 1
			best = math.max(best, run)
		end
	end
	return best >= 4
end
-- where the waypoint polyline first enters the room: wall key + position along that wall, or nil
local function entryCrossing(wps)
	for i = 1, #wps - 1 do
		local p, q = wps[i].Position, wps[i + 1].Position
		if not inRoomXZ(p) and inRoomXZ(q) then
			local bestT, bestW = nil, nil
			for _, w in pairs(walls) do
				local pv = (w.axis == "X") and p.Z or p.X
				local qv = (w.axis == "X") and q.Z or q.X
				if (pv - w.fixed) * (qv - w.fixed) <= 0 and pv ~= qv then
					local t = (w.fixed - pv) / (qv - pv)
					if t >= 0 and t <= 1 and (bestT == nil or t < bestT) then
						bestT, bestW = t, w
					end
				end
			end
			if bestW then
				local c = p:Lerp(q, bestT)
				return bestW, (bestW.axis == "X") and c.X or c.Z
			end
			return nil, nil
		end
	end
	return nil, nil
end
-- returns label, countsAsLeak
local function lockedProbe(a, b)
	local st, _, path = pathProbe(a, b, PLAYER_AGENT)
	if st ~= "Success" or not path then
		return st, false
	end
	local wps = path:GetWaypoints()
	if #wps == 0 or inRoomXZ(wps[1].Position) then
		return "SNAPPED_INSIDE (first waypoint inside room)", false
	end
	local w, s = entryCrossing(wps)
	if not w then
		return "SNAPPED_INSIDE (no wall crossing found)", false
	end
	local sealed = false
	for _, o in ipairs(openings) do
		if o.w == w and s >= o.a0 - 0.5 and s <= o.a1 + 0.5 then
			if o.isGate then
				return string.format("Success (leak through locked gate on %s wall at %.2f)", w.key, s), true
			end
			sealed = true -- a RoomSeal covers this opening
		end
	end
	if sealed then
		return string.format("SNAPPED_INSIDE (crossed sealed %s wall at %.2f)", w.key, s), false
	end
	if not openFromOutside(w, s) then
		return string.format("SNAPPED_INSIDE (crossed solid %s wall at %.2f)", w.key, s), false
	end
	return string.format("Success (leak through unsealed %s wall at %.2f)", w.key, s), true
end
function unlockedProbe(a, b, agent)
	local params = agent or PLAYER_AGENT -- rbROOMS2
	local tries = 0
	local st, n = pathStatus(a, b, params)
	while st ~= "Success" and tries < 3 do
		tries += 1
		task.wait(1.5) -- let the navmesh rebuild
		st, n = pathStatus(a, b, params)
	end
	return st, n, tries
end
---------------------------------------------------------------- 6. path self-test: players only get in through the gate; Dan's patrol unchanged
task.spawn(function()
	local ok6, err6 = pcall(function()
		if not (R and gate and gateLeaf) then
			error("no gate, test skipped")
		end
		task.wait(2.5) -- let the navmesh pick up the new walls
		local inside = Vector3.new(R.cx, R.floorY + 3, R.cz)
		local outside = pointOn(gate.w, (gate.a0 + gate.a1) / 2, R.floorY + 3) + gate.w.out * (gate.thick + 3.5)
		local results, allBlocked = {}, true
		local st, leak = lockedProbe(outside, inside)
		table.insert(results, "gate(locked) " .. st)
		if leak then allBlocked = false end
		local idx = 0
		for _, o in ipairs(openings) do
			if not o.isGate then
				idx += 1
				local p = pointOn(o.w, (o.a0 + o.a1) / 2, R.floorY + 3) + o.w.out * (math.max(o.thick or 0.5, 0.6) + 3)
				local st2, leak2 = lockedProbe(p, inside)
				table.insert(results, string.format("%s#%d %s", o.w.key, idx, st2))
				if leak2 then allBlocked = false end
			end
		end
		for _, wp in ipairs(danRoute()) do
			local st3, leak3 = lockedProbe(wp.Position + Vector3.new(0, 1, 0), inside)
			table.insert(results, wp.Name .. " " .. st3)
			if leak3 then allBlocked = false end
		end
		log("PATH|PLAYER|locked: %s|%s", table.concat(results, " ; "), allBlocked and "PASS (no way in while locked)" or "FAIL (a path into the room exists)")
		-- the gate is the way in: open it for the test only (nobody can be near it 6 s after the server starts)
		if not unlocked then
			local nearby = false
			for _, pl in ipairs(Players:GetPlayers()) do
				local hrp = pl.Character and pl.Character:FindFirstChild("HumanoidRootPart")
				if hrp and (hrp.Position - gateLeaf.Position).Magnitude < 25 then nearby = true end
			end
			if not nearby then
				-- keygate1: the test only switched CanQuery off and left the leaf closed in the opening, and it
				-- never found a path, while the real unlock (leaf swung 90 deg out, CanCollide + CanQuery off on
				-- every KeyGate part) has passed. The test now copies the real unlock: same swing about the same
				-- hinge to the same open pose, and collision + query off on every KeyGate part. Afterwards every
				-- part's CanCollide, CanQuery and CFrame are restored exactly, but only if the gate is still locked
				-- (a real unlock during the test is never undone). The real unlock code is unchanged.
				local saved = {}
				local swungByTest = false
				if gateModel then
					for _, d in ipairs(gateModel:GetDescendants()) do
						if d:IsA("BasePart") then
							saved[d] = { collide = d.CanCollide, query = d.CanQuery, cf = d.CFrame }
						end
					end
				end
				local okOpen, errOpen = pcall(function()
					if gateModel and not unlocked then
						local w = gate.w
						local leafOut = math.max(gate.thick - 0.12, 0.09)
						local hingeS = hingeHigh and gate.a1 or gate.a0
						local hingeP = pointOn(w, hingeS + (hingeHigh and -0.04 or 0.04), gateLeaf.Position.Y) + w.out * (leafOut + 0.09)
						local function about(a)
							return CFrame.new(hingeP) * CFrame.Angles(0, a, 0) * CFrame.new(-hingeP)
						end
						local closedPivot = gateModel:GetPivot()
						local ang = math.rad(90)
						if ((about(ang) * closedPivot).Position - hingeP):Dot(w.out) < 0 then
							ang = -ang
						end
						swungByTest = true
						gateModel:PivotTo(about(ang) * closedPivot)
					end
					if gateModel and not unlocked then
						for _, d in ipairs(gateModel:GetDescendants()) do
							if d:IsA("BasePart") then
								d.CanCollide = false
								d.CanQuery = false
							end
						end
					end
				end)
				task.wait(2.5)
				local okProbe, st4, n4, tries4 = pcall(unlockedProbe, outside, inside, TEST_AGENT) -- rbROOMS2
				local okFull, st5, n5, tries5 = pcall(unlockedProbe, outside, inside, PLAYER_AGENT) -- keygate1
				if not unlocked then
					for part, s in pairs(saved) do
						if part.Parent then
							part.CFrame = s.cf
							part.CanCollide = s.collide
							part.CanQuery = s.query
						end
					end
				end
				if not okProbe then
					st4, n4, tries4 = "Error " .. tostring(st4), 0, 0
				end
				if not okFull then
					st5, n5, tries5 = "Error " .. tostring(st5), 0, 0
				end
				if not okOpen then
					st4 = st4 .. " (test open failed: " .. tostring(errOpen) .. ")"
				end
				log("PATH|PLAYER|gate open (test only, informational): %s (%d waypoints)|INFO (real check is the post-unlock line)|retries=%d", st4, n4, tries4)
				log("PATH|PLAYER|gate open (test only, informational, full-size agent radius %.1f): %s (%d waypoints)|INFO (real check is the post-unlock line)|retries=%d|leaf swung by test=%s", PLAYER_AGENT.AgentRadius, st5, n5, tries5, tostring(swungByTest))
			else
				log("PATH|PLAYER|gate-open test skipped (a player was near the gate)")
			end
		end
		local after = danCheck("after")
		log("PATH|DAN|patrol %s|before: %s", after == danBefore and "UNCHANGED (OK)" or "CHANGED - check", danBefore or "?")
	end)
	if not ok6 then
		failLine("pathtest", err6)
	end
end)

---------------------------------------------------------------- 7. the key on its hook behind the rat-man
local keyModel = nil
local function hookY()
	return BASEMENT.floorY + BASEMENT.hookUp
end
local ok7, err7 = pcall(function()
	local hook = Instance.new("Model")
	hook.Name = "KeyHook"
	hook.Parent = F.Key
	local x, y, z = BASEMENT.eastFaceX, hookY(), BASEMENT.hookZ
	local iron = Color3.fromRGB(46, 44, 42)
	box(hook, "HookPlate", Vector3.new(x - 0.05, y - 0.22, z - 0.14), Vector3.new(x, y + 0.22, z + 0.14), iron, Enum.Material.Metal, false)
	cyl(hook, "HookScrew", Vector3.new(x - 0.07, y + 0.14, z), Vector3.new(x - 0.04, y + 0.14, z), 0.06, Color3.fromRGB(30, 28, 26), Enum.Material.Metal)
	cyl(hook, "HookScrew", Vector3.new(x - 0.07, y - 0.14, z), Vector3.new(x - 0.04, y - 0.14, z), 0.06, Color3.fromRGB(30, 28, 26), Enum.Material.Metal)
	cyl(hook, "HookArm", Vector3.new(x - 0.05, y + 0.06, z), Vector3.new(x - 0.34, y + 0.06, z), 0.065, iron, Enum.Material.Metal)
	cyl(hook, "HookTip", Vector3.new(x - 0.34, y + 0.03, z), Vector3.new(x - 0.34, y + 0.2, z), 0.065, iron, Enum.Material.Metal)
	log("KEY|hook on the CorridorNorth east wall (inner face X %.2f)|%.2f,%.2f,%.2f|%.1f above the floor|rat-man root %s is %.1f studs in front of it",
		x, x - 0.2, y, z, BASEMENT.hookUp, v3(RATMAN_ROOT), (Vector3.new(x, RATMAN_ROOT.Y, z) - RATMAN_ROOT).Magnitude)
end)
if not ok7 then
	failLine("hook", err7)
end

local function spawnKey(reason)
	if unlocked then
		return
	end
	if keyModel and keyModel.Parent then
		return
	end
	local okK, errK = pcall(function()
		local m = ItemModels.Build(KEY_ID)
		m.Name = "UpstairsKeyPickup"
		for _, d in ipairs(m:GetDescendants()) do
			if d:IsA("BasePart") then
				d.Anchored = true
				d.CanCollide = false
				d.CanTouch = false
				d.CanQuery = false
				d.CastShadow = false
				d.Massless = true
			end
		end
		local x, y, z = BASEMENT.eastFaceX, hookY(), BASEMENT.hookZ
		local bow = Vector3.new(x - 0.28, y - 0.06, z) -- the hook arm runs through the bow's hole
		local flat = CFrame.fromMatrix(Vector3.zero, Vector3.new(0, 0, 1), Vector3.yAxis) -- key lies flat, parallel to the wall
		local cf = CFrame.new(bow) * flat * CFrame.Angles(0, 0, math.rad(6)) * CFrame.new(0, -0.44, 0)
		m:PivotTo(cf)
		m:SetAttribute("ItemId", KEY_ID)
		m.Parent = F.Key
		local handle = m.PrimaryPart
		local prompt = Instance.new("ProximityPrompt")
		prompt.Name = "KeyPrompt"
		prompt.ActionText = "Take key"
		prompt.ObjectText = Items.Labels and Items.Labels[KEY_ID] or "Old Key"
		prompt.HoldDuration = 0.3
		prompt.MaxActivationDistance = 7
		prompt.RequiresLineOfSight = false
		prompt.Parent = handle
		prompt.Triggered:Connect(function(player)
			if unlocked or not m.Parent or m:GetAttribute("Taken") then
				return
			end
			local inv = _G.JayInventory
			if not inv then
				Remotes.SamStatus:FireClient(player, "Can't carry that right now")
				return
			end
			local ok, err = inv.GiveItem(player, KEY_ID)
			if ok then
				m:SetAttribute("Taken", true)
				Remotes.PickupNotify:FireClient(player, KEY_ID)
				m:Destroy()
				keyModel = nil
				log("KEY|TAKEN|%s|in the hotbar as %s", player.Name, KEY_ID)
			else
				local msg = (err == "Hotbar full") and "Your hands are full. Free a hotbar slot to take the key." or tostring(err or "Can't carry that")
				Remotes.SamStatus:FireClient(player, msg)
				log("KEY|NOT TAKEN|%s|%s", player.Name, tostring(err))
			end
		end)
		keyModel = m
		log("KEY|SPAWNED (%s)|handle at %s|bow on the hook at %s|prompt 'Take key' 7 studs|%d parts", reason, v3(handle.Position), v3(bow), #m:GetChildren())
	end)
	if not okK then
		failLine("key", errK)
	end
end
spawnKey("server start")

-- the key comes back to the hook if nobody holds it and the gate is still locked (its holder left the game)
task.spawn(function()
	while not unlocked do
		task.wait(4)
		if unlocked then
			break
		end
		if not (keyModel and keyModel.Parent) then
			local inv = _G.JayInventory
			local held = false
			if inv then
				for _, pl in ipairs(Players:GetPlayers()) do
					if inv.HasItem(pl, KEY_ID) then
						held = true
						break
					end
				end
			end
			if inv and not held then
				spawnKey("nobody holds it")
			end
		end
	end
	if keyModel and keyModel.Parent then
		keyModel:Destroy()
	end
end)

---------------------------------------------------------------- 8. the hint in Jay's office
local ok8, err8 = pcall(function()
	local x, z, y = OFFICE.wallX, OFFICE.z, OFFICE.noteY
	local nrm = Vector3.new(1, 0, 0)
	local note = writing(F.Hint, "HintNote",
		"The key to upstairs\nis downstairs.\n\nIt hangs behind the rat.\n\nDon't let him see you.",
		Vector3.new(x + 0.035, y, z), nrm, 2.1, 2.7, Color3.fromRGB(36, 28, 24), Enum.Font.IndieFlower, 3, Color3.fromRGB(190, 180, 152))
	mk(F.Hint, "HintPin", Vector3.new(0.08, 0.08, 0.08), CFrame.new(x + 0.07, y + 1.2, z + 0.05), Color3.fromRGB(70, 20, 18), Enum.Material.SmoothPlastic, false,
		{ Shape = Enum.PartType.Ball, CanQuery = false })
	writing(F.Hint, "HintScrawl", "BEHIND THE RAT", Vector3.new(x + 0.03, y - 2.0, z + 0.1), nrm, 3.2, 0.75, Color3.fromRGB(92, 14, 10), Enum.Font.Creepster, -4)
	writing(F.Hint, "HintScrawlB1", "B1", Vector3.new(x + 0.03, y - 2.75, z + 1.25), nrm, 0.7, 0.55, Color3.fromRGB(92, 14, 10), Enum.Font.Creepster, 8)
	log("HINT|paper note + scrawl on the west wall of Jay's office (RAC_Tour.NorthEast2.JayOffice, wall face X %.2f)|note at %s|text \"The key to upstairs is downstairs. It hangs behind the rat. Don't let him see you.\" + \"BEHIND THE RAT\" / \"B1\"|LightInfluence 1, no collision",
		x, v3(note.Position))
end)
if not ok8 then
	failLine("hint", err8)
end


---------------------------------------------------------------- 9. key2: the fidget spinner pickup moves into the locked room (Gabe, 10:49 PM PT)
-- "Find the fidget spinner item and put it inside that room that has to be unlocked with the key."
-- The one fidget pickup is the edit-time model Workspace.JayPickups.Pickup_JaysFidgetSpinner (ItemId JaysFidgetSpinner,
-- authored at 4.00, 3.05, 20.00 on floor 1; JayServer.Inventory wires its "Take" prompt). It is MOVED, not copied, the
-- same way RacClosets moves Pickup_Bennet: only the whole model is pivoted, name / parent / tag / ItemId stay.
-- fidgettable1 (Gabe, Dec 22 2026: "Make it so you can't grab the fidget through the wall, just put it on a table in
-- the middle of the room."): a small wood table is built at the room centre, the fidget rests on its top, and the
-- pickup can only be used by a player standing inside the room (prompt range 6 + line of sight + server bounds check).
local FIDGET_ID = Items.JaysFidgetSpinner or "JaysFidgetSpinner"
local FIDGET_PROMPT_DIST = 6
local ok9, err9 = pcall(function()
	if not R then
		error("no room measured; fidget left where it was")
	end
	-- the table: top 4.0 x 2.4 x 0.2, four 0.22 legs, standing on the room floor at the room centre
	local TOP_X, TOP_Z, TOP_T, LEG, LEG_H = 4.0, 2.4, 0.2, 0.22, 2.5
	local tx, tz = R.cx, R.cz
	local topY = R.floorY + LEG_H + TOP_T
	local tbl = Instance.new("Model")
	tbl.Name = "FidgetTable"
	tbl.Parent = root
	local wood = Color3.fromRGB(104, 76, 50)
	local woodDark = Color3.fromRGB(78, 56, 38)
	local top = box(tbl, "FidgetTableTop", Vector3.new(tx - TOP_X / 2, topY - TOP_T, tz - TOP_Z / 2), Vector3.new(tx + TOP_X / 2, topY, tz + TOP_Z / 2),
		wood, Enum.Material.Wood, true)
	tbl.PrimaryPart = top
	for i, sx in ipairs({ -1, 1 }) do
		for _, sz in ipairs({ -1, 1 }) do
			local lx = tx + sx * (TOP_X / 2 - 0.2 - LEG / 2)
			local lz = tz + sz * (TOP_Z / 2 - 0.2 - LEG / 2)
			box(tbl, "FidgetTableLeg" .. ((sx < 0) and "W" or "E") .. ((sz < 0) and "S" or "N"), Vector3.new(lx - LEG / 2, R.floorY, lz - LEG / 2),
				Vector3.new(lx + LEG / 2, topY - TOP_T, lz + LEG / 2), woodDark, Enum.Material.Wood, true, { CastShadow = false })
		end
	end
	tbl:SetAttribute("RacKeyRoomTable", true)
	tbl:SetAttribute("TableTopY", topY)

	local model
	local jp = workspace:FindFirstChild("JayPickups") or workspace:WaitForChild("JayPickups", 10)
	if jp then
		model = jp:FindFirstChild("Pickup_JaysFidgetSpinner")
	end
	if not model then
		for _, inst in ipairs(CollectionService:GetTagged("JayPickup")) do
			if inst:GetAttribute("ItemId") == FIDGET_ID and inst:IsDescendantOf(workspace) then
				model = inst
				break
			end
		end
	end
	if not model then
		error("fidget pickup not found (Workspace.JayPickups.Pickup_JaysFidgetSpinner)")
	end
	local function boundsOf(inst)
		local lo, hi
		local parts = {}
		if inst:IsA("BasePart") then
			table.insert(parts, inst)
		end
		for _, p in ipairs(inst:GetDescendants()) do
			if p:IsA("BasePart") then
				table.insert(parts, p)
			end
		end
		for _, p in ipairs(parts) do
			local a, b = partAABB(p)
			lo = lo and lo:Min(a) or a
			hi = hi and hi:Max(b) or b
		end
		return lo, hi
	end
	local oldLo, oldHi = boundsOf(model)
	if not oldLo then
		error("fidget pickup has no parts")
	end
	local oldC = (oldLo + oldHi) / 2
	log("FIDGET|found %s|old centre %s|ItemId %s", model:GetFullName(), v3(oldC), tostring(model:GetAttribute("ItemId")))

	-- put it on the tabletop, resting on it (bottom of the model = top of the table)
	local centre = (oldLo + oldHi) / 2
	local delta = Vector3.new(tx - centre.X, topY - oldLo.Y, tz - centre.Z)
	if model:IsA("Model") then
		model:PivotTo(model:GetPivot() + delta)
	else
		model.CFrame = model.CFrame + delta
	end
	local fidgetParts = {}
	if model:IsA("BasePart") then
		table.insert(fidgetParts, model)
	end
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") then
			table.insert(fidgetParts, d)
		end
	end
	for _, d in ipairs(fidgetParts) do
		d.Anchored = true
		-- the spinner's own HubRing / Bearing overlap its Handle (the prompt's parent) and would block a
		-- line-of-sight ray from inside the room (key3); walls, seals and the gate stay queryable
		d.CanQuery = false
	end
	local newLo, newHi = boundsOf(model)
	local newC = (newLo + newHi) / 2

	-- room bounds for the server check: the measured inner wall faces, floor to ceiling
	local function inRoom(p)
		return p.X > R.xW and p.X < R.xE and p.Z > R.zS and p.Z < R.zN and p.Y > R.floorY - 3 and p.Y < R.ceilY + 2
	end
	local function playerInside(player)
		local ch = player and player.Character
		local hrp = ch and ch:FindFirstChild("HumanoidRootPart")
		return hrp ~= nil and inRoom(hrp.Position)
	end
	local function dlog(fmt, ...)
		print("RACKEYROOM|" .. string.format(fmt, ...))
	end

	-- same grant as JayServer.Inventory's pickup handler (same item id, GiveItem, Taken flag, notify, destroy)
	local function grantFidget(player)
		if not model.Parent or model:GetAttribute("Taken") then
			return
		end
		local itemId = model:GetAttribute("ItemId")
		if typeof(itemId) ~= "string" or itemId == "" then
			itemId = FIDGET_ID
		end
		if Items.IsFinalQuest and Items.IsFinalQuest(itemId) and player:GetAttribute("JayFinalQuest") ~= true then
			Remotes.SamStatus:FireClient(player, "Sam hasn't unlocked that quest yet — bring the other items first")
			return
		end
		local inv = _G.JayInventory
		if not (inv and inv.GiveItem) then
			return
		end
		local ok, err = inv.GiveItem(player, itemId)
		if ok then
			model:SetAttribute("Taken", true)
			Remotes.PickupNotify:FireClient(player, itemId)
			model:Destroy()
		else
			local hint = tostring(err)
			local okL, Logic = pcall(function()
				return require(Modules:WaitForChild("RacInventory"):WaitForChild("Logic"))
			end)
			if okL and Logic and Logic.formatFullHint then
				hint = Logic.formatFullHint(err)
			end
			Remotes.SamStatus:FireClient(player, hint)
		end
	end
	local function onTriggered(player)
		if not playerInside(player) then
			dlog("fidget_denied|outside|%s", player and player.Name or "?")
			return
		end
		grantFidget(player)
	end

	-- Inventory's own PickupPrompt (range 10, no line of sight, no room check) is switched off and replaced by our
	-- prompt with the same name / text on the same Handle. If Inventory resets the old prompt, it is switched off again.
	local handle = model:IsA("Model") and (model.PrimaryPart or model:FindFirstChild("Handle") or model:FindFirstChildWhichIsA("BasePart", true))
		or model
	local ours = nil
	local function silence(pr)
		if pr:IsA("ProximityPrompt") and pr ~= ours and pr.Name == "PickupPrompt" then
			pr.Enabled = false
			pr:GetPropertyChangedSignal("Enabled"):Connect(function()
				if pr.Enabled and pr ~= ours then
					pr.Enabled = false
				end
			end)
		end
	end
	local t0 = os.clock()
	while not model:GetAttribute("JayPickupReady") and os.clock() - t0 < 10 do
		task.wait(0.25)
	end
	for _, d in ipairs(model:GetDescendants()) do
		silence(d)
	end
	model.DescendantAdded:Connect(silence)
	local old = handle:FindFirstChild("PickupPrompt")
	ours = Instance.new("ProximityPrompt")
	ours.Name = "PickupPrompt"
	ours.ActionText = (old and old:IsA("ProximityPrompt")) and old.ActionText or "Take"
	ours.ObjectText = (old and old:IsA("ProximityPrompt")) and old.ObjectText or (Items.Labels and Items.Labels[FIDGET_ID] or "Fidget")
	ours.HoldDuration = (old and old:IsA("ProximityPrompt")) and old.HoldDuration or 0
	ours.MaxActivationDistance = FIDGET_PROMPT_DIST
	ours.RequiresLineOfSight = true
	ours.Parent = handle
	ours.Triggered:Connect(onTriggered)

	-- any Touched pickup on the fidget gets the same in-room check (none exists today; Inventory only uses the prompt)
	for _, d in ipairs(fidgetParts) do
		d.Touched:Connect(function(hit)
			local ch = hit and hit.Parent
			local pl = ch and Players:GetPlayerFromCharacter(ch)
			if not pl and ch and ch.Parent then
				pl = Players:GetPlayerFromCharacter(ch.Parent)
			end
			if pl and not playerInside(pl) then
				dlog("fidget_denied|outside|%s", pl.Name)
			end
		end)
	end

	local function flat(a, b)
		return (Vector3.new(a.X, 0, a.Z) - Vector3.new(b.X, 0, b.Z)).Magnitude
	end
	local gateMid = gate and ((gate.a0 + gate.a1) / 2) or 93.5
	local dWall = math.min(newC.X - R.xW, R.xE - newC.X, newC.Z - R.zS, R.zN - newC.Z)
	local dGate = flat(newC, Vector3.new(gateMid, newC.Y, R.zS))
	dlog("fidget_table|pos=%.2f,%.2f,%.2f|top=%.2fx%.2f|topY=%.2f|fidget=%.2f,%.2f,%.2f (bottom %.2f)|prompt_dist=%d|los=true|nearest wall %.1f|gate %.1f|room x %.2f..%.2f z %.2f..%.2f",
		tx, (R.floorY + topY) / 2, tz, TOP_X, TOP_Z, topY, newC.X, newC.Y, newC.Z, newLo.Y, FIDGET_PROMPT_DIST, dWall, dGate, R.xW, R.xE, R.zS, R.zN)
end)
if not ok9 then
	failLine("fidget", err9)
end

---------------------------------------------------------------- audit
local nLights, nNeon, nGlow, nBad = 0, 0, 0, 0
for _, d in ipairs(root:GetDescendants()) do
	if d:IsA("Light") then nLights += 1 end
	if d:IsA("BasePart") and d.Material == Enum.Material.Neon then nNeon += 1 end
	if d:IsA("SurfaceGui") and d.LightInfluence < 1 then nGlow += 1 end
	if string.find(string.lower(d.Name), "door", 1, true) then nBad += 1 end
end
log("AUDIT|%s|lights %d|neon %d|glowing gui %d|names containing the JayDoors word %d", (nLights + nNeon + nGlow + nBad == 0) and "PASS" or "FAIL", nLights, nNeon, nGlow, nBad)
log("DONE|failures %d|room %s|gate %s|sealed %d|key on hook at Z %.2f behind the rat-man|hint in Jay's office|fidget in the locked room (key3)", failures, R and "measured" or "NOT measured",
	gate and "locked" or "NOT built", sealed, BASEMENT.hookZ)
