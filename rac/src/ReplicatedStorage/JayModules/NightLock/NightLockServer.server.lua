-- Script (RunContext = Server): ReplicatedStorage/JayModules/NightLock/NightLockServer
-- Night lock (Gabe, Dec 16 2026; rb39 rewrite Dec 21 2026):
--   * Before ReplicatedStorage:GetAttribute("RacGameStarted") == true, this script does NOT touch Lighting,
--     does NOT disable any Light, and does NOT swap any Neon part. It passively indexes all non-exempt
--     Light / Neon / SurfaceGui / BillboardGui instances (+ DescendantAdded) so everything stays natively lit
--     throughout the intro flyover and bio cards.
--   * The instant RacGameStarted flips to true (at the single-signal blackout boom), this script applies the
--     exact pitch-black horror Lighting + NightLockAtmosphere and darkens every tracked instance in ONE tight
--     zero-yield loop, then holds horror Lighting for the rest of the session.
--   * Never touches the player's flashlight or EXIT signs. Horror mode only (Config.HorrorLightsOff ~= false).

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Config = require(ReplicatedStorage:WaitForChild("JayModules"):WaitForChild("Config"))
if Config.HorrorLightsOff == false then
	print("[NightLock] HorrorLightsOff = false, night lock not applied")
	return
end

local BLACK = Color3.new(0, 0, 0)
local TARGET = {
	ClockTime = 0,
	Brightness = 0, -- no sun / moon light, so nothing comes through windows or skylights
	Ambient = BLACK,
	OutdoorAmbient = BLACK,
	EnvironmentDiffuseScale = 0, -- sky doesn't light surfaces
	EnvironmentSpecularScale = 0,
	ExposureCompensation = -1.5, -- same as Config.HorrorLighting
	GlobalShadows = true,
	FogColor = BLACK,
	FogEnd = 100000,
	ShadowSoftness = 0.2,
}

local function gameStarted()
	return ReplicatedStorage:GetAttribute("RacGameStarted") == true
end

local function backupFolder()
	local b = ServerStorage:FindFirstChild("NightLockBackup")
	if not b then
		b = Instance.new("Folder")
		b.Name = "NightLockBackup"
		b.Parent = ServerStorage
	end
	return b
end

local applying = false
local function ensureNight()
	if applying then return end
	if not gameStarted() then return end -- rb39: RacIntro owns Lighting until RacGameStarted == true
	if workspace:GetAttribute("RacEndingActive") then return end
	applying = true
	for k, v in pairs(TARGET) do
		local ok, cur = pcall(function() return Lighting[k] end)
		if ok and cur ~= v then
			pcall(function() Lighting[k] = v end)
		end
	end
	-- Night sky: stars, tiny moon, no sun disc
	local sky = Lighting:FindFirstChild("NightLockSky")
	for _, c in ipairs(Lighting:GetChildren()) do
		if c:IsA("Sky") and c ~= sky then
			c.Parent = backupFolder()
		end
	end
	if not sky then
		sky = Instance.new("Sky")
		sky.Name = "NightLockSky"
		sky.Parent = Lighting
	end
	pcall(function()
		sky.SunAngularSize = 0
		sky.MoonAngularSize = 4
		sky.StarCount = 3000
		sky.CelestialBodiesShown = true
	end)
	-- Single authoritative Atmosphere named NightLockAtmosphere (adopt existing or create; park duplicates)
	local atm = Lighting:FindFirstChild("NightLockAtmosphere")
	for _, c in ipairs(Lighting:GetChildren()) do
		if c:IsA("Atmosphere") and c ~= atm then
			if atm == nil then
				c.Name = "NightLockAtmosphere"
				atm = c
			else
				c.Parent = backupFolder()
			end
		end
	end
	if not atm then
		atm = Instance.new("Atmosphere")
		atm.Name = "NightLockAtmosphere"
		atm.Parent = Lighting
	end
	atm.Density = 0.3
	atm.Offset = 0
	atm.Color = Color3.fromRGB(8, 10, 18)
	atm.Decay = BLACK
	atm.Glare = 0
	atm.Haze = 0
	-- Post effects must not brighten anything
	for _, c in ipairs(Lighting:GetChildren()) do
		if c:IsA("BloomEffect") or c:IsA("SunRaysEffect") then
			c.Parent = backupFolder()
		elseif c:IsA("ColorCorrectionEffect") then
			if c.Brightness > 0 then c.Brightness = 0 end
		end
	end
	applying = false
end

local function chainHas(inst, test)
	local cur = inst
	while cur and cur ~= game do
		if test(cur) then return true end
		cur = cur.Parent
	end
	return false
end

local function isFlashlight(inst)
	return chainHas(inst, function(c)
		return c.Name == "JayFlashlightBeam" or c.Name == "Held_Flashlight" or c.Name == "Held_Candle"
	end)
end

local function isExit(inst)
	return chainHas(inst, function(c)
		return string.find(string.lower(c.Name), "exit", 1, true) ~= nil
	end)
end

-- Passively tracked sets so blackout runs in one zero-yield loop (no workspace:GetDescendants() at boom)
local trackedLights = {}
local trackedNeon = {}
local trackedGuis = {}

local function track(inst)
	if inst:IsDescendantOf(Lighting) then return end
	if inst:FindFirstAncestor("RacEndingPlaza") then return end
	if isFlashlight(inst) then return end
	if inst:IsA("Light") then
		trackedLights[inst] = isExit(inst) and "exit" or "normal"
	elseif inst:IsA("BasePart") and inst.Material == Enum.Material.Neon then
		if not isExit(inst) then
			trackedNeon[inst] = true
		end
	elseif inst:IsA("SurfaceGui") or inst:IsA("BillboardGui") then
		if not isExit(inst) then
			trackedGuis[inst] = true
		end
	end
end

local function darkenLight(l, kind)
	if not l.Parent then trackedLights[l] = nil return end
	if kind == "exit" then
		l.Range = math.min(l.Range, 3)
		l.Brightness = math.min(l.Brightness, 0.3)
		l.Shadows = false
	elseif l.Enabled then
		if l:GetAttribute("NL_OrigEnabled") == nil then l:SetAttribute("NL_OrigEnabled", true) end
		l.Enabled = false
	end
end

local function darkenNeon(p)
	if not p.Parent then trackedNeon[p] = nil return end
	if p.Material == Enum.Material.Neon then
		if p:GetAttribute("NL_OrigMaterial") == nil then
			p:SetAttribute("NL_OrigMaterial", "Neon")
			p:SetAttribute("NL_OrigColor", p.Color)
		end
		p.Material = Enum.Material.SmoothPlastic
		p.Color = p.Color:Lerp(BLACK, 0.75)
	end
end

local function darkenGui(g)
	if not g.Parent then trackedGuis[g] = nil return end
	if g.LightInfluence < 1 then g.LightInfluence = 1 end
end

local function darkenAllTracked()
	if not gameStarted() then return end
	for l, kind in pairs(trackedLights) do darkenLight(l, kind) end
	for p in pairs(trackedNeon) do darkenNeon(p) end
	for g in pairs(trackedGuis) do darkenGui(g) end
end

local function handleOne(inst)
	track(inst)
	if not gameStarted() then return end
	local lKind = trackedLights[inst]
	if lKind then darkenLight(inst, lKind)
	elseif trackedNeon[inst] then darkenNeon(inst)
	elseif trackedGuis[inst] then darkenGui(inst) end
end

-- Initial passive index (does NOT darken while RacGameStarted ~= true)
for _, d in ipairs(workspace:GetDescendants()) do
	if d:IsA("Light") or d:IsA("BasePart") or d:IsA("SurfaceGui") or d:IsA("BillboardGui") then
		handleOne(d)
	end
end

local lockedOnce = false
local function activateNightLock()
	if not gameStarted() then return end
	ensureNight()
	darkenAllTracked()
	if not lockedOnce then
		lockedOnce = true
		print(("[NightLock] night locked on RacGameStarted: ClockTime %s, Brightness %s, Ambient %s, OutdoorAmbient %s, EnvDiffuse %s, Exposure %s"):format(
			tostring(Lighting.ClockTime), tostring(Lighting.Brightness), tostring(Lighting.Ambient),
			tostring(Lighting.OutdoorAmbient), tostring(Lighting.EnvironmentDiffuseScale), tostring(Lighting.ExposureCompensation)))
	end
end

if gameStarted() then
	activateNightLock()
else
	print("[NightLock] server: standing down until RacGameStarted = true (map stays lit for intro)")
end

ReplicatedStorage:GetAttributeChangedSignal("RacGameStarted"):Connect(function()
	if gameStarted() then activateNightLock() end
end)

local function reassert()
	if not applying and gameStarted() then task.defer(ensureNight) end
end
for k in pairs(TARGET) do
	pcall(function() Lighting:GetPropertyChangedSignal(k):Connect(reassert) end)
end
Lighting.ChildAdded:Connect(reassert)
Lighting.ChildRemoved:Connect(reassert)

workspace.DescendantAdded:Connect(function(d)
	if d:IsA("Light") or d:IsA("BasePart") or d:IsA("SurfaceGui") or d:IsA("BillboardGui") then
		task.defer(handleOne, d)
	end
end)
workspace.DescendantRemoving:Connect(function(d)
	trackedLights[d] = nil
	trackedNeon[d] = nil
	trackedGuis[d] = nil
end)

-- Post-game safety net (stands down completely until RacGameStarted == true)
task.spawn(function()
	while true do
		task.wait(2)
		if gameStarted() then
			ensureNight()
			darkenAllTracked()
		end
	end
end)
