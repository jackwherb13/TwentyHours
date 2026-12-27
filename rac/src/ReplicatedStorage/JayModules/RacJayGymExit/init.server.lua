-- Script (RunContext = Server): ReplicatedStorage/JayModules/RacJayGymExit  (Grok Bot, Dec 17 2026, WOR-7)
-- Gabe: "make it so that jay can leave the rac gym he gets stuck there right now" + "give him an animation of
-- sqeezing out of the doorway to get to the player". Jay stays full size.
--
-- Root cause (RAC_Tour.rbxm, measured on the box): the RAC Gym has ONE real exit, the glass double entrance on the
-- south wall at X 48.0..57.7, Z ~50.4 (two leaves, each ~3.9 wide). Its header is RAC_Tour._Collision slab
-- (75.5 x 7.02 x 0.4 at 26.96, 8.62, 49.23, yaw -2.9) whose underside is Y 5.10, plus (36.95 x 6.97 at 66.16, 8.71,
-- 50.76) underside Y 5.23. Jay's pathfinding agents were AgentHeight 6.5, taller than the 5.10 opening, so
-- PathfindingService never found a route out and every wander/chase target outside the gym failed.
-- (RacFloor1's "RacGym_SouthToStairs" at X 12-16 is sealed behind four collision layers; not a real exit.)
--
-- This script (nothing is destroyed; no Lights/Neon/GUIs; no "d00r" in any name):
--   1. Finds the header slab(s) over each gym exit leaf and gives them PathfindingModifier PassThrough (the lower
--      wall and jambs under 5.1 still block navmesh everywhere else), adds a bidirectional PathfindingLink per leaf,
--      and NoCollisionConstraints between Jay's root and those headers only.
--   2. Detect actual crossings. Send a blend weight to the client animator. Never rewrite joint
--      rest frames or WalkSpeed. Keep the root solid while temporarily clearing body collision.
--   3. [JayGymExit] logs: headers found, opening width/height, path self-test from the gym to the hallway.
local CollectionService = game:GetService("CollectionService")
local PathfindingService = game:GetService("PathfindingService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local CFG = {
	Enabled = true,
	StartDelay = 6, -- let RacFloor1 / RacLaundry / RacDetails finish first
	-- Gym exit leaves (floor centre, measured from RAC_Tour._Collision jambs). Inward = into the gym (+Z).
	Portals = {
		{ id = "GymSouthEast_L", center = Vector3.new(49.96, 0, 50.42), width = 3.88 },
		{ id = "GymSouthEast_R", center = Vector3.new(55.71, 0, 50.70), width = 3.88 },
	},
	WallAlong = Vector3.new(0.9987, 0, 0.0506), -- wall direction (yaw -2.9)
	SelfTestFrom = Vector3.new(28.2, 1.5, 91.2), -- Jay's gym spawn
	-- pathfix1: second goal moved from (30, 1.5, 45.4), which sat in the sealed cavity between the gym south wall
	-- (Z 46.44..50.38) and the wall at Z 42.40..44.42, to (52.8, 1.5, 42.0) in the open hallway south of the exit
	SelfTestTo = { Vector3.new(52.8, 1.5, 46.6), Vector3.new(52.8, 1.5, 42.0) }, -- hallway outside the gym
	-- squeeze animation
	SqueezeRadius = 5, -- studs: starts blending in this far from a tight opening
	LowHeaderMax = 6.4, -- an opening counts as tight when its header is below this (studs above Jay's feet)
	NarrowMax = 6, -- ...and both side walls are within this total width

}

local function log(fmt, ...) print("[JayGymExit] " .. string.format(fmt, ...)) end
if not CFG.Enabled then log("disabled (CFG.Enabled = false)") return end

local Config = require(ReplicatedStorage:WaitForChild("JayModules"):WaitForChild("Config"))
local function getJay()
	local t = CollectionService:GetTagged(Config.Tags.Jay)
	return t[1] or workspace:FindFirstChild("Jay")
end

local jay
for _ = 1, 60 do jay = getJay(); if jay and jay:FindFirstChild("HumanoidRootPart") then break end task.wait(0.5) end
if not jay then warn("[JayGymExit] no Jay found, nothing to do") return end
local root = jay:WaitForChild("HumanoidRootPart")
local humanoid = jay:WaitForChild("Humanoid")
task.wait(CFG.StartDelay)

local function v3(v) return string.format("%.2f, %.2f, %.2f", v.X, v.Y, v.Z) end
local function excludeList()
	local list = { jay }
	for _, p in ipairs(Players:GetPlayers()) do if p.Character then table.insert(list, p.Character) end end
	return list
end
local function isOurs(inst)
	return inst:IsDescendantOf(jay) or (inst:FindFirstAncestor("RacJayGymExit") ~= nil)
end

---------------------------------------------------------------- 1. gym exit: navmesh + physical passage
local holder = Instance.new("Folder")
holder.Name = "RacJayGymExit"
holder.Parent = workspace

local function partBottom(p)
	local cf, s = p.CFrame, p.Size
	local half = math.abs(cf.RightVector.Y) * s.X / 2 + math.abs(cf.UpVector.Y) * s.Y / 2 + math.abs(cf.LookVector.Y) * s.Z / 2
	return p.Position.Y - half
end

local headers = {}
local function scanPortal(pt)
	local along = CFG.WallAlong.Unit
	local inward = Vector3.new(-along.Z, 0, along.X)
	local yaw = math.atan2(-along.Z, along.X)
	local frame = CFrame.new(pt.center) * CFrame.Angles(0, yaw, 0) -- local X = along the wall
	local op = OverlapParams.new()
	op.FilterType = Enum.RaycastFilterType.Exclude
	op.FilterDescendantsInstances = excludeList()
	op.RespectCanCollide = true
	-- header band: Y 4.7 .. 6.9 above the floor, across the leaf
	local found = {}
	for _, p in ipairs(workspace:GetPartBoundsInBox(frame * CFrame.new(0, 5.8, 0), Vector3.new(pt.width - 0.6, 2.2, 2.6), op)) do
		local b = partBottom(p)
		if p.CanCollide and not isOurs(p) and b > pt.center.Y + 4.6 and b < pt.center.Y + 6.9 then
			table.insert(found, p)
			if not headers[p] then
				headers[p] = true
				log("HEADER|%s|%s|size %.2f x %.2f x %.2f|pos %s|underside Y %.2f", pt.id, p:GetFullName(), p.Size.X, p.Size.Y, p.Size.Z, v3(p.Position), b)
			end
		end
	end
	-- anything solid inside the walk-through band (Y 0.3 .. 4.6) would trap him: report it
	local blockers = {}
	for _, p in ipairs(workspace:GetPartBoundsInBox(frame * CFrame.new(0, 2.45, 0), Vector3.new(pt.width - 1.2, 4.3, 0.6), op)) do
		if p.CanCollide and not isOurs(p) then table.insert(blockers, p:GetFullName()) end
	end
	-- measured clear width at waist height and clear height at the centre
	local rp = RaycastParams.new()
	rp.FilterType = Enum.RaycastFilterType.Exclude
	rp.FilterDescendantsInstances = excludeList()
	rp.RespectCanCollide = true
	local mid = pt.center + Vector3.new(0, 3, 0)
	local a = workspace:Raycast(mid, along * 4, rp)
	local b = workspace:Raycast(mid, -along * 4, rp)
	local width = (a and b) and (a.Position - b.Position).Magnitude or -1
	local up = workspace:Raycast(pt.center + Vector3.new(0, 0.5, 0), Vector3.new(0, 12, 0), rp)
	local height = up and (up.Position.Y - pt.center.Y) or -1
	log("PORTAL|%s|centre %s|clear width %.2f|clear height %.2f|headers %d|walk-band blockers %d%s", pt.id, v3(pt.center), width, height, #found,
		#blockers, #blockers > 0 and ("|" .. table.concat(blockers, ", ")) or "")
	pt.inward, pt.along, pt.height = inward, along, height
	return found
end

for _, pt in ipairs(CFG.Portals) do scanPortal(pt) end

local modded, nocol = 0, 0
for p in pairs(headers) do
	if not p:FindFirstChild("RacJayGymExitPass") then
		local mod = Instance.new("PathfindingModifier")
		mod.Name = "RacJayGymExitPass"
		mod.Label = "RacJayGymExitPass"
		mod.PassThrough = true -- only the slab ABOVE the opening; the wall below 5.1 still blocks paths
		mod.Parent = p
		modded += 1
	end
	local nc = Instance.new("NoCollisionConstraint")
	nc.Name = "JaySqueezeHeaderNC"
	nc.Part0 = root
	nc.Part1 = p
	nc.Parent = holder
	nocol += 1
end
log("headers: %d PassThrough modifiers, %d root no-collide constraints (root %s, root top %.2f above feet)", modded, nocol,
	string.format("%.1fx%.1fx%.1f", root.Size.X, root.Size.Y, root.Size.Z), humanoid.HipHeight + root.Size.Y)

local links = 0
for _, pt in ipairs(CFG.Portals) do
	local base = Instance.new("Part")
	base.Name = "GymPortal_" .. pt.id
	base.Size = Vector3.new(0.2, 0.2, 0.2)
	base.Transparency = 1
	base.Anchored, base.CanCollide, base.CanQuery, base.CanTouch = true, false, false, false
	base.CFrame = CFrame.new(pt.center + Vector3.new(0, 0.2, 0))
	base.Parent = holder
	local a0 = Instance.new("Attachment"); a0.Name = "GymSide"; a0.WorldPosition = pt.center + pt.inward * 3 + Vector3.new(0, 0.2, 0); a0.Parent = base
	local a1 = Instance.new("Attachment"); a1.Name = "HallSide"; a1.WorldPosition = pt.center - pt.inward * 3 + Vector3.new(0, 0.2, 0); a1.Parent = base
	local link = Instance.new("PathfindingLink")
	link.Name = "GymExitLink"
	link.Attachment0, link.Attachment1 = a0, a1
	link.IsBidirectional = true
	link.Parent = base
	links += 1
end
log("PathfindingLinks across the gym exit: %d", links)

-- self-test: can Jay's own agent sizes route from the gym spawn to the hallway?
-- Off: this only pathfinds and logs. The exit modifiers, links, and squeeze above stay armed.
if false then
task.spawn(function()
	local agents = table.clone(Config.JayWanderAgents or {})
	table.insert(agents, { AgentRadius = 1.2, AgentHeight = Config.JayChaseAgentHeight or 6.5, chase = true })
	for attempt = 1, 4 do
		task.wait(attempt == 1 and 2 or 4) -- navmesh rebuilds after the modifiers above
		local allOk = true
		for _, a in ipairs(agents) do
			for _, goal in ipairs(CFG.SelfTestTo) do
				local path = PathfindingService:CreatePath({ AgentRadius = a.AgentRadius or 1.4, AgentHeight = a.AgentHeight or 6.5,
					AgentCanJump = false, AgentCanClimb = false, WaypointSpacing = 2, Costs = Config.JayWanderCosts })
				local ok, err = pcall(function() path:ComputeAsync(CFG.SelfTestFrom, goal) end)
				local status = ok and path.Status.Name or ("error " .. tostring(err))
				local n = ok and path.Status == Enum.PathStatus.Success and #path:GetWaypoints() or 0
				if status ~= "Success" then allOk = false end
				log("SELFTEST|try %d|%s agent r%.1f h%.1f|%s -> %s|Status = %s|waypoints %d", attempt, a.chase and "chase" or "wander",
					a.AgentRadius or 1.4, a.AgentHeight or 6.5, v3(CFG.SelfTestFrom), v3(goal), status, n)
			end
		end
		if allOk then log("SELFTEST|PASS: Jay can path out of the RAC Gym") return end
	end
	warn("[JayGymExit] SELFTEST|still no path out of the gym for at least one agent (see lines above)")
end)
end

---------------------------------------------------------------- 2. squeeze animation
local Motion = require(ReplicatedStorage.JayModules.NpcMotion)
local savedCollide = {}
local squeezing = false
local function setClearance(enabled)
	if enabled == squeezing then return end
	squeezing = enabled
	if enabled then
		for _, part in ipairs(jay:GetDescendants()) do
			if part:IsA("BasePart") and part ~= root and part.CanCollide then
				savedCollide[part] = true
				part.CanCollide = false
			end
		end
	else
		for part in pairs(savedCollide) do
			if part.Parent then part.CanCollide = true end
		end
		table.clear(savedCollide)
	end
end

local rp = RaycastParams.new()
rp.FilterType = Enum.RaycastFilterType.Exclude
rp.RespectCanCollide = true
rp.IgnoreWater = true

-- is there a tight, low-header opening at this point? (header low overhead and walls close on both sides)
local function tightAt(p, feetY, side)
	local up = workspace:Raycast(Vector3.new(p.X, feetY + 1, p.Z), Vector3.new(0, CFG.LowHeaderMax - 1, 0), rp)
	if not up then return false end
	local h = up.Position.Y - feetY
	if h < 4.2 then return false end -- a low table/bench, not a doorway
	local o = Vector3.new(p.X, feetY + 3, p.Z)
	local l = workspace:Raycast(o, side * CFG.NarrowMax, rp)
	local r = workspace:Raycast(o, -side * CFG.NarrowMax, rp)
	return l ~= nil and r ~= nil and (l.Position - r.Position).Magnitude <= CFG.NarrowMax
end

local acc, filterAt, holdUntil = 0, 0, 0
local connection
local function reset()
	setClearance(false)
	jay:SetAttribute("DoorwayBlend", nil)
	if connection then connection:Disconnect() end
end
script.Destroying:Connect(reset)
connection = RunService.Heartbeat:Connect(function(dt)
	if not jay.Parent or not root.Parent or humanoid.Health <= 0 then reset(); return end
	acc += dt
	if acc < 0.05 then return end
	acc = 0
	local now = os.clock()
	if now >= filterAt then rp.FilterDescendantsInstances = excludeList(); filterAt = now + 2 end
	local feetY = root.Position.Y - root.Size.Y / 2 - humanoid.HipHeight
	local pos = Vector3.new(root.Position.X, feetY, root.Position.Z)
	local vel = root.AssemblyLinearVelocity * Vector3.new(1,0,1)
	local dir = if vel.Magnitude > 0.5 then vel.Unit else Vector3.zero
	local target = 0
	local atPortal = false
	for _, pt in ipairs(CFG.Portals) do
		local d = pos - pt.center
		local along = pt.along or CFG.WallAlong
		local normal = pt.inward or Vector3.new(-along.Z,0,along.X)
		local depth, lateral = math.abs(d:Dot(normal)), math.abs(d:Dot(along))
		if math.abs(d.Y) < 4 and lateral < pt.width / 2 + 1 and depth <= CFG.SqueezeRadius then
			atPortal = true
			target = math.max(target, Motion.doorWeight(depth, lateral, pt.width / 2, math.abs(dir:Dot(normal))))
		end
	end
	if not atPortal and vel.Magnitude > 2 then
		local side = Vector3.new(-dir.Z, 0, dir.X)
		for _, ahead in ipairs({0, 1, 2, 3, 4}) do
			if tightAt(pos + dir * ahead, feetY, side) then
				target = Motion.doorWeight(ahead, 0, 1, 1)
				break
			end
		end
	end
	if target > 0 then holdUntil = now + 0.14 end
	if target == 0 and now < holdUntil then return end
	setClearance(target > 0)
	local weight = math.round(target * 20) / 20
	if jay:GetAttribute("DoorwayBlend") ~= weight then jay:SetAttribute("DoorwayBlend", weight) end
end)
