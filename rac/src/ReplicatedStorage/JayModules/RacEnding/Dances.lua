-- ModuleScript: ReplicatedStorage/JayModules/RacEnding/Dances
-- Official Roblox built-in default dance/emote animation registry (R15 + R6).
-- These assets are owned by Roblox and load reliably in Studio and live servers
-- with no creator-permission errors.

local Config = require(script.Parent:WaitForChild("Config"))

local Dances = {}

Dances.LIST = Config.Dances
Dances.COUNT = #Config.Dances

function Dances.get(id)
	if type(id) ~= "number" or id ~= math.floor(id) then
		return nil
	end
	return Dances.LIST[id]
end

function Dances.assetId(id, isR15)
	local entry = Dances.get(id)
	if not entry then
		return nil
	end
	return isR15 and entry.r15 or entry.r6
end

function Dances.speed(id)
	local entry = Dances.get(id)
	return (entry and entry.speed) or 1.0
end

function Dances.allAssetIds()
	local ids = {}
	for _, entry in ipairs(Dances.LIST) do
		table.insert(ids, entry.r15)
		table.insert(ids, entry.r6)
	end
	return ids
end

return Dances
