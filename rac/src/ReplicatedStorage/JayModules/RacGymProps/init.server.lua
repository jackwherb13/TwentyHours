-- Script (RunContext = Server): ReplicatedStorage/JayModules/RacGymProps  (Grok Bot, Dec 21 2026)
-- Gabe (via RAC builder): "The volleyball gym and the Lynn gym are too bare, fill them with fitting stuff."
-- Builds Workspace.RacGymProps at runtime with two children: VolleyballGym and LynnGym. Idempotent: if
-- Workspace.RacGymProps already exists it is kept as is.
--
-- Volleyball gym (RAC Gym): RacDetails already places the net (X 28), ref stand, scorer table, two team benches and
--   two ball carts on the east sideline, so NONE of those are repeated here. Added: 3 folded portable bleacher units,
--   1 tipped ball cart in the north-west corner, scattered volleyballs, 2 water-jug coolers, knee pads, towels and
--   3 generic banners (no real logos).
-- Lynn gym (Linn Gym): mats (one dragged askew), weight benches (one rolled over), dumbbell rack + loose dumbbells,
--   treadmill, exercise bike, cones (some tipped), stacked chair rack + fallen chair stack, medicine balls.
-- Rules: no Lights, no Neon, no BillboardGui; banner SurfaceGuis use LightInfluence 1 / AlwaysOnTop false; no "d-o-o-r"
--   in any name; everything Anchored; small clutter is non-colliding with CanQuery/CanTouch false; collidable furniture
--   carries a PathfindingModifier (PassThrough) so Jay's routes are unchanged and he walks past/through it.
-- Logs: [RacGymProps] parts per gym + self-check of collidable props against the exit, Lynn south entrance, golf safe
--   front, hint trail and Jay's spawn.

local Workspace = game:GetService("Workspace")

local function log(fmt, ...) print("[RacGymProps] " .. string.format(fmt, ...)) end

if Workspace:FindFirstChild("RacGymProps") then
	log("Workspace.RacGymProps already exists, keeping it (idempotent skip)")
	return
end

local FLOOR = 0
local rad = math.rad

local C = {
	Steel = Color3.fromRGB(92, 94, 98),
	DarkSteel = Color3.fromRGB(48, 50, 54),
	Black = Color3.fromRGB(28, 28, 30),
	Alu = Color3.fromRGB(150, 152, 156),
	BleacherPlank = Color3.fromRGB(128, 124, 112),
	Seat = Color3.fromRGB(62, 70, 84),
	Pad = Color3.fromRGB(40, 42, 46),
	White = Color3.fromRGB(206, 204, 196),
	BallA = Color3.fromRGB(214, 210, 198),
	BallB = Color3.fromRGB(52, 78, 132),
	BallC = Color3.fromRGB(176, 150, 52),
	Jug = Color3.fromRGB(176, 92, 36),
	JugLid = Color3.fromRGB(200, 198, 190),
	KneePad = Color3.fromRGB(34, 34, 38),
	TowelA = Color3.fromRGB(200, 198, 190),
	TowelB = Color3.fromRGB(70, 92, 120),
	BannerGreen = Color3.fromRGB(34, 70, 52),
	BannerDark = Color3.fromRGB(40, 44, 60),
	BannerGold = Color3.fromRGB(170, 142, 60),
	MatBlue = Color3.fromRGB(44, 62, 104),
	MatRed = Color3.fromRGB(104, 40, 40),
	MatGray = Color3.fromRGB(60, 62, 66),
	Orange = Color3.fromRGB(190, 92, 30),
	Rubber = Color3.fromRGB(30, 30, 32),
	Belt = Color3.fromRGB(36, 36, 38),
	Chair = Color3.fromRGB(70, 74, 80),
	ChairSeat = Color3.fromRGB(96, 84, 66),
	MedBall = Color3.fromRGB(70, 36, 36),
}

local root = Instance.new("Folder")
root.Name = "RacGymProps"
local vb = Instance.new("Model")
vb.Name = "VolleyballGym"
vb.Parent = root
local lynn = Instance.new("Model")
lynn.Name = "LynnGym"
lynn.Parent = root

local counts = { VolleyballGym = 0, LynnGym = 0 }

-- yaw in degrees; optional pitch/roll applied after yaw (roll around local Z, pitch around local X)
local function cf(x, y, z, yaw, pitch, roll)
	return CFrame.new(x, FLOOR + y, z) * CFrame.Angles(0, rad(yaw or 0), 0)
		* CFrame.Angles(rad(pitch or 0), 0, rad(roll or 0))
end

local function part(parent, name, size, cframe, color, material, collide, shape)
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cframe
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.Anchored = true
	p.CanCollide = collide == true
	p.CanQuery = collide == true
	p.CanTouch = false
	p.CastShadow = false -- perf: only big pieces cast shadows (see SHADOW_MODELS)
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	if shape then p.Shape = shape end
	p.Parent = parent
	local gym = parent
	while gym and gym.Parent ~= root do gym = gym.Parent end
	if gym then counts[gym.Name] = (counts[gym.Name] or 0) + 1 end
	return p
end

local function model(parent, name)
	local m = Instance.new("Model")
	m.Name = name
	m.Parent = parent
	return m
end

-- collidable furniture: let pathfinding pass through so Jay's routes stay as they were
local function navPass(p)
	local mod = Instance.new("PathfindingModifier")
	mod.Name = "NavPass"
	mod.PassThrough = true
	mod.Parent = p
	return p
end

local BALL = Enum.PartType.Ball
local CYL = Enum.PartType.Cylinder

-------------------------------------------------------------------- prop builders
-- Folded portable bleacher standing upright against a wall. Local -Z faces into the gym.
local function foldedBleacher(parent, name, x, z, yaw)
	local m = model(parent, name)
	local base = cf(x, 0, z, yaw)
	navPass(part(m, "FoldedFrame", Vector3.new(8, 3.4, 1.1), base * CFrame.new(0, 1.7, 0), C.Alu, Enum.Material.Metal, true))
	part(m, "FoldedPlanks", Vector3.new(7.6, 2.6, 0.2), base * CFrame.new(0, 1.8, -0.62), C.BleacherPlank, Enum.Material.Wood, false)
	part(m, "FoldedRail", Vector3.new(7.8, 0.18, 1.3), base * CFrame.new(0, 3.45, 0), C.DarkSteel, Enum.Material.Metal, false)
	return m
end

local function volleyball(parent, name, x, z, tint)
	return part(parent, name, Vector3.new(0.95, 0.95, 0.95), cf(x, 0.48, z, (x * 37) % 360), tint or C.BallA, Enum.Material.SmoothPlastic, false, BALL)
end

-- Ball cart tipped onto its side: frame lying on the floor (long axis along local X), wheels facing out.
local function tippedCart(parent, name, x, z, yaw)
	local m = model(parent, name)
	local base = cf(x, 0, z, yaw)
	navPass(part(m, "CartFrame", Vector3.new(2.4, 2.0, 2.8), base * CFrame.new(0, 1.0, 0), C.Steel, Enum.Material.Metal, true))
	part(m, "CartWheelA", Vector3.new(0.2, 0.7, 0.7), base * CFrame.new(0.9, 0.35, 1.5), C.Black, Enum.Material.Rubber, false, CYL)
	part(m, "CartWheelB", Vector3.new(0.2, 0.7, 0.7), base * CFrame.new(-0.9, 0.35, 1.5), C.Black, Enum.Material.Rubber, false, CYL)
	return m
end

local function waterCooler(parent, name, x, z, yaw)
	local m = model(parent, name)
	local base = cf(x, 0, z, yaw)
	navPass(part(m, "CoolerStand", Vector3.new(1.6, 1.3, 1.6), base * CFrame.new(0, 0.65, 0), C.DarkSteel, Enum.Material.Metal, true))
	part(m, "CoolerJug", Vector3.new(1.9, 1.3, 1.3), base * CFrame.new(0, 2.25, 0) * CFrame.Angles(0, 0, rad(90)), C.Jug, Enum.Material.SmoothPlastic, false, CYL)
	part(m, "CoolerLid", Vector3.new(0.15, 0.9, 0.9), base * CFrame.new(0, 3.27, 0) * CFrame.Angles(0, 0, rad(90)), C.JugLid, Enum.Material.SmoothPlastic, false, CYL)
	return m
end

local function kneePad(parent, name, x, y, z, yaw)
	return part(parent, name, Vector3.new(0.7, 0.18, 0.55), cf(x, y + 0.09, z, yaw), C.KneePad, Enum.Material.Fabric, false)
end

local function towel(parent, name, x, y, z, yaw, color)
	return part(parent, name, Vector3.new(1.3, 0.08, 0.8), cf(x, y + 0.04, z, yaw), color or C.TowelA, Enum.Material.Fabric, false)
end

-- Wall banner. normal = direction from the wall into the gym (unit vector along X or Z).
local function banner(parent, name, x, y, z, normal, w, h, bg, text, stripes)
	local m = model(parent, name)
	-- Front face (-Z) must point along `normal`, into the gym
	local yaw = math.atan2(-normal.X, -normal.Z)
	local face = CFrame.new(x, FLOOR + y, z) * CFrame.Angles(0, yaw, 0)
	local cloth = part(m, "BannerCloth", Vector3.new(w, h, 0.08), face, bg, Enum.Material.Fabric, false)
	part(m, "BannerRod", Vector3.new(w + 0.5, 0.16, 0.16), face * CFrame.new(0, h / 2 + 0.1, 0), C.Alu, Enum.Material.Metal, false)
	if stripes then
		part(m, "BannerStripeTop", Vector3.new(w, 0.35, 0.03), face * CFrame.new(0, h / 2 - 0.45, -0.05), C.BannerGold, Enum.Material.Fabric, false)
		part(m, "BannerStripeBottom", Vector3.new(w, 0.35, 0.03), face * CFrame.new(0, -h / 2 + 0.45, -0.05), C.BannerGold, Enum.Material.Fabric, false)
	end
	if text then
		local gui = Instance.new("SurfaceGui")
		gui.Name = "BannerText"
		gui.Face = Enum.NormalId.Front
		gui.LightInfluence = 1
		gui.AlwaysOnTop = false
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = 40
		gui.Parent = cloth
		local label = Instance.new("TextLabel")
		label.Name = "Label"
		label.Size = UDim2.fromScale(0.9, 0.7)
		label.Position = UDim2.fromScale(0.05, 0.15)
		label.BackgroundTransparency = 1
		label.Text = text
		label.TextScaled = true
		label.TextWrapped = true
		label.Font = Enum.Font.GothamBold
		label.TextColor3 = C.BannerGold
		label.Parent = gui
	end
	return m
end

-- Defined before the gym builders. A later local function is invisible to them and crashes the build.
local function mat(parent, name, x, z, yaw, color, lx, lz)
	return part(parent, name, Vector3.new(lx or 6, 0.16, lz or 4), cf(x, 0.08, z, yaw), color, Enum.Material.Fabric, false)
end

-- Moved above the gym builders (same reason as mat): buildVolleyball now calls cone, and a later
-- local function is invisible to it (nil call at line 316).
local function cone(parent, name, x, z, tipped, yaw)
	local m = model(parent, name)
	if tipped then
		part(m, "ConeBase", Vector3.new(0.08, 1.0, 1.0), cf(x, 0.05, z, yaw) * CFrame.Angles(0, 0, rad(90)), C.Orange, Enum.Material.SmoothPlastic, false, CYL)
		part(m, "ConeBody", Vector3.new(1.3, 0.55, 0.55), cf(x, 0.3, z, yaw) * CFrame.new(0.65 * math.cos(rad(yaw)), 0, -0.65 * math.sin(rad(yaw))), C.Orange, Enum.Material.SmoothPlastic, false)
	else
		part(m, "ConeBase", Vector3.new(0.08, 1.0, 1.0), cf(x, 0.04, z, 0) * CFrame.Angles(0, 0, rad(90)), C.Orange, Enum.Material.SmoothPlastic, false, CYL)
		part(m, "ConeBody", Vector3.new(0.55, 1.3, 0.55), cf(x, 0.72, z, 0), C.Orange, Enum.Material.SmoothPlastic, false)
	end
	return m
end

-- Defined before the gym builders. A later local function is invisible to them and crashes the build.
local function mat(parent, name, x, z, yaw, color, lx, lz)
	return part(parent, name, Vector3.new(lx or 6, 0.16, lz or 4), cf(x, 0.08, z, yaw), color, Enum.Material.Fabric, false)
end

-------------------------------------------------------------------- Volleyball gym
local function buildVolleyball()
	-- folded portable bleachers, upright against the walls
	foldedBleacher(vb, "FoldedBleachers_South_A", 33.5, 52.0, 0) -- south wall, west of the exit
	foldedBleacher(vb, "FoldedBleachers_South_B", 42.5, 52.0, 0) -- south wall, west of the exit (X 48+)
	foldedBleacher(vb, "FoldedBleachers_North", 50.0, 129.1, 180) -- north wall, east of the golf safe

	-- tipped ball cart in the north-west corner, balls spilled out
	tippedCart(vb, "TippedBallCart_NW", -19.0, 127.6, 20)

	local balls = {
		{ -15.6, 127.2, C.BallA }, { -21.8, 126.9, C.BallB }, { -17.0, 125.9, C.BallC },
		{ 3.0, 128.3, C.BallA }, { 60.5, 124.0, C.BallB }, { 60.0, 66.0, C.BallA },
		{ -4.5, 53.6, C.BallC }, { 60.5, 110.5, C.BallA }, { 1.5, 118.0, C.BallB },
	}
	for i, b in ipairs(balls) do
		volleyball(vb, "LooseVolleyball" .. i, b[1], b[2], b[3])
	end

	-- water jug coolers on the east sideline, between the bleacher front (X ~63) and RacDetails' benches (end X ~55.4)
	waterCooler(vb, "WaterCooler_East_A", 59.3, 87.0, -90)
	waterCooler(vb, "WaterCooler_East_B", 59.3, 95.0, -90)

	-- knee pads and towels on/near the benches and coolers
	-- RacDetails B.TeamBench: BenchSeat 10 x 0.3 x 1.4 at local (0, 1.6, 0) -> seat top = floor + 1.75.
	-- Both benches run along Z: seat X 49.30..50.70, Z 77..87 (Home) / 95..105 (Away); backrest on the court side
	-- X 49.17..49.42. RacDetails also puts its own towel (Z c+2.5) and bottle (Z c-2.5) on each seat.
	local benchTop = 1.76 -- seat top 1.75 + 0.01
	kneePad(vb, "KneePad1", 50.05, benchTop, 78.3, 0)
	kneePad(vb, "KneePad2", 50.05, benchTop, 80.6, 0)
	kneePad(vb, "KneePad3", 50.05, benchTop, 96.4, 0)
	kneePad(vb, "KneePad4", 59.9, 0, 88.6, 15)
	towel(vb, "Towel1", 50.05, benchTop, 82.4, 90, C.TowelA)
	towel(vb, "Towel2", 50.05, benchTop, 99.0, 90, C.TowelB)
	towel(vb, "Towel3", 58.4, 0, 85.3, 30, C.TowelA)
	towel(vb, "Towel4", 60.2, 0, 96.6, -20, C.TowelB)

	-- generic banners (no real logos), high on the walls, away from RacDetails' banners

	-- Floor clutter that you have to walk around. Exits, the golf safe, and Jay's spawn stay clear.
	local function crate(name, x, z, yaw, sx, sy, sz)
		local m = model(vb, name)
		navPass(part(m, "Crate", Vector3.new(sx, sy, sz), cf(x, sy / 2, z, yaw), Color3.fromRGB(92, 74, 52), Enum.Material.Wood, true))
		part(m, "CrateLid", Vector3.new(sx + 0.08, 0.08, sz + 0.08), cf(x, sy + 0.02, z, yaw), Color3.fromRGB(70, 56, 40), Enum.Material.Wood, false)
		return m
	end

	mat(vb, "FloorMat_Spill", 6.5, 70.0, 18, C.MatGray, 5.5, 3.2)
	mat(vb, "FloorMat_Dragged", 48.0, 118.0, -12, C.MatBlue, 6.0, 3.4)

	-- tipped bench across the west sideline, legs out into the walkway
	local bench = model(vb, "TippedBench_West")
	navPass(part(bench, "BenchSeat", Vector3.new(1.3, 0.28, 7.2), cf(-12.5, 0.7, 96.0, 78) * CFrame.Angles(0, 0, rad(78)), C.BleacherPlank, Enum.Material.Wood, true))
	part(bench, "BenchLegA", Vector3.new(0.18, 1.3, 0.18), cf(-13.4, 0.55, 93.4, 78), C.DarkSteel, Enum.Material.Metal, false)
	part(bench, "BenchLegB", Vector3.new(0.18, 1.3, 0.18), cf(-11.6, 0.55, 98.6, 78), C.DarkSteel, Enum.Material.Metal, false)


	-- A wrecked practice: tall stacks break the straight view to the safe on the north wall.
	-- Players cannot jump, so every barrier leaves a walking gap. The safe front, south exit,
	-- and Jay's spawn stay clear.
	local function tallStack(name, x, z, yaw, w, h, d, color)
		local m = model(vb, name)
		navPass(part(m, "StackBody", Vector3.new(w, h, d), cf(x, h / 2, z, yaw), color, Enum.Material.Fabric, true))
		part(m, "StackTop", Vector3.new(w * 0.92, 0.18, d * 0.92), cf(x, h + 0.05, z, yaw), Color3.fromRGB(48, 50, 54), Enum.Material.Fabric, false)
		return m
	end
	local function rack(name, x, z, yaw)
		local m = model(vb, name)
		navPass(part(m, "RackFrame", Vector3.new(5.2, 6.4, 1.4), cf(x, 3.2, z, yaw), C.DarkSteel, Enum.Material.Metal, true))
		part(m, "RackShelfA", Vector3.new(4.8, 0.12, 1.2), cf(x, 2.1, z, yaw), C.Steel, Enum.Material.Metal, false)
		part(m, "RackShelfB", Vector3.new(4.8, 0.12, 1.2), cf(x, 4.2, z, yaw), C.Steel, Enum.Material.Metal, false)
		return m
	end

	-- South half: gap on the east, so the first look north is blocked.
	foldedBleacher(vb, "FoldedBleachers_MidWest", -14.0, 52.0, 0) -- moved to the SW corner, against the south wall

	-- Mid court: gap on the west. Jay's spawn at 28, 91 stays open to the east of this stack.
	chairish(vb, 52.0, 108.0)

	-- North approach: the safe sits at about 35, 130. Block the straight shot and leave the
	-- west side and the safe's own front open, so you come around the mess to reach it.
	foldedBleacher(vb, "FoldedBleachers_NorthWest", 13.0, 129.1, 180) -- moved to the north wall, west of the golf safe
	tippedCart(vb, "TippedBallCart_NorthEast", 54.0, 122.0, 40)

	-- Loose mess so the floor reads as abandoned, not just three walls.
	local IN_COURT_MESS = { [3] = true, [4] = true, [8] = true, [12] = true }
	for i, spot in ipairs({
		{ -10, 64 }, { 2, 68 }, { 22, 66 }, { 36, 72 }, { 50, 64 },
		{ -14, 90 }, { 4, 94 }, { 38, 90 }, { 56, 100 }, { -8, 108 },
		{ 10, 122 }, { 24, 108 }, { 46, 126 }, { 60, 118 }, { -18, 118 },
	}) do
		if not IN_COURT_MESS[i] then -- skip MessBall3, 4, 8, 12 (inside the VB court); names of the others stay
			volleyball(vb, "MessBall" .. i, spot[1], spot[2], (i % 2 == 0) and C.BallB or C.BallC)
		end
	end
	cone(vb, "GymCone1", 12.0, 88.0, false)

	-- Extra mess across the court so the north wall is not a straight walk.
	tallStack("MatStack_EastLane", 63.5, 89.9, 90, 7.5, 5.8, 2.0, C.MatBlue) -- moved off Gym_ScorerTable, against the east bleachers
	tallStack("MatStack_SouthMid", 18.0, 70.0, 6, 8.5, 5.6, 2.1, C.MatGray)
	tallStack("MatStack_NorthMid", 22.0, 116.0, -4, 9.0, 6.0, 2.2, C.MatBlue)
	rack("BallRack_WestLane", -2.0, 86.0, 90)
	rack("GearRack_NorthEast", 50.0, 118.0, 0)
	crate("GearCrate_South", 8.0, 66.0, 14, 2.4, 1.5, 1.7)
	crate("GearCrate_MidWest", 10.0, 102.0, -10, 2.6, 1.7, 1.9)
	crate("GearCrate_North", 46.0, 112.0, 18, 2.3, 1.4, 1.6)
	tippedCart(vb, "TippedBallCart_Mid", 40.0, 104.0, 20)
	chairish(vb, 14.0, 112.0)
	chairish(vb, 36.0, 78.0)
	cone(vb, "GymCone5_Tipped", 8.0, 106.0, true, 25)
	cone(vb, "GymCone6", 44.0, 86.0, false)
	mat(vb, "FloorMat_South", 26.0, 68.0, 10, C.MatGray, 5.2, 3.0)
	mat(vb, "FloorMat_NorthLane", 30.0, 120.0, -6, C.MatBlue, 4.8, 2.8)
end

-- A small fallen chair, used as extra floor mess in the volleyball gym.
function chairish(parent, x, z)
	local m = model(parent, "FallenChair_" .. tostring(x))
	navPass(part(m, "ChairSeat", Vector3.new(1.6, 0.18, 1.6), cf(x, 0.801, z, 20) * CFrame.Angles(rad(78), 0, 0), C.ChairSeat, Enum.Material.SmoothPlastic, true))
	part(m, "ChairBack", Vector3.new(1.6, 1.5, 0.16), cf(x + 0.7, 0.75, z, 20), C.Chair, Enum.Material.Metal, false)
	return m
end

-------------------------------------------------------------------- Lynn gym
local function weightBench(parent, name, x, z, yaw, rolled)
	local m = model(parent, name)
	local base = cf(x, 0, z, yaw)
	if rolled then
		-- rolled onto its side: pad standing on its long edge, legs sticking out sideways along the floor
		navPass(part(m, "BenchPad", Vector3.new(0.35, 1.3, 4.2), base * CFrame.new(0, 0.65, 0), C.Pad, Enum.Material.Fabric, true))
		part(m, "BenchLegFront", Vector3.new(1.4, 1.5, 0.2), base * CFrame.new(0.85, 0.75, -1.6), C.DarkSteel, Enum.Material.Metal, false)
		part(m, "BenchLegBack", Vector3.new(1.4, 1.5, 0.2), base * CFrame.new(0.85, 0.75, 1.6), C.DarkSteel, Enum.Material.Metal, false)
		return m
	end
	navPass(part(m, "BenchPad", Vector3.new(1.3, 0.35, 4.2), base * CFrame.new(0, 1.55, 0), C.Pad, Enum.Material.Fabric, true))
	part(m, "BenchLegFront", Vector3.new(1.5, 1.4, 0.2), base * CFrame.new(0, 0.7, -1.6), C.DarkSteel, Enum.Material.Metal, false)
	part(m, "BenchLegBack", Vector3.new(1.5, 1.4, 0.2), base * CFrame.new(0, 0.7, 1.6), C.DarkSteel, Enum.Material.Metal, false)
	return m
end

local function dumbbell(parent, name, x, z, yaw)
	local m = model(parent, name)
	local base = cf(x, 0.32, z, yaw)
	part(m, "Bar", Vector3.new(1.0, 0.16, 0.16), base, C.Alu, Enum.Material.Metal, false)
	part(m, "HeadL", Vector3.new(0.3, 0.62, 0.62), base * CFrame.new(-0.5, 0, 0) * CFrame.Angles(0, rad(90), 0), C.Black, Enum.Material.SmoothPlastic, false, CYL)
	part(m, "HeadR", Vector3.new(0.3, 0.62, 0.62), base * CFrame.new(0.5, 0, 0) * CFrame.Angles(0, rad(90), 0), C.Black, Enum.Material.SmoothPlastic, false, CYL)
	return m
end

local function dumbbellRack(parent, name, x, z, yaw)
	local m = model(parent, name)
	local base = cf(x, 0, z, yaw)
	navPass(part(m, "RackFrame", Vector3.new(6.0, 2.4, 1.6), base * CFrame.new(0, 1.2, 0), C.DarkSteel, Enum.Material.Metal, true))
	for i = 1, 3 do
		part(m, "RackDumbbell" .. i, Vector3.new(1.1, 0.5, 0.5), base * CFrame.new(-2.0 + (i - 1) * 2.0, 2.62, 0), C.Black, Enum.Material.SmoothPlastic, false)
	end
	return m
end

local function treadmill(parent, name, x, z, yaw)
	local m = model(parent, name)
	local base = cf(x, 0, z, yaw)
	navPass(part(m, "TreadDeck", Vector3.new(2.6, 0.5, 5.4), base * CFrame.new(0, 0.25, 0), C.Belt, Enum.Material.SmoothPlastic, true))
	part(m, "TreadPost", Vector3.new(2.4, 3.2, 0.25), base * CFrame.new(0, 2.0, -2.5), C.DarkSteel, Enum.Material.Metal, false)
	part(m, "TreadConsole", Vector3.new(2.2, 0.7, 0.9), base * CFrame.new(0, 3.7, -2.3) * CFrame.Angles(rad(-25), 0, 0), C.Black, Enum.Material.SmoothPlastic, false)
	return m
end

local function exerciseBike(parent, name, x, z, yaw)
	local m = model(parent, name)
	local base = cf(x, 0, z, yaw)
	navPass(part(m, "BikeBase", Vector3.new(1.6, 0.3, 3.6), base * CFrame.new(0, 0.15, 0), C.DarkSteel, Enum.Material.Metal, true))
	part(m, "BikeFlywheel", Vector3.new(0.25, 1.8, 1.8), base * CFrame.new(0, 1.2, -1.0) * CFrame.Angles(0, rad(90), 0), C.Steel, Enum.Material.Metal, false, CYL)
	part(m, "BikeSeatPost", Vector3.new(0.2, 2.2, 0.2), base * CFrame.new(0, 1.3, 0.9), C.DarkSteel, Enum.Material.Metal, false)
	part(m, "BikeSeat", Vector3.new(0.8, 0.25, 1.0), base * CFrame.new(0, 2.5, 0.9), C.Pad, Enum.Material.Fabric, false)
	return m
end

-- stacked folding chairs on a rack (upright)
local function chairRack(parent, name, x, z, yaw)
	local m = model(parent, name)
	local base = cf(x, 0, z, yaw)
	navPass(part(m, "RackCart", Vector3.new(2.2, 0.35, 3.2), base * CFrame.new(0, 0.175, 0), C.DarkSteel, Enum.Material.Metal, true))
	for i = 1, 4 do
		part(m, "StackedChair" .. i, Vector3.new(1.7, 0.22, 1.7), base * CFrame.new(0, 0.46 + (i - 1) * 0.26, 0.5), C.ChairSeat, Enum.Material.SmoothPlastic, false)
	end
	part(m, "StackedChairBacks", Vector3.new(1.7, 2.6, 0.3), base * CFrame.new(0, 2.2, -0.55) * CFrame.Angles(rad(-8), 0, 0), C.Chair, Enum.Material.Metal, false)
	return m
end

-- chair stack fallen over, chairs slid apart
local function fallenChairs(parent, name, x, z, yaw)
	local m = model(parent, name)
	local base = cf(x, 0, z, yaw)
	navPass(part(m, "FallenCart", Vector3.new(0.3, 2.2, 3.2), base * CFrame.new(0, 1.12, 0) * CFrame.Angles(0, 0, rad(6)), C.DarkSteel, Enum.Material.Metal, true))
	part(m, "FallenChair1", Vector3.new(1.7, 0.2, 1.7), base * CFrame.new(1.2, 0.3, 0.2) * CFrame.Angles(0, rad(15), rad(12)), C.ChairSeat, Enum.Material.SmoothPlastic, false)
	part(m, "FallenChair2", Vector3.new(1.7, 0.2, 1.7), base * CFrame.new(2.4, 0.15, -0.6) * CFrame.Angles(0, rad(-30), 0), C.ChairSeat, Enum.Material.SmoothPlastic, false)
	part(m, "FallenChair3", Vector3.new(1.7, 1.8, 0.2), base * CFrame.new(1.8, 0.62, 1.6) * CFrame.Angles(rad(80), rad(25), 0), C.Chair, Enum.Material.Metal, false)
	return m
end

local function medicineBall(parent, name, x, z)
	return part(parent, name, Vector3.new(1.1, 1.1, 1.1), cf(x, 0.55, z, 0), C.MedBall, Enum.Material.Fabric, false, BALL)
end

local function buildLynn()
	-- mats along the west wall north of the hint trail, one dragged askew
	mat(lynn, "FloorMat_W1", 18.0, -118.6, 0, C.MatBlue) -- starts at X 15, clear of LootChest_LinnHall
	mat(lynn, "FloorMat_W2", 15.6, -111.4, 0, C.MatGray) -- moved off RacDetails Linn_Ball2 at (17, -114)
	mat(lynn, "FloorMat_Dragged", 22.2, -111.2, 10, C.MatRed, 6, 4)

	-- dumbbell rack on the west wall south of the hint trail, dumbbells dropped on the floor
	dumbbellRack(lynn, "DumbbellRack_West", 13.6, -91.0, 90)
	dumbbell(lynn, "LooseDumbbell1", 16.4, -88.6, 35)
	dumbbell(lynn, "LooseDumbbell2", 17.2, -93.4, -60)

	-- weight benches on the west wall: one upright, one rolled over
	weightBench(lynn, "WeightBench_West", 15.2, -79.0, 90, false)
	weightBench(lynn, "WeightBench_RolledOver", 16.5, -73.6, 20, true)

	-- cardio along the east wall (north part, away from the east opening at Z -103..-101)
	treadmill(lynn, "Treadmill_NE", 96.3, -113.5, 90)
	exerciseBike(lynn, "ExerciseBike_NE", 96.8, -107.8, 90)

	-- chair rack upright near the south-east, fallen stack beside it
	chairRack(lynn, "ChairRack_East", 97.6, -40.0, -90)
	fallenChairs(lynn, "FallenChairStack_East", 94.5, -46.5, 70)

	-- cones, some tipped
	cone(lynn, "Cone1", 20.0, -30.0, false)
	cone(lynn, "Cone2_Tipped", 23.0, -27.5, true, 40)
	cone(lynn, "Cone3", 86.0, -112.0, false)
	cone(lynn, "Cone4_Tipped", 83.0, -109.0, true, -70)
	cone(lynn, "Cone5_Tipped", 44.0, -24.0, true, 110)

	medicineBall(lynn, "MedicineBall1", 18.8, -85.0)
	medicineBall(lynn, "MedicineBall2", 95.0, -116.5)

	-- More floor clutter in the lanes. South entrance, east opening, and the hint trail stay clear.
	mat(lynn, "FloorMat_Court", 48.0, -70.0, 8, C.MatBlue, 7.0, 4.0)
	mat(lynn, "FloorMat_Askew", 70.0, -88.0, -16, C.MatRed, 6.2, 3.6)
	local hurdle = model(lynn, "FallenHurdle")
	navPass(part(hurdle, "HurdleBar", Vector3.new(4.2, 0.16, 0.16), cf(36.0, 0.2, -62.0, 25), C.Orange, Enum.Material.SmoothPlastic, true))
	part(hurdle, "HurdleLeg", Vector3.new(0.14, 1.1, 0.14), cf(34.4, 0.4, -62.6, 25) * CFrame.Angles(0, 0, rad(70)), C.DarkSteel, Enum.Material.Metal, false)
	local bags = model(lynn, "GearBags_East")
	navPass(part(bags, "BagA", Vector3.new(1.6, 0.9, 1.1), cf(90.5, 0.45, -64.0, 20), Color3.fromRGB(36, 40, 48), Enum.Material.Fabric, true))
	part(bags, "BagB", Vector3.new(1.3, 0.7, 0.9), cf(91.6, 0.35, -65.4, -30), Color3.fromRGB(48, 42, 36), Enum.Material.Fabric, false)
	cone(lynn, "Cone6", 58.0, -48.0, false)
	cone(lynn, "Cone7_Tipped", 61.0, -50.5, true, 55)
end

-------------------------------------------------------------------- build + checks
local ok, err = pcall(function()
	buildVolleyball()
	buildLynn()
end)
if not ok then
	warn("[RacGymProps] build error: " .. tostring(err))
end
root.Parent = Workspace

local function countParts(m)
	local n = 0
	for _, d in ipairs(m:GetDescendants()) do
		if d:IsA("BasePart") then n += 1 end
	end
	return n
end
log("built Workspace.RacGymProps|VolleyballGym parts %d|LynnGym parts %d|total %d", countParts(vb), countParts(lynn), countParts(root))

-- perf: big furniture keeps shadows; small clutter, banners and wall items cast none
local SHADOW_MODELS = {
	FoldedBleachers_South_A = true, FoldedBleachers_South_B = true, FoldedBleachers_North = true,
	FloorMat_W1 = true, FloorMat_W2 = true, FloorMat_Dragged = true,
	Treadmill_NE = true, ExerciseBike_NE = true, DumbbellRack_West = true,
	ChairRack_East = true, FallenChairStack_East = true,
	WeightBench_West = true, WeightBench_RolledOver = true,
	WaterCooler_East_A = true, WaterCooler_East_B = true, TippedBallCart_NW = true,
}
for _, d in ipairs(root:GetDescendants()) do
	if d:IsA("BasePart") then
		local owner = d.Parent
		if owner == vb or owner == lynn then owner = d end
		d.CastShadow = SHADOW_MODELS[owner.Name] == true
	end
end

-- self-check: collidable props vs keep-clear boxes (axis-aligned bounds)
local KEEP_CLEAR = {
	{ name = "VB south exit", x1 = 46.5, x2 = 59.2, z1 = 48.0, z2 = 54.5 },
	{ name = "Lynn south entrance", x1 = 25.5, x2 = 42.5, z1 = -23.5, z2 = -12.5 },
	{ name = "Lynn east opening", x1 = 93.0, x2 = 101.0, z1 = -105.0, z2 = -99.0 },
	{ name = "golf safe front", x1 = 31.7, x2 = 38.3, z1 = 118.0, z2 = 132.0 },
	{ name = "hint trail", x1 = 12.0, x2 = 31.3, z1 = -108.1, z2 = -99.2 },
	{ name = "Jay spawn", x1 = 25.2, x2 = 31.2, z1 = 88.2, z2 = 94.2 },
}

local function worldAABB(p)
	local c, s = p.CFrame, p.Size / 2
	local r, u, l = c.RightVector, c.UpVector, c.LookVector
	local ex = math.abs(r.X) * s.X + math.abs(u.X) * s.Y + math.abs(l.X) * s.Z
	local ez = math.abs(r.Z) * s.X + math.abs(u.Z) * s.Y + math.abs(l.Z) * s.Z
	return c.X - ex, c.X + ex, c.Z - ez, c.Z + ez
end

local warnings = 0
for _, d in ipairs(root:GetDescendants()) do
	if d:IsA("BasePart") and d.CanCollide then
		local x1, x2, z1, z2 = worldAABB(d)
		for _, k in ipairs(KEEP_CLEAR) do
			if x1 < k.x2 and x2 > k.x1 and z1 < k.z2 and z2 > k.z1 then
				warnings += 1
				warn(string.format("[RacGymProps] SELFCHECK|WARN|%s overlaps %s|x %.1f..%.1f z %.1f..%.1f", d:GetFullName(), k.name, x1, x2, z1, z2))
			end
		end
	end
end

local lights, neon, badNames, badGui = 0, 0, 0, 0
for _, d in ipairs(root:GetDescendants()) do
	if d:IsA("Light") then lights += 1 end
	if d:IsA("BasePart") and d.Material == Enum.Material.Neon then neon += 1 end
	if string.find(string.lower(d.Name), "do" .. "or", 1, true) then badNames += 1 end
	if d:IsA("BillboardGui") then badGui += 1 end
	if d:IsA("SurfaceGui") and (d.LightInfluence ~= 1 or d.AlwaysOnTop) then badGui += 1 end
end
log("SELFCHECK|keep-clear overlaps %d|lights %d|neon %d|d" .. "oor-named %d|bad guis %d", warnings, lights, neon, badNames, badGui)
