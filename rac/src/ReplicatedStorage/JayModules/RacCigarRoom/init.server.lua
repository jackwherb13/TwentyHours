-- Script (RunContext Server): ReplicatedStorage/JayModules/RacCigarRoom  (Grok Bot, Dec 17 2026, rev 4)
-- THE TRIAL OF JOE WIRTH (Gabe, Dec 16 2026): "Turn one of the upstairs rooms into a Joe Wirth cigar room with 5 different
-- cigars, 4 of them shiny with diamonds, gold or silver, and the one already in the game is the correct one. Choose it to
-- be allowed to exit the room; choose wrong and you die. Think Monty Python and the Holy Grail."
--
-- What it does (all settings in ./Config, the room in its C.Room block):
--   * builds the chamber in Workspace.RacCigarRoom: brick surround + heavy iron-strapped wood gate (CigarTrialGate) in the
--     brick bay, partitions sealing the annex from the restroom, crimson runner, walnut table, 5 velvet cushions, plaque,
--     4 shiny fake cigars, and moves the real Workspace.JayPickups.Pickup_JoeWirthCigar onto a random cushion.
--   * the baked wood door and the wall between the two rooms are RAC_Tour mesh: the server tags those MeshParts
--     (C.CarveTag + C.CarveAttr hole boxes) and RacCigarRoom.CigarClient cuts each client's copy (server EditableMesh edits
--     never replicate). Invisible collision boxes in the holes are split here so players can walk through.
--   * state machine: idle (gate shut, "Open" prompt) -> entering (gate open) -> locked/narrating (gate slams, bar drops,
--     Bridge-of-Death narration) -> choosing (5 identical "Choose" prompts) -> poorly (smoke, death, reset + reshuffle) |
--     wisely (cigar into the hotbar through _G.JayInventory, gate opens for good).
-- Total-darkness rule: no Neon, no Light objects; the plaque SurfaceGui uses LightInfluence 1, AlwaysOnTop false.
-- No instance name contains "door" (Doors.server.lua adopts anything named like that).
-- rev 4 (Gabe, Dec 17 2026): the gate starts KEY-LOCKED. Sam gives "CigarRoomKey" (+ attribute HasCigarRoomKey) when the
--   first 5 items are turned in; unlocking consumes the key and sets the permanent attribute CigarRoomUnlocked. The sanctum
--   atmosphere is built by buildSanctum.
-- static (Gabe, Dec 17 2026: "make it so that all of your changes are actually in the files of the game and dont just happen
--   whenever the game starts so that i can adjust them when im flying around"): the whole room now ships in the place as
--   Workspace.RacCigarRoom (jay-rojo/src/Workspace/RacCigarRoom.rbxmx, synced by Rojo). When that model is there this
--   script ADOPTS it instead of rebuilding: every part stays where it is in Studio, the 5 cigars are shuffled onto
--   whatever spots CigarCushion1..5 have, and the gate swings round its GateHinge part. Delete the model (or set
--   Config.UseStaticModel = false) and the script builds the room from Config exactly as before.
--   Still done at Play time by necessity: the cut in the RAC_Tour meshes / collision (openHoles + CigarClient), the
--   shuffle, the real cigar move, the trial itself.
-- Output lines: RACCIGAR|...

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

-- cigar screen shake (Grok Bot, Dec 21 2026): optional shared RacScreenShake; the room still works if it is missing
local RacScreenShake = nil
do
	local ok, m = pcall(function()
		return require(ReplicatedStorage:WaitForChild("JayModules", 10):WaitForChild("RacScreenShake", 10))
	end)
	if ok and type(m) == "table" and type(m.Shake) == "function" then
		RacScreenShake = m
	else
		warn("RACCIGAR|WARN|RacScreenShake unavailable, cigar death will not shake the screen: " .. tostring(m))
	end
end
local CollectionService = game:GetService("CollectionService")
local TweenService = game:GetService("TweenService")
local ServerStorage = game:GetService("ServerStorage")
local AssetService = game:GetService("AssetService")

local C = require(script:WaitForChild("Config"))
local KL = C.KeyLock
local R = C.Room
local function log(fmt, ...) print("RACCIGAR|" .. string.format(fmt, ...)) end
if not C.Enabled then log("disabled in Config"); return end

local Modules = script.Parent
local Carve
do
	local closets = Modules:FindFirstChild("RacClosets")
	local mc = closets and closets:FindFirstChild("MeshCarve")
	if mc then
		local ok, m = pcall(require, mc)
		if ok then Carve = m else log("WARN|MeshCarve require failed: %s", tostring(m)) end
	else
		log("WARN|JayModules.RacClosets.MeshCarve not found; wall meshes will not be cut")
	end
end

local remotesFolder = ReplicatedStorage:FindFirstChild("JayRemotes")
if not remotesFolder then
	remotesFolder = Instance.new("Folder")
	remotesFolder.Name = "JayRemotes"
	remotesFolder.Parent = ReplicatedStorage
end
local evt = remotesFolder:FindFirstChild(C.RemoteName)
if not evt then
	evt = Instance.new("RemoteEvent")
	evt.Name = C.RemoteName
	evt.Parent = remotesFolder
end

local old = workspace:FindFirstChild("RacCigarRoom")
-- static: adopt the room that ships in the place (Studio edits are kept); otherwise build it from Config
local STATIC = old ~= nil and C.UseStaticModel ~= false and old:IsA("Model")
local root
if STATIC then
	root = old
	-- runtime-only pieces never belong in the saved model (e.g. a copy pasted from a running game)
	local stale = root:FindFirstChild("CigarColliders")
	if stale then stale:Destroy() end
	for _, n in ipairs({ "TrialState", "RealSlot", "KeyUnlockedBy" }) do root:SetAttribute(n, nil) end
else
	if old then old:Destroy() end
	root = Instance.new("Model")
	root.Name = "RacCigarRoom"
	root.Parent = workspace
end

local FY = R.FloorY
local COL = C.Colors
local M = Enum.Material

---------------------------------------------------------------- helpers
local function part(name, size, cf, color, material, parent, opts)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material or M.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.CanCollide = true
	p.CanTouch = false
	if opts then
		for k, v in pairs(opts) do p[k] = v end
	end
	p.Parent = parent or root
	return p
end
local function boxPart(name, x0, x1, y0, y1, z0, z1, color, material, parent, opts)
	return part(name, Vector3.new(x1 - x0, y1 - y0, z1 - z0), CFrame.new((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2),
		color, material, parent, opts)
end
local function folder(name, parent)
	local existing = STATIC and (parent or root):FindFirstChild(name)
	if existing then return existing end
	local f = Instance.new("Model")
	f.Name = name
	f.Parent = parent or root
	return f
end

local function aabb(p)
	local cf, s = p.CFrame, p.Size
	local r, u, l = cf.RightVector, cf.UpVector, cf.LookVector
	local h = Vector3.new(
		math.abs(r.X) * s.X + math.abs(u.X) * s.Y + math.abs(l.X) * s.Z,
		math.abs(r.Y) * s.X + math.abs(u.Y) * s.Y + math.abs(l.Y) * s.Z,
		math.abs(r.Z) * s.X + math.abs(u.Z) * s.Y + math.abs(l.Z) * s.Z
	) / 2
	return cf.Position - h, cf.Position + h
end
local function modelBounds(m)
	local lo, hi
	local list = {}
	if m:IsA("BasePart") then table.insert(list, m) end
	for _, d in ipairs(m:GetDescendants()) do if d:IsA("BasePart") then table.insert(list, d) end end
	for _, p in ipairs(list) do
		local a, b = aabb(p)
		lo = lo and lo:Min(a) or a
		hi = hi and hi:Max(b) or b
	end
	return lo, hi
end
local function boxOf(c)
	return { lo = Vector3.new(c.x0, c.y0, c.z0), hi = Vector3.new(c.x1, c.y1, c.z1) }
end
local function overlaps(lo, hi, h)
	return hi.X > h.lo.X and lo.X < h.hi.X and hi.Y > h.lo.Y and lo.Y < h.hi.Y and hi.Z > h.lo.Z and lo.Z < h.hi.Z
end
local function inRect(p, r) return p.X >= r.minX and p.X <= r.maxX and p.Z >= r.minZ and p.Z <= r.maxZ end
-- inside the chamber (Main or Annex, or the gap the divider leaves), at least depth studs in from the corridor wall
local function insideChamber(pos, depth)
	if pos.Y < FY - 3 or pos.Y > R.CeilingY + 1 then return false end
	if pos.Z > R.InnerFaceZ - (depth or 0) then return false end
	if inRect(pos, R.Main) or inRect(pos, R.Annex) then return true end
	local d = R.DividerCut
	return pos.X >= d.x0 and pos.X <= d.x1 and pos.Z >= d.z0 and pos.Z <= d.z1
end

local function rootOf(player)
	local ch = player.Character
	local hrp = ch and ch:FindFirstChild("HumanoidRootPart")
	local hum = ch and ch:FindFirstChildOfClass("Humanoid")
	return hrp, hum
end
local function alive(player)
	local hrp, hum = rootOf(player)
	return hrp ~= nil and hum ~= nil and hum.Health > 0, hrp, hum
end
local function playersInside(depth)
	local out = {}
	for _, pl in ipairs(Players:GetPlayers()) do
		local ok, hrp = alive(pl)
		if ok and insideChamber(hrp.Position, depth) then table.insert(out, pl) end
	end
	return out
end
local function send(list, kind, data)
	for _, pl in ipairs(list) do evt:FireClient(pl, kind, data) end
end

local npcs = {}
local function excluded(inst)
	if inst:IsDescendantOf(root) then return true end
	local pickups = workspace:FindFirstChild("JayPickups")
	if pickups and inst:IsDescendantOf(pickups) then return true end
	for _, pl in ipairs(Players:GetPlayers()) do
		if pl.Character and inst:IsDescendantOf(pl.Character) then return true end
	end
	local a = inst.Parent
	while a and a ~= workspace do
		if a:IsA("Model") and a:FindFirstChildOfClass("Humanoid") then npcs[a] = true; return true end
		a = a.Parent
	end
	return false
end

---------------------------------------------------------------- 1. open the two holes in the building
local holes = {
	{ door = 0, kind = "cigarentry", lo = boxOf(R.EntranceCut).lo, hi = boxOf(R.EntranceCut).hi },
	{ door = 0, kind = "cigardivider", lo = boxOf(R.DividerCut).lo, hi = boxOf(R.DividerCut).hi },
}
if R.SouthCut then
	table.insert(holes, { door = 0, kind = "cigarsouth", lo = boxOf(R.SouthCut).lo, hi = boxOf(R.SouthCut).hi })
end
if R.BackCut then -- rb30: the old back wall of the hall
	table.insert(holes, { door = 0, kind = "cigarback", lo = boxOf(R.BackCut).lo, hi = boxOf(R.BackCut).hi })
end
if R.InteriorCut then -- greenwall: the whole main-hall interior (see Config)
	table.insert(holes, { door = 0, kind = "cigarinterior", noPark = true, lo = boxOf(R.InteriorCut).lo, hi = boxOf(R.InteriorCut).hi })
end
if R.EntranceDoorSweep then
	table.insert(holes, { door = 0, kind = "cigarentrysweep", lo = boxOf(R.EntranceDoorSweep).lo, hi = boxOf(R.EntranceDoorSweep).hi })
end
local sweepBox = R.EntranceDoorSweep and boxOf(R.EntranceDoorSweep) or nil
local function encode(list)
	if Carve then return Carve.encode(list) end
	local out = {}
	for _, h in ipairs(list) do
		table.insert(out, string.format("%d,%s,%.3f,%.3f,%.3f,%.3f,%.3f,%.3f", h.door or 0, h.kind,
			h.lo.X, h.lo.Y, h.lo.Z, h.hi.X, h.hi.Y, h.hi.Z))
	end
	return table.concat(out, ";")
end
local CLOSET_TAG, CLOSET_ATTR = "RacClosetCarve", "RacClosetHoles"
-- A MeshPart RacClosets also cuts gets our boxes appended to ITS hole list (one client cut per mesh, never two racing).
local function mergeIntoCloset(mp, list)
	local cur = mp:GetAttribute(CLOSET_ATTR)
	if type(cur) ~= "string" then return end
	if string.find(cur, "cigarentry", 1, true) or string.find(cur, "cigardivider", 1, true) or string.find(cur, "cigarentrysweep", 1, true)
		or string.find(cur, "cigarback", 1, true) then return end
	mp:SetAttribute(CLOSET_ATTR, (cur ~= "" and (cur .. ";") or "") .. encode(list))
end

local carveStats = { tagged = 0, merged = 0, split = 0, off = 0, parked = 0, kept = 0 }
local cutPieces = 0
-- axis-aligned block minus a box -> up to 6 invisible collider pieces
local function splitCollider(p, list)
	local lo, hi = aabb(p)
	local pieces = { { lo = lo, hi = hi } }
	for _, h in ipairs(list) do
		local nextP = {}
		for _, b in ipairs(pieces) do
			if overlaps(b.lo, b.hi, h) then
				local blo, bhi = b.lo, b.hi
				-- slabs outside the hole along X, then Y, then Z
				if blo.X < h.lo.X then table.insert(nextP, { lo = blo, hi = Vector3.new(h.lo.X, bhi.Y, bhi.Z) }) end
				if bhi.X > h.hi.X then table.insert(nextP, { lo = Vector3.new(h.hi.X, blo.Y, blo.Z), hi = bhi }) end
				local x0, x1 = math.max(blo.X, h.lo.X), math.min(bhi.X, h.hi.X)
				if blo.Y < h.lo.Y then table.insert(nextP, { lo = Vector3.new(x0, blo.Y, blo.Z), hi = Vector3.new(x1, h.lo.Y, bhi.Z) }) end
				if bhi.Y > h.hi.Y then table.insert(nextP, { lo = Vector3.new(x0, h.hi.Y, blo.Z), hi = Vector3.new(x1, bhi.Y, bhi.Z) }) end
				local y0, y1 = math.max(blo.Y, h.lo.Y), math.min(bhi.Y, h.hi.Y)
				if blo.Z < h.lo.Z then table.insert(nextP, { lo = Vector3.new(x0, y0, blo.Z), hi = Vector3.new(x1, y1, h.lo.Z) }) end
				if bhi.Z > h.hi.Z then table.insert(nextP, { lo = Vector3.new(x0, y0, h.hi.Z), hi = Vector3.new(x1, y1, bhi.Z) }) end
			else
				table.insert(nextP, b)
			end
		end
		pieces = nextP
	end
	local holder = root:FindFirstChild("CigarColliders") or folder("CigarColliders")
	for _, b in ipairs(pieces) do
		local s = b.hi - b.lo
		if s.X > 0.02 and s.Y > 0.02 and s.Z > 0.02 then
			boxPart("CigarSplitCollider", b.lo.X, b.hi.X, b.lo.Y, b.hi.Y, b.lo.Z, b.hi.Z, p.Color, M.SmoothPlastic, holder,
				{ Transparency = 1, CanQuery = false, CastShadow = false })
			cutPieces += 1
		end
	end
	p:SetAttribute("RacCigarOpened", true)
	p.CanCollide = false
end

local function isAxisAligned(p)
	local r = p.CFrame.RightVector
	return math.abs(r.Y) < 0.001 and (math.abs(r.X) > 0.999 or math.abs(r.Z) > 0.999)
end

local function openHoles()
	local parkFolder = ServerStorage:FindFirstChild("RacCigarParked")
	-- rev 6: restroom fixtures inside the grand hall (whole RAC_Tour child models fully inside ParkBox) go to ServerStorage
	local tour = workspace:FindFirstChild("RAC_Tour")
	-- rb30: the new south bay (BackPark) parks its small map fixtures the same way
	-- wor18: small map fixtures whose whole model lies inside the full-chamber InteriorCut (e.g. the ceiling
	-- rectangle_lights112 at Z 11.3..14.9) are parked too; otherwise the client carve removes every face and
	-- CreateMeshPartAsync rejects the empty result forever.
	for _, pbox in ipairs({ R.ParkBox or false, R.BackPark or false, R.InteriorCut or false }) do
	if tour and pbox then
		local pb = boxOf(pbox)
		for _, mdl in ipairs(tour:GetChildren()) do
			if mdl:IsA("Model") and mdl.Parent == tour and not excluded(mdl) then
				local ok, cf, size = pcall(function() return mdl:GetBoundingBox() end)
				if ok and cf then
					local lo, hi = cf.Position - size / 2, cf.Position + size / 2
					local inside = lo.X >= pb.lo.X and hi.X <= pb.hi.X and lo.Y >= pb.lo.Y and hi.Y <= pb.hi.Y and lo.Z >= pb.lo.Z and hi.Z <= pb.hi.Z
					if inside and math.max(size.X, size.Y, size.Z) <= 7 then
						if not parkFolder then
							parkFolder = Instance.new("Folder")
							parkFolder.Name = "RacCigarParked"
							parkFolder.Parent = ServerStorage
						end
						log("PARKED|grand hall fixture|%s|%.2fx%.2fx%.2f at %.2f,%.2f,%.2f", mdl:GetFullName(), size.X, size.Y, size.Z, cf.Position.X, cf.Position.Y, cf.Position.Z)
						mdl.Parent = parkFolder
						carveStats.parked += 1
					end
				end
			end
		end
	end
	end
	for _, d in ipairs(workspace:GetDescendants()) do
		if d:IsA("BasePart") and not d:IsA("Terrain") and not excluded(d) then
			local lo, hi = aabb(d)
			local list = {}
			for _, h in ipairs(holes) do if overlaps(lo, hi, h) then table.insert(list, h) end end
			if sweepBox and overlaps(lo, hi, sweepBox) then
				local size = hi - lo
				log("SWEEP|%s|%s|%.2fx%.2fx%.2f at %.2f,%.2f,%.2f|collide %s|transp %.2f", d:GetFullName(), d.ClassName, size.X, size.Y, size.Z,
					(lo.X + hi.X) / 2, (lo.Y + hi.Y) / 2, (lo.Z + hi.Z) / 2, tostring(d.CanCollide), d.Transparency)
			end
			if #list > 0 then
				local size = hi - lo
				local invisible = d.Transparency >= 0.95 or d:FindFirstAncestor("_Collision") ~= nil
				if d:IsA("MeshPart") and not invisible then
					-- rev 3: dry-run the cut on the server first; a mesh whose triangles miss every hole is not tagged,
					-- so clients don't spend EditableMesh memory on it (rev 2 tagged 9 meshes, 3 of them untouched).
					local needed = true
					if Carve and not CollectionService:HasTag(d, CLOSET_TAG) then
						local em = Carve.loadMesh(AssetService, d)
						if em then
							local okc, res = pcall(Carve.carveWith, AssetService, em, d, list, false)
							pcall(function() em:Destroy() end)
							if okc and res == "untouched" then
								needed = false
								carveStats.skipped = (carveStats.skipped or 0) + 1
								log("SKIP|untouched by the holes|%s", d:GetFullName())
							end
						end
					end
					if not needed then
						-- nothing of this mesh is inside a hole
					elseif CollectionService:HasTag(d, CLOSET_TAG) then
						mergeIntoCloset(d, list)
						carveStats.merged += 1
					else
						d:SetAttribute(C.CarveAttr, encode(list))
						CollectionService:AddTag(d, C.CarveTag)
						carveStats.tagged += 1
					end
					-- a closet mesh tagged later still gets our holes
					d:GetAttributeChangedSignal(CLOSET_ATTR):Connect(function() mergeIntoCloset(d, list) end)
					if d.CanCollide and math.max(size.X, size.Z) <= 8 then
						d.CanCollide = false
						carveStats.off += 1
					elseif d.CanCollide then
						log("WARN|visible mesh with collision spans a hole: %s (%.0fx%.0fx%.0f)", d:GetFullName(), size.X, size.Y, size.Z)
					end
				elseif d.CanCollide and invisible then
					if d.ClassName == "Part" and d.Shape == Enum.PartType.Block and isAxisAligned(d) then
						splitCollider(d, list)
						carveStats.split += 1
					elseif math.max(size.X, size.Z) <= 8 then
						d:SetAttribute("RacCigarOpened", true)
						d.CanCollide = false
						carveStats.off += 1
					else
						local dv = boxOf(R.DividerCut)
						local thin = math.min(size.X, size.Z) <= 2.5
						-- rb30: a thin upright collision wall standing inside the hall footprint across the old back wall
						local backWall = R.BackCut and overlaps(lo, hi, boxOf(R.BackCut)) and lo.X >= R.Main.minX - 0.8 and hi.X <= 24.8
						if thin and size.Y >= 3 and (overlaps(lo, hi, dv) or backWall) then
							-- rev 3: a thin upright collision wall across the old divider would stop players reaching the table
							d:SetAttribute("RacCigarOpened", true)
							d.CanCollide = false
							carveStats.off += 1
							log("COLLIDER|off|divider|%s|%s %.1fx%.1fx%.1f at %.2f,%.2f,%.2f", d:GetFullName(), d.ClassName, size.X, size.Y, size.Z,
								(lo.X + hi.X) / 2, (lo.Y + hi.Y) / 2, (lo.Z + hi.Z) / 2)
						else
							carveStats.kept += 1
							log("COLLIDER|KEPT|%s|%s %.1fx%.1fx%.1f at %.2f,%.2f,%.2f", d:GetFullName(), d.ClassName, size.X, size.Y, size.Z,
								(lo.X + hi.X) / 2, (lo.Y + hi.Y) / 2, (lo.Z + hi.Z) / 2)
						end
					end
				elseif not invisible and sweepBox and overlaps(lo, hi, sweepBox) and not d:IsA("MeshPart")
					and size.Y >= 3 and size.Y <= 9.5 and math.max(size.X, size.Z) <= 6.5 and math.min(size.X, size.Z) <= 1.6 then
					-- rev 2: a separate door leaf / closer / hinge part standing in the doorway sweep
					if not parkFolder then
						parkFolder = Instance.new("Folder")
						parkFolder.Name = "RacCigarParked"
						parkFolder.Parent = ServerStorage
					end
					log("PARKED|door sweep|%s|%s %.2fx%.2fx%.2f at %.2f,%.2f,%.2f", d:GetFullName(), d.ClassName, size.X, size.Y, size.Z,
						(lo.X + hi.X) / 2, (lo.Y + hi.Y) / 2, (lo.Z + hi.Z) / 2)
					d.Parent = parkFolder
					carveStats.parked += 1
				elseif not invisible and math.max(size.X, size.Y, size.Z) <= 9.5 then
					-- loose visible part standing in a hole (e.g. a separate door leaf): park it
					local lo2, hi2 = lo, hi
					local fully = false
					for _, h in ipairs(list) do
						if not h.noPark and lo2.X >= h.lo.X - 0.3 and hi2.X <= h.hi.X + 0.3 and lo2.Z >= h.lo.Z - 0.3 and hi2.Z <= h.hi.Z + 0.3
							and lo2.Y >= h.lo.Y - 0.3 and hi2.Y <= h.hi.Y + 0.3 then fully = true end -- rb35: Y too
					end
					if fully then
						if not parkFolder then
							parkFolder = Instance.new("Folder")
							parkFolder.Name = "RacCigarParked"
							parkFolder.Parent = ServerStorage
						end
						log("PARKED|%s", d:GetFullName())
						d.Parent = parkFolder
						carveStats.parked += 1
					end
				end
			end
		end
	end
	log("HOLES|meshes tagged %d|merged into RacClosets %d|colliders split %d (%d pieces)|collision off %d|parked %d|kept %d",
		carveStats.tagged, carveStats.merged, carveStats.split, cutPieces, carveStats.off, carveStats.parked, carveStats.kept)
end

---------------------------------------------------------------- 2. architecture: brick surround, partitions, runner
local O = R.Opening
local zIn, zOut = R.InnerFaceZ, R.HallFaceZ
local zMid = (zIn + zOut) / 2
local E = R.EntranceCut
local arch = folder("CigarArchitecture")
local function buildArchitecture()
	local top = math.min(E.y1, R.CeilingY)
	-- brick jambs + header fill the generous cut back to a 4-stud opening
	boxPart("CigarBrickJambWest", E.x0, O.x0 - 0.25, FY, top, zIn, zOut, COL.Brick, M.Brick, arch)
	boxPart("CigarBrickJambEast", O.x1 + 0.25, E.x1, FY, top, zIn, zOut, COL.Brick, M.Brick, arch)
	boxPart("CigarBrickHeader", O.x0 - 0.25, O.x1 + 0.25, O.top + 0.25, top, zIn, zOut, COL.Brick, M.Brick, arch)
	-- warm off-white casing on both faces (matches the hallway pillars), taupe threshold
	for _, side in ipairs({ { "Hall", zOut, zOut + 0.08 }, { "Inner", zIn - 0.08, zIn } }) do
		local n, a, b = side[1], side[2], side[3]
		boxPart("CigarCasingWest" .. n, O.x0 - 0.25, O.x0, FY, O.top + 0.25, a, b, COL.Drywall, M.SmoothPlastic, arch)
		boxPart("CigarCasingEast" .. n, O.x1, O.x1 + 0.25, FY, O.top + 0.25, a, b, COL.Drywall, M.SmoothPlastic, arch)
		boxPart("CigarCasingHead" .. n, O.x0 - 0.25, O.x1 + 0.25, O.top, O.top + 0.25, a, b, COL.Drywall, M.SmoothPlastic, arch)
	end
	boxPart("CigarThreshold", O.x0, O.x1, FY, FY + 0.04, zIn - 0.1, zOut + 0.1, COL.Taupe, M.SmoothPlastic, arch, { CanCollide = false, CanQuery = false })
	-- partitions: drywall core, dark walnut wainscot on the chamber face, taupe cove base on the outer face
	for _, pt in ipairs(R.Partitions) do
		local h = R.CeilingY
		boxPart(pt.name, pt.x0, pt.x1, FY, h, pt.z0, pt.z1, COL.Drywall, M.SmoothPlastic, arch)
		if pt.inner == "minX" then
			boxPart(pt.name .. "Panel", pt.x0 - 0.06, pt.x0, FY, FY + 4.2, pt.z0, pt.z1, COL.Walnut, M.WoodPlanks, arch)
			boxPart(pt.name .. "Base", pt.x1, pt.x1 + 0.05, FY, FY + 0.45, pt.z0, pt.z1, COL.Taupe, M.SmoothPlastic, arch, { CanCollide = false, CanQuery = false })
		elseif pt.inner == "maxZ" then
			boxPart(pt.name .. "Panel", pt.x0, pt.x1, FY, FY + 4.2, pt.z1, pt.z1 + 0.06, COL.Walnut, M.WoodPlanks, arch)
			boxPart(pt.name .. "Base", pt.x0, pt.x1, FY, FY + 0.45, pt.z0 - 0.05, pt.z0, COL.Taupe, M.SmoothPlastic, arch, { CanCollide = false, CanQuery = false })
		end
	end
	-- crimson runner from the gate to the altar
	local cx = (O.x0 + O.x1) / 2
	local z1 = zIn - 0.15
	local z0 = R.Altar.z + C.TableSize.Z / 2 + 0.6
	boxPart("CigarRunner", cx - 1.5, cx + 1.5, FY, FY + 0.05, z0, z1, COL.VelvetDark, M.Fabric, arch, { CanCollide = false, CanQuery = false })
	boxPart("CigarRunnerTrimW", cx - 1.6, cx - 1.5, FY, FY + 0.055, z0, z1, COL.Brass, M.Fabric, arch, { CanCollide = false, CanQuery = false })
	boxPart("CigarRunnerTrimE", cx + 1.5, cx + 1.6, FY, FY + 0.055, z0, z1, COL.Brass, M.Fabric, arch, { CanCollide = false, CanQuery = false })
end

---------------------------------------------------------------- 3. the altar
local altar = folder("CigarAltar")
local slots = {} -- [i] = { top = Vector3 (cushion top centre), anchor = Part, prompt = ProximityPrompt }
-- static: a slot follows its cushion wherever it stands (move CigarCushion3 in Studio and cigar 3 lands there)
local function wireSlot(i, cushion)
	local topCF = cushion.CFrame * CFrame.new(0, cushion.Size.Y / 2 + 0.005, 0)
	local anchor = altar:FindFirstChild("CigarSlot" .. i)
	if not (anchor and anchor:IsA("BasePart")) then
		anchor = part("CigarSlot" .. i, Vector3.new(0.9, 0.5, 1.5), topCF, COL.Velvet, M.SmoothPlastic, altar,
			{ Transparency = 1, CanCollide = false, CanQuery = false, CastShadow = false })
	end
	anchor.CFrame = topCF * CFrame.new(0, anchor.Size.Y / 2, 0)
	local pr = anchor:FindFirstChild("CigarChoose")
	if not (pr and pr:IsA("ProximityPrompt")) then
		pr = Instance.new("ProximityPrompt")
		pr.Name = "CigarChoose"
		pr.Parent = anchor
	end
	pr.ActionText = C.Prompt.ActionText
	pr.ObjectText = C.Prompt.ObjectText
	pr.KeyboardKeyCode = C.Prompt.Key
	pr.MaxActivationDistance = C.Prompt.Distance
	pr.HoldDuration = C.Prompt.Hold
	pr.RequiresLineOfSight = false
	pr.Enabled = false
	slots[i] = { top = topCF.Position, topCF = topCF, anchor = anchor, prompt = pr, index = i }
end
local function buildAltar()
	local A = R.Altar
	local ts = C.TableSize
	local topY = FY + C.TableTopY
	local tcf = CFrame.new(A.x, topY - ts.Y / 2, A.z)
	part("CigarTableTop", ts, tcf, COL.Walnut, M.Wood, altar)
	-- brass edge inlay + apron + legs
	-- rev 3: low altar. Slim 0.25 apron under the 0.28 top; the brass inlay is a band on the apron top so nothing hangs below.
	local under = topY - ts.Y          -- underside of the tabletop
	local apronH = 0.25
	part("CigarTableInlay", Vector3.new(ts.X - 0.5, 0.06, ts.Z - 0.5), CFrame.new(A.x, under - 0.03, A.z), COL.Brass, M.Metal, altar, { Reflectance = 0.15, CanCollide = false, CanQuery = false })
	part("CigarTableApron", Vector3.new(ts.X - 0.6, apronH, ts.Z - 0.6), CFrame.new(A.x, under - apronH / 2, A.z), COL.WalnutDark, M.Wood, altar)
	for _, sx in ipairs({ -1, 1 }) do
		for _, sz in ipairs({ -1, 1 }) do
			local legH = C.TableTopY - ts.Y
			part("CigarTableLeg", Vector3.new(0.5, legH, 0.5),
				CFrame.new(A.x + sx * (ts.X / 2 - 0.5), FY + legH / 2, A.z + sz * (ts.Z / 2 - 0.45)), COL.WalnutDark, M.Wood, altar)
		end
	end
	-- humidor chests: rev 3 moved them BEHIND the table (far side from the gate). At the table ends the right chest
	-- would stand in the old dividing wall (X ~24), and end chests crowd the walk-up to the outer cigars.
	for _, sx in ipairs({ -1, 1 }) do
		local hx = A.x + sx * (ts.X / 2 - 1.6)
		-- rev 3: compact floor chests, ~1.2 studs tall including the lid
		local hh = 1.06
		local hz = A.z - ts.Z / 2 - 0.95
		part("CigarHumidor", Vector3.new(1.4, hh, 1.3), CFrame.new(hx, FY + hh / 2, hz), COL.WalnutDark, M.WoodPlanks, altar)
		part("CigarHumidorLid", Vector3.new(1.5, 0.14, 1.4), CFrame.new(hx, FY + hh + 0.07, hz), COL.Walnut, M.Wood, altar)
		part("CigarHumidorBrass", Vector3.new(0.3, 0.2, 0.05), CFrame.new(hx, FY + hh - 0.35, hz + 0.67), COL.Brass, M.Metal, altar, { Reflectance = 0.2 })
	end
	-- plaque on the gate-facing edge (SurfaceGui obeys the darkness: LightInfluence 1, AlwaysOnTop false)
	local front = A.z + ts.Z / 2
	-- rev 3: plaque scaled to the slim apron (0.22 tall) and centred on it, well above the floor
	local plaque = part("CigarPlaque", Vector3.new(4.2, apronH - 0.03, 0.06), CFrame.new(A.x, under - apronH / 2, front + 0.04), COL.Brass, M.Metal, altar, { Reflectance = 0.1, CanCollide = false, CanQuery = false })
	local sg = Instance.new("SurfaceGui")
	sg.Name = "CigarPlaqueGui"
	sg.Face = Enum.NormalId.Back -- +Z, toward the gate
	sg.LightInfluence = 1
	sg.AlwaysOnTop = false
	sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	sg.PixelsPerStud = 120
	sg.Parent = plaque
	local tl = Instance.new("TextLabel")
	tl.Name = "Text"
	tl.Size = UDim2.fromScale(1, 1)
	tl.BackgroundColor3 = COL.PlaqueBg
	tl.BackgroundTransparency = 0
	tl.BorderSizePixel = 0
	tl.Font = Enum.Font.Antique
	tl.TextScaled = true
	tl.TextColor3 = COL.PlaqueText
	tl.Text = "THE TRIAL OF JOE WIRTH \u{2014} CHOOSE WISELY"
	tl.Parent = sg
	-- five walnut plinths with crimson velvet cushions in a shallow arc
	for i = 1, 5 do
		local k = i - 3
		local x = A.x + k * C.SlotSpacing
		local z = A.z - C.SlotArc * k * k
		local tilt = CFrame.Angles(math.rad(C.CushionTilt or 0), 0, 0) -- +Z edge (toward the gate) dips
		local plinthCF = CFrame.new(x, topY + 0.2, z)
		local cushCF = CFrame.new(x, topY + 0.51, z) * tilt
		part("CigarPlinth" .. i, Vector3.new(1.0, 0.4, 1.7), plinthCF, COL.WalnutDark, M.Wood, altar)
		local cushion = part("CigarCushion" .. i, Vector3.new(0.86, 0.22, 1.5), cushCF, COL.Velvet, M.Fabric, altar)
		wireSlot(i, cushion)
	end
	-- leftwall: turn the whole altar +90 deg about Y (front/+Z edge now faces +X, into the room) and move it to the
	-- left wall, deeper in the hall. Humidors go side by side past the deep (-Z) end, clear of the west wingback chair.
	local L = R.AltarLeftWall
	if L then
		local oldC = Vector3.new(A.x, 0, A.z)
		local turn = CFrame.Angles(0, math.pi / 2, 0)
		local humidors = {}
		for _, d in ipairs(altar:GetChildren()) do
			if d:IsA("BasePart") then
				local rel = d.Position - oldC
				local np = Vector3.new(L.x + rel.Z, d.Position.Y, L.z - rel.X)
				d.CFrame = CFrame.new(np) * turn * (d.CFrame - d.CFrame.Position)
				if d.Name == "CigarHumidor" or d.Name == "CigarHumidorLid" or d.Name == "CigarHumidorBrass" then
					table.insert(humidors, d)
				end
			end
		end
		for _, d in ipairs(humidors) do
			-- undo the turn for the chests and stand them past the deep end, facing the table (+Z)
			local north = d.Position.Z > L.z
			local gc = Vector3.new(L.x - 2.45, 0, north and (L.z + 3.7) or (L.z - 3.7))
			local rel = d.Position - gc
			local back = CFrame.Angles(0, -math.pi / 2, 0)
			local lr = back * rel
			local nx = north and 12.35 or 14.35
			d.CFrame = CFrame.new(nx + lr.X, d.Position.Y, -0.95 + lr.Z) * back * (d.CFrame - d.CFrame.Position)
		end
		for i = 1, 5 do
			local c = altar:FindFirstChild("CigarCushion" .. i)
			if c then wireSlot(i, c) end
		end
	end
end

---------------------------------------------------------------- 4. the four fakes
local fakeModels = {} -- [key] = Model
local function cyl(name, len, dia, zOff, color, mat, refl, parent)
	-- cylinder axis is the part's X; rotate it onto world Z
	return part(name, Vector3.new(len, dia, dia), CFrame.new(0, 0, zOff) * CFrame.Angles(0, math.pi / 2, 0), color, mat, parent,
		{ Shape = Enum.PartType.Cylinder, Reflectance = refl, CanCollide = false, CanQuery = false, CastShadow = false })
end
local function gem(name, pos, size, color, parent)
	return part(name, Vector3.new(size, size, size), CFrame.new(pos) * CFrame.Angles(math.rad(45), math.rad(45), 0), color, M.Glass, parent,
		{ Transparency = 0.12, Reflectance = 0.85, CanCollide = false, CanQuery = false, CastShadow = false })
end
local function ringOfGems(parent, z, count, r, size, color, phase)
	for g = 1, count do
		local a = (g / count) * math.pi * 2 + (phase or 0)
		gem("Diamond", Vector3.new(math.cos(a) * r, math.sin(a) * r, z), size, color, parent)
	end
end
local function buildFake(def)
	local m = Instance.new("Model")
	m.Name = "FakeCigar_" .. def.key
	m.Parent = altar
	local L, Dm = C.CigarLength, C.CigarDiameter
	local body
	if def.key == "SovereignGold" then
		body = cyl("Body", L, Dm, 0, COL.Gold, M.Metal, 0.6, m)
		for _, z in ipairs({ -0.36, -0.12, 0.3 }) do cyl("EmbossedRing", 0.035, Dm + 0.03, z, COL.GoldDeep, M.Metal, 0.75, m) end
		cyl("HeavyBand", 0.13, Dm + 0.045, 0.1, COL.GoldDeep, M.Metal, 0.8, m)
		cyl("Cap", 0.05, Dm - 0.02, -L / 2 - 0.02, COL.Gold, M.Metal, 0.7, m)
	elseif def.key == "DiamondCrown" then
		body = cyl("Body", L, Dm, 0, COL.SilverWhite, M.Metal, 0.7, m)
		ringOfGems(m, -0.3, 7, Dm / 2 + 0.01, 0.05, COL.Diamond, 0)
		ringOfGems(m, -0.05, 7, Dm / 2 + 0.01, 0.05, COL.Diamond, 0.45)
		ringOfGems(m, 0.32, 7, Dm / 2 + 0.01, 0.05, COL.Diamond, 0.2)
		cyl("CrownBand", 0.1, Dm + 0.04, 0.14, COL.Gold, M.Metal, 0.75, m)
		for g = 1, 5 do
			local a = (g / 5) * math.pi * 2
			part("CrownPoint", Vector3.new(0.035, 0.035, 0.09), CFrame.new(math.cos(a) * (Dm / 2 + 0.035), math.sin(a) * (Dm / 2 + 0.035), 0.2),
				COL.Gold, M.Metal, m, { Reflectance = 0.8, CanCollide = false, CanQuery = false, CastShadow = false })
		end
	elseif def.key == "SterlingBaron" then
		body = cyl("Body", L, Dm, 0, COL.Silver, M.Metal, 0.85, m)
		for _, z in ipairs({ -0.4, -0.2, 0.05, 0.28 }) do cyl("FiligreeBand", 0.03, Dm + 0.025, z, COL.Platinum, M.Metal, 0.6, m) end
		cyl("BaronBand", 0.11, Dm + 0.035, 0.16, COL.Platinum, M.Metal, 0.65, m)
	else -- ImperialJeweled
		local seg = L / 6
		for s = 1, 6 do
			local z = -L / 2 + seg * (s - 0.5)
			local p = cyl(s == 1 and "Body" or "Stripe", seg, Dm, z, (s % 2 == 0) and COL.Silver or COL.Gold, M.Metal, 0.7, m)
			if s == 1 then body = p end
		end
		ringOfGems(m, -0.18, 6, Dm / 2 + 0.01, 0.05, COL.Diamond, 0)
		ringOfGems(m, 0.18, 6, Dm / 2 + 0.01, 0.05, COL.Diamond, 0.5)
		gem("JeweledCap", Vector3.new(0, 0, -L / 2 - 0.04), 0.11, COL.Ruby, m)
		gem("CapSapphire", Vector3.new(0, 0, L / 2 + 0.03), 0.08, COL.Sapphire, m)
	end
	m.PrimaryPart = body
	local smoke = Instance.new("ParticleEmitter")
	smoke.Name = "FoulSmoke"
	smoke.Enabled = false
	smoke.Color = ColorSequence.new(COL.Smoke)
	smoke.LightEmission = 0
	smoke.LightInfluence = 1
	smoke.Rate = 45
	smoke.Lifetime = NumberRange.new(1.6, 2.6)
	smoke.Speed = NumberRange.new(0.6, 1.4)
	smoke.SpreadAngle = Vector2.new(35, 35)
	smoke.Size = NumberSequence.new(0.4, 2.6)
	smoke.Transparency = NumberSequence.new(0.35, 1)
	smoke.Parent = body
	fakeModels[def.key] = m
	return m
end

---------------------------------------------------------------- 5. the real cigar
local realModel
local pickupOpen = false -- true once the trial lets the normal Inventory pickup work again (hands were full)
local function suppressPickup()
	if not realModel then return end
	for _, d in ipairs(realModel:GetDescendants()) do
		if d:IsA("ProximityPrompt") then d.Enabled = pickupOpen end
	end
end
local function adoptReal(m)
	realModel = m
	m:SetAttribute("RacTrialLocked", true)
	suppressPickup()
	m.DescendantAdded:Connect(function(d)
		if d:IsA("ProximityPrompt") then
			d.Enabled = pickupOpen
			d:GetPropertyChangedSignal("Enabled"):Connect(function() if d.Enabled ~= pickupOpen then d.Enabled = pickupOpen end end)
		end
	end)
	for _, d in ipairs(m:GetDescendants()) do
		if d:IsA("ProximityPrompt") then
			d:GetPropertyChangedSignal("Enabled"):Connect(function() if d.Enabled ~= pickupOpen then d.Enabled = pickupOpen end end)
		end
	end
	-- Inventory.server.lua finishes wiring (JayPickupReady) on its own schedule; re-assert after it does
	m:GetAttributeChangedSignal("JayPickupReady"):Connect(suppressPickup)
end
local function findReal()
	local pickups = workspace:FindFirstChild("JayPickups") or workspace:WaitForChild("JayPickups", C.RealSearchTimeout)
	local m = pickups and (pickups:FindFirstChild(C.RealModelName) or pickups:WaitForChild(C.RealModelName, C.RealSearchTimeout))
	if not m then
		for _, inst in ipairs(CollectionService:GetTagged("JayPickup")) do
			if inst:GetAttribute("ItemId") == C.RealItemId and inst:IsDescendantOf(workspace) then m = inst; break end
		end
	end
	return m
end
-- a stand-in only if the real pickup is gone (already taken this server, or missing): built by ItemModels
local function standIn()
	local im = Modules:FindFirstChild("ItemModels")
	local ok, m = pcall(function() return require(im).Build(C.RealItemId) end)
	if not ok or not m then return nil end
	m.Name = "TrueCigar_StandIn"
	-- Inventory needs both fields to wire the Take prompt if the winner has full hands.
	m:SetAttribute("ItemId", C.RealItemId)
	CollectionService:AddTag(m, "JayPickup")
	for _, d in ipairs(m:GetDescendants()) do
		if d:IsA("BasePart") then d.Anchored = true; d.CanCollide = false end
	end
	m.Parent = altar
	return m
end

local flatInfo = setmetatable({}, { __mode = "k" }) -- [model] = { c, h } measured once, before it is ever tipped
local function placeOn(m, slot)
	local lo, hi = modelBounds(m)
	if not lo then return end
	local c = (lo + hi) / 2 -- a cigar is symmetric, so its box centre stays its centre when tipped
	local info = flatInfo[m]
	if not info then
		info = { h = hi.Y - lo.Y }
		flatInfo[m] = info
	end
	-- lay the cigar flat (long axis along Z), then tip it with the cushion
	local pivot = m:GetPivot()
	local rot = slot.topCF and (slot.topCF - slot.topCF.Position) or CFrame.identity
	local target = slot.top + (slot.topCF and slot.topCF.UpVector or Vector3.yAxis) * (info.h / 2)
	m:PivotTo(CFrame.new(target) * rot * CFrame.new(c):Inverse() * pivot)
end

---------------------------------------------------------------- 6b. rev 4: the sanctum atmosphere (Gabe, Dec 17 2026:
-- "make the cigar room have way better atmosphere so the player can look around at everything when they are picking the cigar")
-- Dark, flashlight-read set dressing in both the main chamber and the east annex. Every piece hugs a wall, a corner or the
-- ceiling, or stands in the annex lounge; the walk from the gate to the altar and all round the low altar stays clear.
-- Rules: no Neon, no Light objects, no Fire; SurfaceGuis LightInfluence 1 / AlwaysOnTop false; emitters LightEmission 0;
-- no instance name contains "door".
local sanctum = folder("CigarSanctum")
local SN = C.Sanctum
local noHit = { CanCollide = false, CanQuery = false }
local function deco(name, size, cf, color, material, opts, parent)
	local o = { CanCollide = false, CanQuery = false }
	if opts then for k, v in pairs(opts) do o[k] = v end end
	return part(name, size, cf, color, material, parent or sanctum, o)
end
-- local frame on a wall: origin on the wall's inner face at floor level, local -Z pointing INTO the room.
-- side: "W" (west wall, face looks +X), "E" (east wall, looks -X), "S" (south wall, looks +Z), "N" (north wall, looks -Z)
local function wallFrame(side, face, along)
	-- rev 4 fix: local -Z must point INTO the room (the first draft had every frame turned outward, so the trim,
	-- art and shelves were buried in / behind the walls)
	if side == "W" then return CFrame.new(face, FY, along) * CFrame.Angles(0, math.rad(-90), 0) end
	if side == "E" then return CFrame.new(face, FY, along) * CFrame.Angles(0, math.rad(90), 0) end
	if side == "S" then return CFrame.new(along, FY, face) * CFrame.Angles(0, math.rad(180), 0) end
	return CFrame.new(along, FY, face)
end
-- a box placed in a wall frame: u = along the wall, y = above the floor, d = depth out from the wall into the room
local function wbox(name, wf, u, y, d, su, sy, sd, color, material, opts, parent)
	return deco(name, Vector3.new(su, sy, sd), wf * CFrame.new(u, y, -d), color, material, opts, parent)
end
local function surfaceText(p, face, name, text, bg, fg, font, transparency)
	local sg = Instance.new("SurfaceGui")
	sg.Name = name
	sg.Face = face
	sg.LightInfluence = 1
	sg.AlwaysOnTop = false
	sg.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	sg.PixelsPerStud = 90
	sg.Parent = p
	local tl = Instance.new("TextLabel")
	tl.Name = "Text"
	tl.Size = UDim2.fromScale(1, 1)
	tl.BackgroundColor3 = bg
	tl.BackgroundTransparency = transparency or 0
	tl.BorderSizePixel = 0
	tl.Font = font or Enum.Font.Antique
	tl.TextScaled = true
	tl.TextWrapped = true
	tl.TextColor3 = fg
	tl.Text = text
	tl.Parent = sg
	return sg
end
local FRONT = Enum.NormalId.Front -- local -Z = into the room for every wall frame

-- gilt-framed plaque / portrait / label hung on a wall. kind: "plaque" | "portrait" | "label" | "tally"
local function wallArt(wf, u, y, w, h, kind, text, name)
	local frameCol = COL.GoldDeep
	wbox(name .. "Frame", wf, u, y, 0.05, w + 0.36, h + 0.36, 0.1, frameCol, M.Metal, { Reflectance = 0.18 })
	wbox(name .. "FrameInner", wf, u, y, 0.1, w + 0.12, h + 0.12, 0.04, COL.Brass, M.Metal, { Reflectance = 0.25 })
	local bg = SN.PlaqueBg or COL.PlaqueBg
	local fg = COL.PlaqueText
	if kind == "portrait" then bg = SN.PortraitBg end
	if kind == "label" then bg = SN.Parchment; fg = SN.ParchmentInk end
	local face = wbox(name, wf, u, y, 0.13, w, h, 0.03, bg, kind == "label" and M.SmoothPlastic or M.Wood, { Reflectance = 0.02 })
	surfaceText(face, FRONT, name .. "Gui", text, bg, fg, kind == "label" and Enum.Font.Antique or Enum.Font.Antique)
	if kind == "portrait" then
		-- a somber bust: dark coat shoulders, pale aged face, shadowed eyes; painted, not lit
		local bust = wf * CFrame.new(u, y, -0.15)
		deco(name .. "Coat", Vector3.new(w * 0.62, h * 0.34, 0.02), bust * CFrame.new(0, -h * 0.3, 0), SN.Ebony, M.Fabric)
		deco(name .. "Collar", Vector3.new(w * 0.22, h * 0.08, 0.02), bust * CFrame.new(0, -h * 0.12, -0.005), SN.Parchment, M.Fabric)
		deco(name .. "Face", Vector3.new(w * 0.3, h * 0.36, 0.02), bust * CFrame.new(0, h * 0.08, -0.005), Color3.fromRGB(168, 146, 112), M.SmoothPlastic)
		deco(name .. "Hair", Vector3.new(w * 0.36, h * 0.12, 0.02), bust * CFrame.new(0, h * 0.28, -0.008), SN.Ebony, M.Fabric)
		for _, sx in ipairs({ -1, 1 }) do
			deco(name .. "Eye", Vector3.new(w * 0.06, h * 0.035, 0.02), bust * CFrame.new(sx * w * 0.07, h * 0.1, -0.012), SN.Char, M.SmoothPlastic)
		end
		deco(name .. "Mouth", Vector3.new(w * 0.1, h * 0.02, 0.02), bust * CFrame.new(0, -h * 0.03, -0.012), Color3.fromRGB(96, 60, 48), M.SmoothPlastic)
		-- caption strip under the bust
		local cap = deco(name .. "Caption", Vector3.new(w * 0.8, h * 0.12, 0.02), bust * CFrame.new(0, -h * 0.42, -0.012), COL.Brass, M.Metal, { Reflectance = 0.2 })
		surfaceText(cap, FRONT, name .. "CaptionGui", text, COL.Brass, SN.Ebony, Enum.Font.Antique)
	end
	-- corner studs on the gilt frame
	for _, sx in ipairs({ -1, 1 }) do
		for _, sy in ipairs({ -1, 1 }) do
			wbox(name .. "Stud", wf, u + sx * (w / 2 + 0.1), y + sy * (h / 2 + 0.1), 0.12, 0.1, 0.1, 0.04, COL.Gold, M.Metal, { Reflectance = 0.3 })
		end
	end
end

-- ---------- architectural trim ----------
-- walls: { side, inner face coordinate, along0, along1, gaps = { {a0, a1}, ... } }
local walls = {
	{ "W", R.Main.minX, R.Main.minZ, R.InnerFaceZ },
	{ "S", R.Main.minZ, R.Main.minX, 24.0 },
	{ "N", R.InnerFaceZ, R.Main.minX, R.Annex.maxX, gaps = { { O.x0 - 0.35, O.x1 + 0.35 } } },
	{ "E", 24.0, R.Main.minZ, 19.2 },                   -- main room east wall, south of the annex
	{ "S", 19.8, 24.0, R.Annex.maxX, partition = true }, -- annex south partition (inner face)
	{ "E", R.Annex.maxX, 19.8, R.InnerFaceZ, partition = true }, -- annex east partition (inner face)
}
local function segments(a0, a1, gaps)
	local segs = { { a0, a1 } }
	for _, g in ipairs(gaps or {}) do
		local next_ = {}
		for _, s in ipairs(segs) do
			if g[2] <= s[1] or g[1] >= s[2] then
				table.insert(next_, s)
			else
				if g[1] > s[1] then table.insert(next_, { s[1], g[1] }) end
				if g[2] < s[2] then table.insert(next_, { g[2], s[2] }) end
			end
		end
		segs = next_
	end
	return segs
end
local function buildTrim()
	local CY = R.CeilingY
	for wi, w in ipairs(walls) do
		local side, face = w[1], w[2]
		for si, sg in ipairs(segments(w[3], w[4], w.gaps)) do
			local a0, a1 = sg[1] + 0.02, sg[2] - 0.02
			local len = a1 - a0
			if len > 0.3 then
				local mid = (a0 + a1) / 2
				local wf = wallFrame(side, face, mid)
				local tag = side .. wi .. "_" .. si
				-- the partitions already carry a walnut panel; the building walls get full wainscot
				if not w.partition then
					wbox("SanctumWainscot" .. tag, wf, 0, 2.0, 0.04, len, 3.9, 0.08, SN.Mahogany, M.Wood, { Reflectance = 0.03 })
					-- recessed panel mouldings
					local n = math.max(1, math.floor(len / 3.2))
					local pw = len / n
					for k = 1, n do
						local u = -len / 2 + (k - 0.5) * pw
						wbox("SanctumPanelInset" .. tag, wf, u, 2.05, 0.085, pw - 0.7, 2.9, 0.02, SN.MahoganyDark, M.Wood)
						wbox("SanctumPanelField" .. tag, wf, u, 2.05, 0.095, pw - 1.0, 2.6, 0.015, SN.Mahogany, M.WoodPlanks, { Reflectance = 0.04 })
					end
					wbox("SanctumBaseboard" .. tag, wf, 0, 0.3, 0.06, len, 0.6, 0.12, SN.Ebony, M.Wood)
					-- rev 6: upper wall between the chair rail and the crown, so no bare map paint shows anywhere
					local uy0, uy1 = 4.16, CY - FY - 1.1
					wbox("SanctumUpperWall" .. tag, wf, 0, (uy0 + uy1) / 2, 0.02, len, uy1 - uy0, 0.03, SN.OxbloodDark, M.Fabric)
					for k = 1, n do
						local u = -len / 2 + (k - 0.5) * pw
						wbox("SanctumUpperPanel" .. tag, wf, u, (uy0 + uy1) / 2, 0.04, pw - 0.6, uy1 - uy0 - 0.7, 0.012, SN.Oxblood, M.Fabric)
						wbox("SanctumUpperPanelBead" .. tag, wf, u, uy1 - 0.3, 0.05, pw - 0.6, 0.04, 0.01, COL.Brass, M.Metal, { Reflectance = 0.25 })
					end
				end
				wbox("SanctumChairRail" .. tag, wf, 0, 4.05, 0.07, len, 0.22, 0.14, SN.MahoganyDark, M.Wood, { Reflectance = 0.05 })
				wbox("SanctumChairRailBrass" .. tag, wf, 0, 4.17, 0.145, len, 0.04, 0.01, COL.Brass, M.Metal, { Reflectance = 0.3 })
				-- crown molding: two steps + a brass bead, just under the ceiling
				wbox("SanctumCrownLow" .. tag, wf, 0, CY - FY - 0.95, 0.08, len, 0.3, 0.16, SN.MahoganyDark, M.Wood)
				wbox("SanctumCrownHigh" .. tag, wf, 0, CY - FY - 0.45, 0.13, len, 0.7, 0.26, SN.Mahogany, M.Wood, { Reflectance = 0.03 })
				wbox("SanctumCrownBead" .. tag, wf, 0, CY - FY - 0.8, 0.165, len, 0.05, 0.012, COL.Brass, M.Metal, { Reflectance = 0.3 })
			end
		end
	end
end

-- fluted pilaster standing against a wall / in a corner. wf: wall frame; u along the wall
local function pilaster(wf, u, name, depth, width)
	depth = depth or 0.55
	local pw0 = width or 1.1
	local h = R.CeilingY - FY
	local g = folder(name, sanctum)
	wbox("Shaft", wf, u, h / 2, depth / 2, pw0, h - 1.0, depth, SN.MahoganyDark, M.Wood, { CanCollide = true, CanQuery = true, Reflectance = 0.04 }, g)
	for _, fu in ipairs({ -0.27 * pw0, 0, 0.27 * pw0 }) do
		wbox("Flute", wf, u + fu, h / 2, depth + 0.005, 0.08, h - 2.2, 0.01, SN.Ebony, M.Wood, nil, g)
	end
	wbox("Plinth", wf, u, 0.45, depth / 2 + 0.08, pw0 + 0.35, 0.9, depth + 0.16, SN.Ebony, M.Slate, { CanCollide = true, CanQuery = true, Reflectance = 0.08 }, g)
	wbox("Capital", wf, u, h - 0.75, depth / 2 + 0.1, pw0 + 0.4, 0.5, depth + 0.2, SN.Mahogany, M.Wood, { Reflectance = 0.05 }, g)
	wbox("CapitalBrass", wf, u, h - 1.02, depth / 2 + 0.11, pw0 + 0.2, 0.06, depth + 0.22, COL.Brass, M.Metal, { Reflectance = 0.3 }, g)
	wbox("Abacus", wf, u, h - 0.3, depth / 2 + 0.14, pw0 + 0.55, 0.4, depth + 0.28, SN.MahoganyDark, M.Wood, nil, g)
	return g
end
local function buildPilasters()
	local m = R.Main
	-- rev 6 grand hall: a colonnade of fluted pilasters down both long walls
	pilaster(wallFrame("W", m.minX, m.minZ + 0.7), 0, "SanctumPilasterSouthWest")
	for i, z in ipairs({ 6.4, 12.1, 18.3 }) do pilaster(wallFrame("W", m.minX, z), 0, "SanctumColonnadeWest" .. i) end
	-- rb30: the colonnade carries on into the new south bay (the wide pair at Z 0.63 marks where the old back wall stood
	-- and boxes in the RAC locker end unit that pokes ~0.6 through the east wall at Z 0.0..1.25)
	pilaster(wallFrame("W", m.minX, -4.6), 0, "SanctumColonnadeWestSouth1")
	pilaster(wallFrame("W", m.minX, 0.63), 0, "SanctumColonnadeWestSouth2", 0.8, 1.5)
	pilaster(wallFrame("E", 24.0, -4.6), 0, "SanctumColonnadeEastSouth1")
	pilaster(wallFrame("E", 24.0, 0.63), 0, "SanctumColonnadeEastSouth2", 0.8, 1.5)
	pilaster(wallFrame("W", m.minX, R.InnerFaceZ - 0.7), 0, "SanctumPilasterNorthWest")
	pilaster(wallFrame("E", 24.0, m.minZ + 0.7), 0, "SanctumPilasterSouthEastInner")
	pilaster(wallFrame("E", 24.0, 8.0), 0, "SanctumColonnadeEast1")
	-- a wider column boxes in the RAC locker unit that sticks ~0.6 out of the east wall at Z 13.4..14.65
	pilaster(wallFrame("E", 24.0, 14.03), 0, "SanctumColonnadeEast2", 0.8, 1.5)
	-- framing the passage into the east annex (the divider opening runs Z 19.9..32.55)
	pilaster(wallFrame("S", 19.8, 24.75), 0, "SanctumPilasterAnnexPassageSouth")
	pilaster(wallFrame("N", R.InnerFaceZ, 24.7), 0, "SanctumPilasterAnnexPassageNorth") -- rev 4: clear of the walkway box (X <= 23.5)
	-- annex corners
	pilaster(wallFrame("E", R.Annex.maxX, 20.55), 0, "SanctumPilasterAnnexSouthEast")
	pilaster(wallFrame("E", R.Annex.maxX, R.InnerFaceZ - 0.7), 0, "SanctumPilasterAnnexNorthEast")
end

local function buildCeiling()
	local CY = R.CeilingY
	local beamY = CY - 0.32
	local m = R.Main
	local function beam(name, x0, x1, z0, z1)
		deco(name, Vector3.new(x1 - x0, 0.6, z1 - z0), CFrame.new((x0 + x1) / 2, beamY, (z0 + z1) / 2), SN.MahoganyDark, M.Wood, { Reflectance = 0.03 })
		deco(name .. "Bead", Vector3.new(x1 - x0 + 0.02, 0.06, z1 - z0 + 0.02), CFrame.new((x0 + x1) / 2, beamY - 0.3, (z0 + z1) / 2), COL.Brass, M.Metal, { Reflectance = 0.25 })
	end
	-- rev 6 grand hall: a deep coffer grid over the whole main hall with a brass boss at every crossing
	local bx = { 14.2, 17.8, 21.4 }
	local bz = { -4.6, 0.63, 6.0, 11.0, 16.0, 21.0, 26.0 } -- rb30: two more beams over the new south bay
	for _, x in ipairs(bx) do beam("SanctumBeamZ", x - 0.3, x + 0.3, m.minZ + 0.1, R.InnerFaceZ - 0.1) end
	for _, z in ipairs(bz) do beam("SanctumBeamX", m.minX + 0.1, 24.0, z - 0.3, z + 0.3) end
	for _, x in ipairs(bx) do
		for _, z in ipairs(bz) do
			deco("SanctumCofferBoss", Vector3.new(0.7, 0.14, 0.7), CFrame.new(x, beamY - 0.37, z), COL.Brass, M.Metal, { Reflectance = 0.25 })
		end
	end
	-- annex coffers
	beam("SanctumAnnexBeamZ", 28.9, 29.5, 19.9, R.InnerFaceZ - 0.1)
	for _, z in ipairs({ 24.0, 29.0 }) do beam("SanctumAnnexBeamX", 24.8, R.Annex.maxX - 0.1, z - 0.3, z + 0.3) end
	-- coffered panels: darker recessed fields with a mahogany bead, between the beams
	for _, xc in ipairs({ { 12.5, 2.6 }, { 16.0, 2.6 }, { 19.6, 2.6 }, { 22.7, 1.8 } }) do
		-- rb30: bays between the beams; the south end gets three bays (back wall..-4.6, -4.6..0.63, 0.63..6.0)
		for _, zb in ipairs({ { -7.3, 4.4 }, { -1.985, 4.2 }, { 3.315, 4.4 }, { 8.5, 3.8 }, { 13.5, 3.8 }, { 18.5, 3.8 }, { 23.5, 3.8 } }) do
			local z, dz = zb[1], zb[2]
			deco("SanctumCofferInset", Vector3.new(xc[2], 0.05, dz), CFrame.new(xc[1], CY - 0.03, z), SN.Ebony, M.Wood)
			deco("SanctumCofferInsetBead", Vector3.new(xc[2] - 0.5, 0.04, dz - 0.5), CFrame.new(xc[1], CY - 0.075, z), SN.MahoganyDark, M.Wood)
		end
	end
end

local function carpetStrip(name, x0, x1, z0, z1)
	deco(name, Vector3.new(x1 - x0, 0.04, z1 - z0), CFrame.new((x0 + x1) / 2, FY + 0.02, (z0 + z1) / 2), SN.Crimson, M.Fabric)
	-- gold woven borders
	deco(name .. "BorderW", Vector3.new(0.18, 0.045, z1 - z0), CFrame.new(x0 + 0.2, FY + 0.022, (z0 + z1) / 2), COL.GoldDeep, M.Fabric)
	deco(name .. "BorderE", Vector3.new(0.18, 0.045, z1 - z0), CFrame.new(x1 - 0.2, FY + 0.022, (z0 + z1) / 2), COL.GoldDeep, M.Fabric)
end
local function buildCarpets()
	local A = R.Altar
	local ts = C.TableSize
	local m = R.Main
	-- rev 6: dark parquet over the whole main hall (the old restroom tiles disappear under it)
	deco("SanctumParquet", Vector3.new(24.0 - m.minX, 0.02, R.InnerFaceZ - 0.1 - m.minZ), CFrame.new((m.minX + 24.0) / 2, FY + 0.01, (m.minZ + R.InnerFaceZ - 0.1) / 2), SN.MahoganyDark, M.WoodPlanks, { Reflectance = 0.04 })
	-- the ceremonial aisle: from behind the altar all the way down the hall to the hearth
	carpetStrip("SanctumRunnerSouth", A.x - 1.6, A.x + 1.6, m.minZ + 1.85, A.z - ts.Z / 2 - 1.0)
	for _, z in ipairs({ -4.6, 0.63, 6.0, 11.0, 16.0, 21.0 }) do -- rb30: + two in the new south bay
		deco("SanctumRunnerMedallion", Vector3.new(1.2, 0.046, 1.2), CFrame.new(A.x, FY + 0.023, z) * CFrame.Angles(0, math.rad(45), 0), COL.GoldDeep, M.Fabric)
		deco("SanctumRunnerMedallionCore", Vector3.new(0.7, 0.048, 0.7), CFrame.new(A.x, FY + 0.024, z) * CFrame.Angles(0, math.rad(45), 0), SN.OxbloodDark, M.Fabric)
	end
	-- runner across the annex passage
	local zc = 22.4
	deco("SanctumRunnerEast", Vector3.new(31.6 - 20.4, 0.04, 2.6), CFrame.new((20.4 + 31.6) / 2, FY + 0.02, zc), SN.Crimson, M.Fabric)
	deco("SanctumRunnerEastBorderN", Vector3.new(31.6 - 20.4, 0.045, 0.18), CFrame.new((20.4 + 31.6) / 2, FY + 0.022, zc + 1.1), COL.GoldDeep, M.Fabric)
	deco("SanctumRunnerEastBorderS", Vector3.new(31.6 - 20.4, 0.045, 0.18), CFrame.new((20.4 + 31.6) / 2, FY + 0.022, zc - 1.1), COL.GoldDeep, M.Fabric)
	-- the existing gate runner gets gold medallions too
	for _, z in ipairs({ 29.4, 31.4 }) do
		deco("SanctumRunnerMedallion", Vector3.new(1.0, 0.058, 1.0), CFrame.new(A.x, FY + 0.028, z) * CFrame.Angles(0, math.rad(45), 0), COL.GoldDeep, M.Fabric)
	end
	-- lounge rug under the armchairs
	deco("SanctumLoungeRug", Vector3.new(6.4, 0.035, 8.4), CFrame.new(29.4, FY + 0.018, 26.0), SN.OxbloodDark, M.Fabric)
	deco("SanctumLoungeRugBorder", Vector3.new(6.0, 0.037, 8.0), CFrame.new(29.4, FY + 0.019, 26.0), SN.Crimson, M.Fabric)
	deco("SanctumLoungeRugField", Vector3.new(5.4, 0.039, 7.4), CFrame.new(29.4, FY + 0.02, 26.0), SN.OxbloodDark, M.Fabric)
end

-- ---------- cigar library shelves / glass-front humidor cabinets ----------

local function cigarBox(cf, name, bandCol)
	deco(name, Vector3.new(1.1, 0.42, 0.8), cf, SN.Cedar, M.WoodPlanks, { Reflectance = 0.05 })
	deco(name .. "Lid", Vector3.new(1.14, 0.06, 0.84), cf * CFrame.new(0, 0.23, 0), SN.CedarDark, M.Wood)
	deco(name .. "Band", Vector3.new(1.12, 0.14, 0.82), cf * CFrame.new(0, 0.02, 0), bandCol or COL.Velvet, M.SmoothPlastic)
	deco(name .. "Seal", Vector3.new(0.2, 0.2, 0.02), cf * CFrame.new(0, 0.02, 0.42), COL.Gold, M.Metal, { Reflectance = 0.3 })
end
local function bundle(cf, name)
	for k = -1, 1 do
		deco(name, Vector3.new(0.9, 0.13, 0.13), cf * CFrame.new(0, 0, k * 0.14) * CFrame.Angles(0, math.rad(90), 0), Color3.fromRGB(92, 56, 30), M.Wood, { Shape = Enum.PartType.Cylinder })
	end
	deco(name .. "Ribbon", Vector3.new(0.12, 0.42, 0.46), cf, COL.GoldDeep, M.Fabric)
end
local function hygrometer(cf, name)
	local d = deco(name, Vector3.new(0.08, 0.5, 0.5), cf * CFrame.Angles(0, math.rad(90), 0), COL.Brass, M.Metal, { Shape = Enum.PartType.Cylinder, Reflectance = 0.3 })
	deco(name .. "Dial", Vector3.new(0.02, 0.38, 0.38), cf * CFrame.new(0, 0, -0.05) * CFrame.Angles(0, math.rad(90), 0), SN.Parchment, M.SmoothPlastic, { Shape = Enum.PartType.Cylinder })
	deco(name .. "Needle", Vector3.new(0.02, 0.16, 0.025), cf * CFrame.new(0, 0.05, -0.065) * CFrame.Angles(0, 0, math.rad(30)), SN.Char, M.SmoothPlastic)
	return d
end
local function decanter(cf, name, liquid)
	deco(name, Vector3.new(0.42, 0.62, 0.42), cf * CFrame.new(0, 0.31, 0), Color3.fromRGB(200, 214, 220), M.Glass, { Reflectance = 0.25, Transparency = 0.35 })
	deco(name .. "Liquid", Vector3.new(0.34, 0.34, 0.34), cf * CFrame.new(0, 0.19, 0), liquid or SN.Whiskey, M.Glass, { Reflectance = 0.2, Transparency = 0.15 })
	deco(name .. "Neck", Vector3.new(0.16, 0.22, 0.16), cf * CFrame.new(0, 0.72, 0), Color3.fromRGB(200, 214, 220), M.Glass, { Reflectance = 0.25, Transparency = 0.35 })
	deco(name .. "Stopper", Vector3.new(0.24, 0.2, 0.24), cf * CFrame.new(0, 0.9, 0), Color3.fromRGB(210, 222, 228), M.Glass, { Reflectance = 0.3, Transparency = 0.2 })
end
-- shelf against a wall. wf wall frame, u centre along wall, width, height. Glass-front humidor cabinet look.
local function shelf(wf, u, width, name, seed, tall)
	local H = tall or 7.4
	local D = 1.15
	local g = folder(name, sanctum)
	wbox("Back", wf, u, H / 2, 0.05, width, H, 0.08, SN.Ebony, M.Wood, nil, g)
	for _, s in ipairs({ -1, 1 }) do
		wbox("Side", wf, u + s * (width / 2 - 0.07), H / 2, D / 2, 0.14, H, D, SN.MahoganyDark, M.Wood, { CanCollide = true, CanQuery = true, Reflectance = 0.04 }, g)
	end
	wbox("Top", wf, u, H + 0.1, D / 2 + 0.06, width + 0.3, 0.2, D + 0.12, SN.Mahogany, M.Wood, { Reflectance = 0.05 }, g)
	wbox("TopBead", wf, u, H + 0.22, D / 2 + 0.1, width + 0.36, 0.06, D + 0.2, COL.Brass, M.Metal, { Reflectance = 0.25 }, g)
	wbox("Crown", wf, u, H + 0.4, D / 2, width + 0.2, 0.3, D, SN.MahoganyDark, M.Wood, nil, g)
	wbox("Plinth", wf, u, 0.25, D / 2 + 0.04, width + 0.12, 0.5, D + 0.08, SN.Ebony, M.Wood, { CanCollide = true, CanQuery = true }, g)
	local shelves = { 0.5, 2.2, 3.9, 5.6, 7.3 }
	for k, y in ipairs(shelves) do
		wbox("Board", wf, u, y, D / 2, width - 0.14, 0.1, D - 0.05, SN.Mahogany, M.Wood, { Reflectance = 0.06 }, g)
	end
	-- contents per shelf row, varied by seed
	local cols = math.max(2, math.floor((width - 0.4) / 1.35))
	for row = 1, 4 do
		local y = shelves[row] + 0.05
		for c = 1, cols do
			local cu = -(cols - 1) * 1.35 / 2 + (c - 1) * 1.35
			local kind = (row + c + (seed or 0)) % 4
			local base = wf * CFrame.new(u + cu, y, -D / 2 - 0.02)
			if kind == 0 then
				cigarBox(base * CFrame.new(0, 0.21, 0), "SanctumShelfBox", (c % 2 == 0) and COL.Velvet or SN.Oxblood)
			elseif kind == 1 then
				bundle(base * CFrame.new(0, 0.2, 0), "SanctumShelfBundle")
			elseif kind == 2 then
				decanter(base * CFrame.new(-0.25, 0, 0), "SanctumShelfDecanter", (row % 2 == 0) and SN.Whiskey or Color3.fromRGB(92, 30, 24))
				hygrometer(base * CFrame.new(0.42, 0.3, 0.2), "SanctumShelfHygrometer")
			else
				cigarBox(base * CFrame.new(0, 0.21, 0), "SanctumShelfBox", COL.GoldDeep)
				deco("SanctumShelfBoxStack", Vector3.new(0.9, 0.34, 0.66), base * CFrame.new(0.04, 0.64, 0.02), SN.CedarDark, M.WoodPlanks)
			end
		end
	end
	-- glass front with brass muntins (transparent glass: catches the flashlight as a sheen)
	wbox("Glass", wf, u, (0.5 + H) / 2 + 0.0, D + 0.01, width - 0.1, H - 0.5, 0.04, Color3.fromRGB(190, 206, 212), M.Glass, { Transparency = 0.72, Reflectance = 0.3 }, g)
	for c = 0, cols do
		local cu = -width / 2 + 0.07 + c * (width - 0.14) / cols
		wbox("Muntin", wf, u + cu, H / 2 + 0.25, D + 0.035, 0.06, H - 0.5, 0.03, COL.Brass, M.Metal, { Reflectance = 0.3 }, g)
	end
	for _, y in ipairs({ 2.2, 3.9, 5.6 }) do
		wbox("Rail", wf, u, y, D + 0.035, width - 0.1, 0.06, 0.03, COL.Brass, M.Metal, { Reflectance = 0.3 }, g)
	end
	return g
end

-- ---------- candelabra (unlit, melted wax, charred wicks) ----------
local function candelabra(x, z, name, tall)
	local g = folder(name, sanctum)
	local H = tall or 5.2
	local iron = COL.Iron
	deco("Foot", Vector3.new(0.22, 1.5, 1.5), CFrame.new(x, FY + 0.11, z) * CFrame.Angles(0, 0, math.rad(90)), iron, M.Metal, { Shape = Enum.PartType.Cylinder, Reflectance = 0.12, CanCollide = true, CanQuery = true }, g)
	deco("FootStep", Vector3.new(0.18, 0.9, 0.9), CFrame.new(x, FY + 0.31, z) * CFrame.Angles(0, 0, math.rad(90)), iron, M.Metal, { Shape = Enum.PartType.Cylinder, Reflectance = 0.12 }, g)
	deco("Stem", Vector3.new(H - 1.2, 0.16, 0.16), CFrame.new(x, FY + 0.4 + (H - 1.2) / 2, z) * CFrame.Angles(0, 0, math.rad(90)), iron, M.Metal, { Shape = Enum.PartType.Cylinder, Reflectance = 0.12 }, g)
	for _, y in ipairs({ 1.6, 3.0 }) do
		deco("Knop", Vector3.new(0.3, 0.34, 0.34), CFrame.new(x, FY + y, z) * CFrame.Angles(0, 0, math.rad(90)), COL.Brass, M.Metal, { Shape = Enum.PartType.Cylinder, Reflectance = 0.3 }, g)
	end
	local armY = FY + H - 1.3
	local cups = { { 0, 0, H } }
	for k = 0, 3 do
		local a = math.rad(45 + 90 * k)
		local dx, dz = math.cos(a) * 0.95, math.sin(a) * 0.95
		-- curved arm: two segments
		deco("Arm", Vector3.new(0.9, 0.09, 0.09), CFrame.new(x + dx * 0.45, armY, z + dz * 0.45) * CFrame.Angles(0, -a, math.rad(18)), iron, M.Metal, { Reflectance = 0.1 }, g)
		deco("ArmRise", Vector3.new(0.5, 0.08, 0.08), CFrame.new(x + dx * 0.95, armY + 0.3, z + dz * 0.95) * CFrame.Angles(0, 0, math.rad(90)), iron, M.Metal, { Shape = Enum.PartType.Cylinder, Reflectance = 0.1 }, g)
		table.insert(cups, { dx, dz, armY - FY + 0.55 })
	end
	for i, c in ipairs(cups) do
		local cx, cz, top = x + c[1], z + c[2], FY + c[3]
		deco("Cup", Vector3.new(0.1, 0.42, 0.42), CFrame.new(cx, top - 0.05, cz) * CFrame.Angles(0, 0, math.rad(90)), COL.Brass, M.Metal, { Shape = Enum.PartType.Cylinder, Reflectance = 0.3 }, g)
		local ch = (i % 2 == 0) and 0.75 or 1.0
		deco("Taper", Vector3.new(ch, 0.2, 0.2), CFrame.new(cx, top + ch / 2, cz) * CFrame.Angles(0, 0, math.rad(90)), SN.Wax, M.SmoothPlastic, { Shape = Enum.PartType.Cylinder }, g)
		deco("WaxDrip", Vector3.new(ch * 0.5, 0.06, 0.05), CFrame.new(cx + 0.1, top + ch * 0.55, cz), SN.Wax, M.SmoothPlastic, nil, g)
		deco("Wick", Vector3.new(0.12, 0.035, 0.035), CFrame.new(cx, top + ch + 0.05, cz) * CFrame.Angles(0, 0, math.rad(80)), SN.Char, M.SmoothPlastic, nil, g)
	end
	return g
end

local function emitter(parent, name, color, size0, rate, rise, life)
	local e = Instance.new("ParticleEmitter")
	e.Name = name
	e.LightEmission = 0
	e.LightInfluence = 1
	e.Rate = rate
	e.Lifetime = NumberRange.new(life, life * 1.4)
	e.Speed = NumberRange.new(rise * 0.6, rise)
	e.EmissionDirection = Enum.NormalId.Top
	e.SpreadAngle = Vector2.new(25, 25)
	e.Acceleration = Vector3.new(0.05, 0.02, 0.03)
	e.Drag = 0.4
	e.Rotation = NumberRange.new(0, 360)
	e.RotSpeed = NumberRange.new(-8, 8)
	e.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, size0 * 0.5), NumberSequenceKeypoint.new(0.5, size0), NumberSequenceKeypoint.new(1, size0 * 1.6) })
	e.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.3, 0.86), NumberSequenceKeypoint.new(1, 1) })
	e.Color = ColorSequence.new(color)
	e.Parent = parent
	return e
end
local function hazeAnchor(name, x, y, z, size)
	return part(name, size or Vector3.new(2, 0.2, 2), CFrame.new(x, y, z), SN.SmokeGray, M.SmoothPlastic, sanctum,
		{ Transparency = 1, CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false })
end
local function buildSmoke()
	local A = R.Altar
	emitter(hazeAnchor("SanctumHazeAltar", A.x, FY + 6.4, A.z - 0.5, Vector3.new(6, 0.2, 2.5)), "SanctumCigarSmoke", SN.SmokeGray, 1.6, 1.6, 0.25, 7)
	emitter(hazeAnchor("SanctumDustMain", A.x, R.CeilingY - 1.6, 16.0, Vector3.new(9, 0.2, 16)), "SanctumDustMotes", SN.DustMote, 0.08, 5, 0.05, 9)
	emitter(hazeAnchor("SanctumDustHall", A.x, R.CeilingY - 1.6, 7.0, Vector3.new(10, 0.2, 8)), "SanctumDustMotes", SN.DustMote, 0.08, 4, 0.05, 9)
	emitter(hazeAnchor("SanctumDustSouthBay", A.x, R.CeilingY - 1.6, -4.0, Vector3.new(10, 0.2, 10)), "SanctumDustMotes", SN.DustMote, 0.08, 4, 0.05, 9) -- rb30
	emitter(hazeAnchor("SanctumHazeHearth", A.x, FY + 1.2, R.Main.minZ + 1.2, Vector3.new(2.4, 0.2, 0.8)), "SanctumCigarSmoke", SN.SmokeGray, 1.0, 0.6, 0.2, 6)
	emitter(hazeAnchor("SanctumDustAnnex", 29.2, R.CeilingY - 1.6, 26.0, Vector3.new(6, 0.2, 9)), "SanctumDustMotes", SN.DustMote, 0.08, 3, 0.05, 9)
	emitter(hazeAnchor("SanctumHazeLounge", 29.3, FY + 3.2, 26.0, Vector3.new(3, 0.2, 3)), "SanctumCigarSmoke", SN.SmokeGray, 1.3, 1.0, 0.2, 7)
end

-- ---------- lounge corner in the east annex ----------
local function wingback(x, z, yaw, name)
	local g = folder(name, sanctum)
	local cf = CFrame.new(x, FY, z) * CFrame.Angles(0, math.rad(yaw), 0)
	local leather = SN.Oxblood
	local function lp(n, size, rel, color, mat, opts)
		return deco(n, size, cf * rel, color, mat or M.Fabric, opts, g)
	end
	lp("SeatBase", Vector3.new(2.6, 0.7, 2.4), CFrame.new(0, 0.85, 0), SN.OxbloodDark, M.Fabric, { CanCollide = true, CanQuery = true })
	lp("SeatCushion", Vector3.new(2.2, 0.45, 2.0), CFrame.new(0, 1.4, 0.1), leather, M.Leather or M.Fabric, { Reflectance = 0.06, CanCollide = true, CanQuery = true })
	lp("Back", Vector3.new(2.6, 3.6, 0.5), CFrame.new(0, 3.0, -1.0) * CFrame.Angles(math.rad(-6), 0, 0), leather, M.Leather or M.Fabric, { Reflectance = 0.06, CanCollide = true, CanQuery = true })
	lp("BackCrest", Vector3.new(2.8, 0.5, 0.6), CFrame.new(0, 4.85, -1.15), SN.MahoganyDark, M.Wood, { Reflectance = 0.06 })
	for _, s in ipairs({ -1, 1 }) do
		lp("Wing", Vector3.new(0.4, 2.2, 1.3), CFrame.new(s * 1.2, 3.5, -0.35) * CFrame.Angles(0, math.rad(s * -14), 0), leather, M.Leather or M.Fabric, { Reflectance = 0.06 })
		lp("Arm", Vector3.new(0.45, 0.5, 2.2), CFrame.new(s * 1.25, 2.05, 0.05), leather, M.Leather or M.Fabric, { Reflectance = 0.06, CanCollide = true, CanQuery = true })
		lp("ArmRoll", Vector3.new(0.3, 2.0, 0.3), CFrame.new(s * 1.25, 1.9, 1.05) * CFrame.Angles(0, 0, math.rad(90)), leather, M.Leather or M.Fabric, { Shape = Enum.PartType.Cylinder, Reflectance = 0.08 })
		for _, zz in ipairs({ -0.95, 1.0 }) do
			lp("Leg", Vector3.new(0.26, 0.55, 0.26), CFrame.new(s * 1.05, 0.27, zz), SN.MahoganyDark, M.Wood)
		end
	end
	-- button tufting on the back
	for r = 0, 2 do
		for c = -1, 1 do
			lp("Tuft", Vector3.new(0.12, 0.12, 0.04), CFrame.new(c * 0.7, 2.3 + r * 0.75, -0.73) * CFrame.Angles(math.rad(-6), 0, 0), SN.OxbloodDark, M.Fabric)
		end
	end
	return g
end
local function buildLounge()
	local g = folder("SanctumLounge", sanctum)
	-- two wingbacks angled toward the coffee table between them
	wingback(29.3, 22.3, 0, "SanctumWingbackSouth")    -- faces +Z
	wingback(29.3, 29.9, 180, "SanctumWingbackNorth")  -- faces -Z
	local tx, tz = 29.3, 26.1
	deco("TableTop", Vector3.new(3.4, 0.18, 2.2), CFrame.new(tx, FY + 1.55, tz), SN.Mahogany, M.Wood, { Reflectance = 0.12, CanCollide = true, CanQuery = true }, g)
	deco("TableBrassEdge", Vector3.new(3.5, 0.05, 2.3), CFrame.new(tx, FY + 1.45, tz), COL.Brass, M.Metal, { Reflectance = 0.3 }, g)
	for _, sx in ipairs({ -1, 1 }) do
		for _, sz in ipairs({ -1, 1 }) do
			deco("TableLeg", Vector3.new(0.22, 1.38, 0.22), CFrame.new(tx + sx * 1.45, FY + 0.69, tz + sz * 0.85), SN.MahoganyDark, M.Wood, nil, g)
		end
	end
	deco("TableShelf", Vector3.new(2.8, 0.08, 1.6), CFrame.new(tx, FY + 0.45, tz), SN.MahoganyDark, M.Wood, { Reflectance = 0.08 }, g)
	local top = FY + 1.64
	-- crystal whiskey decanter
	decanter(CFrame.new(tx - 1.0, top, tz - 0.3), "SanctumLoungeDecanter", SN.Whiskey)
	-- two cut-glass tumblers, one with a finger of whiskey
	for i, dz in ipairs({ -0.55, 0.45 }) do
		deco("SanctumTumbler", Vector3.new(0.36, 0.34, 0.34), CFrame.new(tx - 0.25, top + 0.17, tz + dz), Color3.fromRGB(206, 220, 226), M.Glass, { Reflectance = 0.3, Transparency = 0.4 }, g)
		if i == 1 then
			deco("SanctumTumblerWhiskey", Vector3.new(0.12, 0.28, 0.28), CFrame.new(tx - 0.25, top + 0.07, tz + dz), SN.Whiskey, M.Glass, { Reflectance = 0.2, Transparency = 0.15 }, g)
		end
	end
	-- heavy brass ashtray with ash and a half-smoked stub
	deco("SanctumAshtray", Vector3.new(0.14, 0.9, 0.9), CFrame.new(tx + 0.7, top + 0.07, tz + 0.35) * CFrame.Angles(0, 0, math.rad(90)), COL.Brass, M.Metal, { Shape = Enum.PartType.Cylinder, Reflectance = 0.3 }, g)
	deco("SanctumAshtrayBowl", Vector3.new(0.04, 0.66, 0.66), CFrame.new(tx + 0.7, top + 0.15, tz + 0.35) * CFrame.Angles(0, 0, math.rad(90)), SN.Tarnish, M.Metal, { Shape = Enum.PartType.Cylinder, Reflectance = 0.15 }, g)
	deco("SanctumAsh", Vector3.new(0.03, 0.3, 0.26), CFrame.new(tx + 0.62, top + 0.17, tz + 0.38) * CFrame.Angles(0, 0, math.rad(90)), Color3.fromRGB(120, 118, 112), M.Sand or M.SmoothPlastic, nil, g)
	deco("SanctumCigarStub", Vector3.new(0.5, 0.15, 0.15), CFrame.new(tx + 0.78, top + 0.2, tz + 0.3) * CFrame.Angles(0, math.rad(25), 0), Color3.fromRGB(92, 56, 30), M.Wood, { Shape = Enum.PartType.Cylinder }, g)
	deco("SanctumCigarStubAsh", Vector3.new(0.1, 0.14, 0.14), CFrame.new(tx + 0.55, top + 0.2, tz + 0.2) * CFrame.Angles(0, math.rad(25), 0), Color3.fromRGB(170, 168, 160), M.SmoothPlastic, { Shape = Enum.PartType.Cylinder }, g)
	-- brass guillotine cigar cutter
	deco("SanctumCutter", Vector3.new(0.7, 0.08, 0.45), CFrame.new(tx + 0.75, top + 0.04, tz - 0.6) * CFrame.Angles(0, math.rad(-15), 0), COL.Brass, M.Metal, { Reflectance = 0.35 }, g)
	deco("SanctumCutterHole", Vector3.new(0.04, 0.24, 0.24), CFrame.new(tx + 0.55, top + 0.085, tz - 0.6) * CFrame.Angles(0, 0, math.rad(90)), SN.Char, M.SmoothPlastic, { Shape = Enum.PartType.Cylinder }, g)
	deco("SanctumCutterBlade", Vector3.new(0.3, 0.02, 0.4), CFrame.new(tx + 0.9, top + 0.09, tz - 0.6) * CFrame.Angles(0, math.rad(-15), 0), COL.Silver, M.Metal, { Reflectance = 0.45 }, g)
	-- a folded aged newspaper? no: a leather cigar case
	deco("SanctumCigarCase", Vector3.new(0.6, 0.12, 1.1), CFrame.new(tx - 1.05, top + 0.06, tz + 0.6) * CFrame.Angles(0, math.rad(12), 0), SN.OxbloodDark, M.Leather or M.Fabric, { Reflectance = 0.08 }, g)
end

-- ---------- back of the chamber: grail-trial touches ----------
local function stanchion(x, z, name)
	local g = folder(name, sanctum)
	deco("Base", Vector3.new(0.1, 1.0, 1.0), CFrame.new(x, FY + 0.05, z) * CFrame.Angles(0, 0, math.rad(90)), COL.Brass, M.Metal, { Shape = Enum.PartType.Cylinder, Reflectance = 0.3, CanCollide = true, CanQuery = true }, g)
	deco("Post", Vector3.new(3.1, 0.16, 0.16), CFrame.new(x, FY + 1.65, z) * CFrame.Angles(0, 0, math.rad(90)), COL.Brass, M.Metal, { Shape = Enum.PartType.Cylinder, Reflectance = 0.3 }, g)
	deco("Finial", Vector3.new(0.32, 0.32, 0.32), CFrame.new(x, FY + 3.3, z), COL.Brass, M.Metal, { Shape = Enum.PartType.Ball, Reflectance = 0.35 }, g)
	return g
end
local function rope(a, b, sag, name)
	local n = 6
	local prev = a
	for i = 1, n do
		local t = i / n
		local p = a:Lerp(b, t) - Vector3.new(0, math.sin(t * math.pi) * sag, 0)
		local mid = (prev + p) / 2
		local d = p - prev
		local len = d.Magnitude
		local flat = math.sqrt(d.X * d.X + d.Z * d.Z)
		local yaw = math.atan2(-d.Z, d.X)
		local pitch = math.atan2(d.Y, flat)
		deco(name, Vector3.new(len + 0.02, 0.12, 0.12), CFrame.new(mid) * CFrame.Angles(0, yaw, 0) * CFrame.Angles(0, 0, pitch), COL.Velvet, M.Fabric, { Shape = Enum.PartType.Cylinder }, sanctum)
		prev = p
	end
end
local function buildBack()
	local g = folder("SanctumBackRelics", sanctum)
	-- velvet-roped brass stanchions guarding the lectern
	local lx, lz = 14.4, 12.0 -- rev 6: the lectern stands as an exhibit on the west side of the grand hall
	local pts = { { lx - 2.2, lz + 1.8 }, { lx, lz + 2.6 }, { lx + 2.2, lz + 1.8 } }
	for i, p in ipairs(pts) do stanchion(p[1], p[2], "SanctumStanchion" .. i) end
	rope(Vector3.new(pts[1][1], FY + 3.05, pts[1][2]), Vector3.new(pts[2][1], FY + 3.05, pts[2][2]), 0.45, "SanctumVelvetRope")
	rope(Vector3.new(pts[2][1], FY + 3.05, pts[2][2]), Vector3.new(pts[3][1], FY + 3.05, pts[3][2]), 0.45, "SanctumVelvetRope")
	-- stone-and-mahogany lectern with an open leather-bound ledger
	deco("LecternFoot", Vector3.new(1.8, 0.25, 1.4), CFrame.new(lx, FY + 0.125, lz), SN.Stone, M.Slate, { Reflectance = 0.06, CanCollide = true, CanQuery = true }, g)
	deco("LecternColumn", Vector3.new(0.55, 3.2, 0.55), CFrame.new(lx, FY + 1.8, lz), SN.MahoganyDark, M.Wood, { CanCollide = true, CanQuery = true }, g)
	deco("LecternColumnBand", Vector3.new(0.66, 0.12, 0.66), CFrame.new(lx, FY + 2.4, lz), COL.Brass, M.Metal, { Reflectance = 0.3 }, g)
	deco("LecternDesk", Vector3.new(2.4, 0.16, 1.6), CFrame.new(lx, FY + 3.55, lz) * CFrame.Angles(math.rad(-18), 0, 0), SN.Mahogany, M.Wood, { Reflectance = 0.08, CanCollide = true, CanQuery = true }, g)
	deco("LecternLip", Vector3.new(2.4, 0.12, 0.1), CFrame.new(lx, FY + 3.3, lz + 0.78), COL.Brass, M.Metal, { Reflectance = 0.3 }, g)
	local bookCF = CFrame.new(lx, FY + 3.72, lz) * CFrame.Angles(math.rad(-18), 0, 0)
	for _, s in ipairs({ -1, 1 }) do
		deco("LedgerCover", Vector3.new(1.0, 0.06, 1.3), bookCF * CFrame.new(s * 0.5, 0.1, 0) * CFrame.Angles(0, 0, math.rad(s * 4)), SN.OxbloodDark, M.Leather or M.Fabric, { Reflectance = 0.06 }, g)
		local page = deco("LedgerPage", Vector3.new(0.92, 0.04, 1.2), bookCF * CFrame.new(s * 0.47, 0.15, 0) * CFrame.Angles(0, 0, math.rad(s * 4)), SN.Parchment, M.SmoothPlastic, nil, g)
		surfaceText(page, Enum.NormalId.Top, "LedgerPageGui",
			s < 0 and "LEDGER OF CHOOSERS\n\nWho takes the gold\ntakes the grave." or "Names of the fallen\n\n--\n--\n--", SN.Parchment, SN.ParchmentInk)
	end
	deco("LedgerRibbon", Vector3.new(0.08, 0.02, 1.6), bookCF * CFrame.new(0.1, 0.18, 0.2), COL.Velvet, M.Fabric, nil, g)
	-- dusty side credenza with discarded, tarnished "failed chooser" goblets and trinkets
	local cx, cz = 21.0, 16.8
	deco("CredenzaBody", Vector3.new(3.0, 2.2, 1.3), CFrame.new(cx, FY + 1.2, cz), SN.Mahogany, M.Wood, { Reflectance = 0.06, CanCollide = true, CanQuery = true }, g)
	deco("CredenzaTop", Vector3.new(3.2, 0.14, 1.45), CFrame.new(cx, FY + 2.37, cz), SN.MahoganyDark, M.Wood, { Reflectance = 0.1 }, g)
	for _, s in ipairs({ -1, 1 }) do
		deco("CredenzaPanel", Vector3.new(1.2, 1.6, 0.04), CFrame.new(cx + s * 0.72, FY + 1.2, cz + 0.67), SN.MahoganyDark, M.WoodPlanks, nil, g)
		deco("CredenzaKnob", Vector3.new(0.12, 0.12, 0.12), CFrame.new(cx + s * 0.16, FY + 1.3, cz + 0.72), COL.Brass, M.Metal, { Shape = Enum.PartType.Ball, Reflectance = 0.3 }, g)
	end
	local ct = FY + 2.44
	local function goblet(x, z, tilt, name)
		local cf = CFrame.new(x, ct, z) * CFrame.Angles(0, 0, math.rad(tilt))
		if tilt ~= 0 then cf = CFrame.new(x, ct + 0.3, z) * CFrame.Angles(math.rad(90), math.rad(20), 0) end
		deco(name .. "Foot", Vector3.new(0.05, 0.36, 0.36), cf * CFrame.new(0, 0.025, 0) * CFrame.Angles(0, 0, math.rad(90)), SN.Tarnish, M.Metal, { Shape = Enum.PartType.Cylinder, Reflectance = 0.2 }, g)
		deco(name .. "Stem", Vector3.new(0.35, 0.08, 0.08), cf * CFrame.new(0, 0.22, 0) * CFrame.Angles(0, 0, math.rad(90)), SN.Tarnish, M.Metal, { Shape = Enum.PartType.Cylinder, Reflectance = 0.2 }, g)
		deco(name .. "Cup", Vector3.new(0.42, 0.4, 0.4), cf * CFrame.new(0, 0.58, 0) * CFrame.Angles(0, 0, math.rad(90)), SN.Tarnish, M.Metal, { Shape = Enum.PartType.Cylinder, Reflectance = 0.25 }, g)
	end
	goblet(cx - 1.0, cz, 0, "SanctumFallenGoblet")
	goblet(cx - 0.2, cz + 0.1, 90, "SanctumFallenGoblet")
	goblet(cx + 1.05, cz - 0.2, 0, "SanctumFallenGoblet")
	deco("SanctumTarnishedRing", Vector3.new(0.04, 0.26, 0.26), CFrame.new(cx + 0.45, ct + 0.02, cz + 0.35) * CFrame.Angles(0, 0, math.rad(90)), SN.Tarnish, M.Metal, { Shape = Enum.PartType.Cylinder, Reflectance = 0.3 }, g)
	deco("SanctumDustFilm", Vector3.new(3.1, 0.01, 1.4), CFrame.new(cx, ct + 0.005, cz), Color3.fromRGB(120, 112, 96), M.SmoothPlastic, { Transparency = 0.8 }, g)
	-- a small chest and an old humidor in the south-east corner of the main room
	deco("SanctumCornerChest", Vector3.new(2.2, 1.3, 1.3), CFrame.new(22.6, FY + 0.65, 11.0), SN.MahoganyDark, M.WoodPlanks, { Reflectance = 0.05, CanCollide = true, CanQuery = true }, g)
	deco("SanctumCornerChestLid", Vector3.new(2.3, 0.3, 1.4), CFrame.new(22.6, FY + 1.45, 11.0), SN.Mahogany, M.Wood, { Reflectance = 0.08 }, g)
	for _, s in ipairs({ -1, 1 }) do
		deco("SanctumCornerChestStrap", Vector3.new(0.16, 1.62, 1.42), CFrame.new(22.6 + s * 0.7, FY + 0.81, 11.0), COL.Iron, M.Metal, { Reflectance = 0.1 }, g)
	end
end

local function buildWallArt()
	local m = R.Main
	-- west wall of the main chamber
	wallArt(wallFrame("W", m.minX, 27.0), 0, 6.3, 3.2, 4.0, "portrait", "JOE WIRTH", "SanctumPortraitJoeWirth")
	wallArt(wallFrame("W", m.minX, 9.2), 0, 6.2, 3.4, 2.2, "plaque",
		"THE FIVE CIGARS OF JOE WIRTH\n\nFOUR GLITTER WITH FOOL'S GOLD.\nONLY ONE IS TRUE.", "SanctumLorePlaqueFive")
	-- south (back) wall
	wallArt(wallFrame("E", 24.0, 17.1), 0, 6.4, 2.6, 2.0, "plaque",
		"HE WHO CHOOSES FOR VANITY\nCHOOSES THE GRAVE", "SanctumLorePlaqueVanity")
	wallArt(wallFrame("W", m.minX, 4.6), 0, 6.0, 1.5, 1.2, "label", "WIRTH & SONS\nHAND-ROLLED\nEST. 1891", "SanctumCigarLabelSouth")
	-- north wall, either side of the gate, seen when turning back toward the exit
	wallArt(wallFrame("N", R.InnerFaceZ, 14.3), 0, 6.2, 3.2, 2.4, "tally",
		"HALL OF FALLEN CHOOSERS\n\nSOVEREIGN GOLD   |||| ||||\nDIAMOND CROWN    |||| |||\nSTERLING BARON   |||| |||| ||\nIMPERIAL JEWELED |||| |||| |", "SanctumFallenTally")
	wallArt(wallFrame("W", m.minX, 14.8), 0, 6.3, 3.2, 4.0, "portrait", "THE LAST CHOOSER", "SanctumPortraitLastChooser")
	-- rb30: the new south bay, between the colonnade pilasters
	wallArt(wallFrame("W", m.minX, -1.985), 0, 6.3, 3.0, 3.8, "portrait", "THE FIRST CHOOSER", "SanctumPortraitFirstChooser")
	wallArt(wallFrame("E", 24.0, -1.985), 0, 6.3, 3.2, 2.2, "plaque", "ALL THAT GLITTERS\nIS NOT WIRTH", "SanctumLorePlaqueGlitters")
	wallArt(wallFrame("W", m.minX, -7.3), 0, 6.0, 1.6, 1.2, "label", "WIRTH & SONS\nCORONA GORDA\nNo. 1", "SanctumCigarLabelSouthWest")
	wallArt(wallFrame("E", 24.0, -7.3), 0, 6.0, 1.6, 1.2, "label", "WIRTH & SONS\nLANCERO\nNo. 3", "SanctumCigarLabelSouthEast")
	-- main room east wall (south of the annex)
	wallArt(wallFrame("E", 24.0, 11.0), 0, 6.3, 3.0, 3.8, "portrait", "HOUSE OF WIRTH", "SanctumPortraitHouseOfWirth")
	-- annex walls
	wallArt(wallFrame("E", R.Annex.maxX, 26.2), 0, 6.4, 3.6, 2.2, "plaque",
		"THE WIRTH LOUNGE\n\nSit. Pour. Ponder.\nThe wise leave richer.", "SanctumLoungePlaque")
	wallArt(wallFrame("S", 19.8, 29.6), 0, 6.0, 2.6, 1.8, "label", "WIRTH RESERVE\nAGED IN CEDAR\nNo. 5", "SanctumCigarLabelAnnex")
	wallArt(wallFrame("N", R.InnerFaceZ, 31.6), 0, 6.0, 1.8, 1.3, "label", "FLOR DE WIRTH\nMADURO", "SanctumCigarLabelAnnexNorth")
end

-- rev 6: unlit wrought-iron chandelier hanging from the coffer beam over the aisle (no Light objects, no Neon)
local function chandelier(x, z, name)
	local g = folder(name, sanctum)
	local CY = R.CeilingY
	local ringY = CY - 3.4
	local cyl90 = CFrame.Angles(0, 0, math.rad(90))
	deco("Canopy", Vector3.new(0.2, 0.9, 0.9), CFrame.new(x, CY - 0.72, z) * cyl90, COL.Iron, M.Metal, { Shape = Enum.PartType.Cylinder, Reflectance = 0.12 }, g)
	local top, bot = CY - 0.8, ringY + 0.25
	deco("Chain", Vector3.new(top - bot, 0.08, 0.08), CFrame.new(x, (top + bot) / 2, z) * cyl90, COL.Iron, M.Metal, { Shape = Enum.PartType.Cylinder }, g)
	deco("Hub", Vector3.new(0.5, 0.5, 0.5), CFrame.new(x, ringY, z), COL.Iron, M.Metal, { Shape = Enum.PartType.Ball, Reflectance = 0.12 }, g)
	deco("Finial", Vector3.new(0.6, 0.14, 0.14), CFrame.new(x, ringY - 0.5, z) * cyl90, COL.Brass, M.Metal, { Shape = Enum.PartType.Cylinder, Reflectance = 0.3 }, g)
	local n, rad = 10, 1.7
	local seg = 2 * rad * math.sin(math.pi / n) + 0.06
	for k = 1, n do
		local a = (k - 0.5) / n * math.pi * 2
		deco("Ring", Vector3.new(0.12, 0.12, seg), CFrame.new(x + math.cos(a) * rad, ringY, z + math.sin(a) * rad) * CFrame.Angles(0, -a, 0), COL.Iron, M.Metal, { Reflectance = 0.12 }, g)
		local b = k / n * math.pi * 2
		local cx, cz = x + math.cos(b) * rad, z + math.sin(b) * rad
		if k % 2 == 0 then
			deco("Spoke", Vector3.new(rad, 0.07, 0.07), CFrame.new(x + math.cos(b) * rad / 2, ringY, z + math.sin(b) * rad / 2) * CFrame.Angles(0, -b, 0), COL.Iron, M.Metal, nil, g)
		end
		deco("Cup", Vector3.new(0.08, 0.3, 0.3), CFrame.new(cx, ringY + 0.1, cz) * cyl90, COL.Brass, M.Metal, { Shape = Enum.PartType.Cylinder, Reflectance = 0.3 }, g)
		local ch = (k % 3 == 0) and 0.45 or 0.6
		deco("Taper", Vector3.new(ch, 0.14, 0.14), CFrame.new(cx, ringY + 0.14 + ch / 2, cz) * cyl90, SN.Wax, M.SmoothPlastic, { Shape = Enum.PartType.Cylinder }, g)
		deco("Wick", Vector3.new(0.08, 0.03, 0.03), CFrame.new(cx, ringY + 0.18 + ch, cz) * CFrame.Angles(0, 0, math.rad(80)), SN.Char, M.SmoothPlastic, nil, g)
	end
	return g
end

-- rev 6: the focal monument at the far (south) end of the grand hall: a cold marble fireplace with the founder above it
local function buildHearth()
	local g = folder("SanctumHearth", sanctum)
	local m = R.Main
	local wf = wallFrame("S", m.minZ, R.Altar.x)
	local stone = SN.Stone
	local function hb(n, u, y, dd, su, sy, sd, col, mat, opts) return wbox(n, wf, u, y, dd, su, sy, sd, col, mat, opts, g) end
	hb("HearthSlab", 0, 0.06, 0.9, 6.6, 0.12, 1.8, SN.Ebony, M.Slate, { Reflectance = 0.06 })
	hb("HearthSlabEdge", 0, 0.13, 1.79, 6.6, 0.04, 0.04, COL.Brass, M.Metal, { Reflectance = 0.25 })
	for _, sx in ipairs({ -1, 1 }) do
		hb("SurroundJamb", sx * 2.35, 2.25, 0.42, 0.9, 4.3, 0.84, stone, M.Marble, { Reflectance = 0.05, CanCollide = true, CanQuery = true })
		hb("SurroundJambPanel", sx * 2.35, 2.1, 0.85, 0.5, 3.2, 0.03, SN.Ebony, M.Marble)
		hb("MantelCorbel", sx * 2.45, 4.15, 0.8, 0.6, 0.5, 0.5, SN.MahoganyDark, M.Wood)
	end
	hb("SurroundFrieze", 0, 3.95, 0.42, 5.6, 0.8, 0.84, stone, M.Marble, { Reflectance = 0.05 })
	hb("SurroundKeystone", 0, 3.95, 0.86, 0.8, 0.7, 0.05, COL.Brass, M.Metal, { Reflectance = 0.25 })
	hb("MantelShelf", 0, 4.5, 0.6, 6.4, 0.2, 1.2, SN.MahoganyDark, M.Wood, { Reflectance = 0.06 })
	hb("MantelBead", 0, 4.38, 1.2, 6.4, 0.05, 0.03, COL.Brass, M.Metal, { Reflectance = 0.3 })
	-- cold, soot-black firebox with charred logs on an iron grate (no Fire, no light)
	hb("FireboxBack", 0, 1.8, 0.08, 3.8, 3.4, 0.16, SN.Char, M.Slate)
	for _, sx in ipairs({ -1, 1 }) do hb("FireboxCheek", sx * 1.85, 1.8, 0.42, 0.1, 3.4, 0.8, SN.Char, M.Brick) end
	hb("FireboxTop", 0, 3.45, 0.42, 3.8, 0.1, 0.8, SN.Char, M.Slate)
	hb("AshBed", 0, 0.14, 0.45, 3.0, 0.04, 0.7, Color3.fromRGB(70, 66, 62), M.Sand)
	hb("GrateBar", 0, 0.42, 0.62, 2.6, 0.08, 0.08, COL.Iron, M.Metal)
	for _, sx in ipairs({ -1, 1 }) do hb("GrateLeg", sx * 1.2, 0.29, 0.5, 0.1, 0.3, 0.5, COL.Iron, M.Metal) end
	for i, l in ipairs({ { -0.35, 0.6, 0.38 }, { 0.4, 0.6, 0.55 }, { 0.05, 0.85, 0.46 } }) do
		deco("CharredLog", Vector3.new(1.6, 0.3, 0.3), wf * CFrame.new(l[1], l[2], -l[3]) * CFrame.Angles(0, math.rad(6 * i), 0), SN.Char, M.Wood, nil, g)
	end
	-- brass fender
	hb("FenderFront", 0, 0.28, 1.55, 4.6, 0.2, 0.06, COL.Brass, M.Metal, { Reflectance = 0.25 })
	for _, sx in ipairs({ -1, 1 }) do hb("FenderSide", sx * 2.3, 0.28, 1.22, 0.06, 0.2, 0.7, COL.Brass, M.Metal, { Reflectance = 0.25 }) end
	-- mantel garniture: clock, unlit candlesticks, two cigar boxes
	local top = 4.6
	deco("MantelClock", Vector3.new(0.8, 0.7, 0.4), wf * CFrame.new(0, top + 0.35, -0.55), SN.Ebony, M.Wood, nil, g)
	deco("MantelClockDial", Vector3.new(0.05, 0.46, 0.46), wf * CFrame.new(0, top + 0.38, -0.77) * CFrame.Angles(0, math.rad(90), 0), SN.Parchment, M.SmoothPlastic, { Shape = Enum.PartType.Cylinder }, g)
	for _, sx in ipairs({ -1, 1 }) do
		deco("MantelCandlestick", Vector3.new(0.8, 0.16, 0.16), wf * CFrame.new(sx * 1.25, top + 0.4, -0.55) * CFrame.Angles(0, 0, math.rad(90)), COL.Brass, M.Metal, { Shape = Enum.PartType.Cylinder, Reflectance = 0.3 }, g)
		deco("MantelCandle", Vector3.new(0.5, 0.12, 0.12), wf * CFrame.new(sx * 1.25, top + 1.05, -0.55) * CFrame.Angles(0, 0, math.rad(90)), SN.Wax, M.SmoothPlastic, { Shape = Enum.PartType.Cylinder }, g)
		cigarBox(wf * CFrame.new(sx * 2.4, top + 0.21, -0.6), "MantelCigarBox", sx < 0 and COL.Velvet or SN.Oxblood)
	end
	-- the founder's portrait over the mantel
	wallArt(wf, 0, 6.75, 3.6, 2.3, "portrait", "JOE WIRTH \u{2014} FOUNDER", "SanctumPortraitHearth")
end

-- rb30: the new south bay's own shell. The map's restroom behind the old back wall is cut away (BackCut), so the bay
-- must not depend on it: a solid floor under the parquet, solid back / side walls behind the panelling and a ceiling
-- slab, all colliding. Side walls are thin and sit on the W / E wall lines so nothing pokes into the corridor or the
-- locker room next door. No Neon, no lights.
local function buildExtension()
	local X = R.Extension
	if not X then return end
	local g = folder("CigarSouthBay", arch) -- structural, like the partitions
	local solid = { CanCollide = true, CanQuery = true, CanTouch = false, CastShadow = true }
	local x0, x1 = R.Main.minX, 24.0
	local z1 = X.z1
	-- floor: top flush with the hall floor (FY); the parquet lies on it
	boxPart("SanctumSouthBayFloor", x0, x1, FY - 1.0, FY, X.z0, z1, SN.MahoganyDark, M.WoodPlanks, g, solid)
	-- back wall (behind the hearth and the two tall cabinets)
	boxPart("SanctumSouthBayBackWall", x0 - 0.08, x1 + 0.08, FY - 1.0, R.CeilingY + 0.2, X.backZ, X.z0, SN.Ebony, M.SmoothPlastic, g, solid)
	-- side walls on the W / E wall lines
	boxPart("SanctumSouthBayWestWall", x0 - 0.08, x0, FY - 1.0, R.CeilingY + 0.2, X.backZ, z1, SN.Ebony, M.SmoothPlastic, g, solid)
	boxPart("SanctumSouthBayEastWall", x1, x1 + 0.08, FY - 1.0, R.CeilingY + 0.2, X.backZ, z1, SN.Ebony, M.SmoothPlastic, g, solid)
	-- ceiling slab at the hall's ceiling height (the coffer beams hang under it)
	boxPart("SanctumSouthBayCeiling", x0 - 0.08, x1 + 0.08, R.CeilingY, R.CeilingY + 0.2, X.backZ, z1, SN.Ebony, M.Wood, g, solid)
end

local function buildSanctum()
	buildTrim()
	buildPilasters()
	buildCeiling()
	buildCarpets()
	buildWallArt()
	-- cigar library shelves / glass-front humidor cabinets
	shelf(wallFrame("W", R.Main.minX, 21.8), 0, 5.0, "SanctumShelfWest", 0)
	-- rev 6: towering library cabinets either side of the hearth and on the east wall of the grand hall
	shelf(wallFrame("S", R.Main.minZ, 13.0), 0, 2.6, "SanctumShelfSouth", 1, 7.6)
	shelf(wallFrame("S", R.Main.minZ, 22.135), 0, 1.7, "SanctumShelfSouthEast", 4, 7.6)
	shelf(wallFrame("E", 24.0, 5.15), 0, 2.8, "SanctumShelfEast", 5, 7.6)
	shelf(wallFrame("N", R.InnerFaceZ, 28.2), 0, 4.0, "SanctumShelfAnnexNorth", 2)
	shelf(wallFrame("S", 19.8, 26.3), 0, 2.6, "SanctumShelfAnnexSouth", 3)
	-- unlit candelabras flanking the altar and in the corners
	candelabra(11.8, 25.6, "SanctumCandelabraAltarWest", 5.4)
	candelabra(22.3, 20.5, "SanctumCandelabraAltarEast", 5.4)
	-- rev 6: flanking the hearth (rb30: they follow the back wall, 2.7 in front of it)
	candelabra(14.0, R.Main.minZ + 2.7, "SanctumCandelabraBackWest", 5.0)
	candelabra(21.6, R.Main.minZ + 2.7, "SanctumCandelabraHearthEast", 5.0)
	chandelier(R.Altar.x, 13.5, "SanctumChandelier")
	chandelier(R.Altar.x, -1.985, "SanctumChandelierSouthBay") -- rb30: unlit, like the first one
	buildExtension()
	buildHearth()
	-- fireside wingbacks turned toward the hearth, either side of the aisle
	wingback(14.4, R.Main.minZ + 6.2, 165, "SanctumWingbackFiresideWest") -- rb30: follow the hearth
	wingback(21.2, R.Main.minZ + 6.2, -165, "SanctumWingbackFiresideEast")
	-- invisible seal along the back wall (rb30: now the bay's own back wall at R.Main.minZ)
	part("SanctumSouthSeal", Vector3.new(24.0 - R.Main.minX, R.CeilingY - FY, 0.1), CFrame.new((R.Main.minX + 24.0) / 2, (FY + R.CeilingY) / 2, R.Main.minZ - 0.05),
		SN.Ebony, M.SmoothPlastic, sanctum, { Transparency = 1, CanCollide = true, CanQuery = false, CanTouch = false, CastShadow = false })
	candelabra(32.6, 31.8, "SanctumCandelabraAnnexNorthEast", 5.0)
	candelabra(32.6, 20.8, "SanctumCandelabraAnnexSouthEast", 5.0)
	buildLounge()
	buildBack()
	buildSmoke()
end

---------------------------------------------------------------- 6. the gate
local gate, gateParts, gateHinge, gateAngle, gatePrompt, gateBar, creak
local function buildGate()
	gate = Instance.new("Model")
	gate.Name = "CigarTrialGate"
	gate.Parent = root
	local w = (O.x1 - O.x0) - 0.1
	local h = O.top - FY - 0.08
	gateHinge = CFrame.new(O.x0 + 0.05, FY + 0.04, zMid)
	-- static: invisible pivot the gate swings round (move it with the gate in Studio)
	part("GateHinge", Vector3.new(0.2, 0.2, 0.2), gateHinge, COL.Iron, M.Metal, gate,
		{ Transparency = 1, CanCollide = false, CanQuery = false, CastShadow = false })
	local function gp(name, size, rel, color, mat, opts)
		return part(name, size, gateHinge * rel, color, mat, gate, opts)
	end
	local leaf = gp("Leaf", Vector3.new(w, h, 0.32), CFrame.new(w / 2, h / 2, 0), COL.HoneyWood, M.WoodPlanks)
	gate.PrimaryPart = leaf
	for _, y in ipairs({ 0.9, h / 2, h - 0.9 }) do
		gp("IronStrap", Vector3.new(w - 0.1, 0.28, 0.4), CFrame.new(w / 2, y, 0), COL.Iron, M.Metal, { Reflectance = 0.05 })
		for _, x in ipairs({ 0.35, w / 2, w - 0.35 }) do
			gp("IronStud", Vector3.new(0.12, 0.12, 0.46), CFrame.new(x, y, 0), COL.Iron, M.Metal)
		end
	end
	for _, s in ipairs({ -1, 1 }) do
		gp("RingPull", Vector3.new(0.08, 0.5, 0.5), CFrame.new(w - 0.55, h * 0.47, s * 0.3) * CFrame.Angles(0, 0, 0), COL.Iron, M.Metal,
			{ Shape = Enum.PartType.Cylinder, CanCollide = false })
	end
	-- locking bar on the chamber side (shown only while locked)
	gateBar = part("CigarTrialBar", Vector3.new(w + 0.9, 0.32, 0.3), CFrame.new((O.x0 + O.x1) / 2, FY + h * 0.47, zIn - 0.32), COL.Iron, M.Metal, root,
		{ Transparency = 1, CanCollide = false, Reflectance = 0.05 })
	for _, sx in ipairs({ -1, 1 }) do
		part("CigarBarBracket", Vector3.new(0.3, 0.6, 0.35), CFrame.new((O.x0 + O.x1) / 2 + sx * (w / 2 + 0.3), FY + h * 0.47, zIn - 0.2), COL.Iron, M.Metal, root)
	end
end
-- hook the (built or adopted) gate up: every part keeps its offset from GateHinge, so a gate moved in Studio swings in place
local function wireGate()
	local leaf = gate:FindFirstChild("Leaf")
	if not gate.PrimaryPart then gate.PrimaryPart = leaf end
	local hp = gate:FindFirstChild("GateHinge")
	gateHinge = (hp and hp:IsA("BasePart")) and hp.CFrame or CFrame.new(O.x0 + 0.05, FY + 0.04, zMid)
	gateParts = {}
	for _, p in ipairs(gate:GetDescendants()) do
		if p:IsA("BasePart") and p ~= hp then gateParts[p] = gateHinge:ToObjectSpace(p.CFrame) end
	end
	gateBar = root:FindFirstChild("CigarTrialBar")
	if not (gateBar and gateBar:IsA("BasePart")) then
		local w, h = (O.x1 - O.x0) - 0.1, O.top - FY - 0.08
		gateBar = part("CigarTrialBar", Vector3.new(w + 0.9, 0.32, 0.3), CFrame.new((O.x0 + O.x1) / 2, FY + h * 0.47, zIn - 0.32), COL.Iron, M.Metal, root,
			{ Transparency = 1, CanCollide = false, Reflectance = 0.05 })
	end
	gateBar.Transparency = 1
	gateBar.CanCollide = false
	gateAngle = gate:FindFirstChild("GateAngle")
	if not (gateAngle and gateAngle:IsA("NumberValue")) then
		gateAngle = Instance.new("NumberValue")
		gateAngle.Name = "GateAngle"
		gateAngle.Parent = gate
	end
	gateAngle.Value = 0
	gateAngle.Changed:Connect(function(a)
		local rot = gateHinge * CFrame.Angles(0, math.rad(a), 0)
		for p, rel in pairs(gateParts) do p.CFrame = rot * rel end
	end)
	gatePrompt = leaf:FindFirstChild("GatePrompt")
	if not (gatePrompt and gatePrompt:IsA("ProximityPrompt")) then
		gatePrompt = Instance.new("ProximityPrompt")
		gatePrompt.Name = "GatePrompt"
		gatePrompt.Parent = leaf
	end
	gatePrompt.ActionText = KL.PromptLocked.ActionText
	gatePrompt.ObjectText = KL.PromptLocked.ObjectText
	gatePrompt.MaxActivationDistance = C.GatePrompt.Distance
	gatePrompt.HoldDuration = C.GatePrompt.Hold
	gatePrompt.RequiresLineOfSight = false
	gatePrompt.Enabled = true
	creak = leaf:FindFirstChild("GateCreak")
	if not (creak and creak:IsA("Sound")) then
		creak = Instance.new("Sound")
		creak.Name = "GateCreak"
		creak.Parent = leaf
	end
	creak.SoundId = "rbxassetid://" .. tostring(C.Sounds.GateCreak)
	creak.Volume = 0.9
	creak.RollOffMaxDistance = 60
end

---------------------------------------------------------------- 6d. static: adopt the room that ships in the place
local function adoptStatic()
	-- altar: needs all five cushions; anything less and the altar is rebuilt from Config
	local cushions = {}
	for i = 1, 5 do
		local c = altar:FindFirstChild("CigarCushion" .. i)
		if c and c:IsA("BasePart") then cushions[i] = c end
	end
	if #cushions == 5 then
		for i = 1, 5 do wireSlot(i, cushions[i]) end
	else
		log("STATIC|WARN|CigarAltar is missing cushions (%d of 5); altar rebuilt from Config", #cushions)
		altar:ClearAllChildren()
		buildAltar()
	end
	-- the four fakes: wherever they were dragged inside the room (the shuffle puts them on the cushions anyway)
	for _, def in ipairs(C.Fakes) do
		local m = root:FindFirstChild("FakeCigar_" .. def.key, true)
		if m and m:IsA("Model") and m:FindFirstChildWhichIsA("BasePart") then
			if not m.PrimaryPart then m.PrimaryPart = m:FindFirstChild("Body") or m:FindFirstChildWhichIsA("BasePart") end
			-- lay it flat (body axis along world Z, as buildFake makes it) so placeOn measures its true height once
			local body = m.PrimaryPart
			local flat = CFrame.new(body.Position) * CFrame.Angles(0, math.pi / 2, 0)
			m:PivotTo(flat * body.CFrame:Inverse() * m:GetPivot())
			for _, d in ipairs(m:GetDescendants()) do
				if d:IsA("BasePart") then d.Anchored = true; d.CanCollide = false end
				if d:IsA("ParticleEmitter") then d.Enabled = false end
			end
			fakeModels[def.key] = m
		else
			if m then m:Destroy() end
			log("STATIC|WARN|FakeCigar_%s missing; built from Config", def.key)
			buildFake(def)
		end
	end
	-- the gate
	gate = root:FindFirstChild("CigarTrialGate")
	local leaf = gate and gate:FindFirstChild("Leaf")
	if not (gate and gate:IsA("Model") and leaf and leaf:IsA("BasePart")) then
		if gate then gate:Destroy() end
		log("STATIC|WARN|CigarTrialGate/Leaf missing; gate built from Config")
		buildGate()
	end
	wireGate()
	local n = 0
	for _, d in ipairs(root:GetDescendants()) do if d:IsA("BasePart") then n += 1 end end
	log("STATIC|adopted Workspace.RacCigarRoom|parts %d|gate hinge %.2f,%.2f,%.2f", n, gateHinge.X, gateHinge.Y, gateHinge.Z)
end
local gateTween
local function setGate(open, fast)
	local target = open and C.Timing.OpenAngle or 0
	local t = fast and C.Timing.GateSlamTime or C.Timing.GateOpenTime
	if gateTween then gateTween:Cancel() end
	gateTween = TweenService:Create(gateAngle, TweenInfo.new(t, fast and Enum.EasingStyle.Quad or Enum.EasingStyle.Sine, Enum.EasingDirection.In), { Value = target })
	gateTween:Play()
	for p in pairs(gateParts) do
		if p.Name == "Leaf" or p.Name == "IronStrap" then p.CanCollide = not open end
	end
	gate:SetAttribute("Open", open)
	creak.PlaybackSpeed = fast and 1.7 or 1
	creak.Volume = fast and 1.4 or 0.9
	creak:Play()
end
local function setBar(locked)
	gateBar.Transparency = locked and 0 or 1
	gateBar.CanCollide = locked
	gate:SetAttribute("Locked", locked)
end

---------------------------------------------------------------- 6c. rev 4: Sam's key lock
local function statusTo(player, msg)
	local ss = remotesFolder:FindFirstChild("SamStatus")
	if ss then ss:FireClient(player, msg) end
end
local won = false -- declared here (was below, in section 7) so hasUnlocked reads this upvalue, not a nil global
-- the room was unlocked by this player earlier (survives death / respawn), or the trial was already won on this server
local function hasUnlocked(player)
	return won or workspace:GetAttribute("RacCigarGateOpen") == true or player:GetAttribute(KL.UnlockedAttr) == true
end
-- may unlock: holds Sam's key, was flagged by Sam (hotbar full fallback), or finished Sam's first 5 items (anti-softlock)
-- key consume fix (Grok Bot, Dec 17 2026): remove every CigarRoomKey from the player's 2-slot hotbar and push the
-- updated slots to the client hotbar (InventorySync), which also clears the held key model when that slot was selected.
local function consumeKey(player)
	local inv = _G.JayInventory
	local removed = false
	if inv and inv.HasItem and inv.RemoveItem then
		for _ = 1, 4 do
			if not inv.HasItem(player, KL.KeyItemId) then break end
			if inv.RemoveItem(player, KL.KeyItemId) then removed = true else break end
		end
	end
	local slotsText = "?"
	if inv and inv.GetSlots and inv.SetSlots then
		local slots, sel = inv.GetSlots(player)
		-- safety net: clear any slot still holding the key, then re-send the slots (InventorySync) to the client
		for i = 1, #slots do
			if slots[i] == KL.KeyItemId then
				slots[i] = ""
				removed = true
			end
		end
		inv.SetSlots(player, slots, sel)
		local parts = {}
		for i = 1, #slots do parts[i] = tostring(i) .. "=" .. ((slots[i] ~= "" and slots[i]) or "empty") end
		slotsText = table.concat(parts, " ") .. " selected=" .. tostring(sel)
		if inv.HasItem and inv.HasItem(player, KL.KeyItemId) then slotsText ..= " KEY STILL PRESENT" end
	end
	-- server-side copies of the key model / Tool (if any) in the character or backpack
	local holders = {}
	if player.Character then table.insert(holders, player.Character) end
	local backpack = player:FindFirstChild("Backpack")
	if backpack then table.insert(holders, backpack) end
	for _, holder in ipairs(holders) do
		if holder then
			for _, child in ipairs(holder:GetChildren()) do
				if child.Name == "Held_" .. KL.KeyItemId or child.Name == KL.KeyItemId or child:GetAttribute("ItemId") == KL.KeyItemId then
					child:Destroy()
				end
			end
		end
	end
	return removed, slotsText
end

local function holdsKey(player)
	local inv = _G.JayInventory
	if inv and inv.HasItem and inv.HasItem(player, KL.KeyItemId) then return true, true end
	if player:GetAttribute(KL.HasKeyAttr) == true then return true, false end
	if player:GetAttribute("JayFinalQuest") == true then return true, false end
	return false, false
end

---------------------------------------------------------------- 7. the trial
local challenger: Player? = nil -- duo fix: only this player may make the trial's choice

local state = "idle"
local gen = 0
local slotContent = {} -- [i] = "real" | fake key
local rng = Random.new()
local function setState(s)
	state = s
	root:SetAttribute("TrialState", s)
end
local function setPrompts(on, why)
	for _, s in ipairs(slots) do s.prompt.Enabled = on end
	if on then
		log("PROMPT|enabled n=%d", #slots)
	else
		log("PROMPT|disabled n=%d why=%s", #slots, tostring(why or "trial"))
	end
end
local function shuffle()
	local keys = { "real" }
	for _, def in ipairs(C.Fakes) do table.insert(keys, def.key) end
	for i = #keys, 2, -1 do
		local j = rng:NextInteger(1, i)
		keys[i], keys[j] = keys[j], keys[i]
	end
	for i = 1, 5 do
		slotContent[i] = keys[i]
		local m = keys[i] == "real" and realModel or fakeModels[keys[i]]
		if m and m.Parent then placeOn(m, slots[i]) end
	end
	local realSlot = table.find(keys, "real")
	root:SetAttribute("RealSlot", realSlot)
	log("SHUFFLE|%s", table.concat(keys, ","))
end
local function smokeOff()
	for _, m in pairs(fakeModels) do
		local e = m:FindFirstChild("FoulSmoke", true)
		if e then e.Enabled = false end
	end
end

local function reset(why)
	if won then return end
	gen += 1
	challenger = nil
	setPrompts(false, "reset: " .. tostring(why))
	smokeOff()
	if not realModel or not realModel.Parent then adoptReal(standIn() or Instance.new("Model")) end
	shuffle()
	setBar(false)
	if gate:GetAttribute("Open") then setGate(false) end
	gatePrompt.Enabled = true
	setState("idle")
	send(Players:GetPlayers(), "Reset", {})
	log("RESET|%s", tostring(why))
end

-- duo fix: a player inside who has not unlocked the room (and is not the challenger) is not locked in;
-- gently move them to the hallway side of the gate before it slams.
local function pushOutOfChamber(pl)
	local ok, hrp = alive(pl)
	if not ok or not hrp then return end
	local pos = hrp.Position
	local look = hrp.CFrame.LookVector
	local flat = Vector3.new(look.X, 0, look.Z)
	if flat.Magnitude < 0.01 then flat = Vector3.new(0, 0, 1) end
	local dest = Vector3.new(pos.X, pos.Y, R.HallFaceZ + 4)
	pl.Character:PivotTo(CFrame.lookAt(dest, dest + flat.Unit))
	hrp.AssemblyLinearVelocity = Vector3.zero
	statusTo(pl, "The Cigar Room trial is for those who opened it with Sam's key.")
	log("DUO|PUSHED_OUT|%s|not unlocked; moved to the hallway", pl.Name)
end

local function lockIn(newChallenger)
	gen += 1
	local my = gen
	challenger = newChallenger
	for _, pl in ipairs(playersInside(0)) do
		if pl ~= newChallenger and not hasUnlocked(pl) then
			pushOutOfChamber(pl)
		end
	end
	gatePrompt.Enabled = false
	setGate(false, true)
	setBar(true)
	setState("narrating")
	local who = playersInside(0)
	log("LOCKED|challenger %s|inside %d", newChallenger.Name, #who)
	send(who, "Intro", { name = newChallenger.DisplayName })
	task.delay(C.sumHold(C.Lines.Intro) + 0.3, function()
		if gen ~= my or state ~= "narrating" then return end
		setState("choosing")
		setPrompts(true, "narration done")
		log("CHOOSE|prompts live")
		-- duo fix: tell everyone in the chamber who is choosing (room's existing SamStatus hint line)
		for _, pl in ipairs(playersInside(0)) do
			if pl ~= newChallenger then
				statusTo(pl, newChallenger.DisplayName .. " is choosing…")
			end
		end
	end)
end

local function watchEntering(opener, exitMode)
	gen += 1
	local my = gen
	local refused = {} -- rev 4: players without Sam's unlock who got inside are turned away once per opening
	setState(exitMode and "exiting" or "entering")
	setGate(true)
	local t0 = os.clock()
	local window = exitMode and C.Timing.ExitWindow or C.Timing.EnterWindow
	task.spawn(function()
		-- in exit mode wait for the opener to leave before anyone can be locked in
		while gen == my do
			task.wait(0.15)
			if gen ~= my then return end
			if not exitMode or os.clock() - t0 > 1.5 then
				for _, pl in ipairs(Players:GetPlayers()) do
					local ok, hrp = alive(pl)
					if ok and insideChamber(hrp.Position, R.LockDepth) and not (exitMode and pl == opener) then
						-- rev 4: the trial can only start for a player who unlocked the gate with Sam's key
						if hasUnlocked(pl) then
							lockIn(pl)
							return
						elseif not refused[pl] then
							refused[pl] = true
							statusTo(pl, KL.LockedMsg)
							log("REFUSED|%s|inside without Sam's key; trial not started", pl.Name)
						end
					end
				end
			end
			if os.clock() - t0 > window then
				setGate(false)
				setState("idle")
				gatePrompt.Enabled = true
				return
			end
		end
	end)
end

local function resolve(player, i)
	local chooser = player.Character
	gen += 1
	local my = gen
	setPrompts(false, "choice made")
	local content = slotContent[i]
	local who = playersInside(0)
	if not table.find(who, player) then table.insert(who, player) end
	if content == "real" then
		setState("wisely")
		log("CHOSE|%s|slot %d|REAL", player.Name, i)
		send(who, "Wisely", { chooser = player.UserId })
		task.delay(C.sumHold(C.Lines.Wisely, C.Lines.WiselyGrantAfter), function()
			if gen ~= my then return end
			won = true
			local inv = _G.JayInventory
			local ok, err = false, "inventory not ready"
			local present = player.Parent == Players and not player:GetAttribute("RacEliminated")
			if present and inv and inv.GiveItem then ok, err = inv.GiveItem(player, C.RealItemId) end
			if ok then
				if realModel then
					realModel:SetAttribute("Taken", true)
					local pn = remotesFolder:FindFirstChild("PickupNotify")
					if pn then pn:FireClient(player, C.RealItemId) end
					realModel:Destroy()
					realModel = nil
				end
				log("GRANT|%s|%s", player.Name, C.RealItemId)
			else
				-- hotbar full / already has it: leave the true cigar on its cushion with the normal Take prompt
				pickupOpen = true
				if realModel then realModel:SetAttribute("RacTrialLocked", false) end
				suppressPickup()
				local ss = remotesFolder:FindFirstChild("SamStatus")
				if present and ss then ss:FireClient(player, C.Lines.HandsFull) end
				log("GRANT|FAILED|%s|%s|pickup prompt re-enabled", player.Name, tostring(err))
			end
			for _, s in ipairs(slots) do s.prompt.Enabled = false end
		end)
		task.delay(C.sumHold(C.Lines.Wisely, C.Lines.WiselyOpenAfter), function()
			if gen ~= my then return end
			setBar(false)
			setGate(true)
			gatePrompt.Enabled = false
			setState("won")
			workspace:SetAttribute("RacCigarTrialWon", true)
			send(Players:GetPlayers(), "Unlocked", {})
			log("WON|gate open for good")
		end)
	else
		setState("poorly")
		log("CHOSE|%s|slot %d|FAKE %s", player.Name, i, tostring(content))
		local fm = fakeModels[content]
		local title = content
		for _, def in ipairs(C.Fakes) do if def.key == content then title = def.title end end
		send(who, "Poorly", { chooser = player.UserId, title = title })
		task.delay(C.sumHold(C.Lines.Poorly, 1), function()
			if gen ~= my then return end
			local e = fm and fm:FindFirstChild("FoulSmoke", true)
			if e then e.Enabled = true end
		end)
		task.delay(C.sumHold(C.Lines.Poorly, C.Lines.PoorlyKillAfter), function()
			if gen ~= my then return end
			local _, _, hum = alive(player)
			-- Never kill a replacement character or a teammate already on the plaza.
			if hum and player.Character == chooser and player.Parent == Players
				and not workspace:GetAttribute("RacEndingActive") then
				if RacScreenShake then
					-- Shake(player, source, intensity, duration)
					local okS, errS = pcall(RacScreenShake.Shake, player, "CigarRoom", 1.2, 0.55)
					if not okS then warn("RACCIGAR|WARN|screen shake failed: " .. tostring(errS)) end
				end
				hum.Health = 0
				log("DEATH|%s", player.Name)
			end
			task.delay(C.Timing.ResetAfterDeath, function()
				if gen == my then reset("death of " .. player.Name) end
			end)
		end)
	end
end

---------------------------------------------------------------- 8. wire it up
-- rb34: a visible map part that is NOT a MeshPart cannot be carved. If one lies across the old
-- back wall plane and stays inside the hall width, hide it and make it non-solid.
local function hideUncarvableBackWall()
	-- rb35: disabled. Hiding whole parts by their bounds can blank shared hallway geometry (doors / jambs left floating).
	-- The old back wall is removed only by the per-triangle BackCut carve inside the hall footprint.
	if true then return end
	if not R.BackCut then return end
	local hidden = 0
	for _, d in ipairs(workspace:GetDescendants()) do
		if d:IsA("BasePart") and not d:IsA("MeshPart") and not d:IsDescendantOf(root) then
			local p, s = d.Position, d.Size
			local x0, x1 = p.X - s.X / 2, p.X + s.X / 2
			local y0, y1 = p.Y - s.Y / 2, p.Y + s.Y / 2
			local z0, z1 = p.Z - s.Z / 2, p.Z + s.Z / 2
			if x0 >= 10.6 and x1 <= 24.2 and z1 > 0.2 and z0 < 2.8 and y1 > 13.5 and y0 < 20.5
				and s.Z <= 3.2 and (s.X >= 4 or s.Y >= 4) and d.Transparency < 0.95 then
				d.Transparency = 1
				d.CanCollide = false
				d.CanQuery = false
				hidden += 1
				log("WALLHIDE|%s|%s|%.2fx%.2fx%.2f at %.2f,%.2f,%.2f", d:GetFullName(), d.ClassName, s.X, s.Y, s.Z, p.X, p.Y, p.Z)
			end
		end
	end
	log("WALLHIDE|hidden %d non-mesh parts across the old back wall", hidden)
end

-- rb34: every BasePart whose bounds cross the old back-wall plane, after build, cuts and parking.
local function wallCheck()
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local exclude = {}
	local sanctum = root:FindFirstChild("CigarSanctum", true)
	if sanctum then table.insert(exclude, sanctum) end
	params.FilterDescendantsInstances = exclude
	local centre = Vector3.new(17.4, 16.9, 1.7)
	local size = Vector3.new(12.4, 8.2, 1.8) -- X 11.2..23.6, Y 12.8..21.0, Z 0.8..2.6
	local ok, parts = pcall(function()
		return workspace:GetPartBoundsInBox(CFrame.new(centre), size, params)
	end)
	if not ok then
		log("WALLCHECK|failed|%s", tostring(parts))
		return
	end
	-- WOR-22: per-part listing only when Config.DebugWallDiag = true (summary line below always prints)
	local listed = 0
	if C.DebugWallDiag then
		for _, d in ipairs(parts) do
			local n = string.lower(d.Name)
			local full = string.lower(d:GetFullName())
			local skip = string.find(n, "pilaster", 1, true) or string.find(n, "floor", 1, true) or string.find(n, "ceiling", 1, true)
				or string.find(full, "cigarsanctum", 1, true)
			if not skip then
				listed += 1
				local p, s = d.Position, d.Size
				log("WALLCHECK|%s|%s|color %d,%d,%d|transp %.2f|collide %s|at %.2f,%.2f,%.2f|size %.2fx%.2fx%.2f",
					d:GetFullName(), d.ClassName,
					math.floor(d.Color.R * 255 + 0.5), math.floor(d.Color.G * 255 + 0.5), math.floor(d.Color.B * 255 + 0.5),
					d.Transparency, tostring(d.CanCollide), p.X, p.Y, p.Z, s.X, s.Y, s.Z)
			end
		end
	end
	log("WALLCHECK|parts in old wall box %d|listed %d", #parts, listed)
end

---------------------------------------------------------------- greenwall diagnostics (Dec 17 2026)
-- WOR-22: the BEFORE/AFTER scans below only run when Config.DebugWallDiag = true.
-- BEFORE openHoles: every visible RAC_Tour MeshPart with triangles inside the main-hall interior box, with the
-- intersecting triangle count and their world Z range. AFTER: the expected result once each client has cut its tagged copy
-- their copies (in Studio the server and client share the DataModel, so the carved meshes are visible here).
-- Read-only: loads its own EditableMesh copies and destroys them; never hides or edits any part.
local function diagInteriorBox()
	local c = R.InteriorCut or R.BackCut
	if not c then return nil end
	return boxOf(c)
end
local function triBoxHit(a, b, c, h)
	local ctr = (h.lo + h.hi) / 2
	local e = (h.hi - h.lo) / 2 - Vector3.new(1e-4, 1e-4, 1e-4)
	local v0, v1, v2 = a - ctr, b - ctr, c - ctr
	local mn, mx = a:Min(b):Min(c), a:Max(b):Max(c)
	if mn.X > h.hi.X or mx.X < h.lo.X or mn.Y > h.hi.Y or mx.Y < h.lo.Y or mn.Z > h.hi.Z or mx.Z < h.lo.Z then return false end
	local f0, f1, f2 = v1 - v0, v2 - v1, v0 - v2
	local axes = { f0:Cross(Vector3.xAxis), f0:Cross(Vector3.yAxis), f0:Cross(Vector3.zAxis),
		f1:Cross(Vector3.xAxis), f1:Cross(Vector3.yAxis), f1:Cross(Vector3.zAxis),
		f2:Cross(Vector3.xAxis), f2:Cross(Vector3.yAxis), f2:Cross(Vector3.zAxis) }
	for _, ax in ipairs(axes) do
		if ax.Magnitude > 1e-9 then
			local p0, p1, p2 = v0:Dot(ax), v1:Dot(ax), v2:Dot(ax)
			local r = e.X * math.abs(ax.X) + e.Y * math.abs(ax.Y) + e.Z * math.abs(ax.Z)
			if math.max(p0, p1, p2) < -r or math.min(p0, p1, p2) > r then return false end
		end
	end
	return true
end
local function diagScanMesh(mp, box)
	if not Carve then return nil, "no MeshCarve" end
	local em = Carve.loadMesh(AssetService, mp)
	if not em then return nil, "EditableMesh unavailable" end
	local count, zmin, zmax, total = 0, math.huge, -math.huge, 0
	local ok, err = pcall(function()
		local mn, mx
		local ids = em:GetVertices()
		for _, v in ipairs(ids) do
			local q = em:GetPosition(v)
			mn = mn and mn:Min(q) or q
			mx = mx and mx:Max(q) or q
		end
		if not mn then return end
		local ext = mx - mn
		local ctr = (mn + mx) / 2
		local size = mp.Size
		local scale = Vector3.new(ext.X > 1e-6 and size.X / ext.X or 1, ext.Y > 1e-6 and size.Y / ext.Y or 1, ext.Z > 1e-6 and size.Z / ext.Z or 1)
		local cf = mp.CFrame
		local function toWorld(q) return cf:PointToWorldSpace((q - ctr) * scale) end
		for _, f in ipairs(em:GetFaces()) do
			local vs = em:GetFaceVertices(f)
			if vs and #vs >= 3 then
				local p1 = toWorld(em:GetPosition(vs[1]))
				for k = 2, #vs - 1 do
					total += 1
					local p2, p3 = toWorld(em:GetPosition(vs[k])), toWorld(em:GetPosition(vs[k + 1]))
					if triBoxHit(p1, p2, p3, box) then
						count += 1
						zmin = math.min(zmin, p1.Z, p2.Z, p3.Z)
						zmax = math.max(zmax, p1.Z, p2.Z, p3.Z)
					end
				end
			end
		end
	end)
	pcall(function() em:Destroy() end)
	if not ok then return nil, tostring(err) end
	return count, total, zmin, zmax
end
local function diagInterior(phase)
	local box = diagInteriorBox()
	local tour = workspace:FindFirstChild("RAC_Tour")
	if not box or not tour then log("DIAG|%s|skipped (no InteriorCut or no RAC_Tour)", phase); return end
	local hits, scanned = 0, 0
	for _, d in ipairs(tour:GetDescendants()) do
		if d:IsA("MeshPart") and d.Transparency < 0.95 then
			local lo, hi = aabb(d)
			if overlaps(lo, hi, box) then
				scanned += 1
				local count, total, zmin, zmax = diagScanMesh(d, box)
				if count == nil then
					log("DIAG|%s|%s|scan failed: %s", phase, d:GetFullName(), tostring(total))
				elseif count > 0 then
					hits += 1
					log("DIAG|%s|%s|tris inside interior %d of %d|tri Z %.2f..%.2f|tagged %s", phase, d:GetFullName(), count, total,
						zmin, zmax, tostring(CollectionService:HasTag(d, C.CarveTag)))
				end
			end
		elseif d:IsA("BasePart") and not d:IsA("MeshPart") and d.Transparency < 0.95 and not d:IsDescendantOf(root) then
			local lo, hi = aabb(d)
			if overlaps(lo, hi, box) then
				log("DIAG|%s|visible non-mesh part overlaps interior|%s|%s|transp %.2f", phase, d:GetFullName(), d.ClassName, d.Transparency)
			end
		end
	end
	log("DIAG|%s|interior X %.2f..%.2f Y %.2f..%.2f Z %.2f..%.2f|visible meshes overlapping %d|meshes with tris inside %d",
		phase, box.lo.X, box.hi.X, box.lo.Y, box.hi.Y, box.lo.Z, box.hi.Z, scanned, hits)
end

if C.DebugWallDiag then diagInterior("BEFORE") end
openHoles()
hideUncarvableBackWall()
-- greenwall: "AFTER" = expected result on each client once its carve succeeds. The server never sees client mesh
-- edits, so a mesh counts as cut when it is tagged for the client carve (or merged into RacClosets); InteriorCut is one
-- of its holes and covers the whole interior box, so a cut mesh keeps no triangle inside the interior.
if C.DebugWallDiag then
	local function diagAfterExpected()
		local box = diagInteriorBox()
		local tour = workspace:FindFirstChild("RAC_Tour")
		if not box or not tour then return end
		local hits = 0
		for _, d in ipairs(tour:GetDescendants()) do
			if d:IsA("MeshPart") and d.Transparency < 0.95 then
				local lo, hi = aabb(d)
				if overlaps(lo, hi, box) then
					local count, total, zmin, zmax = diagScanMesh(d, box)
					if count then
						local cut = CollectionService:HasTag(d, C.CarveTag) or CollectionService:HasTag(d, "RacClosetCarve")
						local left = (cut and R.InteriorCut) and 0 or count
						if left > 0 then hits += 1 end
						if count > 0 or left > 0 then
							log("DIAG|AFTER|%s|tris inside interior before %d, left after client cut %d of %d|tri Z %.2f..%.2f|cut on clients %s",
								d:GetFullName(), count, left, total, count > 0 and zmin or 0, count > 0 and zmax or 0, tostring(cut))
						end
					end
				end
			end
		end
		log("DIAG|AFTER|meshes with tris left inside interior %d", hits)
	end
	diagAfterExpected()
end
if STATIC then
	adoptStatic()
else
	buildArchitecture()
	buildAltar()
	buildSanctum()
	buildGate()
	wireGate()
	for _, def in ipairs(C.Fakes) do buildFake(def) end
	log("STATIC|no Workspace.RacCigarRoom in the place; built from Config")
end

-- lag pass 2: purely decorative, non-colliding altar/runner/trim parts don't need to be raycast targets.
-- Applied at Play so the static Workspace.RacCigarRoom model gets it too. Prompts here don't use line of sight.
do
	local decoNames = {
		CigarTableInlay = true, CigarPlaque = true, CigarThreshold = true, CigarRunner = true,
		CigarRunnerTrimW = true, CigarRunnerTrimE = true, CigarPartitionSouthBase = true, CigarPartitionEastBase = true,
	}
	local n = 0
	for _, d in ipairs(root:GetDescendants()) do
		if d:IsA("BasePart") and not d.CanCollide and d.CanQuery then
			local fake = d:FindFirstAncestorWhichIsA("Model")
			if decoNames[d.Name] or (fake and string.sub(fake.Name, 1, 10) == "FakeCigar_") then
				d.CanQuery = false
				n += 1
			end
		end
	end
	log("LAGPASS|deco CanQuery off|%d", n)
end
---------------------------------------------------------------- wor18: dark wall backing over any RAC_Tour wall left just outside InteriorCut
-- InteriorCut starts at X 10.95 / ends at X 23.75 / Z 32.6, so map wall faces in the strips X 10.80..10.95 (west),
-- X 23.75..24.0 (east) and Z 32.6..32.85 (front) are never carved and can show olive green in front of the thin
-- sanctum liners (west upper wall inner face X 10.84, east X 23.96, north Z 32.82). One dark backing slab per wall,
-- laid over the liner and just behind the outer brass sign/portrait frames (west/east frames reach 10.90 / 23.90,
-- south hearth frame -9.90) and the north labels (32.71), so every frame, pilaster, shelf, baseboard and chair rail
-- stays in front of it. Runs for the static model and the fallback build alike.
local function ensureWallBacking()
	local sanctumFolder = root:FindFirstChild("CigarSanctum")
	if not sanctumFolder then return end
	if sanctumFolder:FindFirstChild("SanctumWallBacking") then return end
	local g = Instance.new("Model")
	g.Name = "SanctumWallBacking"
	local col = C.Sanctum.MahoganyDark
	local opts = { CanCollide = false, CanQuery = false, CanTouch = false, CastShadow = false }
	local slabs = {
		{ "SanctumWallBackingWest", 10.882, 10.893, 12.31, 21.40, -9.98, 32.83 },
		{ "SanctumWallBackingEast", 23.909, 23.920, 12.31, 21.40, -9.98, 19.18 },
		{ "SanctumWallBackingBack", 10.82, 23.98, 12.31, 21.40, -9.968, -9.957 },
		{ "SanctumWallBackingFrontWest", 10.82, 16.93, 12.31, 21.40, 32.764, 32.774 },
		{ "SanctumWallBackingFrontEast", 21.67, 33.58, 12.31, 21.40, 32.764, 32.774 },
	}
	for _, b in ipairs(slabs) do
		boxPart(b[1], b[2], b[3], b[4], b[5], b[6], b[7], col, M.Wood, g, opts)
	end
	g.Parent = sanctumFolder
	log("BACKING|dark wall backing placed|slabs %d", #slabs)
end
ensureWallBacking()

---------------------------------------------------------------- z-fight pass (Grok Bot, Dec 23 2026)
-- Separates coplanar / near-coplanar faces in RacCigarRoom that flicker under the longer candle.
-- Only faces are extended toward the room (or up/down for floors and beams); no part or group is moved,
-- back faces stay where they are, and the wor18 wall backing slabs are left in place.
-- Runs for the static model and the fallback build alike. Idempotent: a face already at or past its
-- target is not touched again.
do
	local EPS = 1e-3
	local changed = {}
	local nOffsets = 0

	local function isAA(p)
		local _, _, _, r00, r01, r02, r10, r11, r12, r20, r21, r22 = p.CFrame:GetComponents()
		for _, v in ipairs({ r00, r01, r02, r10, r11, r12, r20, r21, r22 }) do
			if math.abs(math.abs(v) - 1) > 1e-3 and math.abs(v) > 1e-3 then return false end
		end
		return true
	end
	local function bounds(p)
		local cf, s = p.CFrame, p.Size
		local r, u, l = cf.RightVector, cf.UpVector, cf.LookVector
		local e = Vector3.new(
			math.abs(r.X) * s.X + math.abs(u.X) * s.Y + math.abs(l.X) * s.Z,
			math.abs(r.Y) * s.X + math.abs(u.Y) * s.Y + math.abs(l.Y) * s.Z,
			math.abs(r.Z) * s.X + math.abs(u.Z) * s.Y + math.abs(l.Z) * s.Z) / 2
		return cf.Position - e, cf.Position + e
	end
	local function comp(v, ax) return ax == 1 and v.X or (ax == 2 and v.Y or v.Z) end
	local function withComp(v, ax, x)
		if ax == 1 then return Vector3.new(x, v.Y, v.Z) end
		if ax == 2 then return Vector3.new(v.X, x, v.Z) end
		return Vector3.new(v.X, v.Y, x)
	end
	local function faceOf(p, ax, sg)
		local lo, hi = bounds(p)
		return sg > 0 and comp(hi, ax) or comp(lo, ax)
	end
	-- grow the part so its face on side sg of world axis ax reaches target; never shrinks
	local function setFace(p, ax, sg, target)
		local cur = faceOf(p, ax, sg)
		local delta = (target - cur) * sg
		if delta <= EPS then return end
		local cf = p.CFrame
		local axes = { cf.RightVector, cf.UpVector, -cf.LookVector }
		local la, best = 1, -1
		for i, v in ipairs(axes) do
			local d = math.abs(comp(v, ax))
			if d > best then best, la = d, i end
		end
		local s = p.Size
		p.Size = withComp(s, la, comp(s, la) + delta)
		p.CFrame = cf + withComp(Vector3.zero, ax, sg * delta / 2)
		if not changed[p] then changed[p] = true; nOffsets += 1 end
	end
	local function setTop(p, top) setFace(p, 2, 1, top) end

	local parts, byname = {}, {}
	for _, d in ipairs(root:GetDescendants()) do
		if d:IsA("BasePart") then
			table.insert(parts, d)
			byname[d.Name] = byname[d.Name] or {}
			table.insert(byname[d.Name], d)
		end
	end
	local function fullName(p)
		local t, cur = {}, p
		while cur and cur ~= root do table.insert(t, 1, cur.Name); cur = cur.Parent end
		return table.concat(t, ".")
	end
	local function named(n) return byname[n] or {} end

	-- backing slabs: wall key -> {axis, sign toward room, room face, slab}
	local backing = {}
	for _, p in ipairs(parts) do
		local n = p.Name
		if string.sub(n, 1, 18) == "SanctumWallBacking" and n ~= "SanctumWallBacking" then
			local lo, hi = bounds(p)
			if string.sub(n, -9) == "FrontWest" or string.sub(n, -9) == "FrontEast" then
				backing[string.sub(n, -9) == "FrontWest" and "NW" or "NE"] = { 3, -1, lo.Z, p }
			elseif string.sub(n, -4) == "West" then backing.W = { 1, 1, hi.X, p }
			elseif string.sub(n, -4) == "East" then backing.E = { 1, -1, lo.X, p }
			elseif string.sub(n, -4) == "Back" then backing.S = { 3, 1, hi.Z, p }
			end
		end
	end

	local function wallOf(p)
		local lo, hi = bounds(p)
		local best, bestD = nil, nil
		for w, b in pairs(backing) do
			local ax, sg, bf, bp = b[1], b[2], b[3], b[4]
			local back = sg > 0 and comp(lo, ax) or comp(hi, ax)
			local thick = comp(hi, ax) - comp(lo, ax)
			if thick <= 0.35 and math.abs(back - (bf - sg * 0.1)) <= 0.30 then
				local blo, bhi = bounds(bp)
				local ok = true
				for k = 1, 3 do
					if k ~= ax and math.min(comp(hi, k), comp(bhi, k)) - math.max(comp(lo, k), comp(blo, k)) < 0.05 then ok = false end
				end
				if ok then
					local d = math.abs(back - bf)
					if not bestD or d < bestD then best, bestD = w, d end
				end
			end
		end
		return best
	end

	local OFF = { wainscot = 0.05, inset = 0.10, field = 0.15, baseboard = 0.11, shelfback = 0.185,
		chairrail = 0.11, upperpanel = 0.06, bead = 0.10 }
	local function cls(p)
		local n = p.Name
		if n == "Back" and string.find(fullName(p), "Shelf", 1, true) then return "shelfback" end
		if string.find(n, "UpperPanelBead", 1, true) then return "bead" end
		if string.find(n, "UpperPanel", 1, true) then return "upperpanel" end
		if string.find(n, "UpperWall", 1, true) then return "upperwall" end
		if string.find(n, "Wainscot", 1, true) then return "wainscot" end
		if string.find(n, "PanelInset", 1, true) then return "inset" end
		if string.find(n, "PanelField", 1, true) then return "field" end
		if string.find(n, "Baseboard", 1, true) then return "baseboard" end
		if string.find(n, "ChairRail", 1, true) then return "chairrail" end
		return "other"
	end

	local ART_BASES = { "SanctumPortrait", "SanctumCigarLabel", "SanctumLorePlaque", "SanctumFallenTally", "SanctumLoungePlaque" }
	local SUFFIXES = { "FrameInner", "Frame", "Stud", "Coat", "Collar", "Face", "Hair", "Eye", "Mouth", "Caption" }
	local function artSplit(n)
		local isArt = false
		for _, b in ipairs(ART_BASES) do if string.sub(n, 1, #b) == b then isArt = true end end
		if not isArt then return nil end
		for _, s in ipairs(SUFFIXES) do
			if #n > #s and string.sub(n, -#s) == s then return string.sub(n, 1, #n - #s), s end
		end
		return n, "canvas"
	end

	local assign = {}
	for _, p in ipairs(parts) do
		if isAA(p) and string.sub(p.Name, 1, 18) ~= "SanctumWallBacking" then
			local w = wallOf(p)
			if w then assign[p] = w end
		end
	end

	-- wall layers (trim, panels, shelf backs, upper panels); artwork is handled by group below
	for _, p in ipairs(parts) do
		local w = assign[p]
		if w and not artSplit(p.Name) then
			local b = backing[w]
			local ax, sg, bf = b[1], b[2], b[3]
			local c = cls(p)
			local off = OFF[c]
			if off then
				local f = faceOf(p, ax, sg)
				if not ((c == "upperpanel" or c == "bead") and (f - bf) * sg <= -0.045) then
					setFace(p, ax, sg, bf + sg * off)
				end
			end
		end
	end

	-- artwork groups by name; the wall comes from the group's frame (or any assigned member)
	local groups = {}
	for _, p in ipairs(parts) do
		if isAA(p) then
			local base, suf = artSplit(p.Name)
			if base then
				groups[base] = groups[base] or {}
				groups[base][suf] = groups[base][suf] or {}
				table.insert(groups[base][suf], p)
			end
		end
	end
	local function layerArt(g, ax, sg, frameTarget)
		if not g.Frame then return end
		local fr = g.Frame[1]
		if frameTarget then setFace(fr, ax, sg, frameTarget) end
		local ff = faceOf(fr, ax, sg)
		local innerFront = ff + sg * 0.05
		for _, q in ipairs(g.FrameInner or {}) do setFace(q, ax, sg, ff + sg * 0.05); innerFront = faceOf(q, ax, sg) end
		local canvasFront = innerFront + sg * 0.05
		for _, q in ipairs(g.canvas or {}) do setFace(q, ax, sg, innerFront + sg * 0.05); canvasFront = faceOf(q, ax, sg) end
		for _, suf in ipairs({ "Coat", "Collar", "Face", "Hair", "Eye", "Mouth", "Caption" }) do
			for _, q in ipairs(g[suf] or {}) do setFace(q, ax, sg, canvasFront + sg * 0.05) end
		end
	end
	local artWall, artFrames = {}, {}
	for base, g in pairs(groups) do
		local w = nil
		for _, suf in ipairs({ "Frame", "FrameInner", "Stud", "canvas" }) do
			for _, q in ipairs(g[suf] or {}) do
				if assign[q] and not w then w = assign[q] end
			end
			if w then break end
		end
		if w then
			artWall[base] = w
			local b = backing[w]
			layerArt(g, b[1], b[2], b[3] + b[2] * 0.05)
			for _, f in ipairs(g.Frame or {}) do table.insert(artFrames, { w, f }) end
		end
	end
	-- partition artwork (no backing slab): keep the frame, step the inner frame and canvas out by 0.05
	if groups.SanctumCigarLabelAnnex then layerArt(groups.SanctumCigarLabelAnnex, 3, 1, nil) end
	if groups.SanctumLoungePlaque then layerArt(groups.SanctumLoungePlaque, 1, -1, nil) end

	-- crown moulding in front of the portrait frames it crosses
	for _, cr in ipairs(parts) do
		if string.sub(cr.Name, 1, 15) == "SanctumCrownLow" and isAA(cr) then
			local lo, hi = bounds(cr)
			for w, b in pairs(backing) do
				local ax, sg, bf = b[1], b[2], b[3]
				local back = sg > 0 and comp(lo, ax) or comp(hi, ax)
				if math.abs(back - (bf - sg * 0.1)) <= 0.30 and comp(hi, ax) - comp(lo, ax) <= 0.35 then
					local tgt = bf + sg * 0.05
					for _, af in ipairs(artFrames) do
						if af[1] == w then
							local f = af[2]
							local flo, fhi = bounds(f)
							local ov = true
							for k = 1, 3 do
								if k ~= ax and math.min(comp(hi, k), comp(fhi, k)) - math.max(comp(lo, k), comp(flo, k)) <= 0.01 then ov = false end
							end
							if ov then
								local ff = faceOf(f, ax, sg)
								if (ff - tgt) * sg > 0 then tgt = ff end
							end
						end
					end
					setFace(cr, ax, sg, tgt + sg * 0.035)
					break
				end
			end
		end
	end

	-- hearth surround jamb panels
	for _, q in ipairs(named("SurroundJambPanel")) do
		local qlo, qhi = bounds(q)
		for _, j in ipairs(named("SurroundJamb")) do
			local jlo, jhi = bounds(j)
			if math.min(qhi.X, jhi.X) - math.max(qlo.X, jlo.X) > 0.01 then setFace(q, 3, 1, jhi.Z + 0.035) end
		end
	end
	-- dust film on the credenza top
	for _, q in ipairs(named("SanctumDustFilm")) do
		for _, c in ipairs(named("CredenzaTop")) do setTop(q, select(2, bounds(c)).Y + 0.035) end
	end

	-- floors: rugs on top, layers 0.032 apart; bay floor dropped under the parquet and the tour floor (12.27)
	local pq = named("SanctumParquet")[1]
	if pq then
		local plo, phi = bounds(pq)
		for _, bay in ipairs(named("SanctumSouthBayFloor")) do
			local _, bhi = bounds(bay)
			local target = plo.Y - 0.070
			local d = bhi.Y - target
			if d > EPS then
				bay.Size = bay.Size - Vector3.new(0, d, 0)
				bay.CFrame = bay.CFrame - Vector3.new(0, d / 2, 0)
				if not changed[bay] then changed[bay] = true; nOffsets += 1 end
			end
		end
		local RUN = phi.Y + 0.032
		local RUNB = RUN + 0.032
		local MED = RUNB + 0.032
		for _, n in ipairs({ "SanctumRunnerSouth", "SanctumRunnerEast", "CigarRunner" }) do
			for _, p in ipairs(named(n)) do setTop(p, RUN) end
		end
		for _, n in ipairs({ "SanctumRunnerSouthBorderE", "SanctumRunnerSouthBorderW", "SanctumRunnerEastBorderN",
			"SanctumRunnerEastBorderS", "CigarRunnerTrimW", "CigarRunnerTrimE", "SanctumLoungeRug" }) do
			for _, p in ipairs(named(n)) do setTop(p, RUNB) end
		end
		for _, p in ipairs(named("SanctumRunnerMedallion")) do setTop(p, MED) end
		for _, p in ipairs(named("SanctumRunnerMedallionCore")) do setTop(p, MED + 0.032) end
		for _, p in ipairs(named("SanctumLoungeRugBorder")) do setTop(p, MED) end
		for _, p in ipairs(named("SanctumLoungeRugField")) do setTop(p, MED + 0.032) end
	end

	-- beam beads: extend the underside down below the beam bottom
	for _, bead in ipairs(parts) do
		local n = bead.Name
		if string.sub(n, -4) == "Bead" and string.find(n, "Beam", 1, true) then
			local blo, bhi = bounds(bead)
			for _, q in ipairs(named(string.sub(n, 1, -5))) do
				local qlo, qhi = bounds(q)
				if math.min(bhi.X, qhi.X) - math.max(blo.X, qlo.X) > 0.01 and math.min(bhi.Z, qhi.Z) - math.max(blo.Z, qlo.Z) > 0.01 then
					setFace(bead, 2, -1, qlo.Y - 0.035)
				end
			end
		end
	end

	local nParts = 0
	for _ in pairs(changed) do nParts += 1 end
	log("ZFIGHT|offset=%d|parts=%d", nOffsets, nParts)
end

local real = findReal()
if real then
	adoptReal(real)
	log("REAL|%s", real:GetFullName())
else
	local s = standIn()
	if s then adoptReal(s) end
	log("REAL|WARN|%s not found; using an ItemModels stand-in", C.RealModelName)
end
shuffle()
setBar(false)
setState("idle")

gatePrompt.Triggered:Connect(function(player)
	if won or (state ~= "idle") then return end
	local ok, hrp = alive(player)
	if not ok then return end
	-- rev 4: key lock
	if not hasUnlocked(player) then
		local can, holdsItem = holdsKey(player)
		if not can then
			creak.PlaybackSpeed = KL.RattleSpeed
			creak.Volume = 0.7
			creak:Play()
			statusTo(player, KL.LockedMsg)
			send({ player }, "Locked", { text = KL.LockedMsg })
			log("KEYLOCK|%s|no key from Sam; gate stays shut", player.Name)
			return
		end
		player:SetAttribute(KL.UnlockedAttr, true)
		root:SetAttribute("KeyUnlockedBy", player.Name)
		-- key consume fix (Grok Bot, Dec 17 2026): always take CigarRoomKey out of the hotbar (every copy), whether or not
		-- holdsKey() saw it as an item (it can also unlock through the HasCigarRoomKey / JayFinalQuest fallbacks), and
		-- re-sync the hotbar so slot 2 is free for JoeWirthCigar. The log prints the real slots afterwards.
		local consumed, slotsAfter = consumeKey(player)
		player:SetAttribute(KL.HasKeyAttr, nil)
		-- Sam's deliveries are shared. Either partner can turn the lock, once.
		workspace:SetAttribute("RacCigarGateOpen", true)
		for _, partner in ipairs(Players:GetPlayers()) do
			if partner ~= player and partner:GetAttribute("JayFinalQuest") then
				partner:SetAttribute(KL.UnlockedAttr, true)
				partner:SetAttribute(KL.HasKeyAttr, nil)
				consumeKey(partner)
			end
		end
		statusTo(player, KL.UnlockedMsg)
		send({ player }, "KeyTurned", { text = KL.UnlockedMsg })
		log("KEYLOCK|UNLOCKED|%s|key held as item %s|key removed %s|hotbar after [%s]", player.Name, tostring(holdsItem), tostring(consumed), slotsAfter)
	end
	gatePrompt.Enabled = false
	watchEntering(player, insideChamber(hrp.Position, 0))
end)
-- cigar pickup fix (Grok Bot, Dec 21 2026): the 8:44 PM Play logged LOCKED at 04:53:33 and
-- RESET|chamber empty at 04:53:51, 18 s later, during the ~29 s narration, so CHOOSE|prompts live never
-- came and the cigars could not be picked up. "chamber empty" used the strict insideChamber box
-- (Z <= 32.85, X 10.8..33.6, Y FY-3..CeilingY+1). The locked trial is sealed, so anyone alive who is
-- still near the chamber counts as inside: generous bounds, and the chamber must read empty on
-- EMPTY_RESET_CHECKS checks in a row (0.5 s apart) AND for at least EmptyReset seconds.
-- Death (no living character) or leaving the game still counts as leaving.
local LEAVE_MARGIN_XZ = 3.0
local EMPTY_RESET_CHECKS = 6
-- cigar pickup fix (Dec 23 2026, 7:41 PM "I cannot grab the Joe wirth cigars right now"): the speedrun memorial
-- east restroom (X 34.73..48.51, entered from the Joe Wirth rooms through the easter-egg gap X 33.83..34.73,
-- Z 4.90..8.10) lies east of Annex.maxX + 3 = 36.6. At 7:40:08 PM the challenger stepped in there during the
-- narration, read as outside, and RESET|chamber empty at 7:40:29 PM, so CHOOSE|prompts live never came.
-- East of 36.6, the memorial restroom and its stall rows (Z -12.5..19.2, south of the Annex partition) count as inside.
local MEMORIAL_EAST_X = 49.0
local MEMORIAL_Z0, MEMORIAL_Z1 = -12.5, 19.2
local function inMemorialRestroom(pos)
	return pos.X > R.Annex.maxX + LEAVE_MARGIN_XZ and pos.X <= MEMORIAL_EAST_X
		and pos.Z >= MEMORIAL_Z0 and pos.Z <= MEMORIAL_Z1
end
local function inChamberGenerous(pos)
	if pos.Y < FY - 4 or pos.Y > R.CeilingY + 8 then return false end
	if pos.X < R.Main.minX - LEAVE_MARGIN_XZ then return false end
	if pos.X > R.Annex.maxX + LEAVE_MARGIN_XZ and not inMemorialRestroom(pos) then return false end
	if pos.Z < math.min(R.Main.minZ, R.Annex.minZ) - LEAVE_MARGIN_XZ then return false end
	-- north side: the gate opening / threshold up to the hallway face + margin; past that is the hallway
	if pos.Z > R.HallFaceZ + 1.5 then return false end
	return true
end
local function fmtPos(p)
	return p and string.format("%.2f,%.2f,%.2f", p.X, p.Y, p.Z) or "nil"
end
local occLast = {} -- [player] = last logged inside value
local function logOccupancy(pl, inside, pos, note)
	if occLast[pl] == inside then return end
	occLast[pl] = inside
	log("OCCUPANCY|%s inside=%s pos=%s%s", pl.Name, tostring(inside), fmtPos(pos), note and (" " .. note) or "")
end
Players.PlayerRemoving:Connect(function(pl) occLast[pl] = nil end)

for _, s in ipairs(slots) do
	s.prompt.Triggered:Connect(function(player)
		local item = tostring(slotContent[s.index])
		if state ~= "choosing" then
			log("PICKUP_ATTEMPT|%s|%s|blocked why=state %s", player.Name, item, tostring(state))
			return
		end
		local ok, hrp = alive(player)
		if not ok then
			log("PICKUP_ATTEMPT|%s|%s|blocked why=dead or no character", player.Name, item)
			return
		end
		-- cigar pickup fix: accept the same generous chamber bounds as the empty-chamber check
		if not inChamberGenerous(hrp.Position) then
			log("PICKUP_ATTEMPT|%s|%s|blocked why=outside chamber pos=%s", player.Name, item, fmtPos(hrp.Position))
			return
		end
		-- duo fix: only the trial's player can make the choice
		if challenger and player ~= challenger then
			statusTo(player, challenger.DisplayName .. " is choosing…")
			log("DUO|CHOICE_BLOCKED|%s|challenger %s", player.Name, challenger.Name)
			log("PICKUP_ATTEMPT|%s|%s|blocked why=not the challenger", player.Name, item)
			return
		end
		log("PICKUP_ATTEMPT|%s|%s|ok slot %d pos=%s", player.Name, item, s.index, fmtPos(hrp.Position))
		resolve(player, s.index)
	end)
end

-- a locked chamber with nobody alive in it (died to Dan, left the game, fell) resets on its own
task.spawn(function()
	local emptySince, emptyChecks = nil, 0
	while root.Parent do
		task.wait(0.5)
		if state == "narrating" or state == "choosing" or state == "poorly" then
			local present = 0
			for _, pl in ipairs(Players:GetPlayers()) do
				local ok, hrp = alive(pl)
				if ok then
					local pos = hrp.Position
					local inside = inChamberGenerous(pos)
					local note = nil
					if inside and not insideChamber(pos, 0) then note = "(outside strict box, kept)" end
					if inside and inMemorialRestroom(pos) then note = "(in memorial restroom, kept)" end
					logOccupancy(pl, inside, pos, note)
					if inside then present += 1 end
				elseif pl == challenger then
					logOccupancy(pl, false, nil, "(dead or no character)")
				end
			end
			-- Keep the choice prompts up while the challenger is still in the room, even if a
			-- single occupancy sample missed them.
			if state == "choosing" and challenger then
				local okC, hrpC = alive(challenger)
				if okC and hrpC and inChamberGenerous(hrpC.Position) then
					present = math.max(present, 1)
					for _, s in ipairs(slots) do
						if not s.prompt.Enabled then s.prompt.Enabled = true end
					end
				end
			end
			if present == 0 then
				emptySince = emptySince or os.clock()
				emptyChecks += 1
				if emptyChecks >= EMPTY_RESET_CHECKS and os.clock() - emptySince >= C.Timing.EmptyReset then
					emptySince, emptyChecks = nil, 0
					reset("chamber empty")
				end
			else
				emptySince, emptyChecks = nil, 0
			end
		else
			emptySince, emptyChecks = nil, 0
		end
	end
end)

-- self-check for the darkness and naming rules
do
	local neon, lights, named = 0, 0, 0
	for _, d in ipairs(root:GetDescendants()) do
		if d:IsA("BasePart") and d.Material == M.Neon then neon += 1 end
		if d:IsA("Light") then lights += 1 end
		if string.find(string.lower(d.Name), "door", 1, true) then named += 1 end
	end
	local nParts = 0
	for _, d in ipairs(root:GetDescendants()) do if d:IsA("BasePart") then nParts += 1 end end
	task.delay(6, wallCheck)
	log("READY|%s|%s|chamber X %.1f..%.1f Z %.1f..%.1f Y %.2f..%.2f|gate X %.1f..%.1f Z %.2f|parts %d|neon %d|lights %d|door-named %d",
		C.Version, R.Name, R.Main.minX, R.Annex.maxX, math.min(R.Main.minZ, R.Annex.minZ), R.InnerFaceZ, FY, R.CeilingY,
		O.x0, O.x1, zMid, nParts, neon, lights, named)
end
