--!strict
-- Run with lune run rac/tests/npc-motion.luau from the repository root.
local fs = require("@lune/fs")
local luau = require("@lune/luau")
local serde = require("@lune/serde")
local roblox = require("@lune/roblox")
local root = "rac/src/ReplicatedStorage/JayModules/"
local function module(path)
	return luau.load(fs.readFile(path), { environment = { CFrame = roblox.CFrame } })()
end
local mathRig = module(root .. "NpcMotion.lua")
local jay = module(root .. "JayMotion.lua")
local function compileFolder(path)
	local n = 0
	for _, f in fs.readDir(path) do
		local p = path .. "/" .. f
		if fs.isDir(p) then
			n += compileFolder(p)
		elseif f:match("%.lua$") then
			local ok, err = pcall(luau.compile, fs.readFile(p))
			assert(ok, p .. ": " .. tostring(err))
			n += 1
		end
	end
	return n
end
print("Compiled scripts", compileFolder("rac"))
local tree = serde.decode("json", fs.readFile("rac/default.project.json")).tree
local server = tree.ServerScriptService
assert(server["20HoursDan"].DanAI and not server["20HoursDan"].InternSystem)
assert(not server.JayServer.InternAnimator and not server.JayServer.InternAppearance)
local bios = module(root .. "RacMonsterBios.lua")
assert(not bios.ByShot["Multi-Use Room"])
for _, entry in bios.Bios do
	assert(entry.id ~= "Interns")
end
assert(not fs.readFile("rac/Server/Appearance.server.lua"):find("InternTemplate"))
local door = fs.readFile(root .. "RacJayGymExit/init.server.lua")
assert(not door:find("humanoid%.WalkSpeed%s*=") and not door:find("%.C0%s*="))
assert(mathRig.doorWeight(3, 0, 2, 0) == 0 and mathRig.doorWeight(0, 3, 2, 1) == 0)
assert(mathRig.doorWeight(0, 0, 2, 0) == 1)
local prev = 0
for i = 50, 0, -1 do
	local w = mathRig.doorWeight(i / 10, 0, 2, 1)
	assert(w >= prev and w <= 1)
	prev = w
end
for _, state in { "Idle", "Walk", "Run" } do
	local p = jay.Pose(state, 0.2, 1)
	local hip, rootCF, waist = p.LeftHip, p.Root, p.Waist
	local shoulder = p.LeftShoulder
	jay.Threat(p, 0)
	assert(p.LeftShoulder == shoulder)
	jay.Threat(p, 0.6)
	assert(p.LeftShoulder ~= shoulder and p.LeftHip == hip and p.Root == rootCF)
	jay.Doorway(p, 1, state == "Run")
	assert(p.LeftHip == hip and p.Root == rootCF and p.Waist ~= waist)
end
assert(mathRig.gait(17, "Walk", false) == "Walk")
assert(mathRig.gait(23, "Walk", true) == "Run")
assert(mathRig.gait(0, "Run", true) == "Idle")
assert(mathRig.gait(0.8, "Idle", false) == "Idle" and mathRig.gait(0.8, "Walk", false) == "Walk")
for _, fps in { 30, 60, 144 } do
	local phase = 0
	for _ = 1, fps do
		phase = mathRig.advance(phase, 17, 1 / fps, false)
	end
	assert(math.abs(phase - 8 % (2 * math.pi)) < 1e-5)
end
print("PASS: roster, intro, doorway clearance, lower-body pose, gait and cadence")
