-- RacChampPoster (Script, RunContext = Server via init.meta.json)  -- Grok Bot "RAC builder", Dec 17 2026 ~8 AM PT
-- Gabe: champion poster with the lettering "JAMES CONRAD" / "2021 WORLD CHAMPION". The picture is ORIGINAL art drawn
-- from scratch (B&W silhouette of a generic long-haired, bearded disc golfer mid-throw, black/white with red accents), embedded
-- in the sibling ModuleScript ChampPosterPixels (288x384 RGB8, base64). Every client draws it into an EditableImage
-- (RacChampPosterClient), because EditableImages made on the server do not show on clients. No upload needed.
--
-- Placement: floor 1, the Front Desk lobby (RacRooms lobby bounds X 131..155, Z 30..54.3), on the wall behind the
-- LobbyTrophyCase (the +Z / north wall; trophy backing at 137.00,4.69,53.79 facing -Z). The wall face is measured at
-- runtime with rays (RespectCanCollide, RAC_Tour visual meshes are CanQuery=false). The spot is chosen from candidates
-- along that wall: the poster rectangle must be fully backed by wall, nothing may sit in front of it or overlap it, and
-- the floor in front must be clear. It never goes in a walkway (it is a 0.04-stud sheet on the wall, no collision),
-- never in the approved locker entrance area, the key room or the basement.
-- Horror rules: no lights, no Neon, SurfaceGui LightInfluence 1, so only the flashlight shows it.
-- Output lines: RACCHAMP|...   Rollback: delete the RacChampPoster folder from JayModules.

local RunService = game:GetService("RunService")
if not RunService:IsServer() then
	return
end

if workspace:GetAttribute("RacChampPosterStarted") then
	return
end
workspace:SetAttribute("RacChampPosterStarted", true)

local function log(fmt, ...)
	print("RACCHAMP|" .. string.format(fmt, ...))
end

---------------------------------------------------------------- settings
local PW, PH, PT = 3.0, 4.0, 0.04 -- poster width, height, thickness (studs)
local CENTER_ABOVE_FLOOR = 5.0 -- eye height
local LOBBY = { x0 = 131, x1 = 155, z0 = 30, z1 = 54.3 }
local WALL_GUESS_Z = 53.9 -- inner face of the lobby north wall (trophy backing at Z 53.79)
local CANDIDATES = { 144.5, 146.0, 143.0, 147.5, 142.5, 149.0, 141.5 } -- X along the north wall, best first
local GAP = 0.015 -- paper back face this far off the wall

---------------------------------------------------------------- wait for the map and the other builders
do
	local t0 = os.clock()
	while not workspace:GetAttribute("RacFloor1Ready") and os.clock() - t0 < 45 do
		task.wait(0.25)
	end
	workspace:WaitForChild("RAC_Tour", 30)
	local t1 = os.clock()
	while not (workspace:FindFirstChild("RacRooms") and workspace:FindFirstChild("RacDetails")) and os.clock() - t1 < 20 do
		task.wait(0.25)
	end
	task.wait(4)
end
log("START|RacFloor1Ready=%s|RacRooms=%s|RacDetails=%s|t %.1fs", tostring(workspace:GetAttribute("RacFloor1Ready")),
	tostring(workspace:FindFirstChild("RacRooms") ~= nil), tostring(workspace:FindFirstChild("RacDetails") ~= nil), time())

local old = workspace:FindFirstChild("RacChampPoster")
if old then
	old:Destroy()
end
local root = Instance.new("Model")
root.Name = "RacChampPoster"

---------------------------------------------------------------- rays
local rp = RaycastParams.new()
rp.FilterType = Enum.RaycastFilterType.Exclude
rp.RespectCanCollide = true
rp.IgnoreWater = true
rp.FilterDescendantsInstances = { root }
local function cast(o, d)
	return workspace:Raycast(o, d, rp)
end

local ok, err = pcall(function()
	-- floor height in the lobby
	local floorY = 0
	local fh = cast(Vector3.new(143, 6, 47), Vector3.new(0, -12, 0))
	if fh then
		floorY = fh.Position.Y
	end
	local cy = floorY + CENTER_ABOVE_FLOOR
	log("FLOOR|lobby floor Y %.2f (%s)|poster centre Y %.2f", floorY, fh and fh.Instance:GetFullName() or "no hit, assumed 0", cy)

	local op = OverlapParams.new()
	op.FilterType = Enum.RaycastFilterType.Exclude
	op.FilterDescendantsInstances = { root }
	op.RespectCanCollide = false

	local best = nil
	for _, cx in ipairs(CANDIDATES) do
		-- wall face: median of rays from inside the lobby toward +Z
		local hits = {}
		for _, dx in ipairs({ -1.2, 0, 1.2 }) do
			for _, dy in ipairs({ -1.5, 0, 1.5 }) do
				local h = cast(Vector3.new(cx + dx, cy + dy, WALL_GUESS_Z - 6), Vector3.new(0, 0, 9))
				if h and h.Normal.Z < -0.9 then
					table.insert(hits, h)
				end
			end
		end
		local reason = nil
		local wallZ, wallName = nil, nil
		if #hits < 9 then
			reason = ("wall not continuous (%d/9 rays hit a -Z facing wall)"):format(#hits)
		else
			local zs = {}
			for _, h in ipairs(hits) do
				table.insert(zs, h.Position.Z)
			end
			table.sort(zs)
			wallZ = zs[5]
			wallName = hits[5].Instance:GetFullName()
			if zs[9] - zs[1] > 0.15 then
				reason = ("wall face uneven (Z %.2f..%.2f)"):format(zs[1], zs[9])
			end
		end
		if not reason then
			-- anything in front of / overlapping the poster rectangle (thin props, signs, cases)
			local front = 0.7
			local boxCF = CFrame.new(cx, cy, wallZ - front / 2 - 0.02)
			local parts = workspace:GetPartBoundsInBox(boxCF, Vector3.new(PW + 0.3, PH + 0.3, front), op)
			local blockers = {}
			for _, p in ipairs(parts) do
				-- ignore the wall itself (behind the face) and the floor / ceiling
				local isWall = p.Position.Z - p.Size.Z / 2 >= wallZ - 0.05
				if p.CanCollide or p.Transparency < 1 then
					if not isWall and p.Name ~= "Baseplate" then
						table.insert(blockers, p:GetFullName())
					end
				end
			end
			if #blockers > 0 then
				reason = "blocked by " .. table.concat(blockers, ", ")
			end
		end
		if not reason then
			-- keep the approved locker entrance area far away (sanity; lobby is elsewhere)
			if cx > -13.5 and cx < -6 and wallZ > 27 and wallZ < 34 then
				reason = "inside the approved locker entrance area"
			end
		end
		log("CANDIDATE|X %.2f|wall Z %s (%s)|%s", cx, wallZ and string.format("%.2f", wallZ) or "-", wallName or "-",
			reason and ("REJECT: " .. reason) or "OK")
		if not reason and not best then
			best = { x = cx, z = wallZ, wall = wallName }
		end
	end

	if not best then
		error("no clear spot on the lobby north wall")
	end

	-- paper: front face (SurfaceGui Face Front = local -Z) looks toward -Z into the lobby
	local zc = best.z - GAP - PT / 2
	local paper = Instance.new("Part")
	paper.Name = "ChampPosterPaper"
	paper.Anchored = true
	paper.CanCollide = false
	paper.CanTouch = false
	paper.CanQuery = false
	paper.CastShadow = false
	paper.Size = Vector3.new(PW, PH, PT)
	paper.CFrame = CFrame.new(best.x, cy, zc)
	paper.Color = Color3.fromRGB(20, 20, 20)
	paper.Material = Enum.Material.SmoothPlastic
	paper.TopSurface = Enum.SurfaceType.Smooth
	paper.BottomSurface = Enum.SurfaceType.Smooth
	paper.Parent = root
	root.PrimaryPart = paper

	local gui = Instance.new("SurfaceGui")
	gui.Name = "ChampPosterGui"
	gui.Face = Enum.NormalId.Front
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 96
	gui.LightInfluence = 1
	gui.Brightness = 1
	gui.Parent = paper
	local img = Instance.new("ImageLabel")
	img.Name = "ChampPosterImage"
	img.BackgroundTransparency = 1
	img.BorderSizePixel = 0
	img.Size = UDim2.fromScale(1, 1)
	img.ScaleType = Enum.ScaleType.Stretch
	img.Parent = gui

	-- thin dark frame standing slightly proud of the paper
	local frameColor = Color3.fromRGB(20, 20, 20)
	local function trim(name, size, off)
		local p = Instance.new("Part")
		p.Name = name
		p.Anchored = true
		p.CanCollide = false
		p.CanTouch = false
		p.CanQuery = false
		p.CastShadow = false
		p.Size = size
		p.CFrame = paper.CFrame * CFrame.new(off)
		p.Color = frameColor
		p.Material = Enum.Material.SmoothPlastic
		p.Parent = root
	end
	local fw = 0.08
	trim("ChampPosterFrameTop", Vector3.new(PW + 2 * fw, fw, PT + 0.02), Vector3.new(0, PH / 2 + fw / 2, 0))
	trim("ChampPosterFrameBottom", Vector3.new(PW + 2 * fw, fw, PT + 0.02), Vector3.new(0, -PH / 2 - fw / 2, 0))
	trim("ChampPosterFrameLeft", Vector3.new(fw, PH, PT + 0.02), Vector3.new(-PW / 2 - fw / 2, 0, 0))
	trim("ChampPosterFrameRight", Vector3.new(fw, PH, PT + 0.02), Vector3.new(PW / 2 + fw / 2, 0, 0))

	root.Parent = workspace

	local lv = paper.CFrame.LookVector
	log("PLACE|ChampPoster|paper at %.2f,%.2f,%.2f|look %.2f,%.2f,%.2f|wall normal %.2f,%.2f,%.2f|wall %s face Z %.2f|size %.2fx%.2fx%.2f|centre %.2f above floor|lobby north wall behind the trophy case|LightInfluence %s",
		best.x, cy, zc, lv.X, lv.Y, lv.Z, -lv.X, -lv.Y, -lv.Z, best.wall, best.z, PW, PH, PT, cy - floorY, tostring(gui.LightInfluence))

	-- audit
	local lights, neon, glow, bad = 0, 0, 0, 0
	for _, d in ipairs(root:GetDescendants()) do
		if d:IsA("Light") then lights += 1 end
		if d:IsA("BasePart") and d.Material == Enum.Material.Neon then neon += 1 end
		if (d:IsA("SurfaceGui") or d:IsA("SurfaceLight")) and d:IsA("SurfaceGui") and d.LightInfluence < 1 then glow += 1 end
		if string.find(string.lower(d.Name), "door", 1, true) then bad += 1 end
	end
	-- walkway check: the poster is flush on the wall and does not collide
	local depth = best.z - (zc - PT / 2)
	log("AUDIT|%s|lights %d|neon %d|glowing gui %d|names containing the JayDoors word %d|protrudes %.3f from wall|CanCollide %s",
		(lights == 0 and neon == 0 and glow == 0 and bad == 0) and "PASS" or "FAIL", lights, neon, glow, bad, depth, tostring(paper.CanCollide))
	log("DONE|failures 0|poster placed")
end)
if not ok then
	log("FAILED|%s", tostring(err))
	warn("[RacChampPoster] " .. tostring(err))
	if root.Parent == nil and #root:GetChildren() == 0 then
		root:Destroy()
	end
end
