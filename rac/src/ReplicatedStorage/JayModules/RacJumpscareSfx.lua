-- ModuleScript: ReplicatedStorage/JayModules/RacJumpscareSfx  (added by Grok Bot, Dec 17 2026)
-- Shared client-side jumpscare sound helper (Gabe 8:49 AM: "Add noises for all of the jump scares").
-- Plays layered, preloaded Sound copies through SoundService:PlayLocalSound, so only this player hears them,
-- and destroys every copy when it ends (or after a time limit), so nothing leaks.
-- All IDs are Pro Sound Effects library sounds published on Roblox (IsPublicDomain = true on
-- economy.roblox.com .../details), checked Dec 17 2026. The catch scream 9114826037 is never used.
-- Log tag: JUMPSCARE_SFX|...

local SoundService = game:GetService("SoundService")
local ContentProvider = game:GetService("ContentProvider")

local J = {}

J.IDS = {
	RatScreech = 9118055004, -- "Rat Squeaks 10 (SFX)": whining squeals, harsh screeching, hissing, 1.5 s
	CreatureShriek = 9113988323, -- "Creature Vocal Pterodactyl Death Shriek 5 (SFX)", 1.4 s
	RobotScream = 9118307005, -- "Robot Screams Intense Screeching Blasts 1 (SFX)": harsh metallic roar, 2.8 s
	HighShriek = 9118187466, -- "Ripping Screams Short High Pitch Shrieks 5 (SFX)", 3.5 s
	FemaleScream = 9114397739, -- "Female Scream Woman Screams Hysterically 1 (SFX)", 6.9 s
	KnifeStab = 9116197520, -- "Knife Stab 1 (SFX)": gushy, wet, fleshy, 0.6 s
	FleshStab = 9114486900, -- "Flesh Stab 1 (SFX)": wet, with knife, 1.0 s
	LockerSlam = 9126003568, -- "Steel Lockers Light Opens Closes Bigger Slam (SFX)" (already used by the NE2 jumpscare)
}

local function log(msg) print("JUMPSCARE_SFX| " .. msg) end
J.log = log

local groups = {}
-- one SoundGroup per scare, with optional effects: { distortion = 0.5, pitch = 1.1, eq = {low, mid, high}, reverb = {...} }
function J.group(name, fx)
	if groups[name] and groups[name].Parent then return groups[name] end
	local g = Instance.new("SoundGroup")
	g.Name = name
	g.Volume = 1
	fx = fx or {}
	if fx.distortion then
		local d = Instance.new("DistortionSoundEffect"); d.Name = name .. "Distortion"; d.Level = fx.distortion; d.Parent = g
	end
	if fx.pitch then
		local p = Instance.new("PitchShiftSoundEffect"); p.Name = name .. "Pitch"; p.Octave = fx.pitch; p.Parent = g
	end
	if fx.eq then
		local e = Instance.new("EqualizerSoundEffect"); e.Name = name .. "Eq"
		e.LowGain, e.MidGain, e.HighGain = fx.eq[1], fx.eq[2], fx.eq[3]; e.Parent = g
	end
	if fx.reverb then
		local r = Instance.new("ReverbSoundEffect"); r.Name = name .. "Reverb"
		r.DecayTime = fx.reverb.decay or 1.2; r.WetLevel = fx.reverb.wet or -6; r.DryLevel = 0; r.Parent = g
	end
	g.Parent = SoundService
	groups[name] = g
	return g
end

-- layers: { { name=, id=, vol=, speed=, delay=, maxLen=, offset= }, ... }
function J.preload(scare, layers)
	task.spawn(function()
		local list = {}
		for _, L in ipairs(layers) do
			local s = Instance.new("Sound")
			s.SoundId = "rbxassetid://" .. tostring(L.id)
			table.insert(list, s)
		end
		pcall(function() ContentProvider:PreloadAsync(list) end)
		local parts = {}
		for i, s in ipairs(list) do
			table.insert(parts, ("%s=%d loaded=%s len=%.2f"):format(layers[i].name, layers[i].id, tostring(s.IsLoaded), s.TimeLength))
			s:Destroy()
		end
		log(scare .. " init | " .. table.concat(parts, " | "))
	end)
end

local function playOne(scare, L, group)
	local s = Instance.new("Sound")
	s.Name = "JumpscareSfx_" .. scare .. "_" .. L.name
	s.SoundId = "rbxassetid://" .. tostring(L.id)
	s.Volume = L.vol or 1
	s.PlaybackSpeed = L.speed or 1
	if group then s.SoundGroup = group end
	s.Parent = SoundService
	if L.offset then s.TimePosition = L.offset end
	local done = false
	local function cleanup()
		if done then return end
		done = true
		pcall(function() s:Stop() end)
		s:Destroy()
	end
	s.Ended:Connect(cleanup)
	local ok = pcall(function() SoundService:PlayLocalSound(s) end)
	task.delay(L.maxLen or 6, cleanup)
	return ok, s
end

function J.play(scare, layers, group)
	local names = {}
	for _, L in ipairs(layers) do
		local function go()
			local ok, s = playOne(scare, L, group)
			log(("%s play %s id=%d vol=%.1f speed=%.2f loaded=%s ok=%s"):format(scare, L.name, L.id, L.vol or 1, L.speed or 1,
				tostring(s and s.IsLoaded), tostring(ok)))
		end
		if L.delay and L.delay > 0 then task.delay(L.delay, go) else go() end
		table.insert(names, L.name)
	end
	log(scare .. " triggered: " .. table.concat(names, ", "))
end

return J
