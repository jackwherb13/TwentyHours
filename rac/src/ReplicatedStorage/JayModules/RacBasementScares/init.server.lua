-- RacBasementScares: sparse horror scare layer for the RAC basement (owned by this module only).
-- Interface: Workspace.RacBasement (built by RacBasement), anchors Workspace.RacBasement.Anchors.Room_* with
-- SizeX/SizeY/SizeZ/FloorY attributes, Ready attribute true when finished. Everything we create lives under
-- Workspace.RacBasementScares. Log tag: RACSCARES|...
-- Rules: pitch black (no Light, no Neon, SurfaceGui LightInfluence = 1 / AlwaysOnTop = false), no "door" in any
-- instance name, no collision in stairs or walkways, never harm/teleport/freeze players, never touch Dan/Jay.
-- BAKED (Dec 17 2026, Gabe: "make it so that all of your changes are actually in the files of the game"): the props now
-- live in the place as Workspace.RacBasementScares (Rojo: src/Workspace/RacBasementScares.rbxmx). On Play, if it exists it
-- is ADOPTED in place: ShiftChair, BangLocker1/2, Handprints1..3, CorridorSilhouette and SlamCueEmitter keep the CFrames
-- Gabe gave them in Studio and the scare logic (triggers, sounds, motion) is wired onto them; nothing is duplicated, and
-- a prop Gabe deleted stays deleted. The procedural placement is only a fallback when the folder is missing.
-- _G.__RAC_BAKE_SIM is set only by the box-side bake tool (Lune), never in Roblox.

local Players = game:GetService("Players")
local ContentProvider = game:GetService("ContentProvider")
local Workspace = game:GetService("Workspace")

local function log(fmt, ...)
	local ok, s = pcall(string.format, fmt, ...)
	print("RACSCARES|" .. (ok and s or tostring(fmt)))
end

---------------------------------------------------------------- RatMan jumpscare: server side of the trigger (client script: RacBasementScaresClient)
-- The client fires this when the local player gets within 6 studs of RatManRoot. We set RatMan's Triggered attribute
-- and its BoolValue "Triggered" on the server so RAC builder's turner stops whether it reads them server- or client-side.
-- Only accepted when the player really is near the RatMan (anti-spam), and never harms anyone.
task.spawn(function()
	local ok, err = pcall(function()
		local ReplicatedStorage = game:GetService("ReplicatedStorage")
		local RacScreenShake = require(ReplicatedStorage:WaitForChild("JayModules"):WaitForChild("RacScreenShake"))
		local REMOTE_NAME = "RacBasementScaresRatManTrigger"
		local remote = ReplicatedStorage:FindFirstChild(REMOTE_NAME)
		if not remote then
			remote = Instance.new("RemoteEvent")
			remote.Name = REMOTE_NAME
			remote.Parent = ReplicatedStorage
		end
		if not remote:IsA("RemoteEvent") then
			log("RATMAN|SERVER|%s exists but is a %s; listener off", REMOTE_NAME, remote.ClassName)
			return
		end
		local lastByPlayer = {}
		remote.OnServerEvent:Connect(function(plr)
			local now = os.clock()
			if lastByPlayer[plr] and now - lastByPlayer[plr] < 5 then return end
			lastByPlayer[plr] = now
			local rb = Workspace:FindFirstChild("RacBasement")
			local rm = rb and rb:FindFirstChild("RatMan")
			if not rm then
				log("RATMAN|SERVER|trigger from %s but RatMan not found", plr.Name)
				return
			end
			local rp = (rm:IsA("Model") and rm.PrimaryPart) or rm:FindFirstChild("RatManRoot")
			local ch = plr.Character
			local hrp = ch and ch:FindFirstChild("HumanoidRootPart")
			if rp and rp:IsA("BasePart") and hrp then
				local d = (hrp.Position - rp.Position).Magnitude
				if d > 14 then
					log("RATMAN|SERVER|ignored trigger from %s|dist %.1f", plr.Name, d)
					return
				end
			end
			rm:SetAttribute("Triggered", true)
			local bv = rm:FindFirstChild("Triggered")
			if bv and bv:IsA("BoolValue") then bv.Value = true end
			log("RATMAN|SERVER|Triggered=true|by %s", plr.Name)
			-- ratman1 (duo): per-player signal so RAC builder's turner stops only for this player.
			plr:SetAttribute("RacRatManTriggered", true)
			log("RATMAN|SERVER|RacRatManTriggered=true|player %s", plr.Name)
			RacScreenShake.Shake(plr, "RatMan")
		end)
		Players.PlayerRemoving:Connect(function(plr) lastByPlayer[plr] = nil end)
		log("RATMAN|SERVER|listener ready|ReplicatedStorage.%s", REMOTE_NAME)
	end)
	if not ok then log("RATMAN|SERVER|ERROR|%s", tostring(err)) end
end)

---------------------------------------------------------------- wait for the basement
local t0 = os.clock()
local basement = Workspace:FindFirstChild("RacBasement")
while not basement and os.clock() - t0 < 60 do
	task.wait(0.25)
	basement = Workspace:FindFirstChild("RacBasement")
end
while basement and basement:GetAttribute("Ready") ~= true and os.clock() - t0 < 60 do
	task.wait(0.25)
end
if not basement or basement:GetAttribute("Ready") ~= true then
	log("TIMEOUT|RacBasement Ready not set after 60s")
	return
end
log("START|RacBasement ready after %.1fs", os.clock() - t0)

local SIM = rawget(_G, "__RAC_BAKE_SIM") == true
local root, adopted = nil, false
do
	local existing = Workspace:FindFirstChild("RacBasementScares")
	if existing and not existing:GetAttribute("RacRuntimeBuilt") then
		root, adopted = existing, true -- baked Studio copy: adopt in place
	else
		if existing then existing:Destroy() end -- leftover runtime-built copy from the fallback path
		root = Instance.new("Folder")
		root.Name = "RacBasementScares"
		root:SetAttribute("RacRuntimeBuilt", true)
	end
end

local function folder(name)
	local f = root:FindFirstChild(name)
	if f then return f end
	f = Instance.new("Folder")
	f.Name = name
	f.Parent = root
	return f
end
local F = {
	Props = folder("Props"),
	Figures = folder("Figures"),
	Marks = folder("HandprintMarks"),
	Emitters = folder("SoundEmitters"),
	Probes = folder("SoundProbes"),
}

local rng = Random.new()
local SMOOTH = Enum.SurfaceType.Smooth

local function mk(parent, name, size, cf, color, mat, collide, props)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = mat or Enum.Material.SmoothPlastic
	p.CanCollide = collide == true
	p.CanTouch = false
	p.CanQuery = false
	p.CastShadow = true
	p.TopSurface = SMOOTH
	p.BottomSurface = SMOOTH
	if props then
		for k, v in pairs(props) do
			p[k] = v
		end
	end
	p.Parent = parent
	return p
end

local function emitter(name, pos)
	return mk(F.Emitters, name, Vector3.new(0.3, 0.3, 0.3), CFrame.new(pos), Color3.new(0, 0, 0), Enum.Material.SmoothPlastic, false,
		{ Transparency = 1, CastShadow = false })
end

---------------------------------------------------------------- sounds (only IDs already used by this game's scripts)
-- Only the 4 IDs RAC builder confirmed load: 9112893331, 9112825337, 9116604192, 9117991858.
-- Sources on the box: RacAtmosphere/AtmosphereConfig.lua (LockerSlam, Locker(panel sound), Footsteps, creaks, hums, drips),
-- RacBasement (MachineRoom 9112825337, Drips 9112893331, Footsteps 9117991858, Metal(creak) 9116604192),
-- RacNorthEast2 jumpscare (LockerSlam 9126003568). Catch scream 9114826037 is deliberately NOT used.
local SOUND_DEFS = {
	Slam = { Id = 9116604192, Note = "metal creak, slowed + muffled = heavy distant slam" },
	LockerHit = { Id = 9116604192, Note = "metal creak, fast + short = locker bang" },
	Steps = { Id = 9117991858, Note = "footsteps" },
	Scrape = { Id = 9117991858, Note = "footsteps slowed/quiet = faint distant movement" },
	LowDrone = { Id = 9112825337, Note = "machine room, slowed = low resonance" },
	Murmur = { Id = 9112825337, Note = "machine room, very slow + muffled = whisper stand-in" },
	Drip = { Id = 9112893331, Note = "drips (reserved)" },
}
local soundOk = {}

local function verifySounds()
	local probes = {}
	for key, def in pairs(SOUND_DEFS) do
		local s = Instance.new("Sound")
		s.Name = "Probe_" .. key
		s.SoundId = "rbxassetid://" .. tostring(def.Id)
		s.Volume = 0
		s.Parent = F.Probes
		probes[key] = s
	end
	local list = {}
	for _, s in pairs(probes) do table.insert(list, s) end
	pcall(function() ContentProvider:PreloadAsync(list) end)
	local tEnd = os.clock() + 12
	while os.clock() < tEnd do
		local all = true
		for _, s in pairs(probes) do
			if not s.IsLoaded then all = false end
		end
		if all then break end
		task.wait(0.5)
	end
	for key, s in pairs(probes) do
		local ok = s.IsLoaded and s.TimeLength > 0
		soundOk[key] = ok
		log("SOUND|%s|%s|rbxassetid://%d|loaded=%s|len=%.2f|%s", ok and "OK" or "FAIL", key, SOUND_DEFS[key].Id,
			tostring(s.IsLoaded), s.TimeLength, SOUND_DEFS[key].Note)
	end
end

-- play a one-shot 3D sound on a holder part; returns the Sound or nil
local function playAt(key, holder, opts)
	opts = opts or {}
	if not soundOk[key] or not holder or not holder.Parent then return nil end
	local s = Instance.new("Sound")
	s.Name = "Cue_" .. key
	s.SoundId = "rbxassetid://" .. tostring(SOUND_DEFS[key].Id)
	s.Volume = opts.Volume or 0.5
	s.PlaybackSpeed = opts.Speed or 1
	s.Looped = opts.Looped == true
	s.RollOffMode = Enum.RollOffMode.InverseTapered
	s.RollOffMinDistance = opts.Min or 5
	s.RollOffMaxDistance = opts.Max or 60
	if opts.Muffle then
		local eq = Instance.new("EqualizerSoundEffect")
		eq.HighGain = -22
		eq.MidGain = -6
		eq.LowGain = 2
		eq.Parent = s
	end
	s.Parent = holder
	s:Play()
	if opts.TimePosition then s.TimePosition = opts.TimePosition end
	if opts.MaxSeconds then
		task.delay(opts.MaxSeconds, function()
			if s.Parent then s:Stop() end
		end)
	end
	if opts.Seconds then
		task.delay(opts.Seconds, function()
			if s.Parent then s:Stop() end
		end)
	end
	if not s.Looped then
		task.delay((opts.Seconds or 12) + 1, function()
			if s.Parent and not opts.Keep then s:Destroy() end
		end)
	end
	return s
end

---------------------------------------------------------------- anchors
local anchors = {}
local function num(v, fallback)
	return (typeof(v) == "number") and v or fallback
end

local anchorsFolder = basement:FindFirstChild("Anchors") or basement:WaitForChild("Anchors", 10)
if anchorsFolder then
	for _, p in ipairs(anchorsFolder:GetDescendants()) do
		if p:IsA("BasePart") and p.Name:sub(1, 5) == "Room_" then
			local sx = num(p:GetAttribute("SizeX"), p.Size.X)
			local sy = num(p:GetAttribute("SizeY"), p.Size.Y)
			local sz = num(p:GetAttribute("SizeZ"), p.Size.Z)
			local floorY = num(p:GetAttribute("FloorY"), p.Position.Y - p.Size.Y / 2)
			local a = {
				part = p, name = p.Name, short = p.Name:sub(6), cf = p.CFrame, pos = p.Position,
				sx = sx, sy = sy, sz = sz, floorY = floorY, ceilY = floorY + sy,
			}
			a.x0, a.x1 = a.pos.X - sx / 2, a.pos.X + sx / 2
			a.z0, a.z1 = a.pos.Z - sz / 2, a.pos.Z + sz / 2
			a.long = math.max(sx, sz)
			a.shortLen = math.min(sx, sz)
			a.ratio = a.long / math.max(a.shortLen, 0.1)
			table.insert(anchors, a)
		end
	end
end
table.sort(anchors, function(x, y) return x.name < y.name end)

-- lowest basement floor (used for "below" tests); fall back to -16 (RacBasement FLOOR)
local lowestFloor = math.huge
for _, a in ipairs(anchors) do
	if a.floorY < lowestFloor then lowestFloor = a.floorY end
end
if lowestFloor == math.huge then lowestFloor = -16 end

local function classify(a)
	local n = a.short:lower()
	if n:find("stair") or n:find("flight") or n:find("entry") or n:find("tunnel") or n:find("landing") or n:find("shaft") then
		return "stair"
	end
	if a.floorY > lowestFloor + 3 then
		return "stair" -- elevated anchor: part of the descent, treat as stairs
	end
	if n:find("corridor") or n:find("hall") or n:find("passage") then
		return "corridor"
	end
	if a.ratio >= 2.4 and a.shortLen <= 7 then
		return "corridor"
	end
	return "room"
end

local stairs, corridors, rooms, lower = {}, {}, {}, {}
for _, a in ipairs(anchors) do
	a.kind = classify(a)
	if a.kind == "stair" then
		table.insert(stairs, a)
	else
		table.insert(lower, a)
		if a.kind == "corridor" then table.insert(corridors, a) else table.insert(rooms, a) end
	end
	log("ANCHOR|%s|%s|%.2f,%.2f,%.2f|size %.2f,%.2f,%.2f|floorY %.2f|ratio %.2f", a.name, a.kind, a.pos.X, a.pos.Y, a.pos.Z, a.sx, a.sy, a.sz, a.floorY, a.ratio)
end
log("ANCHORS|total %d|stairs %d|corridors %d|rooms %d|lowestFloor %.2f", #anchors, #stairs, #corridors, #rooms, lowestFloor)

if #lower == 0 then
	log("NOANCHORS|no usable lower-level Room_* anchors; scare layer idle")
	root.Parent = Workspace
	return
end

-- entry reference: foot of the stairs if present, else the stair anchor, else the lower anchor nearest the entry face (-27.88, 0, 40)
local entryRef
for _, a in ipairs(lower) do
	if a.short:lower():find("foot") then entryRef = a end
end
if not entryRef then
	local best, bestD = nil, math.huge
	local pool = (#stairs > 0) and stairs or lower
	for _, a in ipairs(pool) do
		local d = (Vector3.new(a.pos.X, 0, a.pos.Z) - Vector3.new(-27.88, 0, 40)).Magnitude
		if d < bestD then best, bestD = a, d end
	end
	entryRef = best
end
local entryXZ = Vector3.new(entryRef.pos.X, 0, entryRef.pos.Z)

local function flatDistToEntry(a)
	return (Vector3.new(a.pos.X, 0, a.pos.Z) - entryXZ).Magnitude
end
local function insideXZ(a, pos, margin)
	margin = margin or 0
	return pos.X >= a.x0 - margin and pos.X <= a.x1 + margin and pos.Z >= a.z0 - margin and pos.Z <= a.z1 + margin
end
local function anchorAt(pos)
	for _, a in ipairs(lower) do
		if insideXZ(a, pos, 0.5) and pos.Y >= a.floorY - 3 and pos.Y <= a.ceilY + 4 then return a end
	end
	return nil
end

---------------------------------------------------------------- occupancy (brute-force AABB, ignores CanQuery, includes our own parts)
local function worldAABB(p)
	local cf, s = p.CFrame, p.Size
	local rx, ry, rz = cf.RightVector, cf.UpVector, cf.LookVector
	local hx = (math.abs(rx.X) * s.X + math.abs(ry.X) * s.Y + math.abs(rz.X) * s.Z) / 2
	local hy = (math.abs(rx.Y) * s.X + math.abs(ry.Y) * s.Y + math.abs(rz.Y) * s.Z) / 2
	local hz = (math.abs(rx.Z) * s.X + math.abs(ry.Z) * s.Y + math.abs(rz.Z) * s.Z) / 2
	local c = cf.Position
	return c - Vector3.new(hx, hy, hz), c + Vector3.new(hx, hy, hz)
end

local solidCache, solidCacheAt = nil, -math.huge
local function solids()
	if solidCache and os.clock() - solidCacheAt < 5 then return solidCache end
	local list = {}
	for _, d in ipairs(Workspace:GetDescendants()) do
		-- Terrain IS a BasePart (CanCollide true, AABB spans the whole map) -- it blocked every candidate in the 8:52 PM Play
		if d:IsA("BasePart") and not d:IsA("Terrain") and d.CanCollide
				and (d.Transparency < 1 or d:IsDescendantOf(root))
				and not (anchorsFolder and d:IsDescendantOf(anchorsFolder)) then
			local mn, mx = worldAABB(d)
			-- only things around the basement footprint
			if mx.Y > lowestFloor - 2 and mn.Y < lowestFloor + 14 then
				table.insert(list, { p = d, mn = mn, mx = mx })
			end
		end
	end
	solidCache, solidCacheAt = list, os.clock()
	return list
end

-- is the axis box [mn, mx] free of solid parts (excluding ignore model)?
-- With anchor a: also ignore floor slabs (top <= FloorY + 0.15) and ceiling slabs (bottom >= ceiling - 0.5);
-- overlaps that only graze the box by < 0.1 stud are ignored.
local blockLogCount = 0
local function boxFree(mn, mx, ignore, a, quiet)
	local eps = 0.1
	for _, s in ipairs(solids()) do
		if not (ignore and s.p:IsDescendantOf(ignore)) then
			local skip = false
			if a then
				if s.mx.Y <= a.floorY + 0.15 then skip = true end
				if s.mn.Y >= a.floorY + a.sy - 0.5 then skip = true end
			end
			if not skip and s.mn.X < mx.X - eps and s.mx.X > mn.X + eps and s.mn.Y < mx.Y - eps and s.mx.Y > mn.Y + eps
				and s.mn.Z < mx.Z - eps and s.mx.Z > mn.Z + eps then
				if not quiet and blockLogCount < 40 then
					blockLogCount += 1
					log("BLOCK|%s|box %.1f,%.1f,%.1f..%.1f,%.1f,%.1f", s.p:GetFullName(), mn.X, mn.Y, mn.Z, mx.X, mx.Y, mx.Z)
				end
				return false, s.p
			end
		end
	end
	return true
end

---------------------------------------------------------------- placement helpers
-- walls of an anchor: axis "X" means the wall plane is perpendicular to X (a wall at x = x0 or x1)
local WALLS = {
	{ axis = "X", sign = -1 }, { axis = "X", sign = 1 }, { axis = "Z", sign = -1 }, { axis = "Z", sign = 1 },
}
local function wallInfo(a, w)
	if w.axis == "X" then
		local plane = (w.sign < 0) and a.x0 or a.x1
		return plane, a.z0, a.z1, Vector3.new(-w.sign, 0, 0) -- inward normal
	end
	local plane = (w.sign < 0) and a.z0 or a.z1
	return plane, a.x0, a.x1, Vector3.new(0, 0, -w.sign)
end
local function wallPoint(a, w, along, depth, y)
	local plane = wallInfo(a, w)
	if w.axis == "X" then
		return Vector3.new(plane - w.sign * depth, y, along)
	end
	return Vector3.new(along, y, plane - w.sign * depth)
end
local function byName(short)
	for _, a in ipairs(anchors) do
		if a.short == short then return a end
	end
	return nil
end
-- a neighbouring basement anchor across this wall (shared wall, often with an opening)
local function neighbourAcross(a, w)
	local plane, lo, hi = wallInfo(a, w)
	local probe
	if w.axis == "X" then probe = Vector3.new(plane + w.sign * 1.2, 0, (lo + hi) / 2)
	else probe = Vector3.new((lo + hi) / 2, 0, plane + w.sign * 1.2) end
	for _, b in ipairs(anchors) do
		if b ~= a and insideXZ(b, probe, 0.3) then return b end
	end
	return nil
end
local function wallIsOuter(a, w)
	return neighbourAcross(a, w) == nil
end
local function overlapsOurs(mn, mx, ignore)
	for _, d in ipairs(root:GetDescendants()) do
		if d:IsA("BasePart") and d.Transparency < 1 and not (ignore and d:IsDescendantOf(ignore)) then
			local p0, p1 = worldAABB(d)
			if p0.X < mx.X and p1.X > mn.X and p0.Y < mx.Y and p1.Y > mn.Y and p0.Z < mx.Z and p1.Z > mn.Z then return true end
		end
	end
	return false
end
local function sortedWalls(a)
	local t = {}
	for _, w in ipairs(WALLS) do table.insert(t, w) end
	table.sort(t, function(p, q) return wallIsOuter(a, p) and not wallIsOuter(a, q) end)
	return t
end

-- CFrame whose LookVector points along dir (flat)
local function faceDir(pos, dir)
	dir = Vector3.new(dir.X, 0, dir.Z)
	if dir.Magnitude < 1e-3 then dir = Vector3.new(0, 0, -1) end
	return CFrame.lookAt(pos, pos + dir.Unit)
end

local function lowestY(model)
	local low = math.huge
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") then
			local mn = worldAABB(d)
			if mn.Y < low then low = mn.Y end
		end
	end
	return low
end
local function groundTo(model, floorY)
	local low = lowestY(model)
	if low < math.huge then
		model:PivotTo(model:GetPivot() + Vector3.new(0, floorY - low, 0))
	end
end

-- polish1 (Dec 22 2026): the baked models ShiftChair, BangLocker1/2 and CorridorSilhouette were saved with
-- WorldPivot = identity at the world origin (the builder set m.WorldPivot = CFrame.new() before PivotTo, and the
-- baked copy kept it). Every Studio Play logged "adopted Studio pose|0.00,0.00,0.00", so the chair shift, the locker
-- bang distance and the silhouette look check all measured from (0,0,0), and a PivotTo would have thrown the model
-- across the map. Fix: on adopt, put the pivot back at the feet (lowest Y, AABB centre in X and Z) with the main
-- part's rotation, which is exactly where the builder's PivotTo had put it. Parts are not moved.
local PIVOT_REF = { ChairSeat = true, LockerBody = true, FigureTorso = true }
local function fixAdoptedPivot(model)
	local before = model:GetPivot()
	local mn = Vector3.new(math.huge, math.huge, math.huge)
	local mx = -mn
	local ref
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") then
			local a, b = worldAABB(d)
			mn = Vector3.new(math.min(mn.X, a.X), math.min(mn.Y, a.Y), math.min(mn.Z, a.Z))
			mx = Vector3.new(math.max(mx.X, b.X), math.max(mx.Y, b.Y), math.max(mx.Z, b.Z))
			if PIVOT_REF[d.Name] and not ref then ref = d end
			ref = ref or d
		end
	end
	if mn.X == math.huge then return before end
	local feet = Vector3.new((mn.X + mx.X) / 2, mn.Y, (mn.Z + mx.Z) / 2)
	local rot = ref.CFrame.Rotation
	-- keep a pivot that is already at the feet (e.g. a rebuilt runtime copy); only repair a misplaced one
	if (before.Position - feet).Magnitude < 0.05 then
		return before
	end
	model.WorldPivot = rot + feet
	local after = model:GetPivot()
	log("PIVOTFIX|%s|was %.2f,%.2f,%.2f|now feet %.2f,%.2f,%.2f|parts unmoved", model.Name,
		before.Position.X, before.Position.Y, before.Position.Z, after.Position.X, after.Position.Y, after.Position.Z)
	return after
end
---------------------------------------------------------------- props
local COL = {
	dark = Color3.fromRGB(10, 10, 12),
	wood = Color3.fromRGB(92, 58, 34),
	steel = Color3.fromRGB(70, 72, 74),
	rust = Color3.fromRGB(78, 70, 60),
	locker = Color3.fromRGB(62, 70, 64),
	mark = Color3.fromRGB(58, 12, 10),
	hand = Color3.fromRGB(46, 14, 12),
}

local function buildChair(name)
	local m = Instance.new("Model")
	m.Name = name
	mk(m, "ChairSeat", Vector3.new(1.6, 0.15, 1.6), CFrame.new(0, 1.6, 0), COL.wood, Enum.Material.Wood, true)
	mk(m, "ChairBack", Vector3.new(1.6, 1.5, 0.15), CFrame.new(0, 2.4, 0.75), COL.wood, Enum.Material.Wood, true)
	mk(m, "ChairBackRail", Vector3.new(1.6, 0.15, 0.12), CFrame.new(0, 3.05, 0.75), COL.steel, Enum.Material.Metal, false)
	for _, o in ipairs({ { -0.7, -0.7 }, { 0.7, -0.7 }, { -0.7, 0.7 }, { 0.7, 0.7 } }) do
		mk(m, "ChairLeg", Vector3.new(0.12, 1.6, 0.12), CFrame.new(o[1], 0.8, o[2]), COL.steel, Enum.Material.Metal, false)
	end
	m.WorldPivot = CFrame.new()
	m.Parent = F.Props
	return m
end

local function buildLocker(name)
	local m = Instance.new("Model")
	m.Name = name
	-- body 1.6 wide (X), 6.2 tall, 1.5 deep (Z); front faces -Z in local space
	mk(m, "LockerBody", Vector3.new(1.6, 6.2, 1.5), CFrame.new(0, 3.1, 0), COL.locker, Enum.Material.Metal, true)
	local panel = mk(m, "LockerPanel", Vector3.new(1.4, 5.8, 0.08), CFrame.new(0, 3.1, -0.78), COL.rust, Enum.Material.CorrodedMetal, false)
	mk(m, "LockerPanelHandle", Vector3.new(0.12, 0.5, 0.1), CFrame.new(0.5, 3.2, -0.86), COL.steel, Enum.Material.Metal, false)
	for i = 0, 2 do
		mk(m, "LockerVent", Vector3.new(0.8, 0.06, 0.02), CFrame.new(-0.1, 5.2 - i * 0.25, -0.83), COL.dark, Enum.Material.Metal, false)
	end
	m.WorldPivot = CFrame.new()
	m.Parent = F.Props
	return m, panel
end

local function buildSilhouette(name)
	local m = Instance.new("Model")
	m.Name = name
	local function part(n, size, cf)
		return mk(m, n, size, cf, COL.dark, Enum.Material.SmoothPlastic, false, { CastShadow = false })
	end
	part("FigureLegL", Vector3.new(0.42, 2.9, 0.45), CFrame.new(-0.28, 1.45, 0))
	part("FigureLegR", Vector3.new(0.42, 2.9, 0.45), CFrame.new(0.28, 1.45, 0))
	part("FigureTorso", Vector3.new(1.35, 2.3, 0.6), CFrame.new(0, 4.05, 0))
	part("FigureArmL", Vector3.new(0.32, 2.7, 0.34), CFrame.new(-0.86, 3.85, 0) * CFrame.Angles(0, 0, math.rad(3)))
	part("FigureArmR", Vector3.new(0.32, 2.7, 0.34), CFrame.new(0.86, 3.85, 0) * CFrame.Angles(0, 0, math.rad(-3)))
	part("FigureNeck", Vector3.new(0.3, 0.3, 0.3), CFrame.new(0, 5.3, 0))
	local head = Instance.new("Part")
	head.Shape = Enum.PartType.Ball
	head.Size = Vector3.new(0.85, 1.0, 0.85)
	head.CFrame = CFrame.new(0, 5.85, 0)
	head.Anchored = true
	head.CanCollide = false
	head.CanTouch = false
	head.CanQuery = false
	head.CastShadow = false
	head.Color = COL.dark
	head.Material = Enum.Material.SmoothPlastic
	head.Name = "FigureHead"
	head.Parent = m
	m.WorldPivot = CFrame.new()
	m.Parent = F.Figures
	return m
end

local function setFigureVisible(m, visible)
	for _, d in ipairs(m:GetDescendants()) do
		if d:IsA("BasePart") then d.Transparency = visible and 0 or 1 end
	end
end

---------------------------------------------------------------- wall marks (appearing dark handprints only; no writing, to avoid duplicating RacBasement)
local function buildMark(name, text, cf, w, h, hands)
	local p = mk(F.Marks, name, Vector3.new(w, h, 0.04), cf, Color3.new(0, 0, 0), Enum.Material.SmoothPlastic, false,
		{ Transparency = 1, CastShadow = false })
	local g = Instance.new("SurfaceGui")
	g.Name = "MarkGui"
	g.Face = Enum.NormalId.Front
	g.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	g.PixelsPerStud = 40
	g.LightInfluence = 1
	g.AlwaysOnTop = false
	g.Brightness = 1
	g.Parent = p
	local fade = {}
	local t = Instance.new("TextLabel")
	t.Name = "Scrawl"
	t.BackgroundTransparency = 1
	t.Size = UDim2.fromScale(hands and 0.7 or 1, 1)
	t.Position = UDim2.fromScale(hands and 0.3 or 0, 0)
	t.Text = text
	t.TextColor3 = COL.mark
	t.TextScaled = true
	t.TextWrapped = true
	t.TextTransparency = 1
	t.Rotation = rng:NextNumber(-4, 4)
	local ok = pcall(function() t.Font = Enum.Font.Creepster end)
	if not ok then t.Font = Enum.Font.PermanentMarker end
	t.Visible = false -- handprints only
	t.Parent = g
	if hands then
		-- layered dark handprint silhouettes built from frames (palm + fingers + thumb)
		for i = 1, 5 do
			local ox = 0.04 + (i - 1) * 0.19
			local oy = 0.18 + ((i % 2) * 0.28)
			local palm = Instance.new("Frame")
			palm.Name = "HandPalm"
			palm.BackgroundColor3 = COL.hand
			palm.BackgroundTransparency = 1
			palm.BorderSizePixel = 0
			palm.Size = UDim2.fromScale(0.13, 0.34)
			palm.Position = UDim2.fromScale(ox, oy)
			palm.Rotation = rng:NextNumber(-18, 18)
			palm.Parent = g
			local pc = Instance.new("UICorner")
			pc.CornerRadius = UDim.new(0.45, 0)
			pc.Parent = palm
			table.insert(fade, { obj = palm, prop = "BackgroundTransparency", target = 0.15 })
			for f = 1, 4 do
				local finger = Instance.new("Frame")
				finger.Name = "HandFinger"
				finger.BackgroundColor3 = COL.hand
				finger.BackgroundTransparency = 1
				finger.BorderSizePixel = 0
				finger.Size = UDim2.fromScale(0.024, 0.2)
				finger.Position = UDim2.fromScale(ox + 0.006 + (f - 1) * 0.03, oy - 0.17)
				finger.Rotation = palm.Rotation
				finger.Parent = g
				local fc = Instance.new("UICorner")
				fc.CornerRadius = UDim.new(0.5, 0)
				fc.Parent = finger
				table.insert(fade, { obj = finger, prop = "BackgroundTransparency", target = 0.15 })
			end
		end
	end
	return { part = p, fade = fade, shown = false }
end

local function revealMark(mark)
	if mark.shown then return end
	mark.shown = true
	task.spawn(function()
		for step = 1, 12 do
			local k = step / 12
			for _, f in ipairs(mark.fade) do
				f.obj[f.prop] = 1 - (1 - f.target) * k
			end
			task.wait(0.12)
		end
	end)
end

---------------------------------------------------------------- BAKED adoption helpers
local function adoptChild(parentFolder, name, className)
	if not adopted then return nil end
	local x = parentFolder:FindFirstChild(name)
	if x and x:IsA(className) then return x end
	return nil
end
local function nearestWall(a, pos)
	local best, bd
	for _, w in ipairs(WALLS) do
		local plane = wallInfo(a, w)
		local d = math.abs(((w.axis == "X") and pos.X or pos.Z) - plane)
		if not bd or d < bd then best, bd = w, d end
	end
	return best
end
local function flatLookOf(cf)
	local lv = Vector3.new(cf.LookVector.X, 0, cf.LookVector.Z)
	return lv.Magnitude > 1e-3 and lv.Unit or Vector3.new(0, 0, -1)
end
local adoptedNames = {}

---------------------------------------------------------------- choose spots
local placedLog = {}
local function note(fmt, ...)
	local ok, s = pcall(string.format, fmt, ...)
	table.insert(placedLog, ok and s or fmt)
	log("PLACE|" .. (ok and s or fmt))
end

-- silhouette spots (RAC builder: NOT CorridorNorth, which has the watcher mannequin):
-- Room_CorridorSouth south end, Room_DeadEnd3 west end, Room_DeadEnd2 as fallback
local figureSpots = {}
local function endSpot(a, w, depth, fracs, force)
	if not a then return nil end
	local _, lo, hi, inward = wallInfo(a, w)
	for _, frac in ipairs(fracs or { 0.5, 0.35, 0.65 }) do
		local pos = wallPoint(a, w, lo + (hi - lo) * frac, depth, a.floorY)
		local mn = pos + Vector3.new(-0.7, 0.3, -0.7)
		local mx = pos + Vector3.new(0.7, math.min(6.2, a.ceilY - a.floorY - 0.2), 0.7)
		if force or boxFree(mn, mx, nil, a) then return { anchor = a, pos = pos, face = inward, forced = force } end
	end
	return nil
end
do
	local wanted = {
		{ "CorridorSouth", { axis = "Z", sign = -1 } },
		{ "DeadEnd3", { axis = "X", sign = -1 } },
		{ "DeadEnd2", { axis = "X", sign = -1 } },
	}
	for _, wnt in ipairs(wanted) do
		local sp = endSpot(byName(wnt[1]), wnt[2], 1.4)
		if sp then table.insert(figureSpots, sp) end
	end
	if #figureSpots == 0 then
		-- fallback: far end of any lower anchor except CorridorNorth / FootOfStairs
		for _, a in ipairs(lower) do
			if a.short ~= "CorridorNorth" and a.short ~= "FootOfStairs" then
				local axis = (a.sx >= a.sz) and "X" or "Z"
				for _, sign in ipairs({ -1, 1 }) do
					local sp = endSpot(a, { axis = axis, sign = sign }, 1.4)
					if sp then table.insert(figureSpots, sp) end
				end
			end
			if #figureSpots >= 2 then break end
		end
	end
end

-- corner spot for a prop of given footprint (w along wall, d depth) in a room: returns cf (LookVector = inward) or nil
local function cornerSpot(a, w, d, h, force)
	local best
	for _, w1 in ipairs(WALLS) do
		for _, w2 in ipairs(WALLS) do
			if w1.axis ~= w2.axis then
				local _, lo1, hi1, in1 = wallInfo(a, w1)
				-- corner: along wall w1, pushed to the end near wall w2
				local plane2 = wallInfo(a, w2)
				local dirToEnd = (w1.axis == "X") and ((w2.axis == "Z") and w2.sign or 0) or ((w2.axis == "X") and w2.sign or 0)
				local endAlong = (dirToEnd < 0) and lo1 or hi1
				local along = endAlong - dirToEnd * (w / 2 + 0.35)
				if along > lo1 + w / 2 and along < hi1 - w / 2 then
					local pos = wallPoint(a, w1, along, d / 2 + 0.08, a.floorY)
					local mn = Vector3.new(pos.X - math.max(w, d) / 2, a.floorY + 0.25, pos.Z - math.max(w, d) / 2)
					local mx = Vector3.new(pos.X + math.max(w, d) / 2, a.floorY + h, pos.Z + math.max(w, d) / 2)
					if force or (boxFree(mn, mx, nil, a) and not overlapsOurs(mn, mx)) then
						local score = (Vector3.new(pos.X, 0, pos.Z) - entryXZ).Magnitude
							+ ((wallIsOuter(a, w1) and wallIsOuter(a, w2)) and 1000 or 0)
						if not best or score > best.score then
							best = { pos = pos, inward = in1, score = score, wall = w1 }
						end
					end
				end
				local _ = plane2
			end
		end
	end
	return best
end

local roomsBySize = {}
for _, a in ipairs(rooms) do table.insert(roomsBySize, a) end
table.sort(roomsBySize, function(x, y) return x.sx * x.sz > y.sx * y.sz end)

-- chair: prefer a room (not corridor), big enough
local chair
do
	local m = adoptChild(F.Props, "ShiftChair", "Model")
	if m then
		local piv = fixAdoptedPivot(m)
		local a = anchorAt(piv.Position) or byName("SleepingRoom") or lower[1]
		chair = { model = m, anchor = a, wall = nearestWall(a, piv.Position), shifts = 0, home = piv, inward = flatLookOf(piv) }
		table.insert(adoptedNames, "ShiftChair")
		note("ShiftChair|%s|%.2f,%.2f,%.2f|adopted Studio pose", a.name, piv.Position.X, piv.Position.Y, piv.Position.Z)
	end
end
do
	local pool = {}
	if adopted then pool = { false } end -- adopted: never build a new chair (a deleted one stays deleted)
	for _, nm in ipairs({ "SleepingRoom", "GymJunkRoom" }) do
		local a = byName(nm)
		if a then table.insert(pool, a) end
	end
	if #pool == 0 then
		for _, a in ipairs(roomsBySize) do if a.shortLen >= 6 then table.insert(pool, a) end end
	end
	for pass = 1, 2 do
	for _, a in ipairs(pool) do
		local spot = (a and not chair) and cornerSpot(a, 1.8, 1.8, 3.2, pass == 2) or nil
		if spot then
			if pass == 2 then log("FALLBACK|ShiftChair|placing against the corner without the clearance check") end
			chair = { model = buildChair("ShiftChair"), anchor = a, wall = spot.wall, shifts = 0 }
			-- back against the wall: chair's back is at local +Z, so LookVector (-Z) faces into the room
			chair.model:PivotTo(faceDir(spot.pos, spot.inward))
			groundTo(chair.model, a.floorY)
			chair.home = chair.model:GetPivot()
			chair.inward = spot.inward
			note("ShiftChair|%s|%.2f,%.2f,%.2f|floorY %.2f", a.name, spot.pos.X, a.floorY, spot.pos.Z, a.floorY)
		end
	end
	if chair then break end
	end
	if not chair and not adopted then log("PLACE|ShiftChair|none (no free corner found)") end
end


-- polish1: the adopted ShiftChair (feet -9.05,-16.00,14.97) sits inside RAC builder's Chair_Sleeping1 (seat, back and
-- back rail overlap, checked with oriented boxes). Move OUR chair only, at runtime, to the nearest clear spot in the
-- same room that is against a wall (out of the walkway and out of the doorway band). Nothing is saved to the place.
local function modelBox(model)
	local mn = Vector3.new(math.huge, math.huge, math.huge)
	local mx = -mn
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") then
			local a, b = worldAABB(d)
			mn = Vector3.new(math.min(mn.X, a.X), math.min(mn.Y, a.Y), math.min(mn.Z, a.Z))
			mx = Vector3.new(math.max(mx.X, b.X), math.max(mx.Y, b.Y), math.max(mx.Z, b.Z))
		end
	end
	return mn, mx
end
-- polish1b: obstacles tested as oriented boxes (an upright cylinder such as the bucket is tested as its true
-- round footprint), and a candidate must keep CLEAR (0.1) from every obstacle. The old axis-aligned test treated
-- the bucket and the turned Chair_Sleeping1 as bigger boxes than they are.
local NUDGE_CLEAR = 0.1
local function isUprightCylinder(p)
	return p:IsA("Part") and p.Shape == Enum.PartType.Cylinder and math.abs(p.CFrame.RightVector.Y) > 0.99
end
local function chairObstacles(model, a)
	local list = {}
	for _, d in ipairs(Workspace:GetDescendants()) do
		if d:IsA("BasePart") and not d:IsA("Terrain") and d.Transparency < 1 and not d:IsDescendantOf(model)
			and not (anchorsFolder and d:IsDescendantOf(anchorsFolder)) then
			local mn, mx = worldAABB(d)
			local floorClutter = (mx.Y <= a.floorY + 0.2)
			local ceiling = (mn.Y >= a.floorY + a.sy - 0.5)
			local roomWall = d.Name:sub(1, 4) == "Wall" and d.Parent ~= nil and d.Parent.Parent ~= nil
				and d.Parent.Parent.Name == "Rooms"
			if not floorClutter and not ceiling and not roomWall and mx.Y > a.floorY + 0.2 and mn.Y < a.floorY + 6
				and (d.CanCollide or mx.Y - mn.Y > 0.3) then
				table.insert(list, { p = d, mn = mn, mx = mx, cyl = isUprightCylinder(d) })
			end
		end
	end
	return list
end
local function chairParts(model)
	local t = {}
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") then table.insert(t, d) end
	end
	return t
end
-- SAT: true if the two boxes, each grown by m on every side, stay separated
local function boxesClear(pa, pb, m)
	local A = { pa.CFrame.RightVector, pa.CFrame.UpVector, pa.CFrame.LookVector }
	local B = { pb.CFrame.RightVector, pb.CFrame.UpVector, pb.CFrame.LookVector }
	local ea = { pa.Size.X / 2 + m, pa.Size.Y / 2 + m, pa.Size.Z / 2 + m }
	local eb = { pb.Size.X / 2 + m, pb.Size.Y / 2 + m, pb.Size.Z / 2 + m }
	local d = pb.Position - pa.Position
	local cand = { A[1], A[2], A[3], B[1], B[2], B[3] }
	for i = 1, 3 do
		for j = 1, 3 do table.insert(cand, A[i]:Cross(B[j])) end
	end
	for _, L in ipairs(cand) do
		if L.Magnitude > 1e-4 then
			L = L.Unit
			local ra, rb = 0, 0
			for i = 1, 3 do
				ra += math.abs(A[i]:Dot(L)) * ea[i]
				rb += math.abs(B[i]:Dot(L)) * eb[i]
			end
			if math.abs(d:Dot(L)) >= ra + rb then return true end
		end
	end
	return false
end
-- upright cylinder c vs box b, both grown by m: vertical gap, else circle vs rectangle in XZ
local function cylClear(c, b, m)
	local r = math.max(c.Size.Y, c.Size.Z) / 2 + m
	local hh = c.Size.X / 2 + m
	local bmn, bmx = worldAABB(b)
	if c.Position.Y - hh >= bmx.Y + m or c.Position.Y + hh <= bmn.Y - m then return true end
	local lp = b.CFrame:PointToObjectSpace(Vector3.new(c.Position.X, b.Position.Y, c.Position.Z))
	local hx, hz = b.Size.X / 2 + m, b.Size.Z / 2 + m
	local qx = math.clamp(lp.X, -hx, hx)
	local qz = math.clamp(lp.Z, -hz, hz)
	local dx, dz = lp.X - qx, lp.Z - qz
	if dx == 0 and dz == 0 then return false end
	return math.sqrt(dx * dx + dz * dz) >= r
end
local function pairClear(c, o, m)
	if o.cyl then return cylClear(o.p, c, m) end
	if isUprightCylinder(c) then return cylClear(c, o.p, m) end
	return boxesClear(c, o.p, m)
end
-- first obstacle closer than clear to any chair part placed at offset off (nil if clear)
local function chairHits(parts, off, obs, clear)
	local m = clear / 2
	for _, c in ipairs(parts) do
		local moved = { CFrame = c.CFrame + off, Size = c.Size, Position = c.Position + off, IsA = function() return false end }
		local cmn, cmx = worldAABB(moved)
		for _, o in ipairs(obs) do
			if o.mn.X < cmx.X + clear and o.mx.X > cmn.X - clear and o.mn.Y < cmx.Y + clear and o.mx.Y > cmn.Y - clear
				and o.mn.Z < cmx.Z + clear and o.mx.Z > cmn.Z - clear and not pairClear(moved, o, m) then
				return o.p
			end
		end
	end
	return nil
end
-- is the stretch of a non-outer room edge beside the chair span an opening (no floor-reaching wall part there)?
local function edgeOpenBeside(a, wi, c0, c1)
	local w = WALLS[wi]
	if wallIsOuter(a, w) then return false end
	local s0, s1
	if w.axis == "X" then s0, s1 = c0.Z, c1.Z else s0, s1 = c0.X, c1.X end
	local plane
	if w.axis == "X" then plane = (w.sign < 0) and a.x0 or a.x1 else plane = (w.sign < 0) and a.z0 or a.z1 end
	local covered = 0
	for _, d in ipairs(Workspace:GetDescendants()) do
		if d:IsA("BasePart") and d.Name:sub(1, 4) == "Wall" and d.Parent and d.Parent.Parent and d.Parent.Parent.Name == "Rooms" then
			local mn, mx = worldAABB(d)
			local pn0, pn1, t0, t1
			if w.axis == "X" then pn0, pn1, t0, t1 = mn.X, mx.X, mn.Z, mx.Z else pn0, pn1, t0, t1 = mn.Z, mx.Z, mn.X, mx.X end
			if pn0 - 0.3 <= plane and pn1 + 0.3 >= plane and mn.Y <= a.floorY + 1.0 then
				covered += math.max(0, math.min(s1, t1) - math.max(s0, t0))
			end
		end
	end
	return covered < (s1 - s0) * 0.5
end
if adopted and chair then
	local a = chair.anchor
	local mn, mx = modelBox(chair.model)
	local obs = chairObstacles(chair.model, a)
	local parts = chairParts(chair.model)
	local hit = chairHits(parts, Vector3.zero, obs, 0.001)
	if hit then
		local piv0 = chair.model:GetPivot()
		local best
		local step = 0.25
		local nx = math.floor(a.sx / step)
		local nz = math.floor(a.sz / step)
		for ix = -nx, nx do
			for iz = -nz, nz do
				local dx, dz = ix * step, iz * step
				local dist = math.sqrt(dx * dx + dz * dz)
				if dist > 0.3 and (not best or dist < best.dist) then
					local off = Vector3.new(dx, 0, dz)
					local c0, c1 = mn + off, mx + off
					local inside = c0.X >= a.x0 + 0.05 and c1.X <= a.x1 - 0.05 and c0.Z >= a.z0 + 0.05 and c1.Z <= a.z1 - 0.05
					if inside then
						local gaps = { c0.X - a.x0, a.x1 - c1.X, c0.Z - a.z0, a.z1 - c1.Z }
						local wallGap = math.huge
						for wi, w in ipairs(WALLS) do
							if wallIsOuter(a, w) then wallGap = math.min(wallGap, gaps[wi]) end
						end
						local nearOpening = false
						for wi = 1, 4 do
							if gaps[wi] < 1.0 and edgeOpenBeside(a, wi, c0, c1) then nearOpening = true end
						end
						if wallGap <= 0.6 and not nearOpening and not chairHits(parts, off, obs, NUDGE_CLEAR) then
							best = { dist = dist, off = off }
						end
					end
				end
			end
		end
		if best then
			chair.model:PivotTo(piv0 + best.off)
			groundTo(chair.model, a.floorY)
			chair.home = chair.model:GetPivot()
			chair.wall = nearestWall(a, chair.home.Position)
			local np = chair.home.Position
			log("NUDGE|ShiftChair|overlapped %s|%.2f,%.2f,%.2f -> %.2f,%.2f,%.2f|moved %.2f studs|clearance >= %.2f", hit:GetFullName(),
				piv0.Position.X, piv0.Position.Y, piv0.Position.Z, np.X, np.Y, np.Z, best.dist, NUDGE_CLEAR)
		else
			log("NUDGE|ShiftChair|overlapped %s|no clear wall spot found, left in place", hit:GetFullName())
		end
	else
		log("NUDGE|ShiftChair|no overlap, left in place")
	end
end

-- lockers: one in Room_StorageCages and one in Room_BoilerRoom, flush against an outer wall
local lockers = {}
local function wallSpot(a, w, d, h, halfW, fracs, force)
	local _, lo, hi, inward = wallInfo(a, w)
	local len = hi - lo
	if len < halfW * 2 + 0.4 then return nil end
	for _, frac in ipairs(fracs) do
		local along = lo + len * frac
		if along - halfW > lo + 0.1 and along + halfW < hi - 0.1 then
			local pos = wallPoint(a, w, along, d / 2 + 0.06, a.floorY)
			local r = math.max(halfW, d / 2)
			local mn = Vector3.new(pos.X - r, a.floorY + 0.3, pos.Z - r)
			local mx = Vector3.new(pos.X + r, a.floorY + h, pos.Z + r)
			if force or (boxFree(mn, mx, nil, a) and not overlapsOurs(mn, mx)) then
				return { pos = pos, inward = inward, outer = wallIsOuter(a, w) }
			end
		end
	end
	return nil
end
if adopted then
	for i = 1, 2 do
		local m = adoptChild(F.Props, "BangLocker" .. i, "Model")
		local panel = m and m:FindFirstChild("LockerPanel")
		if m and panel and panel:IsA("BasePart") then
			local piv = fixAdoptedPivot(m)
			local a = anchorAt(piv.Position) or byName(i == 1 and "StorageCages" or "BoilerRoom") or lower[1]
			table.insert(lockers, { model = m, panel = panel, anchor = a, lastBang = -math.huge, count = 0 })
			table.insert(adoptedNames, m.Name)
			note("BangLocker%d|%s|%.2f,%.2f,%.2f|adopted Studio pose", i, a.name, piv.Position.X, piv.Position.Y, piv.Position.Z)
		end
	end
end
if not adopted then
	local targets = {}
	for _, nm in ipairs({ "StorageCages", "BoilerRoom" }) do
		local a = byName(nm)
		if a then table.insert(targets, a) end
	end
	if #targets == 0 then
		for _, a in ipairs(roomsBySize) do if a.shortLen >= 5.5 and a.sy >= 6.8 then table.insert(targets, a) end end
	end
	for _, a in ipairs(targets) do
		if #lockers >= 2 then break end
		local found
		for pass = 1, 3 do
			for _, w in ipairs(sortedWalls(a)) do
				if pass >= 2 or wallIsOuter(a, w) then
					found = wallSpot(a, w, 1.6, 6.0, 0.85, { 0.3, 0.7, 0.5, 0.2, 0.8, 0.4, 0.6 }, pass == 3)
					if found then break end
				end
			end
			if found then break end
		end
		if found then
			local m, panel = buildLocker("BangLocker" .. tostring(#lockers + 1))
			m:PivotTo(faceDir(found.pos, found.inward))
			groundTo(m, a.floorY)
			table.insert(lockers, { model = m, panel = panel, anchor = a, lastBang = -math.huge, count = 0 })
			note("BangLocker%d|%s|%.2f,%.2f,%.2f|outerWall=%s", #lockers, a.name, found.pos.X, a.floorY, found.pos.Z, tostring(found.outer))
		else
			log("PLACE|BangLocker|%s|no spot even with fallback", a.name)
		end
	end
	if #lockers == 0 then log("PLACE|BangLocker|none (no free wall spot)") end
end

-- appearing dark handprints: Room_SleepingRoom, Room_CorridorSouth, Room_GymJunkRoom (outer walls preferred)
local marks = {}
if adopted then
	for i = 1, 3 do
		local p = adoptChild(F.Marks, "Handprints" .. i, "BasePart")
		if p then
			local fade = {}
			for _, d in ipairs(p:GetDescendants()) do
				if d:IsA("Frame") and (d.Name == "HandPalm" or d.Name == "HandFinger") then
					d.BackgroundTransparency = 1 -- hidden until revealed
					table.insert(fade, { obj = d, prop = "BackgroundTransparency", target = 0.15 })
				end
			end
			local mark = { part = p, fade = fade, shown = false, anchor = anchorAt(p.Position), normal = flatLookOf(p.CFrame), pos = p.Position }
			table.insert(marks, mark)
			table.insert(adoptedNames, p.Name)
			note("Handprints%d|%s|%.2f,%.2f,%.2f|adopted Studio pose|frames %d", i, mark.anchor and mark.anchor.name or "?", p.Position.X, p.Position.Y, p.Position.Z, #fade)
		end
	end
end
if not adopted then
	local targets = {}
	for _, nm in ipairs({ "SleepingRoom", "CorridorSouth", "GymJunkRoom" }) do
		local a = byName(nm)
		if a then table.insert(targets, a) end
	end
	if #targets == 0 then
		for _, a in ipairs(lower) do table.insert(targets, a) end
	end
	for _, a in ipairs(targets) do
		local placedHere = false
		for pass = 1, 3 do
			local force = (pass == 3)
			for _, w in ipairs(sortedWalls(a)) do
				if placedHere then break end
				local _, lo, hi, inward = wallInfo(a, w)
				local len = hi - lo
				if len >= 2.6 and (pass >= 2 or wallIsOuter(a, w)) then
					for _, frac in ipairs({ 0.5, 0.35, 0.65, 0.25, 0.75 }) do
						local along = lo + len * frac
						local y = a.floorY + math.min(4.4, math.max(3.0, a.sy - 3))
						local pos = wallPoint(a, w, along, 0.06, y)
						local mn = pos - Vector3.new(0.3, 0.8, 0.3) + inward * 0.45
						local mx = pos + Vector3.new(0.3, 0.8, 0.3) + inward * 0.45
						if force or (boxFree(mn, mx, nil, a) and not overlapsOurs(mn - Vector3.new(1.5, 0, 1.5), mx + Vector3.new(1.5, 0, 1.5))) then
							local mark = buildMark("Handprints" .. tostring(#marks + 1), "", faceDir(pos, inward), math.min(4.5, len - 0.6), 1.8, true)
							mark.anchor = a
							mark.normal = inward
							mark.pos = pos
							table.insert(marks, mark)
							note("Handprints%d|%s|%.2f,%.2f,%.2f|outerWall=%s%s", #marks, a.name, pos.X, pos.Y, pos.Z, tostring(wallIsOuter(a, w)), force and "|fallback" or "")
							placedHere = true
							break
						end
					end
				end
			end
			if placedHere then break end
		end
	end
	if #marks == 0 then log("PLACE|Handprints|none") end
end

-- silhouette
local figure
do
	local m = adoptChild(F.Figures, "CorridorSilhouette", "Model")
	if m then
		local piv = fixAdoptedPivot(m)
		local a = anchorAt(piv.Position) or (figureSpots[1] and figureSpots[1].anchor) or byName("CorridorSouth") or lower[1]
		-- the Studio pose is spot 1; the runtime far-end spots stay available for relocation after it vanishes
		table.insert(figureSpots, 1, { anchor = a, pos = Vector3.new(piv.Position.X, a.floorY, piv.Position.Z), face = flatLookOf(piv) })
		figure = { model = m, spot = 1, visible = true, nextRelocate = 0, seenAt = nil }
		setFigureVisible(m, true)
		table.insert(adoptedNames, "CorridorSilhouette")
		note("CorridorSilhouette|%s|%.2f,%.2f,%.2f|adopted Studio pose|spots %d", a.name, piv.Position.X, piv.Position.Y, piv.Position.Z, #figureSpots)
	end
end
if adopted then
	-- never build a new figure in adopted mode
elseif #figureSpots > 0 then
	figure = { model = buildSilhouette("CorridorSilhouette"), spot = 1, visible = true, nextRelocate = 0, seenAt = nil }
	local s = figureSpots[1]
	figure.model:PivotTo(faceDir(s.pos, s.face))
	groundTo(figure.model, s.anchor.floorY)
	note("CorridorSilhouette|%s|%.2f,%.2f,%.2f|spots %d", s.anchor.name, s.pos.X, s.anchor.floorY, s.pos.Z, #figureSpots)
else
	-- fallback: place at the end wall anyway (the figure has no collision)
	for _, wnt in ipairs({ { "CorridorSouth", { axis = "Z", sign = -1 } }, { "DeadEnd3", { axis = "X", sign = -1 } }, { "DeadEnd2", { axis = "X", sign = -1 } } }) do
		local sp = endSpot(byName(wnt[1]), wnt[2], 1.0, { 0.5, 0.35, 0.65 }, true)
		if sp then table.insert(figureSpots, sp) end
	end
	if #figureSpots > 0 then log("FALLBACK|CorridorSilhouette|placed at end walls without the clearance check") end
end
if #figureSpots > 0 and not figure and not adopted then
	figure = { model = buildSilhouette("CorridorSilhouette"), spot = 1, visible = true, nextRelocate = 0, seenAt = nil }
	local s = figureSpots[1]
	figure.model:PivotTo(faceDir(s.pos, s.face))
	groundTo(figure.model, s.anchor.floorY)
	note("CorridorSilhouette|%s|%.2f,%.2f,%.2f|spots %d", s.anchor.name, s.pos.X, s.anchor.floorY, s.pos.Z, #figureSpots)
end
if #figureSpots == 0 then
	log("PLACE|CorridorSilhouette|none (no far-end spot)")
end

-- slam emitter up at Room_Stairwell (audio only, zero collision)
local slamEmitter = adoptChild(F.Emitters, "SlamCueEmitter", "BasePart")
if slamEmitter then
	table.insert(adoptedNames, "SlamCueEmitter")
	note("SlamCueEmitter|adopted Studio pose|%.2f,%.2f,%.2f", slamEmitter.Position.X, slamEmitter.Position.Y, slamEmitter.Position.Z)
else
	local sw = byName("Stairwell")
	local pos = sw and Vector3.new(sw.pos.X, sw.floorY + 5.5, sw.pos.Z) or Vector3.new(-41.2, -0.5, 41.95)
	slamEmitter = emitter("SlamCueEmitter", pos)
	note("SlamCueEmitter|%s|%.2f,%.2f,%.2f", sw and sw.name or "fallback", pos.X, pos.Y, pos.Z)
end

root.Parent = Workspace
if adopted then
	log("BAKED|adopted existing Workspace.RacBasementScares|%d props wired in place: %s", #adoptedNames, table.concat(adoptedNames, ", "))
end
if SIM then return end -- bake tool stops here

---------------------------------------------------------------- compliance & placement audit
local function audit(tag)
	local fails = {}
	local counts = { parts = 0, guis = 0, sounds = 0 }
	for _, d in ipairs(root:GetDescendants()) do
		if d:IsA("Light") then table.insert(fails, "Light:" .. d:GetFullName()) end
		if d:IsA("BasePart") then
			counts.parts += 1
			if d.Material == Enum.Material.Neon then table.insert(fails, "Neon:" .. d:GetFullName()) end
		end
		if d:IsA("SurfaceGui") or d:IsA("BillboardGui") then
			counts.guis += 1
			if d.LightInfluence ~= 1 then table.insert(fails, "GuiLightInfluence:" .. d:GetFullName()) end
			if d.AlwaysOnTop then table.insert(fails, "GuiAlwaysOnTop:" .. d:GetFullName()) end
		end
		if d:IsA("Sound") then counts.sounds += 1 end
		if d.Name:lower():find("door", 1, true) then table.insert(fails, "NameHasDoor:" .. d:GetFullName()) end
	end
	if root.Name:lower():find("door", 1, true) then table.insert(fails, "NameHasDoor:root") end
	-- collision: any collidable part of ours inside stair anchors, or in the middle band of a walkway/room
	for _, d in ipairs(root:GetDescendants()) do
		if d:IsA("BasePart") and d.CanCollide then
			local mn, mx = worldAABB(d)
			local c = (mn + mx) / 2
			for _, a in ipairs(stairs) do
				if insideXZ(a, c, 0) and mx.Y > a.floorY - 1 and mn.Y < a.ceilY + 1 then
					table.insert(fails, "CollideInStairs:" .. d:GetFullName() .. "@" .. a.name)
				end
			end
			for _, a in ipairs(lower) do
				if insideXZ(a, c, 0) then
					-- distance from part centre to nearest anchor edge
					local edge = math.min(c.X - a.x0, a.x1 - c.X, c.Z - a.z0, a.z1 - c.Z)
					local limit = math.min(2.0, a.shortLen * 0.3)
					if edge > limit then
						table.insert(fails, ("CollideInWalkway:%s@%s edgeDist %.2f > %.2f"):format(d:GetFullName(), a.name, edge, limit))
					end
				end
			end
		end
	end
	-- grounding of physical props
	if chair then
		local low = lowestY(chair.model)
		if math.abs(low - chair.anchor.floorY) > 0.1 then
			table.insert(fails, ("ChairNotGrounded:%.2f vs floor %.2f"):format(low, chair.anchor.floorY))
		end
	end
	for _, l in ipairs(lockers) do
		local low = lowestY(l.model)
		if math.abs(low - l.anchor.floorY) > 0.1 then
			table.insert(fails, ("LockerNotGrounded:%.2f vs floor %.2f"):format(low, l.anchor.floorY))
		end
	end
	if #fails == 0 then
		log("AUDIT|PASS|%s|parts %d|guis %d|sounds %d|0 lights, 0 Neon, 0 glowing gui, 0 'door' names, 0 blocking collision", tag, counts.parts, counts.guis, counts.sounds)
	else
		for _, f in ipairs(fails) do log("AUDIT|FAIL|%s|%s", tag, f) end
	end
	return #fails == 0
end

---------------------------------------------------------------- pacing director + scare logic
local states = {} -- [player] = state
local BASEMENT_Y = -1.5
-- "footsteps that stop when you stop" only in the mid-basement (RacBasement already has dead-end footsteps)
local MID_ROOMS = { BoilerRoom = true, StorageCages = true, CorridorSouth = true, GymJunkRoom = true }
local GLOBAL_MIN, GLOBAL_MAX = 22, 38

local function getChar(plr)
	local ch = plr.Character
	if not ch then return nil end
	local hrp = ch:FindFirstChild("HumanoidRootPart")
	local hum = ch:FindFirstChildOfClass("Humanoid")
	if not hrp or not hum or hum.Health <= 0 then return nil end
	return ch, hrp, hum
end

local function flatLook(ch, hrp)
	local head = ch:FindFirstChild("Head")
	local lv = (head and head:IsA("BasePart")) and head.CFrame.LookVector or hrp.CFrame.LookVector
	local f = Vector3.new(lv.X, 0, lv.Z)
	if f.Magnitude < 1e-3 then return Vector3.new(0, 0, -1) end
	return f.Unit
end
local function flatDir(from, to)
	local d = Vector3.new(to.X - from.X, 0, to.Z - from.Z)
	if d.Magnitude < 1e-3 then return Vector3.new(0, 0, -1), 0 end
	return d.Unit, d.Magnitude
end
local function eyePos(ch, hrp)
	local head = ch:FindFirstChild("Head")
	return (head and head:IsA("BasePart")) and head.Position or (hrp.Position + Vector3.new(0, 1.5, 0))
end

local function newState()
	return {
		inBasement = false, leftAt = nil, slamDone = false, descended = false,
		nextMajor = os.clock() + 6,
		speed = 0, lastPos = nil,
		steps = nil, -- follower
		nextSteps = os.clock() + rng:NextNumber(12, 25),
		chairSeen = false, chairWasIn = false,
		markNear = {},
		lockerNear = {},
		nextWhisper = os.clock() + rng:NextNumber(40, 70),
	}
end

local function canMajor(st)
	return os.clock() >= st.nextMajor
end
local function spendMajor(st, why, plr)
	local cd = rng:NextNumber(GLOBAL_MIN, GLOBAL_MAX)
	st.nextMajor = os.clock() + cd
	log("TRIGGER|%s|%s|next major in %.0fs", why, plr.Name, cd)
end

local function horizSpeed(st, hrp, dt)
	local p = hrp.Position
	local v = 0
	if st.lastPos and dt > 0 then
		local d = Vector3.new(p.X - st.lastPos.X, 0, p.Z - st.lastPos.Z).Magnitude
		v = d / dt
	end
	st.lastPos = p
	st.speed = st.speed * 0.5 + v * 0.5
	return st.speed
end

-- 1. entry slam
local function tickSlam(plr, st, hrp)
	if st.slamDone then return end
	local here = anchorAt(hrp.Position)
	local reached = (here and (here.short == "FootOfStairs" or here.short == "CorridorNorth"))
	if reached then
		st.slamDone = true
		st.descended = true
		task.delay(0.6, function()
			playAt("Slam", slamEmitter, { Volume = 1.0, Speed = 0.55, Muffle = true, Min = 10, Max = 140 })
			playAt("LowDrone", slamEmitter, { Volume = 0.5, Speed = 0.5, Seconds = 4, Min = 8, Max = 120 })
			log("TRIGGER|EntrySlam|%s|Y %.1f", plr.Name, hrp.Position.Y)
		end)
		st.nextMajor = math.max(st.nextMajor, os.clock() + 12)
	end
end

-- 2. footsteps that stop when you stop
local function stopFollower(st, extra)
	local f = st.steps
	if not f then return end
	st.steps = nil
	task.delay(extra or 0, function()
		if f.sound then f.sound:Stop() end
		if f.part.Parent then f.part:Destroy() end
	end)
end

local function tickSteps(plr, st, hrp, speed, now)
	local f = st.steps
	if f then
		-- follow behind
		local back = -flatLook(plr.Character, hrp)
		local vel = hrp.AssemblyLinearVelocity
		local hv = Vector3.new(vel.X, 0, vel.Z)
		if hv.Magnitude > 1 then back = -hv.Unit end
		local target = hrp.Position + back * f.dist
		f.part.CFrame = f.part.CFrame:Lerp(CFrame.new(target), 0.35)
		if speed < 1.0 then
			log("TRIGGER|FootstepsStop|%s|extra beat then silence", plr.Name)
			stopFollower(st, 0.35)
			st.nextSteps = now + rng:NextNumber(35, 60)
		elseif now - f.started > 9 then
			stopFollower(st, 0)
			st.nextSteps = now + rng:NextNumber(30, 55)
		end
		return
	end
	local hereA = anchorAt(hrp.Position)
	local midOk = hereA ~= nil and MID_ROOMS[hereA.short] == true
	if st.steps == nil and speed > 2.5 and now >= st.nextSteps and midOk then
		if rng:NextNumber() < 0.35 then
			st.nextSteps = now + 6
			return
		end
		local part = emitter("FootstepFollower", hrp.Position)
		local dist = rng:NextNumber(13, 17)
		local snd = playAt("Steps", part, { Volume = 0.32, Speed = 0.85, Looped = true, Min = 4, Max = 40 })
		st.steps = { part = part, sound = snd, dist = dist, started = now }
		st.nextSteps = now + 999
		log("TRIGGER|FootstepsBehind|%s|%.1f studs back", plr.Name, dist)
	end
end

-- 3. silhouette that vanishes when lit
local function tickFigure(plr, st, ch, hrp, now)
	if not figure or not figure.visible then return end
	local fp = figure.model:GetPivot().Position
	local eye = eyePos(ch, hrp)
	local dir, dist = flatDir(eye, fp + Vector3.new(0, 3, 0))
	if dist > 48 or dist < 3 then
		figure.seenAt = nil
		return
	end
	local dot = flatLook(ch, hrp):Dot(dir)
	if dot >= math.cos(math.rad(20)) then
		figure.seenAt = figure.seenAt or now
		if now - figure.seenAt >= 0.38 and canMajor(st) then
			figure.visible = false
			figure.seenAt = nil
			setFigureVisible(figure.model, false)
			local e = emitter("FigureVanishCue", fp + Vector3.new(0, 3, 0))
			playAt("Scrape", e, { Volume = 0.25, Speed = 0.6, Seconds = 2.5, Min = 6, Max = 70 })
			task.delay(4, function() e:Destroy() end)
			spendMajor(st, "SilhouetteVanish", plr)
			figure.nextRelocate = now + rng:NextNumber(75, 120)
		end
	else
		figure.seenAt = nil
	end
end

local function tickFigureRelocate(now)
	if not figure or figure.visible or now < figure.nextRelocate then return end
	if #figureSpots > 1 then
		local n = figure.spot
		while n == figure.spot do n = rng:NextInteger(1, #figureSpots) end
		figure.spot = n
	end
	local s = figureSpots[figure.spot]
	figure.model:PivotTo(faceDir(s.pos, s.face))
	groundTo(figure.model, s.anchor.floorY)
	-- only reappear if nobody is within 30 studs of the new spot
	for _, plr in ipairs(Players:GetPlayers()) do
		local _, hrp = getChar(plr)
		if hrp and (hrp.Position - s.pos).Magnitude < 30 then
			figure.nextRelocate = now + 10
			return
		end
	end
	setFigureVisible(figure.model, true)
	figure.visible = true
	log("MOVE|CorridorSilhouette|%s|%.2f,%.2f,%.2f", s.anchor.name, s.pos.X, s.anchor.floorY, s.pos.Z)
end

-- 4. chair that moves when you look back
local function chairShift(plr, st, hrp)
	local a = chair.anchor
	local w = chair.wall
	local piv = chair.model:GetPivot()
	local cp = piv.Position
	local goal = st.chairLastLookPos or hrp.Position
	-- direction along the wall (perpendicular to the wall normal) toward the player's last spot
	local alongDir = (w.axis == "X") and Vector3.new(0, 0, 1) or Vector3.new(1, 0, 0)
	local toGoal = Vector3.new(goal.X - cp.X, 0, goal.Z - cp.Z)
	local sgn = (toGoal:Dot(alongDir) >= 0) and 1 or -1
	local move = rng:NextNumber(3, 4)
	local hw = 1.0
	local target
	for _, m in ipairs({ move, move * 0.6, -move * 0.6 }) do
		local t = cp + alongDir * (sgn * m)
		-- clamp inside anchor bounds
		t = Vector3.new(math.clamp(t.X, a.x0 + hw + 0.1, a.x1 - hw - 0.1), cp.Y, math.clamp(t.Z, a.z0 + hw + 0.1, a.z1 - hw - 0.1))
		-- keep the same distance from its wall (never drifts into the room centre)
		if w.axis == "X" then
			t = Vector3.new(cp.X, cp.Y, t.Z)
		else
			t = Vector3.new(t.X, cp.Y, cp.Z)
		end
		if (t - cp).Magnitude > 0.8 then
			local mn = Vector3.new(t.X - hw, a.floorY + 0.3, t.Z - hw)
			local mx = Vector3.new(t.X + hw, a.floorY + 3.1, t.Z + hw)
			if boxFree(mn, mx, chair.model, a) and not overlapsOurs(mn, mx, chair.model) then
				target = t
				break
			end
		end
	end
	if not target then
		log("SKIP|ShiftChair|no free spot along wall")
		return false
	end
	local face = flatDir(target, goal)
	chair.model:PivotTo(faceDir(target, face))
	groundTo(chair.model, a.floorY)
	chair.shifts += 1
	local np = chair.model:GetPivot().Position
	log("MOVE|ShiftChair|%s|shift %d|%.2f,%.2f,%.2f -> %.2f,%.2f,%.2f", a.name, chair.shifts, cp.X, cp.Y, cp.Z, np.X, np.Y, np.Z)
	return true
end

local function tickChair(plr, st, ch, hrp, now)
	if not chair or chair.shifts >= 3 then return end
	local a = chair.anchor
	local cp = chair.model:GetPivot().Position
	local inside = insideXZ(a, hrp.Position, 0.5) and math.abs(hrp.Position.Y - a.floorY) < 6
	local dir, dist = flatDir(eyePos(ch, hrp), cp)
	local dot = flatLook(ch, hrp):Dot(dir)
	if inside and dot > 0.55 and dist < 40 then
		st.chairSeen = true
		st.chairLastLookPos = hrp.Position
	end
	local turnedAway = dot < -0.15
	local leftAndBack = (not inside) and st.chairWasIn and dot > 0.2 and dist < 45
	if st.chairSeen and (turnedAway or leftAndBack) and canMajor(st) then
		if chairShift(plr, st, hrp) then
			st.chairSeen = false
			spendMajor(st, ("ShiftChair%d"):format(chair.shifts), plr)
			audit("after chair shift")
		end
	end
	st.chairWasIn = inside
end

-- 5. appearing wall marks
local function tickMarks(plr, st, ch, hrp)
	for _, m in ipairs(marks) do
		if not m.shown then
			local dir, dist = flatDir(hrp.Position, m.pos)
			local dot = flatLook(ch, hrp):Dot(dir)
			local passed = st.markNear[m]
			if not passed and dist < 9 then
				-- walked past: close, and not staring straight at it (it passes beside/behind)
				st.markNear[m] = { stage = 1 }
			elseif passed and passed.stage == 1 and dist > 5 and dot < 0.2 then
				passed.stage = 2 -- moved on / turned away
			elseif passed and passed.stage == 2 and dot > 0.5 and dist < 30 and canMajor(st) then
				revealMark(m)
				spendMajor(st, "WallMarkAppear|" .. m.part.Name, plr)
			end
		end
	end
end

-- 6. banging locker + whispers
local function rattle(l)
	local panel = l.panel
	local base = panel.CFrame
	task.spawn(function()
		local hits = rng:NextInteger(3, 4)
		for i = 1, hits do
			for k = 1, 4 do
				panel.CFrame = base * CFrame.new(rng:NextNumber(-0.05, 0.05), 0, rng:NextNumber(-0.06, 0.02))
				task.wait(0.03)
			end
			panel.CFrame = base
			playAt("LockerHit", panel, { Volume = 0.9, Speed = rng:NextNumber(1.35, 1.6), MaxSeconds = 0.45, Min = 5, Max = 70 })
			task.wait(rng:NextNumber(0.16, 0.28))
		end
		panel.CFrame = base
	end)
end

local function tickLockers(plr, st, hrp, now)
	for _, l in ipairs(lockers) do
		local lp = l.model:GetPivot().Position
		local d = (Vector3.new(hrp.Position.X, 0, hrp.Position.Z) - Vector3.new(lp.X, 0, lp.Z)).Magnitude
		if d < 12 and math.abs(hrp.Position.Y - l.anchor.floorY) < 6 and now - l.lastBang > 90 and l.count < 3 and canMajor(st) then
			l.lastBang = now
			l.count += 1
			rattle(l)
			spendMajor(st, "LockerBang|" .. l.model.Name, plr)
		end
	end
end

local function tickWhisper(plr, st, ch, hrp, now)
	if now < st.nextWhisper then return end
	st.nextWhisper = now + rng:NextNumber(55, 95)
	local here = anchorAt(hrp.Position)
	local best, bestD = nil, math.huge
	for _, a in ipairs(lower) do
		if a ~= here then
			local d = (Vector3.new(a.pos.X, 0, a.pos.Z) - Vector3.new(hrp.Position.X, 0, hrp.Position.Z)).Magnitude
			if d > 10 and d < bestD then best, bestD = a, d end
		end
	end
	if not best then return end
	local e = emitter("WhisperCue", Vector3.new(best.pos.X, best.floorY + 3, best.pos.Z))
	playAt("Murmur", e, { Volume = 0.22, Speed = 0.45, Seconds = 3.5, Muffle = true, Min = 3, Max = 45 })
	task.delay(6, function() e:Destroy() end)
	log("TRIGGER|Whisper|%s|from %s", plr.Name, best.name)
end

---------------------------------------------------------------- main loop
task.spawn(verifySounds)
task.delay(1, function() audit("initial") end)

local last = os.clock()
while true do
	task.wait(0.12)
	local now = os.clock()
	local dt = now - last
	last = now
	local ok, err = pcall(function()
		local seen = {}
		for _, plr in ipairs(Players:GetPlayers()) do
			seen[plr] = true
			local st = states[plr]
			if not st then st = newState(); states[plr] = st end
			local ch, hrp = getChar(plr)
			if ch then
				local y = hrp.Position.Y
				local inB = y < BASEMENT_Y
				if inB and not st.inBasement then
					st.inBasement = true
					if st.leftAt and now - st.leftAt > 30 then
						st.slamDone = false
					end
					st.leftAt = nil
					log("VISIT|enter|%s|Y %.1f", plr.Name, y)
				elseif not inB and st.inBasement then
					st.inBasement = false
					st.leftAt = now
					stopFollower(st, 0)
					log("VISIT|leave|%s", plr.Name)
				end
				if st.inBasement then
					local speed = horizSpeed(st, hrp, dt)
					tickSlam(plr, st, hrp)
					tickSteps(plr, st, hrp, speed, now)
					tickFigure(plr, st, ch, hrp, now)
					tickChair(plr, st, ch, hrp, now)
					tickMarks(plr, st, ch, hrp)
					tickLockers(plr, st, hrp, now)
					tickWhisper(plr, st, ch, hrp, now)
				else
					st.lastPos = nil
				end
			end
		end
		for plr, st in pairs(states) do
			if not seen[plr] then
				stopFollower(st, 0)
				states[plr] = nil
			end
		end
		tickFigureRelocate(now)
	end)
	if not ok then
		log("ERROR|%s", tostring(err))
		task.wait(1)
	end
end
