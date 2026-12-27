-- Script (RunContext = Server): ReplicatedStorage/JayModules/RacGameMode/init.server.lua
-- Manages Survival / Hardcore game modes, 2-player Duos lobby/host, death tracking,
-- Hardcore 1-life elimination + spectate + Game Over + Restart, and the worker 2 intro handshake.
-- NEVER sets RacGameStarted (worker 2's RacIntro sets it at the blackout boom).
-- Log tags: RACMODE|... and RACDUO|...

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TeleportService = game:GetService("TeleportService")

if not RunService:IsServer() then return end

local Logic = require(script:WaitForChild("Logic"))
local state = Logic.newState()
local restarting = false
local resettingRound = false -- always false now: the Studio in-place reset was removed (restart kicks in Studio)

-- RacRoundReset attribute + this BindableEvent are kept DEFINED for compatibility but are NEVER fired:
-- Hardcore restart no longer resets in place (Studio kicks; live game teleports to a fresh reserved server).
local roundResetBindable = script:FindFirstChild("RoundReset")
if not roundResetBindable then
	roundResetBindable = Instance.new("BindableEvent")
	roundResetBindable.Name = "RoundReset"
	roundResetBindable.Parent = script
end

local function logMode(fmt, ...)
	print("RACMODE|" .. string.format(fmt, ...))
end

local function logDuo(fmt, ...)
	print("RACDUO|" .. string.format(fmt, ...))
end

---------------------------------------------------------------- remotes
local oldFolder = ReplicatedStorage:FindFirstChild("RacGameModeRemotes")
if oldFolder then oldFolder:Destroy() end

local remotes = Instance.new("Folder")
remotes.Name = "RacGameModeRemotes"

local selectModeEv = Instance.new("RemoteEvent")
selectModeEv.Name = "SelectMode"
selectModeEv.Parent = remotes

local pressPlayEv = Instance.new("RemoteEvent")
pressPlayEv.Name = "PressPlay"
pressPlayEv.Parent = remotes

local restartEv = Instance.new("RemoteEvent")
restartEv.Name = "RequestRestart"
restartEv.Parent = remotes

local stateSyncEv = Instance.new("RemoteEvent")
stateSyncEv.Name = "StateSync"
stateSyncEv.Parent = remotes

local notifyEv = Instance.new("RemoteEvent")
notifyEv.Name = "EventNotify"
notifyEv.Parent = remotes

remotes.Parent = ReplicatedStorage

---------------------------------------------------------------- initial attributes
-- Do NOT touch RacGameStarted here; RacIntro owns it.
ReplicatedStorage:SetAttribute("RacMode", state.selectedMode)
ReplicatedStorage:SetAttribute("RacDuo", false)
ReplicatedStorage:SetAttribute("RacStartPressed", false)
ReplicatedStorage:SetAttribute("RacHostUserId", 0)
ReplicatedStorage:SetAttribute("RacPlayerCount", 0)
ReplicatedStorage:SetAttribute("RacHardcoreGameOver", false)
ReplicatedStorage:SetAttribute("RacLoadReady", false) -- loading1: start menu waits for this

if ReplicatedStorage:GetAttribute("RacGameStarted") == true then
	state.gameStarted = true
end

local function syncAttributes()
	ReplicatedStorage:SetAttribute("RacMode", state.selectedMode)
	ReplicatedStorage:SetAttribute("RacDuo", Logic.isDuo(state)) -- GM-10: round snapshot after Play
	ReplicatedStorage:SetAttribute("RacTeamDeaths", Logic.teamDeaths(state)) -- GM-10: includes players who left
	ReplicatedStorage:SetAttribute("RacHostUserId", state.hostUserId or 0)
	ReplicatedStorage:SetAttribute("RacPlayerCount", #state.players)
	ReplicatedStorage:SetAttribute("RacHardcoreGameOver", state.gameOver)
end

local function broadcastState()
	syncAttributes()
	stateSyncEv:FireAllClients(Logic.snapshot(state))
end

---------------------------------------------------------------- character / death hook
local function heldByCapture(player, char)
	return char:GetAttribute("JayCaptured") == true
		or char:GetAttribute("MonsterCaptured") == true
		or char:GetAttribute("DanCaptured") == true
		or player:GetAttribute("DanControlsLocked") == true
end

local function ending()
	return workspace:GetAttribute("RacEndingActive") == true or ReplicatedStorage:GetAttribute("RacEndingStarted") == true
end

local function removeEliminatedCharacter(player, char)
	local deadline = os.clock() + 15
	local warned = false
	while char.Parent and player.Parent and Logic.shouldRemoveCharacter(state, player.UserId, ending()) and not resettingRound do
		-- Only ever act on the player's CURRENT character; a stale one is left alone.
		if player.Character ~= char then return end
		local hum = char:FindFirstChildOfClass("Humanoid")
		local dead = hum ~= nil and hum.Health <= 0
		local held = heldByCapture(player, char)
		if not held and (dead or os.clock() >= deadline) then
			char:Destroy()
			logMode("eliminated_char_removed|player=%s|dead=%s", player.Name, tostring(dead))
			return
		end
		if os.clock() >= deadline and held and not warned then
			warned = true
			logMode("WARN|eliminated_char_still_held|player=%s|waiting_for_capture_clear", player.Name)
		end
		task.wait(0.5)
	end
end

local function hookCharacter(player, char)
	if not char then return end

	-- Hardcore guard: never allow an eliminated player to spawn back into play.
	-- Only remove it once it is dead AND no capture/carry holds it (JayCapture: character "JayCaptured";
	-- DanCarry: character "MonsterCaptured"/"DanCaptured", player "DanControlsLocked"). Otherwise re-check every
	-- 0.5 s, up to 15 s, then remove it -- but never while a capture/carry flag is still set.
	if Logic.shouldRemoveCharacter(state, player.UserId, ending()) and not resettingRound then
		task.spawn(removeEliminatedCharacter, player, char)
		return
	end

	local hum = char:WaitForChild("Humanoid", 15)
	if not hum or not hum:IsA("Humanoid") then return end

	local handled = false
	hum.Died:Connect(function()
		if handled then return end
		handled = true
		if not player.Parent then return end
		-- GM-7: ignore deaths before the boom (RacGameStarted)
		if not state.gameStarted and ReplicatedStorage:GetAttribute("RacGameStarted") == true then
			state.gameStarted = true
		end
		if not Logic.shouldCountDeath(state, ending()) then return end
		if resettingRound then return end
		if state.selectedMode == Logic.MODES.Hardcore and state.eliminated[player.UserId] then
			return
		end

		local d = Logic.recordDeath(state, player.UserId)
		player:SetAttribute("RacDeaths", d.deaths)
		player:SetAttribute("RacEliminated", d.eliminated)
		logMode("death|player=%s|userId=%d|mode=%s|deaths=%d|eliminated=%s",
			player.Name, player.UserId, d.mode, d.deaths, tostring(d.eliminated))

		if d.mode == Logic.MODES.Hardcore then
			if d.gameOver then
				logMode("gameover|mode=Hardcore|players=%d|lastDead=%s", #state.players, player.Name)
				if Logic.isDuo(state) then
					logDuo("both_dead|players=%d|lastDead=%s", #state.players, player.Name)
				end
				broadcastState()
				notifyEv:FireAllClients({
					kind = "GameOver",
					mode = Logic.MODES.Hardcore,
					isDuo = Logic.isDuo(state),
					lastDeadUserId = player.UserId, -- GM-2: clients tell the dead player from the survivor
					snapshot = Logic.snapshot(state),
				})
			else
				logDuo("spectate|dead=%s|targetUserId=%d|targetName=%s",
					player.Name, d.spectateTargetUserId or 0, tostring(d.spectateTargetName))
				broadcastState()
				notifyEv:FireClient(player, {
					kind = "Spectate",
					targetUserId = d.spectateTargetUserId,
					targetName = d.spectateTargetName,
				})
			end
		else
			broadcastState()
		end
	end)
end

---------------------------------------------------------------- player join / leave
local function onPlayerAdded(player)
	local res = Logic.addPlayer(state, player.UserId, player.Name)
	if not res.allowed then
		logDuo("kick|player=%s|userId=%d|count=%d|reason=server_full",
			player.Name, player.UserId, res.playerCount)
		player:Kick(res.kickReason)
		return
	end

	-- GM-7: a returning player keeps this round's death count / elimination; new players start clean
	player:SetAttribute("RacDeaths", state.deaths[player.UserId] or 0)
	player:SetAttribute("RacEliminated", state.eliminated[player.UserId] == true)

	logDuo("join|player=%s|userId=%d|count=%d|host=%s|midJoin=%s",
		player.Name, player.UserId, res.playerCount, tostring(res.isHost), tostring(res.midJoin))
	if res.hostChanged then
		logDuo("host|player=%s|userId=%d|reason=first_join", player.Name, player.UserId)
	end
	if res.midJoin then
		logMode("midjoin|player=%s|mode=%s|gameStarted=%s",
			player.Name, res.mode, tostring(state.gameStarted))
	end

	player.CharacterAdded:Connect(function(char)
		task.spawn(hookCharacter, player, char)
	end)
	if player.Character then
		task.spawn(hookCharacter, player, player.Character)
	elseif res.midJoin and state.selectedMode == Logic.MODES.Hardcore and not state.gameOver then
		-- CharacterAutoLoads is false during Hardcore; spawn the mid-joining duo partner once.
		-- GM-7: a partner who joins late (after the boom) spawns normally unless THEY were eliminated this round.
		task.spawn(function()
			task.wait(0.2)
			if player.Parent and not player.Character and not state.eliminated[player.UserId] and not state.gameOver then
				pcall(function() player:LoadCharacter() end)
				logDuo("late_join_spawn|player=%s|hardcore", player.Name)
			end
		end)
	end

	broadcastState()
end

local function onPlayerRemoving(player)
	local res = Logic.removePlayer(state, player.UserId)
	logDuo("leave|player=%s|userId=%d|remaining=%d|wasHost=%s|newHost=%s",
		player.Name, player.UserId, res.playerCount, tostring(res.wasHost), tostring(res.newHostUserId or "none"))
	if res.wasHost and res.newHostUserId then
		local newHost = Players:GetPlayerByUserId(res.newHostUserId)
		logDuo("host|player=%s|userId=%d|reason=host_left",
			newHost and newHost.Name or tostring(res.newHostUserId), res.newHostUserId)
	end
	if res.hardcoreGameOver then
		logMode("gameover|mode=Hardcore|reason=partner_left|remaining=%d", res.playerCount)
		broadcastState()
		notifyEv:FireAllClients({
			kind = "GameOver",
			mode = Logic.MODES.Hardcore,
			isDuo = Logic.isDuo(state),
			lastDeadUserId = nil, -- partner left: survivor sees game over
			snapshot = Logic.snapshot(state),
		})
	else
		broadcastState()
	end
end

Players.PlayerAdded:Connect(onPlayerAdded)
Players.PlayerRemoving:Connect(onPlayerRemoving)
for _, p in ipairs(Players:GetPlayers()) do
	task.spawn(onPlayerAdded, p)
end

---------------------------------------------------------------- remote handlers
selectModeEv.OnServerEvent:Connect(function(player, mode)
	if type(mode) ~= "string" then return end
	local ok, reason = Logic.selectMode(state, player.UserId, mode)
	if not ok then
		logMode("WARN|select_rejected|player=%s|mode=%s|reason=%s", player.Name, tostring(mode), tostring(reason))
		return
	end
	logMode("mode_picked|host=%s|mode=%s", player.Name, mode)
	broadcastState()
end)

pressPlayEv.OnServerEvent:Connect(function(player)
	local ok, info = Logic.pressPlay(state, player.UserId)
	if not ok then
		logMode("WARN|play_rejected|player=%s|reason=%s", player.Name, tostring(info))
		return
	end

	-- Exact worker 2 handshake: set RacMode and RacDuo FIRST, then RacStartPressed = true.
	-- NEVER set RacGameStarted here; RacIntro finishes its current shot, runs blackout, and sets RacGameStarted.
	ReplicatedStorage:SetAttribute("RacMode", info.mode)
	ReplicatedStorage:SetAttribute("RacDuo", info.isDuo)
	if info.mode == Logic.MODES.Hardcore then
		Players.CharacterAutoLoads = false
	else
		Players.CharacterAutoLoads = true
	end
	ReplicatedStorage:SetAttribute("RacStartPressed", true)

	logMode("play|host=%s|mode=%s|duo=%s|players=%d|charAutoLoads=%s",
		player.Name, info.mode, tostring(info.isDuo), info.playerCount, tostring(Players.CharacterAutoLoads))
	broadcastState()
end)

---------------------------------------------------------------- watch RacGameStarted
ReplicatedStorage:GetAttributeChangedSignal("RacGameStarted"):Connect(function()
	if ReplicatedStorage:GetAttribute("RacGameStarted") == true then
		state.gameStarted = true
		if not state.startPressed then
			logMode("WARN|gate_not_hooked|RacGameStarted_fired_before_play")
		else
			logMode("game_started|mode=%s|duo=%s|players=%d",
				state.selectedMode, tostring(#state.players >= 2), #state.players)
		end
		broadcastState()
	end
end)

---------------------------------------------------------------- Hardcore restart
local RESTART_FAILED_MSG = "Restart failed, please rejoin"

local function restartFailed(reason)
	restarting = false
	logMode("WARN|restart_failed|reason=%s", tostring(reason))
	notifyEv:FireAllClients({ kind = "RestartFailed", reason = RESTART_FAILED_MSG, message = RESTART_FAILED_MSG })
end

-- GM-5/GM-6: one reserved-server teleport carrying every player; retried once; never a public TeleportAsync.
local function reservedTeleport(players)
	local options = Instance.new("TeleportOptions")
	options.ShouldReserveServer = true
	return TeleportService:TeleportAsync(game.PlaceId, players, options)
end

-- GM-5: async teleport failures arrive here, not from the pcall
TeleportService.TeleportInitFailed:Connect(function(failedPlayer, result, errMsg)
	if not restarting then return end
	logMode("WARN|teleport_init_failed|player=%s|result=%s|err=%s",
		failedPlayer and failedPlayer.Name or "?", tostring(result), tostring(errMsg))
	restartFailed("TeleportInitFailed")
end)

restartEv.OnServerEvent:Connect(function(player)
	-- GM-1: only the host may restart
	local allowed, why = Logic.canRestart(state, player.UserId)
	if not allowed then
		logMode("WARN|restart_rejected|player=%s|reason=%s", player.Name, tostring(why))
		return
	end
	if restarting then return end
	restarting = true

	local isStudio = RunService:IsStudio()
	local activePlayers = Players:GetPlayers()
	logMode("restart|by=%s|isStudio=%s|players=%d", player.Name, tostring(isStudio), #activePlayers)
	notifyEv:FireAllClients({ kind = "Restarting", isStudio = isStudio })

	if isStudio then
		-- Studio: TeleportService cannot run here, and an in-place reset can't clear quest state owned by other
		-- scripts (exitUnlocked, Sam's turnedIn, taken pickups, golf safe, key room, cigar won). So end the
		-- session cleanly: kick everyone. Press Stop, then Play again to start a fresh session.
		logMode("restart|studio_kick|by=%s|players=%d", player.Name, #activePlayers)
		for _, p in ipairs(activePlayers) do
			p:Kick("Hardcore restart: press Stop, then Play again in Studio.")
		end
		return
	end

	-- Live game: teleport all players together to a fresh reserved server.
	local ok, err = pcall(reservedTeleport, activePlayers)
	if not ok then
		logMode("WARN|reserved_teleport_failed|attempt=1|err=%s|retrying", tostring(err))
		task.wait(1)
		activePlayers = Players:GetPlayers()
		local ok2, err2 = pcall(reservedTeleport, activePlayers)
		if not ok2 then
			restartFailed(err2)
		end
	end
end)

logMode("server_ready|defaultMode=%s|maxPlayers=%d", state.selectedMode, Logic.MAX_PLAYERS)

-- loading1: RacLoadReady = true once RacFloor1Ready (Workspace) is set and this server is ready,
-- or after a 20 s fallback, so the client's LOADING screen can never hang on the server side.
task.spawn(function()
	local t0 = os.clock()
	local reason = "timeout"
	while os.clock() - t0 < 20 do
		if workspace:GetAttribute("RacFloor1Ready") == true then
			reason = "ready"
			break
		end
		task.wait(0.2)
	end
	ReplicatedStorage:SetAttribute("RacLoadReady", true)
	logMode("load_ready|reason=%s|floor1Ready=%s|secs=%.1f", reason,
		tostring(workspace:GetAttribute("RacFloor1Ready") == true), os.clock() - t0)
end)
