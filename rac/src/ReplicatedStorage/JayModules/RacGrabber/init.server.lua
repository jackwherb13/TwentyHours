-- Script (RunContext = Server): ReplicatedStorage/JayModules/RacGrabber/init.server.lua
-- Server-authoritative Legendary Grabber Hook:
-- raycast validation, exploit guards, smooth pull, safe standing landing, 1-use consumption, and logs.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")

if not RunService:IsServer() then
	return
end

local Config = require(script:WaitForChild("Config"))
local JayModules = ReplicatedStorage:WaitForChild("JayModules")
local JayConfig = require(JayModules:WaitForChild("Config"))

local remotesFolder = ReplicatedStorage:FindFirstChild("RacGrabberRemotes")
if not remotesFolder then
	remotesFolder = Instance.new("Folder")
	remotesFolder.Name = "RacGrabberRemotes"
	remotesFolder.Parent = ReplicatedStorage
end

local function ensureRemote(name)
	local r = remotesFolder:FindFirstChild(name)
	if not r then
		r = Instance.new("RemoteEvent")
		r.Name = name
		r.Parent = remotesFolder
	end
	return r
end

local RequestGrab = ensureRemote("RequestGrab")
local GrabFX = ensureRemote("GrabFX")

local activePull = {} -- [Player] = true while pulling
local lastRequestAt = {} -- grabber GrabberHook: [Player] = os.clock() of last accepted request
local SERVER_MIN_INTERVAL = 0.3 -- grabber GrabberHook
local FLOOR_CHECK_DIST = 20 -- grabber GrabberHook: max studs down to look for a floor under the landing
local MIN_FLOOR_NORMAL_Y = 0.6 -- grabber GrabberHook: floor must be mostly flat (walkable)
local racBoundsCache = nil -- { minX, maxX, minZ, maxZ }

print("RACBOOST|GRABBER|init")

local function inBox(pos, box)
	return pos.X >= box.minX and pos.X <= box.maxX
		and pos.Y >= box.minY and pos.Y <= box.maxY
		and pos.Z >= box.minZ and pos.Z <= box.maxZ
end

local function getRacXZBounds()
	if racBoundsCache then
		return racBoundsCache
	end
	local tour = workspace:FindFirstChild("RAC_Tour")
	if tour and tour:IsA("Model") then
		local ok, cf, size = pcall(function()
			return tour:GetBoundingBox()
		end)
		if ok and cf and size and size.X > 20 and size.Z > 20 then
			local p = cf.Position
			racBoundsCache = {
				minX = p.X - size.X * 0.5 - 2,
				maxX = p.X + size.X * 0.5 + 2,
				minZ = p.Z - size.Z * 0.5 - 2,
				maxZ = p.Z + size.Z * 0.5 + 2,
			}
			return racBoundsCache
		end
	end
	return Config.Guards.FallbackRacXZ
end

local function getSelectedItem(player)
	if _G.JayInventory and _G.JayInventory.GetSlots then
		local slots, sel = _G.JayInventory.GetSlots(player)
		if slots and sel then
			return slots[sel] or ""
		end
	end
	local f = player:FindFirstChild("JayInventory")
	if f then
		local v = f:GetAttribute("SelectedItem")
		if typeof(v) == "string" then
			return v
		end
	end
	return ""
end

-- grabber GrabberHook: real Dan carry flags. DanCarry (Config/DanCarry.lua:185-187) sets character
-- "MonsterCaptured" + "DanCaptured", player "DanControlsLocked", and Dan model "DanCarryTarget" = UserId.
local function isDanCarryFlagged(player)
	local char = player.Character
	if char and (char:GetAttribute("MonsterCaptured") == true or char:GetAttribute("DanCaptured") == true) then
		return true
	end
	for _, m in ipairs(workspace:GetChildren()) do
		if m:IsA("Model") then
			local target = m:GetAttribute("DanCarryTarget")
			if target ~= nil and target == player.UserId then
				return true
			end
		end
	end
	return false
end

local function isCarriedByDan(player)
	if isDanCarryFlagged(player) then
		return true
	end
	for _, m in ipairs(workspace:GetChildren()) do
		if m:IsA("Model") then
			local target = m:GetAttribute("DanCarryTarget")
			if target ~= nil and target == player.UserId then
				return true
			end
		end
	end
	return false
end

local function isPlayerBlockedState(player)
	if ReplicatedStorage:GetAttribute("RacHardcoreGameOver") == true then
		return "game_over"
	end
	if player:GetAttribute("RacEliminated") == true then
		return "eliminated"
	end
	if player:GetAttribute("RacEndingSafe") == true then
		return "ending"
	end
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if not char or not hum or hum.Health <= 0 or not hrp then
		return "dead"
	end
	if char:GetAttribute("JayCaptured") == true then
		-- RacIntro also sets JayCaptured while its shield is up (RacIntroSetJayCaptured)
		if char:GetAttribute("RacIntroSetJayCaptured") == true then
			return "intro_shield" -- grabber GrabberHook
		end
		return "caught_jay"
	end
	if isCarriedByDan(player) then
		return "carried_dan"
	end
	-- grabber GrabberHook: movement lock (same signals BoostItemsClient uses: DanControlsLocked, WalkSpeed 0,
	-- PlatformStand, seated, anchored root)
	if player:GetAttribute("DanControlsLocked") == true then
		return "movement_lock"
	end
	if hum.WalkSpeed <= 0 or hum.PlatformStand or hum.SeatPart ~= nil or hum.Sit or hrp.Anchored then
		return "movement_lock"
	end
	if workspace:GetAttribute("RacEndingActive") == true then -- grabber GrabberHook: ending sequence
		return "ending"
	end
	return nil
end

local function isLockerLocked(entryId)
	local details = workspace:FindFirstChild("RacDetails")
	local model = nil
	if details then
		for _, child in ipairs(details:GetDescendants()) do
			if child:IsA("Model") and (child:GetAttribute("RacDetailId") == entryId or child.Name == entryId) then
				model = child
				break
			end
		end
	end
	if not model then
		model = workspace:FindFirstChild(entryId, true)
	end
	if not model then
		-- If the keypad model isn't found, fail safe and treat as locked
		return true
	end
	local keypad = model:FindFirstChild("KeypadLock")
	local prompt = keypad and keypad:FindFirstChild("KeypadPrompt")
	if prompt and prompt:IsA("ProximityPrompt") then
		-- RacDetails sets ActionText = "Close" when open, "Enter code" when closed/locked
		return prompt.ActionText ~= "Close"
	end
	return true
end

-- grabber GrabberHook: is the player's own root inside this guard box?
local function playerInside(player, box)
	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	return hrp ~= nil and hrp:IsA("BasePart") and inBox(hrp.Position, box)
end

-- grabber GrabberHook: cigar chamber access, same rule as RacCigarRoom hasUnlocked():
-- workspace RacCigarTrialWon (trial already won) or player attribute CigarRoomUnlocked.
local function cigarAllowed(player)
	if workspace:GetAttribute("RacCigarTrialWon") == true then
		return true
	end
	if player:GetAttribute("CigarRoomUnlocked") == true then
		return true
	end
	for _, box in ipairs(Config.Guards.CigarRoom) do
		if playerInside(player, box) then -- already inside: allowed to move around in there
			return true
		end
	end
	return false
end

-- grabber GrabberHook: is (x, z) inside any { minX, maxX, minZ, maxZ } rect?
local function inRects(pos, rects)
	if not rects then
		return false
	end
	for _, r in ipairs(rects) do
		if pos.X >= r[1] and pos.X <= r[2] and pos.Z >= r[3] and pos.Z <= r[4] then
			return true
		end
	end
	return false
end

-- grabber GrabberHook: playable-volume check for a hit or landing point.
--  above_ceiling  : above the ceiling of the volume the point is in (per-volume ceiling, else storey default), or the roof
--  basement_locked: in the basement (Y < -1) unless the player is already in the basement
--  out_of_bounds  : below the basement floor, or outside the building footprint (exterior walls). The footprint is any
--                   floor-1 or floor-2 slab XZ plus the stairwell boxes, so stair openings are never out_of_bounds.
local function ceilingAt(pos, g)
	local base
	if pos.Y < (g.BasementMaxY or -1.0) then
		base = g.BasementCeilingY or -0.9
	elseif pos.Y < (g.FloorSplitY or 12.27) then
		base = g.Floor1CeilingY or 9.1
	else
		base = g.Floor2CeilingY or 21.5
	end
	local best = base
	for _, v in ipairs(g.CeilingVolumes or {}) do
		if pos.X >= v[1] and pos.X <= v[2] and pos.Z >= v[3] and pos.Z <= v[4]
			and pos.Y >= v[5] and pos.Y <= v[6] and v[7] > best then
			best = v[7]
		end
	end
	return best
end

local function inFootprint(pos, g)
	if inRects(pos, g.ExteriorExclusions) then -- grabber GrabberHook: outside the east exterior wall
		return false
	end
	return inRects(pos, g.Floor1Volumes) or inRects(pos, g.Floor2Volumes) or inRects(pos, g.StairwellVolumes)
end

local function checkPlayableVolume(pos, player)
	local g = Config.Guards
	if pos.Y < g.FloorMinY then
		return "out_of_bounds"
	end
	if pos.Y > (g.Floor2CeilingY or g.RoofMaxY) + 8 then
		return "above_ceiling" -- far above the roof anywhere
	end
	if pos.Y < (g.BasementMaxY or -1.0) then
		if not inRects(pos, g.BasementVolumes) then
			return "out_of_bounds"
		end
		local char = player.Character
		local hrp = char and char:FindFirstChild("HumanoidRootPart")
		if not (hrp and hrp:IsA("BasePart") and hrp.Position.Y < (g.BasementMaxY or -1.0) + 1.5) then
			return "basement_locked"
		end
		return nil
	end
	if not inFootprint(pos, g) then
		return "out_of_bounds"
	end
	if pos.Y > ceilingAt(pos, g) then
		return "above_ceiling"
	end
	return nil
end

local function checkPointGuards(pos, player) -- grabber GrabberHook: player added for access checks
	local g = Config.Guards
	-- grabber GrabberHook: real playable volumes instead of the loose RAC_Tour bounding box.
	local vol = checkPlayableVolume(pos, player)
	if vol then
		return vol
	end
	if workspace:GetAttribute("RacKeyRoomUnlocked") ~= true and inBox(pos, g.KeyRoom) then
		return "keyroom_locked"
	end
	for _, box in ipairs(g.CigarRoom) do
		if inBox(pos, box) then
			if not cigarAllowed(player) then -- grabber GrabberHook
				return "cigar_chamber_locked"
			end
			break
		end
	end
	-- grabber GrabberHook: a player already inside a closed locker room may still grapple inside it
	if inBox(pos, g.MensLocker) and isLockerLocked(g.MensLocker.entryId) and not playerInside(player, g.MensLocker) then
		return "locker_locked_mvb"
	end
	if inBox(pos, g.WomensLocker) and isLockerLocked(g.WomensLocker.entryId) and not playerInside(player, g.WomensLocker) then
		return "locker_locked_wvb"
	end
	return nil
end

-- grabber GrabberHook nograb: true if inst or any ancestor up to (not including) workspace has
-- attribute NoGrab == true or Grabbable == false (e.g. worker 3's crate obby parts).
local function isNoGrab(inst)
	local cur = inst
	while cur and cur ~= workspace do
		if cur:GetAttribute("NoGrab") == true or cur:GetAttribute("Grabbable") == false then
			return true
		end
		cur = cur.Parent
	end
	return false
end

local function isInvalidHitInstance(inst)
	if not inst or not inst:IsA("BasePart") then
		return "not_part"
	end
	if not inst.Anchored then
		return "unanchored"
	end
	if not inst.CanCollide then
		return "non_collidable"
	end
	-- Reject dropped items, loot chests, pickups, characters, NPCs
	local droppedFolder = workspace:FindFirstChild("RacDroppedItems")
	if droppedFolder and inst:IsDescendantOf(droppedFolder) then
		return "dropped_item"
	end
	local chestsFolder = workspace:FindFirstChild("RacLootChests")
	if chestsFolder and inst:IsDescendantOf(chestsFolder) then
		return "loot_chest"
	end
	local pickupsFolder = workspace:FindFirstChild("RacBoostPickups")
	if pickupsFolder and inst:IsDescendantOf(pickupsFolder) then
		return "pickup"
	end
	local cur = inst
	while cur and cur ~= workspace do
		if CollectionService:HasTag(cur, "RacDropped") then
			return "dropped_item"
		end
		if cur:FindFirstChildOfClass("Humanoid") then
			return "character"
		end
		cur = cur.Parent
	end
	if isNoGrab(inst) then -- grabber GrabberHook nograb
		return "no_grab"
	end
	return nil
end

local function buildRaycastExclude()
	local list = {}
	for _, p in ipairs(Players:GetPlayers()) do
		if p.Character then
			table.insert(list, p.Character)
		end
	end
	local names = { "RacDroppedItems", "RacLootChests", "RacBoostPickups", "RacGrabberFX", "Jay", "Dan", "Sam", "Intern" }
	for _, n in ipairs(names) do
		local obj = workspace:FindFirstChild(n)
		if obj then
			table.insert(list, obj)
		end
	end
	local jayTag = JayConfig.Tags and JayConfig.Tags.Jay or "JayNPC"
	for _, tagged in ipairs(CollectionService:GetTagged(jayTag)) do
		table.insert(list, tagged)
	end
	return list
end

local function isBoxClear(pos, char)
	local op = OverlapParams.new()
	op.FilterType = Enum.RaycastFilterType.Exclude
	local excl = { char }
	local droppedFolder = workspace:FindFirstChild("RacDroppedItems")
	if droppedFolder then table.insert(excl, droppedFolder) end
	op.FilterDescendantsInstances = excl
	op.RespectCanCollide = true

	local parts = workspace:GetPartBoundsInBox(CFrame.new(pos), Config.ClearanceSize, op)
	for _, p in ipairs(parts) do
		if p:IsA("BasePart") and p.CanCollide then
			return false
		end
	end
	return true
end

local function computeSafeLanding(hitPos, hitNormal, originPos, char, floorExclude)
	-- Start offset along hit surface normal so we don't embed in the wall
	local basePos = hitPos + hitNormal * Config.SurfaceOffset

	-- Try to snap gently down onto a floor if one is within FloorSnapDist below
	local fp = RaycastParams.new()
	fp.FilterType = Enum.RaycastFilterType.Exclude
	fp.FilterDescendantsInstances = floorExclude
	fp.RespectCanCollide = true
	fp.IgnoreWater = true

	local function trySnapAndClear(candidate)
		local downHit = workspace:Raycast(candidate + Vector3.new(0, 1.0, 0), Vector3.new(0, -(Config.FloorSnapDist + 1.0), 0), fp)
		local standing = candidate
		if downHit and downHit.Instance and downHit.Instance.Anchored and downHit.Instance.CanCollide then
			standing = Vector3.new(candidate.X, downHit.Position.Y + 3.0, candidate.Z)
		end
		if isBoxClear(standing, char) then
			return standing
		end
		if isBoxClear(candidate, char) then
			return candidate
		end
		return nil
	end

	local okPos = trySnapAndClear(basePos)
	if okPos then
		return okPos
	end

	-- Step back toward player origin until we find a clear standing spot
	local toOrigin = originPos - basePos
	local distToOrigin = toOrigin.Magnitude
	if distToOrigin > 0.5 then
		local backDir = toOrigin.Unit
		for step = 1, Config.ClearanceMaxSteps do
			local stepDist = step * Config.ClearanceStepBack
			if stepDist >= distToOrigin - 1.0 then
				break
			end
			local probe = basePos + backDir * stepDist
			local res = trySnapAndClear(probe)
			if res then
				return res
			end
		end
	end

	return nil
end

-- grabber GrabberHook pocket: the crate-obby safe pocket interior (between the pocket walls:
-- west inner face X 29.0, east inner face X 41.0, south inner face Z 118.2, north wall face Z 129.9).
-- Root Y up to 13 covers standing on the pocket floor, the exit steps and the golf safe top (7.6).
local SAFE_POCKET = {
	minX = 29.0,
	maxX = 41.0,
	minY = 0.0,
	maxY = 13.0,
	minZ = 118.2,
	maxZ = 129.9,
}

local function inSafePocket(pos)
	return inBox(pos, SAFE_POCKET)
end

local function reject(player, why, feedback)
	print(string.format("RACBOOST|GRABBER|use|rejected why=%s %s", why, player.Name))
	if feedback then
		GrabFX:FireClient(player, "Feedback", feedback)
	end
end

RequestGrab.OnServerEvent:Connect(function(player, targetPos)
	if typeof(targetPos) ~= "Vector3" then
		reject(player, "bad_target")
		return
	end
	if targetPos.X ~= targetPos.X or targetPos.Y ~= targetPos.Y or targetPos.Z ~= targetPos.Z then
		reject(player, "nan_target")
		return
	end
	if activePull[player] then
		reject(player, "busy")
		return
	end
	-- grabber GrabberHook: server-side rate limit (a spamming client can't force repeated raycasts/scans)
	local nowClock = os.clock()
	if lastRequestAt[player] and nowClock - lastRequestAt[player] < SERVER_MIN_INTERVAL then
		reject(player, "rate_limited")
		return
	end
	lastRequestAt[player] = nowClock

	local blocked = isPlayerBlockedState(player)
	if blocked then
		reject(player, blocked)
		return
	end

	if getSelectedItem(player) ~= Config.ItemId then
		reject(player, "not_held")
		return
	end

	local char = player.Character
	local hum = char:FindFirstChildOfClass("Humanoid")
	local hrp = char:FindFirstChild("HumanoidRootPart")
	local head = char:FindFirstChild("Head")
	local origin = (head and head:IsA("BasePart") and head.Position) or (hrp.Position + Vector3.new(0, 1.5, 0))

	local dir = targetPos - origin
	if dir.Magnitude < 0.1 then
		reject(player, "bad_direction", "Aim at a wall or surface")
		return
	end

	local excl = buildRaycastExclude()
	local rp = RaycastParams.new()
	rp.FilterType = Enum.RaycastFilterType.Exclude
	rp.FilterDescendantsInstances = excl
	rp.RespectCanCollide = true
	rp.IgnoreWater = true

	local rayDir = dir.Unit * Config.MaxRange
	local hit = workspace:Raycast(origin, rayDir, rp)
	if not hit or not hit.Instance then
		reject(player, "miss_range", "Out of range (max 60 studs)")
		return
	end

	local dist = (hit.Position - origin).Magnitude
	if dist < Config.MinRange then
		reject(player, "too_close", "Too close to grapple")
		return
	end

	local invalidWhy = isInvalidHitInstance(hit.Instance)
	if invalidWhy then
		reject(player, invalidWhy, "Can't grapple to that")
		return
	end

	local guardHit = checkPointGuards(hit.Position, player) -- grabber GrabberHook
	if guardHit then
		reject(player, guardHit, "Can't grapple there")
		return
	end

	local landPos = computeSafeLanding(hit.Position, hit.Normal, hrp.Position, char, excl)
	if not landPos then
		reject(player, "no_clearance", "No room to land there")
		return
	end

	-- grabber GrabberHook: land safely standing. Raycast straight down from the landing point up to
	-- FloorCheckDist (20) studs, ignoring characters/NPCs/dropped items (excl). No walkable floor -> reject
	-- why=no_floor (item NOT consumed). Otherwise snap the landing onto that floor (HRP ~3 studs above it).
	local floorParams = RaycastParams.new()
	floorParams.FilterType = Enum.RaycastFilterType.Exclude
	local floorExcl = table.clone(excl)
	table.insert(floorExcl, char)
	floorParams.FilterDescendantsInstances = floorExcl
	floorParams.RespectCanCollide = true
	floorParams.IgnoreWater = true
	local floorHit = workspace:Raycast(landPos + Vector3.new(0, 1.0, 0), Vector3.new(0, -(FLOOR_CHECK_DIST + 1.0), 0), floorParams)
	if not floorHit or not floorHit.Instance or not floorHit.Instance.Anchored or floorHit.Normal.Y < MIN_FLOOR_NORMAL_Y then
		reject(player, "no_floor", "No floor to land on there")
		return
	end
	if isNoGrab(floorHit.Instance) then -- grabber GrabberHook nograb: never set the player down on a NoGrab part
		reject(player, "no_grab_floor", "No floor to land on there")
		return
	end
	local snapped = Vector3.new(landPos.X, floorHit.Position.Y + 3.0, landPos.Z)
	if not isBoxClear(snapped, char) then
		reject(player, "no_clearance", "No room to land there")
		return
	end
	landPos = snapped

	local guardLand = checkPointGuards(landPos, player) -- grabber GrabberHook
	if guardLand then
		reject(player, guardLand, "Can't grapple there")
		return
	end

	-- grabber GrabberHook pocket: never set a player down inside the safe pocket unless their root is
	-- already inside it (stops grabbing a hoop light or the north wall and landing in the pocket).
	if inSafePocket(landPos) and not inSafePocket(hrp.Position) then
		reject(player, "no_grab_pocket", "Can't grapple there")
		return
	end

	-- Accepted! Consume 1-use GrabberHook before starting the pull.
	local consumed = false
	if _G.JayInventory and _G.JayInventory.RemoveSelectedIf then
		consumed = _G.JayInventory.RemoveSelectedIf(player, Config.ItemId) == true
	elseif _G.JayInventory and _G.JayInventory.RemoveItem then
		consumed = _G.JayInventory.RemoveItem(player, Config.ItemId) == true
	end
	if not consumed then
		reject(player, "consume_failed")
		return
	end

	activePull[player] = true

	local duration = math.clamp(dist / Config.PullSpeed, Config.PullMinDuration, Config.PullMaxDuration)
	print(string.format(
		"RACBOOST|GRABBER|use|ok %s dist=%.1f target=%s pos=%.1f,%.1f,%.1f",
		player.Name,
		dist,
		hit.Instance:GetFullName(),
		hit.Position.X, hit.Position.Y, hit.Position.Z
	))
	print(string.format("RACBOOST|GRABBER|consumed %s", player.Name))

	local startPos = hrp.Position
	GrabFX:FireAllClients("Shoot", player, startPos, hit.Position, duration)

	-- Smooth server-driven pull (immune to JayControls WalkSpeed rewrites)
	task.spawn(function()
		local lookTarget = Vector3.new(hit.Position.X, landPos.Y, hit.Position.Z)
		if (lookTarget - landPos).Magnitude < 0.1 then
			lookTarget = landPos + hrp.CFrame.LookVector
		end

		local wasAnchored = hrp.Anchored
		hrp.Anchored = true
		hrp.AssemblyLinearVelocity = Vector3.zero
		hrp.AssemblyAngularVelocity = Vector3.zero

		local t0 = os.clock()
		local aborted = false
		while true do
			local elapsed = os.clock() - t0
			local alpha = math.clamp(elapsed / duration, 0, 1)
			-- Smooth ease-in-out quad
			local ease = if alpha < 0.5 then (2 * alpha * alpha) else (1 - (-2 * alpha + 2) ^ 2 / 2)

			if not player.Parent or not char.Parent or not hrp.Parent or hum.Health <= 0 then
				aborted = true
				break
			end
			if char:GetAttribute("JayCaptured") == true or isCarriedByDan(player) then
				aborted = true
				break
			end

			local curPos = startPos:Lerp(landPos, ease)
			local curLook = Vector3.new(hit.Position.X, curPos.Y, hit.Position.Z)
			if (curLook - curPos).Magnitude > 0.1 then
				hrp.CFrame = CFrame.new(curPos, curLook)
			else
				hrp.CFrame = CFrame.new(curPos)
			end
			hrp.AssemblyLinearVelocity = Vector3.zero
			hrp.AssemblyAngularVelocity = Vector3.zero

			if alpha >= 1 then
				break
			end
			RunService.Heartbeat:Wait()
		end

		if hrp and hrp.Parent then
			if not aborted then
				hrp.CFrame = CFrame.new(landPos, lookTarget)
			end
			hrp.AssemblyLinearVelocity = Vector3.zero
			hrp.AssemblyAngularVelocity = Vector3.zero
			hrp.Anchored = wasAnchored
			if not aborted then
				print(string.format(
					"RACBOOST|GRABBER|land %s pos=%.1f,%.1f,%.1f",
					player.Name,
					landPos.X, landPos.Y, landPos.Z
				))
			end
		end

		activePull[player] = nil
	end)
end)

Players.PlayerRemoving:Connect(function(player)
	lastRequestAt[player] = nil -- grabber GrabberHook
	activePull[player] = nil
end)
