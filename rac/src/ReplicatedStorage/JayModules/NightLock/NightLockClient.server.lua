-- Script (RunContext = Client): ReplicatedStorage/JayModules/NightLock/NightLockClient
-- rb39 rewrite (Dec 21 2026):
--   * Strictly gated on ReplicatedStorage:GetAttribute("RacGameStarted") == true.
--   * Before RacGameStarted == true, this script NEVER touches Lighting, NEVER disables lights, and NEVER
--     swaps Neon. It passively tracks Light / Neon / SurfaceGui / BillboardGui instances.
--   * The instant RacGameStarted flips to true (at the blackout boom), it applies horror Lighting and
--     darkens every tracked instance in ONE tight zero-yield loop (zero workspace:GetDescendants() at boom).
--   * Never touches the player's flashlight (JayFlashlightBeam / Held_Flashlight) or EXIT signs.

local Lighting = game:GetService("Lighting")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

if not RunService:IsClient() then return end
local Config = require(ReplicatedStorage:WaitForChild("JayModules"):WaitForChild("Config"))
if Config.HorrorLightsOff == false then return end

local Players = game:GetService("Players")
local nvPlayer = Players.LocalPlayer
local nvLogged = nil
local function nightVisionOn()
	return nvPlayer ~= nil and nvPlayer:GetAttribute("RacNightVision") == true
end

local BLACK = Color3.new(0, 0, 0)
local function gameStarted()
	return ReplicatedStorage:GetAttribute("RacGameStarted") == true
end

local TARGET = {
	ClockTime = 0,
	Brightness = 0,
	Ambient = BLACK,
	OutdoorAmbient = BLACK,
	EnvironmentDiffuseScale = 0,
	EnvironmentSpecularScale = 0,
	GlobalShadows = true,
}

local applying = false
local function ensureNight()
	if applying then return end
	if not gameStarted() then return end -- rb39: RacIntro owns client Lighting until RacGameStarted == true
	if workspace:GetAttribute("RacEndingActive") then return end
	applying = true
	local nv = nightVisionOn()
	for k, v in pairs(TARGET) do
		if nv and (k == "Ambient" or k == "OutdoorAmbient") then
			continue -- rb62: Brady Ruth night vision owns these on this client
		end
		local ok, cur = pcall(function() return Lighting[k] end)
		if ok and cur ~= v then pcall(function() Lighting[k] = v end) end
	end
	if not nv and Lighting.ExposureCompensation > -1.5 then Lighting.ExposureCompensation = -1.5 end
	for _, c in ipairs(Lighting:GetChildren()) do
		if c:IsA("BloomEffect") or c:IsA("SunRaysEffect") then
			if c.Enabled then c.Enabled = false end
		elseif c:IsA("ColorCorrectionEffect") and c.Brightness > 0 then
			c.Brightness = 0
		elseif c:IsA("Atmosphere") then
			if c.Glare ~= 0 then c.Glare = 0 end
			if c.Haze ~= 0 then c.Haze = 0 end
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
		return c.Name == "JayFlashlightBeam" or c.Name == "Held_Flashlight" or c.Name == "Held_Candle" or c:IsA("Camera")
	end)
end
local function isExit(inst)
	return chainHas(inst, function(c) return string.find(string.lower(c.Name), "exit", 1, true) ~= nil end)
end

local trackedLights = {}
local trackedGlows = {}
local trackedGuis = {}

local function track(inst)
	if inst:IsDescendantOf(Lighting) then return end
	if inst:FindFirstAncestor("RacEndingPlaza") then return end
	if isFlashlight(inst) or isExit(inst) then return end
	if inst:IsA("Light") then
		trackedLights[inst] = true
	elseif inst:IsA("BasePart") then
		if inst.Material == Enum.Material.Neon or inst:GetAttribute("NL_OrigMaterial") == "Neon" then
			if inst:FindFirstAncestor("RacAtmosphere_Client") or inst:FindFirstAncestor("RacAtmosphere") then
				if inst:GetAttribute("NL_OrigMaterial") == nil then inst:SetAttribute("NL_OrigMaterial", "Neon") end
				trackedGlows[inst] = true
			end
		end
	elseif inst:IsA("SurfaceGui") or inst:IsA("BillboardGui") then
		if inst:FindFirstAncestor("RacAtmosphere_Client") or inst:FindFirstAncestor("RacAtmosphere") then
			trackedGuis[inst] = true
		end
	end
end

local function darkenLight(l)
	if not l.Parent then trackedLights[l] = nil return end
	if l.Enabled then l.Enabled = false end
end
local function darkenGlow(p)
	if not p.Parent then trackedGlows[p] = nil return end
	if p.Material == Enum.Material.Neon then p.Material = Enum.Material.SmoothPlastic end
end
local function darkenGui(g)
	if not g.Parent then trackedGuis[g] = nil return end
	if g.LightInfluence < 1 then g.LightInfluence = 1 end
end

local function darkenOne(inst)
	track(inst)
	if not gameStarted() then return end
	if trackedLights[inst] then darkenLight(inst)
	elseif trackedGlows[inst] then darkenGlow(inst)
	elseif trackedGuis[inst] then darkenGui(inst) end
end

local function darkenAllTracked()
	if not gameStarted() then return end
	for l in pairs(trackedLights) do darkenLight(l) end
	for p in pairs(trackedGlows) do darkenGlow(p) end
	for g in pairs(trackedGuis) do darkenGui(g) end
end

-- Initial passive index (does NOT touch Lighting or lights while RacGameStarted ~= true)
for _, d in ipairs(workspace:GetDescendants()) do
	if d:IsA("Light") or d:IsA("BasePart") or d:IsA("SurfaceGui") or d:IsA("BillboardGui") then
		darkenOne(d)
	end
end
if gameStarted() then ensureNight() end

for k in pairs(TARGET) do
	pcall(function()
		Lighting:GetPropertyChangedSignal(k):Connect(function()
			if not applying and gameStarted() then task.defer(ensureNight) end
		end)
	end)
end
Lighting.ChildAdded:Connect(function()
	if gameStarted() then task.defer(ensureNight) end
end)

-- Same-frame activation on the single authoritative RacGameStarted signal
ReplicatedStorage:GetAttributeChangedSignal("RacGameStarted"):Connect(function()
	if gameStarted() then
		ensureNight()
		darkenAllTracked()
	end
end)

workspace.DescendantAdded:Connect(function(d)
	if d:IsA("Light") or d:IsA("BasePart") or d:IsA("SurfaceGui") or d:IsA("BillboardGui") then
		task.defer(darkenOne, d)
	end
end)
workspace.DescendantRemoving:Connect(function(d)
	trackedLights[d] = nil
	trackedGlows[d] = nil
	trackedGuis[d] = nil
end)

-- rb62: Brady Ruth night vision (drinker's client only). Step aside while LocalPlayer RacNightVision == true;
-- when it goes false/nil, put the dark values back immediately.
if nvPlayer then
	local function onNightVisionChanged()
		local on = nightVisionOn()
		if on == nvLogged then return end
		nvLogged = on
		print("NIGHTLOCK|nightvision=" .. (on and "on" or "off"))
		if not on then
			ensureNight()
		end
	end
	nvPlayer:GetAttributeChangedSignal("RacNightVision"):Connect(onNightVisionChanged)
	if nightVisionOn() then onNightVisionChanged() end
end

-- Post-game safety net (stands down completely until RacGameStarted == true)
task.spawn(function()
	while true do
		task.wait(0.5)
		if gameStarted() then
			ensureNight()
			darkenAllTracked()
		end
	end
end)
