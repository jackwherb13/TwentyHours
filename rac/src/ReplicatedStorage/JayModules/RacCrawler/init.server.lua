-- RacCrawler (Script, RunContext = Server via init.meta.json) -- Grok Bot, Dec 21 2026 (crawler1)
-- Gaunt basement monster that replaces RAC builder's bare mannequin Workspace.RacBasement.Props.Mannequin_Cage
-- (feet -12.9, -16, 35.4, standing inside storage Cage2: X -14.4..-11.4, Z 33.0..37.8, gate face X -11.4 toward the
-- walkway). RacBasement is RAC builder's file, so the mannequin is NOT edited or destroyed: this script finds it at
-- runtime and hides it (Transparency 1, CanCollide/CanQuery/CanTouch false, re-applied if anything shows it again).
-- Look: original invented gaunt face, thin build, short messy brown hair, dirty white ribbed tank top, frayed
-- light-blue denim shorts, grimy pale skin (204,160,126). 40 parts, 10 Motor6D joints animated by RacCrawlerClient.
-- States: IDLE -> BURSTING -> CHASING (~15 s) -> RETREATING -> COOLDOWN (~50 s) -> IDLE. Gated on RacGameStarted.
-- Once per round: each player (by UserId) is jumpscared/caught at most once; afterwards they never trigger or get
-- chased. Reset when RacGameStarted goes false -> true or RacEndingActive goes true -> false; kept if the player leaves.
-- Hard rules: no Lights, no Neon, no BillboardGui, no "door" in names, never deletes map parts, never reuses the
-- catch scream, stays in the basement and off the stairs. Log prefix: [RacCrawler].
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local PathfindingService = game:GetService("PathfindingService")
local ProximityPromptService = game:GetService("ProximityPromptService")
local RunService = game:GetService("RunService")
local RacScreenShake = require(ReplicatedStorage:WaitForChild("JayModules"):WaitForChild("RacScreenShake"))

if not RunService:IsServer() then
	return
end
if workspace:GetAttribute("RacCrawlerStarted") then
	return
end
workspace:SetAttribute("RacCrawlerStarted", true)

local function log(fmt, ...)
	local ok, msg = pcall(string.format, fmt, ...)
	print("[RacCrawler] " .. (ok and msg or tostring(fmt)))
end

---------------------------------------------------------------- Config
local CONFIG = {
	CageName = "Cage2",
	FloorY = -16,
	-- Strict basement horizontal bounds (from RacBasement room layout)
	MinX = -45.5,
	MaxX = -1.2,
	MinZ = -2.0,
	MaxZ = 44.5,
	MinY = -17.5,
	MaxY = -8.5, -- above this is the stair shaft / floor 1
	-- Stair exclusion zone (FootOfStairs enters W at X < -27.0, Z 40.1..46.3)
	StairExcludeX = -27.2,
	StairExcludeZ = 38.5,

	-- Trigger & state timings
	LingerDist = 9.5,
	LingerTriggerSec = 4.0,
	LingerDecayRate = 0.65,
	PickupTriggerDist = 22.0,
	BurstDuration = 0.75,
	ChaseDuration = 15.0,
	ChaseSpeed = 20.5,
	RetreatSpeed = 16.0,
	RetreatDuration = 4.5,
	CooldownDuration = 50.0,

	-- Catch & non-lethal impairment
	CatchDist = 4.2,
	KnockdownSec = 1.2,
	SlowTotalSec = 4.0,
	SlowFactor = 0.48,
	SlowMinSpeed = 6.0,
	PlayerCatchCooldown = 10.0,

	-- Pathfinding
	PathRecomputeSec = 0.45,
	WaypointReachDist = 2.4,
}

-- Verified repo sound IDs (never reuse the catch scream)
local SOUNDS = {
	BarRattle = "rbxassetid://9114018695", -- Curtains Hardware Rattle 5 (curtain hardware rattle, slowed = cage bars)
	MetalBurst = "rbxassetid://9116892160", -- MetalBoom (IntroConfig)
	DebrisCrash = "rbxassetid://9114590265", -- Glass Break 2 crash/debris (repo)
	MonsterGrowl = "rbxassetid://9113980319", -- Creature Mix Monster Roar Growl 1 (repo)
	ScuttleSteps = "rbxassetid://9117991858", -- Footsteps (RacBasement / RacBasementScares)
}

---------------------------------------------------------------- RemoteEvent for client jumpscare
local REMOTE_NAME = "RacCrawlerJumpscare"
local jumpscareRemote = ReplicatedStorage:FindFirstChild(REMOTE_NAME)
if not jumpscareRemote then
	jumpscareRemote = Instance.new("RemoteEvent")
	jumpscareRemote.Name = REMOTE_NAME
	jumpscareRemote.Parent = ReplicatedStorage
end

---------------------------------------------------------------- Wait for RacBasement.Props.Cage2
local cage, basement
do
	local t0 = os.clock()
	while os.clock() - t0 < 120 do
		basement = workspace:FindFirstChild("RacBasement")
		local props = basement and basement:FindFirstChild("Props")
		local c = props and props:FindFirstChild(CONFIG.CageName)
		if c and c:FindFirstChild("Padlock") then
			cage = c
			break
		end
		task.wait(0.5)
	end
end
if not cage then
	log("FAILED cage Workspace.RacBasement.Props.%s not found after 120s", CONFIG.CageName)
	return
end
task.wait(0.25)

-- Measure Cage3 posts and gate bars
local posts, gateBars = {}, {}
local minX, maxX, minZ, maxZ = math.huge, -math.huge, math.huge, -math.huge
local floorY = math.huge
for _, d in ipairs(cage:GetChildren()) do
	if d:IsA("BasePart") and d.Name == "Post" then
		table.insert(posts, d)
		minX = math.min(minX, d.Position.X)
		maxX = math.max(maxX, d.Position.X)
		minZ = math.min(minZ, d.Position.Z)
		maxZ = math.max(maxZ, d.Position.Z)
		floorY = math.min(floorY, d.Position.Y - d.Size.Y * 0.5)
	end
end
if #posts < 4 then
	-- Fallback to known Cage3 geometry
	minX, maxX, minZ, maxZ, floorY = -14.4, -11.4, 33.0, 37.8, CONFIG.FloorY
end
CONFIG.FloorY = floorY

local padlock = cage:FindFirstChild("Padlock")
local gateIsMinX = true
if padlock and padlock:IsA("BasePart") then
	gateIsMinX = math.abs(padlock.Position.X - minX) <= math.abs(padlock.Position.X - maxX)
end
local gateX = gateIsMinX and minX or maxX
local gateOutDir = Vector3.new(gateIsMinX and -1 or 1, 0, 0)

-- Record original gate bars + padlock state (never delete map parts!)
local savedGateParts = {}
for _, d in ipairs(cage:GetChildren()) do
	if d:IsA("BasePart") then
		local isGateBar = (d.Name == "Bar" and math.abs(d.Position.X - gateX) < 0.08)
		if isGateBar or d == padlock then
			table.insert(savedGateParts, {
				part = d,
				transparency = d.Transparency,
				canCollide = d.CanCollide,
				cframe = d.CFrame,
			})
			if isGateBar then
				table.insert(gateBars, d)
			end
		end
	end
end

local cageCenterZ = (minZ + maxZ) * 0.5
local ROOT_LIFT = 0.47 -- polish1: visible feet bottoms were at floorY-0.47; raise the root so the feet rest on the floor
local cageHomePos = Vector3.new(gateX - gateOutDir.X * 0.95, floorY + 2.55 + ROOT_LIFT, math.min(maxZ - 1.35, cageCenterZ + 0.55))
local cageGatePos = Vector3.new(gateX, floorY + 2.5, cageCenterZ)
local cageExitPos = Vector3.new(gateX + gateOutDir.X * 2.1, floorY + 2.55 + ROOT_LIFT, cageCenterZ)

-- Dark retreat corners inside the basement (all well clear of stairs)
local RETREAT_SPOTS = {
	Vector3.new(-24.0, floorY + 2.55 + ROOT_LIFT, 29.0), -- BoilerRoom dark SW corner
	Vector3.new(-13.5, floorY + 2.55 + ROOT_LIFT, 16.0), -- SleepingRoom shadow
	Vector3.new(-18.0, floorY + 2.55 + ROOT_LIFT, 3.8),  -- GymJunkRoom W side
	Vector3.new(-30.0, floorY + 2.55 + ROOT_LIFT, 4.0),  -- DeadEnd1 dark corridor
}

---------------------------------------------------------------- Hide the bare mannequin this monster replaces (never destroyed)
local STICK_NAME = "Mannequin_Cage"
local hiddenParts = {} -- [BasePart] = true
local function hideStickFigure(fig)
	local n = 0
	local function hide(d)
		if d:IsA("BasePart") then
			if d.Transparency < 1 or d.CanCollide or d.CanQuery or d.CanTouch then n += 1 end
			d.Transparency = 1
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
			if not hiddenParts[d] then
				hiddenParts[d] = true
				d:GetPropertyChangedSignal("Transparency"):Connect(function()
					if d.Transparency < 1 then d.Transparency = 1 end
				end)
			end
		elseif d:IsA("Humanoid") then
			d.PlatformStand = true
		elseif d:IsA("Decal") or d:IsA("Texture") then
			d.Transparency = 1
		end
	end
	hide(fig)
	for _, d in ipairs(fig:GetDescendants()) do hide(d) end
	return n
end
task.spawn(function()
	local props = basement and basement:FindFirstChild("Props")
	local fig = props and props:WaitForChild(STICK_NAME, 60)
	if not fig then
		log("STICKFIGURE %s not found under RacBasement.Props (nothing hidden)", STICK_NAME)
		return
	end
	local n = hideStickFigure(fig)
	fig.DescendantAdded:Connect(function() hideStickFigure(fig) end)
	log("STICKFIGURE hidden Workspace.RacBasement.Props.%s (%d parts set invisible, not destroyed)", STICK_NAME, n)
end)

---------------------------------------------------------------- Build low-part-count articulated crawler rig
-- Palette: skin base (204,160,126) with grimy pale shading, messy brown hair,
-- dirty white ribbed tank top, frayed light-blue denim shorts.
local PAL = {
	Skin = Color3.fromRGB(204, 160, 126),
	SkinGrime = Color3.fromRGB(178, 138, 108),
	SkinShadow = Color3.fromRGB(142, 108, 86),
	Socket = Color3.fromRGB(48, 36, 32),
	EyePale = Color3.fromRGB(196, 192, 182),
	Pupil = Color3.fromRGB(18, 14, 14),
	MouthDark = Color3.fromRGB(36, 20, 20),
	HairMain = Color3.fromRGB(64, 46, 34),
	HairDark = Color3.fromRGB(48, 34, 25),
	TankWhite = Color3.fromRGB(188, 184, 174),
	TankGrime = Color3.fromRGB(134, 128, 114),
	ShortsBlue = Color3.fromRGB(122, 146, 172),
	ShortsFray = Color3.fromRGB(172, 180, 188),
}

local oldModel = workspace:FindFirstChild("RacCrawler")
if oldModel then
	oldModel:Destroy()
end

local model = Instance.new("Model")
model.Name = "RacCrawler"

local partCount = 0
local visibleParts = {} -- { { part = BasePart, baseTrans = number } }

local function makePart(name, size, color, material, shape, castShadow, transparency)
	partCount += 1
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.Color = color
	p.Material = material or Enum.Material.SmoothPlastic
	if shape then
		p.Shape = shape
	end
	p.Anchored = false
	p.Massless = true
	p.CanCollide = false
	p.CanTouch = false
	p.CanQuery = false
	p.CastShadow = castShadow == true
	p.Transparency = transparency or 0
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = model
	if (transparency or 0) < 1 then
		table.insert(visibleParts, { part = p, baseTrans = transparency or 0 })
	end
	return p
end

local function weldTo(parentPart, childPart, offsetCF)
	childPart.CFrame = parentPart.CFrame * offsetCF
	local w = Instance.new("WeldConstraint")
	w.Name = childPart.Name .. "Weld"
	w.Part0 = parentPart
	w.Part1 = childPart
	w.Parent = childPart
	return w
end

local function motorJoin(name, part0, part1, c0, c1)
	part1.CFrame = part0.CFrame * c0 * c1:Inverse()
	local m = Instance.new("Motor6D")
	m.Name = name
	m.Part0 = part0
	m.Part1 = part1
	m.C0 = c0
	m.C1 = c1
	m.Parent = part0
	return m
end

-- Root part (anchored; server moves only CrawlerRoot.CFrame)
local root = makePart("CrawlerRoot", Vector3.new(1.4, 5.1, 1.0), Color3.new(0, 0, 0), Enum.Material.SmoothPlastic, nil, false, 1)
root.Anchored = true
root.CFrame = CFrame.lookAt(cageHomePos, cageHomePos + gateOutDir)
model.PrimaryPart = root

-- PathfindingModifier so the crawler never interferes with Jay/Dan/other pathing
local pfMod = Instance.new("PathfindingModifier")
pfMod.Name = "RacCrawlerPass"
pfMod.Label = "RacCrawlerPass"
pfMod.PassThrough = true
pfMod.Parent = root

-- Core articulated body parts (very thin, emaciated proportions)
local torso = makePart("Torso", Vector3.new(1.05, 1.55, 0.52), PAL.Skin, Enum.Material.SmoothPlastic, nil, true)
motorJoin("WaistJoint", root, torso, CFrame.new(0, 0.35, 0), CFrame.new(0, 0, 0))

local pelvis = makePart("Pelvis", Vector3.new(0.98, 0.52, 0.50), PAL.ShortsBlue, Enum.Material.Fabric, nil, false)
weldTo(torso, pelvis, CFrame.new(0, -0.92, 0))

-- Dirty white ribbed tank top (covers torso cleanly, non-sexualized, grimy)
local tankBody = makePart("TankTopBody", Vector3.new(1.10, 1.48, 0.57), PAL.TankWhite, Enum.Material.Fabric, nil, false)
weldTo(torso, tankBody, CFrame.new(0, -0.04, 0))
local tankStrapL = makePart("TankStrapL", Vector3.new(0.18, 0.34, 0.58), PAL.TankWhite, Enum.Material.Fabric, nil, false)
weldTo(torso, tankStrapL, CFrame.new(-0.34, 0.68, 0))
local tankStrapR = makePart("TankStrapR", Vector3.new(0.18, 0.34, 0.58), PAL.TankWhite, Enum.Material.Fabric, nil, false)
weldTo(torso, tankStrapR, CFrame.new(0.34, 0.68, 0))
local tankGrime = makePart("TankGrime", Vector3.new(0.62, 0.52, 0.59), PAL.TankGrime, Enum.Material.Fabric, nil, false)
weldTo(torso, tankGrime, CFrame.new(0.12, -0.34, 0))

-- Head & invented gaunt creepy face (faces -Z in local rig space)
local head = makePart("Head", Vector3.new(0.84, 1.04, 0.86), PAL.Skin, Enum.Material.SmoothPlastic, Enum.PartType.Ball, true)
motorJoin("NeckJoint", torso, head, CFrame.new(0, 0.88, -0.04), CFrame.new(0, -0.48, 0))

-- Gaunt face details welded to Head (original invented face)
local browRidge = makePart("BrowRidge", Vector3.new(0.68, 0.12, 0.22), PAL.SkinGrime, Enum.Material.SmoothPlastic, nil, false)
weldTo(head, browRidge, CFrame.new(0, 0.18, -0.35))

local socketL = makePart("SocketL", Vector3.new(0.22, 0.20, 0.12), PAL.Socket, Enum.Material.SmoothPlastic, Enum.PartType.Ball, false)
weldTo(head, socketL, CFrame.new(-0.19, 0.06, -0.37))
local socketR = makePart("SocketR", Vector3.new(0.22, 0.20, 0.12), PAL.Socket, Enum.Material.SmoothPlastic, Enum.PartType.Ball, false)
weldTo(head, socketR, CFrame.new(0.19, 0.06, -0.37))

local eyeL = makePart("EyeL", Vector3.new(0.14, 0.12, 0.09), PAL.EyePale, Enum.Material.SmoothPlastic, Enum.PartType.Ball, false)
weldTo(head, eyeL, CFrame.new(-0.19, 0.06, -0.40))
local eyeR = makePart("EyeR", Vector3.new(0.14, 0.12, 0.09), PAL.EyePale, Enum.Material.SmoothPlastic, Enum.PartType.Ball, false)
weldTo(head, eyeR, CFrame.new(0.19, 0.06, -0.40))

local pupilL = makePart("PupilL", Vector3.new(0.055, 0.055, 0.055), PAL.Pupil, Enum.Material.SmoothPlastic, Enum.PartType.Ball, false)
weldTo(head, pupilL, CFrame.new(-0.19, 0.06, -0.44))
local pupilR = makePart("PupilR", Vector3.new(0.055, 0.055, 0.055), PAL.Pupil, Enum.Material.SmoothPlastic, Enum.PartType.Ball, false)
weldTo(head, pupilR, CFrame.new(0.19, 0.06, -0.44))

local nose = makePart("Nose", Vector3.new(0.11, 0.22, 0.16), PAL.SkinGrime, Enum.Material.SmoothPlastic, nil, false)
weldTo(head, nose, CFrame.new(0, -0.05, -0.40) * CFrame.Angles(math.rad(14), 0, 0))

local cheekL = makePart("HollowCheekL", Vector3.new(0.16, 0.26, 0.12), PAL.SkinShadow, Enum.Material.SmoothPlastic, nil, false)
weldTo(head, cheekL, CFrame.new(-0.27, -0.14, -0.29) * CFrame.Angles(0, math.rad(28), 0))
local cheekR = makePart("HollowCheekR", Vector3.new(0.16, 0.26, 0.12), PAL.SkinShadow, Enum.Material.SmoothPlastic, nil, false)
weldTo(head, cheekR, CFrame.new(0.27, -0.14, -0.29) * CFrame.Angles(0, math.rad(-28), 0))

local mouth = makePart("Mouth", Vector3.new(0.32, 0.14, 0.10), PAL.MouthDark, Enum.Material.SmoothPlastic, nil, false)
weldTo(head, mouth, CFrame.new(0, -0.27, -0.37))

-- Short messy brown hair (5 tousled clumps)
local hairCrown = makePart("HairCrown", Vector3.new(0.90, 0.42, 0.90), PAL.HairMain, Enum.Material.SmoothPlastic, Enum.PartType.Ball, false)
weldTo(head, hairCrown, CFrame.new(0, 0.36, 0.04))
local hairBack = makePart("HairBack", Vector3.new(0.84, 0.56, 0.44), PAL.HairDark, Enum.Material.SmoothPlastic, nil, false)
weldTo(head, hairBack, CFrame.new(0, 0.12, 0.32) * CFrame.Angles(math.rad(-10), 0, 0))
local hairBangs = makePart("HairBangs", Vector3.new(0.76, 0.22, 0.26), PAL.HairMain, Enum.Material.SmoothPlastic, nil, false)
weldTo(head, hairBangs, CFrame.new(-0.04, 0.36, -0.30) * CFrame.Angles(math.rad(18), 0, math.rad(-8)))
local hairSideL = makePart("HairSideL", Vector3.new(0.22, 0.44, 0.52), PAL.HairDark, Enum.Material.SmoothPlastic, nil, false)
weldTo(head, hairSideL, CFrame.new(-0.40, 0.16, 0.04) * CFrame.Angles(0, 0, math.rad(10)))
local hairSideR = makePart("HairSideR", Vector3.new(0.22, 0.44, 0.52), PAL.HairMain, Enum.Material.SmoothPlastic, nil, false)
weldTo(head, hairSideR, CFrame.new(0.40, 0.14, 0.06) * CFrame.Angles(0, 0, math.rad(-12)))

-- Thin arms (Motor6D at shoulders and elbows)
local function buildArm(side, sign)
	local ua = makePart(side .. "UpperArm", Vector3.new(0.28, 1.05, 0.28), PAL.Skin, Enum.Material.SmoothPlastic, nil, false)
	motorJoin(side .. "Shoulder", torso, ua, CFrame.new(sign * 0.68, 0.62, 0), CFrame.new(0, 0.46, 0))
	local la = makePart(side .. "LowerArm", Vector3.new(0.24, 1.02, 0.24), PAL.SkinGrime, Enum.Material.SmoothPlastic, nil, false)
	motorJoin(side .. "Elbow", ua, la, CFrame.new(0, -0.48, 0), CFrame.new(0, 0.46, 0))
	local hand = makePart(side .. "Hand", Vector3.new(0.22, 0.28, 0.14), PAL.SkinGrime, Enum.Material.SmoothPlastic, nil, false)
	weldTo(la, hand, CFrame.new(0, -0.60, 0))
end
buildArm("Left", -1)
buildArm("Right", 1)

-- Thin legs + frayed light-blue denim shorts (Motor6D at hips and knees)
local function buildLeg(side, sign)
	local ul = makePart(side .. "UpperLeg", Vector3.new(0.36, 1.18, 0.36), PAL.Skin, Enum.Material.SmoothPlastic, nil, false)
	motorJoin(side .. "Hip", torso, ul, CFrame.new(sign * 0.28, -1.04, 0), CFrame.new(0, 0.54, 0))
	local shortsLeg = makePart(side .. "ShortsLeg", Vector3.new(0.44, 0.62, 0.44), PAL.ShortsBlue, Enum.Material.Fabric, nil, false)
	weldTo(ul, shortsLeg, CFrame.new(0, 0.26, 0))
	local shortsFray = makePart(side .. "ShortsFray", Vector3.new(0.46, 0.09, 0.46), PAL.ShortsFray, Enum.Material.Fabric, nil, false)
	weldTo(ul, shortsFray, CFrame.new(0, -0.06, 0) * CFrame.Angles(0, 0, math.rad(sign * 4)))

	local ll = makePart(side .. "LowerLeg", Vector3.new(0.30, 1.16, 0.30), PAL.SkinGrime, Enum.Material.SmoothPlastic, nil, false)
	motorJoin(side .. "Knee", ul, ll, CFrame.new(0, -0.56, 0), CFrame.new(0, 0.54, 0))
	local foot = makePart(side .. "Foot", Vector3.new(0.30, 0.18, 0.56), PAL.SkinShadow, Enum.Material.SmoothPlastic, nil, false)
	weldTo(ll, foot, CFrame.new(0, -0.60, -0.10))
end
buildLeg("Left", -1)
buildLeg("Right", 1)

-- Spatial sounds parented to CrawlerRoot
local function makeSound(name, id, vol, speed, maxDist, looped)
	local s = Instance.new("Sound")
	s.Name = name
	s.SoundId = id
	s.Volume = vol
	s.PlaybackSpeed = speed or 1
	s.RollOffMinDistance = 4
	s.RollOffMaxDistance = maxDist or 36
	s.Looped = looped == true
	s.Parent = root
	return s
end

local sndRattle = makeSound("BarRattle", SOUNDS.BarRattle, 0.55, 0.62, 22, false)
local sndBurst = makeSound("BarBurst", SOUNDS.MetalBurst, 1.4, 0.92, 55, false)
local sndDebris = makeSound("BarDebris", SOUNDS.DebrisCrash, 0.95, 0.80, 48, false)
local sndGrowl = makeSound("MonsterGrowl", SOUNDS.MonsterGrowl, 1.15, 1.18, 50, false)
local sndSteps = makeSound("CrawlSteps", SOUNDS.ScuttleSteps, 0.65, 1.65, 34, true)

-- Audit hard rules before parenting to Workspace
local auditLights, auditNeon, auditGuis, auditBadNames = 0, 0, 0, 0
for _, d in ipairs(model:GetDescendants()) do
	if d:IsA("Light") then
		auditLights += 1
	end
	if d:IsA("BasePart") and d.Material == Enum.Material.Neon then
		auditNeon += 1
	end
	if d:IsA("BillboardGui") or (d:IsA("SurfaceGui") and (d.LightInfluence ~= 1 or d.AlwaysOnTop ~= false)) then
		auditGuis += 1
	end
	if string.find(string.lower(d.Name), "door", 1, true) then
		auditBadNames += 1
	end
end

model:SetAttribute("State", "IDLE")
model:SetAttribute("MoveSpeed", 0)
model:SetAttribute("RattleSeq", 0)
model:SetAttribute("LookPos", cageExitPos)
model:SetAttribute("Built", true)
model.Parent = workspace

log("BUILT parts=%d cage=%s home=(%.1f,%.1f,%.1f) audit(lights=%d neon=%d guis=%d badNames=%d)",
	partCount, CONFIG.CageName, cageHomePos.X, cageHomePos.Y, cageHomePos.Z,
	auditLights, auditNeon, auditGuis, auditBadNames)
log("GROUND|polish1 raised root by %.2f so visible feet rest on floor Y %.2f", ROOT_LIFT, floorY)

---------------------------------------------------------------- Helpers: Basement bounds & visibility
local function isInBasement(pos)
	if pos.Y < CONFIG.MinY or pos.Y > CONFIG.MaxY then
		return false
	end
	if pos.X < CONFIG.MinX or pos.X > CONFIG.MaxX or pos.Z < CONFIG.MinZ or pos.Z > CONFIG.MaxZ then
		return false
	end
	if pos.X < CONFIG.StairExcludeX and pos.Z > CONFIG.StairExcludeZ then
		return false
	end
	return true
end

local function clampToBasement(pos)
	local x = math.clamp(pos.X, CONFIG.MinX, CONFIG.MaxX)
	local z = math.clamp(pos.Z, CONFIG.MinZ, CONFIG.MaxZ)
	-- Keep strictly out of FootOfStairs / stair shaft
	if x < CONFIG.StairExcludeX and z > CONFIG.StairExcludeZ then
		x = CONFIG.StairExcludeX
	end
	return Vector3.new(x, CONFIG.FloorY + 2.55 + ROOT_LIFT, z)
end

local function setModelVisible(visible)
	for _, entry in ipairs(visibleParts) do
		entry.part.Transparency = visible and entry.baseTrans or 1
	end
end

local function spawnBarDebris()
	local folder = Instance.new("Folder")
	folder.Name = "RacCrawlerDebris"
	folder.Parent = workspace
	local debris = {}
	for i = 1, 4 do
		local b = Instance.new("Part")
		b.Name = "CrawlerBurstBar" .. i
		b.Size = Vector3.new(0.10, 3.6, 0.10)
		b.Color = Color3.fromRGB(82, 84, 88)
		b.Material = Enum.Material.Metal
		b.Anchored = true
		b.CanCollide = false
		b.CanTouch = false
		b.CanQuery = false
		b.CastShadow = false
		local zOff = (i - 2.5) * 0.9
		local startPos = Vector3.new(gateX, floorY + 2.6, cageCenterZ + zOff)
		b.CFrame = CFrame.new(startPos)
		b.Parent = folder
		table.insert(debris, {
			part = b,
			pos = startPos,
			vel = gateOutDir * (10 + i * 2.5) + Vector3.new(0, 4.5 + (i % 2) * 2.5, (i - 2.5) * 2.8),
			rot = Vector3.new(5 + i, 3, -6 - i),
		})
	end
	task.spawn(function()
		local elapsed = 0
		while elapsed < 1.8 do
			local dt = task.wait(0.03)
			elapsed += dt
			local alpha = math.clamp(elapsed / 1.8, 0, 1)
			for _, d in ipairs(debris) do
				d.vel = d.vel + Vector3.new(0, -28 * dt, 0)
				d.pos = d.pos + d.vel * dt
				if d.pos.Y < floorY + 0.12 then
					d.pos = Vector3.new(d.pos.X, floorY + 0.12, d.pos.Z)
					d.vel = Vector3.new(d.vel.X * 0.4, 0, d.vel.Z * 0.4)
					d.rot = d.rot * 0.3
				end
				d.part.CFrame = CFrame.new(d.pos) * CFrame.Angles(d.rot.X * elapsed, d.rot.Y * elapsed, d.rot.Z * elapsed)
				if alpha > 0.55 then
					d.part.Transparency = math.clamp((alpha - 0.55) / 0.45, 0, 1)
				end
			end
		end
		folder:Destroy()
	end)
end

local function burstGateBars()
	for _, entry in ipairs(savedGateParts) do
		if entry.part and entry.part.Parent then
			entry.part.Transparency = 1
			entry.part.CanCollide = false
		end
	end
	spawnBarDebris()
	sndBurst:Play()
	sndDebris:Play()
	sndGrowl:Play()
end

local function restoreGateBars()
	for _, entry in ipairs(savedGateParts) do
		if entry.part and entry.part.Parent then
			entry.part.Transparency = entry.transparency
			entry.part.CanCollide = entry.canCollide
			entry.part.CFrame = entry.cframe
		end
	end
end

local function getPlayerHRP(player)
	if not player then return nil, nil end
	local char = player.Character
	if not char then return nil, nil end
	local hum = char:FindFirstChildOfClass("Humanoid")
	local hrp = char:FindFirstChild("HumanoidRootPart")
	if not hum or not hrp or hum.Health <= 0 then
		return nil, nil
	end
	return hrp, hum
end

local function isAnyPlayerInsideCage()
	for _, plr in ipairs(Players:GetPlayers()) do
		local hrp = getPlayerHRP(plr)
		if hrp then
			local p = hrp.Position
			if p.X >= minX - 0.6 and p.X <= maxX + 0.6 and p.Z >= minZ - 0.6 and p.Z <= maxZ + 0.6 and p.Y < CONFIG.MaxY then
				return true
			end
		end
	end
	return false
end

local function isGameStarted()
	return ReplicatedStorage:GetAttribute("RacGameStarted") == true
end

local lingerTimers = {} -- [Player] = seconds lingered near cage

---------------------------------------------------------------- Once per round (Gabe, Dec 21 2026)
local scaredThisRound = {} -- [userId] = true
local scaredLogged = {} -- [userId] = true (skip log printed once per idle period)
local function isScared(plr)
	return plr ~= nil and scaredThisRound[plr.UserId] == true
end
local function markScared(plr)
	if plr and not scaredThisRound[plr.UserId] then
		scaredThisRound[plr.UserId] = true
		log("OnceScare: marked %s", plr.Name)
	end
end
local function clearScared(reason)
	local n = 0
	for _ in pairs(scaredThisRound) do n += 1 end
	table.clear(scaredThisRound)
	table.clear(scaredLogged)
	log("OnceScare: round reset, cleared %d (%s)", n, reason)
end
do
	local lastStarted = isGameStarted()
	ReplicatedStorage:GetAttributeChangedSignal("RacGameStarted"):Connect(function()
		local now = ReplicatedStorage:GetAttribute("RacGameStarted") == true
		if now and not lastStarted then clearScared("RacGameStarted false->true") end
		lastStarted = now
	end)
	local lastEnding = workspace:GetAttribute("RacEndingActive") == true
	workspace:GetAttributeChangedSignal("RacEndingActive"):Connect(function()
		local now = workspace:GetAttribute("RacEndingActive") == true
		if lastEnding and not now then clearScared("RacEndingActive true->false") end
		lastEnding = now
	end)
end

---------------------------------------------------------------- Non-lethal catch effect (knockdown + 4s slow)
local playerCatchUntil = {}
local slowedHumanoids = {}

local function applyCatchEffect(player)
	local hrp, hum = getPlayerHRP(player)
	if not hrp or not hum then
		return
	end
	playerCatchUntil[player] = os.clock() + CONFIG.PlayerCatchCooldown
	markScared(player)
	jumpscareRemote:FireClient(player)
	RacScreenShake.Shake(player, "Crawler")
	log("CATCH player=%s knockdown=%.1fs slow=%.1fs", player.Name, CONFIG.KnockdownSec, CONFIG.SlowTotalSec)

	-- Gentle non-lethal shove away from the crawler
	local away = hrp.Position - root.Position
	local flatAway = Vector3.new(away.X, 0, away.Z)
	if flatAway.Magnitude > 0.05 then
		pcall(function()
			hrp.AssemblyLinearVelocity = flatAway.Unit * 16 + Vector3.new(0, 6, 0)
		end)
	end

	-- Save original WalkSpeed once so overlapping catches never corrupt it
	local rec = slowedHumanoids[hum]
	if not rec then
		local origSpeed = (hum.WalkSpeed and hum.WalkSpeed >= 4) and hum.WalkSpeed or 16
		rec = { origSpeed = origSpeed, token = 0 }
		slowedHumanoids[hum] = rec
	end
	rec.token += 1
	local myToken = rec.token

	pcall(function()
		hum.PlatformStand = true
		hum.WalkSpeed = math.max(CONFIG.SlowMinSpeed, rec.origSpeed * CONFIG.SlowFactor)
	end)

	task.delay(CONFIG.KnockdownSec, function()
		if hum and hum.Parent then
			pcall(function()
				hum.PlatformStand = false
				hum:ChangeState(Enum.HumanoidStateType.GettingUp)
			end)
		end
	end)

	task.delay(CONFIG.SlowTotalSec, function()
		local cur = slowedHumanoids[hum]
		if cur and cur.token == myToken then
			slowedHumanoids[hum] = nil
			if hum and hum.Parent then
				pcall(function()
					hum.PlatformStand = false
					hum.WalkSpeed = cur.origSpeed
				end)
			end
		end
	end)
end

Players.PlayerRemoving:Connect(function(plr)
	playerCatchUntil[plr] = nil
	lingerTimers[plr] = nil
	-- duo1: keep scaredThisRound[userId] after the player leaves, so a rejoining player is not scared
	-- again. It is cleared only by the round reset above (RacGameStarted false->true, RacEndingActive true->false).
	scaredLogged[plr.UserId] = nil
end)

---------------------------------------------------------------- State Machine
local state = "IDLE"
local stateEnteredAt = os.clock()
local chaseTarget = nil
local pendingPickupTrigger = nil -- { player = Player, reason = string }
local nextIdleRattle = os.clock() + 4.0
local rattleSeq = 0
local allScaredLogged = false

local function setState(newState, detail)
	if state == newState then return end
	local prev = state
	state = newState
	stateEnteredAt = os.clock()
	model:SetAttribute("State", newState)
	if newState ~= "CHASING" and newState ~= "RETREATING" then
		model:SetAttribute("MoveSpeed", 0)
		if sndSteps.IsPlaying then sndSteps:Stop() end
	end
	log("STATE %s -> %s%s", prev, newState, detail and (" (" .. detail .. ")") or "")
end


-- Nearby item pickup / ProximityPrompt trigger
local function checkPickupTrigger(player, reason)
	if state ~= "IDLE" or not isGameStarted() then
		return
	end
	if isScared(player) then
		if not scaredLogged[player.UserId] then
			scaredLogged[player.UserId] = true
			log("OnceScare: skip trigger, already scared %s (%s)", player.Name, reason)
		end
		return
	end
	local hrp = getPlayerHRP(player)
	if not hrp or not isInBasement(hrp.Position) then
		return
	end
	local dist = (hrp.Position - cageGatePos).Magnitude
	if dist <= CONFIG.PickupTriggerDist then
		pendingPickupTrigger = { player = player, reason = reason .. string.format(" dist=%.1f", dist) }
	end
end

ProximityPromptService.PromptTriggered:Connect(function(prompt, player)
	checkPickupTrigger(player, "prompt:" .. tostring(prompt and prompt.Name or "?"))
end)

local function watchPlayerTools(player)
	local function onChild(child)
		if child:IsA("Tool") then
			checkPickupTrigger(player, "tool:" .. child.Name)
		end
	end
	local bp = player:FindFirstChildOfClass("Backpack")
	if bp then bp.ChildAdded:Connect(onChild) end
	player.ChildAdded:Connect(function(c)
		if c:IsA("Backpack") then c.ChildAdded:Connect(onChild) end
	end)
	player.CharacterAdded:Connect(function(char)
		char.ChildAdded:Connect(onChild)
	end)
	if player.Character then
		player.Character.ChildAdded:Connect(onChild)
	end
end
for _, plr in ipairs(Players:GetPlayers()) do watchPlayerTools(plr) end
Players.PlayerAdded:Connect(watchPlayerTools)

-- Pathfinding helper (always stays in basement, off stairs)
local waypoints = {}
local wpIndex = 1
local lastPathAt = 0
local nextGrowlAt = 0
local retreatGoal = RETREAT_SPOTS[1]

local function computeBasementPath(fromPos, goalPos)
	local clampedGoal = clampToBasement(goalPos)
	local path = PathfindingService:CreatePath({
		AgentRadius = 1.5,
		AgentHeight = 4.2,
		AgentCanJump = false,
		Costs = {
			RacStairsNoAccess = math.huge,
		},
	})
	local ok = pcall(function()
		path:ComputeAsync(clampToBasement(fromPos), clampedGoal)
	end)
	if ok and path.Status == Enum.PathStatus.Success then
		local rawWps = path:GetWaypoints()
		local clean = {}
		for i = 2, #rawWps do
			local p = rawWps[i].Position
			if isInBasement(p) then
				table.insert(clean, clampToBasement(p))
			end
		end
		if #clean > 0 then
			return clean
		end
	end
	return { clampedGoal }
end

local function stepToward(goalPos, speed, dt)
	local cur = root.Position
	local flatDelta = Vector3.new(goalPos.X - cur.X, 0, goalPos.Z - cur.Z)
	local dist = flatDelta.Magnitude
	if dist < 0.05 then
		return cur, true
	end
	local step = math.min(dist, speed * dt)
	local dir = flatDelta / dist
	local nextPos = clampToBasement(cur + dir * step)
	root.CFrame = CFrame.lookAt(nextPos, nextPos + dir)
	model:SetAttribute("MoveSpeed", speed)
	model:SetAttribute("LookPos", goalPos)
	return nextPos, (dist <= CONFIG.WaypointReachDist)
end

local function pickRetreatSpot(avoidPos)
	local best, bestDist = RETREAT_SPOTS[1], -1
	for _, spot in ipairs(RETREAT_SPOTS) do
		local d = avoidPos and (spot - avoidPos).Magnitude or 10
		if d > bestDist then
			bestDist = d
			best = spot
		end
	end
	return best
end

local function beginBreakout(targetPlayer, reason)
	chaseTarget = targetPlayer
	lingerTimers = {}
	pendingPickupTrigger = nil
	setState("BURSTING", string.format("reason=%s target=%s", reason, targetPlayer and targetPlayer.Name or "none"))
	burstGateBars()
end

---------------------------------------------------------------- Main Server Loop
log("GATE waiting for RacGameStarted=%s", tostring(isGameStarted()))
local loggedGateOpen = isGameStarted()

local HEARTBEAT_STEP = 1 / 15 -- throttled to ~15 Hz (shake1)
local hbAccum = 0
RunService.Heartbeat:Connect(function(rawDt)
	hbAccum += rawDt
	if hbAccum < HEARTBEAT_STEP then
		return
	end
	local dt = math.min(hbAccum, 0.25)
	hbAccum = 0
	local now = os.clock()
	local started = isGameStarted()
	if started and not loggedGateOpen then
		loggedGateOpen = true
		log("GATE RacGameStarted=true active")
	end

	if state == "IDLE" then
		-- Find nearest basement player for head tracking & linger trigger
		local nearestPlr, nearestPos, nearestDist = nil, nil, math.huge
		local maxLingerFrac = 0
		local basementPlayers, scaredBasementPlayers = 0, 0
		for _, plr in ipairs(Players:GetPlayers()) do
			local hrp = getPlayerHRP(plr)
			if hrp and isInBasement(hrp.Position) then
				basementPlayers += 1
				if isScared(plr) then scaredBasementPlayers += 1 end
				local d = (hrp.Position - cageGatePos).Magnitude
				if d < nearestDist then
					nearestDist = d
					nearestPlr = plr
					nearestPos = hrp.Position
				end
				if started and isScared(plr) then
					lingerTimers[plr] = nil
					if d <= CONFIG.LingerDist then
						if not scaredLogged[plr.UserId] then
							scaredLogged[plr.UserId] = true
							log("OnceScare: skip trigger, already scared %s (linger)", plr.Name)
						end
					else
						scaredLogged[plr.UserId] = nil
					end
				elseif started and d <= CONFIG.LingerDist then
					local t = (lingerTimers[plr] or 0) + dt
					lingerTimers[plr] = t
					maxLingerFrac = math.max(maxLingerFrac, t / CONFIG.LingerTriggerSec)
					if t >= CONFIG.LingerTriggerSec then
						beginBreakout(plr, string.format("linger=%.1fs", t))
						return
					end
				elseif lingerTimers[plr] then
					local t = lingerTimers[plr] - dt * CONFIG.LingerDecayRate
					lingerTimers[plr] = t > 0 and t or nil
				end
			else
				lingerTimers[plr] = nil
			end
		end

		-- Check pending item pickup trigger
		if basementPlayers > 0 and basementPlayers == scaredBasementPlayers then
			if not allScaredLogged then
				allScaredLogged = true
				log("OnceScare: every basement player already scared (%d), staying idle", basementPlayers)
			end
		else
			allScaredLogged = false
		end

		if started and pendingPickupTrigger then
			local trig = pendingPickupTrigger
			pendingPickupTrigger = nil
			if trig.player and trig.player.Parent and isScared(trig.player) then
				log("OnceScare: skip trigger, already scared %s (pickup)", trig.player.Name)
			elseif trig.player and trig.player.Parent then
				beginBreakout(trig.player, trig.reason)
				return
			end
		end

		-- Track nearest player in basement
		if nearestPos and nearestDist <= 18 then
			model:SetAttribute("LookPos", nearestPos)
		else
			model:SetAttribute("LookPos", cageExitPos)
		end

		-- Periodic bar rattling (faster as player lingers closer!)
		if now >= nextIdleRattle then
			rattleSeq += 1
			model:SetAttribute("RattleSeq", rattleSeq)
			if nearestDist <= 22 then
				sndRattle.PlaybackSpeed = 0.56 + maxLingerFrac * 0.35
				sndRattle.Volume = 0.45 + maxLingerFrac * 0.45
				sndRattle:Play()
			end
			local interval = maxLingerFrac > 0.2 and (1.1 - maxLingerFrac * 0.65) or (4.5 + (rattleSeq % 4) * 1.2)
			nextIdleRattle = now + math.max(0.45, interval)
		end

	elseif state == "BURSTING" then
		local alpha = math.clamp((now - stateEnteredAt) / CONFIG.BurstDuration, 0, 1)
		local pos = cageHomePos:Lerp(cageExitPos, alpha)
		root.CFrame = CFrame.lookAt(pos, pos + gateOutDir)
		model:SetAttribute("MoveSpeed", 12)
		if alpha >= 1 then
			waypoints = {}
			wpIndex = 1
			lastPathAt = 0
			nextGrowlAt = now + 2.5
			if not sndSteps.IsPlaying then sndSteps:Play() end
			setState("CHASING", "target=" .. tostring(chaseTarget and chaseTarget.Name or "none"))
		end

	elseif state == "CHASING" then
		local elapsed = now - stateEnteredAt
		local hrp = getPlayerHRP(chaseTarget)
		if elapsed >= CONFIG.ChaseDuration then
			retreatGoal = pickRetreatSpot(hrp and hrp.Position or root.Position)
			waypoints = computeBasementPath(root.Position, retreatGoal)
			wpIndex = 1
			setState("RETREATING", "timeout")
			return
		end
		if chaseTarget and isScared(chaseTarget) then
			retreatGoal = pickRetreatSpot(root.Position)
			waypoints = computeBasementPath(root.Position, retreatGoal)
			wpIndex = 1
			setState("RETREATING", "target_already_scared")
			return
		end
		if not hrp or not isInBasement(hrp.Position) then
			retreatGoal = pickRetreatSpot(root.Position)
			waypoints = computeBasementPath(root.Position, retreatGoal)
			wpIndex = 1
			setState("RETREATING", "target_left_basement")
			return
		end

		-- Check catch distance
		local distToTarget = (hrp.Position - root.Position).Magnitude
		if distToTarget <= CONFIG.CatchDist and (playerCatchUntil[chaseTarget] or 0) <= now then
			applyCatchEffect(chaseTarget)
			retreatGoal = pickRetreatSpot(hrp.Position)
			waypoints = computeBasementPath(root.Position, retreatGoal)
			wpIndex = 1
			setState("RETREATING", "caught=" .. chaseTarget.Name)
			return
		end

		-- Recompute path periodically
		if now - lastPathAt >= CONFIG.PathRecomputeSec or wpIndex > #waypoints then
			lastPathAt = now
			waypoints = computeBasementPath(root.Position, hrp.Position)
			wpIndex = 1
		end

		local wp = waypoints[wpIndex] or clampToBasement(hrp.Position)
		local _, reached = stepToward(wp, CONFIG.ChaseSpeed, dt)
		if reached and wpIndex < #waypoints then
			wpIndex += 1
		end

		if now >= nextGrowlAt then
			nextGrowlAt = now + 4.2
			sndGrowl.PlaybackSpeed = 1.15
			sndGrowl:Play()
		end

	elseif state == "RETREATING" then
		local elapsed = now - stateEnteredAt
		local wp = waypoints[wpIndex] or retreatGoal
		local _, reached = stepToward(wp, CONFIG.RetreatSpeed, dt)
		if reached and wpIndex < #waypoints then
			wpIndex += 1
		end
		if elapsed >= CONFIG.RetreatDuration or (wpIndex >= #waypoints and (root.Position - retreatGoal).Magnitude < 3.0) then
			setModelVisible(false)
			root.CFrame = CFrame.lookAt(cageHomePos, cageHomePos + gateOutDir)
			chaseTarget = nil
			setState("COOLDOWN", string.format("%.0fs", CONFIG.CooldownDuration))
		end

	elseif state == "COOLDOWN" then
		local elapsed = now - stateEnteredAt
		if elapsed >= CONFIG.CooldownDuration and not isAnyPlayerInsideCage() then
			restoreGateBars()
			setModelVisible(true)
			root.CFrame = CFrame.lookAt(cageHomePos, cageHomePos + gateOutDir)
			model:SetAttribute("LookPos", cageExitPos)
			nextIdleRattle = now + 3.0
			setState("IDLE", "reset_complete")
		end
	end
end)
