-- Script (RunContext = Client): ReplicatedStorage/JayModules/RacAtmosphere/RacAtmosphereClient
-- Runs once per client (RunContext Client lets it run from ReplicatedStorage). Builds floor-1 horror
-- atmosphere from AtmosphereConfig. Creates only its own local instances; never edits the building's
-- lights, Lighting, Jay, Dan, doors or any other script's objects.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

if not RunService:IsClient() then
	return
end

local Config = require(script.Parent:WaitForChild("AtmosphereConfig"))
local Run = require(script.Parent.Parent:WaitForChild("RacRun"))
if not Config.Enabled then
	return
end

local player = Players.LocalPlayer
local rng = Random.new()

local function dprint(...)
	if Config.Debug then
		print("[RacAtmosphere]", ...)
	end
end

local function rand(a, b)
	return rng:NextNumber(a, b)
end

local function getHRP()
	local ch = player.Character
	return ch and ch:FindFirstChild("HumanoidRootPart")
end

--------------------------------------------------------------------------------
-- Gating: kill switch + optional HorrorLightsOff flag (read only)
--------------------------------------------------------------------------------
local function horrorFlagOk()
	if not Config.RequireHorrorLightsOff then
		return true
	end
	local folder = ReplicatedStorage:FindFirstChild("20HoursDan")
	local mod = folder and folder:FindFirstChild("Config")
	if not mod then
		return false
	end
	local ok, cfg = pcall(require, mod)
	return ok and type(cfg) == "table" and cfg.HorrorLightsOff == true
end

local function killed()
	return Workspace:GetAttribute(Config.KillSwitchAttribute) == true
end

task.wait(Config.StartDelaySeconds or 0)
while not horrorFlagOk() do
	task.wait(2)
end

--------------------------------------------------------------------------------
-- Gating: wait for the game start (ReplicatedStorage attribute RacGameStarted == true,
-- written by RacIntro at the blackout boom). Nothing below is built or played before that.
-- Handles the case where it is already true.
--------------------------------------------------------------------------------
while ReplicatedStorage:GetAttribute("RacGameStarted") ~= true do
	ReplicatedStorage:GetAttributeChangedSignal("RacGameStarted"):Wait()
end

--------------------------------------------------------------------------------
-- Folder, sound groups (acoustics), raycast helper
--------------------------------------------------------------------------------
local folder = Instance.new("Folder")
folder.Name = Config.Lights.FolderName or "RacAtmosphere_Client"
folder.Parent = Workspace

local groupRoot = Instance.new("SoundGroup")
groupRoot.Name = "RacAtmosphere"
groupRoot.Volume = Config.MasterVolume or 1
groupRoot.Parent = SoundService

local groups = {}
for name, fx in pairs(Config.Acoustics) do
	local g = Instance.new("SoundGroup")
	g.Name = "RacAtmo_" .. name
	g.Volume = 1
	if fx.Reverb then
		local r = Instance.new("ReverbSoundEffect")
		for k, v in pairs(fx.Reverb) do
			r[k] = v
		end
		r.Parent = g
	end
	if fx.Echo then
		local e = Instance.new("EchoSoundEffect")
		for k, v in pairs(fx.Echo) do
			e[k] = v
		end
		e.Parent = g
	end
	g.Parent = groupRoot
	groups[name] = g
end
local function groupFor(name)
	return groups[name or "Hall"] or groups.Hall or groups.Dry
end

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude
local function refreshRayFilter()
	local list = { folder }
	for _, p in ipairs(Players:GetPlayers()) do
		if p.Character then
			table.insert(list, p.Character)
		end
	end
	rayParams.FilterDescendantsInstances = list
end

-- Y of the ceiling above (x, z) on floor 1, or nil
local function ceilingY(x, z)
	refreshRayFilter()
	local origin = Vector3.new(x, Config.FloorY + 3, z)
	local dir = Vector3.new(0, Config.CeilingProbe or 70, 0)
	for _ = 1, 6 do
		local hit = Workspace:Raycast(origin, dir, rayParams)
		if not hit then
			return nil
		end
		if hit.Instance.Transparency < 0.9 then
			return hit.Position.Y
		end
		-- glass / invisible part: keep going up from just past it
		local up = hit.Position.Y + 0.05
		dir = Vector3.new(0, origin.Y + dir.Y - up, 0)
		origin = Vector3.new(x, up, z)
		if dir.Y <= 0 then
			return nil
		end
	end
	return nil
end

local function worldPos(pos2, height)
	return Vector3.new(pos2.X, Config.FloorY + (height or 0), pos2.Y)
end

local function newPart(name, size, cf, parent)
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Locked = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent or folder
	return p
end

local function emitter(name, position)
	local p = newPart(name, Vector3.new(0.2, 0.2, 0.2), CFrame.new(position))
	p.Transparency = Config.Debug and 0 or 1
	if Config.Debug then
		p.Material = Enum.Material.SmoothPlastic
		p.Color = Color3.fromRGB(0, 255, 120)
		p.Size = Vector3.new(1, 1, 1)
	end
	return p
end

local function makeSound(key, parent, opts)
	local def = Config.Sounds[key]
	if not def then
		warn("[RacAtmosphere] unknown sound key " .. tostring(key))
		return nil
	end
	opts = opts or {}
	local s = Instance.new("Sound")
	s.Name = key
	s.SoundId = "rbxassetid://" .. tostring(def.Id)
	s.Volume = opts.Volume or def.Volume or 0.5
	s.PlaybackSpeed = opts.Speed or def.Speed or 1
	s.Looped = opts.Looped or false
	s.RollOffMode = Enum.RollOffMode.InverseTapered
	local ro = opts.RollOff or { 8, 60 }
	s.RollOffMinDistance = ro[1]
	s.RollOffMaxDistance = ro[2]
	s.SoundGroup = groupFor(opts.Acoustic)
	s:SetAttribute("BaseVolume", s.Volume)
	s:SetAttribute("BaseSpeed", s.PlaybackSpeed)
	if opts.Muffle then
		local eq = Instance.new("EqualizerSoundEffect")
		eq.HighGain = -40
		eq.MidGain = -10
		eq.LowGain = 0
		eq.Parent = s
		local d = Instance.new("DistortionSoundEffect")
		d.Level = 0.12
		d.Parent = s
	end
	s.Parent = parent
	return s
end

--------------------------------------------------------------------------------
-- State: suppression (Jay catch etc.), floor check, master fade
--------------------------------------------------------------------------------
local suppressUntil = 0
local function suppress(seconds)
	suppressUntil = math.max(suppressUntil, os.clock() + seconds)
end

local function jayDistance()
	local hrp = getHRP()
	if not hrp then return math.huge end
	local jay = Workspace:FindFirstChild("Jay") or CollectionService:GetTagged(Config.JayTag)[1]
	if not jay then return math.huge end
	local root = if jay:IsA("BasePart") then jay else jay:FindFirstChild("HumanoidRootPart")
	return if root then (root.Position - hrp.Position).Magnitude else math.huge
end

local function jayNear(radius)
	return jayDistance() < radius
end

local function ending()
	return Workspace:GetAttribute("RacEndingActive") or ReplicatedStorage:GetAttribute("RacEndingStarted")
end

local function isSuppressed()
	if ending() or player:GetAttribute("RacEliminated") or os.clock() < suppressUntil then
		return true
	end
	-- rb31: RacIntro holds the RAC lit (START screen, tour, lit intro, flicker); no flickers/scares until its boom
	if player:GetAttribute("RacIntroLit") == true and player:GetAttribute("RacIntroDone") ~= true then
		return true
	end
	if player:GetAttribute("DanControlsLocked") == true then
		return true
	end
	local pg = player:FindFirstChild("PlayerGui")
	if pg and pg:FindFirstChild(Config.GameOverGuiName) then
		return true
	end
	local ch = player.Character
	local hum = ch and ch:FindFirstChildOfClass("Humanoid")
	if hum and hum.Health <= 0 then
		return true
	end
	return false
end

local function onFloor1()
	local hrp = getHRP()
	if not hrp then
		return false
	end
	local y = hrp.Position.Y
	return y >= Config.Floor1MinY and y <= Config.Floor1MaxY
end

-- Hook Jay's remotes (listen only) so catch / jumpscare / static / death quote are never stepped on
task.spawn(function()
	local remotes = ReplicatedStorage:WaitForChild("JayRemotes", 30)
	if not remotes then
		return
	end
	local function hook(name, fn)
		local r = remotes:WaitForChild(name, 15)
		if r and r:IsA("RemoteEvent") then
			r.OnClientEvent:Connect(fn)
		end
	end
	task.spawn(hook, "JumpScare", function(kind)
		suppress(if kind == "Approach" then 0.6 else Config.SuppressSecondsAfterCatch)
	end)
	task.spawn(hook, "AttackFX", function()
		suppress(Config.SuppressSecondsAfterCatch)
	end)
	task.spawn(hook, "BleedState", function(bleeding)
		if bleeding then
			suppress(Config.SuppressSecondsAfterCatch)
		end
	end)
end)

--------------------------------------------------------------------------------
-- Fixtures (emergency lights, EXIT signs, tubes, scoreboards, glows)
--------------------------------------------------------------------------------
local L = Config.Lights
local fixtures = {} -- { model, lights = {Light}, glowParts = {BasePart}, guis = {SurfaceGui}, flicker = bool, pos = Vector3, busy }

local function addFixture(model, lights, glowParts, guis, def, pos)
	local f = { model = model, def = def, lights = lights, glowParts = glowParts, guis = guis, flicker = def.Flicker == true, pos = pos, kind = def.Kind, busy = false }
	for _, lt in ipairs(lights) do
		lt:SetAttribute("BaseBrightness", lt.Brightness)
	end
	CollectionService:AddTag(model, L.Tag)
	table.insert(fixtures, f)
	return f
end

local function setFixtureOn(f, on, boost)
	local flashing = f.flashing == true
	for _, lt in ipairs(f.lights) do
		local idle = lt:GetAttribute("BaseBrightness") or 1
		local flash = lt:GetAttribute("FlashBrightness")
		local b = (flashing and flash) and flash * (boost or 1) or idle
		lt.Brightness = b
		lt.Enabled = on and b > 0
	end
	for _, p in ipairs(f.glowParts) do
		if p:GetAttribute("IdleWhenUnlit") and on and not flashing then
			-- pitch black: idle tubes/lamps are faint objects, not glowing
			p.Material = Enum.Material.SmoothPlastic
			p.Transparency = p:GetAttribute("IdleTransparency") or 0.5
			if p:GetAttribute("IdleColor") then
				p.Color = p:GetAttribute("IdleColor")
			end
		elseif f.kind == "Exit" then
			-- EXIT signs keep their faint glow
			p.Material = on and Enum.Material.Neon or Enum.Material.SmoothPlastic
		else
			-- no Neon on non-EXIT fixtures
			p.Material = Enum.Material.SmoothPlastic
			p.Transparency = on and (p:GetAttribute("OnTransparency") or 0) or 0.35
			if p:GetAttribute("OnColor") then
				p.Color = p:GetAttribute("OnColor")
			end
		end
	end
	for _, g in ipairs(f.guis) do
		g.Enabled = on
	end
end

local function signGui(part, face, text, color, brightness)
	local g = Instance.new("SurfaceGui")
	g.Face = face
	g.LightInfluence = 0
	g.Brightness = brightness or 2
	g.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	g.PixelsPerStud = 60
	g.Parent = part
	local t = Instance.new("TextLabel")
	t.Size = UDim2.fromScale(1, 1)
	t.BackgroundTransparency = 1
	t.Text = text
	t.TextScaled = true
	t.Font = Enum.Font.GothamBlack
	t.TextColor3 = color
	t.Parent = g
	return g
end

local function placeHeight(def, defaultHeight)
	local h = def.Height or defaultHeight
	local cy = ceilingY(def.Pos.X, def.Pos.Y)
	local y = Config.FloorY + h
	if cy and cy > Config.FloorY + 4 and y > cy - 0.6 then
		y = cy - 0.6
	end
	return y, cy
end

local function buildFixture(def)
	local yaw = math.rad(def.Yaw or 0)
	local model = Instance.new("Model")
	model.Name = def.Name
	model.Parent = folder

	if def.Kind == "Exit" then
		local y = placeHeight(def, L.ExitSignHeight)
		local cf = CFrame.new(def.Pos.X, y, def.Pos.Y) * CFrame.Angles(0, yaw, 0)
		local body = newPart("Sign", Vector3.new(2.6, 0.95, 0.3), cf, model)
		body.Color = Color3.fromRGB(28, 28, 30)
		body.Material = Enum.Material.SmoothPlastic
		local strip = newPart("Glow", Vector3.new(2.3, 0.08, 0.32), cf * CFrame.new(0, -0.42, 0), model)
		strip.Color = L.ExitColor
		strip.Material = Enum.Material.Neon
		local guis = {
			signGui(body, Enum.NormalId.Front, "EXIT", L.ExitColor, L.ExitSignGuiBrightness or 2.5),
			signGui(body, Enum.NormalId.Back, "EXIT", L.ExitColor, L.ExitSignGuiBrightness or 2.5),
		}
		-- No PointLight: the EXIT sign keeps its faint glow from the Neon strip and its SurfaceGuis.
		model.PrimaryPart = body
		return addFixture(model, {}, { strip }, guis, def, body.Position)
	elseif def.Kind == "Emergency" then
		local y = placeHeight(def, 9)
		local cf = CFrame.new(def.Pos.X, y, def.Pos.Y) * CFrame.Angles(0, yaw, 0)
		local base = newPart("Base", Vector3.new(1.6, 0.6, 0.5), cf, model)
		base.Color = Color3.fromRGB(200, 200, 195)
		local heads = {}
		for i, dx in ipairs({ -0.75, 0.75 }) do
			local h = newPart("Lamp" .. i, Vector3.new(0.45, 0.45, 0.45), cf * CFrame.new(dx, -0.15, -0.25), model)
			h.Shape = Enum.PartType.Ball
			h.Color = L.EmergencyColor
			h.Material = Enum.Material.SmoothPlastic
			h:SetAttribute("OnColor", L.EmergencyColor)
			if (L.EmergencyBrightness or 0) <= 0 then
				h:SetAttribute("IdleWhenUnlit", true)
				h:SetAttribute("IdleTransparency", 0.25)
				h:SetAttribute("IdleColor", Color3.fromRGB(120, 112, 98))
			end
			table.insert(heads, h)
		end
		local led = newPart("ChargeLED", Vector3.new(0.12, 0.12, 0.05), cf * CFrame.new(0, 0.15, -0.26), model)
		led.Color = Color3.fromRGB(255, 40, 40)
		led.Material = Enum.Material.SmoothPlastic
		model.PrimaryPart = base
		return addFixture(model, {}, heads, {}, def, base.Position)
	elseif def.Kind == "Tube" then
		local cy = ceilingY(def.Pos.X, def.Pos.Y)
		local y = Config.FloorY + (def.Height or 10.5)
		if cy and cy > Config.FloorY + 6 and cy < Config.FloorY + 20 then
			y = cy - 0.35
		end
		local cf = CFrame.new(def.Pos.X, y, def.Pos.Y) * CFrame.Angles(0, yaw, 0)
		local housing = newPart("Housing", Vector3.new(4.4, 0.2, 1), cf * CFrame.new(0, 0.12, 0), model)
		housing.Color = Color3.fromRGB(180, 182, 178)
		local tube = newPart("Tube", Vector3.new(4, 0.2, 0.7), cf, model)
		tube.Color = L.TubeColor
		tube.Material = Enum.Material.SmoothPlastic
		tube.Transparency = 0.2
		tube:SetAttribute("OnTransparency", 0.2)
		tube:SetAttribute("OnColor", L.TubeColor)
		tube:SetAttribute("IdleWhenUnlit", true)
		tube:SetAttribute("IdleTransparency", L.TubeIdleTransparency or 0.6)
		tube:SetAttribute("IdleColor", L.TubeIdleColor or Color3.fromRGB(120, 128, 130))
		model.PrimaryPart = tube
		local f = addFixture(model, {}, { tube }, {}, def, tube.Position)
		setFixtureOn(f, true, 1) -- start in the faint idle look
		if L.TubeBuzz then
			f.buzz = makeSound("Ballast", tube, { Looped = true, RollOff = { 3, 22 }, Acoustic = "Tile" })
		end
		return f
	elseif def.Kind == "Scoreboard" then
		local cy = ceilingY(def.Pos.X, def.Pos.Y)
		local y = Config.FloorY + (def.FallbackHeight or 22)
		if cy and cy > Config.FloorY + 12 then
			y = cy - (def.Hang or 7)
		end
		local cf = CFrame.new(def.Pos.X, y, def.Pos.Y) * CFrame.Angles(0, yaw, 0)
		local board = newPart("Board", Vector3.new(10, 4, 0.8), cf, model)
		board.Color = Color3.fromRGB(15, 15, 17)
		local guis = {}
		for _, face in ipairs({ Enum.NormalId.Front, Enum.NormalId.Back }) do
			local g = Instance.new("SurfaceGui")
			g.Face = face
			g.LightInfluence = 1 -- scoreboard is not an EXIT sign
			g.Brightness = L.ScoreboardGuiBrightness or 0.7
			g.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
			g.PixelsPerStud = 40
			g.Parent = board
			local function lbl(text, x, yy, w, h, color)
				local t = Instance.new("TextLabel")
				t.BackgroundTransparency = 1
				t.Position = UDim2.fromScale(x, yy)
				t.Size = UDim2.fromScale(w, h)
				t.Text = text
				t.TextScaled = true
				t.Font = Enum.Font.Arcade
				t.TextColor3 = color or L.ScoreboardColor
				t.Parent = g
			end
			lbl("HOME", 0.04, 0.06, 0.3, 0.2, Color3.fromRGB(200, 200, 200))
			lbl("GUEST", 0.66, 0.06, 0.3, 0.2, Color3.fromRGB(200, 200, 200))
			lbl("00", 0.06, 0.32, 0.26, 0.45)
			lbl("00", 0.68, 0.32, 0.26, 0.45)
			lbl("0:00", 0.36, 0.1, 0.28, 0.35)
			lbl("SET 3", 0.38, 0.55, 0.24, 0.25, Color3.fromRGB(255, 60, 40))
			lbl("GMU", 0.4, 0.82, 0.2, 0.14, Color3.fromRGB(0, 140, 70))
			table.insert(guis, g)
		end
		if cy then
			for i, dx in ipairs({ -4, 4 }) do
				local top = cy
				local bottom = y + 2
				local len = math.max(top - bottom, 0.2)
				local cable = newPart("Cable" .. i, Vector3.new(0.08, len, 0.08), CFrame.new((cf * CFrame.new(dx, 0, 0)).Position.X, bottom + len / 2, (cf * CFrame.new(dx, 0, 0)).Position.Z), model)
				cable.Color = Color3.fromRGB(40, 40, 40)
			end
		end
		model.PrimaryPart = board
		return addFixture(model, {}, {}, guis, def, board.Position)
	elseif def.Kind == "Glow" then
		local y = placeHeight(def, 4)
		local p = newPart("GlowPanel", def.Size or Vector3.new(1.2, 2, 0.3), CFrame.new(def.Pos.X, y, def.Pos.Y) * CFrame.Angles(0, yaw, 0), model)
		p.Color = def.Color or Color3.new(1, 1, 1)
		p.Material = Enum.Material.SmoothPlastic
		p.Transparency = L.GlowTransparency or 0.55
		p:SetAttribute("OnTransparency", L.GlowTransparency or 0.55)
		model.PrimaryPart = p
		return addFixture(model, {}, { p }, {}, def, p.Position)
	end
	model:Destroy()
	warn("[RacAtmosphere] unknown fixture kind " .. tostring(def.Kind))
	return nil
end

if L.Enabled then
	for _, def in ipairs(L.Fixtures) do
		if def.Enabled ~= false then
			local ok, err = pcall(buildFixture, def)
			if not ok then
				warn("[RacAtmosphere] fixture " .. tostring(def.Name) .. " failed: " .. tostring(err))
			end
		end
	end
	for _, f in ipairs(fixtures) do
		setFixtureOn(f, true, 1) -- apply the idle look (pitch black: faint objects, lights off)
	end
	dprint("fixtures built:", #fixtures)
end

--------------------------------------------------------------------------------
-- Ambient zones
--------------------------------------------------------------------------------
local A = Config.Ambient
local allSounds = {}
local zoneRecords = {} -- { zone = def, part = emitter part }

local function startLoop(s)
	task.spawn(function()
		local t0 = os.clock()
		while not s.IsLoaded and os.clock() - t0 < 15 do
			task.wait(0.25)
		end
		if s.TimeLength > 1 then
			s.TimePosition = rand(0, s.TimeLength - 0.5)
		end
		s:Play()
	end)
end

local runInterval -- defined below (buildZone calls it)

-- builds one ambient zone at pos2 (Vector2). Used for configured zones and room ambience.
local function buildZone(zone, pos2)
	if zone.Enabled == false then
		return
	end
	local part = emitter("Zone_" .. zone.Name, worldPos(pos2, zone.Height or A.DefaultHeight))
	table.insert(zoneRecords, { zone = zone, part = part })
	local looped = (zone.Mode or "Loop") == "Loop"
	local opts = { Volume = zone.Volume, Speed = zone.Speed, Looped = looped, RollOff = zone.RollOff, Acoustic = zone.Acoustic, Muffle = zone.Muffle }
	local s = makeSound(zone.Sound, part, opts)
	if not s then
		return
	end
	table.insert(allSounds, s)
	if looped then
		local jitter = zone.SpeedJitter or 0
		s.PlaybackSpeed = (s:GetAttribute("BaseSpeed") or 1) * (1 + rand(-jitter, jitter))
		startLoop(s)
	else
		local alts = {}
		for _, key in ipairs(zone.AltSounds or {}) do
			local a = makeSound(key, part, opts)
			if a then
				table.insert(alts, a)
				table.insert(allSounds, a)
			end
		end
		task.spawn(runInterval, zone, part, s, alts)
	end
end

local function startBuzz(f)
	local s = f.buzz
	if s then
		startLoop(s)
	end
end

local function fadeTo(s, vol, seconds)
	local tw = TweenService:Create(s, TweenInfo.new(seconds, Enum.EasingStyle.Sine), { Volume = vol })
	tw:Play()
	return tw
end

local function canAmbient()
	return not killed()
end

runInterval = function(zone, part, sound, alts)
	task.wait(rand(zone.IntervalMin or 30, zone.IntervalMax or 90) * rand(0.3, 1))
	while folder.Parent do
		if canAmbient() and not isSuppressed() then
			local s = sound
			if alts and #alts > 0 and rng:NextNumber() < 0.5 then
				s = alts[rng:NextInteger(1, #alts)]
			end
			local base = s:GetAttribute("BaseVolume") or s.Volume
			local jitter = zone.SpeedJitter or 0
			s.PlaybackSpeed = (s:GetAttribute("BaseSpeed") or 1) * (1 + rand(-jitter, jitter))
			if zone.RandomStart and s.TimeLength > 0 and zone.PlaySeconds and s.TimeLength > zone.PlaySeconds + 2 then
				s.TimePosition = rand(0, s.TimeLength - zone.PlaySeconds - 1)
			else
				s.TimePosition = 0
			end
			if zone.FadeIn then
				s.Volume = 0
				s:Play()
				fadeTo(s, base, zone.FadeIn)
			else
				s.Volume = base
				s:Play()
			end
			if zone.PlaySeconds then
				task.wait(zone.PlaySeconds)
				if zone.FadeOut then
					fadeTo(s, 0, zone.FadeOut)
					task.wait(zone.FadeOut)
				end
				s:Stop()
				s.Volume = base
			end
		end
		task.wait(rand(zone.IntervalMin or 30, zone.IntervalMax or 90))
	end
end

if A.Enabled then
	for _, zone in ipairs(A.Zones) do
		buildZone(zone, zone.Pos)
	end
	dprint("zones built:", #A.Zones)
end
for _, f in ipairs(fixtures) do
	startBuzz(f)
end

--------------------------------------------------------------------------------
-- One-shot positional sound helper (scares, zaps)
--------------------------------------------------------------------------------
local function oneShot(key, position, opts)
	opts = opts or {}
	local part = emitter("OneShot_" .. key, position)
	local s = makeSound(key, part, opts)
	if not s then
		part:Destroy()
		return nil
	end
	if opts.Speed == nil then
		s.PlaybackSpeed = s.PlaybackSpeed * (1 + rand(-0.06, 0.06))
	end
	s:Play()
	local life = opts.Seconds or 6
	task.delay(life, function()
		if opts.Seconds and s.IsPlaying then
			fadeTo(s, 0, 0.4)
			task.wait(0.45)
		end
		part:Destroy()
	end)
	return s, part
end

--------------------------------------------------------------------------------
-- Flicker (only fixtures this script built and marked Flicker = true)
--------------------------------------------------------------------------------
local function flickerFixture(f, withZap)
	if f.busy or f.hiddenCopy or killed() then
		return
	end
	f.busy = true
	f.flashing = f.kind == "Tube"
	if withZap and Config.Flicker.ZapSound then
		oneShot(Config.Flicker.ZapSound, f.pos, { RollOff = { 4, 35 }, Seconds = Config.Flicker.ZapSeconds, Acoustic = "Hall" })
	end
	local steps = rng:NextInteger(4, 10)
	for _ = 1, steps do
		setFixtureOn(f, false)
		task.wait(rand(0.03, 0.18))
		setFixtureOn(f, true, rand(0.5, 1.2))
		task.wait(rand(0.04, 0.3))
	end
	f.flashing = false
	setFixtureOn(f, not f.poppedOff, 1)
	f.busy = false
end

local function pickFixture(maxDist, filter)
	local hrp = getHRP()
	local near, any = {}, {}
	for _, f in ipairs(fixtures) do
		if f.flicker and not f.busy and (not filter or filter(f)) then
			table.insert(any, f)
			if hrp and (f.pos - hrp.Position).Magnitude <= maxDist then
				table.insert(near, f)
			end
		end
	end
	if #near > 0 then
		return near[rng:NextInteger(1, #near)], true
	end
	if #any > 0 then
		return any[rng:NextInteger(1, #any)], false
	end
	return nil
end

if Config.Flicker.Enabled and L.Enabled then
	task.spawn(function()
		while folder.Parent do
			task.wait(rand(Config.Flicker.IntervalMin, Config.Flicker.IntervalMax))
			if not killed() and not isSuppressed() then
				local f = pickFixture(Config.Flicker.PreferWithin)
				if f then
					task.spawn(flickerFixture, f, true)
				end
			end
		end
	end)
end

--------------------------------------------------------------------------------
-- Scare beats
--------------------------------------------------------------------------------
local S = Config.Scares
local lastScare = os.clock() - (S.MinSecondsBetween or 75) + (S.FirstScareAfter or 60)

local function behindPlayer(dmin, dmax)
	local hrp = getHRP()
	local cam = Workspace.CurrentCamera
	if not hrp then
		return nil
	end
	local look = cam and cam.CFrame.LookVector or hrp.CFrame.LookVector
	local back = Vector3.new(-look.X, 0, -look.Z)
	if back.Magnitude < 0.1 then
		back = Vector3.new(0, 0, 1)
	end
	back = back.Unit
	local side = Vector3.new(-back.Z, 0, back.X) * rand(-0.6, 0.6)
	local dir = (back + side).Unit
	return Vector3.new(hrp.Position.X, Config.FloorY + 3, hrp.Position.Z) + dir * rand(dmin, dmax)
end

local function nearestAnchor(list, maxDist)
	local hrp = getHRP()
	if not hrp then
		return nil
	end
	local best, bestD = nil, maxDist
	for _, a in ipairs(list) do
		local p = worldPos(a, 4)
		local d = (p - hrp.Position).Magnitude
		if d < bestD then
			best, bestD = p, d
		end
	end
	return best
end

local scareFns = {}
scareFns.LightPop = function(k)
	local f = pickFixture(k.MaxDistance, function(fx)
		return fx.kind == "Tube" or fx.kind == "Emergency"
	end)
	if not f or (getHRP() and (f.pos - getHRP().Position).Magnitude > k.MaxDistance) then
		return false
	end
	f.busy = true
	f.poppedOff = true
	f.flashing = f.kind == "Tube"
	setFixtureOn(f, true, 3)
	oneShot("LightPop", f.pos, { RollOff = { 6, 70 }, Acoustic = "Hall" })
	task.wait(0.07)
	f.flashing = false
	setFixtureOn(f, false)
	task.delay(0.15, function()
		oneShot("GlassTinkle", f.pos - Vector3.new(0, 4, 0), { RollOff = { 4, 40 }, Acoustic = "Hall" })
	end)
	if f.buzz then
		f.buzz:Pause()
	end
	task.delay(rand(k.OffMin, k.OffMax), function()
		f.busy = false
		f.poppedOff = false
		if killed() or f.hiddenCopy then
			return
		end
		if f.buzz then
			f.buzz:Resume()
		end
		flickerFixture(f, true)
	end)
	f.poppedOff = true
	return true
end
scareFns.LockerSlam = function(k)
	local p = nearestAnchor(S.LockerAnchors, k.MaxDistance)
	if not p then
		return false
	end
	oneShot(rng:NextNumber() < 0.7 and "LockerSlam" or "LockerDoor", p, { RollOff = { 8, 120 }, Acoustic = "Tile" })
	return true
end
scareFns.CurtainRattle = function(k)
	local p = nearestAnchor(S.CurtainAnchors, k.MaxDistance)
	if not p then
		return false
	end
	oneShot("CurtainRattle", p, { RollOff = { 4, 60 }, Acoustic = "Tile" })
	return true
end
scareFns.DistantFootsteps = function(k)
	local p = behindPlayer(k.DistanceMin, k.DistanceMax)
	if not p then
		return false
	end
	local s, part = oneShot("SneakerSqueak", p, { Speed = 0.83, Volume = 0.24, RollOff = { 6, 90 }, Acoustic = "Hall", Seconds = k.Seconds })
	if s and part then
		-- drift a little sideways so it sounds like someone crossing a hallway out of sight
		local d = Vector3.new(rand(-1, 1), 0, rand(-1, 1))
		local drift = (d.Magnitude > 0.05 and d.Unit or Vector3.new(1, 0, 0)) * 10
		TweenService:Create(part, TweenInfo.new(k.Seconds, Enum.EasingStyle.Linear), { CFrame = part.CFrame + drift }):Play()
	end
	return true
end
scareFns.DoorCreakBehind = function(k)
	local p = behindPlayer(k.DistanceMin, k.DistanceMax)
	if not p then
		return false
	end
	oneShot(rng:NextNumber() < 0.5 and "MetalDoorCreak" or "WoodDoorCreak", p, { RollOff = { 6, 70 }, Acoustic = "Hall", Speed = rand(0.8, 0.95) })
	return true
end

-- At the fourth handoff the gym goes quiet. A pair of rubber squeaks answers
-- from behind, then stops. Leave Jay's real footsteps to his own emitter.
local hushUntil = 0
local function clearForCue()
	return S.Enabled and not killed() and not isSuppressed() and onFloor1() and not jayNear(S.JaySafeRadius)
end
Workspace:GetAttributeChangedSignal("SamDeliveries"):Connect(function()
	if Workspace:GetAttribute("SamDeliveries") ~= 4 or not clearForCue() then return end
	local p = behindPlayer(18, 25)
	if not p then return end
	hushUntil = os.clock() + 2.2
	for i, delaySeconds in ipairs({ 2.25, 3.05 }) do
		task.delay(delaySeconds, function()
			if not clearForCue() or Workspace:GetAttribute("SamDeliveries") ~= 4 then return end
			oneShot("SneakerSqueak", p + Vector3.new(3 * (i - 1), 0, 0), {
				Speed = if i == 1 then 0.78 else 0.95, Volume = 0.32,
				RollOff = { 5, 60 }, Acoustic = "Gym", Seconds = 1.15,
			})
		end)
	end
end)

local function rollScare()
	local pool, total = {}, 0
	for name, k in pairs(S.Kinds) do
		if k.Enabled ~= false and scareFns[name] and (k.Weight or 1) > 0 then
			total += k.Weight or 1
			table.insert(pool, { name = name, k = k, w = k.Weight or 1 })
		end
	end
	-- try kinds in weighted order until one is possible here
	while #pool > 0 do
		local r = rng:NextNumber() * total
		local idx = #pool
		for i, e in ipairs(pool) do
			r -= e.w
			if r <= 0 then
				idx = i
				break
			end
		end
		local e = table.remove(pool, idx)
		total -= e.w
		local ok, fired = pcall(scareFns[e.name], e.k)
		if ok and fired then
			dprint("scare:", e.name)
			return true
		end
	end
	return false
end

if S.Enabled then
	task.spawn(function()
		while folder.Parent do
			task.wait(S.CheckEvery)
			local now = os.clock()
			if not killed()
				and now - lastScare >= S.MinSecondsBetween
				and rng:NextNumber() < S.Chance
				and onFloor1()
				and not isSuppressed()
				and not jayNear(S.JaySafeRadius)
			then
				if os.clock() > hushUntil + 2 and rollScare() then
					lastScare = now
				end
			end
		end
	end)
end


--------------------------------------------------------------------------------
-- ROUND 2: snap to real geometry, room ambience, horror-lights boost
--------------------------------------------------------------------------------
local function flatDist(a, b)
	local dx, dz = a.X - b.X, a.Z - b.Z
	return math.sqrt(dx * dx + dz * dz)
end

local function onFloor1Y(y)
	return y >= Config.Floor1MinY - 4 and y <= Config.Floor1MaxY + 12
end

local function instPos(inst)
	if inst:IsA("BasePart") then
		return inst.Position
	elseif inst:IsA("Model") then
		return inst:GetPivot().Position
	elseif inst:IsA("Attachment") then
		return inst.WorldPosition
	end
	local p = inst:FindFirstChildWhichIsA("BasePart", true)
	return p and p.Position or nil
end

local function ignoredInst(inst)
	local cur = inst
	while cur and cur ~= Workspace do
		if cur == folder then
			return true
		end
		local n = string.lower(cur.Name)
		for _, ig in ipairs((Config.Snap and Config.Snap.IgnoreNames) or {}) do
			if string.find(n, ig, 1, true) then
				return true
			end
		end
		cur = cur.Parent
	end
	return false
end

-- names of the instance plus its ancestor Models (a door leaf "Panel" inside model "Gym Door")
local ATTRS = { "Kind", "RacDetailId", "Room" } -- RacDetails props carry their kind/id/room here
local function addAttrs(names, inst)
	for _, a in ipairs(ATTRS) do
		local v = inst:GetAttribute(a)
		if type(v) == "string" and v ~= "" then
			table.insert(names, string.lower(v :: string))
		end
	end
end

local function nameChain(inst)
	local names = { string.lower(inst.Name) }
	addAttrs(names, inst)
	local cur = inst.Parent
	while cur and cur ~= Workspace do
		if cur:IsA("Model") or cur:IsA("Folder") then
			table.insert(names, string.lower(cur.Name))
			addAttrs(names, cur)
		end
		cur = cur.Parent
	end
	return names
end

local function chainMatches(inst, needles)
	if not needles then
		return false
	end
	for _, n in ipairs(nameChain(inst)) do
		for _, needle in ipairs(needles) do
			if string.find(n, needle, 1, true) then
				return true
			end
		end
	end
	return false
end

-- candidate = the outermost Model ancestor that still matches, so a door is one candidate at its pivot
local function candidateFor(inst, needles, tags)
	local tagged = false
	for _, t in ipairs(tags or {}) do
		if CollectionService:HasTag(inst, t) then
			tagged = true
		end
	end
	if not tagged and not chainMatches(inst, needles) then
		return nil
	end
	local best = inst
	local cur = inst.Parent
	while cur and cur ~= Workspace do
		if cur:IsA("Model") then
			local t = false
			for _, tag in ipairs(tags or {}) do
				if CollectionService:HasTag(cur, tag) then
					t = true
				end
			end
			if t or chainMatches(cur, needles) then
				best = cur
			end
		end
		cur = cur.Parent
	end
	return best
end

local candidateCache = {}
-- One Workspace snapshot per snap/room pass. The old code walked the whole map once per
-- snap rule and once per room, seven times in the first two minutes. Same matches, fewer walks.
local passDescendants = nil
local function refreshPassDescendants()
	passDescendants = Workspace:GetDescendants()
	return passDescendants
end
local function gatherCandidates(rule)
	local key = table.concat(rule.Names or {}, ",") .. "|" .. table.concat(rule.Tags or {}, ",")
	if candidateCache[key] then
		return candidateCache[key]
	end
	local seen, list = {}, {}
	local function add(inst)
		local c = candidateFor(inst, rule.Names, rule.Tags)
		if c and not seen[c] and not ignoredInst(c) then
			local p = instPos(c)
			if p and onFloor1Y(p.Y) then
				seen[c] = true
				table.insert(list, { inst = c, pos = p })
			end
		end
	end
	local descendants = passDescendants or refreshPassDescendants()
	for i, d in ipairs(descendants) do
		if i % 2500 == 0 then
			task.wait()
		end
		if d.Parent and (d:IsA("BasePart") or d:IsA("Model")) then
			add(d)
		end
	end
	for _, t in ipairs(rule.Tags or {}) do
		for _, d in ipairs(CollectionService:GetTagged(t)) do
			if d:IsDescendantOf(Workspace) then
				add(d)
			end
		end
	end
	candidateCache[key] = list
	return list
end

local snapUsed = {} -- [claimGroup][candidate inst] = item name that claimed it
local function findSnap(itemName, rule, fromPos, claimGroup)
	local used = snapUsed[claimGroup or "fixture"]
	if not used then
		used = {}
		snapUsed[claimGroup or "fixture"] = used
	end
	local cands = gatherCandidates(rule)
	local pool = cands
	if rule.Prefer then
		local pref = {}
		for _, c in ipairs(cands) do
			if chainMatches(c.inst, rule.Prefer) then
				table.insert(pref, c)
			end
		end
		if #pref > 0 then
			pool = pref
		end
	end
	local best, bestD = nil, rule.Radius or 15
	for _, c in ipairs(pool) do
		local owner = used[c.inst]
		if owner == nil or owner == itemName then
			local d = flatDist(c.pos, fromPos)
			if d < bestD then
				best, bestD = c, d
			end
		end
	end
	return best
end

local function ruleFor(def)
	if def.Snap == false then
		return nil
	end
	if type(def.Snap) == "table" then
		return def.Snap
	end
	return Config.SnapRules and Config.SnapRules[def.Name] or nil
end

local function snapAll()
	if not (Config.Snap and Config.Snap.Enabled) then
		return
	end
	candidateCache = {}
	if not passDescendants then
		refreshPassDescendants()
	end
	-- fixtures
	for _, f in ipairs(fixtures) do
		local def = f.def
		local rule = def and ruleFor(def)
		if rule then
			local base = f.snapBase or Vector3.new(def.Pos.X, f.pos.Y, def.Pos.Y)
			f.snapBase = base
			local c = findSnap(def.Name, rule, base, "fixture")
			if c then
				snapUsed.fixture[c.inst] = def.Name
				local dx, dz = c.pos.X - f.pos.X, c.pos.Z - f.pos.Z
				if math.abs(dx) > 0.05 or math.abs(dz) > 0.05 then
					f.model:PivotTo(f.model:GetPivot() + Vector3.new(dx, 0, dz))
					f.pos = f.pos + Vector3.new(dx, 0, dz)
				end
				if rule.HideMineIfFound and not f.hiddenCopy then
					f.hiddenCopy = true
					for _, d in ipairs(f.model:GetDescendants()) do
						if d:IsA("BasePart") then
							d.LocalTransparencyModifier = 1
						end
					end
					for _, g in ipairs(f.guis) do
						g.Enabled = false
					end
				end
				if Config.Debug then
					print("[RacAtmosphere] snapped", def.Name, "->", c.inst:GetFullName())
				end
			end
		end
	end
	-- zones
	for _, zr in ipairs(zoneRecords) do
		local rule = ruleFor(zr.zone)
		if rule then
			local base = worldPos(zr.zone.Pos, 0)
			local c = findSnap("zone:" .. zr.zone.Name, rule, base, "zone")
			if c then
				snapUsed.zone[c.inst] = "zone:" .. zr.zone.Name
				zr.part.CFrame = CFrame.new(c.pos.X, zr.part.Position.Y, c.pos.Z)
				if Config.Debug then
					print("[RacAtmosphere] snapped zone", zr.zone.Name, "->", c.inst:GetFullName())
				end
			end
		end
	end
end

-- Room ambience -----------------------------------------------------------------
local roomsBuilt = {}
local function findRoom(match)
	local best, bestScore = nil, 0
	local descendants = passDescendants or refreshPassDescendants()
	for i, d in ipairs(descendants) do
		if i % 2500 == 0 then
			task.wait()
		end
		if d.Parent and (d:IsA("Model") or d:IsA("Folder") or d:IsA("BasePart")) and not ignoredInst(d) then
			local names = { string.lower(d.Name) }
			addAttrs(names, d)
			local hit = false
			for _, n in ipairs(names) do
				for _, m in ipairs(match) do
					if string.find(n, m, 1, true) then
						hit = true
					end
				end
			end
			if hit then
				local p = instPos(d)
				if p and onFloor1Y(p.Y) then
					local score = (d:IsA("Model") and 3 or d:IsA("Folder") and 2 or 1)
					if score > bestScore then
						best, bestScore = p, score
					end
				end
			end
		end
	end
	return best
end

local function buildRooms()
	local R = Config.RoomAmbience
	if not (R and R.Enabled) then
		return
	end
	for _, room in ipairs(R.Rooms) do
		if room.Enabled ~= false and not roomsBuilt[room.Name] then
			local p = findRoom(room.Match or {})
			local pos2 = p and Vector2.new(p.X, p.Z) or room.FallbackPos
			if pos2 then
				roomsBuilt[room.Name] = true
				if A.Enabled then
					for _, z in ipairs(room.Zones or {}) do
						local zone = table.clone(z)
						zone.Name = room.Name .. "_" .. z.Name
						buildZone(zone, pos2)
					end
				end
				if L.Enabled then
					for _, fd in ipairs(room.Fixtures or {}) do
						if fd.Enabled ~= false then
							local def = table.clone(fd)
							def.Pos = pos2
							local before = #fixtures
							local ok, err = pcall(buildFixture, def)
							if not ok then
								warn("[RacAtmosphere] room fixture " .. tostring(def.Name) .. " failed: " .. tostring(err))
							end
							for i = before + 1, #fixtures do
								startBuzz(fixtures[i])
								setFixtureOn(fixtures[i], not killed(), 1)
							end
						end
					end
				end
				if Config.Debug then
					print("[RacAtmosphere] room ambience built:", room.Name, pos2, p and "(found)" or "(fallback)")
				end
			end
		end
	end
end

task.spawn(function()
	local n = (Config.Snap and Config.Snap.Rescans) or 0
	local every = (Config.Snap and Config.Snap.RescanSeconds) or 20
	for i = 0, n do
		refreshPassDescendants()
		snapAll()
		buildRooms()
		passDescendants = nil
		if i < n then
			task.wait(every)
		end
	end
end)

--------------------------------------------------------------------------------
-- Mixer loop: duck during catches, quieter off floor 1, kill switch hides everything
--------------------------------------------------------------------------------
local currentTarget = -1
local fixturesHidden = false
local function setFixturesVisible(visible)
	if fixturesHidden == not visible then
		return
	end
	fixturesHidden = not visible
	for _, f in ipairs(fixtures) do
		setFixtureOn(f, visible and not f.poppedOff, 1)
		for _, d in ipairs(f.model:GetDescendants()) do
			if d:IsA("BasePart") and d.Name ~= "Glow" then
				d.LocalTransparencyModifier = (visible and not f.hiddenCopy) and 0 or 1
			end
		end
		for _, g in ipairs(f.guis) do
			if f.hiddenCopy then
				g.Enabled = false
			end
		end
		if f.buzz then
			if visible and not f.poppedOff then
				f.buzz:Resume()
			else
				f.buzz:Pause()
			end
		end
	end
end

task.spawn(function()
	while folder.Parent do
		local target
		if killed() or ending() then
			target = 0
		elseif isSuppressed() then
			target = Config.DuckVolume
		elseif not onFloor1() then
			target = Config.OffFloorVolume
		else
			target = Run.ambience(Workspace:GetAttribute("SamDeliveries") or 0,
				Workspace:GetAttribute("RacKeyIssued") == true, jayDistance(), os.clock() < hushUntil)
		end
		target *= (Config.MasterVolume or 1)
		if math.abs(target - currentTarget) > 0.001 then
			currentTarget = target
			TweenService:Create(groupRoot, TweenInfo.new(Config.DuckFadeSeconds), { Volume = target }):Play()
		end
		setFixturesVisible(not killed())
		task.wait(0.2)
	end
end)

dprint("ready")
