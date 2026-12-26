-- Pure slot & offhand candle logic for RAC 2-slot inventory (unit-testable under Lune)
local Logic = {}

Logic.SLOT_COUNT = 2
Logic.OFFHAND_ITEM = "Candle"

function Logic.isOffhandItem(itemId)
	return itemId == "Candle" or itemId == "Flashlight"
end

function Logic.normalizeSlots(slots)
	local out = table.create(Logic.SLOT_COUNT, "")
	if typeof then
		if typeof(slots) ~= "table" then
			return out
		end
	elseif type(slots) ~= "table" then
		return out
	end
	for i = 1, Logic.SLOT_COUNT do
		local v = slots[i]
		if type(v) == "string" and v ~= "" and not Logic.isOffhandItem(v) then
			out[i] = v
		else
			out[i] = ""
		end
	end
	return out
end

function Logic.firstEmpty(slots)
	for i = 1, Logic.SLOT_COUNT do
		if slots[i] == "" or slots[i] == nil then
			return i
		end
	end
	return nil
end

function Logic.hasEmptySlot(slots)
	return Logic.firstEmpty(Logic.normalizeSlots(slots)) ~= nil
end

function Logic.findItem(slots, itemId)
	if type(itemId) ~= "string" or itemId == "" then
		return nil
	end
	for i = 1, Logic.SLOT_COUNT do
		if slots[i] == itemId then
			return i
		end
	end
	return nil
end

function Logic.canGiveItem(slots, itemId)
	if type(itemId) ~= "string" or itemId == "" then
		return false, "Invalid item"
	end
	if Logic.isOffhandItem(itemId) then
		return false, "Candle is always in your offhand"
	end
	local clean = Logic.normalizeSlots(slots)
	if Logic.findItem(clean, itemId) then
		return false, "Already have it"
	end
	local idx = Logic.firstEmpty(clean)
	if not idx then
		return false, "Hotbar full"
	end
	return true, idx
end

function Logic.giveItem(slots, itemId)
	local clean = Logic.normalizeSlots(slots)
	local ok, res = Logic.canGiveItem(clean, itemId)
	if not ok then
		return false, res, clean
	end
	clean[res] = itemId
	return true, res, clean
end

function Logic.removeItem(slots, itemId)
	local clean = Logic.normalizeSlots(slots)
	if Logic.isOffhandItem(itemId) then
		return false, nil, clean
	end
	local idx = Logic.findItem(clean, itemId)
	if not idx then
		return false, nil, clean
	end
	clean[idx] = ""
	return true, idx, clean
end

function Logic.removeSelectedIf(slots, selected, itemId)
	local clean = Logic.normalizeSlots(slots)
	if Logic.isOffhandItem(itemId) then
		return false, nil, clean
	end
	local sel = (type(selected) == "number") and math.clamp(math.floor(selected), 1, Logic.SLOT_COUNT) or 1
	if clean[sel] == itemId then
		clean[sel] = ""
		return true, sel, clean
	end
	local idx = Logic.findItem(clean, itemId)
	if not idx then
		return false, nil, clean
	end
	clean[idx] = ""
	return true, idx, clean
end

function Logic.shouldSuppressHotbarKey(slotIndex, endingActive)
	if not slotIndex then
		return true
	end
	if endingActive == true then
		return true
	end
	return false
end

function Logic.formatFullHint(err)
	if err == "Hotbar full" then
		return "Hands full"
	end
	return err or "Can't carry that"
end

return Logic
