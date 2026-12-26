-- RacPartCensus: read-only part census logger (server).
-- After ReplicatedStorage attribute RacGameStarted becomes true, waits 15 s, then counts BaseParts once.
-- Strictly read-only: no edits, reparenting, Destroy or property writes.
-- NPC names from src: Dan = Workspace model named by Config.Workspace.DanModel (default "Dan";
-- 20-hours-dan/Config/Config.lua, DanAppearance/DanGround/DanAnimator). Jay = workspace:FindFirstChild("Jay")
-- (ServerScriptService/JayServer/AI.server.lua). Dropped items = Workspace.RacDroppedItems (RacItemDrop.server.lua).
-- Log tag: RACCENSUS|...

-- Off: the census walked every part after the game started and hitched play. Nothing in the game reads it.
if true then
	return
end

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
if not RunService:IsServer() then
	return
end
local PREFIX = "RACCENSUS|"
local YIELD_EVERY = 3000
local FOLDER_MIN = 50

-- Dan model name (same lookup the Dan scripts use)
local danName = "Dan"
pcall(function()
	local cfgModule = ReplicatedStorage:FindFirstChild("20HoursDan")
	cfgModule = cfgModule and cfgModule:FindFirstChild("Config")
	if cfgModule and cfgModule:IsA("ModuleScript") then
		local cfg = require(cfgModule)
		if type(cfg) == "table" and type(cfg.Workspace) == "table" and type(cfg.Workspace.DanModel) == "string" then
			danName = cfg.Workspace.DanModel
		end
	end
end)
if danName == "Jay" then
	danName = "Dan"
end
local JAY_NAME = "Jay"
local DROPPED_FOLDER = "RacDroppedItems"

-- wait for RacGameStarted == true (handles it already being true)
while ReplicatedStorage:GetAttribute("RacGameStarted") ~= true do
	task.wait(0.5)
end
task.wait(15)

local playerChars = {}
for _, plr in ipairs(Players:GetPlayers()) do
	if plr.Character then
		playerChars[plr.Character] = true
	end
end

local total = 0
local dropped, dan, jay, players = 0, 0, 0, 0
local otherChars = 0
local folderCounts = {}
local folderOrder = {}

local function topChild(inst)
	local cur = inst
	while cur and cur.Parent ~= workspace do
		cur = cur.Parent
	end
	return cur
end

local descendants = workspace:GetDescendants()
for i, d in ipairs(descendants) do
	if i % YIELD_EVERY == 0 then
		task.wait()
	end
	if d:IsA("BasePart") then
		local top = topChild(d)
		local excluded = false
		if top and top.Name == DROPPED_FOLDER then
			dropped += 1
			excluded = true
		else
			-- character model: nearest Model ancestor with a Humanoid
			local m = d:FindFirstAncestorOfClass("Model")
			local charModel = nil
			while m and m ~= workspace do
				if m:FindFirstChildOfClass("Humanoid") then
					charModel = m
					break
				end
				m = m:FindFirstAncestorOfClass("Model")
			end
			if charModel then
				excluded = true
				if playerChars[charModel] or Players:GetPlayerFromCharacter(charModel) then
					players += 1
				elseif charModel.Name == danName and charModel.Parent == workspace then
					dan += 1
				elseif charModel.Name == JAY_NAME and charModel.Parent == workspace then
					jay += 1
				else
					otherChars += 1
				end
			end
		end
		if not excluded then
			total += 1
			if top then
				if folderCounts[top] == nil then
					folderCounts[top] = 0
					table.insert(folderOrder, top)
				end
				folderCounts[top] += 1
			end
		end
	end
end

print(PREFIX .. "total=" .. total)
for _, top in ipairs(folderOrder) do
	if folderCounts[top] >= FOLDER_MIN then
		print(PREFIX .. "folder=" .. top.Name .. "|parts=" .. folderCounts[top])
	end
end
print(PREFIX .. "excluded|droppeditems=" .. dropped .. "|dan=" .. dan .. "|jay=" .. jay .. "|players=" .. players)
local ssParts = 0
local ssd = game:GetService("ServerStorage"):GetDescendants()
for i, d in ipairs(ssd) do
	if i % YIELD_EVERY == 0 then
		task.wait()
	end
	if d:IsA("BasePart") then
		ssParts += 1
	end
end
print("RACCENSUS|serverstorage=" .. ssParts)
if otherChars > 0 then
	print("RACCENSUS|excluded|othercharacters=" .. otherChars)
end

