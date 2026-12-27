-- ModuleScript: ReplicatedStorage/JayModules/RacEnding/Music
-- Ewok-victory-style celebration music for the RAC ending (Gabe, Dec 17 2026): festive hand-drum / tom bounce,
-- a shaker, a warm bouncing bass, a marimba off-beat and a cheerful pentatonic flute melody.
-- Locked to the dance BPM and the shared beat epoch, so every client hears the downbeat when the dancers hit it.
--   * Config.Music.CustomSoundId ~= ""  -> plays that uploaded Sound on loop instead.
--   * otherwise: a real-time synth on Roblox's Audio API (AudioOscillator -> AudioFilter -> AudioFader -> AudioDeviceOutput),
--     falling back to built-in rbxasset:// sounds re-pitched with PlaybackSpeed, and finally to silence.
-- Every engine call is wrapped in pcall: the music can never break the ending.

local Music = {}
Music.__index = Music

local SoundService = game:GetService("SoundService")
local Players = game:GetService("Players")

---------------------------------------------------------------- the song (one sixteenth per entry, 4 bars = 64 steps)
-- MIDI notes, 0 = rest. Key of C major pentatonic, bouncy like the Ewok celebration.
local _ = 0
Music.LEAD = {
	67, _, 69, _, 72, _, _, 69, 67, _, 64, _, 67, _, _, _,
	69, _, 72, _, 74, _, 72, _, 69, _, 67, _, 64, _, _, _,
	67, _, 69, _, 72, _, _, 74, 76, _, 74, _, 72, _, 69, _,
	67, _, 64, _, 62, _, 64, _, 60, _, _, _, 72, _, 74, _,
}
-- answer phrase every other time round (8 bars total feel)
Music.LEAD_B = {
	76, _, 74, _, 72, _, 74, _, 76, _, _, 79, 76, _, _, _,
	74, _, 72, _, 69, _, 72, _, 74, _, 76, _, 74, _, _, _,
	72, _, 74, _, 76, _, 79, _, 81, _, 79, _, 76, _, 74, _,
	72, _, 69, _, 67, _, 69, _, 72, _, _, _, _, _, _, _,
}
Music.BASS_ROOTS = { 36, 41, 45, 43 } -- C, F, A, G
Music.CHORDS = { { 60, 64, 67 }, { 60, 65, 69 }, { 57, 60, 64 }, { 55, 59, 62 } }
-- drums per sixteenth within a bar: K = low hand-drum, T = high tom, t = mid tom
Music.DRUMS = { "K", _, _, _, "t", _, "T", _, "K", _, "K", _, "t", _, "T", "T" }

local function freq(m) return 440 * 2 ^ ((m - 69) / 12) end
Music.freq = freq

---------------------------------------------------------------- engine helpers
local function try(fn, ...)
	local ok, res = pcall(fn, ...)
	if ok then return res end
	return nil
end
local function setProp(inst, k, v) return pcall(function() (inst :: any)[k] = v end) end
local function enumItem(enumName, item)
	return try(function() return (Enum :: any)[enumName][item] end)
end

local function wire(parent, from, to)
	local w = try(Instance.new, "Wire")
	if not w then return nil end
	setProp(w, "SourceInstance", from)
	setProp(w, "TargetInstance", to)
	w.Parent = parent
	return w
end

---------------------------------------------------------------- construction
function Music.new(Config, epoch)
	local self = setmetatable({}, Music)
	local M = Config.Music
	self.cfg = M
	self.beat = 60 / Config.BPM
	self.epoch = epoch or 0
	self.muted = false
	self.master = 0 -- current master gain (fades)
	self.fadeStart = nil
	self.lastStep = nil
	self.stepsPlayed = 0
	self.voices = {}
	self.mode = "none"
	local folder = Instance.new("Folder")
	folder.Name = "RacEndingMusic"
	folder.Parent = SoundService
	self.folder = folder
	if type(M.CustomSoundId) == "string" and M.CustomSoundId ~= "" and self:_buildCustom() then
		self.mode = "custom"
	elseif M.UseSynth ~= false and self:_buildSynth() then
		self.mode = "synth"
	elseif self:_buildSamples() then
		self.mode = "samples"
	end
	return self
end

function Music:_buildCustom()
	local s = try(Instance.new, "Sound")
	if not s then return false end
	local id = self.cfg.CustomSoundId
	if tonumber(id) then id = "rbxassetid://" .. id end
	setProp(s, "Name", "CustomTrack")
	setProp(s, "SoundId", id)
	setProp(s, "Looped", true)
	setProp(s, "Volume", 0)
	s.Parent = self.folder
	self.custom = s
	return true
end

-- synth voice: Oscillator -> Filter -> Fader(envelope) -> master Fader -> DeviceOutput
function Music:_buildSynth()
	local ok = pcall(function()
		local out = Instance.new("AudioDeviceOutput")
		out.Name = "Output"
		pcall(function() out.Player = Players.LocalPlayer end)
		out.Parent = self.folder
		local master = Instance.new("AudioFader")
		master.Name = "Master"
		master.Volume = 0
		master.Parent = self.folder
		assert(wire(self.folder, master, out), "no Wire")
		self.out, self.masterFader = out, master
		local function voice(name, waveform, filterType, cutoff, q)
			local osc = assert(try(Instance.new, "AudioOscillator"), "Oscillator unavailable")
			osc.Name = name .. "Osc"
			local wf = enumItem("AudioWaveform", waveform) or enumItem("AudioWaveform", "Sine")
			if wf then setProp(osc, "Waveform", wf) end
			setProp(osc, "Frequency", 220)
			setProp(osc, "Amplitude", 1)
			setProp(osc, "Playing", true)
			osc.Parent = self.folder
			local src = osc
			if filterType then
				local f = Instance.new("AudioFilter")
				f.Name = name .. "Filter"
				local ft = enumItem("AudioFilterType", filterType)
				if ft then setProp(f, "FilterType", ft) end
				setProp(f, "Frequency", cutoff)
				setProp(f, "Q", q or 0.8)
				f.Parent = self.folder
				wire(self.folder, osc, f)
				src = f
			end
			local env = Instance.new("AudioFader")
			env.Name = name .. "Env"
			env.Volume = 0
			env.Parent = self.folder
			wire(self.folder, src, env)
			wire(self.folder, env, master)
			pcall(function() osc:Play() end)
			local v = { osc = osc, env = env, level = 0, peak = 0, start = -1, decay = 0.2, attack = 0.01, f0 = 220, f1 = 220, sweep = 0 }
			self.voices[name] = v
			return v
		end
		voice("Lead", "Triangle", "Lowpass", 3200, 0.7)
		voice("Lead2", "Sine", nil) -- octave shimmer for the flute
		voice("Marimba", "Sine", nil)
		voice("Bass", "Triangle", "Lowpass", 700, 0.9)
		voice("Drum", "Sine", "Lowpass", 400, 0.7)
		voice("Tom", "Sine", "Lowpass", 900, 0.7)
		voice("Shaker", "Noise", "Highpass", 6500, 0.7)
	end)
	if not ok then
		self.folder:ClearAllChildren()
		self.out, self.masterFader = nil, nil
		self.voices = {}
		return false
	end
	return true
end

-- fallback: built-in client sounds re-pitched per note
local SAMPLES = {
	Lead = { id = "rbxasset://sounds/electronicpingshort.wav", base = 72, vol = 0.35 },
	Bass = { id = "rbxasset://sounds/electronicpingshort.wav", base = 72, vol = 0.3 },
	Drum = { id = "rbxasset://sounds/action_footsteps_plastic.mp3", base = 60, vol = 0.9 },
	Tom = { id = "rbxasset://sounds/action_footsteps_plastic.mp3", base = 60, vol = 0.6 },
	Shaker = { id = "rbxasset://sounds/clickfast.wav", base = 60, vol = 0.12 },
}
function Music:_buildSamples()
	local ok = pcall(function()
		for name, s in pairs(SAMPLES) do
			local snd = Instance.new("Sound")
			snd.Name = name .. "Sample"
			snd.SoundId = s.id
			snd.Volume = 0
			snd.Parent = self.folder
			self.voices[name] = { sound = snd, base = s.base, vol = s.vol }
		end
	end)
	return ok
end

---------------------------------------------------------------- playback
function Music:startFade(at)
	self.fadeStart = at
	if self.custom then pcall(function() self.custom:Play() end) end
end

function Music:setMuted(m)
	self.muted = m and true or false
end
function Music:toggleMute()
	self:setMuted(not self.muted)
	return self.muted
end

function Music:_note(name, midi, peak, decay, sweepTo)
	local v = self.voices[name]
	if not v then return end
	if v.sound then
		-- sample fallback
		local rate = 2 ^ ((midi - v.base) / 12)
		setProp(v.sound, "PlaybackSpeed", rate)
		setProp(v.sound, "Volume", v.vol * peak * self.master)
		pcall(function() v.sound.TimePosition = 0; v.sound:Play() end)
		return
	end
	v.f0 = freq(midi)
	v.f1 = sweepTo and freq(sweepTo) or v.f0
	v.peak = peak
	v.decay = decay
	v.start = self.now or 0
	setProp(v.osc, "Frequency", v.f0)
end

function Music:_trigger(step)
	local bar = (step // 16) % 4 + 1
	local s = step % 16 + 1
	local idx = (step % 64) + 1
	local lead = ((step // 64) % 2 == 1) and Music.LEAD_B or Music.LEAD
	local n = lead[idx]
	if n and n > 0 then
		self:_note("Lead", n, 0.32, 0.32)
		self:_note("Lead2", n + 12, 0.07, 0.2)
	end
	-- bass: root on the beat, octave bounce on the "and"
	local root = Music.BASS_ROOTS[bar]
	if s % 4 == 1 then self:_note("Bass", root, 0.5, 0.28)
	elseif s % 4 == 3 then self:_note("Bass", root + 12, 0.32, 0.16) end
	-- marimba off-beat chord tones
	if s % 4 == 3 then
		local chord = Music.CHORDS[bar]
		self:_note("Marimba", chord[((s // 4) % 3) + 1] + 12, 0.18, 0.12)
	end
	-- hand drums
	local d = Music.DRUMS[s]
	if d == "K" then self:_note("Drum", 45, 0.8, 0.22, 33)
	elseif d == "T" then self:_note("Tom", 57, 0.42, 0.16, 50)
	elseif d == "t" then self:_note("Tom", 52, 0.42, 0.18, 45) end
	-- shaker: every sixteenth, accented off-beats
	self:_note("Shaker", 96, (s % 2 == 0) and 0.1 or 0.05, 0.05)
end

-- call every frame with Workspace:GetServerTimeNow()
function Music:step(serverNow)
	self.now = serverNow
	-- master gain: fades in after the fade-from-black, ramps down/up on mute
	local vol = self.cfg.Volume or 0.6
	local dt = self.prevNow and math.clamp(serverNow - self.prevNow, 0, 0.25) or 0
	self.prevNow = serverNow
	local target = (self.fadeStart and serverNow >= self.fadeStart and not self.muted) and vol or 0
	if self.master < target then
		self.master = math.min(target, self.master + vol * dt / (self.cfg.FadeIn or 2.5))
	elseif self.master > target then
		self.master = math.max(target, self.master - vol * dt / 0.4)
	end
	if self.masterFader then setProp(self.masterFader, "Volume", self.master) end
	if self.custom then setProp(self.custom, "Volume", self.master) end

	if self.mode == "synth" or self.mode == "samples" then
		local sixteenth = self.beat / 4
		local t = serverNow - self.epoch
		if t >= 0 then
			local stepNow = math.floor(t / sixteenth + 1e-6)
			if self.lastStep == nil then self.lastStep = stepNow - 1 end
			-- never machine-gun after a hitch: play at most the latest step
			if stepNow > self.lastStep then
				if stepNow - self.lastStep > 2 then self.lastStep = stepNow - 1 end
				for st = self.lastStep + 1, stepNow do
					self:_trigger(st)
					self.stepsPlayed += 1
				end
				self.lastStep = stepNow
			end
		end
		-- envelopes + pitch sweeps (synth)
		for _, v in pairs(self.voices) do
			if v.env then
				local age = serverNow - v.start
				local level = 0
				if v.start >= 0 and age >= 0 then
					local a = math.min(1, age / v.attack)
					level = v.peak * a * math.exp(-age / v.decay)
					if v.f1 ~= v.f0 then
						local u = math.min(1, age / (v.decay * 0.8))
						setProp(v.osc, "Frequency", v.f0 + (v.f1 - v.f0) * u)
					end
				end
				if level < 0.0005 then level = 0 end
				v.level = level
				setProp(v.env, "Volume", level)
			end
		end
	end
end

function Music:destroy()
	if self.custom then pcall(function() self.custom:Stop() end) end
	for _, v in pairs(self.voices) do
		if v.osc then pcall(function() v.osc:Stop() end) end
	end
	pcall(function() self.folder:Destroy() end)
	self.voices = {}
	self.mode = "destroyed"
end

return Music
