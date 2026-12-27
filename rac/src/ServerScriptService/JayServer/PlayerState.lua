-- ModuleScript: ServerScriptService/JayServer/PlayerState
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Modules = ReplicatedStorage:WaitForChild("JayModules")
local Config = require(Modules:WaitForChild("Config"))
local JaySafeZones = require(Modules:WaitForChild("JaySafeZones")) -- rbJAYSAFE
local Remotes = require(Modules:WaitForChild("Remotes"))

local state = {}
local PlayerState = {}

local function ensure(player)
	if not state[player] then
		state[player] = {
			Hiding = false,
			HideSpot = nil,
			Captured = false,
			Bleeding = false,
			BleedThread = nil,
			FailsafeThread = nil,
		}
	end
	return state[player]
end

function PlayerState.isCapturable(player)
	local s = ensure(player)
	if player:GetAttribute("RacEndingSafe") or player:GetAttribute("RacEliminated")
		or player:GetAttribute("DanControlsLocked") then return false end
	local character = player.Character
	if character and (character:GetAttribute("MonsterCaptured") or character:GetAttribute("DanCaptured")
		or character:GetAttribute("StephanieCaptured")) then return false end
	-- Intro uses JayCaptured as a temporary shield. After the intro is done, that shield must not hide the player.
	local catchOpen = player:GetAttribute("RacCatchOpen") == true
	local introShield = character and (character:GetAttribute("RacIntroSetJayCaptured") == true or character:GetAttribute("RacIntroShield") == true)
	if character and character:GetAttribute("JayCaptured") and not (introShield and catchOpen) then
		return false
	end
	if s.Captured or s.Bleeding then
		return false
	end
	if s.Hiding and Config.HiddenIsUndetectable then
		return false
	end
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	return hum ~= nil and hum.Health > 0
end

function PlayerState.isHiding(player)
	return ensure(player).Hiding
end

function PlayerState.setCaptured(player, captured)
	ensure(player).Captured = captured
end

function PlayerState.getHide(player)
	return ensure(player).HideSpot
end

function PlayerState.setHide(player, spotOrNil)
	local s = ensure(player)
	s.Hiding = spotOrNil ~= nil
	s.HideSpot = spotOrNil
	Remotes.HideState:FireClient(player, s.Hiding, spotOrNil and spotOrNil.Kind or nil)
end

function PlayerState.startBleed(player)
	local s = ensure(player)
	if s.Bleeding then return end
	s.Captured = true
	s.Bleeding = true
	Remotes.BleedState:FireClient(player, true)
	Remotes.VictimAnim:FireClient(player, "Victim_BleedOut")

	s.BleedThread = task.spawn(function()
		while s.Bleeding and player.Parent do
			local char = player.Character
			local hum = char and char:FindFirstChildOfClass("Humanoid")
			if not hum or hum.Health <= 0 then break end
			hum:TakeDamage(Config.BleedDamage)
			task.wait(Config.BleedTickSeconds)
		end
	end)

	s.FailsafeThread = task.delay(Config.BleedOutMaxSeconds, function()
		if s.Bleeding then
			PlayerState.killNow(player)
		end
	end)
end

function PlayerState.rescue(player)
	local s = ensure(player)
	s.Bleeding = false
	s.Captured = false
	if s.BleedThread then task.cancel(s.BleedThread) s.BleedThread = nil end
	if s.FailsafeThread then task.cancel(s.FailsafeThread) s.FailsafeThread = nil end
	Remotes.BleedState:FireClient(player, false)
	Remotes.VictimAnim:FireClient(player, "Victim_Rescued")

	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if hum then
		hum.PlatformStand = false
		hum.WalkSpeed = 16
		hum.AutoRotate = true
	end
	if hrp then
		hrp.Anchored = false
	end
end

function PlayerState.killNow(player, jayRoot, extraExclude) -- WOR-40 LOS
	if player:GetAttribute("RacEndingSafe") then return end -- RacEnding: safe during the finale
	if JaySafeZones.isJaySafe(player) then -- rbJAYSAFE backstop: basement / floor 2 / cookie room
		JaySafeZones.blocksHarm(player, nil, "killNow")
		return
	end
	if jayRoot and JaySafeZones.blocksHarm(player, jayRoot, "killNow", extraExclude) then return end -- WOR-40 LOS
	local s = ensure(player)
	s.Captured = true
	s.Bleeding = false
	if s.BleedThread then task.cancel(s.BleedThread) s.BleedThread = nil end
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if hum then hum.Health = 0 end
end

Players.PlayerRemoving:Connect(function(p) state[p] = nil end)
Players.PlayerAdded:Connect(function(p)
	p.CharacterAdded:Connect(function()
		state[p] = nil
		ensure(p)
	end)
end)

return PlayerState
