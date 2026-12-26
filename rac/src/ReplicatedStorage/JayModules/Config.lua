-- ModuleScript: ReplicatedStorage/JayModules/Config
local Config = {}

Config.WalkSpeed = 16
Config.SprintSpeed = 24 -- player Shift sprint
Config.ChaseSpeed = 20 -- slower than a sprint (24), faster than a walk (16): you can break away if you turn a corner and sprint
Config.DetectionRange = 42 -- sees a player in the same hallway with a clear line of sight
Config.JayLoseSightGrace = 6 -- keeps the chase a moment after you slip just past his range
Config.JayChaseMemorySeconds = 3.5 -- after he loses sight, he keeps coming for this long if you are still close
Config.LoseInterestRange = 165
Config.PathRecompute = 0.12

-- Attack ranges / cooldowns
Config.ContactRange = 8.5
Config.GrabCooldown = 2.8
Config.AttackChoice = { GrabSlam = 40, OfficeHang = 25 } -- relative weights for contact attacks

Config.KnockdownSeconds = 2.25
Config.BleedDamage = 8
Config.BleedTickSeconds = 1.25
Config.BleedOutMaxSeconds = 45 -- hard failsafe
Config.RescueHoldSeconds = 2.5

Config.JumpScareDistance = 19 -- approach cue

Config.OfficeHangOffset = Vector3.new(0, 3.5, -1.2)

-- Detection while hidden: Jay does NOT detect properly-hidden players.
-- Exception: if he has LOS when they enter, feet-drag → office.
Config.HiddenIsUndetectable = true

Config.Tags = {
	Jay = "JayMonster",
	Locker = "JayLocker",
	PingPong = "JayPingPongHide",
	Office = "JayOffice",
	HangAnchor = "JayHangAnchor",
}

-- Replace rbxassetid://0 with your uploaded Animation ids
-- Priority notes are for Studio Animation Editor / Track:SetPriority
Config.Animations = {
	-- Jay
	Jay_Idle = { Id = "rbxassetid://0", Priority = Enum.AnimationPriority.Idle },
	Jay_Chase = { Id = "rbxassetid://0", Priority = Enum.AnimationPriority.Movement },
	Jay_JumpScareApproach = { Id = "rbxassetid://0", Priority = Enum.AnimationPriority.Action },
	Jay_GrabSlam_Grab = { Id = "rbxassetid://0", Priority = Enum.AnimationPriority.Action4 },
	Jay_GrabSlam_Slam = { Id = "rbxassetid://0", Priority = Enum.AnimationPriority.Action4 },
	Jay_GrabSlam_Grin = { Id = "rbxassetid://0", Priority = Enum.AnimationPriority.Action4 },
	Jay_Office_Grab = { Id = "rbxassetid://0", Priority = Enum.AnimationPriority.Action4 },
	Jay_Office_ShoulderThrow = { Id = "rbxassetid://0", Priority = Enum.AnimationPriority.Action4 },
	Jay_Office_Carry = { Id = "rbxassetid://0", Priority = Enum.AnimationPriority.Movement },
	Jay_Office_WallHang = { Id = "rbxassetid://0", Priority = Enum.AnimationPriority.Action4 },
	Jay_FeetDrag = { Id = "rbxassetid://0", Priority = Enum.AnimationPriority.Action4 },
	-- Victim
	Victim_Knockdown = { Id = "rbxassetid://0", Priority = Enum.AnimationPriority.Action },
	Victim_Carried = { Id = "rbxassetid://0", Priority = Enum.AnimationPriority.Action },
	Victim_WallHung = { Id = "rbxassetid://0", Priority = Enum.AnimationPriority.Action },
	Victim_BleedOut = { Id = "rbxassetid://0", Priority = Enum.AnimationPriority.Action },
	Victim_Rescued = { Id = "rbxassetid://0", Priority = Enum.AnimationPriority.Action },
	Victim_FeetDragged = { Id = "rbxassetid://0", Priority = Enum.AnimationPriority.Action },
}

-- Scream when Jay catches you: paste a Roblox audio id here (0 = off)
Config.CatchScreamSoundId = 9114826037 -- "Horrific Scream 2 (SFX)" (Roblox licensed library); old 88722624570010 was rejected by moderation
Config.CatchScreamVolume = 10 -- 10 is Roblox's max
Config.CatchScreamHearDistance = 250
Config.JumpScareSeconds = 1.4 -- FNAF-style catch jumpscare length
Config.GameOverStaticSeconds = 1.2 -- TV static before death quote
Config.GameOverSeconds = 5 -- how long the death quote stays up
Config.DeathQuotes = {
	"Hold the pigs legs up so i can fuck it",
	"Big dig energy",
	"Are you husband and wife because you keep staring at each other looking for whose gonna get the fucking ball",
	"I can't punch you with my right arm because i don't have one",
	"Im gonna kick you in the dick",
	"DING",
	"Do you know what a crack whore is?",
	"You're like a monkey fucking a football, whole lotta action, no result",
	"Get out of the car",
	"Don't hand another guy a condom to fuck your girlfriend",
}
Config.DeathQuoteFallback = "GAME OVER" -- used if DeathQuotes is empty

Config.JayFlipFacing = true -- turns Jay's body/face 180 degrees (set false if he ends up backwards)
Config.JayJumpscareOnly = true -- true = catch is just the jumpscare then death (no slam/carry/hang)

-- Wandering: when Jay isn't chasing or catching anyone he roams the RAC looking for players
Config.JayWanderEnabled = true -- false = old behaviour (stands still until someone is in range)
Config.JayWanderSpeed = 8 -- WOR-8: slow creepy walk whenever Jay does NOT see a player (wandering, searching last-seen spot). Was 18, which played his run animation (run starts above Config.WalkSpeed + 1 = 17). Chasing still uses ChaseSpeed.
Config.JayWanderPauseMin = 0.6 -- seconds he stops and looks around at each spot (min)
Config.JayWanderPauseMax = 1.6 -- (max)
Config.JayWanderMinDistance = 25 -- each new spot is at least this far from where he is
Config.JayWanderMaxDistance = 10000 -- ...and at most this far
Config.JayWanderMemory = 6 -- tries not to revisit his last N spots
Config.JayWanderSearchLastSeen = true -- after losing a player, check where they were last seen first
Config.JayWanderSearchSeconds = 28 -- only if they were seen within this many seconds
Config.JayWanderStuckSeconds = 1.2 -- not moving this long = stuck: sidestep and re-route
Config.JayWanderAreaName = "RAC_Tour" -- Workspace model he roams (or tag Parts "JayWanderArea" to set the area yourself)
Config.JayWanderGridSpacing = 8 -- studs between sampled floor spots
Config.JayWanderMinHeadroom = 6.5 -- spot needs this much ceiling height (also keeps him indoors)
Config.JayWanderMaxCeiling = 60 -- a spot with no ceiling within this many studs counts as outside
Config.JayWanderMinFloorSize = 4 -- surfaces smaller than this (desks, crates) aren't wander spots
Config.JayWanderAgents = { -- pathfinding sizes, tried in order (smaller one fits tight doorways)
	-- WOR-7: AgentHeight 4.6 (was 6.5). The RAC's original doorways are only 5.10-5.23 tall (RAC Gym exit header
	-- underside Y 5.10), so a 6.5-tall agent could never path out of the gym. Jay's collision root (2x2x1) tops out
	-- ~4.45 above his feet, so 4.6 still matches what physically fits; his head ducks via the RacJayGymExit squeeze.
	{ AgentRadius = 1.4, AgentHeight = 4.6 },
	{ AgentRadius = 1.2, AgentHeight = 4.6 },
}
Config.JayChaseAgentHeight = 4.6 -- WOR-7: chase path height (AI.planRoute; was a hard-coded 6.5)
-- WOR-9: no spawn kills. Players respawn on SpawnFix's pad JayPlayerSpawn (-5.6, 0.18, 19.7).
Config.JaySpawnGraceSeconds = 12 -- after (re)spawning, Jay ignores this player completely for this many seconds
Config.JaySpawnSafeRadius = 25 -- Jay's wander spots within this many studs of a player spawn are skipped
Config.JaySpawnRepelRadius = 28 -- if Jay is this close to a spawn while its player is spawn-protected, he walks away

Config.JayChaseRepathSeconds = 0.45
Config.JayHuntEverySeconds = 2 -- if he cannot see anyone, he still goes looking for the nearest player
Config.JayHuntSeconds = 20 -- how long that search chase lasts before he goes back to wandering
Config.JayPredictionSeconds = 0.20
Config.JayGroundFloorMinY = -3
Config.JayGroundFloorMaxY = 4.5
Config.JayPatrolSectorSize = 32
-- Horror lighting (ServerScriptService.JayServer.RacFloor1). Pitch black: the flashlight is the only light.
Config.HorrorLightsOff = true -- false = leave the place's own lighting alone
Config.HorrorLighting = {
	Ambient = Color3.new(0, 0, 0),
	OutdoorAmbient = Color3.new(0, 0, 0),
	Brightness = 0,
	ClockTime = 0,
	EnvironmentDiffuseScale = 0,
	EnvironmentSpecularScale = 0,
	ExposureCompensation = -1.5, -- -1 = a bit brighter, -2 = darker
	AtmosphereDensity = 0.4, -- black haze; Sky/Atmosphere/Bloom/SunRays are moved to ServerStorage.RacLightingBackup
	AtmosphereOffset = 1, -- 1 hides the skybox completely
	DisableLightsMinY = -6, -- building lights/neon between these heights are switched off (floor 1)
	DisableLightsMaxY = 16, -- set to math.huge to black out every floor
	KillNeon = true, -- neon light fixtures go dark too
	ExitSignLightRange = 3, -- anything named "Exit" keeps glowing but barely lights the room
	ExitSignLightBrightness = 0.3,
}
-- Player flashlight (JayFlashlight, F while the Flashlight is selected)
Config.Flashlight = { Brightness = 6, Range = 55, Angle = 55, Shadows = true, StartsOn = true }
-- RAC floor 1 structure pass (RacFloor1 script). Everything it adds is under Workspace.RacFloor1Fixes.
Config.RacFloor1 = {
	Enabled = true, -- false = no walls/doors/gym change (lighting still follows HorrorLightsOff)
	Doors = true,
	LockerRooms = true,
	AlignRacGym = true, -- straightens the RAC Gym onto the building grid at start
	MaxGymCorrectionDegrees = 10,
	RacGymSouthZ = 50, -- after straightening, gym is nudged north so its south edge is at least here (nil = no nudge)
	DoorHeight = 8,
	WallHeight = 12, -- used when no ceiling is found above a new wall
	NpcOpenRadius = 9, -- Jay/interns/Sam open a door when this close
	DoorAutoCloseSeconds = 4, -- NPC-opened doors swing shut after this long with nobody near
	DebugDump = false, -- prints one RACGEO report of floor-1 parts to Output at start (for tuning; set false when done)
}
return Config
