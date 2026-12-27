-- Script (RunContext = Server): ReplicatedStorage/JayModules/RacSpeedrunMemorial
-- Speedrun memorial (Gabe, Dec 23 2026 6:07 PM): "There is a gap into the wall in the Joe Wirth room and I like that
-- it's like an Easter egg and I want a pedestal with the fastest time using glitches ever by Eric Metcalf 2:57:38 and
-- make a cool speedrun memorial in there."
--
-- Where (6:43 PM, candidate 1): the north half of the east restroom behind the Joe Wirth part (floor 2),
-- X 34.73..48.51, Z 2.04..14.46, entered through the collision gap in its west wall at X 33.83..34.73, Z 4.90..8.10,
-- reached from the Joe Wirth room through the locker/bench room. The gap is left exactly as it is.
-- Measured offline (sim rebuilt2): floor collision top Y 12.27 (floor collider Y 11.87..12.27), ceiling underside
-- Y 20.79. Urinal dividers along the south wall reach Z 3.74. East wall inner face X 48.51.
--
-- v12 (Gabe Dec 26 7:30 PM ET): time changed to 2:36:00.
-- v4 (Gabe 7:15 PM): record renamed to LUKE METCALF / 2:45:31 (plaque, banner, splits FINAL line).
-- The four toilet stalls along the north wall (RAC_Tour.stall_walls24..27 + toilet24..27, base map geometry that is
-- not in the Rojo source) are removed at runtime, only inside this room. No _Collision part belongs to them.
-- Two empty gold frames with matting, a blank canvas (ConradCanvas / BuhrCanvas, outward face = Front) and a gold
-- name plaque are mounted flush on the freed north wall.
-- The old west-strip placement (public hallway, X 6.08, Z 30.30) is gone; this script builds nothing there and adds
-- no walls anywhere.
--
-- Memorial against the east wall, centred on Z 6.5, facing west toward the entrance gap:
--   marble pedestal + gold trophy, engraved plaque, velvet rope on brass posts, framed "WORLD RECORD - GLITCHED%"
--   banner and splits board (segment names + FINAL 2:57.38 only) on the east wall above, laurel branches.
-- Labels: TextScaled + UIPadding 7%.
-- Total darkness: no Lights, no Neon, SurfaceGuis LightInfluence 1 / AlwaysOnTop false. No name contains "door".
-- Logs: SPEEDRUNMEMORIAL|...

local Workspace = game:GetService("Workspace")

local function log(fmt: string, ...)
	print("SPEEDRUNMEMORIAL|" .. string.format(fmt, ...))
end

local FOLDER_NAME = "RacSpeedrunMemorial"
local ROOM = "EastRestroomNorth"

-- geometry (world studs)
local FLOOR_Y = 12.27
local CEIL_Y = 20.79
local EAST_FACE = 48.51 -- inner face of the restroom east wall
local WEST_FACE = 34.73 -- inner face of the restroom west wall
local CZ = 6.50 -- centre line, facing the entrance gap Z 4.90..8.10
local PED_X = 47.35 -- pedestal centre
local YAW = 90 -- facing west (-X)
local GAP = { x0 = 33.83, x1 = 34.73, z0 = 4.90, z1 = 8.10 }

local MARBLE = Color3.fromRGB(226, 222, 214)
local MARBLE_DARK = Color3.fromRGB(168, 164, 158)
local GOLD = Color3.fromRGB(196, 156, 62)
local GOLD_DARK = Color3.fromRGB(150, 116, 44)
local BRASS = Color3.fromRGB(170, 132, 58)
local VELVET = Color3.fromRGB(92, 10, 22)
local FRAME = Color3.fromRGB(48, 30, 18)
local PLAQUE_BG = Color3.fromRGB(24, 18, 14)
local BOARD_BG = Color3.fromRGB(18, 20, 22)
local CREAM = Color3.fromRGB(236, 222, 184)

local model: Model
local count = 0

local function mk(name: string, size: Vector3, cf: CFrame, color: Color3, mat: Enum.Material, opts: { [string]: any }?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = mat
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	if opts then
		for k, v in pairs(opts) do
			(p :: any)[k] = v
		end
	end
	p.Parent = model
	count += 1
	return p
end

local function box(name, x0, x1, y0, y1, z0, z1, color, mat, opts)
	return mk(name, Vector3.new(x1 - x0, y1 - y0, z1 - z0), CFrame.new((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2), color, mat, opts)
end

-- vertical cylinder (axis Y)
local function vcyl(name, x, y, z, height, dia, color, mat)
	return mk(name, Vector3.new(height, dia, dia), CFrame.new(x, y, z) * CFrame.Angles(0, 0, math.rad(90)), color, mat, { Shape = Enum.PartType.Cylinder })
end

local function label(parent: BasePart, face: Enum.NormalId, lines: { { text: string, color: Color3?, font: Enum.Font?, weight: number? } })
	local gui = Instance.new("SurfaceGui")
	gui.Name = "MemorialText"
	gui.Face = face
	gui.LightInfluence = 1
	gui.AlwaysOnTop = false
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 60
	gui.Parent = parent
	local total = 0
	for _, l in ipairs(lines) do
		total += l.weight or 1
	end
	local y = 0
	for i, l in ipairs(lines) do
		local h = (l.weight or 1) / total
		local t = Instance.new("TextLabel")
		t.Name = "Line" .. i
		t.BackgroundTransparency = 1
		t.Size = UDim2.new(1, 0, h, 0)
		t.Position = UDim2.new(0, 0, y, 0)
		t.Font = l.font or Enum.Font.Garamond
		t.TextScaled = true
		t.TextWrapped = true
		t.TextColor3 = l.color or CREAM
		t.Text = l.text
		local pad = Instance.new("UIPadding")
		pad.PaddingLeft = UDim.new(0.07, 0)
		pad.PaddingRight = UDim.new(0.07, 0)
		pad.PaddingTop = UDim.new(0.07, 0)
		pad.PaddingBottom = UDim.new(0.07, 0)
		pad.Parent = t
		local c = Instance.new("UITextSizeConstraint")
		c.MaxTextSize = 100
		c.Parent = t
		t.Parent = gui
		y += h
	end
end

-------------------------------------------------------------------- build
local buildFrames: () -> ()
local paintCanvases: () -> ()

local function build()
	local F = FLOOR_Y
	local PX, PZ = PED_X, CZ
	-- pedestal (marble), front faces -X (west, toward the entrance gap); extents along X, width along Z
	box("MemorialPedestalBase", PX - 1.1, PX + 1.1, F, F + 0.35, PZ - 1.5, PZ + 1.5, MARBLE_DARK, Enum.Material.Marble, { CanCollide = true, CanQuery = true })
	box("MemorialPedestal", PX - 0.8, PX + 0.8, F + 0.35, F + 3.05, PZ - 1.15, PZ + 1.15, MARBLE, Enum.Material.Marble, { CanCollide = true, CanQuery = true })
	box("MemorialPedestalCap", PX - 1.0, PX + 1.0, F + 3.05, F + 3.3, PZ - 1.35, PZ + 1.35, MARBLE_DARK, Enum.Material.Marble, { CanCollide = true, CanQuery = true })
	local pedTop = F + 3.3
	local front = PX - 0.8 -- west face of the body

	-- engraved plaque on the pedestal front (west face = Left)
	box("MemorialPlaqueTrim", front - 0.035, front - 0.005, F + 0.77, F + 2.68, PZ - 1.03, PZ + 1.03, GOLD_DARK, Enum.Material.Metal)
	local plaque = box("MemorialPlaque", front - 0.055, front - 0.035, F + 0.85, F + 2.6, PZ - 0.95, PZ + 0.95, PLAQUE_BG, Enum.Material.Metal)
	label(plaque, Enum.NormalId.Left, {
		{ text = "FASTEST TIME USING GLITCHES EVER", weight = 1.0 },
		{ text = "LUKE METCALF", color = GOLD, font = Enum.Font.Garamond, weight = 1.2 },
		{ text = "2:36:00", color = GOLD, font = Enum.Font.GothamBold, weight = 1.5 },
	})

	-- gold trophy on top
	vcyl("MemorialTrophyFoot", PX, pedTop + 0.06, PZ, 0.12, 1.0, GOLD_DARK, Enum.Material.Metal)
	box("MemorialTrophyBase", PX - 0.38, PX + 0.38, pedTop + 0.12, pedTop + 0.32, PZ - 0.38, PZ + 0.38, FRAME, Enum.Material.Wood)
	vcyl("MemorialTrophyStem", PX, pedTop + 0.62, PZ, 0.6, 0.18, GOLD, Enum.Material.Metal)
	vcyl("MemorialTrophyCup", PX, pedTop + 1.3, PZ, 0.8, 0.9, GOLD, Enum.Material.Metal)
	vcyl("MemorialTrophyRim", PX, pedTop + 1.74, PZ, 0.1, 1.02, GOLD_DARK, Enum.Material.Metal)
	for _, sz in ipairs({ -1, 1 }) do
		mk("MemorialTrophyHandle", Vector3.new(0.5, 0.62, 0.1), CFrame.new(PX, pedTop + 1.32, PZ + sz * 0.62), GOLD, Enum.Material.Metal)
	end

	-- laurel branches on the pedestal front, either side of the plaque
	for _, sz in ipairs({ -1, 1 }) do
		for k = 0, 3 do
			local yy = F + 0.95 + k * 0.42
			local zz = PZ + sz * (1.0 + 0.03 * k)
			mk("MemorialLaurelLeaf", Vector3.new(0.05, 0.34, 0.12), CFrame.new(front - 0.03, yy, zz) * CFrame.Angles(sz * math.rad(35), 0, 0), GOLD, Enum.Material.Metal)
		end
	end

	-- velvet rope on two brass posts in front (west) of the pedestal
	local ropeX = 44.60
	for _, sz in ipairs({ -1, 1 }) do
		local pz = PZ + sz * 1.9
		vcyl("MemorialRopePostBase", ropeX, F + 0.05, pz, 0.1, 0.6, BRASS, Enum.Material.Metal)
		vcyl("MemorialRopePost", ropeX, F + 1.35, pz, 2.5, 0.16, BRASS, Enum.Material.Metal)
		mk("MemorialRopePostFinial", Vector3.new(0.28, 0.28, 0.28), CFrame.new(ropeX, F + 2.72, pz), BRASS, Enum.Material.Metal, { Shape = Enum.PartType.Ball })
	end
	local z0, z1 = PZ - 1.9, PZ + 1.9
	mk("MemorialVelvetRope", Vector3.new(0.12, 0.12, 1.95), CFrame.new(ropeX, F + 2.32, (z0 + PZ) / 2) * CFrame.Angles(math.rad(9), 0, 0), VELVET, Enum.Material.Fabric)
	mk("MemorialVelvetRope", Vector3.new(0.12, 0.12, 1.95), CFrame.new(ropeX, F + 2.32, (z1 + PZ) / 2) * CFrame.Angles(math.rad(-9), 0, 0), VELVET, Enum.Material.Fabric)

	-- framed banner on the east wall above the pedestal, facing west (-X = Left)
	box("MemorialBannerFrame", EAST_FACE - 0.08, EAST_FACE, F + 5.35, F + 8.15, PZ - 2.0, PZ + 2.0, GOLD_DARK, Enum.Material.Metal)
	local banner = box("MemorialBanner", EAST_FACE - 0.12, EAST_FACE - 0.08, F + 5.47, F + 8.03, PZ - 1.88, PZ + 1.88, VELVET, Enum.Material.Fabric)
	label(banner, Enum.NormalId.Left, {
		{ text = "WORLD RECORD", color = GOLD, weight = 1.2 },
		{ text = "GLITCHED%", weight = 1.0 },
		{ text = "LUKE METCALF  -  2:36:00", weight = 0.8 },
	})

	-- splits board on the east wall, north of the banner, facing west
	local sz0, sz1 = 8.70, 10.10
	box("MemorialSplitsFrame", EAST_FACE - 0.08, EAST_FACE, F + 4.95, F + 8.15, sz0 - 0.1, sz1 + 0.1, FRAME, Enum.Material.Wood)
	local board = box("MemorialSplitsBoard", EAST_FACE - 0.12, EAST_FACE - 0.08, F + 5.05, F + 8.05, sz0, sz1, BOARD_BG, Enum.Material.SmoothPlastic)
	label(board, Enum.NormalId.Left, {
		{ text = "SPLITS", color = GOLD, weight = 1.0 },
		{ text = "START", weight = 0.8 },
		{ text = "JOE WIRTH ROOM", weight = 0.8 },
		{ text = "THE GAP IN THE WALL", weight = 0.8 },
		{ text = "FINAL  2:36:00", color = GOLD, font = Enum.Font.GothamBold, weight = 1.1 },
	})
	-------------------------------------------------------------------- empty gold frames on the north wall
	buildFrames()
end

local NORTH_FACE = 14.46 -- inner face of the restroom north wall
local CANVAS = Color3.fromRGB(214, 206, 188) -- blank neutral canvas
local MAT = Color3.fromRGB(238, 232, 218)

-- Frame on the north wall, facing south (-Z). Outward face of every piece is Front (local -Z).
function buildFrames()
	local F = FLOOR_Y
	local W = NORTH_FACE
	local specs = {
		{ key = "Conrad", cx = 38.60, name = "JAMES CONRAD", title = "2021 WORLD CHAMPION" },
		{ key = "Buhr", cx = 44.60, name = "GANNON BUHR", title = "2025 WORLD CHAMPION" },
	}
	for _, sp in ipairs(specs) do
		local cx = sp.cx
		local hw, hh = 1.30, 1.75 -- outer frame 2.60 wide x 3.50 tall (portrait, v5)
		local cy = F + 4.20 -- frame centre 4.20 above the floor; plaque below stays readable
		local y0, y1 = cy - hh, cy + hh
		local x0, x1 = cx - hw, cx + hw
		local b = 0.18 -- frame border width
		-- gold frame: four border bars
		box(sp.key .. "Frame", x0, x1, y1 - b, y1, W - 0.18, W, GOLD, Enum.Material.Metal)
		box(sp.key .. "Frame", x0, x1, y0, y0 + b, W - 0.18, W, GOLD, Enum.Material.Metal)
		box(sp.key .. "Frame", x0, x0 + b, y0 + b, y1 - b, W - 0.18, W, GOLD, Enum.Material.Metal)
		box(sp.key .. "Frame", x1 - b, x1, y0 + b, y1 - b, W - 0.18, W, GOLD, Enum.Material.Metal)
		-- matting
		box(sp.key .. "Mat", x0 + b, x1 - b, y0 + b, y1 - b, W - 0.10, W - 0.02, MAT, Enum.Material.SmoothPlastic)
		-- canvas, exact 3:4 portrait (2.10 x 2.80) centred in the mat; outward face Front (-Z).
		-- v10 (Gabe 7:41 PM, "pictures aren't visible when you stand close"): the canvas used to sit at Z W-0.08..W-0.04,
		-- so its front face (W-0.08) was 0.02 BEHIND the mat's front face (W-0.10) and the opaque mat hid the pixels.
		-- Now the front face is at W-0.20: 0.10 proud of the mat front and 0.02 proud of the gold frame front (W-0.18).
		local cw, ch = 2.10, 2.80
		box(sp.key .. "Canvas", cx - cw / 2, cx + cw / 2, cy - ch / 2, cy + ch / 2, W - 0.20, W - 0.16, CANVAS, Enum.Material.SmoothPlastic)
		-- gold name plaque centred under the frame
		local pw = 2.2
		local p = box(sp.key .. "NamePlaque", cx - pw / 2, cx + pw / 2, y0 - 0.72, y0 - 0.12, W - 0.06, W, GOLD, Enum.Material.Metal)
		label(p, Enum.NormalId.Front, {
			{ text = sp.name, color = PLAQUE_BG, font = Enum.Font.Garamond, weight = 1.1 },
			{ text = sp.title, color = PLAQUE_BG, weight = 0.9 },
		})
	end
end

-------------------------------------------------------------------- stall removal (runtime, this room only)
-- Source: Workspace.RAC_Tour (RAC builder's base map, placed in Studio; not in the Rojo source).
-- Targets: stall_walls24..27 (stall partitions/fronts, collidable meshes) and toilet24..27 inside them.
local STALL_MODELS = {
	stall_walls24 = true, stall_walls25 = true, stall_walls26 = true, stall_walls27 = true,
	toilet24 = true, toilet25 = true, toilet26 = true, toilet27 = true,
	-- v6 (Gabe 7:21 PM): south half of the same east restroom, stalls along its south wall
	stall_walls28 = true, stall_walls29 = true, stall_walls30 = true, stall_walls31 = true,
	toilet28 = true, toilet29 = true, toilet30 = true, toilet31 = true,
}
-- v7 (Gabe 7:24 PM): the row north of the Z 14.46 wall, stall_walls32..37 + toilet32..37
local NORTH_ROW_MODELS = {
	stall_walls32 = true, stall_walls33 = true, stall_walls34 = true,
	stall_walls35 = true, stall_walls36 = true, stall_walls37 = true,
	toilet32 = true, toilet33 = true, toilet34 = true, toilet35 = true, toilet36 = true, toilet37 = true,
}
-- both halves of the east restroom: X 34.73..48.51, Z -12.0..1.14 (south) and Z 2.04..14.46 (north)
local STALL_ZONE = { x0 = 35.2, x1 = 48.2, y0 = 11.0, y1 = 20.5, z0 = -12.4, z1 = 14.7 }
-- stall footprints for _Collision checks (north stalls Z 10.23..14.64, south stalls Z -12.16..-7.75)
local STALL_FOOTPRINTS = {
	{ x0 = 35.2, x1 = 48.2, z0 = 10.2, z1 = 14.46 },
	{ x0 = 35.2, x1 = 48.2, z0 = -11.96, z1 = -7.7 },
	-- north row: two stall blocks, leaving the urinal dividers (X 37.22..42.60) alone
	{ x0 = 24.3, x1 = 36.7, z0 = 14.87, z1 = 19.35 },
	{ x0 = 42.6, x1 = 48.75, z0 = 14.95, z1 = 19.45 },
}
local NORTH_ROW_ZONE = { x0 = 24.3, x1 = 48.9, y0 = 11.0, y1 = 20.5, z0 = 14.7, z1 = 19.6 }

-- v10: urinals and divider panels on the south wall of the north half (urinals Z 1.83..2.60, dividers Z 1.85..3.74)
local URINAL_MODELS = {
	urinal6 = true, urinal7 = true, urinal8 = true, urinal9 = true, urinal10 = true,
	Cube51 = true, Cube52 = true, Cube53 = true, Cube54 = true, Cube55 = true, Cube56 = true,
}
local URINAL_ZONE = { x0 = 34.73, x1 = 48.51, y0 = 11.0, y1 = 20.5, z0 = 1.8, z1 = 3.8 }
-- v11 (Gabe via RAC builder 7:45 PM): urinal11..12 and divider panels Cube82..84 in the north-row room
-- (urinals Z 15.02..15.78, dividers Z 14.99..16.88), on the way to the memorial
local NORTH_URINAL_MODELS = {
	urinal11 = true, urinal12 = true,
	Cube82 = true, Cube83 = true, Cube84 = true,
}
local NORTH_URINAL_ZONE = { x0 = 37.0, x1 = 42.8, y0 = 11.0, y1 = 20.5, z0 = 14.8, z1 = 17.0 }

local function baseName(n: string): string
	return (string.match(n, "^([^#]+)")) or n
end

local function inBox(p: Vector3, z: { [string]: number }): boolean
	return p.X >= z.x0 and p.X <= z.x1 and p.Y >= z.y0 and p.Y <= z.y1 and p.Z >= z.z0 and p.Z <= z.z1
end

local function inZone(p: Vector3): boolean
	return inBox(p, STALL_ZONE)
end

local function removeStalls()
	local tour = Workspace:FindFirstChild("RAC_Tour")
	if not tour then
		log("stalls_removed|source=Workspace.RAC_Tour|count=0|names=none|reason=RAC_Tour missing")
		return
	end
	local removed: { string } = {}
	local parts = 0
	for _, child in ipairs(tour:GetChildren()) do
		local bn = baseName(child.Name)
		if STALL_MODELS[bn] or NORTH_ROW_MODELS[bn] then
			-- these are Folders (stall_wallsNN#id / toiletNN#id) holding mesh Parts; use the first BasePart inside
			local pos: Vector3? = nil
			if child:IsA("BasePart") then
				pos = child.Position
			else
				for _, d in ipairs(child:GetDescendants()) do
					if d:IsA("BasePart") then
						pos = d.Position
						break
					end
				end
			end
			local zoneOk = false
			if pos then
				zoneOk = if NORTH_ROW_MODELS[bn] then inBox(pos, NORTH_ROW_ZONE) else inZone(pos)
			end
			if zoneOk then
				for _, d in ipairs(child:GetDescendants()) do
					if d:IsA("BasePart") then
						parts += 1
					end
				end
				if child:IsA("BasePart") then
					parts += 1
				end
				table.insert(removed, child.Name)
				child:Destroy()
			end
		end
	end
	-- _Collision parts that sit wholly inside the stall footprint (none expected from the offline dump)
	local col = tour:FindFirstChild("_Collision")
	local colRemoved = 0
	if col then
		for _, c in ipairs(col:GetChildren()) do
			if c:IsA("BasePart") then
				local cf, sz = c.CFrame, c.Size
				local hx = (math.abs(cf.RightVector.X) * sz.X + math.abs(cf.UpVector.X) * sz.Y + math.abs(cf.LookVector.X) * sz.Z) / 2
				local hz = (math.abs(cf.RightVector.Z) * sz.X + math.abs(cf.UpVector.Z) * sz.Y + math.abs(cf.LookVector.Z) * sz.Z) / 2
				local hy = (math.abs(cf.RightVector.Y) * sz.X + math.abs(cf.UpVector.Y) * sz.Y + math.abs(cf.LookVector.Y) * sz.Z) / 2
				local p = cf.Position
				local inside = false
				for _, fp in ipairs(STALL_FOOTPRINTS) do
					if p.Z - hz >= fp.z0 and p.Z + hz <= fp.z1 and p.X - hx >= fp.x0 and p.X + hx <= fp.x1 then
						inside = true
					end
				end
				if inside and hx < 2.0 and hz < 2.5
					and p.Y - hy >= STALL_ZONE.y0 and p.Y + hy <= STALL_ZONE.y1 then
					table.insert(removed, "_Collision." .. c.Name)
					colRemoved += 1
					c:Destroy()
				end
			end
		end
	end
	-- v10 (Gabe 7:41 PM, "The urinals are still there"): urinal6..10 on the south wall of the north half, their
	-- divider panels Cube51..56 and the invisible _Collision boxes of those dividers. Exact names + bounds check.
	-- v11: the same pass also clears urinal11..12, Cube82..84 and their 3 divider colliders in the north-row room.
	local uRemoved: { string } = {}
	local uParts, uCol = 0, 0
	local passes = {
		{ models = URINAL_MODELS, zone = URINAL_ZONE, z0 = 1.8, z1 = 3.8, room = "EastRestroomNorth south wall" },
		{ models = NORTH_URINAL_MODELS, zone = NORTH_URINAL_ZONE, z0 = 14.8, z1 = 17.0, room = "north-row room" },
	}
	for _, pass in ipairs(passes) do
		local zone = pass.zone
		local pRemoved: { string } = {}
		local pParts, pCol = 0, 0
		for _, child in ipairs(tour:GetChildren()) do
			if pass.models[baseName(child.Name)] then
				local pos: Vector3? = nil
				if child:IsA("BasePart") then
					pos = child.CFrame.Position
				else
					for _, d in ipairs(child:GetDescendants()) do
						if d:IsA("BasePart") then
							pos = d.CFrame.Position
							break
						end
					end
				end
				if pos and inBox(pos, zone) then
					for _, d in ipairs(child:GetDescendants()) do
						if d:IsA("BasePart") then
							pParts += 1
						end
					end
					if child:IsA("BasePart") then
						pParts += 1
					end
					table.insert(pRemoved, child.Name)
					child:Destroy()
				end
			end
		end
		if col then
			for _, c in ipairs(col:GetChildren()) do
				if c:IsA("BasePart") then
					local cf, sz = c.CFrame, c.Size
					local hx = (math.abs(cf.RightVector.X) * sz.X + math.abs(cf.UpVector.X) * sz.Y + math.abs(cf.LookVector.X) * sz.Z) / 2
					local hz = (math.abs(cf.RightVector.Z) * sz.X + math.abs(cf.UpVector.Z) * sz.Y + math.abs(cf.LookVector.Z) * sz.Z) / 2
					local hy = (math.abs(cf.RightVector.Y) * sz.X + math.abs(cf.UpVector.Y) * sz.Y + math.abs(cf.LookVector.Y) * sz.Z) / 2
					local p = cf.Position
					-- a divider collider is thin in X (<= 0.5), spans the divider depth in Z, and lies wholly in the urinal strip;
					-- the Y bounds (floor 2, 11..20.5) keep floor-1 colliders out
					if hx <= 0.25 and hz <= 1.2
						and p.X - hx >= zone.x0 and p.X + hx <= zone.x1
						and p.Z - hz >= pass.z0 and p.Z + hz <= pass.z1
						and p.Y - hy >= zone.y0 and p.Y + hy <= zone.y1 then
						table.insert(pRemoved, "_Collision." .. c.Name .. string.format("@%.2f,%.2f", p.X, p.Z))
						pCol += 1
						c:Destroy()
					end
				end
			end
		end
		table.sort(pRemoved)
		log("urinals_removed|source=Workspace.RAC_Tour (base map, RAC builder)|count=%d|parts=%d|collisionParts=%d|names=%s|room=%s",
			#pRemoved, pParts, pCol, #pRemoved > 0 and table.concat(pRemoved, ",") or "none", pass.room)
		for _, n in ipairs(pRemoved) do
			table.insert(uRemoved, n)
		end
		uParts += pParts
		uCol += pCol
	end

	table.sort(removed)
	log("stalls_removed|source=Workspace.RAC_Tour (base map, RAC builder)|count=%d|parts=%d|collisionParts=%d|names=%s|room=%s+south half+north row|urinalsRemoved=%d|urinalParts=%d|urinalCollisionParts=%d|totalRemoved=%d",
		#removed, parts, colRemoved, #removed > 0 and table.concat(removed, ",") or "none", ROOM, #uRemoved, uParts, uCol, #removed + #uRemoved)
end

-------------------------------------------------------------------- room check (read-only)
local function roomCheck(): (string, number)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { model }
	local missing = 0
	local pts = { { 36.0, 6.5 }, { 40.0, 5.0 }, { 40.0, 8.0 }, { 44.6, 6.5 }, { 47.3, 6.5 }, { 41.6, 3.0 }, { 41.6, 9.8 } }
	for _, p in ipairs(pts) do
		local down = Workspace:Raycast(Vector3.new(p[1], FLOOR_Y + 3, p[2]), Vector3.new(0, -6, 0), params)
		local up = Workspace:Raycast(Vector3.new(p[1], FLOOR_Y + 3, p[2]), Vector3.new(0, 12, 0), params)
		if not down then
			missing += 1
			log("CHECK|nofloor|x=%.2f|z=%.2f", p[1], p[2])
		end
		if not up then
			missing += 1
			log("CHECK|noceiling|x=%.2f|z=%.2f", p[1], p[2])
		end
	end
	return (missing == 0) and "yes" or "check", missing
end

-------------------------------------------------------------------- start

-------------------------------------------------------------------- pixel paintings (SurfaceGui Frames from RacMemorialPaintings)
local PAINT_YIELD_EVERY = 300

local function paintCanvas(canvasName: string, key: string, data: any, decode: (any) -> any): number
	local canvas = model:FindFirstChild(canvasName)
	if not canvas or not canvas:IsA("BasePart") then
		log("painting|name=%s|frames=0|reason=%s missing", key, canvasName)
		return 0
	end
	local gui = Instance.new("SurfaceGui")
	gui.Name = key .. "PixelPainting"
	gui.Face = Enum.NormalId.Front -- outward face, south into the room
	gui.LightInfluence = 1
	gui.AlwaysOnTop = false
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 50
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = canvas
	local W, Hh = data.width, data.height
	local rects = decode(data)
	local n = 0
	for i, r in ipairs(rects) do
		local f = Instance.new("Frame")
		f.Name = key .. "Pixel"
		f.BorderSizePixel = 0
		f.BackgroundTransparency = 0
		f.BackgroundColor3 = r.color
		f.Position = UDim2.fromScale(r.x / W, r.y / Hh)
		-- tiny overlap (0.04 px) hides hairline seams between neighbouring Frames
		f.Size = UDim2.fromScale(math.min(r.w + 0.04, W - r.x) / W, math.min(r.h + 0.04, Hh - r.y) / Hh)
		f.Parent = gui
		n += 1
		if i % PAINT_YIELD_EVERY == 0 then
			task.wait()
		end
	end
	local frontZ = canvas.CFrame.Position.Z - canvas.Size.Z / 2
	log("painting|name=%s|frames=%d|canvas=%s|res=%dx%d|palette=%d|face=%s|adornee=%s|canvasFrontZ=%.2f|matFrontZ=%.2f|frameFrontZ=%.2f",
		key, n, canvasName, W, Hh, #data.palette, tostring(gui.Face), gui.Adornee and gui.Adornee:GetFullName() or "parent:" .. canvas:GetFullName(),
		frontZ, NORTH_FACE - 0.10, NORTH_FACE - 0.18)
	return n
end

function paintCanvases()
	-- this file is RacSpeedrunMemorial/init.server.lua, so the Script's parent is the JayModules folder
	local mods = script.Parent
	local modScript = mods and mods:FindFirstChild("RacMemorialPaintings")
	if not modScript and mods and mods.Parent then
		modScript = mods.Parent:FindFirstChild("RacMemorialPaintings")
	end
	if not modScript or not modScript:IsA("ModuleScript") then
		log("painting|name=Conrad|frames=0|reason=RacMemorialPaintings missing")
		log("painting|name=Buhr|frames=0|reason=RacMemorialPaintings missing")
		return
	end
	local paintings = require(modScript) :: any
	paintCanvas("ConradCanvas", "Conrad", paintings.Conrad, paintings.decode)
	paintCanvas("BuhrCanvas", "Buhr", paintings.Buhr, paintings.decode)
end

task.spawn(function()
	local t0 = os.clock()
	while not Workspace:FindFirstChild("RacCigarRoom") and os.clock() - t0 < 60 do
		task.wait(0.5)
	end
	local t1 = os.clock()
	while Workspace:GetAttribute("RacFloor1Ready") ~= true and os.clock() - t1 < 40 do
		task.wait(0.25)
	end
	task.wait(3)
	if Workspace:FindFirstChild(FOLDER_NAME) then
		log("SKIP|already placed")
		return
	end
	local okS, errS = pcall(removeStalls)
	if not okS then
		log("ERROR|stalls|%s", tostring(errS))
	end
	model = Instance.new("Model")
	model.Name = FOLDER_NAME
	local ok, err = pcall(build)
	if not ok then
		log("ERROR|build|%s", tostring(err))
	end
	model.Parent = Workspace
	local enclosed, missing = "unknown", -1
	local ok2, e, m = pcall(roomCheck)
	if ok2 then
		enclosed, missing = e, m
	end
	local parts = 0
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") then
			parts += 1
		end
	end
	log("placed|room=%s|pos=%.2f,%.2f,%.2f|yaw=%d|parts=%d|enclosed=%s|missingFloorOrCeiling=%d|record=LUKE METCALF 2:36:00|entrance gap kept X %.2f..%.2f Z %.2f..%.2f|walls added 0|west strip placement removed",
		ROOM, PED_X, FLOOR_Y, CZ, YAW, parts, enclosed, missing, GAP.x0, GAP.x1, GAP.z0, GAP.z1)
	local cy0 = FLOOR_Y + 4.20 - 1.75
	for _, sp in ipairs({ { "Conrad", "ConradCanvas", 38.60, "JAMES CONRAD / 2021 WORLD CHAMPION" }, { "Buhr", "BuhrCanvas", 44.60, "GANNON BUHR / 2025 WORLD CHAMPION" } }) do
		local c = model:FindFirstChild(sp[2] :: string) :: BasePart?
		if c then
			log("painting|%s|canvas=%s|pos=%.2f,%.2f,%.2f|canvasSize=%.2f,%.2f,%.2f|frameSize=2.60x3.50|frameY=%.2f..%.2f|outwardFace=Front(-Z, south)|wall=north Z %.2f|depth=%.2f|plaque=%s",
				sp[1], sp[2], c.Position.X, c.Position.Y, c.Position.Z, c.Size.X, c.Size.Y, c.Size.Z, cy0, cy0 + 3.50, NORTH_FACE, NORTH_FACE - (c.Position.Z - c.Size.Z / 2), sp[4])
		end
	end

	-- pixel paintings on the canvases (built after the memorial and frames are in place)
	local okP, errP = pcall(paintCanvases)
	if not okP then
		log("ERROR|paintings|%s", tostring(errP))
	end
end)
