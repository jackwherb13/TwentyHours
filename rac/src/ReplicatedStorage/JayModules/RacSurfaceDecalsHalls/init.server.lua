-- RacSurfaceDecalsHalls (WOR-25): procedural grime, scuffs and peeling paint on the
-- wall bottoms of the RAC floor 1 hallways and the west stairwell, plus the hall
-- lockers in Linn Gym Hallway 2. Original art: every mark is built from SurfaceGui
-- Frames (no catalog or uploaded images).
-- Placement matches the RacSurfaceDecals method: each mark sits on an invisible
-- carrier 0.02 studs off the wall face. The baked positions below were found by
-- raycasting the RAC_Tour _Collision parts (plus the collidable hall lockers);
-- at runtime each one is re-checked with a RespectCanCollide raycast and snapped
-- to the face it finds, or skipped if that face cannot be confirmed.

local Workspace = game:GetService("Workspace")

local FOLDER_NAME = "RacSurfaceDecalsHalls"
local MAX_COUNT = 60
local THICKNESS = 0.02
local GAP = 0.02
local BOTTOM = 0.04
local PROBE_OFFSET = 0.6
local SNAP_TOLERANCE = 1.6

-- Lobby locker room entrance, plus a 2-stud margin.
local EXCLUSION = { x0 = -12.85 - 2, x1 = -6.57 + 2, z0 = 28 - 2, z1 = 33 + 2 }

-- area, side of hallway the wall is on, hit X, hit Z, width, height, kind, seed
local PLACEMENTS = {
	{ "LeftStair", "S", -45.00, 37.50, 2.80, 1.76, "grime", 884419 },
	{ "LeftStair", "S", -40.50, 37.50, 2.22, 1.76, "grime", 319556 },
	{ "LeftStair", "S", -36.00, 37.50, 3.22, 1.23, "scuff", 999264 },
	{ "LeftStair", "S", -32.50, 37.50, 3.41, 1.22, "peel", 592171 },
	{ "WestStairHall", "S", -22.00, 33.70, 2.70, 1.75, "grime", 575444 },
	{ "WestStairHall", "S", -18.00, 33.70, 2.77, 1.48, "scuff", 109036 },
	{ "WestStairHall", "S", -1.50, 33.70, 2.77, 1.61, "scuff", 648691 },
	{ "WestStairHall", "N", -25.50, 45.82, 2.94, 1.24, "grime", 590430 },
	{ "WestStairHall", "N", -21.00, 45.78, 2.31, 1.58, "grime", 764811 },
	{ "WestStairHall", "N", -16.50, 45.78, 3.60, 1.22, "scuff", 180431 },
	{ "WestStairHall", "N", -7.50, 46.45, 2.88, 1.54, "grime", 456720 },
	{ "WestStairHall", "N", -3.50, 46.45, 3.49, 1.57, "scuff", 685642 },
	{ "NorthHall", "S", 9.00, 33.73, 2.99, 1.30, "grime", 428117 },
	{ "NorthHall", "S", 18.00, 33.73, 2.23, 1.76, "peel", 450055 },
	{ "NorthHall", "S", 36.00, 33.25, 3.30, 1.73, "grime", 792195 },
	{ "NorthHall", "S", 41.00, 33.25, 2.42, 1.75, "grime", 926990 },
	{ "NorthHall", "S", 56.00, 33.18, 3.07, 1.47, "grime", 318530 },
	{ "NorthHall", "S", 60.50, 33.18, 2.78, 1.50, "scuff", 489470 },
	{ "NorthHall", "S", 76.00, 33.13, 3.00, 1.76, "grime", 910295 },
	{ "NorthHall", "S", 101.50, 33.99, 2.48, 1.57, "scuff", 540426 },
	{ "NorthHall", "N", 9.00, 46.45, 3.46, 1.24, "grime", 851222 },
	{ "NorthHall", "N", 20.00, 42.40, 3.64, 1.30, "peel", 334060 },
	{ "NorthHall", "N", 33.00, 42.40, 3.32, 1.29, "scuff", 385765 },
	{ "NorthHall", "N", 38.50, 42.40, 2.40, 1.78, "grime", 622506 },
	{ "NorthHall", "N", 66.00, 50.12, 2.23, 1.63, "grime", 528189 },
	{ "NorthHall", "N", 72.00, 50.12, 3.48, 1.36, "scuff", 752901 },
	{ "NorthHall", "N", 83.00, 50.12, 2.94, 1.37, "grime", 845581 },
	{ "NorthHall", "N", 102.50, 51.97, 2.66, 1.65, "scuff", 150252 },
	{ "NorthHall", "N", 116.00, 52.44, 2.75, 1.49, "grime", 59736 },
	{ "AthRec", "S", -5.00, -12.13, 3.00, 1.38, "scuff", 329198 },
	{ "AthRec", "S", 4.00, -12.13, 2.78, 1.24, "grime", 54650 },
	{ "AthRec", "S", 15.00, -12.13, 3.13, 1.51, "grime", 136242 },
	{ "AthRec", "S", 24.00, -12.13, 3.34, 1.74, "scuff", 329085 },
	{ "AthRec", "S", 49.00, -12.13, 3.65, 1.23, "grime", 892111 },
	{ "AthRec", "S", 59.00, -12.13, 3.58, 1.69, "grime", 33817 },
	{ "AthRec", "S", 72.00, -12.13, 3.40, 1.23, "scuff", 844058 },
	{ "AthRec", "N", -19.00, -3.02, 2.30, 1.25, "scuff", 763001 },
	{ "AthRec", "N", -10.00, -3.02, 2.52, 1.25, "grime", 398955 },
	{ "AthRec", "N", 8.00, -3.09, 3.24, 1.66, "grime", 401066 },
	{ "AthRec", "N", 26.00, -3.08, 3.00, 1.37, "scuff", 926676 },
	{ "AthRec", "N", 36.00, -3.08, 3.77, 1.74, "grime", 414155 },
	{ "AthRec", "N", 57.00, -3.08, 2.57, 1.33, "scuff", 285343 },
	{ "AthRec", "N", 66.00, -3.08, 3.58, 1.42, "grime", 906823 },
	{ "AthRec", "N", 95.00, -3.06, 3.25, 1.21, "peel", 376554 },
	{ "LynnHall2", "W", 101.23, -99.00, 3.59, 1.24, "scuff", 451253 },
	{ "LynnHall2", "W", 101.18, -53.00, 2.40, 1.72, "scuff", 936144 },
	{ "LynnHall2", "W", 101.18, -47.00, 3.20, 1.76, "grime", 982309 },
	{ "LynnHall2", "W", 102.40, -41.50, 2.64, 1.26, "grime", 419103 },
	{ "LynnHall2", "W", 102.40, -36.50, 2.98, 1.46, "scuff", 138432 },
	{ "LynnHall2", "W", 102.40, -31.50, 3.41, 1.54, "peel", 164594 },
	{ "LynnHall2", "W", 101.18, -26.00, 3.01, 1.71, "grime", 277329 },
	{ "LynnHall2", "W", 101.61, -18.00, 3.75, 1.42, "grime", 797101 },
	{ "LynnHall2", "E", 108.82, -90.00, 2.25, 1.54, "peel", 572908 },
	{ "LynnHall2", "E", 108.82, -85.00, 2.90, 1.37, "grime", 912118 },
	{ "LynnHall2", "E", 108.82, -80.00, 3.54, 1.78, "scuff", 615835 },
	{ "LynnHall2", "E", 115.31, -31.00, 3.05, 1.22, "grime", 308126 },
	{ "LynnHall2", "E", 115.31, -28.00, 2.43, 1.55, "scuff", 555447 },
}

-- The table stores the side of the hallway the wall is on; the face looks the opposite way.
local FACING = {
	S = Vector3.new(0, 0, 1),
	N = Vector3.new(0, 0, -1),
	W = Vector3.new(1, 0, 0),
	E = Vector3.new(-1, 0, 0),
}

local GRIME = Color3.fromRGB(38, 34, 30)
local GRIME_LIGHT = Color3.fromRGB(58, 52, 45)
local SCUFF = Color3.fromRGB(30, 28, 26)
local PEEL_UNDER = Color3.fromRGB(92, 84, 72)
local PEEL_EDGE = Color3.fromRGB(46, 40, 34)

local function frame(parent: Instance, x: number, y: number, w: number, h: number, color: Color3, transparency: number, round: boolean?, rotation: number?): Frame
	local f = Instance.new("Frame")
	f.BorderSizePixel = 0
	f.Position = UDim2.fromScale(x, y)
	f.Size = UDim2.fromScale(w, h)
	f.BackgroundColor3 = color
	f.BackgroundTransparency = transparency
	f.Rotation = rotation or 0
	if round then
		local c = Instance.new("UICorner")
		c.CornerRadius = UDim.new(0.5, 0)
		c.Parent = f
	end
	f.Parent = parent
	return f
end

local function gradient(f: Frame, rotation: number, t0: number, t1: number)
	local g = Instance.new("UIGradient")
	g.Rotation = rotation
	g.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, t0),
		NumberSequenceKeypoint.new(1, t1),
	})
	g.Parent = f
end

-- Rising grime: a dark band at the floor line that fades upward, with blotches and drips.
local function paintGrime(gui: SurfaceGui, rng: Random)
	local band = frame(gui, 0, 0.25, 1, 0.75, GRIME, 0.25)
	gradient(band, -90, 0, 1)
	local skirt = frame(gui, 0, 0.86, 1, 0.14, GRIME, 0.1)
	gradient(skirt, -90, 0.2, 0.6)
	for _ = 1, rng:NextInteger(4, 7) do
		local w = rng:NextNumber(0.08, 0.26)
		local h = rng:NextNumber(0.18, 0.45)
		local b = frame(gui, rng:NextNumber(0, 1 - w), 1 - h - rng:NextNumber(0, 0.12), w, h, GRIME_LIGHT, rng:NextNumber(0.35, 0.6), true)
		gradient(b, -90, 0.1, 0.9)
	end
	for _ = 1, rng:NextInteger(2, 4) do
		local w = rng:NextNumber(0.012, 0.03)
		local top = rng:NextNumber(0.05, 0.4)
		local d = frame(gui, rng:NextNumber(0.02, 0.98 - w), top, w, 1 - top, GRIME, rng:NextNumber(0.3, 0.55))
		gradient(d, -90, 1, 0.1)
	end
end

-- Kick scuffs: short, slightly tilted streaks and shoe marks along the lower wall.
local function paintScuff(gui: SurfaceGui, rng: Random)
	local wash = frame(gui, 0, 0.55, 1, 0.45, GRIME, 0.55)
	gradient(wash, -90, 0.1, 1)
	for _ = 1, rng:NextInteger(5, 9) do
		local w = rng:NextNumber(0.06, 0.24)
		local h = rng:NextNumber(0.025, 0.06)
		frame(gui, rng:NextNumber(0, 1 - w), rng:NextNumber(0.35, 0.92), w, h, SCUFF, rng:NextNumber(0.25, 0.5), true, rng:NextNumber(-14, 14))
	end
	for _ = 1, rng:NextInteger(1, 3) do
		local w = rng:NextNumber(0.04, 0.08)
		frame(gui, rng:NextNumber(0, 1 - w), rng:NextNumber(0.5, 0.85), w, rng:NextNumber(0.08, 0.16), SCUFF, rng:NextNumber(0.35, 0.55), true, rng:NextNumber(-30, 30))
	end
end

-- Peeling paint: pale exposed patches with a darker chipped rim, over a light grime wash.
local function paintPeel(gui: SurfaceGui, rng: Random)
	local wash = frame(gui, 0, 0.4, 1, 0.6, GRIME, 0.6)
	gradient(wash, -90, 0.15, 1)
	for _ = 1, rng:NextInteger(3, 5) do
		local w = rng:NextNumber(0.1, 0.24)
		local h = rng:NextNumber(0.2, 0.42)
		local x = rng:NextNumber(0.02, 0.98 - w)
		local y = rng:NextNumber(0.3, 0.95 - h)
		local rot = rng:NextNumber(-12, 12)
		frame(gui, x - 0.012, y - 0.02, w + 0.024, h + 0.04, PEEL_EDGE, 0.45, false, rot)
		frame(gui, x, y, w, h, PEEL_UNDER, rng:NextNumber(0.2, 0.4), false, rot)
		for _ = 1, rng:NextInteger(1, 3) do
			local cw = rng:NextNumber(0.03, 0.07)
			frame(gui, x + rng:NextNumber(-0.03, w), y + h - rng:NextNumber(0, 0.05), cw, rng:NextNumber(0.05, 0.12), PEEL_EDGE, 0.4, false, rng:NextNumber(-40, 40))
		end
	end
end

local function inExclusion(x0: number, x1: number, z0: number, z1: number): boolean
	return x1 >= EXCLUSION.x0 and x0 <= EXCLUSION.x1 and z1 >= EXCLUSION.z0 and z0 <= EXCLUSION.z1
end

local tourPresent = false

local rayParams = RaycastParams.new()
rayParams.RespectCanCollide = true
rayParams.IgnoreWater = true

-- Casts from PROBE_OFFSET studs out in the hallway toward the wall and returns the
-- face point and the face normal (flattened to horizontal). Returns nil when the
-- face is missing, is not a wall, or is too far from the baked spot. A mark that
-- cannot confirm a real wall face is skipped, never placed on its baked spot.
local function resolveFace(hit: Vector3, facing: Vector3): (Vector3?, Vector3?, boolean)
	local origin = hit + facing * PROBE_OFFSET
	local dir = -facing
	local result = Workspace:Raycast(origin, dir * (PROBE_OFFSET + SNAP_TOLERANCE), rayParams)
	if not result then
		return nil, nil, true
	end
	if math.abs(result.Normal.Y) > 0.3 then
		return nil, nil, true
	end
	local flat = Vector3.new(result.Normal.X, 0, result.Normal.Z).Unit
	if flat:Dot(facing) < 0.9 then
		return nil, nil, true
	end
	if (result.Position - hit).Magnitude > SNAP_TOLERANCE + 0.2 then
		return nil, nil, true
	end
	-- Both ends of the mark must sit on the same face (no doorway edges or corners).
	return result.Position, flat, true
end

local function endsOnFace(facePoint: Vector3, normal: Vector3, width: number, height: number): boolean
	local tangent = Vector3.new(-normal.Z, 0, normal.X)
	for _, s in ipairs({ -1, 1 }) do
		for _, y in ipairs({ BOTTOM + 0.1, BOTTOM + height - 0.05 }) do
			local e = facePoint + tangent * (s * (width / 2 + 0.05))
			e = Vector3.new(e.X, y, e.Z)
			local r = Workspace:Raycast(e + normal * 0.3, -normal * 0.6, rayParams)
			if not r then
				return false
			end
			local d = (r.Position - e):Dot(normal)
			if math.abs(d) > 0.08 then
				return false
			end
		end
	end
	return true
end

local function build()
	tourPresent = Workspace:FindFirstChild("RAC_Tour") ~= nil
	local old = Workspace:FindFirstChild(FOLDER_NAME)
	if old then
		old:Destroy()
	end
	local folder = Instance.new("Folder")
	folder.Name = FOLDER_NAME

	local count = 0
	local skipped = 0
	local perArea: { [string]: number } = {}

	for i, p in ipairs(PLACEMENTS) do
		if count >= MAX_COUNT then
			break
		end
		local area, faceName, hx, hz, width, height, kind, seed = p[1], p[2], p[3], p[4], p[5], p[6], p[7], p[8]
		local facing = FACING[faceName]
		if not tourPresent then
			skipped += 1
			continue
		end
		local facePoint, normal = resolveFace(Vector3.new(hx, 1.0, hz), facing)
		if not facePoint or not normal or not endsOnFace(facePoint, normal, width, height) then
			skipped += 1
			continue
		end

		local tangent = Vector3.new(-normal.Z, 0, normal.X)
		local half = tangent * (width / 2)
		local a = facePoint + half
		local b = facePoint - half
		if inExclusion(math.min(a.X, b.X) - 0.05, math.max(a.X, b.X) + 0.05, math.min(a.Z, b.Z) - 0.05, math.max(a.Z, b.Z) + 0.05) then
			skipped += 1
			continue
		end

		count += 1
		local carrier = Instance.new("Part")
		carrier.Name = string.format("HallMark_%s_%02d", area, i)
		carrier.Size = Vector3.new(width, height, THICKNESS)
		local center = facePoint + normal * (GAP + THICKNESS / 2)
		center = Vector3.new(center.X, BOTTOM + height / 2, center.Z)
		-- Front face (-Z) looks along `normal`, into the hallway. Built explicitly
		-- rather than with CFrame.lookAt so the orientation is unambiguous.
		local back = -normal
		local up = Vector3.yAxis
		local right = up:Cross(back)
		carrier.CFrame = CFrame.fromMatrix(center, right, up, back)
		carrier.Transparency = 1
		carrier.Anchored = true
		carrier.CanCollide = false
		carrier.CanQuery = false
		carrier.CanTouch = false
		carrier.CastShadow = false
		carrier:SetAttribute("Area", area)
		carrier:SetAttribute("Kind", kind)

		local gui = Instance.new("SurfaceGui")
		gui.Name = "Mark"
		gui.Face = Enum.NormalId.Front
		gui.LightInfluence = 1
		gui.AlwaysOnTop = false
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = 50
		gui.ClipsDescendants = true
		gui.Parent = carrier

		local rng = Random.new(seed)
		if kind == "scuff" then
			paintScuff(gui, rng)
		elseif kind == "peel" then
			paintPeel(gui, rng)
		else
			paintGrime(gui, rng)
		end

		carrier.Parent = folder
		perArea[area] = (perArea[area] or 0) + 1
	end

	folder.Parent = Workspace
	local areas = {}
	for area, n in pairs(perArea) do
		table.insert(areas, area .. "=" .. n)
	end
	table.sort(areas)
	print(string.format("RACDECALHALLS|built|count=%d|skipped=%d", count, skipped))
	print(string.format("RACDECALHALLS|detail|tour=%s|%s", tostring(tourPresent), table.concat(areas, ",")))
end

local ok, err = pcall(build)
if not ok then
	warn("RACDECALHALLS|error|" .. tostring(err))
end
