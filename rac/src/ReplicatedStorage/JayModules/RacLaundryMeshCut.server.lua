-- Script (RunContext = Client): ReplicatedStorage/JayModules/RacLaundryMeshCut  (Grok Bot, Dec 16 2026)
-- Cuts the laundry entry / vestibule / L-passage out of the visible RAC_Tour MeshParts on each client.
-- Why client: an EditableMesh applied on the server is not replicated to clients (same finding as RacNorthEast2MeshCut),
-- so RacLaundry (server) only publishes ReplicatedStorage.RacLaundryMeshCut (cutout boxes + Target ObjectValues).
-- Pattern copied from the working RacNorthEast2MeshCut:
--   AssetService:CreateEditableMeshAsync(part.MeshContent, { FixedSize = false }) (fallback Content.fromUri(part.MeshId))
--   -> clip triangles against the cutouts in mesh space (mesh local = (world via CFrame) scaled by Size / GetSize(), + GetCenter())
--   -> AssetService:CreateMeshPartAsync(Content.fromObject(em), ...) -> part:ApplyMesh(mp); texture and Size restored.
-- Triangles fully inside a cutout are removed; triangles crossing a cutout edge are split and only the inside piece goes.
-- Output: LAUNDRY|MESHCUT|OK|<name>|removed=<n>|kept=<m>  or  LAUNDRY|MESHCUT|ERR|<name>|<err>
-- No lights, no Neon, no GUI.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local AssetService = game:GetService("AssetService")

local function log(fmt, ...) print("LAUNDRY|MESHCUT|" .. string.format(fmt, ...)) end

local spec = ReplicatedStorage:WaitForChild("RacLaundryMeshCut", 300)
if not spec then
	log("client|no cut spec from the server after 300 s")
	return
end
do
	local t0 = os.clock()
	while not spec:GetAttribute("Ready") and os.clock() - t0 < 60 do task.wait(0.2) end
end

local boxes, targets = {}, {}
for _, c in ipairs(spec:GetChildren()) do
	if c:IsA("Configuration") and c:GetAttribute("Min") and c:GetAttribute("Max") then
		table.insert(boxes, { label = c.Name, mn = c:GetAttribute("Min"), mx = c:GetAttribute("Max") })
	end
end
do
	local want = spec:GetAttribute("Targets") or 0
	local tw = os.clock()
	repeat
		targets = {}
		for _, ov in ipairs(spec:GetChildren()) do
			if ov.Name == "Target" and ov:IsA("ObjectValue") and ov.Value and ov.Value:IsA("MeshPart") then table.insert(targets, ov.Value) end
		end
		if #targets >= want then break end
		task.wait(0.25)
	until os.clock() - tw > 20
	log("client|%d cutout(s)|%d of %d target mesh(es) present on this client", #boxes, #targets, want)
end
if #boxes == 0 or #targets == 0 then return end

---------------------------------------------------------------- triangle clipping (Sutherland-Hodgman), as in RacNorthEast2MeshCut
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

local function cutPart(part)
	-- CreateEditableMeshAsync returns nil (no error) when the client EditableMesh memory budget is full
	-- ("Failed to create EditableMesh that was requested due to reaching memory budget limits"), so retry with waits.
	local em
	local lastErr = "?"
	for attempt = 1, 3 do
		local ok1, r1 = pcall(function() return AssetService:CreateEditableMeshAsync(part.MeshContent, { FixedSize = false }) end)
		if ok1 and r1 then em = r1 break end
		local ok2, r2 = pcall(function() return AssetService:CreateEditableMeshAsync(Content.fromUri(part.MeshId), { FixedSize = false }) end)
		if ok2 and r2 then em = r2 break end
		lastErr = ("attempt %d: MeshContent -> %s | fromUri(%s) -> %s"):format(attempt,
			ok1 and "returned nil (memory budget full?)" or tostring(r1), tostring(part.MeshId),
			ok2 and "returned nil (memory budget full?)" or tostring(r2))
		task.wait(0.75 * attempt)
	end
	if not em then return nil, "CreateEditableMeshAsync failed after 3 tries; " .. lastErr end
	local center, msize = em:GetCenter(), em:GetSize()
	local function sdiv(a, b) return (b > 1e-6) and a / b or 1 end
	local scale = Vector3.new(sdiv(part.Size.X, msize.X), sdiv(part.Size.Y, msize.Y), sdiv(part.Size.Z, msize.Z))
	local cf = part.CFrame
	local function toWorld(l) return cf:PointToWorldSpace((l - center) * scale) end
	-- cutouts are world axis-aligned; the mesh may be rotated, so test in WORLD space per vertex
	local lb = {}
	for _, b in ipairs(boxes) do table.insert(lb, { b = b, removed = 0 }) end
	-- rotated meshes: clipping planes are axis aligned only in world space, so work in world space
	local faces = em:GetFaces()
	local posCache, worldCache = {}, {}
	local function pos(v)
		local p = posCache[v]
		if not p then p = em:GetPosition(v); posCache[v] = p; worldCache[v] = toWorld(p) end
		return p
	end
	local epsA = 1e-7 * math.max(1, msize.Magnitude) ^ 2
	local toAdd, nWhole, nClip = {}, 0, 0
	for i, f in ipairs(faces) do
		if i % 3000 == 0 then task.wait() end
		local vs = em:GetFaceVertices(f)
		if #vs == 3 then
			local a, b2, c = pos(vs[1]), pos(vs[2]), pos(vs[3])
			local wa, wb, wc = worldCache[vs[1]], worldCache[vs[2]], worldCache[vs[3]]
			local tmn, tmx = wa:Min(wb):Min(wc), wa:Max(wb):Max(wc)
			local polys, changed = nil, false
			for _, L in ipairs(lb) do
				local B = L.b
				if tmn.X < B.mx.X and tmx.X > B.mn.X and tmn.Y < B.mx.Y and tmx.Y > B.mn.Y and tmn.Z < B.mx.Z and tmx.Z > B.mn.Z then
					polys = polys or { { { p = a, w = wa, b = Vector3.new(1, 0, 0) }, { p = b2, w = wb, b = Vector3.new(0, 1, 0) }, { p = c, w = wc, b = Vector3.new(0, 0, 1) } } }
					local nextPolys = {}
					for _, poly in ipairs(polys) do
						-- clip in world space using w; keep p (mesh local) in sync via barycentric b
						local wpoly = {}
						for _, v in ipairs(poly) do wpoly[#wpoly + 1] = { p = v.w, b = v.b, lp = v.p } end
						local keptW, remW = clipOut(wpoly, B.mn, B.mx)
						if remW and polyArea(remW) > epsA * scale.X * scale.Y then
							changed = true
							L.removed += 1
							for _, k in ipairs(keptW) do
								local back = {}
								for _, v in ipairs(k) do back[#back + 1] = { p = v.lp, w = v.p, b = v.b } end
								nextPolys[#nextPolys + 1] = back
							end
						else
							nextPolys[#nextPolys + 1] = poly
						end
					end
					polys = nextPolys
				end
			end
			if changed then
				local any = false
				for _, poly in ipairs(polys) do if #poly >= 3 then any = true end end
				if any then nClip += 1 else nWhole += 1 end
				toAdd[#toAdd + 1] = { f = f, polys = polys, orig = { a, b2, c } }
			end
		end
	end
	if #toAdd == 0 then
		em:Destroy()
		return { removed = 0, whole = 0, clipped = 0, added = 0, faces = #faces, lb = lb, baked = "n/a" }
	end
	local added = 0
	for _, item in ipairs(toAdd) do
		local f = item.f
		local oa, ob, oc = item.orig[1], item.orig[2], item.orig[3]
		local function loc(v)
			local w = v.b
			return oa * w.X + ob * w.Y + oc * w.Z
		end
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
				local lp = { loc(tri[1]), loc(tri[2]), loc(tri[3]) }
				local area = ((lp[2] - lp[1]):Cross(lp[3] - lp[1])).Magnitude / 2
				if area > epsA then
					local v1, v2, v3 = em:AddVertex(lp[1]), em:AddVertex(lp[2]), em:AddVertex(lp[3])
					local nf = em:AddTriangle(v1, v2, v3)
					if hasUV then
						local ids = {}
						for q = 1, 3 do local w = tri[q].b; ids[q] = em:AddUV(uv[1] * w.X + uv[2] * w.Y + uv[3] * w.Z) end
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
							ids[q] = em:AddColor(Color3.new(col[1].R * w.X + col[2].R * w.Y + col[3].R * w.Z, col[1].G * w.X + col[2].G * w.Y + col[3].G * w.Z), alp[1] * w.X + alp[2] * w.Y + alp[3] * w.Z)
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
		em:Destroy()
		return nil, ("mesh bounds would change (center %s -> %s, size %s -> %s); not applied"):format(tostring(center), tostring(c2), tostring(msize), tostring(s2))
	end
	local tex = part.TextureContent
	local sizeBefore = part.Size
	-- A MeshPart made from an EditableMesh stays linked to it, so bake into independent content, apply, then free it.
	local baked = false
	local bakeErr = nil
	local appliedBaked = false
	local okBake, bakeResult, bakedContent = pcall(function()
		return AssetService:CreateDataModelContentAsync(Content.fromObject(em))
	end)
	if okBake and bakeResult == Enum.CreateContentResult.Success and bakedContent ~= nil then
		local okMB, mpB = pcall(function()
			return AssetService:CreateMeshPartAsync(bakedContent, { CollisionFidelity = part.CollisionFidelity, RenderFidelity = part.RenderFidelity })
		end)
		if okMB and mpB then
			local okAB, eAB = pcall(function() part:ApplyMesh(mpB) end)
			pcall(function() mpB:Destroy() end)
			if okAB then
				appliedBaked = true
			else
				bakeErr = "baked ApplyMesh failed: " .. tostring(eAB)
			end
		else
			bakeErr = "baked CreateMeshPartAsync failed: " .. tostring(mpB)
		end
	else
		bakeErr = ("bake result %s%s"):format(tostring(bakeResult), okBake and "" or " (pcall error)")
	end
	local okA, eA = true, nil
	if appliedBaked then
		baked = true
		pcall(function() em:Destroy() end)
	else
		-- fall back to the live EditableMesh; keep em alive so the wall can't go blank
		baked = false
		local okM, mp = pcall(function()
			return AssetService:CreateMeshPartAsync(Content.fromObject(em), { CollisionFidelity = part.CollisionFidelity, RenderFidelity = part.RenderFidelity })
		end)
		if not okM or not mp then return nil, ("CreateMeshPartAsync failed: %s | %s"):format(tostring(mp), tostring(bakeErr)) end
		okA, eA = pcall(function() part:ApplyMesh(mp) end)
		pcall(function() mp:Destroy() end)
	end
	if not okA then return nil, "ApplyMesh failed: " .. tostring(eA) end
	pcall(function() part.TextureContent = tex end)
	if part.Size ~= sizeBefore then part.Size = sizeBefore end
	part:SetAttribute("RacLaundryMeshCutClient", true)
	return { removed = #toAdd, whole = nWhole, clipped = nClip, added = added, faces = #faces, lb = lb, baked = baked, bakeErr = bakeErr }
end

-- one at a time, smallest first (each EditableMesh is destroyed before the next is created)
table.sort(targets, function(a, b)
	return a.Size.X * a.Size.Y * a.Size.Z < b.Size.X * b.Size.Y * b.Size.Z
end)
for _, part in ipairs(targets) do
	task.wait(0.25)
	local name = part:GetFullName()
	local ok, info, err = pcall(cutPart, part)
	if not ok then info, err = nil, "script error: " .. tostring(info) end
	if info then
		local bakeNote = ("baked=%s"):format(tostring(info.baked)) .. (info.bakeErr and ("|bake error: " .. info.bakeErr .. " (EditableMesh kept so the wall can't go blank)") or "")
		log("OK|%s|removed=%d|kept=%d|wholly inside %d|clipped %d|triangles added %d|%s", name, info.removed, info.faces - info.removed, info.whole, info.clipped, info.added, bakeNote)
	else
		log("ERR|%s|%s", name, tostring(err))
	end
end
