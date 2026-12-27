-- RacBasementClient (Script, RunContext = Client via RacBasementClient.meta.json)  -- Grok Bot "RAC builder", Dec 16 2026
-- Runs on every client from ReplicatedStorage.JayModules.RacBasement.
--   1. Cuts the basement doorway (and the hollow behind it) out of this client's copy of the RAC_Tour mesh that draws the
--      white block (left_stairs__s3__c0) with EditableMesh (Gabe turned on "Allow Mesh / Image APIs" at 8:14 PM).
--      An EditableMesh edit on the server is not replicated, so every client does its own cut. Only triangles inside
--      the three boxes below are removed (pieces outside are kept with interpolated UVs/normals/colours).
--      If Roblox refuses (asset ownership, memory budget, ...), it logs RACBASEMENT|MESHCUT|FAILED|<reason>, hides that
--      chunk on this client only (LocalTransparencyModifier) and shows Workspace.RacBasement.FallbackShell instead.
--   2. RatMan (rb2, replaced Mannequin_Watcher) turns to face you whenever you are not looking at it (this client only),
--      until RacBasement.RatMan attribute Triggered == true or its BoolValue "Triggered" is true.
--   3. rb3: MISSING poster: draws the embedded flyer pixels into an EditableImage on the poster (once).
-- No lights, no GUIs, no Lighting changes.

local AssetService = game:GetService("AssetService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local function log(fmt, ...)
	print("RACBASEMENT|" .. string.format(fmt, ...))
end

---------------------------------------------------------------- cut boxes (world space; must match init.server.lua)
local BOXES = {
	{ label = "doorway", mn = Vector3.new(-28.7, 0.02, 38.5), mx = Vector3.new(-27.6, 6.8, 41.5) },
	{ label = "tunnel", mn = Vector3.new(-35.4, 0.02, 38.0), mx = Vector3.new(-28.33, 7.6, 41.8) },
	{ label = "shaft", mn = Vector3.new(-47.0, -1.0, 38.0), mx = Vector3.new(-35.4, 7.8, 45.9) },
}
local HUGE = Vector3.new(math.huge, math.huge, math.huge)
local keptEditableMesh = nil -- rb1

local function worldAABB(part)
	local cf, s = part.CFrame, part.Size / 2
	local r = cf.RightVector * s.X
	local u = cf.UpVector * s.Y
	local l = cf.LookVector * s.Z
	local h = Vector3.new(math.abs(r.X) + math.abs(u.X) + math.abs(l.X), math.abs(r.Y) + math.abs(u.Y) + math.abs(l.Y), math.abs(r.Z) + math.abs(u.Z) + math.abs(l.Z))
	return cf.Position - h, cf.Position + h
end
local function overlaps(amn, amx, bmn, bmx)
	return amn.X < bmx.X and amx.X > bmn.X and amn.Y < bmx.Y and amx.Y > bmn.Y and amn.Z < bmx.Z and amx.Z > bmn.Z
end

---------------------------------------------------------------- triangle clipping (Sutherland-Hodgman; same method as RacNorthEast2MeshCut)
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

local function cutPart(part, bxs)
	local em
	local ok1, r1 = pcall(function() return AssetService:CreateEditableMeshAsync(part.MeshContent, { FixedSize = false }) end)
	if ok1 and r1 then
		em = r1
	else
		local ok2, r2 = pcall(function() return AssetService:CreateEditableMeshAsync(Content.fromUri(part.MeshId), { FixedSize = false }) end)
		if ok2 and r2 then
			em = r2
		else
			return nil, ("CreateEditableMeshAsync failed: %s / %s"):format(tostring(r1), tostring(r2))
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
	local toAdd = {}
	for i, f in ipairs(faces) do
		if i % 3000 == 0 then task.wait() end
		local vs = em:GetFaceVertices(f)
		if #vs == 3 then
			local a, b2, c = pos(vs[1]), pos(vs[2]), pos(vs[3])
			local tmn, tmx = a:Min(b2):Min(c), a:Max(b2):Max(c)
			local polys, changed = nil, false
			for _, L in ipairs(lb) do
				if overlaps(tmn, tmx, L.mn, L.mx) then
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
			if changed then toAdd[#toAdd + 1] = { f = f, polys = polys } end
		end
	end
	if #toAdd == 0 then
		em:Destroy()
		return { removed = 0, added = 0, faces = #faces, lb = lb, msize = msize, released = true }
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
						pcall(function() em:SetFaceUVs(nf, ids) end)
					end
					if hasN then
						local ids = {}
						for q = 1, 3 do
							local w = tri[q].b
							local nrm = nn[1] * w.X + nn[2] * w.Y + nn[3] * w.Z
							if nrm.Magnitude > 1e-6 then nrm = nrm.Unit end
							ids[q] = em:AddNormal(nrm)
						end
						pcall(function() em:SetFaceNormals(nf, ids) end)
					end
					if hasC then
						local ids = {}
						for q = 1, 3 do
							local w = tri[q].b
							local cc = Color3.new(col[1].R * w.X + col[2].R * w.Y + col[3].R * w.Z, col[1].G * w.X + col[2].G * w.Y + col[3].G * w.Z, col[1].B * w.X + col[2].B * w.Y + col[3].B * w.Z)
							ids[q] = em:AddColor(cc, alp[1] * w.X + alp[2] * w.Y + alp[3] * w.Z)
						end
						pcall(function() em:SetFaceColors(nf, ids) end)
					end
					added += 1
				end
			end
		end
	end
	for _, item in ipairs(toAdd) do em:RemoveFace(item.f) end
	-- no RemoveUnused: every original vertex stays, so the mesh bounds (and its placement) cannot change
	local c2, s2 = em:GetCenter(), em:GetSize()
	local tol = 0.002 * math.max(1, msize.Magnitude)
	if (c2 - center).Magnitude > tol or (s2 - msize).Magnitude > tol then
		return nil, ("mesh bounds would change (size %s -> %s); not applied"):format(tostring(msize), tostring(s2))
	end
	local tex = part.TextureContent
	local sizeBefore, cfBefore = part.Size, part.CFrame
	local okM, mp = pcall(function()
		return AssetService:CreateMeshPartAsync(Content.fromObject(em), { CollisionFidelity = Enum.CollisionFidelity.Box, RenderFidelity = part.RenderFidelity })
	end)
	if not okM or not mp then return nil, "CreateMeshPartAsync failed: " .. tostring(mp) end
	local okA, eA = pcall(function() part:ApplyMesh(mp) end)
	if not okA then return nil, "ApplyMesh failed: " .. tostring(eA) end
	pcall(function() part.TextureContent = tex end)
	if part.Size ~= sizeBefore then part.Size = sizeBefore end
	if part.CFrame ~= cfBefore then part.CFrame = cfBefore end
	part:SetAttribute("RacBasementMeshCut", true)
	-- rb1: keep this one EditableMesh. Roblox docs: "Instances that reference Editable* objects when Destroy is called
	-- will fallback to default / empty data", and the MeshPart made by CreateMeshPartAsync + ApplyMesh references it.
	-- (The documented release is CreateDataModelContentAsync first, then Destroy; not used here.)
	return { removed = #toAdd, added = added, faces = #faces, lb = lb, msize = msize, em = em }
end

---------------------------------------------------------------- run the cut
local function showFallback(chunk, reason)
	log("MESHCUT|FAILED|%s|%s", chunk and chunk:GetFullName() or "?", tostring(reason))
	local rb = workspace:WaitForChild("RacBasement", 120)
	local shell = rb and rb:WaitForChild("FallbackShell", 30)
	if chunk and chunk.Name == "left_stairs__s3__c0" and shell then
		chunk.LocalTransparencyModifier = 1
		local n = 0
		for _, p in ipairs(shell:GetChildren()) do
			if p:IsA("BasePart") then
				p.Transparency = 0
				n += 1
			end
		end
		log("FALLBACK|%s hidden on this client|FallbackShell shown (%d parts)", chunk:GetFullName(), n)
	else
		log("FALLBACK|not applied to %s (no shell for this chunk); the doorway may still look closed", chunk and chunk:GetFullName() or "?")
	end
end

task.spawn(function()
	local rac = workspace:WaitForChild("RAC_Tour", 120)
	local ls = rac and rac:WaitForChild("left_stairs_12#2436", 60)
	local s3 = ls and ls:WaitForChild("left_stairs__s3__c0", 60)
	if not rac then
		log("MESHCUT|FAILED|RAC_Tour not found on the client")
		return
	end
	task.wait(1)
	-- rb1: only the chunk that draws the white block face is ever cut (never trash cans or anything else)
	local targets = {}
	if s3 and s3:IsA("MeshPart") and s3.Name == "left_stairs__s3__c0" and s3.Parent == ls and ls.Parent == rac then
		table.insert(targets, { part = s3, boxes = BOXES })
	else
		log("MESHCUT|note|Workspace.RAC_Tour.left_stairs_12#2436.left_stairs__s3__c0 not found on this client; nothing cut")
	end
	log("MESHCUT|targets %d", #targets)
	local total = 0
	for _, t in ipairs(targets) do
		local t0 = os.clock()
		local ok, info, err = pcall(cutPart, t.part, t.boxes)
		if not ok then info, err = nil, "script error: " .. tostring(info) end
		if info then
			local per = {}
			for _, L in ipairs(info.lb) do
				table.insert(per, L.removed > 0 and ("%s %d (x %.2f..%.2f y %.2f..%.2f z %.2f..%.2f)"):format(L.b.label, L.removed, L.rmin.X, L.rmax.X, L.rmin.Y, L.rmax.Y, L.rmin.Z, L.rmax.Z) or (L.b.label .. " 0"))
			end
			total += info.removed
			log("MESHCUT|OK|tris removed %d|added %d|of %d|%s|%.1fs|%s", info.removed, info.added, info.faces, t.part:GetFullName(), os.clock() - t0, table.concat(per, "; "))
			if info.em then
				keptEditableMesh = info.em -- referenced so it is never garbage-collected while the cut mesh shows
				log("MESHCUT|budget kept|1 EditableMesh kept (the cut %s references it; destroying it could empty the mesh)", t.part.Name)
			else
				log("MESHCUT|budget released|nothing was cut, EditableMesh destroyed")
			end
		else
			showFallback(t.part, err)
		end
	end
	log("MESHCUT|client done|%d triangle(s) removed across %d chunk(s)", total, #targets)
end)

---------------------------------------------------------------- the watcher: RatMan turns toward you when you look away (rb2; was Mannequin_Watcher)
task.spawn(function()
	local rb = workspace:WaitForChild("RacBasement", 180)
	local m = rb and rb:WaitForChild("RatMan", 60)
	if not m or not m:IsA("Model") then
		log("CLIENT|RatMan not found; turner off")
		return
	end
	local props = rb:FindFirstChild("Props")
	local oldWatcher = props and props:FindFirstChild("Mannequin_Watcher")
	if oldWatcher then oldWatcher:Destroy() end -- server removes it too; this is only a safety net on this client
	local rootPart = m:WaitForChild("RatManRoot", 30)
	local player = Players.LocalPlayer
	local function triggered()
		-- ratman1 (duo): stop only for the local player who triggered RatMan. The model's global
		-- Triggered attribute / BoolValue are still set (kept for compatibility) but are set for everyone,
		-- so they are no longer read here. Player attribute RacRatManTriggered is set by RacBasementScares.
		return player ~= nil and player:GetAttribute("RacRatManTriggered") == true
	end
	log("CLIENT|RatMan turner armed")
	while m.Parent do
		task.wait(0.5)
		if triggered() then
			log("CLIENT|RatMan Triggered; turner stopped")
			break
		end
		local char = player.Character
		local hrp = char and char:FindFirstChild("HumanoidRootPart")
		local cam = workspace.CurrentCamera
		if hrp and cam and hrp.Position.Y < -8 and rootPart and rootPart:IsDescendantOf(m) then
			local pivot = m:GetPivot()
			local pos = pivot.Position
			local flat = Vector3.new(hrp.Position.X, pos.Y, hrp.Position.Z)
			if (flat - pos).Magnitude < 50 and (flat - pos).Magnitude > 2 then
				local toM = (pos - cam.CFrame.Position)
				local looking = toM.Magnitude > 0 and cam.CFrame.LookVector:Dot(toM.Unit) > 0.35
				if not looking then
					m:PivotTo(CFrame.lookAt(pos, flat))
				end
			end
		end
	end
end)

---------------------------------------------------------------- client-side sound check (log only)
task.spawn(function()
	local rb = workspace:WaitForChild("RacBasement", 180)
	local snds = rb and rb:WaitForChild("Sounds", 30)
	if not snds then return end
	task.wait(12)
	local bad = {}
	for _, d in ipairs(snds:GetDescendants()) do
		if d:IsA("Sound") and not d.IsLoaded then table.insert(bad, d.Name .. " " .. d.SoundId) end
	end
	log("CLIENT|sounds %s", #bad == 0 and "all loaded" or ("NOT loaded: " .. table.concat(bad, ", ")))
end)
---------------------------------------------------------------- rb3: MISSING poster image (drawn once on this client)
-- The server builds Workspace.RacBasement.MissingPoster (paper + SurfaceGui "PosterGui" > ImageLabel "PosterImage",
-- LightInfluence 1). The pixels are embedded in the sibling ModuleScript MissingPosterPixels (192x256 RGB8, base64).
-- EditableImages made on the server do not show on clients, so each client decodes them once into one EditableImage and
-- assigns it to the ImageLabel with Content.fromObject. If anything fails it logs RACBASEMENT|POSTER|CLIENT|FAILED and the
-- paper stays plain.
task.spawn(function()
	local t0 = os.clock()
	local ok, err = pcall(function()
		local rb = workspace:WaitForChild("RacBasement", 180)
		local pm = rb and rb:WaitForChild("MissingPoster", 60)
		if not pm then error("MissingPoster not found") end
		local paper = pm:WaitForChild("PosterPaper", 30)
		local gui = paper and paper:WaitForChild("PosterGui", 30)
		local img = gui and gui:WaitForChild("PosterImage", 30)
		if not img then error("PosterImage not found") end
		local mod = script.Parent:WaitForChild("MissingPosterPixels", 30)
		if not mod then error("MissingPosterPixels module not found") end
		local px = require(mod)
		local w, h, data = px.Width, px.Height, px.Data

		-- base64 decode
		local lut = table.create(256, -1)
		local chars = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
		for i = 1, #chars do
			lut[string.byte(chars, i)] = i - 1
		end
		local n = #data
		local rgb = buffer.create(math.floor(n / 4) * 3 + 3)
		local o = 0
		local i = 1
		while i <= n do
			local a = lut[string.byte(data, i)]
			local b = lut[string.byte(data, i + 1)]
			local c = lut[string.byte(data, i + 2)]
			local d = lut[string.byte(data, i + 3)]
			if not a or not b or a < 0 or b < 0 then break end
			buffer.writeu8(rgb, o, bit32.bor(bit32.lshift(a, 2), bit32.rshift(b, 4)))
			o += 1
			if c and c >= 0 then
				buffer.writeu8(rgb, o, bit32.band(bit32.bor(bit32.lshift(b, 4), bit32.rshift(c, 2)), 255))
				o += 1
				if d and d >= 0 then
					buffer.writeu8(rgb, o, bit32.band(bit32.bor(bit32.lshift(c, 6), d), 255))
					o += 1
				end
			end
			i += 4
		end
		if o ~= w * h * 3 then
			error(("decoded %d bytes, expected %d"):format(o, w * h * 3))
		end
		local rgba = buffer.create(w * h * 4)
		for k = 0, w * h - 1 do
			buffer.writeu8(rgba, k * 4, buffer.readu8(rgb, k * 3))
			buffer.writeu8(rgba, k * 4 + 1, buffer.readu8(rgb, k * 3 + 1))
			buffer.writeu8(rgba, k * 4 + 2, buffer.readu8(rgb, k * 3 + 2))
			buffer.writeu8(rgba, k * 4 + 3, 255)
		end
		rgb = nil
		local ei = AssetService:CreateEditableImage({ Size = Vector2.new(w, h) })
		if not ei then error("CreateEditableImage returned nil (memory budget?)") end
		ei:WritePixelsBuffer(Vector2.zero, Vector2.new(w, h), rgba)
		img.ImageContent = Content.fromObject(ei)
		local pos = paper.Position
		log("POSTER|CLIENT|drawn|%dx%d EditableImage on %s|paper at %.2f,%.2f,%.2f|LightInfluence %s|%.2fs",
			w, h, img:GetFullName(), pos.X, pos.Y, pos.Z, tostring(gui.LightInfluence), os.clock() - t0)
	end)
	if not ok then
		log("POSTER|CLIENT|FAILED|%s", tostring(err))
	end
end)
