-- Script (RunContext = Server): the RAC and gym floors were two surfaces stacked on each other.
-- Hide the added floor plates (court fill, extra tile slabs, rubber sheets) so one clean surface shows per area.
-- Keep RACEndingPlaza's horizon meadows below the RAC gym floor, separate the gym floor mesh from main_floor,
-- layer Gym_VBCourt lines/logo cleanly without coplanar z-fighting, and settle gym props onto the floor.

local Workspace = game:GetService("Workspace")

if Workspace:GetAttribute("RacFloorFixDone") == true then
	return
end

local function waitChild(name, timeout)
	local t0 = os.clock()
	while not Workspace:FindFirstChild(name) and os.clock() - t0 < timeout do
		task.wait(0.25)
	end
	return Workspace:FindFirstChild(name)
end

local function waitAttr(name, timeout)
	local t0 = os.clock()
	while Workspace:GetAttribute(name) ~= true and os.clock() - t0 < timeout do
		task.wait(0.25)
	end
end

waitAttr("RacFloor1Ready", 45)
local detailsFolder = waitChild("RacDetails", 25)
waitChild("RacGymProps", 20)
-- Wait for RacDetails to finish placing all details (sets attribute "Placed"), plus Gym_VBCourt,
-- so GreenCourt and RubberFloor plates are never missed by a race condition.
local courtWait = os.clock()
while detailsFolder and (detailsFolder:GetAttribute("Placed") == nil or not detailsFolder:FindFirstChild("Gym_VBCourt", true)) and os.clock() - courtWait < 25 do
	task.wait(0.25)
end
task.wait(0.3)

local hidden = 0
local fixedTotal = 0
local function hidePlate(part)
	if part.Transparency < 1 or part.CanCollide then
		part.Transparency = 1
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		hidden += 1
		fixedTotal += 1
	end
end

-- 1. Lower RacEndingPlaza's unreachable horizon meadows so they never z-fight through the RAC gym floor
-- (MeadowWest/MeadowSouth sit at top Y 0.0000 under gym_floors_uvd__s0__c0 at top Y 0.0005).
local meadowsFixed = 0
local plaza = Workspace:FindFirstChild("RacEndingPlaza")
local ground = plaza and plaza:FindFirstChild("Ground")
if ground then
	for _, nm in ipairs({ "MeadowWest", "MeadowSouth", "MeadowEast" }) do
		local m = ground:FindFirstChild(nm)
		if m and m:IsA("BasePart") then
			local top = m.Position.Y + m.Size.Y / 2
			if top > -0.30 then
				local targetTop = -0.35
				m.CFrame = m.CFrame + Vector3.new(0, targetTop - top, 0)
				meadowsFixed += 1
				fixedTotal += 1
			end
		end
	end
end

-- 2. Separate RAC_Tour gym floor MeshParts (gym_floors_uvd__s0__c0 / s1__c0) from main_floor_uvd__s0__c0
-- (both sit at top Y 0.0005). Raising gym_floors by +0.015 studs prevents coplanar z-fighting in the gym.
local GYM_BOXES = {
	{ x0 = -30, x1 = 88, z0 = 44, z1 = 138, y0 = -2, y1 = 4 }, -- RAC gym
	{ x0 = 8, x1 = 104, z0 = -126, z1 = -10, y0 = -2, y1 = 4 }, -- Linn gym
}
local function inGym(pos)
	for _, b in ipairs(GYM_BOXES) do
		if pos.X >= b.x0 and pos.X <= b.x1 and pos.Z >= b.z0 and pos.Z <= b.z1 and pos.Y >= b.y0 and pos.Y <= b.y1 then
			return true
		end
	end
	return false
end

local mapFloors = {}
local gymMeshesRaised = 0
local racGymFloorTop = 0.0505
local tour = Workspace:FindFirstChild("RAC_Tour")
if tour then
	for _, part in ipairs(tour:GetDescendants()) do
		if part:IsA("BasePart") and part.Transparency < 1 and part.Size.Y <= 2.5 and part.Size.X >= 8 and part.Size.Z >= 8 and inGym(part.Position) then
			local n = string.lower(part.Name)
			if string.find(n, "gym_floors", 1, true) then
				if part.Position.Y < 0.045 then
					part.CFrame = part.CFrame + Vector3.new(0, 0.050 - part.Position.Y, 0)
					gymMeshesRaised += 1
					fixedTotal += 1
				end
				if part.Position.Z > 40 then
					racGymFloorTop = part.Position.Y + part.Size.Y / 2
				end
				table.insert(mapFloors, part)
			elseif part.CanCollide then
				table.insert(mapFloors, part)
			end
		end
	end
end

-- 3. Hide duplicate added floor plates (court fill, rubber sheets, extra tile slabs),
-- while keeping TileFloor_MensLocker and TileFloor_WomensLocker visible and hiding the duplicate
-- GameAdditions.LockerRooms.*.Floor underneath them instead.
local function isLockerTile(part)
	return part.Name == "TileFloor_MensLocker" or part.Name == "TileFloor_WomensLocker"
end

local function isFloorPlate(part)
	if not part:IsA("BasePart") then
		return false
	end
	if isLockerTile(part) then
		return false
	end
	local n = string.lower(part.Name)
	if n == "greencourt" or string.find(n, "tilefloor", 1, true) or string.find(n, "rubberfloor", 1, true) then
		return true
	end
	-- A flooring piece that is wide in both directions is a second floor, not a court line.
	if part:GetAttribute("RacFlooring") == true and part.Size.X >= 6 and part.Size.Z >= 6 and part.Size.Y <= 0.2 then
		return true
	end
	return false
end

for _, rootName in ipairs({ "RacDetails", "RacFloor1Fixes", "RacRooms", "RacLaundry" }) do
	local root = Workspace:FindFirstChild(rootName)
	if root then
		for _, part in ipairs(root:GetDescendants()) do
			if isFloorPlate(part) then
				hidePlate(part)
			end
		end
	end
end

-- Hide duplicate GameAdditions locker room floors underneath TileFloor_MensLocker / TileFloor_WomensLocker
local lockerDupsHidden = 0
local ga = Workspace:FindFirstChild("GameAdditions")
local lr = ga and ga:FindFirstChild("LockerRooms")
if lr then
	for _, rmName in ipairs({ "MensLockerRoom", "WomensLockerRoom" }) do
		local rm = lr:FindFirstChild(rmName)
		local fl = rm and rm:FindFirstChild("Floor")
		if fl and fl:IsA("BasePart") and fl.Transparency < 1 then
			fl.Transparency = 1
			fl.CanCollide = false
			lockerDupsHidden += 1
			fixedTotal += 1
		end
	end
end

-- If an added collidable slab still sits on top of the map floor inside a gym, hide it.
for _, rootName in ipairs({ "RacDetails", "RacFloor1Fixes", "RacRooms", "RacGymProps" }) do
	local root = Workspace:FindFirstChild(rootName)
	if root then
		for _, part in ipairs(root:GetDescendants()) do
			if part:IsA("BasePart") and part.CanCollide and part.Size.Y <= 1.2 and part.Size.X >= 6 and part.Size.Z >= 6 and inGym(part.Position) then
				hidePlate(part)
			end
		end
	end
end

-- 4. Court lines & center logo in Gym_VBCourt: place in a clean vertical hierarchy above racGymFloorTop
-- using true world Y half-extents (fixes rotated cylinders LogoGold/LogoGreen and prevents crossing lines z-fighting).
local function worldHalfY(part)
	local _, _, _, _, _, _, r10, r11, r12 = part.CFrame:GetComponents()
	local s = part.Size
	return (math.abs(r10) * s.X + math.abs(r11) * s.Y + math.abs(r12) * s.Z) / 2
end

local function setPartTopY(part, targetTopY)
	local curTop = part.Position.Y + worldHalfY(part)
	local delta = targetTopY - curTop
	if math.abs(delta) > 0.0005 then
		part.CFrame = part.CFrame + Vector3.new(0, delta, 0)
	end
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
end

local courtPartsLayered = 0
local details = Workspace:FindFirstChild("RacDetails")
local courtModel = details and details:FindFirstChild("Gym_VBCourt", true)
if courtModel then
	for _, part in ipairs(courtModel:GetDescendants()) do
		if part:IsA("BasePart") then
			local n = part.Name
			if string.lower(n) == "greencourt" then
				hidePlate(part)
			elseif n == "LogoGold" then
				setPartTopY(part, racGymFloorTop + 0.090)
				courtPartsLayered += 1
			elseif n == "LogoGreen" then
				setPartTopY(part, racGymFloorTop + 0.106)
				courtPartsLayered += 1
			elseif n == "LogoGM" then
				setPartTopY(part, racGymFloorTop + 0.116)
				courtPartsLayered += 1
			elseif n == "Patriots" then
				setPartTopY(part, racGymFloorTop + 0.074)
				courtPartsLayered += 1
			elseif n == "Side1" or n == "Side2" then
				setPartTopY(part, racGymFloorTop + 0.074)
				courtPartsLayered += 1
			elseif n == "End1" or n == "End2" or n == "Center" or n == "Attack1" or n == "Attack2" then
				setPartTopY(part, racGymFloorTop + 0.080)
				courtPartsLayered += 1
			elseif string.sub(n, 1, 7) == "BB_Side" or string.sub(n, 1, 7) == "BB_Lane" or string.sub(n, 1, 9) == "BB_Corner" then
				setPartTopY(part, racGymFloorTop + 0.052)
				courtPartsLayered += 1
			elseif string.sub(n, 1, 6) == "BB_End" or n == "BB_Half" or string.sub(n, 1, 9) == "BB_FTLine" then
				setPartTopY(part, racGymFloorTop + 0.058)
				courtPartsLayered += 1
			elseif string.sub(n, 1, 9) == "BB_Center" or string.sub(n, 1, 11) == "BB_FTCircle" or string.sub(n, 1, 8) == "BB_Three" then
				local idx = tonumber(string.match(n, "(%d+)$")) or 0
				setPartTopY(part, racGymFloorTop + ((idx % 2 == 0) and 0.064 or 0.068))
				courtPartsLayered += 1
			elseif part:GetAttribute("RacFlooring") == true and part.Transparency < 1 then
				setPartTopY(part, racGymFloorTop + 0.054)
				courtPartsLayered += 1
			end
		end
	end
	fixedTotal += courtPartsLayered
end

-- Any remaining non-court RacFlooring parts in RacDetails
local params = RaycastParams.new()
params.FilterType = Enum.RaycastFilterType.Exclude
params.RespectCanCollide = true
params.IgnoreWater = true
if details then
	params.FilterDescendantsInstances = { details }
	for _, part in ipairs(details:GetDescendants()) do
		if part:IsA("BasePart") and part:GetAttribute("RacFlooring") == true and part.Transparency < 1 then
			if not (courtModel and part:IsDescendantOf(courtModel)) then
				local hit = Workspace:Raycast(part.Position + Vector3.new(0, 4, 0), Vector3.new(0, -10, 0), params)
				if hit and hit.Normal.Y > 0.7 then
					local hy = worldHalfY(part)
					local bottom = part.Position.Y - hy
					local delta = (hit.Position.Y + 0.05) - bottom
					if math.abs(delta) > 0.005 and math.abs(delta) < 2.5 then
						part.CFrame = part.CFrame + Vector3.new(0, delta, 0)
					end
					part.CanCollide = false
				end
			end
		end
	end
end

-- 5. Settle gym props onto the floor
local settled = 0
local gyms = Workspace:FindFirstChild("RacGymProps")
if gyms then
	params.FilterDescendantsInstances = { gyms }
	for _, gym in ipairs(gyms:GetChildren()) do
		for _, item in ipairs(gym:GetChildren()) do
			local cf = item:IsA("Model") and item:GetBoundingBox() or (item:IsA("BasePart") and item.CFrame)
			if cf then
				local hit = Workspace:Raycast(Vector3.new(cf.Position.X, cf.Position.Y + 5, cf.Position.Z), Vector3.new(0, -12, 0), params)
				if hit and hit.Normal.Y > 0.7 then
					local bottom = math.huge
					local parts = item:IsA("BasePart") and { item } or item:GetDescendants()
					for _, p in ipairs(parts) do
						if p:IsA("BasePart") then
							local pc, h = p.CFrame, p.Size / 2
							for _, sx in ipairs({ -1, 1 }) do
								for _, sy in ipairs({ -1, 1 }) do
									for _, sz in ipairs({ -1, 1 }) do
										local w = pc:PointToWorldSpace(Vector3.new(h.X * sx, h.Y * sy, h.Z * sz))
										if w.Y < bottom then bottom = w.Y end
									end
								end
							end
						end
					end
					local delta = hit.Position.Y - bottom
					if bottom < math.huge and math.abs(delta) > 0.02 and math.abs(delta) < 3 then
						if item:IsA("Model") then
							item:PivotTo(item:GetPivot() + Vector3.new(0, delta, 0))
						else
							item.CFrame = item.CFrame + Vector3.new(0, delta, 0)
						end
						settled += 1
					end
				end
			end
		end
	end
end

-- 5b. Candle-range audit: the laundry link floors (RacLaundry.LaundryLink.Link_Floor_Vestibule / Link_Floor_West,
-- top about gym floor + 0.024) overlap the RAC gym floor mesh at the SW gym edge and z-fight with it
-- (RACLAYOUT|FLOORZFIGHT pairs=2). Raise them to gym floor top + 0.06 so the tops are >= 0.05 apart.
-- Laundry side: LaundryFloor has the same top as the link floors, so the new lip is about 0.035.
-- South side: the vestibule meets the stair-hall floor (top about 0.045), so the step becomes about 0.065.
-- Both stay under 0.1, and nothing moves sideways, so Jay's path through the link is unchanged.
local candlePatches = 0
local candleInfo = {}
do
	local laundry = Workspace:FindFirstChild("RacLaundry")
	local link = laundry and laundry:FindFirstChild("LaundryLink")
	local room = laundry and laundry:FindFirstChild("LaundryRoom")
	local laundryFloor = room and room:FindFirstChild("LaundryFloor")
	local function topOf(p)
		return p.Position.Y + p.Size.Y / 2
	end
	if link then
		for _, nm in ipairs({ "Link_Floor_Vestibule", "Link_Floor_West" }) do
			local f = link:FindFirstChild(nm)
			if f and f:IsA("BasePart") then
				local top = topOf(f)
				local target = racGymFloorTop + 0.06
				local lift = target - top
				local laundryTop = (laundryFloor and laundryFloor:IsA("BasePart")) and topOf(laundryFloor) or top
				if lift > 0.005 and lift <= 0.1 and (target - laundryTop) <= 0.1 then
					f.CFrame = f.CFrame + Vector3.new(0, lift, 0)
					candlePatches += 1
					fixedTotal += 1
					table.insert(candleInfo, string.format("%s %.4f->%.4f", nm, top, topOf(f)))
				else
					table.insert(candleInfo, string.format("%s skipped top %.4f lift %.4f laundryTop %.4f", nm, top, lift, laundryTop))
				end
			end
		end
	end
end
print(("RACFLOORFIX|CANDLEAUDIT|patches=%d|gymTop=%.4f|%s"):format(candlePatches, racGymFloorTop, #candleInfo > 0 and table.concat(candleInfo, "; ") or "no RacLaundry link floors"))

-- 6. Runtime self-check over large visible floor-1 surfaces in the RAC volleyball gym (X -30..88, Z 44..138)
local gymCandidates = {}
for _, inst in ipairs(Workspace:GetDescendants()) do
	if inst:IsA("BasePart") and inst.Transparency < 1 then
		if courtModel and inst:IsDescendantOf(courtModel) then
			continue
		end
		local pos = inst.Position
		if pos.Y >= -3 and pos.Y <= 3 then
			local _, _, _, r00, r01, r02, r10, r11, r12, r20, r21, r22 = inst.CFrame:GetComponents()
			local s = inst.Size
			local ex = (math.abs(r00) * s.X + math.abs(r01) * s.Y + math.abs(r02) * s.Z) / 2
			local ey = (math.abs(r10) * s.X + math.abs(r11) * s.Y + math.abs(r12) * s.Z) / 2
			local ez = (math.abs(r20) * s.X + math.abs(r21) * s.Y + math.abs(r22) * s.Z) / 2
			local top = pos.Y + ey
			local x0, x1 = pos.X - ex, pos.X + ex
			local z0, z1 = pos.Z - ez, pos.Z + ez
			if top >= -0.5 and top <= 0.5 and (ex * 2 >= 2 and ez * 2 >= 2) and x1 > -28 and x0 < 86 and z1 > 46 and z0 < 137 then
				table.insert(gymCandidates, { x0 = x0, x1 = x1, z0 = z0, z1 = z1, top = top, name = inst:GetFullName() })
			end
		end
	end
end

local remPairs = 0
local samplePair = "-"
for i = 1, #gymCandidates do
	local a = gymCandidates[i]
	for j = i + 1, #gymCandidates do
		local b = gymCandidates[j]
		local dt = math.abs(a.top - b.top)
		if dt < 0.05 then
			local ox = math.min(a.x1, b.x1) - math.max(a.x0, b.x0)
			local oz = math.min(a.z1, b.z1) - math.max(a.z0, b.z0)
			if ox > 0.5 and oz > 0.5 and (ox * oz) >= 4 then
				remPairs += 1
				if samplePair == "-" then
					samplePair = string.format("%s vs %s (dt=%.4f)", a.name, b.name, dt)
				end
			end
		end
	end
end

Workspace:SetAttribute("RacFloorFixDone", true)
print(("[RacFloorFix] hid %d extra floor plates, settled %d gym props, map floors kept %d"):format(hidden, settled, #mapFloors))
print(("RACLAYOUT|FLOORZFIGHT|pairs=%d|fixed=%d|meadows=%d|gym_meshes=%d|court_parts=%d|plates_hidden=%d|locker_dups=%d|sample=%s"):format(
	remPairs, fixedTotal, meadowsFixed, gymMeshesRaised, courtPartsLayered, hidden, lockerDupsHidden, samplePair
))
