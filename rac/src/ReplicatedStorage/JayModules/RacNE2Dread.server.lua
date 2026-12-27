-- Script (RunContext = Server): ReplicatedStorage/JayModules/RacNE2Dread  (added by Grok Bot, Dec 16 2026, 8:58 PM)
-- Gabe: "Add more stuff in the office room to make it scarier."
-- Horror set dressing and sound scares for the athletics office (Workspace.RAC_Tour.NorthEast2.Office).
-- Everything new goes under NorthEast2.Office.Dread. Nothing existing is moved or removed.
-- Static: overturned chairs, papers and files with dried smears, a desk shoved against the wall, tally marks,
--   team photos with the faces gouged out, a scrawled whiteboard, dried drag marks toward Jay's office, a coat rack
--   with a jersey, a hanging cord, a broken ceiling tile with dangling insulation, a filing cabinet with an open drawer,
--   a landline off the hook, and one office chair that moves when nobody looks (moved by RacNE2DreadClient).
-- Scares (sound only, no light changes): landline ring, knocking from Jay's office, filing drawer slam,
--   paper rustle, distant whisper, chair creak.
-- Rules kept: no lights, no Neon, SurfaceGuis LightInfluence = 1, no instance name contains the d-word, everything anchored,
--   all dressing CanCollide = false so nobody (players, Dan, Jay) can get trapped.
-- Logs: NE2|DREAD <group> ..., NE2|DREADSFX <scare> ...

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local ContentProvider = game:GetService("ContentProvider")
-- static files (Dec 17 2026): keys everything built here (NE2Key "D:..."); Static.bind("D") at the end copies Gabe's edits
local Static = require(script.Parent:WaitForChild("RacNE2Static"))
-- NE2 debug log flag (Dec 21 2026): chatty NE2 debug prints go through dbg, off by default.
-- Turn them back on with workspace attribute NE2Debug = true, or S.DEBUG = true in RacNE2Static.
local dbg = Static.dbg
local Instance = Static.keyed("D")

-- sound IDs, each checked on the Roblox asset API (economy.roblox.com .../details: AssetTypeId 3 = Audio, public)
local SFX = {
	phone = { id = 9117304268, name = "Phone Ring 1920S Hand Crank Rattly Buzz 1 (SFX)", vol = 0.55 },
	knock = { id = 9114140342, name = "Knock 1 (SFX)", vol = 0.45 },
	drawer = { id = 9116628668, name = "Metal File Cabinet Drawers 16 (SFX)", vol = 0.7 },
	paper = { id = 9125654187, name = "Map Movement Opening Closing Rustling Paper (SFX)", vol = 0.35 },
	whisper = { id = 2643071410, name = "Creepy ghostly whispering - Sound effects", vol = 0.22 },
	chair = { id = 9117143508, name = "Office Chair 1 (SFX)", vol = 0.3 },
}

local tour = workspace:WaitForChild("RAC_Tour", 120)
if not tour then return end
local t0 = os.clock()
while not workspace:GetAttribute("RacNE2Ready") and os.clock() - t0 < 180 do task.wait(0.25) end
local root = tour:FindFirstChild("NorthEast2")
local office = root and root:FindFirstChild("Office")
local carpet = office and office:FindFirstChild("Carpet")
if not (office and carpet and carpet:IsA("BasePart")) then
	print("NE2|DREAD office not found (NorthEast2.Office.Carpet missing); nothing added")
	return
end
if office:FindFirstChild("Dread") then return end

---------------------------------------------------------------- room geometry from the carpet
local cc, cs = carpet.Position, carpet.Size
local minX, maxX = cc.X - cs.X / 2 + 0.1, cc.X + cs.X / 2 - 0.1
local minZ, maxZ = cc.Z - cs.Z / 2 + 0.1, cc.Z + cs.Z / 2 - 0.1
local y0 = cc.Y + cs.Y / 2
local ceilY = y0 + 8.5
do
	local tiles = office:FindFirstChild("CeilingTiles")
	if tiles and tiles:IsA("BasePart") then ceilY = tiles.Position.Y - tiles.Size.Y / 2 end
end
local rng = Random.new(20111) -- fixed while building so the static files (Workspace.RacNE2) line up; random again after the build

local dread = Instance.new("Model")
dread.Name = "Dread"
dread.Parent = office

local M = Enum.Material
local COL = {
	Black = Color3.fromRGB(24, 24, 26), Grey = Color3.fromRGB(120, 122, 126), Steel = Color3.fromRGB(150, 154, 158),
	Paper = Color3.fromRGB(232, 228, 214), Manila = Color3.fromRGB(214, 188, 132), Smear = Color3.fromRGB(58, 12, 10),
	Drag = Color3.fromRGB(48, 14, 12), Gouge = Color3.fromRGB(12, 10, 10), Scratch = Color3.fromRGB(60, 52, 46),
	Board = Color3.fromRGB(226, 228, 226), BoardFrame = Color3.fromRGB(120, 122, 126), Marker = Color3.fromRGB(110, 14, 12),
	Wood = Color3.fromRGB(120, 86, 56), Desk = Color3.fromRGB(186, 182, 172), Jersey = Color3.fromRGB(0, 82, 57),
	Gold = Color3.fromRGB(255, 199, 51), Insul = Color3.fromRGB(206, 150, 150), Hole = Color3.fromRGB(8, 8, 9),
	Cord = Color3.fromRGB(30, 28, 26), Phone = Color3.fromRGB(40, 40, 44), White = Color3.fromRGB(236, 236, 232),
}

local count = 0
local function safeName(n) return (string.gsub(n, "[Dd][Oo][Oo][Rr]", "Leaf")) end
local function P(parent, name, size, cf, color, mat)
	local p = Instance.new("Part")
	p.Name = safeName(name)
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = mat or M.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	count += 1
	return p
end
local function Cyl(parent, name, len, d, cf, color, mat)
	local p = P(parent, name, Vector3.new(len, d, d), cf, color, mat)
	p.Shape = Enum.PartType.Cylinder
	return p
end
local function Model(parent, name)
	local m = Instance.new("Model")
	m.Name = safeName(name)
	m.Parent = parent
	return m
end
local function gui(part, face, pps)
	local g = Instance.new("SurfaceGui")
	g.Face = face
	g.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	g.PixelsPerStud = pps or 60
	g.LightInfluence = 1
	g.Brightness = 1
	g.Parent = part
	return g
end
local function label(parent, str, color, font, pos, size, rot)
	local t = Instance.new("TextLabel")
	t.BackgroundTransparency = 1
	t.Position = pos or UDim2.fromScale(0, 0)
	t.Size = size or UDim2.fromScale(1, 1)
	t.Rotation = rot or 0
	t.Text = str
	t.TextColor3 = color
	t.Font = font or Enum.Font.PermanentMarker
	t.TextScaled = true
	t.TextWrapped = true
	t.Parent = parent
	return t
end
local function rect(parent, color, pos, size, rot)
	local f = Instance.new("Frame")
	f.BorderSizePixel = 0
	f.BackgroundColor3 = color
	f.Position = pos
	f.Size = size
	f.Rotation = rot or 0
	f.Parent = parent
	return f
end
local function group(name) return Model(dread, name) end

-- keep-out zones (x0, x1, z0, z1): entrance, the way in from it, the east aisle to Jay, the approach to Jay's office
local KEEP = {
	{ minX - 1, minX + 8, -73.5, -64.5 },
	{ minX, minX + 13, minZ, -99 },
	{ 122.3, 129.7, minZ, minZ + 6 },
}
local function inKeep(x, z, pad)
	pad = pad or 0
	for _, k in ipairs(KEEP) do
		if x > k[1] - pad and x < k[2] + pad and z > k[3] - pad and z < k[4] + pad then return true end
	end
	return false
end

-- find the visible wall face: cast from inside the room outward; returns hit position or nil
local rpWall = RaycastParams.new()
rpWall.FilterType = Enum.RaycastFilterType.Exclude
rpWall.RespectCanCollide = false
local function wallHit(from, dir, len)
	rpWall.FilterDescendantsInstances = { dread }
	local h = workspace:Raycast(from, dir.Unit * len, rpWall)
	return h
end

---------------------------------------------------------------- chairs
Instance.section("d1") -- static-file key block (RacNE2Static)
local function chair(parent, cf, tipped)
	local m = Model(parent, tipped and "OverturnedChair" or "Chair")
	local base = tipped and (cf * CFrame.new(0, 1.25, 0) * CFrame.Angles(0, 0, math.rad(90)) * CFrame.new(0, -1.0, 0)) or cf
	P(m, "Seat", Vector3.new(1.6, 0.25, 1.6), base * CFrame.new(0, 1.6, 0), COL.Black, M.Fabric)
	P(m, "Back", Vector3.new(1.5, 1.6, 0.2), base * CFrame.new(0, 2.5, 0.75), COL.Black, M.Fabric)
	P(m, "Post", Vector3.new(0.2, 1.3, 0.2), base * CFrame.new(0, 0.85, 0), COL.Grey, M.Metal)
	P(m, "BaseX", Vector3.new(1.8, 0.15, 0.25), base * CFrame.new(0, 0.15, 0), COL.Black)
	P(m, "BaseZ", Vector3.new(0.25, 0.15, 1.8), base * CFrame.new(0, 0.15, 0), COL.Black)
	for i = 0, 4 do
		local a = i * math.pi * 2 / 5
		local w = Cyl(m, "Wheel", 0.12, 0.22, base * CFrame.new(math.cos(a) * 0.85, 0.11, math.sin(a) * 0.85) * CFrame.Angles(0, -a, 0), COL.Black, M.Rubber)
		w.CanQuery = false
	end
	return m
end

local nChairs = 0
for _, c in ipairs({
	{ maxX - 2.2, -99.5, 20 }, { maxX - 2.6, -86.0, 200 }, { 141.0, minZ + 1.8, 75 }, { minX + 2.0, -80.5, 300 },
}) do
	if not inKeep(c[1], c[2], 1.5) then
		chair(group("TippedChairs"), CFrame.new(c[1], y0, c[2]) * CFrame.Angles(0, math.rad(c[3]), 0), true)
		nChairs += 1
	end
end
dbg(("NE2|DREAD chairs: %d overturned office chair(s), CanCollide false"):format(nChairs))

---------------------------------------------------------------- papers, files, smears
Instance.section("d2") -- static-file key block (RacNE2Static)
do
	local g = group("ScatteredPapers")
	local n, ns = 0, 0
	local spots = {
		{ 124.5, -76.5 }, { 126.5, -80 }, { 123.8, -84 }, { 127.2, -88.5 }, { 125.0, -92.5 }, { 129.5, -95.5 },
		{ 136, -97.5 }, { 140, -96.5 }, { 145, -98 }, { 150, -96 }, { 152.5, -92 }, { 151, -80 }, { 153, -75 },
		{ 150.5, -63 }, { 146, -62 }, { 136, -61.5 }, { 138, -80 }, { 131, -64 }, { 124, -62.5 }, { 143, -80.3 },
		{ 134.5, -104 }, { 139, -103.5 }, { 147, -104 }, { 131.5, -103 },
	}
	for i, s in ipairs(spots) do
		if not inKeep(s[1], s[2], 0.6) then
			local file = i % 3 == 0
			local p = P(g, file and "File" or "Paper", file and Vector3.new(1.0, 0.03, 1.3) or Vector3.new(0.85, 0.02, 1.1),
				CFrame.new(s[1], y0 + 0.02 + (file and 0.01 or 0), s[2]) * CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0),
				file and COL.Manila or COL.Paper, M.SmoothPlastic)
			p.CanQuery = false
			n += 1
			if i % 2 == 0 then -- dried smear dragged across the sheet
				local sm = P(g, "Smear", Vector3.new(0.35, 0.012, rng:NextNumber(0.5, 0.9)), p.CFrame * CFrame.new(rng:NextNumber(-0.2, 0.2), 0.02, 0) * CFrame.Angles(0, rng:NextNumber(-0.6, 0.6), 0), COL.Smear, M.SmoothPlastic)
				sm.CanQuery = false
				ns += 1
			end
		end
	end
	-- a couple of toppled stacks
	for _, s in ipairs({ { 150.8, -90.5 }, { 137.5, -62.5 } }) do
		if not inKeep(s[1], s[2], 0.6) then
			P(g, "SpilledStack", Vector3.new(1.0, 0.18, 1.3), CFrame.new(s[1], y0 + 0.1, s[2]) * CFrame.Angles(math.rad(6), rng:NextNumber(0, 3), math.rad(4)), COL.Paper)
			n += 1
		end
	end
	dbg(("NE2|DREAD papers: %d paper(s)/file(s) on the floor, %d with dried smears, CanCollide false"):format(n, ns))
end

---------------------------------------------------------------- desk shoved against the west wall, papers spilled off it
Instance.section("d3") -- static-file key block (RacNE2Static)
do
	local g = group("ShovedDesk")
	local dx, dz = maxX - 1.35, -67.5
	local cf = CFrame.new(dx, y0, dz) * CFrame.Angles(0, math.rad(-12), 0)
	P(g, "DeskTop", Vector3.new(2.4, 0.15, 5.0), cf * CFrame.new(0, 2.5, 0) * CFrame.Angles(0, 0, math.rad(4)), COL.Desk)
	for _, o in ipairs({ { -1.0, -2.3 }, { 1.0, -2.3 }, { -1.0, 2.3 }, { 1.0, 2.3 } }) do
		P(g, "Leg", Vector3.new(0.15, 2.45, 0.15), cf * CFrame.new(o[1], 1.22, o[2]), COL.Grey, M.Metal)
	end
	P(g, "DrawerUnit", Vector3.new(1.8, 1.9, 1.6), cf * CFrame.new(0.1, 1.0, 1.5), COL.Steel, M.Metal)
	P(g, "DrawerFront", Vector3.new(0.06, 0.7, 1.4), cf * CFrame.new(-0.85, 1.3, 1.5) * CFrame.new(-0.5, -0.2, 0) * CFrame.Angles(0, 0, math.rad(-20)), COL.Steel, M.Metal)
	local mon = P(g, "MonitorFaceDown", Vector3.new(1.8, 0.12, 1.1), cf * CFrame.new(-0.2, 2.66, -1.0) * CFrame.Angles(0, math.rad(25), 0), COL.Black)
	mon.CanQuery = false
	for i = 1, 4 do
		local p = P(g, "Paper", Vector3.new(0.85, 0.02, 1.1), CFrame.new(dx - 2.2 - (i % 2) * 0.8, y0 + 0.02, dz - 1.5 + i * 0.9) * CFrame.Angles(0, rng:NextNumber(0, 6), 0), COL.Paper)
		p.CanQuery = false
	end
	dbg(("NE2|DREAD desk: desk shoved against the west wall at %.1f, %.1f, monitor face down, drawer pulled out, CanCollide false"):format(dx, dz))
end

---------------------------------------------------------------- wall pieces: tallies, whiteboard (placed on a real wall face)
Instance.section("d4") -- static-file key block (RacNE2Static)
local function placeOnWall(side, t, y, w, h, thick)
	-- side "maxX" (west wall) or "minZ" (south wall) or "maxZ" (north wall) or "minX" (east wall)
	local from, dir
	if side == "maxX" then from, dir = Vector3.new(maxX - 3, y, t), Vector3.xAxis
	elseif side == "minX" then from, dir = Vector3.new(minX + 3, y, t), -Vector3.xAxis
	elseif side == "minZ" then from, dir = Vector3.new(t, y, minZ + 3), -Vector3.zAxis
	else from, dir = Vector3.new(t, y, maxZ - 3), Vector3.zAxis end
	local hit = wallHit(from, dir, 4.5)
	if not hit then return nil end
	local n = hit.Normal
	if math.abs(n.Y) > 0.3 then return nil end
	local pos = hit.Position + n * (thick / 2 + 0.01)
	return CFrame.lookAt(pos, pos + n), hit
end

do -- tally marks scratched into the south wall
	local g = group("TallyMarks")
	local cf = placeOnWall("minZ", 146.0, y0 + 4.6, 4, 1.6, 0.02)
	local n = 0
	if cf then
		for grp = 0, 3 do
			local gx = -1.8 + grp * 1.15
			for k = 0, 3 do
				P(g, "Scratch", Vector3.new(0.05, 1.1, 0.02), cf * CFrame.new(gx + k * 0.2, 0, 0) * CFrame.Angles(0, 0, math.rad(rng:NextNumber(-5, 5))), COL.Scratch)
				n += 1
			end
			P(g, "Scratch", Vector3.new(0.05, 1.35, 0.02), cf * CFrame.new(gx + 0.3, 0, 0) * CFrame.Angles(0, 0, math.rad(62)), COL.Scratch)
			n += 1
		end
		-- a last unfinished group of two
		for k = 0, 1 do
			P(g, "Scratch", Vector3.new(0.05, 1.1, 0.02), cf * CFrame.new(2.8 + k * 0.2, 0, 0), COL.Scratch)
			n += 1
		end
	end
	dbg(("NE2|DREAD tally: %d scratch mark(s) on the south wall%s"):format(n, cf and "" or " (no wall face found there, skipped)"))
end

local phone -- set below; ring source
do -- whiteboard with scrawled warnings
	local g = group("Whiteboard")
	local cf = placeOnWall("maxX", -79.5, y0 + 4.9, 6, 3.6, 0.1)
	if cf then
		local board = P(g, "Board", Vector3.new(6.2, 3.6, 0.1), cf, COL.Board)
		P(g, "BoardEdgeTop", Vector3.new(6.4, 0.12, 0.14), cf * CFrame.new(0, 1.82, 0), COL.BoardFrame, M.Metal)
		P(g, "BoardEdgeBottom", Vector3.new(6.4, 0.12, 0.18), cf * CFrame.new(0, -1.82, 0), COL.BoardFrame, M.Metal)
		local s = gui(board, Enum.NormalId.Front, 70)
		label(s, "DON'T LET JAY", COL.Marker, Enum.Font.PermanentMarker, UDim2.fromScale(0.04, 0.04), UDim2.fromScale(0.62, 0.28), -3)
		label(s, "SEE YOU", COL.Marker, Enum.Font.PermanentMarker, UDim2.fromScale(0.08, 0.32), UDim2.fromScale(0.5, 0.28), 2)
		label(s, "HE'S STILL HERE", Color3.fromRGB(40, 40, 46), Enum.Font.PermanentMarker, UDim2.fromScale(0.36, 0.64), UDim2.fromScale(0.6, 0.26), -4)
		label(s, "20 HOURS", COL.Marker, Enum.Font.PermanentMarker, UDim2.fromScale(0.66, 0.08), UDim2.fromScale(0.3, 0.22), 8)
		for i = 0, 4 do -- frantic underlines / scribbles
			rect(s, COL.Marker, UDim2.fromScale(0.06 + i * 0.02, 0.6 + i * 0.012), UDim2.fromScale(0.26, 0.012), -2 + i)
		end
		P(g, "MarkerTray", Vector3.new(2.0, 0.06, 0.3), cf * CFrame.new(-1.2, -2.0, -0.12), COL.BoardFrame, M.Metal)
		Cyl(g, "Marker", 0.5, 0.08, cf * CFrame.new(-1.4, -1.94, -0.14) * CFrame.Angles(0, math.rad(90), 0), COL.Marker)
		dbg(("NE2|DREAD whiteboard: scrawled whiteboard on the west wall at %.1f, %.1f, %.1f (SurfaceGui LightInfluence 1)"):format(board.Position.X, board.Position.Y, board.Position.Z))
	else
		dbg("NE2|DREAD whiteboard: no west wall face found at z -79.5, skipped")
	end
end

---------------------------------------------------------------- photos: faces gouged out
Instance.section("d5") -- static-file key block (RacNE2Static)
do
	local g = group("GougedPhotos")
	local nPics, nGouge = 0, 0
	for _, pic in ipairs(office:GetChildren()) do
		if pic.Name == "Photo" and pic:IsA("BasePart") then
			nPics += 1
			local look = pic.CFrame.LookVector -- Front face (-Z) looks into the room
			local right = pic.CFrame.RightVector
			local up = pic.CFrame.UpVector
			for i = 0, 4 do
				local lx = (0.06 + i * 0.18 + 0.06 - 0.5) * pic.Size.X
				local ly = (0.5 - (0.32 + 0.13)) * pic.Size.Y
				local pos = pic.Position + look * (pic.Size.Z / 2 + 0.015) + right * lx + up * ly
				local g1 = P(g, "Gouge", Vector3.new(0.2, 0.24, 0.02), CFrame.lookAt(pos, pos + look) * CFrame.Angles(0, 0, math.rad(rng:NextNumber(-25, 25))), COL.Gouge)
				g1.CanQuery = false
				nGouge += 1
				if i % 2 == 0 then -- scratch lines running down from the gouge
					local p2 = pos - up * 0.3 + right * 0.03
					local s = P(g, "Scratch", Vector3.new(0.025, 0.45, 0.015), CFrame.lookAt(p2, p2 + look) * CFrame.Angles(0, 0, math.rad(rng:NextNumber(-8, 8))), COL.Scratch)
					s.CanQuery = false
				end
			end
			-- a smear across the caption
			local pos = pic.Position + look * (pic.Size.Z / 2 + 0.012) + up * (pic.Size.Y * 0.36)
			P(g, "Smear", Vector3.new(pic.Size.X * 0.7, 0.12, 0.015), CFrame.lookAt(pos, pos + look) * CFrame.Angles(0, 0, math.rad(-6)), COL.Smear).CanQuery = false
		end
	end
	dbg(("NE2|DREAD photos: %d team photo(s) found, %d face(s) gouged out"):format(nPics, nGouge))
end

---------------------------------------------------------------- dried drag marks toward Jay's office (east aisle, flat)
Instance.section("d6") -- static-file key block (RacNE2Static)
do
	local g = group("DragMarks")
	local a = Vector3.new(126.0, y0 + 0.012, -73.5)
	local b = Vector3.new(126.0, y0 + 0.012, minZ + 1.2)
	local n = 0
	for _, off in ipairs({ -0.55, 0.55 }) do
		local steps = 14
		for i = 0, steps - 1 do
			local t0s, t1s = i / steps, (i + 1) / steps
			local p0 = a:Lerp(b, t0s) + Vector3.new(off + math.sin(t0s * 9 + off) * 0.25, 0, 0)
			local p1 = a:Lerp(b, t1s) + Vector3.new(off + math.sin(t1s * 9 + off) * 0.25, 0, 0)
			local mid = (p0 + p1) / 2
			local seg = P(g, "DragMark", Vector3.new(0.22 - i * 0.006, 0.012, (p1 - p0).Magnitude + 0.05), CFrame.lookAt(mid, p1), COL.Drag, M.SmoothPlastic)
			seg.Transparency = 0.15 + i * 0.03
			seg.CanQuery = false
			n += 1
		end
	end
	dbg(("NE2|DREAD dragmarks: %d dried drag-mark segment(s) from z -73.5 to Jay's office along x 126, flat, CanCollide false"):format(n))
end

---------------------------------------------------------------- coat rack with a jersey, north wall by the west corner
Instance.section("d7") -- static-file key block (RacNE2Static)
do
	local g = group("CoatRack")
	local rx, rz = maxX - 1.6, maxZ - 1.6
	Cyl(g, "Foot", 0.12, 1.6, CFrame.new(rx, y0 + 0.06, rz) * CFrame.Angles(0, 0, math.rad(90)), COL.Wood, M.Wood)
	P(g, "Pole", Vector3.new(0.18, 6.2, 0.18), CFrame.new(rx, y0 + 3.1, rz), COL.Wood, M.Wood)
	for i = 0, 3 do
		local a = i * math.pi / 2 + 0.4
		P(g, "Hook", Vector3.new(0.08, 0.08, 0.6), CFrame.new(rx + math.sin(a) * 0.3, y0 + 5.8, rz + math.cos(a) * 0.3) * CFrame.Angles(math.rad(-25), a, 0), COL.Wood, M.Wood)
	end
	-- jersey hanging from one hook
	local jc = CFrame.new(rx - 0.35, y0 + 4.55, rz - 0.2) * CFrame.Angles(0, math.rad(30), math.rad(3))
	local body = P(g, "Jersey", Vector3.new(1.5, 2.1, 0.12), jc, COL.Jersey, M.Fabric)
	P(g, "Sleeve", Vector3.new(0.55, 0.7, 0.12), jc * CFrame.new(-0.95, 0.65, 0) * CFrame.Angles(0, 0, math.rad(-20)), COL.Jersey, M.Fabric)
	P(g, "Sleeve", Vector3.new(0.55, 0.7, 0.12), jc * CFrame.new(0.95, 0.65, 0) * CFrame.Angles(0, 0, math.rad(20)), COL.Jersey, M.Fabric)
	label(gui(body, Enum.NormalId.Front, 80), "11", COL.Gold, Enum.Font.GothamBlack)
	label(gui(body, Enum.NormalId.Back, 80), "11", COL.Gold, Enum.Font.GothamBlack)
	-- a coat on the floor under it
	local c = P(g, "FallenCoat", Vector3.new(1.6, 0.08, 1.2), CFrame.new(rx - 0.4, y0 + 0.05, rz + 1.2) * CFrame.Angles(0, 0.7, 0), Color3.fromRGB(50, 46, 44), M.Fabric)
	c.CanQuery = false
	dbg(("NE2|DREAD coatrack: coat rack with jersey #11 at %.1f, %.1f, CanCollide false"):format(rx, rz))
end

---------------------------------------------------------------- hanging cord and broken ceiling tile with insulation
Instance.section("d8") -- static-file key block (RacNE2Static)
do
	local g = group("HangingCord")
	local hx, hz = 124.0, -90.0
	local top = ceilY - 0.05
	local len = 3.4
	P(g, "Cord", Vector3.new(0.05, len, 0.05), CFrame.new(hx, top - len / 2, hz) * CFrame.Angles(math.rad(2), 0, math.rad(-3)), COL.Cord)
	P(g, "CordLoop", Vector3.new(0.45, 0.6, 0.05), CFrame.new(hx - 0.1, top - len - 0.25, hz), COL.Cord)
	dbg(("NE2|DREAD cord: cord hanging from the ceiling at %.1f, %.1f down to y %.1f"):format(hx, hz, top - len - 0.55))
end
do
	local g = group("BrokenCeiling")
	local bx, bz = 131.0, -80.0
	local hole = P(g, "CeilingHole", Vector3.new(1.9, 0.02, 3.9), CFrame.new(bx, ceilY - 0.08, bz), COL.Hole)
	hole.CanQuery = false
	local tile = P(g, "HangingTile", Vector3.new(1.9, 0.08, 3.8), CFrame.new(bx + 0.3, ceilY - 0.9, bz + 1.2) * CFrame.Angles(math.rad(28), math.rad(8), math.rad(-6)), Color3.fromRGB(214, 214, 208))
	tile.CanQuery = false
	local ins = P(g, "InsulationSheet", Vector3.new(1.4, 2.6, 0.12), CFrame.new(bx - 0.2, ceilY - 1.4, bz - 0.6) * CFrame.Angles(math.rad(6), math.rad(15), math.rad(4)), COL.Insul, M.Fabric)
	ins.CanQuery = false
	P(g, "InsulationSheet", Vector3.new(0.9, 1.6, 0.1), CFrame.new(bx + 0.5, ceilY - 0.9, bz - 1.2) * CFrame.Angles(math.rad(-10), math.rad(-20), math.rad(8)), COL.Insul, M.Fabric).CanQuery = false
	local fallen = P(g, "FallenTile", Vector3.new(1.9, 0.06, 3.8), CFrame.new(bx + 0.4, y0 + 0.06, bz + 0.4) * CFrame.Angles(math.rad(3), math.rad(20), 0), Color3.fromRGB(214, 214, 208))
	fallen.CanQuery = false
	dbg(("NE2|DREAD ceiling: broken ceiling tile at %.1f, %.1f with dangling insulation and the tile on the floor, CanCollide false"):format(bx, bz))
end

---------------------------------------------------------------- filing cabinet, middle drawer hanging open (client slams it)
Instance.section("d9") -- static-file key block (RacNE2Static)
local drawerModel, cabinetPos
do
	local g = group("FileCabinet")
	local fx, fz = maxX - 1.25, -96.0
	cabinetPos = Vector3.new(fx, y0, fz)
	local body = CFrame.new(fx, y0, fz) * CFrame.Angles(0, math.rad(90), 0) -- front (look vector) faces -X, into the room
	P(g, "Cabinet", Vector3.new(1.9, 4.6, 2.2), body * CFrame.new(0, 2.3, 0), COL.Steel, M.Metal)
	for i = 0, 3 do
		local yc = 0.65 + i * 1.1
		if i ~= 1 then
			P(g, "DrawerFront", Vector3.new(1.8, 1.0, 0.06), body * CFrame.new(0, yc, -1.12), Color3.fromRGB(138, 142, 146), M.Metal)
			P(g, "Handle", Vector3.new(0.6, 0.1, 0.08), body * CFrame.new(0, yc + 0.2, -1.18), COL.Black, M.Metal)
		end
	end
	drawerModel = Model(g, "OpenDrawer")
	local open = 1.25
	P(drawerModel, "DrawerFront", Vector3.new(1.8, 1.0, 0.06), body * CFrame.new(0, 1.75, -1.12 - open), Color3.fromRGB(138, 142, 146), M.Metal)
	P(drawerModel, "Handle", Vector3.new(0.6, 0.1, 0.08), body * CFrame.new(0, 1.95, -1.18 - open), COL.Black, M.Metal)
	P(drawerModel, "DrawerBox", Vector3.new(1.7, 0.8, open), body * CFrame.new(0, 1.65, -1.1 - open / 2), Color3.fromRGB(120, 124, 128), M.Metal)
	for i = 1, 5 do
		P(drawerModel, "Folder", Vector3.new(0.04, 0.7, 1.0), body * CFrame.new(-0.6 + i * 0.2, 2.1, -1.1 - open / 2) * CFrame.Angles(0, 0, math.rad(rng:NextNumber(-8, 8))), COL.Manila)
	end
	drawerModel:SetAttribute("CloseOffset", Vector3.new(open - 0.05, 0, 0)) -- world +X slides it back into the cabinet -- world -X closes it (front faces -X)
	drawerModel:SetAttribute("Closed", false)
	for i = 1, 3 do
		P(g, "DroppedFolder", Vector3.new(1.0, 0.03, 1.3), CFrame.new(fx - 2.0 - i * 0.3, y0 + 0.02 * i, fz - 1.2 + i * 0.8) * CFrame.Angles(0, rng:NextNumber(0, 6), 0), COL.Manila).CanQuery = false
	end
	dbg(("NE2|DREAD cabinet: filing cabinet at %.1f, %.1f against the west wall, middle drawer hanging open, CanCollide false"):format(fx, fz))
end

---------------------------------------------------------------- landline off the hook, on the reception desk
Instance.section("d10") -- static-file key block (RacNE2Static)
do
	local g = group("Landline")
	local recep = office:FindFirstChild("Reception")
	local desk = recep and recep:FindFirstChild("Desk")
	local px, pz, py
	if desk and desk:IsA("BasePart") then
		px, pz, py = desk.Position.X + 0.4, desk.Position.Z + 1.9, desk.Position.Y + desk.Size.Y / 2
	else
		px, pz, py = minX + 1.9, maxZ - 6, y0 + 2.6
	end
	local cf = CFrame.new(px, py, pz) * CFrame.Angles(0, math.rad(-90), 0)
	local base = P(g, "PhoneBase", Vector3.new(1.1, 0.35, 0.8), cf * CFrame.new(0, 0.18, 0), COL.Phone)
	for r = 0, 3 do
		for c = 0, 2 do
			P(g, "Key", Vector3.new(0.12, 0.04, 0.1), cf * CFrame.new(-0.1 + c * 0.2, 0.37, -0.22 + r * 0.15), COL.Grey)
		end
	end
	-- handset lying off the hook beside the base
	local hs = P(g, "Handset", Vector3.new(0.28, 0.22, 1.0), cf * CFrame.new(0.95, 0.11, 0.25) * CFrame.Angles(0, math.rad(35), math.rad(90)), COL.Phone)
	P(g, "HandsetEnd", Vector3.new(0.36, 0.26, 0.3), hs.CFrame * CFrame.new(0, 0, 0.42), COL.Phone)
	P(g, "HandsetEnd", Vector3.new(0.36, 0.26, 0.3), hs.CFrame * CFrame.new(0, 0, -0.42), COL.Phone)
	-- curly cord: a few small segments
	for i = 0, 5 do
		local a = i * 1.1
		Cyl(g, "CordCoil", 0.06, 0.16, cf * CFrame.new(0.55 + i * 0.08, 0.08, 0.2 + math.sin(a) * 0.08) * CFrame.Angles(0, math.rad(90), 0), COL.Cord)
	end
	phone = base
	dbg(("NE2|DREAD landline: landline off the hook on the reception desk at %.1f, %.1f, %.1f"):format(px, py, pz))
end

---------------------------------------------------------------- the chair that moves when nobody looks (client side)
Instance.section("d11") -- static-file key block (RacNE2Static)
local mover
do
	local g = group("WatchingChair")
	mover = chair(g, CFrame.new(130.9, y0, -79.6) * CFrame.Angles(0, math.rad(160), 0), false)
	mover.Name = "WatchingChair"
	mover:SetAttribute("DreadMover", true)
	dbg(("NE2|DREAD watchingchair: office chair at 130.9, %.1f, -79.6 by the column, east of the cubicles; RacNE2DreadClient turns it toward whoever isn't looking"):format(y0))
end

---------------------------------------------------------------- sounds
Instance.section("d12") -- static-file key block (RacNE2Static)
local sources = {}
local function mkSound(key, parent)
	local info = SFX[key]
	local s = Instance.new("Sound")
	s.Name = "Dread_" .. key
	s.SoundId = info.id > 0 and ("rbxassetid://" .. info.id) or ""
	s.Volume = info.vol
	s.RollOffMode = Enum.RollOffMode.InverseTapered
	s.RollOffMinDistance = 6
	s.RollOffMaxDistance = 70
	s.Parent = parent
	sources[key] = s
	return s
end
local function anchorPart(name, pos)
	local p = P(dread, name, Vector3.new(0.2, 0.2, 0.2), CFrame.new(pos), COL.Black)
	p.Transparency = 1
	p.CanQuery = false
	return p
end
if phone then mkSound("phone", phone) end
mkSound("knock", anchorPart("KnockSource", Vector3.new(126.0, y0 + 3.5, minZ - 3.5)))
if cabinetPos then mkSound("drawer", anchorPart("DrawerSource", cabinetPos + Vector3.new(-1.5, 2, 0))) end
mkSound("paper", anchorPart("PaperSource", Vector3.new(140, y0 + 1, -80)))
mkSound("whisper", anchorPart("WhisperSource", Vector3.new((minX + maxX) / 2 + 6, y0 + 5, maxZ - 1.5)))
if mover and mover.PrimaryPart == nil then
	local seat = mover:FindFirstChild("Seat")
	if seat then mkSound("chair", seat) end
end
for key, info in pairs(SFX) do
	dbg(("NE2|DREADSFX id %s = %d (%s) volume %.2f, verified Audio+public on economy.roblox.com"):format(key, info.id, info.name, info.vol))
end
task.spawn(function()
	local list = {}
	for _, s in pairs(sources) do table.insert(list, s) end
	local ok, err = pcall(function()
		ContentProvider:PreloadAsync(list, function(id, status) 
			if status ~= Enum.AssetFetchStatus.Success then dbg(("NE2|DREADSFX preload %s -> %s"):format(id, tostring(status))) end
		end)
	end)
	print(("NE2|DREADSFX preload %s"):format(ok and "done" or ("failed: " .. tostring(err))))
end)

---------------------------------------------------------------- scare logic
Instance.section("d13") -- static-file key block (RacNE2Static)
local function inOffice(pos)
	return pos.X > minX and pos.X < maxX and pos.Z > minZ and pos.Z < maxZ and pos.Y > y0 - 3 and pos.Y < ceilY + 2
end
local function playersInOffice()
	local out = {}
	for _, pl in ipairs(Players:GetPlayers()) do
		local hrp = pl.Character and pl.Character:FindFirstChild("HumanoidRootPart")
		if hrp and inOffice(hrp.Position) then table.insert(out, { pl = pl, pos = hrp.Position }) end
	end
	return out
end
local function play(key, why)
	local s = sources[key]
	if not s or SFX[key].id <= 0 then
		dbg(("NE2|DREADSFX %s skipped (%s): no sound"):format(key, why))
		return
	end
	s.TimePosition = 0
	s:Play()
	dbg(("NE2|DREADSFX %s played id %d (%s)"):format(key, SFX[key].id, why))
end

-- per-player visit counters for the phone
local visit = {}
local last = { knock = 0, paper = 0, whisper = 0, drawer = 0 }
local drawerClosed = false
local lastPos = {}

task.spawn(function()
	while dread.Parent do
		task.wait(1)
		local now = os.clock()
		local inside = playersInOffice()
		local insideSet = {}
		for _, e in ipairs(inside) do insideSet[e.pl] = e end

		-- phone: 1-2 rings per visit, first after 12-30 s in the office, second 45-90 s later
		for pl, e in pairs(insideSet) do
			local v = visit[pl]
			if not v then
				v = { rings = 0, max = rng:NextInteger(1, 2), nextAt = now + rng:NextNumber(12, 30) }
				visit[pl] = v
			end
			if v.rings < v.max and now >= v.nextAt then
				v.rings += 1
				v.nextAt = now + rng:NextNumber(45, 90)
				play("phone", ("%s in the office, ring %d of %d this visit"):format(pl.Name, v.rings, v.max))
			end
		end
		for pl in pairs(visit) do
			if not insideSet[pl] then visit[pl] = nil end
		end

		if #inside > 0 then
			-- knocking from inside Jay's office, when someone is in the south half
			local south = false
			for _, e in ipairs(inside) do if e.pos.Z < -80 then south = true end end
			if south and now - last.knock > 40 and rng:NextNumber() < 0.25 then
				last.knock = now
				play("knock", "someone in the south half of the office")
				task.delay(0.9, function() if sources.knock then sources.knock:Play() end end)
			end
			if now - last.paper > 35 and rng:NextNumber() < 0.2 then
				last.paper = now
				play("paper", "random rustle while someone is in the office")
			end
			if now - last.whisper > 50 and rng:NextNumber() < 0.18 then
				last.whisper = now
				play("whisper", "distant whisper while someone is in the office")
			end
			-- drawer slam: a player walked past the open cabinet heading away, and is now 6+ studs past it
			if drawerModel and not drawerClosed and cabinetPos and now - last.drawer > 30 then
				for _, e in ipairs(inside) do
					local prev = lastPos[e.pl]
					local d = (Vector3.new(e.pos.X, cabinetPos.Y, e.pos.Z) - cabinetPos).Magnitude
					if prev then
						local pd = (Vector3.new(prev.X, cabinetPos.Y, prev.Z) - cabinetPos).Magnitude
						if pd < 5 and d >= 6 and d < 14 then
							drawerClosed = true
							last.drawer = now
							local off = drawerModel:GetAttribute("CloseOffset")
							for _, p in ipairs(drawerModel:GetDescendants()) do
								if p:IsA("BasePart") then
									TweenService:Create(p, TweenInfo.new(0.18, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { CFrame = p.CFrame + off }):Play()
								end
							end
							drawerModel:SetAttribute("Closed", true)
							task.delay(0.12, play, "drawer", ("%s walked past the filing cabinet"):format(e.pl.Name))
							-- reopen quietly later so it can happen again
							task.delay(75, function()
								if not drawerModel.Parent then return end
								for _, p in ipairs(drawerModel:GetDescendants()) do
									if p:IsA("BasePart") then p.CFrame = p.CFrame - off end
								end
								drawerModel:SetAttribute("Closed", false)
								drawerClosed = false
							end)
							break
						end
					end
				end
			end
		end
		for _, e in ipairs(inside) do lastPos[e.pl] = e.pos end
		for pl in pairs(lastPos) do if not insideSet[pl] then lastPos[pl] = nil end end
	end
end)
Players.PlayerRemoving:Connect(function(pl) visit[pl] = nil; lastPos[pl] = nil end)

-- chair creak: the client sets an attribute when it moves the chair; play the creak quietly
if mover then
	mover:GetAttributeChangedSignal("MovedAt"):Connect(function()
		local s = sources.chair
		if s and os.clock() - (s:GetAttribute("Last") or 0) > 8 then
			s:SetAttribute("Last", os.clock())
			play("chair", "the watching chair moved")
		end
	end)
end

rng = Random.new() -- build done: scares random again
Static.bind("D", root) -- static files: copy Gabe's Studio edits onto the dread props
print(("NE2|DREAD done: %d part(s) under %s, office x %.1f..%.1f z %.1f..%.1f floor %.2f ceiling %.2f"):format(count, dread:GetFullName(), minX, maxX, minZ, maxZ, y0, ceilY))
