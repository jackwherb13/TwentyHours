-- RacBasementScaresClient: Rat-Man FULL-SCREEN FACE jumpscare (client side, RunContext = Client).
-- Contract with RacBasement (RAC builder): Workspace.RacBasement.RatMan, PrimaryPart RatManRoot (2.15 above feet,
-- scaled 0.6714), faces its LookVector (-Z), eyes ~2.26 above RatManRoot, JumpscareReady = true set last. Stop the turner
-- with attribute Triggered = true AND the BoolValue "Triggered" = true. Server side: RacBasementScares/init.server.lua
-- listens on ReplicatedStorage.RacBasementScaresRatManTrigger and sets both on the server too.
-- The scare is a GUI takeover: a full-screen ViewportFrame + WorldModel holding a clone of RatMan, framed point-blank on
-- his face. Viewport lighting only (Ambient / LightColor / LightDirection): no Light instances, no Neon anywhere.
-- Never harms/teleports the player (movement is frozen ~1s and always restored). No "door" in any instance name.
-- Never the catch scream 9114826037. Log tag: RACSCARES|RATMAN|...

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local ContentProvider = game:GetService("ContentProvider")
-- jumpscare sfx (Dec 17 2026, Gabe 8:49 AM): extra rat screech / creature shriek / bite layers from RacJumpscareSfx
local JumpscareSfx = require(script.Parent.Parent:WaitForChild("RacJumpscareSfx")) -- this script lives in JayModules.RacBasementScares
local Workspace = game:GetService("Workspace")

local player = Players.LocalPlayer
if not player then return end

local function log(fmt, ...)
	local ok, s = pcall(string.format, fmt, ...)
	print("RACSCARES|RATMAN|" .. (ok and s or tostring(fmt)))
end

log("INIT|client start (full-screen face scare v3)")

---------------------------------------------------------------- tuning
local TRIGGER_DIST = 6
local COOLDOWN = 90
local FACE_UP = 2.26 -- eyes ~2.26 above RatManRoot (fallback if the eye parts can't be found in the clone)
-- Viewport camera distances are measured from the face point (between the eyes and the nose) toward the camera.
-- Scaled head (0.6714): skull 0.97 wide x 1.09 tall, brow-to-buck-teeth 0.84, ears span 1.98, whiskers span ~1.9.
-- At FOV 32 and 1.0 stud the view is ~0.57 tall x ~1.02 wide (16:9), before the 1.16x oversized frame crops it further:
-- eyes, snout, whiskers and teeth fill the screen edge to edge.
local START_DIST, START_FOV = 3.2, 58
local SLAM_DIST, SLAM_FOV = 1.0, 32
local SLAM_T = 0.11
local HOLD_T = 1.15
local BLACK_T = 0.32
local FADE_T = 0.35
local FREEZE_T = 1.0
local REMOTE_NAME = "RacBasementScaresRatManTrigger"
local SHAKE_BIND = "RacBasementScaresRatManShake"

---------------------------------------------------------------- layered sting (all IDs verified in src\, never 9114826037)
-- 9126003568 "Steel Lockers Light Opens Closes Bigger Slam (SFX)" (AtmosphereConfig LockerSlam, RacNorthEast2 jumpscare)
-- 9116604192 "Metal Door Creak 1 (SFX)" (AtmosphereConfig MetalDoorCreak, RacBasement) pitched way up = metal shriek
-- 9116275998 "Lightning Flashes Quick Electrical Bursts 13 (SFX)" (AtmosphereConfig LightPop) = electric crackle
local stingGroup = Instance.new("SoundGroup")
stingGroup.Name = "RatManStingGroup"
stingGroup.Volume = 1
stingGroup.Parent = SoundService
local dist = Instance.new("DistortionSoundEffect")
dist.Name = "RatManStingDistortion"
dist.Level = 0.75
dist.Priority = 1
dist.Parent = stingGroup
local eq = Instance.new("EqualizerSoundEffect")
eq.Name = "RatManStingEq"
eq.LowGain = 4
eq.MidGain = 7
eq.HighGain = 9
eq.Priority = 2
eq.Parent = stingGroup

local LAYERS = {
	{ name = "RatManStingSlam", id = 9126003568, vol = 4.0, speed = 1.0, note = "main slam" },
	{ name = "RatManStingHigh", id = 9126003568, vol = 2.6, speed = 1.45, note = "detuned high slam" },
	{ name = "RatManStingBoom", id = 9126003568, vol = 3.5, speed = 0.55, note = "low boom" },
	{ name = "RatManStingShriek", id = 9116604192, vol = 2.8, speed = 2.3, note = "metal creak pitched up = shriek" },
	{ name = "RatManStingCrackle", id = 9116275998, vol = 2.2, speed = 0.8, note = "electric crackle under the strobe" },
}
local stings = {}
-- jumpscare sfx (Dec 17 2026): sharp rat screech, creature shriek, and a wet bite, on top of the slam layers above
local ratExtraGroup = JumpscareSfx.group("RatManJumpscareSfx", { distortion = 0.6, pitch = 1.12, eq = { -3, 4, 8 } })
local RAT_EXTRA = {
	{ name = "RatScreech", id = JumpscareSfx.IDS.RatScreech, vol = 5.0, speed = 1.2, maxLen = 2.5 },
	{ name = "CreatureShriek", id = JumpscareSfx.IDS.CreatureShriek, vol = 4.0, speed = 1.25, maxLen = 2.5 },
	{ name = "Bite", id = JumpscareSfx.IDS.KnifeStab, vol = 4.0, speed = 1.1, delay = 0.08, maxLen = 1.5 },
	{ name = "RatScreech2", id = JumpscareSfx.IDS.RatScreech, vol = 3.5, speed = 1.45, delay = 0.45, maxLen = 2.5 },
}
JumpscareSfx.preload("RatMan", RAT_EXTRA)
for _, L in ipairs(LAYERS) do
	local s = Instance.new("Sound")
	s.Name = L.name
	s.SoundId = "rbxassetid://" .. tostring(L.id)
	s.Volume = L.vol
	s.PlaybackSpeed = L.speed
	s.SoundGroup = stingGroup
	s.Parent = SoundService
	table.insert(stings, { sound = s, layer = L })
end
task.spawn(function()
	local list = {}
	for _, st in ipairs(stings) do table.insert(list, st.sound) end
	pcall(function() ContentProvider:PreloadAsync(list) end)
	local t = os.clock()
	for _, st in ipairs(stings) do
		while not st.sound.IsLoaded and os.clock() - t < 10 do task.wait(0.1) end
		log("SOUND|%s|%s|loaded=%s|len=%.2f|vol %.1f|speed %.2f|%s|distortion %.2f + eq L%d M%d H%d",
			st.sound.Name, st.sound.SoundId, tostring(st.sound.IsLoaded), st.sound.TimeLength, st.sound.Volume,
			st.sound.PlaybackSpeed, st.layer.note, dist.Level, eq.LowGain, eq.MidGain, eq.HighGain)
	end
end)

---------------------------------------------------------------- wait for RatMan (up to 60s)
local t0 = os.clock()
local function timeLeft() return 60 - (os.clock() - t0) end
local basement = Workspace:FindFirstChild("RacBasement")
while not basement and timeLeft() > 0 do
	task.wait(0.25)
	basement = Workspace:FindFirstChild("RacBasement")
end
local ratMan = basement and basement:FindFirstChild("RatMan")
while basement and not ratMan and timeLeft() > 0 do
	task.wait(0.25)
	ratMan = basement:FindFirstChild("RatMan")
end
while ratMan and ratMan:GetAttribute("JumpscareReady") ~= true and timeLeft() > 0 do
	task.wait(0.25)
end
local ratRoot = nil
if ratMan then
	ratRoot = (ratMan:IsA("Model") and ratMan.PrimaryPart) or ratMan:FindFirstChild("RatManRoot")
	while not ratRoot and timeLeft() > 0 do
		task.wait(0.25)
		ratRoot = (ratMan:IsA("Model") and ratMan.PrimaryPart) or ratMan:FindFirstChild("RatManRoot")
	end
end
if not basement or not ratMan or ratMan:GetAttribute("JumpscareReady") ~= true or not ratRoot or not ratRoot:IsA("BasePart") then
	log("TIMEOUT|RatMan not ready after 60s|basement=%s|ratMan=%s|ready=%s|root=%s",
		tostring(basement ~= nil), tostring(ratMan ~= nil), tostring(ratMan and ratMan:GetAttribute("JumpscareReady")), tostring(ratRoot ~= nil))
	return
end
do
	local p = ratRoot.Position
	log("READY|pos=%.2f,%.2f,%.2f|after %.1fs|scale %.4f", p.X, p.Y, p.Z, os.clock() - t0,
		ratMan:IsA("Model") and ratMan:GetScale() or 1)
end

---------------------------------------------------------------- state
local triggeredThisRound = false
local busy = false

local function showWorldCopy()
	for _, d in ipairs(ratMan:GetDescendants()) do
		if d:IsA("BasePart") then
			d.LocalTransparencyModifier = 0
		elseif d:IsA("SurfaceGui") or d:IsA("BillboardGui") then
			d.Enabled = true
		elseif d:IsA("Decal") or d:IsA("Texture") then
			d.Transparency = 0
		end
	end
end

local prevGameStarted = ReplicatedStorage:GetAttribute("RacGameStarted") == true
ReplicatedStorage:GetAttributeChangedSignal("RacGameStarted"):Connect(function()
	local nowStarted = ReplicatedStorage:GetAttribute("RacGameStarted") == true
	if nowStarted and not prevGameStarted then
		triggeredThisRound = false
		showWorldCopy()
	end
	prevGameStarted = nowStarted
end)

local function stopTurner()
	-- ratman1 (duo): per-player signal, local to this client, so the turner stops at once for this player only.
	player:SetAttribute("RacRatManTriggered", true)
	ratMan:SetAttribute("Triggered", true)
	local tv = ratMan:FindFirstChild("Triggered")
	if tv and tv:IsA("BoolValue") then tv.Value = true end
	local remote = ReplicatedStorage:FindFirstChild(REMOTE_NAME)
	if remote and remote:IsA("RemoteEvent") then
		pcall(function() remote:FireServer() end)
	end
end

local function hideWorldCopy()
	for _, d in ipairs(ratMan:GetDescendants()) do
		if d:IsA("BasePart") then
			d.LocalTransparencyModifier = 1
		elseif d:IsA("SurfaceGui") or d:IsA("BillboardGui") then
			d.Enabled = false
		elseif d:IsA("Decal") or d:IsA("Texture") then
			d.Transparency = 1
		end
	end
end

-- clone RatMan for the viewport; returns clone, its RatManRoot
local function makeClone()
	local saved = {}
	local function keep(inst)
		saved[inst] = inst.Archivable
		inst.Archivable = true
	end
	keep(ratMan)
	for _, d in ipairs(ratMan:GetDescendants()) do keep(d) end
	local ok, clone = pcall(function() return ratMan:Clone() end)
	for inst, v in pairs(saved) do pcall(function() inst.Archivable = v end) end
	if not ok or not clone then return nil end
	clone.Name = "RatManFaceClone"
	for _, d in ipairs(clone:GetDescendants()) do
		if d:IsA("BaseScript") or d:IsA("ModuleScript") or d:IsA("Light") or d:IsA("ValueBase")
			or d:IsA("SurfaceGui") or d:IsA("BillboardGui") then
			d:Destroy()
		end
	end
	for _, d in ipairs(clone:GetDescendants()) do
		if d:IsA("BasePart") then
			d.Anchored = true
			d.CanCollide = false
			d.CanTouch = false
			d.CanQuery = false
			d.CastShadow = false
			d.LocalTransparencyModifier = 0
			if d.Material == Enum.Material.Neon then d.Material = Enum.Material.SmoothPlastic end
		end
	end
	local cr = clone:FindFirstChild("RatManRoot")
	if clone:IsA("Model") and cr and cr:IsA("BasePart") then clone.PrimaryPart = cr end
	return clone, cr
end

-- face point of the clone in its own space: midway between the eyes and the nose; fallback root + Up * FACE_UP
local function facePoint(clone, cr)
	local sum, n = Vector3.zero, 0
	for _, nm in ipairs({ "EyeWhiteL", "EyeWhiteR" }) do
		local p = clone:FindFirstChild(nm)
		if p and p:IsA("BasePart") then sum += p.Position; n += 1 end
	end
	local nose = clone:FindFirstChild("Nose")
	if n > 0 then
		local eyes = sum / n
		if nose and nose:IsA("BasePart") then
			return eyes:Lerp(nose.Position, 0.45), eyes, nose.Position
		end
		return eyes, eyes, nil
	end
	local p = cr.CFrame.Position + cr.CFrame.UpVector * FACE_UP
	return p, p, nil
end

---------------------------------------------------------------- freeze (always restored)
local function freeze(hum)
	local saved = { hum = hum, ws = hum.WalkSpeed, jp = hum.JumpPower, jh = hum.JumpHeight, done = false }
	hum.WalkSpeed = 0
	hum.JumpPower = 0
	hum.JumpHeight = 0
	return saved
end
local function unfreeze(saved)
	if not saved or saved.done then return end
	saved.done = true
	pcall(function()
		local h = saved.hum
		if h and h.Parent then
			-- only undo our own zeroes, so another system that changed speed meanwhile is not stomped
			if h.WalkSpeed == 0 then h.WalkSpeed = saved.ws end
			if h.JumpPower == 0 then h.JumpPower = saved.jp end
			if h.JumpHeight == 0 then h.JumpHeight = saved.jh end
		end
	end)
end

---------------------------------------------------------------- the jumpscare
local function playJumpscare(trigDist)
	busy = true
	local gui, frozen
	local ok, err = pcall(function()
		local ch = player.Character
		local hum = ch and ch:FindFirstChildOfClass("Humanoid")
		stopTurner()
		hideWorldCopy()
		if hum then
			frozen = freeze(hum)
			task.delay(FREEZE_T, function() unfreeze(frozen) end)
		end

		-- GUI takeover
		gui = Instance.new("ScreenGui")
		gui.Name = "RatManFaceScare"
		gui.IgnoreGuiInset = true
		gui.DisplayOrder = 1000
		gui.ResetOnSpawn = false
		gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

		local backdrop = Instance.new("Frame")
		backdrop.Name = "Backdrop"
		backdrop.Size = UDim2.fromScale(1, 1)
		backdrop.BackgroundColor3 = Color3.new(0, 0, 0)
		backdrop.BackgroundTransparency = 0
		backdrop.BorderSizePixel = 0
		backdrop.ZIndex = 1
		backdrop.Parent = gui

		local vpf = Instance.new("ViewportFrame")
		vpf.Name = "FaceView"
		vpf.AnchorPoint = Vector2.new(0.5, 0.5)
		vpf.Position = UDim2.fromScale(0.5, 0.5)
		vpf.Size = UDim2.fromScale(1.16, 1.16)
		vpf.BackgroundColor3 = Color3.new(0, 0, 0)
		vpf.BackgroundTransparency = 0
		vpf.BorderSizePixel = 0
		vpf.Ambient = Color3.fromRGB(45, 38, 38)
		vpf.LightColor = Color3.fromRGB(255, 240, 230)
		vpf.ImageColor3 = Color3.new(1, 1, 1)
		vpf.ZIndex = 2
		vpf.Parent = gui

		local wm = Instance.new("WorldModel")
		wm.Name = "FaceWorld"
		wm.Parent = vpf

		local red = Instance.new("Frame")
		red.Name = "BloodStrobe"
		red.Size = UDim2.fromScale(1, 1)
		red.BackgroundColor3 = Color3.fromRGB(160, 0, 0)
		red.BackgroundTransparency = 1
		red.BorderSizePixel = 0
		red.ZIndex = 3
		red.Parent = gui

		local blackCut = Instance.new("Frame")
		blackCut.Name = "BlackCut"
		blackCut.Size = UDim2.fromScale(1, 1)
		blackCut.BackgroundColor3 = Color3.new(0, 0, 0)
		blackCut.BackgroundTransparency = 1
		blackCut.BorderSizePixel = 0
		blackCut.ZIndex = 4
		blackCut.Parent = gui

		-- clone at the origin, facing -Z (identity), so the lighting and camera math are simple
		local clone, cr = makeClone()
		local face = Vector3.new(0, FACE_UP, 0)
		if clone and cr then
			clone:PivotTo(CFrame.new())
			clone.Parent = wm
			local fp, eyes, nose = facePoint(clone, cr)
			face = fp
			log("FRAME|face point %.2f above root|eyes %.2f above root|nose %s|clone scale %.4f",
				fp.Y, eyes.Y, nose and string.format("%.2f above root, %.2f in front", nose.Y, -nose.Z) or "n/a",
				clone:IsA("Model") and clone:GetScale() or 1)
		else
			log("WARN|clone failed; sound + strobe only")
		end
		-- harsh horror under-lighting: light travels up (+Y) and into the face (+Z, the face looks toward -Z), from his right
		vpf.LightDirection = Vector3.new(0.18, 0.62, 1).Unit

		local vcam = Instance.new("Camera")
		vcam.Name = "FaceCam"
		vcam.FieldOfView = START_FOV
		vcam.Parent = vpf
		vpf.CurrentCamera = vcam
		local FRONT = Vector3.new(0, 0, -1) -- the face looks toward -Z
		local function aim(d, fov, yaw, roll, dx, dy)
			local target = face + Vector3.new(dx or 0, dy or 0, 0)
			local pos = target + FRONT * d
			vcam.CFrame = CFrame.lookAt(pos, target) * CFrame.Angles(0, yaw or 0, roll or 0)
			vcam.FieldOfView = fov
		end
		aim(START_DIST, START_FOV)

		local pg = player:FindFirstChildOfClass("PlayerGui") or player:WaitForChild("PlayerGui", 5)
		gui.Parent = pg

		-- world camera shake on top of the default camera, removed cleanly afterwards
		local shakeAmp, shakeRoll = 0.25, math.rad(3)
		pcall(function() RunService:UnbindFromRenderStep(SHAKE_BIND) end)
		RunService:BindToRenderStep(SHAKE_BIND, Enum.RenderPriority.Camera.Value + 1, function()
			if shakeAmp <= 0 then return end
			local c = Workspace.CurrentCamera
			if not c then return end
			local rx = (math.random() - 0.5) * 2 * shakeAmp
			local ry = (math.random() - 0.5) * 2 * shakeAmp
			local rr = (math.random() - 0.5) * 2 * shakeRoll
			c.CFrame = c.CFrame * CFrame.new(rx, ry, 0) * CFrame.Angles(rx * 0.2, ry * 0.2, rr)
		end)

		for _, st in ipairs(stings) do
			st.sound.TimePosition = 0
			st.sound:Play()
		end
		pcall(JumpscareSfx.play, "RatMan", RAT_EXTRA, ratExtraGroup) -- jumpscare sfx: rat screech + shriek + bite

		local function shakeFrame(amp, rot)
			vpf.Position = UDim2.fromScale(0.5 + (math.random() - 0.5) * 2 * amp, 0.5 + (math.random() - 0.5) * 2 * amp)
			vpf.Rotation = (math.random() - 0.5) * 2 * rot
		end

		-- phase 1: violent slam-zoom into point-blank range
		local t = 0
		while t < SLAM_T do
			t += RunService.RenderStepped:Wait()
			local a = math.clamp(t / SLAM_T, 0, 1)
			local e = 1 - (1 - a) ^ 4
			aim(START_DIST + (SLAM_DIST - START_DIST) * e, START_FOV + (SLAM_FOV - START_FOV) * e)
			shakeFrame(0.02 + 0.04 * a, 1 + 2 * a)
		end

		-- phase 2: relentless full-screen hold: thrashing head, shake, blood strobe, black cuts
		t = 0
		local nextJerk = 0
		local jerk = { yaw = 0, roll = 0, d = SLAM_DIST, dx = 0, dy = 0 }
		local nextStrobe = 0
		local blackFrames = 0
		while t < HOLD_T do
			t += RunService.RenderStepped:Wait()
			if t >= nextJerk then
				nextJerk = t + 0.07 + math.random() * 0.05
				local sgn = (math.random() < 0.5) and -1 or 1
				jerk.yaw = math.rad(sgn * (12 + math.random() * 6))
				jerk.roll = math.rad(-sgn * (12 + math.random() * 6))
				-- lunge closer or pull back a little (never past the near plane)
				jerk.d = SLAM_DIST + ((math.random() < 0.55) and -(0.12 + math.random() * 0.1) or (0.1 + math.random() * 0.15))
				jerk.dx = (math.random() - 0.5) * 0.08
				jerk.dy = (math.random() - 0.5) * 0.06
				if clone and clone.Parent then
					-- the head jerks: twist the whole clone about the face point
					clone:PivotTo(CFrame.new(face) * CFrame.Angles(0, jerk.yaw * 0.5, jerk.roll * 0.5) * CFrame.new(-face))
				end
			end
			local jitter = math.rad(2.5)
			aim(jerk.d + (math.random() - 0.5) * 0.04, SLAM_FOV + (math.random() - 0.5) * 2,
				jerk.yaw * 0.35 + (math.random() - 0.5) * jitter, jerk.roll * 0.5 + (math.random() - 0.5) * jitter, jerk.dx, jerk.dy)
			shakeFrame(0.06, 4)
			shakeAmp, shakeRoll = 0.3 * (1 - t / HOLD_T * 0.4), math.rad(4)

			if blackFrames > 0 then
				blackFrames -= 1
				blackCut.BackgroundTransparency = 0
			else
				blackCut.BackgroundTransparency = 1
			end
			if t >= nextStrobe then
				nextStrobe = t + 0.04 + math.random() * 0.05
				red.BackgroundTransparency = 0.35 + math.random() * 0.5
				if math.random() < 0.45 then
					vpf.ImageColor3 = Color3.fromRGB(255, 70 + math.random(0, 40), 60 + math.random(0, 30))
				else
					vpf.ImageColor3 = Color3.new(1, 1, 1)
				end
				if math.random() < 0.18 then blackFrames = math.random(1, 2) end
			end
		end

		-- phase 3: hard black cut, kill the face, hold, fade out
		shakeAmp, shakeRoll = 0, 0
		pcall(function() RunService:UnbindFromRenderStep(SHAKE_BIND) end)
		blackCut.BackgroundTransparency = 0
		vpf:Destroy() -- takes the WorldModel + clone with it
		red:Destroy()
		task.wait(BLACK_T)
		backdrop:Destroy()
		t = 0
		while t < FADE_T do
			t += RunService.RenderStepped:Wait()
			blackCut.BackgroundTransparency = math.clamp(t / FADE_T, 0, 1)
		end
		gui:Destroy()
		gui = nil
	end)
	-- cleanup no matter what: never leave the camera shaken, the player frozen, or a GUI on screen
	pcall(function() RunService:UnbindFromRenderStep(SHAKE_BIND) end)
	unfreeze(frozen)
	if gui then pcall(function() gui:Destroy() end) end
	if not ok then log("ERROR|%s", tostring(err)) end
	log("DONE|ok=%s|trigger dist %.2f", tostring(ok), trigDist)
	busy = false
end

---------------------------------------------------------------- trigger loop (pure distance to RatManRoot)
local gameStartedCached = ReplicatedStorage:GetAttribute("RacGameStarted") == true
ReplicatedStorage:GetAttributeChangedSignal("RacGameStarted"):Connect(function()
	gameStartedCached = ReplicatedStorage:GetAttribute("RacGameStarted") == true
end)
local trigAccum = 0
local trigConn
trigConn = RunService.Heartbeat:Connect(function(dt)
	if triggeredThisRound then
		if trigConn then trigConn:Disconnect(); trigConn = nil end
		return
	end
	if busy or not gameStartedCached then return end
	trigAccum += dt
	if trigAccum < 0.1 then return end
	trigAccum = 0
	local ch = player.Character
	if not ch then return end
	local hrp = ch:FindFirstChild("HumanoidRootPart")
	local hum = ch:FindFirstChildOfClass("Humanoid")
	if not hrp or not hum or hum.Health <= 0 then return end
	if not ratRoot.Parent then
		local r = (ratMan:IsA("Model") and ratMan.PrimaryPart) or ratMan:FindFirstChild("RatManRoot")
		if r and r:IsA("BasePart") then ratRoot = r else return end
	end
	local d = (hrp.Position - ratRoot.Position).Magnitude
	if d > TRIGGER_DIST then return end
	-- once per round per player (world copy is hidden after first trigger)
	triggeredThisRound = true
	if trigConn then trigConn:Disconnect(); trigConn = nil end
	log("TRIGGER|dist=%.2f", d)
	task.spawn(playJumpscare, d)
end)
