--!strict
-- Exercise the actual client binder when Jay streams in after the script starts.
local fs, luau, rb = require("@lune/fs"), require("@lune/luau"), require("@lune/roblox")
local deps = { Config = { Tags = { Jay = "JayMonster" } } }
for _, name in { "NpcMotion", "JayMotion" } do
	deps[name] = luau.load(
		fs.readFile("rac/src/ReplicatedStorage/JayModules/" .. name .. ".lua"),
		{ environment = { CFrame = rb.CFrame } }
	)()
end
local motors, descendants = {}, {}
for _, name in { "Waist", "LeftHip", "RightHip", "LeftShoulder", "Neck", "Root" } do
	motors[name] = {
		Name = name,
		IsA = function(_, class)
			return class == "Motor6D"
		end,
	}
end
for _, motor in motors do
	table.insert(descendants, motor)
end
local visual = {
	Parent = true,
	GetDescendants = function()
		return descendants
	end,
}
local now, connected, tags = 0, 0, {}
local attrs = { JayLocomotion = "Run", DoorwayBlend = 1 }
local rig = {
	JayPolishedVisual = visual,
	GetAttribute = function(_, k)
		return attrs[k]
	end,
	IsDescendantOf = function()
		return true
	end,
	FindFirstChild = function(self, k)
		return self[k]
	end,
	HumanoidRootPart = { Position = rb.Vector3.zero, AssemblyLinearVelocity = rb.Vector3.new(20, 0, 0) },
}
local frame
local services = {
	CollectionService = {
		GetTagged = function(_, tag)
			assert(tag == "JayMonster")
			return tags
		end,
	},
	ReplicatedStorage = {
		WaitForChild = function()
			return {
				WaitForChild = function(_, k)
					return k
				end,
			}
		end,
	},
	RunService = {
		PreSimulation = {
			Connect = function(_, fn)
				frame = fn
				connected += 1
				return {
					Disconnect = function()
						connected -= 1
					end,
				}
			end,
		},
	},
}
local world = {
	FindFirstChild = function()
		return tags[1]
	end,
	GetServerTimeNow = function()
		return now
	end,
}
local main = luau.load(
	fs.readFile("rac/src/StarterPlayer/StarterPlayerScripts/JayAnimator.client.lua"),
	{
		environment = {
			game = {
				GetService = function(_, key)
					return services[key]
				end,
			},
			require = function(key)
				return deps[key]
			end,
			workspace = world,
			Vector3 = rb.Vector3,
			CFrame = rb.CFrame,
			task = { wait = coroutine.yield },
		},
	}
)
local worker = coroutine.create(main)
assert(coroutine.resume(worker))
assert(connected == 0)
tags[1] = rig
assert(coroutine.resume(worker))
assert(coroutine.resume(worker))
assert(connected == 1)
local last, changing = nil, 0
attrs.JayAction, attrs.JayActionStart, attrs.JayActionEnd = "Threat", 0, 1.2
for i = 1, 120 do
	now = i / 60
	rig.HumanoidRootPart.Position = rb.Vector3.new(now * 20, 0, 0)
	if i == 55 then
		attrs.DoorwayBlend = 0
	end
	frame(1 / 60)
	local hip = motors.LeftHip.Transform
	if hip ~= last then
		changing += 1
	end
	last = hip
end
assert(changing >= 115 and motors.Waist.Transform and motors.Neck.Transform)
visual.Parent = nil
frame(1 / 60)
assert(connected == 0)
print("PASS: late tag binding, single pose writer, moving threat, doorway blend, streaming cleanup")
