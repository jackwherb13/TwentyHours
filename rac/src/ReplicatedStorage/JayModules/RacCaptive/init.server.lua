-- RacCaptive (Script, RunContext = Server via init.meta.json)  -- Grok Bot "RAC builder", Dec 17 2026 (cap1)
-- Gabe (Dec 17): put a detailed, creepy captive volleyball player inside the cage in the basement. The face is INVENTED
-- (not anyone's likeness): pale grey skin, hollow sunken eye sockets with dark rings, gaunt cheeks, cracked lips,
-- shaggy brown hair. Dark green sleeveless GEORGE MASON #15 jersey with the green/lime/yellow/lime/green band.
--
-- Where: Workspace.RacBasement.Props.Cage3 (built by RacBasement: posts X -6.2..-2.8, Z 33.4..39.2, floor Y -16, gate
-- face X -6.2 toward the walkway). He sits slumped in the cage's north-west corner, back against the north bars, left
-- side against the gate bars, knees up, left hand gripping a gate bar above his head, right arm hanging over his knee,
-- head hanging and turned toward the walkway. The cage's crates and old ball cart are left alone (the spot is checked
-- for overlaps at runtime and the result is logged).
-- Built into Workspace.RacCaptive every Play. Anchored; detail parts CanCollide off, one invisible hitbox collides.
-- Horror rules: no lights, no Neon, every SurfaceGui LightInfluence 1, no "door" in any name. Sound: 9114018695
-- (curtain hardware rattle, used quietly as the cage bars rattling, 10-stud range). Never 9114826037.
-- AI: nothing here touches pathing tags; Dan never reaches the basement and Jay roams Y -3..3.
-- Idle motion (breathing, head twitch, head lifting to look at you within 9 studs) runs in RacCaptiveClient.
-- Output lines start with "RACCAPTIVE|". Rollback: delete the RacCaptive folder from JayModules.

local RunService = game:GetService("RunService")
if not RunService:IsServer() then
	return
end
if workspace:GetAttribute("RacCaptiveStarted") then
	return
end
workspace:SetAttribute("RacCaptiveStarted", true)

local function log(fmt, ...)
	print("RACCAPTIVE|" .. string.format(fmt, ...))
end

local CAGE_NAME = "Cage3"

---------------------------------------------------------------- 1. wait for RacBasement's cage and measure it
local cage, basement
do
	local t0 = os.clock()
	while os.clock() - t0 < 120 do
		basement = workspace:FindFirstChild("RacBasement")
		local props = basement and basement:FindFirstChild("Props")
		local c = props and props:FindFirstChild(CAGE_NAME)
		if c and c:FindFirstChild("Padlock") then
			cage = c
			break
		end
		task.wait(0.5)
	end
end
if not cage then
	log("FAILED|cage Workspace.RacBasement.Props.%s not found after 120s", CAGE_NAME)
	return
end
task.wait(0.3)

local posts, gateBarsAll, allBars = {}, {}, 0
for _, d in ipairs(cage:GetChildren()) do
	if d:IsA("BasePart") then
		if d.Name == "Post" then
			table.insert(posts, d)
		elseif d.Name == "Bar" then
			allBars += 1
		end
	end
end
if #posts < 4 then
	log("FAILED|cage %s has %d posts", CAGE_NAME, #posts)
	return
end
local minX, maxX, minZ, maxZ = math.huge, -math.huge, math.huge, -math.huge
local floorY, barTop = math.huge, -math.huge
for _, p in ipairs(posts) do
	minX = math.min(minX, p.Position.X)
	maxX = math.max(maxX, p.Position.X)
	minZ = math.min(minZ, p.Position.Z)
	maxZ = math.max(maxZ, p.Position.Z)
	floorY = math.min(floorY, p.Position.Y - p.Size.Y / 2)
	barTop = math.max(barTop, p.Position.Y + p.Size.Y / 2)
end
local pad = cage:FindFirstChild("Padlock")
local gateIsMin = math.abs(pad.Position.X - minX) <= math.abs(pad.Position.X - maxX)
local gateX = gateIsMin and minX or maxX
for _, d in ipairs(cage:GetChildren()) do
	if d:IsA("BasePart") and d.Name == "Bar" and math.abs(d.Position.X - gateX) < 0.05 then
		table.insert(gateBarsAll, d)
	end
end
local barHalf = gateBarsAll[1] and gateBarsAll[1].Size.X / 2 or 0.04
log("CAGE|Workspace.RacBasement.Props.%s|built by RacBasement|posts X %.2f..%.2f Z %.2f..%.2f|floor Y %.2f|bar top %.2f|gate face X %.2f (%d gate bars, padlock %.2f,%.2f,%.2f)|bars %d",
	CAGE_NAME, minX, maxX, minZ, maxZ, floorY, barTop, gateX, #gateBarsAll, pad.Position.X, pad.Position.Y, pad.Position.Z, allBars)

---------------------------------------------------------------- 2. body frame: back to the far-Z bars, left side to the gate bars
local up = Vector3.yAxis
local fwd = Vector3.new(0, 0, -1) -- he faces -Z (away from the back bars at maxZ)
local left = up:Cross(fwd) -- = -X, toward the gate face (minX)
if not gateIsMin then
	-- gate on +X: mirror so his left side still faces the gate
	fwd = Vector3.new(0, 0, 1)
	left = up:Cross(fwd)
end
local backZ = (fwd.Z < 0) and maxZ or minZ
local gateInner = gateX + (gateIsMin and barHalf or -barHalf) -- inner face of the gate bars
local backInner = backZ + (fwd.Z < 0 and -barHalf or barHalf)

local O -- body origin on the floor; set by the placement search
local function W(f, y, s)
	return O + fwd * f + up * y + left * s
end

-- placement search: origin sits BACK behind the back bars' inner face and SIDE from the gate's inner face
local okOverlap, params = pcall(function()
	local inc = {}
	for _, nm in ipairs({ "Props", "Rooms" }) do
		local f = basement:FindFirstChild(nm)
		if f then
			table.insert(inc, f)
		end
	end
	for _, nm in ipairs({ "RacBasementScares", "RacLaundry" }) do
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
local IGNORE = { Bar = true, Post = true, TopRail = true, Padlock = true }
local function blockersAt(o)
	if not okOverlap then
		return 0, ""
	end
	O = o
	local n, names = 0, {}
	local boxes = {
		{ f0 = -0.5, f1 = 1.95, y0 = 0.1, y1 = 1.6, s0 = -0.72, s1 = 0.72 }, -- seat + legs + feet
		{ f0 = -0.5, f1 = 1.0, y0 = 1.6, y1 = 3.3, s0 = -0.86, s1 = 0.84 }, -- torso, shoulders, head, left hand
	}
	local seen = {}
	for _, b in ipairs(boxes) do
		local c = W((b.f0 + b.f1) / 2, (b.y0 + b.y1) / 2, (b.s0 + b.s1) / 2)
		local size = Vector3.new(math.abs(b.s1 - b.s0), b.y1 - b.y0, math.abs(b.f1 - b.f0)) -- fwd is +-Z, left is -+X
		for _, p in ipairs(workspace:GetPartBoundsInBox(CFrame.new(c), size, params)) do
			if not IGNORE[p.Name] and not seen[p] and (p.CanCollide or p.Transparency < 1) then
				seen[p] = true
				n += 1
				table.insert(names, p:GetFullName())
			end
		end
	end
	return n, table.concat(names, ",")
end

local best, bestN, bestNames = nil, math.huge, ""
local SIDE0 = 0.84 -- origin is 0.84 studs in from the gate's inner face (left deltoid just touches the bars)
local BACK0 = 0.55 -- and 0.55 in from the back bars' inner face (his back leans on them)
for _, ds in ipairs({ 0, -0.05, 0.05, -0.1 }) do
	for _, df in ipairs({ 0, 0.05, 0.1, 0.2 }) do
		local o = Vector3.new(gateInner, floorY, backInner) + left * -(SIDE0 + ds) + fwd * (BACK0 + df)
		local n, names = blockersAt(o)
		if n < bestN then
			best, bestN, bestNames = o, n, names
		end
		if n == 0 then
			break
		end
	end
	if bestN == 0 then
		break
	end
end
O = best
log("PLACE|origin %.2f,%.2f,%.2f|faces %s|left side to gate X %.2f, back to bars Z %.2f|overlap blockers %d%s",
	O.X, O.Y, O.Z, fwd.Z < 0 and "-Z" or "+Z", gateInner, backInner, bestN, bestN > 0 and ("|WARN " .. bestNames) or "")

---------------------------------------------------------------- 3. part helpers
local root = Instance.new("Model")
root.Name = "RacCaptive"
local G = {}
for _, nm in ipairs({ "Body", "Head", "Hair", "Arms", "Hands", "Legs", "Jersey" }) do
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
	p.Size = Vector3.new(math.max(size.X, 0.02), math.max(size.Y, 0.02), math.max(size.Z, 0.02))
	p.CFrame = cf
	p.Color = color
	p.Material = mat or Mat.SmoothPlastic
	p.TopSurface = SMOOTH
	p.BottomSurface = SMOOTH
	if group then
		p:SetAttribute("CapGroup", group)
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
-- two-bone IK: joint position for root A, end C, bone lengths a, b, bending toward pole
local function ik(A, C, a, b, pole)
	local v = C - A
	local d = math.clamp(v.Magnitude, math.abs(a - b) + 1e-3, a + b - 1e-3)
	local dir = v.Unit
	local x = (a * a - b * b + d * d) / (2 * d)
	local h = math.sqrt(math.max(a * a - x * x, 0))
	local p = pole - A
	p = p - dir * p:Dot(dir)
	p = p.Magnitude > 1e-4 and p.Unit or up
	return A + dir * x + p * h, A + dir * d
end

---------------------------------------------------------------- 4. palette
local SKIN = Color3.fromRGB(204, 160, 126) -- natural skin, slightly sallow
local SKIN_SH = Color3.fromRGB(164, 122, 94)
local SKIN_LT = Color3.fromRGB(222, 182, 150)
local SOCKET = Color3.fromRGB(20, 16, 18)
local RING = Color3.fromRGB(70, 54, 62)
local LIP = Color3.fromRGB(126, 102, 106)
local CRACK = Color3.fromRGB(70, 40, 44)
local EYE = Color3.fromRGB(158, 150, 132)
local HAIR1 = Color3.fromRGB(74, 53, 36)
local HAIR2 = Color3.fromRGB(56, 40, 27)
local HAIR3 = Color3.fromRGB(90, 66, 45)
local GREEN = Color3.fromRGB(14, 70, 42)
local CREAM = Color3.fromRGB(236, 226, 196)
local GOLD = Color3.fromRGB(196, 160, 72)
local STRIPE_G = Color3.fromRGB(0, 140, 66)
local STRIPE_L = Color3.fromRGB(150, 205, 60)
local STRIPE_Y = Color3.fromRGB(240, 210, 40)
local SHORTS = Color3.fromRGB(22, 24, 30)
local SOCK = Color3.fromRGB(214, 212, 204)
local SHOE = Color3.fromRGB(32, 32, 34)
local SOLE = Color3.fromRGB(205, 202, 192)
local VEIN = Color3.fromRGB(112, 118, 134)
local SCAB = Color3.fromRGB(92, 34, 30)
local BRUISE = Color3.fromRGB(96, 78, 96)
local NAIL = Color3.fromRGB(128, 112, 88)

local function gui(part, face, ppS)
	local g = Instance.new("SurfaceGui")
	g.Name = "Print"
	g.Face = face
	g.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	g.PixelsPerStud = ppS or 160
	g.LightInfluence = 1
	g.AlwaysOnTop = false
	g.Parent = part
	return g
end
local function label(g, text, pos, size, stroke)
	local t = Instance.new("TextLabel")
	t.BackgroundTransparency = 1
	t.Position = pos
	t.Size = size
	t.Text = text
	t.TextScaled = true
	t.TextColor3 = CREAM
	t.Font = Enum.Font.SourceSansBold
	pcall(function()
		t.Font = Enum.Font.Oswald
	end)
	local s = Instance.new("UIStroke")
	s.Color = GOLD
	s.Thickness = stroke
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual
	s.Parent = t
	t.Parent = g
	return t
end

---------------------------------------------------------------- 5. torso, shorts, jersey
local ok5, err5 = pcall(function()
	local P0 = W(0.05, 0.55, 0) -- pelvis
	local P1 = W(-0.08, 1.22, 0) -- waist (slumped back against the bars)
	local SHc = W(0.02, 2.02, 0) -- top of the chest, shoulders rolled forward
	local chestFwd = (fwd * math.cos(math.rad(12)) + left * math.sin(math.rad(12))).Unit -- chest turned a little toward the gate
	root:SetAttribute("PivotSpine", P0)

	-- shorts
	segBox(G.Body, "ShortsHips", W(0.08, 0.22, 0), W(0.03, 0.78, 0), 1.18, 0.9, SHORTS, Mat.Fabric, nil, fwd)
	for _, s in ipairs({ -0.28, 0.28 }) do
		ell(G.Body, "ShortsSeat", Vector3.new(0.62, 0.42, 0.7), frame(W(-0.05, 0.27, s), up, fwd), SHORTS, Mat.Fabric)
	end
	segBox(G.Body, "ShortsWaistband", W(0.04, 0.72, 0), W(0.02, 0.84, 0), 1.2, 0.92, Color3.fromRGB(30, 32, 40), Mat.Fabric, nil, fwd)

	-- jersey: lower (stripe band) + chest
	local low = segBox(G.Jersey, "JerseyLower", P0 + up * 0.12, P1, 1.2, 0.78, GREEN, Mat.Fabric, "upper", chestFwd)
	local stripes = { STRIPE_G, STRIPE_L, STRIPE_Y, STRIPE_L, STRIPE_G }
	local lowCF, lowLen = low.CFrame, low.Size.Y
	for i, col in ipairs(stripes) do
		local h = 0.075
		local yc = -lowLen / 2 + 0.16 + (i - 0.5) * h
		mk(G.Jersey, "StripeBand" .. i, Vector3.new(1.225, h, 0.805), lowCF * CFrame.new(0, yc, 0), col, Mat.Fabric, "upper")
	end
	local chest = segBox(G.Jersey, "JerseyChest", P1, SHc + (SHc - P1).Unit * 0.06, 1.36, 0.84, GREEN, Mat.Fabric, "upper", chestFwd)
	local cc, ch = chest.CFrame, chest.Size.Y
	-- shape under the jersey
	for _, sx in ipairs({ -1, 1 }) do
		ell(G.Jersey, "JerseyPec", Vector3.new(0.6, 0.42, 0.16), cc * CFrame.new(0.34 * sx, 0.18, -0.39), GREEN, Mat.Fabric, "upper")
		ell(G.Jersey, "JerseyShoulderBlade", Vector3.new(0.42, 0.5, 0.14), cc * CFrame.new(0.36 * sx, 0.16, 0.41), GREEN, Mat.Fabric, "upper")
		ell(G.Jersey, "JerseyLat", Vector3.new(0.2, 0.9, 0.7), cc * CFrame.new(0.66 * sx, -0.08, 0), GREEN, Mat.Fabric, "upper")
		-- straps over the shoulders, with cream piping
		local strap = mk(G.Jersey, "JerseyStrap", Vector3.new(0.34, 0.1, 0.84), cc * CFrame.new(0.4 * sx, ch / 2 + 0.02, 0), GREEN, Mat.Fabric, "upper")
		for _, e in ipairs({ -0.17, 0.17 }) do
			mk(G.Jersey, "JerseyPiping", Vector3.new(0.025, 0.105, 0.845), strap.CFrame * CFrame.new(e, 0, 0), CREAM, Mat.Fabric, "upper")
		end
		-- armhole trim (gold over cream)
		mk(G.Jersey, "ArmholeTrim", Vector3.new(0.03, 0.6, 0.86), cc * CFrame.new(0.68 * sx, ch / 2 - 0.3, 0), CREAM, Mat.Fabric, "upper")
		mk(G.Jersey, "ArmholeTrimGold", Vector3.new(0.012, 0.6, 0.865), cc * CFrame.new(0.695 * sx, ch / 2 - 0.3, 0), GOLD, Mat.Fabric, "upper")
	end
	ell(G.Jersey, "JerseyBackHunch", Vector3.new(1.2, 0.8, 0.3), cc * CFrame.new(0, 0.12, 0.34), GREEN, Mat.Fabric, "upper")
	-- V-neck: skin patch with cream + gold trim
	ell(G.Body, "Sternum", Vector3.new(0.42, 0.34, 0.06), cc * CFrame.new(0, ch / 2 - 0.13, -0.42), SKIN, Mat.SmoothPlastic, "upper")
	for _, sx in ipairs({ -1, 1 }) do
		local a = (cc * CFrame.new(0.22 * sx, ch / 2 + 0.01, -0.425)).Position
		local b = (cc * CFrame.new(0, ch / 2 - 0.32, -0.432)).Position
		cyl(G.Jersey, "VNeckTrim", a, b, 0.05, CREAM, Mat.Fabric, "upper")
		cyl(G.Jersey, "VNeckTrimGold", a + (cc.LookVector * 0.012), b + (cc.LookVector * 0.012), 0.02, GOLD, Mat.Fabric, "upper")
		-- collarbones and traps
		cyl(G.Body, "Collarbone", (cc * CFrame.new(0.05 * sx, ch / 2 + 0.02, -0.36)).Position, (cc * CFrame.new(0.62 * sx, ch / 2 + 0.06, -0.12)).Position, 0.065, SKIN_LT, Mat.SmoothPlastic, "upper")
		ell(G.Body, "Trapezius", Vector3.new(0.5, 0.22, 0.5), cc * CFrame.new(0.36 * sx, ch / 2 + 0.06, 0.04), SKIN, Mat.SmoothPlastic, "upper")
	end
	-- prints: GEORGE MASON + 15 front, 15 back
	local front = gui(chest, Enum.NormalId.Front, 160)
	label(front, "GEORGE MASON", UDim2.fromScale(0.06, 0.16), UDim2.fromScale(0.88, 0.17), 2)
	label(front, "15", UDim2.fromScale(0.2, 0.34), UDim2.fromScale(0.6, 0.58), 5)
	local back = gui(chest, Enum.NormalId.Back, 160)
	label(back, "15", UDim2.fromScale(0.18, 0.18), UDim2.fromScale(0.64, 0.68), 5)

	-- shoulders (deltoids) and the shoulder joint positions for the arms
	root:SetAttribute("ShoulderR", (cc * CFrame.new(0.66, ch / 2 - 0.12, 0)).Position)
	root:SetAttribute("ShoulderL", (cc * CFrame.new(-0.66, ch / 2 - 0.12, 0)).Position)
	for _, sx in ipairs({ -1, 1 }) do
		ell(G.Arms, "Deltoid", Vector3.new(0.42, 0.5, 0.48), cc * CFrame.new(0.68 * sx, ch / 2 - 0.16, 0), SKIN, Mat.SmoothPlastic)
	end
	root:SetAttribute("NeckBase", (cc * CFrame.new(0, ch / 2 + 0.02, -0.04)).Position)
	root:SetAttribute("ChestCF", cc)
end)
if not ok5 then
	log("FAILED|torso|%s", tostring(err5))
end

---------------------------------------------------------------- 6. neck + head (invented face)
local ok6, err6 = pcall(function()
	local cc = root:GetAttribute("ChestCF")
	local NB = root:GetAttribute("NeckBase")
	local yawDir = (fwd * math.cos(math.rad(35)) + left * math.sin(math.rad(35))).Unit -- turned toward the walkway
	local pitch = math.rad(30)
	local hf = (yawDir * math.cos(pitch) - up * math.sin(pitch)).Unit -- face direction: down and toward the gate
	local hu = (up * math.cos(pitch) + yawDir * math.sin(pitch)).Unit
	hu = CFrame.fromAxisAngle(hf, math.rad(-14)):VectorToWorldSpace(hu) -- head lolls toward his left shoulder
	local NT = NB + (up * 0.85 + yawDir * 0.5).Unit * 0.36
	local HC = NT + hu * 0.31 + hf * 0.05
	local H = frame(HC, hu, hf)
	root:SetAttribute("PivotNeck", NT)
	root:SetAttribute("HeadFwdFlat", Vector3.new(hf.X, 0, hf.Z).Unit)
	local function at(x, y, z)
		return H * CFrame.new(x, y, z)
	end

	-- neck: column, tendons, Adam's apple
	cyl(G.Head, "Neck", NB - (NT - NB).Unit * 0.05, NT + (NT - NB).Unit * 0.08, 0.34, SKIN, Mat.SmoothPlastic, "head")
	local nfwd = (hf - (NT - NB).Unit * hf:Dot((NT - NB).Unit)).Unit
	ell(G.Head, "AdamsApple", Vector3.new(0.08, 0.1, 0.07), frame((NB + NT) / 2 + nfwd * 0.16, NT - NB, nfwd), SKIN_LT, Mat.SmoothPlastic, "head")
	for _, sx in ipairs({ -1, 1 }) do
		cyl(G.Head, "NeckTendon", (at(0.18 * sx, -0.22, 0.04)).Position, (cc * CFrame.new(0.1 * sx, 0.5, -0.33)).Position, 0.06, SKIN_SH, Mat.SmoothPlastic, "head")
	end

	-- skull, jaw, chin (gaunt: narrow jaw, hollow cheeks)
	ell(G.Head, "Skull", Vector3.new(0.62, 0.74, 0.7), at(0, 0.04, 0.02), SKIN, Mat.SmoothPlastic, "head")
	ell(G.Head, "Jaw", Vector3.new(0.5, 0.3, 0.52), at(0, -0.2, -0.04), SKIN, Mat.SmoothPlastic, "head")
	ell(G.Head, "Chin", Vector3.new(0.2, 0.14, 0.14), at(0, -0.31, -0.25), SKIN, Mat.SmoothPlastic, "head")
	ell(G.Head, "BrowRidge", Vector3.new(0.5, 0.08, 0.1), at(0, 0.135, -0.3), SKIN, Mat.SmoothPlastic, "head")
	ell(G.Head, "Forehead", Vector3.new(0.5, 0.26, 0.12), at(0, 0.25, -0.27), SKIN, Mat.SmoothPlastic, "head")
	for _, sx in ipairs({ -1, 1 }) do
		-- sunken eyes: dark socket, a dull eyeball deep inside with a pinprick pupil, dark rings under
		ell(G.Head, "EyeSocket", Vector3.new(0.17, 0.13, 0.08), at(0.12 * sx, 0.06, -0.3), SOCKET, Mat.SmoothPlastic, "head")
		ell(G.Head, "Eyeball", Vector3.new(0.075, 0.06, 0.06), at(0.12 * sx, 0.055, -0.322), EYE, Mat.SmoothPlastic, "head")
		ell(G.Head, "Pupil", Vector3.new(0.03, 0.03, 0.02), at(0.12 * sx - 0.008 * sx, 0.05, -0.349), SOCKET, Mat.SmoothPlastic, "head")
		ell(G.Head, "EyeRing", Vector3.new(0.19, 0.065, 0.05), at(0.12 * sx, -0.015, -0.305), RING, Mat.SmoothPlastic, "head")
		ell(G.Head, "EyelidHeavy", Vector3.new(0.17, 0.045, 0.06), at(0.12 * sx, 0.105, -0.318), SKIN_SH, Mat.SmoothPlastic, "head")
		-- brows, furrowed (inner ends low)
		mk(G.Head, "Brow", Vector3.new(0.16, 0.034, 0.04), at(0.12 * sx, 0.155, -0.335) * CFrame.Angles(0, 0, math.rad(12 * sx)), HAIR2, Mat.Fabric, "head")
		-- cheekbones over hollow cheeks
		ell(G.Head, "Cheekbone", Vector3.new(0.13, 0.07, 0.09), at(0.19 * sx, -0.03, -0.26), SKIN_LT, Mat.SmoothPlastic, "head")
		ell(G.Head, "HollowCheek", Vector3.new(0.12, 0.15, 0.05), at(0.2 * sx, -0.15, -0.235), SKIN_SH, Mat.SmoothPlastic, "head")
		ell(G.Head, "Temple", Vector3.new(0.06, 0.14, 0.14), at(0.29 * sx, 0.12, -0.12), SKIN_SH, Mat.SmoothPlastic, "head")
		-- ears with a dark inner bowl and a lobe
		ell(G.Head, "Ear", Vector3.new(0.06, 0.2, 0.13), at(0.31 * sx, 0.02, 0.03) * CFrame.Angles(0, math.rad(-12 * sx), 0), SKIN, Mat.SmoothPlastic, "head")
		ell(G.Head, "EarInner", Vector3.new(0.03, 0.12, 0.07), at(0.336 * sx, 0.025, 0.02), SKIN_SH, Mat.SmoothPlastic, "head")
		ell(G.Head, "EarLobe", Vector3.new(0.05, 0.06, 0.05), at(0.315 * sx, -0.075, 0.0), SKIN, Mat.SmoothPlastic, "head")
		-- nose wings and nostrils
		ell(G.Head, "NoseWing", Vector3.new(0.05, 0.05, 0.05), at(0.04 * sx, -0.09, -0.345), SKIN, Mat.SmoothPlastic, "head")
		ell(G.Head, "Nostril", Vector3.new(0.028, 0.02, 0.03), at(0.025 * sx, -0.11, -0.355), SOCKET, Mat.SmoothPlastic, "head")
		-- mouth corners pulled down
		ell(G.Head, "MouthCorner", Vector3.new(0.03, 0.03, 0.02), at(0.085 * sx, -0.215, -0.318), CRACK, Mat.SmoothPlastic, "head")
		-- nasolabial lines
		cyl(G.Head, "NasolabialLine", (at(0.06 * sx, -0.1, -0.335)).Position, (at(0.1 * sx, -0.22, -0.3)).Position, 0.012, SKIN_SH, Mat.SmoothPlastic, "head")
	end
	mk(G.Head, "NoseBridge", Vector3.new(0.065, 0.17, 0.08), at(0, 0.0, -0.345), SKIN, Mat.SmoothPlastic, "head", nil)
	ell(G.Head, "NoseTip", Vector3.new(0.1, 0.08, 0.08), at(0, -0.075, -0.37), SKIN_LT, Mat.SmoothPlastic, "head")
	ell(G.Head, "Philtrum", Vector3.new(0.05, 0.06, 0.02), at(0, -0.155, -0.33), SKIN_SH, Mat.SmoothPlastic, "head")
	-- cracked lips, mouth slightly open
	ell(G.Head, "UpperLip", Vector3.new(0.16, 0.032, 0.045), at(0, -0.19, -0.326), LIP, Mat.SmoothPlastic, "head")
	ell(G.Head, "MouthGap", Vector3.new(0.14, 0.018, 0.03), at(0, -0.207, -0.333), SOCKET, Mat.SmoothPlastic, "head")
	ell(G.Head, "LowerLip", Vector3.new(0.15, 0.036, 0.05), at(0, -0.225, -0.322), LIP, Mat.SmoothPlastic, "head")
	for i, x in ipairs({ -0.045, -0.01, 0.025, 0.055 }) do
		mk(G.Head, "LipCrack", Vector3.new(0.006, 0.03, 0.01), at(x, i % 2 == 0 and -0.19 or -0.226, -0.35) * CFrame.Angles(0, 0, math.rad(i * 9 - 20)), CRACK, Mat.SmoothPlastic, "head")
	end
	mk(G.Head, "ScabForehead", Vector3.new(0.05, 0.012, 0.01), at(-0.1, 0.27, -0.333) * CFrame.Angles(0, 0, math.rad(25)), SCAB, Mat.SmoothPlastic, "head")

	-- shaggy hair: clumps over the scalp, a fringe hanging over the brows, longer bits over the ears and nape
	local rng = Random.new(1515)
	local RX, RY, RZ = 0.32, 0.39, 0.36
	local function onHead(a, t)
		local p = Vector3.new(RX * math.sin(a) * math.cos(t), 0.04 + RY * math.cos(a), 0.02 + RZ * math.sin(a) * math.sin(t))
		local tan = Vector3.new(RX * math.cos(a) * math.cos(t), -RY * math.sin(a), RZ * math.cos(a) * math.sin(t))
		local n = Vector3.new(p.X / (RX * RX), (p.Y - 0.04) / (RY * RY), (p.Z - 0.02) / (RZ * RZ))
		return p, tan.Magnitude > 1e-3 and tan.Unit or Vector3.new(0, 0, 1), n.Unit
	end
	local hairN = 0
	local function clump(name, a, t, w, thick, len, out)
		local p, tan, n = onHead(a, t)
		local c = p + n * (out or 0.03) + tan * len * 0.3
		local cf = H * CFrame.lookAt(c, c + tan, n)
		local cols = { HAIR1, HAIR2, HAIR3 }
		ell(G.Hair, name, Vector3.new(w, thick, len), cf, cols[rng:NextInteger(1, 3)], Mat.Fabric, "head")
		hairN += 1
	end
	ell(G.Hair, "HairCap", Vector3.new(0.68, 0.46, 0.72), at(0, 0.26, 0.09), HAIR2, Mat.Fabric, "head")
	for ring = 0, 5 do
		local a = math.rad(8 + ring * 17)
		local count = 6 + ring * 2
		for i = 1, count do
			local t = (i / count) * math.pi * 2 + rng:NextNumber(-0.2, 0.2)
			local front = math.sin(t) < -0.45
			if not (front and a > math.rad(58)) then
				clump("HairClump", a, t, rng:NextNumber(0.16, 0.24), rng:NextNumber(0.09, 0.13), rng:NextNumber(0.3, 0.42) + ring * 0.02, 0.02)
			end
		end
	end
	for i = 1, 8 do -- fringe over the forehead
		local t = math.rad(-90 + (i - 4.5) * 13)
		clump("HairFringe", math.rad(56 + rng:NextNumber(-3, 3)), t, rng:NextNumber(0.1, 0.15), 0.07, rng:NextNumber(0.3, 0.38), 0.025)
	end
	for _, base in ipairs({ 0, math.pi }) do -- over the ears
		for i = 1, 4 do
			clump("HairSide", math.rad(95 + rng:NextNumber(-6, 6)), base + math.rad((i - 2.5) * 16), 0.14, 0.08, rng:NextNumber(0.34, 0.44), 0.02)
		end
	end
	for i = 1, 6 do -- nape
		clump("HairNape", math.rad(112), math.rad(90 + (i - 3.5) * 18), 0.15, 0.08, rng:NextNumber(0.32, 0.42), 0.02)
	end
	root:SetAttribute("HairClumps", hairN)
end)
if not ok6 then
	log("FAILED|head|%s", tostring(err6))
end

---------------------------------------------------------------- 7. arms + hands
local function finger(parent, pts, d, color)
	for i = 1, #pts - 1 do
		cyl(parent, "FingerBone", pts[i], pts[i + 1], d, color, Mat.SmoothPlastic)
		ball(parent, "Knuckle", pts[i + 1], d * 1.05, color, Mat.SmoothPlastic)
	end
	ball(parent, "Fingernail", pts[#pts] + (pts[#pts] - pts[#pts - 1]).Unit * 0.012, d * 0.7, NAIL, Mat.SmoothPlastic)
end
local function arm(name, S, Wr, pole, scratches)
	local E = ik(S, Wr, 0.86, 0.8, pole)
	local m = Instance.new("Model")
	m.Name = name
	m.Parent = G.Arms
	cyl(m, "UpperArm", S, E, 0.36, SKIN, Mat.SmoothPlastic)
	local ua = (E - S)
	segEll(m, "Bicep", S + ua * 0.2, S + ua * 0.75, 0.38, 0.36, SKIN, Mat.SmoothPlastic, nil, fwd)
	ball(m, "Elbow", E, 0.31, SKIN_SH, Mat.SmoothPlastic)
	local fa = Wr - E
	local mid = E + fa * 0.5
	cyl(m, "ForearmUpper", E, mid, 0.33, SKIN, Mat.SmoothPlastic)
	cyl(m, "ForearmLower", mid, Wr, 0.27, SKIN, Mat.SmoothPlastic)
	ball(m, "Wrist", Wr, 0.26, SKIN, Mat.SmoothPlastic)
	-- veins and scratches on the forearm
	local side = fa:Cross(up)
	side = side.Magnitude > 1e-3 and side.Unit or left
	local top = side:Cross(fa.Unit)
	cyl(m, "Vein", E + fa * 0.15 + top * 0.15, Wr - fa * 0.08 + top * 0.12, 0.032, VEIN, Mat.SmoothPlastic)
	cyl(m, "Vein", E + fa * 0.35 + top * 0.13 + side * 0.06, Wr - fa * 0.2 + top * 0.11 + side * 0.08, 0.026, VEIN, Mat.SmoothPlastic)
	if scratches then
		for i = 1, 3 do
			local a = E + fa * (0.3 + i * 0.12) + top * 0.16 - side * 0.05
			cyl(m, "Scratch", a, a + fa.Unit * 0.12 + side * 0.07, 0.018, SCAB, Mat.SmoothPlastic)
		end
	end
	return E
end
local ok7, err7 = pcall(function()
	local SR, SL = root:GetAttribute("ShoulderR"), root:GetAttribute("ShoulderL")

	-- LEFT: grips the gate bar closest to 0.55 studs in front of him, above his head
	local want = W(0.55, 2.9, 0)
	local bar, bd = nil, math.huge
	for _, b in ipairs(gateBarsAll) do
		local d = math.abs((b.Position - want):Dot(fwd))
		if d < bd then
			bar, bd = b, d
		end
	end
	local B
	if bar then
		B = Vector3.new(bar.Position.X, want.Y, bar.Position.Z)
	else
		B = Vector3.new(gateX, want.Y, want.Z)
	end
	local n = left -- palm faces the bar (his left)
	local w = fwd -- fingers wrap forward around it
	local hand = Instance.new("Model")
	hand.Name = "HandL"
	hand.Parent = G.Hands
	local function around(theta, r, dy)
		return B + up * (dy or 0) + (-n * math.cos(theta) + w * math.sin(theta)) * r
	end
	local palmC = B - n * 0.13 - w * 0.05 - up * 0.01
	mk(hand, "Palm", Vector3.new(0.09, 0.34, 0.28), frame(palmC, up, -n) * CFrame.Angles(0, math.rad(90), 0), SKIN, Mat.SmoothPlastic)
	for i, dy in ipairs({ 0.115, 0.04, -0.035, -0.105 }) do
		local L = ({ 1.0, 1.08, 1.02, 0.86 })[i]
		finger(hand, {
			around(math.rad(35), 0.125, dy),
			around(math.rad(92), 0.085 * L + 0.005, dy),
			around(math.rad(150), 0.082, dy),
			around(math.rad(150 + 50 * L), 0.075, dy),
		}, 0.066, SKIN)
	end
	finger(hand, { B - n * 0.13 - w * 0.12 - up * 0.13, around(math.rad(-55), 0.1, -0.12), around(math.rad(-115), 0.08, -0.09) }, 0.075, SKIN)
	local WrL = B - n * 0.16 - w * 0.2 - up * 0.1
	arm("ArmL", SL, WrL, SL + fwd * 0.9 - up * 0.7 + left * 0.05, true)
	log("GRIP|left hand on gate bar %s at %.2f,%.2f,%.2f", bar and "yes" or "none(fallback)", B.X, B.Y, B.Z)

	-- RIGHT: forearm hanging over the right knee, limp hand with curled fingers
	local WrR = W(1.12, 1.22, -0.36)
	arm("ArmR", SR, WrR, SR + fwd * 0.7 - up * 0.35 - left * 0.15, false)
	local handR = Instance.new("Model")
	handR.Name = "HandR"
	handR.Parent = G.Hands
	local hd = (-up * 0.9 + fwd * 0.3).Unit
	local across = left:Cross(hd).Unit -- palm width direction
	local palmN = left -- palm faces inward
	mk(handR, "Palm", Vector3.new(0.3, 0.32, 0.09), frame(WrR + hd * 0.18, hd, palmN), SKIN, Mat.SmoothPlastic)
	for i, o in ipairs({ -0.11, -0.037, 0.037, 0.11 }) do
		local L = ({ 0.86, 1.02, 1.08, 1.0 })[i]
		local k0 = WrR + hd * 0.34 + across * o
		local k1 = k0 + hd * 0.15 * L + palmN * 0.03
		local k2 = k1 + (hd * 0.5 + palmN * 0.85).Unit * 0.11 * L
		local k3 = k2 + (-hd * 0.2 + palmN).Unit * 0.08 * L
		finger(handR, { k0, k1, k2, k3 }, 0.064, SKIN)
	end
	finger(handR, { WrR + hd * 0.1 + across * 0.15 + palmN * 0.04, WrR + hd * 0.24 + across * 0.17 + palmN * 0.1, WrR + hd * 0.33 + across * 0.12 + palmN * 0.14 }, 0.074, SKIN)
end)
if not ok7 then
	log("FAILED|arms|%s", tostring(err7))
end

---------------------------------------------------------------- 8. legs, socks, sneakers
local ok8, err8 = pcall(function()
	local function leg(name, s, ankle, bruise)
		local m = Instance.new("Model")
		m.Name = name
		m.Parent = G.Legs
		local Hp = W(0.14, 0.42, 0.36 * s)
		local out = left * s
		local K = ik(Hp, ankle, 1.12, 1.08, Hp + up * 1.2 + fwd * 0.3 + out * 0.45)
		local th = K - Hp
		-- shorts leg + hem, then bare thigh
		cyl(m, "ShortsLeg", Hp, Hp + th * 0.62, 0.6, SHORTS, Mat.Fabric)
		cyl(m, "ShortsHem", Hp + th * 0.6, Hp + th * 0.64, 0.62, Color3.fromRGB(34, 36, 44), Mat.Fabric)
		cyl(m, "Thigh", Hp + th * 0.6, K, 0.48, SKIN, Mat.SmoothPlastic)
		ball(m, "Knee", K, 0.42, SKIN, Mat.SmoothPlastic)
		local sh = ankle - K
		local kneeFront = (th.Unit - sh.Unit)
		kneeFront = kneeFront.Magnitude > 1e-3 and kneeFront.Unit or up
		ell(m, "Kneecap", Vector3.new(0.2, 0.22, 0.12), frame(K + kneeFront * 0.17, kneeFront, fwd), SKIN_LT, Mat.SmoothPlastic)
		cyl(m, "Shin", K, ankle, 0.36, SKIN, Mat.SmoothPlastic)
		local calfBack = sh:Cross(left * s)
		calfBack = calfBack.Magnitude > 1e-3 and calfBack.Unit or -fwd
		if calfBack:Dot(fwd) > 0 then
			calfBack = -calfBack
		end
		segEll(m, "Calf", K + sh * 0.12 + calfBack * 0.08, K + sh * 0.6 + calfBack * 0.06, 0.38, 0.36, SKIN, Mat.SmoothPlastic, nil, fwd)
		if bruise then
			ell(m, "Bruise", Vector3.new(0.14, 0.18, 0.05), frame(K + sh * 0.3 + (-calfBack) * 0.17, sh, -calfBack), BRUISE, Mat.SmoothPlastic)
		end
		-- sock + sneaker (flat on the floor, toes slightly out)
		cyl(m, "Sock", ankle - sh.Unit * 0.02, ankle - sh.Unit * 0.34, 0.37, SOCK, Mat.Fabric)
		local fd = (fwd * math.cos(math.rad(12)) + out * math.sin(math.rad(12))).Unit
		local footC = Vector3.new(ankle.X, O.Y, ankle.Z) + fd * 0.14
		local base = frame(footC, up, fd)
		mk(m, "ShoeSole", Vector3.new(0.36, 0.08, 0.66), base * CFrame.new(0, 0.04, 0), SOLE, Mat.Rubber)
		mk(m, "ShoeBody", Vector3.new(0.33, 0.2, 0.52), base * CFrame.new(0, 0.18, 0.04), SHOE, Mat.Leather)
		ell(m, "ShoeToe", Vector3.new(0.33, 0.2, 0.26), base * CFrame.new(0, 0.16, -0.2), SHOE, Mat.Leather)
		mk(m, "ShoeHeelTab", Vector3.new(0.2, 0.18, 0.05), base * CFrame.new(0, 0.32, 0.29), SHOE, Mat.Leather)
		mk(m, "ShoeTongue", Vector3.new(0.18, 0.06, 0.24), base * CFrame.new(0, 0.3, -0.02) * CFrame.Angles(math.rad(-14), 0, 0), Color3.fromRGB(46, 46, 50), Mat.Fabric)
		for i = 0, 2 do
			mk(m, "ShoeLace", Vector3.new(0.2, 0.02, 0.025), base * CFrame.new(0, 0.29 - i * 0.02, -0.06 - i * 0.07), SOLE, Mat.Fabric)
		end
		mk(m, "ShoeStripe", Vector3.new(0.335, 0.05, 0.3), base * CFrame.new(0, 0.15, 0.08), SOLE, Mat.Leather)
	end
	leg("LegR", -1, W(1.12, 0.27, -0.44), true)
	leg("LegL", 1, W(1.42, 0.26, 0.46), false)
end)
if not ok8 then
	log("FAILED|legs|%s", tostring(err8))
end

---------------------------------------------------------------- 9. hitbox + quiet bar rattle
local hit = mk(root, "CaptiveHitbox", Vector3.new(1.44, 2.6, 2.3), CFrame.new(W(0.6, 1.3, 0)), Color3.new(0, 0, 0), Mat.SmoothPlastic, nil,
	{ Transparency = 1, CanCollide = true, CanQuery = false, CastShadow = false })
local snd = Instance.new("Sound")
snd.Name = "BarRattle"
snd.SoundId = "rbxassetid://9114018695" -- Curtains Curtain Hardware Rattle 5 (repo sound), slowed = cage bars rattling
snd.Volume = 0.22
snd.PlaybackSpeed = 0.55
snd.RollOffMode = Enum.RollOffMode.InverseTapered
snd.RollOffMinDistance = 2
snd.RollOffMaxDistance = 10
snd.Parent = hit
root:SetAttribute("AxisSide", left)

---------------------------------------------------------------- 10. place, audit, log
root:SetAttribute("Built", true)
root.Parent = workspace

local lights, neon, glow, doorNames = 0, 0, 0, 0
for _, d in ipairs(root:GetDescendants()) do
	if d:IsA("Light") then
		lights += 1
	end
	if d:IsA("BasePart") and d.Material == Mat.Neon then
		neon += 1
	end
	if d:IsA("SurfaceGui") and d.LightInfluence ~= 1 then
		glow += 1
	end
	if string.find(string.lower(d.Name), "door", 1, true) then
		doorNames += 1
	end
end
local bcf, bsz = root:GetBoundingBox()
local bmin, bmax = bcf.Position - bsz / 2, bcf.Position + bsz / 2
local inside = bmin.X >= minX - 0.12 and bmax.X <= maxX + 0.12 and bmin.Z >= minZ - 0.12 and bmax.Z <= maxZ + 0.12 and bmin.Y >= floorY - 0.05 and bmax.Y < 0
log("MODEL|Workspace.RacCaptive|parts %d|hair clumps %d|bounds X %.2f..%.2f Y %.2f..%.2f Z %.2f..%.2f|inside cage %s|top below floor 1 %s",
	partCount, root:GetAttribute("HairClumps") or 0, bmin.X, bmax.X, bmin.Y, bmax.Y, bmin.Z, bmax.Z, tostring(inside), tostring(bmax.Y < 0))
log("AUDIT|lights %d|neon %d|glowing guis %d|door names %d", lights, neon, glow, doorNames)
log("DONE|%s", (ok5 and ok6 and ok7 and ok8) and "ok" or "with failures")
