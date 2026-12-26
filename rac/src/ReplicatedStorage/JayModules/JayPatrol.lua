-- ModuleScript: ReplicatedStorage/JayModules/JayPatrol
-- Floor-1 hallway-only patrol graph + 3D footsteps for Jay.
-- Keeps Jay patrolling main Floor-1 hallways continuously when idle (never entering rooms
-- unless actively chasing a player he acquired). No Light, Neon, BillboardGui, or "door" names.

local RunService = game:GetService("RunService")
local Players = game:GetService("Players")

local JayPatrol = {}

-- Verified public Roblox ProSoundEffects library audio ("Racquetball Footsteps 2 (SFX)", 14.67s).
-- Never use 9114826037 (catch scream).
JayPatrol.FOOTSTEP_ASSET_ID = 9117991858
JayPatrol.FOOTSTEP_MIN_DIST = 8
JayPatrol.FOOTSTEP_MAX_DIST = 60

-- Stuck watchdog parameters (patrol mode)
JayPatrol.WATCHDOG_SECONDS = 3.0
JayPatrol.WATCHDOG_MIN_MOVE = 2.0
JayPatrol.NODE_COOLDOWN_SECONDS = 45.0
JayPatrol.FAIL_FALLBACK_AFTER = 3 -- consecutive failed/stuck legs before the direct-MoveTo fallback
JayPatrol.LOG_EVERY_SECONDS = 2.0 -- JAYPATROL failure lines: at most one per 2 s, with a summary count

-- Failure log throttle: prints at most once every LOG_EVERY_SECONDS; lines skipped in between are
-- counted and reported as suppressed=N on the next printed line (flush with JayPatrol.FlushFailLog).
local failLastPrint = -math.huge
local failSuppressed = 0
local failTotal = 0
function JayPatrol.LogFailure(line)
	failTotal += 1
	local now = os.clock()
	if now - failLastPrint >= JayPatrol.LOG_EVERY_SECONDS then
		failLastPrint = now
		print(line .. string.format("|suppressed=%d|total=%d", failSuppressed, failTotal))
		failSuppressed = 0
	else
		failSuppressed += 1
	end
end
function JayPatrol.FlushFailLog()
	if failSuppressed > 0 then
		print(string.format("JAYPATROL|summary|suppressed=%d|total=%d", failSuppressed, failTotal))
		failSuppressed = 0
	end
end

-- nilcall fix: defined before clearSpot/snapNode, which call it (was declared below them, so they saw a nil global).
local function probeFloorY(x, z, jay)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.IgnoreWater = true
	local exclude = {}
	if jay then table.insert(exclude, jay) end
	for _, p in ipairs(Players:GetPlayers()) do
		if p.Character then table.insert(exclude, p.Character) end
	end
	params.FilterDescendantsInstances = exclude
	local origin = Vector3.new(x, 5.0, z)
	local dir = Vector3.new(0, -10.0, 0)
	for _ = 1, 10 do
		local hit = workspace:Raycast(origin, dir, params)
		if not hit then break end
		local inst = hit.Instance
		if inst:IsA("BasePart") and not inst:IsA("Terrain") and not inst.CanCollide then
			params:AddToFilter(inst)
		elseif hit.Normal.Y > 0.7 and hit.Position.Y >= -2.5 and hit.Position.Y <= 3.5 then
			return hit.Position.Y + 0.1
		else
			params:AddToFilter(inst)
		end
	end
	return 0.1
end

-- Snap a hallway node onto open floor: keep it if the floor there is clear, otherwise try small
-- offsets (never more than 3 studs) and pick the first spot with floor, headroom and side clearance.
local function clearSpot(x, z, jay)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.IgnoreWater = true
	local ex = {}
	if jay then table.insert(ex, jay) end
	for _, p in ipairs(Players:GetPlayers()) do if p.Character then table.insert(ex, p.Character) end end
	params.FilterDescendantsInstances = ex
	local y = probeFloorY(x, z, jay)
	local floor = workspace:Raycast(Vector3.new(x, y + 2, z), Vector3.new(0, -6, 0), params)
	if not floor or floor.Normal.Y < 0.7 then return nil end
	local base = Vector3.new(x, floor.Position.Y, z)
	local up = workspace:Raycast(base + Vector3.new(0, 0.3, 0), Vector3.new(0, 7, 0), params)
	if up and up.Distance < 5 then return nil end
	for _, d in ipairs({ Vector3.new(1.6, 0, 0), Vector3.new(-1.6, 0, 0), Vector3.new(0, 0, 1.6), Vector3.new(0, 0, -1.6) }) do
		local hit = workspace:Raycast(base + Vector3.new(0, 2.5, 0), d, params)
		if hit and hit.Instance:IsA("BasePart") and hit.Instance.CanCollide then return nil end
	end
	return floor.Position.Y + 0.1
end
local function snapNode(x, z, jay)
	local y = clearSpot(x, z, jay)
	if y then return x, z, y, false end
	for _, r in ipairs({ 1.5, 3.0 }) do
		for _, o in ipairs({ { r, 0 }, { -r, 0 }, { 0, r }, { 0, -r }, { r * 0.7, r * 0.7 }, { -r * 0.7, r * 0.7 }, { r * 0.7, -r * 0.7 }, { -r * 0.7, -r * 0.7 } }) do
			local yy = clearSpot(x + o[1], z + o[2], jay)
			if yy then return x + o[1], z + o[2], yy, true end
		end
	end
	return x, z, probeFloorY(x, z, jay), false
end

-- Curated Floor-1 hallway nodes built from real RAC map geometry (RacHallDressing, RacRoomsConfig,
-- RacClosets, RacFloor1, RacDetails). Strictly avoids every room:
--   * Jay's Office (X 118.5..134.5, Z -122.5..-107.1) & Functional Training / NE2 (X 116..155, Z -105.5..-53.5)
--   * Lynn Gym (X 8..100, Z -126..-10) & RAC Gym (X -30..88, Z 44..138)
--   * VB Locker Rooms (X -22.8..-0.3, Z 3.7..33.0), locker archway (X -12.85..-6.57, Z 28..33.5),
--     and the unused hallway behind the VB lockers (X -22.8..-0.3, Z < 4)
--   * Athletic Training (X -35..-1.5, Z -40..-12), Hint Closet (X 7..9, Z -12..-16),
--     RacClosets (X 74.7..94.9, Z -2.82..3.35), Multi-Use, Freshens, Weight Room, Lower Fitness, Restrooms.
local RAW_NODES = {
	-- North Hall (West Stair Hall -> North Hall West -> Center -> North Hall East -> Lobby corner)
	{ id = "NH_WestStair", hall = "NorthHall",        x = -14.0, z = 40.5, links = { 2 } },             -- 1
	{ id = "NH_West1",     hall = "NorthHall",        x =   4.0, z = 41.5, links = { 1, 3 } },          -- 2
	{ id = "NH_West2",     hall = "NorthHall",        x =  24.0, z = 42.0, links = { 2, 4 } },          -- 3
	{ id = "NH_MidWest",   hall = "NorthHall",        x =  44.0, z = 42.0, links = { 3, 5 } },          -- 4
	{ id = "NH_Center",    hall = "NorthHall",        x =  64.0, z = 42.5, links = { 4, 6 } },          -- 5
	{ id = "NH_East1",     hall = "NorthHall",        x =  84.0, z = 43.0, links = { 5, 7 } },          -- 6
	{ id = "NH_East2",     hall = "NorthHall",        x = 104.0, z = 43.0, links = { 6, 8 } },          -- 7
	{ id = "NH_LobbyWest", hall = "NorthHall",        x = 121.0, z = 42.0, links = { 7, 9 } },          -- 8
	-- East Hall (connects North Hall East south to Lynn Hallway 1 & 2)
	{ id = "EH_North",     hall = "EastHall",         x = 121.0, z = 24.0, links = { 8, 10 } },         -- 9
	{ id = "EH_South",     hall = "EastHall",         x = 118.0, z =  8.0, links = { 9, 11 } },         -- 10
	-- Athletic Recovery / Lynn Gym Hallway 1 (Z = -7.5, east of X = 15)
	{ id = "LH1_EastJct",  hall = "AthleticRecovery", x = 105.0, z = -7.5, links = { 10, 12, 16 } },    -- 11
	{ id = "LH1_Closets",  hall = "AthleticRecovery", x =  84.0, z = -7.5, links = { 11, 13 } },        -- 12
	{ id = "AR_East",      hall = "AthleticRecovery", x =  62.0, z = -7.5, links = { 12, 14 } },        -- 13
	{ id = "AR_Mid",       hall = "AthleticRecovery", x =  38.0, z = -7.5, links = { 13, 15 } },        -- 14
	{ id = "AR_West",      hall = "AthleticRecovery", x =  15.0, z = -7.5, links = { 14 } },            -- 15
	-- Lynn Gym Hallway 2 (X = 105.0, strictly between Lynn Gym and Functional Training / NE2)
	{ id = "LH2_North",    hall = "LynnHall2",        x = 105.0, z = -32.0, links = { 11, 17 } },       -- 16
	{ id = "LH2_Mid",      hall = "LynnHall2",        x = 105.0, z = -58.0, links = { 16, 18 } },       -- 17
	{ id = "LH2_South",    hall = "LynnHall2",        x = 105.0, z = -86.0, links = { 17 } },           -- 18
}

local function flatDist(a, b)
	local dx = a.X - b.X
	local dz = a.Z - b.Z
	return math.sqrt(dx * dx + dz * dz)
end


function JayPatrol.ResolveNodes(jay)
	local nodes = {}
	for i, raw in ipairs(RAW_NODES) do
		local nx, nz, y, moved = snapNode(raw.x, raw.z, jay)
		if moved then
			print(string.format("JAYPATROL|nudge|node=%s|from=%.1f,%.1f|to=%.1f,%.1f", raw.id, raw.x, raw.z, nx, nz))
		end
		nodes[i] = {
			index = i,
			id = raw.id,
			hall = raw.hall,
			pos = Vector3.new(nx, y, nz),
			links = raw.links,
		}
	end
	print(string.format(
		"JAYPATROL|nodes=%d|halls=NorthHall,EastHall,AthleticRecovery,LynnHall2|watchdog=%.1fs/%.1fstuds",
		#nodes,
		JayPatrol.WATCHDOG_SECONDS,
		JayPatrol.WATCHDOG_MIN_MOVE
	))
	return nodes
end

function JayPatrol.NearestNode(nodes, pos, badUntil, excludeIdx, avoidFn)
	local now = os.clock()
	local bestIdx, bestDist = nil, math.huge
	for pass = 1, 1 do -- patrolfail: no second pass that re-picks nodes on cooldown (that caused the failed-repath spin)
		for i, n in ipairs(nodes) do
			if i ~= excludeIdx then
				local cooling = badUntil and (badUntil[i] or 0) > now
				local avoided = avoidFn and avoidFn(n.pos)
				if pass == 2 or (not cooling and not avoided) then
					local d = flatDist(pos, n.pos)
					if d < bestDist then
						bestDist = d
						bestIdx = i
					end
				end
			end
		end
		if bestIdx then break end
	end
	return bestIdx, bestDist
end

function JayPatrol.NextNode(nodes, currentIdx, prevIdx, badUntil, avoidFn)
	local cur = nodes[currentIdx]
	if not cur then
		return JayPatrol.NearestNode(nodes, Vector3.zero, badUntil, nil, avoidFn)
	end
	local now = os.clock()
	local forward = {}
	local fallback = {}
	for _, neighborIdx in ipairs(cur.links) do
		local n = nodes[neighborIdx]
		if n then
			local cooling = badUntil and (badUntil[neighborIdx] or 0) > now
			local avoided = avoidFn and avoidFn(n.pos)
			if not cooling and not avoided then
				if neighborIdx ~= prevIdx then
					table.insert(forward, neighborIdx)
				else
					table.insert(fallback, neighborIdx)
				end
			elseif not cooling then
				table.insert(fallback, neighborIdx)
			end
		end
	end
	if #forward > 0 then
		return forward[math.random(1, #forward)]
	end
	if #fallback > 0 then
		return fallback[math.random(1, #fallback)]
	end
	-- All immediate neighbors on cooldown: pick nearest non-cooling node elsewhere
	return JayPatrol.NearestNode(nodes, cur.pos, badUntil, currentIdx, avoidFn)
end

-- Attaches a 3D Sound on Jay's HumanoidRootPart that plays footsteps while moving,
-- scaling PlaybackSpeed with walk speed (faster while chasing).
function JayPatrol.AttachFootsteps(jay, root, humanoid, isChasingFn, isPausedFn)
	local sound = root:FindFirstChild("JayFootsteps")
	if not sound or not sound:IsA("Sound") then
		sound = Instance.new("Sound")
		sound.Name = "JayFootsteps"
		sound.Parent = root
	end
	sound.SoundId = "rbxassetid://" .. tostring(JayPatrol.FOOTSTEP_ASSET_ID)
	sound.Looped = true
	sound.RollOffMode = Enum.RollOffMode.InverseTapered
	sound.RollOffMinDistance = JayPatrol.FOOTSTEP_MIN_DIST
	sound.RollOffMaxDistance = JayPatrol.FOOTSTEP_MAX_DIST
	sound.Volume = 0
	sound.PlaybackSpeed = 0.85

	print(string.format(
		"JAYSTEPS|asset=%d|min=%d|max=%d|rolloff=InverseTapered",
		JayPatrol.FOOTSTEP_ASSET_ID,
		JayPatrol.FOOTSTEP_MIN_DIST,
		JayPatrol.FOOTSTEP_MAX_DIST
	))

	local lastPos = root.Position
	local smoothSpeed = 0
	local conn
	conn = RunService.Heartbeat:Connect(function(dt)
		if not jay.Parent or not root.Parent or not sound.Parent then
			conn:Disconnect()
			return
		end
		if isPausedFn and isPausedFn() then
			if sound.IsPlaying then sound:Pause() end
			sound.Volume = 0
			lastPos = root.Position
			smoothSpeed = 0
			return
		end
		local vel = root.AssemblyLinearVelocity
		local velSpeed = math.sqrt(vel.X * vel.X + vel.Z * vel.Z)
		local pos = root.Position
		local dispSpeed = 0
		if dt > 0 then
			local dx = pos.X - lastPos.X
			local dz = pos.Z - lastPos.Z
			local d = math.sqrt(dx * dx + dz * dz) / dt
			if d < 80 then dispSpeed = d end
		end
		lastPos = pos
		local rawSpeed = velSpeed > 0.5 and velSpeed or dispSpeed
		smoothSpeed += (rawSpeed - smoothSpeed) * math.min(1, dt * 10)

		if smoothSpeed >= 1.0 then
			local chasing = isChasingFn and isChasingFn() or false
			-- Patrol (~8 studs/s) -> ~0.85x; Chase (~20 studs/s) -> ~1.45x
			local targetRate = math.clamp(0.45 + (smoothSpeed / 20) * 1.0, 0.55, 1.65)
			if chasing then
				targetRate = math.max(targetRate, 1.25)
			end
			sound.PlaybackSpeed = targetRate
			sound.Volume = chasing and 0.95 or 0.65
			if not sound.IsPlaying then
				sound:Play()
			end
		else
			if sound.IsPlaying then
				sound:Pause()
			end
			sound.Volume = 0
		end
	end)
	return sound, conn
end

-- jaydoorway: RAC Gym exit guide. Jay spawns in the RAC Gym and leaves through the south glass entrance
-- (leaves GymSouthEast_L centre 49.96,50.42 and GymSouthEast_R centre 55.71,50.70, clear width 3.99).
-- The patrol only has hallway nodes, so from the gym he walks straight at the nearest one and ends up
-- beside the east jamb of the right leaf (about 58.4,51.5), where every leg then fails with NoPath.
-- These are the gym-side and hallway-side points of the PathfindingLinks RacJayGymExit puts across each leaf.
JayPatrol.GYM_EXIT = {
	leaves = {
		{ id = "GymSouthEast_L", x = 49.96, z = 50.42 },
		{ id = "GymSouthEast_R", x = 55.71, z = 50.70 },
	},
	along = Vector3.new(0.9987, 0, 0.0506), -- wall direction
	sideOffset = 3.0, -- studs either side of the wall plane
	reach = 22, -- only guide him while he is this close to the entrance
}
-- Returns leafId, gymSidePoint, hallSidePoint while Jay is on the gym side of the entrance, else nil.
function JayPatrol.GymExitGuide(pos)
	local G = JayPatrol.GYM_EXIT
	if not (pos.X > -27 and pos.X < 84 and pos.Z < 134) then return nil end
	local along = G.along
	local inward = Vector3.new(-along.Z, 0, along.X)
	local best, bestLeaf, bestD = nil, nil, math.huge
	for _, lf in ipairs(G.leaves) do
		local c = Vector3.new(lf.x, pos.Y, lf.z)
		local d = pos - c
		local depth = d:Dot(inward)
		local lat = math.abs(d:Dot(along))
		if depth > 0.3 and depth < G.reach and lat < G.reach then
			local dd = Vector3.new(d.X, 0, d.Z).Magnitude
			if dd < bestD then bestD, bestLeaf, best = dd, lf, c end
		end
	end
	if not bestLeaf then return nil end
	local flatIn = Vector3.new(inward.X, 0, inward.Z)
	return bestLeaf.id, best + flatIn * G.sideOffset, best - flatIn * G.sideOffset
end

-- jaydoorway: JAYSTUCK lines, at most one every 2 s.
local stuckLastPrint = -math.huge
function JayPatrol.LogStuck(pos, node, action)
	local now = os.clock()
	if now - stuckLastPrint < 2.0 then return end
	stuckLastPrint = now
	print(string.format("JAYSTUCK|pos=%.1f,%.1f,%.1f|node=%s|action=%s", pos.X, pos.Y, pos.Z, tostring(node), tostring(action)))
end

return JayPatrol
