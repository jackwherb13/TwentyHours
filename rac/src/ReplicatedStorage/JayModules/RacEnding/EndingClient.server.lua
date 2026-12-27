-- Script (RunContext = Client): ReplicatedStorage/JayModules/RacEnding/EndingClient
-- Client half of the RAC ending (reworked Dec 21 2026):
--   * real Roblox built-in R15/R6 dance animations loaded via Humanoid.Animator (auto-replicates to all clients)
--   * polished 3-shot eased cinematic camera (~12s) with raycast clip guard, then clean handoff to third-person
--   * clean fade-to-black -> plaza reveal -> subtle letterbox + victory title card -> compact dance controls
--   * Ewok-victory celebration music synced to the beat (Music module)
-- Lighting (night sky, ambient, exposure, atmosphere, lamps) is owned by JayModules/RacEndingSky.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local ContextActionService = game:GetService("ContextActionService")
local Workspace = game:GetService("Workspace")

if not RunService:IsClient() then return end

local root = script.Parent
local Config = require(root:WaitForChild("Config"))
local Dances = require(root:WaitForChild("Dances"))
local Sequence = require(root:WaitForChild("Sequence"))
local okMusic, Music = pcall(function() return require(root:WaitForChild("Music", 10)) end)
if not okMusic then Music = nil end
if not Config.Enabled then return end

local player = Players.LocalPlayer
local remote = ReplicatedStorage:WaitForChild(Config.RemoteName, 30)

local localWant = nil -- predicted local dance state (false = stopped, number = dance id)
local localWantAt = 0
local function send(action, arg)
	if remote then remote:FireServer(action, arg) end
end
local function request(action, arg)
	if action == "Dance" then
		localWant = arg
	elseif action == "Stop" then
		localWant = false
	elseif action == "Resume" then
		localWant = player:GetAttribute("RacEndingLastDance") or Config.DefaultDance
	end
	localWantAt = os.clock()
	send(action, arg)
end
local function localDanceId()
	local id = player:GetAttribute("RacEndingDance")
	if localWant ~= nil then
		local want = localWant ~= false and localWant or nil
		if want == id or os.clock() - localWantAt > 1.5 then
			localWant = nil
		else
			id = want
		end
	end
	return id
end
local function now()
	return Workspace:GetServerTimeNow()
end

---------------------------------------------------------------- real Animator dance playback
local activeTrack = nil
local activeDanceId = nil
local activeChar = nil
local trackCache = {} -- [animator] = { [assetId] = AnimationTrack }
local danceSince = 0
local moveTime = 0
local loadSerial = 0

local function isR15(char)
	local hum = char:FindFirstChildOfClass("Humanoid")
	if hum and hum.RigType == Enum.HumanoidRigType.R15 then return true end
	return char:FindFirstChild("UpperTorso") ~= nil
end

local function ensureAnimator(char)
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not hum then return nil, nil end
	local animator = hum:FindFirstChildOfClass("Animator")
	if not animator then
		animator = Instance.new("Animator")
		animator.Parent = hum
	end
	return hum, animator
end

local function stopCurrentTrack()
	if activeTrack then
		pcall(function()
			if activeTrack.IsPlaying then
				activeTrack:Stop(Config.BlendOut)
			end
		end)
		activeTrack = nil
	end
	activeDanceId = nil
end

local function playDance(char, id)
	if not char or not char.Parent then return end
	if activeChar == char and activeDanceId == id and activeTrack and activeTrack.IsPlaying then
		return
	end
	local hum, animator = ensureAnimator(char)
	if not (hum and animator) then
		print(string.format("RACENDING|dance|%s|track=none|loaded=false", player.Name))
		return
	end

	local r15 = isR15(char)
	local assetId = Dances.assetId(id, r15)
	if not assetId then return end

	stopCurrentTrack()

	-- Zero residual velocity on first dance frame
	local hrp = char:FindFirstChild("HumanoidRootPart")
	if hrp then
		hrp.AssemblyLinearVelocity = Vector3.zero
		hrp.AssemblyAngularVelocity = Vector3.zero
	end

	local byId = trackCache[animator]
	if not byId then
		byId = {}
		trackCache[animator] = byId
	end

	local track = byId[assetId]
	local loadOk = true
	if not track then
		local anim = Instance.new("Animation")
		anim.Name = "RacEndingDance_" .. tostring(id)
		anim.AnimationId = assetId
		local ok, loadedTrack = pcall(function()
			return animator:LoadAnimation(anim)
		end)
		anim:Destroy()
		if ok and loadedTrack then
			track = loadedTrack
			byId[assetId] = track
		else
			loadOk = false
			warn("[RacEnding] LoadAnimation failed for " .. tostring(assetId) .. ": " .. tostring(loadedTrack))
		end
	end

	if not (loadOk and track) then
		print(string.format("RACENDING|dance|%s|track=%s|loaded=false", player.Name, tostring(assetId)))
		return
	end

	track.Priority = Enum.AnimationPriority.Action4
	track.Looped = true
	local okPlay, errPlay = pcall(function()
		track:Play(Config.BlendIn, 1, Dances.speed(id))
	end)
	if not okPlay then
		warn("[RacEnding] track:Play failed: " .. tostring(errPlay))
		print(string.format("RACENDING|dance|%s|track=%s|loaded=false", player.Name, tostring(assetId)))
		return
	end

	activeTrack = track
	activeDanceId = id
	activeChar = char
	danceSince = os.clock()
	moveTime = 0

	-- Verify asset load asynchronously (Roblox populates track.Length once fetched)
	loadSerial += 1
	local serial = loadSerial
	task.spawn(function()
		local deadline = os.clock() + 1.5
		while track.Length <= 0 and os.clock() < deadline and serial == loadSerial do
			task.wait(0.05)
		end
		if serial ~= loadSerial then return end
		local loaded = (track.Length > 0) or track.IsPlaying
		print(string.format("RACENDING|dance|%s|track=%s|loaded=%s", player.Name, tostring(assetId), tostring(loaded)))
	end)
end

---------------------------------------------------------------- camera (cinematic showcase + clean restore)
local CAM = Config.Camera
local camSaved = nil
local cinematicActive = false
local cinematicStart = 0
local lastLoggedShot = 0
local thirdPersonActive = false
local sprintGui, sprintGuiEnabled

local function saveCameraState()
	if camSaved then return end
	local cam = Workspace.CurrentCamera
	camSaved = {
		mode = player.CameraMode,
		min = player.CameraMinZoomDistance,
		max = player.CameraMaxZoomDistance,
		camType = cam and cam.CameraType or Enum.CameraType.Custom,
		fov = cam and cam.FieldOfView or 70,
	}
end

local function bindLivingCameraSubject()
	local cam = Workspace.CurrentCamera
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if cam and hum and hum.Health > 0 and cam.CameraSubject ~= hum then
		cam.CameraSubject = hum
	end
end

local function enterThirdPerson()
	saveCameraState()
	thirdPersonActive = true
	bindLivingCameraSubject()
	player:SetAttribute(CAM.ForceAttribute, true)
	player.CameraMode = Enum.CameraMode.Classic
	player.CameraMaxZoomDistance = CAM.StartZoom
	player.CameraMinZoomDistance = CAM.StartZoom
	task.delay(0.15, function()
		if thirdPersonActive then
			player.CameraMaxZoomDistance = CAM.MaxZoom
			player.CameraMinZoomDistance = CAM.MinZoom
		end
	end)
end

local function restoreCameraAll()
	cinematicActive = false
	thirdPersonActive = false
	lastLoggedShot = 0
	local cam = Workspace.CurrentCamera
	if cam and camSaved then
		cam.CameraType = camSaved.camType
		cam.FieldOfView = camSaved.fov
	elseif cam then
		cam.CameraType = Enum.CameraType.Custom
	end
	if camSaved then
		local s = camSaved
		camSaved = nil
		player:SetAttribute(CAM.ForceAttribute, false)
		player.CameraMaxZoomDistance = math.max(s.max, s.min)
		player.CameraMinZoomDistance = s.min
		player.CameraMaxZoomDistance = s.max
		player.CameraMode = s.mode
	end
	print("RACENDING|camera|shot=0")
end

local function getShowcaseAnchor()
	local plaza = Workspace:FindFirstChild(Config.PlazaName)
	local folder = plaza and plaza:FindFirstChild(Config.SpotsFolder)
	local spot1 = folder and folder:FindFirstChild("Spot1")
	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")

	local fx, fy, fz
	if hrp then
		-- Center softly between the local player and Spot1/circle so solo & group both frame cleanly
		local c = Config.Center
		fx = hrp.Position.X * 0.65 + c.X * 0.35
		fy = (spot1 and spot1:IsA("BasePart") and spot1.Position.Y or 0.3) + CAM.FocusHeight
		fz = hrp.Position.Z * 0.65 + (spot1 and spot1:IsA("BasePart") and spot1.Position.Z or (c.Z - 4.5)) * 0.35
	elseif spot1 and spot1:IsA("BasePart") then
		fx, fy, fz = spot1.Position.X, spot1.Position.Y + CAM.FocusHeight, spot1.Position.Z
	else
		fx, fy, fz = Config.Center.X, CAM.FocusHeight, Config.Center.Z - 4.5
	end

	local forwardX, forwardZ = 0, 1
	if spot1 and spot1:IsA("BasePart") then
		forwardX = spot1.CFrame.LookVector.X
		forwardZ = spot1.CFrame.LookVector.Z
	end
	return fx, fy, fz, forwardX, forwardZ
end

local function clipSafePosition(focus, desired)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local ex = {}
	for _, p in ipairs(Players:GetPlayers()) do
		if p.Character then table.insert(ex, p.Character) end
	end
	params.FilterDescendantsInstances = ex
	local delta = desired - focus
	local hit = Workspace:Raycast(focus, delta, params)
	if hit then
		local dist = (hit.Position - focus).Magnitude
		if dist > 2.5 then
			return focus + delta.Unit * (dist - 0.8)
		end
	end
	return desired
end

local revealControlsBar -- forward declaration
local setLetterbox -- forward declaration

local function startCinematic()
	saveCameraState()
	cinematicActive = true
	cinematicStart = os.clock()
	lastLoggedShot = 0
	player:SetAttribute(CAM.ForceAttribute, true)
	local cam = Workspace.CurrentCamera
	if cam then
		cam.CameraType = Enum.CameraType.Scriptable
	end
	if setLetterbox then setLetterbox(true) end
end

local function finishCinematic()
	if not cinematicActive then return end
	cinematicActive = false
	local cam = Workspace.CurrentCamera
	if cam then
		cam.CameraType = Enum.CameraType.Custom
		if camSaved then cam.FieldOfView = camSaved.fov end
	end
	print("RACENDING|camera|shot=0")
	enterThirdPerson()
	if setLetterbox then setLetterbox(false) end
	if revealControlsBar then revealControlsBar() end
end

local function stepCamera()
	if not cinematicActive then return end
	local cam = Workspace.CurrentCamera
	if not cam then return end
	if cam.CameraType ~= Enum.CameraType.Scriptable then
		cam.CameraType = Enum.CameraType.Scriptable
	end
	local elapsed = os.clock() - cinematicStart
	local sample = Sequence.evaluate(CAM.Shots, elapsed)
	if sample.done then
		finishCinematic()
		return
	end
	if sample.shotIndex ~= lastLoggedShot then
		lastLoggedShot = sample.shotIndex
		print(string.format("RACENDING|camera|shot=%d", sample.shotIndex))
	end
	local fx, fy, fz, fwdX, fwdZ = getShowcaseAnchor()
	local cx, cy, cz, lx, ly, lz = Sequence.cameraCoords(fx, fy, fz, fwdX, fwdZ, sample)
	local focus = Vector3.new(lx, ly, lz)
	local safePos = clipSafePosition(focus, Vector3.new(cx, cy, cz))
	cam.FieldOfView = sample.fov
	cam.CFrame = CFrame.lookAt(safePos, focus)
end

---------------------------------------------------------------- music
local music = nil
local refreshButtons
local function startMusic()
	if music or not Music or not (Config.Music and Config.Music.Enabled) then return end
	local ok, m = pcall(Music.new, Config, Workspace:GetAttribute("RacEndingStart") or now())
	if ok and m then
		music = m
		music:startFade(now() + 0.15)
	else
		warn("[RacEnding] music unavailable: " .. tostring(m))
	end
end
local function toggleMusic()
	if not music then return end
	music:toggleMute()
	if refreshButtons then refreshButtons() end
end

---------------------------------------------------------------- per-frame update (connected only while ending is active)
local endingRenderConn = nil
local function onEndingRenderStep(dt)
	if Workspace:GetAttribute("RacEndingActive") == true then
		if thirdPersonActive and not cinematicActive then bindLivingCameraSubject() end
		local char = player.Character
		local id = localDanceId()
		if char and char.Parent then
			if id and Dances.get(id) then
				playDance(char, id)
				-- After the cinematic finishes, sustained WASD movement cancels your dance cleanly
				if not cinematicActive then
					if thirdPersonActive and player.CameraMode ~= Enum.CameraMode.Classic then
						player.CameraMode = Enum.CameraMode.Classic
					end
					local hum = char:FindFirstChildOfClass("Humanoid")
					if hum and os.clock() - danceSince > Config.MoveCancelGrace and hum.MoveDirection.Magnitude > Config.MoveCancelSpeed then
						moveTime += dt
						if moveTime >= Config.MoveCancelTime then
							moveTime = 0
							request("Stop")
						end
					else
						moveTime = 0
					end
				end
			else
				if activeTrack then stopCurrentTrack() end
			end
		end
		stepCamera()
	end
	if music then
		local okM, errM = pcall(music.step, music, now())
		if not okM then
			warn("[RacEnding] music: " .. tostring(errM))
			music:destroy()
			music = nil
		end
	end
end
local function ensureEndingRenderLoop()
	if not endingRenderConn then
		endingRenderConn = RunService.RenderStepped:Connect(onEndingRenderStep)
	end
end
local function stopEndingRenderLoop()
	if endingRenderConn then
		endingRenderConn:Disconnect()
		endingRenderConn = nil
	end
end

player.CharacterRemoving:Connect(function()
	stopCurrentTrack()
	activeChar = nil
	table.clear(trackCache)
end)

---------------------------------------------------------------- HUD (clean letterbox + victory card + compact controls)
local H = Config.Hud
local hud = nil
local fadeFrame = nil
local topBar, bottomBar = nil, nil
local controlsBar = nil
local buttons = {}

local function corner(parent, r)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, r)
	c.Parent = parent
end
local function stroke(parent, color, transparency, thickness)
	local s = Instance.new("UIStroke")
	s.Color = color
	s.Transparency = transparency
	s.Thickness = thickness or 1.4
	s.Parent = parent
end

local function screen()
	local gui = player:FindFirstChildOfClass("PlayerGui") or player:WaitForChild("PlayerGui", 10)
	if not gui then return nil end
	local s = gui:FindFirstChild("RacEndingHud")
	if not s then
		s = Instance.new("ScreenGui")
		s.Name = "RacEndingHud"
		s.ResetOnSpawn = false
		s.IgnoreGuiInset = true
		s.DisplayOrder = 60
		s.Parent = gui
	end
	return s
end

local function fadeTo(transparency, duration)
	local s = screen()
	if not s then return end
	if not fadeFrame then
		fadeFrame = Instance.new("Frame")
		fadeFrame.Name = "Fade"
		fadeFrame.BackgroundColor3 = Color3.new(0, 0, 0)
		fadeFrame.BorderSizePixel = 0
		fadeFrame.Size = UDim2.fromScale(1, 1)
		fadeFrame.BackgroundTransparency = 1
		fadeFrame.ZIndex = 50
		fadeFrame.Parent = s
	end
	TweenService:Create(fadeFrame, TweenInfo.new(duration, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut), {
		BackgroundTransparency = transparency,
	}):Play()
end

function setLetterbox(on)
	if not (topBar and bottomBar) then return end
	local info = TweenInfo.new(0.8, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
	TweenService:Create(topBar, info, { Size = UDim2.new(1, 0, on and 0.065 or 0, 0) }):Play()
	TweenService:Create(bottomBar, info, { Size = UDim2.new(1, 0, on and 0.065 or 0, 0) }):Play()
end

function refreshButtons()
	if not hud then return end
	local current = localDanceId()
	for id, b in pairs(buttons) do
		if id ~= "music" then
			local on = (id == current) or (id == "stop" and current == nil)
			b.BackgroundColor3 = on and H.Gold or H.Indigo
			b.TextColor3 = on and H.Indigo or H.Silver
			b.BackgroundTransparency = on and 0.08 or 0.28
		end
	end
	if buttons.stop then
		buttons.stop.Text = current and "[X] Stop" or "[R] Dance"
	end
	local mb = buttons.music
	if mb then
		local on = music ~= nil and not music.muted
		mb.Text = on and "[M] Music: On" or "[M] Music: Off"
		mb.BackgroundColor3 = H.Indigo
		mb.TextColor3 = on and H.Gold or H.Silver
		mb.BackgroundTransparency = on and 0.18 or 0.42
	end
end

function revealControlsBar()
	if not controlsBar then return end
	controlsBar.Visible = true
	controlsBar.Position = UDim2.new(0.5, 0, 1, -24)
	TweenService:Create(controlsBar, TweenInfo.new(0.65, Enum.EasingStyle.Quint, Enum.EasingDirection.Out), {
		Position = UDim2.new(0.5, 0, 1, -96),
	}):Play()
end

local function buildHud()
	if hud then return end
	local s = screen()
	if not s then return end
	hud = Instance.new("Frame")
	hud.Name = "Victory"
	hud.BackgroundTransparency = 1
	hud.Size = UDim2.fromScale(1, 1)
	hud.Parent = s

	-- Subtle cinematic letterbox bars (retract when showcase ends)
	topBar = Instance.new("Frame")
	topBar.Name = "LetterboxTop"
	topBar.BackgroundColor3 = Color3.new(0, 0, 0)
	topBar.BorderSizePixel = 0
	topBar.Position = UDim2.fromScale(0, 0)
	topBar.Size = UDim2.new(1, 0, 0, 0)
	topBar.ZIndex = 10
	topBar.Parent = hud

	bottomBar = Instance.new("Frame")
	bottomBar.Name = "LetterboxBottom"
	bottomBar.AnchorPoint = Vector2.new(0, 1)
	bottomBar.BackgroundColor3 = Color3.new(0, 0, 0)
	bottomBar.BorderSizePixel = 0
	bottomBar.Position = UDim2.fromScale(0, 1)
	bottomBar.Size = UDim2.new(1, 0, 0, 0)
	bottomBar.ZIndex = 10
	bottomBar.Parent = hud

	-- Clean, minimal victory title card (fades in smoothly after TitleDelay)
	local banner = Instance.new("Frame")
	banner.Name = "Banner"
	banner.AnchorPoint = Vector2.new(0.5, 0)
	banner.Position = UDim2.new(0.5, 0, 0.09, 0)
	banner.Size = UDim2.new(0, 520, 0, 102)
	banner.BackgroundColor3 = H.Indigo
	banner.BackgroundTransparency = 1
	banner.ZIndex = 15
	banner.Parent = hud
	corner(banner, 12)
	local bStroke = Instance.new("UIStroke")
	bStroke.Color = H.Gold
	bStroke.Transparency = 1
	bStroke.Thickness = 1.4
	bStroke.Parent = banner

	local title = Instance.new("TextLabel")
	title.Name = "Title"
	title.BackgroundTransparency = 1
	title.Position = UDim2.new(0, 16, 0, 8)
	title.Size = UDim2.new(1, -32, 0, 38)
	title.Font = Enum.Font.GothamBlack
	title.TextScaled = true
	title.TextColor3 = H.Gold
	title.TextTransparency = 1
	title.Text = H.Title
	title.ZIndex = 16
	title.Parent = banner

	local sub = Instance.new("TextLabel")
	sub.Name = "Subtitle"
	sub.BackgroundTransparency = 1
	sub.Position = UDim2.new(0, 16, 0, 48)
	sub.Size = UDim2.new(1, -32, 0, 20)
	sub.Font = Enum.Font.GothamMedium
	sub.TextScaled = true
	sub.TextColor3 = H.Silver
	sub.TextTransparency = 1
	sub.Text = H.Subtitle
	sub.ZIndex = 16
	sub.Parent = banner

	-- Mode & Survival death count summary (RacGameMode)
	local modeSummary = ""
	do
		local modeName = ReplicatedStorage:GetAttribute("RacMode") or "Survival"
		-- GM-10: duo comes from the round's RacDuo snapshot, not from who is still in the server
		local isDuo = (ReplicatedStorage:GetAttribute("RacDuo") == true)
		local myDeaths = player:GetAttribute("RacDeaths") or 0
		local totalDeaths = 0
		for _, p in ipairs(Players:GetPlayers()) do
			totalDeaths += (p:GetAttribute("RacDeaths") or 0)
		end
		-- GM-10: team deaths include a partner who left (server keeps their count in RacTeamDeaths)
		local teamAttr = ReplicatedStorage:GetAttribute("RacTeamDeaths")
		if type(teamAttr) == "number" and teamAttr > totalDeaths then
			totalDeaths = teamAttr
		end
		local gmFolder = ReplicatedStorage:FindFirstChild("JayModules") and ReplicatedStorage.JayModules:FindFirstChild("RacGameMode")
		local gmLogic = gmFolder and gmFolder:FindFirstChild("Logic")
		if gmLogic then
			local okL, L = pcall(require, gmLogic)
			if okL and type(L) == "table" and type(L.formatDeathSummary) == "function" then
				modeSummary = L.formatDeathSummary(modeName, isDuo, myDeaths, totalDeaths)
			end
		end
		if modeSummary == "" then
			if modeName == "Hardcore" then
				modeSummary = isDuo and "Hardcore Duos  •  Escaped on 1 Life!" or "Hardcore Mode  •  Escaped on 1 Life!"
			else
				modeSummary = isDuo
					and string.format("Survival Duos  •  Your Deaths: %d  •  Team Deaths: %d", myDeaths, totalDeaths)
					or string.format("Survival Mode  •  Deaths: %d", myDeaths)
			end
		end
	end

	local modeStats = Instance.new("TextLabel")
	modeStats.Name = "ModeStats"
	modeStats.BackgroundTransparency = 1
	modeStats.Position = UDim2.new(0, 16, 0, 72)
	modeStats.Size = UDim2.new(1, -32, 0, 22)
	modeStats.Font = Enum.Font.GothamBold
	modeStats.TextScaled = true
	modeStats.TextColor3 = H.Gold
	modeStats.TextTransparency = 1
	modeStats.Text = modeSummary
	modeStats.ZIndex = 16
	modeStats.Parent = banner

	task.delay(CAM.TitleDelay, function()
		if not banner.Parent then return end
		local info = TweenInfo.new(0.9, Enum.EasingStyle.Sine, Enum.EasingDirection.Out)
		TweenService:Create(banner, info, { BackgroundTransparency = 0.28 }):Play()
		TweenService:Create(bStroke, info, { Transparency = 0.35 }):Play()
		TweenService:Create(title, info, { TextTransparency = 0 }):Play()
		TweenService:Create(sub, info, { TextTransparency = 0.1 }):Play()
		TweenService:Create(modeStats, info, { TextTransparency = 0.05 }):Play()
	end)

	-- Compact dance controls bar (hidden during the 12s cinematic, slides in cleanly on handoff)
	controlsBar = Instance.new("Frame")
	controlsBar.Name = "DanceBar"
	controlsBar.AnchorPoint = Vector2.new(0.5, 1)
	controlsBar.Position = UDim2.new(0.5, 0, 1, -96)
	controlsBar.Size = UDim2.new(0, 920, 0, 40)
	controlsBar.BackgroundTransparency = 1
	controlsBar.Visible = false
	controlsBar.ZIndex = 15
	controlsBar.Parent = hud

	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.Padding = UDim.new(0, 8)
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Parent = controlsBar

	local barScale = Instance.new("UIScale")
	barScale.Parent = controlsBar
	local function fitBar()
		local w = hud.AbsoluteSize.X
		if w <= 0 then
			local cam = Workspace.CurrentCamera
			w = cam and cam.ViewportSize.X or 920
		end
		barScale.Scale = math.clamp((w - 16) / 920, 0.35, 1)
	end
	hud:GetPropertyChangedSignal("AbsoluteSize"):Connect(fitBar)
	fitBar()

	local function makeButton(key, text, order, width, onClick)
		local b = Instance.new("TextButton")
		b.Name = "Button_" .. tostring(key)
		b.LayoutOrder = order
		b.Size = UDim2.new(0, width, 1, 0)
		b.AutoButtonColor = true
		b.Modal = true
		b.BackgroundColor3 = H.Indigo
		b.BackgroundTransparency = 0.28
		b.Font = Enum.Font.GothamBold
		b.TextSize = 14
		b.TextColor3 = H.Silver
		b.Text = text
		b.ZIndex = 16
		b.Parent = controlsBar
		corner(b, 8)
		stroke(b, H.Gold, 0.5, 1.1)
		b.Activated:Connect(onClick)
		buttons[key] = b
		return b
	end

	for _, d in ipairs(Config.Dances) do
		makeButton(d.id, string.format("[%d] %s", d.id, d.name), d.id, 152, function()
			request("Dance", d.id)
		end)
	end
	makeButton("stop", "[X] Stop", 10, 118, function()
		if localDanceId() then request("Stop") else request("Resume") end
	end)
	makeButton("music", "[M] Music: On", 11, 134, toggleMusic)
	refreshButtons()
	UserInputService.MouseIconEnabled = true
end
player:GetAttributeChangedSignal("RacEndingDance"):Connect(refreshButtons)

---------------------------------------------------------------- keybinds
local KEYS = {
	[Enum.KeyCode.One] = 1, [Enum.KeyCode.Two] = 2, [Enum.KeyCode.Three] = 3, [Enum.KeyCode.Four] = 4,
	[Enum.KeyCode.KeypadOne] = 1, [Enum.KeyCode.KeypadTwo] = 2, [Enum.KeyCode.KeypadThree] = 3, [Enum.KeyCode.KeypadFour] = 4,
}
local function handleKey(keyCode)
	if Workspace:GetAttribute("RacEndingActive") ~= true then return false end
	if UserInputService:GetFocusedTextBox() ~= nil then return false end
	local id = KEYS[keyCode]
	if id then
		request("Dance", id)
	elseif keyCode == Enum.KeyCode.X then
		request("Stop")
	elseif keyCode == Enum.KeyCode.R then
		request("Resume")
	elseif keyCode == Enum.KeyCode.M then
		toggleMusic()
	else
		return false
	end
	return true
end
ContextActionService:BindActionAtPriority("RacEndingKeys", function(_, state, input)
	if state == Enum.UserInputState.Begin and handleKey(input.KeyCode) then
		return Enum.ContextActionResult.Sink
	end
	return Enum.ContextActionResult.Pass
end, false, 10000, Enum.KeyCode.One, Enum.KeyCode.Two, Enum.KeyCode.Three, Enum.KeyCode.Four,
	Enum.KeyCode.KeypadOne, Enum.KeyCode.KeypadTwo, Enum.KeyCode.KeypadThree, Enum.KeyCode.KeypadFour,
	Enum.KeyCode.X, Enum.KeyCode.R, Enum.KeyCode.M)

---------------------------------------------------------------- ending lifecycle
local endingStarted = false
local function beginShowcase()
	if endingStarted then return end
	endingStarted = true
	sprintGui = player:WaitForChild("PlayerGui"):FindFirstChild("SprintMeterGui")
	if sprintGui and sprintGui:IsA("ScreenGui") then
		sprintGuiEnabled = sprintGui.Enabled
		sprintGui.Enabled = false
	end
	ensureEndingRenderLoop()
	UserInputService.MouseIconEnabled = true
	buildHud()
	startMusic()
	startCinematic()
end

local function endShowcase()
	endingStarted = false
	if sprintGui and sprintGui.Parent and sprintGuiEnabled ~= nil then
		sprintGui.Enabled = sprintGuiEnabled
	end
	sprintGui, sprintGuiEnabled = nil, nil
	stopEndingRenderLoop()
	stopCurrentTrack()
	restoreCameraAll()
	if music then music:destroy() music = nil end
	if hud then hud:Destroy() hud = nil topBar = nil bottomBar = nil controlsBar = nil buttons = {} end
	if fadeFrame then fadeFrame.BackgroundTransparency = 1 end
end

local arrivedAt = nil
if remote then
	remote.OnClientEvent:Connect(function(kind)
		if kind == "Begin" then
			arrivedAt = nil
			fadeTo(0, Config.FadeOutDuration)
			task.delay(Config.FadeHold + 2.5, function()
				if not arrivedAt then fadeTo(1, Config.FadeInDuration) end
			end)
		elseif kind == "Arrived" then
			arrivedAt = os.clock()
			beginShowcase()
			fadeTo(1, Config.FadeInDuration)
		end
	end)
end

local function onActiveChanged()
	if Workspace:GetAttribute("RacEndingActive") == true then
		task.delay(Config.FadeHold + 0.35, function()
			if Workspace:GetAttribute("RacEndingActive") == true and not endingStarted then
				beginShowcase()
				fadeTo(1, Config.FadeInDuration)
			end
		end)
	else
		if endingStarted then endShowcase() end
	end
end
Workspace:GetAttributeChangedSignal("RacEndingActive"):Connect(onActiveChanged)
if Workspace:GetAttribute("RacEndingActive") == true then onActiveChanged() end
