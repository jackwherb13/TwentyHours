-- ClientScript (RunContext=Client): ReplicatedStorage/JayModules/RacVolleyball/VolleyballClient
-- Handles click / tap / [F] throw input for the EPIC Volleyball item, procedural spike windup
-- animation, aim raycast, and subtle bottom-center hint (zero glow, no BillboardGui).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local player = Players.LocalPlayer
local Modules = ReplicatedStorage:WaitForChild("JayModules")
local stateFolder = ReplicatedStorage:WaitForChild("JayHotbarState", 30)
local remotesFolder = ReplicatedStorage:WaitForChild("RacVolleyballRemotes", 30)
local ThrowEvent = remotesFolder and remotesFolder:WaitForChild("ThrowVolleyball", 30)
if not (stateFolder and ThrowEvent) then
	return
end

local epicColor = Color3.fromRGB(166, 77, 255) -- Rarity.Tiers.EPIC (#A64DFF)
pcall(function()
	local boostFolder = Modules:FindFirstChild("RacBoostItems")
	local rarityMod = boostFolder and boostFolder:FindFirstChild("Rarity")
	if rarityMod then
		local Rarity = require(rarityMod)
		epicColor = Rarity.getColor(Rarity.getTier("Volleyball"))
	end
end)

local ITEM_ID = "Volleyball"
local COOLDOWN = 2.0
local WINDUP_TIME = 0.11
local FOLLOW_TIME = 0.14
local RECOVER_TIME = 0.14

local lastThrowAt = 0
local throwing = false

-- Subtle hint label (bottom-center, zero glow)
local playerGui = player:WaitForChild("PlayerGui")
local gui = Instance.new("ScreenGui")
gui.Name = "RacVolleyballHud"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.DisplayOrder = 18
gui.Parent = playerGui

local hint = Instance.new("TextLabel")
hint.Name = "ThrowHint"
hint.AnchorPoint = Vector2.new(0.5, 1)
hint.Position = UDim2.new(0.5, 0, 1, -104)
hint.Size = UDim2.fromOffset(340, 24)
hint.BackgroundTransparency = 1
hint.Font = Enum.Font.GothamBold
hint.TextSize = 14
hint.TextColor3 = epicColor
hint.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
hint.TextStrokeTransparency = 0.35
hint.Text = ""
hint.Visible = false
hint.Parent = gui

local function canThrowNow()
	if throwing then return false end
	if os.clock() - lastThrowAt < COOLDOWN then return false end
	if stateFolder:GetAttribute("SelectedItem") ~= ITEM_ID then return false end
	if ReplicatedStorage:GetAttribute("RacGameStarted") ~= true then return false end
	if Workspace:GetAttribute("RacEndingActive") == true or ReplicatedStorage:GetAttribute("RacEndingStarted") == true then
		return false
	end
	if player:GetAttribute("RacEliminated") == true or player:GetAttribute("DanControlsLocked") == true then
		return false
	end
	local cam = Workspace.CurrentCamera
	if cam and cam.CameraType == Enum.CameraType.Scriptable then
		return false
	end
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not hum or hum.Health <= 0 then return false end
	if char:GetAttribute("JayCaptured") == true
		or char:GetAttribute("MonsterCaptured") == true
		or char:GetAttribute("DanCaptured") == true
	then
		return false
	end
	return true
end

local function computeAimPoint(screenPos)
	local cam = Workspace.CurrentCamera
	if not cam then return nil end
	local ray
	if screenPos then
		ray = cam:ViewportPointToRay(screenPos.X, screenPos.Y)
	else
		local vp = cam.ViewportSize
		ray = cam:ViewportPointToRay(vp.X * 0.5, vp.Y * 0.5)
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local ignore = {}
	if player.Character then table.insert(ignore, player.Character) end
	local avoidF = Workspace:FindFirstChild("DanAvoidZones")
	if avoidF then table.insert(ignore, avoidF) end
	params.FilterDescendantsInstances = ignore
	params.RespectCanCollide = true
	params.IgnoreWater = true
	local hit = Workspace:Raycast(ray.Origin, ray.Direction * 140, params)
	if hit then
		return hit.Position
	end
	return ray.Origin + ray.Direction * 90
end

local function findRightShoulder(char)
	if not char then return nil, false end
	local rUpper = char:FindFirstChild("RightUpperArm")
	local r15 = rUpper and rUpper:FindFirstChild("RightShoulder")
	if r15 and r15:IsA("Motor6D") then
		return r15, true
	end
	local torso = char:FindFirstChild("Torso")
	local r6 = torso and torso:FindFirstChild("Right Shoulder")
	if r6 and r6:IsA("Motor6D") then
		return r6, false
	end
	return nil, false
end

local function triggerThrow(screenPos)
	if not canThrowNow() then return end
	throwing = true
	lastThrowAt = os.clock()

	local char = player.Character
	local shoulder, isR15 = findRightShoulder(char)
	local origC0 = shoulder and shoulder.C0 or nil
	local windupRot = isR15
		and CFrame.Angles(math.rad(135), 0, math.rad(-18))
		or CFrame.Angles(0, 0, math.rad(135))
	local spikeRot = isR15
		and CFrame.Angles(math.rad(-25), 0, math.rad(10))
		or CFrame.Angles(0, 0, math.rad(-25))

	task.spawn(function()
		-- 1) Short spike windup
		local t0 = os.clock()
		while os.clock() - t0 < WINDUP_TIME do
			local a = math.clamp((os.clock() - t0) / WINDUP_TIME, 0, 1)
			if shoulder and shoulder.Parent and origC0 then
				shoulder.C0 = origC0:Lerp(origC0 * windupRot, a)
			end
			RunService.RenderStepped:Wait()
		end

		-- 2) Fire server-authoritative throw at spike apex
		local aim = computeAimPoint(screenPos)
		ThrowEvent:FireServer(aim)

		-- 3) Crisp spike follow-through
		local t1 = os.clock()
		while os.clock() - t1 < FOLLOW_TIME do
			local a = math.clamp((os.clock() - t1) / FOLLOW_TIME, 0, 1)
			if shoulder and shoulder.Parent and origC0 then
				shoulder.C0 = (origC0 * windupRot):Lerp(origC0 * spikeRot, a)
			end
			RunService.RenderStepped:Wait()
		end

		-- 4) Smooth recovery
		local t2 = os.clock()
		while os.clock() - t2 < RECOVER_TIME do
			local a = math.clamp((os.clock() - t2) / RECOVER_TIME, 0, 1)
			if shoulder and shoulder.Parent and origC0 then
				shoulder.C0 = (origC0 * spikeRot):Lerp(origC0, a)
			end
			RunService.RenderStepped:Wait()
		end
		if shoulder and shoulder.Parent and origC0 then
			shoulder.C0 = origC0
		end
		throwing = false
	end)
end

UserInputService.InputBegan:Connect(function(input, gameProcessed)
	if gameProcessed then return end
	if input.UserInputType == Enum.UserInputType.MouseButton1 then
		triggerThrow(nil)
	elseif input.KeyCode == Enum.KeyCode.F then
		triggerThrow(nil)
	end
end)

UserInputService.TouchTapInWorld:Connect(function(touchPos, processedByUI)
	if processedByUI then return end
	triggerThrow(touchPos)
end)

local hintAcc = 0
RunService.Heartbeat:Connect(function(dt)
	hintAcc += dt
	if hintAcc < 0.12 then return end
	hintAcc = 0
	local sel = stateFolder:GetAttribute("SelectedItem")
	if sel == ITEM_ID and ReplicatedStorage:GetAttribute("RacGameStarted") == true then
		local rem = COOLDOWN - (os.clock() - lastThrowAt)
		if rem > 0.05 then
			hint.Text = string.format("Volleyball ready in %.1fs", rem)
		else
			hint.Text = "EPIC Volleyball — Click / Tap / [F] to spike"
		end
		hint.Visible = true
	else
		hint.Visible = false
	end
end)
