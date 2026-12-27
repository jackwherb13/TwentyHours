-- Force spawn onto Gabe's pad. Short snap burst, then leave movement alone.
local Players = game:GetService("Players")

local PAD = Vector3.new(-5.6, 0.184, 19.7)
local NAME = "JayPlayerSpawn"

local function ensurePad()
	for _, inst in workspace:GetDescendants() do
		if inst:IsA("SpawnLocation") and inst.Name ~= NAME then
			inst.Enabled = false
			inst.Neutral = false
		end
	end

	local pad = workspace:FindFirstChild(NAME)
	if not pad then
		pad = Instance.new("SpawnLocation")
		pad.Name = NAME
		pad.Size = Vector3.new(4, 1, 4)
		pad.Anchored = true
		pad.Transparency = 1
		pad.Parent = workspace
	end
	pad.Enabled = true
	pad.Neutral = true
	pad.Duration = 0
	pad.CanCollide = false
	pad.CFrame = CFrame.new(PAD)
	return pad
end

local pad = ensurePad()
print("[JaySpawn] Pad at", pad.Position)

local function standCFrame(hum, hrp)
	local hip = (hum and hum.HipHeight or 2) + (hrp.Size.Y * 0.5) + 1
	return CFrame.new(PAD + Vector3.new(0, hip, 0))
end

local function free(hum, hrp)
	if hrp then
		hrp.Anchored = false
		hrp.AssemblyLinearVelocity = Vector3.zero
		hrp.AssemblyAngularVelocity = Vector3.zero
	end
	if hum then
		hum.PlatformStand = false
		hum.Sit = false
		hum.AutoRotate = true
		if hum.WalkSpeed < 1 then
			hum.WalkSpeed = 16
		end
	end
end

local function snap(char)
	local hrp = char:WaitForChild("HumanoidRootPart", 10)
	local hum = char:FindFirstChildOfClass("Humanoid")
	if not hrp then
		return
	end
	local goal = standCFrame(hum, hrp)
	-- Burst: beat default sky spawn, but stop quickly so WASD works.
	for _ = 1, 8 do
		if not char.Parent then
			return
		end
		hrp.CFrame = goal
		free(hum, hrp)
		task.wait(0.03)
	end
	print("[JaySpawn] Snapped to", hrp.Position)
end

local function hook(player)
	player.RespawnLocation = pad
	player.CharacterAdded:Connect(function(char)
		print("[JaySpawn] CharacterAdded", player.Name)
		task.spawn(snap, char)
	end)
	if player.Character then
		task.spawn(snap, player.Character)
	end
end

Players.PlayerAdded:Connect(hook)
for _, player in Players:GetPlayers() do
	hook(player)
end
