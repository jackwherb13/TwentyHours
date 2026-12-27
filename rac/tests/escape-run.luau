--!strict
-- lune run rac/tests/escape-run.luau from repository root
-- Run real server scripts with synchronous stand-ins for engine objects and remotes.
local fs, luau = require("@lune/fs"), require("@lune/luau")
local Vector3 = require("@lune/roblox").Vector3
local modules = "rac/src/ReplicatedStorage/JayModules/"
local server = "rac/src/ServerScriptService/JayServer/"
local function run(path, env)
	return luau.load(fs.readFile(path), { debugName = path, environment = env or {} })()
end
local items = run(modules .. "Items.lua")
local logic = run(modules .. "RacRun.lua")
local mode = run(modules .. "RacGameMode/Logic.lua")
local invLogic = run(modules .. "RacInventory/Logic.lua")
for _, hardcore in { false, true } do
	local state = mode.newState()
	assert(mode.addPlayer(state, 1, "A").isHost)
	assert(mode.addPlayer(state, 2, "B").allowed and not mode.addPlayer(state, 3, "C").allowed)
	assert(not mode.pressPlay(state, 2) and not mode.shouldCountDeath(state))
	assert(mode.selectMode(state, 1, if hardcore then "Hardcore" else "Survival"))
	assert(mode.pressPlay(state, 1) and mode.isDuo(state))
	state.gameStarted = true
	assert(mode.shouldCountDeath(state) and not mode.pressPlay(state, 1))
	local first = mode.recordDeath(state, 1)
	assert(first.eliminated == hardcore and not first.gameOver)
	assert(mode.shouldRemoveCharacter(state, 1, false) == hardcore)
	assert(not mode.shouldRemoveCharacter(state, 1, true) and not mode.shouldCountDeath(state, true))
	if hardcore then
		assert(first.spectateTargetUserId == 2)
	end
	assert(mode.recordDeath(state, 2).gameOver == hardcore)
	assert(mode.canRestart(state, 1) == hardcore and not mode.canRestart(state, 2))
end
assert(logic.canSearch(3, 5, 3.5) and not logic.canSearch(3.5, 5, 3.5) and not logic.canSearch(1, 2, 3.5))
assert(logic.ambience(0, false, 70, false) == 1)
assert(logic.ambience(5, true, 70, false) < logic.ambience(4, false, 70, false))
assert(logic.ambience(4, false, 10, false) < logic.ambience(4, false, 70, false))
assert(logic.ambience(4, false, 70, true) < logic.ambience(4, false, 70, false))
assert(not logic.exchange({ "", "x" }, 2, "y", "z"))
local function signal()
	local listeners = {}
	return {
		Connect = function(_, fn)
			table.insert(listeners, fn)
		end,
		Fire = function(_, ...)
			for _, fn in listeners do
				fn(...)
			end
		end,
	}
end
local function object(class)
	local attrs, changes = {}, {}
	local o = { ClassName = class }
	function o:IsA(name)
		return name == self.ClassName
	end
	function o:FindFirstChild(key)
		return self[key]
	end
	function o:GetAttribute(key)
		return attrs[key]
	end
	function o:GetAttributeChangedSignal(key)
		changes[key] = changes[key] or signal()
		return changes[key]
	end
	function o:SetAttribute(key, value)
		if attrs[key] == value then
			return
		end
		attrs[key] = value
		if changes[key] then
			changes[key]:Fire()
		end
	end
	function o:GetChildren()
		return {}
	end
	function o:GetDescendants()
		return {}
	end
	function o:GetFullName()
		return class
	end
	return o
end
local function testEscape(duo)
	local players = { PlayerAdded = signal(), PlayerRemoving = signal(), list = {} }
	function players:GetPlayers()
		return self.list
	end
	local function join(id)
		local p = object("Player")
		p.JayInventory, p.Name, p.UserId, p.Parent = object("Folder"), "P" .. id, id, players
		p.Character, p.CharacterAdded = object("Model"), signal()
		p.Character.HumanoidRootPart = { Position = Vector3.new(id, 0, 0) }
		function p.Character:FindFirstChildOfClass()
			return { Health = 100 }
		end
		table.insert(players.list, p)
		players.PlayerAdded:Fire(p)
		return p
	end
	local a = join(1)
	local b = if duo then join(2) else a
	local world = object("Workspace")
	local sam = object("BasePart")
	local exit = object("BasePart")
	local talk, leave, selectSlot = signal(), signal(), signal()
	sam.SamPrompt = { Triggered = talk }
	world.SamGreenslade = sam
	world.GameAdditions = object("Folder")
	world.GameAdditions.ExitDoor = exit
	exit.Transparency = 1
	exit.ExitPrompt = object("ProximityPrompt")
	exit.ExitPrompt.Triggered, exit.ExitPrompt.MaxActivationDistance, exit.ExitPrompt.Parent = leave, 10, exit
	local ending = object("Folder")
	ending.StartEnding = object("BindableEvent")
	local ends = 0
	function ending.StartEnding:Fire()
		ends += 1
	end
	local rs = object("ReplicatedStorage")
	local mods = object("Folder")
	rs.JayModules, mods.RacEnding = mods, ending
	function rs:WaitForChild()
		return mods
	end
	function mods:WaitForChild(key)
		return if key == "RacInventory" then self else key
	end
	local tags = { AddTag = function() end, GetInstanceAddedSignal = signal }
	local pickups = {}
	function tags:GetTagged(key)
		return if key == "JayPickup" then pickups else {}
	end
	for _, id in { unpack(items.SamQuest) } do
		local pickup = object("BasePart")
		pickup:SetAttribute("ItemId", id)
		pickup.PickupPrompt = { Triggered = signal() }
		function pickup:Destroy()
			self.gone = true
		end
		table.insert(pickups, pickup)
	end
	local services = {
		Workspace = world,
		Players = players,
		ReplicatedStorage = rs,
		CollectionService = tags,
		ServerScriptService = object("Folder"),
	}
	local remote = { FireClient = function() end, FireAllClients = function() end }
	local jam = true
	local deps = {
		Items = items,
		ItemModels = {},
		RacRun = logic,
		Logic = invLogic,
		Remotes = {
			InventorySync = remote,
			SamStatus = remote,
			PickupNotify = remote,
			SelectSlot = { OnServerEvent = selectSlot },
		},
		RacExitDoor = function()
			if jam then
				error("simulated jam")
			end
			return 1, 2
		end,
	}
	local shared = {}
	local env = {
		game = {
			GetService = function(_, name)
				return services[name]
			end,
		},
		_G = shared,
		require = function(key)
			return assert(deps[key], key)
		end,
		script = { Parent = object("Folder") },
		print = function() end,
		warn = function() end,
	}
	run(server .. "Inventory.server.lua", env)
	run(server .. "SamNPC.server.lua", env)
	local inv = shared.JayInventory
	leave:Fire(a)
	assert(ends == 0 and not world:GetAttribute("RACExitUnlocked"))
	if duo then
		local hunt = run("rac/Config/HuntTarget.lua", env)
		assert(hunt.GetHuntPlayer(Vector3.zero) == a)
		a.Character:SetAttribute("JayCaptured", true)
		assert(hunt.GetHuntPlayer(Vector3.zero) == b)
		a.Character:SetAttribute("JayCaptured", nil)
		assert(hunt.GetHuntPlayer(Vector3.zero, function(p)
			return p ~= a
		end) == b)
	end
	selectSlot:Fire(a, 0 / 0)
	assert(a.JayInventory:GetAttribute("SelectedSlot") == 1)
	for i, pickup in pickups do
		local p = if i % 2 == 0 then b else a
		if i == 5 then
			assert(inv.GiveItem(p, "Volleyball"))
			selectSlot:Fire(p, 2)
		end
		pickup.PickupPrompt.Triggered:Fire(p)
		assert(pickup.gone and inv.HasItem(p, items.SamQuest[i]))
		talk:Fire(p)
		talk:Fire(p)
		assert(world:GetAttribute("SamDeliveries") == i)
		assert(b:GetAttribute("JayFinalQuest") == (i == 5))
	end
	assert(inv.HasItem(a, "Volleyball") and inv.HasItem(a, items.CigarRoomKey))
	assert(inv.RemoveItem(a, items.CigarRoomKey))
	world:SetAttribute("RacCigarGateOpen", true)
	assert(inv.GiveItem(a, items.FinalQuest))
	if duo then
		a:SetAttribute("RacEliminated", true)
		assert(world:GetAttribute("SamRecovery") and not inv.HasItem(a, items.FinalQuest))
		assert(inv.GiveItem(b, "Ball") and inv.GiveItem(b, "Jersey"))
		talk:Fire(b)
		assert(world:GetAttribute("SamRecovery"))
		assert(inv.RemoveItem(b, "Ball"))
		talk:Fire(b)
		assert(inv.HasItem(b, items.FinalQuest) and not world:GetAttribute("SamRecovery"))
	end
	talk:Fire(b)
	assert(inv.HasItem(b, items.RACKeycard) and world:GetAttribute("RacKeyIssued"))
	if duo then
		players.PlayerRemoving:Fire(b)
		table.remove(players.list)
		b = join(3)
		assert(b:GetAttribute("JayFinalQuest"))
		talk:Fire(b)
		assert(inv.HasItem(b, items.RACKeycard))
	end
	leave:Fire(b)
	assert(not world:GetAttribute("RACExitUnlocked") and not exit:GetAttribute("RACUnlocked") and ends == 0)
	jam = false
	leave:Fire(b)
	leave:Fire(b)
	assert(world:GetAttribute("RACExitUnlockedBy") == b.UserId and world:GetAttribute("RACExitUnlocked") and ends == 1)
end
testEscape(false)
testEscape(true)
print("PASS: lobby, modes, targeting, sound mix, solo/duo handoffs, recovery, exit retry, single finale dispatch")
