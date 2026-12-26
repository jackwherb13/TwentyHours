-- Script: ReplicatedStorage/JayModules/RacInventory (Server)
-- Permanent left-hand candle welded to LeftHand (R15) or Left Arm (R6) on every CharacterAdded.
-- Survives death/respawn, cannot be unequipped/dropped/stolen, and is visible to all players.
-- Also guards Backpack against stray Roblox Tools exceeding the 2-slot cap.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

if not RunService:IsServer() then
	return
end

local JayModules = ReplicatedStorage:WaitForChild("JayModules")
local ItemModels = require(JayModules:WaitForChild("ItemModels"))
local Remotes = require(JayModules:WaitForChild("Remotes"))
local Logic = require(script:WaitForChild("Logic"))

local CANDLE_NAME = "Held_Candle" -- kept so NightLock, RacIntro, and RacGrinMan exemptions work automatically

local LIMB_WAIT = 5

-- Rig-aware: R15 uses LeftHand, R6 uses "Left Arm". Returns limb, isR15, limbName.
local function rigLeftLimb(character, hum)
	local isR15
	if hum and hum:IsA("Humanoid") then
		isR15 = hum.RigType ~= Enum.HumanoidRigType.R6
	else
		-- no Humanoid yet: decide from whichever limb is already there
		isR15 = character:FindFirstChild("Left Arm") == nil
	end
	return (isR15 and "LeftHand" or "Left Arm"), isR15
end

local function findLeftLimb(character, limbName)
	local limb = character:FindFirstChild(limbName)
	if limb and limb:IsA("BasePart") then
		return limb
	end
	return nil
end

-- Returns hand part, isR15, usedRootFallback
local function getLeftHand(character, hum, limbName, isR15)
	local limb = findLeftLimb(character, limbName)
	if not limb then
		local waited = character:WaitForChild(limbName, LIMB_WAIT)
		if waited and waited:IsA("BasePart") then
			limb = waited
		end
	end
	if limb then
		return limb, isR15, false
	end
	-- Last resort: weld to the root for now; watchCharacter re-welds when the real limb appears.
	local hrp = character:FindFirstChild("HumanoidRootPart") or character:WaitForChild("HumanoidRootPart", 3)
	if hrp and hrp:IsA("BasePart") then
		return hrp, isR15, true
	end
	return nil, isR15, false
end

local function offhandGripC0(isR15, handName)
	if handName == "HumanoidRootPart" then
		return CFrame.new(-1.35, 0.2, -1.1)
	end
	if isR15 then
		-- R15 LeftHand: +Y points up along forearm, -Z forward. Dish sits in left palm with wax/wick upright.
		return CFrame.new(0, -0.14, -0.24)
	end
	-- R6 Left Arm (2 studs tall, bottom at Y = -1): dish sits at bottom-front of left arm, wax/wick upright.
	return CFrame.new(0, -1.0, -0.35)
end

local function attachOffhandCandle(player, character, hum, limbName, isR15)
	if not character or not character.Parent then
		return nil, false
	end
	local existing = character:FindFirstChild(CANDLE_NAME)
	if existing and existing:GetAttribute("PermanentOffhand") == true then
		return existing, existing:GetAttribute("RootFallback") == true
	end
	if existing then
		existing:Destroy()
	end

	local hand, _, rootFallback = getLeftHand(character, hum, limbName, isR15)
	if not hand or not character.Parent then
		return nil, false
	end

	local model = ItemModels.Build("Candle")
	local handle = model.PrimaryPart or model:FindFirstChild("Handle")
	if not handle or not handle:IsA("BasePart") then
		model:Destroy()
		return
	end

	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") then
			d.Anchored = false
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
			d.Massless = true
		end
	end

	local weld = Instance.new("Weld")
	weld.Name = "OffhandCandleWeld"
	weld.Part0 = hand
	weld.Part1 = handle
	weld.C0 = offhandGripC0(isR15, hand.Name)
	weld.Parent = handle

	model.Name = CANDLE_NAME
	model:SetAttribute("IsCandle", true)
	model:SetAttribute("PermanentOffhand", true)
	model:SetAttribute("Offhand", "Left")
	model:SetAttribute("RootFallback", rootFallback)
	model.Parent = character

	print(string.format(
		"RACINV|CANDLE_ATTACH|%s|hand=%s|rig=%s",
		player.Name,
		hand.Name,
		isR15 and "R15" or "R6"
	))
	return model, rootFallback
end

-- Move a root-fallback candle onto the real left limb once it appears.
local function reweldToLimb(player, model, limb, isR15)
	local handle = model.PrimaryPart or model:FindFirstChild("Handle")
	local weld = handle and handle:FindFirstChild("OffhandCandleWeld")
	if not (handle and weld and weld:IsA("Weld")) then
		return false
	end
	weld.Part0 = limb
	weld.C0 = offhandGripC0(isR15, limb.Name)
	model:SetAttribute("RootFallback", false)
	print(string.format("RACINV|CANDLE_REWELD|%s|hand=%s|rig=%s", player.Name, limb.Name, isR15 and "R15" or "R6"))
	return true
end

local function watchCharacter(player, character)
	local dead = false
	local hum = character:WaitForChild("Humanoid", 8)
	if hum then
		hum.Died:Connect(function()
			dead = true
		end)
	end
	local limbName, isR15 = rigLeftLimb(character, hum)
	local limbWatch = nil

	local function stopLimbWatch()
		if limbWatch then
			limbWatch:Disconnect()
			limbWatch = nil
		end
	end

	local function tryReweld()
		if dead or not character.Parent then
			stopLimbWatch()
			return
		end
		local model = character:FindFirstChild(CANDLE_NAME)
		if not model or model:GetAttribute("RootFallback") ~= true then
			stopLimbWatch()
			return
		end
		local limb = findLeftLimb(character, limbName)
		if limb and reweldToLimb(player, model, limb, isR15) then
			stopLimbWatch()
		end
	end

	local function attach()
		local _, rootFallback = attachOffhandCandle(player, character, hum, limbName, isR15)
		if rootFallback and not limbWatch and not dead then
			limbWatch = character.ChildAdded:Connect(function(child)
				if child.Name == limbName then
					task.defer(tryReweld)
				end
			end)
			tryReweld() -- limb may have arrived between the wait timing out and this connection
		end
	end

	attach()

	-- Guard against anything removing or stealing the offhand candle while alive
	character.ChildRemoved:Connect(function(child)
		if dead or not character.Parent or not player.Parent then
			return
		end
		if child.Name == CANDLE_NAME then
			task.defer(function()
				if not dead and character.Parent and player.Parent and not character:FindFirstChild(CANDLE_NAME) then
					attach()
				end
			end)
		end
	end)
end

-- Safety net: if any external script ever puts a Roblox Tool straight into Backpack, enforce the 2-slot cap
local function watchBackpack(player, bp)
	bp.ChildAdded:Connect(function(child)
		if not child:IsA("Tool") then
			return
		end
		local itemId = child:GetAttribute("ItemId") or child.Name
		if Logic.isOffhandItem(itemId) then
			child:Destroy()
			return
		end
		local inv = _G.JayInventory
		if not (inv and inv.GiveItem) then
			-- inventory not ready: leave the Tool where it is
			print(string.format("RACINV|TOOL_KEPT|%s|%s|source=BackpackTool|inventory not ready", player.Name, tostring(itemId)))
			return
		end
		local ok, err = inv.GiveItem(player, itemId)
		if ok then
			child:Destroy() -- moved into a hotbar slot
			return
		end
		-- give failed (hands full, already have it, ...): never destroy the Tool
		if err == "Hotbar full" then
			print(string.format("RACINV|BLOCK_FULL|%s|%s|source=BackpackTool|err=%s|kept", player.Name, tostring(itemId), tostring(err)))
		else
			print(string.format("RACINV|TOOL_KEPT|%s|%s|source=BackpackTool|err=%s", player.Name, tostring(itemId), tostring(err)))
		end
		Remotes.SamStatus:FireClient(player, Logic.formatFullHint(err))
	end)
end

local function hookPlayer(player)
	player.CharacterAdded:Connect(function(character)
		task.spawn(watchCharacter, player, character)
	end)
	if player.Character then
		task.spawn(watchCharacter, player, player.Character)
	end

	local bp = player:FindFirstChildOfClass("Backpack")
	if bp then
		watchBackpack(player, bp)
	end
	player.ChildAdded:Connect(function(child)
		if child:IsA("Backpack") then
			watchBackpack(player, child)
		end
	end)
end

Players.PlayerAdded:Connect(hookPlayer)
for _, p in ipairs(Players:GetPlayers()) do
	hookPlayer(p)
end

print("RACINV|INIT|RacInventory offhand candle server ready")
