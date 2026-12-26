--[[
	DanLookGuard (20 Hour Weeks)
	Locks Workspace.Dan to exactly how he looks in Studio before Play.
	Snapshots his parts/colors/clothing the moment the server starts, then
	reverts any recolor and removes any outfit/face/decal another script adds
	(e.g. leftover TwentyHours DanAppearance that paints him navy).
	Delete this script if you ever WANT a script to change Dan's look.
]]

local Workspace = game:GetService("Workspace")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")
local RunService = game:GetService("RunService")

local danName = "Dan"
pcall(function()
	local shared = ReplicatedStorage:FindFirstChild("20HoursDan")
	local cfgMod = shared and shared:FindFirstChild("Config")
	if cfgMod then
		local cfg = require(cfgMod)
		if type(cfg) == "table" and type(cfg.Workspace) == "table" and type(cfg.Workspace.DanModel) == "string" then
			danName = cfg.Workspace.DanModel
		end
	end
end)

-- 1) Kill known restyle scripts before they run (anything named like this except us)
local KILL_NAMES = { DanAppearance = true }
local function disableCulprits(root: Instance)
	for _, d in ipairs(root:GetDescendants()) do
		if d ~= script and (d:IsA("Script")) and KILL_NAMES[d.Name] then
			if d.Disabled then continue end -- rb35: already disabled, so warn only once per script (no behavior change)
			local src = ""
			pcall(function() src = (d :: any).Source end)
			if not string.find(src, "Placeholder", 1, true) then
				d.Disabled = true
				warn("[DanLookGuard] Disabled restyle script: " .. d:GetFullName())
			end
		end
	end
end
disableCulprits(ServerScriptService)
disableCulprits(Workspace)

local dan = Workspace:FindFirstChild(danName) or Workspace:WaitForChild(danName, 30)
if not dan then
	warn("[DanLookGuard] Workspace." .. danName .. " not found; nothing to guard")
	return
end

-- 2) Snapshot (synchronous, first thing)
local PART_PROPS = { "Color", "Material", "Transparency", "Reflectance" }
local MESH_PROPS = { "TextureID" }
local DECAL_PROPS = { "Texture", "Color3", "Transparency" }
local BODY_PROPS = { "HeadColor3", "LeftArmColor3", "RightArmColor3", "TorsoColor3", "LeftLegColor3", "RightLegColor3" }

local original: { [Instance]: { [string]: any } } = {}
local originalSet: { [Instance]: boolean } = {}
local originalParent: { [Instance]: Instance } = {}

local function propsFor(inst: Instance): { string }?
	if inst:IsA("MeshPart") then
		local t = table.clone(PART_PROPS)
		for _, p in ipairs(MESH_PROPS) do table.insert(t, p) end
		return t
	elseif inst:IsA("BasePart") then
		return PART_PROPS
	elseif inst:IsA("Decal") then -- includes Texture
		return DECAL_PROPS
	elseif inst:IsA("BodyColors") then
		return BODY_PROPS
	elseif inst:IsA("Shirt") then
		return { "ShirtTemplate", "Color3" }
	elseif inst:IsA("Pants") then
		return { "PantsTemplate", "Color3" }
	elseif inst:IsA("ShirtGraphic") then
		return { "Graphic", "Color3" }
	elseif inst:IsA("SpecialMesh") then
		return { "TextureId", "VertexColor" }
	end
	return nil
end

local function snap(inst: Instance)
	originalSet[inst] = true
	originalParent[inst] = inst.Parent
	local props = propsFor(inst)
	if props then
		local rec = {}
		for _, p in ipairs(props) do
			local ok, v = pcall(function() return (inst :: any)[p] end)
			if ok then rec[p] = v end
		end
		original[inst] = rec
	end
end

for _, d in ipairs(dan:GetDescendants()) do
	snap(d)
end

-- 3) Revert helpers
local reverting = false
local function restore(inst: Instance)
	local rec = original[inst]
	if not rec then return end
	reverting = true
	for p, v in pairs(rec) do
		pcall(function()
			if (inst :: any)[p] ~= v then (inst :: any)[p] = v end
		end)
	end
	reverting = false
end

local function hook(inst: Instance)
	local rec = original[inst]
	if not rec then return end
	for p in pairs(rec) do
		local ok, sig = pcall(function() return inst:GetPropertyChangedSignal(p) end)
		if ok and sig then
			sig:Connect(function()
				if not reverting then task.defer(restore, inst) end
			end)
		end
	end
end
for inst in pairs(original) do hook(inst) end

-- Visual things another script might ADD to Dan
local VISUAL_CLASSES = {
	"Decal", "Texture", "SurfaceGui", "BillboardGui", "BodyColors", "Shirt", "Pants",
	"ShirtGraphic", "SurfaceAppearance", "Highlight", "SelectionBox", "Accessory",
}
local OUTFIT_NAME = { "Tee", "Shirt", "Face", "Wrist", "Short", "Sleeve", "Collar", "Logo",
	"Hair", "Eye", "Brow", "Mouth", "Nose", "Pants", "Trouser", "Outfit", "Polo", "Badge", "Band", "Plate" }

local function isAddedVisual(inst: Instance): boolean
	for _, c in ipairs(VISUAL_CLASSES) do
		if inst:IsA(c) then return true end
	end
	if inst:IsA("BasePart") then
		-- Carried players are welded, not parented under Dan, so parts added here are outfit pieces
		for _, n in ipairs(OUTFIT_NAME) do
			if string.find(inst.Name, n, 1, true) then return true end
		end
	end
	return false
end

local function handleAdded(inst: Instance)
	if originalSet[inst] then
		-- An original came back (e.g. re-parented); re-assert its look
		task.defer(restore, inst)
		return
	end
	if isAddedVisual(inst) then
		task.defer(function()
			if inst.Parent and not originalSet[inst] then
				inst:Destroy()
			end
		end)
	end
end
dan.DescendantAdded:Connect(handleAdded)

-- If something removes an original visual (ApplyDescription swaps clothing/BodyColors), put it back
dan.DescendantRemoving:Connect(function(inst)
	if original[inst] and (inst:IsA("BodyColors") or inst:IsA("Clothing") or inst:IsA("ShirtGraphic")
		or inst:IsA("Decal") or inst:IsA("SurfaceAppearance")) then
		local parent = originalParent[inst]
		task.defer(function()
			if inst.Parent == nil and parent and parent:IsDescendantOf(dan) then
				pcall(function() inst.Parent = parent end)
				restore(inst)
			end
		end)
	end
end)

-- 4) Safety net: sweep often at start, then slower
local function sweep()
	for inst in pairs(original) do
		if inst.Parent then restore(inst) end
	end
	for _, d in ipairs(dan:GetDescendants()) do
		if not originalSet[d] and isAddedVisual(d) then d:Destroy() end
	end
end

task.spawn(function()
	local t0 = os.clock()
	while dan.Parent do
		sweep()
		disableCulprits(ServerScriptService)
		if os.clock() - t0 < 30 then task.wait(0.25) else task.wait(2) end
	end
end)

print("[DanLookGuard] Locked Workspace." .. danName .. " to its Studio look")
