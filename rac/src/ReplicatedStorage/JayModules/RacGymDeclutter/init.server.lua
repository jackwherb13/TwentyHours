-- Script (RunContext = Server): ReplicatedStorage/JayModules/RacGymDeclutter
-- Gabe (via RAC builder, Dec 23 2026, 1:37 PM): in the golf safe / parkour gym, remove every box, crate or prop
-- that isn't part of the parkour. Only the volleyball net, the scorer's table and the parkour stay.
-- Runtime only: matching props are MOVED into ServerStorage.RacGymDeclutterHidden (never Destroyed), so they can be
-- put back. Nothing under Workspace.RacGolfSafe or Workspace.RacCrateMaze is ever touched.
-- Matching is by exact child name under Workspace.RacGymProps.VolleyballGym and Workspace.RacDetails.RACGym only.
-- Wall and ceiling fixtures (banners, wall pads, scoreboards, hoops, speakers, curtains, flags, EXIT signs) and the
-- court lines are deliberately NOT listed.
-- Logs: RACGYMDECLUTTER|moved|<fullName>|pos=x,y,z per move, then
--       RACGYMDECLUTTER|done|moved=N|missing=M|missingList=...

local Workspace = game:GetService("Workspace")
local ServerStorage = game:GetService("ServerStorage")

local HIDDEN_FOLDER = "RacGymDeclutterHidden"

-- ==== MOVE LISTS (edit here) =====================================================
-- Each entry: parent path under Workspace, and the exact child names to move.
local MOVE_LISTS = {
	{
		path = { "RacGymProps", "VolleyballGym" },
		names = {
			-- crates, racks, stacks
			"GearCrate_South", "GearCrate_MidWest", "GearCrate_North",
			"BallRack_WestLane", "GearRack_NorthEast",
			"MatStack_EastLane", "MatStack_SouthMid", "MatStack_NorthMid",
			-- furniture / carts / coolers
			"FallenChair_14", "FallenChair_36", "FallenChair_52",
			"TippedBallCart_NW", "TippedBallCart_NorthEast", "TippedBallCart_Mid",
			"TippedBench_West",
			"WaterCooler_East_A", "WaterCooler_East_B",
			-- folded bleachers (added on request, 1:43 PM)
			"FoldedBleachers_MidWest", "FoldedBleachers_North", "FoldedBleachers_NorthWest",
			"FoldedBleachers_South_A", "FoldedBleachers_South_B",
			-- cones and floor mats
			"GymCone1", "GymCone5_Tipped", "GymCone6",
			"FloorMat_South", "FloorMat_NorthLane", "FloorMat_Spill", "FloorMat_Dragged",
			-- loose balls, knee pads, towels
			"LooseVolleyball1", "LooseVolleyball2", "LooseVolleyball3", "LooseVolleyball4", "LooseVolleyball5",
			"LooseVolleyball6", "LooseVolleyball7", "LooseVolleyball8", "LooseVolleyball9",
			"MessBall1", "MessBall2", "MessBall5", "MessBall6", "MessBall7", "MessBall9",
			"MessBall10", "MessBall11", "MessBall13", "MessBall14", "MessBall15",
			"KneePad1", "KneePad2", "KneePad3", "KneePad4",
			"Towel1", "Towel2", "Towel3", "Towel4",
		},
		-- Optional later additions: names that are allowed to be absent without counting as missing
		-- (RacCrateMaze may already have removed some legacy clutter at runtime).
		optional = {
			GearCrate_North = true, TippedBallCart_Mid = true,
		},
	},
	{
		path = { "RacDetails", "RACGym" },
		names = {
			"Gym_BallCart1", "Gym_BallCart2",
			"Gym_TeamBench_Home", "Gym_TeamBench_Away",
			"Gym_RefStand",
			"Gym_Bins1", "Gym_Bins2",
			"Gym_MoltenBall1", "Gym_MoltenBall2", "Gym_MoltenBall3",
		},
		optional = {},
	},
}

-- Later: to also remove folded-bleacher-style or fixture items, add their names to the lists above.
-- ================================================================================

local PROTECTED_ROOTS = { RacGolfSafe = true, RacCrateMaze = true }

local function isProtected(inst: Instance): boolean
	local cur: Instance? = inst
	while cur and cur ~= Workspace do
		if PROTECTED_ROOTS[cur.Name] and cur.Parent == Workspace then
			return true
		end
		cur = cur.Parent
	end
	return false
end

local function resolve(path: { string }): Instance?
	local cur: Instance? = Workspace
	for _, n in ipairs(path) do
		cur = cur and cur:FindFirstChild(n)
	end
	return cur
end

local function posOf(inst: Instance): string
	local p: Vector3? = nil
	if inst:IsA("BasePart") then
		p = inst.Position
	elseif inst:IsA("Model") then
		p = inst:GetPivot().Position
	else
		local bp = inst:FindFirstChildWhichIsA("BasePart", true)
		if bp then p = bp.Position end
	end
	if p then
		return string.format("%.2f,%.2f,%.2f", p.X, p.Y, p.Z)
	end
	return "?"
end

local function hiddenFolder(): Folder
	local f = ServerStorage:FindFirstChild(HIDDEN_FOLDER)
	if not f then
		f = Instance.new("Folder")
		f.Name = HIDDEN_FOLDER
		f.Parent = ServerStorage
	end
	return f :: Folder
end

-- Wait (bounded) until RacGymProps and RacDetails have built.
local function waitForBuilders()
	local t0 = os.clock()
	while os.clock() - t0 < 60 do
		local gp = resolve({ "RacGymProps", "VolleyballGym" })
		local det = Workspace:FindFirstChild("RacDetails")
		local detDone = det ~= nil and det:GetAttribute("Placed") ~= nil and det:FindFirstChild("RACGym") ~= nil
		if gp and detDone then
			break
		end
		task.wait(0.5)
	end
	-- let RacFloorFix / RacCrateMaze settle
	local t1 = os.clock()
	while Workspace:GetAttribute("RacFloorFixDone") ~= true and os.clock() - t1 < 10 do
		task.wait(0.25)
	end
	task.wait(2)
end

local movedTotal = 0
local movedKeys: { [string]: boolean } = {}

local function sweep(pass: string)
	local bin = hiddenFolder()
	for _, list in ipairs(MOVE_LISTS) do
		local parent = resolve(list.path)
		if parent then
			for _, name in ipairs(list.names) do
				for _, child in ipairs(parent:GetChildren()) do
					if child.Name == name then
						if isProtected(child) then
							warn("RACGYMDECLUTTER|skipProtected|" .. child:GetFullName())
						else
							local full = child:GetFullName()
							local pos = posOf(child)
							local ok, err = pcall(function()
								child.Parent = bin
							end)
							if ok then
								movedTotal += 1
								movedKeys[table.concat(list.path, ".") .. "." .. name] = true
								print(string.format("RACGYMDECLUTTER|moved|%s|pos=%s|pass=%s", full, pos, pass))
							else
								warn("RACGYMDECLUTTER|moveFailed|" .. full .. "|" .. tostring(err))
							end
						end
					end
				end
			end
		end
	end
end

local function report(pass: string)
	local missing = {}
	for _, list in ipairs(MOVE_LISTS) do
		for _, name in ipairs(list.names) do
			local key = table.concat(list.path, ".") .. "." .. name
			if not movedKeys[key] and not list.optional[name] then
				table.insert(missing, table.concat(list.path, ".") .. "." .. name)
			end
		end
	end
	print(string.format("RACGYMDECLUTTER|done|moved=%d|missing=%d|pass=%s|missingList=%s",
		movedTotal, #missing, pass, #missing > 0 and table.concat(missing, ",") or "-"))
end

waitForBuilders()
sweep("initial")
report("initial")

-- Re-check for late spawns.
for _, delay in ipairs({ 8, 20 }) do
	task.wait(delay)
	local before = movedTotal
	sweep("recheck" .. tostring(delay))
	if movedTotal ~= before then
		report("recheck" .. tostring(delay))
	end
end
