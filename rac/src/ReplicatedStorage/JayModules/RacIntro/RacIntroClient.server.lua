-- Script (RunContext = Client): ReplicatedStorage/JayModules/RacIntro/RacIntroClient
-- rb37 overhaul (Dec 21 2026):
--   1. Smooth flyover: waits for map build + preloads assets + builds all monster bio cards & ViewportFrame clones
--      BEFORE the first shot starts. Zero workspace scans, zero polling loops, zero raycasts, zero prints during motion.
--   2. Same-frame blackout: collects all Light & Neon/emissive parts up front (+ DescendantAdded), driven by ONE
--      signal (server "blackout" event / RacGameStarted attribute), turning off every light + neon + Lighting in one
--      tight zero-yield loop on one frame. Never reverts lights back to Enabled = true.
--   3. Consistent brightness: balanced indoor C.RacLit owned solely by RacIntroClient until RacGameStarted == true,
--      with a silent Lighting drift audit logged ONLY after blackout.
--   4. Alternating Monster Roster: shot -> quick fade -> pre-built ViewportFrame bio card (~3.5 s) -> quick fade ->
--      next shot, pairing each monster with its home location. All cards torn down before/at the blackout boom.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Lighting = game:GetService("Lighting")
local ContentProvider = game:GetService("ContentProvider")
local CollectionService = game:GetService("CollectionService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local StarterGui = game:GetService("StarterGui")

local player = Players.LocalPlayer
if not player then return end

local C = require(script.Parent:WaitForChild("IntroConfig"))
if not C.Enabled then return end

local MonsterBios = nil
do
	local ok, mod = pcall(function()
		return require(script.Parent.Parent:WaitForChild("RacMonsterBios", 10))
	end)
	if ok and type(mod) == "table" then MonsterBios = mod end
end

local T0 = os.clock()
local T = C.Tour or {}
local LIGHT_TAG = "RacIntroLight"
local frameCount = 0
local frameCountConn
frameCountConn = RunService.RenderStepped:Connect(function()
	frameCount += 1
end)

local function since() return os.clock() - T0 end

---------------------------------------------------------------- rb37: Real RAC lit until single-signal blackout
local RL = C.RacLit or {}
local HR = C.HorrorLightingRestore or {}
local HORROR_ON = true
do
	local ok, jc = pcall(function()
		local m = script.Parent.Parent:FindFirstChild("Config")
		return m and require(m)
	end)
	if ok and type(jc) == "table" and jc.HorrorLightsOff == false then HORROR_ON = false end
end

local LIT_PROPS = {
	"ClockTime", "Brightness", "Ambient", "OutdoorAmbient",
	"EnvironmentDiffuseScale", "EnvironmentSpecularScale", "ExposureCompensation", "FogEnd",
}

local RAC = {
	level = 1,
	ended = false,
	started = false,
	lights = {},     -- [Light] = origBrightness
	lightList = {},  -- flat array for zero-allocation tight blackout loop
	glows = {},      -- [BasePart] = { color, origColor, origMat, origTransp, transp }
	glowList = {},   -- flat array for zero-allocation tight blackout loop
	nLights = 0,
	nGlows = 0,
	conns = {},
	before = nil,
	prevLevel = 1,
	litApplied = false,
	postFx = { enabled = {}, atm = {}, beforeShadows = nil },
	skip = {},
}
for _, n in ipairs(RL.SkipNames or {}) do RAC.skip[n] = true end

local NEON, PLASTIC, DARK = Enum.Material.Neon, Enum.Material.SmoothPlastic, Color3.new(0, 0, 0)
local flickerGen = 0
local lightingDrifts = {}
local lightingDriftCount = 0

-- Exempt: player's flashlight / candle, EXIT signs, NPCs, tools, finale + scare lights
local function racSkip(inst)
	local cur = inst
	while cur and cur ~= workspace and cur ~= game do
		local n = cur.Name
		if RAC.skip[n] or n == "JayFlashlightBeam" or n == "Held_Flashlight" or n == "Held_Candle" or n == "_RacIntroRig" then
			return true
		end
		if cur:GetAttribute(LIGHT_TAG) or cur:IsA("Camera") or cur:IsA("Tool") or cur:FindFirstChildOfClass("Humanoid") then
			return true
		end
		if string.find(string.lower(n), "exit", 1, true) then
			return true
		end
		cur = cur.Parent
	end
	return false
end

local preboomLightDisables = 0
local function applyLight(l)
	local baseB = RAC.lights[l]
	if not baseB then return end
	local on = RAC.level > 0.15
	local b = baseB * math.max(RAC.level, 0.25)
	if l.Enabled ~= on then l.Enabled = on end
	if math.abs(l.Brightness - b) > 1e-3 then l.Brightness = b end
end

local function applyGlow(p)
	local g = RAC.glows[p]
	if not g then return end
	local on = RAC.level > 0.5
	local mat = on and NEON or PLASTIC
	local col = on and g.color or g.color:Lerp(DARK, 0.75)
	if p.Material ~= mat then p.Material = mat end
	if p.Color ~= col then p.Color = col end
	if p.Transparency ~= g.transp then p.Transparency = g.transp end
end

local function lightOne(inst)
	if RAC.ended or not inst.Parent then return end
	if inst:IsA("Light") then
		if RAC.lights[inst] or racSkip(inst) then return end
		local b = inst.Brightness
		-- rb47: keep a dim baked brightness as it is (was boosted to BaseBrightness or 1, which flooded the RAC)
		if b <= 0.05 and inst:GetAttribute("BaseBrightness") ~= nil then b = tonumber(inst:GetAttribute("BaseBrightness")) or b end
		RAC.lights[inst] = b
		RAC.nLights += 1
		RAC.lightList[RAC.nLights] = inst
		applyLight(inst)
		table.insert(RAC.conns, inst:GetPropertyChangedSignal("Enabled"):Connect(function()
			if RAC.ended or RAC.level <= 0.15 then return end
			if not inst.Enabled then
				preboomLightDisables += 1
				inst.Enabled = true
			end
		end))
	elseif inst:IsA("BasePart") then
		if RAC.glows[inst] then return end
		local orig = inst:GetAttribute("RacOrigMaterial") or inst:GetAttribute("NL_OrigMaterial")
		local atmo = inst:GetAttribute("OnColor") ~= nil or inst:GetAttribute("IdleWhenUnlit") ~= nil
		if orig ~= "Neon" and not atmo and inst.Material ~= NEON then return end
		if racSkip(inst) then return end
		local col = inst:GetAttribute("OnColor") or inst:GetAttribute("RacOrigColor") or inst:GetAttribute("NL_OrigColor")
		local onCol = typeof(col) == "Color3" and col or inst.Color
		RAC.glows[inst] = {
			color = onCol,
			darkColor = onCol:Lerp(DARK, 0.75),
			origTransp = inst.Transparency,
			transp = atmo and (tonumber(inst:GetAttribute("OnTransparency")) or 0) or inst.Transparency,
		}
		RAC.nGlows += 1
		RAC.glowList[RAC.nGlows] = inst
		applyGlow(inst)
	end
end

local function lerpV(a, b, t)
	if typeof(a) == "Color3" then return a:Lerp(b, t) end
	return a + (b - a) * t
end

-- rb47: while lit, keep Bloom / SunRays off and atmosphere glare/haze at 0 (only writes on change)
local function applyLitPostFx()
	for _, c in ipairs(Lighting:GetChildren()) do
		if c:IsA("BloomEffect") and RL.DisableBloom and c.Enabled then
			c.Enabled = false
		elseif c:IsA("SunRaysEffect") and RL.DisableSunRays and c.Enabled then
			c.Enabled = false
		elseif c:IsA("Atmosphere") and RL.ZeroAtmosphereGlare then
			if c.Glare ~= 0 then c.Glare = 0 end
			if c.Haze ~= 0 then c.Haze = 0 end
		end
	end
	if RL.GlobalShadows ~= nil and Lighting.GlobalShadows ~= RL.GlobalShadows then
		if RAC.postFx.beforeShadows == nil then RAC.postFx.beforeShadows = Lighting.GlobalShadows end
		Lighting.GlobalShadows = RL.GlobalShadows
	end
end

-- rb47: remember Bloom / SunRays Enabled and Atmosphere Glare / Haze before the lit intro changes them
local function capturePostFx()
	local pf = RAC.postFx
	for _, c in ipairs(Lighting:GetChildren()) do
		if (c:IsA("BloomEffect") or c:IsA("SunRaysEffect")) and pf.enabled[c] == nil then
			pf.enabled[c] = c.Enabled
		elseif c:IsA("Atmosphere") and pf.atm[c] == nil then
			pf.atm[c] = { Glare = c.Glare, Haze = c.Haze }
		end
	end
end

-- rb47: horror blackout = NightLock's post-FX (Bloom/SunRays off, Glare/Haze 0, GlobalShadows true);
-- otherwise put back exactly what was captured before the lit intro.
local function restorePostFx()
	local pf = RAC.postFx
	if HORROR_ON then
		Lighting.GlobalShadows = true
		return
	end
	for c, en in pairs(pf.enabled) do
		if c.Parent then c.Enabled = en end
	end
	for c, v in pairs(pf.atm) do
		if c.Parent then c.Glare = v.Glare; c.Haze = v.Haze end
	end
	if pf.beforeShadows ~= nil then Lighting.GlobalShadows = pf.beforeShadows end
end

local setFixtureLevel -- forward declaration (rb47 fixture lights follow the flicker level)

local function applyRacLighting()
	if RAC.ended then return end
	local t = math.clamp(RAC.level, 0, 1)
	-- rb47: a frame that brings the level back to 1 after a flicker dip restores our own dimmed values;
	-- that is not an outside writer, so it is not counted as drift (it caused drift_events=21).
	-- rb56: the first enforcement call switches Lighting from the boot/horror values to the lit preset;
	-- that intended switch is not drift (it was the remaining 8 events, one per LIT_PROPS entry).
	local audit = (t >= 0.999) and ((RAC.prevLevel or 1) >= 0.999) and RAC.litApplied == true
	RAC.litApplied = true
	RAC.prevLevel = t
	applyLitPostFx()
	for _, k in ipairs(LIT_PROPS) do
		local v = RL[k]
		if v ~= nil then
			if t < 1 and HR[k] ~= nil and k ~= "ClockTime" and k ~= "FogEnd" then
				v = lerpV(HR[k], v, t)
			end
			local cur = Lighting[k]
			local drifted = false
			if typeof(v) == "number" then
				drifted = math.abs(cur - v) > 1e-3
			else
				drifted = (cur ~= v)
			end
			if drifted then
				if audit then
					lightingDrifts[k] = (lightingDrifts[k] or 0) + 1
					lightingDriftCount += 1
				end
				Lighting[k] = v
			end
		end
	end
	local atm = Lighting:FindFirstChildOfClass("Atmosphere")
	if atm and RL.AtmosphereDensity ~= nil then
		local dv = RL.AtmosphereDensity
		if t < 1 and HR.AtmosphereDensity ~= nil then
			dv = lerpV(HR.AtmosphereDensity, dv, t)
		end
		if math.abs(atm.Density - dv) > 1e-3 then
			if audit then
				lightingDrifts["Atmosphere.Density"] = (lightingDrifts["Atmosphere.Density"] or 0) + 1
				lightingDriftCount += 1
			end
			atm.Density = dv
		end
	end
end

local function racScan(root)
	for _, dsc in ipairs(root:GetDescendants()) do
		if dsc:IsA("Light") or dsc:IsA("BasePart") then
			lightOne(dsc)
		end
	end
end

local function setRacLevel(level)
	if RAC.ended then return end
	RAC.level = level
	for i = 1, RAC.nLights do
		local l = RAC.lightList[i]
		if l and l.Parent then applyLight(l) end
	end
	for i = 1, RAC.nGlows do
		local p = RAC.glowList[i]
		if p and p.Parent then applyGlow(p) end
	end
	applyRacLighting()
	if setFixtureLevel then setFixtureLevel(level) end
end

local destroyBioDeck -- forward declaration
local destroyAllIntroLights -- forward declaration
local destroyFixtureLights -- forward declaration (rb47)
local FIXTURE = { folder = nil, lights = {}, base = {}, built = false }

-- SAME-FRAME ZERO-YIELD BLACKOUT: turns off every tracked light + neon + writes horror Lighting in ONE frame.
local function endRacLit(why)
	if RAC.ended then return end
	RAC.ended = true
	flickerGen += 1
	pcall(function() RunService:UnbindFromRenderStep("RacIntroRacLit") end)
	for _, c in ipairs(RAC.conns) do c:Disconnect() end
	table.clear(RAC.conns)

	if destroyBioDeck then destroyBioDeck() end

	-- 1. Disable every tracked Light in one tight zero-yield loop (never revert back to Enabled = true!)
	local turnedOff = 0
	for i = 1, RAC.nLights do
		local l = RAC.lightList[i]
		if l and l.Parent then
			if HORROR_ON then
				if l.Enabled then l.Enabled = false end
			end
			local origB = RAC.lights[l]
			if origB and math.abs(l.Brightness - origB) > 1e-3 then
				l.Brightness = origB
			end
			turnedOff += 1
		end
	end

	-- 2. Swap every tracked Neon / emissive glow part back to non-emissive SmoothPlastic in the same frame
	for i = 1, RAC.nGlows do
		local p = RAC.glowList[i]
		if p and p.Parent then
			local g = RAC.glows[p]
			if g then
				if HORROR_ON then
					if p.Material ~= PLASTIC then p.Material = PLASTIC end
					if p.Color ~= g.darkColor then p.Color = g.darkColor end
				end
				if p.Transparency ~= g.origTransp then p.Transparency = g.origTransp end
			end
		end
	end

	-- 3. Write all horror Lighting properties + Atmosphere + post-FX in the same frame
	local target = HORROR_ON and HR or (RAC.before or {})
	for _, k in ipairs(LIT_PROPS) do
		if target[k] ~= nil then
			pcall(function() Lighting[k] = target[k] end)
		end
	end
	if HORROR_ON then
		for _, c in ipairs(Lighting:GetChildren()) do
			if c:IsA("Atmosphere") and HR.AtmosphereDensity ~= nil then
				c.Density = HR.AtmosphereDensity
				c.Glare = 0
				c.Haze = 0
			elseif c:IsA("BloomEffect") or c:IsA("SunRaysEffect") then
				c.Enabled = false
			elseif c:IsA("ColorCorrectionEffect") and c.Brightness > 0 then
				c.Brightness = 0
			end
		end
	end

	restorePostFx()
	if destroyAllIntroLights then destroyAllIntroLights() end
	if destroyFixtureLights then destroyFixtureLights() end -- rb47: intro-only fixture lights gone in the same frame
	player:SetAttribute("RacIntroLit", false)

	-- Diagnostic prints ONLY AFTER blackout
	local stillOn = 0
	for i = 1, RAC.nLights do
		local l = RAC.lightList[i]
		if l and l.Parent and l.Enabled then stillOn += 1 end
	end
	local fxLeft, fxOn = 0, 0
	for _, l in ipairs(FIXTURE.lights) do
		if l.Parent then
			fxLeft += 1
			if l.Enabled then fxOn += 1 end
		end
	end
	stillOn += fxOn
	print(string.format("INTRO|BLACKOUT|lights=%d|still_on=%d|frame=%d|side=client|why=%s|fixture_lights_left=%d",
		turnedOff, stillOn, frameCount, tostring(why), fxLeft))
	if frameCountConn then frameCountConn:Disconnect(); frameCountConn = nil end

	local driftNames = {}
	for k, cnt in pairs(lightingDrifts) do
		table.insert(driftNames, string.format("%s(%d)", k, cnt))
	end
	table.sort(driftNames)
	print(string.format("INTRO|LIGHTING_AUDIT|drift_events=%d|lights_disabled_preboom=%d|props=%s",
		lightingDriftCount, preboomLightDisables, #driftNames > 0 and table.concat(driftNames, ",") or "none"))
end

-- rb53: a player who joins after the boom skips the intro and goes straight to the dark game
local SKIP_LATE = ReplicatedStorage:GetAttribute("RacGameStarted") == true or player:GetAttribute("RacIntroSkip") == true

local function startRacLit()
	if RAC.started then return end
	if SKIP_LATE then
		RAC.started = true
		RAC.ended = true
		if frameCountConn then frameCountConn:Disconnect(); frameCountConn = nil end
		player:SetAttribute("RacIntroLit", false)
		print("INTRO|LATEJOIN|skip|RacGameStarted already true, no lit intro")
		return
	end
	RAC.started = true
	RAC.before = {}
	for _, k in ipairs(LIT_PROPS) do RAC.before[k] = Lighting[k] end
	capturePostFx()
	table.insert(RAC.conns, Lighting.ChildAdded:Connect(function()
		if not RAC.ended then capturePostFx() end
	end))
	player:SetAttribute("RacIntroLit", true)
	RunService:BindToRenderStep("RacIntroRacLit", Enum.RenderPriority.Last.Value + 1, applyRacLighting)
	applyRacLighting()
	-- Keep tracked light/glow arrays fresh cheaply via DescendantAdded (zero polling!)
	table.insert(RAC.conns, workspace.DescendantAdded:Connect(function(dsc)
		if RAC.ended then return end
		if dsc:IsA("Light") or dsc:IsA("BasePart") then
			task.defer(lightOne, dsc)
		end
	end))
	table.insert(RAC.conns, player:GetAttributeChangedSignal("RacIntroDone"):Connect(function()
		if player:GetAttribute("RacIntroDone") then
			endRacLit("server RacIntroDone")
		end
	end))
end

do
	local ok, err = pcall(startRacLit)
	if not ok then
		warn("INTRO|CLIENT|raclit start error (going dark): " .. tostring(err))
		endRacLit("start error")
	end
end

---------------------------------------------------------------- UI (no CanvasGroup, nothing tints the text)
local playerGui = player:WaitForChild("PlayerGui")
local gui = Instance.new("ScreenGui")
gui.Name = "RacIntroUI"
gui.DisplayOrder = C.Ui.DisplayOrder
gui.IgnoreGuiInset = true
gui.ResetOnSpawn = false
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

-- Layer 2: Pre-built Monster Bio Cards (behind TourShade so TourShade fades both shots and cards smoothly)
local bioLayer = Instance.new("Frame")
bioLayer.Name = "BioLayer"
bioLayer.Size = UDim2.fromScale(1, 1)
bioLayer.BackgroundColor3 = Color3.fromRGB(6, 7, 9)
bioLayer.BackgroundTransparency = 0.08
bioLayer.BorderSizePixel = 0
bioLayer.Visible = false
bioLayer.ZIndex = 2
bioLayer.Parent = gui

-- Layer 3: Smooth fade curtain between flyover shots and bio cards
local tourShade = Instance.new("Frame")
tourShade.Name = "TourShade"
tourShade.Size = UDim2.fromScale(1, 1)
tourShade.BackgroundColor3 = Color3.new(0, 0, 0)
tourShade.BackgroundTransparency = 0 -- black until map is ready and first shot begins
tourShade.BorderSizePixel = 0
tourShade.ZIndex = 3
tourShade.Parent = gui

-- Layer 4: Title, Vignette, Caption, START Button, Status
local overlay = Instance.new("Frame")
overlay.Name = "Overlay"
overlay.Size = UDim2.fromScale(1, 1)
overlay.BackgroundTransparency = 1
overlay.ZIndex = 4
overlay.Parent = gui

local function vignette(name, pos, size, rotation, tFrom, tTo)
	local f = Instance.new("Frame")
	f.Name = name
	f.Position = pos
	f.Size = size
	f.BackgroundColor3 = Color3.new(0, 0, 0)
	f.BackgroundTransparency = 0
	f.BorderSizePixel = 0
	f.ZIndex = 4
	local g = Instance.new("UIGradient")
	g.Rotation = rotation
	g.Transparency = NumberSequence.new(tFrom, tTo)
	g.Parent = f
	f.Parent = overlay
	return f
end
vignette("VigTop", UDim2.fromScale(0, 0), UDim2.fromScale(1, 0.36), 90, 0.12, 1)
vignette("VigBottom", UDim2.fromScale(0, 0.60), UDim2.fromScale(1, 0.40), 90, 1, 0.08)
vignette("VigLeft", UDim2.fromScale(0, 0), UDim2.fromScale(0.18, 1), 0, 0.35, 1)
vignette("VigRight", UDim2.fromScale(0.82, 0), UDim2.fromScale(0.18, 1), 0, 1, 0.35)

local function label(name, text, font, pos, size, color, maxSize, xAlign)
	local l = Instance.new("TextLabel")
	l.Name = name
	l.BackgroundTransparency = 1
	l.AnchorPoint = Vector2.new(xAlign == "left" and 0 or 0.5, 0.5)
	l.Position = pos
	l.Size = size
	l.Font = font
	l.Text = text
	l.TextColor3 = color
	l.TextStrokeColor3 = Color3.new(0, 0, 0)
	l.TextStrokeTransparency = 0.55
	l.TextScaled = true
	l.TextXAlignment = xAlign == "left" and Enum.TextXAlignment.Left or Enum.TextXAlignment.Center
	l.ZIndex = 6
	local k = Instance.new("UITextSizeConstraint")
	k.MaxTextSize = maxSize
	k.Parent = l
	l.Parent = overlay
	return l
end

label("Title", C.Ui.Title, Enum.Font.GothamBlack, UDim2.fromScale(0.5, 0.12), UDim2.fromScale(0.86, 0.11), Color3.fromRGB(236, 236, 232), 92)
local line = Instance.new("Frame")
line.Name = "GoldLine"
line.AnchorPoint = Vector2.new(0.5, 0.5)
line.Position = UDim2.fromScale(0.5, 0.188)
line.Size = UDim2.new(0.22, 0, 0, 2)
line.BackgroundColor3 = C.Ui.Gold
line.BorderSizePixel = 0
line.ZIndex = 6
line.Parent = overlay
label("Subtitle", C.Ui.Subtitle, Enum.Font.GothamMedium, UDim2.fromScale(0.5, 0.215), UDim2.fromScale(0.8, 0.028), C.Ui.Gold, 18)
local caption = label("Caption", "", Enum.Font.GothamMedium, UDim2.fromScale(0.035, 0.955), UDim2.fromScale(0.45, 0.026), Color3.fromRGB(205, 205, 200), 16, "left")
caption.TextTransparency = 1

local button = Instance.new("TextButton")
button.Name = "Start"
button.AnchorPoint = Vector2.new(0.5, 0.5)
button.Position = UDim2.fromScale(0.5, 0.80)
button.Size = UDim2.fromOffset(280, 62)
button.BackgroundColor3 = Color3.fromRGB(24, 24, 26)
button.BackgroundTransparency = 0.15
button.AutoButtonColor = false
button.Active = true
button.Text = "LOADING..."
button.Font = Enum.Font.GothamBold
button.TextSize = 26
button.TextColor3 = Color3.fromRGB(165, 165, 170)
button.ZIndex = 8
button.Parent = overlay
Instance.new("UICorner", button).CornerRadius = UDim.new(0, 6)
local stroke = Instance.new("UIStroke")
stroke.Color = Color3.fromRGB(85, 85, 90)
stroke.Thickness = 1.5
stroke.Parent = button

local status = label("Status", "Preparing the RAC...", Enum.Font.Gotham, UDim2.fromScale(0.5, 0.865), UDim2.fromScale(0.7, 0.028), Color3.fromRGB(190, 190, 195), 17)
local barBg = Instance.new("Frame")
barBg.Name = "BarBg"
barBg.AnchorPoint = Vector2.new(0.5, 0.5)
barBg.Position = UDim2.fromScale(0.5, 0.898)
barBg.Size = UDim2.fromOffset(280, 4)
barBg.BackgroundColor3 = Color3.fromRGB(45, 45, 50)
barBg.BorderSizePixel = 0
barBg.ZIndex = 6
barBg.Parent = overlay
Instance.new("UICorner", barBg).CornerRadius = UDim.new(1, 0)
local barFill = Instance.new("Frame")
barFill.Name = "Fill"
barFill.Size = UDim2.fromScale(0.05, 1)
barFill.BackgroundColor3 = C.Ui.Gold
barFill.BorderSizePixel = 0
barFill.ZIndex = 7
barFill.Parent = barBg
Instance.new("UICorner", barFill).CornerRadius = UDim.new(1, 0)

local hint = label("Hint", "", Enum.Font.Gotham, UDim2.fromScale(0.5, 0.935), UDim2.fromScale(0.7, 0.024), Color3.fromRGB(170, 170, 175), 15)

local curtain = Instance.new("Frame")
curtain.Name = "BlackoutFlash"
curtain.Size = UDim2.fromScale(1, 1)
curtain.BackgroundColor3 = Color3.new(0, 0, 0)
curtain.BackgroundTransparency = 1
curtain.BorderSizePixel = 0
curtain.ZIndex = 12
curtain.Parent = gui

gui.Parent = playerGui

local progressShown = 0.05
local function setStatus(text, frac)
	status.Text = text
	if frac then
		progressShown = math.clamp(frac, progressShown, 1)
		barFill.Size = UDim2.fromScale(progressShown, 1)
	end
end

---------------------------------------------------------------- Pre-built Monster Bio Cards (ViewportFrame)
local bioCards = {} -- [id] = { frame, vp, cam, pivotCF, dist, yawRad, pitchRad }
local activeBioCard = nil
local bioBuilt = false

local function findMonsterSource(lookup)
	if not lookup then return nil end
	if lookup.tag then
		local tagged = CollectionService:GetTagged(lookup.tag)
		if #tagged > 0 then return tagged[1] end
	end
	local root = lookup.root == "ReplicatedStorage" and ReplicatedStorage or workspace
	local cur = root
	for _, seg in ipairs(lookup.path or {}) do
		if not cur then break end
		cur = cur:FindFirstChild(seg)
	end
	if cur then return cur end
	if lookup.fallbackPrefix then
		for _, ch in ipairs(workspace:GetChildren()) do
			if string.sub(ch.Name, 1, #lookup.fallbackPrefix) == lookup.fallbackPrefix then
				return ch
			end
		end
	end
	return nil
end

local function cloneSanitizedModel(src)
	if not src then return nil end
	local prevArch = src.Archivable
	if not prevArch then pcall(function() src.Archivable = true end) end
	local ok, clone = pcall(function() return src:Clone() end)
	if not prevArch then pcall(function() src.Archivable = false end) end
	if not ok or not clone then return nil end

	-- Strip scripts, sounds, lights, prompts, particle/beam/trail FX, and GUIs
	for _, d in ipairs(clone:GetDescendants()) do
		if d:IsA("LuaSourceContainer") or d:IsA("Sound") or d:IsA("Light")
			or d:IsA("ProximityPrompt") or d:IsA("ParticleEmitter") or d:IsA("Beam")
			or d:IsA("Trail") or d:IsA("BillboardGui") or d:IsA("SurfaceGui")
			or d:IsA("Humanoid") or d:IsA("Animator") or d:IsA("AnimationController") then
			pcall(function() d:Destroy() end)
		elseif d:IsA("BasePart") then
			d.Anchored = true
			d.CanCollide = false
			d.CanTouch = false
			d.CanQuery = false
			d.CastShadow = false
			if d.Material == Enum.Material.Neon then
				d.Material = Enum.Material.SmoothPlastic
			end
		end
	end
	if clone:IsA("BasePart") then
		clone.Anchored = true
		clone.CanCollide = false
		local wrapper = Instance.new("Model")
		wrapper.Name = clone.Name
		clone.Parent = wrapper
		clone = wrapper
	end
	return clone
end

local function buildOneBioCard(entry)
	local card = Instance.new("Frame")
	card.Name = "BioCard_" .. tostring(entry.id)
	card.AnchorPoint = Vector2.new(0.5, 0.5)
	card.Position = UDim2.fromScale(0.5, 0.505)
	card.Size = UDim2.fromScale(0.68, 0.44)
	card.BackgroundColor3 = Color3.fromRGB(13, 15, 18)
	card.BackgroundTransparency = 0.06
	card.BorderSizePixel = 0
	card.Visible = false
	card.ZIndex = 2
	card.Parent = bioLayer

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 10)
	corner.Parent = card

	local cardStroke = Instance.new("UIStroke")
	cardStroke.Color = C.Ui.Gold
	cardStroke.Transparency = 0.45
	cardStroke.Thickness = 1.5
	cardStroke.Parent = card

	-- Top GMU green accent strip
	local accent = Instance.new("Frame")
	accent.Name = "AccentBar"
	accent.Size = UDim2.new(1, 0, 0, 4)
	accent.BackgroundColor3 = C.Ui.Green
	accent.BorderSizePixel = 0
	accent.ZIndex = 3
	accent.Parent = card

	-- Left: ViewportFrame portrait of real cloned model
	local vpFrame = Instance.new("Frame")
	vpFrame.Name = "PortraitBox"
	vpFrame.Position = UDim2.fromScale(0.03, 0.09)
	vpFrame.Size = UDim2.fromScale(0.35, 0.82)
	vpFrame.BackgroundColor3 = Color3.fromRGB(8, 10, 13)
	vpFrame.BorderSizePixel = 0
	vpFrame.ZIndex = 3
	vpFrame.Parent = card
	Instance.new("UICorner", vpFrame).CornerRadius = UDim.new(0, 8)
	local vpStroke = Instance.new("UIStroke")
	vpStroke.Color = Color3.fromRGB(65, 72, 78)
	vpStroke.Thickness = 1
	vpStroke.Parent = vpFrame

	local vp = Instance.new("ViewportFrame")
	vp.Name = "ModelViewport"
	vp.Size = UDim2.fromScale(1, 1)
	vp.BackgroundTransparency = 1
	vp.Ambient = Color3.fromRGB(165, 175, 190)
	vp.LightColor = Color3.fromRGB(245, 238, 220)
	vp.LightDirection = Vector3.new(-0.4, -0.6, -0.7)
	vp.ZIndex = 3
	vp.Parent = vpFrame

	local world = Instance.new("WorldModel")
	world.Parent = vp
	local vpCam = Instance.new("Camera")
	vpCam.FieldOfView = 34
	vpCam.Parent = vp
	vp.CurrentCamera = vpCam

	local src = findMonsterSource(entry.lookup)
	local clone = cloneSanitizedModel(src)
	local pivotCF, dist = CFrame.new(), 8
	if clone then
		clone.Parent = world
		local okBB, bbCF, bbSize = pcall(function() return clone:GetBoundingBox() end)
		if okBB and bbSize.Magnitude > 0.1 then
			local focusY = (entry.focusY or 0.1) * bbSize.Y
			pivotCF = CFrame.new(bbCF.Position + Vector3.new(0, focusY, 0))
			local maxDim = math.max(bbSize.X, bbSize.Y * 0.85, bbSize.Z)
			dist = math.max(3.5, maxDim * 1.45 * (entry.zoom or 1.15))
		else
			pivotCF = CFrame.new()
			dist = 8
		end
		local yaw = math.rad(entry.camYaw or 15)
		local pitch = math.rad(entry.camPitch or 8)
		local offset = CFrame.Angles(0, yaw, 0) * CFrame.Angles(-pitch, 0, 0) * Vector3.new(0, 0, -dist)
		vpCam.CFrame = CFrame.lookAt(pivotCF.Position + offset, pivotCF.Position)
	else
		local fallback = Instance.new("TextLabel")
		fallback.Size = UDim2.fromScale(0.9, 0.4)
		fallback.Position = UDim2.fromScale(0.05, 0.3)
		fallback.BackgroundTransparency = 1
		fallback.Font = Enum.Font.GothamBold
		fallback.Text = "NO VISUAL\nIN FILE"
		fallback.TextColor3 = Color3.fromRGB(110, 115, 122)
		fallback.TextScaled = true
		fallback.ZIndex = 4
		fallback.Parent = vpFrame
	end

	-- Right: Monster File Text
	local info = Instance.new("Frame")
	info.Name = "InfoPane"
	info.Position = UDim2.fromScale(0.41, 0.09)
	info.Size = UDim2.fromScale(0.56, 0.82)
	info.BackgroundTransparency = 1
	info.ZIndex = 3
	info.Parent = card

	local function mkTxt(name, text, font, pos, size, color, maxSz)
		local tl = Instance.new("TextLabel")
		tl.Name = name
		tl.Position = pos
		tl.Size = size
		tl.BackgroundTransparency = 1
		tl.Font = font
		tl.Text = text
		tl.TextColor3 = color
		tl.TextXAlignment = Enum.TextXAlignment.Left
		tl.TextYAlignment = Enum.TextYAlignment.Top
		tl.TextWrapped = true
		tl.TextScaled = true
		tl.ZIndex = 3
		local tc = Instance.new("UITextSizeConstraint")
		tc.MaxTextSize = maxSz
		tc.Parent = tl
		tl.Parent = info
		return tl
	end

	mkTxt("Tag", "RAC THREAT FILE", Enum.Font.GothamBold, UDim2.fromScale(0, 0.0), UDim2.fromScale(1, 0.09), C.Ui.Gold, 14)
	mkTxt("Name", tostring(entry.name or entry.id), Enum.Font.GothamBlack, UDim2.fromScale(0, 0.09), UDim2.fromScale(1, 0.19), Color3.fromRGB(242, 242, 238), 38)
	mkTxt("Role", tostring(entry.role or ""), Enum.Font.GothamMedium, UDim2.fromScale(0, 0.28), UDim2.fromScale(1, 0.09), Color3.fromRGB(190, 175, 130), 15)
	mkTxt("Bio", tostring(entry.bio or ""), Enum.Font.Gotham, UDim2.fromScale(0, 0.40), UDim2.fromScale(1, 0.58), Color3.fromRGB(220, 222, 228), 20)

	-- Gabe (Dec 22): removed the "WHAT IT DOES" hint box from each monster card; Bio fills the space.

	bioCards[entry.id] = {
		frame = card,
		cam = vpCam,
		pivotCF = pivotCF,
		dist = dist,
		baseYaw = math.rad(entry.camYaw or 15),
		pitch = math.rad(entry.camPitch or 8),
	}
end

local function buildBioDeck()
	if bioBuilt or not MonsterBios or not MonsterBios.Bios then return end
	bioBuilt = true
	local shown = {} -- rbNOSTEPH
	for _, entry in ipairs(MonsterBios.Bios) do
		if entry.showOnCard ~= false then -- rbNOSTEPH: no card for hidden entries (Stephanie)
			pcall(buildOneBioCard, entry)
			table.insert(shown, tostring(entry.name or entry.id))
		end
	end
	print(string.format("RACINTRO|cards=%d|names=%s", #shown, table.concat(shown, ", "))) -- rbNOSTEPH
end

destroyBioDeck = function()
	activeBioCard = nil
	if bioLayer and bioLayer.Parent then
		bioLayer.Visible = false
		bioLayer:Destroy()
	end
	table.clear(bioCards)
end

---------------------------------------------------------------- Remotes (bounded wait)
local remotes = ReplicatedStorage:WaitForChild("RacIntroRemotes", 15)
local startEvent = remotes and remotes:WaitForChild("Start", 10)
local seqEvent = remotes and remotes:WaitForChild("Sequence", 10)
if not (remotes and startEvent and seqEvent) then
	endRacLit("missing remotes")
	gui:Destroy()
	return
end

local menuOpen = true
local readyToStart = false
local pressed = false
local begun = false
local serverReadyEvent = false
local blackoutSignalFired = false
local clientRound = 0 -- rb57: intro round id (bumped by a Studio round reset)
local rearmClient -- rb57 forward declaration

---------------------------------------------------------------- Tour & Hide helpers
local tour = { active = T.Enabled == true, shot = nil, t0 = 0 }

local function findRigRoot()
	local f = workspace:FindFirstChild("RacIntroRig")
	return f and f:FindFirstChild("_RacIntroRig")
end
local function findLightFolder()
	local rig = findRigRoot()
	return rig and rig:FindFirstChild("_RacIntroLights")
end

local function castFloor(origin, len, extra)
	local rp = RaycastParams.new()
	rp.FilterType = Enum.RaycastFilterType.Exclude
	local exc = {}
	if player.Character then table.insert(exc, player.Character) end
	if extra then for _, e in ipairs(extra) do table.insert(exc, e) end end
	rp.FilterDescendantsInstances = exc
	local cur, rem = origin, len
	for _ = 1, 12 do
		local hit = workspace:Raycast(cur, Vector3.new(0, -rem, 0), rp)
		if not hit then return nil end
		local p = hit.Instance
		if p.CanCollide then return hit end
		table.insert(exc, p)
		rp.FilterDescendantsInstances = exc
		rem -= (hit.Position - cur).Magnitude
		if rem <= 0.1 then return nil end
		cur = hit.Position + Vector3.new(0, -0.05, 0)
	end
	return nil
end

local function castVisible(origin, dir, extra)
	local rp = RaycastParams.new()
	rp.FilterType = Enum.RaycastFilterType.Exclude
	local exc = {}
	if player.Character then table.insert(exc, player.Character) end
	if extra then for _, e in ipairs(extra) do table.insert(exc, e) end end
	rp.FilterDescendantsInstances = exc
	local cur, rem, unit = origin, dir.Magnitude, dir.Unit
	for _ = 1, 12 do
		local hit = workspace:Raycast(cur, unit * rem, rp)
		if not hit then return nil end
		local p = hit.Instance
		if p.Transparency < 0.95 then return hit end
		table.insert(exc, p)
		rp.FilterDescendantsInstances = exc
		rem -= (hit.Position - cur).Magnitude
		if rem <= 0.1 then return nil end
		cur = hit.Position + unit * 0.05
	end
	return nil
end

local function tourCamCF()
	local sh = tour.shot
	if not sh then return nil end
	local a = math.clamp((os.clock() - tour.t0) / math.max(T.ShotSeconds or 3.2, 0.5), 0, 1)
	local s = a * a * (3 - 2 * a) -- smoothstep
	return CFrame.lookAt(sh.from:Lerp(sh.to, s), sh.fromLook:Lerp(sh.toLook, s))
end

-- Hide monster models locally during the flyover ONLY (restored immediately when flyover ends)
local hide = { on = false, saved = {}, conns = {} }
local function hideInst(d)
	if not hide.on or hide.saved[d] ~= nil then return end
	if d:IsA("BasePart") or d:IsA("Decal") or d:IsA("Texture") then
		hide.saved[d] = { p = "Transparency", v = d.Transparency }
		d.Transparency = 1
	elseif d:IsA("SurfaceGui") or d:IsA("BillboardGui") or d:IsA("ParticleEmitter") or d:IsA("Beam") or d:IsA("Trail") then
		hide.saved[d] = { p = "Enabled", v = d.Enabled }
		d.Enabled = false
	end
end
local function hideModel(m)
	if not m then return end
	hideInst(m)
	for _, d in ipairs(m:GetDescendants()) do hideInst(d) end
end
local function startHide()
	if hide.on then return end
	hide.on = true
	local targets = { "Dan", "Jay", "Kyle", "RacHallwayGuy", "RacCaptive" }
	for _, name in ipairs(targets) do
		local m = workspace:FindFirstChild(name)
		if m then hideModel(m) end
	end
	local rb = workspace:FindFirstChild("RacBasement")
	if rb then
		local rm = rb:FindFirstChild("RatMan")
		if rm then hideModel(rm) end
	end
	for _, ch in ipairs(workspace:GetChildren()) do
		if string.sub(ch.Name, 1, 6) == "Intern" then hideModel(ch) end
	end
	table.insert(hide.conns, workspace.ChildAdded:Connect(function(ch)
		if not hide.on then return end
		if ch.Name == "Dan" or ch.Name == "Jay" or ch.Name == "Kyle"
			or ch.Name == "RacHallwayGuy" or ch.Name == "RacCaptive"
			or string.sub(ch.Name, 1, 6) == "Intern" then
			task.defer(hideModel, ch)
		end
	end))
end
local function stopHide()
	if not hide.on then return end
	hide.on = false
	for _, c in ipairs(hide.conns) do c:Disconnect() end
	table.clear(hide.conns)
	for d, s in pairs(hide.saved) do
		if d.Parent then pcall(function() d[s.p] = s.v end) end
	end
	table.clear(hide.saved)
end

local function checkSpot(pos, lookAt)
	local hit = castFloor(pos, T.MaxFloorBelow or 24)
	if not hit then return false end
	local ahead = castVisible(pos, (lookAt - pos).Unit * 6)
	if ahead and ahead.Instance.CanCollide and (ahead.Position - pos).Magnitude < 2 then
		return false
	end
	return true
end

-- rb54: try small nudges of both camera points so a rejected shot can still play
function nudgeShot(sh)
	local dir = (sh.fromLook - sh.from)
	dir = dir.Magnitude > 0.01 and dir.Unit or Vector3.zAxis
	local side = Vector3.new(-dir.Z, 0, dir.X)
	local tries = {
		{ Vector3.new(0, 1.5, 0), "up 1.5" },
		{ Vector3.new(0, 3, 0), "up 3" },
		{ -dir * 2, "back 2" },
		{ -dir * 4, "back 4" },
		{ side * 2, "side +2" },
		{ -side * 2, "side -2" },
		{ Vector3.new(0, -1.5, 0), "down 1.5" },
	}
	for _, t in ipairs(tries) do
		local off = t[1]
		if checkSpot(sh.from + off, sh.fromLook) and checkSpot(sh.to + off, sh.toLook) then
			local c = table.clone(sh)
			c.from, c.to = sh.from + off, sh.to + off
			return c, "nudged " .. t[2]
		end
	end
	return sh, "kept as authored (no nudge passed)"
end

local function fadeShade(target, t)
	local tw = TweenService:Create(tourShade, TweenInfo.new(t, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut), { BackgroundTransparency = target })
	tw:Play()
	return tw
end

local function showBioCard(entry)
	if not (menuOpen and tour.active and bioLayer and bioLayer.Parent) then return end
	local cardInfo = bioCards[entry.id]
	if not cardInfo or not cardInfo.frame.Parent then return end

	local fadeIn = (MonsterBios and MonsterBios.FadeIn) or 0.35
	local fadeOut = (MonsterBios and MonsterBios.FadeOut) or 0.35
	local holdSec = entry.duration or (MonsterBios and MonsterBios.DefaultDuration) or 3.5

	-- Prepare card behind black TourShade
	for _, ci in pairs(bioCards) do
		if ci.frame.Parent then ci.frame.Visible = false end
	end
	cardInfo.frame.Visible = true
	bioLayer.Visible = true
	activeBioCard = cardInfo
	caption.Text = ""
	caption.TextTransparency = 1

	-- Smooth fade in to the bio card
	fadeShade(1, fadeIn)
	local endT = os.clock() + holdSec
	while os.clock() < endT and menuOpen and tour.active do
		task.wait(0.05)
	end

	-- Smooth fade out to black before the next flyover shot
	if menuOpen and tour.active then
		fadeShade(0, fadeOut)
		task.wait(fadeOut)
	end
	if cardInfo.frame.Parent then cardInfo.frame.Visible = false end
	if bioLayer and bioLayer.Parent then bioLayer.Visible = false end
	activeBioCard = nil
end

---------------------------------------------------------------- rb47: intro-only fixture lights under the real ceiling panels
-- Gabe (6:24 PM Dec 21): the lit intro should look like light coming out of the lights, not the sun.
-- Client-only parts + lights in Workspace.<FolderName>. Each light carries the RacIntroLight attribute, so
-- lightOne() (which tracks every Light for the lit intro) skips them and never counts them as pre-boom disables.
local FL = C.FixtureLights or {}
local function panelKind(inst)
	local cur = inst
	while cur and cur ~= workspace do
		local n = string.lower(cur.Name)
		if string.find(n, "rectangle_lights", 1, true) or string.find(n, "circle_lights", 1, true) then
			return "panel"
		end
		cur = cur.Parent
	end
	if inst.Parent and inst.Parent.Name == "_Lights" and string.sub(inst.Name, 1, 10) == "PointLight" then
		local y = inst.CFrame.Position.Y
		if y >= 14 and y <= 22 then return "highbay" end
	end
	return nil
end

local function makeFixturePart(pos)
	local part = Instance.new("Part")
	part.Name = "RacIntroFixtureLight"
	part.Size = Vector3.new(0.4, 0.2, 0.4)
	part.CFrame = CFrame.new(pos)
	part.Anchored = true
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.CastShadow = false
	part.Transparency = 1
	part:SetAttribute(LIGHT_TAG, true)
	return part
end

local function addFixtureLight(light, base)
	light.Name = "RacIntroFixtureLight"
	light.Color = FL.Color or Color3.fromRGB(255, 244, 226)
	light.Shadows = FL.Shadows == true
	light.Enabled = true
	light:SetAttribute(LIGHT_TAG, true)
	table.insert(FIXTURE.lights, light)
	FIXTURE.base[light] = base
end

setFixtureLevel = function(level)
	local k = math.max(level, 0)
	local on = level > 0.15
	for _, l in ipairs(FIXTURE.lights) do
		if l.Parent then
			local b = FIXTURE.base[l] * k
			if math.abs(l.Brightness - b) > 1e-3 then l.Brightness = b end
			if l.Enabled ~= on then l.Enabled = on end
		end
	end
end

destroyFixtureLights = function()
	if FIXTURE.folder then
		pcall(function() FIXTURE.folder:Destroy() end)
	end
	local stray = workspace:FindFirstChild(FL.FolderName or "RacIntroFixtureLights")
	if stray then pcall(function() stray:Destroy() end) end
	FIXTURE.folder = nil
end

local function buildFixtureLights()
	if FIXTURE.built or FL.Enabled == false or RAC.ended then return end
	FIXTURE.built = true
	local t0 = os.clock()
	local tour = workspace:FindFirstChild("RAC_Tour")
	if not tour then return end
	local cands = {}
	for _, d in ipairs(tour:GetDescendants()) do
		if d:IsA("BasePart") then
			local kind = panelKind(d)
			if kind then
				local wp = d.CFrame.Position
				table.insert(cands, { pos = wp, kind = kind, bottom = wp.Y - d.Size.Y / 2 })
			end
		end
	end
	local folder = Instance.new("Folder")
	folder.Name = FL.FolderName or "RacIntroFixtureLights"
	FIXTURE.folder = folder
	local chosen = {}
	local maxTotal = FL.MaxTotal or 76
	local spacing = FL.MinSpacing or 7
	local function farEnough(pos)
		for _, q in ipairs(chosen) do
			if math.abs(pos.Y - q.Y) <= 4 and (Vector3.new(pos.X, 0, pos.Z) - Vector3.new(q.X, 0, q.Z)).Magnitude < spacing then
				return false
			end
		end
		return true
	end
	local nPanel, nBay = 0, 0
	for _, sh in ipairs(T.Shots or {}) do
		if #chosen >= maxTotal then break end
		local anchor = (sh.from + sh.to) / 2
		local basement = anchor.Y < -3
		local upper = anchor.Y > 14
		if not basement then
			local near = {}
			for _, c in ipairs(cands) do
				local y = c.pos.Y
				local bandOk = upper and (y > 14 and y < 26) or (not upper and y > 3.5 and y < 11.5)
				if bandOk then
					local d = (Vector3.new(c.pos.X, 0, c.pos.Z) - Vector3.new(anchor.X, 0, anchor.Z)).Magnitude
					if d <= (FL.ShotRadius or 48) then table.insert(near, { d = d, c = c }) end
				end
			end
			table.sort(near, function(a, b) return a.d < b.d end)
			local n = 0
			for _, e in ipairs(near) do
				if n >= (FL.PerShot or 7) or #chosen >= maxTotal then break end
				local c = e.c
				if farEnough(c.pos) then
					table.insert(chosen, c.pos)
					n += 1
					if c.kind == "panel" then
						local part = makeFixturePart(Vector3.new(c.pos.X, c.bottom - (FL.PanelDrop or 0.35), c.pos.Z))
						local s = Instance.new("SurfaceLight")
						local cfg = FL.Panel or {}
						s.Face = Enum.NormalId.Bottom
						s.Angle = cfg.Angle or 115
						s.Range = cfg.Range or 17
						s.Brightness = cfg.Brightness or 1.8
						addFixtureLight(s, s.Brightness)
						s.Parent = part
						part.Parent = folder
						nPanel += 1
					else
						local part = makeFixturePart(c.pos - Vector3.new(0, 0.6, 0))
						local cfg = FL.HighBay or {}
						local pl = Instance.new("PointLight")
						pl.Range = cfg.Range or 32
						pl.Brightness = cfg.Brightness or 2.2
						addFixtureLight(pl, pl.Brightness)
						pl.Parent = part
						part.Parent = folder
						nBay += 1
					end
				end
			end
		end
	end
	local nBase = 0
	local bcfg = FL.Basement or {}
	for _, pos in ipairs(FL.BasementFills or {}) do
		if #FIXTURE.lights >= maxTotal + 4 then break end
		local part = makeFixturePart(pos)
		local pl = Instance.new("PointLight")
		pl.Range = bcfg.Range or 16
		pl.Brightness = bcfg.Brightness or 0.9
		addFixtureLight(pl, pl.Brightness)
		pl.Parent = part
		part.Parent = folder
		nBase += 1
	end
	folder.Parent = workspace
	setFixtureLevel(RAC.level)
	print(string.format("INTRO|FIXTURELIGHTS|n=%d|panels=%d|highbays=%d|basement=%d|candidates=%d|build_ms=%d",
		#FIXTURE.lights, nPanel, nBay, nBase, #cands, math.floor((os.clock() - t0) * 1000)))
end

---------------------------------------------------------------- rb53: start-menu hook (worker 3's RacGameMode)
-- Hooked when the server says so (RacIntroRemotes.StartMenuHook), when JayModules.RacGameMode exists, or when a
-- handshake attribute (RacMode / RacDuo / RacStartPressed) is present. Otherwise the old START flow is unchanged.
local biosEvent = remotes and remotes:FindFirstChild("BiosDone")
local function menuHooked()
	if remotes and remotes:GetAttribute("StartMenuHook") == true then return true end
	local mods = ReplicatedStorage:FindFirstChild("JayModules")
	if mods and mods:FindFirstChild("RacGameMode") then return true end
	for _, a in ipairs({ "RacMode", "RacDuo", "RacStartPressed" }) do
		if ReplicatedStorage:GetAttribute(a) ~= nil then return true end
	end
	return false
end

local biosReported = false
function onBiosSequenceDone()
	if biosReported then return end
	biosReported = true
	print("INTRO|BIOSDONE|client|flyover + monster bios finished")
	task.spawn(function()
		local ev = biosEvent or (remotes and remotes:WaitForChild("BiosDone", 20))
		if ev then pcall(function() ev:FireServer(clientRound) end) end
	end)
end

-- After the bios: keep the lit RAC on screen with a slow drift on the last shot until Play (RacStartPressed)
-- starts the sequence. Players stay parked and shielded on the server; the camera stays scriptable.
local holdCF = nil
function holdAfterBios(lastShot)
	if not (menuOpen and tour.active) then return end
	tour.shot = nil
	tour.holding = true
	stopHide()
	if destroyBioDeck then destroyBioDeck() end
	caption.TextTransparency = 1
	for _, n in ipairs({ "Title", "Subtitle", "GoldLine", "Start", "Status", "BarBg" }) do
		local o = overlay:FindFirstChild(n)
		if o then o.Visible = false end
	end
	if lastShot then
		holdCF = CFrame.lookAt(lastShot.to, lastShot.toLook)
	end
	fadeShade(1, 0.8)
	print(string.format("INTRO|HOLD|client|lit hold after bios|hooked=%s|RacStartPressed=%s",
		tostring(menuHooked()), tostring(ReplicatedStorage:GetAttribute("RacStartPressed"))))
end

local function runTour()
	if not tour.active then
		fadeShade(0.35, 1)
		onBiosSequenceDone()
		return
	end
	-- 1. Wait for game loaded + RAC_Tour + server map ready BEFORE starting flyover (eliminates lag!)
	local s = os.clock()
	while not game:IsLoaded() and os.clock() - s < C.ClientLoadedTimeout do task.wait(0.1) end
	while not workspace:FindFirstChild("RAC_Tour") and os.clock() - s < C.ClientLoadedTimeout do task.wait(0.15) end
	local w = os.clock()
	while remotes:GetAttribute("Ready") ~= true and not serverReadyEvent
		and os.clock() - w < C.ClientServerReadyTimeout and menuOpen and tour.active do
		task.wait(0.15)
	end
	if not (menuOpen and tour.active) then
		if not begun then onBiosSequenceDone() end
		return
	end

	-- 2. ONE full Workspace scan to light all real RAC lights + neon up front (zero rescans during motion!)
	racScan(workspace)
	applyRacLighting()
	local litOn = 0
	for i = 1, RAC.nLights do
		local l = RAC.lightList[i]
		if l and l.Parent and l.Enabled then litOn += 1 end
	end
	print(string.format("INTRO|LIT|on=%d|brightness=%.2f|exposure=%.2f|glows=%d", litOn, Lighting.Brightness, Lighting.ExposureCompensation, RAC.nGlows))
	-- rb47: intro-only fixture lights under the ceiling panels, built once before the first shot
	local fxOk, fxErr = pcall(buildFixtureLights)
	if not fxOk then
		warn("INTRO|FIXTURELIGHTS|error|" .. tostring(fxErr))
		pcall(destroyFixtureLights)
	end

	-- 3. Pre-build ALL monster bio cards + ViewportFrame clones BEFORE hiding monsters and BEFORE flyover starts!
	buildBioDeck()

	-- 4. Hide live monsters locally during flyover shots
	startHide()

	-- 5. Validate shots ONCE up front (zero raycasts during camera motion!)
	local valid = {}
	for _, sh in ipairs(T.Shots or {}) do
		if checkSpot(sh.from, sh.fromLook) and checkSpot(sh.to, sh.toLook) then
			table.insert(valid, sh)
		else
			-- rb54: a shot that fails the floor/clearance check is nudged (up, back, sideways) instead of dropped,
			-- so its paired bio card still shows. If no nudge passes, keep the shot as authored.
			local fixed, how = nudgeShot(sh)
			table.insert(valid, fixed)
			print(string.format("INTRO|BIOS|shot kept|%s|%s", tostring(sh.name), how))
		end
	end
	if #valid == 0 then
		tour.active = false
		fadeShade(0.35, 1)
		onBiosSequenceDone()
		return
	end

	-- 6. Alternating loop: shot -> quick fade -> bio card (~3.5 s) -> quick fade -> next shot
	local fadeIn = T.FadeIn or 0.4
	local fadeOut = T.FadeOut or 0.35
	local shotSec = T.ShotSeconds or 3.2
	local passes = 0
	while menuOpen and tour.active do
		tour.passT0 = tour.passT0 or os.clock() -- rb54
		for _, sh in ipairs(valid) do
			if not (menuOpen and tour.active) then break end
			tour.shot = sh
			tour.t0 = os.clock()
			print(string.format("INTRO|BIOS|shot|%s|t=%.1f", tostring(sh.name), os.clock() - (tour.passT0 or os.clock()))) -- rb54
			caption.Text = sh.caption or sh.name
			fadeShade(1, fadeIn)
			TweenService:Create(caption, TweenInfo.new(0.45), { TextTransparency = 0 }):Play()
			local endT = tour.t0 + math.max((sh.seconds or shotSec) - fadeOut, 0.5) -- rb54: optional per-shot seconds
			while os.clock() < endT and menuOpen and tour.active do
				task.wait(0.05)
			end
			if menuOpen and tour.active then
				TweenService:Create(caption, TweenInfo.new(fadeOut), { TextTransparency = 1 }):Play()
				fadeShade(0, fadeOut)
				task.wait(fadeOut)
			end
			tour.shot = nil

			-- Show paired monster bio card if this shot has one
			if menuOpen and tour.active and MonsterBios and MonsterBios.ByShot then
				local bioEntry = MonsterBios.ByShot[sh.name]
				if bioEntry and bioEntry.showOnCard == false then bioEntry = nil end -- rbNOSTEPH
				if bioEntry then
					print(string.format("INTRO|BIOS|card|%s|after %s", tostring(bioEntry.name or bioEntry.id), tostring(sh.name))) -- rb54
					showBioCard(bioEntry)
				end
			end
		end
		passes += 1
		if passes == 1 then
			tour.finished = true
			onBiosSequenceDone()
		end
		if menuHooked() then
			holdAfterBios(valid[#valid])
			return
		end
	end
end

local function stopTour()
	tour.active = false
	tour.shot = nil
	stopHide()
	destroyBioDeck()
end

---------------------------------------------------------------- Mouse + Camera while menu is up
local savedFov = workspace.CurrentCamera and workspace.CurrentCamera.FieldOfView or 70
local savedMouse = UserInputService.MouseIconEnabled
local savedBehavior = UserInputService.MouseBehavior
local hiddenGuis = {}
for _, g in ipairs({ Enum.CoreGuiType.Backpack, Enum.CoreGuiType.PlayerList, Enum.CoreGuiType.EmotesMenu, Enum.CoreGuiType.Health }) do
	local ok, on = pcall(StarterGui.GetCoreGuiEnabled, StarterGui, g)
	if ok and on then
		hiddenGuis[g] = true
		pcall(StarterGui.SetCoreGuiEnabled, StarterGui, g, false)
	end
end

local frontViewCF = CFrame.lookAt(
	Vector3.new(C.FrontSpawn.X, 6, C.FrontSpawn.Z),
	Vector3.new(C.FrontLookAt.X, 5, C.FrontLookAt.Z)
)

local bioSpinStart = os.clock()
local function menuCameraStep()
	if not menuOpen then return end
	UserInputService.MouseBehavior = Enum.MouseBehavior.Default
	UserInputService.MouseIconEnabled = true
	local cam = workspace.CurrentCamera
	if cam then
		local cf = tourCamCF()
		if not cf and tour.holding and holdCF then
			local sway = math.sin(os.clock() * 0.12) * 1.2
			cf = holdCF * CFrame.new(sway, math.sin(os.clock() * 0.09) * 0.3, 0)
		end
		cam.CameraType = Enum.CameraType.Scriptable
		cam.CFrame = cf or frontViewCF
		cam.FieldOfView = cf and (T.Fov or 62) or savedFov
	end
	-- Gentle turntable sway on the currently visible bio card ViewportFrame camera
	local cardInfo = activeBioCard
	if cardInfo and cardInfo.cam and cardInfo.cam.Parent then
		local sway = math.sin((os.clock() - bioSpinStart) * 0.7) * math.rad(14)
		local yaw = cardInfo.baseYaw + sway
		local offset = CFrame.Angles(0, yaw, 0) * CFrame.Angles(-cardInfo.pitch, 0, 0) * Vector3.new(0, 0, -cardInfo.dist)
		cardInfo.cam.CFrame = CFrame.lookAt(cardInfo.pivotCF.Position + offset, cardInfo.pivotCF.Position)
	end
end
local function bindMenuCamera()
	pcall(function() RunService:UnbindFromRenderStep("RacIntroMenu") end)
	RunService:BindToRenderStep("RacIntroMenu", Enum.RenderPriority.Camera.Value + 1, menuCameraStep)
end
bindMenuCamera()

task.spawn(runTour)


---------------------------------------------------------------- rb57: Studio Hardcore round reset -> replay the lit intro + bios
local lastRearmSeq = nil
rearmClient = function(newRound, seq, source)
	newRound = tonumber(newRound) or (clientRound + 1)
	if newRound <= clientRound then return end -- same reset seen twice (remote + attribute), or stale
	clientRound = newRound
	lastRearmSeq = seq
	flickerGen += 1

	-- lighting: back to the lit intro state
	for _, c in ipairs(RAC.conns) do c:Disconnect() end
	table.clear(RAC.conns)
	RAC.ended = false
	RAC.started = true
	RAC.level = 1
	RAC.prevLevel = 1
	RAC.litApplied = false -- rb56: the re-arm's own switch to the lit preset is not drift
	table.clear(lightingDrifts)
	lightingDriftCount = 0
	preboomLightDisables = 0
	for i = 1, RAC.nLights do
		local l = RAC.lightList[i]
		if l and l.Parent then
			RAC.lights[l] = RAC.lights[l] or l.Brightness
			applyLight(l)
		end
	end
	for i = 1, RAC.nGlows do
		local p = RAC.glowList[i]
		if p and p.Parent then applyGlow(p) end
	end
	capturePostFx()
	table.insert(RAC.conns, Lighting.ChildAdded:Connect(function()
		if not RAC.ended then capturePostFx() end
	end))
	table.insert(RAC.conns, workspace.DescendantAdded:Connect(function(dsc)
		if RAC.ended then return end
		if dsc:IsA("Light") or dsc:IsA("BasePart") then
			task.defer(lightOne, dsc)
		end
	end))
	table.insert(RAC.conns, player:GetAttributeChangedSignal("RacIntroDone"):Connect(function()
		if player:GetAttribute("RacIntroDone") and clientRound == newRound then
			endRacLit("server RacIntroDone")
		end
	end))
	player:SetAttribute("RacIntroLit", true)
	pcall(function() RunService:UnbindFromRenderStep("RacIntroRacLit") end)
	RunService:BindToRenderStep("RacIntroRacLit", Enum.RenderPriority.Last.Value + 1, applyRacLighting)
	racScan(workspace)
	applyRacLighting()
	FIXTURE.built = false
	table.clear(FIXTURE.lights)
	table.clear(FIXTURE.base)
	local fxOk, fxErr = pcall(buildFixtureLights)
	if not fxOk then
		warn("INTRO|FIXTURELIGHTS|error|" .. tostring(fxErr))
		pcall(destroyFixtureLights)
	end

	-- UI + camera: menu flyover again
	begun = false
	pressed = false
	blackoutSignalFired = false
	menuOpen = true
	tour.active = T.Enabled == true
	tour.shot = nil
	tour.holding = false
	tour.finished = false
	biosReported = false
	if not (bioLayer and bioLayer.Parent) then
		bioLayer = Instance.new("Frame")
		bioLayer.Name = "BioLayer"
		bioLayer.Size = UDim2.fromScale(1, 1)
		bioLayer.BackgroundColor3 = Color3.fromRGB(6, 7, 9)
		bioLayer.BackgroundTransparency = 0.08
		bioLayer.BorderSizePixel = 0
		bioLayer.Visible = false
		bioLayer.ZIndex = 2
		bioLayer.Parent = gui
	end
	bioBuilt = false
	if gui and gui.Parent then gui.Enabled = true end
	overlay.Visible = true
	tourShade.Visible = true
	tourShade.BackgroundTransparency = 0
	for _, n in ipairs({ "Title", "Subtitle", "GoldLine" }) do
		local o = overlay:FindFirstChild(n)
		if o then o.Visible = true end
	end
	for g in pairs(hiddenGuis) do pcall(StarterGui.SetCoreGuiEnabled, StarterGui, g, false) end
	bindMenuCamera()
	print(string.format("INTRO|ROUNDRESET|client|round=%d|seq=%s|source=%s|lit intro + bios replaying|fixtures=%d",
		clientRound, tostring(seq), tostring(source), #FIXTURE.lights))
	task.spawn(runTour)
end

remotes:GetAttributeChangedSignal("IntroRound"):Connect(function()
	local r = remotes:GetAttribute("IntroRound")
	if type(r) == "number" and r > clientRound and rearmClient then rearmClient(r, nil, "attribute") end
end)

-- rb53: with the start-menu hook the old START button / loading text never show (worker 3's menu replaces them)
task.spawn(function()
	while true do
		if menuOpen and not begun and menuHooked() then
			for _, n in ipairs({ "Start", "Status", "BarBg" }) do
				local o = overlay:FindFirstChild(n)
				if o and o.Visible then o.Visible = false end
			end
		end
		task.wait(0.25)
	end
end)

-- rb53: late joiner after the boom: no intro UI at all
if SKIP_LATE or ReplicatedStorage:GetAttribute("RacGameStarted") == true then
	menuOpen = false
	tour.active = false
	gui.Enabled = false
	if not RAC.ended then endRacLit("late join after RacGameStarted") end
	pcall(function() RunService:UnbindFromRenderStep("RacIntroMenu") end)
	for g in pairs(hiddenGuis) do pcall(StarterGui.SetCoreGuiEnabled, StarterGui, g, true) end
end

---------------------------------------------------------------- Sounds
local soundFolder = Instance.new("Folder")
soundFolder.Name = "RacIntroSounds"
soundFolder.Parent = playerGui
local sounds = {}
for name, def in pairs(C.Sounds) do
	local s = Instance.new("Sound")
	s.Name = name
	s.SoundId = "rbxassetid://" .. tostring(def.Id)
	s.Volume = def.Volume or 1
	s.PlaybackSpeed = def.Speed or 1
	s.Looped = def.Looped == true
	s.Parent = soundFolder
	sounds[name] = s
end

---------------------------------------------------------------- Loading (bounded waits, zero prints)
local function overTime() return since() > C.ClientMaxWait end
local function serverReady() return remotes:GetAttribute("Ready") == true or serverReadyEvent end

local function waitFor(cond, timeout, tick)
	local s = os.clock()
	while not cond() and os.clock() - s < timeout and not overTime() do
		if tick then tick() end
		task.wait(0.1)
	end
	return cond()
end

local function loadAll()
	setStatus("Loading world...", 0.08)
	waitFor(function() return game:IsLoaded() end, C.ClientLoadedTimeout)

	setStatus("Building the RAC...", 0.25)
	waitFor(serverReady, C.ClientServerReadyTimeout, function()
		local st = remotes:GetAttribute("Status")
		local p = remotes:GetAttribute("Progress")
		if type(st) == "string" and st ~= "" then
			setStatus(st .. "...", 0.2 + 0.45 * (tonumber(p) or 0))
		end
	end)

	setStatus("Spawning...", 0.72)
	local char = player.Character
	waitFor(function()
		char = player.Character
		return char and char:FindFirstChild("HumanoidRootPart") and char:FindFirstChildOfClass("Humanoid")
	end, C.ClientCharacterTimeout)

	if workspace.StreamingEnabled then
		setStatus("Streaming front lobby...", 0.80)
		local done = false
		task.spawn(function()
			pcall(function() player:RequestStreamAroundAsync(Vector3.new(C.FrontSpawn.X, 4, C.FrontSpawn.Z)) end)
			done = true
		end)
		waitFor(function() return done end, C.ClientStreamTimeout)
	end

	setStatus("Preloading audio...", 0.90)
	local list = {}
	for _, s in pairs(sounds) do table.insert(list, s) end
	local preDone = false
	task.spawn(function()
		pcall(function() ContentProvider:PreloadAsync(list) end)
		preDone = true
	end)
	waitFor(function() return preDone end, C.ClientPreloadTimeout)
end

local function enableStart()
	readyToStart = true
	setStatus("Ready", 1)
	barBg.Visible = false
	button.Text = "START"
	button.BackgroundColor3 = C.Ui.Green
	button.BackgroundTransparency = 0
	button.TextColor3 = Color3.new(1, 1, 1)
	stroke.Color = C.Ui.Gold
	stroke.Thickness = 2
	hint.Text = "Click START or press Enter / Space"
end

---------------------------------------------------------------- Audio & FX helpers
local function soundGood(name)
	local s = sounds[name]
	return s and (s.IsLoaded or s.TimeLength > 0)
end

local function play(name, fallback)
	local s = sounds[name]
	if fallback and not soundGood(name) then s = sounds[fallback] end
	if s then pcall(function() s.TimePosition = 0; s:Play() end) end
end

local function shake(seconds, strength)
	local start = os.clock()
	local conn
	conn = RunService.RenderStepped:Connect(function()
		local elapsed = os.clock() - start
		if elapsed >= seconds then conn:Disconnect() return end
		local cam = workspace.CurrentCamera
		if not cam then return end
		local k = (1 - elapsed / seconds) ^ 2 * strength
		cam.CFrame = cam.CFrame * CFrame.Angles(
			(math.random() - 0.5) * 0.03 * k,
			(math.random() - 0.5) * 0.03 * k,
			(math.random() - 0.5) * 0.04 * k
		)
	end)
end

destroyAllIntroLights = function()
	local f = findLightFolder()
	if f then pcall(function() f:Destroy() end) end
	local rig = findRigRoot()
	if rig and #rig:GetChildren() == 0 then pcall(function() rig:Destroy() end) end
end

local function waitUntil(serverT)
	while workspace:GetServerTimeNow() < serverT do
		RunService.RenderStepped:Wait()
	end
end

local function triggerBlackoutAudioAndFx()
	if sounds.Hum then sounds.Hum:Stop() end
	if sounds.HumLow then sounds.HumLow:Stop() end
	play("Slam")
	play("Boom", "FallbackBoom")
	play("MetalBoom")
	task.delay(0.05, function() play("PowerDown") end)
	curtain.BackgroundTransparency = 0
	task.delay(0.15, function()
		if curtain and curtain.Parent then curtain.BackgroundTransparency = 1 end
	end)
	shake(0.7, 1)
end

local function fireBlackoutOnce(why)
	if RAC.ended then return end
	endRacLit(why)
	triggerBlackoutAudioAndFx()
end

---------------------------------------------------------------- Sequence after START
local function runSequence(t0, _info)
	local myRound = clientRound
	begun = true
	menuOpen = false
	stopTour()
	pcall(function() RunService:UnbindFromRenderStep("RacIntroMenu") end)

	local cam = workspace.CurrentCamera
	cam.CameraType = Enum.CameraType.Custom
	cam.FieldOfView = savedFov
	local h = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if h then cam.CameraSubject = h end
	UserInputService.MouseBehavior = savedBehavior
	UserInputService.MouseIconEnabled = savedMouse
	for g in pairs(hiddenGuis) do pcall(StarterGui.SetCoreGuiEnabled, StarterGui, g, true) end

	-- Fade out the START overlay, leaving the player standing in the lit front lobby
	waitUntil(t0 + C.LeadIn)
	if myRound ~= clientRound then return end
	overlay.Visible = false
	tourShade.Visible = false
	if soundGood("Hum") then sounds.Hum:Play() end
	if soundGood("HumLow") then sounds.HumLow:Play() end

	-- Flicker phase
	local flickT = t0 + C.LeadIn + C.LitSeconds
	waitUntil(flickT)
	if myRound ~= clientRound then return end
	local myGen = flickerGen
	play("Crackle", "FallbackCrackle")
	for i, f in ipairs(C.Flicker) do
		if RAC.ended or flickerGen ~= myGen then break end
		waitUntil(flickT + f[1])
		if RAC.ended or flickerGen ~= myGen then break end
		setRacLevel(f[3])
		local restoreLevel = (i == #C.Flicker) and 0.6 or 1
		task.delay(f[2], function()
			if not RAC.ended and flickerGen == myGen then
				setRacLevel(restoreLevel)
			end
		end)
		if i == 3 then play("Crackle", "FallbackCrackle") end
	end

	-- Wait for the single server blackout signal (with tight fallback if network lags > 0.35s past boom)
	local boomTarget = flickT + C.FlickerSeconds
	waitUntil(boomTarget)
	if myRound ~= clientRound then return end
	local waitStart = os.clock()
	while not RAC.ended and not blackoutSignalFired and os.clock() - waitStart < 0.35 do
		RunService.RenderStepped:Wait()
	end
	if not RAC.ended and myRound == clientRound then
		fireBlackoutOnce("client-timer-fallback")
	end

	waitUntil(boomTarget + C.AfterBoomSeconds)
	task.delay(10, function()
		if myRound ~= clientRound then return end -- rb57: keep the intro UI for a re-armed round
		destroyAllIntroLights()
		if soundFolder and soundFolder.Parent then soundFolder:Destroy() end
		if gui and gui.Parent then gui.Enabled = false end -- rb57: disable instead of destroy so a round reset can reuse it
	end)
end

---------------------------------------------------------------- START input
local function pressStart()
	if menuHooked() then return end -- rb53: only the host's Play in the start menu (RacStartPressed) starts the game
	if not menuOpen or not readyToStart or pressed then return end
	pressed = true
	button.Text = "STARTING..."
	button.BackgroundColor3 = Color3.fromRGB(0, 58, 40)
	hint.Text = ""
	startEvent:FireServer()
end

button.Activated:Connect(pressStart)
button.MouseButton1Click:Connect(pressStart)
button.MouseEnter:Connect(function()
	if readyToStart and not pressed then button.BackgroundColor3 = Color3.fromRGB(0, 108, 75) end
end)
button.MouseLeave:Connect(function()
	if readyToStart and not pressed then button.BackgroundColor3 = C.Ui.Green end
end)
UserInputService.InputBegan:Connect(function(input, processed)
	if not menuOpen or not readyToStart or pressed then return end
	local k = input.KeyCode
	if k == Enum.KeyCode.Return or k == Enum.KeyCode.KeypadEnter or k == Enum.KeyCode.Space
		or k == Enum.KeyCode.ButtonA or k == Enum.KeyCode.ButtonStart then
		pressStart()
	elseif input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
		if not processed then pressStart() end
	end
end)

-- Single-signal blackout listener (both RemoteEvent and RacGameStarted attribute fire on the exact same server frame)
ReplicatedStorage:GetAttributeChangedSignal("RacGameStarted"):Connect(function()
	if ReplicatedStorage:GetAttribute("RacGameStarted") == true then
		blackoutSignalFired = true
		fireBlackoutOnce("RacGameStarted")
	end
end)

seqEvent.OnClientEvent:Connect(function(kind, a, b)
	if kind == "ready" then
		serverReadyEvent = true
	elseif kind == "blackout" then
		blackoutSignalFired = true
		fireBlackoutOnce("server-blackout-event")
	elseif kind == "rearm" then
		if rearmClient then rearmClient(a, b, "remote") end
	elseif kind == "begin" then
		if begun then return end
		local ok, err = pcall(runSequence, a, b)
		if not ok then
			warn("INTRO|CLIENT|sequence error: " .. tostring(err))
			menuOpen = false
			stopTour()
			fireBlackoutOnce("sequence-error")
			pcall(function() RunService:UnbindFromRenderStep("RacIntroMenu") end)
			if gui and gui.Parent then gui.Enabled = false end
			local cam = workspace.CurrentCamera
			if cam then
				cam.CameraType = Enum.CameraType.Custom
				cam.FieldOfView = savedFov
				local h = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
				if h then cam.CameraSubject = h end
			end
		end
	elseif kind == "rejected" then
		pressed = false
		button.Text = "START"
		setStatus(tostring(a), progressShown)
	end
end)

task.spawn(function()
	local ok, err = pcall(loadAll)
	if not ok then warn("INTRO|CLIENT|loading error (START unlocked anyway): " .. tostring(err)) end
	enableStart()
end)

-- Off: rbMENSBOX4 only printed. The near scan walked every workspace part every 10 seconds
-- for the first minute and hitched play. Nothing in the game reads those lines.
if true then
	return
end

-- rbMENSBOX4: read-only region + player-overlap log for the men's VB locker room. Prints only; creates, moves and destroys nothing.
-- Region: every BasePart (incl. MeshParts) and every Model/Tool/Accessory bounding box with largest side 1.5..12 whose
-- centre is inside X -22.76..-11.48, Y 0..10, Z 4..33. Any material, transparent included. No print cap; sorted by
-- smallest side, descending. Scans Workspace, players' characters and Backpacks, and workspace.CurrentCamera.
-- Format: RACMENSREGION|C|t=<n>|kind=Part/Model|path|class|size|pos|material|rgb|transp
-- Near: for each player, HRP position and every BasePart (workspace incl. camera, characters, backpacks) whose world AABB
-- overlaps a 4-stud radius around the HRP, by iterating descendants (CanQuery=false parts included). own=1 = the player's
-- own character or a tool/accessory held by it.
-- Format: RACMENSREGION|C|HRP|player|pos   and   RACMENSREGION|C|NEAR|path|class|size|pos|material|rgb|transp|canQuery|canCollide|own=0/1|player
task.spawn(function()
	local PlayersSvc = game:GetService("Players")
	local SIDE = "C"
	local function inRegion(p)
		return p.X >= -22.76 and p.X <= -11.48 and p.Y >= 0 and p.Y <= 10 and p.Z >= 4 and p.Z <= 33
	end
	local function rgbOf(c)
		return string.format("%d,%d,%d", math.floor(c.R * 255 + 0.5), math.floor(c.G * 255 + 0.5), math.floor(c.B * 255 + 0.5))
	end
	local function matOf(d)
		return (tostring(d.Material):gsub("Enum.Material.", ""))
	end
	local function roots()
		local r = { workspace }
		for _, plr in ipairs(PlayersSvc:GetPlayers()) do
			if plr.Character then table.insert(r, plr.Character) end
			local bp = plr:FindFirstChildOfClass("Backpack")
			if bp then table.insert(r, bp) end
		end
		local cam = workspace.CurrentCamera
		if cam then table.insert(r, cam) end
		return r
	end
	local function allInstances()
		local seen, out = {}, {}
		for _, root in ipairs(roots()) do
			if root ~= workspace and not seen[root] then
				seen[root] = true
				table.insert(out, root)
			end
			for _, d in ipairs(root:GetDescendants()) do
				if not seen[d] then
					seen[d] = true
					table.insert(out, d)
				end
			end
		end
		return out
	end
	local function scan(t)
		local rows = {}
		for _, d in ipairs(allInstances()) do
			if d:IsA("BasePart") then
				local s = d.Size
				local mx = math.max(s.X, s.Y, s.Z)
				if mx >= 1.5 and mx <= 12 and inRegion(d.Position) then
					table.insert(rows, { min = math.min(s.X, s.Y, s.Z), kind = "Part", inst = d, s = s, p = d.Position,
						mat = matOf(d), rgb = rgbOf(d.Color), tr = d.Transparency })
				end
			end
			if d:IsA("Model") then
				local okB, cf, s = pcall(function()
					local c, sz = d:GetBoundingBox()
					return c, sz
				end)
				if okB and cf and s then
					local mx = math.max(s.X, s.Y, s.Z)
					if mx >= 1.5 and mx <= 12 and inRegion(cf.Position) then
						local pp = d.PrimaryPart or d:FindFirstChildWhichIsA("BasePart", true)
						table.insert(rows, { min = math.min(s.X, s.Y, s.Z), kind = "Model", inst = d, s = s, p = cf.Position,
							mat = pp and matOf(pp) or "-", rgb = pp and rgbOf(pp.Color) or "-", tr = pp and pp.Transparency or -1 })
					end
				end
			end
		end
		table.sort(rows, function(a, b) return a.min > b.min end)
		for _, r in ipairs(rows) do
			local s, p = r.s, r.p
			print(string.format("RACMENSREGION|%s|t=%d|kind=%s|%s|%s|%.2f,%.2f,%.2f|%.2f,%.2f,%.2f|%s|%s|%.2f",
				SIDE, t, r.kind, r.inst:GetFullName(), r.inst.ClassName, s.X, s.Y, s.Z, p.X, p.Y, p.Z, r.mat, r.rgb, r.tr))
		end
		print(string.format("RACMENSREGION|%s|SUMMARY|t=%d|n=%d|printed=%d", SIDE, t, #rows, #rows))
	end
	local function near(t)
		local parts = {}
		for _, d in ipairs(allInstances()) do
			if d:IsA("BasePart") then table.insert(parts, d) end
		end
		for _, plr in ipairs(PlayersSvc:GetPlayers()) do
			local char = plr.Character
			local hrp = char and char:FindFirstChild("HumanoidRootPart")
			if hrp and hrp:IsA("BasePart") then
				local h = hrp.Position
				print(string.format("RACMENSREGION|%s|HRP|t=%d|%s|%.2f,%.2f,%.2f", SIDE, t, plr.Name, h.X, h.Y, h.Z))
				local bp = plr:FindFirstChildOfClass("Backpack")
				local rows = {}
				for _, d in ipairs(parts) do
					local cf, s = d.CFrame, d.Size
					local rgt, up, lk = cf.RightVector, cf.UpVector, cf.LookVector
					local ex = math.abs(rgt.X) * s.X / 2 + math.abs(up.X) * s.Y / 2 + math.abs(lk.X) * s.Z / 2
					local ey = math.abs(rgt.Y) * s.X / 2 + math.abs(up.Y) * s.Y / 2 + math.abs(lk.Y) * s.Z / 2
					local ez = math.abs(rgt.Z) * s.X / 2 + math.abs(up.Z) * s.Y / 2 + math.abs(lk.Z) * s.Z / 2
					local p = cf.Position
					local dx = math.max(math.abs(h.X - p.X) - ex, 0)
					local dy = math.max(math.abs(h.Y - p.Y) - ey, 0)
					local dz = math.max(math.abs(h.Z - p.Z) - ez, 0)
					local dist = math.sqrt(dx * dx + dy * dy + dz * dz)
					if dist <= 4 then
						local own = (char and d:IsDescendantOf(char)) and 1 or 0
						table.insert(rows, { d = d, dist = dist, own = own, bp = bp })
					end
				end
				table.sort(rows, function(a, b) return a.dist < b.dist end)
				for _, r in ipairs(rows) do
					local d = r.d
					local s, p = d.Size, d.Position
					print(string.format("RACMENSREGION|%s|NEAR|t=%d|%s|%s|%.2f,%.2f,%.2f|%.2f,%.2f,%.2f|%s|%s|%.2f|%s|%s|own=%d|%s|dist=%.2f",
						SIDE, t, d:GetFullName(), d.ClassName, s.X, s.Y, s.Z, p.X, p.Y, p.Z, matOf(d), rgbOf(d.Color), d.Transparency,
						tostring(d.CanQuery), tostring(d.CanCollide), r.own, plr.Name, r.dist))
				end
				print(string.format("RACMENSREGION|%s|NEARSUMMARY|t=%d|%s|n=%d", SIDE, t, plr.Name, #rows))
			end
		end
	end
	local RS = game:GetService("ReplicatedStorage")
	local lp = PlayersSvc.LocalPlayer
	local tStart = os.clock()
	while RS:GetAttribute("RacGameStarted") ~= true and not (lp and lp.Character) and os.clock() - tStart < 300 do
		task.wait(0.5)
	end
	local regionAt = { [25] = true, [60] = true }
	local t0 = os.clock()
	for t = 10, 60, 10 do
		local w = t - (os.clock() - t0)
		if w > 0 then task.wait(w) end
		if regionAt[t] then
			local ok, err = pcall(scan, t)
			if not ok then warn("rbMENSBOX4 region log failed: " .. tostring(err)) end
		end
		local ok2, err2 = pcall(near, t)
		if not ok2 then warn("rbMENSBOX4 near log failed: " .. tostring(err2)) end
		if t == 20 and regionAt[25] then
			local w2 = 25 - (os.clock() - t0)
			if w2 > 0 then task.wait(w2) end
			local ok3, err3 = pcall(scan, 25)
			if not ok3 then warn("rbMENSBOX4 region log failed: " .. tostring(err3)) end
		end
	end
end)
