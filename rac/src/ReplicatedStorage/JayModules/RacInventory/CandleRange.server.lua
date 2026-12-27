-- Script: ReplicatedStorage/JayModules/RacInventory/CandleRange (Server)
-- candle-range pass (Dec 23 2026, RAC builder ask-d7dtm7): publishes each player's current effective candle
-- light Range as the numeric Player attribute "CandleRange", so server code (Jay's sight) can read it.
-- The CandleGlow PointLight itself is created on the client (StarterPlayerScripts.JayFlashlight), so the server
-- computes the same value from the same settings instead of trusting the client:
--   * 0            no living character, or no Held_Candle on it
--   * RANGE (26)   normal, including the intro and the ending (neither changes the candle range)
--   * RANGE + 8    Brady Juice night vision active: timer running, player alive, game started, ending not active
--                  (same conditions as BoostItemsClient nvUpdate, except its client-only "scare" camera check)
-- The +/-1.2 stud flicker wobble is not included; this is the nominal range.
-- Log: CANDLE|RANGE|player=<name>|range=<n>|why=<...> once per player on spawn, then only when the value changes.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

if not RunService:IsServer() then
	return
end

local ATTR = "CandleRange"
local RANGE = 26 -- must match RANGE in StarterPlayerScripts.JayFlashlight
local CANDLE_NAME = "Held_Candle"
local CHECK_EVERY = 0.25

local JayModules = ReplicatedStorage:WaitForChild("JayModules")
local BoostConfig = require(JayModules:WaitForChild("RacBoostItems"):WaitForChild("Config"))
local NV_BONUS = (BoostConfig.BradyRuth and BoostConfig.BradyRuth.CandleRangeBonus) or 8

local function nightVisionOn(player, hum)
	local nvUntil = player:GetAttribute("BradyRuthNightVisionUntil")
	if typeof(nvUntil) ~= "number" or workspace:GetServerTimeNow() >= nvUntil then
		return false
	end
	if hum.Health <= 0 then
		return false
	end
	if ReplicatedStorage:GetAttribute("RacGameStarted") ~= true then
		return false
	end
	if workspace:GetAttribute("RacEndingActive") == true or ReplicatedStorage:GetAttribute("RacEndingStarted") == true then
		return false
	end
	return true
end

local function compute(player)
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not char or not char.Parent or not hum or hum.Health <= 0 then
		return 0, "dead"
	end
	if not char:FindFirstChild(CANDLE_NAME) then
		return 0, "nocandle"
	end
	if nightVisionOn(player, hum) then
		return math.min(RANGE + NV_BONUS, 60), "brady"
	end
	return RANGE, "normal"
end

local last = {} -- [player] = last published value
local spawned = {} -- [player] = true once the spawn line was printed

local function publish(player, force)
	local value, why = compute(player)
	if not force and last[player] == value then
		return
	end
	last[player] = value
	player:SetAttribute(ATTR, value)
	print(("CANDLE|RANGE|player=%s|range=%s|why=%s"):format(player.Name, tostring(value), why))
end

local function hookCharacter(player, character)
	-- spawn / respawn: wait briefly for the offhand candle to be attached, then log once
	task.spawn(function()
		local t0 = os.clock()
		while not character:FindFirstChild(CANDLE_NAME) and os.clock() - t0 < 5 and character.Parent do
			task.wait(0.1)
		end
		if player.Parent and player.Character == character then
			spawned[player] = true
			publish(player, true)
		end
	end)
	local hum = character:FindFirstChildOfClass("Humanoid") or character:WaitForChild("Humanoid", 10)
	if hum and hum:IsA("Humanoid") then
		hum.Died:Connect(function()
			publish(player)
		end)
	end
end

local function hookPlayer(player)
	player:SetAttribute(ATTR, 0)
	player.CharacterAdded:Connect(function(character)
		hookCharacter(player, character)
	end)
	player.CharacterRemoving:Connect(function()
		task.defer(publish, player)
	end)
	if player.Character then
		hookCharacter(player, player.Character)
	end
end

Players.PlayerAdded:Connect(hookPlayer)
for _, p in ipairs(Players:GetPlayers()) do
	hookPlayer(p)
end
Players.PlayerRemoving:Connect(function(player)
	last[player] = nil
	spawned[player] = nil
end)

task.spawn(function()
	while true do
		task.wait(CHECK_EVERY)
		for _, player in ipairs(Players:GetPlayers()) do
			if spawned[player] then
				publish(player)
			end
		end
	end
end)
