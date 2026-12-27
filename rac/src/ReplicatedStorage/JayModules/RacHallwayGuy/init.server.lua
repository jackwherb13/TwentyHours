-- RacHallwayGuy (Script, RunContext = Server via init.meta.json)  -- Grok Bot "RAC builder", Dec 17 2026 (hg1)
-- Gabe (Dec 17): put a 3D guy sitting in the basement hallway "that gets smaller as it keeps going down", kind of scary,
-- with his voice lines (bleeped clip HallwayGuy_bleeped.ogg, uploaded by Gabe in Studio).
-- The person is INVENTED (not anyone's likeness): lean, shirtless, faded red swim trunks, bare feet, blonde curly
-- hair (many small curl clumps), unsettlingly pale, hollow dark eye sockets and a slight wrong smile.
--
-- Where: RacBasement's dead-end run (DeadEnd1 -> DeadEnd2 -> DeadEnd3, X -20.4 .. -46.4, Z ~1.6 .. 6.4, floor Y -16).
-- It narrows 4.0 -> 2.6 -> 2.2 studs and its ceiling drops 11.6 -> 7.2 -> 6.4. He sits on the floor with his back to
-- the SOUTH wall of DeadEnd1, right at its west end where the hall starts to squeeze, knees up, forearms over his knees,
-- head tilted, facing across the hall. Everything is measured from RacBasement's walls at runtime and logged.
-- Built into Workspace.RacHallwayGuy every Play. Anchored; detail parts CanCollide off, one invisible hitbox around his
-- torso (against the wall) collides. The walkway past him stays wider than DeadEnd2 behind him (logged as WIDTH).
-- Horror rules: no lights, no Neon, no GUIs at all, no "door" in any name. Never 9114826037.
-- AI: nothing here touches pathing tags; Dan never reaches the basement and Jay roams Y -3..3.
-- Idle motion, the head snap (12 studs) and the voice (10 studs, re-arm 20 s) run in RacHallwayGuyClient.
-- Output lines start with "RACHALLGUY|". Rollback: delete the RacHallwayGuy folder from JayModules.

local VOICE_ID = "rbxassetid://0" -- TODO Gabe: paste the uploaded HallwayGuy_bleeped asset id here

local RunService = game:GetService("RunService")
if not RunService:IsServer() then
	return
end
if workspace:GetAttribute("RacHallwayGuyStarted") then
	return
end
workspace:SetAttribute("RacHallwayGuyStarted", true)

local function log(fmt, ...)
	print("RACHALLGUY|" .. string.format(fmt, ...))
end
local T0 = os.clock()

-- start1 (Gabe, Dec 17 2026): his head snap and voice (RacHallwayGuyClient) wait for the intro's blackout boom,
-- i.e. until the ReplicatedStorage attribute RacGameStarted is true. Logged here; the client does the gating.
do
	local RS = game:GetService("ReplicatedStorage")
	task.spawn(function()
		if RS:GetAttribute("RacGameStarted") ~= true then
			log("GATE|waiting|head snap and voice held by the client until RacGameStarted = true")
			while RS:GetAttribute("RacGameStarted") ~= true do
				RS:GetAttributeChangedSignal("RacGameStarted"):Wait()
			end
		end
		log("GATE|started|hallway guy live")
	end)
end

-- fallback geometry (RacBasement init.server.lua section 5, rooms with 0.8 walls) if the parts can't be measured
local FALLBACK = {
	DeadEnd1 = { x0 = -32.0, x1 = -20.8, z0 = 2.0, z1 = 6.0, ceil = -4.4 },
	DeadEnd2 = { x0 = -40.0, x1 = -32.8, z0 = 2.7, z1 = 5.3, ceil = -8.8 },
	DeadEnd3 = { x0 = -46.0, x1 = -40.4, z0 = 2.9, z1 = 5.1, ceil = -9.6 },
}
local FLOOR_Y = -16

---------------------------------------------------------------- 1. find the narrowing hallway and measure it
local basement, rooms
do
	local t0 = os.clock()
	while os.clock() - t0 < 120 do
		basement = workspace:FindFirstChild("RacBasement")
		local r = basement and basement:FindFirstChild("Rooms")
		if r and r:FindFirstChild("DeadEnd1") and r:FindFirstChild("DeadEnd2") and r:FindFirstChild("DeadEnd3") then
			rooms = r
			break
		end
		task.wait(0.5)
	end
end
if not rooms then
	log("WARN|Workspace.RacBasement.Rooms.DeadEnd1..3 not found after 120s, using fallback numbers")
end
task.wait(0.3)

local function measure(name)
	local fb = FALLBACK[name]
	local m = rooms and rooms:FindFirstChild(name)
	if not m then
		return fb, false
	end
	local z0, z1, x0, ceil, floorTop = -math.huge, math.huge, -math.huge, math.huge, -math.huge
	for _, p in ipairs(m:GetChildren()) do
		if p:IsA("BasePart") then
			local hx, hy, hz = p.Size.X / 2, p.Size.Y / 2, p.Size.Z / 2
			if p.Name == "WallS" then
				z0 = math.max(z0, p.Position.Z + hz)
			elseif p.Name == "WallN" then
				z1 = math.min(z1, p.Position.Z - hz)
			elseif p.Name == "WallW" then
				x0 = math.max(x0, p.Position.X + hx)
			elseif p.Name == "Ceiling" then
				ceil = math.min(ceil, p.Position.Y - hy)
			elseif p.Name == "Floor" then
				floorTop = math.max(floorTop, p.Position.Y + hy)
			end
		end
	end
	local ok = z0 > -math.huge and z1 < math.huge and x0 > -math.huge and ceil < math.huge
	if not ok then
		return fb, false
	end
	return { x0 = x0, x1 = fb.x1, z0 = z0, z1 = z1, ceil = ceil, floor = floorTop }, true
end
local H = {}
for _, nm in ipairs({ "DeadEnd1", "DeadEnd2", "DeadEnd3" }) do
	local g, measured = measure(nm)
	H[nm] = g
	log("HALL|%s|x %.2f..%.2f z %.2f..%.2f|width %.2f|ceiling %.2f (%.1f above floor)|%s", nm, g.x0, g.x1, g.z0, g.z1,
		g.z1 - g.z0, g.ceil, g.ceil - FLOOR_Y, measured and "measured from walls" or "FALLBACK numbers")
end
if H.DeadEnd1.floor and H.DeadEnd1.floor > -math.huge then
	FLOOR_Y = H.DeadEnd1.floor
end
log("HALL|found the narrowing dead-end hall: widths %.2f -> %.2f -> %.2f, ceiling %.1f -> %.1f -> %.1f above floor Y %.2f",
	H.DeadEnd1.z1 - H.DeadEnd1.z0, H.DeadEnd2.z1 - H.DeadEnd2.z0, H.DeadEnd3.z1 - H.DeadEnd3.z0,
	H.DeadEnd1.ceil - FLOOR_Y, H.DeadEnd2.ceil - FLOOR_Y, H.DeadEnd3.ceil - FLOOR_Y, FLOOR_Y)

---------------------------------------------------------------- 2. placement: back to DeadEnd1's south wall, at its west end
local seg = H.DeadEnd1
local up = Vector3.yAxis
local fwd = Vector3.new(0, 0, 1) -- he faces north, across the hall
local left = up:Cross(fwd) -- +X: his left side points back toward the way you come in
local O
local function W(f, y, s)
	return O + fwd * f + up * y + left * s
end

local okOverlap, params = pcall(function()
	local inc = {}
	if basement then
		table.insert(inc, basement)
	end
	for _, nm in ipairs({ "RacBasementScares", "RacLaundry", "RacCaptive" }) do
		local f = workspace:FindFirstChild(nm)
		if f then
			table.insert(inc, f)
		end
	end
	local p = OverlapParams.new()
	p.FilterType = Enum.RaycastFilterType.Include
	p.FilterDescendantsInstances = inc
	return p
end)
local function blockersAt(o)
	if not okOverlap then
		return 0, ""
	end
	O = o
	local n, names, seen = 0, {}, {}
	local boxes = {
		{ f0 = 0.04, f1 = 1.75, y0 = 0.05, y1 = 1.75, s0 = -0.8, s1 = 0.8 }, -- seat, legs, feet, arms
		{ f0 = 0.04, f1 = 1.0, y0 = 1.75, y1 = 3.35, s0 = -0.9, s1 = 0.9 }, -- torso, shoulders, head, hair
	}
	for _, b in ipairs(boxes) do
		local c = W((b.f0 + b.f1) / 2, (b.y0 + b.y1) / 2, (b.s0 + b.s1) / 2)
		local size = Vector3.new(b.s1 - b.s0, b.y1 - b.y0, b.f1 - b.f0) -- left is +X, fwd is +Z
		for _, p in ipairs(workspace:GetPartBoundsInBox(CFrame.new(c), size, params)) do
			if not seen[p] and (p.CanCollide or p.Transparency < 1) then
				seen[p] = true
				n += 1
				table.insert(names, p:GetFullName())
			end
		end
	end
	return n, table.concat(names, ",")
end

local best, bestN, bestNames = nil, math.huge, ""
for _, dx in ipairs({ 1.3, 1.7, 2.1, 2.6, 3.2, 3.9 }) do -- studs east of DeadEnd1's west wall
	local o = Vector3.new(seg.x0 + dx, FLOOR_Y, seg.z0)
	local n, names = blockersAt(o)
	if n < bestN then
		best, bestN, bestNames = o, n, names
	end
	if n == 0 then
		break
	end
end
O = best
log("PLACE|origin %.2f,%.2f,%.2f|back to DeadEnd1 south wall Z %.2f, %.2f studs from its west wall X %.2f (DeadEnd2 opening)|faces +Z|overlap blockers %d%s",
	O.X, O.Y, O.Z, seg.z0, O.X - seg.x0, seg.x0, bestN, bestN > 0 and ("|WARN " .. bestNames) or "")

---------------------------------------------------------------- 3. part helpers
local root = Instance.new("Model")
root.Name = "RacHallwayGuy"
local G = {}
for _, nm in ipairs({ "Body", "Head", "Hair", "Arms", "Hands", "Legs", "Trunks" }) do
	local f = Instance.new("Model")
	f.Name = nm
	f.Parent = root
	G[nm] = f
end
local partCount = 0
local SMOOTH = Enum.SurfaceType.Smooth
local Mat = Enum.Material
local function mk(parent, name, size, cf, color, mat, group, props)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.CastShadow = true
	p.Size = Vector3.new(math.max(size.X, 0.02), math.max(size.Y, 0.02), math.max(size.Z, 0.02))
	p.CFrame = cf
	p.Color = color
	p.Material = mat or Mat.SmoothPlastic
	p.TopSurface = SMOOTH
	p.BottomSurface = SMOOTH
	if group then
		p:SetAttribute("HgGroup", group)
	end
	if props then
		for k, v in pairs(props) do
			p[k] = v
		end
	end
	p.Parent = parent
	partCount += 1
	return p
end
local function ell(parent, name, size, cf, color, mat, group)
	local p = mk(parent, name, size, cf, color, mat, group)
	local sm = Instance.new("SpecialMesh")
	sm.MeshType = Enum.MeshType.Sphere
	sm.Parent = p
	return p
end
local function ball(parent, name, pos, d, color, mat, group)
	return mk(parent, name, Vector3.new(d, d, d), CFrame.new(pos), color, mat, group, { Shape = Enum.PartType.Ball })
end
local function cyl(parent, name, a, b, d, color, mat, group)
	local v = b - a
	local len = math.max(v.Magnitude, 0.02)
	local dir = len > 0.02 and v.Unit or Vector3.xAxis
	local upHint = math.abs(dir.Y) > 0.98 and Vector3.xAxis or Vector3.yAxis
	local cf = CFrame.lookAt((a + b) / 2, (a + b) / 2 + dir, upHint) * CFrame.Angles(0, math.rad(90), 0)
	return mk(parent, name, Vector3.new(len, d, d), cf, color, mat, group, { Shape = Enum.PartType.Cylinder })
end
-- a CFrame whose Y axis is upv and whose front (-Z) faces fwdv as closely as possible
local function frame(pos, upv, fwdv)
	upv = upv.Unit
	local f = fwdv - upv * fwdv:Dot(upv)
	if f.Magnitude < 1e-3 then
		f = (math.abs(upv.Y) < 0.9) and Vector3.yAxis or Vector3.xAxis
		f = f - upv * f:Dot(upv)
	end
	local back = -f.Unit
	return CFrame.fromMatrix(pos, upv:Cross(back), upv, back)
end
local function segBox(parent, name, a, b, w, d, color, mat, group, fwdv)
	return mk(parent, name, Vector3.new(w, (b - a).Magnitude, d), frame((a + b) / 2, b - a, fwdv), color, mat, group)
end
local function segEll(parent, name, a, b, w, d, color, mat, group, fwdv)
	return ell(parent, name, Vector3.new(w, (b - a).Magnitude, d), frame((a + b) / 2, b - a, fwdv), color, mat, group)
end
local function ik(A, C, a, b, pole)
	local v = C - A
	local d = math.clamp(v.Magnitude, math.abs(a - b) + 1e-3, a + b - 1e-3)
	local dir = v.Unit
	local x = (a * a - b * b + d * d) / (2 * d)
	local h = math.sqrt(math.max(a * a - x * x, 0))
	local p = pole - A
	p = p - dir * p:Dot(dir)
	p = p.Magnitude > 1e-4 and p.Unit or up
	return A + dir * x + p * h
end
local function chain(parent, name, pts, d0, d1, color, group)
	local n = #pts
	for i = 1, n - 1 do
		local dA = d0 + (d1 - d0) * (i - 1) / math.max(n - 2, 1)
		cyl(parent, name .. "Seg" .. i, pts[i], pts[i + 1], dA, color, Mat.SmoothPlastic, group)
		ball(parent, name .. "Knuckle" .. i, pts[i + 1], dA, color, Mat.SmoothPlastic, group)
	end
end

---------------------------------------------------------------- 4. palette (pale, washed-out)
local SKIN = Color3.fromRGB(222, 176, 140)
local SKIN_SH = Color3.fromRGB(180, 134, 104)
local SKIN_LT = Color3.fromRGB(234, 194, 160)
local SKIN_DK = Color3.fromRGB(150, 104, 82)
local SOCKET = Color3.fromRGB(10, 8, 10)
local RING = Color3.fromRGB(78, 64, 74)
local PUPIL = Color3.fromRGB(112, 108, 96)
local LIP = Color3.fromRGB(150, 128, 128)
local MOUTH = Color3.fromRGB(40, 22, 26)
local TEETH = Color3.fromRGB(196, 188, 158)
local VEIN = Color3.fromRGB(128, 140, 160)
local BLOND = {
	Color3.fromRGB(226, 202, 128),
	Color3.fromRGB(206, 174, 98),
	Color3.fromRGB(238, 218, 156),
	Color3.fromRGB(178, 144, 76),
}
local TRUNKS = Color3.fromRGB(128, 44, 42)
local TRUNKS_DK = Color3.fromRGB(92, 32, 32)
local STRIPE = Color3.fromRGB(196, 190, 176)
local NAIL = Color3.fromRGB(176, 168, 146)
local DIRT = Color3.fromRGB(96, 88, 74)

local rng = Random.new(1503)

---------------------------------------------------------------- 5. torso, trunks, invisible hitbox
local NECK = W(0.34, 2.22, 0)
local SPINE = W(0.42, 0.5, 0)
local okT, errT = pcall(function()
	local b = G.Body
	segEll(b, "Abdomen", W(0.4, 0.55, 0), W(0.33, 1.4, 0), 0.8, 0.48, SKIN, Mat.SmoothPlastic, "upper", fwd)
	segEll(b, "Ribcage", W(0.31, 1.15, 0), W(0.29, 2.02, 0), 0.98, 0.56, SKIN, Mat.SmoothPlastic, "upper", fwd)
	for _, s in ipairs({ 1, -1 }) do
		ell(b, "Pec", Vector3.new(0.42, 0.3, 0.12), frame(W(0.53, 1.74, 0.22 * s), up, fwd), SKIN_LT, Mat.SmoothPlastic, "upper")
		ball(b, "Nipple", W(0.6, 1.68, 0.25 * s), 0.05, SKIN_DK, Mat.SmoothPlastic, "upper")
		for i = 1, 4 do -- ribs showing through
			local y = 1.5 - i * 0.1
			segBox(b, "Rib", W(0.56 - i * 0.008, y, 0.13 * s), W(0.43, y - 0.07, 0.43 * s), 0.035, 0.03, SKIN_SH, Mat.SmoothPlastic, "upper", fwd)
		end
		segBox(b, "Collarbone", W(0.5, 2.02, 0.07 * s), W(0.37, 2.07, 0.5 * s), 0.06, 0.06, SKIN_LT, Mat.SmoothPlastic, "upper", up)
		ball(b, "Shoulder", W(0.3, 1.97, 0.56 * s), 0.42, SKIN, Mat.SmoothPlastic, "upper")
		segEll(b, "Oblique", W(0.5, 0.75, 0.3 * s), W(0.42, 1.25, 0.36 * s), 0.12, 0.08, SKIN_SH, Mat.SmoothPlastic, "upper", fwd)
		segBox(b, "HipBone", W(0.6, 0.78, 0.2 * s), W(0.66, 0.6, 0.08 * s), 0.035, 0.03, SKIN_SH, Mat.SmoothPlastic, "upper", fwd)
	end
	segBox(b, "Sternum", W(0.58, 1.95, 0), W(0.6, 1.45, 0), 0.05, 0.03, SKIN_SH, Mat.SmoothPlastic, "upper", fwd)
	segBox(b, "AbLine", W(0.63, 1.38, 0), W(0.64, 0.78, 0), 0.03, 0.025, SKIN_SH, Mat.SmoothPlastic, "upper", fwd)
	ball(b, "Navel", W(0.635, 0.9, 0), 0.05, SKIN_DK, Mat.SmoothPlastic, "upper")
	cyl(b, "Neck", W(0.32, 1.98, 0), NECK + fwd * 0.04 + up * 0.18, 0.36, SKIN, Mat.SmoothPlastic, "head")
	segBox(b, "NeckTendonL", W(0.44, 2.0, 0.08), NECK + fwd * 0.14 + up * 0.16 + left * 0.04, 0.04, 0.04, SKIN_SH, Mat.SmoothPlastic, "head", fwd)
	segBox(b, "NeckTendonR", W(0.44, 2.0, -0.08), NECK + fwd * 0.14 + up * 0.16 - left * 0.04, 0.04, 0.04, SKIN_SH, Mat.SmoothPlastic, "head", fwd)
	segBox(b, "Veins", W(0.58, 1.6, 0.32), W(0.5, 1.3, 0.4), 0.025, 0.02, VEIN, Mat.SmoothPlastic, "upper", fwd)

	local t = G.Trunks
	ell(t, "Seat", Vector3.new(0.94, 0.52, 0.78), frame(W(0.45, 0.42, 0), up, fwd), TRUNKS, Mat.Fabric, nil)
	ell(t, "Waistband", Vector3.new(0.86, 0.09, 0.62), frame(W(0.42, 0.66, 0), up, fwd), TRUNKS_DK, Mat.Fabric, nil)
	for _, s in ipairs({ 1, -1 }) do
		cyl(t, "Drawstring", W(0.72, 0.66, 0.05 * s), W(0.77, 0.47, 0.08 * s), 0.035, STRIPE, Mat.Fabric, nil)
		ball(t, "DrawstringTip", W(0.77, 0.47, 0.08 * s), 0.05, STRIPE, Mat.Fabric, nil)
	end

	-- one invisible collider around his torso only (back to the wall), so you can't walk through him
	mk(root, "BodyHitbox", Vector3.new(1.3, 2.3, 0.9), CFrame.new(W(0.47, 1.18, 0)), Color3.new(0, 0, 0), Mat.SmoothPlastic, nil,
		{ Transparency = 1, CanCollide = true, CastShadow = false })
end)
if not okT then
	log("FAILED|torso|%s", tostring(errT))
end

---------------------------------------------------------------- 6. legs and bare feet (knees up)
local KNEE = {}
local okL, errL = pcall(function()
	for _, s in ipairs({ 1, -1 }) do
		local m = Instance.new("Model")
		m.Name = s > 0 and "LegL" or "LegR"
		m.Parent = G.Legs
		local out = left * s
		local Hp = W(0.46, 0.42, 0.3 * s)
		local A = W(1.1, 0.2, (0.3 + 0.02 * s) * s)
		local K = ik(Hp, A, 1.18, 1.16, Hp + up * 1.3 + fwd * 0.35 + out * 0.12)
		KNEE[s] = K
		local th = K - Hp
		cyl(G.Trunks, "TrunksLeg", Hp, Hp + th * 0.5, 0.58, TRUNKS, Mat.Fabric, nil)
		cyl(G.Trunks, "TrunksHem", Hp + th * 0.48, Hp + th * 0.53, 0.6, TRUNKS_DK, Mat.Fabric, nil)
		segBox(G.Trunks, "SideStripe", Hp + out * 0.27 + up * 0.05, Hp + th * 0.48 + out * 0.29, 0.05, 0.03, STRIPE, Mat.Fabric, nil, out)
		cyl(m, "Thigh", Hp + th * 0.45, K, 0.42, SKIN, Mat.SmoothPlastic, nil)
		ball(m, "Knee", K, 0.38, SKIN, Mat.SmoothPlastic, nil)
		local sh = A - K
		local kf = (th.Unit - sh.Unit)
		kf = kf.Magnitude > 1e-3 and kf.Unit or up
		ell(m, "Kneecap", Vector3.new(0.2, 0.22, 0.12), frame(K + kf * 0.16, kf, fwd), SKIN_LT, Mat.SmoothPlastic, nil)
		cyl(m, "ShinUpper", K, K + sh * 0.55, 0.33, SKIN, Mat.SmoothPlastic, nil)
		cyl(m, "ShinLower", K + sh * 0.5, A, 0.26, SKIN, Mat.SmoothPlastic, nil)
		segEll(m, "Calf", K + sh * 0.12 - fwd * 0.08, K + sh * 0.6 - fwd * 0.05, 0.36, 0.3, SKIN_SH, Mat.SmoothPlastic, nil, fwd)
		segBox(m, "ShinBone", K + sh * 0.15 + fwd * 0.15, K + sh * 0.85 + fwd * 0.12, 0.04, 0.03, SKIN_LT, Mat.SmoothPlastic, nil, fwd)
		ball(m, "AnkleBone", A + out * 0.13 + up * 0.02, 0.1, SKIN_LT, Mat.SmoothPlastic, nil)
		-- bare foot, flat on the floor, toes pointing forward
		local heel = A - fwd * 0.08 + up * -0.07
		ball(m, "Heel", heel, 0.24, SKIN, Mat.SmoothPlastic, nil)
		local toeLine = W(1.55, 0.07, (0.32 + 0.02 * s) * s)
		segEll(m, "Foot", heel, toeLine, 0.34, 0.16, SKIN, Mat.SmoothPlastic, nil, up)
		segEll(m, "Arch", heel + fwd * 0.12 + up * 0.04, toeLine - fwd * 0.12 + up * 0.03, 0.22, 0.14, SKIN_LT, Mat.SmoothPlastic, nil, up)
		segBox(m, "Grime", heel + fwd * 0.05 - up * 0.07, toeLine - up * 0.05, 0.28, 0.02, DIRT, Mat.SmoothPlastic, nil, up)
		local toes = { { -0.13, 0.11, 0.06 }, { -0.065, 0.08, 0.04 }, { 0, 0.072, 0.02 }, { 0.06, 0.064, 0 }, { 0.115, 0.058, -0.02 } }
		for i, tt in ipairs(toes) do
			local p = toeLine + fwd * (0.05 + tt[3]) + out * (-tt[1]) + up * 0.0
			ball(m, "Toe" .. i, p, tt[2], SKIN, Mat.SmoothPlastic, nil)
			mk(m, "Toenail" .. i, Vector3.new(tt[2] * 0.6, 0.015, tt[2] * 0.5), CFrame.new(p + up * tt[2] * 0.42 + fwd * tt[2] * 0.15), NAIL, Mat.SmoothPlastic, nil)
		end
	end
end)
if not okL then
	log("FAILED|legs|%s", tostring(errL))
end

---------------------------------------------------------------- 7. arms draped over the knees, hands hanging
local okA, errA = pcall(function()
	for _, s in ipairs({ 1, -1 }) do
		local m = Instance.new("Model")
		m.Name = s > 0 and "ArmL" or "ArmR"
		m.Parent = G.Arms
		local out = left * s
		local K = KNEE[s] or W(0.8, 1.4, 0.32 * s)
		local Sh = W(0.3, 1.95, 0.6 * s)
		local Wr = K + fwd * 0.3 + up * 0.12 - out * (0.06 + 0.04 * s)
		local E = ik(Sh, Wr, 0.98, 0.92, Sh + out * 0.7 - up * 0.5 - fwd * 0.1)
		cyl(m, "UpperArm", Sh, E, 0.31, SKIN, Mat.SmoothPlastic, nil)
		segEll(m, "Bicep", Sh + (E - Sh) * 0.2, Sh + (E - Sh) * 0.75, 0.3, 0.32, SKIN, Mat.SmoothPlastic, nil, fwd)
		ball(m, "Elbow", E, 0.29, SKIN_SH, Mat.SmoothPlastic, nil)
		cyl(m, "Forearm", E, Wr, 0.25, SKIN, Mat.SmoothPlastic, nil)
		segBox(m, "ForearmVein", E + (Wr - E) * 0.2 + up * 0.11, Wr + up * 0.09 - (Wr - E).Unit * 0.12, 0.025, 0.02, VEIN, Mat.SmoothPlastic, nil, up)
		ball(m, "Wrist", Wr, 0.22, SKIN, Mat.SmoothPlastic, nil)
		-- limp hand hanging past the knee
		local h = Instance.new("Model")
		h.Name = s > 0 and "HandL" or "HandR"
		h.Parent = G.Hands
		local hd = (-up * 0.85 + fwd * 0.45).Unit
		local across = out:Cross(hd).Unit
		local palmN = -fwd:Cross(across).Unit
		if palmN:Dot(fwd) > 0 then
			palmN = -palmN
		end
		segBox(h, "Palm", Wr + hd * 0.06, Wr + hd * 0.34, 0.3, 0.1, SKIN, Mat.SmoothPlastic, nil, palmN)
		for i, o in ipairs({ -0.11, -0.037, 0.037, 0.11 }) do
			local L = ({ 0.84, 1.02, 1.1, 0.98 })[i]
			local k0 = Wr + hd * 0.36 + across * o
			local k1 = k0 + hd * 0.16 * L + palmN * 0.02
			local k2 = k1 + (hd * 0.8 + palmN * 0.6).Unit * 0.12 * L
			local k3 = k2 + (hd * 0.5 + palmN).Unit * 0.09 * L
			chain(h, "Finger" .. i, { k0, k1, k2, k3 }, 0.062, 0.05, SKIN)
			mk(h, "Nail" .. i, Vector3.new(0.045, 0.06, 0.012), frame(k3 - palmN * 0.03, hd, -palmN), NAIL, Mat.SmoothPlastic, nil)
		end
		chain(h, "Thumb", { Wr + hd * 0.1 + across * -0.15, Wr + hd * 0.24 + across * -0.18 + palmN * 0.06, Wr + hd * 0.34 + across * -0.14 + palmN * 0.12 }, 0.075, 0.065, SKIN)
	end
end)
if not okA then
	log("FAILED|arms|%s", tostring(errA))
end

---------------------------------------------------------------- 8. head: tilted, hollow eyes, wrong smile
-- head basis: turned a little toward the way you come in (+X), rolled onto his right shoulder, chin slightly down
local HR = CFrame.fromAxisAngle(up, math.rad(24)) * CFrame.fromAxisAngle(fwd, math.rad(-23)) * CFrame.fromAxisAngle(left, math.rad(6))
local hF, hU, hL = HR:VectorToWorldSpace(fwd), HR:VectorToWorldSpace(up), HR:VectorToWorldSpace(left)
local function Hd(f, y, s)
	return NECK + hF * f + hU * y + hL * s
end
local function hframe(pos)
	return frame(pos, hU, hF)
end
local CRANIUM
local okH, errH = pcall(function()
	local h = G.Head
	CRANIUM = ell(h, "Cranium", Vector3.new(0.86, 0.98, 0.96), hframe(Hd(0.08, 0.6, 0)), SKIN, Mat.SmoothPlastic, "head")
	ell(h, "Jaw", Vector3.new(0.66, 0.44, 0.64), hframe(Hd(0.2, 0.28, 0)), SKIN, Mat.SmoothPlastic, "head")
	ball(h, "Chin", Hd(0.43, 0.17, 0), 0.22, SKIN, Mat.SmoothPlastic, "head")
	ell(h, "Forehead", Vector3.new(0.7, 0.3, 0.2), hframe(Hd(0.44, 0.86, 0)), SKIN_LT, Mat.SmoothPlastic, "head")
	ell(h, "Brow", Vector3.new(0.64, 0.09, 0.14), hframe(Hd(0.48, 0.72, 0)), SKIN_SH, Mat.SmoothPlastic, "head")
	for _, s in ipairs({ 1, -1 }) do
		-- hollow eyes: black sockets with bruised rings, a dull pinprick far inside
		ell(h, "EyeRing", Vector3.new(0.26, 0.21, 0.08), hframe(Hd(0.475, 0.59, 0.16 * s)), RING, Mat.SmoothPlastic, "head")
		ell(h, "EyeSocket", Vector3.new(0.2, 0.15, 0.09), hframe(Hd(0.5, 0.595, 0.16 * s)), SOCKET, Mat.SmoothPlastic, "head")
		ball(h, "Pinprick", Hd(0.548, 0.585, 0.15 * s), 0.03, PUPIL, Mat.SmoothPlastic, "head")
		ell(h, "EyeBag", Vector3.new(0.2, 0.06, 0.06), hframe(Hd(0.5, 0.5, 0.17 * s)), SKIN_SH, Mat.SmoothPlastic, "head")
		segEll(h, "Eyebrow", Hd(0.53, 0.7, 0.07 * s), Hd(0.5, 0.735, 0.27 * s), 0.05, 0.04, BLOND[2], Mat.SmoothPlastic, "head", hF)
		ell(h, "Cheekbone", Vector3.new(0.18, 0.11, 0.2), hframe(Hd(0.35, 0.47, 0.28 * s)), SKIN_LT, Mat.SmoothPlastic, "head")
		ell(h, "HollowCheek", Vector3.new(0.13, 0.18, 0.06), hframe(Hd(0.44, 0.32, 0.25 * s)), SKIN_SH, Mat.SmoothPlastic, "head")
		ell(h, "Ear", Vector3.new(0.08, 0.27, 0.18), hframe(Hd(0.05, 0.55, 0.44 * s)), SKIN, Mat.SmoothPlastic, "head")
		ell(h, "EarInner", Vector3.new(0.03, 0.15, 0.09), hframe(Hd(0.07, 0.55, 0.475 * s)), SKIN_SH, Mat.SmoothPlastic, "head")
		ball(h, "Nostril", Hd(0.6, 0.41, 0.035 * s), 0.04, MOUTH, Mat.SmoothPlastic, "head")
	end
	segEll(h, "Nose", Hd(0.53, 0.6, 0), Hd(0.6, 0.43, 0), 0.1, 0.13, SKIN, Mat.SmoothPlastic, "head", hF)
	ball(h, "NoseTip", Hd(0.615, 0.44, 0), 0.1, SKIN_LT, Mat.SmoothPlastic, "head")
	-- the wrong smile: too wide, corners pulled up unevenly, a sliver of teeth
	local pts = {
		Hd(0.47, 0.335, 0.2), Hd(0.5, 0.3, 0.14), Hd(0.52, 0.285, 0.07), Hd(0.53, 0.282, 0),
		Hd(0.52, 0.287, -0.07), Hd(0.5, 0.3, -0.14), Hd(0.475, 0.32, -0.19),
	}
	for i = 1, #pts - 1 do
		segBox(h, "SmileLine", pts[i], pts[i + 1], 0.035, 0.03, MOUTH, Mat.SmoothPlastic, "head", hF)
	end
	segBox(h, "Teeth", Hd(0.515, 0.297, 0.1), Hd(0.515, 0.297, -0.1), 0.028, 0.02, TEETH, Mat.SmoothPlastic, "head", hF)
	segEll(h, "UpperLip", Hd(0.52, 0.31, 0.13), Hd(0.52, 0.31, -0.13), 0.04, 0.05, LIP, Mat.SmoothPlastic, "head", hF)
	segEll(h, "LowerLip", Hd(0.51, 0.262, 0.1), Hd(0.51, 0.262, -0.1), 0.045, 0.05, LIP, Mat.SmoothPlastic, "head", hF)
	ball(h, "SmileDimpleL", Hd(0.47, 0.35, 0.215), 0.04, SKIN_SH, Mat.SmoothPlastic, "head")
	ball(h, "SmileDimpleR", Hd(0.47, 0.33, -0.205), 0.04, SKIN_SH, Mat.SmoothPlastic, "head")
end)
if not okH then
	log("FAILED|head|%s", tostring(errH))
end

---------------------------------------------------------------- 9. blonde curly hair: lots of small curl clumps
local curls = 0
local okHair, errHair = pcall(function()
	local hh = G.Hair
	local C = Hd(0.06, 0.62, 0)
	local RF, RU, RS = 0.5, 0.52, 0.45
	local n = 170
	local ga = math.pi * (3 - math.sqrt(5))
	-- rb64a: halve the curl clumps (212 -> 106). Drop every other scalp clump and the small CurlLoop
	-- overlays, and enlarge the remaining scalp clumps by CURL_SCALE so they cover the gaps. Every rng draw is kept in the same
	-- order, so the ringlets and nape curls keep exactly their old look.
	local CURL_SCALE = 1.35
	local scalpIdx = 0
	for i = 0, n - 1 do
		local yN = 1 - (i + 0.5) / n * 1.25 -- from the crown down to a bit below the equator
		local r = math.sqrt(math.max(1 - yN * yN, 0))
		local th = i * ga
		local fN, sN = math.cos(th) * r, math.sin(th) * r
		-- keep the face clear: skip the front below the hairline, and below the ears at the sides
		local skip = (fN > 0.35 and yN < 0.42) or (yN < -0.05 and fN > -0.2) or (yN < -0.2)
		if not skip then
			local j = 1 + rng:NextNumber(-0.04, 0.1)
			local p = C + hF * (fN * RF * j) + hU * (yN * RU * j) + hL * (sN * RS * j)
			local d = rng:NextNumber(0.15, 0.24)
			local curlColor = BLOND[rng:NextInteger(1, #BLOND)]
			local hasLoop = rng:NextNumber() < 0.35
			if hasLoop then
				rng:NextInteger(1, #BLOND) -- colour draw kept so later curls keep their old look
			end
			scalpIdx += 1
			if scalpIdx % 2 == 1 then -- rb64a: keep every other scalp clump, enlarged
				d *= CURL_SCALE
				ball(hh, "Curl", p, d, curlColor, Mat.SmoothPlastic, "head")
				curls += 1
				-- rb64a: the small CurlLoop overlays are not built any more (their rng draws are still made above)
			end
		end
	end
	-- ringlets falling over the forehead and by the ears
	for k = 1, 9 do
		local s = -0.3 + (k - 1) * 0.075
		local base = Hd(0.47 - math.abs(s) * 0.35, 0.94, s)
		local p = base
		for q = 1, 3 do
			p = p + hF * (0.015 * q) - hU * 0.07 + hL * (rng:NextNumber(-0.03, 0.03))
			ball(hh, "Ringlet", p, 0.12 - q * 0.015, BLOND[rng:NextInteger(1, #BLOND)], Mat.SmoothPlastic, "head")
			curls += 1
		end
	end
	for _, s in ipairs({ 1, -1 }) do
		local p = Hd(0.02, 0.62, 0.44 * s)
		for q = 1, 4 do
			p = p - hU * 0.08 + hL * (0.012 * s)
			ball(hh, "SideRinglet", p, 0.14 - q * 0.015, BLOND[rng:NextInteger(1, #BLOND)], Mat.SmoothPlastic, "head")
			curls += 1
		end
	end
	for k = 1, 7 do -- nape curls
		local s = -0.27 + (k - 1) * 0.09
		ball(hh, "NapeCurl", Hd(-0.32, 0.2 + rng:NextNumber(-0.03, 0.03), s), rng:NextNumber(0.14, 0.19), BLOND[rng:NextInteger(1, #BLOND)], Mat.SmoothPlastic, "head")
		curls += 1
	end
end)
if not okHair then
	log("FAILED|hair|%s", tostring(errHair))
end

---------------------------------------------------------------- 10. voice
local voice = Instance.new("Sound")
voice.Name = "HallwayGuyVoice"
voice.Volume = 1.6
voice.RollOffMode = Enum.RollOffMode.InverseTapered
voice.RollOffMinDistance = 6
voice.RollOffMaxDistance = 30
voice.Looped = false
local voiceOk = typeof(VOICE_ID) == "string" and VOICE_ID ~= "" and VOICE_ID ~= "rbxassetid://0" and VOICE_ID:match("%d+") ~= nil
	and VOICE_ID:match("%d+") ~= "0"
if voiceOk then
	voice.SoundId = VOICE_ID
else
	-- Use the existing metal hinge cue for the turn until Gabe's VO is available.
	voice.SoundId = "rbxassetid://9116604192"
	voice.PlaybackSpeed = 0.67
	voice.Volume = 0.32
end
voice.Parent = CRANIUM or root

---------------------------------------------------------------- 11. finish, measure the walkway, audit
local headFlat = Vector3.new(hF.X, 0, hF.Z)
headFlat = headFlat.Magnitude > 1e-3 and headFlat.Unit or fwd
root:SetAttribute("PivotSpine", SPINE)
root:SetAttribute("PivotNeck", NECK)
root:SetAttribute("AxisSide", left)
root:SetAttribute("HeadFwdFlat", headFlat)
root:SetAttribute("VoiceReady", voice.SoundId ~= "")
root.Parent = workspace

local maxF, maxTop, minBottom = -math.huge, -math.huge, math.huge
local lights, neons, doorNames, guis, n = 0, 0, 0, 0, 0
for _, d in ipairs(root:GetDescendants()) do
	if d:IsA("Light") then
		lights += 1
	end
	if d:IsA("SurfaceGui") or d:IsA("BillboardGui") then
		guis += 1
	end
	if string.find(string.lower(d.Name), "door", 1, true) then
		doorNames += 1
	end
	if d:IsA("BasePart") then
		n += 1
		if d.Material == Enum.Material.Neon then
			neons += 1
		end
		local cf, sz = d.CFrame, d.Size / 2
		local function ext(axis)
			return math.abs(cf.RightVector:Dot(axis)) * sz.X + math.abs(cf.UpVector:Dot(axis)) * sz.Y + math.abs(cf.LookVector:Dot(axis)) * sz.Z
		end
		if d.Transparency < 1 then
			maxF = math.max(maxF, (d.Position - O):Dot(fwd) + ext(fwd))
		end
		maxTop = math.max(maxTop, d.Position.Y + ext(up))
		minBottom = math.min(minBottom, d.Position.Y - ext(up))
	end
end
local hallW = seg.z1 - seg.z0
local clear = hallW - maxF
log("WIDTH|DeadEnd1 at X %.2f: wall to wall %.2f studs|figure reaches %.2f from the south wall|clear walkway %.2f (DeadEnd2 behind him is %.2f, DeadEnd3 %.2f)|%s",
	O.X, hallW, maxF, clear, H.DeadEnd2.z1 - H.DeadEnd2.z0, H.DeadEnd3.z1 - H.DeadEnd3.z0,
	clear >= (H.DeadEnd2.z1 - H.DeadEnd2.z0) - 0.4 and "ok, passable" or "INFO narrow (expected: Gabe wants him in the narrowing hall)")
log("AUDIT|parts %d (curl clumps %d)|lights %d|neon %d|guis %d|'door' names %d|Y %.2f..%.2f (below floor 1: %s)|voice %s|hitbox collides, detail parts CanCollide off",
	n, curls, lights, neons, guis, doorNames, minBottom, maxTop, maxTop < 0 and "yes" or "NO", voiceOk and VOICE_ID or "missing id")
root:SetAttribute("Built", true)
log("DONE|%s|%d parts in %.2fs", (okT and okL and okA and okH and okHair) and "ok" or "with failures", n, os.clock() - T0)
