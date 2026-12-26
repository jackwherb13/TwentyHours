-- Script: ReplicatedStorage/JayModules/RacFloor1Runtime & ServerScriptService/JayServer/RacFloor1 (byte-identical)
-- Keep both files byte-identical. A start guard stops double builds.
-- RAC floor 1 playability pass. Runs once at game start and only ADDS tagged parts under
-- Workspace.RacFloor1Fixes (plus the Lighting change), so nothing hand-placed is destroyed.
-- Rollback: set Config.HorrorLightsOff = false and Config.RacFloor1.Enabled = false, or delete this script.
--   1. Pitch-black horror lighting (Config.HorrorLightsOff / Config.HorrorLighting).
--   2. RAC Gym straightened to the building grid (Config.RacFloor1.AlignRacGym).
--   3. Locker rooms (volleyball): wall gaps closed, tile floor, ceiling check.
--   4. Working doors: open/close prompt for players, auto-open for NPCs (Jay, interns, Sam),
--      PathfindingModifier PassThrough so pathfinding never treats a closed door as a wall.
-- Coordinates come from the floor-1 plan (Y cut 3.9, walk surface Y -0.11; X = (932.5 - px) / 4.09). Each door snaps to
-- the real jambs with raycasts; a door whose opening can't be found is skipped and logged.

local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage:WaitForChild("JayModules"):WaitForChild("Config"))
-- QA2: the same builder can also be delivered as ReplicatedStorage.JayModules.RacFloor1Runtime.
-- Only the first copy to start builds; the other exits.
if workspace:GetAttribute("RacFloor1Started") then
	return
end
workspace:SetAttribute("RacFloor1Started", true)
print("[RacFloor1] starting from " .. script:GetFullName())
local RC = Config.RacFloor1 or {}
local TAG = "RacFloor1Fix"
local FLOOR_Y = -0.11
local PROBE = 4 -- studs above the floor = the plan's Y 3.9 cut

local function log(...) print("[RacFloor1]", ...) end

---------------------------------------------------------------- 1. lighting
local function isStephanie(inst)
	local cur = inst
	while cur and cur ~= workspace do
		if cur.Name == "Stephanie Door" then return true end
		cur = cur.Parent
	end
	return false
end

local function keepLit(inst)
	local cur = inst.Parent
	while cur and cur ~= game do
		if CollectionService:HasTag(cur, "RacKeepLit") or cur:IsA("Camera") or cur:IsA("Tool")
			or cur:FindFirstChildOfClass("Humanoid") or cur.Name == "JayPickups" then
			return true
		end
		cur = cur.Parent
	end
	return CollectionService:HasTag(inst, "RacKeepLit") or isStephanie(inst)
end

local function isExitSign(inst)
	local cur = inst
	while cur and cur ~= workspace do
		if string.find(string.lower(cur.Name), "exit", 1, true) then return true end
		cur = cur.Parent
	end
	return false
end

local gymRegionRef = {} -- filled after the RAC Gym is aligned
local function worldPos(inst)
	local p = inst.Parent
	if inst:IsA("BasePart") then return inst.Position end
	if p and p:IsA("BasePart") then return p.Position end
	if p and p:IsA("Attachment") then return p.WorldPosition end
	return nil
end
local function inDarkBand(pos, H)
	if not pos then return false end
	if pos.Y >= (H.DisableLightsMinY or -6) and pos.Y <= (H.DisableLightsMaxY or 16) then return true end
	local g = gymRegionRef.rect
	return g ~= nil and pos.X >= g.x0 and pos.X <= g.x1 and pos.Z >= g.z0 and pos.Z <= g.z1 and pos.Y <= g.top
end

local function darken(inst, H)
	local isNeon = inst:IsA("BasePart") and inst.Material == Enum.Material.Neon
	if not (inst:IsA("Light") or isNeon or inst:IsA("SurfaceGui") or inst:IsA("BillboardGui")) then return end
	if inst:GetAttribute("RacDarkened") or keepLit(inst) then return end
	local inBand = inDarkBand(worldPos(inst), H)
	if inst:IsA("Light") then
		if not inBand then return end
		inst:SetAttribute("RacDarkened", true)
		inst:SetAttribute("RacOrigEnabled", inst.Enabled)
		if isExitSign(inst) then
			-- EXIT signs keep glowing but don't light the room
			inst.Range = math.min(inst.Range, H.ExitSignLightRange or 3)
			inst.Brightness = math.min(inst.Brightness, H.ExitSignLightBrightness or 0.3)
			inst.Shadows = false
		else
			inst.Enabled = false
		end
	elseif inst:IsA("BasePart") and inst.Material == Enum.Material.Neon and H.KillNeon ~= false then
		if not inBand or isExitSign(inst) then return end
		inst:SetAttribute("RacDarkened", true)
		inst:SetAttribute("RacOrigMaterial", inst.Material.Name)
		inst:SetAttribute("RacOrigColor", inst.Color)
		inst.Material = Enum.Material.SmoothPlastic
		inst.Color = inst.Color:Lerp(Color3.new(0, 0, 0), 0.75)
	elseif inst:IsA("SurfaceGui") or inst:IsA("BillboardGui") then
		local adornee = inst.Parent
		if not (adornee and adornee:IsA("BasePart")) then return end
		if not inBand or isExitSign(inst) then return end
		inst:SetAttribute("RacDarkened", true)
		inst.LightInfluence = 1 -- unlit screens/signs no longer glow in the dark
	end
end

local function applyLighting()
	if not Config.HorrorLightsOff then
		log("HorrorLightsOff = false, lighting untouched")
		return
	end
	local H = Config.HorrorLighting or {}
	local function runHorrorLighting()
		if not Lighting:FindFirstChild("NightLockAtmosphere") then
			local backup = ServerStorage:FindFirstChild("RacLightingBackup")
			if not backup then
				backup = Instance.new("Folder")
				backup.Name = "RacLightingBackup"
				backup.Parent = ServerStorage
			end
			for _, c in ipairs(Lighting:GetChildren()) do
				if c:IsA("Sky") or c:IsA("Atmosphere") or c:IsA("BloomEffect") or c:IsA("SunRaysEffect") then
					c.Parent = backup -- kept, not deleted
				end
			end
			local props = {
				Ambient = H.Ambient or Color3.new(0, 0, 0),
				OutdoorAmbient = H.OutdoorAmbient or Color3.new(0, 0, 0),
				Brightness = H.Brightness or 0,
				ClockTime = H.ClockTime or 0,
				EnvironmentDiffuseScale = H.EnvironmentDiffuseScale or 0,
				EnvironmentSpecularScale = H.EnvironmentSpecularScale or 0,
				ExposureCompensation = H.ExposureCompensation or -1.5,
				GlobalShadows = true,
				FogColor = Color3.new(0, 0, 0),
				FogEnd = H.FogEnd or 100000,
				ShadowSoftness = 0.2,
			}
			for k, v in pairs(props) do
				local ok, err = pcall(function() Lighting[k] = v end)
				if not ok then warn("[RacFloor1] Lighting." .. k, err) end
			end
			local atm = Instance.new("Atmosphere")
			atm.Name = "RacHorrorAtmosphere"
			atm.Density = H.AtmosphereDensity or 0.35 -- black haze: the sky renders black
			atm.Offset = H.AtmosphereOffset or 1 -- hides the skybox behind black haze
			atm.Color = Color3.new(0, 0, 0)
			atm.Decay = Color3.new(0, 0, 0)
			atm.Glare = 0
			atm.Haze = 0
			atm.Parent = Lighting
		end
		for _, d in ipairs(workspace:GetDescendants()) do darken(d, H) end
		workspace.DescendantAdded:Connect(function(d)
			if ReplicatedStorage:GetAttribute("RacGameStarted") == true then
				task.defer(darken, d, H) -- props/rooms added later get the same treatment
			end
		end)
		log("pitch-black lighting applied")
	end
	-- rb39: gate all horror lighting & darkening on RacGameStarted == true (intro owns Lighting until the boom)
	if ReplicatedStorage:GetAttribute("RacGameStarted") == true then
		runHorrorLighting()
	else
		log("lighting held until RacGameStarted = true (intro owns Lighting)")
		local applied = false
		local conn
		conn = ReplicatedStorage:GetAttributeChangedSignal("RacGameStarted"):Connect(function()
			if not applied and ReplicatedStorage:GetAttribute("RacGameStarted") == true then
				applied = true
				if conn then conn:Disconnect() end
				runHorrorLighting()
			end
		end)
	end
end

---------------------------------------------------------------- geometry helpers
local root = workspace:FindFirstChild("RacFloor1Fixes")
if root then root:Destroy() end -- idempotent: rebuilt every start
root = Instance.new("Folder")
root.Name = "RacFloor1Fixes"
root.Parent = workspace
local doorFolder = Instance.new("Folder")
doorFolder.Name = "Doors"
doorFolder.Parent = root

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude
rayParams.RespectCanCollide = true
local function refreshFilter()
	local ex = { root }
	for _, m in ipairs(workspace:GetChildren()) do
		if m:IsA("Model") and m:FindFirstChildOfClass("Humanoid") then table.insert(ex, m) end
	end
	rayParams.FilterDescendantsInstances = ex
end

local function cast(origin, dir) return workspace:Raycast(origin, dir, rayParams) end

local function floorY(x, z)
	local hit = cast(Vector3.new(x, FLOOR_Y + 5, z), Vector3.new(0, -10, 0))
	return hit and hit.Position.Y or FLOOR_Y
end

local function ceilingAbove(x, z, y0)
	local hit = cast(Vector3.new(x, y0 + 2, z), Vector3.new(0, 40, 0))
	return hit and (hit.Position.Y - y0) or nil
end

local function newPart(name, size, cf, color, material, parent)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.CFrame = cf
	p.Color = color or Color3.fromRGB(200, 200, 195)
	p.Material = material or Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent or root
	CollectionService:AddTag(p, TAG)
	return p
end

local function setMaterial(part, name, fallback)
	local ok = pcall(function() part.Material = Enum.Material[name] end)
	if not ok then part.Material = fallback end
end

---------------------------------------------------------------- 2. RAC Gym alignment
local function findNamed(name)
	for _, d in ipairs(workspace:GetDescendants()) do
		if d.Name == name and not d:IsDescendantOf(root) then return d end
	end
end

local function alignGym()
	if RC.AlignRacGym == false then return end
	local gym = findNamed("RAC Gym")
	if not gym or not gym:IsA("Model") then
		-- RAC_Tour has no model named "RAC Gym" (gym = RAC_Tour.rac_gym_lightmap_v2_8#2598); alignment is a no-op here, so no warning
		return
	end
	if gym:GetAttribute("RacAligned") then return end
	local sx, sy, count = 0, 0, 0
	for _, p in ipairs(gym:GetDescendants()) do
		if p:IsA("BasePart") then
			local _, yaw = p.CFrame:ToOrientation()
			local w = p.Size.X * p.Size.Z
			sx += math.cos(4 * yaw) * w
			sy += math.sin(4 * yaw) * w
			count += 1
		end
	end
	if count == 0 then return end
	local delta = -math.deg(math.atan2(sy, sx) / 4)
	if math.abs(delta) < 0.4 or math.abs(delta) > (RC.MaxGymCorrectionDegrees or 10) then
		log(("RAC Gym yaw correction %.2f deg skipped"):format(delta))
		return
	end
	-- never carry stair blockers, path modifiers or the EchoBike along with the gym
	local detached = {}
	for _, d in ipairs(gym:GetDescendants()) do
		local n = string.lower(d.Name)
		if (d:IsA("BasePart") or d:IsA("Model")) and (string.find(n, "stair", 1, true) or string.find(n, "echobike", 1, true)
			or d:FindFirstChildOfClass("PathfindingModifier")) then
			table.insert(detached, { inst = d, parent = d.Parent })
		end
	end
	for _, e in ipairs(detached) do
		e.inst.Parent = gym.Parent
		warn("[RacFloor1] kept in place while aligning RAC Gym: " .. e.inst:GetFullName())
	end
	local bb = gym:GetBoundingBox()
	local c = Vector3.new(bb.Position.X, 0, bb.Position.Z)
	gym:PivotTo(CFrame.new(c) * CFrame.Angles(0, math.rad(delta), 0) * CFrame.new(-c) * gym:GetPivot())
	local cf, size = gym:GetBoundingBox()
	local southZ = RC.RacGymSouthZ
	local shift = 0
	if southZ then
		local minZ = cf.Position.Z - size.Z / 2
		if minZ < southZ then shift = math.min(southZ - minZ, 6) end
		if shift > 0 then gym:PivotTo(CFrame.new(0, 0, shift) * gym:GetPivot()) end
	end
	for _, e in ipairs(detached) do e.inst.Parent = e.parent end
	gym:SetAttribute("RacAligned", true)
	local fcf = gym:GetPivot()
	local _, fyaw = fcf:ToOrientation()
	gym:SetAttribute("RacFinalPivot", fcf)
	log(("RAC Gym final pivot (%.2f, %.2f, %.2f) yaw %.2f deg"):format(fcf.X, fcf.Y, fcf.Z, math.deg(fyaw)))
	log(("RAC Gym rotated %.2f deg, moved %.2f studs north"):format(delta, shift))
end

---------------------------------------------------------------- 4. doors
local doors = {}
local npcRoots = {}

local function trackHumanoid(h)
	local model = h.Parent
	if not model or Players:GetPlayerFromCharacter(model) then return end
	local hrp = model:FindFirstChild("HumanoidRootPart") or model.PrimaryPart
	if hrp then npcRoots[hrp] = true end
end

local function makeDoor(id, center, along, width, height, style)
	-- center: floor-level centre of the opening; along: unit vector along the wall
	local normal = Vector3.new(-along.Z, 0, along.X)
	local model = Instance.new("Model")
	model.Name = "RacF1Entry_" .. id -- no "door" in the name, so JayDoors leaves it alone
	model:SetAttribute("RacDoorId", id)
	model.Parent = doorFolder
	CollectionService:AddTag(model, TAG)
	-- locker = slate blue-grey steel (GMU locker rooms), gym = glass-panel doors, default = wood
	local color = (style == "locker" and Color3.fromRGB(86, 100, 116)) or (style == "gym" and Color3.fromRGB(200, 215, 208)) or Color3.fromRGB(112, 82, 58)
	local material = (style == "locker" and Enum.Material.Metal) or (style == "gym" and Enum.Material.Glass) or Enum.Material.Wood
	local leaves = width > 5.5 and 2 or 1
	local leafW = width / leaves
	local panels = {}
	for i = 1, leaves do
		local hingeSign = (leaves == 2 and i == 2) and 1 or -1
		local hingePos = center + along * (hingeSign * width / 2)
		local leafCenter = hingePos - along * (hingeSign * leafW / 2) + Vector3.new(0, height / 2, 0)
		local cf = CFrame.lookAt(leafCenter, leafCenter + normal)
		local panel = newPart("Panel", Vector3.new(leafW - 0.15, height - 0.1, 0.3), cf, color, material, model)
		if style == "gym" then
			panel.Transparency = 0.35
			local frame = newPart("Frame", Vector3.new(leafW - 0.1, height - 0.05, 0.25), cf, Color3.fromRGB(18, 70, 48), Enum.Material.Metal, model)
			frame.Transparency = 0.6
			frame.Anchored = false
			frame.CanCollide = false
			frame.Massless = true
			local fw = Instance.new("WeldConstraint")
			fw.Part0 = panel
			fw.Part1 = frame
			fw.Parent = panel
		end
		local handle = newPart("Handle", Vector3.new(0.2, 0.2, 0.6), cf * CFrame.new(hingeSign * (leafW / 2 - 0.45), -0.4, 0), Color3.fromRGB(190, 190, 180), Enum.Material.Metal, model)
		handle.Anchored = false
		handle.CanCollide = false
		handle.Massless = true
		local weld = Instance.new("WeldConstraint")
		weld.Part0 = panel
		weld.Part1 = handle
		weld.Parent = panel
		local mod = Instance.new("PathfindingModifier")
		mod.Label = "RacDoor"
		mod.PassThrough = true -- paths go through; the door opens as an NPC arrives
		mod.Parent = panel
		table.insert(panels, { Part = panel, Closed = panel.CFrame, Hinge = CFrame.new(hingePos.X, leafCenter.Y, hingePos.Z) * (cf - cf.Position), Sign = hingeSign })
	end
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "RacDoorPrompt"
	prompt.ActionText = "Open"
	prompt.ObjectText = "Door"
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 8
	prompt.RequiresLineOfSight = false
	prompt.Parent = panels[1].Part
	local door = { Model = model, Panels = panels, Center = center, Normal = normal, Open = false, Busy = false, ByNpc = false, LastNear = 0, Prompt = prompt }
	function door.set(open, fromPos)
		if door.Busy or open == door.Open then return end
		door.Busy = true
		local swing = 1
		if fromPos then swing = ((fromPos - center):Dot(normal) > 0) and 1 or -1 end -- swing away from whoever opens it
		for _, p in ipairs(door.Panels) do
			local goal = p.Closed
			if open then
				local offset = p.Hinge:ToObjectSpace(p.Closed)
				goal = p.Hinge * CFrame.Angles(0, math.rad(95) * swing * -p.Sign, 0) * offset
			end
			p.Part.CanCollide = false
			TweenService:Create(p.Part, TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { CFrame = goal }):Play()
		end
		task.wait(0.36)
		for _, p in ipairs(door.Panels) do
			p.Part.CanCollide = not open
			p.Part.CanQuery = not open
		end
		door.Open = open
		prompt.ActionText = open and "Close" or "Open"
		door.Busy = false
	end
	prompt.Triggered:Connect(function(player)
		local hrp = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		door.ByNpc = false
		door.set(not door.Open, hrp and hrp.Position)
	end)
	table.insert(doors, door)
	return door
end

local function existingDoorNear(pos)
	local op = OverlapParams.new()
	op.FilterType = Enum.RaycastFilterType.Exclude
	op.FilterDescendantsInstances = { root }
	for _, p in ipairs(workspace:GetPartBoundsInRadius(pos + Vector3.new(0, 3, 0), 2.5, op)) do
		local cur = p
		while cur and cur ~= workspace do
			if string.find(string.lower(cur.Name), "door", 1, true) then return cur end
			cur = cur.Parent
		end
	end
end

-- Find the real opening near a plan coordinate: scan offsets across the wall, cast along it.
local function snapOpening(seed)
	local along = seed.axis == "X" and Vector3.new(1, 0, 0) or Vector3.new(0, 0, 1)
	local normal = Vector3.new(-along.Z, 0, along.X)
	local y0 = floorY(seed.x, seed.z)
	local best = {}
	-- QA3: a seed may widen the search (offRange across the wall, reach along it)
	local offR = seed.offRange or 2.5
	local reach = seed.reach or 8
	for off = -offR, offR, 0.25 do
		local p = Vector3.new(seed.x, y0 + PROBE, seed.z) + normal * off
		local a = cast(p, along * reach)
		local b = cast(p, -along * reach)
		if a and b then
			local gap = (a.Position - b.Position).Magnitude
			if gap >= 2.5 and gap <= (seed.maxW or 10) then
				table.insert(best, { off = off, gap = gap, mid = (a.Position + b.Position) / 2 })
			end
		end
	end
	if #best == 0 then return nil end
	table.sort(best, function(m, n) return m.gap < n.gap end)
	local minGap = best[1].gap
	local sum, mid, n = 0, Vector3.zero, 0
	for _, c in ipairs(best) do
		if c.gap <= minGap + 0.6 then sum += c.off; mid += c.mid; n += 1 end
	end
	mid /= n
	local center = Vector3.new(mid.X, y0, mid.Z)
	local top = cast(Vector3.new(center.X, y0 + PROBE, center.Z), Vector3.new(0, 14, 0))
	local opening = top and (top.Position.Y - y0) or 9
	return center, along, minGap, opening, n * 0.25
end

-- rb2: fallback when the jamb-to-jamb probe finds nothing (WomensLocker_Corridor was skipped in every run).
-- Walk the wall line; wherever a short ray straight through the wall meets nothing, that sample is open.
-- The open run nearest the seed that is closed by wall at both ends is the doorway.
local function scanOpening(seed)
	local along = seed.axis == "X" and Vector3.new(1, 0, 0) or Vector3.new(0, 0, 1)
	local normal = Vector3.new(-along.Z, 0, along.X)
	local y0 = floorY(seed.x, seed.z)
	local reach = seed.reach or 8
	local half = seed.scanHalf or 1.5
	local base = Vector3.new(seed.x, y0 + PROBE, seed.z)
	local bestOverall
	-- the plan can be off across the wall too: try a few wall lines and keep the opening nearest the seed
	for _, shift in ipairs({ 0, -1, 1, -2, 2, -3, 3 }) do
		local line = base + normal * shift
		local step = 0.25
		local n = math.floor(reach / step)
		local open = {}
		local anyWall = false
		for i = -n, n do
			local p = line + along * (i * step)
			local hitA = cast(p - normal * half, normal * (2 * half))
			local hitB = cast(p + normal * half, -normal * (2 * half))
			open[i] = (hitA == nil and hitB == nil)
			if not open[i] then anyWall = true end
		end
		if anyWall then
			local s
			for i = -n, n + 1 do
				local o = i <= n and open[i]
				if o and not s then s = i end
				if not o and s then
					local w = (i - s) * step
					if w >= 2.5 and w <= (seed.maxW or 10) and s > -n and i - 1 < n then
						local mid = (s + i - 1) / 2 * step
						local d = math.abs(mid) + math.abs(shift) * 0.5
						if not bestOverall or d < bestOverall.d then
							bestOverall = { d = d, mid = mid, w = w, line = line }
						end
					end
					s = nil
				end
			end
		end
	end
	if not bestOverall then return nil end
	local c = bestOverall.line + along * bestOverall.mid
	-- centre the door in the wall's thickness using the faces just beside the opening
	local edgeP = c + along * (bestOverall.w / 2 + 0.5)
	local fA = cast(edgeP - normal * (half + 1), normal * (2 * half + 2))
	local fB = cast(edgeP + normal * (half + 1), -normal * (2 * half + 2))
	if fA and fB then
		c = c + normal * (((fA.Position - c):Dot(normal) + (fB.Position - c):Dot(normal)) / 2)
	end
	local center = Vector3.new(c.X, y0, c.Z)
	local top = cast(Vector3.new(center.X, y0 + PROBE, center.Z), Vector3.new(0, 14, 0))
	local opening = top and (top.Position.Y - y0) or 9
	return center, along, bestOverall.w, opening
end

-- rb3: RacDetails (worker 3's hinged B.LockerRoomDoor, placed by worker 2) owns the locker room entry doors.
-- While this is true RacFloor1 builds no door, leaf or header in the men's entrance (MensLocker_North) or the
-- women's entrances (WomensLocker_Corridor, WomensLocker_RoomSouth2). It only measures each doorway and publishes it.
local SKIP_LOCKER_ENTRY_DOORS = true
local LOCKER_ENTRY = {
	MensLocker_North = "mens",
	WomensLocker_North = "womens",
}

-- Oriented box of a part -> world AABB
local function rb3Aabb(p)
	local cf, s = p.CFrame, p.Size
	local r, u, l = cf.RightVector, cf.UpVector, cf.LookVector
	local ex = (math.abs(r.X) * s.X + math.abs(u.X) * s.Y + math.abs(l.X) * s.Z) / 2
	local ey = (math.abs(r.Y) * s.X + math.abs(u.Y) * s.Y + math.abs(l.Y) * s.Z) / 2
	local ez = (math.abs(r.Z) * s.X + math.abs(u.Z) * s.Y + math.abs(l.Z) * s.Z) / 2
	return cf.X - ex, cf.X + ex, cf.Y - ey, cf.Y + ey, cf.Z - ez, cf.Z + ez
end

-- Measure a doorway from the solid parts on its wall line: the gap nearest the seed between two wall pieces.
local function doorwayFromParts(seed)
	local alongX = seed.axis == "X"
	local across = alongX and seed.z or seed.x
	local at = alongX and seed.x or seed.z
	local y0 = floorY(seed.x, seed.z)
	local ivals = {}
	local function consider(p)
		if not p:IsA("BasePart") or p:IsDescendantOf(root) then return end
		local x0, x1, ya, yb, z0, z1 = rb3Aabb(p)
		local top = yb - y0
		if top < 3 or ya - y0 > 6.5 then return end -- must block a person: reaches between 3 and 6.5 studs up
		local a0, a1, c0, c1
		if alongX then a0, a1, c0, c1 = x0, x1, z0, z1 else a0, a1, c0, c1 = z0, z1, x0, x1 end
		if c0 - 1.2 > across or c1 + 1.2 < across then return end
		if a1 - a0 < 0.15 then return end
		table.insert(ivals, { a0, a1, c0, c1 })
	end
	local tour = workspace:FindFirstChild("RAC_Tour")
	local col = tour and tour:FindFirstChild("_Collision")
	if col then for _, p in ipairs(col:GetDescendants()) do consider(p) end end
	for _, p in ipairs(root:GetDescendants()) do
		if p:IsA("BasePart") and p.CanCollide and string.sub(p.Name, 1, 5) == "Wall_" then consider(p) end
	end
	table.sort(ivals, function(a, b) return a[1] < b[1] end)
	local best
	for i = 1, #ivals - 1 do
		local left = ivals[i]
		local rightEnd = left[2]
		for j = i + 1, #ivals do
			local gap = ivals[j][1] - rightEnd
			if gap >= 2.4 and gap <= 10 then
				local mid = (ivals[j][1] + rightEnd) / 2
				local d = math.abs(mid - at)
				if d <= (seed.reach or 12) and (not best or d < best.d) then
					best = { d = d, lo = rightEnd, hi = ivals[j][1], c = (left[3] + left[4] + ivals[j][3] + ivals[j][4]) / 4 }
				end
			end
			if ivals[j][2] > rightEnd then rightEnd = ivals[j][2] end
			if ivals[j][1] > rightEnd + 10 then break end
		end
	end
	if not best then return nil end
	local mid = (best.lo + best.hi) / 2
	local center = alongX and Vector3.new(mid, y0, best.c) or Vector3.new(best.c, y0, mid)
	local along = alongX and Vector3.new(1, 0, 0) or Vector3.new(0, 0, 1)
	local top = cast(center + Vector3.new(0, PROBE, 0), Vector3.new(0, 14, 0))
	local opening = top and (top.Position.Y - y0) or 8.5
	return center, along, best.hi - best.lo, opening, "parts"
end

local doorInfo = {}
local function publishLockerDoorway(seed, center, along, gap, opening, how)
	local who = LOCKER_ENTRY[seed.id]
	if not who then return end
	if not center then
		center, along, gap, opening, how = doorwayFromParts(seed)
	end
	if not center then
		print(("RACLAYOUT|DOOR|%s|notfound|seed %.1f,%.1f|%s"):format(who, seed.x, seed.z, seed.id))
		return
	end
	local normal = Vector3.new(-along.Z, 0, along.X)
	-- Both volleyball locker rooms open north into the west-stairs corridor.
	if normal.Z < 0 then normal = -normal end
	local yaw = math.deg(math.atan2(-normal.X, -normal.Z))
	local height = math.clamp(opening, 6.5, 8.5)
	doorInfo[who] = { center = center, w = gap, h = height, yaw = yaw, normal = normal, id = seed.id, how = how or "rays" }
end

local function finishLockerDoorways()
	local mens = doorInfo.mens
	local womens = doorInfo.womens or doorInfo.womens2
	for _, e in ipairs({ { "mens", "RacMens", mens }, { "womens", "RacWomens", womens }, { "womens2", "RacWomens2", doorInfo.womens2 } }) do
		local d = e[3]
		if d then
			workspace:SetAttribute(e[2] .. "DoorCenter", d.center)
			workspace:SetAttribute(e[2] .. "DoorWidth", d.w)
			workspace:SetAttribute(e[2] .. "DoorHeight", d.h)
			workspace:SetAttribute(e[2] .. "DoorYaw", d.yaw)
			workspace:SetAttribute(e[2] .. "DoorNormal", d.normal)
			print(("RACLAYOUT|DOOR|%s|%.2f,%.2f,%.2f|w %.2f|h %.2f|yaw %.1f|normal %.2f,%.2f,%.2f|%s|%s"):format(
				e[1], d.center.X, d.center.Y, d.center.Z, d.w, d.h, d.yaw, d.normal.X, d.normal.Y, d.normal.Z, d.id, d.how))
		end
	end
	if doorInfo.womens and doorInfo.womens2 then
		log("both women's openings measured; RacWomensDoor* = WomensLocker_Corridor, RacWomens2Door* = WomensLocker_RoomSouth2")
	end
end

local function placeSeed(seed)
	local center, along, gap, opening = snapOpening(seed)
	if not center then
		center, along, gap, opening = scanOpening(seed)
		if center then
			log(("door %s: found by wall scan at (%.1f, %.1f), width %.1f"):format(seed.id, center.X, center.Z, gap))
		end
	end
	if LOCKER_ENTRY[seed.id] then
		publishLockerDoorway(seed, center, along, gap, opening, "rays")
	end
	if not center then
		warn(("[RacFloor1] door %s: no opening found near (%.1f, %.1f), skipped"):format(seed.id, seed.x, seed.z))
		return
	end
	if SKIP_LOCKER_ENTRY_DOORS and LOCKER_ENTRY[seed.id] then
		log(("door %s: left empty for the RacDetails locker room door (SKIP_LOCKER_ENTRY_DOORS)"):format(seed.id))
		return
	end
	local found = existingDoorNear(center)
	if found then
		log(("door %s: map already has %s here, left to JayDoors"):format(seed.id, found:GetFullName()))
		return
	end
	local height = math.clamp(opening - 0.05, 6.5, RC.DoorHeight or 8)
	makeDoor(seed.id, center, along, gap - 0.1, height, seed.style)
	if opening > height + 0.3 then
		-- fill above the door so the opening reads as a doorway
		local h = math.min(opening, 14) - height
		local cf = CFrame.lookAt(center + Vector3.new(0, height + h / 2, 0), center + Vector3.new(0, height + h / 2, 0) + Vector3.new(-along.Z, 0, along.X))
		newPart("DoorHeader_" .. seed.id, Vector3.new(gap, h, 0.8), cf, Color3.fromRGB(205, 205, 198))
	end
	log(("door %s placed at (%.2f, %.2f), width %.1f, height %.1f"):format(seed.id, center.X, center.Z, gap, height))
end

-- straydoors1: the MensRestroomEast / WomensRestroomEast door seeds are gone. Their DoorHeader_* parts
-- (Y 8.00..8.58, up to the ceiling) closed the gap above each doorway, so keep the same fill under a
-- name without "door" (JayDoors adopts anything named like that). Same size, spot, colour and material.
local RESTROOM_EAST_FILLS = {
	{ id = "MensRestroomEast", tag = "M", x = 102.0, z = 33.4, axis = "X" },
	{ id = "WomensRestroomEast", tag = "W", x = 87.8, z = 33.4, axis = "X" },
}
local function fillRestroomEastHeader(seed)
	local center, along, gap, opening = snapOpening(seed)
	if not center then
		center, along, gap, opening = scanOpening(seed)
	end
	if not center then
		warn(("[RacFloor1] restroom header fill %s: no opening found near (%.1f, %.1f), skipped"):format(seed.tag, seed.x, seed.z))
		return
	end
	local height = math.clamp(opening - 0.05, 6.5, RC.DoorHeight or 8)
	if opening > height + 0.3 then
		local h = math.min(opening, 14) - height
		local cf = CFrame.lookAt(center + Vector3.new(0, height + h / 2, 0), center + Vector3.new(0, height + h / 2, 0) + Vector3.new(-along.Z, 0, along.X))
		newPart("RestroomEastHeaderFill_" .. seed.tag, Vector3.new(gap, h, 0.8), cf, Color3.fromRGB(205, 205, 198))
	end
end

---------------------------------------------------------------- 3. walls, floors, ceilings
local function sampleWallLook(p, normal)
	for _, d in ipairs({ normal, -normal }) do
		local hit = cast(p, d * 12)
		if hit and hit.Instance then return hit.Instance.Color, hit.Instance.Material end
	end
	return Color3.fromRGB(205, 205, 198), Enum.Material.SmoothPlastic
end

-- Wall from (x1,z1) to (x2,z2). Only fills runs where no wall exists at the probe height.
-- opts.doors = { { t = studs from start, w = width, id = "..", style = ".." } } leaves a doorway + door.
local function patchWall(id, x1, z1, x2, z2, opts)
	opts = opts or {}
	local a, b = Vector3.new(x1, 0, z1), Vector3.new(x2, 0, z2)
	local len = (b - a).Magnitude
	local along = (b - a).Unit
	local normal = Vector3.new(-along.Z, 0, along.X)
	local mid = (a + b) / 2
	local y0 = floorY(mid.X, mid.Z)
	local height = ceilingAbove(mid.X, mid.Z, y0) or RC.WallHeight or 12
	height = math.clamp(height, 9, 20)
	local color, material = sampleWallLook(Vector3.new(mid.X, y0 + PROBE, mid.Z) + along * 0, normal)
	local function inDoor(t)
		for _, d in ipairs(opts.doors or {}) do
			if math.abs(t - d.t) <= d.w / 2 + 0.3 then return true end
		end
		return false
	end
	local runs, start = {}, nil
	local step = 0.5
	for t = 0, len, step do
		local p = a + along * t + Vector3.new(0, y0 + PROBE, 0)
		local covered = cast(p - normal * 1.2, normal * 2.4) ~= nil or inDoor(t)
		if not covered and not start then start = t end
		if (covered or t + step > len) and start then
			local stop = covered and t or len
			if stop - start >= 0.75 then table.insert(runs, { start, stop }) end
			start = nil
		end
	end
	for i, r in ipairs(runs) do
		local s0, s1 = math.max(0, r[1] - 0.4), math.min(len, r[2] + 0.4)
		local c = a + along * ((s0 + s1) / 2) + Vector3.new(0, y0 + height / 2, 0)
		newPart(("Wall_%s_%d"):format(id, i), Vector3.new(s1 - s0, height, 1), CFrame.lookAt(c, c + normal), color, material)
	end
	for _, d in ipairs(opts.doors or {}) do
		local c = a + along * d.t + Vector3.new(0, y0, 0)
		local probe = c + Vector3.new(0, PROBE, 0)
		if cast(probe - normal * 1.2, normal * 2.4) == nil then
			local h = RC.DoorHeight or 8
			-- jambs + header around the new opening
			for _, s in ipairs({ -1, 1 }) do
				local jc = c + along * (s * (d.w / 2 + 0.25)) + Vector3.new(0, height / 2, 0)
				newPart("Jamb_" .. d.id, Vector3.new(0.5, height, 1.1), CFrame.lookAt(jc, jc + normal), color, material)
			end
			local hc = c + Vector3.new(0, h + (height - h) / 2, 0)
			newPart("DoorHeader_" .. d.id, Vector3.new(d.w, height - h, 1), CFrame.lookAt(hc, hc + normal), color, material)
			makeDoor(d.id, c, along, d.w, h, d.style)
		end
	end
	log(("wall %s: %d new piece(s)"):format(id, #runs))
	return y0, height
end

local function tileFloor(id, x1, z1, x2, z2)
	local cx, cz = (x1 + x2) / 2, (z1 + z2) / 2
	local y0 = floorY(cx, cz)
	local size = Vector3.new(math.abs(x2 - x1), 0.2, math.abs(z2 - z1))
	local p = newPart("TileFloor_" .. id, size, CFrame.new(cx, y0 - 0.07, cz), Color3.fromRGB(192, 178, 164)) -- fix7: light warm beige tile from the men's locker photos (was 181, 158, 122)
	setMaterial(p, "CeramicTiles", Enum.Material.Marble)
	return y0
end

local function ensureCeiling(id, x1, z1, x2, z2, height)
	local cx, cz = (x1 + x2) / 2, (z1 + z2) / 2
	local y0 = floorY(cx, cz)
	local missing = 0
	for _, f in ipairs({ { 0.5, 0.5 }, { 0.2, 0.2 }, { 0.8, 0.2 }, { 0.2, 0.8 }, { 0.8, 0.8 } }) do
		local x, z = x1 + (x2 - x1) * f[1], z1 + (z2 - z1) * f[2]
		if not ceilingAbove(x, z, y0) then missing += 1 end
	end
	if missing == 0 then return end
	local h = height or RC.WallHeight or 12
	local p = newPart("Ceiling_" .. id, Vector3.new(math.abs(x2 - x1) + 1, 0.6, math.abs(z2 - z1) + 1), CFrame.new(cx, y0 + h + 0.3, cz), Color3.fromRGB(170, 172, 175))
	setMaterial(p, "Plaster", Enum.Material.SmoothPlastic)
	log(("ceiling %s added (%d/5 points had none)"):format(id, missing))
end

local function hook(name, x, z, note)
	local p = newPart("RacF1Hook_" .. name, Vector3.new(1, 1, 1), CFrame.new(x, FLOOR_Y + 0.5, z))
	p.Transparency = 1
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p:SetAttribute("Note", note)
end

-- GameAdditions floors. Men's is the right-hand room on the plan (-X), women's is immediately east of it (left on the plan).
local MENS = { x1 = -11.05, x2 = -0.32, z1 = 3.73, z2 = 33.03 } -- rbSWAP: men's moved to +X
local WOMENS = { x1 = -22.78, x2 = -11.50, z1 = 3.73, z2 = 33.03 } -- rbSWAP: women's moved to -X

local DOOR_SEEDS = {
	-- rb5: the two volleyball locker entrances are measured and published by buildLockerEntrances(), not seeded here.
	{ id = "RacGym_SouthToStairs", x = 14.0, z = 49.0, axis = "X", style = "gym" }, -- gym -> West Stairs corridor -> locker rooms
	{ id = "LockerRoom_East", x = 69.4, z = 22.7, axis = "Z" },
	{ id = "AthleticRecovery_South", x = 37.0, z = -17.0, axis = "X" },
}

local function buildLockerRooms()
	if RC.LockerRooms == false then return end
	-- Long walls only. The north wall already has the entrance; do not patch across it.
	local _, hW = patchWall("WomensLocker_West", WOMENS.x1, WOMENS.z1, WOMENS.x1, WOMENS.z2) -- rbSWAP: -X room is now women's
	patchWall("WomensLocker_East", WOMENS.x2, WOMENS.z1, WOMENS.x2, 25.4) -- rb5/rbSWAP: north of 25.4 belongs to the entrance (LockerEntry_*)
	patchWall("MensLocker_East", MENS.x2, MENS.z1, MENS.x2, MENS.z2) -- rbSWAP: +X room is now men's
	tileFloor("MensLocker", MENS.x1, MENS.z1, MENS.x2, MENS.z2)
	tileFloor("WomensLocker", WOMENS.x1, WOMENS.z1, WOMENS.x2, WOMENS.z2)
	ensureCeiling("MensLocker", MENS.x1, MENS.z1, MENS.x2, MENS.z2)
	ensureCeiling("WomensLocker", WOMENS.x1, WOMENS.z1, WOMENS.x2, WOMENS.z2, hW)
	-- Attach points for the rooms the research pass adds (east of the men's locker room, north corridor).
	hook("East_MensLocker", MENS.x2 - 1.5, 15, "Outside the new men's locker room east wall: a new east room would attach here (open a doorway in Wall_MensLocker_East_*).")
	hook("North_WestStairs", -5, 46, "West Stairs corridor north edge, below the RAC Gym south wall.")
	hook("SouthEast_HallwayWest", -20, -26, "Room south of Hallway West (unlabelled on the plan).")
end

---------------------------------------------------------------- NPC auto-open loop
local function startDoorLoop()
	for _, d in ipairs(workspace:GetDescendants()) do
		if d:IsA("Humanoid") then trackHumanoid(d) end
	end
	workspace.DescendantAdded:Connect(function(d)
		if d:IsA("Humanoid") then task.defer(trackHumanoid, d) end
	end)
	local radius = RC.NpcOpenRadius or 9
	local closeAfter = RC.DoorAutoCloseSeconds or 4
	local acc = 0
	RunService.Heartbeat:Connect(function(dt)
		acc += dt
		if acc < 0.15 then return end
		acc = 0
		local now = os.clock()
		for _, door in ipairs(doors) do
			local nearNpc, nearAny = nil, false
			for hrp in pairs(npcRoots) do
				if not hrp.Parent then
					npcRoots[hrp] = nil
				elseif (hrp.Position - door.Center).Magnitude < radius and math.abs(hrp.Position.Y - door.Center.Y) < 8 then
					nearNpc = hrp
					break
				end
			end
			if nearNpc then
				nearAny = true
			else
				for _, pl in ipairs(Players:GetPlayers()) do
					local hrp = pl.Character and pl.Character:FindFirstChild("HumanoidRootPart")
					if hrp and (hrp.Position - door.Center).Magnitude < 6 then nearAny = true break end
				end
			end
			if nearAny then door.LastNear = now end
			if nearNpc and not door.Open and not door.Busy then
				door.ByNpc = true
				task.spawn(door.set, true, nearNpc.Position)
			elseif door.Open and door.ByNpc and not door.Busy and not nearAny and now - door.LastNear > closeAfter then
				task.spawn(door.set, false)
			end
		end
	end)
end



---------------------------------------------------------------- 5. interior finishes (from Gabe's photos)
-- Locker rooms: beige 4" tile wainscot to ~4.5 ft, white paint above, tan tile floor, white drop ceiling
-- with troffers + square diffusers, white fiberglass showers (diamond back wall) with beige tile pillars,
-- grey toilet partitions and a tiled urinal wall. RAC Gym: dark green wall padding, cream pilasters,
-- white diagonal braces, high glass-block clerestory, viewing windows, grey deck, white trusses, duct,
-- round diffusers and linear high-bays. All lights here are off while Config.HorrorLightsOff is true.
local finish = Instance.new("Folder")
finish.Name = "Finish"
finish.Parent = root
local finishParams = RaycastParams.new()
finishParams.FilterType = Enum.RaycastFilterType.Exclude
finishParams.RespectCanCollide = true
local function refreshFinishFilter()
	local ex = { finish, doorFolder }
	for _, m in ipairs(workspace:GetChildren()) do
		if m:IsA("Model") and m:FindFirstChildOfClass("Humanoid") then table.insert(ex, m) end
	end
	finishParams.FilterDescendantsInstances = ex
end
local function fcast(o, d) return workspace:Raycast(o, d, finishParams) end

local COL = {
	TileBeige = Color3.fromRGB(214, 197, 168), TileTan = Color3.fromRGB(181, 158, 122), White = Color3.fromRGB(238, 238, 232),
	Partition = Color3.fromRGB(150, 156, 160), Pad = Color3.fromRGB(18, 70, 48), Cream = Color3.fromRGB(226, 217, 194),
	Deck = Color3.fromRGB(118, 122, 126), Steel = Color3.fromRGB(235, 235, 235), Glass = Color3.fromRGB(205, 222, 232),
	Fixture = Color3.fromRGB(225, 228, 230), Vent = Color3.fromRGB(205, 205, 205),
}
local LIGHTS_ON = false -- rb2: horror mode is pitch black, fixture lights never switch on (was: not Config.HorrorLightsOff)

local function fpart(name, size, cf, color, matName, collide, parent)
	local p = newPart(name, size, cf, color, Enum.Material.SmoothPlastic, parent or finish)
	if matName then setMaterial(p, matName, Enum.Material.SmoothPlastic) end
	p.CanCollide = collide == true
	return p
end

local function fixtureLight(part, face, range, brightness)
	local l = Instance.new("SurfaceLight")
	l.Face = face or Enum.NormalId.Bottom
	l.Range = range or 14
	l.Brightness = brightness or 1.5
	l.Angle = 110
	l.Color = Color3.fromRGB(240, 244, 255)
	l.Enabled = LIGHTS_ON
	l.Parent = part
	return l
end

local function beam(name, a, b, thick, color, parent)
	local len = (b - a).Magnitude
	if len < 0.05 then return end
	return fpart(name, Vector3.new(thick, thick, len), CFrame.lookAt((a + b) / 2, b), color, "Metal", false, parent)
end

-- Walk the inside of a room rectangle; wherever a real wall face is found, call onHit(pos, normal, along, i).
local function scanWalls(rect, y0, step, onHit)
	local sides = {
		{ fixed = rect.z1, axis = "X", out = Vector3.new(0, 0, rect.z1 < rect.z2 and -1 or 1) },
		{ fixed = rect.z2, axis = "X", out = Vector3.new(0, 0, rect.z1 < rect.z2 and 1 or -1) },
		{ fixed = rect.x1, axis = "Z", out = Vector3.new(rect.x1 < rect.x2 and -1 or 1, 0, 0) },
		{ fixed = rect.x2, axis = "Z", out = Vector3.new(rect.x1 < rect.x2 and 1 or -1, 0, 0) },
	}
	local hits = 0
	for si, s in ipairs(sides) do
		local a0 = s.axis == "X" and math.min(rect.x1, rect.x2) or math.min(rect.z1, rect.z2)
		local a1 = s.axis == "X" and math.max(rect.x1, rect.x2) or math.max(rect.z1, rect.z2)
		local i = 0
		for t = a0 + 1.5, a1 - 1.5, step do
			i += 1
			local base = s.axis == "X" and Vector3.new(t, y0 + 2.5, s.fixed) or Vector3.new(s.fixed, y0 + 2.5, t)
			local origin = base - s.out * 3
			local hit = fcast(origin, s.out * 4.8)
			if hit and hit.Normal:Dot(-s.out) > 0.85 and (hit.Instance.Size.Y >= 6 or hit.Instance:IsA("MeshPart")) then
				local along = s.axis == "X" and Vector3.new(1, 0, 0) or Vector3.new(0, 0, 1)
				onHit(Vector3.new(hit.Position.X, y0, hit.Position.Z), hit.Normal, along, i, si)
				hits += 1
			end
		end
	end
	return hits
end

-- layers = { { from, to, color, material, thick } } in studs above the floor
local function lineWalls(id, rect, y0, layers, step, skip)
	step = step or 2
	return scanWalls(rect, y0, step, function(pos, normal, along)
		if skip and skip(pos, normal) then return end -- rb2: keep cubby zones clear
		for li, L in ipairs(layers) do
			local h = L[2] - L[1]
			if h > 0.05 then
				local thick = L[5] or 0.08
				local c = pos + normal * (thick / 2 + 0.02) + Vector3.new(0, L[1] + h / 2, 0)
				fpart(("Liner_%s_%d"):format(id, li), Vector3.new(step + 0.04, h, thick), CFrame.lookAt(c, c + normal), L[3], L[4], false)
			end
		end
	end)
end

local clipBarToLobby -- ceilinggrid1: defined below, after ENTRY
local function dropCeiling(id, rect, y0, h)
	local x0, x1 = math.min(rect.x1, rect.x2), math.max(rect.x1, rect.x2)
	local z0, z1 = math.min(rect.z1, rect.z2), math.max(rect.z1, rect.z2)
	local cx, cz = (x0 + x1) / 2, (z0 + z1) / 2
	local folder = Instance.new("Folder")
	folder.Name = "DropCeiling_" .. id
	folder.Parent = finish
	local tile = fpart("AcousticTile", Vector3.new(x1 - x0 + 1, 0.2, z1 - z0 + 1), CFrame.new(cx, y0 + h + 0.1, cz), COL.White, "Plaster", true, folder)
	tile.CastShadow = true
	local clipLobby = id == "MensLocker" or id == "WomensLocker"
	local function placeBar(x0b, x1b, z0b, z1b, alongX)
		if clipLobby then
			x0b, x1b, z0b, z1b = clipBarToLobby(x0b, x1b, z0b, z1b, alongX)
			if not x0b then return end
		end
		fpart("TBar", Vector3.new(x1b - x0b, 0.08, z1b - z0b), CFrame.new((x0b + x1b) / 2, y0 + h - 0.04, (z0b + z1b) / 2), COL.Fixture, nil, false, folder)
	end
	for x = x0 + 2, x1 - 1, 2 do placeBar(x - 0.05, x + 0.05, z0 - 0.5, z1 + 0.5, false) end
	for z = z0 + 4, z1 - 1, 4 do placeBar(x0 - 0.5, x1 + 0.5, z - 0.05, z + 0.05, true) end
	local n = 0
	for x = x0 + 4, x1 - 3, 8 do
		for z = z0 + 4, z1 - 3, 8 do
			n += 1
			if n % 3 == 0 then
				local v = fpart("DiffuserVent", Vector3.new(1.9, 0.1, 1.9), CFrame.new(x, y0 + h - 0.05, z), COL.Vent, "Metal", false, folder)
				fpart("DiffuserCore", Vector3.new(0.9, 0.12, 0.9), v.CFrame, Color3.fromRGB(150, 150, 150), "Metal", false, folder)
			else
				-- ceilinggrid1: the Z 8 troffers overlapped the west shower TilePillars; shift east by the overlap + 0.1
				local tx = x
				if math.abs(z - 8) < 0.01 and (id == "WomensLocker" or id == "MensLocker") then
					tx = x + 0.37
				end
				local t = fpart("Troffer", Vector3.new(1.9, 0.1, 3.9), CFrame.new(tx, y0 + h - 0.05, z), Color3.fromRGB(205, 210, 214), nil, false, folder)
				-- r2 pitch black: no SurfaceLight on locker-room troffers (creation removed)
			end
		end
	end
end

local function findBack(x, z, dirZ, y0)
	local hit = fcast(Vector3.new(x, y0 + 2.5, z - dirZ * 2), Vector3.new(0, 0, dirZ * 6))
	return hit and hit.Position.Z or nil
end

local function showerRow(id, xa, xb, zGuess, dirZ, count, y0, ceilH, zFixed, opts)
	local zBack = zFixed or findBack((xa + xb) / 2, zGuess, dirZ, y0) -- rb2: zFixed = known back line
	if not zBack then warn("[RacFloor1] showers " .. id .. ": back wall not found, skipped") return end
	local x0, x1 = math.min(xa, xb), math.max(xa, xb)
	local pillar, depth = (opts and opts.pillar) or 0.6, 3.2
	local w = ((x1 - x0) - (count + 1) * pillar) / count
	local folder = Instance.new("Folder")
	folder.Name = "Showers_" .. id
	folder.Parent = finish
	local zc = zBack - dirZ * depth / 2
	for i = 0, count do
		local px = x0 + pillar / 2 + i * (w + pillar)
		-- option c (RAC builder ok): shower tile pillars tile 0..5.0 + cap 5.0..5.2 + paint above (was tile to the ceiling)
		fpart("TilePillar", Vector3.new(pillar, 5.0, depth), CFrame.new(px, y0 + 2.5, zc), COL.TileBeige, "CeramicTiles", true, folder)
		local pcap = fpart("TilePillar_Cap", Vector3.new(pillar, 0.2, depth), CFrame.new(px, y0 + 5.1, zc), Color3.fromRGB(200, 182, 150), "CeramicTiles", false, folder)
		pcall(function() pcap.CanQuery = false end)
		fpart("TilePillar_Paint", Vector3.new(pillar, ceilH - 5.2, depth), CFrame.new(px, y0 + 5.2 + (ceilH - 5.2) / 2, zc), COL.White, "Plaster", true, folder)
	end
	for i = 1, count do
		local sx = x0 + pillar + (i - 1) * (w + pillar) + w / 2
		local back = Vector3.new(sx, y0 + 3.6, zBack - dirZ * 0.1)
		fpart("FiberglassBack", Vector3.new(w, 7.2, 0.15), CFrame.lookAt(back, back - Vector3.new(0, 0, dirZ)), COL.White, "DiamondPlate", false, folder)
		for _, side in ipairs({ -1, 1 }) do
			local sc = Vector3.new(sx + side * (w / 2 - 0.05), y0 + 3.6, zc)
			fpart("FiberglassSide", Vector3.new(0.1, 7.2, depth - 0.1), CFrame.new(sc), COL.White, nil, false, folder)
		end
		fpart("ShowerTray", Vector3.new(w, 0.22, depth - 0.2), CFrame.new(sx, y0 + 0.11, zc), COL.White, nil, true, folder)
		fpart("Drain", Vector3.new(0.4, 0.02, 0.4), CFrame.new(sx, y0 + 0.23, zc), Color3.fromRGB(140, 140, 140), "Metal", false, folder)
		local head = Vector3.new(sx, y0 + 6.6, zBack - dirZ * 0.45)
		fpart("ShowerHead", Vector3.new(0.35, 0.35, 0.6), CFrame.lookAt(head, head - Vector3.new(0, 0.6, dirZ)), Color3.fromRGB(190, 190, 195), "Metal", false, folder)
		fpart("GrabBar", Vector3.new(w * 0.6, 0.12, 0.12), CFrame.new(sx, y0 + 3, zBack - dirZ * 0.35), Color3.fromRGB(190, 190, 195), "Metal", false, folder)
		beam("CurtainRod", Vector3.new(sx - w / 2, y0 + 6.9, zBack - dirZ * depth), Vector3.new(sx + w / 2, y0 + 6.9, zBack - dirZ * depth), 0.1, Color3.fromRGB(190, 190, 195), folder)
		-- rb1 photo upgrade: soap dispenser, handheld hose, corner seat, Mason Volleyball curtain (no lights added)
		local chrome = Color3.fromRGB(190, 190, 195)
		local soapX = sx - (w / 2 - 0.05) + 0.12
		fpart("SoapDispenser", Vector3.new(0.14, 0.75, 0.38), CFrame.new(soapX, y0 + 4.7, zBack - dirZ * 0.8), Color3.fromRGB(28, 28, 28), nil, false, folder)
		fpart("ShowerHose", Vector3.new(0.07, 2.2, 0.07), CFrame.new(sx + 0.45, y0 + 5.0, zBack - dirZ * 0.32), chrome, "Metal", false, folder)
		fpart("HoseWand", Vector3.new(0.16, 0.5, 0.16), CFrame.new(sx + 0.45, y0 + 3.75, zBack - dirZ * 0.36), chrome, "Metal", false, folder)
		fpart("CornerSeat", Vector3.new(1.15, 0.2, 1.0), CFrame.new(sx + w / 2 - 0.68, y0 + 1.55, zBack - dirZ * 0.62), COL.White, nil, false, folder)
		local curtainZ = zBack - dirZ * (depth - 0.1)
		local cw = w * 0.62 -- pulled to one side so the stall stays enterable
		local cxr = sx + (w / 2 - cw / 2 - 0.05)
		local curtain = fpart("MasonCurtain", Vector3.new(cw, 5.7, 0.05), CFrame.new(cxr, y0 + 3.75, curtainZ), Color3.fromRGB(244, 244, 238), "Fabric", false, folder)
		for _, band in ipairs({ { 0.5, Color3.fromRGB(0, 82, 57), 0.34 }, { 0.98, Color3.fromRGB(255, 199, 44), 0.5 }, { 1.6, Color3.fromRGB(0, 82, 57), 0.34 } }) do
			fpart("CurtainBand", Vector3.new(cw, band[3], 0.06), CFrame.new(cxr, y0 + band[1], curtainZ - dirZ * 0.005), band[2], "Fabric", false, folder)
		end
		-- glass enclosure on the open side of the curtain (photo: framed glass stall)
		local glassW = w * 0.32
		local gx = sx - (w / 2 - glassW / 2 - 0.06)
		local glass = fpart("GlassPanel", Vector3.new(glassW, 5.5, 0.06), CFrame.new(gx, y0 + 3.65, curtainZ), Color3.fromRGB(198, 214, 216), "Glass", false, folder)
		glass.Transparency = 0.55
		fpart("GlassFrameTop", Vector3.new(glassW + 0.08, 0.08, 0.1), CFrame.new(gx, y0 + 6.42, curtainZ), chrome, "Metal", false, folder)
		fpart("GlassFrameSide", Vector3.new(0.08, 5.5, 0.1), CFrame.new(gx - glassW / 2, y0 + 3.65, curtainZ), chrome, "Metal", false, folder)
		local gui = Instance.new("SurfaceGui")
		gui.Name = "MasonVolleyball"
		gui.Face = (dirZ > 0) and Enum.NormalId.Front or Enum.NormalId.Back
		gui.LightInfluence = 1 -- never glows in horror darkness
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = 40
		gui.Parent = curtain
		local txt = Instance.new("TextLabel")
		txt.BackgroundTransparency = 1
		txt.Size = UDim2.fromScale(0.9, 0.3)
		txt.Position = UDim2.fromScale(0.05, 0.36)
		txt.Font = Enum.Font.GothamBlack
		txt.TextScaled = true
		txt.TextColor3 = Color3.fromRGB(0, 82, 57)
		txt.Text = "MASON VOLLEYBALL"
		txt.Parent = gui
		-- r2 pitch black: shower RecessedLight + SurfaceLight creation removed
	end
	log(("showers %s: %d stalls"):format(id, count))
end

local function toiletRow(id, xa, xb, zGuess, dirZ, count, y0, withUrinal, zFixed, opts)
	local zBack = zFixed or findBack((xa + xb) / 2, zGuess, dirZ, y0) -- rb2: zFixed = known back line
	if not zBack then warn("[RacFloor1] restroom " .. id .. ": back wall not found, skipped") return end
	local x0, x1 = math.min(xa, xb), math.max(xa, xb)
	local depth = (opts and opts.depth) or 4.6
	local folder = Instance.new("Folder")
	folder.Name = "Restroom_" .. id
	folder.Parent = finish
	local stallsW = withUrinal and (x1 - x0 - 2.6) or (x1 - x0)
	local w = stallsW / count
	local zc = zBack - dirZ * depth / 2
	local zFront = zBack - dirZ * depth
	for i = 0, count do
		local px = x0 + i * w
		fpart("Partition", Vector3.new(0.12, 5.6, depth), CFrame.new(px, y0 + 0.9 + 2.8, zc), COL.Partition, "Metal", true, folder)
	end
	for i = 1, count do
		local sx = x0 + (i - 0.5) * w
		for _, side in ipairs({ -1, 1 }) do
			fpart("Pilaster", Vector3.new(0.55, 5.6, 0.12), CFrame.new(sx + side * (w / 2 - 0.3), y0 + 0.9 + 2.8, zFront), COL.Partition, "Metal", true, folder)
		end
		if not (opts and opts.noDoors) then
			-- stall door left ajar so the aisle stays walkable
			local hinge = Vector3.new(sx - w / 2 + 0.6, y0 + 0.9 + 2.8, zFront)
			local dw = w - 1.2
			local doorCf = CFrame.new(hinge) * CFrame.Angles(0, math.rad(25 * dirZ), 0) * CFrame.new(dw / 2, 0, 0)
			fpart("StallDoor", Vector3.new(dw, 5.6, 0.12), doorCf, COL.Partition, "Metal", false, folder)
		end
		fpart("Toilet", Vector3.new(1.3, 1.4, 2), CFrame.new(sx, y0 + 0.7, zBack - dirZ * 1.2), COL.White, "Marble", true, folder)
		fpart("FlushPipe", Vector3.new(0.15, 1.4, 0.15), CFrame.new(sx, y0 + 2.1, zBack - dirZ * 0.15), Color3.fromRGB(190, 190, 195), "Metal", false, folder)
	end
	-- rb2: chrome headrail across the stall fronts (photo 5)
	fpart("Headrail", Vector3.new(stallsW, 0.14, 0.14), CFrame.new(x0 + stallsW / 2, y0 + 0.9 + 5.6 + 0.07, zFront), Color3.fromRGB(200, 200, 205), "Metal", false, folder)
	if withUrinal then
		local ux = x1 - 1.3
		local wall = Vector3.new(ux, y0 + 3.5, zBack - dirZ * 0.06)
		fpart("UrinalTile", Vector3.new(2.6, 7, 0.1), CFrame.lookAt(wall, wall - Vector3.new(0, 0, dirZ)), COL.TileBeige, "CeramicTiles", false, folder)
		fpart("Urinal", Vector3.new(1.1, 1.8, 0.9), CFrame.new(ux, y0 + 2.4, zBack - dirZ * 0.5), COL.White, "Marble", true, folder)
		fpart("UrinalFlush", Vector3.new(0.15, 1.3, 0.15), CFrame.new(ux, y0 + 4, zBack - dirZ * 0.2), Color3.fromRGB(190, 190, 195), "Metal", false, folder)
		-- rb1 photo upgrade: chrome flush valve body + handle on top of the flush pipe
		fpart("FlushValve", Vector3.new(0.3, 0.55, 0.3), CFrame.new(ux, y0 + 4.35, zBack - dirZ * 0.24), Color3.fromRGB(200, 200, 205), "Metal", false, folder)
		fpart("FlushHandle", Vector3.new(0.5, 0.08, 0.08), CFrame.new(ux + 0.32, y0 + 4.55, zBack - dirZ * 0.24), Color3.fromRGB(200, 200, 205), "Metal", false, folder)
		fpart("AccessPanel", Vector3.new(0.9, 0.9, 0.06), CFrame.new(ux + 0.4, y0 + 5.6, zBack - dirZ * 0.12), COL.TileBeige, "Metal", false, folder)
		fpart("UrinalScreen", Vector3.new(0.12, 4.6, 2.2), CFrame.new(x1 - 2.6, y0 + 0.9 + 2.3, zBack - dirZ * 1.1), COL.Partition, "Metal", true, folder)
	end
	log(("restroom %s: %d stalls%s"):format(id, count, withUrinal and " + urinal" or ""))
end

local function finishLockerRoom(id, rect, wet, skip)
	local cx, cz = (rect.x1 + rect.x2) / 2, (rect.z1 + rect.z2) / 2
	local y0 = floorY(cx, cz)
	local existing = ceilingAbove(cx, cz, y0)
	local ceilH = math.clamp((existing and existing - 0.4) or 10, 8.5, 10.5)
	local hits = lineWalls(id, rect, y0, {
		{ 0, 5.0, COL.TileBeige, "CeramicTiles" }, -- fix7: wainscot ~5 ft (was 4.5)
		{ 5.0, 5.2, Color3.fromRGB(200, 182, 150), "CeramicTiles", 0.14 }, -- bullnose cap (was 4.5..4.7)
		{ 5.2, ceilH, COL.White, "Plaster" },
	}, nil, skip)
	dropCeiling(id, rect, y0, ceilH)
	if wet then
		local ok, err = pcall(wet, y0, ceilH)
		if not ok then warn("[RacFloor1] fixtures " .. id, err) end
	end
	log(("finish %s: %d wall samples lined, ceiling at %.1f"):format(id, hits, ceilH))
end

local function finishGym()
	local gym = findNamed("RAC Gym")
	if not (gym and gym:IsA("Model")) then return end
	local cf, size = gym:GetBoundingBox()
	local cx, cz = cf.Position.X, cf.Position.Z
	local hx, hz = size.X / 2 - 1.5, size.Z / 2 - 1.5
	if math.abs(cf.LookVector.X) > 0.5 then hx, hz = hz, hx end
	local rect = { x1 = cx - hx, x2 = cx + hx, z1 = cz - hz, z2 = cz + hz }
	local y0 = floorY(cx, cz)
	local roof = ceilingAbove(cx, cz, y0) or (cf.Position.Y + size.Y / 2 - y0)
	roof = math.clamp(roof, 14, 60)
	local folder = Instance.new("Folder")
	folder.Name = "GymShell"
	folder.Parent = finish
	-- lower wall padding (dark green), pilasters, braces, clerestory
	local samples = {}
	scanWalls(rect, y0, 4, function(pos, normal, along, i, side)
		local c = pos + normal * 0.2 + Vector3.new(0, 3.2, 0)
		fpart("WallPad", Vector3.new(4.04, 6, 0.35), CFrame.lookAt(c, c + normal), COL.Pad, "Fabric", false, folder)
		samples[side] = samples[side] or {}
		table.insert(samples[side], { pos = pos, normal = normal, along = along, i = i })
	end)
	for side, list in pairs(samples) do
		for k, s in ipairs(list) do
			if s.i % 4 == 0 then
				local pc = s.pos + s.normal * 0.6 + Vector3.new(0, roof / 2, 0)
				fpart("BlockPilaster", Vector3.new(2, roof, 1.2), CFrame.lookAt(pc, pc + s.normal), COL.Cream, "Concrete", false, folder)
				local nxt = list[k + 4]
				if nxt and nxt.i == s.i + 4 then
					local a = s.pos + s.normal * 0.4 + Vector3.new(0, 7, 0)
					local b = nxt.pos + nxt.normal * 0.4 + Vector3.new(0, roof - 5, 0)
					if (s.i / 4) % 2 == 0 then a, b = a + Vector3.new(0, roof - 12, 0), b - Vector3.new(0, roof - 12, 0) end
					beam("DiagonalBrace", a, b, 0.6, COL.Steel, folder)
					local mid = (s.pos + nxt.pos) / 2 + s.normal * 0.08
					local wc = mid + Vector3.new(0, roof - 6, 0)
					fpart("GlassBlockClerestory", Vector3.new((nxt.pos - s.pos).Magnitude * 0.6, 4, 0.12), CFrame.lookAt(wc, wc + s.normal), COL.Glass, "Glass", false, folder).Transparency = 0.25
				end
			end
		end
	end
	-- second-floor viewing windows along the south long side (looks down from the floor-2 corridor)
	local south = samples[1]
	if south and roof > 24 then
		for k, s in ipairs(south) do
			if k % 2 == 0 then
				local wc = s.pos + s.normal * 0.1 + Vector3.new(0, 18, 0)
				fpart("ViewingWindow", Vector3.new(3.6, 5, 0.12), CFrame.lookAt(wc, wc + s.normal), Color3.fromRGB(25, 30, 32), "Glass", false, folder).Transparency = 0.15
				fpart("WindowSill", Vector3.new(4, 0.3, 0.6), CFrame.lookAt(wc - Vector3.new(0, 2.6, 0), wc - Vector3.new(0, 2.6, 0) + s.normal), COL.Steel, "Metal", false, folder)
			end
		end
	end
	-- ceiling: grey deck, white trusses across the short span, big white duct, round diffusers, high-bays
	local x0, x1, z0, z1 = rect.x1, rect.x2, rect.z1, rect.z2
	local top = y0 + roof
	fpart("SteelDeck", Vector3.new(x1 - x0 + 3, 0.3, z1 - z0 + 3), CFrame.new(cx, top - 0.2, cz), COL.Deck, "CorrodedMetal", false, folder)
	for x = x0 + 8, x1 - 4, 16 do
		local t1, t2 = top - 1.5, top - 5
		beam("TrussTop", Vector3.new(x, t1, z0), Vector3.new(x, t1, z1), 0.6, COL.Steel, folder)
		beam("TrussBottom", Vector3.new(x, t2, z0 + 2), Vector3.new(x, t2, z1 - 2), 0.6, COL.Steel, folder)
		local up = true
		for z = z0 + 2, z1 - 6, 4 do
			beam("TrussWeb", Vector3.new(x, up and t2 or t1, z), Vector3.new(x, up and t1 or t2, z + 4), 0.3, COL.Steel, folder)
			up = not up
		end
	end
	local duct = fpart("SupplyDuct", Vector3.new(x1 - x0 - 8, 3, 4), CFrame.new(cx, top - 8, cz), COL.Steel, "Metal", false, folder)
	duct.CastShadow = true
	for x = x0 + 8, x1 - 8, 12 do
		local d = fpart("RoundDiffuser", Vector3.new(0.5, 2.2, 2.2), CFrame.new(x, top - 9.75, cz) * CFrame.Angles(0, 0, math.rad(90)), COL.Vent, "Metal", false, folder)
		d.Shape = Enum.PartType.Cylinder
	end
	for x = x0 + 6, x1 - 4, 12 do
		for z = z0 + 6, z1 - 4, 12 do
			local hb = fpart("LinearHighBay", Vector3.new(0.6, 0.25, 4), CFrame.new(x, top - 6, z), Color3.fromRGB(215, 220, 225), nil, false, folder)
			fixtureLight(hb, Enum.NormalId.Bottom, 40, 2)
		end
	end
	log(("gym shell built, roof %.1f studs"):format(roof))
end

---------------------------------------------------------------- rb2: men's volleyball locker room layout (the -X room)
-- Gabe's walk-through, entrance on the north (+Z) wall, going south (back):
--   1. cubby lockers along both long walls (built by RacDetails; this zone is left completely clear),
--   2. a cream tile wall across the back of the aisle with an open doorway (GM logo goes on it, RacDetails),
--   3. 2 toilet stalls on the left + the urinal on the right wall opposite them,
--   4. 4 showers: 2 on each long wall facing each other across the aisle,
--   5. a small room at the far south end behind a tiled wall with an open doorway.
-- The rows reuse toiletRow/showerRow (built at the origin with a fixed back line, then turned onto the side wall).
local MENS_ROOM_FALLBACK = { w = -11.05, e = -0.32, s = 3.73, n = 33.03 } -- rbSWAP: +X room (GameAdditions WomensLockerRoom.Floor)
local MENS_LOCKER_SOUTH_Z = 10.4 -- women's cubby aisle south edge (kept untouched for buildWomensRoom)
local MENS_CUBBY_SOUTH_Z = 17.3 -- men's cubby aisle south edge; south of this are nook, stalls/urinal, sink, 4 showers, end room
local CUBBY_NORTH_Z = 28.4
local WALL_GAP = 0.12 -- fixtures stand this far off the wall so they never touch the tile liner

local function aabbXZ(part)
	local cf, s = part.CFrame, part.Size
	local ex = math.abs(cf.RightVector.X) * s.X / 2 + math.abs(cf.UpVector.X) * s.Y / 2 + math.abs(cf.LookVector.X) * s.Z / 2
	local ez = math.abs(cf.RightVector.Z) * s.X / 2 + math.abs(cf.UpVector.Z) * s.Y / 2 + math.abs(cf.LookVector.Z) * s.Z / 2
	return cf.X - ex, cf.X + ex, cf.Z - ez, cf.Z + ez
end

local function mapMensRoom()
	local ga = workspace:FindFirstChild("GameAdditions")
	local lr = ga and ga:FindFirstChild("LockerRooms")
	return lr and lr:FindFirstChild("WomensLockerRoom") -- rbSWAP: men's room now uses the +X physical floor
end

local function mensRoomRect()
	local r = { w = MENS_ROOM_FALLBACK.w, e = MENS_ROOM_FALLBACK.e, s = MENS_ROOM_FALLBACK.s, n = MENS_ROOM_FALLBACK.n, src = "fallback numbers" }
	local mr = mapMensRoom()
	local fl = mr and mr:FindFirstChild("Floor")
	if fl and fl:IsA("BasePart") then
		r.w, r.e, r.s, r.n = aabbXZ(fl)
		r.src = "GameAdditions WomensLockerRoom.Floor (rbSWAP +X)"
	end
	r.y0 = floorY((r.w + r.e) / 2, (r.s + r.n) / 2)
	return r
end

local WOMENS_ROOM_FALLBACK = { w = -22.78, e = -11.50, s = 3.73, n = 33.03 } -- rbSWAP: -X room

local function womensRoomRect()
	local r = { w = WOMENS_ROOM_FALLBACK.w, e = WOMENS_ROOM_FALLBACK.e, s = WOMENS_ROOM_FALLBACK.s, n = WOMENS_ROOM_FALLBACK.n, src = "fallback numbers" }
	local ga = workspace:FindFirstChild("GameAdditions")
	local lr = ga and ga:FindFirstChild("LockerRooms")
	local mr = lr and lr:FindFirstChild("MensLockerRoom") -- rbSWAP: women's room now uses the -X physical floor
	local fl = mr and mr:FindFirstChild("Floor")
	if fl and fl:IsA("BasePart") then
		r.w, r.e, r.s, r.n = aabbXZ(fl)
		r.src = "GameAdditions MensLockerRoom.Floor (rbSWAP -X)"
	end
	r.y0 = floorY((r.w + r.e) / 2, (r.s + r.n) / 2)
	return r
end

-- rb3: park (hide for this session only: Transparency 1, no collision/query/touch; never moved or destroyed,
-- tagged ParkedByRacFloor1) EVERY GameAdditions.LockerRooms.* part whose bounding box lies inside the men's
-- room rectangle, whatever it is named (MensLockerRoom, WomensLockerRoom, ParkedLayout...). Kept: the room's
-- Floor and Ceiling slabs and the structural shell walls on the room boundary. Set
-- Config.RacFloor1.ParkMapMensFixtures = false to keep them all.
local function parkPart(p)
	p.Transparency = 1
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	for _, d in ipairs(p:GetDescendants()) do
		if d:IsA("Decal") or d:IsA("Texture") then d.Transparency = 1
		elseif d:IsA("SurfaceGui") or d:IsA("BillboardGui") or d:IsA("Light") then d.Enabled = false end
	end
	p:SetAttribute("ParkedByRacFloor1", true)
end

local function parkMapFixtures(r)
	local ga = workspace:FindFirstChild("GameAdditions")
	local lr = ga and ga:FindFirstChild("LockerRooms")
	if not lr then return 0 end
	-- r2 pitch black: the static GameAdditions locker-room lights (LightPanel SurfaceLights, ShowerDisc and
	-- FridgeGlass PointLights) are removed outright, not just switched off by parkPart.
	do
		local gone = 0
		for _, d in ipairs(lr:GetDescendants()) do
			if d:IsA("Light") then
				local par = d.Parent
				local pos = nil
				if par and par:IsA("BasePart") then pos = par.Position
				elseif par and par:IsA("Attachment") then pos = par.WorldPosition end
				if pos and pos.X >= r.w - 0.35 and pos.X <= r.e + 0.35 and pos.Z >= r.s - 0.35 and pos.Z <= r.n + 0.35 then
					d:Destroy()
					gone += 1
				end
			end
		end
		print(("RACLAYOUT|GALIGHTSREMOVED|room X %.2f..%.2f|removed=%d"):format(r.w, r.e, gone))
	end
	if RC.ParkMapMensFixtures == false then return 0 end
	local n = 0
	local byParent = {}
	for _, p in ipairs(lr:GetDescendants()) do
		if p:IsA("BasePart") then
			local x0, x1, z0, z1 = aabbXZ(p)
			local inside = x0 >= r.w - 0.35 and x1 <= r.e + 0.35 and z0 >= r.s - 0.35 and z1 <= r.n + 0.35
			if inside then
				local ya, yb = p.Position.Y - p.Size.Y / 2, p.Position.Y + p.Size.Y / 2
				local hx, hz = x1 - x0, z1 - z0
				local keep = false
				if p.Name == "Floor" and yb <= r.y0 + 0.3 then keep = true end
				if p.Name == "Ceiling" or (ya > r.y0 + 7.8 and math.min(hx, hz) > 6) then keep = true end
				-- shell wall: tall, long, thin, lying on one of the room's boundary lines
				if (yb - ya) >= 6 and math.max(hx, hz) >= 4 and math.min(hx, hz) <= 1.0 then
					local cx, cz = (x0 + x1) / 2, (z0 + z1) / 2
					if (hx <= 1.0 and (math.abs(cx - r.w) <= 0.6 or math.abs(cx - r.e) <= 0.6))
						or (hz <= 1.0 and (math.abs(cz - r.s) <= 0.6 or math.abs(cz - r.n) <= 0.6)) then
						keep = true
					end
				end
				if not keep and not p:GetAttribute("ParkedByRacFloor1") then
					parkPart(p)
					n += 1
					local key = p.Parent and p.Parent.Name or "?"
					byParent[key] = (byParent[key] or 0) + 1
				end
			end
		end
	end
	local parts = {}
	for k, v in pairs(byParent) do table.insert(parts, k .. "=" .. v) end
	table.sort(parts)
	print(("RACLAYOUT|PARKED|count=%d|%s"):format(n, table.concat(parts, ",")))
	return n
end

-- The map's old tall lockers sit inside both volleyball rooms and block the new cubbies.
local function parkTourLockers(r)
	local tour = workspace:FindFirstChild("RAC_Tour")
	if not tour then return 0 end
	local n = 0
	local xLo, xHi = math.min(r.w, r.e) - 0.8, math.max(r.w, r.e) + 0.8
	local zLo, zHi = math.min(r.s, r.n) - 0.8, math.max(r.s, r.n) + 0.8
	for _, c in ipairs(tour:GetChildren()) do
		if string.find(string.lower(c.Name), "locker", 1, true) then
			local pos = nil
			if c:IsA("Model") then
				local ok, cf = pcall(function() return c:GetPivot() end)
				if ok and typeof(cf) == "CFrame" then pos = cf.Position end
			elseif c:IsA("BasePart") then
				pos = c.Position
			end
			if pos and pos.X > xLo and pos.X < xHi and pos.Z > zLo and pos.Z < zHi and pos.Y < r.y0 + 12 then
				local list = {}
				if c:IsA("BasePart") then table.insert(list, c) end
				for _, p in ipairs(c:GetDescendants()) do
					if p:IsA("BasePart") then table.insert(list, p) end
				end
				for _, p in ipairs(list) do
					if not p:GetAttribute("ParkedByRacFloor1") then
						parkPart(p)
						n += 1
					end
				end
			end
		end
	end
	if n > 0 then print(("RACLAYOUT|PARKEDTOUR|%d"):format(n)) end
	return n
end

-- rb3: every Wall_ piece we build must sit on the room's real wall line, never inside the men's room.
-- A piece that reaches into the room is pushed out through the nearest wall line; it is hidden instead if
-- that would not clear the room. Also reports anything of ours within 2 studs inward of the long walls in
-- the cubby aisle (Z 17.95..33.03), where the cubby banks go.
local function clearMensWallPieces(r)
	local moved, hidden = 0, 0
	for _, p in ipairs(root:GetDescendants()) do
		if p:IsA("BasePart") and (string.sub(p.Name, 1, 5) == "Wall_" or string.sub(p.Name, 1, 5) == "Jamb_" or string.sub(p.Name, 1, 11) == "DoorHeader_") then
			local x0, x1, _, _, z0, z1 = rb3Aabb(p)
			local insideRoom = x1 > r.w + 0.05 and x0 < r.e - 0.05 and z1 > r.s + 0.05 and z0 < r.n - 0.05
			if insideRoom then
				local cx, cz = (x0 + x1) / 2, (z0 + z1) / 2
				local opts = {
					{ d = math.abs(cx - r.w), v = Vector3.new(r.w - x1 - 0.02, 0, 0) },
					{ d = math.abs(cx - r.e), v = Vector3.new(r.e - x0 + 0.02, 0, 0) },
					{ d = math.abs(cz - r.s), v = Vector3.new(0, 0, r.s - z1 - 0.02) },
					{ d = math.abs(cz - r.n), v = Vector3.new(0, 0, r.n - z0 + 0.02) },
				}
				table.sort(opts, function(a, b) return a.d < b.d end)
				local before = p.Position
				p.CFrame = p.CFrame + opts[1].v
				moved += 1
				print(("RACLAYOUT|WALLMOVED|%s|from %.2f,%.2f|to %.2f,%.2f"):format(p.Name, before.X, before.Z, p.Position.X, p.Position.Z))
			end
		end
	end
	local intruders = 0
	local ours = root:GetDescendants() -- includes Finish
	for _, p in ipairs(ours) do
		if p:IsA("BasePart") and p.Transparency < 1 then
			local x0, x1, ya, yb, z0, z1 = rb3Aabb(p)
			if z1 > MENS_LOCKER_SOUTH_Z and z0 < CUBBY_NORTH_Z and yb > r.y0 + 0.3 and ya < r.y0 + 7.5 then
				local inWest = x1 > r.w + 0.05 and x0 < r.w + 2
				local inEast = x0 < r.e - 0.05 and x1 > r.e - 2
				if (inWest or inEast) and x1 > r.w and x0 < r.e then
					intruders += 1
					print(("RACLAYOUT|AISLEINTRUDER|%s|%.2f..%.2f, Z %.2f..%.2f"):format(p:GetFullName(), x0, x1, z0, z1))
				end
			end
		end
	end
	print(("RACLAYOUT|WALLS|moved=%d|hidden=%d|aisleIntruders=%d"):format(moved, hidden, intruders))
end

-- Prefer real wall faces found near the floor edges (within 1.5 studs); otherwise keep the floor edge.
local function measureMensWalls(r)
	local y = r.y0 + 2.5
	local cx = (r.w + r.e) / 2
	local function face(origin, dir, axis, want, edge)
		local hit = fcast(origin, dir)
		if hit and hit.Normal:Dot(-dir.Unit) > 0.85 and (hit.Instance.Size.Y >= 5 or hit.Instance:IsA("MeshPart")) then
			local v = axis == "X" and hit.Position.X or hit.Position.Z
			if math.abs(v - edge) <= 1.5 then return v end
		end
		return nil
	end
	local ws, es = {}, {}
	for _, z in ipairs({ 9, 15, 26 }) do
		local wv = face(Vector3.new(cx, y, z), Vector3.new(-12, 0, 0), "X", -1, r.w)
		local ev = face(Vector3.new(cx, y, z), Vector3.new(12, 0, 0), "X", 1, r.e)
		if wv then table.insert(ws, wv) end
		if ev then table.insert(es, ev) end
	end
	local sv = face(Vector3.new(cx, y, r.s + 4), Vector3.new(0, 0, -8), "Z", -1, r.s)
	if #ws > 0 then table.sort(ws); r.w = ws[math.ceil(#ws / 2)]; r.wallW = true end
	if #es > 0 then table.sort(es); r.e = es[math.ceil(#es / 2)]; r.wallE = true end
	if sv then r.s = sv; r.wallS = true end
end

local function moveFolder(folder, T)
	if not folder then return end
	for _, p in ipairs(folder:GetDescendants()) do
		if p:IsA("BasePart") then p.CFrame = T * p.CFrame end
	end
end

-- kind "shower" | "toilet": an X-oriented row is built at the origin, then turned so its back is on the
-- west (side = -1) or east (side = 1) wall and it runs from zA to zB.
local function sideWallRow(kind, id, side, zA, zB, r, y0, ceilH, count, opts)
	local len = zB - zA
	local folderName
	if kind == "shower" then
		showerRow(id, 0, len, 0, 1, count, y0, ceilH, 0, opts)
		folderName = "Showers_" .. id
	else
		toiletRow(id, 0, len, 0, 1, count, y0, false, 0, opts)
		folderName = "Restroom_" .. id
	end
	local wallX = side < 0 and (r.w + WALL_GAP) or (r.e - WALL_GAP)
	local T = CFrame.new(wallX, 0, (zA + zB) / 2) * CFrame.Angles(0, side < 0 and -math.pi / 2 or math.pi / 2, 0) * CFrame.new(-len / 2, 0, 0)
	local folder = finish:FindFirstChild(folderName)
	moveFolder(folder, T)
	return folder
end

local function wallUrinal(folder, wallPoint, inward, y0)
	local f = CFrame.lookAt(wallPoint, wallPoint + inward) -- local -Z points into the room
	local chrome = Color3.fromRGB(200, 200, 205)
	local function at(x, y, z) return f * CFrame.new(x, y, z) end
	fpart("UrinalTile", Vector3.new(2.6, 6.5, 0.1), at(0, 3.25, -0.06), COL.TileBeige, "CeramicTiles", false, folder)
	fpart("Urinal", Vector3.new(1.1, 1.8, 0.9), at(0, 2.4, -0.5), COL.White, "Marble", true, folder)
	fpart("UrinalFlush", Vector3.new(0.15, 1.3, 0.15), at(0, 4, -0.2), chrome, "Metal", false, folder)
	fpart("FlushValve", Vector3.new(0.3, 0.55, 0.3), at(0, 4.35, -0.24), chrome, "Metal", false, folder)
	fpart("FlushHandle", Vector3.new(0.5, 0.08, 0.08), at(0.32, 4.55, -0.24), chrome, "Metal", false, folder)
	fpart("UrinalScreen", Vector3.new(0.12, 4.6, 2.2), at(-1.45, 3.2, -1.1), COL.Partition, "Metal", true, folder)
end

local function tiledWall(name, x0, x1, zc, thick, y0, ceilH, folder)
	if x1 - x0 < 0.2 then return end
	local cx = (x0 + x1) / 2
	-- option c (RAC builder ok): tile 0..5.0 + cap 5.0..5.2 (was tile 0..4.7, paint from 4.7)
	fpart(name .. "_Tile", Vector3.new(x1 - x0, 5.0, thick), CFrame.new(cx, y0 + 2.5, zc), COL.TileBeige, "CeramicTiles", true, folder)
	local cap = fpart(name .. "_Cap", Vector3.new(x1 - x0, 0.2, thick), CFrame.new(cx, y0 + 5.1, zc), Color3.fromRGB(200, 182, 150), "CeramicTiles", false, folder)
	cap.CanQuery = false
	fpart(name .. "_Paint", Vector3.new(x1 - x0, ceilH - 5.2, thick), CFrame.new(cx, y0 + 5.2 + (ceilH - 5.2) / 2, zc), COL.White, "Plaster", true, folder)
end

local mensLayout -- rect + zones, read by the cubby-zone report

-- Photos: from the cubby aisle you look straight at the showers. Two stalls on the west wall
-- (right hand as you walk in from the north). No dividing wall across the aisle.
local function layoutShowerEnd(r, y0, ceilH, tag)
	local zA = r.s + 0.5
	local zB = math.min(r.s + 6.0, MENS_LOCKER_SOUTH_Z - 0.3)
	if zB - zA >= 4.2 then
		sideWallRow("shower", tag, -1, zA, zB, r, y0, ceilH, 2, { noLight = true }) -- womens-south: no RecessedLight/SurfaceLight
	end
	return zA, zB
end

local function buildMensSink(folder, wallX, zCenter, y0, side)
	-- rbSWAP: side = 1 for east wall (+X, projects -X into room, default); side = -1 for west wall (-X, projects +X)
	local dir = -(side or 1)
	local chrome = Color3.fromRGB(200, 200, 205)
	local counterW, counterD = 2.0, 1.4
	local cx = wallX + dir * (counterD / 2)
	fpart("SinkBase", Vector3.new(counterD - 0.1, 2.5, counterW - 0.1), CFrame.new(cx - dir * 0.05, y0 + 1.25, zCenter), Color3.fromRGB(186, 152, 108), "Wood", true, folder)
	fpart("SinkCounter", Vector3.new(counterD, 0.16, counterW), CFrame.new(cx, y0 + 2.58, zCenter), Color3.fromRGB(230, 220, 196), "Marble", true, folder)
	fpart("SinkBasin", Vector3.new(1.0, 0.12, 1.2), CFrame.new(cx + dir * 0.02, y0 + 2.64, zCenter), COL.White, "Marble", false, folder)
	fpart("SinkFaucet", Vector3.new(0.12, 0.65, 0.12), CFrame.new(wallX + dir * 0.18, y0 + 2.98, zCenter), chrome, "Metal", false, folder)
	fpart("SinkSpout", Vector3.new(0.42, 0.10, 0.10), CFrame.new(wallX + dir * 0.38, y0 + 3.22, zCenter), chrome, "Metal", false, folder)
	fpart("SinkHandle", Vector3.new(0.08, 0.08, 0.44), CFrame.new(wallX + dir * 0.18, y0 + 3.12, zCenter), chrome, "Metal", false, folder)
	fpart("SinkMirrorFrame", Vector3.new(0.06, 2.4, 2.1), CFrame.new(wallX + dir * 0.03, y0 + 4.85, zCenter), Color3.fromRGB(60, 64, 68), "Metal", false, folder)
	local mirror = fpart("SinkMirror", Vector3.new(0.04, 2.2, 1.9), CFrame.new(wallX + dir * 0.06, y0 + 4.85, zCenter), Color3.fromRGB(185, 200, 210), "Glass", false, folder)
	mirror.Reflectance = 0.5
end

local function layoutMensRoom(r, y0, ceilH)
	local W, E = r.w + WALL_GAP, r.e - WALL_GAP
	local cx = (r.w + r.e) / 2
	local ENTRY_W = 4.2 -- >= 4 studs clear for pathfinding
	local Z = {
		aisleWall = MENS_CUBBY_SOUTH_Z,
		nookN = 17.12, nookS = 15.20,
		stallN = 15.20, stallS = 10.80,
		urinalZ = 14.30,
		sinkZ = 11.80,
		showerN = 10.65, showerS = 6.05,
		endWall = 5.90,
	}

	-- 2. rbSWAP: mirrored across X for +X room (entrance on west wall): nook on east (+X / outer) wall
	local nook = Instance.new("Folder")
	nook.Name = "MensLocker_LeftNook"
	nook.Parent = finish
	tiledWall("NookWallN", E - 2.8, E, Z.nookN, 0.24, y0, ceilH, nook)
	local benchX, benchZ = E - 0.75, (Z.nookS + Z.nookN) / 2
	fpart("NookBenchSeat", Vector3.new(1.3, 0.14, 1.4), CFrame.new(benchX, y0 + 1.50, benchZ), Color3.fromRGB(186, 148, 100), "Wood", true, nook)
	fpart("NookBenchLeg1", Vector3.new(1.1, 1.43, 0.14), CFrame.new(benchX, y0 + 0.72, benchZ - 0.52), Color3.fromRGB(80, 84, 88), "Metal", true, nook)
	fpart("NookBenchLeg2", Vector3.new(1.1, 1.43, 0.14), CFrame.new(benchX, y0 + 0.72, benchZ + 0.52), Color3.fromRGB(80, 84, 88), "Metal", true, nook)

	-- 3. rbSWAP: 2 toilet stalls on the east (+X) wall + urinal across on the west (-X) wall
	sideWallRow("toilet", "MensStalls", 1, Z.stallS, Z.stallN, r, y0, ceilH, 2, { noDoors = true, depth = 4.2 })
	local wet = Instance.new("Folder")
	wet.Name = "MensLocker_Urinal"
	wet.Parent = finish
	wallUrinal(wet, Vector3.new(W, y0, Z.urinalZ), Vector3.new(1, 0, 0), y0)

	-- 4. rbSWAP: sink + mirror on the west (-X) wall
	local sinkFolder = Instance.new("Folder")
	sinkFolder.Name = "MensLocker_Sink"
	sinkFolder.Parent = finish
	buildMensSink(sinkFolder, W, Z.sinkZ, y0, -1)

	-- 5. 4 showers: 2 west + 2 east matching (MASON VOLLEYBALL curtains, hoses, seats; no new lights)
	sideWallRow("shower", "MensWest", -1, Z.showerS, Z.showerN, r, y0, ceilH, 2, { noLight = true, pillar = 0.35 })
	sideWallRow("shower", "MensEast", 1, Z.showerS, Z.showerN, r, y0, ceilH, 2, { noLight = true, pillar = 0.35 })

	-- 6. small enclosed room at the very south end behind a tiled wall with a 4.2-stud open entry
	local endRoom = Instance.new("Folder")
	endRoom.Name = "MensLocker_EndRoom"
	endRoom.Parent = finish
	local th = 0.24
	local depth = Z.endWall - th / 2 - r.s
	if depth >= 1.4 then
		tiledWall("EndWallW", W, cx - ENTRY_W / 2, Z.endWall, th, y0, ceilH, endRoom)
		tiledWall("EndWallE", cx + ENTRY_W / 2, E, Z.endWall, th, y0, ceilH, endRoom)
		if ceilH > 7.6 then
			fpart("EndWallHeader", Vector3.new(ENTRY_W, ceilH - 7.5, th), CFrame.new(cx, y0 + 7.5 + (ceilH - 7.5) / 2, Z.endWall), COL.White, "Plaster", true, endRoom)
		end
		local sz = r.s + WALL_GAP + 0.42
		local shx = E - 0.20 - 1.50 -- rbSWAP: mirrored to east (+X) side of end room, clear of the 4.2 centre doorway
		for _, sy in ipairs({ 0.5, 2.0, 3.5, 5.0 }) do
			fpart("Shelf", Vector3.new(3.0, 0.08, 0.8), CFrame.new(shx, y0 + sy, sz), Color3.fromRGB(170, 172, 176), "Metal", true, endRoom)
		end
		for _, px in ipairs({ -1.45, 1.45 }) do
			for _, pz2 in ipairs({ -0.36, 0.36 }) do
				fpart("ShelfPost", Vector3.new(0.1, 5.6, 0.1), CFrame.new(shx + px, y0 + 2.8, sz + pz2), Color3.fromRGB(150, 152, 156), "Metal", false, endRoom)
			end
		end
	end

	mensLayout = {
		r = r,
		Z = Z,
		ceilH = ceilH,
		doorW = ENTRY_W,
		cx = cx,
	}
end

-- Diagnostics: report new men's parts that intersect RAC_Tour._Collision or the men's tile liner.
local function reportMensOverlaps()
	local inc = {}
	local tour = workspace:FindFirstChild("RAC_Tour")
	local col = tour and tour:FindFirstChild("_Collision")
	if col then table.insert(inc, col) end
	for _, c in ipairs(finish:GetChildren()) do
		if string.sub(c.Name, 1, 17) == "Liner_MensLocker_" then table.insert(inc, c) end
	end
	if #inc == 0 then return 0 end
	local op = OverlapParams.new()
	op.FilterType = Enum.RaycastFilterType.Include
	op.FilterDescendantsInstances = inc
	op.RespectCanCollide = false
	local n = 0
	for _, fname in ipairs({ "MensLocker_LeftNook", "MensLocker_AisleWall", "Restroom_MensStalls", "MensLocker_Urinal", "MensLocker_Sink", "Showers_MensWest", "Showers_MensEast", "MensLocker_EndRoom" }) do
		local f = finish:FindFirstChild(fname)
		if f then
			for _, p in ipairs(f:GetDescendants()) do
				if p:IsA("BasePart") then
					for _, h in ipairs(workspace:GetPartsInPart(p, op)) do
						n += 1
						print(("RACLAYOUT|overlap|%s.%s|%s"):format(fname, p.Name, h:GetFullName()))
					end
				end
			end
		end
	end
	return n
end

local function buildMensRoom()
	local r = mensRoomRect()
	local parked = parkMapFixtures(r) + parkTourLockers(r)
	refreshFinishFilter()
	measureMensWalls(r)
	clearMensWallPieces(r)
	print(("RACLAYOUT|MENSROOM|src=%s|W=%.2f%s|E=%.2f%s|S=%.2f%s|N=%.2f|floorY=%.2f|parkedMapProps=%d"):format(
		r.src, r.w, r.wallW and "(wall)" or "(edge)", r.e, r.wallE and "(wall)" or "(edge)", r.s, r.wallS and "(wall)" or "(edge)", r.n, r.y0, parked))
	finishLockerRoom("MensLocker", { x1 = r.e, x2 = r.w, z1 = r.s, z2 = r.n }, function(y0, ceilH)
		layoutMensRoom(r, y0, ceilH)
	end, function()
		return true -- rb3: no Liner_MensLocker_* anywhere in the men's room (our tile/cream walls replace them)
	end)
	-- the cubby zone for RacDetails: both long walls from the zone's south edge up to the entrance wall
	local north = math.min(r.n - 3.6, CUBBY_NORTH_Z)
	local minX, maxX, minZ, maxZ = r.w, r.e, MENS_CUBBY_SOUTH_Z, north
	workspace:SetAttribute("RacMensCubbyZoneMin", Vector3.new(minX, r.y0, minZ))
	workspace:SetAttribute("RacMensCubbyZoneMax", Vector3.new(maxX, r.y0, maxZ))
	print(("RACLAYOUT|CUBBYZONE|minX=%.2f|maxX=%.2f|minZ=%.2f|maxZ=%.2f|entrance=north(+Z)|clearStrip=3 per long wall"):format(minX, maxX, minZ, maxZ))
	if mensLayout then
		local Z = mensLayout.Z
		print(("RACLAYOUT|ZONES|aisle wall Z %.2f, doorway X %.2f..%.2f|stalls Z %.1f..%.1f (east) + urinal (west)|showers Z %.1f..%.1f (2 west + 2 east)|end wall Z %.1f|end room Z %.1f..%.1f|ceiling %.1f"):format(
			Z.aisleWall, mensLayout.cx - mensLayout.doorW / 2, mensLayout.cx + mensLayout.doorW / 2, Z.stallS, Z.stallN, Z.showerS, Z.showerN, Z.endWall, r.s, Z.endWall, mensLayout.ceilH))
	end
	print(("RACLAYOUT|overlaps=%d"):format(reportMensOverlaps()))
end

---------------------------------------------------------------- womens-south: women's VB locker room south end (RAC builder ok)
-- Same south-end layout as the men's room (layoutMensRoom) on the +X floor, WITHOUT the urinal:
--   nook on the west (-X) wall just south of the cubbies (same side as the men's nook; the men's nook is not touched),
--   2 toilet stalls on the west wall, sink + mirror on the east wall,
--   4 showers (2 west + 2 east, no lights), and the small end room behind a tiled wall with a 4.2-stud open entry.
-- Built with the same helpers as the men's (sideWallRow, buildMensSink, tiledWall); every folder gets a Womens name.
local WOMENS_CUBBY_SOUTH_Z = 13.4 -- r2 width: women's cubby aisle south edge (RacDetails WVB bankZ starts 13.50, cubbies ~1.6 wide)

local function layoutWomensSouth(r, y0, ceilH)
	local W, E = r.w + WALL_GAP, r.e - WALL_GAP
	local cx = (r.w + r.e) / 2
	local ENTRY_W = 4.2
	-- r2 width: bands tightened along Z so the cubbies can start at 13.50 (>= 1.6 wide, 9 per wall):
	-- end room 4.00..5.55, showers 5.70..9.15, stalls 9.30..12.90 (1.80 each), slim nook 12.90..13.40
	local Z = {
		nookN = 13.40, nookS = 12.90,
		stallN = 12.90, stallS = 9.30,
		sinkZ = 11.10,
		showerN = 9.15, showerS = 5.70,
		endWall = 5.55,
	}

	-- 1. small nook on the west (-X) wall, just south of the cubbies (mirrors the men's placement logic)
	local nook = Instance.new("Folder")
	nook.Name = "WomensLocker_LeftNook"
	nook.Parent = finish
	tiledWall("NookWallN", W, W + 2.8, Z.nookN, 0.24, y0, ceilH, nook)
	local benchX, benchZ = W + 0.75, (Z.nookS + Z.nookN) / 2
	-- r2 width: bench shortened along Z to fit the slim nook (0.50)
	fpart("NookBenchSeat", Vector3.new(1.3, 0.14, 0.42), CFrame.new(benchX, y0 + 1.50, benchZ), Color3.fromRGB(186, 148, 100), "Wood", true, nook)
	fpart("NookBenchLeg1", Vector3.new(1.1, 1.43, 0.1), CFrame.new(benchX, y0 + 0.72, benchZ - 0.15), Color3.fromRGB(80, 84, 88), "Metal", true, nook)
	fpart("NookBenchLeg2", Vector3.new(1.1, 1.43, 0.1), CFrame.new(benchX, y0 + 0.72, benchZ + 0.15), Color3.fromRGB(80, 84, 88), "Metal", true, nook)

	-- 2. 2 toilet stalls on the west wall (no urinal in the women's room)
	sideWallRow("toilet", "WomensStalls", -1, Z.stallS, Z.stallN, r, y0, ceilH, 2, { noDoors = true, depth = 4.2 })

	-- 3. sink + mirror on the east wall
	local sinkFolder = Instance.new("Folder")
	sinkFolder.Name = "WomensLocker_Sink"
	sinkFolder.Parent = finish
	buildMensSink(sinkFolder, E, Z.sinkZ, y0)

	-- 4. 4 showers: 2 west + 2 east, no lights
	sideWallRow("shower", "WomensWest", -1, Z.showerS, Z.showerN, r, y0, ceilH, 2, { noLight = true, pillar = 0.35 })
	sideWallRow("shower", "WomensEast", 1, Z.showerS, Z.showerN, r, y0, ceilH, 2, { noLight = true, pillar = 0.35 })

	-- 5. small enclosed room at the very south end
	local endRoom = Instance.new("Folder")
	endRoom.Name = "WomensLocker_EndRoom"
	endRoom.Parent = finish
	local th = 0.24
	local depth = Z.endWall - th / 2 - r.s
	if depth >= 1.4 then
		tiledWall("EndWallW", W, cx - ENTRY_W / 2, Z.endWall, th, y0, ceilH, endRoom)
		tiledWall("EndWallE", cx + ENTRY_W / 2, E, Z.endWall, th, y0, ceilH, endRoom)
		if ceilH > 7.6 then
			fpart("EndWallHeader", Vector3.new(ENTRY_W, ceilH - 7.5, th), CFrame.new(cx, y0 + 7.5 + (ceilH - 7.5) / 2, Z.endWall), COL.White, "Plaster", true, endRoom)
		end
		local sz = r.s + WALL_GAP + 0.42
		local shx = W + 0.20 + 1.65
		for _, sy in ipairs({ 0.5, 2.0, 3.5, 5.0 }) do
			fpart("Shelf", Vector3.new(3.3, 0.08, 0.8), CFrame.new(shx, y0 + sy, sz), Color3.fromRGB(170, 172, 176), "Metal", true, endRoom)
		end
		for _, px in ipairs({ -1.60, 1.60 }) do
			for _, pz2 in ipairs({ -0.36, 0.36 }) do
				fpart("ShelfPost", Vector3.new(0.1, 5.6, 0.1), CFrame.new(shx + px, y0 + 2.8, sz + pz2), Color3.fromRGB(150, 152, 156), "Metal", false, endRoom)
			end
		end
	end
end

-- fix7: RAC builder ok. Remove the 14 static RAC_Tour._Lights SurfaceLights in the two VB locker rooms.
-- Each is matched on its exact parent name AND the parent part position inside the locker-room bounds,
-- so no other _Lights part is touched. Only the SurfaceLight is destroyed; the invisible marker part stays.
local TOUR_LOCKER_LIGHT_NAMES = {
	RectLight156 = true, RectLight157 = true, RectLight158 = true, RectLight159 = true, RectLight160 = true, RectLight161 = true, -- men's
	RectLight140 = true, RectLight141 = true, RectLight154 = true, RectLight155 = true, -- women's
	RectLight162 = true, RectLight163 = true, RectLight164_135 = true, RectLight165 = true, -- women's
}
local function removeTourLockerLights()
	local tour = workspace:FindFirstChild("RAC_Tour") or workspace:WaitForChild("RAC_Tour", 20)
	local folder = tour and (tour:FindFirstChild("_Lights") or tour:WaitForChild("_Lights", 10))
	local removed = 0
	if folder then
		for _, p in ipairs(folder:GetChildren()) do
			if TOUR_LOCKER_LIGHT_NAMES[p.Name] and p:IsA("BasePart") then
				local pos = p.Position
				local inMen = pos.X >= -22.9 and pos.X <= -11.4
				local inWomen = pos.X >= -11.2 and pos.X <= -0.2
				if (inMen or inWomen) and pos.Y >= -1 and pos.Y <= 11.5 and pos.Z >= 3.5 and pos.Z <= 33.2 then
					for _, l in ipairs(p:GetChildren()) do
						if l:IsA("SurfaceLight") then
							l:Destroy()
							removed += 1
						end
					end
				end
			end
		end
	elseif not tour then
		warn("[RacFloor1] fix7: Workspace.RAC_Tour not found, tour locker lights left as they are")
	end
	print(("RACLAYOUT|TOURLIGHTSREMOVED|removed=%d"):format(removed))
end

-- Census for Play verification: counts what was actually built in each locker room, plus every Light (enabled or
-- not, including on parked/invisible parts) and Neon part inside either room or the entry lobby.
local function lockerSouthCensus(rw, ceilH)
	local function kids(name)
		return finish:FindFirstChild(name)
	end
	local function countNamed(folderName, prefix)
		local f = kids(folderName)
		local n = 0
		if f then
			for _, c in ipairs(f:GetChildren()) do
				if string.sub(c.Name, 1, #prefix) == prefix then n += 1 end
			end
		end
		return n
	end
	local function yn(b) return b and 1 or 0 end
	local wStalls = countNamed("Restroom_WomensStalls", "Toilet")
	local wShow = countNamed("Showers_WomensWest", "ShowerTray") + countNamed("Showers_WomensEast", "ShowerTray")
	local wNook = kids("WomensLocker_LeftNook") ~= nil
	local wEnd = kids("WomensLocker_EndRoom") ~= nil and countNamed("WomensLocker_EndRoom", "EndWall") > 0
	local wUrinal = countNamed("WomensLocker_Urinal", "Urinal") + countNamed("Restroom_WomensStalls", "Urinal")
	local mStalls = countNamed("Restroom_MensStalls", "Toilet")
	local mShow = countNamed("Showers_MensWest", "ShowerTray") + countNamed("Showers_MensEast", "ShowerTray")
	local mNook = kids("MensLocker_LeftNook") ~= nil
	local mEnd = kids("MensLocker_EndRoom") ~= nil and countNamed("MensLocker_EndRoom", "EndWall") > 0
	local lights, neon, lightsOn, names = 0, 0, 0, {}
	local x0, x1, z0, z1 = -23.3, 0.2, 3.3, 33.8
	for _, inst in ipairs(workspace:GetDescendants()) do
		local pos = nil
		if inst:IsA("Light") then
			local par = inst.Parent
			if par and par:IsA("BasePart") then pos = par.Position
			elseif par and par:IsA("Attachment") then pos = par.WorldPosition end
		elseif inst:IsA("BasePart") and inst.Material == Enum.Material.Neon then
			pos = inst.Position
		end
		if pos and pos.X >= x0 and pos.X <= x1 and pos.Z >= z0 and pos.Z <= z1 and pos.Y > -2 and pos.Y < 12 then
			if inst:IsA("Light") then
				lights += 1
				if inst.Enabled then lightsOn += 1 end
			else
				neon += 1
			end
			if #names < 6 then table.insert(names, inst:GetFullName()) end
		end
	end
	print(("RACLAYOUT|WOMENSSOUTH|stalls=%d|showers=%d|nook=%d|endRoom=%d|urinal=%d|sink=%d|cubbySouthZ=%.2f|room X %.2f..%.2f Z %.2f..%.2f|ceiling %.1f"):format(
		wStalls, wShow, yn(wNook), yn(wEnd), wUrinal, yn(kids("WomensLocker_Sink") ~= nil), WOMENS_CUBBY_SOUTH_Z, rw.w, rw.e, rw.s, rw.n, ceilH or 0))
	print(("RACLAYOUT|MENSSOUTH|stalls=%d|showers=%d|nook=%d|endRoom=%d"):format(mStalls, mShow, yn(mNook), yn(mEnd)))
	print(("RACLAYOUT|LOCKERLIGHTS|lights=%d|lightsEnabled=%d|neon=%d|%s"):format(lights, lightsOn, neon, #names > 0 and table.concat(names, "; ") or "-"))
end

local function buildWomensRoom()
	local r = womensRoomRect()
	local parked = parkMapFixtures(r) + parkTourLockers(r)
	refreshFinishFilter()
	measureMensWalls(r)
	print(("RACLAYOUT|WOMENSROOM|src=%s|W=%.2f|E=%.2f|S=%.2f|N=%.2f|floorY=%.2f|parked=%d"):format(
		r.src, r.w, r.e, r.s, r.n, r.y0, parked))
	local wCeil = nil
	finishLockerRoom("WomensLocker", { x1 = r.e, x2 = r.w, z1 = r.s, z2 = r.n }, function(y0, ceilH)
		wCeil = ceilH
		layoutWomensSouth(r, y0, ceilH) -- womens-south: was layoutShowerEnd (2 west showers only)
	end, function()
		return true
	end)
	local north = math.min(r.n - 3.6, CUBBY_NORTH_Z)
	workspace:SetAttribute("RacWomensCubbyZoneMin", Vector3.new(r.w, r.y0, WOMENS_CUBBY_SOUTH_Z))
	workspace:SetAttribute("RacWomensCubbyZoneMax", Vector3.new(r.e, r.y0, north))
	print(("RACLAYOUT|WOMENSCUBBY|minX=%.2f|maxX=%.2f|minZ=%.2f|maxZ=%.2f"):format(r.w, r.e, WOMENS_CUBBY_SOUTH_Z, north))
	local okT, errT = pcall(removeTourLockerLights) -- fix7: before the census so LOCKERLIGHTS can read 0
	if not okT then warn("[RacFloor1] tour locker light removal failed:", errT) end
	local okC, errC = pcall(lockerSouthCensus, r, wCeil)
	if not okC then warn("[RacFloor1] locker south census failed:", errC) end
end

---------------------------------------------------------------- rb10: stray map doors in the volleyball locker rooms
-- Gabe (Dec 16, 6:56/6:57 PM): extra doors in and around the locker rooms can be removed. The old GameAdditions
-- bay doors (MensBayDoor / WomensBayDoor at Z 25.28, with BayJamb / BayJambB / BayHeader / HallSign) and the old
-- stall doors (MensStallDoor / WomensStallDoor / ParkedLayout.WomensStallDoorB) carry "Door" in their names, so
-- Doors.server.lua (JayDoors) adopts them and puts a "Door / Open" prompt on them (seen over METCALF #11).
-- They are moved to ServerStorage (runtime only, nothing destroyed), which also takes their prompts away, and
-- JayDoors cannot adopt what is not in Workspace. The bay opening itself stays open: it is the walkway between
-- the cubby aisle and the north entry, and no wall is left with a hole. The keypad entry doors
-- (MVB_LockerEntry / WVB_LockerEntry, built by RacDetails) are never touched.
local STRAY_DOORS = {
	MensBayDoor = true, WomensBayDoor = true, BayJamb = true, BayJambB = true, BayHeader = true, HallSign = true,
	MensStallDoor = true, WomensStallDoor = true, WomensStallDoorB = true,
}
local function strayDoorStore()
	local f = ServerStorage:FindFirstChild("RacFloor1StrayDoors")
	if not f then
		f = Instance.new("Folder")
		f.Name = "RacFloor1StrayDoors"
		f.Parent = ServerStorage
	end
	return f
end
local function inLockerArea(p)
	local q = p.Position
	return q.X > -26 and q.X < 1.5 and q.Z > 0 and q.Z < 36 and q.Y > -4 and q.Y < 16
end
local function removeStrayDoors(pass)
	local ga = workspace:FindFirstChild("GameAdditions")
	local lr = ga and ga:FindFirstChild("LockerRooms")
	if not lr then return 0 end
	local moved, prompts = {}, 0
	for _, p in ipairs(lr:GetDescendants()) do
		if p:IsA("BasePart") and STRAY_DOORS[p.Name] and inLockerArea(p) then
			for _, d in ipairs(p:GetDescendants()) do
				if d:IsA("ProximityPrompt") then prompts += 1 end
			end
			parkPart(p)
			p.Parent = strayDoorStore()
			table.insert(moved, p.Name)
		end
	end
	-- any other "Door / Open" prompt left inside the locker rooms, except the two keypad entry doors
	local swept = 0
	for _, d in ipairs(workspace:GetDescendants()) do
		if d:IsA("ProximityPrompt") then
			local host = d.Parent
			local pos = host and (host:IsA("BasePart") and host.Position or (host:IsA("Attachment") and host.WorldPosition)) or nil
			if pos and pos.X > -26 and pos.X < 1.5 and pos.Z > 0 and pos.Z < 36 and pos.Y > -4 and pos.Y < 16 then
				local keep = false
				local cur = d
				while cur and cur ~= workspace do
					if cur.Name == "MVB_LockerEntry" or cur.Name == "WVB_LockerEntry" then keep = true break end
					cur = cur.Parent
				end
				if not keep and (d.Name == "DoorPrompt" or d.ObjectText == "Door") then
					print(("RACLAYOUT|STRAYPROMPT|%s|%s|%.2f,%.2f,%.2f"):format(d:GetFullName(), d.ObjectText, pos.X, pos.Y, pos.Z))
					d:Destroy()
					swept += 1
				end
			end
		end
	end
	if #moved > 0 or swept > 0 or pass == 1 then
		table.sort(moved)
		print(("RACLAYOUT|STRAYDOORS|pass %d|moved=%d|promptsOnThem=%d|sweptPrompts=%d|%s"):format(pass, #moved, prompts, swept, table.concat(moved, ",")))
	end
	return #moved
end

---------------------------------------------------------------- rb11: the orange building door beside the men's entry
-- Gabe (Dec 16, 7:10 PM, rb10 playtest): the orange wooden door in a thin dark frame is still there, "part of the
-- building and not labeled as a door". rb10 moved 13 old GameAdditions doors, so this one is not a GameAdditions
-- part. The log dumps list no separate door-sized part there, so it is most likely geometry inside the big
-- RAC_Tour.rear_bathrooms_uvd_5 meshes. The map's old collision for it is still there, disabled:
-- RAC_Tour._Collision_Disabled_LockerV2 (leaf 2.07 x 5.14 ajar ~30 deg at -15.69, 32.34 on the men's side, and
-- -3.90, 32.40 on the women's side), in an old doorway in the wall plane X ~ -14.9 (men's) / -4.7 (women's).
-- This pass logs every part near both entry doors (material, colour, transparency) so the next Play confirms it.
local function rb11ScanEntries()
	local spots = { { "mens", Vector3.new(-13.05, 3.5, 30.25) }, { "womens", Vector3.new(-6.37, 3.5, 30.25) } }
	local R = 7
	local rows = {}
	for _, p in ipairs(workspace:GetDescendants()) do
		if p:IsA("BasePart") then
			local x0, x1, ya, yb, z0, z1 = rb3Aabb(p)
			for _, s in ipairs(spots) do
				local c = s[2]
				local dx = math.max(x0 - c.X, 0, c.X - x1)
				local dz = math.max(z0 - c.Z, 0, c.Z - z1)
				local dy = math.max(ya - (c.Y + 6), 0, (c.Y - 6) - yb)
				if dx <= R and dz <= R and dy <= 0 then
					local d = math.sqrt(dx * dx + dz * dz)
					local col = p.Color
					local extra = ""
					if p:IsA("MeshPart") then extra = " mesh=" .. tostring(p.MeshId) .. " tex=" .. tostring(p.TextureID) end
					local kids = {}
					for _, ch in ipairs(p:GetChildren()) do
						if ch:IsA("Decal") or ch:IsA("Texture") then table.insert(kids, ch.ClassName .. ":" .. tostring(ch.Texture))
						elseif ch:IsA("SurfaceAppearance") then table.insert(kids, "SurfaceAppearance") end
					end
					if #kids > 0 then extra ..= " " .. table.concat(kids, ",") end
					table.insert(rows, { d = d, line = ("RACLAYOUT|ENTRYSCAN|%s|%.1f|%s|%s|%.2f,%.2f,%.2f|%.2f,%.2f,%.2f|yaw %.0f|%s|%d,%d,%d|transp %.2f|%s%s"):format(
						s[1], d, p:GetFullName(), p.ClassName, p.Position.X, p.Position.Y, p.Position.Z,
						p.Size.X, p.Size.Y, p.Size.Z, math.deg(math.atan2(-p.CFrame.LookVector.X, -p.CFrame.LookVector.Z)),
						p.Material.Name, math.floor(col.R * 255 + 0.5), math.floor(col.G * 255 + 0.5), math.floor(col.B * 255 + 0.5),
						p.Transparency, p.CanCollide and "collide" or "nocollide", extra) })
					break
				end
			end
		end
	end
	table.sort(rows, function(a, b) return a.d < b.d end)
	for _, r in ipairs(rows) do print(r.line) end
	print(("RACLAYOUT|ENTRYSCAN|END|%d parts within %d studs of the two entry doors"):format(#rows, R))
end

---------------------------------------------------------------- rb12: remove the old orange door + dark frame (mesh surgery)
-- Gabe (Dec 16, 7:18 PM): no cover panels, the old door stands where the player walks, so it has to go. Evidence:
-- the old door sits in RAC_Tour.rear_bathrooms_uvd_5. Its pieces __s1__c0 and __s2__c0 are the only map parts
-- here that are exactly door height (Y 0.07..5.31 / 0.07..5.23, walls are 8.72). Their outer bounds line up on all
-- four sides with the five old door leaves in RAC_Tour._Collision(_Disabled_LockerV2): the men's (-15.69, 32.34)
-- and women's (-3.90, 32.40) leaves inside the volleyball rooms, plus three closed doors elsewhere (-25.50, 33.58),
-- (0.58, 3.95) and (-3.74, -2.89). So each piece holds every leaf (or every frame) of those five doors, and hiding
-- a whole piece would also delete the three other doors. Instead each piece's mesh is loaded as an EditableMesh,
-- only the triangles that lie entirely inside the two small door zones below are deleted, and the edited mesh is
-- put back on the same part with MeshPart:ApplyMesh (same CFrame, size, colour, material, texture). If ApplyMesh
-- is refused, an edited copy replaces the piece and the original goes to ServerStorage.RacFloor1StrayDoors.
-- Nothing collides there today (both pieces and the old leaf collision are CanCollide false), so player, Dan and
-- Jay walking is unchanged; the area just shows open floor. Every step is logged as RACLAYOUT|OLDDOOR|...
-- If the mesh cannot be loaded (permissions), the fallback hides both pieces and rebuilds the three other doors
-- from their collision boxes as plain parts (logged). RB12_FALLBACK = false keeps the pieces untouched instead.
local AssetService = game:GetService("AssetService")
local RB12_FALLBACK = true
local RB12_PIECES = {
	{ tag = "s1", name = "rear_bathrooms_uvd__s1__c0", pos = Vector3.new(-12.99, 2.69, 15.34), size = Vector3.new(27.24, 5.24, 36.55) },
	{ tag = "s2", name = "rear_bathrooms_uvd__s2__c0", pos = Vector3.new(-12.97, 2.65, 15.34), size = Vector3.new(27.11, 5.16, 36.47) },
}
-- world zones (Y up to 5.7) holding only the old leaf + frame: men's leaf X -16.68..-14.70 Z 31.64..33.04 and frame
-- at X ~-14.7 Z 29.6..32.2; women's leaf X -4.86..-2.94 Z 31.63..33.17 and frame at X ~-4.7 Z 29.4..32.0
local RB12_ZONES = {
	{ id = "mens", x0 = -16.95, x1 = -14.40, z0 = 29.35, z1 = 33.25 },
	{ id = "womens", x0 = -5.15, x1 = -2.65, z0 = 29.20, z1 = 33.30 },
}
local RB12_YMAX = 5.7
-- the three other doors in the same pieces (closed, their collision stays in RAC_Tour._Collision); fallback only
local RB12_KEEP_DOORS = {
	{ id = "CorridorWest", c = Vector3.new(-25.50, 2.65, 33.58), w = 2.07, h = 5.14, yaw = 0 },
	{ id = "EastBack", c = Vector3.new(0.58, 2.64, 3.95), w = 2.07, h = 5.14, yaw = -90.2 },
	{ id = "SouthDouble", c = Vector3.new(-3.74, 2.65, -2.89), w = 4.48, h = 5.14, yaw = -0.1 },
}

local function rb12FindPiece(spec)
	local tour = workspace:FindFirstChild("RAC_Tour")
	if not tour then return nil end
	for _, m in ipairs(tour:GetChildren()) do
		if string.sub(m.Name, 1, 20) == "rear_bathrooms_uvd_5" then
			local p = m:FindFirstChild(spec.name)
			if p and p:IsA("MeshPart") and (p.Position - spec.pos).Magnitude < 0.06 and (p.Size - spec.size).Magnitude < 0.06 then
				return p
			end
		end
	end
	return nil
end

local function rb12LoadMesh(part)
	local errs = {}
	local tries = {
		-- FixedSize = false: meshes loaded from an asset are fixed-size by default and faces could not be removed
		function() return AssetService:CreateEditableMeshAsync(part.MeshContent, { FixedSize = false }) end,
		function() return AssetService:CreateEditableMeshAsync(Content.fromUri(part.MeshId), { FixedSize = false }) end,
	}
	for i, f in ipairs(tries) do
		local ok, em = pcall(f)
		if ok and em then return em, nil end
		table.insert(errs, ("try%d: %s"):format(i, tostring(em)))
	end
	return nil, table.concat(errs, " / ")
end

local function rb12Bounds(em, list)
	local mn = Vector3.new(math.huge, math.huge, math.huge)
	local mx = -mn
	for i, v in ipairs(list) do
		local p = em:GetPosition(v)
		mn = mn:Min(p)
		mx = mx:Max(p)
		if i % 20000 == 0 then task.wait() end
	end
	return mn, mx
end

local function rb12Inside(w, z)
	return w.X >= z.x0 and w.X <= z.x1 and w.Z >= z.z0 and w.Z <= z.z1 and w.Y <= RB12_YMAX
end

-- returns true when the piece was replaced by the edited copy
local function rb12Surgery(spec, part, store)
	print(("RACLAYOUT|OLDDOOR|%s|piece|%s|%s|%d,%d,%d|transp %.2f|tex %s|mesh %s"):format(spec.tag, part:GetFullName(),
		part.Material.Name, math.floor(part.Color.R * 255 + 0.5), math.floor(part.Color.G * 255 + 0.5), math.floor(part.Color.B * 255 + 0.5),
		part.Transparency, tostring(part.TextureID), tostring(part.MeshId)))
	local em, err = rb12LoadMesh(part)
	if not em then
		print(("RACLAYOUT|OLDDOOR|%s|meshload failed|%s"):format(spec.tag, tostring(err)))
		return false
	end
	local verts = em:GetVertices()
	local faces = em:GetFaces()
	local mn, mx = rb12Bounds(em, verts)
	local c, s = (mn + mx) / 2, mx - mn
	local scale = Vector3.new(s.X > 1e-6 and part.Size.X / s.X or 1, s.Y > 1e-6 and part.Size.Y / s.Y or 1, s.Z > 1e-6 and part.Size.Z / s.Z or 1)
	local cf = part.CFrame
	local function world(v) return cf:PointToWorldSpace((em:GetPosition(v) - c) * scale) end
	print(("RACLAYOUT|OLDDOOR|%s|mesh|verts %d|faces %d|meshsize %.2f,%.2f,%.2f|partsize %.2f,%.2f,%.2f"):format(
		spec.tag, #verts, #faces, s.X, s.Y, s.Z, part.Size.X, part.Size.Y, part.Size.Z))
	-- evidence: every connected piece of geometry in this mesh, as a world box (vertices merged by position)
	local uf, key = {}, {}
	local function find(a)
		local r = a
		while uf[r] ~= r do r = uf[r] end
		while uf[a] ~= r do local n = uf[a]; uf[a] = r; a = n end
		return r
	end
	local function join(a, b)
		local ra, rb = find(a), find(b)
		if ra ~= rb then uf[ra] = rb end
	end
	local wpos = {}
	for i, v in ipairs(verts) do
		uf[v] = v
		local w = world(v)
		wpos[v] = w
		local k = ("%.3f,%.3f,%.3f"):format(w.X, w.Y, w.Z)
		if key[k] then join(v, key[k]) else key[k] = v end
		if i % 20000 == 0 then task.wait() end
	end
	local zoneFaces, zoneBox = {}, {}
	for _, z in ipairs(RB12_ZONES) do zoneFaces[z.id] = {} end
	for i, f in ipairs(faces) do
		local fv = em:GetFaceVertices(f)
		for j = 2, #fv do join(fv[1], fv[j]) end
		for _, z in ipairs(RB12_ZONES) do
			local all = #fv > 0
			for _, v in ipairs(fv) do
				if not rb12Inside(wpos[v], z) then all = false break end
			end
			if all then
				table.insert(zoneFaces[z.id], f)
				local b = zoneBox[z.id]
				for _, v in ipairs(fv) do
					local w = wpos[v]
					if b then b[1] = b[1]:Min(w); b[2] = b[2]:Max(w) else b = { w, w }; zoneBox[z.id] = b end
				end
				break
			end
		end
		if i % 20000 == 0 then task.wait() end
	end
	local comps = {}
	for _, f in ipairs(faces) do
		local fv = em:GetFaceVertices(f)
		local r = find(fv[1])
		local cb = comps[r]
		if not cb then cb = { n = 0, lo = wpos[fv[1]], hi = wpos[fv[1]] }; comps[r] = cb end
		cb.n += 1
		for _, v in ipairs(fv) do cb.lo = cb.lo:Min(wpos[v]); cb.hi = cb.hi:Max(wpos[v]) end
	end
	local list = {}
	for _, cb in pairs(comps) do table.insert(list, cb) end
	table.sort(list, function(a, b) return a.lo.X + a.lo.Z < b.lo.X + b.lo.Z end)
	print(("RACLAYOUT|OLDDOOR|%s|components %d"):format(spec.tag, #list))
	for i, cb in ipairs(list) do
		if i > 120 then print(("RACLAYOUT|OLDDOOR|%s|comp|... %d more"):format(spec.tag, #list - 120)) break end
		print(("RACLAYOUT|OLDDOOR|%s|comp|%d|faces %d|x %.2f..%.2f|y %.2f..%.2f|z %.2f..%.2f"):format(
			spec.tag, i, cb.n, cb.lo.X, cb.hi.X, cb.lo.Y, cb.hi.Y, cb.lo.Z, cb.hi.Z))
	end
	local total = 0
	for _, z in ipairs(RB12_ZONES) do
		local b = zoneBox[z.id]
		total += #zoneFaces[z.id]
		if b then
			print(("RACLAYOUT|OLDDOOR|%s|zone %s|remove %d faces|x %.2f..%.2f|y %.2f..%.2f|z %.2f..%.2f"):format(
				spec.tag, z.id, #zoneFaces[z.id], b[1].X, b[2].X, b[1].Y, b[2].Y, b[1].Z, b[2].Z))
		else
			print(("RACLAYOUT|OLDDOOR|%s|zone %s|nothing of this piece there"):format(spec.tag, z.id))
		end
	end
	if total == 0 then return true end -- nothing to cut: the piece stays as it is
	for _, z in ipairs(RB12_ZONES) do
		for _, f in ipairs(zoneFaces[z.id]) do em:RemoveFace(f) end
	end
	pcall(function() em:RemoveUnused() end)
	local rmn, rmx = rb12Bounds(em, em:GetVertices())
	local moved = (rmn - mn).Magnitude > 1e-4 or (rmx - mx).Magnitude > 1e-4
	local okP, np = pcall(function()
		return AssetService:CreateMeshPartAsync(Content.fromObject(em), { CollisionFidelity = part.CollisionFidelity, RenderFidelity = part.RenderFidelity })
	end)
	if not okP or not np then
		okP, np = pcall(function() return AssetService:CreateMeshPartAsync(Content.fromObject(em)) end)
	end
	if not okP or not np then
		print(("RACLAYOUT|OLDDOOR|%s|meshpart failed|%s"):format(spec.tag, tostring(np)))
		return false
	end
	-- ApplyMesh also copies TextureContent from the source, so give the source the original texture first
	pcall(function() np.TextureContent = part.TextureContent end)
	pcall(function() np.TextureID = part.TextureID end)
	local newSize = (rmx - rmn) * scale
	local newCf = cf * CFrame.new(((rmn + rmx) / 2 - c) * scale)
	local okA, errA = pcall(function() part:ApplyMesh(np) end)
	if okA then
		-- same part, same colour, material, texture, children and CFrame; only its mesh lost the door triangles
		if moved then
			part.Size = newSize
			part.CFrame = newCf
		end
		part:SetAttribute("RacFloor1OldDoorsCut", total)
		np:Destroy()
		print(("RACLAYOUT|OLDDOOR|%s|cut in place (ApplyMesh)|%d faces removed|bounds %s|size %.2f,%.2f,%.2f|tex %s"):format(
			spec.tag, total, moved and "changed" or "unchanged", part.Size.X, part.Size.Y, part.Size.Z, tostring(part.TextureID)))
		return true
	end
	print(("RACLAYOUT|OLDDOOR|%s|ApplyMesh failed (%s), swapping in an edited copy"):format(spec.tag, tostring(errA)))
	np.Name = part.Name
	np.Anchored = true
	np.Size = newSize
	np.CFrame = newCf
	np.Color = part.Color
	np.Material = part.Material
	pcall(function() np.MaterialVariant = part.MaterialVariant end)
	np.Reflectance = part.Reflectance
	np.Transparency = part.Transparency
	np.CastShadow = part.CastShadow
	np.CanCollide = false
	np.CanQuery = false
	np.CanTouch = false
	for _, ch in ipairs(part:GetChildren()) do
		if not ch:IsA("BaseScript") then
			local okC, cl = pcall(function() return ch:Clone() end)
			if okC and cl then cl.Parent = np end
		end
	end
	np:SetAttribute("RacFloor1EditedFrom", part:GetFullName())
	np.Parent = part.Parent
	parkPart(part)
	part.Parent = store
	print(("RACLAYOUT|OLDDOOR|%s|replaced|%d faces removed|new size %.2f,%.2f,%.2f at %.2f,%.2f,%.2f|tex %s|original -> %s"):format(
		spec.tag, total, np.Size.X, np.Size.Y, np.Size.Z, np.Position.X, np.Position.Y, np.Position.Z, tostring(np.TextureID), store:GetFullName()))
	return true
end

local function rb12RebuildKeptDoors()
	local folder = Instance.new("Folder")
	folder.Name = "OldDoorRebuild"
	folder.Parent = root
	local wood, frame = Color3.fromRGB(176, 122, 64), Color3.fromRGB(58, 56, 54)
	for _, d in ipairs(RB12_KEEP_DOORS) do
		local base = CFrame.new(d.c) * CFrame.Angles(0, math.rad(d.yaw), 0)
		local y0 = d.c.Y - d.h / 2
		local parts = {
			{ "OldDoorLeaf_" .. d.id, Vector3.new(d.w, d.h, 0.15), base, wood, Enum.Material.Wood },
			{ "OldDoorJambL_" .. d.id, Vector3.new(0.12, d.h + 0.12, 0.5), base * CFrame.new(-d.w / 2 - 0.06, 0.06, 0), frame, Enum.Material.Metal },
			{ "OldDoorJambR_" .. d.id, Vector3.new(0.12, d.h + 0.12, 0.5), base * CFrame.new(d.w / 2 + 0.06, 0.06, 0), frame, Enum.Material.Metal },
			{ "OldDoorHead_" .. d.id, Vector3.new(d.w + 0.24, 0.12, 0.5), base * CFrame.new(0, d.h / 2 + 0.06, 0), frame, Enum.Material.Metal },
		}
		for _, q in ipairs(parts) do
			local p = newPart(q[1], q[2], q[3], q[4], q[5], folder)
			p.CanCollide = false -- the map's own collision box for this door stays in RAC_Tour._Collision
			p.CanQuery = false
			p.CanTouch = false
			print(("RACLAYOUT|OLDDOOR|rebuilt|%s|%.2f,%.2f,%.2f|%.2f,%.2f,%.2f|yaw %.1f|bottom %.2f"):format(
				q[1], p.Position.X, p.Position.Y, p.Position.Z, q[2].X, q[2].Y, q[2].Z, d.yaw, y0))
		end
	end
end

local function rb12RemoveOldDoors()
	local store = strayDoorStore()
	local found, failed = {}, {}
	for _, spec in ipairs(RB12_PIECES) do
		local part = rb12FindPiece(spec)
		if not part then
			print(("RACLAYOUT|OLDDOOR|%s|skip|%s not found at its logged spot"):format(spec.tag, spec.name))
		else
			table.insert(found, { spec = spec, part = part })
			local ok, res = pcall(rb12Surgery, spec, part, store)
			if not ok then print(("RACLAYOUT|OLDDOOR|%s|surgery error|%s"):format(spec.tag, tostring(res))) end
			if not ok or not res then table.insert(failed, { spec = spec, part = part }) end
		end
	end
	if #failed == 0 then
		print(("RACLAYOUT|OLDDOOR|DONE|method=surgery|pieces %d"):format(#found))
		return
	end
	if not RB12_FALLBACK then
		print(("RACLAYOUT|OLDDOOR|DONE|method=none|%d piece(s) left as they are (RB12_FALLBACK off)"):format(#failed))
		return
	end
	-- fallback: hide whole pieces that could not be edited, then rebuild the three other doors
	for _, f in ipairs(failed) do
		if f.part.Parent ~= store then
			parkPart(f.part)
			f.part.Parent = store
			print(("RACLAYOUT|OLDDOOR|%s|hidden whole piece -> %s"):format(f.spec.tag, store:GetFullName()))
		end
	end
	rb12RebuildKeptDoors()
	print(("RACLAYOUT|OLDDOOR|DONE|method=fallback|hidden %d piece(s)|rebuilt %d doors"):format(#failed, #RB12_KEEP_DOORS))
end

local function buildFinishes()
	if RC.Finishes == false then return end
	refreshFinishFilter()
	-- rb2: swap undone. Men's = the -X room (laid out by buildMensRoom), women's = the +X room (no urinal).
	local okM, errM = pcall(buildMensRoom)
	if not okM then warn("[RacFloor1] men's locker room layout failed:", errM) end
	local okW, errW = pcall(buildWomensRoom)
	if not okW then warn("[RacFloor1] women's locker room layout failed:", errW) end
	local ok, err = pcall(finishGym)
	if not ok then warn("[RacFloor1] gym shell", err) end
	-- black out the gym's own high lights too (they sit above the floor-1 height band)
	local gym = findNamed("RAC Gym")
	if gym and gym:IsA("Model") and Config.HorrorLightsOff then
		local cf, size = gym:GetBoundingBox()
		local r = math.max(size.X, size.Z) / 2
		gymRegionRef.rect = { x0 = cf.X - r, x1 = cf.X + r, z0 = cf.Z - r, z1 = cf.Z + r, top = cf.Y + size.Y / 2 + 2 }
		local H = Config.HorrorLighting or {}
		for _, d in ipairs(gym:GetDescendants()) do darken(d, H) end
		for _, d in ipairs(finish:GetDescendants()) do darken(d, H) end
	end
end

---------------------------------------------------------------- one-shot geometry report (Config.RacFloor1.DebugDump)
local function racTourSummary()
	local lines = { "RACGEO2|BEGIN" }
	local function add(t) table.insert(lines, t) end -- rb2: no cap (the old 1200-line cap filled up with CHILD lines, so NAMED/FLOOR/LOCKER never printed)
	local function bb(inst)
		if inst:IsA("Model") then local cf, sz = inst:GetBoundingBox(); return cf, sz end
		if inst:IsA("BasePart") then return inst.CFrame, inst.Size end
		local ok, cf, sz = pcall(function() local a, b = inst:GetBoundingBox(); return a, b end)
		if ok and cf then return cf, sz end
		return nil, nil
	end
	local tour = workspace:FindFirstChild("RAC_Tour")
	if tour then
		local cf, sz = bb(tour)
		if cf then add(("TOUR|%s|center %.2f,%.2f,%.2f|size %.2f,%.2f,%.2f"):format(tour.ClassName, cf.X, cf.Y, cf.Z, sz.X, sz.Y, sz.Z)) end
		for _, c in ipairs(tour:GetChildren()) do
			local ccf, csz = bb(c)
			if ccf then add(("CHILD|%s|%s|center %.2f,%.2f,%.2f|size %.2f,%.2f,%.2f"):format(c.ClassName, c.Name, ccf.X, ccf.Y, ccf.Z, csz.X, csz.Y, csz.Z)) end
		end
	else
		add("TOUR|missing Workspace.RAC_Tour")
	end
	do -- QA3 section ADD
	local okSec, errSec = pcall(function()
	local ga = workspace:FindFirstChild("GameAdditions")
	if ga then
		for _, c in ipairs(ga:GetDescendants()) do
			if c:IsA("Model") or c:IsA("Folder") then
				local ccf, csz = bb(c)
				if ccf then add(("ADD|%s|center %.2f,%.2f,%.2f|size %.2f,%.2f,%.2f"):format(c:GetFullName(), ccf.X, ccf.Y, ccf.Z, csz.X, csz.Y, csz.Z)) end
			end
		end
	end
	end)
	if not okSec then add("RACGEO2|SECTION ADD failed: " .. tostring(errSec)) end
	end
	task.wait()
	do -- QA3 section NAMED
	local okSec, errSec = pcall(function()
	-- named rooms / gym / lockers anywhere in Workspace (models, folders, parts)
	for _, d in ipairs(workspace:GetDescendants()) do
		local n = string.lower(d.Name)
		if (d:IsA("Model") or d:IsA("Folder")) and (string.find(n, "locker", 1, true) or string.find(n, "gym", 1, true) or string.find(n, "shower", 1, true) or string.find(n, "women", 1, true) or string.find(n, "restroom", 1, true)) and not d:IsDescendantOf(root) then
			local ccf, csz = bb(d)
			if ccf then add(("NAMED|%s|%s|center %.2f,%.2f,%.2f|size %.2f,%.2f,%.2f"):format(d.ClassName, d:GetFullName(), ccf.X, ccf.Y, ccf.Z, csz.X, csz.Y, csz.Z)) end
		end
	end
	end)
	if not okSec then add("RACGEO2|SECTION NAMED failed: " .. tostring(errSec)) end
	end
	task.wait()
	do -- QA3 section FLOOR
	local okSec, errSec = pcall(function()
	-- floor height samples on a grid across floor 1 (downward ray from Y 8)
	local rp = RaycastParams.new()
	rp.FilterType = Enum.RaycastFilterType.Exclude
	rp.FilterDescendantsInstances = { root }
	for x = -40, 160, 10 do
		local row = {}
		for z = -120, 140, 10 do
			local hit = workspace:Raycast(Vector3.new(x, 8, z), Vector3.new(0, -30, 0), rp)
			table.insert(row, hit and string.format("%d:%.2f", z, hit.Position.Y) or string.format("%d:--", z))
		end
		add(("FLOOR|x=%d|%s"):format(x, table.concat(row, " ")))
	end
	end)
	if not okSec then add("RACGEO2|SECTION FLOOR failed: " .. tostring(errSec)) end
	end
	task.wait()
	do -- QA3 section LOCKER
	local okSec, errSec = pcall(function()
	-- locker-room rectangles from the plan: parts standing there (walls)
	for _, rc in ipairs({ { "MENS", MENS }, { "WOMENS", WOMENS } }) do
		local R = rc[2]
		local x0, x1 = math.min(R.x1, R.x2) - 3, math.max(R.x1, R.x2) + 3
		local z0, z1 = math.min(R.z1, R.z2) - 3, math.max(R.z1, R.z2) + 3
		local n = 0
		for _, p in ipairs(workspace:GetDescendants()) do
			if p:IsA("BasePart") and not p:IsDescendantOf(root) then
				local q, sz = p.Position, p.Size
				if q.X > x0 and q.X < x1 and q.Z > z0 and q.Z < z1 and q.Y > -3 and q.Y < 16 and sz.Magnitude > 3 then
					n += 1
					local _, yaw = p.CFrame:ToOrientation()
					add(("LOCKER|%s|%s|%.2f,%.2f,%.2f|%.2f,%.2f,%.2f|yaw %.0f|%s"):format(rc[1], p:GetFullName(), q.X, q.Y, q.Z, sz.X, sz.Y, sz.Z, math.deg(yaw), p.CanCollide and "collide" or "nocollide"))
				end
			end
		end
	end
	end)
	if not okSec then add("RACGEO2|SECTION LOCKER failed: " .. tostring(errSec)) end
	end
	task.wait()
	table.insert(lines, "RACGEO2|END")
	-- QA3: Studio's log cuts long multi-line print()s, which dropped the ADD/NAMED/FLOOR/LOCKER lines.
	-- Print one line per call, in small batches, so every line reaches the log.
	for i, l in ipairs(lines) do
		print(l)
		if i % 25 == 0 then task.wait() end
	end
end

local function geometryReport()
	local lines = { "RACGEO|BEGIN" }
	local function add(s) table.insert(lines, s) end -- rb2: no line cap
	local okC, errC = pcall(function()
		local gym = findNamed("RAC Gym")
		if gym then
			local cf, size = (gym:IsA("Model") and gym:GetBoundingBox()) or gym.CFrame, (gym:IsA("Model") and select(2, gym:GetBoundingBox())) or gym.Size
			add(("GYM|%s|%s|%.1f,%.1f,%.1f|%.1f,%.1f,%.1f"):format(gym.ClassName, gym:GetFullName(), cf.X, cf.Y, cf.Z, size.X, size.Y, size.Z))
		end
		for _, p in ipairs(workspace:GetDescendants()) do
			if p:IsA("BasePart") and not p:IsDescendantOf(root) then
				local pos, s = p.Position, p.Size
				local lname = string.lower(p:GetFullName())
				local near = pos.X > -45 and pos.X < 35 and pos.Z > -8 and pos.Z < 56 and pos.Y > -3 and pos.Y < 16
				if (near and s.Magnitude > 2) or (string.find(lname, "door", 1, true) and pos.Y < 16 and pos.Y > -3) then
					local rx, ry, rz = p.CFrame:ToOrientation()
					add(("P|%s|%s|%.2f,%.2f,%.2f|%.2f,%.2f,%.2f|%.1f,%.1f,%.1f|%d"):format(p.ClassName, p:GetFullName(), pos.X, pos.Y, pos.Z, s.X, s.Y, s.Z, math.deg(rx), math.deg(ry), math.deg(rz), p.CanCollide and 1 or 0))
				end
			end
		end
	end)
	if not okC then add("RACGEO|collect failed: " .. tostring(errC)) end
	add(("RACGEO|COUNT|%d"):format(#lines - 1))
	table.insert(lines, "RACGEO|END")
	-- rb2: one print per line, yielding as it goes. The old 150-line multi-line prints were cut by Studio's log after ~72 lines.
	for i, l in ipairs(lines) do
		print(l)
		if i % 25 == 0 then task.wait() end
	end
end

---------------------------------------------------------------- run
applyLighting()
if RC.Enabled == false then
	log("Config.RacFloor1.Enabled = false, structure/doors skipped")
	workspace:SetAttribute("RacFloor1Ready", true)
	workspace:SetAttribute("RacStructReady", true)
	return
end
task.wait(1) -- let other start-up scripts place NPCs first
refreshFilter()
---------------------------------------------------------------- rb6: volleyball locker entrances (photos 3/4/6)
-- The building wall has ONE cased opening (archway) for both rooms: X ~ -12.85..-6.57 at Z ~33.04, between the two
-- RAC_Tour._Collision returns. rb6 turns the space behind it into a small entry lobby (Z ~28.2..33.0):
--   * west wall of the lobby (in line with the archway's west reveal) holds the MEN'S door (into the -X room),
--   * east wall of the lobby (in line with the archway's east reveal) holds the WOMEN'S door,
--   * a south wall just north of the cubby banks closes the lobby, a short partition keeps the rooms apart.
-- Each wall is built in pieces around its door so the opening is exactly the frame size (4.0 x 7.0) with no gaps.
-- RacDetails hangs the doors (B.LockerRoomDoor) from the RacMensDoor*/RacWomensDoor* attributes published here.
-- Parts are named LockerEntry_* (never Wall_/Door*), so clearMensWallPieces and Doors.server.lua leave them alone.
local ENTRY = {
	lo = -12.85, hi = -6.57, -- archway reveals (fallback if the measure disagrees)
	wallT = 0.4,
	southZ0 = 28.01, southZ1 = 28.17, -- lobby south wall (cubby banks end at Z 28.0)
	frameZ0 = 28.25, frameW = 4.0, doorH = 7.0, -- door frames on the side walls
	northZ = 33.04, -- side walls run up to the building wall line (the archway reveals continue from here)
	partX = -11.28, partZ0 = 25.4, -- partition in the gap between the two rooms' long walls
	faceZ = 33.52, -- corridor face of the archway returns
	archH = 7.6, -- cased archway head height (fallback; measured from the ceiling)
	H = 8.7,
}

-- ceilinggrid1: locker drop-ceiling T-bars are kept out of the LockerEntry_* lobby walls.
-- Wall boxes (XZ) from buildLockerEntrances: side walls lo-T..lo and hi..hi+T over Z southZ0..northZ,
-- south wall lo-T..hi+T over Z southZ0..southZ1. Each entry: x0, x1, z0, z1, thinAlongZ. Includes the partition.
local LOBBY_WALLS = {
	{ ENTRY.lo - ENTRY.wallT, ENTRY.lo, ENTRY.southZ0, ENTRY.northZ, false },
	{ ENTRY.hi, ENTRY.hi + ENTRY.wallT, ENTRY.southZ0, ENTRY.northZ, false },
	{ ENTRY.lo - ENTRY.wallT, ENTRY.hi + ENTRY.wallT, ENTRY.southZ0, ENTRY.southZ1, true },
	{ ENTRY.partX - 0.18, ENTRY.partX + 0.18, ENTRY.partZ0, ENTRY.southZ1, false },
}
-- Shrinks a bar box (alongX = bar runs along X) until it no longer enters any lobby wall. Returns nil if nothing is left.
function clipBarToLobby(x0, x1, z0, z1, alongX)
	local E = 1e-3
	for _ = 1, 4 do
		local changed = false
		for _, w in ipairs(LOBBY_WALLS) do
			if x0 < w[2] - E and x1 > w[1] + E and z0 < w[4] - E and z1 > w[3] + E then
				if alongX and w[5] then
					-- cross bar straddling the lobby south wall: pull its north edge back to the wall's south face
					if z0 < w[3] then z1 = w[3] else z0 = w[4] end
				elseif alongX then
					-- keep the side of the bar that holds its centre
					if (x0 + x1) / 2 < (w[1] + w[2]) / 2 then x1 = math.min(x1, w[1]) else x0 = math.max(x0, w[2]) end
				else
					if (z0 + z1) / 2 < (w[3] + w[4]) / 2 then z1 = math.min(z1, w[3]) else z0 = math.max(z0, w[4]) end
				end
				changed = true
			end
		end
		if not changed then break end
	end
	if x1 - x0 < 0.02 or z1 - z0 < 0.02 then return nil end
	return x0, x1, z0, z1
end
local function buildLockerEntrances()
	local y0 = floorY(-9.7, 30.5)
	local lo, hi, how = ENTRY.lo, ENTRY.hi, "fixed"
	local c, _, gap = doorwayFromParts({ id = "LockerEntrance", axis = "X", x = -9.7, z = 33.04, reach = 4 })
	if c and gap then
		local mlo, mhi = c.X - gap / 2, c.X + gap / 2
		if math.abs(mlo - lo) <= 0.6 and math.abs(mhi - hi) <= 0.6 then
			lo, hi, how = mlo, mhi, "parts"
		end
		print(("RACLAYOUT|ENTRANCEMEASURE|%.2f..%.2f|z %.2f|used=%s"):format(mlo, mhi, c.Z, how))
	end
	local T, H = ENTRY.wallT, ENTRY.H
	local fz0, fz1 = ENTRY.frameZ0, ENTRY.frameZ0 + ENTRY.frameW
	local cream = Color3.fromRGB(226, 217, 194)
	local function box(name, xa, xb, za, zb, ya, yb, color, mat)
		return newPart(name, Vector3.new(xb - xa, yb - ya, zb - za), CFrame.new((xa + xb) / 2, y0 + (ya + yb) / 2, (za + zb) / 2), color or cream, mat or Enum.Material.SmoothPlastic)
	end
	-- side walls, each in three pieces around its door frame: south of it, north of it, header above it
	for _, s in ipairs({ { "W", lo - T, lo }, { "E", hi, hi + T } }) do
		box("LockerEntry_Wall" .. s[1] .. "_S", s[2], s[3], ENTRY.southZ0, fz0, 0, H)
		box("LockerEntry_Wall" .. s[1] .. "_N", s[2], s[3], fz1, ENTRY.northZ, 0, H)
		box("LockerEntry_Wall" .. s[1] .. "_Head", s[2], s[3], fz0, fz1, ENTRY.doorH, H)
	end
	box("LockerEntry_WallS", lo - T, hi + T, ENTRY.southZ0, ENTRY.southZ1, 0, H) -- (cream, flush)
	box("LockerEntry_Partition", ENTRY.partX - 0.18, ENTRY.partX + 0.18, ENTRY.partZ0, ENTRY.southZ1, 0, H)
	-- the lobby straddles the gap between the two GameAdditions ceilings: close it if nothing is overhead
	local ceil = ceilingAbove(-11.28, 30.5, y0)
	if not ceil or ceil > 9.5 then
		box("LockerEntry_Ceiling", lo, hi, ENTRY.southZ1, ENTRY.northZ, 8.45, 8.6, Color3.fromRGB(214, 212, 204))
	end
	-- rb7: slim beige casing around the open archway (photo 4), proud of the corridor face by 0.04
	local caseC = Color3.fromRGB(200, 190, 170)
	local ceilA = ceilingAbove(-9.7, 31.0, y0)
	local archH = ENTRY.archH
	if ceilA and ceilA > 7.2 and ceilA < 10 then archH = math.min(ENTRY.archH, ceilA - 0.45) end
	local c0, c1 = ENTRY.faceZ, ENTRY.faceZ + 0.04
	box("LockerEntry_ArchCaseW", lo - 0.32, lo, c0, c1, 0, archH + 0.32, caseC)
	box("LockerEntry_ArchCaseE", hi, hi + 0.32, c0, c1, 0, archH + 0.32, caseC)
	box("LockerEntry_ArchCaseHead", lo - 0.32, hi + 0.32, c0, c1, archH, archH + 0.32, caseC)
	-- full-height stainless corner guard on the archway corner next to the women's door wall (east reveal, photo 4)
	local steel = Color3.fromRGB(186, 190, 194)
	box("LockerEntry_CornerGuardReveal", hi - 0.03, hi, 33.04, c0, 0, H, steel, Enum.Material.Metal)
	box("LockerEntry_CornerGuardFace", hi, hi + 0.3, c0, c0 + 0.03, 0, H, steel, Enum.Material.Metal)
	-- beige base trim along the lobby walls (photo 4), skipping the two door openings
	local base = Color3.fromRGB(170, 150, 120)
	box("LockerEntry_BaseW_S", lo, lo + 0.04, ENTRY.southZ1, fz0, 0, 0.33, base)
	box("LockerEntry_BaseW_N", lo, lo + 0.04, fz1, ENTRY.northZ, 0, 0.33, base)
	box("LockerEntry_BaseE_S", hi - 0.04, hi, ENTRY.southZ1, fz0, 0, 0.33, base)
	box("LockerEntry_BaseE_N", hi - 0.04, hi, fz1, ENTRY.northZ, 0, 0.33, base)
	box("LockerEntry_BaseS", lo, hi, ENTRY.southZ1, ENTRY.southZ1 + 0.04, 0, 0.33, base)
	-- the women's GA north wall ran across the east part of the archway mouth: trim it back to the reveal
	local ga = workspace:FindFirstChild("GameAdditions")
	local lr = ga and ga:FindFirstChild("LockerRooms")
	local wl = lr and lr:FindFirstChild("WomensLockerRoom")
	for _, nm in ipairs({ "SouthA", "SouthLinerA" }) do
		local p = wl and wl:FindFirstChild(nm)
		if p and p:IsA("BasePart") and not p:GetAttribute("ParkedByRacFloor1") then
			local x0, x1 = rb3Aabb(p)
			if x0 < hi - 0.05 and x1 > hi + 1 then
				local cl = p:Clone()
				for _, ch in ipairs(cl:GetChildren()) do
					if not (ch:IsA("Decal") or ch:IsA("Texture") or ch:IsA("SurfaceAppearance")) then ch:Destroy() end
				end
				cl.Name = "LockerEntry_" .. nm
				cl.Size = Vector3.new(x1 - hi, p.Size.Y, p.Size.Z)
				cl.CFrame = p.CFrame.Rotation + Vector3.new((hi + x1) / 2, p.Position.Y, p.Position.Z)
				cl.Parent = root
				CollectionService:AddTag(cl, TAG)
				parkPart(p)
				print(("RACLAYOUT|ENTRANCETRIM|%s|%.2f..%.2f -> %.2f..%.2f"):format(nm, x0, x1, hi, x1))
			end
		end
	end
	-- doors: the normal points OUT of each room into the lobby; yaw = atan2(-n.X, -n.Z), RacDetails adds 180
	local zc = (fz0 + fz1) / 2
	-- rbSWAP: men's is now the +X room (east wall of lobby, hi + T/2, normal -X); women's is -X (west wall, lo - T/2, normal +X)
	local nM, nW = Vector3.new(-1, 0, 0), Vector3.new(1, 0, 0)
	doorInfo.mens = { center = Vector3.new(hi + T / 2, y0, zc), w = ENTRY.frameW, h = ENTRY.doorH, yaw = math.deg(math.atan2(-nM.X, -nM.Z)), normal = nM, id = "MensLocker_LobbyEast", how = how }
	doorInfo.womens = { center = Vector3.new(lo - T / 2, y0, zc), w = ENTRY.frameW, h = ENTRY.doorH, yaw = math.deg(math.atan2(-nW.X, -nW.Z)), normal = nW, id = "WomensLocker_LobbyWest", how = how }
	print(("RACLAYOUT|ENTRANCE|archway %.2f..%.2f|lobby Z %.2f..%.2f|mens wall X %.2f door Z %.2f..%.2f|womens wall X %.2f door Z %.2f..%.2f|%s"):format(
		lo, hi, ENTRY.southZ1, ENTRY.northZ, hi + T / 2, fz0, fz1, lo - T / 2, fz0, fz1, how))
end

---------------------------------------------------------------- rb13: west stair hall dressed to match the real RAC hallway photo
-- Gabe (Dec 16, 7:31 PM): in-game view of the west stair hall (white block at X -28.08 with two trash cans in front,
-- stairs going up on the right, grey tile floor) vs the real hallway (stairs straight ahead, grey steel door with
-- kick plate left of the stairs, coke machine, grey door and fire cabinet on the left wall, brick + cased opening
-- on the right, beige base trim, glossy beige terrazzo). Both views look toward -X, so screen left = +Z (north wall,
-- Z ~45.8) and screen right = -Z (south wall, Z ~33.7). Everything here is decorative and built at runtime under
-- Workspace.RacFloor1Fixes.StairHall. No lights, no Neon, no mesh edits. Stairs, EXIT sign, entry doors and keypads
-- are not touched. New pieces never collide, so walking and NPC pathing are unchanged. The two grey doors are named
-- BasementEntry / LaundryEntry (no "door" in the name) so JayDoors leaves them alone.
local RB13_FACE_X = -27.88 -- +X face of the white block (collision X -28.28..-27.88, Z 37.30..43.08)
local RB13_NORTH_Z = 45.82 -- hallway face of the north wall
local RB13_SOUTH_Z = 33.70 -- hallway face of the south wall

local function rb13BuildStairHall()
	local old = root:FindFirstChild("StairHall")
	if old then old:Destroy() end
	local folder = Instance.new("Folder")
	folder.Name = "StairHall"
	folder.Parent = root
	local qp = RaycastParams.new()
	qp.FilterType = Enum.RaycastFilterType.Exclude
	qp.RespectCanCollide = false
	local function refresh()
		local ex = { root, folder }
		for _, m in ipairs(workspace:GetChildren()) do
			if m:IsA("Model") and m:FindFirstChildOfClass("Humanoid") then table.insert(ex, m) end
		end
		qp.FilterDescendantsInstances = ex
	end
	refresh()
	local function q(o, d) return workspace:Raycast(o, d, qp) end
	local function v3(v) return ("%.2f,%.2f,%.2f"):format(v.X, v.Y, v.Z) end

	local y0 = floorY(-24, 40)
	local fh = q(Vector3.new(-24, y0 + 3, 40), Vector3.new(0, -8, 0))
	print(("RACLAYOUT|STAIRHALL|floors|collide floorY %.3f (%s)|visible floorY %s (%s)"):format(y0,
		fh and fh.Instance:GetFullName() or "?", fh and ("%.3f"):format(fh.Position.Y) or "none",
		fh and fh.Instance:GetFullName() or "?"))
	local floorTop = math.max(y0, fh and fh.Position.Y or y0)

	-- measure the wall faces the dressing sits on
	local function faceX(z, y)
		local h = q(Vector3.new(-20, y, z), Vector3.new(-14, 0, 0))
		return h and h.Position.X or nil, h and h.Instance:GetFullName() or "none"
	end
	local function faceZ(x, y, dir)
		local h = q(Vector3.new(x, y, 40), Vector3.new(0, 0, dir * 10))
		return h and h.Position.Z or nil, h and h.Instance:GetFullName() or "none"
	end
	local bx, bn = faceX(40.0, y0 + 3)
	local nz, nn = faceZ(-19.0, y0 + 3, 1)
	local sz, sn = faceZ(-20.0, y0 + 3, -1)
	local faceX0 = bx or RB13_FACE_X
	local northZ = nz or RB13_NORTH_Z
	local southZ = sz or RB13_SOUTH_Z
	print(("RACLAYOUT|STAIRHALL|faces|block +X %.2f (%s)|north %.2f (%s)|south %.2f (%s)"):format(faceX0, bn, northZ, nn, southZ, sn))
	if math.abs(faceX0 - RB13_FACE_X) > 0.6 then faceX0 = RB13_FACE_X end
	if math.abs(northZ - RB13_NORTH_Z) > 0.6 then northZ = RB13_NORTH_Z end
	if math.abs(southZ - RB13_SOUTH_Z) > 0.6 then southZ = RB13_SOUTH_Z end

	local beige = Color3.fromRGB(200, 190, 170)
	local baseC = Color3.fromRGB(176, 160, 128)
	local steel = Color3.fromRGB(186, 190, 194)
	local grey = Color3.fromRGB(122, 126, 128)
	local kick = Color3.fromRGB(168, 172, 176)
	local brick = Color3.fromRGB(138, 66, 50)
	local count = 0
	local function box(name, xa, xb, za, zb, ya, yb, color, mat, collide)
		local p = newPart(name, Vector3.new(math.max(xb - xa, 0.02), math.max(yb - ya, 0.02), math.max(zb - za, 0.02)),
			CFrame.new((xa + xb) / 2, (ya + yb) / 2, (za + zb) / 2), color, mat or Enum.Material.SmoothPlastic, folder)
		p.CanCollide = collide == true
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		count += 1
		return p
	end
	local function logPiece(p, note)
		print(("RACLAYOUT|STAIRHALL|placed|%s|%s|%.2f,%.2f,%.2f|%s"):format(p.Name, v3(p.Position), p.Size.X, p.Size.Y, p.Size.Z, note or ""))
	end

	-- grey steel entry (leaf + kick plate + lever) in a slim beige frame, built on a wall face.
	-- axis "X": wall face is a plane X = face, proud toward +X (out > 0); axis "Z": plane Z = face, proud toward -Z.
	local function greyEntry(prefix, axis, face, c, w, h)
		local t0, t1 = 0.02, 0.08 -- leaf sits 0.02..0.08 proud of the face
		local f1 = 0.12 -- frame proud depth
		local fw = 0.22
		local parts = {}
		local function put(name, a0, a1, c0, c1, y0a, y1a, color, mat)
			local p
			if axis == "X" then
				p = box(prefix .. name, face + a0, face + a1, c0, c1, y0a, y1a, color, mat)
			else
				p = box(prefix .. name, c0, c1, face - a1, face - a0, y0a, y1a, color, mat)
			end
			table.insert(parts, p)
			return p
		end
		put("FrameL", 0.0, f1, c - w / 2 - fw, c - w / 2, floorTop, floorTop + h + fw, beige)
		put("FrameR", 0.0, f1, c + w / 2, c + w / 2 + fw, floorTop, floorTop + h + fw, beige)
		put("FrameHead", 0.0, f1, c - w / 2, c + w / 2, floorTop + h, floorTop + h + fw, beige)
		put("Leaf", t0, t1, c - w / 2, c + w / 2, floorTop, floorTop + h, grey, Enum.Material.Metal)
		put("KickPlate", t1, t1 + 0.02, c - w / 2 + 0.1, c + w / 2 - 0.1, floorTop + 0.05, floorTop + 0.85, kick, Enum.Material.Metal)
		put("Lever", t1, t1 + 0.12, c + w / 2 - 0.75, c + w / 2 - 0.2, floorTop + 3.0, floorTop + 3.1, steel, Enum.Material.Metal)
		for _, p in ipairs(parts) do logPiece(p) end
	end

	---------------------------------------------------------------- basement entry: white block +X face, Z ~40
	local bW, bH = 3.0, 6.8
	greyEntry("BasementEntry", "X", faceX0, 40.0, bW, bH)
	-- behind the face, below floor level (basement stairs descend there) and at chest height
	local belowHits = {}
	for _, zz in ipairs({ 38.6, 40.0, 41.4 }) do
		for _, yy in ipairs({ -2.0, -5.0, -8.0 }) do
			local o = Vector3.new(faceX0 - 0.3, yy, zz)
			local back = q(o, Vector3.new(-8, 0, 0))
			local down = q(o, Vector3.new(0, -8, 0))
			table.insert(belowHits, ("z%.1f y%.0f: back %s, down %s"):format(zz, yy,
				back and ("%s@%.2f"):format(back.Instance:GetFullName():gsub("Workspace%.", ""), back.Position.X) or "clear 8",
				down and ("%s@%.2f"):format(down.Instance:GetFullName():gsub("Workspace%.", ""), down.Position.Y) or "clear 8"))
		end
	end
	local chestBack = q(Vector3.new(faceX0 - 0.3, y0 + 3, 40), Vector3.new(-8, 0, 0))
	local floorUnder = q(Vector3.new(faceX0 - 1.5, y0 + 0.6, 40), Vector3.new(0, -3, 0))
	print(("RACLAYOUT|BASEMENTDOOR|%.2f,%.2f,%.2f|faces +X (leaf plane YZ)|size 0.12,%.2f,%.2f (X,Y,Z)|floorY %.3f|face +X %.2f|behind chest: %s|floor under X %.1f: %s at %s"):format(
		faceX0 + 0.05, floorTop + bH / 2, 40.0, bW, bH, floorTop, faceX0,
		chestBack and ("%s at X %.2f"):format(chestBack.Instance:GetFullName(), chestBack.Position.X) or "clear for 8",
		faceX0 - 1.5, floorUnder and floorUnder.Instance:GetFullName() or "none", floorUnder and ("%.2f"):format(floorUnder.Position.Y) or "-"))
	for _, s in ipairs(belowHits) do print("RACLAYOUT|BASEMENTDOOR|below|" .. s) end
	-- list every part whose box overlaps the space behind the face: X -31..-27.9, Z 37.3..43, below the floor
	local listed = 0
	local rmin, rmax = Vector3.new(-31, -14, 37.3), Vector3.new(-27.9, y0 - 0.05, 43.0)
	local okParts, parts = pcall(function() return workspace:GetPartBoundsInBox(CFrame.new((rmin + rmax) / 2), rmax - rmin) end)
	if okParts and parts then
		for _, p in ipairs(parts) do
			if listed >= 25 then print("RACLAYOUT|BASEMENTDOOR|under|... more") break end
			listed += 1
			print(("RACLAYOUT|BASEMENTDOOR|under|%s|%s|%.2f,%.2f,%.2f|transp %.2f|collide %s"):format(p:GetFullName(), p.ClassName,
				p.Size.X, p.Size.Y, p.Size.Z, p.Transparency, tostring(p.CanCollide)))
		end
	end
	print(("RACLAYOUT|BASEMENTDOOR|under|count %d in X -31..-27.9 Z 37.3..43 below floor"):format(listed))

	---------------------------------------------------------------- laundry entry: north wall, X ~-19
	local lW, lH = 3.0, 6.8
	local lX = -19.1
	greyEntry("LaundryEntry", "Z", northZ, lX, lW, lH)
	-- space behind the north wall: cast from just north of the wall toward +Z at several heights
	local behindTxt = {}
	for _, yy in ipairs({ 1.5, 3.5, 6.0 }) do
		local o = Vector3.new(lX, y0 + yy, northZ + 0.9)
		local h = q(o, Vector3.new(0, 0, 20))
		table.insert(behindTxt, ("y%.1f depth %s"):format(yy, h and ("%.2f to %s"):format(h.Position.Z - (northZ + 0.4), h.Instance:GetFullName():gsub("Workspace%.", "")) or ">20"))
	end
	local widthTxt = {}
	for _, dir in ipairs({ -1, 1 }) do
		local o = Vector3.new(lX, y0 + 3, northZ + 2.0)
		local h = q(o, Vector3.new(dir * 15, 0, 0))
		table.insert(widthTxt, ("%s %.2f"):format(dir < 0 and "-X" or "+X", h and math.abs(h.Position.X - lX) or 15))
	end
	print(("RACLAYOUT|LAUNDRYDOOR|%.2f,%.2f,%.2f|faces -Z (leaf plane XY)|size %.2f,%.2f,0.12 (X,Y,Z)|floorY %.3f|north face Z %.2f|space behind: %s|width behind: %s"):format(
		lX, floorTop + lH / 2, northZ - 0.05, lW, lH, floorTop, northZ, table.concat(behindTxt, "; "), table.concat(widthTxt, ", ")))

	---------------------------------------------------------------- fire extinguisher cabinet (recessed look) on the north wall
	local cX = -22.3
	local cab = box("FireCabinet_Back", cX - 0.75, cX + 0.75, northZ - 0.03, northZ - 0.01, floorTop + 2.3, floorTop + 4.9, Color3.fromRGB(70, 72, 74))
	box("FireCabinet_FrameL", cX - 0.85, cX - 0.75, northZ - 0.08, northZ, floorTop + 2.2, floorTop + 5.0, steel, Enum.Material.Metal)
	box("FireCabinet_FrameR", cX + 0.75, cX + 0.85, northZ - 0.08, northZ, floorTop + 2.2, floorTop + 5.0, steel, Enum.Material.Metal)
	box("FireCabinet_FrameTop", cX - 0.85, cX + 0.85, northZ - 0.08, northZ, floorTop + 4.9, floorTop + 5.0, steel, Enum.Material.Metal)
	box("FireCabinet_FrameBottom", cX - 0.85, cX + 0.85, northZ - 0.08, northZ, floorTop + 2.2, floorTop + 2.3, steel, Enum.Material.Metal)
	box("FireCabinet_Extinguisher", cX - 0.22, cX + 0.22, northZ - 0.1, northZ - 0.03, floorTop + 2.5, floorTop + 4.2, Color3.fromRGB(170, 30, 26))
	logPiece(cab, "north wall between laundry entry and the stair end")

	---------------------------------------------------------------- coke machine on the north wall (unlit), east of the map vending
	local kX = -4.6
	local coke = box("CokeMachine_Body", kX - 1.5, kX + 1.5, northZ - 2.6, northZ - 0.05, floorTop, floorTop + 6.0, Color3.fromRGB(150, 22, 24))
	box("CokeMachine_FrontPanel", kX - 1.1, kX + 1.1, northZ - 2.64, northZ - 2.6, floorTop + 2.2, floorTop + 5.5, Color3.fromRGB(30, 30, 34))
	box("CokeMachine_Stripe", kX - 1.3, kX + 1.3, northZ - 2.63, northZ - 2.6, floorTop + 1.2, floorTop + 1.7, Color3.fromRGB(235, 235, 235))
	box("CokeMachine_Top", kX - 1.5, kX + 1.5, northZ - 2.6, northZ - 0.05, floorTop + 6.0, floorTop + 6.15, Color3.fromRGB(40, 40, 42))
	logPiece(coke, "unlit")

	---------------------------------------------------------------- move the two trash cans to the north wall beside the coke machine
	local tour = workspace:FindFirstChild("RAC_Tour")
	local function moveModel(prefix, tx, tz)
		if not tour then return end
		for _, m in ipairs(tour:GetChildren()) do
			if string.sub(m.Name, 1, #prefix) == prefix then
				local cf, size = m:GetBoundingBox()
				local from = cf.Position
				local dy = (floorTop + size.Y / 2) - cf.Position.Y
				m:PivotTo(m:GetPivot() + Vector3.new(tx - from.X, dy, tz - from.Z))
				print(("RACLAYOUT|STAIRHALL|trash moved|%s|from %s|to %s"):format(m.Name, v3(from), v3(m:GetBoundingBox().Position)))
				return
			end
		end
		print(("RACLAYOUT|STAIRHALL|trash %s not found"):format(prefix))
	end
	moveModel("trash5#", -1.9, northZ - 0.9)
	moveModel("trashcan5_86#", -0.2, northZ - 1.1)

	---------------------------------------------------------------- south wall (right side): brick cladding, cased opening, corner guards
	-- hide the rb12 rebuilt CorridorWest door: it sits on this wall and is not in the real photo
	local hidden = 0
	local reb = root:FindFirstChild("OldDoorRebuild")
	if reb then
		for _, p in ipairs(reb:GetChildren()) do
			if p:IsA("BasePart") and string.find(p.Name, "CorridorWest", 1, true) then
				parkPart(p)
				for _, pr in ipairs(p:GetDescendants()) do if pr:IsA("ProximityPrompt") then pr.Enabled = false end end
				hidden += 1
			end
		end
	end
	print(("RACLAYOUT|STAIRHALL|CorridorWest rebuilt door hidden|pieces %d"):format(hidden))
	-- rb14: south-wall brick cladding, beige cased opening and its casing guards removed. On the south wall of this
	-- hall they covered the approved locker-lobby archway (X -12.85..-6.57, corridor face Z ~33.52). Only b1 is kept
	-- because the stair corner guard below is placed from it.
	local b1 = southZ + 0.08
	-- stainless corner guard on the wall corner right of the stairs (south wall west end)
	-- right of the stairs (south side) is the south wall; its west end corner is at about X -28.3, measured at runtime
	local sw = q(Vector3.new(-26.5, floorTop + 3, southZ + 1.5), Vector3.new(-8, 0, 0))
	local cornerX = sw and sw.Position.X or -28.28
	print(("RACLAYOUT|STAIRHALL|south wall west end X %.2f (%s)"):format(cornerX, sw and sw.Instance:GetFullName() or "none"))
	local g = box("StairCornerGuard_SouthFace", cornerX, cornerX + 0.32, b1, b1 + 0.03, floorTop, floorTop + 8.4, steel, Enum.Material.Metal)
	box("StairCornerGuard_SouthReturn", cornerX, cornerX + 0.03, southZ - 0.3, b1, floorTop, floorTop + 8.4, steel, Enum.Material.Metal)
	logPiece(g, "corner right of the stairs")

	---------------------------------------------------------------- beige base trim along the hallway walls, skipping doors and openings
	local bh = 0.34
	local function baseZ(name, xa, xb, z, dir)
		if xb - xa < 0.05 then return end
		local za, zb = z, z + dir * 0.04
		box(name, xa, xb, math.min(za, zb), math.max(za, zb), floorTop, floorTop + bh, baseC)
	end
	-- north wall: from the alcove corner to the east, skipping LaundryEntry frame and Coke machine footprint
	local nSkip = { { lX - lW / 2 - 0.25, lX + lW / 2 + 0.25 }, { kX - 1.55, kX + 1.55 } }
	local cursor, seg = -23.3, 0
	table.sort(nSkip, function(a, b) return a[1] < b[1] end)
	for _, s in ipairs(nSkip) do
		seg += 1
		baseZ("Base_North_" .. seg, cursor, s[1], northZ, -1)
		cursor = s[2]
	end
	baseZ("Base_North_end", cursor, 2.0, northZ, -1)
	-- rb14: south wall base trim removed together with the brick
	-- white block face, skipping the basement entry frame
	local function baseX(name, za, zb)
		if zb - za < 0.05 then return end
		box(name, faceX0, faceX0 + 0.04, za, zb, floorTop, floorTop + bh, baseC)
	end
	baseX("Base_Block_S", 37.30, 40.0 - bW / 2 - 0.25)
	baseX("Base_Block_N", 40.0 + bW / 2 + 0.25, 43.08)

	---------------------------------------------------------------- glossy beige terrazzo overlay, thin, just above the visible floor
	local tz0 = math.max(floorTop, y0) + 0.015
	local terr = box("Terrazzo_StairHall", faceX0 + 0.05, -14.0, southZ + 0.1, northZ - 0.1, tz0, tz0 + 0.03, Color3.fromRGB(198, 186, 160), Enum.Material.Marble)
	terr.Reflectance = 0.08
	logPiece(terr, ("top %.3f"):format(tz0 + 0.03))

	print(("RACLAYOUT|STAIRHALL|DONE|parts %d|floorY %.3f|floorTop %.3f"):format(count, y0, floorTop))
end

-- rb2: the dumps print thousands of lines with yields, so they run beside the build instead of delaying it
task.spawn(function()
	if RC.DebugDump then
		local okG, errG = pcall(geometryReport)
		if not okG then print("RACGEO|END (failed: " .. tostring(errG) .. ")") end
	end
	if RC.GeometrySummary == true then
		local okS, errS = pcall(racTourSummary)
		if not okS then
			warn("[RacFloor1] RACGEO2 summary failed:", errS)
			print("RACGEO2|END (failed)")
		end
	end
end)
local ok, err = pcall(alignGym)
if not ok then warn("[RacFloor1] gym align failed:", err) end
ok, err = pcall(buildLockerRooms)
if not ok then warn("[RacFloor1] locker rooms failed:", err) end
ok, err = pcall(buildLockerEntrances)
if not ok then warn("[RacFloor1] locker entrances failed:", err) end
if RC.Doors ~= false then
	for _, seed in ipairs(DOOR_SEEDS) do
		local okSeed, e = pcall(placeSeed, seed)
		if not okSeed then warn("[RacFloor1] door", seed.id, e) end
	end
	local okD, eD = pcall(finishLockerDoorways)
	if not okD then warn("[RacFloor1] locker doorway report failed:", eD) end
end
if RC.Doors ~= false then
	for _, seed in ipairs(RESTROOM_EAST_FILLS) do
		local okF, eF = pcall(fillRestroomEastHeader, seed)
		if not okF then warn("[RacFloor1] restroom header fill", seed.tag, eF) end
	end
end
print("RACF1|STRAYDOORS removed=2")
ok, err = pcall(buildFinishes)
if not ok then warn("[RacFloor1] finishes failed:", err) end
-- rb12: once RacDetails has finished, cut the old orange door(s) out of the map mesh, then scan both entry doors.
task.delay(8, function()
	local okC, errC = pcall(rb12RemoveOldDoors)
	if not okC then warn("[RacFloor1] old door removal failed:", errC) end
	if RC.EntryScanDebug == true then
		local okE, errE = pcall(rb11ScanEntries)
		if not okE then warn("[RacFloor1] entry scan failed:", errE) end
	end
end)
-- rb13: dress the west stair hall once rb12 has finished with the old doors.
task.delay(10, function()
	local okH, errH = pcall(rb13BuildStairHall)
	if not okH then warn("[RacFloor1] stair hall dressing failed:", errH) end
end)
-- rb10: stray map doors. JayDoors / RacDetails may add prompts a little later, so sweep again over the next minute.
task.spawn(function()
	local pass = 0
	for _, delay in ipairs({ 0, 2, 5, 10, 20, 40, 60 }) do
		if delay > 0 then task.wait(delay) end
		pass += 1
		local okS, errS = pcall(removeStrayDoors, pass)
		if not okS then warn("[RacFloor1] stray door removal failed:", errS) end
	end
end)
startDoorLoop()
-- step 3 (RAC builder ok): hallway floor gaps 4 and 5. Four thin, non-colliding overlays just above the map
-- floor (top Y 0.00), under Workspace.RacFloor1Fixes.RacGlossSurfaces. RacFloorFix hides parts named
-- greencourt / *tilefloor* / *rubberfloor*, RacFlooring plates >= 6x6, and collidable gym slabs, so these
-- names avoid those words, carry no RacFlooring attribute and never collide. The grey names also avoid
-- RacSurfaceLook's floor words (floor/tile/hall/corridor/lobby/...), which would repaint them as Marble tile.
local function buildHallwayFloors()
	local old = root:FindFirstChild("RacGlossSurfaces")
	if old then old:Destroy() end
	local folder = Instance.new("Folder")
	folder.Name = "RacGlossSurfaces"
	folder.Parent = root
	local T, TOP = 0.02, 0.03 -- overlay 0.02 thick, top at Y 0.03 (0.03 above the map floor, no z-fight)
	local specs = {
		-- gap 4: large beige tile (lobby / front desk, north hall east end)
		{ "LobbyBeigeTiles", 131.0, 154.0, 34.5, 54.0, "beige" },
		{ "NorthHallEastBeigeTiles", 86.0, 118.0, 34.0, 50.0, "beige" },
		-- gap 5: glossy speckled light grey (Hallway West, Athletic Recovery corridor east of the training room)
		{ "WestGlossGrey", -20.5, 0.2, -2.62, 3.37, "grey" },
		{ "RecoveryGlossGrey", -7.0, 98.2, -12.13, -3.08, "grey" },
	}
	local desc = {}
	for _, s in ipairs(specs) do
		local name, x0, x1, z0, z1, kind = s[1], s[2], s[3], s[4], s[5], s[6]
		local p = Instance.new("Part")
		p.Name = name
		p.Anchored = true
		p.Size = Vector3.new(x1 - x0, T, z1 - z0)
		p.CFrame = CFrame.new((x0 + x1) / 2, TOP - T / 2, (z0 + z1) / 2)
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		p.CanCollide = false
		p.CanTouch = false
		p.CanQuery = false
		p.CastShadow = false
		if kind == "beige" then
			p.Color = Color3.fromRGB(205, 190, 160)
			p.Material = Enum.Material.Marble
			pcall(function() p.MaterialVariant = "RacFloorTile" end)
			p.Reflectance = 0.05
		else
			p.Color = Color3.fromRGB(198, 198, 196)
			p.Material = Enum.Material.SmoothPlastic
			p.Reflectance = 0.1
		end
		p.Parent = folder
		table.insert(desc, ("%s X %.2f..%.2f Z %.2f..%.2f"):format(name, x0, x1, z0, z1))
	end
	print(("RACLAYOUT|HALLFLOOR|parts=%d|top=%.2f|%s"):format(#specs, TOP, table.concat(desc, "|")))
end
do
	local okH, errH = pcall(buildHallwayFloors)
	if not okH then warn("[RacFloor1] hallway floors failed:", errH) end
end

-- gym-photomatch: make the +X overlook window band of the RAC gym read as glass.
-- Band X 84.8..86.2, Y 14.0..17.7, Z 58.4..72.2. Only visible RAC_Tour parts whose world bounds sit inside the
-- band are changed (the window mesh class_room_cornor_v2__s3__c0). Invisible _Collision boxes, the TV and the
-- big gym/roof/room meshes are skipped. CanCollide is left as it is. No lights, no Neon.
local function gymWindowGlass()
	local tour = workspace:FindFirstChild("RAC_Tour")
	if not tour then
		print("RACFLOOR1|GYMWINDOWGLASS|parts=0|no RAC_Tour")
		return
	end
	local lo = Vector3.new(84.8, 14.0, 58.4)
	local hi = Vector3.new(86.2, 17.7, 72.2)
	local margin = 0.6
	local n = 0
	local names = {}
	for _, d in ipairs(tour:GetDescendants()) do
		if d:IsA("BasePart") and d.Transparency < 0.99 and d.Name ~= "c" and not d:FindFirstAncestor("_Collision") then
			local cf, size = d.CFrame, d.Size
			local half = Vector3.new(
				(math.abs(cf.RightVector.X) * size.X + math.abs(cf.UpVector.X) * size.Y + math.abs(cf.LookVector.X) * size.Z) / 2,
				(math.abs(cf.RightVector.Y) * size.X + math.abs(cf.UpVector.Y) * size.Y + math.abs(cf.LookVector.Y) * size.Z) / 2,
				(math.abs(cf.RightVector.Z) * size.X + math.abs(cf.UpVector.Z) * size.Y + math.abs(cf.LookVector.Z) * size.Z) / 2
			)
			local plo, phi = cf.Position - half, cf.Position + half
			if plo.X >= lo.X - margin and phi.X <= hi.X + margin
				and plo.Y >= lo.Y - margin and phi.Y <= hi.Y + margin
				and plo.Z >= lo.Z - margin and phi.Z <= hi.Z + margin then
				local collide = d.CanCollide
				for _, ch in ipairs(d:GetChildren()) do
					if ch:IsA("SurfaceAppearance") then
						ch:Destroy() -- a SurfaceAppearance would override Material/Color
					end
				end
				d.Material = Enum.Material.Glass
				d.Transparency = 0.45
				d.Color = Color3.fromRGB(25, 30, 32)
				d.Reflectance = 0.1
				d.CanCollide = collide
				n += 1
				table.insert(names, d:GetFullName())
			end
		end
	end
	print(("RACFLOOR1|GYMWINDOWGLASS|parts=%d|%s"):format(n, table.concat(names, ",")))
end
do
	local okG, errG = pcall(gymWindowGlass)
	if not okG then warn("[RacFloor1] gym window glass failed:", errG) end
end

workspace:SetAttribute("RacFloor1Ready", true) -- other builders can wait on this
workspace:SetAttribute("RacStructReady", true)
log(("ready: %d doors, fixes under Workspace.RacFloor1Fixes"):format(#doors))
