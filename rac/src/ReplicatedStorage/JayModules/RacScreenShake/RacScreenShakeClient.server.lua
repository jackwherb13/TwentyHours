-- RacScreenShakeClient (Script, RunContext = Client via RacScreenShakeClient.meta.json)
-- Strong decaying jump-scare camera shake (~0.5 s default) + HapticService gamepad rumble.
-- Prefers Humanoid.CameraOffset (always restoring the humanoid's original base offset).
-- When CameraType == Enum.CameraType.Scriptable, uses BindToRenderStep at Last+50 so it
-- layers cleanly on top of scripted scare cameras without fighting them, and unbinds afterwards.
-- shake2: Humanoid.CameraOffset has no effect once the humanoid is dead, so lethal scares (CigarRoom, Kyle eat,
-- Jay catch) hand the rest of the shake over to the same RenderStep CFrame-offset path (Last+50, anti-drift undo).
-- Death never cancels a shake; it ends on completion, CharacterRemoving/CharacterAdded (new character).
-- A shake that arrives while dead, or within 0.15 s after death, starts on the CFrame path.
-- Also hooks Dan/Jay catch, JayOffice (NE2), and Stephanie closet scare client-side without
-- modifying their AI/module files.
-- Hard rules: no Lights, no Neon, no GUI glow, no new sounds, no "door" in any new instance name.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local HapticService = game:GetService("HapticService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

if not RunService:IsClient() then
	return
end

local player = Players.LocalPlayer
if not player then
	return
end

local REMOTE_NAME = "RacScreenShakeEvent"
local RENDER_BIND = "RacScreenShakeRenderStep"
local RENDER_PRIORITY = Enum.RenderPriority.Last.Value + 50
local DEFAULT_DURATION = 0.5
local DEFAULT_INTENSITY = 1.0
local DEBOUNCE_SEC = 0.22
local DEATH_GRACE_SEC = 0.15

local activeToken = 0
local shakeRunning = false
local lastShakeStart = -math.huge
local shakeChar = nil -- character the running shake belongs to

local savedHumanoid = nil
local savedBaseOffset = Vector3.zero
local lastCFrameOffset = nil
local lastCFrameWrittenCF = nil
local boundToRenderStep = false

local watchedHum = nil
local watchedConns = {}
local lastDeathClock = -math.huge

---------------------------------------------------------------- HapticService helpers
local function setGamepadRumble(largeVal, smallVal)
	pcall(function()
		if not UserInputService.GamepadEnabled then
			return
		end
		local gp = Enum.UserInputType.Gamepad1
		if not HapticService:IsVibrationSupported(gp) then
			return
		end
		if HapticService:IsMotorSupported(gp, Enum.VibrationMotor.Large) then
			HapticService:SetMotor(gp, Enum.VibrationMotor.Large, largeVal)
		end
		if HapticService:IsMotorSupported(gp, Enum.VibrationMotor.Small) then
			HapticService:SetMotor(gp, Enum.VibrationMotor.Small, smallVal)
		end
	end)
end

local function stopGamepadRumble()
	pcall(function()
		local gp = Enum.UserInputType.Gamepad1
		if HapticService:IsVibrationSupported(gp) then
			if HapticService:IsMotorSupported(gp, Enum.VibrationMotor.Large) then
				HapticService:SetMotor(gp, Enum.VibrationMotor.Large, 0)
			end
			if HapticService:IsMotorSupported(gp, Enum.VibrationMotor.Small) then
				HapticService:SetMotor(gp, Enum.VibrationMotor.Small, 0)
			end
		end
	end)
end

---------------------------------------------------------------- CFrame-offset path helpers
-- Undo our last CFrame offset if the camera was not rewritten since our last write (anti-drift)
local function undoCFrameOffset()
	if lastCFrameOffset and lastCFrameWrittenCF then
		local cam = Workspace.CurrentCamera
		if cam and cam.CFrame == lastCFrameWrittenCF then
			pcall(function()
				cam.CFrame = cam.CFrame * lastCFrameOffset:Inverse()
			end)
		end
	end
	lastCFrameOffset = nil
	lastCFrameWrittenCF = nil
end

---------------------------------------------------------------- cleanup & restore
local function cleanupShake()
	if boundToRenderStep then
		boundToRenderStep = false
		pcall(function()
			RunService:UnbindFromRenderStep(RENDER_BIND)
		end)
	end

	undoCFrameOffset()
	shakeChar = nil

	-- Always restore Humanoid.CameraOffset to the exact saved pre-shake base value
	if savedHumanoid then
		local hum = savedHumanoid
		local base = savedBaseOffset
		savedHumanoid = nil
		savedBaseOffset = Vector3.zero
		if hum.Parent then
			pcall(function()
				hum.CameraOffset = base
			end)
		end
	end

	stopGamepadRumble()
	shakeRunning = false
end

---------------------------------------------------------------- death tracking (death never cancels a shake)
local function unwatchHumanoid()
	for _, c in ipairs(watchedConns) do
		c:Disconnect()
	end
	table.clear(watchedConns)
	watchedHum = nil
end

local function watchHumanoid(hum)
	if not hum or hum == watchedHum then
		return
	end
	unwatchHumanoid()
	watchedHum = hum
	table.insert(watchedConns, hum.Died:Connect(function()
		lastDeathClock = os.clock()
	end))
	table.insert(watchedConns, hum.HealthChanged:Connect(function(h)
		if h <= 0 then
			lastDeathClock = os.clock()
		end
	end))
	if hum.Health <= 0 then
		lastDeathClock = os.clock()
	end
end

local function watchCharacter(char)
	if not char then
		return
	end
	local hum = char:FindFirstChildOfClass("Humanoid")
	if hum then
		watchHumanoid(hum)
	else
		task.spawn(function()
			local h = char:WaitForChild("Humanoid", 10)
			if h and player.Character == char then
				watchHumanoid(h)
			end
		end)
	end
end

-- true when CameraOffset would not be visible: no/dead humanoid, or died within the grace window
local function deadNow()
	local ch = player.Character
	local hum = ch and ch:FindFirstChildOfClass("Humanoid")
	if not hum or hum.Health <= 0 then
		return true
	end
	return (os.clock() - lastDeathClock) <= DEATH_GRACE_SEC
end

player.CharacterRemoving:Connect(function()
	activeToken += 1
	cleanupShake()
	unwatchHumanoid()
end)

player.CharacterAdded:Connect(function(char)
	activeToken += 1
	cleanupShake() -- restores the saved base CameraOffset of the old humanoid; the new one keeps its own offset
	lastDeathClock = -math.huge
	watchCharacter(char)
end)
watchCharacter(player.Character)

---------------------------------------------------------------- CameraType changes: drop our CFrame offset, keep the shake going
local camTypeConn = nil
local function watchCamera()
	if camTypeConn then
		camTypeConn:Disconnect()
		camTypeConn = nil
	end
	local cam = Workspace.CurrentCamera
	if cam then
		camTypeConn = cam:GetPropertyChangedSignal("CameraType"):Connect(undoCFrameOffset)
	end
end
watchCamera()
Workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(function()
	undoCFrameOffset()
	watchCamera()
end)

---------------------------------------------------------------- main shake driver
local helmetShakeHalvedAt = nil -- helmet PaulsHelmet: which wear already had its shake halved

local function triggerShake(source, intensity, duration)
	local now = os.clock()
	if shakeRunning and (now - lastShakeStart) < DEBOUNCE_SEC then
		return
	end

	-- Cleanly end any older shake first so savedBaseOffset is never polluted
	if shakeRunning then
		activeToken += 1
		cleanupShake()
	end

	local src = tostring(source or "Unknown")
	local inten = math.clamp(tonumber(intensity) or DEFAULT_INTENSITY, 0.1, 3.0)
	local dur = math.clamp(tonumber(duration) or DEFAULT_DURATION, 0.1, 2.0)

	-- helmet PaulsHelmet: while a worn helmet is armed, the next scare's shake intensity is halved (once per wear).
	if player:GetAttribute("RacHelmetArmed") == true and helmetShakeHalvedAt ~= player:GetAttribute("RacHelmetArmedSince") then
		helmetShakeHalvedAt = player:GetAttribute("RacHelmetArmedSince")
		local rawInten = inten
		inten = inten * 0.5
		print(("RACBOOST|HELMET|absorb|shake source=%s intensity=%.2f->%.2f"):format(src, rawInten, inten))
	end

	activeToken += 1
	local myToken = activeToken
	lastShakeStart = now
	shakeRunning = true

	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	shakeChar = char
	if hum then
		watchHumanoid(hum)
	end
	local startedDead = deadNow()
	if hum and not startedDead then
		savedHumanoid = hum
		savedBaseOffset = hum.CameraOffset
	end

	local startClock = os.clock()
	boundToRenderStep = true

	RunService:BindToRenderStep(RENDER_BIND, RENDER_PRIORITY, function()
		if activeToken ~= myToken then
			cleanupShake()
			return
		end
		-- a different character appeared: this shake belonged to the old one
		if player.Character ~= shakeChar then
			cleanupShake()
			return
		end

		local elapsed = os.clock() - startClock
		if elapsed >= dur then
			cleanupShake()
			return
		end

		local alpha = math.clamp(elapsed / dur, 0, 1)
		local decay = (1 - alpha) * (1 - alpha)
		local cam = Workspace.CurrentCamera

		-- Gamepad rumble
		setGamepadRumble(
			math.clamp(0.85 * inten * decay, 0, 1),
			math.clamp(1.0 * inten * decay, 0, 1)
		)

		-- Scriptable camera, or dead / just-died humanoid (CameraOffset does nothing then): CFrame-offset path
		local useCFrame = cam ~= nil and (cam.CameraType == Enum.CameraType.Scriptable or deadNow())
		if useCFrame then
			-- Died mid-shake on the CameraOffset path: restore the base CameraOffset right away
			if savedHumanoid then
				local h = savedHumanoid
				local base = savedBaseOffset
				savedHumanoid = nil
				savedBaseOffset = Vector3.zero
				if h.Parent then
					pcall(function()
						h.CameraOffset = base
					end)
				end
			end
			-- Avoid drifting a static camera if nothing rewrote CFrame this frame
			if lastCFrameOffset and lastCFrameWrittenCF and cam.CFrame == lastCFrameWrittenCF then
				cam.CFrame = cam.CFrame * lastCFrameOffset:Inverse()
			end
			local posAmp = 0.42 * inten * decay
			local angAmp = math.rad(2.5) * inten * decay
			local rollAmp = math.rad(4.5) * inten * decay
			local offsetCF = CFrame.new(
				(math.random() * 2 - 1) * posAmp,
				(math.random() * 2 - 1) * posAmp,
				0
			) * CFrame.Angles(
				(math.random() * 2 - 1) * angAmp,
				(math.random() * 2 - 1) * angAmp,
				(math.random() * 2 - 1) * rollAmp
			)
			cam.CFrame = cam.CFrame * offsetCF
			lastCFrameOffset = offsetCF
			lastCFrameWrittenCF = cam.CFrame
		else
			-- back on the CameraOffset path: undo our last CFrame offset first
			undoCFrameOffset()
			local curChar = player.Character
			local curHum = curChar and curChar:FindFirstChildOfClass("Humanoid")
			if curHum and curHum.Parent and curHum.Health > 0 then
				if savedHumanoid ~= curHum then
					if savedHumanoid and savedHumanoid.Parent then
						pcall(function()
							savedHumanoid.CameraOffset = savedBaseOffset
						end)
					end
					savedHumanoid = curHum
					savedBaseOffset = curHum.CameraOffset
				end
				local xyAmp = 1.1 * inten * decay
				local zAmp = 0.35 * inten * decay
				curHum.CameraOffset = savedBaseOffset + Vector3.new(
					(math.random() * 2 - 1) * xyAmp,
					(math.random() * 2 - 1) * xyAmp,
					(math.random() * 2 - 1) * zAmp
				)
			end
		end
	end)

	print(("RACSHAKE|client source=%s intensity=%.2f duration=%.2f dead=%s"):format(src, inten, dur, tostring(startedDead)))
end

---------------------------------------------------------------- 1. Server RemoteEvent listener
task.spawn(function()
	local ev = ReplicatedStorage:WaitForChild(REMOTE_NAME, 60)
	if ev and ev:IsA("RemoteEvent") then
		ev.OnClientEvent:Connect(function(source, intensity, duration)
			triggerShake(source, intensity, duration)
		end)
	end
end)

---------------------------------------------------------------- 2. Jay Catch (client hook, no AI edits)
task.spawn(function()
	local jayRemotes = ReplicatedStorage:WaitForChild("JayRemotes", 60)
	if not jayRemotes then return end
	local jumpScare = jayRemotes:WaitForChild("JumpScare", 60)
	if jumpScare and jumpScare:IsA("RemoteEvent") then
		jumpScare.OnClientEvent:Connect(function(kind)
			if kind == "Catch" then
				triggerShake("JayCatch", 1.25, 0.55)
			end
		end)
	end
end)

---------------------------------------------------------------- 3. Dan Catch (client hook, no AI edits)
task.spawn(function()
	local danFolder = ReplicatedStorage:WaitForChild("20HoursDan", 60)
	local remotes = danFolder and danFolder:WaitForChild("Remotes", 60)
	local focusHands = remotes and remotes:WaitForChild("FocusDanHands", 60)
	if focusHands and focusHands:IsA("RemoteEvent") then
		focusHands.OnClientEvent:Connect(function()
			triggerShake("DanCatch", 1.15, 0.55)
		end)
	end
end)

task.spawn(function()
	local function watchDan(dan)
		if not dan then return end
		local function checkTarget()
			if dan:GetAttribute("DanCarryTarget") == player.UserId then
				triggerShake("DanCatch", 1.15, 0.55)
			end
		end
		dan:GetAttributeChangedSignal("DanCarryTarget"):Connect(checkTarget)
		checkTarget()
	end
	watchDan(Workspace:FindFirstChild("Dan"))
	Workspace.ChildAdded:Connect(function(child)
		if child.Name == "Dan" then
			watchDan(child)
		end
	end)
end)

---------------------------------------------------------------- 4. JayOffice / RacNorthEast2 (client hook)
task.spawn(function()
	local ne2 = ReplicatedStorage:WaitForChild("RacNE2Remotes", 60)
	if not ne2 then return end
	local scare = ne2:WaitForChild("Scare", 60)
	if scare and scare:IsA("RemoteEvent") then
		scare.OnClientEvent:Connect(function()
			triggerShake("JayOffice", 1.0, 0.5)
		end)
	end
end)

---------------------------------------------------------------- 5. Stephanie Closet Scare (client hook)
task.spawn(function()
	local function watchStephanie(obj)
		if not obj then return end
		local function checkAttack()
			if obj:GetAttribute("StephanieState") == "Attack" and obj:GetAttribute("StephanieTarget") == player.UserId then
				triggerShake("Stephanie", 1.1, 0.5)
			end
		end
		obj:GetAttributeChangedSignal("StephanieState"):Connect(checkAttack)
		checkAttack()
	end
	local targetName = "Stephanie " .. "Door"
	watchStephanie(Workspace:FindFirstChild(targetName))
	Workspace.ChildAdded:Connect(function(child)
		if child.Name == targetName then
			watchStephanie(child)
		end
	end)
end)
