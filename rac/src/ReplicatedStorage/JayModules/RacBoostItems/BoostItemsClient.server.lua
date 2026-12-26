-- Script (RunContext = Client): ReplicatedStorage/JayModules/RacBoostItems/BoostItemsClient
-- Client input, Geek Bar vapor cloud FX (shared by JaysGeekBar & ChestGeekBar, LightEmission = 0),
-- Alex Lilly Smelling Salts unlimited sprint (20s), Brady Ruth client-only night vision (20s),
-- and polished CS-style Loot Chest reveal UI + local lid animation.

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local Lighting = game:GetService("Lighting")
local TweenService = game:GetService("TweenService")
local SoundService = game:GetService("SoundService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

if not RunService:IsClient() then
	return
end

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local stateFolder = ReplicatedStorage:WaitForChild("JayHotbarState")

local boostFolder = script.Parent
local Config = require(boostFolder:WaitForChild("Config"))
local Logic = require(boostFolder:WaitForChild("Logic"))
local Items = require(ReplicatedStorage:WaitForChild("JayModules"):WaitForChild("Items"))
-- rbICON: optional 3D ViewportFrame icons for reveal strip cards (RacItemIcons); cards keep 2D art if missing.
local RacItemIcons = nil -- rbICON
do -- rbICON
	local okI, modI = pcall(function() -- rbICON
		return require(ReplicatedStorage:WaitForChild("JayModules"):WaitForChild("RacItemIcons", 5)) -- rbICON
	end) -- rbICON
	if okI and type(modI) == "table" and type(modI.Make) == "function" then -- rbICON
		RacItemIcons = modI -- rbICON
	end -- rbICON
end -- rbICON
-- Rarity: shared tier/colour table (RacBoostItems/Rarity). Optional so the reel still works if it is missing.
local Rarity = nil -- Rarity
do -- Rarity
	local okR, modR = pcall(function() -- Rarity
		return require(boostFolder:WaitForChild("Rarity", 5)) -- Rarity
	end) -- Rarity
	if okR and type(modR) == "table" then -- Rarity
		Rarity = modR -- Rarity
	end -- Rarity
end -- Rarity
-- Rarity: fallback labels for chest items whose Items.Labels entry is not registered yet.
local RARITY_FALLBACK_LABELS = { -- Rarity
	PaulsHelmet = "Paul's Helmet", CrumbleCookie = "Crumble Cookie", IndianaShorts = "Indiana Shorts", -- Rarity
	Frisbee = "Frisbee", Volleyball = "Volleyball", GrabberHook = "Grabber Hook", JacksonDartJersey = "Jackson Dart Jersey", -- Rarity
} -- Rarity
local function rarityLabel(id) -- Rarity
	return Items.Labels[id] or RARITY_FALLBACK_LABELS[id] or id -- Rarity
end -- Rarity

local remotesFolder = ReplicatedStorage:WaitForChild("RacBoostRemotes", 15)
if not remotesFolder then
	warn("[RacBoostItems] RacBoostRemotes not found")
	return
end
local UseBoostItem = remotesFolder:WaitForChild("UseBoostItem")
local BoostFX = remotesFolder:WaitForChild("BoostFX")
local ChestReveal = remotesFolder:WaitForChild("ChestReveal")
local ChestStateSync = remotesFolder:WaitForChild("ChestStateSync")
local ChestRevealDone = remotesFolder:WaitForChild("ChestRevealDone", 15) -- rbGRANT: ack to the server after the result banner shows

local USABLE_ITEMS = {
	[Config.Items.GeekBar] = true,
	[Config.Items.ChestGeekBar] = true,
	[Config.Items.SmellingSalts] = true,
	[Config.Items.BradyRuth] = true,
	["IndianaShorts"] = true, -- rb67 IndianaShorts: usable = stinky line again
	CrumbleCookie = true, -- CrumbleCookie
	JacksonDartJersey = true, -- jersey JacksonDartJersey
	GrabberHook = true, -- grabber GrabberHook: shows the touch USE button; tryUseSelected skips it (GrabberClient fires the grab)
}

-- Subtle HUD hint & buff timer
local hud = Instance.new("ScreenGui")
hud.Name = "RacBoostItemsHud"
hud.ResetOnSpawn = false
hud.IgnoreGuiInset = true
hud.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
hud.Parent = playerGui

local hintLabel = Instance.new("TextLabel")
hintLabel.Name = "UseHint"
hintLabel.AnchorPoint = Vector2.new(0.5, 1)
hintLabel.Position = UDim2.new(0.5, 0, 1, -108)
hintLabel.Size = UDim2.fromOffset(360, 20)
hintLabel.BackgroundTransparency = 1
hintLabel.Font = Enum.Font.GothamMedium
hintLabel.TextSize = 13
hintLabel.TextColor3 = Color3.fromRGB(215, 222, 230)
hintLabel.TextStrokeTransparency = 0.45
hintLabel.Text = ""
hintLabel.Parent = hud

local buffLabel = Instance.new("TextLabel")
buffLabel.Name = "BuffTimer"
buffLabel.AnchorPoint = Vector2.new(0.5, 1)
buffLabel.Position = UDim2.new(0.5, 0, 1, -128)
buffLabel.Size = UDim2.fromOffset(360, 20)
buffLabel.BackgroundTransparency = 1
buffLabel.Font = Enum.Font.GothamBold
buffLabel.TextSize = 13
buffLabel.TextColor3 = Color3.fromRGB(185, 235, 205)
buffLabel.TextStrokeTransparency = 0.45
buffLabel.Text = ""
buffLabel.Parent = hud

-- 1) Geek Bar vapor cloud FX (shared by JaysGeekBar & ChestGeekBar; zero Light, zero Neon, LightEmission = 0)
local function spawnVaporCloud(targetPlayer)
	if not targetPlayer or not targetPlayer.Character then
		return
	end
	local char = targetPlayer.Character
	local head = char:FindFirstChild("Head") or char:FindFirstChild("HumanoidRootPart")
	if not head or not head:IsA("BasePart") then
		return
	end

	local emitterPart = Instance.new("Part")
	emitterPart.Name = "GeekBarVaporCloud"
	emitterPart.Size = Vector3.new(0.2, 0.2, 0.2)
	emitterPart.Transparency = 1
	emitterPart.Anchored = true
	emitterPart.CanCollide = false
	emitterPart.CanQuery = false
	emitterPart.CanTouch = false
	emitterPart.CastShadow = false
	emitterPart.CFrame = head.CFrame * CFrame.new(0, -0.12, -0.75)
	emitterPart.Parent = workspace

	local puff = Instance.new("ParticleEmitter")
	puff.Name = "VaporPuff"
	puff.Texture = "rbxasset://textures/particles/smoke_main.dds"
	puff.Color = ColorSequence.new(Color3.fromRGB(175, 185, 195), Color3.fromRGB(130, 138, 148))
	puff.LightEmission = 0
	puff.LightInfluence = 1
	puff.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.35),
		NumberSequenceKeypoint.new(0.35, 1.4),
		NumberSequenceKeypoint.new(1, 2.5),
	})
	puff.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.35),
		NumberSequenceKeypoint.new(0.65, 0.58),
		NumberSequenceKeypoint.new(1, 1),
	})
	puff.Lifetime = NumberRange.new(1.1, 1.8)
	puff.Speed = NumberRange.new(3.5, 6.5)
	puff.Drag = 2.5
	puff.SpreadAngle = Vector2.new(26, 20)
	puff.EmissionDirection = Enum.NormalId.Front
	puff.Acceleration = Vector3.new(0, 0.45, 0)
	puff.Rotation = NumberRange.new(-180, 180)
	puff.RotSpeed = NumberRange.new(-25, 25)
	puff.Rate = 0
	puff.Parent = emitterPart

	puff:Emit(28)
	task.delay(2.3, function()
		if emitterPart and emitterPart.Parent then
			emitterPart:Destroy()
		end
	end)
end

-- 2) Alex Lilly Smelling Salts (unlimited sprint for 20s)
local saltsWasActive = false

local function isMovementLocked(char, hum, hrp)
	if player:GetAttribute("DanControlsLocked") == true then
		return true
	end
	if not hum or not hrp or hum.Health <= 0 then
		return true
	end
	if hum.WalkSpeed == 0 or hum.PlatformStand or hum.SeatPart or hrp.Anchored then
		return true
	end
	return false
end

local function isShiftHeld()
	return UserInputService:IsKeyDown(Enum.KeyCode.LeftShift) or UserInputService:IsKeyDown(Enum.KeyCode.RightShift)
end

-- WOR-41: the old loop ran on Stepped and set WalkSpeed = sprint, but JayControls.client.lua rewrites
-- WalkSpeed every RenderStepped (sprint speed if Shift is held, else walk speed). RenderStepped runs before
-- the next Stepped, so JayControls always had the last word and the salts never changed the speed.
-- Fix: keep WalkSpeed at sprint speed while the salts last, re-applying whenever another script changes it
-- (property-changed signal, synchronous) and every RenderStepped. Locks (WalkSpeed 0, PlatformStand, seated,
-- anchored, Dan carry) are never overridden. UnlimitedSprint is set on the LocalPlayer for other scripts.
local saltsBoundHum: Humanoid? = nil
local saltsConn: RBXScriptConnection? = nil
local saltsSpeed = Config.SmellingSalts.SprintSpeed or 24


-- rb67 RacSpeedMult hook (shared: any RacSpeedMult_* attribute). Inserted once by rb67; other items (e.g. Jacket/Jersey)
-- only set their own Player attribute "RacSpeedMult_<Name>" = number, and nil (or 1) when inactive.
-- Contract:
--   mult = product of every numeric Player attribute whose name starts with "RacSpeedMult_" (none -> 1)
--   base = the speed JayControls/JaySprint give this frame: 24 if Shift is held, else 16
--   salts not active: WalkSpeed = base * mult
--   salts active:     WalkSpeed = max(24, 24 * max(mult, 1))  (multipliers below 1 ignored, salts win)
--   never applied while movement is locked: WalkSpeed 0, PlatformStand, seated, HRP anchored, dead,
--   DanControlsLocked, or character JayCaptured / MonsterCaptured / DanCaptured
--   no compounding: the target is derived from base every time, never from the previous clamped value
-- Runs at the end of saltsUpdate (every RenderStepped, after the salts step) and from a WalkSpeed
-- property-changed listener connected after the salts listener, so it has the last word.
local RAC_SPEED_PREFIX = "RacSpeedMult_"
local racSpeedGuard = false
local racSpeedBoundHum: Humanoid? = nil
local racSpeedConn: RBXScriptConnection? = nil

local function racSpeedMult()
	local m = 1
	for name, v in pairs(player:GetAttributes()) do
		if string.sub(name, 1, #RAC_SPEED_PREFIX) == RAC_SPEED_PREFIX and type(v) == "number" and v >= 0 then
			m *= v
		end
	end
	return m
end

local function racSpeedLocked(char, hum, hrp)
	if isMovementLocked(char, hum, hrp) then
		return true
	end
	if char and (char:GetAttribute("JayCaptured") == true or char:GetAttribute("MonsterCaptured") == true or char:GetAttribute("DanCaptured") == true) then
		return true
	end
	return false
end

-- Target speed for the current state, or nil if the hook should leave WalkSpeed alone.
local function racSpeedTarget()
	local mult = racSpeedMult()
	local sprint = Config.SmellingSalts.SprintSpeed or 24
	local walk = Config.SmellingSalts.WalkSpeed or 16
	if saltsWasActive then
		return math.max(sprint, sprint * math.max(mult, 1))
	end
	if mult == 1 then
		return nil
	end
	return (isShiftHeld() and sprint or walk) * mult
end

local function racSpeedApply()
	if racSpeedGuard then
		return
	end
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if not hum or racSpeedLocked(char, hum, hrp) then
		return
	end
	local t = racSpeedTarget()
	if t and math.abs(hum.WalkSpeed - t) > 0.001 then
		racSpeedGuard = true
		hum.WalkSpeed = t
		racSpeedGuard = false
	end
end

local function racSpeedBind(hum: Humanoid?)
	if hum == racSpeedBoundHum then
		return
	end
	if racSpeedConn then
		racSpeedConn:Disconnect()
		racSpeedConn = nil
	end
	racSpeedBoundHum = hum
	if hum then
		-- saltsBind(hum) ran just before in saltsUpdate, so this listener is connected after the salts listener
		racSpeedConn = hum:GetPropertyChangedSignal("WalkSpeed"):Connect(racSpeedApply)
	end
end
local function saltsEnforce()
	if not saltsWasActive then
		return
	end
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if not hum or isMovementLocked(char, hum, hrp) then
		return
	end
	local racTarget = racSpeedTarget() -- rb67 RacSpeedMult hook: salts target incl. boosts > 1
	if racTarget and hum.WalkSpeed ~= racTarget then
		hum.WalkSpeed = racTarget
	end
end

local function saltsBind(hum: Humanoid?)
	if hum == saltsBoundHum then
		return
	end
	if saltsConn then
		saltsConn:Disconnect()
		saltsConn = nil
	end
	saltsBoundHum = hum
	if hum then
		saltsConn = hum:GetPropertyChangedSignal("WalkSpeed"):Connect(saltsEnforce)
	end
end

local function saltsEnd(why: string)
	if not saltsWasActive then
		return
	end
	saltsWasActive = false
	player:SetAttribute("UnlimitedSprint", false)
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if why == "expire" and hum and not isMovementLocked(char, hum, hrp) and hum.WalkSpeed == saltsSpeed then
		hum.WalkSpeed = isShiftHeld() and saltsSpeed or (Config.SmellingSalts.WalkSpeed or 16)
	end
	print(string.format("RACBOOST|SALTS|end %s why=%s", player.Name, why))
end

local function saltsUpdate()
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	saltsBind(hum)
	local now = workspace:GetServerTimeNow()
	local saltsUntil = player:GetAttribute("SmellingSaltsUntil")
	local alive = hum ~= nil and hum.Health > 0 and char ~= nil and char.Parent ~= nil
	local active = typeof(saltsUntil) == "number" and now < saltsUntil and alive
	if active then
		if not saltsWasActive then
			saltsWasActive = true
			print(string.format("RACBOOST|SALTS|start %s dur=%d", player.Name, math.ceil((saltsUntil :: number) - now)))
		end
		if player:GetAttribute("UnlimitedSprint") ~= true then
			player:SetAttribute("UnlimitedSprint", true)
		end
		saltsEnforce()
	elseif saltsWasActive then
		saltsEnd(if alive then "expire" else "death")
	end
	racSpeedBind(hum) -- rb67 RacSpeedMult hook (shared: any RacSpeedMult_* attribute)
	racSpeedApply()
end

RunService.RenderStepped:Connect(saltsUpdate)

-- 3) Brady Ruth Energy Drink: client-only Minecraft-style night vision for 20s (Gabe: "the point of the
-- brady ruth bar is that you have night vision"). Only this client's Lighting / post-effect / own candle change,
-- so nothing replicates and a duos partner stays in the dark. No new Light objects, no Neon, no speed change.
local NV = Config.BradyRuth
local nvOn = false -- effect currently applied (false while paused or inactive)
local nvCC: ColorCorrectionEffect? = nil
local nvSaved: { [string]: any }? = nil -- Lighting values captured when the effect was applied
local nvWrote: { [string]: any } = {} -- values we last wrote, to detect another script's newer value
local nvCandle: PointLight? = nil
local nvCandleBase: number? = nil -- candle Range as JayFlashlight wrote it
local nvCandleWrote: number? = nil
local nvLoggedOn = false -- RACBOOST|NIGHTVISION|on printed for this drink
local nvLastBlock: string? = nil -- last pause reason logged
local nvBound = false

local NV_PROPS = { "Ambient", "OutdoorAmbient", "ExposureCompensation" }

local function nvTargets(): { [string]: any }
	return {
		Ambient = NV.Ambient or Color3.fromRGB(70, 82, 78),
		OutdoorAmbient = NV.OutdoorAmbient or Color3.fromRGB(70, 82, 78),
		ExposureCompensation = NV.ExposureTarget or -0.35,
	}
end

local function findOwnCandleGlow(): PointLight?
	local cam = workspace.CurrentCamera
	local rig = cam and cam:FindFirstChild("JayFlashlightBeam")
	local g = rig and rig:FindFirstChild("CandleGlow")
	if g and g:IsA("PointLight") then
		return g
	end
	return nil
end

-- Runs right after JayFlashlight writes the candle Range (it binds at Camera+1 and rewrites Range every frame),
-- so we add the bonus on top of its fresh value and never compound it.
local function nvCandleStep()
	if not nvOn then
		return
	end
	local g = nvCandle
	if not g or not g.Parent then
		g = findOwnCandleGlow()
		nvCandle = g
		if not g then
			return
		end
	end
	local base = g.Range
	nvCandleBase = base
	local want = base + (NV.CandleRangeBonus or 4)
	nvCandleWrote = want
	g.Range = want
end

local function nvBindCandle()
	if nvBound then
		return
	end
	nvBound = true
	RunService:BindToRenderStep("RacBradyNightVisionCandle", Enum.RenderPriority.Camera.Value + 2, nvCandleStep)
end

local function nvUnbindCandle()
	if nvBound then
		pcall(function()
			RunService:UnbindFromRenderStep("RacBradyNightVisionCandle")
		end)
		nvBound = false
	end
	local g = nvCandle
	-- Put back the exact Range JayFlashlight last wrote, unless something else changed it since.
	if g and g.Parent and nvCandleWrote ~= nil and nvCandleBase ~= nil and math.abs(g.Range - nvCandleWrote) < 0.001 then
		g.Range = nvCandleBase
	end
	nvCandle = nil
	nvCandleBase = nil
	nvCandleWrote = nil
end

local function nvApply()
	if nvOn then
		-- NightLock client skips its darkness writes while LocalPlayer RacNightVision is true,
		-- so no per-frame rewrite is needed. Just make sure the attribute is set and the CC stays on.
		if player:GetAttribute("RacNightVision") ~= true then
			player:SetAttribute("RacNightVision", true)
		end
		if nvCC and nvCC.Parent and not nvCC.Enabled then
			nvCC.Enabled = true
		end
		return
	end
	nvOn = true
	player:SetAttribute("RacNightVision", true) -- before our Lighting writes, so NightLock stands down
	local saved = {}
	for _, k in ipairs(NV_PROPS) do
		saved[k] = Lighting[k]
	end
	nvSaved = saved
	local t = nvTargets()
	for _, k in ipairs(NV_PROPS) do
		Lighting[k] = t[k]
		nvWrote[k] = t[k]
	end

	local existing = Lighting:FindFirstChild(NV.CCName or "RacBradyRuthNightVision")
	if existing and existing:IsA("ColorCorrectionEffect") then
		nvCC = existing
	else
		local cc = Instance.new("ColorCorrectionEffect")
		cc.Name = NV.CCName or "RacBradyRuthNightVision"
		cc.Parent = Lighting
		nvCC = cc
	end
	local cc = nvCC :: ColorCorrectionEffect
	cc.Brightness = NV.CCBrightness or 0
	cc.Contrast = NV.CCContrast or 0.08
	cc.Saturation = NV.CCSaturation or -0.1
	cc.TintColor = NV.CCTint or Color3.fromRGB(200, 230, 225)
	cc.Enabled = true
	nvBindCandle()
end

-- Restore. For each Lighting value: if it still equals what we wrote, put back the captured value; if another
-- script changed it meanwhile (NightLock, intro, ending), keep that newer value.
local function nvRestore()
	if not nvOn then
		return
	end
	nvOn = false
	player:SetAttribute("RacNightVision", false) -- before our restore, so NightLock re-darkens cleanly
	local saved = nvSaved
	if saved then
		for _, k in ipairs(NV_PROPS) do
			if Lighting[k] == nvWrote[k] then
				pcall(function()
					Lighting[k] = saved[k]
				end)
			end
		end
	end
	nvSaved = nil
	table.clear(nvWrote)
	if nvCC then
		if nvCC.Parent then
			nvCC:Destroy()
		end
		nvCC = nil
	end
	nvUnbindCandle()
end

local function nvOff(why: string)
	if player:GetAttribute("RacNightVision") ~= false then
		player:SetAttribute("RacNightVision", false)
	end
	if nvOn then
		nvRestore()
	end
	if nvLoggedOn then
		nvLoggedOn = false
		print("RACBOOST|NIGHTVISION|off why=" .. why)
	end
	nvLastBlock = nil
end

-- Called every RenderStepped. timerActive: drink timer running and player alive.
local function nvUpdate(timerActive: boolean, dead: boolean)
	if not timerActive then
		if nvLoggedOn or nvOn then
			nvOff(if dead then "death" else "expire")
		end
		return
	end
	local block: string? = nil
	if ReplicatedStorage:GetAttribute("RacGameStarted") ~= true then
		block = "prestart"
	elseif workspace:GetAttribute("RacEndingActive") == true or ReplicatedStorage:GetAttribute("RacEndingStarted") == true then
		block = "ending"
	else
		local cam = workspace.CurrentCamera
		if cam and cam.CameraType == Enum.CameraType.Scriptable then
			block = "scare"
		end
	end
	if block then
		if nvOn then
			nvRestore() -- pause: put everything back while the scare / ending / intro owns the screen
			if block ~= "prestart" and nvLoggedOn and nvLastBlock ~= block then
				print("RACBOOST|NIGHTVISION|off why=" .. block)
			end
			nvLastBlock = block
		end
		return
	end
	local wasOff = not nvOn
	nvApply()
	if wasOff and (not nvLoggedOn or nvLastBlock == "scare" or nvLastBlock == "ending") then
		print("RACBOOST|NIGHTVISION|on")
	end
	nvLoggedOn = true
	nvLastBlock = nil
end

local boostParts = {} -- reused each frame (no per-frame allocation)
local lastHintText, lastBuffText = nil, nil
local function setHint(t)
	if t ~= lastHintText then
		lastHintText = t
		hintLabel.Text = t
	end
end

RunService.RenderStepped:Connect(function()
	local now = workspace:GetServerTimeNow()
	local nvUntil = player:GetAttribute("BradyRuthNightVisionUntil")

	local nvTimerActive = typeof(nvUntil) == "number" and now < nvUntil
	local nvDead = false
	if nvTimerActive then
		local c = player.Character
		local h = c and c:FindFirstChildOfClass("Humanoid")
		if not c or not c.Parent or not h or h.Health <= 0 then
			nvDead = true
			nvTimerActive = false
		end
	end
	nvUpdate(nvTimerActive, nvDead)
	local nvState = { active = nvOn, remaining = if typeof(nvUntil) == "number" then math.max(0, nvUntil - now) else 0 }

	local sel = stateFolder:GetAttribute("SelectedItem")
	if Logic.isGeekBarItem(sel) then
		local cdUntil = player:GetAttribute("GeekBarCooldownUntil")
		if typeof(cdUntil) == "number" and now < cdUntil then
			setHint(string.format("Geek Bar cooling down (%.0fs)", math.ceil(cdUntil - now)))
		else
			setHint("Click or [F] to puff Geek Bar")
		end
	elseif sel == Config.Items.SmellingSalts then
		setHint("Click or [F] to use Lillie Smelling Salts")
	elseif sel == "IndianaShorts" then -- rb67 IndianaShorts
		setHint("Click or [F] to check the Indiana Shorts")
	elseif sel == Config.Items.BradyRuth then
		setHint("Click or [F] to drink Brady Juice")
	elseif sel == "CrumbleCookie" then -- CrumbleCookie
		setHint("Click or [F] to eat Crumble Cookie")
	elseif sel == "JacksonDartJersey" then -- jersey JacksonDartJersey
		setHint("Click or [F] to show off Jackson Dart Jersey")
	else
		setHint("")
	end

	local parts = boostParts
	table.clear(parts)
	local saltsUntil = player:GetAttribute("SmellingSaltsUntil")
	if typeof(saltsUntil) == "number" and now < saltsUntil then
		table.insert(parts, string.format("Unlimited Sprint: %.0fs", math.ceil(saltsUntil - now)))
	end
	if nvState.active then
		table.insert(parts, string.format("Night Vision: %.0fs", math.ceil(nvState.remaining)))
	end
	local buffText = table.concat(parts, "  |  ")
	if buffText ~= lastBuffText then
		lastBuffText = buffText
		buffLabel.Text = buffText
	end
end)

local function onCharacterAdded(char)
	nvOff("death")
	saltsEnd("death")
	saltsBind(nil)
	local hum = char:WaitForChild("Humanoid", 8)
	if hum then
		hum.Died:Connect(function()
			nvOff("death")
			saltsEnd("death")
		end)
	end
end

player.CharacterRemoving:Connect(function()
	nvOff("death")
	saltsEnd("death")
end)
player.CharacterAdded:Connect(onCharacterAdded)
if player.Character then
	onCharacterAdded(player.Character)
end

-- 4) Loot Chests: local lid animation, prompt visibility, and CS-style reveal UI
local localOpenedChests = {}
local chestLidOrigPivot = {}
local revealPlaying = false

local function playOneShot(soundId, volume, speed, maxDur)
	local s = Instance.new("Sound")
	s.SoundId = soundId
	s.Volume = volume or 0.5
	s.PlaybackSpeed = speed or 1.0
	s.Parent = SoundService
	s:Play()
	task.delay(maxDur or 2.0, function()
		if s and s.Parent then
			pcall(function() s:Stop() end)
			s:Destroy()
		end
	end)
	return s
end

local function setChestOpenVisual(chestId, isOpen, animate)
	local folder = workspace:FindFirstChild(Config.LootChests.FolderName)
	local chest = folder and folder:FindFirstChild(chestId)
	if not chest then
		return
	end
	local body = chest:FindFirstChild("BaseBody")
	local prompt = body and body:FindFirstChild("ChestOpenPrompt")
	if prompt and prompt:IsA("ProximityPrompt") then
		prompt.Enabled = not isOpen
	end

	local lid = chest:FindFirstChild("ChestLid")
	if not (lid and lid:IsA("Model") and lid.PrimaryPart) then
		return
	end
	if not chestLidOrigPivot[chestId] then
		chestLidOrigPivot[chestId] = lid:GetPivot()
	end
	local closedPivot = chestLidOrigPivot[chestId]
	local openPivot = closedPivot * CFrame.Angles(math.rad(78), 0, 0)

	if not animate then
		lid:PivotTo(isOpen and openPivot or closedPivot)
		return
	end

	local targetPivot = isOpen and openPivot or closedPivot
	local startPivot = lid:GetPivot()
	local t0 = os.clock()
	local dur = 0.55
	task.spawn(function()
		while true do
			local a = math.clamp((os.clock() - t0) / dur, 0, 1)
			local eased = 1 - (1 - a) * (1 - a)
			if lid and lid.Parent then
				lid:PivotTo(startPivot:Lerp(targetPivot, eased))
			else
				break
			end
			if a >= 1 then
				break
			end
			RunService.RenderStepped:Wait()
		end
	end)
end

local function syncChestPrompts()
	local folder = workspace:FindFirstChild(Config.LootChests.FolderName)
	if not folder then
		return
	end
	for _, chest in ipairs(folder:GetChildren()) do
		local id = chest.Name
		setChestOpenVisual(id, localOpenedChests[id] == true, false)
	end
end

ChestStateSync.OnClientEvent:Connect(function(openedMap)
	localOpenedChests = {}
	if typeof(openedMap) == "table" then
		for k, v in pairs(openedMap) do
			if v == true then
				localOpenedChests[k] = true
			end
		end
	end
	syncChestPrompts()
end)

-- Draw mini 2D item icons inside reveal strip cards (Scale-based for any resolution)
local function addCorner(inst, px)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, px)
	c.Parent = inst
	return c
end

local function uiBox(parent, pos, size, color, r)
	local f = Instance.new("Frame")
	f.BorderSizePixel = 0
	f.BackgroundColor3 = color
	f.Position = pos
	f.Size = size
	f.Parent = parent
	if r then
		addCorner(f, r)
	end
	return f
end

local function drawCardIcon(parent, itemId)
	local holder = Instance.new("Frame")
	holder.Name = "Icon"
	holder.BackgroundTransparency = 1
	holder.AnchorPoint = Vector2.new(0.5, 0.5)
	holder.Position = UDim2.fromScale(0.5, 0.40)
	holder.Size = UDim2.fromScale(0.52, 0.50)
	holder.Parent = parent
	local ar = Instance.new("UIAspectRatioConstraint")
	ar.AspectRatio = 1
	ar.Parent = holder

	if itemId == "BradyRuthEnergy" then
		uiBox(holder, UDim2.fromScale(0.32, 0.08), UDim2.fromScale(0.36, 0.09), Color3.fromRGB(178, 184, 190), 2)
		uiBox(holder, UDim2.fromScale(0.28, 0.16), UDim2.fromScale(0.44, 0.74), Color3.fromRGB(238, 240, 242), 5)
		uiBox(holder, UDim2.fromScale(0.28, 0.34), UDim2.fromScale(0.44, 0.18), Color3.fromRGB(38, 78, 92))
		uiBox(holder, UDim2.fromScale(0.36, 0.62), UDim2.fromScale(0.28, 0.10), Color3.fromRGB(38, 78, 92))
	elseif itemId == "ChestGeekBar" then
		uiBox(holder, UDim2.fromScale(0.39, 0.06), UDim2.fromScale(0.22, 0.14), Color3.fromRGB(28, 24, 38), 2)
		uiBox(holder, UDim2.fromScale(0.30, 0.18), UDim2.fromScale(0.40, 0.74), Color3.fromRGB(48, 148, 168), 6)
		uiBox(holder, UDim2.fromScale(0.30, 0.54), UDim2.fromScale(0.40, 0.38), Color3.fromRGB(102, 52, 152), 5)
		uiBox(holder, UDim2.fromScale(0.38, 0.30), UDim2.fromScale(0.24, 0.22), Color3.fromRGB(128, 224, 232), 3)
	elseif itemId == "AlexLillySmellingSalts" then
		uiBox(holder, UDim2.fromScale(0.35, 0.08), UDim2.fromScale(0.30, 0.16), Color3.fromRGB(34, 34, 40), 3)
		uiBox(holder, UDim2.fromScale(0.26, 0.22), UDim2.fromScale(0.48, 0.68), Color3.fromRGB(120, 68, 30), 6)
		uiBox(holder, UDim2.fromScale(0.29, 0.38), UDim2.fromScale(0.42, 0.34), Color3.fromRGB(242, 238, 228), 2)
		uiBox(holder, UDim2.fromScale(0.35, 0.50), UDim2.fromScale(0.30, 0.08), Color3.fromRGB(168, 128, 42))
	elseif itemId == "JacksonDartJersey" then -- jersey JacksonDartJersey
		uiBox(holder, UDim2.fromScale(0.04, 0.14), UDim2.fromScale(0.26, 0.24), Color3.fromRGB(18, 26, 58), 3)
		uiBox(holder, UDim2.fromScale(0.70, 0.14), UDim2.fromScale(0.26, 0.24), Color3.fromRGB(18, 26, 58), 3)
		uiBox(holder, UDim2.fromScale(0.24, 0.10), UDim2.fromScale(0.52, 0.82), Color3.fromRGB(24, 34, 74), 3)
		uiBox(holder, UDim2.fromScale(0.24, 0.84), UDim2.fromScale(0.52, 0.08), Color3.fromRGB(176, 28, 38))
		uiBox(holder, UDim2.fromScale(0.40, 0.10), UDim2.fromScale(0.20, 0.07), Color3.fromRGB(176, 28, 38), 2)
		local jt = Instance.new("TextLabel")
		jt.Name = "JerseyNumber"
		jt.BackgroundTransparency = 1
		jt.Position = UDim2.fromScale(0.30, 0.30)
		jt.Size = UDim2.fromScale(0.40, 0.50)
		jt.Font = Enum.Font.GothamBlack
		jt.TextScaled = true
		jt.TextColor3 = Color3.fromRGB(236, 236, 232)
		jt.Text = "2"
		jt.Parent = holder
	elseif itemId == "IndianaShorts" then -- rb67 IndianaShorts
		local red = Color3.fromRGB(176, 28, 36)
		uiBox(holder, UDim2.fromScale(0.18, 0.14), UDim2.fromScale(0.64, 0.12), Color3.fromRGB(240, 240, 236), 2)
		uiBox(holder, UDim2.fromScale(0.18, 0.26), UDim2.fromScale(0.64, 0.30), red, 2)
		uiBox(holder, UDim2.fromScale(0.18, 0.56), UDim2.fromScale(0.29, 0.30), red, 2)
		uiBox(holder, UDim2.fromScale(0.53, 0.56), UDim2.fromScale(0.29, 0.30), red, 2)
		uiBox(holder, UDim2.fromScale(0.18, 0.74), UDim2.fromScale(0.29, 0.035), Color3.fromRGB(240, 240, 236))
		uiBox(holder, UDim2.fromScale(0.18, 0.81), UDim2.fromScale(0.29, 0.035), Color3.fromRGB(240, 240, 236))
		uiBox(holder, UDim2.fromScale(0.53, 0.74), UDim2.fromScale(0.29, 0.035), Color3.fromRGB(240, 240, 236))
		uiBox(holder, UDim2.fromScale(0.53, 0.81), UDim2.fromScale(0.29, 0.035), Color3.fromRGB(240, 240, 236))
	end
end

local RARITY_STYLE = {
	COMMON = {
		bar = Color3.fromRGB(110, 142, 174),
		cardTop = Color3.fromRGB(30, 36, 46),
		cardBot = Color3.fromRGB(42, 52, 66),
		stroke = Color3.fromRGB(120, 154, 188),
		badge = "COMMON",
		text = Color3.fromRGB(178, 206, 234),
	},
	LEGENDARY = {
		bar = Color3.fromRGB(244, 188, 48),
		cardTop = Color3.fromRGB(54, 40, 16),
		cardBot = Color3.fromRGB(88, 62, 18),
		stroke = Color3.fromRGB(255, 214, 92),
		badge = "★  LEGENDARY  ★",
		text = Color3.fromRGB(255, 220, 108),
	},
}

-- Rarity: tier of a strip card / result. Known ids use Rarity.ItemTier (so the old salts=LEGENDARY labels
-- in Logic/Config no longer colour the reel); unknown ids use the Config pool rarity, then the server rarity.
local function rarityTierOf(id, serverRarity) -- Rarity
	if Rarity then -- Rarity
		return Rarity.resolve(id, serverRarity, Config.LootChests and Config.LootChests.Pool) -- Rarity
	end -- Rarity
	return (serverRarity == "LEGENDARY") and "LEGENDARY" or "COMMON" -- Rarity
end -- Rarity
local RARITY_TIER_STYLE = { -- Rarity
	COMMON = { color = Color3.fromRGB(176, 176, 176), name = "COMMON" }, -- Rarity
	UNCOMMON = { color = Color3.fromRGB(76, 217, 100), name = "UNCOMMON" }, -- Rarity
	RARE = { color = Color3.fromRGB(58, 141, 255), name = "RARE" }, -- Rarity
	EPIC = { color = Color3.fromRGB(166, 77, 255), name = "EPIC" }, -- Rarity
	LEGENDARY = { color = Color3.fromRGB(255, 200, 61), name = "LEGENDARY" }, -- Rarity
} -- Rarity
local function rarityTierStyle(tier) -- Rarity
	local base = RARITY_TIER_STYLE[tier] or RARITY_TIER_STYLE.COMMON -- Rarity
	local col = base.color -- Rarity
	if Rarity and Rarity.Tiers and Rarity.Tiers[tier] then -- Rarity
		col = Rarity.Tiers[tier].Color3 -- Rarity
	end -- Rarity
	local dark = Color3.fromRGB(14, 16, 20) -- Rarity
	return { -- Rarity
		color = col, -- Rarity
		name = base.name, -- Rarity
		bar = col, -- Rarity
		stroke = col, -- Rarity
		text = col, -- Rarity
		cardTop = dark:Lerp(col, 0.16), -- Rarity
		cardBot = dark:Lerp(col, 0.34), -- Rarity
		badge = (tier == "LEGENDARY") and ("★  " .. base.name .. "  ★") or base.name, -- Rarity
	} -- Rarity
end -- Rarity
-- Rarity: filler cards weighted by the loot table (falls back to the strip Logic built).
local function rarityWeightedFiller(rng) -- Rarity
	local pool = Config.LootChests and Config.LootChests.Pool -- Rarity
	if type(pool) ~= "table" or #pool == 0 then -- Rarity
		return nil -- Rarity
	end -- Rarity
	local total = 0 -- Rarity
	for _, e in ipairs(pool) do -- Rarity
		if type(e) == "table" and type(e.itemId) == "string" then -- Rarity
			total += math.max(0, tonumber(e.weight) or 0) -- Rarity
		end -- Rarity
	end -- Rarity
	if total <= 0 then -- Rarity
		local e = pool[rng(1, #pool)] -- Rarity
		return type(e) == "table" and e.itemId or nil -- Rarity
	end -- Rarity
	local r = rng() * total -- Rarity
	local acc = 0 -- Rarity
	for _, e in ipairs(pool) do -- Rarity
		if type(e) == "table" and type(e.itemId) == "string" then -- Rarity
			acc += math.max(0, tonumber(e.weight) or 0) -- Rarity
			if r < acc then -- Rarity
				return e.itemId -- Rarity
			end -- Rarity
		end -- Rarity
	end -- Rarity
	return nil -- Rarity
end -- Rarity

local function playRevealUI(itemId, rarity, grantToken) -- rbGRANT: grantToken acked once the banner shows
	local grantAcked = false -- rbGRANT
	if revealPlaying then
		-- rbGRANT: no reel shown, so ack now and let the server grant instead of waiting for the timeout
		if grantToken and ChestRevealDone then
			ChestRevealDone:FireServer(grantToken)
		end
		return
	end
	revealPlaying = true

	local existing = playerGui:FindFirstChild("RacLootChestReveal")
	if existing then
		existing:Destroy()
	end

	local gui = Instance.new("ScreenGui")
	gui.Name = "RacLootChestReveal"
	gui.ResetOnSpawn = true
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 40
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = playerGui

	-- Slightly darkened backdrop (also captures click-to-dismiss after reveal)
	local backdrop = Instance.new("TextButton")
	backdrop.Name = "Backdrop"
	backdrop.Size = UDim2.fromScale(1, 1)
	backdrop.BackgroundColor3 = Color3.fromRGB(6, 8, 12)
	backdrop.BackgroundTransparency = 1
	backdrop.Text = ""
	backdrop.AutoButtonColor = false
	backdrop.Parent = gui
	TweenService:Create(backdrop, TweenInfo.new(0.25), { BackgroundTransparency = 0.36 }):Play()

	-- Responsive centered panel (Scale + UIAspectRatioConstraint)
	local panel = Instance.new("Frame")
	panel.Name = "RevealPanel"
	panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Position = UDim2.fromScale(0.5, 0.48)
	panel.Size = UDim2.fromScale(0.68, 0.44)
	panel.BackgroundColor3 = Color3.fromRGB(16, 19, 25)
	panel.BackgroundTransparency = 0.08
	panel.BorderSizePixel = 0
	panel.Parent = gui
	addCorner(panel, 12)

	local panelAR = Instance.new("UIAspectRatioConstraint")
	panelAR.AspectRatio = 2.35
	panelAR.DominantAxis = Enum.DominantAxis.Width
	panelAR.Parent = panel

	local panelStroke = Instance.new("UIStroke")
	panelStroke.Color = Color3.fromRGB(78, 90, 108)
	panelStroke.Thickness = 2
	panelStroke.Parent = panel

	local header = Instance.new("TextLabel")
	header.Name = "Header"
	header.AnchorPoint = Vector2.new(0.5, 0)
	header.Position = UDim2.fromScale(0.5, 0.05)
	header.Size = UDim2.fromScale(0.8, 0.12)
	header.BackgroundTransparency = 1
	header.Font = Enum.Font.GothamBlack
	header.TextScaled = true
	header.TextColor3 = Color3.fromRGB(228, 232, 240)
	header.Text = "SUPPLY CHEST"
	header.Parent = panel

	-- Strip viewport window
	local stripWin = Instance.new("Frame")
	stripWin.Name = "StripWindow"
	stripWin.AnchorPoint = Vector2.new(0.5, 0.5)
	stripWin.Position = UDim2.fromScale(0.5, 0.47)
	stripWin.Size = UDim2.fromScale(0.92, 0.52)
	stripWin.BackgroundColor3 = Color3.fromRGB(10, 12, 16)
	stripWin.BorderSizePixel = 0
	stripWin.ClipsDescendants = true
	stripWin.Parent = panel
	addCorner(stripWin, 8)

	local winStroke = Instance.new("UIStroke")
	winStroke.Color = Color3.fromRGB(62, 72, 88)
	winStroke.Thickness = 1.5
	winStroke.Parent = stripWin

	local totalCards = Config.LootChests.StripCardCount or 42
	local winIdx = Config.LootChests.WinningIndex or 34
	local stripData = Logic.buildRevealStrip(itemId, rarity, totalCards, winIdx)
	for i = 1, totalCards do -- Rarity: filler cards follow the loot table (the winning card stays the server's item)
		if i ~= winIdx and stripData[i] then -- Rarity
			local fid = rarityWeightedFiller(math.random) -- Rarity
			if fid then -- Rarity
				stripData[i] = { itemId = fid, rarity = stripData[i].rarity } -- Rarity
			end -- Rarity
		end -- Rarity
	end -- Rarity
	if stripData[winIdx] then -- Rarity: the landing card is always exactly the server-rolled item
		stripData[winIdx] = { itemId = itemId, rarity = rarity } -- Rarity
	end -- Rarity
	local winTier = rarityTierOf(itemId, rarity) -- Rarity

	-- Each card is 0.21 of stripWin width, gap 0.015 -> step 0.225
	local cardW = 0.21
	local cardGap = 0.015
	local cardStep = cardW + cardGap

	local track = Instance.new("Frame")
	track.Name = "CardTrack"
	track.BackgroundTransparency = 1
	track.Size = UDim2.fromScale(1, 1)
	track.Position = UDim2.fromScale(0, 0)
	track.Parent = stripWin

	local winningCardFrame = nil
	local rbSpinMobile = UserInputService.TouchEnabled -- rbSPIN: touch devices only build 3D icons near the visible window
	local rbSpinCards = {} -- rbSPIN: [i] = { card = Frame, itemId = id, vp = ViewportFrame? }
	local rbSpinVpMax = 0 -- rbSPIN: max reel ViewportFrames alive at once
	for i = 1, totalCards do
		local entry = stripData[i]
		local cardTier = rarityTierOf(entry.itemId, entry.rarity) -- Rarity
		local st = rarityTierStyle(cardTier) -- Rarity (was RARITY_STYLE[entry.rarity])

		local card = Instance.new("Frame")
		card.Name = "Card_" .. i
		card.AnchorPoint = Vector2.new(0.5, 0.5)
		card.Position = UDim2.fromScale((i - 0.5) * cardStep, 0.5)
		card.Size = UDim2.fromScale(cardW, 0.84)
		card.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
		card.BorderSizePixel = 0
		card.Parent = track
		addCorner(card, 7)

		local grad = Instance.new("UIGradient")
		grad.Rotation = 90
		grad.Color = ColorSequence.new(st.cardTop, st.cardBot)
		grad.Parent = card

		local cStroke = Instance.new("UIStroke")
		cStroke.Color = st.stroke
		cStroke.Thickness = cardTier == "LEGENDARY" and 2.5 or 1.5 -- Rarity
		cStroke.Transparency = 0.05 -- Rarity
		cStroke.Transparency = 0.25
		cStroke.Parent = card

		drawCardIcon(card, entry.itemId)
		rbSpinCards[i] = { card = card, itemId = entry.itemId } -- rbSPIN
		if RacItemIcons and not rbSpinMobile then -- rbICON: 3D icon in place of the 2D art; tier colours, name and rarity text unchanged -- rbSPIN: desktop only
			local iconHolder = card:FindFirstChild("Icon") -- rbICON
			if iconHolder then -- rbICON
				local okM, vp = pcall(RacItemIcons.Make, entry.itemId, iconHolder, { rotate = (i == winIdx) }) -- rbICON
				if okM and vp then -- rbICON
					rbSpinCards[i].vp = vp -- rbSPIN
					rbSpinVpMax += 1 -- rbSPIN
					for _, ch in ipairs(iconHolder:GetChildren()) do -- rbICON
						if ch ~= vp and ch:IsA("GuiObject") then -- rbICON
							ch.Visible = false -- rbICON
						end -- rbICON
					end -- rbICON
				end -- rbICON
			end -- rbICON
		end -- rbICON

		local nameLbl = Instance.new("TextLabel")
		nameLbl.Name = "ItemTitle"
		nameLbl.AnchorPoint = Vector2.new(0.5, 1)
		nameLbl.Position = UDim2.fromScale(0.5, 0.84)
		nameLbl.Size = UDim2.fromScale(0.90, 0.18)
		nameLbl.BackgroundTransparency = 1
		nameLbl.Font = Enum.Font.GothamBold
		nameLbl.TextScaled = true
		nameLbl.TextColor3 = Color3.fromRGB(238, 240, 245)
		nameLbl.Text = rarityLabel(entry.itemId) -- Rarity
		nameLbl.Position = UDim2.fromScale(0.5, 0.80) -- Rarity: leave room for the tier name
		nameLbl.Size = UDim2.fromScale(0.90, 0.15) -- Rarity
		local tierLbl = Instance.new("TextLabel") -- Rarity: small tier name under the item name
		tierLbl.Name = "TierName" -- Rarity
		tierLbl.AnchorPoint = Vector2.new(0.5, 1) -- Rarity
		tierLbl.Position = UDim2.fromScale(0.5, 0.885) -- Rarity
		tierLbl.Size = UDim2.fromScale(0.90, 0.085) -- Rarity
		tierLbl.BackgroundTransparency = 1 -- Rarity
		tierLbl.Font = Enum.Font.GothamBold -- Rarity
		tierLbl.TextScaled = true -- Rarity
		tierLbl.TextColor3 = st.color -- Rarity
		tierLbl.Text = st.name -- Rarity
		tierLbl.Parent = card -- Rarity
		nameLbl.Parent = card

		local bar = Instance.new("Frame")
		bar.Name = "RarityBar"
		bar.AnchorPoint = Vector2.new(0.5, 1)
		bar.Position = UDim2.fromScale(0.5, 1)
		bar.Size = UDim2.fromScale(1, 0.11)
		bar.BackgroundColor3 = st.bar
		bar.BorderSizePixel = 0
		bar.Parent = card
		addCorner(bar, 4)

		if i == winIdx then
			winningCardFrame = card
		end
	end

	-- Center marker line + top/bottom pointers
	local marker = Instance.new("Frame")
	marker.Name = "CenterMarker"
	marker.AnchorPoint = Vector2.new(0.5, 0.5)
	marker.Position = UDim2.fromScale(0.5, 0.5)
	marker.Size = UDim2.new(0, 3, 1, 0)
	marker.BackgroundColor3 = Color3.fromRGB(245, 200, 72)
	marker.BorderSizePixel = 0
	marker.ZIndex = 10
	marker.Parent = stripWin

	local topPip = Instance.new("Frame")
	topPip.AnchorPoint = Vector2.new(0.5, 0)
	topPip.Position = UDim2.fromScale(0.5, 0)
	topPip.Size = UDim2.fromOffset(12, 6)
	topPip.BackgroundColor3 = Color3.fromRGB(245, 200, 72)
	topPip.BorderSizePixel = 0
	topPip.ZIndex = 11
	topPip.Parent = stripWin

	local botPip = Instance.new("Frame")
	botPip.AnchorPoint = Vector2.new(0.5, 1)
	botPip.Position = UDim2.fromScale(0.5, 1)
	botPip.Size = UDim2.fromOffset(12, 6)
	botPip.BackgroundColor3 = Color3.fromRGB(245, 200, 72)
	botPip.BorderSizePixel = 0
	botPip.ZIndex = 11
	botPip.Parent = stripWin

	-- Rarity flash overlay
	local flash = Instance.new("Frame")
	flash.Name = "RarityFlash"
	flash.Size = UDim2.fromScale(1, 1)
	flash.BackgroundColor3 = rarityTierStyle(winTier).bar -- Rarity
	flash.BackgroundTransparency = 1
	flash.BorderSizePixel = 0
	flash.ZIndex = 12
	flash.Parent = stripWin

	-- Bottom result banner (shown when strip lands)
	local resultTitle = Instance.new("TextLabel")
	resultTitle.Name = "ResultTitle"
	resultTitle.AnchorPoint = Vector2.new(0.5, 1)
	resultTitle.Position = UDim2.fromScale(0.5, 0.87)
	resultTitle.Size = UDim2.fromScale(0.88, 0.12)
	resultTitle.BackgroundTransparency = 1
	resultTitle.Font = Enum.Font.GothamBlack
	resultTitle.TextScaled = true
	resultTitle.TextColor3 = Color3.fromRGB(248, 248, 252)
	resultTitle.TextTransparency = 1
	resultTitle.Text = rarityLabel(itemId) -- Rarity
	resultTitle.Parent = panel

	local resultRarity = Instance.new("TextLabel")
	resultRarity.Name = "ResultRarity"
	resultRarity.AnchorPoint = Vector2.new(0.5, 1)
	resultRarity.Position = UDim2.fromScale(0.5, 0.96)
	resultRarity.Size = UDim2.fromScale(0.75, 0.085)
	resultRarity.BackgroundTransparency = 1
	resultRarity.Font = Enum.Font.GothamBold
	resultRarity.TextScaled = true
	resultRarity.TextColor3 = rarityTierStyle(winTier).text -- Rarity
	resultRarity.TextTransparency = 1
	resultRarity.Text = rarityTierStyle(winTier).badge .. "  •  Click to continue" -- Rarity
	resultTitle.TextColor3 = rarityTierStyle(winTier).color -- Rarity: banner in the tier colour
	resultRarity.Parent = panel

	-- Compute exact start & landing X offsets in track scale so strip[winIdx] lands dead under 0.5 (+ small random jitter)
	local jitter = (math.random() * 2 - 1) * (cardW * 0.28)
	local startX = 0.5 - (1.5 * cardStep)
	local endX = 0.5 - ((winIdx - 0.5) * cardStep) + jitter
	local duration = 4.9 -- rbSPIN: main ease-out spin (was 2.5); + ~1.1 s near-miss creep back = ~6.0 s total
	local rbSpinNearMiss = cardStep * 0.85 -- rbSPIN: overshoot past the winner into the next card (clears the boundary even with landing jitter)
	local rbSpinCreepDur = 1.1 -- rbSPIN: slow creep back onto the winner
	local rbSpinWindow = 3 -- rbSPIN: mobile 3D icons for cards within this many slots of the centre card

	-- rbSPIN: mobile ViewportFrame window. Cards inside centre +/- rbSpinWindow get a 3D icon; others drop it and show 2D art.
	local function rbSpinMobileUpdate(curX) -- rbSPIN
		if not rbSpinMobile or not RacItemIcons then -- rbSPIN
			return -- rbSPIN
		end -- rbSPIN
		local centre = math.floor((0.5 - curX) / cardStep) + 1 -- rbSPIN: card under the centre marker
		local alive = 0 -- rbSPIN
		for i = 1, totalCards do -- rbSPIN
			local e = rbSpinCards[i] -- rbSPIN
			if e and e.card and e.card.Parent then -- rbSPIN
				local holder = e.card:FindFirstChild("Icon") -- rbSPIN
				local near = math.abs(i - centre) <= rbSpinWindow -- rbSPIN
				if holder and near and not (e.vp and e.vp.Parent) then -- rbSPIN
					local okM, vp = pcall(RacItemIcons.Make, e.itemId, holder, { rotate = (i == winIdx) }) -- rbSPIN
					if okM and vp then -- rbSPIN
						e.vp = vp -- rbSPIN
						for _, ch in ipairs(holder:GetChildren()) do -- rbSPIN
							if ch ~= vp and ch:IsA("GuiObject") then -- rbSPIN
								ch.Visible = false -- rbSPIN
							end -- rbSPIN
						end -- rbSPIN
					end -- rbSPIN
				elseif holder and not near and e.vp then -- rbSPIN
					e.vp:Destroy() -- rbSPIN
					e.vp = nil -- rbSPIN
					for _, ch in ipairs(holder:GetChildren()) do -- rbSPIN
						if ch:IsA("GuiObject") then -- rbSPIN
							ch.Visible = true -- rbSPIN
						end -- rbSPIN
					end -- rbSPIN
				end -- rbSPIN
				if e.vp and e.vp.Parent then -- rbSPIN
					alive += 1 -- rbSPIN
				end -- rbSPIN
			end -- rbSPIN
		end -- rbSPIN
		if alive > rbSpinVpMax then -- rbSPIN
			rbSpinVpMax = alive -- rbSPIN
		end -- rbSPIN
	end -- rbSPIN
	local function rbSpinTick(curX, lastIdx) -- rbSPIN: tick on every actual centre-marker card crossing (either direction)
		local idx = math.floor((0.5 - curX) / cardStep) + 1 -- rbSPIN
		if idx ~= lastIdx then -- rbSPIN
			playOneShot(Config.LootChests.Sounds.Tick, 0.22, 2.6, 0.25) -- rbSPIN
		end -- rbSPIN
		return idx -- rbSPIN
	end -- rbSPIN

	local canDismiss = false
	local dismissed = false
	local function cleanup()
		if dismissed then
			return
		end
		dismissed = true
		revealPlaying = false
		if gui and gui.Parent then
			gui:Destroy()
		end
	end

	backdrop.MouseButton1Click:Connect(function()
		if canDismiss then
			cleanup()
		end
	end)

	-- Animate strip with quintic ease-out and tick sounds on every card crossing center
	-- rbSPIN: slower suspense spin: 4.9 s quint ease-out to just past the winner (into the next card),
	-- rbSPIN: then a ~1.1 s creep back onto the winner (~6.0 s total), 0.4 s silence, +0.5 s held for LEGENDARY.
	task.spawn(function()
		local t0 = os.clock()
		local lastCardIdx = math.floor((0.5 - startX) / cardStep) + 1
		local spinDir = (endX < startX) and -1 or 1 -- rbSPIN
		local overX = endX + spinDir * rbSpinNearMiss -- rbSPIN

		rbSpinMobileUpdate(startX) -- rbSPIN
		while not dismissed and gui.Parent do
			local elapsed = os.clock() - t0
			local alpha = math.clamp(elapsed / duration, 0, 1)
			local eased = 1 - math.pow(1 - alpha, 5) -- rbSPIN: quint ease-out (was ^4.2)
			local curX = startX + (overX - startX) * eased -- rbSPIN (was endX)
			track.Position = UDim2.fromScale(curX, 0)

			lastCardIdx = rbSpinTick(curX, lastCardIdx) -- rbSPIN
			rbSpinMobileUpdate(curX) -- rbSPIN

			if alpha >= 1 then
				break
			end
			RunService.RenderStepped:Wait()
		end

		-- rbSPIN: near-miss tease - creep back from the overshoot onto the winner
		local creepT0 = os.clock() -- rbSPIN
		while not dismissed and gui.Parent do -- rbSPIN
			local a = math.clamp((os.clock() - creepT0) / rbSpinCreepDur, 0, 1) -- rbSPIN
			local e = a * a * (3 - 2 * a) -- rbSPIN: smoothstep
			local curX = overX + (endX - overX) * e -- rbSPIN
			track.Position = UDim2.fromScale(curX, 0) -- rbSPIN
			lastCardIdx = rbSpinTick(curX, lastCardIdx) -- rbSPIN
			rbSpinMobileUpdate(curX) -- rbSPIN
			if a >= 1 then -- rbSPIN
				break -- rbSPIN
			end -- rbSPIN
			RunService.RenderStepped:Wait() -- rbSPIN
		end -- rbSPIN
		if not dismissed and gui.Parent then -- rbSPIN: land exactly on the winner (server item, winIdx)
			track.Position = UDim2.fromScale(endX, 0) -- rbSPIN
			rbSpinMobileUpdate(endX) -- rbSPIN
		end -- rbSPIN
		local spinDur = os.clock() - t0 -- rbSPIN

		-- rbSPIN: 0.4 s of silence after the reel settles, plus 0.5 s held suspense for LEGENDARY
		local silenceUntil = os.clock() + 0.4 + ((winTier == "LEGENDARY") and 0.5 or 0) -- rbSPIN
		while not dismissed and gui.Parent and os.clock() < silenceUntil do -- rbSPIN
			RunService.RenderStepped:Wait() -- rbSPIN
		end -- rbSPIN

		if dismissed or not gui.Parent then
			return
		end

		local winStyle = rarityTierStyle(winTier) -- Rarity
		local isLegendary = (winTier == "LEGENDARY") -- Rarity
		print(string.format("RACLOOT|spin|%s|%s|dur=%.2f|item=%s|tier=%s|vp=%d", tostring(itemId), tostring(winTier), spinDur, tostring(itemId), tostring(winTier), rbSpinVpMax)) -- Rarity -- rbSPIN: extra fields appended

		-- Rarity flash + panel border glow
		flash.BackgroundTransparency = isLegendary and 0.25 or 0.55
		TweenService:Create(flash, TweenInfo.new(0.65, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			BackgroundTransparency = 1,
		}):Play()
		TweenService:Create(panelStroke, TweenInfo.new(0.35), {
			Color = winStyle.stroke,
			Thickness = isLegendary and 3.5 or 2.5,
		}):Play()

		-- Scale up winning card
		if winningCardFrame then
			winningCardFrame.ZIndex = 8
			TweenService:Create(winningCardFrame, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), {
				Size = UDim2.fromScale(cardW * 1.12, 0.92),
			}):Play()
		end

		-- Reveal sound
		if isLegendary then
			playOneShot(Config.LootChests.Sounds.LegendaryReveal, 0.72, 1.0, 3.2)
			-- Gold shimmer sweep across the winning card + UI gold sparkle burst
			if winningCardFrame then
				local shimmer = Instance.new("Frame")
				shimmer.Size = UDim2.fromScale(1, 1)
				shimmer.BackgroundColor3 = Color3.fromRGB(255, 240, 175)
				shimmer.BackgroundTransparency = 0.45
				shimmer.BorderSizePixel = 0
				shimmer.ZIndex = 9
				shimmer.Parent = winningCardFrame
				addCorner(shimmer, 7)
				local sg = Instance.new("UIGradient")
				sg.Rotation = 25
				sg.Transparency = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 1),
					NumberSequenceKeypoint.new(0.45, 0.15),
					NumberSequenceKeypoint.new(0.55, 0.15),
					NumberSequenceKeypoint.new(1, 1),
				})
				sg.Offset = Vector2.new(-1, 0)
				sg.Parent = shimmer
				TweenService:Create(sg, TweenInfo.new(0.9, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, 1), {
					Offset = Vector2.new(1, 0),
				}):Play()
			end

			for p = 1, 24 do
				local dot = Instance.new("Frame")
				dot.AnchorPoint = Vector2.new(0.5, 0.5)
				dot.Position = UDim2.fromScale(0.5, 0.5)
				local sz = math.random(5, 10)
				dot.Size = UDim2.fromOffset(sz, sz)
				dot.BackgroundColor3 = (p % 2 == 0) and Color3.fromRGB(255, 226, 106) or Color3.fromRGB(255, 248, 200)
				dot.BorderSizePixel = 0
				dot.ZIndex = 14
				dot.Parent = stripWin
				addCorner(dot, sz)
				local ang = (p / 24) * math.pi * 2 + (math.random() - 0.5) * 0.25
				local rx = math.cos(ang) * (0.22 + math.random() * 0.22)
				local ry = math.sin(ang) * (0.28 + math.random() * 0.24)
				TweenService:Create(dot, TweenInfo.new(0.85 + math.random() * 0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
					Position = UDim2.fromScale(0.5 + rx, 0.5 + ry),
					BackgroundTransparency = 1,
					Size = UDim2.fromOffset(2, 2),
				}):Play()
			end
		else
			playOneShot(Config.LootChests.Sounds.CommonReveal, 0.45, 1.25, 1.6)
		end

		if isLegendary then -- Rarity: gold shimmer sweep across the result banner
			local bg = Instance.new("UIGradient") -- Rarity
			bg.Rotation = 15 -- Rarity
			bg.Color = ColorSequence.new({ -- Rarity
				ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 200, 61)), -- Rarity
				ColorSequenceKeypoint.new(0.5, Color3.fromRGB(255, 246, 205)), -- Rarity
				ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 200, 61)), -- Rarity
			}) -- Rarity
			bg.Offset = Vector2.new(-1, 0) -- Rarity
			bg.Parent = resultTitle -- Rarity
			TweenService:Create(bg, TweenInfo.new(1.0, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, 2), { -- Rarity
				Offset = Vector2.new(1, 0), -- Rarity
			}):Play() -- Rarity
		end -- Rarity

		-- Show item name & rarity text
		TweenService:Create(resultTitle, TweenInfo.new(0.28), { TextTransparency = 0 }):Play()
		TweenService:Create(resultRarity, TweenInfo.new(0.28), { TextTransparency = 0 }):Play()

		canDismiss = true
		if grantToken and ChestRevealDone and not grantAcked then -- rbGRANT: banner is showing; server may grant now
			grantAcked = true
			ChestRevealDone:FireServer(grantToken)
			print("RACLOOT|reveal_ack|item=" .. tostring(itemId)) -- rbGRANT
		end
		task.delay(Config.LootChests.AutoCloseDelay or 3.2, cleanup)
	end)
end

ChestReveal.OnClientEvent:Connect(function(chestId, itemId, rarity, _roll, grantToken) -- rbGRANT: token appended by server
	localOpenedChests[chestId] = true
	setChestOpenVisual(chestId, true, true)
	playOneShot(Config.LootChests.Sounds.Creak, 0.55, 1.0, 1.5)
	playRevealUI(itemId, rarity, grantToken) -- rbGRANT
end)

local COOKIE_LINE = "I feel like Fat Rob" -- CrumbleCookie
local COOKIE_CRUNCH_SOUND = "rbxassetid://9113734496" -- CrumbleCookie: Celery Break 1 (already used in this game as a crunch)

-- CrumbleCookie: chat bubble over the eater's head; BillboardGui fallback (LightInfluence 1, AlwaysOnTop false)
local function cookieBubble(char)
	local head = char and (char:FindFirstChild("Head") or char:FindFirstChild("HumanoidRootPart"))
	if not head then
		return
	end
	local ok = false
	pcall(function()
		local TextChatService = game:GetService("TextChatService")
		if TextChatService.ChatVersion == Enum.ChatVersion.TextChatService then
			TextChatService:DisplayBubble(head, COOKIE_LINE)
			ok = true
		end
	end)
	if ok then
		return
	end
	local old = head:FindFirstChild("CrumbleCookieBubble")
	if old then
		old:Destroy()
	end
	local bb = Instance.new("BillboardGui")
	bb.Name = "CrumbleCookieBubble"
	bb.Adornee = head
	bb.Size = UDim2.fromOffset(200, 44)
	bb.StudsOffset = Vector3.new(0, 2.6, 0)
	bb.LightInfluence = 1
	bb.AlwaysOnTop = false
	bb.Parent = head
	local lbl = Instance.new("TextLabel")
	lbl.Size = UDim2.fromScale(1, 1)
	lbl.BackgroundColor3 = Color3.fromRGB(250, 250, 250)
	lbl.BackgroundTransparency = 0.1
	lbl.Font = Enum.Font.GothamMedium
	lbl.TextScaled = true
	lbl.TextColor3 = Color3.fromRGB(20, 20, 24)
	lbl.Text = COOKIE_LINE
	lbl.Parent = bb
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 10)
	corner.Parent = lbl
	task.delay(4, function()
		if bb.Parent then
			bb:Destroy()
		end
	end)
end

-- CrumbleCookie: short eat animation. Local cookie copy in the right hand rises to the mouth with two little
-- bites (the real held item is already consumed on the server), then the bubble appears.
local function cookieEatFX(eater)
	if typeof(eater) ~= "Instance" or not eater:IsA("Player") then
		return
	end
	local char = eater.Character
	if not char then
		return
	end
	local s = Instance.new("Sound")
	s.Name = "CrumbleCookieCrunch"
	s.SoundId = COOKIE_CRUNCH_SOUND
	s.Volume = 0.8
	s.PlaybackSpeed = 1.1
	local head = char:FindFirstChild("Head") or char:FindFirstChild("HumanoidRootPart")
	s.Parent = head or SoundService
	s:Play()
	task.delay(2, function()
		if s.Parent then
			s:Destroy()
		end
	end)

	task.spawn(function()
		local hand = char:FindFirstChild("RightHand") or char:FindFirstChild("Right Arm")
		local copy
		if hand and hand:IsA("BasePart") then
			local okBuild, m = pcall(function()
				return require(ReplicatedStorage:WaitForChild("JayModules"):WaitForChild("ItemModels")).Build("CrumbleCookie")
			end)
			if okBuild and m and m.PrimaryPart then
				copy = m
				for _, d in ipairs(copy:GetDescendants()) do
					if d:IsA("BasePart") then
						d.Anchored = false
						d.CanCollide = false
						d.CanQuery = false
						d.CanTouch = false
						d.Massless = true
					end
				end
				local isR15 = hand.Name ~= "Right Arm"
				local rest = if isR15 then CFrame.new(0, -0.15, -0.25) * CFrame.Angles(math.rad(-20), 0, 0) else CFrame.new(0, -1, -0.5)
				local mouth = if isR15 then CFrame.new(0, 0.9, -0.75) * CFrame.Angles(math.rad(35), 0, 0) else CFrame.new(0, 0.9, -0.9) * CFrame.Angles(math.rad(35), 0, 0)
				local bite = mouth * CFrame.new(0, -0.12, 0.08)
				local w = Instance.new("Weld")
				w.Name = "CrumbleCookieEatWeld"
				w.Part0 = hand
				w.Part1 = copy.PrimaryPart
				w.C0 = rest
				w.Parent = copy.PrimaryPart
				copy.Name = "CrumbleCookieEatAnim"
				copy.Parent = char
				local function tw(dur, goal)
					local t = TweenService:Create(w, TweenInfo.new(dur, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { C0 = goal })
					t:Play()
					t.Completed:Wait()
				end
				tw(0.28, mouth)
				tw(0.1, bite)
				tw(0.1, mouth)
				tw(0.1, bite)
			end
		end
		task.wait(0.05)
		if copy then
			copy:Destroy()
		end
		cookieBubble(char)
	end)
end

-- Input: Left-click or F uses the selected boost item (blocked while reveal UI is open)
local lastInputAt = 0
local function tryUseSelected()
	if revealPlaying then
		return
	end
	local now = os.clock()
	if now - lastInputAt < 0.25 then
		return
	end
	local sel = stateFolder:GetAttribute("SelectedItem")
	if typeof(sel) ~= "string" or not USABLE_ITEMS[sel] then
		return
	end
	if sel == "GrabberHook" then -- grabber GrabberHook: click / [F] / USE are handled by RacGrabber GrabberClient; no normal use
		return
	end
	lastInputAt = now
	UseBoostItem:FireServer(sel)
end

UserInputService.InputBegan:Connect(function(input, gameProcessed)
	if gameProcessed then
		return
	end
	if input.UserInputType == Enum.UserInputType.MouseButton1 or input.KeyCode == Enum.KeyCode.F then
		tryUseSelected()
	end
end)

-- CrumbleCookie USE button (touch devices only). A screen tap no longer uses items (RAC builder: taps to look or
-- move would burn Geek Bars and Salts). Shown only while a usable boost item (USABLE_ITEMS) is selected.
-- RacUseButtonPressed (BindableEvent under this script) fires with the selected item id whenever the button is
-- pressed; it calls the same tryUseSelected path as click / [F], so the 0.25 s input guard applies.
-- Other items (e.g. Grabber Hook) can listen: script:WaitForChild("RacUseButtonPressed").Event:Connect(function(itemId) ... end)
local useBtnPressed = Instance.new("BindableEvent") -- CrumbleCookie USE button
useBtnPressed.Name = "RacUseButtonPressed" -- CrumbleCookie USE button
useBtnPressed.Parent = script -- CrumbleCookie USE button

local useBtn = nil -- CrumbleCookie USE button
if UserInputService.TouchEnabled then -- CrumbleCookie USE button
	useBtn = Instance.new("TextButton")
	useBtn.Name = "RacUseButton"
	-- right of the hotbar (hotbar right edge ~ +89 px, Drop button is centred above it), clear of the
	-- bottom-left thumbstick and the bottom-right jump area
	useBtn.AnchorPoint = Vector2.new(0, 1)
	useBtn.Position = UDim2.new(0.5, 104, 1, -18)
	useBtn.Size = UDim2.fromOffset(76, 52)
	useBtn.BackgroundColor3 = Color3.fromRGB(40, 92, 64)
	useBtn.BackgroundTransparency = 0.15
	useBtn.TextColor3 = Color3.fromRGB(235, 245, 238)
	useBtn.Font = Enum.Font.GothamBlack
	useBtn.TextSize = 20
	useBtn.Text = "USE"
	useBtn.AutoButtonColor = true
	useBtn.Visible = false
	useBtn.Parent = hud
	local ubCorner = Instance.new("UICorner")
	ubCorner.CornerRadius = UDim.new(0, 10)
	ubCorner.Parent = useBtn
	local ubStroke = Instance.new("UIStroke")
	ubStroke.Color = Color3.fromRGB(150, 210, 170)
	ubStroke.Thickness = 2
	ubStroke.Parent = useBtn
	useBtn.Activated:Connect(function()
		local sel = stateFolder:GetAttribute("SelectedItem")
		useBtnPressed:Fire(sel)
	end)
end

useBtnPressed.Event:Connect(function() -- CrumbleCookie USE button: same path as click / [F]
	tryUseSelected()
end)

local function refreshUseBtn() -- CrumbleCookie USE button
	if not useBtn then
		return
	end
	local sel = stateFolder:GetAttribute("SelectedItem")
	local usable = typeof(sel) == "string" and USABLE_ITEMS[sel] == true
	useBtn.Visible = usable and not revealPlaying
	if usable then
		useBtn.Text = if sel == "CrumbleCookie" then "EAT" else "USE"
	end
end
stateFolder:GetAttributeChangedSignal("SelectedItem"):Connect(refreshUseBtn) -- CrumbleCookie USE button
refreshUseBtn() -- CrumbleCookie USE button

BoostFX.OnClientEvent:Connect(function(kind, arg1)
	if kind == "GeekBarPuff" then
		spawnVaporCloud(arg1)
	elseif kind == "CrumbleCookieEat" then -- CrumbleCookie
		cookieEatFX(arg1)
	end
end)
