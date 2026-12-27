-- ServerScript: ServerScriptService/JayServer/RacItemDrop
-- WOR-42 item drop (Gabe, Dec 21 2026 8:14 PM PT): "make it so that you can drop items and that it gives a physical
-- hitbox when you drop them and they can be picked up after you drop them later on."
--
-- G (or the touch Drop button, both sent by JayHotbar) -> RacDropRemotes.RequestDrop. The server decides everything:
--   * only the item in the player's selected hotbar slot; the offhand candle is never in a slot and is refused anyway
--   * refused before RacGameStarted (intro), during the ending, while dead, and while carried/captured by Jay or Dan
--     (scare cams are client-only Scriptable cameras, so JayHotbar refuses those on the client)
--   * 0.5 s cooldown per player
--   * spawn point: raycast forward from the player (stopped by walls), then down onto a floor; if there is no floor
--     below, or it is far below the player's own floor (basement void / holes), the item drops at the player's feet
--   * the item model (ItemModels.Build) rides inside an invisible box collider: unanchored, CanCollide, server-owned
--   * a ProximityPrompt "Pick up" puts it into a free slot with _G.JayInventory.GiveItem (same as chest pickups);
--     full hands / already holding it -> the usual message. Any player (either duo partner) may pick it up.
-- Dropped models are named "RacDroppedItem", tagged CollectionService "RacDropped", live in Workspace.RacDroppedItems,
-- and never carry an ItemId attribute, so placement scripts that find quest pickups by ItemId / JayPickup / JayPickups
-- (and the RacDetails heat-pack outside-removal sweep) never touch them.
-- Item effects and use counts are player attributes (RacGeekBarUses etc.), so dropping never changes them.
-- Round restart starts a new server (Studio kick / reserved-server teleport); drops are also cleared if
-- RacGameStarted goes true -> false or RacRoundReset changes.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")
local ServerStorage = game:GetService("ServerStorage") -- helmet PaulsHelmet
local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")

local Modules = ReplicatedStorage:WaitForChild("JayModules")
local Items = require(Modules:WaitForChild("Items"))
local ItemModels = require(Modules:WaitForChild("ItemModels"))
local Remotes = require(Modules:WaitForChild("Remotes"))
local RacInvLogic = require(Modules:WaitForChild("RacInventory"):WaitForChild("Logic"))

local DROP_TAG = "RacDropped"
local DROP_MODEL_NAME = "RacDroppedItem" -- neutral name, not "HeatPack" (RacDetails sweep matches that name)
local FOLDER_NAME = "RacDroppedItems"
local COOLDOWN = 0.5
local FORWARD = 3.0 -- studs in front of the player
local WALL_MARGIN = 0.9
local VOID_BELOW = 12 -- a floor more than this far below the player's own floor counts as a void

local remotesFolder = ReplicatedStorage:FindFirstChild("RacDropRemotes")
if not remotesFolder then
	remotesFolder = Instance.new("Folder")
	remotesFolder.Name = "RacDropRemotes"
	remotesFolder.Parent = ReplicatedStorage
end
local RequestDrop = remotesFolder:FindFirstChild("RequestDrop")
if not RequestDrop then
	RequestDrop = Instance.new("RemoteEvent")
	RequestDrop.Name = "RequestDrop"
	RequestDrop.Parent = remotesFolder
end

local folder = Workspace:FindFirstChild(FOLDER_NAME)
if not folder then
	folder = Instance.new("Folder")
	folder.Name = FOLDER_NAME
	folder.Parent = Workspace
end

local lastDropAt = {} -- [Player] = os.clock()
local dropSerial = 0

local function fmtPos(p)
	return string.format("%.2f,%.2f,%.2f", p.X, p.Y, p.Z)
end

local function blocked(player, itemId, reason)
	print(string.format("RACINV|DROP_BLOCKED|%s|%s|%s", player.Name, tostring(itemId), reason))
end

local function waitForInventory()
	local deadline = os.clock() + 30
	while not (_G.JayInventory and _G.JayInventory.GetSlots and _G.JayInventory.GiveItem) and os.clock() < deadline do
		task.wait(0.25)
	end
	return _G.JayInventory
end

local function carriedByMonster(player, char)
	return char:GetAttribute("JayCaptured") == true
		or char:GetAttribute("MonsterCaptured") == true
		or char:GetAttribute("DanCaptured") == true
		or player:GetAttribute("DanControlsLocked") == true
end

local function rayParams(char)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local ignore = { folder, char }
	for _, p in ipairs(Players:GetPlayers()) do
		if p.Character and p.Character ~= char then
			table.insert(ignore, p.Character)
		end
	end
	params.FilterDescendantsInstances = ignore
	params.IgnoreWater = true
	params.RespectCanCollide = true
	return params
end

-- Returns spawn position (collider centre), and a note about clamping.
local function chooseSpawn(char, hrp, halfHeight)
	local params = rayParams(char)
	local origin = hrp.Position
	local look = hrp.CFrame.LookVector
	local flat = Vector3.new(look.X, 0, look.Z)
	if flat.Magnitude < 0.05 then
		flat = Vector3.new(0, 0, -1)
	else
		flat = flat.Unit
	end

	local ownFloor = Workspace:Raycast(origin, Vector3.new(0, -14, 0), params)
	local ownFloorY = ownFloor and ownFloor.Position.Y or (origin.Y - 3)

	-- forward, stopped by walls
	local dist = FORWARD
	local note = "front"
	local hit = Workspace:Raycast(origin, flat * (FORWARD + WALL_MARGIN), params)
	if hit then
		dist = math.max(0, hit.Distance - WALL_MARGIN)
		note = "wall_clamped"
	end

	local function floorBelow(pos)
		local from = Vector3.new(pos.X, origin.Y + 1, pos.Z)
		return Workspace:Raycast(from, Vector3.new(0, -60, 0), params)
	end

	local target = origin + flat * dist
	local floor = floorBelow(target)
	if floor and floor.Position.Y >= ownFloorY - VOID_BELOW and floor.Position.Y > -60 then
		return Vector3.new(target.X, floor.Position.Y + halfHeight + 1.2, target.Z), note
	end

	-- no floor ahead, or a drop into a void: use the player's feet
	local feet = origin
	if ownFloor then
		return Vector3.new(feet.X, ownFloorY + halfHeight + 1.2, feet.Z), note .. "+void_clamped_to_feet"
	end
	return Vector3.new(feet.X, origin.Y - 1, feet.Z), note .. "+no_floor"
end

local function stripGlow(model)
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("Light") then
			d:Destroy()
		elseif d:IsA("BasePart") and d.Material == Enum.Material.Neon then
			d.Material = Enum.Material.SmoothPlastic
		elseif d:IsA("ParticleEmitter") or d:IsA("Trail") or d:IsA("Beam") then
			d.LightEmission = 0
		elseif d:IsA("SurfaceGui") then
			d.LightInfluence = 1
			d.AlwaysOnTop = false
		end
	end
end

local pickupDropped -- forward declaration

local function spawnDropped(itemId, centre)
	local model = ItemModels.Build(itemId)
	local handle = model.PrimaryPart or model:FindFirstChild("Handle")
	if not handle or not handle:IsA("BasePart") then
		model:Destroy()
		return nil
	end
	stripGlow(model)

	-- measure the visual bounds in handle space
	local lo = Vector3.new(math.huge, math.huge, math.huge)
	local hi = -lo
	local hInv = handle.CFrame:Inverse()
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") then
			local rel = hInv * d.CFrame
			local s = d.Size
			for _, sx in ipairs({ -0.5, 0.5 }) do
				for _, sy in ipairs({ -0.5, 0.5 }) do
					for _, sz in ipairs({ -0.5, 0.5 }) do
						local p = rel * Vector3.new(s.X * sx, s.Y * sy, s.Z * sz)
						lo = Vector3.new(math.min(lo.X, p.X), math.min(lo.Y, p.Y), math.min(lo.Z, p.Z))
						hi = Vector3.new(math.max(hi.X, p.X), math.max(hi.Y, p.Y), math.max(hi.Z, p.Z))
					end
				end
			end
		end
	end
	if lo.X == math.huge then
		lo, hi = -handle.Size / 2, handle.Size / 2
	end
	local size = hi - lo
	local boxSize = Vector3.new(
		math.clamp(size.X + 0.1, 0.5, 6),
		math.clamp(size.Y + 0.1, 0.4, 6),
		math.clamp(size.Z + 0.1, 0.5, 6)
	)
	local centreLocal = (lo + hi) / 2

	local box = Instance.new("Part")
	box.Name = "RacDropCollider"
	box.Size = boxSize
	box.Transparency = 1
	box.Material = Enum.Material.SmoothPlastic
	box.Anchored = false
	box.CanCollide = true
	box.CanQuery = true
	box.CanTouch = false
	box.Massless = false
	pcall(function()
		local PhysicsService = game:GetService("PhysicsService")
		if PhysicsService:IsCollisionGroupRegistered("RacNE2Player") then
			box.CollisionGroup = "RacNE2Player" -- RacNorthEast2 slabs block players only; make them block dropped items too
		end
	end)
	box.CustomPhysicalProperties = PhysicalProperties.new(1.2, 0.6, 0.05, 1, 1)
	box.CFrame = CFrame.new(centre)
	box.Parent = model

	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") and d ~= box then
			d.Anchored = false
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
			d.Massless = true
		end
	end

	-- put the visual centre at the collider centre
	local handleTarget = box.CFrame * CFrame.new(-centreLocal)
	local delta = handleTarget * handle.CFrame:Inverse()
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") and d ~= box then
			d.CFrame = delta * d.CFrame
		end
	end
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") and d ~= box then
			local w = Instance.new("WeldConstraint")
			w.Name = "RacDropWeld"
			w.Part0 = box
			w.Part1 = d
			w.Parent = box
		end
	end
	model.PrimaryPart = box

	dropSerial += 1
	model.Name = DROP_MODEL_NAME
	model:SetAttribute("RacDropItem", itemId)
	model:SetAttribute("RacDropId", dropSerial)
	CollectionService:AddTag(model, DROP_TAG)
	model.Parent = folder

	pcall(function()
		box:SetNetworkOwner(nil) -- server simulates the physics
	end)

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "RacDropPickupPrompt"
	prompt.ActionText = "Pick up"
	prompt.ObjectText = Items.Labels[itemId] or itemId
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 8
	prompt.RequiresLineOfSight = false
	prompt.Parent = box

	prompt.Triggered:Connect(function(player)
		pickupDropped(player, model, itemId)
	end)

	-- safety net: if it ever falls out of the world, put it back where it was dropped
	local conn
	conn = box:GetPropertyChangedSignal("Position"):Connect(function()
		if box.Position.Y < -80 then
			model:PivotTo(CFrame.new(centre))
			box.AssemblyLinearVelocity = Vector3.zero
			print(string.format("RACINV|DROP_RESCUED|%s|%s", itemId, fmtPos(centre)))
		end
	end)
	model.Destroying:Connect(function()
		if conn then
			conn:Disconnect()
		end
	end)

	return model, box
end

-- helmet PaulsHelmet: server-callable drop API. BindableFunction ServerStorage.RacItemDropApi, Invoke("Spawn", itemId, player)
-- builds the same dropped item (collider, "Pick up" prompt, RacDropped tag) in front of the player, without touching
-- their inventory. Used by RacPaulsHelmet when a worn helmet is knocked off.
local dropApi = ServerStorage:FindFirstChild("RacItemDropApi")
if not dropApi then
	dropApi = Instance.new("BindableFunction")
	dropApi.Name = "RacItemDropApi"
	dropApi.Parent = ServerStorage
end
dropApi.OnInvoke = function(action, itemId, player)
	if action ~= "Spawn" or typeof(itemId) ~= "string" or typeof(player) ~= "Instance" then
		return nil, "bad_args"
	end
	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if not hrp then
		return nil, "no_character"
	end
	local centre = chooseSpawn(char, hrp, 0.4)
	local ok, model = pcall(spawnDropped, itemId, centre)
	if not ok or not model then
		return nil, "spawn_failed:" .. tostring(model)
	end
	model:SetAttribute("RacDroppedBy", player.UserId)
	print(string.format("RACINV|DROP_API|%s|%s|pos=%s", player.Name, itemId, fmtPos(centre)))
	return model
end

pickupDropped = function(player, model, itemId)
	if not model.Parent or model:GetAttribute("Taken") then
		return
	end
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not hum or hum.Health <= 0 then
		return
	end
	if Items.IsFinalQuest and Items.IsFinalQuest(itemId) and player:GetAttribute("JayFinalQuest") ~= true then
		Remotes.SamStatus:FireClient(player, "Sam hasn't unlocked that quest yet — bring the other items first")
		return
	end
	local inv = _G.JayInventory
	if not (inv and inv.GiveItem) then
		return
	end
	model:SetAttribute("Taken", true) -- claim before giving so two players can't both take it
	local ok, err = inv.GiveItem(player, itemId)
	if ok then
		print(string.format("RACINV|PICKUP_DROPPED|%s|%s|pos=%s", player.Name, itemId, fmtPos(model:GetPivot().Position)))
		Remotes.PickupNotify:FireClient(player, itemId)
		model:Destroy()
	else
		model:SetAttribute("Taken", nil)
		Remotes.SamStatus:FireClient(player, RacInvLogic.formatFullHint(err))
		print(string.format("RACINV|PICKUP_DROPPED_BLOCKED|%s|%s|%s", player.Name, itemId, tostring(err)))
	end
end

local function onDrop(player)
	local now = os.clock()
	if lastDropAt[player] and now - lastDropAt[player] < COOLDOWN then
		return
	end
	lastDropAt[player] = now

	local inv = _G.JayInventory
	if not (inv and inv.GetSlots and inv.SetSlots) then
		blocked(player, "?", "inventory_not_ready")
		return
	end
	local slots, sel = inv.GetSlots(player)
	local itemId = slots[sel]
	if typeof(itemId) ~= "string" or itemId == "" then
		blocked(player, "", "empty_slot")
		return
	end
	if RacInvLogic.isOffhandItem(itemId) then
		blocked(player, itemId, "offhand")
		return
	end
	if ReplicatedStorage:GetAttribute("RacGameStarted") ~= true then
		blocked(player, itemId, "intro")
		return
	end
	if Workspace:GetAttribute("RacEndingActive") == true or ReplicatedStorage:GetAttribute("RacEndingStarted") == true then
		blocked(player, itemId, "ending")
		return
	end
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if not hum or not hrp or hum.Health <= 0 then
		blocked(player, itemId, "dead")
		return
	end
	if carriedByMonster(player, char) then
		blocked(player, itemId, "carried")
		return
	end
	if player:GetAttribute("RacEliminated") == true then
		blocked(player, itemId, "eliminated")
		return
	end

	-- build first so a failure never loses the item
	local centre, note = chooseSpawn(char, hrp, 0.4)
	local okBuild, model, box = pcall(spawnDropped, itemId, centre)
	if not okBuild or not model then
		blocked(player, itemId, "spawn_failed:" .. tostring(model))
		return
	end

	-- remove from the selected slot (re-read in case it changed)
	local slots2, sel2 = inv.GetSlots(player)
	if slots2[sel] ~= itemId then
		model:Destroy()
		blocked(player, itemId, "slot_changed")
		return
	end
	slots2[sel] = ""
	inv.SetSlots(player, slots2, sel2)
	model:SetAttribute("RacDroppedBy", player.UserId)

	print(string.format(
		"RACINV|DROP|%s|%s|pos=%s|slot=%d|%s",
		player.Name,
		itemId,
		fmtPos(box.Position),
		sel,
		note
	))
end

RequestDrop.OnServerEvent:Connect(function(player)
	local ok, err = pcall(onDrop, player)
	if not ok then
		warn("RACINV|DROP_ERROR|" .. player.Name .. "|" .. tostring(err))
	end
end)

Players.PlayerRemoving:Connect(function(player)
	lastDropAt[player] = nil
end)

local function clearDropped(reason)
	local n = 0
	for _, m in ipairs(CollectionService:GetTagged(DROP_TAG)) do
		m:Destroy()
		n += 1
	end
	if n > 0 then
		print(string.format("RACINV|DROP_CLEARED|%s|removed=%d", reason, n))
	end
end

local wasStarted = ReplicatedStorage:GetAttribute("RacGameStarted") == true
ReplicatedStorage:GetAttributeChangedSignal("RacGameStarted"):Connect(function()
	local started = ReplicatedStorage:GetAttribute("RacGameStarted") == true
	if wasStarted and not started then
		clearDropped("RacGameStarted_false")
	end
	wasStarted = started
end)
ReplicatedStorage:GetAttributeChangedSignal("RacRoundReset"):Connect(function()
	clearDropped("RacRoundReset")
end)

print("RACINV|DROP_INIT|RacItemDrop ready|key=G|cooldown=" .. tostring(COOLDOWN))
