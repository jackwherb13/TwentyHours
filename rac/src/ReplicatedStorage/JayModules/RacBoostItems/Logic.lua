-- ModuleScript: ReplicatedStorage/JayModules/RacBoostItems/Logic
-- Pure, testable logic for Geek Bar stun (shared by JaysGeekBar & ChestGeekBar),
-- Smelling Salts sprint, Brady Ruth night vision, and Loot Chest rolls & reveal strips.

local Logic = {}

local function flatUnit(dx, dz)
	local mag = math.sqrt(dx * dx + dz * dz)
	if mag < 1e-4 then
		return 0, 0, 0
	end
	return dx / mag, dz / mag, mag
end

function Logic.isGeekBarItem(itemId)
	return itemId == "JaysGeekBar" or itemId == "ChestGeekBar"
end

function Logic.isStunned(stunnedUntil, now)
	return type(stunnedUntil) == "number" and type(now) == "number" and now < stunnedUntil
end

function Logic.evaluateGeekBarPuff(playerPos, playerLook, jayPos, now, lastPuffAt, cfg)
	local cooldown = (cfg and cfg.Cooldown) or 3.0 -- fallback matches Config.GeekBar.Cooldown
	local range = (cfg and cfg.StunRange) or 12.0
	local minDot = (cfg and cfg.MinFacingDot) or 0.25
	local duration = (cfg and cfg.StunDuration) or 3.5

	if type(lastPuffAt) == "number" then
		local elapsed = now - lastPuffAt
		if elapsed < cooldown then
			return {
				allowed = false,
				reason = "cooldown",
				stunned = false,
				cooldownRemaining = cooldown - elapsed,
			}
		end
	end

	if not jayPos then
		return {
			allowed = true,
			reason = "no_jay",
			stunned = false,
			cooldownUntil = now + cooldown,
		}
	end

	local dx = jayPos.X - playerPos.X
	local dy = jayPos.Y - playerPos.Y
	local dz = jayPos.Z - playerPos.Z
	local dist3d = math.sqrt(dx * dx + dy * dy + dz * dz)

	if dist3d > range then
		return {
			allowed = true,
			reason = "out_of_range",
			stunned = false,
			dist = dist3d,
			cooldownUntil = now + cooldown,
		}
	end

	if math.abs(dy) > 8 then
		return {
			allowed = true,
			reason = "different_floor",
			stunned = false,
			dist = dist3d,
			cooldownUntil = now + cooldown,
		}
	end

	local toX, toZ, flatDist = flatUnit(dx, dz)
	local lookX, lookZ = flatUnit(playerLook.X, playerLook.Z)
	local dot = 1.0
	if flatDist >= 0.5 then
		dot = toX * lookX + toZ * lookZ
	end

	if dot < minDot then
		return {
			allowed = true,
			reason = "not_facing",
			stunned = false,
			dist = dist3d,
			dot = dot,
			cooldownUntil = now + cooldown,
		}
	end

	return {
		allowed = true,
		reason = "stunned",
		stunned = true,
		dist = dist3d,
		dot = dot,
		stunnedUntil = now + duration,
		duration = duration,
		cooldownUntil = now + cooldown,
	}
end

function Logic.computeSprintState(now, saltsUntil, shiftHeld, walkSpeed, sprintSpeed, locked)
	local walk = walkSpeed or 16
	local sprint = sprintSpeed or 24
	if locked then
		return { active = false, remaining = 0, walkSpeed = nil }
	end
	local active = type(saltsUntil) == "number" and now < saltsUntil
	if active then
		return {
			active = true,
			remaining = saltsUntil - now,
			walkSpeed = sprint,
		}
	end
	return {
		active = false,
		remaining = 0,
		walkSpeed = shiftHeld and sprint or walk,
	}
end

function Logic.computeNightVisionState(now, nvUntil, introLit, endingActive)
	if introLit or endingActive then
		return { active = false, remaining = 0, suppressed = true }
	end
	local active = type(nvUntil) == "number" and now < nvUntil
	if active then
		return { active = true, remaining = nvUntil - now, suppressed = false }
	end
	return { active = false, remaining = 0, suppressed = false }
end

-- Loot Chest server roll:
-- Normalized roll from Config.LootChests.Pool, skipping any item id not registered in Items.lua.
-- forceLegendary is honoured ONLY when isStudio == true.
local function isItemRegistered(itemsModule, itemId)
	if type(itemId) ~= "string" or itemId == "" then
		return false
	end
	if type(itemsModule) ~= "table" then
		return true
	end
	if type(itemsModule.Labels) == "table" and itemsModule.Labels[itemId] ~= nil then
		return true
	end
	return itemsModule[itemId] ~= nil
end

function Logic.buildActivePool(pool, itemsModule)
	local active = {}
	local skipped = {}
	local total = 0
	if type(pool) ~= "table" then
		return active, skipped, 0
	end
	for _, entry in ipairs(pool) do
		local id = entry and entry.itemId
		local w = tonumber(entry and entry.weight) or 0
		if not isItemRegistered(itemsModule, id) then
			table.insert(skipped, tostring(id))
		elseif w > 0 then
			table.insert(active, {
				itemId = id,
				rarity = entry.rarity or "COMMON",
				weight = w,
			})
			total += w
		end
	end
	return active, skipped, total
end

local function defaultActivePool()
	local okCfg, cfg = pcall(require, script.Parent:WaitForChild("Config"))
	local pool = okCfg and type(cfg) == "table" and cfg.LootChests and cfg.LootChests.Pool
	if type(pool) ~= "table" then
		return nil, 0
	end
	local jayModules = script.Parent and script.Parent.Parent
	local itemsMod = nil
	if jayModules then
		local okItems, mod = pcall(function()
			return require(jayModules:WaitForChild("Items"))
		end)
		if okItems and type(mod) == "table" then
			itemsMod = mod
		end
	end
	local active, _, total = Logic.buildActivePool(pool, itemsMod)
	if #active == 0 or total <= 0 then
		return nil, 0
	end
	return active, total
end

local function pickFromActivePool(r, activePool)
	local pool = activePool
	local total = 0
	if type(pool) == "table" and #pool > 0 then
		for _, e in ipairs(pool) do
			total += (tonumber(e.weight) or 0)
		end
	else
		pool, total = defaultActivePool()
	end
	if not pool or #pool == 0 or total <= 0 then
		return nil
	end
	local target = r * total
	local acc = 0
	for _, e in ipairs(pool) do
		acc += (tonumber(e.weight) or 0)
		if target < acc then
			return e
		end
	end
	return pool[#pool]
end

function Logic.rollLootChest(roll, forceLegendary, isStudio, activePool)
	if forceLegendary == true and isStudio == true then
		local pool = (type(activePool) == "table" and #activePool > 0) and activePool or (defaultActivePool())
		if pool then
			for _, e in ipairs(pool) do
				if e.rarity == "LEGENDARY" then
					return {
						itemId = e.itemId,
						rarity = "LEGENDARY",
						roll = 0.9999,
						forced = true,
					}
				end
			end
		end
		return {
			itemId = "AlexLillySmellingSalts",
			rarity = "UNCOMMON",
			roll = 0.9999,
			forced = true,
		}
	end

	local r = tonumber(roll) or 0
	if r < 0 then r = 0 end
	if r >= 1 then r = 0.999999 end

	local pooled = pickFromActivePool(r, activePool)
	if pooled then
		return {
			itemId = pooled.itemId,
			rarity = pooled.rarity,
			roll = r,
			forced = false,
		}
	end

	if r < 0.45 then
		return {
			itemId = "BradyRuthEnergy",
			rarity = "COMMON",
			roll = r,
			forced = false,
		}
	elseif r < 0.90 then
		return {
			itemId = "ChestGeekBar",
			rarity = "COMMON",
			roll = r,
			forced = false,
		}
	else
		return {
			itemId = "AlexLillySmellingSalts",
			rarity = "UNCOMMON",
			roll = r,
			forced = false,
		}
	end
end

-- Per-player per-chest tracking helpers
function Logic.canOpenChest(openedByUser, userId, chestId)
	local byChest = openedByUser[userId]
	if not byChest then
		return true
	end
	return byChest[chestId] ~= true
end

function Logic.markChestOpened(openedByUser, userId, chestId)
	local byChest = openedByUser[userId]
	if not byChest then
		byChest = {}
		openedByUser[userId] = byChest
	end
	byChest[chestId] = true
end

function Logic.resetOpenedChests(openedByUser)
	for k in pairs(openedByUser) do
		openedByUser[k] = nil
	end
end

-- Build the CS-style reveal strip so strip[winningIndex] is guaranteed to be the server-chosen item.
function Logic.buildRevealStrip(winningItemId, winningRarity, totalCards, winningIndex, rngFn, activePool)
	local count = totalCards or 42
	local winIdx = winningIndex or 34
	local nextRand = rngFn or math.random
	local strip = table.create(count)
	local pool = (type(activePool) == "table" and #activePool > 0) and activePool or (defaultActivePool())

	for i = 1, count do
		if i == winIdx then
			strip[i] = { itemId = winningItemId, rarity = winningRarity }
		else
			local r = nextRand()
			local pooled = pickFromActivePool(r, pool)
			if pooled then
				strip[i] = { itemId = pooled.itemId, rarity = pooled.rarity }
			elseif r < 0.45 then
				strip[i] = { itemId = "BradyRuthEnergy", rarity = "COMMON" }
			elseif r < 0.90 then
				strip[i] = { itemId = "ChestGeekBar", rarity = "COMMON" }
			else
				strip[i] = { itemId = "AlexLillySmellingSalts", rarity = "UNCOMMON" }
			end
		end
	end

	return strip
end

return Logic
