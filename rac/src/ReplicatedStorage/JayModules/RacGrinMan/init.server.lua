-- RacGrinMan (Script, RunContext = Server via init.meta.json)
-- Weeping-angel basement monster replacing Mannequin_DeadEnd at the far west end of DeadEnd3 (rb41, Dec 21 2026).
-- Look: original invented creepy figure (NOT any real person's likeness) — young guy with short
-- light-brown buzzed hair, plain dark navy crew-neck tee, dark joggers, pale skin, dark sunken eyes,
-- and a too-wide frozen grin.
-- Location: RacBasement DeadEnd3 west end (-45.3, -16, 4.0), facing east (+X) down the narrowing tunnel,
-- completely out of walkways. Footprint X -47.4..-0.6, Z -2.8..46.7, floor Y -16.
-- Behavior:
--   * Gated on ReplicatedStorage attribute RacGameStarted == true (frozen at home until then).
--   * Moves ONLY while no player's light (SpotLight flashlight or PointLight candle) is on him with clear LOS.
--   * Freezes the instant any player's light hits him (server-authoritative 10 Hz check + LOS raycast)
--     and plays a faint eerie giggle/creak cue.
--   * Uses PathfindingService (RacStairsNoAccess & DanStairs = inf, clamped to basement, off the stairs).
--   * Non-lethal catch: client-only face jumpscare with NEW verified sound (NEVER 9114826037),
--     ~4 s WalkSpeed slow (exact restore, never fights WalkSpeed==0 freezes/DanCarry), ~3 s light kill,
--     then immediate reset to his DeadEnd3 spot with cooldown.
--   * Once-per-round per player (UserId): after catching a player, ignores them completely (no chasing,
--     targeting, or catching) for the rest of the round/session; still freezes when lit for atmosphere.
--     Logs GRINMAN|ONCE|<name> when a player is marked caught for the round.
-- Horror rules: no lights, no Neon, no glowing world GUIs, no "door" in any instance name.

-- Verified public @ProSoundEffects audio assets (never 9114826037):
local FREEZE_GIGGLE_ID = "rbxassetid://9114011999" -- Crowd Laugh Reverberant Interior 6 (SFX)
local FREEZE_CREAK_ID = "rbxassetid://9116604192" -- Metal Door Creak 1 (SFX)
local SCARE_ROAR_ID = "rbxassetid://9113985604" -- Creature Roar Mix Of Animals Gate Creaks 1 (SFX)
local SCARE_SHRIEK_ID = "rbxassetid://9118187466" -- Ripping Screams Short High Pitch Shrieks 5 (SFX)

local RunService = game:GetService("RunService")
if not RunService:IsServer() then
	return
end
if workspace:GetAttribute("RacGrinManStarted") then
	return
end
workspace:SetAttribute("RacGrinManStarted", true)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RacScreenShake = require(ReplicatedStorage:WaitForChild("JayModules"):WaitForChild("RacScreenShake"))
local PathfindingService = game:GetService("PathfindingService")

local function log(fmt, ...)
	print("RACGRINMAN|" .. string.format(fmt, ...))
end
local function glog(fmt, ...)
	print("GRINMAN|" .. string.format(fmt, ...))
end
local T0 = os.clock()

---------------------------------------------------------------- 0. remotes
local function ensureRemote(name)
	local r = ReplicatedStorage:FindFirstChild(name)
	if r and r:IsA("RemoteEvent") then
		return r
	end
	if r then
		r:Destroy()
	end
	r = Instance.new("RemoteEvent")
	r.Name = name
	r.Parent = ReplicatedStorage
	return r
end

local lightReportRemote = ensureRemote("RacGrinManLightReport")
local scareRemote = ensureRemote("RacGrinManScare")

---------------------------------------------------------------- 1. wait for RacBasement DeadEnd3 and measure floor/walls
local FLOOR_Y = -16
local DEADEND3_X0 = -46.0
local DEADEND3_Z = 4.0

local basement, rooms
do
	local t0 = os.clock()
	while os.clock() - t0 < 120 do
		basement = workspace:FindFirstChild("RacBasement")
		local r = basement and basement:FindFirstChild("Rooms")
		if r and r:FindFirstChild("DeadEnd3") then
			rooms = r
			break
		end
		task.wait(0.5)
	end
end
if not rooms then
	log("WARN|Workspace.RacBasement.Rooms.DeadEnd3 not found after 120s, using fallback coordinates")
else
	local de3 = rooms:FindFirstChild("DeadEnd3")
	if de3 then
		local x0, z0, z1, fl = -math.huge, -math.huge, math.huge, -math.huge
		for _, p in ipairs(de3:GetChildren()) do
			if p:IsA("BasePart") then
				local hx, hy, hz = p.Size.X / 2, p.Size.Y / 2, p.Size.Z / 2
				if p.Name == "WallW" then x0 = math.max(x0, p.Position.X + hx)
				elseif p.Name == "WallS" then z0 = math.max(z0, p.Position.Z + hz)
				elseif p.Name == "WallN" then z1 = math.min(z1, p.Position.Z - hz)
				elseif p.Name == "Floor" then fl = math.max(fl, p.Position.Y + hy)
				end
			end
		end
		if x0 > -math.huge then DEADEND3_X0 = x0 end
		if z0 > -math.huge and z1 < math.huge then DEADEND3_Z = (z0 + z1) / 2 end
		if fl > -math.huge then FLOOR_Y = fl end
	end
end
task.wait(0.2)

---------------------------------------------------------------- 2. placement: replaces Mannequin_DeadEnd at DeadEnd3 west end (-45.3, -16, 4.0)
local up = Vector3.yAxis
local fwd = Vector3.new(1, 0, 0) -- faces east (+X) down DeadEnd3 -> DeadEnd2 -> DeadEnd1
local left = up:Cross(fwd) -- -Z
local O = Vector3.new(DEADEND3_X0 + 0.15, FLOOR_Y, DEADEND3_Z) -- back against west end wall, centered at Z 4.0
local function W(f, y, s)
	return O + fwd * f + up * y + left * s
end
log("PLACE|replaces Mannequin_DeadEnd|origin %.2f,%.2f,%.2f|faces +X down DeadEnd3", O.X, O.Y, O.Z)

---------------------------------------------------------------- 3. model & part helpers (yields during build)
local oldModel = workspace:FindFirstChild("RacGrinMan")
if oldModel then
	oldModel:Destroy()
end

local root = Instance.new("Model")
root.Name = "RacGrinMan"

local rootPart = Instance.new("Part")
rootPart.Name = "GrinManRoot"
rootPart.Anchored = true
rootPart.CanCollide = false
rootPart.CanTouch = false
rootPart.CanQuery = false
rootPart.CastShadow = false
rootPart.Transparency = 1
rootPart.Size = Vector3.new(1.2, 0.4, 1.2)
local HOME_CF = CFrame.lookAt(W(0.55, 0.2, 0), W(1.55, 0.2, 0), up)
rootPart.CFrame = HOME_CF
rootPart.Parent = root
root.PrimaryPart = rootPart

local G = {}
for _, nm in ipairs({ "Body", "Head", "Hair", "Arms", "Hands", "Legs", "Clothing" }) do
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
		p:SetAttribute("GmGroup", group)
	end
	if props then
		for k, v in pairs(props) do
			p[k] = v
		end
	end
	p.Parent = parent
	partCount += 1
	if partCount % 18 == 0 then
		task.wait()
	end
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

---------------------------------------------------------------- 4. palette (invented creepy young guy: dark navy tee, light-brown buzz)
local SKIN = Color3.fromRGB(216, 196, 182)
local SKIN_SH = Color3.fromRGB(168, 144, 132)
local SKIN_LT = Color3.fromRGB(230, 212, 198)
local SOCKET = Color3.fromRGB(8, 6, 9)
local RING = Color3.fromRGB(64, 52, 62)
local PUPIL = Color3.fromRGB(144, 140, 128)
local LIP = Color3.fromRGB(142, 114, 114)
local MOUTH = Color3.fromRGB(24, 12, 16)
local TEETH = Color3.fromRGB(206, 200, 176)
local BUZZ = Color3.fromRGB(124, 96, 68)
local BUZZ_DK = Color3.fromRGB(98, 74, 52)
local BUZZ_LT = Color3.fromRGB(142, 112, 82)
local NAVY = Color3.fromRGB(22, 32, 54)
local NAVY_SH = Color3.fromRGB(16, 23, 40)
local PANTS = Color3.fromRGB(36, 38, 44)
local PANTS_SH = Color3.fromRGB(26, 28, 34)
local SHOE = Color3.fromRGB(30, 30, 34)
local SOLE = Color3.fromRGB(126, 124, 118)
local NAIL = Color3.fromRGB(170, 162, 144)

---------------------------------------------------------------- 5. torso (plain dark navy crew-neck tee) + hitbox
local NECK = W(0.36, 2.22, 0)
local SPINE = W(0.42, 0.5, 0)
local bodyHitbox

local okT, errT = pcall(function()
	local b = G.Body
	segEll(b, "TeeLower", W(0.40, 0.58, 0), W(0.34, 1.38, 0), 0.88, 0.54, NAVY, Mat.Fabric, "upper", fwd)
	segEll(b, "TeeChest", W(0.32, 1.15, 0), W(0.30, 2.04, 0), 1.06, 0.62, NAVY, Mat.Fabric, "upper", fwd)
	ell(b, "TeeHem", Vector3.new(0.92, 0.14, 0.58), frame(W(0.40, 0.60, 0), up, fwd), NAVY_SH, Mat.Fabric, "upper")
	segBox(b, "TeeCreaseL", W(0.56, 1.55, 0.24), W(0.58, 0.92, 0.14), 0.04, 0.03, NAVY_SH, Mat.Fabric, "upper", fwd)
	segBox(b, "TeeCreaseR", W(0.56, 1.52, -0.22), W(0.57, 0.96, -0.15), 0.04, 0.03, NAVY_SH, Mat.Fabric, "upper", fwd)
	ell(b, "CrewCollar", Vector3.new(0.48, 0.13, 0.46), frame(W(0.34, 2.02, 0), up, fwd), NAVY_SH, Mat.Fabric, "upper")
	for _, s in ipairs({ 1, -1 }) do
		ball(b, "TeeShoulder" .. (s > 0 and "L" or "R"), W(0.31, 1.96, 0.56 * s), 0.46, NAVY, Mat.Fabric, "upper")
	end
	cyl(b, "Neck", W(0.33, 1.98, 0), NECK + fwd * 0.04 + up * 0.18, 0.35, SKIN, Mat.SmoothPlastic, "head")
	segBox(b, "NeckTendonL", W(0.44, 2.0, 0.08), NECK + fwd * 0.14 + up * 0.16 + left * 0.04, 0.04, 0.04, SKIN_SH, Mat.SmoothPlastic, "head", fwd)
	segBox(b, "NeckTendonR", W(0.44, 2.0, -0.08), NECK + fwd * 0.14 + up * 0.16 - left * 0.04, 0.04, 0.04, SKIN_SH, Mat.SmoothPlastic, "head", fwd)

	local cl = G.Clothing
	ell(cl, "PantsSeat", Vector3.new(0.96, 0.54, 0.80), frame(W(0.45, 0.40, 0), up, fwd), PANTS, Mat.Fabric, nil)
	ell(cl, "PantsWaist", Vector3.new(0.88, 0.10, 0.64), frame(W(0.42, 0.64, 0), up, fwd), PANTS_SH, Mat.Fabric, nil)

	bodyHitbox = mk(root, "BodyHitbox", Vector3.new(0.88, 2.25, 1.25), CFrame.new(W(0.47, 1.15, 0)),
		Color3.new(0, 0, 0), Mat.SmoothPlastic, nil,
		{ Transparency = 1, CanCollide = true, CastShadow = false })
end)
if not okT then
	log("FAILED|torso|%s", tostring(errT))
end

---------------------------------------------------------------- 6. legs (dark joggers + worn dark sneakers, knees up)
local KNEE = {}
local okL, errL = pcall(function()
	for _, s in ipairs({ 1, -1 }) do
		local m = Instance.new("Model")
		m.Name = s > 0 and "LegL" or "LegR"
		m.Parent = G.Legs
		local out = left * s
		local Hp = W(0.46, 0.42, 0.30 * s)
		local A = W(1.10, 0.22, (0.30 + 0.02 * s) * s)
		local K = ik(Hp, A, 1.18, 1.16, Hp + up * 1.3 + fwd * 0.35 + out * 0.12)
		KNEE[s] = K
		cyl(m, "ThighPants", Hp, K, 0.50, PANTS, Mat.Fabric, nil)
		ball(m, "KneePants", K, 0.44, PANTS_SH, Mat.Fabric, nil)
		cyl(m, "ShinPants", K, A + up * 0.06, 0.38, PANTS, Mat.Fabric, nil)
		ball(m, "AnkleCuff", A + up * 0.04, 0.30, PANTS_SH, Mat.Fabric, nil)
		local heel = A - fwd * 0.06 - up * 0.08
		local toe = W(1.56, 0.10, (0.32 + 0.02 * s) * s)
		segEll(m, "ShoeUpper", heel + up * 0.06, toe + up * 0.04, 0.36, 0.22, SHOE, Mat.Fabric, nil, up)
		segBox(m, "ShoeSole", heel - up * 0.06, toe - up * 0.05, 0.34, 0.08, SOLE, Mat.SmoothPlastic, nil, up)
	end
end)
if not okL then
	log("FAILED|legs|%s", tostring(errL))
end

---------------------------------------------------------------- 7. arms (short navy sleeves + pale forearms/hands over knees)
local okA, errA = pcall(function()
	for _, s in ipairs({ 1, -1 }) do
		local m = Instance.new("Model")
		m.Name = s > 0 and "ArmL" or "ArmR"
		m.Parent = G.Arms
		local out = left * s
		local K = KNEE[s] or W(0.8, 1.4, 0.32 * s)
		local Sh = W(0.31, 1.94, 0.58 * s)
		local Wr = K + fwd * 0.28 + up * 0.12 - out * (0.06 + 0.04 * s)
		local E = ik(Sh, Wr, 0.98, 0.92, Sh + out * 0.7 - up * 0.5 - fwd * 0.1)
		local sleeveEnd = Sh + (E - Sh) * 0.58
		cyl(m, "TeeSleeve", Sh, sleeveEnd, 0.40, NAVY, Mat.Fabric, "upper")
		cyl(m, "TeeSleeveHem", sleeveEnd - (E - Sh).Unit * 0.06, sleeveEnd + (E - Sh).Unit * 0.03, 0.41, NAVY_SH, Mat.Fabric, "upper")
		cyl(m, "UpperArmSkin", sleeveEnd, E, 0.30, SKIN, Mat.SmoothPlastic, nil)
		ball(m, "Elbow", E, 0.28, SKIN_SH, Mat.SmoothPlastic, nil)
		cyl(m, "Forearm", E, Wr, 0.24, SKIN, Mat.SmoothPlastic, nil)
		ball(m, "Wrist", Wr, 0.21, SKIN, Mat.SmoothPlastic, nil)
		local h = Instance.new("Model")
		h.Name = s > 0 and "HandL" or "HandR"
		h.Parent = G.Hands
		local hd = (-up * 0.85 + fwd * 0.45).Unit
		local across = out:Cross(hd).Unit
		local palmN = -fwd:Cross(across).Unit
		if palmN:Dot(fwd) > 0 then
			palmN = -palmN
		end
		segBox(h, "Palm", Wr + hd * 0.06, Wr + hd * 0.32, 0.28, 0.09, SKIN, Mat.SmoothPlastic, nil, palmN)
		for i, o in ipairs({ -0.10, -0.033, 0.033, 0.10 }) do
			local L = ({ 0.86, 1.02, 1.08, 0.96 })[i]
			local k0 = Wr + hd * 0.33 + across * o
			local k1 = k0 + hd * 0.20 * L + palmN * 0.04
			local k2 = k1 + (hd * 0.6 + palmN * 0.8).Unit * 0.15 * L
			cyl(h, "FingerA" .. i, k0, k1, 0.056, SKIN, Mat.SmoothPlastic, nil)
			cyl(h, "FingerB" .. i, k1, k2, 0.048, SKIN, Mat.SmoothPlastic, nil)
			mk(h, "Nail" .. i, Vector3.new(0.04, 0.05, 0.012), frame(k2 - palmN * 0.025, hd, -palmN), NAIL, Mat.SmoothPlastic, nil)
		end
		cyl(h, "Thumb", Wr + hd * 0.10 + across * -0.14, Wr + hd * 0.30 + across * -0.16 + palmN * 0.10, 0.068, SKIN, Mat.SmoothPlastic, nil)
	end
end)
if not okA then
	log("FAILED|arms|%s", tostring(errA))
end

---------------------------------------------------------------- 8. head: original creepy face (dark sunken eyes, too-wide frozen grin)
local HR = CFrame.fromAxisAngle(up, math.rad(10)) * CFrame.fromAxisAngle(fwd, math.rad(-12)) * CFrame.fromAxisAngle(left, math.rad(4))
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
	CRANIUM = ell(h, "Cranium", Vector3.new(0.86, 0.98, 0.96), hframe(Hd(0.08, 0.60, 0)), SKIN, Mat.SmoothPlastic, "head")
	ell(h, "Jaw", Vector3.new(0.68, 0.44, 0.64), hframe(Hd(0.20, 0.28, 0)), SKIN, Mat.SmoothPlastic, "head")
	ball(h, "Chin", Hd(0.43, 0.16, 0), 0.21, SKIN, Mat.SmoothPlastic, "head")
	ell(h, "Forehead", Vector3.new(0.70, 0.30, 0.20), hframe(Hd(0.44, 0.85, 0)), SKIN_LT, Mat.SmoothPlastic, "head")
	ell(h, "Brow", Vector3.new(0.66, 0.09, 0.14), hframe(Hd(0.48, 0.72, 0)), SKIN_SH, Mat.SmoothPlastic, "head")

	for _, s in ipairs({ 1, -1 }) do
		ell(h, "EyeBruise", Vector3.new(0.30, 0.24, 0.09), hframe(Hd(0.47, 0.59, 0.165 * s)), RING, Mat.SmoothPlastic, "head")
		ell(h, "EyeSocket", Vector3.new(0.23, 0.18, 0.10), hframe(Hd(0.50, 0.595, 0.165 * s)), SOCKET, Mat.SmoothPlastic, "head")
		ball(h, "Pinprick", Hd(0.552, 0.59, 0.158 * s), 0.036, PUPIL, Mat.SmoothPlastic, "head")
		ell(h, "EyeBag", Vector3.new(0.22, 0.07, 0.06), hframe(Hd(0.50, 0.485, 0.17 * s)), SKIN_SH, Mat.SmoothPlastic, "head")
		segEll(h, "Eyebrow", Hd(0.53, 0.70, 0.06 * s), Hd(0.50, 0.74, 0.28 * s), 0.05, 0.04, BUZZ_DK, Mat.SmoothPlastic, "head", hF)
		ell(h, "Cheekbone", Vector3.new(0.18, 0.11, 0.20), hframe(Hd(0.35, 0.46, 0.28 * s)), SKIN_LT, Mat.SmoothPlastic, "head")
		ell(h, "HollowCheek", Vector3.new(0.13, 0.18, 0.06), hframe(Hd(0.44, 0.31, 0.26 * s)), SKIN_SH, Mat.SmoothPlastic, "head")
		ell(h, "Ear", Vector3.new(0.08, 0.26, 0.17), hframe(Hd(0.05, 0.55, 0.44 * s)), SKIN, Mat.SmoothPlastic, "head")
		ball(h, "Nostril", Hd(0.60, 0.41, 0.035 * s), 0.04, MOUTH, Mat.SmoothPlastic, "head")
	end
	segEll(h, "Nose", Hd(0.53, 0.60, 0), Hd(0.60, 0.43, 0), 0.10, 0.13, SKIN, Mat.SmoothPlastic, "head", hF)
	ball(h, "NoseTip", Hd(0.615, 0.44, 0), 0.10, SKIN_LT, Mat.SmoothPlastic, "head")

	local grinPts = {
		Hd(0.42, 0.385, 0.275),
		Hd(0.47, 0.335, 0.21),
		Hd(0.51, 0.300, 0.13),
		Hd(0.53, 0.282, 0.06),
		Hd(0.535, 0.278, 0),
		Hd(0.53, 0.284, -0.06),
		Hd(0.51, 0.302, -0.13),
		Hd(0.47, 0.338, -0.21),
		Hd(0.425, 0.375, -0.268),
	}
	for i = 1, #grinPts - 1 do
		segBox(h, "GrinCavity" .. i, grinPts[i], grinPts[i + 1], 0.065, 0.04, MOUTH, Mat.SmoothPlastic, "head", hF)
	end
	segBox(h, "TeethUpper", Hd(0.522, 0.304, 0.17), Hd(0.522, 0.304, -0.17), 0.034, 0.025, TEETH, Mat.SmoothPlastic, "head", hF)
	segBox(h, "TeethLower", Hd(0.520, 0.272, 0.15), Hd(0.520, 0.272, -0.15), 0.030, 0.022, TEETH, Mat.SmoothPlastic, "head", hF)
	segEll(h, "UpperLip", Hd(0.522, 0.326, 0.19), Hd(0.522, 0.326, -0.19), 0.038, 0.04, LIP, Mat.SmoothPlastic, "head", hF)
	segEll(h, "LowerLip", Hd(0.515, 0.248, 0.16), Hd(0.515, 0.248, -0.16), 0.040, 0.04, LIP, Mat.SmoothPlastic, "head", hF)
	ball(h, "GrinCreaseL", Hd(0.415, 0.395, 0.285), 0.055, SKIN_SH, Mat.SmoothPlastic, "head")
	ball(h, "GrinCreaseR", Hd(0.420, 0.385, -0.278), 0.055, SKIN_SH, Mat.SmoothPlastic, "head")
end)
if not okH then
	log("FAILED|head|%s", tostring(errH))
end

---------------------------------------------------------------- 9. short light-brown buzzed hair
local buzzParts = 0
local okHair, errHair = pcall(function()
	local hh = G.Hair
	ell(hh, "BuzzCapMain", Vector3.new(0.89, 0.72, 0.94), hframe(Hd(0.02, 0.76, 0)), BUZZ, Mat.Fabric, "head")
	ell(hh, "BuzzCrown", Vector3.new(0.82, 0.44, 0.84), hframe(Hd(0.06, 0.94, 0)), BUZZ_LT, Mat.Fabric, "head")
	ell(hh, "BuzzBack", Vector3.new(0.84, 0.66, 0.60), hframe(Hd(-0.22, 0.58, 0)), BUZZ_DK, Mat.Fabric, "head")
	ell(hh, "BuzzNape", Vector3.new(0.62, 0.32, 0.36), hframe(Hd(-0.34, 0.32, 0)), BUZZ_DK, Mat.Fabric, "head")
	ell(hh, "BuzzHairline", Vector3.new(0.70, 0.14, 0.26), hframe(Hd(0.36, 0.98, 0)), BUZZ, Mat.Fabric, "head")
	buzzParts += 5
	for _, s in ipairs({ 1, -1 }) do
		ell(hh, "BuzzSide" .. (s > 0 and "L" or "R"), Vector3.new(0.14, 0.46, 0.56), hframe(Hd(0.02, 0.72, 0.41 * s)), BUZZ_DK, Mat.Fabric, "head")
		ell(hh, "BuzzTemple" .. (s > 0 and "L" or "R"), Vector3.new(0.10, 0.26, 0.24), hframe(Hd(0.24, 0.74, 0.38 * s)), BUZZ, Mat.Fabric, "head")
		buzzParts += 2
	end
	local rng = Random.new(4101)
	local cols = { BUZZ, BUZZ_DK, BUZZ_LT }
	for i = 1, 12 do
		local a = (i - 1) * 2.39996
		local r = 0.12 + (i / 12) * 0.24
		local p = Hd(0.06 + math.cos(a) * r, 1.07 - r * 0.32, math.sin(a) * r)
		ell(hh, "BuzzTuft" .. i, Vector3.new(0.16, 0.08, 0.16), hframe(p), cols[rng:NextInteger(1, #cols)], Mat.Fabric, "head")
		buzzParts += 1
	end
end)
if not okHair then
	log("FAILED|hair|%s", tostring(errHair))
end

---------------------------------------------------------------- 10. freeze giggle/creak sounds on Cranium
local soundParent = CRANIUM or rootPart
local freezeGiggle = Instance.new("Sound")
freezeGiggle.Name = "GrinFreezeGiggle"
freezeGiggle.SoundId = FREEZE_GIGGLE_ID
freezeGiggle.Volume = 0.38
freezeGiggle.PlaybackSpeed = 1.38
freezeGiggle.RollOffMode = Enum.RollOffMode.InverseTapered
freezeGiggle.RollOffMinDistance = 5
freezeGiggle.RollOffMaxDistance = 32
freezeGiggle.Parent = soundParent

local freezeCreak = Instance.new("Sound")
freezeCreak.Name = "GrinFreezeCreak"
freezeCreak.SoundId = FREEZE_CREAK_ID
freezeCreak.Volume = 0.28
freezeCreak.PlaybackSpeed = 0.92
freezeCreak.RollOffMode = Enum.RollOffMode.InverseTapered
freezeCreak.RollOffMinDistance = 5
freezeCreak.RollOffMaxDistance = 32
freezeCreak.Parent = soundParent

---------------------------------------------------------------- 11. local-space attributes & audit
local headFlat = Vector3.new(hF.X, 0, hF.Z)
headFlat = headFlat.Magnitude > 1e-3 and headFlat.Unit or fwd

root:SetAttribute("PivotSpineLocal", HOME_CF:PointToObjectSpace(SPINE))
root:SetAttribute("PivotNeckLocal", HOME_CF:PointToObjectSpace(NECK))
root:SetAttribute("AxisSideLocal", HOME_CF:VectorToObjectSpace(left))
root:SetAttribute("HeadFwdLocal", HOME_CF:VectorToObjectSpace(headFlat))
root:SetAttribute("State", "idle")
root.Parent = workspace

local lights, neons, doorNames, guis, totalParts = 0, 0, 0, 0, 0
for _, d in ipairs(root:GetDescendants()) do
	if d:IsA("Light") then lights += 1 end
	if d:IsA("SurfaceGui") or d:IsA("BillboardGui") then guis += 1 end
	if string.find(string.lower(d.Name), "door", 1, true) then doorNames += 1 end
	if d:IsA("BasePart") then
		totalParts += 1
		if d.Material == Enum.Material.Neon then neons += 1 end
	end
end
log("AUDIT|parts %d (buzz %d)|lights %d|neon %d|guis %d|'door' names %d", totalParts, buzzParts, lights, neons, guis, doorNames)
root:SetAttribute("Built", true)
log("DONE|%s|%d parts in %.2fs", (okT and okL and okA and okH and okHair) and "ok" or "with failures", totalParts, os.clock() - T0)

---------------------------------------------------------------- 12. weeping-angel AI (once per round per UserId, gated on RacGameStarted)
local BASE_X0, BASE_X1 = -47.4, -0.6
local BASE_Z0, BASE_Z1 = -2.8, 46.7
local BASE_Y0, BASE_Y1 = -18.5, -4.5
local CLAMP_X0, CLAMP_X1 = -46.6, -1.4
local CLAMP_Z0, CLAMP_Z1 = -2.0, 45.6

local CRAWL_SPEED = 10.5
local CATCH_DIST = 3.5
local SLOW_SPEED = 7.5
local SLOW_DURATION = 4.0
local LIGHT_KILL_DURATION = 3.0
local RESET_COOLDOWN = 8.0
local LIGHT_REPORT_TTL = 0.65
local FREEZE_CUE_COOLDOWN = 2.5
local PATH_RECOMPUTE_SEC = 0.65

local function inBasement(pos)
	return pos.X >= BASE_X0 and pos.X <= BASE_X1
		and pos.Z >= BASE_Z0 and pos.Z <= BASE_Z1
		and pos.Y >= BASE_Y0 and pos.Y <= BASE_Y1
end

local function isInStairZone(pos)
	return pos.Y > -13.5 or (pos.X < -29.8 and pos.Z > 37.5)
end

local function clampBasementPos(pos)
	local x = math.clamp(pos.X, CLAMP_X0, CLAMP_X1)
	local z = math.clamp(pos.Z, CLAMP_Z0, CLAMP_Z1)
	if x < -29.8 and z > 37.5 then
		x = -29.5
	end
	return Vector3.new(x, FLOOR_Y + 0.2, z)
end

-- Per-round caught set keyed by UserId (cleared per server session or if RacGameStarted/RacEndingActive resets)
local caughtByUserId = {}
local lightReports = {}

do
	local wasStarted = ReplicatedStorage:GetAttribute("RacGameStarted") == true
	ReplicatedStorage:GetAttributeChangedSignal("RacGameStarted"):Connect(function()
		local nowStarted = ReplicatedStorage:GetAttribute("RacGameStarted") == true
		if nowStarted and not wasStarted then
			table.clear(caughtByUserId)
		end
		wasStarted = nowStarted
	end)
	local wasEnding = workspace:GetAttribute("RacEndingActive") == true
	workspace:GetAttributeChangedSignal("RacEndingActive"):Connect(function()
		local nowEnding = workspace:GetAttribute("RacEndingActive") == true
		if wasEnding and not nowEnding then
			table.clear(caughtByUserId)
		end
		wasEnding = nowEnding
	end)
end

local litReportDirty = false -- rb44: a lit report arrived; the AI loop re-checks lighting on its next tick

lightReportRemote.OnServerEvent:Connect(function(plr, isOn, kind, origin, dir, range, halfAngle)
	local now = os.clock()
	local prev = lightReports[plr]
	if prev and now - prev.at < 0.06 then
		return
	end
	if typeof(isOn) ~= "boolean" then
		return
	end
	if not isOn then
		lightReports[plr] = { at = now, isOn = false }
		return
	end
	if typeof(origin) ~= "Vector3" or typeof(dir) ~= "Vector3"
		or typeof(range) ~= "number" or typeof(halfAngle) ~= "number" then
		return
	end
	if dir.Magnitude < 0.01 then
		return
	end
	litReportDirty = true
	lightReports[plr] = {
		at = now,
		isOn = true,
		kind = (kind == "spot") and "spot" or "point",
		origin = origin,
		dir = dir.Unit,
		range = range,
		halfAngle = halfAngle,
	}
end)

Players.PlayerRemoving:Connect(function(plr)
	lightReports[plr] = nil
end)

local function isPlayerAliveAndFree(plr)
	local char = plr.Character
	if not char then return nil, nil end
	local hum = char:FindFirstChildOfClass("Humanoid")
	local hrp = char:FindFirstChild("HumanoidRootPart")
	if not hum or not hrp or hum.Health <= 0 or hum.Sit then
		return nil, nil
	end
	if char:GetAttribute("MonsterCaptured") or plr:GetAttribute("DanControlsLocked") then
		return nil, nil
	end
	return char, hrp
end

-- Any basement player's light freezes him (even already-caught players, for atmosphere)
local function isLitByAnyPlayer(guyPos, now)
	local guyLookTarget = guyPos + Vector3.new(0, 1.7, 0)
	for _, plr in ipairs(Players:GetPlayers()) do
		local rep = lightReports[plr]
		if rep and rep.isOn and (now - rep.at) <= LIGHT_REPORT_TTL then
			local char, hrp = isPlayerAliveAndFree(plr)
			if char and hrp and not plr:GetAttribute("RacEndingSafe") and not plr:GetAttribute("RacEliminated") and inBasement(hrp.Position) then
				if (rep.origin - hrp.Position).Magnitude <= 10 then
					local maxRange = (rep.kind == "spot") and 60 or 22
					local range = math.clamp(rep.range, 0, maxRange)
					local halfAng = math.clamp(rep.halfAngle, 0.05, math.rad(65))
					local toGuy = guyLookTarget - rep.origin
					local dist = toGuy.Magnitude
					if dist <= range and dist > 0.05 then
						local dot = rep.dir:Dot(toGuy.Unit)
						if dot >= math.cos(halfAng) then
							local params = RaycastParams.new()
							params.FilterType = Enum.RaycastFilterType.Exclude
							params.FilterDescendantsInstances = { char, root }
							if not workspace:Raycast(rep.origin, toGuy, params) then
								return true, plr
							end
						end
					end
				end
			end
		end
	end
	return false, nil
end

local function hasClearLOS(fromPos, toPos, excludeList)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = excludeList
	local delta = toPos - fromPos
	if delta.Magnitude < 0.05 then
		return true
	end
	return workspace:Raycast(fromPos, delta, params) == nil
end

local function applySlowSafely(plr, char)
	local hum = char:FindFirstChildOfClass("Humanoid")
	if not hum or hum.Health <= 0 then return end
	if hum.WalkSpeed <= 0 or char:GetAttribute("MonsterCaptured") or plr:GetAttribute("DanControlsLocked") or hum.Sit then
		return
	end
	local prevWS = hum.WalkSpeed
	hum.WalkSpeed = math.min(prevWS, SLOW_SPEED)
	task.delay(SLOW_DURATION, function()
		if hum and hum.Parent and hum.Health > 0 then
			if hum.WalkSpeed > 0 and math.abs(hum.WalkSpeed - SLOW_SPEED) <= 1.0 then
				hum.WalkSpeed = prevWS
			end
		end
	end)
end

local function playFreezeCue(now, lastCueAt)
	if now - lastCueAt < FREEZE_CUE_COOLDOWN then
		return lastCueAt
	end
	pcall(function()
		freezeGiggle.TimePosition = 0.25
		freezeGiggle:Play()
		task.delay(0.75, function()
			if freezeGiggle and freezeGiggle.IsPlaying then
				freezeGiggle:Stop()
			end
		end)
		freezeCreak.TimePosition = 0
		freezeCreak:Play()
	end)
	return now
end

-- Wait for RacGameStarted gate
task.spawn(function()
	if ReplicatedStorage:GetAttribute("RacGameStarted") ~= true then
		log("GATE|waiting|frozen at DeadEnd3 until RacGameStarted = true")
		while ReplicatedStorage:GetAttribute("RacGameStarted") ~= true do
			ReplicatedStorage:GetAttributeChangedSignal("RacGameStarted"):Wait()
		end
	end
	log("GATE|started|grinning man live (weeping-angel AI active, once-per-round per UserId)")

	local pathObj = PathfindingService:CreatePath({
		AgentRadius = 1.05,
		AgentHeight = 3.2,
		AgentCanJump = false,
		AgentCanClimb = false,
		WaypointSpacing = 3.0,
		Costs = {
			RacStairsNoAccess = math.huge,
			DanStairs = math.huge,
		},
	})

	local state = "idle"
	local currentTargetName = ""
	local cooldownUntil = 0
	local lastCueAt = 0
	local lastLightCheckAt = 0
	local isLitCached = false
	local lastPathAt = 0
	local lastGoalPos = nil
	local waypoints = {}
	local wpIndex = 1
	local lastStepAt = os.clock()

	local function setState(newState, targetName)
		local tName = targetName or "none"
		if newState ~= state or (newState == "chasing" and tName ~= currentTargetName) then
			state = newState
			currentTargetName = tName
			root:SetAttribute("State", state)
			if state == "frozen" or state == "chasing" then
				glog("STATE|%s|target=%s", state, tName)
			end
		end
	end

	local function resetHome(enterCooldown)
		root:PivotTo(HOME_CF)
		if bodyHitbox then
			bodyHitbox.CanCollide = true
		end
		waypoints = {}
		wpIndex = 1
		lastGoalPos = nil
		if enterCooldown then
			cooldownUntil = os.clock() + RESET_COOLDOWN
			setState("cooldown", "none")
			glog("RESET")
		else
			setState("idle", "none")
		end
	end

	while root and root.Parent do
		local now = os.clock()
		local dt = math.clamp(now - lastStepAt, 0.01, 0.15)
		lastStepAt = now

		if now < cooldownUntil then
			if (rootPart.Position - HOME_CF.Position).Magnitude > 0.5 then
				root:PivotTo(HOME_CF)
			end
			task.wait(0.1)
			continue
		end

		local guyPos = rootPart.Position
		local bestPlr, bestChar, bestHrp, bestDist = nil, nil, nil, math.huge
		local anyInBasement = false
		for _, plr in ipairs(Players:GetPlayers()) do
			local char, hrp = isPlayerAliveAndFree(plr)
			if char and hrp and not plr:GetAttribute("RacEndingSafe") and not plr:GetAttribute("RacEliminated") and inBasement(hrp.Position) then
				anyInBasement = true
				-- Ignore players already caught once this round (no chasing, targeting, or catching)
				if not caughtByUserId[plr.UserId] and not isInStairZone(hrp.Position) then
					local d = (hrp.Position - guyPos).Magnitude
					if d < bestDist then
						bestDist = d
						bestPlr, bestChar, bestHrp = plr, char, hrp
					end
				end
			end
		end

		if not anyInBasement then
			if (guyPos - HOME_CF.Position).Magnitude > 0.6 then
				resetHome(false)
			else
				setState("idle", "none")
				if bodyHitbox then bodyHitbox.CanCollide = true end
			end
			task.wait(0.1)
			continue
		end

		-- 10 Hz server-authoritative light check (freezes when lit even for atmosphere);
		-- rb44: also re-check right away when a lit report arrived since the last check
		if litReportDirty or now - lastLightCheckAt >= 0.1 then
			litReportDirty = false
			lastLightCheckAt = now
			isLitCached = isLitByAnyPlayer(guyPos, now)
		end

		if isLitCached then
			if state == "chasing" then
				lastCueAt = playFreezeCue(now, lastCueAt)
			end
			setState("frozen", bestPlr and bestPlr.Name or "none")
			task.wait(0.066)
			continue
		end

		if not bestPlr or not bestHrp then
			-- Only already-caught players remain in basement: stay/return home and ignore them
			if (guyPos - HOME_CF.Position).Magnitude > 0.6 then
				resetHome(false)
			else
				setState("idle", "none")
				if bodyHitbox then bodyHitbox.CanCollide = true end
			end
			task.wait(0.1)
			continue
		end

		-- Chasing unlit eligible player
		if bodyHitbox then
			bodyHitbox.CanCollide = false
		end
		setState("chasing", bestPlr.Name)

		local targetFlatDist = Vector3.new(bestHrp.Position.X - guyPos.X, 0, bestHrp.Position.Z - guyPos.Z).Magnitude
		if targetFlatDist <= CATCH_DIST and math.abs(bestHrp.Position.Y - FLOOR_Y) < 4.5 then
			local losOk = hasClearLOS(guyPos + Vector3.new(0, 1.6, 0), bestHrp.Position + Vector3.new(0, 1.2, 0), { bestChar, root })
			if losOk then
				caughtByUserId[bestPlr.UserId] = true
				glog("CATCH|%s", bestPlr.Name)
				glog("ONCE|%s", bestPlr.Name)
				applySlowSafely(bestPlr, bestChar)
				scareRemote:FireClient(bestPlr, {
					slowDuration = SLOW_DURATION,
					lightKillDuration = LIGHT_KILL_DURATION,
					roarId = SCARE_ROAR_ID,
					shriekId = SCARE_SHRIEK_ID,
				})
				RacScreenShake.Shake(bestPlr, "GrinMan")
				resetHome(true)
				task.wait(0.1)
				continue
			end
		end

		local goalPos = clampBasementPos(bestHrp.Position)
		local needPath = (now - lastPathAt >= PATH_RECOMPUTE_SEC)
			or (not lastGoalPos)
			or ((goalPos - lastGoalPos).Magnitude > 3.0)
			or (wpIndex > #waypoints)

		if needPath then
			lastPathAt = now
			lastGoalPos = goalPos
			local okPath = pcall(function()
				pathObj:ComputeAsync(Vector3.new(guyPos.X, FLOOR_Y + 0.5, guyPos.Z), Vector3.new(goalPos.X, FLOOR_Y + 0.5, goalPos.Z))
			end)
			waypoints = {}
			wpIndex = 1
			if okPath and pathObj.Status == Enum.PathStatus.Success then
				for _, wp in ipairs(pathObj:GetWaypoints()) do
					if inBasement(wp.Position) and not isInStairZone(wp.Position) then
						table.insert(waypoints, clampBasementPos(wp.Position))
					end
				end
				if #waypoints >= 2 then
					wpIndex = 2
				end
			else
				if hasClearLOS(guyPos + Vector3.new(0, 1.5, 0), goalPos + Vector3.new(0, 1.5, 0), { bestChar, root }) then
					waypoints = { goalPos }
					wpIndex = 1
				end
			end
		end

		local moveTarget = waypoints[wpIndex]
		if moveTarget then
			local flatDelta = Vector3.new(moveTarget.X - guyPos.X, 0, moveTarget.Z - guyPos.Z)
			local d = flatDelta.Magnitude
			if d < 0.8 and wpIndex < #waypoints then
				wpIndex += 1
				moveTarget = waypoints[wpIndex]
				flatDelta = Vector3.new(moveTarget.X - guyPos.X, 0, moveTarget.Z - guyPos.Z)
				d = flatDelta.Magnitude
			end
			if d > 0.05 then
				local step = math.min(CRAWL_SPEED * dt, d)
				local dir = flatDelta.Unit
				local nextPos = clampBasementPos(guyPos + dir * step)
				if not isInStairZone(nextPos) then
					local nextCF = CFrame.lookAt(nextPos, nextPos + dir, up)
					root:PivotTo(nextCF)
				end
			end
		end

		task.wait(0.066) -- rb44 perf: ~15 Hz chase steps (was ~30 Hz); freeze still reacts within ~0.1 s
	end
end)
