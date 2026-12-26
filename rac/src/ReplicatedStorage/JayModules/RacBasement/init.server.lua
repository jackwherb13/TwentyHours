-- RacBasement (Script, RunContext = Server via init.meta.json)  -- Grok Bot "RAC builder", Dec 16 2026 ~8:30 PM PT
-- Gabe: "create a staircase down into the basement behind that. Go wild. Add random stuff down there. Make it really
-- scary." + "take your time and get it right, make no mistakes" + (8:05 PM) everything below Y 0, nothing in the hallway.
--
-- What this builds (all into Workspace.RacBasement, rebuilt every Play, nothing saved into the place):
--   * a real walk-in doorway in the white block's +X face under RacFloor1's grey BasementEntry frame (Z 38.5..41.5).
--     RacFloor1's decorative leaf/kick plate/lever are cloned into a working hinged leaf ("BasementGate", no "door" in
--     any name so JayDoors leaves it alone) opened by a ProximityPrompt; the originals are hidden (not destroyed).
--   * the visible wall is the RAC_Tour mesh left_stairs__s3__c0: the CLIENT script (RacBasementClient) cuts the doorway
--     out of it with EditableMesh, or, if Roblox refuses, hides that chunk locally and shows FallbackShell (Parts that
--     rebuild the walls it drew). Collision: the one _Collision.c face slab is switched off and rebuilt around the hole.
--   * a short landing tunnel inside the block (floor level, behind the face only), then a switchback stairwell that is
--     entirely inside the hollow under the floor-2 landing and then below Y 0.
--   * the basement itself: floor Y -16, ceiling underside -4.4 (top -4.0): corridors + boiler room, storage cages,
--     sleeping room, gym junk room and a dead end that narrows and gets lower. All under the map.
-- Horror rules: no lights, no Neon, no glowing GUIs (every SurfaceGui LightInfluence = 1). Only the flashlight shows it.
-- AI: Dan (floor-2 lock + stair zones) never gets here; the stairwell carries PathfindingModifier "RacStairsNoAccess"
-- volumes and every stair part has "Stair" in its name, so PathUtil blocks it too. Jay only roams Y -3..3.
-- Output lines start with "RACBASEMENT|". Rollback: delete the RacBasement folder from JayModules.

local RunService = game:GetService("RunService")
if not RunService:IsServer() then
	return
end
local Players = game:GetService("Players")
local CollectionService = game:GetService("CollectionService")
local TweenService = game:GetService("TweenService")

if workspace:GetAttribute("RacBasementStarted") then
	return
end
workspace:SetAttribute("RacBasementStarted", true)

local function log(fmt, ...)
	print("RACBASEMENT|" .. string.format(fmt, ...))
end
local failures = 0
local function failLine(step, err)
	failures += 1
	print(("RACBASEMENT|FAILED|%s|%s"):format(step, tostring(err)))
	warn(("[RacBasement] %s failed: %s"):format(step, tostring(err)))
end

---------------------------------------------------------------- fixed geometry (from the RACLAYOUT / RACGEO dumps)
local FACE_X = -27.88 -- white block +X face (the hallway side)
local WALL_IN = -28.28 -- inner side of that wall (collision slab X -28.28..-27.88)
local DOOR_Z0, DOOR_Z1, DOOR_H = 38.5, 41.5, 6.8 -- RacFloor1 BasementEntry frame opening
local HINGE = CFrame.new(-27.83, 0, DOOR_Z0) -- leaf hinges on its south edge (lever is at the north edge)
local TUN_X0 = -35.4 -- landing tunnel X -35.4..-28.28 (the floor slab under it ends at X -35.36)
local TUN_Z0, TUN_Z1 = 38.0, 41.8
local TOP_CEIL = 7.6 -- tunnel/shaft ceiling (the RAC ceiling is 8.58)
local SH_X0 = -47.0 -- shaft interior X -47.0..-35.4, Z 38.0..45.9
local SH_Z1 = 45.9
local DIV_Z0, DIV_Z1 = 41.8, 42.6 -- divider wall between the two flights
local LAND_X = -43.4 -- mid landing X -47.0..-43.4
local SLOPE = 0.75
local LAND_Y = -(TUN_X0 - LAND_X) * SLOPE -- -6.0
local FLOOR = -16 -- basement floor top
local CEIL = -4.4 -- basement ceiling underside (top -4.0, 3.6 below the floor-1 slab)
local FOOT_X = LAND_X + (LAND_Y - FLOOR) / SLOPE -- where flight B reaches the basement floor (-30.07)
local WALL_T = 0.8
local HT = WALL_T / 2

---------------------------------------------------------------- wait for RacFloor1 (it builds the StairHall and the grey entry)
do
	local t0 = os.clock()
	while not workspace:GetAttribute("RacFloor1Ready") and os.clock() - t0 < 45 do
		task.wait(0.25)
	end
	local t1 = os.clock()
	while os.clock() - t1 < 20 do
		local fx = workspace:FindFirstChild("RacFloor1Fixes")
		local sh = fx and fx:FindFirstChild("StairHall")
		if sh and sh:FindFirstChild("BasementEntryLeaf") then
			break
		end
		task.wait(0.25)
	end
	task.wait(1)
end
log("START|RacFloor1Ready=%s|waited %.1fs", tostring(workspace:GetAttribute("RacFloor1Ready")), time())

local old = workspace:FindFirstChild("RacBasement")
if old then
	old:Destroy()
end
local root = Instance.new("Model")
root.Name = "RacBasement"
local function folder(name)
	local f = Instance.new("Folder")
	f.Name = name
	f.Parent = root
	return f
end
local F = {
	Entry = folder("Entry"),
	Stairs = folder("BasementStairs"),
	Rooms = folder("Rooms"),
	Props = folder("Props"),
	Writing = folder("Writing"),
	Sounds = folder("Sounds"),
	Zones = folder("Zones"),
	Shell = folder("FallbackShell"),
	Anchors = folder("Anchors"),
}

local partCount = 0
local SMOOTH = Enum.SurfaceType.Smooth
local function mk(parent, name, size, cf, color, mat, collide, props)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = mat or Enum.Material.Concrete
	p.CanCollide = collide == true
	p.CanTouch = false
	p.TopSurface = SMOOTH
	p.BottomSurface = SMOOTH
	if props then
		for k, v in pairs(props) do
			p[k] = v
		end
	end
	p.Parent = parent
	partCount += 1
	return p
end
local function box(parent, name, x0, x1, y0, y1, z0, z1, color, mat, collide, props)
	if x1 < x0 then x0, x1 = x1, x0 end
	if y1 < y0 then y0, y1 = y1, y0 end
	if z1 < z0 then z0, z1 = z1, z0 end
	return mk(parent, name, Vector3.new(x1 - x0, y1 - y0, z1 - z0), CFrame.new((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2), color, mat, collide, props)
end
local function cyl(parent, name, a, b, d, color, mat, collide)
	local len = (b - a).Magnitude
	local mid = (a + b) / 2
	local cf
	if math.abs((b - a).Unit.Y) > 0.999 then
		cf = CFrame.new(mid) * CFrame.Angles(0, 0, math.rad(90))
	else
		cf = CFrame.lookAt(mid, b) * CFrame.Angles(0, math.rad(90), 0)
	end
	return mk(parent, name, Vector3.new(len, d, d), cf, color, mat, collide, { Shape = Enum.PartType.Cylinder })
end
local function model(parent, name)
	local m = Instance.new("Model")
	m.Name = name
	m.Parent = parent
	return m
end

local C = {
	floor = Color3.fromRGB(74, 72, 68),
	wall = Color3.fromRGB(108, 106, 100),
	block = Color3.fromRGB(122, 120, 112),
	ceil = Color3.fromRGB(60, 59, 56),
	stair = Color3.fromRGB(92, 90, 86),
	nose = Color3.fromRGB(128, 110, 40),
	rust = Color3.fromRGB(104, 58, 34),
	pipe = Color3.fromRGB(84, 86, 88),
	steel = Color3.fromRGB(96, 98, 102),
	stain = Color3.fromRGB(58, 44, 30),
	wet = Color3.fromRGB(36, 40, 42),
	paper = Color3.fromRGB(206, 200, 182),
	blood = Color3.fromRGB(92, 14, 10),
	skin = Color3.fromRGB(214, 204, 188),
	card = Color3.fromRGB(132, 104, 66),
	wood = Color3.fromRGB(96, 74, 50),
	green = Color3.fromRGB(0, 102, 51),
	gold = Color3.fromRGB(196, 160, 40),
}
local M = Enum.Material
local rng = Random.new(20200)

---------------------------------------------------------------- anchors for other layers (RacBasementScares): one invisible Part per room
local function anchor(name, x0, x1, y0, y1, z0, z1)
	local sz = Vector3.new(x1 - x0, y1 - y0, z1 - z0)
	local p = Instance.new("Part")
	p.Name = "Room_" .. name
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Transparency = 1
	p.Size = sz
	p.CFrame = CFrame.new((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2)
	p:SetAttribute("SizeX", sz.X)
	p:SetAttribute("SizeY", sz.Y)
	p:SetAttribute("SizeZ", sz.Z)
	p:SetAttribute("FloorY", y0)
	p.Parent = F.Anchors
	log("ANCHOR|%s|%.2f,%.2f,%.2f|%.2f,%.2f,%.2f|floorY %.2f", p.Name, p.Position.X, p.Position.Y, p.Position.Z, sz.X, sz.Y, sz.Z, y0)
	return p
end

---------------------------------------------------------------- generic room: floor, ceiling, 4 walls with gaps
-- edges are wall centre lines; gaps = { N = { {a, b, top?}, ... }, ... } (top = opening height above FLOOR)
local function room(name, x0, x1, z0, z1, opts)
	opts = opts or {}
	local m = model(F.Rooms, name)
	local ceil = opts.ceil or CEIL
	local wc, wm = opts.wallColor or C.wall, opts.wallMat or M.Concrete
	box(m, "Floor", x0, x1, FLOOR - 1, FLOOR, z0, z1, opts.floorColor or C.floor, M.Concrete, true)
	box(m, "Ceiling", x0, x1, ceil, ceil + 0.4, z0, z1, C.ceil, M.Concrete, true)
	local gaps = opts.gaps or {}
	local skip = opts.skip or {}
	local function side(key, along, fixed, a0, a1)
		if skip[key] then return end
		local list = table.clone(gaps[key] or {})
		table.sort(list, function(p, q) return p[1] < q[1] end)
		local function seg(s0, s1, y0, y1)
			if s1 - s0 < 0.01 or y1 - y0 < 0.01 then return end
			if along == "X" then
				box(m, "Wall" .. key, s0, s1, y0, y1, fixed - HT, fixed + HT, wc, wm, true)
			else
				box(m, "Wall" .. key, fixed - HT, fixed + HT, y0, y1, s0, s1, wc, wm, true)
			end
		end
		local cur = a0
		for _, g in ipairs(list) do
			seg(cur, g[1], FLOOR - 1, ceil + 0.4)
			local top = g[3] and (FLOOR + g[3]) or ceil
			seg(g[1], g[2], top, ceil + 0.4)
			cur = g[2]
		end
		seg(cur, a1, FLOOR - 1, ceil + 0.4)
	end
	side("N", "X", z1, x0 - HT, x1 + HT)
	side("S", "X", z0, x0 - HT, x1 + HT)
	side("E", "Z", x1, z0 - HT, z1 + HT)
	side("W", "Z", x0, z0 - HT, z1 + HT)
	log("ROOM|%s|interior x %.1f..%.1f z %.1f..%.1f|floor %.1f|ceiling %.1f", name, x0 + HT, x1 - HT, z0 + HT, z1 - HT, FLOOR, ceil)
	anchor(name, x0 + HT, x1 - HT, FLOOR, ceil, z0 + HT, z1 - HT)
	return m
end

---------------------------------------------------------------- writing (only readable in the flashlight)
local function writing(name, text, center, normal, w, h, color, font, rot)
	local up = (math.abs(normal.Y) > 0.9) and Vector3.new(0, 0, 1) or Vector3.yAxis
	local cf = CFrame.lookAt(center + normal * 0.03, center + normal * 2, up) * CFrame.Angles(0, 0, math.rad(rot or 0))
	local p = mk(F.Writing, name, Vector3.new(w, h, 0.05), cf, Color3.new(0, 0, 0), M.SmoothPlastic, false,
		{ Transparency = 1, CanQuery = false, CastShadow = false })
	local g = Instance.new("SurfaceGui")
	g.Face = Enum.NormalId.Front
	g.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	g.PixelsPerStud = 40
	g.LightInfluence = 1
	g.Brightness = 1
	g.Parent = p
	local t = Instance.new("TextLabel")
	t.BackgroundTransparency = 1
	t.Size = UDim2.fromScale(1, 1)
	t.Text = text
	t.TextColor3 = color or C.blood
	t.TextScaled = true
	t.TextWrapped = true
	t.TextTransparency = 0.08
	local ok = pcall(function() t.Font = font or Enum.Font.Creepster end)
	if not ok then t.Font = Enum.Font.PermanentMarker end
	t.Parent = g
	return p
end

---------------------------------------------------------------- sounds (dropped if they do not load)
local sounds = {}
local function sound(name, id, pos, vol, rolloff, looped, speed)
	local holder = mk(F.Sounds, name, Vector3.new(0.4, 0.4, 0.4), CFrame.new(pos), Color3.new(0, 0, 0), M.SmoothPlastic, false,
		{ Transparency = 1, CanQuery = false, CastShadow = false })
	local snd = Instance.new("Sound")
	snd.Name = name
	snd.SoundId = "rbxassetid://" .. tostring(id)
	snd.Volume = vol
	snd.Looped = looped ~= false
	snd.PlaybackSpeed = speed or 1
	snd.RollOffMode = Enum.RollOffMode.InverseTapered
	snd.RollOffMinDistance = 4
	snd.RollOffMaxDistance = rolloff or 40
	snd.Parent = holder
	table.insert(sounds, snd)
	return snd
end

local results = { entry = "?", meshShell = "?", collision = "?", hidden = 0 }

---------------------------------------------------------------- 1. entry: hide RacFloor1's decorative leaf, build a working one
local stairHall = workspace:FindFirstChild("RacFloor1Fixes") and workspace.RacFloor1Fixes:FindFirstChild("StairHall")
local HIDE_NAMES = { "BasementEntryLeaf", "BasementEntryKickPlate", "BasementEntryLever" }
local function hidePart(p)
	if not p:IsA("BasePart") then return false end
	if p:GetAttribute("RacBasementHidden") then return false end
	p:SetAttribute("RacBasementHidden", true)
	p:SetAttribute("RacBasementOrigTransparency", p.Transparency)
	p.Transparency = 1
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	for _, d in ipairs(p:GetDescendants()) do
		if d:IsA("Decal") or d:IsA("Texture") then d.Transparency = 1
		elseif d:IsA("SurfaceGui") or d:IsA("ProximityPrompt") then d.Enabled = false end
	end
	results.hidden += 1
	log("HIDDEN|%s|was at %.2f,%.2f,%.2f|transparency 1, collide off (not destroyed)", p:GetFullName(), p.Position.X, p.Position.Y, p.Position.Z)
	return true
end

local gate = { parts = {}, rel = {}, open = false, busy = false, angle = 0 }
local ok1, err1 = pcall(function()
	local srcs = {}
	for _, n in ipairs(HIDE_NAMES) do
		local p = stairHall and stairHall:FindFirstChild(n)
		if p and p:IsA("BasePart") then srcs[n] = p end
	end
	local gm = model(F.Entry, "BasementGate")
	local function addLeafPart(p)
		p.Anchored = true
		p.Parent = gm
		table.insert(gate.parts, p)
		gate.rel[p] = HINGE:ToObjectSpace(p.CFrame)
	end
	if srcs.BasementEntryLeaf then
		for _, n in ipairs(HIDE_NAMES) do
			local s = srcs[n]
			if s then
				local c = s:Clone()
				c.Name = n:gsub("BasementEntry", "BasementGate")
				c.CanCollide = (n == "BasementEntryLeaf")
				c.CanQuery = true
				c.CanTouch = false
				for _, d in ipairs(c:GetChildren()) do
					if d:IsA("ProximityPrompt") or d:IsA("Script") or d:IsA("LocalScript") then d:Destroy() end
				end
				addLeafPart(c)
				partCount += 1
			end
		end
		for _, n in ipairs(HIDE_NAMES) do
			if srcs[n] then hidePart(srcs[n]) end
		end
		results.entry = "cloned RacFloor1 leaf"
	else
		-- RacFloor1's leaf is missing: build the same grey metal leaf
		addLeafPart(box(gm, "BasementGateLeaf", FACE_X + 0.02, FACE_X + 0.08, 0, DOOR_H, DOOR_Z0, DOOR_Z1, Color3.fromRGB(128, 132, 136), M.Metal, true))
		addLeafPart(box(gm, "BasementGateKickPlate", FACE_X + 0.08, FACE_X + 0.1, 0.05, 0.85, DOOR_Z0 + 0.1, DOOR_Z1 - 0.1, Color3.fromRGB(150, 152, 156), M.Metal, false))
		addLeafPart(box(gm, "BasementGateLever", FACE_X + 0.08, FACE_X + 0.2, 3.0, 3.1, DOOR_Z1 - 0.75, DOOR_Z1 - 0.2, Color3.fromRGB(170, 172, 176), M.Metal, false))
		results.entry = "built leaf (RacFloor1 leaf not found)"
	end
	-- the leaf swings INTO the tunnel (never into the hallway)
	local promptPart = box(gm, "BasementGatePromptAnchor", WALL_IN + 0.1, FACE_X - 0.1, 3.0, 3.4, 39.8, 40.2, Color3.new(0, 0, 0), M.SmoothPlastic, false,
		{ Transparency = 1, CanQuery = false, CastShadow = false })
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "BasementGatePrompt"
	prompt.ActionText = "Open"
	prompt.ObjectText = "Basement"
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 8
	prompt.RequiresLineOfSight = false
	prompt.Parent = promptPart
	local creak = Instance.new("Sound")
	creak.Name = "GateCreak"
	creak.SoundId = "rbxassetid://9116604192" -- Metal Door Creak 1 (same id RacAtmosphere uses)
	creak.Volume = 0.55
	creak.RollOffMaxDistance = 40
	creak.Parent = promptPart
	table.insert(sounds, creak)
	local av = Instance.new("NumberValue")
	av.Name = "GateAngle"
	av.Parent = gm
	av.Changed:Connect(function(a)
		local rot = HINGE * CFrame.Angles(0, math.rad(a), 0)
		for _, p in ipairs(gate.parts) do
			p.CFrame = rot * gate.rel[p]
		end
	end)
	prompt.Triggered:Connect(function()
		if gate.busy then return end
		gate.busy = true
		gate.open = not gate.open
		prompt.ActionText = gate.open and "Close" or "Open"
		if creak.IsLoaded then creak:Play() end
		local tw = TweenService:Create(av, TweenInfo.new(1.1, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut), { Value = gate.open and -90 or 0 })
		tw:Play()
		tw.Completed:Wait()
		gate.busy = false
	end)
	log("ENTRY|leaf %s|hinge X %.2f Z %.2f|opening Z %.2f..%.2f y 0..%.2f in face X %.2f|swings into the tunnel (-X), prompt 'Open' 8 studs",
		results.entry, HINGE.X, HINGE.Z, DOOR_Z0, DOOR_Z1, DOOR_H, FACE_X)
end)
if not ok1 then failLine("entry", err1) end

-- RacFloor1 rebuilds its StairHall on a re-run: keep its decorative leaf hidden for the first two minutes
task.spawn(function()
	local tEnd = os.clock() + 120
	while os.clock() < tEnd do
		task.wait(3)
		local fx = workspace:FindFirstChild("RacFloor1Fixes")
		local sh = fx and fx:FindFirstChild("StairHall")
		if sh then
			for _, n in ipairs(HIDE_NAMES) do
				local p = sh:FindFirstChild(n)
				if p and p:IsA("BasePart") and not p:GetAttribute("RacBasementHidden") then hidePart(p) end
			end
		end
	end
end)

---------------------------------------------------------------- 2. collision: open the face slab at the doorway only
local ok2, err2 = pcall(function()
	local colFolder = workspace:FindFirstChild("RAC_Tour") and workspace.RAC_Tour:FindFirstChild("_Collision")
	local target
	if colFolder then
		for _, c in ipairs(colFolder:GetChildren()) do
			if c:IsA("BasePart") and c.CanCollide then
				local p, sz = c.Position, c.Size
				if math.abs(p.X - (-28.08)) < 0.15 and math.abs(p.Z - 40.19) < 0.3 and math.abs(p.Y - 4.35) < 0.3
					and math.abs(sz.X - 5.78) < 0.1 and math.abs(sz.Y - 8.69) < 0.1 then
					target = c
					break
				end
			end
		end
	end
	if not target then
		results.collision = "face slab not found (doorway may be blocked)"
		failLine("collision", "no _Collision.c at -28.08,4.35,40.19 size 5.78x8.69 (doorway left as it was)")
		return
	end
	target:SetAttribute("RacBasementCollisionOff", true)
	target.CanCollide = false
	local cm = model(F.Entry, "FaceCollision")
	local inv = { Transparency = 1, CastShadow = false }
	box(cm, "FaceCollision_South", WALL_IN, FACE_X, 0, 8.69, 37.30, DOOR_Z0, Color3.new(1, 1, 1), M.SmoothPlastic, true, inv)
	box(cm, "FaceCollision_North", WALL_IN, FACE_X, 0, 8.69, DOOR_Z1, 43.08, Color3.new(1, 1, 1), M.SmoothPlastic, true, inv)
	box(cm, "FaceCollision_Head", WALL_IN, FACE_X, DOOR_H, 8.69, DOOR_Z0, DOOR_Z1, Color3.new(1, 1, 1), M.SmoothPlastic, true, inv)
	results.collision = "ok"
	log("HIDDEN|%s|collision slab X -28.28..-27.88 Z 37.30..43.08: CanCollide off, rebuilt as 3 invisible parts around the doorway", target:GetFullName())
end)
if not ok2 then failLine("collision", err2) end

---------------------------------------------------------------- 3. landing tunnel + stairwell (inside the hollow under the floor-2 landing)
local ok3, err3 = pcall(function()
	local e = F.Entry
	local frameColor, frameMat = Color3.fromRGB(205, 196, 174), M.SmoothPlastic
	local fl = stairHall and stairHall:FindFirstChild("BasementEntryFrameL")
	if fl and fl:IsA("BasePart") then frameColor, frameMat = fl.Color, fl.Material end
	-- reveal liners (the cut wall has no thickness faces) + threshold
	box(e, "RevealSouth", WALL_IN, FACE_X, 0, DOOR_H, DOOR_Z0 - 0.2, DOOR_Z0, frameColor, frameMat, false)
	box(e, "RevealNorth", WALL_IN, FACE_X, 0, DOOR_H, DOOR_Z1, DOOR_Z1 + 0.2, frameColor, frameMat, false)
	box(e, "RevealHead", WALL_IN, FACE_X, DOOR_H, DOOR_H + 0.2, DOOR_Z0 - 0.2, DOOR_Z1 + 0.2, frameColor, frameMat, false)
	box(e, "Threshold", WALL_IN - 0.02, FACE_X + 0.05, -0.1, 0.04, DOOR_Z0, DOOR_Z1, Color3.fromRGB(70, 70, 72), M.Metal, false)
	-- tunnel X -35.4..-28.28 (floor collision is the RAC slab at Y 0; this plank is only the look)
	box(e, "TunnelFloor", TUN_X0, WALL_IN - 0.02, -0.1, 0.03, TUN_Z0, TUN_Z1, C.floor, M.Concrete, false)
	box(e, "TunnelWallSouth", TUN_X0, WALL_IN, -0.1, TOP_CEIL + 0.2, TUN_Z0 - 0.4, TUN_Z0, C.block, M.Brick, true)
	box(e, "TunnelWallNorth", TUN_X0, WALL_IN, -0.1, TOP_CEIL + 0.2, TUN_Z1, TUN_Z1 + 0.4, C.block, M.Brick, true)
	box(e, "TunnelCeiling", TUN_X0, WALL_IN, TOP_CEIL, TOP_CEIL + 0.15, TUN_Z0 - 0.4, TUN_Z1 + 0.35, C.ceil, M.Concrete, false)
	-- shaft shell
	local s = F.Stairs
	box(s, "StairShaftWallWest", SH_X0 - 0.4, SH_X0, -18, TOP_CEIL + 0.2, TUN_Z0 - 0.4, SH_Z1 + 0.4, C.block, M.Brick, true)
	box(s, "StairShaftWallSouth", SH_X0 - 0.4, TUN_X0 + 0.4, -18, TOP_CEIL + 0.2, TUN_Z0 - 0.4, TUN_Z0, C.block, M.Brick, true)
	box(s, "StairShaftWallNorth", SH_X0 - 0.4, TUN_X0 + 0.4, -18, TOP_CEIL + 0.2, SH_Z1, SH_Z1 + 0.4, C.block, M.Brick, true)
	box(s, "StairShaftWallEastLow", TUN_X0, TUN_X0 + 0.4, -18, -0.1, TUN_Z0, DIV_Z0, C.block, M.Brick, true)
	box(s, "StairShaftWallEastHigh", TUN_X0, TUN_X0 + 0.4, CEIL, TOP_CEIL + 0.2, DIV_Z0, SH_Z1, C.block, M.Brick, true)
	box(s, "StairShaftCeiling", SH_X0 - 0.35, TUN_X0, TOP_CEIL, TOP_CEIL + 0.15, TUN_Z0 - 0.4, SH_Z1 + 0.35, C.ceil, M.Concrete, false)
	box(s, "StairShaftBottom", SH_X0, TUN_X0, -18.4, -18, TUN_Z0, SH_Z1, C.floor, M.Concrete, false)
	box(s, "StairDivider", LAND_X, TUN_X0, -18, TOP_CEIL, DIV_Z0, DIV_Z1, C.block, M.Brick, true)
	box(s, "StairLandingMid", SH_X0, LAND_X, -18, LAND_Y, TUN_Z0, SH_Z1, C.stair, M.Concrete, true)
	box(s, "StairLandingMidNosing", LAND_X - 0.25, LAND_X, LAND_Y - 0.01, LAND_Y + 0.01, TUN_Z0, TUN_Z1, C.nose, M.SmoothPlastic, false)
	-- flight B tunnel (below Y 0)
	box(s, "StairTunnelSouth", TUN_X0, FOOT_X - 0.93, -18, CEIL + 0.4, DIV_Z0, DIV_Z1, C.block, M.Brick, true)
	box(s, "StairTunnelNorth", TUN_X0, FOOT_X - 0.93, -18, CEIL + 0.4, SH_Z1, SH_Z1 + 0.4, C.block, M.Brick, true)
	box(s, "StairTunnelCeiling", TUN_X0, FOOT_X - 0.93, CEIL, CEIL + 0.4, DIV_Z0, SH_Z1 + 0.4, C.ceil, M.Concrete, true)

	-- a flight: visible steps (no collision) + one invisible smooth ramp that players actually walk on
	local function flight(name, xTop, xBot, yTop, z0, z1)
		local dir = (xBot > xTop) and 1 or -1
		local run = math.abs(xBot - xTop)
		local drop = run * SLOPE
		local yBot = yTop - drop
		local n = math.floor(run / 0.5 + 0.5)
		local stepRun = run / n
		local stepRise = drop / n
		for i = 1, n do
			local xa = xTop + dir * (i - 1) * stepRun
			local xb = xTop + dir * i * stepRun
			local top = yTop - stepRise * (i - 0.5)
			box(s, name .. "Step" .. i, xa, xb, math.min(yBot - 1, top - 1), top, z0, z1, C.stair, M.Concrete, false)
			box(s, name .. "StepNosing" .. i, xa, xa + dir * 0.12, top - 0.005, top + 0.012, z0 + 0.05, z1 - 0.05, C.nose, M.SmoothPlastic, false)
		end
		local theta = -dir * math.atan(SLOPE)
		local len = math.sqrt(run * run + drop * drop) + 0.2
		local mid = Vector3.new((xTop + xBot) / 2, (yTop + yBot) / 2, (z0 + z1) / 2)
		local ramp = mk(s, name .. "Ramp", Vector3.new(len, 1, z1 - z0), CFrame.new(mid) * CFrame.Angles(0, 0, theta) * CFrame.new(0, -0.5, 0),
			Color3.new(0.5, 0.5, 0.5), M.SmoothPlastic, true, { Transparency = 1, CastShadow = false })
		-- wall handrail
		local railZ = (dir < 0) and (z0 + 0.25) or (z1 - 0.25)
		cyl(s, name .. "Handrail", Vector3.new(xTop, yTop + 3, railZ), Vector3.new(xBot, yBot + 3, railZ), 0.18, C.steel, M.Metal, false)
		log("STAIRS|%s|X %.2f -> %.2f|Y %.2f -> %.2f|Z %.2f..%.2f|%d steps %.2f x %.3f|ramp slope %.1f deg", name, xTop, xBot, yTop, yBot, z0, z1, n, stepRun, stepRise, math.deg(math.atan(SLOPE)))
		return ramp
	end
	anchor("EntryTunnel", TUN_X0, WALL_IN, 0, TOP_CEIL, TUN_Z0, TUN_Z1)
	anchor("Stairwell", SH_X0, TUN_X0, LAND_Y, TOP_CEIL, TUN_Z0, SH_Z1)
	anchor("LowerFlight", TUN_X0, FOOT_X, FLOOR, CEIL, DIV_Z1, SH_Z1)
	flight("StairFlightA", TUN_X0, LAND_X, 0, TUN_Z0, TUN_Z1)
	flight("StairFlightB", LAND_X, FOOT_X, LAND_Y, DIV_Z1, SH_Z1)
	-- a stencil on the landing wall
	writing("Stencil_B1", "B1", Vector3.new(SH_X0, LAND_Y + 4.2, 40.0), Vector3.new(1, 0, 0), 2.4, 1.6, Color3.fromRGB(150, 140, 110), Enum.Font.Arcade)
	writing("Stencil_B1_Arrow", "BASEMENT  B1", Vector3.new(-31.8, 4.6, TUN_Z1), Vector3.new(0, 0, -1), 3.4, 0.7, Color3.fromRGB(150, 140, 110), Enum.Font.Arcade)
	log("ENTRY|tunnel X %.2f..%.2f Z %.2f..%.2f floor 0 ceiling %.1f|shaft X %.2f..%.2f Z %.2f..%.2f|mid landing Y %.2f|foot X %.2f",
		TUN_X0, WALL_IN, TUN_Z0, TUN_Z1, TOP_CEIL, SH_X0, TUN_X0, TUN_Z0, SH_Z1, LAND_Y, FOOT_X)
end)
if not ok3 then failLine("stairs", err3) end

---------------------------------------------------------------- 4. AI: no-go volumes for pathfinding (Dan's PathUtil costs RacStairsNoAccess = math.huge)
local ok4, err4 = pcall(function()
	local function zone(name, x0, x1, y0, y1, z0, z1)
		local z = box(F.Zones, name, x0, x1, y0, y1, z0, z1, Color3.new(1, 0, 0), M.SmoothPlastic, false,
			{ Transparency = 1, CanQuery = false, CastShadow = false })
		local mod = Instance.new("PathfindingModifier")
		mod.Label = "RacStairsNoAccess"
		mod.PassThrough = false
		mod.Parent = z
		CollectionService:AddTag(z, "DanStairs")
		return z
	end
	zone("BasementStairsNoAccess_Tunnel", TUN_X0, WALL_IN, 0, TOP_CEIL - 0.2, TUN_Z0, TUN_Z1)
	zone("BasementStairsNoAccess_Shaft", SH_X0, TUN_X0, FLOOR, TOP_CEIL - 0.2, TUN_Z0, SH_Z1)
	zone("BasementStairsNoAccess_Lower", TUN_X0, FOOT_X, FLOOR, CEIL - 0.1, DIV_Z1, SH_Z1)
	log("AI|PathfindingModifier RacStairsNoAccess (PassThrough false) + tag DanStairs on 3 volumes: tunnel, shaft, lower flight")
end)
if not ok4 then failLine("ai", err4) end

---------------------------------------------------------------- 5. the basement rooms (floor Y -16, all under the map)
local ok5, err5 = pcall(function()
	local fullH = CEIL - FLOOR
	room("FootOfStairs", -31.4, -27.0, 40.1, 46.3, { gaps = { W = { { DIV_Z1, SH_Z1 } }, E = { { 40.5, 44.5 } } } })
	room("CorridorNorth", -27.0, -2.0, 40.1, 44.9, { skip = { W = true }, gaps = { S = { { -23.0, -19.5, 8 }, { -11.0, -8.0, 8 } } } })
	room("BoilerRoom", -27.0, -15.0, 26.6, 40.1, { skip = { N = true }, wallMat = M.Brick, wallColor = C.block })
	room("StorageCages", -15.0, -2.0, 26.6, 40.1, { skip = { N = true, W = true }, gaps = { S = { { -7.0, -3.0 } } } })
	room("CorridorSouth", -7.4, -2.6, 9.6, 26.6, { skip = { N = true, S = true }, gaps = { W = { { 16.0, 19.0, 7.5 } } } })
	room("SleepingRoom", -15.4, -7.4, 13.6, 22.0, { skip = { E = true }, wallMat = M.Brick, wallColor = C.block })
	room("GymJunkRoom", -20.4, -0.6, -2.4, 9.6, { gaps = { N = { { -7.0, -3.0 } }, W = { { 2.0, 6.0 } } } })
	room("DeadEnd1", -32.4, -20.4, 1.6, 6.4, { skip = { E = true }, gaps = { W = { { 2.7, 5.3, 7.2 } } } })
	room("DeadEnd2", -40.4, -32.4, 2.3, 5.7, { skip = { E = true }, gaps = { W = { { 2.9, 5.1, 6.4 } } }, ceil = FLOOR + 7.2 })
	room("DeadEnd3", -46.4, -40.4, 2.5, 5.5, { skip = { E = true }, ceil = FLOOR + 6.4, wallColor = Color3.fromRGB(96, 92, 86) })
	local _ = fullH
end)
if not ok5 then failLine("rooms", err5) end

---------------------------------------------------------------- 6. props
local propCount0 = 0
local ok6, err6 = pcall(function()
	propCount0 = partCount
	local P = F.Props
	local Y = FLOOR

	-- exposed pipes along the north corridor + brackets, and a run into the boiler room
	local pipes = model(P, "Pipes")
	for i, spec in ipairs({ { -5.3, 44.0, 0.7, C.rust, M.CorrodedMetal }, { -5.9, 43.3, 0.5, C.pipe, M.Metal }, { -5.2, 42.5, 0.35, C.rust, M.CorrodedMetal } }) do
		cyl(pipes, "PipeNorth" .. i, Vector3.new(-30.8, spec[1], spec[2]), Vector3.new(-2.6, spec[1], spec[2]), spec[3], spec[4], spec[5], false)
	end
	for x = -29, -3, 4 do
		box(pipes, "PipeHanger", x - 0.08, x + 0.08, -6.3, CEIL, 42.2, 44.4, C.steel, M.Metal, false)
	end
	cyl(pipes, "PipeToBoiler", Vector3.new(-21.0, -5.3, 44.0), Vector3.new(-21.0, -5.3, 33.0), 0.7, C.rust, M.CorrodedMetal, false)
	cyl(pipes, "PipeSouth", Vector3.new(-4.0, -5.4, 40.0), Vector3.new(-4.0, -5.4, 10.0), 0.55, C.rust, M.CorrodedMetal, false)
	cyl(pipes, "PipeSouth2", Vector3.new(-6.2, -6.0, 26.0), Vector3.new(-6.2, -6.0, 10.0), 0.35, C.pipe, M.Metal, false)
	cyl(pipes, "PipeDeadEnd", Vector3.new(-20.6, -5.2, 5.6), Vector3.new(-32.0, -5.2, 5.6), 0.45, C.rust, M.CorrodedMetal, false)
	-- a burst joint with a valve wheel
	cyl(pipes, "ValveWheel", Vector3.new(-14.0, -5.6, 43.3), Vector3.new(-14.0, -5.4, 43.3), 1.2, C.blood, M.Metal, false)

	-- boiler
	local b = model(P, "Boiler")
	box(b, "BoilerBase", -24.8, -19.2, Y, Y + 0.8, 27.6, 35.6, Color3.fromRGB(70, 70, 70), M.Concrete, true)
	cyl(b, "BoilerTank", Vector3.new(-22, Y + 3.6, 27.8), Vector3.new(-22, Y + 3.6, 35.4), 5.4, Color3.fromRGB(70, 66, 60), M.CorrodedMetal, true)
	cyl(b, "BoilerFrontCap", Vector3.new(-22, Y + 3.6, 35.4), Vector3.new(-22, Y + 3.6, 35.7), 4.6, Color3.fromRGB(52, 50, 46), M.Metal, false)
	box(b, "BoilerFireboxHatch", -23.0, -21.0, Y + 1.6, Y + 3.0, 35.66, 35.8, Color3.fromRGB(30, 28, 26), M.Metal, false)
	cyl(b, "BoilerFlue", Vector3.new(-22, Y + 6.2, 30.0), Vector3.new(-22, CEIL, 30.0), 1.4, Color3.fromRGB(80, 78, 74), M.Metal, false)
	cyl(b, "BoilerGauge", Vector3.new(-20.6, Y + 5.2, 35.5), Vector3.new(-20.6, Y + 5.2, 35.75), 0.9, Color3.fromRGB(200, 196, 184), M.SmoothPlastic, false)
	box(b, "BoilerGaugeNeedle", -20.62, -20.58, Y + 5.2, Y + 5.55, 35.76, 35.78, C.blood, M.SmoothPlastic, false)
	cyl(b, "BoilerValve", Vector3.new(-23.8, Y + 6.3, 33.4), Vector3.new(-23.8, Y + 6.5, 33.4), 1.3, C.blood, M.Metal, false)
	cyl(b, "WaterHeater", Vector3.new(-17.0, Y, 38.0), Vector3.new(-17.0, Y + 6.5, 38.0), 2.6, Color3.fromRGB(150, 146, 136), M.Metal, true)
	box(b, "FuseBox", -26.6, -26.3, Y + 4.0, Y + 6.4, 37.0, 38.8, Color3.fromRGB(90, 96, 92), M.Metal, false)
	box(b, "FuseBoxDoorAjar", -26.3, -25.2, Y + 4.0, Y + 6.4, 38.75, 38.85, Color3.fromRGB(90, 96, 92), M.Metal, false)
	writing("BoilerStencil", "BOILER RM B-03\nAUTHORIZED PERSONNEL ONLY", Vector3.new(-15.4, Y + 6.5, 33.0), Vector3.new(-1, 0, 0), 5, 1.6, Color3.fromRGB(140, 130, 100), Enum.Font.Arcade)
	sound("BoilerHum", 9112825337, Vector3.new(-22, Y + 3, 33), 0.35, 45, true) -- Machine Room 2

	-- storage cages
	local function cage(name, x0, x1, z0, z1, gateSide)
		local m = model(P, name)
		local h = 8
		for _, c in ipairs({ { x0, z0 }, { x0, z1 }, { x1, z0 }, { x1, z1 } }) do
			box(m, "Post", c[1] - 0.1, c[1] + 0.1, Y, Y + h, c[2] - 0.1, c[2] + 0.1, C.steel, M.Metal, true)
		end
		box(m, "TopRail", x0, x1, Y + h - 0.1, Y + h + 0.1, z0 - 0.06, z0 + 0.06, C.steel, M.Metal, false)
		box(m, "TopRail", x0, x1, Y + h - 0.1, Y + h + 0.1, z1 - 0.06, z1 + 0.06, C.steel, M.Metal, false)
		box(m, "TopRail", x0 - 0.06, x0 + 0.06, Y + h - 0.1, Y + h + 0.1, z0, z1, C.steel, M.Metal, false)
		box(m, "TopRail", x1 - 0.06, x1 + 0.06, Y + h - 0.1, Y + h + 0.1, z0, z1, C.steel, M.Metal, false)
		local function bars(a0, a1, fixed, alongX)
			local n = math.floor((a1 - a0) / 0.45)
			for i = 1, n - 1 do
				local a = a0 + (a1 - a0) * i / n
				if alongX then
					box(m, "Bar", a - 0.04, a + 0.04, Y, Y + h, fixed - 0.04, fixed + 0.04, C.steel, M.Metal, true)
				else
					box(m, "Bar", fixed - 0.04, fixed + 0.04, Y, Y + h, a - 0.04, a + 0.04, C.steel, M.Metal, true)
				end
			end
		end
		bars(x0, x1, z0, true)
		bars(x0, x1, z1, true)
		bars(z0, z1, x0, false)
		bars(z0, z1, x1, false)
		box(m, "Padlock", (gateSide or x1) - 0.12, (gateSide or x1) + 0.12, Y + 3.4, Y + 3.8, (z0 + z1) / 2 - 0.15, (z0 + z1) / 2 + 0.15, C.gold, M.Metal, false)
		return m
	end
	local function crate(parent, name, cx, cz, w, h, d, yaw, y0)
		return mk(parent, name, Vector3.new(w, h, d), CFrame.new(cx, (y0 or Y) + h / 2, cz) * CFrame.Angles(0, math.rad(yaw or 0), 0), C.card, M.Cardboard, true)
	end
	local cg1 = cage("Cage1", -14.4, -11.4, 27.6, 32.4, -11.4)
	local cg2 = cage("Cage2", -14.4, -11.4, 33.0, 37.8, -11.4)
	local cg3 = cage("Cage3", -6.2, -2.8, 33.4, 39.2, -6.2)
	crate(cg1, "Box", -13.6, 28.6, 1.4, 1.2, 1.4, 8)
	crate(cg1, "Box", -13.4, 28.7, 1.2, 1.0, 1.2, -14, Y + 1.2)
	crate(cg1, "Box", -12.4, 31.4, 1.6, 1.6, 1.6, 30)
	crate(cg3, "Box", -3.6, 38.4, 1.4, 1.4, 1.4, 3)
	crate(cg3, "Box", -3.5, 36.8, 1.2, 0.9, 1.6, 40)
	-- old volleyball cart in cage 3
	local cart = model(cg3, "OldBallCart")
	box(cart, "CartFrame", -5.6, -3.6, Y + 0.4, Y + 0.5, 34.0, 35.6, C.steel, M.Metal, false)
	for i = 0, 5 do
		local bp = Vector3.new(-5.2 + (i % 3) * 0.7, Y + 0.95, 34.4 + math.floor(i / 3) * 0.75)
		mk(cart, "OldVolleyball", Vector3.new(0.7, 0.62, 0.7), CFrame.new(bp), (i % 2 == 0) and Color3.fromRGB(180, 170, 120) or Color3.fromRGB(70, 80, 120), M.Fabric, false, { Shape = Enum.PartType.Ball })
	end

	-- mannequins
	local function mannequin(name, feet, yaw, opts)
		opts = opts or {}
		local m = model(P, name)
		local base = CFrame.new(feet) * CFrame.Angles(0, math.rad(yaw), 0)
		local function limb(n, size, off, rot, collide)
			return mk(m, n, size, base * CFrame.new(off) * (rot or CFrame.new()), opts.color or C.skin, M.SmoothPlastic, collide == true)
		end
		limb("LegL", Vector3.new(0.6, 2.6, 0.6), Vector3.new(-0.4, 1.3, 0))
		limb("LegR", Vector3.new(0.6, 2.6, 0.6), Vector3.new(0.4, 1.3, 0))
		limb("Torso", Vector3.new(1.7, 2.2, 0.9), Vector3.new(0, 3.7, 0))
		if not opts.noArmL then limb("ArmL", Vector3.new(0.45, 2.3, 0.45), Vector3.new(-1.1, 3.6, 0), CFrame.Angles(0, 0, math.rad(-6))) end
		if opts.reach then
			limb("ArmR", Vector3.new(0.45, 2.3, 0.45), Vector3.new(1.0, 4.2, -0.9), CFrame.Angles(math.rad(80), 0, 0))
		else
			limb("ArmR", Vector3.new(0.45, 2.3, 0.45), Vector3.new(1.1, 3.6, 0), CFrame.Angles(0, 0, math.rad(6)))
		end
		limb("Neck", Vector3.new(0.35, 0.35, 0.35), Vector3.new(0, 4.95, 0))
		local head = limb("Head", Vector3.new(1.0, 1.25, 1.0), Vector3.new(0, 5.65, 0), opts.tilt and CFrame.Angles(0, 0, math.rad(opts.tilt)) or nil)
		head.Shape = Enum.PartType.Ball
		head.Size = Vector3.new(1.15, 1.15, 1.15)
		m.PrimaryPart = m:FindFirstChild("Torso")
		return m
	end
	mannequin("Mannequin_Cage", Vector3.new(-12.9, Y, 35.4), -90, { tilt = 14 }) -- stands inside cage 2, facing the walkway
	mannequin("Mannequin_Watcher", Vector3.new(-3.6, Y, 42.5), 90, { reach = true }) -- far end of the north corridor; the client turns it toward you when you aren't looking
	local BUILD_MANNEQUIN_DEADEND = false -- rb41: replaced by JayModules\RacGrinMan (Workspace.RacGrinMan)
	if BUILD_MANNEQUIN_DEADEND then
		mannequin("Mannequin_DeadEnd", Vector3.new(-45.3, Y, 4.0), 90, { noArmL = true, tilt = -10 }) -- faces the end wall
	end

	-- chairs
	local function chair(name, pos, yaw, tipped)
		local m = model(P, name)
		local cf = CFrame.new(pos) * CFrame.Angles(0, math.rad(yaw), 0)
		if tipped then cf = cf * CFrame.new(0, 0.45, 0) * CFrame.Angles(math.rad(90), 0, 0) * CFrame.new(0, -0.45, 0) end
		local seat = Color3.fromRGB(120, 70, 40)
		mk(m, "Seat", Vector3.new(1.6, 0.15, 1.6), cf * CFrame.new(0, 1.6, 0), seat, M.SmoothPlastic, false)
		mk(m, "Back", Vector3.new(1.6, 1.4, 0.15), cf * CFrame.new(0, 2.4, 0.75), seat, M.SmoothPlastic, false)
		for _, o in ipairs({ { -0.7, -0.7 }, { 0.7, -0.7 }, { -0.7, 0.7 }, { 0.7, 0.7 } }) do
			mk(m, "Leg", Vector3.new(0.1, 1.6, 0.1), cf * CFrame.new(o[1], 0.8, o[2]), C.steel, M.Metal, false)
		end
		return m
	end
	chair("Chair_Corridor", Vector3.new(-18.0, Y, 41.6), 200, true)
	chair("Chair_Sleeping1", Vector3.new(-9.0, Y, 15.0), 30, false)
	chair("Chair_Sleeping2", Vector3.new(-9.4, Y, 18.0), 120, true)
	chair("Chair_DeadEnd", Vector3.new(-42.8, Y, 4.0), 90, false) -- faces the end wall, like someone was told to sit there
	chair("Chair_Junk", Vector3.new(-17.8, Y, 7.8), 10, false)

	-- stained mattress, bucket, timesheet clipboard (sleeping room, interior X -15.0..-7.8, Z 14.0..21.6)
	local mat = model(P, "StainedMattress")
	mk(mat, "Mattress", Vector3.new(3.4, 0.6, 6.4), CFrame.new(-12.9, Y + 0.3, 17.6) * CFrame.Angles(0, math.rad(4), 0), Color3.fromRGB(176, 166, 136), M.Fabric, true)
	for i, st in ipairs({ { -13.3, 16.4, 1.6, 1.1, C.stain }, { -12.4, 18.6, 1.0, 1.6, C.stain }, { -13.0, 19.8, 0.7, 0.5, C.blood }, { -12.2, 15.6, 0.5, 0.8, Color3.fromRGB(110, 96, 60) } }) do
		mk(mat, "Stain" .. i, Vector3.new(st[3], 0.02, st[4]), CFrame.new(st[1], Y + 0.61, st[2]) * CFrame.Angles(0, math.rad(i * 37), 0), st[5], M.Fabric, false, { CastShadow = false })
	end
	mk(mat, "Pillow", Vector3.new(1.8, 0.35, 1.0), CFrame.new(-12.8, Y + 0.78, 20.1) * CFrame.Angles(0, math.rad(-8), 0), Color3.fromRGB(150, 140, 116), M.Fabric, false)
	mk(mat, "Blanket", Vector3.new(3.0, 0.12, 2.6), CFrame.new(-11.7, Y + 0.06, 15.0) * CFrame.Angles(0, math.rad(-25), 0), Color3.fromRGB(60, 70, 64), M.Fabric, false)
	cyl(P, "Bucket", Vector3.new(-9.0, Y, 20.6), Vector3.new(-9.0, Y + 1.2, 20.6), 1.1, Color3.fromRGB(90, 92, 96), M.Metal, false)
	local clip = mk(P, "TimesheetClipboard", Vector3.new(0.9, 0.05, 1.2), CFrame.new(-10.2, Y + 0.03, 16.4) * CFrame.Angles(0, math.rad(18), 0), C.wood, M.Wood, false)
	do
		local g = Instance.new("SurfaceGui")
		g.Face = Enum.NormalId.Top
		g.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		g.PixelsPerStud = 120
		g.LightInfluence = 1
		g.Parent = clip
		local t = Instance.new("TextLabel")
		t.Size = UDim2.fromScale(0.9, 0.9)
		t.Position = UDim2.fromScale(0.05, 0.05)
		t.BackgroundColor3 = C.paper
		t.TextColor3 = Color3.fromRGB(30, 30, 40)
		t.TextScaled = true
		t.Font = Enum.Font.IndieFlower
		t.Text = "TIMESHEET\nMon 20.0\nTue 20.0\nWed 20.0\nThu 20.0\nFri 24.0\nSat 31.0\nSun\nsign out: ____"
		t.Parent = g
	end

	-- scattered papers (deterministic)
	local papers = model(P, "ScatteredPapers")
	local areas = { { -26, -3, 40.8, 44.2, 22 }, { -14.6, -8.2, 14.4, 21.2, 16 }, { -6.6, -3.4, 10.4, 26.0, 10 }, { -19.6, -1.4, -1.6, 8.8, 14 }, { -31.8, -21, 2.2, 5.8, 8 } }
	for _, a in ipairs(areas) do
		for _ = 1, a[5] do
			local x, z = rng:NextNumber(a[1], a[2]), rng:NextNumber(a[3], a[4])
			local yel = rng:NextNumber(0, 1)
			local col = C.paper:Lerp(Color3.fromRGB(170, 150, 100), yel * 0.6)
			mk(papers, "Paper", Vector3.new(0.85, 0.02, 1.1), CFrame.new(x, Y + 0.02 + rng:NextNumber(0, 0.03), z) * CFrame.Angles(math.rad(rng:NextNumber(-3, 3)), rng:NextNumber(0, math.pi * 2), 0),
				col, M.SmoothPlastic, false, { CastShadow = false, CanQuery = false })
		end
	end

	-- water: wet streaks under the pipes and puddles (no reflectance, nothing shiny)
	local water = model(P, "Water")
	local function streak(x, z, nx, nz, h)
		local center = Vector3.new(x + nx * 0.02, CEIL - h / 2, z + nz * 0.02)
		mk(water, "WetStreak", Vector3.new(0.6, h, 0.02), CFrame.lookAt(center, center + Vector3.new(nx, 0, nz)), C.wet, M.SmoothPlastic, false, { Transparency = 0.25, CastShadow = false, CanQuery = false })
	end
	streak(-24.0, 44.5, 0, -1, 9.5)
	streak(-12.5, 44.5, 0, -1, 7.0)
	streak(-6.0, 44.5, 0, -1, 11.0)
	streak(-7.0, 20.0, 1, 0, 8.0)
	streak(-15.0, 18.0, 1, 0, 10.0)
	local function puddle(x, z, w, d)
		mk(water, "Puddle", Vector3.new(w, 0.02, d), CFrame.new(x, Y + 0.012, z) * CFrame.Angles(0, rng:NextNumber(0, math.pi), 0), C.wet, M.SmoothPlastic, false, { CastShadow = false, CanQuery = false })
	end
	puddle(-12.5, 43.2, 2.6, 1.8)
	puddle(-6.0, 43.6, 1.4, 2.2)
	puddle(-4.8, 18.2, 2.2, 3.4)
	puddle(-44.0, 4.0, 1.6, 1.2)
	puddle(-24.0, 43.0, 1.2, 1.0)
	sound("DripsNorth", 9112893331, Vector3.new(-12.5, -6, 43.2), 0.45, 30, true)
	sound("DripsSouth", 9112893331, Vector3.new(-4.8, -6, 18.2), 0.4, 30, true, 0.85)
	sound("DripsSleeping", 9112893331, Vector3.new(-12.0, -6, 18.0), 0.3, 24, true, 1.15)
	sound("DripsDeadEnd", 9112893331, Vector3.new(-44.0, -12, 4.0), 0.35, 22, true, 0.7)

	-- dead light fixtures (never lit, no Neon)
	local function deadFixture(x, z, tiltDeg)
		local m = model(P, "DeadFixture")
		local cf = CFrame.new(x, CEIL - 0.6, z) * CFrame.Angles(0, 0, math.rad(tiltDeg or 0))
		mk(m, "Housing", Vector3.new(4, 0.3, 0.8), cf, Color3.fromRGB(150, 150, 146), M.Metal, false)
		mk(m, "DeadTube", Vector3.new(3.6, 0.2, 0.2), cf * CFrame.new(0, -0.2, 0) * CFrame.Angles(0, 0, 0), Color3.fromRGB(120, 120, 116), M.SmoothPlastic, false)
		box(m, "Chain", x - 1.8 - 0.03, x - 1.8 + 0.03, CEIL - 0.5, CEIL, z - 0.03, z + 0.03, C.steel, M.Metal, false)
	end
	deadFixture(-22, 42.5, 0)
	deadFixture(-10, 42.5, 18) -- hangs from one chain
	deadFixture(-5, 15, 0)
	deadFixture(-10, -1, -25)

	-- old broken gym equipment (gym junk room interior X -20.0..-1.0, Z -2.0..9.2; walkway Z 2..6 left clear)
	local g = model(P, "BrokenGymEquipment")
	local tm = model(g, "BrokenTreadmill")
	local tcf = CFrame.new(-11.0, Y + 1.25, -0.4) * CFrame.Angles(0, math.rad(12), 0) * CFrame.Angles(math.rad(80), 0, 0)
	mk(tm, "Deck", Vector3.new(6, 0.6, 2.4), tcf, Color3.fromRGB(40, 40, 42), M.Rubber, true)
	mk(tm, "Console", Vector3.new(0.4, 1.2, 2.4), tcf * CFrame.new(2.9, 0.6, 0), Color3.fromRGB(50, 52, 56), M.SmoothPlastic, false)
	local bench = model(g, "SnappedBench")
	mk(bench, "BenchHalfA", Vector3.new(2.4, 0.5, 1.2), CFrame.new(-10.4, Y + 0.9, 7.6) * CFrame.Angles(0, 0, math.rad(-18)), Color3.fromRGB(30, 30, 32), M.Leather, true)
	mk(bench, "BenchHalfB", Vector3.new(2.4, 0.5, 1.2), CFrame.new(-8.3, Y + 0.6, 7.7) * CFrame.Angles(0, math.rad(8), math.rad(22)), Color3.fromRGB(30, 30, 32), M.Leather, true)
	mk(bench, "BenchLeg", Vector3.new(0.2, 1.2, 1.0), CFrame.new(-11.4, Y + 0.6, 7.6), C.steel, M.Metal, false)
	for i = 1, 7 do
		local x, z = rng:NextNumber(-19, -2), (i % 2 == 0) and rng:NextNumber(-1.6, 1.4) or rng:NextNumber(6.6, 8.8)
		local d = rng:NextNumber(1.2, 2.2)
		mk(g, "WeightPlate", Vector3.new(0.25, d, d), CFrame.new(x, Y + 0.13, z) * CFrame.Angles(0, rng:NextNumber(0, 6.28), math.rad(90)), Color3.fromRGB(34, 34, 36), M.Metal, false, { Shape = Enum.PartType.Cylinder })
	end
	for i = 1, 3 do
		mk(g, "DeflatedBall", Vector3.new(1.0, 0.4, 1.0), CFrame.new(-4 - i * 3.4, Y + 0.2, 8.4 - i * 0.3), (i == 2) and Color3.fromRGB(190, 110, 40) or Color3.fromRGB(190, 180, 140), M.Fabric, false, { Shape = Enum.PartType.Ball })
	end
	local bb = model(g, "LeaningBackboard")
	mk(bb, "Backboard", Vector3.new(6, 3.6, 0.15), CFrame.new(-6.0, Y + 1.9, -1.5) * CFrame.Angles(math.rad(-14), 0, 0), Color3.fromRGB(200, 200, 196), M.SmoothPlastic, false, { Transparency = 0.15 })
	mk(bb, "BackboardCrack", Vector3.new(2.6, 0.05, 0.16), CFrame.new(-6.4, Y + 2.2, -1.48) * CFrame.Angles(math.rad(-14), 0, math.rad(34)), Color3.fromRGB(40, 40, 40), M.SmoothPlastic, false)
	cyl(bb, "Rim", Vector3.new(-6.0, Y + 0.02, -0.4), Vector3.new(-6.0, Y + 0.12, -0.4), 1.6, Color3.fromRGB(170, 70, 30), M.Metal, false)
	local net = model(g, "TornVolleyballNet")
	for i = 1, 9 do
		mk(net, "NetStrand", Vector3.new(rng:NextNumber(1.5, 3.2), 0.06, 0.06), CFrame.new(-2.8 + rng:NextNumber(-1, 1), Y + 0.1 + rng:NextNumber(0, 0.5), 7.6 + rng:NextNumber(-0.8, 0.8)) * CFrame.Angles(0, rng:NextNumber(0, 6.28), rng:NextNumber(-0.5, 0.5)),
			Color3.fromRGB(28, 28, 30), M.Fabric, false)
	end
	mk(net, "NetTape", Vector3.new(4.0, 0.25, 0.05), CFrame.new(-2.6, Y + 0.2, 6.9) * CFrame.Angles(math.rad(80), math.rad(20), 0), Color3.fromRGB(220, 216, 206), M.Fabric, false)
	local lk = model(g, "TippedLocker")
	mk(lk, "LockerBody", Vector3.new(1.5, 6, 1.5), CFrame.new(-16.6, Y + 0.75, -0.8) * CFrame.Angles(0, math.rad(4), math.rad(90)), C.green, M.Metal, true)
	writing("LockerNumber", "11", Vector3.new(-16.6, Y + 1.5, -0.8), Vector3.new(0, 1, 0), 0.8, 0.8, Color3.fromRGB(230, 225, 210), Enum.Font.GothamBlack)

	-- odds and ends
	local flash = model(P, "SomeoneElsesFlashlight")
	cyl(flash, "FlashlightBody", Vector3.new(-5.3, Y + 0.18, 22.0), Vector3.new(-4.2, Y + 0.18, 22.5), 0.32, Color3.fromRGB(30, 30, 34), M.Metal, false)
	cyl(flash, "FlashlightHead", Vector3.new(-4.2, Y + 0.2, 22.5), Vector3.new(-4.0, Y + 0.2, 22.6), 0.45, Color3.fromRGB(40, 40, 44), M.Metal, false)
	mk(P, "LoneSneaker", Vector3.new(0.5, 0.4, 1.1), CFrame.new(-36.5, Y + 0.2, 3.6) * CFrame.Angles(0, math.rad(70), 0), Color3.fromRGB(200, 200, 196), M.Fabric, false)
	for i = 1, 4 do -- drag marks toward the dead end
		mk(P, "DragMark", Vector3.new(3.0, 0.015, 0.12), CFrame.new(-26 - i * 4.2, Y + 0.008, 3.6 + (i % 2) * 0.6), C.stain, M.SmoothPlastic, false, { CastShadow = false, CanQuery = false })
	end
	-- a fake door outline painted on the dead end's end wall (there is nothing behind it)
	local fd = model(P, "PaintedOutlineOnEndWall")
	local ex = -46.0 + 0.02
	box(fd, "OutlineL", ex, ex + 0.02, Y, Y + 4.8, 3.3, 3.4, Color3.fromRGB(30, 28, 26), M.SmoothPlastic, false)
	box(fd, "OutlineR", ex, ex + 0.02, Y, Y + 4.8, 4.6, 4.7, Color3.fromRGB(30, 28, 26), M.SmoothPlastic, false)
	box(fd, "OutlineTop", ex, ex + 0.02, Y + 4.7, Y + 4.8, 3.3, 4.7, Color3.fromRGB(30, 28, 26), M.SmoothPlastic, false)
	for i = 1, 5 do -- scratches at hand height
		mk(fd, "Scratch", Vector3.new(0.02, 0.9, 0.05), CFrame.new(ex + 0.02, Y + 2.6 + i * 0.12, 3.6 + i * 0.18) * CFrame.Angles(math.rad(12), 0, 0), Color3.fromRGB(70, 66, 60), M.SmoothPlastic, false)
	end
end)
if not ok6 then failLine("props", err6) end
local propCount = partCount - propCount0

---------------------------------------------------------------- 7. writing on the walls
local ok7, err7 = pcall(function()
	local Y = FLOOR
	writing("Main_DontStay", "DON'T STAY PAST 20 HOURS", Vector3.new(-15.0, Y + 5.5, 44.5), Vector3.new(0, 0, -1), 14, 3.0, C.blood, Enum.Font.Creepster, -2)
	writing("DeadEnd_DontStay", "DON'T\nSTAY\nPAST\n20\nHOURS", Vector3.new(-46.0, Y + 2.9, 4.0), Vector3.new(1, 0, 0), 2.0, 4.6, C.blood, Enum.Font.Creepster)
	writing("FakeExit", "EXIT >>", Vector3.new(-20.0, Y + 6.2, 7.6), Vector3.new(1, 0, 0), 2.6, 0.9, Color3.fromRGB(150, 140, 110), Enum.Font.Arcade)
	writing("Tally", "IIII IIII IIII IIII\nIIII IIII IIII IIII\nIIII IIII IIII IIII\nIIII IIII IIII IIII", Vector3.new(-15.0, Y + 3.6, 18.0), Vector3.new(1, 0, 0), 4.6, 2.6, Color3.fromRGB(40, 36, 32), Enum.Font.IndieFlower)
	writing("Tally20", "20", Vector3.new(-15.0, Y + 6.2, 20.2), Vector3.new(1, 0, 0), 1.4, 1.2, C.blood, Enum.Font.Creepster, 8)
	writing("WhoSigned", "WHO SIGNED YOU IN?", Vector3.new(-11.0, Y + 4.6, 21.6), Vector3.new(0, 0, -1), 5.4, 1.2, Color3.fromRGB(40, 36, 32), Enum.Font.PermanentMarker, 3)
	writing("DanCant", "DAN CAN'T COME DOWN HERE.\nSOMETHING ELSE CAN.", Vector3.new(-3.0, Y + 4.4, 13.0), Vector3.new(-1, 0, 0), 3.8, 1.6, C.blood, Enum.Font.PermanentMarker, -3)
	writing("TurnBack", "turn back", Vector3.new(-7.0, Y + 2.2, 24.0), Vector3.new(1, 0, 0), 2.0, 0.6, Color3.fromRGB(40, 36, 32), Enum.Font.IndieFlower, 6)
	writing("ClockOut", "CLOCK OUT", Vector3.new(-26.6, Y + 4.2, 33.0), Vector3.new(1, 0, 0), 4.0, 1.2, C.blood, Enum.Font.Creepster, 4)
	writing("BehindYou", "it's behind the door you came in", Vector3.new(-36.0, Y + 3.2, 5.3), Vector3.new(0, 0, -1), 2.6, 0.5, Color3.fromRGB(40, 36, 32), Enum.Font.IndieFlower)
	writing("StillHere", "I'M STILL ON THE CLOCK", Vector3.new(-30.0, Y + 3.8, 6.0), Vector3.new(0, 0, -1), 4.0, 0.8, C.blood, Enum.Font.PermanentMarker, -4)
	writing("Hours", "20:00:01", Vector3.new(-39.0, -6.0, SH_Z1), Vector3.new(0, 0, -1), 2.6, 0.8, C.blood, Enum.Font.Creepster, 2)
end)
if not ok7 then failLine("writing", err7) end

---------------------------------------------------------------- 8. fallback shell for the client (hidden unless the mesh cut fails)
local ok8, err8 = pcall(function()
	local s3 = workspace:FindFirstChild("RAC_Tour") and workspace.RAC_Tour:FindFirstChild("left_stairs_12#2436")
	s3 = s3 and s3:FindFirstChild("left_stairs__s3__c0")
	local color, mat = Color3.fromRGB(226, 223, 215), M.SmoothPlastic
	local info = "s3 not found"
	if s3 and s3:IsA("MeshPart") then
		local hasTex = (s3.TextureID ~= "") or (s3:FindFirstChildOfClass("SurfaceAppearance") ~= nil)
		if not hasTex then color, mat = s3.Color, s3.Material end
		info = ("s3 color %d,%d,%d material %s texture %s surfaceAppearance %s"):format(math.floor(s3.Color.R * 255 + 0.5), math.floor(s3.Color.G * 255 + 0.5), math.floor(s3.Color.B * 255 + 0.5),
			s3.Material.Name, tostring(s3.TextureID), tostring(s3:FindFirstChildOfClass("SurfaceAppearance") ~= nil))
	end
	local sh = F.Shell
	local hide = { Transparency = 1, CanQuery = false, CastShadow = false }
	local function w(name, x0, x1, y0, y1, z0, z1, c, m)
		box(sh, name, x0, x1, y0, y1, z0, z1, c or color, m or mat, false, hide)
	end
	-- block +X face with the doorway
	w("BlockFace_South", WALL_IN, FACE_X, 0, 8.69, 37.30, DOOR_Z0)
	w("BlockFace_North", WALL_IN, FACE_X, 0, 8.69, DOOR_Z1, 43.08)
	w("BlockFace_Head", WALL_IN, FACE_X, DOOR_H, 8.69, DOOR_Z0, DOOR_Z1)
	-- block north face, alcove west wall (around the s1/s2 door, which stays), hallway north wall west end
	w("BlockNorthFace", -31.0, FACE_X, 0, 8.69, 42.88, 43.08)
	w("AlcoveWest_S", -31.39, -31.25, 0, 8.69, 43.08, 43.67)
	w("AlcoveWest_N", -31.39, -31.25, 0, 8.69, 45.73, 46.05)
	w("AlcoveWest_Head", -31.39, -31.25, 5.14, 8.69, 43.67, 45.73)
	w("HallNorthWallWest", -31.39, -23.48, 0, 8.69, 46.05, 46.45)
	-- the wall beside the floor-2 stairs (seen from the stairs)
	w("StairSideWall", -47.66, WALL_IN, 0, 8.69, 37.30, 37.50)
	-- soffit strips at the wall tops (same boxes as their _Collision.c planes)
	w("Soffit1", -28.47, -27.97, 8.29, 8.69, 38.02, 42.56)
	w("Soffit2", -31.21, -27.97, 8.29, 8.69, 42.56, 43.06)
	w("Soffit3", -31.70, -31.20, 8.29, 8.69, 42.56, 46.60)
	w("Soffit4", -47.67, -27.97, 8.29, 8.69, 37.26, 38.06)
	w("Soffit5", -31.20, -23.48, 8.29, 8.69, 46.08, 46.60)
	-- ceiling and alcove floor in case the chunk drew them
	w("Ceiling", -31.39, -23.48, 8.58, 8.70, 37.30, 46.45)
	w("AlcoveFloor", -31.25, FACE_X, -0.1, 0.0, 43.08, 46.05, Color3.fromRGB(198, 186, 160), M.Marble)
	results.meshShell = info
	log("FALLBACKSHELL|%d hidden parts ready (shown by the client only if the mesh cut fails)|%s", #sh:GetChildren(), info)
end)
if not ok8 then failLine("fallbackshell", err8) end

---------------------------------------------------------------- 9. terrain check (a basement full of dirt would be bad)
local ok9, err9 = pcall(function()
	local t = workspace.Terrain
	local region = Region3.new(Vector3.new(-48, -20, -4), Vector3.new(0, -2, 48)):ExpandToGrid(4)
	local mats, occ = t:ReadVoxels(region, 4)
	local filled = 0
	local size = mats.Size
	for x = 1, size.X do
		for y = 1, size.Y do
			for z = 1, size.Z do
				if mats[x][y][z] ~= Enum.Material.Air and occ[x][y][z] > 0 then filled += 1 end
			end
		end
	end
	if filled > 0 then
		t:FillBlock(CFrame.new(-24, -11, 22), Vector3.new(48, 18, 52), Enum.Material.Air) -- runtime only, never saved
		log("TERRAIN|%d terrain voxels under the RAC were cleared to air for this session", filled)
	else
		log("TERRAIN|none under the basement")
	end
end)
if not ok9 then failLine("terrain", err9) end

---------------------------------------------------------------- 10. a scare: footsteps behind you at the dead end
local ok10, err10 = pcall(function()
	local steps = sound("FootstepsBehindYou", 9117991858, Vector3.new(-21.5, FLOOR + 1, 4.0), 0.7, 45, false, 0.85)
	local trig = box(F.Zones, "DeadEndTrigger", -46.0, -41.0, FLOOR, FLOOR + 5, 2.9, 5.1, Color3.new(0, 0, 0), M.SmoothPlastic, false,
		{ Transparency = 1, CanQuery = false, CastShadow = false, CanTouch = true })
	local last = -math.huge
	trig.Touched:Connect(function(hit)
		local hum = hit.Parent and hit.Parent:FindFirstChildOfClass("Humanoid")
		if not hum or not Players:GetPlayerFromCharacter(hit.Parent) then return end
		if os.clock() - last < 45 then return end
		last = os.clock()
		if steps.Parent and steps.IsLoaded then
			task.delay(1.5, function() steps:Play() end)
		end
	end)
end)
if not ok10 then failLine("scare", err10) end


---------------------------------------------------------------- 11. rb2: RatMan replaces the watcher mannequin at the east end of CorridorNorth
-- Gabe: a muscular George Mason men's volleyball player turned into a rat-man, built from Parts (no uploads).
-- Model Workspace.RacBasement.RatMan, PrimaryPart RatManRoot (invisible, anchored, no collide) at the old watcher's spot,
-- feet on the basement floor, facing -X down the corridor like the old watcher (yaw 90). All parts anchored, no collide,
-- no query, no lights / Neon. Attributes on the model: JumpscareReady=true, Triggered=false (+ BoolValue "Triggered").
-- The client turner (RacBasementClient) turns it toward you when you look away, and stops once Triggered is set.
local ok11, err11 = pcall(function()
	local old = root:FindFirstChild("RatMan")
	if old then old:Destroy() end
	local FEET = Vector3.new(-3.6, FLOOR, 42.5) -- old Mannequin_Watcher spot
	local base = CFrame.new(FEET) * CFrame.Angles(0, math.rad(90), 0) -- faces -X
	local rm = Instance.new("Model")
	rm.Name = "RatMan"
	local n = 0
	local SKIN = Color3.fromRGB(226, 184, 150)
	local SKIN_SHADE = Color3.fromRGB(206, 160, 128)
	local HAIR = Color3.fromRGB(206, 146, 82)
	local HAIR2 = Color3.fromRGB(222, 166, 100)
	local PINK = Color3.fromRGB(236, 160, 160)
	local PINK_IN = Color3.fromRGB(206, 112, 118)
	local JERSEY = Color3.fromRGB(14, 62, 40)
	local STRIPE_G = Color3.fromRGB(22, 110, 62)
	local STRIPE_LG = Color3.fromRGB(120, 196, 84)
	local STRIPE_Y = Color3.fromRGB(236, 206, 60)
	local GOLD = Color3.fromRGB(214, 170, 52)
	local WHITE = Color3.fromRGB(240, 240, 236)
	local SHORTS = Color3.fromRGB(18, 24, 22)
	local rr = Random.new(909)

	local function rp(name, size, cf, color, mat, shape)
		local p = Instance.new("Part")
		p.Name = name
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = true
		p.Size = size
		p.CFrame = base * cf
		p.Color = color
		p.Material = mat or Enum.Material.SmoothPlastic
		if shape then p.Shape = shape end
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		p.Parent = rm
		n += 1
		return p
	end
	local function ball(name, d, pos, color, scale)
		local p = rp(name, Vector3.new(d, d, d), CFrame.new(pos), color, Enum.Material.SmoothPlastic, Enum.PartType.Ball)
		if scale then
			local m = Instance.new("SpecialMesh")
			m.MeshType = Enum.MeshType.Sphere
			m.Scale = scale
			m.Parent = p
		end
		return p
	end
	local function at(x, y, z, rot) return CFrame.new(x, y, z) * (rot or CFrame.new()) end

	local rootPart = rp("RatManRoot", Vector3.new(1, 1, 1), CFrame.new(0, 3.2, 0), Color3.new(0, 0, 0))
	rootPart.Transparency = 1
	rootPart.CastShadow = false
	rm.PrimaryPart = rootPart

	-- legs, shoes, shorts
	for _, sx in ipairs({ -1, 1 }) do
		local side = sx < 0 and "L" or "R"
		rp("Thigh" .. side, Vector3.new(0.95, 1.7, 1.0), at(sx * 0.52, 2.35, 0), SKIN)
		ball("Knee" .. side, 0.8, Vector3.new(sx * 0.52, 1.5, 0), SKIN)
		rp("Shin" .. side, Vector3.new(0.72, 1.25, 0.78), at(sx * 0.52, 0.85, 0.02), SKIN)
		rp("Shoe" .. side, Vector3.new(0.8, 0.42, 1.35), at(sx * 0.52, 0.21, -0.22), WHITE)
		rp("ShoeSole" .. side, Vector3.new(0.84, 0.1, 1.4), at(sx * 0.52, 0.05, -0.22), Color3.fromRGB(40, 40, 44))
	end
	rp("Shorts", Vector3.new(2.15, 1.05, 1.25), at(0, 3.25, 0), SHORTS, Enum.Material.Fabric)
	rp("ShortsStripeL", Vector3.new(0.08, 0.95, 1.27), at(-1.06, 3.25, 0), GOLD, Enum.Material.Fabric)
	rp("ShortsStripeR", Vector3.new(0.08, 0.95, 1.27), at(1.06, 3.25, 0), GOLD, Enum.Material.Fabric)

	-- torso: muscular, sleeveless jersey
	local torso = rp("JerseyTorso", Vector3.new(2.3, 2.5, 1.2), at(0, 4.95, 0), JERSEY, Enum.Material.Fabric)
	ball("PecL", 0.95, Vector3.new(-0.52, 5.55, -0.42), JERSEY, Vector3.new(1.1, 0.8, 0.6))
	ball("PecR", 0.95, Vector3.new(0.52, 5.55, -0.42), JERSEY, Vector3.new(1.1, 0.8, 0.6))
	rp("JerseyCollar", Vector3.new(0.9, 0.1, 0.5), at(0, 6.19, -0.3), GOLD, Enum.Material.Fabric)
	-- traps / neck
	ball("TrapL", 0.7, Vector3.new(-0.45, 6.15, 0.05), SKIN, Vector3.new(1.2, 0.6, 1))
	ball("TrapR", 0.7, Vector3.new(0.45, 6.15, 0.05), SKIN, Vector3.new(1.2, 0.6, 1))
	rp("Neck", Vector3.new(0.7, 0.5, 0.7), at(0, 6.1, 0), SKIN)

	-- jersey graphics (front = -Z face). Not glowing: LightInfluence 1, Brightness 1.
	local gui = Instance.new("SurfaceGui")
	gui.Name = "JerseyFront"
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 80
	gui.LightInfluence = 1
	gui.Brightness = 1
	gui.Parent = torso
	local function frame(x, y, w, h, color)
		local f = Instance.new("Frame")
		f.BorderSizePixel = 0
		f.Position = UDim2.fromScale(x, y)
		f.Size = UDim2.fromScale(w, h)
		f.BackgroundColor3 = color
		f.Parent = gui
		return f
	end
	local function text(str, x, y, w, h, color, stroke, font)
		local t = Instance.new("TextLabel")
		t.BackgroundTransparency = 1
		t.Position = UDim2.fromScale(x, y)
		t.Size = UDim2.fromScale(w, h)
		t.Text = str
		t.TextColor3 = color
		t.TextScaled = true
		t.Font = font or Enum.Font.GothamBlack
		if stroke then
			t.TextStrokeColor3 = stroke
			t.TextStrokeTransparency = 0
		end
		t.Parent = gui
		return t
	end
	-- stripes across the middle: green / light green / yellow / light green / green
	frame(0, 0.40, 1, 0.035, STRIPE_G)
	frame(0, 0.435, 1, 0.05, STRIPE_LG)
	frame(0, 0.485, 1, 0.06, STRIPE_Y)
	frame(0, 0.545, 1, 0.05, STRIPE_LG)
	frame(0, 0.595, 1, 0.035, STRIPE_G)
	text("GEORGE MASON", 0.06, 0.17, 0.88, 0.17, WHITE, GOLD)
	-- big 9: gold outline label behind, white label in front
	text("9", 0.30, 0.47, 0.40, 0.50, GOLD)
	local nine = text("9", 0.315, 0.485, 0.37, 0.47, WHITE)
	nine.ZIndex = 2
	-- small adidas-ish mark on the chest (viewer's left = character's right)
	for i = 0, 2 do
		local s = frame(0.15 + i * 0.035, 0.10 - i * 0.012, 0.018, 0.035 + i * 0.018, WHITE)
		s.Rotation = 20
	end
	-- back of the jersey: plain, with a small number too
	local back = Instance.new("SurfaceGui")
	back.Name = "JerseyBack"
	back.Face = Enum.NormalId.Back
	back.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	back.PixelsPerStud = 80
	back.LightInfluence = 1
	back.Brightness = 1
	back.Parent = torso
	local b9 = Instance.new("TextLabel")
	b9.BackgroundTransparency = 1
	b9.Position = UDim2.fromScale(0.3, 0.25)
	b9.Size = UDim2.fromScale(0.4, 0.5)
	b9.Text = "9"
	b9.TextColor3 = WHITE
	b9.TextStrokeColor3 = GOLD
	b9.TextStrokeTransparency = 0
	b9.TextScaled = true
	b9.Font = Enum.Font.GothamBlack
	b9.Parent = back

	-- arms: character's right arm (local -X) hangs; character's left arm (local +X) raised, tossing
	-- hanging arm
	ball("ShoulderR", 1.05, Vector3.new(-1.35, 5.85, 0), SKIN)
	rp("UpperArmR", Vector3.new(0.78, 1.35, 0.8), at(-1.42, 5.15, 0, CFrame.Angles(0, 0, math.rad(-6))), SKIN)
	ball("ElbowR", 0.7, Vector3.new(-1.5, 4.45, 0), SKIN)
	rp("ForearmR", Vector3.new(0.66, 1.25, 0.68), at(-1.52, 3.8, -0.05, CFrame.Angles(math.rad(-8), 0, math.rad(-3))), SKIN)
	ball("HandR", 0.72, Vector3.new(-1.55, 3.05, -0.15), SKIN, Vector3.new(0.9, 1.1, 0.7))
	-- raised arm: upper arm out to the side, forearm up, open hand
	ball("ShoulderL", 1.05, Vector3.new(1.35, 5.85, 0), SKIN)
	rp("UpperArmL", Vector3.new(1.25, 0.78, 0.8), at(1.95, 5.75, -0.05, CFrame.Angles(0, 0, math.rad(-12))), SKIN)
	ball("ElbowL", 0.72, Vector3.new(2.5, 5.62, -0.08), SKIN)
	rp("ForearmL", Vector3.new(0.66, 1.25, 0.68), at(2.62, 6.25, -0.12, CFrame.Angles(0, 0, math.rad(-10))), SKIN)
	rp("HandL", Vector3.new(0.75, 0.3, 0.8), at(2.72, 6.95, -0.15), SKIN) -- palm up
	for i = 0, 3 do -- curled fingers
		rp("FingerL" .. (i + 1), Vector3.new(0.15, 0.32, 0.16), at(2.46 + i * 0.18, 7.12, -0.5, CFrame.Angles(math.rad(-35), 0, 0)), SKIN)
	end
	rp("ThumbL", Vector3.new(0.16, 0.3, 0.16), at(2.36, 7.05, -0.05, CFrame.Angles(0, 0, math.rad(40))), SKIN)

	-- volleyball floating above the raised hand: white with blue and red panels
	local ballPos = Vector3.new(2.75, 8.25, -0.15)
	local vb = ball("Volleyball", 1.25, ballPos, WHITE)
	local panels = {
		{ Vector3.new(1, 0.3, 0.2), Color3.fromRGB(30, 70, 160) }, { Vector3.new(-1, 0.2, -0.3), Color3.fromRGB(30, 70, 160) },
		{ Vector3.new(0.2, 1, -0.3), Color3.fromRGB(190, 30, 40) }, { Vector3.new(-0.3, -1, 0.2), Color3.fromRGB(190, 30, 40) },
		{ Vector3.new(0.3, -0.2, 1), Color3.fromRGB(30, 70, 160) }, { Vector3.new(-0.2, 0.3, -1), Color3.fromRGB(190, 30, 40) },
	}
	for i, pn in ipairs(panels) do
		local dir = pn[1].Unit
		local c = ballPos + dir * 0.6
		local p = rp("VolleyballPanel" .. i, Vector3.new(0.42, 0.06, 0.62), CFrame.lookAt(c, c + dir) * CFrame.Angles(math.rad(90), 0, 0), pn[2])
		local m = Instance.new("SpecialMesh")
		m.MeshType = Enum.MeshType.Sphere
		m.Parent = p
	end

	-- head
	local headC = Vector3.new(0, 6.45, 0)
	ball("Head", 1.45, headC, SKIN, Vector3.new(1, 1.12, 1))
	ball("Jaw", 1.05, headC + Vector3.new(0, -0.5, -0.18), SKIN, Vector3.new(1, 0.8, 1))
	-- ears (character's right ear = local -X)
	for _, sx in ipairs({ -1, 1 }) do
		local side = sx < 0 and "R" or "L"
		ball("Ear" .. side, 1.15, headC + Vector3.new(sx * 0.9, 0.72, 0.05), PINK, Vector3.new(1, 1, 0.32))
		ball("EarInner" .. side, 0.78, headC + Vector3.new(sx * 0.9, 0.72, -0.1), PINK_IN, Vector3.new(1, 1, 0.2))
	end
	-- curly hair: clumps of small spheres over the top and back, clear of the ears
	for i = 1, 46 do
		local a = rr:NextNumber(0, math.pi * 2)
		local e = rr:NextNumber(0.15, 1.35) -- polar angle from the top
		local rad = 0.78
		local p = headC + Vector3.new(math.sin(e) * math.cos(a) * rad, math.cos(e) * rad + 0.12, math.sin(e) * math.sin(a) * rad)
		if p.Z > -0.45 or p.Y > headC.Y + 0.45 then
			if math.abs(p.X) < 0.72 or p.Y < headC.Y + 0.55 then
				ball("Hair" .. i, rr:NextNumber(0.3, 0.46), p, (i % 3 == 0) and HAIR2 or HAIR)
			end
		end
	end
	-- eyes: pale blue-grey, flat and staring
	for _, sx in ipairs({ -1, 1 }) do
		local side = sx < 0 and "R" or "L"
		ball("EyeWhite" .. side, 0.34, headC + Vector3.new(sx * 0.3, 0.12, -0.66), Color3.fromRGB(225, 228, 226), Vector3.new(1, 0.9, 0.35))
		ball("Iris" .. side, 0.2, headC + Vector3.new(sx * 0.3, 0.12, -0.72), Color3.fromRGB(160, 180, 192), Vector3.new(1, 1, 0.3))
		ball("Pupil" .. side, 0.09, headC + Vector3.new(sx * 0.3, 0.12, -0.75), Color3.fromRGB(20, 22, 26), Vector3.new(1, 1, 0.3))
		rp("Brow" .. side, Vector3.new(0.42, 0.08, 0.08), at(sx * 0.31, headC.Y + 0.38, -0.66, CFrame.Angles(0, 0, math.rad(sx * -6))), Color3.fromRGB(170, 116, 62))
	end
	-- nose, muzzle, whiskers
	ball("Nose", 0.3, headC + Vector3.new(0, -0.12, -0.86), Color3.fromRGB(232, 140, 146), Vector3.new(1.1, 0.8, 0.9))
	ball("MuzzleL", 0.42, headC + Vector3.new(-0.2, -0.36, -0.68), SKIN_SHADE, Vector3.new(1, 0.8, 0.8))
	ball("MuzzleR", 0.42, headC + Vector3.new(0.2, -0.36, -0.68), SKIN_SHADE, Vector3.new(1, 0.8, 0.8))
	for _, sx in ipairs({ -1, 1 }) do
		for k = 1, 4 do
			local ang = math.rad(-28 + (k - 1) * 17)
			local len = 1.25
			local start = headC + Vector3.new(sx * 0.22, -0.32, -0.82)
			local dir = Vector3.new(sx * math.cos(ang), math.sin(ang), -0.12).Unit
			local mid = start + dir * (len / 2)
			rp(("Whisker%s%d"):format(sx < 0 and "R" or "L", k), Vector3.new(len, 0.025, 0.025), CFrame.lookAt(mid, mid + dir) * CFrame.Angles(0, math.rad(90), 0), Color3.fromRGB(46, 36, 30))
		end
	end
	-- small mustache + two buck teeth
	rp("MustacheL", Vector3.new(0.3, 0.07, 0.06), at(-0.15, headC.Y - 0.5, -0.84, CFrame.Angles(0, 0, math.rad(-12))), Color3.fromRGB(150, 100, 56))
	rp("MustacheR", Vector3.new(0.3, 0.07, 0.06), at(0.15, headC.Y - 0.5, -0.84, CFrame.Angles(0, 0, math.rad(12))), Color3.fromRGB(150, 100, 56))
	rp("BuckToothL", Vector3.new(0.15, 0.3, 0.08), at(-0.08, headC.Y - 0.72, -0.8), WHITE)
	rp("BuckToothR", Vector3.new(0.15, 0.3, 0.08), at(0.08, headC.Y - 0.72, -0.8), WHITE)

	-- tail: long pink segmented tail from the lower back, curling to one side
	local tp = Vector3.new(0, 3.0, 0.6)
	local heading = 0 -- starts straight back (+Z)
	for i = 1, 16 do
		local seg = 0.42
		heading += math.rad(14)
		local dir = Vector3.new(math.sin(heading), 0, math.cos(heading))
		local nxt = tp + dir * seg + Vector3.new(0, (i < 5) and -0.12 or 0.02, 0)
		local d = 0.34 - i * 0.016
		local mid = (tp + nxt) / 2
		rp("Tail" .. i, Vector3.new(seg + 0.08, d, d), CFrame.lookAt(mid, nxt) * CFrame.Angles(0, math.rad(90), 0), PINK, Enum.Material.SmoothPlastic)
		ball("TailJoint" .. i, d, tp, PINK)
		tp = nxt
	end
	ball("TailTip", 0.1, tp, PINK)

	-- rb3: Gabe "make the rat the same height as the player": scale so the ear tops are 5.2 above the feet (standard R15
	-- height; nothing in src scales the player). The floating volleyball may stay above his head. ScaleTo scales about the
	-- pivot (RatManRoot, 3.2 above the feet), so afterwards the model is moved straight down until the feet are back on Y -16.
	-- Same XZ and facing. Attributes / BoolValue below are unchanged and JumpscareReady is still set last.
	local function verticalExtent(pt)
		local cf, h = pt.CFrame, pt.Size / 2
		local mesh = pt:FindFirstChildOfClass("SpecialMesh")
		if pt.Shape == Enum.PartType.Ball or (mesh and mesh.MeshType == Enum.MeshType.Sphere) then
			local ms = (mesh and mesh.Scale) or Vector3.one
			local rx, ry, rz = h.X * ms.X, h.Y * ms.Y, h.Z * ms.Z
			return math.sqrt((cf.RightVector.Y * rx) ^ 2 + (cf.UpVector.Y * ry) ^ 2 + (cf.LookVector.Y * rz) ^ 2)
		end
		return math.abs(cf.RightVector.Y) * h.X + math.abs(cf.UpVector.Y) * h.Y + math.abs(cf.LookVector.Y) * h.Z
	end
	local function measure()
		local m = { feet = math.huge, earTop = -math.huge, allTop = -math.huge, ballTop = -math.huge, ballY = nil }
		for _, pt in ipairs(rm:GetDescendants()) do
			if pt:IsA("BasePart") and pt ~= rootPart then
				local e = verticalExtent(pt)
				local top, bot = pt.Position.Y + e, pt.Position.Y - e
				m.feet = math.min(m.feet, bot)
				m.allTop = math.max(m.allTop, top)
				if pt.Name == "EarL" or pt.Name == "EarR" then m.earTop = math.max(m.earTop, top) end
				if pt.Name == "Volleyball" then m.ballY = pt.Position.Y end
				if string.sub(pt.Name, 1, 10) == "Volleyball" then m.ballTop = math.max(m.ballTop, top) end
			end
		end
		return m
	end
	local before = measure()
	local TARGET_H = 5.2
	local factor = TARGET_H / (before.earTop - before.feet)
	rm:ScaleTo(rm:GetScale() * factor)
	local mid = measure()
	local dy = FLOOR - mid.feet
	rm:PivotTo(rm:GetPivot() + Vector3.new(0, dy, 0))
	local after = measure()
	local rp0 = rootPart.Position
	local head = rm:FindFirstChild("Head")
	local eyeSum, eyeN = 0, 0
	for _, nm in ipairs({ "EyeWhiteL", "EyeWhiteR" }) do
		local e = rm:FindFirstChild(nm)
		if e then eyeSum += e.Position.Y; eyeN += 1 end
	end
	local faceY = (eyeN > 0) and (eyeSum / eyeN) or (head and head.Position.Y) or rp0.Y
	log("RATMAN|rb3 scaled to player height|factor %.4f|ear tops %.2f -> %.2f above feet|feet Y %.2f|RatManRoot %.2f,%.2f,%.2f (%.2f above feet)|head center %.2f above root|face/eye center %.2f above root|volleyball center %.2f above feet, top %.2f|whole model top incl. ball %.2f|scale %.3f",
		factor, before.earTop - before.feet, after.earTop - after.feet, after.feet, rp0.X, rp0.Y, rp0.Z, rp0.Y - after.feet,
		(head and (head.Position.Y - rp0.Y) or -1), faceY - rp0.Y,
		(after.ballY and (after.ballY - after.feet) or -1), after.ballTop - after.feet, after.allTop - after.feet, rm:GetScale())

	rm:SetAttribute("Triggered", false)
	local trig = Instance.new("BoolValue")
	trig.Name = "Triggered"
	trig.Value = false
	trig.Parent = rm
	rm.Parent = root
	rm:SetAttribute("JumpscareReady", true)

	-- remove the old watcher mannequin (runtime-built by this script; never saved)
	local watcher = F.Props:FindFirstChild("Mannequin_Watcher")
	if watcher then
		watcher:Destroy()
		log("RATMAN|old Mannequin_Watcher removed")
	end
	local p = rootPart.Position
	log("RATMAN|built parts %d|pos %.2f,%.2f,%.2f (RatManRoot, feet at Y %.2f, faces -X)|JumpscareReady=true|Triggered=false", n, p.X, p.Y, p.Z, FLOOR)
end)
if not ok11 then failLine("ratman", err11) end

---------------------------------------------------------------- 12. rb3: MISSING flyer poster on the north wall at the foot of the basement stairs
-- Gabe: "Put this as a poster in the basement" (creepy MISSING flyer). No upload: the pixels live in the ModuleScript
-- MissingPosterPixels (sibling of this script) and every client draws them into an EditableImage (RacBasementClient),
-- because EditableImages made on the server do not show on clients.
-- FootOfStairs room: north wall centre Z 46.3, thickness 0.8 -> inner face Z 45.9; interior X -31.0..-27.4 (centre -29.2).
-- Paper 2.4 x 3.2 x 0.03, back face on the wall, front (SurfaceGui Face Front = local -Z) faces -Z into the room.
-- Centre 5.2 above the floor (Y -10.8), tilted 3 degrees in the wall plane. Anchored, no collide, no lights.
local ok12, err12 = pcall(function()
	local oldPoster = root:FindFirstChild("MissingPoster")
	if oldPoster then oldPoster:Destroy() end
	local pm = Instance.new("Model")
	pm.Name = "MissingPoster"
	local WALL_Z = 46.3 - HT -- 45.9
	local THICK = 0.03
	local TILT = 3
	local base = CFrame.new(-29.2, FLOOR + 5.2, WALL_Z - THICK / 2) * CFrame.Angles(0, 0, math.rad(TILT))
	local paper = mk(pm, "PosterPaper", Vector3.new(2.4, 3.2, THICK), base, Color3.fromRGB(196, 188, 166), M.SmoothPlastic, false,
		{ CastShadow = false })
	pm.PrimaryPart = paper
	local gui = Instance.new("SurfaceGui")
	gui.Name = "PosterGui"
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 80
	gui.LightInfluence = 1
	gui.Brightness = 1
	gui.Parent = paper
	local img = Instance.new("ImageLabel")
	img.Name = "PosterImage"
	img.BackgroundTransparency = 1
	img.BorderSizePixel = 0
	img.Size = UDim2.fromScale(1, 1)
	img.ScaleType = Enum.ScaleType.Stretch
	img.Parent = gui
	-- two dark tape strips across the top corners, on top of the paper
	local tapeColor = Color3.fromRGB(150, 140, 112)
	for _, t in ipairs({ { "PosterTapeL", -0.95, 1.5, 32 }, { "PosterTapeR", 0.95, 1.5, -32 } }) do
		mk(pm, t[1], Vector3.new(0.8, 0.24, 0.012), base * CFrame.new(t[2], t[3], -THICK / 2 - 0.006) * CFrame.Angles(0, 0, math.rad(t[4])),
			tapeColor, M.SmoothPlastic, false, { CastShadow = false, Transparency = 0.25 })
	end
	pm.Parent = root
	local c = paper.CFrame
	local lv = c.LookVector
	log("POSTER|MissingPoster|server built|paper CFrame pos %.2f,%.2f,%.2f look %.2f,%.2f,%.2f|size 2.40x3.20x0.03|north wall FootOfStairs inner face Z %.2f|centre %.2f above floor|tilt %d deg|method: client EditableImage from embedded pixels (MissingPosterPixels)|LightInfluence 1",
		c.Position.X, c.Position.Y, c.Position.Z, lv.X, lv.Y, lv.Z, WALL_Z, c.Position.Y - FLOOR, TILT)
end)
if not ok12 then failLine("poster", err12) end

---------------------------------------------------------------- parent, sounds check, done
---------------------------------------------------------------- zfight fix (Grok Bot, Dec 23 2026): basement wall corners
-- At wall corners the end face of one wall was coplanar with the outer side face of the wall it butts into.
-- Each listed wall end is pulled back 0.05 studs along the wall's length; the other end stays where it is, and the
-- corner stays overlapped (walls are 0.8 thick), so no gap opens. Only corners a player can see are listed.
-- Laundry stair shaft / entry tunnel ceilings (lines for TunnelCeiling, StairShaftCeiling) are left to worker.
do
	local SHORTEN = 0.05
	-- { path under Workspace.RacBasement, centre X, Y, Z, axis (1=X, 3=Z), end (-1 = low end, 1 = high end) }
	local OPS = {
	{ "BasementStairs.StairTunnelSouth", -33.198, -11.000, 42.200, 1, 1 }, -- pairs 15
	{ "Rooms.BoilerRoom.WallE", -15.000, -10.500, 33.350, 3, -1 }, -- pairs 175,178
	{ "Rooms.BoilerRoom.WallE", -15.000, -10.500, 33.350, 3, 1 }, -- pairs 186
	{ "Rooms.BoilerRoom.WallS", -21.000, -10.500, 26.600, 1, -1 }, -- pairs 16
	{ "Rooms.BoilerRoom.WallW", -27.000, -10.500, 33.350, 3, -1 }, -- pairs 177
	{ "Rooms.BoilerRoom.WallW", -27.000, -10.500, 33.350, 3, 1 }, -- pairs 183,184,185
	{ "Rooms.CorridorNorth.WallE", -2.000, -10.500, 42.500, 3, 1 }, -- pairs 194
	{ "Rooms.CorridorNorth.WallN", -14.500, -10.500, 44.900, 1, -1 }, -- pairs 17
	{ "Rooms.CorridorNorth.WallN", -14.500, -10.500, 44.900, 1, 1 }, -- pairs 37
	{ "Rooms.CorridorNorth.WallS", -4.800, -10.500, 40.100, 1, 1 }, -- pairs 34,35
	{ "Rooms.CorridorSouth.WallE", -2.600, -10.500, 18.100, 3, -1 }, -- pairs 168
	{ "Rooms.CorridorSouth.WallE", -2.600, -10.500, 18.100, 3, 1 }, -- pairs 180
	{ "Rooms.CorridorSouth.WallW", -7.400, -10.500, 12.600, 3, -1 }, -- pairs 169
	{ "Rooms.CorridorSouth.WallW", -7.400, -10.500, 23.000, 3, 1 }, -- pairs 179
	{ "Rooms.DeadEnd1.WallN", -26.400, -10.500, 6.400, 1, -1 }, -- pairs 9
	{ "Rooms.DeadEnd1.WallN", -26.400, -10.500, 6.400, 1, 1 }, -- pairs 22
	{ "Rooms.DeadEnd1.WallS", -26.400, -10.500, 1.600, 1, -1 }, -- pairs 10
	{ "Rooms.DeadEnd1.WallS", -26.400, -10.500, 1.600, 1, 1 }, -- pairs 21
	{ "Rooms.DeadEnd1.WallW", -32.400, -10.500, 1.950, 3, -1 }, -- pairs 156
	{ "Rooms.DeadEnd1.WallW", -32.400, -10.500, 1.950, 3, 1 }, -- pairs 160
	{ "Rooms.DeadEnd1.WallW", -32.400, -10.500, 6.050, 3, -1 }, -- pairs 163
	{ "Rooms.DeadEnd1.WallW", -32.400, -10.500, 6.050, 3, 1 }, -- pairs 167
	{ "Rooms.DeadEnd2.WallN", -36.400, -12.700, 5.700, 1, -1 }, -- pairs 4
	{ "Rooms.DeadEnd2.WallN", -36.400, -12.700, 5.700, 1, 1 }, -- pairs 12
	{ "Rooms.DeadEnd2.WallS", -36.400, -12.700, 2.300, 1, -1 }, -- pairs 5
	{ "Rooms.DeadEnd2.WallS", -36.400, -12.700, 2.300, 1, 1 }, -- pairs 11
	{ "Rooms.DeadEnd2.WallW", -40.400, -12.700, 2.400, 3, -1 }, -- pairs 157
	{ "Rooms.DeadEnd2.WallW", -40.400, -12.700, 2.400, 3, 1 }, -- pairs 161
	{ "Rooms.DeadEnd2.WallW", -40.400, -12.700, 5.600, 3, -1 }, -- pairs 162
	{ "Rooms.DeadEnd2.WallW", -40.400, -12.700, 5.600, 3, 1 }, -- pairs 166
	{ "Rooms.DeadEnd3.WallN", -43.400, -13.100, 5.500, 1, -1 }, -- pairs 3
	{ "Rooms.DeadEnd3.WallN", -43.400, -13.100, 5.500, 1, 1 }, -- pairs 7
	{ "Rooms.DeadEnd3.WallS", -43.400, -13.100, 2.500, 1, -1 }, -- pairs 2
	{ "Rooms.DeadEnd3.WallS", -43.400, -13.100, 2.500, 1, 1 }, -- pairs 6
	{ "Rooms.DeadEnd3.WallW", -46.400, -13.100, 4.000, 3, -1 }, -- pairs 159
	{ "Rooms.DeadEnd3.WallW", -46.400, -13.100, 4.000, 3, 1 }, -- pairs 164
	{ "Rooms.FootOfStairs.WallE", -27.000, -10.500, 45.600, 3, -1 }, -- pairs 193
	{ "Rooms.FootOfStairs.WallE", -27.000, -10.500, 45.600, 3, 1 }, -- pairs 203
	{ "Rooms.FootOfStairs.WallN", -29.200, -10.500, 46.300, 1, -1 }, -- pairs 13
	{ "Rooms.FootOfStairs.WallN", -29.200, -10.500, 46.300, 1, 1 }, -- pairs 18
	{ "Rooms.FootOfStairs.WallS", -29.200, -10.500, 40.100, 1, -1 }, -- pairs 14
	{ "Rooms.FootOfStairs.WallW", -31.400, -10.500, 41.150, 3, -1 }, -- pairs 182
	{ "Rooms.FootOfStairs.WallW", -31.400, -10.500, 41.150, 3, 1 }, -- pairs 192
	{ "Rooms.GymJunkRoom.WallE", -0.600, -10.500, 3.600, 3, -1 }, -- pairs 155
	{ "Rooms.GymJunkRoom.WallE", -0.600, -10.500, 3.600, 3, 1 }, -- pairs 171
	{ "Rooms.GymJunkRoom.WallN", -13.900, -10.500, 9.600, 1, -1 }, -- pairs 20
	{ "Rooms.GymJunkRoom.WallN", -13.900, -10.500, 9.600, 1, 1 }, -- pairs 27
	{ "Rooms.GymJunkRoom.WallN", -1.600, -10.500, 9.600, 1, -1 }, -- pairs 31
	{ "Rooms.GymJunkRoom.WallN", -1.600, -10.500, 9.600, 1, 1 }, -- pairs 38
	{ "Rooms.GymJunkRoom.WallS", -10.500, -10.500, -2.400, 1, -1 }, -- pairs 19
	{ "Rooms.GymJunkRoom.WallS", -10.500, -10.500, -2.400, 1, 1 }, -- pairs 39
	{ "Rooms.GymJunkRoom.WallW", -20.400, -10.500, -0.400, 3, -1 }, -- pairs 154
	{ "Rooms.GymJunkRoom.WallW", -20.400, -10.500, -0.400, 3, 1 }, -- pairs 158
	{ "Rooms.GymJunkRoom.WallW", -20.400, -10.500, 8.000, 3, -1 }, -- pairs 165
	{ "Rooms.GymJunkRoom.WallW", -20.400, -10.500, 8.000, 3, 1 }, -- pairs 170
	{ "Rooms.SleepingRoom.WallN", -11.400, -10.500, 22.000, 1, -1 }, -- pairs 24
	{ "Rooms.SleepingRoom.WallN", -11.400, -10.500, 22.000, 1, 1 }, -- pairs 29
	{ "Rooms.SleepingRoom.WallS", -11.400, -10.500, 13.600, 1, -1 }, -- pairs 23
	{ "Rooms.SleepingRoom.WallS", -11.400, -10.500, 13.600, 1, 1 }, -- pairs 28
	{ "Rooms.SleepingRoom.WallW", -15.400, -10.500, 17.800, 3, -1 }, -- pairs 172
	{ "Rooms.SleepingRoom.WallW", -15.400, -10.500, 17.800, 3, 1 }, -- pairs 173
	{ "Rooms.StorageCages.WallE", -2.000, -10.500, 33.350, 3, -1 }, -- pairs 174
	{ "Rooms.StorageCages.WallS", -11.200, -10.500, 26.600, 1, 1 }, -- pairs 26
	{ "Rooms.StorageCages.WallS", -2.300, -10.500, 26.600, 1, -1 }, -- pairs 32
	{ "Rooms.StorageCages.WallS", -2.300, -10.500, 26.600, 1, 1 }, -- pairs 33
	}
	local done, missed = 0, 0
	for _, op in ipairs(OPS) do
		local node: Instance? = root
		for seg in string.gmatch(op[1], "[^%.]+") do
			node = node and node:FindFirstChild(seg)
		end
		-- several walls share a name (gap segments), so match by the centre recorded before any shortening
		local target: BasePart? = nil
		if node then
			local parent: Instance = node:IsA("BasePart") and (node.Parent :: Instance) or node
			for _, ch in ipairs(parent:GetChildren()) do
				if ch:IsA("BasePart") and ch.Name == node.Name then
					local key = ch:GetAttribute("ZFightOrigCentre")
					local c: Vector3 = if typeof(key) == "Vector3" then key else ch.Position
					if (c - Vector3.new(op[2], op[3], op[4])).Magnitude < 0.03 then
						target = ch
						break
					end
				end
			end
		end
		if target and (target.Position - Vector3.new(op[2], op[3], op[4])).Magnitude < 0.05 then
			if target:GetAttribute("ZFightOrigCentre") == nil then
				target:SetAttribute("ZFightOrigCentre", target.Position)
			end
			local axis: Vector3 = if op[5] == 1 then Vector3.xAxis else Vector3.zAxis
			local shift = axis * (-op[6] * SHORTEN / 2) -- move centre toward the fixed end
			local sz = target.Size
			local shrink = axis * SHORTEN
			target.Size = sz - shrink
			target.CFrame = target.CFrame + shift
			done += 1
		else
			missed += 1
			warn("[RacBasement] zfight fix: wall not found at expected spot: " .. op[1])
		end
	end
	log("ZFIGHT|corner wall ends shortened %d|missed %d|by %.2f studs", done, missed, SHORTEN)

	-- Doorway headers (and the stair steps) met the jamb ends that were pulled back above; stretch each of those
	-- ends 0.05 toward the jamb so the 0.05 joint gap closes again. The doorway opening itself is unchanged.
	-- { path, centre X, Y, Z, axis (3=Z, 1=X), end to stretch (-1 low, 1 high) }
	local STRETCH = {
		{ "Rooms.DeadEnd2.WallW", -40.4, -9.0, 4.0, 3, -1 },
		{ "Rooms.DeadEnd2.WallW", -40.4, -9.0, 4.0, 3, 1 },
		{ "Rooms.DeadEnd1.WallW", -32.4, -6.4, 4.0, 3, -1 },
		{ "Rooms.DeadEnd1.WallW", -32.4, -6.4, 4.0, 3, 1 },
		{ "Rooms.GymJunkRoom.WallW", -20.4, -4.2, 4.0, 3, -1 },
		{ "Rooms.GymJunkRoom.WallW", -20.4, -4.2, 4.0, 3, 1 },
		{ "Rooms.GymJunkRoom.WallN", -5.0, -4.2, 9.6, 1, -1 },
		{ "Rooms.GymJunkRoom.WallN", -5.0, -4.2, 9.6, 1, 1 },
		{ "Rooms.StorageCages.WallS", -5.0, -4.2, 26.6, 1, -1 },
		{ "Rooms.StorageCages.WallS", -5.0, -4.2, 26.6, 1, 1 },
		{ "Rooms.FootOfStairs.WallW", -31.4, -4.2, 44.25, 3, -1 },
		{ "Rooms.FootOfStairs.WallE", -27.0, -4.2, 42.5, 3, -1 },
		{ "Rooms.FootOfStairs.WallE", -27.0, -4.2, 42.5, 3, 1 },
		{ "BasementStairs.StairFlightBStep24", -31.7951, -15.8519, 44.25, 3, -1 },
		{ "BasementStairs.StairFlightBStep25", -31.3012, -16.037, 44.25, 3, -1 },
		{ "BasementStairs.StairFlightBStep26", -30.8074, -16.2222, 44.25, 3, -1 },
	}
	local stretched, stretchMissed = 0, 0
	for _, op in ipairs(STRETCH) do
		local node: Instance? = root
		for seg in string.gmatch(op[1], "[^%.]+") do
			node = node and node:FindFirstChild(seg)
		end
		local target: BasePart? = nil
		if node then
			local parent: Instance = node:IsA("BasePart") and (node.Parent :: Instance) or node
			for _, ch in ipairs(parent:GetChildren()) do
				if ch:IsA("BasePart") and ch.Name == node.Name then
					local key = ch:GetAttribute("ZFightOrigCentre")
					local c: Vector3 = if typeof(key) == "Vector3" then key else ch.Position
					if (c - Vector3.new(op[2], op[3], op[4])).Magnitude < 0.03 then
						target = ch
						break
					end
				end
			end
		end
		if target then
			if target:GetAttribute("ZFightOrigCentre") == nil then
				target:SetAttribute("ZFightOrigCentre", target.Position)
			end
			local axis: Vector3 = if op[5] == 1 then Vector3.xAxis else Vector3.zAxis
			target.Size = target.Size + axis * SHORTEN
			target.CFrame = target.CFrame + axis * (op[6] * SHORTEN / 2)
			stretched += 1
		else
			stretchMissed += 1
			warn("[RacBasement] zfight fix: header/step not found at expected spot: " .. op[1])
		end
	end
	log("ZFIGHT|header and step ends stretched %d|missed %d", stretched, stretchMissed)
end

root.Parent = workspace

task.spawn(function()
	local seen = {}
	local t0 = os.clock()
	while os.clock() - t0 < 12 do
		local all = true
		for _, snd in ipairs(sounds) do
			if not snd.IsLoaded then all = false end
		end
		if all then break end
		task.wait(0.5)
	end
	for _, snd in ipairs(sounds) do
		local id = snd.SoundId
		if snd.IsLoaded then
			if snd.Looped then snd:Play() end
			if not seen[id] then log("SOUND|OK|%s|%s", snd.Name, id) end
		else
			log("SOUND|FAIL|%s|%s|did not load in 12 s, removed", snd.Name, id)
			snd:Destroy()
		end
		seen[id] = true
	end
end)

root:SetAttribute("Ready", true)
workspace:SetAttribute("RacBasementReady", true)
log("DONE|failures %d|parts %d (props %d)|entry %s|collision %s|hidden %d RacFloor1 part(s)|basement floor Y %.1f, ceiling top %.1f, footprint X -47.4..-0.6 Z -2.8..46.7|no lights, no Neon",
	failures, partCount, propCount, results.entry, results.collision, results.hidden, FLOOR, CEIL + 0.4)
