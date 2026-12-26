-- Script (RunContext = Server): walls beside the athletics office entrance need collision,
-- and posters need a hit box. The office liners were built with collision off, and several
-- posters were too. The doorway itself stays open.

local Workspace = game:GetService("Workspace")

if Workspace:GetAttribute("RacCollisionFixDone") == true then
	return
end

local function waitAttr(name, timeout)
	local t0 = os.clock()
	while Workspace:GetAttribute(name) ~= true and os.clock() - t0 < timeout do
		task.wait(0.25)
	end
end

waitAttr("RacFloor1Ready", 40)
waitAttr("RacNE2Ready", 25)
task.wait(1.5)

local walls, posters = 0, 0

-- Athletics office, hallway side. The entrance gap is left open; the wall on either side is solid.
local OFFICE = { x0 = 114, x1 = 126, z0 = -108, z1 = -52 }
local function inOfficeWall(pos)
	return pos.X >= OFFICE.x0 and pos.X <= OFFICE.x1 and pos.Z >= OFFICE.z0 and pos.Z <= OFFICE.z1
end

local entryZ = -69.1
do
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.RespectCanCollide = false
	local bestZ, bestOpen = entryZ, 0
	for z = -104, -56, 0.5 do
		local open = 0
		for _, y in ipairs({ 2.2, 4.0, 5.8 }) do
			local hit = Workspace:Raycast(Vector3.new(112, y, z), Vector3.new(12, 0, 0), params)
			if not hit then
				open += 1
			end
		end
		if open > bestOpen then
			bestOpen = open
			bestZ = z
		end
	end
	if bestOpen >= 2 then
		entryZ = bestZ
	end
end

local function doorwayGap(pos)
	return math.abs(pos.Z - entryZ) < 2.6 and pos.Y < 7.6
end

for _, part in ipairs(Workspace:GetDescendants()) do
	if part:IsA("BasePart") and part.Transparency < 0.95 and inOfficeWall(part.Position) then
		local tall = part.Size.Y >= 4
		local thin = part.Size.X <= 2.2 or part.Size.Z <= 2.2
		local wallName = string.find(string.lower(part.Name), "wall", 1, true) ~= nil
		if (tall and thin) or wallName then
			if not doorwayGap(part.Position) and not part.CanCollide then
				part.CanCollide = true
				part.CanQuery = true
				walls += 1
			end
		end
	end
end

-- Office liners are the visible wall. Give them collision except across the entrance.
local office = Workspace:FindFirstChild("RAC_Tour")
office = office and office:FindFirstChild("NorthEast2")
office = office and office:FindFirstChild("Office")
if office then
	for _, part in ipairs(office:GetDescendants()) do
		if part:IsA("BasePart") and (part.Name == "WallFinish" or part.Name == "WallBase") and part.Transparency < 0.95 then
			if not doorwayGap(part.Position) and not part.CanCollide then
				part.CanCollide = true
				part.CanQuery = true
				walls += 1
			end
		end
	end
end

local function isPoster(part)
	local n = string.lower(part.Name)
	if string.find(n, "poster", 1, true) or string.find(n, "champ", 1, true) then
		return true
	end
	return part:FindFirstChildWhichIsA("SurfaceGui") ~= nil and part.Size.Y >= 1.2 and math.min(part.Size.X, part.Size.Z) <= 0.4
end

-- Shower curtains (MasonCurtain, built non-colliding by RacFloor1) carry a SurfaceGui, so the poster rule
-- matched them and made them solid. They stay walk-through; their SurfaceGui and look are untouched.
local SHOWER_FOLDERS = {
	Showers_MensWest = true, Showers_MensEast = true,
	Showers_WomensWest = true, Showers_WomensEast = true,
}
local function isShowerCurtain(part)
	if part.Name ~= "MasonCurtain" then
		return false
	end
	local folder = part.Parent
	local finish = folder and folder.Parent
	local root = finish and finish.Parent
	return folder ~= nil and SHOWER_FOLDERS[folder.Name] == true
		and finish.Name == "Finish" and root ~= nil and root.Name == "RacFloor1Fixes" and root.Parent == Workspace
end

local showerExempt = 0
for _, part in ipairs(Workspace:GetDescendants()) do
	if part:IsA("BasePart") and part.Transparency < 0.95 and isPoster(part) then
		if isShowerCurtain(part) then
			part.CanCollide = false
			showerExempt += 1
		elseif not part.CanCollide then
			part.CanCollide = true
			part.CanQuery = true
			posters += 1
		end
	end
end

Workspace:SetAttribute("RacCollisionFixDone", true)
print(("RACCOLLFIX|shower_exempt|n=%d"):format(showerExempt))
print(("[RacCollisionFix] office wall pieces %d, posters %d"):format(walls, posters))
