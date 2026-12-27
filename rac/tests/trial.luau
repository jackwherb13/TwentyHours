--!strict
-- Isolate the actual server resolution callback from room construction. Drive its
-- delayed steps with a virtual clock so a leave, respawn or finale can interrupt it.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local rb = require("@lune/roblox")
local dir = "rac/src/ReplicatedStorage/JayModules/RacCigarRoom/"
local C = luau.load(fs.readFile(dir .. "Config.lua"), {
	environment = { Vector3 = rb.Vector3, Color3 = rb.Color3, Enum = rb.Enum },
})()
local source = fs.readFile(dir .. "init.server.lua"):gsub("\r\n", "\n")
local first = assert(source:find("local function resolve(player, i)", 1, true))
local last = assert(source:find("\nend\n", first, true))
local body = source:sub(first, last + 3) .. "\nreturn resolve"
local function noop() end
local function check(content, variation)
	local now, queue, awarded, open, reset = 0, {}, 0, false, false
	local gate, choice, destroyed, locked = false, "", false, true
	local players = {
		GetPlayers = function()
			return {}
		end,
	}
	local player = { Name = "Chooser", UserId = 7, Parent = players, Character = {} }
	local hum = { Health = 100 }
	local ending = false
	local env = {
		C = C,
		gen = 0,
		Players = players,
		slotContent = { content },
		slots = {},
		fakeModels = {},
		gatePrompt = {},
		log = noop,
		send = noop,
		setBar = noop,
		setPrompts = noop,
		playersInside = function()
			return {}
		end,
		setGate = function(value)
			gate = value
		end,
		setState = function(value)
			choice = value
		end,
		suppressPickup = function()
			open = true
		end,
		reset = function()
			reset = true
		end,
		alive = function()
			return true, {}, hum
		end,
		workspace = {
			SetAttribute = noop,
			GetAttribute = function()
				return ending
			end,
		},
		remotesFolder = { FindFirstChild = noop },
		realModel = {
			SetAttribute = function(_, key, value)
				if key == "RacTrialLocked" then
					locked = value
				end
			end,
			Destroy = function()
				destroyed = true
			end,
		},
		_G = {
			JayInventory = {
				GiveItem = function(p, id)
					assert(id == "JoeWirthCigar" and p == player)
					if variation == "full" then
						return false, "Hotbar full"
					end
					awarded += 1
					return true
				end,
			},
		},
		task = {
			delay = function(dt, fn)
				table.insert(queue, { now + dt, fn })
			end,
		},
	}
	function player:GetAttribute()
		return variation == "eliminated"
	end
	local resolve = luau.load(body, { environment = env })()
	resolve(player, 1)
	if variation == "left" then
		player.Parent = nil
	end
	if variation == "respawn" then
		player.Character = {}
	end
	ending = variation == "ending"
	while #queue > 0 do
		table.sort(queue, function(a, b)
			return a[1] < b[1]
		end)
		local event = table.remove(queue, 1)
		now = event[1]
		event[2]()
	end
	if content == "real" then
		assert(gate and choice == "won" and hum.Health == 100)
		if variation == "normal" then
			assert(awarded == 1 and destroyed and not open)
		else
			assert(awarded == 0 and not destroyed and open and not locked)
		end
	else
		assert(choice == "poorly" and awarded == 0 and reset and not gate)
		assert(hum.Health == (if variation == "normal" then 0 else 100))
	end
end
assert(#C.Fakes == 4)
for _, fake in C.Fakes do
	check(fake.key, "normal")
end
for _, v in { "respawn", "ending", "left" } do
	check(C.Fakes[1].key, v)
end
for _, v in { "normal", "full", "left", "eliminated" } do
	check("real", v)
end
print("PASS: all five choices, timed rewards, full hands, leave, elimination, respawn and finale interruption")
