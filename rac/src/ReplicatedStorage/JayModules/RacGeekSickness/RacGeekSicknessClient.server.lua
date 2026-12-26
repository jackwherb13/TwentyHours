-- RacGeekSicknessClient (Script, RunContext = Client via RacGeekSicknessClient.meta.json)  [rb61-geek, rb61b: count resets on death]
-- Geek Bar sickness (Gabe, 7:47 PM Dec 21): "if you use the geek bar more than 5 times your vision begins to
-- blur like the nausia effect in minecraft getting worse every time that you continue and at 10 the colors of
-- the game begin to weird out and at 15 there is full color inversion".
--
-- Input: LocalPlayer attribute "RacGeekBarUses" (integer, counted per round by RacBoostItems). Missing = 0.
--        rb61b (Gabe, 7:55 PM): the count does NOT carry over through death. RacBoostItems resets it to 0 on
--        Humanoid.Died and again on CharacterAdded (backup), on join, and when RacStartPressed turns true.
--        As soon as the attribute drops below 6 the effects clear. Belt and braces: a local death also clears
--        the count here, and any stale pre-death value is ignored until the attribute reads below 6 or rises
--        again from a fresh count, so nothing stale can re-apply after respawn.
--        Studio can set the attribute by hand to test.
-- Stages: 0-5 none | 6-9 wobble | 10-14 colors | 15+ invert
-- Effects use ONLY our own ColorCorrectionEffect "RacGeek_Color", BlurEffect "RacGeek_Blur" (in Lighting) and the
-- camera (FOV sway + roll/drift applied at RenderPriority.Camera + 1). No lights, no Neon, no GUI.
-- Pitch-black rule: ColorCorrection Brightness is always <= 0, TintColor channels are always <= 1, and the
-- invert stage uses a LUMINANCE-PRESERVING hue inversion (Saturation -2, Contrast 0) instead of the usual
-- "contrast -2" negative, which would turn blacks white.
-- Never touches any other script's ColorCorrection / Blur; our instances are destroyed when the effect stops.
--
-- Suppression (effects fully off, FOV/roll restored, our blur/color disabled + destroyed):
--   intro    : ReplicatedStorage RacGameStarted ~= true, or LocalPlayer RacIntroLit == true,
--              or LocalPlayer RacIntroState is "menu"/"intro", or RacGameMode menu open before RacStartPressed
--   scarecam : CurrentCamera.CameraType == Scriptable, or a watched scare remote fired in the last few seconds
--   dead     : no living humanoid (the count is cleared on death, so nothing re-applies on respawn)
--   ending   : ReplicatedStorage RacEndingStarted == true or Workspace RacEndingActive == true (latched: off for good)
--
-- Logs: RACGEEK|uses=N|stage=<none|wobble|colors|invert>
--       RACGEEK|suppressed|why=<intro|scarecam|ending|dead>
--       RACGEEK|resumed

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Lighting = game:GetService("Lighting")
local Workspace = game:GetService("Workspace")

if not RunService:IsClient() then
	return
end

local player = Players.LocalPlayer
if not player then
	return
end

local USES_ATTR = "RacGeekBarUses"
local CC_NAME = "RacGeek_Color"
local BLUR_NAME = "RacGeek_Blur"
local RENDER_BIND = "RacGeekSicknessCamera"
local RENDER_PRIORITY = Enum.RenderPriority.Camera.Value + 1
local TAU = math.pi * 2

---------------------------------------------------------------- helpers
local function stageFor(uses)
	if uses >= 15 then
		return "invert"
	elseif uses >= 10 then
		return "colors"
	elseif uses >= 6 then
		return "wobble"
	end
	return "none"
end

local deathCleared = false -- set when this client sees its own death; blocks stale pre-death values
local staleValue = nil -- attribute value seen at death (ignored while unchanged)

local function rawUses()
	local v = tonumber(player:GetAttribute(USES_ATTR))
	if not v or v ~= v then
		return 0
	end
	return math.max(0, math.floor(v))
end

local function readUses()
	local n = rawUses()
	if deathCleared then
		if n < 6 or (staleValue ~= nil and n > staleValue) then
			-- reset arrived (n < 6), or a fresh count started climbing again after the reset
			deathCleared = false
			staleValue = nil
		else
			return 0 -- stale pre-death value still replicated; treat as 0
		end
	end
	return n
end

-- wobble strength 0..1 across uses 6..9, full from 10 on
local function wobbleStrength(uses)
	if uses < 6 then
		return 0
	end
	return math.clamp((uses - 5) / 4, 0, 1)
end

-- color-weirdness strength across uses 10..14 (0.2 .. 1.0)
local function colorStrength(uses)
	return math.clamp((uses - 9) / 5, 0, 1)
end

---------------------------------------------------------------- state
local uses = readUses()
local stage = stageFor(uses)
local endingLatched = false
local scareUntil = -math.huge

local fxActive = false -- our post effects exist and are enabled
local camBound = false
local cc, blur = nil, nil

local lastSuppressWhy = nil -- last logged suppression reason while stage ~= none
local pendingStageLog = false -- stage changed while suppressed; print it when the effect is visible again

-- camera bookkeeping (anti-drift, same idea as RacScreenShake)
local lastOffset = nil
local lastWrittenCF = nil
local baseFov = nil
local lastWrittenFov = nil

local clock0 = os.clock()

---------------------------------------------------------------- suppression signals
local function aliveNow()
	local ch = player.Character
	local hum = ch and ch:FindFirstChildOfClass("Humanoid")
	return hum ~= nil and hum.Parent ~= nil and hum.Health > 0
end

local function endingNow()
	if endingLatched then
		return true
	end
	if ReplicatedStorage:GetAttribute("RacEndingStarted") == true or Workspace:GetAttribute("RacEndingActive") == true then
		endingLatched = true
		return true
	end
	return false
end

local function introNow()
	if ReplicatedStorage:GetAttribute("RacGameStarted") ~= true then
		return true
	end
	if player:GetAttribute("RacIntroLit") == true then
		return true
	end
	local st = player:GetAttribute("RacIntroState")
	if st == "menu" or st == "intro" then
		return true
	end
	-- worker 3's start menu: RacMode is only defined when RacGameMode runs; before Play the menu owns the screen
	if ReplicatedStorage:GetAttribute("RacMode") ~= nil and ReplicatedStorage:GetAttribute("RacStartPressed") ~= true then
		return true
	end
	return false
end

local function scareCamNow()
	local cam = Workspace.CurrentCamera
	if cam and cam.CameraType == Enum.CameraType.Scriptable then
		return true
	end
	if os.clock() < scareUntil then
		return true
	end
	return false
end

local function suppressWhy()
	if endingNow() then
		return "ending"
	end
	if introNow() then
		return "intro"
	end
	if not aliveNow() then
		return "dead"
	end
	if scareCamNow() then
		return "scarecam"
	end
	return nil
end

---------------------------------------------------------------- camera restore
local function undoCamera()
	local cam = Workspace.CurrentCamera
	if cam then
		if lastOffset and lastWrittenCF and cam.CFrame == lastWrittenCF then
			pcall(function()
				cam.CFrame = cam.CFrame * lastOffset:Inverse()
			end)
		end
		if baseFov and lastWrittenFov and math.abs(cam.FieldOfView - lastWrittenFov) < 1e-3 then
			pcall(function()
				cam.FieldOfView = baseFov
			end)
		end
	end
	lastOffset, lastWrittenCF = nil, nil
	baseFov, lastWrittenFov = nil, nil
end

---------------------------------------------------------------- post effects
local function destroyFx()
	if cc then
		pcall(function()
			cc.Enabled = false
			cc:Destroy()
		end)
		cc = nil
	end
	if blur then
		pcall(function()
			blur.Enabled = false
			blur:Destroy()
		end)
		blur = nil
	end
	-- sweep any stray copies of OUR names only (never other scripts' effects)
	for _, parent in ipairs({ Lighting, Workspace.CurrentCamera }) do
		if parent then
			for _, c in ipairs(parent:GetChildren()) do
				if (c.Name == CC_NAME and c:IsA("ColorCorrectionEffect")) or (c.Name == BLUR_NAME and c:IsA("BlurEffect")) then
					pcall(function()
						c:Destroy()
					end)
				end
			end
		end
	end
end

local function ensureFx()
	if not cc or not cc.Parent then
		cc = Instance.new("ColorCorrectionEffect")
		cc.Name = CC_NAME
		cc.Brightness = 0
		cc.Contrast = 0
		cc.Saturation = 0
		cc.TintColor = Color3.new(1, 1, 1)
		cc.Enabled = true
		cc.Parent = Lighting
	end
	if not blur or not blur.Parent then
		blur = Instance.new("BlurEffect")
		blur.Name = BLUR_NAME
		blur.Size = 0
		blur.Enabled = true
		blur.Parent = Lighting
	end
	if cc.Parent ~= Lighting then
		cc.Parent = Lighting
	end
	if blur.Parent ~= Lighting then
		blur.Parent = Lighting
	end
	cc.Enabled = true
	blur.Enabled = true
end

---------------------------------------------------------------- per-frame update
local function hueTint(h, depth)
	-- fully saturated hue, scaled so the largest channel is 1 (only darkens, never brightens),
	-- then mixed toward white by (1 - depth)
	local c = Color3.fromHSV(h % 1, 1, 1)
	return Color3.new(1, 1, 1):Lerp(c, depth)
end

local function updateFrame()
	local cam = Workspace.CurrentCamera
	if not cam or not fxActive then
		return
	end
	local t = os.clock() - clock0
	local s = wobbleStrength(uses)

	-- camera: undo our previous offset if nothing rewrote the camera since (anti-drift), then apply the new one
	if lastOffset and lastWrittenCF and cam.CFrame == lastWrittenCF then
		cam.CFrame = cam.CFrame * lastOffset:Inverse()
	end
	lastOffset, lastWrittenCF = nil, nil

	-- FOV base: if someone else changed FOV since our last write, adopt their value as the new base
	if baseFov == nil then
		baseFov = cam.FieldOfView
	elseif lastWrittenFov and math.abs(cam.FieldOfView - lastWrittenFov) > 1e-3 then
		baseFov = cam.FieldOfView
	end

	-- Minecraft nausea: slow ~0.25 Hz warp, with a second slower wave so it never looks periodic
	local w1 = math.sin(TAU * 0.25 * t)
	local w2 = math.sin(TAU * 0.17 * t + 1.3)
	local w3 = math.sin(TAU * 0.21 * t + 0.4)
	local fovAmp = 3 + 7 * s -- 4.75 .. 10 deg
	local rollAmp = math.rad(1.5 + 4.5 * s) -- 2.6 .. 6 deg
	local driftAmp = 0.08 + 0.22 * s -- studs
	local fov = baseFov + fovAmp * (0.75 * w1 + 0.25 * w2)
	local roll = rollAmp * (0.8 * w2 + 0.2 * w3)
	local dx = driftAmp * math.sin(TAU * 0.13 * t + 2.1)
	local dy = driftAmp * 0.7 * math.sin(TAU * 0.19 * t)

	cam.FieldOfView = fov
	lastWrittenFov = fov
	local offset = CFrame.new(dx, dy, 0) * CFrame.Angles(0, 0, roll)
	cam.CFrame = cam.CFrame * offset
	lastOffset = offset
	lastWrittenCF = cam.CFrame

	-- pulsing blur (always >= 0)
	if blur then
		local pulse = 0.5 + 0.5 * math.sin(TAU * 0.3 * t)
		blur.Size = (3 + 9 * s) + (3 + 7 * s) * pulse -- 6: ~4.5-8.5, 9: 12-22
	end

	-- color
	if cc then
		cc.Brightness = math.min(cc.Brightness, 0)
		if stage == "wobble" then
			cc.Brightness = 0
			cc.Contrast = 0
			cc.Saturation = 0
			cc.TintColor = Color3.new(1, 1, 1)
		elseif stage == "colors" then
			local k = colorStrength(uses) -- 0.2 .. 1.0
			local h = (t / (7 - 3 * k)) % 1 -- full hue cycle every 6.4 .. 4 s
			cc.Brightness = 0
			cc.Contrast = 0 -- never raise contrast: that would brighten lit pixels
			cc.Saturation = 0.3 + 0.9 * k -- oversaturation growing with each use
			cc.TintColor = hueTint(h, 0.25 + 0.55 * k)
		elseif stage == "invert" then
			-- Hue inversion that keeps luminance: Saturation -2 reflects each pixel's chroma around its own
			-- luminance (hues swap to their complement) while luminance is unchanged, so black stays black and
			-- nothing brightens. (Contrast -2 is the usual "negative", but that flips luminance and turns blacks white.)
			local h = (t / 5) % 1
			cc.Contrast = 0
			cc.Saturation = -2
			-- complementary-hue tint cycling (depth kept small so the inversion stays readable)
			cc.TintColor = hueTint(h + 0.5, 0.35)
			cc.Brightness = 0
		end
		if cc.Brightness > 0 then
			cc.Brightness = 0
		end
	end
end

local function bindCamera()
	if camBound then
		return
	end
	camBound = true
	pcall(function()
		RunService:UnbindFromRenderStep(RENDER_BIND)
	end)
	RunService:BindToRenderStep(RENDER_BIND, RENDER_PRIORITY, function()
		local ok, err = pcall(updateFrame)
		if not ok then
			warn("RACGEEK|error|" .. tostring(err))
		end
	end)
end

local function unbindCamera()
	if camBound then
		camBound = false
		pcall(function()
			RunService:UnbindFromRenderStep(RENDER_BIND)
		end)
	end
	undoCamera()
end

---------------------------------------------------------------- state machine
local function stopFx()
	if fxActive or camBound or cc or blur then
		fxActive = false
		unbindCamera()
		destroyFx()
	end
end

local function startFx()
	ensureFx()
	fxActive = true
	bindCamera()
end

local function logStage()
	print(("RACGEEK|uses=%d|stage=%s"):format(uses, stage))
end

local refresh
refresh = function()
	local why = suppressWhy()
	local want = stage ~= "none" and why == nil
	if want then
		if not fxActive then
			startFx()
		end
		if lastSuppressWhy ~= nil then
			lastSuppressWhy = nil
			print("RACGEEK|resumed")
			if pendingStageLog then
				pendingStageLog = false
				logStage()
			end
		elseif pendingStageLog then
			pendingStageLog = false
			logStage()
		end
	else
		stopFx()
		if stage ~= "none" and why ~= nil then
			if lastSuppressWhy ~= why then
				lastSuppressWhy = why
				print("RACGEEK|suppressed|why=" .. why)
			end
		elseif why == nil then
			-- stage none and nothing suppressing: if we had been suppressed, note the resume
			if lastSuppressWhy ~= nil then
				lastSuppressWhy = nil
				print("RACGEEK|resumed")
			end
			if pendingStageLog then
				pendingStageLog = false
				logStage()
			end
		end
	end
end

local function onUsesChanged()
	local n = readUses()
	local st = stageFor(n)
	if n == uses and st == stage then
		refresh()
		return
	end
	uses, stage = n, st
	local why = suppressWhy()
	if stage ~= "none" and why ~= nil then
		pendingStageLog = true -- printed on resume, so an effect stage is never logged while suppressed
	else
		pendingStageLog = false
		logStage()
	end
	refresh()
end

---------------------------------------------------------------- hooks
player:GetAttributeChangedSignal(USES_ATTR):Connect(onUsesChanged)
ReplicatedStorage:GetAttributeChangedSignal("RacGameStarted"):Connect(refresh)
ReplicatedStorage:GetAttributeChangedSignal("RacStartPressed"):Connect(refresh)
ReplicatedStorage:GetAttributeChangedSignal("RacMode"):Connect(refresh)
ReplicatedStorage:GetAttributeChangedSignal("RacEndingStarted"):Connect(refresh)
Workspace:GetAttributeChangedSignal("RacEndingActive"):Connect(refresh)
player:GetAttributeChangedSignal("RacIntroLit"):Connect(refresh)
player:GetAttributeChangedSignal("RacIntroState"):Connect(refresh)

local function watchCamera(cam)
	if cam then
		cam:GetPropertyChangedSignal("CameraType"):Connect(refresh)
	end
end
watchCamera(Workspace.CurrentCamera)
Workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(function()
	-- effects live in Lighting, so they survive a camera swap; just re-evaluate
	lastOffset, lastWrittenCF = nil, nil
	baseFov, lastWrittenFov = nil, nil
	watchCamera(Workspace.CurrentCamera)
	refresh()
end)

local function holdScare(seconds, tag)
	scareUntil = math.max(scareUntil, os.clock() + seconds)
	refresh()
	task.delay(seconds + 0.05, refresh)
end

-- scare remotes whose scares do not always switch CameraType to Scriptable (GUI / overlay face scares)
local SCARE_REMOTES = {
	{ "RacTrainerEat", 8.5 }, -- Kyle eat scare (GUI face scare, stays black until respawn or 8 s)
	{ "RacGrinManScare", 3.0 }, -- RacGrinMan face jumpscare (viewport overlay)
}
task.spawn(function()
	local remotes = ReplicatedStorage:WaitForChild("Remotes", 60)
	local js = remotes and remotes:WaitForChild("JumpScare", 30)
	if js and js:IsA("RemoteEvent") then
		js.OnClientEvent:Connect(function(kind)
			if kind == "Catch" then
				holdScare(3.0, "JumpScare") -- Jay/Dan FNAF catch (also Scriptable)
			end
		end)
	end
end)
for _, def in ipairs(SCARE_REMOTES) do
	task.spawn(function()
		local ev = ReplicatedStorage:WaitForChild(def[1], 120)
		if ev and ev:IsA("RemoteEvent") then
			ev.OnClientEvent:Connect(function()
				holdScare(def[2], def[1])
			end)
		end
	end)
end

-- rb61b: death clears the count on this client too (server resets RacGeekBarUses to 0 on Died / CharacterAdded).
local function clearForDeath()
	scareUntil = -math.huge -- death ends any death-screen scare hold
	local raw = rawUses()
	if not deathCleared and raw >= 6 then
		deathCleared = true
		staleValue = raw
	end
	pendingStageLog = false
	if uses ~= 0 or stage ~= "none" then
		uses, stage = 0, "none"
		stopFx() -- FOV/roll restored, RacGeek_ instances destroyed
		logStage() -- RACGEEK|uses=0|stage=none
	end
	lastSuppressWhy = nil -- no stale suppression state carries into the respawn
	refresh()
end

local function watchHumanoid(ch)
	local hum = ch and (ch:FindFirstChildOfClass("Humanoid") or ch:WaitForChild("Humanoid", 10))
	if hum and hum:IsA("Humanoid") then
		hum.Died:Connect(clearForDeath)
		hum.HealthChanged:Connect(function(h)
			if h <= 0 then
				clearForDeath()
			end
		end)
		if hum.Health <= 0 then
			clearForDeath()
		end
	end
	refresh()
end
player.CharacterAdded:Connect(function(ch)
	scareUntil = -math.huge
	-- backup: if the old character's Died was missed, the respawn itself clears any leftover count
	if deathCleared then
		clearForDeath()
	elseif uses ~= readUses() then
		onUsesChanged() -- server backup reset on spawn already replicated
	end
	task.spawn(watchHumanoid, ch)
end)
player.CharacterRemoving:Connect(function()
	task.defer(function()
		if not aliveNow() then
			clearForDeath()
		else
			refresh()
		end
	end)
end)
if player.Character then
	task.spawn(watchHumanoid, player.Character)
end

-- safety poll (catches anything without a signal, e.g. scare hold expiry, character edge cases)
task.spawn(function()
	while true do
		task.wait(0.25)
		refresh()
	end
end)

-- startup: never log an effect stage while a suppression holds (it is printed on resume instead)
if stage ~= "none" and suppressWhy() ~= nil then
	pendingStageLog = true
else
	logStage()
end
refresh()
