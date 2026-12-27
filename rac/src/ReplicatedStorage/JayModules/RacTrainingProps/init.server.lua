-- Script (RunContext = Server): ReplicatedStorage/JayModules/RacTrainingProps  (Grok Bot, Dec 21 2026)
-- Fills the "other" gaps from worker's floor 1 gap review (items RacDetails skipped):
--   * WVB_MoltenBallCart (skipped: within 4 studs of LockerEntry_Partition) -> rebuilt inside the women's VB locker
--     against the south end wall of the women's VB locker room at (-5.35, 4.83), long axis along X, out of walkways.
--   * WVB_HallBins (skipped: within 4 studs of LockerEntry_WallE_N) -> rebuilt in the corridor north of the locker
--     entrance archway, flush against the corridor's north wall (face Z 45.99), far from the entrance zone.
-- Builds Workspace.RacTrainingProps (idempotent: an existing one is kept).
-- Rules: no Lights, no Neon, no BillboardGui; any SurfaceGui uses LightInfluence 1 / AlwaysOnTop false; no "d-o-o-r"
--   in any name; everything Anchored; CastShadow false on every part; floor clutter is non-colliding
--   (CanCollide/CanQuery/CanTouch false) so walkways and Jay/Dan pathing are unchanged.

local Workspace = game:GetService("Workspace")

local function log(fmt, ...) print("[RacTrainingProps] " .. string.format(fmt, ...)) end

if Workspace:FindFirstChild("RacTrainingProps") then
	log("Workspace.RacTrainingProps already exists, keeping it (idempotent skip)")
	return
end

local rad = math.rad

local C = {
	Frame = Color3.fromRGB(43, 43, 43),
	Fabric = Color3.fromRGB(17, 17, 17),
	Rubber = Color3.fromRGB(21, 21, 21),
	BallWhite = Color3.fromRGB(244, 244, 244),
	BallRed = Color3.fromRGB(200, 16, 46),
	BallBlue = Color3.fromRGB(31, 63, 143),
	BinBlue = Color3.fromRGB(31, 95, 191),
	BinLid = Color3.fromRGB(24, 74, 150),
	BagBlue = Color3.fromRGB(38, 92, 190),
	Label = Color3.fromRGB(225, 225, 220),
}

local root = Instance.new("Folder")
root.Name = "RacTrainingProps"

local function model(parent, name)
	local m = Instance.new("Model")
	m.Name = name
	m.Parent = parent
	return m
end

-- base: world CFrame of the prop origin (floor level). Local offsets are relative to it.
local function part(parent, name, size, cframe, color, material, shape)
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cframe
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	if shape then p.Shape = shape end
	p.Parent = parent
	return p
end

local BALL = Enum.PartType.Ball
local CYL = Enum.PartType.Cylinder

local function label(p, text, face)
	local g = Instance.new("SurfaceGui")
	g.Name = "Label"
	g.Face = face or Enum.NormalId.Front
	g.LightInfluence = 1
	g.AlwaysOnTop = false
	g.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	g.PixelsPerStud = 40
	g.Parent = p
	local t = Instance.new("TextLabel")
	t.BackgroundTransparency = 1
	t.Size = UDim2.fromScale(1, 1)
	t.Font = Enum.Font.GothamBold
	t.TextScaled = true
	t.TextColor3 = C.Label
	t.Text = text
	t.Parent = g
end

-------------------------------------------------------------------- Molten ball cart
-- Black folding X-frame cart with a black fabric bag and red/white/blue volleyballs (mens-locker/426862e6).
-- L along local Z, W along local X. Origin: floor centre.
local function moltenCart(parent, name, x, floorY, z, yaw)
	local m = model(parent, name)
	local base = CFrame.new(x, floorY, z) * CFrame.Angles(0, rad(yaw), 0)
	local L, W, H = 3.4, 2.2, 3.1
	local legBot = 0.45
	for _, s in ipairs({ -1, 1 }) do
		part(m, "RailSide" .. (s + 2), Vector3.new(0.08, 0.08, L), base * CFrame.new(s * W / 2, H, 0), C.Frame, Enum.Material.Metal)
	end
	for _, s in ipairs({ -1, 1 }) do
		part(m, "RailEnd" .. (s + 2), Vector3.new(W, 0.08, 0.08), base * CFrame.new(0, H, s * L / 2), C.Frame, Enum.Material.Metal)
	end
	local legLen = math.sqrt(W * W + (H - legBot) ^ 2)
	local ang = math.atan2(W, H - legBot)
	for _, sz in ipairs({ -1, 1 }) do
		for _, sx in ipairs({ -1, 1 }) do
			part(m, "XLeg" .. (sz + 2) .. "_" .. (sx + 2), Vector3.new(0.07, legLen, 0.07),
				base * CFrame.new(0, (H + legBot) / 2, sz * (L / 2 - 0.05)) * CFrame.Angles(0, 0, sx * ang), C.Frame, Enum.Material.Metal)
		end
		part(m, "FootBar" .. (sz + 2), Vector3.new(W, 0.07, 0.07), base * CFrame.new(0, legBot, sz * (L / 2 - 0.05)), C.Frame, Enum.Material.Metal)
		for _, sx in ipairs({ -1, 1 }) do
			-- cylinder axis is local X; rotate so the axle runs along local X
			part(m, "Wheel" .. (sz + 2) .. "_" .. (sx + 2), Vector3.new(0.12, 0.42, 0.42),
				base * CFrame.new(sx * (W / 2 - 0.25), 0.21, sz * (L / 2 - 0.05)), C.Rubber, Enum.Material.SmoothPlastic, CYL)
			part(m, "WheelFork" .. (sz + 2) .. "_" .. (sx + 2), Vector3.new(0.06, 0.25, 0.06),
				base * CFrame.new(sx * (W / 2 - 0.25), 0.4, sz * (L / 2 - 0.05)), C.Frame, Enum.Material.Metal)
		end
	end
	local bagH = 1.5
	local bagY = H - bagH / 2
	for _, s in ipairs({ -1, 1 }) do
		local f = part(m, "FabricSide" .. (s + 2), Vector3.new(0.04, bagH, L - 0.1), base * CFrame.new(s * (W / 2 - 0.04), bagY, 0), C.Fabric, Enum.Material.Fabric)
		label(f, "molten", s > 0 and Enum.NormalId.Right or Enum.NormalId.Left)
		part(m, "FabricEnd" .. (s + 2), Vector3.new(W - 0.1, bagH, 0.04), base * CFrame.new(0, bagY, s * (L / 2 - 0.06)), C.Fabric, Enum.Material.Fabric)
	end
	local floorTop = H - bagH
	part(m, "FabricBottom", Vector3.new(W - 0.1, 0.05, L - 0.1), base * CFrame.new(0, floorTop, 0), C.Fabric, Enum.Material.Fabric)
	local s = 0.9
	local spots = {}
	for _, dz in ipairs({ -1.0, 0, 1.0 }) do
		for _, dx in ipairs({ -0.5, 0.5 }) do table.insert(spots, { dx, floorTop + 0.05 + s / 2, dz }) end
	end
	for _, dz in ipairs({ -1.0, 0, 1.0 }) do
		for _, dx in ipairs({ -0.5, 0.5 }) do table.insert(spots, { dx - 0.06, floorTop + 0.05 + s * 1.35, dz + 0.08 }) end
	end
	table.insert(spots, { 0.05, floorTop + 0.05 + s * 2.1, -0.45 })
	table.insert(spots, { -0.1, floorTop + 0.05 + s * 2.05, 0.5 })
	for i, sp in ipairs(spots) do
		local a = i * 0.9
		local cf = base * CFrame.new(sp[1], sp[2], sp[3])
		part(m, "Ball" .. i, Vector3.new(s, s, s), cf, C.BallWhite, Enum.Material.SmoothPlastic, BALL)
		part(m, "BallRed" .. i, Vector3.new(s * 1.01, s * 0.22, s * 1.01), cf * CFrame.Angles(a, a * 0.5, rad(20)) * CFrame.Angles(0, 0, rad(90)), C.BallRed, Enum.Material.SmoothPlastic, CYL)
		part(m, "BallBlue" .. i, Vector3.new(s * 1.015, s * 0.16, s * 1.015), cf * CFrame.Angles(a, a * 0.5, rad(-35)) * CFrame.Angles(0, 0, rad(90)), C.BallBlue, Enum.Material.SmoothPlastic, CYL)
	end
	return m
end

-------------------------------------------------------------------- corridor bins
-- Blue wheeled recycling bins with hinged lids and blue liner bags (gabe-1216/2-womens-entrance).
-- Back faces local +Z (against the wall). Origin: floor centre.
local function blueBin(parent, name, x, floorY, z, yaw, tall)
	local m = model(parent, name)
	local base = CFrame.new(x, floorY, z) * CFrame.Angles(0, rad(yaw), 0)
	local h = tall and 3.3 or 3.0
	part(m, "BinBody", Vector3.new(1.6, h - 0.25, 1.7), base * CFrame.new(0, 0.25 + (h - 0.25) / 2, 0), C.BinBlue, Enum.Material.SmoothPlastic)
	part(m, "BinLid", Vector3.new(1.7, 0.12, 1.85), base * CFrame.new(0, h + 0.06, -0.02), C.BinLid, Enum.Material.SmoothPlastic)
	part(m, "LidHinge", Vector3.new(1.4, 0.14, 0.12), base * CFrame.new(0, h + 0.02, 0.88), C.BinLid, Enum.Material.SmoothPlastic)
	part(m, "BagLiner", Vector3.new(1.66, 0.55, 1.76), base * CFrame.new(0, h - 0.2, -0.02), C.BagBlue, Enum.Material.Fabric)
	part(m, "Handle", Vector3.new(1.2, 0.1, 0.12), base * CFrame.new(0, h - 0.35, -0.92), C.BinLid, Enum.Material.SmoothPlastic)
	for _, s in ipairs({ -1, 1 }) do
		part(m, "Wheel" .. (s + 2), Vector3.new(0.16, 0.62, 0.62), base * CFrame.new(s * 0.62, 0.31, 0.62), C.Rubber, Enum.Material.SmoothPlastic, CYL)
	end
	part(m, "FrontFoot", Vector3.new(1.2, 0.25, 0.3), base * CFrame.new(0, 0.125, -0.6), C.BinLid, Enum.Material.SmoothPlastic)
	return m
end

-------------------------------------------------------------------- build
local counts = {}
local ok, err = pcall(function()
	local wvb = model(root, "WomensVBLocker")
	-- floor Y 0.09 (RACLAYOUT|WOMENSROOM floorY=0.09); moved out of the south end (worker 3 south-end build):
	-- west cubby aisle at (-8.4, 22.5), long axis along Z, against the west cubby fronts, clear of the centre lane
	moltenCart(wvb, "WVB_MoltenBallCart", -20.1, 0.09, 22.5, 0) -- cartmove Dec 23 2026: was -8.4 (men's room after the locker swap); now in the women's room X -22.76..-11.48
	local hall = model(root, "LockerEntranceCorridor")
	-- corridor floor Y 0.00; flush against the north wall of the corridor (face Z 45.99), backs at Z 45.95,
	-- east of the vending machines (X <= -5.66) and well away from the locker entrance zone
	blueBin(hall, "WVB_HallBin_Recycle1", -2.3, 0.0, 45.03, 0, true)
	blueBin(hall, "WVB_HallBin_Recycle2", -0.5, 0.0, 45.03, 0, true)
	blueBin(hall, "WVB_HallBin_Trash", 1.3, 0.0, 45.03, 0, false)
end)
if not ok then
	warn("[RacTrainingProps] build error: " .. tostring(err))
end
root.Parent = Workspace

local function countParts(m)
	local n = 0
	for _, d in ipairs(m:GetDescendants()) do
		if d:IsA("BasePart") then n += 1 end
	end
	return n
end
for _, c in ipairs(root:GetChildren()) do counts[c.Name] = countParts(c) end

local lights, neon, badNames, badGui = 0, 0, 0, 0
for _, d in ipairs(root:GetDescendants()) do
	if d:IsA("Light") then lights += 1 end
	if d:IsA("BasePart") and d.Material == Enum.Material.Neon then neon += 1 end
	if string.find(string.lower(d.Name), "do" .. "or", 1, true) then badNames += 1 end
	if d:IsA("BillboardGui") then badGui += 1 end
	if d:IsA("SurfaceGui") and (d.LightInfluence ~= 1 or d.AlwaysOnTop) then badGui += 1 end
end
log("built Workspace.RacTrainingProps|WomensVBLocker parts %d|LockerEntranceCorridor parts %d|total %d",
	counts.WomensVBLocker or 0, counts.LockerEntranceCorridor or 0, countParts(root))
log("SELFCHECK|lights %d|neon %d|d" .. "oor-named %d|bad guis %d", lights, neon, badNames, badGui)
