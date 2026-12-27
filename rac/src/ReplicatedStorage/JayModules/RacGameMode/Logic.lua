-- ModuleScript: ReplicatedStorage/JayModules/RacGameMode/Logic
-- Pure game-mode & 2-player duos state machine (zero Roblox API calls; testable with lune).

local Logic = {}

Logic.MAX_PLAYERS = 2
Logic.MODES = {
	Survival = "Survival",
	Hardcore = "Hardcore",
}
Logic.DEFAULT_MODE = "Survival"
Logic.BIOS_FALLBACK_SECONDS = 160
Logic.KICK_MESSAGE = "This server is full (max 2 players for Duos). Join another server or start your own!"

function Logic.isValidMode(mode)
	return mode == Logic.MODES.Survival or mode == Logic.MODES.Hardcore
end

function Logic.newState()
	return {
		hostUserId = nil,
		players = {}, -- ordered array of { userId = number, name = string }
		selectedMode = Logic.DEFAULT_MODE,
		startPressed = false,
		gameStarted = false,
		deaths = {}, -- [userId] = number (kept after a player leaves, so team totals stay complete)
		eliminated = {}, -- [userId] = boolean
		gameOver = false,
		roundDuo = false, -- GM-10: duo snapshot taken at Play (set true if a 2nd player joins mid-round)
		seen = {}, -- [userId] = true once this userId has joined this server
	}
end

local function findPlayerIndex(state, userId)
	for i, p in ipairs(state.players) do
		if p.userId == userId then
			return i
		end
	end
	return nil
end

function Logic.getPlayerCount(state)
	return #state.players
end

function Logic.canJoin(state, userId)
	if findPlayerIndex(state, userId) ~= nil then
		return true, nil
	end
	if #state.players >= Logic.MAX_PLAYERS then
		return false, Logic.KICK_MESSAGE
	end
	return true, nil
end

function Logic.addPlayer(state, userId, name)
	local allowed, kickReason = Logic.canJoin(state, userId)
	if not allowed then
		return {
			allowed = false,
			kickReason = kickReason,
			isHost = false,
			hostChanged = false,
			midJoin = state.startPressed or state.gameStarted,
			mode = state.selectedMode,
			playerCount = #state.players,
		}
	end

	if findPlayerIndex(state, userId) == nil then
		table.insert(state.players, { userId = userId, name = name or tostring(userId) })
	end
	if state.deaths[userId] == nil then
		state.deaths[userId] = 0
	end
	if state.eliminated[userId] == nil then
		state.eliminated[userId] = false
	end
	state.seen[userId] = true

	-- GM-10: a partner who joins mid-round makes the round a duo
	if (state.startPressed or state.gameStarted) and #state.players >= 2 then
		state.roundDuo = true
	end

	local hostChanged = false
	if state.hostUserId == nil then
		state.hostUserId = userId
		hostChanged = true
	end

	return {
		allowed = true,
		kickReason = nil,
		isHost = (state.hostUserId == userId),
		hostChanged = hostChanged,
		midJoin = state.startPressed or state.gameStarted,
		mode = state.selectedMode,
		playerCount = #state.players,
	}
end

function Logic.getSpectateTarget(state, userId)
	for _, p in ipairs(state.players) do
		if p.userId ~= userId and not state.eliminated[p.userId] then
			return p.userId, p.name
		end
	end
	return nil, nil
end

function Logic.countAlive(state)
	local alive = 0
	for _, p in ipairs(state.players) do
		if not state.eliminated[p.userId] then
			alive += 1
		end
	end
	return alive
end

function Logic.removePlayer(state, userId)
	local idx = findPlayerIndex(state, userId)
	if idx ~= nil then
		table.remove(state.players, idx)
	end

	local wasHost = (state.hostUserId == userId)
	local newHostUserId = state.hostUserId
	if wasHost then
		if #state.players > 0 then
			state.hostUserId = state.players[1].userId
		else
			state.hostUserId = nil
		end
		newHostUserId = state.hostUserId
	end

	local hardcoreGameOver = false
	if state.selectedMode == Logic.MODES.Hardcore
		and (state.startPressed or state.gameStarted)
		and not state.gameOver
		and #state.players > 0
		and Logic.countAlive(state) == 0
	then
		state.gameOver = true
		hardcoreGameOver = true
	end

	return {
		wasHost = wasHost,
		newHostUserId = newHostUserId,
		playerCount = #state.players,
		hardcoreGameOver = hardcoreGameOver,
	}
end

function Logic.selectMode(state, userId, mode)
	if state.startPressed or state.gameStarted then
		return false, "already_started"
	end
	if state.hostUserId ~= userId then
		return false, "not_host"
	end
	if not Logic.isValidMode(mode) then
		return false, "invalid_mode"
	end
	state.selectedMode = mode
	return true, nil
end

function Logic.pressPlay(state, userId)
	if state.startPressed or state.gameStarted then
		return false, "already_started"
	end
	if state.hostUserId ~= userId then
		return false, "not_host"
	end
	state.startPressed = true
	state.roundDuo = (#state.players >= 2) -- GM-10: snapshot at Play
	return true, {
		mode = state.selectedMode,
		isDuo = state.roundDuo,
		playerCount = #state.players,
	}
end

function Logic.recordDeath(state, userId)
	local prev = state.deaths[userId] or 0
	local nextCount = prev + 1
	state.deaths[userId] = nextCount

	if state.selectedMode ~= Logic.MODES.Hardcore then
		return {
			deaths = nextCount,
			mode = state.selectedMode,
			eliminated = false,
			spectateTargetUserId = nil,
			spectateTargetName = nil,
			gameOver = false,
		}
	end

	state.eliminated[userId] = true
	local targetId, targetName = Logic.getSpectateTarget(state, userId)
	local allDead = (Logic.countAlive(state) == 0)
	if allDead then
		state.gameOver = true
	end

	return {
		deaths = nextCount,
		mode = Logic.MODES.Hardcore,
		eliminated = true,
		spectateTargetUserId = if allDead then nil else targetId,
		spectateTargetName = if allDead then nil else targetName,
		gameOver = allDead,
	}
end

-- GM-1: only the host may restart after a Hardcore game over
function Logic.canRestart(state, userId)
	if not state.gameOver then
		return false, "not_game_over"
	end
	if state.hostUserId ~= userId then
		return false, "not_host"
	end
	return true, nil
end

-- A Hardcore spectator gets a new character on the plaza. It belongs to the finale.
function Logic.shouldRemoveCharacter(state, userId, ending)
	return not ending and state.selectedMode == Logic.MODES.Hardcore and state.eliminated[userId] == true
end

-- GM-7: deaths only count once the boom set RacGameStarted
function Logic.shouldCountDeath(state, ending)
	return state.gameStarted == true and not ending
end

-- GM-10: duo = the round's snapshot once Play was pressed; before that, the current lobby count
function Logic.isDuo(state)
	if state.startPressed or state.gameStarted then
		return state.roundDuo == true
	end
	return #state.players >= 2
end

-- GM-10: team deaths include players who left
function Logic.teamDeaths(state)
	local total = 0
	for _, n in pairs(state.deaths) do
		total += n
	end
	return total
end

-- GM-11: a player who joined after the shared RacIntroBiosDone (set by the first client to finish)
-- shows the menu only once their own bios finish (ownBiosDone), unless the fallback fired.
function Logic.needsOwnBios(joinedAfterSharedBios, ownBiosDone, fallbackFired)
	return joinedAfterSharedBios == true and ownBiosDone ~= true and fallbackFired ~= true
end

function Logic.shouldShowMenu(state, isIntroPresent, biosDone, elapsedSinceJoin)
	if state.gameStarted or state.startPressed then
		return { show = false, reason = "already_started", warnMissingBios = false }
	end
	if biosDone then
		return { show = true, reason = "bios_done", warnMissingBios = false }
	end
	if not isIntroPresent then
		return { show = true, reason = "intro_missing", warnMissingBios = true }
	end
	if (elapsedSinceJoin or 0) >= Logic.BIOS_FALLBACK_SECONDS then
		return { show = true, reason = "bios_timeout", warnMissingBios = true }
	end
	return { show = false, reason = "waiting_bios", warnMissingBios = false }
end

function Logic.resetRound(state)
	state.startPressed = false
	state.gameStarted = false
	state.gameOver = false
	for _, p in ipairs(state.players) do
		state.deaths[p.userId] = 0
		state.eliminated[p.userId] = false
	end
	return state
end

function Logic.formatLobbyText(playerCount)
	return string.format("Players %d/%d", math.max(0, playerCount or 0), Logic.MAX_PLAYERS)
end

function Logic.formatDeathSummary(mode, isDuo, localDeaths, totalDeaths)
	local mine = localDeaths or 0
	local total = totalDeaths or mine
	if mode == Logic.MODES.Hardcore then
		if isDuo then
			return "Hardcore Duos  •  Escaped on 1 Life!"
		end
		return "Hardcore Mode  •  Escaped on 1 Life!"
	end
	if isDuo then
		return string.format("Survival Duos  •  Your Deaths: %d  •  Team Deaths: %d", mine, total)
	end
	if mine == 0 then
		return "Survival Mode  •  0 Deaths (Flawless!)"
	elseif mine == 1 then
		return "Survival Mode  •  1 Death"
	end
	return string.format("Survival Mode  •  %d Deaths", mine)
end

function Logic.snapshot(state)
	local playersCopy = {}
	for _, p in ipairs(state.players) do
		table.insert(playersCopy, {
			userId = p.userId,
			name = p.name,
			deaths = state.deaths[p.userId] or 0,
			eliminated = state.eliminated[p.userId] == true,
		})
	end
	return {
		teamDeaths = Logic.teamDeaths(state),
		hostUserId = state.hostUserId,
		selectedMode = state.selectedMode,
		startPressed = state.startPressed,
		gameStarted = state.gameStarted,
		gameOver = state.gameOver,
		isDuo = Logic.isDuo(state),
		playerCount = #state.players,
		players = playersCopy,
	}
end

return Logic
