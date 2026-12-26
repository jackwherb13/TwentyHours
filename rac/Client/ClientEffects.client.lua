--[[
	LocalScript: ClientEffects
	Place in: StarterPlayer.StarterPlayerScripts.20HoursDan.ClientEffects

	Handles:
	  1) Camera focus on Dan's outstretched hands when escort arrives near Dan
	  2) Blackout ScreenGui fade after EchoBike ride
	  3) Temporary disable/enable of player controls
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")

local player = Players.LocalPlayer
local Shared = ReplicatedStorage:WaitForChild("20HoursDan")
local Config = require(Shared:WaitForChild("Config"))
local Remotes = Shared:WaitForChild("Remotes")

local FocusDanHands = Remotes:WaitForChild(Config.Remotes.FocusDanHands)
local EndFocusDanHands = Remotes:WaitForChild(Config.Remotes.EndFocusDanHands)
local StartBlackout = Remotes:WaitForChild(Config.Remotes.StartBlackout)
local SetControlsEnabled = Remotes:WaitForChild(Config.Remotes.SetControlsEnabled)
local BikeSting = Remotes:WaitForChild(Config.Remotes.BikeSting)

local camera = workspace.CurrentCamera
local savedCameraType: Enum.CameraType? = nil
local savedFOV: number? = nil
local focusConn: RBXScriptConnection? = nil

local function getPlayerModuleControls()
	-- Standard Roblox PlayerModule controls
	local playerScripts = player:WaitForChild("PlayerScripts")
	local playerModule = playerScripts:FindFirstChild("PlayerModule")
	if playerModule then
		local ok, mod = pcall(require, playerModule)
		if ok and mod and mod.GetControls then
			return mod:GetControls()
		end
	end
	return nil
end

local function setControlsEnabled(enabled: boolean)
	player:SetAttribute("DanControlsLocked", not enabled)
	local controls = getPlayerModuleControls()
	if controls then
		if enabled then
			controls:Enable()
		else
			controls:Disable()
		end
	end
	-- Also freeze humanoid walk as fallback
	local character = player.Character
	local hum = character and character:FindFirstChildOfClass("Humanoid")
	if hum then
		if enabled then
			hum.WalkSpeed = hum:GetAttribute("SavedWalkSpeed") or 16
			hum.JumpPower = hum:GetAttribute("SavedJumpPower") or 50
			if hum.UseJumpPower == false then
				hum.JumpHeight = hum:GetAttribute("SavedJumpHeight") or 7.2
			end
		else
			hum:SetAttribute("SavedWalkSpeed", hum.WalkSpeed > 0 and hum.WalkSpeed or 16)
			hum:SetAttribute("SavedJumpPower", hum.JumpPower)
			hum:SetAttribute("SavedJumpHeight", hum.JumpHeight)
			hum.WalkSpeed = 0
			hum.JumpPower = 0
			hum.JumpHeight = 0
		end
	end
end

SetControlsEnabled.OnClientEvent:Connect(function(enabled: boolean)
	setControlsEnabled(enabled and true or false)
end)

local function resolveLookAt(dan: Model): Vector3
	-- Prefer Attachment named OutstretchedHands
	local attachName = Config.Workspace.OutstretchedHandsAttachment
	local attach = dan:FindFirstChild(attachName, true)
	if attach and attach:IsA("Attachment") then
		return attach.WorldPosition
	end

	-- Hands / arms if present
	for _, name in { "RightHand", "LeftHand", "Right Arm", "Left Arm" } do
		local part = dan:FindFirstChild(name)
		if part and part:IsA("BasePart") then
			return part.Position
		end
	end

	local torsoName = Config.Workspace.DanUpperTorso
	local torso = dan:FindFirstChild(torsoName) or dan:FindFirstChild("Torso")
	if torso and torso:IsA("BasePart") then
		return torso.Position
	end

	local hrp = dan:FindFirstChild("HumanoidRootPart")
	if hrp and hrp:IsA("BasePart") then
		return hrp.Position + Vector3.new(0, 2, 0)
	end

	return dan:GetPivot().Position + Vector3.new(0, 2, 0)
end

local function stopFocus()
	if focusConn then
		focusConn:Disconnect()
		focusConn = nil
	end
	if savedCameraType then
		camera.CameraType = savedCameraType
		savedCameraType = nil
	end
	if savedFOV then
		TweenService:Create(camera, TweenInfo.new(0.4), { FieldOfView = savedFOV }):Play()
		savedFOV = nil
	end
end

FocusDanHands.OnClientEvent:Connect(function(dan: Model, tweenSeconds: number?, fov: number?)
	if not dan or not dan:IsA("Model") then
		return
	end

	stopFocus()

	savedCameraType = camera.CameraType
	savedFOV = camera.FieldOfView
	camera.CameraType = Enum.CameraType.Scriptable

	local duration = tweenSeconds or Config.CameraTweenSeconds
	local targetFov = fov or Config.CameraFOV
	local lookAt = resolveLookAt(dan)
	local danRoot = dan:FindFirstChild("HumanoidRootPart") :: BasePart?
	local faceDir = danRoot and danRoot.CFrame.LookVector or Vector3.new(0, 0, -1)
	local camPos = lookAt - faceDir * Config.CameraFocusDistance + Vector3.new(0, 1.5, 0)
	local goalCF = CFrame.lookAt(camPos, lookAt)

	local info = TweenInfo.new(duration, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	TweenService:Create(camera, info, {
		CFrame = goalCF,
		FieldOfView = targetFov,
	}):Play()

	-- Keep looking at hands briefly (in case Dan animates)
	local untilTime = os.clock() + duration + 2.5
	focusConn = RunService.RenderStepped:Connect(function()
		if os.clock() > untilTime or not dan.Parent then
			stopFocus()
			return
		end
		local la = resolveLookAt(dan)
		local root = dan:FindFirstChild("HumanoidRootPart") :: BasePart?
		local fwd = root and root.CFrame.LookVector or Vector3.new(0, 0, -1)
		camera.CFrame = CFrame.lookAt(la - fwd * Config.CameraFocusDistance + Vector3.new(0, 1.5, 0), la)
	end)
end)

EndFocusDanHands.OnClientEvent:Connect(function()
	stopFocus()
end)

--[[
	Blackout: fullscreen fade after bike ride.
]]
local function ensureBlackoutGui(): (ScreenGui, Frame)
	local gui = player.PlayerGui:FindFirstChild("DanBlackoutGui")
	if not gui then
		gui = Instance.new("ScreenGui")
		gui.Name = "DanBlackoutGui"
		gui.IgnoreGuiInset = true
		gui.DisplayOrder = 100
		gui.ResetOnSpawn = false
		gui.Parent = player.PlayerGui

		local frame = Instance.new("Frame")
		frame.Name = "Fade"
		frame.Size = UDim2.fromScale(1, 1)
		frame.BackgroundColor3 = Color3.new(0, 0, 0)
		frame.BackgroundTransparency = 1
		frame.BorderSizePixel = 0
		frame.Parent = gui
	end
	return gui :: ScreenGui, (gui :: ScreenGui):WaitForChild("Fade") :: Frame
end

local blackoutTween
local blackoutVersion=0
local function resetBlackout()
    blackoutVersion+=1
    if blackoutTween then blackoutTween:Cancel();blackoutTween=nil end
    local _,fade=ensureBlackoutGui()
    fade.BackgroundTransparency=1
end
StartBlackout.OnClientEvent:Connect(function(duration: number?, stayBlack: boolean?)
    resetBlackout()
    local seconds=duration or Config.BlackoutDuration
    if seconds<=0 then return end
    local version=blackoutVersion
    local _,fade=ensureBlackoutGui()
    blackoutTween=TweenService:Create(fade,TweenInfo.new(seconds,Enum.EasingStyle.Sine,Enum.EasingDirection.In),{BackgroundTransparency=0})
    blackoutTween:Play()
    if stayBlack==false then
        task.delay(seconds+.75,function()
            if version~=blackoutVersion then return end
            blackoutTween=TweenService:Create(fade,TweenInfo.new(1.2),{BackgroundTransparency=1})
            blackoutTween:Play()
        end)
    end
end)

player.CharacterAdded:Connect(function()
    resetBlackout()
    stopFocus()
	player:SetAttribute("DanControlsLocked", false)
	task.defer(function()
		setControlsEnabled(true)
	end)
end)
if player.Character then
	player:SetAttribute("DanControlsLocked", false)
	task.defer(function()
		setControlsEnabled(true)
	end)
end


local bikeSound: Sound? = nil
local diedConn: RBXScriptConnection? = nil

local function stopBikeSting()
	if diedConn then
		diedConn:Disconnect()
		diedConn = nil
	end
	if bikeSound then
		local s = bikeSound
		bikeSound = nil
		local fade = Config.BikeSeatSoundFadeOut or 1.5
		if fade > 0 and s.Parent and s.IsPlaying then
			local tw = game:GetService("TweenService"):Create(s, TweenInfo.new(fade, Enum.EasingStyle.Sine, Enum.EasingDirection.In), { Volume = 0 })
			tw:Play()
			task.delay(fade, function()
				s:Stop()
				s:Destroy()
			end)
		else
			s:Stop()
			s:Destroy()
		end
	end
end

local function startBikeSting()
	stopBikeSting()
	local id = Config.BikeSeatSoundId or 0
	if typeof(id) ~= "number" or id <= 0 then
		warn("[20HoursDan] BikeSeatSoundId not set — upload Dan_Bike_Blackout.wav")
		return
	end
	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not hrp then
		return
	end
	local s = Instance.new("Sound")
	s.Name = "TwentyHoursBikeSting"
	s.SoundId = "rbxassetid://" .. tostring(id)
	local targetVolume = Config.BikeSeatSoundVolume or 1.2
	local fadeIn = Config.BikeSeatSoundFadeIn or 1.5
	s.Volume = fadeIn > 0 and 0 or targetVolume
	s.Looped = true
	s.RollOffMaxDistance = Config.BikeSeatSoundRollOff or 80
	s.Parent = game:GetService("SoundService")
	s:Play()
	if fadeIn > 0 then
		game:GetService("TweenService"):Create(s, TweenInfo.new(fadeIn, Enum.EasingStyle.Sine, Enum.EasingDirection.Out), { Volume = targetVolume }):Play()
	end
	bikeSound = s
	print("[20HoursDan] EchoBike sound started (fading in)", s.SoundId)
	task.delay(5, function()
		if bikeSound == s and not s.IsLoaded then
			warn("[20HoursDan] EchoBike sound did not load:", s.SoundId)
		end
	end)
	if hum then
		diedConn = hum.Died:Connect(function()
			stopBikeSting()
		end)
	end
end

BikeSting.OnClientEvent:Connect(function(start: boolean)
	if start and (Config.BikeSeatSoundId or 0) > 0 then
		startBikeSting()
	else
		stopBikeSting()
	end
end)

player.CharacterRemoving:Connect(function()
	stopBikeSting()
end)

print("[20HoursDan] ClientEffects ready")
