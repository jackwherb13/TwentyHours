-- Backup WASD / jump. Rojo can wipe default PlayerModule; this keeps you movable.
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local player = Players.LocalPlayer
local Config = require(ReplicatedStorage:WaitForChild("JayModules"):WaitForChild("Config"))

local WALK = Config.WalkSpeed or 16
local PAD = Vector3.new(-5.6, 0.184, 19.7)

local function snapToPad(char)
	local humanoid = char:WaitForChild("Humanoid", 8)
	local hrp = char:WaitForChild("HumanoidRootPart", 8)
	if not hrp then
		return
	end
	local hip = (humanoid and humanoid.HipHeight or 2) + (hrp.Size.Y * 0.5) + 1
	local goal = CFrame.new(PAD + Vector3.new(0, hip, 0))
	for _ = 1, 10 do
		if not char.Parent then
			return
		end
		hrp.Anchored = false
		hrp.CFrame = goal
		if humanoid then
			humanoid.PlatformStand = false
			humanoid.WalkSpeed = math.max(humanoid.WalkSpeed, WALK)
		end
		task.wait(0.03)
	end
end


local SPRINT = Config.SprintSpeed or 24

local down = {
	[Enum.KeyCode.W] = false,
	[Enum.KeyCode.A] = false,
	[Enum.KeyCode.S] = false,
	[Enum.KeyCode.D] = false,
	[Enum.KeyCode.Up] = false,
	[Enum.KeyCode.Left] = false,
	[Enum.KeyCode.Down] = false,
	[Enum.KeyCode.Right] = false,
	[Enum.KeyCode.LeftShift] = false,
	[Enum.KeyCode.RightShift] = false,
	[Enum.KeyCode.Space] = false,
}

local function hum()
	local char = player.Character
	return char and char:FindFirstChildOfClass("Humanoid"), char and char:FindFirstChild("HumanoidRootPart")
end

UserInputService.InputBegan:Connect(function(input, processed)
	if processed then
		return
	end
	if down[input.KeyCode] ~= nil then
		down[input.KeyCode] = true
	end
end)

UserInputService.InputEnded:Connect(function(input)
	if down[input.KeyCode] ~= nil then
		down[input.KeyCode] = false
	end
end)

RunService.RenderStepped:Connect(function()
	local humanoid, hrp = hum()
	if not humanoid or not hrp then
		return
	end
	if humanoid.Health <= 0 or humanoid.PlatformStand or hrp.Anchored then
		return
	end
	if humanoid.WalkSpeed == 0 then
		return -- intentionally locked (hiding)
	end

	local sprinting = down[Enum.KeyCode.LeftShift] or down[Enum.KeyCode.RightShift]
	humanoid.WalkSpeed = sprinting and SPRINT or WALK

	local cam = workspace.CurrentCamera
	if not cam then
		return
	end
	local look = cam.CFrame.LookVector
	local right = cam.CFrame.RightVector
	look = Vector3.new(look.X, 0, look.Z)
	right = Vector3.new(right.X, 0, right.Z)
	if look.Magnitude > 0 then
		look = look.Unit
	end
	if right.Magnitude > 0 then
		right = right.Unit
	end

	local x = (down[Enum.KeyCode.D] and 1 or 0) + (down[Enum.KeyCode.Right] and 1 or 0)
		- (down[Enum.KeyCode.A] and 1 or 0) - (down[Enum.KeyCode.Left] and 1 or 0)
	local z = (down[Enum.KeyCode.W] and 1 or 0) + (down[Enum.KeyCode.Up] and 1 or 0)
		- (down[Enum.KeyCode.S] and 1 or 0) - (down[Enum.KeyCode.Down] and 1 or 0)

	local dir = right * x + look * z
	if dir.Magnitude > 0 then
		humanoid:Move(dir.Unit, false)
	else
		humanoid:Move(Vector3.zero, false)
	end

	if down[Enum.KeyCode.Space] and humanoid.FloorMaterial ~= Enum.Material.Air then
		humanoid.Jump = true
	end
end)

player.CharacterAdded:Connect(function(char)
	task.spawn(snapToPad, char)
	local humanoid = char:WaitForChild("Humanoid", 8)
	local hrp = char:WaitForChild("HumanoidRootPart", 8)
	if humanoid then
		humanoid.WalkSpeed = WALK
		humanoid.PlatformStand = false
		humanoid.AutoRotate = true
	end
	if hrp then
		hrp.Anchored = false
	end
	print("[JayControls] ready — WASD + Shift sprint + Space jump")
end)

print("[JayControls] loaded")
