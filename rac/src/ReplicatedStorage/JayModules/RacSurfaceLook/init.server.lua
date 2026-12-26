-- Script (RunContext = Server): ReplicatedStorage/JayModules/RacSurfaceLook
-- Surface look graphics pass for RAC (20 Hour Weeks).
-- Only ADJUSTS existing non-SurfaceAppearance BaseParts (Material, MaterialVariant, Color jitter, Reflectance).
-- Uses the static MaterialVariants in MaterialService (MaterialService/*.rbxmx); never creates or edits MaterialVariants.
-- Adds NO Decals (handled by RacSurfaceDecals), NO Lights, NO Neon, NO GUIs, and never touches Lighting or player light.
-- Never changes CanCollide, CanQuery, CanTouch, Size, CFrame, Anchored, or Name.

local MaterialService = game:GetService("MaterialService")
local Workspace = game:GetService("Workspace")

if Workspace:GetAttribute("RacSurfaceLookReady") == true then
	return
end

local tStart = os.clock()

-- 1. Wait for map readiness signals (bounded timeouts so we never hang)
local function waitAttr(attrName: string, timeoutSec: number)
	local t0 = os.clock()
	while Workspace:GetAttribute(attrName) ~= true and (os.clock() - t0) < timeoutSec do
		task.wait(0.25)
	end
end

waitAttr("RacFloor1Ready", 45)

-- Wait briefly for secondary runtime builders (RacRooms, RacNE2, RacBasement, RacDetails, RacGymProps)
do
	local t0 = os.clock()
	while (os.clock() - t0) < 4 do
		local roomsOk = Workspace:GetAttribute("RacRoomsReady") == true or Workspace:FindFirstChild("RacRooms") ~= nil
		local detailsOk = Workspace:FindFirstChild("RacDetails") ~= nil
		local gymOk = Workspace:FindFirstChild("RacGymProps") ~= nil
		local ne2Ok = Workspace:GetAttribute("RacNE2Ready") == true or Workspace:FindFirstChild("RacNE2") ~= nil
		local baseOk = Workspace:GetAttribute("RacBasementReady") == true or Workspace:FindFirstChild("RacBasement") ~= nil
		if roomsOk and detailsOk and gymOk and ne2Ok and baseOk then
			break
		end
		task.wait(0.25)
	end
	task.wait(0.5)
end

-- 2. Look up the static MaterialVariants under MaterialService (defined only in MaterialService/*.rbxmx).
-- Scripts cannot create MaterialVariants or write their properties at runtime (needs Plugin capability),
-- so this script never creates or edits them. A missing variant is skipped with one warning.
local VARIANT_NAMES = {
	"RacWornConcrete",
	"RacFloorTile",
	"RacCeilingTile",
	"RacPaintedCinderblock",
	"RacGymHardwood",
	"RacLockerMetal",
	"RacBleacherWood",
}

local variantAvailable: { [string]: boolean } = {}
local variantsReady = 0
local missingVariants = {}
for _, name in ipairs(VARIANT_NAMES) do
	local existing = MaterialService:FindFirstChild(name)
	if existing and existing:IsA("MaterialVariant") then
		variantAvailable[name] = true
		variantsReady += 1
	else
		variantAvailable[name] = false
		table.insert(missingVariants, name)
	end
end
if #missingVariants > 0 then
	print("[RacSurfaceLook] MaterialVariant(s) not in MaterialService, using base Material instead: " .. table.concat(missingVariants, ", "))
end

-- 3. Deterministic per-part color jitter (±3% to ±5%) from fixed seed + quantized position
local FIXED_SEED = 20261221

local function partSeed(part: BasePart): number
	local p = part.Position
	local ix = math.floor(p.X * 4 + 0.5)
	local iy = math.floor(p.Y * 4 + 0.5)
	local iz = math.floor(p.Z * 4 + 0.5)
	return FIXED_SEED + ix * 73856093 + iy * 19349663 + iz * 83492791
end

local function jitterColor(c: Color3, seedVal: number): Color3
	local r = Random.new(seedVal)
	local mag = r:NextNumber(0.03, 0.05)
	local sign = (r:NextInteger(0, 1) == 0) and -1 or 1
	local scale = 1 + (mag * sign)
	return Color3.new(
		math.clamp(c.R * scale, 0, 1),
		math.clamp(c.G * scale, 0, 1),
		math.clamp(c.B * scale, 0, 1)
	)
end

-- 4. Exclusion zones & safety guards
local function inExcludedZone(pos: Vector3): boolean
	-- Lobby locker-room entrance: X -12.85..-6.57, Z 28..33
	if pos.X >= -12.85 and pos.X <= -6.57 and pos.Z >= 28 and pos.Z <= 33 then
		return true
	end
	-- Locker rooms: X -36..24, Z -4..34
	if pos.X >= -36 and pos.X <= 24 and pos.Z >= -4 and pos.Z <= 34 then
		return true
	end
	return false
end

local SKIP_MATERIALS: { [Enum.Material]: boolean } = {
	[Enum.Material.Neon] = true,
	[Enum.Material.Glass] = true,
	[Enum.Material.ForceField] = true,
	[Enum.Material.Water] = true,
}

local function hasSurfaceGui(part: BasePart): boolean
	for _, ch in ipairs(part:GetChildren()) do
		if ch:IsA("SurfaceGui") or ch:IsA("BillboardGui") then
			return true
		end
	end
	return false
end

local function hasCharacterAncestor(inst: Instance): boolean
	local cur = inst.Parent
	while cur and cur ~= Workspace do
		if cur:FindFirstChildOfClass("Humanoid") then
			return true
		end
		local n = string.lower(cur.Name)
		if n == "jay" or n == "dan" or n == "sam" or n == "kyle" or n == "stephanie" or n == "ratman" or string.find(n, "intern", 1, true) then
			return true
		end
		cur = cur.Parent
	end
	return false
end

local function isTexturedMesh(part: BasePart): boolean
	if part:IsA("MeshPart") then
		if part:FindFirstChildOfClass("SurfaceAppearance") ~= nil then
			return true
		end
		if part.TextureID ~= "" then
			return true
		end
	end
	return false
end

local function getAncestorPathLower(part: BasePart, root: Instance): string
	local parts = { string.lower(part.Name) }
	local cur = part.Parent
	while cur and cur ~= root and cur ~= Workspace do
		table.insert(parts, string.lower(cur.Name))
		cur = cur.Parent
	end
	table.insert(parts, string.lower(root.Name))
	return table.concat(parts, "/")
end

local function hasAny(haystack: string, needles: { string }): boolean
	for _, w in ipairs(needles) do
		if string.find(haystack, w, 1, true) ~= nil then
			return true
		end
	end
	return false
end

local METAL_WORDS = {
	"locker", "rail", "handrail", "banister", "rack", "barbell", "dumbbell",
	"pipe", "duct", "cabinet", "safe", "steel", "alu", "chrome", "iron",
	"pole", "post", "stand", "cart", "treadmill", "bike", "frame", "leg", "brace",
}
local BLEACHER_WORDS = { "bleacher", "bench", "plank", "seat", "stool" }
local GYM_WORDS = { "gym", "court", "volleyball", "lynn", "linn" }
local CEIL_WORDS = { "ceil", "ceiling", "soffit", "roof" }
local FLOOR_WORDS = { "floor", "tile", "hall", "corridor", "lobby", "walkway", "landing" }
local CINDER_WORDS = { "cinder", "block", "masonry", "brick" }
local CONCRETE_WORDS = { "concrete", "stair", "step", "ramp", "column", "pillar", "curb", "slab", "foundation", "wall", "baseboard" }

-- 5. Target Workspace roots (Rojo static models, runtime builders, and untextured RAC_Tour parts)
local TARGET_ROOTS = {
	"RacNE2",
	"RacRooms",
	"RacDetails",
	"RacGymProps",
	"RacFloor1Fixes",
	"RacLaundry",
	"RacCigarRoom",
	"RacClosets",
	"RacEndingPlaza",
	"RacGolfSafe",
	"RacGolfSafeHint",
	"RacHallDressing",
	"RacBasement",
	"RacBasementScares",
	"RAC_Tour",
}

local partsAdjusted = 0
local skippedTextured = 0
local jitteredCount = 0
local reflectCount = 0
local variantCounts: { [string]: number } = {}

-- Studio's MaterialService may not contain the static variants (they are served by Rojo but not
-- present in the open place). In that case fall back to the variant's base Material, which is the
-- same material the variant is built on, so the surface still gets its intended material look.
local fallbackCounts: { [string]: number } = {}
local partsFallback = 0

local function applyVariant(part: BasePart, baseMat: Enum.Material, variantName: string)
	part.Material = baseMat
	if variantAvailable[variantName] then
		part.MaterialVariant = variantName
		variantCounts[variantName] = (variantCounts[variantName] or 0) + 1
	else
		if part.MaterialVariant ~= "" then
			part.MaterialVariant = ""
		end
		fallbackCounts[variantName] = (fallbackCounts[variantName] or 0) + 1
		partsFallback += 1
	end
	partsAdjusted += 1
end

local function processPart(part: BasePart, root: Instance)
	if part.Transparency >= 0.95 then
		return
	end
	if SKIP_MATERIALS[part.Material] then
		return
	end
	if isTexturedMesh(part) then
		skippedTextured += 1
		return
	end
	if inExcludedZone(part.Position) then
		return
	end
	if hasSurfaceGui(part) then
		return
	end
	if hasCharacterAncestor(part) then
		return
	end

	local pathL = getAncestorPathLower(part, root)
	local nameL = string.lower(part.Name)
	local mat = part.Material
	local sz = part.Size
	local pos = part.Position
	local isFlatHoriz = (sz.Y <= 1.5) and (sz.X >= 2 or sz.Z >= 2)
	local isTallVert = (sz.Y >= 5) and (sz.X <= 2.5 or sz.Z <= 2.5)

	-- A. Bleachers / gym benches (wood planks vs metal frames)
	if hasAny(pathL, BLEACHER_WORDS) then
		if mat == Enum.Material.Metal or mat == Enum.Material.DiamondPlate or mat == Enum.Material.CorrodedMetal
			or hasAny(nameL, { "steel", "alu", "frame", "leg", "brace", "rail", "post", "strut" }) then
			applyVariant(part, Enum.Material.Metal, "RacLockerMetal")
		elseif mat == Enum.Material.Wood or mat == Enum.Material.WoodPlanks or mat == Enum.Material.SmoothPlastic or mat == Enum.Material.Plastic then
			applyVariant(part, Enum.Material.Wood, "RacBleacherWood")
		end
		return
	end

	-- B. Lockers, railings, metal fixtures (PBR metal with roughness)
	if mat == Enum.Material.Metal or mat == Enum.Material.DiamondPlate or mat == Enum.Material.CorrodedMetal
		or (hasAny(nameL, METAL_WORDS) and (mat == Enum.Material.SmoothPlastic or mat == Enum.Material.Plastic)) then
		applyVariant(part, Enum.Material.Metal, "RacLockerMetal")
		return
	end

	-- Gym floors keep the map's own surface. Repainting the collision slab made a second floor.
	if isFlatHoriz and hasAny(pathL, GYM_WORDS) and pos.Y <= 2.5 and sz.X >= 4 and sz.Z >= 4 then
		return
	end

	-- D. Ceiling tiles (Fabric acoustic grain + ±3-5% deterministic color jitter)
	if isFlatHoriz and (hasAny(nameL, CEIL_WORDS) or (pos.Y >= 8.5 and hasAny(nameL, { "tile", "panel", "grid" }))) then
		applyVariant(part, Enum.Material.Fabric, "RacCeilingTile")
		part.Color = jitterColor(part.Color, partSeed(part))
		jitteredCount += 1
		return
	end

	-- E. Floor tiles & polished hallway floors (Marble tile + ±3-5% color jitter + faint Reflectance 0.04-0.06)
	if isFlatHoriz and pos.Y <= 4.0 and (
		hasAny(nameL, FLOOR_WORDS)
		or (mat == Enum.Material.Marble or mat == Enum.Material.Granite)
	) and (
		mat == Enum.Material.SmoothPlastic or mat == Enum.Material.Plastic
		or mat == Enum.Material.Slate or mat == Enum.Material.Marble
		or mat == Enum.Material.Granite or mat == Enum.Material.Concrete
	) then
		applyVariant(part, Enum.Material.Marble, "RacFloorTile")
		part.Color = jitterColor(part.Color, partSeed(part))
		jitteredCount += 1
		local isPolishedHall = hasAny(pathL, { "hall", "corridor", "lobby", "office", "ne2", "plaza", "floor" })
		if isPolishedHall then
			local r = Random.new(partSeed(part) + 17)
			part.Reflectance = r:NextNumber(0.04, 0.07)
			reflectCount += 1
		end
		return
	end

	-- F. Painted cinderblock walls
	if mat == Enum.Material.Brick or hasAny(nameL, CINDER_WORDS)
		or (isTallVert and hasAny(pathL, { "basement", "laundry", "gym", "closets" }) and (mat == Enum.Material.SmoothPlastic or mat == Enum.Material.Plastic)) then
		applyVariant(part, Enum.Material.Brick, "RacPaintedCinderblock")
		return
	end

	-- G. Worn concrete (concrete/slate/cobblestone/stair/wall slabs)
	if mat == Enum.Material.Concrete or mat == Enum.Material.Slate or mat == Enum.Material.Cobblestone or mat == Enum.Material.Pebble
		or (hasAny(nameL, CONCRETE_WORDS) and (mat == Enum.Material.SmoothPlastic or mat == Enum.Material.Plastic) and (isTallVert or sz.Magnitude >= 6)) then
		applyVariant(part, Enum.Material.Concrete, "RacWornConcrete")
		return
	end
end

for _, rootName in ipairs(TARGET_ROOTS) do
	local root = Workspace:FindFirstChild(rootName)
	if root then
		local seen = 0
		for _, inst in ipairs(root:GetDescendants()) do
			if inst:IsA("BasePart") then
				processPart(inst, root)
				seen += 1
				if seen % 200 == 0 then
					task.wait()
				end
			end
		end
	end
end

local elapsedMs = math.floor((os.clock() - tStart) * 1000 + 0.5)
Workspace:SetAttribute("RacSurfaceLookReady", true)

print(string.format(
	"RACSURF|INIT|variants=%d|parts_adjusted=%d|decals=0|ms=%d|jitter=%d|reflect=%d|skipped_textured=%d|base_fallback=%d|concrete_fallback=%d",
	variantsReady,
	partsAdjusted,
	elapsedMs,
	jitteredCount,
	reflectCount,
	skippedTextured,
	partsFallback,
	fallbackCounts["RacWornConcrete"] or 0
))
