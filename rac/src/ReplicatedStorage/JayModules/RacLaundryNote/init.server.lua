-- RacLaundryNote (Script, RunContext = Server): ReplicatedStorage/JayModules/RacLaundryNote  -- WOR-42 hints
-- Gabe (Dec 22 2026, 10:14 PM PT): hide the men's VB locker keypad code in the laundry room (and in Jay's office).
-- Adds ONE small paper note flat on the laundry room's south wall (interior face Z 47.45), at eye height, away from the
-- east-side entrance (opening Z 47.45..50.60 in the east wall X -34.4), the laundry cart (X -50.7..-48.1) and the
-- giant washer/dryer (Z >= 54.3). Not on, inside or overlapping any washer/dryer. CanCollide false.
-- ProximityPrompt "Read": RequiresLineOfSight true, MaxActivationDistance 5.
-- Does not edit RacLaundry (worker 4). Code: workspace attribute RacMvbCode (set by RacNorthEast2 from RacDetails), else 25134.
-- No lights, no Neon, SurfaceGui/BillboardGui LightInfluence 1. No forbidden word in any name.
-- Log: RACCODE|MENSLOCKER|hints=jayoffice,laundry

local RunService = game:GetService("RunService")
if not RunService:IsServer() then return end
if workspace:GetAttribute("RacLaundryNoteStarted") then return end
workspace:SetAttribute("RacLaundryNoteStarted", true)

local NOTE_X = -44.5
local NOTE_Y = 4.3 -- above floor top (~0.07)
local SOUTH_FACE_Z = 47.45
local NOTE_SIZE = Vector3.new(1.3, 0.95, 0.02)

local laundry = workspace:WaitForChild("RacLaundry", 120)
if not laundry then warn("RACCODE|MENSLOCKER|laundry=missing RacLaundry") return end
task.wait(2)

local code = workspace:GetAttribute("RacMvbCode")
local t0 = os.clock()
while type(code) ~= "string" and os.clock() - t0 < 30 do
	task.wait(0.5)
	code = workspace:GetAttribute("RacMvbCode")
end
if type(code) ~= "string" then code = "25134" end

-- snap to the actual south wall face if it can be found
local faceZ = SOUTH_FACE_Z
local rp = RaycastParams.new()
rp.FilterType = Enum.RaycastFilterType.Include
rp.FilterDescendantsInstances = { laundry }
local hit = workspace:Raycast(Vector3.new(NOTE_X, NOTE_Y, 49.0), Vector3.new(0, 0, -3), rp) -- stays north of the machines' fronts (Z 54.3)
if hit and hit.Instance.Name ~= "LaundryWall_South" then hit = nil end
if hit and hit.Normal.Z > 0.8 and math.abs(hit.Position.Z - SOUTH_FACE_Z) < 0.5 then
	faceZ = hit.Position.Z
end

local folder = Instance.new("Folder")
folder.Name = "RacLaundryNote"
folder.Parent = laundry

local p = Vector3.new(NOTE_X, NOTE_Y, faceZ + 0.04) -- WOR-42 hints: centre Z 47.49, back face 47.48, clear of wall face 47.45 (no z-fighting)
local note = Instance.new("Part")
note.Name = "LockerCodeNote"
note.Anchored = true
note.CanCollide = false
note.CanTouch = false
note.CanQuery = true
note.Size = NOTE_SIZE
note.CFrame = CFrame.lookAt(p, p + Vector3.new(0, 0, 1))
note.Color = Color3.fromRGB(226, 220, 196)
note.Material = Enum.Material.SmoothPlastic
note.TopSurface = Enum.SurfaceType.Smooth
note.BottomSurface = Enum.SurfaceType.Smooth
note.Parent = folder

local g = Instance.new("SurfaceGui")
g.Face = Enum.NormalId.Front
g.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
g.PixelsPerStud = 120
g.LightInfluence = 1
g.Brightness = 1
g.Parent = note
local small = Instance.new("TextLabel")
small.BackgroundTransparency = 1
small.Size = UDim2.fromScale(1, 1)
small.Text = "..."
small.TextScaled = true
small.Font = Enum.Font.IndieFlower
small.TextColor3 = Color3.fromRGB(60, 56, 70)
small.Parent = g

local pr = Instance.new("ProximityPrompt")
pr.Name = "ReadLaundryNote"
pr.ActionText = "Read"
pr.ObjectText = "Paper on the wall"
pr.HoldDuration = 0
pr.MaxActivationDistance = 5
pr.RequiresLineOfSight = true
pr.Parent = note

local current = nil
pr.Triggered:Connect(function()
	if current then current:Destroy() end
	local bb = Instance.new("BillboardGui")
	bb.Name = "LaundryNoteRead"
	bb.Size = UDim2.fromScale(4, 1.2)
	bb.StudsOffset = Vector3.new(0, 1.3, 0)
	bb.LightInfluence = 1
	bb.AlwaysOnTop = false
	bb.MaxDistance = 12
	bb.Adornee = note
	bb.Parent = note
	local tl = Instance.new("TextLabel")
	tl.BackgroundColor3 = Color3.fromRGB(226, 220, 196)
	tl.BackgroundTransparency = 0.05
	tl.Size = UDim2.fromScale(1, 1)
	tl.TextScaled = true
	tl.Font = Enum.Font.IndieFlower
	tl.TextColor3 = Color3.fromRGB(30, 30, 60)
	tl.Text = "men's vb locker room\n" .. code
	tl.Parent = bb
	current = bb
	task.delay(6, function() if bb.Parent then bb:Destroy() end end)
end)

print(("RACCODE|MENSLOCKER|hints=jayoffice,laundry|code=%s|laundryNote=%.2f,%.2f,%.2f|size=%.2f,%.2f,%.2f|faceZ=%.2f|wall=%s"):format(
	code, p.X, p.Y, p.Z, NOTE_SIZE.X, NOTE_SIZE.Y, NOTE_SIZE.Z, faceZ, hit and hit.Instance:GetFullName() or "none"))
