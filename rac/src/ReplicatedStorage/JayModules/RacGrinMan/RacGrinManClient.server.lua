-- RacGrinManClient (Script, RunContext = Client via RacGrinManClient.meta.json)
-- Client companion for Workspace.RacGrinMan (rb41, Dec 21 2026):
--   1. 10 Hz light-beam/candle reporter to server (supports SpotLight flashlight & PointLight candle).
--   2. Local-space subtle motion (freezes DEAD STILL when State == "frozen"; creep sway while chasing).
--   3. Client-only face jumpscare (ScreenGui ViewportFrame, zero world lights, zero Neon) with NEW verified
--      sound (NEVER 9114826037), ~4 s WalkSpeed slow mirror (cooperates with DanCarry/freezes), and
--      ~3 s flashlight/candle kill (RenderStep override after JayFlashlightBeam, then clean restore).

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")
local ContentProvider = game:GetService("ContentProvider")
local TweenService = game:GetService("TweenService")

local player = Players.LocalPlayer
if not player then return end

local SNAP_DIST = 12
local LIGHT_KILL_BIND = "RacGrinManLightKill"
local SLOW_SPEED = 7.5

-- Verified public @ProSoundEffects audio IDs (NEVER 9114826037)
local DEFAULT_ROAR_ID = "rbxassetid://9113985604"
local DEFAULT_SHRIEK_ID = "rbxassetid://9118187466"

local function log(fmt, ...)
	print("RACGRINMAN|CLIENT|" .. string.format(fmt, ...))
end

local m = workspace:WaitForChild("RacGrinMan", 240)
if not m then
	log("FAILED|Workspace.RacGrinMan never appeared")
	return
end
do
	local t0 = os.clock()
	while not m:GetAttribute("Built") and os.clock() - t0 < 30 do
		task.wait(0.2)
	end
end

local rootPart = m.PrimaryPart or m:FindFirstChild("GrinManRoot")
local spineLocal = m:GetAttribute("PivotSpineLocal")
local neckLocal = m:GetAttribute("PivotNeckLocal")
local sideLocal = m:GetAttribute("AxisSideLocal")
local headFwdLocal = m:GetAttribute("HeadFwdLocal")
if not rootPart or typeof(spineLocal) ~= "Vector3" or typeof(neckLocal) ~= "Vector3"
	or typeof(sideLocal) ~= "Vector3" or typeof(headFwdLocal) ~= "Vector3" then
	log("FAILED|pivot attributes or GrinManRoot missing")
	return
end

local lightReportRemote = ReplicatedStorage:WaitForChild("RacGrinManLightReport", 30)
local scareRemote = ReplicatedStorage:WaitForChild("RacGrinManScare", 30)

task.wait(0.35)

local parts, relCFs, groups = {}, {}, {}
local initRootCF = rootPart.CFrame
for _, d in ipairs(m:GetDescendants()) do
	if d:IsA("BasePart") then
		local g = d:GetAttribute("GmGroup")
		if g == "upper" or g == "head" then
			table.insert(parts, d)
			table.insert(relCFs, initRootCF:ToObjectSpace(d.CFrame))
			table.insert(groups, g)
		end
	end
end
log("READY|%d moving parts", #parts)

---------------------------------------------------------------- 1. preload scare sounds (client-only)
local scareGroup = Instance.new("SoundGroup")
scareGroup.Name = "RacGrinManScareGroup"
scareGroup.Volume = 1
scareGroup.Parent = SoundService
do
	local dist = Instance.new("DistortionSoundEffect")
	dist.Level = 0.55
	dist.Parent = scareGroup
	local rev = Instance.new("ReverbSoundEffect")
	rev.DecayTime = 1.4
	rev.WetLevel = -6
	rev.DryLevel = 0
	rev.Parent = scareGroup
end

task.spawn(function()
	local s1 = Instance.new("Sound"); s1.SoundId = DEFAULT_ROAR_ID
	local s2 = Instance.new("Sound"); s2.SoundId = DEFAULT_SHRIEK_ID
	pcall(function() ContentProvider:PreloadAsync({ s1, s2 }) end)
	s1:Destroy()
	s2:Destroy()
end)

local function playScareSounds(roarId, shriekId)
	local specs = {
		{ id = roarId or DEFAULT_ROAR_ID, vol = 3.2, speed = 1.05, delay = 0, maxLen = 2.6 },
		{ id = shriekId or DEFAULT_SHRIEK_ID, vol = 2.4, speed = 0.88, delay = 0.04, maxLen = 2.2 },
		{ id = roarId or DEFAULT_ROAR_ID, vol = 2.2, speed = 0.72, delay = 0.10, maxLen = 2.8 },
	}
	for _, sp in ipairs(specs) do
		local function go()
			local s = Instance.new("Sound")
			s.Name = "GrinManScareSfx"
			s.SoundId = sp.id
			s.Volume = sp.vol
			s.PlaybackSpeed = sp.speed
			s.SoundGroup = scareGroup
			s.Parent = SoundService
			local done = false
			local function cleanup()
				if done then return end
				done = true
				pcall(function() s:Stop() end)
				s:Destroy()
			end
			s.Ended:Connect(cleanup)
			pcall(function() SoundService:PlayLocalSound(s) end)
			task.delay(sp.maxLen, cleanup)
		end
		if sp.delay > 0 then task.delay(sp.delay, go) else go() end
	end
end

---------------------------------------------------------------- 2. 3-second flashlight/candle kill
local lightDeadUntil = 0
local lightKillBound = false

local function setBeamRigDisabled()
	local cam = workspace.CurrentCamera
	local rig = cam and cam:FindFirstChild("JayFlashlightBeam")
	if rig then
		for _, c in ipairs(rig:GetDescendants()) do
			if c:IsA("Light") or (c:IsA("ParticleEmitter") and c.Name == "CandleFlame") then
				c.Enabled = false
			end
		end
	end
	local char = player.Character
	if char then
		for _, nm in ipairs({ "Held_Flashlight", "Held_Candle" }) do
			local held = char:FindFirstChild(nm)
			if held then
				for _, c in ipairs(held:GetDescendants()) do
					if c:IsA("Light") then
						c.Enabled = false
					end
				end
			end
		end
	end
end

local function killLightFor(duration)
	local untilT = os.clock() + duration
	if untilT > lightDeadUntil then
		lightDeadUntil = untilT
	end
	local cam = workspace.CurrentCamera
	local rig = cam and cam:FindFirstChild("JayFlashlightBeam")
	local smoke = rig and rig:FindFirstChild("CandleSmoke")
	if smoke and smoke:IsA("ParticleEmitter") then
		smoke:Emit(10)
	end
	if not lightKillBound then
		lightKillBound = true
		RunService:BindToRenderStep(LIGHT_KILL_BIND, Enum.RenderPriority.Camera.Value + 5, function()
			if os.clock() >= lightDeadUntil then
				RunService:UnbindFromRenderStep(LIGHT_KILL_BIND)
				lightKillBound = false
				return
			end
			setBeamRigDisabled()
		end)
	end
end

---------------------------------------------------------------- 3. client-side WalkSpeed slow mirror
local slowUntil = 0
local function applyClientSlow(duration)
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not hum or hum.Health <= 0 then return end
	if hum.WalkSpeed <= 0 or char:GetAttribute("MonsterCaptured") or player:GetAttribute("DanControlsLocked") or hum.Sit then
		return
	end
	local prevWS = hum.WalkSpeed
	slowUntil = math.max(slowUntil, os.clock() + duration)
	task.spawn(function()
		while os.clock() < slowUntil do
			if not hum or not hum.Parent or hum.Health <= 0 then return end
			if char:GetAttribute("MonsterCaptured") or player:GetAttribute("DanControlsLocked") or hum.Sit or hum.WalkSpeed == 0 then
				return
			end
			if hum.WalkSpeed > SLOW_SPEED + 0.1 then
				hum.WalkSpeed = SLOW_SPEED
			end
			task.wait(0.08)
		end
		if hum and hum.Parent and hum.Health > 0 and hum.WalkSpeed > 0 then
			if not char:GetAttribute("MonsterCaptured") and not player:GetAttribute("DanControlsLocked") then
				if math.abs(hum.WalkSpeed - SLOW_SPEED) <= 1.0 then
					hum.WalkSpeed = prevWS
				end
			end
		end
	end)
end

---------------------------------------------------------------- 4. ScreenGui face jumpscare (ViewportFrame clone)
local scareActive = false
local function buildFaceClone()
	local saved = {}
	local function keep(inst)
		saved[inst] = inst.Archivable
		inst.Archivable = true
	end
	keep(m)
	for _, d in ipairs(m:GetDescendants()) do keep(d) end
	local ok, clone = pcall(function() return m:Clone() end)
	for inst, v in pairs(saved) do pcall(function() inst.Archivable = v end) end
	if not ok or not clone then return nil end
	clone.Name = "GrinManFaceClone"
	for _, d in ipairs(clone:GetDescendants()) do
		if d:IsA("BaseScript") or d:IsA("Sound") or d:IsA("Light") or d:IsA("SurfaceGui") or d:IsA("BillboardGui") then
			d:Destroy()
		elseif d:IsA("BasePart") then
			d.Anchored = true
			d.CanCollide = false
			d.CastShadow = false
			if d.Material == Enum.Material.Neon then
				d.Material = Enum.Material.SmoothPlastic
			end
		end
	end
	return clone
end

local function playFaceJumpscare(payload)
	if workspace:GetAttribute("RacEndingActive") then return end
	if scareActive then return end
	scareActive = true

	local slowDur = (type(payload) == "table" and payload.slowDuration) or 4.0
	local lightDur = (type(payload) == "table" and payload.lightKillDuration) or 3.0
	local roarId = type(payload) == "table" and payload.roarId or DEFAULT_ROAR_ID
	local shriekId = type(payload) == "table" and payload.shriekId or DEFAULT_SHRIEK_ID

	killLightFor(lightDur)
	applyClientSlow(slowDur)
	playScareSounds(roarId, shriekId)

	local pgui = player:FindFirstChildOfClass("PlayerGui")
	if not pgui then
		scareActive = false
		return
	end

	local gui = Instance.new("ScreenGui")
	gui.Name = "RacGrinManScareGui"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 120
	gui.Parent = pgui

	local bg = Instance.new("Frame")
	bg.Name = "Backdrop"
	bg.Size = UDim2.fromScale(1, 1)
	bg.BackgroundColor3 = Color3.fromRGB(4, 3, 5)
	bg.BackgroundTransparency = 0.08
	bg.BorderSizePixel = 0
	bg.Parent = gui

	local vp = Instance.new("ViewportFrame")
	vp.Name = "FaceView"
	vp.Size = UDim2.fromScale(1.12, 1.12)
	vp.Position = UDim2.fromScale(-0.06, -0.06)
	vp.BackgroundTransparency = 1
	vp.Ambient = Color3.fromRGB(145, 138, 132)
	vp.LightColor = Color3.fromRGB(235, 224, 210)
	vp.LightDirection = Vector3.new(0.1, -0.25, -1)
	vp.Parent = bg

	local wm = Instance.new("WorldModel")
	wm.Parent = vp

	local clone = buildFaceClone()
	local vpCam = Instance.new("Camera")
	vpCam.FieldOfView = 46
	vpCam.Parent = vp
	vp.CurrentCamera = vpCam

	if clone then
		clone.Parent = wm
		local cranium = clone:FindFirstChild("Cranium", true)
		local focus = cranium and cranium.Position or (clone:GetPivot().Position + Vector3.new(0, 2.6, 0))
		local faceFwd = cranium and cranium.CFrame.LookVector or clone:GetPivot().LookVector
		local pin = clone:FindFirstChild("Pinprick", true)
		if pin and pin:IsA("BasePart") then
			local toEyes = (pin.Position - focus)
			if toEyes.Magnitude > 0.01 then
				faceFwd = Vector3.new(toEyes.X, 0, toEyes.Z).Unit
			end
		end
		local startPos = focus + faceFwd * 2.4 + Vector3.new(0, -0.05, 0)
		local slamPos = focus + faceFwd * 1.08 + Vector3.new(0, -0.04, 0)
		vpCam.CFrame = CFrame.lookAt(startPos, focus)

		local t0 = os.clock()
		local slamT, holdT = 0.12, 0.82
		local conn
		conn = RunService.RenderStepped:Connect(function()
			local elapsed = os.clock() - t0
			if elapsed >= slamT + holdT then
				conn:Disconnect()
				return
			end
			local a = math.clamp(elapsed / slamT, 0, 1)
			local pos = startPos:Lerp(slamPos, a)
			local jx = (math.random() - 0.5) * 0.09
			local jy = (math.random() - 0.5) * 0.09
			vpCam.FieldOfView = 48 - 14 * a
			vpCam.CFrame = CFrame.lookAt(pos + Vector3.new(jx, jy, 0), focus)
		end)
	end

	task.delay(0.95, function()
		local tw = TweenService:Create(bg, TweenInfo.new(0.28, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { BackgroundTransparency = 1 })
		local tw2 = TweenService:Create(vp, TweenInfo.new(0.28, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { ImageTransparency = 1 })
		tw:Play()
		tw2:Play()
		tw.Completed:Wait()
		if gui and gui.Parent then
			gui:Destroy()
		end
		scareActive = false
	end)
end

if scareRemote then
	scareRemote.OnClientEvent:Connect(playFaceJumpscare)
end

---------------------------------------------------------------- 5. 10 Hz light state reporter
local function readPlayerLightState()
	if os.clock() < lightDeadUntil then
		return false
	end
	local cam = workspace.CurrentCamera
	if not cam then return false end

	local rig = cam:FindFirstChild("JayFlashlightBeam")
	if rig then
		local sl = rig:FindFirstChildWhichIsA("SpotLight", true)
		if sl and sl.Enabled and sl.Brightness > 0.05 then
			local p = sl.Parent
			local origin = (p and p:IsA("BasePart")) and p.Position or cam.CFrame.Position
			local dir = (p and p:IsA("BasePart")) and p.CFrame.LookVector or cam.CFrame.LookVector
			return true, "spot", origin, dir, sl.Range, math.rad(sl.Angle * 0.5)
		end
		local pl = rig:FindFirstChildWhichIsA("PointLight", true)
		if pl and pl.Enabled and pl.Brightness > 0.05 then
			local p = pl.Parent
			local origin = (p and p:IsA("BasePart")) and p.Position or cam.CFrame.Position
			return true, "point", origin, cam.CFrame.LookVector, math.max(pl.Range + 3, 16), math.rad(55)
		end
	end

	local char = player.Character
	if char then
		for _, nm in ipairs({ "Held_Flashlight", "Held_Candle" }) do
			local held = char:FindFirstChild(nm)
			if held then
				local sl = held:FindFirstChildWhichIsA("SpotLight", true)
				if sl and sl.Enabled and sl.Brightness > 0.05 then
					local p = sl.Parent
					local origin = (p and p:IsA("BasePart")) and p.Position or cam.CFrame.Position
					return true, "spot", origin, cam.CFrame.LookVector, sl.Range, math.rad(sl.Angle * 0.5)
				end
				local pl = held:FindFirstChildWhichIsA("PointLight", true)
				if pl and pl.Enabled and pl.Brightness > 0.05 then
					local p = pl.Parent
					local origin = (p and p:IsA("BasePart")) and p.Position or cam.CFrame.Position
					return true, "point", origin, cam.CFrame.LookVector, math.max(pl.Range + 3, 16), math.rad(55)
				end
			end
		end
	end

	return false
end

if lightReportRemote then
	-- rb44 perf: poll the light 10x/s as before, but only send when the state changed meaningfully
	-- (on/off, SpotLight vs PointLight, look dot < 0.995, origin moved > 1 stud) or when the ~0.3 s
	-- heartbeat is due (keeps the server's 0.65 s report lifetime fresh). One final "off" on leaving.
	local HEARTBEAT = 0.3
	local DIR_DOT = 0.995
	local MOVE_DIST = 1.0
	task.spawn(function()
		local wasInBasement = false
		local sent, sOn, sKind, sOrigin, sDir, sRange, sHalf = false, false, nil, nil, nil, nil, nil
		local sAt = 0
		while m and m.Parent do
			task.wait(0.1)
			if ReplicatedStorage:GetAttribute("RacGameStarted") ~= true then
				continue
			end
			local now = os.clock()
			local char = player.Character
			local hrp = char and char:FindFirstChild("HumanoidRootPart")
			local inZone = hrp ~= nil and hrp.Position.Y < -3.5
			if inZone then
				wasInBasement = true
				local isOn, kind, origin, dir, range, halfAng = readPlayerLightState()
				isOn = isOn == true
				local changed = (not sent) or (isOn ~= sOn)
				if isOn and not changed then
					changed = kind ~= sKind
						or (dir and sDir and dir.Unit:Dot(sDir) < DIR_DOT)
						or (origin and sOrigin and (origin - sOrigin).Magnitude > MOVE_DIST)
						or (range ~= nil and sRange ~= nil and math.abs(range - sRange) > 0.5)
				end
				if changed or now - sAt >= HEARTBEAT then
					if isOn then
						lightReportRemote:FireServer(true, kind, origin, dir, range, halfAng)
						sKind, sOrigin, sDir = kind, origin, dir and dir.Unit or nil
						sRange, sHalf = range, halfAng
					else
						lightReportRemote:FireServer(false)
					end
					sent, sOn, sAt = true, isOn, now
				end
			elseif wasInBasement then
				wasInBasement = false
				lightReportRemote:FireServer(false) -- final off / left basement
				sent, sOn = false, false
			end
		end
	end)
end

---------------------------------------------------------------- 6. local-space animation (frozen dead still when lit)
local UP = Vector3.yAxis
local function about(p, axis, ang)
	return CFrame.new(p) * CFrame.fromAxisAngle(axis, ang) * CFrame.new(-p)
end

local yaw, pitch = 0, 0
local cfs = table.create(#parts)
local cachedHrp = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
player.CharacterAdded:Connect(function(ch)
	cachedHrp = ch:WaitForChild("HumanoidRootPart", 10)
end)
player.CharacterRemoving:Connect(function()
	cachedHrp = nil
end)
local gameStartedCached = ReplicatedStorage:GetAttribute("RacGameStarted") == true
ReplicatedStorage:GetAttributeChangedSignal("RacGameStarted"):Connect(function()
	gameStartedCached = ReplicatedStorage:GetAttribute("RacGameStarted") == true
end)
local grinStateCached = m:GetAttribute("State") or "idle"
m:GetAttributeChangedSignal("State"):Connect(function()
	grinStateCached = m:GetAttribute("State") or "idle"
end)

RunService.RenderStepped:Connect(function(dt)
	local cam = workspace.CurrentCamera
	if not cam or not m.Parent or not rootPart.Parent then
		return
	end
	local state = grinStateCached
	if state == "frozen" then
		return
	end

	local rootCF = rootPart.CFrame
	local neckWorld = rootCF:PointToWorldSpace(neckLocal)
	if (cam.CFrame.Position - neckWorld).Magnitude > 55 then
		return
	end

	local now = os.clock()
	local breath = (state == "chasing")
		and (math.sin(now * 11) * 0.045)
		or (math.sin(now * 2 * math.pi / 5.2) * 0.012)

	local tgtYaw = math.sin(now * 2 * math.pi / 9.0) * 0.06
	local tgtPitch = math.sin(now * 2 * math.pi / 13.0) * 0.03

	local hrp = (gameStartedCached and cachedHrp and cachedHrp.Parent) and cachedHrp or nil
	local dist = math.huge
	if hrp then
		local targetWorld = hrp.Position + Vector3.new(0, 1.5, 0)
		dist = (hrp.Position - neckWorld).Magnitude
		if dist < SNAP_DIST or state == "chasing" then
			local targetLocal = rootCF:PointToObjectSpace(targetWorld)
			local d = targetLocal - neckLocal
			local flat = Vector3.new(d.X, 0, d.Z)
			if flat.Magnitude > 0.1 then
				local u = flat.Unit
				tgtYaw = math.clamp(math.atan2(headFwdLocal:Cross(u).Y, headFwdLocal:Dot(u)), -1.35, 1.35)
				tgtPitch = -math.clamp(math.atan2(d.Y, flat.Magnitude), -0.5, 0.6)
			end
		end
	end

	local rate = (dist < SNAP_DIST or state == "chasing") and 14 or 1.4
	local a = 1 - math.exp(-rate * math.min(dt, 0.1))
	yaw += (tgtYaw - yaw) * a
	pitch += (tgtPitch - pitch) * a

	local uT = about(spineLocal, sideLocal, breath)
	local hT = uT * about(neckLocal, UP, yaw) * about(neckLocal, sideLocal, pitch)
	for i = 1, #parts do
		local localCF = (groups[i] == "head" and hT or uT) * relCFs[i]
		cfs[i] = rootCF * localCF
	end
	workspace:BulkMoveTo(parts, cfs, Enum.BulkMoveMode.FireCFrameChanged)
end)
