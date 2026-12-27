-- JaySafeZones (ModuleScript)  -- rbJAYSAFE, Dec 22 2026
-- One shared answer to "can Jay harm this player right now?".
-- Safe zones (player's HumanoidRootPart):
--   basement: root Y < -2 (basement floor -16, mid landing -6; floor-1 roots sit near Y 2-3)
--   floor2:   root Y > 13.5 (floor 2 top 12.27, root ~14.4; stair landings ~6.1 -> root ~8.2; floor-1 jump peak ~10.2)
--   cookie:   Athletic Training cookie room X -34.9..-1.6, Z -39.9..-3.02, minus the hallway corner
--             (X > -7.25 and Z > -12.45), root Y -1..8 (floor 0, ceiling 8.58)
-- Also: Jay's contact / grab / kill cannot reach through a floor or ceiling: |dy| must be < 4.
-- Also: Jay's contact / grab / kill requires clear line of sight (no grabbing through walls). -- WOR-40 LOS
local Players = game:GetService("Players") -- WOR-40 LOS
local JaySafeZones = {}

JaySafeZones.BasementBelowY = -2
JaySafeZones.Floor2AboveY = 13.5
JaySafeZones.MaxVerticalGap = 4
JaySafeZones.CookieRoom = { -34.9, -1.6, -39.9, -3.02 } -- x1, x2, z1, z2 (RacKyle C.Room / TRAINING|BOUNDS)
JaySafeZones.CookieY = { -1, 8 }

local LOG_EVERY = 4 -- seconds, per player per zone
local MAX_LOS_RETRIES = 8 -- WOR-40 LOS

local function rootOf(player)
	local char = player and player.Character
	return char and char:FindFirstChild("HumanoidRootPart")
end

-- returns safe:boolean, zone:string?
function JaySafeZones.isJaySafe(player)
	local hrp = rootOf(player)
	if not hrp then return false, nil end
	local p = hrp.Position
	if p.Y < JaySafeZones.BasementBelowY then
		return true, "basement"
	end
	if p.Y > JaySafeZones.Floor2AboveY then
		return true, "floor2"
	end
	local R = JaySafeZones.CookieRoom
	if p.Y >= JaySafeZones.CookieY[1] and p.Y <= JaySafeZones.CookieY[2]
		and p.X >= R[1] and p.X <= R[2] and p.Z >= R[3] and p.Z <= R[4]
		and not (p.X > -7.25 and p.Z > -12.45) then
		return true, "cookie"
	end
	return false, nil
end

local lastLog = {} -- [player] = { [zone] = os.clock() }

local function logSkip(player, zone, dy)
	local t = os.clock()
	local per = lastLog[player]
	if not per then
		per = {}
		lastLog[player] = per
	end
	if per[zone] and t - per[zone] < LOG_EVERY then return end
	per[zone] = t
	if zone == "vertical" then
		print(string.format("JAYSAFE|skip|%s|zone=vertical|dy=%.1f", player.Name, dy or 0))
	elseif zone == "wall" then -- WOR-40 LOS
		print(string.format("JAYSAFE|skip|%s|zone=wall", player.Name)) -- WOR-40 LOS
	else
		print(string.format("JAYSAFE|skip|%s|zone=%s", player.Name, zone))
	end
end

Players.PlayerRemoving:Connect(function(p) lastLog[p] = nil end) -- WOR-40 LOS

local function isOpenPanel(part) -- WOR-40 LOS
	if part:GetAttribute("IsOpen") == true or part:GetAttribute("Open") == true then return true end -- WOR-40 LOS
	for _, child in ipairs(part:GetChildren()) do -- WOR-40 LOS
		if child:IsA("ProximityPrompt") and child.ActionText == "Close" then return true end -- WOR-40 LOS
	end -- WOR-40 LOS
	local parent = part.Parent -- WOR-40 LOS
	if parent and parent ~= workspace then -- WOR-40 LOS
		if parent:GetAttribute("IsOpen") == true or parent:GetAttribute("Open") == true then return true end -- WOR-40 LOS
		local prompt = parent:FindFirstChildWhichIsA("ProximityPrompt", true) -- WOR-40 LOS
		if prompt and prompt.ActionText == "Close" then return true end -- WOR-40 LOS
	end -- WOR-40 LOS
	return false -- WOR-40 LOS
end -- WOR-40 LOS

local function isNonBlockingPart(part, glassBlocks) -- WOR-40 LOS -- WOR-40 LOS glass
	if not part or not part:IsA("BasePart") then return true end -- WOR-40 LOS
	if not part.CanCollide then return true end -- WOR-40 LOS
	if part.Transparency >= 0.9 then return true end -- WOR-40 LOS
	if part.Material == Enum.Material.Glass and not glassBlocks then return true end -- WOR-40 LOS -- WOR-40 LOS glass
	if isOpenPanel(part) then return true end -- WOR-40 LOS
	return false -- WOR-40 LOS
end -- WOR-40 LOS

local function jayEyeOrigin(jayOrRoot) -- WOR-40 LOS
	if not jayOrRoot then return nil, nil end -- WOR-40 LOS
	local model = jayOrRoot:IsA("Model") and jayOrRoot or jayOrRoot:FindFirstAncestorOfClass("Model") -- WOR-40 LOS
	local visual = model and model:FindFirstChild("JayPolishedVisual") -- WOR-40 LOS
	local headPart = (visual and visual:FindFirstChild("Head")) or (model and model:FindFirstChild("Head")) -- WOR-40 LOS
	if headPart and headPart:IsA("BasePart") then -- WOR-40 LOS
		return headPart.Position, model or jayOrRoot -- WOR-40 LOS
	end -- WOR-40 LOS
	local torsoPart = model and (model:FindFirstChild("UpperTorso") or model:FindFirstChild("Torso")) -- WOR-40 LOS
	if torsoPart and torsoPart:IsA("BasePart") then -- WOR-40 LOS
		return torsoPart.Position, model or jayOrRoot -- WOR-40 LOS
	end -- WOR-40 LOS
	local rootPart = jayOrRoot:IsA("BasePart") and jayOrRoot or (model and model:FindFirstChild("HumanoidRootPart")) -- WOR-40 LOS
	if rootPart and rootPart:IsA("BasePart") then -- WOR-40 LOS
		return rootPart.Position + Vector3.new(0, 1.5, 0), model or rootPart -- WOR-40 LOS
	end -- WOR-40 LOS
	return nil, model or jayOrRoot -- WOR-40 LOS
end -- WOR-40 LOS

-- Two rays from Jay's head (or torso) to player's HumanoidRootPart and Head; pass if either is clear. -- WOR-40 LOS
-- glassBlocks (optional, default false): when true, Glass counts as a wall (harm checks); targeting keeps glass see-through. -- WOR-40 LOS glass
function JaySafeZones.hasLineOfSight(jayOrRoot, player, extraExclude, glassBlocks) -- WOR-40 LOS -- WOR-40 LOS glass
	local char = player and player.Character -- WOR-40 LOS
	local hrp = char and char:FindFirstChild("HumanoidRootPart") -- WOR-40 LOS
	if not hrp then return false end -- WOR-40 LOS
	local origin, jayInst = jayEyeOrigin(jayOrRoot) -- WOR-40 LOS
	if not origin then return false end -- WOR-40 LOS
	local exclude = {} -- WOR-40 LOS
	if jayInst then table.insert(exclude, jayInst) end -- WOR-40 LOS
	for _, p in ipairs(Players:GetPlayers()) do -- WOR-40 LOS
		if p.Character then table.insert(exclude, p.Character) end -- WOR-40 LOS
	end -- WOR-40 LOS
	local droppedItems = workspace:FindFirstChild("RacDroppedItems") -- WOR-40 LOS
	if droppedItems then table.insert(exclude, droppedItems) end -- WOR-40 LOS
	local droppedAlt = workspace:FindFirstChild("RacDropped") -- WOR-40 LOS
	if droppedAlt then table.insert(exclude, droppedAlt) end -- WOR-40 LOS
	if typeof(extraExclude) == "Instance" then -- WOR-40 LOS
		table.insert(exclude, extraExclude) -- WOR-40 LOS
	elseif type(extraExclude) == "table" then -- WOR-40 LOS
		for _, inst in ipairs(extraExclude) do -- WOR-40 LOS
			if typeof(inst) == "Instance" then table.insert(exclude, inst) end -- WOR-40 LOS
		end -- WOR-40 LOS
	end -- WOR-40 LOS
	local playerHead = char:FindFirstChild("Head") -- WOR-40 LOS
	local headPos = (playerHead and playerHead:IsA("BasePart")) and playerHead.Position or (hrp.Position + Vector3.new(0, 1.5, 0)) -- WOR-40 LOS
	local targets = { hrp.Position, headPos } -- WOR-40 LOS
	local params = RaycastParams.new() -- WOR-40 LOS
	params.FilterType = Enum.RaycastFilterType.Exclude -- WOR-40 LOS
	params.IgnoreWater = true -- WOR-40 LOS
	for _, targetPos in ipairs(targets) do -- WOR-40 LOS
		local dir = targetPos - origin -- WOR-40 LOS
		if dir.Magnitude < 0.05 then return true end -- WOR-40 LOS
		for _ = 1, MAX_LOS_RETRIES do -- WOR-40 LOS
			params.FilterDescendantsInstances = exclude -- WOR-40 LOS
			local hit = workspace:Raycast(origin, dir, params) -- WOR-40 LOS
			if not hit then return true end -- WOR-40 LOS
			if isNonBlockingPart(hit.Instance, glassBlocks) then -- WOR-40 LOS -- WOR-40 LOS glass
				table.insert(exclude, hit.Instance) -- WOR-40 LOS
			else -- WOR-40 LOS
				break -- WOR-40 LOS
			end -- WOR-40 LOS
		end -- WOR-40 LOS
	end -- WOR-40 LOS
	return false -- WOR-40 LOS
end -- WOR-40 LOS

-- For a kill or grab: true when Jay must not harm this player (safe zone, too far apart vertically, or blocked by a wall). -- WOR-40 LOS
-- Logs JAYSAFE|skip when it blocks.
function JaySafeZones.blocksHarm(player, jayRoot, why, extraExclude) -- WOR-40 LOS
	local safe, zone = JaySafeZones.isJaySafe(player)
	if safe then
		logSkip(player, zone)
		return true, zone
	end
	local hrp = rootOf(player)
	if hrp and jayRoot then
		local dy = hrp.Position.Y - jayRoot.Position.Y
		if math.abs(dy) >= JaySafeZones.MaxVerticalGap then
			logSkip(player, "vertical", dy)
			return true, "vertical"
		end
		if not JaySafeZones.hasLineOfSight(jayRoot, player, extraExclude, true) then -- WOR-40 LOS -- WOR-40 LOS glass
			logSkip(player, "wall") -- WOR-40 LOS
			return true, "wall" -- WOR-40 LOS
		end -- WOR-40 LOS
	end
	return false, nil
end

return JaySafeZones
