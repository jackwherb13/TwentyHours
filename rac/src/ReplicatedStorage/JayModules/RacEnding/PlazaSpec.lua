-- ModuleScript: ReplicatedStorage/JayModules/RacEnding/PlazaSpec
-- Data for the moonlit plaza outside the RAC front doors (Workspace.RacEndingPlaza).
-- The plaza ships as a static Studio model (src/Workspace/RacEndingPlaza.rbxmx, baked from this file),
-- so edit it in Studio. The ending server only rebuilds it from this spec if the model is missing.
-- Plain tables only (no Roblox types) so the same data bakes offline and builds at runtime.
-- Node: { c = ClassName, n = Name, p = props, a = attributes, k = children }
-- Part props: Size {x,y,z}, Pos {x,y,z}, Yaw (deg, applied first), Rot {x,y,z} (deg), Color {r,g,b} (0-255),
-- Material / Shape / Face / Font / SizingMode as enum item names. Anchored defaults to true.

local PlazaSpec = {}

local C = { x = 143, z = 142 } -- WOR-14: 46 studs further out from the RAC front facade -- dance circle center (ground top is Y = 0)
PlazaSpec.Center = { C.x, 0, C.z }

local rad, sin, cos = math.rad, math.sin, math.cos
local function rotY(x, z, deg)
	local t = rad(deg)
	return x * cos(t) + z * sin(t), -x * sin(t) + z * cos(t)
end
local function part(n, size, pos, props)
	local p = props or {}
	p.Size = size
	p.Pos = pos
	if p.Anchored == nil then p.Anchored = true end
	if p.TopSurface == nil then p.TopSurface = "Smooth" end
	if p.BottomSurface == nil then p.BottomSurface = "Smooth" end
	return { c = "Part", n = n, p = p, a = {}, k = {} }
end
local function model(n, kids) return { c = "Model", n = n, p = {}, a = {}, k = kids or {} } end
local function folder(n, kids) return { c = "Folder", n = n, p = {}, a = {}, k = kids or {} } end
local function deco(p) p.CanCollide = false; p.CanQuery = false; p.CanTouch = false; return p end
local function disc(n, radius, top, thick, color, material)
	return part(n, { thick, radius * 2, radius * 2 }, { C.x, top - thick / 2, C.z },
		{ Shape = "Cylinder", Rot = { 0, 0, 90 }, Color = color, Material = material, CastShadow = false, CanTouch = false })
end

local GOLD = { 201, 160, 72 }
local MARBLE = { 228, 226, 234 }
local MIDNIGHT = { 38, 42, 92 }
local IRON = { 26, 26, 30 }
local WOOD = { 118, 82, 52 }
local LEAF = { 34, 60, 38 }
local LAWN = { 46, 74, 44 }
local HEDGE = { 30, 62, 34 }
local MEADOW = { 26, 40, 30 }
local HILL = { 17, 26, 28 }

function PlazaSpec.build()
	local root = model("RacEndingPlaza")
	root.a.RacEndingPlaza = true
	local K = root.k

	---------------------------------------------------------------- ground
	local ground = folder("Ground")
	table.insert(K, ground)
	local g = ground.k
	table.insert(g, part("Pavers", { 67, 1, 98.3 }, { 144, -0.5, 126.35 }, { Color = { 82, 82, 92 }, Material = "Slate" }))
	table.insert(g, part("EastLawn", { 22.1, 1, 22.8 }, { 166.45, -0.5, 65.8 }, { Color = LAWN, Material = "Grass" }))
	table.insert(g, part("LawnWest", { 13.5, 0.12, 97.9 }, { 117.25, 0, 126.55 }, { Color = LAWN, Material = "Grass", CastShadow = false }))
	table.insert(g, part("LawnEast", { 15.5, 0.12, 97.9 }, { 169.75, 0, 126.55 }, { Color = LAWN, Material = "Grass", CastShadow = false }))
	table.insert(g, part("LawnSouth", { 38, 0.12, 12.5 }, { 143, 0, 169.25 }, { Color = LAWN, Material = "Grass", CastShadow = false }))
	table.insert(g, part("Walkway", { 8, 0.08, 7.4 }, { 143, 0.04, 126.9 }, { Color = { 122, 114, 102 }, Material = "Cobblestone", CastShadow = false }))
	-- dark meadow out to the horizon so the moonlit view has a landscape (players can't reach it)
	table.insert(g, part("MeadowSouth", { 570, 1, 520 }, { 135, -0.85, 389.75 }, { Color = MEADOW, Material = "Grass" }))
	table.insert(g, part("MeadowWest", { 260.5, 1, 51.3 }, { -19.75, -0.85, 103.85 }, { Color = MEADOW, Material = "Grass" }))
	table.insert(g, part("MeadowEast", { 242.5, 1, 75.1 }, { 298.75, -0.85, 91.95 }, { Color = MEADOW, Material = "Grass" }))

	---------------------------------------------------------------- dance floor
	local floor = model("DanceFloor")
	table.insert(K, floor)
	local f = floor.k
	table.insert(f, disc("GoldRing", 12.4, 0.12, 0.12, GOLD, "Metal"))
	table.insert(f, disc("Marble", 12, 0.14, 0.14, MARBLE, "Marble"))
	table.insert(f, disc("InnerGoldRing", 9, 0.16, 0.16, GOLD, "Metal"))
	table.insert(f, disc("Midnight", 8.6, 0.18, 0.18, MIDNIGHT, "Marble"))
	table.insert(f, disc("MoonMedallion", 2.2, 0.2, 0.2, GOLD, "Metal"))
	table.insert(f, disc("MoonInlay", 1.6, 0.22, 0.22, { 236, 238, 246 }, "Marble"))
	for i = 0, 7 do
		local yaw = i * 45
		local len = (i % 2 == 0) and 6 or 4.2
		local mid = 2.4 + len / 2
		local dx, dz = rotY(0, -mid, yaw)
		table.insert(f, part("CompassRay" .. (i + 1), { 0.3, 0.04, len }, { C.x + dx, 0.2, C.z + dz },
			deco({ Yaw = yaw, Color = GOLD, Material = "Metal", CastShadow = false })))
	end
	-- twelve small stars set into the marble ring
	for i = 0, 11 do
		local dx, dz = rotY(0, -10.5, i * 30 + 15)
		table.insert(f, part("RingStar" .. (i + 1), { 0.5, 0.04, 0.5 }, { C.x + dx, 0.15, C.z + dz },
			deco({ Yaw = 45, Color = GOLD, Material = "Metal", CastShadow = false })))
	end

	---------------------------------------------------------------- dance spots (move these in Studio)
	local spots = folder("DanceSpots")
	table.insert(K, spots)
	local angles = { -20, 20, -60, 60 }
	for i, a in ipairs(angles) do
		local x = C.x + 5 * sin(rad(a))
		local z = C.z - 5 * cos(rad(a))
		-- face a point 12 studs past the center toward the moon (+Z)
		local fx, fz = C.x, C.z + 12
		local yaw = math.deg(math.atan2(-(fx - x), -(fz - z)))
		local s = part("Spot" .. i, { 2, 0.2, 2 }, { x, 0.3, z }, deco({ Yaw = yaw, Transparency = 1, Color = { 255, 220, 120 } }))
		s.a.DanceOrder = i
		table.insert(spots.k, s)
	end

	---------------------------------------------------------------- lamps (lit only once the ending starts)
	local lamps = model("Lamps")
	table.insert(K, lamps)
	for i = 0, 7 do
		local a = 22.5 + i * 45
		local x = C.x + 15.5 * sin(rad(a))
		local z = C.z + 15.5 * cos(rad(a))
		local lamp = model("Lamp" .. (i + 1))
		local L = lamp.k
		table.insert(L, part("Base", { 0.7, 1.3, 1.3 }, { x, 0.35, z }, { Shape = "Cylinder", Rot = { 0, 0, 90 }, Color = IRON, Material = "Metal" }))
		table.insert(L, part("Pole", { 8.6, 0.38, 0.38 }, { x, 4.9, z }, { Shape = "Cylinder", Rot = { 0, 0, 90 }, Color = IRON, Material = "Metal" }))
		table.insert(L, part("Collar", { 0.3, 0.7, 0.7 }, { x, 9.25, z }, { Shape = "Cylinder", Rot = { 0, 0, 90 }, Color = GOLD, Material = "Metal", CanCollide = false, CanTouch = false }))
		table.insert(L, part("LanternFrame", { 1.3, 0.2, 1.3 }, { x, 9.5, z }, deco({ Color = IRON, Material = "Metal" })))
		local glass = part("LanternGlass", { 0.95, 1.35, 0.95 }, { x, 10.3, z }, deco({ Color = { 255, 214, 150 }, Material = "Glass", Transparency = 0.25, CastShadow = false }))
		glass.a.RacEndingGlow = true
		table.insert(glass.k, { c = "PointLight", n = "LampLight", p = { Enabled = false, Brightness = 1.35, Range = 17, Color = { 255, 200, 140 }, Shadows = false }, a = {}, k = {} })
		table.insert(L, glass)
		table.insert(L, part("LanternCap", { 1.5, 0.3, 1.5 }, { x, 11.1, z }, deco({ Color = IRON, Material = "Metal" })))
		table.insert(L, part("Finial", { 0.45, 0.45, 0.45 }, { x, 11.45, z }, deco({ Shape = "Ball", Color = GOLD, Material = "Metal" })))
		table.insert(lamps.k, lamp)
	end

	---------------------------------------------------------------- benches facing the circle
	local benches = model("Benches")
	table.insert(K, benches)
	for i, a in ipairs({ 70, 110, 250, 290 }) do
		local bx = C.x + 19 * sin(rad(a))
		local bz = C.z + 19 * cos(rad(a))
		local bench = model("Bench" .. i)
		local function at(lx, ly, lz)
			local dx, dz = rotY(lx, lz, a)
			return { bx + dx, ly, bz + dz }
		end
		table.insert(bench.k, part("Seat", { 5, 0.25, 1.6 }, at(0, 1.5, 0), { Yaw = a, Color = WOOD, Material = "WoodPlanks" }))
		table.insert(bench.k, part("Backrest", { 5, 1.3, 0.2 }, at(0, 2.45, 0.75), { Yaw = a, Color = WOOD, Material = "WoodPlanks" }))
		table.insert(bench.k, part("LegLeft", { 0.3, 1.45, 1.6 }, at(-2.1, 0.72, 0), { Yaw = a, Color = IRON, Material = "Metal" }))
		table.insert(bench.k, part("LegRight", { 0.3, 1.45, 1.6 }, at(2.1, 0.72, 0), { Yaw = a, Color = IRON, Material = "Metal" }))
		table.insert(benches.k, bench)
	end

	---------------------------------------------------------------- hedges + trees
	local garden = model("Garden")
	table.insert(K, garden)
	local G = garden.k
	table.insert(G, part("HedgeWest", { 1.6, 1.8, 28 }, { 124.8, 0.9, 146 }, { Color = HEDGE, Material = "Grass" }))
	table.insert(G, part("HedgeEast", { 1.6, 1.8, 28 }, { 161.2, 0.9, 146 }, { Color = HEDGE, Material = "Grass" }))
	table.insert(G, part("HedgeSouthWest", { 16, 1.8, 1.6 }, { 132, 0.9, 162.4 }, { Color = HEDGE, Material = "Grass" }))
	table.insert(G, part("HedgeSouthEast", { 16, 1.8, 1.6 }, { 154, 0.9, 162.4 }, { Color = HEDGE, Material = "Grass" }))
	local trees = { { 117, 130 }, { 117, 149 }, { 117, 168 }, { 169.5, 130 }, { 169.5, 149 }, { 169.5, 168 }, { 130, 170 }, { 156, 170 }, { 168, 107 }, { 172.5, 117 } }
	for i, xz in ipairs(trees) do
		local x, z = xz[1], xz[2]
		local s = 0.85 + ((i * 37) % 10) / 30
		local tree = model("Tree" .. i)
		table.insert(tree.k, part("Trunk", { 8 * s, 1.5 * s, 1.5 * s }, { x, 4 * s, z }, { Shape = "Cylinder", Rot = { 0, 0, 90 }, Color = { 84, 60, 42 }, Material = "Wood" }))
		table.insert(tree.k, part("Canopy", { 8 * s, 8 * s, 8 * s }, { x, 9.5 * s, z }, deco({ Shape = "Ball", Color = LEAF, Material = "LeafyGrass" })))
		table.insert(tree.k, part("CanopyHigh", { 6 * s, 6 * s, 6 * s }, { x + 0.8, 12 * s, z - 0.6 }, deco({ Shape = "Ball", Color = { 40, 68, 42 }, Material = "LeafyGrass" })))
		table.insert(tree.k, part("CanopySide", { 5.5 * s, 5.5 * s, 5.5 * s }, { x - 1.6, 9 * s, z + 1.2 }, deco({ Shape = "Ball", Color = { 30, 54, 34 }, Material = "LeafyGrass" })))
		table.insert(G, tree)
	end

	---------------------------------------------------------------- escape plaque in front of the dancers
	local plaque = model("EscapePlaque")
	table.insert(K, plaque)
	table.insert(plaque.k, part("Plinth", { 4.4, 1.2, 1.2 }, { C.x, 0.6, C.z + 14.5 }, { Color = { 150, 148, 156 }, Material = "Granite" }))
	local face = part("Face", { 4, 1.6, 0.2 }, { C.x, 1.75, C.z + 14.4 }, { Rot = { 20, 0, 0 }, Color = { 40, 40, 48 }, Material = "Slate", CanCollide = false, CanTouch = false })
	table.insert(face.k, {
		c = "SurfaceGui", n = "PlaqueText", p = { Face = "Front", LightInfluence = 1, SizingMode = "PixelsPerStud", PixelsPerStud = 50 }, a = {},
		k = { { c = "TextLabel", n = "Text", p = {
			Size = { t = "UD2", v = { 1, 0, 1, 0 } }, BackgroundTransparency = 1, TextScaled = true, Font = "Garamond",
			TextColor3 = { 236, 204, 128 }, Text = "20 HOUR WEEKS\nWE MADE IT OUT OF THE RAC",
		}, a = {}, k = {} } },
	})
	table.insert(plaque.k, face)

	---------------------------------------------------------------- distant hills + treeline (horizon silhouette under the moon)
	local horizon = model("Horizon")
	table.insert(K, horizon)
	local hills = { { 143, 420, 440, 30 }, { 30, 380, 400, 26 }, { 262, 365, 380, 34 }, { -40, 520, 560, 44 }, { 330, 520, 540, 40 }, { -520, 330, 420, 28 }, { 600, 470, 420, 30 } } -- Hill6/Hill7 moved away from the RAC (WOR-14)
	for i, h in ipairs(hills) do
		local size, top = h[3], h[4]
		table.insert(horizon.k, part("Hill" .. i, { size, size, size }, { h[1], top - size / 2, h[2] }, deco({ Shape = "Ball", Color = HILL, Material = "Grass", CastShadow = false })))
	end
	for i = 0, 15 do
		local x = 100 + i * 6.2 + ((i * 13) % 5)
		local z = 182 + ((i * 7) % 4) * 3.5
		local s = 0.9 + ((i * 29) % 10) / 18
		local pine = model("Pine" .. (i + 1))
		table.insert(pine.k, part("Trunk", { 4 * s, 0.9 * s, 0.9 * s }, { x, 2 * s, z }, deco({ Shape = "Cylinder", Rot = { 0, 0, 90 }, Color = { 60, 44, 32 }, Material = "Wood" })))
		table.insert(pine.k, part("Lower", { 7 * s, 7 * s, 7 * s }, { x, 6 * s, z }, deco({ Shape = "Ball", Color = { 20, 40, 28 }, Material = "LeafyGrass" })))
		table.insert(pine.k, part("Upper", { 4.6 * s, 4.6 * s, 4.6 * s }, { x, 10 * s, z }, deco({ Shape = "Ball", Color = { 24, 46, 32 }, Material = "LeafyGrass" })))
		table.insert(horizon.k, pine)
	end

	---------------------------------------------------------------- invisible boundary (the map ends past the plaza)
	local bounds = folder("Boundary")
	table.insert(K, bounds)
	local function wall(n, size, pos)
		return part(n, size, pos, { Transparency = 1, CanCollide = true, CanQuery = false, CanTouch = false, CastShadow = false })
	end
	table.insert(bounds.k, wall("West", { 1, 16, 97.6 }, { 110.5, 8, 126.7 }))
	table.insert(bounds.k, wall("East", { 1, 16, 121.1 }, { 177.5, 8, 114.95 }))
	table.insert(bounds.k, wall("South", { 68, 16, 1 }, { 144, 8, 175.5 }))
	table.insert(bounds.k, wall("NorthEast", { 22.6, 16, 1 }, { 166.45, 8, 54.4 }))

	---------------------------------------------------------------- backup trigger pad on the patio
	table.insert(K, part("EndingTrigger", { 21.4, 8, 20.6 }, { 143.3, 4, 66.9 },
		{ Transparency = 1, CanCollide = false, CanQuery = false, CanTouch = true, CastShadow = false }))

	return root
end

return PlazaSpec
