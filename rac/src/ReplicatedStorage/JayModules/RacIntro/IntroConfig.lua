-- IntroConfig (ModuleScript): settings shared by RacIntro (server) and RacIntroClient (client).
-- Opening sequence (Gabe, Dec 17 2026; rb37 overhaul Dec 21 2026):
--   map ready + preload + build bio cards -> alternating lit RAC flyover & monster bio cards -> START ->
--   front of the RAC lit -> flicker -> single-signal same-frame power-out boom -> pitch black -> game starts.
local C = {}

C.Enabled = true

-- Where you start: just inside the RAC's front doors (Front Desk lobby, X 131..155, Z 30..54.3; the front wall
-- with the main doors is at X ~154.7, EXIT sign at 153, 40), facing west into the lobby.
-- To move it in Studio: put an anchored Part named "RacIntroSpawn" in Workspace (its front face = facing).
C.SpawnPartName = "RacIntroSpawn"
C.FrontSpawn = Vector3.new(148, 0, 41) -- X, (Y found by a floor ray), Z
C.FrontLookAt = Vector3.new(128, 0, 46) -- look toward this point (flattened)
C.FrontSearchRadius = 6 -- if the spot is blocked, try nearby spots up to this far

-- While the START screen is up the character waits on an invisible pad high above the front of the RAC,
-- out of reach of Dan, Jay and the interns (Jay only targets Y -3..7, Dan only his floor).
C.HoldHeight = 260
C.HoldPadName = "RacIntroHoldPad"

-- Server readiness: required workspace attributes / instances and how long to wait for each.
C.Required = {
	{ kind = "child", name = "RAC_Tour", label = "Loading the RAC" },
	{ kind = "attr", name = "RacFloor1Ready", label = "Building floor 1" },
	{ kind = "attr", name = "RacRoomsReady", label = "Building rooms" },
	{ kind = "child", name = "RacDetails", label = "Placing details" },
	{ kind = "child", name = "JayPickups", label = "Placing items" },
}
C.Optional = { "RacNE2Ready", "RacBasementReady", "DanStairZonesReady" } -- waited for briefly, never required
C.RequiredTimeout = 45 -- seconds per required step, then it moves on (never deadlocks)
C.RequiredTotalCap = 60 -- rb26: all required steps together never wait longer than this
C.OptionalTimeout = 3 -- rb37: give RacBasement a beat so basement shots + models are ready before flyover
C.SettleSeconds = 0.3 -- after everything reports ready

-- Client loading timeouts
C.ClientLoadedTimeout = 15 -- game:IsLoaded()
C.ClientServerReadyTimeout = 75 -- server "map built" (attribute + event); START unlocks anyway after this
C.ClientCharacterTimeout = 20
C.ClientStreamTimeout = 6
C.ClientPreloadTimeout = 3.5 -- ContentProvider:PreloadAsync never holds START longer than this
C.ClientMaxWait = 100 -- absolute cap: START unlocks after this no matter what

-- Timeline after START (seconds after the server's start time)
C.LeadIn = 0.6 -- server teleports, client builds/holds lights, then the START screen fades
C.LitSeconds = 3.4 -- how long the RAC stays lit before the flicker
C.Flicker = { -- {start, length, level} : level 0 = dark, 0.35 = brownout
	{ 0.00, 0.07, 0 },
	{ 0.16, 0.05, 0.35 },
	{ 0.30, 0.12, 0 },
	{ 0.50, 0.06, 0.2 },
}
C.FlickerSeconds = 0.68 -- boom comes right after the flicker
C.AfterBoomSeconds = 1.8 -- movement is released this long after the boom
C.GraceSeconds = 8 -- Dan / Jay can't catch you for this long after the game starts

-- Intro lights (client only; legacy rig off in rb31+, real RAC lights + balanced Lighting do the work)
C.Lights = {
	Area = { minX = 112, maxX = 155, minZ = 28, maxZ = 56 },
	Spacing = 8,
	Center = Vector2.new(140, 42),
	MaxFixtures = 30,
	DefaultCeiling = 12,
	DropBelowCeiling = 2.5,
	EmitterHeight = 14,
	Brightness = 4.6,
	Range = 46,
	SurfaceBrightness = 1.8,
	SurfaceRange = 30,
	FillHeight = 5,
	FillDistances = { 0, 10, 20 },
	Color = Color3.fromRGB(236, 244, 255),
	TubeColor = Color3.fromRGB(245, 250, 255),
	PlayerFill = { Brightness = 5, Range = 45 },
	UseRig = false,
}

-- rb37: consistent, balanced indoor RAC lighting from join until the single-signal blackout boom.
-- Owned exclusively by RacIntroClient while LocalPlayer.RacIntroLit == true and RacGameStarted ~= true.
-- Lowered from harsh noon Brightness 2 / Exposure 0.2 to natural indoor fluorescent levels so every room
-- (lobby, gyms, hallways, locker rooms, training room, basement) reads evenly without blown-out highlights.
-- rb47 (Gabe, Dec 21 2026 6:24 PM: the lit intro "literally looks like I'm looking at the sun... make it look
-- like there's actual light coming out of the lights, instead of the sun"): the lit intro is now an indoor
-- building at NIGHT lit by its own fixtures (C.FixtureLights below). No sun (ClockTime 0, Brightness low),
-- low OutdoorAmbient, a dim warm-grey Ambient so unlit corners and the basement stay readable, sky light
-- contribution almost off, exposure slightly negative. Bloom / SunRays are disabled while lit.
C.RacLit = {
	ClockTime = 0,
	Brightness = 0.25,
	Ambient = Color3.fromRGB(50, 47, 43),
	OutdoorAmbient = Color3.fromRGB(20, 21, 26),
	EnvironmentDiffuseScale = 0.1,
	EnvironmentSpecularScale = 0.1,
	ExposureCompensation = -0.2,
	FogEnd = 10000,
	AtmosphereDensity = 0, -- NightLock's black haze (0.3) cleared while lit
	DisableBloom = true, -- rb47: no bloom glow while lit
	DisableSunRays = true, -- rb47: no sun rays while lit
	ZeroAtmosphereGlare = true, -- rb47: atmosphere glare/haze can't glow while lit
	GlobalShadows = true,
	-- real lights under these Workspace names stay as they are (finale / scare lights)
	SkipNames = { "RacEndingPlaza", "RacBasementScares" },
	-- rb37: no periodic full-Workspace rescans during the flyover (one scan after map ready + DescendantAdded)
	RescanAt = {},
}

-- rb47: intro-only fixture lights (client) placed just under the RAC's real ceiling light panels.
-- Panels = RAC_Tour models named rectangle_lights* / long_rectangle_lights* / circle_lights*, plus the
-- high-bay markers RAC_Tour._Lights.PointLight* (Y >= 14) over the gyms. Picked nearest-first around each
-- flyover shot (floor band matched to the shot), spaced MinSpacing apart, capped at MaxTotal.
-- Plus a few dim fills at the basement shot spots (the basement has no ceiling panels).
-- All live in Workspace.RacIntroFixtureLights (never replicated: created on the client) and are destroyed
-- in the same blackout as everything else.
C.FixtureLights = {
	Enabled = true,
	FolderName = "RacIntroFixtureLights",
	MaxTotal = 76,
	PerShot = 7,
	ShotRadius = 48,
	MinSpacing = 7,
	Color = Color3.fromRGB(255, 244, 226), -- warm-neutral white
	PanelDrop = 0.35, -- studs below the panel's underside
	Panel = { Brightness = 1.8, Range = 17, Angle = 115 }, -- SurfaceLight, Face Bottom
	HighBay = { Brightness = 2.2, Range = 32 }, -- PointLight in the gyms
	Basement = { Brightness = 0.9, Range = 16 }, -- PointLight fills
	Shadows = false,
	BasementFills = {
		Vector3.new(-26.0, -5.6, 4.0), -- DeadEnd1 (narrowing corridor)
		Vector3.new(-38.0, -9.6, 4.0), -- DeadEnd2 / DeadEnd3 (far dead end)
		Vector3.new(-8.5, -5.6, 33.3), -- StorageCages
		Vector3.new(-14.5, -5.6, 42.5), -- CorridorNorth
	},
}

-- Horror values written back on the exact blackout frame = NightLockServer's TARGET + Atmosphere density
C.HorrorLightingRestore = {
	ClockTime = 0,
	Brightness = 0,
	Ambient = Color3.new(0, 0, 0),
	OutdoorAmbient = Color3.new(0, 0, 0),
	EnvironmentDiffuseScale = 0,
	EnvironmentSpecularScale = 0,
	ExposureCompensation = -1.5,
	FogEnd = 100000,
	AtmosphereDensity = 0.3,
}

C.IntroLighting = {
	TourExposure = 0.0,
	TourCC = 0.0,
	LitExposure = 0.0,
	LitCC = 0.0,
	AtmosphereDensity = 0,
}

C.Sounds = {
	Hum = { Id = 9112823813, Volume = 0.35, Looped = true },
	HumLow = { Id = 9114245063, Volume = 0.25, Looped = true },
	Crackle = { Id = 9116275998, Volume = 0.7 },
	Slam = { Id = 9119727134, Volume = 1, Speed = 0.85 },
	Boom = { Id = 9125484709, Volume = 1 },
	MetalBoom = { Id = 9116892160, Volume = 0.65, Speed = 0.9 },
	PowerDown = { Id = 9117872898, Volume = 0.8 },
	FallbackBoom = { Id = 9126003568, Volume = 1, Speed = 0.55 },
	FallbackCrackle = { Id = 9116604192, Volume = 0.6, Speed = 2 },
}

-- rb37: alternating flyover + monster roster.
-- Keeps all 11 existing locations and adds 4 real-map shots (Second Floor Corridor + 3 Basement rooms)
-- so every monster bio card follows a shot of the real room where that monster lives:
--   Front Desk -> RAC Gym -> [JAY] -> RAC Gym Hallway -> RAC Gym Court ->
--   Second Floor Corridor -> [DAN] -> Multi-Use Room -> [THE INTERNS] ->
--   Linn Gym -> Mens VB Locker Room -> Womens VB Locker Room ->
--   Athletic Training Room -> [KYLE] -> Athletic Recovery Corridor -> West Stair Hall ->
--   Basement Dead-End Corridor -> [THE HALLWAY GUY] ->
--   Basement Storage Cages -> [THE CAPTIVE] ->
--   Basement North Corridor -> [RAT-MAN]
C.Tour = {
	Enabled = true,
	ShotSeconds = 3.2,
	FadeIn = 0.4,
	FadeOut = 0.35,
	Fov = 62,
	MaxFloorBelow = 24,
	PreviewLights = false,
	Shots = {
		{
			name = "Athletic Training Room", caption = "ATHLETIC TRAINING ROOM",
			seconds = 2.6, -- rb54: shorter so Kyle + Stephanie finish before players usually press START
			from = Vector3.new(-12, 4.6, -6), fromLook = Vector3.new(-30, 3, -7.6),
			to = Vector3.new(-14, 4.6, -6.5), toLook = Vector3.new(-30, 3, -7.6),
		},
		-- -> Bio Card: KYLE
		{
			name = "Linn Gym Hallway Closets", caption = "LINN GYM HALLWAY  -  CLOSET DOORS",
			seconds = 2.6, -- rb54: shorter so Kyle + Stephanie finish before players usually press START
			-- Real Lynn Gym Hallway 1 closet wall (RacClosets Config: doors X 92.85/85.80/76.95, wall Z -2.82, hallway centre Z -7.5);
			-- door 3 (X 76.95, right-most) hides Stephanie
			from = Vector3.new(88.0, 5.0, -8.6), fromLook = Vector3.new(76.95, 3.4, -2.8),
			to = Vector3.new(84.5, 4.8, -8.2), toLook = Vector3.new(76.95, 3.4, -2.8),
		},
		-- -> Bio Card: STEPHANIE
		{
			name = "Front Desk", caption = "FRONT DESK  -  RAC LOBBY",
			from = Vector3.new(153, 6.5, 31.5), fromLook = Vector3.new(140, 4.5, 50),
			to = Vector3.new(150.5, 6.2, 36.5), toLook = Vector3.new(137, 4.2, 50),
		},
		{
			name = "RAC Gym", caption = "RAC GYM  -  HOME OF MASON VOLLEYBALL",
			from = Vector3.new(73, 13, 58), fromLook = Vector3.new(24, 4, 100),
			to = Vector3.new(71, 13, 63), toLook = Vector3.new(18, 4, 106),
		},
		-- -> Bio Card: JAY
		{
			name = "RAC Gym Hallway", caption = "RAC GYM HALLWAY",
			from = Vector3.new(56, 6.5, 43), fromLook = Vector3.new(120, 5, 41),
			to = Vector3.new(66, 6.3, 42), toLook = Vector3.new(128, 4.8, 41),
		},
		{
			name = "RAC Gym Court", caption = "RAC GYM  -  CHAMPIONSHIP BANNERS",
			from = Vector3.new(8, 7, 85), fromLook = Vector3.new(50, 5, 80),
			to = Vector3.new(12, 7, 88), toLook = Vector3.new(52, 5, 82),
		},
		{
			name = "Second Floor Corridor", caption = "SECOND FLOOR  -  UPPER CORRIDOR",
			-- Real Floor 2 hallway (FloorY ~12.3, Dan's patrol level)
			from = Vector3.new(52, 17.0, 41.5), fromLook = Vector3.new(112, 16.0, 41.5),
			to = Vector3.new(64, 17.0, 41.5), toLook = Vector3.new(120, 16.0, 41.5),
			allowAnyFloor = true,
		},
		-- -> Bio Card: DAN
		{
			name = "Multi-Use Room", caption = "MULTI-USE ROOM  -  CLUB SPORTS",
			from = Vector3.new(143, 5, 57.5), fromLook = Vector3.new(143, 3.5, 76),
			to = Vector3.new(143, 5, 60), toLook = Vector3.new(143, 3.5, 76),
		},
		-- -> Bio Card: THE INTERNS
		{
			name = "Linn Gym", caption = "LINN GYM  -  COURT A",
			from = Vector3.new(88, 12, -45), fromLook = Vector3.new(34, 3, -62),
			to = Vector3.new(84, 11.5, -49), toLook = Vector3.new(30, 3, -65),
		},
		{
			name = "Mens VB Locker Room", caption = "MEN'S VOLLEYBALL LOCKER ROOM",
			from = Vector3.new(-19.6, 5.4, 23.6), fromLook = Vector3.new(-16, 2.8, 10),
			to = Vector3.new(-19.2, 5.2, 21.6), toLook = Vector3.new(-16, 2.8, 10),
		},
		{
			name = "Womens VB Locker Room", caption = "WOMEN'S VOLLEYBALL LOCKER ROOM",
			from = Vector3.new(-5.6, 4.6, 19.5), fromLook = Vector3.new(-5.6, 2.8, 8.5),
			to = Vector3.new(-5.6, 4.6, 17.5), toLook = Vector3.new(-5.6, 2.8, 8.5),
		},
		{
			name = "Athletic Recovery Corridor", caption = "ATHLETIC RECOVERY CORRIDOR",
			from = Vector3.new(4, 4.5, -7.6), fromLook = Vector3.new(45, 4, -7.6),
			to = Vector3.new(10, 4.5, -7.6), toLook = Vector3.new(50, 4, -7.6),
		},
		{
			name = "West Stair Hall", caption = "WEST STAIR HALL",
			from = Vector3.new(-12, 4.5, 40), fromLook = Vector3.new(-27.5, 5.5, 40),
			to = Vector3.new(-15, 4.5, 40), toLook = Vector3.new(-27.5, 5.5, 40),
		},
		{
			name = "Basement Dead-End Corridor", caption = "BASEMENT  -  NARROWING CORRIDOR",
			-- Real RacBasement Room_DeadEnd1 (X -32.4..-20.4, Z 1.6..6.4, FloorY -16, ceil -4.4)
			from = Vector3.new(-21.5, -11.5, 4.0), fromLook = Vector3.new(-40.0, -12.8, 4.0),
			to = Vector3.new(-25.5, -11.5, 4.0), toLook = Vector3.new(-43.0, -12.8, 4.0),
			allowAnyFloor = true,
		},
		-- -> Bio Card: THE HALLWAY GUY
		{
			name = "Basement Far Dead End", caption = "BASEMENT  -  FAR DEAD END",
			-- Real RacBasement DeadEnd2 -> DeadEnd3 (X -46..-32.8, Z 2.7..5.3, FloorY -16, ceil -8.8..-9.6)
			from = Vector3.new(-33.5, -12.4, 4.0), fromLook = Vector3.new(-45.3, -13.6, 4.0),
			to = Vector3.new(-37.8, -12.6, 4.0), toLook = Vector3.new(-45.3, -13.6, 4.0),
			allowAnyFloor = true,
		},
		-- -> Bio Card: THE GRINNING MAN
		{
			name = "Basement Storage Cages", caption = "BASEMENT  -  STORAGE CAGES",
			-- Real RacBasement Room_StorageCages (X -15..-2, Z 26.6..40.1, FloorY -16, looking toward Cage3)
			from = Vector3.new(-10.0, -11.5, 29.0), fromLook = Vector3.new(-4.5, -13.0, 36.5),
			to = Vector3.new(-8.8, -11.5, 32.2), toLook = Vector3.new(-4.5, -13.0, 36.5),
			allowAnyFloor = true,
		},
		-- -> Bio Card: THE CAPTIVE
		{
			name = "Basement Storage Cage 2", caption = "BASEMENT  -  STORAGE CAGE 2",
			-- Real RacBasement Room_StorageCages looking into Cage2 (-12.9, -16, 35.4)
			from = Vector3.new(-8.2, -11.6, 36.2), fromLook = Vector3.new(-12.9, -13.0, 35.4),
			to = Vector3.new(-9.6, -11.6, 35.6), toLook = Vector3.new(-12.9, -13.0, 35.4),
			allowAnyFloor = true,
		},
		-- -> Bio Card: THE CRAWLER
		{
			name = "Basement North Corridor", caption = "BASEMENT  -  NORTH CORRIDOR",
			-- Real RacBasement Room_CorridorNorth (X -27..-2, Z 40.1..44.9, FloorY -16, ceil -4.4)
			from = Vector3.new(-24.5, -11.5, 42.5), fromLook = Vector3.new(-4.0, -12.0, 42.5),
			to = Vector3.new(-18.5, -11.5, 42.5), toLook = Vector3.new(-4.0, -12.0, 42.5),
			allowAnyFloor = true,
		},
		-- -> Bio Card: RAT-MAN
	},
}

C.Ui = {
	Title = "20 HOUR WEEKS",
	Subtitle = "GEORGE MASON UNIVERSITY  -  RECREATION & ATHLETIC COMPLEX",
	DisplayOrder = 1500, -- above every other game ScreenGui (NE2 jumpscare 1000, game over 200)
	Gold = Color3.fromRGB(255, 199, 51),
	Green = Color3.fromRGB(0, 82, 57),
}

return C
