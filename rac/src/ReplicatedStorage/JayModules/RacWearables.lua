-- ModuleScript: ReplicatedStorage/JayModules/RacWearables
-- helmet PaulsHelmet: generic "wearable" helper (server only), reusable for later wearables (e.g. a torso jersey).
-- A wearable is an item model (ItemModels.Build) welded to a body part so every player sees it.
--   RacWearables.Wear(player, itemId, opts)   opts = { slot = "Head"|"Torso", offset = CFrame?, name = string? }
--   RacWearables.Remove(player, itemId, why)  -> true if something was removed
--   RacWearables.RemoveAll(player, why)
--   RacWearables.IsWorn(player, itemId) / RacWearables.GetWorn(player, itemId) / RacWearables.ListWorn(player)
-- Worn state is mirrored to the Player attribute "RacWorn_<itemId>" (replicated, readable by the client).
-- Wearables are removed automatically on Humanoid.Died and when the character is removed/replaced.
-- No Lights, no Neon, no "door" in any name.

local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local RacWearables = {}

if not RunService:IsServer() then
	return RacWearables
end

local ItemModels = require(ReplicatedStorage:WaitForChild("JayModules"):WaitForChild("ItemModels"))

local ATTR_PREFIX = "RacWorn_"
local worn = {} -- [Player] = { [itemId] = { model = Model, slot = string, char = Model } }
local hookedChars = setmetatable({}, { __mode = "k" })

local function bodyPartFor(char, slot)
	if slot == "Head" then
		return char:FindFirstChild("Head")
	end
	if slot == "Torso" then
		return char:FindFirstChild("UpperTorso") or char:FindFirstChild("Torso")
	end
	return char:FindFirstChild(slot)
end

local function defaultOffset(slot, body, model)
	if slot == "Head" then
		-- centre the wearable on the head, slightly up so it sits like a helmet
		return CFrame.new(0, body.Size.Y * 0.08, 0)
	end
	return CFrame.new()
end

function RacWearables.AttrName(itemId)
	return ATTR_PREFIX .. tostring(itemId)
end

function RacWearables.GetWorn(player, itemId)
	local t = worn[player]
	local rec = t and t[itemId]
	if rec and rec.model and rec.model.Parent then
		return rec.model
	end
	return nil
end

function RacWearables.IsWorn(player, itemId)
	return RacWearables.GetWorn(player, itemId) ~= nil
end

function RacWearables.ListWorn(player)
	local out = {}
	for id in pairs(worn[player] or {}) do
		if RacWearables.IsWorn(player, id) then
			table.insert(out, id)
		end
	end
	return out
end

function RacWearables.Remove(player, itemId, why)
	local t = worn[player]
	local rec = t and t[itemId]
	if t then
		t[itemId] = nil
	end
	local removed = false
	if rec and rec.model then
		removed = true
		pcall(function()
			rec.model:Destroy()
		end)
	end
	-- also sweep a stray copy left on the character (e.g. after a script reload)
	local char = player.Character
	if char then
		for _, c in ipairs(char:GetChildren()) do
			if c:GetAttribute("RacWornItem") == itemId then
				removed = true
				c:Destroy()
			end
		end
	end
	if player.Parent then
		player:SetAttribute(ATTR_PREFIX .. itemId, nil)
	end
	return removed
end

function RacWearables.RemoveAll(player, why)
	local ids = {}
	for id in pairs(worn[player] or {}) do
		table.insert(ids, id)
	end
	local n = 0
	for _, id in ipairs(ids) do
		if RacWearables.Remove(player, id, why) then
			n += 1
		end
	end
	return n
end

local function hookCharacter(player, char)
	if hookedChars[char] then
		return
	end
	hookedChars[char] = true
	local hum = char:FindFirstChildOfClass("Humanoid") or char:WaitForChild("Humanoid", 8)
	if hum then
		hum.Died:Connect(function()
			RacWearables.RemoveAll(player, "death")
		end)
	end
	char.AncestryChanged:Connect(function(_, parent)
		if parent == nil then
			RacWearables.RemoveAll(player, "character_removed")
		end
	end)
end

function RacWearables.Wear(player, itemId, opts)
	opts = opts or {}
	local slot = opts.slot or "Head"
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not char or not hum or hum.Health <= 0 then
		return nil, "no_character"
	end
	local body = bodyPartFor(char, slot)
	if not body or not body:IsA("BasePart") then
		return nil, "no_body_part_" .. tostring(slot)
	end
	hookCharacter(player, char)
	RacWearables.Remove(player, itemId, "replace")

	local okBuild, model = pcall(ItemModels.Build, itemId)
	if not okBuild or not model then
		return nil, "build_failed:" .. tostring(model)
	end
	local handle = model.PrimaryPart or model:FindFirstChild("Handle")
	if not handle or not handle:IsA("BasePart") then
		model:Destroy()
		return nil, "no_handle"
	end

	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("Light") then
			d:Destroy()
		elseif d:IsA("BasePart") then
			d.Anchored = false
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
			d.Massless = true
			if d.Material == Enum.Material.Neon then
				d.Material = Enum.Material.SmoothPlastic
			end
		end
	end

	local offset = opts.offset or defaultOffset(slot, body, model)
	local target = body.CFrame * offset
	local delta = target * handle.CFrame:Inverse()
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") then
			d.CFrame = delta * d.CFrame
		end
	end
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") and d ~= handle then
			local w = Instance.new("WeldConstraint")
			w.Name = "RacWornInnerWeld"
			w.Part0 = handle
			w.Part1 = d
			w.Parent = handle
		end
	end
	local hw = Instance.new("WeldConstraint")
	hw.Name = "RacWornBodyWeld"
	hw.Part0 = body
	hw.Part1 = handle
	hw.Parent = handle

	model.Name = opts.name or ("RacWorn_" .. itemId)
	model:SetAttribute("RacWornItem", itemId)
	model:SetAttribute("RacWornSlot", slot)
	model.Parent = char

	worn[player] = worn[player] or {}
	worn[player][itemId] = { model = model, slot = slot, char = char }
	player:SetAttribute(ATTR_PREFIX .. itemId, true)
	return model
end

-- clear bookkeeping when a player leaves
game:GetService("Players").PlayerRemoving:Connect(function(player)
	worn[player] = nil
end)

return RacWearables
