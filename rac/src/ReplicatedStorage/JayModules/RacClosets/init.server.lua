-- static (Grok Bot, Dec 17 2026; Gabe: "make it so that all of your changes are actually in the files of the game and dont
--   just happen whenever the game starts so that i can adjust them when im flying around"): the closets ship in the place
--   as Workspace.RacClosets (jay-rojo/src/Workspace/RacClosets.rbxmx, synced by Rojo). When it is there this script ADOPTS
--   it: each Closet<i>.RacHallClosetLeaf (+ its lever and any other part in that folder) is hinged where it stands, the
--   prompt stays on RacHallClosetPromptAnchor, Shell and HallFace are kept as placed, and Pickup_Bennet is put on the
--   BennetSpot of the closet it picks. Delete the folder (or Config.UseStaticModel = false) to build from Config again.
--   Still done at Play time by necessity: the wall-mesh cut (server dry-run + ClientCarve), collision opening, Stephanie
--   line-up and the random Bennet closet.
-- Bennet spawn (Grok Bot, Dec 16 2026 ~9:25 PM PT): after everything else, Workspace.JayPickups.Pickup_Bennet is moved
-- onto the floor of closet 1 or closet 2 (random, never Stephanie's closet 3). Backup: backups\bennett-closet-spawn\
-- rev 5 "flush wall" (Grok Bot, Dec 16 2026 ~9:15 PM PT). Gabe's 8:52 PM Play test of rev 4.1 with Allow Mesh / Image
--   APIs ON: RACCLOSET|CARVE|mesh ok x3 (s8, s11, s4) and all three doors opened, but his screenshot showed three dark
--   boxes with orange doors standing out in the hallway. Cause: the cut was done with EditableMesh + ApplyMesh on the
--   SERVER, and server EditableMesh edits do not replicate - on the client those three 111 x 53 stud RAC_Tour chunks drew
--   nothing, so the hallway wall vanished round the closet shells. rev 5:
--   * the server only dry-runs the cut (proves it, measures the wall) and tags each mesh with the holes; the new
--     RacClosets.ClientCarve (RunContext Client) cuts every client's own copy. Shared code: RacClosets.MeshCarve.
--   * a flush off-white drywall surround (piers + headers + rubber cove base) seals the hallway face of all three closets
--     even if a mesh is missing; doors are pale honey-blonde wood in thin taupe metal frames with silver levers,
--     identical on all three, set inside the doorway (nothing sticks out but the frame lip and the lever).
--   Backup of rev 4.1: C:\Users\gabea\Documents\Jay\backups\RacClosets-rev41-before-rev5\
-- rev 4.1 "diagnose" (Grok Bot, Dec 16 2026 ~8:20 PM PT). Gabe's 8:02 PM Play test of rev 4 (Studio log):
--   RACCLOSET|BLOCKED|EditableMesh|EditableMesh is not accessible ... ; NON_MANIFOLD_MESH_PART_ERROR for Subtraction;
--   RACCLOSET|DONE|door 1 SEALED|door 2 SEALED|door 3 SEALED. The only visible pieces over the doorways are four
--   111 x 53 stud RAC_Tour chunks (stairs_and_restrooms_lightmap__s4/s6/s8/s11__c0), so hiding them is not an option.
--   Only change: each prompt press now logs RACCLOSET|OPEN|<door>|<empty/STEPHANIE>|<player> so door use is provable.
--   Backup of rev 4: C:\Users\gabea\Documents\Jay\backups\RacClosets-rev4-before-rev5\
-- rev 4 "lock-in" (Grok Bot, Dec 16 2026 ~7:45 PM PT). Gabe's 7:33 PM Play test of rev 3 (Studio log):
--   Error: EditableMesh is not accessible. Go to the Security Tab in Experience Settings to enable this API.
--   Script 'ReplicatedStorage.JayModules.RacClosets', Line 405 - function meshBounds / Line 422 carveMesh / Line 616
-- That error was uncaught, so rev 3 died in the carve step: the prompts were never connected (doors did not open),
-- Stephanie's own door was never hidden (it z-fought the wood leaf on door 3) and no wall was cut.
-- rev 4: doors + prompts + Stephanie are wired FIRST, every later step is pcall-guarded, a wall piece that Roblox
-- refuses to cut leaves that closet sealed (no walk-through-a-wall, no shell hidden in the wall), and the exact
-- blocker is printed as RACCLOSET|BLOCKED|... plus a yellow warning with the one setting to flip.
-- Backup of rev 3: C:\Users\gabea\Documents\Jay\backups\RacClosets-rev3-before-fix\
-- rev 3 "carve" (Grok Bot, Dec 16 2026 ~7:30 PM PT). Gabe 7:20 PM: the doors work but there is still a wall behind them;
-- the player must be able to walk into closets 1 and 2 and Stephanie must be visible coming out of 3. The building's
-- wall mesh is CanQuery=false (that is why rev 2 logged WALL|nothing), so the cut now finds every visible piece by its
-- bounds, cuts the doorway + closet volume out of it, builds a dark empty closet shell in each one and opens collision.
-- Backup of rev 2: C:\Users\gabea\Documents\Jay\backups\RacClosets-rev2-before-carve\
-- Script (RunContext = Server): ReplicatedStorage/JayModules/RacClosets  (Grok Bot, Dec 16 2026, rev 2 "hallway doors")
-- Makes the three existing honey-wood doors in the north wall of Lynn Gym Hallway 1 (under Women's Restroom (East))
-- open. Two closets are empty for now; the third hides Stephanie, whose own door is hidden so the three hallway
-- doors are the only thing the player sees. All three use the same prompt, hinge, angle and timing.
-- Nothing is built inside the restroom, nothing is destroyed, no lights / Neon / GUIs are added.
-- Output lines start with "RACCLOSET|" (paste them back if a door needs nudging). Rollback: Config.Enabled = false.

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local CollectionService = game:GetService("CollectionService")

local C = require(script:WaitForChild("Config"))
local Carve = require(script:WaitForChild("MeshCarve"))
if not C.Enabled then
	print("RACCLOSET|disabled")
	return
end
if workspace:GetAttribute("RacClosetsStarted") then return end
workspace:SetAttribute("RacClosetsStarted", true)

local TAG = "RacCloset"
local function log(fmt, ...) print("RACCLOSET|" .. string.format(fmt, ...)) end

-- Every step after the doors runs guarded: one failure is logged and can never stop the doors working.
local function phase(name, fn)
	local ok, err = xpcall(fn, debug.traceback)
	if not ok then
		local msg = string.gsub(tostring(err), "\n", " / ")
		log("ERROR|%s|%s", name, msg)
		warn("[RacClosets] " .. name .. " failed: " .. tostring(err))
	end
	return ok
end

local old = workspace:FindFirstChild("RacClosets")
-- static: adopt the closets that ship in the place (Studio edits are kept); otherwise build them from Config
local STATIC = old ~= nil and C.UseStaticModel ~= false and old:FindFirstChild("Closet1") ~= nil
local root
if STATIC then
	root = old
	for _, c in ipairs(root:GetChildren()) do
		if c.Name == "RacHallClosetCollider" then c:Destroy() end -- runtime-only collision pieces
	end
else
	if old then old:Destroy() end
	root = Instance.new("Folder")
	root.Name = "RacClosets"
	root.Parent = workspace
end

-- Let the building scripts (RacFloor1 etc.) finish moving and parking things first.
local waited = os.clock()
while not workspace:GetAttribute("RacFloor1Ready") and os.clock() - waited < 20 do task.wait(0.25) end
task.wait(1)

local stephanie = workspace:WaitForChild(C.StephanieName, 20)
if not stephanie then log("WARN|Workspace[%q] not found; door %d will be an empty closet", C.StephanieName, C.StephanieDoor) end

---------------------------------------------------------------- helpers
local function aabb(p)
	local cf, s = p.CFrame, p.Size
	local r, u, l = cf.RightVector, cf.UpVector, cf.LookVector
	local h = Vector3.new(
		math.abs(r.X) * s.X + math.abs(u.X) * s.Y + math.abs(l.X) * s.Z,
		math.abs(r.Y) * s.X + math.abs(u.Y) * s.Y + math.abs(l.Y) * s.Z,
		math.abs(r.Z) * s.X + math.abs(u.Z) * s.Y + math.abs(l.Z) * s.Z
	) / 2
	return cf.Position - h, cf.Position + h
end

local function excluded(inst)
	if inst:IsDescendantOf(root) then return true end
	if stephanie and inst:IsDescendantOf(stephanie) then return true end
	for _, pl in ipairs(Players:GetPlayers()) do
		if pl.Character and inst:IsDescendantOf(pl.Character) then return true end
	end
	return false
end

local function isCollider(p)
	if not p.CanCollide then return false end
	if p.Transparency >= 0.95 then return true end
	local col = p:FindFirstAncestor("_Collision")
	return col ~= nil
end

local function baseExclude()
	local ex = { root }
	if stephanie then table.insert(ex, stephanie) end
	for _, pl in ipairs(Players:GetPlayers()) do
		if pl.Character then table.insert(ex, pl.Character) end
	end
	return ex
end

-- First visible surface along a ray (skips invisible collision boxes).
local function visibleCast(origin, dir, extra)
	local ex = baseExclude()
	if extra then for _, e in ipairs(extra) do table.insert(ex, e) end end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.RespectCanCollide = false
	params.IgnoreWater = true
	for _ = 1, 16 do
		params.FilterDescendantsInstances = ex
		local hit = workspace:Raycast(origin, dir, params)
		if not hit then return nil end
		local inst = hit.Instance
		if inst:IsA("Terrain") or (inst:IsA("BasePart") and inst.Transparency < 0.95) then return hit end
		table.insert(ex, inst)
	end
	return nil
end

local allParts = {}
for _, d in ipairs(workspace:GetDescendants()) do
	if d:IsA("BasePart") and not d:IsA("Terrain") and not excluded(d) then table.insert(allParts, d) end
end

---------------------------------------------------------------- find each door
local y0 = C.FloorY

-- A separate door mesh near the seed: door-sized, thin, standing in the hallway wall.
local function findMeshLeaf(seedX)
	local best, bestD
	for _, p in ipairs(allParts) do
		if p.Transparency < 0.95 and p.Parent then
			local lo, hi = aabb(p)
			local size, c = hi - lo, (lo + hi) / 2
			if size.Y >= 5 and size.Y <= 9.5 and size.X >= 2.2 and size.X <= 5.2 and size.Z <= 1.2
				and math.abs(c.X - seedX) <= C.SearchHalfWidth
				and c.Z >= C.WallZ - 1.0 and c.Z <= C.WallZ + 0.6
				and c.Y >= y0 + 2 and c.Y <= y0 + 5.5 then
				local dist = math.abs(c.X - seedX)
				if not bestD or dist < bestD then best, bestD = p, dist end
			end
		end
	end
	return best
end

-- Raycast profile of the wall around a seed: where is the door slab proud of the wall?
local function profile(seedX)
	local zs, xs = {}, {}
	local s = ""
	for i = -30, 30 do
		local x = seedX + i * 0.1
		local hit = visibleCast(Vector3.new(x, y0 + 3.5, C.HallwayZ), Vector3.new(0, 0, (C.BackZ + 1) - C.HallwayZ))
		local z = hit and hit.Position.Z or nil
		table.insert(xs, x); table.insert(zs, z or false)
	end
	-- wall baseline = most common hit Z (rounded to 0.05) among hits near the expected wall plane
	local counts, baseZ, baseN = {}, nil, 0
	for _, z in ipairs(zs) do
		if z and math.abs(z - C.WallZ) < 0.8 then
			local k = math.floor(z * 20 + 0.5) / 20
			counts[k] = (counts[k] or 0) + 1
			if counts[k] > baseN then baseZ, baseN = k, counts[k] end
		end
	end
	for _, z in ipairs(zs) do
		if not z then s ..= "_" elseif not baseZ then s ..= "?"
		elseif z < baseZ - 0.06 then s ..= "#" elseif z > baseZ + 0.06 then s ..= "o" else s ..= "-" end
	end
	if not baseZ then return nil, s end
	-- contiguous proud run that covers (or is nearest to) the seed
	local runs, cur = {}, nil
	for i, z in ipairs(zs) do
		local proud = z and z < baseZ - 0.06
		if proud then
			if not cur then cur = { a = i, b = i, front = z } else cur.b = i; cur.front = math.min(cur.front, z) end
		elseif cur then table.insert(runs, cur); cur = nil end
	end
	if cur then table.insert(runs, cur) end
	local pick, pickD
	for _, r in ipairs(runs) do
		local w = (r.b - r.a + 1) * 0.1
		local mid = (xs[r.a] + xs[r.b]) / 2
		if w >= 2.2 and w <= 5.2 then
			local dd = math.abs(mid - seedX)
			if not pickD or dd < pickD then pick, pickD = r, dd end
		end
	end
	if not pick then return { baseZ = baseZ }, s end
	local a, b = xs[pick.a] - 0.05, xs[pick.b] + 0.05
	-- height: scan up the middle of the slab
	local mid, top = (a + b) / 2, nil
	for j = 2, 95 do
		local y = y0 + j * 0.1
		local hit = visibleCast(Vector3.new(mid, y, C.HallwayZ), Vector3.new(0, 0, (C.BackZ + 1) - C.HallwayZ))
		local proud = hit and hit.Position.Z < baseZ - 0.06
		if proud then top = y elseif top and y > top + 0.3 then break end
	end
	return { baseZ = baseZ, a = a, b = b, front = pick.front, top = top }, s
end

local function newPart(name, size, cf, parent)
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.CastShadow = false
	p.Parent = parent
	return p
end

local doors = {}
for i, seed in ipairs(C.Doors) do
	local folder = STATIC and root:FindFirstChild("Closet" .. i)
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = "Closet" .. i
		folder.Parent = root
	end
	local d = { index = i, folder = folder, isStephanie = (i == C.StephanieDoor) and stephanie ~= nil, parts = {}, busy = false }
	local sLeaf = STATIC and folder:FindFirstChild("RacHallClosetLeaf")
	if sLeaf and sLeaf:IsA("BasePart") then
		-- static: the leaf as placed in Studio, plus every other loose part in this closet's folder (lever, rose, ...)
		d.mode = "static"
		d.lo, d.hi = aabb(sLeaf)
		table.insert(d.parts, sLeaf)
		for _, q in ipairs(folder:GetChildren()) do
			if q:IsA("BasePart") and q ~= sLeaf and q.Name ~= "RacHallClosetPromptAnchor" and q.Name ~= "BennetSpot" then
				table.insert(d.parts, q)
			end
		end
	else
	local prof, profStr = profile(seed.X)
	log("PROFILE|%d|seedX %.2f|wallZ %s|%s", i, seed.X, prof and prof.baseZ and string.format("%.2f", prof.baseZ) or "-", profStr)

	local leaf = findMeshLeaf(seed.X)
	if leaf then
		-- The real door mesh: hinge it exactly as it is, plus any small bits stuck to it (handle, kick plate).
		local lo, hi = aabb(leaf)
		d.mode = "mesh"
		d.lo, d.hi = lo, hi
		table.insert(d.parts, leaf)
		for _, p in ipairs(allParts) do
			if p ~= leaf and p.Transparency < 0.95 then
				local plo, phi = aabb(p)
				local sz = phi - plo
				if math.max(sz.X, sz.Y, sz.Z) < 1.6 and plo.X >= lo.X - 0.3 and phi.X <= hi.X + 0.3 and plo.Y >= lo.Y - 0.3
					and phi.Y <= hi.Y + 0.3 and plo.Z >= lo.Z - 0.6 and phi.Z <= hi.Z + 0.6 then
					table.insert(d.parts, p)
				end
			end
		end
		-- If the building's door script (JayDoors) already put a prompt on it, remove it; this script owns these doors.
		for _, p in ipairs(d.parts) do
			for _, x in ipairs(p:GetDescendants()) do
				if x:IsA("ProximityPrompt") or x:IsA("ClickDetector") then x:Destroy() end
			end
		end
	else
		-- Door painted into the wall mesh: cover it with a wood leaf (identical on all three doors).
		d.mode = "leaf"
		local a, b, front, top
		if prof and prof.a then
			a, b, front, top = prof.a - 0.05, prof.b + 0.05, prof.front, prof.top and math.max(prof.top + 0.05, y0 + 6.4) or (y0 + C.FallbackHeight)
		else
			a, b = seed.X - C.FallbackWidth / 2, seed.X + C.FallbackWidth / 2
			front = (prof and prof.baseZ) or C.WallZ
			top = y0 + C.FallbackHeight
		end
		-- Keep every leaf the same size so nothing tells them apart (centre on the measured door).
		local cx = (a + b) / 2
		a, b = cx - C.FallbackWidth / 2, cx + C.FallbackWidth / 2
		top = y0 + C.FallbackHeight
		local t = C.FallbackThick
		-- rev 5: the leaf sits INSIDE the doorway, just behind the hallway face of the off-white surround (C.WallZ - FacadeProud)
		local lf = C.WallZ - C.FacadeProud + C.LeafRecess
		local leafPart = newPart("RacHallClosetLeaf", Vector3.new(b - a, top - y0, t),
			CFrame.new(cx, (y0 + top) / 2, lf + t / 2), folder)
		leafPart.Material = C.FallbackMaterial
		leafPart.Color = C.FallbackColor
		leafPart.CanCollide = true
		d.lo = Vector3.new(a, y0, lf)
		d.hi = Vector3.new(b, top, lf + t)
		table.insert(d.parts, leafPart)
		-- brushed-silver lever on a round rose, latch side (+X, away from the hinge); both swing with the leaf
		local lx, ly = b - C.LeverInset, y0 + C.LeverHeight
		local rose = newPart("RacHallClosetLeverRose", Vector3.new(0.22, 0.22, 0.05), CFrame.new(lx, ly, lf - 0.025), folder)
		local lever = newPart("RacHallClosetLever", Vector3.new(0.5, 0.07, 0.07), CFrame.new(lx - 0.2, ly, lf - 0.085), folder)
		for _, q in ipairs({ rose, lever }) do
			q.Color = C.LeverColor
			q.Material = C.LeverMaterial
			q.CanCollide = false
			q.CanQuery = false
			q.CanTouch = false
			table.insert(d.parts, q)
		end
	end
	end -- static / measured

	local cx = (d.lo.X + d.hi.X) / 2
	d.width = d.hi.X - d.lo.X
	d.height = d.hi.Y - d.lo.Y
	d.frontZ = d.lo.Z
	d.planeZ = (d.lo.Z + d.hi.Z) / 2
	d.center = Vector3.new(cx, y0, d.planeZ)


	-- Hinge on the -X edge, on the door's own centre plane; swings +OpenAngle (out into the hallway).
	d.hinge = CFrame.new(d.lo.X, (d.mode == "static" and d.lo.Y or y0) + d.height / 2, d.planeZ)
	d.offsets = {}
	d.collide = {}
	for _, p in ipairs(d.parts) do
		d.offsets[p] = d.hinge:ToObjectSpace(p.CFrame)
		d.collide[p] = p.CanCollide
		p.Anchored = true
		CollectionService:AddTag(p, TAG)
	end
	d.angle = folder:FindFirstChild("SwingAngle")
	if not (d.angle and d.angle:IsA("NumberValue")) then
		d.angle = Instance.new("NumberValue")
		d.angle.Name = "SwingAngle"
		d.angle.Parent = folder
	end
	d.angle.Value = 0
	d.angle.Changed:Connect(function(v)
		local h = d.hinge * CFrame.Angles(0, math.rad(v), 0)
		for p, off in pairs(d.offsets) do
			if p.Parent then p.CFrame = h * off end
		end
	end)

	-- Identical prompt anchor in front of every door.
	local anchor = folder:FindFirstChild("RacHallClosetPromptAnchor")
	if not (anchor and anchor:IsA("BasePart")) then
		anchor = newPart("RacHallClosetPromptAnchor", Vector3.new(0.2, 0.2, 0.2),
			CFrame.new(cx, y0 + 3.2, d.frontZ - 0.3), folder)
	end
	anchor.Transparency = 1
	anchor.CanCollide = false
	anchor.CanQuery = false
	anchor.CanTouch = false
	local prompt = anchor:FindFirstChild("ClosetPrompt")
	if not (prompt and prompt:IsA("ProximityPrompt")) then prompt = Instance.new("ProximityPrompt") end
	prompt.Name = "ClosetPrompt"
	prompt.Enabled = true
	prompt.ActionText = C.PromptActionText
	prompt.ObjectText = C.PromptObjectText
	prompt.KeyboardKeyCode = C.PromptKey
	prompt.MaxActivationDistance = C.PromptDistance
	prompt.HoldDuration = C.PromptHold
	prompt.RequiresLineOfSight = false
	prompt.Parent = anchor
	d.prompt = prompt

	if d.mode == "static" then
		-- static: a separate building door mesh behind the placed leaf (if the map has one) is not part of the wall:
		-- drop any prompt on it and keep it out of the carve, exactly as the measured path does
		local ml = findMeshLeaf(seed.X)
		if ml then
			local lo, hi = aabb(ml)
			local bits = { ml }
			for _, p in ipairs(allParts) do
				if p ~= ml and p.Transparency < 0.95 and not p:IsDescendantOf(root) then
					local plo, phi = aabb(p)
					local sz = phi - plo
					if math.max(sz.X, sz.Y, sz.Z) < 1.6 and plo.X >= lo.X - 0.3 and phi.X <= hi.X + 0.3 and plo.Y >= lo.Y - 0.3
						and phi.Y <= hi.Y + 0.3 and plo.Z >= lo.Z - 0.6 and phi.Z <= hi.Z + 0.6 then
						table.insert(bits, p)
					end
				end
			end
			for _, p in ipairs(bits) do
				-- hidden for this server so it neither shows through nor blocks the placed leaf
				p.Transparency = 1
				p.CanCollide = false
				p.CanQuery = false
				p.CanTouch = false
				d.staticMeshBits = d.staticMeshBits or {}
				table.insert(d.staticMeshBits, p)
				for _, x in ipairs(p:GetDescendants()) do
					if x:IsA("ProximityPrompt") or x:IsA("ClickDetector") then x:Destroy() end
				end
			end
			log("DOORPART|%d|static|building door mesh %s kept out of the carve", i, ml:GetFullName())
		end
	end

	doors[i] = d
	log("DOOR|%d|%s|%s|X %.2f..%.2f|Y %.2f..%.2f|Z %.2f..%.2f|parts %d",
		i, d.mode, d.isStephanie and "STEPHANIE" or "empty", d.lo.X, d.hi.X, d.lo.Y, d.hi.Y, d.lo.Z, d.hi.Z, #d.parts)
	if d.mode == "mesh" then
		for _, p in ipairs(d.parts) do log("DOORPART|%d|%s|%s", i, p:GetFullName(), p.ClassName) end
	end
end

---------------------------------------------------------------- Stephanie behind her door (before anything else can fail)
local stephDoor = doors[C.StephanieDoor]
local hook
phase("stephanie", function()
if stephanie and stephDoor then
	-- Hide her own door so only the hallway door shows (her controller keeps animating it invisibly).
	for _, n in ipairs({ "Panel", "FrameLeft", "FrameRight", "FrameTop", "Handle" }) do
		local p = stephanie:FindFirstChild(n)
		if p and p:IsA("BasePart") then
			p.Transparency = 1
			p.CanCollide = false
			p.CanQuery = false
			p.CanTouch = false
			p.CastShadow = false
			for _, x in ipairs(p:GetDescendants()) do
				if x:IsA("Decal") or x:IsA("Texture") then x.Transparency = 1 end
			end
		end
	end
	local panel = stephanie:FindFirstChild("Panel")
	local ownPrompt = panel and panel:FindFirstChildOfClass("ProximityPrompt")
	if ownPrompt then
		ownPrompt.Enabled = false
		ownPrompt:GetPropertyChangedSignal("Enabled"):Connect(function()
			if ownPrompt.Enabled then ownPrompt.Enabled = false end
		end)
	end
	-- Line her up behind the door that was actually found (her controller re-reads home on each scare).
	if panel then
		local target = Vector3.new(stephDoor.center.X, panel.Position.Y, stephDoor.planeZ)
		local delta = Vector3.new(target.X - panel.Position.X, 0, target.Z - panel.Position.Z)
		local status = stephanie:GetAttribute("StephanieStatus")
		if delta.Magnitude > 0.05 and delta.Magnitude <= C.StephanieMaxShift and (status == nil or status == "Ready") then
			stephanie:PivotTo(CFrame.new(delta) * stephanie:GetPivot())
			log("STEPHANIE|moved %.2f,%.2f behind door %d", delta.X, delta.Z, C.StephanieDoor)
		elseif delta.Magnitude > C.StephanieMaxShift then
			log("WARN|Stephanie is %.1f studs from door %d; not moved (check Config.Doors)", delta.Magnitude, C.StephanieDoor)
		end
	end
	hook = stephanie:WaitForChild("OpenEncounter", 10)
	local rig = stephanie:FindFirstChild("Stephanie")
	local hrp = rig and rig:FindFirstChild("HumanoidRootPart")
	if hrp then
		log("STEPHANIE|root %.2f,%.2f,%.2f|faces %.2f,%.2f,%.2f|door plane Z %.2f",
			hrp.Position.X, hrp.Position.Y, hrp.Position.Z, hrp.CFrame.LookVector.X, hrp.CFrame.LookVector.Y, hrp.CFrame.LookVector.Z, stephDoor.planeZ)
	end
end
end)

---------------------------------------------------------------- behaviour (same for all three)
local function swing(d, open)
	if d.tween then d.tween:Cancel() end
	if open then
		for p in pairs(d.offsets) do p.CanCollide = false end
	end
	d.tween = TweenService:Create(d.angle, TweenInfo.new(C.SwingTime, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ Value = open and C.OpenAngle or 0 })
	d.tween:Play()
	if not open then
		d.tween.Completed:Once(function(state)
			if state == Enum.PlaybackState.Completed then
				for p, c in pairs(d.offsets) do if p.Parent then p.CanCollide = d.collide[p] end end
			end
		end)
	end
end

local function plainOpen(d)
	swing(d, true)
	task.wait(C.AutoCloseAfter)
	swing(d, false)
end

phase("prompts", function()
for _, d in pairs(doors) do
	d.prompt.Triggered:Connect(function(player)
		if d.busy then return end
		d.busy = true
		log("OPEN|%d|%s|%s", d.index, d.isStephanie and "STEPHANIE" or "empty", player.Name)
		local ch = player.Character
		if d.isStephanie then
			-- diagnostic (read-only): why door 3 did or did not start Stephanie
			local hu = ch and ch:FindFirstChildOfClass("Humanoid")
			local rt = ch and ch:FindFirstChild("HumanoidRootPart")
			local pn = stephanie and stephanie:FindFirstChild("Panel")
			local dist = (rt and pn and pn:IsA("BasePart")) and (rt.Position - pn.Position).Magnitude or -1
			log("STEPH_GATE|hook=%s|status=%s|anchored=%s|sit=%s|ps=%s|captured=%s|locked=%s|dist=%.1f",
				tostring(hook ~= nil and hook.Parent ~= nil), stephanie and tostring(stephanie:GetAttribute("StephanieStatus")) or "nil",
				tostring(rt ~= nil and rt.Anchored), tostring(hu ~= nil and hu.Sit), tostring(hu ~= nil and hu.PlatformStand),
				tostring(ch ~= nil and (ch:GetAttribute("JayCaptured") == true or ch:GetAttribute("MonsterCaptured") == true)),
				tostring(player:GetAttribute("DanControlsLocked") == true), dist)
		end
		d.prompt.Enabled = false
		local ok, err = pcall(function()
			local status = stephanie and stephanie:GetAttribute("StephanieStatus")
			local canScare = d.isStephanie and hook and stephanie and stephanie.Parent
				and status ~= "Playing" and status ~= "Cooldown"
			if canScare then
				if status ~= "Ready" then stephanie:SetAttribute("StephanieStatus", "Ready") end
				-- Intro grace marks the player JayCaptured. Clear that shield for the scare itself.
				local clearedIntro = false
				if ch and ch:GetAttribute("RacIntroSetJayCaptured") == true then
					ch:SetAttribute("JayCaptured", nil)
					clearedIntro = true
				end
				hook:Fire(player)
				local t = os.clock()
				while os.clock() - t < 0.5 and stephanie:GetAttribute("StephanieStatus") ~= "Playing" do task.wait() end
				if stephanie:GetAttribute("StephanieStatus") ~= "Playing" and clearedIntro and ch and ch.Parent
					and ch:GetAttribute("RacIntroSetJayCaptured") == true then
					ch:SetAttribute("JayCaptured", true)
				end
				if stephanie:GetAttribute("StephanieStatus") == "Playing" then
					swing(d, true)
					log("SCARE|%s", player.Name)
					local t2 = os.clock()
					task.wait(0.2)
					while os.clock() - t2 < 10 and stephanie:GetAttribute("StephanieState") == "Attack" do task.wait(0.05) end
					task.wait(0.55) -- her walk back inside
					swing(d, false)
				else
					log("SCARE_MISS|%s|status=%s", player.Name, tostring(stephanie:GetAttribute("StephanieStatus")))
					plainOpen(d)
				end
			else
				plainOpen(d)
			end
		end)
		if not ok then warn("[RacClosets]", err); swing(d, false) end
		task.wait(C.SwingTime)
		d.busy = false
		d.prompt.Enabled = true
	end)
end
end)
log("READY|%d doors|Stephanie behind door %s", #doors, stephanie and tostring(C.StephanieDoor) or "-")
---------------------------------------------------------------- rev 3: cut the wall open, build the closets
-- Every visible piece whose bounds overlap a doorway or a closet volume is cut, whatever its CanQuery:
--   MeshPart   -> EditableMesh: triangles inside the hole are removed and triangles crossing it are clipped, with UVs,
--                 normals and vertex colours interpolated, so the building's baked texture stays where it was.
--                 If that is not allowed, GeometryService:SubtractAsync (MeshParts are supported since July 2026).
--   Part/Union -> GeometryService:SubtractAsync (original kept in ServerStorage.RacClosetsCarved).
--   small loose props standing inside a closet -> moved to ServerStorage.RacClosetsCarved.
-- No black backing panel any more: the closets are real, empty and dark (no lights, no Neon).
local AssetService = game:GetService("AssetService")
local GeometryService = game:GetService("GeometryService")
local ServerStorage = game:GetService("ServerStorage")

local function keepFolder()
	local keep = ServerStorage:FindFirstChild("RacClosetsCarved")
	if not keep then
		keep = Instance.new("Folder")
		keep.Name = "RacClosetsCarved"
		keep.Parent = ServerStorage
	end
	return keep
end

local holes = {} -- { kind, door, lo, hi } world-space boxes that must be empty
for _, d in pairs(doors) do
	local seed = C.Doors[d.index]
	d.x0 = math.min(seed.X0 or (d.lo.X - 0.6), d.lo.X - 0.25)
	d.x1 = math.max(seed.X1 or (d.hi.X + 0.6), d.hi.X + 0.25)
	d.top = y0 + d.height + 0.02 -- rev 5: doorway cut reaches just under the frame head
	d.ceil = y0 + C.ClosetHeight
	d.backZ = C.BackZ - C.BackInset
	table.insert(holes, { kind = "door", door = d.index,
		lo = Vector3.new(d.lo.X - 0.02, y0 + 0.03, C.WallZ - C.DoorwayFront),
		hi = Vector3.new(d.hi.X + 0.02, d.top, C.WallZ + C.WallThick + 0.3) })
	table.insert(holes, { kind = "room", door = d.index,
		lo = Vector3.new(d.x0, y0 + 0.03, C.WallZ + C.WallThick),
		hi = Vector3.new(d.x1, d.ceil, d.backZ) })
end
for _, h in ipairs(holes) do
	log("HOLE|%d|%s|X %.2f..%.2f|Y %.2f..%.2f|Z %.2f..%.2f", h.door, h.kind, h.lo.X, h.hi.X, h.lo.Y, h.hi.Y, h.lo.Z, h.hi.Z)
end

local overlaps = Carve.overlaps
local function inside(p, h, m)
	return p.X >= h.lo.X - m and p.X <= h.hi.X + m and p.Y >= h.lo.Y - m and p.Y <= h.hi.Y + m
		and p.Z >= h.lo.Z - m and p.Z <= h.hi.Z + m
end
local function holesFor(p)
	local lo, hi = aabb(p)
	local list = {}
	for _, h in ipairs(holes) do
		if overlaps(lo, hi, h) then table.insert(list, h) end
	end
	return list, lo, hi
end

local doorPart = {}
for _, d in pairs(doors) do
	for _, p in ipairs(d.parts) do doorPart[p] = true end
	for _, p in ipairs(d.staticMeshBits or {}) do doorPart[p] = true end
end

-- rev 5: the server never applies a mesh cut (EditableMesh edits do not replicate - rev 4.1 blanked three whole
-- RAC_Tour chunks on the client). It loads each mesh, measures the wall, dry-runs the cut to prove it works, then tags
-- the MeshPart (Carve.TAG) with the holes (attribute Carve.ATTR) for RacClosets.ClientCarve to cut on every client.
local measureAcc = {}
local measureOpts
do
	local mx0, mx1 = math.huge, -math.huge
	for _, d in pairs(doors) do mx0 = math.min(mx0, d.x0); mx1 = math.max(mx1, d.x1) end
	measureOpts = { x0 = mx0, x1 = mx1, wallZ = C.WallZ, hallZ0 = C.WallZ - 4, hallZ1 = C.WallZ - 0.3, y0 = y0 }
end
local function serverProbe(mp, list)
	local em, err = Carve.loadMesh(AssetService, mp)
	if not em then return nil, err end
	pcall(Carve.measure, em, mp, measureOpts, measureAcc)
	local ok, a, b = pcall(Carve.carveWith, AssetService, em, mp, list, false)
	if not ok then
		pcall(function() em:Destroy() end)
		return nil, "EditableMesh: " .. tostring(a)
	end
	if a == true then
		mp:SetAttribute(Carve.ATTR, Carve.encode(list))
		CollectionService:AddTag(mp, Carve.TAG)
	end
	return a, b
end

-- GeometryService cut; the original is parked in ServerStorage.RacClosetsCarved.
local function csgCarve(part, list)
	local cutters = {}
	for _, h in ipairs(list) do
		local c = Instance.new("Part")
		c.Anchored = true
		c.Size = h.hi - h.lo
		c.CFrame = CFrame.new((h.lo + h.hi) / 2)
		table.insert(cutters, c)
	end
	local ok, res = pcall(function()
		return GeometryService:SubtractAsync(part, cutters, {
			CollisionFidelity = Enum.CollisionFidelity.PreciseConvexDecomposition,
			RenderFidelity = Enum.RenderFidelity.Precise, SplitApart = false })
	end)
	for _, c in ipairs(cutters) do c:Destroy() end
	if not (ok and res and res[1]) then return nil, tostring(res) end
	local r = res[1]
	local lo, hi = aabb(part)
	local rlo, rhi = aabb(r)
	if (rhi - rlo).Magnitude < (hi - lo).Magnitude * 0.5 then
		r:Destroy()
		return nil, "result collapsed (mesh not watertight?)"
	end
	r.Name = part.Name
	r.Anchored = true
	r.CanCollide = part.CanCollide
	r.CanQuery = part.CanQuery
	r.CanTouch = part.CanTouch
	r.CastShadow = part.CastShadow
	r.Transparency = part.Transparency
	for k, v in pairs(part:GetAttributes()) do r:SetAttribute(k, v) end
	for _, tag in ipairs(CollectionService:GetTags(part)) do CollectionService:AddTag(r, tag) end
	for _, ch in ipairs(part:GetChildren()) do
		if not (ch:IsA("BasePart") or ch:IsA("JointInstance") or ch:IsA("Constraint")) then
			pcall(function() ch:Clone().Parent = r end)
		end
	end
	r.Parent = part.Parent
	part.Parent = keepFolder()
	return r
end

-- 1) visible building pieces
local wallBlocked = {} -- [door index] = why its wall stays (that closet stays sealed: no shell, no collision cut)
local meshApiBlocked -- set once Roblox says EditableMesh is not accessible; later meshes skip straight to CSG
local function blockDoors(list, why)
	for _, h in ipairs(list) do
		if not wallBlocked[h.door] then wallBlocked[h.door] = why end
	end
end
local carveOk = phase("carve", function()
	local jobs = {}
	for _, p in ipairs(allParts) do
		if p.Parent and p:IsDescendantOf(workspace) and not doorPart[p] and p.Transparency < 0.95
			and not p:FindFirstAncestor("_Collision") and not excluded(p) then
			local list, lo, hi = holesFor(p)
			if #list > 0 then table.insert(jobs, { p = p, list = list, lo = lo, hi = hi }) end
		end
	end
	log("CARVE|candidates %d", #jobs)
	for k, job in ipairs(jobs) do
		local p, sz = job.p, job.hi - job.lo
		local c = (job.lo + job.hi) / 2
		local doorsHit = {}
		for _, h in ipairs(job.list) do doorsHit[h.door] = true end
		local dl = {}
		for i in pairs(doorsHit) do table.insert(dl, tostring(i)) end
		table.sort(dl)
		log("CARVE|candidate %d|%s|%s %.1fx%.1fx%.1f at %.1f,%.1f,%.1f|doors %s|holes %d", k, p:GetFullName(), p.ClassName,
			sz.X, sz.Y, sz.Z, c.X, c.Y, c.Z, table.concat(dl, ","), #job.list)
	end
	local nMesh, nCsg, nPark, nFail = 0, 0, 0, 0
	local looseJobs = {}
	for _, job in ipairs(jobs) do
		local p, sz = job.p, job.hi - job.lo
		local c = (job.lo + job.hi) / 2
		local desc = string.format("%s|%s %.1fx%.1fx%.1f at %.1f,%.1f,%.1f|CanQuery %s|CanCollide %s%s",
			p:GetFullName(), p.ClassName, sz.X, sz.Y, sz.Z, c.X, c.Y, c.Z, tostring(p.CanQuery), tostring(p.CanCollide),
			p:IsA("MeshPart") and ("|mesh " .. tostring(p.MeshId) .. "|tex " .. tostring(p.TextureID)
				.. (p:FindFirstChildOfClass("SurfaceAppearance") and "|SurfaceAppearance" or "")) or "")
		local small = math.max(sz.X, sz.Y, sz.Z) <= C.ParkMaxSize and c.Y > y0 + 0.15
		local loose = false
		if small then
			for _, h in ipairs(job.list) do if inside(c, h, 0.3) then loose = true end end
		end
		local jobOk, jobErr = pcall(function()
			if loose then
				table.insert(looseJobs, { p = p, list = job.list, desc = desc }) -- parked after the walls, only for open closets
			elseif p:IsA("MeshPart") then
				local ok, info
				if meshApiBlocked then
					ok, info = nil, "EditableMesh blocked (see BLOCKED line)"
				else
					ok, info = serverProbe(p, job.list)
					if ok ~= true and ok ~= "untouched" and string.find(tostring(info), "not accessible", 1, true) then
						meshApiBlocked = tostring(info)
						log("BLOCKED|EditableMesh|%s", meshApiBlocked)
					end
				end
				if ok == true then
					nMesh += 1
					log("CARVE|mesh ok (client cut queued)|%s|%s", desc, info)
				elseif ok == "untouched" then
					log("CARVE|no triangles in the holes|%s", desc)
				else
					local r, e2 = nil, "csg fallback off"
					if C.MeshCSGFallback then r, e2 = csgCarve(p, job.list) end
					if r then
						nCsg += 1
						log("CARVE|mesh csg ok|%s|editable failed: %s", desc, tostring(info))
					else
						nFail += 1
						blockDoors(job.list, p.Name)
						log("CARVE|FAILED|%s|%s|%s", desc, tostring(info), tostring(e2))
					end
				end
			elseif p.ClassName == "Part" or p:IsA("PartOperation") then
				local r, e = csgCarve(p, job.list)
				if r then nCsg += 1; log("CARVE|csg ok|%s", desc) else
					nFail += 1; blockDoors(job.list, p.Name); log("CARVE|FAILED|%s|%s", desc, tostring(e)) end
			else
				nFail += 1
				blockDoors(job.list, p.Name)
				log("CARVE|skipped|%s|class not cuttable", desc)
			end
		end)
		if not jobOk then
			nFail += 1
			blockDoors(job.list, p.Name)
			log("CARVE|FAILED|%s|error %s", desc, (string.gsub(tostring(jobErr), "\n", " / ")))
		end
		task.wait()
	end
	for _, lj in ipairs(looseJobs) do
		local sealed = false
		for _, h in ipairs(lj.list) do if wallBlocked[h.door] then sealed = true end end
		if sealed then
			log("CARVE|left in place (closet sealed)|%s", lj.desc)
		else
			local okPark, e = pcall(function() lj.p.Parent = keepFolder() end)
			if okPark then nPark += 1; log("CARVE|parked|%s", lj.desc) else log("CARVE|park failed|%s|%s", lj.desc, tostring(e)) end
		end
	end
	log("CARVE|done|mesh %d|csg %d|parked %d|failed %d", nMesh, nCsg, nPark, nFail)
end)
if not carveOk then
	for _, d in pairs(doors) do if not wallBlocked[d.index] then wallBlocked[d.index] = "carve step error" end end
end
if meshApiBlocked then
	warn("[RacClosets] The wall behind the closet doors was NOT cut: Roblox says \"" .. meshApiBlocked .. "\". "
		.. "Fix: Home > Game Settings > Security > turn ON 'Allow Mesh / Image APIs', Save, then Play again. "
		.. "Until then the three doors open onto the sealed wall (closets stay closed). "
		.. "Note: the RAC_Tour wall meshes are owned by Roblox user NBagel17, so the toggle alone only works if NBagel17 owns "
		.. "this experience or shares those mesh assets with you.")
end

-- 2) a dark, empty closet in every opening that was really cut (identical on all three)
local function shellPart(folder, name, lo, hi, color, material, collide, invisible)
	local p = newPart(name, hi - lo, CFrame.new((lo + hi) / 2), folder)
	p.Color = color
	p.Material = material
	p.CanCollide = collide
	p.CanQuery = collide
	p.CanTouch = false
	if invisible then p.Transparency = 1 end
	return p
end
phase("shell", function()
	for _, d in pairs(doors) do
		local sShell = STATIC and d.folder:FindFirstChild("Shell")
		if wallBlocked[d.index] then
			if sShell then
				-- the wall stays: keep the placed shell out of the way for this server (the saved model is untouched)
				sShell.Name = "Closet" .. d.index .. "Shell"
				sShell.Parent = keepFolder()
			end
			log("SHELL|%d|skipped|wall not cut (%s); closet stays sealed", d.index, tostring(wallBlocked[d.index]))
		elseif sShell then
			log("SHELL|%d|static|kept as placed in Studio (%d parts)", d.index, #sShell:GetChildren())
		else
			local f = Instance.new("Folder")
			f.Name = "Shell"
			f.Parent = d.folder
			local zf, zi, zb = C.WallZ, C.WallZ + C.WallThick, d.backZ
			local x0, x1 = d.x0, d.x1
			-- doorway hole edges (same numbers as the "door" hole); trim sits just OUTSIDE them and starts just BEHIND the
			-- hallway wall face, so it only lines the cut reveal and never shares a surface with the wall (no z-fighting)
			local a, b = d.lo.X + 0.03, d.hi.X - 0.03
			local zt = zf + 0.02
			local T = 0.2
			local J = 0.12
			local wc, wm = C.ShellWallColor, C.ShellWallMaterial
			shellPart(f, "Floor", Vector3.new(x0, y0 - 0.1, zt), Vector3.new(x1, y0 + 0.015, zb), C.ShellFloorColor, C.ShellFloorMaterial, false)
			shellPart(f, "FloorSlab", Vector3.new(x0 - T, y0 - 1, zf - 0.6), Vector3.new(x1 + T, y0, zb + T), wc, wm, true, true)
			shellPart(f, "Ceiling", Vector3.new(x0 - T, d.ceil, zt), Vector3.new(x1 + T, d.ceil + T, zb + T), wc, wm, true)
			shellPart(f, "WallLeft", Vector3.new(x0 - T, y0, zt), Vector3.new(x0, d.ceil, zb + T), wc, wm, true)
			shellPart(f, "WallRight", Vector3.new(x1, y0, zt), Vector3.new(x1 + T, d.ceil, zb + T), wc, wm, true)
			shellPart(f, "WallBack", Vector3.new(x0, y0, zb), Vector3.new(x1, d.ceil, zb + T), wc, wm, true)
			shellPart(f, "FrontLeft", Vector3.new(x0, y0, zi - 0.1), Vector3.new(a - J, d.ceil, zi), wc, wm, true)
			shellPart(f, "FrontRight", Vector3.new(b + J, y0, zi - 0.1), Vector3.new(x1, d.ceil, zi), wc, wm, true)
			shellPart(f, "FrontTop", Vector3.new(a - J, d.top + J, zi - 0.1), Vector3.new(b + J, d.ceil, zi), wc, wm, true)
			log("SHELL|%d|%s|inside X %.2f..%.2f|Z %.2f..%.2f|Y %.2f..%.2f|doorway X %.2f..%.2f Y ..%.2f",
				d.index, d.isStephanie and "STEPHANIE" or "empty", x0, x1, zi, zb, y0, d.ceil, a, b, d.top)
		end
	end
end)

-- 2b) rev 5: flush off-white drywall surround on the hallway face of all three closets (built whatever the carve did):
--     piers between / beside the doorways, headers above them up to the ceiling, a rubber cove base, and a thin taupe
--     metal frame round each doorway that also lines the cut reveal. Its hallway face is C.FacadeProud in front of the
--     building's wall plane, so leftovers of the old painted door slabs (Z ~ -2.9) stay hidden behind it.
phase("facade", function()
	local wz, wa, cy = Carve.summarize(measureAcc, 2)
	log("MEASURE|wall face Z %s (%.1f sq studs)|ceiling Y %s|config WallZ %.2f", wz and string.format("%.2f", wz) or "-",
		wa or 0, cy and string.format("%.2f", cy) or "-", C.WallZ)
	local sFace = STATIC and root:FindFirstChild("HallFace")
	if sFace then
		log("FACADE|static|kept as placed in Studio|pieces %d", #sFace:GetChildren())
		return
	end
	local top = y0 + C.FacadeTop
	if cy and cy >= y0 + C.ClosetHeight + 0.3 and cy <= y0 + C.FacadeMaxTop then top = cy + 0.05 end
	local f = Instance.new("Folder")
	f.Name = "HallFace"
	f.Parent = root
	local wf = C.WallZ
	local fz = wf - C.FacadeProud
	local FW, FP = C.FrameWidth, C.FrameProud
	local list = {}
	for _, d in pairs(doors) do table.insert(list, d) end
	table.sort(list, function(u, v) return u.lo.X < v.lo.X end)
	if #list == 0 then log("FACADE|none|no doors"); return end
	local xa, xb = math.huge, -math.huge
	for _, d in ipairs(list) do xa = math.min(xa, d.x0 - C.FacadeEndPad); xb = math.max(xb, d.x1 + C.FacadeEndPad) end
	local n = 0
	local function wallPiece(name, x0, x1, ya, yb)
		if x1 - x0 < 0.01 or yb - ya < 0.01 then return end
		shellPart(f, name, Vector3.new(x0, ya, fz), Vector3.new(x1, yb, wf), C.WallFaceColor, C.WallFaceMaterial, true)
		n += 1
		if ya <= y0 + 1e-3 then
			shellPart(f, name .. "Base", Vector3.new(x0, y0, fz - C.BaseboardThick), Vector3.new(x1, y0 + C.BaseboardHeight, fz),
				C.BaseboardColor, C.BaseboardMaterial, false)
		end
	end
	local x = xa
	for k, d in ipairs(list) do
		local i = d.index
		local oa, ob, ot = d.lo.X - FW, d.hi.X + FW, d.hi.Y + FW
		wallPiece("RacHallWallPier" .. k, x, oa, y0, top)
		wallPiece("RacHallWallHeader" .. i, oa, ob, ot, top)
		local zb = wf + C.WallThick
		shellPart(f, "RacHallFrameJambL" .. i, Vector3.new(oa, y0, fz - FP), Vector3.new(d.lo.X, ot, zb), C.FrameColor, C.FrameMaterial, true)
		shellPart(f, "RacHallFrameJambR" .. i, Vector3.new(d.hi.X, y0, fz - FP), Vector3.new(ob, ot, zb), C.FrameColor, C.FrameMaterial, true)
		shellPart(f, "RacHallFrameHead" .. i, Vector3.new(d.lo.X, d.hi.Y, fz - FP), Vector3.new(d.hi.X, ot, zb), C.FrameColor, C.FrameMaterial, true)
		x = ob
	end
	wallPiece("RacHallWallPier" .. (#list + 1), x, xb, y0, top)
	log("FACADE|X %.2f..%.2f|face Z %.2f (wall %.2f)|Y %.2f..%.2f|wall pieces %d|frames %d", xa, xb, fz, wf, y0, top, n, #list)
end)

-- 3) collision: every collision box in a doorway / closet that was really cut is opened (sealed closets stay solid)
local openHoles = {}
for _, h in ipairs(holes) do if not wallBlocked[h.door] then table.insert(openHoles, h) end end
local function openHolesFor(p)
	local lo, hi = aabb(p)
	local list = {}
	for _, h in ipairs(openHoles) do if overlaps(lo, hi, h) then table.insert(list, h) end end
	return list, lo, hi
end
phase("colliders", function()
	if #openHoles == 0 then log("COLLIDER|none|every closet is sealed"); return end
	local done = {}
	for _, p in ipairs(allParts) do
		if p.Parent and p:IsDescendantOf(workspace) and isCollider(p) and not doorPart[p] and not done[p] then
			done[p] = true
			local list, lo, hi = openHolesFor(p)
			if #list > 0 then
				local name = p:GetFullName()
				local sz = hi - lo
				if math.max(sz.X, sz.Z) <= 6.5 then
					p:SetAttribute("RacClosetOpened", true)
					p.CanCollide = false
					log("COLLIDER|off|%s|%.1fx%.1fx%.1f", name, sz.X, sz.Y, sz.Z)
				else
					local r, e = nil, "not a Part/Union/MeshPart"
					if p.ClassName == "Part" or p:IsA("PartOperation") or p:IsA("MeshPart") then r, e = csgCarve(p, list) end
					if r then
						log("COLLIDER|cut|%s|holes %d", name, #list)
					elseif p.ClassName == "Part" and p.Shape == Enum.PartType.Block
						and (math.abs(p.CFrame.RightVector.X) > 0.999 or math.abs(p.CFrame.RightVector.Z) > 0.999) then
						-- fallback: replace the box by invisible pieces around merged X openings (full depth)
						local spans = {}
						for _, h in ipairs(list) do table.insert(spans, { a = h.lo.X, b = h.hi.X, top = h.hi.Y }) end
						table.sort(spans, function(u, v) return u.a < v.a end)
						local merged = {}
						for _, s in ipairs(spans) do
							local m = merged[#merged]
							if m and s.a <= m.b then m.b = math.max(m.b, s.b); m.top = math.max(m.top, s.top)
							else table.insert(merged, { a = s.a, b = s.b, top = s.top }) end
						end
						p:SetAttribute("RacClosetOpened", true)
						p.CanCollide = false
						local function piece(xa, xb, ya, yb)
							if xb - xa < 0.02 or yb - ya < 0.02 then return end
							local q = newPart("RacHallClosetCollider", Vector3.new(xb - xa, yb - ya, hi.Z - lo.Z),
								CFrame.new((xa + xb) / 2, (ya + yb) / 2, (lo.Z + hi.Z) / 2), root)
							q.Transparency = 1
							q.CanCollide = true
							q.CanQuery = p.CanQuery
							q.CanTouch = false
						end
						local x = lo.X
						for _, h in ipairs(merged) do
							piece(x, math.max(x, h.a), lo.Y, hi.Y)
							piece(math.max(lo.X, h.a), math.min(hi.X, h.b), math.max(lo.Y, h.top), hi.Y)
							x = math.max(x, h.b)
						end
						piece(x, hi.X, lo.Y, hi.Y)
						log("COLLIDER|split|%s|openings %d|csg said %s", name, #merged, tostring(e))
					else
						log("COLLIDER|KEPT|%s|%s %.1fx%.1fx%.1f|%s", name, p.ClassName, sz.X, sz.Y, sz.Z, tostring(e))
					end
				end
			end
		end
	end
end)

-- Bennet pickup into one of the empty closets (Gabe, Dec 16 9:16 PM PT). Runs last, after the carve/park step, so the
-- loose-prop parking can never move it. Only the whole model is moved (PivotTo keeps every part offset, weld or not);
-- its name, parent (Workspace.JayPickups), tag, ItemId attribute and PickupPrompt are left untouched.
phase("bennet", function()
	if C.BennetSpawn == false then log("BENNET|disabled"); return end
	-- a BennetSpot marker (invisible, bottom = floor top) in each empty closet: move it in Studio to move where Bennet lies
	for _, idx in ipairs(C.BennetClosets or { 1, 2 }) do
		local d = doors[idx]
		if d and idx ~= C.StephanieDoor and d.x0 and d.x1 and not d.folder:FindFirstChild("BennetSpot") then
			local zi, zb = C.WallZ + C.WallThick, d.backZ or (C.BackZ - C.BackInset)
			local tz = math.clamp(C.BennetZ or 1.0, zi + 0.7, zb - 0.6)
			local spot = newPart("BennetSpot", Vector3.new(1, 0.05, 1),
				CFrame.new((d.x0 + d.x1) / 2, y0 + (C.BennetFloorTop or 0.015) + 0.025, tz), d.folder)
			spot.Transparency = 1
			spot.CanCollide = false
			spot.CanQuery = false
			spot.CanTouch = false
		end
	end
	local folder = workspace:FindFirstChild("JayPickups")
	local model = folder and folder:FindFirstChild(C.BennetModel or "Pickup_Bennet")
	if not model then
		for _, inst in ipairs(CollectionService:GetTagged("JayPickup")) do
			if inst:GetAttribute("ItemId") == "Bennet" and inst:IsDescendantOf(workspace) then model = inst; break end
		end
	end
	if not model then log("BENNET|not found (Workspace.JayPickups.%s); nothing moved", tostring(C.BennetModel or "Pickup_Bennet")); return end

	local candidates = {}
	for _, idx in ipairs(C.BennetClosets or { 1, 2 }) do
		local d = doors[idx]
		if idx ~= C.StephanieDoor and d and not d.isStephanie and not wallBlocked[idx] and d.x0 and d.x1 then
			table.insert(candidates, d)
		end
	end
	if #candidates == 0 then log("BENNET|no open empty closet; left where it was"); return end
	local d = candidates[Random.new():NextInteger(1, #candidates)]

	-- world-space bounds of the model from its parts (works with or without a PrimaryPart)
	local lo, hi
	local parts = {}
	if model:IsA("BasePart") then table.insert(parts, model) end
	for _, p in ipairs(model:GetDescendants()) do if p:IsA("BasePart") then table.insert(parts, p) end end
	for _, p in ipairs(parts) do
		local a, b = aabb(p)
		lo = lo and Vector3.new(math.min(lo.X, a.X), math.min(lo.Y, a.Y), math.min(lo.Z, a.Z)) or a
		hi = hi and Vector3.new(math.max(hi.X, b.X), math.max(hi.Y, b.Y), math.max(hi.Z, b.Z)) or b
	end
	if not lo then log("BENNET|%s has no parts; nothing moved", model:GetFullName()); return end
	local c = (lo + hi) / 2
	local size = hi - lo
	local cx = (d.x0 + d.x1) / 2
	local floorTop = y0 + (C.BennetFloorTop or 0.015)
	local tz = C.BennetZ or 1.0
	local zi, zb = C.WallZ + C.WallThick, d.backZ or (C.BackZ - C.BackInset)
	tz = math.clamp(tz, zi + size.Z / 2 + 0.2, zb - size.Z / 2 - 0.1)
	local target = Vector3.new(cx, floorTop + size.Y / 2, tz)
	local spot = d.folder:FindFirstChild("BennetSpot")
	if spot and spot:IsA("BasePart") then
		floorTop = spot.Position.Y - spot.Size.Y / 2
		target = Vector3.new(spot.Position.X, floorTop + size.Y / 2, spot.Position.Z)
	end
	local delta = target - c
	if model:IsA("Model") then
		model:PivotTo(CFrame.new(delta) * model:GetPivot())
	else
		model.CFrame = CFrame.new(delta) * model.CFrame
	end
	local prompt = model:FindFirstChild("PickupPrompt", true)
	local lit = 0
	for _, p in ipairs(model:GetDescendants()) do
		if p:IsA("Light") or (p:IsA("BasePart") and p.Material == Enum.Material.Neon) then lit += 1 end
	end
	log("BENNET|closet %d|centre %.2f,%.2f,%.2f|bottom Y %.3f (floor top %.3f)|size %.2fx%.2fx%.2f|from %.2f,%.2f,%.2f|prompt %s|lights/neon %d|candidates %d",
		d.index, target.X, target.Y, target.Z, floorTop, floorTop, size.X, size.Y, size.Z, c.X, c.Y, c.Z,
		prompt and "ok" or "pending (Inventory adds it)", lit, #candidates)
end)

local summary = {}
for i = 1, #C.Doors do
	local d = doors[i]
	if d then table.insert(summary, string.format("door %d %s", i, wallBlocked[i] and ("SEALED (" .. tostring(wallBlocked[i]) .. ")") or "OPEN")) end
end
log("DONE|%s", table.concat(summary, "|"))
