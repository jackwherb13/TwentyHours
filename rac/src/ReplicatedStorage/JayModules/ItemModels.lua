-- Builds simple 3D prop models for items / pickups / held
local ItemModels = {}

local function part(name, size, color, parent, material)
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Massless = true
	p.Anchored = false
	p.Parent = parent
	return p
end

local function weld(a, b, c0)
	local w = Instance.new("Weld")
	w.Part0 = a
	w.Part1 = b
	w.C0 = c0 or CFrame.new()
	w.Parent = a
	return w
end

function ItemModels.Build(itemId)
	local model = Instance.new("Model")
	model.Name = itemId
	local handle

	if itemId == "Candle" then
		-- Handheld candle (11:13 PM, was the flashlight). Handle = the dish holder; built along local Y (up in the hand).
		local brass = Color3.fromRGB(150, 112, 52)
		local waxCol = Color3.fromRGB(236, 228, 204)
		handle = part("Handle", Vector3.new(0.08, 0.8, 0.8), brass, model, Enum.Material.Metal)
		handle.Shape = Enum.PartType.Cylinder
		handle.CFrame = CFrame.Angles(0, 0, math.rad(90)) -- cylinder axis X -> vertical
		local rim = part("Rim", Vector3.new(0.05, 0.86, 0.86), brass, model, Enum.Material.Metal)
		rim.Shape = Enum.PartType.Cylinder
		weld(handle, rim, CFrame.Angles(0, 0, math.rad(90)) * CFrame.new(-0.03, 0, 0))
		-- little ring handle on the side
		local ringR = 0.1
		for i = 1, 6 do
			local ang = (i - 1) / 6 * math.pi * 2
			local seg = part("RingSeg" .. i, Vector3.new(0.035, 0.11, 0.035), brass, model, Enum.Material.Metal)
			weld(handle, seg, CFrame.new(0.46 + math.cos(ang) * ringR, -0.01 + math.sin(ang) * ringR, 0) * CFrame.Angles(0, 0, ang))
		end
		-- off-white wax pillar ~0.35 wide x 0.8 tall, standing on the dish
		local wax = part("Wax", Vector3.new(0.8, 0.35, 0.35), waxCol, model)
		wax.Shape = Enum.PartType.Cylinder
		weld(handle, wax, CFrame.Angles(0, 0, math.rad(90)) * CFrame.new(0.44, 0, 0))
		local top = part("WaxTop", Vector3.new(0.33, 0.04, 0.33), Color3.fromRGB(228, 218, 190), model)
		weld(handle, top, CFrame.new(0, 0.85, 0))
		-- uneven drips down the sides
		local drips = { { 0, 0.3, 0.14 }, { 120, 0.42, 0.1 }, { 205, 0.22, 0.16 }, { 290, 0.5, 0.08 } }
		for i, d in ipairs(drips) do
			local a2 = math.rad(d[1])
			local drip = part("Drip" .. i, Vector3.new(0.07, d[2], 0.06), Color3.fromRGB(230, 221, 194), model)
			weld(handle, drip, CFrame.new(math.cos(a2) * 0.17, 0.84 - d[2] / 2, math.sin(a2) * 0.17))
			local bead = part("DripBead" .. i, Vector3.new(d[3] * 0.6, d[3] * 0.6, d[3] * 0.6), Color3.fromRGB(230, 221, 194), model)
			bead.Shape = Enum.PartType.Ball
			weld(handle, bead, CFrame.new(math.cos(a2) * 0.17, 0.84 - d[2], math.sin(a2) * 0.17))
		end
		-- dark wick; the flame itself is drawn by the candle light script at "FlameAnchor"
		local wick = part("Wick", Vector3.new(0.035, 0.14, 0.035), Color3.fromRGB(28, 24, 20), model)
		weld(handle, wick, CFrame.new(0, 0.93, 0))
		local anchor = Instance.new("Attachment")
		anchor.Name = "FlameAnchor"
		anchor.Position = Vector3.new(0, 0.58, 0) -- wax centre is at handle +0.44; wick tip ~ +1.0
		anchor.Parent = wax
	elseif itemId == "Bennet" then
		-- Baby lying down; face up with crown toward -Z, chin toward body (+Z)
		handle = part("Handle", Vector3.new(0.7, 0.4, 1.05), Color3.fromRGB(90, 150, 220), model)
		local fold = part("SwaddleFold", Vector3.new(0.65, 0.18, 0.45), Color3.fromRGB(70, 130, 200), model)
		weld(handle, fold, CFrame.new(0, -0.05, 0.28))
		local trim = part("SwaddleTrim", Vector3.new(0.72, 0.1, 0.35), Color3.fromRGB(200, 230, 255), model)
		weld(handle, trim, CFrame.new(0, 0.12, -0.1))
		local head = part("Head", Vector3.new(0.58, 0.5, 0.58), Color3.fromRGB(255, 214, 170), model)
		weld(handle, head, CFrame.new(0, 0.22, -0.48))
		-- Face on +Y; brow at crown (-Z), mouth toward chin / body
		local browL = part("BrowL", Vector3.new(0.14, 0.04, 0.06), Color3.fromRGB(90, 55, 40), model)
		weld(handle, browL, CFrame.new(-0.11, 0.55, -0.62))
		local browR = part("BrowR", Vector3.new(0.14, 0.04, 0.06), Color3.fromRGB(90, 55, 40), model)
		weld(handle, browR, CFrame.new(0.11, 0.55, -0.62))
		local eyeWhiteL = part("EyeWhiteL", Vector3.new(0.14, 0.06, 0.14), Color3.fromRGB(255, 255, 255), model)
		weld(handle, eyeWhiteL, CFrame.new(-0.11, 0.52, -0.52))
		local eyeWhiteR = part("EyeWhiteR", Vector3.new(0.14, 0.06, 0.14), Color3.fromRGB(255, 255, 255), model)
		weld(handle, eyeWhiteR, CFrame.new(0.11, 0.52, -0.52))
		local eyeL = part("EyeL", Vector3.new(0.08, 0.05, 0.08), Color3.fromRGB(30, 30, 40), model)
		weld(handle, eyeL, CFrame.new(-0.11, 0.56, -0.52))
		local eyeR = part("EyeR", Vector3.new(0.08, 0.05, 0.08), Color3.fromRGB(30, 30, 40), model)
		weld(handle, eyeR, CFrame.new(0.11, 0.56, -0.52))
		local nose = part("Nose", Vector3.new(0.09, 0.06, 0.09), Color3.fromRGB(255, 190, 160), model)
		weld(handle, nose, CFrame.new(0, 0.52, -0.44))
		local mouth = part("Mouth", Vector3.new(0.18, 0.05, 0.08), Color3.fromRGB(220, 90, 110), model)
		weld(handle, mouth, CFrame.new(0, 0.5, -0.36))
		local cheekL = part("CheekL", Vector3.new(0.1, 0.05, 0.1), Color3.fromRGB(255, 160, 160), model)
		weld(handle, cheekL, CFrame.new(-0.22, 0.48, -0.42))
		local cheekR = part("CheekR", Vector3.new(0.1, 0.05, 0.1), Color3.fromRGB(255, 160, 160), model)
		weld(handle, cheekR, CFrame.new(0.22, 0.48, -0.42))
elseif itemId == "JoeWirthCigar" then
		-- Classic cigar: wrapper, band, ash, ember
		handle = part("Handle", Vector3.new(0.14, 0.14, 1.05), Color3.fromRGB(110, 65, 35), model) -- body
		local wrap2 = part("Wrapper", Vector3.new(0.15, 0.15, 0.55), Color3.fromRGB(95, 55, 28), model)
		weld(handle, wrap2, CFrame.new(0, 0, 0.1))
		local band = part("Band", Vector3.new(0.17, 0.17, 0.1), Color3.fromRGB(180, 40, 40), model)
		weld(handle, band, CFrame.new(0, 0, 0.15))
		local bandGold = part("BandGold", Vector3.new(0.175, 0.175, 0.03), Color3.fromRGB(220, 180, 60), model)
		weld(handle, bandGold, CFrame.new(0, 0, 0.2))
		local ash = part("Ash", Vector3.new(0.15, 0.15, 0.12), Color3.fromRGB(190, 190, 185), model)
		weld(handle, ash, CFrame.new(0, 0, -0.52))
		local ember = part("Ember", Vector3.new(0.12, 0.12, 0.08), Color3.fromRGB(255, 90, 20), model, Enum.Material.SmoothPlastic)
		weld(handle, ember, CFrame.new(0, 0, -0.6))
		local tip = part("MouthTip", Vector3.new(0.13, 0.13, 0.1), Color3.fromRGB(70, 40, 22), model)
		weld(handle, tip, CFrame.new(0, 0, 0.52))
elseif itemId == "JaysGeekBar" then
		-- Small blue disposable vape (Geek Bar style)
		handle = part("Handle", Vector3.new(0.22, 0.85, 0.22), Color3.fromRGB(40, 90, 180), model) -- blue body
		local band = part("Band", Vector3.new(0.24, 0.08, 0.24), Color3.fromRGB(20, 50, 110), model)
		weld(handle, band, CFrame.new(0, 0.15, 0))
		local screen = part("Screen", Vector3.new(0.14, 0.2, 0.04), Color3.fromRGB(120, 220, 255), model, Enum.Material.SmoothPlastic)
		weld(handle, screen, CFrame.new(0, 0.05, -0.12))
		local tip = part("Mouthpiece", Vector3.new(0.16, 0.14, 0.16), Color3.fromRGB(25, 30, 40), model)
		weld(handle, tip, CFrame.new(0, 0.48, 0))
		local tipRing = part("TipRing", Vector3.new(0.18, 0.05, 0.18), Color3.fromRGB(180, 200, 220), model)
		weld(handle, tipRing, CFrame.new(0, 0.4, 0))
		local base = part("Base", Vector3.new(0.24, 0.08, 0.24), Color3.fromRGB(30, 60, 120), model)
		weld(handle, base, CFrame.new(0, -0.42, 0))
elseif itemId == "JaysFidgetSpinner" then
		-- All-blue 3-arm fidget spinner
		local blue = Color3.fromRGB(40, 110, 220)
		local blueMid = Color3.fromRGB(55, 130, 235)
		local blueDark = Color3.fromRGB(25, 70, 160)
		handle = part("Handle", Vector3.new(0.28, 0.16, 0.28), blueMid, model, Enum.Material.SmoothPlastic)
		local bearing = part("Bearing", Vector3.new(0.16, 0.18, 0.16), blueDark, model, Enum.Material.Metal)
		weld(handle, bearing, CFrame.new(0, 0, 0))
		local hubRing = part("HubRing", Vector3.new(0.42, 0.12, 0.42), blue, model, Enum.Material.SmoothPlastic)
		weld(handle, hubRing, CFrame.new(0, 0, 0))
		for i = 0, 2 do
			local ang = math.rad(i * 120)
			local cf = CFrame.Angles(0, ang, 0)
			local arm = part("Arm" .. i, Vector3.new(0.42, 0.1, 0.18), blueDark, model, Enum.Material.SmoothPlastic)
			weld(handle, arm, cf * CFrame.new(0.38, 0, 0))
			local weight = part("Weight" .. i, Vector3.new(0.32, 0.14, 0.32), blueMid, model, Enum.Material.SmoothPlastic)
			weld(handle, weight, cf * CFrame.new(0.72, 0, 0))
			local cap = part("Cap" .. i, Vector3.new(0.18, 0.16, 0.18), blue, model, Enum.Material.Metal)
			weld(handle, cap, cf * CFrame.new(0.72, 0, 0))
		end
elseif itemId == "HeatPack" then
		-- Hydrocollator-style moist heat pack (beige quilted)
		local beige = Color3.fromRGB(210, 195, 165)
		local beigeDark = Color3.fromRGB(185, 170, 140)
		local loopColor = Color3.fromRGB(245, 245, 240)
		handle = part("Handle", Vector3.new(1.1, 0.12, 0.9), beige, model) -- pack body
		-- Quilt channels (2 rows x 4)
		local idx = 0
		for row = 0, 1 do
			for col = 0, 3 do
				idx += 1
				local seg = part("Seg" .. idx, Vector3.new(0.24, 0.16, 0.38), (row + col) % 2 == 0 and beige or beigeDark, model)
				local x = -0.36 + col * 0.24
				local z = -0.2 + row * 0.4
				weld(handle, seg, CFrame.new(x, 0.08, z))
			end
		end
		-- Corner hanging loops
		local loop1 = part("Loop1", Vector3.new(0.08, 0.06, 0.14), loopColor, model)
		weld(handle, loop1, CFrame.new(-0.52, 0.02, -0.4))
		local loop2 = part("Loop2", Vector3.new(0.08, 0.06, 0.14), loopColor, model)
		weld(handle, loop2, CFrame.new(0.52, 0.02, -0.4))
		local loop3 = part("Loop3", Vector3.new(0.08, 0.06, 0.14), loopColor, model)
		weld(handle, loop3, CFrame.new(-0.52, 0.02, 0.4))
		local loop4 = part("Loop4", Vector3.new(0.08, 0.06, 0.14), loopColor, model)
		weld(handle, loop4, CFrame.new(0.52, 0.02, 0.4))
elseif itemId == "GolfClubs" then
		-- Small golf bag with clubs sticking out
		local bag = Color3.fromRGB(35, 90, 55)
		local bagDark = Color3.fromRGB(25, 65, 40)
		local shaft = Color3.fromRGB(190, 195, 205)
		local grip = Color3.fromRGB(40, 40, 45)
		local headIron = Color3.fromRGB(160, 165, 175)
		handle = part("Handle", Vector3.new(0.45, 0.85, 0.45), bag, model) -- bag body
		local base = part("BagBase", Vector3.new(0.5, 0.12, 0.5), bagDark, model)
		weld(handle, base, CFrame.new(0, -0.42, 0))
		local strap = part("Strap", Vector3.new(0.08, 0.55, 0.12), Color3.fromRGB(50, 50, 55), model)
		weld(handle, strap, CFrame.new(-0.28, 0.05, 0))
		-- Club 1 (driver-ish)
		local shaft1 = part("Shaft1", Vector3.new(0.06, 1.05, 0.06), shaft, model, Enum.Material.Metal)
		weld(handle, shaft1, CFrame.new(-0.08, 0.7, 0.05) * CFrame.Angles(0, 0, math.rad(8)))
		local grip1 = part("Grip1", Vector3.new(0.08, 0.22, 0.08), grip, model)
		weld(handle, grip1, CFrame.new(-0.02, 1.22, 0.05) * CFrame.Angles(0, 0, math.rad(8)))
		local head1 = part("Head1", Vector3.new(0.22, 0.1, 0.28), Color3.fromRGB(220, 220, 230), model, Enum.Material.Metal)
		weld(handle, head1, CFrame.new(-0.14, 0.18, 0.05) * CFrame.Angles(0, 0, math.rad(8)))
		-- Club 2 (iron)
		local shaft2 = part("Shaft2", Vector3.new(0.05, 0.95, 0.05), shaft, model, Enum.Material.Metal)
		weld(handle, shaft2, CFrame.new(0.1, 0.65, -0.05) * CFrame.Angles(0, 0, math.rad(-10)))
		local grip2 = part("Grip2", Vector3.new(0.07, 0.2, 0.07), grip, model)
		weld(handle, grip2, CFrame.new(0.18, 1.12, -0.05) * CFrame.Angles(0, 0, math.rad(-10)))
		local head2 = part("Head2", Vector3.new(0.08, 0.18, 0.2), headIron, model, Enum.Material.Metal)
		weld(handle, head2, CFrame.new(0.02, 0.2, -0.05) * CFrame.Angles(0, 0, math.rad(-10)))
		-- Club 3 (putter peek)
		local shaft3 = part("Shaft3", Vector3.new(0.05, 0.75, 0.05), shaft, model, Enum.Material.Metal)
		weld(handle, shaft3, CFrame.new(0.02, 0.55, 0.12) * CFrame.Angles(math.rad(6), 0, math.rad(2)))
elseif itemId == "RACKeycard" then
		handle = part("Handle", Vector3.new(0.08, 0.55, 0.85), Color3.fromRGB(30, 90, 160), model)
		local stripe = part("Mag", Vector3.new(0.02, 0.45, 0.12), Color3.fromRGB(20, 20, 20), model)
		weld(handle, stripe, CFrame.new(-0.05, 0, 0.25))
		local chip = part("Chip", Vector3.new(0.03, 0.16, 0.2), Color3.fromRGB(220, 190, 80), model, Enum.Material.Metal)
		weld(handle, chip, CFrame.new(-0.05, 0.1, -0.2))
	elseif itemId == "UpstairsKey" then
		-- Old brass key (RAC builder key1, RacKeyRoom): shaft along local Y, flat in the local XY plane, bow on top, bit below
		local brass = Color3.fromRGB(150, 116, 52)
		local brassDark = Color3.fromRGB(104, 78, 34)
		handle = part("Handle", Vector3.new(0.07, 0.62, 0.07), brass, model, Enum.Material.Metal)
		local bow = part("Bow", Vector3.new(0.05, 0.34, 0.34), brass, model, Enum.Material.Metal)
		bow.Shape = Enum.PartType.Cylinder
		weld(handle, bow, CFrame.new(0, 0.44, 0) * CFrame.Angles(0, math.rad(90), 0))
		local hole = part("BowHole", Vector3.new(0.06, 0.15, 0.15), Color3.fromRGB(24, 20, 16), model)
		hole.Shape = Enum.PartType.Cylinder
		weld(handle, hole, CFrame.new(0, 0.46, 0) * CFrame.Angles(0, math.rad(90), 0))
		local collar = part("Collar", Vector3.new(0.05, 0.11, 0.11), brassDark, model, Enum.Material.Metal)
		collar.Shape = Enum.PartType.Cylinder
		weld(handle, collar, CFrame.new(0, 0.24, 0) * CFrame.Angles(0, 0, math.rad(90)))
		local bit1 = part("Bit1", Vector3.new(0.17, 0.1, 0.045), brass, model, Enum.Material.Metal)
		weld(handle, bit1, CFrame.new(0.1, -0.24, 0))
		local bit2 = part("Bit2", Vector3.new(0.11, 0.06, 0.045), brassDark, model, Enum.Material.Metal)
		weld(handle, bit2, CFrame.new(0.07, -0.13, 0))
		local tip = part("Tip", Vector3.new(0.08, 0.05, 0.08), brassDark, model, Enum.Material.Metal)
		weld(handle, tip, CFrame.new(0, -0.31, 0))
	elseif itemId == "CigarRoomKey" then
		-- Joe Wirth's Brass Key (rev 4, given by Sam after the first 5 items): ornate bow with a cigar-band red gem
		local brass = Color3.fromRGB(176, 136, 58)
		local brassDark = Color3.fromRGB(112, 82, 34)
		handle = part("Handle", Vector3.new(0.07, 0.66, 0.07), brass, model, Enum.Material.Metal)
		local bow = part("Bow", Vector3.new(0.05, 0.36, 0.36), brass, model, Enum.Material.Metal)
		bow.Shape = Enum.PartType.Cylinder
		weld(handle, bow, CFrame.new(0, 0.47, 0) * CFrame.Angles(0, math.rad(90), 0))
		local gem = part("BowGem", Vector3.new(0.07, 0.16, 0.16), Color3.fromRGB(120, 18, 28), model, Enum.Material.Glass)
		gem.Shape = Enum.PartType.Cylinder
		weld(handle, gem, CFrame.new(0, 0.47, 0) * CFrame.Angles(0, math.rad(90), 0))
		local collar = part("Collar", Vector3.new(0.06, 0.13, 0.13), brassDark, model, Enum.Material.Metal)
		collar.Shape = Enum.PartType.Cylinder
		weld(handle, collar, CFrame.new(0, 0.26, 0) * CFrame.Angles(0, 0, math.rad(90)))
		local bit1 = part("Bit1", Vector3.new(0.18, 0.09, 0.045), brass, model, Enum.Material.Metal)
		weld(handle, bit1, CFrame.new(0.11, -0.26, 0))
		local bit2 = part("Bit2", Vector3.new(0.12, 0.07, 0.045), brassDark, model, Enum.Material.Metal)
		weld(handle, bit2, CFrame.new(0.08, -0.14, 0))
		local bit3 = part("Bit3", Vector3.new(0.08, 0.06, 0.045), brass, model, Enum.Material.Metal)
		weld(handle, bit3, CFrame.new(0.06, -0.31, 0))
	elseif itemId == "AlexLillySmellingSalts" then
		-- Small amber-brown smelling salts bottle with dark cap and white label (no Neon, no Light)
		local amber = Color3.fromRGB(108, 62, 28)
		local capCol = Color3.fromRGB(32, 32, 36)
		local labelCol = Color3.fromRGB(238, 236, 228)
		handle = part("Handle", Vector3.new(0.55, 0.34, 0.34), amber, model, Enum.Material.SmoothPlastic)
		handle.Shape = Enum.PartType.Cylinder
		handle.CFrame = CFrame.Angles(0, 0, math.rad(90))
		local neck = part("Neck", Vector3.new(0.14, 0.22, 0.22), amber, model, Enum.Material.SmoothPlastic)
		neck.Shape = Enum.PartType.Cylinder
		weld(handle, neck, CFrame.new(0.32, 0, 0))
		local cap = part("Cap", Vector3.new(0.14, 0.25, 0.25), capCol, model, Enum.Material.SmoothPlastic)
		cap.Shape = Enum.PartType.Cylinder
		weld(handle, cap, CFrame.new(0.42, 0, 0))
		local label = part("LabelBand", Vector3.new(0.32, 0.355, 0.355), labelCol, model, Enum.Material.SmoothPlastic)
		label.Shape = Enum.PartType.Cylinder
		weld(handle, label, CFrame.new(-0.02, 0, 0))
		local tagPlate = part("LabelPlate", Vector3.new(0.28, 0.22, 0.02), labelCol, model, Enum.Material.SmoothPlastic)
		weld(handle, tagPlate, CFrame.new(-0.02, 0, -0.18) * CFrame.Angles(0, 0, math.rad(-90)))
		local gui = Instance.new("SurfaceGui")
		gui.Name = "SaltsLabel"
		gui.Face = Enum.NormalId.Front
		gui.LightInfluence = 1
		gui.AlwaysOnTop = false
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = 200
		gui.Parent = tagPlate
		local txt = Instance.new("TextLabel")
		txt.Size = UDim2.fromScale(1, 1)
		txt.BackgroundTransparency = 1
		txt.Font = Enum.Font.GothamBold
		txt.TextScaled = true
		txt.TextColor3 = Color3.fromRGB(35, 28, 24)
		txt.Text = "LILLIE\nSALTS"
		txt.Parent = gui
	elseif itemId == "BradyRuthEnergy" then
		-- White energy drink can with invented BRADY RUTH brand (no real brand/logo, no Neon, no Light)
		local white = Color3.fromRGB(238, 240, 242)
		local silver = Color3.fromRGB(178, 184, 190)
		local accent = Color3.fromRGB(38, 78, 92)
		handle = part("Handle", Vector3.new(0.88, 0.38, 0.38), white, model, Enum.Material.Metal)
		handle.Shape = Enum.PartType.Cylinder
		handle.CFrame = CFrame.Angles(0, 0, math.rad(90))
		local topRim = part("TopRim", Vector3.new(0.06, 0.35, 0.35), silver, model, Enum.Material.Metal)
		topRim.Shape = Enum.PartType.Cylinder
		weld(handle, topRim, CFrame.new(0.45, 0, 0))
		local tab = part("PullTab", Vector3.new(0.02, 0.08, 0.12), Color3.fromRGB(135, 140, 146), model, Enum.Material.Metal)
		weld(handle, tab, CFrame.new(0.49, 0, 0.04))
		local botRim = part("BottomRim", Vector3.new(0.05, 0.35, 0.35), silver, model, Enum.Material.Metal)
		botRim.Shape = Enum.PartType.Cylinder
		weld(handle, botRim, CFrame.new(-0.45, 0, 0))
		local stripe = part("BrandStripe", Vector3.new(0.14, 0.39, 0.39), accent, model, Enum.Material.SmoothPlastic)
		stripe.Shape = Enum.PartType.Cylinder
		weld(handle, stripe, CFrame.new(0.18, 0, 0))
		local brandPlate = part("BrandPlate", Vector3.new(0.56, 0.24, 0.02), white, model, Enum.Material.SmoothPlastic)
		weld(handle, brandPlate, CFrame.new(-0.04, 0, -0.195) * CFrame.Angles(0, 0, math.rad(-90)))
		local gui = Instance.new("SurfaceGui")
		gui.Name = "BradyRuthLabel"
		gui.Face = Enum.NormalId.Front
		gui.LightInfluence = 1
		gui.AlwaysOnTop = false
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = 200
		gui.Parent = brandPlate
		local txt = Instance.new("TextLabel")
		txt.Size = UDim2.fromScale(1, 1)
		txt.BackgroundTransparency = 1
		txt.Font = Enum.Font.GothamBlack
		txt.TextScaled = true
		txt.TextColor3 = accent
		txt.Text = "BRADY\nJUICE"
		txt.Parent = gui
	elseif itemId == "CrumbleCookie" then -- CrumbleCookie
		-- Big round tan cookie with pink frosting, sitting on an open pink box base (no logo/text, no Neon, no Light)
		local pink = Color3.fromRGB(244, 160, 196)
		local pinkDark = Color3.fromRGB(224, 128, 172)
		local tan = Color3.fromRGB(206, 150, 88)
		local chip = Color3.fromRGB(78, 46, 28)
		local frosting = Color3.fromRGB(250, 140, 186)
		handle = part("Handle", Vector3.new(1.25, 0.08, 1.25), pink, model, Enum.Material.SmoothPlastic)
		local rimSpecs = {
			{ "BoxRimFront", Vector3.new(1.25, 0.22, 0.06), CFrame.new(0, 0.15, -0.595) },
			{ "BoxRimBack", Vector3.new(1.25, 0.22, 0.06), CFrame.new(0, 0.15, 0.595) },
			{ "BoxRimLeft", Vector3.new(0.06, 0.22, 1.13), CFrame.new(-0.595, 0.15, 0) },
			{ "BoxRimRight", Vector3.new(0.06, 0.22, 1.13), CFrame.new(0.595, 0.15, 0) },
		}
		for _, rs in ipairs(rimSpecs) do
			local rim = part(rs[1], rs[2], pinkDark, model, Enum.Material.SmoothPlastic)
			weld(handle, rim, rs[3])
		end
		local cookie = part("Cookie", Vector3.new(0.22, 1.0, 1.0), tan, model, Enum.Material.SmoothPlastic)
		cookie.Shape = Enum.PartType.Cylinder
		weld(handle, cookie, CFrame.new(0, 0.19, 0) * CFrame.Angles(0, 0, math.rad(90)))
		local frost = part("Frosting", Vector3.new(0.07, 0.82, 0.82), frosting, model, Enum.Material.SmoothPlastic)
		frost.Shape = Enum.PartType.Cylinder
		weld(handle, frost, CFrame.new(0, 0.335, 0) * CFrame.Angles(0, 0, math.rad(90)))
		local chips = { { 0.40, 0.18 }, { -0.36, 0.26 }, { 0.12, -0.42 }, { -0.2, -0.18 }, { 0.26, -0.1 } }
		for i, c in ipairs(chips) do
			local ch = part("Chip" .. i, Vector3.new(0.11, 0.05, 0.1), chip, model, Enum.Material.SmoothPlastic)
			weld(handle, ch, CFrame.new(c[1], 0.385, c[2]) * CFrame.Angles(0, i * 0.9, 0))
		end
	elseif itemId == "ChestGeekBar" then
		-- Blue-raspberry teal/purple disposable vape from Supply Chests (separate from JaysGeekBar; zero Neon, zero Light)
		local teal = Color3.fromRGB(42, 148, 168)
		local purple = Color3.fromRGB(98, 48, 148)
		local darkTrim = Color3.fromRGB(28, 24, 38)
		handle = part("Handle", Vector3.new(0.22, 0.85, 0.22), teal, model, Enum.Material.SmoothPlastic)
		local lowerBody = part("LowerBody", Vector3.new(0.23, 0.40, 0.23), purple, model, Enum.Material.SmoothPlastic)
		weld(handle, lowerBody, CFrame.new(0, -0.22, 0))
		local band = part("Band", Vector3.new(0.24, 0.08, 0.24), darkTrim, model, Enum.Material.SmoothPlastic)
		weld(handle, band, CFrame.new(0, 0.04, 0))
		local screen = part("Screen", Vector3.new(0.14, 0.20, 0.04), Color3.fromRGB(122, 212, 224), model, Enum.Material.SmoothPlastic)
		weld(handle, screen, CFrame.new(0, 0.16, -0.12))
		local tip = part("Mouthpiece", Vector3.new(0.16, 0.14, 0.16), darkTrim, model, Enum.Material.SmoothPlastic)
		weld(handle, tip, CFrame.new(0, 0.48, 0))
		local tipRing = part("TipRing", Vector3.new(0.18, 0.05, 0.18), Color3.fromRGB(178, 198, 216), model, Enum.Material.Metal)
		weld(handle, tipRing, CFrame.new(0, 0.40, 0))
	elseif itemId == "Frisbee" then -- rb68 Frisbee
		-- Bright solid orange flat disc with raised rim lip (no logos, no Neon, no Light)
		local orange = Color3.fromRGB(255, 118, 24)
		local rimOrange = Color3.fromRGB(238, 102, 16)
		handle = part("Handle", Vector3.new(0.25, 0.10, 0.25), orange, model, Enum.Material.SmoothPlastic)
		handle.Transparency = 1
		local plate = part("FlightPlate", Vector3.new(0.055, 1.14, 1.14), orange, model, Enum.Material.SmoothPlastic)
		plate.Shape = Enum.PartType.Cylinder
		weld(handle, plate, CFrame.new(0, 0.015, 0) * CFrame.Angles(0, 0, math.rad(90)))
		local rimCount = 8
		local rimRadius = 0.555
		for i = 1, rimCount do
			local angle = (i - 1) * (math.pi * 2 / rimCount)
			local seg = part("RimLip_" .. i, Vector3.new(0.46, 0.115, 0.09), rimOrange, model, Enum.Material.SmoothPlastic)
			local cf = CFrame.Angles(0, angle, 0) * CFrame.new(0, 0.005, -rimRadius)
			weld(handle, seg, cf)
		end
	elseif itemId == "IndianaShorts" then
		-- rb67 IndianaShorts: red mesh basketball shorts, white waistband, white side stripes and white double hem
		-- stripes. No real logos. Fabric / SmoothPlastic only, no Neon, no Light. 10 parts.
		local red = Color3.fromRGB(168, 26, 34)
		local redDark = Color3.fromRGB(140, 20, 28)
		local white = Color3.fromRGB(238, 238, 234)
		local fabric = Enum.Material.Fabric
		handle = part("Handle", Vector3.new(1.2, 0.5, 0.62), red, model, fabric) -- seat / upper body
		local waist = part("Waistband", Vector3.new(1.26, 0.16, 0.68), white, model, fabric)
		weld(handle, waist, CFrame.new(0, 0.3, 0))
		for _, sx in ipairs({ -1, 1 }) do
			local side = if sx < 0 then "L" else "R"
			local leg = part("Leg" .. side, Vector3.new(0.56, 0.62, 0.58), redDark, model, fabric)
			weld(handle, leg, CFrame.new(sx * 0.31, -0.54, 0))
			local stripe = part("SideStripe" .. side, Vector3.new(0.03, 0.62, 0.12), white, model, Enum.Material.SmoothPlastic)
			weld(handle, stripe, CFrame.new(sx * 0.6, -0.54, 0))
			local hem1 = part("HemStripe" .. side .. "1", Vector3.new(0.58, 0.05, 0.6), white, model, Enum.Material.SmoothPlastic)
			weld(handle, hem1, CFrame.new(sx * 0.31, -0.72, 0))
			local hem2 = part("HemStripe" .. side .. "2", Vector3.new(0.58, 0.05, 0.6), white, model, Enum.Material.SmoothPlastic)
			weld(handle, hem2, CFrame.new(sx * 0.31, -0.81, 0))
		end
	elseif itemId == "PaulsHelmet" then -- helmet PaulsHelmet
		-- Paul's Helmet: glossy royal-blue soft-shell protective helmet with dark round vents,
		-- padded ear flaps and a black chin strap with a buckle. No lights, no logos.
		local BLUE = Color3.fromRGB(24, 58, 190)
		local BLUE_DARK = Color3.fromRGB(18, 44, 150)
		local VENT = Color3.fromRGB(8, 10, 22)
		local STRAP = Color3.fromRGB(18, 18, 20)
		local BUCKLE = Color3.fromRGB(40, 40, 44)
		local function shiny(p, refl)
			p.Material = Enum.Material.SmoothPlastic
			p.Reflectance = refl or 0.12
			return p
		end
		handle = part("Handle", Vector3.new(0.3, 0.3, 0.3), BLUE, model)
		handle.Transparency = 1
		-- padded shell: slightly flattened dome
		local shell = shiny(part("Shell", Vector3.new(2.1, 1.85, 2.2), BLUE, model), 0.14)
		shell.Shape = Enum.PartType.Ball
		weld(handle, shell, CFrame.new(0, 0.12, 0.02))
		-- lower padded rim band
		local rim = shiny(part("Rim", Vector3.new(2.12, 0.26, 2.22), BLUE_DARK, model), 0.1)
		rim.Shape = Enum.PartType.Cylinder
		weld(handle, rim, CFrame.new(0, -0.36, 0.02) * CFrame.Angles(0, 0, math.rad(90)))
		-- ear flaps: padded discs over each ear, reaching down toward the jaw
		for _, sx in ipairs({ -1, 1 }) do
			local flap = shiny(part(sx < 0 and "EarFlapLeft" or "EarFlapRight", Vector3.new(0.22, 1.05, 1.0), BLUE, model), 0.12)
			flap.Shape = Enum.PartType.Cylinder
			weld(handle, flap, CFrame.new(sx * 1.0, -0.42, 0.05) * CFrame.Angles(0, math.rad(90), 0))
			local pad = shiny(part(sx < 0 and "EarPadLeft" or "EarPadRight", Vector3.new(0.16, 0.62, 0.58), BLUE_DARK, model), 0.06)
			pad.Shape = Enum.PartType.Cylinder
			weld(handle, pad, CFrame.new(sx * 1.1, -0.42, 0.05) * CFrame.Angles(0, math.rad(90), 0))
		end
		-- round vents: dark discs set into the shell (top row + side rows)
		local vents = {
			Vector3.new(0, 0.98, -0.25), Vector3.new(0, 0.95, 0.25), Vector3.new(0, 0.8, -0.72), Vector3.new(0, 0.8, 0.75),
			Vector3.new(-0.55, 0.86, -0.3), Vector3.new(0.55, 0.86, -0.3), Vector3.new(-0.55, 0.84, 0.32), Vector3.new(0.55, 0.84, 0.32),
			Vector3.new(-0.98, 0.42, -0.35), Vector3.new(0.98, 0.42, -0.35), Vector3.new(-1.0, 0.4, 0.3), Vector3.new(1.0, 0.4, 0.3),
			Vector3.new(-0.92, 0.5, -0.02), Vector3.new(0.92, 0.5, -0.02),
		}
		for i, v in ipairs(vents) do
			local dir = Vector3.new(v.X / 1.05, (v.Y - 0.12) / 0.925, (v.Z - 0.02) / 1.1)
			if dir.Magnitude < 1e-3 then dir = Vector3.new(0, 1, 0) end
			dir = dir.Unit
			local surf = Vector3.new(dir.X * 1.05, 0.12 + dir.Y * 0.925, 0.02 + dir.Z * 1.1)
			local vp = part("Vent" .. i, Vector3.new(0.06, 0.26, 0.26), VENT, model)
			vp.Shape = Enum.PartType.Cylinder
			vp.Material = Enum.Material.SmoothPlastic
			vp.Reflectance = 0
			local pos = surf - dir * 0.005
			weld(handle, vp, CFrame.lookAt(pos, pos + dir) * CFrame.Angles(0, math.rad(90), 0))
		end
		-- black chin strap: two side straps down from the ear flaps meeting under the chin, plus a buckle
		for _, sx in ipairs({ -1, 1 }) do
			local s = part(sx < 0 and "ChinStrapLeft" or "ChinStrapRight", Vector3.new(0.08, 0.95, 0.2), STRAP, model, Enum.Material.Fabric)
			weld(handle, s, CFrame.new(sx * 0.78, -0.95, -0.12) * CFrame.Angles(0, 0, sx * math.rad(38)))
		end
		local under = part("ChinStrapUnder", Vector3.new(0.7, 0.07, 0.22), STRAP, model, Enum.Material.Fabric)
		weld(handle, under, CFrame.new(0, -1.36, -0.12))
		local buckle = part("ChinBuckle", Vector3.new(0.26, 0.2, 0.08), BUCKLE, model, Enum.Material.SmoothPlastic)
		weld(handle, buckle, CFrame.new(0.2, -1.12, -0.3))
		local buckleHole = part("ChinBuckleSlot", Vector3.new(0.14, 0.08, 0.09), STRAP, model, Enum.Material.SmoothPlastic)
		weld(handle, buckleHole, CFrame.new(0.2, -1.12, -0.3))
	elseif itemId == "JacksonDartJersey" then -- jersey JacksonDartJersey
		-- Jackson Dart Jersey: LEGENDARY collectible. Folded navy football jersey with red trim, back facing up,
		-- "DART" and number 2 on the back (SurfaceGui, LightInfluence 1). No team/school/NFL logos, no Neon, no Light.
		local navy = Color3.fromRGB(24, 34, 74)
		local navyDark = Color3.fromRGB(18, 26, 58)
		local red = Color3.fromRGB(176, 28, 38)
		local white = Color3.fromRGB(236, 236, 232)
		local fabric = Enum.Material.Fabric
		handle = part("Handle", Vector3.new(1.1, 0.1, 1.35), navy, model, fabric) -- folded body, lying flat
		for _, sx in ipairs({ -1, 1 }) do
			local side = if sx < 0 then "L" else "R"
			local sleeve = part("Sleeve" .. side, Vector3.new(0.42, 0.09, 0.5), navyDark, model, fabric)
			weld(handle, sleeve, CFrame.new(sx * 0.74, 0.005, -0.36))
			local cuff = part("CuffTrim" .. side, Vector3.new(0.08, 0.1, 0.52), red, model, fabric)
			weld(handle, cuff, CFrame.new(sx * 0.92, 0.005, -0.36))
			local stripe = part("ShoulderStripe" .. side, Vector3.new(0.07, 0.02, 0.5), red, model, fabric)
			weld(handle, stripe, CFrame.new(sx * 0.36, 0.055, -0.36))
			local sideTrim = part("SideTrim" .. side, Vector3.new(0.04, 0.105, 1.35), red, model, fabric)
			weld(handle, sideTrim, CFrame.new(sx * 0.53, 0, 0))
		end
		local hem = part("HemTrim", Vector3.new(1.1, 0.105, 0.07), red, model, fabric)
		weld(handle, hem, CFrame.new(0, 0, 0.64))
		local collar = part("CollarTrim", Vector3.new(0.46, 0.03, 0.1), red, model, fabric)
		weld(handle, collar, CFrame.new(0, 0.06, -0.6))
		local neck = part("NeckOpening", Vector3.new(0.32, 0.03, 0.16), navyDark, model, fabric)
		weld(handle, neck, CFrame.new(0, 0.06, -0.66))
		local gui = Instance.new("SurfaceGui")
		gui.Name = "JerseyBackText"
		gui.Face = Enum.NormalId.Top
		gui.LightInfluence = 1
		gui.AlwaysOnTop = false
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = 200
		gui.Parent = handle
		local name = Instance.new("TextLabel")
		name.Name = "BackName"
		name.BackgroundTransparency = 1
		name.Position = UDim2.fromScale(0.1, 0.1)
		name.Size = UDim2.fromScale(0.8, 0.2)
		name.Font = Enum.Font.GothamBlack
		name.TextScaled = true
		name.TextColor3 = white
		name.TextStrokeColor3 = red
		name.TextStrokeTransparency = 0.2
		name.Text = "DART"
		name.Parent = gui
		local num = Instance.new("TextLabel")
		num.Name = "BackNumber"
		num.BackgroundTransparency = 1
		num.Position = UDim2.fromScale(0.25, 0.32)
		num.Size = UDim2.fromScale(0.5, 0.58)
		num.Font = Enum.Font.GothamBlack
		num.TextScaled = true
		num.TextColor3 = white
		num.TextStrokeColor3 = red
		num.TextStrokeTransparency = 0.2
		num.Text = "2"
		num.Parent = gui
	elseif itemId == "GrabberHook" then
		-- Legendary Grabber Hook: black pistol grip + blue trigger, grey/silver telescoping aluminum pole, blue claw jaws
		-- Zero Neon, zero Light, zero logos, zero "door" in names.
		local gripCol = Color3.fromRGB(28, 30, 34)
		local blueCol = Color3.fromRGB(36, 118, 212)
		local silverOuter = Color3.fromRGB(168, 174, 182)
		local silverInner = Color3.fromRGB(132, 138, 146)
		local rubberCol = Color3.fromRGB(22, 24, 28)
		handle = part("Handle", Vector3.new(0.16, 0.48, 0.24), gripCol, model, Enum.Material.SmoothPlastic)
		local trigger = part("BlueTrigger", Vector3.new(0.08, 0.20, 0.14), blueCol, model, Enum.Material.SmoothPlastic)
		weld(handle, trigger, CFrame.new(0, 0.04, -0.16) * CFrame.Angles(math.rad(18), 0, 0))
		local housing = part("GripHousing", Vector3.new(0.18, 0.20, 0.36), gripCol, model, Enum.Material.SmoothPlastic)
		weld(handle, housing, CFrame.new(0, 0.26, -0.08))
		local collar = part("BlueCollar", Vector3.new(0.20, 0.20, 0.10), blueCol, model, Enum.Material.SmoothPlastic)
		weld(handle, collar, CFrame.new(0, 0.26, -0.30))
		local poleOuter = part("PoleOuter", Vector3.new(1.10, 0.11, 0.11), silverOuter, model, Enum.Material.Metal)
		poleOuter.Shape = Enum.PartType.Cylinder
		weld(handle, poleOuter, CFrame.new(0, 0.26, -0.88) * CFrame.Angles(0, math.rad(90), 0))
		local poleInner = part("PoleInner", Vector3.new(0.95, 0.085, 0.085), silverInner, model, Enum.Material.Metal)
		poleInner.Shape = Enum.PartType.Cylinder
		weld(handle, poleInner, CFrame.new(0, 0.26, -1.86) * CFrame.Angles(0, math.rad(90), 0))
		local headBase = part("ClawBase", Vector3.new(0.18, 0.18, 0.22), blueCol, model, Enum.Material.SmoothPlastic)
		weld(handle, headBase, CFrame.new(0, 0.26, -2.38))
		for _, sx in ipairs({ -1, 1 }) do
			local side = if sx < 0 then "L" else "R"
			local jaw = part("ClawJaw" .. side, Vector3.new(0.08, 0.11, 0.42), blueCol, model, Enum.Material.SmoothPlastic)
			weld(handle, jaw, CFrame.new(sx * 0.13, 0.26, -2.64) * CFrame.Angles(0, sx * math.rad(-18), 0))
			local pad = part("ClawPad" .. side, Vector3.new(0.06, 0.12, 0.16), rubberCol, model, Enum.Material.SmoothPlastic)
			weld(handle, pad, CFrame.new(sx * 0.16, 0.26, -2.84) * CFrame.Angles(0, sx * math.rad(14), 0))
		end
	elseif itemId == "Volleyball" then -- RacVolleyball
		model:Destroy()
		return require(script.Parent:WaitForChild("RacVolleyball"):WaitForChild("VolleyballModel")).Build()
	else
		handle = part("Handle", Vector3.new(0.4, 0.4, 0.4), Color3.fromRGB(180, 180, 180), model)
	end

	model.PrimaryPart = handle
	return model
end

return ItemModels
