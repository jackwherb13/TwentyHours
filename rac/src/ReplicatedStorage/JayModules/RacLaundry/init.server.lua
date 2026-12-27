-- Script (RunContext = Server): ReplicatedStorage/JayModules/RacLaundry  (Grok Bot, Dec 16 2026, scaffold v1)
-- RAC Floor 1 laundry room behind the grey steel LaundryEntry on the north wall of the west stair hall.
-- Gabe (7:32 PM): "the door to the left of that is going to be ... the washing and drying ... clothes room ...
-- not gonna be that big. It's just gonna have a wash, a huge washroom and dryer. Pretty big. Like, you could go
-- fit in it. Make it so the player can go inside of that as well."
-- LaundryEntry is built by RacFloor1 rb13 (Workspace.RacFloor1Fixes.StairHall.LaundryEntry*, decorative, no collision),
-- about 10 s after Play. This script waits up to CONFIG.WaitForEntry seconds for it, then builds the room under
-- Workspace.RacLaundry. Nothing existing is destroyed: blockers are parked in ServerStorage.RacLaundryDisplaced.
-- No lights, no Neon, no GUIs. Output lines start with "LAUNDRY|". Rollback: CONFIG.Enabled = false.
-- BAKED (Dec 17 2026, Gabe: "make it so that all of your changes are actually in the files of the game ... so that i can
-- adjust them when im flying around"): the room now lives in the place as Workspace.RacLaundry (Rojo: src/Workspace/
-- RacLaundry.rbxmx). On Play, if Workspace.RacLaundry exists it is ADOPTED in place (never deleted or rebuilt): every
-- part keeps the CFrame/Size Gabe gave it in Studio, the washer/dryer hatches are wired using their current Studio
-- CFrames as the closed pose, and only the runtime hooks run (LaundryEntry relocate, wall-band slab split, sweep,
-- mesh-cut spec, terrain clear, FLOOR/WALK/AUDIT self-tests). The procedural build below is only a fallback for when
-- Workspace.RacLaundry is missing. _G.__RAC_BAKE_SIM is set only by the box-side bake tool (Lune), never in Roblox.

local ServerStorage = game:GetService("ServerStorage")
local TweenService = game:GetService("TweenService")
local PathfindingService = game:GetService("PathfindingService")
local CollectionService = game:GetService("CollectionService")

---------------------------------------------------------------- CONFIG (drop RACLAYOUT|LAUNDRYDOOR values here)
local CONFIG = {
	Enabled = true,
	WaitForReady = 25, -- wait for Workspace attribute RacFloor1Ready (set at the end of RacFloor1)
	WaitForEntry = 25, -- then wait for LaundryEntry* (rb13 builds StairHall ~10 s after Play)
	SettleSeconds = 1.0,

	-- Explicit override from the RACLAYOUT|LAUNDRYDOOR line. nil = read LaundryEntry at runtime.
	-- { x = -19.10, z = 45.77, floorY = 0.09, inward = Vector3.new(0, 0, 1), width = 3.0, height = 6.8 }
	Override = nil,

	-- Fallback = RACLAYOUT|LAUNDRYDOOR from the 7:58 PM Play: leaf centre -19.10,3.40,46.00, faces -Z,
	-- size 3.00,6.80,0.12, floorY 0.000, north face Z 46.05
	FallbackX = -19.10,
	FallbackZ = 46.00,
	FallbackFloorY = 0.000,
	NorthFaceZ = 46.05,
	FallbackInward = Vector3.new(0, 0, 1), -- into the room = +Z (leaf faces -Z)
	FallbackWidth = 3.0,
	FallbackHeight = 6.8,

	-- Gabe (pt9u): "It should be next to the gym but not in it"; doorway stays where it is in his hallway photo.
	-- Layout "BesideGym": LaundryEntry stays at X -19.10; a short vestibule behind it turns -X (right on the plan)
	-- through an L-corridor into the room west of the gym's -X edge (gym edge X -24.25). World coordinates.
	Layout = "BesideGym",
	-- rb4 (Gabe 9:22 PM "clipping into the gym ... move it backward"): the gym building's west skin reaches X -27.83
	-- (roof eave -28.97), so the old room (east wall X -24.6..-25.2) sat inside the gym's west wall band. Moved west so the
	-- east outer face (X -33.8) clears the roof eave by 4.8 and the gym skin by 6.0. Also clear of RectLight31's host (X -32.72).
	RoomWorld = { x0 = -51.0, x1 = -34.4, z0 = 47.45, z1 = 62.2 }, -- interior faces (rb5: z0 47.45 so the south wall, Z 46.85..47.45, clears the stairwell: left_stairs Z <= 46.6, StairZone Z <= 46.82)
	GymSkinX = -27.83, -- west face of the gym building meshes (rac_gym_lightmap s1/s2 AABB)
	GymEaveX = -28.97, -- rac_roof_lightmap s4 AABB west edge
	GymWestEdgeX = -24.25,
	-- rb5 (Gabe 9:42 PM photo, "Move the door to the right and add a floor"): facing the north wall (+Z) screen right is
	-- world -X (the fire cabinet at X -22.3 is right of the old entry at X -19.10). The entry moves to the blank grey wall
	-- right of the fire cabinet: leaf X -27.45..-24.45, frame X -27.67..-24.23 (fire cabinet frame ends at X -23.15, the
	-- white block corner is X -27.88). Behind it the passage runs only through the gym's west wall band (X -28.03..-23.02)
	-- and the outdoor strip to the room, never into the gym hall. RacFloor1's LaundryEntry* parts are moved here at
	-- runtime and the old opening at X -19.10 is covered with a matte wall plug + base trim.
	EntryX = -25.95, -- new leaf centre X (nil = keep RacFloor1's position)
	EntryFaceFallbackZ = 45.82, -- grey wall hallway face (RAC_Tour._Collision X -31.19..-23.47, Z 45.82..46.30)
	Vestibule = { x0 = -27.55, x1 = -24.45, z1 = 50.6 }, -- behind LaundryEntry, from the leaf plane to z1
	VestibuleEastT = 0.15, -- thin world-east vestibule wall so its outer face (X -24.30) stays inside the gym wall band
	FloorThick = 0.8, -- solid floor slabs under the room + passage, top flush with the measured floor
	CorridorZ0 = 47.45, -- rb5: link Z 47.45..50.6 (3.15 wide), south wall Z 46.85..47.45 clear of the stairwell; was -- rb4: hugs the gym south wall (collision face Z 46.92) so no gap shows in the gym; L-corridor runs X RoomWorld.x1 .. Vestibule.x1, Z CorridorZ0 .. Vestibule.z1
	CorridorHeight = 7.6,
	LinkClearZ1 = 50.2, -- blockers in the link are cleared only up to this Z (north of it is the gym south wall face)
	PocketCeilingY = 8.58, -- RAC_Tour._Collision ceiling slabs over X -42.8..-23.5, Z 46.3..53.8

	RoomWidth = 17, -- legacy "Behind" layout: along the wall (local X)
	RoomDepth = 17, -- legacy "Behind" layout: into the room (local +Z)
	RoomHeight = 8.0, -- BesideGym: capped by PocketCeilingY
	WallThick = 0.6,
	MaxRoomDepth = 30,

	EntryHingeSide = -1, -- -1 = hinge on local -X edge, 1 = on local +X edge
	EntryOpenAngle = 100,
	EntryStartOpen = false,
	HatchOpenAngle = 105,
	SwingTime = 0.45,

	-- Clearance through the entry opening and into the room.
	ClearEntryPassage = true, -- open the passage (never floors, never DanAvoidZones)
	SplitSlabs = true, -- plain Parts crossing the cutouts are split into boxes around them (original parked, never destroyed)
	CutoutMargin = 0.05, -- cut slightly wider than the passage interior
	CutoutTopMargin = 0.2,
	DisplaceLargeBlockers = false, -- legacy: park a whole large slab (opens the whole wall) - keep false
	HideVisualMeshChunks = false,
	MeshCut = true, -- publish cutouts so the client cutter (RacLaundryMeshCut) removes RAC_Tour mesh faces inside the passage
	SmallMeshMaxExtent = 12, -- a MeshPart whose largest extent is below this counts as a small wall-only piece
	NpcBlockLabel = "RacStairsNoAccess", -- PathUtil: Dan/Interns cost math.huge for this label
	LargeBlockerMargin = 1.5,
	BuildPassageSleeve = true, -- line the passage through the wall thickness with our own cream walls

	-- Giant machines
	MachineWidth = 7.0,
	MachineHeight = 7.6, -- BesideGym: pocket ceiling at Y 8.58
	MachineDepth = 6.6,
	DrumSegments = 16,
	DrumInnerRadius = 2.6, -- 5.2 studs inner diameter
	DrumDepth = 5.0,
	DrumFloorAboveRoom = 0.42, -- drum floor plate top above room floor; must stay above the plinth top (0.35)
	HatchClearOpening = 4.6,

	RunSelfTests = false, -- off: floor/walk/path checks only log. The path check also lifts NPC blocks for a few seconds.
	SelfTestDelay = 3,
	EyeHeight = 4.5,
	DebugOverlap = false, -- overlapflag1: per-part OVERLAP| lines (up to 60 + 40 per link volume); OVERLAP|count summaries always print
}

if not CONFIG.Enabled then
	print("LAUNDRY|disabled")
	return
end
if workspace:GetAttribute("RacLaundryStarted") then return end
workspace:SetAttribute("RacLaundryStarted", true)

local function log(fmt, ...) print("LAUNDRY|" .. string.format(fmt, ...)) end
local function v3(v) return ("%.2f,%.2f,%.2f"):format(v.X, v.Y, v.Z) end

---------------------------------------------------------------- palette (matches rb13 stair hall dressing)
local WALL = Color3.fromRGB(214, 206, 188)
local BASE = Color3.fromRGB(176, 160, 128)
local TERRAZZO = Color3.fromRGB(198, 186, 160)
local CEIL = Color3.fromRGB(226, 226, 222)
local GRID = Color3.fromRGB(150, 152, 155)
local STEEL = Color3.fromRGB(186, 190, 194)
local DARKSTEEL = Color3.fromRGB(92, 96, 100)
local WHITE = Color3.fromRGB(232, 232, 228)
local CONCRETE = Color3.fromRGB(140, 138, 132)
local DRUM = Color3.fromRGB(160, 164, 168)
local GLASS = Color3.fromRGB(38, 44, 50)
local PIPE = Color3.fromRGB(120, 124, 128)
local BLUE = Color3.fromRGB(40, 80, 150)
local ORANGE = Color3.fromRGB(210, 110, 30)
local RED = Color3.fromRGB(160, 30, 28)

---------------------------------------------------------------- previous run cleanup (our own folder only)
local SIM = rawget(_G, "__RAC_BAKE_SIM") == true
local root, adopted = nil, false
do
	local existing = workspace:FindFirstChild("RacLaundry")
	if existing and not existing:GetAttribute("RacRuntimeBuilt") then
		-- the baked Studio copy (Rojo src/Workspace/RacLaundry.rbxmx): adopt it exactly where Gabe left it
		root, adopted = existing, true
	else
		if existing then existing:Destroy() end -- a leftover runtime-built copy (fallback mode) from an earlier run
		root = Instance.new("Folder")
		root.Name = "RacLaundry"
		root:SetAttribute("RacRuntimeBuilt", true)
		root.Parent = workspace
	end
end
-- Geometry is built into buildRoot. Adopted: a detached scratch folder (destroyed after the build), used only so the
-- layout numbers (machine centres, floor slabs, NPC blocks) are computed exactly as before; nothing from it is kept.
local buildRoot = root
if adopted then
	buildRoot = Instance.new("Folder")
	buildRoot.Name = "RacLaundryScratch"
end

local displaced = ServerStorage:FindFirstChild("RacLaundryDisplaced")
if not displaced then
	displaced = Instance.new("Folder")
	displaced.Name = "RacLaundryDisplaced"
	displaced.Parent = ServerStorage
end

---------------------------------------------------------------- geometry helpers
local function aabb(p)
	local cf, s = p.CFrame, p.Size
	local r, u, l = cf.RightVector, cf.UpVector, cf.LookVector
	local h = Vector3.new(
		math.abs(r.X) * s.X + math.abs(u.X) * s.Y + math.abs(l.X) * s.Z,
		math.abs(r.Y) * s.X + math.abs(u.Y) * s.Y + math.abs(l.Y) * s.Z,
		math.abs(r.Z) * s.X + math.abs(u.Z) * s.Y + math.abs(l.Z) * s.Z
	) / 2
	return cf.Position - h, cf.Position + h
end

local function pointInPart(p, wp, shrink)
	local lp = p.CFrame:PointToObjectSpace(wp)
	local h = p.Size / 2 - Vector3.new(shrink or 0, shrink or 0, shrink or 0)
	return math.abs(lp.X) <= h.X and math.abs(lp.Y) <= h.Y and math.abs(lp.Z) <= h.Z
end

local function boxesOverlap(a0, a1, b0, b1, eps)
	eps = eps or 0
	return a0.X < b1.X - eps and a1.X > b0.X + eps
		and a0.Y < b1.Y - eps and a1.Y > b0.Y + eps
		and a0.Z < b1.Z - eps and a1.Z > b0.Z + eps
end

local function isCharacter(inst)
	local m = inst:FindFirstAncestorOfClass("Model")
	while m do
		if m:FindFirstChildOfClass("Humanoid") then return true end
		m = m:FindFirstAncestorOfClass("Model")
	end
	return false
end

local function isHelper(p)
	local n = p.Name
	if p:IsDescendantOf(workspace:FindFirstChild("DanAvoidZones") or root) and not p:IsDescendantOf(root) then return true end
	if p:IsDescendantOf(workspace:FindFirstChild("PatrolWaypoints") or root) and not p:IsDescendantOf(root) then return true end
	if string.find(n, "Hook", 1, true) or string.find(n, "Zone", 1, true) or string.sub(n, 1, 2) == "WP" then return true end
	if p:IsA("SpawnLocation") then return true end
	return false
end

-- Every BasePart in Workspace, ignoring CanQuery. Cached per scan pass.
local function allParts()
	local list = {}
	for _, d in ipairs(workspace:GetDescendants()) do
		if d:IsA("BasePart") and not isCharacter(d) then table.insert(list, d) end
	end
	return list
end

local function newPart(name, size, cf, color, material, parent, collide)
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	p.Anchored = true
	p.CanCollide = collide ~= false
	p.CanTouch = false
	p.CanQuery = p.CanCollide
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent or buildRoot
	return p
end

-- Snap a model so the bottom of its lowest part rests on floorTop.
local function groundModel(model, floorTop)
	local lowest = math.huge
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") then
			local lo = aabb(d)
			if lo.Y < lowest then lowest = lo.Y end
		end
	end
	if lowest < math.huge then
		model:PivotTo(model:GetPivot() + Vector3.new(0, floorTop - lowest, 0))
	end
	return lowest
end

---------------------------------------------------------------- wait for RacFloor1 + LaundryEntry
local t0 = os.clock()
while not workspace:GetAttribute("RacFloor1Ready") and os.clock() - t0 < CONFIG.WaitForReady do task.wait(0.25) end
log("ready|RacFloor1Ready=%s after %.1fs", tostring(workspace:GetAttribute("RacFloor1Ready")), os.clock() - t0)

-- laundrydoor1 (Dec 17 2026): only RacFloor1's real LaundryEntry* parts count. Since the WOR-5 bake, Workspace.RacLaundry
-- already exists at Play start, and the old whole-Workspace fallback matched our own baked marker (then named
-- "LaundryEntryPassage") ~1 s after RacFloor1Ready, before rb13 builds the StairHall (~10 s). That anchored the room
-- frame on the marker (inward +X instead of +Z), so the grey leaf was never relocated or hinged, and the wall split,
-- mesh-cut spec and WALK/CLEARANCE probes all landed 90 degrees off. Never match anything under our own folders.
local function isOurs(d)
	return d:IsDescendantOf(root) or (buildRoot ~= root and d:IsDescendantOf(buildRoot))
end
local function isRealEntryPart(d)
	if not (d:IsA("BasePart") or d:IsA("Model")) then return false end
	if string.sub(d.Name, 1, 12) ~= "LaundryEntry" then return false end
	if string.find(d.Name, "Prompt", 1, true) or string.find(d.Name, "Passage", 1, true) or d.Name == "LaundryEntryAngle" then return false end
	return not isOurs(d)
end
local function findEntryParts()
	local found = {}
	local stairHall = workspace:FindFirstChild("RacFloor1Fixes")
	stairHall = stairHall and stairHall:FindFirstChild("StairHall")
	if stairHall then
		for _, d in ipairs(stairHall:GetDescendants()) do
			if isRealEntryPart(d) then table.insert(found, d) end
		end
	end
	if #found == 0 then
		-- RacFloor1 moved them somewhere else: accept them anywhere, but only together with a LaundryEntryLeaf
		local hasLeaf = false
		for _, d in ipairs(workspace:GetDescendants()) do
			if isRealEntryPart(d) and d:IsA("BasePart") then
				table.insert(found, d)
				if d.Name == "LaundryEntryLeaf" then hasLeaf = true end
			end
		end
		if not hasLeaf then found = {} end
	end
	return found
end

local entryParts = {}
t0 = os.clock()
repeat
	entryParts = findEntryParts()
	if #entryParts > 0 then break end
	task.wait(0.25)
until os.clock() - t0 >= CONFIG.WaitForEntry
task.wait(CONFIG.SettleSeconds)
entryParts = findEntryParts()

local leaf = nil
for _, d in ipairs(entryParts) do
	if d:IsA("BasePart") and d.Name == "LaundryEntryLeaf" then leaf = d end
end
if not leaf then
	for _, d in ipairs(entryParts) do
		if d:IsA("BasePart") then leaf = d break end
		if d:IsA("Model") then leaf = d.PrimaryPart or d:FindFirstChildWhichIsA("BasePart", true) end
	end
end

---------------------------------------------------------------- rb5: move RacFloor1's LaundryEntry* parts to CONFIG.EntryX
local relocated = nil
if leaf and leaf:IsA("BasePart") and CONFIG.EntryX and not CONFIG.Override then
	local oldX, oldZ = leaf.Position.X, leaf.Position.Z
	local dx = CONFIG.EntryX - oldX
	if math.abs(dx) > 0.05 then
		local oldFace = oldZ + 0.05 -- rb13 leaf centre sits 0.05 in front of the wall face
		-- hallway face of the wall at the new spot (colliders + queryable parts; our folder and StairHall excluded)
		local rp = RaycastParams.new()
		rp.FilterType = Enum.RaycastFilterType.Exclude
		local ex = { root }
		local sh = leaf.Parent
		if sh then table.insert(ex, sh) end
		for _, m in ipairs(workspace:GetChildren()) do
			if m:IsA("Model") and m:FindFirstChildOfClass("Humanoid") then table.insert(ex, m) end
		end
		rp.FilterDescendantsInstances = ex
		local faceZ = nil
		local hitTxt = {}
		for _, ox in ipairs({ -1.0, 0, 1.0 }) do
			local h = workspace:Raycast(Vector3.new(CONFIG.EntryX + ox, leaf.Position.Y, oldZ - 6), Vector3.new(0, 0, 8), rp)
			if h and h.Position.Z > CONFIG.EntryFaceFallbackZ - 0.4 and h.Position.Z < CONFIG.EntryFaceFallbackZ + 0.4 then
				faceZ = faceZ and math.min(faceZ, h.Position.Z) or h.Position.Z
			end
			table.insert(hitTxt, h and ("%.2f %s"):format(h.Position.Z, h.Instance.Name) or "none")
		end
		faceZ = faceZ or CONFIG.EntryFaceFallbackZ
		local dz = faceZ - oldFace
		local seen, n = {}, 0
		for _, d in ipairs(entryParts) do
			local list = d:IsA("Model") and d:GetDescendants() or { d }
			for _, p in ipairs(list) do
				if p:IsA("BasePart") and not seen[p] then
					seen[p] = true
					p.CFrame = p.CFrame + Vector3.new(dx, 0, dz)
					n += 1
				end
			end
		end
		relocated = { oldX = oldX, oldFace = oldFace, newX = leaf.Position.X, newFace = faceZ, n = n, floorY = (leaf.Position.Y - leaf.Size.Y / 2) }
		log("RELOCATE|LaundryEntry parts %d|old leaf X %.2f face Z %.2f|new leaf X %.2f face Z %.2f|wall probes %s",
			n, oldX, oldFace, leaf.Position.X, faceZ, table.concat(hitTxt, "; "))
	end
end

---------------------------------------------------------------- anchor
local anchor = { mode = "fallback" }
if CONFIG.Override then
	local o = CONFIG.Override
	anchor.mode = "override"
	anchor.x, anchor.z = o.x, o.z
	anchor.floorY = o.floorY or CONFIG.FallbackFloorY
	anchor.inward = (o.inward or CONFIG.FallbackInward).Unit
	anchor.width = o.width or CONFIG.FallbackWidth
	anchor.height = o.height or CONFIG.FallbackHeight
elseif leaf then
	anchor.mode = "LaundryEntry"
	local lo, hi = aabb(leaf)
	anchor.x, anchor.z = leaf.Position.X, leaf.Position.Z
	anchor.floorY = lo.Y
	anchor.width = math.max(hi.X - lo.X, hi.Z - lo.Z)
	anchor.height = hi.Y - lo.Y
	-- thin axis of the leaf is its normal; inward = normal pointing away from the hallway.
	-- rb13: leaf plane XY on the north wall, faces -Z, so inward is +Z.
	local sx, sz = hi.X - lo.X, hi.Z - lo.Z
	local normal = sx <= sz and Vector3.new(1, 0, 0) or Vector3.new(0, 0, 1)
	-- hallway side: the side where the floor continues at the same level and players stand. Probe both sides by
	-- counting collidable parts within 4 studs at chest height; the hallway is the more open side only if the room
	-- side is walled, so default to the rb13 convention (inward +normal toward the gym side) and flip only if the
	-- leaf LookVector clearly says otherwise.
	anchor.inward = normal
	if normal.Z == 1 then anchor.inward = Vector3.new(0, 0, 1) end
	if leaf:GetAttribute("LaundryInward") then
		local a = leaf:GetAttribute("LaundryInward")
		if typeof(a) == "Vector3" then anchor.inward = a.Unit end
	end
else
	-- laundrydoor1: no RacFloor1 leaf -> keep the room frame on the relocated opening (never on an arbitrary part)
	anchor.x = CONFIG.EntryX or CONFIG.FallbackX
	anchor.z = CONFIG.EntryX and (CONFIG.EntryFaceFallbackZ - 0.05) or CONFIG.FallbackZ
	anchor.floorY = CONFIG.FallbackFloorY
	log("ENTRY|WARN|RacFloor1 LaundryEntryLeaf not found after %.0fs; frame from CONFIG at X %.2f Z %.2f", CONFIG.WaitForEntry, anchor.x, anchor.z)
	anchor.inward = CONFIG.FallbackInward.Unit
	anchor.width = CONFIG.FallbackWidth
	anchor.height = CONFIG.FallbackHeight
end
-- snap inward to the dominant axis
if math.abs(anchor.inward.X) >= math.abs(anchor.inward.Z) then
	anchor.inward = Vector3.new(anchor.inward.X >= 0 and 1 or -1, 0, 0)
else
	anchor.inward = Vector3.new(0, 0, anchor.inward.Z >= 0 and 1 or -1)
end
log("anchor|mode %s|entry parts %d|leaf %s|%.2f,%.2f|floorY %.3f|inward %s|opening %.2f x %.2f|waited %.1fs",
	anchor.mode, #entryParts, leaf and leaf:GetFullName() or "none", anchor.x, anchor.z, anchor.floorY,
	v3(anchor.inward), anchor.width, anchor.height, CONFIG.WaitForEntry)

-- Room frame: origin on the leaf plane at floor level, local +Z = inward (into the room), local +X = along the wall.
local origin = Vector3.new(anchor.x, anchor.floorY, anchor.z)
local inward = anchor.inward
local right = Vector3.new(-inward.Z, 0, inward.X) -- inward +Z -> right -X
local roomCF = CFrame.fromMatrix(origin, right, Vector3.new(0, 1, 0), inward)
local function L(x, y, z) return roomCF * Vector3.new(x, y, z) end
local function LF(x, y, z) return roomCF * CFrame.new(x, y, z) end
-- local box from (x0..x1, y0..y1, z0..z1)
local function lbox(name, x0, x1, y0, y1, z0, z1, color, mat, parent, collide)
	if x1 - x0 < 0 or y1 - y0 < 0 or z1 - z0 < 0 then
		print(("LAUNDRY|LBOX|WARN|%s inverted (x %.2f..%.2f y %.2f..%.2f z %.2f..%.2f)"):format(name, x0, x1, y0, y1, z0, z1))
	end
	return newPart(name, Vector3.new(math.max(x1 - x0, 0.02), math.max(y1 - y0, 0.02), math.max(z1 - z0, 0.02)),
		LF((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2), color, mat, parent, collide)
end
local function toLocal(wp) return roomCF:PointToObjectSpace(wp) end
local function localAABB(p)
	local lo, hi = aabb(p)
	local a, b = Vector3.new(math.huge, math.huge, math.huge), Vector3.new(-math.huge, -math.huge, -math.huge)
	for _, cx in ipairs({ lo.X, hi.X }) do
		for _, cy in ipairs({ lo.Y, hi.Y }) do
			for _, cz in ipairs({ lo.Z, hi.Z }) do
				local q = toLocal(Vector3.new(cx, cy, cz))
				a = Vector3.new(math.min(a.X, q.X), math.min(a.Y, q.Y), math.min(a.Z, q.Z))
				b = Vector3.new(math.max(b.X, q.X), math.max(b.Y, q.Y), math.max(b.Z, q.Z))
			end
		end
	end
	return a, b
end

---------------------------------------------------------------- measure floor top and the wall thickness behind the leaf
local parts = allParts()
local floorTop = anchor.floorY
for _, p in ipairs(parts) do
	if p:IsDescendantOf(root) or isHelper(p) then continue end
	local a, b = localAABB(p)
	if a.X <= 0 and b.X >= 0 and a.Z <= -3 and b.Z >= -3 and b.Y <= anchor.floorY + 0.6 and b.Y > floorTop and (b.Y - a.Y) < 1.5 then
		floorTop = b.Y
	end
end

-- wall back face: furthest local Z (<= 6) of a solid/visible part crossing the entry centre line at chest height
local wallBackZ = 0.3
local wallHits = {}
for _, p in ipairs(parts) do
	if p:IsDescendantOf(root) or isHelper(p) then continue end
	if p.Transparency >= 0.98 and not p.CanCollide then continue end
	local a, b = localAABB(p)
	if a.X <= 0 and b.X >= 0 and a.Y <= 3 and b.Y >= 3 and b.Z > -0.3 and a.Z < 6 then
		if b.Z - a.Z > 12 and b.X - a.X > 40 then continue end -- huge floors/ceilings slabs are handled separately
		table.insert(wallHits, ("%s[z %.2f..%.2f]"):format(p.Name, a.Z, b.Z))
		if b.Z > wallBackZ and a.Z < 6 then wallBackZ = math.min(b.Z, 6) end
	end
end
log("measure|floorTop %.3f (anchor floorY %.3f)|wall back local Z %.2f|parts crossing entry line: %s",
	floorTop, anchor.floorY, wallBackZ, #wallHits > 0 and table.concat(wallHits, ", ") or "none")

---------------------------------------------------------------- displace helpers
local displacedCount = 0
local function park(p, why)
	if p:IsDescendantOf(root) then return end
	displacedCount += 1
	log("DISPLACE|%s|%s|%s", p:GetFullName(), v3(p.Position), why)
	p.Parent = displaced
end

local meshCutBoxes = {}
local beside = CONFIG.Layout == "BesideGym"
local T = CONFIG.WallThick
local function lx(wx) return anchor.x - wx end -- world X -> local X (local +X = world -X)
local function lz(wz) return wz - anchor.z end -- world Z -> local Z (local +Z = world +Z)
local rx0, rx1, rz0, rz1
if beside then
	rx0, rx1 = lx(CONFIG.RoomWorld.x1), lx(CONFIG.RoomWorld.x0) -- rx0 = east interior face, rx1 = west interior face
	rz0, rz1 = lz(CONFIG.RoomWorld.z0), lz(CONFIG.RoomWorld.z1)
else
	rx0, rx1 = -CONFIG.RoomWidth / 2, CONFIG.RoomWidth / 2
	rz0 = wallBackZ + 0.05
	rz1 = rz0 + CONFIG.RoomDepth
end
local W, H = rx1 - rx0, CONFIG.RoomHeight
local rcx = (rx0 + rx1) / 2
local hw = CONFIG.FallbackWidth / 2
if anchor.width > 1.5 and anchor.width < 8 then hw = anchor.width / 2 end
local openH = anchor.height > 4 and anchor.height or CONFIG.FallbackHeight

-- Room volume in local coords for overlap reporting
local roomLo = Vector3.new(rx0 - T, -0.5, beside and (rz0 - T) or -0.3)
local roomHi = Vector3.new(rx1 + T, H + T, rz1 + T)
local zFront, zBack = rz0, rz1

---------------------------------------------------------------- overlap report (brute force, every BasePart)
local preExisting = {}
for _, p in ipairs(parts) do
	if p:IsDescendantOf(root) then continue end
	local a, b = localAABB(p)
	if boxesOverlap(a, b, roomLo, roomHi, 0.01) then
		table.insert(preExisting, { p = p, a = a, b = b })
	end
end
log("room|layout %s|local X %.2f..%.2f|Z %.2f..%.2f|height %.1f|world corners %s / %s",
	CONFIG.Layout, rx0, rx1, rz0, rz1, H, v3(L(rx0, 0, rz0)), v3(L(rx1, 0, rz1)))
if beside then
	log("placement|room interior world X %.2f..%.2f Z %.2f..%.2f|east outer face X %.2f|gym inner west edge X %.2f|gym skin X %.2f (gap %.2f)|roof eave X %.2f (gap %.2f)",
		CONFIG.RoomWorld.x0, CONFIG.RoomWorld.x1, CONFIG.RoomWorld.z0, CONFIG.RoomWorld.z1,
		CONFIG.RoomWorld.x1 + T, CONFIG.GymWestEdgeX, CONFIG.GymSkinX, CONFIG.GymSkinX - (CONFIG.RoomWorld.x1 + T),
		CONFIG.GymEaveX, CONFIG.GymEaveX - (CONFIG.RoomWorld.x1 + T))
end
-- overlapflag1: preExisting is also read by the passage clearing fallback below, so its scan always runs;
-- only the per-part lines are gated (no per-part string formatting while CONFIG.DebugOverlap is off).
if CONFIG.DebugOverlap then
	local shown = 0
	for _, e in ipairs(preExisting) do
		shown += 1
		if shown > 60 then log("OVERLAP|... %d more", #preExisting - 60) break end
		local p = e.p
		log("OVERLAP|%s|%s|local X %.2f..%.2f Y %.2f..%.2f Z %.2f..%.2f|collide %s|transp %.2f|query %s",
			p:GetFullName(), p.ClassName, e.a.X, e.b.X, e.a.Y, e.b.Y, e.a.Z, e.b.Z,
			tostring(p.CanCollide), p.Transparency, tostring(p.CanQuery))
	end
end
log("OVERLAP|count %d pre-existing parts intersect the room volume", #preExisting)
if beside then
	-- link volumes (vestibule + west link), brute force over every BasePart
	local linkBoxes = {
		{ "vestibule", Vector3.new(lx(CONFIG.Vestibule.x1) - T, -0.5, -0.3), Vector3.new(lx(CONFIG.Vestibule.x0) + T, H, lz(CONFIG.Vestibule.z1) + T) },
		{ "westlink", Vector3.new(lx(CONFIG.Vestibule.x0), -0.5, lz(CONFIG.CorridorZ0) - T), Vector3.new(rx0, H, lz(CONFIG.Vestibule.z1) + T) }, -- rb5: local X runs vestibule (small) -> room (large)
	}
	for _, lb in ipairs(linkBoxes) do
		local n = 0
		for _, p in ipairs(parts) do
			if p:IsDescendantOf(root) then continue end
			local a, b = localAABB(p)
			if boxesOverlap(a, b, lb[2], lb[3], 0.01) then
				n += 1
				if CONFIG.DebugOverlap and n <= 40 then -- overlapflag1
					log("OVERLAP|%s|%s|world-ish local X %.2f..%.2f Y %.2f..%.2f Z %.2f..%.2f|collide %s|transp %.2f",
						lb[1], p:GetFullName(), a.X, b.X, a.Y, b.Y, a.Z, b.Z, tostring(p.CanCollide), p.Transparency)
				end
			end
		end
		log("OVERLAP|%s|count %d pre-existing parts intersect", lb[1], n)
	end
end

---------------------------------------------------------------- clear the entry passage (leaf plane -> room interior)
local function clearBox(label, pLo, pHi)
	local n = 0
	for _, p in ipairs(allParts()) do
		if not p.Parent or p:IsDescendantOf(root) or isHelper(p) then continue end
		if string.sub(p.Name, 1, 12) == "LaundryEntry" then continue end
		local a, b = localAABB(p)
		if not boxesOverlap(a, b, pLo, pHi, 0.02) then continue end
		n += 1
		local sizeY = b.Y - a.Y
		if sizeY < 0.8 and (b.Y <= floorTop - anchor.floorY + 0.35 or a.Y >= pHi.Y) then
			log("PASSAGE|%s|keep slab|%s", label, p:GetFullName())
			continue
		end
		local big = (b.X - a.X) > (pHi.X - pLo.X) + 2 * CONFIG.LargeBlockerMargin
			or (b.Z - a.Z) > (pHi.Z - pLo.Z) + 2 * CONFIG.LargeBlockerMargin
			or (b.X - a.X) > 12
		if big and not CONFIG.DisplaceLargeBlockers then
			log("PASSAGE|%s|BLOCKER-LARGE kept|%s|local X %.2f..%.2f Y %.2f..%.2f Z %.2f..%.2f", label, p:GetFullName(), a.X, b.X, a.Y, b.Y, a.Z, b.Z)
			continue
		end
		park(p, label .. " blocker")
	end
	log("PASSAGE|%s|candidates %d", label, n)
end
if beside and CONFIG.ClearEntryPassage then
	local fyL = floorTop - anchor.floorY
	local m = CONFIG.CutoutMargin
	local topY = fyL + math.min(openH, CONFIG.CorridorHeight) + CONFIG.CutoutTopMargin
	-- world cutouts (axis-aligned)
	local cutouts = {
		{ "vestibule", Vector3.new(math.min(anchor.x - hw - m, CONFIG.Vestibule.x0 - 0.02), anchor.floorY + 0.02, anchor.z - 0.3),
			Vector3.new(math.max(anchor.x + hw + m, CONFIG.Vestibule.x1 + 0.02), anchor.floorY + topY, CONFIG.Vestibule.z1) },
		-- rb5: overlaps 0.3 into the vestibule so no sliver of the gym wall-band collider is left between the two cutouts
		{ "westpassage", Vector3.new(CONFIG.RoomWorld.x1 - T, anchor.floorY + 0.02, CONFIG.CorridorZ0),
			Vector3.new(CONFIG.Vestibule.x0 + 0.3, anchor.floorY + topY, CONFIG.Vestibule.z1) },
	}
	local LOBBY = { Vector3.new(-12.85, -5, 28), Vector3.new(-6.57, 20, 33) }
	local function overlapsLobby(p)
		local lo, hi = aabb(p)
		return lo.X < LOBBY[2].X and hi.X > LOBBY[1].X and lo.Z < LOBBY[2].Z and hi.Z > LOBBY[1].Z
	end
	local function hitsAnyCutout(p)
		local lo, hi = aabb(p)
		for _, c in ipairs(cutouts) do
			if lo.X < c[3].X and hi.X > c[2].X and lo.Y < c[3].Y and hi.Y > c[2].Y and lo.Z < c[3].Z and hi.Z > c[2].Z then return true end
		end
		return false
	end
	local function isFloorOrCeiling(p)
		local lo, hi = aabb(p)
		return (hi.Y - lo.Y) < 0.8 and (hi.Y <= floorTop + 0.35 or lo.Y >= floorTop + math.min(openH, CONFIG.CorridorHeight))
	end
	local piecesFolder = Instance.new("Folder")
	piecesFolder.Name = "LaundryWallPieces"
	piecesFolder.Parent = root
	local pieceCount = 0

	-- subtract a world AABB cutout from a (near axis-aligned) Part, in the part's own local frame
	local function localCut(p, c0, c1)
		local mn, mx = Vector3.new(math.huge, math.huge, math.huge), Vector3.new(-math.huge, -math.huge, -math.huge)
		for _, x in ipairs({ c0.X, c1.X }) do
			for _, y in ipairs({ c0.Y, c1.Y }) do
				for _, z in ipairs({ c0.Z, c1.Z }) do
					local lp = p.CFrame:PointToObjectSpace(Vector3.new(x, y, z))
					mn = Vector3.new(math.min(mn.X, lp.X), math.min(mn.Y, lp.Y), math.min(mn.Z, lp.Z))
					mx = Vector3.new(math.max(mx.X, lp.X), math.max(mx.Y, lp.Y), math.max(mx.Z, lp.Z))
				end
			end
		end
		local h = p.Size / 2
		return Vector3.new(math.max(mn.X, -h.X), math.max(mn.Y, -h.Y), math.max(mn.Z, -h.Z)),
			Vector3.new(math.min(mx.X, h.X), math.min(mx.Y, h.Y), math.min(mx.Z, h.Z))
	end
	local function makePiece(src, l0, l1, idx)
		if l1.X - l0.X < 0.03 or l1.Y - l0.Y < 0.03 or l1.Z - l0.Z < 0.03 then return nil end
		local q = src:Clone()
		q:ClearAllChildren()
		q.Name = "LaundryWallPiece_" .. idx
		q.Size = l1 - l0
		q.CFrame = src.CFrame * CFrame.new((l0 + l1) / 2)
		q.Material = src.Material
		q.Color = src.Color
		q.Transparency = src.Transparency
		q.Reflectance = src.Reflectance
		q.CanCollide = src.CanCollide
		q.CanQuery = src.CanQuery
		q.CanTouch = src.CanTouch
		q.Anchored = true
		q.Parent = piecesFolder
		return q
	end
	-- returns list of pieces replacing p after removing the cutout (may be empty if fully inside)
	local function splitAround(p, c0, c1)
		local h = p.Size / 2
		local k0, k1 = localCut(p, c0, c1)
		if k1.X <= k0.X or k1.Y <= k0.Y or k1.Z <= k0.Z then return { p } end
		local boxes = {
			{ Vector3.new(-h.X, -h.Y, -h.Z), Vector3.new(k0.X, h.Y, h.Z) }, -- local -X side
			{ Vector3.new(k1.X, -h.Y, -h.Z), Vector3.new(h.X, h.Y, h.Z) }, -- local +X side
			{ Vector3.new(k0.X, -h.Y, -h.Z), Vector3.new(k1.X, k0.Y, h.Z) }, -- below
			{ Vector3.new(k0.X, k1.Y, -h.Z), Vector3.new(k1.X, h.Y, h.Z) }, -- lintel above
			{ Vector3.new(k0.X, k0.Y, -h.Z), Vector3.new(k1.X, k1.Y, k0.Z) }, -- local -Z side
			{ Vector3.new(k0.X, k0.Y, k1.Z), Vector3.new(k1.X, k1.Y, h.Z) }, -- local +Z side
		}
		local out = {}
		for _, bx in ipairs(boxes) do
			pieceCount += 1
			local q = makePiece(p, bx[1], bx[2], pieceCount)
			if q then table.insert(out, q) end
		end
		return out
	end

	local candidates = {}
	for _, p in ipairs(allParts()) do
		if p.Parent and not p:IsDescendantOf(root) and not isHelper(p) and string.sub(p.Name, 1, 12) ~= "LaundryEntry" and hitsAnyCutout(p) then
			table.insert(candidates, p)
		end
	end
	local meshCount = 0
	for _, p in ipairs(candidates) do
		local lo, hi = aabb(p)
		if p:IsA("MeshPart") or p:IsA("UnionOperation") then
			meshCount += 1
			local ext = math.max(hi.X - lo.X, hi.Y - lo.Y, hi.Z - lo.Z)
			local small = ext < CONFIG.SmallMeshMaxExtent
			log("MESHCHUNK|%s|%s|parent %s|AABB X %.2f..%.2f Y %.2f..%.2f Z %.2f..%.2f|collide %s|transp %.2f|%s",
				p:GetFullName(), p.ClassName, p.Parent and p.Parent:GetFullName() or "?", lo.X, hi.X, lo.Y, hi.Y, lo.Z, hi.Z,
				tostring(p.CanCollide), p.Transparency, small and "small" or "giant multi-surface chunk")
			if small and CONFIG.HideVisualMeshChunks then
				p.Transparency = 1
				p.CanCollide, p.CanQuery, p.CanTouch = false, false, false
				log("MESHCHUNK|hidden small chunk %s (no rebuild of its other stretches)", p:GetFullName())
			elseif not small then
				log("MESHCHUNK|kept %s (giant chunk: hiding it would remove floor/ceiling/gym surfaces)", p:GetFullName())
			end
		elseif p:IsA("Part") and p.Shape == Enum.PartType.Block then
			if overlapsLobby(p) then
				log("SPLIT|skip (locker lobby safety bounds)|%s", p:GetFullName())
			elseif isFloorOrCeiling(p) then
				log("SPLIT|keep floor/ceiling slab|%s|Y %.2f..%.2f", p:GetFullName(), lo.Y, hi.Y)
			elseif not CONFIG.SplitSlabs then
				log("SPLIT|disabled|%s", p:GetFullName())
			else
				local pieces = { p }
				for _, c in ipairs(cutouts) do
					local nextPieces = {}
					for _, q in ipairs(pieces) do
						if hitsAnyCutout(q) then
							local res = splitAround(q, c[2], c[3])
							local split = not (#res == 1 and res[1] == q)
							for _, r in ipairs(res) do table.insert(nextPieces, r) end
							if split and q ~= p then q.Parent = displaced end -- intermediate piece replaced by its splits
						else
							table.insert(nextPieces, q)
						end
					end
					pieces = nextPieces
				end
				local kept, unchanged = 0, false
				for _, q in ipairs(pieces) do
					if q == p then unchanged = true else kept += 1 end
				end
				if unchanged then
					log("SPLIT|unchanged (no local intersection)|%s|AABB X %.2f..%.2f Y %.2f..%.2f Z %.2f..%.2f|collide %s",
						p:GetFullName(), lo.X, hi.X, lo.Y, hi.Y, lo.Z, hi.Z, tostring(p.CanCollide))
				else
					log("SPLIT|%s|%s|AABB X %.2f..%.2f Y %.2f..%.2f Z %.2f..%.2f|pieces kept %d|original parked",
						p:GetFullName(), p.ClassName, lo.X, hi.X, lo.Y, hi.Y, lo.Z, hi.Z, kept)
					park(p, "split around the laundry passage")
				end
			end
		else
			log("SPLIT|unsupported shape, parked if small|%s|%s", p:GetFullName(), p.ClassName)
			if (hi.X - lo.X) < 6 and (hi.Z - lo.Z) < 6 then park(p, "small blocker in passage") end
		end
	end
	log("SPLIT|candidates %d|mesh chunks %d|pieces created %d|displaced %d", #candidates, meshCount, pieceCount, displacedCount)
elseif CONFIG.ClearEntryPassage then
	local pLo = Vector3.new(-hw + 0.1, floorTop - anchor.floorY + 0.3, -0.25)
	local pHi = Vector3.new(hw - 0.1, openH - 0.25, zFront + 0.1)
	for _, e in ipairs(preExisting) do
		local p = e.p
		if not p.Parent or p:IsDescendantOf(root) or isHelper(p) then continue end
		if string.sub(p.Name, 1, 12) == "LaundryEntry" then continue end
		if not boxesOverlap(e.a, e.b, pLo, pHi, 0.02) then continue end
		-- floors / ceilings: flat slabs
		local sizeY = e.b.Y - e.a.Y
		if sizeY < 0.8 and (e.b.Y <= floorTop - anchor.floorY + 0.35 or e.a.Y >= openH) then
			log("PASSAGE|keep slab|%s", p:GetFullName())
			continue
		end
		local big = (e.b.X - e.a.X) > (pHi.X - pLo.X) + 2 * CONFIG.LargeBlockerMargin
			or (e.b.Z - e.a.Z) > (pHi.Z - pLo.Z) + 2 * CONFIG.LargeBlockerMargin + 6
		if big and not CONFIG.DisplaceLargeBlockers then
			log("PASSAGE|BLOCKER-LARGE kept|%s", p:GetFullName())
			continue
		end
		if big then
			-- never pull a whole wall/floor out: only if it is a thin wall slab crossing the opening
			local thinZ = (e.b.Z - e.a.Z) <= 5
			if not thinZ then
				log("PASSAGE|BLOCKER-LARGE kept (not a thin wall)|%s", p:GetFullName())
				continue
			end
		end
		park(p, big and "large thin wall across the laundry passage" or "blocks the laundry passage")
	end
end


---------------------------------------------------------------- EditableMesh cut spec for the client cutter (RacLaundryMeshCut, RunContext = Client)
-- An EditableMesh applied on the server is not replicated to clients (see RacNorthEast2MeshCut notes), so the server only
-- publishes the world cutouts + the RAC_Tour MeshParts whose bounds cross them; each client cuts its own copy.
if beside and CONFIG.ClearEntryPassage and CONFIG.MeshCut then
	local okPub, errPub = pcall(function()
		local ReplicatedStorage = game:GetService("ReplicatedStorage")
		local fyL = floorTop - anchor.floorY
		local m = CONFIG.CutoutMargin
		local topY = fyL + math.min(openH, CONFIG.CorridorHeight) + CONFIG.CutoutTopMargin
		-- rb4: cut ONLY the two wall crossings (gym south wall at the entry, gym west wall where the link leaves);
		-- never the gym interior. Both openings are enclosed by our link walls + GymBacking plates on the gym side.
		-- rb5: entry on the grey wall right of the fire cabinet. hallwall = hallway wall crossing, inside the rb13 frame
		-- (frame X anchor +-(hw+0.22), top openH+0.22) and under its head; vestibule = inside the gym west wall band, never
		-- reaching the gym's inner face (X > -24.25); westskin = gym skin + roof eave where the link leaves. All boxes stay
		-- inside our own walls/ceiling, so nothing is opened toward the gym hall or the hallway.
		local frameTop = anchor.floorY + openH + 0.15
		local linkTop = anchor.floorY + fyL + CONFIG.CorridorHeight + 0.05
		local faceZ = anchor.z + 0.05
		local vx0w, vx1w = CONFIG.Vestibule.x0 + 0.02, math.min(CONFIG.Vestibule.x1 - 0.02, CONFIG.GymWestEdgeX - 0.2)
		local cutouts = {
			{ "hallwall", Vector3.new(math.max(anchor.x - hw - m, vx0w), anchor.floorY + 0.02, anchor.z - 0.3),
				Vector3.new(math.min(anchor.x + hw + m, vx1w), frameTop, faceZ + 0.55) },
			{ "vestibule", Vector3.new(vx0w, anchor.floorY + 0.02, faceZ + 0.55),
				Vector3.new(vx1w, linkTop, CONFIG.Vestibule.z1 - 0.02) },
			{ "westskin", Vector3.new(CONFIG.GymEaveX - 0.15, anchor.floorY + 0.02, CONFIG.CorridorZ0 + 0.02),
				Vector3.new(CONFIG.Vestibule.x0 + 0.05, linkTop, CONFIG.Vestibule.z1 - 0.02) },
		}
		local tour = workspace:FindFirstChild("RAC_Tour")
		local targets = {}
		if tour then
			for _, p in ipairs(tour:GetDescendants()) do
				if p:IsA("MeshPart") then
					local lo, hi = aabb(p)
					local hit = false
					for _, c in ipairs(cutouts) do
						if lo.X < c[3].X and hi.X > c[2].X and lo.Y < c[3].Y and hi.Y > c[2].Y and lo.Z < c[3].Z and hi.Z > c[2].Z then hit = true end
					end
					-- locker lobby safety: never target a mesh that lives only in the lobby bounds
					local lobbyOnly = hi.X > -12.85 and lo.X < -6.57 and hi.Z > 28 and lo.Z < 33 and hi.X < -6.57 and lo.X > -12.85
					if hit and not lobbyOnly then table.insert(targets, p) end
				end
			end
		end
		for _, c in ipairs(cutouts) do table.insert(meshCutBoxes, { c[2], c[3] }) end
		local oldSpec = ReplicatedStorage:FindFirstChild("RacLaundryMeshCut")
		if oldSpec then oldSpec:Destroy() end
		local spec = Instance.new("Folder")
		spec.Name = "RacLaundryMeshCut"
		for _, c in ipairs(cutouts) do
			local cfg = Instance.new("Configuration")
			cfg.Name = "Cutout_" .. c[1]
			cfg:SetAttribute("Min", c[2])
			cfg:SetAttribute("Max", c[3])
			cfg.Parent = spec
		end
		for _, p in ipairs(targets) do
			local ov = Instance.new("ObjectValue")
			ov.Name = "Target"
			ov.Value = p
			ov.Parent = spec
		end
		spec:SetAttribute("Targets", #targets)
		spec.Parent = ReplicatedStorage
		spec:SetAttribute("Ready", true)
		local ctxt = {}
		for _, c in ipairs(cutouts) do
			table.insert(ctxt, ("%s X %.2f..%.2f Y %.2f..%.2f Z %.2f..%.2f"):format(c[1], c[2].X, c[3].X, c[2].Y, c[3].Y, c[2].Z, c[3].Z))
		end
		log("MESHCUT|spec published|cutouts %d|targets %d|%s", #cutouts, #targets, table.concat(ctxt, "|"))
		for _, p in ipairs(targets) do log("MESHCUT|target|%s", p:GetFullName()) end
	end)
	if not okPub then log("MESHCUT|ERR|spec|%s", tostring(errPub)) end
end

---------------------------------------------------------------- room shell
local shell = Instance.new("Model")
shell.Name = "LaundryRoom"
shell.Parent = buildRoot

local fy = floorTop - anchor.floorY -- local floor top
local ceilY = fy + H
if beside then
	local cap = CONFIG.PocketCeilingY - 0.1 - anchor.floorY
	if ceilY > cap then
		log("shell|ceiling lowered from %.2f to %.2f to stay under the pocket ceiling Y %.2f", ceilY, cap, CONFIG.PocketCeilingY)
		ceilY = cap
	end
end

local FLOORC = Color3.fromRGB(96, 94, 90) -- rb5: dark matte concrete floor
local FT = CONFIG.FloorThick
-- rb5: solid slab, FloorThick deep, top 0.03 above the measured hallway floor, running under every wall (T overlap)
local floor = lbox("LaundryFloor", rx0 - T, rx1 + T, fy + 0.03 - FT, fy + 0.03, rz0 - T, rz1 + T, FLOORC, Enum.Material.Concrete, shell, true)
floor.Reflectance = 0
floor.Transparency = 0
local floorParts = { floor }
-- ceiling + drop-ceiling grid
lbox("LaundryCeiling", rx0 - T, rx1 + T, ceilY, ceilY + 0.4, rz0 - T, rz1 + T, CEIL, Enum.Material.SmoothPlastic, shell)
for x = rx0 + 2, rx1 - 0.1, 2 do
	lbox("CeilingGridX", x - 0.04, x + 0.04, ceilY - 0.03, ceilY, rz0, rz1, GRID, Enum.Material.Metal, shell, false)
end
for z = rz0 + 2, rz1 - 0.1, 2 do
	lbox("CeilingGridZ", rx0, rx1, ceilY - 0.03, ceilY, z - 0.04, z + 0.04, GRID, Enum.Material.Metal, shell, false)
end

-- corridor openings (local coords), BesideGym only
local vx0, vx1, vz1, cz0, ch
local linkOpenZ0, linkOpenZ1
if beside then
	vx0, vx1 = lx(CONFIG.Vestibule.x1), lx(CONFIG.Vestibule.x0)
	vz1 = lz(CONFIG.Vestibule.z1)
	cz0 = lz(CONFIG.CorridorZ0)
	ch = math.min(CONFIG.CorridorHeight, ceilY - fy - 0.2)
	-- opening in the room's east wall where the L-corridor arrives (local +X corridor -> room)
	linkOpenZ0, linkOpenZ1 = cz0, vz1
end

-- outer walls
lbox("LaundryWall_Back", rx0 - T, rx1 + T, fy, ceilY, rz1, rz1 + T, WALL, Enum.Material.SmoothPlastic, shell) -- north
lbox("LaundryWall_West", rx1, rx1 + T, fy, ceilY, rz0 - T, rz1, WALL, Enum.Material.SmoothPlastic, shell)
if beside then
	-- south wall solid; east wall with the corridor opening
	lbox("LaundryWall_South", rx0, rx1, fy, ceilY, rz0 - T, rz0, WALL, Enum.Material.SmoothPlastic, shell)
	lbox("LaundryWall_East_S", rx0 - T, rx0, fy, ceilY, rz0 - T, linkOpenZ0, WALL, Enum.Material.SmoothPlastic, shell)
	lbox("LaundryWall_East_N", rx0 - T, rx0, fy, ceilY, linkOpenZ1, rz1, WALL, Enum.Material.SmoothPlastic, shell)
	lbox("LaundryWall_East_Head", rx0 - T, rx0, fy + ch, ceilY, linkOpenZ0, linkOpenZ1, WALL, Enum.Material.SmoothPlastic, shell)
else
	lbox("LaundryWall_East", rx0 - T, rx0, fy, ceilY, rz0 - T, rz1, WALL, Enum.Material.SmoothPlastic, shell)
	-- front wall with the entry opening
	lbox("LaundryWall_FrontL", rx0, -hw - 0.22, fy, ceilY, rz0 - T, rz0, WALL, Enum.Material.SmoothPlastic, shell)
	lbox("LaundryWall_FrontR", hw + 0.22, rx1, fy, ceilY, rz0 - T, rz0, WALL, Enum.Material.SmoothPlastic, shell)
	lbox("LaundryWall_FrontHead", -hw - 0.22, hw + 0.22, fy + openH + 0.22, ceilY, rz0 - T, rz0, WALL, Enum.Material.SmoothPlastic, shell)
	if CONFIG.BuildPassageSleeve and rz0 > 0.4 then
		lbox("LaundryPassage_Left", -hw - 0.22, -hw, fy, fy + openH + 0.22, 0.1, rz0 - T + 0.01, WALL, Enum.Material.SmoothPlastic, shell)
		lbox("LaundryPassage_Right", hw, hw + 0.22, fy, fy + openH + 0.22, 0.1, rz0 - T + 0.01, WALL, Enum.Material.SmoothPlastic, shell)
		lbox("LaundryPassage_Top", -hw - 0.22, hw + 0.22, fy + openH, fy + openH + 0.22, 0.1, rz0 - T + 0.01, WALL, Enum.Material.SmoothPlastic, shell)
		lbox("LaundryPassage_Floor", -hw - 0.22, hw + 0.22, fy - 0.2, fy + 0.03, 0.05, rz0, TERRAZZO, Enum.Material.Marble, shell)
	end
end

-- baseboards (inside faces)
local bh = 0.34
lbox("LaundryBase_Back", rx0, rx1, fy, fy + bh, rz1 - 0.05, rz1, BASE, Enum.Material.SmoothPlastic, shell, false)
lbox("LaundryBase_West", rx1 - 0.05, rx1, fy, fy + bh, rz0, rz1, BASE, Enum.Material.SmoothPlastic, shell, false)
if beside then
	lbox("LaundryBase_South", rx0, rx1, fy, fy + bh, rz0, rz0 + 0.05, BASE, Enum.Material.SmoothPlastic, shell, false)
	lbox("LaundryBase_East_S", rx0, rx0 + 0.05, fy, fy + bh, rz0, linkOpenZ0, BASE, Enum.Material.SmoothPlastic, shell, false)
	lbox("LaundryBase_East_N", rx0, rx0 + 0.05, fy, fy + bh, linkOpenZ1, rz1, BASE, Enum.Material.SmoothPlastic, shell, false)
else
	lbox("LaundryBase_East", rx0, rx0 + 0.05, fy, fy + bh, rz0, rz1, BASE, Enum.Material.SmoothPlastic, shell, false)
	lbox("LaundryBase_FrontL", rx0, -hw - 0.22, fy, fy + bh, rz0, rz0 + 0.05, BASE, Enum.Material.SmoothPlastic, shell, false)
	lbox("LaundryBase_FrontR", hw + 0.22, rx1, fy, fy + bh, rz0, rz0 + 0.05, BASE, Enum.Material.SmoothPlastic, shell, false)
end

-- overhead steel pipes along the ceiling (vent duct + two water lines)
lbox("LaundryDuct", rx0, rx1, ceilY - 1.6, ceilY - 0.5, rz1 - 3.0, rz1 - 1.4, STEEL, Enum.Material.Metal, shell, false)
for i, dx in ipairs({ 0.0, 0.45 }) do
	local pz = rz1 - 0.55 - dx
	local pipe = newPart("LaundryPipe_" .. i, Vector3.new(W - 0.2, 0.22, 0.22), LF(rcx, ceilY - 0.9, pz), i == 1 and PIPE or Color3.fromRGB(150, 70, 60), Enum.Material.Metal, shell, false)
	pipe.Shape = Enum.PartType.Cylinder
	pipe.CFrame = LF(rcx, ceilY - 0.9, pz) * CFrame.Angles(0, math.rad(90), 0)
end

---------------------------------------------------------------- L-corridor (BesideGym): vestibule behind LaundryEntry + link west into the room
if beside then
	local cor = Instance.new("Model")
	cor.Name = "LaundryLink"
	cor.Parent = buildRoot
	local ctop = fy + ch
	-- floors + ceilings
	local TE = CONFIG.VestibuleEastT
	-- rb5: solid slabs (FloorThick), from the leaf plane under the threshold, overlapping each other and the room slab
	table.insert(floorParts, lbox("Link_Floor_Vestibule", vx0 - TE, vx1 + T, fy + 0.03 - FT, fy + 0.03, 0.0, vz1 + T, FLOORC, Enum.Material.Concrete, cor, true))
	-- rb5 ROOT CAUSE of the missing floor: local +X = world -X, so the link runs from local vx1 (vestibule world-west face)
	-- UP to rx0 (room east face). rb1-rb4 passed (rx0 - T, vx0), i.e. x0 > x1, and lbox clamped every link floor, ceiling and
	-- wall to a 0.02-stud sliver: the whole west link (X -35.0..-20.8) had no floor, no ceiling and no side walls.
	table.insert(floorParts, lbox("Link_Floor_West", vx1 + T, rx0 - T, fy + 0.03 - FT, fy + 0.03, cz0 - T, vz1 + T, FLOORC, Enum.Material.Concrete, cor, true))
	lbox("Link_Ceiling_Vestibule", vx0 - TE, vx1 + T, ctop, ctop + 0.3, 0.06, vz1 + T, CEIL, Enum.Material.SmoothPlastic, cor)
	lbox("Link_Ceiling_West", vx1 + T, rx0 - T, ctop, ctop + 0.3, cz0 - T, vz1 + T, CEIL, Enum.Material.SmoothPlastic, cor)
	-- vestibule side walls; the west side is open where the link leaves (Z cz0..vz1)
	-- local +X = world -X, so "East" (local vx1 side) is the WORLD WEST side of the vestibule, where the west link leaves
	-- (Z cz0..vz1). It must be open there; the world east side (local vx0) is solid for the full depth.
	-- rb5: start 0.06 behind the leaf plane so nothing pokes out of the hallway wall face beside the frame
	lbox("Link_Vestibule_East", vx1, vx1 + T, fy, ctop, 0.06, cz0, WALL, Enum.Material.SmoothPlastic, cor)
	lbox("Link_Vestibule_West", vx0 - TE, vx0, fy, ctop, 0.06, vz1 + T, WALL, Enum.Material.SmoothPlastic, cor)
	lbox("Link_Vestibule_North", vx0 - TE, vx1 + T, fy, ctop, vz1, vz1 + T, WALL, Enum.Material.SmoothPlastic, cor)
	-- link walls: south side, and north side
	lbox("Link_West_South", vx1 + T, rx0 - T, fy, ctop, cz0 - T, cz0, WALL, Enum.Material.SmoothPlastic, cor)
	lbox("Link_West_North", vx1 + T, rx0 - T, fy, ctop, vz1, vz1 + T, WALL, Enum.Material.SmoothPlastic, cor)
	-- rb5: the passage no longer enters the gym hall. One matte seal on the vestibule's world-east outer face
	-- (inside the gym west wall band, behind the gym's inner face) so the gym side can never show our cream wall.
	do
		local GYMSIDE = Color3.fromRGB(118, 116, 110)
		local sx0 = vx0 - TE - 0.05
		local sealPart = lbox("GymSideSeal_East", sx0, vx0 - TE, fy, ctop + 0.3, 0.3, vz1 + T, GYMSIDE, Enum.Material.SmoothPlastic, cor, true)
		local lo, hi = aabb(sealPart)
		log("link|gym side seal|world X %.2f..%.2f Z %.2f..%.2f|gym inner west edge X %.2f", lo.X, hi.X, lo.Z, hi.Z, CONFIG.GymWestEdgeX)
	end
	-- header over the entry opening on the hallway side is rb13's frame; line the passage sides
	log("link|vestibule world X %.2f..%.2f Z %.2f..%.2f|west link X %.2f..%.2f Z %.2f..%.2f|height %.2f",
		CONFIG.Vestibule.x0, CONFIG.Vestibule.x1, anchor.z, CONFIG.Vestibule.z1,
		CONFIG.RoomWorld.x1, CONFIG.Vestibule.x0, CONFIG.CorridorZ0, CONFIG.Vestibule.z1, ch)
end

---------------------------------------------------------------- rb5: cover the old entry opening (X -19.10) and fill the base trim
if relocated then
	local fixF = Instance.new("Model")
	fixF.Name = "LaundryHallFix"
	fixF.Parent = buildRoot
	local HALLWALL = Color3.fromRGB(228, 224, 214)
	local fT = relocated.floorY
	local function wbox(name, xa, xb, ya, yb, za, zb, color, collide)
		return newPart(name, Vector3.new(xb - xa, yb - ya, zb - za), CFrame.new((xa + xb) / 2, (ya + yb) / 2, (za + zb) / 2),
			color, Enum.Material.SmoothPlastic, fixF, collide)
	end
	-- old rb13 frame spanned X oldX +-(hw + 0.22), Y up to openH + 0.22, Z face-0.12..face. Plug front 0.03 proud of the
	-- old face, 0.3 deep into the opening, 0.1 wider and taller than the frame. Stops short of the fire cabinet (X -21.45).
	local ox0 = math.max(relocated.oldX - hw - 0.32, -21.40)
	local ox1 = relocated.oldX + hw + 0.32
	local plug = wbox("HallPlug_OldLaundryEntry", ox0, ox1, fT, fT + openH + 0.32, relocated.oldFace - 0.03, relocated.oldFace + 0.3, HALLWALL, true)
	wbox("HallPlug_OldLaundryEntry_Base", ox0, ox1, fT, fT + 0.34, relocated.oldFace - 0.07, relocated.oldFace - 0.03, BASE, false)
	-- base trim on the grey wall between the new frame and rb13's Base_North start (X -23.3)
	local bx0 = relocated.newX + hw + 0.25
	if -23.3 - bx0 > 0.05 then
		wbox("HallBase_NewEntry_E", bx0, -23.3, fT, fT + 0.34, relocated.newFace - 0.04, relocated.newFace, BASE, false)
	end
	local lo, hi = aabb(plug)
	log("RELOCATE|old opening plug X %.2f..%.2f Y %.2f..%.2f Z %.2f..%.2f|collide true|base trim filled", lo.X, hi.X, lo.Y, hi.Y, lo.Z, hi.Z)
end

---------------------------------------------------------------- rb5: clear Terrain inside the room + passage air volume (never below the floor top)
do
	local okT, errT = pcall(function()
		local terr = workspace.Terrain
		local function clearAir(label, wx0, wx1, wz0, wz1)
			local y0w, y1w = anchor.floorY + fy + 0.1, anchor.floorY + ceilY
			local region = Region3.new(Vector3.new(math.min(wx0, wx1), y0w, math.min(wz0, wz1)), Vector3.new(math.max(wx0, wx1), y1w, math.max(wz0, wz1))):ExpandToGrid(4)
			local mats, occ = terr:ReadVoxels(region, 4)
			local filled = 0
			for x = 1, occ.Size.X do for y = 1, occ.Size.Y do for z = 1, occ.Size.Z do
				if occ[x][y][z] > 0 and mats[x][y][z] ~= Enum.Material.Air then filled += 1 end
			end end end
			if filled > 0 then
				terr:FillBlock(CFrame.new((wx0 + wx1) / 2, (y0w + y1w) / 2, (wz0 + wz1) / 2), Vector3.new(math.abs(wx1 - wx0), y1w - y0w, math.abs(wz1 - wz0)), Enum.Material.Air)
			end
			log("TERRAIN|%s|voxels with terrain above the floor %d|%s", label, filled, filled > 0 and "cleared to Air" or "none")
		end
		local RW = CONFIG.RoomWorld
		clearAir("room", RW.x0, RW.x1, RW.z0, RW.z1)
		if beside then clearAir("link", RW.x1, CONFIG.Vestibule.x0, CONFIG.CorridorZ0, CONFIG.Vestibule.z1) end
	end)
	if not okT then log("TERRAIN|ERR|%s", tostring(errT)) end
end


---------------------------------------------------------------- props
local props = Instance.new("Model")
props.Name = "LaundryProps"
props.Parent = buildRoot

-- rb6: the folding counter used to stand on the room's east wall at Z rz0+1..rz0+6, right inside the passage opening
-- (Z cz0..vz1), a 2.55-stud-deep, 2.9-high solid box in the way of anyone entering. Now on the west wall, past the hamper.
do
	local z0, z1 = rz0 + 7.8, rz0 + 12.8
	local x0, x1 = rx1 - 2.6, rx1 - 0.05
	lbox("Counter_Top", x0, x1, fy + 2.9, fy + 3.05, z0, z1, STEEL, Enum.Material.Metal, props)
	lbox("Counter_Body", x0 + 0.1, x1 - 0.1, fy + 0.3, fy + 2.9, z0 + 0.1, z1 - 0.1, WHITE, Enum.Material.SmoothPlastic, props)
	lbox("Counter_Shelf", x0 + 0.1, x1 - 0.05, fy + 1.4, fy + 1.5, z0 + 0.1, z1 - 0.1, STEEL, Enum.Material.Metal, props, false)
	-- folded towels
	lbox("TowelStack_A", x0 + 0.4, x0 + 1.8, fy + 3.05, fy + 3.6, z0 + 0.5, z0 + 1.9, WHITE, Enum.Material.Fabric, props, false)
	lbox("TowelStack_B", x0 + 0.4, x0 + 1.8, fy + 3.05, fy + 3.45, z0 + 2.6, z0 + 4.0, Color3.fromRGB(120, 130, 150), Enum.Material.Fabric, props, false)
	-- detergent jugs on the shelf
	for i = 0, 2 do
		lbox("DetergentJug_" .. (i + 1), x0 + 0.5, x0 + 1.3, fy + 1.5, fy + 2.5, z0 + 0.4 + i * 1.5, z0 + 1.2 + i * 1.5,
			i == 1 and ORANGE or BLUE, Enum.Material.SmoothPlastic, props, false)
	end
end

-- wire laundry cart on the right wall near the front
do
	local cx, cz = rx1 - 1.6, rz0 + 2.6
	local cart = Instance.new("Model")
	cart.Name = "LaundryCart"
	cart.Parent = props
	lbox("Cart_Floor", cx - 1.3, cx + 1.3, fy + 0.7, fy + 0.8, cz - 1.9, cz + 1.9, STEEL, Enum.Material.Metal, cart)
	for _, sx in ipairs({ -1.3, 1.3 }) do
		for zz = -1.9, 1.91, 0.38 do
			lbox("Cart_Bar", cx + sx - 0.03, cx + sx + 0.03, fy + 0.8, fy + 2.9, cz + zz - 0.03, cz + zz + 0.03, STEEL, Enum.Material.Metal, cart, false)
		end
		lbox("Cart_Rail", cx + sx - 0.05, cx + sx + 0.05, fy + 2.85, fy + 2.95, cz - 1.95, cz + 1.95, STEEL, Enum.Material.Metal, cart, false)
	end
	for _, sz in ipairs({ -1.9, 1.9 }) do
		for xx = -1.3, 1.31, 0.37 do
			-- skip the end bars at the corners (xx = -1.3 and 1.29): the side loops already put a corner bar there
			if math.abs(xx) < 1.25 then
				lbox("Cart_Bar", cx + xx - 0.03, cx + xx + 0.03, fy + 0.8, fy + 2.9, cz + sz - 0.03, cz + sz + 0.03, STEEL, Enum.Material.Metal, cart, false)
			end
		end
	end
	for _, sx in ipairs({ -1.1, 1.1 }) do
		for _, sz in ipairs({ -1.7, 1.7 }) do
			local wheel = newPart("Cart_Wheel", Vector3.new(0.18, 0.6, 0.6), LF(cx + sx, fy + 0.3, cz + sz) * CFrame.Angles(0, math.rad(90), 0), DARKSTEEL, Enum.Material.Rubber, cart, false)
			wheel.Shape = Enum.PartType.Cylinder
		end
	end
	lbox("Cart_Laundry", cx - 1.1, cx + 1.1, fy + 0.8, fy + 2.2, cz - 1.7, cz + 1.7, Color3.fromRGB(200, 200, 205), Enum.Material.Fabric, cart, false)
end

-- hamper near the right wall further in
lbox("LaundryHamper", rx1 - 2.2, rx1 - 0.2, fy + 0.03, fy + 2.3, rz0 + 5.6, rz0 + 7.4, Color3.fromRGB(225, 222, 210), Enum.Material.Plastic, props)

---------------------------------------------------------------- giant enterable machines
local machines = {}
local MW, MH, MD = CONFIG.MachineWidth, CONFIG.MachineHeight, CONFIG.MachineDepth
local Rin = CONFIG.DrumInnerRadius
local drumFloorTop = fy + CONFIG.DrumFloorAboveRoom
local drumCY = drumFloorTop + Rin -- drum axis height (local)

-- Wire a machine's porthole hatch (live instances only). The closed pose is whatever the hatch parts' CFrames are right
-- now (the Studio-adjusted pose when the room was adopted); the hinge comes from the hatch's HingeFromGlass attribute.
local function wireHatch(m, kind)
	local hatch = m and m:FindFirstChild(kind .. "Hatch")
	local glass = hatch and hatch:FindFirstChild(kind .. "_HatchGlass")
	local pa = m and m:FindFirstChild(kind .. "HatchPromptAnchor", true)
	if not (hatch and glass and pa) then
		log("HATCH|%s|WIRE-SKIP|hatch %s glass %s prompt anchor %s", kind, tostring(hatch ~= nil), tostring(glass ~= nil), tostring(pa ~= nil))
		return { open = false }
	end
	local prompt = pa:FindFirstChildOfClass("ProximityPrompt")
	if not prompt then
		prompt = Instance.new("ProximityPrompt")
		prompt.Name = kind .. "HatchPrompt"
		prompt.ObjectText = "Giant " .. kind
		prompt.KeyboardKeyCode = Enum.KeyCode.E
		prompt.MaxActivationDistance = 9
		prompt.HoldDuration = 0
		prompt.RequiresLineOfSight = false
		prompt.Parent = pa
	end
	prompt.ActionText = "Open " .. kind
	local rel = hatch:GetAttribute("HingeFromGlass")
	if typeof(rel) ~= "CFrame" then
		rel = CFrame.Angles(0, math.rad(-90), 0) * CFrame.new(-(CONFIG.DrumInnerRadius + 0.3), 0, 0)
	end
	local hinge = glass.CFrame * rel
	local offsets = {}
	for _, p in ipairs(hatch:GetDescendants()) do
		if p:IsA("BasePart") then offsets[p] = hinge:ToObjectSpace(p.CFrame) end
	end
	local angle = m:FindFirstChild(kind .. "HatchAngle")
	if not (angle and angle:IsA("NumberValue")) then
		angle = Instance.new("NumberValue")
		angle.Name = kind .. "HatchAngle"
		angle.Parent = m
	end
	angle.Value = 0
	local state = { open = false }
	angle.Changed:Connect(function(v)
		-- rotate about the hinge's vertical axis
		local h = hinge * CFrame.Angles(0, math.rad(v), 0)
		for p, off in pairs(offsets) do
			if p.Parent then p.CFrame = h * off end
		end
	end)
	prompt.Triggered:Connect(function()
		state.open = not state.open
		prompt.ActionText = (state.open and "Close " or "Open ") .. kind
		TweenService:Create(angle, TweenInfo.new(CONFIG.SwingTime, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ Value = state.open and CONFIG.HatchOpenAngle or 0 }):Play()
		log("HATCH|%s|%s", kind, state.open and "open" or "closed")
	end)
	log("HATCH|%s|wired|closed pose = current CFrames (%d parts)|hinge %s", kind, (function() local n = 0 for _ in pairs(offsets) do n += 1 end return n end)(), v3(hinge.Position))
	return state
end

-- Build one machine. kind = "Washer" or "Dryer". cx = local X centre. Front faces local -Z.
local function buildMachine(kind, cx)
	local m = Instance.new("Model")
	m.Name = "Giant" .. kind
	m.Parent = buildRoot
	local zF = zBack - 0.9 - MD -- front face
	local zB = zBack - 0.9 -- back face
	local x0, x1 = cx - MW / 2, cx + MW / 2
	local body = kind == "Washer" and WHITE or Color3.fromRGB(214, 214, 210)
	local y0 = fy + 0.35 -- cabinet bottom on plinth

	-- concrete plinth / feet
	-- rb6: the plinth was one solid slab under the whole machine, sticking 0.2 in front of the front face and 0.32 above the
	-- floor across the drum mouth. Split into two feet; the mouth (cx +- Rin) is open down to the room floor.
	lbox(kind .. "_PlinthL", x0 - 0.2, cx - Rin - 0.02, fy + 0.03, y0, zF - 0.2, zB + 0.1, CONCRETE, Enum.Material.Concrete, m)
	lbox(kind .. "_PlinthR", cx + Rin + 0.02, x1 + 0.2, fy + 0.03, y0, zF - 0.2, zB + 0.1, CONCRETE, Enum.Material.Concrete, m)

	-- cabinet: side, top, back panels, and a front face made of 4 pieces around the round opening
	lbox(kind .. "_SideL", x0, x0 + 0.25, y0, fy + MH, zF, zB, body, Enum.Material.Metal, m)
	lbox(kind .. "_SideR", x1 - 0.25, x1, y0, fy + MH, zF, zB, body, Enum.Material.Metal, m)
	lbox(kind .. "_Top", x0, x1, fy + MH - 0.25, fy + MH, zF, zB, body, Enum.Material.Metal, m)
	lbox(kind .. "_Back", x0, x1, y0, fy + MH, zB - 0.25, zB, body, Enum.Material.Metal, m)
	-- no full-depth _Bottom slab: it sat above the drum floor plate and turned the drum entrance into a ledge (rb3)
	lbox(kind .. "_BottomL", x0, cx - Rin, y0, y0 + 0.2, zF, zB, body, Enum.Material.Metal, m)
	lbox(kind .. "_BottomR", cx + Rin, x1, y0, y0 + 0.2, zF, zB, body, Enum.Material.Metal, m)

	local openR = Rin + 0.05
	local fz0, fz1 = zF, zF + 0.25
	-- front face pieces around the opening square, plus ring segments to round it
	lbox(kind .. "_FrontBottom", x0, x1, y0, drumCY - openR, fz0, fz1, body, Enum.Material.Metal, m)
	lbox(kind .. "_FrontTop", x0, x1, drumCY + openR, fy + MH, fz0, fz1, body, Enum.Material.Metal, m)
	lbox(kind .. "_FrontLeft", x0, cx - openR, drumCY - openR, drumCY + openR, fz0, fz1, body, Enum.Material.Metal, m)
	lbox(kind .. "_FrontRight", cx + openR, x1, drumCY - openR, drumCY + openR, fz0, fz1, body, Enum.Material.Metal, m)
	-- corner fillers (the square corners outside the circle), 8 small blocks
	local c = openR * 0.3
	for _, sx in ipairs({ -1, 1 }) do
		for _, sy in ipairs({ -1, 1 }) do
			local ax0 = sx < 0 and cx - openR or cx + openR - c
			local ay0 = sy < 0 and drumCY - openR or drumCY + openR - c
			lbox(kind .. "_FrontCorner", ax0, ax0 + c, ay0, ay0 + c, fz0, fz1, body, Enum.Material.Metal, m)
		end
	end

	-- hollow drum: ring of segments from just behind the front face, depth DrumDepth
	local dz0 = fz1 + 0.05
	local dz1 = dz0 + CONFIG.DrumDepth
	local N = CONFIG.DrumSegments
	local thick = 0.3
	local rm = Rin + thick / 2
	local segLen = 2 * math.pi * rm / N * 1.08
	for i = 0, N - 1 do
		local a = (i + 0.5) / N * 2 * math.pi
		local px, py = math.cos(a) * rm, math.sin(a) * rm
		local seg = newPart(kind .. "_DrumSeg_" .. (i + 1), Vector3.new(thick, segLen, dz1 - dz0),
			LF(cx + px, drumCY + py, (dz0 + dz1) / 2) * CFrame.Angles(0, 0, a), DRUM, Enum.Material.Metal, m)
		seg.Reflectance = 0.05
	end
	-- drum floor plate (flat walking surface at the bottom of the drum) + threshold ramp-free lip
	lbox(kind .. "_DrumFloor", cx - Rin * 0.92, cx + Rin * 0.92, drumFloorTop - 0.2, drumFloorTop, fz0 - 0.05, dz1, DRUM, Enum.Material.DiamondPlate, m)
	-- rear drum wall
	local rear = newPart(kind .. "_DrumRear", Vector3.new(0.25, (Rin + thick) * 2, (Rin + thick) * 2),
		LF(cx, drumCY, dz1 + 0.12) * CFrame.Angles(0, math.rad(90), 0), DARKSTEEL, Enum.Material.Metal, m)
	rear.Shape = Enum.PartType.Cylinder
	-- tumbling baffles (3), low so they don't block walking: small ridges on the drum wall
	for k = 0, 2 do
		local a = math.rad(90 + 120 * k)
		local px, py = math.cos(a) * (Rin - 0.18), math.sin(a) * (Rin - 0.18)
		newPart(kind .. "_Baffle_" .. (k + 1), Vector3.new(0.36, 0.32, CONFIG.DrumDepth - 0.6),
			LF(cx + px, drumCY + py, (dz0 + dz1) / 2) * CFrame.Angles(0, 0, a), STEEL, Enum.Material.Metal, m, false)
	end

	-- front bezel collar: ring segments framing the opening
	local bezR = Rin + 0.28
	local bN = 16
	for i = 0, bN - 1 do
		local a = (i + 0.5) / bN * 2 * math.pi
		local px, py = math.cos(a) * bezR, math.sin(a) * bezR
		newPart(kind .. "_Bezel_" .. (i + 1), Vector3.new(0.42, 2 * math.pi * bezR / bN * 1.1, 0.18),
			LF(cx + px, drumCY + py, fz0 - 0.09) * CFrame.Angles(0, 0, a), STEEL, Enum.Material.Metal, m, false)
	end

	-- hinged circular porthole hatch
	local hatch = Instance.new("Model")
	hatch.Name = kind .. "Hatch"
	hatch.Parent = m
	local hz = fz0 - 0.32
	local glassR = Rin - 0.05
	local glass = newPart(kind .. "_HatchGlass", Vector3.new(0.12, glassR * 2, glassR * 2),
		LF(cx, drumCY, hz) * CFrame.Angles(0, math.rad(90), 0), GLASS, Enum.Material.Glass, hatch)
	glass.Transparency = 0.65
	glass.Reflectance = 0.1
	local hN = 16
	local hR = Rin + 0.12
	for i = 0, hN - 1 do
		local a = (i + 0.5) / hN * 2 * math.pi
		local px, py = math.cos(a) * hR, math.sin(a) * hR
		newPart(kind .. "_HatchRing_" .. (i + 1), Vector3.new(0.36, 2 * math.pi * hR / hN * 1.1, 0.22),
			LF(cx + px, drumCY + py, hz) * CFrame.Angles(0, 0, a), STEEL, Enum.Material.Metal, hatch)
	end
	lbox(kind .. "_HatchHandle", cx + Rin - 0.1, cx + Rin + 0.25, drumCY - 0.5, drumCY + 0.5, hz - 0.3, hz - 0.1, DARKSTEEL, Enum.Material.Metal, hatch, false)

	-- hinge on the local -X edge of the hatch; opens outward toward the room (-Z), swinging to local -X.
	-- Stored relative to the hatch glass so wireHatch() can rebuild it from wherever the machine sits in Studio.
	local hinge = LF(cx - Rin - 0.3, drumCY, hz)
	hatch:SetAttribute("HingeFromGlass", glass.CFrame:ToObjectSpace(hinge))
	local angle = Instance.new("NumberValue")
	angle.Name = kind .. "HatchAngle"
	angle.Parent = m
	local promptAnchor = newPart(kind .. "HatchPromptAnchor", Vector3.new(0.3, 0.3, 0.3), LF(cx, drumCY, hz), WHITE, nil, m, false)
	promptAnchor.Transparency = 1
	promptAnchor.CanQuery = false
	promptAnchor.CanTouch = false
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = kind .. "HatchPrompt"
	prompt.ActionText = "Open " .. kind
	prompt.ObjectText = "Giant " .. kind
	prompt.KeyboardKeyCode = Enum.KeyCode.E
	prompt.MaxActivationDistance = 9
	prompt.HoldDuration = 0
	prompt.RequiresLineOfSight = false
	prompt.Parent = promptAnchor
	local state = { open = false }

	-- control panel band across the top front: dials + buttons (plain parts, no GUI)
	local panelY0 = drumCY + openR + 0.45
	lbox(kind .. "_Panel", x0 + 0.3, x1 - 0.3, panelY0, fy + MH - 0.35, fz0 - 0.08, fz0, DARKSTEEL, Enum.Material.Metal, m, false)
	for i = 0, 3 do
		local bx = x0 + 1.0 + i * 0.7
		local b = newPart(kind .. "_Button_" .. (i + 1), Vector3.new(0.08, 0.32, 0.32), LF(bx, (panelY0 + fy + MH - 0.35) / 2, fz0 - 0.12) * CFrame.Angles(0, math.rad(90), 0),
			i == 3 and RED or STEEL, Enum.Material.SmoothPlastic, m, false)
		b.Shape = Enum.PartType.Cylinder
	end
	local dial = newPart(kind .. "_Dial", Vector3.new(0.12, 0.8, 0.8), LF(x1 - 1.2, (panelY0 + fy + MH - 0.35) / 2, fz0 - 0.14) * CFrame.Angles(0, math.rad(90), 0), WHITE, Enum.Material.SmoothPlastic, m, false)
	dial.Shape = Enum.PartType.Cylinder

	if kind == "Washer" then
		-- soap dispenser drawer on the upper left front
		lbox("Washer_SoapDrawer", x0 + 0.35, x0 + 1.9, drumCY + 0.6, drumCY + 1.5, fz0 - 0.18, fz0, STEEL, Enum.Material.Metal, m, false)
		lbox("Washer_SoapHandle", x0 + 0.9, x0 + 1.35, drumCY + 0.95, drumCY + 1.1, fz0 - 0.28, fz0 - 0.18, DARKSTEEL, Enum.Material.Metal, m, false)
		-- water hoses at the back going up to the supply pipes
		for i, hx in ipairs({ -0.6, 0.6 }) do
			lbox("Washer_Hose_" .. i, cx + hx - 0.12, cx + hx + 0.12, fy + MH - 1.2, ceilY - 0.9, zB, zB + 0.24, i == 1 and Color3.fromRGB(150, 70, 60) or PIPE, Enum.Material.Rubber, m, false)
		end
	else
		-- lint trap slot below the opening, exhaust duct from the back up to the ceiling duct
		lbox("Dryer_LintTrap", cx - 1.0, cx + 1.0, y0 + 0.15, y0 + 0.55, fz0 - 0.06, fz0, STEEL, Enum.Material.Metal, m, false)
		lbox("Dryer_ExhaustDuct", cx - 0.6, cx + 0.6, fy + MH - 1.0, ceilY - 0.5, zB, zB + 0.9, STEEL, Enum.Material.Metal, m, false)
		lbox("Dryer_ExhaustRise", cx - 0.6, cx + 0.6, ceilY - 1.6, ceilY - 0.5, math.min(zB + 0.3, zBack - 1.39), math.max(zB + 0.3, zBack - 1.39), STEEL, Enum.Material.Metal, m, false)
	end

	-- rb6: ground on the plinth feet only (any detail hanging lower would otherwise lift the whole machine)
	do
		local lowest = math.huge
		for _, d in ipairs(m:GetDescendants()) do
			if d:IsA("BasePart") and string.find(d.Name, "_Plinth", 1, true) then lowest = math.min(lowest, (aabb(d)).Y) end
		end
		if lowest < math.huge and math.abs(lowest - floorTop) > 0.001 then
			m:PivotTo(m:GetPivot() + Vector3.new(0, floorTop - lowest, 0))
		end
		log("machine|%s|grounded on plinth feet, feet bottom %.3f -> floorTop %.3f", kind, lowest, floorTop)
	end
	machines[kind] = { model = m, cx = cx, zF = fz0, zDrumBack = dz1, hatch = hatch, state = state }
	log("machine|%s|local centre X %.2f|front Z %.2f|drum Z %.2f..%.2f|drum floor top local %.2f|axis Y local %.2f",
		kind, cx, fz0, dz0, dz1, drumFloorTop, drumCY)
	return m
end

local gap = 0.6
local washerCX = rcx - (MW + gap) / 2
local dryerCX = rcx + (MW + gap) / 2
buildMachine("Washer", washerCX)
buildMachine("Dryer", dryerCX)

---------------------------------------------------------------- BAKED: adopt the Studio copy (layout numbers from the scratch build)
local function counterpart(inst)
	-- same name path under root as inst has under buildRoot
	if not adopted then return inst end
	local names = {}
	local a = inst
	while a and a ~= buildRoot do
		table.insert(names, 1, a.Name)
		a = a.Parent
	end
	if a ~= buildRoot then return nil end
	local node = root
	for _, n in ipairs(names) do
		node = node and node:FindFirstChild(n)
	end
	return node
end
if adopted then
	local mapped = {}
	for _, fp in ipairs(floorParts) do
		local q = counterpart(fp)
		if q and q:IsA("BasePart") then table.insert(mapped, q) end
	end
	floorParts = mapped
	for _, kind in ipairs({ "Washer", "Dryer" }) do
		local mm = machines[kind]
		local m = mm and counterpart(mm.model)
		mm.model, mm.hatch = m, m and m:FindFirstChild(kind .. "Hatch")
		local pa = m and m:FindFirstChild(kind .. "HatchPromptAnchor", true)
		local rear = m and m:FindFirstChild(kind .. "_DrumRear", true)
		if pa then
			local l = toLocal(pa.Position)
			mm.cx, mm.zF = l.X, l.Z + 0.32
		end
		if rear then mm.zDrumBack = toLocal(rear.Position).Z - 0.12 end
	end
	local n = 0
	for _, d in ipairs(root:GetDescendants()) do
		if d:IsA("BasePart") then n += 1 end
	end
	log("BAKED|adopted existing Workspace.RacLaundry (parts=%d)|Studio CFrames/Sizes kept; procedural build skipped (scratch layout only)", n)
end
if not SIM then
	for _, kind in ipairs({ "Washer", "Dryer" }) do
		local mm = machines[kind]
		if mm then mm.state = wireHatch(mm.model, kind) end
	end
end

---------------------------------------------------------------- entry (LaundryEntry) hinge + prompt
local entryLeafParts = {}
for _, d in ipairs(entryParts) do
	if d:IsA("BasePart") and (d.Name == "LaundryEntryLeaf" or d.Name == "LaundryEntryKickPlate" or d.Name == "LaundryEntryLever") then
		table.insert(entryLeafParts, d)
	end
end
local existingPrompt = nil
for _, d in ipairs(entryParts) do
	if d:IsA("ProximityPrompt") then existingPrompt = d end
	for _, x in ipairs(d:GetDescendants()) do
		if x:IsA("ProximityPrompt") then existingPrompt = x end
	end
end
if SIM then
	-- bake tool: the entry prompt anchors are runtime-only (they hinge RacFloor1's runtime LaundryEntry leaf)
elseif #entryLeafParts > 0 and not existingPrompt then
	for _, nm in ipairs({ "LaundryEntryAngle", "LaundryEntryPromptAnchor", "LaundryEntryPromptAnchorInside" }) do
		local stale = root:FindFirstChild(nm)
		if stale then stale:Destroy() end
	end
	local llo, lhi = aabb(leaf or entryLeafParts[1])
	local lc = toLocal((llo + lhi) / 2)
	-- hinge edge in local X
	local hingeLocalX = CONFIG.EntryHingeSide * hw
	local hinge = LF(hingeLocalX, lc.Y, lc.Z)
	local offsets = {}
	for _, p in ipairs(entryLeafParts) do
		offsets[p] = hinge:ToObjectSpace(p.CFrame)
		p.Anchored = true
	end
	local angle = Instance.new("NumberValue")
	angle.Name = "LaundryEntryAngle"
	angle.Parent = root
	angle.Changed:Connect(function(v)
		local h = hinge * CFrame.Angles(0, math.rad(v), 0)
		for p, off in pairs(offsets) do
			if p.Parent then p.CFrame = h * off end
		end
	end)
	local st = { open = CONFIG.EntryStartOpen }
	local pa = newPart("LaundryEntryPromptAnchor", Vector3.new(0.3, 0.3, 0.3), LF(0, fy + 3.4, -0.4), WHITE, nil, root, false)
	pa.Transparency = 1
	pa.CanQuery = false
	pa.CanTouch = false
	local pr = Instance.new("ProximityPrompt")
	pr.Name = "LaundryEntryPrompt"
	pr.ActionText = st.open and "Close" or "Open"
	pr.ObjectText = "Laundry Room"
	pr.MaxActivationDistance = 8
	pr.RequiresLineOfSight = false
	pr.Parent = pa
	-- a second anchor on the room side so it can be closed from inside
	local pb = newPart("LaundryEntryPromptAnchorInside", Vector3.new(0.3, 0.3, 0.3), LF(0, fy + 3.4, beside and 1.2 or (zFront + 0.6)), WHITE, nil, root, false)
	pb.Transparency = 1
	pb.CanQuery = false
	pb.CanTouch = false
	local pr2 = pr:Clone()
	pr2.Parent = pb
	local function toggle()
		st.open = not st.open
		local txt = st.open and "Close" or "Open"
		pr.ActionText = txt
		pr2.ActionText = txt
		-- swing into the room (+local Z): sign depends on hinge side
		local target = st.open and (CONFIG.EntryHingeSide * CONFIG.EntryOpenAngle) or 0 -- +Y rotation moves the -X-hinged leaf toward +local Z (into the room)
		TweenService:Create(angle, TweenInfo.new(CONFIG.SwingTime, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Value = target }):Play()
		log("ENTRY|%s", st.open and "open" or "closed")
	end
	pr.Triggered:Connect(toggle)
	pr2.Triggered:Connect(toggle)
	if st.open then angle.Value = CONFIG.EntryHingeSide * CONFIG.EntryOpenAngle end
	-- the decorative leaf has no collision in rb13; keep it that way so it never blocks the passage
	log("ENTRY|hinged %d leaf part(s)|hinge local X %.2f|prompt added (leaf collide=%s)", #entryLeafParts, hingeLocalX, tostring(leaf and leaf.CanCollide))
elseif existingPrompt then
	log("ENTRY|already has prompt %s, left alone", existingPrompt:GetFullName())
else
	log("ENTRY|FAIL|no RacFloor1 LaundryEntryLeaf found (mode %s); no hinge added", anchor.mode)
end

-- PathfindingModifier PassThrough markers on the walkable openings (non-colliding, invisible)
local function passMarker(name, x0, x1, z0, z1)
	local p = lbox(name, x0, x1, fy + 0.05, fy + 5, z0, z1, WHITE, nil, buildRoot, false)
	p.Transparency = 1
	p.CanQuery = false
	p.CanTouch = false
	local mod = Instance.new("PathfindingModifier")
	mod.PassThrough = true
	mod.Parent = p
end
passMarker("LaundryPassageMarker", -hw + 0.1, hw - 0.1, -0.3, beside and lz(CONFIG.Vestibule.z1) or (zFront + 0.3))
-- NPC exclusion: Dan / Interns treat label "RacStairsNoAccess" as impassable (PathUtil DEFAULT_COSTS = math.huge).
-- Non-colliding and invisible, so players walk through freely.
local npcBlocks = {}
local function npcBlock(name, x0, x1, z0, z1)
	local p = lbox(name, x0, x1, fy + 0.05, fy + 6, z0, z1, WHITE, nil, buildRoot, false)
	p.Transparency = 1
	p.CanQuery = false
	p.CanTouch = false
	local mod = Instance.new("PathfindingModifier")
	mod.Label = CONFIG.NpcBlockLabel
	mod.PassThrough = false
	mod.Parent = p
	table.insert(npcBlocks, { mod = mod, host = p })
end
if beside then
	npcBlock("LaundryNpcBlock_Link", lx(CONFIG.Vestibule.x0), rx0, lz(CONFIG.CorridorZ0), lz(CONFIG.Vestibule.z1))
	npcBlock("LaundryNpcBlock_Room", rx0, rx1, rz0, rz1)
end

if adopted then
	local mappedBlocks = {}
	for _, b in ipairs(npcBlocks) do
		local host = counterpart(b.host)
		local mod = host and host:FindFirstChildOfClass("PathfindingModifier")
		if host and mod then table.insert(mappedBlocks, { mod = mod, host = host }) end
	end
	npcBlocks = mappedBlocks
	buildRoot:Destroy()
	buildRoot = root
end

---------------------------------------------------------------- rb6: walkthrough sweep + GetPartBoundsInBox check
-- Clears every collidable foreign block Part that still crosses the walking volumes (entry, vestibule, link, room doorway)
-- and reports, with GetPartBoundsInBox, anything collidable left in those volumes and in the washer/dryer approach + drums.
local walkVolumes = {}
if beside then
	local topW = floorTop + math.min(openH, CONFIG.CorridorHeight)
	local RW = CONFIG.RoomWorld
	local faceZ = anchor.z + 0.05
	walkVolumes = {
		{ "entry", anchor.x - hw + 0.05, anchor.x + hw - 0.05, anchor.z - 0.6, faceZ + 0.6, floorTop + 0.1, floorTop + openH - 0.05 },
		{ "vestibule", CONFIG.Vestibule.x0 + 0.05, CONFIG.Vestibule.x1 - 0.05, faceZ + 0.6, CONFIG.Vestibule.z1 - 0.05, floorTop + 0.1, topW - 0.1 },
		{ "link", RW.x1 - T, CONFIG.Vestibule.x0 + 0.05, CONFIG.CorridorZ0 + 0.05, CONFIG.Vestibule.z1 - 0.05, floorTop + 0.1, topW - 0.1 },
		{ "room doorway", RW.x1 - 3.0, RW.x1 + T + 0.05, CONFIG.CorridorZ0 + 0.05, CONFIG.Vestibule.z1 - 0.05, floorTop + 0.1, topW - 0.1 },
	}
	for _, kind in ipairs({ "Washer", "Dryer" }) do
		local mm = machines[kind]
		if mm then
			local wx = anchor.x - mm.cx
			local zf = anchor.z + mm.zF
			local zb = anchor.z + mm.zDrumBack
			local Rin = CONFIG.DrumInnerRadius
			table.insert(walkVolumes, { kind .. " approach", wx - Rin + 0.1, wx + Rin - 0.1, zf - 3.0, zf + 0.02, floorTop + 0.1, floorTop + 5.0 })
			table.insert(walkVolumes, { kind .. " drum mouth", wx - Rin + 0.1, wx + Rin - 0.1, zf - 0.02, zf + 0.35, floorTop + 0.1, floorTop + 4.6 })
			table.insert(walkVolumes, { kind .. " drum inside", wx - Rin + 0.15, wx + Rin - 0.15, zf + 0.35, zb - 0.05, floorTop + CONFIG.DrumFloorAboveRoom + 0.06, floorTop + 4.6 })
		end
	end
end

local function isHatchPart(p)
	local a = p.Parent
	while a and a ~= workspace do
		if string.find(a.Name, "Hatch", 1, true) then return true end
		a = a.Parent
	end
	return false
end
local function inLobby(lo, hi)
	return lo.X < -6.57 and hi.X > -12.85 and lo.Z < 33 and hi.Z > 28
end

-- sweep: foreign plain block Parts (collidable) crossing a walking volume get split around it; small non-blocks parked
if beside and CONFIG.ClearEntryPassage then
	local okS, errS = pcall(function()
		local folder = root:FindFirstChild("LaundryWallPieces")
		if not folder then
			folder = Instance.new("Folder")
			folder.Name = "LaundryWallPieces"
			folder.Parent = root
		end
		local idx = 1000
		local function mk(src, cf, size)
			idx += 1
			local q = src:Clone()
			q:ClearAllChildren()
			q.Name = "LaundryWallPiece_" .. idx
			q.Size = size
			q.CFrame = cf
			q.Anchored = true
			q.Parent = folder
			return q
		end
		-- split axis-aligned block p so nothing of it remains inside world box c; returns replacement pieces
		local function subtract(p, c0, c1)
			local lo, hi = aabb(p)
			local k0 = Vector3.new(math.max(c0.X, lo.X), math.max(c0.Y, lo.Y), math.max(c0.Z, lo.Z))
			local k1 = Vector3.new(math.min(c1.X, hi.X), math.min(c1.Y, hi.Y), math.min(c1.Z, hi.Z))
			if k1.X - k0.X < 0.01 or k1.Y - k0.Y < 0.01 or k1.Z - k0.Z < 0.01 then return nil end
			local boxes = {
				{ Vector3.new(lo.X, lo.Y, lo.Z), Vector3.new(k0.X, hi.Y, hi.Z) },
				{ Vector3.new(k1.X, lo.Y, lo.Z), Vector3.new(hi.X, hi.Y, hi.Z) },
				{ Vector3.new(k0.X, lo.Y, lo.Z), Vector3.new(k1.X, k0.Y, hi.Z) },
				{ Vector3.new(k0.X, k1.Y, lo.Z), Vector3.new(k1.X, hi.Y, hi.Z) },
				{ Vector3.new(k0.X, k0.Y, lo.Z), Vector3.new(k1.X, k1.Y, k0.Z) },
				{ Vector3.new(k0.X, k0.Y, k1.Z), Vector3.new(k1.X, k1.Y, hi.Z) },
			}
			local out = {}
			for _, b in ipairs(boxes) do
				local sz = b[2] - b[1]
				if sz.X >= 0.03 and sz.Y >= 0.03 and sz.Z >= 0.03 then
					table.insert(out, mk(p, p.CFrame.Rotation + (b[1] + b[2]) / 2, sz))
				end
			end
			return out
		end
		local function axisAligned(p)
			local cf = p.CFrame
			local function ax(v) return math.abs(v.X) > 0.999 or math.abs(v.Y) > 0.999 or math.abs(v.Z) > 0.999 end
			return ax(cf.RightVector) and ax(cf.UpVector) and ax(cf.LookVector)
		end
		for _, v in ipairs(walkVolumes) do
			if string.find(v[1], "drum", 1, true) or string.find(v[1], "approach", 1, true) then continue end
			local c0, c1 = Vector3.new(v[2], v[6], v[4]), Vector3.new(v[3], v[7], v[5])
			local op = OverlapParams.new()
			op.FilterType = Enum.RaycastFilterType.Exclude
			op.FilterDescendantsInstances = { root }
			op.RespectCanCollide = true
			local hits = workspace:GetPartBoundsInBox(CFrame.new((c0 + c1) / 2), c1 - c0, op)
			for _, p in ipairs(hits) do
				if not p.Parent or p:IsDescendantOf(root) or isHelper(p) or not p.CanCollide then continue end
				if string.sub(p.Name, 1, 12) == "LaundryEntry" or p:IsA("Terrain") then continue end
				local lo, hi = aabb(p)
				if hi.Y <= floorTop + 0.1 then continue end -- floor slabs
				if lo.Y >= floorTop + math.min(openH, CONFIG.CorridorHeight) - 0.05 then continue end -- ceilings
				if inLobby(lo, hi) then log("SWEEP|skip lobby|%s", p:GetFullName()) continue end
				if p:IsA("Part") and p.Shape == Enum.PartType.Block and axisAligned(p) then
					local pieces = { p }
					local changed = false
					-- subtract this volume and every other passage volume (a piece may cross several)
					for _, w in ipairs(walkVolumes) do
						if not (string.find(w[1], "drum", 1, true) or string.find(w[1], "approach", 1, true)) then
							local w0, w1 = Vector3.new(w[2], w[6], w[4]), Vector3.new(w[3], w[7], w[5])
							local nextP = {}
							for _, q in ipairs(pieces) do
								local res = subtract(q, w0, w1)
								if res then
									changed = true
									if q ~= p then q:Destroy() end
									for _, r in ipairs(res) do table.insert(nextP, r) end
								else
									table.insert(nextP, q)
								end
							end
							pieces = nextP
						end
					end
					if changed then
						log("SWEEP|%s|split %s|AABB X %.2f..%.2f Y %.2f..%.2f Z %.2f..%.2f|pieces %d|original parked",
							v[1], p:GetFullName(), lo.X, hi.X, lo.Y, hi.Y, lo.Z, hi.Z, #pieces)
						park(p, "walkthrough sweep: split around " .. v[1])
					end
				elseif (hi.X - lo.X) < 6 and (hi.Z - lo.Z) < 6 and (hi.Y - lo.Y) < 9 then
					log("SWEEP|%s|parked small %s %s|AABB X %.2f..%.2f Y %.2f..%.2f Z %.2f..%.2f", v[1], p.ClassName, p:GetFullName(), lo.X, hi.X, lo.Y, hi.Y, lo.Z, hi.Z)
					park(p, "walkthrough sweep: small blocker in " .. v[1])
				else
					log("SWEEP|%s|LEFT large %s %s|AABB X %.2f..%.2f Y %.2f..%.2f Z %.2f..%.2f", v[1], p.ClassName, p:GetFullName(), lo.X, hi.X, lo.Y, hi.Y, lo.Z, hi.Z)
				end
			end
		end
	end)
	if not okS then log("SWEEP|ERR|%s", tostring(errS)) end
end

log("built|parts %d|displaced %d|%s", #root:GetDescendants(), displacedCount, adopted and "adopted Studio copy" or "procedural fallback")
if SIM then return end -- bake tool stops here

---------------------------------------------------------------- self-tests
if CONFIG.RunSelfTests then
	task.delay(CONFIG.SelfTestDelay, function()
		local ok, err = pcall(function()
			local clientCut = {}
			local specF = game:GetService("ReplicatedStorage"):FindFirstChild("RacLaundryMeshCut")
			if specF then
				for _, ov in ipairs(specF:GetChildren()) do
					if ov:IsA("ObjectValue") and ov.Value then clientCut[ov.Value] = true end
				end
			end
			-- rb5 FLOOR test: every floor slab exists, collides, is opaque, top flush at the measured floor; downward rays on a
			-- 1-stud grid over the room, link and vestibule must land on one of our slabs at the floor top.
			do
				local bad = {}
				for _, fp in ipairs(floorParts) do
					local lo, hi = aabb(fp)
					if not fp.Parent then table.insert(bad, fp.Name .. " missing") end
					if not fp.CanCollide then table.insert(bad, fp.Name .. " CanCollide=false") end
					if fp.Transparency > 0 then table.insert(bad, fp.Name .. " transparent") end
					if math.abs(hi.Y - (anchor.floorY + fy + 0.03)) > 0.02 then table.insert(bad, ("%s top %.3f"):format(fp.Name, hi.Y)) end
					log("FLOOR|part|%s|X %.2f..%.2f Y %.2f..%.2f Z %.2f..%.2f|collide %s|%s", fp.Name, lo.X, hi.X, lo.Y, hi.Y, lo.Z, hi.Z,
						tostring(fp.CanCollide), fp.Material.Name)
				end
				local isFloor = {}
				for _, fp in ipairs(floorParts) do isFloor[fp] = true end
				-- Include only our floor slabs: a miss means a gap/void in the floor (machines standing on it are ignored)
				local rp = RaycastParams.new()
				rp.FilterType = Enum.RaycastFilterType.Include
				rp.FilterDescendantsInstances = floorParts
				rp.RespectCanCollide = true
				local areas = { { "room", CONFIG.RoomWorld.x0, CONFIG.RoomWorld.x1, CONFIG.RoomWorld.z0, CONFIG.RoomWorld.z1 } }
				if beside then
					table.insert(areas, { "link", CONFIG.RoomWorld.x1 - T, CONFIG.Vestibule.x0, CONFIG.CorridorZ0, CONFIG.Vestibule.z1 })
					table.insert(areas, { "vestibule", CONFIG.Vestibule.x0, CONFIG.Vestibule.x1, anchor.z + 0.1, CONFIG.Vestibule.z1 })
				end
				local topW = anchor.floorY + fy + 0.03
				local rays, okN, miss = 0, 0, {}
				for _, ar in ipairs(areas) do
					for x = ar[2] + 0.25, ar[3] - 0.25, 1.0 do
						for z = ar[4] + 0.25, ar[5] - 0.25, 1.0 do
							rays += 1
							local h = workspace:Raycast(Vector3.new(x, topW + 0.6, z), Vector3.new(0, -3, 0), rp)
							if h and isFloor[h.Instance] and math.abs(h.Position.Y - topW) < 0.05 then
								okN += 1
							elseif #miss < 12 then
								table.insert(miss, ("%s %.1f,%.1f -> %s"):format(ar[1], x, z, h and ("%s@%.2f"):format(h.Instance:GetFullName(), h.Position.Y) or "void"))
							end
						end
					end
				end
				if #bad == 0 and okN == rays then
					log("FLOOR|PASS|slabs %d|rays %d/%d land on the floor top Y %.3f", #floorParts, okN, rays, topW)
				else
					log("FLOOR|FAIL|slabs %d|rays %d/%d|%s|%s", #floorParts, okN, rays, table.concat(bad, ", "), table.concat(miss, "; "))
				end
			end

			local scanAll = {}
			for i, p in ipairs(allParts()) do
				if i % 2000 == 0 then task.wait() end
				-- Terrain's box spans the whole world; client-cut meshes are cut on each client, never on the server
				if not p:IsA("Terrain") and not clientCut[p] then table.insert(scanAll, p) end
			end
			log("CLEARANCE|note|%d RAC_Tour mesh(es) are cut on each client by RacLaundryMeshCut and are skipped here", (function()
				local n = 0
				for _ in pairs(clientCut) do n += 1 end
				return n
			end)())
			local scan = scanAll
			local eye = CONFIG.EyeHeight

			-- sightline: walk along the segment in 0.2 stud steps, test every part's OBB (CanQuery ignored, own parts included)
			local function sightline(label, a, b, ignore)
				-- only parts whose world box touches the segment's box (fast; no world-wide scan per step)
				local s0 = a:Min(b) - Vector3.new(0.1, 0.1, 0.1)
				local s1 = a:Max(b) + Vector3.new(0.1, 0.1, 0.1)
				scan = {}
				for i, p in ipairs(scanAll) do
					if i % 2000 == 0 then task.wait() end
					local lo, hi = aabb(p)
					if lo.X < s1.X and hi.X > s0.X and lo.Y < s1.Y and hi.Y > s0.Y and lo.Z < s1.Z and hi.Z > s0.Z then table.insert(scan, p) end
				end
				local len = (b - a).Magnitude
				local steps = math.max(1, math.ceil(len / 0.2))
				local blockers = {}
				local seen = {}
				for i = 0, steps do
					local pt = a:Lerp(b, i / steps)
					for idx, p in ipairs(scan) do
						if idx % 400 == 0 then task.wait() end
						if not seen[p] and p.Parent and not isHelper(p) and p.Transparency < 0.95 and not (ignore and ignore(p)) then
							if pointInPart(p, pt, 0.02) then
								seen[p] = true
								table.insert(blockers, p:GetFullName())
							end
						end
					end
				end
				-- collision check too (invisible colliders)
				local coll = {}
				local seenC = {}
				for i = 0, steps do
					local pt = a:Lerp(b, i / steps)
					for idx, p in ipairs(scan) do
						if idx % 400 == 0 then task.wait() end
						if not seenC[p] and p.Parent and p.CanCollide and not isHelper(p) and not (ignore and ignore(p)) then
							if pointInPart(p, pt, 0.02) then
								seenC[p] = true
								table.insert(coll, p:GetFullName())
							end
						end
					end
				end
				if #blockers == 0 and #coll == 0 then
					log("CLEARANCE|PASS|%s|%s -> %s", label, v3(a), v3(b))
				else
					log("CLEARANCE|FAIL|%s|visual blockers: %s|colliders: %s", label,
						#blockers > 0 and table.concat(blockers, ", ") or "none",
						#coll > 0 and table.concat(coll, ", ") or "none")
				end
			end

			local isEntryLeaf = function(p) return string.sub(p.Name, 1, 12) == "LaundryEntry" and p.Name ~= "LaundryEntryPromptAnchor" end
			local roomMidZ = (rz0 + machines.Washer.zF) / 2
			-- through the entry at eye height and at knee height (leaf ignored: it is opened by the prompt)
			local entryEndZ = beside and (lz(CONFIG.Vestibule.z1) - 0.4) or (zFront + 2.5)
			for _, ex in ipairs({ -0.6, 0, 0.6 }) do
				sightline(("entry x%.1f eye"):format(ex), L(ex * hw, fy + eye, -3), L(ex * hw, fy + eye, entryEndZ), isEntryLeaf)
			end
			sightline("entry knee", L(0, fy + 1.2, -3), L(0, fy + 1.2, entryEndZ), isEntryLeaf)
			if beside then
				-- L path: vestibule -> west along the link -> into the room
				local linkMidZ = (lz(CONFIG.CorridorZ0) + lz(CONFIG.Vestibule.z1)) / 2
				sightline("link west", L(0, fy + eye, linkMidZ), L(rx0 + 2.0, fy + eye, linkMidZ))
				sightline("link into room", L(rx0 + 2.0, fy + eye, linkMidZ), L(rcx, fy + eye, roomMidZ))
			end
			-- into each drum: from room middle, through the hatch plane, to the drum rear. Report hatch state.
			for _, kind in ipairs({ "Washer", "Dryer" }) do
				local mm = machines[kind]
				local hatchOpen = mm.state.open
				local drumEye = math.max(fy + 3.0, drumFloorTop + 3.0)
				sightline(("%s drum (hatch %s)"):format(kind, hatchOpen and "open" or "closed"),
					L(mm.cx, fy + eye, roomMidZ), L(mm.cx, drumEye, mm.zDrumBack - 1.0),
					hatchOpen and function(p) return p:IsDescendantOf(mm.hatch) end or nil)
				sightline(("%s drum floor step"):format(kind), L(mm.cx, drumFloorTop + 0.6, mm.zF - 1.5), L(mm.cx, drumFloorTop + 0.6, mm.zF + 1.5),
					hatchOpen and function(p) return p:IsDescendantOf(mm.hatch) end or nil)
			end

			-- pathfinding
			-- player walkability: switch the NPC-only blocks off while testing, then restore them
			for _, b in ipairs(npcBlocks) do b.mod.Parent = nil end
			-- pathfix1: give the navmesh time to rebuild after the NPC-block modifiers are unparented
			task.wait(3)
			local function pathTest(label, a, b, radius, expectedNoPath)
				radius = radius or 1.4
				local path = PathfindingService:CreatePath({ AgentRadius = radius, AgentHeight = 5, AgentCanJump = false })
				local okc, e = pcall(function() path:ComputeAsync(a, b) end)
				if not okc then log("PATH|ERROR|%s|%s", label, tostring(e)) return end
				local wps = path:GetWaypoints()
				local status = tostring(path.Status)
				if expectedNoPath and path.Status ~= Enum.PathStatus.Success then
					status = status .. "|EXPECTED (" .. expectedNoPath .. ")"
				end
				log("PATH|%s|%s|%s -> %s|waypoints %d", label, status, v3(a), v3(b), #wps)
			end
			local function drumExpected(kind)
				local mm = machines[kind]
				return (mm and mm.state and not mm.state.open) and "hatch closed" or nil
			end
			local outside = L(0, fy + 3, -4)
			local centre = L(beside and rcx or 0, fy + 3, roomMidZ)
			pathTest("outside->room|r1.4 (original)", outside, centre, 1.4)
			-- pathfix1: narrower agents show whether the 3.15-stud link / room doorway is too tight for r1.4
			pathTest("outside->room|r1.2 (probe)", outside, centre, 1.2)
			pathTest("outside->room|r1.0 (probe)", outside, centre, 1.0)
			if beside then
				pathTest("vestibule->room|r1.4 (probe)", L(0, fy + 3, (lz(CONFIG.CorridorZ0) + lz(CONFIG.Vestibule.z1)) / 2), centre, 1.4)
				pathTest("outside->vestibule", outside, L(0, fy + 3, (lz(CONFIG.CorridorZ0) + lz(CONFIG.Vestibule.z1)) / 2))
			end
			pathTest("room->washer drum", centre, L(machines.Washer.cx, drumFloorTop + 3, (machines.Washer.zF + machines.Washer.zDrumBack) / 2), nil, drumExpected("Washer"))
			pathTest("room->dryer drum", centre, L(machines.Dryer.cx, drumFloorTop + 3, (machines.Dryer.zF + machines.Dryer.zDrumBack) / 2), nil, drumExpected("Dryer"))
			pathTest("outside->washer drum", outside, L(machines.Washer.cx, drumFloorTop + 3, (machines.Washer.zF + machines.Washer.zDrumBack) / 2), nil, drumExpected("Washer"))
			for _, b in ipairs(npcBlocks) do b.mod.Parent = b.host end
			log("PATH|player test done (NPC blocks restored: %d)", #npcBlocks)


			-- rb6 WALKTHROUGH: GetPartBoundsInBox over entry/vestibule/link/room doorway and washer/dryer approach + drums.
			-- Ignored: floors/steps whose top is <= floor + 0.05 (drum floor plate allowed up to floor + 0.5 inside drums),
			-- openable hatch parts, characters, non-collidable parts. Mesh chunks cut on the client are listed separately.
			do
				local okW, errW = pcall(function()
					local step = 0.2
					for _, v in ipairs(walkVolumes) do
						local c0, c1 = Vector3.new(v[2], v[6], v[4]), Vector3.new(v[3], v[7], v[5])
						local insideDrum = string.find(v[1], "drum inside", 1, true) ~= nil
						local drumFloorTopW = floorTop + CONFIG.DrumFloorAboveRoom
						local op = OverlapParams.new()
						op.RespectCanCollide = true
						local cands = {}
						for _, p in ipairs(workspace:GetPartBoundsInBox(CFrame.new((c0 + c1) / 2), c1 - c0, op)) do
							if p.CanCollide and not isHelper(p) and not isHatchPart(p) and not isCharacter(p) then
								table.insert(cands, p)
							end
						end
						local found, foundCut, samples = {}, {}, 0
						local nx = math.max(1, math.ceil((c1.X - c0.X) / step))
						local ny = math.max(1, math.ceil((c1.Y - c0.Y) / step))
						local nz = math.max(1, math.ceil((c1.Z - c0.Z) / step))
						for ix = 0, nx do
							local x = c0.X + (c1.X - c0.X) * ix / nx
							for iy = 0, ny do
								local y = c0.Y + (c1.Y - c0.Y) * iy / ny
								for iz = 0, nz do
									local z = c0.Z + (c1.Z - c0.Z) * iz / nz
									local pt = Vector3.new(x, y, z)
									samples += 1
									if samples % 3000 == 0 then task.wait() end
									for _, p in ipairs(cands) do
										if not found[p] and not foundCut[p] and p.Parent and pointInPart(p, pt, 0.01) then
											-- walking surfaces: anything whose top is <= floor + 0.05, and inside the drum the drum floor plate
											local _, hi = aabb(p)
											local surface = hi.Y <= floorTop + 0.05
											if insideDrum and string.find(p.Name, "_DrumFloor", 1, true) and hi.Y <= drumFloorTopW + 0.05 then surface = true end
											if not surface then
												if clientCut[p] then foundCut[p] = pt else found[p] = pt end
											end
										end
									end
								end
							end
						end
						-- client-cut meshes: the server still holds the uncut mesh, so test the cut boxes instead
						local cutLeft = {}
						for p, pt in pairs(foundCut) do
							local inCut = false
							for _, cb in ipairs(meshCutBoxes or {}) do
								if pt.X > cb[1].X and pt.X < cb[2].X and pt.Y > cb[1].Y and pt.Y < cb[2].Y and pt.Z > cb[1].Z and pt.Z < cb[2].Z then inCut = true end
							end
							if not inCut then table.insert(cutLeft, p:GetFullName() .. " at " .. v3(pt)) end
						end
						local res = {}
						for p, pt in pairs(found) do
							local lo, hi = aabb(p)
							table.insert(res, ("%s|%s|size %.2f,%.2f,%.2f|pos %s|Y %.2f..%.2f|hit at %s"):format(p:GetFullName(), p.ClassName,
								p.Size.X, p.Size.Y, p.Size.Z, v3(p.Position), lo.Y, hi.Y, v3(pt)))
						end
						log("WALK|%s|%s|box X %.2f..%.2f Y %.2f..%.2f Z %.2f..%.2f|candidates %d|collidable blockers %d%s%s", v[1],
							(#res == 0 and #cutLeft == 0) and "PASS" or "FAIL", c0.X, c1.X, c0.Y, c1.Y, c0.Z, c1.Z, #cands, #res,
							#res > 0 and ("|" .. table.concat(res, "; ")) or "",
							#cutLeft > 0 and ("|client-cut mesh outside cut boxes: " .. table.concat(cutLeft, "; ")) or "")
					end
				end)
				if not okW then log("WALK|ERR|%s", tostring(errW)) end
			end

			-- perf pass: disable CanTouch on static laundry parts (no Touched hooks) and CanQuery on non-colliding decor
			local perfTouchOff, perfQueryOff = 0, 0
			for _, d in ipairs(root:GetDescendants()) do
				if d:IsA("BasePart") then
					if d.CanTouch then
						d.CanTouch = false
						perfTouchOff += 1
					end
					if not d.CanCollide and d.CanQuery and not d:FindFirstChildOfClass("ProximityPrompt") then
						d.CanQuery = false
						perfQueryOff += 1
					end
				end
			end
			log("PERF|laundry CanTouch off=%d|deco CanQuery off=%d", perfTouchOff, perfQueryOff)

			-- compliance audit
			local lights, neon, gui, named, partsN = 0, 0, 0, 0, 0
			local fails = {}
			for _, d in ipairs(root:GetDescendants()) do
				if d:IsA("Light") then lights += 1 table.insert(fails, "light " .. d:GetFullName()) end
				if d:IsA("BasePart") then
					partsN += 1
					if d.Material == Enum.Material.Neon then neon += 1 table.insert(fails, "neon " .. d:GetFullName()) end
				end
				if d:IsA("SurfaceGui") or d:IsA("BillboardGui") then
					if d:IsA("BillboardGui") or d.LightInfluence < 1 or d.AlwaysOnTop then
						gui += 1
						table.insert(fails, "gui " .. d:GetFullName())
					end
				end
				if string.find(string.lower(d.Name), "door", 1, true) then named += 1 table.insert(fails, "name " .. d:GetFullName()) end
				if CollectionService:HasTag(d, "JayDoor") then named += 1 table.insert(fails, "JayDoor tag " .. d:GetFullName()) end
			end
			if lights + neon + gui + named == 0 then
				log("AUDIT|PASS|parts %d|lights 0|neon 0|glowing gui 0|names containing forbidden word 0", partsN)
			else
				log("AUDIT|FAIL|lights %d|neon %d|gui %d|names %d|%s", lights, neon, gui, named, table.concat(fails, ", "))
			end
		end)
		if not ok then log("SELFTEST|ERROR|%s", tostring(err)) end
	end)
end
