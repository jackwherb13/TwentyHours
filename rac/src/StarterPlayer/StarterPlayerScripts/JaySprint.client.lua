-- Shift to sprint. WalkSpeed 16, sprint 24.
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local player = Players.LocalPlayer
local Config = require(ReplicatedStorage:WaitForChild("JayModules"):WaitForChild("Config"))

local WALK = Config.WalkSpeed or 16
local SPRINT = Config.ChaseSpeed or 24

local sprinting = false

local function humanoid()
	local char = player.Character
	return char and char:FindFirstChildOfClass("Humanoid")
end

local function apply()
	local hum = humanoid()
	if not hum then
		return
	end
	-- Don't override hide / capture locks
	if hum.WalkSpeed == 0 or hum.PlatformStand then
		return
	end
	hum.WalkSpeed = sprinting and SPRINT or WALK
end

UserInputService.InputBegan:Connect(function(input, processed)
	if processed then
		return
	end
	if input.KeyCode == Enum.KeyCode.LeftShift or input.KeyCode == Enum.KeyCode.RightShift then
		sprinting = true
		apply()
	end
end)

UserInputService.InputEnded:Connect(function(input)
	if input.KeyCode == Enum.KeyCode.LeftShift or input.KeyCode == Enum.KeyCode.RightShift then
		sprinting = false
		apply()
	end
end)

player.CharacterAdded:Connect(function(char)
	sprinting = false
	local hum = char:WaitForChild("Humanoid", 8)
	if hum then
		hum.WalkSpeed = WALK
	end
	-- Make sure default Roblox controls stay enabled
	task.defer(function()
		local ps = player:FindFirstChild("PlayerScripts")
		local pm = ps and ps:FindFirstChild("PlayerModule")
		if pm then
			local ok, module = pcall(require, pm)
			if ok and module and module.GetControls then
				local controls = module:GetControls()
				if controls and controls.Enable then
					controls:Enable()
				end
			end
		end
	end)
end)

if player.Character then
	local hum = player.Character:FindFirstChildOfClass("Humanoid")
	if hum then
		hum.WalkSpeed = WALK
	end
end
