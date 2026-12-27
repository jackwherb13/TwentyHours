-- Script (RunContext = Server): ReplicatedStorage/JayModules/RacHintCloset
-- Hint closet behind the wooden panel right of the CHEST DROPS poster, south wall of the Athletic Recovery corridor.
-- Gabe (Dec 23 2026, 11:03 AM): "Or make an extra closet there that has a hint"; 11:1x AM: chose
-- "Open the wooden panel and build the closet behind the wall." Hint: "Coach keeps the Geek Bar in his office."
--
-- Opening the panel (runtime only; nothing in RAC_Tour is deleted or edited on disk):
--   * the invisible RAC_Tour._Collision box of the panel (X 6.954..9.022, Y 0..5.143, Z -12.515..-12.109) -> CanCollide false
--   * the corridor south wall collision box (X -7.467..10.553, Y 0..10.674, Z -12.531..-12.131) runs across the opening;
--     it is set CanCollide false and replaced by 3 invisible boxes in this model: wall left of the opening,
--     wall right of the opening, and the header above it (Y 5.143..10.674).
--   * the visible wooden panel is painted into the athletic_recovery_lightmap MeshParts (CanCollide false already);
--     a big mesh cannot be cut here, so a dark non-colliding cover hides it from the corridor and from inside.
-- Parts are found by path (RAC_Tour._Collision, named "c") plus world bounds within 0.1.
-- Pitch black: no lights, no Neon, SurfaceGui LightInfluence 1 / AlwaysOnTop false, no BillboardGui.
-- Output: RACHINTCLOSET|...

local Workspace = game:GetService("Workspace")
local RunService = game:GetService("RunService")

if not RunService:IsServer() then
	return
end

local MODEL_NAME = "RacHintCloset"
if Workspace:FindFirstChild(MODEL_NAME) then
	return
end

-- geometry (from the RAC_Tour collision hulls)
local OX0, OX1 = 6.954, 9.022 -- opening X
local OTOP = 5.143 -- opening top
local WALL_X0, WALL_X1 = -7.467, 10.553
local WALL_Y0, WALL_Y1 = 0.0, 10.674
local WALL_ZB, WALL_ZF = -12.531, -12.131 -- wall back face / corridor face

-- closet shell
local IX0, IX1 = 6.95, 9.02 -- interior X
local SX0, SX1 = 6.65, 9.32 -- outer X
local ZF, ZB = -12.20, -15.80 -- shell front (inside wall thickness) / outer back
local BACK_IN = -15.50 -- back wall inner face
local FLOOR_TOP = 0.06
local CEIL_BOT, CEIL_TOP = 5.55, 5.80

local DARK = Color3.fromRGB(34, 31, 28)
local DARKWALL = Color3.fromRGB(48, 44, 40)
local FLOORCOL = Color3.fromRGB(62, 48, 36)
local TRIM = Color3.fromRGB(112, 82, 52)
local COVER = Color3.fromRGB(12, 11, 10)
local PAPER = Color3.fromRGB(214, 204, 176)
local INK = Color3.fromRGB(38, 34, 60)

local model = Instance.new("Model")
model.Name = MODEL_NAME

local count = 0
local function box(name, x0, x1, y0, y1, z0, z1, color, material, collide, transparency)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	-- math.abs: callers may pass a span in reverse order (e.g. Z from the corridor back to the back wall);
	-- Roblox clamps a negative Size component to 0.05, which would collapse the part. The CFrame below is the true centre either way.
	p.Size = Vector3.new(math.abs(x1 - x0), math.abs(y1 - y0), math.abs(z1 - z0))
	p.CFrame = CFrame.new((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2)
	p.Color = color
	p.Material = material
	p.CanCollide = collide
	p.CanQuery = collide
	p.CanTouch = false
	p.Transparency = transparency or 0
	p.CastShadow = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = model
	count += 1
	return p
end

-- shell
box("HintClosetFloor", SX0, SX1, -0.20, FLOOR_TOP, ZF, ZB, FLOORCOL, Enum.Material.WoodPlanks, true)
box("HintClosetCeiling", SX0, SX1, CEIL_BOT, CEIL_TOP, ZF, ZB, DARK, Enum.Material.Concrete, true)
box("HintClosetBackWall", SX0, SX1, FLOOR_TOP - 0.05, CEIL_BOT + 0.05, BACK_IN, ZB, DARKWALL, Enum.Material.Concrete, true)
-- west side wall (-X); the note is on the back wall, both side walls stay clear for later dressing
box("HintClosetSideWest", SX0, IX0, FLOOR_TOP - 0.05, CEIL_BOT + 0.05, ZF, BACK_IN + 0.05, DARKWALL, Enum.Material.Concrete, true)
box("HintClosetSideEast", IX1, SX1, FLOOR_TOP - 0.05, CEIL_BOT + 0.05, ZF, BACK_IN + 0.05, DARKWALL, Enum.Material.Concrete, true)

-- dark covers over the wooden panel (non-colliding): corridor side and closet side
box("HintClosetPanelCoverHall", OX0 + 0.03, OX1 - 0.03, 0.0, OTOP - 0.03, WALL_ZF + 0.02, -12.05, COVER, Enum.Material.SmoothPlastic, false)
box("HintClosetPanelCoverInside", OX0 + 0.03, OX1 - 0.03, FLOOR_TOP - 0.02, OTOP - 0.03, -12.60, WALL_ZB - 0.02, COVER, Enum.Material.SmoothPlastic, false)

-- simple wood trim round the opening on the corridor face
box("HintClosetTrimWest", OX0 - 0.16, OX0 + 0.02, 0.0, OTOP + 0.16, -12.08, WALL_ZF + 0.05, TRIM, Enum.Material.Wood, false)
box("HintClosetTrimEast", OX1 - 0.02, OX1 + 0.16, 0.0, OTOP + 0.16, -12.08, WALL_ZF + 0.05, TRIM, Enum.Material.Wood, false)
box("HintClosetTrimTop", OX0 + 0.02, OX1 - 0.02, OTOP - 0.02, OTOP + 0.16, -12.08, WALL_ZF + 0.05, TRIM, Enum.Material.Wood, false)

-- scrawled note on the back wall
local note = box("HintClosetNote", 7.236, 8.736, 3.225, 4.275, -15.445, -15.415, PAPER, Enum.Material.SmoothPlastic, false)
local gui = Instance.new("SurfaceGui")
gui.Name = "HintNoteGui"
gui.Face = Enum.NormalId.Front -- LookVector points out of the Front face; the part is turned 180 so it faces the entrance (+Z)
gui.LightInfluence = 1
gui.AlwaysOnTop = false
gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
gui.PixelsPerStud = 100
gui.Parent = note
local label = Instance.new("TextLabel")
label.Name = "HintText"
label.BackgroundTransparency = 1
label.Size = UDim2.new(1, -12, 1, -12)
label.Position = UDim2.fromOffset(6, 6)
label.Font = Enum.Font.IndieFlower
label.TextScaled = true
label.TextWrapped = true
label.TextColor3 = INK
label.Rotation = -2
label.Text = "Coach keeps the Geek Bar in his office."
label.Parent = gui
-- flip: Front face points along -LookVector... keep the text readable by facing the part toward +Z
note.CFrame = CFrame.new(7.986, 3.75, -15.43) * CFrame.Angles(0, math.pi, 0) * CFrame.Angles(0, 0, math.rad(-3))

model.Parent = Workspace

-- open the panel collision
local function boundsOf(p)
	local cf, s = p.CFrame, p.Size
	local r, u, l = cf.RightVector, cf.UpVector, cf.LookVector
	local hx = math.abs(r.X) * s.X / 2 + math.abs(u.X) * s.Y / 2 + math.abs(l.X) * s.Z / 2
	local hy = math.abs(r.Y) * s.X / 2 + math.abs(u.Y) * s.Y / 2 + math.abs(l.Y) * s.Z / 2
	local hz = math.abs(r.Z) * s.X / 2 + math.abs(u.Z) * s.Y / 2 + math.abs(l.Z) * s.Z / 2
	local c = cf.Position
	return c.X - hx, c.X + hx, c.Y - hy, c.Y + hy, c.Z - hz, c.Z + hz
end

local function matches(p, b)
	local x0, x1, y0, y1, z0, z1 = boundsOf(p)
	local got = { x0, x1, y0, y1, z0, z1 }
	for i = 1, 6 do
		if math.abs(got[i] - b[i]) > 0.1 then
			return false
		end
	end
	return true
end

local PANEL_B = { 6.954, 9.022, 0.0, 5.143, -12.515, -12.109 }
local WALL_B = { -7.467, 10.553, 0.0, 10.674, -12.531, -12.131 }

local tour = Workspace:WaitForChild("RAC_Tour", 60)
local col = tour and tour:WaitForChild("_Collision", 30)
local panel, wall
if col then
	local deadline = os.clock() + 30
	repeat
		for _, p in ipairs(col:GetChildren()) do
			if p:IsA("BasePart") and p.Name == "c" then
				if not panel and matches(p, PANEL_B) then
					panel = p
				elseif not wall and matches(p, WALL_B) then
					wall = p
				end
			end
		end
		if panel and wall then
			break
		end
		task.wait(1)
	until os.clock() > deadline
end

local changed = {}
if panel then
	panel.CanCollide = false
	table.insert(changed, "panel box CanCollide=false")
else
	warn("RACHINTCLOSET|missing|panel collision box RAC_Tour._Collision.c X 6.95..9.02 Z -12.52..-12.11 not found")
end
if wall then
	wall.CanCollide = false
	box("HintClosetWallFillWest", WALL_X0, OX0, WALL_Y0, WALL_Y1, WALL_ZB, WALL_ZF, DARK, Enum.Material.SmoothPlastic, true, 1)
	box("HintClosetWallFillEast", OX1, WALL_X1, WALL_Y0, WALL_Y1, WALL_ZB, WALL_ZF, DARK, Enum.Material.SmoothPlastic, true, 1)
	box("HintClosetWallFillHeader", OX0, OX1, OTOP, WALL_Y1, WALL_ZB, WALL_ZF, DARK, Enum.Material.SmoothPlastic, true, 1)
	table.insert(changed, "wall box CanCollide=false + 3 invisible fills (west, east, header)")
else
	warn("RACHINTCLOSET|missing|corridor wall collision box RAC_Tour._Collision.c X -7.47..10.55 not found; wall left as is")
end

-- visible panel meshes: already CanCollide false; report them
local meshInfo = {}
if tour then
	for _, d in ipairs(tour:GetDescendants()) do
		if d:IsA("MeshPart") and d.Name:find("athletic_recovery_lightmap__s") then
			if d.CanCollide then
				d.CanCollide = false
				table.insert(changed, d.Name .. " CanCollide=false")
			end
			table.insert(meshInfo, d.Name .. ":collide=" .. tostring(d.CanCollide))
		end
	end
end

print(string.format("RACHINTCLOSET|opened|%s|meshes %s", #changed > 0 and table.concat(changed, "; ") or "nothing", table.concat(meshInfo, ",")))
print(string.format(
	"RACHINTCLOSET|built|pos=%.2f,%.2f,%.2f|parts=%d|interior X %.2f..%.2f Z %.2f..%.2f Y %.2f..%.2f",
	(IX0 + IX1) / 2, 2.8, (BACK_IN + WALL_ZB) / 2, count, IX0, IX1, BACK_IN, WALL_ZB, FLOOR_TOP, CEIL_BOT
))
