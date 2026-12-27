-- ModuleScript: ReplicatedStorage/JayModules/RacClosets/MeshCarve  (Grok Bot, Dec 16 2026, rev 5)
-- Shared by the server (RacClosets, dry run only) and the client (RacClosets.ClientCarve, real cut).
-- Why the split: an EditableMesh applied on the SERVER does not replicate. In rev 4.1 the server cut and
-- ApplyMesh'd three whole 111 x 53 stud RAC_Tour chunks, so on Gabe's client those chunks drew nothing at all:
-- the hallway wall round the closets vanished and the closet shells stood in the hallway as dark boxes.
-- Now the server only proves the cut works and publishes the holes; each client cuts its own copy.
local M = {}

M.TAG = "RacClosetCarve"
M.ATTR = "RacClosetHoles"

function M.overlaps(lo, hi, h)
	return hi.X > h.lo.X and lo.X < h.hi.X and hi.Y > h.lo.Y and lo.Y < h.hi.Y and hi.Z > h.lo.Z and lo.Z < h.hi.Z
end

-- Convex polygon clipping (Sutherland-Hodgman). A vertex is { p = world position, w = barycentric weights }.
local AXES = { "X", "Y", "Z" }
local function clip(poly, axis, v, keepAbove)
	local out = {}
	local n = #poly
	for i = 1, n do
		local a, b = poly[i], poly[i % n + 1]
		local da, db = a.p[axis] - v, b.p[axis] - v
		if not keepAbove then da, db = -da, -db end
		if da >= 0 then table.insert(out, a) end
		if (da >= 0) ~= (db >= 0) then
			local t = da / (da - db)
			table.insert(out, { p = a.p:Lerp(b.p, t), w = a.w:Lerp(b.w, t) })
		end
	end
	return out
end
-- poly minus box = up to 6 convex pieces; second result says whether any of poly was inside the box
local function subtractBox(poly, h)
	local pieces, rest = {}, poly
	for _, axis in ipairs(AXES) do
		for _, upper in ipairs({ false, true }) do
			local v = upper and h.hi[axis] or h.lo[axis]
			local outside = clip(rest, axis, v, upper)
			if #outside >= 3 then table.insert(pieces, outside) end
			rest = clip(rest, axis, v, not upper)
			if #rest < 3 then return pieces, false end
		end
	end
	return pieces, true
end
local function polyArea(poly)
	local s = Vector3.zero
	for k = 2, #poly - 1 do s += (poly[k].p - poly[1].p):Cross(poly[k + 1].p - poly[1].p) end
	return s.Magnitude / 2
end

function M.meshBounds(em)
	local mn, mx
	for _, v in ipairs(em:GetVertices()) do
		local q = em:GetPosition(v)
		mn = mn and mn:Min(q) or q
		mx = mx and mx:Max(q) or q
	end
	return mn, mx
end

-- local mesh space -> world space for a MeshPart
local function worldMap(em, mp)
	local mn, mx = M.meshBounds(em)
	if not mn then return nil end
	local ext = mx - mn
	local ctr = (mn + mx) / 2
	local size = mp.Size
	local scale = Vector3.new(ext.X > 1e-6 and size.X / ext.X or 1, ext.Y > 1e-6 and size.Y / ext.Y or 1, ext.Z > 1e-6 and size.Z / ext.Z or 1)
	local cf = mp.CFrame
	return function(q) return cf:PointToWorldSpace((q - ctr) * scale) end, ctr, scale, cf
end

function M.loadMesh(AssetService, mp)
	local ok, res = pcall(function() return AssetService:CreateEditableMeshAsync(mp.MeshContent, { FixedSize = false }) end)
	if ok and res then return res end
	local err = tostring(res)
	ok, res = pcall(function() return AssetService:CreateEditableMeshAsync(Content.fromUri(mp.MeshId), { FixedSize = false }) end)
	if ok and res then return res end
	return nil, "EditableMesh: " .. err .. " / " .. tostring(res)
end

-- Measure the building from its own triangles (the wall meshes are CanQuery=false, so raycasts never see them).
-- opts = { x0, x1, wallZ, hallZ0, hallZ1, y0 } ; adds area-weighted samples into acc.
function M.measure(em, mp, opts, acc)
	local toWorld = worldMap(em, mp)
	if not toWorld then return end
	acc.wall = acc.wall or {}
	acc.ceil = acc.ceil or {}
	for _, f in ipairs(em:GetFaces()) do
		local vs = em:GetFaceVertices(f)
		if vs and #vs == 3 then
			local p1, p2, p3 = toWorld(em:GetPosition(vs[1])), toWorld(em:GetPosition(vs[2])), toWorld(em:GetPosition(vs[3]))
			local cr = (p2 - p1):Cross(p3 - p1)
			local area = cr.Magnitude / 2
			if area > 1e-4 then
				local n = cr.Unit
				local lo, hi = p1:Min(p2):Min(p3), p1:Max(p2):Max(p3)
				local c = (p1 + p2 + p3) / 3
				if math.abs(n.Z) > 0.95 and hi.X > opts.x0 and lo.X < opts.x1 and hi.Y > opts.y0 + 1 and lo.Y < opts.y0 + 6
					and math.abs(c.Z - opts.wallZ) < 1.0 then
					local k = math.floor(c.Z * 50 + 0.5) / 50
					acc.wall[k] = (acc.wall[k] or 0) + area
				elseif math.abs(n.Y) > 0.95 and c.Y > opts.y0 + 7.2 and c.Y < opts.y0 + 13 and hi.X > opts.x0 and lo.X < opts.x1
					and hi.Z > opts.hallZ0 and lo.Z < opts.hallZ1 then
					local k = math.floor(c.Y * 20 + 0.5) / 20
					acc.ceil[k] = (acc.ceil[k] or 0) + area
				end
			end
		end
	end
end
-- wall face = heaviest Z bin; ceiling = lowest Y bin carrying at least minArea
function M.summarize(acc, minArea)
	local wz, wa = nil, 0
	for k, a in pairs(acc.wall or {}) do if a > wa then wz, wa = k, a end end
	local cy
	for k, a in pairs(acc.ceil or {}) do if a >= minArea and (not cy or k < cy) then cy = k end end
	return wz, wa, cy
end

-- Cut the holes out of a MeshPart's own triangles (em already loaded).
-- apply=false: dry run (server) - the cut is computed on em, nothing is applied, em is destroyed.
-- Returns true, info | "untouched" | nil, err ; plus em when applied through the linked (unbaked) path only - keep
-- that one referenced while the part lives. A baked cut returns em = nil because the EditableMesh was released.
function M.carveWith(AssetService, em, mp, list, apply)
	local toWorld, ctr, scale, cf = worldMap(em, mp)
	if not toWorld then em:Destroy(); return nil, "empty mesh" end
	local removed, added, n = 0, 0, 0
	local W1, W2, W3 = Vector3.new(1, 0, 0), Vector3.new(0, 1, 0), Vector3.new(0, 0, 1)
	for _, f in ipairs(em:GetFaces()) do
		n += 1
		if n % 20000 == 0 then task.wait() end
		local vs = em:GetFaceVertices(f)
		if vs and #vs == 3 then
			local l1, l2, l3 = em:GetPosition(vs[1]), em:GetPosition(vs[2]), em:GetPosition(vs[3])
			local p1, p2, p3 = toWorld(l1), toWorld(l2), toWorld(l3)
			local lo, hi = p1:Min(p2):Min(p3), p1:Max(p2):Max(p3)
			local near = {}
			for _, h in ipairs(list) do if M.overlaps(lo, hi, h) then table.insert(near, h) end end
			if #near > 0 then
				local polys = { { { p = p1, w = W1 }, { p = p2, w = W2 }, { p = p3, w = W3 } } }
				local touched = false
				for _, h in ipairs(near) do
					local nextPolys = {}
					for _, poly in ipairs(polys) do
						local pieces, hit = subtractBox(poly, h)
						if hit then
							touched = true
							for _, pc in ipairs(pieces) do table.insert(nextPolys, pc) end
						else
							table.insert(nextPolys, poly)
						end
					end
					polys = nextPolys
				end
				if touched then
					local uv, nm, col = nil, nil, nil
					pcall(function()
						local ids = em:GetFaceUVs(f)
						if ids and #ids == 3 then uv = { em:GetUV(ids[1]), em:GetUV(ids[2]), em:GetUV(ids[3]) } end
					end)
					pcall(function()
						local ids = em:GetFaceNormals(f)
						if ids and #ids == 3 then nm = { em:GetNormal(ids[1]), em:GetNormal(ids[2]), em:GetNormal(ids[3]) } end
					end)
					pcall(function()
						local ids = em:GetFaceColors(f)
						if ids and #ids == 3 then
							col = {}
							for k = 1, 3 do col[k] = { em:GetColor(ids[k]), em:GetColorAlpha(ids[k]) } end
						end
					end)
					em:RemoveFace(f)
					removed += 1
					for _, poly in ipairs(polys) do
						if #poly >= 3 and polyArea(poly) > 1e-6 then
							for k = 2, #poly - 1 do
								local tri = { poly[1], poly[k], poly[k + 1] }
								local vid = {}
								for m = 1, 3 do
									local w = tri[m].w
									vid[m] = em:AddVertex(l1 * w.X + l2 * w.Y + l3 * w.Z)
								end
								local nf = em:AddTriangle(vid[1], vid[2], vid[3])
								added += 1
								if uv then
									local ids = {}
									for m = 1, 3 do
										local w = tri[m].w
										ids[m] = em:AddUV(uv[1] * w.X + uv[2] * w.Y + uv[3] * w.Z)
									end
									pcall(function() em:SetFaceUVs(nf, ids) end)
								end
								if nm then
									local ids = {}
									for m = 1, 3 do
										local w = tri[m].w
										local v = nm[1] * w.X + nm[2] * w.Y + nm[3] * w.Z
										ids[m] = em:AddNormal(v.Magnitude > 1e-6 and v.Unit or nm[1])
									end
									pcall(function() em:SetFaceNormals(nf, ids) end)
								end
								if col then
									local ids = {}
									for m = 1, 3 do
										local w = tri[m].w
										local c1, c2, c3 = col[1][1], col[2][1], col[3][1]
										local c = Color3.new(c1.R * w.X + c2.R * w.Y + c3.R * w.Z, c1.G * w.X + c2.G * w.Y + c3.G * w.Z,
											c1.B * w.X + c2.B * w.Y + c3.B * w.Z)
										ids[m] = em:AddColor(c, col[1][2] * w.X + col[2][2] * w.Y + col[3][2] * w.Z)
									end
									pcall(function() em:SetFaceColors(nf, ids) end)
								end
							end
						end
					end
				end
			end
		end
	end
	local info = string.format("%d faces, %d triangles removed, %d clipped pieces added", n, removed, added)
	if removed == 0 then em:Destroy(); return "untouched" end
	if not apply then em:Destroy(); return true, info end
	em:RemoveUnused()
	local mn2, mx2 = M.meshBounds(em)
	-- wall-fix (Dec 16 2026 ~11:15 PM PT): a MeshPart made with CreateMeshPartAsync(Content.fromObject(em)) stays LINKED
	-- to em, so em had to be kept alive forever or the cut chunk could go blank. Three kept 111 x 53 stud closet chunks
	-- (plus the other RAC mesh cuts) filled the client EditableMesh memory budget, and in Gabe's Play test the third
	-- closet chunk (s4) failed with "EditableMesh: nil / nil" -> its wall stayed across the doorways he opened.
	-- Now the cut is baked into independent content first (CreateDataModelContentAsync, same as RacLaundryMeshCut /
	-- RacNorthEast2MeshCut), applied, and em is destroyed right away. Only if baking is unavailable is the old linked
	-- path used, and then em is still returned so the caller keeps it referenced.
	local _, tex = pcall(function() return mp.TextureContent end)
	local fidelity = {
		CollisionFidelity = mp.CanCollide and mp.CollisionFidelity or Enum.CollisionFidelity.Box,
		RenderFidelity = mp.RenderFidelity }
	local baked, applied, bakeErr = false, false, nil
	local okBake, b1, b2 = pcall(function()
		return AssetService:CreateDataModelContentAsync(Content.fromObject(em))
	end)
	local bakedContent = nil
	if okBake and b1 == Enum.CreateContentResult.Success and b2 ~= nil then
		bakedContent = b2
	elseif okBake and typeof(b1) == "Content" then
		bakedContent = b1 -- in case the call returns the Content directly
	end
	if bakedContent ~= nil then
		local okMB, mpB = pcall(function() return AssetService:CreateMeshPartAsync(bakedContent, fidelity) end)
		if okMB and mpB then
			local okAB, eAB = pcall(function() mp:ApplyMesh(mpB) end)
			pcall(function() mpB:Destroy() end)
			if okAB then baked, applied = true, true else bakeErr = "baked ApplyMesh: " .. tostring(eAB) end
		else
			bakeErr = "baked CreateMeshPartAsync: " .. tostring(mpB)
		end
	else
		bakeErr = "bake result " .. tostring(b1)
	end
	if not applied then
		local ok2, newMp = pcall(function()
			return AssetService:CreateMeshPartAsync(Content.fromObject(em), fidelity)
		end)
		if not ok2 or not newMp then em:Destroy(); return nil, "CreateMeshPartAsync: " .. tostring(newMp) .. " | " .. tostring(bakeErr) end
		local ok3, e3 = pcall(function() mp:ApplyMesh(newMp) end)
		newMp:Destroy()
		if not ok3 then em:Destroy(); return nil, "ApplyMesh: " .. tostring(e3) end
	end
	if tex ~= nil then pcall(function() mp.TextureContent = tex end) end
	-- keep the mesh exactly where it was even if its bounds changed
	if mn2 then
		mp.Size = (mx2 - mn2) * scale
		mp.CFrame = cf * CFrame.new(((mn2 + mx2) / 2 - ctr) * scale)
	end
	if baked then
		pcall(function() em:Destroy() end)
		return true, info .. ", baked (EditableMesh released)", nil
	end
	return true, info .. ", kept live (not baked: " .. tostring(bakeErr) .. ")", em
end

-- load + cut; never throws
function M.carveMesh(AssetService, mp, list, apply)
	local em, err = M.loadMesh(AssetService, mp)
	if not em then return nil, err end
	local ok, a, b, c = pcall(M.carveWith, AssetService, em, mp, list, apply)
	if ok then return a, b, c end
	pcall(function() em:Destroy() end)
	return nil, "EditableMesh: " .. tostring(a)
end

-- holes <-> attribute string "door,kind,x0,y0,z0,x1,y1,z1;..."
function M.encode(list)
	local out = {}
	for _, h in ipairs(list) do
		table.insert(out, string.format("%d,%s,%.3f,%.3f,%.3f,%.3f,%.3f,%.3f", h.door or 0, h.kind or "box",
			h.lo.X, h.lo.Y, h.lo.Z, h.hi.X, h.hi.Y, h.hi.Z))
	end
	return table.concat(out, ";")
end
function M.decode(s)
	local list = {}
	for item in string.gmatch(s, "[^;]+") do
		local f = string.split(item, ",")
		if #f == 8 then
			local v = {}
			for i = 3, 8 do v[i] = tonumber(f[i]) end
			if v[3] and v[4] and v[5] and v[6] and v[7] and v[8] then
				table.insert(list, { door = tonumber(f[1]), kind = f[2], lo = Vector3.new(v[3], v[4], v[5]), hi = Vector3.new(v[6], v[7], v[8]) })
			end
		end
	end
	return list
end

return M
