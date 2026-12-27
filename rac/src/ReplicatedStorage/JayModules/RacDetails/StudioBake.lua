-- StudioBake (rb24): makes the RacDetails changes REAL, saved-in-the-place instances you can move in Studio Edit mode.
-- Run it in EDIT mode (not Play) from the Studio command bar:
--     require(game.ReplicatedStorage.JayModules.RacDetails.StudioBake).run()
-- then File > Save / Publish. Ctrl+Z undoes it (one undo step) before you save.
-- What it does (each step logs a BAKE| line in Output):
--   1. PROPS   Workspace.RacDetails pasted from a Play copy -> stamped RacBaked = true, runtime leftovers stripped.
--              The RacDetails script then keeps it as saved and only wires behaviour (no rebuild, no duplicates).
--   2. HEATPACK the map's own Workspace.JayPickups.Pickup_HeatPack (and any other loose HeatPack pickup outside the
--              Athletic Training Room) moves to ServerStorage.RacRemovedHeatPacks; one copy becomes
--              ServerStorage.RacTrainingHeatPackTemplate, which the cabinet uses for its grabbable pack.
--   3. KYLE    Workspace.Kyle is sized to fit and stood in the glass box, stamped RacKyleBaked = true. After that the
--              runtime leaves him wherever you put him.
--   4. DOORWAY the double door under the ATHLETIC TRAINING ROOM sign: RAC_Tour wall meshes are cut (only the triangles in
--              the opening) and uploaded as new mesh assets under your account (AssetService:CreatePlatformContentAsync),
--              the invisible RAC_Tour._Collision blocks in the opening are split around it (originals parked in
--              ServerStorage.RacTrainingCutBaked). Sets workspace attribute RacTrainingDoorwayBaked.
-- Safe to run more than once: anything already baked is skipped.
local M = {}

local RunService = game:GetService("RunService")
local AssetService = game:GetService("AssetService")
local ServerStorage = game:GetService("ServerStorage")
local CollectionService = game:GetService("CollectionService")
local Config = require(script.Parent:WaitForChild("Config"))

local function log(s) print("BAKE|" .. s) end

local function aabb(p)
	local cf, s = p.CFrame, p.Size
	local mn = Vector3.new(math.huge, math.huge, math.huge)
	local mx = -mn
	for _, a in ipairs({ -1, 1 }) do
		for _, b in ipairs({ -1, 1 }) do
			for _, c in ipairs({ -1, 1 }) do
				local q = cf * Vector3.new(a * s.X / 2, b * s.Y / 2, c * s.Z / 2)
				mn = mn:Min(q)
				mx = mx:Max(q)
			end
		end
	end
	return mn, mx
end
local function axisAligned(p)
	local cf = p.CFrame
	for _, v in ipairs({ cf.RightVector, cf.UpVector, cf.LookVector }) do
		local ok = false
		for _, a in ipairs({ Vector3.xAxis, Vector3.yAxis, Vector3.zAxis }) do
			if math.abs(math.abs(v:Dot(a)) - 1) < 0.002 then ok = true end
		end
		if not ok then return false end
	end
	return true
end
local function parkFolder(name)
	local f = ServerStorage:FindFirstChild(name)
	if not f then
		f = Instance.new("Folder")
		f.Name = name
		f.Parent = ServerStorage
	end
	return f
end
local function ownedElsewhere(inst)
	local fn = inst:GetFullName()
	return string.find(fn, "OLDDOOR", 1, true) ~= nil or string.find(fn, "StairHall", 1, true) ~= nil
end

-- 1. PROPS -----------------------------------------------------------------------------------------------------
function M.props()
	local name = Config.FolderName or "RacDetails"
	local found = {}
	for _, c in ipairs(workspace:GetChildren()) do
		if c.Name == name then table.insert(found, c) end
	end
	if #found == 0 then
		log("PROPS|no Workspace." .. name .. " in Edit mode yet|copy it from a Play test first (see the steps file), then run this again")
		return false
	end
	if #found > 1 then
		log(string.format("PROPS|STOP|%d folders named %s in Workspace (pasted twice?)|delete the extra one(s), then run this again", #found, name))
		return false
	end
	local f = found[1]
	local stripped = 0
	for _, d in ipairs(f:GetDescendants()) do
		if d:IsA("ProximityPrompt") or (d:IsA("NumberValue") and d.Name == "LidAngle") or (d:IsA("Model") and d.Name == "HeatPackItem") then
			if pcall(function() d:Destroy() end) then stripped += 1 end
		end
	end
	local nParts, nModels, rooms = 0, 0, {}
	for _, d in ipairs(f:GetDescendants()) do
		if d:IsA("BasePart") then nParts += 1 elseif d:IsA("Model") then nModels += 1 end
	end
	for _, c in ipairs(f:GetChildren()) do table.insert(rooms, c.Name .. "(" .. #c:GetChildren() .. ")") end
	local cab = f:FindFirstChild("AT_HeatPackCabinet", true)
	local leafs = 0
	for _, d in ipairs(f:GetDescendants()) do
		if d.Name == "EntryLeaf" then leafs += 1 end
	end
	f:SetAttribute("RacBaked", true)
	f:SetAttribute("RacBakedAt", os.date("%Y-%m-%d %H:%M"))
	log(string.format("PROPS|ok|Workspace.%s stamped RacBaked=true|%d parts, %d models|stripped %d runtime leftovers|cabinet %s|locker entry leaves %d|folders %s",
		name, nParts, nModels, stripped, cab and "yes" or "MISSING", leafs, table.concat(rooms, ", ")))
	return true
end

-- 2. HEATPACK --------------------------------------------------------------------------------------------------
function M.heatPack()
	local R = Config.HeatPackOutsideRemoval or {}
	local b = R.Bounds or { -34.9, -1.6, -39.9, -3.02 }
	local rd = workspace:FindFirstChild(Config.FolderName or "RacDetails")
	local hits = {}
	for _, d in ipairs(workspace:GetDescendants()) do
		if (d:IsA("Model") or d:IsA("Tool")) and not (rd and d:IsDescendantOf(rd)) then
			local n = string.lower(d.Name)
			if d:GetAttribute("ItemId") == "HeatPack" or n == "pickup_heatpack" then
				local h = d:FindFirstChild("Handle", true)
				local p = (h and h:IsA("BasePart")) and h.Position or d:GetPivot().Position
				local inRoom = p.X >= b[1] and p.X <= b[2] and p.Z >= b[3] and p.Z <= b[4]
				if not inRoom then table.insert(hits, { m = d, p = p }) end
			end
		end
	end
	local tpl = ServerStorage:FindFirstChild("RacTrainingHeatPackTemplate")
	if not tpl and hits[1] then
		tpl = hits[1].m:Clone()
		tpl.Name = "RacTrainingHeatPackTemplate"
		for _, t in ipairs(CollectionService:GetTags(tpl)) do CollectionService:RemoveTag(tpl, t) end
		tpl.Parent = ServerStorage
	end
	local park = parkFolder("RacRemovedHeatPacks")
	local moved = {}
	for _, h in ipairs(hits) do
		table.insert(moved, string.format("%s at %.1f,%.1f,%.1f", h.m:GetFullName(), h.p.X, h.p.Y, h.p.Z))
		h.m.Parent = park
	end
	log(string.format("HEATPACK|moved %d pickup(s) outside the training room to ServerStorage.RacRemovedHeatPacks|%s|cabinet template %s",
		#moved, #moved > 0 and table.concat(moved, "; ") or "none found (already done?)", tpl and "ServerStorage.RacTrainingHeatPackTemplate" or "none (cabinet falls back to ItemModels.Build)"))
end

-- 3. KYLE ------------------------------------------------------------------------------------------------------
function M.kyle()
	local K = Config.KyleInBox or {}
	local m = workspace:FindFirstChild("Kyle")
	if not (m and m:IsA("Model")) then
		for _, d in ipairs(workspace:GetChildren()) do
			if d:IsA("Model") and string.find(string.lower(d.Name), "kyle", 1, true) and (d:FindFirstChildOfClass("Humanoid") or d:FindFirstChildOfClass("AnimationController")) then
				m = d
				break
			end
		end
	end
	if not (m and m:IsA("Model")) then
		log("KYLE|no Kyle model in Workspace in Edit mode|the runtime keeps placing him at game start")
		return
	end
	if m:GetAttribute("RacKyleBaked") then
		local p = m:GetPivot().Position
		log(string.format("KYLE|already baked|%s at %.2f,%.2f,%.2f|left as is", m:GetFullName(), p.X, p.Y, p.Z))
		return
	end
	local Bx = K.Box or { -35, -20.6, -30, -19.1 }
	local ctr = K.Center or { -27.8, -24.55 }
	local floorY = K.FloorY or 0
	local maxH, margin = K.MaxHeight or 7, K.Margin or 0.6
	local ext, s0 = m:GetExtentsSize(), m:GetScale()
	local maxW = math.min(Bx[2] - Bx[1], Bx[4] - Bx[3]) - 2 * margin
	local k = 1
	if ext.Y > maxH then k = math.min(k, (maxH - 0.3) / ext.Y) end
	local w = math.max(ext.X, ext.Z)
	if w > maxW then k = math.min(k, maxW / w) end
	if ext.Y < (K.MinHeight or 3) then k = math.max(k, (K.MinHeight or 3) / ext.Y) end
	if math.abs(k - 1) > 0.01 then m:ScaleTo(s0 * k) end
	local pos = Vector3.new(ctr[1], floorY + 3, ctr[2])
	m:PivotTo(CFrame.lookAt(pos, pos + Vector3.xAxis))
	local cf, size = m:GetBoundingBox()
	m:PivotTo(m:GetPivot() + Vector3.new(0, floorY - (cf.Position.Y - size.Y / 2) + 0.02, 0))
	m:SetAttribute("RacKyleBaked", true)
	local p = m:GetPivot().Position
	log(string.format("KYLE|ok|%s scaled x%.3f (height %.2f)|stood at %.2f,%.2f,%.2f facing +X|move him anywhere; the game keeps him where you save him", m:GetFullName(), k, size.Y, p.X, p.Y, p.Z))
end

-- 4. DOORWAY ---------------------------------------------------------------------------------------------------
-- Geometry measured by the runtime pass (log 7:35 AM Dec 17): wall along Z, wall face X -7.09, hallway on +X, floor Y 0,
-- opening Z -10.02..-5.37, collider cut to Y 5.75 (sign bottom 5.93 - 0.15), visual cut to Y 5.25 (door frame stays).
function M.doorway()
	if workspace:GetAttribute("RacTrainingDoorwayBaked") then
		log("DOORWAY|already baked (" .. tostring(workspace:GetAttribute("RacTrainingDoorwayBaked")) .. ")|skipped")
		return true
	end
	local SD = (Config.Training and Config.Training.SignDoorway) or {}
	local DR = SD.DoorRect or {}
	local tour = workspace:FindFirstChild("RAC_Tour")
	if not tour then
		log("DOORWAY|STOP|no Workspace.RAC_Tour in Edit mode")
		return false
	end
	local alongX = false
	local face, nn, depth = -7.09, 1, SD.WallDepth or 1.3
	local fy = 0
	local a0, a1 = DR.lo or -10.02, DR.hi or -5.37
	local W = a1 - a0
	local H = DR.colTopMax or 5.75
	local y0, y1 = fy + 0.05, fy + H
	local outA, inA = face + nn * (SD.OutDist or 3.5), face - nn * (SD.InDist or 4.0)
	local c0, c1 = math.min(outA - nn * 1.5, inA + nn * 1.7), math.max(outA - nn * 1.5, inA + nn * 1.7)
	local function P(along, across, y)
		if alongX then return Vector3.new(along, y, across) end
		return Vector3.new(across, y, along)
	end
	local mcA0, mcA1 = math.min(face, face - nn * depth) - 0.25, math.max(face, face - nn * depth) + 0.25
	local bandLo0, bandHi0 = math.min(face, face - nn * depth) - 0.9, math.max(face, face - nn * depth) + 0.9
	local mcBox = { a0 = a0, a1 = a1, y0 = y0, y1 = math.min(y1, fy + (DR.visTop or H)), c0 = math.min(math.min(mcA0, mcA1), bandLo0), c1 = math.max(math.max(mcA0, mcA1), bandHi0) }
	local meshCutTried, meshCutOk = {}, {}
	local uploadErrors = {}
	local userId = 11703633350
	pcall(function() userId = game:GetService("StudioService"):GetUserId() end)
	local function uploadMesh(em, mp)
		local nm = string.sub("RacTraining_" .. mp.Name, 1, 50)
		local ok, res = pcall(function()
			return AssetService:CreatePlatformContentAsync(em, Enum.AssetType.Mesh, { Name = nm, Description = "20 Hour Weeks: athletic training doorway cut (StudioBake)" })
		end)
		if ok and res then return res end
		local why = (typeof(res) == "table") and (tostring(res.Code) .. " " .. tostring(res.Message)) or tostring(res)
		local ok2, r1, id = pcall(function()
			return AssetService:CreateAssetAsync(em, Enum.AssetType.Mesh, { Name = nm, Description = "20 Hour Weeks doorway cut", CreatorId = userId, CreatorType = Enum.AssetCreatorType.User })
		end)
		if ok2 and r1 == Enum.CreateAssetResult.Success and id then
			return Content.fromUri("rbxassetid://" .. tostring(id))
		end
		local why2 = ok2 and tostring(r1) or tostring(r1)
		table.insert(uploadErrors, why .. " / legacy " .. why2)
		error("mesh upload failed: CreatePlatformContentAsync " .. why .. " | CreateAssetAsync " .. why2)
	end
local function tryMeshCut(mp)
	if meshCutTried[mp] ~= nil then return meshCutTried[mp] end
	meshCutTried[mp] = false
	if not mp:IsA("MeshPart") or not (tour and mp:IsDescendantOf(tour)) then return false end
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
		-- rb24: Studio Edit mode -> upload the cut mesh as a real asset, so the change is saved with the place
		local baked = uploadMesh(em, mp)
		local coll = orig.coll
		if orig.canCollide and (coll == Enum.CollisionFidelity.Box or coll == Enum.CollisionFidelity.Hull or coll == Enum.CollisionFidelity.Default) then
			coll = Enum.CollisionFidelity.PreciseConvexDecomposition -- so the hole is walkable if the mesh collides
		end
		newPart = AssetService:CreateMeshPartAsync(baked, { CollisionFidelity = coll, RenderFidelity = orig.rend })
		mp:ApplyMesh(newPart)
		return { uri = baked.Uri, n = #rm + #clipFaces, nInside = #rm, total = #faces, straddle = straddle, rmn = rmn, rmx = rmx, across = acrossSum / math.max(nAcross, 1), coll = coll }
	end)
	if newPart then pcall(function() newPart:Destroy() end) end
	if em then pcall(function() em:Destroy() end) end
	if not ok then
		print(string.format("BAKE|MESHCUT|FAILED|%s|%s", fn, tostring(res)))
		return false
	end
	-- ApplyMesh overwrites MeshContent, TextureContent and collision; restore everything else
	pcall(function() mp.TextureContent = orig.tex end)
	mp.Size, mp.CFrame = orig.size, orig.cf
	mp.Color, mp.Material, mp.DoubleSided = orig.color, orig.mat, orig.ds
	mp.CanCollide, mp.CanQuery = orig.canCollide, orig.canQuery
	mp:SetAttribute("RacTrainingMeshCut", res.n)
	mp:SetAttribute("RacTrainingMeshBaked", tostring(res.uri))
	meshCutTried[mp], meshCutOk[mp] = true, true
	print(string.format("BAKE|MESHCUT|ok|%s|removed %d tris|of %d|clipped %d wall tris to the opening -> %d tris kept outside it (%.1f sq studs)|%d detail tris removed whole|%d straddle (kept)|collision %s",
		fn, res.n, res.total, clipStats.clipped, clipStats.added, clipStats.keptArea, res.nInside, res.straddle, res.coll.Name))
		return true
	end

	-- a) invisible RAC_Tour._Collision blocks in the opening: split into Side/Header/Sill pieces around it
	local boxCF = CFrame.new(P((a0 + a1) / 2, (c0 + c1) / 2, (y0 + y1) / 2))
	local boxSize = alongX and Vector3.new(W, y1 - y0, c1 - c0) or Vector3.new(c1 - c0, y1 - y0, W)
	local op = OverlapParams.new()
	op.FilterType = Enum.RaycastFilterType.Include
	op.FilterDescendantsInstances = { tour }
	op.RespectCanCollide = false
	op.MaxParts = 500
	local parked = parkFolder("RacTrainingCutBaked")
	local cut, nPiece = {}, 0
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
	for _, p in ipairs(workspace:GetPartBoundsInBox(boxCF, boxSize, op)) do
		if p:IsA("Part") and p.Parent ~= parked and not ownedElsewhere(p) and p.Shape == Enum.PartType.Block and axisAligned(p) then
			local mn, mx = aabb(p)
			local horiz = math.max(mx.X - mn.X, mx.Z - mn.Z)
			local across = alongX and (mx.Z - mn.Z) or (mx.X - mn.X)
			if not (mx.Y <= fy + 0.35 or mn.Y >= y1 - 0.05) and horiz <= 150 and across <= 2.5 and p.Transparency >= 0.9 then
				local lo, hi = (alongX and mn.X or mn.Z), (alongX and mx.X or mx.Z)
				piece(p, mn, mx, lo, math.min(hi, a0), mn.Y, mx.Y, "Side")
				piece(p, mn, mx, math.max(lo, a1), hi, mn.Y, mx.Y, "Side")
				local olo, ohi = math.max(lo, a0), math.min(hi, a1)
				piece(p, mn, mx, olo, ohi, math.max(mn.Y, y1), mx.Y, "Header")
				piece(p, mn, mx, olo, ohi, mn.Y, math.min(mx.Y, fy), "Sill")
				table.insert(cut, string.format("%s %.1fx%.1fx%.1f", p:GetFullName(), mx.X - mn.X, mx.Y - mn.Y, mx.Z - mn.Z))
				p:SetAttribute("RacTrainingParkedFrom", p.Parent:GetFullName())
				p.Parent = parked
			end
		end
	end
	log(string.format("DOORWAY|colliders split %d (originals in ServerStorage.RacTrainingCutBaked)|%s", #cut, #cut > 0 and table.concat(cut, "; ") or "-"))

	-- b) visible RAC_Tour meshes over the opening (CanQuery=false, so scan RAC_Tour): cut the triangles in the opening.
	--    Small visuals that sit entirely inside the opening are made transparent. A room mesh is never hidden whole.
	local results, failed = {}, 0
	for _, d in ipairs(tour:GetDescendants()) do
		if d:IsA("BasePart") and d.Transparency < 0.9 and not ownedElsewhere(d) then
			local mn, mx = aabb(d)
			local la, ha = alongX and mn.X or mn.Z, alongX and mx.X or mx.Z
			local lc, hc = alongX and mn.Z or mn.X, alongX and mx.Z or mx.X
			if ha > a0 + 0.05 and la < a1 - 0.05 and mx.Y > y0 + 0.2 and mn.Y < y1 - 0.2 and hc >= c0 and lc <= c1 then
				local small = la >= a0 - 0.3 and ha <= a1 + 0.3 and mx.Y <= y1 + 0.3
				local what
				if d:GetAttribute("RacTrainingMeshBaked") then
					what = "already baked"
				elseif small then
					d:SetAttribute("RacTrainingHidden", d.Transparency)
					d.Transparency = 1
					d.CanCollide = false
					what = "small visual inside the opening, made transparent"
				elseif d:IsA("MeshPart") then
					if tryMeshCut(d) then
						what = "mesh cut + uploaded"
					else
						what = "mesh cut failed, left as is (the runtime cut still handles it)"
						failed += 1
					end
				else
					what = "large non-mesh visual, left"
				end
				table.insert(results, d:GetFullName() .. ": " .. what)
			end
		end
	end
	log(string.format("DOORWAY|visuals over the opening %d|%s", #results, #results > 0 and table.concat(results, "; ") or "-"))
	if failed == 0 then
		workspace:SetAttribute("RacTrainingDoorwayBaked", os.date("%Y-%m-%d %H:%M"))
		log("DOORWAY|ok|workspace.RacTrainingDoorwayBaked set|save the place to keep it")
		return true
	end
	log(string.format("DOORWAY|PARTIAL|%d mesh cut(s) failed|%s|the game keeps cutting those at runtime, so the door still opens", failed, #uploadErrors > 0 and uploadErrors[1] or "see MESHCUT lines"))
	return false
end

function M.run(opts)
	opts = opts or {}
	if RunService:IsRunning() then
		warn("BAKE|STOP|run this in Edit mode (stop the Play test first). In Play it would not be saved.")
		return
	end
	local CHS = game:GetService("ChangeHistoryService")
	local rec
	pcall(function() rec = CHS:TryBeginRecording("RacStudioBake", "RacDetails StudioBake") end)
	local steps = { { "props", M.props }, { "heatPack", M.heatPack }, { "kyle", M.kyle }, { "doorway", M.doorway } }
	for _, s in ipairs(steps) do
		if opts[s[1]] ~= false then
			local ok, err = pcall(s[2])
			if not ok then warn("BAKE|" .. string.upper(s[1]) .. "|ERROR|" .. tostring(err)) end
		end
	end
	if rec then pcall(function() CHS:FinishRecording(rec, Enum.FinishRecordingOperation.Commit) end) end
	log("DONE|now File > Save (or Publish) so the baked instances are kept")
end

return M
