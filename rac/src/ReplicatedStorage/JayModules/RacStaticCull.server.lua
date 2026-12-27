-- RacStaticCull: runtime cull of redundant static RAC_Tour geometry (approved by RAC builder).
-- At server start, moves listed invisible, non-colliding parts out of Workspace.RAC_Tour into
-- ServerStorage.RacStaticCulled. Nothing is destroyed, so every part can be moved back.
-- List source: /workspace/rac/qa/parts-census-static (category 5 candidates), Dec 21 2026.
--   * 33 parts of _Collision_Disabled_LockerV2 / _Collision_Disabled_LynnClosets outside the locker entrance zone
--   * 68 hidden MeshParts whose names and parent paths are referenced nowhere in jay-rojo src
-- Not listed: the entrance-zone parts, the 7 enclosed parts, collision, nav, lights, EXIT signs.
-- Log tag: RACCULL|static ...

local RunService = game:GetService("RunService")
if not RunService:IsServer() then
	return
end

local ServerStorage = game:GetService("ServerStorage")

local POS_TOLERANCE = 0.05
local TOUR_TIMEOUT = 30
local ZONE = { x0 = -12.85, x1 = -6.57, z0 = 28, z1 = 33 }
local PROTECTED_FOLDERS = { _Collision = true, _Lights = true, _NavLinks = true }

-- { parent name under RAC_Tour, part name, x, y, z, group }
local CULL = {
	{ "_Collision_Disabled_LockerV2", "c", -8.786850, 4.444361, 10.535553, "disabled" },
	{ "_Collision_Disabled_LockerV2", "c", -14.926720, 4.444361, 28.549179, "disabled" },
	{ "_Collision_Disabled_LockerV2", "c", -4.679543, 7.061640, 31.293732, "disabled" },
	{ "_Collision_Disabled_LockerV2", "c", -6.883179, 4.444361, 17.275711, "disabled" },
	{ "_Collision_Disabled_LockerV2", "c", -10.670250, 4.444361, 10.535553, "disabled" },
	{ "_Collision_Disabled_LockerV2", "c", -14.926125, 2.699671, 32.538567, "disabled" },
	{ "_Collision_Disabled_LockerV2", "c", -4.678276, 2.698231, 32.414612, "disabled" },
	{ "_Collision_Disabled_LockerV2", "c", -9.723579, 5.372231, 23.037354, "disabled" },
	{ "_Collision_Disabled_LockerV2", "c", -14.926292, 7.061390, 31.416550, "disabled" },
	{ "_Collision_Disabled_LockerV2", "c", -20.026039, 4.444361, 28.701233, "disabled" },
	{ "_Collision_Disabled_LockerV2", "c", -20.895760, 4.444361, 16.166931, "disabled" },
	{ "_Collision_Disabled_LockerV2", "c", -3.897583, 2.648041, 32.398361, "disabled" },
	{ "_Collision_Disabled_LockerV2", "c", -20.895760, 4.444361, 31.037796, "disabled" },
	{ "_Collision_Disabled_LockerV2", "c", -14.691902, 2.692961, 31.979218, "disabled" },
	{ "_Collision_Disabled_LockerV2", "c", -13.410789, 4.444361, 17.275711, "disabled" },
	{ "_Collision_Disabled_LockerV2", "c", -4.728233, 2.648041, 31.784027, "disabled" },
	{ "_Collision_Disabled_LockerV2", "c", -15.692131, 2.651289, 32.342567, "disabled" },
	{ "_Collision_Disabled_LockerV2", "c", 0.007408, 4.444361, 16.041962, "disabled" },
	{ "_Collision_Disabled_LockerV2", "c", -0.620911, 4.444361, 28.677338, "disabled" },
	{ "_Collision_Disabled_LockerV2", "c", -7.259773, 4.444361, 17.768723, "disabled" },
	{ "_Collision_Disabled_LockerV2", "c", -4.728203, 2.689699, 29.634567, "disabled" },
	{ "_Collision_Disabled_LockerV2", "c", 0.007408, 4.444361, 30.912827, "disabled" },
	{ "_Collision_Disabled_LockerV2", "c", -13.034203, 4.444361, 17.768707, "disabled" },
	{ "_Collision_Disabled_LockerV2", "c", -4.682770, 4.445101, 28.423431, "disabled" },
	{ "_Collision_Disabled_LockerV2", "c", -14.691872, 2.651289, 29.829758, "disabled" },
	{ "bench5#2098", "bench__s0__c0", -0.954987, 0.622812, 8.134598, "hidden" },
	{ "bench6#2099", "bench__s0__c0", -0.954987, 0.622812, 14.116989, "hidden" },
	{ "bench7#2100", "bench__s0__c0", -20.060364, 0.622812, 8.134583, "hidden" },
	{ "bench8#2101", "bench__s0__c0", -20.060364, 0.622812, 14.116989, "hidden" },
	{ "mirror_plane_material12#2515", "Plane__s0__c0", -9.487419, 5.372232, 23.037354, "hidden" },
	{ "mirror_plane_material13#2516", "Plane__s0__c0", -9.959648, 5.372232, 23.037354, "hidden" },
	{ "sink31#2900", "sink__s0__c0", -8.848267, 2.324093, 26.896988, "hidden" },
	{ "sink31#2900", "sink__s1__c0", -9.233437, 2.162416, 26.896973, "hidden" },
	{ "sink31#2900", "sink__s2__c0", -9.136116, 1.886438, 26.896973, "hidden" },
	{ "sink32#2901", "sink__s0__c0", -8.848289, 2.324093, 25.639145, "hidden" },
	{ "sink32#2901", "sink__s1__c0", -9.233459, 2.162416, 25.639145, "hidden" },
	{ "sink32#2901", "sink__s2__c0", -9.136131, 1.886438, 25.639145, "hidden" },
	{ "sink33#2902", "sink__s0__c0", -8.848267, 2.324093, 24.385605, "hidden" },
	{ "sink33#2902", "sink__s1__c0", -9.233437, 2.162416, 24.385590, "hidden" },
	{ "sink33#2902", "sink__s2__c0", -9.136116, 1.886438, 24.385590, "hidden" },
	{ "sink34#2903", "sink__s0__c0", -8.848251, 2.324093, 23.127747, "hidden" },
	{ "sink34#2903", "sink__s1__c0", -9.233421, 2.162416, 23.127747, "hidden" },
	{ "sink34#2903", "sink__s2__c0", -9.136101, 1.886438, 23.127747, "hidden" },
	{ "sink35#2904", "sink__s0__c0", -8.848274, 2.324093, 21.872787, "hidden" },
	{ "sink35#2904", "sink__s1__c0", -9.233444, 2.162416, 21.872787, "hidden" },
	{ "sink35#2904", "sink__s2__c0", -9.136116, 1.886438, 21.872787, "hidden" },
	{ "sink36#2905", "sink__s0__c0", -8.848282, 2.324097, 20.621902, "hidden" },
	{ "sink36#2905", "sink__s1__c0", -9.233452, 2.162418, 20.621902, "hidden" },
	{ "sink36#2905", "sink__s2__c0", -9.136131, 1.886442, 20.621902, "hidden" },
	{ "sink37#2906", "sink__s0__c0", -8.848305, 2.324097, 19.364075, "hidden" },
	{ "sink37#2906", "sink__s1__c0", -9.233475, 2.162418, 19.364075, "hidden" },
	{ "sink37#2906", "sink__s2__c0", -9.136147, 1.886442, 19.364075, "hidden" },
	{ "sink38#2907", "sink__s0__c0", -10.575134, 2.324093, 19.361176, "hidden" },
	{ "sink38#2907", "sink__s1__c0", -10.189964, 2.162416, 19.361176, "hidden" },
	{ "sink38#2907", "sink__s2__c0", -10.287285, 1.886438, 19.361176, "hidden" },
	{ "sink39#2908", "sink__s0__c0", -10.575119, 2.324093, 20.619003, "hidden" },
	{ "sink39#2908", "sink__s1__c0", -10.189949, 2.162416, 20.619019, "hidden" },
	{ "sink39#2908", "sink__s2__c0", -10.287270, 1.886438, 20.619019, "hidden" },
	{ "sink40#2910", "sink__s0__c0", -10.575142, 2.324093, 21.872559, "hidden" },
	{ "sink40#2910", "sink__s1__c0", -10.189964, 2.162416, 21.872559, "hidden" },
	{ "sink40#2910", "sink__s2__c0", -10.287300, 1.886438, 21.872559, "hidden" },
	{ "sink41#2911", "sink__s0__c0", -10.575165, 2.324093, 23.130402, "hidden" },
	{ "sink41#2911", "sink__s1__c0", -10.189995, 2.162416, 23.130402, "hidden" },
	{ "sink41#2911", "sink__s2__c0", -10.287315, 1.886438, 23.130402, "hidden" },
	{ "sink42#2912", "sink__s0__c0", -10.575150, 2.324093, 24.385361, "hidden" },
	{ "sink42#2912", "sink__s1__c0", -10.189980, 2.162416, 24.385361, "hidden" },
	{ "sink42#2912", "sink__s2__c0", -10.287300, 1.886438, 24.385361, "hidden" },
	{ "sink43#2913", "sink__s0__c0", -10.575142, 2.324097, 25.636246, "hidden" },
	{ "sink43#2913", "sink__s1__c0", -10.189972, 2.162418, 25.636246, "hidden" },
	{ "sink43#2913", "sink__s2__c0", -10.287300, 1.886442, 25.636246, "hidden" },
	{ "sink44#2914", "sink__s0__c0", -10.575127, 2.324097, 26.894089, "hidden" },
	{ "sink44#2914", "sink__s1__c0", -10.189957, 2.162418, 26.894089, "hidden" },
	{ "sink44#2914", "sink__s2__c0", -10.287285, 1.886442, 26.894089, "hidden" },
	{ "tall_locker43#3060", "tall_locker__s0__c0", -6.645905, 3.058289, 16.524353, "hidden" },
	{ "tall_locker46_118#3063", "tall_locker__s0__c0", -6.645905, 3.058289, 15.023254, "hidden" },
	{ "tall_locker47_121#3064", "tall_locker__s0__c0", -6.683479, 3.058289, 13.519287, "hidden" },
	{ "tall_locker48_122#3065", "tall_locker__s0__c0", -6.683479, 3.058289, 12.018173, "hidden" },
	{ "tall_locker49_127#3066", "tall_locker__s0__c0", -6.683487, 3.058289, 10.531693, "hidden" },
	{ "tall_locker50#3068", "tall_locker__s0__c0", -6.683487, 3.058289, 9.030594, "hidden" },
	{ "tall_locker51#3069", "tall_locker__s0__c0", -6.683479, 3.058289, 7.526627, "hidden" },
	{ "tall_locker56#3074", "tall_locker__s0__c0", -13.842781, 3.058289, 7.574265, "hidden" },
	{ "tall_locker57#3075", "tall_locker__s0__c0", -13.847176, 3.058289, 9.075378, "hidden" },
	{ "tall_locker58#3076", "tall_locker__s0__c0", -13.847176, 3.058289, 10.561859, "hidden" },
	{ "tall_locker59#3077", "tall_locker__s0__c0", -13.847183, 3.058289, 12.062973, "hidden" },
	{ "tall_locker60#3079", "tall_locker__s0__c0", -13.847191, 3.058289, 13.566940, "hidden" },
	{ "tall_locker61#3080", "tall_locker__s0__c0", -13.881393, 3.058289, 15.068054, "hidden" },
	{ "tall_locker62#3081", "tall_locker__s0__c0", -13.881401, 3.058289, 16.516922, "hidden" },
	{ "trash18#3158", "trash__s0__c0", -8.907143, 1.215744, 18.353012, "hidden" },
	{ "trash19#3159", "trash__s0__c0", -10.648094, 1.215744, 18.353012, "hidden" },
	{ "tall_locker52#3070", "tall_locker__s0__c0", -6.683479, 3.058289, 6.025513, "hidden" },
	{ "tall_locker53#3071", "tall_locker__s0__c0", -6.683479, 3.058289, 4.576630, "hidden" },
	{ "tall_locker54#3072", "tall_locker__s0__c0", -13.842766, 3.058289, 4.569199, "hidden" },
	{ "tall_locker55#3073", "tall_locker__s0__c0", -13.842773, 3.058289, 6.070312, "hidden" },
	{ "_Collision_Disabled_LynnClosets", "c", 115.259888, 2.571739, -61.921188, "disabled" },
	{ "_Collision_Disabled_LynnClosets", "c", 115.279106, 2.571739, -70.164551, "disabled" },
	{ "_Collision_Disabled_LynnClosets", "c", 115.276779, 1.102171, -69.165359, "disabled" },
	{ "_Collision_Disabled_LynnClosets", "c", 115.316109, 4.270720, -63.352112, "disabled" },
	{ "_Collision_Disabled_LynnClosets", "c", 115.245041, 2.571739, -55.551331, "disabled" },
	{ "_Collision_Disabled_LynnClosets", "c", 115.276199, 3.306520, -68.915573, "disabled" },
	{ "_Collision_Disabled_LynnClosets", "c", 115.276779, 4.776079, -69.165359, "disabled" },
	{ "_Collision_Disabled_LynnClosets", "c", 115.226227, 2.613400, -63.539886, "disabled" },
}

local function fmtEntry(e)
	return string.format("%s/%s @ %.2f,%.2f,%.2f", e[1], e[2], e[3], e[4], e[5])
end

local function inZone(p)
	return p.X >= ZONE.x0 and p.X <= ZONE.x1 and p.Z >= ZONE.z0 and p.Z <= ZONE.z1
end

-- Walks the exact path RAC_Tour/<parent>/<part>. Where a name repeats among siblings,
-- the child whose position is within POS_TOLERANCE of the listed position is taken.
local function resolve(tour, e)
	local target = Vector3.new(e[3], e[4], e[5])
	local node = tour
	local names = { e[1], e[2] }
	for depth, name in ipairs(names) do
		local matches = {}
		for _, ch in ipairs(node:GetChildren()) do
			if ch.Name == name then
				table.insert(matches, ch)
			end
		end
		if #matches == 0 then
			return nil, "not found"
		end
		if #matches == 1 then
			node = matches[1]
		else
			if depth < #names then
				return nil, "ambiguous parent"
			end
			local best, bestD, ties = nil, math.huge, 0
			for _, m in ipairs(matches) do
				if m:IsA("BasePart") then
					local d = (m.Position - target).Magnitude
					if d <= POS_TOLERANCE then
						ties += 1
						if d < bestD then
							best, bestD = m, d
						end
					end
				end
			end
			if not best then
				return nil, "position mismatch"
			end
			if ties > 1 then
				return nil, "ambiguous position"
			end
			node = best
		end
	end
	if not node:IsA("BasePart") then
		return nil, "not a part"
	end
	local dist = (node.Position - target).Magnitude
	if dist > POS_TOLERANCE then
		return nil, string.format("position mismatch (%.3f)", dist)
	end
	return node, nil
end

local function guardReason(part)
	if part.CanCollide then
		return "collidable"
	end
	if part.Transparency < 0.99 then
		return "visible"
	end
	if inZone(part.Position) then
		return "in locker entrance zone"
	end
	local a = part.Parent
	while a and a ~= workspace do
		if PROTECTED_FOLDERS[a.Name] then
			return "protected folder " .. a.Name
		end
		a = a.Parent
	end
	return nil
end

local tour = workspace:FindFirstChild("RAC_Tour")
if not tour then
	tour = workspace:WaitForChild("RAC_Tour", TOUR_TIMEOUT)
end

if not tour then
	warn(string.format("RACCULL|static removed=%d|skipped=%d", 0, #CULL))
	warn("RACCULL|static skipped: Workspace.RAC_Tour not found within " .. TOUR_TIMEOUT .. "s")
	return
end

local bin = ServerStorage:FindFirstChild("RacStaticCulled")
if not bin then
	bin = Instance.new("Folder")
	bin.Name = "RacStaticCulled"
	bin.Parent = ServerStorage
end

local removed, skipped = 0, 0
local byGroup = { disabled = 0, hidden = 0 }
local skippedList = {}
local moved = {}

for _, e in ipairs(CULL) do
	local part, why = resolve(tour, e)
	if part and moved[part] then
		part, why = nil, "already moved by an earlier entry"
	end
	if part then
		why = guardReason(part)
		if why then
			part = nil
		end
	end
	if part then
		local ok, err = pcall(function()
			part.Parent = bin
		end)
		if ok and part.Parent == bin then
			moved[part] = true
			removed += 1
			byGroup[e[6]] = (byGroup[e[6]] or 0) + 1
		else
			skipped += 1
			table.insert(skippedList, fmtEntry(e) .. " (reparent failed: " .. tostring(err) .. ")")
		end
	else
		skipped += 1
		table.insert(skippedList, fmtEntry(e) .. " (" .. tostring(why) .. ")")
	end
end

print(string.format("RACCULL|static removed=%d|skipped=%d", removed, skipped))
print(string.format("RACCULL|static detail|disabled=%d|hidden=%d|held in ServerStorage.RacStaticCulled", byGroup.disabled, byGroup.hidden))
if skipped > 0 then
	local shown = {}
	for i = 1, math.min(#skippedList, 12) do
		table.insert(shown, skippedList[i])
	end
	local more = #skippedList - #shown
	warn("RACCULL|static skipped: " .. table.concat(shown, "; ") .. (more > 0 and (" (+" .. more .. " more)") or ""))
end
