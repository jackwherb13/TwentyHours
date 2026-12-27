--!strict
-- One server owns one escape. Keep gameplay decisions independent of presentation.
local Run = {}

function Run.count(delivered: { [string]: boolean }, list: { string }): number
	local total = 0
	for _, id in ipairs(list) do
		if delivered[id] then
			total += 1
		end
	end
	return total
end

function Run.canSearch(seconds: number, distance: number, memory: number): boolean
	return seconds < memory and distance > 2.25
end

function Run.ambience(deliveries: number, card: boolean, distance: number, quiet: boolean): number
	-- Leave the room sounds audible, but make space for real, spatialized pursuit cues.
	local floor = if card then 0.62 else 1 - 0.055 * math.clamp(deliveries, 0, 5)
	local proximity = math.clamp((52 - distance) / 38, 0, 1)
	return floor * (1 - 0.68 * proximity) * (if quiet then 0.28 else 1)
end

function Run.exchange(slots: { string }, selected: number, expected: string, reward: string): { string }?
	if slots[selected] ~= expected then
		return nil
	end
	local nextSlots = table.clone(slots)
	nextSlots[selected] = if table.find(slots, reward) then "" else reward
	return nextSlots
end

return Run
