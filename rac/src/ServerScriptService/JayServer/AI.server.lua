-- Script: ServerScriptService/JayServer/AI (name the Script "AI")
-- States: Chase | Attacking | Carrying | Returning
-- When nobody is in range Jay wanders the RAC looking for players (Config.JayWanderEnabled).

local Players = game:GetService("Players")
local CollectionService = game:GetService("CollectionService")
local PathfindingService = game:GetService("PathfindingService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Modules = ReplicatedStorage:WaitForChild("JayModules")
local Config = require(Modules:WaitForChild("Config"))
local Remotes = require(Modules:WaitForChild("Remotes"))
local AnimPlayer = require(Modules:WaitForChild("AnimPlayer"))

local PlayerState = require(script.Parent:WaitForChild("PlayerState"))
local HideUtil = require(script.Parent:WaitForChild("HideUtil"))
local Attacks = require(script.Parent:WaitForChild("Attacks"))
local JaySafeZones = require(Modules:WaitForChild("JaySafeZones")) -- rbJAYSAFE
local JayPatrol = require(Modules:WaitForChild("JayPatrol")) -- WOR-58 hallway patrol + footsteps

local function getJay()
	local tagged = CollectionService:GetTagged(Config.Tags.Jay)
	if #tagged > 0 then return tagged[1] end
	return workspace:FindFirstChild("Jay")
end

local jay = getJay()
assert(jay, "[JayAI] Place a Model named Jay in Workspace")
require(Modules:WaitForChild("JayRig")).Build(jay)

local humanoid = jay:WaitForChild("Humanoid")
local root = jay:WaitForChild("HumanoidRootPart")
root.Anchored = false
local visual = jay:FindFirstChild("JayPolishedVisual")
local head = (visual and visual:FindFirstChild("Head")) or jay:FindFirstChild("Head") or root

local machine = {
	State = "Chase", -- Chase, Attacking, Carrying, Returning
	Target = nil,
	LastGrab = 0,
	LastJumpScare = 0,
	LastSeenPos = nil,
	LastSeenTime = 0,
}

-- WOR-58: 3D footsteps on HumanoidRootPart (plays while moving, faster when chasing, silent when paused/gated)
JayPatrol.AttachFootsteps(jay, root, humanoid, function()
	return machine.Target ~= nil
end, function()
	local stunned = jay:GetAttribute("StunnedUntil")
	local isStunnedNow = typeof(stunned) == "number" and workspace:GetServerTimeNow() < stunned
	return machine.State == "Attacking" or machine.State == "Carrying" or root.Anchored or isStunnedNow or ReplicatedStorage:GetAttribute("RacGameStarted") ~= true
end)

local function allowedFloorY(y)
    -- Floor 1 sits near Y 0. Floor 2 sits near Y 12.3. Both are walkable for Jay.
    return y >= (Config.JayGroundFloorMinY or -3) and y <= 16
end
local function groundFloorCharacter(hrp)
    -- Floor-1 roots sit near Y 3. Floor-2 roots sit near Y 15-18. Sky spawns stay ignored.
    return hrp and hrp.Position.Y >= (Config.JayGroundFloorMinY or -3) and hrp.Position.Y <= 22
end
local function allowedRoute(points)
    for _,point in ipairs(points) do
        -- Keep stair routes. Reject only a path that falls out of the building.
        if point.Position.Y < (Config.JayGroundFloorMinY or -3) - 1 or point.Position.Y > 22 then return false end
    end
    return true
end

-- WOR-9: spawn protection. A freshly (re)spawned player, or one with a ForceField, is ignored by every
-- part of Jay's AI (sight, chase, attacks, seen-hider grabs) for Config.JaySpawnGraceSeconds.
local spawnInfo = {} -- [player] = { at = os.clock() at spawn, pos = Vector3 spawn position }
local function noteSpawn(player, char)
	local info = { at = os.clock(), pos = nil }
	spawnInfo[player] = info
	task.spawn(function()
		local hrp = char:WaitForChild("HumanoidRootPart", 10)
		if not hrp then return end
		task.wait(0.6) -- SpawnFix snaps the character onto the pad for ~0.25 s
		if char.Parent and player.Character == char then
			info.pos = hrp.Position
			print(("[JayAI] SpawnGuard: %s spawned at (%.1f, %.1f, %.1f), protected for %.0f s"):format(player.Name, hrp.Position.X, hrp.Position.Y, hrp.Position.Z, Config.JaySpawnGraceSeconds or 12))
		end
	end)
end
local function hookSpawn(player)
	player.CharacterAdded:Connect(function(char) noteSpawn(player, char) end)
	if player.Character then noteSpawn(player, player.Character) end
end
Players.PlayerAdded:Connect(hookSpawn)
for _, p in ipairs(Players:GetPlayers()) do hookSpawn(p) end
Players.PlayerRemoving:Connect(function(p) spawnInfo[p] = nil end)

local function spawnProtected(player)
	local char = player.Character
	if char and char:FindFirstChild("RacEndingShield") then return true end
	local info = spawnInfo[player]
	return info ~= nil and os.clock() - info.at < (Config.JaySpawnGraceSeconds or 12)
end

local spawnLocCache, spawnLocCacheAt = nil, 0
-- all known player spawn points: recorded spawn positions + enabled SpawnLocations in Workspace
local function spawnPoints()
	local pts = {}
	for _, info in pairs(spawnInfo) do if info.pos then table.insert(pts, info.pos) end end
	if not spawnLocCache or os.clock() - spawnLocCacheAt > 10 then
		spawnLocCache, spawnLocCacheAt = {}, os.clock()
		for _, d in ipairs(workspace:GetDescendants()) do
			if d:IsA("SpawnLocation") and d.Enabled then table.insert(spawnLocCache, d.Position) end
		end
	end
	for _, p in ipairs(spawnLocCache) do table.insert(pts, p) end
	return pts
end
local function flatDist(a, b) return Vector3.new(a.X - b.X, 0, a.Z - b.Z).Magnitude end
local function nearSpawn(p, radius)
	for _, s in ipairs(spawnPoints()) do
		if flatDist(p, s) < radius then return true end
	end
	return false
end
-- spawn point of a protected player that Jay is standing too close to (nil if none)
local function protectedSpawnNearJay()
	local r = Config.JaySpawnRepelRadius or 28
	for player, info in pairs(spawnInfo) do
		if info.pos and player.Parent and spawnProtected(player) and flatDist(root.Position, info.pos) < r then
			return info.pos, player
		end
	end
	return nil
end

local function living(player)
	local char = player.Character
	if not char then return end
	local hum = char:FindFirstChildOfClass("Humanoid")
	local hrp = char:FindFirstChild("HumanoidRootPart")
	if hum and hum.Health > 0 and hrp then return char, hum, hrp end
end

-- WOR-8: Jay only "sees" a player within Config.DetectionRange (30) with a clear line of sight.
local sightRay = RaycastParams.new()
sightRay.FilterType = Enum.RaycastFilterType.Exclude
sightRay.RespectCanCollide = true
sightRay.IgnoreWater = true
local function sightBlocked(hit, targetPos)
	local part = hit.Instance
	if not part:IsA("BasePart") then return false end
	if not part.CanCollide then return false end
	-- Floors, thin trim, and anything the ray only clips at the player's body do not hide them.
	if part.Size.Y <= 1.2 and hit.Normal.Y > 0.6 then return false end
	if (hit.Position - targetPos).Magnitude <= 2.2 then return false end
	if part:IsDescendantOf(jay) then return false end
	return true
end
local function hasLineOfSight(char, hrp)
	if Config.JaySightRequiresLOS == false then return true end
	local exclude = { jay }
	for _, p in ipairs(Players:GetPlayers()) do if p.Character then table.insert(exclude, p.Character) end end
	local targets = { hrp.Position, hrp.Position + Vector3.new(0, 1.4, 0) }
	local origins = { head.Position, root.Position + Vector3.new(0, 1.6, 0) }
	for _, origin in ipairs(origins) do
		for _, target in ipairs(targets) do
			sightRay.FilterDescendantsInstances = exclude
			local dir = target - origin
			local clear = true
			for _ = 1, 8 do
				local hit = workspace:Raycast(origin, dir, sightRay)
				if not hit then break end
				if sightBlocked(hit, target) then
					clear = false
					break
				end
				table.insert(exclude, hit.Instance)
				sightRay.FilterDescendantsInstances = exclude
			end
			if clear then return true end
		end
	end
	return false
end
local function canSee(char, hrp, range)
	return (hrp.Position - root.Position).Magnitude <= range and hasLineOfSight(char, hrp)
end

-- rbJAYSIGHT: Jay may only spot / start chasing a player who is within that player's own candle light
-- Range (and still needs line of sight). Once a chase has started, the existing lose-target rules are unchanged.
-- Range source: Player attribute "CandleRange" (server-set by worker 3; 0 = no candle), else a live
-- CandleGlow PointLight/SpotLight under the character/Backpack, else JayFlashlight's default 26. Capped at
-- Config.DetectionRange (42). rbJAYSIGHT2: a living player's effective range is never below 13 (the old
-- candle range), in every path: CandleRange 0, a small CandleRange, a disabled or small light, or the default.
local JaySight = { Fallback = 26, MinClose = 13, Last = {} }
JaySight.Cap = Config.DetectionRange or 42
function JaySight.rangeOf(player)
	local range, src, minClose = JaySight.rawRangeOf(player)
	if range < JaySight.MinClose then
		range, minClose = JaySight.MinClose, true -- rbJAYSIGHT2
	end
	return math.min(range, JaySight.Cap), src, minClose
end
function JaySight.rawRangeOf(player)
	local attr = player:GetAttribute("CandleRange")
	if typeof(attr) == "number" then
		if attr <= 0 then
			return math.min(JaySight.MinClose, JaySight.Cap), "attr", true
		end
		return math.min(attr, JaySight.Cap), "attr", false
	end
	local light = nil
	for _, container in ipairs({ player.Character, player:FindFirstChildOfClass("Backpack") }) do
		if container and not light then
			for _, d in ipairs(container:GetDescendants()) do
				if (d:IsA("PointLight") or d:IsA("SpotLight")) and d.Name == "CandleGlow" then
					light = d
					break
				end
			end
		end
	end
	if light then
		if not light.Enabled or light.Range <= 0 then
			return math.min(JaySight.MinClose, JaySight.Cap), "light", true
		end
		return math.min(light.Range, JaySight.Cap), "light", false
	end
	return math.min(JaySight.Fallback, JaySight.Cap), "default", false
end
function JaySight.log(kind, player, d, range, src, minClose, reason)
	local now = os.clock()
	local key = kind .. player.Name
	if JaySight.Last[key] and now - JaySight.Last[key] < 2 then return end
	JaySight.Last[key] = now
	local extra = (minClose and "|minClose=13" or "") .. (reason and ("|reason=" .. reason) or "")
	print(("JAYSIGHT|%s|player=%s|dist=%.1f|range=%.1f|src=%s%s"):format(kind, player.Name, d, range, src, extra))
end
-- true if Jay may acquire this player now (within their candle range and clear LOS)
function JaySight.canAcquire(player, hrp)
	local d = (hrp.Position - root.Position).Magnitude
	local range, src, minClose = JaySight.rangeOf(player)
	if d > range then
		JaySight.log("reject", player, d, range, src, minClose, "outOfLight")
		return false
	end
	if not JaySafeZones.hasLineOfSight(jay, player) then
		return false
	end
	JaySight.log("acquire", player, d, range, src, minClose)
	return true
end

print(("JAYSIGHT|range=fallback|fallback=%d|cap=%d|minClose=%d"):format(JaySight.Fallback, JaySight.Cap, JaySight.MinClose)) -- rbJAYSIGHT startup

local function pickTarget()
	local bestLos, bestLosDist -- WOR-40 LOS
	local bestAny, bestAnyDist -- WOR-40 LOS
	for _, player in ipairs(Players:GetPlayers()) do
		if PlayerState.isCapturable(player) and not spawnProtected(player) and not JaySafeZones.isJaySafe(player) then -- rbJAYSAFE
			local _, _, hrp = living(player)
			if groundFloorCharacter(hrp) and JaySight.canAcquire(player, hrp) then -- rbJAYSIGHT: only within the player's candle light, with LOS
				local d = (hrp.Position - root.Position).Magnitude
				-- Prefer players with clear LOS; fall back to nearest so pathfinding still works. -- WOR-40 LOS
				if JaySafeZones.hasLineOfSight(jay, player) then -- WOR-40 LOS
					if not bestLosDist or d < bestLosDist then -- WOR-40 LOS
						bestLos, bestLosDist = player, d -- WOR-40 LOS
					end -- WOR-40 LOS
				elseif not bestAnyDist or d < bestAnyDist then -- WOR-40 LOS
					bestAny, bestAnyDist = player, d -- WOR-40 LOS
				end -- WOR-40 LOS
			end
		end
	end
	return bestLos or bestAny -- WOR-40 LOS
end

-- Keep a route alive while the next path is computed; never block the AI loop.
local chaseGoal, route, routeIndex, routeGoal
local routeBlocked, pending = false, false
local generation, lastPlan, lastCommand = 0, -math.huge, 0
local progressPosition, progressTime = root.Position, os.clock()
local recoveryUntil, recoveryGoal = 0, nil
local blockedConnection
local chaseRay = RaycastParams.new()
chaseRay.FilterType = Enum.RaycastFilterType.Exclude
chaseRay.RespectCanCollide = true
chaseRay.IgnoreWater = true
pcall(function() root:SetNetworkOwner(nil) end)
humanoid.AutoRotate = true
local function clearRoute()
    route=nil;routeIndex=nil;routeGoal=nil;routeBlocked=false
    if blockedConnection then blockedConnection:Disconnect();blockedConnection=nil end
end
local function cancelChase()
    if chaseGoal then generation+=1 end
    chaseGoal=nil;clearRoute();recoveryGoal=nil;recoveryUntil=0
    progressPosition=root.Position;progressTime=os.clock()
end
local function corridorClear(pos)
    local direction=Vector3.new(pos.X-root.Position.X,0,pos.Z-root.Position.Z)
    local exclude={jay}
    for _,p in ipairs(Players:GetPlayers()) do if p.Character then table.insert(exclude,p.Character) end end
    chaseRay.FilterDescendantsInstances=exclude
    local side=Vector3.new(-direction.Z,0,direction.X)
    if side.Magnitude>.01 then side=side.Unit*1.2 end
    -- Check shoes, torso and head, not just a single waist-height ray.
    local standing=root.Size.Y*.5+humanoid.HipHeight
    local leg=jay:FindFirstChild('Left Leg')
    if humanoid.RigType==Enum.HumanoidRigType.R6 and leg then standing+=leg.Size.Y end
    for _,height in ipairs({.35,2.4,4.5,6.35}) do
        for _,offset in ipairs({Vector3.zero,side,-side}) do
            if workspace:Raycast(root.Position+Vector3.new(0,height-standing,0)+offset,direction,chaseRay) then return false end
        end
    end
    -- Do not shortcut across holes or stairwell voids.
    local length=Vector3.new(direction.X,0,direction.Z).Magnitude
    local samples=math.max(1,math.ceil(length/4))
    for i=1,samples do
        local p=root.Position+direction*(i/samples)
        local floor=workspace:Raycast(p,Vector3.new(0,-8,0),chaseRay)
        if not floor or not allowedFloorY(floor.Position.Y) then return false end
    end
    return true
end
-- Recovery steps must have both solid floor and clear body clearance.
local function recoveryStep()
    for _,offset in ipairs({root.CFrame.RightVector*3,-root.CFrame.RightVector*3,-root.CFrame.LookVector*2,root.CFrame.LookVector*2}) do
        local goal=root.Position+offset
        local floor=workspace:Raycast(goal+Vector3.new(0,2,0),Vector3.new(0,-8,0),chaseRay)
        if floor and allowedFloorY(floor.Position.Y) then return goal end
    end
    return root.Position + root.CFrame.RightVector * 2
end
local function reachedWaypoint(points,index)
    local d=points[index].Position-root.Position
    local distance=Vector3.new(d.X,0,d.Z).Magnitude
    if distance<1.25 then return true end
    -- Smooth straight sections, but only cut a corner if the whole body fits.
    return distance<2.2 and points[index+1]~=nil and corridorClear(points[index+1].Position)
end
local function planRoute(pos)
    if pending then return end
    pending=true;lastPlan=os.clock()
    local token=generation
    task.spawn(function()
        local path=PathfindingService:CreatePath({AgentRadius=1.2,AgentHeight=Config.JayChaseAgentHeight or 4.6,AgentCanJump=false,AgentCanClimb=false,WaypointSpacing=2})
        local ok=pcall(function() path:ComputeAsync(root.Position,pos) end)
        pending=false
        if token~=generation or not chaseGoal or not jay.Parent then return end
        if ok and path.Status==Enum.PathStatus.Success then
            local points=path:GetWaypoints()
            if #points<2 or not allowedRoute(points) then return end
            clearRoute();route=points;routeIndex=2;routeGoal=pos
            blockedConnection=path.Blocked:Connect(function(index)
                if routeIndex and index>=routeIndex then routeBlocked=true end
            end)
        end
    end)
end
local function pathTo(pos)
    chaseGoal=pos
    humanoid.WalkSpeed=Config.ChaseSpeed
end
local chaseConnection
chaseConnection=game:GetService('RunService').Heartbeat:Connect(function()
    if not jay.Parent then cancelChase();chaseConnection:Disconnect();return end
    if machine.State~='Chase' and machine.State~='Returning' then cancelChase();return end
    if not chaseGoal then return end
    local chaseExclude={jay}
    for _,p in ipairs(Players:GetPlayers()) do if p.Character then table.insert(chaseExclude,p.Character) end end
    chaseRay.FilterDescendantsInstances=chaseExclude
    local now=os.clock()
    if now-lastCommand<.08 then return end
    lastCommand=now
    if (Vector3.new(root.Position.X-progressPosition.X,0,root.Position.Z-progressPosition.Z)).Magnitude>.65 then
        progressPosition=root.Position;progressTime=now
    elseif now-progressTime>1.1 and (chaseGoal-root.Position).Magnitude>3 then
        generation+=1;clearRoute();lastPlan=-math.huge
        recoveryGoal=recoveryStep();recoveryUntil=now+.35
        progressPosition=root.Position;progressTime=now
    end
    if recoveryGoal and now<recoveryUntil then humanoid:MoveTo(recoveryGoal);return end
    recoveryGoal=nil
    -- Wedged on a crate or a closed door: open the door, or let him slip past the prop.
    if now-progressTime>1.4 and (chaseGoal-root.Position).Magnitude>3 then
        local ahead=root.CFrame.LookVector
        local hit=workspace:Raycast(root.Position, ahead*4, chaseRay)
        if hit and hit.Instance:IsA("BasePart") then
            local blocker=hit.Instance
            local prompt=blocker:FindFirstChild("DoorPrompt") or blocker:FindFirstChild("RacDoorPrompt") or (blocker.Parent and (blocker.Parent:FindFirstChild("DoorPrompt", true) or blocker.Parent:FindFirstChild("RacDoorPrompt", true)))
            if prompt and prompt:IsA("ProximityPrompt") then
                blocker.CanCollide=false
                task.delay(1.2, function() if blocker.Parent then blocker.CanCollide=true end end)
            elseif blocker.Size.Magnitude<18 and blocker.Size.Y<8 then
                local was=blocker.CanCollide
                blocker.CanCollide=false
                task.delay(0.8, function() if blocker.Parent then blocker.CanCollide=was end end)
            end
        end
        if corridorClear(chaseGoal) then
            humanoid:MoveTo(chaseGoal)
        else
            planRoute(chaseGoal)
        end
    end
    local delta=chaseGoal-root.Position
    if delta.Magnitude<65 and corridorClear(chaseGoal) then
        clearRoute();humanoid:MoveTo(chaseGoal);return
    end
    if now-lastPlan>=(Config.JayChaseRepathSeconds or .65) and
       (not route or routeBlocked or not routeGoal or (routeGoal-chaseGoal).Magnitude>6) then
        planRoute(chaseGoal)
    end
    if route and routeIndex then
        local pos=root.Position
        while route[routeIndex] do
            local d=route[routeIndex].Position-pos
            if not reachedWaypoint(route,routeIndex) then break end
            routeIndex+=1
        end
        if route[routeIndex] and not routeBlocked then humanoid:MoveTo(route[routeIndex].Position)
        else
            clearRoute()
            -- No usable route: repath. Only walk straight at the player if the way is actually clear.
            if corridorClear(chaseGoal) then humanoid:MoveTo(chaseGoal) else planRoute(chaseGoal) end
        end
    else
        if corridorClear(chaseGoal) then humanoid:MoveTo(chaseGoal) else planRoute(chaseGoal) end
    end
end)

-- ===================== Floor-1 Hallway-Only Patrol (nobody to chase) =====================
-- Jay continuously patrols curated Floor-1 hallway nodes (JayPatrol) and never enters rooms
-- unless actively chasing an acquired player. When he loses a target, he returns to the
-- nearest hallway node and resumes patrol. Includes a stuck watchdog (3s / < 2 studs).
local RunService = game:GetService("RunService")
local wanderToken = 0
local wanderRunning = false
local patrolNodes = nil
local nodeBadUntil = {}
local currentNodeIdx = nil
local prevNodeIdx = nil
local patrolFailStreak = 0 -- patrolfail

local function flat(v) return Vector3.new(v.X, 0, v.Z) end

-- Cancel any patrol in progress (called the moment Jay has someone to chase)
local function stopWander()
	if wanderRunning then
		wanderToken += 1
		wanderRunning = false
		humanoid:MoveTo(root.Position)
	end
end

local function computeWanderPath(dest)
	local agents = Config.JayWanderAgents or { { AgentRadius = 1.4, AgentHeight = 4.6 }, { AgentRadius = 1.2, AgentHeight = 4.6 } }
	for _, a in ipairs(agents) do
		local path = PathfindingService:CreatePath({
			AgentRadius = a.AgentRadius or 1.4,
			AgentHeight = a.AgentHeight or 4.6,
			AgentCanJump = false, -- never hop over props
			AgentCanClimb = false,
			WaypointSpacing = a.WaypointSpacing or 2,
			Costs = Config.JayWanderCosts,
		})
		local ok = pcall(function() path:ComputeAsync(root.Position, dest) end)
		if ok and path.Status == Enum.PathStatus.Success then
			local wps = path:GetWaypoints()
			local last = wps[#wps]
			local jumps = false
			for _, w in ipairs(wps) do if w.Action == Enum.PathWaypointAction.Jump then jumps = true break end end
			if last and not jumps and allowedRoute(wps) and (flat(last.Position - dest)).Magnitude < 5 and math.abs(last.Position.Y - dest.Y) < 5 then
				return path, wps
			end
		end
	end
	return nil
end

-- Walk to a hallway node. Returns "arrived", "stuck", "failed", or "cancel".
local function walkToNode(node, token)
	local dest = node.pos
	local watchdogSecs = JayPatrol.WATCHDOG_SECONDS or 3.0
	local watchdogMinMove = JayPatrol.WATCHDOG_MIN_MOVE or 2.0
	local speed = Config.JayWanderSpeed or 8
	local deadline = os.clock() + (dest - root.Position).Magnitude / math.max(4, speed) * 3.0 + 10
	local watchdogPos = root.Position
	local watchdogTime = os.clock()
	local replans = 0

	while token == wanderToken and os.clock() < deadline do
		humanoid.WalkSpeed = speed
		-- Short direct hallway hop when corridor is completely clear
		local directDist = flat(dest - root.Position).Magnitude
		if directDist < 2.4 then
			return "arrived"
		end
		if directDist <= 34 and corridorClear(dest) then
			humanoid:MoveTo(dest)
			while token == wanderToken and os.clock() < deadline do
				local pos = root.Position
				if flat(dest - pos).Magnitude < 2.4 then
					return "arrived"
				end
				if flat(pos - watchdogPos).Magnitude >= watchdogMinMove then
					watchdogPos = pos
					watchdogTime = os.clock()
				elseif os.clock() - watchdogTime >= watchdogSecs then
					return "stuck"
				end
				if not corridorClear(dest) then
					break
				end
				humanoid:MoveTo(dest)
				task.wait(0.08)
			end
			if token ~= wanderToken then return "cancel" end
			if flat(dest - root.Position).Magnitude < 2.4 then return "arrived" end
		end

		local path, wps = computeWanderPath(dest)
		if token ~= wanderToken then return "cancel" end
		if not path then return "failed", "nopath" end

		local blocked = false
		local i = 2
		local conn = path.Blocked:Connect(function(index) if index >= i then blocked = true end end)
		local result
		humanoid.WalkSpeed = speed
		if wps[i] then humanoid:MoveTo(wps[i].Position) end
		while true do
			if token ~= wanderToken then result = "cancel" break end
			if not wps[i] then result = "arrived" break end
			if os.clock() > deadline then result = "failed" break end
			if blocked then result = "replan" break end
			local pos = root.Position
			if flat(dest - pos).Magnitude < 2.4 then result = "arrived" break end
			local advanced = false
			while wps[i] and reachedWaypoint(wps, i) do
				i += 1
				advanced = true
			end
			if advanced then
				if not wps[i] then result = "arrived" break end
				humanoid:MoveTo(wps[i].Position)
			end
			if flat(pos - watchdogPos).Magnitude >= watchdogMinMove then
				watchdogPos = pos
				watchdogTime = os.clock()
			elseif os.clock() - watchdogTime >= watchdogSecs then
				result = "stuck"
				break
			end
			if wps[i] then humanoid:MoveTo(wps[i].Position) end
			task.wait(0.06)
		end
		conn:Disconnect()
		if result == "arrived" or result == "cancel" or result == "failed" or result == "stuck" then
			return result
		end
		replans += 1
		if replans > 2 then return "failed", "replans" end
	end
	if token ~= wanderToken then return "cancel" end
	return "failed", "timeout"
end

local function avoidSpawnNode(p)
	return nearSpawn(p, Config.JaySpawnSafeRadius or 25)
end

-- jaydoorway: while Jay is on the gym side of the RAC Gym exit, walk him to the gym-side point in front of
-- the nearest leaf, then straight through the leaf centre to the hallway-side point, before heading to a node.
local gymGuideLeaf = nil
local function gymExitStep(token)
	local leafId, gymSide, hallSide = JayPatrol.GymExitGuide(root.Position)
	if not leafId then gymGuideLeaf = nil; return false end
	gymGuideLeaf = leafId
	local speed = Config.JayWanderSpeed or 8
	humanoid.WalkSpeed = speed
	local normal = flat(hallSide - gymSide).Unit
	local fromFront = flat(root.Position - gymSide)
	local aligned = fromFront:Dot(normal) >= 0 and math.abs(fromFront:Dot(Vector3.new(-normal.Z,0,normal.X))) < 0.8
	if not aligned and flat(gymSide - root.Position).Magnitude > 1.6 then
		JayPatrol.LogStuck(root.Position, leafId, "guide-to-leaf-front")
		-- beside the jamb the straight line to the leaf front can clip the open leaf / jamb: first step
		-- straight into the gym, perpendicular to the wall, to get clear of it
		local leafC = Vector3.new((gymSide.X + hallSide.X) / 2, root.Position.Y, (gymSide.Z + hallSide.Z) / 2)
		local inward = Vector3.new(gymSide.X - hallSide.X, 0, gymSide.Z - hallSide.Z).Unit
		local depth = (root.Position - leafC):Dot(inward)
		local lateral = math.abs((root.Position - leafC):Dot(Vector3.new(-inward.Z, 0, inward.X)))
		if depth < 3.5 and lateral > 1.6 then
			local back = root.Position + inward * (4.5 - math.max(depth, 0))
			JayPatrol.LogStuck(root.Position, leafId, "back-into-gym")
			humanoid:MoveTo(back)
			local tb = os.clock()
			while token == wanderToken and os.clock() - tb < 3 do
				if flat(back - root.Position).Magnitude < 1.2 then break end
				task.wait(0.08)
			end
		end
		local path, wps = computeWanderPath(gymSide)
		if token ~= wanderToken then return true end
		if path and wps then
			for i = 2, #wps do
				if token ~= wanderToken then return true end
				if flat(gymSide - root.Position).Magnitude <= 1.6 then break end
				humanoid:MoveTo(wps[i].Position)
				local t0, p0 = os.clock(), root.Position
				while token == wanderToken and os.clock() - t0 < 2.5 do
					if flat(wps[i].Position - root.Position).Magnitude < 1.5 then break end
					if flat(gymSide - root.Position).Magnitude <= 1.6 then break end
					task.wait(0.08)
				end
			end
		end
		if flat(gymSide - root.Position).Magnitude > 1.6 and corridorClear(gymSide) then
			humanoid:MoveTo(gymSide)
			local t0 = os.clock()
			while token == wanderToken and os.clock() - t0 < 4 do
				if flat(gymSide - root.Position).Magnitude <= 1.6 then break end
				task.wait(0.08)
			end
		end
		if flat(gymSide - root.Position).Magnitude > 2.2 then
			JayPatrol.LogStuck(root.Position, leafId, "leaf-front-not-reached")
			return false
		end
	end
	if token ~= wanderToken then return true end
	-- straight through the leaf centre (the opening is 3.99 wide; going straight keeps him off the jambs)
	JayPatrol.LogStuck(root.Position, leafId, "cross-leaf")
	local t0 = os.clock()
	humanoid:MoveTo(hallSide)
	while token == wanderToken and os.clock() - t0 < 5 do
		if flat(hallSide - root.Position).Magnitude < 1.5 then break end
		task.wait(0.08)
	end
	if flat(hallSide - root.Position).Magnitude < 2.5 then
		JayPatrol.LogStuck(root.Position, leafId, "crossed-to-hallway")
		patrolFailStreak = 0
	else
		JayPatrol.LogStuck(root.Position, leafId, "cross-blocked")
	end
	return true
end

local function wanderLoop(token)
	wanderRunning = true
	-- Drop any room LastSeenPos when returning to idle patrol so Jay heads straight back to hallways
	machine.LastSeenPos = nil
	while token == wanderToken and jay.Parent do
		if not patrolNodes or #patrolNodes == 0 then
			task.wait(0.4)
		elseif gymExitStep(token) then
			-- jaydoorway: guided through the RAC Gym exit this tick
		else
			local nextIdx = nil
			-- WOR-9: if a protected player just spawned near Jay, pick a hallway node away from that spawn
			local repelPos, repelPlayer = protectedSpawnNearJay()
			if repelPos then
				local bestD = flatDist(root.Position, repelPos)
				for i, n in ipairs(patrolNodes) do
					local dSpawn = flatDist(n.pos, repelPos)
					if dSpawn > bestD + 8 and dSpawn >= (Config.JaySpawnSafeRadius or 25) and (n.pos - root.Position).Magnitude < 80 then
						if not nextIdx or dSpawn > bestD then
							nextIdx = i
							bestD = dSpawn
						end
					end
				end
				if nextIdx then
					local dest = patrolNodes[nextIdx].pos
					print(("[JayAI] SpawnGuard: %s is spawn-protected nearby, Jay walks away to hallway node %s (%.1f, %.1f, %.1f)"):format(repelPlayer.Name, patrolNodes[nextIdx].id, dest.X, dest.Y, dest.Z))
				end
			end

			if not nextIdx then
				if currentNodeIdx and patrolNodes[currentNodeIdx] and flat(root.Position - patrolNodes[currentNodeIdx].pos).Magnitude <= 10 then
					nextIdx = JayPatrol.NextNode(patrolNodes, currentNodeIdx, prevNodeIdx, nodeBadUntil, avoidSpawnNode)
				else
					-- Returning from a room/chase/spawn: head to the nearest hallway node
					nextIdx = JayPatrol.NearestNode(patrolNodes, root.Position, nodeBadUntil, nil, avoidSpawnNode)
				end
			end

			if not nextIdx or not patrolNodes[nextIdx] then
				-- patrolfail: every node is on cooldown. Don't idle in place: step toward the nearest hallway
				-- node with a clear corridor (direct MoveTo), else take a recovery step.
				local bestIdx, bestD = nil, math.huge
				for i, n in ipairs(patrolNodes) do
					local d = flat(n.pos - root.Position).Magnitude
					if d > 2.4 and d <= 40 and (not avoidSpawnNode(n.pos)) and corridorClear(n.pos) and d < bestD then bestIdx, bestD = i, d end
				end
				if bestIdx then
					humanoid.WalkSpeed = Config.JayWanderSpeed or 8
					humanoid:MoveTo(patrolNodes[bestIdx].pos)
					task.wait(1.0)
				else
					local escape = recoveryStep()
					if escape then humanoid:MoveTo(escape) end
					task.wait(0.6)
				end
				JayPatrol.LogFailure(string.format(
					"JAYPATROL|stuck|reason=allcooling|pos=%.1f,%.1f,%.1f|repath=%s|mode=%s",
					root.Position.X, root.Position.Y, root.Position.Z, bestIdx and patrolNodes[bestIdx].id or "none", bestIdx and "fallback-direct" or "fallback-step"
				))
			else
				local targetNode = patrolNodes[nextIdx]
				local r, why = walkToNode(targetNode, token)
				if r == "cancel" or token ~= wanderToken then break end
				if r == "arrived" then
					prevNodeIdx = currentNodeIdx
					currentNodeIdx = nextIdx
					patrolFailStreak = 0
					JayPatrol.FlushFailLog()
				else
					-- Stuck watchdog or unreachable node: cooldown this node (failed and stuck alike).
					nodeBadUntil[nextIdx] = os.clock() + (JayPatrol.NODE_COOLDOWN_SECONDS or 45)
					patrolFailStreak += 1
					JayPatrol.LogStuck(root.Position, targetNode.id, tostring(r) .. ":" .. tostring(why or "nil")) -- jaydoorway
					local altIdx = JayPatrol.NearestNode(patrolNodes, root.Position, nodeBadUntil, nextIdx, avoidSpawnNode)
					local altId = (altIdx and patrolNodes[altIdx]) and patrolNodes[altIdx].id or "none"
					local mode = "repath"
					if patrolFailStreak >= (JayPatrol.FAIL_FALLBACK_AFTER or 3) then
						-- patrolfail: several legs in a row failed. Stop spinning: walk straight to the nearest
						-- hallway node that is directly reachable (clear corridor), else take a recovery step.
						local bestIdx, bestD = nil, math.huge
						for i, n in ipairs(patrolNodes) do
							local d = flat(n.pos - root.Position).Magnitude
							if i ~= nextIdx and d > 2.4 and d <= 40 and (not avoidSpawnNode(n.pos)) and corridorClear(n.pos) then
								if d < bestD then bestIdx, bestD = i, d end
							end
						end
						if bestIdx then
							mode = "fallback-direct"
							altIdx, altId = bestIdx, patrolNodes[bestIdx].id
							local goal = patrolNodes[bestIdx].pos
							local t0 = os.clock()
							local p0 = root.Position
							humanoid.WalkSpeed = Config.JayWanderSpeed or 8
							humanoid:MoveTo(goal)
							while token == wanderToken and os.clock() - t0 < 4 do
								if flat(goal - root.Position).Magnitude < 2.4 then break end
								if not corridorClear(goal) then break end
								humanoid:MoveTo(goal)
								task.wait(0.1)
							end
							if flat(goal - root.Position).Magnitude < 2.4 then
								prevNodeIdx = currentNodeIdx
								currentNodeIdx = bestIdx
								patrolFailStreak = 0
							else
								currentNodeIdx = nil
							end
						else
							mode = "fallback-step"
							local escape = recoveryStep()
							if escape then humanoid:MoveTo(escape); task.wait(0.6) end
							currentNodeIdx = nil
						end
						if patrolFailStreak >= (JayPatrol.FAIL_FALLBACK_AFTER or 3) * 3 then
							-- everything keeps failing: clear cooldowns so the patrol can try again later
							table.clear(nodeBadUntil)
							patrolFailStreak = 0
						end
					else
						local escape = recoveryStep()
						if escape then
							humanoid:MoveTo(escape)
							task.wait(0.3)
						end
						currentNodeIdx = nil
					end
					JayPatrol.LogFailure(string.format(
						"JAYPATROL|stuck|reason=%s|why=%s|pos=%.1f,%.1f,%.1f|from=%s|repath=%s|streak=%d|mode=%s",
						tostring(r), tostring(why), root.Position.X, root.Position.Y, root.Position.Z, targetNode.id, altId, patrolFailStreak, mode
					))
					prevNodeIdx = nextIdx
				end
			end
		end
	end
	if token == wanderToken then wanderRunning = false end
end

local function startWander()
	if wanderRunning then return end
	wanderToken += 1
	wanderRunning = true
	local token = wanderToken
	task.spawn(function()
		local ok, err = pcall(wanderLoop, token)
		if not ok then warn("[JayAI] Patrol error:", err) end
		if token == wanderToken then wanderRunning = false end
	end)
end

if Config.JayWanderEnabled then
	task.spawn(function()
		task.wait(2) -- let the map finish loading
		local ok, res = pcall(JayPatrol.ResolveNodes, jay)
		if ok and res then
			patrolNodes = res
		else
			warn("[JayAI] Patrol node resolve failed:", res)
			patrolNodes = {}
		end
	end)
end

local function weightedAttack()
    local slamWeight = math.max(0, Config.AttackChoice.GrabSlam or 0)
    local officeWeight = math.max(0, Config.AttackChoice.OfficeHang or 0)
    local total = slamWeight + officeWeight
    if total <= 0 then return "GrabSlam" end
    return math.random() * total < slamWeight and "GrabSlam" or "OfficeHang"
end

local function tryAttack(player)
	if spawnProtected(player) then return end -- WOR-9
	local _, _, hrp = living(player)
	if not hrp then return end
	if JaySafeZones.blocksHarm(player, root, "tryAttack") then return end -- rbJAYSAFE: safe zone or other floor
	local dist = Vector3.new(hrp.Position.X - root.Position.X, 0, hrp.Position.Z - root.Position.Z).Magnitude
	local now = os.clock()

	-- Seen entering hide → feet drag (even if currently "hiding")
	local hideInfo = PlayerState.getHide(player)
	if hideInfo and hideInfo.Part then
		-- If they are hiding, isCapturable is false — handle via separate scan below
	end

	if dist <= Config.JumpScareDistance and now - machine.LastJumpScare > 6 then
		machine.LastJumpScare = now
		AnimPlayer.play(jay, "Jay_JumpScareApproach")
		Remotes.JumpScare:FireClient(player, "Approach")
	end

	-- Contact attacks
	-- Close enough to catch. A blocked corridor ray used to stop the grab even when Jay was already on top of the player.
	-- WOR-60: catch only within 3.0 studs (HRP to HRP) with a clear chest-to-torso ray. Was dist <= Config.ContactRange (8.5).
	if dist > Attacks.CatchRange and dist <= Config.ContactRange and now - machine.LastGrab >= Config.GrabCooldown then
		Attacks.catchAllowed(jay, player) -- WOR-60: logs JAYCATCH|reject|...|reason=range (throttled)
	end
	if dist <= Attacks.CatchRange and now - machine.LastGrab >= Config.GrabCooldown and Attacks.catchAllowed(jay, player) then
		cancelChase()
		machine.LastGrab = now
		print(("[JayAI] catching %s dist=%.1f"):format(player.Name, dist))
		local choice = weightedAttack()
		if choice == "OfficeHang" then
			machine.State = "Carrying"
			Attacks.officeHang(jay, player)
			local _, hungHum = living(player)
			if hungHum and hungHum.Health > 0 and Config.JayJumpscareOnly and not JaySafeZones.blocksHarm(player, root, "officeHangKill") then -- WOR-40 LOS
				PlayerState.killNow(player, root) -- WOR-40 LOS
				print("[JayAI] killed " .. player.Name)
			end
			machine.State = "Returning"
			task.wait(0.5)
			machine.State = "Chase"
		else
			machine.State = "Attacking"
			Attacks.grabSlam(jay, player)
			local _, victimHum = living(player)
			if victimHum and victimHum.Health > 0 and not JaySafeZones.blocksHarm(player, root, "grabSlamFallbackKill") then -- WOR-40 LOS
				PlayerState.killNow(player, root) -- WOR-40 LOS
				print("[JayAI] killed " .. player.Name)
			end
			machine.State = "Chase"
		end
	end
end

local function scanSeenHiders()
	for _, player in ipairs(Players:GetPlayers()) do
		if PlayerState.isHiding(player) and not spawnProtected(player) then
			local _, _, hrp = living(player)
			local hide = PlayerState.getHide(player)
			if groundFloorCharacter(hrp) and hide and hide.Part and not JaySafeZones.isJaySafe(player) then -- rbJAYSAFE
				local dist = (hrp.Position - root.Position).Magnitude
				if player:GetAttribute("JaySeenEnteringHide") and dist > Config.ContactRange + 4 and dist < Config.LoseInterestRange then
					stopWander()
					pathTo(hide.Part.Position + hide.Part.CFrame.LookVector * 5)
					return true
				end
				-- WOR-60: seen-hider grab also needs <= 3.0 studs (HRP to HRP) and clear LOS (hide spot excluded). Was ContactRange + 4 (12.5).
				-- patrolfail pass: measure to the FRONT of the hide spot, not to the hidden player.
				if player:GetAttribute("JaySeenEnteringHide") and not JaySafeZones.blocksHarm(player, root, "seenHider", hide and (hide.Instance or hide.Part)) and Attacks.hideFrontAllowed(jay, player, hide) then -- WOR-40 LOS
					stopWander()
					machine.State = "Carrying"
					Attacks.feetDragThenOffice(jay, player, hide)
					machine.State = "Chase"
					return true
				end
			end
		end
	end
end

-- rb33 / rb39: Jay stays completely frozen until the blackout boom, when RacIntro (server) sets
-- ReplicatedStorage attribute RacGameStarted = true. Anchored + WalkSpeed 0 held continuously while waiting;
-- both restored cleanly at the exact moment RacGameStarted flips to true.
do
	local startedSignal = ReplicatedStorage:GetAttributeChangedSignal("RacGameStarted")
	if ReplicatedStorage:GetAttribute("RacGameStarted") ~= true then
		local gateT0 = os.clock()
		local wasAnchored, wasSpeed = root.Anchored, humanoid.WalkSpeed
		local holdCF = root.CFrame
		root.Anchored = true
		humanoid.WalkSpeed = 0
		print("JAYGATE|held")
		local released = false
		local conn = startedSignal:Connect(function()
			if ReplicatedStorage:GetAttribute("RacGameStarted") == true then released = true end
		end)
		while not released and ReplicatedStorage:GetAttribute("RacGameStarted") ~= true do
			if root.Parent then
				if not root.Anchored then root.Anchored = true end
				if (root.Position - holdCF.Position).Magnitude > 0.25 then root.CFrame = holdCF end
			end
			if humanoid.Parent and humanoid.WalkSpeed ~= 0 then humanoid.WalkSpeed = 0 end
			task.wait(0.1)
		end
		conn:Disconnect()
		if root.Parent then root.Anchored = false end
		if humanoid.Parent then
			humanoid.PlatformStand = false
			humanoid.WalkSpeed = math.max(wasSpeed, Config.JayWanderSpeed or 8)
		end
		print(string.format("JAYGATE|released|t=%.2f", os.clock() - gateT0))
	end
end

local wasStunned = false
local function isStunned()
	local untilT = jay:GetAttribute("StunnedUntil")
	return typeof(untilT) == "number" and workspace:GetServerTimeNow() < untilT
end

task.spawn(function()
	AnimPlayer.play(jay, "Jay_Idle")
	print("[JayAI] online — state machine running")
	while jay.Parent do
		if machine.State == "Chase" or machine.State == "Returning" then
			if isStunned() then
				wasStunned = true
				cancelChase()
				stopWander()
				humanoid.WalkSpeed = 0
				humanoid:MoveTo(root.Position)
				AnimPlayer.stop(jay, "Jay_Chase")
				AnimPlayer.play(jay, "Jay_Idle")
				task.wait(0.15)
				continue
			elseif wasStunned then
				wasStunned = false
				humanoid.WalkSpeed = Config.JayWanderSpeed or 8
			end
			if scanSeenHiders() then task.wait(Config.PathRecompute); continue end
			-- After the catch grace, a leftover intro shield must not keep the player hidden.
			-- This loop only runs while Jay is chasing, so a real grab is not in progress.
			for _, player in ipairs(Players:GetPlayers()) do
				local char = player.Character
				if player:GetAttribute("RacCatchOpen") == true and char
					and char:GetAttribute("StephanieCaptured") ~= true
					and char:GetAttribute("DanCaptured") ~= true
					and char:GetAttribute("MonsterCaptured") ~= true then
					if char:GetAttribute("RacIntroSetJayCaptured") == true or char:GetAttribute("RacIntroShield") == true or char:GetAttribute("JayCaptured") == true then
						char:SetAttribute("JayCaptured", nil)
						char:SetAttribute("RacIntroSetJayCaptured", nil)
						char:SetAttribute("RacIntroShield", nil)
					end
				end
			end
			if machine.Target and JaySafeZones.isJaySafe(machine.Target) then -- rbJAYSAFE: target reached a safe zone
				machine.Target = nil
				machine.HuntingUntil = nil
			end
			if not machine.Target or not PlayerState.isCapturable(machine.Target) or spawnProtected(machine.Target) then
				machine.Target = pickTarget()
			elseif not JaySafeZones.hasLineOfSight(jay, machine.Target) then -- WOR-40 LOS
				local alt = pickTarget() -- WOR-40 LOS
				if alt and alt ~= machine.Target and JaySafeZones.hasLineOfSight(jay, alt) then -- WOR-40 LOS
					machine.Target = alt -- WOR-40 LOS
				end -- WOR-40 LOS
			end -- WOR-40 LOS
			if not machine.Target then
				for _, player in ipairs(Players:GetPlayers()) do
					local _, _, hrp = living(player)
					if hrp and PlayerState.isCapturable(player) and not spawnProtected(player)
						and not JaySafeZones.isJaySafe(player) -- rbJAYSAFE
						and math.abs(hrp.Position.Y - root.Position.Y) < JaySafeZones.MaxVerticalGap -- rbJAYSAFE: not through a floor
						and JaySafeZones.hasLineOfSight(jay, player) -- WOR-40 LOS
						and (hrp.Position - root.Position).Magnitude <= Config.ContactRange + 1.5
						and JaySight.canAcquire(player, hrp) then -- rbJAYSIGHT
						machine.Target = player
						machine.HuntingUntil = os.clock() + (Config.JayHuntSeconds or 20)
						print("[JayAI] contact target " .. player.Name)
						break
					end
				end
			end
			if not machine.Target and os.clock() - (machine.LastHunt or 0) > 1.5 then
				machine.LastHunt = os.clock()
				local bestLos, bestLosDist -- WOR-40 LOS
				local bestAny, bestAnyDist -- WOR-40 LOS
				local skip = nil
				for _, player in ipairs(Players:GetPlayers()) do
					local char, _, hrp = living(player)
					if not PlayerState.isCapturable(player) then
						skip = "not capturable"
					elseif spawnProtected(player) then
						skip = "spawn protected"
					elseif not groundFloorCharacter(hrp) then
						skip = hrp and string.format("floor y=%.1f", hrp.Position.Y) or "no root"
					elseif JaySafeZones.isJaySafe(player) then -- rbJAYSAFE
						skip = "safe zone"
					elseif hrp and not JaySight.canAcquire(player, hrp) then -- rbJAYSIGHT: outside the player's candle light (or no LOS)
						skip = "outside candle light"
					else
						local d = (hrp.Position - root.Position).Magnitude
						if JaySafeZones.hasLineOfSight(jay, player) then -- WOR-40 LOS
							if not bestLosDist or d < bestLosDist then bestLos, bestLosDist = player, d end -- WOR-40 LOS
						elseif not bestAnyDist or d < bestAnyDist then -- WOR-40 LOS
							bestAny, bestAnyDist = player, d -- WOR-40 LOS
						end -- WOR-40 LOS
					end
				end
				local best, bestDist = bestLos or bestAny, bestLos and bestLosDist or bestAnyDist -- WOR-40 LOS
				if best then
					machine.Target = best
					machine.HuntingUntil = os.clock() + (Config.JayHuntSeconds or 14)
					print(("[JayAI] hunting %s dist=%.1f"):format(best.Name, bestDist))
				elseif skip and os.clock() - (machine.LastSkipLog or 0) > 4 then
					machine.LastSkipLog = os.clock()
					print("[JayAI] no target: " .. skip)
				end
			end
			-- Keep chasing a living player. Losing sight is not a reason to give up.
			if machine.Target and (not PlayerState.isCapturable(machine.Target) or not living(machine.Target)) then
				machine.Target = nil
				machine.HuntingUntil = nil
			end

			if root.Anchored and machine.State ~= "Attacking" and machine.State ~= "Carrying" then
				root.Anchored = false
			end
			if os.clock() - (machine.LastStatus or 0) > 5 then
				machine.LastStatus = os.clock()
				print(("[JayAI] state=%s target=%s pos=%.1f,%.1f,%.1f speed=%.1f"):format(
					machine.State,
					machine.Target and machine.Target.Name or "-",
					root.Position.X, root.Position.Y, root.Position.Z,
					humanoid.WalkSpeed
				))
			end

			if machine.Target then
				local _, _, hrp = living(machine.Target)
				if hrp then
					stopWander()
					machine.LastSeenPos = hrp.Position
					machine.LastSeenTime = os.clock()
					AnimPlayer.stop(jay, "Jay_Idle")
					AnimPlayer.play(jay, "Jay_Chase")
					local velocity=hrp.AssemblyLinearVelocity
					local lead=Vector3.new(velocity.X,0,velocity.Z)*(Config.JayPredictionSeconds or .2)
					if lead.Magnitude>5 then lead=lead.Unit*5 end
					local predicted=hrp.Position+lead
					if humanoid.WalkSpeed < (Config.ChaseSpeed or 20) then
						humanoid.WalkSpeed = Config.ChaseSpeed or 20
					end
					pathTo(corridorClear(predicted) and predicted or hrp.Position)
					tryAttack(machine.Target)
				end
			else
				cancelChase()
				AnimPlayer.stop(jay, "Jay_Chase")
				AnimPlayer.play(jay, "Jay_Idle")
				if Config.JayWanderEnabled then
					startWander()
				else
					humanoid.WalkSpeed = Config.JayWanderSpeed or 8 -- WOR-8: no running when he sees nobody
				end
			end
		end
		task.wait(Config.PathRecompute)
	end
end)
