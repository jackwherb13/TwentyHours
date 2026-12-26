if workspace:WaitForChild("Dan",60):FindFirstChild("DanAuthoredRig") then return end
--[[
	DanAppearance (Script) -> ServerScriptService

	DAN ONLY. Never touches Jay, players, or interns.

	Targets Workspace.Dan (or Config.Workspace.DanModel if that string exists).
	Fixes gray MeshPart bodies: ensures Head, applies skin/navy/pants colors,
	and mounts the baked DanFace photo plate.

	Does not touch AI, Config, DanAnimator, InternAnimator, WalkSpeed,
	Anchored, CanCollide, Motor6Ds, or the Humanoid.
	Requires: Game Settings > Security > "Allow Mesh / Image APIs" = on.
]]

local AssetService = game:GetService("AssetService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local JayModules = ReplicatedStorage:WaitForChild("JayModules")
local DanFace = require(JayModules:WaitForChild("DanFace"))

-- Tuning ---------------------------------------------------------------
local PLATE_SCALE = 0.92
local PLATE_THICKNESS = 0.05
local PLATE_LIFT = 0.05
local PLATE_GAP = 0.03
local SKIN_TONE = Color3.fromRGB(222, 158, 118)
local NAVY = Color3.fromRGB(25, 45, 90)
local PANTS = Color3.fromRGB(40, 40, 50)
local HEAD_SIZE = Vector3.new(1.2, 1.2, 1.2)
local HEAD_OFFSET = Vector3.new(0, 1.5, 0)
local POLL_SEC = 1
--------------------------------------------------------------------------

local danName = "Dan"
do
	local configModule = JayModules:FindFirstChild("Config")
	if configModule and configModule:IsA("ModuleScript") then
		local ok, cfg = pcall(require, configModule)
		if ok and type(cfg) == "table" and type(cfg.Workspace) == "table" and type(cfg.Workspace.DanModel) == "string" then
			danName = cfg.Workspace.DanModel
		end
	end
end
-- NEVER target Jay
if danName == "Jay" then
	warn("[DanAppearance] Config.Workspace.DanModel is 'Jay'; ignoring and using 'Dan'.")
	danName = "Dan"
end

-- Base64 -> buffer --------------------------------------------------------
local ALPHABET = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
local B64 = table.create(256, 0)
for i = 1, #ALPHABET do
	B64[string.byte(ALPHABET, i) + 1] = i - 1
end

local function b64ToBuffer(data: string, expected: number): buffer
	local out = buffer.create(expected)
	local o = 0
	local n = #data
	for i = 1, n - 3, 4 do
		local a, b, c, d = string.byte(data, i, i + 3)
		local v = B64[a + 1] * 262144 + B64[b + 1] * 4096 + B64[c + 1] * 64 + B64[d + 1]
		if o < expected then buffer.writeu8(out, o, bit32.extract(v, 16, 8)) end
		if o + 1 < expected and c ~= 61 then buffer.writeu8(out, o + 1, bit32.extract(v, 8, 8)) end
		if o + 2 < expected and d ~= 61 then buffer.writeu8(out, o + 2, bit32.band(v, 255)) end
		o += 3
	end
	return out
end

local FACE_W: number = DanFace.width
local FACE_H: number = DanFace.height
local facePixels = b64ToBuffer(DanFace.pixels, FACE_W * FACE_H * 4)

local faceContent: Content? = nil
local faceImage: EditableImage? = nil

local function getFaceContent(): Content?
	if faceContent then
		return faceContent
	end
	local ok, img = pcall(function()
		return AssetService:CreateEditableImage({ Size = Vector2.new(FACE_W, FACE_H) })
	end)
	if not ok or not img then
		warn("[DanAppearance] CreateEditableImage FAILED. Enable Game Settings > Security > Allow Mesh / Image APIs. Face will be missing until that is on. Error: " .. tostring(img))
		return nil
	end
	img:WritePixelsBuffer(Vector2.zero, Vector2.new(FACE_W, FACE_H), facePixels)

	local bakedOk, result, baked = pcall(function()
		return AssetService:CreateDataModelContentAsync(Content.fromObject(img))
	end)
	if bakedOk and result == Enum.CreateContentResult.Success and baked then
		faceContent = baked
		img:Destroy()
		return faceContent
	end
	warn("[DanAppearance] CreateDataModelContentAsync failed (" .. tostring(result)
		.. "); falling back to live EditableImage. Clients may see a checkerboard. Allow Mesh / Image APIs must be on.")
	faceImage = img
	faceContent = Content.fromObject(img)
	return faceContent
end

-- Helpers ------------------------------------------------------------------
local function stripOverlay(model: Instance?)
	if not model then
		return
	end
	local doomed = {}
	for _, d in model:GetDescendants() do
		if d:GetAttribute("DanMeshOverlay") or d:GetAttribute("DanFaceOverlay") then
			table.insert(doomed, d)
		end
	end
	for _, d in doomed do
		d:Destroy()
	end
end

local function restoreStock(model: Model)
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") and d:GetAttribute("DanMeshHidden") then
			if d.Name ~= "HumanoidRootPart" then
				d.Transparency = 0
				for _, c in d:GetChildren() do
					if (c:IsA("Decal") or c:IsA("Texture")) and c.Transparency >= 1 then
						c.Transparency = 0
					end
				end
			end
			d:SetAttribute("DanMeshHidden", nil)
		end
	end
end

local SKIN_NAMES = {
	Head = true,
	LeftUpperArm = true, LeftLowerArm = true, LeftHand = true,
	RightUpperArm = true, RightLowerArm = true, RightHand = true,
	["Left Arm"] = true, ["Right Arm"] = true, -- R6
}

local TORSO_NAMES = {
	UpperTorso = true, LowerTorso = true, Torso = true,
}

local LEG_NAMES = {
	LeftUpperLeg = true, LeftLowerLeg = true, LeftFoot = true,
	RightUpperLeg = true, RightLowerLeg = true, RightFoot = true,
	["Left Leg"] = true, ["Right Leg"] = true,
}

local function isSkinPart(name: string): boolean
	if SKIN_NAMES[name] then
		return true
	end
	local lower = string.lower(name)
	return string.find(lower, "arm", 1, true) ~= nil
		or string.find(lower, "hand", 1, true) ~= nil
end

local function isTorsoPart(name: string): boolean
	return TORSO_NAMES[name] == true
end

local function isLegPart(name: string): boolean
	if LEG_NAMES[name] then
		return true
	end
	local lower = string.lower(name)
	return string.find(lower, "leg", 1, true) ~= nil
		or string.find(lower, "foot", 1, true) ~= nil
end

local function unGrayBody(model: Model, facePlateName: string)
	for _, d in model:GetDescendants() do
		if d:IsA("BasePart") and d.Name ~= "HumanoidRootPart" and d.Name ~= facePlateName then
			if isSkinPart(d.Name) then
				d.Color = SKIN_TONE
			elseif isTorsoPart(d.Name) then
				d.Color = NAVY
			elseif isLegPart(d.Name) then
				d.Color = PANTS
			else
				-- Generic MeshPart body (e.g. single gray mesh): navy so not gray.
				-- Leave TextureId alone.
				d.Color = NAVY
			end
		end
	end
end

local function applyBodyColors(model: Model)
	local bc = model:FindFirstChildOfClass("BodyColors")
	if not bc then
		return
	end
	bc.HeadColor3 = SKIN_TONE
	bc.LeftArmColor3 = SKIN_TONE
	bc.RightArmColor3 = SKIN_TONE
	bc.TorsoColor3 = NAVY
	bc.LeftLegColor3 = PANTS
	bc.RightLegColor3 = PANTS
end

local function disableAnimate(model: Model)
	for _, c in model:GetDescendants() do
		if c.Name == "Animate" and (c:IsA("LocalScript") or c:IsA("Script")) then
			pcall(function()
				(c :: any).Enabled = false
			end)
		end
	end
end

local function hideStockFace(head: BasePart)
	for _, c in head:GetChildren() do
		if c:IsA("Decal") and string.lower(c.Name) == "face" then
			c.Transparency = 1
			c:SetAttribute("DanFaceHidOriginal", true)
		end
	end
end

local function ensureHead(model: Model): BasePart?
	local existing = model:FindFirstChild("Head")
	if existing and existing:IsA("BasePart") then
		return existing
	end

	local hrp = model:FindFirstChild("HumanoidRootPart")
	if not hrp or not hrp:IsA("BasePart") then
		-- Wait briefly for HRP
		local t = 0
		while (not hrp or not hrp:IsA("BasePart")) and model.Parent and t < 10 do
			t += task.wait(0.25)
			hrp = model:FindFirstChild("HumanoidRootPart")
		end
	end
	if not hrp or not hrp:IsA("BasePart") then
		warn("[DanAppearance] No HumanoidRootPart on " .. model:GetFullName() .. "; cannot create Head.")
		return nil
	end

	if existing then
		existing:Destroy()
	end

	local head = Instance.new("Part")
	head.Name = "Head"
	head.Size = HEAD_SIZE
	head.Color = SKIN_TONE
	head.Material = Enum.Material.SmoothPlastic
	head.Massless = true
	head.CanCollide = false
	head.CanTouch = false
	head.Anchored = false
	head.CFrame = hrp.CFrame * CFrame.new(HEAD_OFFSET)

	local weld = Instance.new("WeldConstraint")
	weld.Part0 = hrp
	weld.Part1 = head
	weld.Parent = head

	head.Parent = model
	print("[DanAppearance] Created Head on " .. model:GetFullName())
	return head
end

local function buildPlate(head: BasePart, content: Content): BasePart
	local plate = Instance.new("Part")
	plate.Name = "DanFacePlate"
	plate.Size = Vector3.new(head.Size.X * PLATE_SCALE, head.Size.Y * PLATE_SCALE, PLATE_THICKNESS)
	plate.Transparency = 1
	plate.CanCollide = false
	plate.CanTouch = false
	plate.CanQuery = false
	plate.Massless = true
	plate.Anchored = false
	plate.CastShadow = false
	plate:SetAttribute("DanFaceOverlay", true)
	plate.CFrame = head.CFrame * CFrame.new(0, PLATE_LIFT, -(head.Size.Z * 0.5 + PLATE_GAP))

	local decalOk = pcall(function()
		local decal = Instance.new("Decal")
		decal.Name = "DanFace"
		decal.Face = Enum.NormalId.Front
		decal.TextureContent = content
		decal.Parent = plate
	end)
	if not decalOk then
		local existing = plate:FindFirstChild("DanFace")
		if existing then
			existing:Destroy()
		end
		local gui = Instance.new("SurfaceGui")
		gui.Name = "DanFaceGui"
		gui.Face = Enum.NormalId.Front
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = 256
		gui.LightInfluence = 1
		gui.Adornee = plate
		local label = Instance.new("ImageLabel")
		label.Name = "DanFace"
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
	return plate
end

-- Dress --------------------------------------------------------------------
local function dress(model: Model)
	-- Never dress Jay
	if model.Name == "Jay" then
		warn("[DanAppearance] Refusing to dress Jay.")
		return
	end

	stripOverlay(model)
	restoreStock(model)

	local head = ensureHead(model)
	if not head or not model.Parent then
		warn("[DanAppearance] No Head on " .. model:GetFullName() .. ", face/colors partially skipped")
		-- Still try to un-gray whatever body exists
		unGrayBody(model, "DanFacePlate")
		applyBodyColors(model)
		disableAnimate(model)
		return
	end

	unGrayBody(model, "DanFacePlate")
	applyBodyColors(model)
	disableAnimate(model)

	local content = getFaceContent()
	if not content or not model.Parent or not head.Parent then
		warn("[DanAppearance] Face content unavailable; body colors applied but no face plate.")
		return
	end
	hideStockFace(head)
	buildPlate(head, content)
	print("[DanAppearance] Dressed " .. model:GetFullName() .. " (ungrayed + photo face " .. FACE_W .. "x" .. FACE_H .. ")")
end

-- Watch: ChildAdded + initial FindFirstChild + 1s poll (never block forever) --
print("[DanAppearance] Watching Workspace." .. danName .. " (Dan only; never Jay). Poll every " .. POLL_SEC .. "s.")

local dressed: { [Model]: boolean } = setmetatable({}, { __mode = "k" }) :: any

local function tryDress(inst: Instance)
	if not inst:IsA("Model") then
		return
	end
	if inst.Name ~= danName then
		return
	end
	if inst.Name == "Jay" then
		return
	end
	if dressed[inst] then
		return
	end
	dressed[inst] = true
	task.spawn(function()
		-- Give descendants a moment to arrive
		task.wait(0.15)
		if not inst.Parent then
			dressed[inst] = nil
			return
		end
		local ok, err = pcall(dress, inst)
		if not ok then
			warn("[DanAppearance] dress failed: " .. tostring(err))
			dressed[inst] = nil
		end
		-- Re-dress if Animate appears later
		inst.ChildAdded:Connect(function(c)
			if c.Name == "Animate" then
				task.defer(disableAnimate, inst)
			end
		end)
		-- Clear when removed so a replacement can be dressed
		inst.AncestryChanged:Connect(function()
			if not inst.Parent then
				stripOverlay(inst)
				dressed[inst] = nil
			end
		end)
	end)
end

-- Initial
do
	local existing = Workspace:FindFirstChild(danName)
	if existing then
		tryDress(existing)
	end
end

Workspace.ChildAdded:Connect(function(child)
	tryDress(child)
end)

-- Poll every 1s so we never block forever if Dan is missing at start
task.spawn(function()
	while true do
		task.wait(POLL_SEC)
		local existing = Workspace:FindFirstChild(danName)
		if existing and existing:IsA("Model") and not dressed[existing] then
			tryDress(existing)
		end
	end
end)
