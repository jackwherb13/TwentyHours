-- Script (RunContext = Server): ReplicatedStorage/JayModules/RacGolfSafe  (added by Grok Bot, Dec 17 2026)
-- Gabe (8:03 AM PT): golf clubs quest: a safe that opens when colored buttons are pressed in order, plus a hint.
-- Gabe (8:42 AM PT): "I like how it works, I don't like how it looks. Make this safe bigger ... put it in the volleyball
-- gym. And ... I want the hint to be in the [Lynn Gym]. Put it like on a wall somewhere or on the floor. Make it
-- interesting how you have to like find the hint."
--
-- v2 (8:45 AM PT):
--   Workspace.RacGolfSafe     = big bank/armory vault safe (~5.4 W x 3.8 D x 7.6 H), in the RAC Gym (volleyball gym)
--                               against the far (north) wall at (35, 0, 129.9), facing -Z (south, into the court). Gabe 8:59 AM PT.
--   Workspace.RacGolfSafeHint = Lynn Gym clue trail: a tipped cone + scrap note on the floor point to 4 numbered
--                               colored floor-tape squares (1 YELLOW, 2 BLUE, 3 RED, 4 GREEN) that lead to the
--                               west wall, where torn tape strips and a scratched note finish the hint.
--   Both are baked .rbxmx models; this script ADOPTS them wherever Gabe moves them in Studio. It builds them itself
--   only if a model is missing. No restroom auto-fit any more.
-- Order: YELLOW, BLUE, RED, GREEN. No lights, no Neon, SurfaceGuis LightInfluence 1 / AlwaysOnTop false,
-- nothing named with "d-o-o-r". Logs: RACGOLF|...

local SEQ = { "Yellow", "Blue", "Red", "Green" }
-- WOR-39 random seq (Gabe, Dec 22 2026 9:19 PM PT): the order is shuffled once per server and published as attribute RacGolfSafeSeq.
-- WOR-39 random seq: Lynn Gym tape hints are no longer shown (Gabe 10:12 PM PT); the order is told by the basement NPC. -- WOR-39 npc hint
do -- WOR-39 random seq
	local rng = Random.new() -- WOR-39 random seq
	for i = #SEQ, 2, -1 do -- WOR-39 random seq
		local j = rng:NextInteger(1, i) -- WOR-39 random seq
		SEQ[i], SEQ[j] = SEQ[j], SEQ[i] -- WOR-39 random seq
	end -- WOR-39 random seq
end -- WOR-39 random seq
print("RACCODE|GOLFSAFE|seq=" .. table.concat(SEQ, ",")) -- WOR-39 random seq
workspace:SetAttribute("RacGolfSafeSeq", table.concat(SEQ, ",")) -- WOR-39 npc hint
game:GetService("ReplicatedStorage"):SetAttribute("RacGolfSafeSeq", table.concat(SEQ, ",")) -- WOR-39 npc hint
local BUTTONS = { "Red", "Blue", "Green", "Yellow" } -- left to right as seen from the front of the safe
local COLORS = {
	Red = Color3.fromRGB(186, 28, 28),
	Blue = Color3.fromRGB(28, 78, 196),
	Green = Color3.fromRGB(30, 150, 60),
	Yellow = Color3.fromRGB(244, 202, 30),
}
local SAFE_DEFAULT_CF = CFrame.new(35, 0, 129.9) -- far (north) wall of the RAC Gym, yaw 0: front faces -Z (south) into the court
local HINT_DEFAULT_CF = CFrame.new(22, 0, -104) -- Lynn Gym, floor in front of the west wall (south-west area); local -X = toward the wall (-X world)
local GOLF_OFFSET = Vector3.new(0, 1.42, 0.45) -- bottom-centre of the clubs, in SafeRoot space (in the club cradle)
local OPEN_ANGLE = -105

local STEEL = Color3.fromRGB(58, 62, 68)
local STEEL2 = Color3.fromRGB(74, 79, 86)
local GUNMETAL = Color3.fromRGB(40, 43, 48)
local DARK = Color3.fromRGB(24, 26, 29)
local BRASS = Color3.fromRGB(150, 122, 64)
local CREAM = Color3.fromRGB(214, 208, 190)
local PEG_OFF = Color3.fromRGB(34, 34, 36)
local PEG_ON = Color3.fromRGB(236, 230, 206)
local CAUTION_Y = Color3.fromRGB(214, 172, 28)
local CAUTION_K = Color3.fromRGB(22, 22, 24)

---------------------------------------------------------------- builders (also used by the box-side bake)
local function mk(parent, name, size, cf, color, material, collide, shape)
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material
	p.Anchored = true
	p.CanCollide = collide
	p.CanTouch = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	if shape then
		p.Shape = shape
	end
	p.Parent = parent
	return p
end

local function surface(part, face, pps)
	local g = Instance.new("SurfaceGui")
	g.Name = "Label"
	g.Face = face
	g.LightInfluence = 1
	g.AlwaysOnTop = false
	g.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	g.PixelsPerStud = pps or 50
	g.Parent = part
	return g
end

local function label(g, name, text, x, y, w, h, color, font, rot)
	local t = Instance.new("TextLabel")
	t.Name = name
	t.BackgroundTransparency = 1
	t.Position = UDim2.new(x, 0, y, 0)
	t.Size = UDim2.new(w, 0, h, 0)
	t.Text = text
	t.TextScaled = true
	t.TextWrapped = true
	t.TextColor3 = color
	t.FontFace = font
	if rot then
		t.Rotation = rot
	end
	t.Parent = g
	return t
end

local V = Vector3.new
local METAL, SMOOTH, FABRIC, WOOD = Enum.Material.Metal, Enum.Material.SmoothPlastic, Enum.Material.Fabric, Enum.Material.Wood
local CYL, BALL = Enum.PartType.Cylinder, Enum.PartType.Ball
local UPCYL = CFrame.Angles(0, 0, math.rad(90)) -- cylinder axis X -> Y
local OUTCYL = CFrame.Angles(0, math.rad(90), 0) -- cylinder axis X -> Z

local function buildSafe(R)
	local function L(x, y, z, rot)
		return R * CFrame.new(x, y, z) * (rot or CFrame.new())
	end
	local heavy = Font.new("rbxasset://fonts/families/GothamSSm.json", Enum.FontWeight.Heavy)

	local m = Instance.new("Model")
	m.Name = "RacGolfSafe"
	local root = mk(m, "SafeRoot", V(0.2, 0.2, 0.2), R, DARK, SMOOTH, false)
	root.Transparency = 1
	root.CanQuery = false
	m.PrimaryPart = root

	---------------------------------------------------------------- base + body
	local body = Instance.new("Model")
	body.Name = "SafeBody"
	body.Parent = m
	mk(body, "BasePlinth", V(6.0, 0.45, 4.4), L(0, 0.225, 0), DARK, METAL, true)
	mk(body, "BasePlinthStep", V(5.7, 0.2, 4.1), L(0, 0.55, 0), GUNMETAL, METAL, true)
	for _, c in ipairs({ { 2.8, 2.0 }, { -2.8, 2.0 }, { 2.8, -2.0 }, { -2.8, -2.0 } }) do
		mk(body, "PlinthBolt", V(0.1, 0.22, 0.22), L(c[1], 0.48, c[2], UPCYL), BRASS, METAL, false, CYL)
	end
	mk(body, "VaultBack", V(5.4, 6.9, 0.4), L(0, 4.1, 1.7), STEEL, METAL, true)
	mk(body, "VaultSideL", V(0.4, 6.9, 3.4), L(2.5, 4.1, 0), STEEL, METAL, true) -- +X = viewer's left from the front
	mk(body, "VaultSideR", V(0.4, 6.9, 3.4), L(-2.5, 4.1, 0), STEEL, METAL, true)
	mk(body, "VaultTop", V(5.4, 0.45, 3.8), L(0, 7.375, 0), STEEL, METAL, true)
	mk(body, "VaultFloor", V(4.6, 0.35, 3.2), L(0, 0.825, 0.2), GUNMETAL, METAL, true)
	-- stepped outer trim plates around the front opening
	mk(body, "FrontTrimTop", V(5.6, 0.55, 0.18), L(0, 7.3, -1.78), STEEL2, METAL, false)
	mk(body, "FrontTrimBottom", V(5.6, 0.5, 0.18), L(0, 0.9, -1.78), STEEL2, METAL, false)
	mk(body, "FrontTrimL", V(0.55, 6.0, 0.18), L(2.52, 4.1, -1.78), STEEL2, METAL, false)
	mk(body, "FrontTrimR", V(0.55, 6.0, 0.18), L(-2.52, 4.1, -1.78), STEEL2, METAL, false)
	-- corner reinforcement brackets
	for _, sx in ipairs({ 1, -1 }) do
		for _, y in ipairs({ 1.05, 7.15 }) do
			mk(body, "CornerBracket", V(0.9, 0.9, 0.26), L(sx * 2.32, y, -1.8), GUNMETAL, METAL, false)
		end
	end
	-- rivets along the trim
	for i = 0, 6 do
		local x = -2.4 + i * 0.8
		mk(body, "Rivet", V(0.1, 0.2, 0.2), L(x, 7.3, -1.9, OUTCYL), BRASS, METAL, false, CYL)
		mk(body, "Rivet", V(0.1, 0.2, 0.2), L(x, 0.9, -1.9, OUTCYL), BRASS, METAL, false, CYL)
	end
	for i = 0, 5 do
		local y = 1.7 + i * 0.95
		mk(body, "Rivet", V(0.1, 0.2, 0.2), L(2.52, y, -1.9, OUTCYL), BRASS, METAL, false, CYL)
		mk(body, "Rivet", V(0.1, 0.2, 0.2), L(-2.52, y, -1.9, OUTCYL), BRASS, METAL, false, CYL)
	end
	local plate = mk(body, "VaultNamePlate", V(2.6, 0.42, 0.05), L(0, 7.3, -1.9), BRASS, METAL, false)
	label(surface(plate, Enum.NormalId.Front, 80), "Text", "RAC ATHLETICS  -  VAULT No. 9", 0.03, 0.14, 0.94, 0.72, Color3.fromRGB(34, 26, 10), heavy)

	---------------------------------------------------------------- interior: felt lining + club cradle
	mk(body, "FeltBack", V(4.56, 6.1, 0.06), L(0, 4.05, 1.47), Color3.fromRGB(78, 18, 24), FABRIC, false)
	mk(body, "FeltSideL", V(0.06, 6.1, 2.9), L(2.27, 4.05, 0.05), Color3.fromRGB(78, 18, 24), FABRIC, false)
	mk(body, "FeltSideR", V(0.06, 6.1, 2.9), L(-2.27, 4.05, 0.05), Color3.fromRGB(78, 18, 24), FABRIC, false)
	mk(body, "FeltFloor", V(4.56, 0.04, 2.9), L(0, 1.02, 0.05), Color3.fromRGB(62, 16, 20), FABRIC, false)
	mk(body, "CradleBase", V(2.2, 0.38, 1.5), L(0, 1.21, 0.45), Color3.fromRGB(92, 60, 34), WOOD, true)
	mk(body, "CradleBackBoard", V(2.2, 1.5, 0.14), L(0, 2.1, 1.12), Color3.fromRGB(80, 52, 30), WOOD, false)
	for _, sx in ipairs({ 0.62, -0.62 }) do
		mk(body, "CradleDivider", V(0.1, 0.55, 1.2), L(sx, 1.67, 0.45), Color3.fromRGB(80, 52, 30), WOOD, false)
	end
	mk(body, "CradleBrassBar", V(2.1, 0.12, 0.12), L(0, 2.55, 0.98), BRASS, METAL, false)
	for _, sx in ipairs({ 1.0, -1.0 }) do
		mk(body, "CradleBrassPost", V(0.5, 0.08, 0.08), L(sx, 2.35, 1.0, UPCYL), BRASS, METAL, false, CYL)
	end
	mk(body, "InteriorShelf", V(4.4, 0.1, 1.0), L(0, 5.6, 0.95), GUNMETAL, METAL, false)
	for _, sx in ipairs({ 1.6, 0.55, -0.55, -1.6 }) do
		mk(body, "ShelfBall", V(0.62, 0.62, 0.62), L(sx, 5.96, 0.95), Color3.fromRGB(214, 214, 206), SMOOTH, false, BALL)
	end

	---------------------------------------------------------------- caution floor mat in front (local -Z)
	local mat = mk(body, "CautionMat", V(6.6, 0.06, 3.4), L(0, 0.03, -3.6), CAUTION_Y, Enum.Material.Rubber, false)
	mat.CanQuery = false
	-- caution bands across the mat (black on yellow)
	for i = 0, 4 do
		mk(body, "CautionStripe", V(6.2, 0.02, 0.32), L(0, 0.07, -2.55 - i * 0.55), CAUTION_K, SMOOTH, false).CanQuery = false
	end
	-- clip the stripes visually: dark border strips on the mat edges
	for _, zz in ipairs({ -1.97, -5.23 }) do
		mk(body, "MatBorder", V(6.4, 0.035, 0.3), L(0, 0.078, zz), CAUTION_K, Enum.Material.Rubber, false).CanQuery = false
	end

	---------------------------------------------------------------- vault hatch (swings around SafeHinge, +X front edge)
	local hatch = Instance.new("Model")
	hatch.Name = "SafeHatchGroup"
	hatch.Parent = m
	mk(hatch, "SafeHatch", V(4.5, 6.3, 0.5), L(0, 4.1, -1.5), STEEL2, METAL, true)
	mk(hatch, "HatchFlange", V(4.2, 6.0, 0.14), L(0, 4.1, -1.8), STEEL, METAL, false)
	mk(hatch, "HatchInnerPanel", V(4.1, 5.9, 0.12), L(0, 4.1, -1.2), GUNMETAL, METAL, false)
	-- twin barrel hinges with pins on the +X side
	for _, y in ipairs({ 2.2, 6.0 }) do
		mk(hatch, "BarrelHinge", V(1.3, 0.62, 0.62), L(2.42, y, -1.95, UPCYL), DARK, METAL, false, CYL)
		mk(hatch, "HingePin", V(1.6, 0.3, 0.3), L(2.42, y, -1.95, UPCYL), BRASS, METAL, false, CYL)
		mk(hatch, "HingeStrap", V(1.1, 0.5, 0.14), L(1.8, y, -1.8), GUNMETAL, METAL, false)
	end
	mk(hatch, "SafeHinge", V(5.4, 0.22, 0.22), L(2.42, 4.1, -1.95, UPCYL), DARK, METAL, false, CYL).Transparency = 1
	-- hatch rivets
	for i = 0, 4 do
		local x = -1.9 + i * 0.95
		mk(hatch, "HatchRivet", V(0.08, 0.18, 0.18), L(x, 7.0, -1.9, OUTCYL), BRASS, METAL, false, CYL)
		mk(hatch, "HatchRivet", V(0.08, 0.18, 0.18), L(x, 1.2, -1.9, OUTCYL), BRASS, METAL, false, CYL)
	end
	for i = 0, 3 do
		local y = 2.2 + i * 1.25
		mk(hatch, "HatchRivet", V(0.08, 0.18, 0.18), L(1.95, y, -1.9, OUTCYL), BRASS, METAL, false, CYL)
		mk(hatch, "HatchRivet", V(0.08, 0.18, 0.18), L(-1.95, y, -1.9, OUTCYL), BRASS, METAL, false, CYL)
	end
	-- chunky 4-spoke vault wheel, lower half of the hatch
	mk(hatch, "WheelBoss", V(0.3, 1.0, 1.0), L(0, 2.55, -1.98, OUTCYL), DARK, METAL, false, CYL)
	mk(hatch, "WheelHub", V(0.55, 0.62, 0.62), L(0, 2.55, -2.3, OUTCYL), BRASS, METAL, false, CYL)
	mk(hatch, "WheelHubCap", V(0.12, 0.3, 0.3), L(0, 2.55, -2.62, OUTCYL), DARK, METAL, false, CYL)
	for i = 0, 3 do
		local rot = CFrame.Angles(0, 0, math.rad(45 + i * 90))
		mk(hatch, "WheelSpoke", V(2.5, 0.2, 0.2), L(0, 2.55, -2.28) * rot, STEEL2, METAL, false)
		local a = math.rad(45 + i * 90)
		mk(hatch, "WheelHandlePeg", V(0.5, 0.26, 0.26), L(math.cos(a) * 1.22, 2.55 + math.sin(a) * 1.22, -2.55, OUTCYL), DARK, METAL, false, CYL)
	end
	for i = 0, 15 do
		local a = math.rad(i * 22.5)
		local seg = L(math.cos(a) * 1.2, 2.55 + math.sin(a) * 1.2, -2.28, CFrame.Angles(0, 0, a + math.rad(90)))
		mk(hatch, "WheelRim", V(0.5, 0.22, 0.24), seg, STEEL2, METAL, false)
	end
	-- locking bolts on the free edge
	for _, y in ipairs({ 2.0, 4.1, 6.2 }) do
		mk(hatch, "LockingBolt", V(0.5, 0.3, 0.3), L(-2.3, y, -1.3), BRASS, METAL, false)
	end

	---------------------------------------------------------------- control panel (upper half of the hatch)
	mk(hatch, "ControlPanelHousing", V(3.5, 2.55, 0.16), L(0, 5.65, -1.92), DARK, METAL, false)
	mk(hatch, "ControlPanelFace", V(3.3, 2.35, 0.06), L(0, 5.65, -2.0), GUNMETAL, METAL, false)
	for _, c in ipairs({ { 1.6, 6.72 }, { -1.6, 6.72 }, { 1.6, 4.58 }, { -1.6, 4.58 } }) do
		mk(hatch, "PanelScrew", V(0.06, 0.14, 0.14), L(c[1], c[2], -2.02, OUTCYL), BRASS, METAL, false, CYL)
	end
	-- 4 recessed progress pins (1st..4th press, left to right)
	mk(hatch, "ProgressRail", V(2.6, 0.42, 0.05), L(0, 6.45, -2.04), DARK, METAL, false)
	for i = 1, #SEQ do
		local px = 0.9 - (i - 1) * 0.6 -- +X is the viewer's left
		mk(hatch, "ProgressSocket" .. i, V(0.06, 0.36, 0.36), L(px, 6.45, -2.07, OUTCYL), Color3.fromRGB(14, 14, 16), METAL, false, CYL)
		mk(hatch, "ProgressPeg" .. i, V(0.1, 0.24, 0.24), L(px, 6.45, -2.1, OUTCYL), PEG_OFF, SMOOTH, false, CYL)
	end
	for i, name in ipairs(BUTTONS) do
		local x = 1.2 - (i - 1) * 0.8
		mk(hatch, "ButtonBezel" .. name, V(0.14, 0.8, 0.8), L(x, 5.55, -2.06, OUTCYL), DARK, METAL, false, CYL)
		local b = mk(hatch, "Button" .. name, V(0.26, 0.62, 0.62), L(x, 5.55, -2.2, OUTCYL), COLORS[name], SMOOTH, false, CYL)
		b.CanQuery = true
		local pr = Instance.new("ProximityPrompt")
		pr.Name = "PressPrompt"
		pr.ActionText = "Press"
		pr.ObjectText = name .. " Button"
		pr.KeyboardKeyCode = Enum.KeyCode.E
		pr.HoldDuration = 0
		pr.MaxActivationDistance = 7
		pr.RequiresLineOfSight = false
		pr.Parent = b
		local cd = Instance.new("ClickDetector")
		cd.Name = "PressClick"
		cd.MaxActivationDistance = 10
		cd.Parent = b
		local lp = mk(hatch, "ButtonLabel" .. name, V(0.72, 0.28, 0.04), L(x, 4.85, -2.04), CREAM, METAL, false)
		label(surface(lp, Enum.NormalId.Front, 100), "Text", string.upper(name), 0.04, 0.08, 0.92, 0.84, name == "Yellow" and Color3.fromRGB(150, 110, 0) or COLORS[name], heavy)
	end
	return m
end

local function buildHint(H)
	local function L(x, y, z, rot)
		return H * CFrame.new(x, y, z) * (rot or CFrame.new())
	end
	local marker = Font.new("rbxasset://fonts/families/PermanentMarker.json")
	local CHALK = Color3.fromRGB(232, 230, 220)
	local INK = Color3.fromRGB(26, 26, 30)
	local RED_INK = Color3.fromRGB(140, 22, 20)
	local TAPE_BACK = Color3.fromRGB(30, 30, 32)

	local m = Instance.new("Model")
	m.Name = "RacGolfSafeHint"
	local root = mk(m, "HintRoot", V(0.2, 0.2, 0.2), H, DARK, SMOOTH, false)
	root.Transparency = 1
	root.CanQuery = false
	m.PrimaryPart = root

	-- 1) the lure: a gym cone knocked over on the floor + a scrap of paper, both pointing at the wall
	local cone = mk(m, "TippedCone", V(1.3, 0.62, 0.62), L(7.3, 0.33, 3.6, CFrame.Angles(0, math.rad(180), 0)), Color3.fromRGB(214, 92, 24), SMOOTH, false)
	cone.CanQuery = false
	mk(m, "ConeBase", V(0.08, 1.0, 1.0), L(8.05, 0.05, 3.6, CFrame.Angles(0, 0, math.rad(90))), Color3.fromRGB(190, 80, 20), SMOOTH, false).CanQuery = false
	local scrap = mk(m, "ScrapNote", V(1.1, 0.02, 0.8), L(7.6, 0.02, 1.9, CFrame.Angles(0, math.rad(24), 0)), Color3.fromRGB(226, 220, 196), SMOOTH, false)
	scrap.CanQuery = false
	local sg = surface(scrap, Enum.NormalId.Top, 80)
	label(sg, "Text", "look along\nthe floor ->", 0.05, 0.08, 0.9, 0.84, INK, marker)

	-- 2) floor trail: 4 numbered colored tape squares stepping toward the west wall (diagonal, so order is obvious)
	local spots = { { 6.4, 2.4 }, { 4.6, 1.0 }, { 2.8, -0.4 }, { 1.0, -1.8 } }
	for i, name in ipairs(SEQ) do
		local s = spots[i]
		local yaw = CFrame.Angles(0, math.rad((i % 2 == 0) and 9 or -7), 0)
		local back = mk(m, "FloorTapeBacking" .. i, V(1.75, 0.015, 1.75), L(s[1], 0.012, s[2], yaw), TAPE_BACK, FABRIC, false)
		back.CanQuery = false
		local tile = mk(m, "FloorTape" .. i .. name, V(1.45, 0.02, 1.45), L(s[1], 0.026, s[2], yaw), COLORS[name], FABRIC, false)
		tile.CanQuery = false
		label(surface(tile, Enum.NormalId.Top, 60), "Number", tostring(i), 0.2, 0.1, 0.6, 0.8, name == "Yellow" and INK or CHALK, marker)
		-- torn tape corners
		for _, c in ipairs({ { 0.78, 0.78, 30 }, { -0.78, -0.78, 30 } }) do
			mk(m, "TornTapeBit", V(0.34, 0.012, 0.22), L(s[1] + c[1], 0.012, s[2] + c[2], CFrame.Angles(0, math.rad(c[3] + i * 17), 0)), COLORS[name], FABRIC, false).CanQuery = false
		end
		if i < #SEQ then
			local n = spots[i + 1]
			local dx, dz = n[1] - s[1], n[2] - s[2]
			local mid = L((s[1] + n[1]) / 2, 0.014, (s[2] + n[2]) / 2) * CFrame.Angles(0, math.atan2(-dz, dx), 0)
			mk(m, "ChalkArrow" .. i, V(0.7, 0.012, 0.12), mid, CHALK, SMOOTH, false).CanQuery = false
		end
	end

	-- 3) west wall: torn colored tape strips going up, with the message scratched beside them
	local wallX = -9.3 -- wall face is about local X = -9.3 (world X ~12.7, guessed from the Lynn Gym mesh bounds)
	for i, name in ipairs(SEQ) do
		local y = 1.0 + (i - 1) * 1.25
		local z = -2.6 + (i - 1) * 0.55
		local tilt = CFrame.Angles(math.rad((i % 2 == 0) and 6 or -5), 0, 0)
		mk(m, "WallTape" .. i .. name, V(0.04, 0.95, 1.5), L(wallX + 0.03, y, z, tilt), COLORS[name], FABRIC, false).CanQuery = false
		local num = mk(m, "WallTapeNumber" .. i, V(0.02, 0.8, 0.7), L(wallX + 0.06, y, z + 1.25), TAPE_BACK, SMOOTH, false)
		num.Transparency = 1
		num.CanQuery = false
		label(surface(num, Enum.NormalId.Right, 60), "Number", tostring(i), 0.05, 0.05, 0.9, 0.9, CHALK, marker)
	end
	local note = mk(m, "ScratchedWallNote", V(0.03, 2.4, 4.6), L(wallX + 0.025, 3.6, 1.2), Color3.fromRGB(120, 120, 118), SMOOTH, false)
	note.Transparency = 1
	note.CanQuery = false
	local ng = surface(note, Enum.NormalId.Right, 60)
	label(ng, "Line1", "VOLLEYBALL GYM VAULT", 0.03, 0.04, 0.94, 0.3, CHALK, marker)
	label(ng, "Line2", "DON'T MESS UP THE ORDER", 0.03, 0.36, 0.94, 0.24, RED_INK, marker)
	label(ng, "Line3", "follow the tape: 1 - 2 - 3 - 4", 0.03, 0.64, 0.94, 0.2, CHALK, marker)
	label(ng, "Line4", "wrong color = start over", 0.1, 0.84, 0.8, 0.14, CHALK, marker)
	return m
end

if _G.__RACGOLF_BAKE then
	_G.__RACGOLF_BUILDERS = {
		safe = function() return buildSafe(SAFE_DEFAULT_CF) end,
		hint = function() return buildHint(HINT_DEFAULT_CF) end,
	}
	return
end

---------------------------------------------------------------- runtime
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local function log(fmt, ...)
	print("RACGOLF|" .. string.format(fmt, ...))
end
local function v3(v)
	return string.format("%.2f,%.2f,%.2f", v.X, v.Y, v.Z)
end

local function partsOf(inst)
	local t = {}
	if inst:IsA("BasePart") then
		table.insert(t, inst)
	end
	for _, d in ipairs(inst:GetDescendants()) do
		if d:IsA("BasePart") then
			table.insert(t, d)
		end
	end
	return t
end

local function boundsOf(inst)
	local lo, hi
	for _, p in ipairs(partsOf(inst)) do
		local cf, s = p.CFrame, p.Size / 2
		local e = Vector3.new(
			math.abs(cf.RightVector.X) * s.X + math.abs(cf.UpVector.X) * s.Y + math.abs(cf.LookVector.X) * s.Z,
			math.abs(cf.RightVector.Y) * s.X + math.abs(cf.UpVector.Y) * s.Y + math.abs(cf.LookVector.Y) * s.Z,
			math.abs(cf.RightVector.Z) * s.X + math.abs(cf.UpVector.Z) * s.Y + math.abs(cf.LookVector.Z) * s.Z
		)
		lo = lo and lo:Min(p.Position - e) or (p.Position - e)
		hi = hi and hi:Max(p.Position + e) or (p.Position + e)
	end
	return lo, hi
end

local function sound(parent, id, vol, speed)
	local s = Instance.new("Sound")
	s.SoundId = id
	s.Volume = vol
	s.PlaybackSpeed = speed or 1
	s.RollOffMaxDistance = 60
	s.Parent = parent
	s:Play()
	task.delay(4, function()
		s:Destroy()
	end)
	return s
end

local function rootOf(model, rootName, fallbackName)
	local r = model:FindFirstChild(rootName)
	if r and r:IsA("BasePart") then
		if model.PrimaryPart ~= r then
			model.PrimaryPart = r
		end
		return r.CFrame
	end
	return model:GetPivot()
end

local function safeIsComplete(m)
	local h = m:FindFirstChild("SafeHatchGroup")
	if not (h and h:FindFirstChild("SafeHatch") and h:FindFirstChild("SafeHinge")) then
		return false
	end
	for _, name in ipairs(BUTTONS) do
		if not h:FindFirstChild("Button" .. name) then
			return false
		end
	end
	return true
end

local function exclusions(extra)
	local t = { workspace:FindFirstChild("JayPickups") }
	for _, e in ipairs(extra) do
		table.insert(t, e)
	end
	for _, pl in ipairs(Players:GetPlayers()) do
		if pl.Character then
			table.insert(t, pl.Character)
		end
	end
	for _, n in ipairs({ "Dan", "Jay", "JayNPC", "SamGreenslade" }) do
		local x = workspace:FindFirstChild(n)
		if x then
			table.insert(t, x)
		end
	end
	return t
end

-- Back the safe against a wall of Men's Restroom (East), measured on the real map (collision only).
local function autoFit(safe, hint)
	local excl = exclusions({ safe, hint })
	local rp = RaycastParams.new()
	rp.FilterType = Enum.RaycastFilterType.Exclude
	rp.FilterDescendantsInstances = excl
	rp.RespectCanCollide = true
	local op = OverlapParams.new()
	op.FilterType = Enum.RaycastFilterType.Exclude
	op.FilterDescendantsInstances = excl
	op.RespectCanCollide = true

	-- Reference point at the Men's Restroom (East) entry. Looks up any instance named with
	-- "MensRestroomEast" (recursive); there is no global fallback any more.
	local door = nil
	for _, d in ipairs(workspace:GetDescendants()) do
		if string.find(d.Name, "MensRestroomEast", 1, true) then
			local pos = nil
			if d:IsA("BasePart") then
				pos = d.Position
			elseif d:IsA("Model") then
				pos = d:GetPivot().Position
			end
			if pos then
				door = Vector3.new(pos.X, 0, pos.Z)
				log("AUTOFIT|entry piece %s at %s", d:GetFullName(), v3(pos))
				break
			end
		end
	end
	if door == nil then
		log("AUTOFIT|no MensRestroomEast reference found, auto-fit skipped")
		return nil, "no MensRestroomEast reference found"
	end
	local probe = Vector3.new(door.X, 3, door.Z - 4)
	local floorHit = workspace:Raycast(probe, Vector3.new(0, -8, 0), rp)
	local floorY = (floorHit and floorHit.Position.Y > -1.5 and floorHit.Position.Y < 1.5) and floorHit.Position.Y or 0
	local south = workspace:Raycast(probe, Vector3.new(0, 0, -36), rp)
	local southZ = south and south.Position.Z or (door.Z - 30)
	log("AUTOFIT|probe %s|floor %s|south wall %s", v3(probe), floorHit and (floorHit.Instance:GetFullName() .. " Y " .. string.format("%.2f", floorHit.Position.Y)) or "none (Y 0)",
		south and (south.Instance:GetFullName() .. " Z " .. string.format("%.2f", south.Position.Z)) or "none")

	local function clear(cf, size)
		for _, p in ipairs(workspace:GetPartBoundsInBox(cf, size, op)) do
			if p.CanCollide then
				return false, p
			end
		end
		return true
	end
	for _, side in ipairs({ 1, -1 }) do
		local hit = workspace:Raycast(probe, Vector3.new(side * 22, 0, 0), rp)
		if hit then
			local wallX = hit.Position.X
			log("AUTOFIT|%s wall %s at X %.2f", side > 0 and "east" or "west", hit.Instance:GetFullName(), wallX)
			local cx = wallX - side * 1.62
			for dz = 5, 30 do
				local z = door.Z - dz
				if z < southZ + 2.3 then
					break
				end
				local cf = CFrame.new(cx, floorY, z) * CFrame.Angles(0, math.rad(90 * side), 0)
				local ok1, b1 = clear(cf * CFrame.new(0, 2.85, 0), Vector3.new(3.3, 4.7, 2.9))
				local ok2, b2 = clear(cf * CFrame.new(0, 2.85, -3.1), Vector3.new(2.9, 4.2, 2.9))
				if ok1 and ok2 then
					return cf, string.format("%s wall X %.2f, %d studs inside the entry", side > 0 and "east" or "west", wallX, dz)
				end
				if dz == 5 or dz % 6 == 0 then
					log("AUTOFIT|z %.2f blocked by %s", z, (b1 or b2) and (b1 or b2):GetFullName() or "?")
				end
			end
		else
			log("AUTOFIT|no %s wall within 22 studs", side > 0 and "east" or "west")
		end
	end
	return nil, "no clear wall spot found"
end

task.spawn(function()
	local ok, err = pcall(function()
		log("INIT|order %s|buttons L-R %s", table.concat(SEQ, ">"), table.concat(BUTTONS, ","))
		local safe = workspace:FindFirstChild("RacGolfSafe") or workspace:WaitForChild("RacGolfSafe", 8)
		if safe and not safeIsComplete(safe) then
			local at = rootOf(safe, "SafeRoot")
			log("BAKED|incomplete %s (missing hatch/buttons) -> rebuilt at its spot %s", safe:GetFullName(), v3(at.Position))
			safe.Name = "RacGolfSafe_Incomplete"
			safe.Parent = game:GetService("ServerStorage")
			safe = buildSafe(at)
			safe.Parent = workspace
		elseif safe then
			log("BAKED|adopted %s|SafeRoot %s|yaw %.1f", safe:GetFullName(), v3(rootOf(safe, "SafeRoot").Position), math.deg(select(2, rootOf(safe, "SafeRoot"):ToOrientation())))
		else
			safe = buildSafe(SAFE_DEFAULT_CF)
			safe.Parent = workspace
			log("FALLBACK|built Workspace.RacGolfSafe at %s (no baked model; register src/Workspace/RacGolfSafe.rbxmx)", v3(SAFE_DEFAULT_CF.Position))
		end
		-- WOR-39 npc hint (Gabe, Dec 22 2026 10:12 PM PT): the Lynn Gym tape hints are retired. The baked hint model is
		-- WOR-39 npc hint moved to ServerStorage (not deleted); nothing is built if it is missing. Late arrivals are caught too.
		local hintSS = game:GetService("ServerStorage") -- WOR-39 npc hint
		local function retireHint(h) -- WOR-39 npc hint
			if h and h.Name == "RacGolfSafeHint" and h.Parent == workspace then -- WOR-39 npc hint
				h.Parent = hintSS -- WOR-39 npc hint
				log("HINT|Lynn Gym hint %s moved to ServerStorage (retired; basement NPC gives the order)", h.Name) -- WOR-39 npc hint
			end -- WOR-39 npc hint
		end -- WOR-39 npc hint
		workspace.ChildAdded:Connect(retireHint) -- WOR-39 npc hint
		local hint = workspace:FindFirstChild("RacGolfSafeHint") or hintSS:FindFirstChild("RacGolfSafeHint") -- WOR-39 npc hint
		retireHint(hint) -- WOR-39 npc hint

		local R = rootOf(safe, "SafeRoot")
		log("PLACE|safe stays where it is (Studio / baked spot) %s", v3(R.Position))

		-- golfplat1/2 (Gabe, Dec 23 2026 11:02 AM PT): the golf safe stands on a solid raised platform, with an invisible
		-- collision backstop behind it so nobody clips through the brick north wall.
		-- golfped (Gabe, Dec 23 2026 11:31 AM PT): "The safe needs to be on a platform, move it vertically." Platform top
		-- raised to Y 7.00 (pedestal), safe raised by 5.50 more (SafeRoot Y 7.16, safe top 14.76), backstop top Y 30.00.
		-- Four solid steps in front (south, -Z), tops 1.40 / 2.80 / 4.20 / 5.60, each 1.20 deep, Z 121.00..125.80, X 33..37.
		-- Platform front moved to Z 125.80 to leave room for the steps; ~1.9 studs of standing room in front of the safe
		-- face (Z 127.70). The caution mat and its stripes/borders are squeezed in Z onto Z 125.92..127.66.
		-- The steps are named GolfSafeStep1..4 ("step"), so Dan's PathUtil stair scan blocks them like BasePlinthStep.
		-- The baked Workspace.RacGolfSafe.rbxmx already carries all of this, so it exists in Studio before Play. This block
		-- only fills in or corrects whatever differs (older bake or runtime fallback build), so it is idempotent.
		-- Every value below is set absolutely, so running it on the baked model or twice changes nothing.
		-- jumponly (Gabe, Dec 23 2026 1:28 PM PT): GolfSafeStep1..4 removed, so the pedestal can only be reached by a jump
		-- from the parkour. Everything is raised by 13.50: pedestal top 7.00 -> 20.50, SafeRoot Y 7.16 -> 20.66,
		-- safe top 14.76 -> 28.26, buttons Y 12.71 -> 26.21. Backstop top 30.00 -> 43.50.
		-- wallalign (Gabe, Dec 23 2026 1:37 PM PT): platform top 20.50 -> 18.00 (RAISE_DY 11.00 from the old 7.00), which is
		-- above the worst-case launch from the exit sill 7.30 (7.30 + 7.2 + 2.0 + 1.5 = 18.00) once the 9.5 entry sill is a
		-- thin ridge. The safe group is yawed to the gym back wall (yaw -2.733 deg) and its back (BasePlinth) sits flush
		-- against the ledge front plane in front of that wall. Platform: one solid block 8.0 wide x 7.4 deep.
		local RAISE_DY = 11.0
		local WALL_YAW = math.atan2(-0.04768015444278717, 0.9988626837730408) -- back-wall collision yaw, -2.733 deg
		local ROOT_XZ = Vector3.new(34.99908, 0, 129.91922) -- SafeRoot X/Z after yaw about (35, 129.9) and shift to the ledge plane
		local PLAT_TOP = 7.0 + RAISE_DY
		local FLOOR_TOP = 0.0505
		local SAFE_ROOT_Y = 7.16 + RAISE_DY
		do
			local sr = safe:FindFirstChild("SafeRoot")
			if sr and sr:IsA("BasePart") then
				-- wallalign: yaw, X and Z are set absolutely to the back-wall frame; Y moves by the height difference
				local _, yawNow = sr.CFrame:ToOrientation()
				local yawDelta = WALL_YAW - yawNow
				local dy = SAFE_ROOT_Y - sr.Position.Y
				local flat = Vector3.new(ROOT_XZ.X - sr.Position.X, 0, ROOT_XZ.Z - sr.Position.Z)
				if math.abs(yawDelta) > 1e-4 or math.abs(dy) > 0.01 or flat.Magnitude > 0.005 then
					local rp = sr.Position
					safe:PivotTo(CFrame.new(rp + flat + Vector3.new(0, dy, 0)) * CFrame.Angles(0, yawDelta, 0) * CFrame.new(-rp) * safe:GetPivot())
					R = rootOf(safe, "SafeRoot")
					sr = R
					log("PLATFORM|wallalign moved safe: dy %.2f, yaw %.2f -> %.2f deg, SafeRoot %s", dy, math.deg(yawNow), math.deg(WALL_YAW), v3(R.Position))
				end
			end
			local base = CFrame.new(R.Position.X, 0, R.Position.Z) * (R - R.Position)
			local function ensurePart(name, size, offset, color, material, query, transparency)
				local p = safe:FindFirstChild(name)
				local made = false
				if not (p and p:IsA("BasePart")) then
					p = Instance.new("Part")
					p.Name = name
					p.Color = color
					p.Material = material
					p.CanTouch = false
					p.TopSurface = Enum.SurfaceType.Smooth
					p.BottomSurface = Enum.SurfaceType.Smooth
					made = true
				end
				p.Size = size
				p.CFrame = base * CFrame.new(offset)
				p.Anchored = true
				p.CanCollide = true
				p.CanQuery = query
				p.Transparency = transparency
				p.Parent = safe
				return p, made
			end
			-- platform: X 33..37, Z 125.8..129.9, Y -0.10..7.00
			-- bigplat (Gabe, Dec 23 2026 2:01 PM PT): platform 8.0 x 7.4 -> 11.0 wide x 8.5 deep, grown to the east only
			-- (west edge unchanged, 0.35 from the scoreboard), back still flush to the ledge front, top 18.00.
			local plat, madeP = ensurePart("GolfSafePlatform", Vector3.new(11.0, 7.1 + RAISE_DY, 8.5), Vector3.new(1.5, 3.45 + RAISE_DY / 2, -2.05093),
				Color3.fromRGB(34, 34, 34), Enum.Material.Concrete, true, 0)
			-- backstop: X 29..41, Z 129.85..134.10 (starts 0.05 in front of the north wall face Z 129.90), Y -0.10..30.00
			local back, madeB = ensurePart("GolfSafeBackstop", Vector3.new(12.0, 30.1 + RAISE_DY, 4.25), Vector3.new(0, 14.95 + RAISE_DY / 2, 4.32407),
				Color3.fromRGB(34, 34, 34), Enum.Material.SmoothPlastic, false, 1)
			-- jumponly: the front steps are gone; remove any left over from an older bake
			for _, n in ipairs({ "GolfSafeStep1", "GolfSafeStep2", "GolfSafeStep3", "GolfSafeStep4" }) do
				local old = safe:FindFirstChild(n)
				if old then
					old:Destroy()
					log("PLATFORM|jumponly removed %s", n)
				end
			end
			-- caution mat pieces onto the platform top, squeezed in Z to fit the shorter platform front
			local matShift = PLAT_TOP - FLOOR_TOP
			local MAT_Z0, MAT_K = 124.95, 2.70 / 3.4
			-- floor-level centre Z before golfped, keyed by name + order from the south (fixed values, so re-running never rescales)
			local OLD_Z = {
				CautionMat = { 126.3 },
				CautionStripe = { 125.15, 125.7, 126.25, 126.8, 127.35 },
				MatBorder = { 124.67, 127.93 },
			}
			local body = safe:FindFirstChild("SafeBody")
			local matN = 0
			if body then
				local groups = {}
				for _, p in ipairs(body:GetChildren()) do
					if p:IsA("BasePart") and OLD_Z[p.Name] then
						groups[p.Name] = groups[p.Name] or {}
						table.insert(groups[p.Name], p)
					end
				end
				for name, list in pairs(groups) do
					table.sort(list, function(a, b)
						return base:PointToObjectSpace(a.Position).Z < base:PointToObjectSpace(b.Position).Z
					end)
					for i, p in ipairs(list) do
						local oldZ = OLD_Z[name][i]
						if oldZ then
							local lp = base:PointToObjectSpace(p.Position)
							local origY = (name == "CautionMat" and 0.02999878) or (name == "CautionStripe" and 0.070007324) or 0.07800293
							local newZ = (MAT_Z0 + (oldZ - 124.60) * MAT_K) - 129.9
							local oldSizeZ = (name == "CautionMat" and 3.4) or (name == "CautionStripe" and 0.32) or 0.3
							local target = base * CFrame.new(lp.X, origY + matShift, newZ) * (base - base.Position):Inverse() * (p.CFrame - p.CFrame.Position)
							p.CFrame = target
							p.Size = Vector3.new(3.84, p.Size.Y, oldSizeZ * MAT_K)
							matN += 1
						end
					end
				end
			end
			log("PLATFORM|golfped mat pieces placed on platform top: %d", matN)
			log("PLATFORM|platform %s top Y %.2f x %.2f..%.2f z %.2f..%.2f (%s)|backstop %s y %.2f..%.2f x %.2f..%.2f z %.2f..%.2f (%s)|SafeRoot Y %.2f|platform top %.2f",
				plat:GetFullName(), plat.Position.Y + plat.Size.Y / 2, plat.Position.X - plat.Size.X / 2, plat.Position.X + plat.Size.X / 2,
				plat.Position.Z - plat.Size.Z / 2, plat.Position.Z + plat.Size.Z / 2, madeP and "built at runtime" or "baked",
				back:GetFullName(), back.Position.Y - back.Size.Y / 2, back.Position.Y + back.Size.Y / 2,
				back.Position.X - back.Size.X / 2, back.Position.X + back.Size.X / 2,
				back.Position.Z - back.Size.Z / 2, back.Position.Z + back.Size.Z / 2, madeB and "built at runtime" or "baked",
				R.Position.Y, PLAT_TOP)
		end

		local hatch = safe.SafeHatchGroup
		local hatchParts = partsOf(hatch)
		local panel = hatch.SafeHatch
		local hingePivot = CFrame.new(hatch.SafeHinge.Position) * panel.CFrame.Rotation
		local rel = {}
		for _, p in ipairs(hatchParts) do
			rel[p] = hingePivot:Inverse() * p.CFrame
		end
		local pegs, pegBase = {}, {}
		for i = 1, #SEQ do
			local pg = hatch:FindFirstChild("ProgressPeg" .. i)
			if pg then
				pegs[i] = pg
				pegBase[pg] = rel[pg]
			end
		end
		local top = safe:FindFirstChild("SafeTop", true) or panel

		-- golf clubs pickup into the safe, prompt locked
		local golf
		local t0 = os.clock()
		while not golf and os.clock() - t0 < 30 do
			local jp = workspace:FindFirstChild("JayPickups")
			golf = jp and jp:FindFirstChild("Pickup_GolfClubs")
			if not golf then
				for _, inst in ipairs(CollectionService:GetTagged("JayPickup")) do
					if inst:GetAttribute("ItemId") == "GolfClubs" and inst:IsDescendantOf(workspace) then
						golf = inst
						break
					end
				end
			end
			if not golf then
				task.wait(1)
			end
		end
		local unlocked = false
		local golfTarget
		local golfOffset -- pivot relative to the clubs' bottom-centre, measured once while still upright (world axes)
		local function placeGolf()
			if not golf or not golf.Parent then
				return
			end
			local lo, hi = boundsOf(golf)
			if not lo then
				return
			end
			local target = R * CFrame.new(GOLF_OFFSET)
			if not golfOffset then
				local bottomCentre = Vector3.new((lo.X + hi.X) / 2, lo.Y, (lo.Z + hi.Z) / 2)
				local pivot = golf:IsA("Model") and golf:GetPivot() or golf.CFrame
				golfOffset = CFrame.new(bottomCentre):Inverse() * pivot
			end
			local newPivot = CFrame.new(target.Position) * R.Rotation * golfOffset
			if golf:IsA("Model") then
				golf:PivotTo(newPivot)
			else
				golf.CFrame = newPivot
			end
			for _, p in ipairs(partsOf(golf)) do
				p.Anchored = true
				p.CanCollide = false
			end
			golfTarget = target.Position
		end
		if golf then
			local lo, hi = boundsOf(golf)
			placeGolf()
			local lo2, hi2 = boundsOf(golf)
			log("PICKUP|placed %s (ItemId %s)|from %s|to %s|bottom Y %.2f|inside safe cavity", golf:GetFullName(), tostring(golf:GetAttribute("ItemId")),
				lo and v3((lo + hi) / 2) or "?", lo2 and v3((lo2 + hi2) / 2) or "?", lo2 and lo2.Y or 0)
		else
			log("PICKUP|WARN golf clubs pickup (Workspace.JayPickups.Pickup_GolfClubs / ItemId GolfClubs) not found in 30s")
		end
		task.spawn(function()
			local n = 0
			while golf and golf.Parent and not golf:GetAttribute("Taken") do
				local pr = golf:FindFirstChild("PickupPrompt", true)
				if pr then
					if unlocked then
						if not pr.Enabled then
							pr.Enabled = true
							pr.RequiresLineOfSight = false
							log("PICKUP|prompt enabled %s", pr:GetFullName())
						end
					elseif pr.Enabled then
						pr.Enabled = false
					end
				end
				n += 1
				if not unlocked and n % 4 == 0 and golfTarget then
					local lo2, hi2 = boundsOf(golf)
					if lo2 then
						local bc = Vector3.new((lo2.X + hi2.X) / 2, lo2.Y, (lo2.Z + hi2.Z) / 2)
						if (bc - golfTarget).Magnitude > 0.5 then
							placeGolf()
							log("PICKUP|clubs had moved to %s; put back in the safe", v3(bc))
						end
					end
				end
				task.wait(0.5)
			end
			log("PICKUP|golf clubs taken or removed; lock loop done")
		end)

		-- buttons
		-- nofeed1 (Gabe, Dec 22 2026 9:32 PM PT): "change the safe ... so it doesn't show each correct thing. So you have
		-- to go to the Lynn gym and get the code and not just guess."
		-- Each player enters exactly #SEQ presses. Nothing says whether a single press was right: every press gets the
		-- same click and lights the next progress peg (a neutral count of presses so far). Only after the full entry is
		-- the code checked: the correct order opens the safe; any other entry gets the same generic buzz + reset, then a
		-- short neutral lockout. Entry is per player (duo1: keyed by UserId). `unlocked` stays shared.
		local entryByUser = {} -- [userId] = { button names pressed so far in this entry }
		local lockedUntilByUser = {} -- [userId] = os.clock() until which presses are ignored (after a wrong full entry)
		local LOCKOUT_SECONDS = 3
		local function playerKey(player)
			return player and player.UserId or 0
		end
		local busy = {}
		local function setPeg(i, on)
			local pg = pegs[i]
			if pg then
				pg.CFrame = hingePivot * pegBase[pg] * (on and CFrame.new(0.16, 0, 0) or CFrame.new())
				pg.Color = on and PEG_ON or PEG_OFF
			end
		end
		local function resetPegs()
			for i = 1, #SEQ do
				setPeg(i, false)
			end
		end
		local function swingOpen()
			local dur = 1.6
			local tStart = os.clock()
			local conn
			conn = RunService.Heartbeat:Connect(function()
				local a = math.clamp((os.clock() - tStart) / dur, 0, 1)
				local e = 1 - (1 - a) ^ 3
				local turn = hingePivot * CFrame.Angles(0, math.rad(OPEN_ANGLE * e), 0)
				for _, p in ipairs(hatchParts) do
					p.CFrame = turn * rel[p]
				end
				if a >= 1 then
					conn:Disconnect()
				end
			end)
		end
		local function unlock(player)
			unlocked = true
			for _, name in ipairs(BUTTONS) do
				local b = hatch:FindFirstChild("Button" .. name)
				if b then
					for _, d in ipairs(b:GetChildren()) do
						if d:IsA("ProximityPrompt") then
							d.Enabled = false
						elseif d:IsA("ClickDetector") then
							d.MaxActivationDistance = 0
						end
					end
				end
			end
			log("UNLOCK|by %s|order %s|hatch swinging %d deg", player and player.Name or "?", table.concat(SEQ, ">"), OPEN_ANGLE)
			sound(top, "rbxassetid://9126003568", 0.5, 0.75) -- Steel Lockers Light Opens Closes Bigger Slam (soft, slowed = heavy clunk)
			task.wait(0.45)
			sound(top, "rbxassetid://9116604192", 0.5, 0.7) -- Metal Door Creak 1
			swingOpen()
		end
		local function entryMatches(entry)
			if #entry ~= #SEQ then
				return false
			end
			for i = 1, #SEQ do
				if entry[i] ~= SEQ[i] then
					return false
				end
			end
			return true
		end
		local function press(name, player)
			if unlocked or busy[name] then
				return
			end
			local key = playerKey(player)
			local who = player and player.Name or "?"
			if (lockedUntilByUser[key] or 0) > os.clock() then
				log("LOCKED|%s|%s ignored (lockout after wrong entry)", who, name)
				return
			end
			busy[name] = true
			local b = hatch:FindFirstChild("Button" .. name)
			if b then
				local base = hingePivot * rel[b]
				local inward = base * CFrame.new(-0.12, 0, 0) -- cylinder axis = local X, pointing out of the hatch
				local tin = TweenService:Create(b, TweenInfo.new(0.09, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { CFrame = inward })
				tin:Play()
				tin.Completed:Once(function()
					TweenService:Create(b, TweenInfo.new(0.09, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { CFrame = base }):Play()
				end)
				sound(b, "rbxassetid://9116742347", 0.35, 2.6) -- Metal Locker Door 1, sped up = crisp click (same for every press)
			end
			task.delay(0.2, function()
				busy[name] = nil
			end)
			local entry = entryByUser[key] or {}
			entryByUser[key] = entry
			table.insert(entry, name)
			local n = #entry
			-- neutral echo: peg n pops for the n-th press, right or wrong
			for i = 1, #SEQ do
				setPeg(i, i <= n)
			end
			log("PRESS|%s|%s|entry %d/%d", who, name, n, #SEQ)
			if n < #SEQ then
				return
			end
			-- full entry: check only now
			local entered = table.concat(entry, ">")
			entryByUser[key] = nil
			if entryMatches(entry) then
				log("ENTRY|%s|correct|%s", who, entered)
				unlock(player)
				return
			end
			lockedUntilByUser[key] = os.clock() + LOCKOUT_SECONDS
			log("ENTRY|%s|wrong|%s|reset|lockout %ds", who, entered, LOCKOUT_SECONDS)
			task.delay(0.15, function()
				if unlocked then
					return
				end
				resetPegs()
				sound(top, "rbxassetid://9126003568", 0.3, 0.55) -- dull reset clack
				sound(top, "rbxasset://sounds/electronicpingshort.wav", 0.35, 0.45) -- low buzzer (same for every wrong entry)
			end)
		end
		for _, name in ipairs(BUTTONS) do
			local b = hatch:FindFirstChild("Button" .. name)
			local pr = b:FindFirstChildWhichIsA("ProximityPrompt") or Instance.new("ProximityPrompt")
			pr.ActionText = "Press"
			pr.ObjectText = name .. " Button"
			pr.HoldDuration = 0
			pr.MaxActivationDistance = 7
			pr.RequiresLineOfSight = false
			pr.Enabled = true
			pr.Parent = b
			pr.Triggered:Connect(function(player)
				press(name, player)
			end)
			local cd = b:FindFirstChildWhichIsA("ClickDetector") or Instance.new("ClickDetector")
			cd.MaxActivationDistance = 10
			cd.Parent = b
			cd.MouseClick:Connect(function(player)
				press(name, player)
			end)
		end
		resetPegs()
		Players.PlayerRemoving:Connect(function(plr)
			lockedUntilByUser[plr.UserId] = nil
			if entryByUser[plr.UserId] ~= nil then
				entryByUser[plr.UserId] = nil
				log("ENTRY|cleared %s (left the game)", plr.Name)
			end
		end)

		-- audit
		local lights, neon, named, guis = 0, 0, 0, 0
		for _, root in ipairs(hint and { safe, hint } or { safe }) do -- WOR-39 npc hint
			for _, d in ipairs(root:GetDescendants()) do
				if d:IsA("Light") then
					lights += 1
				end
				if d:IsA("BasePart") and d.Material == Enum.Material.Neon then
					neon += 1
				end
				if string.find(string.lower(d.Name), "door", 1, true) then
					named += 1
				end
				if d:IsA("SurfaceGui") then
					d.LightInfluence = 1
					d.AlwaysOnTop = false
					guis += 1
				end
			end
		end
		local sLo, sHi = boundsOf(safe)
		local hLo, hHi = Vector3.zero, Vector3.zero -- WOR-39 npc hint
		if hint then -- WOR-39 npc hint
			hLo, hHi = boundsOf(hint) -- WOR-39 npc hint
		end -- WOR-39 npc hint
		log("AUDIT|safe %s yaw %.0f|bounds x %.2f..%.2f y %.2f..%.2f z %.2f..%.2f|hint %s|bounds x %.2f..%.2f z %.2f..%.2f|lights %d|neon %d|door-named %d|surfaceguis %d|golf %s",
			v3(R.Position), math.deg(select(2, R:ToOrientation())), sLo.X, sHi.X, sLo.Y, sHi.Y, sLo.Z, sHi.Z,
			(hint and v3(rootOf(hint, "HintRoot").Position) or "retired/none"), hLo.X, hHi.X, hLo.Z, hHi.Z, lights, neon, named, guis, golf and "locked in safe" or "MISSING") -- WOR-39 npc hint
	end)
	if not ok then
		log("ERROR %s", tostring(err))
	end
end)
