-- RacKyle (Script, RunContext = Server via init.meta.json)  -- Grok Bot "RAC builder", Dec 17 2026 (kyle1)
-- Gabe (Dec 17): "Kyle" in the Athletic Training room. Kyle sleeps in the glass box; the floor between the entrance and
-- the heat pack cabinet is covered in cookies. Step on ONE cookie and Kyle wakes, bursts out of the glass, runs you down
-- and eats you (full-screen face + chomp + roar), you die and respawn normally, then he walks back, the glass and the
-- cookies reset, and he falls asleep again.
--
-- The 3D model: the place already has Workspace.Kyle (one skinned MeshPart "KyleBody", AnimationController, ~4.98 x
-- 7.50 x 2.72) which RacDetails (rb21/rb22, worker 2) scales to fit and stands in its glass box (TrainingGlass_N/S/E,
-- box X -35..-20.6, Z -30..-19.1, front = TrainingGlass_E at X -20.6). Its size is kept. This script only puts a NEW
-- HEAD over his (head shell + hair + ears + neck) carrying an INVENTED, realistic face (original art made for this game
-- from a text description, not anyone's likeness; pixels in KyleFacePixels, drawn on clients as EditableImages):
-- eyes closed while asleep, eyes open + snarl when awake. While asleep he slumps a few degrees and breathes (the real
-- model stays inside RacDetails' box, so its keep-him-in-the-box watcher never fires). For the chase a copy of his body
-- ("TrainerBody", no AnimationController, no "kyle" in any name so RacDetails ignores it) does the running; the real
-- model is only hidden (Transparency) meanwhile and shown again when he is back asleep.
--
-- The goal is worker 2's heat pack cabinet (Workspace...AT_HeatPackCabinet, west wall at -34.6, -33.5, prompts
-- "Open" / "Grab Heat Pack"). Nothing here spawns another heat pack.
-- Cookies: KyleCookieLayout (62 cookies: 5 fences with alternating gaps + 2 chicane columns). A step = the player's
-- HumanoidRootPart within HitRadius (1.25) of a cookie centre while the feet are on the floor (checked every
-- Heartbeat on the server). Jumping is switched off inside the room (JumpHeight/JumpPower 0; nojump1: no longer restored on leaving) so
-- you cannot hop the fences.
-- Horror rules: no lights, no Neon, no SurfaceGuis, nothing glows; the eat face is a client ScreenGui. No "door" in any
-- name. Sounds (ProSoundEffects library): snore 9114663393, roar 9113980319, chomp 9119559515, glass 9114590265,
-- cookie crunch 9113734496. Never 9114826037 (Dan's catch).
-- AI: Kyle moves by CFrame only (anchored, CanCollide/CanQuery/CanTouch off). No Humanoid, no pathing, no tags; Dan
-- and Jay are never touched. Death is Humanoid.Health = 0 (same as RacCigarRoom), so the normal respawn runs.
-- Output lines start with "RACKYLE|". Rollback: delete the RacKyle folder from JayModules.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RacScreenShake = require(ReplicatedStorage:WaitForChild("JayModules"):WaitForChild("RacScreenShake"))
local Debris = game:GetService("Debris")
if not RunService:IsServer() then
	return
end
if workspace:GetAttribute("RacKyleStarted") then
	return
end
workspace:SetAttribute("RacKyleStarted", true)

local function log(fmt, ...)
	print("RACKYLE|" .. string.format(fmt, ...))
end
local function v3(v)
	return string.format("%.2f,%.2f,%.2f", v.X, v.Y, v.Z)
end

local Layout = require(script:WaitForChild("KyleCookieLayout"))

-- start1 (Gabe, Dec 17 2026): Kyle does nothing until the intro's blackout boom. ReplicatedStorage attribute
-- RacGameStarted is false (or nil) until then and never goes back. His sleeping/breathing idle and snore keep running.
local function gameStarted()
	return ReplicatedStorage:GetAttribute("RacGameStarted") == true
end
task.spawn(function()
	if not gameStarted() then
		log("GATE|waiting|cookies and wake ignored until RacGameStarted = true")
		while not gameStarted() do
			ReplicatedStorage:GetAttributeChangedSignal("RacGameStarted"):Wait()
		end
	end
	log("GATE|started|Kyle live")
end)

local C = {
	Room = { -34.9, -1.6, -39.9, -3.02 }, -- x1, x2, z1, z2 (RacDetails TRAINING|BOUNDS)
	FloorY = 0,
	Box = { -35.0, -20.6, -30.0, -19.1 }, -- glass box (RacDetails C.KyleInBox.Box)
	Home = { -27.8, -24.55 }, -- RacDetails C.KyleInBox.Center (fallback only)
	FrontGlass = "TrainingGlass_E",
	ExitX = -19.3, -- first point outside the glass front
	HeadSize = Vector3.new(1.0, 1.3, 1.12), -- for a 6.7-stud-tall body; scaled with his height
	ChaseSpeed = 31,
	ReturnSpeed = 9,
	ChaseTimeout = 8,
	CatchDist = 3.0,
	WakeTime = 1.0,
	EatTime = 1.15,
	ResetGrace = 1.5, -- s after he is back asleep before a cookie can wake him again
	Snd = {
		Snore = "rbxassetid://9114663393", -- Gross Snoring CU Breathing Inhale Exhale 1 (SFX)
		Roar = "rbxassetid://9113980319", -- Creature Mix Giant Crab Monster Roar Growl 1 (SFX)
		Chomp = "rbxassetid://9119559515", -- Squishy Bone Cracks 4 (SFX)
		Glass = "rbxassetid://9114590265", -- Glass Break 2 (SFX) crash, shatter, debris
		Crunch = "rbxassetid://9113734496", -- Celery Break 1 (SFX) = cookie crunch underfoot
	},
}

local Mat = Enum.Material
local SMOOTH = Enum.SurfaceType.Smooth
local function part(parent, name, size, cf, color, mat, shape)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.CastShadow = true
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = mat or Mat.SmoothPlastic
	p.TopSurface = SMOOTH
	p.BottomSurface = SMOOTH
	if shape then
		p.Shape = shape
	end
	p.Parent = parent
	return p
end
local function ell(parent, name, size, cf, color, mat)
	local p = part(parent, name, size, cf, color, mat)
	local sm = Instance.new("SpecialMesh")
	sm.MeshType = Enum.MeshType.Sphere
	sm.Parent = p
	return p
end
local function sound(parent, name, id, vol, maxD, speed, looped)
	local s = Instance.new("Sound")
	s.Name = name
	s.SoundId = id
	s.Volume = vol
	s.RollOffMode = Enum.RollOffMode.InverseTapered
	s.RollOffMinDistance = 6
	s.RollOffMaxDistance = maxD
	s.PlaybackSpeed = speed or 1
	s.Looped = looped or false
	s.Parent = parent
	return s
end
local function inRoom(p, pad)
	pad = pad or 0
	return p.X >= C.Room[1] - pad and p.X <= C.Room[2] + pad and p.Z >= C.Room[3] - pad and p.Z <= C.Room[4] + pad
		and p.Y > C.FloorY - 2 and p.Y < C.FloorY + 9
end
local function inBox(p, pad)
	pad = pad or 0
	return p.X > C.Box[1] - pad and p.X < C.Box[2] + pad and p.Z > C.Box[3] - pad and p.Z < C.Box[4] + pad
end
local function flat(v)
	local f = Vector3.new(v.X, 0, v.Z)
	return f.Magnitude > 1e-3 and f.Unit or Vector3.xAxis
end

---------------------------------------------------------------- 1. the model RacDetails put in the glass box
local kyleModel, kyleRoot
local function findKyle()
	local m = workspace:FindFirstChild("Kyle")
	if not (m and m:IsA("Model")) then
		m = nil
		for _, d in ipairs(workspace:GetChildren()) do
			if d:IsA("Model") and string.find(string.lower(d.Name), "kyle", 1, true) and not Players:GetPlayerFromCharacter(d) then
				m = d
				break
			end
		end
	end
	if not m then
		return nil
	end
	local root = m.PrimaryPart
	if not root then
		local best = 0
		for _, d in ipairs(m:GetDescendants()) do
			if d:IsA("BasePart") and d.Size.Magnitude > best then
				root, best = d, d.Size.Magnitude
			end
		end
	end
	return m, root
end
do
	local t0 = os.clock()
	while os.clock() - t0 < 120 do
		kyleModel, kyleRoot = findKyle()
		if kyleModel and kyleRoot then
			break
		end
		task.wait(1)
	end
	if kyleModel then
		-- wait until RacDetails has scaled him and stood him in the box, and he stops moving for 3 s
		local last, still, t1 = nil, 0, os.clock()
		while os.clock() - t1 < 60 do
			local okP, pv = pcall(function()
				return kyleModel:GetPivot().Position
			end)
			if okP and inBox(pv) then
				if last and (pv - last).Magnitude < 0.01 then
					still += 0.5
				else
					still = 0
				end
				last = pv
				if still >= 3 then
					break
				end
			end
			task.wait(0.5)
		end
	end
end

local home -- CFrame on the floor at his sleeping spot, LookVector = his facing (+X out of the box)
local bodyParts = {} -- { part, rel = home:ToObjectSpace(part.CFrame), transparency }
local bodyHeight, bodyTop
if kyleModel and kyleRoot then
	local okB, bcf, bsz = pcall(function()
		return kyleModel:GetBoundingBox()
	end)
	local pv = kyleModel:GetPivot()
	local look = flat(pv.LookVector)
	local feet = Vector3.new(bcf.Position.X, bcf.Position.Y - bsz.Y / 2, bcf.Position.Z)
	home = CFrame.lookAt(feet, feet + look)
	bodyHeight = bsz.Y
	bodyTop = bcf.Position.Y + bsz.Y / 2
	for _, d in ipairs(kyleModel:GetDescendants()) do
		if d:IsA("BasePart") then
			table.insert(bodyParts, { part = d, rel = home:ToObjectSpace(d.CFrame), transparency = d.Transparency, anchored = d.Anchored })
		end
	end
	log("BODY|%s|%d part(s), root %s anchored %s|bounding box %.2f x %.2f x %.2f, feet %s|facing %s|inside the glass box %s|scale %.3f|baked %s",
		kyleModel:GetFullName(), #bodyParts, kyleRoot.Name, tostring(kyleRoot.Anchored), bsz.X, bsz.Y, bsz.Z, v3(feet), v3(look),
		tostring(inBox(feet)), kyleModel:GetScale(), tostring(kyleModel:GetAttribute("RacKyleBaked") == true))
	if not okB then
		log("WARN|bounding box failed")
	end
end

-- fallback: no Kyle model in the place -> a plain part body (big man, black quarter-zip, dark trousers) at the box centre
local fallbackBody
if not home then
	local feet = Vector3.new(C.Home[1], C.FloorY, C.Home[2])
	home = CFrame.lookAt(feet, feet + Vector3.xAxis)
	bodyHeight = 6.7
	bodyTop = C.FloorY + 6.7
	fallbackBody = Instance.new("Model")
	fallbackBody.Name = "TrainerFallbackBody"
	local CHAR = Color3.fromRGB(26, 27, 30)
	local PANT = Color3.fromRGB(38, 40, 46)
	local GREY = Color3.fromRGB(128, 130, 134)
	local SKN = Color3.fromRGB(190, 146, 120)
	local function at(x, y, z)
		return home * CFrame.new(x, y, -z)
	end
	for _, s in ipairs({ -0.55, 0.55 }) do
		part(fallbackBody, "Leg", Vector3.new(0.95, 3.0, 1.05), at(s, 1.55, 0), PANT, Mat.Fabric)
		part(fallbackBody, "Shoe", Vector3.new(0.9, 0.3, 1.4), at(s, 0.15, 0.15), Color3.fromRGB(20, 20, 22), Mat.SmoothPlastic)
		part(fallbackBody, "Arm", Vector3.new(0.75, 2.5, 0.85), at(s * 1.6, 4.3, 0), CHAR, Mat.Fabric)
		ell(fallbackBody, "Hand", Vector3.new(0.6, 0.75, 0.5), at(s * 1.6, 2.9, 0), SKN)
	end
	ell(fallbackBody, "Belly", Vector3.new(2.7, 2.2, 1.9), at(0, 3.7, 0.15), CHAR, Mat.Fabric)
	part(fallbackBody, "Torso", Vector3.new(2.6, 2.4, 1.5), at(0, 4.6, 0), CHAR, Mat.Fabric)
	part(fallbackBody, "Collar", Vector3.new(1.0, 0.35, 0.9), at(0, 5.9, 0), GREY, Mat.Fabric)
	part(fallbackBody, "Zip", Vector3.new(0.05, 0.9, 0.04), at(0, 5.35, 0.76), Color3.fromRGB(70, 72, 76), Mat.Metal)
	part(fallbackBody, "ChestPatch", Vector3.new(0.45, 0.3, 0.03), at(0.62, 5.2, 0.76), Color3.fromRGB(150, 150, 150), Mat.Fabric)
	for _, d in ipairs(fallbackBody:GetChildren()) do
		if d:IsA("BasePart") then
			table.insert(bodyParts, { part = d, rel = home:ToObjectSpace(d.CFrame), transparency = 0, anchored = true })
		end
	end
	log("BODY|no Kyle model found in Workspace after 120 s|built TrainerFallbackBody (%d parts) at %s", #bodyParts, v3(home.Position))
end


---------------------------------------------------------------- 2. RacTrainer model: head, sounds, cookies
local root = Instance.new("Model")
root.Name = "RacTrainer"
root:SetAttribute("State", "Building")
root:SetAttribute("FaceAwake", false)
if fallbackBody then
	fallbackBody.Parent = root
end
local S = math.clamp(bodyHeight / 6.7, 0.75, 1.35) -- head scale

---------------------------------------------------------------- 1b. kyle2: plain skin body + too-small cropped tee (Gabe 9:34 AM PT)
-- "his head looks good. The body needs to just be a skin color texture, and give him a fat person shirt that doesn't
-- cover his belly button." Runtime only (nothing saved into the place, no RacDetails file touched):
--   * KyleBody (and any other body part) loses TextureID / TextureContent, child SurfaceAppearance / Texture / Decal,
--     and gets the head's skin colour with SmoothPlastic.
--   * the chaser copy is made skin the same way.
--   * a watcher re-applies the skin if anything puts the old texture or colour back.
-- The shirt, sleeves, hem band and the navel are extra body parts (anchored, no collision) that follow the sleep pose and
-- are copied into the chaser, because they are added to bodyParts below.
local SKIN = Color3.fromRGB(170, 130, 109)
pcall(function()
	SKIN = require(script:WaitForChild("KyleFacePixels")).SkinColor
end)
local bodyMesh = kyleRoot
local skinWatch = {}
local function describeLook(p)
	local bits = { p.ClassName, "material " .. p.Material.Name, ("color %d,%d,%d"):format(p.Color.R * 255, p.Color.G * 255, p.Color.B * 255) }
	if p:IsA("MeshPart") then
		table.insert(bits, "TextureID " .. (p.TextureID ~= "" and p.TextureID or "none"))
		pcall(function()
			table.insert(bits, "TextureContent " .. tostring(p.TextureContent.SourceType))
		end)
	end
	local kids = {}
	for _, d in ipairs(p:GetDescendants()) do
		if d:IsA("SurfaceAppearance") or d:IsA("Texture") or d:IsA("Decal") or d:IsA("Shirt") or d:IsA("Pants") or d:IsA("ShirtGraphic") then
			table.insert(kids, d.ClassName .. " " .. d.Name)
		end
	end
	table.insert(bits, "children " .. (#kids > 0 and table.concat(kids, ", ") or "none"))
	return table.concat(bits, "|")
end
local function makeSkin(p)
	if p:IsA("MeshPart") then
		pcall(function()
			p.TextureID = ""
		end)
		pcall(function()
			p.TextureContent = Content.none
		end)
	end
	for _, d in ipairs(p:GetDescendants()) do
		if d:IsA("SurfaceAppearance") or d:IsA("Texture") or d:IsA("Decal") or d:IsA("Shirt") or d:IsA("Pants") or d:IsA("ShirtGraphic") then
			d:Destroy()
		elseif d:IsA("SpecialMesh") then
			pcall(function()
				d.TextureId = ""
			end)
		end
	end
	p.Color = SKIN
	p.Material = Mat.SmoothPlastic
	pcall(function()
		p.MaterialVariant = ""
	end)
	p.Reflectance = 0
end
local function isSkin(p)
	if p.Color ~= SKIN or p.Material ~= Mat.SmoothPlastic then
		return false
	end
	if p:IsA("MeshPart") and p.TextureID ~= "" then
		return false
	end
	for _, d in ipairs(p:GetChildren()) do
		if d:IsA("SurfaceAppearance") or d:IsA("Texture") or d:IsA("Decal") then
			return false
		end
	end
	return true
end
if bodyMesh then
	log("SKIN|before|%s|%s|size %.2f,%.2f,%.2f", bodyMesh:GetFullName(), describeLook(bodyMesh), bodyMesh.Size.X, bodyMesh.Size.Y, bodyMesh.Size.Z)
end
for _, bp in ipairs(bodyParts) do
	makeSkin(bp.part)
	table.insert(skinWatch, bp.part)
end
if bodyMesh then
	log("SKIN|after|%s", describeLook(bodyMesh))
end

-- body frame: origin at the feet on the floor, +x = his right? (home's X axis), +f = forward, y = up
local outfit = Instance.new("Model")
outfit.Name = "TrainerOutfit"
local meshCentre = bodyMesh and home:PointToObjectSpace(bodyMesh.Position) or Vector3.zero
local cx, cf0 = meshCentre.X, -meshCentre.Z -- mesh centre sideways / forward, relative to the feet
local Hb = bodyHeight
local shirtParts = {}
local function outfitPart(name, size, x, y, f, color, shape, rot)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Size = size
	p.Color = color
	p.Material = Mat.Fabric
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	if shape == "ball" then
		p.Shape = Enum.PartType.Ball
	elseif shape == "cyl" then
		p.Shape = Enum.PartType.Cylinder
	elseif shape == "ell" then
		local sm = Instance.new("SpecialMesh")
		sm.MeshType = Enum.MeshType.Sphere
		sm.Parent = p
	end
	p.CFrame = home * CFrame.new(cx + x, y, -(cf0 + f)) * (rot or CFrame.new())
	p.Parent = outfit
	table.insert(shirtParts, p)
	return p
end
local TEE = Color3.fromRGB(112, 58, 60) -- faded maroon, plain
local TEE_DK = Color3.fromRGB(88, 44, 46) -- hem / collar band
local TEE_LT = Color3.fromRGB(150, 128, 112) -- small invented graphic (plain ring), no logo
local NAVEL = Color3.fromRGB(112, 80, 66)

-- estimates from the mesh bounds (height 6.70): shoulders 0.815 H, belly button 0.56 H, chest front/back from depth
local yTop = 0.815 * Hb -- shoulders / top of the tee
local yHem = 0.615 * Hb -- hem: clearly above the belly button
local yNavel = 0.56 * Hb
local torsoW = 2.95 * S -- side to side, slightly larger than the torso
local torsoD = 2.50 * S -- front to back (mesh depth 2.43)
local teeH = yTop - yHem

outfitPart("TeeBody", Vector3.new(torsoW, teeH, torsoD), 0, (yTop + yHem) / 2, 0.02 * S, TEE, "ell")
outfitPart("TeeChest", Vector3.new(torsoW * 0.92, teeH * 0.8, torsoD * 0.55), 0, yTop - teeH * 0.42, torsoD * 0.3, TEE, "ell")
outfitPart("TeeUpperBack", Vector3.new(torsoW * 0.92, teeH * 0.8, torsoD * 0.5), 0, yTop - teeH * 0.42, -torsoD * 0.3, TEE, "ell")
-- hem band hugs the bottom edge of the tee ellipsoid (its outline is narrower down there), so it does not stick out sideways
local hemT = 1 - 0.06 * S / (teeH / 2) -- distance from the tee centre, as a fraction of its half height
local hemK = math.sqrt(1 - hemT * hemT)
outfitPart("TeeHemBand", Vector3.new(torsoW * hemK + 0.04 * S, 0.12 * S, torsoD * hemK + 0.04 * S), 0, yHem + 0.06 * S, 0.02 * S, TEE_DK, "ell")
for _, sx in ipairs({ -1, 1 }) do
	outfitPart("TeeShoulder", Vector3.new(0.95, 0.62, 0.95) * S, sx * torsoW * 0.47, yTop - 0.22 * S, 0, TEE, "ell")
	-- short sleeve over the upper arm, angled down and out
	local sleeve = outfitPart("TeeSleeve", Vector3.new(0.85 * S, 0.95 * S, 0.95 * S), sx * (torsoW * 0.5 + 0.32 * S), yTop - 0.5 * S, 0, TEE, "cyl",
		CFrame.Angles(0, 0, math.rad(sx * 62)))
	sleeve.Material = Mat.Fabric
	outfitPart("TeeSleeveBand", Vector3.new(0.1 * S, 0.98 * S, 0.98 * S), sx * (torsoW * 0.5 + 0.62 * S), yTop - 0.66 * S, 0, TEE_DK, "cyl",
		CFrame.Angles(0, 0, math.rad(sx * 62)))
end
outfitPart("TeeCollarBack", Vector3.new(1.25 * S, 0.14 * S, 0.5 * S), 0, yTop - 0.02 * S, -0.42 * S, TEE_DK, "ell")
outfitPart("TeeCollarFront", Vector3.new(1.25 * S, 0.12 * S, 0.45 * S), 0, yTop - 0.1 * S, 0.4 * S, TEE_DK, "ell")
-- small invented graphic on the chest: a faded ring with a dot (no text, no logo)
local ring = outfitPart("TeeGraphicRing", Vector3.new(0.04 * S, 0.62 * S, 0.62 * S), 0.0, yTop - teeH * 0.45, torsoD * 0.575 + 0.0, TEE_LT, "cyl",
	CFrame.Angles(0, math.rad(90), 0))
ring.Material = Mat.Fabric
outfitPart("TeeGraphicDot", Vector3.new(0.04 * S, 0.2 * S, 0.2 * S), 0.0, yTop - teeH * 0.45, torsoD * 0.575 + 0.01 * S, TEE_LT, "cyl",
	CFrame.Angles(0, math.rad(90), 0))

-- belly below the hem: a skin bulge so the belly reads round, with the navel on its front (pushed out past the bulge)
local yBellyTop = yHem + 0.1 * S
local yBellyBot = 0.40 * Hb
local bellyH = yBellyTop - yBellyBot
local bulge = outfitPart("BellyBulge", Vector3.new(torsoW * 0.9, bellyH, torsoD * 1.06), 0, (yBellyTop + yBellyBot) / 2, 0.1 * S, SKIN, "ell")
bulge.Material = Mat.SmoothPlastic
local navel = outfitPart("Navel", Vector3.new(0.2 * S, 0.3 * S, 0.1 * S), 0, yNavel, 0.1 * S + torsoD * 1.06 / 2 + 0.01 * S, NAVEL, "ell")
navel.Material = Mat.SmoothPlastic
outfit.Parent = root
table.insert(skinWatch, bulge)

-- kyle4 (Gabe 9:49 AM PT): "try to shape them around his body better". The shorts are now fitted to KyleBody's REAL
-- shape, measured at runtime: horizontal rays from a ring around him, every 0.1 stud from Y 0.9 to 4.3 (relative to his
-- feet), 48 angles, whitelist = KyleBody only, hitting both faces so entry/exit points give the outline. The hits are
-- split into leg clusters (below the crotch) and the hip/belly outline. Each shorts leg is a stack of overlapping
-- upright cylinders centred on the measured thigh centre, radius = thigh radius + 0.12 at the top growing to +0.35 at
-- the hem (loose). Hips/seat: rounded ellipsoid following the measured hip outline (+0.1). Waistband: thin ring of
-- segments on the measured outline (+0.13) right under the belly fold, with a red pinstripe. White side piping follows
-- the leg curve; hem rings are cylinders around each leg (white / red / white). No logos.
-- Same rules as the tee (anchored, no collide/query/touch, in shirtParts -> bodyParts). NOT added to skinWatch.
-- If the measurement fails (no mesh / collision too coarse), the kyle3b box shorts are built instead (logged).
local SHORT_RED = Color3.fromRGB(30, 60, 150) -- blueshorts-1 (Gabe 6:02 PM Dec 23): was (200, 30, 40); variable name kept
local SHORT_WHITE = Color3.fromRGB(236, 232, 222)
local yShortTop = yBellyBot - 0.08 * S -- just under the belly bulge (fallback value; refined from the scan)
local yShortBot = 1.05 * (Hb / 6.7) -- just below the knee
local UP_CYL = CFrame.Angles(0, 0, math.rad(90)) -- cylinder axis X -> upright

---------------------------------------------------------------- body scan
local scan = nil -- { [yi] = { y=, pts={ {x=, f=} } } }
local scanInfo = "not run"
do
	local okScan, errScan = pcall(function()
		if not (bodyMesh and bodyMesh:IsA("BasePart") and kyleModel) then
			scanInfo = "no Kyle mesh"
			return
		end
		local fid = "n/a"
		pcall(function()
			fid = bodyMesh.CollisionFidelity.Name
		end)
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Include
		params.FilterDescendantsInstances = { bodyMesh }
		pcall(function()
			params.RespectCanCollide = false
		end)
		local wasQuery = bodyMesh.CanQuery
		bodyMesh.CanQuery = true
		local res = {}
		local totalHits = 0
		local N = 48
		local R = 6
		for yi = 9, 43 do
			local y = yi / 10
			local pts = {}
			for k = 0, N - 1 do
				local ang = k / N * math.pi * 2
				local dx, df = math.cos(ang), math.sin(ang)
				-- cast inward from the ring, collecting every surface crossing (exit the hit part and continue)
				local startD = R
				for _ = 1, 6 do
					local o = home * CFrame.new(cx + dx * startD, y, -(cf0 + df * startD))
					local dirW = (home * CFrame.new(cx, y, -cf0)).Position - o.Position
					if dirW.Magnitude < 0.05 then
						break
					end
					local hit = workspace:Raycast(o.Position, dirW.Unit * (startD + 0.5), params)
					if not hit then
						break
					end
					local lp = home:PointToObjectSpace(hit.Position)
					table.insert(pts, { x = lp.X - cx, f = -lp.Z - cf0 })
					totalHits += 1
					local travelled = (hit.Position - o.Position).Magnitude
					startD = startD - travelled - 0.02
					if startD < 0.05 then
						break
					end
				end
			end
			res[yi] = { y = y, pts = pts }
		end
		bodyMesh.CanQuery = wasQuery
		scan = res
		scanInfo = string.format("CollisionFidelity %s|%d surface hits over %d slices", fid, totalHits, 43 - 9 + 1)
	end)
	if not okScan then
		scan = nil
		scanInfo = "scan error: " .. tostring(errScan)
	end
end

-- outline helpers (coordinates relative to the mesh centre: x = his right axis, f = forward)
local function sliceAt(y)
	if not scan then
		return nil
	end
	return scan[math.clamp(math.floor(y * 10 + 0.5), 9, 43)]
end
local function bbox(pts)
	local x0, x1, f0, f1 = math.huge, -math.huge, math.huge, -math.huge
	for _, p in ipairs(pts) do
		x0, x1 = math.min(x0, p.x), math.max(x1, p.x)
		f0, f1 = math.min(f0, p.f), math.max(f1, p.f)
	end
	return x0, x1, f0, f1
end
-- split a slice's points into clusters along x (gap > 0.12)
local function clustersX(pts)
	local sorted = table.clone(pts)
	table.sort(sorted, function(p, q)
		return p.x < q.x
	end)
	local out, cur = {}, nil
	for _, p in ipairs(sorted) do
		if not cur or p.x - cur.maxx > 0.12 then
			cur = { pts = {}, maxx = p.x }
			table.insert(out, cur)
		end
		table.insert(cur.pts, p)
		cur.maxx = math.max(cur.maxx, p.x)
	end
	return out
end
-- thigh measurement on one side: returns centre x, centre f, half width, half depth (nil if not found)
local function thigh(y, side)
	local sl = sliceAt(y)
	if not sl or #sl.pts < 6 then
		return nil
	end
	local cl = clustersX(sl.pts)
	local best = nil
	for _, c in ipairs(cl) do
		local x0, x1, f0, f1 = bbox(c.pts)
		local mid = (x0 + x1) / 2
		if #c.pts >= 4 and ((side < 0 and mid < -0.05) or (side > 0 and mid > 0.05)) then
			-- prefer the cluster nearest the middle on that side (skip an arm hanging beside the leg)
			if not best or math.abs(mid) < math.abs(best.mid) then
				best = { mid = mid, cx = mid, cf = (f0 + f1) / 2, hw = (x1 - x0) / 2, hd = (f1 - f0) / 2 }
			end
		end
	end
	return best
end
local function legsSeparated(y)
	return thigh(y, -1) ~= nil and thigh(y, 1) ~= nil
end

local fitted = false
local scanLines = {}
if scan then
	-- crotch: highest y (below 2.6) where the legs are two separate clusters; above it one piece
	local yCrotch = nil
	for yi = 26, 10, -1 do
		if legsSeparated(yi / 10) then
			yCrotch = yi / 10
			break
		end
	end
	-- belly fold / underside: the front-most point of the belly between 2.6 and 4.0, then the waistband sits just
	-- under the fold where the front starts coming back in... use the lowest front-bulge: max front f in 2.6..3.8
	local bellyFrontY, bellyFrontF = nil, -math.huge
	for yi = 26, 38 do
		local sl = scan[yi]
		if sl then
			for _, p in ipairs(sl.pts) do
				if math.abs(p.x) < 0.6 and p.f > bellyFrontF then
					bellyFrontF, bellyFrontY = p.f, yi / 10
				end
			end
		end
	end
	-- hip outline extents between the crotch and the waist
	local hip = { x0 = math.huge, x1 = -math.huge, f0 = math.huge, f1 = -math.huge }
	local yHipLo = (yCrotch or 2.0) + 0.1
	for yi = math.floor(yHipLo * 10), math.floor((yShortTop + 0.1) * 10) do
		local sl = scan[yi]
		if sl and #sl.pts > 0 then
			local x0, x1, f0, f1 = bbox(sl.pts)
			hip.x0, hip.x1 = math.min(hip.x0, x0), math.max(hip.x1, x1)
			hip.f0, hip.f1 = math.min(hip.f0, f0), math.max(hip.f1, f1)
		end
	end
	for yi = 9, 43 do
		local sl = scan[yi]
		if sl then
			local x0, x1, f0, f1 = bbox(sl.pts)
			local tl, tr = thigh(yi / 10, -1), thigh(yi / 10, 1)
			table.insert(scanLines, string.format("%.1f:n%d x %.2f..%.2f f %.2f..%.2f%s", yi / 10, #sl.pts, x0, x1, f0, f1,
				(tl and tr) and string.format(" legs L(c %.2f,%.2f r %.2f/%.2f) R(c %.2f,%.2f r %.2f/%.2f)", tl.cx, tl.cf, tl.hw, tl.hd, tr.cx, tr.cf, tr.hw, tr.hd) or ""))
		end
	end
	log("SCAN|%s|crotch Y %s|belly front max at Y %s (f %.2f)|hips x %.2f..%.2f f %.2f..%.2f (back..front)", scanInfo,
		tostring(yCrotch), tostring(bellyFrontY), bellyFrontF, hip.x0, hip.x1, hip.f0, hip.f1)
	for i = 1, #scanLines, 6 do
		log("SCAN|slices|%s", table.concat(scanLines, " | ", i, math.min(i + 5, #scanLines)))
	end

	local tl0, tr0 = thigh(yShortBot + 0.1, -1), thigh(yShortBot + 0.1, 1)
	if yCrotch and tl0 and tr0 and hip.x1 > hip.x0 then
		fitted = true
		-- waistband just under the belly fold: keep the belly + navel visible; never above the old top + 0.15
		if bellyFrontY and bellyFrontY - 0.35 > yShortTop then
			yShortTop = math.min(bellyFrontY - 0.35, yBellyBot + 0.15)
		end
		local yBandH = 0.24 * S
		local hipCx, hipCf = (hip.x0 + hip.x1) / 2, (hip.f0 + hip.f1) / 2
		local hipW, hipD = (hip.x1 - hip.x0) + 0.2, (hip.f1 - hip.f0) + 0.2
		local yHipTop = yShortTop - yBandH + 0.04
		local yHipBot = yCrotch - 0.25
		-- hips / seat
		outfitPart("ShortsHips", Vector3.new(hipW, yHipTop - yHipBot, hipD), hipCx, (yHipTop + yHipBot) / 2, hipCf, SHORT_RED, "ell")
		outfitPart("ShortsSeat", Vector3.new(hipW * 0.9, (yHipTop - yHipBot) * 0.9, hipD * 0.7), hipCx, (yHipTop + yHipBot) / 2 - 0.05, hipCf - hipD * 0.18, SHORT_RED, "ell")
		-- waistband ring: thin segments around an ellipse on the outline (+0.13)
		local wy = yShortTop - yBandH / 2
		local wsl = sliceAt(yShortTop - yBandH / 2)
		local wx0, wx1, wf0, wf1 = hip.x0, hip.x1, hip.f0, hip.f1
		if wsl and #wsl.pts > 4 then
			wx0, wx1, wf0, wf1 = bbox(wsl.pts)
		end
		local wa, wb = (wx1 - wx0) / 2 + 0.13, (wf1 - wf0) / 2 + 0.13
		local wcx, wcf = (wx0 + wx1) / 2, (wf0 + wf1) / 2
		local SEG = 20
		for i = 0, SEG - 1 do
			local t0 = i / SEG * math.pi * 2
			local t1 = (i + 1.25) / SEG * math.pi * 2
			local p0 = Vector3.new(wcx + wa * math.cos(t0), 0, wcf + wb * math.sin(t0))
			local p1 = Vector3.new(wcx + wa * math.cos(t1), 0, wcf + wb * math.sin(t1))
			local len = (p1 - p0).Magnitude
			local mid = (p0 + p1) / 2
			local dir = (p1 - p0).Unit
			-- local part axes: build a CFrame whose X follows the segment
			local yaw = math.atan2(-dir.Z, dir.X)
			local rot = CFrame.Angles(0, yaw, 0)
			outfitPart("ShortsWaistSeg" .. i, Vector3.new(len, yBandH, 0.09), mid.X, wy, mid.Z, SHORT_WHITE, nil, rot)
			outfitPart("ShortsWaistPin" .. i, Vector3.new(len, 0.035, 0.1), mid.X, wy, mid.Z, SHORT_RED, nil, rot)
		end

		-- legs
		local step = 0.14
		for _, side in ipairs({ -1, 1 }) do
			local tag = side < 0 and "L" or "R"
			local n = 0
			local y = yShortBot + 0.02
			while y <= yCrotch + 0.12 do
				local th = thigh(y, side) or thigh(y - 0.1, side) or thigh(y + 0.1, side)
				if th then
					n += 1
					local k = math.clamp((yCrotch - y) / math.max(yCrotch - yShortBot, 0.1), 0, 1) -- 0 top, 1 hem
					local clear = 0.12 + (0.35 - 0.12) * k
					local rx = th.hw + clear
					local rf = th.hd + clear
					local h = step * 2.2 -- overlap neighbours
					outfitPart(("ShortsLeg%s%02d"):format(tag, n), Vector3.new(h, rx * 2, rf * 2), th.cx, y, th.cf, SHORT_RED, "cyl", UP_CYL)
					-- side piping on the outer side of the leg, following the curve
					local outer = th.cx + side * (rx + 0.01)
					outfitPart(("ShortsPipe%s%02d"):format(tag, n), Vector3.new(h * 0.9, 0.06, 0.1), outer, y, th.cf, SHORT_WHITE, nil)
				end
				y += step
			end
			-- hem rings: white / red / white, cylinders around the leg at the bottom
			local thb = thigh(yShortBot + 0.12, side) or thigh(yShortBot + 0.2, side)
			if thb then
				local rx = thb.hw + 0.35 + 0.02
				local rf = thb.hd + 0.35 + 0.02
				local stripes = { SHORT_WHITE, SHORT_RED, SHORT_WHITE }
				for kk, col in ipairs(stripes) do
					outfitPart(("ShortsHem%s%d"):format(tag, kk), Vector3.new(0.09, rx * 2 + 0.03, rf * 2 + 0.03), thb.cx, yShortBot + (kk - 0.5) * 0.09, thb.cf, col, "cyl", UP_CYL)
				end
			end
		end
		-- gap check: legs stay separate below the crotch if the inner edges don't cross the middle
		log("SHORTS|fitted|top Y %.2f|bottom Y %.2f|crotch Y %.2f|hips %.2f x %.2f", home.Position.Y + yShortTop, home.Position.Y + yShortBot, home.Position.Y + yCrotch, hipW, hipD)
	end
end

if not fitted then
	log("SHORTS|fallback box shorts|%s", scanInfo)
	local yBandH = 0.24 * S
	local shortsW = 3.05 * S
	local shortsD = 2.62 * S
	local legGap = 0.30 * S
	local legTopW = 1.50 * S
	local legBotW = 1.78 * S
	local yCrotch = 2.02 * S
	outfitPart("ShortsHips", Vector3.new(shortsW, yShortTop - yBandH - yCrotch + 0.12 * S, shortsD), 0,
		(yShortTop - yBandH + yCrotch - 0.12 * S) / 2, 0.04 * S, SHORT_RED)
	outfitPart("ShortsSeat", Vector3.new(shortsW * 0.96, 0.7 * S, shortsD * 0.9), 0, yCrotch + 0.05 * S, -shortsD * 0.06, SHORT_RED, "ell")
	outfitPart("ShortsWaistband", Vector3.new(shortsW * 0.98, yBandH, shortsD * 0.97), 0, yShortTop - yBandH / 2, 0.04 * S, SHORT_WHITE)
	outfitPart("ShortsWaistPinstripe", Vector3.new(shortsW * 0.985, 0.035 * S, shortsD * 0.975), 0, yShortTop - yBandH * 0.5, 0.04 * S, SHORT_RED)
	for _, sx in ipairs({ -1, 1 }) do
		local tag = sx < 0 and "L" or "R"
		local slices = 4
		local legTop = yCrotch + 0.1 * S
		local sliceH = (legTop - yShortBot) / slices
		for q = 1, slices do
			local yb = yShortBot + (q - 1) * sliceH
			local t = (q - 0.5) / slices
			local w = legBotW + (legTopW - legBotW) * t
			outfitPart(("ShortsLeg%s%d"):format(tag, q), Vector3.new(w, sliceH + 0.01 * S, shortsD * 0.97), sx * (legGap / 2 + w / 2), yb + sliceH / 2, 0.04 * S, SHORT_RED)
		end
		local stripes = { SHORT_WHITE, SHORT_RED, SHORT_WHITE }
		for k, col in ipairs(stripes) do
			outfitPart(("ShortsHem%s%d"):format(tag, k), Vector3.new(legBotW + 0.03 * S, 0.09 * S, shortsD * 0.97 + 0.03 * S),
				sx * (legGap / 2 + legBotW / 2), yShortBot + (k - 0.5) * 0.09 * S, 0.04 * S, col)
		end
	end
end

for _, p in ipairs(shirtParts) do
	table.insert(bodyParts, { part = p, rel = home:ToObjectSpace(p.CFrame), transparency = 0, anchored = true })
end

local FaceColors = { Skin = Color3.fromRGB(170, 130, 109), Hair = Color3.fromRGB(52, 40, 30), Neck = Color3.fromRGB(158, 118, 98) }
pcall(function()
	-- colours only (the big pixel strings stay in the module; the client decodes them)
	local px = require(script:WaitForChild("KyleFacePixels"))
	FaceColors.Skin, FaceColors.Hair, FaceColors.Neck = px.SkinColor, px.HairColor, px.NeckColor
end)

local HS = C.HeadSize * S
local headRig = Instance.new("Model")
headRig.Name = "HeadRig"
headRig.Parent = root
local shell = ell(headRig, "HeadShell", HS, CFrame.new(), FaceColors.Skin, Mat.SmoothPlastic)
local decal = Instance.new("Decal")
decal.Name = "FaceDecal"
decal.Face = Enum.NormalId.Front
decal.Parent = shell
-- pieces relative to the head centre (x right, y up, z = BACK, as CFrame.new offsets)
local headPieces = {
	{ ell(headRig, "HairCap", Vector3.new(HS.X * 1.04, HS.Y * 0.56, HS.Z * 0.94), CFrame.new(), FaceColors.Hair, Mat.Fabric), CFrame.new(0, HS.Y * 0.24, HS.Z * 0.1) },
	{ ell(headRig, "HairBack", Vector3.new(HS.X * 0.98, HS.Y * 0.62, HS.Z * 0.5), CFrame.new(), FaceColors.Hair, Mat.Fabric), CFrame.new(0, HS.Y * 0.08, HS.Z * 0.3) },
	{ ell(headRig, "EarL", Vector3.new(0.12, 0.3, 0.2) * S, CFrame.new(), FaceColors.Skin), CFrame.new(-HS.X * 0.49, -HS.Y * 0.02, HS.Z * 0.04) },
	{ ell(headRig, "EarR", Vector3.new(0.12, 0.3, 0.2) * S, CFrame.new(), FaceColors.Skin), CFrame.new(HS.X * 0.49, -HS.Y * 0.02, HS.Z * 0.04) },
	{ part(headRig, "Neck", Vector3.new(0.62 * S, 0.8 * S, 0.8 * S), CFrame.new(), FaceColors.Neck, Mat.SmoothPlastic, Enum.PartType.Cylinder), CFrame.new(0, -HS.Y * 0.5, HS.Z * 0.08) * CFrame.Angles(0, 0, math.rad(90)) },
	{ ell(headRig, "Jowls", Vector3.new(HS.X * 0.92, HS.Y * 0.36, HS.Z * 0.8), CFrame.new(), FaceColors.Skin), CFrame.new(0, -HS.Y * 0.3, HS.Z * 0.12) },
}
-- head centre relative to the home frame (feet on the floor, -Z = forward): top of his own head minus half a head
local headRel = CFrame.new(0, (bodyTop - home.Position.Y) - HS.Y * 0.5 + 0.04 * S, -0.05 * S)
local neckPivot = CFrame.new(0, -HS.Y * 0.45, 0.05 * S) -- relative to the head centre

local snore = sound(shell, "Snore", C.Snd.Snore, 0.9, 45, 0.82, true)
local roar = sound(shell, "Roar", C.Snd.Roar, 2.2, 120, 0.9)
local chomp = sound(shell, "Chomp", C.Snd.Chomp, 2.4, 60, 1.05)

local function setHead(bodyCF, droop, roll, shake)
	local hc = bodyCF * headRel
	if droop ~= 0 or roll ~= 0 then
		hc = hc * neckPivot * CFrame.Angles(-droop, 0, roll) * neckPivot:Inverse()
	end
	if shake then
		hc = hc * CFrame.new(shake)
	end
	shell.CFrame = hc
	for _, hp in ipairs(headPieces) do
		hp[1].CFrame = hc * hp[2]
	end
end

-- cookies
local cookieFolder = Instance.new("Folder")
cookieFolder.Name = "Cookies"
cookieFolder.Parent = root
local DOUGH = Color3.fromRGB(196, 146, 84)
local DOUGH_DK = Color3.fromRGB(150, 104, 56)
local CHIP = Color3.fromRGB(58, 34, 22)
local cookies = {}
local grid = {}
local CELL = 3
local function gkey(x, z)
	return math.floor(x / CELL) * 4096 + math.floor(z / CELL)
end
local skippedCookies = {}
local overlap = OverlapParams.new()
overlap.FilterType = Enum.RaycastFilterType.Exclude
overlap.RespectCanCollide = true
do
	local excl = { root }
	if kyleModel then
		table.insert(excl, kyleModel)
	end
	overlap.FilterDescendantsInstances = excl
end
local rng = Random.new(1715)
local D = Layout.Diameter
for i, e in ipairs(Layout.Cookies) do
	local x, z, yaw = e[1], e[2], e[3]
	-- skip a cookie that sits inside furniture we did not know about (logged)
	local hits = workspace:GetPartBoundsInBox(CFrame.new(x, C.FloorY + 0.75, z), Vector3.new(0.9, 0.9, 0.9), overlap)
	local blocker
	for _, h in ipairs(hits) do
		if not Players:GetPlayerFromCharacter(h:FindFirstAncestorOfClass("Model")) and (h.Position.Y + h.Size.Y / 2) > C.FloorY + 0.3 then
			blocker = h
			break
		end
	end
	if blocker then
		table.insert(skippedCookies, string.format("#%d %.1f,%.1f in %s", i, x, z, blocker:GetFullName()))
	else
		local m = Instance.new("Model")
		m.Name = string.format("Cookie_%02d", i)
		local base = CFrame.new(x, C.FloorY + 0.09, z) * CFrame.Angles(0, math.rad(yaw), 0)
		local body = part(m, "Dough", Vector3.new(0.18, D, D), base * CFrame.Angles(0, 0, math.rad(90)), DOUGH, Mat.Sand, Enum.PartType.Cylinder)
		body.CastShadow = false
		local rim = part(m, "Rim", Vector3.new(0.12, D + 0.06, D + 0.06), base * CFrame.new(0, -0.03, 0) * CFrame.Angles(0, 0, math.rad(90)), DOUGH_DK, Mat.Sand, Enum.PartType.Cylinder)
		rim.CastShadow = false
		local chips = {}
		for k = 1, 4 do
			local a = rng:NextNumber(0, math.pi * 2)
			local r = rng:NextNumber(0.08, D * 0.34)
			local c = part(m, "Chip", Vector3.new(0.17, 0.08, 0.15), base * CFrame.new(math.cos(a) * r, 0.11, math.sin(a) * r) * CFrame.Angles(0, a, rng:NextNumber(-0.3, 0.3)), CHIP, Mat.SmoothPlastic)
			c.CastShadow = false
			table.insert(chips, { c, c.CFrame })
		end
		m.Parent = cookieFolder
		local ck = { i = i, x = x, z = z, model = m, body = body, rim = rim, bodyCF = body.CFrame, chips = chips, squished = false, tag = e[4] }
		table.insert(cookies, ck)
		local key = gkey(x, z)
		grid[key] = grid[key] or {}
		table.insert(grid[key], ck)
	end
end

local function squish(ck)
	if ck.squished then
		return
	end
	ck.squished = true
	ck.body.Size = Vector3.new(0.05, D * 1.15, D * 1.15)
	ck.body.CFrame = ck.bodyCF * CFrame.new(-0.06, 0, 0)
	ck.body.Color = DOUGH_DK
	ck.rim.Transparency = 1
	for _, c in ipairs(ck.chips) do
		c[1].CFrame = c[2] * CFrame.new(0, -0.07, 0)
	end
	local s = sound(ck.body, "Crunch", C.Snd.Crunch, 1.4, 40, 1.15)
	s:Play()
	Debris:AddItem(s, 3)
end
local function resetCookies()
	local n = 0
	for _, ck in ipairs(cookies) do
		if ck.squished then
			ck.squished = false
			ck.body.Size = Vector3.new(0.18, D, D)
			ck.body.CFrame = ck.bodyCF
			ck.body.Color = DOUGH
			ck.rim.Transparency = 0
			for _, c in ipairs(ck.chips) do
				c[1].CFrame = c[2]
			end
			n += 1
		end
	end
	return n
end

-- remote for the client eat scare
local eatRemote = ReplicatedStorage:FindFirstChild("RacTrainerEat")
if not eatRemote then
	eatRemote = Instance.new("RemoteEvent")
	eatRemote.Name = "RacTrainerEat"
	eatRemote.Parent = ReplicatedStorage
end

---------------------------------------------------------------- 3. the glass front (RacDetails' part; only hidden / shown at runtime)
local glass
do
	local t0 = os.clock()
	while os.clock() - t0 < 30 and not glass do
		for _, d in ipairs(workspace:GetDescendants()) do
			if d:IsA("BasePart") and d.Name == C.FrontGlass then
				glass = d
				break
			end
		end
		if not glass then
			task.wait(1)
		end
	end
end
local glassOrig
if glass then
	glassOrig = { Transparency = glass.Transparency, CanCollide = glass.CanCollide, CanQuery = glass.CanQuery, CanTouch = glass.CanTouch }
	log("GLASS|%s|centre %s|size %.2f,%.2f,%.2f|material %s|transparency %.2f|collide %s",
		glass:GetFullName(), v3(glass.Position), glass.Size.X, glass.Size.Y, glass.Size.Z, glass.Material.Name, glass.Transparency, tostring(glass.CanCollide))
else
	log("WARN|no %s found; Kyle will just run out of the box", C.FrontGlass)
end
local glassSound = glass and sound(glass, "RacTrainerShatter", C.Snd.Glass, 2.5, 90, 1) or nil
local function burstGlass()
	if not glass then
		return
	end
	glass.Transparency = 1
	glass.CanCollide = false
	glass.CanQuery = false
	glass.CanTouch = false
	if glassSound then
		glassSound:Play()
	end
	local cf, sz = glass.CFrame, glass.Size
	for k = 1, 22 do
		local s = Instance.new("WedgePart")
		s.Name = "GlassShard"
		s.Size = Vector3.new(0.05, rng:NextNumber(0.3, 1.1), rng:NextNumber(0.3, 1.0))
		s.Material = Mat.Glass
		s.Color = glass.Color
		s.Transparency = 0.45
		s.CanTouch = false
		s.CanQuery = false
		s.CastShadow = false
		local off = Vector3.new(0, rng:NextNumber(-sz.Y * 0.45, sz.Y * 0.45), rng:NextNumber(-sz.Z * 0.45, sz.Z * 0.45))
		s.CFrame = cf * CFrame.new(off) * CFrame.Angles(rng:NextNumber(0, 6.28), rng:NextNumber(0, 6.28), 0)
		s.Parent = root
		s.AssemblyLinearVelocity = Vector3.new(rng:NextNumber(8, 22), rng:NextNumber(0, 10), rng:NextNumber(-8, 8))
		s.AssemblyAngularVelocity = Vector3.new(rng:NextNumber(-10, 10), rng:NextNumber(-10, 10), rng:NextNumber(-10, 10))
		Debris:AddItem(s, 2.6)
	end
end
local function restoreGlass()
	if not glass or not glassOrig then
		return
	end
	for k, v in pairs(glassOrig) do
		glass[k] = v
	end
end

---------------------------------------------------------------- 4. state + motion
local state = "Sleep"
local queue = {} -- players to eat, in order
local queued = {}
local lastSleepAt = 0
local chaser -- Model with clones of his body parts while he is out
local chaserParts = {}
local rootCF = home -- where he is now (feet on the floor)
local droop = math.rad(17)

local function setState(s)
	state = s
	root:SetAttribute("State", s)
end
local function setBodyVisible(on)
	for _, bp in ipairs(bodyParts) do
		if bp.part.Parent then
			bp.part.Transparency = on and bp.transparency or 1
		end
	end
end
local function makeChaser()
	if chaser then
		chaser:Destroy()
	end
	chaser = Instance.new("Model")
	chaser.Name = "TrainerChaser"
	chaserParts = {}
	for _, bp in ipairs(bodyParts) do
		local okC, c = pcall(function()
			return bp.part:Clone()
		end)
		if okC and c then
			for _, d in ipairs(c:GetDescendants()) do
				if d:IsA("LuaSourceContainer") or d:IsA("AnimationController") or d:IsA("Humanoid") or d:IsA("ProximityPrompt") then
					d:Destroy()
				elseif string.find(string.lower(d.Name), "kyle", 1, true) then
					d.Name = (string.gsub(d.Name, "[Kk][Yy][Ll][Ee]", "Trainer")) -- keep RacDetails' *kyle* finder off the copy
				end
			end
			c.Name = "TrainerBody"
			c.Anchored = true
			c.CanCollide = false
			c.CanQuery = false
			c.CanTouch = false
			c.Transparency = bp.transparency
			if kyleModel and bp.part:IsDescendantOf(kyleModel) then
				makeSkin(c) -- kyle2: the running copy is plain skin too
			end
			c.Parent = chaser
			table.insert(chaserParts, { part = c, rel = bp.rel })
		end
	end
	chaser.Parent = root
end
local function dropChaser()
	if chaser then
		chaser:Destroy()
		chaser = nil
	end
	chaserParts = {}
end
local function poseChaser(cf)
	for _, cp in ipairs(chaserParts) do
		cp.part.CFrame = cf * cp.rel
	end
end

-- sleeping: slumped forward a few degrees around the feet, slow breathing; real model (or fallback body) is moved
local sleepT = 0
local lastSet = {}
local function poseSleeping(dt)
	sleepT += dt
	local breath = math.sin(sleepT * 2 * math.pi / 4.3)
	local tilt = math.rad(4.5 + 0.7 * breath)
	local cf = home * CFrame.Angles(-tilt, 0, math.rad(1.5))
	for idx, bp in ipairs(bodyParts) do
		local p = bp.part
		if p.Parent and bp.anchored then
			local want = cf * bp.rel * CFrame.new(0, 0.012 * breath, 0)
			-- if something else moved him (RacDetails re-pivot, Studio edit), adopt the new spot as home
			if lastSet[idx] and (p.Position - lastSet[idx].Position).Magnitude > 0.6 then
				log("BODY|moved by something else (now %s); re-homing", v3(p.Position))
				home = home + (p.Position - lastSet[idx].Position)
				lastSet = {}
				return
			end
			p.CFrame = want
			lastSet[idx] = want
		end
	end
	setHead(cf, droop + math.rad(2) * breath, math.rad(7), Vector3.new(0, 0.02 * breath, 0))
end

local function hrpOf(plr)
	local ch = plr.Character
	local hum = ch and ch:FindFirstChildOfClass("Humanoid")
	local hrp = ch and ch:FindFirstChild("HumanoidRootPart")
	if hum and hrp and hum.Health > 0 then
		return hrp, hum, ch
	end
	return nil
end

local function enqueue(plr, why)
	if not gameStarted() then
		return -- start1: game not started yet
	end
	if queued[plr] then
		return
	end
	queued[plr] = true
	table.insert(queue, plr)
	log("WAKE|%s|%s|state %s|queue %d", plr.Name, why, state, #queue)
end

-- run a chaser from rootCF toward a point at speed; returns when within 'stopAt' or time runs out
local function stepToward(target, speed, dt, t)
	local pos = rootCF.Position
	local to = Vector3.new(target.X, C.FloorY, target.Z)
	local d = to - pos
	local dist = d.Magnitude
	local dir = flat(d)
	local stepLen = math.min(dist, speed * dt)
	local np = pos + dir * stepLen
	rootCF = CFrame.lookAt(np, np + dir)
	return dist - stepLen
end
local function runPose(t, speed)
	local gait = t * (speed > 15 and 9.5 or 5.5)
	local bob = math.abs(math.sin(gait)) * (speed > 15 and 0.35 or 0.12)
	local lean = math.rad(speed > 15 and 14 or 4)
	local roll = math.sin(gait) * math.rad(speed > 15 and 5 or 3)
	local cf = rootCF * CFrame.new(0, bob, 0) * CFrame.Angles(-lean, 0, roll)
	poseChaser(cf)
	return cf
end
local function exitPoint(z)
	return Vector3.new(C.ExitX, C.FloorY, math.clamp(z, C.Box[3] + 1.6, C.Box[4] - 1.6))
end

local function chase(plr)
	local hrp, hum = hrpOf(plr)
	if not hrp then
		return false, "gone"
	end
	setState("Chase")
	local t, t0 = 0, os.clock()
	local outOfBox = not inBox(rootCF.Position, -0.2)
	while true do
		local dt = RunService.Heartbeat:Wait()
		t += dt
		hrp, hum = hrpOf(plr)
		if not hrp then
			return false, "died or left"
		end
		if os.clock() - t0 > C.ChaseTimeout then
			return false, "timeout"
		end
		local goal = hrp.Position
		if not outOfBox then
			local ex = exitPoint(goal.Z)
			if stepToward(ex, C.ChaseSpeed * 0.7, dt, t) < 0.4 then
				outOfBox = true
			end
		else
			stepToward(goal, C.ChaseSpeed, dt, t)
		end
		local cf = runPose(t, C.ChaseSpeed)
		setHead(cf, 0, 0, Vector3.new(math.sin(t * 40) * 0.03, 0, 0))
		local fl = Vector3.new(goal.X - rootCF.Position.X, 0, goal.Z - rootCF.Position.Z).Magnitude
		if outOfBox and fl < C.CatchDist then
			return true
		end
	end
end

local function eat(plr)
	local hrp, hum, ch = hrpOf(plr)
	if not hrp then
		return
	end
	setState("Eat")
	-- freeze the victim
	pcall(function()
		hum.WalkSpeed = 0
		hum.JumpHeight = 0
		hum.JumpPower = 0
		hrp.Anchored = true
	end)
	local face = flat(hrp.Position - rootCF.Position)
	local stand = Vector3.new(hrp.Position.X, C.FloorY, hrp.Position.Z) - face * 1.7
	rootCF = CFrame.lookAt(stand, stand + face)
	pcall(function()
		eatRemote:FireClient(plr, shell)
	end)
	RacScreenShake.Shake(plr, "Kyle", 1.2, 0.55)
	roar:Play()
	log("EAT|%s|at %s|Kyle at %s", plr.Name, v3(hrp.Position), v3(rootCF.Position))
	local t = 0
	local hidden = false
	local chomped = false
	while t < C.EatTime do
		local dt = RunService.Heartbeat:Wait()
		t += dt
		local k = math.clamp(t / 0.35, 0, 1)
		local lunge = math.sin(k * math.pi * 0.5)
		local cf = rootCF * CFrame.new(0, -0.25 * lunge, -0.6 * lunge) * CFrame.Angles(-math.rad(24) * lunge, 0, math.sin(t * 30) * math.rad(2))
		poseChaser(cf)
		setHead(cf, -math.rad(10) * lunge, 0, Vector3.new(math.sin(t * 55) * 0.05, math.sin(t * 47) * 0.04, 0))
		if not chomped and t > 0.3 then
			chomped = true
			chomp:Play()
		end
		if not hidden and t > 0.55 then
			hidden = true
			pcall(function()
				for _, d in ipairs(ch:GetDescendants()) do
					if d:IsA("BasePart") or d:IsA("Decal") then
						d.Transparency = 1
					end
				end
			end)
		end
	end
	pcall(function()
		hrp.Anchored = false
		hum.Health = 0
	end)
	log("EATEN|%s|Health 0 -> normal respawn", plr.Name)
end

local function anyoneInBox(why)
	for _, p in ipairs(Players:GetPlayers()) do
		local h = hrpOf(p)
		if h and inBox(h.Position, -0.3) and h.Position.Y < C.FloorY + 6 then
			enqueue(p, why)
		end
	end
end

local function wake()
	setState("Wake")
	root:SetAttribute("FaceAwake", true)
	snore:Stop()
	-- the real body is swapped for the chaser copy in the same pose; the real model is only hidden
	makeChaser()
	poseChaser(home * CFrame.Angles(-math.rad(4.5), 0, math.rad(1.5)))
	setBodyVisible(false)
	rootCF = home
	roar:Play()
	local t = 0
	local burst = false
	while t < C.WakeTime do
		local dt = RunService.Heartbeat:Wait()
		t += dt
		local k = math.clamp(t / 0.4, 0, 1)
		local cf = home * CFrame.Angles(-math.rad(4.5) * (1 - k), 0, math.rad(1.5) * (1 - k)) * CFrame.new(0, math.abs(math.sin(t * 25)) * 0.05, 0)
		poseChaser(cf)
		setHead(cf, droop * (1 - k), math.rad(7) * (1 - k), Vector3.new(math.sin(t * 50) * 0.04 * k, 0, 0))
		if not burst and t > 0.55 then
			burst = true
			burstGlass()
		end
	end
	if not burst then
		burstGlass()
	end
end

-- walk back into the box; returns false if somebody stepped on a cookie on the way (go again)
local function walkHome()
	setState("Return")
	local t2 = 0
	local leg = inBox(rootCF.Position, -0.2) and 2 or 1
	while true do
		local dt = RunService.Heartbeat:Wait()
		t2 += dt
		if #queue > 0 then
			return false
		end
		local target = leg == 1 and exitPoint(rootCF.Position.Z) or home.Position
		local left = stepToward(target, C.ReturnSpeed, dt, t2)
		local cf = runPose(t2, C.ReturnSpeed)
		setHead(cf, math.rad(6), 0, nil)
		if left < 0.15 then
			if leg == 1 then
				leg = 2
			else
				break
			end
		end
		if t2 > 30 then
			log("WARN|return walk took over 30 s; snapping home")
			break
		end
	end
	-- turn round to face out of the box and sink back into the slump
	local from = rootCF
	local t3 = 0
	while t3 < 0.6 do
		local dt = RunService.Heartbeat:Wait()
		t3 += dt
		local k = math.clamp(t3 / 0.6, 0, 1)
		local cf = from:Lerp(home, k)
		poseChaser(cf)
		setHead(cf, math.rad(6) + (droop - math.rad(6)) * k, math.rad(7) * k, nil)
	end
	rootCF = home
	-- never trap anyone in the glass: wait (up to 6 s) while a player stands in the glass line
	local waitT = 0
	while glass and waitT < 6 do
		local blocked = false
		for _, h in ipairs(workspace:GetPartBoundsInBox(glass.CFrame, glass.Size + Vector3.new(1.2, 0, 0))) do
			local m = h:FindFirstAncestorOfClass("Model")
			if m and Players:GetPlayerFromCharacter(m) then
				blocked = true
				break
			end
		end
		if not blocked then
			break
		end
		task.wait(0.25)
		waitT += 0.25
	end
	anyoneInBox("inside the glass box when he got back")
	return #queue == 0
end

local function sequence()
	wake()
	while true do
		while #queue > 0 do
			local plr = table.remove(queue, 1)
			local caught, why = chase(plr)
			if caught then
				eat(plr)
			else
				log("CHASE|%s|missed (%s)", plr.Name, tostring(why))
			end
			queued[plr] = nil
			anyoneInBox("walked into the open glass box")
		end
		if walkHome() then
			break
		end
	end
	restoreGlass()
	setBodyVisible(true)
	for _, p in ipairs(skinWatch) do
		if p.Parent and not isSkin(p) then
			makeSkin(p)
			log("SKIN|re-applied on reset|%s", p:GetFullName())
		end
	end
	dropChaser()
	local n = resetCookies()
	root:SetAttribute("FaceAwake", false)
	snore:Play()
	lastSleepAt = os.clock()
	sleepT = 0
	setState("Sleep")
	log("RESET|asleep again in the box at %s|glass restored|%d cookie(s) reset", v3(home.Position), n)
end

local function trigger(plr, ck)
	if not gameStarted() then
		return -- start1: game not started yet
	end
	if state == "Sleep" and os.clock() - lastSleepAt < C.ResetGrace then
		return -- he only just lay back down; the cookies were just reset under whoever is standing there
	end
	squish(ck)
	enqueue(plr, string.format("stepped on cookie #%d (%s) at %.1f,%.1f", ck.i, ck.tag or "", ck.x, ck.z))
	if state == "Sleep" then
		setState("Wake")
		task.spawn(function()
			local ok, err = pcall(sequence)
			if not ok then
				log("ERROR|sequence|%s", tostring(err))
				-- recover: everything back to sleeping
				pcall(restoreGlass)
				pcall(setBodyVisible, true)
				pcall(dropChaser)
				pcall(resetCookies)
				table.clear(queue)
				table.clear(queued)
				root:SetAttribute("FaceAwake", false)
				snore:Play()
				lastSleepAt = os.clock()
				setState("Sleep")
			end
		end)
	end
end

---------------------------------------------------------------- 5. cookie check + no-jump zone (server, every Heartbeat)
-- kyle2: if anything puts the old body texture or colour back, make it skin again (logged)
task.spawn(function()
	while true do
		task.wait(1)
		for _, p in ipairs(skinWatch) do
			if p.Parent and not isSkin(p) then
				log("SKIN|changed back (%s)|making it skin again", describeLook(p))
				makeSkin(p)
			end
		end
	end
end)

local noJump = {} -- [humanoid] = { jh, jp }
local function setNoJump(hum, on)
	if on and not noJump[hum] then
		noJump[hum] = { hum.JumpHeight, hum.JumpPower }
		hum.JumpHeight = 0
		hum.JumpPower = 0
	elseif not on and noJump[hum] then
		-- nojump1: jumping is disabled for the whole game (RacNoJump), so leaving the room
		-- no longer restores JumpHeight/JumpPower.
		noJump[hum] = nil
	end
end
local sleepAccum = 0
local checkAccum = 0
local SLEEP_STEP = 1 / 15 -- 15 Hz when a player is within 60 studs; 0 Hz when nobody is near
local CHECK_STEP = 1 / 30 -- 30 Hz (0.8 studs at 24 studs/s sprint < 1.25 HitRadius)
local SLEEP_NEAR_SQ = 60 * 60
local HIT_RADIUS_SQ = Layout.HitRadius * Layout.HitRadius
RunService.Heartbeat:Connect(function(dt)
	sleepAccum += dt
	checkAccum += dt
	if checkAccum < CHECK_STEP then
		return
	end
	checkAccum = 0
	for hum in pairs(noJump) do
		if not hum.Parent or hum.Health <= 0 then
			noJump[hum] = nil
		end
	end
	local homePos = home.Position
	local anyNearSleep = false
	for _, plr in ipairs(Players:GetPlayers()) do
		local hrp, hum = hrpOf(plr)
		if hrp then
			local p = hrp.Position
			if not anyNearSleep then
				local sx, sy, sz = p.X - homePos.X, p.Y - homePos.Y, p.Z - homePos.Z
				if sx * sx + sy * sy + sz * sz <= SLEEP_NEAR_SQ then
					anyNearSleep = true
				end
			end
			local inside = inRoom(p, 0.3) and not (p.X > -7.25 and p.Z > -12.45) -- not the hallway corner
			setNoJump(hum, inside)
			if inside and not queued[plr] then
				local hip = hum.RigType == Enum.HumanoidRigType.R15 and hum.HipHeight or 2
				local footY = p.Y - hrp.Size.Y / 2 - hip
				if footY < C.FloorY + 1.0 then
					local cx, cz = math.floor(p.X / CELL), math.floor(p.Z / CELL)
					local hitCk
					for gx = cx - 1, cx + 1 do
						local gxOff = gx * 4096
						for gz = cz - 1, cz + 1 do
							local list = grid[gxOff + gz]
							if list then
								for _, ck in ipairs(list) do
									local dx, dz = p.X - ck.x, p.Z - ck.z
									if dx * dx + dz * dz < HIT_RADIUS_SQ then
										hitCk = ck
										break
									end
								end
							end
							if hitCk then
								break
							end
						end
						if hitCk then
							break
						end
					end
					if hitCk then
						trigger(plr, hitCk)
					end
				end
			end
		end
	end
	if state == "Sleep" and anyNearSleep and sleepAccum >= SLEEP_STEP then
		local sdt = sleepAccum
		sleepAccum = 0
		local ok, err = pcall(poseSleeping, sdt)
		if not ok then
			if not root:GetAttribute("SleepPoseError") then
				root:SetAttribute("SleepPoseError", tostring(err))
				log("WARN|sleep pose|%s", tostring(err))
			end
		end
	elseif not anyNearSleep then
		sleepAccum = 0
	end
end)
Players.PlayerRemoving:Connect(function(plr)
	queued[plr] = nil
	for i = #queue, 1, -1 do
		if queue[i] == plr then
			table.remove(queue, i)
		end
	end
end)

---------------------------------------------------------------- 6. place, audit, log
root:SetAttribute("Built", true)
setState("Sleep")
setHead(home, droop, math.rad(7), nil)
root.Parent = workspace
snore:Play()

local cab
for _, d in ipairs(workspace:GetDescendants()) do
	if d.Name == "AT_HeatPackCabinet" and (d:IsA("Model") or d:IsA("BasePart")) then
		cab = d
		break
	end
end
if cab then
	local cp = cab:IsA("Model") and cab:GetPivot().Position or cab.Position
	log("PLACE|HeatPackGoal|worker 2's %s at %s|safe pad in front X %.1f..%.1f Z %.1f..%.1f (no cookies)", cab:GetFullName(), v3(cp),
		Layout.SafeGoal[1], Layout.SafeGoal[2], Layout.SafeGoal[3], Layout.SafeGoal[4])
else
	log("WARN|AT_HeatPackCabinet not found (RacDetails may not have placed it yet); the route still ends at %.1f,%.1f", Layout.Route[#Layout.Route][1], Layout.Route[#Layout.Route][2])
end
log("PLACE|Kyle|home feet %s facing %s|head centre %s|head %.2fx%.2fx%.2f (scale %.2f)|body height %.2f",
	v3(home.Position), v3(home.LookVector), v3(shell.Position), HS.X, HS.Y, HS.Z, S, bodyHeight)
do
	local list = {}
	for _, p in ipairs(shirtParts) do
		table.insert(list, string.format("%s %.2f,%.2f,%.2f (%.2fx%.2fx%.2f)", p.Name, p.Position.X, p.Position.Y, p.Position.Z, p.Size.X, p.Size.Y, p.Size.Z))
	end
	log("OUTFIT|kyle4|mesh centre offset side %.2f fwd %.2f|tee top Y %.2f|hem Y %.2f|belly button Y %.2f (%.2f below the hem)|%d parts|shorts top Y %.2f bottom Y %.2f|%s",
		cx, cf0, home.Position.Y + yTop, home.Position.Y + yHem, home.Position.Y + yNavel, yHem - yNavel, #shirtParts, home.Position.Y + yShortTop, home.Position.Y + yShortBot, table.concat(list, "; "))
end
log("PLACE|Cookies|%d placed of %d|skipped (inside something solid) %d%s|hit radius %.2f|safe pad at the entrance X %.1f..%.1f Z %.1f..%.1f",
	#cookies, #Layout.Cookies, #skippedCookies, #skippedCookies > 0 and ("|" .. table.concat(skippedCookies, "; ")) or "",
	Layout.HitRadius, Layout.SafeStart[1], Layout.SafeStart[2], Layout.SafeStart[3], Layout.SafeStart[4])
-- the intended route must be free of furniture we did not plan for
local blockedPts = {}
for i, w in ipairs(Layout.Route) do
	local hits = workspace:GetPartBoundsInBox(CFrame.new(w[1], C.FloorY + 2.6, w[2]), Vector3.new(1.4, 3.6, 1.4), overlap)
	for _, h in ipairs(hits) do
		if h.CanCollide and not Players:GetPlayerFromCharacter(h:FindFirstAncestorOfClass("Model")) then
			table.insert(blockedPts, string.format("wp%d %.1f,%.1f by %s", i, w[1], w[2], h:GetFullName()))
			break
		end
	end
end
log("ROUTE|%d waypoints|%s", #Layout.Route, #blockedPts == 0 and "all clear of solid parts" or ("BLOCKED: " .. table.concat(blockedPts, "; ")))
local lights, neon, guis, doorNames = 0, 0, 0, 0
for _, d in ipairs(root:GetDescendants()) do
	if d:IsA("Light") then
		lights += 1
	end
	if d:IsA("BasePart") and d.Material == Mat.Neon then
		neon += 1
	end
	if d:IsA("SurfaceGui") or d:IsA("BillboardGui") then
		guis += 1
	end
	if string.find(string.lower(d.Name), "door", 1, true) then
		doorNames += 1
	end
end
log("AUDIT|lights %d|neon %d|world guis %d|door names %d|sounds snore %s roar %s chomp %s glass %s crunch %s",
	lights, neon, guis, doorNames, C.Snd.Snore, C.Snd.Roar, C.Snd.Chomp, C.Snd.Glass, C.Snd.Crunch)
log("DONE|ok|asleep|%d cookies", #cookies)
