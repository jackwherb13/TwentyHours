-- ModuleScript: ReplicatedStorage/JayModules/RacEnding/Config
-- RAC ending (reworked Dec 21 2026):
-- Once the RAC front exit is unlocked with the RAC Keycard and a player triggers the finale,
-- everyone in the server is gathered on Workspace.RacEndingPlaza, plays real Roblox built-in
-- R15/R6 dance animations via Humanoid.Animator, and watches a tight 3-shot cinematic before
-- handing off to free third-person celebration.
-- Lighting (night sky, ambient, exposure, atmosphere, plaza lamps) is owned by JayModules/RacEndingSky,
-- which listens for ReplicatedStorage:GetAttribute("RacEndingStarted") == true.

local Config = {}

Config.Enabled = true
Config.PlazaName = "RacEndingPlaza" -- Workspace model (static .rbxmx; rebuilt from PlazaSpec only if missing)
Config.RemoteName = "RacEndingRemote" -- RemoteEvent in ReplicatedStorage
Config.StartedAttribute = "RacEndingStarted" -- ReplicatedStorage attribute for RacEndingSky & listeners

---------------------------------------------------------------- trigger
Config.UnlockAttribute = "RACExitUnlocked"
Config.OutsideRegion = { minX = 131.2, maxX = 178, minZ = 56.5, maxZ = 178, minY = -6, maxY = 7.5 }
Config.PollInterval = 0.15
Config.TriggerPadName = "EndingTrigger"

---------------------------------------------------------------- gathering & timing
Config.MaxDancers = 4
Config.FadeOutDuration = 0.45 -- fade to black before teleport
Config.FadeHold = 0.65 -- hold black while gathering players so teleport never pops
Config.FadeInDuration = 1.2 -- fade in onto the plaza with dancers already moving
Config.SpotsFolder = "DanceSpots" -- Spot1..Spot4 inside Workspace.RacEndingPlaza
Config.Center = Vector3.new(143, 0, 142)
Config.SpotRadius = 5
Config.SpotAngles = { -20, 20, -60, 60 }
Config.ExtraRadius = 8.5
Config.FaceDistance = 12
Config.GroundRayHeight = 25
Config.GroundRayDepth = 60

---------------------------------------------------------------- protection
Config.SafeAttribute = "RacEndingSafe" -- PlayerState / HuntTarget skip players with this set
Config.ShieldName = "RacEndingShield" -- invisible ForceField
Config.HealInterval = 0.5

---------------------------------------------------------------- dances (official Roblox built-in default emotes)
Config.BPM = 112
Config.BeatsPerBar = 4
Config.DefaultDance = 1
Config.BlendIn = 0.25
Config.BlendOut = 0.25
Config.MoveCancelSpeed = 0.25
Config.MoveCancelTime = 0.6
Config.MoveCancelGrace = 1.5
Config.Dances = {
	{
		id = 1,
		key = "VictoryGroove",
		name = "Victory Groove",
		r15 = "rbxassetid://507771019", -- Roblox default R15 /e dance
		r6 = "rbxassetid://182435998", -- Roblox default R6 /e dance
		speed = 1.0,
	},
	{
		id = 2,
		key = "NightBounce",
		name = "Night Bounce",
		r15 = "rbxassetid://507771955", -- Roblox default R15 /e dance2
		r6 = "rbxassetid://182436842", -- Roblox default R6 /e dance2
		speed = 1.0,
	},
	{
		id = 3,
		key = "PlazaShuffle",
		name = "Plaza Shuffle",
		r15 = "rbxassetid://507772104", -- Roblox default R15 /e dance3
		r6 = "rbxassetid://182436935", -- Roblox default R6 /e dance3
		speed = 1.0,
	},
	{
		id = 4,
		key = "VictoryCheer",
		name = "Victory Cheer",
		r15 = "rbxassetid://507770677", -- Roblox default R15 /e cheer
		r6 = "rbxassetid://129358829", -- Roblox default R6 /e cheer
		speed = 0.95,
	},
}

---------------------------------------------------------------- camera (3-shot cinematic + free celebration handoff)
-- Plaza DanceFloor is clear out to radius ~14 studs (Lamps sit at radius 15.5, Benches at 19).
-- All cinematic shots stay within radius 8.5..13.5 studs of the dancers' focal point so they never clip.
Config.Camera = {
	MinZoom = 8,
	MaxZoom = 18,
	StartZoom = 12,
	ForceAttribute = "RacForceThirdPerson",
	FocusHeight = 3.4, -- studs above dance spot floor
	TitleDelay = 1.0, -- seconds into showcase before the victory banner fades in
	-- Angles in degrees around +Z (0 = directly in front of the dancers looking back at their faces)
	Shots = {
		{
			duration = 4.0,
			yawFrom = 22,
			yawTo = 6,
			radiusFrom = 11.8,
			radiusTo = 8.8,
			heightFrom = 3.1,
			heightTo = 3.9,
			fovFrom = 64,
			fovTo = 58,
			lookYOffset = 0.1,
		},
		{
			duration = 4.2,
			yawFrom = -26,
			yawTo = 24,
			radiusFrom = 10.2,
			radiusTo = 10.0,
			heightFrom = 4.2,
			heightTo = 4.9,
			fovFrom = 60,
			fovTo = 58,
			lookYOffset = 0.3,
		},
		{
			duration = 3.8,
			yawFrom = -10,
			yawTo = 0,
			radiusFrom = 9.4,
			radiusTo = 13.2,
			heightFrom = 4.6,
			heightTo = 7.4,
			fovFrom = 58,
			fovTo = 66,
			lookYOffset = 0.6,
		},
	},
}

---------------------------------------------------------------- music (Ewok-victory style, on the dance beat)
Config.Music = {
	Enabled = true,
	CustomSoundId = "",
	UseSynth = true,
	Volume = 0.6,
	FadeIn = 2.0,
}

---------------------------------------------------------------- HUD
Config.Hud = {
	Title = "YOU ESCAPED THE RAC",
	Subtitle = "20 HOUR WEEKS COMPLETE",
	Indigo = Color3.fromRGB(16, 18, 36),
	Gold = Color3.fromRGB(236, 204, 128),
	Silver = Color3.fromRGB(218, 224, 240),
}

return Config
