--[[
	InternAppearance (Script) -> ServerScriptService

	INTERNS ONLY. Never touches players, Jay, or Dan.
	Watches Workspace for models whose Name matches "^Intern" OR
	GetAttribute("IsIntern") == true.

	Once per model (attribute InternStyled):
	  - Skinnier proportions on arms/legs/torso
	  - Blonde hair Part welded to Head
	  - Blue-eyed procedural face plate (or Part eyes fallback)

	Does not edit InternAnimator, AI, Config, Dan scripts, or Jay.
	Requires: Game Settings > Security > "Allow Mesh / Image APIs" = on
	(for the EditableImage face; Part eyes are used if that fails).
]]

local AssetService = game:GetService("AssetService")
local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local SKIN = Color3.fromRGB(235, 200, 170)
local HAIR = Color3.fromRGB(235, 210, 120)
local EYE = Color3.fromRGB(70, 140, 220)
local SMILE = Color3.fromRGB(180, 90, 90)
local BANGS = Color3.fromRGB(235, 210, 120)

local FACE_W = 64
local FACE_H = 64
local PLATE_SCALE = 0.92
local PLATE_THICKNESS = 0.05
local PLATE_LIFT = 0.05
local PLATE_GAP = 0.03

local ARM_XZ = 0.72
local LEG_XZ = 0.72
local TORSO_XZ = 0.85

local faceContent: Content? = nil
local faceBuilt = false

local function isIntern(inst: Instance): boolean
	if not inst:IsA("Model") then
		return false
	end
	if Players:GetPlayerFromCharacter(inst) then
		return false
	end
	local name = inst.Name
	if name == "Jay" or name == "Dan" then
		return false
	end
	if inst:GetAttribute("IsIntern") == true then
		return true
	end
	return string.match(name, "^Intern") ~= nil
end

local function writePixel(buf: buffer, w: number, x: number, y: number, r: number, g: number, b: number, a: number)
	if x < 0 or y < 0 or x >= w or y >= FACE_H then
		return
	end
	local i = (y * w + x) * 4
	buffer.writeu8(buf, i, r)
	buffer.writeu8(buf, i + 1, g)
	buffer.writeu8(buf, i + 2, b)
	buffer.writeu8(buf, i + 3, a)
end

local function fillCircle(buf: buffer, w: number, cx: number, cy: number, rad: number, r: number, g: number, b: number)
	local r2 = rad * rad
	for y = cy - rad, cy + rad do
		for x = cx - rad, cx + rad do
			local dx, dy = x - cx, y - cy
			if dx * dx + dy * dy <= r2 then
				writePixel(buf, w, x, y, r, g, b, 255)
			end
		end
	end
end

local function buildFacePixels(): buffer
	local buf = buffer.create(FACE_W * FACE_H * 4)
	-- fair skin fill
	for y = 0, FACE_H - 1 do
		for x = 0, FACE_W - 1 do
			writePixel(buf, FACE_W, x, y, 235, 200, 170, 255)
		end
	end
	-- light blonde bangs strip across top
	for y = 0, 11 do
		for x = 0, FACE_W - 1 do
			writePixel(buf, FACE_W, x, y, 235, 210, 120, 255)
		end
	end
	-- wavy bang edge
	for x = 0, FACE_W - 1 do
		local dip = math.floor(2 + 2 * math.sin(x * 0.4))
		for y = 12, 12 + dip do
			writePixel(buf, FACE_W, x, y, 235, 210, 120, 255)
		end
	end
	-- blue eyes
	fillCircle(buf, FACE_W, 22, 28, 5, 70, 140, 220)
	fillCircle(buf, FACE_W, 42, 28, 5, 70, 140, 220)
	-- pupils (darker)
	fillCircle(buf, FACE_W, 22, 28, 2, 30, 50, 90)
	fillCircle(buf, FACE_W, 42, 28, 2, 30, 50, 90)
	-- simple smile
	for t = 0, 20 do
		local a = (t / 20) * math.pi
		local x = math.floor(32 + math.cos(a) * 10)
		local y = math.floor(44 + math.sin(a) * 5)
		writePixel(buf, FACE_W, x, y, 180, 90, 90, 255)
		writePixel(buf, FACE_W, x, y + 1, 180, 90, 90, 255)
	end
	return buf
end

local function getFaceContent(): Content?
	if faceBuilt then
		return faceContent
	end
	faceBuilt = true
	local pixels = buildFacePixels()
	local ok, img = pcall(function()
		return AssetService:CreateEditableImage({ Size = Vector2.new(FACE_W, FACE_H) })
	end)
	if not ok or not img then
		warn("[InternAppearance] CreateEditableImage FAILED. Enable Game Settings > Security > Allow Mesh / Image APIs. Using Part-eye fallback. Error: " .. tostring(img))
		faceContent = nil
		return nil
	end
	img:WritePixelsBuffer(Vector2.zero, Vector2.new(FACE_W, FACE_H), pixels)
	local bakedOk, result, baked = pcall(function()
		return AssetService:CreateDataModelContentAsync(Content.fromObject(img))
	end)
	if bakedOk and result == Enum.CreateContentResult.Success and baked then
		faceContent = baked
		img:Destroy()
		return faceContent
	end
	warn("[InternAppearance] CreateDataModelContentAsync failed (" .. tostring(result) .. "); using live EditableImage.")
	faceContent = Content.fromObject(img)
	return faceContent
end

local function isLimbName(name: string, kind: string): boolean
	local lower = string.lower(name)
	if kind == "arm" then
		return string.find(lower, "arm", 1, true) ~= nil or string.find(lower, "hand", 1, true) ~= nil
	elseif kind == "leg" then
		return string.find(lower, "leg", 1, true) ~= nil or string.find(lower, "foot", 1, true) ~= nil
	elseif kind == "torso" then
		return name == "UpperTorso" or name == "LowerTorso" or name == "Torso"
	end
	return false
end

local function slimParts(model: Model)
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") and d.Name ~= "HumanoidRootPart" then
			local sx, sy, sz = d.Size.X, d.Size.Y, d.Size.Z
			if isLimbName(d.Name, "arm") or isLimbName(d.Name, "leg") then
				d.Size = Vector3.new(sx * ARM_XZ, sy, sz * LEG_XZ)
			elseif isLimbName(d.Name, "torso") then
				d.Size = Vector3.new(sx * TORSO_XZ, sy, sz * TORSO_XZ)
			end
		end
	end
end

local function addHair(head: BasePart)
	if head:FindFirstChild("InternHair") then
		return
	end
	local hair = Instance.new("Part")
	hair.Name = "InternHair"
	hair.Size = Vector3.new(1.05, 0.55, 1.05)
	hair.Color = HAIR
	hair.Material = Enum.Material.SmoothPlastic
	hair.CanCollide = false
	hair.CanTouch = false
	hair.CanQuery = false
	hair.Massless = true
	hair.Anchored = false
	hair.CastShadow = true
	hair:SetAttribute("InternFaceOverlay", true)

	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Scale = Vector3.new(1, 0.6, 1)
	mesh.Parent = hair

	hair.CFrame = head.CFrame * CFrame.new(0, head.Size.Y * 0.45, 0)
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = head
	weld.Part1 = hair
	weld.Parent = hair
	hair.Parent = head
end

local function addPartEyes(head: BasePart)
	local function eye(name: string, xOff: number)
		if head:FindFirstChild(name) then
			return
		end
		local p = Instance.new("Part")
		p.Name = name
		p.Shape = Enum.PartType.Ball
		p.Size = Vector3.new(0.18, 0.18, 0.18)
		p.Color = EYE
		p.Material = Enum.Material.SmoothPlastic
		p.CanCollide = false
		p.CanTouch = false
		p.CanQuery = false
		p.Massless = true
		p.Anchored = false
		p.CastShadow = false
		p:SetAttribute("InternFaceOverlay", true)
		p.CFrame = head.CFrame * CFrame.new(xOff, 0.08, -(head.Size.Z * 0.5 + 0.02))
		local weld = Instance.new("WeldConstraint")
		weld.Part0 = head
		weld.Part1 = p
		weld.Parent = p
		p.Parent = head
	end
	eye("InternEyeL", -0.18)
	eye("InternEyeR", 0.18)
end

local function hideStockFace(head: BasePart)
	for _, c in head:GetChildren() do
		if c:IsA("Decal") and string.lower(c.Name) == "face" then
			c.Transparency = 1
		end
	end
end

local function buildPlate(head: BasePart, content: Content)
	local existing = head:FindFirstChild("InternFacePlate")
	if existing then
		existing:Destroy()
	end
	local plate = Instance.new("Part")
	plate.Name = "InternFacePlate"
	plate.Size = Vector3.new(head.Size.X * PLATE_SCALE, head.Size.Y * PLATE_SCALE, PLATE_THICKNESS)
	plate.Transparency = 1
	plate.CanCollide = false
	plate.CanTouch = false
	plate.CanQuery = false
	plate.Massless = true
	plate.Anchored = false
	plate.CastShadow = false
	plate:SetAttribute("InternFaceOverlay", true)
	plate.CFrame = head.CFrame * CFrame.new(0, PLATE_LIFT, -(head.Size.Z * 0.5 + PLATE_GAP))

	local decalOk = pcall(function()
		local decal = Instance.new("Decal")
		decal.Name = "InternFace"
		decal.Face = Enum.NormalId.Front
		decal.TextureContent = content
		decal.Parent = plate
	end)
	if not decalOk then
		local gui = Instance.new("SurfaceGui")
		gui.Name = "InternFaceGui"
		gui.Face = Enum.NormalId.Front
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = 64
		gui.LightInfluence = 1
		gui.Adornee = plate
		local label = Instance.new("ImageLabel")
		label.Name = "InternFace"
		label.Size = UDim2.fromScale(1, 1)
		label.BackgroundTransparency = 1
		label.ImageContent = content
		label.Parent = gui
		gui.Parent = plate
	end

	local weld = Instance.new("WeldConstraint")
	weld.Part0 = head
	weld.Part1 = plate
	weld.Parent = plate
	plate.Parent = head
end

local function style(model: Model)
	if model:GetAttribute("InternStyled") == true then
		return
	end
	-- Never style Jay / Dan / players
	if not isIntern(model) then
		return
	end

	slimParts(model)

	local head = model:FindFirstChild("Head")
	if not head or not head:IsA("BasePart") then
		local t = 0
		while (not head or not head:IsA("BasePart")) and model.Parent and t < 15 do
			t += task.wait(0.25)
			head = model:FindFirstChild("Head")
		end
	end
	if head and head:IsA("BasePart") then
		head.Color = SKIN
		addHair(head)
		hideStockFace(head)
		local content = getFaceContent()
		if content then
			buildPlate(head, content)
		else
			addPartEyes(head)
		end
	else
		warn("[InternAppearance] No Head on " .. model:GetFullName() .. "; slim only.")
	end

	-- Tint arms/hands skin-ish
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") and isLimbName(d.Name, "arm") then
			d.Color = SKIN
		end
	end

	model:SetAttribute("InternStyled", true)
	print("[InternAppearance] Styled " .. model:GetFullName())
end

local function consider(inst: Instance)
	if not isIntern(inst) then
		return
	end
	task.spawn(function()
		task.wait(0.1)
		if not inst.Parent or not isIntern(inst) then
			return
		end
		local ok, err = pcall(style, inst)
		if not ok then
			warn("[InternAppearance] style failed: " .. tostring(err))
		end
	end)
end

for _, child in Workspace:GetChildren() do
	consider(child)
end
Workspace.ChildAdded:Connect(consider)

print("[InternAppearance] Watching Workspace Intern* / IsIntern (never Jay, never Dan, never players).")
