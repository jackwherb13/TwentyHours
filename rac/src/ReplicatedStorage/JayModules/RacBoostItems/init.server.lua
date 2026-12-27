-- Script: ReplicatedStorage/JayModules/RacBoostItems (Server)
-- Server-authoritative Geek Bar puff stun (shared by JaysGeekBar & ChestGeekBar),
-- Alex Lilly Smelling Salts, Brady Ruth energy drink, 5 floor pickups, and 3 Floor 1 Loot Chests.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage") -- rbGRANT
local HttpService = game:GetService("HttpService") -- rbGRANT
local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")

if not RunService:IsServer() then
	return
end

print("RACBOOST|server started|" .. script:GetFullName() .. "|RunContext=" .. tostring(script.RunContext))

local Config = require(script:WaitForChild("Config"))
local Logic = require(script:WaitForChild("Logic"))
local JayModules = ReplicatedStorage:WaitForChild("JayModules")
local JayConfig = require(JayModules:WaitForChild("Config"))
local Remotes = require(JayModules:WaitForChild("Remotes"))

-- audit-2121: normalized chest loot table (Config.LootChests.Pool), skipping ids not registered in Items.
-- activeLootPool is used by both the first chest roll and the duplicate reroll (rerollUnowned).
local Items = require(JayModules:WaitForChild("Items"))
local activeLootPool, skippedLootIds, activeLootTotal = Logic.buildActivePool(Config.LootChests.Pool, Items)
for _, skippedId in ipairs(skippedLootIds) do
	print("RACLOOT|skip_unregistered id=" .. tostring(skippedId))
end
do
	local oddsParts = {}
	for _, entry in ipairs(activeLootPool) do
		local pct = if activeLootTotal > 0 then (entry.weight / activeLootTotal) * 100 else 0
		table.insert(oddsParts, string.format("%s=%.2f%%", entry.itemId, pct))
	end
	print("RACLOOT|odds|" .. table.concat(oddsParts, "|") .. string.format("|total_weight=%.2f", activeLootTotal))
end

local remotesFolder = ReplicatedStorage:FindFirstChild("RacBoostRemotes")
if not remotesFolder then
	remotesFolder = Instance.new("Folder")
	remotesFolder.Name = "RacBoostRemotes"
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

local UseBoostItem = ensureRemote("UseBoostItem")
local BoostFX = ensureRemote("BoostFX")
local ChestReveal = ensureRemote("ChestReveal")
local ChestStateSync = ensureRemote("ChestStateSync")
local ChestRevealDone = ensureRemote("ChestRevealDone") -- rbGRANT: client ack after the result banner shows

local lastPuffAt = {} -- [Player] = serverTimeNow
local openedChests = {} -- [userId] = { [chestId] = true }

local function getJay()
	local tag = JayConfig.Tags and JayConfig.Tags.Jay or "JayNPC"
	local tagged = CollectionService:GetTagged(tag)
	if #tagged > 0 then
		return tagged[1]
	end
	return workspace:FindFirstChild("Jay")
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

local function hasEmptyHotbarSlot(player)
	if not (_G.JayInventory and _G.JayInventory.GetSlots) then
		return false
	end
	local slots = _G.JayInventory.GetSlots(player)
	if typeof(slots) ~= "table" then
		return false
	end
	for i = 1, (_G.JayInventory.SLOT_COUNT or 2) do
		if slots[i] == "" or slots[i] == nil then
			return true
		end
	end
	return false
end

-- Chest duplicate fix: if the rolled loot item is one the player already holds, pick from the loot items
-- they don't own, weighted by the same drop table. Returns nil only if every loot item is already owned.
local function rerollUnowned(player, rolled)
	local inv = _G.JayInventory
	if not (inv and inv.HasItem) or not inv.HasItem(player, rolled.itemId) then
		return rolled, false
	end
	local pool = (#activeLootPool > 0) and activeLootPool or ((Config.LootChests and Config.LootChests.Pool) or {})
	local candidates, total = {}, 0
	for _, entry in ipairs(pool) do
		if not inv.HasItem(player, entry.itemId) then
			table.insert(candidates, entry)
			total += (entry.weight or 0)
		end
	end
	if #candidates == 0 then
		return nil, true
	end
	local pick = candidates[#candidates]
	if total > 0 then
		local r = math.random() * total
		local acc = 0
		for _, entry in ipairs(candidates) do
			acc += (entry.weight or 0)
			if r < acc then
				pick = entry
				break
			end
		end
	else
		pick = candidates[math.random(1, #candidates)]
	end
	return { itemId = pick.itemId, rarity = pick.rarity, roll = rolled.roll, forced = false }, true
end

local function clearPlayerBoosts(player)
	player:SetAttribute("SmellingSaltsUntil", 0)
	player:SetAttribute("BradyRuthNightVisionUntil", 0)
end

local function syncOpenedChestsForPlayer(player)
	local byChest = openedChests[player.UserId] or {}
	ChestStateSync:FireClient(player, byChest)
end

-- WOR-40 Geek Bar overuse counter (Gabe, Dec 21 2026): server-set Player attribute RacGeekBarUses.
-- Gabe changed the rule (7:55 PM): the count does NOT carry over through death. It resets to 0 on Humanoid.Died
-- and again on CharacterAdded (backup). Starts at 0 on join, resets to 0 when RacGameMode's RacStartPressed
-- turns true (Play). A new session/reserved server starts fresh.
local GEEK_BAR_USES_ATTR = "RacGeekBarUses"

local function resetGeekBarUses(player)
	player:SetAttribute(GEEK_BAR_USES_ATTR, 0)
end

local function geekBarUsesValue(player)
	local cur = player:GetAttribute(GEEK_BAR_USES_ATTR)
	return if typeof(cur) == "number" then math.floor(cur) else 0
end

-- Call once per completed server-side Geek Bar use. kind = "boost" (puff) or "throw" (Jay-stun throw, if added later).
local function countGeekBarUse(player, kind)
	local cur = player:GetAttribute(GEEK_BAR_USES_ATTR)
	local n = (if typeof(cur) == "number" then math.floor(cur) else 0) + 1
	player:SetAttribute(GEEK_BAR_USES_ATTR, n)
	print(string.format("RACBOOST|GEEKBAR|use n=%d kind=%s", n, kind))
	return n
end

local function hookPlayer(player)
	player.CharacterAdded:Connect(function(char)
		clearPlayerBoosts(player)
		-- WOR-40 backup reset on spawn (only logs if the count wasn't already 0, e.g. Died already reset it)
		if geekBarUsesValue(player) ~= 0 then
			resetGeekBarUses(player)
			print("RACBOOST|GEEKBAR|reset why=spawn")
		elseif player:GetAttribute(GEEK_BAR_USES_ATTR) == nil then
			resetGeekBarUses(player)
		end
		task.defer(syncOpenedChestsForPlayer, player)
		local hum = char:WaitForChild("Humanoid", 8)
		if hum then
			-- Per-character connection: the Humanoid is destroyed with its character, so it doesn't leak.
			hum.Died:Connect(function()
				clearPlayerBoosts(player)
				resetGeekBarUses(player) -- WOR-40: count does not carry over through death
				print("RACBOOST|GEEKBAR|reset why=death")
			end)
		end
	end)
	resetGeekBarUses(player) -- WOR-40: RacGeekBarUses starts at 0 on join
	task.defer(syncOpenedChestsForPlayer, player)
end

Players.PlayerAdded:Connect(hookPlayer)
for _, p in ipairs(Players:GetPlayers()) do
	hookPlayer(p)
end
Players.PlayerRemoving:Connect(function(p)
	lastPuffAt[p] = nil
end)

-- WOR-40: reset RacGeekBarUses to 0 when the host presses Play (RacStartPressed false -> true).
local lastStartPressedForGeek = ReplicatedStorage:GetAttribute("RacStartPressed") == true
ReplicatedStorage:GetAttributeChangedSignal("RacStartPressed"):Connect(function()
	local nowPressed = ReplicatedStorage:GetAttribute("RacStartPressed") == true
	if not lastStartPressedForGeek and nowPressed then
		for _, p in ipairs(Players:GetPlayers()) do
			resetGeekBarUses(p)
		end
		print("RACBOOST|GEEKBAR|reset|RacStartPressed")
	end
	lastStartPressedForGeek = nowPressed
end)

-- Round reset hook: if RacGameStarted ever resets to false->true or RacEndingActive resets true->false,
-- clear openedChests so chests can be opened again in the new round.
local lastGameStarted = ReplicatedStorage:GetAttribute("RacGameStarted") == true
ReplicatedStorage:GetAttributeChangedSignal("RacGameStarted"):Connect(function()
	local nowStarted = ReplicatedStorage:GetAttribute("RacGameStarted") == true
	if not lastGameStarted and nowStarted then
		Logic.resetOpenedChests(openedChests)
		for _, p in ipairs(Players:GetPlayers()) do
			ChestStateSync:FireClient(p, {})
		end
		print("RACBOOST|CHESTRESET|RacGameStarted")
	end
	lastGameStarted = nowStarted
end)

local lastEndingActive = workspace:GetAttribute("RacEndingActive") == true
workspace:GetAttributeChangedSignal("RacEndingActive"):Connect(function()
	local nowEnding = workspace:GetAttribute("RacEndingActive") == true
	if lastEndingActive and not nowEnding then
		Logic.resetOpenedChests(openedChests)
		for _, p in ipairs(Players:GetPlayers()) do
			ChestStateSync:FireClient(p, {})
		end
		print("RACBOOST|CHESTRESET|RacEndingActive")
	end
	lastEndingActive = nowEnding
end)

-- rbGRANT (Gabe, 9:30 PM): "the item shows up in my inventory before it shows what i got."
-- The server still rolls (and rerolls duplicates) immediately and sends the reel result at once, but the
-- inventory grant (GiveItem -> slot attributes + InventorySync, which the hotbar reads) waits until the
-- earlier of: the opener's ChestRevealDone ack (same token, sent after the result banner shows), or the
-- server-side reel time (6.4 s, 6.9 s for LEGENDARY), never later than 8 s.
-- Duplicates are resolved at roll time (rerollUnowned, before the reel is sent), so the card shown is the
-- item granted. At grant time the inventory is only re-checked: if it can no longer take that exact item
-- (hands full / already holding it), the item is dropped at the chest instead of being swapped.
-- Leaving mid-spin drops the item at the chest through ServerStorage.RacItemDropApi "Spawn" (normal pickup).
-- Death does not clear the inventory (slots live in the Player's JayInventory folder), so a death mid-spin
-- grants on the normal ack/timeout and the item is kept through respawn like any other item.
local pendingGrants = {} -- [Player] = pending grant record
local pendingChestGrants = {} -- [chestId] = pending grant record (nobody can open that chest meanwhile)
local grantTokenSeq = 0

local function grantIsLegendary(result)
	local okR, Rarity = pcall(require, script:WaitForChild("Rarity"))
	if okR and type(Rarity) == "table" and type(Rarity.resolve) == "function" then
		local ok, tier = pcall(Rarity.resolve, result.itemId, result.rarity, Config.LootChests and Config.LootChests.Pool)
		if ok and type(tier) == "string" then
			return string.upper(tier) == "LEGENDARY"
		end
	end
	return type(result.rarity) == "string" and string.upper(result.rarity) == "LEGENDARY"
end

local function grantPlayerDead(player)
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	return hum ~= nil and hum.Health <= 0
end

-- Drop through the shared drop API (normal RacDroppedItem pickup), then move it to the chest.
local function grantDropAtChest(rec, player)
	local api = ServerStorage:FindFirstChild("RacItemDropApi") or ServerStorage:WaitForChild("RacItemDropApi", 5)
	if not (api and api:IsA("BindableFunction")) then
		return nil, "no_api"
	end
	local ok, model, why = pcall(function()
		return api:Invoke("Spawn", rec.itemId, player)
	end)
	if not ok or typeof(model) ~= "Instance" then
		return nil, tostring(ok and (why or model) or model)
	end
	local chest = rec.chest
	if chest and chest.Parent then
		local cf, size = chest:GetBoundingBox()
		local target = cf.Position + cf.LookVector * (size.Z / 2 + 1.6)
		-- rest it on the floor in front of the chest
		local rp = RaycastParams.new()
		rp.FilterType = Enum.RaycastFilterType.Exclude
		local ex = { chest }
		if player.Character then
			table.insert(ex, player.Character)
		end
		rp.FilterDescendantsInstances = ex
		local hit = workspace:Raycast(target + Vector3.new(0, 3, 0), Vector3.new(0, -8, 0), rp)
		local y = hit and (hit.Position.Y + 0.6) or (cf.Position.Y - size.Y / 2 + 0.6)
		pcall(function()
			model:PivotTo(CFrame.new(target.X, y, target.Z))
		end)
	end
	return model
end

local function finishGrant(rec, why)
	if rec.done then
		return -- exactly once, guarded by the record (token identifies it)
	end
	rec.done = true
	local player = rec.player
	if pendingGrants[player] == rec then
		pendingGrants[player] = nil
	end
	if pendingChestGrants[rec.chestId] == rec then
		pendingChestGrants[rec.chestId] = nil
	end
	local delay = os.clock() - rec.t0
	local outcome
	if why == "leave" or player.Parent == nil then
		why = "leave"
		local model, err = grantDropAtChest(rec, player)
		outcome = model and "dropped_at_chest" or ("drop_failed:" .. tostring(err))
	else
		if rec.died or grantPlayerDead(player) then
			why = "death"
		end
		local inv = _G.JayInventory
		local ok, err = false, "inventory_missing"
		if inv and inv.GiveItem then
			ok, err = inv.GiveItem(player, rec.itemId)
		end
		if ok then
			outcome = "granted"
		else
			-- inventory changed during the spin: never swap the revealed item, drop it at the chest instead
			local model, derr = grantDropAtChest(rec, player)
			outcome = (model and "dropped_at_chest:" or "drop_failed:") .. tostring(err) .. (model and "" or ":" .. tostring(derr))
			if err == "Hotbar full" then
				Remotes.SamStatus:FireClient(player, "Hands full")
			end
		end
	end
	print(string.format("RACLOOT|grant|delay=%.2f|why=%s|item=%s|player=%s|chest=%s|outcome=%s",
		delay, why, tostring(rec.itemId), player.Name, tostring(rec.chestId), outcome))
end

local function startPendingGrant(player, spec, chestModel, result)
	grantTokenSeq += 1
	local token = HttpService:GenerateGUID(false) .. "-" .. tostring(grantTokenSeq)
	local legendary = grantIsLegendary(result)
	local timeout = math.min(legendary and 6.9 or 6.4, 8)
	local rec = {
		player = player,
		chestId = spec.id,
		chest = chestModel,
		itemId = result.itemId,
		token = token,
		t0 = os.clock(),
		done = false,
		died = false,
	}
	pendingGrants[player] = rec
	pendingChestGrants[spec.id] = rec
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if hum then
		rec.diedConn = hum.Died:Connect(function()
			rec.died = true -- grant still happens on ack/timeout; inventory survives death
		end)
	end
	task.delay(timeout, function()
		if rec.diedConn then
			rec.diedConn:Disconnect()
		end
		finishGrant(rec, "timeout")
	end)
	return token
end

ChestRevealDone.OnServerEvent:Connect(function(player, token)
	local rec = pendingGrants[player]
	if not rec or rec.done then
		return
	end
	if typeof(token) ~= "string" or token ~= rec.token then
		print(string.format("RACLOOT|grant_ack_rejected|%s|bad_token", player.Name))
		return
	end
	if os.clock() - rec.t0 < 5.0 then -- rbGRANT: the banner can't show before ~6.4 s; ignore an early (spoofed) ack
		print(string.format("RACLOOT|grant_ack_rejected|%s|too_early", player.Name))
		return
	end
	if rec.diedConn then
		rec.diedConn:Disconnect()
	end
	finishGrant(rec, "ack")
end)

Players.PlayerRemoving:Connect(function(player)
	local rec = pendingGrants[player]
	if rec and not rec.done then
		if rec.diedConn then
			rec.diedConn:Disconnect()
		end
		finishGrant(rec, "leave")
	end
end)

-- Shared item use handler (JaysGeekBar and ChestGeekBar share the exact same puff/stun/cooldown path)
UseBoostItem.OnServerEvent:Connect(function(player, requestedItemId)
	if typeof(requestedItemId) ~= "string" then
		return
	end
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if not hum or hum.Health <= 0 or not hrp then
		return
	end

	local selectedId = getSelectedItem(player)
	if selectedId ~= requestedItemId then
		return
	end

	local now = workspace:GetServerTimeNow()

	if Logic.isGeekBarItem(requestedItemId) then
		local jay = getJay()
		local jayRoot = jay and jay:FindFirstChild("HumanoidRootPart")
		local jayPos = jayRoot and jayRoot.Position or nil

		local res = Logic.evaluateGeekBarPuff(
			hrp.Position,
			hrp.CFrame.LookVector,
			jayPos,
			now,
			lastPuffAt[player],
			Config.GeekBar
		)

		if not res.allowed then
			print(string.format("RACBOOST|COOLDOWN|%s|%.1fs remaining", player.Name, res.cooldownRemaining or 0))
			BoostFX:FireClient(player, "GeekBarCooldown", res.cooldownRemaining or 0)
			return
		end

		lastPuffAt[player] = now
		player:SetAttribute("GeekBarCooldownUntil", res.cooldownUntil)
		-- WOR-40: one count per accepted puff, hit or miss (out of range / not facing / no Jay all count).
		-- Only cooldown rejects don't count. pcall so a counter error can never skip the puff FX below.
		local okCount, countErr = pcall(countGeekBarUse, player, "boost")
		if not okCount then
			warn("RACBOOST|GEEKBAR|count_error|" .. tostring(countErr))
		end

		if res.stunned and jay then
			jay:SetAttribute("StunnedUntil", res.stunnedUntil)
			print(string.format(
				"RACBOOST|STUN|%s|Jay stunned %.1fs via %s (dist=%.1f, dot=%.2f)",
				player.Name,
				res.duration or Config.GeekBar.StunDuration,
				requestedItemId,
				res.dist or 0,
				res.dot or 0
			))
			Remotes.SamStatus:FireClient(player, "Jay stunned!")
		else
			print(string.format(
				"RACBOOST|MISS|%s|%s via %s (dist=%.1f)",
				player.Name,
				res.reason or "miss",
				requestedItemId,
				res.dist or -1
			))
		end

		BoostFX:FireAllClients("GeekBarPuff", player, res.stunned == true)
		return
	end

	-- jersey JacksonDartJersey: LEGENDARY collectible. Using it does nothing except a short "Legendary" toast
	-- for the player (not consumed, no wearing, no speed or other effect).
	if requestedItemId == "JacksonDartJersey" then -- jersey JacksonDartJersey
		Remotes.SamStatus:FireClient(player, "★ LEGENDARY ★ Jackson Dart Jersey")
		print(string.format("RACBOOST|JERSEY|use %s", player.Name))
		return
	end

	-- rb67 IndianaShorts: using them does nothing except show the stinky line again (not consumed)
	if requestedItemId == "IndianaShorts" then
		local sInv = player:FindFirstChild("JayInventory")
		if sInv and (sInv:GetAttribute("Slot1") == "IndianaShorts" or sInv:GetAttribute("Slot2") == "IndianaShorts") then
			Remotes.SamStatus:FireClient(player, "Ugh... these Indiana shorts are STINKY.")
		end
		return
	end

	if requestedItemId == Config.Items.SmellingSalts then
		if not (_G.JayInventory and _G.JayInventory.RemoveSelectedIf) then
			return
		end
		local removed = _G.JayInventory.RemoveSelectedIf(player, Config.Items.SmellingSalts)
		if not removed then
			return
		end
		local dur = Config.SmellingSalts.Duration
		player:SetAttribute("SmellingSaltsUntil", now + dur)
		BoostFX:FireClient(player, "SmellingSalts", dur)
		Remotes.SamStatus:FireClient(player, "Lillie Smelling Salts — unlimited sprint (20s)")
		print(string.format("RACBOOST|SALTS|%s|unlimited sprint %.0fs", player.Name, dur))
		return
	end

	if requestedItemId == Config.Items.BradyRuth then
		if not (_G.JayInventory and _G.JayInventory.RemoveSelectedIf) then
			return
		end
		local removed = _G.JayInventory.RemoveSelectedIf(player, Config.Items.BradyRuth)
		if not removed then
			return
		end
		local dur = Config.BradyRuth.Duration
		player:SetAttribute("BradyRuthNightVisionUntil", now + dur)
		BoostFX:FireClient(player, "BradyRuth", dur)
		Remotes.SamStatus:FireClient(player, "Brady Juice — night vision (20s)")
		print(string.format("RACBOOST|NIGHTVISION|%s|night vision %.0fs", player.Name, dur))
		return
	end

	-- CrumbleCookie: eat it (consumed, server-authoritative), crunch + eat animation on every client,
	-- then the eater says "I feel like Fat Rob" (chat bubble for everyone + toast for the eater). No other effects.
	if requestedItemId == "CrumbleCookie" then -- CrumbleCookie
		if not (_G.JayInventory and _G.JayInventory.RemoveSelectedIf) then
			return
		end
		local removed = _G.JayInventory.RemoveSelectedIf(player, "CrumbleCookie")
		if not removed then
			return
		end
		BoostFX:FireAllClients("CrumbleCookieEat", player)
		player:SetAttribute("RacGeekBarUses", 0) -- cookie clears the Geek Bar nausea
		print(string.format("RACBOOST|COOKIE|eat %s|nausea cleared", player.Name))
		task.delay(0.7, function() -- after the short eat animation
			if player.Parent then
				Remotes.SamStatus:FireClient(player, "I feel like Fat Rob")
			end
		end)
		return
	end
end)

-- Raycast helper to rest pickups and chests cleanly on Floor 1 surfaces
local function snapToSurface(pos, yOffset, excludeList)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = excludeList
	params.IgnoreWater = true

	local origin = Vector3.new(pos.X, pos.Y + 5.0, pos.Z)
	local hit = workspace:Raycast(origin, Vector3.new(0, -10.0, 0), params)
	if hit then
		return Vector3.new(pos.X, hit.Position.Y + (yOffset or 0), pos.Z)
	end
	return Vector3.new(pos.X, pos.Y + (yOffset or 0), pos.Z)
end

-- Build a low-part, polished Supply Chest model (12 parts, zero Neon, zero Light, zero "door" names)
local function buildChestModel(spec, baseCFrame)
	local model = Instance.new("Model")
	model.Name = spec.id

	local woodDark = Color3.fromRGB(76, 48, 28)
	local woodTrim = Color3.fromRGB(54, 34, 20)
	local woodLid = Color3.fromRGB(88, 56, 32)
	local iron = Color3.fromRGB(46, 50, 56)
	local brass = Color3.fromRGB(168, 132, 62)
	local interiorCol = Color3.fromRGB(20, 17, 15)

	local function makePart(name, size, color, material, localCf, collide, parent)
		local p = Instance.new("Part")
		p.Name = name
		p.Size = size
		p.Color = color
		p.Material = material
		p.Anchored = true
		p.CanCollide = collide
		p.CanQuery = true
		p.CanTouch = false
		p.CFrame = baseCFrame * localCf
		p.Parent = parent or model
		return p
	end

	-- Body sits on floor: BaseTrim Y=0..0.18, BaseBody Y=0.18..1.53 (height 1.35)
	local body = makePart("BaseBody", Vector3.new(3.2, 1.35, 1.9), woodDark, Enum.Material.WoodPlanks, CFrame.new(0, 0.855, 0), true)
	makePart("BaseTrim", Vector3.new(3.4, 0.18, 2.1), woodTrim, Enum.Material.Wood, CFrame.new(0, 0.09, 0), true)
	makePart("InteriorFelt", Vector3.new(2.96, 0.06, 1.66), interiorCol, Enum.Material.Fabric, CFrame.new(0, 1.52, 0), false)
	makePart("BandLeft", Vector3.new(0.18, 1.40, 1.98), iron, Enum.Material.Metal, CFrame.new(-1.05, 0.86, 0), false)
	makePart("BandRight", Vector3.new(0.18, 1.40, 1.98), iron, Enum.Material.Metal, CFrame.new(1.05, 0.86, 0), false)
	makePart("LockPlate", Vector3.new(0.44, 0.44, 0.08), brass, Enum.Material.Metal, CFrame.new(0, 1.34, -0.97), false)
	makePart("LockSlot", Vector3.new(0.10, 0.16, 0.04), Color3.fromRGB(22, 22, 26), Enum.Material.Metal, CFrame.new(0, 1.31, -1.01), false)

	-- Hinged lid sub-model pivoting around back-top edge (0, 1.53, +0.95)
	local lidFolder = Instance.new("Model")
	lidFolder.Name = "ChestLid"
	lidFolder.Parent = model

	local hinge = makePart("LidHinge", Vector3.new(0.1, 0.1, 0.1), iron, Enum.Material.Metal, CFrame.new(0, 1.53, 0.95), false, lidFolder)
	hinge.Transparency = 1
	lidFolder.PrimaryPart = hinge

	makePart("LidMain", Vector3.new(3.28, 0.36, 1.98), woodLid, Enum.Material.WoodPlanks, CFrame.new(0, 1.71, 0), true, lidFolder)
	makePart("LidCrown", Vector3.new(3.16, 0.16, 1.56), woodDark, Enum.Material.WoodPlanks, CFrame.new(0, 1.96, 0), false, lidFolder)
	makePart("LidBandLeft", Vector3.new(0.18, 0.42, 2.04), iron, Enum.Material.Metal, CFrame.new(-1.05, 1.73, 0), false, lidFolder)
	makePart("LidBandRight", Vector3.new(0.18, 0.42, 2.04), iron, Enum.Material.Metal, CFrame.new(1.05, 1.73, 0), false, lidFolder)
	makePart("LidClasp", Vector3.new(0.28, 0.24, 0.08), brass, Enum.Material.Metal, CFrame.new(0, 1.62, -1.00), false, lidFolder)

	model.PrimaryPart = body
	model:SetAttribute("ChestId", spec.id)

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "ChestOpenPrompt"
	prompt.ActionText = "Open"
	prompt.ObjectText = spec.displayName or "Supply Chest"
	prompt.HoldDuration = 0.2
	prompt.MaxActivationDistance = 9
	prompt.RequiresLineOfSight = false
	prompt.Parent = body

	prompt.Triggered:Connect(function(player)
		if not player or not player:IsA("Player") then
			return
		end
		if pendingChestGrants[spec.id] or pendingGrants[player] then -- rbGRANT: a reveal is still pending
			Remotes.SamStatus:FireClient(player, "Already opened")
			return
		end
		if not Logic.canOpenChest(openedChests, player.UserId, spec.id) then
			Remotes.SamStatus:FireClient(player, "Already opened")
			ChestStateSync:FireClient(player, openedChests[player.UserId] or {})
			return
		end
		if not hasEmptyHotbarSlot(player) then
			print(string.format("RACINV|BLOCK_FULL|%s|chest=%s", player.Name, tostring(spec.id)))
			Remotes.SamStatus:FireClient(player, "Hands full")
			return
		end

		local result = Logic.rollLootChest(
			math.random(),
			Config.LootChests.ForceLegendary,
			RunService:IsStudio(),
			activeLootPool
		)

		local rerolled
		result, rerolled = rerollUnowned(player, result)
		if not result then
			-- every loot item already owned (cannot happen with 2 slots and 3 loot items); leave the chest unopened
			print(string.format("RACINV|CHEST_NO_NEW|%s|chest=%s", player.Name, tostring(spec.id)))
			Remotes.SamStatus:FireClient(player, "You already have every chest item")
			return
		end
		if rerolled then
			print(string.format("RACINV|CHEST_REROLL|%s|chest=%s|duplicate roll replaced by %s", player.Name, tostring(spec.id), result.itemId))
		end

		-- rbGRANT: no immediate GiveItem. The chest is marked opened now (existing per-player semantics) and the
		-- grant is deferred until the reveal ack or the reel timeout (see startPendingGrant).
		if not (_G.JayInventory and _G.JayInventory.GiveItem) then
			Remotes.SamStatus:FireClient(player, "Can't take that right now")
			return
		end

		Logic.markChestOpened(openedChests, player.UserId, spec.id)
		print(string.format(
			"RACBOOST|CHEST|%s|%s|%s|%s|roll=%.4f",
			player.Name,
			spec.id,
			result.itemId,
			result.rarity,
			result.roll
		))
		local grantToken = startPendingGrant(player, spec, model, result) -- rbGRANT
		ChestReveal:FireClient(player, spec.id, result.itemId, result.rarity, result.roll, grantToken) -- rbGRANT: token appended
	end)

	return model
end

-- Basement chests: start the ray just above the basement floor (Y -16) so it can never land on Floor 1
-- or on the basement ceiling, and only accept a hit close to the configured basement floor height.
local function snapBasementChest(pos, excludeList)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = excludeList
	params.IgnoreWater = true
	local origin = Vector3.new(pos.X, pos.Y + 3.0, pos.Z)
	local hit = workspace:Raycast(origin, Vector3.new(0, -6.0, 0), params)
	if hit and math.abs(hit.Position.Y - pos.Y) <= 1.5 then
		return Vector3.new(pos.X, hit.Position.Y, pos.Z), hit.Instance:GetFullName()
	end
	return Vector3.new(pos.X, pos.Y, pos.Z), hit and ("rejected:" .. hit.Instance:GetFullName()) or "no hit"
end

-- Spawn 5 floor pickups + 4 loot chests (3 Floor 1 + 1 basement)
task.spawn(function()
	local deadline = os.clock() + 15
	while not (_G.JayInventory and _G.JayInventory.MakePickup) and os.clock() < deadline do
		task.wait(0.25)
	end
	if not (_G.JayInventory and _G.JayInventory.MakePickup) then
		warn("[RacBoostItems] _G.JayInventory.MakePickup not ready; skipping spawns")
		return
	end

	local readyDeadline = os.clock() + 6
	while workspace:GetAttribute("RacFloor1Ready") ~= true and os.clock() < readyDeadline do
		task.wait(0.25)
	end

	-- Floor pickups disabled (Config.FloorPickupsEnabled = false): no pickup folder is created, and a leftover
	-- Workspace.RacBoostPickups (e.g. saved in the place) is removed so nothing sits on the floor.
	local floorPickupsOn = Config.FloorPickupsEnabled == true and #Config.Pickups > 0
	local pickupFolder = workspace:FindFirstChild(Config.PickupsFolderName)
	if not floorPickupsOn then
		if pickupFolder then
			pickupFolder:Destroy()
		end
		pickupFolder = nil
	elseif not pickupFolder then
		pickupFolder = Instance.new("Folder")
		pickupFolder.Name = Config.PickupsFolderName
		pickupFolder.Parent = workspace
	end

	local chestFolder = workspace:FindFirstChild(Config.LootChests.FolderName)
	if not chestFolder then
		chestFolder = Instance.new("Folder")
		chestFolder.Name = Config.LootChests.FolderName
		chestFolder.Parent = workspace
	end

	local exclude = { chestFolder }
	if pickupFolder then
		table.insert(exclude, pickupFolder)
	end
	for _, p in ipairs(Players:GetPlayers()) do
		if p.Character then
			table.insert(exclude, p.Character)
		end
	end
	local jay = getJay()
	if jay then
		table.insert(exclude, jay)
	end

	-- 1) 5 floor pickups (3 Brady Ruth + 2 extra Geek Bar; no floor Smelling Salts)
	local spawnedPickups = 0
	for _, spec in ipairs(if floorPickupsOn then Config.Pickups else {}) do
		if not pickupFolder:FindFirstChild(spec.id) then
			local snapped = snapToSurface(spec.pos, spec.yOffset, exclude)
			local ok, model = pcall(_G.JayInventory.MakePickup, spec.itemId, snapped)
			if ok and model then
				model.Name = spec.id
				model.Parent = pickupFolder
				spawnedPickups += 1
				print(string.format(
					"RACBOOST|PICKUP|%s|%s|%.2f,%.2f,%.2f|%s",
					spec.id,
					spec.itemId,
					snapped.X,
					snapped.Y,
					snapped.Z,
					spec.area
				))
			else
				warn("[RacBoostItems] Failed to spawn pickup " .. tostring(spec.id) .. ": " .. tostring(model))
			end
		end
	end

	-- 2) 4 loot chests (3 Floor 1 + 1 basement)
	local hasBasementChest = false
	for _, spec in ipairs(Config.LootChests.Spawns) do
		if spec.basement then
			hasBasementChest = true
		end
	end
	if hasBasementChest then
		local basementDeadline = os.clock() + 30
		while workspace:GetAttribute("RacBasementReady") ~= true and os.clock() < basementDeadline do
			task.wait(0.25)
		end
		print("RACLOOT|basement ready=" .. tostring(workspace:GetAttribute("RacBasementReady") == true))
	end

	local spawnedChests = 0
	for _, spec in ipairs(Config.LootChests.Spawns) do
		if not chestFolder:FindFirstChild(spec.id) then
			local floorPos, floorHit
			if spec.basement then
				floorPos, floorHit = snapBasementChest(spec.pos, exclude)
			else
				floorPos = snapToSurface(spec.pos, 0, exclude)
			end
			local cf = CFrame.new(floorPos) * CFrame.Angles(0, math.rad(spec.yaw or 0), 0)
			local okBuild, chest = pcall(buildChestModel, spec, cf)
			if okBuild and chest then
				chest.Parent = chestFolder
				spawnedChests += 1
				print(string.format(
					"RACLOOT|built|%s|%.2f,%.2f,%.2f|yaw=%s|%s%s",
					spec.id,
					floorPos.X,
					floorPos.Y,
					floorPos.Z,
					tostring(spec.yaw or 0),
					spec.room,
					floorHit and ("|floor=" .. floorHit) or ""
				))
			else
				warn("[RacBoostItems] Failed to build chest " .. tostring(spec.id) .. ": " .. tostring(chest))
			end
		end
	end

	print(string.format("RACBOOST|READY|pickups=%d|chests=%d", spawnedPickups, spawnedChests))

	-- Actual floor spawns present after startup: boost pickups left anywhere in Workspace.
	local floorSpawns = 0
	local pf = workspace:FindFirstChild(Config.PickupsFolderName)
	if pf then
		floorSpawns += #pf:GetChildren()
	end
	for _, d in ipairs(workspace:GetDescendants()) do
		if d:IsA("Model") and d.Name:match("^(BradyRuth_|GeekBar_|Salts_|SmellingSalts_)") and not d:IsDescendantOf(chestFolder) and (not pf or not d:IsDescendantOf(pf)) then
			floorSpawns += 1
		end
	end
	print("RACBOOST|FLOORSPAWNS=" .. tostring(floorSpawns))
end)

-- rb67 IndianaShorts: server side. Watches the replicated JayInventory Slot1/Slot2 attributes.
--   * logs RACBOOST|SHORTS|pickup|<player> and shows "Ugh... these Indiana shorts are STINKY." when it enters a slot
--   * while it is in a slot and the player is alive: Player attribute RacSpeedMult_Shorts = 0.75 (read by the shared
--     rb67 RacSpeedMult hook in BoostItemsClient); nil on drop / leaving the inventory / death; back on respawn if kept
--   * logs RACBOOST|SHORTS|slow on|off why=<reason>
--   * using it only shows the stinky line again (see UseBoostItem handler); it is not consumed
local SHORTS_ID = "IndianaShorts"
local SHORTS_MULT = 0.75
local SHORTS_STINKY = "Ugh... these Indiana shorts are STINKY."
local shortsState = {} -- [Player] = { had = bool, dead = bool, slow = bool }

local function shortsInSlots(player)
	local f = player:FindFirstChild("JayInventory")
	if not f then
		return false
	end
	return f:GetAttribute("Slot1") == SHORTS_ID or f:GetAttribute("Slot2") == SHORTS_ID
end

local function shortsStinky(player)
	Remotes.SamStatus:FireClient(player, SHORTS_STINKY)
end

local function shortsStateOf(player)
	local st = shortsState[player]
	if not st then
		st = { had = false, dead = false, slow = false }
		shortsState[player] = st
	end
	return st
end

local function shortsSlowUpdate(player, whyOff)
	local st = shortsStateOf(player)
	local has = shortsInSlots(player)
	local want = has and not st.dead
	if want and not st.slow then
		st.slow = true
		player:SetAttribute("RacSpeedMult_Shorts", SHORTS_MULT)
		print(string.format("RACBOOST|SHORTS|slow on why=%s", has and (whyOff == "respawn" and "respawn" or "held") or "held"))
	elseif not want and st.slow then
		st.slow = false
		player:SetAttribute("RacSpeedMult_Shorts", nil)
		print(string.format("RACBOOST|SHORTS|slow off why=%s", st.dead and "death" or (whyOff or "left_inventory")))
	elseif not want and player:GetAttribute("RacSpeedMult_Shorts") ~= nil then
		player:SetAttribute("RacSpeedMult_Shorts", nil)
	end
end

local function shortsCheck(player, why)
	local st = shortsStateOf(player)
	local has = shortsInSlots(player)
	if has and not st.had then
		print("RACBOOST|SHORTS|pickup|" .. player.Name)
		-- let the chest reveal finish / JayHotbar's "Picked up ..." show first
		task.delay(1.2, function()
			if player.Parent and shortsInSlots(player) then
				shortsStinky(player)
			end
		end)
	end
	st.had = has
	shortsSlowUpdate(player, why)
end

local function shortsWatchInventory(player, f)
	if f:GetAttribute("RacShortsWatched") then
		return
	end
	f:SetAttribute("RacShortsWatched", true)
	f:GetAttributeChangedSignal("Slot1"):Connect(function()
		shortsCheck(player, "dropped_or_removed")
	end)
	f:GetAttributeChangedSignal("Slot2"):Connect(function()
		shortsCheck(player, "dropped_or_removed")
	end)
	shortsCheck(player, "init")
end

local function shortsWatchDeath(player, char)
	local st = shortsStateOf(player)
	st.dead = false
	shortsSlowUpdate(player, "respawn")
	local hum = char:WaitForChild("Humanoid", 8)
	if hum then
		if hum.Health <= 0 then
			st.dead = true
			shortsSlowUpdate(player, "death")
			return
		end
		hum.Died:Connect(function()
			shortsStateOf(player).dead = true
			shortsSlowUpdate(player, "death")
		end)
	end
end

local function shortsHookPlayer(player)
	player:SetAttribute("RacSpeedMult_Shorts", nil)
	local f = player:FindFirstChild("JayInventory")
	if f then
		shortsWatchInventory(player, f)
	end
	player.ChildAdded:Connect(function(c)
		if c.Name == "JayInventory" then
			shortsWatchInventory(player, c)
		end
	end)
	player.CharacterAdded:Connect(function(char)
		shortsWatchDeath(player, char)
	end)
	if player.Character then
		task.spawn(shortsWatchDeath, player, player.Character)
	end
end

Players.PlayerAdded:Connect(shortsHookPlayer)
for _, p in ipairs(Players:GetPlayers()) do
	shortsHookPlayer(p)
end
Players.PlayerRemoving:Connect(function(p)
	shortsState[p] = nil
end)
