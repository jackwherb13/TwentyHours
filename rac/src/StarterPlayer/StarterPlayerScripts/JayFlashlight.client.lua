-- LocalScript: permanent left-hand offhand candle (always lit, no toggle).
-- The candle gives a short-range warm glow around the player, with flicker. No beam, no projected disc.
-- The flame (ParticleEmitter) and the light live on an invisible part parented to the camera, named
-- "JayFlashlightBeam" (kept so NightLock & RacGrinMan exemptions still cover it). They follow the left-hand Held_Candle flame point.
local RunService = game:GetService("RunService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local player = Players.LocalPlayer
local Config = require(ReplicatedStorage:WaitForChild("JayModules"):WaitForChild("Config"))
local FL = Config.Flashlight or {}

local RANGE = 26 -- glow fades out by ~26 studs (candle-range pass Dec 23 2026: was 13, "make it so the light reaches further")
local BRIGHTNESS = 3.0 -- tuned for Exposure -1.5 (was 2.2; raised so the farther edge is visible, still a dim candle)
local SHADOWS = FL.Shadows ~= false
local COLOR = Color3.fromRGB(255, 170, 90)
local FLICKER = 0.2 -- +/-20% brightness at rest
local RANGE_WOBBLE = 1.2 -- studs (scaled with RANGE, was 0.6 at RANGE 13)

local rig -- invisible anchored part under the camera
local glow, flame, smoke
local flameLevel = 1 -- always lit while alive
local lastClock = os.clock()
local seed = math.random() * 100

local function alive()
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	return hum ~= nil and hum.Health > 0
end

local function findFlamePoint()
	local char = player.Character
	local held = char and (char:FindFirstChild("Held_Candle") or char:FindFirstChild("Held_Flashlight"))
	if held then
		local a = held:FindFirstChild("FlameAnchor", true)
		if a and a:IsA("Attachment") then
			return a.WorldPosition, a.WorldCFrame
		end
	end
	local hand = char and (char:FindFirstChild("LeftHand") or char:FindFirstChild("Left Arm"))
	if hand and hand:IsA("BasePart") then
		return hand.Position + Vector3.new(0, 0.75, 0), hand.CFrame
	end
	return nil, nil
end

local function ensureRig()
	if rig and rig.Parent then
		return
	end
	rig = Instance.new("Part")
	rig.Name = "JayFlashlightBeam" -- internal name kept: NightLock leaves this name alone
	rig.Anchored = true
	rig.CanCollide = false
	rig.CanQuery = false
	rig.CanTouch = false
	rig.Massless = true
	rig.Transparency = 1
	rig.Size = Vector3.new(0.1, 0.1, 0.1)
	rig.CastShadow = false
	rig.Parent = workspace.CurrentCamera or workspace

	glow = Instance.new("PointLight")
	glow.Name = "CandleGlow"
	glow.Color = COLOR
	glow.Brightness = BRIGHTNESS
	glow.Range = RANGE
	glow.Shadows = SHADOWS
	glow.Enabled = false
	glow.Parent = rig

	-- flame: small warm teardrop-ish particles rising from the wick
	flame = Instance.new("ParticleEmitter")
	flame.Name = "CandleFlame"
	flame.Texture = "rbxasset://textures/particles/fire_main.dds"
	flame.Color = ColorSequence.new(Color3.fromRGB(255, 236, 170), Color3.fromRGB(255, 140, 40))
	flame.LightEmission = 1
	flame.LightInfluence = 0
	flame.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.16), NumberSequenceKeypoint.new(0.4, 0.24), NumberSequenceKeypoint.new(1, 0.02) })
	flame.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(0.7, 0.3), NumberSequenceKeypoint.new(1, 1) })
	flame.Lifetime = NumberRange.new(0.25, 0.4)
	flame.Rate = 28
	flame.Speed = NumberRange.new(0.5, 0.8)
	flame.EmissionDirection = Enum.NormalId.Top
	flame.SpreadAngle = Vector2.new(4, 4)
	flame.Acceleration = Vector3.new(0, 1.2, 0)
	flame.Rotation = NumberRange.new(-10, 10)
	flame.RotSpeed = NumberRange.new(-20, 20)
	flame.Enabled = false
	flame.Parent = rig

	-- tiny smoke puff used when the candle is snuffed
	smoke = Instance.new("ParticleEmitter")
	smoke.Name = "CandleSmoke"
	smoke.Texture = "rbxasset://textures/particles/smoke_main.dds"
	smoke.Color = ColorSequence.new(Color3.fromRGB(150, 150, 150))
	smoke.LightEmission = 0
	smoke.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.08), NumberSequenceKeypoint.new(1, 0.45) })
	smoke.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.45), NumberSequenceKeypoint.new(1, 1) })
	smoke.Lifetime = NumberRange.new(0.9, 1.4)
	smoke.Rate = 0
	smoke.Speed = NumberRange.new(0.6, 1.0)
	smoke.EmissionDirection = Enum.NormalId.Top
	smoke.SpreadAngle = Vector2.new(12, 12)
	smoke.Enabled = false
	smoke.Parent = rig
end

local function update()
	local cam = workspace.CurrentCamera
	if not cam then
		return
	end
	ensureRig()
	if rig.Parent ~= cam then
		rig.Parent = cam
	end
	local now = os.clock()
	local dt = math.clamp(now - lastClock, 0, 0.1)
	lastClock = now

	local flamePos = findFlamePoint()
	local on = alive() and flamePos ~= nil
	flameLevel += ((on and 1 or 0) - flameLevel) * (1 - math.exp(-12 * dt))

	if flamePos then
		-- movement: faster = more flicker and the flame leans back against the motion
		local speed, vel = 0, Vector3.zero
		local char = player.Character
		local root = char and char:FindFirstChild("HumanoidRootPart")
		if root and root:IsA("BasePart") then
			vel = root.AssemblyLinearVelocity
			speed = Vector3.new(vel.X, 0, vel.Z).Magnitude
		end
		local move = math.clamp(speed / 16, 0, 1)

		local t = now
		local n1 = math.noise(t * 2.3, seed)
		local n2 = math.noise(t * 7.1, seed + 17)
		local n3 = math.noise(t * 15.0, seed + 41)
		local flick = n1 * 0.6 + n2 * 0.3 + n3 * 0.1 -- smooth, roughly -1..1
		local amp = FLICKER * (1 + 0.8 * move)

		glow.Brightness = BRIGHTNESS * (1 + flick * amp) * flameLevel
		glow.Range = RANGE + n2 * RANGE_WOBBLE * (1 + move)
		glow.Enabled = flameLevel > 0.02

		local jitter = Vector3.new(n2, n3 * 0.5, n1) * 0.015 * (1 + move)
		local lean = -vel * 0.012 * move
		rig.CFrame = CFrame.new(flamePos + jitter + lean)
		flame.Acceleration = Vector3.new(0, 1.2, 0) + lean * 20 + Vector3.new(n3, 0, n2) * 0.3
	else
		glow.Enabled = false
	end
	flame.Enabled = flameLevel > 0.05
	flame.Rate = 28 * flameLevel
end

player.CharacterAdded:Connect(function()
	flameLevel = 1
end)

RunService:BindToRenderStep("JayFlashlightBeam", Enum.RenderPriority.Camera.Value + 1, update)

print(("RACINV|CANDLE_CLIENT|always_on=true|toggle=none|range=%d|brightness=%s|shadows=%s"):format(
	RANGE, tostring(BRIGHTNESS), tostring(SHADOWS)))
