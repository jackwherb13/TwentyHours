-- rbHALL: hallway cove base, green tall lockers and bins (hallway-gaps items 1, 2, 7, 8).
-- Built into Workspace.RacDetails.HallPolish at server start. Wall faces come from the RAC_Tour
-- _Collision parts in the Dec 22 static dump (live_parts.tsv) and the RacSurfaceDecalsHalls faces.
-- No lights, no neon, no glowing GUIs. Names avoid "door", "ATHLETIC" and "OFFICE".
local HallPolish = {}

local FLOOR = 0.0 -- hall floor top (RAC_Tour floor collision top Y 0.00)
local COVE_H = 0.45
local COVE_T = 0.08
local COVE_COLOR = Color3.fromRGB(72, 74, 76)
local GREEN = Color3.fromRGB(0, 82, 57)
local GREEN_DARK = Color3.fromRGB(0, 62, 43)
local CHROME = Color3.fromRGB(190, 194, 198)

local function part(parent, name, size, cf, color, mat, collide)
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = mat or Enum.Material.SmoothPlastic
	p.Anchored = true
	p.CanCollide = collide == true
	p.CanQuery = collide == true
	p.CanTouch = false
	p.CastShadow = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

-- Cove strip along a wall. axis "X": runs along X from a to b, wall face at fixed (Z), side = +1 if the
-- hall is on the +Z side of the face. axis "Z": runs along Z, face is X.
local function cove(parent, name, axis, a, b, face, side)
	local len = b - a
	if len < 0.2 then
		return
	end
	local mid = (a + b) / 2
	local off = face + side * COVE_T / 2
	local y = FLOOR + COVE_H / 2
	if axis == "X" then
		part(parent, name, Vector3.new(len, COVE_H, COVE_T), CFrame.new(mid, y, off), COVE_COLOR)
	else
		part(parent, name, Vector3.new(COVE_T, COVE_H, len), CFrame.new(off, y, mid), COVE_COLOR)
	end
end

-- One green tall locker, back flush at wallBackZ. face = 1 (default): facing +Z, body toward +Z.
-- face = -1: facing -Z, body toward -Z (north wall). Local: X across, Z depth.
local function tallLocker(parent, i, x, wallBackZ, w, d, face)
	local f = face or 1
	-- BATHLOCKERS2: 5.2 tall (was 6.0) so the row clears the north-wall ledge that starts at Y 5.23.
	-- Panel, vents and handle are scaled vertically by the same ratio sy, so nothing exceeds Y 5.2.
	local h = 5.2
	local sy = h / 6.0
	local zc = wallBackZ + f * d / 2
	part(parent, "HallLockerBody" .. i, Vector3.new(w, h, d), CFrame.new(x, FLOOR + h / 2, zc), GREEN, Enum.Material.Metal, true)
	local front = wallBackZ + f * d
	part(parent, "HallLockerPanel" .. i, Vector3.new(w - 0.12, 5.7 * sy, 0.04), CFrame.new(x, FLOOR + h / 2, front + f * 0.02), GREEN_DARK, Enum.Material.Metal)
	for k, yy in ipairs({ 5.45 * sy, 0.75 * sy }) do
		part(parent, "HallLockerVent" .. i .. "_" .. k, Vector3.new(w * 0.5, 0.06 * sy, 0.02), CFrame.new(x, FLOOR + yy, front + f * 0.05), Color3.fromRGB(20, 30, 26))
	end
	part(parent, "HallLockerHandle" .. i, Vector3.new(0.1, 0.45 * sy, 0.06), CFrame.new(x + w / 2 - 0.22, FLOOR + 6.0 * 0.52 * sy, front + f * 0.07), CHROME, Enum.Material.Metal)
end

-- Bin 1.6 x 2.6 x 1.6, back against wallBackZ, facing +Z.
local function bin(parent, name, x, wallBackZ, color)
	local s, h, d = 1.6, 2.6, 1.6
	local zc = wallBackZ + d / 2
	part(parent, name, Vector3.new(s, h, d), CFrame.new(x, FLOOR + h / 2, zc), color, Enum.Material.SmoothPlastic, true)
	part(parent, name .. "Rim", Vector3.new(s + 0.1, 0.12, d + 0.1), CFrame.new(x, FLOOR + h + 0.06, zc), Color3.fromRGB(40, 44, 50))
end

function HallPolish.build(folder)
	if not folder then
		return
	end
	local old = folder:FindFirstChild("HallPolish")
	if old then
		old:Destroy()
	end
	local root = Instance.new("Folder")
	root.Name = "HallPolish"
	root.Parent = folder

	-- Item 1: north hall south wall, facing +Z. Segments follow the stepped wall face; gaps at the
	-- opening X 65.83..68.04 and at the alcove mouth X 89.39..99.59.
	cove(root, "CoveNorthHallSouth1", "X", 63.00, 63.14, 33.73, 1)
	cove(root, "CoveNorthHallSouth2", "X", 63.14, 65.83, 33.15, 1)
	cove(root, "CoveNorthHallSouth3", "X", 68.04, 69.22, 33.15, 1)
	cove(root, "CoveNorthHallSouth4", "X", 69.22, 71.66, 33.68, 1)
	cove(root, "CoveNorthHallSouth5", "X", 71.66, 83.13, 33.13, 1)
	cove(root, "CoveNorthHallSouth6", "X", 83.13, 89.39, 33.73, 1)
	cove(root, "CoveNorthHallSouth7", "X", 99.59, 100.00, 33.99, 1)
	-- Item 1: north hall north wall, face Z 50.12, facing -Z
	cove(root, "CoveNorthHallNorth", "X", 64.00, 84.00, 50.12, -1)
	-- Item 1: east hall east wall, face X 123.71, facing -X; wall ends at Z 25.20 (opening Z 25.2..30.5)
	cove(root, "CoveEastHallEast", "Z", 17.00, 25.20, 123.71, -1)

	-- Item 2: Hallway West. South face Z -2.62, gap at the jamb X -7.67..-7.27.
	-- rbSWEEP: stop at X -8.80, the west face of TrainingShellSeal_NorthJoint (X -8.80..-7.00); CoveHallWestSouth2
	-- (X -7.27..-6.50) lay inside the seal and TrainingShellCorner_NE (X -8.23..-6.88), so it is dropped.
	cove(root, "CoveHallWestSouth1", "X", -20.50, -8.80, -2.62, 1)
	-- North face Z 3.59, gap at the split X -10.69..-8.70
	cove(root, "CoveHallWestNorth1", "X", -20.50, -10.69, 3.59, -1)
	cove(root, "CoveHallWestNorth2", "X", -8.70, -0.50, 3.59, -1)

	-- Item 7 (rbHALLFIX): six green tall lockers. BATHLOCKERS (Dec 23 2026): originally across the south
	-- alcove mouth (backs Z 33.73, row X 89.99..98.99), the shared vestibule into Women's and Men's Restroom
	-- East. Then moved to the north hall north wall (X 75.05..84.05, Z 48.72..50.12).
	-- BATHLOCKERS3 (Gabe, 5:20 PM): lockers go on the opposite side, the south brick wall of the north hall
	-- (face Z 33.13, flat run X 71.66..83.13), side by side, flush, facing +Z into the hall, 5.2 tall.
	-- Row X 72.90..81.90, Z 33.13..34.53: centred on that run, leaving ~1.24 (west) and ~1.23 (east) of wall.
	local i = 0
	for _, x in ipairs({ 73.65, 75.15, 76.65, 78.15, 79.65, 81.15 }) do
		i += 1
		tallLocker(root, i, x, 33.13, 1.5, 1.4, 1)
	end
	print("[RacDetails] BATHLOCKERS|moved|HallLockerBody1-6|from north wall X 75.05..84.05 Z 48.72..50.12|to south brick wall X 72.90..81.90 Z 33.13..34.53|facing +Z|height=5.2")

	-- Item 8 (rbHALLFIX): grey bin HallBinGrey (was 97.40, back 30.30, in the alcove) dropped: the 1.6-wide
	-- bin does not fit beside the locker row in the 10.2-wide mouth, and the wall beside the mouth has
	-- posters (west) and Water_Fountain2 (east). bin() is kept for reference.

	-- BATHLOCKERS4 (RAC builder OK, Dec 23 2026): move the RAC_Tour bins that stood in front of the
	-- locker row (X 72.90..81.90) to the wall faces past each end of the row. Runtime only; the map
	-- files are not edited. Each bin keeps its yaw and floor height and is set flush to its wall face.
	-- Big bins are 1.77 wide, small bins 0.65. Only one big bin fits on each side of the row:
	--   west: trashcan11 on the stepped face Z 33.68 (X 69.22..71.66), trash9 on Z 33.13 (X 71.86..72.90)
	--   east: trash2 on Z 33.13 (X 81.90..82.90), trashcan10 on the face Z 34.02 (X 86.68..88.94), east of the sign
	--   trashcan4 has no flush slot left beside the row, so it goes on the south wall west of the
	--   X 65.83..68.04 opening, face Z 33.15 (X 63.28..65.83).
	local binMoves = {
		{ "trashcan11", 70.44, 33.68 },
		{ "trash9", 72.38, 33.13 },
		{ "trash2", 82.40, 33.13 },
		{ "trashcan10", 87.81, 34.02 },
		{ "trashcan4", 64.55, 33.15 },
	}
	local function worldBox(inst)
		local parts = {}
		if inst:IsA("BasePart") then
			table.insert(parts, inst)
		end
		for _, d in ipairs(inst:GetDescendants()) do
			if d:IsA("BasePart") then
				table.insert(parts, d)
			end
		end
		local lo, hi
		for _, p in ipairs(parts) do
			local cf, sz = p.CFrame, p.Size
			local h = sz / 2
			local r, u, l = cf.RightVector, cf.UpVector, cf.LookVector
			local ex = Vector3.new(
				math.abs(r.X) * h.X + math.abs(u.X) * h.Y + math.abs(l.X) * h.Z,
				math.abs(r.Y) * h.X + math.abs(u.Y) * h.Y + math.abs(l.Y) * h.Z,
				math.abs(r.Z) * h.X + math.abs(u.Z) * h.Y + math.abs(l.Z) * h.Z
			)
			local a, b = cf.Position - ex, cf.Position + ex
			lo = lo and Vector3.new(math.min(lo.X, a.X), math.min(lo.Y, a.Y), math.min(lo.Z, a.Z)) or a
			hi = hi and Vector3.new(math.max(hi.X, b.X), math.max(hi.Y, b.Y), math.max(hi.Z, b.Z)) or b
		end
		return lo, hi
	end
	local tour = workspace:FindFirstChild("RAC_Tour")
	for _, mv in ipairs(binMoves) do
		local name, tx, faceZ = mv[1], mv[2], mv[3]
		local found
		if tour then
			for _, c in ipairs(tour:GetChildren()) do
				if c.Name == name or string.sub(c.Name, 1, #name + 1) == name .. "#" then
					found = c
					break
				end
			end
		end
		if not found then
			warn("[RacDetails] BATHLOCKERS|bins|" .. name .. "|not found in Workspace.RAC_Tour")
		else
			local ok, err = pcall(function()
				local lo, hi = worldBox(found)
				if not lo then
					error("no parts")
				end
				local cx = (lo.X + hi.X) / 2
				local delta = Vector3.new(tx - cx, 0, faceZ - lo.Z)
				if found:IsA("Model") then
					found:PivotTo(found:GetPivot() + delta)
				elseif found:IsA("BasePart") then
					found.CFrame = found.CFrame + delta
				else
					for _, d in ipairs(found:GetDescendants()) do
						if d:IsA("BasePart") then
							d.CFrame = d.CFrame + delta
						end
					end
				end
				local nlo, nhi = worldBox(found)
				print(string.format(
					"[RacDetails] BATHLOCKERS|bins|%s=%.2f,%.2f,%.2f->%.2f,%.2f,%.2f|X %.2f..%.2f Z %.2f..%.2f|face Z %.2f",
					found.Name, lo.X, lo.Y, lo.Z, nlo.X, nlo.Y, nlo.Z, nlo.X, nhi.X, nlo.Z, nhi.Z, faceZ
				))
			end)
			if not ok then
				warn("[RacDetails] BATHLOCKERS|bins|" .. name .. "|move failed: " .. tostring(err))
			end
		end
	end

	local n = 0
	for _, p in ipairs(root:GetDescendants()) do
		if p:IsA("BasePart") then
			n += 1
		end
	end
	print(string.format("[RacDetails] rbHALL|HallPolish built|parts=%d", n))
end

return HallPolish
