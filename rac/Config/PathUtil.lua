--[[
	ModuleScript: PathUtil
	Place in: ReplicatedStorage.20HoursDan.PathUtil

	Thin PathfindingService helpers for Dan + Interns.
	AgentCanJump is forced off — they walk around obstacles, never vault.

	Carry helpers (Dan + Interns carrying a caught player to the EchoBike):
	  PathUtil.BikeApproachPoints  – clear floor spots next to the bike seat
	  PathUtil.WalkCarry           – robust waypoint follower (bigger agent,
	                                 stuck / Blocked re-pathing, no blind
	                                 straight-line walking through walls)
	  PathUtil.GhostCarried        – carried body can't collide / add mass
]]

local PathfindingService = game:GetService("PathfindingService")
local PhysicsService = game:GetService("PhysicsService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")

local Config = require(script.Parent:WaitForChild("Config"))

local PathUtil = {}

-- Labelled PathfindingModifiers to avoid (RacStairsBlock parts → "RacStairsNoAccess").
local DEFAULT_COSTS = { RacStairsNoAccess = math.huge }
local AVOID_LABEL = "DanAvoid"

local function pathCosts()
	local costs = table.clone(Config.PathCosts or DEFAULT_COSTS)
	if costs[AVOID_LABEL] == nil then
		costs[AVOID_LABEL] = Config.AvoidZoneCost or 40
	end
	return costs
end

-- ════════════════════════════════════════════════════════════════════════════
-- Avoid zones (treadmills / gym machines)
-- Invisible, non-colliding padded volumes with a PathfindingModifier around
-- every prop whose name matches Config.AvoidPropNames (e.g. "treadmill") or that
-- is tagged "DanAvoid". Paths go AROUND them with a gap instead of grazing or
-- walking onto the belts. Volumes don't collide, don't block raycasts/vision.
-- ════════════════════════════════════════════════════════════════════════════
local avoidFolder: Folder? = nil
local avoided: { [Instance]: BasePart } = {}
local lowProps: { [Instance]: boolean } = {} -- floor clutter: tight zone so Dan can walk right beside it
local stairZoneList: { BasePart } = {} -- every stair no-go volume (checked by straight-line moves)
local tempAvoided: { [Instance]: BasePart } = {} -- short-lived zones from look-ahead / stuck
local tempZoneCount = 0

local function getAvoidFolder(): Folder
	if avoidFolder and avoidFolder.Parent then
		return avoidFolder
	end
	local f = workspace:FindFirstChild("DanAvoidZones")
	if not f then
		f = Instance.new("Folder")
		f.Name = "DanAvoidZones"
		f.Parent = workspace
	end
	avoidFolder = f :: Folder
	return f :: Folder
end

local function makeAvoidVolume(cf: CFrame, size: Vector3, pad: number, lifetime: number?, label: string?, extraHeight: number?): BasePart
	local vol = Instance.new("Part")
	vol.Name = "AvoidZone"
	vol.Anchored = true
	vol.CanCollide = false
	vol.CanQuery = false
	vol.CanTouch = false
	vol.CastShadow = false
	vol.Transparency = 1
	vol.Size = Vector3.new(size.X + pad * 2, math.max(size.Y, 4) + 2 + (extraHeight or 0), size.Z + pad * 2)
	vol.CFrame = cf
	local mod = Instance.new("PathfindingModifier")
	mod.Label = label or AVOID_LABEL
	mod.PassThrough = false
	mod.Parent = vol
	vol.Parent = getAvoidFolder()
	if lifetime then
		task.delay(lifetime, function()
			if vol.Parent then
				vol:Destroy()
			end
		end)
	end
	return vol
end

local function boundsOf(inst: Instance): (CFrame?, Vector3?)
	if inst:IsA("Model") then
		local ok, cf, size = pcall(function()
			return inst:GetBoundingBox()
		end)
		if ok then
			return cf, size
		end
	elseif inst:IsA("BasePart") then
		return inst.CFrame, inst.Size
	end
	return nil, nil
end

local function nameMatches(name: string): boolean
	local lower = string.lower(name)
	for _, n in Config.AvoidPropNames or { "treadmill" } do
		if string.find(lower, string.lower(n), 1, true) then
			return true
		end
	end
	return false
end

local function avoidProp(inst: Instance)
	if avoided[inst] or not inst:IsDescendantOf(workspace) then
		return
	end
	if inst:FindFirstChildOfClass("Humanoid") then
		return
	end
	-- Only the outermost matching prop (a Treadmill model, not each of its parts)
	local a = inst.Parent
	while a and a ~= workspace do
		if avoided[a] then
			return
		end
		a = a.Parent
	end
	local cf, size = boundsOf(inst)
	if not cf or not size or size.Magnitude > 80 then
		return
	end
	local pad = lowProps[inst] and (Config.LowPropPadding or 0.25) or (Config.AvoidZonePadding or 1.5)
	avoided[inst] = makeAvoidVolume(cf, size, pad)
	inst.AncestryChanged:Connect(function()
		if not inst:IsDescendantOf(workspace) and avoided[inst] then
			avoided[inst]:Destroy()
			avoided[inst] = nil
		end
	end)
end

local function considerAvoid(inst: Instance)
	if (inst:IsA("Model") or inst:IsA("BasePart")) and nameMatches(inst.Name) then
		avoidProp(inst)
	end
end

-- Moving belts: anchored parts with a conveyor velocity (how Roblox treadmills
-- push you back), whatever they're named.
local function isBelt(p: Instance): boolean
	if not p:IsA("BasePart") then
		return false
	end
	local ok, v = pcall(function()
		return p.AssemblyLinearVelocity
	end)
	return ok and p.Anchored and v.Magnitude > 0.5
end

-- The prop a part belongs to: its Model if that model is prop-sized.
local function propFor(part: BasePart): Instance
	local model = part:FindFirstAncestorOfClass("Model")
	if model and model ~= workspace and not model:FindFirstChildOfClass("Humanoid") then
		local _, msize = boundsOf(model)
		if msize and math.max(msize.X, msize.Z) <= 24 then
			return model
		end
	end
	return part
end

-- ── Every prop on the floor (Config.AvoidAllProps) ─────────────────────────────
-- Any collidable thing that sticks up out of the floor (crates, benches, tables,
-- machines…) gets an avoid zone so Dan paths AROUND it and never steps over it.
-- Floors/tiles are skipped: the ground right beside a prop must be lower than its top.
local SKIP_WORDS = { "stair", "step", "ramp", "ladder", "floor", "door", "baseplate", "terrain", "wall" }
local function skipName(inst: Instance): boolean
	local a: Instance? = inst
	while a and a ~= workspace do
		local lower = string.lower(a.Name)
		for _, w in SKIP_WORDS do
			if string.find(lower, w, 1, true) then
				return true
			end
		end
		a = a.Parent
	end
	return false
end

local function worldHalf(cf: CFrame, size: Vector3): Vector3
	local r, u, l = cf.RightVector, cf.UpVector, cf.LookVector
	return Vector3.new(
		math.abs(r.X) * size.X + math.abs(u.X) * size.Y + math.abs(l.X) * size.Z,
		math.abs(r.Y) * size.X + math.abs(u.Y) * size.Y + math.abs(l.Y) * size.Z,
		math.abs(r.Z) * size.X + math.abs(u.Z) * size.Y + math.abs(l.Z) * size.Z
	) / 2
end

local propRay = RaycastParams.new()
propRay.FilterType = Enum.RaycastFilterType.Exclude
propRay.IgnoreWater = true

local function sticksUp(part: BasePart, half: Vector3): boolean
	local top = part.Position.Y + half.Y
	propRay.FilterDescendantsInstances = { getAvoidFolder(), part }
	for _, off in { Vector3.new(half.X + 0.75, 0, 0), Vector3.new(-half.X - 0.75, 0, 0), Vector3.new(0, 0, half.Z + 0.75), Vector3.new(0, 0, -half.Z - 0.75) } do
		local o = Vector3.new(part.Position.X, top + 0.5, part.Position.Z) + off
		local hit = workspace:Raycast(o, Vector3.new(0, -(half.Y * 2 + 12), 0), propRay)
		if hit and top - hit.Position.Y > (Config.AvoidMinPropHeight or 0.4) then
			return true
		end
	end
	return false
end

local function scanProps(list: { Instance })
	local bikeName = (Config.Workspace and Config.Workspace.EchoBike) or "EchoBike"
	local bike = workspace:FindFirstChild(bikeName)
	local n = 0
	for _, d in workspace:GetDescendants() do
		n += 1
		if n % 400 == 0 then
			task.wait()
		end
		if d:IsA("BasePart") and d.CanCollide and d.Transparency < 0.95 and not d:IsDescendantOf(getAvoidFolder())
			and not (bike and d:IsDescendantOf(bike)) and not d:IsA("Terrain") then
			local model = d:FindFirstAncestorOfClass("Model")
			if not (model and model:FindFirstChildOfClass("Humanoid")) and not skipName(d) then
				local half = worldHalf(d.CFrame, d.Size)
				local foot = math.max(half.X, half.Z) * 2
				local height = half.Y * 2
				-- Only LOW clutter he could step over; anything taller is already a wall to the navmesh.
				local maxH = Config.AvoidMaxPropHeight or 2.5
				if foot <= (Config.AvoidMaxPropFootprint or 12) and height >= 0.3 and height <= maxH and sticksUp(d, half) then
					local target = d :: Instance
					lowProps[target] = true
					table.insert(list, target)
				end
			end
		end
	end
end

-- ── Stairs are off limits (Config.DanAvoidStairs) ─────────────────────────────
-- Every staircase / step / ladder / truss gets an impassable zone (label
-- RacStairsNoAccess, cost math.huge) so no path ever uses them.
local STAIR_WORDS = { "stair", "step", "ladder", "escalator" }
local stairsDone: { [Instance]: BasePart } = {}
local stairZonesByRoot: { [Instance]: { BasePart } } = {}
local stairSkipped: { [Instance]: boolean } = {}
local function isStairName(name: string): boolean
	local lower = string.lower(name)
	-- "Stephanie" starts with "step", which is not a staircase.
	if string.find(lower, "stephanie", 1, true) then
		return false
	end
	for _, w in Config.DanStairNames or STAIR_WORDS do
		if string.find(lower, string.lower(w), 1, true) then
			return true
		end
	end
	return false
end

local function stairRoot(inst: Instance): Instance?
	-- Outermost ancestor (below workspace) whose name says stairs, else inst itself.
	local best: Instance? = nil
	local a: Instance? = inst
	while a and a ~= workspace do
		if (a:IsA("Model") or a:IsA("BasePart") or a:IsA("Folder")) and isStairName(a.Name) then
			-- Outermost staircase-sized match (an "Upstairs" floor model is skipped
			-- so the real staircases inside it are still found).
			local _, sz = boundsOf(a)
			if best == nil or (sz and math.max(sz.X, sz.Z) <= (Config.StairMaxRootSize or 80)) then
				best = a
			end
		end
		a = a.Parent
	end
	if best == nil and inst:IsA("TrussPart") then
		best = inst
	end
	return best
end

local function blockStair(inst: Instance)
	if stairsDone[inst] or stairSkipped[inst] or not inst:IsDescendantOf(workspace) or inst:IsDescendantOf(getAvoidFolder()) then
		return
	end
	if inst:FindFirstAncestorOfClass("Model") and inst:FindFirstAncestorOfClass("Model"):FindFirstChildOfClass("Humanoid") then
		return
	end
	do
		-- Something building-sized whose name merely contains "stair" (e.g. an
		-- "Upstairs" floor model) is not a staircase: never block it.
		local _, rsize = boundsOf(inst)
		if rsize and math.max(rsize.X, rsize.Z) > (Config.StairMaxRootSize or 80) then
			warn("[PathUtil] Not blocking huge 'stairs' match (looks like a floor/building):", inst:GetFullName())
			stairSkipped[inst] = true
			return
		end
	end
	local parts = {}
	if inst:IsA("BasePart") then
		table.insert(parts, inst)
	end
	for _, d in inst:GetDescendants() do
		if d:IsA("BasePart") then
			table.insert(parts, d)
		end
	end
	local zones = {}
	-- One zone per part so long/angled staircases are covered tightly.
	for _, part in parts do
		if part.Transparency < 1 or part.CanCollide then
			local half = worldHalf(part.CFrame, part.Size)
			-- A big flat slab inside a "stairs" model is floor, not a step: leave it walkable.
			if math.max(half.X, half.Z) * 2 > (Config.StairMaxPartSize or 40) and half.Y * 2 < 3 then
				continue
			end
			local z = makeAvoidVolume(part.CFrame, part.Size, Config.StairZonePadding or 1, nil, "RacStairsNoAccess", Config.StairZoneExtraHeight or 2)
			z.Name = "StairZone"
			table.insert(zones, z)
		end
	end
	if #zones == 0 then
		return
	end
	for _, z in zones do
		table.insert(stairZoneList, z)
	end
	stairZonesByRoot[inst] = zones
	stairsDone[inst] = zones[1]
	inst.AncestryChanged:Connect(function()
		if not inst:IsDescendantOf(workspace) and stairsDone[inst] then
			for _, z in zones do
				z:Destroy()
			end
			stairsDone[inst] = nil
		end
	end)
end

local function scanStairs(): number
	if Config.DanAvoidStairs == false then
		return 0
	end
	local roots = {}
	for _, d in workspace:GetDescendants() do
		if (d:IsA("BasePart") or d:IsA("Model")) and not d:IsDescendantOf(getAvoidFolder()) then
			local r = stairRoot(d)
			if r then
				roots[r] = true
			end
		end
	end
	for _, t in CollectionService:GetTagged("DanStairs") do
		roots[t] = true
	end
	for r in roots do
		blockStair(r)
	end
	local n = 0
	for _ in stairsDone do
		n += 1
	end
	return n
end

local function scanAvoid()
	scanStairs()
	local list = {}
	if Config.AvoidAllProps then
		scanProps(list)
	end
	for _, d in workspace:GetDescendants() do
		if (d:IsA("Model") or d:IsA("BasePart")) and nameMatches(d.Name) then
			table.insert(list, d)
		elseif isBelt(d) then
			table.insert(list, propFor(d :: BasePart))
		end
	end
	for _, t in CollectionService:GetTagged(AVOID_LABEL) do
		table.insert(list, t)
	end
	local depth = {}
	for _, d in list do
		local n, a = 0, d.Parent
		while a do
			n += 1
			a = a.Parent
		end
		depth[d] = n
	end
	-- Shallow-first so whole models are wrapped before their parts.
	table.sort(list, function(x, y)
		return depth[x] < depth[y]
	end)
	for _, d in list do
		avoidProp(d)
	end
	local count = 0
	for _ in avoided do
		count += 1
	end
	return count
end

if RunService:IsServer() and not workspace:GetAttribute("DanAvoidZonesInit") then
	workspace:SetAttribute("DanAvoidZonesInit", true)
	task.defer(function()
		local count = scanAvoid()
		print(string.format("[PathUtil] Dan avoid zones: %d props, %d staircases blocked", count, scanStairs()))
		for r, zs in stairZonesByRoot do
			local ok, cf, size = pcall(function()
				if r:IsA("Model") then
					return r:GetBoundingBox()
				end
				return (r :: any).CFrame, (r :: any).Size
			end)
			print(string.format("[PathUtil]   stairs: %s (%d zones%s)", r:GetFullName(), #zs,
				ok and size and string.format(", %.0fx%.0fx%.0f at Y %.1f", size.X, size.Y, size.Z, cf.Position.Y) or ""))
		end
		workspace:SetAttribute("DanStairZonesReady", true)
		workspace.DescendantAdded:Connect(function(d)
			task.defer(considerAvoid, d)
		end)
		CollectionService:GetInstanceAddedSignal(AVOID_LABEL):Connect(avoidProp)
		-- Belt scripts may switch on after load: rescan a few times.
		for _ = 1, 6 do
			task.wait(5)
			local n = scanAvoid()
			if n ~= count then
				count = n
				print(string.format("[PathUtil] Dan avoid zones now: %d props", n))
			end
		end
	end)
end

-- Is p inside any stair no-go volume?
local function insideStairZone(p: Vector3): boolean
	for i = #stairZoneList, 1, -1 do
		local z = stairZoneList[i]
		if not z.Parent then
			table.remove(stairZoneList, i)
		else
			local lp = z.CFrame:PointToObjectSpace(p)
			local hs = z.Size / 2
			if math.abs(lp.X) <= hs.X and math.abs(lp.Y) <= hs.Y and math.abs(lp.Z) <= hs.Z then
				return true
			end
		end
	end
	return false
end
PathUtil.InsideStairZone = insideStairZone

-- Short-lived avoid zone around one prop (look-ahead / stuck). Only prop-sized
-- things, never floors/walls/stairs/the bike, capped so the map can't fill up
-- with zones (that is what jammed the carry before). Returns true if made.
local function tempAvoid(part: BasePart, lifetime: number?): boolean
	if part:IsDescendantOf(getAvoidFolder()) then
		return false
	end
	local bike = workspace:FindFirstChild((Config.Workspace and Config.Workspace.EchoBike) or "EchoBike")
	if bike and part:IsDescendantOf(bike) then
		return false
	end
	if skipName(part) or stairRoot(part) then
		return false
	end
	local target: Instance = propFor(part)
	local a: Instance? = target
	while a and a ~= workspace do
		if avoided[a] or tempAvoided[a] then
			return false
		end
		a = a.Parent
	end
	local cf, size = boundsOf(target)
	if not cf or not size then
		return false
	end
	local half = worldHalf(cf, size)
	if math.max(half.X, half.Z) * 2 > (Config.TempAvoidMaxFootprint or 14) or half.Y * 2 > 14 then
		return false
	end
	if tempZoneCount >= (Config.TempAvoidMaxZones or 40) then
		return false
	end
	tempZoneCount += 1
	local vol = makeAvoidVolume(cf, size, Config.AvoidZonePadding or 0.75)
	vol.Name = "TempAvoidZone"
	tempAvoided[target] = vol
	task.delay(lifetime or Config.TempAvoidSeconds or 20, function()
		if tempAvoided[target] == vol then
			tempAvoided[target] = nil
		end
		if vol.Parent then
			vol:Destroy()
		end
		tempZoneCount -= 1
	end)
	return true
end

-- Remove any stair zone that covers one of these points (patrol route, Dan's
-- spawn, the bike): those spots are floor 2, so a zone there is a mistake that
-- would cut floor 2 off from pathfinding.
function PathUtil.ClearStairZonesAt(points: { Vector3 }): number
	local removed = 0
	for r, zs in stairZonesByRoot do
		for i = #zs, 1, -1 do
			local z = zs[i]
			local hit = false
			if z.Parent then
				for _, p in points do
					local lp = z.CFrame:PointToObjectSpace(p)
					local hs = z.Size / 2
					if math.abs(lp.X) <= hs.X and math.abs(lp.Y) <= hs.Y and math.abs(lp.Z) <= hs.Z then
						hit = true
						break
					end
				end
			end
			if hit then
				print("[PathUtil] Stair zone covered a floor-2 spot, removed:", r:GetFullName())
				z:Destroy()
				table.remove(zs, i)
				removed += 1
			end
		end
	end
	return removed
end

--[[
	When a walker gets physically stuck, wrap whatever small prop is right in
	front of it in a temporary avoid zone so the next path goes around it.
]]
function PathUtil.AvoidObstacleAhead(humanoid: Humanoid, root: BasePart, ignore: { Instance }, toward: Vector3?)
	local hip = humanoid.HipHeight > 0 and humanoid.HipHeight or 2
	local feetY = root.Position.Y - hip - root.Size.Y / 2
	local dir = humanoid.MoveDirection
	if toward then
		local d = Vector3.new(toward.X - root.Position.X, 0, toward.Z - root.Position.Z)
		if d.Magnitude > 0.1 then
			dir = d.Unit
		end
	end
	if dir.Magnitude < 0.1 then
		dir = Vector3.new(root.CFrame.LookVector.X, 0, root.CFrame.LookVector.Z)
	end
	if dir.Magnitude < 0.1 then
		return
	end
	dir = dir.Unit
	local center = Vector3.new(root.Position.X, feetY + 2.5, root.Position.Z) + dir * 2.5
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { getAvoidFolder(), table.unpack(ignore) }
	params.RespectCanCollide = true
	local parts = workspace:GetPartBoundsInBox(CFrame.new(center), Vector3.new(4, 4, 4), params)
	local made = {}
	for _, part in parts do
		local top = part.Position.Y + part.Size.Y / 2
		if top > feetY + 0.6 and tempAvoid(part, 25) then
			table.insert(made, propFor(part):GetFullName())
		end
	end
	-- Also whatever he's standing on, if it's a prop or a belt (not the floor).
	local rp = RaycastParams.new()
	rp.FilterType = Enum.RaycastFilterType.Exclude
	rp.FilterDescendantsInstances = { getAvoidFolder(), table.unpack(ignore) }
	rp.RespectCanCollide = true
	local hit = workspace:Raycast(root.Position, Vector3.new(0, -(hip + root.Size.Y + 3), 0), rp)
	if hit and hit.Instance:IsA("BasePart") then
		local under = hit.Instance :: BasePart
		local _, size = boundsOf(propFor(under))
		if size and (isBelt(under) or math.max(size.X, size.Z) <= 12) and tempAvoid(under, 25) then
			table.insert(made, propFor(under):GetFullName())
		end
	end
	if #made > 0 then
		print("[PathUtil] Stuck - going around:", table.concat(made, ", "))
	end
end

-- ════════════════════════════════════════════════════════════════════════════
-- Look-ahead steering: while walking, sweep a body-sized sphere ahead. Any
-- object in the way (props, walls, even non-colliding visible meshes the
-- navmesh can't see) gets a permanent avoid zone and the path is re-planned
-- around it BEFORE Dan touches it. If he's already right against it, he
-- side-steps to the clearest side first.
-- ════════════════════════════════════════════════════════════════════════════
local function sweepParams(ignore: { Instance }): RaycastParams
	local rp = RaycastParams.new()
	rp.FilterType = Enum.RaycastFilterType.Exclude
	rp.FilterDescendantsInstances = { getAvoidFolder(), table.unpack(ignore) }
	rp.IgnoreWater = true
	rp.RespectCanCollide = false -- also see visible non-colliding meshes
	return rp
end

local function isObstacleHit(hit: RaycastResult?): boolean
	if not hit then
		return false
	end
	local part = hit.Instance
	if not part:IsA("BasePart") then
		return false
	end
	if hit.Normal.Y > 0.7 then
		return false -- floor / ramp surface, walkable
	end
	if not part.CanCollide and part.Transparency >= 0.9 then
		return false -- invisible trigger / zone
	end
	local lname = string.lower(part.Name)
	if string.find(lname, "stair", 1, true) or string.find(lname, "step", 1, true) or string.find(lname, "ramp", 1, true) then
		return false
	end
	local model = part:FindFirstAncestorOfClass("Model")
	if model and model:FindFirstChildOfClass("Humanoid") then
		return false
	end
	-- The EchoBike is the destination, never an obstacle to route around.
	local bike = workspace:FindFirstChild((Config.Workspace and Config.Workspace.EchoBike) or "EchoBike")
	if bike and (part == bike or part:IsDescendantOf(bike)) then
		return false
	end
	return true
end

local function feetY(humanoid: Humanoid, root: BasePart): number
	local hip = humanoid.HipHeight > 0 and humanoid.HipHeight or 2
	return root.Position.Y - hip - root.Size.Y / 2
end

-- First obstacle within `dist` studs along flat `dir`, or nil.
function PathUtil.ObstacleAhead(humanoid: Humanoid, root: BasePart, dir: Vector3, dist: number, ignore: { Instance }): (BasePart?, number?)
	dir = Vector3.new(dir.X, 0, dir.Z)
	if dir.Magnitude < 0.05 or dist <= 0.2 then
		return nil, nil
	end
	dir = dir.Unit
	local fy = feetY(humanoid, root)
	local rp = sweepParams(ignore)
	local r = Config.LookAheadRadius or 1.1
	local best, bestD = nil, math.huge
	for _, hr in { { 0.8, 0.5 }, { 1.9, r }, { 3.6, r } } do -- knee, waist, chest
		local origin = Vector3.new(root.Position.X, fy + hr[1], root.Position.Z)
		local rad = hr[2]
		local ok, hit = pcall(function()
			return workspace:Spherecast(origin, rad, dir * dist, rp)
		end)
		if not ok then
			hit = workspace:Raycast(origin, dir * (dist + r), rp)
		end
		if isObstacleHit(hit) and hit.Distance < bestD then
			best, bestD = hit.Instance :: BasePart, hit.Distance
		end
	end
	return best, (best and bestD or nil)
end

-- Permanently wrap the thing that was hit (its prop model if prop-sized,
-- otherwise just that part) in an avoid zone. Returns true if a NEW zone was made.
function PathUtil.AvoidThing(part: BasePart): boolean
	-- Temporary + size-capped now (permanent zones piled up and jammed routes).
	local made = tempAvoid(part)
	if made then
		print("[PathUtil] Avoiding obstacle:", propFor(part):GetFullName())
	end
	return made
end

-- Step sideways to whichever side is clear (used when already up against something).
function PathUtil.SideStep(humanoid: Humanoid, root: BasePart, dir: Vector3, ignore: { Instance }, poll: (() -> ())?)
	dir = Vector3.new(dir.X, 0, dir.Z)
	if dir.Magnitude < 0.05 then
		return
	end
	dir = dir.Unit
	for _, deg in { 60, -60, 100, -100, 140, -140, 180 } do
		local d = CFrame.Angles(0, math.rad(deg), 0):VectorToWorldSpace(dir)
		if not PathUtil.ObstacleAhead(humanoid, root, d, 4, ignore) then
			humanoid:MoveTo(root.Position + d * 3.5)
			local untilT = os.clock() + 0.7
			while os.clock() < untilT do
				if poll then
					poll()
				end
				task.wait(0.05)
			end
			return
		end
	end
end

-- Lowest Y a walker may ever go (set by DanAI as the "DanFloorMinY" attribute on
-- Dan's model). Any path that dips below it (down to the first floor) is thrown out.
local function floorMinFor(humanoid: Humanoid): number?
	local m = humanoid.Parent
	if Config.DanNeverLeaveFloor == false or not m then
		return nil
	end
	local v = m:GetAttribute("DanFloorMinY")
	return typeof(v) == "number" and v or nil
end
PathUtil.FloorMinFor = floorMinFor

local function pathLeavesFloor(humanoid: Humanoid, wps: { PathWaypoint }): boolean
	local minY = floorMinFor(humanoid)
	if not minY then
		return false
	end
	for _, w in wps do
		if w.Position.Y < minY then
			return true
		end
	end
	return false
end
PathUtil.PathLeavesFloor = pathLeavesFloor

function PathUtil.CreatePath()
	return PathfindingService:CreatePath({
		AgentRadius = Config.AgentRadius,
		AgentHeight = Config.AgentHeight,
		AgentCanJump = false,
		WaypointSpacing = Config.WaypointSpacing,
		Costs = pathCosts(),
	})
end

function PathUtil.ComputeWaypoints(from: Vector3, to: Vector3): ({ PathWaypoint }, boolean)
	local path = PathUtil.CreatePath()
	local ok = pcall(function()
		path:ComputeAsync(from, to)
	end)
	if not ok or path.Status ~= Enum.PathStatus.Success then
		return {}, false
	end
	return path:GetWaypoints(), true
end

--[[
	Walk a humanoid along waypoints. cancelFn() -> true aborts early.
	Jump waypoints are skipped (move to position only) — never jump.
]]
function PathUtil.FollowWaypoints(
	humanoid: Humanoid,
	root: BasePart,
	waypoints: { PathWaypoint },
	cancelFn: (() -> boolean)?
): boolean
	local lookIgnore = PathUtil.CharacterIgnoreList({ humanoid.Parent :: Instance })
	if pathLeavesFloor(humanoid, waypoints) then
		humanoid:MoveTo(root.Position) -- never head down to the first floor
		return false
	end
	for _, wp in waypoints do
		if cancelFn and cancelFn() then
			return false
		end
		-- Never jump over props
		humanoid.Jump = false
		humanoid:MoveTo(wp.Position)
		local finished = false
		local conn
		conn = humanoid.MoveToFinished:Connect(function(_reached)
			finished = true
			if conn then
				conn:Disconnect()
			end
		end)
		local deadline = os.clock() + 4
		local nextLook = 0
		while not finished and os.clock() < deadline do
			if cancelFn and cancelFn() then
				if conn then
					conn:Disconnect()
				end
				return false
			end
			if os.clock() >= nextLook then
				nextLook = os.clock() + 0.12
				local to = wp.Position - root.Position
				local flat = Vector3.new(to.X, 0, to.Z).Magnitude
				local part, d = PathUtil.ObstacleAhead(humanoid, root, to, math.min(2.5, flat), lookIgnore)
				if part then
					local fresh = PathUtil.AvoidThing(part)
					if not fresh or (d or 9) < 1.5 then
						PathUtil.SideStep(humanoid, root, to, lookIgnore, nil)
					end
					if conn then
						conn:Disconnect()
					end
					task.wait(0.3) -- navmesh picks up the zone; caller re-plans
					return false
				end
			end
			task.wait(0.05)
		end
		if conn then
			conn:Disconnect()
		end
		if not finished then
			return false
		end
	end
	return true
end

function PathUtil.MoveToward(humanoid: Humanoid, targetPos: Vector3, cancelFn: (() -> boolean)?)
	humanoid.Jump = false
	local root = humanoid.Parent and humanoid.Parent:FindFirstChild("HumanoidRootPart")
	if not root then
		humanoid:MoveTo(targetPos)
		return
	end
	-- Keep destination on roughly the same height so we don't try to climb
	local flatTarget = Vector3.new(targetPos.X, root.Position.Y, targetPos.Z)
	local waypoints, ok = PathUtil.ComputeWaypoints(root.Position, flatTarget)
	-- ComputeAsync yields: a stale chase/patrol task must not steer the humanoid
	-- after it was cancelled (e.g. Dan started carrying a caught player).
	if cancelFn and cancelFn() then
		return
	end
	local minY = floorMinFor(humanoid)
	if minY and targetPos.Y < minY then
		humanoid:MoveTo(root.Position) -- target is downstairs: don't go
		task.wait(0.3)
		return
	end
	if ok and #waypoints > 0 then
		PathUtil.FollowWaypoints(humanoid, root :: BasePart, waypoints, cancelFn)
	else
		if minY then
			-- No route found: take a short step toward the target instead of a long blind walk.
			local d = flatTarget - root.Position
			if d.Magnitude > 6 then
				flatTarget = root.Position + d.Unit * 6
			end
		end
		humanoid:MoveTo(flatTarget)
		local deadline = os.clock() + 4
		local done = false
		local conn = humanoid.MoveToFinished:Connect(function()
			done = true
		end)
		while not done and os.clock() < deadline do
			if cancelFn and cancelFn() then
				break
			end
			task.wait(0.05)
		end
		conn:Disconnect()
	end
end

-- ════════════════════════════════════════════════════════════════════════════
-- Carry pathing
-- ════════════════════════════════════════════════════════════════════════════

-- Bigger agent first (carrier + the body held overhead / in front), then
-- progressively tighter so narrow doorways still work.
local DEFAULT_CARRY_TIERS = {
	{ AgentRadius = 3.25, AgentHeight = 7, WaypointSpacing = 4 },
	{ AgentRadius = 2.5, AgentHeight = 6.5, WaypointSpacing = 4 },
	{ AgentRadius = 2, AgentHeight = 5.5, WaypointSpacing = 3 },
}

local function carryTiers()
	return Config.CarryAgentTiers or DEFAULT_CARRY_TIERS
end

local function flatDist(a: Vector3, b: Vector3): number
	return Vector3.new(a.X - b.X, 0, a.Z - b.Z).Magnitude
end

local function feetPosition(humanoid: Humanoid, root: BasePart): Vector3
	local hip = humanoid.HipHeight > 0 and humanoid.HipHeight or 2
	return root.Position - Vector3.new(0, hip + root.Size.Y / 2, 0)
end

-- Characters move around — they're never treated as walls for these checks.
function PathUtil.CharacterIgnoreList(extra: { Instance }?): { Instance }
	local list: { Instance } = {}
	for _, inst in extra or {} do
		table.insert(list, inst)
	end
	for _, plr in Players:GetPlayers() do
		if plr.Character then
			table.insert(list, plr.Character)
		end
	end
	for _, child in workspace:GetChildren() do
		if child:IsA("Model") and child:FindFirstChildOfClass("Humanoid") then
			table.insert(list, child)
		end
	end
	return list
end

local function rayParams(ignore: { Instance }): RaycastParams
	local p = RaycastParams.new()
	p.FilterType = Enum.RaycastFilterType.Exclude
	p.FilterDescendantsInstances = ignore
	p.IgnoreWater = true
	p.RespectCanCollide = true
	return p
end

local function overlapParams(ignore: { Instance }): OverlapParams
	local p = OverlapParams.new()
	p.FilterType = Enum.RaycastFilterType.Exclude
	p.FilterDescendantsInstances = ignore
	p.RespectCanCollide = true
	return p
end

-- Floor directly under pos (walkable surface), or nil.
function PathUtil.GroundPoint(pos: Vector3, ignore: { Instance }, up: number?, down: number?): (Vector3?, Instance?)
	local origin = pos + Vector3.new(0, up or 3, 0)
	local hit = workspace:Raycast(origin, Vector3.new(0, -((up or 3) + (down or 12)), 0), rayParams(ignore))
	if hit and hit.Normal.Y > 0.6 then
		return hit.Position, hit.Instance
	end
	return nil, nil
end

-- Is a person-sized column standing on floorPos free of collidable geometry?
function PathUtil.IsSpotClear(floorPos: Vector3, ignore: { Instance }, radius: number?, height: number?): boolean
	local r = radius or 1.5
	local h = height or 5
	local box = CFrame.new(floorPos + Vector3.new(0, 0.6 + h / 2, 0))
	local parts = workspace:GetPartBoundsInBox(box, Vector3.new(r * 2, h, r * 2), overlapParams(ignore))
	return #parts == 0
end

--[[
	Straight segment check (used only when pathfinding totally fails):
	a sphere swept at waist and at carried-body height must hit nothing, and
	there must be floor under the whole segment (no walking off ledges).
]]
function PathUtil.SegmentClear(humanoid: Humanoid, root: BasePart, goal: Vector3, ignore: { Instance }, radius: number?): boolean
	local r = radius or 1.25
	local feet = feetPosition(humanoid, root)
	local params = rayParams(ignore)
	local delta = Vector3.new(goal.X - feet.X, goal.Y - feet.Y, goal.Z - feet.Z)
	if delta.Magnitude < 0.5 then
		return true
	end
	for _, h in { 0.4, 2.5, 4.5 } do
		local origin = feet + Vector3.new(0, h + r, 0)
		local ok, hit = pcall(function()
			return workspace:Spherecast(origin, r, delta, params)
		end)
		if not ok then
			hit = workspace:Raycast(origin, delta, params)
		end
		if hit then
			return false
		end
	end
	local steps = math.max(1, math.ceil(delta.Magnitude / 2.5))
	for i = 1, steps do
		local p = feet + delta * (i / steps)
		if not PathUtil.GroundPoint(p, ignore, 2.5, 4) then
			return false
		end
	end
	return true
end

local function projectedHalfExtent(cf: CFrame, size: Vector3, axis: Vector3): number
	return math.abs(axis:Dot(cf.RightVector)) * size.X / 2
		+ math.abs(axis:Dot(cf.UpVector)) * size.Y / 2
		+ math.abs(axis:Dot(cf.LookVector)) * size.Z / 2
end

--[[
	Floor points next to the EchoBike seat (beside / in front / behind the
	bike, outside its bounding box). Returns the clear ones first, ordered by
	preference: seat sides, then diagonals, front, back, then a wider ring.
]]
function PathUtil.BikeApproachPoints(bike: Instance, seat: BasePart, ignore: { Instance }, clearance: number?): { Vector3 }
	local cf, size
	if bike:IsA("Model") then
		cf, size = bike:GetBoundingBox()
	elseif bike:IsA("BasePart") then
		cf, size = bike.CFrame, bike.Size
	else
		cf, size = seat.CFrame, seat.Size
	end
	local right = Vector3.new(seat.CFrame.RightVector.X, 0, seat.CFrame.RightVector.Z)
	right = right.Magnitude > 0.01 and right.Unit or Vector3.xAxis
	local look = right:Cross(Vector3.yAxis) -- horizontal forward (seat LookVector)
	if look:Dot(seat.CFrame.LookVector) < 0 then
		look = -look
	end
	local center = cf.Position
	local hx = projectedHalfExtent(cf, size, right)
	local hz = projectedHalfExtent(cf, size, look)
	local bottomY = center.Y - projectedHalfExtent(cf, size, Vector3.yAxis)
	local seatZ = math.clamp((seat.Position - center):Dot(look), -hz, hz)
	local base = Vector3.new(center.X, seat.Position.Y, center.Z)
	local clear = clearance or 3.25

	local dirs = {
		{ 1, 0 }, { -1, 0 }, -- beside the seat
		{ 1, 1 }, { -1, 1 }, { 1, -1 }, { -1, -1 }, -- diagonals
		{ 0, 1 }, { 0, -1 }, -- front / back
	}
	local clearPts, fallbackPts = {}, {}
	-- Bike stays IN the ground/overlap tests (a spot inside the bike is rejected).
	for ring = 0, 1 do
		local extra = clear + ring * 2.5
		for _, d in dirs do
			local x = d[1] * (hx + extra)
			local z = if d[2] == 0 then seatZ else d[2] * (hz + extra)
			local p = base + right * x + look * z
			local floor, hitInst = PathUtil.GroundPoint(p, ignore, 3, 14)
			if floor and hitInst and not hitInst:IsDescendantOf(bike) and math.abs(floor.Y - bottomY) <= 4 then
				if PathUtil.IsSpotClear(floor, ignore, 1.5, 5) then
					table.insert(clearPts, floor)
				else
					table.insert(fallbackPts, floor)
				end
			elseif ring == 0 then
				table.insert(fallbackPts, Vector3.new(p.X, bottomY, p.Z))
			end
		end
	end
	for _, p in fallbackPts do
		table.insert(clearPts, p)
	end
	return clearPts
end

-- Ghost a carried character: no collisions, no mass. Returns restore().
local GHOST_GROUP = "DanCarriedGhost"
local function ensureGhostGroup(): boolean
	local ok = pcall(function()
		if not PhysicsService:IsCollisionGroupRegistered(GHOST_GROUP) then
			PhysicsService:RegisterCollisionGroup(GHOST_GROUP)
		end
		for _, g in PhysicsService:GetRegisteredCollisionGroups() do
			PhysicsService:CollisionGroupSetCollidable(GHOST_GROUP, g.name, false)
		end
	end)
	return ok
end

function PathUtil.GhostCarried(character: Model): () -> ()
	local saved = {}
	local useGroup = ensureGhostGroup()
	local function ghost(p: Instance)
		if p:IsA("BasePart") and not saved[p] then
			saved[p] = { p.CanCollide, p.Massless, p.CollisionGroup }
			p.CanCollide = false
			p.Massless = true
			if useGroup then
				p.CollisionGroup = GHOST_GROUP
			end
		end
	end
	for _, p in character:GetDescendants() do
		ghost(p)
	end
	local conn = character.DescendantAdded:Connect(ghost)
	local restored = false
	return function()
		if restored then
			return
		end
		restored = true
		conn:Disconnect()
		for p, v in saved do
			if p.Parent then
				p.CanCollide = v[1]
				p.Massless = v[2]
				pcall(function()
					p.CollisionGroup = v[3]
				end)
			end
		end
	end
end

-- ════════════════════════════════════════════════════════════════════════════
-- Smooth navigator (Dan chase / patrol / carry)
--   * paths are computed in the background while he keeps walking
--   * waypoints he has already passed are skipped, he never stops at each one
--   * short, verified-clear, level straight lines are walked directly
--   * stuck / blocked -> quick side-step + replan (never stands frozen)
--   * every path is checked against the floor-2 lock; stair zones are walls
-- ════════════════════════════════════════════════════════════════════════════
local Nav = {}
Nav.__index = Nav

local function defaultAgents()
	return Config.DanAgentTiers or {
		{ AgentRadius = Config.AgentRadius or 2, AgentHeight = Config.AgentHeight or 5, WaypointSpacing = Config.WaypointSpacing or 4 },
	}
end

local function makePath(agent)
	return PathfindingService:CreatePath({
		AgentRadius = agent.AgentRadius,
		AgentHeight = agent.AgentHeight,
		AgentCanJump = false,
		WaypointSpacing = agent.WaypointSpacing or 4,
		Costs = pathCosts(),
	})
end

local function pathLen(from: Vector3, wps: { PathWaypoint }): number
	local len, prev = 0, from
	for _, w in wps do
		len += (w.Position - prev).Magnitude
		prev = w.Position
	end
	return len
end

function PathUtil.NewNavigator(humanoid: Humanoid, root: BasePart, opts: any?)
	opts = opts or {}
	local self = setmetatable({}, Nav) :: any
	self.humanoid = humanoid
	self.root = root
	self.agents = opts.agents or defaultAgents()
	self.extraIgnore = opts.ignore or {}
	self.maxGoals = opts.maxGoals or 3
	self.ignore = {}
	self.ignoreAt = -math.huge
	self.wps = nil
	self.idx = 1
	self.goalIdx = nil
	self.path = nil
	self.blockedConn = nil
	self.planning = false
	self.token = 0
	self.lastPlan = -math.huge
	self.planNotBefore = 0
	self.planGoal = nil
	self.blocked = false
	self.moveTarget = nil
	self.lastMoveTo = 0
	self.stuckPos = root.Position
	self.stuckClock = os.clock()
	self.stuckCount = 0
	self.sideUntil = 0
	self.sideTarget = nil
	self.lookAt = 0
	self.lookSkip = {}
	self.tierHint = 1
	self.noPath = 0
	self.excluded = {}
	self.goalFails = {}
	self.directAt = 0
	self.directOk = false
	self.directGoal = nil
	self.directRadius = opts.directRadius or 1.2
	self.reachedIdx = nil
	self.lastReason = "no route"
	self:_refreshIgnore()
	return self
end

function Nav:_refreshIgnore()
	if os.clock() - self.ignoreAt > 2 then
		local extra = table.clone(self.extraIgnore)
		table.insert(extra, self.humanoid.Parent)
		self.ignore = PathUtil.CharacterIgnoreList(extra)
		self.ignoreAt = os.clock()
	end
end

function Nav:_moveTo(p: Vector3, force: boolean?)
	local now = os.clock()
	if self.moveTarget == nil then
		self.stuckPos, self.stuckClock = self.root.Position, now
	end
	if force or not self.moveTarget or (self.moveTarget - p).Magnitude > 0.3 or now - self.lastMoveTo > 1 then
		self.humanoid.Jump = false
		self.humanoid:MoveTo(p)
		self.moveTarget = p
		self.lastMoveTo = now
	end
end

function Nav:_hold()
	if self.moveTarget ~= nil then
		self.humanoid:MoveTo(self.root.Position)
		self.moveTarget = nil
	end
end

function Nav:Stop()
	self.token += 1
	self.planning = false
	self.wps = nil
	self.path = nil
	if self.blockedConn then
		self.blockedConn:Disconnect()
		self.blockedConn = nil
	end
	self.blocked = false
	self.sideUntil = 0
	if self.root.Parent then
		self.humanoid:MoveTo(self.root.Position)
	end
	self.moveTarget = nil
end

-- New destination: forget failures from the old one.
function Nav:Reset()
	self:Stop()
	self.excluded = {}
	self.goalFails = {}
	self.noPath = 0
	self.stuckCount = 0
	self.planGoal = nil
	self.lookSkip = {}
	self.stuckPos, self.stuckClock = self.root.Position, os.clock()
end

function Nav:Destroy()
	self:Stop()
end

-- Is the straight line to goal level floor, clear of anything he'd bump into
-- or step over, never onto stairs or below floor 2?
function Nav:_directClear(goal: Vector3): boolean
	local h, r = self.humanoid, self.root
	local feet = feetPosition(h, r)
	local minY = floorMinFor(h)
	local gGround = PathUtil.GroundPoint(goal, self.ignore, 1, 8)
	if not gGround or math.abs(gGround.Y - feet.Y) > 1.25 then
		return false
	end
	if minY and gGround.Y < minY then
		return false
	end
	local flatGoal = Vector3.new(goal.X, feet.Y, goal.Z)
	local delta = flatGoal - feet
	local dist = delta.Magnitude
	if dist < 0.5 then
		return true
	end
	local params = rayParams(self.ignore)
	local rad = self.directRadius
	for _, hh in { 0.35, 2.4 } do
		local origin = feet + Vector3.new(0, hh + rad, 0)
		local ok, hit = pcall(function()
			return workspace:Spherecast(origin, rad, delta, params)
		end)
		if not ok then
			hit = workspace:Raycast(origin, delta, params)
		end
		if hit then
			return false
		end
	end
	local steps = math.max(1, math.ceil(dist / 2))
	for i = 1, steps do
		local p = feet + delta * (i / steps)
		local gp = PathUtil.GroundPoint(p, self.ignore, 1.5, 4)
		if not gp or math.abs(gp.Y - feet.Y) > 1 then
			return false
		end
		if insideStairZone(gp + Vector3.new(0, 1, 0)) then
			return false
		end
	end
	return true
end

-- Quick step to whichever side is clear and level. Returns true if started.
function Nav:_sideStep(dir: Vector3): boolean
	dir = Vector3.new(dir.X, 0, dir.Z)
	if dir.Magnitude < 0.05 then
		local lv = self.root.CFrame.LookVector
		dir = Vector3.new(lv.X, 0, lv.Z)
	end
	if dir.Magnitude < 0.05 then
		return false
	end
	dir = dir.Unit
	local h, r = self.humanoid, self.root
	local feet = feetPosition(h, r)
	local minY = floorMinFor(h)
	-- Keep the last successful side during repeated avoidance, instead of flipping at each retry.
	local sign = self.avoidSign or 1
	for _, deg in { 40, -40, 75, -75, 120, -120, 180 } do
		local d = CFrame.Angles(0, math.rad(deg * sign), 0):VectorToWorldSpace(dir)
		if not PathUtil.ObstacleAhead(h, r, d, 3.5, self.ignore) then
			local p = r.Position + d * 3
			local gp = PathUtil.GroundPoint(Vector3.new(p.X, feet.Y, p.Z), self.ignore, 1.5, 4)
			if gp and math.abs(gp.Y - feet.Y) <= 1 and (not minY or gp.Y >= minY)
				and not insideStairZone(gp + Vector3.new(0, 1, 0)) then
				self.sideTarget = Vector3.new(p.X, r.Position.Y, p.Z)
				self.avoidSign = if deg < 0 then -sign else sign
				self.sideUntil = os.clock() + 0.45
				self:_moveTo(self.sideTarget, true)
				self.blocked = true
				return true
			end
		end
	end
	return false
end

-- Something solid right ahead that the navmesh missed? Wrap it in a short-lived
-- zone and replan around it. Returns true when he should not keep walking.
function Nav:_lookAhead(target: Vector3): boolean
	local now = os.clock()
	if now - self.lookAt < 0.15 then
		return false
	end
	self.lookAt = now
	local to = target - self.root.Position
	local flat = Vector3.new(to.X, 0, to.Z).Magnitude
	if flat < 0.75 then
		return false
	end
	local ign = self.ignore
	if next(self.lookSkip) then
		ign = table.clone(self.ignore)
		for p in self.lookSkip do
			table.insert(ign, p)
		end
	end
	local part, d = PathUtil.ObstacleAhead(self.humanoid, self.root, to, math.min(2.75, flat), ign)
	if not part then
		return false
	end
	if tempAvoid(part) then
		self.blocked = true
		self.planNotBefore = now + 0.2
		if not ((d or 9) < 1.4 and self:_sideStep(to)) then
			self:_hold()
		end
		return true
	end
	self.lookSkip[part] = true -- not a prop (too big / structure): stop reacting to it
	return false
end

function Nav:_stuckCheck(target: Vector3): string
	local now = os.clock()
	if now - self.stuckClock < 0.8 then
		return "moving"
	end
	local pos = self.root.Position
	local moved = flatDist(pos, self.stuckPos)
	self.stuckPos, self.stuckClock = pos, now
	local wants = flatDist(pos, target) > 1.5 and self.humanoid.WalkSpeed > 1
	if wants and moved < 0.8 then
		self.stuckCount += 1
		pcall(PathUtil.AvoidObstacleAhead, self.humanoid, self.root, self.ignore, target)
		self:_sideStep(target - pos)
		self.blocked = true
		self.wps = nil
		self.planNotBefore = now + 0.15
		if self.goalIdx then
			self.goalFails[self.goalIdx] = (self.goalFails[self.goalIdx] or 0) + 1
			if self.goalFails[self.goalIdx] >= 3 then
				self.excluded[self.goalIdx] = true
			end
		end
		if self.stuckCount >= 4 then
			self.stuckCount = 0
			self.lastReason = "stuck"
			return "stuck"
		end
	elseif moved >= 2 then
		self.stuckCount = 0
	end
	return "moving"
end

function Nav:_compute(from: Vector3, goals: { Vector3 }, ring: boolean?)
	local order = {}
	for i in goals do
		if not self.excluded[i] then
			table.insert(order, i)
		end
	end
	if #order == 0 then
		self.excluded = {}
		self.goalFails = {}
		for i in goals do
			table.insert(order, i)
		end
	end
	table.sort(order, function(a, b)
		return (goals[a] - from).Magnitude < (goals[b] - from).Magnitude
	end)
	while #order > self.maxGoals do
		table.remove(order)
	end
	local tierOrder = { math.clamp(self.tierHint, 1, #self.agents) }
	for ti = 1, #self.agents do
		if ti ~= tierOrder[1] then
			table.insert(tierOrder, ti)
		end
	end
	local floorRejected = false
	local statuses = {}
	for _, ti in tierOrder do
		local best, bestW, bestI, bestLen = nil, nil, nil, math.huge
		for _, gi in order do
			local g = goals[gi]
			local path = makePath(self.agents[ti])
			local ok, perr = pcall(function()
				path:ComputeAsync(from, g)
			end)
			statuses[if ok then path.Status.Name else ("error " .. tostring(perr))] = true
			if ok and path.Status == Enum.PathStatus.Success then
				local wps = path:GetWaypoints()
				if #wps > 0 then
					if pathLeavesFloor(self.humanoid, wps) then
						floorRejected = true
					else
						local len = pathLen(from, wps)
						if len < bestLen then
							best, bestW, bestI, bestLen = path, wps, gi, len
						end
						if len <= (g - from).Magnitude * 1.2 + 3 then
							break -- clearly direct: good enough
						end
					end
				end
			end
		end
		if best then
			return best, bestW, bestI, ti, nil
		end
	end
	-- Goal unreachable (e.g. only route is downstairs): try floor spots around it.
	if ring and goals[1] then
		local c = goals[1]
		local minY = floorMinFor(self.humanoid)
		local cands = {}
		for _, rad in { 4, 8 } do
			for k = 0, 7 do
				local a = k * math.pi / 4
				local gp = PathUtil.GroundPoint(c + Vector3.new(math.cos(a) * rad, 0, math.sin(a) * rad), self.ignore, 3, 8)
				if gp and (not minY or gp.Y >= minY) and not insideStairZone(gp + Vector3.new(0, 1, 0)) then
					table.insert(cands, gp)
				end
			end
		end
		table.sort(cands, function(a, b)
			return (a - from).Magnitude < (b - from).Magnitude
		end)
		local agent = self.agents[#self.agents]
		for i = 1, math.min(5, #cands) do
			local path = makePath(agent)
			local ok = pcall(function()
				path:ComputeAsync(from, cands[i])
			end)
			if ok and path.Status == Enum.PathStatus.Success then
				local wps = path:GetWaypoints()
				if #wps > 0 and not pathLeavesFloor(self.humanoid, wps) then
					return path, wps, nil, #self.agents, nil
				end
			end
		end
	end
	-- Next plan tries the other goals first.
	for _, gi in order do
		self.excluded[gi] = true
	end
	local names = {}
	for n in statuses do
		table.insert(names, n)
	end
	local g1 = goals[order[1] or 1]
	return nil, nil, nil, nil, string.format("%s [%s] from (%.0f,%.1f,%.0f)%s to (%.0f,%.1f,%.0f)",
		floorRejected and "only route leaves floor 2" or "no route", table.concat(names, ","),
		from.X, from.Y, from.Z, insideStairZone(from) and " INSIDE STAIR ZONE" or "",
		g1 and g1.X or 0, g1 and g1.Y or 0, g1 and g1.Z or 0)
end

function Nav:_adopt(path, wps: { PathWaypoint }, gi: number?)
	if self.blockedConn then
		self.blockedConn:Disconnect()
	end
	self.blocked = false
	self.path = path
	self.blockedConn = path.Blocked:Connect(function(bi)
		if self.path == path and bi >= self.idx - 1 then
			self.blocked = true
		end
	end)
	self.wps = wps
	self.goalIdx = gi
	-- Skip waypoints already behind him (he kept moving while this computed).
	local pos = self.root.Position
	local best, bestD = 1, math.huge
	for i = 1, math.min(#wps, 8) do
		local d = flatDist(pos, wps[i].Position)
		if d < bestD then
			best, bestD = i, d
		end
	end
	local idx = best
	if idx < #wps then
		local a, b = wps[idx].Position, wps[idx + 1].Position
		local seg = Vector3.new(b.X - a.X, 0, b.Z - a.Z)
		local toMe = Vector3.new(pos.X - a.X, 0, pos.Z - a.Z)
		if bestD < 2.25 or (seg.Magnitude > 0.05 and toMe:Dot(seg) > 0) then
			idx += 1
		end
	end
	self.idx = idx
end

function Nav:_startPlan(goals: { Vector3 }, ring: boolean?)
	local now = os.clock()
	if self.planning or now < self.planNotBefore then
		return
	end
	self.planning = true
	self.lastPlan = now
	self.token += 1
	local token = self.token
	local from = self.root.Position
	local gcopy = table.clone(goals)
	task.spawn(function()
		local ok, path, wps, gi, ti, reason = pcall(self._compute, self, from, gcopy, ring)
		if token ~= self.token then
			return
		end
		self.planning = false
		if ok and path and wps then
			self.tierHint = ti or 1
			self:_adopt(path, wps, gi)
			self.planGoal = gcopy[gi or 1]
			self.noPath = 0
		else
			self.noPath += 1
			self.lastReason = ok and (reason or "no route") or tostring(path)
			self.planGoal = gcopy[1]
			self.planNotBefore = os.clock() + 0.35
		end
	end)
end

--[[
	nav:Step(goals, opts) -> "arrived" | "moving" | "planning" | "nopath" | "stuck"
	Call every ~0.05-0.1 s. goals: candidate destinations (nearest reachable wins).
	opts: arrive, arriveY, directRange, replanInterval, replanMove, ring, wpReach
]]
function Nav:Step(goals: { Vector3 }, opts: any?): string
	opts = opts or {}
	self:_refreshIgnore()
	local h, r = self.humanoid, self.root
	local now = os.clock()
	local pos = r.Position
	local feet = feetPosition(h, r)
	local arrive, arriveY = opts.arrive or 2, opts.arriveY or 4.5
	for i, g in goals do
		if flatDist(feet, g) <= arrive and math.abs(feet.Y - g.Y) <= arriveY then
			self.reachedIdx = i
			return "arrived"
		end
	end
	if now < self.sideUntil and self.sideTarget and flatDist(pos, self.sideTarget) > 0.9 then
		self:_moveTo(self.sideTarget)
		return "moving"
	end
	self.sideTarget = nil
	local goal = goals[1]
	local nearest, nd = nil, math.huge
	for i, g in goals do
		if not self.excluded[i] then
			local d = flatDist(feet, g)
			if d < nd then
				nearest, nd = g, d
			end
		end
	end
	nearest = nearest or goal

	-- Close and the way is clear: walk straight at it (smooth, no path lag).
	local directRange = opts.directRange or 0
	if nearest and directRange > 0 and nd <= directRange then
		if now - self.directAt > 0.15 or not self.directGoal or flatDist(self.directGoal, nearest) > 1.5 then
			self.directAt = now
			self.directGoal = nearest
			self.directOk = self:_directClear(nearest)
		end
		if self.directOk then
			if self.planning then
				self.token += 1
				self.planning = false
			end
			self.wps = nil
			self.noPath = 0
			if self:_lookAhead(nearest) then
				self.directOk = false
				return "moving"
			end
			self:_moveTo(nearest)
			return self:_stuckCheck(nearest)
		end
	end

	local needPlan = self.wps == nil or self.blocked or self.idx > #self.wps
	if not needPlan and opts.replanInterval and now - self.lastPlan >= opts.replanInterval then
		if opts.replanMove == nil or (self.planGoal and goal and flatDist(self.planGoal, goal) > opts.replanMove) then
			needPlan = true
		end
	end
	if needPlan then
		self:_startPlan(goals, opts.ring)
	end

	local wps = self.wps
	if wps and self.idx <= #wps then
		local reach = opts.wpReach or 2.25
		while self.idx <= #wps do
			local wp = wps[self.idx].Position
			local d = flatDist(pos, wp)
			if d < reach and math.abs(wp.Y - feet.Y) < 4 then
				self.idx += 1
			elseif self.idx < #wps then
				local nxt = wps[self.idx + 1].Position
				local seg = Vector3.new(nxt.X - wp.X, 0, nxt.Z - wp.Z)
				local toMe = Vector3.new(pos.X - wp.X, 0, pos.Z - wp.Z)
				if d < 4 and seg.Magnitude > 0.05 and toMe:Dot(seg) > 0 then
					self.idx += 1
				else
					break
				end
			else
				break
			end
		end
		if self.idx <= #wps then
			local target = wps[self.idx].Position
			if self:_lookAhead(target) then
				return "moving"
			end
			self:_moveTo(target)
			return self:_stuckCheck(target)
		end
		-- Walked the whole path but not quite there: last short leg if clear.
		if nearest and self:_directClear(nearest) then
			self:_moveTo(nearest)
			return self:_stuckCheck(nearest)
		end
		self.wps = nil
		self:_startPlan(goals, opts.ring)
	end

	if self.planning then
		return "planning" -- keeps walking toward the last point while it computes
	end
	if self.noPath > 0 then
		-- No route: walk a short, verified clear + level stretch toward the goal
		-- (never onto stairs / props); otherwise stand still (idle), not in place.
		local stepTo = nil
		if goal then
			local d = Vector3.new(goal.X - pos.X, 0, goal.Z - pos.Z)
			if d.Magnitude > 1 then
				local p = pos + d.Unit * math.min(6, d.Magnitude)
				if now - self.directAt > 0.3 or not self.directGoal or flatDist(self.directGoal, p) > 1.5 then
					self.directAt = now
					self.directGoal = p
					self.directOk = self:_directClear(p)
				end
				if self.directOk then
					stepTo = p
				end
			end
		end
		if stepTo then
			self:_moveTo(stepTo)
		else
			self:_hold()
		end
		return "nopath"
	end
	return "planning"
end

PathUtil.Navigator = Nav

--[[
	PathUtil.WalkCarry(humanoid, root, goals, opts) -> (reached, goal, reason)

	goals: candidate floor points (e.g. BikeApproachPoints), preferred first.
	opts:
	  check     () -> ()   error()/assert() to abort (propagated after cleanup)
	  deadline  os.clock() deadline
	  ignore    { Instance } excluded from raycasts (carrier + carried, etc.)
	  arrive    flat studs from goal counted as arrived (default 2)
	  onStep    () -> () called while walking (optional)

	Uses the smooth navigator with the carry agent tiers (bigger first, smaller
	only for tight doorways), background re-planning, waypoint skipping,
	quick side-steps when stuck and other bike sides when one is unreachable.
]]
function PathUtil.WalkCarry(humanoid: Humanoid, root: BasePart, goals: { Vector3 }, opts: any): (boolean, Vector3?, string?)
	opts = opts or {}
	local check = opts.check or function() end
	local deadline = opts.deadline or (os.clock() + 25)
	local nav = PathUtil.NewNavigator(humanoid, root, {
		agents = carryTiers(),
		ignore = opts.ignore,
		maxGoals = 4,
		directRadius = 1.4,
	})
	local ok, a, b, c = pcall(function()
		local lastLog = 0
		while os.clock() < deadline do
			check()
			if opts.onStep then
				opts.onStep()
			end
			local st = nav:Step(goals, {
				arrive = opts.arrive or 2,
				arriveY = 4,
				directRange = 12,
				wpReach = 2,
			})
			if st == "arrived" then
				return true, goals[nav.reachedIdx or 1], nil
			end
			if (st == "nopath" or st == "stuck") and os.clock() - lastLog > 2 then
				lastLog = os.clock()
				print("[PathUtil] Carry:", st, nav.lastReason)
			end
			task.wait(0.05)
		end
		return false, nil, "timeout (" .. tostring(nav.lastReason) .. ")"
	end)
	nav:Destroy()
	if not ok then
		error(a, 0)
	end
	return a, b, c
end

return PathUtil
