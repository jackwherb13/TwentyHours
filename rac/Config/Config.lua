--[[
	ModuleScript: Config
	Place in: ReplicatedStorage.20HoursDan.Config

	Gabe: rename instance paths below to match your Studio hierarchy.
	All timers/ranges for Dan + Interns live here.
]]

local Config = {}

-- ── Hunt target ─────────────────────────────────────────────────────────────
-- Prefer DisplayName or Username match; also checks Attribute / CollectionService tag.
Config.HuntPlayerName = "" -- unused when hunting any player; left for reference
Config.HuntAttributeName = "IsHuntTarget" -- Player:GetAttribute("IsHuntTarget") == true
Config.HuntTagName = "HuntTarget" -- CollectionService tag on Player or Character
Config.PreferDisplayName = true -- try DisplayName first, then Username

-- ── Workspace instance names (rename in Studio to match) ────────────────────
Config.Workspace = {
	DanModel = "Dan", -- Model in Workspace with Humanoid + Animator
	InternTemplate = "InternTemplate", -- Model in ReplicatedStorage (or Workspace) to clone
	PatrolWaypointsFolder = "PatrolWaypoints", -- Folder of Parts/Attachments on floor 2
	EchoBike = "EchoBike", -- Model/Seat the caught player rides
	-- Optional named look-at for camera when hands outstretched:
	OutstretchedHandsAttachment = "OutstretchedHands", -- Attachment under Dan UpperTorso/Hands
	DanUpperTorso = "UpperTorso", -- R15; falls back to Torso (R6)
}

-- Where InternTemplate lives (ReplicatedStorage preferred)
Config.InternTemplateParent = "ReplicatedStorage" -- or "Workspace"

-- Folder under ReplicatedStorage for remotes + shared modules
Config.SharedFolderName = "20HoursDan"

-- ── Face decals (Gabe uploads assets/dan-face.png, then paste asset id here) ─
-- Leave 0 / nil to use procedural Parts+Decals face overlay only.
-- After uploading the PNG as a Decal on create.roblox.com, put the numeric id below.
Config.DanFaceDecalId = 0 -- e.g. 1234567890 after upload of assets/dan-face.png
Config.InternFaceDecalId = 0 -- optional separate intern face decal

-- ── Appearance colors (from gym photo reference) ────────────────────────────
Config.Appearance = {
	Dan = {
		Skin = Color3.fromRGB(209, 171, 152),
		Hair = Color3.fromRGB(170, 150, 120), -- sandy / light-brown
		Eyes = Color3.fromRGB(140, 180, 175), -- light blue-green
		Shirt = Color3.fromRGB(35, 45, 70), -- navy athletic tee
		ShirtAccent = Color3.fromRGB(255, 255, 255), -- ST·J / HIGH PERFORMANCE
		Pants = Color3.fromRGB(28, 28, 32), -- dark shorts/joggers
		WristbandA = Color3.fromRGB(200, 40, 40), -- red cord
		WristbandB = Color3.fromRGB(25, 30, 45), -- navy cord
		-- HumanoidDescription scales (athletic, not skinny)
		HeightScale = 1.05,
		WidthScale = 1.05,
		DepthScale = 1.05,
		HeadScale = 1.0,
		BodyTypeScale = 0.3,
		ProportionScale = 0.2,
	},
	Intern = {
		Skin = Color3.fromRGB(235, 200, 175),
		Hair = Color3.fromRGB(235, 210, 120), -- blonde
		Eyes = Color3.fromRGB(70, 140, 220), -- blue
		Shirt = Color3.fromRGB(230, 235, 240), -- light polo / intern shirt
		ShirtAccent = Color3.fromRGB(40, 80, 160), -- "INTERN" badge blue
		Pants = Color3.fromRGB(70, 75, 85), -- charcoal trousers (not Dan's gym shorts)
		Lanyard = Color3.fromRGB(200, 160, 40), -- gold-ish badge clip
		-- Skinny proportions
		HeightScale = 1.08,
		WidthScale = 0.72,
		DepthScale = 0.72,
		HeadScale = 0.95,
		BodyTypeScale = 0.05,
		ProportionScale = 0.0,
	},
}

-- ── Animations (R15 catalog ids) ────────────────────────────────────────────
--[[
	Verified against Roblox's default R15 Animate LocalScript asset ids:
	  idle  = 507766666  (weight-9 variant also 507766388; secondary 507766951)
	  walk  = 507777826
	  run   = 507767714  -- classic R15 run (NOT 507767968; that id is Fall)
	  fall  = 507767968
	  jump  = 507765000
	  toolnone / soft-style hold = 507768375

	Hold/Carry: no single official free "firefighter carry" on the R15 Animate
	sheet. We use toolnone (507768375) as a looped arms-forward hold, and
	AnimUtil also applies a Weld/CFrame hold pose as backup. Swap Hold to any
	free catalog carry id Gabe finds (paste numeric id below).
]]
Config.Animations = {
	Idle = 507766666,
	Walk = 507777826,
	Run = 507767714,
	Fall = 507767968, -- documented so Gabe doesn't confuse with Run
	Jump = 507765000,
	Hold = 507768375, -- toolnone loop — arms slightly forward; replace with carry id if desired
	Lift = 507768375, -- same as Hold until a dedicated lift id is pasted
	-- Optional alternate carry candidates Gabe can try:
	-- Hold = 5918726674, -- community carry (may require ownership/permissions)
}

-- ── Timers ──────────────────────────────────────────────────────────────────
Config.InternsEnabled = false -- false = Dan never spawns interns
Config.InternSpawnInterval = 25 -- seconds between intern spawns
Config.InternChaseSeconds = 10 -- chase duration before despawn (if not caught)
Config.BikeRideSeconds = 0.75 -- sit on EchoBike before / during blackout
Config.BlackoutDuration = 5 -- fade-to-black before death (was 8)
Config.LiftSeconds = 1.2 -- time to raise player into carry pose
Config.CarryToBikeTimeout = 20 -- (was 25) max seconds walking to EchoBike while carrying
Config.CarryTeleportFallback = true -- if the walk times out, Dan is placed beside the bike and finishes (never leaves you hanging)

-- ── Audio (paste Roblox audio asset ids after uploading) ────────────────────
-- YouTube links can't be used directly. Upload the clip in Creator Dashboard
-- (or a free SFX), then paste the numeric id here.
-- Upload assets/echo-bike-sting.ogg (or .mp3) in Creator Dashboard → Audio, paste id:
Config.BikeSeatSoundId = 74590306652090 -- rbBIKESND: EchoBike sound back on (Gabe, Dec 23 2026 6:34 PM)
Config.BikeSeatSoundVolume = 1.2
Config.BikeSeatSoundRollOff = 80
Config.BikeSeatSoundFadeIn = 1.5 -- seconds to fade the EchoBike sound in
Config.BikeSeatSoundFadeOut = 1.5 -- seconds to fade it out when it stops
Config.PatrolWaitAtWaypoint = 1.2 -- pause at each waypoint
Config.PatrolArriveDistance = 4 -- studs (flat) from a patrol point that count as reaching it
Config.PatrolSkipAfterFails = 6 -- only skip a patrol point after this many failed routes (and 8+ s trying)
Config.PathRecomputeInterval = 0.35 -- (was 0.5) path refresh while chasing (computed in the background, he keeps moving)
Config.ChaseLoseSightGrace = 2.5 -- seconds Dan keeps heading to where he last saw you before giving up

-- ── Ranges / catch ──────────────────────────────────────────────────────────
Config.CatchRadius = 4.5 -- magnitude threshold: Dan or Intern "catches" player
Config.DetectRadius = 20 -- must be this close AND in FOV to start chase (was 16)
Config.InternDetectRadius = 10 -- same for interns (spot range)
Config.ChasePersistRadius = 42 -- (was 36) after spotted/caught attention, chase until beyond this
Config.EscortArriveDistance = 8 -- escorted player "close enough" to Dan for camera beat
Config.InternSpawnOffset = Vector3.new(3, 0, 3) -- offset from Dan when spawning
Config.MaxInternsAlive = 0 -- protect older Studio copies of the spawner

-- Keep Dan on the RAC second floor: he won't spot/chase anyone off that floor,
-- and gives up a chase if he starts to leave it. Floor height comes from his
-- Studio spawn position and the PatrolWaypoints parts.
Config.DanStayOnFloor = true
Config.DanFloorYMargin = 6 -- studs above/below the floor-2 band still counted as floor 2

-- ── Vision (field of view) ──────────────────────────────────────────────────
Config.ViewAngleDegrees = 70 -- half-angle from LookVector (~140° full cone)
Config.RequireLineOfSight = true -- raycast must hit the target character
Config.EyeHeight = 1.5 -- offset above HumanoidRootPart for vision origin

-- ── Movement ────────────────────────────────────────────────────────────────
Config.DanWalkSpeed = 17 -- (was 14)
Config.DanChaseSpeed = 23 -- (was 20)
Config.InternWalkSpeed = 18
Config.AgentRadius = 2 -- (was 2.5) walks closer beside props; the tier below handles tight gaps
Config.AgentHeight = 5
Config.AgentCanJump = false -- never jump or vault over props
Config.WaypointSpacing = 4
-- Dan's normal walking agents: tried in order, the smaller one only when the
-- normal one has no route (tight gaps / doorways).
Config.DanAgentTiers = {
	{ AgentRadius = 2, AgentHeight = 5.5, WaypointSpacing = 4 },
	{ AgentRadius = 1.5, AgentHeight = 5, WaypointSpacing = 3 },
}

-- Carrying a caught player to the EchoBike (Dan + Interns): bigger agent so the
-- carrier AND the body he holds clear walls/props. Tried in order; smaller tiers
-- are only used when no route exists for the bigger one (narrow doorways).
Config.CarryAgentTiers = {
	{ AgentRadius = 2.5, AgentHeight = 7, WaypointSpacing = 4 }, -- (was 3.25: too wide for doorways)
	{ AgentRadius = 2, AgentHeight = 6, WaypointSpacing = 4 },
	{ AgentRadius = 1.6, AgentHeight = 5.5, WaypointSpacing = 3 },
}
-- PathfindingModifier labels to avoid (parts tagged RacStairsBlock → RacStairsNoAccess)
Config.PathCosts = { RacStairsNoAccess = math.huge, DanAvoid = 25 } -- (was 1000) prefers going around props but not at any cost; stairs stay impassable
Config.StairZonePadding = 1 -- (was 2) studs around each stair part
Config.StairZoneExtraHeight = 2 -- (was 6) so zones don't spill onto the floor-2 landing
Config.StairMaxRootSize = 80 -- a 'stair'-named model wider than this is a floor/building, not a staircase
Config.DanAvoidStairs = true -- every staircase/step/ladder/truss is impassable for Dan (tag a part "DanStairs" to add more)
Config.DanNeverLeaveFloor = true -- Dan rejects any path that goes below the second floor
Config.AvoidAllProps = false -- (was true: 1200+ zones jammed the carry) navmesh + no-jump already keeps him from climbing over things -- path around EVERY prop on the floor, never step over anything
Config.AvoidMinPropHeight = 0.4 -- anything this tall above the floor counts as a prop
Config.AvoidMaxPropFootprint = 12 -- only small floor clutter gets a zone
Config.AvoidMaxPropHeight = 2.5 -- taller things are already walls to pathfinding
Config.LowPropPadding = 0 -- tight gap: he can walk right next to floor clutter -- bigger than this (studs) is treated as structure, not a prop
-- Props Dan/Interns path AROUND with a gap (name contains any of these, or tag "DanAvoid")
Config.AvoidPropNames = { "tread", "cardio", "elliptical" } -- moving belts are detected automatically too
Config.AvoidZonePadding = 0.75 -- (was 2) studs of clearance kept around each prop
Config.LookAheadRadius = 1.1 -- body width swept ahead while walking; anything hit is steered around
-- Look-ahead / stuck zones are temporary and capped (permanent ones piled up and jammed routes)
Config.TempAvoidSeconds = 20
Config.TempAvoidMaxZones = 40
Config.TempAvoidMaxFootprint = 14 -- studs; anything wider is structure, not a prop

-- ── Escort ──────────────────────────────────────────────────────────────────
-- How intern holds the player while dragging back to Dan
Config.EscortMode = "CFrameFollow" -- "CFrameFollow" | "Weld"
Config.EscortOffset = CFrame.new(0, 0, -2.5) -- player relative to intern (in front)
Config.DisableControlsOnCatch = true

-- ── Camera (client) ─────────────────────────────────────────────────────────
Config.CameraFocusDistance = 6
Config.CameraTweenSeconds = 0.85
Config.CameraFOV = 50 -- slight zoom during outstretched-hands beat

-- ── Remotes (created by RemotesBootstrap if missing) ────────────────────────
Config.Remotes = {
	FocusDanHands = "FocusDanHands", -- FireClient: start camera focus on Dan hands
	EndFocusDanHands = "EndFocusDanHands",
	StartBlackout = "StartBlackout", -- FireClient: bike ride done → fade
	SetControlsEnabled = "SetControlsEnabled", -- FireClient(bool)
	BikeSting = "BikeSting", -- FireClient(start: boolean) loop until die
}

-- danbike1: Dan EchoBike death. After Dan seats the caught player, they pedal and scream for
-- DanBikePedalSeconds, then die and the victim alone sees a DanGameOver death quote (same style as Jay's).
Config.DanBikePedalSeconds = 3
Config.DanBikeScreamSoundId = 9114397739 -- never 9114826037 (reserved for Jay's catch scream)
Config.DanBikeScreamVolume = 3
Config.DanBikeScreamRollOff = 120
Config.DanDeathQuoteMaxSeconds = 12 -- server fallback: clears RacDeathQuoteActive if the victim's client never does
Config.DanDeathQuotes = {
	"Cardio was optional. So was survival.",
	"Your heart rate finally hit the target zone.",
	"Skipped leg day. Every day.",
	"The bike keeps your membership. Dan keeps the rest.",
	"Rest in pace. You never found one.",
	"Personal best: zero miles, one flatline.",
	"Cardio day. Every day is cardio day now.",
	"Calories burned: all of them.",
}

-- danbike1: post-catch carry route. Hallway centreline node chain on floor 2 (deck Y 12.27), straight MoveTo legs.
-- North hall centreline Z 43.5 (N01-N07), east hall centreline X 119.5 (N07-N10). The last leg goes from N10 to the
-- runtime bike approach point (goals[1] from PathUtil.BikeApproachPoints), normally the east front spot ~(117.2, 15.8).
-- Checked offline with a swept capsule r 2, h 5: every node and edge clearance >= 3.1, none inside a stair zone.
Config.DanCarryRouteEnabled = true
Config.DanCarryRouteRadius = 2
Config.DanCarryRouteArrive = 2
Config.DanCarryRouteReissueSeconds = 3
Config.DanCarryRouteStuckSeconds = 2.5
Config.DanCarryRouteLegSeconds = 6
Config.DanCarryRouteNodes = {
	{ id = "N01", pos = Vector3.new(-5, 12.27, 43.5) },
	{ id = "N02", pos = Vector3.new(20, 12.27, 43.5) },
	{ id = "N03", pos = Vector3.new(45, 12.27, 43.5) },
	{ id = "N04", pos = Vector3.new(70, 12.27, 43.5) },
	{ id = "N05", pos = Vector3.new(95, 12.27, 43.5) },
	{ id = "N06", pos = Vector3.new(110, 12.27, 43.5) },
	{ id = "N07", pos = Vector3.new(119.5, 12.27, 43.5) },
	{ id = "N08", pos = Vector3.new(119.5, 12.27, 32) },
	{ id = "N09", pos = Vector3.new(119.5, 12.27, 22) },
	{ id = "N10", pos = Vector3.new(119.5, 12.27, 16) },
}
Config.DanCarryRouteEdges = {
	{ "N01", "N02" }, { "N02", "N03" }, { "N03", "N04" }, { "N04", "N05" }, { "N05", "N06" },
	{ "N06", "N07" }, { "N07", "N08" }, { "N08", "N09" }, { "N09", "N10" },
}

return Config
