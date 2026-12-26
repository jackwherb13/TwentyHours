-- ModuleScript: ReplicatedStorage/JayModules/RacBoostItems/Config
-- Settings, floor pickups (5 total: 3 Brady Ruth, 2 Geek Bar; Smelling Salts are chest-only),
-- and 3 Floor 1 loot chests with CS-style reveal UI.

local Config = {}

Config.Items = {
	GeekBar = "JaysGeekBar",
	ChestGeekBar = "ChestGeekBar",
	SmellingSalts = "AlexLillySmellingSalts",
	BradyRuth = "BradyRuthEnergy",
	GrabberHook = "GrabberHook", -- GrabberHook
	CrumbleCookie = "CrumbleCookie", -- CrumbleCookie
}

-- Shared Geek Bar stun set (both JaysGeekBar and ChestGeekBar use the exact same puff/stun/cooldown path)
Config.GeekBarItems = {
	JaysGeekBar = true,
	ChestGeekBar = true,
}

Config.GeekBar = {
	StunRange = 12,        -- studs from player to Jay
	MinFacingDot = 0.25,   -- roughly in front of the player (~75 deg half-cone)
	StunDuration = 3.5,    -- seconds Jay is stunned
	Cooldown = 3.0,        -- seconds between puffs (Gabe 8:07 PM: 3 s; was 7.0, originally 9.0)
}

Config.SmellingSalts = {
	Duration = 20.0,       -- seconds of unlimited sprint
	WalkSpeed = 16,
	SprintSpeed = 24,
}

Config.BradyRuth = {
	Duration = 20.0, -- seconds of client-only night vision (only the drinker sees it)
	-- Night vision look: readable but still moody. Applied locally; NightLock keeps pushing these back,
	-- so the client re-asserts them every frame while the effect is on.
	Ambient = Color3.fromRGB(70, 82, 78),
	OutdoorAmbient = Color3.fromRGB(70, 82, 78),
	ExposureTarget = -0.35, -- from NightLock's -1.5
	DefaultNightExposure = -1.5,
	CCName = "RacBradyRuthNightVision",
	CCBrightness = 0, -- NightLock zeroes any ColorCorrection with Brightness > 0
	CCContrast = 0.08,
	CCSaturation = -0.1,
	CCTint = Color3.fromRGB(200, 230, 225), -- slight green-blue
	CandleRangeBonus = 8, -- studs added to the drinker's own CandleGlow Range (26 -> ~34; was 4 when the candle Range was 13, scaled with it)
}

Config.PickupsFolderName = "RacBoostPickups"

-- Floor pickups are OFF (Gabe, Dec 21 2026 6:24 PM PT: "None of the items should be available on the floor.
-- They should just be able to be out of a chest."). Boost items now come only from the loot chests.
-- To revert, set Config.FloorPickupsEnabled = true (the old 5 entries are kept below, unused while disabled).
Config.FloorPickupsEnabled = false

-- Old 5 Floor 1 pickups (3 Brady Ruth + 2 extra Geek Bar). Smelling Salts were always chest-only.
Config.FloorPickups = {

	-- 3x Brady Ruth Energy Drink
	{
		id = "BradyRuth_Freshens",
		itemId = "BradyRuthEnergy",
		area = "Freshens Lounge (by vending machine)",
		pos = Vector3.new(121.5, -0.11, 57.0),
		yOffset = 0.35,
	},
	{
		id = "BradyRuth_FrontDesk",
		itemId = "BradyRuthEnergy",
		area = "Front Desk Lobby (beside counter)",
		pos = Vector3.new(146.5, -0.11, 48.0),
		yOffset = 0.35,
	},
	{
		id = "BradyRuth_LowerFitness",
		itemId = "BradyRuthEnergy",
		area = "Lower Fitness (by treadmills)",
		pos = Vector3.new(148.5, -0.11, 14.5),
		yOffset = 0.35,
	},

	-- 2x JaysGeekBar (extra world pickups in addition to VapeDrawerChest)
	{
		id = "GeekBar_WeightRoom1",
		itemId = "JaysGeekBar",
		area = "Weight Room 1 (by cubbies)",
		pos = Vector3.new(150.5, -0.11, -6.0),
		yOffset = 0.45,
	},
	{
		id = "GeekBar_LinnGym",
		itemId = "JaysGeekBar",
		area = "Linn Gym Court A (west sideline)",
		pos = Vector3.new(19.0, -0.11, -42.0),
		yOffset = 0.45,
	},
}

-- Active floor pickup list: empty while Config.FloorPickupsEnabled is false.
Config.Pickups = if Config.FloorPickupsEnabled then Config.FloorPickups else {}

-- Floor 1 Loot Chests
Config.LootChests = {
	-- Studio-only debug toggle: set true in Studio to force the 10% Legendary roll every time.
	-- Ignored outside Roblox Studio (RunService:IsStudio() must be true).
	ForceLegendary = false,

	FolderName = "RacLootChests",
	RollDuration = 4.4,    -- seconds for ease-out spin
	StripCardCount = 42,   -- total cards in the scrolling strip
	WinningIndex = 34,     -- 1-based index where the server-chosen item lands
	AutoCloseDelay = 3.2,  -- seconds after reveal before auto-dismiss

	-- Verified Roblox audio library IDs already used in this game
	Sounds = {
		Creak = "rbxassetid://9112893331",           -- chest lid creak
		Tick = "rbxassetid://9116742347",            -- crisp mechanical strip tick (sped up to 2.6x)
		CommonReveal = "rbxassetid://1840525342",    -- Harp Glissando (A)
		LegendaryReveal = "rbxassetid://1836473422", -- Victory Fanfare Sting
	},

	-- Normalized percent-scale loot table (sums to 100.0 when all items are registered).
	-- Unregistered item IDs are skipped at init and remaining weights are normalized to 100%.
	Pool = {
		{ itemId = "BradyRuthEnergy", rarity = "COMMON", weight = 16.75 },
		{ itemId = "ChestGeekBar", rarity = "COMMON", weight = 16.75 },
		{ itemId = "PaulsHelmet", rarity = "COMMON", weight = 16.75 }, -- owner must use id "PaulsHelmet"
		{ itemId = "CrumbleCookie", rarity = "COMMON", weight = 16.75 }, -- CrumbleCookie
		{ itemId = "AlexLillySmellingSalts", rarity = "UNCOMMON", weight = 9 },
		{ itemId = "IndianaShorts", rarity = "RARE", weight = 5 }, -- rb67 IndianaShorts
		{ itemId = "Frisbee", rarity = "RARE", weight = 5 }, -- rb68 Frisbee
		{ itemId = "Volleyball", rarity = "EPIC", weight = 10 }, -- owner must use id "Volleyball"
		{ itemId = "GrabberHook", rarity = "LEGENDARY", weight = 2 }, -- GrabberHook
		{ itemId = "JacksonDartJersey", rarity = "LEGENDARY", weight = 2 }, -- owner must use id "JacksonDartJersey"
	},

	-- 4 loot chests, "kind of hidden": tucked into corners / beside props, findable with a flashlight.
	-- pos is the floor point under the chest centre (server raycast-snaps it onto the floor below).
	-- yaw: 0 = front/lock faces -Z, 90 = faces -X, -90 = faces +X, 180 = faces +Z.
	Spawns = {
		-- rb66: exactly 5 chests (MultiUse and RacGym removed)
		{
			id = "LootChest_JayRoom",
			displayName = "Supply Chest",
			room = "Jay's room in NE2 (south wall, between the chair and the vape drawer)",
			pos = Vector3.new(124.5, -0.05, -121.3),
			yaw = 180, -- back to the south wall, front faces +Z into the room
		},
		{
			id = "LootChest_MensLocker",
			displayName = "Supply Chest",
			room = "Men's Locker Room extension (new south wall, under the code note, facing the opening X -7.00..-4.05)", -- rbPHASE2
			pos = Vector3.new(-5.525, -0.11, -1.43), -- rbPHASE2: back 0.04 off Strip_SouthLinerM face Z -2.52, centred on the opening
			yaw = 180, -- back to the new south wall, front faces +Z into the bay
		},
		{
			id = "LootChest_Overlook",
			displayName = "Supply Chest",
			room = "Upstairs key-locked room (north wall, opposite the locked gate)",
			pos = Vector3.new(104.0, 12.16, 76.15),
			yaw = 0, -- back to the north wall, front faces -Z into the room
		},
		{
			id = "LootChest_LinnHall",
			displayName = "Supply Chest",
			room = "Lynn Gym (southwest corner, west wall)",
			pos = Vector3.new(13.6, -0.11, -119.4),
			yaw = -90, -- long side along the west wall, front faces +X into the gym
		},
		{
			id = "LootChest_Basement",
			displayName = "Supply Chest",
			room = "Basement Gym Junk Room (north wall, between Chair_Junk and the snapped bench)",
			pos = Vector3.new(-15.0, -16.0, 7.9),
			yaw = 0, -- back to the north wall, front faces -Z into the room
			basement = true,
		},
	},
}

return Config
