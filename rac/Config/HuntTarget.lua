--[[
	ModuleScript: HuntTarget
	Place in: ReplicatedStorage.20HoursDan.HuntTarget

	Picks any alive player as the hunt target (nearest to Dan when a position is given).
]]

local Players = game:GetService("Players")

local HuntTarget = {}

local function isAlive(player: Player): boolean
	if player:GetAttribute("RacEndingSafe") or player:GetAttribute("RacEliminated")
		or player:GetAttribute("DanControlsLocked") then
		return false -- RacEnding: nobody is hunted during the finale outside the RAC
	end
	local character = player.Character
	if not character or character:GetAttribute("RacIntroShield") or character:GetAttribute("JayCaptured")
		or character:GetAttribute("MonsterCaptured") or character:GetAttribute("StephanieCaptured")
		or character:GetAttribute("DanCaptured") then
		return false
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	return humanoid ~= nil and humanoid.Health > 0
end

function HuntTarget.IsHuntPlayer(player: Player): boolean
	return player ~= nil and isAlive(player)
end

-- Optional fromPosition (Vector3): prefer the nearest alive player to that point (e.g. Dan).
function HuntTarget.GetHuntPlayer(fromPosition: Vector3?, eligible: ((Player, Model?, BasePart?) -> boolean)?): Player?
	local best: Player? = nil
	local bestDist = math.huge

	for _, player in Players:GetPlayers() do
		if not isAlive(player) then
			continue
		end
		if not fromPosition then
			return player
		end
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		if root and (not eligible or eligible(player, player.Character, root)) then
			local d = (root.Position - fromPosition).Magnitude
			if d < bestDist then
				bestDist = d
				best = player
			end
		end
	end

	return best
end

function HuntTarget.GetHuntCharacter(fromPosition: Vector3?): Model?
	local player = HuntTarget.GetHuntPlayer(fromPosition)
	if player and player.Character then
		return player.Character
	end
	return nil
end

function HuntTarget.GetRootPart(character: Model?): BasePart?
	if not character then
		return nil
	end
	return character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

return HuntTarget
