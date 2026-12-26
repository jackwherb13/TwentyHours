-- ModuleScript: ReplicatedStorage/JayModules/RacAtmosphere/AtmosphereConfig
-- Horror atmosphere for RAC floor 1: ambient sound zones, emergency/EXIT lights, gym scoreboards,
-- flickers, and rare client-side scare beats. Everything is created on each client only
-- (nothing replicates, nothing touches the building's own lights or Lighting).
--
-- TURN IT ALL OFF:
--   * set Enabled = false below, or
--   * at runtime set the Workspace attribute "RacAtmosphereOff" = true (Studio command bar or a server
--     script: workspace:SetAttribute("RacAtmosphereOff", true)); set it false to bring it back.
-- Each system also has its own Enabled flag, and every zone/light/scare entry has Enabled too.
--
-- POSITIONS are world studs taken from the floor-1 plan (top-down cut at Y 3.9, walk surface Y -0.11,
-- +Z up the page, +X to the left). Pos = Vector2.new(X, Z). Heights are worked out at runtime by
-- raycasting up to the ceiling, with the fallback heights below. Move anything by editing Pos.
-- Every asset is from Roblox's licensed library (ProSoundEffects / APMOfficial), checked public
-- in the Creator Store on 2026-12-16.

local C = {}

C.Enabled = true
C.KillSwitchAttribute = "RacAtmosphereOff" -- Workspace attribute; true = everything fades out and hides
C.Debug = false -- true = prints + bright markers at every zone
C.StartDelaySeconds = 2 -- wait after the client loads before building anything

-- If true, only runs while ReplicatedStorage["20HoursDan"].Config.HorrorLightsOff == true
-- (read-only; that flag is owned by the floor/doors worker). false = always run.
C.RequireHorrorLightsOff = false

C.FloorY = -0.11 -- floor 1 walk surface
C.Floor1MinY = -8 -- local player counts as "on floor 1" between these Y values (HumanoidRootPart)
C.Floor1MaxY = 14
C.OffFloorVolume = 0.2 -- ambience volume multiplier while the player is off floor 1 (e.g. upstairs)
C.MasterVolume = 1
C.CeilingProbe = 70 -- studs to raycast up looking for a ceiling

-- Ducking: while Jay's catch / jumpscare / TV static / death quote is happening, all atmosphere
-- ducks to this volume and scares are blocked, so the catch scream and quote screen stay clean.
C.DuckVolume = 0.08
C.DuckFadeSeconds = 0.25
C.SuppressSecondsAfterCatch = 16 -- JumpScareSeconds + static + quote + margin
C.JayTag = "JayMonster" -- CollectionService tag on Jay
C.GameOverGuiName = "JayGameOver" -- JayClient's death-quote ScreenGui

------------------------------------------------------------------------------------------------
-- SOUND LIBRARY (key -> asset). Volume/Speed here are defaults; zones can override.
------------------------------------------------------------------------------------------------
C.Sounds = {
	HVAC = { Id = 9125446564, Volume = 0.35 }, -- Command Room Tone Deep Air Conditioning Hum (SFX)
	Ballast = { Id = 9112823813, Volume = 0.22 }, -- Light Bulb Buzz 2 (SFX)
	TransformerHum = { Id = 9112889082, Volume = 0.18 }, -- Transformer Hum 1 (SFX)
	VendingHum = { Id = 9112889525, Volume = 0.3, Speed = 1.5 }, -- Transformer Hum 2 (SFX), pitched up
	MachineRoom = { Id = 9112825337, Volume = 0.18 }, -- Machine Room 2 (SFX)
	ShowerRunning = { Id = 9119121973, Volume = 0.45 }, -- Shower Constant Stream 2 (SFX)
	Drips = { Id = 9112893331, Volume = 0.4 }, -- Water Drips In Bathroom Splats Ploops 2 (SFX)
	BallBounce = { Id = 9113337936, Volume = 0.6 }, -- Basketball Dribble Letting The Ball Bounce 1 (SFX)
	SneakerSqueak = { Id = 9119303968, Volume = 0.35 }, -- Sneaker Squeak Long Rubbery Squeak 1 (SFX)
	MetalDoorCreak = { Id = 9116604192, Volume = 0.5 }, -- Metal Door Creak 1 (SFX)
	WoodDoorCreak = { Id = 9120838740, Volume = 0.45 }, -- Wood Door Creak Squeak 1 (SFX)
	BleacherCreak = { Id = 9116552386, Volume = 0.35, Speed = 0.8 }, -- Metal Creaks Interior Warehouse 3 (SFX)
	BleacherMotor = { Id = 9116494628, Volume = 0.2, Speed = 0.55 }, -- Mechanism Accelerating 1 (SFX)
	TrussCreak = { Id = 9116553065, Volume = 0.3, Speed = 0.9 }, -- Metal Creaks Interior Warehouse 6 (SFX)
	PAMusic = { Id = 1846910687, Volume = 0.12 }, -- "Game Day A" (APM, Roblox music library)
	PAMusicAlt = { Id = 1837262453, Volume = 0.12 }, -- "Crowd Jumping 2" (APM, Roblox music library)
	NeonZap = { Id = 9117070094, Volume = 0.35 }, -- Neon Zaps Broken Intermittent Lights 4 (SFX)
	LightPop = { Id = 9116275998, Volume = 0.7 }, -- Lightning Flashes Quick Electrical Bursts 13 (SFX)
	GlassTinkle = { Id = 9114592716, Volume = 0.35 }, -- Glass Breaks 10 (SFX)
	LockerSlam = { Id = 9126003568, Volume = 0.9 }, -- Steel Lockers Light Opens Closes Bigger Slam (SFX)
	LockerDoor = { Id = 9116742347, Volume = 0.7 }, -- Metal Locker Door 1 (SFX)
	Footsteps = { Id = 9117991858, Volume = 0.55 }, -- Racquetball Footsteps 2 (SFX)
	CurtainRattle = { Id = 9114018695, Volume = 0.6 }, -- Curtains Curtain Hardware Rattle 5 (SFX)
	-- Rooms added by the RacRooms worker (round 2)
	Kettlebell = { Id = 9113269991, Volume = 0.55 }, -- Barbell Weights 7 (SFX)
	KettlebellAlt = { Id = 9113269794, Volume = 0.5 }, -- Barbell Weights 2 (SFX)
	MachineClank = { Id = 9117061385, Volume = 0.45 }, -- Nautilus Pull Over 10 (SFX)
	MatDrop = { Id = 9118733805, Volume = 0.5 }, -- Rubber Mat Hits Drops Impacts 1 (SFX)
	IceMachine = { Id = 9112840450, Volume = 0.3 }, -- Old Ice Machine 1 (SFX)
	IceDrop = { Id = 9114866073, Volume = 0.45 }, -- Ice Maker Dispensing Ice 1 (SFX)
	FridgeHum = { Id = 9112889082, Volume = 0.22, Speed = 1.1 }, -- Transformer Hum 1 (SFX)
}

------------------------------------------------------------------------------------------------
-- ACOUSTICS: SoundGroups with reverb/echo. Every zone picks one.
------------------------------------------------------------------------------------------------
C.Acoustics = {
	-- RAC Gym / Lynn Gym: tall open trusses, hard floor = long tail + slap-back echo
	Gym = { Reverb = { DecayTime = 4.5, Density = 1, Diffusion = 1, WetLevel = -1, DryLevel = -3 },
		Echo = { Delay = 0.42, Feedback = 0.35, WetLevel = -9, DryLevel = 0 } },
	Tile = { Reverb = { DecayTime = 1.6, Density = 1, Diffusion = 0.8, WetLevel = -5, DryLevel = -1 } },
	Hall = { Reverb = { DecayTime = 1.1, Density = 1, Diffusion = 1, WetLevel = -10, DryLevel = 0 } },
	Dry = {},
}

------------------------------------------------------------------------------------------------
-- AMBIENT ZONES
--   Mode "Loop": plays forever (random start point). Mode "Interval": plays every IntervalMin..Max s,
--   for up to PlaySeconds (nil = whole clip), with FadeIn/FadeOut.
--   Height = studs above FloorY. RollOff = {min, max} studs. Muffle = lowpass "through the walls" PA.
------------------------------------------------------------------------------------------------
C.Ambient = {
	Enabled = true,
	DefaultHeight = 7,
	Zones = {
		-- HVAC hum
		{ Name = "HVAC_LowerFitness", Sound = "HVAC", Pos = Vector2.new(140, 19), RollOff = { 12, 70 }, Acoustic = "Hall" },
		{ Name = "HVAC_WeightRoom1", Sound = "HVAC", Pos = Vector2.new(122, -10), RollOff = { 12, 70 }, Acoustic = "Hall" },
		{ Name = "HVAC_FreeWeights", Sound = "HVAC", Pos = Vector2.new(141, -42), RollOff = { 12, 60 }, Acoustic = "Hall" },
		{ Name = "HVAC_LynnGymHallway1", Sound = "HVAC", Pos = Vector2.new(71, -7), RollOff = { 10, 60 }, Acoustic = "Hall" },
		{ Name = "HVAC_RACGymHallway2", Sound = "HVAC", Pos = Vector2.new(92, 44), RollOff = { 10, 60 }, Acoustic = "Hall" },
		{ Name = "HVAC_HallwayWest", Sound = "HVAC", Pos = Vector2.new(-12, 1), RollOff = { 10, 60 }, Acoustic = "Hall" },
		{ Name = "MachineRoom_Archives", Sound = "MachineRoom", Pos = Vector2.new(115, 62), RollOff = { 6, 35 }, Acoustic = "Dry" },

		-- Gym high-bay fluorescent buzz (high up, in the trusses)
		{ Name = "HighBays_RACGym", Sound = "Ballast", Volume = 0.3, Pos = Vector2.new(28, 90), Height = 22, RollOff = { 25, 110 }, Acoustic = "Gym" },
		{ Name = "HighBays_LynnGym", Sound = "Ballast", Volume = 0.3, Pos = Vector2.new(55, -65), Height = 22, RollOff = { 25, 110 }, Acoustic = "Gym" },

		-- The lone bouncing basketball (big gym reverb + echo)
		{ Name = "Ball_RACGym", Sound = "BallBounce", Mode = "Interval", IntervalMin = 120, IntervalMax = 240, Pos = Vector2.new(18, 100), Height = 2, RollOff = { 15, 220 }, Acoustic = "Gym", SpeedJitter = 0.06 },
		{ Name = "Ball_LynnGym", Sound = "BallBounce", Mode = "Interval", IntervalMin = 150, IntervalMax = 300, Pos = Vector2.new(60, -80), Height = 2, RollOff = { 15, 220 }, Acoustic = "Gym", SpeedJitter = 0.06 },
		{ Name = "Squeak_LynnGym", Sound = "SneakerSqueak", Mode = "Interval", IntervalMin = 90, IntervalMax = 200, Pos = Vector2.new(40, -55), Height = 2, RollOff = { 15, 180 }, Acoustic = "Gym", PlaySeconds = 2.5, FadeOut = 0.5 },

		-- Faint volleyball-match PA music drifting out of the RAC Gym now and then
		{ Name = "PA_RACGym", Sound = "PAMusic", AltSounds = { "PAMusicAlt" }, Mode = "Interval", IntervalMin = 150, IntervalMax = 360,
			PlaySeconds = 35, FadeIn = 4, FadeOut = 5, RandomStart = true, Pos = Vector2.new(28, 125), Height = 24, RollOff = { 30, 220 }, Acoustic = "Gym", Muffle = true },

		-- Bleachers retracting + trusses settling
		{ Name = "Bleachers_RACGym", Sound = "BleacherCreak", Mode = "Interval", IntervalMin = 80, IntervalMax = 200, PlaySeconds = 9, FadeOut = 2, RandomStart = true, Pos = Vector2.new(-20, 90), Height = 4, RollOff = { 15, 170 }, Acoustic = "Gym" },
		{ Name = "BleacherMotor_RACGym", Sound = "BleacherMotor", Mode = "Interval", IntervalMin = 140, IntervalMax = 320, PlaySeconds = 8, FadeIn = 1, FadeOut = 2, Pos = Vector2.new(-20, 80), Height = 3, RollOff = { 15, 150 }, Acoustic = "Gym" },
		{ Name = "Truss_LynnGym", Sound = "TrussCreak", Mode = "Interval", IntervalMin = 70, IntervalMax = 160, PlaySeconds = 7, FadeOut = 2, RandomStart = true, Pos = Vector2.new(55, -65), Height = 24, RollOff = { 20, 160 }, Acoustic = "Gym" },

		-- Locker rooms / showers (curtained stalls): running water, drips, buzzing ballast
		{ Name = "Shower_ShowerRoom", Sound = "ShowerRunning", Pos = Vector2.new(40, 6), Height = 6, RollOff = { 6, 45 }, Acoustic = "Tile" },
		{ Name = "Shower_MensLockerRoom", Sound = "ShowerRunning", Volume = 0.35, Pos = Vector2.new(15, 24), Height = 6, RollOff = { 6, 40 }, Acoustic = "Tile" },
		{ Name = "Shower_WomensLockerRoom", Sound = "ShowerRunning", Volume = 0.3, Pos = Vector2.new(-28, 11), Height = 6, RollOff = { 5, 35 }, Acoustic = "Tile" },
		{ Name = "Drips_LockerRoom", Sound = "Drips", Pos = Vector2.new(76, 22), RollOff = { 4, 30 }, Acoustic = "Tile" },
		{ Name = "Drips_Men", Sound = "Drips", Pos = Vector2.new(66, 6), RollOff = { 4, 28 }, Acoustic = "Tile", SpeedJitter = 0.05 },
		{ Name = "Drips_Women", Sound = "Drips", Pos = Vector2.new(14, 8), RollOff = { 4, 28 }, Acoustic = "Tile", SpeedJitter = 0.05 },
		{ Name = "Drips_MensLockerRoom", Sound = "Drips", Pos = Vector2.new(15, 24), RollOff = { 4, 30 }, Acoustic = "Tile", SpeedJitter = 0.05 },
		{ Name = "Drips_WomensLockerRoom", Sound = "Drips", Pos = Vector2.new(-24, 6), RollOff = { 4, 30 }, Acoustic = "Tile", SpeedJitter = 0.05 },
		{ Name = "Ballast_MensLockerRoom", Sound = "TransformerHum", Pos = Vector2.new(15, 27), Height = 9, RollOff = { 3, 25 }, Acoustic = "Tile" },
		{ Name = "Ballast_WomensLockerRoom", Sound = "TransformerHum", Pos = Vector2.new(-28, 14), Height = 9, RollOff = { 3, 25 }, Acoustic = "Tile" },
		{ Name = "Ballast_LockerRoom", Sound = "TransformerHum", Pos = Vector2.new(76, 25), Height = 9, RollOff = { 3, 25 }, Acoustic = "Tile" },

		-- Glowing vending machine hum by Freshens (juice bar) / front desk lobby (approximate spot)
		{ Name = "Vending_Freshens", Sound = "VendingHum", Pos = Vector2.new(124, 57), Height = 3, RollOff = { 4, 30 }, Acoustic = "Hall" },

		-- Creaking doors somewhere nearby
		{ Name = "Creak_LockerRoomDoor", Sound = "MetalDoorCreak", Mode = "Interval", IntervalMin = 30, IntervalMax = 85, Pos = Vector2.new(76, 15), Height = 4, RollOff = { 6, 60 }, Acoustic = "Hall", SpeedJitter = 0.1 },
		{ Name = "Creak_HallwayWest", Sound = "WoodDoorCreak", Mode = "Interval", IntervalMin = 40, IntervalMax = 100, Pos = Vector2.new(-12, 1), Height = 4, RollOff = { 6, 60 }, Acoustic = "Hall", SpeedJitter = 0.1 },
		{ Name = "Creak_RoomEast3", Sound = "MetalDoorCreak", Mode = "Interval", IntervalMin = 45, IntervalMax = 120, Pos = Vector2.new(96, -18), Height = 4, RollOff = { 6, 60 }, Acoustic = "Hall", SpeedJitter = 0.1 },
	},
}

------------------------------------------------------------------------------------------------
-- FIXTURES I build (client-only parts, tagged so flicker/pop only ever touches these)
--   Kind: "Emergency" (wall pack), "Exit" (red EXIT sign), "Tube" (dim buzzing fluorescent),
--         "Scoreboard" (hanging gym scoreboard, faint glow), "Glow" (bare light, e.g. vending glow)
--   Yaw = degrees the front faces (signs are lit on both sides). Height = studs above FloorY
--   (capped just under the ceiling if one is found). Hang = drop from the ceiling instead.
------------------------------------------------------------------------------------------------
C.Lights = {
	GlowTransparency = 1, -- night: glow panels (vending, trophy case) invisible
	Enabled = true,
	Tag = "RacAtmosphereLight",
	FolderName = "RacAtmosphere_Client",
	EmergencyColor = Color3.fromRGB(255, 236, 205),
	-- PITCH BLACK (Gabe, round 2): the flashlight is the only thing that lets you see.
	-- Fixtures stay visible as small faint objects, but their lights are off or barely spill.
	EmergencyBrightness = 0, -- spotlight on the emergency wall packs: 0 = off (heads stay faintly visible)
	EmergencyRange = 6,
	ExitColor = Color3.fromRGB(255, 35, 35),
	ExitBrightness = 0.12, -- EXIT signs glow via Neon + SurfaceGui (LightInfluence 0); this light barely spills
	ExitRange = 3.5, -- keep at most 3-4
	ExitSignGuiBrightness = 2.5,
	ExitSignHeight = 8.6,
	TubeColor = Color3.fromRGB(205, 225, 235),
	TubeBrightness = 0, -- tubes are dark; they only light up briefly during a flicker or pop
	TubeFlickerBrightness = 1.1, -- brightness while a tube flickers / pops
	TubeRange = 12,
	TubeIdleTransparency = 0.6, -- faint glass tube when idle (not glowing)
	TubeIdleColor = Color3.fromRGB(120, 128, 130),
	TubeBuzz = true, -- each Tube gets its own little ballast buzz (Sounds.Ballast)
	ScoreboardColor = Color3.fromRGB(255, 150, 40),
	ScoreboardBrightness = 0, -- no spill; the board face stays faintly visible (SurfaceGui)
	ScoreboardGuiBrightness = 0, -- night: scoreboard face no longer glows
	Fixtures = {
		-- Emergency wall packs in the main corridors / big rooms
		{ Name = "Emerg_FrontDesk", Kind = "Emergency", Pos = Vector2.new(140, 40), Height = 9 },
		{ Name = "Emerg_RACGymHallway2", Kind = "Emergency", Pos = Vector2.new(92, 44), Height = 9 },
		{ Name = "Emerg_LynnGymHallway1", Kind = "Emergency", Pos = Vector2.new(71, -7), Height = 9 },
		{ Name = "Emerg_LynnGymHallway2", Kind = "Emergency", Pos = Vector2.new(108, -58), Height = 9 },
		{ Name = "Emerg_HallwayWest", Kind = "Emergency", Pos = Vector2.new(-12, 1), Height = 9 },
		{ Name = "Emerg_WestStairs", Kind = "Emergency", Pos = Vector2.new(-8, 41), Height = 9 },
		{ Name = "Emerg_WeightRoom1", Kind = "Emergency", Pos = Vector2.new(122, -10), Height = 9 },
		{ Name = "Emerg_AthleticRecovery", Kind = "Emergency", Pos = Vector2.new(34, -10), Height = 9 },
		{ Name = "Emerg_RACGym", Kind = "Emergency", Pos = Vector2.new(28, 54), Height = 12 },
		{ Name = "Emerg_LynnGym", Kind = "Emergency", Pos = Vector2.new(55, -15), Height = 12 },

		-- EXIT signs over the main exits and the gym doors
		{ Name = "Exit_EastFrontDesk", Kind = "Exit", Pos = Vector2.new(153, 40), Yaw = -90 },
		{ Name = "Exit_West", Kind = "Exit", Pos = Vector2.new(-32.0, 34.06), Yaw = 180, Height = 7.71, Snap = false }, -- rbSPAWNPOSTERS: was (-40, 36) yaw 90, floating over the west stair run; now flush on the south stair wall
		{ Name = "Exit_WeightRoom2", Kind = "Exit", Pos = Vector2.new(162, -30), Yaw = -90 },
		{ Name = "Exit_RACGymDoorA", Kind = "Exit", Pos = Vector2.new(58, 50), Yaw = 0 },
		{ Name = "Exit_RACGymDoorB", Kind = "Exit", Pos = Vector2.new(42, 50), Yaw = 0 },
		{ Name = "Exit_LynnGymDoorA", Kind = "Exit", Pos = Vector2.new(43, -12), Yaw = 180 },
		{ Name = "Exit_LynnGymDoorB", Kind = "Exit", Pos = Vector2.new(33, -12), Yaw = 180 },

		-- Dim fluorescent tubes (these flicker / pop)
		{ Name = "Tube_LockerRoom", Kind = "Tube", Pos = Vector2.new(76, 22), Flicker = true },
		{ Name = "Tube_Men", Kind = "Tube", Pos = Vector2.new(66, 6), Flicker = true },
		{ Name = "Tube_Women", Kind = "Tube", Pos = Vector2.new(14, 8), Flicker = true },
		{ Name = "Tube_ShowerRoom", Kind = "Tube", Pos = Vector2.new(40, 6), Flicker = true },
		{ Name = "Tube_MensLockerRoom", Kind = "Tube", Pos = Vector2.new(15, 24), Flicker = true },
		{ Name = "Tube_WomensLockerRoom", Kind = "Tube", Pos = Vector2.new(-28, 11), Flicker = true },
		{ Name = "Tube_LynnGymHallway1A", Kind = "Tube", Pos = Vector2.new(85, -7), Yaw = 90, Flicker = true },
		{ Name = "Tube_LynnGymHallway1B", Kind = "Tube", Pos = Vector2.new(55, -7), Yaw = 90, Flicker = true },
		{ Name = "Tube_AthleticRecovery", Kind = "Tube", Pos = Vector2.new(30, -12), Flicker = true },
		{ Name = "Tube_HallwayWest", Kind = "Tube", Pos = Vector2.new(-15, 3), Flicker = true },
		{ Name = "Tube_WeightRoom1", Kind = "Tube", Pos = Vector2.new(118, -14), Flicker = true },

		-- RAC Gym hanging scoreboards (faint glow)
		{ Name = "Scoreboard_RACGymNorth", Kind = "Scoreboard", Pos = Vector2.new(28, 128), Yaw = 180, Hang = 7, FallbackHeight = 22, Flicker = true },
		{ Name = "Scoreboard_RACGymSouth", Kind = "Scoreboard", Pos = Vector2.new(28, 54), Yaw = 0, Hang = 7, FallbackHeight = 22, Flicker = true },

		-- Faint blue-white glow where the Freshens vending machine is
		{ Name = "Glow_FreshensVending", Kind = "Glow", Pos = Vector2.new(124, 57), Height = 4, Color = Color3.fromRGB(170, 210, 255), Brightness = 0, Range = 3, Size = Vector3.new(1.6, 3, 0.3) },
	},
}

C.Flicker = {
	Enabled = true,
	IntervalMin = 10, -- seconds between flicker events (one random flicker-able fixture)
	IntervalMax = 30,
	PreferWithin = 110, -- prefer fixtures this close to the player (so they actually see it)
	ZapSound = "NeonZap",
	ZapSeconds = 1.2,
}

------------------------------------------------------------------------------------------------
-- RARE SCARE BEATS (client-only, rate-limited, never during Jay's catch/jumpscare/static/quote)
------------------------------------------------------------------------------------------------
C.Scares = {
	Enabled = true,
	CheckEvery = 15, -- seconds between rolls
	Chance = 0.3, -- chance each roll fires (if every other rule allows it)
	MinSecondsBetween = 75, -- hard rate limit
	FirstScareAfter = 60, -- nothing in the first minute
	JaySafeRadius = 70, -- no scares when Jay is this close (don't step on his approach cue)
	Kinds = {
		LightPop = { Enabled = true, Weight = 3, MaxDistance = 60, OffMin = 10, OffMax = 20 },
		LockerSlam = { Enabled = true, Weight = 3, MaxDistance = 90 },
		CurtainRattle = { Enabled = true, Weight = 2, MaxDistance = 60 },
		DistantFootsteps = { Enabled = true, Weight = 3, DistanceMin = 30, DistanceMax = 50, Seconds = 4.5 },
		DoorCreakBehind = { Enabled = true, Weight = 2, DistanceMin = 20, DistanceMax = 35 },
	},
	LockerAnchors = { Vector2.new(76, 22), Vector2.new(15, 24), Vector2.new(-28, 11) },
	CurtainAnchors = { Vector2.new(40, 6), Vector2.new(-28, 8), Vector2.new(66, 6), Vector2.new(14, 8), Vector2.new(15, 22) },
}


------------------------------------------------------------------------------------------------
-- ROUND 2: line up with the real geometry at runtime.
-- When the client starts (and on each rescan), look in Workspace for objects the other workers built
-- (doors, EXIT signs, scoreboards, vending machines) by name or tag and move my fixture/zone to the
-- closest match within Radius studs of its configured Pos. Nothing is edited; only my own client-only
-- parts move. If nothing matches, the configured Pos is used.
--   Snap = { Names = { "door" }, Tags = { "JayDoor" }, Radius = 14, Prefer = { "exit" } }
--   Names/Prefer are lowercase substrings of the object's name (or an ancestor Model's name).
--   Prefer: if any candidate matches one of these, only those are considered.
--   HideMineIfFound: if a real one exists (e.g. a scoreboard prop), hide my copy and keep only its light.
------------------------------------------------------------------------------------------------
C.Snap = {
	Enabled = true,
	RescanSeconds = 20, -- rooms/doors may be built by server scripts after the client starts
	Rescans = 6,
	IgnoreNames = { "racatmosphere", "stephanie" }, -- never snap to my own parts or the Stephanie door upstairs
}

-- Applied by name to entries in Lights.Fixtures / Ambient.Zones (an entry's own Snap = {...} wins;
-- Snap = false disables it for that entry).
C.SnapRules = {
	Exit_EastFrontDesk = { Names = { "door", "exit" }, Tags = { "JayDoor" }, Prefer = { "exit" }, Radius = 16 },
	Exit_West = { Names = { "door", "exit" }, Tags = { "JayDoor" }, Prefer = { "exit" }, Radius = 16 },
	Exit_WeightRoom2 = { Names = { "door", "exit" }, Tags = { "JayDoor" }, Prefer = { "exit" }, Radius = 16 },
	Exit_RACGymDoorA = { Names = { "door", "exit" }, Tags = { "JayDoor" }, Prefer = { "exit" }, Radius = 14 },
	Exit_RACGymDoorB = { Names = { "door", "exit" }, Tags = { "JayDoor" }, Prefer = { "exit" }, Radius = 14 },
	Exit_LynnGymDoorA = { Names = { "door", "exit" }, Tags = { "JayDoor" }, Prefer = { "exit" }, Radius = 14 },
	Exit_LynnGymDoorB = { Names = { "door", "exit" }, Tags = { "JayDoor" }, Prefer = { "exit" }, Radius = 14 },
	Scoreboard_RACGymNorth = { Names = { "scoreboard", "score board" }, Radius = 70, HideMineIfFound = true },
	Scoreboard_RACGymSouth = { Names = { "scoreboard", "score board" }, Radius = 70, HideMineIfFound = true },
	Glow_FreshensVending = { Names = { "vending" }, Radius = 25 },
	Vending_Freshens = { Names = { "vending" }, Radius = 25 },
	Creak_LockerRoomDoor = { Names = { "door" }, Tags = { "JayDoor" }, Radius = 14 },
	Creak_HallwayWest = { Names = { "door" }, Tags = { "JayDoor" }, Radius = 14 },
	Creak_RoomEast3 = { Names = { "door" }, Tags = { "JayDoor" }, Radius = 14 },
}

------------------------------------------------------------------------------------------------
-- ROUND 2: ambience for rooms the RacRooms worker adds. Each room is found in Workspace by name
-- (lowercase substrings). If found, its zones/fixtures are placed at the room's centre. If not found,
-- FallbackPos is used when set, otherwise the room is skipped (and retried on each rescan).
------------------------------------------------------------------------------------------------
C.RoomAmbience = {
	Enabled = true,
	Rooms = {
		{ Name = "FunctionalTrainingStudio", Match = { "functional training", "functionaltraining", "functional_training" }, FallbackPos = nil,
			Zones = {
				{ Name = "TurfTone", Sound = "HVAC", Volume = 0.2, Height = 7, RollOff = { 8, 45 }, Acoustic = "Hall" },
				{ Name = "Kettlebell", Sound = "Kettlebell", AltSounds = { "KettlebellAlt", "MachineClank" }, Mode = "Interval", IntervalMin = 20, IntervalMax = 60, Height = 1.5, RollOff = { 6, 60 }, Acoustic = "Hall", SpeedJitter = 0.08 },
				{ Name = "MatDrop", Sound = "MatDrop", Mode = "Interval", IntervalMin = 45, IntervalMax = 120, Height = 1, RollOff = { 5, 45 }, Acoustic = "Hall", SpeedJitter = 0.08 },
			},
			Fixtures = { { Name = "Tube_FunctionalTraining", Kind = "Tube", Flicker = true } },
		},
		{ Name = "MultiUseRoom", Match = { "multi-use", "multi use", "multiuse", "multi_use" }, FallbackPos = nil,
			Zones = {
				{ Name = "RoomTone", Sound = "HVAC", Volume = 0.25, Height = 7, RollOff = { 8, 50 }, Acoustic = "Hall" },
				{ Name = "Ball", Sound = "BallBounce", Mode = "Interval", IntervalMin = 180, IntervalMax = 360, Height = 2, RollOff = { 8, 80 }, Acoustic = "Gym", SpeedJitter = 0.06 },
			},
			Fixtures = { { Name = "Emerg_MultiUse", Kind = "Emergency", Height = 9 } },
		},
		{ Name = "AthleticTrainingRoom", Match = { "athletic training", "athletictraining", "athletic_training", "training room" }, FallbackPos = nil,
			Zones = {
				{ Name = "IceMachine", Sound = "IceMachine", Height = 3, RollOff = { 4, 35 }, Acoustic = "Tile" },
				{ Name = "IceDrop", Sound = "IceDrop", Mode = "Interval", IntervalMin = 50, IntervalMax = 140, PlaySeconds = 6, FadeOut = 1, Height = 3, RollOff = { 4, 40 }, Acoustic = "Tile" },
				{ Name = "Fridge", Sound = "FridgeHum", Height = 3, RollOff = { 3, 25 }, Acoustic = "Tile" },
			},
			Fixtures = { { Name = "Tube_AthleticTraining", Kind = "Tube", Flicker = true } },
		},
		{ Name = "CheckoutCage", Match = { "checkout", "check-out", "check out", "equipment cage", "equipmentcage" }, FallbackPos = nil,
			Zones = {
				{ Name = "Ballast", Sound = "Ballast", Volume = 0.18, Height = 7, RollOff = { 4, 25 }, Acoustic = "Hall" },
			},
		},
		{ Name = "TrophyCase", Match = { "trophy" }, FallbackPos = nil,
			Zones = {
				{ Name = "CaseHum", Sound = "Ballast", Volume = 0.1, Height = 4, RollOff = { 3, 18 }, Acoustic = "Hall" },
			},
			Fixtures = { { Name = "Glow_TrophyCase", Kind = "Glow", Height = 5, Color = Color3.fromRGB(255, 214, 150), Brightness = 0, Range = 3, Size = Vector3.new(2.5, 3, 0.2) }, },
		},
	},
}

return C
