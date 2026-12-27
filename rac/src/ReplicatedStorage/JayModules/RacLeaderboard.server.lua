-- Script (RunContext = Server): top 10 finish times.
-- The clock starts when the first player moves after the blackout, and stops when the ending begins.
-- A duo finish is one entry with both names. The board is saved in a DataStore and also kept in
-- ReplicatedStorage so every client can show it.

local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

if ReplicatedStorage:GetAttribute("RacLeaderboardStarted") == true then
	return
end
ReplicatedStorage:SetAttribute("RacLeaderboardStarted", true)

-- Leaderboard reset (Dec 23, 2026): Gabe asked for the old times to be deleted.
-- Old store name, if it ever needs restoring: "RacSpeedrunTop10_v1" (key "top10", scope "global").
local STORE_NAME = "RacSpeedrunTop10_v2"
local KEY = "top10"
local MAX = 10

local folder = ReplicatedStorage:FindFirstChild("RacLeaderboard")
if not folder then
	folder = Instance.new("Folder")
	folder.Name = "RacLeaderboard"
	folder.Parent = ReplicatedStorage
end

local boardValue = folder:FindFirstChild("Board")
if not boardValue then
	boardValue = Instance.new("StringValue")
	boardValue.Name = "Board"
	boardValue.Parent = folder
end

local store
pcall(function()
	store = DataStoreService:GetDataStore(STORE_NAME)
end)

local board = {}

local function encode(list)
	local rows = {}
	for _, row in ipairs(list) do
		table.insert(rows, string.format("%.2f\t%s", row.time, row.names))
	end
	return table.concat(rows, "\n")
end

local function publish()
	boardValue.Value = encode(board)
end

local function loadBoard()
	if not store then
		return
	end
	local ok, data = pcall(function()
		return store:GetAsync(KEY)
	end)
	if ok and type(data) == "table" then
		board = {}
		for _, row in ipairs(data) do
			if type(row) == "table" and type(row.time) == "number" and type(row.names) == "string" then
				table.insert(board, { time = row.time, names = row.names })
			end
		end
		table.sort(board, function(a, b)
			return a.time < b.time
		end)
		while #board > MAX do
			table.remove(board)
		end
	elseif not ok then
		warn("[RacLeaderboard] could not load saved times: " .. tostring(data))
	end
	publish()
end

local function saveBoard()
	publish()
	if RunService:IsStudio() then return end
	if not store then
		warn("[RacLeaderboard] DataStore unavailable; this board lasts only for this server")
		return
	end
	local snapshot = board
	local ok, err = pcall(function()
		store:UpdateAsync(KEY, function(old)
			local merged = {}
			if type(old) == "table" then
				for _, row in ipairs(old) do
					if type(row) == "table" and type(row.time) == "number" and type(row.names) == "string" then
						table.insert(merged, { time = row.time, names = row.names })
					end
				end
			end
			for _, row in ipairs(snapshot) do
				table.insert(merged, row)
			end
			table.sort(merged, function(a, b)
				return a.time < b.time
			end)
			-- Drop exact duplicate rows from the merge.
			local unique, seen = {}, {}
			for _, row in ipairs(merged) do
				local id = string.format("%.2f|%s", row.time, row.names)
				if not seen[id] then
					seen[id] = true
					table.insert(unique, row)
				end
			end
			while #unique > MAX do
				table.remove(unique)
			end
			return unique
		end)
	end)
	if not ok then
		warn("[RacLeaderboard] could not save times: " .. tostring(err))
	else
		loadBoard()
	end
end

-- BEGIN one-time wipe of the OLD leaderboard store (safe to delete this whole block later).
-- The old board was a standard DataStore holding the whole top 10 in one key ("top10"),
-- not an OrderedDataStore, so there is no GetSortedAsync to page through. This removes that
-- key, then checks the store for any other keys with ListKeysAsync when the engine has it.
-- Only the old leaderboard store is opened here. Set the flag to false to turn the wipe off.
local WIPE_OLD_LEADERBOARD = true
local OLD_STORE_NAME = "RacSpeedrunTop10_v1"

local function waitForBudget(requestType)
	for _ = 1, 30 do
		local ok, budget = pcall(function()
			return DataStoreService:GetRequestBudgetForRequestType(requestType)
		end)
		if not ok or budget > 0 then
			return
		end
		task.wait(2)
	end
end

local function wipeOldLeaderboard()
	if RunService:IsStudio() or not WIPE_OLD_LEADERBOARD then
		return
	end
	if ReplicatedStorage:GetAttribute("RacLeaderboardOldWipeStarted") == true then
		return
	end
	ReplicatedStorage:SetAttribute("RacLeaderboardOldWipeStarted", true)
	local removed = 0
	local ok, err = pcall(function()
		local oldStore = DataStoreService:GetDataStore(OLD_STORE_NAME)
		waitForBudget(Enum.DataStoreRequestType.GetAsync)
		local had = oldStore:GetAsync(KEY)
		if had ~= nil then
			waitForBudget(Enum.DataStoreRequestType.SetIncrementAsync)
			oldStore:RemoveAsync(KEY)
			removed += 1
		end
		-- Stop once the old key is gone; only sweep further if other keys exist.
		if type(oldStore.ListKeysAsync) == "function" then
			waitForBudget(Enum.DataStoreRequestType.GetAsync)
			local pages = oldStore:ListKeysAsync()
			for _ = 1, 50 do
				local keys = pages:GetCurrentPage()
				if #keys == 0 then
					break
				end
				for _, info in ipairs(keys) do
					local keyName = type(info) == "table" and info.KeyName or tostring(info)
					waitForBudget(Enum.DataStoreRequestType.SetIncrementAsync)
					oldStore:RemoveAsync(keyName)
					removed += 1
					task.wait(0.2)
				end
				if pages.IsFinished then
					break
				end
				waitForBudget(Enum.DataStoreRequestType.GetAsync)
				pages:AdvanceToNextPageAsync()
			end
		end
	end)
	if ok then
		print(("LEADERBOARD|wipeOld|store=%s|removed=%d"):format(OLD_STORE_NAME, removed))
	else
		warn(("LEADERBOARD|wipeOld|store=%s|removed=%d|error=%s"):format(OLD_STORE_NAME, removed, tostring(err)))
	end
end
-- END one-time wipe of the OLD leaderboard store.

local function finishNames()
	local names = {}
	for _, player in ipairs(Players:GetPlayers()) do
		table.insert(names, player.DisplayName)
	end
	table.sort(names)
	if #names == 0 then
		return "Unknown"
	end
	return table.concat(names, " & ")
end

local runStart = nil
local armed = false
local lastPos = {}
local submitted = false

local function gameLive()
	return ReplicatedStorage:GetAttribute("RacGameStarted") == true
end

RunService.Heartbeat:Connect(function()
	if runStart or not gameLive() or Workspace:GetAttribute("RacEndingActive") == true then
		return
	end
	for _, player in ipairs(Players:GetPlayers()) do
		local char = player.Character
		local hrp = char and char:FindFirstChild("HumanoidRootPart")
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		if hrp and hum and hum.Health > 0 then
			local prev = lastPos[player]
			if not armed or not prev then
				lastPos[player] = hrp.Position
			else
				local moved = (hrp.Position - prev).Magnitude > 0.35 or hum.MoveDirection.Magnitude > 0.15
				if moved then
					runStart = Workspace:GetServerTimeNow()
					ReplicatedStorage:SetAttribute("RacRunStartedAt", runStart)
					print(("[RacLeaderboard] clock started at %.2f"):format(runStart))
					return
				end
				lastPos[player] = hrp.Position
			end
		end
	end
	armed = true
end)

local function submit()
	if submitted or not runStart then
		return
	end
	if Workspace:GetAttribute("RacEndingActive") ~= true and ReplicatedStorage:GetAttribute("RacEndingStarted") ~= true then
		return
	end
	submitted = true
	local elapsed = Workspace:GetServerTimeNow() - runStart
	if elapsed < 1 or elapsed > 60 * 60 * 6 then
		return
	end
	local names = finishNames()
	table.insert(board, { time = elapsed, names = names })
	table.sort(board, function(a, b)
		return a.time < b.time
	end)
	while #board > MAX do
		table.remove(board)
	end
	publish()
	ReplicatedStorage:SetAttribute("RacRunFinishedAt", Workspace:GetServerTimeNow())
	ReplicatedStorage:SetAttribute("RacRunFinishTime", elapsed)
	ReplicatedStorage:SetAttribute("RacRunFinishNames", names)
	print(("[RacLeaderboard] finish %.2f | %s"):format(elapsed, names))
	task.spawn(saveBoard)
end

Workspace:GetAttributeChangedSignal("RacEndingActive"):Connect(submit)
ReplicatedStorage:GetAttributeChangedSignal("RacEndingStarted"):Connect(submit)

local MEDALS = {
	Color3.fromRGB(212, 175, 55),
	Color3.fromRGB(192, 196, 202),
	Color3.fromRGB(176, 112, 64),
}

local function formatTime(t)
	local m = math.floor(t / 60)
	local s = t - m * 60
	return string.format("%d:%05.2f", m, s)
end

local function paintBoard(boardPart)
	local gui = boardPart:FindFirstChild("BoardGui")
	if not gui then
		gui = Instance.new("SurfaceGui")
		gui.Name = "BoardGui"
		gui.Face = Enum.NormalId.Front
		gui.LightInfluence = 1
		gui.Brightness = 1
		gui.AlwaysOnTop = false
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = 40
		gui.Parent = boardPart
	end
	gui:ClearAllChildren()
	local title = Instance.new("TextLabel")
	title.BackgroundTransparency = 1
	title.Position = UDim2.fromOffset(16, 10)
	title.Size = UDim2.new(1, -32, 0, 42)
	title.Font = Enum.Font.GothamBlack
	title.TextScaled = true
	title.TextColor3 = Color3.fromRGB(236, 232, 220)
	title.Text = "FINISH TIMES"
	title.Parent = gui
	if #board == 0 then
		local empty = Instance.new("TextLabel")
		empty.BackgroundTransparency = 1
		empty.Position = UDim2.fromOffset(16, 70)
		empty.Size = UDim2.new(1, -32, 0, 36)
		empty.Font = Enum.Font.GothamBold
		empty.TextScaled = true
		empty.TextColor3 = Color3.fromRGB(200, 196, 186)
		empty.Text = "No finishes yet."
		empty.Parent = gui
		return
	end
	for i, row in ipairs(board) do
		local line = Instance.new("TextLabel")
		line.BackgroundTransparency = 1
		line.Position = UDim2.fromOffset(18, 54 + (i - 1) * 26)
		line.Size = UDim2.new(1, -36, 0, 24)
		line.Font = Enum.Font.GothamBold
		line.TextScaled = true
		line.TextXAlignment = Enum.TextXAlignment.Left
		line.TextColor3 = MEDALS[i] or Color3.fromRGB(220, 216, 206)
		line.Text = string.format("%d.  %s   %s", i, formatTime(row.time), row.names)
		line.Parent = gui
	end
end

local function ensureWorldBoard()
	local model = Workspace:FindFirstChild("RacLeaderboardBoard")
	if model then
		model:Destroy()
	end
	model = Instance.new("Model")
	model.Name = "RacLeaderboardBoard"
	model.Parent = Workspace
	local boardPart = Instance.new("Part")
	boardPart.Name = "Board"
	boardPart.Anchored = true
	boardPart.CanCollide = true
	boardPart.CanQuery = true
	boardPart.Material = Enum.Material.SmoothPlastic
	boardPart.Color = Color3.fromRGB(18, 18, 20)
	boardPart.Size = Vector3.new(10, 8.2, 0.3)
	-- Outside the RAC front doors, on the plaza side, facing the finish area.
	boardPart.CFrame = CFrame.lookAt(Vector3.new(156, 5.2, 62), Vector3.new(148, 5.2, 48))
	boardPart.Parent = model
	paintBoard(boardPart)
	return boardPart
end

local worldBoard = ensureWorldBoard()
boardValue:GetPropertyChangedSignal("Value"):Connect(function()
	if worldBoard and worldBoard.Parent then
		paintBoard(worldBoard)
	end
end)

loadBoard()
if worldBoard then
	paintBoard(worldBoard)
end
print(("LEADERBOARD|store=%s|reset=v2|entries=%d"):format(STORE_NAME, #board))
task.spawn(wipeOldLeaderboard)
print("[RacLeaderboard] ready")
