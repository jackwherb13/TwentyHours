-- ModuleScript: ReplicatedStorage/JayModules/RacNE2Static  (added by Grok Bot, Dec 17 2026)
-- Lets the NE2 office (Room NorthEast 2 + Jay's office + clue + dread props) live as real files under
-- Workspace.RacNE2 (Rojo: jay-rojo/src/Workspace/RacNE2/*.rbxmx) so Gabe can see and move it in Edit mode.
--
-- How it works
--  * The NE2 builder scripts still build everything at runtime (measurements, cuts, prompts, sounds), but every
--    instance they create on their main thread gets a stable attribute NE2Key ("M:office:12", "D:start:40", ...).
--  * When Workspace.RacNE2 exists (attribute RacNE2Static = true), the server parks it in
--    ServerStorage.RacNE2StaticSource the moment this module is first required (before anything measures), so
--    nothing is duplicated and no raycast hits the edit-mode copy.
--  * bind(prefix) runs at the end of each builder's build: for every runtime instance with the same NE2Key as an
--    instance in the static files, the static file's properties (CFrame, Size, Color, Material, text, prompt
--    settings, sound settings, ...) are copied onto the runtime instance. The runtime instance keeps its scripts'
--    behaviour (prompts, tweens, sounds), so Gabe's edits in Studio are what players see.
--    Deleted in the files -> the runtime twin is moved to ServerStorage.RacNE2Displaced (never destroyed).
--    Added in the files (no NE2Key) -> cloned into the runtime room.
--  * Without Workspace.RacNE2, RacNE2StaticExport prints the built room to the output as NE2X| lines; Grok Bot
--    turns those into the .rbxmx files.
-- Logs: "NE2|STATIC bound <prefix> ..." per builder, "NE2|STATIC parked ..." once.
-- Rules kept: creates no lights, no Neon, no GUI; no name contains "door".

local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

local S = {}
S.STATIC_NAME = "RacNE2"
S.SOURCE_NAME = "RacNE2StaticSource"
S.KEY = "NE2Key"
-- instances made at runtime by cutting/splitting other parts; never part of the static files
-- NE2 debug log flag (Dec 21 2026): chatty NE2 debug prints are off by default. Turn them back on with
-- workspace attribute NE2Debug = true (Studio: Workspace > Attributes), or set S.DEBUG = true here.
S.DEBUG = false
function S.dbg(...)
	if S.DEBUG or workspace:GetAttribute("NE2Debug") == true then print(...) end
end
S.DERIVED = { "RacNE2SplitFrom", "RacNE2CutFrom", "RacNE2CollisionFor", "RacNE2JSplitFrom", "RacNE2JCutFrom" }

-- properties copied from the static files onto the runtime instances (and exported), per class (IsA)
S.PROPS = {
	{ "BasePart", { "CFrame", "Size", "Color", "Material", "Transparency", "Reflectance", "CanCollide", "CanTouch", "CanQuery",
		"Anchored", "CastShadow", "Massless", "CollisionGroup", "TopSurface", "BottomSurface" } },
	{ "Part", { "Shape" } },
	{ "SurfaceGui", { "Face", "SizingMode", "PixelsPerStud", "CanvasSize", "LightInfluence", "Brightness", "AlwaysOnTop",
		"ZOffset", "ClipsDescendants", "Enabled" } },
	{ "GuiObject", { "BackgroundColor3", "BackgroundTransparency", "BorderSizePixel", "BorderColor3", "Position", "Size",
		"Rotation", "AnchorPoint", "ZIndex", "Visible", "ClipsDescendants" } },
	{ "TextLabel", { "Text", "TextColor3", "FontFace", "TextScaled", "TextWrapped", "TextTransparency", "TextSize",
		"TextXAlignment", "TextYAlignment", "TextStrokeColor3", "TextStrokeTransparency", "RichText", "LineHeight" } },
	{ "UICorner", { "CornerRadius" } },
	{ "ProximityPrompt", { "ActionText", "ObjectText", "HoldDuration", "MaxActivationDistance", "RequiresLineOfSight",
		"KeyboardKeyCode", "Style", "UIOffset", "ClickablePrompt", "Exclusivity" } },
	{ "PathfindingModifier", { "Label", "PassThrough" } },
	{ "Sound", { "SoundId", "Volume", "Looped", "PlaybackSpeed", "RollOffMaxDistance", "RollOffMinDistance", "RollOffMode" } },
	{ "Attachment", { "CFrame" } },
	{ "WeldConstraint", { "Part0", "Part1", "Enabled" } },
	{ "Model", { "PrimaryPart" } },
	{ "ObjectValue", { "Value" } },
	{ "NumberValue", { "Value" } },
	{ "StringValue", { "Value" } },
	{ "BoolValue", { "Value" } },
}
-- copied only when Gabe changed them; references are matched through NE2Key
local REF_PROPS = { Part0 = true, Part1 = true, PrimaryPart = true }

function S.propsFor(inst)
	local out = {}
	for _, e in ipairs(S.PROPS) do
		if inst:IsA(e[1]) then for _, p in ipairs(e[2]) do table.insert(out, p) end end
	end
	return out
end

function S.isDerived(inst)
	for _, a in ipairs(S.DERIVED) do
		if inst:GetAttribute(a) ~= nil then return true end
	end
	return false
end

---------------------------------------------------------------- park the edit-mode copy (server, first require)
local source = nil
if RunService:IsServer() then
	source = ServerStorage:FindFirstChild(S.SOURCE_NAME)
	if not source then
		local st = workspace:FindFirstChild(S.STATIC_NAME)
		if st and st:GetAttribute("RacNE2Static") == true then
			st.Name = S.SOURCE_NAME
			st.Parent = ServerStorage
			source = st
			local n = 0
			for _, d in ipairs(st:GetDescendants()) do if d:IsA("BasePart") then n += 1 end end
			print(("NE2|STATIC parked Workspace.%s (%d part(s)) in ServerStorage.%s; builders will bind to it"):format(S.STATIC_NAME, n, S.SOURCE_NAME))
		end
	end
end
S.source = source

---------------------------------------------------------------- keyed Instance.new for the builder scripts
-- usage at the top of a builder:  local Instance = Static.keyed("M")
-- Only instances created on the script's main thread get a key (deferred/spawned work varies run to run).
function S.keyed(prefix)
	local mainThread = coroutine.running()
	local section = "start"
	local counters = {}
	local shim = {}
	function shim.new(className, parent)
		local inst = Instance.new(className)
		if coroutine.running() == mainThread then
			local n = (counters[section] or 0) + 1
			counters[section] = n
			inst:SetAttribute(S.KEY, prefix .. ":" .. section .. ":" .. n)
		end
		if parent then inst.Parent = parent end
		return inst
	end
	-- a new numbering block, so an extra/missing instance earlier never shifts the keys after this point
	function shim.section(name) section = name end
	shim.fromExisting = Instance.fromExisting
	return shim
end

---------------------------------------------------------------- binding
local function prefixOf(k) return type(k) == "string" and string.match(k, "^([^:]+):") or nil end
local function sectionOf(k)
	local p, s, n = string.match(k, "^([^:]+):(.-):(%d+)$")
	if not p then return nil end
	return p .. ":" .. s, tonumber(n)
end

local function same(a, b)
	local ta, tb = typeof(a), typeof(b)
	if ta ~= tb then return false end
	if ta == "number" then return math.abs(a - b) < 1e-4 end
	if ta == "Vector3" then return (a - b).Magnitude < 1e-4 end
	if ta == "CFrame" then
		local ca, cb = { a:GetComponents() }, { b:GetComponents() }
		for i = 1, 12 do if math.abs(ca[i] - cb[i]) > 1e-4 then return false end end
		return true
	end
	if ta == "Color3" then
		return math.abs(a.R - b.R) < 0.003 and math.abs(a.G - b.G) < 0.003 and math.abs(a.B - b.B) < 0.003
	end
	if ta == "Vector2" then return (a - b).Magnitude < 1e-4 end
	if ta == "UDim2" then
		return math.abs(a.X.Scale - b.X.Scale) < 1e-4 and math.abs(a.Y.Scale - b.Y.Scale) < 1e-4
			and math.abs(a.X.Offset - b.X.Offset) < 0.01 and math.abs(a.Y.Offset - b.Y.Offset) < 0.01
	end
	return a == b
end

local function collect(root, prefix, map, dups)
	local function walk(i)
		if S.isDerived(i) then return end
		local k = i:GetAttribute(S.KEY)
		if k ~= nil and (prefix == nil or prefixOf(k) == prefix) then
			if map[k] then dups.n += 1 else map[k] = i end
		end
		for _, c in ipairs(i:GetChildren()) do walk(c) end
	end
	walk(root)
end

local function nearestKey(inst, stop)
	local p = inst.Parent
	while p do
		local k = p:GetAttribute(S.KEY)
		if k ~= nil then return k end
		if p == stop then return nil end
		p = p.Parent
	end
	return nil
end

-- prefix: "M" (RacNorthEast2), "D" (RacNE2Dread), "J" (RacNorthEast2Jay); runtimeRoot: RAC_Tour.NorthEast2
local function bindImpl(prefix, runtimeRoot)
	local marker = "RacNE2Bound_" .. prefix
	if not (S.source and S.source.Parent and runtimeRoot) then
		workspace:SetAttribute(marker, "no static files")
		return nil
	end
	local store = ServerStorage:FindFirstChild("RacNE2Displaced")
	if not store then store = Instance.new("Folder"); store.Name = "RacNE2Displaced"; store.Parent = ServerStorage end

	local smap, rmap, sd, rd = {}, {}, { n = 0 }, { n = 0 }
	collect(S.source, prefix, smap, sd)
	collect(runtimeRoot, prefix, rmap, rd)
	for _, c in ipairs(store:GetChildren()) do collect(c, prefix, rmap, rd) end -- split/cut originals: matched, never re-added

	-- static key -> runtime instance, for reference properties (welds, PrimaryPart)
	local function runtimeFor(staticInst)
		local k = staticInst and staticInst:GetAttribute(S.KEY)
		return k and rmap[k] or nil
	end

	local sMax, secTotal, secBad = {}, {}, {}
	for k in pairs(smap) do
		local sec, n = sectionOf(k)
		if sec then sMax[sec] = math.max(sMax[sec] or 0, n or 0) end
	end

	local matched, changedProps, changedInst, mismatched = 0, 0, 0, 0
	local missing = {}
	for k, r in pairs(rmap) do
		local sec = sectionOf(k)
		if sec then secTotal[sec] = (secTotal[sec] or 0) + 1 end
		local s = smap[k]
		if s then
			if s.ClassName ~= r.ClassName or (s.Name ~= r.Name and s ~= S.source) then
				mismatched += 1
				if sec then secBad[sec] = (secBad[sec] or 0) + 1 end
			else
				matched += 1
				local collisionMoved = r:GetAttribute("RacNE2CollisionMovedTo") ~= nil
				local n = 0
				for _, p in ipairs(S.propsFor(r)) do
					if collisionMoved and (p == "CanCollide" or p == "CanQuery") then continue end
					local ok1, sv = pcall(function() return s[p] end)
					local ok2, rv = pcall(function() return r[p] end)
					if ok1 and ok2 then
						if REF_PROPS[p] or (p == "Value" and r:IsA("ObjectValue")) then
							local want = sv and runtimeFor(sv) or nil
							if sv ~= nil and want == nil then continue end -- target not in the room; leave it
							if want ~= rv then
								if pcall(function() r[p] = want end) then n += 1 end
							end
						elseif not same(sv, rv) then
							if pcall(function() r[p] = sv end) then n += 1 end
						end
					end
				end
				if n > 0 then changedInst += 1; changedProps += n end
			end
		elseif r:IsDescendantOf(runtimeRoot) then
			table.insert(missing, { k = k, r = r })
		end
	end

	-- removed in the files -> displace the runtime twin (only inside numbered blocks that clearly match)
	local displaced, kept = 0, 0
	for _, m in ipairs(missing) do
		local sec, n = sectionOf(m.k)
		local total, bad = secTotal[sec] or 0, secBad[sec] or 0
		local trusted = sec and sMax[sec] and n <= sMax[sec] and total > 0 and bad / total < 0.1
		if trusted and m.r.Parent and not m.r:IsDescendantOf(store) then
			local anc = m.r.Parent
			local ancestorGone = false
			while anc and anc ~= runtimeRoot do
				local ak = anc:GetAttribute(S.KEY)
				if ak and not smap[ak] and rmap[ak] then ancestorGone = true break end
				anc = anc.Parent
			end
			if not ancestorGone then
				m.r:SetAttribute("RacNE2StaticRemoved", m.r:GetFullName())
				m.r.Parent = store
				displaced += 1
			end
		else
			kept += 1
		end
	end

	-- added in the files -> clone into the runtime room under the matching parent
	local added = 0
	local function addWalk(sInst)
		for _, c in ipairs(sInst:GetChildren()) do
			local k = c:GetAttribute(S.KEY)
			local owner = k and prefixOf(k) or prefixOf(nearestKey(c, S.source))
			if owner == prefix and (k == nil or (rmap[k] == nil and not S.isDerived(c))) then
				local parentKey = nearestKey(c, S.source)
				local rParent = (parentKey and rmap[parentKey]) or runtimeRoot
				local ok = pcall(function()
					local cl = c:Clone()
					cl:SetAttribute("RacNE2StaticAdded", true)
					cl.Parent = rParent
				end)
				if ok then added += 1 end
			else
				addWalk(c)
			end
		end
	end
	addWalk(S.source)

	local drift = {}
	for sec, bad in pairs(secBad) do table.insert(drift, ("%s %d/%d"):format(sec, bad, secTotal[sec] or 0)) end
	local summary = ("matched %d, changed %d prop(s) on %d instance(s), removed-in-files displaced %d (kept %d unverified), added-from-files %d, name/class mismatch %d%s, static %d runtime %d, dup keys %d/%d")
		:format(matched, changedProps, changedInst, displaced, kept, added, mismatched,
			#drift > 0 and (" [" .. table.concat(drift, "; ") .. "]") or "", (function() local c = 0 for _ in pairs(smap) do c += 1 end return c end)(),
			(function() local c = 0 for _ in pairs(rmap) do c += 1 end return c end)(), sd.n, rd.n)
	print(("NE2|STATIC bound %s %s"):format(prefix, summary))
	workspace:SetAttribute(marker, summary)
	runtimeRoot:SetAttribute(marker, summary)
	return summary
end

-- never lets a static-file problem stop a builder: errors are logged and the room stays as built
function S.bind(prefix, runtimeRoot)
	local ok, res = pcall(bindImpl, prefix, runtimeRoot)
	if not ok then
		warn(("NE2|STATIC bind %s FAILED: %s (room left as the script built it)"):format(prefix, tostring(res)))
		workspace:SetAttribute("RacNE2Bound_" .. prefix, "error: " .. tostring(res))
		return nil
	end
	return res
end

return S
