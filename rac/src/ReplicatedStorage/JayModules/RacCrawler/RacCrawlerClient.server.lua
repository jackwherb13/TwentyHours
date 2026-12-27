-- RacCrawlerClient (Script, RunContext = Client via RacCrawlerClient.meta.json)
-- Drives procedural 60 FPS Motor6D animation for Workspace.RacCrawler:
--   * IDLE: slumped breathing, jerky cage-bar rattle shakes, head turning to track player in basement
--   * BURSTING: violent forward lunge through the bars
--   * CHASING: hunched, creepy crawling/jerky sprint gait with snapping head
--   * RETREATING: low slinking retreat into the dark
-- Also plays the full-screen ViewportFrame face jumpscare when ReplicatedStorage.RacCrawlerJumpscare fires.
-- Uses RacJumpscareSfx with verified public-domain sounds (never reuse the catch scream).
-- Hard rules: zero Light, zero Neon, zero BillboardGui, no "door" in any Instance name. Log prefix: [RacCrawler].

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local JumpscareSfx = require(script.Parent.Parent:WaitForChild("RacJumpscareSfx"))

local function log(fmt, ...)
	local ok, msg = pcall(string.format, fmt, ...)
	print("[RacCrawler] CLIENT " .. (ok and msg or tostring(fmt)))
end

-- Jumpscare SFX layers (verified Pro Sound Effects IDs from RacJumpscareSfx & IntroConfig; never reuse the catch scream)
local CRAWLER_SFX = {
	{ name = "HighShriek", id = JumpscareSfx.IDS.HighShriek, vol = 3.2, speed = 1.08, maxLen = 2.6 },       -- 9118187466
	{ name = "CreatureShriek", id = JumpscareSfx.IDS.CreatureShriek, vol = 2.5, speed = 0.88, delay = 0.04, maxLen = 2.0 }, -- 9113988323
	{ name = "MonsterRoar", id = 9113980319, vol = 2.6, speed = 1.28, maxLen = 2.2 },                        -- Creature Mix Monster Roar Growl 1
	{ name = "ImpactSlam", id = 9119727134, vol = 2.8, speed = 0.90, maxLen = 1.5 },                         -- Slam (IntroConfig)
}
local sfxGroup = JumpscareSfx.group("RacCrawlerJumpscare", {
	distortion = 0.45,
	eq = { 4, 2, 5 },
	reverb = { decay = 0.85, wet = -8 },
})
JumpscareSfx.preload("RacCrawler", CRAWLER_SFX)

---------------------------------------------------------------- Wait for Workspace.RacCrawler
local model = workspace:WaitForChild("RacCrawler", 240)
if not model then
	log("FAILED Workspace.RacCrawler never appeared")
	return
end
do
	local t0 = os.clock()
	while not model:GetAttribute("Built") and os.clock() - t0 < 30 do
		task.wait(0.2)
	end
end

local root = model:WaitForChild("CrawlerRoot", 15)
local torso = model:WaitForChild("Torso", 15)
if not root or not torso then
	log("FAILED CrawlerRoot or Torso missing")
	return
end

-- Gather Motor6D joints and their base C0s
local joints = {}
local baseC0 = {}
for _, d in ipairs(model:GetDescendants()) do
	if d:IsA("Motor6D") then
		joints[d.Name] = d
		baseC0[d.Name] = d.C0
	end
end
log("READY joints=%d", (function() local n = 0; for _ in pairs(joints) do n += 1 end; return n end)())

local function setJoint(name, offsetCF)
	local j = joints[name]
	if j then
		j.C0 = baseC0[name] * offsetCF
	end
end

---------------------------------------------------------------- Procedural Motor6D animation loop
local cachedState = model:GetAttribute("State") or "IDLE"
local cachedRattleSeq = model:GetAttribute("RattleSeq") or 0
local cachedLookPos = model:GetAttribute("LookPos")
local lastRattleSeq = cachedRattleSeq
local rattlePulse = 0
model:GetAttributeChangedSignal("State"):Connect(function()
	cachedState = model:GetAttribute("State") or "IDLE"
end)
model:GetAttributeChangedSignal("RattleSeq"):Connect(function()
	cachedRattleSeq = model:GetAttribute("RattleSeq") or 0
end)
model:GetAttributeChangedSignal("LookPos"):Connect(function()
	cachedLookPos = model:GetAttribute("LookPos")
end)
local headYaw, headPitch, headRoll = 0, 0, 0
local crawlPhase = 0

RunService.RenderStepped:Connect(function(dt)
	dt = math.min(dt, 0.05)
	if not model.Parent or not root.Parent then
		return
	end
	local cam = workspace.CurrentCamera
	if cam and (cam.CFrame.Position - root.Position).Magnitude > 70 then
		return
	end

	local state = cachedState
	if state == "COOLDOWN" then
		return
	end

	local now = os.clock()
	local rSeq = cachedRattleSeq
	if rSeq ~= lastRattleSeq then
		lastRattleSeq = rSeq
		rattlePulse = 0.38
	end
	if rattlePulse > 0 then
		rattlePulse = math.max(0, rattlePulse - dt)
	end

	-- Compute local head look toward LookPos
	local lookPos = cachedLookPos
	local tgtYaw, tgtPitch = 0, 0
	if typeof(lookPos) == "Vector3" then
		local localDir = root.CFrame:VectorToObjectSpace(lookPos - (root.Position + Vector3.new(0, 1.5, 0)))
		local flat = math.sqrt(localDir.X * localDir.X + localDir.Z * localDir.Z)
		if flat > 0.1 then
			tgtYaw = math.clamp(math.atan2(-localDir.X, -localDir.Z), -0.85, 0.85)
			tgtPitch = math.clamp(math.atan2(localDir.Y, flat), -0.45, 0.45)
		end
	end

	local smooth = 1 - math.exp(-dt * 8)
	headYaw += (tgtYaw - headYaw) * smooth
	headPitch += (tgtPitch - headPitch) * smooth

	if state == "IDLE" then
		-- Hunched behind the bars, gripping/rattling them, twitching head
		local breath = math.sin(now * 1.6) * 0.04
		local shake = rattlePulse > 0 and (math.sin(now * 58) * 0.18 * (rattlePulse / 0.38)) or 0
		local twitch = (rattlePulse > 0) and (math.sin(now * 42) * 0.22) or (math.sin(now * 0.9) * 0.04)

		setJoint("WaistJoint", CFrame.new(0, -0.35 + breath * 0.5, 0) * CFrame.Angles(math.rad(-14) + breath, shake * 0.35, shake * 0.2))
		setJoint("NeckJoint", CFrame.Angles(headPitch + math.rad(12), headYaw, twitch))

		-- Arms reaching forward gripping the cage bars, jerking when rattling
		setJoint("LeftShoulder", CFrame.Angles(math.rad(78) + shake, math.rad(8), math.rad(-10)))
		setJoint("LeftElbow", CFrame.Angles(math.rad(32) - shake * 0.6, 0, 0))
		setJoint("RightShoulder", CFrame.Angles(math.rad(74) - shake, math.rad(-8), math.rad(10)))
		setJoint("RightElbow", CFrame.Angles(math.rad(36) + shake * 0.6, 0, 0))

		-- Slight crouch in knees
		setJoint("LeftHip", CFrame.Angles(math.rad(28), 0, math.rad(-4)))
		setJoint("LeftKnee", CFrame.Angles(math.rad(-32), 0, 0))
		setJoint("RightHip", CFrame.Angles(math.rad(24), 0, math.rad(4)))
		setJoint("RightKnee", CFrame.Angles(math.rad(-28), 0, 0))

	elseif state == "BURSTING" then
		local jerk = math.sin(now * 45) * 0.16
		setJoint("WaistJoint", CFrame.new(0, -0.65, -0.2) * CFrame.Angles(math.rad(-38), jerk, 0))
		setJoint("NeckJoint", CFrame.Angles(math.rad(34), headYaw * 0.5, jerk * 1.4))
		setJoint("LeftShoulder", CFrame.Angles(math.rad(115), math.rad(-25), math.rad(-28)))
		setJoint("LeftElbow", CFrame.Angles(math.rad(20), 0, 0))
		setJoint("RightShoulder", CFrame.Angles(math.rad(115), math.rad(25), math.rad(28)))
		setJoint("RightElbow", CFrame.Angles(math.rad(20), 0, 0))
		setJoint("LeftHip", CFrame.Angles(math.rad(48), 0, 0))
		setJoint("LeftKnee", CFrame.Angles(math.rad(-42), 0, 0))
		setJoint("RightHip", CFrame.Angles(math.rad(-18), 0, 0))
		setJoint("RightKnee", CFrame.Angles(math.rad(-24), 0, 0))

	elseif state == "CHASING" or state == "RETREATING" then
		-- Creepy low crawling, jerky scrabbling gait
		local speed = model:GetAttribute("MoveSpeed") or 18
		crawlPhase += dt * (speed * 0.72)
		-- Quantized micro-jerk overlay for unnatural horror feel
		local s = math.sin(crawlPhase)
		local c = math.cos(crawlPhase)
		local jerk = math.sin(crawlPhase * 3.0) * 0.10
		local hunch = state == "CHASING" and math.rad(-54) or math.rad(-44)
		local dropY = state == "CHASING" and -1.05 or -0.85

		setJoint("WaistJoint", CFrame.new(0, dropY + math.abs(s) * 0.14, 0) * CFrame.Angles(hunch + jerk * 0.4, s * 0.22, c * 0.12))
		headRoll += ((math.sin(now * 19) * 0.24) - headRoll) * (1 - math.exp(-dt * 12))
		setJoint("NeckJoint", CFrame.Angles(math.rad(46) + headPitch * 0.5, headYaw * 0.6, headRoll))

		-- Scrabbling arms reaching forward and pulling
		setJoint("LeftShoulder", CFrame.Angles(math.rad(92) + s * 0.75 + jerk, math.rad(10), math.rad(-14)))
		setJoint("LeftElbow", CFrame.Angles(math.rad(26) + math.max(0, -s) * 0.65, 0, 0))
		setJoint("RightShoulder", CFrame.Angles(math.rad(92) - s * 0.75 - jerk, math.rad(-10), math.rad(14)))
		setJoint("RightElbow", CFrame.Angles(math.rad(26) + math.max(0, s) * 0.65, 0, 0))

		-- Fast bent-knee crawling strides
		setJoint("LeftHip", CFrame.Angles(math.rad(38) - s * 0.78, 0, math.rad(-8)))
		setJoint("LeftKnee", CFrame.Angles(math.rad(-48) - math.max(0, s) * 0.55, 0, 0))
		setJoint("RightHip", CFrame.Angles(math.rad(38) + s * 0.78, 0, math.rad(8)))
		setJoint("RightKnee", CFrame.Angles(math.rad(-48) - math.max(0, -s) * 0.55, 0, 0))
	end
end)

---------------------------------------------------------------- ViewportFrame Face Jumpscare
local SHAKE_BIND = "RacCrawlerJumpscareShake"
local jumpscareBusy = false

local function cloneFaceModel()
	local saved = {}
	local function unlock(inst)
		saved[inst] = inst.Archivable
		inst.Archivable = true
		for _, ch in ipairs(inst:GetChildren()) do unlock(ch) end
	end
	unlock(model)
	local ok, clone = pcall(function() return model:Clone() end)
	for inst, v in pairs(saved) do pcall(function() inst.Archivable = v end) end
	if not ok or not clone then return nil, nil end

	clone.Name = "CrawlerFaceClone"
	for _, d in ipairs(clone:GetDescendants()) do
		if d:IsA("BaseScript") or d:IsA("Sound") or d:IsA("Light") or d:IsA("BillboardGui") or d:IsA("SurfaceGui") then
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
			if d.Name ~= "CrawlerRoot" then
				d.Transparency = 0
			end
			if d.Material == Enum.Material.Neon then
				d.Material = Enum.Material.SmoothPlastic
			end
		end
	end
	local headPart = clone:FindFirstChild("Head")
	return clone, headPart
end

local function playJumpscare()
	if jumpscareBusy then return end
	jumpscareBusy = true
	log("JUMPSCARE start")

	local player = Players.LocalPlayer
	local pg = player and (player:FindFirstChildOfClass("PlayerGui") or player:WaitForChild("PlayerGui", 5))
	local clone, headPart = cloneFaceModel()
	if not pg or not clone or not headPart then
		if clone then clone:Destroy() end
		jumpscareBusy = false
		return
	end

	local gui = Instance.new("ScreenGui")
	gui.Name = "RacCrawlerJumpscareGui"
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 999
	gui.ResetOnSpawn = false

	local bg = Instance.new("Frame")
	bg.Name = "Backdrop"
	bg.Size = UDim2.fromScale(1, 1)
	bg.BackgroundColor3 = Color3.fromRGB(4, 3, 4)
	bg.BorderSizePixel = 0
	bg.Parent = gui

	local vpf = Instance.new("ViewportFrame")
	vpf.Name = "FaceViewport"
	vpf.AnchorPoint = Vector2.new(0.5, 0.5)
	vpf.Position = UDim2.fromScale(0.5, 0.5)
	vpf.Size = UDim2.fromScale(1.12, 1.12)
	vpf.BackgroundTransparency = 1
	-- ViewportFrame lighting only (zero Light instances, zero Neon)
	vpf.Ambient = Color3.fromRGB(95, 86, 80)
	vpf.LightColor = Color3.fromRGB(220, 205, 190)
	vpf.LightDirection = Vector3.new(0.2, -0.3, -1)
	vpf.Parent = gui

	local wm = Instance.new("WorldModel")
	wm.Name = "FaceWorld"
	wm.Parent = vpf
	clone.Parent = wm

	local vcam = Instance.new("Camera")
	vcam.Name = "FaceCam"
	vcam.FieldOfView = 62
	vcam.Parent = vpf
	vpf.CurrentCamera = vcam

	-- Head faces its local -Z (LookVector)
	local faceCenter = headPart.CFrame.Position + headPart.CFrame.LookVector * 0.25
	local faceFront = headPart.CFrame.LookVector
	local function aim(dist, fov, yaw, roll)
		local camPos = faceCenter + faceFront * dist
		vcam.CFrame = CFrame.lookAt(camPos, faceCenter, headPart.CFrame.UpVector) * CFrame.Angles(0, yaw or 0, roll or 0)
		vcam.FieldOfView = fov
	end
	aim(2.4, 62, 0, 0)
	gui.Parent = pg

	-- World camera shake
	local shakeAmp = 0.28
	pcall(function() RunService:UnbindFromRenderStep(SHAKE_BIND) end)
	RunService:BindToRenderStep(SHAKE_BIND, Enum.RenderPriority.Camera.Value + 1, function()
		if shakeAmp <= 0 then return end
		local c = workspace.CurrentCamera
		if not c then return end
		local rx = (math.random() - 0.5) * 2 * shakeAmp
		local ry = (math.random() - 0.5) * 2 * shakeAmp
		local rr = (math.random() - 0.5) * 2 * math.rad(3.5)
		c.CFrame = c.CFrame * CFrame.new(rx, ry, 0) * CFrame.Angles(rx * 0.2, ry * 0.2, rr)
	end)

	pcall(JumpscareSfx.play, "RacCrawler", CRAWLER_SFX, sfxGroup)

	-- Phase 1: violent slam-zoom (0.16s)
	local t = 0
	while t < 0.16 do
		t += RunService.RenderStepped:Wait()
		local a = math.clamp(t / 0.16, 0, 1)
		local e = 1 - (1 - a) ^ 4
		aim(2.4 + (0.92 - 2.4) * e, 62 + (84 - 62) * e, (math.random() - 0.5) * 0.08, (math.random() - 0.5) * 0.16)
		vpf.Position = UDim2.fromScale(0.5 + (math.random() - 0.5) * 0.08, 0.5 + (math.random() - 0.5) * 0.08)
		vpf.Rotation = (math.random() - 0.5) * 6
	end

	-- Phase 2: frantic close-up strobe hold (0.72s)
	t = 0
	local frameN = 0
	while t < 0.72 do
		t += RunService.RenderStepped:Wait()
		frameN += 1
		aim(0.88 + (math.random() - 0.5) * 0.12, 84, (math.random() - 0.5) * 0.14, (math.random() - 0.5) * 0.22)
		vpf.Position = UDim2.fromScale(0.5 + (math.random() - 0.5) * 0.11, 0.5 + (math.random() - 0.5) * 0.11)
		vpf.Rotation = (math.random() - 0.5) * 9
		if frameN % 4 == 0 then
			bg.BackgroundColor3 = Color3.fromRGB(48, 8, 8)
			vpf.LightColor = Color3.fromRGB(255, 225, 215)
		else
			bg.BackgroundColor3 = Color3.fromRGB(4, 3, 4)
			vpf.LightColor = Color3.fromRGB(190, 175, 165)
		end
	end

	-- Phase 3: quick fade out (0.28s)
	t = 0
	while t < 0.28 do
		t += RunService.RenderStepped:Wait()
		local a = math.clamp(t / 0.28, 0, 1)
		shakeAmp = 0.28 * (1 - a)
		bg.BackgroundTransparency = a
		vpf.ImageTransparency = a
	end

	pcall(function() RunService:UnbindFromRenderStep(SHAKE_BIND) end)
	gui:Destroy()
	jumpscareBusy = false
	log("JUMPSCARE done")
end

local remote = ReplicatedStorage:WaitForChild("RacCrawlerJumpscare", 60)
if remote and remote:IsA("RemoteEvent") then
	remote.OnClientEvent:Connect(function()
		task.spawn(playJumpscare)
	end)
	log("JUMPSCARE listener connected")
end
