-- Script: ReplicatedStorage/JayModules/RacJersey (Server, RunContext Server)   -- jersey JacksonDartJersey
-- Jackson Dart Jersey: LEGENDARY pure collectible (Gabe, Dec 21 2026 9:06 PM PT: "The jersey just sits in your
-- inventory slot and does nothing."). This script only logs; it never changes slots, items or the map:
--   RACBOOST|JERSEY|pickup <player> slot=<n>   when the jersey enters one of the player's hotbar slots
--                                             (chest, or picking up a dropped jersey)
--   RACBOOST|JERSEY|drop <player> pos=<x,y,z>   when a dropped jersey (RacDropItem=JacksonDartJersey) appears
--   RACBOOST|JERSEY|use <player>               logged by RacBoostItems (toast only, item stays in the slot)
-- Read-only: watches player.JayInventory Slot1/Slot2 attributes and Workspace.RacDroppedItems children.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

if not RunService:IsServer() then
	return
end

local JERSEY = "JacksonDartJersey" -- jersey JacksonDartJersey

local function jerseySlots(f)
	local found = {}
	for _, name in ipairs({ "Slot1", "Slot2", "Slot3", "Slot4" }) do
		if f:GetAttribute(name) == JERSEY then
			table.insert(found, name)
		end
	end
	return found
end

local function watchInventory(player, f)
	local prev = {}
	for _, s in ipairs(jerseySlots(f)) do
		prev[s] = true
	end
	f.AttributeChanged:Connect(function(name)
		if not string.match(name, "^Slot%d+$") then
			return
		end
		local now = jerseySlots(f)
		local nowSet = {}
		for _, s in ipairs(now) do
			nowSet[s] = true
			if not prev[s] then
				print(string.format("RACBOOST|JERSEY|pickup %s slot=%s", player.Name, string.sub(s, 5)))
			end
		end
		prev = nowSet
	end)
end

local function hookPlayer(player)
	local f = player:FindFirstChild("JayInventory")
	if f then
		watchInventory(player, f)
		return
	end
	local conn
	conn = player.ChildAdded:Connect(function(c)
		if c.Name == "JayInventory" then
			conn:Disconnect()
			watchInventory(player, c)
		end
	end)
end

Players.PlayerAdded:Connect(hookPlayer)
for _, p in ipairs(Players:GetPlayers()) do
	hookPlayer(p)
end

local function onDropped(m)
	if m:GetAttribute("RacDropItem") ~= JERSEY then
		return
	end
	local by = m:GetAttribute("RacDroppedBy")
	local who = "?"
	if typeof(by) == "number" then
		local p = Players:GetPlayerByUserId(by)
		who = p and p.Name or tostring(by)
	end
	local pos = m:GetPivot().Position
	print(string.format("RACBOOST|JERSEY|drop %s pos=%.2f,%.2f,%.2f", who, pos.X, pos.Y, pos.Z))
end

task.spawn(function()
	local folder = workspace:WaitForChild("RacDroppedItems", 120)
	if not folder then
		return
	end
	folder.ChildAdded:Connect(function(m)
		-- RacItemDrop parents the model before it sets RacDroppedBy, so wait briefly for that attribute
		task.spawn(function()
			local deadline = os.clock() + 1
			while m.Parent and m:GetAttribute("RacDroppedBy") == nil and os.clock() < deadline do
				task.wait(0.05)
			end
			onDropped(m)
		end)
	end)
end)

print("RACBOOST|JERSEY|ready logger (collectible, no effect)")
