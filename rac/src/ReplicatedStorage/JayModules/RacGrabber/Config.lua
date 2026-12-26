-- ModuleScript: ReplicatedStorage/JayModules/RacGrabber/Config
-- Configuration and server-authoritative exploit guard bounds for the Legendary Grabber Hook.
-- Zero Neon, zero Light, zero "door" in any instance name, never uses sound 9114826037.

local Config = {}

Config.ItemId = "GrabberHook"
Config.MaxRange = 60 -- studs
Config.MinRange = 2.5 -- studs
Config.PullMinDuration = 0.6 -- seconds
Config.PullMaxDuration = 0.9 -- seconds
Config.PullSpeed = 65 -- studs/sec target speed (clamped to PullMinDuration..PullMaxDuration)
Config.SurfaceOffset = 2.6 -- studs back along hit normal for landing
Config.FloorSnapDist = 7.0 -- studs downward to snap standing feet onto a floor if near one
Config.ClearanceSize = Vector3.new(2.2, 4.8, 2.2) -- HRP standing clearance box
Config.ClearanceStepBack = 1.5 -- studs per step toward player if landing box is blocked
Config.ClearanceMaxSteps = 6
Config.ClientCooldown = 0.35 -- seconds between client click sends

-- Verified Roblox audio ID already used in this game (never 9114826037)
Config.ClampSoundId = "rbxassetid://9116742347"

-- Server-side exploit guard AABBs (world studs).
-- Each bound cites the exact game module it was derived from.
Config.Guards = {
	-- Source: RacKeyRoom/init.server.lua (lines 55-56, 315-316)
	KeyRoom = {
		minX = 84.5, maxX = 123.5,
		minY = 11.5, maxY = 22.0,
		minZ = 52.5, maxZ = 78.2,
	},

	-- Source: RacCigarRoom/Config.lua (lines 22-37) + gate bay up to Z 35.25
	CigarRoom = {
		{ minX = 10.8, maxX = 24.8, minY = 11.8, maxY = 22.0, minZ = -10.0, maxZ = 35.25 }, -- Main + bay
		{ minX = 24.8, maxX = 33.6, minY = 11.8, maxY = 22.0, minZ = 19.8,  maxZ = 35.25 }, -- Annex
	},

	-- Source: RacDetails/Config.lua (lines 78-79, 88, 101); keypads 25134 (MVB) and 70842 (WVB)
	MensLocker = {
		entryId = "MVB_LockerEntry",
		minX = -11.2, maxX = -0.2,
		minY = -1.0,  maxY = 11.5,
		minZ = 3.5,   maxZ = 33.2,
	},
	WomensLocker = {
		entryId = "WVB_LockerEntry",
		minX = -22.9, maxX = -11.4,
		minY = -1.0,  maxY = 11.5,
		minZ = 3.5,   maxZ = 33.2,
	},

	-- Source: RacCigarRoom/Config.lua line 23 (Floor 2 CeilingY = 21.50); basement floor Y = -16
	RoofMaxY = 21.5,

	-- grabber GrabberHook: real playable volumes (replace the loose RAC_Tour bounding box).
	-- Source: floor-slab collision boxes (top Y 0.00 / 0.09, footprint > 30 sq studs) in the saved map's
	-- RAC_Tour._Collision and GameAdditions locker floors, cross-checked against the RACGEO2 CHILD/FLOOR dumps.
	-- Each rect is { minX, maxX, minZ, maxZ }, padded 0.5 studs so a point on the inside face of an exterior wall counts.
	Floor1Volumes = {
		{ -28.64, 83.13, 90.49, 136.85 },
		{ 96.58, 100.85, -96.54, -55.05 },
		{ 96.65, 101.17, -122.53, -95.29 },
		{ 96.62, 100.88, -56.06, -37.82 },
		{ 26.37, 42.16, -17.53, 49.71 },
		{ 154.85, 165.12, -55.09, -25.84 },
		{ 84.66, 100.92, 51.17, 78.42 },
		{ 10.34, 58.91, -122.83, -37.85 },
		{ 99.81, 155.92, -123.32, 77.91 },
		{ 10.58, 27.35, -38.87, -11.88 },
		{ 57.86, 97.67, -122.55, -37.82 },
		{ -2.12, 27.41, -12.78, 48.22 },
		{ 36.23, 85.72, 48.70, 52.48 },
		{ 26.97, 85.71, 48.47, 52.73 },
		{ 41.13, 100.91, -12.82, 49.95 },
		{ 41.09, 100.86, -17.37, -11.83 },
		{ 26.34, 100.87, -38.86, -16.33 },
		{ -35.89, -1.09, -40.75, 46.49 },
		{ -26.32, 85.70, 46.06, 97.17 },
		{ -11.58, 0.19, 3.23, 33.53 },
		{ -23.28, -11.00, 3.23, 33.53 },
	},
	-- grabber GrabberHook: floor-2 floor slabs (top Y 12.27 / 12.28), same sources.
	Floor2Volumes = {
		{ 103.77, 134.04, 24.20, 29.30 },
		{ -117.25, -86.30, 34.78, 37.47 },
		{ 114.99, 134.03, 28.24, 39.29 },
		{ -121.89, -86.43, 37.33, 45.71 },
		{ -121.86, -86.31, 34.82, 39.96 },
		{ -74.73, -23.05, 44.58, 48.75 },
		{ 83.37, 123.64, 68.12, 74.50 },
		{ -3.56, 123.46, 46.59, 48.26 },
		{ -97.82, -24.46, 67.74, 72.45 },
		{ 83.11, 123.63, 73.37, 78.74 },
		{ -54.57, 123.47, 45.43, 47.26 },
		{ 83.64, 123.66, 63.12, 69.25 },
		{ -22.78, 105.00, 33.03, 38.20 },
		{ 84.44, 123.45, 51.38, 53.75 },
		{ 83.90, 123.68, 57.88, 64.25 },
		{ -21.31, 123.47, 45.79, 47.51 },
		{ 84.17, 123.45, 52.63, 59.00 },
		{ -15.56, 123.47, 46.05, 47.76 },
		{ 113.80, 155.50, -26.99, -9.42 },
		{ 103.97, 123.49, 38.20, 45.51 },
		{ -69.07, 123.47, 44.63, 46.51 },
		{ -64.32, 123.47, 44.89, 46.76 },
		{ 113.88, 164.98, -55.05, -25.96 },
		{ -74.07, 123.47, 44.36, 46.26 },
		{ -47.31, 104.99, 36.70, 45.45 },
		{ -47.27, 104.78, 23.71, 34.45 },
		{ -59.57, 123.47, 45.16, 47.01 },
		{ -83.82, 123.47, 43.83, 45.76 },
		{ -87.76, -33.74, 11.53, 24.51 },
		{ -78.82, 123.47, 44.10, 46.01 },
		{ -87.32, -46.29, 36.07, 44.95 },
		{ -116.43, -19.87, -69.52, -41.10 },
		{ 53.94, 123.46, 49.53, 51.01 },
		{ 48.94, 123.46, 49.26, 50.75 },
		{ -22.10, 0.98, -40.93, -17.87 },
		{ -21.90, 11.91, -18.94, -1.59 },
		{ 28.94, 123.46, 48.20, 49.76 },
		{ -96.31, -19.12, -69.68, -68.06 },
		{ -0.10, 12.23, -40.61, -17.83 },
		{ -110.01, 134.04, 23.25, 25.30 },
		{ 33.94, 123.46, 48.46, 50.01 },
		{ -116.44, -20.99, -42.55, 12.84 },
		{ 38.94, 123.46, 48.73, 50.25 },
		{ 43.94, 123.46, 49.00, 50.50 },
		{ -9.56, 123.47, 46.32, 48.01 },
		{ -68.89, -24.47, 69.38, 72.70 },
		{ -22.24, 133.88, -2.70, 24.80 },
		{ -122.09, -23.09, 43.08, 58.24 },
		{ -122.29, -23.79, 52.58, 67.71 },
		{ 99.83, 115.43, -96.51, -65.73 },
		{ 2.44, 123.46, 46.86, 48.51 },
		{ -34.80, -21.25, 11.78, 24.32 },
		{ 99.97, 115.09, -66.77, -30.99 },
		{ 10.85, 113.16, -13.34, -1.26 },
		{ -116.24, -86.71, 11.39, 24.51 },
		{ 100.16, 113.47, -32.04, -12.75 },
		{ 8.44, 123.46, 47.13, 48.76 },
		{ -122.26, -24.24, 62.08, 72.21 },
		{ 16.64, 113.41, -13.57, -12.00 },
		{ 18.94, 123.46, 47.67, 49.26 },
		{ -121.80, -46.25, 23.46, 35.95 },
		{ 13.94, 123.46, 47.40, 49.01 },
		{ 23.94, 123.46, 47.93, 49.51 },
		{ -120.80, -46.28, 34.71, 36.20 },
	},
	-- grabber GrabberHook: basement rooms + lower stair flight + stairwell shaft.
	-- Source: RacBasement/init.server.lua room(...) calls (lines 537-546) and stair constants (lines 49-60).
	BasementVolumes = {
		{ -31.80, -26.60, 39.70, 46.70 },
		{ -27.40, -1.60, 39.70, 45.30 },
		{ -27.40, -14.60, 26.20, 40.50 },
		{ -15.40, -1.60, 26.20, 40.50 },
		{ -7.80, -2.20, 9.20, 27.00 },
		{ -15.80, -7.00, 13.20, 22.40 },
		{ -20.80, -0.20, -2.80, 10.00 },
		{ -32.80, -20.00, 1.20, 6.80 },
		{ -40.80, -32.00, 1.90, 6.10 },
		{ -46.80, -40.00, 2.10, 5.90 },
		{ -35.80, -29.67, 42.20, 46.30 },
		{ -47.40, -35.00, 37.60, 46.30 },
	},
	-- grabber GrabberHook: vertical bands (hit/landing point Y). Basement: below BasementMaxY.
	-- Floor 1 band: BasementMaxY..FloorSplitY (floor-1 ceiling underside is 8.98, floor-2 slab top 12.27).
	BasementMaxY = -1.0,
	-- grabber GrabberHook (b): floor-1 / floor-2 split = floor-2 slab top 12.27. Floor-1 ceiling underside is 8.59 and the
	-- floor-2 slab underside is 11.87, so both stay in the floor-1 band; a hit on the floor-2 floor (>= 12.27) is floor 2.
	FloorSplitY = 12.27,
	Floor2CeilingY = 21.5,
	-- grabber GrabberHook (a): stairwells between floor 1 and floor 2, added to the building footprint.
	-- Main stair: RACGEO2 main_stairs_railing_plus_8 / 2nd_fl_stair_railing2_20 (X ~104..116, Z ~28.5..39).
	-- West (left) stair: RACGEO2 left_stairs_12 (centre -35.57, 7.31, 40.08, size 24.19 x 14.62 x 13.04).
	StairwellVolumes = {
		{ 103.5, 116.5, 28.0, 39.5 },
		{ -47.7, -23.5, 33.5, 46.6 },
	},
	-- grabber GrabberHook (c): per-volume ceiling heights { minX, maxX, minZ, maxZ, yMin, yMax, ceilingY }.
	-- The highest matching ceiling wins; otherwise the storey default applies.
	-- North gym: tall room over floor 1, ceiling ~22.6 (RACGEO2 rac_gym_lightmap_v2_8 walls top 20.66, roof underside 22.16+).
	-- Racquetball court: tall room on floor 2, collision ceiling underside 28.25 (RAC_Tour._Collision).
	-- Stairwells: open from floor 1 up to the floor-2 ceiling.
	CeilingVolumes = {
		{ -28.5, 85.5, 46.4, 137.0, -1.0, 24.0, 22.6 },   -- north gym
		-- grabber GrabberHook: racquetball court split in two so the lower-roof floor-2 hall south of it
		-- (X -86..-50, Z 36..44, roof top 21.19) no longer gets the 28.25 ceiling. Edges follow the court walls: west part from Z 34.5, east part from Z 43.6, so high hits on the court walls still count.
		{ -121.5, -86.0, 34.5, 69.0, 12.0, 29.0, 28.25 }, -- racquetball court, west part (floor 2)
		{ -86.0, -50.5, 43.6, 71.0, 12.0, 29.0, 28.25 },  -- racquetball court, east part (floor 2)
		{ 103.5, 116.5, 28.0, 39.5, -1.0, 21.5, 21.5 },   -- main stairwell
		{ -47.7, -23.5, 33.5, 46.6, -1.0, 21.5, 21.5 },   -- west stairwell
	},
	Floor1CeilingY = 9.1,  -- grabber GrabberHook (c): floor-1 ceiling underside 8.59 (+0.5 tolerance for the slab surface)
	BasementCeilingY = -0.9, -- grabber GrabberHook (c): basement band top
	-- grabber GrabberHook: outside the east exterior wall (wall X 130.0..130.5, Z 55.9..76.7; south edge Z 54.75 is just past the lobby north wall Z 54.1..54.7). The floor-1 collision
	-- slab continues out to X 155 under this open strip, so the slab footprint alone counted it as inside.
	ExteriorExclusions = {
		{ 130.5, 200.0, 54.75, 80.0 },
	},
	FloorMinY = -20.5,

	-- Fallback horizontal RAC bounds if RAC_Tour bounding box is not yet measured
	FallbackRacXZ = {
		minX = -85, maxX = 205,
		minZ = -165, maxZ = 125,
	},
}

return Config
