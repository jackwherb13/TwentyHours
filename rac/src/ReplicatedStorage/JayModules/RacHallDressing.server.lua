-- RacHallDressing: lightweight runtime timing for the static Workspace.RacHallDressing 3D ambient sounds.
-- All hallway geometry, posters, props and sound emitters live statically in Workspace/RacHallDressing.rbxmx.
-- Log tag: RACHALLDRESS|...

local RunService = game:GetService("RunService")
if not RunService:IsServer() then
	return
end

local root = workspace:WaitForChild("RacHallDressing", 30)
if not root then
	warn("RACHALLDRESS|MISSING|Workspace.RacHallDressing not found")
	return
end

local partCount = 0
for _, d in ipairs(root:GetDescendants()) do
	if d:IsA("BasePart") then
		partCount += 1
	end
end

local audioFolder = root:FindFirstChild("AmbientAudio")
local sounds = {}
if audioFolder then
	for _, d in ipairs(audioFolder:GetDescendants()) do
		if d:IsA("Sound") then
			table.insert(sounds, d)
		end
	end
end

local THUD_INTERVALS = {
	HallWestDistantThud = { min = 22, max = 48, baseSpeed = 0.72 },
	LynnHallDistantThud = { min = 28, max = 60, baseSpeed = 0.65 },
}

local rng = Random.new()
for _, s in ipairs(sounds) do
	local thud = THUD_INTERVALS[s.Name]
	if thud then
		task.spawn(function()
			task.wait(rng:NextNumber(8, 20))
			while s.Parent do
				s.PlaybackSpeed = thud.baseSpeed + rng:NextNumber(-0.06, 0.06)
				s:Play()
				task.wait(rng:NextNumber(thud.min, thud.max))
			end
		end)
	elseif s.Looped and not s.IsPlaying then
		s:Play()
	end
end

print(string.format("RACHALLDRESS|INIT|parts=%d|sounds=%d", partCount, #sounds))

-- Grid fix: the lobby/atrium ceiling-grid pieces (HallMatch.CeilingGrid *_Lobby_* / *_LobbyWest_*)
-- were removed from Workspace.RacHallDressing because no ceiling slab sits above them. Report what remains.
local gridTotal, gridLobbyLeft = 0, 0
for _, d in ipairs(root:GetDescendants()) do
	if d:IsA("BasePart") and d.Parent and d.Parent.Name == "CeilingGrid" then
		gridTotal += 1
		if string.find(d.Name, "_Lobby", 1, true) then
			gridLobbyLeft += 1
		end
	end
end
print(string.format("RACHALLGRID|culled=%d|kept=%d|lobbyLeft=%d|zone=lobby,atrium", 52, gridTotal, gridLobbyLeft))
