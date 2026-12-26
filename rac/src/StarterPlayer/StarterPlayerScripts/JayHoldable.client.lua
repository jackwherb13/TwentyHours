-- LocalScript: show 3D prop in hand for selected hotbar item
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Modules = ReplicatedStorage:WaitForChild("JayModules")
local ItemModels = require(Modules:WaitForChild("ItemModels"))

local player = Players.LocalPlayer
local stateFolder = ReplicatedStorage:WaitForChild("JayHotbarState")

local heldModel = nil
local heldId = nil

local heldOnRoot = false -- true while the held prop is welded to HumanoidRootPart because the real hand wasn't there yet
local handWatch = nil

local function realHand(character)
	if not character then
		return nil
	end
	local rh = character:FindFirstChild("RightHand")
	if rh and rh:IsA("BasePart") then
		return rh
	end
	local ra = character:FindFirstChild("Right Arm")
	if ra and ra:IsA("BasePart") then
		return ra
	end
	return nil
end

local function getHand(character)
	if not character then
		return nil
	end
	return realHand(character) or character:FindFirstChild("HumanoidRootPart")
end

local function stopHandWatch()
	if handWatch then
		handWatch:Disconnect()
		handWatch = nil
	end
end

local function clear()
	if heldModel then
		heldModel:Destroy()
	end
	heldModel = nil
	heldId = nil
	heldOnRoot = false
	stopHandWatch()
end

local function gripFor(itemId, isR15)
	if itemId == "Candle" then -- handheld candle (was the flashlight)
		if isR15 then
			return CFrame.new(0, -0.1, -0.2) * CFrame.Angles(math.rad(-90), 0, 0)
		end
		return CFrame.new(0, -1, 0) * CFrame.Angles(math.rad(-90), math.rad(90), 0)
	end
	if itemId == "Bennet" then
		-- cradle: lying across palms, face up
		return CFrame.new(0.1, -0.15, -0.35) * CFrame.Angles(math.rad(10), math.rad(90), math.rad(0))
	end
	if itemId == "RACKeycard" then
		return CFrame.new(0.1, -0.1, -0.3) * CFrame.Angles(math.rad(0), math.rad(90), math.rad(90))
	end
	-- default
	if isR15 then
		return CFrame.new(0, -0.15, -0.25) * CFrame.Angles(math.rad(-20), 0, 0)
	end
	return CFrame.new(0, -1, -0.5)
end

local function equip(itemId)
	if itemId == nil or itemId == "" or itemId == "Candle" or itemId == "Flashlight" then
		-- Candle lives permanently on the left hand (server-attached Held_Candle); right hand holds regular slot items only
		clear()
		return
	end
	if heldId == itemId and heldModel and heldModel.Parent then
		return
	end
	clear()
	local character = player.Character
	local hand = getHand(character)
	if not hand then
		return
	end
	local model = ItemModels.Build(itemId)
	local handle = model.PrimaryPart
	if not handle then
		model:Destroy()
		return
	end
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") then
			d.Anchored = false
			d.CanCollide = false
			d.Massless = true
		end
	end
	local isR15 = hand.Name ~= "Right Arm"
	heldOnRoot = hand.Name == "HumanoidRootPart"
	local w = Instance.new("Weld")
	w.Part0 = hand
	w.Part1 = handle
	w.C0 = gripFor(itemId, isR15)
	w.Parent = handle
	model.Name = "Held_" .. itemId
	model.Parent = character
	heldModel = model
	heldId = itemId

	-- Flashlight beam attachment for JayFlashlight script via attribute
	model:SetAttribute("IsCandle", itemId == "Candle")

	if heldOnRoot then
		-- welded to the root for now: re-weld onto the real right hand/arm as soon as it is added
		stopHandWatch()
		local function reweld()
			if heldOnRoot and heldModel and realHand(player.Character) then
				local id = heldId
				clear() -- also disconnects this watch
				equip(id)
			end
		end
		handWatch = character.ChildAdded:Connect(function(child)
			if child.Name == "RightHand" or child.Name == "Right Arm" then
				task.defer(reweld)
			end
		end)
		task.defer(reweld)
	end
end

local function sync()
	equip(stateFolder:GetAttribute("SelectedItem"))
end

stateFolder:GetAttributeChangedSignal("SelectedItem"):Connect(sync)
player.CharacterAdded:Connect(function()
	clear()
	task.wait(0.25)
	sync()
end)

-- Safety net only (equip/clear are driven by the SelectedItem and CharacterAdded events), so check at 10 Hz.
local holdableAcc = 0
RunService.Heartbeat:Connect(function(dt)
	holdableAcc += dt
	if holdableAcc < 0.1 then
		return
	end
	holdableAcc = 0
	local want = stateFolder:GetAttribute("SelectedItem")
	if typeof(want) == "string" and want ~= "" and want ~= "Candle" and want ~= "Flashlight" then
		if not heldModel or not heldModel.Parent or heldId ~= want then
			equip(want)
		end
	elseif heldModel then
		clear()
	end
end)

sync()
