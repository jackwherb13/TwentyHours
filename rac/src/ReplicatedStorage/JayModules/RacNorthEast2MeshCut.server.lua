-- Script (RunContext = Client): ReplicatedStorage/JayModules/RacNorthEast2MeshCut  (added by Grok Bot, Dec 16 2026, 7:24 PM)
-- RacNorthEast2MeshCut.meta.json sets RunContext = Client, so it runs from ReplicatedStorage on every client, like
-- RacNorthEast2Client.
-- Gabe: "actually cut the holes so that I can get from the hallway into the actual office ... I can't see where I'm going".
-- The wall he sees is the RAC building MeshParts themselves (1st_fl__weight_area ... s0/s2, s1/s5 at Jay's office).
-- CSG can't cut them (non-manifold, error -33), and an EditableMesh edit made on the server is not replicated, so each
-- client cuts the triangles out of its own copy here:
--   1. waits for ReplicatedStorage.RacNE2MeshCut (boxes, targets and verify rays published by RacNorthEast2 on the server)
--   2. AssetService:CreateEditableMeshAsync(part.MeshContent) for every target, clips every triangle against the boxes
--      (pieces outside are kept with interpolated UVs, normals and colours, everything inside is removed)
--   3. AssetService:CreateMeshPartAsync(Content.fromObject(mesh)) + part:ApplyMesh(); TextureContent, Size, Color,
--      Material, SurfaceAppearance and the CollisionFidelity stay as they were. The server's copy is never touched.
--   4. verifies with rays straight through each opening (every part, CanQuery switched on locally, cut meshes tested
--      against their real triangles) and prints NE2|SEETHRU <opening> CLIENT OPEN or STILL with every hit.
-- No lights, no GUI, no Lighting changes.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local AssetService = game:GetService("AssetService")
local Players = game:GetService("Players")

-- NE2 debug log flag (Dec 21 2026): chatty NE2 debug prints are off by default. Turn them back on with
-- workspace attribute NE2Debug = true (Studio: Workspace > Attributes), or set NE2_DEBUG = true here.
local NE2_DEBUG = false
local function dbg(...)
	if NE2_DEBUG or workspace:GetAttribute("NE2Debug") == true then print(...) end
end
local spec = ReplicatedStorage:WaitForChild("RacNE2MeshCut", 300)
if not spec then
	print("NE2|MESHCUT client: no cut spec from the server after 300 s (RacNorthEast2 never reached the entrance step)")
	return
end
do
	local t0 = os.clock()
	while not spec:GetAttribute("Ready") and os.clock() - t0 < 60 do task.wait(0.2) end
end

local function nums(s)
	local out = {}
	for w in string.gmatch(tostring(s or ""), "[^,]+") do table.insert(out, tonumber(w) or 0) end
	return out
end

local boxes, targetList, targetBoxes = {}, {}, {}
for _, c in ipairs(spec:GetChildren()) do
	if c:IsA("Configuration") then
		local want = c:GetAttribute("Targets") or 0
		local got = {}
		local tw = os.clock()
		repeat
			got = {}
			for _, ov in ipairs(c:GetChildren()) do
				if ov.Name == "Target" and ov:IsA("ObjectValue") and ov.Value and ov.Value:IsA("MeshPart") then table.insert(got, ov.Value) end
			end
			if #got >= want then break end
			task.wait(0.25)
		until os.clock() - tw > 20
		local ign = {}
		for _, ov in ipairs(c:GetChildren()) do
			if ov.Name == "Ignore" and ov:IsA("ObjectValue") and ov.Value then table.insert(ign, ov.Value) end
		end
		local b = {
			label = c:GetAttribute("Label") or c.Name, mn = c:GetAttribute("Min"), mx = c:GetAttribute("Max"),
			rayFrom = c:GetAttribute("RayFrom"), rayTo = c:GetAttribute("RayTo"),
			latAxis = c:GetAttribute("LatAxis"), lats = nums(c:GetAttribute("Lats")), heights = nums(c:GetAttribute("Heights")),
			ignore = ign, targets = got,
		}
		table.insert(boxes, b)
		for _, t in ipairs(got) do
			if not targetBoxes[t] then targetBoxes[t] = {}; table.insert(targetList, t) end
			table.insert(targetBoxes[t], b)
		end
		dbg(("NE2|MESHCUT client %s box x %.2f..%.2f y %.2f..%.2f z %.2f..%.2f, %d of %d target mesh(es) present on this client"):format(
			b.label, b.mn.X, b.mx.X, b.mn.Y, b.mx.Y, b.mn.Z, b.mx.Z, #got, want))
	end
end

---------------------------------------------------------------- triangle clipping (Sutherland-Hodgman, both sides)
local function coord(v, a)
	if a == 1 then return v.X elseif a == 2 then return v.Y end
	return v.Z
end
local function split(poly, a, val)
	local lo, hi = {}, {}
	local n = #poly
	for i = 1, n do
		local p, q = poly[i], poly[i % n + 1]
		local dp, dq = coord(p.p, a) - val, coord(q.p, a) - val
		if dp < 0 then lo[#lo + 1] = p else hi[#hi + 1] = p end
		if (dp < 0) ~= (dq < 0) then
			local t = dp / (dp - dq)
			local v = { p = p.p:Lerp(q.p, t), b = p.b:Lerp(q.b, t) }
			lo[#lo + 1] = v
			hi[#hi + 1] = v
		end
	end
	return lo, hi
end
local function polyArea(poly)
	local s = Vector3.zero
	for i = 2, #poly - 1 do s += (poly[i].p - poly[1].p):Cross(poly[i + 1].p - poly[1].p) end
	return s.Magnitude / 2
end
-- pieces of poly outside the box (kept) and the piece inside (removed, or nil)
local function clipOut(poly, lmin, lmax)
	local kept = {}
	local cur = poly
	local planes = { { 1, lmin.X, true }, { 1, lmax.X, false }, { 2, lmin.Y, true }, { 2, lmax.Y, false }, { 3, lmin.Z, true }, { 3, lmax.Z, false } }
	for _, pl in ipairs(planes) do
		local lo, hi = split(cur, pl[1], pl[2])
		local outside, inside
		if pl[3] then outside, inside = lo, hi else outside, inside = hi, lo end
		if #outside >= 3 then kept[#kept + 1] = outside end
		cur = inside
		if #cur < 3 then return kept, nil end
	end
	return kept, cur
end

---------------------------------------------------------------- cut one MeshPart
local HUGE = Vector3.new(math.huge, math.huge, math.huge)
local liveEM = nil
local keptLive = {} -- EditableMeshes whose bake failed; kept so the applied mesh can't go blank
local function cutPart(part, bxs)
	local em, err1
	local ok1, r1 = pcall(function() return AssetService:CreateEditableMeshAsync(part.MeshContent, { FixedSize = false }) end)
	if ok1 and r1 then
		em = r1
		liveEM = em
	else
		err1 = tostring(r1)
		local ok2, r2 = pcall(function() return AssetService:CreateEditableMeshAsync(Content.fromUri(part.MeshId), { FixedSize = false }) end)
		if ok2 and r2 then
			em = r2
			liveEM = em
		else
			return nil, ("CreateEditableMeshAsync(MeshContent) failed: %s | CreateEditableMeshAsync(Content.fromUri(%s)) failed: %s"):format(err1, tostring(part.MeshId), tostring(r2))
		end
	end
	local center, msize = em:GetCenter(), em:GetSize()
	local function sdiv(a, b) return (b > 1e-6) and a / b or 1 end
	local scale = Vector3.new(sdiv(part.Size.X, msize.X), sdiv(part.Size.Y, msize.Y), sdiv(part.Size.Z, msize.Z))
	local cf = part.CFrame
	local function toLocal(w) return cf:PointToObjectSpace(w) / scale + center end
	local function toWorld(l) return cf:PointToWorldSpace((l - center) * scale) end
	local lb = {}
	for _, b in ipairs(bxs) do
		local mn, mx = HUGE, -HUGE
		for _, x in ipairs({ b.mn.X, b.mx.X }) do
			for _, y in ipairs({ b.mn.Y, b.mx.Y }) do
				for _, z in ipairs({ b.mn.Z, b.mx.Z }) do
					local l = toLocal(Vector3.new(x, y, z))
					mn, mx = mn:Min(l), mx:Max(l)
				end
			end
		end
		table.insert(lb, { b = b, mn = mn, mx = mx, removed = 0, rmin = HUGE, rmax = -HUGE })
	end
	local faces = em:GetFaces()
	local posCache = {}
	local function pos(v)
		local p = posCache[v]
		if not p then p = em:GetPosition(v); posCache[v] = p end
		return p
	end
	local epsA = 1e-7 * math.max(1, msize.Magnitude) ^ 2
	local toAdd, nWhole, nClip = {}, 0, 0
	for i, f in ipairs(faces) do
		if i % 3000 == 0 then task.wait() end
		local vs = em:GetFaceVertices(f)
		if #vs == 3 then
			local a, b2, c = pos(vs[1]), pos(vs[2]), pos(vs[3])
			local tmn, tmx = a:Min(b2):Min(c), a:Max(b2):Max(c)
			local polys, changed = nil, false
			for _, L in ipairs(lb) do
				if tmn.X < L.mx.X and tmx.X > L.mn.X and tmn.Y < L.mx.Y and tmx.Y > L.mn.Y and tmn.Z < L.mx.Z and tmx.Z > L.mn.Z then
					polys = polys or { { { p = a, b = Vector3.new(1, 0, 0) }, { p = b2, b = Vector3.new(0, 1, 0) }, { p = c, b = Vector3.new(0, 0, 1) } } }
					local nextPolys = {}
					for _, poly in ipairs(polys) do
						local kept, rem = clipOut(poly, L.mn, L.mx)
						if rem and polyArea(rem) > epsA then
							changed = true
							L.removed += 1
							for _, v in ipairs(rem) do
								local w = toWorld(v.p)
								L.rmin, L.rmax = L.rmin:Min(w), L.rmax:Max(w)
							end
							for _, k in ipairs(kept) do nextPolys[#nextPolys + 1] = k end
						else
							nextPolys[#nextPolys + 1] = poly
						end
					end
					polys = nextPolys
				end
			end
			if changed then
				local any = false
				for _, poly in ipairs(polys) do if polyArea(poly) > epsA then any = true end end
				if any then nClip += 1 else nWhole += 1 end
				toAdd[#toAdd + 1] = { f = f, polys = polys }
			end
		end
	end
	if #toAdd == 0 then
		pcall(function() em:Destroy() end)
		em = nil
		return { removed = 0, whole = 0, clipped = 0, added = 0, faces = #faces, lb = lb, msize = msize }
	end
	local added = 0
	for _, item in ipairs(toAdd) do
		local f = item.f
		local uv, nn, col, alp = {}, {}, {}, {}
		pcall(function()
			local ids = em:GetFaceUVs(f)
			if #ids == 3 then for k = 1, 3 do uv[k] = em:GetUV(ids[k]) end end
		end)
		pcall(function()
			local ids = em:GetFaceNormals(f)
			if #ids == 3 then for k = 1, 3 do nn[k] = em:GetNormal(ids[k]) end end
		end)
		pcall(function()
			local ids = em:GetFaceColors(f)
			if #ids == 3 then for k = 1, 3 do col[k] = em:GetColor(ids[k]); alp[k] = em:GetColorAlpha(ids[k]) end end
		end)
		local hasUV = uv[1] and uv[2] and uv[3]
		local hasN = nn[1] and nn[2] and nn[3]
		local hasC = col[1] and col[2] and col[3] and alp[1] and alp[2] and alp[3]
		for _, poly in ipairs(item.polys) do
			for k = 2, #poly - 1 do
				local tri = { poly[1], poly[k], poly[k + 1] }
				local area = ((tri[2].p - tri[1].p):Cross(tri[3].p - tri[1].p)).Magnitude / 2
				if area > epsA then
					local v1, v2, v3 = em:AddVertex(tri[1].p), em:AddVertex(tri[2].p), em:AddVertex(tri[3].p)
					local nf = em:AddTriangle(v1, v2, v3)
					if hasUV then
						local ids = {}
						for q = 1, 3 do
							local w = tri[q].b
							ids[q] = em:AddUV(uv[1] * w.X + uv[2] * w.Y + uv[3] * w.Z)
						end
						em:SetFaceUVs(nf, ids)
					end
					if hasN then
						local ids = {}
						for q = 1, 3 do
							local w = tri[q].b
							local n = nn[1] * w.X + nn[2] * w.Y + nn[3] * w.Z
							if n.Magnitude > 1e-6 then n = n.Unit end
							ids[q] = em:AddNormal(n)
						end
						em:SetFaceNormals(nf, ids)
					end
					if hasC then
						local ids = {}
						for q = 1, 3 do
							local w = tri[q].b
							local cc = Color3.new(col[1].R * w.X + col[2].R * w.Y + col[3].R * w.Z, col[1].G * w.X + col[2].G * w.Y + col[3].G * w.Z, col[1].B * w.X + col[2].B * w.Y + col[3].B * w.Z)
							ids[q] = em:AddColor(cc, alp[1] * w.X + alp[2] * w.Y + alp[3] * w.Z)
						end
						em:SetFaceColors(nf, ids)
					end
					added += 1
				end
			end
		end
	end
	for _, item in ipairs(toAdd) do em:RemoveFace(item.f) end
	pcall(function() em:RemoveUnused() end)
	local c2, s2 = em:GetCenter(), em:GetSize()
	local tol = 0.002 * math.max(1, msize.Magnitude)
	if (c2 - center).Magnitude > tol or (s2 - msize).Magnitude > tol then
		pcall(function() em:Destroy() end)
		em = nil
		return nil, ("mesh bounds would change (center %s -> %s, size %s -> %s); not applied so the mesh can't shift"):format(tostring(center), tostring(c2), tostring(msize), tostring(s2))
	end
	local tex = part.TextureContent
	local sizeBefore = part.Size
	-- 9:07 PM correction: a MeshPart made from an EditableMesh stays linked to it, so destroying the EditableMesh can
	-- blank the part. Bake the cut into independent opaque content first (same pattern as RacLaundryMeshCut), and only
	-- destroy the EditableMesh once the baked mesh is applied. If baking fails, apply the EditableMesh itself and keep it.
	local src, baked, bakeErr = nil, false, nil
	local okB, b1, b2 = pcall(function() return AssetService:CreateDataModelContentAsync(Content.fromObject(em)) end)
	if okB and b1 == Enum.CreateContentResult.Success and typeof(b2) == "Content" then
		src, baked = b2, true
	elseif okB and typeof(b1) == "Content" and b1.SourceType == Enum.ContentSourceType.Opaque then
		src, baked = b1, true -- in case the call returns the Content directly
	else
		if not okB then
			bakeErr = tostring(b1)
		elseif typeof(b1) == "EnumItem" then
			bakeErr = tostring(b1)
		else
			bakeErr = "unexpected result " .. typeof(b1)
		end
		src = Content.fromObject(em)
	end
	local okM, mp = pcall(function()
		return AssetService:CreateMeshPartAsync(src, { CollisionFidelity = part.CollisionFidelity, RenderFidelity = part.RenderFidelity })
	end)
	if (not okM or not mp) and baked then
		-- baked content refused: fall back to the linked EditableMesh and keep it alive
		bakeErr = "CreateMeshPartAsync(baked) failed: " .. tostring(mp)
		baked = false
		okM, mp = pcall(function()
			return AssetService:CreateMeshPartAsync(Content.fromObject(em), { CollisionFidelity = part.CollisionFidelity, RenderFidelity = part.RenderFidelity })
		end)
	end
	if not okM or not mp then
		pcall(function() em:Destroy() end) -- nothing applied, the part still shows its original mesh
		em = nil
		return nil, "CreateMeshPartAsync failed: " .. tostring(mp)
	end
	local okA, eA = pcall(function() part:ApplyMesh(mp) end)
	pcall(function() mp:Destroy() end)
	mp = nil
	if not okA then
		-- nothing of the new mesh was applied; the part still shows its old mesh
		if baked then pcall(function() em:Destroy() end) else table.insert(keptLive, em) end
		em = nil
		return nil, "ApplyMesh failed: " .. tostring(eA)
	end
	pcall(function() part.TextureContent = tex end)
	if part.Size ~= sizeBefore then part.Size = sizeBefore end
	part:SetAttribute("RacNE2MeshCutClient", true)
	if baked then
		pcall(function() em:Destroy() end)
		liveEM = nil
		dbg(("NE2|MESHCUT %s baked ok"):format(part:GetFullName()))
	else
		table.insert(keptLive, em)
		print(("NE2|MESHCUT %s bake failed, kept live: %s"):format(part:GetFullName(), tostring(bakeErr)))
	end
	em = nil
	return { removed = #toAdd, whole = nWhole, clipped = nClip, added = added, faces = #faces, lb = lb, toLocal = toLocal, toWorld = toWorld,
		msize = msize, meshSize = select(2, pcall(function() return part.MeshSize end)) }
end

local cutInfo = {}
local nCut, nErr, nSkip = 0, 0, 0
-- 9:05 PM: only s0, s1 and s2 are cut. s5 removed 0 faces and s4 hit the bounds check; the entrance read OPEN without them.
local SKIP = { s4__c0 = true, s5__c0 = true }
local function skipByName(part)
	for k in pairs(SKIP) do
		if string.sub(part.Name, -#k) == k then return true end
	end
	return false
end
-- cheap check: does the part's world box overlap any of its opening boxes?
local function worldBounds(p)
	local cf, hs = p.CFrame, p.Size / 2
	local ext = Vector3.new(
		math.abs(cf.XVector.X) * hs.X + math.abs(cf.YVector.X) * hs.Y + math.abs(cf.ZVector.X) * hs.Z,
		math.abs(cf.XVector.Y) * hs.X + math.abs(cf.YVector.Y) * hs.Y + math.abs(cf.ZVector.Y) * hs.Z,
		math.abs(cf.XVector.Z) * hs.X + math.abs(cf.YVector.Z) * hs.Y + math.abs(cf.ZVector.Z) * hs.Z)
	return cf.Position - ext, cf.Position + ext
end
local function crossesBox(part, bxs)
	local a, b = worldBounds(part)
	for _, bx in ipairs(bxs or {}) do
		if a.X < bx.mx.X and b.X > bx.mn.X and a.Y < bx.mx.Y and b.Y > bx.mn.Y and a.Z < bx.mx.Z and b.Z > bx.mn.Z then return true end
	end
	return false
end
-- one mesh at a time: each EditableMesh is created, applied and destroyed before the next one is loaded
for _, part in ipairs(targetList) do
	local t0 = os.clock()
	local ok, info, err
	if skipByName(part) then
		nSkip += 1
		dbg(("NE2|MESHCUT %s skipped (not needed: only s0, s1 and s2 are cut)"):format(part:GetFullName()))
		continue
	elseif not crossesBox(part, targetBoxes[part]) then
		nSkip += 1
		dbg(("NE2|MESHCUT %s skipped (its box does not cross any opening box)"):format(part:GetFullName()))
		continue
	end
	liveEM = nil
	ok, info, err = pcall(cutPart, part, targetBoxes[part])
	if not ok then
		info, err = nil, "script error: " .. tostring(info)
		-- a script error may have happened after the mesh was applied, so keep it alive rather than risk a blank part
		if liveEM then table.insert(keptLive, liveEM) end
	end
	liveEM = nil
	if info then
		if info.removed > 0 then
			cutInfo[part] = info
			nCut += 1
		end
		local per = {}
		for _, L in ipairs(info.lb) do
			table.insert(per, L.removed > 0 and ("%s %d (removed geometry x %.2f..%.2f y %.2f..%.2f z %.2f..%.2f)"):format(L.b.label, L.removed, L.rmin.X, L.rmax.X, L.rmin.Y, L.rmax.Y, L.rmin.Z, L.rmax.Z)
				or ("%s 0"):format(L.b.label))
		end
		dbg(("NE2|MESHCUT %s faces removed %d (%d wholly inside, %d clipped at the edge), triangles added %d, of %d faces, %.1fs, mesh bounds %s vs part size %s | %s"):format(
			part:GetFullName(), info.removed, info.whole, info.clipped, info.added, info.faces, os.clock() - t0, tostring(info.msize), tostring(part.Size), table.concat(per, "; ")))
	else
		nErr += 1
		print(("NE2|MESHCUT %s ERROR %s"):format(part:GetFullName(), tostring(err)))
	end
	info = nil
	task.wait()
end
print(("NE2|MESHCUT client done: %d mesh(es) cut, %d error(s), %d skipped, %d target(s); EditableMeshes destroyed after each cut"):format(nCut, nErr, nSkip, #targetList))

---------------------------------------------------------------- verify: rays straight through each opening
local function isChar(p)
	for _, pl in ipairs(Players:GetPlayers()) do
		if pl.Character and p:IsDescendantOf(pl.Character) then return true end
	end
	local m = p:FindFirstAncestorWhichIsA("Model")
	return m ~= nil and m:FindFirstChildWhichIsA("Humanoid") ~= nil
end
for _, b in ipairs(boxes) do
	local from, to = b.rayFrom, b.rayTo
	local d = to - from
	local lat = b.latAxis == "X" and Vector3.xAxis or Vector3.zAxis
	local maxLat, maxH = 0, 0
	for _, l in ipairs(b.lats) do maxLat = math.max(maxLat, math.abs(l)) end
	for _, h in ipairs(b.heights) do maxH = math.max(maxH, h) end
	local rmn = from:Min(to) - lat * (maxLat + 0.3) - Vector3.new(0.2, 0, 0.2)
	local rmx = from:Max(to) + lat * (maxLat + 0.3) + Vector3.new(0.2, maxH + 0.3, 0.2)
	local cands, oldQ = {}, {}
	for _, p in ipairs(workspace:GetDescendants()) do
		if p:IsA("BasePart") and not p:IsA("Terrain") then
			local skip = false
			for _, ig in ipairs(b.ignore) do if p == ig or p:IsDescendantOf(ig) then skip = true break end end
			if not skip and not isChar(p) then
				local cf, hs = p.CFrame, p.Size / 2
				local ext = Vector3.new(
					math.abs(cf.XVector.X) * hs.X + math.abs(cf.YVector.X) * hs.Y + math.abs(cf.ZVector.X) * hs.Z,
					math.abs(cf.XVector.Y) * hs.X + math.abs(cf.YVector.Y) * hs.Y + math.abs(cf.ZVector.Y) * hs.Z,
					math.abs(cf.XVector.Z) * hs.X + math.abs(cf.YVector.Z) * hs.Y + math.abs(cf.ZVector.Z) * hs.Z)
				local a, c = cf.Position - ext, cf.Position + ext
				if a.X < rmx.X and c.X > rmn.X and a.Y < rmx.Y and c.Y > rmn.Y and a.Z < rmx.Z and c.Z > rmn.Z then table.insert(cands, p) end
			end
		end
	end
	for _, p in ipairs(cands) do oldQ[p] = p.CanQuery; pcall(function() p.CanQuery = true end) end
	local rp = RaycastParams.new()
	rp.FilterType = Enum.RaycastFilterType.Include
	rp.FilterDescendantsInstances = cands
	rp.RespectCanCollide = false
	local nHit, hullHits = 0, 0
	for _, h in ipairs(b.heights) do
		for _, l in ipairs(b.lats) do
			local o0 = from + Vector3.new(0, h, 0) + lat * l
			local hits = {}
			local o = o0
			for _ = 1, 12 do
				local rem = (o0 + d) - o
				if rem:Dot(d) <= 0.01 then break end
				local hit = workspace:Raycast(o, rem, rp)
				if not hit then break end
				local p = hit.Instance
				local counts = p.Transparency < 0.95 or p.CanCollide
				local tag = counts and "" or "(invisible, not solid)"
				if cutInfo[p] then
					counts = false
					hullHits += 1
					tag = "(cut mesh's collision hull only; not counted)"
				end
				if counts then nHit += 1 end
				table.insert(hits, ("%s@%.2f,%.2f,%.2f%s"):format(p:GetFullName(), hit.Position.X, hit.Position.Y, hit.Position.Z, tag))
				o = hit.Position + d.Unit * 0.05
			end
			dbg(("NE2|SEETHRU %s CLIENT ray h %.1f lat %.1f -> %s"):format(b.label, h, l, #hits == 0 and "CLEAR" or table.concat(hits, ", ")))
		end
	end
	for _, p in ipairs(cands) do pcall(function() p.CanQuery = oldQ[p] end) end
	dbg(("NE2|SEETHRU %s CLIENT %s (%d visible/solid hit(s) over %d rays; cut meshes' collision hulls not counted; %d hit(s) on a cut mesh's collision hull, not counted; %d part(s) probed)"):format(
		b.label, nHit == 0 and "OPEN" or "STILL", nHit, #b.heights * #b.lats, hullHits, #cands))
end
