--!strict
-- Engine assertions for a managed test session. Do not launch Studio or run in a shared edit session.
local modules = game.ReplicatedStorage.JayModules
local rig, motion = require(modules.JayRig), require(modules.JayMotion)
local zones, npc = require(modules.JaySafeZones), require(modules.NpcMotion)
local openDoor = require(modules.RacExitDoor)
local test = Instance.new("Folder")
test.Name = "RacStudioSmoke"
test.Parent = workspace
local function make(class, name, parent)
	local child = Instance.new(class)
	child.Name = name
	child.Parent = parent
	return child
end
local function part(name, parent, pos)
	local p = make("Part", name, parent)
	p.Anchored = true
	p.Position = pos
	return p
end
local function check()
	local origin = Vector3.new(28, 500, 91)
	local jay = make("Model", "Jay", test)
	local root = part("HumanoidRootPart", jay, origin)
	jay.PrimaryPart = root
	make("Humanoid", "Humanoid", jay)
	local visual = rig.Build(jay)
	root.Anchored = true
	assert(rig.Build(jay) == visual and visual:FindFirstChild("RightHand"))
	local joints = 0
	for _, joint in visual:GetDescendants() do
		if joint:IsA("Motor6D") then
			assert(joint.Part0 and joint.Part1)
			joints += 1
		end
	end
	assert(joints >= 12)
	for step = 0, 120 do
		local t = step / 60
		local w = npc.doorWeight(5 - 5 * t, 0, 2, 1)
		local pose = motion.Pose("Run", t, t * 9)
		local hip = pose.LeftHip
		motion.Doorway(pose, w, true)
		assert(pose.LeftHip == hip and rig.HandCFrame(jay, "Run", t).Position.Magnitude < 600)
		for _, joint in visual:GetDescendants() do
			if joint:IsA("Motor6D") then
				joint.Transform = pose[joint.Name] or CFrame.identity
			end
		end
	end
	print("STUDIO_RIG_PASS", joints, "motors, 121 samples")
	local target = { Character = make("Model", "Target", test) }
	local hrp = part("HumanoidRootPart", target.Character, origin + Vector3.new(0, 0, -16))
	hrp.CanQuery = false
	hrp.CanCollide = false
	assert(zones.hasLineOfSight(jay, target), "clear sight")
	local wall = part("Occluder", test, origin + Vector3.new(0, 0, -8))
	wall.Size = Vector3.new(24, 20, 1)
	assert(not zones.hasLineOfSight(jay, target), "solid wall")
	wall.Material = Enum.Material.Glass
	assert(zones.hasLineOfSight(jay, target) and not zones.hasLineOfSight(jay, target, nil, true), "glass")
	print("STUDIO_SIGHT_PASS")
	for _, angle in { 0, 90 } do
		local world = make("Folder", "TestRoom", test)
		local col = make("Folder", "_Collision", make("Folder", "RAC_Tour", world))
		local slab = part("GlassWall", col, Vector3.new(143, 3, 54.5))
		slab.Size = if angle == 0 then Vector3.new(22, 6, 0.4) else Vector3.new(0.4, 6, 22)
		slab.CFrame *= CFrame.Angles(0, math.rad(angle), 0)
		local leaf = part("DoorLeaf", col, Vector3.new(143, 3, 54))
		leaf.Size = Vector3.new(2, 6, 0.25)
		local split, disabled = openDoor(world)
		assert(split == 1 and disabled == 1 and not slab.CanCollide and not leaf.CanCollide)
		assert(openDoor(world) == 0 and #col:GetChildren() == 4)
		local left, right = col.RACExitWallLeft, col.RACExitWallRight
		local function span(p)
			return if angle == 0 then p.Size.X else p.Size.Z
		end
		assert(math.abs(left.Position.X + span(left) / 2 - 142.08) < 0.01)
		assert(math.abs(right.Position.X - span(right) / 2 - 144.32) < 0.01)
		world:Destroy()
	end
	print("STUDIO_EXIT_PASS")
	local tour = workspace:FindFirstChild("RAC_Tour")
	if tour and tour:FindFirstChild("_Collision") then
		local copy = make("Folder", "MapSample", test)
		local collision = tour._Collision:Clone()
		collision.Parent = make("Folder", "RAC_Tour", copy)
		local split, leaves = openDoor(copy)
		print("ARCHIVE_EXIT_SAMPLE", #collision:GetChildren(), split, leaves)
	end
end
local ok, err = xpcall(check, debug.traceback)
test:Destroy()
assert(ok, err)
print("RAC_STUDIO_SMOKE_PASS")
