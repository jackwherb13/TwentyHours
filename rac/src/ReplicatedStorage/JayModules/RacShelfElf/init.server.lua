-- Script (RunContext = Server): ReplicatedStorage/JayModules/RacShelfElf  (Grok Bot, Dec 23 2026)
-- Hidden "Elf on the Shelf" Easter egg (Gabe, Dec 23 2026: "Yeah sure build a 3d model").
-- Classic generic red-suit elf built from parts (not modeled on any person).
-- Placement (Gabe, Dec 23 2026): inside the new hint closet by Athletic Training (RacHintCloset, behind the wooden
-- opening right of the CHEST DROPS poster). A small wall shelf is added on the EAST side wall of the closet (the side
-- RacHintCloset left clear for the elf; bounds.json clear_for_shelf = east), and the elf sits on its edge with its
-- legs dangling, facing out into the closet. The closet ceiling underside is at Y 5.55 and the elf reaches 1.27 above
-- the shelf top, so the shelf top is lowered from 4.5 to keep the pom 0.06 under the ceiling (about 4.22).
-- The closet geometry is read from Workspace.RacHintCloset at runtime (largest upright side-wall part on each X side,
-- ceiling underside, note position); if the closet is missing, the planned bounds are used.
-- RacHintCloset builds its shell with Z from the corridor side to the back (z0 > z1), so those parts carry a NEGATIVE
-- Size.Z; every extent below therefore uses the absolute size.
-- Pitch black: no lights, no Neon, no GUIs. Names avoid reserved words.
-- Output line: RACSHELFELF|placed|pos=...|parts=N.  Rollback: delete the RacShelfElf folder from JayModules.

local Workspace = game:GetService("Workspace")
local TweenService = game:GetService("TweenService")

local function log(fmt, ...)
	print("RACSHELFELF|" .. string.format(fmt, ...))
end

-- planned closet bounds (interior faces), used only if RacHintCloset is not found
local PLAN = { x0 = 6.95, x1 = 9.02, zBack = -15.5, zFront = -12.53, floorY = 0.06, ceilY = 5.55 }
local SHELF_TOP_MAX = 4.5 -- preferred shelf top height (lowered if the ceiling is too low)
local ELF_ABOVE_SHELF = 1.27 -- pom top above the shelf top
local CEIL_CLEAR = 0.06 -- gap between the pom and the ceiling underside
local SEAT_SINK = 0.01 -- elf sits this far into the shelf so the hips' bottom is not coplanar with the shelf top
local SIDE_EAST = true -- the east side wall is the one left clear for the elf
local SHELF_T = 0.08
local SHELF_DEPTH = 0.62 -- out from the side wall
local SHELF_LEN = 0.95 -- along the wall (Z)
local WALL_EMBED = 0.05 -- shelf back goes this far into the side wall (no coplanar faces, no gap)
local FRONT_INSET = 0.16 -- elf seat centre this far back from the shelf's front edge
local NOTE_CLEAR = 0.75 -- keep the shelf this far (along Z) from the note's centre

local closet = Workspace:WaitForChild("RacHintCloset", 90)
if closet then
	task.wait(1.5)
end

local function aabb(p)
	local cf, s = p.CFrame, p.Size
	local r, u, l = cf.RightVector, cf.UpVector, cf.LookVector
	local sx, sy, sz = math.abs(s.X), math.abs(s.Y), math.abs(s.Z)
	local ex = math.abs(r.X) * sx / 2 + math.abs(u.X) * sy / 2 + math.abs(l.X) * sz / 2
	local ey = math.abs(r.Y) * sx / 2 + math.abs(u.Y) * sy / 2 + math.abs(l.Y) * sz / 2
	local ez = math.abs(r.Z) * sx / 2 + math.abs(u.Z) * sy / 2 + math.abs(l.Z) * sz / 2
	local c = cf.Position
	return { x0 = c.X - ex, x1 = c.X + ex, y0 = c.Y - ey, y1 = c.Y + ey, z0 = c.Z - ez, z1 = c.Z + ez, p = p }
end

local boxes = {}
local notePos = nil
if closet then
	for _, d in ipairs(closet:GetDescendants()) do
		if d:IsA("BasePart") and d.Transparency < 0.95 then
			table.insert(boxes, aabb(d))
		end
		if d:IsA("TextLabel") or d:IsA("TextBox") then
			local t = string.lower(d.Text or "")
			if string.find(t, "geek", 1, true) then
				local holder = d:FindFirstAncestorWhichIsA("BasePart")
				if holder then
					notePos = holder.Position
				end
			end
		end
	end
end

-- side walls: tall parts (>= 3) that are thin in X (<= 0.8) and run along Z (>= 1)
local cx = (PLAN.x0 + PLAN.x1) / 2
local west, east = nil, nil
for _, b in ipairs(boxes) do
	local sx, sy, sz = b.x1 - b.x0, b.y1 - b.y0, b.z1 - b.z0
	local midX = (b.x0 + b.x1) / 2
	if sy >= 3 and sx <= 0.8 and sz >= 1 and math.abs(midX - cx) < 3 then
		if midX < cx then
			if not west or b.x1 > west.x1 then
				west = b
			end
		else
			if not east or b.x0 < east.x0 then
				east = b
			end
		end
	end
end

local source = closet and "RacHintCloset" or "planned bounds (RacHintCloset not found)"
local westFace = west and west.x1 or PLAN.x0
local eastFace = east and east.x0 or PLAN.x1
-- closet interior Z span from the chosen side wall
local sideRef = west or east
local zLo = sideRef and sideRef.z0 or PLAN.zBack
local zHi = sideRef and sideRef.z1 or PLAN.zFront

-- choose side: east by default (left clear for the elf); west only if the note sits on the east wall
local useEast = SIDE_EAST
if notePos and math.abs(notePos.X - eastFace) < 0.4 and math.abs(notePos.X - westFace) > 0.4 then
	useEast = false
end

-- shelf height: keep the pom under the ceiling underside
local ceilY = PLAN.ceilY
for _, b in ipairs(boxes) do
	local sx, sy, sz = b.x1 - b.x0, b.y1 - b.y0, b.z1 - b.z0
	if sy <= 0.8 and sx >= 1.5 and sz >= 1.5 and b.y0 > PLAN.floorY + 3 and b.y0 < PLAN.ceilY + 1.5 then
		if b.p.Name == "HintClosetCeiling" or ceilY == PLAN.ceilY then
			ceilY = b.y0
		end
	end
end
local SHELF_TOP = math.min(SHELF_TOP_MAX, ceilY - CEIL_CLEAR - ELF_ABOVE_SHELF)
local shelfZ = (zLo + zHi) / 2 + 0.25 -- slightly toward the entrance side of centre
if notePos and math.abs(notePos.Z - shelfZ) < NOTE_CLEAR and math.abs(notePos.X - (useEast and eastFace or westFace)) < 0.4 then
	shelfZ = notePos.Z + ((notePos.Z > (zLo + zHi) / 2) and -NOTE_CLEAR or NOTE_CLEAR)
end
shelfZ = math.clamp(shelfZ, zLo + SHELF_LEN / 2 + 0.1, zHi - SHELF_LEN / 2 - 0.1)

local shelfCF, frontDir
if useEast then
	-- shelf hangs from the east wall, extends toward -X; elf faces -X
	local back = eastFace + WALL_EMBED
	shelfCF = CFrame.new(back - SHELF_DEPTH / 2, SHELF_TOP - SHELF_T / 2, shelfZ)
	frontDir = -1
else
	local back = westFace - WALL_EMBED
	shelfCF = CFrame.new(back + SHELF_DEPTH / 2, SHELF_TOP - SHELF_T / 2, shelfZ)
	frontDir = 1
end

local old = Workspace:FindFirstChild("RacShelfElf")
if old then
	old:Destroy()
end
local model = Instance.new("Model")
model.Name = "RacShelfElf"

local function prop(name, size, cf, color, mat)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.CastShadow = false
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = mat
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = model
	return p
end

local WOOD = Color3.fromRGB(104, 76, 50)
prop("ElfWallShelf", Vector3.new(SHELF_DEPTH, SHELF_T, SHELF_LEN), shelfCF, WOOD, Enum.Material.Wood)
-- one diagonal bracket under the shelf, against the wall
do
	local bx = shelfCF.Position.X - frontDir * (SHELF_DEPTH / 2 - 0.2)
	prop("ElfWallShelfBracket", Vector3.new(0.06, 0.34, 0.06),
		CFrame.new(bx, SHELF_TOP - SHELF_T - 0.15, shelfZ) * CFrame.Angles(0, 0, math.rad(frontDir * 30)),
		Color3.fromRGB(70, 52, 36), Enum.Material.Wood)
end

-- seat point: on the shelf top, FRONT_INSET back from the front edge
local frontX = shelfCF.Position.X + frontDir * SHELF_DEPTH / 2
local seatWorld = Vector3.new(frontX - frontDir * FRONT_INSET, SHELF_TOP - SEAT_SINK, shelfZ)
-- elf faces local -Z; yaw -90 makes it face +X, +90 makes it face -X
local base = CFrame.new(seatWorld) * CFrame.Angles(0, math.rad(frontDir > 0 and -90 or 90), 0)

local RED = Color3.fromRGB(178, 30, 36)
local RED_DARK = Color3.fromRGB(140, 22, 28)
local WHITE = Color3.fromRGB(236, 234, 226)
local SKIN = Color3.fromRGB(236, 206, 178)
local DARK = Color3.fromRGB(24, 20, 20)

local root
local headParts = {}
local neckPivot

local function mk(name, size, localCF, color, mat, shape, isHead)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.CastShadow = false
	p.Size = size
	p.CFrame = base * localCF
	p.Color = color
	p.Material = mat or Enum.Material.Fabric
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	if shape then
		p.Shape = shape
	end
	p.Parent = model
	if root and p ~= root then
		local w = Instance.new("WeldConstraint")
		w.Part0 = root
		w.Part1 = p
		w.Parent = p
	end
	if isHead then
		table.insert(headParts, { part = p, localCF = localCF })
	end
	return p
end

root = mk("ElfRoot", Vector3.new(0.1, 0.1, 0.1), CFrame.new(0, 0.05, 0), RED, Enum.Material.SmoothPlastic)
root.Transparency = 1

-- body (local -Z = forward; shelf front edge is at local Z -FRONT_INSET)
mk("ElfHips", Vector3.new(0.34, 0.16, 0.26), CFrame.new(0, 0.08, 0.03), RED)
mk("ElfTorso", Vector3.new(0.32, 0.34, 0.22), CFrame.new(0, 0.33, 0.04), RED)
mk("ElfBelt", Vector3.new(0.34, 0.05, 0.24), CFrame.new(0, 0.18, 0.04), Color3.fromRGB(30, 26, 24))
mk("ElfCollar", Vector3.new(0.30, 0.06, 0.24), CFrame.new(0, 0.52, 0.03), WHITE)

for _, s in ipairs({ -1, 1 }) do
	local side = (s < 0) and "L" or "R"
	mk("ElfArm" .. side, Vector3.new(0.07, 0.40, 0.07), CFrame.new(s * 0.20, 0.30, 0.02) * CFrame.Angles(math.rad(-8), 0, math.rad(s * 6)), RED)
	mk("ElfMitt" .. side, Vector3.new(0.10, 0.10, 0.10), CFrame.new(s * 0.225, 0.09, -0.01), RED_DARK, Enum.Material.Fabric, Enum.PartType.Ball)
end

-- legs: thighs forward over the shelf edge, shins hanging down, red boots
for _, s in ipairs({ -1, 1 }) do
	local side = (s < 0) and "L" or "R"
	mk("ElfThigh" .. side, Vector3.new(0.09, 0.09, 0.26), CFrame.new(s * 0.09, 0.075, -0.12), RED)
	mk("ElfShin" .. side, Vector3.new(0.08, 0.30, 0.08), CFrame.new(s * 0.09, -0.10, -0.25), RED)
	mk("ElfBoot" .. side, Vector3.new(0.10, 0.10, 0.17), CFrame.new(s * 0.09, -0.27, -0.29), RED_DARK)
end

neckPivot = CFrame.new(0, 0.55, 0.03)
mk("ElfHead", Vector3.new(0.30, 0.30, 0.30), CFrame.new(0, 0.69, 0.03), SKIN, Enum.Material.SmoothPlastic, Enum.PartType.Ball, true)
for _, s in ipairs({ -1, 1 }) do
	local side = (s < 0) and "L" or "R"
	mk("ElfEye" .. side, Vector3.new(0.045, 0.045, 0.03), CFrame.new(s * 0.065, 0.71, -0.115), DARK, Enum.Material.SmoothPlastic, nil, true)
end
mk("ElfHatBrim", Vector3.new(0.08, 0.40, 0.40), CFrame.new(0, 0.815, 0.03) * CFrame.Angles(0, 0, math.rad(90)), WHITE, Enum.Material.Fabric, Enum.PartType.Cylinder, true)
local hatH, hatW, hatD = 0.34, 0.36, 0.17
local hatY = 0.855 + hatH / 2
for i = 1, 2 do
	local w = Instance.new("WedgePart")
	w.Name = "ElfHat" .. i
	w.Anchored = true
	w.CanCollide = false
	w.CanTouch = false
	w.CanQuery = false
	w.CastShadow = false
	w.Size = Vector3.new(hatW, hatH, hatD)
	w.Color = RED
	w.Material = Enum.Material.Fabric
	-- WedgePart: vertical face at local +Z, slope falling toward local -Z
	local zoff = (i == 1) and hatD / 2 or -hatD / 2
	local rot = (i == 1) and CFrame.Angles(0, math.rad(180), 0) or CFrame.new()
	local lcf = CFrame.new(0, hatY, 0.03 + zoff) * rot
	w.CFrame = base * lcf
	w.Parent = model
	local wc = Instance.new("WeldConstraint")
	wc.Part0 = root
	wc.Part1 = w
	wc.Parent = w
	table.insert(headParts, { part = w, localCF = lcf })
end
mk("ElfHatPom", Vector3.new(0.11, 0.11, 0.11), CFrame.new(0, 0.855 + hatH + 0.02, 0.03), WHITE, Enum.Material.Fabric, Enum.PartType.Ball, true)

model.PrimaryPart = root
model.Parent = Workspace

local n = 0
for _, d in ipairs(model:GetDescendants()) do
	if d:IsA("BasePart") then
		n += 1
	end
end
log("placed|pos=%.2f,%.2f,%.2f|parts=%d|spot=hint closet %s wall shelf top %.2f|geom=%s|walls=%s/%s|note=%s|ceiling=%.2f",
	seatWorld.X, seatWorld.Y, seatWorld.Z, n, useEast and "east" or "west", SHELF_TOP, source,
	west and west.p.Name or "plan", east and east.p.Name or "plan",
	notePos and string.format("%.2f,%.2f,%.2f", notePos.X, notePos.Y, notePos.Z) or "none", ceilY)

-- slow random head turn every 20-40 s (head, eyes, hat, brim and pom turn together around the neck)
task.spawn(function()
	local rng = Random.new()
	local cur = 0
	while model.Parent do
		task.wait(rng:NextNumber(20, 40))
		local target = math.rad(rng:NextNumber(15, 40)) * ((rng:NextNumber() < 0.5) and -1 or 1)
		if math.abs(target - cur) < math.rad(10) then
			target = 0
		end
		local pivot = base * neckPivot
		local nv = Instance.new("NumberValue")
		nv.Value = cur
		local conn = nv.Changed:Connect(function(a)
			local turn = pivot * CFrame.Angles(0, a, 0) * pivot:Inverse()
			for _, h in ipairs(headParts) do
				h.part.CFrame = turn * base * h.localCF
			end
		end)
		local tw = TweenService:Create(nv, TweenInfo.new(1.8, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut), { Value = target })
		tw:Play()
		tw.Completed:Wait()
		conn:Disconnect()
		nv:Destroy()
		cur = target
	end
end)
