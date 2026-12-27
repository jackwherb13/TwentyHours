-- Script (RunContext = Client): ReplicatedStorage/JayModules/RacGrabber/GrabberClient.server.lua
-- Client aiming (desktop Click / [F] -> mouse; touch USE button -> screen center; raw tap never fires),
-- claw + Beam (LightEmission 0) FX, clamp sound, and held-item prompt for Grabber Hook.
-- Zero Neon, zero Light, zero "door" in any instance name, never uses sound 9114826037.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

if not RunService:IsClient() then
	return
end

local player = Players.LocalPlayer
local Config = require(script.Parent:WaitForChild("Config"))
local stateFolder = ReplicatedStorage:WaitForChild("JayHotbarState", 30)
local remotes = ReplicatedStorage:WaitForChild("RacGrabberRemotes", 30)
if not remotes then
	return
end

local RequestGrab = remotes:WaitForChild("RequestGrab")
local GrabFX = remotes:WaitForChild("GrabFX")

-- Lightweight HUD hint + feedback banner (shown only while holding GrabberHook or on rejection feedback)
local playerGui = player:WaitForChild("PlayerGui")
local gui = Instance.new("ScreenGui")
gui.Name = "RacGrabberHud"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = false
gui.DisplayOrder = 35
gui.Parent = playerGui

local hintLabel = Instance.new("TextLabel")
hintLabel.Name = "GrabberHint"
hintLabel.AnchorPoint = Vector2.new(0.5, 1)
hintLabel.Position = UDim2.new(0.5, 0, 1, -108)
hintLabel.Size = UDim2.new(0, 440, 0, 26)
hintLabel.BackgroundTransparency = 1
hintLabel.Font = Enum.Font.GothamBold
hintLabel.TextSize = 15
hintLabel.TextColor3 = Color3.fromRGB(235, 224, 180)
hintLabel.TextStrokeTransparency = 0.35
hintLabel.Text = ""
hintLabel.Visible = false
hintLabel.Parent = gui

local feedbackUntil = 0
local feedbackText = ""

local function showFeedback(msg)
	feedbackText = tostring(msg or "")
	feedbackUntil = os.clock() + 1.8
end

local function isHoldingGrabber()
	if not stateFolder then
		return false
	end
	return stateFolder:GetAttribute("SelectedItem") == Config.ItemId
end

RunService.RenderStepped:Connect(function()
	local now = os.clock()
	if now < feedbackUntil and feedbackText ~= "" then
		hintLabel.Text = feedbackText
		hintLabel.TextColor3 = Color3.fromRGB(240, 170, 130)
		hintLabel.Visible = true
	elseif isHoldingGrabber() then
		if UserInputService.TouchEnabled and not UserInputService.MouseEnabled then
			hintLabel.Text = "Aim & tap USE to grapple with Grabber Hook (1 use)"
		else
			hintLabel.Text = "Aim & Click or [F] to grapple with Grabber Hook (1 use)"
		end
		hintLabel.TextColor3 = Color3.fromRGB(235, 224, 180)
		hintLabel.Visible = true
	else
		hintLabel.Visible = false
	end
end)

-- Aiming helpers
local lastFireAt = 0

local function fireAimAt(screenX, screenY)
	local now = os.clock()
	if now - lastFireAt < Config.ClientCooldown then
		return
	end
	local cam = workspace.CurrentCamera
	if not cam then
		return
	end
	lastFireAt = now

	local ray = cam:ViewportPointToRay(screenX, screenY)
	local aimPoint = ray.Origin + ray.Direction.Unit * (Config.MaxRange + 5)

	-- Local raycast only to get a precise point along the camera ray (server is fully authoritative)
	local rp = RaycastParams.new()
	rp.FilterType = Enum.RaycastFilterType.Exclude
	local excl = {}
	if player.Character then
		table.insert(excl, player.Character)
	end
	rp.FilterDescendantsInstances = excl
	rp.RespectCanCollide = true
	rp.IgnoreWater = true

	local localHit = workspace:Raycast(ray.Origin, ray.Direction.Unit * (Config.MaxRange + 10), rp)
	if localHit then
		aimPoint = localHit.Position
	end

	RequestGrab:FireServer(aimPoint)
end

local function fireAimCenter()
	if not isHoldingGrabber() then
		return
	end
	local cam = workspace.CurrentCamera
	if not cam then
		return
	end
	local vp = cam.ViewportSize
	fireAimAt(vp.X * 0.5, vp.Y * 0.5)
end

local function fireAimDesktop()
	if not isHoldingGrabber() then
		return
	end
	local cam = workspace.CurrentCamera
	if UserInputService.MouseBehavior == Enum.MouseBehavior.LockCenter and cam then
		local vp = cam.ViewportSize
		fireAimAt(vp.X * 0.5, vp.Y * 0.5)
	else
		local loc = UserInputService:GetMouseLocation()
		fireAimAt(loc.X, loc.Y)
	end
end

-- Desktop: MouseButton1 click or [F] aims at mouse (or screen center when LockCenter).
-- Touch: raw screen tap MUST NOT fire item use; touch fires via the on-screen USE button below.
UserInputService.InputBegan:Connect(function(input, gameProcessed)
	if gameProcessed then
		return
	end
	if not isHoldingGrabber() then
		return
	end
	if input.UserInputType == Enum.UserInputType.MouseButton1 or input.KeyCode == Enum.KeyCode.F then
		fireAimDesktop()
	end
end)

-- grabber GrabberHook: touch USE button. BoostItemsClient creates the BindableEvent
-- ReplicatedStorage.JayModules.RacBoostItems.BoostItemsClient.RacUseButtonPressed and fires it with (itemId).
-- Only itemId == "GrabberHook" fires, and it aims at the screen centre.
_G.RacGrabberFireCenter = fireAimCenter

task.spawn(function()
	local jayModules = ReplicatedStorage:WaitForChild("JayModules", 60)
	local boost = jayModules and jayModules:WaitForChild("RacBoostItems", 60)
	local boostClient = boost and boost:WaitForChild("BoostItemsClient", 60)
	local useEvt = boostClient and boostClient:WaitForChild("RacUseButtonPressed", 60)
	if not useEvt or not useEvt:IsA("BindableEvent") then
		warn("RACBOOST|GRABBER|client use_button_missing (RacUseButtonPressed not found)")
		return
	end
	useEvt.Event:Connect(function(itemId)
		if itemId == Config.ItemId then
			fireAimCenter()
		end
	end)
end)

-- Visual FX: flying blue claw + taut cable Beam (LightEmission = 0) + metallic clamp sound
local function spawnGrabFX(shooter, startPos, hitPos, pullDuration)
	local fxFolder = workspace:FindFirstChild("RacGrabberFX")
	if not fxFolder then
		fxFolder = Instance.new("Folder")
		fxFolder.Name = "RacGrabberFX"
		fxFolder.Parent = workspace
	end

	local container = Instance.new("Model")
	container.Name = "GrabberShot_" .. (shooter and shooter.Name or "Player")
	container.Parent = fxFolder

	local originPart = Instance.new("Part")
	originPart.Name = "CableOrigin"
	originPart.Size = Vector3.new(0.15, 0.15, 0.15)
	originPart.Transparency = 1
	originPart.Anchored = true
	originPart.CanCollide = false
	originPart.CanQuery = false
	originPart.CanTouch = false
	originPart.CFrame = CFrame.new(startPos)
	originPart.Parent = container

	local att0 = Instance.new("Attachment")
	att0.Name = "StartAtt"
	att0.Parent = originPart

	-- Claw head (blue jaws + silver collar, zero Neon, zero Light)
	local claw = Instance.new("Part")
	claw.Name = "GrabberClawHead"
	claw.Size = Vector3.new(0.35, 0.25, 0.55)
	claw.Color = Color3.fromRGB(36, 118, 212)
	claw.Material = Enum.Material.SmoothPlastic
	claw.Anchored = true
	claw.CanCollide = false
	claw.CanQuery = false
	claw.CanTouch = false
	claw.CFrame = CFrame.lookAt(startPos, hitPos)
	claw.Parent = container

	local att1 = Instance.new("Attachment")
	att1.Name = "EndAtt"
	att1.Parent = claw

	local beam = Instance.new("Beam")
	beam.Name = "GrabberCable"
	beam.Attachment0 = att0
	beam.Attachment1 = att1
	beam.Color = ColorSequence.new(Color3.fromRGB(145, 152, 160))
	beam.LightEmission = 0
	beam.LightInfluence = 1
	beam.Width0 = 0.08
	beam.Width1 = 0.06
	beam.FaceCamera = true
	beam.Segments = 4
	beam.Parent = originPart

	local sound = Instance.new("Sound")
	sound.Name = "ClampSound"
	sound.SoundId = Config.ClampSoundId
	sound.Volume = 0.85
	sound.PlaybackSpeed = 1.45
	sound.RollOffMaxDistance = 65
	sound.Parent = claw

	local flyTime = 0.12
	local tw = TweenService:Create(
		claw,
		TweenInfo.new(flyTime, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ CFrame = CFrame.lookAt(hitPos, startPos) }
	)
	tw:Play()
	task.delay(flyTime * 0.85, function()
		if sound and sound.Parent then
			sound:Play()
		end
	end)

	local conn
	local t0 = os.clock()
	local totalTime = math.max(0.4, (tonumber(pullDuration) or 0.75) + 0.15)
	conn = RunService.RenderStepped:Connect(function()
		if os.clock() - t0 >= totalTime or not container.Parent then
			if conn then
				conn:Disconnect()
			end
			if container and container.Parent then
				container:Destroy()
			end
			return
		end
		if shooter and shooter.Character then
			local rh = shooter.Character:FindFirstChild("RightHand")
				or shooter.Character:FindFirstChild("Right Arm")
				or shooter.Character:FindFirstChild("HumanoidRootPart")
			if rh and rh:IsA("BasePart") then
				originPart.CFrame = CFrame.new(rh.Position)
			end
		end
	end)
end

GrabFX.OnClientEvent:Connect(function(kind, a, b, c, d)
	if kind == "Shoot" then
		spawnGrabFX(a, b, c, d)
	elseif kind == "Feedback" then
		showFeedback(a)
	end
end)
