-- Script (RunContext = Server): ReplicatedStorage/JayModules/RacNE2StaticExport  (added by Grok Bot, Dec 17 2026)
-- One-shot exporter. When there are no static NE2 files yet (no Workspace.RacNE2), it waits until the NE2 builders
-- have finished (RacNorthEast2, RacNE2Dread, RacNorthEast2Jay, RacNE2Openings), then prints every built instance of
-- Workspace.RAC_Tour.NorthEast2 as "NE2X|" lines (exact CFrame, Size, Color, Material, GUI text, prompts, sounds,
-- attributes). Grok Bot reads those lines from the Studio log and writes jay-rojo/src/Workspace/RacNE2/*.rbxmx.
-- Pieces made by cutting/splitting walls are left out; the uncut originals are exported instead, because the cuts
-- are redone at runtime. Set workspace attribute RacNE2Export = true (before Play) to export again on purpose.
-- Changes nothing in the game. No lights, no GUI.

local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")
if not RunService:IsServer() then return end

local Static = require(script.Parent:WaitForChild("RacNE2Static"))
if workspace:GetAttribute("RacNE2Export") ~= true then -- perf: don't dump NE2X on every load
	print("NE2|STATIC export skipped (set workspace attribute RacNE2Export = true to export)")
	return
end

local t0 = os.clock()
local function waitFor(fn, timeout)
	while not fn() and os.clock() - t0 < timeout do task.wait(0.5) end
	return fn()
end
local tour = workspace:WaitForChild("RAC_Tour", 180)
if not tour then print("NE2X|ABORT no RAC_Tour") return end
waitFor(function() return workspace:GetAttribute("RacNE2Ready") == true end, 240)
local okD = waitFor(function() return workspace:GetAttribute("RacNE2Bound_D") ~= nil end, 270)
local okJ = waitFor(function() return workspace:GetAttribute("RacNE2Bound_J") ~= nil end, 300)
task.wait(8) -- RacNE2Openings finishes a few seconds after NE2Ready
local root = tour:FindFirstChild("NorthEast2")
if not root then print("NE2X|ABORT no RAC_Tour.NorthEast2") return end

---------------------------------------------------------------- encoding
local function esc(s)
	return (string.gsub(tostring(s), "[%%|;=,\r\n]", function(c) return string.format("%%%02X", string.byte(c)) end))
end
local function num(x)
	if x ~= x then return "0" end
	local s = string.format("%.6f", x)
	s = string.gsub(s, "0+$", "")
	s = string.gsub(s, "%.$", "")
	if s == "-0" then s = "0" end
	return s
end
local function enc(v)
	local t = typeof(v)
	if t == "number" then return "n", num(v) end
	if t == "boolean" then return "b", v and "1" or "0" end
	if t == "string" then return "s", esc(v) end
	if t == "Vector3" then return "v3", num(v.X) .. "," .. num(v.Y) .. "," .. num(v.Z) end
	if t == "Vector2" then return "v2", num(v.X) .. "," .. num(v.Y) end
	if t == "CFrame" then
		local c = { v:GetComponents() }
		for i = 1, 12 do c[i] = num(c[i]) end
		return "cf", table.concat(c, ",")
	end
	if t == "Color3" then return "c3", num(v.R) .. "," .. num(v.G) .. "," .. num(v.B) end
	if t == "UDim2" then return "u2", num(v.X.Scale) .. "," .. num(v.X.Offset) .. "," .. num(v.Y.Scale) .. "," .. num(v.Y.Offset) end
	if t == "UDim" then return "u1", num(v.Scale) .. "," .. num(v.Offset) end
	if t == "EnumItem" then return "e", esc(tostring(v.EnumType)) .. "," .. esc(v.Name) .. "," .. tostring(v.Value) end
	if t == "Font" then return "f", esc(v.Family) .. "," .. tostring(v.Weight.Value) .. "," .. esc(v.Style.Name) end
	if t == "BrickColor" then return "bc", tostring(v.Number) end
	if t == "NumberRange" then return "nr", num(v.Min) .. "," .. num(v.Max) end
	if t == "Instance" then
		local k = v:GetAttribute(Static.KEY)
		return "r", k and esc(k) or ""
	end
	if v == nil then return "r", "" end
	return nil
end

---------------------------------------------------------------- what to export
local store = ServerStorage:FindFirstChild("RacNE2Displaced")
local rootPath = root:GetFullName()
local derivedPaths, firstPiece = {}, {}
for _, d in ipairs(root:GetDescendants()) do
	for _, a in ipairs(Static.DERIVED) do
		local v = d:GetAttribute(a)
		if type(v) == "string" then
			derivedPaths[v] = true
			if a ~= "RacNE2CollisionFor" and not firstPiece[v] then firstPiece[v] = d end
		end
	end
end
if store then
	for _, d in ipairs(store:GetDescendants()) do
		for _, a in ipairs(Static.DERIVED) do
			local v = d:GetAttribute(a)
			if type(v) == "string" then derivedPaths[v] = true end
		end
	end
end
local function resolve(path) -- "Workspace.RAC_Tour.NorthEast2.JayOffice" -> instance (names without dots only)
	if string.sub(path, 1, #rootPath) ~= rootPath then return nil end
	local inst = root
	local rest = string.sub(path, #rootPath + 2)
	if rest == "" then return inst end
	for seg in string.gmatch(rest, "[^%.]+") do
		inst = inst:FindFirstChild(seg)
		if not inst then return nil end
	end
	return inst
end

local records, skippedUnkeyed, skippedDerived, originals = {}, 0, 0, 0
local function exportTree(inst, parentKey, override)
	if Static.isDerived(inst) then skippedDerived += 1 return end
	local key = inst:GetAttribute(Static.KEY)
	if not key then skippedUnkeyed += 1 return end -- made outside a builder's main thread; rebuilt every run anyway
	local props = {}
	for _, p in ipairs(Static.propsFor(inst)) do
		local ok, v = pcall(function() return inst[p] end)
		if ok then
			if override and override[p] ~= nil then v = override[p] end
			local t, s = enc(v)
			if t then table.insert(props, p .. "=" .. t .. ":" .. s) end
		end
	end
	local attrs = {}
	for k, v in pairs(inst:GetAttributes()) do
		local t, s = enc(v)
		if t then table.insert(attrs, esc(k) .. "=" .. t .. ":" .. s) end
	end
	table.sort(attrs)
	table.insert(records, table.concat({ esc(key), esc(parentKey or ""), inst.ClassName, esc(inst.Name), table.concat(props, ";"), table.concat(attrs, ";") }, "|"))
	for _, c in ipairs(inst:GetChildren()) do exportTree(c, key, nil) end
end

-- parts whose collision moved to a cut copy: export them collidable again (the copy is rebuilt at runtime)
local function overrideFor(inst)
	if inst:IsA("BasePart") and inst:GetAttribute("RacNE2CollisionMovedTo") ~= nil then return { CanCollide = true, CanQuery = true } end
	return nil
end
-- walk the room; children are exported inside exportTree, so overrides are applied per child here
local function walkRoom(inst, parentKey)
	if Static.isDerived(inst) then skippedDerived += 1 return end
	local key = inst:GetAttribute(Static.KEY)
	if not key then skippedUnkeyed += 1 return end
	local ov = overrideFor(inst)
	local props = {}
	for _, p in ipairs(Static.propsFor(inst)) do
		local ok, v = pcall(function() return inst[p] end)
		if ok then
			if ov and ov[p] ~= nil then v = ov[p] end
			local t, s = enc(v)
			if t then table.insert(props, p .. "=" .. t .. ":" .. s) end
		end
	end
	local attrs = {}
	for k, v in pairs(inst:GetAttributes()) do
		if k ~= "RacNE2CollisionMovedTo" then
			local t, s = enc(v)
			if t then table.insert(attrs, esc(k) .. "=" .. t .. ":" .. s) end
		end
	end
	table.sort(attrs)
	table.insert(records, table.concat({ esc(key), esc(parentKey or ""), inst.ClassName, esc(inst.Name), table.concat(props, ";"), table.concat(attrs, ";") }, "|"))
	for _, c in ipairs(inst:GetChildren()) do walkRoom(c, key) end
end
walkRoom(root, "")

-- uncut originals of walls/parts that were split or carved at runtime (they sit in ServerStorage.RacNE2Displaced)
if store then
	for _, d in ipairs(store:GetChildren()) do
		local key = d:GetAttribute(Static.KEY)
		local p = key and string.match(key, "^([MDJ]):")
		if p and not Static.isDerived(d) then
			local from = d:GetAttribute("RacNE2From") or d:GetAttribute("RacNE2JFrom")
			local path = nil
			if type(from) == "string" and derivedPaths[from] then
				path = from
			else
				for dp in pairs(derivedPaths) do
					if string.match(dp, "[^%.]+$") == d.Name and resolve(string.match(dp, "^(.*)%.[^%.]+$") or "") then path = dp break end
				end
			end
			local parent = path and resolve(string.match(path, "^(.*)%.[^%.]+$") or "")
			local pk = parent and parent:GetAttribute(Static.KEY)
			if pk then
				local piece = firstPiece[path]
				local ov = nil
				if d:IsA("BasePart") and piece and piece:IsA("BasePart") then ov = { CanCollide = piece.CanCollide } end
				exportTree(d, pk, ov)
				originals += 1
			end
		end
	end
end

---------------------------------------------------------------- print
local run = string.format("%x", math.floor(os.time() % 0xFFFFFF))
local total = 0
for _, r in ipairs(records) do total += #r end
print(("NE2X|%s|HDR|records=%d|chars=%d|root=%s|originals=%d|skippedUnkeyed=%d|skippedDerived=%d|dread=%s|jay=%s|v=1")
	:format(run, #records, total, rootPath, originals, skippedUnkeyed, skippedDerived, tostring(okD ~= nil), tostring(okJ ~= nil)))
local CH = 600
local lines = 0
for i, r in ipairs(records) do
	local n = math.max(1, math.ceil(#r / CH))
	for c = 1, n do
		print(("NE2X|%s|%d|%d/%d|%s"):format(run, i, c, n, string.sub(r, (c - 1) * CH + 1, c * CH)))
		lines += 1
		if lines % 40 == 0 then task.wait() end
	end
end
print(("NE2X|%s|END|records=%d|chars=%d|lines=%d"):format(run, #records, total, lines))
print(("NE2|STATIC export done: %d instance(s) printed as NE2X lines (run %s); tell Grok Bot to build the files"):format(#records, run))
