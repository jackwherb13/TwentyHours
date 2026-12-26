-- RacRoomsConfig (ModuleScript)
-- Settings for the RacRooms build script (floor 1 of the RAC).
-- Every room can be switched off on its own. Coordinates come from the floor 1
-- plan (cut at Y 3.9, walk surface Y -0.11, +X to the left, +Z up the page).
-- The build script checks the real walls with raycasts at runtime, so these
-- numbers only need to be close (within about 3 studs).

local C = {}

C.Enabled = true            -- master switch for everything in Workspace.RacRooms
C.ReadyAttribute = "RacFloor1Ready" -- Workspace attribute the Structural script sets when its walls/doors are done
C.ReadyTimeout = 30         -- build anyway after this many seconds if it never shows up
C.FloorY = -0.11            -- top of the floor 1 walk surface
C.ProbeHeight = 4           -- height above the floor used to look for walls
C.DefaultCeilingHeight = 14 -- used only when no ceiling is found above a room
C.WallThickness = 1
C.Debug = false             -- true prints every probe result to Output
C.SkipIfRacDetailsHas = false -- RacRooms owns the lobby AED, trophy case and checkout cage; true = skip ours if RacDetails has one

-- Lights. nil = follow ReplicatedStorage.JayModules.Config.HorrorLightsOff (then 20HoursDan.Config)
-- (missing flag counts as lights OFF, like horror mode). true/false forces them.
C.LightsOnOverride = nil

-- Doors (sliding, ProximityPrompt to open/close). Named "Entry"/"Gate" on purpose so
-- the old Doors script, which grabs anything named "door", leaves them alone.
C.DoorWidth = 7             -- never narrower than 6 unless the existing opening is narrower
C.DoorHeight = 9
C.DoorStartsOpen = false
C.DoorAutoOpenForNPC = true -- Jay (or any non-player Humanoid) opens a door when he gets close
C.DoorNPCRadius = 10
C.DoorSlideTime = 0.6

C.Colors = {
	MasonGreen = Color3.fromRGB(0, 82, 57),   -- #005239
	MasonGold = Color3.fromRGB(255, 199, 51), -- #FFC733
}

-- Rooms. Sides are named by axis: minX/maxX/minZ/maxZ (remember +X is to the LEFT on the plan).
C.Rooms = {
	FunctionalTraining = {
		Enabled = true,
		Title = "FUNCTIONAL TRAINING STUDIO",
		Subtitle = "Former Racquetball Court",
		-- "Room NorthEast 2", the old racquetball court west of Lynn Gym Hallway 2
		Bounds = { minX = 116, maxX = 155, minZ = -105.5, maxZ = -53.5 },
		ProbeSides = { "minX", "maxX", "minZ", "maxZ" },
		BuildMissingWalls = true,  -- only fills a side that has no wall at all
		EntrySide = "minX",        -- side facing Lynn Gym Hallway 2
		EntryAt = -69,             -- rough spot along that side
		InstallDoor = true,        -- only goes into an EMPTY opening (never over an existing door)
		Floor = "auto",            -- "auto" = add a floor only where none is found
		Ceiling = "auto",
	},
	MultiUse = {
		Enabled = false, -- nomultiuse Dec 23 2026: whole Multi-Use room removed (not built), Gabe request
		Title = "MULTI-USE ROOM",
		Subtitle = "Club Sports",
		-- "Room East 1", north of the Front Desk
		Bounds = { minX = 131, maxX = 155, minZ = 55, maxZ = 78 },
		ProbeSides = { "minX", "maxX", "minZ", "maxZ" },
		BuildMissingWalls = true,
		EntrySide = "minZ",        -- opening from the Front Desk lobby
		EntryAt = 145,
		InstallDoor = true,
		Floor = "auto",
		Ceiling = "auto",
	},
	AthleticTraining = {
		Enabled = true,
		Title = "ATHLETIC TRAINING ROOM",
		Subtitle = "Volleyball  |  Wrestling",
		-- the unlabeled room at the east end of the Athletic Recovery corridor, south of Hallway West
		Bounds = { minX = -35, maxX = -1.5, minZ = -40, maxZ = -12 },
		ExtraFloor = { { minX = -35, maxX = -7, minZ = -12, maxZ = -2.5 } }, -- north strip up to Hallway West
		ProbeSides = { "minX", "maxX", "minZ" },
		BuildMissingWalls = true,
		EntrySide = nil,           -- its openings already belong to the Structural door work
		InstallDoor = false,
		Floor = "auto",
		Ceiling = "auto",
	},
	AthleticRecoveryHall = {
		Enabled = true,
		Title = "ATHLETIC RECOVERY",
		Subtitle = "Athletic Training Room  >>",
		-- the corridor itself: only wall-mounted items so the walkway stays at least 7 studs clear
		Bounds = { minX = -7, maxX = 70, minZ = -12.5, maxZ = -2.8 },
		ProbeSides = { "minX", "minZ", "maxZ" },
		BuildMissingWalls = false,
		InstallDoor = false,
		Floor = "none",
		Ceiling = "none",
	},
	EquipmentCheckout = {
		Enabled = true,
		Title = "EQUIPMENT CHECKOUT",
		-- Front Desk lobby
		Bounds = { minX = 131, maxX = 155, minZ = 30, maxZ = 54.3 },
		ProbeSides = { "maxX", "maxZ" },
		BuildMissingWalls = false,
		InstallDoor = false,
		Floor = "none",
		Ceiling = "none",
	},
	LobbyTrophyCase = {
		Enabled = true,
		Title = "MASON VOLLEYBALL & WRESTLING",
		Bounds = { minX = 131, maxX = 155, minZ = 30, maxZ = 54.3 },
		ProbeSides = { "maxX", "maxZ" },
		BuildMissingWalls = false,
		InstallDoor = false,
		Floor = "none",
		Ceiling = "none",
		AED = true,                -- AED wall cabinet in the lobby
	},
}

return C
