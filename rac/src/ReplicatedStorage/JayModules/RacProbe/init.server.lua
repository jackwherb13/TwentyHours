-- RacProbe: temporary diagnostic (RB stray-object hunt). Read-only; prints RACPROBE| lines.
-- Off: each pass scanned the whole map for ~27 s and hitched the game. Gameplay does not use it.
if true then
	return
end
-- rb42: targeted scans instead of the capped generic dump (the old dump hit MAX_LINES=300 in the locker area).
-- Runs one pass 20 s after start and again at 60 s.
--   RACPROBE|DOORS|...  door-like Models/BaseParts within 8 studs (XZ) of (93.5, 34.5)
--   RACPROBE|BANNER|... "EVERY REP" text / SurfaceGuis / named Decals anywhere, Decals/Textures and
--                       BaseParts/Models within 10 studs (XZ) of (52, 51), CoachIsWatchingPoster flag
--   RACPROBE|BOX|...    opaque cube-ish BaseParts within 6 studs (XZ) of (-17, 12), plus the three MVB props
--   RACPROBE|DONE|pass=N|doors=N banner=N box=N
-- Creates nothing, changes nothing.
local CollectionService = game:GetService("CollectionService")
local Workspace = game:GetService("Workspace")

local DOORS_X, DOORS_Z, DOORS_R = 93.5, 34.5, 8
local BANNER_X, BANNER_Z, BANNER_R = 52, 51, 10
local BOX_X, BOX_Z, BOX_R = -17, 12, 6
local DOOR_WORDS = { "door", "leaf", "hinge", "gate", "jamb" }
local BOX_PROPS = { "MVB_BruteBin", "MVB_GreenBruteBin", "MVB_WoodStool" }
local POSTER_PATH = "Workspace.GameAdditions.CoachIsWatchingPoster"
local YIELD_EVERY = 200

local function v3(v: Vector3): string
	return string.format("(%.2f, %.2f, %.2f)", v.X, v.Y, v.Z)
end

local function horiz(p: Vector3, x: number, z: number): number
	local dx, dz = p.X - x, p.Z - z
	return math.sqrt(dx * dx + dz * dz)
end

local function rgb(c: Color3): string
	return string.format("(%d,%d,%d)", math.floor(c.R * 255 + 0.5), math.floor(c.G * 255 + 0.5), math.floor(c.B * 255 + 0.5))
end

-- Position, size, transparency, CanCollide for a BasePart or Model.
local function geom(obj: Instance): (Vector3?, Vector3?, string, string)
	if obj:IsA("BasePart") then
		return obj.Position, obj.Size, string.format("%.2f", obj.Transparency), tostring(obj.CanCollide)
	elseif obj:IsA("Model") then
		local ok, cf, size = pcall(function()
			local c, s = obj:GetBoundingBox()
			return c, s
		end)
		if ok and cf then
			return (cf :: CFrame).Position, size, "-", "-"
		end
		return obj:GetPivot().Position, nil, "-", "-"
	end
	return nil, nil, "-", "-"
end

local function nameHit(obj: Instance): string?
	local lower = string.lower(obj.Name)
	for _, w in ipairs(DOOR_WORDS) do
		if string.find(lower, w, 1, true) then
			return "name:" .. w
		end
	end
	local cur = obj.Parent
	while cur and cur ~= Workspace and cur ~= game do
		local l = string.lower(cur.Name)
		for _, w in ipairs(DOOR_WORDS) do
			if string.find(l, w, 1, true) then
				return "ancestor:" .. cur.Name
			end
		end
		cur = cur.Parent
	end
	return nil
end

local function promptsOf(obj: Instance): { ProximityPrompt }
	local out = {}
	if obj:IsA("ProximityPrompt") then
		table.insert(out, obj)
	end
	for _, d in ipairs(obj:GetDescendants()) do
		if d:IsA("ProximityPrompt") then
			table.insert(out, d)
		end
	end
	-- a prompt parented to the model's primary part is already a descendant; also look at a BasePart's children explicitly
	return out
end

local function promptDoorLike(prompts: { ProximityPrompt }): string?
	for _, pp in ipairs(prompts) do
		if string.lower(pp.ActionText) == "open" then
			return "prompt:ActionText=Open"
		end
		if string.lower(pp.ObjectText) == "door" then
			return "prompt:ObjectText=Door"
		end
	end
	return nil
end

local function promptStr(prompts: { ProximityPrompt }): string
	if #prompts == 0 then
		return "prompts=0"
	end
	local parts = {}
	for _, pp in ipairs(prompts) do
		table.insert(parts, string.format(
			"{%s action=%q object=%q enabled=%s hold=%.2f dist=%.1f}",
			pp:GetFullName(), pp.ActionText, pp.ObjectText, tostring(pp.Enabled), pp.HoldDuration, pp.MaxActivationDistance
		))
	end
	return "prompts=" .. #prompts .. "|" .. table.concat(parts, " ")
end

local function isScript(d: Instance): boolean
	return d:IsA("Script") or d:IsA("LocalScript") or d:IsA("ModuleScript")
end

-- Scripts inside obj, plus scripts whose parent is a BasePart/Model within 4 studs of obj.
local function scriptsNear(obj: Instance, pos: Vector3?, all: { Instance }): string
	local seen = {}
	local names = {}
	for _, d in ipairs(obj:GetDescendants()) do
		if isScript(d) then
			seen[d] = true
			table.insert(names, "under:" .. d:GetFullName() .. "(" .. d.ClassName .. ")")
		end
	end
	if pos then
		for _, d in ipairs(all) do
			if isScript(d) and not seen[d] and not d:IsDescendantOf(obj) then
				local par = d.Parent
				local pp: Vector3? = nil
				if par then
					if par:IsA("BasePart") then
						pp = par.Position
					elseif par:IsA("Model") then
						pp = par:GetPivot().Position
					end
				end
				if pp and (pp - pos).Magnitude <= 4 then
					table.insert(names, "near:" .. d:GetFullName() .. "(" .. d.ClassName .. ")")
				end
			end
		end
	end
	if #names == 0 then
		return "scripts=none"
	end
	return "scripts=" .. table.concat(names, ",")
end

local function taggedSelfOrAncestor(inst: Instance): boolean
	local cur: Instance? = inst
	while cur and cur ~= game do
		if CollectionService:HasTag(cur, "JayDoor") then
			return true
		end
		cur = cur.Parent
	end
	return false
end

local function runPass(pass: number)
	local t0 = os.clock()
	local visited = 0
	local function tick()
		visited += 1
		if visited % YIELD_EVERY == 0 then
			task.wait()
		end
	end
	local function out(s: string)
		print(s)
	end

	out(string.format("RACPROBE|START|pass=%d|t=%.1f|rb42 targeted scans", pass, t0))
	local all = Workspace:GetDescendants()
	local doorsN, bannerN, boxN = 0, 0, 0

	-- (a) DOORS area first
	out(string.format("RACPROBE|DOORS|BEGIN|pass=%d|centre %.1f,%.1f|radius %d XZ|door-like = name/ancestor door|leaf|hinge|gate|jamb, or prompt ActionText Open / ObjectText Door", pass, DOORS_X, DOORS_Z, DOORS_R))
	for _, d in ipairs(all) do
		tick()
		if d:IsA("BasePart") or d:IsA("Model") then
			local pos, size, transp, collide = geom(d)
			if pos and horiz(pos, DOORS_X, DOORS_Z) <= DOORS_R then
				local prompts = promptsOf(d)
				local why = nameHit(d) or promptDoorLike(prompts)
				if why then
					doorsN += 1
					out(string.format(
						"RACPROBE|DOORS|%s|%s|pos=%s|size=%s|transp=%s|canCollide=%s|why=%s|jayDoorTag=%s|dist=%.2f|%s|%s",
						d:GetFullName(), d.ClassName, v3(pos), size and v3(size) or "nil", transp, collide, why,
						tostring(taggedSelfOrAncestor(d)), horiz(pos, DOORS_X, DOORS_Z),
						promptStr(prompts), scriptsNear(d, pos, all)
					))
				end
			end
		end
	end
	-- prompts near the spot whose parent is not itself a BasePart/Model (e.g. Attachment) are listed too
	for _, d in ipairs(all) do
		tick()
		if d:IsA("ProximityPrompt") then
			local par = d.Parent
			if par and not (par:IsA("BasePart") or par:IsA("Model")) then
				local pos: Vector3? = nil
				if par:IsA("Attachment") then
					pos = par.WorldPosition
				elseif par.Parent and par.Parent:IsA("BasePart") then
					pos = (par.Parent :: BasePart).Position
				end
				if pos and horiz(pos, DOORS_X, DOORS_Z) <= DOORS_R then
					doorsN += 1
					out(string.format("RACPROBE|DOORS|%s|ProximityPrompt|pos=%s|parentClass=%s|%s",
						d:GetFullName(), v3(pos), par.ClassName, promptStr({ d })))
				end
			end
		end
	end
	out(string.format("RACPROBE|DOORS|END|count=%d", doorsN))

	-- (b) BANNER
	out(string.format("RACPROBE|BANNER|BEGIN|pass=%d|whole Workspace text search 'EVERY REP' + radius %d XZ of %.1f,%.1f", pass, BANNER_R, BANNER_X, BANNER_Z))
	for _, d in ipairs(all) do
		tick()
		if d:IsA("TextLabel") or d:IsA("TextButton") or d:IsA("TextBox") then
			local txt = (d :: any).Text
			if type(txt) == "string" and string.find(string.upper(txt), "EVERY REP", 1, true) then
				bannerN += 1
				local gui = d:FindFirstAncestorWhichIsA("SurfaceGui") or d:FindFirstAncestorWhichIsA("BillboardGui") or d:FindFirstAncestorWhichIsA("LayerCollector")
				local pos: Vector3? = nil
				if gui and (gui:IsA("SurfaceGui") or gui:IsA("BillboardGui")) then
					local ad = (gui :: any).Adornee
					if ad and ad:IsA("BasePart") then pos = ad.Position end
				end
				if not pos then
					local bp = d:FindFirstAncestorWhichIsA("BasePart")
					if bp then pos = bp.Position end
				end
				out(string.format("RACPROBE|BANNER|TEXT|%s|%s|pos=%s|text=%q|gui=%s",
					d:GetFullName(), d.ClassName, pos and v3(pos) or "nil", txt, gui and (gui:GetFullName() .. "(" .. gui.ClassName .. ")") or "none"))
			end
		elseif d:IsA("SurfaceGui") then
			for _, t in ipairs(d:GetDescendants()) do
				if t:IsA("TextLabel") or t:IsA("TextButton") or t:IsA("TextBox") then
					local txt = (t :: any).Text
					if type(txt) == "string" and string.find(string.upper(txt), "EVERY REP", 1, true) then
						bannerN += 1
						local ad = (d :: SurfaceGui).Adornee or d.Parent
						local pos = (ad and ad:IsA("BasePart")) and ad.Position or nil
						out(string.format("RACPROBE|BANNER|SURFACEGUI|%s|adornee=%s|pos=%s|face=%s|enabled=%s|label=%s|text=%q",
							d:GetFullName(), ad and ad:GetFullName() or "nil", pos and v3(pos) or "nil",
							tostring(d.Face), tostring(d.Enabled), t:GetFullName(), txt))
						break
					end
				end
			end
		elseif d:IsA("Decal") or d:IsA("Texture") then
			if string.find(string.upper(d.Name), "EVERY REP", 1, true) then
				bannerN += 1
				local par = d.Parent
				local pos = (par and par:IsA("BasePart")) and par.Position or nil
				out(string.format("RACPROBE|BANNER|NAMEDDECAL|%s|%s|pos=%s|texture=%s", d:GetFullName(), d.ClassName, pos and v3(pos) or "nil", tostring((d :: any).Texture)))
			end
		end
	end
	-- every Decal/Texture within 10 studs (XZ) of (52, 51)
	local decalN = 0
	for _, d in ipairs(all) do
		tick()
		if d:IsA("Decal") or d:IsA("Texture") then
			local par = d.Parent
			if par and par:IsA("BasePart") and horiz(par.Position, BANNER_X, BANNER_Z) <= BANNER_R then
				decalN += 1
				bannerN += 1
				out(string.format("RACPROBE|BANNER|DECAL|%s|%s|pos=%s|partSize=%s|face=%s|texture=%s|transp=%.2f|dist=%.2f",
					d:GetFullName(), d.ClassName, v3(par.Position), v3(par.Size), tostring(d.Face), tostring((d :: any).Texture),
					d.Transparency, horiz(par.Position, BANNER_X, BANNER_Z)))
			end
		end
	end
	out(string.format("RACPROBE|BANNER|DECALCOUNT|%d", decalN))
	-- flag the saved poster
	local poster = Workspace:FindFirstChild("GameAdditions")
	poster = poster and poster:FindFirstChild("CoachIsWatchingPoster")
	if poster then
		local pos, size = geom(poster)
		local decals = {}
		for _, d in ipairs(poster:GetDescendants()) do
			if d:IsA("Decal") or d:IsA("Texture") then
				table.insert(decals, d.Name .. "=" .. tostring((d :: any).Texture))
			end
		end
		if poster:IsA("Decal") or poster:IsA("Texture") then
			table.insert(decals, poster.Name .. "=" .. tostring((poster :: any).Texture))
		end
		bannerN += 1
		out(string.format("RACPROBE|BANNER|POSTER|FLAG|%s|%s|pos=%s|size=%s|dist=%.2f|decals=%s",
			POSTER_PATH, poster.ClassName, pos and v3(pos) or "nil", size and v3(size) or "nil",
			pos and horiz(pos, BANNER_X, BANNER_Z) or -1, #decals > 0 and table.concat(decals, ",") or "none"))
	else
		out("RACPROBE|BANNER|POSTER|FLAG|" .. POSTER_PATH .. "|not found")
	end
	-- every BasePart/Model within 10 studs (XZ)
	local nearN = 0
	for _, d in ipairs(all) do
		tick()
		if d:IsA("BasePart") or d:IsA("Model") then
			local pos, size, transp, collide = geom(d)
			if pos and horiz(pos, BANNER_X, BANNER_Z) <= BANNER_R then
				nearN += 1
				bannerN += 1
				local extra = ""
				if d:IsA("BasePart") then
					extra = string.format("|rgb=%s|mat=%s", rgb(d.Color), d.Material.Name)
				end
				out(string.format("RACPROBE|BANNER|NEAR|%s|%s|pos=%s|size=%s|transp=%s|canCollide=%s|dist=%.2f%s",
					d:GetFullName(), d.ClassName, v3(pos), size and v3(size) or "nil", transp, collide, horiz(pos, BANNER_X, BANNER_Z), extra))
			end
		end
	end
	out(string.format("RACPROBE|BANNER|NEARCOUNT|%d", nearN))
	out(string.format("RACPROBE|BANNER|END|count=%d", bannerN))

	-- (c) BOX
	out(string.format("RACPROBE|BOX|BEGIN|pass=%d|centre %.1f,%.1f|radius %d XZ|Transparency<0.9|sides 0.8..4|max/min<1.6", pass, BOX_X, BOX_Z, BOX_R))
	for _, d in ipairs(all) do
		tick()
		if d:IsA("BasePart") and horiz(d.Position, BOX_X, BOX_Z) <= BOX_R and d.Transparency < 0.9 then
			local s = d.Size
			local mn = math.min(s.X, s.Y, s.Z)
			local mx = math.max(s.X, s.Y, s.Z)
			if mn >= 0.8 and mx <= 4 and mx / mn < 1.6 then
				boxN += 1
				local meshId = "-"
				if d:IsA("MeshPart") then
					meshId = d.MeshId
				else
					local sm = d:FindFirstChildWhichIsA("SpecialMesh")
					if sm then meshId = sm.MeshId end
				end
				out(string.format("RACPROBE|BOX|CUBE|%s|%s|size=%s|pos=%s|rgb=%s|brick=%s|mat=%s|transp=%.2f|meshId=%s|dist=%.2f",
					d:GetFullName(), d.ClassName, v3(s), v3(d.Position), rgb(d.Color), d.BrickColor.Name, d.Material.Name,
					d.Transparency, meshId, horiz(d.Position, BOX_X, BOX_Z)))
			end
		end
	end
	-- the three MVB props, if in range (model or any descendant named so)
	for _, propName in ipairs(BOX_PROPS) do
		local found = 0
		for _, d in ipairs(all) do
			tick()
			if d.Name == propName then
				local pos, size = geom(d)
				found += 1
				local inRange = pos ~= nil and horiz(pos, BOX_X, BOX_Z) <= BOX_R
				local parts = {}
				local list = d:GetDescendants()
				if d:IsA("BasePart") then table.insert(list, d) end
				for _, p in ipairs(list) do
					if p:IsA("BasePart") then
						table.insert(parts, string.format("%s[%s size=%s rgb=%s mat=%s T=%.2f]", p.Name, p.ClassName, v3(p.Size), rgb(p.Color), p.Material.Name, p.Transparency))
					end
				end
				boxN += 1
				out(string.format("RACPROBE|BOX|PROP|%s|%s|pos=%s|size=%s|dist=%.2f|inRange=%s|parts=%d|%s",
					d:GetFullName(), d.ClassName, pos and v3(pos) or "nil", size and v3(size) or "nil",
					pos and horiz(pos, BOX_X, BOX_Z) or -1, tostring(inRange), #parts, table.concat(parts, " ")))
			end
		end
		if found == 0 then
			out("RACPROBE|BOX|PROP|" .. propName .. "|not found")
		end
	end
	out(string.format("RACPROBE|BOX|END|count=%d", boxN))

	print(string.format("RACPROBE|DONE|pass=%d|doors=%d banner=%d box=%d|%.2fs", pass, doorsN, bannerN, boxN, os.clock() - t0))
	print(string.format("RACPROBE|DONE|doors=%d banner=%d box=%d", doorsN, bannerN, boxN))
end

print("RACPROBE|INIT|" .. script:GetFullName())

task.delay(20, function()
	local ok, err = pcall(runPass, 1)
	if not ok then
		warn("RACPROBE|ERROR|pass=1|" .. tostring(err))
		print("RACPROBE|DONE|pass=1")
	end
end)

task.delay(60, function()
	local ok, err = pcall(runPass, 2)
	if not ok then
		warn("RACPROBE|ERROR|pass=2|" .. tostring(err))
		print("RACPROBE|DONE|pass=2")
	end
end)
