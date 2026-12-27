-- ModuleScript: ReplicatedStorage/JayModules/RacItemIcons
-- rbICON: 3D ViewportFrame item icons for the hotbar and the chest reveal reel.
-- RacItemIcons.Make(itemId, parent, opts) -> ViewportFrame or nil (nil = caller keeps its 2D icon).
--   opts.rotate = true  -> slowly spin the model (reel winning card only; hotbar stays static)
--   opts.size / opts.position / opts.anchorPoint / opts.zIndex -> optional ViewportFrame layout
-- The viewport lighting (Ambient / LightColor) lives on the ViewportFrame GUI only; no Light objects are made.
-- Never errors: every path is wrapped in pcall and returns nil on failure.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local RacItemIcons = {}

local Modules = ReplicatedStorage:WaitForChild("JayModules")

local templates: { [string]: Model } = {} -- itemId -> cleaned template model (never parented)
local noModel: { [string]: boolean } = {} -- itemId -> true when no real model exists (use 2D)
local itemModelsModule: any = nil

-- rbICON: per-id getter overrides. Return a Model, or nil to fall through to ItemModels.Build.
-- Each require is guarded; add a new item's custom builder here as one line.
local GETTERS: { [string]: () -> any } = {
	Volleyball = function() -- rbICON: worker 4's standalone builder (ItemModels also delegates to it)
		local folder = Modules:FindFirstChild("RacVolleyball")
		local mod = folder and folder:FindFirstChild("VolleyballModel")
		if mod then
			return require(mod).Build()
		end
		return nil
	end,
}

local function getItemModels()
	if itemModelsModule == nil then
		local ok, m = pcall(function()
			return require(Modules:WaitForChild("ItemModels", 5))
		end)
		itemModelsModule = (ok and type(m) == "table") and m or false
	end
	return itemModelsModule or nil
end

-- ItemModels.Build returns a plain grey 0.4 cube for unknown ids; treat that as "no model".
local function isPlaceholder(model: Model): boolean
	local parts = {}
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") then
			table.insert(parts, d)
		end
	end
	if #parts ~= 1 then
		return false
	end
	local p = parts[1]
	local s = p.Size
	local c = p.Color
	return p.Name == "Handle"
		and math.abs(s.X - 0.4) < 1e-3 and math.abs(s.Y - 0.4) < 1e-3 and math.abs(s.Z - 0.4) < 1e-3
		and math.abs(c.R * 255 - 180) < 1 and math.abs(c.G * 255 - 180) < 1 and math.abs(c.B * 255 - 180) < 1
end

local function buildModel(itemId: string): Model?
	local model = nil
	local getter = GETTERS[itemId]
	if getter then
		local ok, m = pcall(getter)
		if ok and typeof(m) == "Instance" and m:IsA("Model") then
			model = m
		end
	end
	if not model then
		local IM = getItemModels()
		if not IM or type(IM.Build) ~= "function" then
			return nil
		end
		local ok, m = pcall(IM.Build, itemId)
		if not ok or typeof(m) ~= "Instance" or not m:IsA("Model") then
			return nil
		end
		model = m
	end
	if isPlaceholder(model) then
		model:Destroy()
		return nil
	end
	-- strip scripts, prompts, sounds (and any Light, just in case)
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("LuaSourceContainer") or d:IsA("ProximityPrompt") or d:IsA("Sound") or d:IsA("Light") then
			d:Destroy()
		end
	end
	local anyPart = false
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") then
			anyPart = true
			d.Anchored = true
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
			d.CastShadow = false
		end
	end
	if not anyPart then
		model:Destroy()
		return nil
	end
-- rbICON: ItemModels positions pieces only through Weld C0 offsets (physics places them in the world).
	-- Anchored parts in a ViewportFrame are not moved by Welds, so bake each Weld's offset into the part CFrames.
	local joints = {}
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("JointInstance") and d.Part0 and d.Part1 then
			table.insert(joints, d)
		end
	end
	local root = model.PrimaryPart
	if not root then
		for _, d in ipairs(model:GetDescendants()) do
			if d:IsA("BasePart") then
				root = d
				break
			end
		end
	end
	if root and #joints > 0 then
		local placed = { [root] = true }
		local progress = true
		while progress do
			progress = false
			for _, j in ipairs(joints) do
				local p0, p1 = j.Part0, j.Part1
				if placed[p0] and not placed[p1] then
					p1.CFrame = p0.CFrame * j.C0 * j.C1:Inverse()
					placed[p1] = true
					progress = true
				elseif placed[p1] and not placed[p0] then
					p0.CFrame = p1.CFrame * j.C1 * j.C0:Inverse()
					placed[p0] = true
					progress = true
				end
			end
		end
	end
	model.Name = "RacIcon_" .. itemId
	return model
end

local function getTemplate(itemId: string): Model?
	local t = templates[itemId]
	if t then
		return t
	end
	if noModel[itemId] then
		return nil
	end
	local m = buildModel(itemId)
	if m then
		templates[itemId] = m
		return m
	end
	noModel[itemId] = true
	return nil
end

-- True when a 3D model exists for this id (builds and caches the template on first call).
function RacItemIcons.HasModel(itemId)
	local ok, res = pcall(function()
		return type(itemId) == "string" and itemId ~= "" and getTemplate(itemId) ~= nil
	end)
	return ok and res == true
end

local function makeImpl(itemId, parent, opts)
	if type(itemId) ~= "string" or itemId == "" then
		return nil
	end
	opts = type(opts) == "table" and opts or {}
	local template = getTemplate(itemId)
	if not template then
		return nil
	end
	local model = template:Clone()

	local vp = Instance.new("ViewportFrame")
	vp.Name = "RacIcon3D"
	vp.BackgroundTransparency = 1
	vp.BorderSizePixel = 0
	vp.Ambient = Color3.fromRGB(175, 175, 180)
	vp.LightColor = Color3.fromRGB(255, 250, 240)
	vp.LightDirection = Vector3.new(-0.6, -1, -0.8)
	vp.Size = opts.size or UDim2.fromScale(1, 1)
	if opts.position then
		vp.Position = opts.position
	end
	if opts.anchorPoint then
		vp.AnchorPoint = opts.anchorPoint
	end
	if opts.zIndex then
		vp.ZIndex = opts.zIndex
	end
	vp:SetAttribute("RacIconItem", itemId)

	local world = Instance.new("WorldModel")
	world.Name = "RacIconWorld"
	world.Parent = vp
	model.Parent = world

	local cam = Instance.new("Camera")
	cam.Name = "RacIconCamera"
	cam.FieldOfView = 30
	local boxCF, boxSize = model:GetBoundingBox()
	local center = boxCF.Position
	local radius = math.max(boxSize.Magnitude * 0.5, 0.05)
	local dist = radius / math.sin(math.rad(cam.FieldOfView * 0.5)) * 1.08
	local dir = Vector3.new(0.85, 0.55, 1).Unit -- pleasant 3/4 view from front-right and slightly above
	cam.CFrame = CFrame.lookAt(center + dir * dist, center)
	cam.Parent = vp
	vp.CurrentCamera = cam

	if parent then
		vp.Parent = parent
	end

	if opts.rotate == true then
		local pivot0 = model:GetPivot()
		local angle = 0
		local conn
		conn = RunService.RenderStepped:Connect(function(dt)
			if not vp.Parent or not model.Parent then
				if conn then
					conn:Disconnect()
					conn = nil
				end
				return
			end
			angle += dt * math.rad(40)
			model:PivotTo(CFrame.new(center) * CFrame.Angles(0, angle, 0) * CFrame.new(-center) * pivot0)
		end)
		vp.Destroying:Connect(function()
			if conn then
				conn:Disconnect()
				conn = nil
			end
		end)
	end

	return vp
end

function RacItemIcons.Make(itemId, parent, opts)
	local ok, vp = pcall(makeImpl, itemId, parent, opts)
	if ok and vp then
		return vp
	end
	if not ok then
		warn("RACICON|error|" .. tostring(itemId) .. "|" .. tostring(vp))
	end
	return nil
end

return RacItemIcons
