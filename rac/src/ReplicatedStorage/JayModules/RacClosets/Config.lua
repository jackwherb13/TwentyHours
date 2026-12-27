-- ModuleScript: ReplicatedStorage/JayModules/RacClosets/Config  (Grok Bot, Dec 16 2026, rev 5 "flush wall": rev 3 + client-side cut, off-white surround, RAC doors)
-- Gabe (photo, 6:58 PM): use the three honey-wood doors that are already in the map, in the north wall of
-- Lynn Gym Hallway 1 right under Women's Restroom (East). Two closets are empty for now, one hides Stephanie.
-- Those doors are part of the RAC_Tour building model (no prompt, no hinge), which is why none of them opened.
--
-- Door centres come from the RAC floor-1 cut (the three proud door slabs in the hallway wall, Z ~ -2.9).
-- At runtime each one is refined: a separate door mesh near the seed is hinged as-is; if the door is only part
-- of the big wall mesh, an identical wood leaf covers it (same leaf on all three, so they still match).
return {
	Enabled = true,

	-- Order along the hallway on the plan, left to right (+X is LEFT on the plan). Door 3 is the right-most one.
	Doors = {
		{ X = 92.85, X0 = 90.5, X1 = 94.9 }, -- closet interior X 90.5..94.9
		{ X = 85.80, X0 = 83.6, X1 = 88.1 }, -- closet interior X 83.6..88.1
		{ X = 76.95, X0 = 74.7, X1 = 79.5 }, -- closet interior X 74.7..79.5
	},
	WallZ = -2.82, -- hallway face of the closet front wall
	BackZ = 3.35, -- closet back wall (inside face)
	HallwayZ = -7.5, -- raycast origin line (hallway centre)
	FloorY = 0.0,
	SearchHalfWidth = 2.6, -- how far from a seed X a door mesh may be

	-- Leaf used only when a door turns out to be painted into the wall mesh (same for all three doors).
	FallbackWidth = 3.3,
	FallbackHeight = 7.1,
	FallbackThick = 0.14,
	-- rev 5 (Gabe's RAC hallway photo): pale honey-blonde flush wood door, not the saturated orange of rev 2-4.1
	FallbackColor = Color3.fromRGB(198, 168, 128),
	FallbackMaterial = Enum.Material.Wood,
	LeafRecess = 0.02, -- leaf front sits this far behind the hallway face of the surround (inside the doorway)
	-- thin muted taupe hollow-metal frame round each doorway (also lines the cut reveal)
	FrameColor = Color3.fromRGB(125, 116, 106),
	FrameMaterial = Enum.Material.Metal,
	FrameWidth = 0.14,
	FrameProud = 0.04, -- frame lip in front of the wall face
	-- brushed-silver lever handle (latch side, away from the hinge)
	LeverColor = Color3.fromRGB(185, 188, 192),
	LeverMaterial = Enum.Material.Metal,
	LeverHeight = 3.1,
	LeverInset = 0.35,
	-- flush off-white painted drywall surround on the hallway face of all three closets
	WallFaceColor = Color3.fromRGB(232, 228, 218),
	WallFaceMaterial = Enum.Material.SmoothPlastic,
	FacadeProud = 0.14, -- its hallway face is this far in front of WallZ (covers the old painted door slabs, Z ~ -2.9)
	FacadeEndPad = 0.6, -- runs this far past the outer closet walls on both ends
	FacadeTop = 10.5, -- top above FloorY when the ceiling is not measured (anything above the ceiling is hidden by it)
	FacadeMaxTop = 12.0, -- a measured ceiling higher than this is ignored
	BaseboardColor = Color3.fromRGB(115, 102, 90), -- dark taupe rubber cove base
	BaseboardMaterial = Enum.Material.SmoothPlastic,
	BaseboardHeight = 0.35,
	BaseboardThick = 0.04,
	-- rev 3: the wall behind each door is cut open (visual + collision) and a dark empty closet is built inside.
	ClosetHeight = 8.0, -- closet ceiling above FloorY
	WallThick = 0.6, -- front wall depth behind WallZ (doorway cut goes through this, closet volume starts after it)
	DoorwayFront = 0.45, -- doorway cut also reaches this far into the hallway (removes the painted door slab)
	BackInset = 0.15, -- closet back wall sits this far in front of BackZ (keeps the restroom wall behind untouched)
	ParkMaxSize = 6, -- loose visible props this small standing inside a closet are moved to ServerStorage
	MeshCSGFallback = true, -- if EditableMesh is not allowed on a MeshPart, try GeometryService (needs a watertight mesh)
	ShellWallColor = Color3.fromRGB(62, 58, 52),
	ShellWallMaterial = Enum.Material.Concrete,
	ShellFloorColor = Color3.fromRGB(70, 52, 36),
	ShellFloorMaterial = Enum.Material.WoodPlanks,

	-- Stephanie (Workspace["Stephanie Door"], authored in 20-hours-dan/default.project.json) hides behind this door.
	StephanieName = "Stephanie Door",
	StephanieDoor = 3,
	StephanieDepth = 3.0, -- her root stands this far behind the door plane (same as her authored setup)
	StephanieMaxShift = 12, -- never move her further than this from where Rojo put her

	-- Identical prompt on all three doors.
	PromptActionText = "Open",
	PromptObjectText = "Closet",
	PromptKey = Enum.KeyCode.E,
	PromptDistance = 8,
	PromptHold = 0,

	-- Identical swing on all three (hinge on the left/-X edge, swings out into the hallway).
	OpenAngle = 105,
	SwingTime = 0.36,
	AutoCloseAfter = 4.8, -- = Stephanie attack (4.25 s) + her walk back (0.5 s), so door 3 closes on the same beat
	-- Bennet pickup (Gabe, Dec 16 9:16 PM PT: "make it so that the item Bennett spawn in one of the rooms").
	-- The edit-time model Workspace.JayPickups.Pickup_Bennet is moved, after the closets are built, onto the floor of
	-- one of the empty closets (picked at random each server start). Stephanie's closet is never a candidate.
	BennetSpawn = true,
	BennetModel = "Pickup_Bennet",
	BennetClosets = { 1, 2 }, -- candidate closets (door index); the Stephanie door is always excluded
	BennetZ = 1.0, -- centre of Bennet along Z (closet inside Z -2.22..3.20; keeps it clear of the doorway/leaf)
	BennetFloorTop = 0.015, -- top of the closet shell "Floor" part above FloorY
}
