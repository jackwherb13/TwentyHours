--[[
	Script: DanAI
	Place in: ServerScriptService.20HoursDan.DanAI

	Dan continuously patrols Floor 2 waypoints, detects the hunt target,
	chases, lifts caught players overhead, walks to EchoBike and seats them.

	Requires (Workspace):
	  - Model "Dan" (Humanoid, HumanoidRootPart, preferably R15 UpperTorso)
	  - Folder "PatrolWaypoints" (Parts marking second-floor route)
	  - Model/VehicleSeat "EchoBike"
	Optional on Dan: Attachment "OutstretchedHands" for camera look-at.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("20HoursDan")
local Config = require(Shared:WaitForChild("Config"))
local HuntTarget = require(Shared:WaitForChild("HuntTarget"))
local PathUtil = require(Shared:WaitForChild("PathUtil"))
local SoundUtil = require(Shared:WaitForChild("SoundUtil"))
local Vision = require(Shared:WaitForChild("Vision"))
local AnimUtil = require(Shared:WaitForChild("AnimUtil"))

local Remotes = Shared:WaitForChild("Remotes")
local FocusDanHands = Remotes:WaitForChild(Config.Remotes.FocusDanHands)
local EndFocusDanHands = Remotes:WaitForChild(Config.Remotes.EndFocusDanHands)
local StartBlackout = Remotes:WaitForChild(Config.Remotes.StartBlackout)
local BikeSting = Remotes:WaitForChild(Config.Remotes.BikeSting)
local SetControlsEnabled = Remotes:WaitForChild(Config.Remotes.SetControlsEnabled)

-- ── Resolve Studio instances (Gabe: rename via Config.Workspace) ────────────
local function waitModel(name: string): Model
	local m = Workspace:WaitForChild(name, 60)
	assert(m and m:IsA("Model"), "[DanAI] Missing Workspace." .. name .. " Model — rename in Config or Studio")
	return m :: Model
end

local dan = waitModel(Config.Workspace.DanModel)
local danHumanoid = dan:WaitForChild("Humanoid") :: Humanoid
local danRoot = dan:WaitForChild("HumanoidRootPart") :: BasePart

local waypointsFolder = Workspace:WaitForChild(Config.Workspace.PatrolWaypointsFolder, 60)
assert(waypointsFolder, "[DanAI] Missing Workspace." .. Config.Workspace.PatrolWaypointsFolder)

local echoBike = Workspace:WaitForChild(Config.Workspace.EchoBike, 60)
assert(echoBike, "[DanAI] Missing Workspace." .. Config.Workspace.EchoBike)

danHumanoid.WalkSpeed = Config.DanWalkSpeed
Vision.DisableJump(danHumanoid)

-- Wait briefly for Appearance.server.lua to finish styling (non-fatal)
do
	local deadline = os.clock() + 8
	while not dan:GetAttribute("AppearanceReady") and os.clock() < deadline do
		task.wait(0.1)
	end
end

local danAnim = AnimUtil.Attach(dan, Config.Animations)

-- Attribute so Interns / other scripts can find Dan
dan:SetAttribute("IsDan", true)

local state = {
	busy = false, -- catching / bike sequence
	chasing = false,
	waypointIndex = 1,
}

local function getWaypoints(): { BasePart }
	local parts = {}
	for _, child in waypointsFolder:GetChildren() do
		if child:IsA("BasePart") then
			table.insert(parts, child)
		end
	end
	table.sort(parts, function(a, b)
		return a.Name < b.Name
	end)
	return parts
end

-- ── Second-floor lock ───────────────────────────────────────────────────────
local floorMinY, floorMaxY
do
	local ys = { danRoot.Position.Y }
	for _, p in getWaypoints() do
		table.insert(ys, p.Position.Y)
	end
	floorMinY, floorMaxY = math.huge, -math.huge
	for _, y in ys do
		floorMinY = math.min(floorMinY, y)
		floorMaxY = math.max(floorMaxY, y)
	end
	local margin = Config.DanFloorYMargin or 6
	floorMinY -= margin
	floorMaxY += margin
	-- PathUtil throws out any path that dips below this (never go to floor 1)
	if Config.DanStayOnFloor ~= false then
		dan:SetAttribute("DanFloorMinY", floorMinY)
	end
end

local function onDanFloor(pos: Vector3): boolean
	if Config.DanStayOnFloor == false then
		return true
	end
	return pos.Y >= floorMinY and pos.Y <= floorMaxY
end

local function distance(a: Vector3, b: Vector3): number
	return (a - b).Magnitude
end

local function getBikeSeat(): Seat | VehicleSeat?
	if echoBike:IsA("Seat") or echoBike:IsA("VehicleSeat") then
		return echoBike :: any
	end
	local seat = echoBike:FindFirstChildWhichIsA("VehicleSeat", true)
		or echoBike:FindFirstChildWhichIsA("Seat", true)
	return seat
end

local function getBikeMountCFrame(): CFrame
	local seat = getBikeSeat()
	if seat then
		return seat.CFrame * CFrame.new(0, 2, 0)
	end
	if echoBike:IsA("Model") and echoBike.PrimaryPart then
		return echoBike.PrimaryPart.CFrame * CFrame.new(0, 3, 0)
	end
	local part = echoBike:FindFirstChildWhichIsA("BasePart", true)
	if part then
		return part.CFrame * CFrame.new(0, 3, 0)
	end
	return danRoot.CFrame
end

local function setPlayerControls(player: Player, enabled: boolean)
	SetControlsEnabled:FireClient(player, enabled)
end

local rbDanAfterCatch: () -> ()
local fmtV: (Vector3) -> string
local standOffset: number?
local recordStanding: () -> ()
local keepStanding: (string) -> ()
local ownByServer: () -> boolean
local nav: any
-- rbDAN: after the catch sequence finishes, Dan is beside the EchoBike (DanCarry teleports
-- him there after the lift). If he is not, teleport him there now, then resume patrol.
local bikeSpot: Vector3? = nil
local function bikeBesideSpot(): Vector3?
	local seat = getBikeSeat()
	if not seat then
		return bikeSpot
	end
	local ignore = PathUtil.CharacterIgnoreList({ dan, waypointsFolder })
	local goals = PathUtil.BikeApproachPoints(echoBike, seat, ignore, 3.25)
	local minY = dan:GetAttribute("DanFloorMinY")
	for _, g in goals do
		if (not minY or g.Y >= minY) and not (PathUtil.InsideStairZone and PathUtil.InsideStairZone(g + Vector3.new(0, 1, 0))) then
			return g
		end
	end
	return goals[1] or bikeSpot
end
local function zeroDanVelocity()
	for _, p in dan:GetDescendants() do
		if p:IsA("BasePart") and not p.Anchored then
			p.AssemblyLinearVelocity = Vector3.zero
			p.AssemblyAngularVelocity = Vector3.zero
		end
	end
end
rbDanAfterCatch = function()
	ownByServer()
	nav:Reset()
	danHumanoid:MoveTo(danRoot.Position)
	local spot = bikeBesideSpot()
	local from = danRoot.Position
	if spot then
		bikeSpot = spot
		local flat = Vector3.new(spot.X - from.X, 0, spot.Z - from.Z).Magnitude
		if flat > 4 then
			local stand = standOffset or ((danHumanoid.HipHeight > 0 and danHumanoid.HipHeight or 2) + danRoot.Size.Y / 2)
			local at = spot + Vector3.new(0, stand + 0.1, 0)
			local seat = getBikeSeat()
			local face = seat and Vector3.new(seat.Position.X, at.Y, seat.Position.Z) or nil
			local targetRoot = if face and (face - at).Magnitude > 0.1 then CFrame.lookAt(at, face) else CFrame.new(at) * danRoot.CFrame.Rotation
			dan:PivotTo(targetRoot * danRoot.CFrame:ToObjectSpace(dan:GetPivot()))
			zeroDanVelocity()
			danHumanoid:MoveTo(danRoot.Position)
			print(string.format("DANCATCH|teleport|bike=%s|from=%s|phase=after", fmtV(danRoot.Position), fmtV(from)))
		end
	end
	keepStanding("after catch")
end

--[[
	Dan catch → overhead lift → carry (rbDAN: teleport to EchoBike) → lower onto EchoBike.
]]
local danCatchLineClear: (Model) -> (boolean, string?) -- dancatch: defined below
local DAN_CATCH_RANGE: number -- dancatch: defined below
local function catchAndBikeSequence(player: Player, character: Model)
    if state.busy or character:GetAttribute("MonsterCaptured") or player:GetAttribute("DanControlsLocked") then return end
    if (player:GetAttribute("DanCatchImmuneUntil") or 0)>Workspace:GetServerTimeNow() then return end
    -- dancatch: re-check 3.0 studs + LOS right before the catch starts (no second ok log)
    local catchRoot=character:FindFirstChild("HumanoidRootPart") :: BasePart?
    if not catchRoot or (catchRoot.Position-danRoot.Position).Magnitude>DAN_CATCH_RANGE or not danCatchLineClear(character) then return end
    state.busy=true;state.chasing=false
    local ok,err=pcall(function()
        local carried,reason=require(Shared:WaitForChild("DanCarry")).Run(dan,player,character,echoBike,SetControlsEnabled,Config)
        if not carried then warn("[DanCarry]",reason) end
    end)
    state.busy=false
    danAnim:Play("Idle")
    if not ok then warn("[DanCarry]",err) end
    -- rbDAN: the catch sequence is over. Dan must be beside the EchoBike; if he is not
    -- (carry cancelled), teleport him there. Then hand back to normal patrol.
    rbDanAfterCatch()
end

--[[
	Called by InternSystem when escort arrives near Dan with outstretched hands.
]]
local function onEscortArriveNearDan(player: Player)
	FocusDanHands:FireClient(player, dan, Config.CameraTweenSeconds, Config.CameraFOV)
end

-- InternSystem fires these Bindables (created by RemotesBootstrap)
local escortArrive = Shared:WaitForChild("EscortArriveNearDan") :: BindableEvent
escortArrive.Event:Connect(function(player: Player)
	if player and player:IsA("Player") then
		onEscortArriveNearDan(player)
	end
end)

local endEscortFocus = Shared:WaitForChild("EndEscortFocus") :: BindableEvent
endEscortFocus.Event:Connect(function(player: Player)
	if player and player:IsA("Player") then
		EndFocusDanHands:FireClient(player)
	end
end)

-- ── dancatch (Gabe, Dec 23 2026 6:37 PM): Dan catches like Jay ──────────────
-- Same rule as Jay's Attacks.catchAllowed (WOR-60): root to root <= 3.0 studs AND a clear ray
-- from Dan's chest (root + 1.5 Y) to the player's torso. Characters, Dan's own model and dropped
-- items are ignored; any CanCollide, non-transparent part blocks; door leaves / closed gates always
-- block unless open. Was Config.CatchRadius (4.5), distance only, no line of sight.
DAN_CATCH_RANGE = 3.0
local danCatchRejectLogAt = 0
local function danCatchRejectLog(dist: number, reason: string)
	local now = os.clock()
	if now - danCatchRejectLogAt >= 2 then
		danCatchRejectLogAt = now
		print(string.format("DANCATCH|reject|dist=%.2f|reason=%s", dist, reason))
	end
end
local function danCatchPanelOpen(part: Instance): boolean
	if part:GetAttribute("IsOpen") == true or part:GetAttribute("Open") == true then return true end
	local parent = part.Parent
	if parent and parent ~= Workspace and (parent:GetAttribute("IsOpen") == true or parent:GetAttribute("Open") == true) then return true end
	for _, inst in { part, parent } do
		if inst and inst ~= Workspace then
			for _, c in inst:GetDescendants() do
				if c:IsA("ProximityPrompt") and c.ActionText == "Close" then return true end
			end
		end
	end
	return false
end
local function danCatchIsBarrier(part: Instance): boolean
	local n = part.Name:lower()
	if n:find("door", 1, true) or n:find("gate", 1, true) or n:find("slab", 1, true) or n:find("leaf", 1, true) then return true end
	for _, c in part:GetChildren() do
		if c:IsA("ProximityPrompt") and (c.Name == "DoorPrompt" or c.Name == "RacDoorPrompt") then return true end
	end
	local p = part.Parent
	if p and p:IsA("Model") then
		local pn = p.Name:lower()
		if pn:find("door", 1, true) or pn:find("gate", 1, true) then return true end
		for _, c in p:GetChildren() do
			if c:IsA("ProximityPrompt") and (c.Name == "DoorPrompt" or c.Name == "RacDoorPrompt") then return true end
		end
	end
	return false
end
function danCatchLineClear(character: Model): (boolean, string?)
	local hrp = character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not hrp then return false, "noRoot" end
	local torso = (character:FindFirstChild("UpperTorso") or character:FindFirstChild("Torso") or hrp) :: BasePart
	local origin = danRoot.Position + Vector3.new(0, 1.5, 0)
	local dir = torso.Position - origin
	if dir.Magnitude < 0.05 then return true, nil end
	local exclude: { Instance } = { dan, character }
	for _, p in Players:GetPlayers() do
		if p.Character and p.Character ~= character then table.insert(exclude, p.Character) end
	end
	for _, nm in { "RacDroppedItems", "RacDropped" } do
		local d = Workspace:FindFirstChild(nm)
		if d then table.insert(exclude, d) end
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.IgnoreWater = true
	for _ = 1, 16 do
		params.FilterDescendantsInstances = exclude
		local hit = Workspace:Raycast(origin, dir, params)
		if not hit then return true, nil end
		local inst = hit.Instance
		if inst:IsA("BasePart") then
			if danCatchIsBarrier(inst) then
				if not danCatchPanelOpen(inst) then return false, inst:GetFullName() end
			elseif inst.CanCollide and inst.Transparency < 0.99 then
				return false, inst:GetFullName()
			end
		end
		table.insert(exclude, inst)
	end
	return false, "tooManyParts"
end
-- Full catch gate for Dan. Logs DANCATCH|dist|los=ok on a pass, rejects at most once every 2 s.
local function danCatchAllowed(player: Player, character: Model, root: BasePart): boolean
	local dist = (root.Position - danRoot.Position).Magnitude
	if dist > DAN_CATCH_RANGE then
		-- only report near misses (inside the old 4.5 catch radius), not every chase
		if dist <= (Config.CatchRadius or 4.5) then
			danCatchRejectLog(dist, "range")
		end
		return false
	end
	local clear, blocker = danCatchLineClear(character)
	if not clear then
		danCatchRejectLog(dist, "los:" .. tostring(blocker))
		return false
	end
	print(string.format("DANCATCH|dist=%.2f|los=ok|%s", dist, player.Name))
	return true
end

local function catchable(player: Player?, character: Model?, root: BasePart?): boolean
	if not player or not character or not root then
		return false
	end
	if character:GetAttribute("MonsterCaptured") or player:GetAttribute("DanControlsLocked") then
		return false
	end
	if (player:GetAttribute("DanCatchImmuneUntil") or 0) > Workspace:GetServerTimeNow() then
		return false
	end
	local hum = character:FindFirstChildOfClass("Humanoid")
	if not hum or hum.Health <= 0 then
		return false
	end
	return onDanFloor(root.Position)
end

local function tryCatchNearby()
	if state.busy then
		return
	end
	local character = HuntTarget.GetHuntCharacter(danRoot.Position)
	local root = HuntTarget.GetRootPart(character)
	local player = HuntTarget.GetHuntPlayer(danRoot.Position)
	if not catchable(player, character, root) then
		return
	end
	if danCatchAllowed(player :: Player, character :: Model, root :: BasePart) then -- dancatch: 3.0 studs + LOS
		state.chasing = false
		task.spawn(catchAndBikeSequence, player :: Player, character :: Model)
	end
end

-- ── rbDAN (Gabe, Dec 23 2026): server ownership, standing height, move log ──
fmtV = function(p: Vector3): string
	return string.format("%.1f,%.1f,%.1f", p.X, p.Y, p.Z)
end

-- Dan must be simulated by the server. DanGround only does this for the root, and only
-- if it is unanchored; the intro freeze anchors the root first, so it was skipped.
local ownerState = "unknown"
ownByServer = function(): boolean
	local all = true
	for _, p in dan:GetDescendants() do
		if p:IsA("BasePart") and not p.Anchored then
			local ok = pcall(function()
				if p:CanSetNetworkOwnership() then
					if p:GetNetworkOwner() ~= nil then
						p:SetNetworkOwner(nil)
					end
				else
					all = false
				end
			end)
			if not ok then
				all = false
			end
		end
	end
	ownerState = if all then "server" else "mixed"
	return all
end

local function ownerText(): string
	local ok, o = pcall(function()
		return danRoot:GetNetworkOwner()
	end)
	if not ok then
		return "unknown"
	end
	return if o == nil then "server" else "client:" .. o.Name
end

-- Standing root height above the floor, as placed in Studio (root Y 15.53, deck 12.27).
standOffset = nil
local standHip: number? = nil
local function floorBelow(pos: Vector3): Vector3?
	local ignore = PathUtil.CharacterIgnoreList({ dan, waypointsFolder })
	return (PathUtil.GroundPoint(pos, ignore, 1, 12))
end
recordStanding = function()
	local f = floorBelow(danRoot.Position)
	if f then
		standOffset = danRoot.Position.Y - f.Y
		standHip = danHumanoid.HipHeight
		dan:SetAttribute("DanStandOffset", standOffset)
	end
end

-- If Dan's root sank toward the floor (root Y ~12.9 vs 15.5 standing), stand him back up.
local sinkFixes = 0
keepStanding = function(why: string)
	if state.busy or not standOffset or danRoot.Anchored then
		return
	end
	if danHumanoid.Sit or danHumanoid.PlatformStand then
		danHumanoid.Sit = false
		danHumanoid.PlatformStand = false
	end
	if standHip and standHip > 0 and math.abs(danHumanoid.HipHeight - standHip) > 0.05 then
		print(string.format("DANMOVE|hip|%.2f->%.2f|%s", danHumanoid.HipHeight, standHip, why))
		danHumanoid.HipHeight = standHip
	end
	local f = floorBelow(danRoot.Position)
	if not f or not onDanFloor(danRoot.Position) then
		return
	end
	local want = f.Y + standOffset
	if danRoot.Position.Y < want - 0.8 then
		local before = danRoot.Position
		local up = Vector3.new(0, want + 0.05 - before.Y, 0)
		dan:PivotTo(dan:GetPivot() + up)
		for _, p in dan:GetDescendants() do
			if p:IsA("BasePart") and not p.Anchored then
				p.AssemblyLinearVelocity = Vector3.zero
				p.AssemblyAngularVelocity = Vector3.zero
			end
		end
		sinkFixes += 1
		print(string.format("DANMOVE|unsink|%s|from=%s|to=%s|hip=%.2f|floor=%.2f", why, fmtV(before), fmtV(danRoot.Position), danHumanoid.HipHeight, f.Y))
	end
end

-- ── Brain: one loop, one navigator (no overlapping move tasks) ─────────────
nav = PathUtil.NewNavigator(danHumanoid, danRoot, {})
local TICK = 0.08
local LOSE_SIGHT_GRACE = Config.ChaseLoseSightGrace or 2.5
local mode = "Patrol" -- "Patrol" | "Chase" | "Busy"
local animState = nil
local function setAnim(name: string)
	if animState ~= name then
		animState = name
		danAnim:Play(name)
	end
end

local chase = { lastSeen = 0, lastKnown = nil :: Vector3?, noPath = 0, stuck = 0 }
local patrol = { pauseUntil = 0, planFails = 0, stuck = 0, since = os.clock(), lastNoPath = 0, lastLog = 0, index = -1 }
-- rbDAN: progress watchdog (catches a silent stand-still whatever the navigator reports)
patrol.bestDist = math.huge
patrol.progressAt = os.clock()
patrol.direct = false
local NOPROGRESS_DIRECT = 3 -- s without getting closer: try a clear straight walk
local NOPROGRESS_SKIP = 7 -- s without getting closer: go to the next waypoint
local mv = { repaths = 0, lastPlanCount = 0, stuckSince = nil :: number?, lastSummary = 0, lastPlanAt = nil :: number? }

-- Patrol parts can float or be solid: path to the floor under each one instead.
local groundCache: { [BasePart]: Vector3 } = {}
local function patrolGoal(wp: BasePart): Vector3
	local g = groundCache[wp]
	if g then
		return g
	end
	local ignore = PathUtil.CharacterIgnoreList({ dan, waypointsFolder })
	local floor = PathUtil.GroundPoint(wp.Position, ignore, 2, 14)
	-- Path goals sit at standing height. A point on the floor slab itself comes back NoPath.
	local stand = (danHumanoid.HipHeight > 0 and danHumanoid.HipHeight or 2) + danRoot.Size.Y / 2
	g = (floor or wp.Position) + Vector3.new(0, stand, 0)
	groundCache[wp] = g
	return g
end

-- A stair zone must never sit on floor-2 spots Dan needs (route, spawn, bike).
task.spawn(function()
	local t = 0
	while not Workspace:GetAttribute("DanStairZonesReady") and t < 15 do
		t += task.wait(0.25)
	end
	local pts = { danRoot.Position, danRoot.Position - Vector3.new(0, 2.5, 0) }
	for _, wp in getWaypoints() do
		local g = patrolGoal(wp)
		table.insert(pts, g + Vector3.new(0, 1, 0))
		table.insert(pts, wp.Position)
	end
	local seat = getBikeSeat()
	if seat then
		table.insert(pts, seat.Position)
	end
	local n = PathUtil.ClearStairZonesAt(pts)
	print(string.format("[DanAI] Patrol route checked: %d waypoints, %d stray stair zones removed", #getWaypoints(), n))
end)

local function startChase(root: BasePart)
	mode = "Chase"
	state.chasing = true
	chase.lastSeen = os.clock()
	chase.lastKnown = root.Position
	chase.noPath = 0
	chase.stuck = 0
	danHumanoid.WalkSpeed = Config.DanChaseSpeed
	nav:Reset()
	setAnim("Run")
end

local function endChase()
	mode = "Patrol"
	state.chasing = false
	danHumanoid.WalkSpeed = Config.DanWalkSpeed
	nav:Reset()
	patrol.pauseUntil = os.clock() + 0.6 -- brief "lost you" beat
	patrol.index = -1 -- restart failure counters for the current waypoint
	setAnim("Idle")
end

local function chaseTick(points)
	local player = HuntTarget.GetHuntPlayer(danRoot.Position)
	local character = HuntTarget.GetHuntCharacter(danRoot.Position)
	local root = HuntTarget.GetRootPart(character)
	if not catchable(player, character, root) or not onDanFloor(danRoot.Position) then
		endChase() -- never follow anyone off the second floor
		return
	end
	root = root :: BasePart
	local dist = distance(danRoot.Position, root.Position)
	if dist <= DAN_CATCH_RANGE and danCatchAllowed(player :: Player, character :: Model, root) then -- dancatch: 3.0 studs + LOS
		state.chasing = false
		task.spawn(catchAndBikeSequence, player :: Player, character :: Model)
		return
	end
	local now = os.clock()
	local seen = dist <= Vision.ChaseRange() and Vision.CanSee(danRoot, root, Vision.ChaseRange(), true)
	if seen then
		chase.lastSeen = now
		chase.lastKnown = root.Position
	elseif dist > Vision.ChaseRange() or now - chase.lastSeen > LOSE_SIGHT_GRACE then
		endChase()
		return
	end
	-- While he can see you he goes for you; for a moment after losing sight he
	-- heads to where you were last seen.
	local goal = seen and root.Position or chase.lastKnown
	local st = nav:Step({ goal :: Vector3 }, {
		arrive = seen and 1 or 2.5,
		arriveY = 5,
		directRange = 16,
		replanInterval = Config.PathRecomputeInterval or 0.35,
		replanMove = 2,
		ring = true,
	})
	if st == "arrived" and not seen then
		endChase() -- reached last-known spot, nobody there
	elseif st == "nopath" then
		if nav.noPath > chase.noPath then
			chase.noPath = nav.noPath
			if chase.noPath == 1 then
				print("[DanAI] Chase: no route -", tostring(nav.lastReason))
			end
		end
		if chase.noPath >= 5 then
			endChase() -- no floor-2 route to them at all
		end
	elseif st == "stuck" then
		chase.stuck += 1
		if chase.stuck >= 3 then
			endChase()
		end
	elseif st == "moving" and nav.noPath == 0 then
		chase.noPath = 0
	end
end

-- ── rbPATROL (Gabe, Dec 23 2026): hallway patrol in the style of Jay's JayPatrol ──
-- Floor-2 hallway centreline nodes (deck Y ~12.27). Listed, then checked and snapped at
-- runtime: floor-2 height, not in a stair zone, standing room clear. Lockers / props that
-- were moved later are caught by the clearance check, and a node is re-checked when picked.
local HALL_NODES = {
	-- North hall (carry route Z 43.5, X -5..119.5), extended to the west end
	{ id = "N_W20", hall = "North", x = -20, z = 43.5 },
	{ id = "N_W10", hall = "North", x = -10, z = 43.5 },
	{ id = "N_00", hall = "North", x = 0, z = 43.5 },
	{ id = "N_10", hall = "North", x = 10, z = 43.5 },
	{ id = "N_20", hall = "North", x = 20, z = 43.5 },
	{ id = "N_30", hall = "North", x = 30, z = 43.5 },
	{ id = "N_40", hall = "North", x = 40, z = 43.5 },
	{ id = "N_50", hall = "North", x = 50, z = 43.5 },
	{ id = "N_60", hall = "North", x = 60, z = 43.5 },
	{ id = "N_70", hall = "North", x = 70, z = 43.5 },
	{ id = "N_80", hall = "North", x = 80, z = 43.5 },
	{ id = "N_90", hall = "North", x = 90, z = 43.5 },
	{ id = "N_100", hall = "North", x = 100, z = 43.5 },
	{ id = "N_110", hall = "North", x = 110, z = 43.5 },
	{ id = "N_E119", hall = "North", x = 119.5, z = 43.5 },
	-- East hall (carry route X 119.5, Z 43.5..16) and its south continuation past the bike
	{ id = "E_36", hall = "East", x = 119.5, z = 36 },
	{ id = "E_28", hall = "East", x = 119.5, z = 28 },
	{ id = "E_20", hall = "East", x = 119.5, z = 20 },
	{ id = "E_16", hall = "East", x = 119.5, z = 16 },
	{ id = "E_08", hall = "East", x = 119.5, z = 8 },
	{ id = "E_00", hall = "East", x = 119.5, z = 0 },
	{ id = "E_S06", hall = "East", x = 119.5, z = -6 },
	-- South hall (Dan's spawn / EchoBike side, Z ~ -11..-8)
	{ id = "S_147", hall = "South", x = 147, z = -11 },
	{ id = "S_140", hall = "South", x = 140, z = -11 },
	{ id = "S_132", hall = "South", x = 132, z = -11 },
	{ id = "S_124", hall = "South", x = 124, z = -11 },
	{ id = "S_112", hall = "South", x = 112, z = -11 },
	{ id = "S_104", hall = "South", x = 104, z = -8 },
	{ id = "S_92", hall = "South", x = 92, z = -8 },
	{ id = "S_80", hall = "South", x = 80, z = -8 },
	{ id = "S_68", hall = "South", x = 68, z = -8 },
	{ id = "S_56", hall = "South", x = 56, z = -8 },
	-- West hall (X ~ -18, north hall down to the south-west)
	{ id = "W_36", hall = "West", x = -18, z = 36 },
	{ id = "W_28", hall = "West", x = -18, z = 28 },
	{ id = "W_20", hall = "West", x = -18, z = 20 },
	{ id = "W_12", hall = "West", x = -18, z = 12 },
	{ id = "W_04", hall = "West", x = -18, z = 4 },
	{ id = "W_S04", hall = "West", x = -18, z = -4 },
	-- Middle aisle between the north and south halls
	{ id = "C_32", hall = "Middle", x = 90, z = 32 },
	{ id = "C_22", hall = "Middle", x = 90, z = 22 },
	{ id = "C_10", hall = "Middle", x = 90, z = 10 },
}
local NODE_COOLDOWN = 45 -- s a failed / unreachable node is skipped
local WATCHDOG_SECONDS = 5 -- barely moving this long -> re-pick
local WATCHDOG_MIN_MOVE = 1.5 -- studs
local LEG_TIMEOUT = 40 -- s to reach one node before it counts as failed
-- danstall (Gabe, Dec 23 2026): Dan stood still up to 33.7 s near the east hall while the
-- per-leg watchdog kept re-picking. Idle this long with < STALL_MIN_MOVE studs of movement -> act.
local STALL_SECONDS = 3.5
local STALL_MIN_MOVE = 2 -- studs
local STALL_LEG_MIN = 8 -- recover legs go to a node at least this far (never one already "arrived")
local STALL_LEG_MAX = 45
local STALL_TELE_MIN = 10 -- teleport escape: node at least this far, at most this far
local STALL_TELE_MAX = 60
local SNAP_OFFSETS = {
	{ 0, 0 }, { 1.5, 0 }, { -1.5, 0 }, { 0, 1.5 }, { 0, -1.5 },
	{ 3, 0 }, { -3, 0 }, { 0, 3 }, { 0, -3 },
}

type HallNode = { id: string, hall: string, floor: Vector3, goal: Vector3, visitedAt: number, visits: number }
local hp = {
	nodes = {} :: { HallNode },
	built = false,
	target = nil :: number?,
	recover = false,
	legStart = 0,
	lastNoPath = 0,
	planFails = 0,
	direct = false,
	bestDist = math.huge,
	progressAt = 0,
	wdPos = nil :: Vector3?,
	wdAt = 0,
	pauseUntil = 0,
	lastRecoverAt = 0,
	recoverFails = 0,
	visited = 0,
	failed = 0,
	lastSummary = os.clock(),
	lastPickLog = 0,
	-- danstall: idle clock that survives re-picks / recover legs (startLeg resets the others)
	stallPos = nil :: Vector3?,
	stallAt = 0,
	stallStrikes = 0,
	stallTickAt = 0,
	stallLogAt = 0,
	stallTele = {} :: { [number]: boolean },
	stallTeleported = false,
}

local function flatDist(a: Vector3, b: Vector3): number
	return Vector3.new(a.X - b.X, 0, a.Z - b.Z).Magnitude
end

local function inStair(p: Vector3): boolean
	return PathUtil.InsideStairZone ~= nil and PathUtil.InsideStairZone(p + Vector3.new(0, 1, 0))
end

-- Floor-2 standing spot near (x, z), or nil with a reason.
local function checkNodeSpot(x: number, z: number): (Vector3?, string)
	local ignore = PathUtil.CharacterIgnoreList({ dan, waypointsFolder })
	local why = "no floor"
	for _, o in SNAP_OFFSETS do
		local probe = Vector3.new(x + o[1], 13.5, z + o[2])
		local f = PathUtil.GroundPoint(probe, ignore, 2, 6)
		if f then
			if f.Y < floorMinY + 2 or f.Y > floorMaxY - 2 or not onDanFloor(f + Vector3.new(0, 3, 0)) then
				why = "not floor 2"
			elseif inStair(f) then
				why = "stair zone"
			elseif not PathUtil.IsSpotClear(f, ignore, 1.6, 5.5) then
				why = "blocked"
			else
				return f, "ok"
			end
		end
	end
	return nil, why
end

local function buildHallNodes()
	if hp.built then
		return
	end
	hp.built = true
	local halls: { [string]: number } = {}
	local dropped = 0
	for _, raw in HALL_NODES do
		local f, why = checkNodeSpot(raw.x, raw.z)
		if f then
			local stand = standOffset or ((danHumanoid.HipHeight > 0 and danHumanoid.HipHeight or 2) + danRoot.Size.Y / 2)
			table.insert(hp.nodes, {
				id = raw.id,
				hall = raw.hall,
				floor = f,
				goal = f + Vector3.new(0, stand, 0),
				visitedAt = -1e9,
				visits = 0,
			})
			halls[raw.hall] = (halls[raw.hall] or 0) + 1
			if flatDist(f, Vector3.new(raw.x, f.Y, raw.z)) > 0.5 then
				print(string.format("DANPATROL|nudge|node=%s|to=%s", raw.id, fmtV(f)))
			end
		else
			dropped += 1
			print(string.format("DANPATROL|drop|node=%s|at=%.1f,%.1f|why=%s", raw.id, raw.x, raw.z, why))
		end
	end
	local parts = {}
	for _, h in { "North", "East", "South", "West", "Middle" } do
		table.insert(parts, h .. "=" .. tostring(halls[h] or 0))
	end
	print(string.format("DANPATROL|nodes=%d|listed=%d|dropped=%d|%s", #hp.nodes, #HALL_NODES, dropped, table.concat(parts, ",")))
end

local coolUntil: { [number]: number } = {}
local function cooling(i: number, now: number): boolean
	return (coolUntil[i] or 0) > now
end
local function coolCount(now: number): number
	local n = 0
	for i in hp.nodes do
		if cooling(i, now) then
			n += 1
		end
	end
	return n
end

local function nodeName(): string
	local t = hp.target
	return if t and hp.nodes[t] then hp.nodes[t].id else "none"
end

local function startLeg(i: number, now: number, why: string)
	hp.target = i
	hp.legStart = now
	hp.lastNoPath = nav.noPath
	hp.planFails = 0
	hp.direct = false
	hp.bestDist = math.huge
	hp.progressAt = now
	hp.wdPos = danRoot.Position
	hp.wdAt = now
	nav:Reset()
	print(string.format("DANPATROL|pick|node=%s|hall=%s|why=%s|pos=%s|dist=%.1f", hp.nodes[i].id, hp.nodes[i].hall, why, fmtV(danRoot.Position), flatDist(danRoot.Position, hp.nodes[i].floor)))
end

-- Weighted random: farther and less recently visited nodes are preferred. Never a cooling node.
local function pickTarget(now: number, why: string): boolean
	local pos = danRoot.Position
	local cands, weights, total = {}, {}, 0
	for i, n in hp.nodes do
		if i ~= hp.target and not cooling(i, now) then
			local d = flatDist(pos, n.floor)
			if d > 6 then
				local age = math.min(now - n.visitedAt, 240)
				local w = (1 + d / 20) * (1 + age / 30)
				if n.visits == 0 then
					w *= 1.5
				end
				table.insert(cands, i)
				table.insert(weights, w)
				total += w
			end
		end
	end
	if #cands == 0 then
		return false
	end
	local r = math.random() * total
	local chosen = cands[#cands]
	for k, i in cands do
		r -= weights[k]
		if r <= 0 then
			chosen = i
			break
		end
	end
	-- Re-check the spot (a moved locker or prop): drop it to cooldown if it is no longer clear.
	local n = hp.nodes[chosen]
	local f = checkNodeSpot(n.floor.X, n.floor.Z)
	if not f then
		coolUntil[chosen] = now + NODE_COOLDOWN
		hp.failed += 1
		print(string.format("DANPATROL|fail|node=%s|why=spot blocked|cooldown=%ds", n.id, NODE_COOLDOWN))
		hp.target = chosen -- excluded from the retry below
		return pickTarget(now, why)
	end
	hp.recover = false
	startLeg(chosen, now, why)
	return true
end

local function nearestNode(now: number, allowCooling: boolean): number?
	local best, bestD = nil, math.huge
	for i, n in hp.nodes do
		if allowCooling or not cooling(i, now) then
			local d = flatDist(danRoot.Position, n.floor)
			if d < bestD then
				best, bestD = i, d
			end
		end
	end
	return best
end

local function failTarget(now: number, why: string)
	local t = hp.target
	if t and hp.nodes[t] then
		coolUntil[t] = now + NODE_COOLDOWN
		hp.failed += 1
		print(string.format("DANPATROL|fail|node=%s|why=%s|pos=%s|cooldown=%ds|%s", hp.nodes[t].id, why, fmtV(danRoot.Position), NODE_COOLDOWN, tostring(nav.lastReason)))
	end
	nav:Reset()
	if hp.recover then
		hp.recoverFails += 1
	end
	-- Recovery: head for the nearest reachable node (never one cooling down).
	local near = nearestNode(now, false)
	if near and hp.nodes[near] and flatDist(danRoot.Position, hp.nodes[near].floor) > 4 and near ~= t and hp.recoverFails < 3 then
		hp.recover = true
		startLeg(near, now, "recover")
		return
	end
	-- Still stuck: stand him up if he sank, and if he is off the hallway nodes entirely,
	-- put him on the nearest node (floor 2, not stairs).
	keepStanding("patrol recover")
	if near and hp.recoverFails >= 3 then
		local n = hp.nodes[near]
		if onDanFloor(n.goal) and not inStair(n.floor) then
			local from = danRoot.Position
			local targetRoot = CFrame.new(n.goal + Vector3.new(0, 0.1, 0)) * danRoot.CFrame.Rotation
			dan:PivotTo(targetRoot * danRoot.CFrame:ToObjectSpace(dan:GetPivot()))
			for _, p in dan:GetDescendants() do
				if p:IsA("BasePart") and not p.Anchored then
					p.AssemblyLinearVelocity = Vector3.zero
					p.AssemblyAngularVelocity = Vector3.zero
				end
			end
			danHumanoid:MoveTo(danRoot.Position)
			print(string.format("DANPATROL|recover|teleport|node=%s|from=%s|to=%s", n.id, fmtV(from), fmtV(danRoot.Position)))
		end
		hp.recoverFails = 0
	end
	hp.recover = false
	if not pickTarget(now, "after fail") then
		hp.target = nil
		hp.pauseUntil = now + 1
	end
end

-- danstall: nearest hallway node between minD and maxD studs away (floor 2, not stairs).
local function stallNode(now: number, minD: number, maxD: number, skip: { [number]: boolean }?)
	for pass = 1, 2 do
		local best: number?, bestD = nil, math.huge
		for i, n in hp.nodes do
			if i ~= hp.target and not (skip and skip[i]) and (pass == 2 or not cooling(i, now)) then
				local d = flatDist(danRoot.Position, n.floor)
				if d >= minD and d <= maxD and d < bestD and onDanFloor(n.goal) and not inStair(n.floor) then
					best, bestD = i, d
				end
			end
		end
		if best then
			return best, bestD
		end
	end
	return nil, 0
end

local function stallLog(now: number, idle: number, action: string, wp: string)
	if now - hp.stallLogAt < 2 then
		return
	end
	hp.stallLogAt = now
	print(string.format("DANMOVE|stuck|wp=%s|idle=%.1f|action=%s|strike=%d|pos=%s", wp, idle, action, hp.stallStrikes, fmtV(danRoot.Position)))
end

-- danstall: Dan has not moved STALL_MIN_MOVE studs for STALL_SECONDS while patrolling.
-- 1st strike: drop the current node and walk a recover leg to the nearest hallway node
--   STALL_LEG_MIN..STALL_LEG_MAX studs away.
-- later strikes: he still has not moved, so put him on such a node (floor 2, not stairs),
--   never the same node twice in one stall.
local function stallRecover(now: number, idle: number)
	hp.stallStrikes += 1
	local t = hp.target
	local wp = nodeName()
	if t and hp.nodes[t] then
		coolUntil[t] = now + NODE_COOLDOWN
		hp.failed += 1
	end
	nav:Reset()
	if hp.stallStrikes == 1 then
		local i = stallNode(now, STALL_LEG_MIN, STALL_LEG_MAX)
		if i then
			hp.recover = true
			startLeg(i, now, "stall recover")
			stallLog(now, idle, "recover:" .. hp.nodes[i].id, wp)
			hp.stallAt = now
			return
		end
	end
	keepStanding("stall recover")
	local i = stallNode(now, STALL_TELE_MIN, STALL_TELE_MAX, hp.stallTele)
	if i then
		local n = hp.nodes[i]
		local f = checkNodeSpot(n.floor.X, n.floor.Z)
		if f and onDanFloor(n.goal) and not inStair(f) then
			hp.stallTele[i] = true
			local from = danRoot.Position
			local stand = standOffset or ((danHumanoid.HipHeight > 0 and danHumanoid.HipHeight or 2) + danRoot.Size.Y / 2)
			local targetRoot = CFrame.new(f + Vector3.new(0, stand + 0.1, 0)) * danRoot.CFrame.Rotation
			dan:PivotTo(targetRoot * danRoot.CFrame:ToObjectSpace(dan:GetPivot()))
			for _, p in dan:GetDescendants() do
				if p:IsA("BasePart") and not p.Anchored then
					p.AssemblyLinearVelocity = Vector3.zero
					p.AssemblyAngularVelocity = Vector3.zero
				end
			end
			danHumanoid:MoveTo(danRoot.Position)
			hp.recover = false
			hp.recoverFails = 0
			hp.stallTeleported = true
			stallLog(now, idle, "teleport:" .. n.id .. ":from=" .. fmtV(from), wp)
			if not pickTarget(now, "after stall teleport") then
				hp.target = nil
			end
			hp.stallPos = danRoot.Position
			hp.stallAt = now
			return
		end
	end
	stallLog(now, idle, "none", wp)
	if not pickTarget(now, "after stall") then
		hp.target = nil
	end
	hp.stallAt = now
end

local function stallWatch(now: number): boolean
	if now - hp.stallTickAt > 2.5 then -- longer than the 1.2 s waypoint pause
		-- patrol was interrupted (chase / carry / pause): start a fresh idle clock
		hp.stallPos = danRoot.Position
		hp.stallAt = now
		hp.stallStrikes = 0
		table.clear(hp.stallTele)
	end
	hp.stallTickAt = now
	if hp.stallTeleported then
		-- our own teleport moved him: re-anchor but keep the strike count, so if he is
		-- still stuck after it the next strike teleports him somewhere else
		hp.stallTeleported = false
		hp.stallPos = danRoot.Position
		hp.stallAt = now
		return false
	end
	local anchor = hp.stallPos
	if not anchor or flatDist(danRoot.Position, anchor) >= STALL_MIN_MOVE then
		hp.stallPos = danRoot.Position
		hp.stallAt = now
		hp.stallStrikes = 0
		table.clear(hp.stallTele)
		return false
	end
	local idle = now - hp.stallAt
	if idle < STALL_SECONDS then
		return false
	end
	stallRecover(now, idle)
	return true
end

local function patrolSummary(now: number)
	if now - hp.lastSummary < 30 then
		return
	end
	hp.lastSummary = now
	local uniq = 0
	for _, n in hp.nodes do
		if n.visits > 0 then
			uniq += 1
		end
	end
	print(string.format("DANPATROL|summary|nodesVisited=%d|uniqueNodes=%d|failed=%d|cooling=%d|nodes=%d|target=%s|pos=%s", hp.visited, uniq, hp.failed, coolCount(now), #hp.nodes, nodeName(), fmtV(danRoot.Position)))
end

local function patrolTick(_points)
	-- Spot the hunt target
	local character = HuntTarget.GetHuntCharacter(danRoot.Position)
	local root = HuntTarget.GetRootPart(character)
	local player = HuntTarget.GetHuntPlayer(danRoot.Position)
	if catchable(player, character, root) and Vision.CanSee(danRoot, root :: BasePart, Config.DetectRadius, false) then
		startChase(root :: BasePart)
		return
	end
	local now = os.clock()
	patrolSummary(now)
	buildHallNodes()
	if #hp.nodes == 0 then
		setAnim("Idle")
		return
	end
	if now < hp.pauseUntil then
		return
	end
	if danHumanoid.WalkSpeed ~= Config.DanWalkSpeed then
		danHumanoid.WalkSpeed = Config.DanWalkSpeed
	end
	local t = hp.target
	if not t or not hp.nodes[t] then
		if not pickTarget(now, if t then "retarget" else "start") then
			hp.pauseUntil = now + 1
		end
		return
	end
	if stallWatch(now) then
		return
	end
	t = hp.target
	if not t or not hp.nodes[t] then
		return
	end
	local n = hp.nodes[t]
	local goal = n.goal
	-- Straight walk only when the floor line to the node is clear and level.
	local directRange = 12
	if hp.direct then
		local ignore = PathUtil.CharacterIgnoreList({ dan, waypointsFolder })
		if PathUtil.SegmentClear(danHumanoid, danRoot, goal, ignore, 1.2) and not inStair(danRoot.Position) then
			directRange = 1000
		end
	end
	local st = nav:Step({ goal }, {
		arrive = Config.PatrolArriveDistance or 4,
		arriveY = 8,
		directRange = directRange,
	})
	if st == "arrived" or flatDist(danRoot.Position, n.floor) <= (Config.PatrolArriveDistance or 4) then
		n.visitedAt = now
		n.visits += 1
		hp.visited += 1
		-- danstall: a recover leg to a node Dan was already standing next to is not a recovery
		if not hp.recover or not hp.wdPos or flatDist(danRoot.Position, hp.wdPos) >= STALL_MIN_MOVE then
			hp.recoverFails = 0
		end
		nav:Reset()
		setAnim("Idle")
		hp.pauseUntil = now + (Config.PatrolWaitAtWaypoint or 1.2)
		if hp.recover then
			hp.recover = false
		end
		if not pickTarget(now, "arrived " .. n.id) then
			hp.target = nil
		end
		return
	end
	local dGoal = flatDist(goal, danRoot.Position)
	if dGoal < hp.bestDist - 0.5 then
		hp.bestDist = dGoal
		hp.progressAt = now
	end
	if nav.noPath > hp.lastNoPath then
		hp.planFails += nav.noPath - hp.lastNoPath
	end
	hp.lastNoPath = nav.noPath
	if st == "stuck" or st == "nopath" then
		hp.direct = true
	end
	local noProgress = now - hp.progressAt
	if noProgress > NOPROGRESS_DIRECT then
		hp.direct = true
	end
	-- Stuck watchdog: barely moved for WATCHDOG_SECONDS.
	local wd = hp.wdPos
	if not wd or flatDist(danRoot.Position, wd) >= WATCHDOG_MIN_MOVE then
		hp.wdPos = danRoot.Position
		hp.wdAt = now
	elseif now - hp.wdAt > WATCHDOG_SECONDS then
		failTarget(now, string.format("watchdog %.1fs", now - hp.wdAt))
		return
	end
	if noProgress > NOPROGRESS_SKIP and now - hp.legStart > NOPROGRESS_SKIP then
		failTarget(now, string.format("no progress %.1fs", noProgress))
		return
	end
	if hp.planFails >= (Config.PatrolSkipAfterFails or 6) and now - hp.legStart > 4 then
		failTarget(now, string.format("%d failed routes", hp.planFails))
		return
	end
	if now - hp.legStart > LEG_TIMEOUT then
		failTarget(now, "leg timeout")
		return
	end
	setAnim(st == "moving" and "Walk" or "Idle")
end

local function brainLoop()
	local points = getWaypoints()
	if #points == 0 then
		warn("[DanAI] No BaseParts in PatrolWaypoints — Dan will idle. Add Parts named WP01, WP02, …")
	end
	local pointsAt = os.clock()
	while true do
		if os.clock() - pointsAt > 3 then
			points = getWaypoints()
			pointsAt = os.clock()
		end
		if state.busy then
			if mode ~= "Busy" then
				mode = "Busy"
				state.chasing = false
				nav:Stop() -- DanCarry drives him now
			end
		elseif mode == "Busy" then
			endChase() -- back to patrol after the carry
		else
			local ok, err = pcall(function()
				if mode == "Chase" then
					chaseTick(points)
				else
					patrolTick(points)
				end
			end)
			if not ok then
				warn("[DanAI] brain error:", err)
				nav:Reset()
				task.wait(0.3)
			end
		end
		task.wait(TICK)
	end
end

-- rb33 (Gabe, Dec 17 2026): Dan stays frozen until the blackout boom, when RacIntro (server) sets the
-- ReplicatedStorage attribute RacGameStarted = true. Anchored + WalkSpeed 0 while waiting; both restored exactly.
recordStanding() -- rbDAN: standing height as placed, before the intro freeze anchors him
do
	local startedSignal = ReplicatedStorage:GetAttributeChangedSignal("RacGameStarted")
	if ReplicatedStorage:GetAttribute("RacGameStarted") ~= true then
		local wasAnchored, wasSpeed = danRoot.Anchored, danHumanoid.WalkSpeed
		danRoot.Anchored = true
		danHumanoid.WalkSpeed = 0
		print("[DanAI] rb33: frozen until the intro blackout boom (RacGameStarted)")
		local released = false
		local conn = startedSignal:Connect(function()
			if ReplicatedStorage:GetAttribute("RacGameStarted") == true then released = true end
		end)
		while not released and ReplicatedStorage:GetAttribute("RacGameStarted") ~= true do
			startedSignal:Wait()
		end
		conn:Disconnect()
		danRoot.Anchored = wasAnchored
		danHumanoid.WalkSpeed = wasSpeed
		print("[DanAI] rb33: RacGameStarted, released")
	end
end

-- rbDAN: record standing height before physics can drop him, then give every
-- unanchored part of Dan to the server (the root is unanchored again now).
if not standOffset then
	recordStanding()
end
ownByServer()
do
	local f = floorBelow(danRoot.Position)
	print(string.format(
		"DANMOVE|spawn|root=%s|hip=%.2f|stand=%s|floor=%s|anchored=%s|sit=%s|platform=%s|state=%s|owner=%s",
		fmtV(danRoot.Position),
		danHumanoid.HipHeight,
		if standOffset then string.format("%.2f", standOffset) else "nil",
		if f then string.format("%.2f", f.Y) else "nil",
		tostring(danRoot.Anchored),
		tostring(danHumanoid.Sit),
		tostring(danHumanoid.PlatformStand),
		danHumanoid:GetState().Name,
		ownerText()
	))
end

-- rbDAN: keep server ownership, keep him standing, throttled movement summary (every 5 s)
task.spawn(function()
	local lastOwn = 0
	while true do
		task.wait(0.5)
		local now = os.clock()
		if now - lastOwn > 2 then
			lastOwn = now
			if not state.busy then
				ownByServer()
			end
		end
		if not state.busy then
			keepStanding("tick")
		end
		if nav.lastPlan ~= mv.lastPlanAt then
			mv.lastPlanAt = nav.lastPlan
			mv.repaths += 1
		end
		local pos = danRoot.Position
		local v = danRoot.AssemblyLinearVelocity
		local speed = Vector3.new(v.X, 0, v.Z).Magnitude
		if speed < 0.5 and not state.busy then
			mv.stuckSince = mv.stuckSince or now
		else
			mv.stuckSince = nil
		end
		if now - mv.lastSummary >= 5 then
			mv.lastSummary = now
			local target = if mode == "Chase" then "player" else nodeName()
			print(string.format(
				"DANMOVE|state=%s|pos=%s|target=%s|repaths=%d|noPath=%d|stillFor=%.1f|speed=%.1f|walk=%.1f|hum=%s|hip=%.2f|anchored=%s|owner=%s|direct=%s|unsink=%d",
				mode,
				fmtV(pos),
				target,
				mv.repaths,
				nav.noPath,
				if mv.stuckSince then now - mv.stuckSince else 0,
				speed,
				danHumanoid.WalkSpeed,
				danHumanoid:GetState().Name,
				danHumanoid.HipHeight,
				tostring(danRoot.Anchored),
				ownerText(),
				tostring(patrol.direct),
				sinkFixes
			))
			mv.repaths = 0
		end
	end
end)

-- Proximity heartbeat for catch while idle/patrol
task.spawn(function()
	while true do
		tryCatchNearby()
		task.wait(0.15)
	end
end)

print("[DanAI] Dan online — patrolling", Config.Workspace.PatrolWaypointsFolder,
	string.format("(floor-2 lock Y %.1f..%.1f)", floorMinY, floorMaxY))
task.spawn(brainLoop)
