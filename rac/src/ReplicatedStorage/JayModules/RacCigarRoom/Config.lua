-- ModuleScript: ReplicatedStorage/JayModules/RacCigarRoom/Config  (Grok Bot, Dec 16 2026, rev 1)
-- The Trial of Joe Wirth: a five-cigar "choose wisely" chamber on RAC floor 2 (Gabe, Dec 16 2026).
-- Room picked by Gabe from his Studio screenshot: the room behind the red-brick bay with the wood door
-- (dark gray trash can + blue recycling bin just left of it), merged with the room to its right
-- (behind the gray wall with the two hallway benches). The 2nd-floor restroom entrance, sinks and stalls stay outside.
--
-- TO MOVE THE TRIAL TO ANOTHER ROOM, EDIT ONLY THE C.Room BLOCK BELOW. Everything else is derived from it.
-- All coordinates are world studs. The hallway must be on the room's +Z side (the corridor wall is a Z plane).
-- Kept clear of: RAC builder's key room X 85..130 Z 52..78; the NE2 Jay office; Dan's patrol waypoints and the stairs.

local C = {}

C.Enabled = true
C.Version = "rev 4" -- rb30 (Dec 17 2026): hall extended south to Z -10 (see C.Room)
-- WOR-22 (Dec 21 2026): true = run the RACCIGAR|DIAG BEFORE/AFTER interior scans and print the per-part
-- WALLCHECK listing (slow, log spam). false = skip them entirely; the single WALLCHECK summary line still prints.
C.DebugWallDiag = false

-- ================================ ROOM BLOCK ================================
C.Room = {
	Name = "Floor 2: brick-wall wood-door room + bench room (west of the 2nd-floor restroom)",
	FloorY = 12.30,     -- floor 2 walk surface (2nd_floor_gym_uvd3 plane, Y 12.27)
	CeilingY = 21.50,   -- underside of the floor 2 ceiling (room meshes top out at Y 21.6..22.2)
	HallFaceZ = 33.75,  -- hallway face of the corridor wall (brick bay)
	InnerFaceZ = 32.85, -- inside face of the corridor wall
	-- the two rooms (floor rectangles) that make the chamber
	-- rb30 (Gabe, Dec 17 2026: the flat back wall "still blocks the view", remove it and keep the room going past it):
	-- the hall now runs on south past the old back wall (the map's restroom wall at Z ~0..2) to Z -10.0. BackCut takes
	-- that wall out of the map meshes / colliders, BackPark parks small map fixtures inside the new bay, and
	-- RacCigarRoom builds its own floor, walls and ceiling for the bay (Extension). The hearth, the mantel shelf with its
	-- two candles, the flanking cabinets and candelabras moved with the back wall to Z -10.0.
	Main = { minX = 10.8, maxX = 24.0, minZ = -10.0, maxZ = 32.85 },  -- behind the brick wall + wood door (rb30: was minZ 2.0)
	-- rev 6 (Gabe: "take up more space for the joe wirth room ... make it kinda big ... the final moment in the game"):
	-- the RAC map has its own full-height wall across this room at Z ~8.3..8.7 with a small restroom behind it (sinks at
	-- Z 2.4, mirror at Z 1.85, its far wall at Z ~0..1.8). SouthCut takes that cross wall out of the meshes and its
	-- colliders, ParkBox moves the restroom fixtures to ServerStorage, and the main hall now runs Z 2.0..32.85.
	Annex = { minX = 24.8, maxX = 33.6, minZ = 19.8, maxZ = 32.85 }, -- behind the gray wall + two benches
	-- dividing wall between Main and Annex: cut out of the RAC_Tour meshes on every client (EditableMesh, client only)
	DividerCut = { x0 = 23.5, x1 = 25.3, z0 = 19.9, z1 = 32.55, y0 = 12.45, y1 = 21.35 },
	-- the baked-in wood door in the brick bay: cut out generously, then rebuilt as a brick surround + the trial gate.
	-- x1 stops at 22.7 so the hallway bench at X 22.9..27.6 is never touched; x0 15.9 clears the bins (X <= 15.4).
	EntranceCut = { x0 = 15.9, x1 = 22.7, z0 = 32.2, z1 = 34.5, y0 = 12.45, y1 = 19.9 },
	-- rev 2 (Gabe: "remove this in the way of the doorway"): the brick bay's own wood door with its black hinges and
	-- door-closer arm stands open, swung into the room, so it reaches well past the wall cut above. This deeper box
	-- takes the swung-open leaf + closer out of the RAC_Tour meshes. It stays inside x 16.0..22.7 (hallway bins end at
	-- X 15.4, the bench starts at X 22.9) and stops at Z 37.6 in the hallway.
	EntranceDoorSweep = { x0 = 16.0, x1 = 22.7, z0 = 28.6, z1 = 37.6, y0 = 12.45, y1 = 20.3 },
	-- rev 6: the RAC cross wall + its door jambs, ajar leaf and collider panel at Z ~8.4 (x clear of the W/E walls)
	SouthCut = { x0 = 10.95, x1 = 23.75, z0 = 7.7, z1 = 10.6, y0 = 12.45, y1 = 21.35 },
	-- rev 6: RAC_Tour fixture models lying fully inside this box (sinks, mirror, ceiling disc, bin) are parked in ServerStorage
	ParkBox = { x0 = 10.6, x1 = 24.3, z0 = 0.0, z1 = 8.7, y0 = 12.2, y1 = 21.8 },
	Opening = { x0 = 17.3, x1 = 21.3, top = 19.0 }, -- clear walk-through opening inside the new surround
	-- rb30: the old back wall (map restroom wall + its door jambs at Z ~0..2.4) and anything of the map inside the new bay.
	-- x stays inside the W / E walls (X 10.8 / 24.0), so the corridor and the locker room next door keep their walls.
	BackCut = { x0 = 10.95, x1 = 23.75, z0 = -10.0, z1 = 4.6, y0 = 12.45, y1 = 21.45 }, -- rb35: rb34 X/Y/z0 widening reverted (floor Y 12.27 + side walls were being cut); z1 4.6 kept for the old back wall
	-- greenwall (Dec 17 2026): the olive-green map wall still standing across the Joe Wirth hall is somewhere in the
	-- hall north of BackCut (stanchions Z ~13.8..14.6, credenza Z ~16.8 are well north of Z 4.6), and s4__c0 was skipped
	-- as "untouched by the holes". InteriorCut clears EVERY map triangle inside the main hall: X/Y exactly like BackCut
	-- (inside the W/E walls X 10.8 / 24.0, above the map floor top Y 12.27), Z from the bay back to just short of the
	-- corridor wall's inside face (Z 32.85; its collision starts at Z 32.68). Triangles are clipped, never whole meshes hidden.
	InteriorCut = { x0 = 10.95, x1 = 23.75, z0 = -10.0, z1 = 32.6, y0 = 12.45, y1 = 21.45 },
	-- rb30: small map fixture models lying fully inside the new bay go to ServerStorage (same rule as ParkBox)
	BackPark = { x0 = 10.6, x1 = 24.2, z0 = -10.1, z1 = 0.3, y0 = 12.2, y1 = 21.8 },
	-- rb30: the bay's own shell (solid floor, back / side walls and ceiling, all colliding) from Z backZ to Z 2.0
	Extension = { z0 = -10.0, z1 = 2.0, backZ = -10.6 },
	-- new walls that seal the Annex from the rest of the restroom (its entrance at X ~36..40 and sinks at X ~36 stay outside)
	Partitions = {
		{ name = "CigarPartitionEast", x0 = 33.6, x1 = 34.2, z0 = 19.2, z1 = 32.85, inner = "minX" },
		{ name = "CigarPartitionSouth", x0 = 24.0, x1 = 34.2, z0 = 19.2, z1 = 19.8, inner = "maxZ" },
	},
	-- rev 3 (Gabe: "something in the way ... the two cigars in the right side of the table"): centred at 22.4 the table
	-- (X 16.2..28.6) crossed the old dividing wall at X ~24, and that wall can survive when a client mesh cut fails
	-- (EditableMesh memory budget / no permission). The whole altar now stands in the main room, clear of X 23.5.
	Altar = { x = 17.8, z = 25.6 }, -- centre of the ceremonial table on the floor (rev 3: table X 12.5..23.1, slots X 13.8..21.8)
	-- leftwall (Gabe, Dec 17 2026): the altar with the five cigars moves deeper into the hall and turns to stand along the
	-- LEFT wall as you walk in (west wall, X 10.8; bookshelves are on that side). Fallback build only: the shipped
	-- RacCigarRoom.rbxmx carries the same layout. Centre of the turned table; its long side runs along Z.
	AltarLeftWall = { x = 13.35, z = 5.6 },
	LockDepth = 2.5,                -- a player must be this far inside the corridor wall before the gate slams
}
-- ============================================================================

-- Palette (Gabe's RAC 2nd-floor hallway photos + the dark chamber inside)
C.Colors = {
	Drywall = Color3.fromRGB(232, 228, 218),
	Taupe = Color3.fromRGB(115, 102, 90),
	Brick = Color3.fromRGB(128, 62, 48),
	HoneyWood = Color3.fromRGB(196, 152, 98),
	Iron = Color3.fromRGB(42, 42, 46),
	Walnut = Color3.fromRGB(58, 36, 22),
	WalnutDark = Color3.fromRGB(40, 25, 16),
	Brass = Color3.fromRGB(150, 118, 58),
	Velvet = Color3.fromRGB(96, 14, 22),
	VelvetDark = Color3.fromRGB(62, 8, 14),
	Gold = Color3.fromRGB(212, 175, 55),
	GoldDeep = Color3.fromRGB(184, 140, 38),
	Silver = Color3.fromRGB(206, 208, 214),
	SilverWhite = Color3.fromRGB(236, 237, 242),
	Platinum = Color3.fromRGB(226, 229, 236),
	Diamond = Color3.fromRGB(232, 244, 255),
	Ruby = Color3.fromRGB(150, 16, 32),
	Sapphire = Color3.fromRGB(24, 52, 150),
	Smoke = Color3.fromRGB(70, 78, 62),
	PlaqueText = Color3.fromRGB(226, 196, 120),
	PlaqueBg = Color3.fromRGB(28, 18, 10),
}

-- The real cigar: the existing quest item (Workspace.JayPickups.Pickup_JoeWirthCigar), moved onto a cushion each round.
C.RealItemId = "JoeWirthCigar"
C.RealModelName = "Pickup_JoeWirthCigar"
C.RealSearchTimeout = 30

-- The four fakes (pure Metal/Glass, high Reflectance: they glitter in the flashlight; no Neon, no lights)
C.Fakes = {
	{ key = "SovereignGold", title = "The Sovereign Gold Cigar" },
	{ key = "DiamondCrown", title = "The Diamond Crown Cigar" },
	{ key = "SterlingBaron", title = "The Sterling Baron Cigar" },
	{ key = "ImperialJeweled", title = "The Imperial Jeweled Cigar" },
}
C.CigarLength = 1.05
C.CigarDiameter = 0.16

-- Table + cushions
C.TableSize = Vector3.new(10.6, 0.28, 3.0) -- rev 3: compact low altar (was 12.4 x 0.35 x 3.6)
C.TableTopY = 1.25     -- top of the table above FloorY (rev 1: 3.0, rev 2: 2.7, rev 3: 1.25 = low altar at Y 13.55; Gabe:
                       -- "Move the tabletop pretty close to the ground"). Plinths, cushions + cigars sit ~1.7..2.0 above the floor.
C.SlotSpacing = 2.0    -- along X (rev 3: 2.3 -> 2.0 so all five cigars fit inside the main room, X < 23.5)
C.SlotArc = 0.18       -- edge cushions sit further back (arc facing the gate)
C.CushionTilt = 14     -- rev 3: 12 -> 14; degrees the velvet cushions (and the cigars on them) tip forward toward the gate (+Z)

-- Prompts: identical on all five so the label never gives the answer away
C.Prompt = {
	ActionText = "Choose",
	ObjectText = "Cigar",
	Key = Enum.KeyCode.E,
	Distance = 5.5,
	Hold = 0.6,
}
C.GatePrompt = { ActionText = "Open", ObjectText = "Iron Gate", Distance = 8, Hold = 0.4 }
-- rev 4 (Gabe, Dec 17 2026): "when you give sam the first 5 items he then gives you something to open that door so the
-- player cannot start that sequence until after the first 5 items are collected".
-- SamNPC.server.lua gives "CigarRoomKey" (hotbar) + player attribute HasCigarRoomKey when the 5th item is turned in.
-- The gate starts key-locked; unlocking consumes the key item (freeing slot 2 for JoeWirthCigar) and sets the permanent
-- per-player attribute CigarRoomUnlocked, so dying on a fake cigar never locks the player out of a retry.
C.KeyLock = {
	KeyItemId = "CigarRoomKey",
	HasKeyAttr = "HasCigarRoomKey",
	UnlockedAttr = "CigarRoomUnlocked",
	PromptLocked = { ActionText = "Unlock", ObjectText = "Cigar Room" },
	LockedMsg = "Locked. Give Sam the first 5 items to get the key.",
	UnlockedMsg = "The brass key turns in the lock. The Cigar Room is open.",
	RattleSpeed = 2.4,
}
-- rev 4 atmosphere palette (dark sanctum, read by flashlight: glossy metals/glass, deep crimson, aged parchment)
C.Sanctum = {
	Mahogany = Color3.fromRGB(62, 30, 20),
	MahoganyDark = Color3.fromRGB(42, 20, 14),
	Ebony = Color3.fromRGB(26, 18, 14),
	Cedar = Color3.fromRGB(150, 96, 56),
	CedarDark = Color3.fromRGB(112, 70, 40),
	Oxblood = Color3.fromRGB(74, 12, 20),
	OxbloodDark = Color3.fromRGB(48, 8, 14),
	Crimson = Color3.fromRGB(110, 16, 26),
	Parchment = Color3.fromRGB(206, 186, 142),
	ParchmentInk = Color3.fromRGB(48, 30, 18),
	PortraitBg = Color3.fromRGB(34, 24, 18),
	Wax = Color3.fromRGB(222, 212, 184),
	Char = Color3.fromRGB(28, 24, 22),
	Tarnish = Color3.fromRGB(96, 86, 60),
	Whiskey = Color3.fromRGB(150, 84, 26),
	SmokeGray = Color3.fromRGB(150, 146, 138),
	DustMote = Color3.fromRGB(196, 184, 156),
	Stone = Color3.fromRGB(92, 88, 82),
}

-- Sounds: only ids already verified in this project
C.Sounds = {
	GateCreak = 9116604192, -- Metal Door Creak 1 (RacClosets / RacAtmosphere)
	DeathScream = 9114397739, -- "Female Scream Woman Screams Hysterically 1 (SFX)" (ProSoundEffects library); not the catch scream
}

C.Timing = {
	EnterWindow = 10,     -- gate stays open this long waiting for someone to walk in
	ExitWindow = 5,       -- gate opened from inside (after a reset) stays open this long
	GateOpenTime = 0.9,
	GateSlamTime = 0.22,
	OpenAngle = 95,
	ResetAfterDeath = 3.0,
	EmptyReset = 20.0,    -- locked chamber resets only after the challenger has really left for this long
	TypePerChar = 0.025,  -- client typewriter speed
}

C.RemoteName = "RacCigarTrial"
C.CarveTag = "RacCigarCarve"
C.CarveAttr = "RacCigarHoles"

-- Bridge-of-Death narration ({name} = the challenger's display name). Each line = { text, seconds on screen }.
C.Lines = {
	Intro = {
		{ "HALT, TRAVELER.", 2.4 },
		{ "Who would leave the Chamber of Joe Wirth must answer me these questions three, ere the other side they see.", 5.0 },
		{ "What... is your name?", 2.4 },
		{ "{name}.", 1.6 },
		{ "What... is your quest?", 2.4 },
		{ "To seek the true Joe Wirth cigar.", 2.6 },
		{ "Before you lie five cigars. Four glitter with gold, silver, and diamonds...", 4.4 },
		{ "...but only ONE is the true Joe Wirth cigar.", 3.4 },
		{ "Choose wisely, and you may leave with it. Choose poorly... and you shall perish.", 4.8 },
	},
	Poorly = {
		{ "You reach for the glittering prize...", 2.8 },
		{ "A foul, metallic smoke fills your lungs...", 3.2 },
		{ "He has chosen... POORLY.", 3.0 },
		{ "'Tis but a gaudy fake! Nobody expects the fake Joe Wirth cigar.", 3.6 },
		{ "AAAAAUUUUGGHHH!", 2.0 },
	},
	PoorlyKillAfter = 4, -- the challenger dies when line 5 ("AAAUGH") starts
	Wisely = {
		{ "You reach for the humble cigar...", 2.8 },
		{ "...", 1.4 },
		{ "He has chosen... WISELY.", 3.2 },
		{ "Right. Off you go.", 2.2 },
		{ "The gate unbars. You may pass.", 3.2 },
	},
	WiselyGrantAfter = 3, -- the cigar goes into the hotbar when line 4 starts
	WiselyOpenAfter = 4,  -- the gate swings open when line 5 starts
	HandsFull = "Your hands are full. The true cigar waits on its cushion for you.",
}

function C.sumHold(lines, upTo)
	local t = 0
	for i = 1, math.min(upTo or #lines, #lines) do t += lines[i][2] end
	return t
end

return C
