-- Sam Greenslade NPC: 5 items unlock final cigar quest; cigar => RAC keycard
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")
local Workspace = game:GetService("Workspace")

local Modules = ReplicatedStorage:WaitForChild("JayModules")
local Items = require(Modules:WaitForChild("Items"))
local Remotes = require(Modules:WaitForChild("Remotes"))

local TAG = "SamGreenslade"

local Run = require(Modules:WaitForChild("RacRun"))
local delivered = {}
local recovered = {}

local function publish()
	local count = Run.count(delivered, Items.SamQuest)
	local ready = count == #Items.SamQuest
	Workspace:SetAttribute("SamDeliveries", count)
	Workspace:SetAttribute("RacKeyIssued", delivered[Items.FinalQuest] == true)
	Workspace:SetAttribute("SamRecovery", next(recovered) ~= nil)
	for _, p in ipairs(Players:GetPlayers()) do
		p:SetAttribute("JayFinalQuest", ready)
	end
end

-- A departing or eliminated partner cannot take a unique item out of the run.
-- Keep only items actually in that inventory. Normal drops stay where they landed.
local function recover(player)
	local inv = _G.JayInventory
	if not inv or not player:FindFirstChild("JayInventory") or Workspace:GetAttribute("RACExitUnlocked") then return end
	local slots, sel = inv.GetSlots(player)
	local changed = false
	for i, id in ipairs(slots) do
		if not delivered[id] and (Items.IsSamQuest(id) or Items.IsFinalQuest(id) or id == Items.RACKeycard or id == Items.UpstairsKey) then
			recovered[id] = true
			slots[i] = ""
			changed = true
		end
	end
	if changed then
		if player.Parent == Players and player:GetAttribute("RacEliminated") then inv.SetSlots(player, slots, sel) end
		publish()
		for _, other in ipairs(Players:GetPlayers()) do
			if other ~= player then Remotes.SamStatus:FireClient(other, "Sam has your partner's gear. Visit him with a free slot.") end
		end
	end
end

local function ensureSam()
	local existing = Workspace:FindFirstChild("SamGreenslade")
	if existing then
		CollectionService:AddTag(existing, TAG)
		if existing:IsA("Model") and not existing.PrimaryPart then
			existing.PrimaryPart = existing:FindFirstChild("HumanoidRootPart")
				or existing:FindFirstChildWhichIsA("BasePart")
		end
		return existing
	end
	local tagged = CollectionService:GetTagged(TAG)
	if #tagged > 0 then
		return tagged[1]
	end
	-- Fallback only if Rojo model missing
	warn("[Sam] No Workspace.SamGreenslade — creating temporary placeholder")
	local model = Instance.new("Model")
	model.Name = "SamGreenslade"

	local hrp = Instance.new("Part")
	hrp.Name = "HumanoidRootPart"
	hrp.Size = Vector3.new(2, 2, 1)
	hrp.Anchored = true
	hrp.CanCollide = true
	hrp.Color = Color3.fromRGB(60, 100, 70)
	hrp.CFrame = CFrame.new(8, 3, 0)
	hrp.Parent = model

	local head = Instance.new("Part")
	head.Name = "Head"
	head.Size = Vector3.new(1.2, 1.2, 1.2)
	head.Anchored = true
	head.CanCollide = false
	head.Color = Color3.fromRGB(255, 214, 170)
	head.CFrame = hrp.CFrame * CFrame.new(0, 1.6, 0)
	head.Parent = model

	local hum = Instance.new("Humanoid")
	hum.DisplayName = "Sam Greenslade"
	hum.MaxHealth = 100
	hum.Health = 100
	hum.Parent = model

	local nameGui = Instance.new("BillboardGui")
	nameGui.Name = "NameTag"
	nameGui.Size = UDim2.fromOffset(160, 40)
	nameGui.StudsOffset = Vector3.new(0, 2.5, 0)
	nameGui.AlwaysOnTop = true
	nameGui.LightInfluence = 1
	nameGui.Parent = head
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBold
	label.TextSize = 16
	label.TextColor3 = Color3.new(1, 1, 1)
	label.TextStrokeTransparency = 0.5
	label.Text = "Sam Greenslade"
	label.Parent = nameGui

	model.PrimaryPart = hrp
	CollectionService:AddTag(model, TAG)
	model.Parent = Workspace
	print("[Sam] Spawned placeholder — replace with your GLB and keep tag SamGreenslade")
	return model
end

local function getPromptPart(sam)
	if sam:IsA("BasePart") then
		return sam
	end
	return sam:FindFirstChild("HumanoidRootPart")
		or sam.PrimaryPart
		or sam:FindFirstChildWhichIsA("BasePart", true)
end

local function setupSam(sam)
	if sam:GetAttribute("JaySamReady") then
		return
	end
	sam:SetAttribute("JaySamReady", true)
	local part = getPromptPart(sam)
	if not part then
		return
	end

	local prompt = part:FindFirstChild("SamPrompt") or Instance.new("ProximityPrompt")
	prompt.Name = "SamPrompt"
	prompt.ActionText = "Talk / give item"
	prompt.ObjectText = "Sam Greenslade"
	prompt.HoldDuration = 0.15
	prompt.MaxActivationDistance = 12
	prompt.RequiresLineOfSight = false
	prompt.Parent = part

	prompt.Triggered:Connect(function(player)
		local inv = _G.JayInventory
		if not inv or player:GetAttribute("RacEliminated") or Workspace:GetAttribute("RacEndingActive") then
			return
		end
		local slots, sel = inv.GetSlots(player)
		local itemId = slots[sel]
		local n = Run.count(delivered, Items.SamQuest)
		local total = #Items.SamQuest
		local finalUnlocked = n >= total
		local cigarDone = delivered[Items.FinalQuest] == true

		local function tellHint()
			local text = if cigarDone then "Use the RAC keycard at the front doors."
				elseif inv.HasItem(player, Items.FinalQuest) then "Select Joe's cigar and give it to Sam."
				elseif Workspace:GetAttribute("RacCigarGateOpen") then "Choose carefully upstairs. Bring the real cigar back to Sam."
				else "The brass key opens the cigar room upstairs. Bring the real one back."
			Remotes.SamStatus:FireClient(player, text)
		end

		if itemId and Items.IsSamQuest(itemId) and not delivered[itemId] then
			local last = n + 1 == total
			if last then
				local nextSlots = Run.exchange(slots, sel, itemId, Items.CigarRoomKey)
				if not nextSlots then return end
				inv.SetSlots(player, nextSlots, sel)
				player:SetAttribute("HasCigarRoomKey", true)
			elseif not inv.RemoveItem(player, itemId) then return end
			delivered[itemId] = true
			publish()
			local msg = if last then ("%d/%d · Brass key received. Open the cigar room upstairs."):format(total, total)
				else ("Sam took %s (%d/%d)"):format(Items.Labels[itemId] or itemId, n + 1, total)
			Remotes.SamStatus:FireAllClients(msg)
			return
		end
		if Items.IsFinalQuest(itemId) and finalUnlocked and not cigarDone then
			local nextSlots = Run.exchange(slots, sel, itemId, Items.RACKeycard)
			if not nextSlots then return end
			inv.SetSlots(player, nextSlots, sel)
			delivered[itemId] = true
			publish()
			Remotes.SamStatus:FireAllClients("RAC keycard received. Get to the front doors.")
			return
		end
		local id = next(recovered)
		if id then
			if inv.GiveItem(player, id) then
				recovered[id] = nil
				publish()
				Remotes.SamStatus:FireClient(player, "Sam returned " .. (Items.Labels[id] or id))
			else
				Remotes.SamStatus:FireClient(player, "Free a slot for your partner's gear.")
			end
		elseif finalUnlocked then
			tellHint()
		else
			local missing = {}
			for _, key in ipairs(Items.SamQuest) do
				if not delivered[key] then table.insert(missing, Items.Labels[key] or key) end
			end
			Remotes.SamStatus:FireClient(player, "Sam still needs " .. table.concat(missing, ", ") .. ".")
		end
	end)
end

local function onPlayer(player)
	player:SetAttribute("JayFinalQuest", Run.count(delivered, Items.SamQuest) == #Items.SamQuest)
	player:GetAttributeChangedSignal("RacEliminated"):Connect(function()
		if player:GetAttribute("RacEliminated") then recover(player) end
	end)
end
Players.PlayerAdded:Connect(onPlayer)
for _, player in ipairs(Players:GetPlayers()) do onPlayer(player) end
Players.PlayerRemoving:Connect(recover)
publish()

local sam = ensureSam()
setupSam(sam)

CollectionService:GetInstanceAddedSignal(TAG):Connect(function(inst)
	setupSam(inst)
end)

print("[Sam] Ready — 5 items unlock Joe's cigar finale")
