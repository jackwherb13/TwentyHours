-- Script (RunContext = Server): ReplicatedStorage/JayModules/RacDoorWalkProbe  (v2)
-- Read-only floor-1 doorway walk-test probe. Creates nothing, changes nothing on the map (no Parent,
-- CFrame, CanCollide, door or property writes). Only queries: raycasts, overlap queries, pathfinding.
-- Prints DOORWALK| lines. Runs once: waits for RacFloor1Ready, RacRoomsReady and RacNE2Ready (up to 60 s),
-- then 15 s more.
--
-- v2 fixes: start = player HumanoidRootPart (else 3 above the floor under 135.4, 44.7); targets snapped
-- 3 above their floor and nudged to a free spot within 2 studs; WaypointSpacing 4; SANITY path 10 studs
-- along the hall; on a non-Success path a coarse 1-stud BFS at waist height finds the reachable cell
-- nearest the target and the colliding part nearest it; blockers logged with position and size.
--
--   DOORWALK|<room>|agent=<default|player>|status=<...>|waypoints=<n>|blocker=<full path or none>|start=x,y,z|target=x,y,z|blockerPos=..|blockerSize=..[|bfs=..]

local PathfindingService = game:GetService("PathfindingService")
local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local RunService = game:GetService("RunService")
if not RunService:IsStudio() then return end

local SPAWN_X, SPAWN_Z = 135.4, 44.7
local ABOVE_FLOOR = 3
local WAIST_ABOVE_FLOOR = 2.5
local READY_TIMEOUT = 60
local DELAY_AFTER_READY = 15
local STEP_WAIT = 0.1
local WAYPOINT_SPACING = 4

-- Floor-1 extents for the BFS (same box as the offline audit grid).
local MIN_X, MAX_X = -55, 175
local MIN_Z, MAX_Z = -130, 145
local BFS_CELL = 1
local BFS_MAX_CELLS = 30000
local YIELD_EVERY = 150

-- Points inside each room (X, Z). JayRoom is 2.8 studs north of (124.5, -121.3), which is inside the
-- loot chest; Laundry is moved off the machines.
local TARGETS = {
	{ "WomensRestroomEast", 93, 24 },
	{ "MensRestroomEast", 106, 24 },
	{ "WestRestroomLeft", 66, 29 },
	{ "WestRestroomRight", 71, 29.5 },
	{ "WomensVBLocker", -17, 20 },
	{ "MensVBLocker", -6, 20 },
	{ "WomensVBExtension", -17, 0 },
	{ "MensVBExtension", -5.5, 1 },
	{ "JayRoom", 124.5, -118.5 },
	{ "MainGym", 20, 60 },
	{ "LynnGym", 40, -60 },
	{ "AthleticTraining", -17, -25 },
	{ "HintCloset", 8, -14 },
	{ "BasementStairs", -31, 40 },
	{ "MultiUseRoom", 142, 66 },
	{ "HallCloset1", 92, 0 },
	{ "Laundry", -43, 51 },
}

local function f3(v: Vector3): string
	return string.format("%.1f,%.1f,%.1f", v.X, v.Y, v.Z)
end

-------------------------------------------------------------------- characters / filters
local function characterModels(): { Instance }
	local list: { Instance } = {}
	for _, p in ipairs(Players:GetPlayers()) do
		if p.Character then
			table.insert(list, p.Character)
		end
	end
	for _, d in ipairs(Workspace:GetChildren()) do
		if d:IsA("Model") and d:FindFirstChildOfClass("Humanoid") and not table.find(list, d) then
			table.insert(list, d)
		end
	end
	return list
end

local function overlapParams(): OverlapParams
	local op = OverlapParams.new()
	op.FilterType = Enum.RaycastFilterType.Exclude
	op.FilterDescendantsInstances = characterModels()
	op.RespectCanCollide = true
	return op
end

local function rayParams(): RaycastParams
	local rp = RaycastParams.new()
	rp.FilterType = Enum.RaycastFilterType.Exclude
	rp.FilterDescendantsInstances = characterModels()
	rp.IgnoreWater = true
	rp.RespectCanCollide = true
	return rp
end

local function solidOverlaps(pos: Vector3, radius: number): { BasePart }
	local ok, parts = pcall(function()
		return Workspace:GetPartBoundsInRadius(pos, radius, overlapParams())
	end)
	if ok and parts then
		return parts
	end
	return {}
end

-- Floor hit under (x, z), casting down from fromY. Returns hit Y or nil.
local function floorBelow(x: number, z: number, fromY: number): number?
	local ok, res = pcall(function()
		return Workspace:Raycast(Vector3.new(x, fromY, z), Vector3.new(0, -80, 0), rayParams())
	end)
	if ok and res then
		return res.Position.Y
	end
	return nil
end

-------------------------------------------------------------------- start
local function findStart(): (Vector3, string)
	for _, p in ipairs(Players:GetPlayers()) do
		local ch = p.Character
		local hrp = ch and ch:FindFirstChild("HumanoidRootPart")
		if hrp and hrp:IsA("BasePart") and math.abs(hrp.Position.Y - ABOVE_FLOOR) < 7 then
			return hrp.Position, "HumanoidRootPart:" .. p.Name
		end
	end
	local fy = floorBelow(SPAWN_X, SPAWN_Z, 50)
	if fy then
		return Vector3.new(SPAWN_X, fy + ABOVE_FLOOR, SPAWN_Z), "raycast-floor"
	end
	return Vector3.new(SPAWN_X, ABOVE_FLOOR, SPAWN_Z), "fallback-no-floor"
end

-------------------------------------------------------------------- targets
-- Returns snapped position, floor Y, nudged flag.
local function snapTarget(x: number, z: number, refY: number): (Vector3, number, boolean)
	local fy = floorBelow(x, z, refY + 10) or (refY - ABOVE_FLOOR)
	local pos = Vector3.new(x, fy + ABOVE_FLOOR, z)
	if #solidOverlaps(pos, 0.5) == 0 then
		return pos, fy, false
	end
	local best: Vector3? = nil
	local bestD = math.huge
	for r = 0.5, 2.0, 0.5 do
		for k = 0, 15 do
			local a = k * math.pi / 8
			local nx, nz = x + r * math.cos(a), z + r * math.sin(a)
			local nfy = floorBelow(nx, nz, refY + 10)
			if nfy and math.abs(nfy - fy) < 2 then
				local np = Vector3.new(nx, nfy + ABOVE_FLOOR, nz)
				if r < bestD and #solidOverlaps(np, 0.5) == 0 then
					best, bestD = np, r
				end
			end
		end
		if best then
			break
		end
	end
	if best then
		return best, best.Y - ABOVE_FLOOR, true
	end
	return pos, fy, false
end

-------------------------------------------------------------------- agents
local function playerAgentParams(): ({ [string]: any }, string)
	local radius, height, source = 1.4, 3.5, "default-player"
	for _, p in ipairs(Players:GetPlayers()) do
		local ch = p.Character
		local hum = ch and ch:FindFirstChildOfClass("Humanoid")
		if ch and hum then
			local ok, ext = pcall(function()
				return ch:GetExtentsSize()
			end)
			if ok and ext then
				radius = math.max(ext.X, ext.Z) / 2
				height = ext.Y
				source = "character:" .. p.Name
				break
			end
		end
	end
	return { AgentRadius = radius, AgentHeight = height, AgentCanJump = false, WaypointSpacing = WAYPOINT_SPACING }, source
end

-------------------------------------------------------------------- paths
type PathResult = { status: string, count: number, last: Vector3?, err: string? }

local function computePath(start: Vector3, target: Vector3, params: { [string]: any }?): PathResult
	local r: PathResult = { status = "Error", count = 0, last = nil, err = nil }
	local ok, err = pcall(function()
		local path = PathfindingService:CreatePath(params)
		path:ComputeAsync(start, target)
		r.status = path.Status.Name
		local wps = path:GetWaypoints()
		r.count = #wps
		if #wps > 0 then
			r.last = wps[#wps].Position
		end
		path:Destroy()
	end)
	if not ok then
		r.status = "Error"
		r.err = tostring(err)
	end
	return r
end

-------------------------------------------------------------------- coarse BFS
local bfsYield = 0
local blockedCache: { [string]: boolean } = {}
local floorCache: { [string]: boolean } = {}
local function key(x: number, z: number): string
	return string.format("%.1f,%.1f", x, z)
end
local function maybeYield()
	bfsYield += 1
	if bfsYield % YIELD_EVERY == 0 then
		task.wait()
	end
end

-- Player-sized box blocked? Box spans roughly the body around waist height.
local function cellBlocked(x: number, waistY: number, z: number, boxSize: Vector3, op: OverlapParams): (boolean, BasePart?)
	local k = key(x, z)
	local cached = blockedCache[k]
	if cached ~= nil then
		return cached, nil
	end
	local ok, parts = pcall(function()
		return Workspace:GetPartBoundsInBox(CFrame.new(x, waistY, z), boxSize, op)
	end)
	maybeYield()
	local blocked = ok and parts ~= nil and #parts > 0
	blockedCache[k] = blocked
	return blocked, nil
end

-- Floor continuity: a cell is walkable only if its floor is within 3 studs of the start floor.
local function floorOk(x: number, z: number, waistY: number, startFloor: number): boolean
	local k = key(x, z)
	local cached = floorCache[k]
	if cached ~= nil then
		return cached
	end
	local fy = floorBelow(x, z, waistY + 4)
	maybeYield()
	local ok = fy ~= nil and math.abs(fy - startFloor) <= 3
	floorCache[k] = ok
	return ok
end

type BfsResult = { frontier: Vector3?, reached: boolean, cells: number, note: string }

local function coarseBfs(start: Vector3, target: Vector3, boxSize: Vector3): BfsResult
	local res: BfsResult = { frontier = nil, reached = false, cells = 0, note = "" }
	local startFloor = start.Y - ABOVE_FLOOR
	local waistY = startFloor + WAIST_ABOVE_FLOOR
	local op = overlapParams()

	local function idx(i: number, j: number): number
		return i * 1000 + j
	end
	local function cx(i: number): number
		return MIN_X + (i + 0.5) * BFS_CELL
	end
	local function cz(j: number): number
		return MIN_Z + (j + 0.5) * BFS_CELL
	end
	local ni = math.floor((MAX_X - MIN_X) / BFS_CELL)
	local nj = math.floor((MAX_Z - MIN_Z) / BFS_CELL)
	local si = math.clamp(math.floor((start.X - MIN_X) / BFS_CELL), 0, ni - 1)
	local sj = math.clamp(math.floor((start.Z - MIN_Z) / BFS_CELL), 0, nj - 1)

	local seen: { [number]: boolean } = {}
	local queue: { { number } } = {}
	local head = 1
	-- start cell: if blocked, look for a free neighbour within 2 cells
	local sblocked = cellBlocked(cx(si), waistY, cz(sj), boxSize, op)
	if sblocked then
		local found = false
		for r = 1, 2 do
			for di = -r, r do
				for dj = -r, r do
					local i, j = si + di, sj + dj
					if i >= 0 and i < ni and j >= 0 and j < nj and not cellBlocked(cx(i), waistY, cz(j), boxSize, op) then
						si, sj, found = i, j, true
						break
					end
				end
				if found then break end
			end
			if found then break end
		end
		if not found then
			res.note = "start-cell-blocked"
			res.frontier = start
			return res
		end
	end
	seen[idx(si, sj)] = true
	table.insert(queue, { si, sj })
	local bestI, bestJ = si, sj
	local bestD = (cx(si) - target.X) ^ 2 + (cz(sj) - target.Z) ^ 2
	local visited = 0
	local capped = false
	while head <= #queue do
		local c = queue[head]
		head += 1
		visited += 1
		if visited > BFS_MAX_CELLS then
			capped = true
			break
		end
		local d = (cx(c[1]) - target.X) ^ 2 + (cz(c[2]) - target.Z) ^ 2
		if d < bestD then
			bestD, bestI, bestJ = d, c[1], c[2]
		end
		if d <= 2.25 then
			res.reached = true
			break
		end
		for _, o in ipairs({ { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }) do
			local i, j = c[1] + o[1], c[2] + o[2]
			if i >= 0 and i < ni and j >= 0 and j < nj and not seen[idx(i, j)] then
				seen[idx(i, j)] = true
				local x, z = cx(i), cz(j)
				if not cellBlocked(x, waistY, z, boxSize, op) and floorOk(x, z, waistY, startFloor) then
					table.insert(queue, { i, j })
				end
			end
		end
	end
	res.cells = visited
	res.frontier = Vector3.new(cx(bestI), waistY, cz(bestJ))
	if capped then
		res.note = "cell-cap"
	end
	return res
end

-- Colliding part nearest to a point.
local function nearestSolid(p: Vector3): (string, string, string)
	for _, r in ipairs({ 1.5, 3, 5, 8 }) do
		local parts = solidOverlaps(p, r)
		local best: BasePart? = nil
		local bestD = math.huge
		for _, part in ipairs(parts) do
			if part.CanCollide then
				local ok, cp = pcall(function()
					return part:GetClosestPointOnSurface(p)
				end)
				local d = if ok and cp then (cp - p).Magnitude else (part.Position - p).Magnitude
				if d < bestD then
					best, bestD = part, d
				end
			end
		end
		if best then
			return best:GetFullName(), f3(best.Position), f3(best.Size)
		end
	end
	return "none", "none", "none"
end

-------------------------------------------------------------------- main
local function waitForReady(): (boolean, number)
	local t0 = os.clock()
	local names = { "RacFloor1Ready", "RacRoomsReady", "RacNE2Ready" }
	while os.clock() - t0 < READY_TIMEOUT do
		local all = true
		for _, n in ipairs(names) do
			if Workspace:GetAttribute(n) ~= true then
				all = false
			end
		end
		if all then
			return true, os.clock() - t0
		end
		task.wait(0.5)
	end
	return false, os.clock() - t0
end

local function main()
	local ready, waited = waitForReady()
	print(string.format("DOORWALK|START|mapReady=%s|waited=%.1fs|then wait %ds", tostring(ready), waited, DELAY_AFTER_READY))
	task.wait(DELAY_AFTER_READY)

	local start, startSource = findStart()
	local startOverlap = solidOverlaps(start, 0.5)
	local overlapNames = {}
	for k = 1, math.min(#startOverlap, 3) do
		table.insert(overlapNames, startOverlap[k]:GetFullName())
	end
	print(string.format("DOORWALK|STARTPOS|start=%s|source=%s|overlaps=%s|overlapParts=%s", f3(start), startSource,
		tostring(#startOverlap > 0), if #overlapNames > 0 then table.concat(overlapNames, ";") else "none"))

	local playerParams, source = playerAgentParams()
	print(string.format("DOORWALK|AGENT|player|radius=%.2f|height=%.2f|canJump=false|source=%s", playerParams.AgentRadius, playerParams.AgentHeight, source))
	local defaultParams = { WaypointSpacing = WAYPOINT_SPACING }
	-- BFS body box: player width, a bit shorter than the agent so floor trims don't count.
	local bodyW = math.max(1.2, math.min(2.8, playerParams.AgentRadius * 2))
	local boxSize = Vector3.new(bodyW, math.max(2, playerParams.AgentHeight - 1), bodyW)

	-- snap targets
	local snapped: { { name: string, pos: Vector3, nudged: boolean } } = {}
	for _, t in ipairs(TARGETS) do
		local pos, _, nudged = snapTarget(t[2], t[3], start.Y)
		table.insert(snapped, { name = t[1], pos = pos, nudged = nudged })
		task.wait()
	end

	-- sanity: 10 studs along the hall, first free candidate in 8 directions
	local sanity: Vector3? = nil
	local sanityDir = "none"
	local dirs = { { "-X", -1, 0 }, { "+X", 1, 0 }, { "-Z", 0, -1 }, { "+Z", 0, 1 }, { "-X-Z", -0.7071, -0.7071 }, { "-X+Z", -0.7071, 0.7071 }, { "+X-Z", 0.7071, -0.7071 }, { "+X+Z", 0.7071, 0.7071 } }
	for _, d in ipairs(dirs) do
		local p = snapTarget(start.X + 10 * d[2], start.Z + 10 * d[3], start.Y)
		if math.abs((p.Y - ABOVE_FLOOR) - (start.Y - ABOVE_FLOOR)) <= 3 and #solidOverlaps(p, 0.5) == 0 then
			sanity, sanityDir = p, d[1]
			break
		end
	end
	if sanity then
		for _, agent in ipairs({ "default", "player" }) do
			local r = computePath(start, sanity, if agent == "player" then playerParams else defaultParams)
			local reason = if r.status == "Success" then "none" else (r.err or ("status=" .. r.status .. ",waypoints=" .. r.count))
			print(string.format("DOORWALK|SANITY|agent=%s|status=%s|waypoints=%d|dir=%s|start=%s|target=%s|reason=%s",
				agent, r.status, r.count, sanityDir, f3(start), f3(sanity), reason:gsub("|", "/")))
			task.wait(STEP_WAIT)
		end
	else
		print(string.format("DOORWALK|SANITY|agent=none|status=Skipped|waypoints=0|dir=none|start=%s|target=none|reason=no free point 10 studs from start", f3(start)))
	end

	local noPath = 0
	for _, t in ipairs(snapped) do
		for _, agent in ipairs({ "default", "player" }) do
			local r = computePath(start, t.pos, if agent == "player" then playerParams else defaultParams)
			local blocker, bpos, bsize, extra = "none", "none", "none", ""
			if r.status ~= "Success" then
				noPath += 1
				local okB, b = pcall(coarseBfs, start, t.pos, boxSize)
				if okB and b then
					if b.frontier then
						blocker, bpos, bsize = nearestSolid(b.frontier)
						extra = string.format("|bfs=%s|frontier=%s|bfsCells=%d%s", if b.reached then "reached" else "blocked", f3(b.frontier), b.cells, if b.note ~= "" then "," .. b.note else "")
					else
						extra = "|bfs=none|" .. b.note
					end
				else
					extra = "|bfs=error:" .. tostring(b):gsub("|", "/")
				end
			end
			print(string.format("DOORWALK|%s|agent=%s|status=%s|waypoints=%d|blocker=%s|start=%s|target=%s|blockerPos=%s|blockerSize=%s%s",
				t.name, agent, r.status, r.count, blocker, f3(start), f3(t.pos) .. (if t.nudged then "(nudged)" else ""), bpos, bsize, extra))
			task.wait(STEP_WAIT)
		end
	end
	print(string.format("DOORWALK|SUMMARY|targets=%d|noPath=%d", #TARGETS, noPath))
end

local ok, err = pcall(main)
if not ok then
	warn("DOORWALK|FAILED|" .. tostring(err))
end
