-- LockerExtension (WOR-52 phase 2, staged Dec 23 2026). NOT DEPLOYED.
-- Extends the VB locker rooms into the empty back space west of the women's room
-- (X -47.2..-23.2, Z -2.8..33.3) after the rbSWAP (women's = -X room, men's = +X room).
--   variant "A": the whole back space joins the women's (-X) room through one opening in the
--                women's west wall at Z 28.30..31.80.
--   variant "B": split at Z 18. South bay = women's, reached through an opening in the women's
--                south wall (X -18.90..-15.40) and the south strip. North bay = men's, reached
--                through an opening in the men's south wall (X -7.75..-4.25), west along the south
--                strip and north up a passage along the west side of the back space.
-- Wall openings are cut at runtime: every collidable part lying inside the opening box is
-- replaced by side + header pieces (originals are kept, invisible and non-colliding, tagged).
-- No lights, no Neon, no GUIs. Names avoid "door", "ATHLETIC", "OFFICE" and "entry".
-- Selected by Config.LOCKER_EXT_VARIANT ("A" | "B" | nil). nil = does nothing.

local LockerExtension = {}

local FLOOR = 0.0 -- floor top
local WALL_TOP = 8.42 -- locker-room wall top
local OPEN_H = 7.0 -- opening height
local CEIL_Y = 8.45 -- extension ceiling underside

local WALL_COLOR = Color3.fromRGB(244, 241, 234)
local TILE_COLOR = Color3.fromRGB(214, 198, 176)
local FLOOR_COLOR = Color3.fromRGB(150, 140, 126)
local CEIL_COLOR = Color3.fromRGB(232, 230, 224)
local GRID_COLOR = Color3.fromRGB(200, 200, 196)
local WOOD = Color3.fromRGB(150, 112, 72)
local PARTITION = Color3.fromRGB(120, 124, 126)
local WHITE = Color3.fromRGB(236, 236, 232)
local CHROME = Color3.fromRGB(190, 194, 198)
local CURTAIN = Color3.fromRGB(0, 82, 57)

local stats

local function mk(parent, name, x1, x2, y1, y2, z1, z2, color, mat, collide, transp, noCount)
	local p = Instance.new("Part")
	p.Name = name
	p.Size = Vector3.new(math.max(x2 - x1, 0.05), math.max(y2 - y1, 0.05), math.max(z2 - z1, 0.05))
	p.CFrame = CFrame.new((x1 + x2) / 2, (y1 + y2) / 2, (z1 + z2) / 2)
	p.Color = color
	p.Material = mat or Enum.Material.SmoothPlastic
	p.Anchored = true
	p.CanCollide = collide == true
	p.CanQuery = collide == true
	p.CanTouch = false
	p.CastShadow = false
	p.Transparency = transp or 0
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	if not noCount then stats.parts += 1 end
	return p
end

local function aabb(p)
	local cf, s = p.CFrame, p.Size
	local r, u, l = cf.RightVector, cf.UpVector, cf.LookVector
	local ex = Vector3.new(
		0.5 * (math.abs(r.X) * s.X + math.abs(u.X) * s.Y + math.abs(l.X) * s.Z),
		0.5 * (math.abs(r.Y) * s.X + math.abs(u.Y) * s.Y + math.abs(l.Y) * s.Z),
		0.5 * (math.abs(r.Z) * s.X + math.abs(u.Z) * s.Y + math.abs(l.Z) * s.Z))
	return cf.Position - ex, cf.Position + ex
end

-- Cut an opening through every collidable axis-aligned wall part inside box b = {x1,x2,y1,y2,z1,z2}.
-- axis = "Z": wall runs along Z (opening spans b.z1..b.z2). axis = "X": wall runs along X.
-- rbPHASE2b: Terrain is a BasePart, so it used to be reported as CUTSKIP. Check the real voxels in the opening box
-- (plus 0.5 stud into the strip and the room) and clear any solid terrain strictly inside the opening box.
local function terrainCheck(label, b)
	local ok, err = pcall(function()
		local terr = workspace.Terrain
		local region = Region3.new(Vector3.new(b[1], b[3], b[5] - 0.5), Vector3.new(b[2], b[4], b[6] + 0.5)):ExpandToGrid(4)
		local mats, occ = terr:ReadVoxels(region, 4)
		local mn = region.CFrame.Position - region.Size / 2
		local solid, total = 0, 0
		for x = 1, occ.Size.X do
			for y = 1, occ.Size.Y do
				for z = 1, occ.Size.Z do
					total += 1
					if occ[x][y][z] > 0 and mats[x][y][z] ~= Enum.Material.Air then
						-- voxel cell bounds; count only cells that overlap the opening box itself
						local c0 = mn + Vector3.new((x - 1) * 4, (y - 1) * 4, (z - 1) * 4)
						local c1 = c0 + Vector3.new(4, 4, 4)
						if c1.X > b[1] and c0.X < b[2] and c1.Y > b[3] and c0.Y < b[4] and c1.Z > b[5] and c0.Z < b[6] then
							solid += 1
						end
					end
				end
			end
		end
		print(string.format("RACLOCKEREXT|TERRAIN|%s|solidVoxels=%d|checked=%d", label, solid, total))
		if solid > 0 then
			local size = Vector3.new(b[2] - b[1], b[4] - b[3], b[6] - b[5])
			terr:FillBlock(CFrame.new((b[1] + b[2]) / 2, (b[3] + b[4]) / 2, (b[5] + b[6]) / 2), size, Enum.Material.Air)
			print(string.format("RACLOCKEREXT|TERRAINCLEAR|%s|solidVoxels=%d|X %.2f..%.2f|Y %.2f..%.2f|Z %.2f..%.2f|cleared to Air", label, solid, b[1], b[2], b[3], b[4], b[5], b[6]))
		end
	end)
	if not ok then
		print(string.format("RACLOCKEREXT|TERRAIN|%s|solidVoxels=unknown|err=%s", label, tostring(err)))
	end
end

local function cutOpening(folder, label, axis, b)
	local cut = 0
	local cands = {}
	for _, d in ipairs(workspace:GetDescendants()) do
		if d:IsA("BasePart") and not d:IsA("Terrain") and d.CanCollide and not d:IsDescendantOf(folder) then -- rbPHASE2b: Terrain is a BasePart whose box spans the map; checked by voxels instead
			local lo, hi = aabb(d)
			-- walls only: full-height parts (fixtures, shelves and shower backs are shorter)
			local wallLike = (hi.Y - lo.Y) >= 7.5 and lo.Y <= 0.2
			if wallLike and lo.X < b[2] - 0.01 and hi.X > b[1] + 0.01 and lo.Y < b[4] - 0.01 and hi.Y > b[3] + 0.01
				and lo.Z < b[6] - 0.01 and hi.Z > b[5] + 0.01 then
				table.insert(cands, { p = d, lo = lo, hi = hi })
			end
		end
	end
	for _, c in ipairs(cands) do
		local p, lo, hi = c.p, c.lo, c.hi
		local _, _, _, r00, r01, r02, r10, r11, r12, r20, r21, r22 = p.CFrame:GetComponents()
		local function axisVec(a, b, c) return math.max(math.abs(a), math.abs(b), math.abs(c)) > 0.999 end
		local aligned = axisVec(r00, r10, r20) and axisVec(r01, r11, r21) and axisVec(r02, r12, r22) -- 90-degree rotations are axis-aligned too
		if p:IsA("Part") and aligned then
			local grp = Instance.new("Folder")
			grp.Name = label .. "_WallPieces"
			grp.Parent = folder
			local a1, a2, o1, o2
			if axis == "Z" then a1, a2, o1, o2 = lo.Z, hi.Z, b[5], b[6] else a1, a2, o1, o2 = lo.X, hi.X, b[1], b[2] end
			local function piece(nm, s1, s2, y1, y2)
				if s2 - s1 < 0.02 or y2 - y1 < 0.02 then return end
				local q
				if axis == "Z" then
					q = mk(grp, nm, lo.X, hi.X, y1, y2, s1, s2, p.Color, p.Material, true, p.Transparency, true)
				else
					q = mk(grp, nm, s1, s2, y1, y2, lo.Z, hi.Z, p.Color, p.Material, true, p.Transparency, true)
				end
				stats.pieces += 1
				return q
			end
			piece(label .. "_SideA", a1, math.max(a1, o1), lo.Y, hi.Y)
			piece(label .. "_SideB", math.min(a2, o2), a2, lo.Y, hi.Y)
			piece(label .. "_Header", math.max(a1, o1), math.min(a2, o2), math.max(lo.Y, b[4]), hi.Y)
			p:SetAttribute("RacLockerExtOrigTransp", p.Transparency)
			p:SetAttribute("RacLockerExtCut", label)
			p.Transparency = 1
			p.CanCollide = false
			p.CanQuery = false
			p.CanTouch = false
			cut += 1
			print(string.format("RACLOCKEREXT|CUT|%s|%s|X %.2f..%.2f|Y %.2f..%.2f|Z %.2f..%.2f", label, p:GetFullName(), lo.X, hi.X, lo.Y, hi.Y, lo.Z, hi.Z))
		else
			warn(string.format("RACLOCKEREXT|CUTSKIP|%s|%s|%s|not an axis-aligned Part", label, p:GetFullName(), p.ClassName))
			stats.skipped += 1
		end
	end
	stats.openings += 1
	return cut
end

-- Wall along Z at fixed X (x1..x2), from z1 to z2, with finishes: beige tile wainscot to 4.5 and a cap.
local function wallZ(folder, name, x1, x2, z1, z2, faceBoth)
	mk(folder, name, x1, x2, FLOOR - 0.1, WALL_TOP, z1, z2, WALL_COLOR, Enum.Material.SmoothPlastic, true)
	local t = 0.06
	mk(folder, name .. "_Wainscot", x1 - t, x2 + t, FLOOR, 4.5, z1, z2, TILE_COLOR, Enum.Material.CeramicTiles, false)
	mk(folder, name .. "_WainscotCap", x1 - t - 0.02, x2 + t + 0.02, 4.5, 4.7, z1, z2, TILE_COLOR, Enum.Material.CeramicTiles, false)
end

-- Wall along X at fixed Z.
local function wallX(folder, name, z1, z2, x1, x2)
	mk(folder, name, x1, x2, FLOOR - 0.1, WALL_TOP, z1, z2, WALL_COLOR, Enum.Material.SmoothPlastic, true)
	local t = 0.06
	mk(folder, name .. "_Wainscot", x1, x2, FLOOR, 4.5, z1 - t, z2 + t, TILE_COLOR, Enum.Material.CeramicTiles, false)
	mk(folder, name .. "_WainscotCap", x1, x2, 4.5, 4.7, z1 - t - 0.02, z2 + t + 0.02, TILE_COLOR, Enum.Material.CeramicTiles, false)
end

local function invisibleWall(folder, name, x1, x2, z1, z2)
	mk(folder, name, x1, x2, FLOOR - 0.1, WALL_TOP + 0.4, z1, z2, WALL_COLOR, Enum.Material.SmoothPlastic, true, 1)
end

local function ceiling(folder, name, x1, x2, z1, z2)
	mk(folder, name, x1, x2, CEIL_Y, CEIL_Y + 0.2, z1, z2, CEIL_COLOR, Enum.Material.Plaster, true)
	local x = math.ceil(x1 / 4) * 4
	while x < x2 - 0.1 do
		if x > x1 + 0.1 then
			mk(folder, name .. "_GridX", x - 0.04, x + 0.04, CEIL_Y - 0.05, CEIL_Y, z1, z2, GRID_COLOR, Enum.Material.SmoothPlastic, false)
		end
		x += 4
	end
	local z = math.ceil(z1 / 4) * 4
	while z < z2 - 0.1 do
		if z > z1 + 0.1 then
			mk(folder, name .. "_GridZ", x1, x2, CEIL_Y - 0.05, CEIL_Y, z - 0.04, z + 0.04, GRID_COLOR, Enum.Material.SmoothPlastic, false)
		end
		z += 4
	end
end

-- Locker cubby bank running along Z. x1..x2 = depth, open face toward +X if face = 1 else -X.
local function lockerBank(folder, name, x1, x2, z1, z2, cells)
	mk(folder, name .. "_Body", x1, x2, FLOOR, 6.6, z1, z2, WOOD, Enum.Material.Wood, true)
	mk(folder, name .. "_Base", x1 - 0.05, x2 + 0.05, FLOOR, 0.3, z1, z2, WOOD, Enum.Material.Wood, false)
	local step = (z2 - z1) / cells
	for i = 0, cells do
		local z = z1 + i * step
		mk(folder, name .. "_Divider" .. i, x1 - 0.04, x2 + 0.04, FLOOR, 6.6, z - 0.04, z + 0.04, WOOD, Enum.Material.Wood, false)
	end
	mk(folder, name .. "_Shelf", x1, x2, 4.6, 4.68, z1, z2, WOOD, Enum.Material.Wood, false)
end

local function bench(folder, name, x1, x2, z1, z2)
	mk(folder, name .. "_Seat", x1, x2, 1.35, 1.5, z1, z2, WOOD, Enum.Material.Wood, true)
	mk(folder, name .. "_LegA", (x1 + x2) / 2 - 0.1, (x1 + x2) / 2 + 0.1, FLOOR, 1.35, z1 + 0.4, z1 + 0.6, CHROME, Enum.Material.Metal, false)
	mk(folder, name .. "_LegB", (x1 + x2) / 2 - 0.1, (x1 + x2) / 2 + 0.1, FLOOR, 1.35, z2 - 0.6, z2 - 0.4, CHROME, Enum.Material.Metal, false)
end

-- Shower stalls along the west wall, open toward +X.
local function showers(folder, name, x1, x2, z1, n)
	local w = 1.6
	for i = 0, n do
		local z = z1 + i * w
		mk(folder, name .. "_Pier" .. i, x1, x2, FLOOR, 7.1, z - 0.12, z + 0.12, WHITE, Enum.Material.CeramicTiles, true)
	end
	mk(folder, name .. "_Back", x1, x1 + 0.12, FLOOR, 7.1, z1, z1 + n * w, WHITE, Enum.Material.SmoothPlastic, false)
	for i = 0, n - 1 do
		local z = z1 + i * w
		mk(folder, name .. "_CurtainRod" .. i, x2 - 0.1, x2, 6.7, 6.8, z + 0.12, z + w - 0.12, CHROME, Enum.Material.Metal, false)
		mk(folder, name .. "_Curtain" .. i, x2 - 0.08, x2 - 0.03, 0.8, 6.7, z + 0.12, z + w * 0.55, CURTAIN, Enum.Material.Fabric, false)
	end
end

-- Toilet stalls along the west wall, open toward +X, grey partitions.
local function stalls(folder, name, x1, x2, z1, n)
	local w = 1.8
	for i = 0, n do
		local z = z1 + i * w
		mk(folder, name .. "_Partition" .. i, x1, x2, 0.3, 6.0, z - 0.06, z + 0.06, PARTITION, Enum.Material.SmoothPlastic, true)
	end
	for i = 0, n - 1 do
		local z = z1 + i * w
		mk(folder, name .. "_Front" .. i, x2 - 0.08, x2, 0.3, 6.0, z + 0.06, z + w - 0.06, PARTITION, Enum.Material.SmoothPlastic, true)
		mk(folder, name .. "_Bowl" .. i, x1 + 0.1, x1 + 1.4, FLOOR, 1.3, z + 0.5, z + 1.3, WHITE, Enum.Material.Marble, false)
	end
end

-- Hide (runtime only, never destroyed) short collidable fixtures that stand inside a wall opening,
-- e.g. the shower / toilet stall backs against the south walls. Original state kept in attributes.
local function clearOpeningFixtures(label, b)
	local n = 0
	for _, d in ipairs(workspace:GetDescendants()) do
		if d:IsA("BasePart") and not d:IsA("Terrain") and d.CanCollide and not d:GetAttribute("RacLockerExtCut") then
			local lo, hi = aabb(d)
			local short = not ((hi.Y - lo.Y) >= 7.5 and lo.Y <= 0.2)
			local inBand = hi.Y > 0.6 and lo.Y < OPEN_H
			if short and inBand and lo.X < b[2] - 0.01 and hi.X > b[1] + 0.01 and lo.Z < b[6] - 0.01 and hi.Z > b[5] + 0.01 then
				d:SetAttribute("RacLockerExtOrigTransp", d.Transparency)
				d:SetAttribute("RacLockerExtCut", label)
				d.Transparency = 1
				d.CanCollide = false
				d.CanQuery = false
				d.CanTouch = false
				n += 1
				stats.cleared += 1
				print(string.format("RACLOCKEREXT|CLEAR|%s|%s|X %.2f..%.2f|Y %.2f..%.2f|Z %.2f..%.2f", label, d:GetFullName(), lo.X, hi.X, lo.Y, hi.Y, lo.Z, hi.Z))
			end
		end
	end
	return n
end

local function shellSeal(folder, variant)
	-- Back space mesh (rear_bathrooms) is non-collidable; the only collision there is the north wall
	-- (Z 33.30..33.70). Seal west and south with invisible collision, and give the floor west of
	-- X -35.39 (where the floor collision slab ends) an invisible collision floor.
	invisibleWall(folder, "Ext_SealWest", -47.45, -47.15, -3.05, 33.35)
	invisibleWall(folder, "Ext_SealSouth", -47.45, -34.85, -3.10, -2.77)
	mk(folder, "Ext_FloorCollisionWest", -47.20, -35.34, -0.40, FLOOR, -2.80, 33.30, FLOOR_COLOR, Enum.Material.SmoothPlastic, true, 1)
	if variant == "A" then
		-- The women's west wall ends at Z 3.38, so the back space opens south around its end into the
		-- south strip (Z -2.77..3.37), which runs east to the east passage and the lobby.
		-- Close that gap in line with the women's west wall.
		invisibleWall(folder, "Ext_SealStripWest", -23.28, -22.76, -2.80, 3.75)
	end
end

local function finishes(folder, name, x1, x2, z1, z2)
	-- floor tile over the mesh floor (mesh floor top ~0.08), kept thin
	mk(folder, name .. "_FloorTile", x1, x2, 0.06, 0.10, z1, z2, FLOOR_COLOR, Enum.Material.CeramicTiles, false)
	ceiling(folder, name .. "_Ceiling", x1, x2, z1, z2)
end

local function buildA(folder)
	shellSeal(folder, "A")
	local cut = cutOpening(folder, "WomensWestOpening", "Z", { -23.45, -22.10, 0.15, OPEN_H, 28.30, 31.80 })
	-- interior finish liners on the mesh walls
	wallZ(folder, "Ext_WestLiner", -47.15, -46.90, -2.77, 33.30)
	wallX(folder, "Ext_SouthLiner", -2.77, -2.52, -46.90, -23.28)
	wallX(folder, "Ext_NorthLiner", 33.05, 33.30, -46.90, -23.28)
	finishes(folder, "Ext", -47.15, -23.28, -2.77, 33.30)
	showers(folder, "WomensExt_Showers", -46.90, -43.40, -2.40, 3)
	stalls(folder, "WomensExt_Stalls", -46.90, -43.60, 9.0, 3)
	lockerBank(folder, "WomensExt_LockersA", -38.00, -36.40, 0.0, 26.0, 8)
	lockerBank(folder, "WomensExt_LockersB", -30.20, -28.60, 0.0, 26.0, 8)
	bench(folder, "WomensExt_Bench", -33.80, -32.60, 2.0, 24.0)
	return cut
end

local function buildB(folder)
	shellSeal(folder, "B")
	-- south strip: seal its east end from the east passage (X 0.18..5.97) and give it a ceiling
	invisibleWall(folder, "Strip_SealEast", 0.18, 0.50, -2.77, 3.37)
	mk(folder, "Strip_FloorTile", -47.15, 0.18, 0.06, 0.10, -2.77, 3.37, FLOOR_COLOR, Enum.Material.CeramicTiles, false)
	mk(folder, "Strip_Ceiling", -47.15, 0.18, CEIL_Y, CEIL_Y + 0.2, -2.77, 3.37, CEIL_COLOR, Enum.Material.Plaster, true)
	-- openings
	local cw = cutOpening(folder, "WomensSouthOpening", "X", { -18.60, -15.50, 0.15, OPEN_H, 3.20, 4.15 })
	clearOpeningFixtures("WomensSouthOpening", { -18.60, -15.50, 0.15, OPEN_H, 3.66, 3.95 })
	local cm = cutOpening(folder, "MensSouthOpening", "X", { -7.10, -4.20, 0.15, OPEN_H, 3.20, 4.15 })
	clearOpeningFixtures("MensSouthOpening", { -7.10, -4.20, 0.15, OPEN_H, 3.66, 3.95 })
	-- finishes
	wallZ(folder, "Ext_WestLiner", -47.15, -46.90, -2.77, 33.30)
	wallX(folder, "Ext_NorthLiner", 33.05, 33.30, -46.90, -23.28)
	finishes(folder, "Ext", -47.15, -23.28, -2.77, 33.30)
	-- split at Z 18: partition from the west passage wall to the women's west wall
	wallX(folder, "Split_Partition", 17.80, 18.20, -43.00, -23.28)
	-- men's passage along the west side, X -46.90..-43.00, from the south strip up into the north bay
	wallZ(folder, "MensPassage_EastWall", -43.00, -42.70, 0.20, 18.20) -- south end open to the men's south lane
	-- Separate the two routes through the south strip:
	--   north lane Z 0.50..3.37 = women's, from WomensSouthOpening west into the south bay
	--   south lane Z -2.77..0.20 = men's, from MensSouthOpening west into the west passage
	wallX(folder, "Strip_LaneDivider", 0.20, 0.50, -43.00, -7.45)
	wallZ(folder, "Strip_MensLaneWestEnd", -43.00, -42.70, 0.20, 3.37) -- north lane stops at the west passage wall
	-- (MensPassage_EastWall closes the passage's east side; the divider ends on it)
	wallZ(folder, "Strip_WomensLaneEastEnd", -7.45, -7.15, 0.50, 3.37) -- men's opening cannot enter the women's lane
	-- south bay (women's), furniture kept north of the strip lanes (Z >= 3.6)
	showers(folder, "WomensExt_Showers", -42.60, -39.20, 3.80, 3)
	stalls(folder, "WomensExt_Stalls", -42.60, -39.40, 9.6, 3)
	lockerBank(folder, "WomensExt_Lockers", -30.20, -28.60, 4.0, 16.5, 5)
	bench(folder, "WomensExt_Bench", -33.80, -32.60, 4.5, 15.5)
	-- north bay (men's)
	lockerBank(folder, "MensExt_LockersA", -41.80, -40.20, 19.5, 32.0, 5)
	lockerBank(folder, "MensExt_LockersB", -30.20, -28.60, 19.5, 32.0, 5)
	bench(folder, "MensExt_Bench", -36.40, -35.20, 20.5, 31.0)
	mk(folder, "MensExt_SinkCounter", -39.50, -34.50, 2.40, 2.56, 32.10, 33.05, TILE_COLOR, Enum.Material.CeramicTiles, true)
	mk(folder, "MensExt_SinkBase", -39.50, -34.50, FLOOR, 2.40, 32.20, 33.05, WOOD, Enum.Material.Wood, true)
	return cw, cm
end

-- Variant C: both rooms extend straight back (south) into the unused south strip Z -2.77..3.37.
-- Women's part X -22.76..-11.27, men's part X -11.27..0.15, sealed divider between them on the line of the
-- wall between the rooms (X -11.48..-11.05). West end sealed in line with the women's west wall, east end
-- sealed from the east passage. South side is closed by the training-room north wall / map collision.
local function buildC(folder)
	invisibleWall(folder, "Strip_SealWest", -23.28, -22.76, -2.80, 3.75)
	invisibleWall(folder, "Strip_SealEast", 0.18, 0.50, -2.77, 3.37)
	wallZ(folder, "Strip_RoomDivider", -11.48, -11.05, -2.77, 3.37)
	-- openings in each room's south wall
	local cw = cutOpening(folder, "WomensSouthOpening", "X", { -18.60, -15.50, 0.15, OPEN_H, 3.20, 4.15 })
	terrainCheck("WomensSouthOpening", { -18.60, -15.50, 0.15, OPEN_H, 3.20, 4.15 })
	clearOpeningFixtures("WomensSouthOpening", { -18.60, -15.50, 0.15, OPEN_H, 3.66, 3.95 })
	-- men's opening in the walkable end-room doorway area X -7.00..-4.05 (rbPHASE2; east edge kept off the shower divider at X -4.03; the chest moves to the new south wall).
	-- Only the south wall layers are cut (Z 3.20..4.15); the end-room header at Z 5.78..6.02, Y 7.39+ is untouched.
	local cm = cutOpening(folder, "MensSouthOpening", "X", { -7.00, -4.05, 0.15, OPEN_H, 3.20, 4.15 })
	terrainCheck("MensSouthOpening", { -7.00, -4.05, 0.15, OPEN_H, 3.20, 4.15 })
	clearOpeningFixtures("MensSouthOpening", { -7.00, -4.05, 0.15, OPEN_H, 3.66, 3.95 }) -- shower stall back against the south wall
	-- finishes
	mk(folder, "Strip_FloorTile", -22.76, 0.15, 0.06, 0.10, -2.77, 3.37, FLOOR_COLOR, Enum.Material.CeramicTiles, false)
	mk(folder, "Strip_Ceiling", -22.76, 0.15, CEIL_Y, CEIL_Y + 0.2, -2.77, 3.37, CEIL_COLOR, Enum.Material.Plaster, true)
	wallX(folder, "Strip_SouthLinerW", -2.77, -2.52, -22.76, -11.48)
	wallX(folder, "Strip_SouthLinerM", -2.77, -2.52, -11.05, 0.15)
	wallZ(folder, "Strip_WestLiner", -22.76, -22.51, -2.52, 3.37)
	wallZ(folder, "Strip_EastLiner", -0.10, 0.15, -2.52, 3.37)
	return cw + cm
end

function LockerExtension.build(folder, variant)
	if variant ~= "A" and variant ~= "B" and variant ~= "C" then
		print("RACLOCKEREXT|SUMMARY|variant=nil|built=false")
		return
	end
	stats = { parts = 0, pieces = 0, openings = 0, skipped = 0, cleared = 0 }
	local root = Instance.new("Folder")
	root.Name = "LockerExtension"
	root.Parent = folder
	local cuts
	if variant == "A" then
		cuts = buildA(root)
	elseif variant == "C" then
		cuts = buildC(root)
	else
		local a, b = buildB(root)
		cuts = a + b
	end
	local lights, neon = 0, 0
	for _, d in ipairs(root:GetDescendants()) do
		if d:IsA("Light") then lights += 1 end
		if d:IsA("BasePart") and d.Material == Enum.Material.Neon then neon += 1 end
	end
	for _, d in ipairs(workspace:GetDescendants()) do
		if d:IsA("BasePart") and not d:IsDescendantOf(root) then
			local p = d.CFrame.Position
			if p.X >= -47.2 and p.X <= -23.2 and p.Z >= -2.8 and p.Z <= 33.3 and p.Y >= 0 and p.Y <= 8.5 then
				if d.Material == Enum.Material.Neon and d.Transparency < 1 then neon += 1 end
				for _, c in ipairs(d:GetChildren()) do
					if c:IsA("Light") then lights += 1 end
				end
			end
		end
	end
	local south, north = "womens", "womens"
	if variant == "B" then north = "mens" end
	print(string.format("RACLOCKEREXT|SUMMARY|variant=%s|parts=%d|wallPieces=%d|openings=%d|cutWalls=%d|cutSkipped=%d|lights=%d|neon=%d|southBay=%s|northBay=%s|clearedFixtures=%d",
		variant, stats.parts, stats.pieces, stats.openings, cuts, stats.skipped, lights, neon, south, north, stats.cleared))
end

return LockerExtension
