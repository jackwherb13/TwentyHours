-- Sam Greenslade NPC: 5 items unlock final cigar quest; cigar => RAC keycard
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")
local Workspace = game:GetService("Workspace")

local Modules = ReplicatedStorage:WaitForChild("JayModules")
local Items = require(Modules:WaitForChild("Items"))
local Remotes = require(Modules:WaitForChild("Remotes"))

local TAG = "SamGreenslade"

local FINAL_HINT = "Joe Wirth left a cigar on the spot he played volleyball on during his time at George Mason"

-- per-player turned-in set
local turnedIn = {} -- [userId] = { [itemId]=true }

local function progress(player)
	local t = turnedIn[player.UserId]
	if not t then
		t = {}
		turnedIn[player.UserId] = t
	end
	return t
end

local function countDone(player)
	local t = progress(player)
	local n = 0
	for _, id in ipairs(Items.SamQuest) do
		if t[id] then
			n += 1
		end
	end
	return n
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
	prompt.ActionText = "Give item"
	prompt.ObjectText = "Sam Greenslade"
	prompt.HoldDuration = 0.15
	prompt.MaxActivationDistance = 12
	prompt.RequiresLineOfSight = false
	prompt.Parent = part

	prompt.Triggered:Connect(function(player)
		local inv = _G.JayInventory
		if not inv then
			return
		end
		local slots, sel = inv.GetSlots(player)
		local itemId = slots[sel]
		local t = progress(player)
		local n = countDone(player)
		local total = #Items.SamQuest
		local finalUnlocked = n >= total
		local cigarDone = t[Items.FinalQuest] == true

		local function tellHint()
			Remotes.SamStatus:FireClient(player, 'Sam: "' .. FINAL_HINT .. '"')
		end

		-- Talk to Sam with nothing selected / wrong item after unlock -> repeat hint
		if itemId == nil or itemId == "" then
			if finalUnlocked and not cigarDone then
				tellHint()
			else
				Remotes.SamStatus:FireClient(player, "Select an item in your hotbar first")
			end
			return
		end

		local label = Items.Labels[itemId] or itemId

		-- Final quest: Joe's cigar -> keycard
		if Items.IsFinalQuest(itemId) then
			if n < total then
				Remotes.SamStatus:FireClient(player, ("Bring Sam the other items first (%d/%d)"):format(n, total))
				return
			end
			if t[itemId] then
				Remotes.SamStatus:FireClient(player, "Sam already has Joe's cigar")
				return
			end
			if not inv.RemoveItem(player, itemId) then
				return
			end
			t[itemId] = true
			local ok = inv.GiveItem(player, Items.RACKeycard)
			if ok then
				Remotes.SamStatus:FireClient(player, "Sam took Joe's cigar and gave you the RAC keycard — exit the RAC")
			else
				Remotes.SamStatus:FireClient(player, "Hotbar full — free a slot for the keycard")
			end
			return
		end

		if not Items.IsSamQuest(itemId) then
			if finalUnlocked and not cigarDone then
				tellHint()
			else
				Remotes.SamStatus:FireClient(player, "Sam doesn't need that")
			end
			return
		end
		if t[itemId] then
			if finalUnlocked and not cigarDone then
				tellHint()
			else
				Remotes.SamStatus:FireClient(player, "Sam already has that")
			end
			return
		end

		if not inv.RemoveItem(player, itemId) then
			return
		end
		t[itemId] = true
		n = countDone(player)
		Remotes.SamStatus:FireClient(player, ("Sam took %s (%d/%d)"):format(label, n, total))

		if n >= total then
			player:SetAttribute("JayFinalQuest", true)
			-- rev 4 (Grok Bot, Dec 17 2026): Sam hands over Joe Wirth's Brass Key for the upstairs cigar room.
			-- The 5th item just left the hotbar, so slot 2 is free. The attribute is the fallback if the key
			-- cannot go into the hotbar, so the player can never be softlocked out of the cigar room.
			local keyId = Items.CigarRoomKey or "CigarRoomKey"
			local keyOk = inv.HasItem(player, keyId) or inv.GiveItem(player, keyId)
			player:SetAttribute("HasCigarRoomKey", true)
			if keyOk then
				Remotes.PickupNotify:FireClient(player, keyId)
				Remotes.SamStatus:FireClient(player, "Sam gave you Joe Wirth Brass Key - it opens the locked cigar room upstairs (all 5 items done)")
			else
				Remotes.SamStatus:FireClient(player, "Sam gives you Joe Wirth's Brass Key for the upstairs cigar room (your hotbar is full, but the key will still work)")
			end
			-- The location hint follows once the key line has been read
			task.delay(6.0, function()
				if player.Parent then
					tellHint()
				end
			end)
		end
	end)
end


local function resetQuestAttributes(player)
	player:SetAttribute("JayFinalQuest", false)
	player:SetAttribute("HasCigarRoomKey", false)
	player:SetAttribute("CigarRoomUnlocked", false)
end
Players.PlayerAdded:Connect(resetQuestAttributes)
for _, player in ipairs(Players:GetPlayers()) do
	resetQuestAttributes(player)
end

Players.PlayerRemoving:Connect(function(player)
	turnedIn[player.UserId] = nil
end)

local sam = ensureSam()
setupSam(sam)

CollectionService:GetInstanceAddedSignal(TAG):Connect(function(inst)
	setupSam(inst)
end)

print("[Sam] Ready — 5 items unlock Joe\'s cigar finale")
