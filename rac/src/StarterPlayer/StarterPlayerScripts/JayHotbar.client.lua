-- LocalScript: 2-slot hotbar with 2D drawn icons per item
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local StarterGui = game:GetService("StarterGui")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Modules = ReplicatedStorage:WaitForChild("JayModules")
local Remotes = require(Modules:WaitForChild("Remotes"))
local Items = require(Modules:WaitForChild("Items"))
local RacInvLogic = require(Modules:WaitForChild("RacInventory"):WaitForChild("Logic"))
-- RarityBorder: shared chest-item tier colours (RacBoostItems/Rarity); optional, hotbar works without it.
local Rarity = nil -- RarityBorder
do -- RarityBorder
	local okR, modR = pcall(function() -- RarityBorder
		local boost = Modules:WaitForChild("RacBoostItems", 10) -- RarityBorder
		return boost and require(boost:WaitForChild("Rarity", 5)) -- RarityBorder
	end) -- RarityBorder
	if okR and type(modR) == "table" then -- RarityBorder
		Rarity = modR -- RarityBorder
	end -- RarityBorder
end -- RarityBorder
-- rbICON: optional 3D ViewportFrame item icons (RacItemIcons); hotbar keeps its 2D icons if missing.
local RacItemIcons = nil -- rbICON
do -- rbICON
	local okI, modI = pcall(function() -- rbICON
		return require(Modules:WaitForChild("RacItemIcons", 5)) -- rbICON
	end) -- rbICON
	if okI and type(modI) == "table" and type(modI.Make) == "function" then -- rbICON
		RacItemIcons = modI -- rbICON
	end -- rbICON
end -- rbICON
local function applyRarityBorder(slot, itemId) -- RarityBorder
	local b = slot:FindFirstChild("RarityBorder") -- RarityBorder
	local col = nil -- RarityBorder
	if Rarity and type(itemId) == "string" and itemId ~= "" and type(Rarity.borderColor) == "function" then -- RarityBorder
		local okC, c = pcall(Rarity.borderColor, itemId) -- RarityBorder
		if okC then col = c end -- RarityBorder
	end -- RarityBorder
	if not col then -- RarityBorder
		if b then b.Enabled = false end -- RarityBorder
		return -- RarityBorder
	end -- RarityBorder
	if not b then -- RarityBorder
		b = Instance.new("UIStroke") -- RarityBorder
		b.Name = "RarityBorder" -- RarityBorder
		b.ApplyStrokeMode = Enum.ApplyStrokeMode.Border -- RarityBorder
		b.Thickness = 2.5 -- RarityBorder
		b.Parent = slot -- RarityBorder
	end -- RarityBorder
	b.Color = col -- RarityBorder
	b.Enabled = true -- RarityBorder
end -- RarityBorder

local SLOT_COUNT = RacInvLogic.SLOT_COUNT
local SLOT_SIZE = 52
local SLOT_GAP = 6

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local function hideDefaultBackpack()
	pcall(function()
		StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, false)
	end)
end
hideDefaultBackpack()
ReplicatedStorage:GetAttributeChangedSignal("RacGameStarted"):Connect(hideDefaultBackpack)

local stateFolder = ReplicatedStorage:FindFirstChild("JayHotbarState")
if not stateFolder then
	stateFolder = Instance.new("Folder")
	stateFolder.Name = "JayHotbarState"
	stateFolder.Parent = ReplicatedStorage
end

local gui = Instance.new("ScreenGui")
gui.Name = "JayHotbar"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.Parent = playerGui

local bar = Instance.new("Frame")
bar.Name = "Bar"
bar.AnchorPoint = Vector2.new(0.5, 1)
bar.Position = UDim2.new(0.5, 0, 1, -18)
local OFFHAND_GAP = 10
bar.Size = UDim2.fromOffset(SLOT_SIZE + OFFHAND_GAP + SLOT_GAP + SLOT_COUNT * SLOT_SIZE + (SLOT_COUNT - 1) * SLOT_GAP, SLOT_SIZE)
bar.BackgroundTransparency = 1
bar.Parent = gui

local layout = Instance.new("UIListLayout")
layout.FillDirection = Enum.FillDirection.Horizontal
layout.Padding = UDim.new(0, SLOT_GAP)
layout.SortOrder = Enum.SortOrder.LayoutOrder
layout.Parent = bar

local status = Instance.new("TextLabel")
status.Name = "Status"
status.AnchorPoint = Vector2.new(0.5, 1)
status.Position = UDim2.new(0.5, 0, 1, -80)
status.Size = UDim2.new(0.9, 0, 0, 68)
status.TextWrapped = true
status.TextYAlignment = Enum.TextYAlignment.Bottom
local bounds = Instance.new("UISizeConstraint")
bounds.MaxSize = Vector2.new(560, 68)
bounds.Parent = status
status.BackgroundTransparency = 1
status.Font = Enum.Font.GothamBold
status.TextSize = 16
status.TextColor3 = Color3.fromRGB(240, 240, 245)
status.TextStrokeTransparency = 0.4
status.Text = ""
status.Parent = gui

local selected = 1
local slotsData = table.create(SLOT_COUNT, "")
local slots = {}

local function corner(parent, r)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, r or 3)
	c.Parent = parent
	return c
end

local function box(parent, name, pos, size, color)
	local f = Instance.new("Frame")
	f.Name = name
	f.BorderSizePixel = 0
	f.BackgroundColor3 = color
	f.Position = pos
	f.Size = size
	f.Parent = parent
	return f
end

local function iconRoot(parent, name)
	local root = Instance.new("Frame")
	root.Name = name
	root.BackgroundTransparency = 1
	root.AnchorPoint = Vector2.new(0.5, 0.5)
	root.Position = UDim2.fromScale(0.5, 0.56)
	root.Size = UDim2.fromOffset(40, 32)
	root.Visible = false
	root.Parent = parent
	return root
end

local function buildAllIcons(parent)
	local folder = Instance.new("Folder")
	folder.Name = "ItemIcons"
	folder.Parent = parent

	-- Candle (11:13 PM: the flashlight became a handheld candle)
	do
		local root = iconRoot(folder, "Candle")
		local dish = box(root, "Dish", UDim2.fromOffset(10, 27), UDim2.fromOffset(20, 3), Color3.fromRGB(150, 112, 52))
		corner(dish, 1)
		local ring = box(root, "Ring", UDim2.fromOffset(30, 24), UDim2.fromOffset(5, 5), Color3.fromRGB(150, 112, 52))
		ring.BackgroundTransparency = 1
		local rs = Instance.new("UIStroke")
		rs.Color = Color3.fromRGB(150, 112, 52)
		rs.Thickness = 1.5
		rs.Parent = ring
		corner(ring, 3)
		local wax = box(root, "Wax", UDim2.fromOffset(16, 12), UDim2.fromOffset(8, 15), Color3.fromRGB(236, 228, 204))
		corner(wax, 2)
		local drip = box(root, "Drip", UDim2.fromOffset(22, 14), UDim2.fromOffset(2, 6), Color3.fromRGB(226, 216, 188))
		corner(drip, 1)
		box(root, "Wick", UDim2.fromOffset(19, 9), UDim2.fromOffset(1, 3), Color3.fromRGB(30, 26, 22))
		local flame = box(root, "Flame", UDim2.fromOffset(17, 2), UDim2.fromOffset(6, 8), Color3.fromRGB(255, 176, 60))
		corner(flame, 3)
		local core = box(root, "Core", UDim2.fromOffset(19, 5), UDim2.fromOffset(2, 4), Color3.fromRGB(255, 236, 170))
		corner(core, 1)
	end

	-- Bennet (lying, face right-side up: crown left, chin toward body)
	do
		local root = iconRoot(folder, "Bennet")
		local swaddle = box(root, "Swaddle", UDim2.fromOffset(4, 10), UDim2.fromOffset(32, 18), Color3.fromRGB(90, 150, 220))
		corner(swaddle, 9)
		local head = box(root, "Head", UDim2.fromOffset(2, 8), UDim2.fromOffset(12, 14), Color3.fromRGB(255, 214, 170))
		corner(head, 7)
		box(root, "BrowL", UDim2.fromOffset(4, 9), UDim2.fromOffset(3, 2), Color3.fromRGB(90, 55, 40))
		box(root, "BrowR", UDim2.fromOffset(9, 9), UDim2.fromOffset(3, 2), Color3.fromRGB(90, 55, 40))
		box(root, "EyeWL", UDim2.fromOffset(4, 12), UDim2.fromOffset(4, 3), Color3.fromRGB(255, 255, 255))
		box(root, "EyeWR", UDim2.fromOffset(9, 12), UDim2.fromOffset(4, 3), Color3.fromRGB(255, 255, 255))
		box(root, "EyeL", UDim2.fromOffset(5, 12), UDim2.fromOffset(2, 2), Color3.fromRGB(30, 30, 40))
		box(root, "EyeR", UDim2.fromOffset(10, 12), UDim2.fromOffset(2, 2), Color3.fromRGB(30, 30, 40))
		box(root, "Mouth", UDim2.fromOffset(6, 17), UDim2.fromOffset(6, 2), Color3.fromRGB(220, 90, 110))
	end

	-- Cigar
	do
		local root = iconRoot(folder, "JoeWirthCigar")
		local stick = box(root, "Stick", UDim2.fromOffset(3, 13), UDim2.fromOffset(30, 7), Color3.fromRGB(110, 65, 35))
		corner(stick, 3)
		local band = box(root, "Band", UDim2.fromOffset(18, 12), UDim2.fromOffset(6, 9), Color3.fromRGB(180, 40, 40))
		corner(band, 1)
		local ash = box(root, "Ash", UDim2.fromOffset(1, 12), UDim2.fromOffset(5, 9), Color3.fromRGB(190, 190, 185))
		corner(ash, 2)
		local ember = box(root, "Ember", UDim2.fromOffset(0, 13), UDim2.fromOffset(3, 7), Color3.fromRGB(255, 90, 20))
		corner(ember, 2)
	end

	-- Geek Bar (small blue vape)
	do
		local root = iconRoot(folder, "JaysGeekBar")
		local body = box(root, "Body", UDim2.fromOffset(13, 4), UDim2.fromOffset(14, 24), Color3.fromRGB(40, 90, 180))
		corner(body, 4)
		local screen = box(root, "Screen", UDim2.fromOffset(16, 10), UDim2.fromOffset(8, 8), Color3.fromRGB(120, 220, 255))
		corner(screen, 2)
		local tip = box(root, "Tip", UDim2.fromOffset(15, 1), UDim2.fromOffset(10, 5), Color3.fromRGB(25, 30, 40))
		corner(tip, 2)
		box(root, "Base", UDim2.fromOffset(13, 26), UDim2.fromOffset(14, 4), Color3.fromRGB(30, 60, 120))
	end

	-- Fidget spinner (all blue)
	do
		local root = iconRoot(folder, "JaysFidgetSpinner")
		local hub = box(root, "Hub", UDim2.fromOffset(14, 11), UDim2.fromOffset(12, 12), Color3.fromRGB(40, 110, 220))
		corner(hub, 6)
		local ring = box(root, "Ring", UDim2.fromOffset(16, 13), UDim2.fromOffset(8, 8), Color3.fromRGB(25, 70, 160))
		corner(ring, 4)
		local a = box(root, "A", UDim2.fromOffset(2, 12), UDim2.fromOffset(10, 10), Color3.fromRGB(55, 130, 235))
		corner(a, 5)
		local b = box(root, "B", UDim2.fromOffset(28, 12), UDim2.fromOffset(10, 10), Color3.fromRGB(55, 130, 235))
		corner(b, 5)
		local c = box(root, "C", UDim2.fromOffset(15, 22), UDim2.fromOffset(10, 10), Color3.fromRGB(55, 130, 235))
		corner(c, 5)
		box(root, "ArmA", UDim2.fromOffset(10, 14), UDim2.fromOffset(8, 4), Color3.fromRGB(25, 70, 160))
		box(root, "ArmB", UDim2.fromOffset(22, 14), UDim2.fromOffset(8, 4), Color3.fromRGB(25, 70, 160))
		box(root, "ArmC", UDim2.fromOffset(16, 18), UDim2.fromOffset(4, 6), Color3.fromRGB(25, 70, 160))
	end

	-- Heat pack (beige quilted moist pack)
	do
		local root = iconRoot(folder, "HeatPack")
		local pack = box(root, "Pack", UDim2.fromOffset(4, 8), UDim2.fromOffset(32, 18), Color3.fromRGB(210, 195, 165))
		corner(pack, 3)
		-- quilt lines
		for i = 0, 3 do
			box(root, "Q" .. i, UDim2.fromOffset(6 + i * 7, 9), UDim2.fromOffset(5, 16), Color3.fromRGB(185, 170, 140))
		end
		box(root, "LoopL", UDim2.fromOffset(2, 6), UDim2.fromOffset(3, 4), Color3.fromRGB(245, 245, 240))
		box(root, "LoopR", UDim2.fromOffset(35, 6), UDim2.fromOffset(3, 4), Color3.fromRGB(245, 245, 240))
	end

	-- Golf clubs (bag + shafts)
	do
		local root = iconRoot(folder, "GolfClubs")
		local bag = box(root, "Bag", UDim2.fromOffset(10, 12), UDim2.fromOffset(18, 18), Color3.fromRGB(35, 90, 55))
		corner(bag, 3)
		box(root, "Strap", UDim2.fromOffset(8, 14), UDim2.fromOffset(3, 12), Color3.fromRGB(50, 50, 55))
		box(root, "S1", UDim2.fromOffset(14, 2), UDim2.fromOffset(3, 14), Color3.fromRGB(190, 195, 205))
		box(root, "S2", UDim2.fromOffset(20, 4), UDim2.fromOffset(3, 12), Color3.fromRGB(190, 195, 205))
		box(root, "H1", UDim2.fromOffset(12, 0), UDim2.fromOffset(8, 4), Color3.fromRGB(220, 220, 230))
	end

	-- RAC keycard
	do
		local root = iconRoot(folder, "RACKeycard")
		local card = box(root, "Card", UDim2.fromOffset(6, 6), UDim2.fromOffset(28, 20), Color3.fromRGB(30, 90, 160))
		corner(card, 3)
		local mag = box(root, "Mag", UDim2.fromOffset(8, 8), UDim2.fromOffset(4, 16), Color3.fromRGB(20, 20, 20))
		local chip = box(root, "Chip", UDim2.fromOffset(20, 10), UDim2.fromOffset(10, 8), Color3.fromRGB(220, 190, 80))
		corner(chip, 1)
	end
	-- Old brass key (upstairs room, RAC builder key1)
	do
		local root = iconRoot(folder, "UpstairsKey")
		local bow = box(root, "Bow", UDim2.fromOffset(3, 9), UDim2.fromOffset(14, 14), Color3.fromRGB(176, 138, 62))
		corner(bow, 7)
		local hole = box(root, "Hole", UDim2.fromOffset(7, 13), UDim2.fromOffset(6, 6), Color3.fromRGB(28, 28, 32))
		corner(hole, 3)
		box(root, "Shaft", UDim2.fromOffset(16, 14), UDim2.fromOffset(20, 4), Color3.fromRGB(176, 138, 62))
		box(root, "Bit1", UDim2.fromOffset(30, 18), UDim2.fromOffset(4, 7), Color3.fromRGB(150, 116, 52))
		box(root, "Bit2", UDim2.fromOffset(24, 18), UDim2.fromOffset(3, 5), Color3.fromRGB(150, 116, 52))
	end

	-- Joe Wirth's Brass Key (rev 4: cigar room key from Sam)
	do
		local root = iconRoot(folder, "CigarRoomKey")
		local bow = box(root, "Bow", UDim2.fromOffset(3, 9), UDim2.fromOffset(14, 14), Color3.fromRGB(196, 154, 70))
		corner(bow, 7)
		local gem = box(root, "Gem", UDim2.fromOffset(7, 13), UDim2.fromOffset(6, 6), Color3.fromRGB(130, 20, 30))
		corner(gem, 3)
		box(root, "Shaft", UDim2.fromOffset(16, 14), UDim2.fromOffset(20, 4), Color3.fromRGB(196, 154, 70))
		box(root, "Bit1", UDim2.fromOffset(31, 18), UDim2.fromOffset(4, 8), Color3.fromRGB(170, 130, 56))
		box(root, "Bit2", UDim2.fromOffset(25, 18), UDim2.fromOffset(3, 6), Color3.fromRGB(170, 130, 56))
	end

	-- Alex Lilly Smelling Salts (small brown bottle with white label)
	do
		local root = iconRoot(folder, "AlexLillySmellingSalts")
		local cap = box(root, "Cap", UDim2.fromOffset(15, 3), UDim2.fromOffset(10, 5), Color3.fromRGB(36, 36, 42))
		corner(cap, 2)
		local body = box(root, "Bottle", UDim2.fromOffset(12, 8), UDim2.fromOffset(16, 21), Color3.fromRGB(115, 66, 30))
		corner(body, 4)
		local lbl = box(root, "Label", UDim2.fromOffset(13, 13), UDim2.fromOffset(14, 11), Color3.fromRGB(238, 236, 228))
		corner(lbl, 1)
		box(root, "Line", UDim2.fromOffset(15, 17), UDim2.fromOffset(10, 2), Color3.fromRGB(60, 48, 38))
	end

	-- Brady Ruth Energy Drink (white can with slate teal band)
	do
		local root = iconRoot(folder, "BradyRuthEnergy")
		local rim = box(root, "Rim", UDim2.fromOffset(14, 2), UDim2.fromOffset(12, 3), Color3.fromRGB(178, 184, 190))
		corner(rim, 1)
		local can = box(root, "Can", UDim2.fromOffset(13, 5), UDim2.fromOffset(14, 24), Color3.fromRGB(238, 240, 242))
		corner(can, 3)
		box(root, "Stripe", UDim2.fromOffset(13, 10), UDim2.fromOffset(14, 5), Color3.fromRGB(38, 78, 92))
		box(root, "Mark", UDim2.fromOffset(16, 18), UDim2.fromOffset(8, 3), Color3.fromRGB(38, 78, 92))
	end

	-- Chest Geek Bar (blue-raspberry teal/purple vape)
	do
		local root = iconRoot(folder, "ChestGeekBar")
		local tip = box(root, "Tip", UDim2.fromOffset(17, 2), UDim2.fromOffset(6, 5), Color3.fromRGB(28, 24, 38))
		corner(tip, 2)
		local body = box(root, "Body", UDim2.fromOffset(14, 6), UDim2.fromOffset(12, 23), Color3.fromRGB(42, 148, 168))
		corner(body, 3)
		local lower = box(root, "Lower", UDim2.fromOffset(14, 18), UDim2.fromOffset(12, 11), Color3.fromRGB(98, 48, 148))
		corner(lower, 3)
		local scr = box(root, "Screen", UDim2.fromOffset(17, 10), UDim2.fromOffset(6, 6), Color3.fromRGB(122, 212, 224))
		corner(scr, 1)
	end

	-- Frisbee (bright orange flat disc with raised rim) -- rb68 Frisbee
	do
		local root = iconRoot(folder, "Frisbee")
		local outer = box(root, "Rim", UDim2.fromOffset(4, 9), UDim2.fromOffset(32, 14), Color3.fromRGB(238, 102, 16))
		corner(outer, 7)
		local plate = box(root, "Plate", UDim2.fromOffset(7, 11), UDim2.fromOffset(26, 9), Color3.fromRGB(255, 128, 36))
		corner(plate, 5)
	end

	-- CrumbleCookie (tan cookie with pink frosting on a pink box)
	do -- CrumbleCookie
		local root = iconRoot(folder, "CrumbleCookie")
		local boxB = box(root, "Box", UDim2.fromOffset(3, 20), UDim2.fromOffset(34, 10), Color3.fromRGB(224, 128, 172))
		corner(boxB, 2)
		local cookie = box(root, "Cookie", UDim2.fromOffset(7, 6), UDim2.fromOffset(26, 20), Color3.fromRGB(206, 150, 88))
		corner(cookie, 13)
		local frost = box(root, "Frosting", UDim2.fromOffset(10, 8), UDim2.fromOffset(20, 15), Color3.fromRGB(250, 140, 186))
		corner(frost, 10)
		box(root, "Chip1", UDim2.fromOffset(14, 12), UDim2.fromOffset(3, 3), Color3.fromRGB(78, 46, 28))
		box(root, "Chip2", UDim2.fromOffset(23, 16), UDim2.fromOffset(3, 3), Color3.fromRGB(78, 46, 28))
	end

	-- helmet PaulsHelmet: glossy royal-blue helmet with dark vents and a black chin strap
	do
		local blue = Color3.fromRGB(24, 58, 190)
		local root = iconRoot(folder, "PaulsHelmet")
		local dome = box(root, "Dome", UDim2.fromOffset(9, 2), UDim2.fromOffset(22, 20), blue)
		corner(dome, 10)
		for i, xy in ipairs({ { 15, 6 }, { 22, 5 }, { 13, 11 }, { 25, 10 } }) do
			local v = box(root, "Vent" .. i, UDim2.fromOffset(xy[1], xy[2]), UDim2.fromOffset(3, 3), Color3.fromRGB(8, 10, 22))
			corner(v, 2)
		end
		local flapL = box(root, "EarFlapLeft", UDim2.fromOffset(8, 14), UDim2.fromOffset(5, 10), blue)
		corner(flapL, 2)
		local flapR = box(root, "EarFlapRight", UDim2.fromOffset(27, 14), UDim2.fromOffset(5, 10), blue)
		corner(flapR, 2)
		box(root, "Strap", UDim2.fromOffset(14, 25), UDim2.fromOffset(12, 2), Color3.fromRGB(18, 18, 20))
	end


	-- rb67 IndianaShorts (red mesh shorts, white waistband, white double hem stripes)
	do
		local root = iconRoot(folder, "IndianaShorts")
		local red = Color3.fromRGB(176, 28, 36)
		local white = Color3.fromRGB(240, 240, 236)
		box(root, "Waist", UDim2.fromOffset(7, 4), UDim2.fromOffset(26, 4), white)
		box(root, "Body", UDim2.fromOffset(7, 8), UDim2.fromOffset(26, 8), red)
		box(root, "LegL", UDim2.fromOffset(7, 16), UDim2.fromOffset(11, 12), red)
		box(root, "LegR", UDim2.fromOffset(22, 16), UDim2.fromOffset(11, 12), red)
		box(root, "HemL1", UDim2.fromOffset(7, 22), UDim2.fromOffset(11, 1), white)
		box(root, "HemL2", UDim2.fromOffset(7, 25), UDim2.fromOffset(11, 1), white)
		box(root, "HemR1", UDim2.fromOffset(22, 22), UDim2.fromOffset(11, 1), white)
		box(root, "HemR2", UDim2.fromOffset(22, 25), UDim2.fromOffset(11, 1), white)
	end

	-- Jackson Dart Jersey (navy jersey with red trim and a white 2) -- jersey JacksonDartJersey
	do -- jersey JacksonDartJersey
		local root = iconRoot(folder, "JacksonDartJersey")
		local navy = Color3.fromRGB(24, 34, 74)
		local red = Color3.fromRGB(176, 28, 38)
		local sl = box(root, "SleeveL", UDim2.fromOffset(2, 5), UDim2.fromOffset(9, 9), navy)
		corner(sl, 2)
		local sr = box(root, "SleeveR", UDim2.fromOffset(29, 5), UDim2.fromOffset(9, 9), navy)
		corner(sr, 2)
		local body = box(root, "Body", UDim2.fromOffset(9, 4), UDim2.fromOffset(22, 26), navy)
		corner(body, 2)
		box(root, "Hem", UDim2.fromOffset(9, 27), UDim2.fromOffset(22, 3), red)
		box(root, "Collar", UDim2.fromOffset(16, 4), UDim2.fromOffset(8, 3), red)
		local num = Instance.new("TextLabel")
		num.Name = "Number"
		num.BackgroundTransparency = 1
		num.Position = UDim2.fromOffset(9, 9)
		num.Size = UDim2.fromOffset(22, 17)
		num.Font = Enum.Font.GothamBlack
		num.TextScaled = true
		num.TextColor3 = Color3.fromRGB(236, 236, 232)
		num.Text = "2"
		num.Parent = root
	end

		-- rbFALLBACK Volleyball (EPIC): white ball with curved blue and yellow panel lines; shown when the rbICON 3D icon is unavailable
		do -- rbFALLBACK
			local root = iconRoot(folder, "Volleyball") -- rbFALLBACK
			local ball = box(root, "Ball", UDim2.fromOffset(6, 2), UDim2.fromOffset(28, 28), Color3.fromRGB(244, 244, 240)) -- rbFALLBACK
			corner(ball, 14) -- rbFALLBACK
			local ballEdge = Instance.new("UIStroke") -- rbFALLBACK
			ballEdge.Color = Color3.fromRGB(150, 152, 160) -- rbFALLBACK
			ballEdge.Thickness = 1 -- rbFALLBACK
			ballEdge.Parent = ball -- rbFALLBACK
			local blueL1 = box(root, "BlueL1", UDim2.fromOffset(10.47, 9.25), UDim2.fromOffset(5.81, 2), Color3.fromRGB(30, 80, 185)) -- rbFALLBACK
			corner(blueL1, 1) -- rbFALLBACK
			blueL1.Rotation = 58.5 -- rbFALLBACK
			local blueL2 = box(root, "BlueL2", UDim2.fromOffset(11.91, 13), UDim2.fromOffset(5.81, 2), Color3.fromRGB(30, 80, 185)) -- rbFALLBACK
			corner(blueL2, 1) -- rbFALLBACK
			blueL2.Rotation = 79.5 -- rbFALLBACK
			local blueL3 = box(root, "BlueL3", UDim2.fromOffset(11.91, 17), UDim2.fromOffset(5.81, 2), Color3.fromRGB(30, 80, 185)) -- rbFALLBACK
			corner(blueL3, 1) -- rbFALLBACK
			blueL3.Rotation = 100.5 -- rbFALLBACK
			local blueL4 = box(root, "BlueL4", UDim2.fromOffset(10.47, 20.75), UDim2.fromOffset(5.81, 2), Color3.fromRGB(30, 80, 185)) -- rbFALLBACK
			corner(blueL4, 1) -- rbFALLBACK
			blueL4.Rotation = 121.5 -- rbFALLBACK
			local yelR1 = box(root, "YelR1", UDim2.fromOffset(23.72, 20.75), UDim2.fromOffset(5.81, 2), Color3.fromRGB(236, 190, 40)) -- rbFALLBACK
			corner(yelR1, 1) -- rbFALLBACK
			yelR1.Rotation = -121.5 -- rbFALLBACK
			local yelR2 = box(root, "YelR2", UDim2.fromOffset(22.28, 17), UDim2.fromOffset(5.81, 2), Color3.fromRGB(236, 190, 40)) -- rbFALLBACK
			corner(yelR2, 1) -- rbFALLBACK
			yelR2.Rotation = -100.5 -- rbFALLBACK
			local yelR3 = box(root, "YelR3", UDim2.fromOffset(22.28, 13), UDim2.fromOffset(5.81, 2), Color3.fromRGB(236, 190, 40)) -- rbFALLBACK
			corner(yelR3, 1) -- rbFALLBACK
			yelR3.Rotation = -79.5 -- rbFALLBACK
			local yelR4 = box(root, "YelR4", UDim2.fromOffset(23.72, 9.25), UDim2.fromOffset(5.81, 2), Color3.fromRGB(236, 190, 40)) -- rbFALLBACK
			corner(yelR4, 1) -- rbFALLBACK
			yelR4.Rotation = -58.5 -- rbFALLBACK
			local blueT1 = box(root, "BlueT1", UDim2.fromOffset(21.91, 7.91), UDim2.fromOffset(4.77, 2), Color3.fromRGB(30, 80, 185)) -- rbFALLBACK
			corner(blueT1, 1) -- rbFALLBACK
			blueT1.Rotation = 151.5 -- rbFALLBACK
			local blueT2 = box(root, "BlueT2", UDim2.fromOffset(19.1, 8.88), UDim2.fromOffset(4.77, 2), Color3.fromRGB(30, 80, 185)) -- rbFALLBACK
			corner(blueT2, 1) -- rbFALLBACK
			blueT2.Rotation = 170.5 -- rbFALLBACK
			local blueT3 = box(root, "BlueT3", UDim2.fromOffset(16.13, 8.88), UDim2.fromOffset(4.77, 2), Color3.fromRGB(30, 80, 185)) -- rbFALLBACK
			corner(blueT3, 1) -- rbFALLBACK
			blueT3.Rotation = -170.5 -- rbFALLBACK
			local blueT4 = box(root, "BlueT4", UDim2.fromOffset(13.32, 7.91), UDim2.fromOffset(4.77, 2), Color3.fromRGB(30, 80, 185)) -- rbFALLBACK
			corner(blueT4, 1) -- rbFALLBACK
			blueT4.Rotation = -151.5 -- rbFALLBACK
			local yelB1 = box(root, "YelB1", UDim2.fromOffset(13.32, 22.09), UDim2.fromOffset(4.77, 2), Color3.fromRGB(236, 190, 40)) -- rbFALLBACK
			corner(yelB1, 1) -- rbFALLBACK
			yelB1.Rotation = -28.5 -- rbFALLBACK
			local yelB2 = box(root, "YelB2", UDim2.fromOffset(16.13, 21.12), UDim2.fromOffset(4.77, 2), Color3.fromRGB(236, 190, 40)) -- rbFALLBACK
			corner(yelB2, 1) -- rbFALLBACK
			yelB2.Rotation = -9.5 -- rbFALLBACK
			local yelB3 = box(root, "YelB3", UDim2.fromOffset(19.1, 21.12), UDim2.fromOffset(4.77, 2), Color3.fromRGB(236, 190, 40)) -- rbFALLBACK
			corner(yelB3, 1) -- rbFALLBACK
			yelB3.Rotation = 9.5 -- rbFALLBACK
			local yelB4 = box(root, "YelB4", UDim2.fromOffset(21.91, 22.09), UDim2.fromOffset(4.77, 2), Color3.fromRGB(236, 190, 40)) -- rbFALLBACK
			corner(yelB4, 1) -- rbFALLBACK
			yelB4.Rotation = 28.5 -- rbFALLBACK
		end -- rbFALLBACK

		-- rbFALLBACK GrabberHook (LEGENDARY): blue/black reacher-grabber, silver diagonal pole, black pistol grip with blue trigger, blue claw jaws
		do -- rbFALLBACK
			local root = iconRoot(folder, "GrabberHook") -- rbFALLBACK
			local pole = box(root, "Pole", UDim2.fromOffset(4, 14.5), UDim2.fromOffset(31, 3), Color3.fromRGB(178, 184, 194)) -- rbFALLBACK
			corner(pole, 1) -- rbFALLBACK
			pole.Rotation = -40 -- rbFALLBACK
			local grip = box(root, "Grip", UDim2.fromOffset(0.5, 18), UDim2.fromOffset(6.5, 12.5), Color3.fromRGB(26, 26, 30)) -- rbFALLBACK
			corner(grip, 2) -- rbFALLBACK
			grip.Rotation = 22 -- rbFALLBACK
			local gripEdge = Instance.new("UIStroke") -- rbFALLBACK
			gripEdge.Color = Color3.fromRGB(120, 122, 132) -- rbFALLBACK
			gripEdge.Thickness = 1 -- rbFALLBACK
			gripEdge.Parent = grip -- rbFALLBACK
			local trigger = box(root, "Trigger", UDim2.fromOffset(7.5, 21), UDim2.fromOffset(2.5, 4.5), Color3.fromRGB(34, 104, 214)) -- rbFALLBACK
			corner(trigger, 1) -- rbFALLBACK
			trigger.Rotation = 22 -- rbFALLBACK
			local head = box(root, "Head", UDim2.fromOffset(28.5, 4), UDim2.fromOffset(6, 6), Color3.fromRGB(26, 26, 30)) -- rbFALLBACK
			corner(head, 1) -- rbFALLBACK
			local headEdge = Instance.new("UIStroke") -- rbFALLBACK
			headEdge.Color = Color3.fromRGB(120, 122, 132) -- rbFALLBACK
			headEdge.Thickness = 1 -- rbFALLBACK
			headEdge.Parent = head -- rbFALLBACK
			local jawUpper = box(root, "JawUpper", UDim2.fromOffset(29.5, 2.5), UDim2.fromOffset(9, 3), Color3.fromRGB(34, 104, 214)) -- rbFALLBACK
			corner(jawUpper, 1) -- rbFALLBACK
			jawUpper.Rotation = -48 -- rbFALLBACK
			local jawLower = box(root, "JawLower", UDim2.fromOffset(31.5, 8.5), UDim2.fromOffset(8, 3), Color3.fromRGB(34, 104, 214)) -- rbFALLBACK
			corner(jawLower, 1) -- rbFALLBACK
			jawLower.Rotation = -12 -- rbFALLBACK
		end -- rbFALLBACK

	return folder
end

local function styleSlot(frame, isSelected)
	frame.BackgroundColor3 = isSelected and Color3.fromRGB(55, 55, 62) or Color3.fromRGB(28, 28, 32)
	frame.UIStroke.Color = isSelected and Color3.fromRGB(230, 230, 235) or Color3.fromRGB(90, 90, 98)
	frame.UIStroke.Thickness = isSelected and 2 or 1
end

local function publish()
	stateFolder:SetAttribute("SelectedSlot", selected)
	stateFolder:SetAttribute("SelectedItem", slotsData[selected] or "")
	for i = 1, SLOT_COUNT do
		stateFolder:SetAttribute("Slot" .. i, slotsData[i] or "")
	end
end

local function setSelected(index, fireServer)
	selected = math.clamp(index, 1, SLOT_COUNT)
	for i, slot in ipairs(slots) do
		styleSlot(slot, i == selected)
	end
	publish()
	if fireServer ~= false then
		Remotes.SelectSlot:FireServer(selected)
	end
end

-- rbICON: show a static 3D icon for the slot's item (one ViewportFrame per slot, rebuilt only when the item changes);
-- rbICON: returns true when the 3D icon is shown, so the 2D icon can be hidden. RarityBorder stroke untouched.
local rbIconOk = {} -- rbICON: [slotIndex] = itemId currently shown in 3D
local function rbIconApply(i, slot, itemId) -- rbICON
	if not RacItemIcons then -- rbICON
		return false -- rbICON
	end -- rbICON
	local vp = slot:FindFirstChild("RacIcon3D") -- rbICON
	if type(itemId) ~= "string" or itemId == "" then -- rbICON
		if vp then vp:Destroy() end -- rbICON
		rbIconOk[i] = nil -- rbICON
		return false -- rbICON
	end -- rbICON
	if vp and rbIconOk[i] == itemId then -- rbICON
		return true -- rbICON
	end -- rbICON
	if vp then vp:Destroy() end -- rbICON
	rbIconOk[i] = nil -- rbICON
	local okM, made = pcall(RacItemIcons.Make, itemId, slot, { -- rbICON
		size = UDim2.fromScale(0.84, 0.84), -- rbICON
		anchorPoint = Vector2.new(0.5, 0.5), -- rbICON
		position = UDim2.fromScale(0.5, 0.54), -- rbICON
		zIndex = 1, -- rbICON
	}) -- rbICON
	if okM and made then -- rbICON
		rbIconOk[i] = itemId -- rbICON
		return true -- rbICON
	end -- rbICON
	return false -- rbICON
end -- rbICON

local function refreshIcons()
	for i, slot in ipairs(slots) do
		local itemId = slotsData[i] or ""
		local icons = slot:FindFirstChild("ItemIcons")
		if icons then
			for _, child in ipairs(icons:GetChildren()) do
				if child:IsA("Frame") then
					child.Visible = (child.Name == itemId)
				end
			end
		end
		if rbIconApply(i, slot, itemId) and icons then -- rbICON: 3D shown, hide the 2D icon
			for _, child in ipairs(icons:GetChildren()) do -- rbICON
				if child:IsA("Frame") then -- rbICON
					child.Visible = false -- rbICON
				end -- rbICON
			end -- rbICON
		end -- rbICON
		applyRarityBorder(slot, itemId) -- RarityBorder
	end
	publish()
end

-- Permanent non-interactive offhand Candle badge (left hand, always lit)
do
	local offhand = Instance.new("Frame")
	offhand.Name = "OffhandCandle"
	offhand.LayoutOrder = 0
	offhand.Size = UDim2.fromOffset(SLOT_SIZE, SLOT_SIZE)
	offhand.BackgroundColor3 = Color3.fromRGB(36, 30, 24)
	offhand.BorderSizePixel = 0
	offhand.ClipsDescendants = true
	offhand.Parent = bar
	Instance.new("UICorner", offhand).CornerRadius = UDim.new(0, 8)
	local oStroke = Instance.new("UIStroke")
	oStroke.Name = "UIStroke"
	oStroke.Color = Color3.fromRGB(220, 165, 85)
	oStroke.Thickness = 1.5
	oStroke.Parent = offhand

	local lbl = Instance.new("TextLabel")
	lbl.BackgroundTransparency = 1
	lbl.Position = UDim2.fromOffset(4, 1)
	lbl.Size = UDim2.fromOffset(22, 12)
	lbl.Font = Enum.Font.GothamBold
	lbl.TextSize = 10
	lbl.TextXAlignment = Enum.TextXAlignment.Left
	lbl.TextColor3 = Color3.fromRGB(245, 200, 120)
	lbl.Text = "L"
	lbl.ZIndex = 2
	lbl.Parent = offhand

	local icons = buildAllIcons(offhand)
	local candleIcon = icons:FindFirstChild("Candle")
	if candleIcon then
		candleIcon.Visible = true
	end

	local spacer = Instance.new("Frame")
	spacer.Name = "OffhandSpacer"
	spacer.LayoutOrder = 1
	spacer.Size = UDim2.fromOffset(OFFHAND_GAP - SLOT_GAP, SLOT_SIZE)
	spacer.BackgroundTransparency = 1
	spacer.Parent = bar
end

for i = 1, SLOT_COUNT do
	local slot = Instance.new("Frame")
	slot.Name = "Slot" .. i
	slot.LayoutOrder = i + 1
	slot.Size = UDim2.fromOffset(SLOT_SIZE, SLOT_SIZE)
	slot.BackgroundColor3 = Color3.fromRGB(28, 28, 32)
	slot.BorderSizePixel = 0
	slot.ClipsDescendants = true
	slot.Parent = bar
	Instance.new("UICorner", slot).CornerRadius = UDim.new(0, 8)
	local stroke = Instance.new("UIStroke")
	stroke.Name = "UIStroke"
	stroke.Parent = slot

	local num = Instance.new("TextLabel")
	num.BackgroundTransparency = 1
	num.Position = UDim2.fromOffset(3, 1)
	num.Size = UDim2.fromOffset(14, 12)
	num.Font = Enum.Font.GothamBold
	num.TextSize = 11
	num.TextColor3 = Color3.fromRGB(180, 180, 190)
	num.Text = tostring(i)
	num.ZIndex = 2
	num.Parent = slot

	buildAllIcons(slot)

	local btn = Instance.new("TextButton")
	btn.BackgroundTransparency = 1
	btn.Size = UDim2.fromScale(1, 1)
	btn.Text = ""
	btn.ZIndex = 3
	btn.Parent = slot
	btn.MouseButton1Click:Connect(function()
		setSelected(i)
	end)
	slots[i] = slot
end

Remotes.InventorySync.OnClientEvent:Connect(function(slotsIn, sel)
	if typeof(slotsIn) ~= "table" then
		return
	end
	for i = 1, SLOT_COUNT do
		slotsData[i] = slotsIn[i] or ""
	end
	selected = typeof(sel) == "number" and sel or 1
	setSelected(selected, false)
	refreshIcons()
end)

local messageId = 0
local function notify(text, duration)
	messageId += 1
	local id = messageId
	status.Text = text
	task.delay(duration, function()
		if messageId == id then status.Text = "" end
	end)
end

Remotes.SamStatus.OnClientEvent:Connect(function(msg)
	local text = tostring(msg or "")
	notify(text, if #text > 50 then 7 else 3.5)
end)

Remotes.PickupNotify.OnClientEvent:Connect(function(itemId)
	local name = Items.Labels[itemId] or itemId
	notify("Picked up " .. name, 2.5)
end)

-- A quiet reminder on entry and respawn. Leave the center of the screen clear during play.
local function remind()
	local id = messageId
	task.delay(4, function()
		if id ~= messageId or workspace:GetAttribute("RacEndingActive") or player:GetAttribute("RacEliminated") then return end
		local n = workspace:GetAttribute("SamDeliveries") or 0
		if workspace:GetAttribute("SamRecovery") then notify("Visit Sam with a free slot to recover your partner's gear.", 6)
		elseif workspace:GetAttribute("RacKeyIssued") then notify("Use the keycard at the front doors.", 5)
		elseif n == #Items.SamQuest then notify("The cigar room is upstairs. Take the real cigar to Sam.", 6)
		else notify(("Find Sam's five items  ·  %d/5 returned  ·  Talk to Sam for the list"):format(n), 6) end
	end)
end
local function syncPhase()
	local ending = workspace:GetAttribute("RacEndingActive") or ReplicatedStorage:GetAttribute("RacEndingStarted")
	gui.Enabled = ReplicatedStorage:GetAttribute("RacGameStarted") == true and not ending
	if gui.Enabled then remind() end
end
workspace:GetAttributeChangedSignal("RacEndingActive"):Connect(syncPhase)
for _, attr in ipairs({"RacGameStarted", "RacEndingStarted"}) do
	ReplicatedStorage:GetAttributeChangedSignal(attr):Connect(syncPhase)
end
player.CharacterAdded:Connect(function() if gui.Enabled then remind() end end)
syncPhase()

local KEY_TO_SLOT = {
	[Enum.KeyCode.One] = 1,
	[Enum.KeyCode.Two] = 2,
	[Enum.KeyCode.KeypadOne] = 1,
	[Enum.KeyCode.KeypadTwo] = 2,
}

UserInputService.InputBegan:Connect(function(input, gp)
	if gp then
		return
	end
	local idx = KEY_TO_SLOT[input.KeyCode]
	if RacInvLogic.shouldSuppressHotbarKey(idx, workspace:GetAttribute("RacEndingActive") == true) then
		return -- RacEnding: 1-4 pick dances during the finale
	end
	setSelected(idx)
end)

setSelected(1, false)
refreshIcons()
-- rbICON: offhand candle badge gets a static 3D icon too; log coverage once after the hotbar initializes.
do -- rbICON
	local offhand = bar:FindFirstChild("OffhandCandle") -- rbICON
	if RacItemIcons and offhand then -- rbICON
		local okM, made = pcall(RacItemIcons.Make, "Candle", offhand, { -- rbICON
			size = UDim2.fromScale(0.84, 0.84), -- rbICON
			anchorPoint = Vector2.new(0.5, 0.5), -- rbICON
			position = UDim2.fromScale(0.5, 0.54), -- rbICON
			zIndex = 1, -- rbICON
		}) -- rbICON
		local icons = offhand:FindFirstChild("ItemIcons") -- rbICON
		if okM and made and icons then -- rbICON
			for _, child in ipairs(icons:GetChildren()) do -- rbICON
				if child:IsA("Frame") then -- rbICON
					child.Visible = false -- rbICON
				end -- rbICON
			end -- rbICON
		end -- rbICON
	end -- rbICON
	local built, fallback = 0, 0 -- rbICON
	for id in pairs(Items.Labels) do -- rbICON
		local has = false -- rbICON
		if RacItemIcons and type(RacItemIcons.HasModel) == "function" then -- rbICON
			local okH, h = pcall(RacItemIcons.HasModel, id) -- rbICON
			has = okH and h == true -- rbICON
		end -- rbICON
		if has then built += 1 else fallback += 1 end -- rbICON
	end -- rbICON
	print(string.format("RACICON|built=%d|fallback=%d", built, fallback)) -- rbICON
end -- rbICON

-- WOR-42 item drop: G drops the selected hotbar item; touch devices also get a small Drop button above the hotbar.
-- The server (ServerScriptService.JayServer.RacItemDrop) validates everything; this only skips the request during
-- scare cams (Scriptable camera), which the server cannot see.
local dropRemotes = ReplicatedStorage:WaitForChild("RacDropRemotes", 60)
local RequestDrop = dropRemotes and dropRemotes:WaitForChild("RequestDrop", 30)

local function clientDropBlock()
	if ReplicatedStorage:GetAttribute("RacGameStarted") ~= true then
		return "intro"
	end
	if workspace:GetAttribute("RacEndingActive") == true or ReplicatedStorage:GetAttribute("RacEndingStarted") == true then
		return "ending"
	end
	local cam = workspace.CurrentCamera
	if cam and cam.CameraType == Enum.CameraType.Scriptable then
		return "scare"
	end
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not hum or hum.Health <= 0 then
		return "dead"
	end
	if char:GetAttribute("JayCaptured") == true or char:GetAttribute("MonsterCaptured") == true
		or char:GetAttribute("DanCaptured") == true or player:GetAttribute("DanControlsLocked") == true then
		return "carried"
	end
	return nil
end

local lastDropRequest = 0
local function requestDrop(source)
	if not RequestDrop then
		return
	end
	local item = slotsData[selected] or ""
	if item == "" or RacInvLogic.isOffhandItem(item) then
		return
	end
	local why = clientDropBlock()
	if why then
		print(string.format("RACINV|DROP_SKIP|%s|%s|client=%s", player.Name, item, why))
		return
	end
	local now = os.clock()
	if now - lastDropRequest < 0.5 then
		return
	end
	lastDropRequest = now
	RequestDrop:FireServer()
	print(string.format("RACINV|DROP_REQUEST|%s|%s|slot=%d|%s", player.Name, item, selected, source))
end

UserInputService.InputBegan:Connect(function(input, gp)
	if gp then
		return
	end
	if input.KeyCode == Enum.KeyCode.G then
		requestDrop("key")
	end
end)

if UserInputService.TouchEnabled then
	local dropBtn = Instance.new("TextButton")
	dropBtn.Name = "RacDropButton"
	dropBtn.AnchorPoint = Vector2.new(0.5, 1)
	dropBtn.Position = UDim2.new(0.5, 0, 1, -18 - SLOT_SIZE - 8)
	dropBtn.Size = UDim2.fromOffset(64, 28)
	dropBtn.BackgroundColor3 = Color3.fromRGB(28, 28, 32)
	dropBtn.BackgroundTransparency = 0.2
	dropBtn.TextColor3 = Color3.fromRGB(230, 230, 235)
	dropBtn.Font = Enum.Font.GothamBold
	dropBtn.TextSize = 13
	dropBtn.Text = "Drop"
	dropBtn.AutoButtonColor = true
	dropBtn.Visible = false
	dropBtn.Parent = gui
	Instance.new("UICorner", dropBtn).CornerRadius = UDim.new(0, 6)
	local st = Instance.new("UIStroke")
	st.Color = Color3.fromRGB(90, 90, 98)
	st.Parent = dropBtn
	dropBtn.Activated:Connect(function()
		requestDrop("touch")
	end)
	local function refreshDropBtn()
		local item = slotsData[selected] or ""
		dropBtn.Visible = item ~= "" and not RacInvLogic.isOffhandItem(item)
	end
	Remotes.InventorySync.OnClientEvent:Connect(function()
		task.defer(refreshDropBtn)
	end)
	stateFolder:GetAttributeChangedSignal("SelectedItem"):Connect(refreshDropBtn)
	refreshDropBtn()
end
