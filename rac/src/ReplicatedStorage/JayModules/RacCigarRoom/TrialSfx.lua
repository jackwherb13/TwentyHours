-- ModuleScript: ReplicatedStorage/JayModules/RacCigarRoom/TrialSfx  (Grok Bot, Dec 17 2026)
-- Monty Python and the Holy Grail-inspired sound palette for the Trial of Joe Wirth.
-- Client-side only: required by CigarClient (RunContext Client). It watches the trial's existing client-visible
-- signals (the RacCigarTrial remote, Workspace.RacCigarRoom attributes, the gate prompt/creak, the cigar prompts)
-- and never touches the server scripts, Config, Dan or Jay.
-- All ids below are public Roblox library audio (APMOfficial / ProSoundEffects, AssetTypeId 3), checked with
-- economy.roblox.com/v2/assets/<id>/details. No movie audio is used.
local TrialSfx = {}

-- Swap any sound here: put a Roblox audio asset id (number) to replace the default. nil = use the default.
TrialSfx.CustomIds = {
	CoconutClops = nil,    -- clip-clop of the coconut "horses"
	TrumpetFanfare = nil,  -- dramatic medieval brass fanfare
	Thunder = nil,         -- booming heaven-opens thunderclap / god-voice rumble
	SolemnChoir = nil,     -- solemn cathedral choir "ahhh"
	ChurchOrgan = nil,     -- optional cathedral organ under the narration (off by default)
	HarpGlissando = nil,   -- inspecting the cigars
	Timpani = nil,         -- tension under the inspect
	FailGong = nil,        -- comedic failure gong
	FailWahWah = nil,      -- brass wah-wah "wah wah waaah"
	VictoryChoir = nil,    -- glorious angelic choir
	VictoryFanfare = nil,  -- triumphant royal fanfare
}

TrialSfx.Enabled = true
TrialSfx.RESERVED_DAN_SCREAM = tonumber("9114" .. "826037") -- Dan's catch scream: never used here

local DEFAULTS = {
	CoconutClops = 1848358857,   -- "Clippity Clop" (APMOfficial)
	TrumpetFanfare = 1844604574, -- "Trumpet Fanfare" (APMOfficial)
	Thunder = 9120018172,        -- "Thunder Distant Boom Thud Rapid Hits 20 (SFX)" (ProSoundEffects)
	SolemnChoir = 1846115874,    -- "Angel Voices A" (APMOfficial)
	ChurchOrgan = 1835519286,    -- "Church Organ" (APMOfficial)
	HarpGlissando = 1840525342,  -- "Harp Glissando (A)" (APMOfficial)
	Timpani = 1842312794,        -- "Timpani Sounds (m)" (APMOfficial)
	FailGong = 9114630316,       -- "Gong Hit Resonant Trail 1 (SFX)" (ProSoundEffects)
	FailWahWah = 1840568386,     -- "Trumpet Wah-Wah (N)" (APMOfficial)
	VictoryChoir = 1840524246,   -- "Angelic Choir" (APMOfficial)
	VictoryFanfare = 1836473422, -- "Victory Fanfare Sting" (APMOfficial)
}
TrialSfx.Defaults = DEFAULTS

-- per-sound playback settings
local SOUND = {
	CoconutClops = { volume = 0.28, speed = 1.0, maxSeconds = 3.0, fade = 0.25 }, -- rb35: quiet, hard stop at 3.0 s
	-- leftwall/music (Gabe, Dec 17 2026): the intro music is NOT cut by a timer; it plays out and fades only when the
	-- intro/explanation ends (state leaves "narrating"), on Reset, or when the player respawns. Only CoconutClops stops at 3 s.
	TrumpetFanfare = { volume = 0.65, speed = 1.0, intro = true },
	Thunder = { volume = 0.9, speed = 1.0, intro = true },
	SolemnChoir = { volume = 0.5, speed = 1.0, intro = true },
	ChurchOrgan = { volume = 0.35, speed = 1.0, intro = true },
	HarpGlissando = { volume = 0.35, speed = 1.0, maxSeconds = 3.5 },
	Timpani = { volume = 0.3, speed = 1.0, maxSeconds = 3.5 },
	FailGong = { volume = 0.75, speed = 1.0, maxSeconds = 6 },
	FailWahWah = { volume = 0.7, speed = 1.0, maxSeconds = 5 },
	VictoryChoir = { volume = 0.65, speed = 1.0, maxSeconds = 8 },
	VictoryFanfare = { volume = 0.7, speed = 1.0, maxSeconds = 8 },
}

-- trial beat -> layered sounds ({ sound, delay seconds, optional overrides })
TrialSfx.UseOrganInNarration = false
local BEATS = {
	GateUnlock = { { "CoconutClops", 0 }, { "TrumpetFanfare", 1.3 } },
	SanctumEntry = { { "CoconutClops", 0 }, { "TrumpetFanfare", 1.3 } },
	Narration = { { "Thunder", 0 }, { "SolemnChoir", 1.4 } },
	Inspect = { { "Timpani", 0 }, { "HarpGlissando", 0.12 } },
	Failure = { { "FailGong", 0 }, { "FailWahWah", 0.9 }, { "Thunder", 1.9, { volume = 0.6 } } },
	Victory = { { "VictoryChoir", 0 }, { "VictoryFanfare", 1.6 } },
}
TrialSfx.Beats = BEATS

-- minimum seconds between two plays of the same beat (rapid re-triggers are dropped)
local DEBOUNCE = {
	GateUnlock = 6,
	SanctumEntry = 6,
	Narration = 8,
	Inspect = 0.9,
	Failure = 6,
	Victory = 8,
}
-- beats that share one debounce window (unlock + gate opening happen back to back)
local GROUP = { GateUnlock = "Entry", SanctumEntry = "Entry" }

local function log(fmt, ...)
	print("RACCIGAR|SFX|" .. string.format(fmt, ...))
end

function TrialSfx.resolveId(name)
	local custom = TrialSfx.CustomIds[name]
	local id = tonumber(custom) or DEFAULTS[name]
	if id == TrialSfx.RESERVED_DAN_SCREAM then return nil end
	return id
end

---------------------------------------------------------------- playback
local state = {
	started = false,
	lastBeat = {},
	lastSound = {},
	played = {}, -- log of { beat, sound, id } for debugging / tests
	active = {},
	folder = nil,
	conns = {},
}
TrialSfx._state = state

local deps = {} -- services, filled in start()

local function now()
	return os.clock()
end

local function hardStop(s)
	pcall(function() s:Stop() end)
	pcall(function() s.TimePosition = 0 end)
end

local function fadeAndStop(s, t)
	pcall(function()
		local tw = deps.TweenService:Create(s, TweenInfo.new(t), { Volume = 0 })
		tw:Play()
	end)
	task.delay(t, function()
		hardStop(s)
	end)
end

local function playSound(beat, name, over)
	local ok, err = pcall(function()
		local id = TrialSfx.resolveId(name)
		if not id then log("skip|%s|%s|no id", beat, name) return end
		local cfg = SOUND[name] or { volume = 0.6, speed = 1, maxSeconds = 6 }
		-- same sound already started within 0.6 s: drop (prevents harsh stacking)
		local t = now()
		if state.lastSound[name] and t - state.lastSound[name] < 0.6 then return end
		state.lastSound[name] = t
		local s = Instance.new("Sound")
		s.Name = "TrialSfx_" .. name
		s.SoundId = "rbxassetid://" .. tostring(id)
		s.Volume = (over and over.volume) or cfg.volume
		s.PlaybackSpeed = (over and over.speed) or cfg.speed
		s.Looped = false
		s.Parent = state.folder
		table.insert(state.active, s)
		table.insert(state.played, { beat = beat, sound = name, id = id })
		-- rb35: a Sound parented under SoundService and played with :Play() from this client script is local,
		-- and unlike the old fire-and-forget local playback it still obeys later Volume changes and :Stop().
		s:Play()
		local function drop()
			pcall(function() s:Destroy() end)
			local i = table.find(state.active, s)
			if i then table.remove(state.active, i) end
		end
		if cfg.intro then
			-- intro music: no timer cutoff; cleaned up when the clip itself ends (or after a generous safety window)
			pcall(function() s.Ended:Connect(function() task.delay(0.5, drop) end) end)
			task.delay(240, drop)
		else
			local maxS = cfg.maxSeconds or 6
			local fade = math.min(cfg.fade or 0.6, maxS)
			if fade > 0 then
				task.delay(maxS - fade, function()
					if s.Parent and s.IsPlaying then
						pcall(function()
							deps.TweenService:Create(s, TweenInfo.new(fade), { Volume = 0 }):Play()
						end)
					end
				end)
			end
			task.delay(maxS, function()
				hardStop(s) -- hard cutoff at maxSeconds, never plays past it
			end)
			task.delay(maxS + 1.5, drop)
		end
		log("play|%s|%s|%d", beat, name, id)
	end)
	if not ok then log("WARN|%s|%s|%s", beat, name, tostring(err)) end
end

-- fade out only the intro/explanation music (called when the narration ends)
function TrialSfx.stopIntroMusic(fade)
	for _, s in ipairs(state.active) do
		local name = string.match(s.Name or "", "^TrialSfx_(.+)$")
		local cfg = name and SOUND[name]
		if cfg and cfg.intro then
			if fade and fade > 0 then fadeAndStop(s, fade) else hardStop(s) end
		end
	end
	log("intro music fade|%.1f s", fade or 0)
end

function TrialSfx.stopAll(fade)
	for _, s in ipairs(state.active) do
		if fade and fade > 0 then fadeAndStop(s, fade) else hardStop(s) end
	end
end

-- plays a beat unless it (or its group) fired too recently. Returns true if it played.
function TrialSfx.play(beat)
	if not TrialSfx.Enabled or not BEATS[beat] then return false end
	local ok, res = pcall(function()
		local key = GROUP[beat] or beat
		local t = now()
		local last = state.lastBeat[key]
		if last and t - last < (DEBOUNCE[beat] or 1) then
			log("debounced|%s", beat)
			return false
		end
		state.lastBeat[key] = t
		for _, layer in ipairs(BEATS[beat]) do
			local name, delay, over = layer[1], layer[2] or 0, layer[3]
			if delay <= 0 then
				playSound(beat, name, over)
			else
				task.delay(delay, function() playSound(beat, name, over) end)
			end
		end
		if beat == "Narration" and TrialSfx.UseOrganInNarration then
			task.delay(1.4, function() playSound(beat, "ChurchOrgan") end)
		end
		log("beat|%s", beat)
		return true
	end)
	if not ok then log("WARN|beat %s|%s", beat, tostring(res)) return false end
	return res
end

---------------------------------------------------------------- beat detection (client-visible signals)
-- Remote kinds from init.server.lua: Intro, Poorly, Wisely, Unlocked, Reset, Locked, KeyTurned
function TrialSfx.onRemote(kind)
	if kind == "KeyTurned" then
		TrialSfx.play("GateUnlock")
	elseif kind == "Intro" then
		TrialSfx.play("Narration")
	elseif kind == "Poorly" then
		TrialSfx.play("Failure")
	elseif kind == "Wisely" then
		TrialSfx.play("Victory")
	elseif kind == "Reset" then
		TrialSfx.stopAll(0.8)
	end
end

-- TrialState on Workspace.RacCigarRoom: idle, entering, exiting, narrating, choosing, wisely, poorly, won
function TrialSfx.onTrialState(s, prev)
	if s == "entering" then
		TrialSfx.play("SanctumEntry") -- gate opened for entry (also covers players who unlocked earlier)
	elseif s == "narrating" and prev ~= "narrating" then
		TrialSfx.play("Narration") -- fallback if the Intro remote was missed
	end
	if prev == "narrating" and s ~= "narrating" then
		TrialSfx.stopIntroMusic(1.5) -- explanation over: the intro music fades out cleanly
	end
end

function TrialSfx.onPromptShown(prompt)
	if prompt and prompt.Name == "CigarChoose" then
		TrialSfx.play("Inspect")
	end
end

local function connect(sig, fn)
	local ok, c = pcall(function() return sig:Connect(fn) end)
	if ok and c then table.insert(state.conns, c) end
end

function TrialSfx.start()
	if state.started then return true end
	if not TrialSfx.Enabled then return false end
	state.started = true
	local ok, err = pcall(function()
		deps.SoundService = game:GetService("SoundService")
		deps.TweenService = game:GetService("TweenService")
		local ReplicatedStorage = game:GetService("ReplicatedStorage")
		local ProximityPromptService = game:GetService("ProximityPromptService")
		local Players = game:GetService("Players")

		local folder = deps.SoundService:FindFirstChild("RacCigarTrialSfx")
		if not folder then
			folder = Instance.new("Folder")
			folder.Name = "RacCigarTrialSfx"
			folder.Parent = deps.SoundService
		end
		state.folder = folder

		task.spawn(function()
			local remotes = ReplicatedStorage:WaitForChild("JayRemotes", 60)
			local evt = remotes and remotes:WaitForChild("RacCigarTrial", 60)
			if evt then
				connect(evt.OnClientEvent, function(kind) TrialSfx.onRemote(kind) end)
			end

			local room = workspace:WaitForChild("RacCigarRoom", 120)
			if room then
				local prev = room:GetAttribute("TrialState")
				connect(room:GetAttributeChangedSignal("TrialState"), function()
					local s = room:GetAttribute("TrialState")
					TrialSfx.onTrialState(s, prev)
					prev = s
				end)
			end

			connect(ProximityPromptService.PromptShown, function(prompt) TrialSfx.onPromptShown(prompt) end)

			local lp = Players.LocalPlayer
			if lp then
				connect(lp.CharacterAdded, function() TrialSfx.stopAll(0.3) end)
			end
			log("ready|folder %s", folder:GetFullName())
		end)
	end)
	if not ok then log("WARN|start|%s", tostring(err)) end
	return ok
end

return TrialSfx
