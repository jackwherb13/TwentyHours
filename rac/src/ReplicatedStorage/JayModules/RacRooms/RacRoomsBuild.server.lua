-- RacRoomsBuild (Script, RunContext = Server via RacRoomsBuild.meta.json)
-- Builds the missing real RAC rooms on floor 1 into Workspace.RacRooms:
--   Functional Training Studio, Multi-Use Room, Athletic Training Room,
--   Equipment Checkout cage, lobby trophy case + AED, Athletic Recovery corridor signs.
-- Idempotent: deletes and rebuilds Workspace.RacRooms each time it runs.
-- Never edits existing map parts. Probes real walls with raycasts and skips any
-- furniture spot that is already taken, so nothing clips into the map.
-- Toggles live in RacRoomsConfig.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local CollectionService = game:GetService("CollectionService")

local Cfg = require(script.Parent:WaitForChild("RacRoomsConfig"))
if not Cfg.Enabled then
	return
end
-- Wait for the Structural worker (RacFloor1) to finish its walls/doors, so our probes see them.
do
	local timeout = Cfg.ReadyTimeout or 30
	local t0w = os.clock()
	while not workspace:GetAttribute(Cfg.ReadyAttribute or "RacFloor1Ready") and os.clock() - t0w < timeout do
		task.wait(0.25)
	end
	if not workspace:GetAttribute(Cfg.ReadyAttribute or "RacFloor1Ready") then
		print("[RacRooms] RacFloor1Ready not set after " .. timeout .. "s; building anyway")
	end
	task.wait(0.5)
end

local FLOOR_Y = Cfg.FloorY or -0.11
local T = Cfg.WallThickness or 1
local GREEN = Cfg.Colors.MasonGreen
local GOLD = Cfg.Colors.MasonGold
local M = Enum.Material
local WALL_COLOR = Color3.fromRGB(196, 192, 184)
local WHITE = Color3.fromRGB(235, 235, 230)
local BLACK = Color3.fromRGB(25, 25, 28)
local STEEL = Color3.fromRGB(170, 174, 178)
local DARKSTEEL = Color3.fromRGB(70, 72, 76)

local function log(...)
	print("[RacRooms]", ...)
end
local function dbg(...)
	if Cfg.Debug then
		print("[RacRooms:debug]", ...)
	end
end

------------------------------------------------------------------ root
local old = workspace:FindFirstChild("RacRooms")
if old then
	old:Destroy()
end
local root = Instance.new("Folder")
root.Name = "RacRooms"
-- RacFloor1 darkens every light/neon/SurfaceGui it finds unless tagged RacKeepLit.
-- Our lights already follow HorrorLightsOff themselves (off in horror mode), and the
-- little status LEDs are meant to stay faintly visible, so opt the whole folder out.
CollectionService:AddTag(root, "RacKeepLit")
local shellFolder = Instance.new("Folder")
shellFolder.Name = "Shell" -- floors, ceilings, walls, signs, lights (ignored by furniture overlap checks)
shellFolder.Parent = root
root.Parent = workspace

------------------------------------------------------------------ parts
local function part(parent, name, size, cf, color, mat, opts)
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Color = color or WHITE
	p.Material = mat or M.SmoothPlastic
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.CanTouch = false
	if opts then
		for k, v in pairs(opts) do
			(p :: any)[k] = v
		end
	end
	p.Parent = parent
	return p
end
local NC = { CanCollide = false }
local function deco(parent, name, size, cf, color, mat, extra)
	local o = { CanCollide = false, CastShadow = false }
	if extra then
		for k, v in pairs(extra) do
			o[k] = v
		end
	end
	return part(parent, name, size, cf, color, mat, o)
end
local function cyl(parent, name, length, diameter, cf, color, mat, collide)
	-- cylinder axis = local X of cf
	return part(parent, name, Vector3.new(length, diameter, diameter), cf, color, mat,
		{ Shape = Enum.PartType.Cylinder, CanCollide = collide == true, CastShadow = false })
end
local function ball(parent, name, d, cf, color, mat)
	return part(parent, name, Vector3.new(d, d, d), cf, color, mat, { Shape = Enum.PartType.Ball, CanCollide = false })
end
local UPRIGHT = CFrame.Angles(0, 0, math.rad(90)) -- turns a cylinder's axis to vertical

local function label(p, face, text, color, bg, font, ppsOverride)
	local g = Instance.new("SurfaceGui")
	g.Face = face
	g.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	g.PixelsPerStud = ppsOverride or 40
	g.LightInfluence = 1
	g.Parent = p
	local t = Instance.new("TextLabel")
	t.BackgroundTransparency = bg and 0 or 1
	if bg then
		t.BackgroundColor3 = bg
	end
	t.Size = UDim2.fromScale(1, 1)
	t.Text = text
	t.TextColor3 = color
	t.TextScaled = true
	t.TextWrapped = true
	t.Font = font or Enum.Font.GothamBlack
	t.Parent = g
	return t
end

------------------------------------------------------------------ queries
local function extraExclusions()
	local list = { root }
	for _, n in ipairs({ "RacDetails", "RacAtmosphere" }) do
		local f = workspace:FindFirstChild(n)
		if f then
			table.insert(list, f)
		end
	end
	for _, plr in ipairs(Players:GetPlayers()) do
		if plr.Character then
			table.insert(list, plr.Character)
		end
	end
	return list
end

local function isCharacterPart(p)
	local m = p:FindFirstAncestorOfClass("Model")
	return m ~= nil and m:FindFirstChildOfClass("Humanoid") ~= nil
end

local function ignorableForRay(p)
	if not p:IsA("BasePart") then
		return false
	end
	if not p.CanCollide and p.Transparency > 0.5 then
		return true
	end
	return isCharacterPart(p)
end

local function cast(origin, dir)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local list = extraExclusions()
	for _ = 1, 12 do
		params.FilterDescendantsInstances = list
		local res = workspace:Raycast(origin, dir, params)
		if not res then
			return nil
		end
		if ignorableForRay(res.Instance) then
			table.insert(list, res.Instance)
		else
			return res
		end
	end
	return nil
end

local function areaFree(cf, size)
	local op = OverlapParams.new()
	op.FilterType = Enum.RaycastFilterType.Exclude
	local ex = extraExclusions()
	ex[1] = shellFolder -- our own furniture still counts, our shell does not
	local det = workspace:FindFirstChild("RacDetails")
	if det then
		table.remove(ex, table.find(ex, det))
	end
	op.FilterDescendantsInstances = ex
	for _, p in ipairs(workspace:GetPartBoundsInBox(cf, size, op)) do
		if not (not p.CanCollide and p.Transparency > 0.5) and not isCharacterPart(p) and not p:IsA("Terrain") then
			return false, p
		end
	end
	return true, nil
end

------------------------------------------------------------------ sides
local OUT = {
	minX = Vector3.new(-1, 0, 0),
	maxX = Vector3.new(1, 0, 0),
	minZ = Vector3.new(0, 0, -1),
	maxZ = Vector3.new(0, 0, 1),
}
local function alongRange(b, side)
	if side == "minX" or side == "maxX" then
		return b.minZ, b.maxZ
	end
	return b.minX, b.maxX
end
-- point on a side: face coordinate, along coordinate t, offset outward, height y
local function sidePoint(b, side, t, off, y)
	local f = b[side]
	local o = OUT[side]
	if side == "minX" or side == "maxX" then
		return Vector3.new(f + o.X * off, y, t)
	end
	return Vector3.new(t, y, f + o.Z * off)
end
local function alongDir(side)
	if side == "minX" or side == "maxX" then
		return Vector3.new(0, 0, 1)
	end
	return Vector3.new(1, 0, 0)
end

local function median(t)
	table.sort(t)
	return t[math.ceil(#t / 2)]
end

-- Find the real interior face of a side near the planned one.
local function refineSide(b, side)
	local lo, hi = alongRange(b, side)
	local y = FLOOR_Y + Cfg.ProbeHeight
	local hits = {}
	for _, f in ipairs({ 0.15, 0.3, 0.45, 0.55, 0.7, 0.85 }) do
		local t = lo + (hi - lo) * f
		local origin = sidePoint(b, side, t, -4, y)
		local res = cast(origin, OUT[side] * 8)
		if res then
			local p = res.Position
			table.insert(hits, (side == "minX" or side == "maxX") and p.X or p.Z)
		end
	end
	if #hits >= 2 then
		return median(hits), true, #hits
	end
	return b[side], false, #hits
end

-- Gaps (openings) along a side, as {from, to} in along-coordinates.
local function scanGaps(b, side)
	local lo, hi = alongRange(b, side)
	local y = FLOOR_Y + Cfg.ProbeHeight
	local gaps, cur = {}, nil
	local t = lo + 0.5
	while t <= hi - 0.5 do
		local res = cast(sidePoint(b, side, t, -1.5, y), OUT[side] * 3.5)
		if not res then
			if cur then
				cur[2] = t
			else
				cur = { t, t }
			end
		elseif cur then
			table.insert(gaps, cur)
			cur = nil
		end
		t += 1
	end
	if cur then
		table.insert(gaps, cur)
	end
	return gaps
end

------------------------------------------------------------------ lights
local lights = {}
local function fixture(parent, pos)
	local size = Vector3.new(4, 0.2, 2)
	if parent.Name == "AthleticTraining" then -- zfight fix Dec 23 2026: top was 0.02 under the slab top (8.565 vs 8.585); trim 0.06 off the top, underside unchanged
		size = Vector3.new(4, 0.14, 2)
		pos = pos - Vector3.new(0, 0.03, 0)
	end
	local p = part(parent, "CeilingPanel", size, CFrame.new(pos), Color3.fromRGB(150, 150, 145), M.SmoothPlastic, NC)
	local l = Instance.new("SurfaceLight")
	l.Face = Enum.NormalId.Bottom
	l.Range = 18
	l.Angle = 120
	l.Brightness = 1.4
	l.Color = Color3.fromRGB(235, 240, 255)
	l.Enabled = false -- pb2: pitch black, never lit before refreshLights
	l.Parent = p
	table.insert(lights, { part = p, light = l })
end
local function setLights(on)
	for _, f in ipairs(lights) do
		f.light.Enabled = on
		f.part.Material = on and M.Neon or M.SmoothPlastic
		f.part.Color = on and Color3.fromRGB(240, 245, 255) or Color3.fromRGB(150, 150, 145)
	end
	root:SetAttribute("LightsOn", on)
end

-- HorrorLightsOff lives in ReplicatedStorage.JayModules.Config; older builds had it in 20HoursDan.Config.
local lightConfigs = {}
for _, path in ipairs({ { "JayModules", "Config" }, { "20HoursDan", "Config" } }) do
	local folder = ReplicatedStorage:FindFirstChild(path[1])
	local mod = folder and folder:FindFirstChild(path[2])
	if mod and mod:IsA("ModuleScript") then
		local ok, c = pcall(require, mod)
		if ok and type(c) == "table" then
			table.insert(lightConfigs, c)
		end
	end
end
local function wantLightsOn()
	if Cfg.LightsOnOverride ~= nil then
		return Cfg.LightsOnOverride == true
	end
	for _, c in ipairs(lightConfigs) do
		if c.HorrorLightsOff ~= nil then
			return c.HorrorLightsOff == false
		end
	end
	local attr = workspace:GetAttribute("HorrorLightsOff")
	if attr ~= nil then
		return attr == false
	end
	return false -- horror mode default: lights off
end

------------------------------------------------------------------ doors
local doors = {}
local function makeSlider(parent, name, objectText, panel, closedCF, slideVec, inwardVec)
	local model = parent
	local open = false
	local busy = false
	local midCF = closedCF + inwardVec
	local openCF = midCF + slideVec
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "RacRoomsPrompt"
	prompt.ActionText = "Open"
	prompt.ObjectText = objectText
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 9
	prompt.RequiresLineOfSight = false
	prompt.Parent = panel
	local mod = Instance.new("PathfindingModifier") -- lets Jay plan routes through it
	mod.PassThrough = true
	mod.Parent = panel
	local info = TweenInfo.new((Cfg.DoorSlideTime or 0.6) / 2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	local function setOpen(want)
		if busy or want == open then
			return
		end
		busy = true
		panel.CanCollide = false
		local a, b2 = midCF, (want and openCF or closedCF)
		local tw1 = TweenService:Create(panel, info, { CFrame = a })
		tw1:Play()
		tw1.Completed:Wait()
		local tw2 = TweenService:Create(panel, info, { CFrame = b2 })
		tw2:Play()
		tw2.Completed:Wait()
		open = want
		panel.CanCollide = not open
		prompt.ActionText = open and "Close" or "Open"
		model:SetAttribute("Open", open)
		busy = false
	end
	prompt.Triggered:Connect(function()
		setOpen(not open)
	end)
	model:SetAttribute("Open", false)
	model:SetAttribute("RacDoor", true) -- lets RacDetails keep its door clearance around it
	panel:SetAttribute("RacDoor", true)
	local d = { center = closedCF.Position, setOpen = setOpen, isOpen = function()
		return open or busy
	end }
	table.insert(doors, d)
	if Cfg.DoorStartsOpen then
		task.defer(setOpen, true)
	end
	return d
end

-- A sliding wall door in an opening of width w centred at along-coordinate t on side.
local function buildEntry(parent, b, side, t, w, ceilY, title)
	local h = math.min(Cfg.DoorHeight or 9, ceilY - FLOOR_Y - 0.5)
	local model = Instance.new("Model")
	model.Name = "RacRoomsEntry"
	model.Parent = parent
	local out = OUT[side]
	local ad = alongDir(side)
	local center = sidePoint(b, side, t, T / 2, FLOOR_Y + h / 2)
	local look = CFrame.lookAt(center, center + out)
	-- frame (casing) on both faces
	for _, s in ipairs({ -1, 1 }) do
		-- zfight fix Dec 23 2026: jamb inner face was coplanar with the wall end at the opening; widen 0.06 toward the opening, outer face unchanged
		local jamb = center + ad * (s * (w / 2 + 0.12))
		deco(model, "Casing", Vector3.new(0.36, h + 0.3, T + 0.3), CFrame.lookAt(jamb, jamb + out) + Vector3.new(0, 0.15, 0), DARKSTEEL, M.Metal)
	end
	local headPos = center + Vector3.new(0, h / 2 + 0.15, 0)
	deco(model, "CasingTop", Vector3.new(w + 0.6, 0.3, T + 0.3), CFrame.lookAt(headPos, headPos + out), DARKSTEEL, M.Metal)
	local panel = part(model, "Panel", Vector3.new(w - 0.15, h - 0.1, 0.35), look, Color3.fromRGB(120, 90, 60), M.Wood)
	-- little window + push bar so it reads as a real gym door
	local win = deco(model, "Window", Vector3.new(1.2, 2.4, 0.4), look * CFrame.new(w * 0.25, 1.4, 0), Color3.fromRGB(150, 180, 190), M.Glass, { Transparency = 0.5 })
	local bar = deco(model, "PushBar", Vector3.new(w * 0.55, 0.25, 0.5), look * CFrame.new(0, -0.6, 0), STEEL, M.Metal)
	for _, p in ipairs({ win, bar }) do
		local wc = Instance.new("WeldConstraint")
		wc.Part0, wc.Part1 = panel, p
		wc.Parent = p
		p.Anchored = false
	end
	-- slide toward whichever end of the side is farther away
	local lo, hi = alongRange(b, side)
	local dirSign = (hi - t) > (t - lo) and 1 or -1
	makeSlider(model, "Entry", title, panel, look, ad * dirSign * (w - 0.4), -out * (T / 2 + 0.45))
	model.PrimaryPart = panel
	return model
end

------------------------------------------------------------------ walls / floors / ceilings
local function wallSeg(parent, b, side, t0, t1, ceilY, y0)
	if t1 - t0 < 0.3 then
		return
	end
	y0 = y0 or FLOOR_Y
	local len = t1 - t0
	local hgt = ceilY - y0
	local c = sidePoint(b, side, (t0 + t1) / 2, T / 2 - 0.05, y0 + hgt / 2)
	local size = (side == "minX" or side == "maxX") and Vector3.new(T + 0.1, hgt, len) or Vector3.new(len, hgt, T + 0.1)
	part(parent, "Wall", size, CFrame.new(c), WALL_COLOR, M.Concrete)
	-- Mason green base stripe on the inside face
	local s = sidePoint(b, side, (t0 + t1) / 2, -0.16, FLOOR_Y + 0.6)
	local ssize = (side == "minX" or side == "maxX") and Vector3.new(0.1, 1.2, len) or Vector3.new(len, 1.2, 0.1)
	if y0 == FLOOR_Y then
		deco(parent, "BaseStripe", ssize, CFrame.new(s), GREEN, M.SmoothPlastic)
	end
end

local function floorFound(x, z)
	local res = cast(Vector3.new(x, FLOOR_Y + 1.5, z), Vector3.new(0, -4, 0))
	return res ~= nil and math.abs(res.Position.Y - FLOOR_Y) < 0.8
end

local function buildFloorRect(parent, r, color, mat)
	local missing = 0
	for _, f in ipairs({ { 0.5, 0.5 }, { 0.2, 0.2 }, { 0.8, 0.2 }, { 0.2, 0.8 }, { 0.8, 0.8 } }) do
		if not floorFound(r.minX + (r.maxX - r.minX) * f[1], r.minZ + (r.maxZ - r.minZ) * f[2]) then
			missing += 1
		end
	end
	if missing < 3 then
		return false
	end
	local sx, sz = r.maxX - r.minX, r.maxZ - r.minZ
	part(parent, "Floor", Vector3.new(sx, 1, sz), CFrame.new((r.minX + r.maxX) / 2, FLOOR_Y - 0.5, (r.minZ + r.maxZ) / 2), color, mat)
	return true
end

local function findCeiling(b)
	local ys = {}
	for _, f in ipairs({ { 0.5, 0.5 }, { 0.25, 0.25 }, { 0.75, 0.75 }, { 0.25, 0.75 }, { 0.75, 0.25 } }) do
		local x = b.minX + (b.maxX - b.minX) * f[1]
		local z = b.minZ + (b.maxZ - b.minZ) * f[2]
		local res = cast(Vector3.new(x, FLOOR_Y + 2.5, z), Vector3.new(0, 60, 0))
		if res and res.Position.Y > FLOOR_Y + 7.5 then
			table.insert(ys, res.Position.Y)
		end
	end
	if #ys >= 3 then
		return median(ys), true
	end
	return FLOOR_Y + (Cfg.DefaultCeilingHeight or 14), false
end

------------------------------------------------------------------ placement
local function aabb(cf, size)
	local hx, hz = size.X / 2, size.Z / 2
	local minX, maxX, minZ, maxZ = math.huge, -math.huge, math.huge, -math.huge
	for _, c in ipairs({ { hx, hz }, { -hx, hz }, { hx, -hz }, { -hx, -hz } }) do
		local p = cf * Vector3.new(c[1], 0, c[2])
		minX, maxX = math.min(minX, p.X), math.max(maxX, p.X)
		minZ, maxZ = math.min(minZ, p.Z), math.max(maxZ, p.Z)
	end
	return minX, maxX, minZ, maxZ
end

local function makeRoomCtx(name, def)
	local folder = Instance.new("Folder")
	folder.Name = name
	folder.Parent = root
	local sh = Instance.new("Folder")
	sh.Name = name
	sh.Parent = shellFolder
	return {
		name = name,
		def = def,
		b = table.clone(def.Bounds),
		folder = folder,
		shell = sh,
		reserved = {}, -- {minX,maxX,minZ,maxZ} kept clear (door swings, walkways)
		placed = 0,
		skipped = {},
		notes = {},
	}
end

local function reserve(ctx, minX, maxX, minZ, maxZ)
	table.insert(ctx.reserved, { minX, maxX, minZ, maxZ })
end

local function hitsReserved(ctx, cf, size)
	local a, b2, c, d = aabb(cf, size)
	for _, r in ipairs(ctx.reserved) do
		if a < r[2] and b2 > r[1] and c < r[4] and d > r[3] then
			return true
		end
	end
	return false
end

-- Try each candidate floor CFrame (local -Z = front of the item). size = footprint (X wide, Y tall, Z deep),
-- y0 = height of the item's bottom above the floor. build(model, cf) makes the parts.
local function place(ctx, name, size, y0, candidates, build)
	for _, cf in ipairs(candidates) do
		local testCF = cf * CFrame.new(0, y0 + size.Y / 2 + 0.15, 0)
		local test = Vector3.new(math.max(size.X - 0.1, 0.2), math.max(size.Y - 0.2, 0.2), math.max(size.Z - 0.1, 0.2))
		local free, blocker = areaFree(testCF, test)
		if free and not hitsReserved(ctx, cf, size) then
			local m = Instance.new("Model")
			m.Name = name
			build(m, cf)
			m.Parent = ctx.folder
			ctx.placed += 1
			return m
		end
		dbg(ctx.name, name, "spot blocked by", blocker and blocker:GetFullName() or "reserved area")
	end
	table.insert(ctx.skipped, name)
	return nil
end

-- floor CFrame for an item standing against a side, centred at along-coordinate t, facing into the room
local function wallCF(ctx, side, t, depth, gap)
	local p = sidePoint(ctx.b, side, t, -(depth / 2 + (gap or 0.3)), FLOOR_Y)
	return CFrame.lookAt(p, p - OUT[side])
end
local function floorCF(x, z, faceDir)
	local p = Vector3.new(x, FLOOR_Y, z)
	return CFrame.lookAt(p, p + (faceDir or Vector3.new(0, 0, -1)))
end

local function sign(parent, name, cf, w, h, title, sub)
	deco(parent, name .. "Trim", Vector3.new(w + 0.3, h + 0.3, 0.12), cf * CFrame.new(0, 0, 0.1), GOLD, M.SmoothPlastic)
	local p = deco(parent, name, Vector3.new(w, h, 0.2), cf, GREEN, M.SmoothPlastic)
	if sub then
		local g = Instance.new("SurfaceGui")
		g.Face = Enum.NormalId.Front
		g.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		g.PixelsPerStud = 40
		g.LightInfluence = 1
		g.Parent = p
		local t1 = Instance.new("TextLabel")
		t1.BackgroundTransparency = 1
		t1.Size = UDim2.fromScale(0.94, 0.6)
		t1.Position = UDim2.fromScale(0.03, 0.05)
		t1.Text = title
		t1.TextColor3 = GOLD
		t1.TextScaled = true
		t1.Font = Enum.Font.GothamBlack
		t1.Parent = g
		local t2 = t1:Clone()
		t2.Size = UDim2.fromScale(0.9, 0.3)
		t2.Position = UDim2.fromScale(0.05, 0.65)
		t2.Text = sub
		t2.TextColor3 = WHITE
		t2.Font = Enum.Font.GothamBold
		t2.Parent = g
	else
		label(p, Enum.NormalId.Front, title, GOLD)
	end
	return p
end

------------------------------------------------------------------ shell (walls, floor, ceiling, entry)
local function clamp(x, a, b2)
	if a > b2 then
		return (a + b2) / 2
	end
	return math.max(a, math.min(b2, x))
end

local function buildShell(ctx, floorColor, floorMat)
	local def, b = ctx.def, ctx.b
	local probe = def.Bounds
	local hasWall = {}
	for _, side in ipairs(def.ProbeSides or {}) do
		local v, ok, n = refineSide(probe, side)
		if ok and math.abs(v - probe[side]) <= 3.5 then
			b[side] = v
			hasWall[side] = true
		else
			hasWall[side] = false
		end
		dbg(ctx.name, side, "planned", probe[side], "found", v, ok, n)
	end

	local ceilY, ceilFound = findCeiling(b)
	ctx.ceilY = ceilY
	if def.Ceiling == "auto" and not ceilFound then
		local rects = { b }
		for _, r in ipairs(def.ExtraFloor or {}) do
			table.insert(rects, r)
		end
		for _, r in ipairs(rects) do
			part(ctx.shell, "Ceiling", Vector3.new(r.maxX - r.minX + 2 * T, 1, r.maxZ - r.minZ + 2 * T),
				CFrame.new((r.minX + r.maxX) / 2, ceilY + 0.5, (r.minZ + r.maxZ) / 2), Color3.fromRGB(205, 203, 196), M.Concrete)
		end
		table.insert(ctx.notes, ("added ceiling at Y %.1f"):format(ceilY))
	end
	if def.Floor == "auto" then
		if buildFloorRect(ctx.shell, b, floorColor, floorMat) then
			table.insert(ctx.notes, "added floor")
		end
		for _, r in ipairs(def.ExtraFloor or {}) do
			if buildFloorRect(ctx.shell, r, floorColor, floorMat) then
				table.insert(ctx.notes, "added extra floor")
			end
		end
	end

	-- walls + entry
	if def.BuildMissingWalls or def.InstallDoor then
		for _, side in ipairs(def.ProbeSides or {}) do
			local isEntry = def.InstallDoor and def.EntrySide == side
			local missing = not hasWall[side]
			if isEntry or (missing and def.BuildMissingWalls) then
				local gaps = scanGaps(b, side)
				local doorGap = nil
				if isEntry then
					local want = def.EntryAt or (select(1, alongRange(b, side)) + select(2, alongRange(b, side))) / 2
					local best = math.huge
					for _, g in ipairs(gaps) do
						local w = g[2] - g[1] + 1
						local d = (want < g[1] and g[1] - want) or (want > g[2] and want - g[2]) or 0
						if w >= 3 and d < best and d < 12 then
							best, doorGap = d, g
						end
					end
				end
				for _, g in ipairs(gaps) do
					local a0, a1 = g[1] - 0.5, g[2] + 0.5
					if g == doorGap then
						local gw = a1 - a0
						local w = math.min(Cfg.DoorWidth or 7, gw)
						local tc = clamp(def.EntryAt or (a0 + a1) / 2, a0 + w / 2, a1 - w / 2)
						wallSeg(ctx.shell, b, side, a0, tc - w / 2, ceilY)
						wallSeg(ctx.shell, b, side, tc + w / 2, a1, ceilY)
						local h = math.min(Cfg.DoorHeight or 9, ceilY - FLOOR_Y - 0.5)
						local headerHit = cast(sidePoint(b, side, tc, -1.5, FLOOR_Y + h + 1), OUT[side] * 3.5)
						if not headerHit then
							wallSeg(ctx.shell, b, side, tc - w / 2, tc + w / 2, ceilY, FLOOR_Y + h)
						end
						buildEntry(ctx.folder, b, side, tc, w, ceilY, def.Title)
						ctx.entry = { side = side, t = tc, w = w, h = h }
						if w < 6 then
							table.insert(ctx.notes, ("existing opening only %.1f studs wide; door fitted to it"):format(w))
						end
						-- keep the doorway clear inside
						local p1 = sidePoint(b, side, tc - w / 2 - 1, 0, 0)
						local p2 = sidePoint(b, side, tc + w / 2 + 1, -7, 0)
						reserve(ctx, math.min(p1.X, p2.X), math.max(p1.X, p2.X), math.min(p1.Z, p2.Z), math.max(p1.Z, p2.Z))
					elseif missing and def.BuildMissingWalls and (a1 - a0) >= 1.5 then
						wallSeg(ctx.shell, b, side, a0, a1, ceilY)
						table.insert(ctx.notes, ("filled open %s side %.0f..%.0f"):format(side, a0, a1))
					end
				end
				if isEntry and not doorGap then
					table.insert(ctx.notes, "no empty opening on the " .. side .. " side; existing entrance left as is")
				end
			end
		end
	end
	return ceilY
end

local function roomSigns(ctx, interiorSide, interiorT)
	local def, b = ctx.def, ctx.b
	local ceilY = ctx.ceilY or (FLOOR_Y + 14)
	if ctx.entry then
		local e = ctx.entry
		local y = math.min(FLOOR_Y + e.h + 1.4, ceilY - 1.1)
		-- outside face of the wall above the opening
		local outerOff = T
		local res = cast(sidePoint(b, e.side, e.t, T + 5, y), -OUT[e.side] * 6)
		if res then
			local pt = res.Position
			outerOff = (e.side == "minX" or e.side == "maxX") and math.abs(pt.X - b[e.side]) or math.abs(pt.Z - b[e.side])
		end
		local po = sidePoint(b, e.side, e.t, outerOff + 0.12, y)
		sign(ctx.shell, "EntrySign", CFrame.lookAt(po, po + OUT[e.side]), math.max(8, e.w + 2), 1.8, def.Title)
		local pi = sidePoint(b, e.side, e.t, -0.12, y)
		sign(ctx.shell, "InsideEntrySign", CFrame.lookAt(pi, pi - OUT[e.side]), math.max(6, e.w), 1.2, "EXIT")
	end
	if interiorSide then
		local y = math.min(FLOOR_Y + 8.6, ceilY - 1.8)
		local p = sidePoint(b, interiorSide, interiorT, -0.14, y)
		sign(ctx.shell, "RoomSign", CFrame.lookAt(p, p - OUT[interiorSide]), 12, 2.6, def.Title, def.Subtitle)
	end
end

local function lightGrid(ctx, rect, nx, nz)
	local y = (ctx.ceilY or (FLOOR_Y + 14)) - 0.12
	for i = 1, nx do
		for j = 1, nz do
			local x = rect.minX + (rect.maxX - rect.minX) * (i - 0.5) / nx
			local z = rect.minZ + (rect.maxZ - rect.minZ) * (j - 0.5) / nz
			fixture(ctx.shell, Vector3.new(x, y, z))
		end
	end
end

------------------------------------------------------------------ furniture builders (local -Z = front, +Z = back, Y 0 = floor)
local function kettlebell(m, cf, d, handleColor)
	ball(m, "Bell", d, cf * CFrame.new(0, d / 2, 0), BLACK, M.Metal)
	deco(m, "Handle", Vector3.new(d * 0.75, 0.1, 0.1), cf * CFrame.new(0, d + 0.25, 0), handleColor, M.Metal)
	deco(m, "HandleL", Vector3.new(0.1, 0.35, 0.1), cf * CFrame.new(-d * 0.33, d + 0.08, 0), handleColor, M.Metal)
	deco(m, "HandleR", Vector3.new(0.1, 0.35, 0.1), cf * CFrame.new(d * 0.33, d + 0.08, 0), handleColor, M.Metal)
end

local function buildKettlebellRack(m, cf)
	local colors = { Color3.fromRGB(200, 40, 40), Color3.fromRGB(240, 200, 40), Color3.fromRGB(40, 120, 220), Color3.fromRGB(40, 170, 70), Color3.fromRGB(150, 60, 170), Color3.fromRGB(230, 120, 30) }
	for i, y in ipairs({ 0.35, 1.45 }) do
		part(m, "Shelf" .. i, Vector3.new(7, 0.15, 1.8), cf * CFrame.new(0, y, 0), DARKSTEEL, M.Metal, if i == 1 then nil else NC)
	end
	for _, x in ipairs({ -3.4, 3.4 }) do
		for _, z in ipairs({ -0.8, 0.8 }) do
			deco(m, "Leg", Vector3.new(0.18, 2.4, 0.18), cf * CFrame.new(x, 1.2, z), DARKSTEEL, M.Metal)
		end
	end
	for i = 1, 6 do
		local x = -2.9 + (i - 1) * 1.16
		kettlebell(m, cf * CFrame.new(x, 0.43, 0), 0.75 + i * 0.03, colors[i])
		kettlebell(m, cf * CFrame.new(x, 1.53, 0), 0.5 + i * 0.03, colors[i])
	end
	-- one bell left on the floor in front of the rack
	kettlebell(m, cf * CFrame.new(1.5, 0, -1.9), 0.85, colors[4])
end

local function buildSled(m, cf)
	part(m, "Base", Vector3.new(2.6, 0.25, 2.6), cf * CFrame.new(0, 0.13, 0), DARKSTEEL, M.DiamondPlate)
	for _, x in ipairs({ -0.9, 0.9 }) do
		deco(m, "Runner", Vector3.new(0.25, 0.2, 3), cf * CFrame.new(x, 0.1, 0), Color3.fromRGB(40, 40, 40), M.Metal)
		local post = cyl(m, "Upright", 3.2, 0.25, cf * CFrame.new(x, 1.8, 1.1) * CFrame.Angles(math.rad(-15), 0, 0) * UPRIGHT, Color3.fromRGB(30, 30, 30), M.Metal)
		deco(m, "Pad", Vector3.new(0.5, 0.9, 0.35), post.CFrame * CFrame.new(1.3, 0, 0) * UPRIGHT:Inverse(), BLACK, M.Fabric)
	end
	cyl(m, "Post", 1.2, 0.3, cf * CFrame.new(0, 0.85, 0) * UPRIGHT, STEEL, M.Metal)
	for i = 1, 3 do
		cyl(m, "Plate", 0.22, 1.7 - i * 0.15, cf * CFrame.new(0, 0.3 + i * 0.23, 0) * UPRIGHT, BLACK, M.Plastic)
	end
end

local function buildPlyo(m, cf)
	local wood = Color3.fromRGB(176, 132, 84)
	part(m, "BoxLarge", Vector3.new(2.6, 2.2, 2.6), cf * CFrame.new(-1.5, 1.1, 0), wood, M.Wood)
	part(m, "BoxMid", Vector3.new(2.2, 1.6, 2.2), cf * CFrame.new(1.6, 0.8, 0.1), wood, M.Wood)
	part(m, "BoxSmall", Vector3.new(1.8, 1.1, 1.8), cf * CFrame.new(1.6, 2.15, 0.1) * CFrame.Angles(0, math.rad(12), 0), wood, M.Wood)
	local tag = deco(m, "Stencil", Vector3.new(1.8, 0.6, 0.05), cf * CFrame.new(-1.5, 1.2, -1.33), GOLD, M.SmoothPlastic)
	label(tag, Enum.NormalId.Front, "24 IN", BLACK, nil, Enum.Font.GothamBlack)
end

local function buildBattleRopes(m, cf, len)
	len = len or 16
	part(m, "Anchor", Vector3.new(0.9, 1.4, 0.9), cf * CFrame.new(0, 0.7, len / 2), BLACK, M.Metal)
	deco(m, "Ring", Vector3.new(0.7, 0.7, 0.12), cf * CFrame.new(0, 1.0, len / 2 - 0.5), STEEL, M.Metal)
	for _, side in ipairs({ -1, 1 }) do
		local segs = 7
		local segLen = (len - 1) / segs
		for i = 1, segs do
			local z = len / 2 - 0.6 - (i - 0.5) * segLen
			local x = side * (0.35 + 0.18 * i) + 0.35 * math.sin(i * 1.7) * side
			cyl(m, "Rope", segLen + 0.15, 0.35, cf * CFrame.new(x, 0.18, z) * CFrame.Angles(0, math.rad(90 + side * 4 * math.sin(i)), 0), Color3.fromRGB(32, 32, 34), M.Fabric)
		end
		deco(m, "Grip", Vector3.new(0.4, 0.4, 1), cf * CFrame.new(side * 1.6, 0.18, -len / 2 + 0.6), WHITE, M.Fabric)
	end
end

local function buildMirrors(m, cf, w)
	local n = math.max(1, math.floor(w / 4))
	local pw = w / n
	for i = 1, n do
		local x = -w / 2 + (i - 0.5) * pw
		part(m, "Mirror", Vector3.new(pw - 0.12, 6, 0.12), cf * CFrame.new(x, 4.5, 0), Color3.fromRGB(200, 212, 218), M.Glass, { Reflectance = 0.45, CanCollide = false })
	end
	deco(m, "TrimTop", Vector3.new(w, 0.15, 0.25), cf * CFrame.new(0, 7.55, 0), STEEL, M.Metal)
	deco(m, "TrimBottom", Vector3.new(w, 0.15, 0.25), cf * CFrame.new(0, 1.45, 0), STEEL, M.Metal)
	-- something written in the fog on one mirror
	local note = deco(m, "Smudge", Vector3.new(2.6, 1.2, 0.02), cf * CFrame.new(-w / 2 + pw * 0.5, 5.2, -0.08), Color3.fromRGB(255, 255, 255), M.SmoothPlastic, { Transparency = 1 })
	local t = label(note, Enum.NormalId.Front, "behind you", Color3.fromRGB(220, 225, 230), nil, Enum.Font.IndieFlower)
	t.TextTransparency = 0.45
end

local function buildFoldingTable(m, cf)
	part(m, "Top", Vector3.new(6, 0.15, 2.5), cf * CFrame.new(0, 2.45, 0), Color3.fromRGB(225, 222, 212), M.Plastic)
	for _, x in ipairs({ -2.6, 2.6 }) do
		deco(m, "LegA", Vector3.new(0.12, 2.4, 0.12), cf * CFrame.new(x, 1.2, -0.9), STEEL, M.Metal)
		deco(m, "LegB", Vector3.new(0.12, 2.4, 0.12), cf * CFrame.new(x, 1.2, 0.9), STEEL, M.Metal)
		deco(m, "Brace", Vector3.new(0.1, 0.1, 1.8), cf * CFrame.new(x, 0.4, 0), STEEL, M.Metal)
	end
end

local function chairAt(m, cf)
	local seatColor = Color3.fromRGB(60, 62, 66)
	part(m, "Seat", Vector3.new(1.5, 0.15, 1.5), cf * CFrame.new(0, 1.5, 0), seatColor, M.Plastic)
	deco(m, "Back", Vector3.new(1.5, 1.4, 0.15), cf * CFrame.new(0, 2.35, 0.7), seatColor, M.Plastic)
	for _, x in ipairs({ -0.65, 0.65 }) do
		for _, z in ipairs({ -0.65, 0.65 }) do
			deco(m, "Leg", Vector3.new(0.1, 1.5, 0.1), cf * CFrame.new(x, 0.75, z), STEEL, M.Metal)
		end
	end
end

local function buildChairStack(m, cf)
	part(m, "Dolly", Vector3.new(1.9, 0.3, 1.9), cf * CFrame.new(0, 0.25, 0), DARKSTEEL, M.Metal)
	for i = 0, 7 do
		local y = 0.4 + i * 0.42
		part(m, "Seat", Vector3.new(1.5, 0.15, 1.5), cf * CFrame.new(0, y + 1.1, 0), Color3.fromRGB(60, 62, 66), M.Plastic, if i == 0 then nil else NC)
		deco(m, "Back", Vector3.new(1.5, 1.4, 0.15), cf * CFrame.new(0, y + 1.95, 0.7 + i * 0.02), Color3.fromRGB(60, 62, 66), M.Plastic)
	end
	for _, x in ipairs({ -0.65, 0.65 }) do
		deco(m, "Legs", Vector3.new(0.1, 1.2, 1.4), cf * CFrame.new(x, 0.95, 0), STEEL, M.Metal)
	end
end

local function buildWhiteboard(m, cf, w, text)
	part(m, "Board", Vector3.new(w, 4, 0.15), cf * CFrame.new(0, 5, 0.05), Color3.fromRGB(245, 245, 242), M.SmoothPlastic, NC)
	deco(m, "Frame", Vector3.new(w + 0.3, 4.3, 0.1), cf * CFrame.new(0, 5, 0.15), STEEL, M.Metal)
	deco(m, "Tray", Vector3.new(w * 0.6, 0.12, 0.4), cf * CFrame.new(0, 2.95, -0.15), STEEL, M.Metal)
	for i, c in ipairs({ Color3.fromRGB(20, 20, 20), Color3.fromRGB(200, 30, 30), Color3.fromRGB(0, 82, 57) }) do
		cyl(m, "Marker", 0.5, 0.1, cf * CFrame.new(-1 + i * 0.6, 3.07, -0.15), c, M.Plastic)
	end
	local surf = deco(m, "Writing", Vector3.new(w - 0.4, 3.6, 0.02), cf * CFrame.new(0, 5, -0.04), WHITE, M.SmoothPlastic, { Transparency = 1 })
	local t = label(surf, Enum.NormalId.Front, text, Color3.fromRGB(25, 30, 60), nil, Enum.Font.PermanentMarker, 30)
	t.TextXAlignment = Enum.TextXAlignment.Left
	t.TextYAlignment = Enum.TextYAlignment.Top
end

local function buildBanner(m, cf, title, sub)
	cyl(m, "Rod", 6.6, 0.15, cf * CFrame.new(0, 8.6, -0.1), STEEL, M.Metal)
	local p = part(m, "Banner", Vector3.new(6, 3.8, 0.08), cf * CFrame.new(0, 6.6, 0), GREEN, M.Fabric, NC)
	local g = Instance.new("SurfaceGui")
	g.Face = Enum.NormalId.Front
	g.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	g.PixelsPerStud = 40
	g.LightInfluence = 1
	g.Parent = p
	for i, row in ipairs({ { title, 0.08, 0.5, Enum.Font.GothamBlack, GOLD }, { sub, 0.62, 0.28, Enum.Font.GothamBold, WHITE } }) do
		local t = Instance.new("TextLabel")
		t.BackgroundTransparency = 1
		t.Position = UDim2.fromScale(0.05, row[2])
		t.Size = UDim2.fromScale(0.9, row[3])
		t.Text = row[1]
		t.Font = row[4]
		t.TextColor3 = row[5]
		t.TextScaled = true
		t.Parent = g
	end
	deco(m, "Fringe", Vector3.new(6, 0.25, 0.1), cf * CFrame.new(0, 4.6, 0), GOLD, M.Fabric)
end

local function buildPodium(m, cf)
	part(m, "Body", Vector3.new(2, 3.4, 1.5), cf * CFrame.new(0, 1.7, 0), Color3.fromRGB(90, 62, 40), M.Wood)
	deco(m, "Top", Vector3.new(2.2, 0.15, 1.8), cf * CFrame.new(0, 3.5, -0.1) * CFrame.Angles(math.rad(-12), 0, 0), Color3.fromRGB(110, 78, 50), M.Wood)
	local seal = deco(m, "Seal", Vector3.new(1.2, 1.2, 0.05), cf * CFrame.new(0, 2.2, -0.78), GREEN, M.SmoothPlastic)
	label(seal, Enum.NormalId.Front, "GMU", GOLD)
end

local function buildTrainingTable(m, cf, clipboard)
	part(m, "Base", Vector3.new(2.2, 2.0, 5.8), cf * CFrame.new(0, 1.0, 0), Color3.fromRGB(205, 190, 160), M.Wood)
	part(m, "Pad", Vector3.new(2.5, 0.5, 6.3), cf * CFrame.new(0, 2.25, 0), GREEN, M.Fabric, NC)
	deco(m, "Paper", Vector3.new(1.6, 0.04, 6.2), cf * CFrame.new(0, 2.52, 0), WHITE, M.SmoothPlastic)
	cyl(m, "Bolster", 2.1, 0.7, cf * CFrame.new(0, 2.8, 2.6), Color3.fromRGB(0, 60, 42), M.Fabric)
	if clipboard then
		deco(m, "Clipboard", Vector3.new(0.9, 0.06, 1.2), cf * CFrame.new(0.3, 2.56, -1.5) * CFrame.Angles(0, math.rad(20), 0), Color3.fromRGB(150, 110, 70), M.Wood)
		local sheet = deco(m, "Sheet", Vector3.new(0.8, 0.02, 1.0), cf * CFrame.new(0.3, 2.6, -1.5) * CFrame.Angles(0, math.rad(20), 0), WHITE, M.SmoothPlastic)
		local t = label(sheet, Enum.NormalId.Top, "TREATMENT LOG\n11:41 PM  ankle - VB\n11:52 PM  shoulder - WR\n11:58 PM  J. ...\n\n(no check-out)", BLACK, nil, Enum.Font.IndieFlower, 60)
		t.TextXAlignment = Enum.TextXAlignment.Left
	end
end

local function buildIceMachine(m, cf)
	part(m, "Bin", Vector3.new(3, 3.4, 2.6), cf * CFrame.new(0, 1.7, 0), STEEL, M.Metal)
	part(m, "Head", Vector3.new(3, 2.4, 2.4), cf * CFrame.new(0, 4.6, 0.1), Color3.fromRGB(190, 194, 198), M.Metal)
	deco(m, "BinFlap", Vector3.new(2.4, 1.2, 0.08), cf * CFrame.new(0, 2.6, -1.32), DARKSTEEL, M.Metal)
	deco(m, "Vent", Vector3.new(2.2, 0.8, 0.06), cf * CFrame.new(0, 4.2, -1.12), Color3.fromRGB(60, 60, 60), M.Metal)
	local tag = deco(m, "Plate", Vector3.new(1.6, 0.4, 0.05), cf * CFrame.new(0, 5.4, -1.12), BLACK, M.SmoothPlastic)
	label(tag, Enum.NormalId.Front, "ICE ONLY", WHITE, nil, Enum.Font.GothamBold)
	-- status LED still glowing on its own circuit
	deco(m, "StatusLED", Vector3.new(0.14, 0.14, 0.06), cf * CFrame.new(1.1, 5.4, -1.14), Color3.fromRGB(255, 40, 40), M.SmoothPlastic)
	-- ice scoop + a small puddle
	deco(m, "Scoop", Vector3.new(0.4, 0.3, 0.9), cf * CFrame.new(-1.1, 3.55, -0.6), WHITE, M.Plastic)
	deco(m, "Melt", Vector3.new(2.2, 0.02, 1.4), cf * CFrame.new(0.2, 0.02, -2.0), Color3.fromRGB(140, 180, 200), M.Glass, { Transparency = 0.55, Reflectance = 0.3 })
end

local function buildTapingStation(m, cf)
	part(m, "Counter", Vector3.new(7, 3, 2), cf * CFrame.new(0, 1.5, 0), Color3.fromRGB(205, 190, 160), M.Wood)
	part(m, "Top", Vector3.new(7.2, 0.15, 2.2), cf * CFrame.new(0, 3.07, 0), Color3.fromRGB(60, 62, 66), M.SmoothPlastic, NC)
	for i = 1, 8 do
		cyl(m, "Tape", 0.28, 0.42, cf * CFrame.new(-2.9 + i * 0.32, 3.3, 0.4) * UPRIGHT, WHITE, M.Fabric)
	end
	for i = 1, 3 do
		cyl(m, "Spray", 0.8, 0.3, cf * CFrame.new(1.0 + i * 0.45, 3.55, 0.5) * UPRIGHT, Color3.fromRGB(40, 90, 200), M.Plastic)
	end
	deco(m, "Scissors", Vector3.new(0.6, 0.04, 0.2), cf * CFrame.new(0.2, 3.17, -0.4) * CFrame.Angles(0, math.rad(35), 0), STEEL, M.Metal)
	deco(m, "WallShelf", Vector3.new(7, 0.15, 1), cf * CFrame.new(0, 5.4, 0.5), Color3.fromRGB(205, 190, 160), M.Wood)
	for i = 1, 6 do
		cyl(m, "Jar", 0.7, 0.5, cf * CFrame.new(-3 + i * 0.85, 5.83, 0.5) * UPRIGHT, Color3.fromRGB(230, 230, 230), M.Glass)
	end
	local s = deco(m, "Label", Vector3.new(3, 0.5, 0.05), cf * CFrame.new(0, 2.4, -1.03), GREEN, M.SmoothPlastic)
	label(s, Enum.NormalId.Front, "TAPING STATION", GOLD)
end

local function buildColdTub(m, cf)
	local w, d, h = 4.5, 3.2, 3
	part(m, "Bottom", Vector3.new(w, 0.2, d), cf * CFrame.new(0, 0.1, 0), STEEL, M.Metal)
	part(m, "WallF", Vector3.new(w, h, 0.2), cf * CFrame.new(0, h / 2, -d / 2 + 0.1), STEEL, M.Metal)
	part(m, "WallB", Vector3.new(w, h, 0.2), cf * CFrame.new(0, h / 2, d / 2 - 0.1), STEEL, M.Metal)
	part(m, "WallL", Vector3.new(0.2, h, d), cf * CFrame.new(-w / 2 + 0.1, h / 2, 0), STEEL, M.Metal)
	part(m, "WallR", Vector3.new(0.2, h, d), cf * CFrame.new(w / 2 - 0.1, h / 2, 0), STEEL, M.Metal)
	deco(m, "Water", Vector3.new(w - 0.4, 0.1, d - 0.4), cf * CFrame.new(0, h - 0.5, 0), Color3.fromRGB(110, 160, 190), M.Glass, { Transparency = 0.35, Reflectance = 0.2 })
	deco(m, "Rail", Vector3.new(w, 0.15, 0.15), cf * CFrame.new(0, h + 0.1, -d / 2 + 0.1), DARKSTEEL, M.Metal)
	local s = deco(m, "Gauge", Vector3.new(1.4, 0.5, 0.05), cf * CFrame.new(-1.2, h - 0.6, -d / 2 - 0.02), BLACK, M.SmoothPlastic)
	label(s, Enum.NormalId.Front, "COLD TUB 50°F", Color3.fromRGB(140, 220, 255), nil, Enum.Font.Code)
	deco(m, "Puddle", Vector3.new(2.5, 0.02, 1.6), cf * CFrame.new(0.6, 0.02, -d / 2 - 1), Color3.fromRGB(140, 180, 200), M.Glass, { Transparency = 0.5, Reflectance = 0.3 })
	deco(m, "Towel", Vector3.new(0.9, 0.9, 0.05), cf * CFrame.new(1.4, h - 0.4, -d / 2 - 0.04), WHITE, M.Fabric)
end

local function buildCrutches(m, cf)
	for _, x in ipairs({ -0.2, 0.2 }) do
		deco(m, "Crutch", Vector3.new(0.15, 4.4, 0.15), cf * CFrame.new(x, 2.2, 0) * CFrame.Angles(math.rad(8), 0, 0), STEEL, M.Metal)
		deco(m, "Pad", Vector3.new(0.3, 0.2, 0.7), cf * CFrame.new(x, 4.35, 0.3), BLACK, M.Fabric)
	end
end

local function buildBackboard(m, cf)
	part(m, "Board", Vector3.new(1.6, 6, 0.3), cf * CFrame.new(0, 3.6, 0) * CFrame.Angles(math.rad(-6), 0, 0), Color3.fromRGB(240, 140, 20), M.Plastic, NC)
	for i = 1, 3 do
		deco(m, "Strap", Vector3.new(1.7, 0.2, 0.34), cf * CFrame.new(0, 1.8 + i * 1.3, -0.05) * CFrame.Angles(math.rad(-6), 0, 0), BLACK, M.Fabric)
	end
	deco(m, "Bracket", Vector3.new(1.8, 0.3, 0.4), cf * CFrame.new(0, 0.75, 0.1), DARKSTEEL, M.Metal)
end

local function buildFoamRack(m, cf)
	part(m, "Rack", Vector3.new(3, 0.15, 1.1), cf * CFrame.new(0, 0.6, 0), DARKSTEEL, M.Metal)
	for _, x in ipairs({ -1.4, 1.4 }) do
		deco(m, "Side", Vector3.new(0.12, 2.6, 1.1), cf * CFrame.new(x, 1.3, 0), DARKSTEEL, M.Metal)
	end
	local cs = { Color3.fromRGB(0, 82, 57), Color3.fromRGB(255, 199, 51), BLACK, Color3.fromRGB(40, 110, 200) }
	for i = 1, 4 do
		cyl(m, "Roller", 1.0, 0.5, cf * CFrame.new(-1.15 + (i - 1) * 0.75, 1.2, 0) * UPRIGHT, cs[i], M.Plastic)
	end
	for i = 1, 3 do
		cyl(m, "Roller", 2.6, 0.45, cf * CFrame.new(0, 1.9 + i * 0.01, -0.3 + i * 0.25), cs[i], M.Plastic)
	end
end

------------------------------------------------------------------ front desk pieces
local function meshWall(m, cf, w, h, name)
	-- chain-link look: frame + thin bars, plus one invisible collider
	part(m, name .. "Collider", Vector3.new(w, h, 0.25), cf * CFrame.new(0, h / 2, 0), STEEL, M.Metal, { Transparency = 1 })
	local tube = DARKSTEEL
	deco(m, name .. "Top", Vector3.new(w, 0.15, 0.15), cf * CFrame.new(0, h, 0), tube, M.Metal)
	deco(m, name .. "Bottom", Vector3.new(w, 0.15, 0.15), cf * CFrame.new(0, 0.1, 0), tube, M.Metal)
	deco(m, name .. "PostA", Vector3.new(0.18, h, 0.18), cf * CFrame.new(-w / 2, h / 2, 0), tube, M.Metal)
	deco(m, name .. "PostB", Vector3.new(0.18, h, 0.18), cf * CFrame.new(w / 2, h / 2, 0), tube, M.Metal)
	local step = 0.7
	local x = -w / 2 + step
	while x < w / 2 - 0.1 do
		deco(m, name .. "Wire", Vector3.new(0.05, h, 0.05), cf * CFrame.new(x, h / 2, 0), STEEL, M.Metal)
		x += step
	end
	local y = step
	while y < h - 0.1 do
		deco(m, name .. "Wire", Vector3.new(w, 0.05, 0.05), cf * CFrame.new(0, y, 0), STEEL, M.Metal)
		y += step
	end
end

local function buildBallRack(m, cf)
	part(m, "Frame", Vector3.new(4, 0.15, 1.5), cf * CFrame.new(0, 0.4, 0), DARKSTEEL, M.Metal)
	deco(m, "Tier", Vector3.new(4, 0.15, 1.5), cf * CFrame.new(0, 1.7, 0), DARKSTEEL, M.Metal)
	for _, x in ipairs({ -1.9, 1.9 }) do
		deco(m, "Side", Vector3.new(0.12, 3.2, 1.5), cf * CFrame.new(x, 1.6, 0), DARKSTEEL, M.Metal)
	end
	local orange, vb1, vb2 = Color3.fromRGB(210, 95, 30), Color3.fromRGB(240, 240, 235), GOLD
	for i = 1, 4 do
		ball(m, "Basketball", 0.95, cf * CFrame.new(-1.45 + (i - 1) * 0.95, 0.95, 0), orange, M.Plastic)
	end
	for i = 1, 4 do
		ball(m, "Volleyball", 0.85, cf * CFrame.new(-1.45 + (i - 1) * 0.95, 2.2, 0), (i % 2 == 0) and vb2 or vb1, M.Plastic)
	end
	ball(m, "Volleyball", 0.85, cf * CFrame.new(0.4, 0.43, -1.4), vb1, M.Plastic) -- one rolled out
end

local function buildRacquetShelf(m, cf)
	local wood = Color3.fromRGB(150, 110, 70)
	for i, y in ipairs({ 0.2, 1.7, 3.2, 4.7 }) do
		part(m, "Shelf" .. i, Vector3.new(4.6, 0.12, 1.3), cf * CFrame.new(0, y, 0), wood, M.Wood, if i == 1 then nil else NC)
	end
	for _, x in ipairs({ -2.25, 2.25 }) do
		deco(m, "Side", Vector3.new(0.12, 4.8, 1.3), cf * CFrame.new(x, 2.4, 0), wood, M.Wood)
	end
	local heads = { Color3.fromRGB(30, 30, 30), Color3.fromRGB(200, 30, 30), Color3.fromRGB(30, 90, 200), GREEN }
	for row = 1, 3 do
		for i = 1, 4 do
			local base = cf * CFrame.new(-1.6 + (i - 1) * 1.05, 0.29 + (row - 1) * 1.5, 0)
			-- racquet lying flat: round head + handle
			deco(m, "Head", Vector3.new(0.08, 0.85, 0.85), base * CFrame.new(0, 0, -0.15) * CFrame.Angles(0, 0, math.rad(90)), heads[(i + row) % 4 + 1], M.Plastic, { Shape = Enum.PartType.Cylinder })
			deco(m, "Handle", Vector3.new(0.12, 0.08, 0.6), base * CFrame.new(0, 0, 0.45), BLACK, M.Fabric)
		end
	end
end

local function buildCage(ctx, m, cf)
	local w, d, h = 7, 7, 8
	-- local: front = -Z (gate side), back = +Z
	meshWall(m, cf * CFrame.new(0, 0, d / 2), w, h, "Back")
	meshWall(m, cf * CFrame.new(-w / 2, 0, 0) * CFrame.Angles(0, math.rad(90), 0), d, h, "Left")
	meshWall(m, cf * CFrame.new(w / 2, 0, 0) * CFrame.Angles(0, math.rad(90), 0), d, h, "Right")
	-- front: fixed panel with a checkout window + a sliding gate
	local gateW = 3.4
	local fixedW = w - gateW
	local fixedCF = cf * CFrame.new(-w / 2 + fixedW / 2, 0, -d / 2)
	meshWall(m, fixedCF, fixedW, h, "Front")
	part(m, "Ledge", Vector3.new(fixedW, 0.15, 1.1), fixedCF * CFrame.new(0, 3.3, -0.4), Color3.fromRGB(150, 110, 70), M.Wood, NC)
	local roof = deco(m, "Roof", Vector3.new(w, 0.1, d), cf * CFrame.new(0, h, 0), STEEL, M.Metal, { Transparency = 0.6 })
	roof.Name = "RoofMesh"
	-- gate
	local gm = Instance.new("Model")
	gm.Name = "CageGate"
	gm.Parent = m
	local gateCF = cf * CFrame.new(w / 2 - gateW / 2, h / 2 - 0.25, -d / 2)
	local panel = part(gm, "Panel", Vector3.new(gateW - 0.1, h - 0.6, 0.2), gateCF, STEEL, M.Metal, { Transparency = 1 })
	local bars = {}
	for i = 1, 5 do
		table.insert(bars, deco(gm, "Bar", Vector3.new(0.06, h - 0.6, 0.06), gateCF * CFrame.new(-gateW / 2 + i * (gateW / 6), 0, 0), STEEL, M.Metal))
	end
	for i = -4, 4 do
		table.insert(bars, deco(gm, "Rung", Vector3.new(gateW - 0.1, 0.06, 0.06), gateCF * CFrame.new(0, i * 0.8, 0), STEEL, M.Metal))
	end
	table.insert(bars, deco(gm, "GateFrame", Vector3.new(gateW - 0.1, 0.15, 0.15), gateCF * CFrame.new(0, (h - 0.6) / 2, 0), DARKSTEEL, M.Metal))
	table.insert(bars, deco(gm, "Latch", Vector3.new(0.2, 0.5, 0.3), gateCF * CFrame.new(-gateW / 2 + 0.25, 0, -0.1), Color3.fromRGB(200, 170, 40), M.Metal))
	for _, b2 in ipairs(bars) do
		local wc = Instance.new("WeldConstraint")
		wc.Part0, wc.Part1 = panel, b2
		wc.Parent = b2
		b2.Anchored = false
	end
	local look = cf - cf.Position
	makeSlider(gm, "Gate", "Equipment Cage", panel, gateCF, (look * Vector3.new(-1, 0, 0)) * (gateW - 0.3), (look * Vector3.new(0, 0, 1)) * 0.35)
	-- inside
	local rackCF = cf * CFrame.new(-0.9, 0, d / 2 - 1.0)
	buildBallRack(m, rackCF)
	local shelfCF = cf * CFrame.new(-w / 2 + 0.8, 0, -0.2) * CFrame.Angles(0, math.rad(-90), 0)
	buildRacquetShelf(m, shelfCF)
	-- sign on the cage front
	local sp = (cf * CFrame.new(0, h + 0.9, -d / 2 - 0.15)).Position
	sign(m, "CheckoutSign", CFrame.lookAt(sp, sp + (look * Vector3.new(0, 0, -1))), w, 1.4, "EQUIPMENT CHECKOUT")
	local hours = deco(m, "Hours", Vector3.new(1.8, 1.2, 0.05), fixedCF * CFrame.new(0, 5.2, -0.2), WHITE, M.SmoothPlastic)
	local t = label(hours, Enum.NormalId.Front, "CHECKOUT\nSwipe Mason ID\nReturn by 11:45 PM\n\nCLOSED", BLACK, nil, Enum.Font.GothamBold, 60)
	t.TextColor3 = Color3.fromRGB(20, 20, 20)
end

local function buildTrophyCase(m, cf)
	local w, d = 8, 2.2
	local wood = Color3.fromRGB(70, 45, 28)
	part(m, "Cabinet", Vector3.new(w, 2.6, d), cf * CFrame.new(0, 1.3, 0), wood, M.Wood)
	part(m, "Cap", Vector3.new(w + 0.2, 0.3, d + 0.2), cf * CFrame.new(0, 7.15, 0), wood, M.Wood, NC)
	local back = part(m, "Backing", Vector3.new(w, 4.4, 0.12), cf * CFrame.new(0, 4.8, d / 2 - 0.08), GREEN, M.Fabric, NC)
	local bt = label(back, Enum.NormalId.Front, "MASON VOLLEYBALL  •  MASON WRESTLING", GOLD)
	bt.Size = UDim2.fromScale(1, 0.12)
	part(m, "GlassFront", Vector3.new(w, 4.4, 0.08), cf * CFrame.new(0, 4.8, -d / 2 + 0.05), Color3.fromRGB(200, 220, 230), M.Glass, { Transparency = 0.75 })
	for _, x in ipairs({ -w / 2 + 0.05, w / 2 - 0.05 }) do
		deco(m, "GlassSide", Vector3.new(0.08, 4.4, d), cf * CFrame.new(x, 4.8, 0), Color3.fromRGB(200, 220, 230), M.Glass, { Transparency = 0.75 })
	end
	deco(m, "GlassShelf", Vector3.new(w - 0.2, 0.08, d - 0.3), cf * CFrame.new(0, 4.9, 0), Color3.fromRGB(200, 220, 230), M.Glass, { Transparency = 0.6 })
	local gold = Color3.fromRGB(212, 175, 55)
	local function trophy(x, y, z, s)
		deco(m, "TrophyBase", Vector3.new(0.6 * s, 0.35 * s, 0.6 * s), cf * CFrame.new(x, y + 0.18 * s, z), BLACK, M.Marble)
		cyl(m, "TrophyStem", 0.6 * s, 0.12 * s, cf * CFrame.new(x, y + 0.65 * s, z) * UPRIGHT, gold, M.Metal)
		cyl(m, "TrophyCup", 0.55 * s, 0.5 * s, cf * CFrame.new(x, y + 1.2 * s, z) * UPRIGHT, gold, M.Metal)
	end
	for i, s in ipairs({ 1.4, 1.0, 1.8, 1.0, 1.3 }) do
		trophy(-3.2 + (i - 1) * 1.6, 2.6, 0.1, s)
	end
	for i, s in ipairs({ 1.0, 0.8, 1.2 }) do
		trophy(-2.6 + (i - 1) * 1.6, 4.94, 0.2, s)
	end
	-- volleyball + wrestling headgear on the top shelf
	ball(m, "SignedVolleyball", 0.8, cf * CFrame.new(2.4, 5.35, 0), Color3.fromRGB(240, 240, 235), M.Plastic)
	deco(m, "Headgear", Vector3.new(0.9, 0.7, 0.7), cf * CFrame.new(3.3, 5.3, 0.1), GREEN, M.Fabric)
	local plaques = { "MEN'S VOLLEYBALL", "WOMEN'S VOLLEYBALL", "WRESTLING" }
	for i, txt in ipairs(plaques) do
		local p = deco(m, "Plaque", Vector3.new(2.2, 0.55, 0.06), cf * CFrame.new(-2.6 + (i - 1) * 2.6, 1.9, -d / 2 - 0.04), gold, M.Metal)
		label(p, Enum.NormalId.Front, txt, BLACK, nil, Enum.Font.GothamBold)
	end
	-- the photo nobody remembers putting in there
	local frame = deco(m, "PhotoFrame", Vector3.new(1.3, 1.6, 0.08), cf * CFrame.new(-3.2, 6.1, 0.85) * CFrame.Angles(math.rad(-8), 0, 0), BLACK, M.Wood)
	local photo = deco(m, "Photo", Vector3.new(1.1, 1.4, 0.02), frame.CFrame * CFrame.new(0, 0, -0.05), Color3.fromRGB(30, 30, 30), M.SmoothPlastic)
	local t = label(photo, Enum.NormalId.Front, "EMPLOYEE\nOF THE\nMONTH\n\nJAY", Color3.fromRGB(190, 180, 150), Color3.fromRGB(35, 32, 30), Enum.Font.Antique, 80)
	t.TextTransparency = 0.15
	-- case light (follows the room lights, so it is off in horror mode)
	local lp = deco(m, "CaseLight", Vector3.new(w - 0.6, 0.1, 0.3), cf * CFrame.new(0, 6.95, 0), Color3.fromRGB(150, 150, 145), M.SmoothPlastic)
	local l = Instance.new("SurfaceLight")
	l.Face = Enum.NormalId.Bottom
	l.Range = 6
	l.Brightness = 1.5
	l.Color = Color3.fromRGB(255, 235, 200)
	l.Enabled = false -- pb2: pitch black, never lit before refreshLights
	l.Parent = lp
	table.insert(lights, { part = lp, light = l })
end

local aedLeds = {}
local function buildAED(m, cf)
	part(m, "Cabinet", Vector3.new(1.8, 2.3, 0.6), cf * CFrame.new(0, 1.15 + 3.2, 0), WHITE, M.SmoothPlastic, NC)
	deco(m, "GlassFront", Vector3.new(1.5, 1.6, 0.05), cf * CFrame.new(0, 4.25, -0.32), Color3.fromRGB(200, 220, 230), M.Glass, { Transparency = 0.55 })
	deco(m, "Unit", Vector3.new(1.1, 1.2, 0.35), cf * CFrame.new(0, 4.2, -0.05), Color3.fromRGB(240, 200, 30), M.Plastic)
	local hdr = deco(m, "Header", Vector3.new(1.6, 0.45, 0.05), cf * CFrame.new(0, 5.2, -0.32), Color3.fromRGB(0, 140, 70), M.SmoothPlastic)
	label(hdr, Enum.NormalId.Front, "♥ AED", WHITE)
	local led = deco(m, "StatusLED", Vector3.new(0.12, 0.12, 0.05), cf * CFrame.new(0.6, 3.55, -0.33), Color3.fromRGB(40, 255, 90), M.SmoothPlastic)
	table.insert(aedLeds, led)
	-- projecting flag sign so it can be seen down the wall
	local fp = (cf * CFrame.new(0, 6.3, -0.7)).Position
	local flag = deco(m, "FlagSign", Vector3.new(0.1, 0.8, 1.2), CFrame.lookAt(fp, fp + cf.LookVector), Color3.fromRGB(0, 140, 70), M.SmoothPlastic)
	label(flag, Enum.NormalId.Right, "AED", WHITE)
	label(flag, Enum.NormalId.Left, "AED", WHITE)
end

------------------------------------------------------------------ room layouts
local V3 = Vector3.new
local UP_Z, DOWN_Z = V3(0, 0, 1), V3(0, 0, -1)

local function layoutFunctional(ctx)
	local b = ctx.b
	-- turf sled lane along the west (maxX) wall
	local tx0, tx1 = b.maxX - 9.5, b.maxX - 1.2
	local tz0, tz1 = b.minZ + 2.5, b.maxZ - 2.5
	local tcx, tcz = (tx0 + tx1) / 2, (tz0 + tz1) / 2
	deco(ctx.shell, "Turf", V3(tx1 - tx0, 0.08, tz1 - tz0), CFrame.new(tcx, FLOOR_Y + 0.04, tcz), Color3.fromRGB(46, 120, 52), M.Grass)
	local z = tz0 + 5
	while z < tz1 - 1 do
		deco(ctx.shell, "YardLine", V3(tx1 - tx0, 0.02, 0.2), CFrame.new(tcx, FLOOR_Y + 0.09, z), WHITE, M.SmoothPlastic)
		z += 5
	end
	local logo = deco(ctx.shell, "TurfLogo", V3(tx1 - tx0 - 1, 0.02, 3), CFrame.new(tcx, FLOOR_Y + 0.1, tcz), WHITE, M.SmoothPlastic, { Transparency = 1 })
	label(logo, Enum.NormalId.Top, "MASON", GOLD)
	-- faded racquetball court lines left from before the conversion
	for _, zz in ipairs({ b.maxZ - 20, b.maxZ - 25 }) do
		deco(ctx.shell, "OldCourtLine", V3(tx0 - b.minX - 1, 0.04, 0.25), CFrame.new((b.minX + tx0) / 2, FLOOR_Y + 0.02, zz), Color3.fromRGB(170, 40, 40), M.SmoothPlastic, { Transparency = 0.55 })
	end
	ball(ctx.shell, "LostRacquetball", 0.3, CFrame.new(b.minX + 9, FLOOR_Y + 0.15, b.maxZ - 22), Color3.fromRGB(30, 70, 200), M.Plastic)

	place(ctx, "Sled", V3(3, 3.5, 3.2), 0, { floorCF(tcx, tz0 + 4, UP_Z), floorCF(tcx, tz0 + 8, UP_Z) }, buildSled)
	place(ctx, "Sled", V3(3, 3.5, 3.2), 0, { floorCF(tcx, tz1 - 5, DOWN_Z), floorCF(tcx, tz1 - 9, DOWN_Z) }, buildSled)

	local s0, s1 = b.minX + 2, tx0 - 1
	local mw = math.min(24, math.floor((s1 - s0) / 4) * 4)
	if not place(ctx, "WallMirrors", V3(mw, 6.4, 0.4), 1.3, { wallCF(ctx, "maxZ", (s0 + s1) / 2, 0.4, 0.05) }, function(m, cf)
		buildMirrors(m, cf, mw)
	end) then
		place(ctx, "WallMirrors", V3(12, 6.4, 0.4), 1.3, { wallCF(ctx, "maxZ", s0 + 7, 0.4, 0.05), wallCF(ctx, "maxZ", s1 - 7, 0.4, 0.05) }, function(m, cf)
			buildMirrors(m, cf, 12)
		end)
	end
	place(ctx, "KettlebellRack", V3(7.2, 2.6, 4), 0, { wallCF(ctx, "minZ", b.minX + 14, 4, 0.2), wallCF(ctx, "minZ", b.minX + 22, 4, 0.2), wallCF(ctx, "minZ", b.minX + 28, 4, 0.2) }, buildKettlebellRack)
	place(ctx, "PlyoBoxes", V3(6, 3.4, 2.8), 0, { wallCF(ctx, "minZ", b.minX + 23, 2.8, 0.3), wallCF(ctx, "minZ", b.minX + 30, 2.8, 0.3), wallCF(ctx, "minZ", b.minX + 10, 2.8, 0.3) }, buildPlyo)
	place(ctx, "BattleRopes", V3(4, 1.6, 16), 0, { wallCF(ctx, "minZ", b.minX + 5, 16, 0.1), wallCF(ctx, "minZ", b.minX + 7, 16, 0.1) }, buildBattleRopes)
	place(ctx, "PlyoBoxes", V3(6, 3.4, 2.8), 0, { wallCF(ctx, "maxZ", b.minX + 6, 2.8, 0.6), floorCF((b.minX + tx0) / 2, b.maxZ - 12, DOWN_Z) }, buildPlyo)
	roomSigns(ctx, "maxX", tcz)
	lightGrid(ctx, b, 3, 4)
end

local function layoutMultiUse(ctx)
	local b = ctx.b
	local cx, cz = (b.minX + b.maxX) / 2, (b.minZ + b.maxZ) / 2
	local tables = 0
	for _, row in ipairs({ { cx - 4.5, cz - 2.5 }, { cx + 4.5, cz - 2.5 }, { cx - 4.5, cz + 3.5 }, { cx + 4.5, cz + 3.5 } }) do
		local x, zz = row[1], row[2]
		if place(ctx, "FoldingTable", V3(6, 2.6, 2.5), 0, { floorCF(x, zz), floorCF(x, zz + 1), floorCF(x, zz - 1) }, buildFoldingTable) then
			tables += 1
			if tables <= 2 then
				for _, dx in ipairs({ -1.5, 1.5 }) do
					place(ctx, "Chair", V3(1.6, 3.1, 1.6), 0, { floorCF(x + dx, zz + 2.1) }, chairAt)
				end
			end
		end
	end
	place(ctx, "TippedChair", V3(1.7, 1.7, 3.2), 0, { floorCF(cx + 7, cz - 7), floorCF(cx - 8, cz - 7), floorCF(cx, cz - 7.5) }, function(m, cf)
		chairAt(m, cf * CFrame.new(0, 0.8, -1.5) * CFrame.Angles(math.rad(90), 0, 0))
	end)
	for _ = 1, 2 do
		place(ctx, "ChairStack", V3(2, 4.7, 2), 0, { wallCF(ctx, "minX", cz - 5, 2, 0.3), wallCF(ctx, "minX", cz - 2, 2, 0.3), wallCF(ctx, "minX", cz + 2, 2, 0.3), wallCF(ctx, "minX", cz + 5, 2, 0.3) }, buildChairStack)
	end
	local board = "CLUB SPORTS COUNCIL - TONIGHT\n  Men's Volleyball ........ 6:00\n  Wrestling Club ............ 7:30\n  Ultimate ............ CANCELLED\n\nRAC closes 12:00. DO NOT stay after close.\n                      he still walks the halls"
	place(ctx, "Whiteboard", V3(8.4, 4.6, 0.5), 2.8, { wallCF(ctx, "maxZ", cx, 0.5, 0.05), wallCF(ctx, "maxZ", cx + 4, 0.5, 0.05), wallCF(ctx, "maxZ", cx - 4, 0.5, 0.05) }, function(m, cf)
		buildWhiteboard(m, cf, 8, board)
	end)
	place(ctx, "ClubSportsBanner", V3(6.8, 4.6, 0.4), 4.3, { wallCF(ctx, "maxX", cz, 0.4, 0.05), wallCF(ctx, "maxX", cz + 4, 0.4, 0.05), wallCF(ctx, "maxX", cz - 4, 0.4, 0.05) }, function(m, cf)
		buildBanner(m, cf, "GEORGE MASON CLUB SPORTS", "Mason Recreation  •  Go Patriots")
	end)
	place(ctx, "Podium", V3(2.2, 3.7, 1.9), 0, { wallCF(ctx, "maxZ", cx - 7, 1.9, 1.5), wallCF(ctx, "maxZ", cx + 7, 1.9, 1.5) }, buildPodium)
	roomSigns(ctx, "minX", cz)
	lightGrid(ctx, b, 2, 2)
	-- seamfill Dec 23 2026: dark fillers for Multi-Use sight gaps that open onto the outside plaza/sky.
	-- Each overlaps the neighbouring walls by >= 0.05 and sits 0.05 proud of their faces (no coplanar faces).
	local seamOpt = { CanCollide = true, CastShadow = false }
	local seamCol = Color3.fromRGB(24, 24, 26)
	-- NE corner: gap between the north wall (ends X 154.47) and the east wall (starts X 154.90)
	part(ctx.shell, "MultiUseNECornerFill", Vector3.new(0.57, 14.0, 0.35), CFrame.new(154.685, 6.89, 77.795), seamCol, M.SmoothPlastic, seamOpt)
	-- North side: opening X ~131.24..132.47 between the west glass and the north wall start
	part(ctx.shell, "MultiUseNorthSeamFill", Vector3.new(1.33, 14.0, 1.2), CFrame.new(131.855, 6.89, 78.45), seamCol, M.SmoothPlastic, seamOpt)
	-- SE corner: east wall starts at Z 55.69; south of it only invisible collision, open to the outside east side
	part(ctx.shell, "MultiUseSECornerFill", Vector3.new(1.2, 14.0, 2.4), CFrame.new(155.45, 6.89, 54.55), seamCol, M.SmoothPlastic, seamOpt)
	-- whitebox2 Dec 23 2026: the Multi-Use ceiling (205,203,196) is built to maxZ + T and reached
	-- Z ~80.2, past the exterior facade backing at Z 79.2..79.35, so a cream slab showed outside
	-- the RAC front. Trim only the part past Z 79.2; the south edge and the room inside stay as they were.
	local FACADE_BACK_Z = 79.2
	for _, c in ipairs(ctx.shell:GetChildren()) do
		if c:IsA("BasePart") and c.Name == "Ceiling" then
			local minZ = c.Position.Z - c.Size.Z / 2
			local maxZ = c.Position.Z + c.Size.Z / 2
			if maxZ > FACADE_BACK_Z and minZ < FACADE_BACK_Z then
				local newZ = FACADE_BACK_Z - minZ
				c.Size = Vector3.new(c.Size.X, c.Size.Y, newZ)
				c.CFrame = CFrame.new(c.Position.X, c.Position.Y, minZ + newZ / 2) * c.CFrame.Rotation
				table.insert(ctx.notes, ("ceiling trimmed to Z %.1f (was %.2f)"):format(FACADE_BACK_Z, maxZ))
			end
		end
	end
end

local function layoutAthleticTraining(ctx)
	local b = ctx.b
	for i, dx in ipairs({ 4, 9, 14 }) do
		place(ctx, "TrainingTable", V3(2.7, 2.9, 6.4), 0, { wallCF(ctx, "minZ", b.maxX - dx, 6.4, 0.6), wallCF(ctx, "minZ", b.maxX - dx - 2, 6.4, 0.6) }, function(m, cf)
			buildTrainingTable(m, cf, i == 2)
		end)
	end
	place(ctx, "TapingStation", V3(7.2, 6.2, 2.2), 0, { wallCF(ctx, "maxX", b.minZ + 17, 2.2, 0.1), wallCF(ctx, "maxX", b.minZ + 21, 2.2, 0.1), wallCF(ctx, "maxX", b.minZ + 13, 2.2, 0.1) }, buildTapingStation)
	place(ctx, "IceMachine", V3(3, 6, 2.6), 0, { wallCF(ctx, "maxX", b.minZ + 9, 2.6, 0.2), wallCF(ctx, "maxX", b.maxZ - 4, 2.6, 0.2), wallCF(ctx, "minX", b.maxZ - 3, 2.6, 0.2) }, buildIceMachine)
	place(ctx, "ColdTub", V3(4.6, 3.3, 3.3), 0, { wallCF(ctx, "minZ", b.minX + 6, 3.3, 0.3), wallCF(ctx, "minZ", b.minX + 11, 3.3, 0.3), wallCF(ctx, "minZ", b.minX + 16, 3.3, 0.3) }, buildColdTub)
	place(ctx, "Crutches", V3(1, 4.6, 0.9), 0, { wallCF(ctx, "maxX", b.maxZ - 2, 0.9, 0.2), wallCF(ctx, "maxX", b.minZ + 4, 0.9, 0.2) }, buildCrutches)
	local board = "INJURY REPORT\n VB  #7 ankle - OUT\n VB  #12 knee - limited\n WR  157 shoulder - ice 20 min\n WR  165 concussion protocol\n\nAT staff: drain + lock cold tub after 11 PM\nSomeone keeps leaving it full."
	place(ctx, "Whiteboard", V3(7.4, 4.6, 0.5), 2.8, { wallCF(ctx, "minX", b.minZ + 6, 0.5, 0.05), wallCF(ctx, "minX", b.maxZ - 5, 0.5, 0.05) }, function(m, cf)
		buildWhiteboard(m, cf, 7, board)
	end)
	roomSigns(ctx, "minZ", (b.minX + b.maxX) / 2)
	lightGrid(ctx, b, 3, 2)
	for _, r in ipairs(ctx.def.ExtraFloor or {}) do
		lightGrid(ctx, r, 2, 1)
	end
	-- seamfill Dec 23 2026: 0.2 gap (Z -3.9..-3.7) between TrainingShellWall_West_1 and TrainingShellCorner_NW opens west onto void
	part(ctx.shell, "AthleticTrainingNWSeamFill", Vector3.new(0.35, 8.58, 0.3), CFrame.new(-35.025, 4.29, -3.8), Color3.fromRGB(24, 24, 26), M.SmoothPlastic, { CanCollide = true, CastShadow = false })
end

local function layoutRecoveryHall(ctx)
	local b = ctx.b
	local ceilY = ctx.ceilY or (FLOOR_Y + 12)
	local y = math.min(FLOOR_Y + 8, ceilY - 1.6)
	local p = sidePoint(b, "maxZ", (b.minX + b.maxX) / 2 + 8, -0.14, y)
	sign(ctx.shell, "HallSign", CFrame.lookAt(p, p - OUT.maxZ), 10, 1.8, ctx.def.Title, ctx.def.Subtitle)
	local pe = sidePoint(b, "minX", (b.minZ + b.maxZ) / 2, -0.08, y) -- zfight fix Dec 23 2026: was -0.14; sign + trim now 0.06 proud of the TrainingShellFill partition faces
	sign(ctx.shell, "TrainingRoomSign", CFrame.lookAt(pe, pe - OUT.minX), 7, 1.8, "ATHLETIC TRAINING ROOM", "Volleyball  |  Wrestling")
	-- rbROOMS: X 20 dropped (north-wall opening X 18.40..23.15); gap 0.05 -> 0.45 so the leaning board/straps
	-- (back to Z -2.74 at gap 0.05) stay south of the wall face Z -3.08. X 15 = board X 14.1..15.9 on solid wall X 6.17..18.40.
	place(ctx, "SpineBoard", V3(1.8, 6.6, 0.7), 0, { wallCF(ctx, "maxZ", 15, 0.7, 0.45), wallCF(ctx, "maxZ", 10, 0.7, 0.45), wallCF(ctx, "maxZ", 28, 0.7, 0.45) }, buildBackboard)
	-- rbROOMS: gap 0.05 -> 0.30 so the rack (back Z -2.90 at gap 0.05, inside the wall face Z -3.08) stands clear of the wall.
	place(ctx, "FoamRollerRack", V3(3, 3, 1.2), 0, { wallCF(ctx, "maxZ", 52, 1.2, 0.30), wallCF(ctx, "maxZ", 56, 1.2, 0.30), wallCF(ctx, "maxZ", 46, 1.2, 0.30) }, buildFoamRack)
end

-- If the Props worker's Workspace.RacDetails already built one of these, don't add a second.
local function detailsHas(words)
	if Cfg.SkipIfRacDetailsHas == false then
		return nil
	end
	local f = workspace:FindFirstChild("RacDetails")
	if not f then
		return nil
	end
	for _, d in ipairs(f:GetDescendants()) do
		local n = string.lower(d.Name)
		for _, w in ipairs(words) do
			if string.find(n, w, 1, true) then
				return d
			end
		end
	end
	return nil
end

local function layoutCheckout(ctx)
	-- rbROOMS2 (Gabe via RAC builder): the lobby equipment cage must not exist. It stood in front of the
	-- Spawn_JayHintPoster (X 135.54..137.46, Z 54.13). Nothing is placed here; the empty folder stays.
	table.insert(ctx.notes, "equipment cage removed (rbROOMS2: lobby cage must not exist)")
end

local function layoutTrophy(ctx)
	local b = ctx.b
	local dup = detailsHas({ "trophy" })
	if dup then
		table.insert(ctx.notes, "trophy case skipped: RacDetails already has " .. dup:GetFullName())
	end
	-- trophy1 (Dec 17 2026): Gabe asked to remove the lobby trophy case. Case no longer placed; the AED below still is.
	-- if not dup then place(ctx, "TrophyCase", V3(8.3, 7.4, 2.4), 0, { wallCF(ctx, "maxZ", b.minX + 6, 2.4, 0.2), wallCF(ctx, "maxZ", b.minX + 9, 2.4, 0.2), wallCF(ctx, "maxZ", (b.minX + b.maxX) / 2 - 2, 2.4, 0.2) }, buildTrophyCase) end
	table.insert(ctx.notes, "trophy case removed (Gabe request)")
	if ctx.def.AED ~= false and not detailsHas({ "aed" }) then
		place(ctx, "AEDCabinet", V3(1.9, 3.7, 0.8), 3.0, { wallCF(ctx, "maxX", b.minZ + 10, 0.8, 0.05), wallCF(ctx, "maxX", b.minZ + 6, 0.8, 0.05), wallCF(ctx, "maxX", b.minZ + 14, 0.8, 0.05), wallCF(ctx, "maxZ", b.minX + 1.5, 0.8, 0.05) }, buildAED)
	end
end

------------------------------------------------------------------ build everything
local plan = {
	{ key = "FunctionalTraining", color = Color3.fromRGB(38, 38, 40), mat = M.Slate, layout = layoutFunctional },
	{ key = "MultiUse", color = Color3.fromRGB(196, 186, 160), mat = M.SmoothPlastic, layout = layoutMultiUse },
	{ key = "AthleticTraining", color = Color3.fromRGB(180, 182, 184), mat = M.SmoothPlastic, layout = layoutAthleticTraining },
	{ key = "AthleticRecoveryHall", layout = layoutRecoveryHall },
	{ key = "EquipmentCheckout", layout = layoutCheckout },
	{ key = "LobbyTrophyCase", layout = layoutTrophy },
}

local t0 = os.clock()
for _, step in ipairs(plan) do
	local def = Cfg.Rooms[step.key]
	if def and def.Enabled ~= false then
		local ok, err = pcall(function()
			local ctx = makeRoomCtx(step.key, def)
			buildShell(ctx, step.color or WHITE, step.mat or M.SmoothPlastic)
			step.layout(ctx)
			ctx.folder:SetAttribute("Placed", ctx.placed)
			ctx.folder:SetAttribute("Skipped", table.concat(ctx.skipped, ", "))
			ctx.folder:SetAttribute("Notes", table.concat(ctx.notes, "; "))
			ctx.folder:SetAttribute("Bounds", ("X %.1f..%.1f  Z %.1f..%.1f"):format(ctx.b.minX, ctx.b.maxX, ctx.b.minZ, ctx.b.maxZ))
			log(("%s: %d placed%s%s"):format(step.key, ctx.placed,
				#ctx.skipped > 0 and (" | skipped (spot taken): " .. table.concat(ctx.skipped, ", ")) or "",
				#ctx.notes > 0 and (" | " .. table.concat(ctx.notes, "; ")) or ""))
		end)
		if not ok then
			warn("[RacRooms] " .. step.key .. " failed: " .. tostring(err))
		end
	elseif step.key == "MultiUse" and def and def.Enabled == false then
		-- nomultiuse Dec 23 2026: Multi-Use switched off in RacRoomsConfig; shell, props, signs,
		-- ceiling panels and seam/corner fills are all built inside the check above, so none exist.
		log("MultiUse: removed (not built)")
	end
end

local lightsOn = nil
local function refreshLights()
	local force = root:GetAttribute("ForceLightsOn")
	local want
	if force ~= nil then
		want = force == true
	else
		want = wantLightsOn()
	end
	if want ~= lightsOn then
		lightsOn = want
		setLights(want)
	end
end
refreshLights()
workspace:SetAttribute("RacRoomsReady", true)
log(("built in %.2fs: %d doors/gates, %d light fixtures, lights %s"):format(os.clock() - t0, #doors, #lights, lightsOn and "ON" or "OFF"))

------------------------------------------------------------------ runtime: Jay opens doors, lights follow horror mode, AED blinks
local npcs = {}
local function consider(inst)
	if inst:IsA("Humanoid") then
		local model = inst.Parent
		if model and model:IsA("Model") and not Players:GetPlayerFromCharacter(model) then
			npcs[inst] = model
		end
	end
end
for _, d in ipairs(workspace:GetDescendants()) do
	consider(d)
end
workspace.DescendantAdded:Connect(consider)

task.spawn(function()
	local radius = Cfg.DoorNPCRadius or 10
	local tick = 0
	while root.Parent do
		task.wait(0.25)
		tick += 1
		if Cfg.DoorAutoOpenForNPC and #doors > 0 then
			for h, model in pairs(npcs) do
				if not h.Parent or not model.Parent then
					npcs[h] = nil
				elseif h.Health > 0 and not Players:GetPlayerFromCharacter(model) then
					local hrp = model:FindFirstChild("HumanoidRootPart") or model.PrimaryPart
					if hrp and hrp:IsA("BasePart") then
						for _, d in ipairs(doors) do
							if not d.isOpen() and (hrp.Position - d.center).Magnitude < radius then
								task.spawn(d.setOpen, true)
							end
						end
					end
				end
			end
		end
		if tick % 4 == 0 then
			refreshLights()
		end
		if tick % 6 == 0 then
			for _, led in ipairs(aedLeds) do
				led.Transparency = (led.Transparency < 0.5) and 0.85 or 0
			end
		end
	end
end)
