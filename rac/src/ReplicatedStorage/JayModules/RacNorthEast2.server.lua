-- Script (RunContext = Server): ReplicatedStorage/JayModules/RacNorthEast2  (added by Grok Bot, Dec 16 2026)
-- Why here and not ServerScriptService/JayServer: the running Rojo server only syncs JayModules as a folder
-- (see RacFloor1Runtime's header), and JayServer entries in default.project.json are listed one by one.
-- RacNorthEast2.meta.json sets RunContext = Server so it runs from ReplicatedStorage.
--
-- Builds "Room NorthEast 2" on RAC floor 1 as the athletics office, plus Jay's office in the unmarked
-- thick-walled room south of it (plan X 119.5..134.5, Z -122.5..-107). Everything goes under
-- Workspace.RAC_Tour.NorthEast2. Walls, floor and ceiling are measured with raycasts at runtime; plan numbers
-- are only the starting guess. One summary line starting with "NE2|" is printed.
--
-- Jay's office is locked by a keypad (code below). The server checks the code. Opening the door plays
-- the slam sound only: no jumpscare. NPCs walk through the closed slab: it sits in a
-- collision group that only collides with player characters, and it carries PathfindingModifier PassThrough.
--
-- Rules kept: no lights of any kind, no Neon, SurfaceGuis use LightInfluence = 1, no name contains "door",
-- no Humanoid in anything we build (so Dan/Jay AI and catch logic never see it).

---------------------------------------------------------------- settings
-- WOR-37 random code: server-side random 4-digit code & color order (never replicated except via in-world notes)
local CODE_COLORS = {
	{ name = "RED",    paper = Color3.fromRGB(236, 198, 196), bar = Color3.fromRGB(186, 32, 32),  ink = Color3.fromRGB(150, 20, 20),  barText = Color3.fromRGB(245, 240, 236) },
	{ name = "BLUE",   paper = Color3.fromRGB(198, 214, 236), bar = Color3.fromRGB(34, 86, 196),  ink = Color3.fromRGB(24, 62, 160),  barText = Color3.fromRGB(245, 240, 236) },
	{ name = "GREEN",  paper = Color3.fromRGB(200, 232, 206), bar = Color3.fromRGB(30, 142, 58),  ink = Color3.fromRGB(20, 108, 42),  barText = Color3.fromRGB(245, 240, 236) },
	{ name = "YELLOW", paper = Color3.fromRGB(242, 234, 184), bar = Color3.fromRGB(214, 168, 20), ink = Color3.fromRGB(142, 104, 8),  barText = Color3.fromRGB(28, 24, 16) },
}
local CODE_RNG = Random.new()
local JAY_DIGITS = {}
for i = 1, 4 do
	JAY_DIGITS[i] = tostring(CODE_RNG:NextInteger(0, 9))
end
local JAY_CODE = table.concat(JAY_DIGITS) -- 4-digit keypad code for Jay's office (randomized each server start)
local JAY_COLOR_SLOTS = { CODE_COLORS[1], CODE_COLORS[2], CODE_COLORS[3], CODE_COLORS[4] }
for i = #JAY_COLOR_SLOTS, 2, -1 do
	local j = CODE_RNG:NextInteger(1, i)
	JAY_COLOR_SLOTS[i], JAY_COLOR_SLOTS[j] = JAY_COLOR_SLOTS[j], JAY_COLOR_SLOTS[i]
end
local JAY_COLOR_ORDER = {}
for i = 1, 4 do JAY_COLOR_ORDER[i] = JAY_COLOR_SLOTS[i].name end
local CLUE_WALL_ORDER = { 1, 2, 3, 4 } -- shuffled left-to-right wall order so spatial order != code order
for i = #CLUE_WALL_ORDER, 2, -1 do
	local j = CODE_RNG:NextInteger(1, i)
	CLUE_WALL_ORDER[i], CLUE_WALL_ORDER[j] = CLUE_WALL_ORDER[j], CLUE_WALL_ORDER[i]
end
local recepSticky, recepCounterNote, clueTornSheet
local JUMPSCARE_SOUND_ID = 9126003568 -- "Steel Lockers Light Opens Closes Bigger Slam (SFX)", already used in AtmosphereConfig (LockerSlam)
local CLEAR_RACROOMS_TRAINING = true -- RacRooms also furnishes this room as "FunctionalTraining"; true = move its props
                                     -- (not its entrance or walls) to ServerStorage.RacNE2Displaced. Nothing is destroyed.
local PLAN_NE2 = { minX = 120.5, maxX = 155.5, minZ = -106, maxZ = -51 } -- floor plan, X = (932.5 - px) / 4.0925
local PLAN_JAY = { minX = 119.5, maxX = 134.5, minZ = -122.5, maxZ = -107 }
local ENTRY_GUESS_Z = -69 -- RacRoomsConfig: FunctionalTraining entry on the minX side near Z -69
local CLUE_SEEDS = { -- Lynn Gym, casting toward its south wall (-Z). Far from the locker rooms (X -36..24, Z -4..34).
	{ x = 62, z = -110 }, { x = 50, z = -110 }, { x = 74, z = -110 }, { x = 86, z = -110 },
}
local FLOOR_Y_GUESS = -0.11
local PROBE = 4
-- Gabe: "Create a gap and put a door there" -- a real doorway in the wall between the office and Jay's office
local JAY_DOOR_X_OLD = 123.0
local JAY_DOOR_X = 126.0 -- 7:01 PM: moved +3.0 (X 123.5..128.5) so the frame clears the grey corner block (building wall stub to x ~122.7) by >= 0.5. Was 123.0 => doorway centre: off the office's east aisle (office east wall X 120.3), as far as it can be from the thick bar at X ~124..134
local JAY_DOOR_W = 5.0 -- clear width (walkways stay >= 4); widened from 4.2
local JAY_DOOR_H = 7.5 -- clear height
local CUT_OTHER_SCRIPTS_WALLS = true -- another script's collidable wall Part in the doorway is split around the gap (original kept in ServerStorage.RacNE2Displaced); false = set CanCollide false and move it there
local TRY_BIG_MESH_CSG = true -- method b: SubtractAsync on a huge building MeshPart, used only as an invisible collision copy and only if the wall probes still match
local BIG_MESH_CSG_TIMEOUT = 6 -- seconds; slower than this counts as failed
local onOpened = {} -- functions run once the code opens Jay's slab

---------------------------------------------------------------- services
local CollectionService = game:GetService("CollectionService")
local PhysicsService = game:GetService("PhysicsService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local TweenService = game:GetService("TweenService")
-- static files (Dec 17 2026): Workspace.RacNE2 is parked in ServerStorage on require; every instance built on this
-- thread gets an NE2Key attribute, and Static.bind("M") (just before RacNE2Ready) copies Gabe's Studio edits onto them.
local Static = require(script.Parent:WaitForChild("RacNE2Static"))
local Instance = Static.keyed("M")

if workspace:GetAttribute("RacNE2Started") then return end
workspace:SetAttribute("RacNE2Started", true)

local function log(...) Static.dbg("[RacNE2]", ...) end

---------------------------------------------------------------- wait for the map and the other builders
local tour = workspace:WaitForChild("RAC_Tour", 180)
if not tour then warn("[RacNE2] Workspace.RAC_Tour never appeared; nothing built") return end
local function waitAttr(name, timeout)
	local t0 = os.clock()
	while workspace:GetAttribute(name) ~= true and os.clock() - t0 < timeout do task.wait(0.25) end
	return workspace:GetAttribute(name) == true
end
waitAttr("RacFloor1Ready", 60)
waitAttr("RacRoomsReady", 45)
task.wait(0.5)

local old = tour:FindFirstChild("NorthEast2")
if old then old:Destroy() end
local root = Instance.new("Folder")
root.Name = "NorthEast2"
root.Parent = tour
local office = Instance.new("Folder"); office.Name = "Office"; office.Parent = root
local jayRoom = Instance.new("Folder"); jayRoom.Name = "JayOffice"; jayRoom.Parent = root
local clueFolder = Instance.new("Folder"); clueFolder.Name = "Clue"; clueFolder.Parent = root

---------------------------------------------------------------- move RacRooms' training-studio props out (reversible)
local displaced = 0
if CLEAR_RACROOMS_TRAINING then
	local rr = workspace:FindFirstChild("RacRooms")
	if rr then
		local store = ServerStorage:FindFirstChild("RacNE2Displaced") or Instance.new("Folder")
		store.Name = "RacNE2Displaced"
		store.Parent = ServerStorage
		local keepPat = { "wall", "floor", "ceil", "header", "fill", "entry", "casing" }
		local function keep(inst)
			local n = string.lower(inst.Name)
			for _, k in ipairs(keepPat) do if string.find(n, k, 1, true) then return true end end
			return false
		end
		for _, f in ipairs(rr:GetDescendants()) do
			if f:IsA("Folder") and f.Name == "FunctionalTraining" then
				for _, c in ipairs(f:GetChildren()) do
					if not keep(c) and not c:IsA("Folder") then
						c.Parent = store
						displaced += 1
					end
				end
			end
		end
	end
end

---------------------------------------------------------------- raycasting
local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude
rayParams.RespectCanCollide = true
local function refreshFilter()
	local ex = { root }
	for _, m in ipairs(workspace:GetChildren()) do
		if m:IsA("Model") and m:FindFirstChildOfClass("Humanoid") then table.insert(ex, m) end
	end
	for _, pl in ipairs(Players:GetPlayers()) do if pl.Character then table.insert(ex, pl.Character) end end
	rayParams.FilterDescendantsInstances = ex
end
refreshFilter()
local function cast(o, d) return workspace:Raycast(o, d, rayParams) end
local function floorY(x, z)
	local hit = cast(Vector3.new(x, FLOOR_Y_GUESS + 4, z), Vector3.new(0, -10, 0))
	return hit and hit.Position.Y or FLOOR_Y_GUESS
end
local function ceilingAbove(x, z, y0)
	local hit = cast(Vector3.new(x, y0 + 3, z), Vector3.new(0, 30, 0))
	return hit and hit.Position.Y or nil
end

local OUT = { minX = Vector3.new(-1, 0, 0), maxX = Vector3.new(1, 0, 0), minZ = Vector3.new(0, 0, -1), maxZ = Vector3.new(0, 0, 1) }
local function isXSide(side) return side == "minX" or side == "maxX" end

-- measure a room from a seed: for each side, sample several rays and keep the second-most-inward hit
-- that lies within tol of the plan (conservative: everything we place stays inside the real walls).
local function measure(plan, tol)
	local sx, sz = (plan.minX + plan.maxX) / 2, (plan.minZ + plan.maxZ) / 2
	local y0 = floorY(sx, sz)
	local b, found = {}, {}
	for side, dir in pairs(OUT) do
		local vals = {}
		local lo = isXSide(side) and plan.minZ or plan.minX
		local hi = isXSide(side) and plan.maxZ or plan.maxX
		for i = 1, 9 do
			local t = lo + (hi - lo) * i / 10
			local o = isXSide(side) and Vector3.new(sx, y0 + PROBE, t) or Vector3.new(t, y0 + PROBE, sz)
			local dist = math.abs(isXSide(side) and (plan[side] - sx) or (plan[side] - sz)) + tol
			local hit = cast(o, dir * dist)
			if hit then
				local v = isXSide(side) and hit.Position.X or hit.Position.Z
				if math.abs(v - plan[side]) <= tol then table.insert(vals, v) end
			end
		end
		local inwardFirst = (side == "minX" or side == "minZ") and function(a, c) return a > c end or function(a, c) return a < c end
		table.sort(vals, inwardFirst)
		if #vals >= 3 then
			b[side] = vals[2]; found[side] = #vals
		else
			b[side] = plan[side]; found[side] = 0
		end
	end
	b.y0 = y0
	return b, found
end

-- solid/gap runs along one wall of a measured room (sampled every 0.5 studs at probe height)
local function wallRuns(b, side, y)
	local lo = isXSide(side) and b.minZ or b.minX
	local hi = isXSide(side) and b.maxZ or b.maxX
	local out = OUT[side]
	local solids, gaps = {}, {}
	local cur, curSolid = nil, nil
	for t = lo + 0.25, hi - 0.25, 0.5 do
		local o = isXSide(side) and Vector3.new(b[side] - out.X * 1.5, y, t) or Vector3.new(t, y, b[side] - out.Z * 1.5)
		local solid = cast(o, out * 2.4) ~= nil
		if cur and solid == curSolid then
			cur[2] = t
		else
			cur = { t, t }
			curSolid = solid
			table.insert(solid and solids or gaps, cur)
		end
	end
	return solids, gaps
end
local function solidAt(runs, a0, a1)
	for _, r in ipairs(runs) do
		if r[1] - 0.3 <= a0 and r[2] + 0.3 >= a1 then return true end
	end
	return false
end

---------------------------------------------------------------- part helpers
local partCount = { office = 0, jay = 0, clue = 0 }
local counterKey = "office"
local M = Enum.Material
local function safeName(n)
	return (string.gsub(n, "[Dd][Oo][Oo][Rr]", "Leaf"))
end
local function P(parent, name, size, cf, color, mat, collide)
	local p = Instance.new("Part")
	p.Name = safeName(name)
	p.Anchored = true
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = mat or M.SmoothPlastic
	p.CanCollide = collide == true
	p.CanTouch = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.CastShadow = size.X * size.Y * size.Z > 0.3
	p.Parent = parent
	partCount[counterKey] += 1
	return p
end
local function Ball(parent, name, d, cf, color, mat)
	local p = P(parent, name, Vector3.new(d, d, d), cf, color, mat, false)
	p.Shape = Enum.PartType.Ball
	return p
end
local function Cyl(parent, name, len, d, cf, color, mat, collide)
	-- cylinder axis = local X
	local p = P(parent, name, Vector3.new(len, d, d), cf, color, mat, collide)
	p.Shape = Enum.PartType.Cylinder
	return p
end
local function Model(parent, name)
	local m = Instance.new("Model")
	m.Name = safeName(name)
	m.Parent = parent
	return m
end
-- text on a part face; never glows (LightInfluence = 1)
local function gui(part, face, ppStud)
	local g = Instance.new("SurfaceGui")
	g.Face = face or Enum.NormalId.Front
	g.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	g.PixelsPerStud = ppStud or 60
	g.LightInfluence = 1
	g.Brightness = 1
	g.AlwaysOnTop = false
	g.Parent = part
	return g
end
local function text(parent, str, color, font, opts)
	opts = opts or {}
	local t = Instance.new("TextLabel")
	t.BackgroundTransparency = 1
	t.Size = opts.size or UDim2.fromScale(1, 1)
	t.Position = opts.pos or UDim2.fromScale(0, 0)
	t.Rotation = opts.rot or 0
	t.Text = str
	t.TextColor3 = color
	t.Font = font or Enum.Font.GothamBold
	t.TextScaled = true
	t.TextWrapped = true
	t.TextTransparency = opts.transp or 0
	t.Parent = parent
	return t
end
local function frame(parent, color, pos, size, rot)
	local f = Instance.new("Frame")
	f.BorderSizePixel = 0
	f.BackgroundColor3 = color
	f.Position = pos
	f.Size = size
	f.Rotation = rot or 0
	f.Parent = parent
	return f
end
local function passThrough(part, label)
	local mod = Instance.new("PathfindingModifier")
	mod.Label = label or "RacNE2Pass"
	mod.PassThrough = true
	mod.Parent = part
end

-- CFrame on a wall face of measured room b: t = position along the wall, y = height, off = distance into the room.
-- The part's Front face (-Z) looks into the room.
local function wallCF(b, side, t, y, off)
	local inward = -OUT[side]
	local p = isXSide(side) and Vector3.new(b[side], y, t) or Vector3.new(t, y, b[side])
	p += inward * off
	return CFrame.lookAt(p, p + inward)
end

---------------------------------------------------------------- colours
local C = {
	Carpet = Color3.fromRGB(74, 82, 94), CarpetDark = Color3.fromRGB(58, 64, 74), Cream = Color3.fromRGB(228, 220, 198),
	Base = Color3.fromRGB(38, 36, 34), Wood = Color3.fromRGB(196, 150, 98), Beige = Color3.fromRGB(205, 190, 160),
	CounterTop = Color3.fromRGB(240, 240, 236), CounterWood = Color3.fromRGB(205, 170, 120), Black = Color3.fromRGB(24, 24, 26),
	White = Color3.fromRGB(236, 236, 232), Grey = Color3.fromRGB(165, 168, 170), Fabric = Color3.fromRGB(196, 186, 168),
	Trim = Color3.fromRGB(30, 30, 32), Ceiling = Color3.fromRGB(226, 226, 220), Tbar = Color3.fromRGB(240, 240, 238),
	Green = Color3.fromRGB(0, 82, 57), Gold = Color3.fromRGB(255, 199, 51), Paper = Color3.fromRGB(240, 238, 228),
	Manila = Color3.fromRGB(222, 196, 140), Stain = Color3.fromRGB(42, 22, 16), Scrawl = Color3.fromRGB(96, 18, 14),
	Steel = Color3.fromRGB(150, 154, 158), Red = Color3.fromRGB(190, 22, 30), Skin = Color3.fromRGB(156, 106, 72),
	Denim = Color3.fromRGB(44, 54, 78), Cork = Color3.fromRGB(176, 136, 90), Yellow = Color3.fromRGB(246, 226, 110),
}

---------------------------------------------------------------- measure both rooms
local nb, nFound = measure(PLAN_NE2, 4)
local jb, jFound = measure(PLAN_JAY, 3)
local y0 = nb.y0
local jy0 = jb.y0
local ceilHit = ceilingAbove((nb.minX + nb.maxX) / 2, (nb.minZ + nb.maxZ) / 2, y0)
local ceilY = math.clamp((ceilHit or (y0 + 11)) - 0.25, y0 + 8.5, y0 + 10.5)
local jCeilHit = ceilingAbove((jb.minX + jb.maxX) / 2, (jb.minZ + jb.maxZ) / 2, jy0)
local jCeilY = math.clamp((jCeilHit or (jy0 + 11)) - 0.25, jy0 + 8.5, jy0 + 10.5)

local runs = {}
for side in pairs(OUT) do
	local s, g = wallRuns(nb, side, y0 + PROBE)
	runs[side] = { solid = s, gaps = g }
end
local jruns = {}
for side in pairs(OUT) do
	local s, g = wallRuns(jb, side, jy0 + PROBE)
	jruns[side] = { solid = s, gaps = g }
end

-- main entrance: gap on the minX side nearest the RacRooms guess
local entryZ, entryW, entryFound = ENTRY_GUESS_Z, 7, false
do
	local best = math.huge
	for _, g in ipairs(runs.minX.gaps) do
		local w = g[2] - g[1] + 0.5
		local mid = (g[1] + g[2]) / 2
		if w >= 3 and math.abs(mid - ENTRY_GUESS_Z) < best then
			best, entryZ, entryW, entryFound = math.abs(mid - ENTRY_GUESS_Z), mid, w, true
			if w > 10 then -- a long gap (the wall steps back here): keep the guess inside it
				entryZ = math.clamp(ENTRY_GUESS_Z, g[1] + 3.5, g[2] - 3.5)
				entryW = 7
			end
		end
	end
end

-- Jay's opening: a gap in his north wall, probed from INSIDE his room (jb maxZ side), so the thick bar the plan
-- shows on the office side at Z ~-104.6 can't hide it
local jDoorX, jDoorW, jDoorFound = JAY_DOOR_X, JAY_DOOR_W, false
do -- an existing opening wins if it's wide enough, inside the office's east aisle and clear of the bar
	local best = 0
	for _, g in ipairs(jruns.maxZ.gaps) do
		local a0, a1 = math.max(g[1] - 0.25, jb.minX + 0.3, nb.minX + 0.1), math.min(g[2] + 0.25, jb.maxX - 0.3, 125)
		if a1 - a0 >= 4 and a1 - a0 > best then
			best = a1 - a0
			jDoorX, jDoorW, jDoorFound = (a0 + a1) / 2, math.min(JAY_DOOR_W, a1 - a0), true
		end
	end
end
-- 7:01 PM: Gabe asked for the doorway to move right; a gap found by the probe no longer overrides the chosen spot
do
	local fx, fw = jDoorX, jDoorW
	jDoorX, jDoorW = JAY_DOOR_X, JAY_DOOR_W
	Static.dbg(("NE2|JAYMOVE using x %.2f..%.2f (probe found %s x %.2f w %.2f; old spot x %.2f..%.2f)"):format(jDoorX - jDoorW / 2, jDoorX + jDoorW / 2,
		jDoorFound and "a gap at" or "no gap, default", fx, fw, JAY_DOOR_X_OLD - JAY_DOOR_W / 2, JAY_DOOR_X_OLD + JAY_DOOR_W / 2))
end
local wallSouthZ = jb.maxZ -- Jay-side face of the shared wall
local wallNorthZ = wallSouthZ + 1 -- office-side face: measured beside the opening, from just outside the wall
do
	local zs = {}
	for _, dx in ipairs({ -jDoorW / 2 - 1, jDoorW / 2 + 1 }) do
		local hit = cast(Vector3.new(jDoorX + dx, jy0 + PROBE, wallSouthZ + 1.9), Vector3.new(0, 0, -2.2))
		if hit then table.insert(zs, hit.Position.Z) end
	end
	if #zs > 0 then
		local m = -math.huge
		for _, z in ipairs(zs) do m = math.max(m, z) end
		wallNorthZ = math.clamp(m, wallSouthZ + 0.3, wallSouthZ + 1.8)
	end
end
local wallMidZ = (wallNorthZ + wallSouthZ) / 2
local function minusDoorway(a0, a1) -- wall-finish runs on the shared wall skip the doorway
	local c0, c1 = jDoorX - jDoorW / 2 - 0.35, jDoorX + jDoorW / 2 + 0.35
	if a1 <= c0 or a0 >= c1 then return { { a0, a1 } } end
	local out = {}
	if c0 - a0 >= 0.5 then table.insert(out, { a0, c0 }) end
	if a1 - c1 >= 0.5 then table.insert(out, { c1, a1 }) end
	return out
end
local wallThick = wallNorthZ - wallSouthZ

---------------------------------------------------------------- collision groups: closed slab blocks players only
local SLAB_GROUP, PLAYER_GROUP = "RacNE2Slab", "RacNE2Player"
pcall(function()
	if not PhysicsService:IsCollisionGroupRegistered(SLAB_GROUP) then PhysicsService:RegisterCollisionGroup(SLAB_GROUP) end
	if not PhysicsService:IsCollisionGroupRegistered(PLAYER_GROUP) then PhysicsService:RegisterCollisionGroup(PLAYER_GROUP) end
	for _, g in ipairs(PhysicsService:GetRegisteredCollisionGroups()) do
		if g.name ~= PLAYER_GROUP then PhysicsService:CollisionGroupSetCollidable(SLAB_GROUP, g.name, false) end
	end
	PhysicsService:CollisionGroupSetCollidable(SLAB_GROUP, PLAYER_GROUP, true)
end)
local function tagCharacter(char)
	local function apply(d)
		if d:IsA("BasePart") and d.CollisionGroup == "Default" then d.CollisionGroup = PLAYER_GROUP end
	end
	for _, d in ipairs(char:GetDescendants()) do apply(d) end
	char.DescendantAdded:Connect(apply)
end
local function hookPlayer(pl)
	if pl.Character then tagCharacter(pl.Character) end
	pl.CharacterAdded:Connect(tagCharacter)
end
for _, pl in ipairs(Players:GetPlayers()) do hookPlayer(pl) end
Players.PlayerAdded:Connect(hookPlayer)

---------------------------------------------------------------- shared builders
local function wallClock(parent, cf, stoppedAt)
	local m = Model(parent, "WallClock")
	Cyl(m, "Rim", 0.18, 1.9, cf * CFrame.Angles(0, math.rad(90), 0), C.Black, M.SmoothPlastic)
	local face = Cyl(m, "Face", 0.2, 1.7, cf * CFrame.new(0, 0, -0.02) * CFrame.Angles(0, math.rad(90), 0), C.White, M.SmoothPlastic)
	local h, mi = stoppedAt[1], stoppedAt[2]
	local hourA, minA = math.rad((h % 12 + mi / 60) * 30), math.rad(mi * 6)
	P(m, "HourHand", Vector3.new(0.07, 0.45, 0.03), cf * CFrame.new(0, 0, -0.13) * CFrame.Angles(0, 0, -hourA) * CFrame.new(0, 0.2, 0), C.Black)
	P(m, "MinuteHand", Vector3.new(0.05, 0.7, 0.03), cf * CFrame.new(0, 0, -0.15) * CFrame.Angles(0, 0, -minA) * CFrame.new(0, 0.32, 0), C.Black)
	local g = gui(face, Enum.NormalId.Right, 80)
	text(g, "12", C.Black, Enum.Font.Gotham, { size = UDim2.fromScale(0.2, 0.14), pos = UDim2.fromScale(0.4, 0.06) })
	text(g, "6", C.Black, Enum.Font.Gotham, { size = UDim2.fromScale(0.2, 0.14), pos = UDim2.fromScale(0.4, 0.8) })
	return m
end
local function roomSign(parent, cf, title, number)
	local p = P(parent, "RoomSign", Vector3.new(1.1, 1.2, 0.08), cf, C.White)
	local g = gui(p, Enum.NormalId.Front, 120)
	frame(g, C.Green, UDim2.fromScale(0, 0.68), UDim2.fromScale(1, 0.32))
	text(g, title, C.Black, Enum.Font.Gotham, { size = UDim2.fromScale(0.86, 0.34), pos = UDim2.fromScale(0.07, 0.14) })
	text(g, number, C.White, Enum.Font.GothamBold, { size = UDim2.fromScale(0.6, 0.24), pos = UDim2.fromScale(0.2, 0.72) })
	return p
end
-- decorative light-wood leaf flush on a solid wall (it does not open)
local function woodLeaf(parent, b, side, t, title, number, wallRunsSolid, baseY)
	if not solidAt(wallRunsSolid, t - 2.2, t + 2.2) then return nil end
	local m = Model(parent, "WoodLeaf_" .. title:gsub("%s", ""))
	local w, h = 3.4, 7
	local slab = P(m, "Slab", Vector3.new(w, h, 0.12), wallCF(b, side, t, baseY + h / 2, 0.08), C.Wood, M.Wood)
	passThrough(slab)
	P(m, "JambL", Vector3.new(0.3, h + 0.2, 0.18), wallCF(b, side, t - w / 2 - 0.15, baseY + h / 2 + 0.1, 0.09), C.Beige)
	P(m, "JambR", Vector3.new(0.3, h + 0.2, 0.18), wallCF(b, side, t + w / 2 + 0.15, baseY + h / 2 + 0.1, 0.09), C.Beige)
	P(m, "Head", Vector3.new(w + 0.6, 0.3, 0.18), wallCF(b, side, t, baseY + h + 0.15, 0.09), C.Beige)
	P(m, "Lever", Vector3.new(0.5, 0.1, 0.1), wallCF(b, side, t + w / 2 - 0.4, baseY + 3.4, 0.2), C.Steel, M.Metal)
	roomSign(m, wallCF(b, side, t + w / 2 + 1.2, baseY + 4.6, 0.06), title, number)
	return m
end
local function photoFrame(parent, cf, w, h, caption, sub, tilt)
	cf = cf * CFrame.Angles(0, 0, math.rad(tilt or 0))
	P(parent, "PhotoFrame", Vector3.new(w, h, 0.08), cf, C.Black)
	local pic = P(parent, "Photo", Vector3.new(w - 0.25, h - 0.25, 0.04), cf * CFrame.new(0, 0, -0.04), C.Green)
	local g = gui(pic, Enum.NormalId.Front, 50)
	g.ClipsDescendants = true
	frame(g, Color3.fromRGB(30, 96, 70), UDim2.fromScale(0, 0.55), UDim2.fromScale(1, 0.45))
	for i = 0, 4 do -- simple team silhouettes
		local f = frame(g, Color3.fromRGB(22, 40, 34), UDim2.fromScale(0.06 + i * 0.18, 0.32), UDim2.fromScale(0.12, 0.42))
		local c = Instance.new("UICorner"); c.CornerRadius = UDim.new(0.5, 0); c.Parent = f
	end
	text(g, caption, C.Gold, Enum.Font.GothamBold, { size = UDim2.fromScale(0.9, 0.2), pos = UDim2.fromScale(0.05, 0.04) })
	if sub then text(g, sub, C.White, Enum.Font.Gotham, { size = UDim2.fromScale(0.9, 0.14), pos = UDim2.fromScale(0.05, 0.82) }) end
	return pic
end
local function monitor(parent, cf, broken)
	local m = Model(parent, "Monitor")
	local screen = P(m, "Screen", Vector3.new(1.8, 1.1, 0.12), cf * CFrame.new(0, 1.05, 0), C.Black)
	P(m, "Neck", Vector3.new(0.15, 0.45, 0.1), cf * CFrame.new(0, 0.3, 0.05), C.Black)
	P(m, "Foot", Vector3.new(0.7, 0.06, 0.5), cf * CFrame.new(0, 0.03, 0.05), C.Black)
	if broken then
		local g = gui(screen, Enum.NormalId.Front, 80)
		for i = 1, 7 do
			frame(g, Color3.fromRGB(120, 124, 128), UDim2.fromScale(0.45, 0.45), UDim2.fromScale(0.55, 0.015), i * 51 + 13)
		end
		frame(g, Color3.fromRGB(80, 84, 88), UDim2.fromScale(0.2, 0.62), UDim2.fromScale(0.7, 0.012), -18)
	end
	return m, screen
end
local function officeChair(parent, cf)
	local m = Model(parent, "MeshChair")
	P(m, "Seat", Vector3.new(1.6, 0.25, 1.6), cf * CFrame.new(0, 1.6, 0), C.Black, M.Fabric)
	P(m, "Back", Vector3.new(1.5, 1.6, 0.2), cf * CFrame.new(0, 2.5, 0.75), C.Black, M.Fabric)
	P(m, "Post", Vector3.new(0.2, 1.3, 0.2), cf * CFrame.new(0, 0.85, 0), C.Grey, M.Metal)
	P(m, "BaseX", Vector3.new(1.8, 0.15, 0.25), cf * CFrame.new(0, 0.15, 0), C.Black)
	P(m, "BaseZ", Vector3.new(0.25, 0.15, 1.8), cf * CFrame.new(0, 0.15, 0), C.Black)
	return m
end

---------------------------------------------------------------- MAIN OFFICE
Instance.section("office") -- static-file key block (RacNE2Static)
counterKey = "office"
local W = nb.maxX - nb.minX
local D = nb.maxZ - nb.minZ
local cx, cz = (nb.minX + nb.maxX) / 2, (nb.minZ + nb.maxZ) / 2

-- carpet (one part) and wall finish (cream liner + dark base, only where a real wall is)
P(office, "Carpet", Vector3.new(W - 0.2, 0.06, D - 0.2), CFrame.new(cx, y0 + 0.03, cz), C.Carpet, M.Fabric, false)
for side, r in pairs(runs) do
	for _, s in ipairs(r.solid) do
		for _, seg in ipairs(side == "minZ" and minusDoorway(s[1] - 0.25, s[2] + 0.25) or { { s[1] - 0.25, s[2] + 0.25 } }) do
			local a0, a1 = seg[1], seg[2]
			local len = a1 - a0
			if len >= 1.5 then
				local mid = (a0 + a1) / 2
				local liner = P(office, "WallFinish", Vector3.new(len, ceilY - y0 - 0.1, 0.06), wallCF(nb, side, mid, (y0 + ceilY) / 2, 0.04), C.Cream, M.SmoothPlastic, false)
				liner.CastShadow = false
				P(office, "WallBase", Vector3.new(len, 0.45, 0.1), wallCF(nb, side, mid, y0 + 0.225, 0.1), C.Base, M.Rubber, false)
			end
		end
	end
end

-- candle-1 (Dec 23 2026): CeilingTiles thickened downward 0.06 (bottom 8.50 -> 8.44) so the tile underside is >= 0.05 below the
-- floor-2 slab underside (~8.508) and stops z-fighting; Tbars lowered 0.06 to stay just under the tiles. Static files RacNE2/*.rbxmx match.
-- drop ceiling: one tile plane, a 2x4 T-bar grid and unlit troffers (white plastic only)
do
	local tile = P(office, "CeilingTiles", Vector3.new(W, 0.18, D), CFrame.new(cx, ceilY + 0.03, cz), C.Ceiling, M.SmoothPlastic, false)
	tile.CastShadow = false
	for x = nb.minX + 2, nb.maxX - 0.5, 2 do
		P(office, "Tbar", Vector3.new(0.08, 0.06, D), CFrame.new(x, ceilY - 0.09, cz), C.Tbar, M.SmoothPlastic, false).CastShadow = false
	end
	for z = nb.minZ + 4, nb.maxZ - 0.5, 4 do
		P(office, "Tbar", Vector3.new(W, 0.06, 0.08), CFrame.new(cx, ceilY - 0.09, z), C.Tbar, M.SmoothPlastic, false).CastShadow = false
	end
	for ix = 1, 3 do
		for iz = 1, 5 do
			local x = nb.minX + math.floor(W * ix / 4 / 2) * 2 + 1
			local z = nb.minZ + math.floor(D * iz / 6 / 4) * 4 + 2
			P(office, "Troffer", Vector3.new(1.9, 0.1, 3.9), CFrame.new(x, ceilY - 0.02, z), C.White, M.SmoothPlastic, false).CastShadow = false
			P(office, "TrofferLens", Vector3.new(1.3, 0.05, 3.5), CFrame.new(x, ceilY - 0.08, z), Color3.fromRGB(214, 216, 216), M.SmoothPlastic, false).CastShadow = false
		end
	end
end

-- reception: counter north of the entrance, desk behind it against the east (minX) wall
local recep = Model(office, "Reception")
local rz1 = nb.maxZ - 1
local rz0 = math.max(entryZ + entryW / 2 + 3, nb.maxZ - 13)
if rz1 - rz0 < 7 then rz0 = rz1 - 7 end
local counterX = nb.minX + 7.5
do
	local len = rz1 - rz0 - 2
	local zc = rz0 + len / 2
	P(recep, "CounterFront", Vector3.new(0.6, 3.6, len), CFrame.new(counterX, y0 + 1.8, zc), C.CounterWood, M.Wood, true)
	P(recep, "CounterTop", Vector3.new(1.4, 0.15, len + 0.2), CFrame.new(counterX, y0 + 3.68, zc), C.CounterTop, M.Marble, true)
	P(recep, "CounterEdge", Vector3.new(0.12, 0.2, len + 0.2), CFrame.new(counterX + 0.72, y0 + 3.6, zc), C.Black, M.SmoothPlastic, false)
	P(recep, "CounterKick", Vector3.new(0.62, 0.35, len), CFrame.new(counterX + 0.01, y0 + 0.175, zc), C.Black, M.Rubber, false)
	-- return leg toward the wall at the south end, leaving a 3.5-stud gap at the wall for staff
	local retLen = counterX - (nb.minX + 4)
	P(recep, "CounterReturn", Vector3.new(retLen, 3.6, 0.6), CFrame.new(nb.minX + 4 + retLen / 2, y0 + 1.8, rz0), C.CounterWood, M.Wood, true)
	P(recep, "CounterReturnTop", Vector3.new(retLen, 0.15, 1.2), CFrame.new(nb.minX + 4 + retLen / 2, y0 + 3.68, rz0), C.CounterTop, M.Marble, true)
	-- desk behind the counter
	local dz = zc + 1
	local deskTop = P(recep, "Desk", Vector3.new(2.6, 0.15, 6), CFrame.new(nb.minX + 1.5, y0 + 2.55, dz), C.White, M.SmoothPlastic, true)
	P(recep, "DeskPanel", Vector3.new(2.4, 2.4, 0.12), CFrame.new(nb.minX + 1.5, y0 + 1.25, dz - 2.9), C.White, M.SmoothPlastic, true)
	P(recep, "DeskPanel", Vector3.new(2.4, 2.4, 0.12), CFrame.new(nb.minX + 1.5, y0 + 1.25, dz + 2.9), C.White, M.SmoothPlastic, true)
	-- mail sorter cubby unit (grey) with slots drawn as a SurfaceGui
	local sorter = P(recep, "MailSorter", Vector3.new(1.4, 2.6, 2.8), CFrame.new(nb.minX + 1.0, y0 + 3.95, dz + 1.4), C.Grey, M.SmoothPlastic, false)
	local sg = gui(sorter, Enum.NormalId.Left, 40)
	for r = 0, 7 do
		for c = 0, 2 do
			frame(sg, Color3.fromRGB(70, 72, 74), UDim2.fromScale(0.05 + c * 0.31, 0.04 + r * 0.12), UDim2.fromScale(0.27, 0.09))
		end
	end
	local _, scr = monitor(recep, CFrame.new(nb.minX + 1.7, y0 + 2.63, dz - 1.2) * CFrame.Angles(0, math.rad(-90), 0), false)
	-- clutter: pen cup, tissue box, tumbler, binder
	Cyl(recep, "PenCup", 0.45, 0.3, CFrame.new(nb.minX + 2.2, y0 + 2.85, dz + 0.1) * CFrame.Angles(0, 0, math.rad(90)), Color3.fromRGB(190, 120, 90), M.Metal)
	P(recep, "TissueBox", Vector3.new(0.5, 0.45, 0.5), CFrame.new(nb.minX + 2.3, y0 + 2.85, dz - 2.3), Color3.fromRGB(214, 180, 130), M.Fabric)
	Cyl(recep, "Tumbler", 0.7, 0.3, CFrame.new(nb.minX + 2.4, y0 + 2.98, dz - 0.4) * CFrame.Angles(0, 0, math.rad(90)), Color3.fromRGB(40, 110, 80), M.Plastic)
	P(recep, "Binders", Vector3.new(0.9, 1, 0.5), CFrame.new(nb.minX + 0.9, y0 + 3.13, dz - 1.9), Color3.fromRGB(200, 90, 130), M.Plastic)
	officeChair(recep, CFrame.new(nb.minX + 3.4, y0, dz - 1) * CFrame.Angles(0, math.rad(90), 0))
	officeChair(recep, CFrame.new(nb.minX + 3.6, y0, dz + 2) * CFrame.Angles(0, math.rad(70), 0))
	-- the HINT: sticky note on the monitor + a note on the counter top
	local sticky = P(recep, "StickyNote", Vector3.new(0.45, 0.45, 0.02), scr.CFrame * CFrame.new(0.55, 0.2, -0.08), C.Yellow, M.SmoothPlastic)
	recepSticky = sticky
	text(gui(sticky, Enum.NormalId.Front, 200), "J's code?\nin the MEN'S\nVOLLEYBALL\nlocker room", Color3.fromRGB(40, 40, 120), Enum.Font.PermanentMarker) -- WOR-42 hints
	local note = P(recep, "CounterNote", Vector3.new(1.1, 0.02, 1.5), CFrame.new(counterX, y0 + 3.77, zc - 1) * CFrame.Angles(0, math.rad(12), 0), C.Paper)
	recepCounterNote = note
	text(gui(note, Enum.NormalId.Top, 160), "Jay changed his keypad code AGAIN.\nHe wrote the whole code on a note in the men's volleyball locker room.\n-M", Color3.fromRGB(30, 30, 60), Enum.Font.IndieFlower) -- WOR-42 hints
	-- clock and Work Room sign on the north wall above the desk
	if solidAt(runs.maxZ.solid, nb.minX + 2.5, nb.minX + 5.5) then
		wallClock(recep, wallCF(nb, "maxZ", nb.minX + 4, y0 + 7.2, 0.12), { 4, 47 })
	end
	woodLeaf(recep, nb, "maxZ", nb.minX + 9.5, "Work Room", "1120", runs.maxZ.solid, y0)
end

-- side rooms along the west (maxX) wall
woodLeaf(office, nb, "maxX", nb.maxZ - 10, "Break Room", "1122", runs.maxX.solid, y0)
woodLeaf(office, nb, "maxX", nb.maxZ - 22, "Office", "1126", runs.maxX.solid, y0)
woodLeaf(office, nb, "maxX", nb.minZ + 12, "Storage", "1128", runs.maxX.solid, y0)

-- framed photos
do
	local shots = {
		{ "maxX", nb.maxZ - 16, "MASON VOLLEYBALL", "EIVA Champions" }, { "maxX", nb.minZ + 20, "PATRIOTS", "Senior Night" },
		{ "maxZ", nb.minX + 16, "MASON VB", "Team 2026" }, { "maxZ", nb.minX + 22, "GO PATRIOTS", "RAC Opening" },
		{ "minZ", nb.minX + 20, "MASON ATHLETICS", "Staff Retreat" }, { "minX", nb.minZ + 14, "MASON VB", "Lynn Gym" },
	}
	for _, s in ipairs(shots) do
		if solidAt(runs[s[1]].solid, s[2] - 1.4, s[2] + 1.4) then
			photoFrame(office, wallCF(nb, s[1], s[2], y0 + 5.3, 0.1), 2.6, 1.9, s[3], s[4])
		end
	end
end

-- cubicle rows (beige fabric panels, black trim, ~5.5-stud cells), open sides face the aisles
local cubes = Model(office, "Cubicles")
local fx0, fx1 = nb.minX + 12.5, nb.maxX - 5 -- east aisle (to Jay's office) >= 12 wide, west aisle 5
local fz0, fz1 = nb.minZ + 5, nb.maxZ - 5
local cells = math.clamp(math.floor((fx1 - fx0) / 5.5), 2, 4)
local rowLen = cells * 5.5
local rowDepth = 11
local nRows = math.clamp(math.floor((fz1 - fz0 + 5) / (rowDepth + 5)), 1, 4)
local spanZ = nRows * rowDepth + (nRows - 1) * 5
local zStart = fz0 + ((fz1 - fz0) - spanZ) / 2
local rowX0 = fx0 + ((fx1 - fx0) - rowLen) / 2
local panelH = 4.8
local deskN = 0
for r = 0, nRows - 1 do
	local rz = zStart + r * (rowDepth + 5) + rowDepth / 2
	local rcx = rowX0 + rowLen / 2
	P(cubes, "Spine", Vector3.new(rowLen, panelH, 0.25), CFrame.new(rcx, y0 + panelH / 2, rz), C.Fabric, M.Fabric, true)
	P(cubes, "SpineCap", Vector3.new(rowLen + 0.1, 0.12, 0.32), CFrame.new(rcx, y0 + panelH + 0.06, rz), C.Trim, M.SmoothPlastic, false)
	for i = 0, cells do
		local x = rowX0 + i * 5.5
		P(cubes, "Divider", Vector3.new(0.25, panelH, rowDepth), CFrame.new(x, y0 + panelH / 2, rz), C.Fabric, M.Fabric, true)
		P(cubes, "DividerCap", Vector3.new(0.32, 0.12, rowDepth + 0.05), CFrame.new(x, y0 + panelH + 0.06, rz), C.Trim, M.SmoothPlastic, false)
	end
	for i = 0, cells - 1 do
		local x = rowX0 + i * 5.5 + 2.75
		for _, sgn in ipairs({ -1, 1 }) do
			local dzc = rz + sgn * 1.25
			P(cubes, "Desk", Vector3.new(5.2, 0.15, 2.1), CFrame.new(x, y0 + 2.55, dzc), Color3.fromRGB(190, 186, 176), M.SmoothPlastic, true)
			deskN += 1
			if (i + r) % 2 == 0 then
				monitor(cubes, CFrame.new(x - 0.6, y0 + 2.63, rz + sgn * 0.75) * CFrame.Angles(0, sgn > 0 and math.rad(180) or 0, 0), false)
			else
				P(cubes, "PaperStack", Vector3.new(0.9, 0.25, 1.2), CFrame.new(x + 1, y0 + 2.75, dzc) * CFrame.Angles(0, math.rad(8 * sgn), 0), C.Paper)
			end
			if (i + r + (sgn > 0 and 1 or 0)) % 3 == 0 then
				officeChair(cubes, CFrame.new(x + 0.4, y0, rz + sgn * 3.6) * CFrame.Angles(0, sgn > 0 and 0 or math.rad(180), 0))
			end
		end
	end
	-- name plate on the row end facing the east aisle
	local tag = P(cubes, "RowTag", Vector3.new(0.05, 0.4, 1.4), CFrame.new(rowX0 - 0.16, y0 + 4.2, rz + 3), C.White)
	text(gui(tag, Enum.NormalId.Left, 100), "ATHLETICS " .. string.char(65 + r), C.Black, Enum.Font.Gotham)
end
-- square white column at the east end of the middle row (outside the aisles)
local colRow = math.floor((nRows - 1) / 2)
local colZ = zStart + colRow * (rowDepth + 5) + rowDepth / 2
P(office, "Column", Vector3.new(2, ceilY - y0, 2), CFrame.new(rowX0 - 1.6, (y0 + ceilY) / 2, colZ), C.White, M.SmoothPlastic, true)

-- GAMMA ball cart and folding stool in the north-west corner (dead end, not a path)
do
	local m = Model(office, "BallCart")
	local bx, bz = nb.maxX - 1.6, nb.maxZ - 2.2
	local base = P(m, "Base", Vector3.new(1.8, 0.2, 3.2), CFrame.new(bx, y0 + 0.6, bz), C.Steel, M.Metal, true)
	for _, o in ipairs({ { -0.8, -1.5 }, { 0.8, -1.5 }, { -0.8, 1.5 }, { 0.8, 1.5 } }) do
		P(m, "Post", Vector3.new(0.12, 2.6, 0.12), CFrame.new(bx + o[1], y0 + 1.6, bz + o[2]), C.Steel, M.Metal)
	end
	P(m, "RailL", Vector3.new(0.12, 0.12, 3.2), CFrame.new(bx - 0.8, y0 + 2.9, bz), C.Steel, M.Metal)
	P(m, "RailR", Vector3.new(0.12, 0.12, 3.2), CFrame.new(bx + 0.8, y0 + 2.9, bz), C.Steel, M.Metal)
	local bin = P(m, "Bin", Vector3.new(1.7, 0.9, 3.1), CFrame.new(bx, y0 + 1.1, bz), C.White, M.Plastic, false)
	P(m, "BinStripe", Vector3.new(1.72, 0.18, 3.12), CFrame.new(bx, y0 + 1.5, bz), C.Red, M.Plastic, false)
	text(gui(bin, Enum.NormalId.Left, 60), "GAMMA", C.Black, Enum.Font.GothamBlack)
	local ballCols = { C.White, C.Gold, Color3.fromRGB(30, 70, 160) }
	for i = 0, 5 do
		Ball(m, "Volleyball", 0.75, CFrame.new(bx + ((i % 2) - 0.5) * 0.8, y0 + 1.9 + (i >= 4 and 0.5 or 0), bz - 1 + math.floor(i / 2) * 1), ballCols[i % 3 + 1], M.Plastic)
	end
	local s = Model(office, "FoldingStool")
	local sx, sz = nb.maxX - 1.4, nb.maxZ - 5.2
	Cyl(s, "Seat", 0.12, 1.1, CFrame.new(sx, y0 + 1.75, sz) * CFrame.Angles(0, 0, math.rad(90)), C.Black, M.Plastic)
	P(s, "LegA", Vector3.new(0.08, 1.9, 0.08), CFrame.new(sx, y0 + 0.85, sz) * CFrame.Angles(math.rad(18), 0, 0), C.Black, M.Metal)
	P(s, "LegB", Vector3.new(0.08, 1.9, 0.08), CFrame.new(sx, y0 + 0.85, sz) * CFrame.Angles(math.rad(-18), 0, 0), C.Black, M.Metal)
end
-- office sign over the entrance (inside face)
if entryFound then
	local s = P(office, "OfficeSign", Vector3.new(5, 0.9, 0.08), wallCF(nb, "minX", entryZ, y0 + 8.1, 0.08), C.Green)
	if (ceilY - y0) < 8.7 then s.CFrame = wallCF(nb, "minX", entryZ, ceilY - 0.6, 0.08) end
	text(gui(s, Enum.NormalId.Front, 60), "ATHLETICS OFFICE", C.Gold, Enum.Font.GothamBold)
end

---------------------------------------------------------------- JAY'S OFFICE
Instance.section("jay") -- static-file key block (RacNE2Static)
counterKey = "jay"
local JW, JD = jb.maxX - jb.minX, jb.maxZ - jb.minZ
local jcx, jcz = (jb.minX + jb.maxX) / 2, (jb.minZ + jb.maxZ) / 2
local rng = Random.new(1120)
local function inEntry(x, z) return math.abs(x - jDoorX) < jDoorW / 2 + 0.7 and z > jb.maxZ - 5.5 end

P(jayRoom, "Carpet", Vector3.new(JW - 0.2, 0.06, JD - 0.2), CFrame.new(jcx, jy0 + 0.03, jcz), C.CarpetDark, M.Fabric, false)
for side, r in pairs(jruns) do
	for _, s in ipairs(r.solid) do
		for _, seg in ipairs(side == "maxZ" and minusDoorway(s[1] - 0.25, s[2] + 0.25) or { { s[1] - 0.25, s[2] + 0.25 } }) do
			local a0, a1 = seg[1], seg[2]
			if a1 - a0 >= 1.5 then
				local liner = P(jayRoom, "WallFinish", Vector3.new(a1 - a0, jCeilY - jy0 - 0.1, 0.06), wallCF(jb, side, (a0 + a1) / 2, (jy0 + jCeilY) / 2, 0.04), Color3.fromRGB(200, 190, 166), M.SmoothPlastic, false)
				liner.CastShadow = false
				P(jayRoom, "WallBase", Vector3.new(a1 - a0, 0.45, 0.1), wallCF(jb, side, (a0 + a1) / 2, jy0 + 0.225, 0.1), C.Base, M.Rubber, false)
			end
		end
	end
end
do -- drop ceiling with missing tiles and one troffer hanging by a corner
	for x = jb.minX + 2, jb.maxX - 0.5, 2 do P(jayRoom, "Tbar", Vector3.new(0.08, 0.06, JD), CFrame.new(x, jCeilY - 0.09, jcz), C.Grey, M.SmoothPlastic, false) end
	for z = jb.minZ + 4, jb.maxZ - 0.5, 4 do P(jayRoom, "Tbar", Vector3.new(JW, 0.06, 0.08), CFrame.new(jcx, jCeilY - 0.09, z), C.Grey, M.SmoothPlastic, false) end
	P(jayRoom, "CeilingTiles", Vector3.new(JW, 0.18, JD * 0.55), CFrame.new(jcx, jCeilY + 0.03, jb.maxZ - JD * 0.275), Color3.fromRGB(170, 166, 156), M.SmoothPlastic, false)
	P(jayRoom, "CeilingTiles", Vector3.new(JW * 0.6, 0.18, JD * 0.45), CFrame.new(jb.minX + JW * 0.3, jCeilY + 0.03, jb.minZ + JD * 0.225), Color3.fromRGB(150, 146, 138), M.SmoothPlastic, false)
	P(jayRoom, "HangingTroffer", Vector3.new(1.9, 0.12, 3.9), CFrame.new(jcx + 2, jCeilY - 1.4, jcz) * CFrame.Angles(math.rad(38), 0, math.rad(12)), Color3.fromRGB(210, 210, 204), M.SmoothPlastic, false)
	P(jayRoom, "DroppedTile", Vector3.new(1.9, 0.1, 3.9), CFrame.new(jb.minX + 3, jy0 + 0.25, jcz + 1.5) * CFrame.Angles(0, math.rad(23), math.rad(6)), Color3.fromRGB(170, 166, 156), M.SmoothPlastic, false)
end

-- desk flipped on its side (west half), drawers yanked out
local deskX, deskZ = jb.maxX - 4, jcz + 0.5
do
	local m = Model(jayRoom, "FlippedDesk")
	P(m, "Top", Vector3.new(5.5, 0.25, 2.8), CFrame.new(deskX, jy0 + 1.4, deskZ) * CFrame.Angles(math.rad(84), math.rad(8), 0), Color3.fromRGB(120, 86, 56), M.Wood, true)
	P(m, "Pedestal", Vector3.new(1.6, 2.5, 2.4), CFrame.new(deskX - 1.9, jy0 + 0.8, deskZ - 1.4) * CFrame.Angles(math.rad(-80), math.rad(8), 0), Color3.fromRGB(110, 78, 50), M.Wood, true)
	P(m, "Pedestal", Vector3.new(1.6, 2.5, 2.4), CFrame.new(deskX + 1.9, jy0 + 0.8, deskZ - 1.4) * CFrame.Angles(math.rad(-80), math.rad(8), 0), Color3.fromRGB(110, 78, 50), M.Wood, true)
	for i = 1, 3 do
		P(m, "Drawer", Vector3.new(1.4, 0.6, 2), CFrame.new(deskX - 2.5 + i * 1.4, jy0 + 0.3, deskZ - 3.6 - (i % 2) * 0.6) * CFrame.Angles(0, math.rad(rng:NextNumber(-40, 40)), math.rad(i == 2 and 90 or 0)), Color3.fromRGB(110, 78, 50), M.Wood, false)
	end
	-- broken monitor face down on the floor
	local mon, screen = monitor(m, CFrame.new(deskX + 0.5, jy0 + 0.1, deskZ + 2.2) * CFrame.Angles(math.rad(-78), math.rad(30), 0), true)
	mon.Name = "BrokenMonitor"
	-- cracked JAY nameplate in two pieces
	local n1 = P(m, "NameplateHalf", Vector3.new(0.9, 0.5, 0.1), CFrame.new(deskX - 1.2, jy0 + 0.1, deskZ + 2.6) * CFrame.Angles(math.rad(-90), math.rad(14), 0), Color3.fromRGB(60, 46, 30), M.Wood)
	text(gui(n1, Enum.NormalId.Front, 120), "JA", C.Gold, Enum.Font.Bodoni)
	local n2 = P(m, "NameplateHalf", Vector3.new(0.6, 0.5, 0.1), CFrame.new(deskX - 0.35, jy0 + 0.1, deskZ + 2.85) * CFrame.Angles(math.rad(-90), math.rad(-22), 0), Color3.fromRGB(60, 46, 30), M.Wood)
	text(gui(n2, Enum.NormalId.Front, 120), "Y", C.Gold, Enum.Font.Bodoni)
end

-- chair turned to face the wall in the south-east corner
local chair = officeChair(jayRoom, CFrame.new(jb.minX + 1.4, jy0, jb.minZ + 1.6) * CFrame.Angles(0, math.rad(180 + 35), 0))
chair.Name = "ChairFacingWall"

-- filing cabinet tipped over, drawers open, files dumped
do
	local m = Model(jayRoom, "FilingCabinet")
	local fx, fz = jb.minX + 1.2, jcz + 1.5
	P(m, "Body", Vector3.new(1.6, 4.4, 2.2), CFrame.new(fx + 1.2, jy0 + 0.8, fz) * CFrame.Angles(0, 0, math.rad(-78)), C.Steel, M.Metal, true)
	for i = 0, 2 do
		P(m, "Drawer", Vector3.new(1.4, 1.2, 1.6), CFrame.new(fx + 0.8 + i * 1.3, jy0 + 0.6, fz - 1.8) * CFrame.Angles(0, math.rad(rng:NextNumber(-25, 25)), math.rad(rng:NextNumber(-10, 10))), C.Steel, M.Metal, false)
	end
	for i = 1, 10 do
		local x = rng:NextNumber(jb.minX + 0.8, jb.minX + 5)
		local z = rng:NextNumber(jb.minZ + 3.5, jcz + 3)
		if not inEntry(x, z) then
			P(m, "Folder", Vector3.new(1, 0.04, 1.3), CFrame.new(x, jy0 + 0.1 + i * 0.004, z) * CFrame.Angles(0, rng:NextNumber(0, 6.28), math.rad(rng:NextNumber(-3, 3))), C.Manila, M.SmoothPlastic, false)
		end
	end
	P(m, "FileBox", Vector3.new(1.4, 1, 1.8), CFrame.new(jb.minX + 3.6, jy0 + 0.5, jb.minZ + 4) * CFrame.Angles(0, math.rad(20), math.rad(90)), Color3.fromRGB(200, 186, 150), M.Cardboard, false)
	P(m, "FileBox", Vector3.new(1.4, 1, 1.8), CFrame.new(jb.minX + 2.4, jy0 + 0.5, jb.minZ + 5.6) * CFrame.Angles(0, math.rad(-35), 0), Color3.fromRGB(200, 186, 150), M.Cardboard, false)
end

-- bookshelf toppled against the east wall, books on the floor
do
	local m = Model(jayRoom, "Bookshelf")
	local bx = jb.minX + 0.9
	local bz = jb.maxZ - 3.2
	local tilt, caseX = -18, bx + 0.9
	if inEntry(bx + 2, bz) then tilt, caseX = 0, jb.minX + 0.65 end -- doorway lane: stand it upright, flush on the east wall
	P(m, "Case", Vector3.new(1.2, 6, 3), CFrame.new(caseX, jy0 + 2.9, bz) * CFrame.Angles(0, 0, math.rad(tilt)), Color3.fromRGB(96, 70, 46), M.Wood, true)
	local bookCols = { C.Green, C.Gold, C.Red, Color3.fromRGB(40, 50, 90), Color3.fromRGB(80, 60, 40) }
	for i = 1, 9 do
		local x = rng:NextNumber(bx + 1.5, bx + 4)
		local z = rng:NextNumber(bz - 2, bz + 1.5)
		if not inEntry(x, z) then
			P(m, "Book", Vector3.new(0.8, 0.25, 1.1), CFrame.new(x, jy0 + 0.13, z) * CFrame.Angles(0, rng:NextNumber(0, 6.28), 0), bookCols[i % 5 + 1], M.SmoothPlastic, false)
		end
	end
end

-- the photo wall: pinned Mason volleyball players with red string, #11 circled
do
	local m = Model(jayRoom, "PhotoWall")
	local side = "minZ"
	local wcx = jcx + 1
	local bw = math.min(8, JW - 3)
	local cork = P(m, "Corkboard", Vector3.new(bw, 4.2, 0.12), wallCF(jb, side, wcx, jy0 + 4.6, 0.08), C.Cork, M.Fabric)
	-- George Mason men's volleyball roster (gomason.com/sports/mens-volleyball/roster), without Gabe Metcalf.
	-- Index 5 is the one the red strings lead to: EVAN SNODGRASS.
	local numbers = { "BERCHTOLD", "CAMPBELL", "EVANGELISTA", "HERBERT", "EVAN SNODGRASS", "HESHLER", "JALOSINSKI", "A. KINS", "NAGEL", "RUTH", "SANCHEZ", "WELTIN" }
	local pins = {}
	local idx = 0
	for r = 0, 2 do
		for c = 0, 3 do
			idx += 1
			local lx = -bw / 2 + 1 + c * (bw - 2) / 3 + rng:NextNumber(-0.25, 0.25)
			local ly = 1.3 - r * 1.3 + rng:NextNumber(-0.15, 0.15)
			local cf = cork.CFrame * CFrame.new(lx, ly, -0.08) * CFrame.Angles(0, 0, math.rad(rng:NextNumber(-12, 12)))
			local ph = P(m, "PlayerPhoto", Vector3.new(0.9, 1.1, 0.02), cf, C.White)
			local g = gui(ph, Enum.NormalId.Front, 120)
			frame(g, Color3.fromRGB(26, 70, 52), UDim2.fromScale(0.08, 0.06), UDim2.fromScale(0.84, 0.66))
			local head = frame(g, Color3.fromRGB(14, 26, 22), UDim2.fromScale(0.36, 0.14), UDim2.fromScale(0.28, 0.24))
			local hc = Instance.new("UICorner"); hc.CornerRadius = UDim.new(0.5, 0); hc.Parent = head
			frame(g, Color3.fromRGB(14, 26, 22), UDim2.fromScale(0.24, 0.4), UDim2.fromScale(0.52, 0.32))
			local num = numbers[idx]
			local isNext = num == "EVAN SNODGRASS"
			if isNext then ph.Size = Vector3.new(1.25, 1.2, 0.02) end
			text(g, num, isNext and C.Red or C.Black, Enum.Font.PermanentMarker, { size = UDim2.fromScale(0.92, isNext and 0.26 or 0.2), pos = UDim2.fromScale(0.04, 0.72) })
			if isNext then
				text(g, "X", C.Red, Enum.Font.PermanentMarker, { size = UDim2.fromScale(0.84, 0.66), pos = UDim2.fromScale(0.08, 0.06), transp = 0.15 })
				-- red marker circle around #11 (four strokes)
				for k = 0, 3 do
					local a = math.rad(k * 90 + 45)
					P(m, "RedCircle", Vector3.new(1.15, 0.07, 0.02), cf * CFrame.new(math.cos(a) * 0.72, math.sin(a) * 0.72, -0.02) * CFrame.Angles(0, 0, a + math.rad(90)), C.Red)
				end
			end
			local pin = Ball(m, "Pin", 0.14, cf * CFrame.new(0, 0.45, -0.06), C.Red, M.SmoothPlastic)
			pins[idx] = pin.Position
		end
	end
	-- red string: everything leads to #11 (index 5), plus a few cross links
	local links = { { 1, 5 }, { 2, 5 }, { 3, 5 }, { 4, 5 }, { 6, 5 }, { 7, 5 }, { 9, 5 }, { 10, 5 }, { 1, 9 }, { 3, 12 }, { 8, 11 }, { 6, 10 } }
	for _, l in ipairs(links) do
		local a, b2 = pins[l[1]], pins[l[2]]
		local len = (b2 - a).Magnitude
		P(m, "RedString", Vector3.new(0.03, 0.03, len), CFrame.lookAt((a + b2) / 2, b2) * CFrame.new(0, 0, 0), C.Red, M.Fabric)
	end
	local cap = P(m, "BoardScrawl", Vector3.new(bw, 0.8, 0.02), cork.CFrame * CFrame.new(0, 2.6, -0.02), C.Black)
	cap.Transparency = 1
	text(gui(cap, Enum.NormalId.Front, 60), "WHO'S NEXT", C.Scrawl, Enum.Font.Creepster)
end

-- tally marks scratched into the east wall (groups of five)
do
	local m = Model(jayRoom, "TallyMarks")
	for gIdx = 0, 5 do
		local t0 = jb.minZ + 1.2 + gIdx * 1.1
		local ty = jy0 + 3.2 + (gIdx % 2) * 1.3
		if solidAt(jruns.minX.solid, t0 - 0.2, t0 + 0.8) then
			for k = 0, 3 do
				P(m, "Scratch", Vector3.new(0.05, 0.8, 0.02), wallCF(jb, "minX", t0 + k * 0.17, ty, 0.07), Color3.fromRGB(60, 56, 50))
			end
			P(m, "Scratch", Vector3.new(0.05, 1.0, 0.02), wallCF(jb, "minX", t0 + 0.26, ty, 0.07) * CFrame.Angles(0, 0, math.rad(62)), Color3.fromRGB(60, 56, 50))
		end
	end
end

-- words scrawled on the walls (non-glowing SurfaceGui on invisible carriers)
local function scrawl(side, t, y, w, h, str, rot)
	local p = P(jayRoom, "Scrawl", Vector3.new(w, h, 0.02), wallCF(jb, side, t, y, 0.08) * CFrame.Angles(0, 0, math.rad(rot or 0)), C.Black)
	p.Transparency = 1
	text(gui(p, Enum.NormalId.Front, 40), str, C.Scrawl, Enum.Font.Creepster)
end
scrawl("maxX", jcz, jy0 + 5.2, math.min(JD - 2, 10), 2.6, "20 HOURS", -4)
scrawl("maxX", jcz - 2, jy0 + 2.6, 5, 0.9, "20 20 20 20 20 20", 3)
scrawl("minX", jcz + 1.5, jy0 + 6.4, math.min(JD - 2, 9), 1.6, "HE'S STILL HERE", 5)
if solidAt(jruns.maxZ.solid, jDoorX + 3, jDoorX + 7) then
	scrawl("maxZ", math.min(jDoorX + 5, jb.maxX - 3), jy0 + 6, 5, 1.2, "THE CLOCK NEVER MOVES", -2)
elseif solidAt(jruns.maxZ.solid, jDoorX - 7, jDoorX - 3) then
	scrawl("maxZ", math.max(jDoorX - 5, jb.minX + 3), jy0 + 6, 5, 1.2, "THE CLOCK NEVER MOVES", -2)
end
-- the clock that never moves
wallClock(jayRoom, wallCF(jb, "maxX", jcz + 4, jy0 + 7.4, 0.12) * CFrame.Angles(0, 0, math.rad(9)), { 11, 20 })
-- crooked Mason photos
photoFrame(jayRoom, wallCF(jb, "maxX", jcz - 4.5, jy0 + 5.6, 0.1), 2.2, 1.6, "MASON VB", "2019", -14)
photoFrame(jayRoom, wallCF(jb, "maxX", jcz + 4.4, jy0 + 4.2, 0.1), 1.8, 1.4, "PATRIOTS", nil, 21)

-- papers scattered everywhere (outside the entry lane)
do
	local m = Model(jayRoom, "ScatteredPapers")
	local placed = 0
	for i = 1, 60 do
		if placed >= 34 then break end
		local x = rng:NextNumber(jb.minX + 0.6, jb.maxX - 0.6)
		local z = rng:NextNumber(jb.minZ + 0.6, jb.maxZ - 0.6)
		if not inEntry(x, z) then
			P(m, "Paper", Vector3.new(0.85, 0.02, 1.1), CFrame.new(x, jy0 + 0.08 + (i % 5) * 0.006, z) * CFrame.Angles(math.rad(rng:NextNumber(-4, 4)), rng:NextNumber(0, 6.28), 0), C.Paper, M.SmoothPlastic, false)
			placed += 1
		end
	end
end

-- stains (dark, flat; nothing gory)
do
	local m = Model(jayRoom, "Stains")
	local spots = { { deskX - 3.2, deskZ - 2.6, 3.2 }, { deskX - 1.2, deskZ - 3.4, 1.4 }, { jb.minX + 3, jb.minZ + 2.5, 1.8 }, { jcx, jcz - 1, 1.1 } }
	for _, s in ipairs(spots) do
		local p = Cyl(m, "Stain", 0.02, s[3], CFrame.new(s[1], jy0 + 0.065, s[2]) * CFrame.Angles(0, 0, math.rad(90)), C.Stain, M.SmoothPlastic, false)
		p.Transparency = 0.15
		p.CastShadow = false
	end
	for i = 0, 3 do -- drip streaks under "20 HOURS"
		local p = P(m, "WallDrip", Vector3.new(0.12, 1.2 + i * 0.4, 0.02), wallCF(jb, "maxX", jcz - 2 + i * 1.3, jy0 + 3.4 - i * 0.2, 0.075), C.Scrawl)
		p.CastShadow = false
	end
end

-- Franco Roark: plain Model, no Humanoid, anchored, face down next to the desk (blocky R6 proportions)
local francoHead
do
	local m = Model(jayRoom, "Franco Roark")
	m:SetAttribute("RacProp", true)
	local fx, fz = deskX - 2.6, deskZ - 2.8
	local base = CFrame.new(fx, jy0 + 0.5, fz) * CFrame.Angles(0, math.rad(-62), 0) * CFrame.Angles(-math.pi / 2, 0, 0)
	-- base: local +Y = toward head, local -Z = face (down), local +Z = back (up)
	local torso = P(m, "Torso", Vector3.new(2, 2, 1), base, Color3.fromRGB(235, 235, 235), M.Fabric, false)
	francoHead = P(m, "Head", Vector3.new(1.2, 1.2, 1.2), base * CFrame.new(0, 1.62, 0.1) * CFrame.Angles(0, math.rad(25), 0), C.Skin, M.SmoothPlastic, false)
	P(m, "Hair", Vector3.new(1.26, 0.9, 0.35), francoHead.CFrame * CFrame.new(0, 0.15, 0.45), Color3.fromRGB(34, 24, 18), M.SmoothPlastic, false)
	-- arms: right flung past the head, left bent at the side
	local ra = base * CFrame.new(1.5, 1.0, 0) * CFrame.Angles(0, 0, math.rad(-150)) * CFrame.new(0, -1, 0)
	P(m, "RightArm", Vector3.new(1, 2, 1), ra, C.Skin, M.SmoothPlastic, false)
	P(m, "RightSleeve", Vector3.new(1.04, 0.7, 1.04), ra * CFrame.new(0, 0.66, 0), C.Red, M.Fabric, false)
	local la = base * CFrame.new(-1.5, 1.0, 0) * CFrame.Angles(0, 0, math.rad(20)) * CFrame.new(0, -1, 0)
	P(m, "LeftArm", Vector3.new(1, 2, 1), la, C.Skin, M.SmoothPlastic, false)
	P(m, "LeftSleeve", Vector3.new(1.04, 0.7, 1.04), la * CFrame.new(0, 0.66, 0), C.Red, M.Fabric, false)
	local rl = base * CFrame.new(0.5, -1, 0) * CFrame.Angles(0, 0, math.rad(10)) * CFrame.new(0, -1, 0)
	local ll = base * CFrame.new(-0.5, -1, 0) * CFrame.Angles(0, 0, math.rad(-16)) * CFrame.new(0, -1, 0)
	P(m, "RightLeg", Vector3.new(1, 2, 1), rl, C.Denim, M.Fabric, false)
	P(m, "LeftLeg", Vector3.new(1, 2, 1), ll, C.Denim, M.Fabric, false)
	P(m, "RightShoe", Vector3.new(1.02, 0.4, 1.1), rl * CFrame.new(0, -0.82, -0.05), C.Black, M.SmoothPlastic, false)
	P(m, "LeftShoe", Vector3.new(1.02, 0.4, 1.1), ll * CFrame.new(0, -0.82, -0.05), C.Black, M.SmoothPlastic, false)
	-- Puerto Rico flag across the back of the shirt: five red/white stripes, blue triangle, white star
	local g = gui(torso, Enum.NormalId.Back, 100)
	for i = 0, 4 do
		frame(g, (i % 2 == 0) and Color3.fromRGB(206, 17, 38) or Color3.fromRGB(245, 245, 245), UDim2.fromScale(0, i / 5), UDim2.fromScale(1, 0.2))
	end
	local slices = 24
	for i = 0, slices - 1 do
		local mid = (i + 0.5) / slices
		local w = (1 - math.abs(mid * 2 - 1)) * 0.48
		frame(g, Color3.fromRGB(0, 80, 200), UDim2.fromScale(0, i / slices), UDim2.new(w, 0, 1 / slices, 1))
	end
	local star = text(g, "★", Color3.fromRGB(255, 255, 255), Enum.Font.GothamBold, { size = UDim2.fromScale(0.2, 0.26), pos = UDim2.fromScale(0.07, 0.37) })
	star.ZIndex = 2
	-- fallen staff ID badge + lanyard next to his hand
	local hand = (ra * CFrame.new(0, -1.3, 0)).Position
	local badgeCF = CFrame.new(hand.X + 0.6, jy0 + 0.08, hand.Z + 0.5) * CFrame.Angles(0, math.rad(40), 0)
	local badge = P(m, "IDBadge", Vector3.new(0.7, 0.03, 1), badgeCF, C.White, M.SmoothPlastic, false)
	local bg = gui(badge, Enum.NormalId.Top, 200)
	frame(bg, C.Green, UDim2.fromScale(0, 0), UDim2.fromScale(1, 0.24))
	text(bg, "GEORGE MASON  RAC", C.Gold, Enum.Font.GothamBold, { size = UDim2.fromScale(0.9, 0.18), pos = UDim2.fromScale(0.05, 0.03) })
	text(bg, "FRANCO ROARK", C.Black, Enum.Font.GothamBold, { size = UDim2.fromScale(0.9, 0.2), pos = UDim2.fromScale(0.05, 0.55) })
	text(bg, "STUDENT STAFF", Color3.fromRGB(70, 70, 70), Enum.Font.Gotham, { size = UDim2.fromScale(0.9, 0.12), pos = UDim2.fromScale(0.05, 0.78) })
	for k = 0, 2 do
		P(m, "Lanyard", Vector3.new(0.08, 0.02, 0.9), badgeCF * CFrame.new(0.1 * k - 0.1, 0, -0.95 - k * 0.6) * CFrame.Angles(0, math.rad(k * 35 - 20), 0), C.Green, M.Fabric, false)
	end
end

---------------------------------------------------------------- Jay's entrance: light-wood slab, frame, keypad
Instance.section("entrance") -- static-file key block (RacNE2Static)
local slab, hingeCF, slabClosed
local keypad
local entryModel
local slabZ = wallNorthZ + 0.24 -- hangs on the office face, so a building surface left in the wall can't hide it
do
	local m = Model(jayRoom, "JayEntry")
	entryModel = m
	local w, h = jDoorW, math.min(JAY_DOOR_H, jCeilY - jy0 - 0.4, ceilY - y0 - 0.4)
	local hingeX = jDoorX + w / 2 -- hinge on the +X jamb: opens into Jay's office and lies flat on his north wall
	local leafCenter = Vector3.new(jDoorX, jy0 + h / 2, slabZ)
	slabClosed = CFrame.lookAt(leafCenter, leafCenter + Vector3.new(0, 0, 1))
	slab = P(m, "Slab", Vector3.new(w - 0.15, h - 0.08, 0.3), slabClosed, C.Wood, M.Wood, true)
	slab.CollisionGroup = SLAB_GROUP -- blocks player characters only; NPCs (Default group) walk through
	passThrough(slab, "RacNE2JayEntry")
	hingeCF = CFrame.new(hingeX, leafCenter.Y, slabZ)
	local handle = P(m, "Lever", Vector3.new(0.55, 0.1, 0.1), slabClosed * CFrame.new(-(w / 2 - 0.45), -0.2, -0.22), C.Steel, M.Metal, false)
	local handle2 = P(m, "Lever", Vector3.new(0.55, 0.1, 0.1), slabClosed * CFrame.new(-(w / 2 - 0.45), -0.2, 0.22), C.Steel, M.Metal, false)
	for _, hp in ipairs({ handle, handle2 }) do
		hp.Anchored = false
		local wc = Instance.new("WeldConstraint"); wc.Part0 = slab; wc.Part1 = hp; wc.Parent = hp
	end
	local frameDepth = math.max(wallThick, 0.4) + 0.7
	local jambL = P(m, "Jamb", Vector3.new(0.3, h + 0.2, frameDepth), CFrame.new(jDoorX - w / 2 - 0.15, jy0 + h / 2 + 0.1, wallMidZ + 0.1), C.Beige, M.SmoothPlastic, false)
	local jambR = P(m, "Jamb", Vector3.new(0.3, h + 0.2, frameDepth), CFrame.new(jDoorX + w / 2 + 0.15, jy0 + h / 2 + 0.1, wallMidZ + 0.1), C.Beige, M.SmoothPlastic, false)
	P(m, "Header", Vector3.new(w + 0.6, 0.3, frameDepth), CFrame.new(jDoorX, jy0 + h + 0.15, wallMidZ + 0.1), C.Beige, M.SmoothPlastic, false)
	passThrough(jambL, "RacNE2JayEntry"); passThrough(jambR, "RacNE2JayEntry")
	-- sign and keypad sit on whatever surface is really there on the office side (the bar may stand proud of the wall)
	local function faceZ(x, y)
		local hit = cast(Vector3.new(x, y, wallNorthZ + 3), Vector3.new(0, 0, -4))
		if hit and hit.Position.Z > wallNorthZ - 0.5 then return hit.Position.Z end
		return wallNorthZ
	end
	local sx, sy = jDoorX + w / 2 + 2.1, jy0 + 4.6
	local sz = faceZ(sx, sy) + 0.06
	roomSign(m, CFrame.lookAt(Vector3.new(sx, sy, sz), Vector3.new(sx, sy, sz + 5)), "J. Office", "1124")
	-- keypad on the office side, beside the +X jamb (the -X side is the office's east wall corner)
	local kx, ky = jDoorX + w / 2 + 0.8, jy0 + 3.9
	local kp = Vector3.new(kx, ky, faceZ(kx, ky) + 0.09)
	keypad = P(m, "Keypad", Vector3.new(0.6, 0.95, 0.14), CFrame.lookAt(kp, kp + Vector3.new(0, 0, 1)), Color3.fromRGB(196, 190, 176), M.SmoothPlastic, false)
	local kg = gui(keypad, Enum.NormalId.Front, 120)
	frame(kg, Color3.fromRGB(30, 34, 30), UDim2.fromScale(0.12, 0.06), UDim2.fromScale(0.76, 0.14))
	local keys = { "1", "2", "3", "4", "5", "6", "7", "8", "9", "*", "0", "#" }
	for i, k in ipairs(keys) do
		local c, r = (i - 1) % 3, math.floor((i - 1) / 3)
		local b = frame(kg, Color3.fromRGB(150, 146, 136), UDim2.fromScale(0.1 + c * 0.28, 0.26 + r * 0.18), UDim2.fromScale(0.24, 0.15))
		text(b, k, C.Black, Enum.Font.GothamBold)
	end
	local led = P(m, "KeypadLed", Vector3.new(0.12, 0.12, 0.05), keypad.CFrame * CFrame.new(0.2, 0.55, -0.05), Color3.fromRGB(120, 20, 20), M.SmoothPlastic, false)
	led.CastShadow = false
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "KeypadPrompt"
	prompt.ActionText = "Enter code"
	prompt.ObjectText = "Keypad"
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 7
	prompt.RequiresLineOfSight = false
	prompt.Parent = keypad
end

---------------------------------------------------------------- remotes + lock logic (server decides)
Instance.section("remotes") -- static-file key block (RacNE2Static)
local remotes = ReplicatedStorage:FindFirstChild("RacNE2Remotes")
if remotes then remotes:Destroy() end
remotes = Instance.new("Folder")
remotes.Name = "RacNE2Remotes"
local padEvent = Instance.new("RemoteEvent"); padEvent.Name = "OpenPad"; padEvent.Parent = remotes
local scareEvent = Instance.new("RemoteEvent"); scareEvent.Name = "Scare"; scareEvent.Parent = remotes
local submit = Instance.new("RemoteFunction"); submit.Name = "SubmitCode"; submit.Parent = remotes
local fadeEvent = Instance.new("RemoteEvent"); fadeEvent.Name = "Fade"; fadeEvent.Parent = remotes -- portal fallback only
remotes:SetAttribute("JumpscareSoundId", JUMPSCARE_SOUND_ID)
remotes:SetAttribute("Opened", false)
remotes:SetAttribute("JayMinX", jb.minX); remotes:SetAttribute("JayMaxX", jb.maxX)
remotes:SetAttribute("JayMinZ", jb.minZ); remotes:SetAttribute("JayMaxZ", wallSouthZ)
remotes:SetAttribute("JayFloorY", jy0)
remotes.Parent = ReplicatedStorage
local francoVal = Instance.new("ObjectValue"); francoVal.Name = "FrancoHead"; francoVal.Value = francoHead; francoVal.Parent = remotes

local opened = false
local lastTry, tries = {}, {}
local function openSlab()
	opened = true
	remotes:SetAttribute("Opened", true)
	local moved = slab.CFrame * slabClosed:Inverse() -- static files: if the slab was moved in Studio, the hinge moves with it
	hingeCF = moved * hingeCF
	slabClosed = slab.CFrame
	local offset = hingeCF:ToObjectSpace(slabClosed)
	local goal = hingeCF * CFrame.Angles(0, math.rad(-172), 0) * offset -- swings into Jay's office, flat against his north wall on the +X side
	local tw = TweenService:Create(slab, TweenInfo.new(1.4, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut), { CFrame = goal })
	tw:Play()
	task.delay(0.3, function() slab.CanCollide = false end)
	local led = keypad.Parent:FindFirstChild("KeypadLed")
	if led then led.Color = Color3.fromRGB(20, 90, 30) end
	local pr = keypad:FindFirstChild("KeypadPrompt")
	if pr then pr.Enabled = false end
	for _, fn in ipairs(onOpened) do task.spawn(fn) end
end
keypad.KeypadPrompt.Triggered:Connect(function(player)
	if not opened then padEvent:FireClient(player) end
end)
submit.OnServerInvoke = function(player, code)
	if opened then return true end
	if type(code) ~= "string" or #code ~= 4 or not string.match(code, "^%d%d%d%d$") then return false end
	local now = os.clock()
	if lastTry[player] and now - lastTry[player] < 0.4 then return false end
	lastTry[player] = now
	local t = tries[player] or { n = 0, t0 = now }
	if now - t.t0 > 30 then t = { n = 0, t0 = now } end
	t.n += 1
	tries[player] = t
	if t.n > 12 then return false end
	local hrp = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if not hrp or (hrp.Position - keypad.Position).Magnitude > 14 then return false end
	if code ~= JAY_CODE then return false end
	openSlab()
	local slam = Instance.new("Sound")
	slam.Name = "JayOfficeOpen"
	slam.SoundId = "rbxassetid://" .. tostring(JUMPSCARE_SOUND_ID)
	slam.Volume = 1.4
	slam.RollOffMode = Enum.RollOffMode.InverseTapered
	slam.RollOffMinDistance = 8
	slam.RollOffMaxDistance = 70
	slam.Parent = slab
	slam:Play()
	task.delay(4, function() slam:Destroy() end)
	log(player.Name .. " opened Jay's office")
	return true
end
Players.PlayerRemoving:Connect(function(pl) lastTry[pl] = nil; tries[pl] = nil end)

---------------------------------------------------------------- the clue: code on the south wall of Lynn Gym
Instance.section("clue") -- static-file key block (RacNE2Static)
counterKey = "clue"
local cluePos, clueNote = nil, "not placed"
for _, s in ipairs(CLUE_SEEDS) do
	local fy = floorY(s.x, s.z)
	local o = Vector3.new(s.x, fy + 4.2, s.z)
	local hit = cast(o, Vector3.new(0, 0, -20))
	local inLockers = s.x > -36 and s.x < 24 and s.z > -4 and s.z < 34
	if hit and hit.Normal.Z > 0.8 and not inLockers then
		local n = string.lower(hit.Instance:GetFullName())
		if not string.find(n, "bleacher", 1, true) and not string.find(n, "door", 1, true) then
			-- make sure a metre either side is the same flat wall
			local okL = cast(o + Vector3.new(-1.2, 0, 0), Vector3.new(0, 0, -20))
			local okR = cast(o + Vector3.new(1.2, 0, 0), Vector3.new(0, 0, -20))
			if okL and okR and math.abs(okL.Position.Z - hit.Position.Z) < 0.3 and math.abs(okR.Position.Z - hit.Position.Z) < 0.3 then
				local p = hit.Position + Vector3.new(0, 0, 0.06)
				local cf = CFrame.lookAt(p, p + Vector3.new(0, 0, 1)) * CFrame.Angles(0, 0, math.rad(-6))
				local sheet = P(clueFolder, "TornSheet", Vector3.new(2.2, 1.6, 0.02), cf, C.Paper)
				clueTornSheet = sheet
				local g = gui(sheet, Enum.NormalId.Front, 80)
				text(g, "J's keypad", Color3.fromRGB(40, 40, 46), Enum.Font.PermanentMarker, { size = UDim2.fromScale(0.9, 0.24), pos = UDim2.fromScale(0.05, 0.05) })
				text(g, "----", Color3.fromRGB(20, 20, 24), Enum.Font.PermanentMarker, { size = UDim2.fromScale(0.9, 0.42), pos = UDim2.fromScale(0.05, 0.3) }) -- WOR-37 placeholder; replaced after Static.bind
				text(g, "don't tell him", Color3.fromRGB(110, 20, 16), Enum.Font.IndieFlower, { size = UDim2.fromScale(0.9, 0.2), pos = UDim2.fromScale(0.05, 0.76) })
				P(clueFolder, "Tape", Vector3.new(0.6, 0.18, 0.02), cf * CFrame.new(-0.8, 0.78, -0.012) * CFrame.Angles(0, 0, math.rad(20)), Color3.fromRGB(220, 214, 180))
				P(clueFolder, "Tape", Vector3.new(0.6, 0.18, 0.02), cf * CFrame.new(0.8, 0.78, -0.012) * CFrame.Angles(0, 0, math.rad(-20)), Color3.fromRGB(220, 214, 180))
				cluePos = p
				clueNote = hit.Instance:GetFullName()
				break
			end
		end
	end
end
if not cluePos then warn("[RacNE2] Lynn Gym south wall not found from any clue seed; clue not placed") end

---------------------------------------------------------------- blocked doorways (playtest fix, Dec 16 2026)
Instance.section("blocked") -- static-file key block (RacNE2Static)
-- Gabe: "i cannot enter there is something in the way delete it." The Studio log showed the office entrance
-- is at Z ~-69, where Workspace.GameAdditions.LynnClosets.SouthWindow (a light-wood leaf with a vision slot,
-- X 115.6..119.8) stands in front of the opening, and the gap my first pass called the entrance (Z -65.4) is
-- only the 2-stud slot between SouthWindow and MiddleDark. Jay's office wall had no opening (jayOpening NONE).
-- Other scripts' blockers are moved to ServerStorage.RacNE2Displaced (never destroyed). The building mesh can't
-- be cut, so a solid mesh region in Jay's doorway gets a player-only collision group instead (like his slab).
local CLEAR_LYNN_CLOSETS_AT_ENTRY = true -- move blocking LynnClosets units out of the office entrance
local ENTRY_REAL_Z = -69.3 -- SouthWindow centre Z from the log (-69.05); the real entrance
local displacedStore = ServerStorage:FindFirstChild("RacNE2Displaced") or Instance.new("Folder")
displacedStore.Name = "RacNE2Displaced"
displacedStore.Parent = ServerStorage

local function overlapBox(cf, size)
	local op = OverlapParams.new()
	op.FilterType = Enum.RaycastFilterType.Exclude
	local ex = {}
	for _, m in ipairs(workspace:GetChildren()) do
		if m:IsA("Model") and m:FindFirstChildOfClass("Humanoid") then table.insert(ex, m) end
	end
	for _, pl in ipairs(Players:GetPlayers()) do if pl.Character then table.insert(ex, pl.Character) end end
	op.FilterDescendantsInstances = ex
	return workspace:GetPartBoundsInBox(cf, size, op)
end
local function under(inst, anc) return anc ~= nil and inst:IsDescendantOf(anc) end
local function isBigMesh(p)
	return p.Size.X > 30 or p.Size.Z > 30 or p.Size.Y > 30
end

-- entrance walkway: from the hallway (west) through the east wall into the office
local entryZ2 = ENTRY_REAL_Z
do
	local lc = workspace:FindFirstChild("GameAdditions")
	lc = lc and lc:FindFirstChild("LynnClosets")
	local sw = lc and lc:FindFirstChild("SouthWindow")
	if sw then
		local ok, cf = pcall(function() return (sw:GetBoundingBox()) end)
		if ok and cf then entryZ2 = cf.Position.Z end
	end
end
-- 7:25 PM (Gabe): ONE office entrance, exactly where the hallway sign reading "ATHLETICS OFFICE" is. Every text in the
-- place containing "ATHLETIC" is logged. A sign that is not ours wins; this script's own hallway sign is always put over
-- the entrance it cuts, so with no other sign the entrance stays where it is and the sign is placed over it.
local athOldZ = entryZ2
do
	local finds = {}
	local function partFor(d)
		if d:IsA("Decal") or d:IsA("Texture") then return d.Parent and d.Parent:IsA("BasePart") and d.Parent or nil end
		local g = d:FindFirstAncestorWhichIsA("SurfaceGui") or d:FindFirstAncestorWhichIsA("BillboardGui")
		if not g then return nil end
		local a = g.Adornee
		if a and a:IsA("BasePart") then return a end
		if a and a:IsA("Attachment") and a.Parent and a.Parent:IsA("BasePart") then return a.Parent end
		return g:FindFirstAncestorWhichIsA("BasePart")
	end
	local function scan(container)
		for _, d in ipairs(container:GetDescendants()) do
			local txt
			if d:IsA("TextLabel") or d:IsA("TextButton") or d:IsA("TextBox") then
				txt = d.Text
			elseif d:IsA("Decal") or d:IsA("Texture") then
				txt = d.Name -- a decal carries no text; its name is the only clue
			end
			if txt and string.find(string.upper(txt), "ATHLETIC", 1, true) then
				local part = partFor(d)
				table.insert(finds, { d = d, part = part, txt = txt, ours = d:IsDescendantOf(root) })
			end
		end
	end
	scan(workspace)
	pcall(scan, game:GetService("StarterGui"))
	local best, bestScore = nil, math.huge
	for _, f in ipairs(finds) do
		local pos = f.part and f.part.Position
		Static.dbg(("NE2|ATHSIGN \"%s\" %s on %s at %s%s"):format(f.txt, f.d.ClassName, f.part and f.part:GetFullName() or "(no part)",
			pos and ("%.2f,%.2f,%.2f"):format(pos.X, pos.Y, pos.Z) or "?", f.ours and " (ours)" or ""))
		local up = string.upper(f.txt)
		if pos and not f.ours and not under(f.d, workspace:FindFirstChild("RacHallDressing")) and not under(f.part, workspace:FindFirstChild("RacHallDressing")) and string.find(up, "OFFICE", 1, true) and pos.X >= 100 and pos.X <= 125 and pos.Z >= -130 and pos.Z <= -40 and pos.X > nb.minX - 16 and pos.X < nb.minX + 3
			and pos.Z > nb.minZ + 2 and pos.Z < nb.maxZ + 2 then
			local score = math.abs(pos.X - nb.minX)
			if score < bestScore then best, bestScore = f, score end
		end
	end
	if best then
		entryZ2 = math.clamp(best.part.Position.Z, nb.minZ + 3.6, nb.maxZ - 2.8)
		Static.dbg(("NE2|ATHSIGN chosen \"%s\" on %s -> office entrance at z %.2f (was %.2f), directly under the sign"):format(best.txt, best.part:GetFullName(), entryZ2, athOldZ))
	else
		Static.dbg(("NE2|ATHSIGN %d match(es); no ATHLETICS OFFICE sign in the place besides this script's own, which it hangs over the entrance it cuts -> the one entrance stays at z %.2f, and the hallway sign goes right over it"):format(#finds, entryZ2))
	end
end

local entryX0, entryX1 = nb.minX - 7, nb.minX + 4
local entryHalf = 2.2

if CLEAR_LYNN_CLOSETS_AT_ENTRY then
	local ga = workspace:FindFirstChild("GameAdditions")
	local lc = ga and ga:FindFirstChild("LynnClosets")
	if lc then
		for _, unit in ipairs(lc:GetChildren()) do
			local ok, cf, sz = pcall(function()
				local c, z = unit:GetBoundingBox()
				return c, z
			end)
			if ok and cf then
				local ux0, ux1 = cf.X - sz.X / 2, cf.X + sz.X / 2
				local uz0, uz1 = cf.Z - sz.Z / 2, cf.Z + sz.Z / 2
				local overlaps = ux1 > entryX0 and ux0 < nb.minX + 1.5 and uz1 > entryZ2 - entryHalf - 0.3 and uz0 < entryZ2 + entryHalf + 0.3
				if overlaps then
					-- take the whole unit (leaf, frame, trim) so no leftover piece keeps colliding or prompting
					unit.Parent = displacedStore
					displaced += 1
					Static.dbg(("NE2|REMOVED %s (blocked the office entrance at Z %.1f) -> ServerStorage.RacNE2Displaced"):format(unit:GetFullName(), entryZ2))
				end
			end
		end
	end
end

-- 7:25 PM (Gabe): take out the closet units to the RIGHT of the entrance as seen from the hallway (facing +X, right is
-- +Z) along the office's west wall, and leave the wall behind them flush. Displaced, never deleted.
do
	local ga = workspace:FindFirstChild("GameAdditions")
	local lc = ga and ga:FindFirstChild("LynnClosets")
	local removedUnits = {}
	if lc then
		for _, unit in ipairs(lc:GetChildren()) do
			local ok, cf, sz = pcall(function()
				if unit:IsA("Model") then local c, z = unit:GetBoundingBox(); return c, z end
				if unit:IsA("BasePart") then return unit.CFrame, unit.Size end
				return nil
			end)
			if ok and cf and sz then
				local cz, cx = cf.Position.Z, cf.Position.X
				if cz > entryZ2 + entryHalf + 0.3 and cz < nb.maxZ + 1.5 and cx > nb.minX - 9 and cx < nb.minX + 1.5 then
					table.insert(removedUnits, { name = unit:GetFullName(), z0 = cz - sz.Z / 2, z1 = cz + sz.Z / 2, x0 = cx - sz.X / 2, x1 = cx + sz.X / 2, y1 = cf.Position.Y + sz.Y / 2, isModel = unit:IsA("Model") })
					unit.Parent = displacedStore
					displaced += 1
					Static.dbg(("NE2|REMOVEDUNIT %s z %.2f..%.2f x %.2f..%.2f (right of the entrance from the hallway) -> ServerStorage.RacNE2Displaced"):format(
						removedUnits[#removedUnits].name, cz - sz.Z / 2, cz + sz.Z / 2, cx - sz.X / 2, cx + sz.X / 2))
				end
			end
		end
	end
	Static.dbg(("NE2|REMOVEDUNIT %d unit(s) taken out right of the entrance (z > %.2f)"):format(#removedUnits, entryZ2 + entryHalf + 0.3))
	-- is the wall behind each one solid? rays from the hallway, every part (CanQuery switched on), first visible hit
	for _, u in ipairs(removedUnits) do
		if u.isModel then
			local cands, oldQ = {}, {}
			local rcf = CFrame.new((108 + nb.minX + 1) / 2, y0 + 4, (u.z0 + u.z1) / 2)
			local rsz = Vector3.new(nb.minX + 1 - 108, 8, u.z1 - u.z0 + 0.5)
			local op = OverlapParams.new()
			op.FilterType = Enum.RaycastFilterType.Exclude
			op.FilterDescendantsInstances = {}
			op.RespectCanCollide = false
			for _, d in ipairs(workspace:GetPartBoundsInBox(rcf, rsz, op)) do
				if not d:IsDescendantOf(root) and (d.Transparency < 0.95) then table.insert(cands, d) end
			end
			for _, d in ipairs(cands) do oldQ[d] = d.CanQuery; pcall(function() d.CanQuery = true end) end
			local rp = RaycastParams.new()
			rp.FilterType = Enum.RaycastFilterType.Include
			rp.FilterDescendantsInstances = cands
			rp.RespectCanCollide = false
			local miss, far = 0, 0
			for _, fz in ipairs({ 0.2, 0.5, 0.8 }) do
				for _, yy in ipairs({ 1.0, 3.5, 6.0 }) do
					local z = u.z0 + (u.z1 - u.z0) * fz
					local h = workspace:Raycast(Vector3.new(108, y0 + yy, z), Vector3.new(nb.minX + 1 - 108, 0, 0), rp)
					if not h then miss += 1 elseif h.Position.X > u.x0 + 1.0 then far += 1 end
				end
			end
			for _, d in ipairs(cands) do pcall(function() d.CanQuery = oldQ[d] end) end
			if miss + far == 0 then
				Static.dbg(("NE2|REMOVEDUNIT %s wall behind it is solid and flush (9/9 rays stop within 1 stud of x %.2f); no patch"):format(u.name, u.x0))
			else
				local top = math.min(math.max(u.y1, y0 + 7) + 0.3, ceilY)
				local px0 = u.x0 + 0.02
				local patch = P(office, "HallPatch", Vector3.new(0.3, top - y0, u.z1 - u.z0), CFrame.new(px0 + 0.15, y0 + (top - y0) / 2, (u.z0 + u.z1) / 2),
					Color3.fromRGB(163, 162, 165), M.SmoothPlastic, true)
				patch.CastShadow = true
				Static.dbg(("NE2|REMOVEDUNIT %s wall behind it had %d open / %d deep ray(s) of 9 -> HallPatch x %.2f..%.2f z %.2f..%.2f to %.2f high, building grey"):format(
					u.name, miss, far, px0, px0 + 0.3, u.z0, u.z1, top))
			end
		end
	end
end

-- Gabe 5:34 PM: "the door to get into the office space doesnt work". The 5:30 PM log still shows
-- NE2|BLOCKED officeEntrance for LynnClosets.Lintel1, Pier1 and Pier2. Those sit just inside the office,
-- past the old cutoff (nb.minX + 1.5), so the unit loop never touched them. The walkway check looks as far
-- as nb.minX + 4. Clear that same box. A loose Part that also reaches well past the walkway is split, so
-- the stretch outside stays. Nothing is destroyed.
local function worldAABB(p)
	local cf, h = p.CFrame, p.Size / 2
	local mn, mx = Vector3.new(math.huge, math.huge, math.huge), Vector3.new(-math.huge, -math.huge, -math.huge)
	for _, sx in ipairs({ -1, 1 }) do
		for _, sy in ipairs({ -1, 1 }) do
			for _, sz in ipairs({ -1, 1 }) do
				local w = cf:PointToWorldSpace(Vector3.new(h.X * sx, h.Y * sy, h.Z * sz))
				mn, mx = mn:Min(w), mx:Max(w)
			end
		end
	end
	return mn, mx
end
local entryLane = {
	x0 = entryX0, x1 = entryX1, -- nb.minX - 7 .. nb.minX + 4, the same box checkWalkway("officeEntrance") uses
	z0 = entryZ2 - entryHalf, z1 = entryZ2 + entryHalf,
	y0 = y0 + 0.3, y1 = y0 + 6.5,
}
if CLEAR_LYNN_CLOSETS_AT_ENTRY then
	local ga = workspace:FindFirstChild("GameAdditions")
	local lc = ga and ga:FindFirstChild("LynnClosets")
	if lc then
		local E = entryLane
		local laneCF = CFrame.new((E.x0 + E.x1) / 2, (E.y0 + E.y1) / 2, (E.z0 + E.z1) / 2)
		local laneSize = Vector3.new(E.x1 - E.x0, E.y1 - E.y0, E.z1 - E.z0)
		local probe = Instance.new("Part")
		probe.Name = "NE2Probe"; probe.Anchored = true; probe.CanCollide = false; probe.CanTouch = false; probe.Transparency = 1
		probe.Size = laneSize; probe.CFrame = laneCF; probe.Parent = workspace
		local op = OverlapParams.new()
		op.FilterType = Enum.RaycastFilterType.Include
		op.FilterDescendantsInstances = { lc }
		op.RespectCanCollide = true
		local hits = workspace:GetPartsInPart(probe, op)
		probe:Destroy()
		-- split a loose axis-aligned box Part around the lane: pieces outside the lane stay, the piece inside goes to storage
		local function splitLoose(p)
			local mn, mx = worldAABB(p)
			local lo = { math.max(mn.X, E.x0), math.max(mn.Y, E.y0 - 0.3), math.max(mn.Z, E.z0) }
			local hi = { math.min(mx.X, E.x1), math.min(mx.Y, E.y1 + 3), math.min(mx.Z, E.z1) }
			for i = 1, 3 do if lo[i] >= hi[i] - 0.01 then return false end end
			local a, b = { mn.X, mn.Y, mn.Z }, { mx.X, mx.Y, mx.Z }
			local keep, inside = {}, {}
			for i = 1, 3 do
				if lo[i] - a[i] > 0.05 then local bb, bt = table.clone(a), table.clone(b); bt[i] = lo[i]; table.insert(keep, { bb, bt }) end
				if b[i] - hi[i] > 0.05 then local bb, bt = table.clone(a), table.clone(b); bb[i] = hi[i]; table.insert(keep, { bb, bt }) end
				a[i], b[i] = lo[i], hi[i]
			end
			table.insert(inside, { a, b })
			local parent = p.Parent
			local function mk(bx, store)
				local q = p:Clone()
				for _, ch in ipairs(q:GetChildren()) do
					if ch:IsA("JointInstance") or ch:IsA("WeldConstraint") then ch:Destroy() end
				end
				q.Anchored = true
				q.Size = Vector3.new(bx[2][1] - bx[1][1], bx[2][2] - bx[1][2], bx[2][3] - bx[1][3])
				q.CFrame = CFrame.new((bx[1][1] + bx[2][1]) / 2, (bx[1][2] + bx[2][2]) / 2, (bx[1][3] + bx[2][3]) / 2) * p.CFrame.Rotation
				q:SetAttribute("RacNE2SplitFrom", p:GetFullName())
				if store then q.CanCollide = false end
				q.Parent = store and displacedStore or parent
				return q
			end
			for _, bx in ipairs(keep) do mk(bx, false) end
			for _, bx in ipairs(inside) do mk(bx, true) end
			p.CanCollide = false
			p.Parent = displacedStore
			displaced += 1
			return true, #keep
		end
		for _, p in ipairs(hits) do
			if p:IsA("BasePart") and p.CanCollide and p:IsDescendantOf(lc) then
				local mn, mx = worldAABB(p)
				local desc = ("%s %.1fx%.1fx%.1f at %.1f,%.1f,%.1f"):format(p.ClassName, p.Size.X, p.Size.Y, p.Size.Z, p.Position.X, p.Position.Y, p.Position.Z)
				local loose = p.Parent == lc
				local beyond = (mn.Z < E.z0 - 1) or (mx.Z > E.z1 + 1) or (mn.X < E.x0 - 1) or (mx.X > E.x1 + 1)
				if loose and beyond and p:IsA("Part") and p.Shape == Enum.PartType.Block and p.CFrame.RightVector:Dot(Vector3.xAxis) > 0.9995 and p.CFrame.UpVector:Dot(Vector3.yAxis) > 0.9995 and p.Archivable then
					local ok, n = splitLoose(p)
					if ok then
						Static.dbg(("NE2|REMOVED %s (%s; blocked the office entrance at Z %.1f; split, %d piece(s) outside the walkway kept) -> ServerStorage.RacNE2Displaced"):format(p.Name, desc, entryZ2, n))
						continue
					end
				end
				local target = p
				if not loose then
					-- part of a closet unit: take the unit if it sits in the entrance, else just this part
					local unit = p
					while unit.Parent and unit.Parent ~= lc do unit = unit.Parent end
					local ok, cf, sz = pcall(function() local c, s = unit:GetBoundingBox(); return c, s end)
					if ok and cf and cf.Z + sz.Z / 2 > E.z0 - 1 and cf.Z - sz.Z / 2 < E.z1 + 1 then target = unit end
				end
				if target:IsA("BasePart") then target.CanCollide = false end
				for _, d in ipairs(target:GetDescendants()) do if d:IsA("BasePart") then d.CanCollide = false end end
				target.Parent = displacedStore
				displaced += 1
				Static.dbg(("NE2|REMOVED %s (%s; blocked the office entrance at Z %.1f) -> ServerStorage.RacNE2Displaced"):format(target:GetFullName(), desc, entryZ2))
			end
		end
	end
end

---------------------------------------------------------------- Jay's doorway: cut a real gap in the shared wall
Instance.section("jaycut") -- static-file key block (RacNE2Static)
-- Gabe: "Create a gap and put a door there". Tried in order:
--  a) the wall in the doorway is a Part or Union: box Parts are split around the gap (exact, no CSG); other Parts and
--     Unions go through GeometryService:SubtractAsync (BasePart:SubtractAsync if that fails). The original moves to
--     ServerStorage.RacNE2Displaced; the result keeps CFrame, material, colour, PreciseConvexDecomposition collision.
--  b) it's a MeshPart: small ones are cut like (a); a huge building mesh is cut only as an invisible collision copy
--     (the mesh keeps rendering, its CanCollide goes false), accepted only if it finishes in BIG_MESH_CSG_TIMEOUT and
--     raycasts against the other walls still hit at the same distances. Otherwise it's undone.
--  c) still blocked: a locked portal. Same slab and keypad; once open, an "Enter" prompt or walking into the dark
--     opening fades the screen for 0.3 s and moves the player to the other side ("Leave" on Jay's side).
local jayMeshBlocked = false
local jayCutMethod, jayCutInfo = "?", ""
local jayPortal = false
local cutBottom = math.max(y0, jy0) + 0.15
local cutTop = math.max(y0, jy0) + JAY_DOOR_H
local cutCF = CFrame.new(jDoorX, (cutBottom + cutTop) / 2, wallMidZ)
local cutSize = Vector3.new(jDoorW, cutTop - cutBottom, wallThick + 3)

-- exact overlap (real collision geometry, not bounding boxes: a building mesh's bounding box covers every room)
local function overlapExact(cf, size, excludeRoot)
	local probe = Instance.new("Part")
	probe.Name = "NE2Probe"
	probe.Anchored = true; probe.CanCollide = false; probe.CanTouch = false; probe.Transparency = 1
	probe.Size = size; probe.CFrame = cf
	probe.Parent = workspace
	local op = OverlapParams.new()
	op.FilterType = Enum.RaycastFilterType.Exclude
	local ex = { probe }
	if excludeRoot then table.insert(ex, root) end
	for _, m in ipairs(workspace:GetChildren()) do
		if m:IsA("Model") and m:FindFirstChildOfClass("Humanoid") then table.insert(ex, m) end
	end
	for _, pl in ipairs(Players:GetPlayers()) do if pl.Character then table.insert(ex, pl.Character) end end
	op.FilterDescendantsInstances = ex
	op.RespectCanCollide = true
	local ok, res = pcall(function() return workspace:GetPartsInPart(probe, op) end)
	probe:Destroy()
	return ok and res or {}
end

do
	local GeometryService = nil
	pcall(function() GeometryService = game:GetService("GeometryService") end)
	local notes = {}
	local usedB = false
	local function note(t) table.insert(notes, t); Static.dbg("NE2|JAYCUT part " .. t) end

	local function collectBlockers()
		local out = {}
		for _, p in ipairs(overlapExact(cutCF, cutSize, true)) do
			if p:IsA("BasePart") and p.CanCollide then table.insert(out, p) end
		end
		return out
	end
	local function axisAligned(cf)
		for _, v in ipairs({ cf.RightVector, cf.UpVector, cf.LookVector }) do
			if math.max(math.abs(v.X), math.abs(v.Y), math.abs(v.Z)) < 0.9995 then return false end
		end
		return true
	end
	local function isBoxPart(p) return p:IsA("Part") and p.Shape == Enum.PartType.Block and axisAligned(p.CFrame) end

	-- (a) exact split of a box Part around the cut volume: up to 6 boxes, the original goes to storage
	local function boxSplit(p)
		local h = p.Size / 2
		local cmin, cmax = cutCF.Position - cutSize / 2, cutCF.Position + cutSize / 2
		local lo = { math.huge, math.huge, math.huge }
		local hi = { -math.huge, -math.huge, -math.huge }
		for _, x in ipairs({ cmin.X, cmax.X }) do
			for _, y in ipairs({ cmin.Y, cmax.Y }) do
				for _, z in ipairs({ cmin.Z, cmax.Z }) do
					local v = p.CFrame:PointToObjectSpace(Vector3.new(x, y, z))
					local t = { v.X, v.Y, v.Z }
					for i = 1, 3 do lo[i] = math.min(lo[i], t[i]); hi[i] = math.max(hi[i], t[i]) end
				end
			end
		end
		local pl, ph = { -h.X, -h.Y, -h.Z }, { h.X, h.Y, h.Z }
		for i = 1, 3 do
			lo[i] = math.max(lo[i], pl[i]); hi[i] = math.min(hi[i], ph[i])
			if lo[i] >= hi[i] - 0.01 then return nil, "no overlap" end
		end
		local boxes = {}
		local a, b = { pl[1], pl[2], pl[3] }, { ph[1], ph[2], ph[3] }
		for i = 1, 3 do
			if lo[i] - a[i] > 0.05 then
				local bb, bt = { a[1], a[2], a[3] }, { b[1], b[2], b[3] }
				bt[i] = lo[i]
				table.insert(boxes, { bb, bt })
			end
			if b[i] - hi[i] > 0.05 then
				local bb, bt = { a[1], a[2], a[3] }, { b[1], b[2], b[3] }
				bb[i] = hi[i]
				table.insert(boxes, { bb, bt })
			end
			a[i], b[i] = lo[i], hi[i]
		end
		local wasArchivable = p.Archivable
		p.Archivable = true
		local made = {}
		for _, bx in ipairs(boxes) do
			local q = p:Clone()
			if not q then break end
			for _, ch in ipairs(q:GetChildren()) do
				if ch:IsA("JointInstance") or ch:IsA("WeldConstraint") or ch:IsA("Script") or ch:IsA("LocalScript") then ch:Destroy() end
			end
			q.Anchored = true
			q.Size = Vector3.new(bx[2][1] - bx[1][1], bx[2][2] - bx[1][2], bx[2][3] - bx[1][3])
			q.CFrame = p.CFrame * CFrame.new((bx[1][1] + bx[2][1]) / 2, (bx[1][2] + bx[2][2]) / 2, (bx[1][3] + bx[2][3]) / 2)
			q:SetAttribute("RacNE2SplitFrom", p:GetFullName())
			table.insert(made, q)
		end
		p.Archivable = wasArchivable
		if #made ~= #boxes then
			for _, q in ipairs(made) do q:Destroy() end
			return nil, "clone failed"
		end
		local parent = p.Parent
		for _, q in ipairs(made) do q.Parent = parent end
		p.Parent = displacedStore
		displaced += 1
		return #made
	end

	-- SubtractAsync with a time limit (a late result is thrown away)
	local function csgSubtract(p, timeout)
		local cutter = Instance.new("Part")
		cutter.Name = "NE2Cutter"
		cutter.Anchored = true; cutter.CanCollide = false; cutter.CanTouch = false; cutter.CanQuery = false; cutter.Transparency = 1
		cutter.Size = cutSize; cutter.CFrame = cutCF
		cutter.Parent = workspace
		local st = { done = false, ok = false, r = nil }
		local t0 = os.clock()
		task.spawn(function()
			local ok, r = false, "no GeometryService"
			if GeometryService then
				ok, r = pcall(function()
					return GeometryService:SubtractAsync(p, { cutter }, {
						CollisionFidelity = Enum.CollisionFidelity.PreciseConvexDecomposition,
						SplitApart = false,
					})
				end)
				if ok then r = type(r) == "table" and r[1] or nil end
			end
			if not ok or not r then
				local e1 = r
				ok, r = pcall(function() return p:SubtractAsync({ cutter }, Enum.CollisionFidelity.PreciseConvexDecomposition) end)
				if not ok then r = tostring(e1) .. " | " .. tostring(r) end
			end
			if st.done then -- gave up already
				if ok and typeof(r) == "Instance" then r:Destroy() end
				return
			end
			st.done, st.ok, st.r = true, ok, r
		end)
		while not st.done and os.clock() - t0 < timeout do task.wait(0.05) end
		cutter:Destroy()
		if not st.done then
			st.done = true
			return nil, ("timeout %.0fs"):format(timeout)
		end
		if not st.ok or typeof(st.r) ~= "Instance" then return nil, tostring(st.r) end
		return st.r, ("%.2fs"):format(os.clock() - t0)
	end

	local function csgReplace(p)
		local res, info = csgSubtract(p, 8)
		if not res then return false, info end
		res.Name = p.Name
		res.Anchored = true
		if not p:IsA("MeshPart") then pcall(function() res.UsePartColor = true end) end
		res.Color = p.Color; res.Material = p.Material; res.Transparency = p.Transparency
		res.CanCollide = p.CanCollide; res.CanTouch = p.CanTouch; res.CanQuery = p.CanQuery
		res.CastShadow = p.CastShadow; res.CollisionGroup = p.CollisionGroup
		res:SetAttribute("RacNE2CutFrom", p:GetFullName())
		res.Parent = p.Parent
		p.Parent = displacedStore
		displaced += 1
		return true, info
	end

	-- wall probes for (b): rays from both rooms to walls away from the doorway
	local function probeWalls()
		local list = {
			{ Vector3.new(cx, y0 + 4, cz), Vector3.new(60, 0, 0) },
			{ Vector3.new(cx, y0 + 4, cz), Vector3.new(-60, 0, 0) },
			{ Vector3.new(cx, y0 + 4, cz), Vector3.new(0, 0, 80) },
			{ Vector3.new(cx + 8, y0 + 4, cz), Vector3.new(0, 0, -80) },
			{ Vector3.new(jcx, jy0 + 4, jcz), Vector3.new(40, 0, 0) },
			{ Vector3.new(jcx, jy0 + 4, jcz), Vector3.new(-40, 0, 0) },
			{ Vector3.new(jcx, jy0 + 4, jcz), Vector3.new(0, 0, -40) },
		}
		local out = {}
		for i, pr in ipairs(list) do
			local hit = cast(pr[1], pr[2])
			out[i] = hit and (hit.Position - pr[1]).Magnitude or -1
		end
		return out
	end

	local function bigMeshCut(p)
		if not TRY_BIG_MESH_CSG then return false, "TRY_BIG_MESH_CSG off" end
		local before = probeWalls()
		local res, info = csgSubtract(p, BIG_MESH_CSG_TIMEOUT)
		if not res then return false, info end
		res.Name = p.Name .. "_NE2Collision"
		res.Anchored = true; res.Transparency = 1; res.CastShadow = false
		res.CanCollide = true; res.CanQuery = true; res.CanTouch = p.CanTouch
		res.CollisionGroup = p.CollisionGroup
		res:SetAttribute("RacNE2CollisionFor", p:GetFullName())
		res.Parent = p.Parent
		local oldCollide = p.CanCollide
		p.CanCollide = false -- keeps rendering; its collision now comes from the copy with the gap
		local after = probeWalls()
		local bad = 0
		for i, b in ipairs(before) do
			local a = after[i]
			if b > 0 and (a < 0 or math.abs(a - b) > 0.6) then bad += 1 end
		end
		local hole = true
		for _, q in ipairs(overlapExact(cutCF, cutSize, true)) do if q == res then hole = false end end
		if bad > 0 or not hole then
			res:Destroy()
			p.CanCollide = oldCollide
			return false, ("verify failed: %d of %d wall probes moved, gap %s"):format(bad, #before, hole and "ok" or "missing")
		end
		p:SetAttribute("RacNE2CollisionMovedTo", res:GetFullName())
		return true, info .. (", %d wall probes unchanged"):format(#before)
	end

	local blockers = collectBlockers()
	for _, p in ipairs(blockers) do
		local who = ("%s (%s %.1fx%.1fx%.1f)"):format(p:GetFullName(), p.ClassName, p.Size.X, p.Size.Y, p.Size.Z)
		local foreign = not under(p, tour)
		if foreign and not CUT_OTHER_SCRIPTS_WALLS then
			p.CanCollide = false
			p.Parent = displacedStore
			displaced += 1
			note(who .. " -> another script's part: CanCollide false, moved to ServerStorage.RacNE2Displaced")
		elseif isBoxPart(p) then
			local n, why = boxSplit(p)
			if n then note(("%s -> a: split into %d pieces around the gap, original in ServerStorage.RacNE2Displaced"):format(who, n))
			else
				local ok, info = csgReplace(p)
				note(who .. (ok and (" -> a: SubtractAsync " .. info) or (" -> a failed: split " .. tostring(why) .. ", SubtractAsync " .. tostring(info))))
			end
		elseif p:IsA("MeshPart") and isBigMesh(p) then
			local ok, info = bigMeshCut(p)
			if ok then usedB = true end
			note(who .. (ok and (" -> b: collision copy with gap, " .. info) or (" -> b failed: " .. tostring(info))))
		else
			local ok, info = csgReplace(p)
			if ok and p:IsA("MeshPart") then usedB = true end
			note(who .. (ok and ((p:IsA("MeshPart") and " -> b: SubtractAsync " or " -> a: SubtractAsync ") .. info) or (" -> SubtractAsync failed: " .. tostring(info))))
		end
	end

	local left = collectBlockers()
	if #blockers == 0 then
		jayCutMethod, jayCutInfo = "a", "nothing collidable in the doorway volume (the wall had no collision there)"
	elseif #left == 0 then
		jayCutMethod, jayCutInfo = usedB and "b" or "a", ("%d wall part(s) cut"):format(#blockers)
	else
		jayCutMethod = "c"
		local names = {}
		for _, p in ipairs(left) do table.insert(names, p:GetFullName()) end
		jayCutInfo = "still solid: " .. table.concat(names, ", ")
		jayPortal = true
		jayMeshBlocked = true
	end

	-- is a visible surface still standing in the opening (a render-only building mesh)? then line it with black
	local function visualLeft()
		local vp = RaycastParams.new()
		vp.FilterType = Enum.RaycastFilterType.Exclude
		vp.RespectCanCollide = false
		for _, yy in ipairs({ 1.5, 3.5, 5.5 }) do
			for _, dirSign in ipairs({ -1, 1 }) do
				local ex = { root }
				for _, pl in ipairs(Players:GetPlayers()) do if pl.Character then table.insert(ex, pl.Character) end end
				local o = Vector3.new(jDoorX, cutBottom + yy, dirSign < 0 and wallNorthZ + 1.2 or wallSouthZ - 1.2)
				local dir = Vector3.new(0, 0, (dirSign < 0 and wallSouthZ - 1.2 or wallNorthZ + 1.2) - o.Z)
				for _ = 1, 8 do
					vp.FilterDescendantsInstances = ex
					local hit = workspace:Raycast(o, dir, vp)
					if not hit then break end
					if hit.Instance.Transparency >= 0.98 then table.insert(ex, hit.Instance) else return hit.Instance end
				end
			end
		end
		return nil
	end
	local vis = visualLeft()
	if vis or jayPortal then
		local m = Model(jayRoom, "JayReveal")
		local h = cutTop - math.max(y0, jy0) + 0.1
		local yc = math.max(y0, jy0) + h / 2
		local black = Color3.fromRGB(0, 0, 0)
		local a = P(m, "RevealOffice", Vector3.new(jDoorW, h, 0.05), CFrame.new(jDoorX, yc, wallNorthZ + 0.05), black, M.SmoothPlastic, false)
		local b = P(m, "RevealJay", Vector3.new(jDoorW, h, 0.05), CFrame.new(jDoorX, yc, wallSouthZ - 0.05), black, M.SmoothPlastic, false)
		for _, q in ipairs({ a, b }) do q.CastShadow = false; q.CanTouch = false; q.CanQuery = false end
		jayCutInfo ..= vis and (" | render-only surface left in the opening (" .. vis:GetFullName() .. "), lined black") or ""
	end

	if jayPortal then
		-- (c) exit slab on Jay's side plus the two crossing points
		local m = entryModel
		local w, h = jDoorW, slab.Size.Y + 0.08
		local exitZ = wallSouthZ - 0.24
		local ec = Vector3.new(jDoorX, jy0 + h / 2, exitZ)
		local exitClosed = CFrame.lookAt(ec, ec - Vector3.new(0, 0, 1))
		local exitSlab = P(m, "ExitSlab", Vector3.new(w - 0.15, h - 0.08, 0.3), exitClosed, C.Wood, M.Wood, false)
		passThrough(exitSlab, "RacNE2JayEntry")
		local exitHinge = CFrame.new(jDoorX - w / 2, ec.Y, exitZ)
		P(m, "ExitJamb", Vector3.new(0.3, h + 0.2, 0.5), CFrame.new(jDoorX - w / 2 - 0.15, jy0 + h / 2 + 0.1, wallSouthZ - 0.2), C.Beige, M.SmoothPlastic, false)
		P(m, "ExitJamb", Vector3.new(0.3, h + 0.2, 0.5), CFrame.new(jDoorX + w / 2 + 0.15, jy0 + h / 2 + 0.1, wallSouthZ - 0.2), C.Beige, M.SmoothPlastic, false)
		P(m, "ExitHeader", Vector3.new(w + 0.6, 0.3, 0.5), CFrame.new(jDoorX, jy0 + h + 0.15, wallSouthZ - 0.2), C.Beige, M.SmoothPlastic, false)
		local function crossing(name, z, action)
			local t = P(m, name, Vector3.new(w - 0.6, h - 0.6, 0.8), CFrame.new(jDoorX, jy0 + h / 2, z), C.Black, M.SmoothPlastic, false)
			t.Transparency = 1; t.CanTouch = true; t.CastShadow = false
			local pr = Instance.new("ProximityPrompt")
			pr.Name = "PortalPrompt"; pr.ActionText = action; pr.ObjectText = "J. Office 1124"
			pr.HoldDuration = 0; pr.MaxActivationDistance = 6; pr.RequiresLineOfSight = false; pr.Enabled = false
			pr.Parent = t
			return t, pr
		end
		local inT, inPr = crossing("PortalIn", wallNorthZ + 0.6, "Enter")
		local outT, outPr = crossing("PortalOut", wallSouthZ - 0.6, "Leave")
		local jaySpot = Vector3.new(jDoorX, jy0 + 3, wallSouthZ - 3)
		local officeSpot = Vector3.new(jDoorX, y0 + 3, wallNorthZ + 3)
		local last = {}
		local function send(player, to, dirZ)
			if not opened then return end
			local char = player.Character
			if not (char and char:FindFirstChild("HumanoidRootPart")) then return end
			local now = os.clock()
			if last[player] and now - last[player] < 1.2 then return end
			last[player] = now
			fadeEvent:FireClient(player, 0.3)
			task.wait(0.12)
			if char.Parent then char:PivotTo(CFrame.lookAt(to, to + Vector3.new(0, 0, dirZ))) end
		end
		inPr.Triggered:Connect(function(pl) send(pl, jaySpot, -1) end)
		outPr.Triggered:Connect(function(pl) send(pl, officeSpot, 1) end)
		inT.Touched:Connect(function(hit)
			local pl = Players:GetPlayerFromCharacter(hit.Parent)
			if pl then send(pl, jaySpot, -1) end
		end)
		outT.Touched:Connect(function(hit)
			local pl = Players:GetPlayerFromCharacter(hit.Parent)
			if pl then send(pl, officeSpot, 1) end
		end)
		Players.PlayerRemoving:Connect(function(pl) last[pl] = nil end)
		table.insert(onOpened, function()
			inPr.Enabled = true; outPr.Enabled = true
			local moved = exitSlab.CFrame * exitClosed:Inverse() -- static files: follow a slab moved in Studio
			exitHinge = moved * exitHinge; exitClosed = exitSlab.CFrame
			local off = exitHinge:ToObjectSpace(exitClosed)
			TweenService:Create(exitSlab, TweenInfo.new(1.4, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut), { CFrame = exitHinge * CFrame.Angles(0, math.rad(86), 0) * off }):Play()
		end)
		jayCutInfo ..= " | portal: Enter/Leave prompts + touch, 0.3 s fade; Jay's NPC can't path through (wall is solid)"
	end
	Static.dbg(("NE2|JAYCUT method=%s x %.1f..%.1f y %.1f..%.1f wall z %.2f..%.2f (thick %.2f) | %s"):format(
		jayCutMethod, jDoorX - jDoorW / 2, jDoorX + jDoorW / 2, cutBottom - 0.15, cutTop, wallSouthZ, wallNorthZ, wallThick, jayCutInfo))
end

refreshFilter()

---------------------------------------------------------------- doorway clearance check
Instance.section("clearance") -- static-file key block (RacNE2Static)
local function checkWalkway(label, cf, size, ignore)
	local bad = {}
	for _, p in ipairs(overlapExact(cf, size, false)) do
		if p.CanCollide and not (ignore and ignore(p)) then table.insert(bad, p) end
	end
	if #bad == 0 then
		Static.dbg(("NE2|CLEAR %s"):format(label))
	end
	for _, p in ipairs(bad) do
		Static.dbg(("NE2|BLOCKED %s %s (collide, group %s)"):format(label, p:GetFullName(), p.CollisionGroup))
	end
	return #bad
end
task.defer(function()
	task.wait(1)
	-- main entrance, 4 studs wide, floor to 6.5
	checkWalkway("officeEntrance", CFrame.new((entryX0 + entryX1) / 2, y0 + 3.4, entryZ2), Vector3.new(entryX1 - entryX0, 6.2, 4))
	-- the slot my first pass called the entrance
	checkWalkway("officeEntranceDetectedGap", CFrame.new(nb.minX - 1.5, y0 + 3.4, entryZ), Vector3.new(9, 6.2, math.max(entryW - 0.4, 1)))
	-- Jay's doorway while locked: his slab is the only thing allowed there
	checkWalkway("jayDoorwayLocked", CFrame.new(jDoorX, jy0 + 3.4, wallMidZ), Vector3.new(4, 6.2, wallThick + 3), function(p)
		return p == slab
	end)
	-- east aisle inside the office leading to Jay's office
	checkWalkway("eastAisle", CFrame.new(nb.minX + 6, y0 + 3.4, (nb.minZ + entryZ2) / 2), Vector3.new(4, 6.2, math.max(entryZ2 - nb.minZ - 6, 4)))
end)

-- after the code: the doorway must be clear (the slab has swung away and stopped colliding)
table.insert(onOpened, function()
	task.wait(1.6)
	if jayPortal then
		Static.dbg("NE2|PORTAL jayDoorway is open as a portal (the wall stays solid; Enter prompt or walk into the opening)")
	else
		checkWalkway("jayDoorway", CFrame.new(jDoorX, jy0 + 3.4, wallMidZ), Vector3.new(4, 6.2, wallThick + 3))
	end
end)


---------------------------------------------------------------- visible openings (Gabe 5:47-5:48 PM)
Instance.section("openings") -- static-file key block (RacNE2Static)
-- "The entrance to the office space doesn't actually have an entrance, it just has like a wall that you walk
-- through" and "the keypad door also is merged in a wall". Collision in both openings is gone, but something
-- visible can still stand in them. For each opening:
--   1. log every visible part in it (NE2|SEEIN ...), so the next log names what fills it;
--   2. visible Parts/Unions/small MeshParts that are not collidable are cut like the collision cut (box Parts are
--      split, others go through SubtractAsync); originals go to ServerStorage.RacNE2Displaced;
--   3. a huge building MeshPart: try a real visual cut with GeometryService:SubtractAsync. Keep it only if it
--      finishes within VISUAL_CSG_TIMEOUT and sight lines to the surrounding walls and floors are unchanged.
--      Swap it in under the same name and parent; the original goes to ServerStorage.RacNE2Displaced;
--   4. if the mesh can't be cut: a deep frame, dark reveal lining and casing hide the leftover surface from
--      anyone walking up, and the log says so.
local VISUAL_CSG_TIMEOUT = 8
local GeometryService2 = nil
pcall(function() GeometryService2 = game:GetService("GeometryService") end)

local function isCharacterPart(p)
	local m = p:FindFirstAncestorOfClass("Model")
	while m do
		if m:FindFirstChildOfClass("Humanoid") then return true end
		m = m:FindFirstAncestorOfClass("Model")
	end
	return false
end

-- visible (or collidable) parts really inside the box, our own builds excluded
local function partsInBox(cf, size, includeOurs)
	local probe = Instance.new("Part")
	probe.Name = "NE2Probe"
	probe.Anchored = true; probe.CanCollide = false; probe.CanTouch = false; probe.CanQuery = false; probe.Transparency = 1
	probe.Size = size; probe.CFrame = cf
	probe.Parent = workspace
	local op = OverlapParams.new()
	op.FilterType = Enum.RaycastFilterType.Exclude
	op.FilterDescendantsInstances = includeOurs and { probe } or { probe, root }
	op.RespectCanCollide = false
	local ok, res = pcall(function() return workspace:GetPartsInPart(probe, op) end)
	probe:Destroy()
	local out = {}
	if ok then
		for _, p in ipairs(res) do
			if p:IsA("BasePart") and not p:IsA("Terrain") and p.Transparency < 0.95 and not isCharacterPart(p) then
				table.insert(out, p)
			end
		end
	end
	return out
end

local function describePart(p)
	return ("%s (%s %.1fx%.1fx%.1f at %.1f,%.1f,%.1f collide=%s transp=%.2f)"):format(p:GetFullName(), p.ClassName,
		p.Size.X, p.Size.Y, p.Size.Z, p.Position.X, p.Position.Y, p.Position.Z, tostring(p.CanCollide), p.Transparency)
end

local function seeThrough(cf, size)
	local n = 0
	for _, p in ipairs(partsInBox(cf, size, false)) do
		n += 1
	end
	return n == 0
end

local function boxAligned(p)
	return p.CFrame.RightVector:Dot(Vector3.xAxis) > 0.9995 and p.CFrame.UpVector:Dot(Vector3.yAxis) > 0.9995
end

local function worldBox(p)
	local cf, h = p.CFrame, p.Size / 2
	local mn, mx = Vector3.new(math.huge, math.huge, math.huge), Vector3.new(-math.huge, -math.huge, -math.huge)
	for _, sx in ipairs({ -1, 1 }) do
		for _, sy in ipairs({ -1, 1 }) do
			for _, sz in ipairs({ -1, 1 }) do
				local w = cf:PointToWorldSpace(Vector3.new(h.X * sx, h.Y * sy, h.Z * sz))
				mn, mx = mn:Min(w), mx:Max(w)
			end
		end
	end
	return mn, mx
end

-- split an unrotated box Part around the cutter box (world aligned). Returns number of kept pieces.
local function splitAround(p, ccf, csize)
	local mn, mx = worldBox(p)
	local cmin, cmax = ccf.Position - csize / 2, ccf.Position + csize / 2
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
			if ch:IsA("JointInstance") or ch:IsA("WeldConstraint") then ch:Destroy() end
		end
		q.Anchored = true
		q.Size = Vector3.new(bx[2][1] - bx[1][1], bx[2][2] - bx[1][2], bx[2][3] - bx[1][3])
		q.CFrame = CFrame.new((bx[1][1] + bx[2][1]) / 2, (bx[1][2] + bx[2][2]) / 2, (bx[1][3] + bx[2][3]) / 2)
		q:SetAttribute("RacNE2SplitFrom", p:GetFullName())
		q.Parent = parent
	end
	p.Parent = displacedStore
	displaced += 1
	return #keep
end

local function subtractTimed(p, ccf, csize, timeout)
	if not GeometryService2 then return nil, "no GeometryService" end
	local cutter = Instance.new("Part")
	cutter.Name = "NE2Cutter"
	cutter.Anchored = true; cutter.CanCollide = false; cutter.CanTouch = false; cutter.CanQuery = false; cutter.Transparency = 1
	cutter.Size = csize; cutter.CFrame = ccf
	cutter.Parent = workspace
	local st = { done = false, ok = false, r = nil }
	local t0 = os.clock()
	task.spawn(function()
		local ok, r = pcall(function()
			return GeometryService2:SubtractAsync(p, { cutter }, {
				CollisionFidelity = Enum.CollisionFidelity.PreciseConvexDecomposition,
				SplitApart = false,
			})
		end)
		if ok and type(r) == "table" then r = r[1] end
		if st.done then
			if ok and typeof(r) == "Instance" then r:Destroy() end
			return
		end
		st.done, st.ok, st.r = true, ok, r
	end)
	while not st.done and os.clock() - t0 < timeout do task.wait(0.05) end
	cutter:Destroy()
	if not st.done then st.done = true; return nil, ("timeout %.0fs"):format(timeout) end
	if not st.ok or typeof(st.r) ~= "Instance" then return nil, tostring(st.r) end
	return st.r, ("%.2fs"):format(os.clock() - t0)
end

-- sight lines that must not change when a big mesh is cut: from both rooms to their walls, floors and ceilings,
-- plus from the hallway to the office's east wall beside the entrance
local function sightChecks()
	local vp = RaycastParams.new()
	vp.FilterType = Enum.RaycastFilterType.Exclude
	vp.RespectCanCollide = false
	local ex = { root }
	for _, pl in ipairs(Players:GetPlayers()) do if pl.Character then table.insert(ex, pl.Character) end end
	vp.FilterDescendantsInstances = ex
	local list = {
		{ Vector3.new(cx, y0 + 4, cz), Vector3.new(60, 0, 0) }, { Vector3.new(cx, y0 + 4, cz), Vector3.new(-60, 0, 0) },
		{ Vector3.new(cx, y0 + 4, cz), Vector3.new(0, 0, 80) }, { Vector3.new(cx + 8, y0 + 4, cz), Vector3.new(0, 0, -80) },
		{ Vector3.new(cx, y0 + 3, cz), Vector3.new(0, -8, 0) }, { Vector3.new(cx, y0 + 3, cz), Vector3.new(0, 14, 0) },
		{ Vector3.new(jcx, jy0 + 4, jcz), Vector3.new(40, 0, 0) }, { Vector3.new(jcx, jy0 + 4, jcz), Vector3.new(-40, 0, 0) },
		{ Vector3.new(jcx, jy0 + 4, jcz), Vector3.new(0, 0, -40) }, { Vector3.new(jcx, jy0 + 4, jcz), Vector3.new(0, 0, 40) },
		{ Vector3.new(jcx, jy0 + 3, jcz), Vector3.new(0, -8, 0) },
		{ Vector3.new(nb.minX - 8, y0 + 4, entryZ2 + 7), Vector3.new(14, 0, 0) },
		{ Vector3.new(nb.minX - 8, y0 + 4, entryZ2 - 7), Vector3.new(14, 0, 0) },
		{ Vector3.new(nb.minX + 3, y0 + 4, nb.minZ + 6), Vector3.new(-8, 0, 0) },
	}
	local out = {}
	for i, pr in ipairs(list) do
		local hit = workspace:Raycast(pr[1], pr[2], vp)
		out[i] = hit and (hit.Position - pr[1]).Magnitude or -1
	end
	return out
end

local function swapIn(p, res)
	res.Name = p.Name
	res.Anchored = true
	res.CanCollide = p.CanCollide; res.CanTouch = p.CanTouch; res.CanQuery = p.CanQuery
	res.CollisionGroup = p.CollisionGroup
	res:SetAttribute("RacNE2CutFrom", p:GetFullName())
	res.Parent = p.Parent
	p.Parent = displacedStore
	displaced += 1
end

-- returns method string for this opening: "cut", "already-open", or "dress"
local function openVisually(label, ccf, csize)
	local found = partsInBox(ccf, csize, false)
	if #found == 0 then
		Static.dbg(("NE2|SEEIN %s nothing visible in the opening"):format(label))
		return "already-open"
	end
	for _, p in ipairs(found) do
		Static.dbg(("NE2|SEEIN %s %s"):format(label, describePart(p)))
	end
	local bigLeft = {}
	for _, p in ipairs(found) do
		if p.Parent and not p:IsDescendantOf(root) then
			local big = isBigMesh(p)
			if not big and p:IsA("Part") and p.Shape == Enum.PartType.Block and boxAligned(p) and p.Archivable then
				local n = splitAround(p, ccf, csize)
				Static.dbg(("NE2|VISCUT %s %s -> split, %s piece(s) kept, original in ServerStorage.RacNE2Displaced"):format(label, p:GetFullName(), tostring(n)))
			elseif not big then
				local res, info = subtractTimed(p, ccf, csize, VISUAL_CSG_TIMEOUT)
				if res then
					res.Color = p.Color; res.Material = p.Material; res.Transparency = p.Transparency
					swapIn(p, res)
					Static.dbg(("NE2|VISCUT %s %s -> SubtractAsync %s"):format(label, p:GetFullName(), info))
				else
					Static.dbg(("NE2|VISCUT %s %s -> SubtractAsync failed: %s"):format(label, p:GetFullName(), tostring(info)))
				end
			else
				table.insert(bigLeft, p)
			end
		end
	end
	for _, p in ipairs(bigLeft) do
		local before = sightChecks()
		local res, info = subtractTimed(p, ccf, csize, VISUAL_CSG_TIMEOUT)
		if res then
			local oldParent = p.Parent
			res.Parent = oldParent -- so sight lines see it
			local oldQ = p.CanQuery
			p.CanQuery = false
			local after = sightChecks()
			local bad = 0
			for i, b in ipairs(before) do
				local a = after[i]
				if (b < 0) ~= (a < 0) or (b > 0 and math.abs(a - b) > 0.4) then bad += 1 end
			end
			local stillThere = false
			for _, q in ipairs(partsInBox(ccf, csize, false)) do if q == res or q == p then stillThere = true end end
			p.CanQuery = oldQ
			if bad == 0 and not stillThere then
				res.Parent = nil
				swapIn(p, res)
				Static.dbg(("NE2|VISCUT %s %s -> big mesh visually cut (%s), %d sight lines unchanged"):format(label, p:GetFullName(), info, #before))
			else
				res:Destroy()
				Static.dbg(("NE2|VISCUT %s %s -> big mesh cut rejected: %d of %d sight lines changed, opening %s"):format(label, p:GetFullName(), bad, #before, stillThere and "still filled" or "clear"))
			end
		else
			Static.dbg(("NE2|VISCUT %s %s -> big mesh cut failed: %s"):format(label, p:GetFullName(), tostring(info)))
		end
	end
	local left = partsInBox(ccf, csize, false)
	if #left == 0 then
		Static.dbg(("NE2|VISCUT %s opening is now visibly open"):format(label))
		return "cut"
	end
	for _, p in ipairs(left) do
		Static.dbg(("NE2|VISCUT %s still visible: %s"):format(label, describePart(p)))
	end
	return "dress"
end


-- where the visible surfaces of a wall along X are: rays from both sides through the opening's neighbours
local function faceX(z, y, fromX, dirX, fallback)
	local vp = RaycastParams.new()
	vp.FilterType = Enum.RaycastFilterType.Exclude
	vp.RespectCanCollide = false
	vp.FilterDescendantsInstances = { root }
	local hit = workspace:Raycast(Vector3.new(fromX, y, z), Vector3.new(dirX, 0, 0), vp)
	if hit and math.abs(hit.Position.X - nb.minX) < 3.5 then return hit.Position.X end
	return fallback
end

---------------------------------------------------------------- office entrance: brute-force find, carve, frame, verify
Instance.section("entry") -- static-file key block (RacNE2Static)
-- 6:13 PM rewrite. Raycasts and GetPartBoundsInBox skip CanQuery=false parts, so the old "nothing visible" checks could
-- not see a render-only wall. Now: every BasePart in workspace is tested against the entrance box with an exact
-- oriented-box (separating axis) test, CanQuery/CanCollide ignored. Box Parts are exact, so they are split. Meshes and
-- unions are only boxes here, so their real geometry is probed with rays after CanQuery is switched on for that one
-- part (and switched back), and the ones that really fill the opening are carved with GeometryService:SubtractAsync.
counterKey = "office"
local entryMethod = "?"
local verifyOurs = nil
local jayClientCut = {} -- building MeshParts the clients cut at Jay's doorway
;(function() -- ne2-registers fix: own register frame (was a do block); body unchanged
	-- 7:12 PM (Gabe: "cut holes in the walls for the entrance"): the whole depth from the hallway (x 112) through the
	-- office's west wall (x 122) is cut, every layer, not just the wall face.
	local LOG_BOX = { x0 = 112.0, x1 = 122.0, y0 = 0.0, y1 = 8.0, z0 = -71.3, z1 = -66.9 }
	local OPEN_W, OPEN_H = 4.2, 7.4
	local X0, X1 = 112.0, 122.0
	local MESH_CSG_TIMEOUT = 20
	local clientCut = {} -- building MeshParts the clients cut with EditableMesh (filled before step 2)

	local function aabbCF(x0, x1, ya, yb, z0, z1)
		return CFrame.new((x0 + x1) / 2, (ya + yb) / 2, (z0 + z1) / 2), Vector3.new(x1 - x0, yb - ya, z1 - z0)
	end

	-- separating-axis test: oriented part box vs world-aligned box (15 axes)
	local function obbOverlap(p, ccf, csize)
		local A = { Vector3.xAxis, Vector3.yAxis, Vector3.zAxis }
		local hav = { csize.X / 2, csize.Y / 2, csize.Z / 2 }
		local cf = p.CFrame
		local B = { cf.XVector, cf.YVector, cf.ZVector }
		local hbv = { p.Size.X / 2, p.Size.Y / 2, p.Size.Z / 2 }
		local T = cf.Position - ccf.Position
		local axes = { A[1], A[2], A[3], B[1], B[2], B[3] }
		for i = 1, 3 do
			for j = 1, 3 do
				local c = A[i]:Cross(B[j])
				if c.Magnitude > 1e-4 then table.insert(axes, c.Unit) end
			end
		end
		for _, L in ipairs(axes) do
			local ra, rb = 0, 0
			for i = 1, 3 do
				ra += hav[i] * math.abs(A[i]:Dot(L))
				rb += hbv[i] * math.abs(B[i]:Dot(L))
			end
			if math.abs(T:Dot(L)) > ra + rb + 1e-3 then return false end
		end
		return true
	end

	local function meshIdOf(p)
		if p:IsA("MeshPart") then return p.MeshId end
		local sm = p:FindFirstChildWhichIsA("DataModelMesh")
		if sm and sm:IsA("SpecialMesh") then return "special:" .. sm.MeshId end
		if p:IsA("PartOperation") then return "union" end
		return "-"
	end

	local function isPlainBox(p)
		return p.ClassName == "Part" and p.Shape == Enum.PartType.Block and not p:FindFirstChildWhichIsA("DataModelMesh")
	end

	-- rays through the opening that only see part p (CanQuery switched on for the probe). Each ray walks on past hits
	-- outside the X window so geometry of the same part elsewhere does not hide the wall.
	local function rayHits(p, zc)
		local oldQ = p.CanQuery
		pcall(function() p.CanQuery = true end)
		local rp = RaycastParams.new()
		rp.FilterType = Enum.RaycastFilterType.Include
		rp.FilterDescendantsInstances = { p }
		rp.RespectCanCollide = false
		local n, hallX, officeX = 0, nil, nil
		for _, yy in ipairs({ 0.6, 2.0, 3.5, 5.0, 6.5, OPEN_H - 0.3 }) do
			for _, dz in ipairs({ -(OPEN_W / 2 - 0.15), -1.0, 0, 1.0, OPEN_W / 2 - 0.15 }) do
				for _, dir in ipairs({ 1, -1 }) do
					local x = dir == 1 and (X0 - 4) or (X1 + 4)
					for _ = 1, 8 do
						local remain = dir == 1 and (X1 + 0.05 - x) or (x - (X0 - 0.05))
						if remain <= 0 then break end
						local h = workspace:Raycast(Vector3.new(x, y0 + yy, zc + dz), Vector3.new(dir * remain, 0, 0), rp)
						if not h then break end
						local hx = h.Position.X
						if hx >= X0 - 0.01 and hx <= X1 + 0.01 then
							n += 1
							if dir == 1 then hallX = math.min(hallX or math.huge, hx) else officeX = math.max(officeX or -math.huge, hx) end
							break
						end
						x = hx + dir * 0.05
					end
				end
			end
		end
		pcall(function() p.CanQuery = oldQ end)
		return n, hallX, officeX
	end

	local function loggable(p)
		if not p:IsA("BasePart") or p:IsA("Terrain") then return false end
		return not isCharacterPart(p)
	end

	local function eligible(p)
		if not p:IsA("BasePart") or p:IsA("Terrain") then return false end
		if p:IsDescendantOf(root) or isCharacterPart(p) then return false end
		return true
	end


	-- 6:21 PM: the visible wall across the entrance was OUR OWN Office.WallFinish / WallBase on minX (the liner loop
	-- only skipped Jay's doorway on minZ). Cut our own liners, bases and anything else of ours out of the real
	-- entrance here. entryZ2 is only known this late, so this runs as a late split instead of in the liner loop.
	local EZ_HALF = 2.1 + 0.3 + 0.1 -- half opening + trim + 0.1 margin
	local function axisAligned(p)
		for _, v in ipairs({ p.CFrame.RightVector, p.CFrame.UpVector, p.CFrame.LookVector }) do
			if math.max(math.abs(v.X), math.abs(v.Y), math.abs(v.Z)) < 0.9995 then return false end
		end
		return true
	end
	local function intended(p)
		local ew = office:FindFirstChild("OfficeEntryWay")
		if ew and p:IsDescendantOf(ew) then return true end
		if p.Name == "EntryLane" or p:FindFirstChildWhichIsA("PathfindingModifier") then return true end
		if p.Transparency >= 0.95 then return true end
		return false
	end
	local function oursIn(cf, size)
		local out = {}
		for _, d in ipairs(root:GetDescendants()) do
			if d:IsA("BasePart") and not intended(d) and obbOverlap(d, cf, size) then table.insert(out, d) end
		end
		return out
	end
	do
		local ez = entryZ2
		local ocf, osize = aabbCF(112.0, nb.minX + 4, y0 - 0.2, y0 + OPEN_H, ez - EZ_HALF, ez + EZ_HALF)
		local found = oursIn(ocf, osize)
		for _, p in ipairs(found) do
			local mn, mx = worldBox(p)
			local desc = describePart(p)
			if p.Name == "Carpet" then
				Static.dbg(("NE2|OURPART officeEntrance %s -> floor, left"):format(desc))
			elseif isPlainBox(p) and axisAligned(p) then
				local n = splitAround(p, ocf, osize)
				Static.dbg(("NE2|OURCUT officeEntrance %s z %.2f..%.2f -> split, %s piece(s) kept, original displaced"):format(desc, mn.Z, mx.Z, tostring(n)))
			else
				p.Parent = displacedStore
				displaced += 1
				Static.dbg(("NE2|OURCUT officeEntrance %s -> displaced (not a box)"):format(desc))
			end
		end
		Static.dbg(("NE2|OURPART officeEntrance %d of our own part(s) were in the entrance at z %.2f..%.2f"):format(#found, ez - EZ_HALF, ez + EZ_HALF))
		-- what the minX wall scan really hits at x 119.4..121.8 across the entrance span
		local scf, ssize = aabbCF(119.4, 121.8, y0 + 0.1, y0 + 8, ez - 2.6, ez + 2.6)
		local n = 0
		for _, d in ipairs(workspace:GetDescendants()) do
			if d:IsA("BasePart") and not d:IsA("Terrain") and not isCharacterPart(d) and d.Name ~= "NE2Cutter" and obbOverlap(d, scf, ssize) then
				n += 1
				local mn, mx = worldBox(d)
				Static.dbg(("NE2|MINXSCAN %s %s collide %s query %s transp %.2f ours %s x %.2f..%.2f z %.2f..%.2f"):format(d:GetFullName(), d.ClassName,
					tostring(d.CanCollide), tostring(d.CanQuery), d.Transparency, tostring(d:IsDescendantOf(root)), mn.X, mx.X, mn.Z, mx.Z))
			end
		end
		Static.dbg(("NE2|MINXSCAN total %d part(s) in x 119.4..121.8, z %.2f..%.2f"):format(n, ez - 2.6, ez + 2.6))
	end

	-- 1) brute-force log of everything whose box touches the entrance box
	local lcf, lsize = aabbCF(LOG_BOX.x0, LOG_BOX.x1, y0 + LOG_BOX.y0, y0 + LOG_BOX.y1, LOG_BOX.z0, LOG_BOX.z1)
	local touching = {}
	for _, d in ipairs(workspace:GetDescendants()) do
		if loggable(d) and obbOverlap(d, lcf, lsize) then
			if not d:IsDescendantOf(root) then table.insert(touching, d) end
			Static.dbg(("NE2|ENTRYALL %s %s size %.2f,%.2f,%.2f pos %.2f,%.2f,%.2f transp %.2f collide %s query %s mesh %s"):format(
				d:GetFullName(), d.ClassName, d.Size.X, d.Size.Y, d.Size.Z, d.Position.X, d.Position.Y, d.Position.Z,
				d.Transparency, tostring(d.CanCollide), tostring(d.CanQuery), meshIdOf(d)))
		end
	end
	Static.dbg(("NE2|ENTRYALL total %d part(s) touch x %.1f..%.1f y %.1f..%.1f z %.1f..%.1f"):format(#touching, LOG_BOX.x0, LOG_BOX.x1,
		y0 + LOG_BOX.y0, y0 + LOG_BOX.y1, LOG_BOX.z0, LOG_BOX.z1))

	-- what still fills a doorway centred on zc: exact for box Parts, ray-probed for everything else
	local function blockersAt(zc, shrink)
		local s = shrink or 0
		local vcf, vsize = aabbCF(X0, X1, y0 + 0.3, y0 + OPEN_H - 0.1, zc - OPEN_W / 2 + s, zc + OPEN_W / 2 - s)
		local boxes, others = {}, {}
		-- fresh brute-force pass every time, so CSG results swapped in since the first pass are checked too
		local fresh = {}
		for _, d in ipairs(workspace:GetDescendants()) do
			if eligible(d) and d.Name ~= "NE2Cutter" and d.Name ~= "NE2Probe" and obbOverlap(d, lcf, lsize) then table.insert(fresh, d) end
		end
		for _, d in ipairs(fresh) do
			if d.Parent and d:IsDescendantOf(workspace) and not clientCut[d] and (d.Transparency < 0.95 or d.CanCollide) then
				if isPlainBox(d) then
					if obbOverlap(d, vcf, vsize) then table.insert(boxes, d) end
				elseif obbOverlap(d, vcf, vsize) then
					local n, hx, ox = rayHits(d, zc)
					if n > 0 then
						table.insert(others, { p = d, n = n, hallX = hx, officeX = ox })
					else
						-- blind spot: a ray that starts inside a mesh's collision hull never hits it. A wall-height mesh whose
						-- box contains the ray origins can still render the wall, so it is carved anyway (n = -1).
						local mn, mx = worldBox(d)
						local wallHeight = mn.Y < y0 + 1 and mx.Y > y0 + 5
						local originsInside = mn.X < X0 - 4 and mx.X > X1 + 4 and mn.Z < zc - OPEN_W / 2 and mx.Z > zc + OPEN_W / 2
						if wallHeight and (originsInside or math.max(d.Size.X, d.Size.Y, d.Size.Z) > 30) then
							table.insert(others, { p = d, n = -1 })
						end
					end
				end
			end
		end
		return boxes, others
	end

	local function copyLook(p, res)
		res.Name = p.Name
		res.Anchored = true
		res.CanCollide = p.CanCollide
		res.CanTouch = p.CanTouch
		res.CastShadow = p.CastShadow
		res.CollisionGroup = p.CollisionGroup
		res.Transparency = p.Transparency
		res.Reflectance = p.Reflectance
		pcall(function() res.CanQuery = p.CanQuery end)
		if not p:IsA("MeshPart") then
			pcall(function() res.UsePartColor = true end)
			res.Color = p.Color
			res.Material = p.Material
		end
		for _, ch in ipairs(p:GetChildren()) do
			if ch:IsA("SurfaceAppearance") or ch:IsA("Decal") or ch:IsA("Texture") then
				pcall(function() ch:Clone().Parent = res end)
			end
		end
		for k, v in pairs(p:GetAttributes()) do pcall(function() res:SetAttribute(k, v) end) end
		res:SetAttribute("RacNE2CutFrom", p:GetFullName())
	end

	-- carve one non-box part with CSG; keep it only if its bounds barely moved and the probe proves the hole
	local function csgCarve(o, zc, ccf, csize)
		local p = o.p
		local before = { n = o.n, side1 = rayHits(p, zc + OPEN_W / 2 + 1.5), side2 = rayHits(p, zc - OPEN_W / 2 - 1.5) }
		local res, why = subtractTimed(p, ccf, csize, MESH_CSG_TIMEOUT)
		if not res then return false, "SubtractAsync failed: " .. tostring(why) end
		local dS, dP = res.Size - p.Size, res.Position - p.Position
		local tolS = Vector3.new(math.max(1, p.Size.X * 0.02), math.max(1, p.Size.Y * 0.02), math.max(1, p.Size.Z * 0.02))
		if math.abs(dS.X) > tolS.X or math.abs(dS.Y) > tolS.Y or math.abs(dS.Z) > tolS.Z or dP.Magnitude > 1 then
			res:Destroy()
			return false, ("bounds changed (size d %.2f,%.2f,%.2f pos d %.2f)"):format(dS.X, dS.Y, dS.Z, dP.Magnitude)
		end
		copyLook(p, res)
		res.Parent = p.Parent
		local after = rayHits(res, zc)
		local s1, s2 = rayHits(res, zc + OPEN_W / 2 + 1.5), rayHits(res, zc - OPEN_W / 2 - 1.5)
		if after > 0 or s1 < before.side1 - 3 or s2 < before.side2 - 3 then
			res:Destroy()
			return false, ("probe after cut: %d hits in opening, beside %d/%d (was %d/%d)"):format(after, s1, s2, before.side1, before.side2)
		end
		p.Parent = displacedStore
		displaced += 1
		return true, ("%s, bounds kept, beside %d/%d (was %d/%d)"):format(tostring(why), s1, s2, before.side1, before.side2)
	end

	-- 2) choose where the opening goes: the real entrance first, then a few studs south / north, only where every
	--    non-box blocker can be carved cleanly. Box Parts are split only after all meshes at that spot succeeded,
	--    so a failed spot never leaves a walk-through hole behind a visible wall.
	-- 7:24 PM: the wall Gabe sees is the building MeshParts themselves (s0/s2, s1/s5 at Jay's). CSG can't cut them
	-- (non-manifold, error -33). An EditableMesh edit made on the server does not replicate, so each CLIENT cuts the
	-- triangles out (RacNorthEast2MeshCut, RunContext Client). The server picks the targets, measures the wall faces
	-- and publishes the cut boxes in ReplicatedStorage.RacNE2MeshCut. Nothing on the server's copy is changed.
	local tourModel = workspace:FindFirstChild("RAC_Tour")
	local function meshTargets(mn, mx)
		local out = {}
		if not tourModel then return out end
		for _, d in ipairs(tourModel:GetDescendants()) do
			if d:IsA("MeshPart") and not d:IsDescendantOf(root) then
				local a, b = worldBox(d)
				if a.X < mx.X and b.X > mn.X and a.Y < mx.Y and b.Y > mn.Y and a.Z < mx.Z and b.Z > mn.Z then table.insert(out, d) end
			end
		end
		return out
	end
	local function meshFace(targets, o, dir, pick)
		local oldQ = {}
		for _, d in ipairs(targets) do oldQ[d] = d.CanQuery; pcall(function() d.CanQuery = true end) end
		local rp = RaycastParams.new()
		rp.FilterType = Enum.RaycastFilterType.Include
		rp.FilterDescendantsInstances = targets
		rp.RespectCanCollide = false
		local h = (#targets > 0) and workspace:Raycast(o, dir, rp) or nil
		for _, d in ipairs(targets) do pcall(function() d.CanQuery = oldQ[d] end) end
		return h and h.Position or nil
	end
	local meshCutBoxes = {}
	do
		local ez = entryZ2
		local wide = meshTargets(Vector3.new(110, y0 + 0.05, ez - OPEN_W / 2 - 0.3), Vector3.new(123, y0 + OPEN_H + 0.3, ez + OPEN_W / 2 + 0.3))
		local hf, of = math.huge, -math.huge
		for _, yy in ipairs({ 1.5, 3.5, 6.0 }) do
			local a = meshFace(wide, Vector3.new(109, y0 + yy, ez), Vector3.new(14, 0, 0))
			if a and a.X > 112.5 and a.X < 120.5 then hf = math.min(hf, a.X) end
			local b = meshFace(wide, Vector3.new(124.5, y0 + yy, ez), Vector3.new(-12, 0, 0))
			if b and b.X > 117 and b.X < 123 then of = math.max(of, b.X) end
		end
		local hallFace = hf < math.huge and hf or 115.3
		local officeFace = of > -math.huge and of or nb.minX
		local mn = Vector3.new(math.min(114.0, hallFace - 0.6), y0 + 0.04, ez - OPEN_W / 2 - 0.25)
		local mx = Vector3.new(math.max(122.0, officeFace + 0.6), y0 + OPEN_H + 0.25, ez + OPEN_W / 2 + 0.25)
		local t = meshTargets(mn, mx)
		for _, d in ipairs(t) do clientCut[d] = true end
		meshCutBoxes.office = { mn = mn, mx = mx, targets = t, hallFace = hallFace, officeFace = officeFace, measured = hf < math.huge }
		local names = {}
		for _, d in ipairs(t) do table.insert(names, d.Name) end
		Static.dbg(("NE2|MESHCUT-SPEC officeEntrance box x %.2f..%.2f y %.2f..%.2f z %.2f..%.2f, building wall faces x %.2f%s (hall) .. %.2f%s (office), %d mesh target(s): %s"):format(
			mn.X, mx.X, mn.Y, mx.Y, mn.Z, mx.Z, hallFace, hf < math.huge and "" or " (fallback)", officeFace, of > -math.huge and "" or " (fallback)", #t, table.concat(names, ", ")))
	end
	do
		local h = math.min(JAY_DOOR_H, jCeilY - jy0 - 0.4, ceilY - y0 - 0.4)
		local x0, x1 = jDoorX - jDoorW / 2 - 0.25, jDoorX + jDoorW / 2 + 0.25
		local wide = meshTargets(Vector3.new(x0, jy0 + 0.05, wallSouthZ - 3), Vector3.new(x1, jy0 + h + 0.3, wallNorthZ + 3))
		local jf, of = math.huge, -math.huge
		for _, yy in ipairs({ 1.5, 3.5, 6.0 }) do
			local a = meshFace(wide, Vector3.new(jDoorX, jy0 + yy, wallSouthZ - 4), Vector3.new(0, 0, 4 + (wallNorthZ - wallSouthZ) / 2))
			if a and a.Z > wallSouthZ - 3 then jf = math.min(jf, a.Z) end
			local b = meshFace(wide, Vector3.new(jDoorX, jy0 + yy, wallNorthZ + 4), Vector3.new(0, 0, -(4 + (wallNorthZ - wallSouthZ) / 2)))
			if b and b.Z < wallNorthZ + 3 then of = math.max(of, b.Z) end
		end
		local jayFace = math.min(jf < math.huge and jf or wallSouthZ, wallSouthZ)
		local offFace = math.max(of > -math.huge and of or wallNorthZ, wallNorthZ)
		local mn = Vector3.new(x0, jy0 + 0.04, math.max(jayFace - 0.3, wallSouthZ - 2.8))
		local mx = Vector3.new(x1, jy0 + h + 0.25, math.min(offFace + 0.3, wallNorthZ + 2.0))
		local t = meshTargets(mn, mx)
		for _, d in ipairs(t) do clientCut[d] = true; jayClientCut[d] = true end
		meshCutBoxes.jay = { mn = mn, mx = mx, targets = t, jayFace = jayFace, offFace = offFace, h = h }
		local names = {}
		for _, d in ipairs(t) do table.insert(names, d.Name) end
		Static.dbg(("NE2|MESHCUT-SPEC jayDoorway box x %.2f..%.2f y %.2f..%.2f z %.2f..%.2f, building faces z %.2f%s (Jay side) .. %.2f%s (office side), %d mesh target(s): %s"):format(
			mn.X, mx.X, mn.Y, mx.Y, mn.Z, mx.Z, jayFace, jf < math.huge and "" or " (fallback)", offFace, of > -math.huge and "" or " (fallback)", #t, table.concat(names, ", ")))
	end

	local ez0 = entryZ2
	local chosen, hallX, officeX = nil, nil, nil
	local report = {}
	local tStart = os.clock()
	local _, preOthers = blockersAt(ez0)
	-- 7:12 PM: the hole goes at the real entrance only; a mesh that can't be carved is reported, the rest is still cut
	local spots = { ez0 }
	if #preOthers == 0 then
		Static.dbg("NE2|ENTRYBLOCK none: no other foreign mesh/union fills the entrance (the building meshes are cut on each client), CSG skipped")
	end
	for _, zc in ipairs(spots) do
		if os.clock() - tStart > 90 then
			Static.dbg(("NE2|ENTRYMOVE gave up after %.0fs of CSG attempts"):format(os.clock() - tStart))
			break
		end
		local ccf, csize = aabbCF(X0, X1, y0 - 0.05, y0 + OPEN_H, zc - OPEN_W / 2, zc + OPEN_W / 2)
		local boxes, others = blockersAt(zc)
		local okAll = true
		for _, o in ipairs(others) do
			Static.dbg(("NE2|ENTRYBLOCK z %.1f %s %s rayhits %d faces %s..%s"):format(zc, o.p:GetFullName(), o.p.ClassName, o.n,
				o.hallX and ("%.2f"):format(o.hallX) or "?", o.officeX and ("%.2f"):format(o.officeX) or "?"))
			hallX = o.hallX and math.min(hallX or math.huge, o.hallX) or hallX
			officeX = o.officeX and math.max(officeX or -math.huge, o.officeX) or officeX
		end
		for _, o in ipairs(others) do
			local ok, why = csgCarve(o, zc, ccf, csize)
			Static.dbg(("NE2|ENTRYCSG z %.1f %s -> %s (%s)"):format(zc, o.p:GetFullName(), ok and "carved" or "FAILED", why))
			table.insert(report, ("%s %s"):format(o.p.Name, ok and "carved" or "failed"))
			if not ok then
				local s = o.p.Size
				Static.dbg(("NE2|ENTRYBIG %s %s size %.2fx%.2fx%.2f could not be carved (%s); if it renders the wall, the wall stays visible here"):format(o.p:GetFullName(), o.p.ClassName, s.X, s.Y, s.Z, tostring(why)))
			end
		end
		if okAll then
			for _, p in ipairs(boxes) do
				local mn, mx = worldBox(p)
				hallX = math.min(hallX or math.huge, mn.X)
				officeX = math.max(officeX or -math.huge, mx.X)
				local desc = describePart(p)
				local n
				if boxAligned(p) then
					n = splitAround(p, ccf, csize)
					Static.dbg(("NE2|ENTRYSPLIT z %.1f %s -> %s"):format(zc, desc, n and (n .. " piece(s) kept, original displaced") or "no overlap"))
				else
					local ok, why = csgCarve({ p = p, n = 1 }, zc, ccf, csize)
					Static.dbg(("NE2|ENTRYCSG z %.1f %s -> %s (%s)"):format(zc, desc, ok and "carved" or "FAILED", why))
				end
			end
			chosen = zc
			entryMethod = (#others + #boxes == 0) and "nothing-to-cut" or ("%d mesh/union carved, %d box split"):format(#others, #boxes)
			break
		else
			Static.dbg(("NE2|ENTRYMOVE z %.1f cannot be opened cleanly, trying the next spot"):format(zc))
			hallX, officeX = nil, nil
		end
	end

	-- 3) self-check, brute force again
	local zc = chosen or ez0
	if chosen and chosen ~= ez0 then
		Static.dbg(("NE2|ENTRYMOVE office entrance moved from z %.1f to z %.1f (the wall at the real spot could not be carved)"):format(ez0, chosen))
		entryZ2 = chosen
	end
	local vb, vo = blockersAt(zc, 0.05)
	local still = {}
	for _, p in ipairs(vb) do table.insert(still, p:GetFullName()) end
	for _, o in ipairs(vo) do table.insert(still, o.p:GetFullName() .. "(" .. o.n .. " ray hits)") end
	local ez = zc
	verifyOurs = function()
		local vcf, vsize = aabbCF(X0, X1, y0 + 0.3, y0 + OPEN_H - 0.1, ez - OPEN_W / 2 + 0.05, ez + OPEN_W / 2 - 0.05)
		local out = {}
		for _, p in ipairs(oursIn(vcf, vsize)) do
			if p.Name ~= "Carpet" then table.insert(out, p:GetFullName()) end
		end
		return out
	end

	-- 4) frame on the wall faces actually found (the carved parts' surfaces), else the earlier measured faces
	local xHall = hallX or 119.69
	local xIn = officeX or 120.89
	if xIn - xHall < 0.2 or xIn - xHall > 3.4 then xHall, xIn = 119.69, 120.89 end
	Static.dbg(("NE2|ENTRYFACES wall faces x %.2f (hall) .. %.2f (office)%s"):format(xHall, xIn, hallX and "" or " (fallback, no carved part gave faces)"))

	local m = Model(office, "OfficeEntryWay")
	local ow, oh = OPEN_W, OPEN_H
	local jambT, trimD = 0.3, 0.08
	local zN, zS = ez + ow / 2 + jambT / 2, ez - ow / 2 - jambT / 2
	for _, fx in ipairs({ xHall - trimD / 2 - 0.01, xIn + trimD / 2 + 0.01 }) do
		local j1 = P(m, "Jamb", Vector3.new(trimD, oh + 0.15, jambT), CFrame.new(fx, y0 + (oh + 0.15) / 2, zN), C.Beige, M.SmoothPlastic, false)
		local j2 = P(m, "Jamb", Vector3.new(trimD, oh + 0.15, jambT), CFrame.new(fx, y0 + (oh + 0.15) / 2, zS), C.Beige, M.SmoothPlastic, false)
		P(m, "Header", Vector3.new(trimD, 0.3, ow + 2 * jambT), CFrame.new(fx, y0 + oh + 0.15, ez), C.Beige, M.SmoothPlastic, false)
		passThrough(j1, "RacNE2OfficeEntry"); passThrough(j2, "RacNE2OfficeEntry")
	end
	-- liners on the cut edges inside the wall thickness, so the hole reads as a finished opening
	local depth = xIn - xHall
	P(m, "Liner", Vector3.new(depth, oh, 0.04), CFrame.new((xHall + xIn) / 2, y0 + oh / 2, ez + ow / 2 - 0.02), C.Beige, M.SmoothPlastic, false)
	P(m, "Liner", Vector3.new(depth, oh, 0.04), CFrame.new((xHall + xIn) / 2, y0 + oh / 2, ez - ow / 2 + 0.02), C.Beige, M.SmoothPlastic, false)
	P(m, "Liner", Vector3.new(depth, 0.04, ow), CFrame.new((xHall + xIn) / 2, y0 + oh - 0.02, ez), C.Beige, M.SmoothPlastic, false)
	P(m, "Threshold", Vector3.new(depth + 0.1, 0.02, ow), CFrame.new((xHall + xIn) / 2, y0 + 0.01, ez), Color3.fromRGB(30, 28, 26), M.Slate, false) -- zfight Dec 23 2026: was 0.04 tall at +0.02 (top 0.04, level with the SouthWindow FloorDress top); now Y 0..0.02
	local ceilRoom = math.min(ceilY, y0 + 8.5)
	local top = math.min(y0 + oh + 0.75, ceilRoom - 0.45)
	local s1 = P(m, "EntrySign", Vector3.new(0.06, 0.7, 4.2), CFrame.new(xHall - 0.04, top, ez), C.Green, M.SmoothPlastic, false)
	text(gui(s1, Enum.NormalId.Left, 60), "ATHLETICS OFFICE", C.Gold, Enum.Font.GothamBold)
	local s2 = P(m, "EntrySign", Vector3.new(0.06, 0.7, 4.2), CFrame.new(xIn + 0.04, top, ez), C.Green, M.SmoothPlastic, false)
	text(gui(s2, Enum.NormalId.Right, 60), "ATHLETICS OFFICE", C.Gold, Enum.Font.GothamBold)
	local pm = P(m, "EntryLane", Vector3.new(X1 - X0 + 4, 6, ow - 0.2), CFrame.new((X0 + X1) / 2, y0 + 3, ez), C.Black, M.SmoothPlastic, false)
	pm.Transparency = 1; pm.CanQuery = false
	passThrough(pm, "RacNE2OfficeEntry")

	-- 7:24/7:25 PM: the opening through the building mesh, lined so it reads as a doorway (no lights, building grey),
	-- with a working panel that swings into the passage, then the cut boxes are published for the clients.
	do
		local mc = meshCutBoxes.office
		local hallFace = mc.hallFace
		local passX0, passX1 = hallFace - 0.02, math.max(xIn, mc.officeFace)
		local grey = Color3.fromRGB(163, 162, 165)
		for _, sgn in ipairs({ -1, 1 }) do
			local zc2 = ez + sgn * (ow / 2 + 0.15)
			local r = P(m, "RevealSide", Vector3.new(passX1 - passX0, oh + 0.26, 0.26), CFrame.new((passX0 + passX1) / 2, y0 + (oh + 0.26) / 2, zc2), grey, M.SmoothPlastic, false)
			r.CastShadow = true
			-- casing on the hallway face, where the hole really starts
			local j = P(m, "Jamb", Vector3.new(trimD, oh + 0.15, jambT), CFrame.new(hallFace - trimD / 2 - 0.02, y0 + (oh + 0.15) / 2, ez + sgn * (ow / 2 + jambT / 2)), C.Beige, M.SmoothPlastic, false)
			passThrough(j, "RacNE2OfficeEntry")
		end
		P(m, "RevealHead", Vector3.new(passX1 - passX0, 0.26, ow + 0.56), CFrame.new((passX0 + passX1) / 2, y0 + oh + 0.15, ez), grey, M.SmoothPlastic, false)
		P(m, "Header", Vector3.new(trimD, 0.3, ow + 2 * jambT), CFrame.new(hallFace - trimD / 2 - 0.02, y0 + oh + 0.15, ez), C.Beige, M.SmoothPlastic, false)
		local rfX1 = math.min(passX1, xHall - 0.05) -- zfight Dec 23 2026: stop at the Threshold west edge (both tops 0.02) so the coplanar tops do not overlap
		P(m, "RevealFloor", Vector3.new(rfX1 - passX0, 0.02, ow + 0.3), CFrame.new((passX0 + rfX1) / 2, y0 + 0.01, ez), Color3.fromRGB(30, 28, 26), M.Slate, false) -- zfight Dec 23 2026: was 0.06 tall at +0.03 (top 0.06 over the Lynn closet FloorDress, top 0.04); now Y 0..0.02
		-- the hallway sign sits on the hallway face, right over the opening
		s1.CFrame = CFrame.new(hallFace - 0.05, top, ez)
		local osign = office:FindFirstChild("OfficeSign")
		if osign then osign.CFrame = wallCF(nb, "minX", ez, osign.Position.Y, 0.08) end
		Static.dbg(("NE2|ENTRYREVEAL passage x %.2f..%.2f z %.2f..%.2f, lined both sides + head, hallway sign at x %.2f y %.2f z %.2f, office sign moved to z %.2f"):format(
			passX0, passX1, ez - ow / 2, ez + ow / 2, hallFace - 0.05, top, ez, ez))

		-- working panel: hinged on the south jamb at the hallway face, starts OPEN (swung into the passage, flat on the side)
		local pw, ph = ow - 0.1, oh - 0.08
		local hingeZ = ez - ow / 2 + 0.03
		local px = hallFace + 0.12
		local closedCF = CFrame.lookAt(Vector3.new(px, y0 + ph / 2 + 0.02, ez), Vector3.new(px + 1, y0 + ph / 2 + 0.02, ez))
		local hinge = CFrame.new(px, y0 + ph / 2 + 0.02, hingeZ)
		local offset = hinge:ToObjectSpace(closedCF)
		local openCF = hinge * CFrame.Angles(0, math.rad(90), 0) * offset
		local panel = P(m, "EntryPanel", Vector3.new(pw, ph, 0.16), openCF, C.Wood, M.Wood, false)
		panel.CollisionGroup = SLAB_GROUP -- blocks player characters only when closed; NPCs (Default group) walk through
		passThrough(panel, "RacNE2OfficeEntry")
		local pull = P(m, "PanelPull", Vector3.new(0.1, 0.5, 0.1), openCF * CFrame.new(pw / 2 - 0.4, -0.2, -0.14), C.Steel, M.Metal, false)
		pull.Anchored = false
		local wc = Instance.new("WeldConstraint"); wc.Part0 = panel; wc.Part1 = pull; wc.Parent = pull
		local isOpen, busy = true, false
		local pr = Instance.new("ProximityPrompt")
		pr.Name = "EntryPanelPrompt"
		pr.ActionText = "Close"
		pr.ObjectText = "Athletics Office"
		pr.HoldDuration = 0
		pr.MaxActivationDistance = 8
		pr.RequiresLineOfSight = false
		pr.Parent = panel
		pr.Triggered:Connect(function()
			if busy then return end
			busy = true
			do -- static files: if the panel was moved in Studio, both end positions move with it
				local moved = panel.CFrame * (isOpen and openCF or closedCF):Inverse()
				openCF = moved * openCF; closedCF = moved * closedCF
			end
			isOpen = not isOpen
			if not isOpen then panel.CanCollide = true end
			local tw = TweenService:Create(panel, TweenInfo.new(0.8, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut), { CFrame = isOpen and openCF or closedCF })
			tw:Play()
			tw.Completed:Wait()
			if isOpen then panel.CanCollide = false end
			pr.ActionText = isOpen and "Close" or "Open"
			busy = false
		end)
		Static.dbg(("NE2|ENTRYPANEL working panel at x %.2f, hinge z %.2f, starts open (ProximityPrompt Open/Close), PassThrough kept"):format(px, hingeZ))

		-- publish the cut for the clients
		local old = ReplicatedStorage:FindFirstChild("RacNE2MeshCut")
		if old then old:Destroy() end
		local spec = Instance.new("Folder")
		spec.Name = "RacNE2MeshCut"
		local function addBox(label, b, rayFrom, rayTo, latAxis, lats, heights, ignore)
			local c = Instance.new("Configuration")
			c.Name = (label == "jayDoorway") and "JayEntryCut" or label -- no instance name may contain the d-word
			c:SetAttribute("Label", label)
			c:SetAttribute("Min", b.mn); c:SetAttribute("Max", b.mx)
			c:SetAttribute("RayFrom", rayFrom); c:SetAttribute("RayTo", rayTo)
			c:SetAttribute("LatAxis", latAxis); c:SetAttribute("Lats", lats); c:SetAttribute("Heights", heights)
			for _, inst in ipairs(ignore) do
				local ov = Instance.new("ObjectValue"); ov.Name = "Ignore"; ov.Value = inst; ov.Parent = c
			end
			for _, t in ipairs(b.targets) do
				local ov = Instance.new("ObjectValue"); ov.Name = "Target"; ov.Value = t; ov.Parent = c
			end
			c:SetAttribute("Targets", #b.targets)
			c.Parent = spec
		end
		addBox("officeEntrance", meshCutBoxes.office, Vector3.new(110, y0, ez), Vector3.new(124.5, y0, ez), "Z", "-1.4,0,1.4", "0.8,2,3.5,5,6.5", { m })
		local jb2 = meshCutBoxes.jay
		addBox("jayDoorway", jb2, Vector3.new(jDoorX, jy0, wallNorthZ + 1.0), Vector3.new(jDoorX, jy0, wallSouthZ - 1.0), "X", "-1.2,0,1.2", "0.6,2.5,4.5,6.8", { entryModel })
		spec:SetAttribute("Ready", true)
		spec.Parent = ReplicatedStorage

		-- Jay's doorway: line the full depth of the cut (beyond the existing frame) so no raw mesh edge shows
		local jm = Model(jayRoom, "JayDepthReveal")
		local z0, z1 = jb2.mn.Z + 0.3, jb2.mx.Z - 0.3
		z0, z1 = math.min(z0, wallSouthZ), math.max(z1, wallNorthZ)
		for _, sgn in ipairs({ -1, 1 }) do
			P(jm, "RevealSide", Vector3.new(0.26, jb2.h + 0.26, z1 - z0), CFrame.new(jDoorX + sgn * (jDoorW / 2 + 0.15), jy0 + (jb2.h + 0.26) / 2, (z0 + z1) / 2), C.Beige, M.SmoothPlastic, false)
		end
		P(jm, "RevealHead", Vector3.new(jDoorW + 0.56, 0.26, z1 - z0), CFrame.new(jDoorX, jy0 + jb2.h + 0.15, (z0 + z1) / 2), C.Beige, M.SmoothPlastic, false)
		P(jm, "RevealFloor", Vector3.new(jDoorW + 0.3, 0.06, z1 - z0), CFrame.new(jDoorX, jy0 + 0.03, (z0 + z1) / 2), Color3.fromRGB(30, 28, 26), M.Slate, false)
		Static.dbg(("NE2|JAYREVEAL doorway lined x %.2f..%.2f z %.2f..%.2f"):format(jDoorX - jDoorW / 2, jDoorX + jDoorW / 2, z0, z1))
	end

	if not chosen then
		entryMethod = "NOT-OPENED"
		Static.dbg(("NE2|ENTRYMOVE no spot between z %.1f and %.1f could be carved cleanly: %s"):format(ez0 - 6, ez0 + 6, table.concat(report, ", ")))
	end
	for _, s in ipairs(verifyOurs and verifyOurs() or { "our-parts check missing" }) do table.insert(still, s .. " (ours)") end
	-- rays straight through the opening, hallway -> office, CanQuery switched on for every candidate, every hit printed
	do
		local rmin = Vector3.new(109.5, y0 + 0.2, ez - OPEN_W / 2 - 0.5)
		local rmax = Vector3.new(125.0, y0 + 7.6, ez + OPEN_W / 2 + 0.5)
		local cands, oldQ = {}, {}
		local ew = office:FindFirstChild("OfficeEntryWay")
		for _, d in ipairs(workspace:GetDescendants()) do
			if d:IsA("BasePart") and not d:IsA("Terrain") and not isCharacterPart(d) and not (ew and d:IsDescendantOf(ew)) and obbOverlap(d, (CFrame.new((rmin + rmax) / 2)), rmax - rmin) then
				table.insert(cands, d)
			end
		end
		for _, d in ipairs(cands) do oldQ[d] = d.CanQuery; pcall(function() d.CanQuery = true end) end
		local rp = RaycastParams.new()
		rp.FilterType = Enum.RaycastFilterType.Include
		rp.FilterDescendantsInstances = cands
		rp.RespectCanCollide = false
		local nHit = 0
		for _, yy in ipairs({ 0.8, 2.0, 3.5, 5.0, 6.5 }) do
			for _, dz in ipairs({ -1.4, 0, 1.4 }) do
				local x = 110.0
				local hits = {}
				for _ = 1, 12 do
					local h = workspace:Raycast(Vector3.new(x, y0 + yy, ez + dz), Vector3.new(124.5 - x, 0, 0), rp)
					if not h then break end
					local p = h.Instance
					table.insert(hits, ("%s@x%.2f%s%s"):format(p:GetFullName(), h.Position.X, p:IsDescendantOf(root) and "(ours)" or "",
						(p.Transparency >= 0.95 and not p.CanCollide) and "(invisible)" or ""))
					if clientCut[p] then
						hits[#hits] = hits[#hits] .. "(building mesh: cut on each client, see NE2|SEETHRU officeEntrance CLIENT)"
					elseif p.Transparency < 0.95 or p.CanCollide then nHit += 1 end
					x = h.Position.X + 0.05
					if x >= 124.4 then break end
				end
				Static.dbg(("NE2|SEETHRU officeEntrance ray y %.1f z %.2f x 110..124.5 -> %s"):format(y0 + yy, ez + dz, #hits == 0 and "CLEAR" or table.concat(hits, ", ")))
			end
		end
		for _, d in ipairs(cands) do
			pcall(function() d.CanQuery = oldQ[d] end)
			if d:IsA("MeshPart") or d:IsA("PartOperation") then
				Static.dbg(("NE2|SEETHRU-MESH %s %s size %.2fx%.2fx%.2f fidelity %s (a ray starting inside its collision hull can't see it)"):format(d:GetFullName(), d.ClassName,
					d.Size.X, d.Size.Y, d.Size.Z, tostring(pcall(function() return d.CollisionFidelity end) and d.CollisionFidelity.Name or "?")))
			end
		end
		Static.dbg(("NE2|SEETHRU officeEntrance SERVER %s (%d visible/collidable hit(s) over 15 rays, %d candidate part(s); the server's copy of the building mesh is never edited, the cut is on each client)"):format(nHit == 0 and "OPEN" or "STILL", nHit, #cands))
		if nHit > 0 then table.insert(still, ("%d ray hit(s), see SEETHRU lines"):format(nHit)) end
	end
	if #still == 0 then
		Static.dbg(("NE2|VERIFY officeEntrance OPEN z %.2f..%.2f x %.1f..%.1f y %.1f..%.1f (box parts exact, meshes/unions by ray probe)"):format(
			ez - ow / 2, ez + ow / 2, X0, X1, y0 + 0.3, y0 + oh - 0.1))
	else
		Static.dbg("NE2|VERIFY officeEntrance STILL " .. table.concat(still, ", "))
	end
	Static.dbg(("NE2|ENTRYWAY office entrance at z %.2f..%.2f faces x %.2f..%.2f, method=%s"):format(ez - ow / 2, ez + ow / 2, xHall, xIn, entryMethod))
end)() -- ne2-registers fix (was end of do block)

---------------------------------------------------------------- Jay's office: visible opening, and solid walls on missing sides
Instance.section("jayopening") -- static-file key block (RacNE2Static)
local JAYSIDE_REMOVE = false
counterKey = "jay"
local jayVisMethod = "?"
do
	local oh = JAY_DOOR_H
	local ccf = CFrame.new(jDoorX, jy0 + oh / 2 + 0.05, wallMidZ)
	local csize = Vector3.new(jDoorW - 0.1, oh, wallThick + 3.2)
	jayVisMethod = openVisually("jayDoorway", ccf, csize)
	if jayVisMethod == "dress" then
		local m = jayRoom:FindFirstChild("JayReveal") or Model(jayRoom, "JayReveal")
		local dark = Color3.fromRGB(12, 12, 13)
		local d0, d1 = wallSouthZ - 0.1, wallNorthZ + 0.1
		for _, xx in ipairs({ jDoorX - jDoorW / 2 + 0.03, jDoorX + jDoorW / 2 - 0.03 }) do
			local q = P(m, "RevealSide", Vector3.new(0.06, oh, d1 - d0), CFrame.new(xx, jy0 + oh / 2, (d0 + d1) / 2), dark, M.SmoothPlastic, false)
			q.CastShadow = false; q.CanQuery = false
		end
	end
end

-- walls: look from inside Jay's room toward each side, with visible surfaces counted (collision may be missing too)
;(function() -- ne2-registers fix: own register frame (was a do block); body unchanged
	local vp = RaycastParams.new()
	vp.FilterType = Enum.RaycastFilterType.Exclude
	vp.RespectCanCollide = false
	local built = {}
	local sides = {
		{ side = "maxX", dir = Vector3.new(1, 0, 0) },
		{ side = "minX", dir = Vector3.new(-1, 0, 0) },
		{ side = "minZ", dir = Vector3.new(0, 0, -1) },
		{ side = "maxZ", dir = Vector3.new(0, 0, 1) },
	}
	local wallH = jCeilY - jy0
	local thick = 0.6
	local grime = Color3.fromRGB(200, 190, 166)
	for _, sd in ipairs(sides) do
		local hits, total = 0, 0
		local ex = { root }
		for _, yy in ipairs({ 1.5, 4, 6.5 }) do
			for k = 0, 6 do
				local f = 0.12 + 0.76 * k / 6
				local o
				if sd.side == "maxX" or sd.side == "minX" then
					o = Vector3.new(jcx, jy0 + yy, jb.minZ + (jb.maxZ - jb.minZ) * f)
				else
					o = Vector3.new(jb.minX + (jb.maxX - jb.minX) * f, jy0 + yy, jcz)
				end
				vp.FilterDescendantsInstances = ex
				local hit = workspace:Raycast(o, sd.dir * 30, vp)
				total += 1
				if hit then
					local d = (hit.Position - o):Dot(sd.dir)
					local face = (sd.side == "maxX" and jb.maxX) or (sd.side == "minX" and jb.minX) or (sd.side == "minZ" and jb.minZ) or jb.maxZ
					local fd = (sd.side == "maxX" or sd.side == "maxZ") and (face - (sd.dir.X ~= 0 and o.X or o.Z)) or ((sd.dir.X ~= 0 and o.X or o.Z) - face)
					if d < fd + 2.5 then hits += 1 end
				end
			end
		end
		local missing = hits < total * 0.6
		Static.dbg(("NE2|JAYWALL %s visible hits %d/%d -> %s"):format(sd.side, hits, total, missing and "missing, building" or "present"))
		if missing then
			local p
			if sd.side == "maxX" then
				p = P(jayRoom, "JayWallWest", Vector3.new(thick, wallH, (jb.maxZ - jb.minZ) + 2 * thick), CFrame.new(jb.maxX + thick / 2, jy0 + wallH / 2, jcz), grime, M.SmoothPlastic, true)
			elseif sd.side == "minX" then
				p = P(jayRoom, "JayWallEast", Vector3.new(thick, wallH, (jb.maxZ - jb.minZ) + 2 * thick), CFrame.new(jb.minX - thick / 2, jy0 + wallH / 2, jcz), grime, M.SmoothPlastic, true)
			elseif sd.side == "minZ" then
				p = P(jayRoom, "JayWallSouth", Vector3.new((jb.maxX - jb.minX) + 2 * thick, wallH, thick), CFrame.new(jcx, jy0 + wallH / 2, jb.minZ - thick / 2), grime, M.SmoothPlastic, true)
			else
				p = P(jayRoom, "JayWallNorth", Vector3.new((jb.maxX - jb.minX) + 2 * thick, wallH, thick), CFrame.new(jcx, jy0 + wallH / 2, jb.maxZ + thick / 2), grime, M.SmoothPlastic, true)
			end
			table.insert(built, sd.side)
			-- dark base to match the room
			if sd.side == "maxX" or sd.side == "minX" then
				local x = sd.side == "maxX" and jb.maxX - 0.04 or jb.minX + 0.04
				P(jayRoom, "WallBase", Vector3.new(0.08, 0.45, jb.maxZ - jb.minZ), CFrame.new(x, jy0 + 0.225, jcz), C.Base, M.Rubber, false)
			else
				local z = sd.side == "minZ" and jb.minZ + 0.04 or jb.maxZ - 0.04
				P(jayRoom, "WallBase", Vector3.new(jb.maxX - jb.minX, 0.45, 0.08), CFrame.new(jcx, jy0 + 0.225, z), C.Base, M.Rubber, false)
			end
		end
	end
	-- north wall: if it exists but the doorway was cut, nothing to do. If we had to build it, cut the doorway back out.
	if table.find(built, "maxZ") then
		local w = jayRoom:FindFirstChild("JayWallNorth")
		if w then
			splitAround(w, CFrame.new(jDoorX, jy0 + JAY_DOOR_H / 2, jb.maxZ + thick / 2), Vector3.new(jDoorW, JAY_DOOR_H, thick + 1))
			-- splitAround moves the original to storage; the pieces stay
		end
	end
	Static.dbg(("NE2|JAYWALLS built %s"):format(#built > 0 and table.concat(built, ",") or "none"))
end)() -- ne2-registers fix (was end of do block)


-- Gabe 5:59 PM screenshot 2: a big dark grey block and the opened slab on the left side of Jay's doorway.
-- Log what is there (both sides of the wall, both sides of the doorway) and move out any non-wall piece that
-- sticks out of the wall plane into either room within 5 studs of the doorway. Walls (thin along Z, or big) stay.
do
	local function scan(label, x0, x1, z0, z1)
		local cf = CFrame.new((x0 + x1) / 2, jy0 + 4, (z0 + z1) / 2)
		local size = Vector3.new(x1 - x0, 7.4, z1 - z0)
		for _, p in ipairs(partsInBox(cf, size, true)) do
			local mn, mx = worldBox(p)
			Static.dbg(("NE2|JAYSIDE %s %s x %.1f..%.1f y %.1f..%.1f z %.1f..%.1f"):format(label, describePart(p), mn.X, mx.X, mn.Y, mx.Y, mn.Z, mx.Z))
			if not p:IsDescendantOf(root) and not isBigMesh(p) and p.Parent and (string.find(p.Name, "Wall", 1, true) or p:FindFirstAncestor("FunctionalTraining") or p:FindFirstAncestor("RacRooms")) then
				local sticksOut = mx.Z > wallNorthZ + 0.6 or mn.Z < wallSouthZ - 0.6
				local inWallOnly = mn.Z >= wallSouthZ - 0.6 and mx.Z <= wallNorthZ + 0.6
				-- 6:13 PM: removal disabled. At 6:11 PM it displaced a real 24-stud RacRooms wall at x 115.6; log only now.
				if JAYSIDE_REMOVE and sticksOut and not inWallOnly and (mx.Y - mn.Y) > 2 then
					p.CanCollide = false
					p.Parent = displacedStore
					displaced += 1
					Static.dbg(("NE2|REMOVED %s (stuck out beside Jay's doorway) -> ServerStorage.RacNE2Displaced"):format(describePart(p)))
				end
			end
		end
	end
	scan("leftOffice", jDoorX - jDoorW / 2 - 5, jDoorX - jDoorW / 2 - 0.05, wallNorthZ + 0.05, wallNorthZ + 5)
	scan("rightOffice", jDoorX + jDoorW / 2 + 0.05, jDoorX + jDoorW / 2 + 6, wallNorthZ + 0.05, wallNorthZ + 5)
	scan("leftJay", jDoorX - jDoorW / 2 - 5, jDoorX - jDoorW / 2 - 0.05, wallSouthZ - 5, wallSouthZ - 0.05)
	scan("rightJay", jDoorX + jDoorW / 2 + 0.05, jDoorX + jDoorW / 2 + 6, wallSouthZ - 5, wallSouthZ - 0.05)
end

---------------------------------------------------------------- our own liners across Jay's doorway
Instance.section("liners") -- static-file key block (RacNE2Static)
-- Same liner bug check for Jay's opening (X jDoorX +- jDoorW/2). The Jay liner loops skip it on the shared wall,
-- but a base strip on a Jay wall we built ourselves spans the whole side. Split ours around the doorway only.
do
	local jcf = CFrame.new(jDoorX, jy0 + JAY_DOOR_H / 2, wallMidZ)
	local jsize = Vector3.new(jDoorW - 0.1, JAY_DOOR_H - 0.1, (wallNorthZ - wallSouthZ) + 0.8)
	local n = 0
	for _, p in ipairs(root:GetDescendants()) do
		if p:IsA("BasePart") and (p.Name == "WallFinish" or p.Name == "WallBase") and p.Transparency < 0.95 then
			local mn, mx = worldBox(p)
			local cmin, cmax = jcf.Position - jsize / 2, jcf.Position + jsize / 2
			if mn.X < cmax.X and mx.X > cmin.X and mn.Y < cmax.Y and mx.Y > cmin.Y and mn.Z < cmax.Z and mx.Z > cmin.Z then
				n += 1
				local desc = describePart(p)
				local k = splitAround(p, jcf, jsize)
				Static.dbg(("NE2|OURCUT jayDoorway %s -> split, %s piece(s) kept, original displaced"):format(desc, tostring(k)))
			end
		end
	end
	local left = {}
	for _, p in ipairs(root:GetDescendants()) do
		if p:IsA("BasePart") and (p.Name == "WallFinish" or p.Name == "WallBase") and p.Transparency < 0.95 then
			local mn, mx = worldBox(p)
			local cmin, cmax = jcf.Position - jsize / 2, jcf.Position + jsize / 2
			if mn.X < cmax.X - 0.05 and mx.X > cmin.X + 0.05 and mn.Y < cmax.Y and mx.Y > cmin.Y + 0.5 and mn.Z < cmax.Z and mx.Z > cmin.Z then
				table.insert(left, p:GetFullName())
			end
		end
	end
	Static.dbg(("NE2|OURPART jayDoorway %d of our liner/base part(s) crossed it; %s"):format(n, #left == 0 and "none left" or ("STILL " .. table.concat(left, ", "))))
end

---------------------------------------------------------------- Jay's doorway moved +X: fill the old gap, clad the grey corner, clear the walk path
Instance.section("moved") -- static-file key block (RacNE2Static)
-- Gabe 7:00/7:02 PM: the frame clipped a grey block on the -X jamb (both faces). The doorway now sits at JAY_DOOR_X;
-- everything from Jay's west wall to the new -X jamb is one clean solid wall, sized to cover whatever foreign geometry
-- sticks out of the wall there (measured with rays after CanQuery is switched on for those parts, then restored).
;(function() -- ne2-registers fix: own register frame (was a do block); body unchanged
	local frameX0 = jDoorX - jDoorW / 2 - 0.3 -- outer edge of the -X jamb
	local fx0 = jb.minX - 0.02
	-- foreign parts around the corner (brute force, CanQuery ignored)
	local cmin = Vector3.new(fx0 - 0.5, jy0 + 0.2, wallSouthZ - 3.5)
	local cmax = Vector3.new(frameX0 + 0.2, jy0 + 8, wallNorthZ + 3.5)
	local probeList, oldQ = {}, {}
	for _, d in ipairs(workspace:GetDescendants()) do
		if d:IsA("BasePart") and not d:IsA("Terrain") and not d:IsDescendantOf(root) and not isCharacterPart(d) and d.Transparency < 0.95 then
			local mn, mx = worldBox(d)
			if mn.X < cmax.X and mx.X > cmin.X and mn.Y < cmax.Y and mx.Y > cmin.Y and mn.Z < cmax.Z and mx.Z > cmin.Z then
				table.insert(probeList, d)
			end
		end
	end
	for _, d in ipairs(probeList) do oldQ[d] = d.CanQuery; pcall(function() d.CanQuery = true end) end
	local rp = RaycastParams.new()
	rp.FilterType = Enum.RaycastFilterType.Include
	rp.FilterDescendantsInstances = probeList
	rp.RespectCanCollide = false
	local pj, po = 0, 0 -- how far foreign geometry sticks out into Jay's room / the office
	for x = fx0 + 0.15, frameX0 - 0.1, 0.4 do
		for _, yy in ipairs({ 1, 3, 5, 7 }) do
			local h1 = workspace:Raycast(Vector3.new(x, jy0 + yy, wallSouthZ - 3.4), Vector3.new(0, 0, 3.4), rp)
			if h1 then pj = math.max(pj, wallSouthZ - h1.Position.Z) end
			local h2 = workspace:Raycast(Vector3.new(x, jy0 + yy, wallNorthZ + 3.4), Vector3.new(0, 0, -3.4), rp)
			if h2 and x >= nb.minX - 0.6 then po = math.max(po, h2.Position.Z - wallNorthZ) end
		end
	end
	for _, d in ipairs(probeList) do pcall(function() d.CanQuery = oldQ[d] end) end
	Static.dbg(("NE2|JAYCORNER measured foreign geometry sticking out %.2f into Jay's room, %.2f into the office (x %.2f..%.2f, %d part(s) probed)"):format(pj, po, fx0, frameX0, #probeList))
	if pj <= 0.05 or pj > 3.2 then pj = 1.25 end
	if po <= 0.05 or po > 3.2 then po = 1.2 end
	pj = math.min(pj + 0.05, 1.6) -- the bookshelf stands from z wallSouthZ - 1.7
	po = math.min(po + 0.05, 3.25)
	local jayWall, cream = Color3.fromRGB(200, 190, 166), C.Cream
	local m = Model(jayRoom, "JayCornerFill")
	-- core: through the whole wall thickness, Jay's west wall to the new -X jamb (fills the old opening)
	local core = P(m, "FillCore", Vector3.new(frameX0 - fx0, ceilY - jy0, wallNorthZ - wallSouthZ),
		CFrame.new((fx0 + frameX0) / 2, jy0 + (ceilY - jy0) / 2, wallMidZ), jayWall, M.SmoothPlastic, true)
	-- Jay side: covers the grey block, flush face parallel to the wall
	local jf = P(m, "FillJay", Vector3.new(frameX0 - fx0, jCeilY - jy0, pj),
		CFrame.new((fx0 + frameX0) / 2, jy0 + (jCeilY - jy0) / 2, wallSouthZ - pj / 2), jayWall, M.SmoothPlastic, true)
	P(m, "FillJayBase", Vector3.new(frameX0 - fx0, 0.45, 0.1), CFrame.new((fx0 + frameX0) / 2, jy0 + 0.225, wallSouthZ - pj - 0.05), C.Base, M.Rubber, false)
	-- office side: only inside the office (x >= its west wall's hall face), cream like the office walls
	local ox0 = math.max(fx0, nb.minX - 0.6)
	local of = P(m, "FillOffice", Vector3.new(frameX0 - ox0, ceilY - y0, po),
		CFrame.new((ox0 + frameX0) / 2, y0 + (ceilY - y0) / 2, wallNorthZ + po / 2), cream, M.SmoothPlastic, true)
	P(m, "FillOfficeBase", Vector3.new(frameX0 - ox0, 0.45, 0.1), CFrame.new((ox0 + frameX0) / 2, y0 + 0.225, wallNorthZ + po + 0.05), C.Base, M.Rubber, false)
	core.CastShadow = false
	Static.dbg(("NE2|JAYCORNER fill x %.2f..%.2f, Jay face z %.2f, office face z %.2f (x %.2f..%.2f), height to ceiling"):format(fx0, frameX0, wallSouthZ - pj, wallNorthZ + po, ox0, frameX0))

	-- our loose floor props (papers, books, drawers, boxes, dropped tile) out of the walk path
	local wx0, wx1 = jDoorX - jDoorW / 2 - 0.6, jDoorX + jDoorW / 2 + 0.6
	local wz0, wz1 = wallSouthZ - 4.5, wallNorthZ + 3.5
	local keepNames = { Carpet = true, WallBase = true, WallFinish = true, Threshold = true, Slab = true, Lever = true, Jamb = true, Header = true,
		ExitJamb = true, ExitHeader = true, FillJayBase = true, FillOfficeBase = true, CeilingTiles = true, Tbar = true }
	local moved = 0
	for _, p in ipairs(root:GetDescendants()) do
		if p:IsA("BasePart") and not keepNames[p.Name] and not p:IsDescendantOf(m) then
			local mn, mx = worldBox(p)
			if mx.Y < jy0 + 2.2 and mn.X < wx1 and mx.X > wx0 and mn.Z < wz1 and mx.Z > wz0 and (mx.X - mn.X) < 6 and (mx.Z - mn.Z) < 6 then
				Static.dbg(("NE2|JAYPATH moved prop %s out of the walk path"):format(describePart(p)))
				p.Parent = displacedStore
				moved += 1
			end
		end
	end
	Static.dbg(("NE2|JAYPATH %d loose prop(s) moved out of x %.1f..%.1f z %.1f..%.1f"):format(moved, wx0, wx1, wz0, wz1))
	Static.dbg(("NE2|JAYMOVE x %.2f..%.2f -> x %.2f..%.2f (frame clear of the corner from x %.2f; old opening filled)"):format(
		JAY_DOOR_X_OLD - jDoorW / 2, JAY_DOOR_X_OLD + jDoorW / 2, jDoorX - jDoorW / 2, jDoorX + jDoorW / 2, frameX0))

	-- verify the new doorway: brute force, our parts INCLUDED (only the closed slab, its levers and the PassThrough lane may be there)
	local vmin = Vector3.new(jDoorX - jDoorW / 2 + 0.05, jy0 + 0.3, wallSouthZ - 0.4)
	local vmax = Vector3.new(jDoorX + jDoorW / 2 - 0.05, jy0 + 7.2, wallNorthZ + 0.4)
	local okNames = { Slab = true, Lever = true }
	local still, bigs = {}, {}
	for _, d in ipairs(workspace:GetDescendants()) do
		if d:IsA("BasePart") and not d:IsA("Terrain") and not isCharacterPart(d) and (d.Transparency < 0.95 or d.CanCollide) then
			local mn, mx = worldBox(d)
			if mn.X < vmax.X and mx.X > vmin.X and mn.Y < vmax.Y and mx.Y > vmin.Y and mn.Z < vmax.Z and mx.Z > vmin.Z then
				local ours = d:IsDescendantOf(root)
				if ours and okNames[d.Name] then
					-- intended
				elseif jayClientCut[d] then
					-- building mesh: cut on each client (NE2|SEETHRU jayDoorway CLIENT)
				elseif (d:IsA("MeshPart") or d:IsA("PartOperation")) and not ours then
					table.insert(bigs, d)
				else
					table.insert(still, d:GetFullName() .. (ours and " (ours)" or ""))
				end
			end
		end
	end
	-- meshes: their box always overlaps, so probe their real geometry through the opening
	for _, d in ipairs(bigs) do
		local q = d.CanQuery
		pcall(function() d.CanQuery = true end)
		local rp2 = RaycastParams.new()
		rp2.FilterType = Enum.RaycastFilterType.Include
		rp2.FilterDescendantsInstances = { d }
		rp2.RespectCanCollide = false
		local hits = 0
		for _, dx in ipairs({ -jDoorW / 2 + 0.3, -1.2, 0, 1.2, jDoorW / 2 - 0.3 }) do
			for _, yy in ipairs({ 0.6, 2.5, 4.5, 6.8 }) do
				local o = Vector3.new(jDoorX + dx, jy0 + yy, wallNorthZ + 1.0)
				local h = workspace:Raycast(o, Vector3.new(0, 0, (wallSouthZ - 1.0) - o.Z), rp2)
				if h then hits += 1 end
			end
		end
		pcall(function() d.CanQuery = q end)
		if hits > 0 then table.insert(still, ("%s (%d ray hits)"):format(d:GetFullName(), hits)) end
	end
	Static.dbg(#still == 0 and ("NE2|SEETHRU jayDoorway SERVER OPEN x %.2f..%.2f (only the slab until the code opens it; building meshes are cut on each client)"):format(vmin.X, vmax.X)
		or ("NE2|SEETHRU jayDoorway SERVER STILL " .. table.concat(still, ", ")))
end)() -- ne2-registers fix (was end of do block)

---------------------------------------------------------------- summary line
Instance.section("summary") -- static-file key block (RacNE2Static)
local function fb(b) return ("%.1f..%.1f/%.1f..%.1f"):format(b.minX, b.maxX, b.minZ, b.maxZ) end
local function ff(f) return ("%d,%d,%d,%d"):format(f.minX, f.maxX, f.minZ, f.maxZ) end
local gapsTxt = {}
for _, side in ipairs({ "minX", "maxX", "minZ", "maxZ" }) do
	for _, g in ipairs(runs[side].gaps) do
		if g[2] - g[1] >= 2.5 then table.insert(gapsTxt, ("%s@%.1f..%.1f"):format(side, g[1], g[2])) end
	end
end
print(("NE2|office %s|hits %s|floorY %.2f|ceil %.2f(hit %s)|entry %s z %.1f w %.1f|gaps %s|jay %s|hits %s|floorY %.2f|ceil %.2f|jayOpening %s x %.1f w %.1f wall z %.2f..%.2f|clue %s|displaced %d|parts office %d jay %d clue %d|cubicle rows %d x %d cells, %d desks")
	:format(fb(nb), ff(nFound), y0, ceilY, ceilHit and ("%.2f"):format(ceilHit) or "none", entryFound and "found" or "guess", entryZ, entryW,
		#gapsTxt > 0 and table.concat(gapsTxt, ",") or "none", fb(jb), ff(jFound), jy0, jCeilY, jDoorFound and "found" or "NONE-check-in-Studio", jDoorX, jDoorW,
		wallSouthZ, wallNorthZ, cluePos and ("%.1f,%.1f,%.1f on %s"):format(cluePos.X, cluePos.Y, cluePos.Z, clueNote) or "none", displaced,
		partCount.office, partCount.jay, partCount.clue, nRows, cells, deskN))
Static.dbg(("NE2|ENTRY real entrance Z %.1f (SouthWindow), detected gap Z %.1f w %.1f, jayMeshBlocked %s, jayCut %s"):format(entryZ2, entryZ, entryW, tostring(jayMeshBlocked), jayCutMethod))
Static.bind("M", root) -- static files: copy Gabe's Studio edits (Workspace.RacNE2) onto what was just built
-- WOR-42 hints (Gabe, Dec 22 2026 10:14 PM + 10:18 PM PT): Jay's office code is shown plainly (no colours) on ONE note
-- in the men's VB locker room. The old Lynn Gym clue parts (TornSheet + its tapes, built above so the NE2Key counters
-- stay the same) are moved to ServerStorage.RacNE2Displaced after Static.bind, never destroyed.
-- Reception StickyNote / CounterNote now point to the men's VB locker room instead of the colour-order key.
-- Runs AFTER Static.bind so the static rbxmx files never overwrite these texts or put the Lynn Gym clue back.
local WOR42_STORE_NAME = "RacNE2Displaced" -- WOR-42 hints
local function wor42Store() -- WOR-42 hints
	local store = ServerStorage:FindFirstChild(WOR42_STORE_NAME)
	if not store then store = Instance.new("Folder"); store.Name = WOR42_STORE_NAME; store.Parent = ServerStorage end
	return store
end
local function wor42ClearGuis(part) -- WOR-42 hints
	for _, ch in ipairs(part:GetChildren()) do
		if ch:IsA("SurfaceGui") then ch:Destroy() end
	end
end
do
	-- 1) Reception StickyNote: point to the men's VB locker room
	if recepSticky and recepSticky.Parent then
		wor42ClearGuis(recepSticky)
		local sg = gui(recepSticky, Enum.NormalId.Front, 200)
		text(sg, "J's code?\nin the MEN'S\nVOLLEYBALL\nlocker room", Color3.fromRGB(40, 40, 120), Enum.Font.PermanentMarker)
	end
	-- 2) Reception CounterNote: point to the men's VB locker room, no colour order
	if recepCounterNote and recepCounterNote.Parent then
		wor42ClearGuis(recepCounterNote)
		local cg = gui(recepCounterNote, Enum.NormalId.Top, 160)
		text(cg, "Jay changed his keypad code AGAIN.\nHe wrote the whole code on a note in the men's volleyball locker room.\n-M", Color3.fromRGB(30, 30, 56), Enum.Font.IndieFlower, { size = UDim2.fromScale(0.92, 0.86), pos = UDim2.fromScale(0.04, 0.07) })
	end
end
do
	-- 3) Retire the Lynn Gym clue: park every child of the Clue folder (built TornSheet + tapes, plus anything
	--    Static.bind cloned in from the static files) in ServerStorage. Nothing is destroyed.
	local moved = 0
	for _, ch in ipairs(clueFolder:GetChildren()) do
		ch.Parent = wor42Store()
		moved += 1
	end
	-- safety: the edit-mode static copy, if it was never parked, and any stray Lynn Gym clue parts
	local staticNe2 = workspace:FindFirstChild("RacNE2")
	local staticClue = staticNe2 and staticNe2:FindFirstChild("Clue")
	if staticClue then staticClue.Parent = wor42Store(); moved += 1 end
	for _, d in ipairs(workspace:GetDescendants()) do
		if d:IsA("BasePart") and d.Position.X > 8 and d.Position.X < 104 and d.Position.Z > -126 and d.Position.Z < -10 then
			local n = d.Name
			if n == "TornSheet" or string.match(n, "^ColorClue%d$") or string.match(n, "^ColorTape%d[AB]$") then
				d.Parent = wor42Store()
				moved += 1
			end
		end
	end
	print(("RACCODE|NE2|lynngym_clue_retired=%d|to=ServerStorage.%s"):format(moved, WOR42_STORE_NAME)) -- WOR-42 hints
end
-- 4) ONE plain note with the full code, men's VB locker room, south wall (interior face Z 4.00), eye height.
--    lockerswap-1: men's room moved to +X, X -11.05..-0.27, Z 4..33. X -5.66 per worker 2 (south wall, facing +Z).
local MENS_NOTE_X = -5.525 -- WOR-42 hints; rbPHASE2: centred over the moved chest, on the new extension south wall
local MENS_NOTE_WALL_Z = -2.52 -- WOR-42 hints; rbPHASE2: interior face of RacDetails.LockerExtension.Strip_SouthLinerM
local mensNotePos = nil -- WOR-42 hints
do
	local fy = floorY(MENS_NOTE_X, 1.5) -- rbPHASE2: probe inside the extension, north of the chest
	local o = Vector3.new(MENS_NOTE_X, fy + 4.3, 1.5) -- rbPHASE2
	local wallZ = MENS_NOTE_WALL_Z
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { clueFolder }
	local hit = workspace:Raycast(o, Vector3.new(0, 0, -8), params)
	if hit and hit.Normal.Z > 0.8 and hit.Position.Z > -3.0 and hit.Position.Z < -2.0 then -- rbPHASE2: accept the new south wall
		wallZ = hit.Position.Z
	end
	local p = Vector3.new(MENS_NOTE_X, fy + 4.3, math.max(wallZ + 0.12, -2.32)) -- codenote-ray: never start behind the extension wainscot cap (front Z -2.44); final spot set by the deferred pass below
	local cf = CFrame.lookAt(p, p + Vector3.new(0, 0, 1))
	local noteFolder = Instance.new("Folder") -- not keyed: created after Static.bind
	noteFolder.Name = "MensLockerNote"
	noteFolder.Parent = root
	local sheet = P(noteFolder, "CodeNote", Vector3.new(2.2, 1.6, 0.02), cf, C.Paper)
	sheet.CanCollide = false
	sheet.CanQuery = true -- readable target; thin and non-colliding
	local g = gui(sheet, Enum.NormalId.Front, 80)
	text(g, "J's keypad", Color3.fromRGB(40, 40, 46), Enum.Font.PermanentMarker, { size = UDim2.fromScale(0.9, 0.22), pos = UDim2.fromScale(0.05, 0.04) })
	text(g, table.concat(JAY_DIGITS, "  "), Color3.fromRGB(18, 18, 22), Enum.Font.PermanentMarker, { size = UDim2.fromScale(0.9, 0.46), pos = UDim2.fromScale(0.05, 0.28) })
	text(g, "don't tell him", Color3.fromRGB(110, 20, 16), Enum.Font.IndieFlower, { size = UDim2.fromScale(0.9, 0.18), pos = UDim2.fromScale(0.05, 0.78) })
	P(noteFolder, "NoteTapeL", Vector3.new(0.6, 0.18, 0.02), cf * CFrame.new(-0.8, 0.78, -0.012) * CFrame.Angles(0, 0, math.rad(20)), Color3.fromRGB(220, 214, 180))
	P(noteFolder, "NoteTapeR", Vector3.new(0.6, 0.18, 0.02), cf * CFrame.new(0.8, 0.78, -0.012) * CFrame.Angles(0, 0, math.rad(-20)), Color3.fromRGB(220, 214, 180))
	-- codenote-ray (Gabe, Dec 23 2026: "it's under bricks"): RacDetails.LockerExtension builds ~2 s AFTER this note,
	-- so the ray above hits Workspace.RAC_Tour._Collision.c (Z -2.62) and the note ends up inside the extension's
	-- non-collidable, non-queryable tile wainscot (front Z -2.46, up to Y 4.5) and its cap (front Z -2.44, Y 4.5..4.7).
	-- Wait (bounded) for the extension, then find the frontmost VISIBLE surface across the note's footprint,
	-- including parts a raycast skips (CanQuery false), and hang the note 0.1 in front of it, facing +Z into the room.
	local tapeL = noteFolder:FindFirstChild("NoteTapeL")
	local tapeR = noteFolder:FindFirstChild("NoteTapeR")
	local function placeCodeNote()
		local waited = 0
		local ext
		while waited < 30 do
			local det = workspace:FindFirstChild("RacDetails")
			ext = det and det:FindFirstChild("LockerExtension")
			if ext and ext:FindFirstChild("Strip_SouthLinerM_WainscotCap") then break end
			waited += task.wait(0.25)
		end
		task.wait(0.5) -- let anything built right after the extension settle
		local y = fy + 4.3
		local halfX, halfY, halfZ = sheet.Size.X / 2, sheet.Size.Y / 2 + 0.1, sheet.Size.Z / 2 -- +0.1 covers the tape above
		local excl = { [noteFolder] = true }
		for _, d in ipairs(workspace:GetDescendants()) do
			if d:IsA("Model") and d:FindFirstChildOfClass("Humanoid") then excl[d] = true end
			if d.Name == "LootChest_MensLocker" then excl[d] = true end
		end
		local function excluded(d)
			for a in pairs(excl) do
				if d == a or d:IsDescendantOf(a) then return true end
			end
			return false
		end
		local function extZ(d)
			local cf, s = d.CFrame, d.Size
			local r, u, l = cf.RightVector, cf.UpVector, cf.LookVector
			return Vector3.new(
				0.5 * (math.abs(r.X) * s.X + math.abs(u.X) * s.Y + math.abs(l.X) * s.Z),
				0.5 * (math.abs(r.Y) * s.X + math.abs(u.Y) * s.Y + math.abs(l.Y) * s.Z),
				0.5 * (math.abs(r.Z) * s.X + math.abs(u.Z) * s.Y + math.abs(l.Z) * s.Z))
		end
		-- raycast from inside the room toward the wall (records what a ray sees; query-able parts only)
		local rp = RaycastParams.new()
		rp.FilterType = Enum.RaycastFilterType.Exclude
		local rl = {}
		for a in pairs(excl) do table.insert(rl, a) end
		rp.FilterDescendantsInstances = rl
		local rayHit = workspace:Raycast(Vector3.new(MENS_NOTE_X, y, 1.5), Vector3.new(0, 0, -6), rp)
		-- frontmost visible surface over the note footprint, Z -3.3 .. -1.0 (wall band behind the chest)
		local frontZ, frontPart = nil, nil
		for _, dx in ipairs({ -halfX + 0.05, -halfX / 2, 0, halfX / 2, halfX - 0.05 }) do
			for _, dy in ipairs({ -halfY + 0.05, 0, halfY - 0.05 }) do
				local x, yy = MENS_NOTE_X + dx, y + dy
				for _, d in ipairs(workspace:GetDescendants()) do
					if d:IsA("BasePart") and not d:IsA("Terrain") and d.Transparency < 0.95 and not excluded(d) then
						local e = extZ(d)
						local c = d.Position
						if math.abs(x - c.X) <= e.X and math.abs(yy - c.Y) <= e.Y then
							local lo, hi = c.Z - e.Z, c.Z + e.Z
							if hi > -3.3 and lo < -1.0 and hi < 0.5 and lo < -1.6 then
								if frontZ == nil or hi > frontZ then frontZ, frontPart = hi, d end
							end
						end
					end
				end
			end
		end
		local why = "scan"
		if frontZ == nil then
			frontZ, why = -2.44, "fallback-cap"
			if rayHit and rayHit.Normal.Z > 0.8 then frontZ = math.max(frontZ, rayHit.Position.Z); why = "fallback-ray" end
		end
		local nz = frontZ + 0.1 + halfZ -- back face 0.1 in front of the surface
		local np = Vector3.new(MENS_NOTE_X, y, nz)
		local ncf = CFrame.lookAt(np, np + Vector3.new(0, 0, 1))
		sheet.CFrame = ncf
		if tapeL then tapeL.CFrame = ncf * CFrame.new(-0.8, 0.78, -0.012) * CFrame.Angles(0, 0, math.rad(20)) end
		if tapeR then tapeR.CFrame = ncf * CFrame.new(0.8, 0.78, -0.012) * CFrame.Angles(0, 0, math.rad(-20)) end
		mensNotePos = np
		local hitName = frontPart and frontPart:GetFullName() or "none"
		print(("CODENOTE|placed|pos=%.2f,%.2f,%.2f|hit=%s|frontZ=%.2f|why=%s|ext=%s|waited=%.1f|ray=%s"):format(
			np.X, np.Y, np.Z, hitName, frontZ, why, ext and "yes" or "timeout", waited,
			rayHit and (rayHit.Instance:GetFullName() .. "@" .. string.format("%.2f", rayHit.Position.Z)) or "none"))
	end
	task.spawn(function()
		local ok, err = pcall(placeCodeNote)
		if not ok then warn("CODENOTE|placed|error|" .. tostring(err)) end
	end)
	mensNotePos = p
	print(("RACCODE|NE2|code=%s"):format(JAY_CODE)) -- WOR-42 hints
	print(("RACCODE|NE2|notes=menslocker|plain|code=%s@%.2f,%.2f,%.2f|wallZ=%.2f|ray=%s"):format(JAY_CODE, p.X, p.Y, p.Z, wallZ, hit and hit.Instance:GetFullName() or "none")) -- WOR-42 hints
end
-- 5) Men's VB locker keypad code: small note on the office suite floor right OUTSIDE the opening into Jay's room,
--    plus a whiteboard on the suite's south wall there with the same code. officenote-1 (Gabe, Dec 23 2026): the note
--    must NOT be inside Jay's office. Code read from the server source RacDetails (LOCKER_CODES.MVB_LockerEntry);
--    fallback 25134.
do
	local mvbCode = "25134"
	local src = "fallback"
	pcall(function()
		local det = script.Parent:FindFirstChild("RacDetails")
		if det and det:IsA("LuaSourceContainer") then
			local m = string.match(det.Source, 'MVB_LockerEntry%s*=%s*"(%d+)"')
			if m then mvbCode = m; src = "RacDetails.Source" end
		end
	end)
	-- officenote-1 (Gabe, Dec 23 2026): the note is NOT inside Jay's office. It lies on the office suite floor right
	-- outside the opening into Jay's room, in front of the new whiteboard on the suite's south wall (the shared wall,
	-- office-side face Z = wallNorthZ, measured ~-105.40). Spot X 134.6 (under the whiteboard, clear of the opening
	-- X 123.5..128.5 and its jambs), Z = wall face + 1.0 (~-104.4): inside the suite (suite Z ~-105.4..-54.6).
	local x = 134.6
	local z = wallNorthZ + 1.0
	-- floor = y0 (measured suite floor) + 0.06 carpet; the note is 0.02 thick, centre 0.015 above the carpet
	local fyo = y0 + 0.06
	local hidden = P(office, "HiddenLockerNote", Vector3.new(0.7, 0.02, 0.55), CFrame.new(x, fyo + 0.015, z) * CFrame.Angles(0, math.rad(14), 0), C.Paper)
	hidden.CanCollide = false
	hidden.CanQuery = true
	local hg = gui(hidden, Enum.NormalId.Top, 160)
	text(hg, "mvb locker\n" .. mvbCode, Color3.fromRGB(30, 30, 60), Enum.Font.IndieFlower)
	local pr = Instance.new("ProximityPrompt")
	pr.Name = "ReadHiddenNote"
	pr.ActionText = "Read"
	pr.ObjectText = "Scrap of paper"
	pr.HoldDuration = 0
	pr.MaxActivationDistance = 5
	pr.RequiresLineOfSight = true
	pr.Parent = hidden
	local bb = nil
	pr.Triggered:Connect(function(pl)
		if bb then bb:Destroy() end
		bb = Instance.new("BillboardGui")
		bb.Name = "HiddenNoteRead"
		bb.Size = UDim2.fromScale(3.2, 1.1)
		bb.StudsOffset = Vector3.new(0, 1.6, 0)
		bb.LightInfluence = 1
		bb.AlwaysOnTop = false
		bb.MaxDistance = 12
		bb.Adornee = hidden
		bb.Parent = hidden
		local tl = Instance.new("TextLabel")
		tl.BackgroundColor3 = Color3.fromRGB(214, 206, 180)
		tl.BackgroundTransparency = 0.1
		tl.Size = UDim2.fromScale(1, 1)
		tl.TextScaled = true
		tl.Font = Enum.Font.IndieFlower
		tl.TextColor3 = Color3.fromRGB(30, 30, 60)
		tl.Text = "men's vb locker room: " .. mvbCode
		tl.Parent = bb
		local mine = bb
		task.delay(6, function() if mine and mine.Parent then mine:Destroy() end end)
	end)
	hidden:SetAttribute("RacMvbHintOfficeOutsideJay", true) -- officenote-1
	print(("RACCODE|MENSLOCKER|hint=officeoutsidejay|code=%s|src=%s|at=%.2f,%.2f,%.2f"):format(mvbCode, src, x, fyo + 0.015, z)) -- officenote-1
	workspace:SetAttribute("RacMvbCode", mvbCode) -- WOR-42 hints: laundry note reads the same code
end
-- golfsign-1 (Gabe, Dec 23 2026 11:40 AM PT): golf safe colour-order sign in the office suite, just outside Jay's office.
-- Order read from workspace attribute RacGolfSafeSeq (published by RacGolfSafe as comma-separated names, e.g.
-- "Red,Blue,Green,Yellow"; ReplicatedStorage attribute as fallback). Never hardcoded. Waits for it with
-- GetAttributeChangedSignal (timeout 120 s) and redraws if it changes.
-- golfsign-2 (Gabe, 11:44 AM PT): "Have it go right and replace the whiteboard." The MvbCodeWhiteboard is removed and
-- the sign takes its spot at eye height: centre (134.8, y0 + 5.0), 5.2 wide x 2.6 tall (X 132.2..137.4, Y 3.7..6.3),
-- flush on the suite-side wall finish (face ~-105.33), facing +Z. Clear of the RoomSign (ends X 131.15) and the photo
-- frame (starts X 138.99). The HiddenLockerNote on the floor below still gives the MVB code.
-- SurfaceGui LightInfluence 1, no glow, no Neon, no lights. Parented in the Office folder.
do
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local SWATCH = {
		Red = Color3.fromRGB(186, 28, 28),
		Blue = Color3.fromRGB(28, 78, 196),
		Green = Color3.fromRGB(30, 150, 60),
		Yellow = Color3.fromRGB(244, 202, 30),
	}
	local function parseSeq(s)
		if type(s) ~= "string" then return nil end
		local out = {}
		for name in string.gmatch(s, "[^,%s]+") do
			local key = string.upper(string.sub(name, 1, 1)) .. string.lower(string.sub(name, 2))
			if not SWATCH[key] then return nil end
			table.insert(out, key)
		end
		if #out ~= 4 then return nil end
		return out
	end
	local function currentSeq()
		return parseSeq(workspace:GetAttribute("RacGolfSafeSeq")) or parseSeq(ReplicatedStorage:GetAttribute("RacGolfSafeSeq"))
	end

	local sign = Instance.new("Model")
	sign.Name = "GolfCartOrderSign"
	sign.Parent = office
	local face = wallNorthZ
	local rp = RaycastParams.new()
	rp.FilterType = Enum.RaycastFilterType.Exclude
	rp.FilterDescendantsInstances = { clueFolder }
	local hit = workspace:Raycast(Vector3.new(134.8, y0 + 5.0, wallNorthZ + 3.0), Vector3.new(0, 0, -4.5), rp)
	if hit and hit.Normal.Z > 0.8 and math.abs(hit.Position.Z - wallNorthZ) < 0.6 then
		face = hit.Position.Z
	end
	local sw, sh, st = 5.2, 2.6, 0.04
	local scx, scy = 134.8, y0 + 5.0
	local board = P(sign, "Board", Vector3.new(sw, sh, st), CFrame.new(scx, scy, face + st / 2 + 0.005) * CFrame.Angles(0, math.pi, 0), Color3.fromRGB(214, 206, 184), M.SmoothPlastic, false)
	board.CanCollide = false
	board.CanQuery = false
	local sg = gui(board, Enum.NormalId.Front, 80) -- LightInfluence 1
	local rows = Instance.new("Frame")
	rows.Name = "Rows"
	rows.BackgroundTransparency = 1
	rows.Size = UDim2.fromScale(1, 1)
	rows.Parent = sg

	local function clearRows()
		for _, c in ipairs(rows:GetChildren()) do c:Destroy() end
	end
	local function draw(seq)
		clearRows()
		local head = Instance.new("TextLabel")
		head.Name = "Heading"
		head.BackgroundTransparency = 1
		head.Position = UDim2.fromScale(0.05, 0.03)
		head.Size = UDim2.fromScale(0.9, 0.2)
		head.Font = Enum.Font.PermanentMarker
		head.TextScaled = true
		head.TextColor3 = Color3.fromRGB(30, 30, 36)
		head.Text = "golf cart order?"
		head.Parent = rows
		if not seq then
			local w = Instance.new("TextLabel")
			w.Name = "Waiting"
			w.BackgroundTransparency = 1
			w.Position = UDim2.fromScale(0.05, 0.4)
			w.Size = UDim2.fromScale(0.9, 0.2)
			w.Font = Enum.Font.IndieFlower
			w.TextScaled = true
			w.TextColor3 = Color3.fromRGB(60, 60, 66)
			w.Text = "..."
			w.Parent = rows
			return
		end
		for i, name in ipairs(seq) do
			local yTop = 0.25 + (i - 1) * 0.185
			local num = Instance.new("TextLabel")
			num.Name = "Step" .. i
			num.BackgroundTransparency = 1
			num.Position = UDim2.fromScale(0.08, yTop)
			num.Size = UDim2.fromScale(0.1, 0.17)
			num.Font = Enum.Font.PermanentMarker
			num.TextScaled = true
			num.TextXAlignment = Enum.TextXAlignment.Right
			num.TextColor3 = Color3.fromRGB(30, 30, 36)
			num.Text = tostring(i) .. "."
			num.Parent = rows
			local word = Instance.new("TextLabel")
			word.Name = "Colour" .. i
			word.BackgroundTransparency = 1
			word.Position = UDim2.fromScale(0.22, yTop)
			word.Size = UDim2.fromScale(0.42, 0.17)
			word.Font = Enum.Font.PermanentMarker
			word.TextScaled = true
			word.TextXAlignment = Enum.TextXAlignment.Left
			word.TextColor3 = Color3.fromRGB(30, 30, 36)
			word.Text = string.lower(name)
			word.Parent = rows
			local swatch = Instance.new("Frame")
			swatch.Name = "Swatch" .. i
			swatch.BorderSizePixel = 0
			swatch.Position = UDim2.fromScale(0.68, yTop + 0.015)
			swatch.Size = UDim2.fromScale(0.2, 0.14)
			swatch.BackgroundColor3 = SWATCH[name]
			swatch.Parent = rows
			local stroke = Instance.new("UIStroke")
			stroke.Color = Color3.fromRGB(30, 30, 30)
			stroke.Thickness = 1.5
			stroke.Parent = swatch
		end
	end

	draw(currentSeq())
	local function refresh()
		local seq = currentSeq()
		draw(seq)
		print(("RACGOLF|SIGN|GolfCartOrderSign|%s|at=%.2f,%.2f,%.2f|size=%.2fx%.2f|wall=suite south faceZ=%.2f"):format(
			seq and "order shown" or "waiting for RacGolfSafeSeq", board.Position.X, board.Position.Y, board.Position.Z, sw, sh, face))
	end
	refresh()
	task.spawn(function()
		if not currentSeq() then
			local wake = Instance.new("BindableEvent")
			local w1 = workspace:GetAttributeChangedSignal("RacGolfSafeSeq"):Connect(function() wake:Fire() end)
			local w2 = ReplicatedStorage:GetAttributeChangedSignal("RacGolfSafeSeq"):Connect(function() wake:Fire() end)
			local t0 = os.clock()
			while not currentSeq() and os.clock() - t0 < 120 do
				task.delay(0.5, function() wake:Fire() end) -- also re-checks the 120 s timeout
				wake.Event:Wait()
			end
			w1:Disconnect()
			w2:Disconnect()
			wake:Destroy()
			if currentSeq() then refresh() else print("RACGOLF|SIGN|GolfCartOrderSign|RacGolfSafeSeq not set after 120 s; sign shows heading only") end
		end
		workspace:GetAttributeChangedSignal("RacGolfSafeSeq"):Connect(refresh)
		ReplicatedStorage:GetAttributeChangedSignal("RacGolfSafeSeq"):Connect(refresh)
	end)
end
do
	local keepQuery = { Keypad = true, Slab = true, Lever = true, PanelPull = true }
	local qOff = 0
	for _, d in ipairs(root:GetDescendants()) do
		if d:IsA("BasePart") and not d.CanCollide and d.CanQuery and not keepQuery[d.Name]
			and not d:FindFirstChildOfClass("ProximityPrompt")
			and not d:FindFirstChildOfClass("PathfindingModifier") then
			d.CanQuery = false
			qOff += 1
		end
	end
	print(("NE2|PERF|deco CanQuery off=%d"):format(qOff))
end
workspace:SetAttribute("RacNE2Ready", true)
root:SetAttribute("NE2Ready", true) -- RacNorthEast2Jay.server.lua waits for this
print("NE2|READY NE2Ready=true on " .. root:GetFullName())
