-- RacDetails: environmental props for RAC floor 1 (20 Hour Weeks).
-- Runs once on the server at game start. Builds everything into Workspace.RacDetails,
-- grouped by room. Idempotent: an old Workspace.RacDetails is destroyed first.
-- Turn it all off: Config.Enabled = false. Turn one prop off: set enabled = false on its line in Config.
-- Remove for good: delete the RacDetails folder (this script + Config + Builders) from JayModules.
--
-- Placement safety (all checked live against the real map, so coordinates from the floor-plan PNG
-- only need to be close):
--   * floor ray must land within Config.FloorTolerance of Config.FloorY and not on stairs/doors
--   * wall props snap to the wall found by a ray, align to its normal, and the wall must be solid
--     across the prop's whole width (so nothing ever bridges a doorway or opening)
--   * the prop's box must not overlap any existing part (walls, doors, other props)
--   * nothing within Config.DoorClearance studs of a door/stair part
--   * solid floor props need Config.PathClearance studs of open space in front of them
-- Anything that fails is skipped (never forced) and listed in the Output + folder attribute "Skipped".

local Players = game:GetService("Players")
local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")
if not RunService:IsServer() then
	return
end

local Config = require(script:WaitForChild("Config"))
local Builders = require(script:WaitForChild("Builders"))

-- rb64b: slimmer locker cubby banks (fewer parts, same look from the aisle) come from CubbyBuilder.
-- Builders.lua (and its B.CubbyLockers) is left untouched and stays the fallback if CubbyBuilder is missing or errors.
do
	local okCubby, cubbyFn = pcall(function()
		local mod = script:WaitForChild("CubbyBuilder", 5)
		return mod and require(mod)
	end)
	if okCubby and type(cubbyFn) == "function" then
		Builders.CubbyLockers = cubbyFn
	else
		warn("[RacDetails] rb64b CubbyBuilder unavailable, using Builders.CubbyLockers: " .. tostring(cubbyFn))
	end
end

local function clearOld()
	local old = workspace:FindFirstChild(Config.FolderName)
	if old then
		old:Destroy()
	end
end

if not Config.Enabled then
	clearOld()
	return
end
task.wait(Config.StartDelay or 0)
do
	local attr = Config.ReadyAttribute or "RacFloor1Ready"
	local t0 = os.clock()
	while workspace:GetAttribute(attr) ~= true and os.clock() - t0 < (Config.ReadyTimeout or 30) do
		task.wait(0.25)
	end
	if workspace:GetAttribute(attr) == true then
		print("[RacDetails] " .. attr .. " seen after " .. string.format("%.1f", os.clock() - t0) .. " s")
	else
		warn("[RacDetails] " .. attr .. " not set within " .. (Config.ReadyTimeout or 30) .. " s, building anyway")
	end
	-- give the Rooms worker a moment too, if it is present but still building
	task.wait(1)
end
-- rb24 BAKED MODE: Gabe asked for every RacDetails prop to be a real instance he can move in Studio Edit mode.
-- When the place itself already has Workspace.RacDetails with attribute RacBaked = true (pasted from a Play copy and
-- stamped by StudioBake.run()), this script does NOT rebuild anything: it keeps that folder exactly as saved and only
-- wires behaviour (cabinet prompts + respawning heat pack, locker keypads, flicker, Kyle, door decals, doorway checks).
-- Delete the baked folder (or set its RacBaked attribute false) to go back to building at runtime.
local bakedFolder = workspace:FindFirstChild(Config.FolderName)
local BAKED = Config.UseBakedFolder ~= false and bakedFolder ~= nil and bakedFolder:GetAttribute("RacBaked") == true
local folder
if BAKED then
	folder = bakedFolder
	local stripped = 0
	for _, d in ipairs(folder:GetDescendants()) do
		if d:IsA("ProximityPrompt") or (d:IsA("NumberValue") and d.Name == "LidAngle") or (d:IsA("Model") and d.Name == "HeatPackItem") then
			if pcall(function() d:Destroy() end) then stripped += 1 end
		end
	end
	local nParts = 0
	for _, d in ipairs(folder:GetDescendants()) do
		if d:IsA("BasePart") then nParts += 1 end
	end
	print(string.format("[RacDetails] BAKED|using the baked Workspace.RacDetails saved in the place (%d parts, baked %s)|stripped %d runtime leftovers (prompts, lid value, heat pack item)|building skipped; behaviour only", nParts, tostring(folder:GetAttribute("RacBakedAt")), stripped))
else
	clearOld()
	folder = Instance.new("Folder")
	folder.Name = Config.FolderName
	folder.Parent = workspace
	print("[RacDetails] BUILD|no baked Workspace.RacDetails in the place (RacBaked attribute not set)|building everything at runtime")
end

local AXIS = {
	["+X"] = Vector3.xAxis,
	["-X"] = -Vector3.xAxis,
	["+Z"] = Vector3.zAxis,
	["-Z"] = -Vector3.zAxis,
}
local FLAT = {}
for _, k in ipairs(Config.FlatKinds) do
	FLAT[k] = true
end
local FLOORING = { RubberFloor = true, VBCourt = true } -- QA3: VBCourt = flat floor paint/lines/logo/text; exempt from door clearance + overlap so it places next to the gym door

local function blocked(inst)
	local cur = inst
	while cur and cur ~= workspace and cur ~= game do
		if CollectionService:HasTag(cur, "JayDoor") or cur:GetAttribute("RacDoorId") ~= nil or cur:GetAttribute("RacDoor") ~= nil then
			return true
		end
		local n = string.lower(cur.Name)
		for _, w in ipairs(Config.AvoidNames) do
			if string.find(n, w, 1, true) then
				return true
			end
		end
		cur = cur.Parent
	end
	return false
end

local function humanoidModel(inst)
	local cur = inst.Parent
	while cur and cur ~= workspace do
		if cur:IsA("Model") and cur:FindFirstChildOfClass("Humanoid") then
			return cur
		end
		cur = cur.Parent
	end
	return nil
end

local function charList()
	local t = {}
	for _, pl in ipairs(Players:GetPlayers()) do
		if pl.Character then
			table.insert(t, pl.Character)
		end
	end
	return t
end

-- Raycast that ignores players, NPCs (anything with a Humanoid) and, unless includeOwn, our own props.
local function cast(origin, dir, includeOwn)
	local ex = charList()
	if not includeOwn then
		table.insert(ex, folder)
	end
	for _ = 1, 12 do
		local rp = RaycastParams.new()
		rp.FilterType = Enum.RaycastFilterType.Exclude
		rp.FilterDescendantsInstances = ex
		rp.RespectCanCollide = true
		local r = workspace:Raycast(origin, dir, rp)
		if not r then
			return nil
		end
		local hm = humanoidModel(r.Instance)
		if hm then
			table.insert(ex, hm)
		else
			return r
		end
	end
	return nil
end

local function floorAt(x, z)
	local top = Config.FloorY + Config.ProbeHeight
	local r = cast(Vector3.new(x, top, z), Vector3.new(0, -(Config.ProbeHeight + 4), 0))
	if not r then
		return nil, "no floor under it"
	end
	if math.abs(r.Position.Y - Config.FloorY) > Config.FloorTolerance then
		return nil, string.format("floor at Y %.2f is not floor 1", r.Position.Y)
	end
	if blocked(r.Instance) then
		return nil, "standing on a door/stair part"
	end
	return r.Position.Y
end

local function isFloorish(h)
	if h:GetAttribute("RacFlooring") == true then
		return true
	end
	local n = string.lower(h.Name)
	if not (string.find(n, "floor", 1, true) or string.find(n, "tile", 1, true)) then
		return false
	end
	local sz = h.Size
	return sz.Y <= 0.3 and sz.X >= 4 and sz.Z >= 4 -- runtime floor tiles (locker-room tile floor)
end

local function overlapParams()
	local op = OverlapParams.new()
	op.FilterType = Enum.RaycastFilterType.Exclude
	op.FilterDescendantsInstances = charList()
	op.RespectCanCollide = false
	op.MaxParts = 50
	return op
end

local function isSolid(model)
	for _, p in ipairs(model:GetDescendants()) do
		if p:IsA("BasePart") and p.CanCollide then
			return true
		end
	end
	return false
end

-- Returns true, or false + reason.
local function check(e, model, cf, fy, n, isWall)
	model:PivotTo(cf)
	local bbcf, bbs = model:GetBoundingBox()
	local rel = cf:ToObjectSpace(bbcf)

	-- rb9: training props never go inside the kept-empty monster box (e.keepOut = {x1,x2,z1,z2})
	if e.keepOut then
		local ko = e.keepOut
		local mg = (Config.Training and Config.Training.KeepOutMargin) or 0.5
		local minX, maxX, minZ, maxZ = math.huge, -math.huge, math.huge, -math.huge
		for _, ax in ipairs({ -1, 1 }) do
			for _, az in ipairs({ -1, 1 }) do
				local p = bbcf * Vector3.new(ax * bbs.X / 2, 0, az * bbs.Z / 2)
				minX, maxX = math.min(minX, p.X), math.max(maxX, p.X)
				minZ, maxZ = math.min(minZ, p.Z), math.max(maxZ, p.Z)
			end
		end
		if maxX > ko.x1 - mg and minX < ko.x2 + mg and maxZ > ko.z1 - mg and minZ < ko.z2 + mg then
			return false, "would intrude on the kept-empty training box"
		end
	end

	-- rb12: training props must stand on the real floor 1, not on top of a RacRooms counter / tub wall
	-- (floorAt accepts any surface within FloorTolerance, which put the heat-pack cabinet on the ColdTub at Y 2.89)
	if e.training and fy and fy > Config.FloorY + 1.0 then
		return false, string.format("would stand on a raised surface (Y %.2f), not floor 1", fy)
	end

	if isWall and not e.allowOpening then -- rbGYMPHOTO: e.allowOpening props dress a doorway, so the wall behind them has a gap
		local halfW = math.max(bbs.X / 2 - 0.3, 0)
		local yLow = math.max(rel.Y - bbs.Y / 2 + 0.5, 1)
		local yHigh = math.max(rel.Y + bbs.Y / 2 - 0.3, yLow)
		for _, dx in ipairs({ -halfW, 0, halfW }) do
			for _, dy in ipairs({ yLow, yHigh }) do
				local o = cf * Vector3.new(rel.X + dx, dy, -1)
				local r = cast(o, -n * (2.5 + (e.wallOffset or 0)))
				if not r or math.abs(r.Distance - (1 + Config.WallGap + (e.wallOffset or 0))) > Config.WallTolerance then
					return false, string.format("wall not continuous at %.1f,%.1f (gap/doorway/corner/too low)", dx, dy)
				end
			end
		end
	end

	if not FLOORING[e.kind] and not e.skipOverlap then
		local op = overlapParams()
		local qs = bbs - Vector3.new(0.3, 0.3, 0.3)
		if qs.X > 0 and qs.Y > 0 and qs.Z > 0 then
			local hits = workspace:GetPartBoundsInBox(bbcf * CFrame.new(0, 0.1, 0), qs, op)
			if e.logOverlaps then
				-- rb48: list every part the overlap box touches (all _Collision parts are named "c")
				local lines = {}
				for _, h in ipairs(hits) do
					local mn, mx = h.Position - h.Size / 2, h.Position + h.Size / 2
					if h:IsA("BasePart") and h.CFrame.Rotation ~= CFrame.identity then
						local cf2, sz = h.CFrame, h.Size
						local ex = Vector3.new(
							0.5 * (math.abs(cf2.RightVector.X) * sz.X + math.abs(cf2.UpVector.X) * sz.Y + math.abs(cf2.LookVector.X) * sz.Z),
							0.5 * (math.abs(cf2.RightVector.Y) * sz.X + math.abs(cf2.UpVector.Y) * sz.Y + math.abs(cf2.LookVector.Y) * sz.Z),
							0.5 * (math.abs(cf2.RightVector.Z) * sz.X + math.abs(cf2.UpVector.Z) * sz.Y + math.abs(cf2.LookVector.Z) * sz.Z))
						mn, mx = h.Position - ex, h.Position + ex
					end
					table.insert(lines, string.format("%s|%s|X %.2f..%.2f Y %.2f..%.2f Z %.2f..%.2f|transp %.2f|collide=%s",
						h:GetFullName(), h.ClassName, mn.X, mx.X, mn.Y, mx.Y, mn.Z, mx.Z, h.Transparency, tostring(h.CanCollide)))
				end
				print(string.format("RACDETAILS|FIX|%s|overlapbox|at=%.2f,%.2f,%.2f|box=%.2fx%.2fx%.2f|parts=%d|%s", tostring(e.id),
					bbcf.Position.X, bbcf.Position.Y, bbcf.Position.Z, qs.X, qs.Y, qs.Z, #lines, #lines > 0 and table.concat(lines, "; ") or "-"))
			end
			for _, h in ipairs(hits) do
				local ignorable = humanoidModel(h) ~= nil
					or isFloorish(h)
					or string.sub(h.Name, 1, 6) == "Liner_" -- tile wainscot liners are 0.1 off the wall; wall props sit against them
					or (h.Transparency >= 0.95 and not h.CanCollide)
					or (e.ignoreNoCollide and not h.CanCollide) -- rb9: training props ignore non-colliding decor meshes
				if not ignorable then
					-- QA2: RAC_Tour's own furniture/collision (bleachers, pads, bikes, lockers...) -> try the next slide/jitter spot instead of giving up here
					return false, "overlaps " .. h:GetFullName()
				end
			end
		end
	end
	if not FLOORING[e.kind] and not e.ignoreDoorClearance then
		local big = bbs + Vector3.new(Config.DoorClearance * 2, 0, Config.DoorClearance * 2)
		for _, h in ipairs(workspace:GetPartBoundsInBox(bbcf, big, overlapParams())) do
			if blocked(h) and not isFloorish(h) and h.Size.Y >= 1 then
				return false, "within " .. Config.DoorClearance .. " studs of " .. h:GetFullName()
			end
		end
	end

	if isWall and not FLAT[e.kind] and isSolid(model) then
		local front = -rel.Z + bbs.Z / 2
		for _, dx in ipairs({ -bbs.X / 2 + 0.2, 0, bbs.X / 2 - 0.2 }) do
			for _, dy in ipairs({ 1.5, 3 }) do
				local o = cf * Vector3.new(rel.X + dx, dy, -(front + 0.1))
				local need = e.kind == "CubbyLockers" and 2.5 or Config.PathClearance -- locker banks: 2.5 studs in front
				local r = cast(o, n * need, true)
				if r then
					return false, string.format("only %.1f studs clear in front (need %.1f)", r.Distance + 0.1, need)
				end
			end
		end
	end
	return true
end

local function placeWall(e, model)
	local dir = AXIS[e.wall]
	if not dir then
		return nil, "bad wall '" .. tostring(e.wall) .. "'"
	end
	local slideAxis = Vector3.new(math.abs(dir.Z), 0, math.abs(dir.X))
	local lastErr = "no attempt"
	for _, s in ipairs(e.slides or Config.Slides) do
		local x, z = e.at[1] + slideAxis.X * s, e.at[2] + slideAxis.Z * s
		local fy, err = floorAt(x, z)
		if fy then
			local r = cast(Vector3.new(x, fy + (e.wallProbeY or Config.WallProbeY), z), dir * (e.reach or Config.WallReach)) -- rb43: per-prop probe height
			if not r then
				err = "no wall within reach"
			else
				local n = Vector3.new(r.Normal.X, 0, r.Normal.Z)
				if n.Magnitude < 0.5 or n.Unit:Dot(dir) > -0.6 then
					err = "wall faces the wrong way"
				elseif blocked(r.Instance) and not e.allowOpening then -- rbGYMPHOTO
					err = "wall hit is a door/stair"
				else
					n = n.Unit
					local base = Vector3.new(r.Position.X, fy, r.Position.Z) + n * (Config.WallGap + (e.wallOffset or 0))
					local cf = CFrame.lookAt(base, base + n)
					if e.lift then
						cf = cf + Vector3.new(0, e.lift, 0) -- rb43: mount higher on the same wall (above the bleachers)
					end
					local ok, why = check(e, model, cf, fy, n, true)
					if ok then
						e._wonSlide = s -- rb48
						return cf
					end
					err = why
				end
			end
		end
		lastErr = err
	end
	return nil, lastErr
end

local function placeFree(e, model)
	local lastErr = "no attempt"
	for _, j in ipairs(e.jitter or Config.FreeJitter) do
		local x, z = e.at[1] + j[1], e.at[2] + j[2]
		local fy, err = floorAt(x, z)
		if fy then
			local rot = CFrame.Angles(0, math.rad(e.yaw or 0), 0)
			if e.alignTo and AXIS[e.alignTo] then
				local r = cast(Vector3.new(x, fy + Config.WallProbeY, z), AXIS[e.alignTo] * (e.reach or 80))
				if r then
					local n = Vector3.new(r.Normal.X, 0, r.Normal.Z)
					if n.Magnitude > 0.5 then
						rot = CFrame.lookAt(Vector3.zero, n.Unit).Rotation * rot
					end
				end
			end
			local cf = CFrame.new(x, fy, z) * rot
			local ok, why = check(e, model, cf, fy, nil, false)
			if ok then
				return cf
			end
			err = why
		end
		lastErr = err
	end
	return nil, lastErr
end

local roomFolders = {}
local function roomFolder(room)
	local name = (room or "Misc"):gsub("[^%w]", "")
	if name == "" then
		name = "Misc"
	end
	local f = roomFolders[name] or folder:FindFirstChild(name)
	if f then
		roomFolders[name] = f
	else
		f = Instance.new("Folder")
		f.Name = name
		f.Parent = folder
		roomFolders[name] = f
	end
	return f
end

-- Locker banks: rebuild from the runtime cubby zone when RacFloor1 published it.
do
	local layouts = Config.LockerLayouts
	if layouts and Config.BuildLockerBanks and not BAKED then
		local zmin = workspace:GetAttribute("RacMensCubbyZoneMin")
		local zmax = workspace:GetAttribute("RacMensCubbyZoneMax")
		local wmin = workspace:GetAttribute("RacWomensCubbyZoneMin")
		local wmax = workspace:GetAttribute("RacWomensCubbyZoneMax")
		local kept = {}
		for _, p in ipairs(Config.Props) do
			if not (p.kind == "CubbyLockers" and (p.id:sub(1, 4) == "MVB_" or p.id:sub(1, 4) == "WVB_")) then
				table.insert(kept, p)
			end
		end
		local banks = {}
		for _, lay in ipairs(layouts) do
			local a, b = nil, nil
			if lay.prefix == "MVB" then
				a, b = zmin, zmax
			elseif lay.prefix == "WVB" then
				a, b = wmin, wmax
			end
			if typeof(a) == "Vector3" and typeof(b) == "Vector3" then
				lay.minX, lay.maxX = math.min(a.X, b.X), math.max(a.X, b.X)
				lay.minZ, lay.maxZ = math.min(a.Z, b.Z), math.max(a.Z, b.Z)
				if lay.prefix == "MVB" and lay.minZ < 17.3 then
					-- rb45: never let the men's banks run south of the restored south layout (nook / stalls / urinal / sink)
					print(string.format("LOCKER|zone|MVB|rb45 raised minZ %.2f -> 17.30", lay.minZ))
					lay.minZ = 17.3
				end
				print(string.format("LOCKER|zone|%s|%.2f..%.2f|%.2f..%.2f", lay.prefix, lay.minX, lay.maxX, lay.minZ, lay.maxZ))
			end
			for _, b in ipairs(Config.BuildLockerBanks(lay)) do
				table.insert(banks, b)
			end
		end
		for j = #banks, 1, -1 do
			table.insert(kept, 1, banks[j])
		end
		Config.Props = kept
	end
end

-- Locker entry doors: RacFloor1 measures each doorway and publishes
-- RacMensDoorCenter/Width/Yaw and RacWomensDoorCenter/Width/Yaw (plus RacWomens2Door* for RoomSouth2).
-- They can appear slightly after RacDetails starts, so wait up to 3 s, then fall back to the Config estimate.
-- Yaw: RacFloor1 sets yaw = atan2(-n.X, -n.Z) where n is the normal pointing OUT of the room into the corridor,
-- so its local -Z faces the corridor. B.LockerRoomDoor wants local -Z (+d) INTO the room, so add 180.
do
	local doors = {}
	for _, e in ipairs(Config.Props) do
		if e.doorAttr and e.enabled ~= false and not BAKED then
			table.insert(doors, e)
		end
	end
	local function readDoor(e)
		local c = workspace:GetAttribute(e.doorAttr .. "DoorCenter")
		if typeof(c) == "Vector3" then
			return c
		end
		return nil
	end
	local t0 = os.clock()
	while #doors > 0 and os.clock() - t0 < 3 do
		local all = true
		for _, e in ipairs(doors) do
			if not readDoor(e) then
				all = false
			end
		end
		if all then
			break
		end
		task.wait(0.1)
	end
	for _, e in ipairs(doors) do
		local c = readDoor(e)
		if c then
			e.at = { c.X, c.Z }
			local w = workspace:GetAttribute(e.doorAttr .. "DoorWidth")
			if type(w) == "number" and w > 0 then
				e.w = w
			end
			local yaw = workspace:GetAttribute(e.doorAttr .. "DoorYaw")
			if type(yaw) == "number" then
				e.yaw = (yaw + 180) % 360
			end
			e.doorSource = "attr"
		else
			e.doorSource = "config"
		end
	end
end

-- rb9: Athletic Training Room builders (Builders.lua is read-only for this round, so the room's own
-- prop kinds are defined here with Builders' P/T helpers). Same local space as Builders: origin = floor
-- point (back of the prop for wall-backed kinds), X along, Y up, d = out from the wall (local -Z).
-- No lights, no Neon, no "door" in any part name.
if Config.Training and Config.Training.Enabled ~= false then
	local P, T = Builders._P, Builders._T
	local GREEN, GOLD = Builders.GREEN or "#005239", Builders.GOLD or "#FFC733"
	local Mat = Enum.Material
	local CYL, BALL = Enum.PartType.Cylinder, Enum.PartType.Ball
	local CYL_Y = CFrame.Angles(0, 0, math.rad(90)) -- cylinder axis vertical
	local CYL_Z = CFrame.Angles(0, math.rad(90), 0) -- cylinder axis along local Z
	local STEEL, CHROME = "#B8BEC4", "#C9CCCF"
	local okRub, RUBBER_MAT = pcall(function()
		return Enum.Material.Rubber
	end)
	if not okRub then
		RUBBER_MAT = Mat.Fabric
	end
	local okCard, CARD_MAT = pcall(function()
		return Enum.Material.Cardboard
	end)
	if not okCard then
		CARD_MAT = Mat.SmoothPlastic
	end
	local function def(kind, fn)
		if Builders[kind] == nil then
			Builders[kind] = fn
		end
	end

	-- Padded treatment / taping table, free prop centred on its origin, long axis along local Z.
	def("ATTreatmentTable", function(m, e)
		local L, W, H = 6.4, 2.6, 2.6
		local vinyl = ((e.n or 1) % 2 == 0) and "#1C1C1C" or "#0B3A2C"
		P(m, "TablePad", W, 0.45, L, 0, H - 0.225, 0, vinyl, Mat.Fabric, { solid = true })
		P(m, "TableFrame", W - 0.2, 0.25, L - 0.2, 0, H - 0.575, 0, CHROME, Mat.Metal, { solid = true })
		for i, xz in ipairs({ { -1, -1 }, { 1, -1 }, { -1, 1 }, { 1, 1 } }) do
			P(m, "TableLeg" .. i, 0.25, H - 0.7, 0.25, xz[1] * (W / 2 - 0.25), (H - 0.7) / 2, xz[2] * (L / 2 - 0.35), CHROME, Mat.Metal, { solid = true })
		end
		P(m, "TableShelf", W - 0.4, 0.12, L - 0.8, 0, 0.6, 0, CHROME, Mat.Metal)
		P(m, "PaperRoll", W - 0.4, 0.5, 0.5, 0, H + 0.25, -(L / 2 - 0.4), "#F4F1E8", nil, { shape = CYL })
		P(m, "PaperSheet", W - 0.5, 0.02, L * 0.6, 0, H + 0.06, -0.5, "#F4F1E8") -- rbACOSTA2: +0.05 so it is not coplanar with the TablePad top
		P(m, "Bolster", W - 0.6, 0.7, 0.7, 0, H + 0.35, L / 2 - 1.2, vinyl, Mat.Fabric, { shape = CYL })
		if (e.n or 1) % 2 == 1 then
			P(m, "FoldedTowel", 1.2, 0.18, 0.9, 0.4, H + 0.09, 0.6, "#FFFFFF", Mat.Fabric)
		else
			P(m, "TapeRoll", 0.4, 0.5, 0.5, -0.5, H + 0.2, 0.4, "#F4F4F4", nil, { shape = CYL, rot = CYL_Y })
			P(m, "PrewrapRoll", 0.5, 0.45, 0.45, 0.3, H + 0.25, 0.9, "#E8A0B0", nil, { shape = CYL, rot = CYL_Y })
		end
	end)

	-- Taping counter on a wall: base cabinets, sink, supplies, upper supply cabinets, sign.
	def("ATTapingStation", function(m, e)
		local w = e.w or 8
		P(m, "CabinetBase", w, 2.9, 2.2, 0, 1.55, 1.1, "#E6E3DA", nil, { solid = true })
		P(m, "ToeKick", w, 0.3, 2.0, 0, 0.15, 1.0, "#2A2A2A", nil, { solid = true })
		local n = math.max(2, math.floor(w / 2))
		for i = 1, n do
			local x = -w / 2 + (i - 0.5) * (w / n)
			P(m, "CabinetFront" .. i, w / n - 0.15, 2.4, 0.06, x, 1.6, 2.23, "#D4CFC2")
			P(m, "CabinetPull" .. i, 0.6, 0.08, 0.08, x, 2.5, 2.3, CHROME, Mat.Metal)
		end
		P(m, "Countertop", w + 0.2, 0.2, 2.5, 0, 3.1, 1.25, "#2F3437", Mat.Slate, { solid = true })
		local sx = w / 2 - 1.3
		P(m, "SinkBasin", 1.6, 0.06, 1.3, sx, 3.21, 1.2, STEEL, Mat.Metal)
		P(m, "FaucetNeck", 0.15, 0.9, 0.15, sx, 3.65, 0.35, CHROME, Mat.Metal)
		P(m, "FaucetSpout", 0.12, 0.12, 0.6, sx, 4.05, 0.6, CHROME, Mat.Metal)
		P(m, "Backsplash", w, 1.2, 0.08, 0, 3.8, 0.04, "#D9D6CE")
		local sign = P(m, "TapingSign", 3.6, 0.7, 0.05, -1.4, 4.75, 0.1, GREEN)
		T(sign, "TAPING STATION", { color = GOLD })
		-- supplies
		for i = 1, 6 do
			P(m, "TapeRoll" .. i, 0.35, 0.5, 0.5, -w / 2 + 0.6 + (i - 1) * 0.55, 3.38, 1.0 + (i % 2) * 0.5, "#F4F4F4", nil, { shape = CYL, rot = CYL_Y })
		end
		for i = 1, 3 do
			P(m, "PrewrapRoll" .. i, 0.5, 0.45, 0.45, -w / 2 + 0.8 + (i - 1) * 0.6, 3.45, 1.9, ({ "#E8A0B0", "#F2F2F2", "#5DADE2" })[i], nil, { shape = CYL, rot = CYL_Y })
		end
		P(m, "TapeScissors", 0.12, 0.04, 0.8, 0.2, 3.22, 1.6, "#1F6FD1", nil, { rot = CFrame.Angles(0, math.rad(30), 0) })
		local box = P(m, "GauzeBox", 1.0, 0.6, 0.7, 0.9, 3.5, 0.9, "#FFFFFF")
		T(box, "GAUZE", { color = "#1F4E9A" })
		P(m, "SprayBottle", 0.3, 0.7, 0.3, 1.6, 3.55, 0.8, "#E74C3C")
		-- upper supply cabinets (wall mounted, no collision)
		P(m, "UpperCabinet", w, 2.2, 1.2, 0, 6.5, 0.6, "#E6E3DA")
		for i = 1, n do
			local x = -w / 2 + (i - 0.5) * (w / n)
			P(m, "UpperFront" .. i, w / n - 0.15, 2.0, 0.06, x, 6.5, 1.23, "#D4CFC2")
			P(m, "UpperPull" .. i, 0.08, 0.6, 0.08, x + (w / n) / 2 - 0.35, 6.0, 1.3, CHROME, Mat.Metal)
		end
	end)

	-- Open wire supply shelf on a wall.
	def("ATSupplyShelf", function(m, e)
		local w, dp, h = e.w or 3.5, 1.6, 6.5
		for i, xz in ipairs({ { -1, 0.1 }, { 1, 0.1 }, { -1, dp - 0.1 }, { 1, dp - 0.1 } }) do
			P(m, "ShelfPost" .. i, 0.15, h, 0.15, xz[1] * (w / 2 - 0.08), h / 2, xz[2], CHROME, Mat.Metal, { solid = true })
		end
		local labels = { { "ICE BAGS", "#DDEEFF" }, { "ATHLETIC TAPE", "#FFFFFF" }, { "PREWRAP", "#F5B7C5" }, { "ELASTIC WRAP", "#D9C7A7" } }
		for lvl = 1, 4 do
			local y = 0.4 + (lvl - 1) * 1.8
			P(m, "Shelf" .. lvl, w, 0.08, dp, 0, y, dp / 2, CHROME, Mat.Metal, { solid = true })
			local lab = labels[lvl]
			local bx = P(m, "SupplyBox" .. lvl, w * 0.55, 0.9, dp * 0.8, -w * 0.18, y + 0.49, dp / 2, lab[2], CARD_MAT)
			T(bx, lab[1], { color = "#222222", face = Enum.NormalId.Front })
			P(m, "SupplyBin" .. lvl, w * 0.3, 0.6, dp * 0.7, w * 0.3, y + 0.34, dp / 2, ({ "#2C5F8A", "#C0392B", GREEN, "#7F8C8D" })[lvl])
		end
	end)

	-- Upright exercise bike, free prop centred on its origin, long axis along local Z (flywheel at -d end).
	def("ATExerciseBike", function(m, e)
		local frame = "#2B2B2B"
		P(m, "BikeBase", 1.6, 0.25, 4.0, 0, 0.125, 0, frame, Mat.Metal, { solid = true })
		P(m, "BikeColumn", 0.45, 3.2, 0.45, 0, 1.75, -1.2, frame, Mat.Metal, { solid = true })
		P(m, "Flywheel", 0.35, 1.7, 1.7, 0, 1.1, -1.45, "#151515", nil, { shape = CYL })
		P(m, "FlywheelGuard", 0.5, 1.0, 1.0, 0, 1.1, -1.45, "#6E6E6E", Mat.Metal, { shape = CYL })
		P(m, "BikeSeatPost", 0.3, 2.4, 0.3, 0, 1.45, 1.0, frame, Mat.Metal, { solid = true })
		P(m, "BikeSeat", 0.9, 0.25, 1.2, 0, 2.75, 1.05, "#111111", Mat.Fabric)
		P(m, "Handlebar", 1.7, 0.15, 0.15, 0, 3.45, -0.95, CHROME, Mat.Metal)
		P(m, "Console", 0.9, 0.6, 0.15, 0, 3.75, -1.3, "#1A1A1A", nil, { rot = CFrame.Angles(math.rad(-25), 0, 0) })
		for i, x in ipairs({ -0.55, 0.55 }) do
			P(m, "PedalCrank" .. i, 0.12, 0.9, 0.12, x, 1.05, -0.25, CHROME, Mat.Metal)
			P(m, "Pedal" .. i, 0.4, 0.1, 0.5, x * 1.3, 0.65, -0.25, "#111111")
		end
		local lab = P(m, "BikeLabel", 0.02, 0.4, 1.4, 0.82, 0.5, 0, GOLD)
		T(lab, "MASON REHAB", { color = GREEN, face = Enum.NormalId.Right })
	end)

	-- Foam roller rack on a wall with resistance bands.
	def("ATFoamRollerRack", function(m, e)
		local w, dp = 3, 1.4
		for i, x in ipairs({ -w / 2 + 0.1, w / 2 - 0.1 }) do
			P(m, "RackSide" .. i, 0.15, 4.2, dp, x, 2.1, dp / 2, "#333333", Mat.Metal, { solid = true })
		end
		P(m, "RackBase", w, 0.2, dp, 0, 0.1, dp / 2, "#333333", Mat.Metal, { solid = true })
		P(m, "RackRail", w, 0.12, 0.12, 0, 2.6, dp - 0.1, "#333333", Mat.Metal)
		local cols = { "#1F5FAE", "#111111", "#E67E22", "#1F5FAE", "#7D3C98" }
		for i = 1, 5 do
			local x = -w / 2 + 0.4 + (i - 1) * 0.55
			P(m, "FoamRoller" .. i, 3.0, 0.5, 0.5, x, 1.7, dp / 2, cols[i], RUBBER_MAT, { shape = CYL, rot = CYL_Y })
		end
		P(m, "BandHook", w - 0.4, 0.1, 0.1, 0, 4.0, 0.2, CHROME, Mat.Metal)
		for i, c in ipairs({ "#F1C40F", "#E74C3C", "#27AE60", "#2E86C1", "#111111" }) do
			P(m, "ResistanceBand" .. i, 0.12, 1.6, 0.04, -1.0 + (i - 1) * 0.5, 3.2, 0.25, c, Mat.Fabric)
		end
		local lab = P(m, "RackLabel", 2.4, 0.4, 0.02, 0, 4.45, 0.05, GREEN)
		T(lab, "ROLL OUT  -  REHAB", { color = GOLD })
	end)

	-- Stability ball rack on a wall: two balls low, one on top.
	def("ATStabilityBalls", function(m, e)
		local w, dp = 4, 2.2
		P(m, "BallRackBase", w, 0.2, dp, 0, 0.1, dp / 2, "#333333", Mat.Metal, { solid = true })
		for i, x in ipairs({ -w / 2 + 0.1, w / 2 - 0.1 }) do
			P(m, "BallRackSide" .. i, 0.15, 2.4, dp, x, 1.2, dp / 2, "#333333", Mat.Metal, { solid = true })
		end
		P(m, "BallRackTop", w, 0.15, 0.15, 0, 2.35, dp / 2, "#333333", Mat.Metal)
		P(m, "StabilityBall1", 1.9, 1.9, 1.9, -0.95, 1.15, dp / 2, "#2E6FD8", RUBBER_MAT, { shape = BALL, solid = true })
		P(m, "StabilityBall2", 1.9, 1.9, 1.9, 0.95, 1.15, dp / 2, "#7A7F85", RUBBER_MAT, { shape = BALL, solid = true })
		P(m, "StabilityBall3", 1.7, 1.7, 1.7, 0, 3.25, dp / 2, "#E0A21B", RUBBER_MAT, { shape = BALL })
	end)

	-- Ice machine with storage bin and scoop, against a wall.
	def("ATIceMachine", function(m, e)
		local w, dp = 3, 2.6
		P(m, "IceBin", w, 3.2, dp, 0, 1.6, dp / 2, STEEL, Mat.Metal, { solid = true })
		P(m, "IceHead", w, 2.2, dp - 0.2, 0, 4.3, (dp - 0.2) / 2, "#D5D8DC", Mat.Metal, { solid = true })
		P(m, "BinFlap", w - 0.6, 1.0, 0.08, 0, 2.6, dp + 0.04, "#9AA0A6", Mat.Metal)
		P(m, "BinFlapHandle", 1.6, 0.12, 0.12, 0, 3.0, dp + 0.12, "#2A2A2A")
		P(m, "HeadVent", w - 0.6, 0.6, 0.05, 0, 3.8, dp - 0.18, "#5D6D7E", Mat.Metal)
		local lab = P(m, "IceLabel", 1.8, 0.5, 0.03, 0, 4.7, dp - 0.18, "#1F4E9A")
		T(lab, "ICE", { color = "#FFFFFF" })
		local note = P(m, "IceNote", 1.4, 0.9, 0.02, 0, 1.6, dp + 0.02, "#FFFDE7")
		T(note, "USE THE SCOOP\nNO HANDS", { color = "#C0392B", font = Enum.Font.Code })
		P(m, "ScoopHolder", 0.6, 0.8, 0.4, w / 2 + 0.3, 3.4, dp - 0.4, "#ECF0F1")
		P(m, "IceScoop", 0.35, 0.9, 0.35, w / 2 + 0.3, 3.6, dp - 0.4, "#ECF0F1")
	end)

	-- Stainless whirlpool tub with turbine, against a wall.
	def("ATWhirlpool", function(m, e)
		local w, dp, h = 5, 3, 2.8
		P(m, "TubBody", w, h, dp, 0, h / 2, dp / 2, STEEL, Mat.Metal, { solid = true })
		P(m, "TubRim", w + 0.2, 0.15, dp + 0.2, 0, h + 0.075, dp / 2, CHROME, Mat.Metal, { solid = true })
		P(m, "TubWater", w - 0.4, 0.05, dp - 0.4, 0, h + 0.17, dp / 2, "#9FD3E0", Mat.Glass, { t = 0.35 })
		local tx = w / 2 - 0.7
		P(m, "TurbineColumn", 0.25, 2.2, 0.25, tx, h + 0.9, 0.5, CHROME, Mat.Metal)
		P(m, "TurbineMotor", 1.0, 0.9, 0.9, tx, h + 2.1, 0.5, "#D5D8DC", Mat.Metal, { shape = CYL, rot = CYL_Y })
		P(m, "TurbineArm", 0.2, 0.2, 1.1, tx, h + 0.6, 1.0, CHROME, Mat.Metal)
		local lab = P(m, "TubLabel", 2.0, 0.45, 0.03, -0.8, h - 0.5, dp + 0.02, GREEN)
		T(lab, "WHIRLPOOL - 10 MIN MAX", { color = GOLD })
	end)

	-- Heat-pack cabinet (hydrocollator style): open the hinged Lid to take a heat pack. The prompt and
	-- lid motion are wired after placement (see buildTraining). Part names: CabinetBody, Lid, LidHandle.
	def("ATHeatPackCabinet", function(m, e)
		local w, dp = 3.2, 2.2
		for i, xz in ipairs({ { -1, 0.25 }, { 1, 0.25 }, { -1, dp - 0.25 }, { 1, dp - 0.25 } }) do
			P(m, "CabinetLeg" .. i, 0.25, 0.4, 0.25, xz[1] * (w / 2 - 0.25), 0.2, xz[2], "#333333", Mat.Metal, { solid = true })
		end
		P(m, "CabinetBody", w, 2.6, dp, 0, 1.7, dp / 2, STEEL, Mat.Metal, { solid = true })
		P(m, "TankWallF", w, 0.5, 0.1, 0, 3.25, dp - 0.05, STEEL, Mat.Metal, { solid = true })
		P(m, "TankWallB", w, 0.5, 0.1, 0, 3.25, 0.05, STEEL, Mat.Metal, { solid = true })
		P(m, "TankWallL", 0.1, 0.5, dp, -w / 2 + 0.05, 3.25, dp / 2, STEEL, Mat.Metal, { solid = true })
		P(m, "TankWallR", 0.1, 0.5, dp, w / 2 - 0.05, 3.25, dp / 2, STEEL, Mat.Metal, { solid = true })
		-- rb20: no decorative packs; the real HeatPack item is placed in the tank at runtime (section 6)
		P(m, "Lid", w + 0.1, 0.18, dp + 0.1, 0, 3.59, dp / 2 + 0.02, "#AEB4BA", Mat.Metal)
		P(m, "LidHandle", 1.4, 0.15, 0.15, 0, 3.6, dp + 0.15, "#2A2A2A")
		local lab = P(m, "CabinetLabel", 2.6, 0.7, 0.03, 0, 2.5, dp + 0.02, GREEN)
		T(lab, "HEAT PACKS", { color = GOLD })
		local sub = P(m, "CabinetSubLabel", 2.6, 0.45, 0.03, 0, 1.8, dp + 0.02, "#FFFDE7")
		T(sub, "HYDROCOLLATOR 160F - TAKE ONE", { color = "#222222", font = Enum.Font.Code })
		P(m, "Thermostat", 0.5, 0.5, 0.05, w / 2 - 0.5, 1.1, dp + 0.03, "#1A1A1A", nil, { shape = CYL, rot = CYL_Z })
	end)
end

-- rbLYNN: Linn Gym wall dressing kinds (neutral, no lights, no Neon, SurfaceGui LightInfluence 1 via T()).
-- Local frame: X along the wall, Y up, d = out from the wall. Depths stay <= 0.6 (rack <= 1.2).
do
	local P, T = Builders._P, Builders._T
	local Mat = Enum.Material
	local CYL_Y = CFrame.Angles(0, 0, math.rad(90))
	local CYL_Z = CFrame.Angles(0, math.rad(90), 0)
	local GREEN, GOLD = "#005239", "#FFC733"
	if Builders.LynnPennant == nil then
		Builders.LynnPennant = function(m, e)
			local w, h, y = e.w or 2.4, e.h or 4.5, e.y or 9
			P(m, "PennantRod", w + 0.4, 0.12, 0.12, 0, y + h / 2 + 0.1, 0.1, "#B0B0B0", Mat.Metal)
			P(m, "PennantCloth", w, h * 0.72, 0.06, 0, y + h / 2 - h * 0.36, 0.08, GREEN, Mat.Fabric)
			P(m, "PennantStripe", w, 0.3, 0.07, 0, y + h / 2 - 0.45, 0.1, GOLD, Mat.Fabric)
			local tip = Instance.new("WedgePart")
			tip.Name = "PennantTip"
			tip.Size = Vector3.new(0.06, h * 0.28, w / 2)
			tip.Anchored = true
			tip.CanCollide = false
			tip.CanQuery = false
			tip.CanTouch = false
			tip.Material = Mat.Fabric
			tip.Color = Color3.fromHex(GREEN)
			tip.TopSurface = Enum.SurfaceType.Smooth
			tip.BottomSurface = Enum.SurfaceType.Smooth
			local yc = y - h / 2 + h * 0.14
			tip.CFrame = CFrame.new(-w / 4, yc, -0.08) * CFrame.Angles(0, math.rad(-90), 0) * CFrame.Angles(math.rad(180), 0, 0)
			tip.Parent = m
			local tip2 = tip:Clone()
			tip2.CFrame = CFrame.new(w / 4, yc, -0.08) * CFrame.Angles(0, math.rad(90), 0) * CFrame.Angles(math.rad(180), 0, 0)
			tip2.Parent = m
		end
	end
	if Builders.LynnScheduleBoard == nil then
		Builders.LynnScheduleBoard = function(m, e)
			local w, h, y = e.w or 5, e.h or 3.2, e.y or 7
			P(m, "BoardFrame", w + 0.3, h + 0.3, 0.1, 0, y, 0.05, "#6B4A2B", Mat.Wood)
			local face = P(m, "BoardFace", w, h, 0.06, 0, y, 0.13, "#F2F0E6")
			P(m, "BoardHeader", w, 0.7, 0.02, 0, y + h / 2 - 0.35, 0.17, GREEN)
			local hdr = m:FindFirstChild("BoardHeader")
			T(hdr, "TEAM SCHEDULE", { color = GOLD })
			-- generic rows only: day names, no real dates, opponents or times
			local rows = { "MON", "TUE", "WED", "THU", "FRI" }
			for i, r in ipairs(rows) do
				local ry = y + h / 2 - 0.95 - (i - 1) * 0.42
				P(m, "BoardRow" .. i, w - 0.6, 0.03, 0.01, 0, ry - 0.18, 0.165, "#B8B4A8")
				local lab = P(m, "BoardDay" .. i, 1.0, 0.36, 0.01, -w / 2 + 0.85, ry, 0.165, "#F2F0E6")
				T(lab, r, { color = "#1F3F3A", font = Enum.Font.Gotham })
			end
		end
	end
	if Builders.LynnExtinguisher == nil then
		Builders.LynnExtinguisher = function(m, e)
			local y = e.y or 3.6
			P(m, "ExtBracket", 0.9, 0.9, 0.08, 0, y, 0.04, "#3A3A3A", Mat.Metal)
			P(m, "ExtTank", 2.0, 0.5, 0.5, 0, y - 0.1, 0.34, "#B3201E", Mat.Metal, { shape = Enum.PartType.Cylinder, rot = CYL_Y })
			P(m, "ExtBand", 0.18, 0.54, 0.54, 0, y + 0.25, 0.34, "#1A1A1A", nil, { shape = Enum.PartType.Cylinder, rot = CYL_Y })
			P(m, "ExtNeck", 0.25, 0.22, 0.22, 0, y + 1.0, 0.34, "#2A2A2A", Mat.Metal, { shape = Enum.PartType.Cylinder, rot = CYL_Y })
			P(m, "ExtHandle", 0.5, 0.08, 0.12, 0.1, y + 1.18, 0.34, "#1A1A1A", Mat.Metal)
			P(m, "ExtHose", 0.08, 1.1, 0.08, 0.3, y + 0.45, 0.4, "#1A1A1A")
		end
	end
	if Builders.LynnBallRack == nil then
		Builders.LynnBallRack = function(m, e)
			-- floor-level wall rack, depth 1.1
			P(m, "RackBack", 4.2, 2.4, 0.06, 0, 1.25, 0.03, "#4A4F55", Mat.Metal)
			for i, yy in ipairs({ 0.35, 1.25, 2.15 }) do
				P(m, "RackShelf" .. i, 4.2, 0.06, 1.05, 0, yy, 0.55, "#6A7078", Mat.Metal)
			end
			P(m, "RackSideL", 0.06, 2.4, 1.05, -2.07, 1.25, 0.55, "#4A4F55", Mat.Metal)
			P(m, "RackSideR", 0.06, 2.4, 1.05, 2.07, 1.25, 0.55, "#4A4F55", Mat.Metal)
			P(m, "RackLip1", 4.2, 0.25, 0.05, 0, 0.5, 1.05, "#6A7078", Mat.Metal)
			P(m, "RackLip2", 4.2, 0.25, 0.05, 0, 1.4, 1.05, "#6A7078", Mat.Metal)
			local cols = { "#C8702A", "#D9D2B6", "#C8702A", "#D9D2B6" }
			for i, xx in ipairs({ -1.5, -0.5, 0.5, 1.5 }) do
				P(m, "RackBall" .. i, 0.8, 0.8, 0.8, xx, 0.78, 0.55, cols[i], Mat.SmoothPlastic, { shape = Enum.PartType.Ball })
			end
			for i, xx in ipairs({ -1.0, 0.0, 1.0 }) do
				P(m, "RackBallB" .. i, 0.75, 0.75, 0.75, xx, 1.66, 0.55, i == 2 and "#E8E4D0" or "#D9D2B6", Mat.SmoothPlastic, { shape = Enum.PartType.Ball })
			end
		end
	end
end

local placed, skipped, seen = 0, {}, {}
local sinceYield = 0 -- rb35
for _, e in ipairs(BAKED and {} or Config.Props) do
	sinceYield += 1
	if sinceYield >= 25 then sinceYield = 0 task.wait() end -- rb35: spread the prop build over several frames
	local skipPads = false
	if e.skipIfStructuralPads then
		local fixes = workspace:FindFirstChild("RacFloor1Fixes")
		if fixes and fixes:FindFirstChild("WallPad", true) then
			skipPads = true
		end
	end
	if e.enabled == false and e.worker4 and not BAKED then
		-- rb45: worker 4 builds this prop in RacTrainingProps
		print(string.format("RACDETAILS|FIX|%s|skipped|reason=owned by worker 4 RacTrainingProps", tostring(e.id)))
	end
	if e.enabled ~= false and skipPads then
		table.insert(skipped, tostring(e.id) .. " -> structural GymShell already pads the gym walls")
	elseif e.enabled ~= false then
		local ok, err = pcall(function()
			assert(type(e.id) == "string" and not seen[e.id], "missing or duplicate id")
			seen[e.id] = true
			local fn = Builders[e.kind]
			assert(type(fn) == "function", "unknown kind " .. tostring(e.kind))
			local model = Instance.new("Model")
			model.Name = e.modelName or e.id -- rbGYMPHOTO: optional instance name (Config id stays the key)
			fn(model, e)
			model.WorldPivot = CFrame.new()
			if e.collide == false then
				for _, p in ipairs(model:GetDescendants()) do
					if p:IsA("BasePart") then
						p.CanCollide = false
						p.CanQuery = false
					end
				end
			end
			local cf, why
			local attempts = 0
			local isBank = e.kind == "CubbyLockers"
			if isBank and e.wall then
				-- Locker banks never silently disappear: slide along the wall (placeWall), then nudge
				-- slightly off the wall, then shrink cellWidth in steps down to 1.4 and retry.
				local baseCell = e.cellWidth or e.cubbyWidth or e.lw or 2.0
				local cells = { baseCell }
				local c = baseCell
				while c - 0.1 >= 1.4 - 1e-6 do
					c -= 0.1
					table.insert(cells, math.floor(c * 100 + 0.5) / 100)
				end
				if cells[#cells] > 1.4 then
					table.insert(cells, 1.4)
				end
				local offsets = { 0, 0.25, 0.4 }
				local slides = e.slides or { 0, 0.5, -0.5, 1, -1, 1.5, -1.5, 2, -2, 3, -3 }
				local done = false
				for _, cell in ipairs(cells) do
					if done then break end
					if cell ~= baseCell or model:GetAttribute("Built") == nil then
						if model:GetAttribute("Built") ~= nil then
							model:ClearAllChildren()
							local e2 = table.clone(e)
							e2.cellWidth = cell
							e2.cubbyWidth = nil
							e2.lw = nil
							fn(model, e2)
							model.WorldPivot = CFrame.new()
							if e.collide == false then
								for _, pp in ipairs(model:GetDescendants()) do
									if pp:IsA("BasePart") then
										pp.CanCollide = false
										pp.CanQuery = false
									end
								end
							end
						end
						model:SetAttribute("Built", true)
					end
					e.cellWidth = cell
					for _, off in ipairs(offsets) do
						e.wallOffset = off
						e.slides = slides
						attempts += #slides
						cf, why = placeWall(e, model)
						if cf then
							done = true
							break
						end
					end
				end
				e.wallOffset = nil
			elseif e.wall then
				cf, why = placeWall(e, model)
				if e.rb48Fallback then
					-- rb48: if the configured spot fails, try the same wall at +-4 / +-8 studs along it
					-- (and, for e.rb48LiftFallback, 2 studs higher) before giving up. Log which spot won.
					local firstWhy = why
					local won = cf and string.format("configured spot (slide %.1f)", e._wonSlide or 0) or nil
					if not cf then
						local savedSlides, savedLift = e.slides, e.lift
						local lifts = { 0 }
						if e.rb48LiftFallback then
							table.insert(lifts, 2)
						end
						for _, dl in ipairs(lifts) do
							if cf then break end
							for _, off in ipairs(dl == 0 and { 4, -4, 8, -8 } or { 0, 4, -4, 8, -8 }) do
								e.slides = { off }
								e.lift = (savedLift or 0) + dl
								if e.lift == 0 then e.lift = savedLift end
								local c2, w2 = placeWall(e, model)
								print(string.format("RACDETAILS|FIX|%s|try|along=%+.1f|lift=%.1f|%s", e.id, off, e.lift or 0, c2 and "ok" or ("fail: " .. tostring(w2))))
								if c2 then
									cf = c2
									won = string.format("fallback along %+.1f, lift %.1f", off, e.lift or 0)
									break
								end
							end
						end
						e.slides, e.lift = savedSlides, savedLift
						if not cf then
							why = firstWhy
						end
					end
					e._rb48Won = won
				end
			else
				cf, why = placeFree(e, model)
			end
			if e.lockerDoor then
				local dx, dy, dz = e.at[1], 0, e.at[2]
				if cf then
					dx, dy, dz = cf.Position.X, cf.Position.Y, cf.Position.Z
				end
				print(string.format("LOCKER|%s|%.2f,%.2f,%.2f|%.1f|%.2f|source=%s%s", tostring(e.id), dx, dy, dz, e.yaw or 0, e.w or 4.0, e.doorSource or "config", cf and "" or ("|FAILED " .. tostring(why))))
			end
			if isBank or e.lockerDoor then
				local px, py, pz, yaw = 0, 0, 0, 0
				if cf then
					px, py, pz = cf.Position.X, cf.Position.Y, cf.Position.Z
					local lv = cf.LookVector
					yaw = math.deg(math.atan2(-lv.X, -lv.Z))
				end
				local lw = e.cellWidth or 2.0
				print(string.format("LOCKER|%s|%.2f,%.2f,%.2f|%.0f|%.2f|%d|%d%s", tostring(e.id), px, py, pz, yaw, lw, e.names and #e.names or 0, attempts, cf and "" or ("|FAILED " .. tostring(why))))
			end
			if not cf then
				model:Destroy()
				error(why or "no valid spot", 0)
			end
			model:PivotTo(cf)
			if e.lockerDoor then
				-- rb8: B.LockerRoomDoor sets PrimaryPart = EntryLeaf, so the model's pivot is the leaf centre,
				-- not the frame bottom (local Y 0). PivotTo(cf) put the leaf centre at floor level and the
				-- door sat ~3.35 studs into the floor. Seat the lowest frame/leaf part on the floor instead.
				local floorY = cf.Position.Y
				local bottom = math.huge
				for _, p in ipairs(model:GetDescendants()) do
					if p:IsA("BasePart") and p.Transparency < 1 then
						local cf2, sz = p.CFrame, p.Size
						local hy = 0.5 * (math.abs(cf2.RightVector.Y) * sz.X + math.abs(cf2.UpVector.Y) * sz.Y + math.abs(cf2.LookVector.Y) * sz.Z)
						bottom = math.min(bottom, p.Position.Y - hy)
					end
				end
				if bottom < math.huge then
					local dy = floorY - bottom
					if math.abs(dy) > 0.005 then
						model:PivotTo(model:GetPivot() + Vector3.new(0, dy, 0))
					end
					print(string.format("LOCKER|doorfloor|%s|floor %.2f|bottom %.2f|raised %.2f", tostring(e.id), floorY, bottom, dy))
				end
			end
			if e.fix then
				-- rb43: n = direction the prop faces (away from its wall)
				local lv = cf.LookVector
				-- rb48: lv points away from the wall (into the room); -lv points toward the wall
				local n = Vector3.new(-lv.X, 0, -lv.Z)
				n = n.Magnitude > 0.5 and n.Unit or Vector3.zAxis
				local face = -n
				local hit = cast(cf.Position + n * 0.5 + Vector3.new(0, 3, 0), -n * 4)
				local wp = hit and hit.Position or cf.Position
				local wallName
				if math.abs(face.X) > math.abs(face.Z) then
					wallName = face.X > 0 and "east wall (faces +X)" or "west wall (faces -X)"
				else
					wallName = face.Z > 0 and "south wall (faces +Z)" or "north wall (faces -Z)"
				end
				print(string.format("RACDETAILS|FIX|%s|placed|pos=%.2f,%.2f,%.2f|wall=%s at %.2f,%.2f,%.2f|lift=%.1f", e.id, cf.Position.X, cf.Position.Y, cf.Position.Z, wallName, wp.X, wp.Y, wp.Z, e.lift or 0))
				if e.rb48Fallback then
					print(string.format("RACDETAILS|FIX|%s|won=%s|pos=%.2f,%.2f,%.2f", e.id, tostring(e._rb48Won), cf.Position.X, cf.Position.Y, cf.Position.Z))
				end
			end
			if e.id == "MVB_GreenBruteBin" or e.id == "WVB_GreenBruteBin" then -- rbLOCK2: women's green bin gets the same end-room treatment
				-- rb51b: Gabe chose the back wall. The end room (south wall inner face Z 4.00, end wall south face Z 5.78)
				-- is only 1.78 deep, so shrink the bin to 0.6 (footprint ~1.53 x 1.44) and seat it flush on the south wall,
				-- east side X -13.0, clear of the west shelves and the doorway line X -19.22..-15.02.
				-- rbSWAP: men's (+X) green bin sits on the west side of its end room (-9.50); women's (-X) sits on the east side (-13.00)
				local SOUTH_FACE, TARGET_X, K = 4.00, -9.50, 0.6
				if e.id == "WVB_GreenBruteBin" then
					TARGET_X = -13.00
				end
				-- rbSWEEP: the placed pivot is cf (WorldPivot identity, seated on the floor by placeFree/placeWall).
				-- Read it from cf instead of model:GetPivot() so the block also runs where GetPivot is unavailable.
				local floorY = cf.Position.Y
				local pivotPos = cf.Position
				local function bounds()
					local mn = Vector3.new(math.huge, math.huge, math.huge)
					local mx = Vector3.new(-math.huge, -math.huge, -math.huge)
					for _, q in ipairs(model:GetDescendants()) do
						if q:IsA("BasePart") then
							local c2, s2 = q.CFrame, q.Size
							local ex = Vector3.new(
								0.5 * (math.abs(c2.RightVector.X) * s2.X + math.abs(c2.UpVector.X) * s2.Y + math.abs(c2.LookVector.X) * s2.Z),
								0.5 * (math.abs(c2.RightVector.Y) * s2.X + math.abs(c2.UpVector.Y) * s2.Y + math.abs(c2.LookVector.Y) * s2.Z),
								0.5 * (math.abs(c2.RightVector.Z) * s2.X + math.abs(c2.UpVector.Z) * s2.Y + math.abs(c2.LookVector.Z) * s2.Z))
							mn = Vector3.new(math.min(mn.X, q.Position.X - ex.X), math.min(mn.Y, q.Position.Y - ex.Y), math.min(mn.Z, q.Position.Z - ex.Z))
							mx = Vector3.new(math.max(mx.X, q.Position.X + ex.X), math.max(mx.Y, q.Position.Y + ex.Y), math.max(mx.Z, q.Position.Z + ex.Z))
						end
					end
					return mn, mx
				end
				local b0mn, b0mx = bounds()
				local okS, errS = pcall(function()
					model:ScaleTo(model:GetScale() * K)
				end)
				local mn, mx = bounds()
				local dx = TARGET_X - (mn.X + mx.X) / 2
				local dz = SOUTH_FACE - mn.Z
				local dy = floorY - mn.Y
				local shift = Vector3.new(dx, dy, dz) -- rbSWEEP: same rigid move as PivotTo(GetPivot() + shift), done per part
				for _, q in ipairs(model:GetDescendants()) do
					if q:IsA("BasePart") then
						q.CFrame = q.CFrame + shift
					end
				end
				pivotPos = pivotPos + shift
				mn, mx = bounds()
				print(string.format(
					"RACDETAILS|RB51B|" .. e.id .. "|scale=%.2f%s|before=%.2fx%.2f|after X %.2f..%.2f (%.2f) Z %.2f..%.2f (%.2f)|bottom Y %.3f floor %.3f|south gap %.3f|pos=%.2f,%.2f,%.2f",
					model:GetScale(), okS and "" or (" SCALE FAILED " .. tostring(errS)), b0mx.X - b0mn.X, b0mx.Z - b0mn.Z,
					mn.X, mx.X, mx.X - mn.X, mn.Z, mx.Z, mx.Z - mn.Z, mn.Y, floorY, mn.Z - SOUTH_FACE,
					pivotPos.X, pivotPos.Y, pivotPos.Z))
			end
			if e.mvbMove then
				local pp = model:GetPivot().Position
				print(string.format("RACDETAILS|MOVE|%s|pos=%.2f,%.2f,%.2f", e.id, pp.X, pp.Y, pp.Z))
			end
			model:SetAttribute("RacDetailId", e.id)
			model:SetAttribute("Kind", e.kind)
			model:SetAttribute("Room", e.room or "")
			model.Parent = roomFolder(e.room)
		end)
		if ok then
			placed += 1
		else
			table.insert(skipped, tostring(e.id) .. " -> " .. tostring(err))
			if e.fix then
				print(string.format("RACDETAILS|FIX|%s|skipped|reason=%s", tostring(e.id), tostring(err)))
			end
		end
	end
end

if not BAKED then
	folder:SetAttribute("Placed", placed)
	folder:SetAttribute("Skipped", table.concat(skipped, "\n"))
	print(string.format("[RacDetails] placed %d props, skipped %d", placed, #skipped))
end
for _, s in ipairs(skipped) do
	warn("[RacDetails] skipped " .. s)
end

-- rbLYNN: Linn Gym wall dressing summary. Counts the rbLYNN items that were placed and logs each one.
task.spawn(function()
if not BAKED then
	local okLY, errLY = pcall(function()
		task.wait(3)
		local ids = { "Linn_Pennant_W1", "Linn_Clock_W1", "Linn_TextBanner_S1", "Linn_ScheduleBoard_S1", "Linn_Extinguisher_E1", "Linn_BallRack_E1" }
		local room = folder:FindFirstChild("LinnGym")
		local skipText = tostring(folder:GetAttribute("Skipped") or "")
		local placedN, skippedN = 0, 0
		for _, id in ipairs(ids) do
			local model = nil
			if room then
				for _, ch in ipairs(room:GetChildren()) do
					if ch:GetAttribute("RacDetailId") == id then
						model = ch
						break
					end
				end
			end
			if model then
				placedN += 1
				local mn, mx
				local cf, sz = model:GetBoundingBox()
				local p = cf.Position
				local lights, neon, glowGui = 0, 0, 0
				for _, d in ipairs(model:GetDescendants()) do
					if d:IsA("Light") then lights += 1 end
					if d:IsA("BasePart") and d.Material == Enum.Material.Neon then neon += 1 end
					if d:IsA("SurfaceGui") and d.LightInfluence < 1 then glowGui += 1 end
				end
				local chestD = math.sqrt((p.X - 13.6) ^ 2 + (p.Z + 119.4) ^ 2)
				print(string.format("RACLYNN|ITEM|%s|placed|pos=%.2f,%.2f,%.2f|size=%.2f,%.2f,%.2f|chestDist=%.1f|lights=%d|neon=%d|glowGui=%d",
					id, p.X, p.Y, p.Z, sz.X, sz.Y, sz.Z, chestD, lights, neon, glowGui))
			else
				skippedN += 1
				local why = "not placed"
				for line in string.gmatch(skipText, "[^\n]+") do
					if string.sub(line, 1, #id + 4) == id .. " -> " then
						why = string.sub(line, #id + 5)
					end
				end
				print(string.format("RACLYNN|ITEM|%s|skipped|reason=%s", id, why))
			end
		end
		print(string.format("RACLYNN|SUMMARY|placed=%d|skipped=%d", placedN, skippedN))
	end)
	if not okLY then
		warn("[RacDetails] rbLYNN summary failed: " .. tostring(errLY))
	end
end
end)

-- rb45/rb50: men's cubby banks (one row each) + roster check (reads the nameplates that were actually built)
if not BAKED then
	local mens = folder:FindFirstChild("MensVBLockerRoom")
	local roster = nil
	for _, lay in ipairs(Config.LockerLayouts or {}) do
		if lay.prefix == "MVB" then roster = lay.roster end
	end
	local plateText = {}
	local function scanTier(bank, bankName, tier)
		local cells, z0, z1, x0, x1, y0, y1 = 0, math.huge, -math.huge, math.huge, -math.huge, math.huge, -math.huge
		for _, p in ipairs(bank:GetDescendants()) do
			if p:IsA("BasePart") then
				local cf2, sz = p.CFrame, p.Size
				local hz = 0.5 * (math.abs(cf2.RightVector.Z) * sz.X + math.abs(cf2.UpVector.Z) * sz.Y + math.abs(cf2.LookVector.Z) * sz.Z)
				local hx = 0.5 * (math.abs(cf2.RightVector.X) * sz.X + math.abs(cf2.UpVector.X) * sz.Y + math.abs(cf2.LookVector.X) * sz.Z)
				local hy = 0.5 * (math.abs(cf2.RightVector.Y) * sz.X + math.abs(cf2.UpVector.Y) * sz.Y + math.abs(cf2.LookVector.Y) * sz.Z)
				z0, z1 = math.min(z0, p.Position.Z - hz), math.max(z1, p.Position.Z + hz)
				x0, x1 = math.min(x0, p.Position.X - hx), math.max(x1, p.Position.X + hx)
				y0, y1 = math.min(y0, p.Position.Y - hy), math.max(y1, p.Position.Y + hy)
				if string.sub(p.Name, 1, 9) == "Nameplate" then
					cells += 1
					for _, g in ipairs(p:GetDescendants()) do
						if g:IsA("TextLabel") and string.find(g.Text, "#", 1, true) then
							table.insert(plateText, g.Text)
						end
					end
				end
			end
		end
		local cw = cells > 0 and (z1 - z0) / cells or 0
		local wall = bankName == "MVB_Cubbies_Right" and "west wall (-X)" or "east wall (+X)"
		print(string.format("LOCKER|MVB|bank=%s|row=%d|cells=%d|cw=%.2f|ch=%.2f|z=%.2f..%.2f|y=%.2f..%.2f|x=%.2f..%.2f|wall=%s", bankName, tier, cells, cw, y1 - y0, z0, z1, y0, y1, x0, x1, wall))
	end
	if mens then
		for _, bankName in ipairs({ "MVB_Cubbies_Right", "MVB_Cubbies_Left" }) do
			local bank = mens:FindFirstChild(bankName)
			if bank then
				scanTier(bank, bankName, 1)
			else
				print(string.format("LOCKER|MVB|bank=%s|row=1|cells=0|cw=0|ch=0|z=none|missing bank", bankName))
			end
		end
	end
	if roster then
		local placedN, missing, gabe = 0, {}, false
		for _, pl in ipairs(roster) do
			local found = false
			for _, t in ipairs(plateText) do
				local num = string.match(t, "#(%d+)")
				if num and tonumber(num) == tonumber(pl[1]) then found = true break end
			end
			if found then
				placedN += 1
				if tonumber(pl[1]) == 11 then gabe = true end
			else
				table.insert(missing, tostring(pl[1]) .. " " .. tostring(pl[2]))
			end
		end
		print(string.format("LOCKER|MVB|ROSTER|placed=%d/%d|missing=%s|#11 Gabe Metcalf=%s", placedN, #roster, #missing == 0 and "none" or table.concat(missing, ","), gabe and "yes" or "no"))
	end
end

-- rb59: women's cubby banks (one row each) + roster check, same as the men's block above (reads the nameplates actually built)
if not BAKED then
	local womens = folder:FindFirstChild("WomensVBLockerRoom")
	local wroster = nil
	for _, lay in ipairs(Config.LockerLayouts or {}) do
		if lay.prefix == "WVB" then wroster = lay.roster end
	end
	local wPlateText = {}
	local function wScan(bank, bankName)
		local cells, z0, z1, x0, x1, y0, y1 = 0, math.huge, -math.huge, math.huge, -math.huge, math.huge, -math.huge
		for _, p in ipairs(bank:GetDescendants()) do
			if p:IsA("BasePart") then
				local cf2, sz = p.CFrame, p.Size
				local hz = 0.5 * (math.abs(cf2.RightVector.Z) * sz.X + math.abs(cf2.UpVector.Z) * sz.Y + math.abs(cf2.LookVector.Z) * sz.Z)
				local hx = 0.5 * (math.abs(cf2.RightVector.X) * sz.X + math.abs(cf2.UpVector.X) * sz.Y + math.abs(cf2.LookVector.X) * sz.Z)
				local hy = 0.5 * (math.abs(cf2.RightVector.Y) * sz.X + math.abs(cf2.UpVector.Y) * sz.Y + math.abs(cf2.LookVector.Y) * sz.Z)
				z0, z1 = math.min(z0, p.Position.Z - hz), math.max(z1, p.Position.Z + hz)
				x0, x1 = math.min(x0, p.Position.X - hx), math.max(x1, p.Position.X + hx)
				y0, y1 = math.min(y0, p.Position.Y - hy), math.max(y1, p.Position.Y + hy)
				if string.sub(p.Name, 1, 9) == "Nameplate" then
					cells += 1
					for _, gdesc in ipairs(p:GetDescendants()) do
						if gdesc:IsA("TextLabel") and string.find(gdesc.Text, "#", 1, true) then
							table.insert(wPlateText, gdesc.Text)
						end
					end
				end
			end
		end
		local cw = cells > 0 and (z1 - z0) / cells or 0
		local wall = bankName == "WVB_Cubbies_Right" and "west wall (-X)" or "east wall (+X)"
		print(string.format("LOCKER|WVB|bank=%s|row=1|cells=%d|cw=%.2f|ch=%.2f|z=%.2f..%.2f|y=%.2f..%.2f|x=%.2f..%.2f|wall=%s", bankName, cells, cw, y1 - y0, z0, z1, y0, y1, x0, x1, wall))
	end
	for _, bankName in ipairs({ "WVB_Cubbies_Right", "WVB_Cubbies_Left" }) do
		local bank = womens and womens:FindFirstChild(bankName)
		if bank then
			wScan(bank, bankName)
		else
			local why = "missing bank"
			for _, sk in ipairs(skipped) do
				if string.sub(sk, 1, #bankName + 4) == bankName .. " -> " then
					why = "skipped: " .. string.sub(sk, #bankName + 5)
				end
			end
			print(string.format("LOCKER|WVB|bank=%s|row=1|cells=0|cw=0|ch=0|z=none|%s", bankName, why))
		end
	end
	if wroster then
		local placedN, missing = 0, {}
		for _, pl in ipairs(wroster) do
			local found = false
			for _, tx in ipairs(wPlateText) do
				local num = string.match(tx, "#(%d+)")
				if num and tonumber(num) == tonumber(pl[1]) then found = true break end
			end
			if found then
				placedN += 1
			else
				table.insert(missing, tostring(pl[1]) .. " " .. tostring(pl[2]))
			end
		end
		print(string.format("LOCKER|WVB|ROSTER|placed=%d/%d|missing=%s", placedN, #wroster, #missing == 0 and "none" or table.concat(missing, ",")))
	end
end

-- rbWVBPOLISH (rbSWAP: women's is now -X, X -22.76..-11.48, Z 3.5..33.1). Changes nothing.
-- Reports the GM tile logo (present + bounds, or missing), the All-Americans banner, roster nameplates per bank,
-- cabinet panels and how many of them touch their own frame/hinge/pull (gap <= 0.02), and lights/neon in the room.
task.spawn(function()
	local okWV, errWV = pcall(function()
		task.wait(3)
		local function bounds(inst)
			local lo = Vector3.new(math.huge, math.huge, math.huge)
			local hi = -lo
			local n = 0
			for _, p in ipairs(inst:GetDescendants()) do
				if p:IsA("BasePart") then
					local cf, sz = p.CFrame, p.Size
					local ex = Vector3.new(
						0.5 * (math.abs(cf.RightVector.X) * sz.X + math.abs(cf.UpVector.X) * sz.Y + math.abs(cf.LookVector.X) * sz.Z),
						0.5 * (math.abs(cf.RightVector.Y) * sz.X + math.abs(cf.UpVector.Y) * sz.Y + math.abs(cf.LookVector.Y) * sz.Z),
						0.5 * (math.abs(cf.RightVector.Z) * sz.X + math.abs(cf.UpVector.Z) * sz.Y + math.abs(cf.LookVector.Z) * sz.Z))
					lo = lo:Min(p.Position - ex)
					hi = hi:Max(p.Position + ex)
					n += 1
				end
			end
			return lo, hi, n
		end
		local rd = workspace:FindFirstChild("RacDetails")
		local womens = rd and rd:FindFirstChild("WomensVBLockerRoom")
		local gm = womens and womens:FindFirstChild("WVB_GMTileLogo")
		local gmText = "missing"
		if gm then
			local lo, hi, n = bounds(gm)
			if n > 0 then
				gmText = string.format("present X %.2f..%.2f Y %.2f..%.2f Z %.2f..%.2f", lo.X, hi.X, lo.Y, hi.Y, lo.Z, hi.Z)
			end
		end
		local banner = womens and womens:FindFirstChild("WVB_AllAmericansBanner")
		local plates = { Left = 0, Right = 0 }
		local panels, attached = 0, 0
		for _, side in ipairs({ "Left", "Right" }) do
			local bank = womens and womens:FindFirstChild("WVB_Cubbies_" .. side)
			if bank then
				for _, p in ipairs(bank:GetChildren()) do
					if p:IsA("BasePart") and string.sub(p.Name, 1, 9) == "Nameplate" then
						plates[side] += 1
					end
					local idx = string.match(p.Name, "^CabinetPanel(%d+)$")
					if idx and p:IsA("BasePart") then
						panels += 1
						local plo, phi = bounds({ GetDescendants = function() return { p } end })
						local touch = false
						for _, q in ipairs(bank:GetChildren()) do
							if q ~= p and q:IsA("BasePart") and (string.match(q.Name, "^CabinetPanelFrame" .. idx .. "$") or string.match(q.Name, "^CabinetPanelFrameB" .. idx .. "$")
								or string.match(q.Name, "^CabinetHinge" .. idx .. "$") or string.match(q.Name, "^CabinetPull" .. idx .. "$") or string.match(q.Name, "^CabinetPullPost" .. idx .. "$")) then
								local qlo, qhi = bounds({ GetDescendants = function() return { q } end })
								if plo.X <= qhi.X + 0.02 and qlo.X <= phi.X + 0.02 and plo.Y <= qhi.Y + 0.02 and qlo.Y <= phi.Y + 0.02 and plo.Z <= qhi.Z + 0.02 and qlo.Z <= phi.Z + 0.02 then
									touch = true
									break
								end
							end
						end
						if touch then attached += 1 end
					end
				end
			end
		end
		local lights, neon = 0, 0
		for _, d in ipairs(workspace:GetDescendants()) do
			if d:IsA("BasePart") then
				local p = d.Position
				if p.X >= -22.76 and p.X <= -11.48 and p.Z >= 3.5 and p.Z <= 33.1 and p.Y >= -1 and p.Y <= 12 then
					if d.Material == Enum.Material.Neon and d.Transparency < 1 then neon += 1 end
					for _, c in ipairs(d:GetChildren()) do
						if c:IsA("Light") then lights += 1 end
					end
				end
			end
		end
		print(string.format("RACWVB|SUMMARY|gmtile=%s|banner=%s|plates=L%d+R%d|cabinetPanels=%d|panelsAttached=%d|lights=%d|neon=%d",
			gmText, banner and "present" or "missing", plates.Left, plates.Right, panels, attached, lights, neon))
	end)
	if not okWV then
		warn("[RacDetails] rbWVBPOLISH summary failed: " .. tostring(errWV))
	end
	-- rbSWAP: read-only swap verification summary
	local okSw, errSw = pcall(function()
		local rd = workspace:FindFirstChild("RacDetails")
		local mens = rd and rd:FindFirstChild("MensVBLockerRoom")
		local womens = rd and rd:FindFirstChild("WomensVBLockerRoom")
		local function countPlates(rm, prefix)
			local n = 0
			for _, side in ipairs({ "Left", "Right" }) do
				local b = rm and rm:FindFirstChild(prefix .. "_Cubbies_" .. side)
				if b then
					for _, d in ipairs(b:GetDescendants()) do
						if d:IsA("BasePart") and string.sub(d.Name, 1, 9) == "Nameplate" then n += 1 end
					end
				end
			end
			return n
		end
		local mP, wP = countPlates(mens, "MVB"), countPlates(womens, "WVB")
		local mE = mens and mens:FindFirstChild("MVB_LockerEntry")
		local wE = womens and womens:FindFirstChild("WVB_LockerEntry")
		local mLeaf = mE and mE:FindFirstChild("EntryLeaf")
		local wLeaf = wE and wE:FindFirstChild("EntryLeaf")
		local mStr = mLeaf and string.format("%.2f,%.2f", mLeaf.Position.X, mLeaf.Position.Z) or "missing"
		local wStr = wLeaf and string.format("%.2f,%.2f", wLeaf.Position.X, wLeaf.Position.Z) or "missing"
		local chestStr = "-3.20,31.70"
		for _, d in ipairs(workspace:GetDescendants()) do
			if d.Name == "LootChest_MensLocker" then
				local pp = d:IsA("Model") and d:GetPivot().Position or (d:IsA("BasePart") and d.Position)
				if pp then chestStr = string.format("%.2f,%.2f", pp.X, pp.Z) end
				break
			end
		end
		print(string.format("RACSWAP|SUMMARY|mens=+X|womens=-X|mensCode=25134|womensCode=70842|chest=%s|plates=M%d+W%d|mensEntry=%s|womensEntry=%s",
			chestStr, mP, wP, mStr, wStr))
	end)
	if not okSw then
		warn("[RacDetails] rbSWAP summary failed: " .. tostring(errSw))
	end
end)

-- rb60: gym reference pass diagnostics. Logs each RacDetails gym item's position, size and axis,
-- and states the volleyball net's orientation relative to the court's long and short axes.
if not BAKED then
	local gym = folder:FindFirstChild("RACGym")
	local function extOf(inst)
		local mn = Vector3.new(math.huge, math.huge, math.huge)
		local mx = Vector3.new(-math.huge, -math.huge, -math.huge)
		local list = inst:GetDescendants()
		if inst:IsA("BasePart") then table.insert(list, inst) end
		for _, q in ipairs(list) do
			if q:IsA("BasePart") then
				local c2, s2 = q.CFrame, q.Size
				local ex = Vector3.new(
					0.5 * (math.abs(c2.RightVector.X) * s2.X + math.abs(c2.UpVector.X) * s2.Y + math.abs(c2.LookVector.X) * s2.Z),
					0.5 * (math.abs(c2.RightVector.Y) * s2.X + math.abs(c2.UpVector.Y) * s2.Y + math.abs(c2.LookVector.Y) * s2.Z),
					0.5 * (math.abs(c2.RightVector.Z) * s2.X + math.abs(c2.UpVector.Z) * s2.Y + math.abs(c2.LookVector.Z) * s2.Z))
				mn = Vector3.new(math.min(mn.X, q.Position.X - ex.X), math.min(mn.Y, q.Position.Y - ex.Y), math.min(mn.Z, q.Position.Z - ex.Z))
				mx = Vector3.new(math.max(mx.X, q.Position.X + ex.X), math.max(mx.Y, q.Position.Y + ex.Y), math.max(mx.Z, q.Position.Z + ex.Z))
			end
		end
		return mn, mx
	end
	local function axisOf(mn, mx)
		local dx, dz = mx.X - mn.X, mx.Z - mn.Z
		if math.max(dx, dz) < 1.2 * math.min(dx, dz) then return "square/none" end
		return dx > dz and "X" or "Z"
	end
	if gym then
		local names = {}
		for _, ch in ipairs(gym:GetChildren()) do
			if string.sub(ch.Name, 1, 4) == "Gym_" then table.insert(names, ch.Name) end
		end
		table.sort(names)
		for _, nm in ipairs(names) do
			local mn, mx = extOf(gym:FindFirstChild(nm))
			if mn.X < math.huge then
				print(string.format("RACDETAILS|RB60|GYM|%s|pos=%.2f,%.2f,%.2f|size=%.2f,%.2f,%.2f|X %.2f..%.2f Z %.2f..%.2f|axis=%s",
					nm, (mn.X + mx.X) / 2, (mn.Y + mx.Y) / 2, (mn.Z + mx.Z) / 2, mx.X - mn.X, mx.Y - mn.Y, mx.Z - mn.Z, mn.X, mx.X, mn.Z, mx.Z, axisOf(mn, mx)))
			end
		end
		for _, nm in ipairs({ "Gym_Bleachers1", "Gym_Bleachers2", "Gym_Pad_E3" }) do
			if not gym:FindFirstChild(nm) then
				local why = "missing"
				for _, sk in ipairs(skipped) do
					if string.sub(sk, 1, #nm + 4) == nm .. " -> " then why = "skipped: " .. string.sub(sk, #nm + 5) end
				end
				print(string.format("RACDETAILS|RB60|GYM|%s|%s", nm, why))
			end
		end
		local court = gym:FindFirstChild("Gym_VBCourt")
		local net = gym:FindFirstChild("Gym_VolleyballNet")
		if court and net then
			-- court extent from the volleyball boundary lines only (Side1/Side2 run along the long axis, End1/End2 across it)
			local cmn = Vector3.new(math.huge, math.huge, math.huge)
			local cmx = Vector3.new(-math.huge, -math.huge, -math.huge)
			local nLines = 0
			for _, q in ipairs(court:GetDescendants()) do
				if q:IsA("BasePart") and (q.Name == "Side1" or q.Name == "Side2" or q.Name == "End1" or q.Name == "End2") then
					nLines += 1
					local a, b = extOf(q)
					cmn = Vector3.new(math.min(cmn.X, a.X), 0, math.min(cmn.Z, a.Z))
					cmx = Vector3.new(math.max(cmx.X, b.X), 0, math.max(cmx.Z, b.Z))
				end
			end
			local netPart = net:FindFirstChild("Net")
			if nLines >= 4 and netPart and netPart:IsA("BasePart") then
				local cx, cz = cmx.X - cmn.X, cmx.Z - cmn.Z
				local longAxis = cz >= cx and "Z" or "X"
				local shortAxis = longAxis == "Z" and "X" or "Z"
				local nmn, nmx = extOf(netPart)
				local netAxis = (nmx.X - nmn.X) >= (nmx.Z - nmn.Z) and "X" or "Z"
				local ok = netAxis == shortAxis
				print(string.format("RACDETAILS|RB60|GYM|NetOrientation|court lines X %.2f..%.2f (%.2f) Z %.2f..%.2f (%.2f)|court long axis=%s short axis=%s|net X %.2f..%.2f Z %.2f..%.2f|net runs along=%s|crosses short axis=%s|splits court into two halves along %s=%s",
					cmn.X, cmx.X, cx, cmn.Z, cmx.Z, cz, longAxis, shortAxis, nmn.X, nmx.X, nmn.Z, nmx.Z, netAxis, ok and "yes" or "NO", longAxis, ok and "yes" or "NO"))
			else
				print(string.format("RACDETAILS|RB60|GYM|NetOrientation|cannot measure|courtLines=%d|netPart=%s", nLines, tostring(netPart ~= nil)))
			end
		else
			print(string.format("RACDETAILS|RB60|GYM|NetOrientation|missing|court=%s|net=%s", tostring(court ~= nil), tostring(net ~= nil)))
		end
	else
		print("RACDETAILS|RB60|GYM|none|RacDetails.RACGym folder missing")
	end
end

-- rb48: lobby front desk check. The live RAC_Tour names carry a "#id" suffix (e.g.
-- front_desk_uvd_12#2399), so rb43's exact FindFirstChild("front_desk_uvd_12") missed it.
-- Match any Workspace descendant whose name, without the "#id" suffix, starts with "front_desk".
-- If none, fall back to any visible part in X 123..156, Z 30..39, Y 0..4. Either way build nothing.
if not BAKED then
	local function baseName(nm)
		return (string.gsub(nm, "#%d+$", ""))
	end
	local desk = nil
	for _, d in ipairs(workspace:GetDescendants()) do
		if string.sub(baseName(d.Name), 1, 10) == "front_desk" then
			desk = d
			break
		end
	end
	if desk then
		local vis, total = 0, 0
		local parts = desk:GetDescendants()
		if desk:IsA("BasePart") then
			table.insert(parts, desk)
		end
		for _, p in ipairs(parts) do
			if p:IsA("BasePart") then
				total += 1
				if p.Transparency < 0.9 then
					vis += 1
				end
			end
		end
		print(string.format("RACDETAILS|FIX|Lobby_FrontDesk|exists=%s|visibleParts=%d/%d|nothing built", desk:GetFullName(), vis, total))
	else
		local found, seen = nil, {}
		local op = OverlapParams.new()
		op.FilterType = Enum.RaycastFilterType.Exclude
		op.FilterDescendantsInstances = { folder }
		op.MaxParts = 200
		local center = Vector3.new((123 + 156) / 2, 2, (30 + 39) / 2)
		for _, h in ipairs(workspace:GetPartBoundsInBox(CFrame.new(center), Vector3.new(156 - 123, 4, 39 - 30), op)) do
			if h.Transparency < 0.9 and not h:IsDescendantOf(folder) then
				local mn, mx = h.Position - h.Size / 2, h.Position + h.Size / 2
				table.insert(seen, string.format("%s X %.1f..%.1f Y %.1f..%.1f Z %.1f..%.1f", h:GetFullName(), mn.X, mx.X, mn.Y, mx.Y, mn.Z, mx.Z))
				-- skip floors/baseplate: a desk sticks up above Y 1
				if not found and mx.Y > 1.0 and not isFloorish(h) and h.Name ~= "Baseplate" then
					found = h
				end
			end
		end
		print(string.format("RACDETAILS|FIX|Lobby_FrontDesk|fallbackbox|visibleParts=%d|%s", #seen, #seen > 0 and table.concat(seen, "; ") or "-"))
		if found then
			print(string.format("RACDETAILS|FIX|Lobby_FrontDesk|exists=%s|fallback=visible part in X 123..156 Z 30..39 Y 0..4|nothing built", found:GetFullName()))
		else
			print("RACDETAILS|FIX|Lobby_FrontDesk|exists=none|no front_desk* name and no visible part in X 123..156 Z 30..39 Y 0..4|nothing built (rb48)")
		end
	end
end

-- rb9: Athletic Training Room: log every training prop, keep the monster box empty behind three glass
-- walls + a solid back wall, and wire the heat-pack cabinet. Wrapped in pcall so nothing here can stop
-- the locker-door / keypad code further down.
-- rb11: heat-pack cabinet must exist. The rb9 spot failed because placeFree's jitter tried spots up to 1 stud
-- south, into the RacRooms south wall, and the logged reason is the LAST jitter attempt. This pass runs when the
-- cabinet is missing: it measures the RacRooms shell walls by raycast, logs the RacRooms parts in the room, and
-- tries the far (south) end first, then fallback spots along the south and west walls, outside the monster box.
-- It also moves AT_DumbbellRack to clear floor if it ended up standing on something (Y > 1).
local function rb11Aabb(p)
	local cf, s = p.CFrame, p.Size
	local mn = Vector3.new(math.huge, math.huge, math.huge)
	local mx = -mn
	for _, a in ipairs({ -1, 1 }) do
		for _, b in ipairs({ -1, 1 }) do
			for _, c in ipairs({ -1, 1 }) do
				local q = cf * Vector3.new(a * s.X / 2, b * s.Y / 2, c * s.Z / 2)
				mn = Vector3.new(math.min(mn.X, q.X), math.min(mn.Y, q.Y), math.min(mn.Z, q.Z))
				mx = Vector3.new(math.max(mx.X, q.X), math.max(mx.Y, q.Y), math.max(mx.Z, q.Z))
			end
		end
	end
	return mn, mx
end

local function rb11Survey()
	local rooms = workspace:FindFirstChild("RacRooms")
	if not rooms then
		print("TRAINING|RACROOMS|folder missing")
		return
	end
	local n = 0
	for _, d in ipairs(rooms:GetDescendants()) do
		if d:IsA("BasePart") then
			local mn, mx = rb11Aabb(d)
			if mx.X > -37 and mn.X < 0 and mx.Z > -42 and mn.Z < -2 and mx.Y > 0.3 and mn.Y < 9 and (mx.X - mn.X) < 60 then
				n += 1
				if n <= 70 then
					local holder = d.Parent
					local label = (holder and holder ~= rooms) and (holder.Name .. "." .. d.Name) or d.Name
					print(string.format("TRAINING|RACROOMS|%s|%s|x %.2f..%.2f|y %.2f..%.2f|z %.2f..%.2f|collide=%s", label, d.ClassName, mn.X, mx.X, mn.Y, mx.Y, mn.Z, mx.Z, tostring(d.CanCollide)))
				end
			end
		end
	end
	print("TRAINING|RACROOMS|count " .. n)
end

-- Try to put a model at (x, z) with yaw. Returns cf or nil, reason.
local function rb11TrySpot(e, model, x, z, yaw)
	local fy = floorAt(x, z)
	if not fy then
		-- floorAt fails on missing floor; also reject raised surfaces explicitly below
		return nil, "no floor 1 under it"
	end
	if fy > 1.0 then
		return nil, string.format("floor is raised (Y %.2f)", fy)
	end
	local cf = CFrame.new(x, fy, z) * CFrame.Angles(0, math.rad(yaw), 0)
	local ok, why = check(e, model, cf, fy, nil, false)
	if ok then
		return cf
	end
	return nil, why
end

local function rb11FixCabinetAndRack()
	local TR = Config.Training
	if not TR or TR.Enabled == false then
		return
	end
	local tf = roomFolder("Athletic Training")
	pcall(rb11Survey)

	-- wall faces by raycast
	local fy0 = floorAt(-12, -34) or Config.FloorY
	local southHit = cast(Vector3.new(-26, fy0 + 3, -34), Vector3.new(0, 0, -12))
	local westHit = cast(Vector3.new(-26, fy0 + 3, -35), Vector3.new(-14, 0, 0))
	local zSouth = southHit and southHit.Position.Z or -39.9
	local xWest = westHit and westHit.Position.X or -34.9
	print(string.format("TRAINING|HEATPACK|walls|south Z %.2f (%s)|west X %.2f (%s)", zSouth, southHit and southHit.Instance:GetFullName() or "plan", xWest, westHit and westHit.Instance:GetFullName() or "plan"))

	local cab = tf:FindFirstChild("AT_HeatPackCabinet")
	if cab then
		local pv = cab:GetPivot()
		print(string.format("TRAINING|HEATPACK|placed by config|%.2f,%.2f,%.2f", pv.X, pv.Y, pv.Z))
	else
		local e = nil
		for _, p in ipairs(Config.Props) do
			if p.id == "AT_HeatPackCabinet" then e = p end
		end
		if e then
			local model = Instance.new("Model")
			model.Name = "AT_HeatPackCabinet"
			Builders.ATHeatPackCabinet(model, e)
			model.WorldPivot = CFrame.new()
			-- cabinet depth 2.2 (local d 0..2.2 from the back), width 3.2
			local zBack = zSouth + 0.3
			local xBack = xWest + 0.3
			local spots = {
				{ xBack, -33.5, -90, "west wall, far end, south of monster box (clear of RacRooms ColdTub)" },
				{ -33.0, zBack, 180, "south wall, west corner (between west wall and ColdTub)" },
				{ -31.5, zBack + 0.0, 180, "south wall, far end" },
				{ -28.0, zBack, 180, "south wall" },
				{ -33.0, zBack, 180, "south wall, west corner" },
				{ -22.6, zBack, 180, "south wall, east of trainer cart" },
				{ xBack, -33.5, -90, "west wall, south of monster box" },
				{ xBack, -36.8, -90, "west wall, south of monster box" },
				{ -26.0, zBack, 180, "south wall" },
				{ -31.5, zBack + 1.0, 180, "south wall, pulled out" },
				{ xBack, -31.2, -90, "west wall, just south of monster box" },
				{ -19.0, zBack, 180, "south wall, east" },
			}
			local reasons = {}
			for i, s in ipairs(spots) do
				local cf, why = rb11TrySpot(e, model, s[1], s[2], s[3])
				if cf then
					model:PivotTo(cf)
					model:SetAttribute("RacDetailId", e.id)
					model:SetAttribute("Kind", e.kind)
					model:SetAttribute("Room", e.room or "Athletic Training")
					model.Parent = tf
					print(string.format("TRAINING|HEATPACK|cabinet placed|%.2f,%.2f,%.2f|%d|spot %d (%s)", cf.X, cf.Y, cf.Z, s[3], i, s[4]))
					break
				end
				table.insert(reasons, string.format("%d:(%.1f,%.1f) %s", i, s[1], s[2], tostring(why)))
			end
			if not model.Parent then
				model:Destroy()
				print("TRAINING|HEATPACK|cabinet FAILED all spots|" .. table.concat(reasons, "; "))
			elseif #reasons > 0 then
				print("TRAINING|HEATPACK|earlier spots rejected|" .. table.concat(reasons, "; "))
			end
		end
	end

	-- dumbbell rack standing on something?
	local rack = tf:FindFirstChild("AT_DumbbellRack")
	if rack then
		local pv = rack:GetPivot()
		if pv.Y > 1.0 then
			local e = nil
			for _, p in ipairs(Config.Props) do
				if p.id == "AT_DumbbellRack" then e = p end
			end
			print(string.format("TRAINING|DUMBBELL|stacked|%.2f,%.2f,%.2f|floor ray hit a raised surface", pv.X, pv.Y, pv.Z))
			local moved = false
			if e then
				local spots = { { -2.2, -17.0 }, { -2.2, -15.5 }, { -5.5, -17.0 }, { -2.2, -18.3 }, { -22.0, -37.0 }, { -27.0, -36.5 } }
				for i, s in ipairs(spots) do
					local cf, why = rb11TrySpot(e, rack, s[1], s[2], 90)
					if cf then
						rack:PivotTo(cf)
						print(string.format("TRAINING|DUMBBELL|moved|%.2f,%.2f,%.2f|spot %d", cf.X, cf.Y, cf.Z, i))
						moved = true
						break
					else
						print(string.format("TRAINING|DUMBBELL|spot %d (%.1f,%.1f) rejected: %s", i, s[1], s[2], tostring(why)))
					end
				end
			end
			if not moved then
				rack:Destroy()
				print("TRAINING|DUMBBELL|disabled|no clear floor spot")
			end
		else
			print(string.format("TRAINING|DUMBBELL|ok|%.2f,%.2f,%.2f", pv.X, pv.Y, pv.Z))
		end
	else
		print("TRAINING|DUMBBELL|not placed")
	end
end
if not BAKED then
	local ok, err = pcall(rb11FixCabinetAndRack)
	if not ok then
		warn("[RacDetails] rb11 training fix failed: " .. tostring(err))
		print("TRAINING|HEATPACK|ERROR|" .. tostring(err))
	end
end

-- rb24: heat-pack cabinet wiring, split out of buildTraining so BAKED mode can wire the baked cabinet too
local function wireHeatPackCabinet(TR, tf)
	-- 6. Heat-pack cabinet: Open prompt -> lid swings up, player gets one Heat Pack (the game's own
	--    HeatPack item through _G.JayInventory, same as world pickups). One per player at a time
	--    (GiveItem refuses duplicates) + a short per-player cooldown.
	local cab = tf:FindFirstChild("AT_HeatPackCabinet")
	if not cab then
		print("TRAINING|HEATPACK|cabinet not placed, no prompt")
		return
	end
	local HP = TR.HeatPack or {}
	local itemId = HP.ItemId or "HeatPack"
	local body = cab:FindFirstChild("CabinetBody")
	local lidParts = {}
	for _, nm in ipairs({ "Lid", "LidHandle" }) do
		local p = cab:FindFirstChild(nm)
		if p then
			table.insert(lidParts, p)
		end
	end
	local hinge = cab:GetPivot() * CFrame.new(0, 3.5, 0) -- back top edge of the tank
	local rel = {}
	for _, p in ipairs(lidParts) do
		rel[p] = hinge:ToObjectSpace(p.CFrame)
	end
	local angle = Instance.new("NumberValue")
	angle.Name = "LidAngle"
	angle.Parent = cab
	angle.Changed:Connect(function(a)
		local cf = hinge * CFrame.Angles(math.rad(a), 0, 0)
		for p, r in pairs(rel) do
			p.CFrame = cf * r
		end
	end)
	local TweenService = game:GetService("TweenService")
	local okRem, Remotes = pcall(function()
		local mods = game:GetService("ReplicatedStorage"):WaitForChild("JayModules", 5)
		return require(mods:WaitForChild("Remotes", 5))
	end)
	if not okRem then
		Remotes = nil
	end
	local function status(player, msg)
		if Remotes and Remotes.SamStatus then
			pcall(function()
				Remotes.SamStatus:FireClient(player, msg)
			end)
		end
	end
	-- rb20: Gabe (10:21 PM): open the cabinet, then grab the real heat pack out of it. Two prompts:
	--   1. "Open" on the cabinet swings the Lid up (Close when open).
	--   2. "Grab Heat Pack" on the actual HeatPack item model sitting in the tank. It goes into the hotbar through
	--      _G.JayInventory.GiveItem (the same call the JayPickups "Take" prompt uses), so Sam's quest counts it.
	--   The pack leaves the tank when grabbed and respawns after HP.Respawn seconds. One held at a time (GiveItem
	--   refuses duplicates) plus a per-player cooldown.
	local RepS = game:GetService("ReplicatedStorage")
	local CS = game:GetService("CollectionService")
	local template, srcTxt = nil, "none"
	do
		local jp = workspace:FindFirstChild("JayPickups")
		local src = jp and jp:FindFirstChild("Pickup_HeatPack")
		-- rb23: the map pickup outside the training room is removed at runtime; a parked copy is kept for this cabinet
		local parkedTpl = game:GetService("ServerStorage"):FindFirstChild("RacTrainingHeatPackTemplate")
		if not src and parkedTpl then src = parkedTpl end
		if src then
			local ok, c = pcall(function() return src:Clone() end)
			if ok and c then
				template = c
				srcTxt = src:GetFullName() .. " (clone of the map's own HeatPack pickup, ItemId " .. tostring(src:GetAttribute("ItemId")) .. ")"
			end
		end
		if not template then
			local ok, IM = pcall(function() return require(RepS:WaitForChild("JayModules", 5):WaitForChild("ItemModels", 5)) end)
			if ok and IM and IM.Build then
				local ok2, m = pcall(IM.Build, itemId)
				if ok2 and m then
					template = m
					srcTxt = "ReplicatedStorage.JayModules.ItemModels.Build(\"" .. itemId .. "\") (same builder _G.JayInventory.MakePickup uses)"
				end
			end
		end
		if template then
			-- strip pickup wiring so Inventory's JayPickup handler never adds its own Take prompt to our copy
			for _, d in ipairs(template:GetDescendants()) do
				if d:IsA("ProximityPrompt") or d:IsA("Script") or d:IsA("LocalScript") then d:Destroy() end
			end
			for _, t in ipairs(CS:GetTags(template)) do CS:RemoveTag(template, t) end
			for k in pairs(template:GetAttributes()) do template:SetAttribute(k, nil) end
			template.Name = "HeatPackItem"
			for _, d in ipairs(template:GetDescendants()) do
				if d:IsA("BasePart") then
					for _, t in ipairs(CS:GetTags(d)) do CS:RemoveTag(d, t) end
					d.Anchored, d.CanCollide, d.CanQuery, d.CanTouch = true, false, true, false
				end
			end
		end
	end
	print("TRAINING|HEATPACK|item source " .. srcTxt .. "|given via _G.JayInventory.GiveItem(\"" .. itemId .. "\")")
	-- decorative packs from older builds are not grabbable; remove them so only the real item sits in the tank
	for _, c in ipairs(cab:GetChildren()) do
		if string.sub(c.Name, 1, 10) == "PackInside" then c:Destroy() end
	end
	local isOpen = false
	local closeSeq = 0
	local item, grabPrompt = nil, nil
	local prompt = Instance.new("ProximityPrompt")
	local function setLid(open)
		isOpen = open
		TweenService:Create(angle, TweenInfo.new(open and 0.4 or 0.5, Enum.EasingStyle.Quad, open and Enum.EasingDirection.Out or Enum.EasingDirection.InOut), { Value = open and 100 or 0 }):Play()
		prompt.ActionText = open and "Close" or "Open"
		if grabPrompt then grabPrompt.Enabled = open end
	end
	local function scheduleClose(delaySec)
		closeSeq += 1
		local my = closeSeq
		task.delay(delaySec, function()
			if my == closeSeq and isOpen then setLid(false) end
		end)
	end
	local lastGrab = {}
	local function spawnItem()
		if not template or (item and item.Parent) then return end
		local m = template:Clone()
		local pp = m.PrimaryPart or m:FindFirstChild("Handle") or m:FindFirstChildWhichIsA("BasePart", true)
		if m:IsA("Model") and pp and not m.PrimaryPart then m.PrimaryPart = pp end
		-- lying flat on the tank rack, centred, just under the closed lid (tank walls Y 3.0..3.5, lid 3.59)
		m:PivotTo(cab:GetPivot() * CFrame.new(0, HP.ItemY or 3.18, 1.1))
		m.Parent = cab
		item = m
		grabPrompt = Instance.new("ProximityPrompt")
		grabPrompt.Name = "GrabHeatPackPrompt"
		grabPrompt.ActionText = "Grab Heat Pack"
		grabPrompt.ObjectText = "Heat Pack"
		grabPrompt.HoldDuration = 0
		grabPrompt.MaxActivationDistance = HP.PromptDistance or 8
		grabPrompt.RequiresLineOfSight = false
		grabPrompt.UIOffset = Vector2.new(0, 60)
		grabPrompt.Enabled = isOpen
		grabPrompt.Parent = pp or m
		grabPrompt.Triggered:Connect(function(player)
			if item ~= m or not isOpen then return end
			local now = os.clock()
			if lastGrab[player] and now - lastGrab[player] < (HP.Cooldown or 4) then
				status(player, "Give it a second")
				return
			end
			lastGrab[player] = now
			local inv = _G.JayInventory
			local ok, err = false, "inventory not ready"
			if inv and inv.GiveItem then ok, err = inv.GiveItem(player, itemId) end
			if ok then
				item = nil
				m:Destroy()
				if Remotes and Remotes.PickupNotify then pcall(function() Remotes.PickupNotify:FireClient(player, itemId) end) end
				print(string.format("TRAINING|HEATPACK|grabbed by %s|item %s|respawn in %.0f s", player.Name, itemId, HP.Respawn or 20))
				scheduleClose(1.2)
				task.delay(HP.Respawn or 20, function()
					if cab.Parent then
						spawnItem()
						print(string.format("TRAINING|HEATPACK|respawn|item back in the cabinet|lid %s", isOpen and "open" or "closed"))
					end
				end)
			elseif err == "Already have it" then
				status(player, "You already have a heat pack")
			elseif err == "Hotbar full" then
				status(player, "Hotbar full - free a slot for the heat pack")
			else
				status(player, "Can't take that right now")
			end
			if not ok then print(string.format("TRAINING|HEATPACK|grab refused|%s|%s", player.Name, tostring(err))) end
		end)
	end
	prompt.Name = "HeatPackPrompt"
	prompt.ActionText = "Open"
	prompt.ObjectText = "Heat Pack Cabinet"
	prompt.HoldDuration = 0.25
	prompt.MaxActivationDistance = HP.PromptDistance or 8
	prompt.RequiresLineOfSight = false
	prompt.Parent = body or lidParts[1] or cab:FindFirstChildWhichIsA("BasePart")
	local lastOpen = {}
	Players.PlayerRemoving:Connect(function(pl)
		lastOpen[pl], lastGrab[pl] = nil, nil
	end)
	prompt.Triggered:Connect(function(player)
		local now = os.clock()
		if lastOpen[player] and now - lastOpen[player] < 0.6 then return end
		lastOpen[player] = now
		if isOpen then
			setLid(false)
			print(string.format("TRAINING|HEATPACK|closed by %s", player.Name))
		else
			setLid(true)
			scheduleClose(HP.LidOpenTime or 15)
			print(string.format("TRAINING|HEATPACK|opened by %s|pack inside %s", player.Name, (item and item.Parent) and "yes" or "no (respawning)"))
		end
	end)
	spawnItem()
	local pv = cab:GetPivot()
	print(string.format("TRAINING|HEATPACK|ready|%.2f,%.2f,%.2f|item %s|remotes %s", pv.X, pv.Y, pv.Z, itemId, Remotes and "ok" or "missing"))
end

local function buildTraining()
	local TR = Config.Training
	if not TR or TR.Enabled == false then
		return
	end
	local tf = roomFolder("Athletic Training")
	local R, Bx = TR.Room, TR.Box

	-- 1. Log the placed props (and the ones that were skipped, with the reason).
	for _, e in ipairs(Config.Props) do
		if e.training and e.enabled ~= false then
			local mdl = tf:FindFirstChild(e.id)
			if mdl then
				local pv = mdl:GetPivot()
				local lv = pv.LookVector
				local yaw = math.deg(math.atan2(-lv.X, -lv.Z))
				print(string.format("TRAINING|%s|%.2f,%.2f,%.2f|%.0f", e.id, pv.X, pv.Y, pv.Z, yaw))
			else
				local why = "not placed"
				for _, s in ipairs(skipped) do
					if string.sub(s, 1, #e.id + 4) == e.id .. " -> " then
						why = string.sub(s, #e.id + 5)
						break
					end
				end
				print(string.format("TRAINING|%s|FAILED|%s", e.id, why))
			end
		end
	end

	-- 2. Measure the real room walls from an open floor point (plan value kept when a ray misses).
	local sx, sz = TR.MeasureSeed[1], TR.MeasureSeed[2]
	local fy = floorAt(sx, sz) or Config.FloorY
	local probeY = fy + Config.WallProbeY
	local seed = Vector3.new(sx, probeY, sz)
	local function measure(dir, plan, axis)
		local r = cast(seed, dir * 60)
		if r then
			local v = r.Position[axis]
			if math.abs(v - plan) <= 4 then
				return v, "ray:" .. r.Instance.Name, r
			end
			return plan, string.format("plan(ray hit %s at %.2f)", r.Instance.Name, v), nil
		end
		return plan, "plan(no hit)", nil
	end
	local xE, sE, rE = measure(Vector3.xAxis, R.x2, "X")
	local xW, sW, rW = measure(-Vector3.xAxis, R.x1, "X")
	local zS, sS, rS = measure(-Vector3.zAxis, R.z1, "Z")
	local zN, sN, rN = measure(Vector3.zAxis, R.z2, "Z")
	print(string.format("TRAINING|BOUNDS|X %.2f [%s] .. %.2f [%s]|Z %.2f [%s] .. %.2f [%s]|floorY %.2f", xW, sW, xE, sE, zS, sS, zN, sN, fy))

	-- wall look for the solid back wall: first measured outer wall that is not glass
	local wallColor, wallMat = TR.WallColor or Color3.fromRGB(205, 205, 198), Enum.Material.SmoothPlastic
	for _, r in ipairs({ rW, rS, rE, rN }) do
		if r and r.Instance and r.Instance.Material ~= Enum.Material.Glass and r.Instance.Transparency < 0.5 then
			wallColor, wallMat = r.Instance.Color, r.Instance.Material
			break
		end
	end

	-- 3. Wall height: ceiling above the box centre (default when none / out of range).
	local G = TR.Glass or {}
	local cx, cz = (Bx.x1 + Bx.x2) / 2, (Bx.z1 + Bx.z2) / 2
	local bfy = floorAt(cx, cz) or fy
	local h = G.DefaultHeight or 12
	local up = cast(Vector3.new(cx, bfy + 1, cz), Vector3.new(0, 30, 0))
	if up then
		local d = up.Position.Y - bfy
		if d >= (G.MinHeight or 8) and d <= (G.MaxHeight or 16) then
			h = d
		end
	end
	print(string.format("TRAINING|BOX|X %.2f..%.2f|Z %.2f..%.2f|floorY %.2f|height %.2f (%s)|back %s", Bx.x1, Bx.x2, Bx.z1, Bx.z2, bfy, h, up and up.Instance.Name or "default", TR.BackSide or "-X"))

	local th = G.Thickness or 0.4
	local sides = {
		N = { a = Vector3.new(Bx.x1, 0, Bx.z2), b = Vector3.new(Bx.x2, 0, Bx.z2), out = Vector3.zAxis },
		S = { a = Vector3.new(Bx.x1, 0, Bx.z1), b = Vector3.new(Bx.x2, 0, Bx.z1), out = -Vector3.zAxis },
		E = { a = Vector3.new(Bx.x2, 0, Bx.z1), b = Vector3.new(Bx.x2, 0, Bx.z2), out = Vector3.xAxis },
		W = { a = Vector3.new(Bx.x1, 0, Bx.z1), b = Vector3.new(Bx.x1, 0, Bx.z2), out = -Vector3.xAxis },
	}
	local backKey = ({ ["+X"] = "E", ["-X"] = "W", ["+Z"] = "N", ["-Z"] = "S" })[TR.BackSide or "-X"] or "W"
	local centre = Vector3.new(cx, bfy + Config.WallProbeY, cz)
	local function newPart(name, size, cf, color, mat)
		local p = Instance.new("Part")
		p.Name = name
		p.Size = size
		p.CFrame = cf
		p.Color = color
		p.Material = mat
		p.Anchored = true
		p.CanCollide = true
		p.CanQuery = true
		p.CanTouch = false
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		p:SetAttribute("RacDetailId", name)
		p.Parent = tf
		return p
	end
	local function logPart(p)
		local lv = p.CFrame.LookVector
		print(string.format("TRAINING|%s|%.2f,%.2f,%.2f|%.0f|size %.2f,%.2f,%.2f", p.Name, p.Position.X, p.Position.Y, p.Position.Z, math.deg(math.atan2(-lv.X, -lv.Z)), p.Size.X, p.Size.Y, p.Size.Z))
	end

	-- 4. Glass on the three visible sides (full height, closed corners).
	for _, key in ipairs({ "N", "S", "E", "W" }) do
		if key ~= backKey then
			local sd = sides[key]
			local len = (sd.b - sd.a).Magnitude + th
			local mid = (sd.a + sd.b) / 2
			-- existing map wall on this line? (logged only; the glass still goes in)
			local hit = cast(centre, sd.out * 12)
			local lineDist = math.abs((mid - Vector3.new(cx, 0, cz)):Dot(sd.out))
			local existing = hit and math.abs(hit.Distance - lineDist) < 1.2 and hit.Instance:GetFullName() or "none"
			local size = (math.abs(sd.out.X) > 0.5) and Vector3.new(th, h, len) or Vector3.new(len, h, th)
			local g = newPart("TrainingGlass_" .. key, size, CFrame.new(mid.X, bfy + h / 2, mid.Z), G.Color or Color3.fromRGB(205, 228, 235), Enum.Material.Glass)
			g.Transparency = G.Transparency or 0.55
			g.Reflectance = 0
			g.CastShadow = false
			logPart(g)
			print(string.format("TRAINING|GLASSSIDE|%s|existing wall on line: %s", key, existing))
		end
	end
	-- slim dark metal posts at the two exposed glass corners
	local posts = {}
	for _, key in ipairs({ "N", "S", "E", "W" }) do
		if key ~= backKey then
			for _, pt in ipairs({ sides[key].a, sides[key].b }) do
				local onBack = (sides[backKey].a - pt).Magnitude < 0.01 or (sides[backKey].b - pt).Magnitude < 0.01
				local k = string.format("%.1f,%.1f", pt.X, pt.Z)
				if not onBack and not posts[k] then
					posts[k] = true
					local p = newPart("TrainingGlassPost_" .. (#tf:GetChildren()), Vector3.new(th + 0.1, h, th + 0.1), CFrame.new(pt.X, bfy + h / 2, pt.Z), Color3.fromRGB(45, 48, 52), Enum.Material.Metal)
					logPart(p)
				end
			end
		end
	end

	-- 5. Solid back wall: keep the map's wall where it exists, fill only the gaps (matching its look).
	do
		local sd = sides[backKey]
		local along = (sd.b - sd.a).Unit
		local len = (sd.b - sd.a).Magnitude
		local inward = -sd.out
		local runs, start, covered = {}, nil, 0
		local step = 0.5
		local nSteps = 0
		for t = 0, len, step do
			nSteps += 1
			local p = sd.a + along * t + Vector3.new(0, probeY, 0)
			local hit = cast(p + inward * 1.2, -inward * 2.6)
			local isCovered = hit ~= nil and hit.Instance.Transparency < 0.5
			if isCovered then
				covered += 1
			end
			if not isCovered and not start then
				start = t
			end
			if (isCovered or t + step > len) and start then
				local stop = isCovered and t or len
				if stop - start >= 0.75 then
					table.insert(runs, { start, stop })
				end
				start = nil
			end
		end
		for i, r in ipairs(runs) do
			local s0, s1 = math.max(-th / 2, r[1] - 0.4), math.min(len + th / 2, r[2] + 0.4)
			local c = sd.a + along * ((s0 + s1) / 2)
			local size = (math.abs(sd.out.X) > 0.5) and Vector3.new(1, h, s1 - s0) or Vector3.new(s1 - s0, h, 1)
			local p = newPart("TrainingBackWall_" .. i, size, CFrame.new(c.X, bfy + h / 2, c.Z), wallColor, wallMat)
			logPart(p)
		end
		print(string.format("TRAINING|BACKWALL|side %s|existing coverage %d/%d samples|filled %d gap(s)|look %s %s", TR.BackSide or "-X", covered, nSteps, #runs, wallMat.Name, tostring(wallColor)))
	end

	wireHeatPackCabinet(TR, tf)
end

do
	local ok, err
	if BAKED then
		ok, err = pcall(wireHeatPackCabinet, Config.Training or {}, roomFolder("Athletic Training"))
	else
		ok, err = pcall(buildTraining)
	end
	if not ok then
		warn("[RacDetails] training room failed: " .. tostring(err))
		print("TRAINING|ERROR|" .. tostring(err))
	end
end

-- rb10: Athletic Training Room entrance. Gabe could not get in: the room's north wall (RAC_Tour collision
-- wall "c" at Z ~ -2.8, between Hallway West and the room) has no opening. Cut a 5 x 8 opening into every
-- wall-like part on that line, keeping the wall beside and above the opening. Originals are parked in
-- ServerStorage.RacTrainingCut. No part is named with "door".
local function cutTrainingEntrance()
	local TR = Config.Training
	local DW = TR and TR.Entrance
	if not TR or TR.Enabled == false or not DW or DW.Enabled == false then
		return
	end
	local ServerStorage = game:GetService("ServerStorage")
	local tf = roomFolder("Athletic Training")
	local w, h = DW.Width or 5, DW.Height or 8
	local cx = DW.CenterX or -10
	local zLine = DW.WallZ or -2.82
	-- find the wall line: cast north from inside the room
	local seedZ = -8
	local fy = floorAt(cx, seedZ) or Config.FloorY
	local hitN = cast(Vector3.new(cx, fy + 3, seedZ), Vector3.new(0, 0, 12))
	if hitN and math.abs(hitN.Position.Z - zLine) < 2 then
		zLine = hitN.Position.Z
	end
	local x0, x1 = cx - w / 2, cx + w / 2
	local y0, y1 = fy + 0.05, fy + h

	local function aabb(p)
		local cf, s = p.CFrame, p.Size
		local hx, hy, hz = s.X / 2, s.Y / 2, s.Z / 2
		local mn = Vector3.new(math.huge, math.huge, math.huge)
		local mx = -mn
		for _, a in ipairs({ -1, 1 }) do
			for _, b in ipairs({ -1, 1 }) do
				for _, c in ipairs({ -1, 1 }) do
					local q = cf * Vector3.new(a * hx, b * hy, c * hz)
					mn = Vector3.new(math.min(mn.X, q.X), math.min(mn.Y, q.Y), math.min(mn.Z, q.Z))
					mx = Vector3.new(math.max(mx.X, q.X), math.max(mx.Y, q.Y), math.max(mx.Z, q.Z))
				end
			end
		end
		return mn, mx
	end
	local function axisAligned(p)
		local function near(v, axis)
			return math.abs(math.abs(v:Dot(axis)) - 1) < 0.01
		end
		local cf = p.CFrame
		local axes = { Vector3.xAxis, Vector3.yAxis, Vector3.zAxis }
		for _, v in ipairs({ cf.RightVector, cf.UpVector, cf.LookVector }) do
			local ok = false
			for _, a in ipairs(axes) do
				if near(v, a) then ok = true end
			end
			if not ok then return false end
		end
		return true
	end
	local function isCharacter(p)
		return humanoidModel(p) ~= nil
	end

	-- 1. Scan the wall line and log every part on it (for diagnosis).
	local scanC = Vector3.new((DW.ScanX1 or -36) / 2 + (DW.ScanX2 or 1) / 2, fy + 5.5, zLine)
	local scanS = Vector3.new(math.abs((DW.ScanX2 or 1) - (DW.ScanX1 or -36)), 11, 3)
	local op = OverlapParams.new()
	op.FilterType = Enum.RaycastFilterType.Exclude
	op.FilterDescendantsInstances = {}
	op.RespectCanCollide = false
	op.MaxParts = 200
	local onLine = workspace:GetPartBoundsInBox(CFrame.new(scanC), scanS, op)
	local scanN = 0
	for _, p in ipairs(onLine) do
		if p:IsA("BasePart") and not isCharacter(p) then
			local mn, mx = aabb(p)
			if mx.Y - mn.Y > 1.0 and mn.Y < fy + 9 and mx.Z > zLine - 1.6 and mn.Z < zLine + 1.6 then
				scanN += 1
				if scanN <= 40 then
					print(string.format("TRAINING|WALLSCAN|%s|%s|x %.2f..%.2f|y %.2f..%.2f|z %.2f..%.2f|collide=%s|transp=%.2f|%s",
						p:GetFullName(), p.ClassName, mn.X, mx.X, mn.Y, mx.Y, mn.Z, mx.Z, tostring(p.CanCollide), p.Transparency, p.Material.Name))
				end
			end
		end
	end
	print(string.format("TRAINING|WALLSCAN|count %d|line Z %.2f|wall hit %s", scanN, zLine, hitN and hitN.Instance:GetFullName() or "none"))

	-- 2. Parts crossing the opening box.
	local boxC = Vector3.new(cx, (y0 + y1) / 2, zLine)
	local boxS = Vector3.new(w - 0.1, (y1 - y0) - 0.1, 2.6)
	local cands = workspace:GetPartBoundsInBox(CFrame.new(boxC), boxS, op)
	local cut, skippedParts = {}, {}
	local parked = ServerStorage:FindFirstChild("RacTrainingCut")
	if not parked then
		parked = Instance.new("Folder")
		parked.Name = "RacTrainingCut"
		parked.Parent = ServerStorage
	end
	local pieceN = 0
	local function piece(src, mn, mx, a0, a1, b0, b1, tag)
		-- a along X, b along Y; keep the part's Z span
		if a1 - a0 < 0.05 or b1 - b0 < 0.05 then
			return
		end
		pieceN += 1
		local c = Instance.new("Part")
		c.Name = "TrainingEntryWall_" .. tag .. pieceN
		c.Size = Vector3.new(a1 - a0, b1 - b0, mx.Z - mn.Z)
		c.CFrame = CFrame.new((a0 + a1) / 2, (b0 + b1) / 2, (mn.Z + mx.Z) / 2)
		c.Color = src.Color
		c.Material = src.Material
		c.Transparency = src.Transparency
		c.Reflectance = src.Reflectance
		c.CanCollide = src.CanCollide
		c.CanQuery = src.CanQuery
		c.CanTouch = src.CanTouch
		c.CastShadow = src.CastShadow
		c.Anchored = true
		c.TopSurface = Enum.SurfaceType.Smooth
		c.BottomSurface = Enum.SurfaceType.Smooth
		pcall(function()
			c.MaterialVariant = src.MaterialVariant
		end)
		c:SetAttribute("RacTrainingCutFrom", src:GetFullName())
		c.Parent = src.Parent
		table.insert(cut, string.format("%s[%s %.2f..%.2f y %.2f..%.2f]", c.Name, tag, a0, a1, b0, b1))
	end
	for _, p in ipairs(cands) do
		if p:IsA("BasePart") and not isCharacter(p) and not p:IsDescendantOf(folder) then
			local mn, mx = aabb(p)
			local sx, sy, sz = mx.X - mn.X, mx.Y - mn.Y, mx.Z - mn.Z
			local inZ = mx.Z > zLine - 1.3 and mn.Z < zLine + 1.3
			local wallLike = sy > 1.5 and sz <= 3.0 and sx >= 1.5 and mn.Y < fy + h - 0.5 and mx.Y > fy + 1.0
			local flat = sy <= 1.0 -- floors / ceilings
			if inZ and wallLike and not flat then
				if not (p:IsA("Part") and axisAligned(p)) then
					table.insert(skippedParts, p:GetFullName() .. " (" .. p.ClassName .. ", not an axis-aligned Part)")
				else
					-- split along X into left / right, and keep header above and sill below the opening
					piece(p, mn, mx, mn.X, math.min(mx.X, x0), mn.Y, mx.Y, "Left")
					piece(p, mn, mx, math.max(mn.X, x1), mx.X, mn.Y, mx.Y, "Right")
					local ox0, ox1 = math.max(mn.X, x0), math.min(mx.X, x1)
					piece(p, mn, mx, ox0, ox1, math.max(mn.Y, y1), mx.Y, "Header")
					piece(p, mn, mx, ox0, ox1, mn.Y, math.min(mx.Y, fy), "Sill")
					-- pieces were parented to p.Parent before p moves
					table.insert(cut, 1, string.format("CUT %s x %.2f..%.2f y %.2f..%.2f z %.2f..%.2f", p:GetFullName(), mn.X, mx.X, mn.Y, mx.Y, mn.Z, mx.Z))
					p.Parent = parked
				end
			elseif inZ and not flat and mx.Y > fy + 0.5 and mn.Y < fy + h then
				table.insert(skippedParts, string.format("%s (%.1fx%.1fx%.1f, not wall-like)", p:GetFullName(), sx, sy, sz))
			end
		end
	end
	print(string.format("TRAINING|DOORWAY|%.2f,%.2f|%.1f|%.1f|parts cut: %s", cx, zLine, w, h, #cut > 0 and table.concat(cut, "; ") or "none"))
	if #skippedParts > 0 then
		print("TRAINING|DOORWAY|left alone: " .. table.concat(skippedParts, "; "))
	end

	-- 3. Anything still blocking the opening (collidable, inside the gap) -> log it; non-structural leftovers
	--    (invisible colliders / decorative panes) are made passable.
	task.wait()
	local checkS = Vector3.new(w - 0.4, h - 0.6, 2.2)
	local left = workspace:GetPartBoundsInBox(CFrame.new(cx, fy + h / 2, zLine), checkS, op)
	local blockers = {}
	for _, p in ipairs(left) do
		if p:IsA("BasePart") and p.CanCollide and not isCharacter(p) then
			local mn, mx = aabb(p)
			if mx.Y - mn.Y > 1.0 and mn.Y < fy + h - 0.3 and mx.Y > fy + 0.6 then
				table.insert(blockers, p)
			end
		end
	end
	for _, p in ipairs(blockers) do
		local mn, mx = aabb(p)
		print(string.format("TRAINING|DOORWAY|still blocking: %s|%s|x %.2f..%.2f|y %.2f..%.2f|z %.2f..%.2f|transp=%.2f", p:GetFullName(), p.ClassName, mn.X, mx.X, mn.Y, mx.Y, mn.Z, mx.Z, p.Transparency))
	end
	print(string.format("TRAINING|DOORWAY|check|%d collidable part(s) left in the opening", #blockers))

	-- 4. Path from the opening into the room: log props/glass within the corridor straight south of it.
	local pathParts = workspace:GetPartBoundsInBox(CFrame.new(cx, fy + 3, zLine - 7), Vector3.new(w, 5, 10), op)
	local pathHits = {}
	for _, p in ipairs(pathParts) do
		if p:IsA("BasePart") and p.CanCollide and not isCharacter(p) then
			local mn, mx = aabb(p)
			if mx.Y - mn.Y > 0.8 and mn.Y < fy + 5.5 and mx.Y > fy + 0.6 then
				table.insert(pathHits, p:GetFullName())
			end
		end
	end
	print(string.format("TRAINING|DOORWAY|path south of opening|%d blocker(s)%s", #pathHits, #pathHits > 0 and (": " .. table.concat(pathHits, "; ")) or ""))
	local _ = tf
end
do
	local ok, err = pcall(cutTrainingEntrance)
	if not ok then
		warn("[RacDetails] training entrance cut failed: " .. tostring(err))
		print("TRAINING|DOORWAY|ERROR|" .. tostring(err))
	end
end

-- rb12: make the Athletic Training Room enterable, with proof in the log.
-- Gabe still could not get in after rb10 (rb10 only cut the north wall onto Hallway West, which RACGEO shows is a
-- closed strip; the real approach is the Athletic Recovery corridor, X -7..70, Z -12.5..-2.8, whose west end sits
-- directly north of the room). For each candidate doorway (Config.Training.Doorways) this pass:
--   1. waits for RacRooms (workspace.RacRoomsReady) so its shell walls exist,
--   2. cuts a W x H opening through EVERY collidable part crossing the doorway volume (2 studs outside to
--      2 studs inside the wall line): axis-aligned block Parts are split into side/header/sill pieces with the same
--      look; anything else (MeshPart, Union, wedge, rotated) is made non-collidable (and hidden if small),
--      thin visible panes / frames in the opening are hidden, signs are lifted above it,
--   3. blockcasts a 3 x 5 box along the walk line (outside -> inside -> room target) and logs every hit,
--   4. runs PathfindingService (AgentRadius 2, AgentHeight 5) from the outside point to the room target.
-- The first candidate whose path succeeds wins; otherwise the next candidate is cut too.
-- Cut originals go to ServerStorage.RacTrainingCut. Nothing is named "door". No lights.
local PathfindingService = game:GetService("PathfindingService")

local function rb12Aabb(p)
	local cf, s = p.CFrame, p.Size
	local mn = Vector3.new(math.huge, math.huge, math.huge)
	local mx = -mn
	for _, a in ipairs({ -1, 1 }) do
		for _, b in ipairs({ -1, 1 }) do
			for _, c in ipairs({ -1, 1 }) do
				local q = cf * Vector3.new(a * s.X / 2, b * s.Y / 2, c * s.Z / 2)
				mn = Vector3.new(math.min(mn.X, q.X), math.min(mn.Y, q.Y), math.min(mn.Z, q.Z))
				mx = Vector3.new(math.max(mx.X, q.X), math.max(mx.Y, q.Y), math.max(mx.Z, q.Z))
			end
		end
	end
	return mn, mx
end

local function rb12AxisAligned(p)
	local cf = p.CFrame
	for _, v in ipairs({ cf.RightVector, cf.UpVector, cf.LookVector }) do
		local ok = false
		for _, a in ipairs({ Vector3.xAxis, Vector3.yAxis, Vector3.zAxis }) do
			if math.abs(math.abs(v:Dot(a)) - 1) < 0.002 then
				ok = true
			end
		end
		if not ok then
			return false
		end
	end
	return true
end

local function rb12Parked()
	local ServerStorage = game:GetService("ServerStorage")
	local parked = ServerStorage:FindFirstChild("RacTrainingCut")
	if not parked then
		parked = Instance.new("Folder")
		parked.Name = "RacTrainingCut"
		parked.Parent = ServerStorage
	end
	return parked
end

local function rb12Floor(x, z)
	local fy = floorAt(x, z)
	if fy and fy <= Config.FloorY + 1.0 then
		return fy, true
	end
	-- floorAt accepts anything within FloorTolerance; report the real hit
	local r = cast(Vector3.new(x, Config.FloorY + 4, z), Vector3.new(0, -9, 0))
	return r and r.Position.Y or nil, false
end

-- Cut one doorway. d = { name, wallAxis = "X" (wall runs along X, normal Z) or "Z", line, center, w, h, out = {x,z}, inn = {x,z} }
local function rb12Cut(d)
	local w, h = d.w or 5, d.h or 8
	local ox, oz, ix, iz = d.out[1], d.out[2], d.inn[1], d.inn[2]
	local fyOut, outOk = rb12Floor(ox, oz)
	local fyIn, inOk = rb12Floor(ix, iz)
	local fy = (inOk and fyIn) or (outOk and fyOut) or Config.FloorY
	-- refine the wall line: ray from the outside point toward the inside point at knee/chest height
	local line = d.line
	local dir = Vector3.new(ix - ox, 0, iz - oz)
	local alongX = d.wallAxis == "X"
	local wallHit = nil
	for _, yy in ipairs({ 1.5, 3, 5 }) do
		local r = cast(Vector3.new(ox, fy + yy, oz), dir)
		if r then
			local v = alongX and r.Position.Z or r.Position.X
			if math.abs(v - d.line) <= 2.0 then
				line = v
				wallHit = r.Instance
				break
			end
		end
	end
	print(string.format("TRAINING|DOORWAY2|%s|try|center %.2f on %s line %.2f (plan %.2f)|outside %.2f,%.2f floor %s|inside %.2f,%.2f floor %s|wall ray %s",
		d.name, d.center, alongX and "Z" or "X", line, d.line, ox, oz, fyOut and string.format("%.2f%s", fyOut, outOk and "" or " (NOT floor 1)") or "none",
		ix, iz, fyIn and string.format("%.2f%s", fyIn, inOk and "" or " (NOT floor 1)") or "none", wallHit and wallHit:GetFullName() or "none"))

	local a0, a1 = d.center - w / 2, d.center + w / 2 -- along-wall range of the opening
	local y0, y1 = fy + 0.05, fy + h
	local cx = alongX and d.center or line
	local cz = alongX and line or d.center
	local size = alongX and Vector3.new(w, h - 0.1, 4) or Vector3.new(4, h - 0.1, w)
	local op = OverlapParams.new()
	op.FilterType = Enum.RaycastFilterType.Exclude
	op.FilterDescendantsInstances = charList()
	op.RespectCanCollide = false
	op.MaxParts = 300
	local hits = workspace:GetPartBoundsInBox(CFrame.new(cx, (y0 + y1) / 2, cz), size, op)
	local parked = rb12Parked()
	local cut, nocol, hidden, lifted, kept = {}, {}, {}, {}, {}
	local nPiece = 0
	local function piece(src, mn, mx, lo, hi, b0, b1, tag)
		if hi - lo < 0.05 or b1 - b0 < 0.05 then
			return
		end
		nPiece += 1
		local c = Instance.new("Part")
		c.Name = "TrainingEntryWall_" .. d.name .. "_" .. tag .. nPiece
		if alongX then
			c.Size = Vector3.new(hi - lo, b1 - b0, mx.Z - mn.Z)
			c.CFrame = CFrame.new((lo + hi) / 2, (b0 + b1) / 2, (mn.Z + mx.Z) / 2)
		else
			c.Size = Vector3.new(mx.X - mn.X, b1 - b0, hi - lo)
			c.CFrame = CFrame.new((mn.X + mx.X) / 2, (b0 + b1) / 2, (lo + hi) / 2)
		end
		c.Color, c.Material, c.Transparency, c.Reflectance = src.Color, src.Material, src.Transparency, src.Reflectance
		c.CanCollide, c.CanQuery, c.CanTouch, c.CastShadow = src.CanCollide, src.CanQuery, src.CanTouch, src.CastShadow
		pcall(function()
			c.MaterialVariant = src.MaterialVariant
		end)
		c.Anchored = true
		c.TopSurface = Enum.SurfaceType.Smooth
		c.BottomSurface = Enum.SurfaceType.Smooth
		c:SetAttribute("RacTrainingCutFrom", src:GetFullName())
		c.Parent = src.Parent
	end
	for _, p in ipairs(hits) do
		if p:IsA("BasePart") and not p:IsA("Terrain") and not humanoidModel(p) and not p:IsDescendantOf(folder) and p.Parent ~= parked then
			local mn, mx = rb12Aabb(p)
			local isFloor = mx.Y <= fy + 0.35
			local isHigh = mn.Y >= y1 - 0.05
			local horiz = math.max(mx.X - mn.X, mx.Z - mn.Z)
			local thin = math.min(mx.X - mn.X, mx.Z - mn.Z)
			local hgt = mx.Y - mn.Y
			local name = p:GetFullName()
			if isFloor or isHigh or p.Name == "Baseplate" then
				-- floor / ceiling / header above the opening: leave
			elseif p.CanCollide then
				local block = p:IsA("Part") and p.Shape == Enum.PartType.Block and rb12AxisAligned(p)
				if block and horiz <= 120 then
					local lo, hi = (alongX and mn.X or mn.Z), (alongX and mx.X or mx.Z)
					piece(p, mn, mx, lo, math.min(hi, a0), mn.Y, mx.Y, "Side")
					piece(p, mn, mx, math.max(lo, a1), hi, mn.Y, mx.Y, "Side")
					local olo, ohi = math.max(lo, a0), math.min(hi, a1)
					piece(p, mn, mx, olo, ohi, math.max(mn.Y, y1), mx.Y, "Header")
					piece(p, mn, mx, olo, ohi, mn.Y, math.min(mx.Y, fy), "Sill")
					table.insert(cut, string.format("%s [%s %.1fx%.1fx%.1f x %.2f..%.2f z %.2f..%.2f y %.2f..%.2f]", name, p.ClassName, mx.X - mn.X, hgt, mx.Z - mn.Z, mn.X, mx.X, mn.Z, mx.Z, mn.Y, mx.Y))
					p.Parent = parked
				else
					p:SetAttribute("RacTrainingNoCollide", true)
					p.CanCollide = false
					if horiz <= 12 and p.Transparency < 1 then
						p:SetAttribute("RacTrainingHidden", p.Transparency)
						p.Transparency = 1
						table.insert(hidden, name)
					end
					table.insert(nocol, string.format("%s [%s %.1fx%.1fx%.1f]", name, p.ClassName, mx.X - mn.X, hgt, mx.Z - mn.Z))
				end
			elseif p.Transparency < 0.95 and horiz <= 12 then
				if string.find(string.lower(p.Name), "sign", 1, true) then
					local dy = (y1 + 0.15) - mn.Y
					p.CFrame = p.CFrame + Vector3.new(0, dy, 0)
					table.insert(lifted, string.format("%s +%.2f", name, dy))
				elseif thin <= 1.5 and hgt >= 4 then
					p:SetAttribute("RacTrainingHidden", p.Transparency)
					p.Transparency = 1
					table.insert(hidden, name)
				else
					table.insert(kept, name .. " (non-collidable decor)")
				end
			elseif horiz > 12 and p.Transparency < 0.95 then
				table.insert(kept, string.format("%s (large non-collidable mesh %.0fx%.0fx%.0f, visual only)", name, mx.X - mn.X, hgt, mx.Z - mn.Z))
			end
		end
	end
	-- sign trims next to lifted signs
	print(string.format("TRAINING|DOORWAY2|%s|cut %d|%s", d.name, #cut, #cut > 0 and table.concat(cut, "; ") or "-"))
	print(string.format("TRAINING|DOORWAY2|%s|no-collide %d|%s", d.name, #nocol, #nocol > 0 and table.concat(nocol, "; ") or "-"))
	print(string.format("TRAINING|DOORWAY2|%s|hidden %d|%s", d.name, #hidden, #hidden > 0 and table.concat(hidden, "; ") or "-"))
	if #lifted > 0 then
		print(string.format("TRAINING|DOORWAY2|%s|signs lifted|%s", d.name, table.concat(lifted, "; ")))
	end
	if #kept > 0 then
		print(string.format("TRAINING|DOORWAY2|%s|left (non-blocking)|%s", d.name, table.concat(kept, "; ")))
	end
	print(string.format("TRAINING|DOORWAY|%.2f,%.2f|%.1f|%.1f|parts cut: %d split, %d no-collide (%s)", cx, cz, w, h, #cut, #nocol, d.name))
	return fy, cx, cz
end

-- Blockcast a 3 x 5 box along a list of points; returns hit names (empty = clear).
local function rb12Walk(points, fy)
	local hitsOut = {}
	local ex = charList()
	for i = 1, #points - 1 do
		local a = Vector3.new(points[i][1], fy + 0.5 + 2.5, points[i][2])
		local b = Vector3.new(points[i + 1][1], fy + 0.5 + 2.5, points[i + 1][2])
		local dir = b - a
		if dir.Magnitude > 0.1 then
			local seen = 0
			local excl = table.clone(ex)
			while seen < 12 do
				local rp = RaycastParams.new()
				rp.FilterType = Enum.RaycastFilterType.Exclude
				rp.FilterDescendantsInstances = excl
				rp.RespectCanCollide = true
				local r = workspace:Blockcast(CFrame.lookAt(a, b), Vector3.new(3, 5, 0.2), dir, rp)
				if not r then
					break
				end
				seen += 1
				table.insert(excl, r.Instance)
				table.insert(hitsOut, string.format("%s @%.1f,%.1f,%.1f", r.Instance:GetFullName(), r.Position.X, r.Position.Y, r.Position.Z))
			end
		end
	end
	return hitsOut
end

local function rb12Path(from, to, label)
	local path = PathfindingService:CreatePath({ AgentRadius = 2, AgentHeight = 5, AgentCanJump = false })
	local ok, err = pcall(function()
		path:ComputeAsync(from, to)
	end)
	local status = ok and path.Status.Name or ("error: " .. tostring(err))
	local n = 0
	if ok and path.Status == Enum.PathStatus.Success then
		n = #path:GetWaypoints()
	end
	print(string.format("TRAINING|PATHTEST|%s|%d|%s|from %.1f,%.1f,%.1f to %.1f,%.1f,%.1f", status, n, label, from.X, from.Y, from.Z, to.X, to.Y, to.Z))
	return ok and path.Status == Enum.PathStatus.Success
end

local function rb12OpenTraining()
	local TR = Config.Training
	if not TR or TR.Enabled == false or not TR.Doorways then
		return
	end
	local t0 = os.clock()
	while workspace:GetAttribute("RacRoomsReady") ~= true and os.clock() - t0 < 15 do
		task.wait(0.25)
	end
	print(string.format("TRAINING|DOORWAY2|RacRoomsReady=%s after %.1f s", tostring(workspace:GetAttribute("RacRoomsReady")), os.clock() - t0))
	local target = TR.PathTarget or { -15, -14 }
	local tfy = rb12Floor(target[1], target[2]) or Config.FloorY
	local won = nil
	for idx, d in ipairs(TR.Doorways) do
		if d.enabled ~= false then
			local fy = rb12Cut(d)
			-- our own training props in the lane get moved out of the way (destroyed, logged)
			local lane = { d.out, d.inn }
			for _, v in ipairs(d.via or {}) do
				table.insert(lane, v)
			end
			table.insert(lane, target)
			local walk = rb12Walk(lane, fy)
			local cleared = {}
			for _, hname in ipairs(walk) do
				local mdlName = string.match(hname, "RacDetails%.AthleticTraining%.([%w_]+)")
				if mdlName and string.sub(mdlName, 1, 3) == "AT_" then
					local mdl = roomFolder("Athletic Training"):FindFirstChild(mdlName)
					if mdl and not cleared[mdlName] then
						cleared[mdlName] = true
						mdl:Destroy()
						print("TRAINING|WALKTEST|removed our prop from the lane|" .. mdlName)
					end
				end
			end
			if next(cleared) then
				walk = rb12Walk(lane, fy)
			end
			if #walk == 0 then
				print(string.format("TRAINING|WALKTEST|clear|%s|%.1f,%.1f -> %.1f,%.1f -> %.1f,%.1f", d.name, d.out[1], d.out[2], d.inn[1], d.inn[2], target[1], target[2]))
			else
				print(string.format("TRAINING|WALKTEST|%s|%d hit(s)|%s", d.name, #walk, table.concat(walk, "; ")))
			end
			task.wait(1.5) -- let the navmesh pick up the changed parts
			local from = Vector3.new(d.out[1], fy + 2.5, d.out[2])
			local to = Vector3.new(target[1], tfy + 2.5, target[2])
			local okPath = rb12Path(from, to, d.name)
			if not okPath then
				task.wait(2)
				okPath = rb12Path(from, to, d.name .. " (retry)")
			end
			if okPath then
				won = d.name
				break
			end
		end
	end
	print("TRAINING|DOORWAY2|result|" .. (won and ("open via " .. won) or "NO candidate produced a path"))
	-- the whole route from the middle of the Athletic Recovery corridor
	if TR.CorridorPoint then
		local c = TR.CorridorPoint
		local cfy = rb12Floor(c[1], c[2]) or Config.FloorY
		rb12Path(Vector3.new(c[1], cfy + 2.5, c[2]), Vector3.new(target[1], tfy + 2.5, target[2]), "corridor->room")
	end
end
task.spawn(function()
	local ok, err = pcall(rb12OpenTraining)
	if not ok then
		warn("[RacDetails] rb12 training doorway failed: " .. tostring(err))
		print("TRAINING|DOORWAY2|ERROR|" .. tostring(err))
	end
end)

-- rb13: the entrance goes DIRECTLY UNDER the RacRooms sign "ATHLETIC TRAINING ROOM / Volleyball | Wrestling"
-- (Workspace.RacRooms.Shell.AthleticRecoveryHall.TrainingRoomSign, hung by RacRoomsBuild layoutRecoveryHall on the
-- corridor's minX wall, facing the corridor). rb12 only removed invisible colliders on the corridor's south side, so
-- Gabe still saw a solid wall. This pass makes a VISIBLE 5 x 8 opening under the sign:
--   1. finds the sign at runtime (any SurfaceGui text with "Wrestling" / "Training Room") and logs TRAINING|SIGN,
--   2. lifts the sign + trim above the opening (shrinking the opening if the ceiling is too low),
--   3. removes EVERYTHING in the opening (2 studs hallway side -> wall depth + 2 studs room side): axis-aligned
--      blocks are split into matching side / header / sill pieces; small non-block parts (glass mesh, frames, trim)
--      are hidden and made non-collidable,
--   4. any big unsplittable mesh whose face is the wall here (or that rays still hit in the opening) is hidden and that
--      area is rebuilt from plain parts: visual copies of the invisible RAC_Tour colliders (which now have the
--      opening cut in them), plus a floor / ceiling slab where nothing else visible covers it,
--   5. clears the lane, then logs TRAINING|WALKTEST, TRAINING|PATHTEST and TRAINING|VISUAL.
local function rb13Look(t, fallback)
	t = t or fallback
	local mat = Enum.Material[t[4] or "Concrete"] or Enum.Material.Concrete
	return Color3.fromRGB(t[1], t[2], t[3]), mat
end

local function rb13FindSign(SD)
	local groups = {}
	for _, g in ipairs(workspace:GetDescendants()) do
		if g:IsA("TextLabel") or g:IsA("TextBox") or g:IsA("TextButton") then
			local txt = string.lower(g.Text or "")
			if string.find(txt, "wrestling", 1, true) or string.find(txt, "training room", 1, true) then
				local gui = g:FindFirstAncestorWhichIsA("SurfaceGui")
				local part = gui and (gui.Adornee or gui.Parent)
				if part and part:IsA("BasePart") then
					local k = groups[part]
					if not k then
						k = { part = part, gui = gui, text = {} }
						groups[part] = k
					end
					table.insert(k.text, (string.gsub(g.Text, "\n", " ")))
				end
			end
		end
	end
	local best, bestScore = nil, -math.huge
	for part, k in pairs(groups) do
		local all = string.lower(table.concat(k.text, " / "))
		local p = part.Position
		local n = part.CFrame:VectorToWorldSpace(Vector3.FromNormalId(k.gui.Face))
		local score = 0
		if string.find(all, "training room", 1, true) then score += 2 end
		if string.find(all, "wrestling", 1, true) then score += 2 end
		if p.X > -40 and p.X < 2 and p.Z > -45 and p.Z < 3 and p.Y < 15 then score += 3 end
		if part:IsDescendantOf(folder) then score -= 3 end
		-- rb14: the reader must stand OUTSIDE the training room (the room's own RoomSign faces into the room)
		local front = p + Vector3.new(n.X, 0, n.Z).Unit * 2
		local inRoom = false
		for _, rb in ipairs(SD.RoomRects or { { -35, -1.5, -40, -12.3 }, { -35, -7.6, -12.3, -2.5 } }) do
			if front.X > rb[1] and front.X < rb[2] and front.Z > rb[3] and front.Z < rb[4] then inRoom = true end
		end
		if inRoom then
			score -= 10
		else
			score += 4
		end
		if SD.SignName and part.Name == SD.SignName then score += 3 end
		print(string.format("TRAINING|SIGN|%s|%.2f,%.2f,%.2f|%.2fx%.2fx%.2f|facing %.2f,%.2f,%.2f|score %d|%s",
			part:GetFullName(), p.X, p.Y, p.Z, part.Size.X, part.Size.Y, part.Size.Z, n.X, n.Y, n.Z, score, table.concat(k.text, " / ")))
		if score > bestScore then
			best, bestScore = { part = part, pos = p, normal = n, size = part.Size }, score
		end
	end
	for _, d in ipairs(workspace:GetDescendants()) do
		if (d:IsA("Decal") or d:IsA("Texture")) then
			local nm = string.lower(d.Name)
			if string.find(nm, "wrestl", 1, true) or string.find(nm, "training", 1, true) then
				print("TRAINING|SIGN|decal|" .. d:GetFullName())
			end
		end
	end
	if not best or bestScore < 8 then
		local f = SD.FallbackSign
		print("TRAINING|SIGN|no runtime match scored >= 8; using Config fallback " .. string.format("%.2f,%.2f,%.2f", f.x, f.y, f.z))
		return { part = nil, pos = Vector3.new(f.x, f.y, f.z), normal = Vector3.new(f.face[1], 0, f.face[2]), size = Vector3.new(7, 1.8, 0.2) }
	end
	return best
end

local function rb13Open()
	local TR = Config.Training
	local SD = TR and TR.SignDoorway
	if not TR or TR.Enabled == false or not SD or SD.Enabled == false then
		return
	end
	local t0 = os.clock()
	while workspace:GetAttribute("RacRoomsReady") ~= true and os.clock() - t0 < 15 do
		task.wait(0.25)
	end
	print(string.format("TRAINING|SIGN|RacRoomsReady=%s after %.1f s", tostring(workspace:GetAttribute("RacRoomsReady")), os.clock() - t0))
	local S = rb13FindSign(SD)
	local sp, n = S.pos, S.normal
	if math.abs(n.X) >= math.abs(n.Z) then
		n = Vector3.new(n.X >= 0 and 1 or -1, 0, 0)
	else
		n = Vector3.new(0, 0, n.Z >= 0 and 1 or -1)
	end
	local alongX = n.Z ~= 0 -- wall runs along X when the sign faces +/-Z
	local nn = alongX and n.Z or n.X
	local center = alongX and sp.X or sp.Z
	local face = alongX and sp.Z or sp.X
	local W, H = SD.Width or 5, SD.Height or 8
	local depth = SD.WallDepth or 1.3
	local function P(along, across, y)
		if alongX then
			return Vector3.new(along, y, across)
		end
		return Vector3.new(across, y, along)
	end
	local outA, inA = face + nn * (SD.OutDist or 3.5), face - nn * (SD.InDist or 4.0)
	local fy = rb12Floor(alongX and center or outA, alongX and outA or center) or Config.FloorY
	print(string.format("TRAINING|SIGN|chosen|%s|%.2f,%.2f,%.2f|hallway side %s|wall runs along %s|floor %.2f",
		S.part and S.part:GetFullName() or "fallback", sp.X, sp.Y, sp.Z, tostring(n), alongX and "X" or "Z", fy))

	-- sign group = the sign part plus siblings whose name starts with its name (TrainingRoomSignTrim)
	local signParts = {}
	if S.part then
		for _, c in ipairs(S.part.Parent:GetChildren()) do
			if c:IsA("BasePart") and string.sub(c.Name, 1, #S.part.Name) == S.part.Name then
				table.insert(signParts, c)
			end
		end
	end
	local isSign = {}
	for _, p in ipairs(signParts) do
		isSign[p] = true
	end
	local function skip(p)
		return isSign[p] or humanoidModel(p) ~= nil or p:IsA("Terrain")
	end

	-- rb17: Gabe (9:16 PM): the opening goes NEXT TO the sign, not under it. The sign stays where RacRooms hung it.
	-- Measure the sign's extent along its wall; use the side with room for W (gap SignGap from the sign edge). If neither
	-- side of the partition fits (it is only ~10 studs long and the sign + trim take 7.3), use the wall around the corner
	-- on the side with more room (SD.Corner: the corridor-end south wall, which opens straight into the room).
	local placement = "under sign"
	local laneVia = SD.Via or {}
	if SD.Placement == "beside" then
		local smn = Vector3.new(math.huge, math.huge, math.huge)
		local smx = -smn
		if #signParts > 0 then
			for _, p in ipairs(signParts) do
				local mn, mx = rb12Aabb(p)
				smn, smx = smn:Min(mn), smx:Max(mx)
			end
		else
			local half = (S.size and S.size.X or 7) / 2 + 0.15
			smn = sp - Vector3.new(alongX and half or 0.2, 1, alongX and 0.2 or half)
			smx = sp + Vector3.new(alongX and half or 0.2, 1, alongX and 0.2 or half)
		end
		local sLo, sHi = alongX and smn.X or smn.Z, alongX and smx.X or smx.Z
		local wr = SD.WallRange or { -12.3, -2.8 }
		local gap = SD.SignGap or 0.3
		local spaceLo = (sLo - gap) - wr[1]
		local spaceHi = wr[2] - (sHi + gap)
		print(string.format("TRAINING|BESIDE|sign along %s %.2f..%.2f (Y %.2f..%.2f)|wall %.2f..%.2f|space low side %.2f|high side %.2f|need %.1f",
			alongX and "X" or "Z", sLo, sHi, smn.Y, smx.Y, wr[1], wr[2], spaceLo, spaceHi, W))
		if spaceLo >= W or spaceHi >= W then
			if spaceLo >= spaceHi then
				center = sLo - gap - W / 2
			else
				center = sHi + gap + W / 2
			end
			placement = "beside sign, same wall, " .. (spaceLo >= spaceHi and "low" or "high") .. " side"
		elseif math.max(spaceLo, spaceHi) >= (SD.MinWidth or 4) then
			W = math.max(spaceLo, spaceHi)
			center = spaceLo >= spaceHi and (sLo - gap - W / 2) or (sHi + gap + W / 2)
			placement = string.format("beside sign, same wall, narrowed to %.2f", W)
		elseif SD.Corner then
			local C = SD.Corner
			n = Vector3.new(C.normal[1], 0, C.normal[2])
			alongX = n.Z ~= 0
			nn = alongX and n.Z or n.X
			center = C.center
			W = math.min(W, C.maxWidth or W)
			depth = C.depth or 0.6
			face = C.line
			outA = alongX and C.out[2] or C.out[1]
			inA = alongX and C.inn[2] or C.inn[1]
			laneVia = C.via or {}
			local o = Vector3.new(C.out[1], (fy or 0) + 3, C.out[2])
			local rr = cast(o, Vector3.new(C.inn[1] - C.out[1], 0, C.inn[2] - C.out[2]))
			if rr then
				local v = alongX and rr.Position.Z or rr.Position.X
				if math.abs(v - C.line) <= 1.5 then face = v end
			end
			placement = string.format("beside sign, around the %s corner on %s (partition sides only %.2f / %.2f)", spaceLo >= spaceHi and "low" or "high", C.name, spaceLo, spaceHi)
		end
		fy = rb12Floor(alongX and center or outA, alongX and outA or center) or Config.FloorY
		print(string.format("TRAINING|BESIDE|%s|center %.2f on %s line %.2f|width %.2f|hallway +%s",
			placement, center, alongX and "Z" or "X", face, W, alongX and (nn > 0 and "Z" or "-Z") or (nn > 0 and "X" or "-X")))
	end
	-- rb19: Gabe (9:39 PM photo): the entrance is exactly where the double door sits under the sign.
	local doorMode = SD.Placement == "door" and SD.DoorRect ~= nil
	if doorMode then
		local DR = SD.DoorRect
		center = (DR.lo + DR.hi) / 2
		W = DR.hi - DR.lo
		placement = "at the double door under the sign"
		fy = rb12Floor(alongX and center or outA, alongX and outA or center) or Config.FloorY
		print(string.format("TRAINING|DOOR|%s|along %s %.2f..%.2f (center %.2f, width %.2f)|wall face %.2f|floor %.2f",
			placement, alongX and "X" or "Z", DR.lo, DR.hi, center, W, face, fy))
		-- one-shot dump: everything (CanQuery or not) around the double door, so its real bounds/owner show in the log
		local b = DR.dumpBox
		if b then
			local bmn, bmx = Vector3.new(b[1], b[2], b[3]), Vector3.new(b[4], b[5], b[6])
			local n0 = 0
			for _, d in ipairs(workspace:GetDescendants()) do
				if d:IsA("BasePart") and not d:IsA("Terrain") and humanoidModel(d) == nil then
					local mn, mx = rb12Aabb(d)
					if mx.X > bmn.X and mn.X < bmx.X and mx.Y > bmn.Y and mn.Y < bmx.Y and mx.Z > bmn.Z and mn.Z < bmx.Z
						and math.max(mx.X - mn.X, mx.Z - mn.Z) <= 40 then
						n0 += 1
						if n0 <= 40 then
							local tags = table.concat(game:GetService("CollectionService"):GetTags(d), ",")
							local m = d:FindFirstAncestorWhichIsA("Model")
							print(string.format("TRAINING|DOORDUMP|%s|%s|x %.2f..%.2f y %.2f..%.2f z %.2f..%.2f|collide %s query %s transp %.2f|tags %s|model %s|jaydoors-name %s",
								d:GetFullName(), d.ClassName, mn.X, mx.X, mn.Y, mx.Y, mn.Z, mx.Z, tostring(d.CanCollide), tostring(d.CanQuery), d.Transparency,
								tags ~= "" and tags or "-", m and m:GetFullName() or "-", tostring(string.find(string.lower(d.Name), "door", 1, true) ~= nil or (m and string.find(string.lower(m.Name), "door", 1, true) ~= nil) or false)))
						end
					end
				end
			end
			print(string.format("TRAINING|DOORDUMP|%d part(s) in box %.1f,%.1f,%.1f .. %.1f,%.1f,%.1f%s", n0, b[1], b[2], b[3], b[4], b[5], b[6], n0 > 40 and " (first 40 listed)" or ""))
		end
	end
	-- floor level check: locker lobby vs hallway vs training room vs opening sill (all floor 1)
	do
		local function fl(x, z)
			local r = cast(Vector3.new(x, Config.FloorY + 5, z), Vector3.new(0, -9, 0))
			return r and r.Position.Y or nil, r and r.Instance:GetFullName() or "none"
		end
		local lk = SD.LockerFloorPoint or { -9.7, 30.6 }
		local yl, nl = fl(lk[1], lk[2])
		local oh, onm = fl(alongX and center or outA, alongX and outA or center)
		local ir, inm = fl(alongX and center or inA, alongX and inA or center)
		local tr, tnm = fl(-15, -14)
		local function f2(v) return v and string.format("%.2f", v) or "none" end
		local worst = 0
		for _, v in ipairs({ oh, ir, tr }) do
			if v and yl then worst = math.max(worst, math.abs(v - yl)) end
		end
		print(string.format("TRAINING|LEVEL|locker lobby %s (%s)|hallway at opening %s (%s)|room inside %s (%s)|room open floor %s (%s)|sill %.2f|max diff vs locker %.2f%s",
			f2(yl), nl, f2(oh), onm, f2(ir), inm, f2(tr), tnm, fy, worst, worst > 0.5 and " DIFFERENT LEVEL" or " same level"))
	end

	-- 1. ceiling + sign lift
	local ex = charList()
	for _, p in ipairs(signParts) do table.insert(ex, p) end
	local ceilY = fy + 12
	do
		local rp = RaycastParams.new()
		rp.FilterType = Enum.RaycastFilterType.Exclude
		rp.FilterDescendantsInstances = ex
		rp.RespectCanCollide = false
		local r = workspace:Raycast(P(center, face + nn * 1.0, fy + 2), Vector3.new(0, 30, 0), rp)
		if r then ceilY = r.Position.Y end
	end
	if SD.LiftSign == false then
		H = math.max(SD.MinHeight or 6.0, math.min(H, ceilY - (SD.HeaderMin or 0.8) - fy))
		print(string.format("TRAINING|SIGN|not moved (rb17)|ceiling Y %.2f|opening height %.2f", ceilY, H))
	elseif #signParts > 0 then
		local smin, smax = math.huge, -math.huge
		for _, p in ipairs(signParts) do
			local mn, mx = rb12Aabb(p)
			smin, smax = math.min(smin, mn.Y), math.max(smax, mx.Y)
		end
		local sh = smax - smin
		if fy + H + 0.15 + sh > ceilY - 0.05 then
			H = math.max(SD.MinHeight or 6.0, math.min(H, ceilY - 0.2 - sh - 0.15 - fy))
		end
		local dy = (fy + H + 0.15) - smin
		if dy > 0 then
			for _, p in ipairs(signParts) do
				p.CFrame = p.CFrame + Vector3.new(0, dy, 0)
			end
		end
		print(string.format("TRAINING|SIGN|lifted %.2f (sign now Y %.2f..%.2f)|ceiling Y %.2f|opening height %.2f", math.max(dy, 0), smin + math.max(dy, 0), smax + math.max(dy, 0), ceilY, H))
	end

	local doorVisTop
	if doorMode then
		local DR = SD.DoorRect
		local sb = math.huge
		for _, p in ipairs(signParts) do
			local mn = rb12Aabb(p)
			sb = math.min(sb, mn.Y)
		end
		if sb == math.huge then sb = fy + (DR.colTopMax or 5.75) + (DR.colTopUnderSign or 0.15) end
		H = math.clamp(sb - (DR.colTopUnderSign or 0.15) - fy, DR.colTopMin or 5.3, DR.colTopMax or 5.75)
		doorVisTop = fy + math.min(DR.visTop or H, H)
		print(string.format("TRAINING|DOOR|sign bottom Y %.2f (not moved)|collider cut height %.2f|visual cut height %.2f (door frame above stays)", sb, H, doorVisTop - fy))
	end
	-- 2. cut everything in the opening
	local a0, a1 = center - W / 2, center + W / 2
	local y0, y1 = fy + 0.05, fy + H
	local c0, c1 = math.min(outA - nn * 1.5, inA + nn * 1.7), math.max(outA - nn * 1.5, inA + nn * 1.7) -- 2 studs out .. depth + 2 in
	local acrossMid, acrossLen = (c0 + c1) / 2, c1 - c0
	local boxCF = CFrame.new(P(center, acrossMid, (y0 + y1) / 2))
	local boxSize = alongX and Vector3.new(W, y1 - y0, acrossLen) or Vector3.new(acrossLen, y1 - y0, W)
	print(string.format("TRAINING|DOORWAY|%.2f,%.2f|%.1f|%.1f|%s|across %.2f..%.2f (hallway %s)", alongX and center or face, alongX and face or center, W, H, placement, c0, c1, alongX and (nn > 0 and "+Z" or "-Z") or (nn > 0 and "+X" or "-X")))
	local op = OverlapParams.new()
	op.FilterType = Enum.RaycastFilterType.Exclude
	op.FilterDescendantsInstances = charList()
	op.RespectCanCollide = false
	op.MaxParts = 500
	local parked = rb12Parked()
	local cut, hidden, bigs = {}, {}, {}
	local nPiece = 0
	local function piece(src, mn, mx, lo, hi, b0, b1, tag)
		if hi - lo < 0.05 or b1 - b0 < 0.05 then return end
		nPiece += 1
		local c = Instance.new("Part")
		c.Name = "TrainingEntryWall_Sign_" .. tag .. nPiece
		if alongX then
			c.Size = Vector3.new(hi - lo, b1 - b0, mx.Z - mn.Z)
			c.CFrame = CFrame.new((lo + hi) / 2, (b0 + b1) / 2, (mn.Z + mx.Z) / 2)
		else
			c.Size = Vector3.new(mx.X - mn.X, b1 - b0, hi - lo)
			c.CFrame = CFrame.new((mn.X + mx.X) / 2, (b0 + b1) / 2, (lo + hi) / 2)
		end
		c.Color, c.Material, c.Transparency, c.Reflectance = src.Color, src.Material, src.Transparency, src.Reflectance
		c.CanCollide, c.CanQuery, c.CanTouch, c.CastShadow = src.CanCollide, src.CanQuery, src.CanTouch, src.CastShadow
		pcall(function() c.MaterialVariant = src.MaterialVariant end)
		c.Anchored = true
		c.TopSurface = Enum.SurfaceType.Smooth
		c.BottomSurface = Enum.SurfaceType.Smooth
		c:SetAttribute("RacTrainingCutFrom", src:GetFullName())
		c.Parent = src.Parent
	end
	local function hide(p, why)
		if p:GetAttribute("RacTrainingHidden") == nil then
			p:SetAttribute("RacTrainingHidden", p.Transparency)
		end
		p.Transparency = 1
		p.CanCollide = false
		for _, d in ipairs(p:GetChildren()) do
			if d:IsA("Decal") or d:IsA("Texture") then d.Transparency = 1 end
			if d:IsA("SurfaceGui") then d.Enabled = false end
		end
		table.insert(hidden, p:GetFullName() .. " [" .. p.ClassName .. (why and (", " .. why) or "") .. "]")
	end
	local racRooms = workspace:FindFirstChild("RacRooms")
	local roomsShell = racRooms and racRooms:FindFirstChild("Shell")
	local tour = workspace:FindFirstChild("RAC_Tour")
	local props, ourRemoved = {}, {}
	local function isStructure(p)
		local fn = p:GetFullName()
		if string.find(fn, "OLDDOOR", 1, true) or string.find(fn, "StairHall", 1, true) then return false end -- owned elsewhere
		if tour and p:IsDescendantOf(tour) then return true end
		if roomsShell and p:IsDescendantOf(roomsShell) then return true end
		if racRooms and p:IsDescendantOf(racRooms) then return false end -- RacRooms furniture
		if p:IsDescendantOf(folder) then return false end -- our props
		local m = p:FindFirstAncestorWhichIsA("Model")
		return m == nil or m == workspace
	end
	local bandLo0, bandHi0 = math.min(face, face - nn * depth) - 0.9, math.max(face, face - nn * depth) + 0.9
	-- rb15: real mesh cut for visible RAC_Tour MeshParts that draw wall in the opening (Allow Mesh / Image APIs is on).
	-- Removes the triangles whose world-space centroid is inside the opening (W x H x wall thickness + 0.5), bakes the
	-- result with AssetService:CreateDataModelContentAsync so it REPLICATES to clients (a plain server EditableMesh is
	-- server-only), and applies it with MeshPart:ApplyMesh. Any failure -> TRAINING|MESHCUT|FAILED and rb14 fallback.
	local AssetService = game:GetService("AssetService")
	local meshCutOk, meshCutTried = {}, {}
	local mcA0, mcA1 = math.min(face, face - nn * depth) - 0.25, math.max(face, face - nn * depth) + 0.25
	local mcBox = { a0 = a0, a1 = a1, y0 = y0, y1 = y1, c0 = math.min(mcA0, mcA1) - 0.25 * 0, c1 = math.max(mcA0, mcA1) }
	if doorVisTop then mcBox.y1 = math.min(y1, doorVisTop) end
	-- the wall faces may sit a little off the collider band (mesh face at X -7.6 vs sign at -7.09): widen to the band
	mcBox.c0 = math.min(mcBox.c0, bandLo0)
	mcBox.c1 = math.max(mcBox.c1, bandHi0)
	local function tryMeshCut(mp)
		if meshCutTried[mp] ~= nil then return meshCutTried[mp] end
		meshCutTried[mp] = false
		if mp:GetAttribute("RacTrainingMeshBaked") then
			-- rb24: already cut in Studio by StudioBake and saved with the place; never cut or hide it again
			meshCutTried[mp], meshCutOk[mp] = true, true
			print(string.format("TRAINING|MESHCUT|baked|%s|cut saved in the place (%s)", mp:GetFullName(), tostring(mp:GetAttribute("RacTrainingMeshBaked"))))
			return true
		end
		if SD.MeshCut == false or not mp:IsA("MeshPart") or not (tour and mp:IsDescendantOf(tour)) then return false end
		local fn = mp:GetFullName()
		if string.find(fn, "OLDDOOR", 1, true) or string.find(fn, "StairHall", 1, true) then return false end
		local orig = { cf = mp.CFrame, size = mp.Size, tex = mp.TextureContent, color = mp.Color, mat = mp.Material,
			coll = mp.CollisionFidelity, rend = mp.RenderFidelity, canCollide = mp.CanCollide, canQuery = mp.CanQuery, ds = mp.DoubleSided }
		local em, newPart
		local clipStats = { clipped = 0, added = 0, keptArea = 0 }
		local ok, res = pcall(function()
			em = AssetService:CreateEditableMeshAsync(mp.MeshContent, { FixedSize = false })
			if not em then error("CreateEditableMeshAsync returned nil (editable memory budget)") end
			local verts = em:GetVertices()
			local vmn = Vector3.new(math.huge, math.huge, math.huge)
			local vmx = -vmn
			local pos = {}
			for _, v in ipairs(verts) do
				local q = em:GetPosition(v)
				pos[v] = q
				vmn = vmn:Min(q)
				vmx = vmx:Max(q)
			end
			local msize = vmx - vmn
			local mcen = (vmn + vmx) / 2
			local function sc(a, b) return (a > 1e-4) and (b / a) or 1 end
			local scale = Vector3.new(sc(msize.X, mp.Size.X), sc(msize.Y, mp.Size.Y), sc(msize.Z, mp.Size.Z))
			local sizeBefore = em:GetSize()
			local faces = em:GetFaces()
			local rm, straddle = {}, 0
			local clipFaces = {}
			local rmn = Vector3.new(math.huge, math.huge, math.huge)
			local rmx = -rmn
			local acrossSum, nAcross = 0, 0
			local function world(v) return mp.CFrame * ((pos[v] - mcen) * scale) end
			for _, f in ipairs(faces) do
				local fv = em:GetFaceVertices(f)
				local s = Vector3.zero
				local wmn = Vector3.new(math.huge, math.huge, math.huge)
				local wmx = -wmn
				for _, v in ipairs(fv) do
					local w = world(v)
					s += w
					wmn = wmn:Min(w)
					wmx = wmx:Max(w)
				end
				local cen = s / #fv
				local along = alongX and cen.X or cen.Z
				local acr = alongX and cen.Z or cen.X
				local la, ha = alongX and wmn.X or wmn.Z, alongX and wmx.X or wmx.Z
				local lc, hc = alongX and wmn.Z or wmn.X, alongX and wmx.Z or wmx.X
				local overlaps = ha > mcBox.a0 + 0.05 and la < mcBox.a1 - 0.05 and wmx.Y > mcBox.y0 + 0.05 and wmn.Y < mcBox.y1 - 0.05 and hc >= mcBox.c0 and lc <= mcBox.c1
				if overlaps and hc - lc <= 0.6 then
					-- rb18: wall-plane triangle crossing the opening: CLIP it (keep everything outside the opening exactly)
					table.insert(clipFaces, f)
					acrossSum += acr
					nAcross += 1
				elseif along >= mcBox.a0 and along <= mcBox.a1 and cen.Y >= mcBox.y0 and cen.Y <= mcBox.y1 and acr >= mcBox.c0 and acr <= mcBox.c1 then
					-- small non-wall detail wholly in the opening (jamb / trim): removed, its overshoot patched
					table.insert(rm, f)
					rmn = rmn:Min(wmn)
					rmx = rmx:Max(wmx)
					acrossSum += acr
					nAcross += 1
				elseif overlaps then
					straddle += 1
				end
			end
			if #rm == 0 and #clipFaces == 0 then
				error(string.format("no wall triangles in the opening (%d non-wall tris straddle it, %d total)", straddle, #faces))
			end
			-- read every attribute of the faces to clip before touching the mesh
			local function try(fnc, ...) local okk, v = pcall(fnc, ...) if okk then return v end return nil end
			local recs = {}
			for _, f in ipairs(clipFaces) do
				local fv = em:GetFaceVertices(f)
				local uvIds = try(function() return em:GetFaceUVs(f) end)
				local nIds = try(function() return em:GetFaceNormals(f) end)
				local cIds = try(function() return em:GetFaceColors(f) end)
				local poly = {}
				for i, v in ipairs(fv) do
					local w = world(v)
					poly[i] = {
						u = alongX and w.X or w.Z, y = w.Y, p = pos[v],
						uv = uvIds and uvIds[i] and try(function() return em:GetUV(uvIds[i]) end) or nil,
						n = nIds and nIds[i] and try(function() return em:GetNormal(nIds[i]) end) or nil,
						c = cIds and cIds[i] and try(function() return em:GetColor(cIds[i]) end) or nil,
						a = cIds and cIds[i] and try(function() return em:GetColorAlpha(cIds[i]) end) or nil,
					}
				end
				table.insert(recs, poly)
			end
			local function lerp(A, B, t)
				local r = { u = A.u + (B.u - A.u) * t, y = A.y + (B.y - A.y) * t, p = A.p:Lerp(B.p, t) }
				if A.uv and B.uv then r.uv = A.uv:Lerp(B.uv, t) end
				if A.n and B.n then r.n = A.n:Lerp(B.n, t) end
				if A.c and B.c then r.c = A.c:Lerp(B.c, t) end
				if A.a and B.a then r.a = A.a + (B.a - A.a) * t end
				return r
			end
			-- Sutherland-Hodgman against one half-plane: key "u" or "y", keep >= val (sgn 1) or <= val (sgn -1)
			local function clipHalf(poly, key, val, sgn)
				local out = {}
				local n = #poly
				for i = 1, n do
					local A, B = poly[i], poly[i % n + 1]
					local da, db = (A[key] - val) * sgn, (B[key] - val) * sgn
					if da >= 0 then table.insert(out, A) end
					if (da >= 0) ~= (db >= 0) then table.insert(out, lerp(A, B, da / (da - db))) end
				end
				return out
			end
			local A0, A1, Y0, Y1 = mcBox.a0, mcBox.a1, mcBox.y0, mcBox.y1
			local regions = {
				{ { "u", A0, -1 } },
				{ { "u", A1, 1 } },
				{ { "u", A0, 1 }, { "u", A1, -1 }, { "y", Y1, 1 } },
				{ { "u", A0, 1 }, { "u", A1, -1 }, { "y", Y0, -1 } },
			}
			for _, f in ipairs(clipFaces) do em:RemoveFace(f) end
			for _, f in ipairs(rm) do em:RemoveFace(f) end
			local added, keptArea = 0, 0
			local function area2(P1, P2, P3) return math.abs((P2.u - P1.u) * (P3.y - P1.y) - (P3.u - P1.u) * (P2.y - P1.y)) end
			for _, poly in ipairs(recs) do
				for _, reg in ipairs(regions) do
					local pc = poly
					for _, h in ipairs(reg) do
						if #pc < 3 then break end
						pc = clipHalf(pc, h[1], h[2], h[3])
					end
					if #pc >= 3 then
						local vids = {}
						for i, r in ipairs(pc) do vids[i] = em:AddVertex(r.p) end
						for i = 2, #pc - 1 do
							local ar = area2(pc[1], pc[i], pc[i + 1])
							if ar > 1e-5 then
								local fid = em:AddTriangle(vids[1], vids[i], vids[i + 1])
								added += 1
								keptArea += ar / 2
								local tri = { pc[1], pc[i], pc[i + 1] }
								if tri[1].uv and tri[2].uv and tri[3].uv then
									pcall(function() em:SetFaceUVs(fid, { em:AddUV(tri[1].uv), em:AddUV(tri[2].uv), em:AddUV(tri[3].uv) }) end)
								end
								if tri[1].n and tri[2].n and tri[3].n then
									pcall(function() em:SetFaceNormals(fid, { em:AddNormal(tri[1].n), em:AddNormal(tri[2].n), em:AddNormal(tri[3].n) }) end)
								end
								if tri[1].c and tri[2].c and tri[3].c then
									pcall(function() em:SetFaceColors(fid, { em:AddColor(tri[1].c, tri[1].a or 1), em:AddColor(tri[2].c, tri[2].a or 1), em:AddColor(tri[3].c, tri[3].a or 1) }) end)
								end
							end
						end
					end
				end
			end
			clipStats = { clipped = #clipFaces, added = added, keptArea = keptArea }
			local sizeAfter = em:GetSize()
			if (sizeAfter - sizeBefore).Magnitude > 0.01 then
				error(string.format("mesh bounds would change (%s -> %s); not applied", tostring(sizeBefore), tostring(sizeAfter)))
			end
			local hasBake = pcall(function() return AssetService.CreateDataModelContentAsync end)
			if not hasBake then error("AssetService:CreateDataModelContentAsync unavailable (server-side edit would not replicate)") end
			local result, baked = AssetService:CreateDataModelContentAsync(Content.fromObject(em))
			if result ~= Enum.CreateContentResult.Success then error("CreateDataModelContentAsync -> " .. tostring(result)) end
			local coll = orig.coll
			if orig.canCollide and (coll == Enum.CollisionFidelity.Box or coll == Enum.CollisionFidelity.Hull or coll == Enum.CollisionFidelity.Default) then
				coll = Enum.CollisionFidelity.PreciseConvexDecomposition -- so the hole is walkable if the mesh collides
			end
			newPart = AssetService:CreateMeshPartAsync(baked, { CollisionFidelity = coll, RenderFidelity = orig.rend })
			mp:ApplyMesh(newPart)
			return { n = #rm + #clipFaces, nInside = #rm, total = #faces, straddle = straddle, rmn = rmn, rmx = rmx, across = acrossSum / math.max(nAcross, 1), coll = coll }
		end)
		if newPart then pcall(function() newPart:Destroy() end) end
		if em then pcall(function() em:Destroy() end) end
		if not ok then
			print(string.format("TRAINING|MESHCUT|FAILED|%s|%s", fn, tostring(res)))
			return false
		end
		-- ApplyMesh overwrites MeshContent, TextureContent and collision; restore everything else
		pcall(function() mp.TextureContent = orig.tex end)
		mp.Size, mp.CFrame = orig.size, orig.cf
		mp.Color, mp.Material, mp.DoubleSided = orig.color, orig.mat, orig.ds
		mp.CanCollide, mp.CanQuery = orig.canCollide, orig.canQuery
		mp:SetAttribute("RacTrainingMeshCut", res.n)
		meshCutTried[mp], meshCutOk[mp] = true, true
		print(string.format("TRAINING|MESHCUT|ok|%s|removed %d tris|of %d|clipped %d wall tris to the opening -> %d tris kept outside it (%.1f sq studs)|%d detail tris removed whole|%d straddle (kept)|collision %s",
			fn, res.n, res.total, clipStats.clipped, clipStats.added, clipStats.keptArea, res.nInside, res.straddle, res.coll.Name))
		-- rb18: wall triangles are clipped exactly, so only whole-removed detail tris can overshoot the opening; patch those
		local patches = {}
		if res.nInside == 0 then
			print(string.format("TRAINING|MESHCUT|patches|%s|none needed|uncovered outside opening: none (wall tris clipped exactly)", fn))
			return true
		end
		local ra0, ra1 = alongX and res.rmn.X or res.rmn.Z, alongX and res.rmx.X or res.rmx.Z
		local rf = roomFolder("Athletic Training"):FindFirstChild("TrainingVisualRebuild")
		if not rf then
			rf = Instance.new("Folder")
			rf.Name = "TrainingVisualRebuild"
			rf.Parent = roomFolder("Athletic Training")
		end
		local pc, pm = rb13Look(SD.WallLook, { 196, 192, 184, "Concrete" })
		local function patch(lo, hi, b0, b1, tag)
			if hi - lo < 0.1 or b1 - b0 < 0.1 then return end
			local v = Instance.new("Part")
			v.Name = "TrainingMeshCutPatch_" .. tag
			v.Size = alongX and Vector3.new(hi - lo, b1 - b0, 0.2) or Vector3.new(0.2, b1 - b0, hi - lo)
			v.CFrame = CFrame.new(P((lo + hi) / 2, res.across, (b0 + b1) / 2))
			v.Color, v.Material = pc, pm
			v.Anchored, v.CanCollide, v.CanQuery, v.CanTouch = true, false, false, false
			v.Parent = rf
			table.insert(patches, string.format("%s size %.2fx%.2fx%.2f at %.2f,%.2f,%.2f", v.Name, v.Size.X, v.Size.Y, v.Size.Z, v.Position.X, v.Position.Y, v.Position.Z))
		end
		patch(ra0, a0, math.max(res.rmn.Y, fy), res.rmx.Y, "Left")
		patch(a1, ra1, math.max(res.rmn.Y, fy), res.rmx.Y, "Right")
		patch(math.max(ra0, a0), math.min(ra1, a1), y1, res.rmx.Y, "Header")
		print(string.format("TRAINING|MESHCUT|patches|%s|%s|detail removed span along %.2f..%.2f y %.2f..%.2f|uncovered outside opening: none", fn,
			#patches > 0 and table.concat(patches, "; ") or "none needed", ra0, ra1, res.rmn.Y, res.rmx.Y))
		return true
	end
	for _, p in ipairs(workspace:GetPartBoundsInBox(boxCF, boxSize, op)) do
		if p:IsA("BasePart") and not skip(p) and p.Parent ~= parked then
			local mn, mx = rb12Aabb(p)
			local horiz = math.max(mx.X - mn.X, mx.Z - mn.Z)
			local across = alongX and (mx.Z - mn.Z) or (mx.X - mn.X)
			if mx.Y <= fy + 0.35 or mn.Y >= y1 - 0.05 or p.Name == "Baseplate" then
				-- floor below / header above the opening
			elseif not isStructure(p) then
				local atModel = nil
				local tfo = roomFolder("Athletic Training")
				local m = p
				while m and m.Parent ~= tfo do
					m = m.Parent
				end
				if m and string.sub(m.Name, 1, 3) == "AT_" then atModel = m end
				if atModel and not ourRemoved[atModel] then
					ourRemoved[atModel] = true
					table.insert(props, atModel:GetFullName() .. " (our prop, removed)")
					atModel:Destroy()
				elseif not atModel then
					table.insert(props, p:GetFullName() .. " (prop, left untouched)")
				end
			elseif p:IsA("Part") and p.Shape == Enum.PartType.Block and rb12AxisAligned(p) and horiz <= 150 and across <= 2.5 then
				local lo, hi = (alongX and mn.X or mn.Z), (alongX and mx.X or mx.Z)
				piece(p, mn, mx, lo, math.min(hi, a0), mn.Y, mx.Y, "Side")
				piece(p, mn, mx, math.max(lo, a1), hi, mn.Y, mx.Y, "Side")
				local olo, ohi = math.max(lo, a0), math.min(hi, a1)
				piece(p, mn, mx, olo, ohi, math.max(mn.Y, y1), mx.Y, "Header")
				piece(p, mn, mx, olo, ohi, mn.Y, math.min(mx.Y, fy), "Sill")
				table.insert(cut, string.format("%s [%s %s T%.2f %.1fx%.1fx%.1f]", p:GetFullName(), p.ClassName, p.CanCollide and "collide" or "nocollide", p.Transparency, mx.X - mn.X, mx.Y - mn.Y, mx.Z - mn.Z))
				p.Parent = parked
			elseif horiz <= 14 and (mx.Y - mn.Y) <= 14 then
				local alongLen = alongX and (mx.X - mn.X) or (mx.Z - mn.Z)
				local biggerThanOpening = alongLen > W + 0.5 or (mx.Y - mn.Y) > H + 0.5
				if not (p:IsA("MeshPart") and p.Transparency < 0.9 and biggerThanOpening and tryMeshCut(p)) then
					hide(p)
				end
			else
				table.insert(bigs, p)
			end
		end
	end
	print(string.format("TRAINING|DOORWAY|cut %d|%s", #cut, #cut > 0 and table.concat(cut, "; ") or "-"))
	print(string.format("TRAINING|DOORWAY|hidden %d|%s", #hidden, #hidden > 0 and table.concat(hidden, "; ") or "-"))
	if #props > 0 then
		print("TRAINING|DOORWAY|props in volume|" .. table.concat(props, "; "))
	end

	-- rb16: RAC_Tour visual meshes (athletic_recovery...s0__c0, s3__c0, Plane4 glass) are CanQuery=false, so the spatial
	-- query above and the rays below never see them. Scan RAC_Tour directly. Small visuals inside the opening are hidden;
	-- anything larger is mesh-cut (only the triangles in the opening) and NEVER hidden whole.
	local function inOpen(mn, mx)
		local la, ha = alongX and mn.X or mn.Z, alongX and mx.X or mx.Z
		local lc, hc = alongX and mn.Z or mn.X, alongX and mx.Z or mx.X
		return ha > a0 + 0.05 and la < a1 - 0.05 and mx.Y > y0 + 0.2 and mn.Y < y1 - 0.2 and hc >= c0 and lc <= c1
	end
	local tourVis = {}
	if tour then
		for _, d in ipairs(tour:GetDescendants()) do
			if d:IsA("BasePart") and d.Transparency < 0.9 then
				local fn = d:GetFullName()
				if not (string.find(fn, "OLDDOOR", 1, true) or string.find(fn, "StairHall", 1, true)) then
					local mn, mx = rb12Aabb(d)
					if inOpen(mn, mx) then
						table.insert(tourVis, { d = d, mn = mn, mx = mx })
					end
				end
			end
		end
	end
	local tvLog = {}
	for _, t in ipairs(tourVis) do
		local d, mn, mx = t.d, t.mn, t.mx
		local alongLen = alongX and (mx.X - mn.X) or (mx.Z - mn.Z)
		local horiz = math.max(mx.X - mn.X, mx.Z - mn.Z)
		local small = alongLen <= W + 2.5 and (mx.Y - mn.Y) <= H + 4.5 and horiz <= 10 -- e.g. the Plane4 glass (6.4 x 9)
		if doorMode then
			-- rb19: hide only what fits inside the opening; anything sticking out (Plane4 glass, s3) is clipped or left
			local la, ha = alongX and mn.X or mn.Z, alongX and mx.X or mx.Z
			small = la >= a0 - 0.3 and ha <= a1 + 0.3 and mx.Y <= y1 + 0.3
		end
		local what
		if small then
			hide(d, "small visual in opening")
			what = "hidden"
		elseif d:IsA("MeshPart") then
			what = tryMeshCut(d) and "mesh-cut" or "mesh cut failed, left visible (never hide a room mesh)"
		else
			what = "large non-mesh visual, left"
		end
		table.insert(tvLog, string.format("%s [%s %.1fx%.1fx%.1f CanQuery=%s] %s", d:GetFullName(), d.ClassName, mx.X - mn.X, mx.Y - mn.Y, mx.Z - mn.Z, tostring(d.CanQuery), what))
	end
	print(string.format("TRAINING|VISUAL|RAC_Tour visuals in opening %d|%s", #tvLog, #tvLog > 0 and table.concat(tvLog, "; ") or "-"))

	-- 3. rays through the opening (both directions) to find what is still visibly in it
	local function rayVisible()
		local found, order = {}, {}
		for _, dir in ipairs({ 1, -1 }) do
			for _, da in ipairs({ -2, -1, 0, 1, 2 }) do
				for _, yy in ipairs({ 0.8, 2.5, 4.5, math.max(H - 1, 5) }) do
					local hallA = nn > 0 and c1 or c0
					local roomA = nn > 0 and c0 or c1
					local startA = dir == 1 and hallA or roomA
					local endA = dir == 1 and roomA or hallA
					local from = P(center + da, startA, fy + yy)
					local to = P(center + da, endA, fy + yy)
					local exl = charList()
					for _, sp2 in ipairs(signParts) do table.insert(exl, sp2) end
					for _ = 1, 8 do
						local rp = RaycastParams.new()
						rp.FilterType = Enum.RaycastFilterType.Exclude
						rp.FilterDescendantsInstances = exl
						rp.RespectCanCollide = false
						local r = workspace:Raycast(from, to - from, rp)
						if not r then break end
						table.insert(exl, r.Instance)
						if r.Instance.Transparency < 0.9 and not found[r.Instance] then
							found[r.Instance] = true
							table.insert(order, r.Instance)
						end
					end
				end
			end
		end
		return order
	end
	local rayHits = rayVisible()

	-- 4. big meshes: hide + rebuild when their face is this wall or a ray still sees them in the opening
	local rebuildFolder = roomFolder("Athletic Training"):FindFirstChild("TrainingVisualRebuild")
	if not rebuildFolder then
		rebuildFolder = Instance.new("Folder")
		rebuildFolder.Name = "TrainingVisualRebuild"
		rebuildFolder.Parent = roomFolder("Athletic Training")
	end
	local wallCol, wallMat = rb13Look(SD.WallLook, { 196, 192, 184, "Concrete" })
	local ceilCol, ceilMat = rb13Look(SD.CeilingLook, { 205, 203, 196, "Concrete" })
	local floorCol, floorMat = rb13Look(SD.FloorLook, { 128, 124, 118, "Concrete" })
	if not SD.FloorLook then
		local shell = workspace:FindFirstChild("RacRooms") and workspace.RacRooms:FindFirstChild("Shell")
		local fl = shell and shell:FindFirstChild("Floor", true)
		if fl and fl:IsA("BasePart") then floorCol, floorMat = fl.Color, fl.Material end
	end
	local rayHit = {}
	for _, p in ipairs(rayHits) do rayHit[p] = true end
	local bandLo, bandHi = math.min(face, face - nn * depth) - 0.9, math.max(face, face - nn * depth) + 0.9
	local cannot = {}
	local nVis = 0
	local function vpart(name, size, pos, col, mat)
		nVis += 1
		local v = Instance.new("Part")
		v.Name = name .. nVis
		v.Size, v.CFrame = size, CFrame.new(pos)
		v.Color, v.Material = col, mat
		v.Anchored, v.CanCollide, v.CanQuery, v.CanTouch = true, false, false, false
		v.CastShadow = true
		v.TopSurface = Enum.SurfaceType.Smooth
		v.BottomSurface = Enum.SurfaceType.Smooth
		v.Parent = rebuildFolder
		return v
	end
	local function rebuild(m)
		local mn, mx = rb12Aabb(m)
		hide(m, "big mesh, rebuilt from plain parts")
		local rmn = Vector3.new(mn.X - 0.7, mn.Y, mn.Z - 0.7)
		local rmx = Vector3.new(mx.X + 0.7, mx.Y, mx.Z + 0.7)
		local op2 = OverlapParams.new()
		op2.FilterType = Enum.RaycastFilterType.Exclude
		op2.FilterDescendantsInstances = { folder, table.unpack(charList()) }
		op2.RespectCanCollide = true
		op2.MaxParts = 400
		local walls, ledges = 0, 0
		for _, c in ipairs(workspace:GetPartBoundsInBox(CFrame.new((rmn + rmx) / 2), rmx - rmn, op2)) do
			if c:IsA("Part") and c.Shape == Enum.PartType.Block and c.Transparency >= 0.9 and rb12AxisAligned(c) and not skip(c) then
				local cmn, cmx = rb12Aabb(c)
				local imn = Vector3.new(math.max(cmn.X, rmn.X), math.max(cmn.Y, rmn.Y), math.max(cmn.Z, rmn.Z))
				local imx = Vector3.new(math.min(cmx.X, rmx.X), math.min(cmx.Y, rmx.Y), math.min(cmx.Z, rmx.Z))
				local s = imx - imn
				if s.X > 0.05 and s.Y > 0.05 and s.Z > 0.05 then
					local flat = s.Y <= 1.5 and math.max(s.X, s.Z) >= 3
					if flat and (imx.Y <= fy + 0.6 or imn.Y >= fy + 6) then
						-- floor / ceiling collider: covered by the slabs below
					else
						vpart(flat and "TrainingRebuildLedge_" or "TrainingRebuildWall_", s, (imn + imx) / 2, wallCol, wallMat)
						if flat then ledges += 1 else walls += 1 end
					end
				end
			end
		end
		-- floor / ceiling slabs only where nothing else visible covers them
		local function visibleHit(from, dir)
			local exl = charList()
			table.insert(exl, m)
			table.insert(exl, rebuildFolder)
			for _ = 1, 12 do
				local rp = RaycastParams.new()
				rp.FilterType = Enum.RaycastFilterType.Exclude
				rp.FilterDescendantsInstances = exl
				rp.RespectCanCollide = false
				local r = workspace:Raycast(from, dir, rp)
				if not r then return nil end
				if r.Instance.Transparency < 0.9 then return r end
				table.insert(exl, r.Instance)
			end
			return nil
		end
		local mid = Vector3.new((mn.X + mx.X) / 2, fy + 2, (mn.Z + mx.Z) / 2)
		local fl = visibleHit(mid, Vector3.new(0, -4, 0))
		local floorMade, ceilMade = false, false
		if not fl or fl.Position.Y < fy - 0.3 then
			vpart("TrainingRebuildFloor_", Vector3.new(mx.X - mn.X, 0.2, mx.Z - mn.Z), Vector3.new(mid.X, fy - 0.08, mid.Z), floorCol, floorMat)
			floorMade = true
		end
		local cl = visibleHit(mid, Vector3.new(0, mx.Y - fy + 2, 0))
		if not cl then
			local top = math.min(mx.Y, ceilY)
			if top > fy + 7 then
				vpart("TrainingRebuildCeiling_", Vector3.new(mx.X - mn.X, 0.2, mx.Z - mn.Z), Vector3.new(mid.X, top - 0.1, mid.Z), ceilCol, ceilMat)
				ceilMade = true
			end
		end
		print(string.format("TRAINING|VISUAL|rebuilt %s [%s %.1fx%.1fx%.1f x %.2f..%.2f z %.2f..%.2f]|%d wall + %d ledge copies of its colliders|floor slab %s|ceiling slab %s|wall look %s %s",
			m:GetFullName(), m.ClassName, mx.X - mn.X, mx.Y - mn.Y, mx.Z - mn.Z, mn.X, mx.X, mn.Z, mx.Z, walls, ledges, tostring(floorMade), tostring(ceilMade), tostring(wallCol), wallMat.Name))
	end
	local seenBig = {}
	local function considerBig(m, fromRay)
		if seenBig[m] or m.Transparency >= 0.9 or skip(m) or meshCutOk[m] then return end
		seenBig[m] = true
		local mn, mx = rb12Aabb(m)
		local lo, hi = (alongX and mn.Z or mn.X), (alongX and mx.Z or mx.X)
		local faceHere = (lo >= bandLo and lo <= bandHi) or (hi >= bandLo and hi <= bandHi)
		local horiz = math.max(mx.X - mn.X, mx.Z - mn.Z)
		if (faceHere or fromRay) and SD.RebuildHidesMesh == true and horiz <= (SD.RebuildMaxSize or 45) then
			rebuild(m)
		elseif faceHere or fromRay then
			if m:IsA("MeshPart") and not meshCutTried[m] then tryMeshCut(m) end
			if not meshCutOk[m] then
				table.insert(cannot, string.format("%s [%.0fx%.0fx%.0f not hidden: rb16 never hides a room mesh]", m:GetFullName(), mx.X - mn.X, mx.Y - mn.Y, mx.Z - mn.Z))
			end
		elseif faceHere or fromRay then
			table.insert(cannot, string.format("%s [%.0fx%.0fx%.0f too big to rebuild]", m:GetFullName(), mx.X - mn.X, mx.Y - mn.Y, mx.Z - mn.Z))
		end
	end
	for _, m in ipairs(bigs) do
		if m.Transparency < 0.9 and m:IsA("MeshPart") then
			tryMeshCut(m)
		end
		if m.CanCollide and not meshCutOk[m] then
			m:SetAttribute("RacTrainingNoCollide", true)
			m.CanCollide = false
			print(string.format("TRAINING|DOORWAY|no-collide big part in opening|%s [%s]", m:GetFullName(), m.ClassName))
		end
		considerBig(m, rayHit[m] == true)
	end
	for _, p in ipairs(rayHits) do
		if p.Transparency < 0.9 and not isSign[p] and not meshCutOk[p] then
			if p:IsA("MeshPart") then tryMeshCut(p) end
		end
		if p.Transparency < 0.9 and not isSign[p] and not meshCutOk[p] then
			local mn, mx = rb12Aabb(p)
			if math.max(mx.X - mn.X, mx.Z - mn.Z) <= 14 and (mx.Y - mn.Y) <= 14 then
				hide(p, "ray hit")
			else
				considerBig(p, true)
			end
		end
	end
	if #cannot > 0 then
		print("TRAINING|VISUAL|cannot open (needs a source change)|" .. table.concat(cannot, "; "))
	end

	-- rb19: the rb18 corridor-end cut is gone (that cut only ever happened at runtime). Prove the corner wall blocks;
	-- if any ray gets through, fill it with solid collidable concrete (full height to the ceiling, no lights).
	if doorMode and SD.GapFill then
		local G = SD.GapFill
		local rpG = RaycastParams.new()
		rpG.FilterType = Enum.RaycastFilterType.Exclude
		rpG.FilterDescendantsInstances = charList()
		rpG.RespectCanCollide = true
		local nb, nt, open = 0, 0, {}
		for _, x in ipairs(G.xs) do
			for _, yy in ipairs(G.ys) do
				nt += 1
				local r = workspace:Raycast(Vector3.new(x, fy + yy, G.from), Vector3.new(0, 0, (G.line - G.from) - 2.5), rpG)
				if r and r.Position.Z >= G.line - 1.2 then
					nb += 1 -- wall (or something solid in front of it) stops the ray before it gets past the wall line
				else
					table.insert(open, string.format("%.1f,%.1f%s", x, yy, r and (" hit " .. r.Instance:GetFullName() .. string.format(" at z %.2f", r.Position.Z)) or " no hit"))
				end
			end
		end
		local gcy = fy + 8.58
		do
			local rp = RaycastParams.new()
			rp.FilterType = Enum.RaycastFilterType.Exclude
			rp.FilterDescendantsInstances = charList()
			rp.RespectCanCollide = false
			local r = workspace:Raycast(Vector3.new((G.lo + G.hi) / 2, fy + 2, G.line + 1.5), Vector3.new(0, 30, 0), rp)
			if r then gcy = r.Position.Y end
		end
		local mcTouched = false
		for m in pairs(meshCutOk) do
			local mn, mx = rb12Aabb(m)
			if mn.Z <= G.line + 0.5 and mx.Z >= G.line - 0.5 then mcTouched = true end
		end
		if nb < nt then
			local f = Instance.new("Part")
			f.Name = "TrainingCornerWallFill"
			f.Size = Vector3.new(G.hi - G.lo, gcy - fy, G.thick or 0.6)
			f.CFrame = CFrame.new((G.lo + G.hi) / 2, fy + (gcy - fy) / 2, G.line - (G.thick or 0.6) / 2)
			f.Color, f.Material = wallCol, wallMat
			f.Anchored, f.CanCollide, f.CanQuery, f.CanTouch, f.CastShadow = true, true, true, false, true
			f.Parent = rebuildFolder
			print(string.format("TRAINING|GAPFILL|%s|%d of %d rays got through (%s)|added TrainingCornerWallFill size %.2fx%.2fx%.2f at %.2f,%.2f,%.2f (collidable concrete)",
				G.name, nt - nb, nt, table.concat(open, "; "), f.Size.X, f.Size.Y, f.Size.Z, f.Position.X, f.Position.Y, f.Position.Z))
		else
			print(string.format("TRAINING|GAPFILL|%s|blocked %d of %d rays at Z %.2f (X %.1f..%.1f, Y +1..+7)|no fill needed|rb18 corner cut off (placement %s)|corner mesh face %s",
				G.name, nb, nt, G.line, G.lo, G.hi, placement, mcTouched and "on a mesh that was cut elsewhere (cut limited to the door)" or "not touched"))
		end
	end

	-- 4b. collidable floor check along the corridor and lane; patch with an invisible collidable slab if missing
	do
		local function solidFloor(x, z)
			local rp = RaycastParams.new()
			rp.FilterType = Enum.RaycastFilterType.Exclude
			rp.FilterDescendantsInstances = charList()
			rp.RespectCanCollide = true
			local r = workspace:Raycast(Vector3.new(x, fy + 3, z), Vector3.new(0, -5, 0), rp)
			return r and r.Position.Y >= fy - 0.6 and r.Position.Y <= fy + 0.6
		end
		local pts = { { (alongX and center or outA), (alongX and outA or center) }, { (alongX and center or face), (alongX and face or center) }, { (alongX and center or inA), (alongX and inA or center) } }
		if TR.CorridorPoint then
			local c = TR.CorridorPoint
			local o = pts[1]
			for i = 0, 8 do
				table.insert(pts, { c[1] + (o[1] - c[1]) * i / 8, c[2] + (o[2] - c[2]) * i / 8 })
			end
		end
		local patched = 0
		for _, q in ipairs(pts) do
			if not solidFloor(q[1], q[2]) then
				patched += 1
				local f = Instance.new("Part")
				f.Name = "TrainingFloorPatch_" .. patched
				f.Size = Vector3.new(4, 0.4, 4)
				f.CFrame = CFrame.new(q[1], fy - 0.2, q[2])
				f.Anchored, f.CanCollide, f.Transparency = true, true, 1
				f.Parent = rebuildFolder
			end
		end
		print(string.format("TRAINING|FLOOR|%d of %d corridor/lane points had no collidable floor%s", patched, #pts, patched > 0 and " (patched)" or ""))
	end

	-- 5. lane + proof
	local target = TR.PathTarget or { -15, -14 }
	local tfy = rb12Floor(target[1], target[2]) or Config.FloorY
	local outP, inP = P(center, outA, 0), P(center, inA, 0)
	local lane = { { outP.X, outP.Z }, { inP.X, inP.Z } }
	for _, v in ipairs(laneVia) do table.insert(lane, v) end
	table.insert(lane, target)
	local walk = rb12Walk(lane, fy)
	local cleared = {}
	for _, hname in ipairs(walk) do
		local mdlName = string.match(hname, "RacDetails%.AthleticTraining%.([%w_]+)")
		if mdlName and string.sub(mdlName, 1, 3) == "AT_" and not cleared[mdlName] then
			local mdl = roomFolder("Athletic Training"):FindFirstChild(mdlName)
			if mdl and BAKED then
				cleared[mdlName] = true
				print("TRAINING|WALKTEST|baked prop in the lane, left where you put it|" .. mdlName)
			elseif mdl then
				cleared[mdlName] = true
				mdl:Destroy()
				print("TRAINING|WALKTEST|removed our prop from the lane|" .. mdlName)
			end
		end
	end
	if next(cleared) then walk = rb12Walk(lane, fy) end
	local laneTxt = {}
	for _, v in ipairs(lane) do table.insert(laneTxt, string.format("%.1f,%.1f", v[1], v[2])) end
	if #walk == 0 then
		print("TRAINING|WALKTEST|clear|" .. placement .. "|" .. table.concat(laneTxt, " -> "))
	else
		print(string.format("TRAINING|WALKTEST|%s|%d hit(s)|%s", placement, #walk, table.concat(walk, "; ")))
	end

	-- final visual scan of the opening (bbox based; big meshes listed with their size)
	local still = {}
	local op3 = OverlapParams.new()
	op3.FilterType = Enum.RaycastFilterType.Exclude
	op3.FilterDescendantsInstances = charList()
	op3.RespectCanCollide = false
	op3.MaxParts = 500
	local inner = alongX and Vector3.new(W - 0.2, y1 - y0 - 0.4, acrossLen) or Vector3.new(acrossLen, y1 - y0 - 0.4, W - 0.2)
	for _, p in ipairs(workspace:GetPartBoundsInBox(boxCF, inner, op3)) do
		if p:IsA("BasePart") and p.Transparency < 0.9 and not skip(p) and p.Parent ~= parked then
			local mn, mx = rb12Aabb(p)
			if mx.Y > fy + 0.35 + 0.2 and mn.Y < y1 - 0.25 then
				table.insert(still, string.format("%s [%s %.1fx%.1fx%.1f]%s", p:GetFullName(), p.ClassName, mx.X - mn.X, mx.Y - mn.Y, mx.Z - mn.Z, meshCutOk[p] and " (mesh-cut; bbox only)" or ""))
			end
		end
	end
	if tour then
		local seenStill = {}
		for _, d in ipairs(tour:GetDescendants()) do
			if d:IsA("BasePart") and d.Transparency < 0.9 and not seenStill[d] then
				local mn, mx = rb12Aabb(d)
				if inOpen(mn, mx) then
					seenStill[d] = true
					table.insert(still, string.format("%s [%s %.1fx%.1fx%.1f]%s", d:GetFullName(), d.ClassName, mx.X - mn.X, mx.Y - mn.Y, mx.Z - mn.Z, meshCutOk[d] and " (mesh-cut; bbox only)" or ""))
				end
			end
		end
	end
	print("TRAINING|VISUAL|parts still visible in opening: " .. (#still > 0 and table.concat(still, "; ") or "none"))
	local rh2 = rayVisible()
	local rhTxt = {}
	for _, p in ipairs(rh2) do table.insert(rhTxt, p:GetFullName()) end
	print("TRAINING|VISUAL|rays through opening hit visible: " .. (#rhTxt > 0 and table.concat(rhTxt, "; ") or "none"))

	task.wait(1.5)
	local from = Vector3.new(outP.X, fy + 2.5, outP.Z)
	local to = Vector3.new(target[1], tfy + 2.5, target[2])
	local okSign = rb12Path(from, to, placement)
	if not okSign then
		task.wait(2)
		okSign = rb12Path(from, to, placement .. " (retry)")
	end
	if not okSign and SD.FallbackRb12 ~= false and TR.DoorwaysRb12 and TR.DoorwaysRb12[1] then
		print("TRAINING|DOORWAY|under-sign path failed; also opening rb12 fallback " .. TR.DoorwaysRb12[1].name)
		rb12Cut(TR.DoorwaysRb12[1])
		task.wait(1.5)
	end
	if TR.CorridorPoint then
		local c = TR.CorridorPoint
		local cfy = rb12Floor(c[1], c[2]) or Config.FloorY
		rb12Path(Vector3.new(c[1], cfy + 2.5, c[2]), to, "corridor->room")
	end
end

-- rb20: Gabe (10:18 PM): "the ceiling and back wall still don't exist". The room is RacRooms-built inside an area the
-- RAC_Tour scan never covered: RacRooms only built walls for Z -40..-12 (minX/maxX/minZ) and skipped the ceiling
-- because findCeiling hit the invisible scan collider (~11.9). Survey every perimeter side and the ceiling grid with
-- visibility-aware rays (invisible colliders and props are skipped; CanQuery=false RAC_Tour meshes are checked by
-- bounds) and fill only what is missing: plain concrete, anchored, no lights, nothing named with "door".
local function rb20Shell()
	local TR = Config.Training
	local RS = TR and TR.RoomShell
	if not RS or RS.Enabled == false then return end
	local fy = rb12Floor(-15, -14) or Config.FloorY
	local ceilY = fy + (RS.CeilingHeight or 8.58)
	local tour = workspace:FindFirstChild("RAC_Tour")
	local tf = roomFolder("Athletic Training")
	local out = tf:FindFirstChild("TrainingShellFill")
	if out then out:Destroy() end
	out = Instance.new("Folder")
	out.Name = "TrainingShellFill"
	out.Parent = tf
	local wallCol, wallMat = rb13Look(TR.SignDoorway and TR.SignDoorway.WallLook, { 196, 192, 184, "Concrete" })
	local ceilCol, ceilMat = rb13Look(TR.SignDoorway and TR.SignDoorway.CeilingLook, { 205, 203, 196, "Concrete" })
	-- visible RAC_Tour meshes (CanQuery=false: rays never see them) near the room, by bounds
	local meshes = {}
	if tour then
		for _, d in ipairs(tour:GetDescendants()) do
			if d:IsA("MeshPart") and d.Transparency < 0.5 then
				local mn, mx = rb12Aabb(d)
				if mx.X > -37 and mn.X < 0 and mx.Z > -42 and mn.Z < -1 then
					table.insert(meshes, { d = d, mn = mn, mx = mx })
				end
			end
		end
	end
	local function newPart(name, size, pos, col, mat, collide, transp)
		local p = Instance.new("Part")
		p.Name = name
		p.Size = size
		p.CFrame = CFrame.new(pos)
		p.Color, p.Material = col, mat
		p.Anchored, p.CanCollide, p.CanQuery, p.CanTouch = true, collide, true, false
		p.Transparency = transp or 0
		p.CastShadow = (transp or 0) < 0.5
		p.TopSurface, p.BottomSurface = Enum.SurfaceType.Smooth, Enum.SurfaceType.Smooth
		p.Parent = out
		return p
	end
	local function desc(p)
		return string.format("%s size %.2fx%.2fx%.2f at %.2f,%.2f,%.2f", p.Name, p.Size.X, p.Size.Y, p.Size.Z, p.Position.X, p.Position.Y, p.Position.Z)
	end
	-- ray that skips invisible parts and anything not near the expected surface; returns hit or nil
	local function seek(origin, dir, accept, respectCollide)
		local ex = charList()
		table.insert(ex, out)
		for _ = 1, 8 do
			local rp = RaycastParams.new()
			rp.FilterType = Enum.RaycastFilterType.Exclude
			rp.FilterDescendantsInstances = ex
			rp.RespectCanCollide = respectCollide == true
			local r = workspace:Raycast(origin, dir, rp)
			if not r then return nil end
			if accept(r) then return r end
			table.insert(ex, r.Instance)
		end
		return nil
	end

	-- WALLS -------------------------------------------------------------------------------------------------
	local wallLog, added = {}, {}
	for _, S in ipairs(RS.Sides or {}) do
		local alongX = S.axis == "X" -- wall runs along X (a Z line)
		local o = S.out -- +1 / -1 along the across axis (outward, away from the room)
		local function pt(a, c, y) return alongX and Vector3.new(a, y, c) or Vector3.new(c, y, a) end
		local dirv = alongX and Vector3.new(0, 0, o * 3.2) or Vector3.new(o * 3.2, 0, 0)
		local hitsAcross = {}
		local cols = {}
		local nVis, nCol, n = 0, 0, 0
		local a = S.from + 0.5
		while a <= S.to - 0.5 + 1e-6 do
			n += 1
			local inDoor = S.skipFrom and a > S.skipFrom and a < S.skipTo
			local vis, col = true, true
			local visLow = true
			for _, yy in ipairs(RS.WallYs or { 1, 3, 5, 7, 8.2 }) do
				if not (inDoor and yy < (S.skipTop or 5.8)) then
					local origin = pt(a, S.line - o * 1.5, fy + yy)
					local r = seek(origin, dirv, function(r)
						local c = alongX and r.Position.Z or r.Position.X
						return r.Instance.Transparency < 0.5 and (c - S.line) * o >= -1.0 and (c - S.line) * o <= 1.6
					end, false)
					local ok = r ~= nil
					if r then table.insert(hitsAcross, alongX and r.Position.Z or r.Position.X) end
					if not ok then
						-- CanQuery=false scan meshes: a face whose room side is inside the mesh bounds, or a thin panel
						for _, m in ipairs(meshes) do
							local mn, mx = m.mn, m.mx
							local la, ha = alongX and mn.X or mn.Z, alongX and mx.X or mx.Z
							local lc, hc = alongX and mn.Z or mn.X, alongX and mx.Z or mx.X
							if a >= la and a <= ha and fy + yy >= mn.Y and fy + yy <= mx.Y then
								local inner = S.line - o * 0.5
								local thin = hc - lc < 0.3 and math.abs((lc + hc) / 2 - S.line) <= 0.8
								local face = (math.abs(lc - S.line) <= 0.8 or math.abs(hc - S.line) <= 0.8) and inner >= lc - 0.1 and inner <= hc + 0.1
								if thin or face then ok = true break end
							end
						end
					end
					if not ok then
						vis = false
						if yy < 6 then visLow = false end
					end
				end
			end
			for _, yy in ipairs({ 1, 3 }) do
				if not inDoor then
					local r = seek(pt(a, S.line - o * 1.5, fy + yy), dirv, function(r)
						local c = alongX and r.Position.Z or r.Position.X
						return (c - S.line) * o >= -1.0 and (c - S.line) * o <= 1.6
					end, true)
					if not r then col = false end
				end
			end
			if vis then nVis += 1 end
			if col then nCol += 1 end
			table.insert(cols, { a = a, vis = vis, visLow = visLow, col = col, door = inDoor })
			a += 1.0
		end
		table.sort(hitsAcross)
		local L = #hitsAcross > 0 and hitsAcross[math.ceil(#hitsAcross / 2)] or S.line
		if math.abs(L - S.line) > 1.0 then L = S.line end
		-- group columns into runs needing a visible wall (full height, or above the door only) or a collider only
		local function kind(c)
			if not c.vis then return c.door and "header" or "wall" end
			if not c.col then return "collider" end
			return nil
		end
		local runs, cur = {}, nil
		for _, c in ipairs(cols) do
			local k = kind(c)
			if k and cur and cur.k == k and math.abs(c.a - cur.hi - 0.5) < 0.01 then
				cur.hi = c.a + 0.5
			elseif k then
				cur = { k = k, lo = c.a - 0.5, hi = c.a + 0.5 }
				table.insert(runs, cur)
			else
				cur = nil
			end
		end
		local th = RS.WallThickness or 0.25
		local sideAdded = {}
		for i, rn in ipairs(runs) do
			local lo, hi = math.max(rn.lo, S.from), math.min(rn.hi, S.to)
			if rn.k == "header" then lo, hi = math.max(lo, S.skipFrom), math.min(hi, S.skipTo) end
			if hi - lo >= 0.3 then
				local y0 = rn.k == "header" and (fy + (S.skipTop or 5.8)) or fy
				local h = ceilY - y0
				local cA = L + o * th / 2
				local size = alongX and Vector3.new(hi - lo, h, th) or Vector3.new(th, h, hi - lo)
				local p = newPart("TrainingShellWall_" .. S.name .. "_" .. i, size, pt((lo + hi) / 2, cA, y0 + h / 2), wallCol, wallMat, true, rn.k == "collider" and 1 or 0)
				if rn.k == "collider" then p.Name = "TrainingShellCollider_" .. S.name .. "_" .. i end
				table.insert(sideAdded, desc(p))
				table.insert(added, p)
			end
		end
		print(string.format("TRAINING|WALLS|%s|line %s %.2f (measured %.2f)|%s %.1f..%.1f|visible %d/%d|collidable %d/%d|added %d|%s",
			S.name, alongX and "Z" or "X", S.line, L, alongX and "X" or "Z", S.from, S.to, nVis, n, nCol, n, #sideAdded, #sideAdded > 0 and table.concat(sideAdded, "; ") or "-"))
	end

	-- Corners where the shell walls stop short of each other. Overlap both walls so the player cannot slip out.
	local cornerH = ceilY - fy
	local corners = {
		{ "NW", -34.9, -3.02 },
		{ "NE", -7.55, -2.85 },
		{ "PartitionSouth", -7.55, -12.25 },
		{ "EastNorth", -1.6, -12.25 },
		{ "SW", -34.9, -39.9 },
		{ "SE", -1.6, -39.9 },
	}
	for _, c in ipairs(corners) do
		local p = newPart("TrainingShellCorner_" .. c[1], Vector3.new(1.35, cornerH, 1.35), Vector3.new(c[2], fy + cornerH / 2, c[3]), wallCol, wallMat, true, 0)
		p.CanQuery = true
	end
	-- North edge between the north wall and the door partition, and the corridor-end joint.
	newPart("TrainingShellSeal_NorthJoint", Vector3.new(1.8, cornerH, 0.7), Vector3.new(-7.9, fy + cornerH / 2, -2.85), wallCol, wallMat, true, 0)
	newPart("TrainingShellSeal_CorridorJoint", Vector3.new(1.6, cornerH, 0.8), Vector3.new(-7.8, fy + cornerH / 2, -12.3), wallCol, wallMat, true, 0)
	print("TRAINING|WALLS|corners sealed|6 posts + 2 joints")

	-- CEILING -----------------------------------------------------------------------------------------------
	local cell = RS.CeilingCell or 2
	local cells, total, coveredN = {}, 0, 0
	local function covered(x, z)
		local r = seek(Vector3.new(x, fy + 6.2, z), Vector3.new(0, (ceilY - fy) + 1.2 - 6.2, 0), function(r)
			if r.Instance.Transparency >= 0.5 then return false end
			if r.Position.Y < fy + 7.8 then return false end
			local mn, mx = rb12Aabb(r.Instance)
			return math.max(mx.X - mn.X, mx.Z - mn.Z) >= 6 and (mx.Y - mn.Y) <= 3
		end, false)
		if r then return true, r.Instance:GetFullName() end
		for _, m in ipairs(meshes) do
			local mn, mx = m.mn, m.mx
			if x >= mn.X and x <= mx.X and z >= mn.Z and z <= mx.Z and mn.Y >= fy + 7 and mn.Y <= ceilY + 1 then
				return true, m.d:GetFullName()
			end
		end
		return false
	end
	local coverBy = {}
	for ri, R in ipairs(RS.CeilingRects or {}) do
		local x0, x1, z0, z1 = R[1], R[2], R[3], R[4]
		local nx, nz = math.ceil((x1 - x0) / cell), math.ceil((z1 - z0) / cell)
		for ix = 0, nx - 1 do
			for iz = 0, nz - 1 do
				local cx0, cx1 = x0 + ix * cell, math.min(x1, x0 + (ix + 1) * cell)
				local cz0, cz1 = z0 + iz * cell, math.min(z1, z0 + (iz + 1) * cell)
				total += 1
				local ok, by = covered((cx0 + cx1) / 2, (cz0 + cz1) / 2)
				if ok then
					coveredN += 1
					coverBy[by] = (coverBy[by] or 0) + 1
				else
					table.insert(cells, { r = ri, ix = ix, iz = iz, x0 = cx0, x1 = cx1, z0 = cz0, z1 = cz1 })
				end
			end
		end
	end
	-- merge: runs along Z per column, then identical runs across neighbouring columns
	local byCol = {}
	for _, c in ipairs(cells) do
		local k = c.r .. ":" .. c.ix
		byCol[k] = byCol[k] or {}
		table.insert(byCol[k], c)
	end
	local strips = {}
	for _, list in pairs(byCol) do
		table.sort(list, function(p, q) return p.iz < q.iz end)
		local cur
		for _, c in ipairs(list) do
			if cur and c.iz == cur.izHi + 1 then
				cur.izHi, cur.z1 = c.iz, c.z1
			else
				cur = { r = c.r, ix = c.ix, izLo = c.iz, izHi = c.iz, x0 = c.x0, x1 = c.x1, z0 = c.z0, z1 = c.z1 }
				table.insert(strips, cur)
			end
		end
	end
	table.sort(strips, function(p, q)
		if p.r ~= q.r then return p.r < q.r end
		if p.izLo ~= q.izLo then return p.izLo < q.izLo end
		if p.izHi ~= q.izHi then return p.izHi < q.izHi end
		return p.ix < q.ix
	end)
	local rects = {}
	for _, s in ipairs(strips) do
		local last = rects[#rects]
		if last and last.r == s.r and last.izLo == s.izLo and last.izHi == s.izHi and last.ixHi + 1 == s.ix then
			last.ixHi, last.x1 = s.ix, s.x1
		else
			table.insert(rects, { r = s.r, izLo = s.izLo, izHi = s.izHi, ixHi = s.ix, x0 = s.x0, x1 = s.x1, z0 = s.z0, z1 = s.z1 })
		end
	end
	local cth = RS.CeilingThickness or 0.5
	local ceilLog = {}
	for i, q in ipairs(rects) do
		local p = newPart("TrainingCeilingFill_" .. i, Vector3.new(q.x1 - q.x0, cth, q.z1 - q.z0), Vector3.new((q.x0 + q.x1) / 2, ceilY + cth / 2, (q.z0 + q.z1) / 2), ceilCol, ceilMat, true, 0)
		table.insert(ceilLog, desc(p))
	end
	local byTxt = {}
	for k, v in pairs(coverBy) do table.insert(byTxt, k .. " x" .. v) end
	local after = 0
	local rpIn = RaycastParams.new()
	rpIn.FilterType = Enum.RaycastFilterType.Include
	rpIn.FilterDescendantsInstances = { out }
	for _, c in ipairs(cells) do
		if workspace:Raycast(Vector3.new((c.x0 + c.x1) / 2, fy + 6.2, (c.z0 + c.z1) / 2), Vector3.new(0, 6, 0), rpIn) then after += 1 end
	end
	print(string.format("TRAINING|CEILING|before %d/%d cells covered (%s)|added %d part(s) at bottom Y %.2f|after %d/%d covered|%s",
		coveredN, total, #byTxt > 0 and table.concat(byTxt, ", ") or "nothing", #rects, ceilY, coveredN + after, total, #ceilLog > 0 and table.concat(ceilLog, "; ") or "-"))
end
task.spawn(function()
	if workspace:GetAttribute("RacTrainingDoorwayBaked") then
		print("TRAINING|DOORWAY|baked|doorway cut saved in the place by StudioBake (" .. tostring(workspace:GetAttribute("RacTrainingDoorwayBaked")) .. ")|runtime pass only checks it and opens anything built at runtime in the way")
	end
	if BAKED then
		local old = roomFolder("Athletic Training"):FindFirstChild("TrainingVisualRebuild")
		if old then old:Destroy() end -- rb13 rebuilds it when it is needed
	end
	local ok, err = pcall(rb13Open)
	if not ok then
		warn("[RacDetails] rb13 sign doorway failed: " .. tostring(err))
		print("TRAINING|DOORWAY|ERROR|rb13|" .. tostring(err))
	end
	local ok2, err2 = true, nil
	if BAKED and roomFolder("Athletic Training"):FindFirstChild("TrainingShellFill") then
		print("TRAINING|CEILING|baked|TrainingShellFill is saved in the place; not rebuilt")
	else
		ok2, err2 = pcall(rb20Shell)
	end
	if not ok2 then
		warn("[RacDetails] rb20 ceiling/walls failed: " .. tostring(err2))
		print("TRAINING|CEILING|ERROR|" .. tostring(err2))
	end
end)

-- Optional flicker for any prop light flagged RacFlicker (vending machine).
if Config.Glow and Config.Glow.Flicker then
	local lights = {}
	for _, d in ipairs(folder:GetDescendants()) do
		if d:IsA("PointLight") and d:GetAttribute("RacFlicker") then
			table.insert(lights, { light = d, base = d.Brightness })
		end
	end
	if #lights > 0 then
		task.spawn(function()
			local rng = Random.new()
			while folder.Parent do
				task.wait(rng:NextNumber(2, 9))
				for _, l in ipairs(lights) do
					if l.light.Parent then
						for _ = 1, rng:NextInteger(1, 4) do
							l.light.Brightness = l.base * rng:NextNumber(0, 0.3)
							task.wait(rng:NextNumber(0.03, 0.12))
							l.light.Brightness = l.base
							task.wait(rng:NextNumber(0.03, 0.2))
						end
					end
				end
			end
		end)
	end
end

-- Door decals: put the GM / VOLLEYBALL decal on the locker-room door panels as SurfaceGuis.
-- Only adds a SurfaceGui child; the door part, its prompt and tweens are untouched.
local function panelNormalFace(panel, toward)
	local best, bestDot = Enum.NormalId.Front, -2
	local faces = {
		{ Enum.NormalId.Front, -panel.CFrame.LookVector },
		{ Enum.NormalId.Back, panel.CFrame.LookVector },
		{ Enum.NormalId.Right, panel.CFrame.RightVector },
		{ Enum.NormalId.Left, -panel.CFrame.RightVector },
	}
	for _, f in ipairs(faces) do
		local d = f[2]:Dot(toward)
		if d > bestDot then
			best, bestDot = f[1], d
		end
	end
	return best
end

local function applyDoorDecals()
	for _, dd in ipairs(Config.DoorDecals or {}) do
		if dd.enabled ~= false and dd.entryLeaf then
			-- rb45: the decal goes on the EntryLeaf of the RacDetails entry (MVB_/WVB_LockerEntry). Adds a SurfaceGui only.
			local entry = folder:FindFirstChild(dd.doorId, true)
			local leaf = entry and entry:FindFirstChild("EntryLeaf", true)
			if leaf and leaf:IsA("BasePart") then
				local existing = leaf:FindFirstChild("RacDetailsDecalGM") or (entry and entry:FindFirstChild("RacDetailsDecalGM", true))
				if existing then
					print(string.format("RACDETAILS|FIX|%s_Decal|placed|pos=%.2f,%.2f,%.2f|wall=EntryLeaf|already on %s", dd.doorId, leaf.Position.X, leaf.Position.Y, leaf.Position.Z, existing:GetFullName()))
				else
					local from = Vector3.new(dd.from[1], leaf.Position.Y, dd.from[2])
					local toward = Vector3.new(from.X - leaf.Position.X, 0, from.Z - leaf.Position.Z)
					Builders.doorDecalGui(leaf, panelNormalFace(leaf, toward.Magnitude > 0.01 and toward.Unit or leaf.CFrame.LookVector))
					print(string.format("RACDETAILS|FIX|%s_Decal|placed|pos=%.2f,%.2f,%.2f|wall=EntryLeaf|added GM decal", dd.doorId, leaf.Position.X, leaf.Position.Y, leaf.Position.Z))
				end
			else
				print(string.format("RACDETAILS|FIX|%s_Decal|skipped|reason=EntryLeaf of %s not found", dd.doorId, dd.doorId))
			end
		elseif dd.enabled ~= false then
			local fixes = workspace:FindFirstChild("RacFloor1Fixes")
			-- QA3: doors live in RacFloor1Fixes.Doors, so search descendants (was direct children only, so no door was ever found)
			local model = fixes and fixes:FindFirstChild("RacF1Entry_" .. dd.doorId, true)
			if not model and fixes and dd.near then
				-- the named door may sit elsewhere; use the closest RacFloor1 door to the room's doorway
				local best, bestD = nil, dd.radius or 8
				for _, m in ipairs(fixes:GetDescendants()) do
					if m:IsA("Model") and m:GetAttribute("RacDoorId") ~= nil then
						local p = m:GetPivot().Position
						local dist = (Vector3.new(p.X - dd.near[1], 0, p.Z - dd.near[2])).Magnitude
						if dist < bestD then
							best, bestD = m, dist
						end
					end
				end
				model = best
			end
			local done = false
			if model then
				local from = Vector3.new(dd.from[1], Config.FloorY + 3, dd.from[2])
				for _, panel in ipairs(model:GetChildren()) do
					if panel:IsA("BasePart") and panel.Name == "Panel" and not panel:FindFirstChild("RacDetailsDecalGM") then
						local toward = Vector3.new(from.X - panel.Position.X, 0, from.Z - panel.Position.Z)
						if toward.Magnitude > 0.01 then
							Builders.doorDecalGui(panel, panelNormalFace(panel, toward.Unit))
							done = true
						end
					end
				end
			end
			if done then
				print("[RacDetails] door decal on " .. dd.doorId)
				local fb = dd.fallbackId and folder:FindFirstChild(dd.fallbackId, true)
				if fb then
					fb:Destroy() -- the door itself carries the decal
				end
			else
				warn("[RacDetails] door " .. tostring(dd.doorId) .. " not found; using the wall panel " .. tostring(dd.fallbackId))
				local fb = dd.fallbackId and folder:FindFirstChild(dd.fallbackId, true)
				if fb then
					fb:SetAttribute("RacFallbackUsed", true)
				end
			end
		end
	end
end
task.spawn(function()
	task.wait(Config.DoorDecalWait or 20)
	if folder.Parent then
		pcall(applyDoorDecals)
	end
end)

-- Pitch-black mode dims SurfaceGuis/Neon added later. Keep the few faint glows (scoreboards, EXIT,
-- vending) faint by restoring them after the lighting pass touches them.
local function keepGlow(inst)
	if (inst:IsA("SurfaceGui") or inst:IsA("BasePart")) and inst:GetAttribute("RacGlowKeep") and not CollectionService:HasTag(inst, "RacKeepLit") then
		CollectionService:AddTag(inst, "RacKeepLit")
	end
	if inst:IsA("SurfaceGui") and inst:GetAttribute("RacGlowKeep") then
		inst.LightInfluence = 0
	elseif inst:IsA("BasePart") and inst:GetAttribute("RacGlowKeep") then
		inst.Material = Enum.Material.Neon
	end
end
for _, d in ipairs(folder:GetDescendants()) do
	keepGlow(d)
end
folder.DescendantAdded:Connect(keepGlow)
local glowWatch = folder.DescendantAdded:Connect(function() end)
glowWatch:Disconnect()
for _, d in ipairs(folder:GetDescendants()) do
	if d:GetAttribute("RacGlowKeep") then
		d.Changed:Connect(function()
			task.defer(keepGlow, d)
		end)
	end
end


---------------------------------------------------------------- rb6: locker room entry doors (hinge + keypad + NPC pass)
-- B.LockerRoomDoor leaves are named EntryLeaf (no "door" in any name) so Doors.server.lua does not grab them; this block
-- hinges them instead. Corridor side: the keypad's "Enter code" prompt opens a number pad on that player's screen
-- (RacLockerKeypadClient) and the SERVER checks the code. Room side: a plain Open/Close prompt (you can always leave).
-- Jay/Dan and any other non-player Humanoid open them automatically, no code. The codes live only here (server).
local LOCKER_CODES = {
	MVB_LockerEntry = "25134", -- men's volleyball locker room (Gabe, Dec 16)
	WVB_LockerEntry = "70842", -- women's volleyball locker room (Gabe, Dec 16). nil = any code opens it
}
do
	local TweenService = game:GetService("TweenService")
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local oldRemotes = ReplicatedStorage:FindFirstChild("RacLockerRemotes")
	if oldRemotes then oldRemotes:Destroy() end
	local remotes = Instance.new("Folder")
	remotes.Name = "RacLockerRemotes"
	local padEvent = Instance.new("RemoteEvent"); padEvent.Name = "OpenPad"; padEvent.Parent = remotes
	local submit = Instance.new("RemoteFunction"); submit.Name = "SubmitCode"; submit.Parent = remotes
	remotes.Parent = ReplicatedStorage

	local entries = {} -- [id] = door state
	local npcRoots = {}
	local function trackHumanoid(h)
		local char = h.Parent
		if not char or Players:GetPlayerFromCharacter(char) then return end
		local hrp = char:FindFirstChild("HumanoidRootPart") or char:WaitForChild("HumanoidRootPart", 5)
		if hrp and not Players:GetPlayerFromCharacter(char) then npcRoots[hrp] = true end
	end
	for _, d in ipairs(workspace:GetDescendants()) do
		if d:IsA("Humanoid") then task.spawn(trackHumanoid, d) end
	end
	workspace.DescendantAdded:Connect(function(d)
		if d:IsA("Humanoid") then task.defer(trackHumanoid, d) end
	end)

	local function setOpen(st, want, by)
		if st.busy or st.open == want then return end
		st.busy = true
		local tw = TweenService:Create(st.leaf, TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { CFrame = want and st.openCF or st.closedCF })
		tw:Play()
		tw.Completed:Wait()
		st.open = want
		st.busy = false
		st.lastNear = os.clock()
		st.byNpc = want and by == "npc" or false
		if st.padPrompt then st.padPrompt.ActionText = want and "Close" or "Enter code" end
		if st.inPrompt then st.inPrompt.ActionText = want and "Close" or "Open" end
		print(("RACDOOR|%s|%s|by=%s"):format(want and "OPEN" or "CLOSE", st.id, tostring(by)))
	end
	-- +1 = the room side of the closed leaf, -1 = the corridor/lobby side
	local function sideOf(st, pos)
		return ((pos - st.closedCF.Position):Dot(st.intoRoom) >= 0) and 1 or -1
	end
	local function hrpOf(player)
		local ch = player.Character
		return ch and ch:FindFirstChild("HumanoidRootPart")
	end

	local function setup(model)
		local leaf = model:FindFirstChild("EntryLeaf")
		local id = model:GetAttribute("RacDetailId") or model.Name
		if not leaf or entries[id] then return end
		local hx = (leaf:GetAttribute("HingeSide") == "Right") and 1 or -1
		local out = leaf:GetAttribute("Swing") == "out"
		local half = leaf.Size.X / 2
		local closedCF = leaf.CFrame
		-- local +Z of the leaf is the corridor face (B.LockerRoomDoor: +d = local -Z = into the room)
		local a = math.rad(90) * hx * (out and 1 or -1)
		local openCF = closedCF * CFrame.new(hx * half, 0, 0) * CFrame.Angles(0, a, 0) * CFrame.new(-hx * half, 0, 0)
		local st = { id = id, leaf = leaf, closedCF = closedCF, openCF = openCF, open = false, busy = false, lastNear = 0,
			intoRoom = closedCF.LookVector, code = LOCKER_CODES[id] } -- LookVector = local -Z = into the room
		entries[id] = st
		-- NPC pathing: the closed leaf does not block Jay's path (it opens as he arrives)
		if not leaf:FindFirstChildOfClass("PathfindingModifier") then
			local mod = Instance.new("PathfindingModifier")
			mod.Label = "RacDoor"
			mod.PassThrough = true
			mod.Parent = leaf
		end
		local keypad = model:FindFirstChild("KeypadLock")
		if keypad then
			local p = Instance.new("ProximityPrompt")
			p.Name = "KeypadPrompt"
			p.ActionText = "Enter code"
			p.ObjectText = "Keypad"
			p.HoldDuration = 0
			p.MaxActivationDistance = 7
			p.RequiresLineOfSight = true -- the closed leaf hides it from the room side
			p.Parent = keypad
			st.padPrompt = p
			p.Triggered:Connect(function(player)
				local hrp = hrpOf(player)
				if not hrp then return end
				if st.open then task.spawn(setOpen, st, false, player.Name) return end
				if sideOf(st, hrp.Position) > 0 then task.spawn(setOpen, st, true, player.Name) return end -- already inside
				print(("RACDOOR|PAD|%s|%s"):format(id, player.Name))
				padEvent:FireClient(player, id, model:GetAttribute("Room") or id)
			end)
		end
		local lever = model:FindFirstChild("LeverIn") or leaf
		local ip = Instance.new("ProximityPrompt")
		ip.Name = "InsidePrompt"
		ip.ActionText = "Open"
		ip.ObjectText = "Door"
		ip.HoldDuration = 0
		ip.MaxActivationDistance = 6
		ip.RequiresLineOfSight = true -- the closed leaf hides it from the corridor side
		ip.Parent = lever
		st.inPrompt = ip
		ip.Triggered:Connect(function(player)
			local hrp = hrpOf(player)
			if not hrp then return end
			if st.open then task.spawn(setOpen, st, false, player.Name)
			elseif sideOf(st, hrp.Position) > 0 then task.spawn(setOpen, st, true, player.Name) end
		end)
		print(("RACDOOR|READY|%s|hinge %s|swing %s|leaf %.2f,%.2f,%.2f|code %s"):format(id, hx > 0 and "Right" or "Left", out and "out" or "in",
			closedCF.X, closedCF.Y, closedCF.Z, st.code and "set" or "any"))
	end

	local lastTry, tries = {}, {}
	submit.OnServerInvoke = function(player, id, code)
		if type(id) ~= "string" or type(code) ~= "string" or #code < 1 or #code > 8 or not string.match(code, "^%d+$") then return false end
		local st = entries[id]
		if not st then return false end
		local now = os.clock()
		if lastTry[player] and now - lastTry[player] < 0.35 then return false end
		lastTry[player] = now
		local t = tries[player] or { n = 0, t0 = now }
		if now - t.t0 > 30 then t = { n = 0, t0 = now } end
		t.n += 1
		tries[player] = t
		if t.n > 15 then return false end
		local hrp = hrpOf(player)
		if not hrp or (hrp.Position - st.closedCF.Position).Magnitude > 12 then return false end
		local ok = (st.code == nil) or (code == st.code)
		print(("RACDOOR|CODE|%s|%s|%s"):format(id, ok and "ok" or "wrong", player.Name))
		if ok then task.spawn(setOpen, st, true, "code:" .. player.Name) end
		return ok
	end
	Players.PlayerRemoving:Connect(function(pl) lastTry[pl] = nil; tries[pl] = nil end)

	for _, d in ipairs(folder:GetDescendants()) do
		if d:IsA("Model") and d:GetAttribute("Kind") == "LockerRoomDoor" then setup(d) end
	end
	folder.DescendantAdded:Connect(function(d)
		if d:IsA("Model") and d:GetAttribute("Kind") == "LockerRoomDoor" then task.defer(setup, d) end
	end)

	-- NPCs open the doors as they come (no code); doors an NPC opened, or nobody is near, close again after a while
	local acc = 0
	RunService.Heartbeat:Connect(function(dt)
		acc += dt
		if acc < 0.2 then return end
		acc = 0
		local now = os.clock()
		for _, st in pairs(entries) do
			local c = st.closedCF.Position
			local npcNear, anyNear = false, false
			for hrp in pairs(npcRoots) do
				if not hrp.Parent then
					npcRoots[hrp] = nil
				elseif (hrp.Position - c).Magnitude < 7 and math.abs(hrp.Position.Y - c.Y) < 8 then
					npcNear = true
					break
				end
			end
			anyNear = npcNear
			if not anyNear then
				for _, pl in ipairs(Players:GetPlayers()) do
					local hrp = hrpOf(pl)
					if hrp and (hrp.Position - c).Magnitude < 6 then anyNear = true break end
				end
			end
			if anyNear then st.lastNear = now end
			if npcNear and not st.open and not st.busy then
				task.spawn(setOpen, st, true, "npc")
			elseif st.open and not st.busy and not anyNear and now - st.lastNear > (st.byNpc and 4 or 8) then
				task.spawn(setOpen, st, false, "auto")
			end
		end
	end)
end

-- rb21/rb22: Gabe (10:51 PM): "grab kyle and put him inside of the glass box" / "Size him to fit correctly inside".
-- rb22 (11:08 PM "He isn't in the box"): rb21 looked only for a Model named exactly "Kyle" and logged "not found within
-- 60 s". The [Kyle] print comes from a script saved in the place (server side, right after "[Sam] Ready", before the
-- player spawns at 135,2,44.7), and says his character is ready at 4.98, 7.50, 2.72. rb22 finds him robustly:
--   * any instance whose name contains "kyle" (model itself, or a script inside a rig) -> its Humanoid/AnimationController model
--   * any non-player Humanoid/AnimationController model within K.SpawnRadius of K.SpawnPoint
-- and dumps everything it sees so the log tells what he is. Then scale / place / keep him in the box. If something keeps
-- moving him back, it re-pivots on every Heartbeat while he is outside, and as a last resort anchors his root (logged).
do
	local K = Config.KyleInBox
	if K and K.Enabled ~= false then
		task.spawn(function()
			local ok, err = pcall(function()
				local RunService = game:GetService("RunService")
				local Bx = K.Box or { -35, -20.6, -30, -19.1 } -- x1, x2, z1, z2
				local ctr = K.Center or { -27.8, -24.55 }
				local floorY = K.FloorY or 0
				local maxH = K.MaxHeight or 7
				local margin = K.Margin or 0.6
				local sp = K.SpawnPoint or { 4.98, 7.5, 2.72 }
				local spawnPos = Vector3.new(sp[1], sp[2], sp[3])
				local spawnR = K.SpawnRadius or 8
				local function fmt(v) return string.format("%.2f,%.2f,%.2f", v.X, v.Y, v.Z) end
				local function rigOf(inst)
					-- nearest ancestor-or-self Model holding a Humanoid or AnimationController
					local m = inst
					while m and m ~= workspace and m ~= game do
						if m:IsA("Model") and (m:FindFirstChildOfClass("Humanoid") or m:FindFirstChildOfClass("AnimationController")) then
							return m
						end
						m = m.Parent
					end
					return nil
				end
				local function isPlayerChar(m)
					return Players:GetPlayerFromCharacter(m) ~= nil
				end
				local function hasKyleName(m)
					if string.find(string.lower(m.Name), "kyle", 1, true) then return "model name" end
					for _, d in ipairs(m:GetDescendants()) do
						if string.find(string.lower(d.Name), "kyle", 1, true) then return d.ClassName .. " " .. d.Name .. " inside" end
					end
					return nil
				end
				local function candidate(m)
					if not m or not m:IsA("Model") or not m:IsDescendantOf(workspace) or isPlayerChar(m) then return nil end
					if not (m:FindFirstChildOfClass("Humanoid") or m:FindFirstChildOfClass("AnimationController")) then return nil end
					local why = hasKyleName(m)
					if why then return "kyle name (" .. why .. ")" end
					return nil
				end
				local function otherNpc(m)
					local n = string.lower(m.Name)
					for _, w in ipairs(K.NotNames or { "dan", "jay", "sam", "stephanie", "joe" }) do
						if string.find(n, w, 1, true) then return true end
					end
					return false
				end
				local function nearSpawn(m)
					if not m or not m:IsA("Model") or not m:IsDescendantOf(workspace) or isPlayerChar(m) or otherNpc(m) then return false end
					if not (m:FindFirstChildOfClass("Humanoid") or m:FindFirstChildOfClass("AnimationController")) then return false end
					local okP, pv = pcall(function() return m:GetPivot().Position end)
					return okP and (pv - spawnPos).Magnitude <= spawnR
				end
				local home = nil -- rb24: Kyle baked in Studio (RacKyleBaked) -> his saved spot is home; keep him there
				local function inside(p)
					if home then return (p - home.Position).Magnitude < 2.5 end
					return p.X > Bx[1] + 0.2 and p.X < Bx[2] - 0.2 and p.Z > Bx[3] + 0.2 and p.Z < Bx[4] - 0.2 and p.Y > floorY - 2 and p.Y < floorY + 9
				end

				-- 0. survey: every instance named *kyle* anywhere we can see, and every non-player rig in Workspace
				local seenRig = {}
				local function survey(tag)
					local named = {}
					for _, svc in ipairs({ workspace, game:GetService("ServerStorage"), game:GetService("ReplicatedStorage"), game:GetService("ServerScriptService"), game:GetService("StarterPlayer"), game:GetService("Lighting") }) do
						local okD, list = pcall(function() return svc:GetDescendants() end)
						if okD then
							for _, d in ipairs(list) do
								if string.find(string.lower(d.Name), "kyle", 1, true) and #named < 25 then
									table.insert(named, d:GetFullName() .. " [" .. d.ClassName .. "]")
								end
							end
						end
					end
					print(string.format("TRAINING|KYLE|survey %s|named *kyle*: %d|%s", tag, #named, #named > 0 and table.concat(named, "; ") or "none"))
					local rigs = {}
					for _, d in ipairs(workspace:GetDescendants()) do
						if (d:IsA("Humanoid") or d:IsA("AnimationController")) and d.Parent and d.Parent:IsA("Model") then
							local m = d.Parent
							if not seenRig[m] and not isPlayerChar(m) then
								seenRig[m] = true
								local okP, pv = pcall(function() return m:GetPivot().Position end)
								local okE, ex = pcall(function() return m:GetExtentsSize() end)
								table.insert(rigs, string.format("%s [%s] at %s size %s dist-to-spawn %.1f", m:GetFullName(), d.ClassName,
									okP and fmt(pv) or "?", okE and fmt(ex) or "?", okP and (pv - spawnPos).Magnitude or -1))
							end
						end
					end
					for i = 1, #rigs, 8 do
						print(string.format("TRAINING|KYLE|rigs %s|%d-%d of %d|%s", tag, i, math.min(i + 7, #rigs), #rigs, table.concat(rigs, "; ", i, math.min(i + 7, #rigs))))
					end
					if #rigs == 0 then print("TRAINING|KYLE|rigs " .. tag .. "|no new non-player Humanoid/AnimationController models") end
					local op = OverlapParams.new()
					op.MaxParts = 300
					local near = {}
					local nearSet = {}
					for _, p in ipairs(workspace:GetPartBoundsInRadius(spawnPos, spawnR, op)) do
						local top = p
						while top.Parent and top.Parent ~= workspace do top = top.Parent end
						local rig = rigOf(p)
						local key = rig or top
						if not nearSet[key] and #near < 20 then
							nearSet[key] = true
							table.insert(near, key:GetFullName() .. (rig and (" (rig: " .. (rig:FindFirstChildOfClass("Humanoid") and "Humanoid" or "AnimationController") .. ")") or ""))
						end
					end
					print(string.format("TRAINING|KYLE|near spawn %s (%s r %.0f)|%s", tag, fmt(spawnPos), spawnR, #near > 0 and table.concat(near, "; ") or "nothing"))
				end

				local current, dumped = nil, {}
				local function dump(m, why)
					local hum = m:FindFirstChildOfClass("Humanoid")
					local ac = m:FindFirstChildOfClass("AnimationController")
					local hrp = m:FindFirstChild("HumanoidRootPart") or m.PrimaryPart
					local scripts, nAnch, nParts = {}, 0, 0
					local dark = 0
					for _, d in ipairs(m:GetDescendants()) do
						if d:IsA("LuaSourceContainer") then
							table.insert(scripts, d.ClassName .. " " .. d.Name .. ((d:IsA("BaseScript") and not d.Enabled) and " (disabled)" or ""))
						elseif d:IsA("BasePart") then
							nParts += 1
							if d.Anchored then nAnch += 1 end
							local c = d.Color
							if (c.R + c.G + c.B) / 3 < 0.12 then dark += 1 end
						end
					end
					print(string.format("TRAINING|KYLE|dump|%s|matched by %s|humanoid %s animctl %s rig %s hip %.2f health %.0f walkspeed %.1f|root %s at %s anchored %s|parts %d (anchored %d, very dark %d)|extents %s|scale %.3f|scripts %s",
						m:GetFullName(), why, hum and "yes" or "no", ac and "yes" or "no", hum and hum.RigType.Name or "-", hum and hum.HipHeight or 0, hum and hum.Health or 0, hum and hum.WalkSpeed or 0,
						hrp and hrp.Name or "none", hrp and fmt(hrp.Position) or "-", hrp and tostring(hrp.Anchored) or "-",
						nParts, nAnch, dark, fmt(m:GetExtentsSize()), m:GetScale(), #scripts > 0 and table.concat(scripts, "; ") or "none"))
				end
				local function snapToFloor(m)
					local cf, size = m:GetBoundingBox()
					local bottom = cf.Position.Y - size.Y / 2
					m:PivotTo(m:GetPivot() + Vector3.new(0, floorY - bottom + 0.02, 0))
				end
				local function place(m, why, quiet)
					if home then
						m:PivotTo(home)
					else
						local pos = Vector3.new(ctr[1], floorY + 3, ctr[2])
						m:PivotTo(CFrame.lookAt(pos, pos + Vector3.xAxis))
						snapToFloor(m)
					end
					local hrp = m:FindFirstChild("HumanoidRootPart") or m.PrimaryPart
					if hrp and not hrp.Anchored then
						pcall(function() hrp.AssemblyLinearVelocity = Vector3.zero end)
					end
					if not quiet then
						print(string.format("TRAINING|KYLE|placed at %s|facing +X|%s", fmt(m:GetPivot().Position), why))
					end
				end
				local function adopt(m, why)
					if current == m then return end
					current = m
					if not dumped[m] then
						dumped[m] = true
						dump(m, why)
					end
					local ext = m:GetExtentsSize()
					local s0 = m:GetScale()
					print(string.format("TRAINING|KYLE|found %s size %.2f,%.2f,%.2f scale %.3f|%s", m:GetFullName(), ext.X, ext.Y, ext.Z, s0, why))
					if m:GetAttribute("RacKyleBaked") then
						home = m:GetPivot()
						print(string.format("TRAINING|KYLE|baked|left where Studio saved him at %s (no runtime resize or move)|kept there if something moves him", fmt(home.Position)))
						return
					end
					local maxW = math.min(Bx[2] - Bx[1], Bx[4] - Bx[3]) - 2 * margin
					local k = 1
					if ext.Y > maxH then k = math.min(k, (maxH - 0.3) / ext.Y) end
					local w = math.max(ext.X, ext.Z)
					if w > maxW then k = math.min(k, maxW / w) end
					if ext.Y < (K.MinHeight or 3) then k = math.max(k, (K.MinHeight or 3) / ext.Y) end
					if math.abs(k - 1) > 0.01 then
						local okS, eS = pcall(function() m:ScaleTo(s0 * k) end)
						local e2 = m:GetExtentsSize()
						print(string.format("TRAINING|KYLE|scaled to %.3f (x%.3f)|now %.2f,%.2f,%.2f%s", m:GetScale(), k, e2.X, e2.Y, e2.Z, okS and "" or (" FAILED " .. tostring(eS))))
					else
						print(string.format("TRAINING|KYLE|scaled to %.3f (left at current size: height %.2f fits under %.1f)", s0, ext.Y, maxH))
					end
					place(m, "first placement")
					task.delay(2, function()
						if current == m and m.Parent then
							local okP, pv = pcall(function() return m:GetPivot().Position end)
							local _, size = m:GetBoundingBox()
							print(string.format("TRAINING|KYLE|check +2 s|at %s|inside box %s|height %.2f|parent %s", okP and fmt(pv) or "?", tostring(okP and inside(pv)), size.Y, m.Parent:GetFullName()))
						end
					end)
				end
				local function tryFind(tag)
					if current and current.Parent then return true end
					local nearest, nd = nil, math.huge
					for _, d in ipairs(workspace:GetDescendants()) do
						if d:IsA("Model") then
							local why = candidate(d)
							if why then adopt(d, why .. " (" .. tag .. ")") return true end
						elseif string.find(string.lower(d.Name), "kyle", 1, true) then
							local rig = rigOf(d)
							if rig and not isPlayerChar(rig) then adopt(rig, "kyle-named " .. d.ClassName .. " " .. d.Name .. " (" .. tag .. ")") return true end
						end
						if (d:IsA("Humanoid") or d:IsA("AnimationController")) and nearSpawn(d.Parent) then
							local dd = (d.Parent:GetPivot().Position - spawnPos).Magnitude
							if dd < nd then nearest, nd = d.Parent, dd end
						end
					end
					if nearest then
						adopt(nearest, string.format("nearest non-player rig to the [Kyle] spawn point (%.1f studs, %s)", nd, tag))
						return true
					end
					return false
				end

				survey("t0")
				tryFind("t0")
				local conn = workspace.DescendantAdded:Connect(function(d)
					if d:IsA("Humanoid") or d:IsA("AnimationController") or string.find(string.lower(d.Name), "kyle", 1, true) then
						task.delay(0.5, function()
							local rig = rigOf(d)
							if not rig or rig == current or isPlayerChar(rig) then return end
							local why = candidate(rig) or (nearSpawn(rig) and "non-player rig near the [Kyle] spawn point") or nil
							if why then
								if current and current.Parent then
									print("TRAINING|KYLE|second candidate seen, keeping " .. current:GetFullName() .. "|other " .. rig:GetFullName())
									return
								end
								if current then print("TRAINING|KYLE|respawned/new model " .. rig:GetFullName()) end
								current = nil
								adopt(rig, why .. " (added later)")
							end
						end)
					end
				end)
				local t0 = os.clock()
				local surveyed = { [3] = false, [10] = false, [30] = false }
				while not current and os.clock() - t0 < (K.WaitTimeout or 90) do
					task.wait(0.5)
					for t, done in pairs(surveyed) do
						if not done and os.clock() - t0 >= t then
							surveyed[t] = true
							survey(string.format("t+%ds", t))
							tryFind(string.format("t+%ds", t))
						end
					end
				end
				if not current then
					survey("final")
					print(string.format("TRAINING|KYLE|not found within %.0f s|no rig named *kyle* or near %s in Workspace on the server (client-only model? see survey lines)", K.WaitTimeout or 90, fmt(spawnPos)))
				end

				-- keep him in. Normal: 1 s check. If he keeps getting moved (>= FightCount re-pivots in 15 s), enforce on
				-- every Heartbeat while outside; if that still loses for 10 s, anchor his root as a last resort.
				local repivots = {}
				local nRepivot = 0
				local hbConn, hbStart, anchoredRoot = nil, 0, false
				local function recent(win)
					local n, now = 0, os.clock()
					for _, t in ipairs(repivots) do if now - t <= win then n += 1 end end
					return n
				end
				while true do
					task.wait(K.Watch or 1)
					local m = current
					if m and not m.Parent then
						current = nil
						if hbConn then hbConn:Disconnect() hbConn = nil end
						tryFind("re-find")
					elseif m and m:IsDescendantOf(workspace) then
						local p = m:GetPivot().Position
						if not inside(p) then
							nRepivot += 1
							table.insert(repivots, os.clock())
							if #repivots > 60 then table.remove(repivots, 1) end
							place(m, string.format("re-pivot #%d (was at %s)", nRepivot, fmt(p)))
							if not hbConn and recent(15) >= (K.FightCount or 3) then
								hbStart = os.clock()
								print(string.format("TRAINING|KYLE|warning: something keeps moving Kyle out (%d re-pivots in 15 s); enforcing every Heartbeat", recent(15)))
								local nHb = 0
								hbConn = RunService.Heartbeat:Connect(function()
									if current ~= m or not m.Parent then return end
									local q = m:GetPivot().Position
									if not inside(q) then
										nHb += 1
										place(m, "heartbeat", true)
										if not anchoredRoot and os.clock() - hbStart > 10 and nHb > 120 then
											local hrp = m:FindFirstChild("HumanoidRootPart") or m.PrimaryPart
											if hrp then
												anchoredRoot = true
												hrp.Anchored = true
												place(m, "anchored root (last resort)")
												print(string.format("TRAINING|KYLE|last resort: anchored %s after %d heartbeat re-pivots in %.0f s", hrp:GetFullName(), nHb, os.clock() - hbStart))
											end
										end
									end
								end)
							end
						end
					end
				end
			end)
			if not ok then
				warn("[RacDetails] rb22 Kyle failed: " .. tostring(err))
				print("TRAINING|KYLE|ERROR|" .. tostring(err))
			end
		end)
	end
end

-- rb23: Gabe (7:58 AM Dec 17): "delete the heat pack from the other area of the rac that isnt just the athletic
-- trainer room". The only heat pack should be the one in AT_HeatPackCabinet. The map's own World pickup
-- Workspace.JayPickups.Pickup_HeatPack (edit-time model in the rojo project, Handle at 8, 3.15, 20) sits outside the
-- training room bounds. Remove every HeatPack pickup / HeatPackItem outside those bounds, server-side, and keep watching
-- in case one is added again. Before removing the map pickup, park a copy in ServerStorage so the cabinet can still
-- clone the real item if it runs later. The cabinet's own item (HeatPackItem inside AT_HeatPackCabinet), the GiveItem
-- path, the item definition and Sam's quest are untouched.
do
	local R = Config.HeatPackOutsideRemoval
	if not R or R.Enabled ~= false then
		task.spawn(function()
			local ok, err = pcall(function()
				local ServerStorage = game:GetService("ServerStorage")
				local b = (R and R.Bounds) or { -34.9, -1.6, -39.9, -3.02 } -- x1, x2, z1, z2
				local removed = {}
				local function posOf(inst)
					if inst:IsA("BasePart") then return inst.Position end
					if inst:IsA("Model") then
						local h = inst:FindFirstChild("Handle", true)
						if h and h:IsA("BasePart") then return h.Position end
						return inst:GetPivot().Position
					end
					return nil
				end
				local function isHeatPackPickup(inst)
					if not (inst:IsA("Model") or inst:IsA("BasePart") or inst:IsA("Tool")) then return false end
					if inst:FindFirstAncestor("AT_HeatPackCabinet") or inst.Name == "AT_HeatPackCabinet" then return false end
					if string.find(inst:GetFullName(), "RacDetails", 1, true) then return false end
					local id = inst:GetAttribute("ItemId")
					local n = string.lower(inst.Name)
					if id == "HeatPack" then return true end
					if (n == "pickup_heatpack" or n == "heatpack" or n == "heatpackitem") and (inst:IsA("Model") or inst:IsA("Tool")) then return true end
					return false
				end
				local function consider(inst)
					if removed[inst] or not inst.Parent or not inst:IsDescendantOf(workspace) then return end
					if not isHeatPackPickup(inst) then return end
					-- a part inside a heat-pack model: judge the model instead
					local par = inst.Parent
					if inst:IsA("BasePart") and par and isHeatPackPickup(par) then return end
					local p = posOf(inst)
					if not p then return end
					if p.X >= b[1] and p.X <= b[2] and p.Z >= b[3] and p.Z <= b[4] then
						print(string.format("TRAINING|HEATPACK|kept %s at %.2f,%.2f,%.2f (inside the training room)", inst:GetFullName(), p.X, p.Y, p.Z))
						return
					end
					removed[inst] = true
					local path = inst:GetFullName()
					if not ServerStorage:FindFirstChild("RacTrainingHeatPackTemplate") then
						local okC, c = pcall(function() return inst:Clone() end)
						if okC and c then
							c.Name = "RacTrainingHeatPackTemplate"
							c.Parent = ServerStorage
						end
					end
					inst:Destroy()
					print(string.format("TRAINING|HEATPACK|removed %s at %.2f,%.2f,%.2f", path, p.X, p.Y, p.Z))
				end
				local t0 = os.clock()
				while not workspace:FindFirstChild("JayPickups") and os.clock() - t0 < 30 do task.wait(0.5) end
				local function sweep(tag)
					local n = 0
					-- Same full check as before. Yield so the 5-second resweep cannot freeze the server.
					local list = workspace:GetDescendants()
					for i, d in ipairs(list) do
						if i % 2500 == 0 then
							task.wait()
						end
						if d.Parent and isHeatPackPickup(d) then n += 1 consider(d) end
					end
					return n
				end
				local n0 = sweep("start")
				print(string.format("TRAINING|HEATPACK|outside-removal ready|JayPickups %s|%d heat pack pickup(s) seen|bounds X %.2f..%.2f Z %.2f..%.2f",
					workspace:FindFirstChild("JayPickups") and "present" or "missing", n0, b[1], b[2], b[3], b[4]))
				workspace.DescendantAdded:Connect(function(d)
					if d:IsA("Model") or d:IsA("Tool") or d:IsA("BasePart") then
						task.defer(consider, d)
						task.delay(1, function() consider(d) end)
					end
				end)
				-- slow re-sweep (other scripts may move or re-create pickups)
				while true do
					task.wait((R and R.Resweep) or 5)
					sweep("resweep")
				end
			end)
			if not ok then
				warn("[RacDetails] rb23 heat pack removal failed: " .. tostring(err))
				print("TRAINING|HEATPACK|outside-removal ERROR|" .. tostring(err))
			end
		end)
	end
end

-- rb63: log every loot chest (Workspace.RacLootChests, models named LootChest_*) for check_play.
task.spawn(function()
	local ok, err = pcall(function()
		local function scan()
			local found = {}
			for _, d in ipairs(workspace:GetDescendants()) do
				if d:IsA("Model") and string.sub(d.Name, 1, 10) == "LootChest_" then
					table.insert(found, d)
				end
			end
			table.sort(found, function(a, b) return a.Name < b.Name end)
			return found
		end
		task.wait(8)
		local found = scan()
		if #found == 0 then
			task.wait(10)
			found = scan()
		end
		print("RACCHEST|count=" .. tostring(#found))
		for _, m in ipairs(found) do
			local p = m:GetPivot().Position
			print(string.format("RACCHEST|name=%s|pos=%.1f,%.1f,%.1f", m.Name, p.X, p.Y, p.Z))
		end
	end)
	if not ok then
		warn("[RacDetails] rb63 RACCHEST scan failed: " .. tostring(err))
		print("RACCHEST|error|" .. tostring(err))
	end
end)

-- rbHALL: hallway cove base, green tall lockers and bins (module HallPolish in this folder).
do
	local okHall, errHall = pcall(function()
		local mod = script:FindFirstChild("HallPolish")
		if mod then
			require(mod).build(folder)
		end
	end)
	if not okHall then
		warn("[RacDetails] rbHALL HallPolish failed: " .. tostring(errHall))
	end
end

do local okLX, errLX = pcall(function() local m = script:FindFirstChild("LockerExtension"); if m then require(m).build(folder, Config.LOCKER_EXT_VARIANT) end end); if not okLX then warn("[RacDetails] LockerExtension failed: " .. tostring(errLX)) end end -- rbPHASE2 locker extension

-- Off: rbMENSBOX / rbMENSBOX2 / rbMENSBOX4 only printed. The near scan walked every workspace part
-- every 10 seconds for the first minute and hitched play. Nothing in the game reads those lines.
if true then
	return
end

-- rbMENSBOX: read-only candidate log for the men's VB locker room (X -22.76..-11.48, Z 4..33, centre Y 3.5..7.5).
-- Lists every visible part whose centre is in that box and whose own name is not a wall, locker/cubby, nameplate,
-- shelf, sign or shower part. Changes nothing.
task.spawn(function()
	local okMB, errMB = pcall(function()
		task.wait(12) -- let RacFloor1 and the other builders finish
		-- rbMENSBOX fix: test only the part's own name. Ancestor folders (MensVBLockerRoom, Finish...) are not
		-- tested, so the RacDetails men's props, the urinal AccessPanel, CabinetPanels etc. are listed.
		local EXCLUDE = { "wall", "locker", "cubb", "nameplate", "shelf", "sign", "shower", "_collision" }
		local function excluded(inst)
			local nm = string.lower(inst.Name)
			for _, w in ipairs(EXCLUDE) do
				if string.find(nm, w, 1, true) then
					return true
				end
			end
			return false
		end
		local n, banner = 0, nil
		for _, d in ipairs(workspace:GetDescendants()) do
			if d:IsA("BasePart") and d.Transparency < 1 then
				local p = d.Position
				if p.X >= -11.05 and p.X <= -0.27 and p.Z >= 4 and p.Z <= 33 and p.Y >= 3.5 and p.Y <= 7.5 then -- rbSWAP
					if d:FindFirstAncestor("MVB_AllAmericansBanner") then
						banner = d
					end
					if not excluded(d) then
						n += 1 -- rbMENSBOX2: per-part CAND lines dropped (was ~590 lines); only the summary count is printed
					end
				end
			end
		end
		print(string.format("RACMENSBOX|CANDIDATES|n=%d|MVB_AllAmericansBanner=%s", n, banner and "STILL PRESENT" or "absent (removed in Config, rbMENSBOX)"))
	end)
	if not okMB then
		warn("[RacDetails] rbMENSBOX candidate log failed: " .. tostring(errMB))
	end
end)

-- rbMENSBOX2: read-only wood log for the men's VB locker room (X -22.76..-11.48, Z 4..33, centre Y > 3, max size >= 3).
-- No name exclusions. Lists BaseParts, MeshParts and UnionOperations whose material is Wood/WoodPlanks, or whose colour
-- is in the wood / orange-brown range, with size, full CFrame (rotation included), material, colour and transparency.
-- Also lists any bulky part (min size >= 1.5) in that box whatever its material or transparency, tagged BULKY.
task.spawn(function()
	local okMW, errMW = pcall(function()
		task.wait(13)
		local function woodColour(c)
			local r, g, b = c.R * 255, c.G * 255, c.B * 255
			return r >= 90 and r > g and g > b and (r - b) >= 35 and (r - g) <= 110
		end
		local nWood, nBulky = 0, 0
		for _, d in ipairs(workspace:GetDescendants()) do
			if d:IsA("BasePart") then
				local p, s = d.Position, d.Size
				if p.X >= -11.05 and p.X <= -0.27 and p.Z >= 4 and p.Z <= 33 and p.Y > 3 then -- rbSWAP
					local maxS, minS = math.max(s.X, s.Y, s.Z), math.min(s.X, s.Y, s.Z)
					if maxS >= 3 then
						local mat = d.Material
						local woodMat = mat == Enum.Material.Wood or mat == Enum.Material.WoodPlanks
						local woodCol = woodColour(d.Color)
						local bulky = minS >= 1.5
						if woodMat or woodCol or bulky then
							if woodMat or woodCol then nWood += 1 else nBulky += 1 end
							local c = d.Color
							local cf = { d.CFrame:GetComponents() }
							local tag = (woodMat or woodCol) and "WOOD" or "BULKY"
							print(string.format(
								"RACMENSBOX|%s|%s|%s|size %.2f,%.2f,%.2f|cf %.2f,%.2f,%.2f rot %.2f,%.2f,%.2f,%.2f,%.2f,%.2f,%.2f,%.2f,%.2f|%s|rgb %d,%d,%d|transp %.2f|woodmat=%s|woodcol=%s",
								tag, d:GetFullName(), d.ClassName, s.X, s.Y, s.Z,
								cf[1], cf[2], cf[3], cf[4], cf[5], cf[6], cf[7], cf[8], cf[9], cf[10], cf[11], cf[12],
								(tostring(mat):gsub("Enum.Material.", "")),
								math.floor(c.R * 255 + 0.5), math.floor(c.G * 255 + 0.5), math.floor(c.B * 255 + 0.5),
								d.Transparency, tostring(woodMat), tostring(woodCol)))
						end
					end
				end
			end
		end
		print(string.format("RACMENSBOX|WOODSUMMARY|wood=%d|bulkyOther=%d", nWood, nBulky))
	end)
	if not okMW then
		warn("[RacDetails] rbMENSBOX2 wood log failed: " .. tostring(errMW))
	end
end)


-- rbMENSBOX4: read-only region + player-overlap log for the men's VB locker room. Prints only; creates, moves and destroys nothing.
-- Region: every BasePart (incl. MeshParts) and every Model/Tool/Accessory bounding box with largest side 1.5..12 whose
-- centre is inside X -22.76..-11.48, Y 0..10, Z 4..33. Any material, transparent included. No print cap; sorted by
-- smallest side, descending. Scans Workspace, players' characters and Backpacks, and workspace.CurrentCamera.
-- Format: RACMENSREGION|S|t=<n>|kind=Part/Model|path|class|size|pos|material|rgb|transp
-- Near: for each player, HRP position and every BasePart (workspace incl. camera, characters, backpacks) whose world AABB
-- overlaps a 4-stud radius around the HRP, by iterating descendants (CanQuery=false parts included). own=1 = the player's
-- own character or a tool/accessory held by it.
-- Format: RACMENSREGION|S|HRP|player|pos   and   RACMENSREGION|S|NEAR|path|class|size|pos|material|rgb|transp|canQuery|canCollide|own=0/1|player
task.spawn(function()
	local PlayersSvc = game:GetService("Players")
	local SIDE = "S"
	local function inRegion(p)
		return p.X >= -11.05 and p.X <= -0.27 and p.Y >= 0 and p.Y <= 10 and p.Z >= 4 and p.Z <= 33 -- rbSWAP
	end
	local function rgbOf(c)
		return string.format("%d,%d,%d", math.floor(c.R * 255 + 0.5), math.floor(c.G * 255 + 0.5), math.floor(c.B * 255 + 0.5))
	end
	local function matOf(d)
		return (tostring(d.Material):gsub("Enum.Material.", ""))
	end
	local function roots()
		local r = { workspace }
		for _, plr in ipairs(PlayersSvc:GetPlayers()) do
			if plr.Character then table.insert(r, plr.Character) end
			local bp = plr:FindFirstChildOfClass("Backpack")
			if bp then table.insert(r, bp) end
		end
		local cam = workspace.CurrentCamera
		if cam then table.insert(r, cam) end
		return r
	end
	local function allInstances()
		local seen, out = {}, {}
		for _, root in ipairs(roots()) do
			if root ~= workspace and not seen[root] then
				seen[root] = true
				table.insert(out, root)
			end
			for _, d in ipairs(root:GetDescendants()) do
				if not seen[d] then
					seen[d] = true
					table.insert(out, d)
				end
			end
		end
		return out
	end
	local function scan(t)
		local rows = {}
		for _, d in ipairs(allInstances()) do
			if d:IsA("BasePart") then
				local s = d.Size
				local mx = math.max(s.X, s.Y, s.Z)
				if mx >= 1.5 and mx <= 12 and inRegion(d.Position) then
					table.insert(rows, { min = math.min(s.X, s.Y, s.Z), kind = "Part", inst = d, s = s, p = d.Position,
						mat = matOf(d), rgb = rgbOf(d.Color), tr = d.Transparency })
				end
			end
			if d:IsA("Model") then
				local okB, cf, s = pcall(function()
					local c, sz = d:GetBoundingBox()
					return c, sz
				end)
				if okB and cf and s then
					local mx = math.max(s.X, s.Y, s.Z)
					if mx >= 1.5 and mx <= 12 and inRegion(cf.Position) then
						local pp = d.PrimaryPart or d:FindFirstChildWhichIsA("BasePart", true)
						table.insert(rows, { min = math.min(s.X, s.Y, s.Z), kind = "Model", inst = d, s = s, p = cf.Position,
							mat = pp and matOf(pp) or "-", rgb = pp and rgbOf(pp.Color) or "-", tr = pp and pp.Transparency or -1 })
					end
				end
			end
		end
		table.sort(rows, function(a, b) return a.min > b.min end)
		for _, r in ipairs(rows) do
			local s, p = r.s, r.p
			print(string.format("RACMENSREGION|%s|t=%d|kind=%s|%s|%s|%.2f,%.2f,%.2f|%.2f,%.2f,%.2f|%s|%s|%.2f",
				SIDE, t, r.kind, r.inst:GetFullName(), r.inst.ClassName, s.X, s.Y, s.Z, p.X, p.Y, p.Z, r.mat, r.rgb, r.tr))
		end
		print(string.format("RACMENSREGION|%s|SUMMARY|t=%d|n=%d|printed=%d", SIDE, t, #rows, #rows))
	end
	local function near(t)
		local parts = {}
		for _, d in ipairs(allInstances()) do
			if d:IsA("BasePart") then table.insert(parts, d) end
		end
		for _, plr in ipairs(PlayersSvc:GetPlayers()) do
			local char = plr.Character
			local hrp = char and char:FindFirstChild("HumanoidRootPart")
			if hrp and hrp:IsA("BasePart") then
				local h = hrp.Position
				print(string.format("RACMENSREGION|%s|HRP|t=%d|%s|%.2f,%.2f,%.2f", SIDE, t, plr.Name, h.X, h.Y, h.Z))
				local bp = plr:FindFirstChildOfClass("Backpack")
				local rows = {}
				for _, d in ipairs(parts) do
					local cf, s = d.CFrame, d.Size
					local rgt, up, lk = cf.RightVector, cf.UpVector, cf.LookVector
					local ex = math.abs(rgt.X) * s.X / 2 + math.abs(up.X) * s.Y / 2 + math.abs(lk.X) * s.Z / 2
					local ey = math.abs(rgt.Y) * s.X / 2 + math.abs(up.Y) * s.Y / 2 + math.abs(lk.Y) * s.Z / 2
					local ez = math.abs(rgt.Z) * s.X / 2 + math.abs(up.Z) * s.Y / 2 + math.abs(lk.Z) * s.Z / 2
					local p = cf.Position
					local dx = math.max(math.abs(h.X - p.X) - ex, 0)
					local dy = math.max(math.abs(h.Y - p.Y) - ey, 0)
					local dz = math.max(math.abs(h.Z - p.Z) - ez, 0)
					local dist = math.sqrt(dx * dx + dy * dy + dz * dz)
					if dist <= 4 then
						local own = (char and d:IsDescendantOf(char)) and 1 or 0
						table.insert(rows, { d = d, dist = dist, own = own, bp = bp })
					end
				end
				table.sort(rows, function(a, b) return a.dist < b.dist end)
				for _, r in ipairs(rows) do
					local d = r.d
					local s, p = d.Size, d.Position
					print(string.format("RACMENSREGION|%s|NEAR|t=%d|%s|%s|%.2f,%.2f,%.2f|%.2f,%.2f,%.2f|%s|%s|%.2f|%s|%s|own=%d|%s|dist=%.2f",
						SIDE, t, d:GetFullName(), d.ClassName, s.X, s.Y, s.Z, p.X, p.Y, p.Z, matOf(d), rgbOf(d.Color), d.Transparency,
						tostring(d.CanQuery), tostring(d.CanCollide), r.own, plr.Name, r.dist))
				end
				print(string.format("RACMENSREGION|%s|NEARSUMMARY|t=%d|%s|n=%d", SIDE, t, plr.Name, #rows))
			end
		end
	end
	local regionAt = { [20] = true, [60] = true }
	local t0 = os.clock()
	for t = 10, 60, 10 do
		local w = t - (os.clock() - t0)
		if w > 0 then task.wait(w) end
		if regionAt[t] then
			local ok, err = pcall(scan, t)
			if not ok then warn("rbMENSBOX4 region log failed: " .. tostring(err)) end
		end
		local ok2, err2 = pcall(near, t)
		if not ok2 then warn("rbMENSBOX4 near log failed: " .. tostring(err2)) end
		if t == 20 and regionAt[25] then
			local w2 = 25 - (os.clock() - t0)
			if w2 > 0 then task.wait(w2) end
			local ok3, err3 = pcall(scan, 25)
			if not ok3 then warn("rbMENSBOX4 region log failed: " .. tostring(err3)) end
		end
	end
end)

-- rbCOOKIE: Gabe (6:10 PM Dec 23): "Put a hint in the upstairs classroom ... on the screen in the front."
-- Floor-2 classroom X 49.4..66.6, Z -12.2..32.5 (4 rows of tables at Z 0.5/7.5/14.9/23.8, chairs on the +Z side
-- facing -Z). The front wall is the -Z wall, where RAC_Tour.signin_tv3 hangs. A separate off-white screen is
-- built just in front of that TV, aligned to the TV's own CFrame. No lights, no Neon.
task.spawn(function()
	local ok, err = pcall(function()
		local tour = workspace:WaitForChild("RAC_Tour", 30)
		local tvModel = tour and tour:FindFirstChild("signin_tv3#2877")
		local tv = tvModel and tvModel:FindFirstChildWhichIsA("BasePart", true)
		if not tv then
			warn("COOKIEHINT|skipped|reason=RAC_Tour.signin_tv3 not found")
			return
		end
		local old = folder:FindFirstChild("CookieHintScreen")
		if old then old:Destroy() end
		local m = Instance.new("Model")
		m.Name = "CookieHintScreen"
		local look = tv.CFrame.LookVector -- points into the room (+Z)
		local base = tv.CFrame + look * (tv.Size.Z / 2 + 0.05)
		local function piece(name, size, offset, color, shape)
			local p = Instance.new("Part")
			p.Name = name
			p.Size = size
			p.CFrame = base * offset
			p.Color = color
			p.Material = Enum.Material.SmoothPlastic
			p.Anchored = true
			p.CanCollide = false
			p.CanTouch = false
			p.CanQuery = false
			p.CastShadow = false
			if shape then p.Shape = shape end
			p.Parent = m
			return p
		end
		local screen = piece("CookieHintPanel", Vector3.new(8, 4.5, 0.06), CFrame.new(), Color3.fromRGB(242, 238, 226))
		piece("CookieHintRoller", Vector3.new(8.4, 0.18, 0.16), CFrame.new(0, 2.25 + 0.09, -0.02), Color3.fromRGB(70, 70, 72))
		local gui = Instance.new("SurfaceGui")
		gui.Name = "CookieHintText"
		gui.Face = Enum.NormalId.Front
		gui.LightInfluence = 1
		gui.Brightness = 1
		gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		gui.PixelsPerStud = 50
		gui.Parent = screen
		local lbl = Instance.new("TextLabel")
		lbl.Name = "Hint"
		lbl.BackgroundTransparency = 1
		lbl.Size = UDim2.new(0.92, 0, 0.56, 0)
		lbl.Position = UDim2.new(0.04, 0, 0.04, 0)
		lbl.Font = Enum.Font.GothamBlack
		lbl.TextScaled = true
		lbl.TextWrapped = true
		lbl.TextColor3 = Color3.fromRGB(28, 24, 22)
		lbl.Text = "DON'T TOUCH THE COOKIES OR YOU'RE DEAD"
		lbl.Parent = gui
		-- small flat cookie with chocolate-chip dots, below the text
		local cookieZ = -(0.03 + 0.02)
		piece("CookieHintCookie", Vector3.new(0.06, 1.3, 1.3), CFrame.new(0, -1.45, cookieZ) * CFrame.Angles(0, math.rad(90), 0), Color3.fromRGB(198, 142, 78), Enum.PartType.Cylinder)
		for i, o in ipairs({ { -0.3, 0.25 }, { 0.25, 0.32 }, { 0.05, -0.05 }, { -0.28, -0.3 }, { 0.32, -0.22 } }) do
			piece("CookieHintChip" .. i, Vector3.new(0.03, 0.2, 0.2), CFrame.new(o[1], -1.45 + o[2], cookieZ - 0.04) * CFrame.Angles(0, math.rad(90), 0), Color3.fromRGB(62, 38, 24), Enum.PartType.Cylinder)
		end
		m.Parent = folder
		local sp = screen.Position
		print(string.format("COOKIEHINT|placed|pos=%.2f,%.2f,%.2f|wall=front (-Z) wall of floor-2 classroom, on RAC_Tour.signin_tv3|size=%.2f,%.2f,%.2f|facing=%.2f,%.2f,%.2f|text=%s",
			sp.X, sp.Y, sp.Z, screen.Size.X, screen.Size.Y, screen.Size.Z, look.X, look.Y, look.Z, lbl.Text))
	end)
	if not ok then
		warn("COOKIEHINT|failed|" .. tostring(err))
	end
end)
