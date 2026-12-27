-- ServerScript: ServerScriptService/JayServer/RacCrateMaze.server.lua
-- RAC Volleyball Gym CRATE OBBY (Gabe 9:49/9:50 PM: crates become a parkour obby, the court stays
-- clear besides the parts you jump on, keep the net and scorer's table, safe at the end of the parkour).
-- Replaces the v1 crate maze. Runtime only, everything under Workspace.RacCrateMaze.
-- 39 labelled crate platforms (37 jumps + drop into the safe pocket), START marker on the floor,
-- crate-wall pocket around Workspace.RacGolfSafe at (35, 0, 129.9) with a one-way exit (steps + high sill).
-- Tuned for JumpPower 50 (apex 6.37), WalkSpeed 16, gravity 196.2: every jump is walk-speed doable.
-- Darkness rules: zero Light, zero Neon, SurfaceGui LightInfluence=1 & AlwaysOnTop=false.
-- Naming rule: never contains 'door' in any instance name. Grab-proof: Anchored, NoGrab=true.

local Workspace = game:GetService("Workspace")
local PathfindingService = game:GetService("PathfindingService")

if Workspace:FindFirstChild("RacCrateMaze") then
	return
end

-- ============================================================================
-- 72 GMU Volleyball Stencil Labels (from /workspace/rac/qa/crate-labels.md)
-- ============================================================================
local CRATE_LABELS = {
	"RAC ATHLETICS · PROPERTY OF GMU", -- 1
	"RETURN TO RAC GYM · DO NOT REMOVE", -- 2
	"RAC EQUIPMENT CHECKOUT · INV 0412", -- 3
	"RAC GYM 2 · STORAGE · THIS SIDE UP", -- 4
	"MASON REC · LINN GYM · PRACTICE NETS", -- 5
	"FORMER PE BLDG · OLD STOCK · HEAVY", -- 6
	"RAC RENOVATION 2009 · SURPLUS GEAR", -- 7
	"4350 BANISTER CREEK CT · FAIRFAX VA", -- 8
	"FAIRFAX, VA 22030 · MASON ATHLETICS", -- 9
	"RAC GYM · 1,550 SEATS · EVENT GEAR", -- 10
	"RAC · 3 GYMNASIUMS · COURT 4 NET", -- 11
	"PATRIOTS VB · GREEN & GOLD · RM 112", -- 12
	"GREEN MACHINE · FAN GEAR · FRAGILE", -- 13
	"MASON GREEN #005239 · PAINT · 4 GAL", -- 14
	"MASON GOLD #FFC733 · COURT TAPE", -- 15
	"GEORGE MASON PATRIOTS · NCAA DIV I", -- 16
	"MASON MVB · EIVA · NET ANTENNAS (2)", -- 17
	"EIVA TOURNEY GEAR 2024 · HANDLE W/ CARE", -- 18
	"EIVA CHAMPIONS 2016 · BANNER CRATE", -- 19
	"EIVA CHAMPIONS 1984 · ARCHIVE", -- 20
	"EIVA CHAMPIONS 1985 · ARCHIVE", -- 21
	"EIVA CHAMPIONS 1988 · ARCHIVE", -- 22
	"NCAA TOURNEY 2016 · TRAVEL TRUNKS", -- 23
	"MVB EST. 1975 · HISTORIC EQUIPMENT", -- 24
	"EIVA TOURNEY 2026 · REC HALL · RETURN", -- 25
	"MVB 2024 · UNDEFEATED AT THE RAC 11-0", -- 26
	"MASON MVB · RAC HOME · DO NOT STACK", -- 27
	"EIVA · MEN'S VOLLEYBALL · EST. 1971", -- 28
	"MVB ROAD TRIP · CALIFORNIA 2024", -- 29
	"MASON WVB · ATLANTIC 10 · BALL CART", -- 30
	"CAA CHAMPIONS 1992 · TROPHY PACKING", -- 31
	"CAA CHAMPIONS 1996 · FIVE IN A ROW", -- 32
	"CAA CHAMPIONS 2002 · VS JMU · ARCHIVE", -- 33
	"CAA CHAMPIONS 2009 · NCAA BOUND", -- 34
	"NCAA TOURNEY 2009 · WVB TRAVEL KIT", -- 35
	"WVB 50 YEARS · 1974–2024 · DISPLAY", -- 36
	"WVB EST. 1974 · ORIGINAL JERSEYS", -- 37
	"A-10 TOURNEY 2026 · CHICAGO · SHIP TO", -- 38
	"A10 TOURNEY · GENTILE ARENA · CRATE 3", -- 39
	"A-10 · MASON WVB · LIBERO JERSEYS", -- 40
	"MASON WVB · A-10 SINCE 2013 · INV 2207", -- 41
	"DC CHALLENGE · WVB · WARM-UP BALLS", -- 42
	"EAGLEBANK ARENA · MVB 2021 · OVERFLOW", -- 43
	"EAGLEBANK ARENA · TRANSFER · FRAGILE", -- 44
	"EX-PATRIOT CENTER · OLD ARENA STOCK", -- 45
	"CENTER COURT DECAL · VINYL · 2025", -- 46
	"RAC COURT FLOORING · SUMMER 2025", -- 47
	"COURT SEALER · THIS SIDE UP", -- 48
	"MASON MVB — NET ANTENNAS (2)", -- 49
	"PATRIOTS VB · FRAGILE · RAC GYM 2", -- 50
	"NET STANDARDS (2) · 2-PERSON LIFT", -- 51
	"NET CABLES & TENSION CRANKS · RM 104", -- 52
	"POST PADS · GREEN · SET OF 2", -- 53
	"REFEREE STAND · PADDED · DO NOT STACK", -- 54
	"BALL CART · 24 BALLS · INV 0731", -- 55
	"MOLTEN NCAA GAME BALLS · CASE OF 12", -- 56
	"MOLTEN V5M5000 · MEN'S MATCH BALLS", -- 57
	"MIKASA V200W · PRACTICE BALLS", -- 58
	"SCORER'S TABLE · SCORE SHEETS · RM 110", -- 59
	"SCOREBOARD PANELS · FRAGILE GLASS", -- 60
	"LIBERO JERSEYS · GOLD · HANDLE W/ CARE", -- 61
	"KNEE PADS · TEAM ISSUE · RM 106", -- 62
	"BALL PUMP & GAUGE · SMALL PARTS", -- 63
	"COURT LINES & BOUNDARY TAPE · ROLL", -- 64
	"BALL BAGS · TEAM ISSUE · INV 0518", -- 65
	"NET HEIGHT GAUGE · INSPECT BEFORE USE", -- 66
	"THIS SIDE UP · KEEP DRY", -- 67
	"DO NOT STACK · CONTENTS FRAGILE", -- 68
	"RM 118 · EQUIPMENT STORAGE", -- 69
	"INV 1984 · DO NOT OPEN", -- 70
	"PROPERTY OF ATHLETICS · ROOM 1206", -- 71
	"SURPLUS · HOLD FOR PICKUP", -- 72
}

-- ============================================================================
-- Deterministic PRNG (fixed seed) and shuffled label deck
-- ============================================================================
local SEED = 20261222
local rngState = SEED
local function nextRand()
	rngState = (rngState * 1664525 + 1013904223) % 4294967296
	return rngState / 4294967296
end
local function randRange(lo, hi)
	return lo + (hi - lo) * nextRand()
end
local function randInt(lo, hi)
	return math.floor(randRange(lo, hi + 0.999999))
end

local labelDeck = {}
for i = 1, #CRATE_LABELS do
	labelDeck[i] = CRATE_LABELS[i]
end
for i = #labelDeck, 2, -1 do
	local j = randInt(1, i)
	labelDeck[i], labelDeck[j] = labelDeck[j], labelDeck[i]
end
local labelCursor = 0
local function nextLabel()
	labelCursor = (labelCursor % #labelDeck) + 1
	return labelDeck[labelCursor]
end

-- ============================================================================
-- Palette (plain weathered wood, aged plywood, canvas tarps; zero Neon)
-- ============================================================================
local WOOD_COLORS = {
	Color3.fromRGB(132, 102, 68),
	Color3.fromRGB(116, 86, 56),
	Color3.fromRGB(98, 74, 49),
	Color3.fromRGB(142, 114, 78),
	Color3.fromRGB(108, 82, 54),
}
local PALLET_COLOR = Color3.fromRGB(88, 66, 44)
local TRIM_COLOR = Color3.fromRGB(72, 54, 36)
local PLANK_COLOR = Color3.fromRGB(124, 96, 62)
local TARP_COLORS = {
	Color3.fromRGB(34, 62, 46),
	Color3.fromRGB(48, 56, 66),
	Color3.fromRGB(58, 56, 50),
	Color3.fromRGB(44, 46, 48),
}
local STENCIL_INK = Color3.fromRGB(26, 24, 20)
local MARK_COLOR = Color3.fromRGB(214, 196, 120)

local FLOOR_BASE_Y = -0.10 -- sunk below RacFloorFix gym floor (~0.0505) & court lines; zero z-fighting
local FLOOR_TOP = 0.05
local WALL_TOP = 8.80 -- pocket walls: above the 6.37 jump apex with margin
local BLOCKER_TOP_Y = 30.00 -- v2: was 15.50; gated pocket, tall invisible blockers (roof underside ~32) -- qa5: above the 15.37 feet apex from P25 (9.0), so the pocket-wall blocker tops cannot be stood on
local SILL_TOP = 7.30 -- exit sill: above the 6.37 apex so nobody climbs in from outside

-- ============================================================================
-- Route: { name, centre X, centre Z, top height above floor, size X, size Z, kind }
-- kind: crate | stack | tower | pallet | plank
-- ============================================================================
-- v2: raised route. P01-P04 ramp; P05 onward tops > 7.5 so nothing after the ramp is reachable from the floor.
-- Platforms with top > 10 are slabs on a thin 1.0 pole so Jay and the audit agents can walk underneath (path=OK).
local ROUTE = {
	{ "P01", 0.0, 64.0, 2.0, 3.5, 3.5, "pallet" },
	{ "P02", 0.0, 70.0, 3.0, 3.2, 3.2, "crate" },
	{ "P03", 3.0, 75.5, 4.2, 3.0, 3.0, "pallet" },
	{ "P04", 7.0, 79.5, 5.6, 3.0, 3.0, "crate" },
	{ "P05", 12.5, 82.0, 7.6, 3.0, 3.0, "stack" },
	{ "P06", 18.0, 81.0, 10.0, 3.0, 3.0, "tower" },
	{ "P07", 23.5, 80.5, 12.4, 3.0, 3.0, "tower" },
	{ "P08", 29.0, 80.5, 14.8, 3.0, 3.0, "tower" },
	{ "P09", 35.0, 80.5, 15.9, 3.0, 3.0, "tower" },
	{ "P10", 41.0, 80.5, 15.3, 3.0, 3.0, "tower" },
	{ "P11", 44.5, 79.0, 15.9, 3.0, 3.0, "tower" },
	{ "P12", 52.0, 79.5, 15.3, 3.0, 3.0, "tower" },
	{ "P13", 57.5, 84.5, 15.7, 3.0, 3.0, "tower" },
	{ "P14", 58.5, 89.5, 15.9, 3.0, 3.0, "tower" },
	{ "P15", 58.5, 97.5, 15.6, 3.0, 3.0, "tower" },
	{ "P16", 57.5, 100.5, 15.9, 3.0, 3.0, "tower" },
	{ "P17", 53.0, 105.5, 15.6, 3.0, 3.0, "tower" },
	{ "P18", 45.0, 108.5, 15.9, 3.0, 3.0, "tower" },
	{ "P19", 41.5, 107.0, 15.3, 3.0, 3.0, "tower" },
	{ "P20", 36.5, 111.5, 16.0, 3.5, 3.5, "tower" },
	-- jumponly: the golf safe steps are gone and the pedestal top is 20.50, so two high slabs inside the pocket
	-- carry the route from P20 to the pedestal. Both tops are 20.50, above the worst-case reach from the entry gap
	-- sill (9.5 + 7.2 + 2.0 step-up + 1.5 margin = 20.2) and from the exit steps.
	{ "P21", 36.5, 119.5, 20.5, 3.0, 3.0, "tower" },
	-- wallalign: platform top is 18.00; P22 moves south and is 2.0 deep so the last jump has a normal gap
	-- bigplat (Gabe, Dec 23 2026 2:01 PM PT): the safe platform is bigger (11.0 wide x 8.5 deep), so P22 moves east
	-- (same size 3.2 x 2.0, top 20.5) to sit beside the platform's east side; last jump gap about 1.5, drop 2.50
	{ "P22", 45.0, 122.0, 20.5, 3.2, 2.0, "tower" },
}
local POLE_ABOVE_TOP = 10.0 -- v2: platforms taller than this become slab + pole
local POLE_W = 1.0
local SLAB_H = 1.0
local GATE_TOP_Y = 30.0 -- v2: invisible pocket blockers rise to 30 (roof underside ~32); apex from P20 (16.0) is 22.37
local GATE_SILL_Y = 9.5 -- v2: entry gap sill; floor apex 6.42 cannot reach it
local GATE_X = { 34.5, 38.5 } -- v2: 4-wide entry gap in the south blocker, centred in front of P20 (X 36.5)
local CHEEK_Z1 = 112.0 -- v2: side cheeks of the entry corridor run from here to the back of the south blocker

local START_POS = { 0.0, 59.5 }

-- Safe pocket (axis-aligned crate walls), safe stays at (35, 0, 129.9)
local POCKET = {
	west = { 27.2, 29.0 },
	east = { 41.0, 42.8 },
	south = { 115.6, 118.2 },
	northEnd = 129.4,
	exitZ = { 118.6, 123.6 },
}

-- ============================================================================
-- Builders
-- ============================================================================
local root = Instance.new("Model")
root.Name = "RacCrateMaze"
root:SetAttribute("NoGrab", true)
root:SetAttribute("Grabbable", false)
root:SetAttribute("RacCrateObby", true)

local function folder(name)
	local f = Instance.new("Folder")
	f.Name = name
	f.Parent = root
	return f
end
local platformsFolder = folder("ObbyPlatforms")
local pocketFolder = folder("SafePocket")
local blockersFolder = folder("PocketBlockers")
local markersFolder = folder("Markers")

local crateCount = 0
local partCount = 0

local function makePart(parent, name, size, cframe, color, material, canCollide, canQuery, castShadow)
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cframe
	p.Color = color
	p.Material = material
	p.Anchored = true
	p.CanCollide = canCollide
	p.CanQuery = (canQuery == nil) and canCollide or canQuery
	p.CanTouch = false
	p.CastShadow = (castShadow == nil) and true or castShadow
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p:SetAttribute("NoGrab", true)
	p:SetAttribute("Grabbable", false)
	p.Parent = parent
	partCount += 1
	return p
end

local function addStencil(part, face, text, transparency)
	local gui = Instance.new("SurfaceGui")
	gui.Name = "Stencil_" .. face.Name
	gui.Face = face
	gui.LightInfluence = 1
	gui.AlwaysOnTop = false
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 36
	gui.Parent = part

	local lbl = Instance.new("TextLabel")
	lbl.Name = "StencilText"
	lbl.Size = UDim2.fromScale(0.86, 0.70)
	lbl.Position = UDim2.fromScale(0.07, 0.15)
	lbl.BackgroundTransparency = 1
	lbl.Text = text
	lbl.TextColor3 = STENCIL_INK
	lbl.TextTransparency = transparency or 0.12
	lbl.Font = Enum.Font.Code
	lbl.TextScaled = true
	lbl.TextWrapped = true
	lbl.Parent = gui
	return lbl
end

local SIDE_FACES = { Enum.NormalId.Front, Enum.NormalId.Back, Enum.NormalId.Left, Enum.NormalId.Right }

-- Flush vertical stack of crates from FLOOR_BASE_Y up to topY. Upper crates are never wider
-- than the lowest one? They are exactly the same footprint, so the sides stay sheer (no ledges to climb).
local function buildStack(parent, name, cx, cz, sx, sz, topY, kind)
	local model = Instance.new("Model")
	model.Name = name
	model:SetAttribute("NoGrab", true)
	model:SetAttribute("Grabbable", false)
	model.Parent = parent

	local y = FLOOR_BASE_Y
	if kind == "pallet" or kind == "plank" then
		local ph = 0.5
		makePart(model, kind == "pallet" and "Pallet" or "PlankBase", Vector3.new(sx, ph, sz),
			CFrame.new(cx, y + ph * 0.5, cz), kind == "pallet" and PALLET_COLOR or PLANK_COLOR,
			Enum.Material.WoodPlanks, true, true, false)
		y += ph
	end

	local baseY = y
	local total = topY - baseY
	local n = 1
	if total > 6.6 then
		n = 3
	elseif total > 3.3 then
		n = 2
	end
	local h = total / n
	local last = nil
	for i = 1, n do
		local gap = (i > 1) and 0.02 or 0
		local bottom = baseY + (i - 1) * h
		local top = (i == n) and topY or (baseY + i * h - 0.02)
		local color = WOOD_COLORS[randInt(1, #WOOD_COLORS)]
		local mat = (nextRand() < 0.6) and Enum.Material.WoodPlanks or Enum.Material.Wood
		local p = makePart(model, (n == 1) and "Crate" or ("Crate" .. i), Vector3.new(sx, top - bottom - gap, sz),
			CFrame.new(cx, (bottom + gap + top) * 0.5, cz), color, mat, true, true, true)
		crateCount += 1
		-- stencil labels: lowest crate gets labels on all four sides, upper crates on two sides
		if i == 1 then
			for _, f in ipairs(SIDE_FACES) do
				addStencil(p, f, nextLabel(), randRange(0.08, 0.3))
			end
		else
			addStencil(p, Enum.NormalId.Front, nextLabel(), randRange(0.08, 0.3))
			addStencil(p, Enum.NormalId.Back, nextLabel(), randRange(0.08, 0.3))
		end
		last = p
	end
	if kind == "plank" and last then
		last.Color = PLANK_COLOR
		last.Material = Enum.Material.WoodPlanks
	end
	return model
end

-- Pocket wall segment: crates along the wall, flush, plus an invisible CanQuery=false blocker on top.
-- v2: high platform = crate slab (SLAB_H thick) on a thin pole. The slab underside is above the
-- 9.0 audit wander agent height, and the pole is narrow, so floor paths stay open under the route.
local function buildPolePlatform(parent, name, cx, cz, sx, sz, topY)
	local model = Instance.new("Model")
	model.Name = name
	model:SetAttribute("NoGrab", true)
	model:SetAttribute("Grabbable", false)
	model.Parent = parent
	local pole = makePart(model, "Pole", Vector3.new(POLE_W, (topY - SLAB_H) - FLOOR_BASE_Y, POLE_W),
		CFrame.new(cx, (FLOOR_BASE_Y + topY - SLAB_H) * 0.5, cz), WOOD_COLORS[3], Enum.Material.Wood, true, true, true)
	local slab = makePart(model, "Crate", Vector3.new(sx, SLAB_H, sz),
		CFrame.new(cx, topY - SLAB_H * 0.5, cz), WOOD_COLORS[randInt(1, #WOOD_COLORS)], Enum.Material.WoodPlanks, true, true, true)
	crateCount += 1
	for _, f in ipairs(SIDE_FACES) do
		addStencil(slab, f, nextLabel(), randRange(0.08, 0.3))
	end
	return model, pole
end

local function invisBlock(name, x1, x2, y1, y2, z1, z2)
	local b = makePart(blockersFolder, name, Vector3.new(x2 - x1, y2 - y1, z2 - z1),
		CFrame.new((x1 + x2) * 0.5, (y1 + y2) * 0.5, (z1 + z2) * 0.5), TRIM_COLOR, Enum.Material.SmoothPlastic, true, false, false)
	b.Transparency = 1
	b:SetAttribute("NoGrab", true)
	b:SetAttribute("Grabbable", false)
	return b
end

local function buildPocketWall(name, x1, x2, z1, z2, topY, blocker)
	local sx, sz = x2 - x1, z2 - z1
	local cx, cz = (x1 + x2) * 0.5, (z1 + z2) * 0.5
	local alongX = sx >= sz
	local len = alongX and sx or sz
	local n = math.max(1, math.ceil(len / 4.2))
	local seg = len / n
	for i = 1, n do
		local a = (alongX and x1 or z1) + (i - 0.5) * seg
		local inset = 0.06
		if alongX then
			buildStack(pocketFolder, name .. "_" .. i, a, cz, seg - inset, sz, topY, "stack")
		else
			buildStack(pocketFolder, name .. "_" .. i, cx, a, sx, seg - inset, topY, "stack")
		end
	end
	if blocker then
		local b = makePart(blockersFolder, "Blocker_" .. name, Vector3.new(sx + 0.2, BLOCKER_TOP_Y - (topY - 0.2), sz + 0.2),
			CFrame.new(cx, (topY - 0.2 + BLOCKER_TOP_Y) * 0.5, cz), TRIM_COLOR, Enum.Material.SmoothPlastic, true, false, false)
		b.Transparency = 1
	end
end

local function buildStartMarker()
	local x, z = START_POS[1], START_POS[2]
	-- flat painted floor plate, top 0.12 (above floor 0.05 and court lines <= 0.116+0.05), non-collidable
	local plate = makePart(markersFolder, "StartMarker", Vector3.new(4.0, 0.04, 2.6),
		CFrame.new(x, 0.10, z), Color3.fromRGB(40, 38, 34), Enum.Material.SmoothPlastic, false, false, false)
	local gui = Instance.new("SurfaceGui")
	gui.Name = "Stencil_Top"
	gui.Face = Enum.NormalId.Top
	gui.LightInfluence = 1
	gui.AlwaysOnTop = false
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 40
	gui.Parent = plate
	local lbl = Instance.new("TextLabel")
	lbl.Name = "StencilText"
	lbl.Size = UDim2.fromScale(0.9, 0.8)
	lbl.Position = UDim2.fromScale(0.05, 0.1)
	lbl.BackgroundTransparency = 1
	lbl.Text = "START"
	lbl.TextColor3 = MARK_COLOR
	lbl.TextTransparency = 0.1
	lbl.Font = Enum.Font.Code
	lbl.TextScaled = true
	lbl.Parent = gui
	-- low crate sign beside the marker (west side), labelled, not part of the route
	local sign = buildStack(markersFolder, "StartSign", x - 3.6, z, 2.6, 2.6, 2.2, "crate")
	return sign
end

-- ============================================================================
-- Jump audit helpers (axis-aligned platforms)
-- ============================================================================
local function edgeGap(a, b)
	local dx = math.max(0, math.abs(a.x - b.x) - (a.sx + b.sx) * 0.5)
	local dz = math.max(0, math.abs(a.z - b.z) - (a.sz + b.sz) * 0.5)
	return math.sqrt(dx * dx + dz * dz)
end

-- Walk-speed design limit from worker 4's table (rise -> max edge gap), linear interpolation.
local LIMITS = { { -4, 7.4 }, { -2, 7.0 }, { 0, 6.5 }, { 1, 6.3 }, { 2, 6.0 }, { 3, 5.6 }, { 4, 5.3 }, { 5, 4.8 } }
local function walkLimit(rise)
	if rise > 5.1 then
		return -1
	end
	if rise <= LIMITS[1][1] then
		return LIMITS[1][2]
	end
	for i = 1, #LIMITS - 1 do
		local a, b = LIMITS[i], LIMITS[i + 1]
		if rise >= a[1] and rise <= b[1] then
			return a[2] + (b[2] - a[2]) * (rise - a[1]) / (b[1] - a[1])
		end
	end
	return LIMITS[#LIMITS][2]
end

-- ============================================================================
-- Build
-- ============================================================================
task.spawn(function()
	local t0 = os.clock()
	while Workspace:GetAttribute("RacFloorFixDone") ~= true and os.clock() - t0 < 8 do
		task.wait(0.25)
	end

	-- 0. Runtime guard: remove legacy RacGymProps clutter if any is still present (expected 0)
	local CLUTTER_REMOVE = {
		BallPile_South = true, MatStack_SouthWest = true, BallRack_SouthMid = true, FallenChair_40 = true,
		TippedBallCart_South = true, MatStack_MidEast = true, GearCrate_Mid = true, TippedBallCart_Mid = true,
		GearCrate_Center = true, MatStack_NorthWest = true, FallenChair_12 = true, GearRack_MidWest = true,
		BallRack_NorthEast = true, GearCrate_North = true,
	}
	local clutterRemoved = 0
	local gymProps = Workspace:FindFirstChild("RacGymProps")
	local vbGym = gymProps and gymProps:FindFirstChild("VolleyballGym")
	if vbGym then
		for _, child in ipairs(vbGym:GetChildren()) do
			if CLUTTER_REMOVE[child.Name] then
				child:Destroy()
				clutterRemoved += 1
			end
		end
	end

	-- 1. Platforms
	local plats = {}
	for i, r in ipairs(ROUTE) do
		if r[4] > POLE_ABOVE_TOP then
			buildPolePlatform(platformsFolder, "Platform_" .. r[1], r[2], r[3], r[5], r[6], r[4])
		else
			buildStack(platformsFolder, "Platform_" .. r[1], r[2], r[3], r[5], r[6], r[4], r[7])
		end
		plats[i] = { name = r[1], x = r[2], z = r[3], top = r[4], sx = r[5], sz = r[6] }
	end
	buildStartMarker()

	-- v2: thin invisible caps on the net posts (tops 8.80) so nobody stands on a post and jumps onto the route
	for _, c in ipairs({ { "NetPostRedCap", 11.2, 11.8 }, { "NetPostGreenCap", 44.2, 44.8 } }) do
		invisBlock(c[1], c[2], c[3], 8.8, 24.0, 90.7, 91.3)
	end

	-- bigplat (Gabe, Dec 23 2026 2:00 PM PT): the crate square at the bottom is gone. Removed the pocket walls
	-- (PocketSouth, PocketWest_South, PocketWest_North, PocketEast, ExitSill), the entry ridge
	-- Blocker_PocketSouth_GapRidge and the pocket-only blockers (Blocker_PocketSouth_West/East,
	-- Blocker_EntryCheek_West/East, Blocker_ExitSill, Blocker_PocketWest_South/North, Blocker_PocketEast).
	-- SafeTopBlocker and the net post caps stay. (nosteps: ExitStep1-4 removed later.)

	-- nosteps (Gabe, Dec 23 2026 2:37 PM PT): "just delete the extra staircase". ExitStep1-4 removed; there are no
	-- steps beside the safe platform. Players jump onto the platform from P22 and fall off it afterwards.

	-- 3b. SafeTopBlocker: invisible cover over the golf safe top (VaultTop X 32.30..37.70, Z 128.00..131.80,
	-- top 7.60; golfplat1 raised the safe: top now 9.26, so v2b bottom is 9.40, Y 9.40..18.00) so nobody can stand on the safe and jump to the north-wall ledge. Its top is out of reach
	-- from the steps. Top Y 14 instead of 17: from the pocket-wall blocker tops (13) a player could
	-- otherwise step up to 17 and from there onto the north wall top (20.66), but 20.66 is above the apex from 14. CanQuery=false, so the safe's ClickDetector rays and
	-- its startup placement queries ignore it; the ProximityPrompts do not use line of sight anyway.
	-- jumponly: safe top is now 28.26; blocker Y 28.60..31.80
	-- wallalign: thin cover over the golf safe top only (safe top 25.76, VaultTop local X +/-2.7, Z +/-1.9 about
	-- SafeRoot 34.999, 129.919, yaw -2.733 deg). Y 25.95..28.45. It is turned with the safe and does not extend
	-- over the platform's standing area in front of the safe or past the ledge front behind it.
	local WALL_CF = CFrame.new(34.99908, 0, 129.91922) * CFrame.Angles(0, math.atan2(-0.04768015444278717, 0.9988626837730408), 0)
	local safeTopBlock = makePart(blockersFolder, "SafeTopBlocker", Vector3.new(5.8, 2.5, 4.0),
		WALL_CF * CFrame.new(0, 27.2, 0), TRIM_COLOR, Enum.Material.SmoothPlastic, true, false, false)
	safeTopBlock.Transparency = 1
	safeTopBlock:SetAttribute("NoGrab", true)
	safeTopBlock:SetAttribute("Grabbable", false)
	-- wallalign: PocketLedgeBlocker, PocketLedgeBlocker_East and PocketLedgeBlocker_OverSafe removed; the side pieces
	-- touched the platform sides. The ledge behind the safe is sealed by the platform/plinth sitting flush on the
	-- ledge front, and the strip between the safe back and the ledge is only ~0.3 deep.

	-- signrm (Dec 23 2026 2:22 PM PT): SafeHintSign removed; the bigger safe platform buried it, and the platform top stays plain.

	-- Grab-proof sweep: every descendant carries NoGrab=true / Grabbable=false
	root:SetAttribute("NoGrab", true)
	root:SetAttribute("Grabbable", false)
	for _, d in ipairs(root:GetDescendants()) do
		if d:IsA("BasePart") or d:IsA("Model") or d:IsA("Folder") then
			d:SetAttribute("NoGrab", true)
			d:SetAttribute("Grabbable", false)
		end
	end

	root.Parent = Workspace

	-- 4. Safe position (read only)
	local safe = Workspace:FindFirstChild("RacGolfSafe") or Workspace:WaitForChild("RacGolfSafe", 6)
	local safePos = Vector3.new(35.0, 0.0, 129.9)
	if safe then
		local sr = safe:FindFirstChild("SafeRoot", true)
		if sr and sr:IsA("BasePart") then
			safePos = sr.Position
		end
	end

	-- 5. Jump / reachability audit
	local start = { name = "START", x = START_POS[1], z = START_POS[2], top = FLOOR_TOP, sx = 0, sz = 0 }
	local jumps, bad, maxRise, maxGap = 0, 0, -math.huge, 0
	local prev = start
	for _, p in ipairs(plats) do
		local gap = edgeGap(prev, p)
		local rise = p.top - prev.top
		jumps += 1
		maxRise = math.max(maxRise, rise)
		maxGap = math.max(maxGap, gap)
		local lim = walkLimit(rise)
		if lim < 0 or gap > lim then
			bad += 1
			warn(string.format("RACLAYOUT|CRATEOBBY_JUMP|%s->%s|gap=%.2f|rise=%+.2f|limit=%.2f|BAD", prev.name, p.name, gap, rise, lim))
		end
		prev = p
	end
	-- bigplat: the pocket and its entry sill are gone, so the old P20 -> entry sill drop check is removed.
	-- P20 -> P21 -> P22 are checked as route jumps above, and P22 -> safe platform is logged below (SAFEJUMP).

	-- shortcut check (v2 rule):
	--   forward skip of 2+ platforms (Pi -> Pj, j >= i+3) reachable at sprint 24: must be 0
	--   forward skip of 1 platform (Pi -> Pi+2) reachable at walk 16: must be <= 6
	--   any platform from P05 on reachable at sprint from the floor or a floor-level platform: must be 0
	-- shortcuts counts violations of those rules.
	local function sprintReach(rise, speed)
		local disc = 50 * 50 - 2 * 196.2 * rise
		if disc < 0 then
			return -1
		end
		return speed * (50 + math.sqrt(disc)) / 196.2
	end
	local shortcuts, skip2, skip1 = 0, 0, 0
	for ia, a in ipairs(plats) do
		for ib = ia + 2, #plats do
			local b = plats[ib]
			local gap = edgeGap(a, b)
			local rise = b.top - a.top
			if ib >= ia + 3 then
				local lim = sprintReach(rise, 24)
				if lim >= 0 and gap <= lim then
					skip2 += 1
					warn(string.format("RACLAYOUT|CRATEOBBY_SHORTCUT|skip2|%s->%s|gap=%.2f|rise=%+.2f", a.name, b.name, gap, rise))
				end
			else
				local lim = sprintReach(rise, 16)
				if lim >= 0 and gap <= lim then
					skip1 += 1
				end
			end
		end
		if ia >= 5 and a.top <= 0.05 + 1.13 + 6.371 then
			shortcuts += 1
			warn("RACLAYOUT|CRATEOBBY_SHORTCUT|floor->" .. a.name)
		end
		if ia <= 4 then
			for ib = 6, #plats do
				local b = plats[ib]
				if not (ia == 4 and ib == 6) then
					local lim = sprintReach(b.top - a.top, 24)
					if lim >= 0 and edgeGap(a, b) <= lim then
						shortcuts += 1
						warn(string.format("RACLAYOUT|CRATEOBBY_SHORTCUT|ramp|%s->%s", a.name, b.name))
					end
				end
			end
		end
	end
	shortcuts += skip2 + math.max(0, skip1 - 6)

	-- nosteps: exit steps removed, so there is no exit-step rise to check; exitMaxStep reports "none".
	-- The exit is now falling off the platform.

	-- zone check: platform tops + arcs inside GymJumpZone (HRP ~3 above feet; tops well under 18)
	local zoneBad = 0
	for _, p in ipairs(plats) do
		if p.x - p.sx / 2 < -23.02 or p.x + p.sx / 2 > 79.97 or p.z - p.sz / 2 < 50.38 or p.z + p.sz / 2 > 129.90 or p.top > 25 then
			zoneBad += 1
		end
	end

	-- 6. Darkness / naming audit
	local lights, neons, badNames, badGuis, notGrabProof = 0, 0, 0, 0, 0
	for _, d in ipairs(root:GetDescendants()) do
		if d:IsA("Light") then lights += 1 end
		if d:IsA("BasePart") and d.Material == Enum.Material.Neon then neons += 1 end
		if string.find(string.lower(d.Name), "door", 1, true) then badNames += 1 end
		if d:IsA("SurfaceGui") and (d.LightInfluence ~= 1 or d.AlwaysOnTop ~= false) then badGuis += 1 end
		if d:IsA("BasePart") and not (d:GetAttribute("NoGrab") == true and d:GetAttribute("Grabbable") == false) then
			notGrabProof += 1
		end
	end
	local parts = 0
	for _, d in ipairs(root:GetDescendants()) do
		if d:IsA("BasePart") then parts += 1 end
	end

	-- 7. Jay pathing across the clear gym floor (chase & wander agent params, no jumping)
	task.wait(1.0)
	local routes = {
		{ name = "SouthToNorth", a = Vector3.new(28.0, 1.5, 58.0), b = Vector3.new(24.0, 1.5, 124.0) }, -- pathfix: end was inside the pocket west wall at X 28
		{ name = "WestToEast", a = Vector3.new(-2.0, 1.5, 92.0), b = Vector3.new(46.0, 1.5, 96.0) }, -- v2: (56,96) is beside the east column platforms; (46,96) is open floor west of the scorer's table -- pathfix: (58,100) sits in a pocket the 2.2-radius wander agent cannot enter
		{ name = "SouthToSafeFront", a = Vector3.new(10.0, 1.5, 60.0), b = Vector3.new(30.0, 1.5, 113.0) }, -- pathfix: (35,112) is inside P25 (X 33..37, Z 111.3..115.1)
	}
	local chaseOk, wanderOk = 0, 0
	local details = {}
	for _, rt in ipairs(routes) do
		local res = {}
		for _, agent in ipairs({ { "chase", 1.2, 6.5 }, { "wander", 2.2, 9.0 } }) do
			local made, path = pcall(function()
				return PathfindingService:CreatePath({
				AgentRadius = agent[2], AgentHeight = agent[3], AgentCanJump = false, AgentCanClimb = false, WaypointSpacing = 2,
			})
			end)
			local ok = made and pcall(function() path:ComputeAsync(rt.a, rt.b) end)
			local st = (made and ok) and path.Status or Enum.PathStatus.NoPath
			if st == Enum.PathStatus.Success then
				if agent[1] == "chase" then chaseOk += 1 else wanderOk += 1 end
			end
			table.insert(res, string.format("%s=%s", agent[1], st.Name))
		end
		table.insert(details, rt.name .. ":" .. table.concat(res, "/"))
	end
	local pathTag = (chaseOk == #routes and wanderOk == #routes) and "OK" or "FAIL"
	-- wallalign: log the final jump from P22 onto the golf safe platform, plus the back-wall alignment
	do
		local p22 = plats[#plats]
		local pedTop = 18.0
		local safe = Workspace:FindFirstChild("RacGolfSafe")
		local plat = safe and safe:FindFirstChild("GolfSafePlatform")
		local S_, C_ = 0.04768015444278717, 0.9988626837730408
		local function dm(x, z)
			return -S_ * x + C_ * z
		end
		local function lx(x, z)
			return C_ * x + S_ * z
		end
		local LEDGE_FRONT_D = 130.3027 -- ledge front plane in front of the back wall (wall inner face 131.0815)
		local g = -1
		local platW, platD, standDepth, platBackD = 0, 0, 0, 0
		if plat and plat:IsA("BasePart") then
			pedTop = plat.Position.Y + plat.Size.Y * 0.5
			-- gap from the P22 footprint to the platform footprint, both measured in the wall frame
			local pc = plat.CFrame
			local frontD, lmin, lmax = math.huge, math.huge, -math.huge
			for _, sx in ipairs({ -1, 1 }) do
				for _, sz in ipairs({ -1, 1 }) do
					local w = pc * Vector3.new(sx * plat.Size.X * 0.5, 0, sz * plat.Size.Z * 0.5)
					frontD = math.min(frontD, dm(w.X, w.Z))
					lmin = math.min(lmin, lx(w.X, w.Z))
					lmax = math.max(lmax, lx(w.X, w.Z))
					platBackD = math.max(platBackD, dm(w.X, w.Z))
			end
		end
			-- bigplat: platform size in the wall frame and standing depth in front of the safe plinth
			platW, platD = lmax - lmin, platBackD - frontD
			local plinthFrontD = nil
			local pl = safe:FindFirstChild("BasePlinth", true)
			if pl and pl:IsA("BasePart") then
				plinthFrontD = math.huge
				for _, sx in ipairs({ -1, 1 }) do
					for _, sz in ipairs({ -1, 1 }) do
						local w = pl.CFrame * Vector3.new(sx * pl.Size.X * 0.5, 0, sz * pl.Size.Z * 0.5)
						plinthFrontD = math.min(plinthFrontD, dm(w.X, w.Z))
					end
				end
			end
			standDepth = (plinthFrontD or (frontD + platD - 4.4)) - frontD
			g = math.huge
			for i = 0, 40 do
				local t = i / 40
				for _, q in ipairs({
					{ p22.x - p22.sx / 2 + p22.sx * t, p22.z - p22.sz / 2 },
					{ p22.x - p22.sx / 2 + p22.sx * t, p22.z + p22.sz / 2 },
					{ p22.x - p22.sx / 2, p22.z - p22.sz / 2 + p22.sz * t },
					{ p22.x + p22.sx / 2, p22.z - p22.sz / 2 + p22.sz * t },
				}) do
					local dd = math.max(0, frontD - dm(q[1], q[2]))
					local l = lx(q[1], q[2])
					local dl = math.max(0, lmin - l, l - lmax)
					g = math.min(g, math.sqrt(dd * dd + dl * dl))
				end
			end
		end
		local steps = safe and safe:FindFirstChild("GolfSafeStep1") ~= nil
		local sr = safe and safe:FindFirstChild("SafeRoot")
		local safeYaw = sr and math.deg(select(2, sr.CFrame:ToOrientation())) or 0
		local backGap = -1
		local plinth = safe and safe:FindFirstChild("BasePlinth", true)
		if plinth and plinth:IsA("BasePart") then
			local backD = -math.huge
			for _, sx in ipairs({ -1, 1 }) do
				for _, sz in ipairs({ -1, 1 }) do
					local w = plinth.CFrame * Vector3.new(sx * plinth.Size.X * 0.5, 0, sz * plinth.Size.Z * 0.5)
					backD = math.max(backD, dm(w.X, w.Z))
				end
			end
			backGap = LEDGE_FRONT_D - backD
		end
		print(string.format(
			"CRATEOBBY|SAFEJUMP|from=%s|gap=%.2f|drop=%+.2f|pedTop=%.2f|golfStepsPresent=%s|wallYaw=%.3f|safeYaw=%.3f|backGap=%.3f|platSize=%.1fx%.1f|standDepth=%.2f",
			p22.name, g, p22.top - pedTop, pedTop, tostring(steps), math.deg(math.atan2(-S_, C_)), safeYaw, backGap, platW, platD, standDepth
		))
	end

	print(string.format(
		"RACLAYOUT|CRATEOBBY|crates=%d|jumps=%d|safe=(%.1f,%.1f,%.1f)|maxRise=%.2f|maxGap=%.2f",
		crateCount, jumps, safePos.X, safePos.Y, safePos.Z, maxRise, maxGap))
	print(string.format(
		"RACLAYOUT|CRATEOBBY_AUDIT|parts=%d|platforms=%d|badJumps=%d|shortcuts=%d|exitMaxStep=%s|zoneBad=%d|clutterRemoved=%d|lights=%d|neon=%d|doorNames=%d|badGuis=%d|notGrabProof=%d|path=%s|%s",
		parts, #plats, bad, shortcuts, "none", zoneBad, clutterRemoved, lights, neons, badNames, badGuis, notGrabProof, pathTag, table.concat(details, ",")))
end)

-- v2: log jump settings when a player stands on the obby START marker (read only; changes nothing).
task.spawn(function()
	local Players = game:GetService("Players")
	local inside = {}
	while true do
		task.wait(0.25)
		for _, plr in ipairs(Players:GetPlayers()) do
			local char = plr.Character
			local hrp = char and char:FindFirstChild("HumanoidRootPart")
			local hum = char and char:FindFirstChildOfClass("Humanoid")
			if hrp and hum and hrp:IsA("BasePart") then
				local p = hrp.Position
				local on = math.abs(p.X - START_POS[1]) <= 2.5 and math.abs(p.Z - START_POS[2]) <= 2.0 and p.Y < 6
				if on and not inside[plr] then
					print(string.format("CRATEOBBY|JUMP|start|%s|UseJumpPower=%s|JumpPower=%.1f|JumpHeight=%.2f|gravity=%.1f",
						plr.Name, tostring(hum.UseJumpPower), hum.JumpPower, hum.JumpHeight, Workspace.Gravity))
				end
				inside[plr] = on or nil
			end
		end
	end
end)
