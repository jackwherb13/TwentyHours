-- Script (RunContext = Server): ReplicatedStorage/JayModules/RacKeyRoomDressing
-- Ambiance dressing for the locked upstairs key/overlook room built by RacKeyRoom (Gabe, Dec 22 2026:
-- "Also add some stuff in that room to make better ambiance."). Old office / storage feel.
-- Waits for workspace.RacKeyRoom and its FidgetTable, then parents everything into workspace.RacKeyRoomDressing.
-- Pitch black: no lights, no Neon, SurfaceGui LightInfluence 1 / AlwaysOnTop false. No name contains the JayDoors word.
-- Room (RacKeyRoom measurement): interior x 86.18..122.89, z 54.33..77.67, floor Y 12.27, ceiling Y 20.79.
-- Kept clear: the gate entry (S wall X 92..95), the straight line from the entry to the table, the table itself,
-- LootChest_Overlook at (104.0, 12.16, 76.15) and the north window wall.

local Workspace = game:GetService("Workspace")

local ROOM = { xW = 86.18, xE = 122.89, zS = 54.33, zN = 77.67, floorY = 12.27, ceilY = 20.79 }
local F = ROOM.floorY

local kr = Workspace:WaitForChild("RacKeyRoom", 120)
if not kr then
	warn("[RacKeyRoomDressing] RacKeyRoom not found; nothing dressed")
	return
end
local tbl = kr:WaitForChild("FidgetTable", 60)
local t0 = os.clock()
while kr:FindFirstChild("Gate") and #kr.Gate:GetChildren() == 0 and os.clock() - t0 < 30 do
	task.wait(0.5)
end
task.wait(1)
if not tbl then
	warn("[RacKeyRoomDressing] FidgetTable not found (RacKeyRoom table change not deployed?); dressing around the room centre")
end
local top = tbl and tbl:FindFirstChild("FidgetTableTop")
local tc = top and top.Position or Vector3.new((ROOM.xW + ROOM.xE) / 2, F + 2.7, (ROOM.zS + ROOM.zN) / 2)
local topY = (top and (top.Position.Y + top.Size.Y / 2)) or (tbl and tbl:GetAttribute("TableTopY")) or (F + 2.7)
local TX, TZ = tc.X, tc.Z

local old = Workspace:FindFirstChild("RacKeyRoomDressing")
if old then
	old:Destroy()
end
local folder = Instance.new("Folder")
folder.Name = "RacKeyRoomDressing"

local function part(name, size, cf, color, mat, props)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = mat or Enum.Material.SmoothPlastic
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.CastShadow = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	if props then
		for k, v in pairs(props) do
			p[k] = v
		end
	end
	p.Parent = folder
	return p
end
local function at(x, y, z)
	return CFrame.new(x, y, z)
end

local WOOD = Color3.fromRGB(92, 66, 44)
local WOOD_DARK = Color3.fromRGB(62, 45, 31)
local METAL = Color3.fromRGB(70, 72, 70)
local CARDBOARD = Color3.fromRGB(120, 98, 70)
local PAPER = Color3.fromRGB(196, 190, 170)

-- 1. dusty chair by the table, east side, facing the table (-X)
do
	local cx, cz = TX + 3.4, TZ + 0.3
	local face = CFrame.lookAt(Vector3.new(cx, 0, cz), Vector3.new(TX, 0, cz)) -- LookVector toward the table
	local function rel(dx, y, dz)
		return face * CFrame.new(dx, y, dz)
	end
	part("ChairSeat", Vector3.new(1.6, 0.16, 1.6), rel(0, F + 1.5, 0), WOOD, Enum.Material.Wood)
	part("ChairBack", Vector3.new(1.6, 1.7, 0.14), rel(0, F + 2.45, 0.75), WOOD, Enum.Material.Wood)
	for i, o in ipairs({ { -0.68, -0.68 }, { 0.68, -0.68 }, { -0.68, 0.68 }, { 0.68, 0.68 } }) do
		part("ChairLeg" .. i, Vector3.new(0.14, 1.42, 0.14), rel(o[1], F + 0.71, o[2]), WOOD_DARK, Enum.Material.Wood)
	end
end

-- 2. shelf with boxes and binders, against the west wall, north half (away from the entry)
do
	local sx = ROOM.xW + 0.65
	local z0, z1 = 69.0, 73.0
	local zc = (z0 + z1) / 2
	for _, z in ipairs({ z0 + 0.06, z1 - 0.06 }) do
		part("ShelfSide", Vector3.new(1.2, 6.0, 0.12), at(sx, F + 3.0, z), METAL, Enum.Material.Metal)
	end
	local shelves = { 0.3, 2.1, 3.9, 5.7 }
	for i, h in ipairs(shelves) do
		part("ShelfBoard" .. i, Vector3.new(1.2, 0.1, z1 - z0), at(sx, F + h, zc), METAL, Enum.Material.Metal)
	end
	-- bottom shelf: two boxes
	part("ShelfBox1", Vector3.new(1.0, 1.1, 1.6), at(sx, F + 0.35 + 0.55, 70.0), CARDBOARD, Enum.Material.Cardboard)
	part("ShelfBox2", Vector3.new(0.9, 0.8, 1.3), at(sx + 0.05, F + 0.35 + 0.4, 71.9), Color3.fromRGB(104, 86, 62), Enum.Material.Cardboard)
	-- second shelf: binders standing in a row
	local binderColors = { Color3.fromRGB(60, 62, 80), Color3.fromRGB(92, 50, 46), Color3.fromRGB(70, 76, 62), Color3.fromRGB(50, 50, 54), Color3.fromRGB(84, 74, 52) }
	for i, col in ipairs(binderColors) do
		part("ShelfBinder" .. i, Vector3.new(0.95, 1.25, 0.28), at(sx, F + 2.15 + 0.625, 69.4 + i * 0.34), col, Enum.Material.SmoothPlastic)
	end
	part("ShelfBinderFallen", Vector3.new(0.95, 0.28, 1.25), at(sx, F + 2.15 + 0.14, 72.2), Color3.fromRGB(66, 58, 70), Enum.Material.SmoothPlastic)
	-- third shelf: one box and a stack of papers
	part("ShelfBox3", Vector3.new(1.0, 0.9, 1.5), at(sx, F + 3.95 + 0.45, 70.2), CARDBOARD, Enum.Material.Cardboard)
	part("ShelfPaperStack", Vector3.new(0.9, 0.25, 1.2), at(sx, F + 3.95 + 0.125, 72.1), PAPER, Enum.Material.SmoothPlastic)
end

-- 3. old athletic equipment stacked against the east wall: folded mat, deflated ball, cones
do
	local ex = ROOM.xE - 0.9
	part("EquipFoldedMat", Vector3.new(1.5, 0.45, 3.2), at(ex, F + 0.225, 61.5), Color3.fromRGB(52, 62, 84), Enum.Material.Fabric)
	part("EquipFoldedMatTop", Vector3.new(1.4, 0.4, 3.0), at(ex, F + 0.65, 61.5), Color3.fromRGB(46, 56, 76), Enum.Material.Fabric)
	local ball = part("EquipDeflatedBall", Vector3.new(1.3, 0.55, 1.2), at(ex, F + 1.12, 61.6), Color3.fromRGB(150, 84, 40), Enum.Material.SmoothPlastic, { Shape = Enum.PartType.Ball })
	ball.Size = Vector3.new(1.3, 0.55, 1.2)
	for i, o in ipairs({ { 0, 60.0 }, { -0.1, 63.2 }, { 0.05, 63.2 } }) do
		local base = (i == 3) and 0.22 or 0
		part("EquipCone" .. i, Vector3.new(0.55, 0.9, 0.55), at(ex + o[1], F + base + 0.45, o[2]), Color3.fromRGB(170, 84, 36), Enum.Material.SmoothPlastic)
	end
end

-- 4. cobwebbed corners: thin semi-transparent sheets high in the NW and SE corners
local WEB = Color3.fromRGB(170, 170, 165)
local function web(name, corner, dx, dz)
	-- two crossed thin sheets fanning from the corner, plus one flat sheet along each wall
	local c = Vector3.new(corner.X, ROOM.ceilY - 0.05, corner.Z)
	part(name .. "A", Vector3.new(2.6, 0.03, 2.6), CFrame.new(c + Vector3.new(dx * 0.9, -0.9, dz * 0.9)) * CFrame.Angles(math.rad(dz * 35), math.rad(45), math.rad(dx * 35)), WEB, Enum.Material.Fabric, { Transparency = 0.72 })
	part(name .. "B", Vector3.new(1.8, 0.03, 1.8), CFrame.new(c + Vector3.new(dx * 0.6, -1.6, dz * 0.6)) * CFrame.Angles(math.rad(-dz * 25), math.rad(20), math.rad(-dx * 30)), WEB, Enum.Material.Fabric, { Transparency = 0.78 })
end
web("CobwebNW", Vector3.new(ROOM.xW, 0, ROOM.zN), 1, -1)
web("CobwebSE", Vector3.new(ROOM.xE, 0, ROOM.zS), -1, 1)

-- 5. papers scattered on the tabletop, at the ends, not covering the fidget in the middle
do
	local papers = {
		{ TX - 1.45, TZ - 0.55, 18 }, { TX - 1.25, TZ + 0.55, -12 }, { TX + 1.4, TZ + 0.5, 25 }, { TX + 1.5, TZ - 0.6, -8 }, { TX - 1.55, TZ + 0.05, 70 },
	}
	for i, q in ipairs(papers) do
		part("TablePaper" .. i, Vector3.new(0.72, 0.02, 0.95), at(q[1], topY + 0.01 + (i == 2 and 0.02 or 0), q[2]) * CFrame.Angles(0, math.rad(q[3]), 0), (i % 2 == 0) and Color3.fromRGB(182, 176, 156) or PAPER, Enum.Material.SmoothPlastic)
	end
end

-- 6. tipped-over trash can, SW area near the west wall, south of the shelf and away from the entry path
do
	local px, pz = ROOM.xW + 1.6, 64.5
	local cf = at(px, F + 0.62, pz) * CFrame.Angles(0, math.rad(30), math.rad(90))
	part("TippedTrashCan", Vector3.new(1.9, 1.25, 1.25), cf, Color3.fromRGB(78, 80, 76), Enum.Material.Metal, { Shape = Enum.PartType.Cylinder })
	part("TrashSpill1", Vector3.new(0.4, 0.3, 0.35), at(px + 1.6, F + 0.15, pz + 0.4) * CFrame.Angles(0.3, 0.8, 0.2), PAPER, Enum.Material.SmoothPlastic)
	part("TrashSpill2", Vector3.new(0.35, 0.25, 0.3), at(px + 2.0, F + 0.12, pz - 0.5) * CFrame.Angles(0.1, -0.5, 0.4), Color3.fromRGB(170, 164, 146), Enum.Material.SmoothPlastic)
end

-- 7. wall clock stopped at 3:33, high on the west wall above the shelf, facing +X
do
	local cy, cz = 17.6, 71.0
	local faceX = ROOM.xW + 0.08
	part("WallClockRim", Vector3.new(0.12, 1.7, 1.7), at(faceX, cy, cz) * CFrame.Angles(0, math.rad(90), 0), Color3.fromRGB(40, 38, 36), Enum.Material.SmoothPlastic, { Shape = Enum.PartType.Cylinder })
	part("WallClockFace", Vector3.new(0.04, 1.5, 1.5), at(faceX + 0.07, cy, cz) * CFrame.Angles(0, math.rad(90), 0), Color3.fromRGB(188, 184, 168), Enum.Material.SmoothPlastic, { Shape = Enum.PartType.Cylinder })
	-- hands: clock face is in the Y-Z plane; 12 is +Y, 3 is... choose +Z as 3 o'clock
	local function hand(name, hourAngleDeg, len, w)
		local a = math.rad(hourAngleDeg)
		local dir = Vector3.new(0, math.cos(a), math.sin(a))
		local mid = Vector3.new(faceX + 0.1, cy, cz) + dir * (len / 2)
		return part(name, Vector3.new(0.03, len, w), CFrame.lookAt(mid, mid + Vector3.xAxis, dir), Color3.fromRGB(24, 22, 22), Enum.Material.SmoothPlastic)
	end
	hand("WallClockHourHand", 3 * 30 + 3 * 2.5, 0.42, 0.07) -- 3:33
	hand("WallClockMinuteHand", 33 * 6, 0.62, 0.05)
	part("WallClockPin", Vector3.new(0.04, 0.1, 0.1), at(faceX + 0.11, cy, cz) * CFrame.Angles(0, math.rad(90), 0), Color3.fromRGB(24, 22, 22), Enum.Material.SmoothPlastic, { Shape = Enum.PartType.Cylinder })
end

-- 8. faded generic sports pennant on the east wall (no logos or team names), facing -X
do
	local pz, py = 66.5, 17.4
	local wx = ROOM.xE - 0.05
	part("Pennant", Vector3.new(0.04, 1.3, 2.6), at(wx, py, pz), Color3.fromRGB(92, 40, 44), Enum.Material.Fabric)
	local wedge = Instance.new("WedgePart")
	wedge.Name = "PennantTip"
	wedge.Anchored = true
	wedge.Size = Vector3.new(0.04, 1.3, 1.1)
	-- point toward -Z: rotate so the wedge slope faces the room side
	wedge.CFrame = CFrame.new(wx, py, pz - 1.3 - 0.55) * CFrame.Angles(0, math.rad(90), 0) * CFrame.Angles(0, 0, math.rad(90))
	wedge.Color = Color3.fromRGB(92, 40, 44)
	wedge.Material = Enum.Material.Fabric
	wedge.CanCollide = false
	wedge.CanTouch = false
	wedge.CanQuery = false
	wedge.CastShadow = false
	wedge.Parent = folder
	part("PennantStripe", Vector3.new(0.02, 0.18, 2.6), at(wx - 0.03, py, pz), Color3.fromRGB(170, 160, 130), Enum.Material.Fabric)
end

-- 9. faint ambient drip, 3D, on a small invisible anchor near the north window wall
do
	local a = part("AmbientAnchor", Vector3.new(0.2, 0.2, 0.2), at(TX + 6, ROOM.ceilY - 1.0, ROOM.zN - 1.5), Color3.new(0, 0, 0), Enum.Material.SmoothPlastic, { Transparency = 1 })
	local s = Instance.new("Sound")
	s.Name = "AmbientDrip"
	s.SoundId = "rbxassetid://9112893331" -- RacBasement "Drips" ambient
	s.Volume = 0.15
	s.Looped = true
	s.RollOffMaxDistance = 25
	s.RollOffMinDistance = 4
	s.Parent = a
	s:Play()
end

folder.Parent = Workspace
local n = 0
for _, d in ipairs(folder:GetDescendants()) do
	if d:IsA("BasePart") then
		n += 1
	end
end
print(string.format("RACKEYROOM|dressing|parts=%d", n))
