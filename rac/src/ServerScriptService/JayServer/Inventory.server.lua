-- Server inventory + world pickups for quest items
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")
local CollectionService = game:GetService("CollectionService")

local Modules = ReplicatedStorage:WaitForChild("JayModules")
local Items = require(Modules:WaitForChild("Items"))
local ItemModels = require(Modules:WaitForChild("ItemModels"))
local Remotes = require(Modules:WaitForChild("Remotes"))
local RacInvLogic = require(Modules:WaitForChild("RacInventory"):WaitForChild("Logic"))

local SLOT_COUNT = RacInvLogic.SLOT_COUNT

local function invFolder(player)
	local f = player:FindFirstChild("JayInventory")
	if not f then
		f = Instance.new("Folder")
		f.Name = "JayInventory"
		f.Parent = player
	end
	return f
end

local function getSlots(player)
	local f = invFolder(player)
	local raw = table.create(SLOT_COUNT, "")
	for i = 1, SLOT_COUNT do
		local v = f:GetAttribute("Slot" .. i)
		raw[i] = (typeof(v) == "string" and v) or ""
	end
	local slots = RacInvLogic.normalizeSlots(raw)
	local sel = f:GetAttribute("SelectedSlot")
	if typeof(sel) ~= "number" then
		sel = 1
	end
	sel = math.clamp(math.floor(sel), 1, SLOT_COUNT)
	return slots, sel
end

local function setSlots(player, slots, selected)
	local clean = RacInvLogic.normalizeSlots(slots)
	local sel = (typeof(selected) == "number") and math.clamp(math.floor(selected), 1, SLOT_COUNT) or 1
	local f = invFolder(player)
	for i = 1, SLOT_COUNT do
		f:SetAttribute("Slot" .. i, clean[i] or "")
	end
	f:SetAttribute("SelectedSlot", sel)
	f:SetAttribute("SelectedItem", clean[sel] or "")
	Remotes.InventorySync:FireClient(player, clean, sel)
end

local function sync(player)
	local slots, sel = getSlots(player)
	Remotes.InventorySync:FireClient(player, slots, sel)
end

local function firstEmpty(slots)
	for i = 1, SLOT_COUNT do
		if slots[i] == "" then
			return i
		end
	end
	return nil
end

local function hasItem(slots, itemId)
	for i = 1, SLOT_COUNT do
		if slots[i] == itemId then
			return i
		end
	end
	return nil
end

local function giveItem(player, itemId)
	local slots, sel = getSlots(player)
	local ok, res, newSlots = RacInvLogic.giveItem(slots, itemId)
	if not ok then
		if res == "Hotbar full" then
			print(string.format("RACINV|BLOCK_FULL|%s|%s|slots=%s,%s", player.Name, tostring(itemId), slots[1], slots[2]))
		end
		return false, res
	end
	setSlots(player, newSlots, sel)
	print(string.format("RACINV|GIVE|%s|%s|slot=%d", player.Name, tostring(itemId), res))
	return true
end

local function removeSelectedIf(player, itemId)
	local slots, sel = getSlots(player)
	local removed, idx, newSlots = RacInvLogic.removeSelectedIf(slots, sel, itemId)
	if not removed then
		return false
	end
	setSlots(player, newSlots, sel)
	print(string.format("RACINV|USE|%s|%s|slot=%d", player.Name, tostring(itemId), idx))
	return true
end

local function removeItem(player, itemId)
	local slots, sel = getSlots(player)
	local removed, idx, newSlots = RacInvLogic.removeItem(slots, itemId)
	if not removed then
		return false
	end
	setSlots(player, newSlots, sel)
	print(string.format("RACINV|USE|%s|%s|slot=%d", player.Name, tostring(itemId), idx))
	return true
end

_G.JayInventory = {
	GetSlots = getSlots,
	SetSlots = setSlots,
	GiveItem = giveItem,
	RemoveItem = removeItem,
	RemoveSelectedIf = removeSelectedIf,
	HasEmptySlot = function(player)
		local slots = getSlots(player)
		return RacInvLogic.hasEmptySlot(slots)
	end,
	HasItem = function(player, id)
		if RacInvLogic.isOffhandItem(id) then
			return true
		end
		local slots = getSlots(player)
		return hasItem(slots, id) ~= nil
	end,
	OffhandItem = Items.Candle,
	SLOT_COUNT = SLOT_COUNT,
}

Players.PlayerAdded:Connect(function(player)
	local slots = table.create(SLOT_COUNT, "")
	setSlots(player, slots, 1)
	print(string.format("RACINV|INIT|%s|slots=%d|offhand=%s", player.Name, SLOT_COUNT, Items.Candle))
end)

for _, p in ipairs(Players:GetPlayers()) do
	if not p:FindFirstChild("JayInventory") then
		local slots = table.create(SLOT_COUNT, "")
		setSlots(p, slots, 1)
		print(string.format("RACINV|INIT|%s|slots=%d|offhand=%s", p.Name, SLOT_COUNT, Items.Candle))
	else
		local slots, sel = getSlots(p)
		setSlots(p, slots, sel)
	end
end

Remotes.SelectSlot.OnServerEvent:Connect(function(player, slotIndex)
	if typeof(slotIndex) ~= "number" then
		return
	end
	slotIndex = math.clamp(math.floor(slotIndex), 1, SLOT_COUNT)
	local slots = getSlots(player)
	setSlots(player, slots, slotIndex)
end)


local function canPickup(player, itemId)
	if Items.IsFinalQuest and Items.IsFinalQuest(itemId) then
		if player:GetAttribute("JayFinalQuest") ~= true then
			return false, "Sam hasn't unlocked that quest yet — bring the other items first"
		end
	end
	return true
end

-- World pickups: tagged JayPickup with Attribute ItemId, or auto-spawn defaults
local function makePickup(itemId, position)
	local model = ItemModels.Build(itemId)
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") then
			d.Anchored = true
			d.CanCollide = false
			d.CanQuery = true
			d.CanTouch = true
		end
	end
	local handle = model.PrimaryPart
	model:PivotTo(CFrame.new(position))
	model.Parent = Workspace

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "PickupPrompt"
	prompt.ActionText = "Take"
	prompt.ObjectText = Items.Labels[itemId] or itemId
	prompt.MaxActivationDistance = 10
	prompt.RequiresLineOfSight = false
	prompt.Parent = handle

	CollectionService:AddTag(model, "JayPickup")
	model:SetAttribute("ItemId", itemId)

	prompt.Triggered:Connect(function(player)
		if model:GetAttribute("Taken") then
			return
		end
		local allowed, why = canPickup(player, itemId)
		if not allowed then
			Remotes.SamStatus:FireClient(player, why)
			return
		end
		local ok, err = giveItem(player, itemId)
		if ok then
			-- Final cigar is per-player: hide for that player only if shared; for now destroy when taken
			model:SetAttribute("Taken", true)
			Remotes.PickupNotify:FireClient(player, itemId)
			model:Destroy()
		else
			Remotes.SamStatus:FireClient(player, RacInvLogic.formatFullHint(err))
		end
	end)

	return model
end

_G.JayInventory.MakePickup = makePickup

local function setupExistingPickup(model)
	if not model or model:GetAttribute("JayPickupReady") then
		return
	end
	local itemId = model:GetAttribute("ItemId")
	if typeof(itemId) ~= "string" or itemId == "" then
		return
	end
	model:SetAttribute("JayPickupReady", true)
	CollectionService:AddTag(model, "JayPickup")

	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") then
			d.Anchored = true
			d.CanCollide = false
		end
	end

	local handle = model:IsA("Model") and (model.PrimaryPart or model:FindFirstChild("Handle") or model:FindFirstChildWhichIsA("BasePart", true))
		or (model:IsA("BasePart") and model)
	if not handle then
		return
	end
	if model:IsA("Model") and not model.PrimaryPart and handle:IsA("BasePart") then
		model.PrimaryPart = handle
	end

	local prompt = handle:FindFirstChild("PickupPrompt")
	if not prompt then
		prompt = Instance.new("ProximityPrompt")
		prompt.Name = "PickupPrompt"
		prompt.Parent = handle
	end
	prompt.ActionText = "Take"
	prompt.ObjectText = Items.Labels[itemId] or itemId
	prompt.MaxActivationDistance = 10
	prompt.RequiresLineOfSight = false

	prompt.Triggered:Connect(function(player)
		if model:GetAttribute("Taken") then
			return
		end
		local allowed, why = canPickup(player, itemId)
		if not allowed then
			Remotes.SamStatus:FireClient(player, why)
			return
		end
		local ok, err = giveItem(player, itemId)
		if ok then
			model:SetAttribute("Taken", true)
			Remotes.PickupNotify:FireClient(player, itemId)
			model:Destroy()
		else
			Remotes.SamStatus:FireClient(player, RacInvLogic.formatFullHint(err))
		end
	end)
end

-- Wire Rojo/editor pickups (visible without Play once synced)
for _, inst in ipairs(CollectionService:GetTagged("JayPickup")) do
	setupExistingPickup(inst)
end
CollectionService:GetInstanceAddedSignal("JayPickup"):Connect(setupExistingPickup)

-- Also scan JayPickups folder by ItemId attribute (in case tag timing differs)
local folder = Workspace:FindFirstChild("JayPickups")
if folder then
	for _, child in ipairs(folder:GetChildren()) do
		setupExistingPickup(child)
	end
	folder.ChildAdded:Connect(function(child)
		task.defer(setupExistingPickup, child)
	end)
end

print("[JayInventory] Pickup system ready (edit-time models under Workspace.JayPickups)")

-- RAC exit: tag JayRACExit, plus the RAC front doors (Workspace.GameAdditions.ExitDoor, prompt "ExitPrompt").
-- keycard-exit fix (Dec 17 2026): GameAdditions.ExitDoor was never tagged JayRACExit and no script listened to its
-- ExitPrompt, so the "Use RAC Key" prompt on the front doors did nothing. Even with the prompt wired, the front
-- doorway is sealed by invisible RAC_Tour._Collision parts: one slab across the whole front glass wall
-- (X 131.9..154.5, Z 54.29..54.69) and the two door-leaf colliders. Unlocking now opens those too.
local exitUnlocked = false

-- Front-door opening, world studs (between the door jamb colliders at X ~141.5..142.06 and X ~144.34..144.87)
local EXIT_OPEN_X0 = 142.08
local EXIT_OPEN_X1 = 144.32
local EXIT_ZONE = { x0 = 141.0, x1 = 145.4, y0 = 0.1, y1 = 5.05, z0 = 52.9, z1 = 55.0 }

local function worldBox(p)
	local cf = p.CFrame
	local s = p.Size
	local rv, uv, lv = cf.RightVector, cf.UpVector, cf.LookVector
	local hx = (math.abs(rv.X) * s.X + math.abs(uv.X) * s.Y + math.abs(lv.X) * s.Z) / 2
	local hy = (math.abs(rv.Y) * s.X + math.abs(uv.Y) * s.Y + math.abs(lv.Y) * s.Z) / 2
	local hz = (math.abs(rv.Z) * s.X + math.abs(uv.Z) * s.Y + math.abs(lv.Z) * s.Z) / 2
	local c = cf.Position
	return c.X - hx, c.X + hx, c.Y - hy, c.Y + hy, c.Z - hz, c.Z + hz
end

local function inExitZone(p)
	local x0, x1, y0, y1, z0, z1 = worldBox(p)
	local z = EXIT_ZONE
	return x1 > z.x0 and x0 < z.x1 and y1 > z.y0 and y0 < z.y1 and z1 > z.z0 and z0 < z.z1
end

-- Cut the doorway out of a big axis-aligned collision slab: keep a left and a right piece, switch the original off.
local function splitSlabAroundOpening(p)
	local x0, x1, y0, y1, z0, z1 = worldBox(p)
	local cf = p.CFrame
	local size = p.Size
	local c = cf.Position
	local function piece(a, b, name)
		if b - a < 0.05 then
			return
		end
		local n = p:Clone()
		n.Name = name
		n.Size = Vector3.new(b - a, size.Y, size.Z)
		n.CFrame = cf.Rotation + Vector3.new((a + b) / 2, c.Y, c.Z)
		n.CanCollide = true
		n:SetAttribute("RACExitPiece", true)
		n.Parent = p.Parent
	end
	piece(x0, math.min(EXIT_OPEN_X0, x1), "RACExitWallLeft")
	piece(math.max(EXIT_OPEN_X1, x0), x1, "RACExitWallRight")
	p.CanCollide = false
	p:SetAttribute("RACExitOpened", true)
end

local function openFrontDoorway()
	local tour = Workspace:FindFirstChild("RAC_Tour")
	local col = tour and tour:FindFirstChild("_Collision")
	if not col then
		warn("[JayInventory] RAC exit: RAC_Tour._Collision not found; doorway colliders left as they were")
		return 0, 0
	end
	local split, disabled = 0, 0
	for _, p in ipairs(col:GetChildren()) do
		if p:IsA("BasePart") and p.CanCollide and not p:GetAttribute("RACExitPiece") and inExitZone(p) then
			local x0, x1 = worldBox(p)
			local axisAligned = math.abs(p.CFrame.RightVector.X) > 0.999 or math.abs(p.CFrame.RightVector.Z) > 0.999
			if (x1 - x0) > 8 and axisAligned and x0 < EXIT_OPEN_X0 and x1 > EXIT_OPEN_X1 then
				-- wall-wide slab: cut only the doorway out of it
				splitSlabAroundOpening(p)
				split += 1
			else
				local cx = (x0 + x1) / 2
				if cx > EXIT_OPEN_X0 and cx < EXIT_OPEN_X1 and (x1 - x0) < 4 then
					-- door leaf collider inside the opening
					p.CanCollide = false
					p:SetAttribute("RACExitOpened", true)
					disabled += 1
				end
			end
		end
	end
	-- also let the player through any exit door leaf that is itself collidable
	local ga = Workspace:FindFirstChild("GameAdditions")
	local exitDoor = ga and ga:FindFirstChild("ExitDoor")
	if exitDoor then
		for _, d in ipairs(exitDoor:GetDescendants()) do
			if d:IsA("BasePart") and d.CanCollide and string.find(string.lower(d.Name), "door", 1, true) then
				d.CanCollide = false
				d.Transparency = math.max(d.Transparency, 0.7)
			end
		end
	end
	return split, disabled
end

local function playerHasKeycard(player)
	if _G.JayInventory.HasItem(player, Items.RACKeycard) then
		return true
	end
	-- held keycard model (in case it is equipped outside the slot attributes)
	local char = player.Character
	if char then
		for _, t in ipairs(char:GetChildren()) do
			if t:IsA("Tool") and (t:GetAttribute("ItemId") == Items.RACKeycard or t.Name == Items.RACKeycard) then
				return true
			end
		end
	end
	return false
end

local function tryUnlockExit(player, marker)
	if exitUnlocked then
		Remotes.SamStatus:FireClient(player, "The RAC exit is already unlocked")
		return true
	end
	if not playerHasKeycard(player) then
		Remotes.SamStatus:FireClient(player, "You need the RAC keycard")
		print(("RACEXIT|LOCKED|%s|no RAC keycard"):format(player.Name))
		return false
	end
	exitUnlocked = true
	if marker then
		marker:SetAttribute("RACUnlocked", true)
		if marker:IsA("BasePart") and marker.Transparency < 1 then
			marker.CanCollide = false
			marker.Transparency = math.max(marker.Transparency, 0.7)
		end
	end
	local split, disabled = openFrontDoorway()
	Workspace:SetAttribute("RACExitUnlockedBy", player.UserId) -- WOR-14: RacEnding gives Spot1 to the keycard user
	Workspace:SetAttribute("RACExitUnlocked", true)
	do
		local ending = script.Parent:FindFirstChild("RacEnding") or game:GetService("ServerScriptService"):FindFirstChild("RacEnding")
		local hook = ending and ending:FindFirstChild("StartEnding")
		if not hook then
			local mods = game:GetService("ReplicatedStorage"):FindFirstChild("JayModules")
			ending = mods and mods:FindFirstChild("RacEnding")
			hook = ending and ending:FindFirstChild("StartEnding")
		end
		if hook and hook:IsA("BindableEvent") then pcall(function() hook:Fire(player) end) end
	end
	Remotes.SamStatus:FireClient(player, "RAC exit unlocked - the front doors are open")
	print(("RACEXIT|UNLOCKED|%s|wall slabs cut %d|door colliders off %d"):format(player.Name, split, disabled))
	-- Optional teleport pad: Workspace.RACExitTarget
	local target = Workspace:FindFirstChild("RACExitTarget", true)
	if target and target:IsA("BasePart") and player.Character and player.Character:FindFirstChild("HumanoidRootPart") then
		player.Character.HumanoidRootPart.CFrame = target.CFrame + Vector3.new(0, 3, 0)
	end
	return true
end

local function setupExit(inst)
	if inst:GetAttribute("JayExitReady") then
		return
	end
	local part = inst:IsA("BasePart") and inst or inst:FindFirstChildWhichIsA("BasePart", true)
	if not part then
		return
	end
	inst:SetAttribute("JayExitReady", true)
	local prompt = part:FindFirstChild("RACExitPrompt") or Instance.new("ProximityPrompt")
	prompt.Name = "RACExitPrompt"
	prompt.ActionText = "Use Keycard"
	prompt.ObjectText = "RAC Exit"
	prompt.MaxActivationDistance = 12
	prompt.RequiresLineOfSight = false
	prompt.Parent = part

	prompt.Triggered:Connect(function(player)
		tryUnlockExit(player, part)
	end)
end

for _, inst in ipairs(CollectionService:GetTagged("JayRACExit")) do
	setupExit(inst)
end
CollectionService:GetInstanceAddedSignal("JayRACExit"):Connect(setupExit)

-- The real RAC front doors: Workspace.GameAdditions.ExitDoor (Prompt part with ProximityPrompt ExitPrompt)
local function setupFrontExit(exitDoor)
	if not exitDoor or exitDoor:GetAttribute("JayExitReady") then
		return
	end
	local prompt = exitDoor:FindFirstChild("ExitPrompt", true)
	local part
	if prompt and prompt:IsA("ProximityPrompt") then
		part = prompt.Parent
	else
		part = exitDoor:IsA("BasePart") and exitDoor or exitDoor:FindFirstChildWhichIsA("BasePart", true)
		if not part then
			return
		end
		prompt = Instance.new("ProximityPrompt")
		prompt.Name = "ExitPrompt"
		prompt.ActionText = "Use RAC Key"
		prompt.ObjectText = "Front doors"
		prompt.HoldDuration = 0.5
		prompt.Parent = part
	end
	exitDoor:SetAttribute("JayExitReady", true)
	prompt.Enabled = true
	prompt.RequiresLineOfSight = false
	prompt.MaxActivationDistance = math.max(prompt.MaxActivationDistance, 10)
	prompt.Triggered:Connect(function(player)
		tryUnlockExit(player, part)
	end)
	print("[JayInventory] RAC front doors wired (" .. exitDoor:GetFullName() .. ")")
end

local function findFrontExit()
	local ga = Workspace:FindFirstChild("GameAdditions")
	local exitDoor = ga and ga:FindFirstChild("ExitDoor")
	if exitDoor then
		setupFrontExit(exitDoor)
		return true
	end
	return false
end

if not findFrontExit() then
	task.spawn(function()
		for _ = 1, 60 do
			task.wait(0.5)
			if findFrontExit() then
				return
			end
		end
		warn("[JayInventory] RAC front doors: Workspace.GameAdditions.ExitDoor not found")
	end)
end
local okDesc, descAdded = pcall(function()
	return Workspace.DescendantAdded
end)
if okDesc and descAdded then
	descAdded:Connect(function(inst)
		if inst.Name == "ExitDoor" and inst.Parent and inst.Parent.Name == "GameAdditions" then
			task.defer(setupFrontExit, inst)
		end
	end)
end
-- (setupFrontExit is idempotent via the JayExitReady attribute)

print("RACINV|INIT|Inventory.server ready|slots=" .. tostring(SLOT_COUNT) .. "|offhand=" .. Items.Candle)
print("[JayInventory] Ready")
