--[[
	Script: Appearance
	Place in: ServerScriptService.20HoursDan.Appearance

	Runs early: styles Workspace.Dan and ensures ReplicatedStorage.InternTemplate
	exists with skinny blonde/blue-eyed intern look.

	Face:
	  - ALWAYS builds a procedural Parts/Decals overlay (skin, eyes, smile/teeth, hair)
	  - If Config.DanFaceDecalId / InternFaceDecalId > 0, also applies that Decal
	  - assets/dan-face.png is for Gabe to upload later (cannot upload from here)

	Clothing without uploaded shirts: Part-based shirt/pants welded to torso/legs
	(Anchored=false, Massless=true). Dan gets navy ST·J / HIGH PERFORMANCE SurfaceGui.

	Sets attribute AppearanceReady = true on styled models.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("20HoursDan")
local Config = require(Shared:WaitForChild("Config"))

local ATTR = "AppearanceReady"

local function resolveDecalId(v: any): number
	if typeof(v) == "number" then
		return if v > 0 then v else 0
	end
	if typeof(v) == "string" and v ~= "" then
		local n = tonumber(v)
		if n and n > 0 then
			return n
		end
	end
	return 0
end

local FACE_FOLDER = "ProceduralFace"
local OUTFIT_FOLDER = "ProceduralOutfit"

local function weldTo(part0: BasePart, part1: BasePart)
	local w = Instance.new("WeldConstraint")
	w.Part0 = part0
	w.Part1 = part1
	w.Parent = part1
	return w
end

local function makePart(props: { [string]: any }): Part
	local p = Instance.new("Part")
	p.Anchored = false
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Massless = true
	p.CastShadow = false
	p.Material = Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	for k, v in props do
		(p :: any)[k] = v
	end
	return p
end

local function clearFolder(parent: Instance, name: string)
	local old = parent:FindFirstChild(name)
	if old then
		old:Destroy()
	end
end

local function getHead(model: Model): BasePart?
	local h = model:FindFirstChild("Head")
	if h and h:IsA("BasePart") then
		return h
	end
	return nil
end

local function getTorso(model: Model): (BasePart?, BasePart?)
	local upper = model:FindFirstChild("UpperTorso")
	local lower = model:FindFirstChild("LowerTorso")
	if upper and upper:IsA("BasePart") and lower and lower:IsA("BasePart") then
		return upper, lower
	end
	local torso = model:FindFirstChild("Torso")
	if torso and torso:IsA("BasePart") then
		return torso, torso
	end
	return nil, nil
end

--[[
	Apply HumanoidDescription scales + body colors. Hair color is set via
	description when possible; procedural hair Parts always provide the visible cut.
]]
local function applyDescription(model: Model, look: any, hairAssetId: number?)
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		return
	end

	local desc = humanoid:GetAppliedDescription()
	desc.HeightScale = look.HeightScale
	desc.WidthScale = look.WidthScale
	desc.DepthScale = look.DepthScale
	desc.HeadScale = look.HeadScale
	desc.BodyTypeScale = look.BodyTypeScale
	desc.ProportionScale = look.ProportionScale

	local function paint(which: string, c: Color3)
		(desc :: any)[which] = c
	end
	paint("HeadColor", look.Skin)
	paint("TorsoColor", look.Skin)
	paint("LeftArmColor", look.Skin)
	paint("RightArmColor", look.Skin)
	paint("LeftLegColor", look.Skin)
	paint("RightLegColor", look.Skin)

	-- Clear classic clothing so Part outfits show cleanly
	desc.Shirt = 0
	desc.Pants = 0
	desc.GraphicTShirt = 0
	desc.Face = 0

	if hairAssetId and hairAssetId > 0 then
		desc.HairAccessory = tostring(hairAssetId)
	end

	pcall(function()
		humanoid:ApplyDescription(desc)
	end)

	-- BodyColors fallback if description didn't paint MeshParts
	for _, name in { "Head", "UpperTorso", "LowerTorso", "LeftUpperArm", "RightUpperArm", "LeftLowerArm", "RightLowerArm", "LeftHand", "RightHand", "LeftUpperLeg", "RightUpperLeg", "LeftLowerLeg", "RightLowerLeg", "LeftFoot", "RightFoot", "Torso", "Left Arm", "Right Arm", "Left Leg", "Right Leg" } do
		local part = model:FindFirstChild(name)
		if part and part:IsA("BasePart") then
			if string.find(name, "Torso") or name == "Torso" then
				-- torso will be covered by shirt; still paint skin at neckline
				part.Color = look.Skin
			elseif string.find(name, "Leg") or string.find(name, "Foot") then
				part.Color = look.Skin
			else
				part.Color = look.Skin
			end
		end
	end
end

local function buildProceduralFace(model: Model, look: any, faceDecalId: number?)
	local head = getHead(model)
	if not head then
		warn("[Appearance] No Head on", model:GetFullName())
		return
	end

	clearFolder(head, FACE_FOLDER)
	-- Hide default face decal if present so procedural + optional id win
	for _, d in head:GetChildren() do
		if d:IsA("Decal") and (d.Name == "face" or d.Name == "Face") then
			d.Transparency = 1
		end
	end

	local folder = Instance.new("Folder")
	folder.Name = FACE_FOLDER
	folder.Parent = head

	local hx, hy, hz = head.Size.X, head.Size.Y, head.Size.Z

	-- Skin face plate (front of head)
	local facePlate = makePart({
		Name = "FacePlate",
		Size = Vector3.new(hx * 0.92, hy * 0.85, 0.08),
		Color = look.Skin,
		CFrame = head.CFrame * CFrame.new(0, hy * 0.02, -hz * 0.52),
		Parent = folder,
	})
	weldTo(head, facePlate)

	-- Optional uploaded face decal (Gabe pastes id into Config after uploading dan-face.png)
	local id = faceDecalId or 0
	if typeof(id) == "number" and id > 0 then
		local decal = Instance.new("Decal")
		decal.Name = "PhotoFace"
		decal.Face = Enum.NormalId.Front
		decal.Texture = "rbxassetid://" .. tostring(id)
		decal.Parent = facePlate
	end

	-- Eyes (whites + iris + pupil)
	local function eye(name: string, xOff: number)
		local white = makePart({
			Name = name .. "White",
			Size = Vector3.new(hx * 0.18, hy * 0.12, 0.06),
			Color = Color3.fromRGB(245, 245, 248),
			CFrame = head.CFrame * CFrame.new(xOff, hy * 0.12, -hz * 0.55),
			Parent = folder,
		})
		weldTo(head, white)
		local iris = makePart({
			Name = name .. "Iris",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(0.05, hy * 0.09, hy * 0.09),
			Color = look.Eyes,
			CFrame = head.CFrame * CFrame.new(xOff, hy * 0.12, -hz * 0.58) * CFrame.Angles(0, 0, math.rad(90)),
			Parent = folder,
		})
		weldTo(head, iris)
		local pupil = makePart({
			Name = name .. "Pupil",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(0.04, hy * 0.04, hy * 0.04),
			Color = Color3.fromRGB(20, 20, 25),
			CFrame = head.CFrame * CFrame.new(xOff, hy * 0.12, -hz * 0.60) * CFrame.Angles(0, 0, math.rad(90)),
			Parent = folder,
		})
		weldTo(head, pupil)
	end
	eye("Left", -hx * 0.18)
	eye("Right", hx * 0.18)

	-- Friendly smile (mouth dark) + teeth
	local mouth = makePart({
		Name = "Smile",
		Size = Vector3.new(hx * 0.42, hy * 0.08, 0.05),
		Color = Color3.fromRGB(120, 55, 55),
		CFrame = head.CFrame * CFrame.new(0, -hy * 0.18, -hz * 0.56),
		Parent = folder,
	})
	weldTo(head, mouth)
	local teeth = makePart({
		Name = "Teeth",
		Size = Vector3.new(hx * 0.36, hy * 0.045, 0.04),
		Color = Color3.fromRGB(250, 250, 248),
		CFrame = head.CFrame * CFrame.new(0, -hy * 0.155, -hz * 0.57),
		Parent = folder,
	})
	weldTo(head, teeth)

	-- Short sandy / blonde hair (cap + sides + front fringe)
	local hairColor = look.Hair
	local hairTop = makePart({
		Name = "HairTop",
		Size = Vector3.new(hx * 1.05, hy * 0.35, hz * 1.05),
		Color = hairColor,
		CFrame = head.CFrame * CFrame.new(0, hy * 0.42, 0.02),
		Parent = folder,
	})
	weldTo(head, hairTop)
	local hairBack = makePart({
		Name = "HairBack",
		Size = Vector3.new(hx * 1.02, hy * 0.55, hz * 0.25),
		Color = hairColor,
		CFrame = head.CFrame * CFrame.new(0, hy * 0.1, hz * 0.42),
		Parent = folder,
	})
	weldTo(head, hairBack)
	local hairFront = makePart({
		Name = "HairFront",
		Size = Vector3.new(hx * 0.95, hy * 0.18, hz * 0.22),
		Color = hairColor,
		CFrame = head.CFrame * CFrame.new(0, hy * 0.38, -hz * 0.35),
		Parent = folder,
	})
	weldTo(head, hairFront)
	for _, side in { -1, 1 } do
		local hs = makePart({
			Name = if side < 0 then "HairLeft" else "HairRight",
			Size = Vector3.new(hx * 0.18, hy * 0.5, hz * 0.85),
			Color = hairColor,
			CFrame = head.CFrame * CFrame.new(side * hx * 0.48, hy * 0.12, 0.05),
			Parent = folder,
		})
		weldTo(head, hs)
	end
end

local function addLogoGui(parentPart: BasePart, title: string, subtitle: string, accent: Color3)
	local gui = Instance.new("SurfaceGui")
	gui.Name = "ChestLogo"
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 50
	gui.Parent = parentPart

	local titleLabel = Instance.new("TextLabel")
	titleLabel.Name = "Title"
	titleLabel.BackgroundTransparency = 1
	titleLabel.Size = UDim2.new(1, 0, 0.45, 0)
	titleLabel.Position = UDim2.new(0, 0, 0.12, 0)
	titleLabel.Font = Enum.Font.GothamBold
	titleLabel.TextScaled = true
	titleLabel.TextColor3 = accent
	titleLabel.Text = title
	titleLabel.Parent = gui

	local sub = Instance.new("TextLabel")
	sub.Name = "Subtitle"
	sub.BackgroundTransparency = 1
	sub.Size = UDim2.new(1, 0, 0.28, 0)
	sub.Position = UDim2.new(0, 0, 0.55, 0)
	sub.Font = Enum.Font.Gotham
	sub.TextScaled = true
	sub.TextColor3 = accent
	sub.Text = subtitle
	sub.Parent = gui
end

local function buildDanOutfit(model: Model, look: any)
	local upper, lower = getTorso(model)
	if not upper then
		warn("[Appearance] Dan missing UpperTorso/Torso — skip outfit")
		return
	end
	clearFolder(model, OUTFIT_FOLDER)
	local folder = Instance.new("Folder")
	folder.Name = OUTFIT_FOLDER
	folder.Parent = model

	local shirt = makePart({
		Name = "NavyTee",
		Size = Vector3.new(upper.Size.X * 1.15, upper.Size.Y * 1.25, upper.Size.Z * 1.2),
		Color = look.Shirt,
		CFrame = upper.CFrame * CFrame.new(0, -0.1, 0),
		Parent = folder,
	})
	weldTo(upper, shirt)
	addLogoGui(shirt, "ST·J", "HIGH PERFORMANCE", look.ShirtAccent)

	-- Short sleeves on upper arms
	for _, armName in { "LeftUpperArm", "RightUpperArm" } do
		local arm = model:FindFirstChild(armName)
		if arm and arm:IsA("BasePart") then
			local sleeve = makePart({
				Name = armName .. "Sleeve",
				Size = Vector3.new(arm.Size.X * 1.15, arm.Size.Y * 0.55, arm.Size.Z * 1.15),
				Color = look.Shirt,
				CFrame = arm.CFrame * CFrame.new(0, arm.Size.Y * 0.2, 0),
				Parent = folder,
			})
			weldTo(arm, sleeve)
		end
	end

	-- Dark shorts / joggers on lower torso + upper legs
	if lower then
		local shorts = makePart({
			Name = "DarkShorts",
			Size = Vector3.new(lower.Size.X * 1.2, lower.Size.Y * 1.1, lower.Size.Z * 1.2),
			Color = look.Pants,
			CFrame = lower.CFrame,
			Parent = folder,
		})
		weldTo(lower, shorts)
	end
	for _, legName in { "LeftUpperLeg", "RightUpperLeg" } do
		local leg = model:FindFirstChild(legName)
		if leg and leg:IsA("BasePart") then
			local pant = makePart({
				Name = legName .. "Short",
				Size = Vector3.new(leg.Size.X * 1.2, leg.Size.Y * 0.75, leg.Size.Z * 1.2),
				Color = look.Pants,
				CFrame = leg.CFrame * CFrame.new(0, leg.Size.Y * 0.1, 0),
				Parent = folder,
			})
			weldTo(leg, pant)
		end
	end

	-- Left wrist: red + navy cord bracelets (from gym photo)
	local hand = model:FindFirstChild("LeftHand") or model:FindFirstChild("LeftLowerArm")
	if hand and hand:IsA("BasePart") then
		local a = makePart({
			Name = "WristbandRed",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(0.08, hand.Size.Y * 0.55, hand.Size.Y * 0.55),
			Color = look.WristbandA,
			CFrame = hand.CFrame * CFrame.new(0, 0.15, 0) * CFrame.Angles(0, 0, math.rad(90)),
			Parent = folder,
		})
		weldTo(hand, a)
		local b = makePart({
			Name = "WristbandNavy",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(0.07, hand.Size.Y * 0.5, hand.Size.Y * 0.5),
			Color = look.WristbandB,
			CFrame = hand.CFrame * CFrame.new(0, 0.05, 0) * CFrame.Angles(0, 0, math.rad(90)),
			Parent = folder,
		})
		weldTo(hand, b)
	end
end

local function buildInternOutfit(model: Model, look: any)
	local upper, lower = getTorso(model)
	if not upper then
		return
	end
	clearFolder(model, OUTFIT_FOLDER)
	local folder = Instance.new("Folder")
	folder.Name = OUTFIT_FOLDER
	folder.Parent = model

	-- Light polo / button-up (not navy gym tee)
	local shirt = makePart({
		Name = "InternPolo",
		Size = Vector3.new(upper.Size.X * 1.12, upper.Size.Y * 1.2, upper.Size.Z * 1.15),
		Color = look.Shirt,
		CFrame = upper.CFrame * CFrame.new(0, -0.05, 0),
		Parent = folder,
	})
	weldTo(upper, shirt)
	addLogoGui(shirt, "INTERN", "20 HOUR WEEKS", look.ShirtAccent)

	-- Collar tip
	local collar = makePart({
		Name = "Collar",
		Size = Vector3.new(upper.Size.X * 0.7, 0.12, upper.Size.Z * 0.5),
		Color = Color3.fromRGB(250, 250, 255),
		CFrame = upper.CFrame * CFrame.new(0, upper.Size.Y * 0.45, -upper.Size.Z * 0.15),
		Parent = folder,
	})
	weldTo(upper, collar)

	-- Lanyard badge
	local lanyard = makePart({
		Name = "Lanyard",
		Size = Vector3.new(0.12, upper.Size.Y * 0.9, 0.04),
		Color = look.Lanyard,
		CFrame = upper.CFrame * CFrame.new(0, 0, -upper.Size.Z * 0.55),
		Parent = folder,
	})
	weldTo(upper, lanyard)
	local badge = makePart({
		Name = "Badge",
		Size = Vector3.new(0.55, 0.35, 0.06),
		Color = Color3.fromRGB(255, 255, 255),
		CFrame = upper.CFrame * CFrame.new(0, -upper.Size.Y * 0.25, -upper.Size.Z * 0.58),
		Parent = folder,
	})
	weldTo(upper, badge)

	-- Charcoal trousers (fuller than Dan shorts)
	if lower then
		local pants = makePart({
			Name = "TrousersTop",
			Size = Vector3.new(lower.Size.X * 1.15, lower.Size.Y * 1.05, lower.Size.Z * 1.15),
			Color = look.Pants,
			CFrame = lower.CFrame,
			Parent = folder,
		})
		weldTo(lower, pants)
	end
	for _, legName in { "LeftUpperLeg", "RightUpperLeg", "LeftLowerLeg", "RightLowerLeg" } do
		local leg = model:FindFirstChild(legName)
		if leg and leg:IsA("BasePart") then
			local pant = makePart({
				Name = legName .. "Pant",
				Size = Vector3.new(leg.Size.X * 1.15, leg.Size.Y * 0.95, leg.Size.Z * 1.15),
				Color = look.Pants,
				CFrame = leg.CFrame,
				Parent = folder,
			})
			weldTo(leg, pant)
		end
	end
end

local function styleDan(dan: Model)
    if Config.RestyleDan ~= true or dan:FindFirstChild("DanAuthoredRig") then dan:SetAttribute("AppearanceReady",true);return end -- keep Studio-built Dan as-is (set Config.RestyleDan = true to re-enable gym look)
	local look = Config.Appearance.Dan
	applyDescription(dan, look, nil)
	buildProceduralFace(dan, look, resolveDecalId(Config.DanFaceDecalId))
	buildDanOutfit(dan, look)
	dan:SetAttribute(ATTR, true)
	print("[Appearance] Dan styled (face procedural"
		.. (resolveDecalId(Config.DanFaceDecalId) > 0 and (" + decal " .. resolveDecalId(Config.DanFaceDecalId)) or " only")
		.. ")")
end

local function styleIntern(model: Model)
	local look = Config.Appearance.Intern
	applyDescription(model, look, nil)
	buildProceduralFace(model, look, resolveDecalId(Config.InternFaceDecalId))
	buildInternOutfit(model, look)
	model:SetAttribute(ATTR, true)
end

local function getInternParent(): Instance
	if Config.InternTemplateParent == "Workspace" then
		return Workspace
	end
	return ReplicatedStorage
end

--[[
	Create a skinny R15 InternTemplate via HumanoidDescription if missing.
	Anchored in storage so it doesn't fall through the world when parented to RS.
]]
local function ensureInternTemplate(): Model
	local parent = getInternParent()
	local name = Config.Workspace.InternTemplate
	local existing = parent:FindFirstChild(name)
	if existing and existing:IsA("Model") then
		styleIntern(existing)
		-- Keep storage template anchored
		for _, d in existing:GetDescendants() do
			if d:IsA("BasePart") then
				d.Anchored = true
			end
		end
		print("[Appearance] InternTemplate restyled at", existing:GetFullName())
		return existing
	end

	local look = Config.Appearance.Intern
	local desc = Instance.new("HumanoidDescription")
	desc.HeightScale = look.HeightScale
	desc.WidthScale = look.WidthScale
	desc.DepthScale = look.DepthScale
	desc.HeadScale = look.HeadScale
	desc.BodyTypeScale = look.BodyTypeScale
	desc.ProportionScale = look.ProportionScale
	desc.HeadColor = look.Skin
	desc.TorsoColor = look.Skin
	desc.LeftArmColor = look.Skin
	desc.RightArmColor = look.Skin
	desc.LeftLegColor = look.Skin
	desc.RightLegColor = look.Skin
	desc.Shirt = 0
	desc.Pants = 0
	desc.Face = 0

	local model: Model
	local ok, result = pcall(function()
		return Players:CreateHumanoidModelFromDescription(desc, Enum.HumanoidRigType.R15)
	end)
	if ok and result and result:IsA("Model") then
		model = result
	else
		warn("[Appearance] CreateHumanoidModelFromDescription failed — building minimal R15 stub:", result)
		model = Instance.new("Model")
		local function stub(partName: string, size: Vector3, cf: CFrame)
			local p = Instance.new("Part")
			p.Name = partName
			p.Size = size
			p.CFrame = cf
			p.Anchored = true
			p.Color = look.Skin
			p.Parent = model
			return p
		end
		local hrp = stub("HumanoidRootPart", Vector3.new(2, 2, 1), CFrame.new(0, 3, 0))
		model.PrimaryPart = hrp
		stub("Head", Vector3.new(1.2, 1.2, 1.2), CFrame.new(0, 5.5, 0))
		stub("UpperTorso", Vector3.new(2, 1.6, 1), CFrame.new(0, 4.2, 0))
		stub("LowerTorso", Vector3.new(1.6, 0.8, 0.8), CFrame.new(0, 3.2, 0))
		stub("LeftUpperArm", Vector3.new(0.6, 1.2, 0.6), CFrame.new(-1.4, 4.2, 0))
		stub("RightUpperArm", Vector3.new(0.6, 1.2, 0.6), CFrame.new(1.4, 4.2, 0))
		stub("LeftLowerArm", Vector3.new(0.55, 1.0, 0.55), CFrame.new(-1.4, 3.2, 0))
		stub("RightLowerArm", Vector3.new(0.55, 1.0, 0.55), CFrame.new(1.4, 3.2, 0))
		stub("LeftHand", Vector3.new(0.5, 0.4, 0.5), CFrame.new(-1.4, 2.5, 0))
		stub("RightHand", Vector3.new(0.5, 0.4, 0.5), CFrame.new(1.4, 2.5, 0))
		stub("LeftUpperLeg", Vector3.new(0.7, 1.3, 0.7), CFrame.new(-0.45, 2.2, 0))
		stub("RightUpperLeg", Vector3.new(0.7, 1.3, 0.7), CFrame.new(0.45, 2.2, 0))
		stub("LeftLowerLeg", Vector3.new(0.65, 1.2, 0.65), CFrame.new(-0.45, 1.0, 0))
		stub("RightLowerLeg", Vector3.new(0.65, 1.2, 0.65), CFrame.new(0.45, 1.0, 0))
		stub("LeftFoot", Vector3.new(0.7, 0.3, 0.9), CFrame.new(-0.45, 0.3, 0))
		stub("RightFoot", Vector3.new(0.7, 0.3, 0.9), CFrame.new(0.45, 0.3, 0))
		local hum = Instance.new("Humanoid")
		hum.RigType = Enum.HumanoidRigType.R15
		hum.Parent = model
	end

	model.Name = name
	styleIntern(model)

	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored = true
			d.Massless = false
		end
	end

	-- Outfit/face overlay parts must stay Massless when cloned — mark them
	local face = model:FindFirstChild(FACE_FOLDER, true)
	local outfit = model:FindFirstChild(OUTFIT_FOLDER)
	for _, root in { face, outfit } do
		if root then
			for _, d in root:GetDescendants() do
				if d:IsA("BasePart") then
					d.Massless = true
					d.CanCollide = false
				end
			end
		end
	end

	model.Parent = parent
	print("[Appearance] Created InternTemplate in", parent:GetFullName())
	return model
end

-- ── Main ────────────────────────────────────────────────────────────────────
local danName = Config.Workspace.DanModel
local dan = Workspace:WaitForChild(danName, 90)
if dan and dan:IsA("Model") then
	local ok, err = pcall(styleDan, dan)
	if not ok then
		warn("[Appearance] Dan style failed:", err)
	end
else
	warn("[Appearance] Workspace." .. danName .. " not found — Dan appearance skipped")
end

local okI, errI = pcall(ensureInternTemplate)
if not okI then
	warn("[Appearance] InternTemplate ensure failed:", errI)
end

print("[Appearance] Ready")
