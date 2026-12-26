--!nocheck
--[[
	ModuleScript: DanAnimations
	Place in: ReplicatedStorage.20HoursDan.DanAnimations

	Builds R15 KeyframeSequences and plays them through
	KeyframeSequenceProvider:RegisterKeyframeSequence so Studio playtests
	work with no uploaded asset. The sequences stay parented at
	ReplicatedStorage.20HoursDan.KeyframeSequences for
	right-click -> Save to Roblox later.

	Pose.Name is the R15 *part* name. That is what the animator matches.
	The CFrame is Motor6D.Transform on the joint that drives that part
	(identity = rest). Motor names, for reference:

	  LowerTorso   Root          UpperTorso    Waist         Head          Neck
	  LeftUpperArm LeftShoulder  LeftLowerArm  LeftElbow     LeftHand      LeftWrist
	  RightUpperArm RightShoulder RightLowerArm RightElbow   RightHand     RightWrist
	  LeftUpperLeg LeftHip       LeftLowerLeg  LeftKnee      LeftFoot      LeftAnkle
	  RightUpperLeg RightHip     RightLowerLeg RightKnee     RightFoot     RightAnkle

	Sign convention on a Rig Builder R15 (Motor6D C0 rotation is 0,0,0).
	Character faces -Z, +X is the character's right, +Y is up.
	  +X on a shoulder or hip swings that limb FORWARD.
	  +X on an elbow flexes the forearm toward the biceps.
	  -X on a knee flexes the calf backward. Knees use KNEE_BEND_SIGN.
	  -X on the waist leans the chest FORWARD. Tables store lean as positive
	    "degrees forward" and the builder applies the minus.
	  +Y on the waist yaws toward the character's left.
	If a stride plays backward, set LIMB_FORWARD_SIGN = -1.
	If knees bend forward, set KNEE_BEND_SIGN = 1.
	Do not rename poses to the Motor6D names; those will not bind.
]]

local KeyframeSequenceProvider = game:GetService("KeyframeSequenceProvider")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local DanAnimations = {}

-- Paste rbxassetid:// here after Save to Roblox. Empty uses RegisterKeyframeSequence.
DanAnimations.PublishedIds = {
	Idle = "",
	PatrolWalk = "",
	ChaseRun = "",
	OutstretchedHands = "",
	InternIdle = "",
	InternChase = "",
	InternDrag = "",
}

-- +1: +X swings limbs forward (Rig Builder R15). Set -1 if the stride is backward.
local LIMB_FORWARD_SIGN = 1
-- -1: positive bend amounts flex the knee backward. Set +1 if knees snap forward.
local KNEE_BEND_SIGN = -1

-- Reach poses. Degrees forward. Flip the sign of these two if arms reach backward
-- even when LIMB_FORWARD_SIGN is correct for the legs (unusual).
local ARM_FORWARD_DEG = 92 -- outstretched, about 80-100 forward, both arms
local DRAG_REACH_DEG = 70 -- escort pull, still clearly forward

local PRIORITY = {
	Idle = Enum.AnimationPriority.Idle,
	Movement = Enum.AnimationPriority.Movement,
	Action = Enum.AnimationPriority.Action,
}

local EASING = {
	Cubic = Enum.PoseEasingStyle.Cubic,
	Linear = Enum.PoseEasingStyle.Linear,
}

local function ang(xDeg, yDeg, zDeg, py)
	return CFrame.new(0, py or 0, 0)
		* CFrame.Angles(math.rad(xDeg or 0), math.rad(yDeg or 0), math.rad(zDeg or 0))
end

local function swingX(forwardDeg)
	return (forwardDeg or 0) * LIMB_FORWARD_SIGN
end

local function leanX(forwardDeg)
	-- visual "chest forward" -> negative X on this rig
	return -(forwardDeg or 0) * LIMB_FORWARD_SIGN
end

local function kneeX(bendDeg)
	return (bendDeg or 0) * KNEE_BEND_SIGN
end

local function ankleX(toesUpDeg)
	return (toesUpDeg or 0) * LIMB_FORWARD_SIGN
end

local function pose(name, cf, subs, easing)
	local p = Instance.new("Pose")
	p.Name = name
	p.CFrame = cf or CFrame.new()
	-- HumanoidRootPart has no motor. Weight 0 so it does not drag the root.
	-- Every other part, including both arms, is weighted.
	p.Weight = (name == "HumanoidRootPart") and 0 or 1
	p.EasingStyle = easing or Enum.PoseEasingStyle.Cubic
	p.EasingDirection = Enum.PoseEasingDirection.InOut
	if subs then
		for _, sub in subs do
			sub.Parent = p
		end
	end
	return p
end

local function r15(joints, easing)
	local function c(part)
		local v = joints[part]
		if not v then
			return ang(0, 0, 0, 0)
		end
		return ang(v[1], v[2], v[3], v[4])
	end
	return pose("HumanoidRootPart", CFrame.new(), {
		pose("LowerTorso", c("LowerTorso"), {
			pose("UpperTorso", c("UpperTorso"), {
				pose("Head", c("Head"), nil, easing),
				pose("LeftUpperArm", c("LeftUpperArm"), {
					pose("LeftLowerArm", c("LeftLowerArm"), {
						pose("LeftHand", c("LeftHand"), nil, easing),
					}, easing),
				}, easing),
				pose("RightUpperArm", c("RightUpperArm"), {
					pose("RightLowerArm", c("RightLowerArm"), {
						pose("RightHand", c("RightHand"), nil, easing),
					}, easing),
				}, easing),
			}, easing),
			pose("LeftUpperLeg", c("LeftUpperLeg"), {
				pose("LeftLowerLeg", c("LeftLowerLeg"), {
					pose("LeftFoot", c("LeftFoot"), nil, easing),
				}, easing),
			}, easing),
			pose("RightUpperLeg", c("RightUpperLeg"), {
				pose("RightLowerLeg", c("RightLowerLeg"), {
					pose("RightFoot", c("RightFoot"), nil, easing),
				}, easing),
			}, easing),
		}, easing),
	}, easing)
end

local function elbowBend(sho, spec)
	-- more flexion on the backswing so the arm is not a stick
	local backBase = spec.elbowBackBase or 18
	local backScale = spec.elbowBackScale or 0.42
	local fwdBase = spec.elbowFwdBase or 14
	local fwdScale = spec.elbowFwdScale or 0.10
	if sho < 0 then
		return backBase + (-sho) * backScale
	end
	return fwdBase + sho * fwdScale
end

local function armZ(sho, side, base)
	-- side +1 right, -1 left. Positive Z raises the character's right side,
	-- so +Z on the right shoulder abducts that arm outward.
	local outward = (base or 6) + math.max(sho, 0) * 0.10
	return side * outward
end

-- Swing walk/run. s fields are visual degrees (see header).
local function locomotionJoints(s, spec)
	local elbR = elbowBend(s.shoR, spec)
	local elbL = elbowBend(s.shoL, spec)
	local zBase = spec.armOut or 6
	local neckX = spec.neckX or 3
	return {
		-- bob is up, in studs, on the Root joint (LowerTorso)
		LowerTorso = { 0, 0, 0, s.bob },
		-- lean stored as degrees FORWARD
		UpperTorso = { leanX(s.lean), s.yaw, s.roll, 0 },
		Head = { neckX, -s.yaw * 0.65, -s.roll * 0.45, 0 },
		RightUpperArm = { swingX(s.shoR), 0, armZ(s.shoR, 1, zBase), 0 },
		RightLowerArm = { elbR, 0, 0, 0 },
		RightHand = { -8, 0, -7, 0 },
		LeftUpperArm = { swingX(s.shoL), 0, armZ(s.shoL, -1, zBase), 0 },
		LeftLowerArm = { elbL, 0, 0, 0 },
		LeftHand = { -8, 0, 7, 0 },
		RightUpperLeg = { swingX(s.hipR), 0, 0, 0 },
		RightLowerLeg = { kneeX(s.kneeR), 0, 0, 0 },
		RightFoot = { ankleX(s.ankR), 0, 0, 0 },
		LeftUpperLeg = { swingX(s.hipL), 0, 0, 0 },
		LeftLowerLeg = { kneeX(s.kneeL), 0, 0, 0 },
		LeftFoot = { ankleX(s.ankL), 0, 0, 0 },
	}
end

-- Both arms stay forward. shoR/shoL are a few degrees of sway on top of DRAG_REACH_DEG.
local function dragJoints(s)
	local function arm(side, sway)
		local reach = DRAG_REACH_DEG + sway
		return {
			swingX(reach),
			side * 6, -- open the hands slightly outward in yaw
			side * 12, -- abduct
			0,
		}
	end
	local r = arm(1, s.shoR)
	local l = arm(-1, s.shoL)
	return {
		LowerTorso = { 0, 0, 0, s.bob },
		UpperTorso = { leanX(s.lean), s.yaw, s.roll, 0 },
		Head = { 8, -s.yaw * 0.5, 0, 0 },
		RightUpperArm = r,
		RightLowerArm = { 32, 0, 0, 0 }, -- slight elbow flexion, not locked straight
		RightHand = { -12, 0, -10, 0 }, -- wrists open, palms a little up
		LeftUpperArm = l,
		LeftLowerArm = { 32, 0, 0, 0 },
		LeftHand = { -12, 0, 10, 0 },
		RightUpperLeg = { swingX(s.hipR), 0, 0, 0 },
		RightLowerLeg = { kneeX(s.kneeR), 0, 0, 0 },
		RightFoot = { ankleX(s.ankR), 0, 0, 0 },
		LeftUpperLeg = { swingX(s.hipL), 0, 0, 0 },
		LeftLowerLeg = { kneeX(s.kneeL), 0, 0, 0 },
		LeftFoot = { ankleX(s.ankL), 0, 0, 0 },
	}
end

-- Hold. breath is 0 at the first and last key so the loop does not pop.
-- The 0.35s ease-in is the track fade in Play / DanAnimator, not a rest pose
-- at t=0 (that would replay every loop).
local function holdJoints(s)
	local b = s.breath
	local sho = ARM_FORWARD_DEG + 0.8 * b
	local elbow = 24 + 1.2 * b
	return {
		LowerTorso = { 0, 0, 0, 0 },
		UpperTorso = { leanX(12 - 1.0 * b), 0, 0, 0.015 * b },
		Head = { 10, 0, 0, 0 }, -- chin up against the lean so the face stays in frame
		-- 92 deg forward, ~18 deg out, slight outward yaw. Both arms Weight 1.
		RightUpperArm = { swingX(sho), 8, 18, 0 },
		RightLowerArm = { elbow, 0, 0, 0 },
		RightHand = { -14, 0, -14, 0 },
		LeftUpperArm = { swingX(sho), -8, -18, 0 },
		LeftLowerArm = { elbow, 0, 0, 0 },
		LeftHand = { -14, 0, 14, 0 },
		RightUpperLeg = { 0, 0, 0, 0 },
		RightLowerLeg = { kneeX(6), 0, 0, 0 },
		RightFoot = { 0, 0, 0, 0 },
		LeftUpperLeg = { 0, 0, 0, 0 },
		LeftLowerLeg = { kneeX(6), 0, 0, 0 },
		LeftFoot = { 0, 0, 0, 0 },
	}
end

local function idleJoints(s)
	-- subtle breath on the chest (UpperTorso), not the pelvis, so the feet stay
	return {
		LowerTorso = { 0, 0, 0, 0 },
		UpperTorso = { s.chest * LIMB_FORWARD_SIGN, s.yaw, s.roll, s.lift },
		Head = { s.neck, -s.yaw * 0.4, 0, 0 },
		RightUpperArm = { swingX(2), 0, 4 + s.sho, 0 },
		RightLowerArm = { 12, 0, 0, 0 },
		RightHand = { -4, 0, -4, 0 },
		LeftUpperArm = { swingX(2), 0, -(4 + s.sho), 0 },
		LeftLowerArm = { 12, 0, 0, 0 },
		LeftHand = { -4, 0, 4, 0 },
		RightUpperLeg = { 0, 0, 0, 0 },
		RightLowerLeg = { kneeX(4), 0, 0, 0 },
		RightFoot = { 0, 0, 0, 0 },
		LeftUpperLeg = { 0, 0, 0, 0 },
		LeftLowerLeg = { kneeX(4), 0, 0, 0 },
		LeftFoot = { 0, 0, 0, 0 },
	}
end

local function internIdleJoints(s)
	-- weight shift: roll > 0 leans onto the left leg, so the right knee softens
	local rightKnee = 4 + math.max(s.shift, 0) * 10
	local leftKnee = 4 + math.max(-s.shift, 0) * 10
	return {
		LowerTorso = { 0, 0, 0, 0 },
		UpperTorso = { s.chest * LIMB_FORWARD_SIGN, s.yaw, s.roll, s.lift },
		Head = { -2, s.neckY, -s.roll * 0.35, 0 },
		RightUpperArm = { swingX(4 + s.arm * 0.3), 0, 6, 0 },
		RightLowerArm = { 16, 0, 0, 0 },
		RightHand = { -4, 0, -5, 0 },
		LeftUpperArm = { swingX(4 - s.arm * 0.3), 0, -6, 0 },
		LeftLowerArm = { 16, 0, 0, 0 },
		LeftHand = { -4, 0, 5, 0 },
		RightUpperLeg = { 0, 0, 0, 0 },
		RightLowerLeg = { kneeX(rightKnee), 0, 0, 0 },
		RightFoot = { 0, 0, 0, 0 },
		LeftUpperLeg = { 0, 0, 0, 0 },
		LeftLowerLeg = { kneeX(leftKnee), 0, 0, 0 },
		LeftFoot = { 0, 0, 0, 0 },
	}
end

local function makeKeyframe(time, joints, easing)
	local kf = Instance.new("Keyframe")
	kf.Time = time
	local root = r15(joints, easing)
	root.Parent = kf
	return kf
end

local function makeSequence(name, priorityName, looped, easing, keyframes)
	local kfs = Instance.new("KeyframeSequence")
	kfs.Name = name
	kfs.Loop = looped
	kfs.Priority = PRIORITY[priorityName]
	for _, kf in keyframes do
		kf.Parent = kfs
	end
	return kfs
end

-- CLIPMETA lines are the authored summary. Build() prints the same numbers.
-- CLIPMETA	Idle	2.4	true	Idle	9
-- CLIPMETA	PatrolWalk	1.0	true	Movement	9
-- CLIPMETA	ChaseRun	0.55	true	Movement	9
-- CLIPMETA	OutstretchedHands	1.2	true	Action	9
-- CLIPMETA	InternIdle	2.0	true	Idle	9
-- CLIPMETA	InternChase	0.48	true	Movement	9
-- CLIPMETA	InternDrag	1.15	true	Action	9

local CLIPS = {}

-- Idle: one breath over 2.4s. chest>0 opens the chest back, lift is inhale rise.
-- CLIPMETA	Idle	2.4	true	Idle	9
CLIPS.Idle = {
	priority = "Idle",
	loop = true,
	fade = 0.2,
	easing = "Cubic",
	kind = "idle",
	keys = {
		{t=0, chest=0, yaw=0, roll=0, lift=0, sho=0, neck=0},
		{t=0.3, chest=1.1314, yaw=0.7071, roll=0.9899, lift=0.0177, sho=1.6971, neck=-0.5657},
		{t=0.6, chest=1.6, yaw=1, roll=1.4, lift=0.025, sho=2.4, neck=-0.8},
		{t=0.9, chest=1.1314, yaw=0.7071, roll=0.9899, lift=0.0177, sho=1.6971, neck=-0.5657},
		{t=1.2, chest=0, yaw=0, roll=0, lift=0, sho=0, neck=0},
		{t=1.5, chest=-1.1314, yaw=-0.7071, roll=-0.9899, lift=0, sho=-1.6971, neck=0.5657},
		{t=1.8, chest=-1.6, yaw=-1, roll=-1.4, lift=0, sho=-2.4, neck=0.8},
		{t=2.1, chest=-1.1314, yaw=-0.7071, roll=-0.9899, lift=0, sho=-1.6971, neck=0.5657},
		{t=2.4, chest=0, yaw=0, roll=0, lift=0, sho=0, neck=0},
	},
}

-- Patrol walk, 1.0s, opposite arm and leg.
-- hip>0 that leg is forward. knee is bend amount. ank>0 is toes up, ank<0 is toe-point.
-- sho>0 that arm is forward (opposite the same-side leg). lean is chest-forward degrees.
-- CLIPMETA	PatrolWalk	1.0	true	Movement	9
CLIPS.PatrolWalk = {
	priority = "Movement",
	loop = true,
	fade = 0.18,
	easing = "Cubic",
	kind = "loco",
	armOut = 6,
	neckX = 3,
	elbowBackBase = 18,
	elbowBackScale = 0.42,
	elbowFwdBase = 14,
	elbowFwdScale = 0.10,
	keys = {
		{t=0, hipR=28, kneeR=10, ankR=14, hipL=-28, kneeL=8, ankL=-16, shoR=-24, shoL=22, yaw=-6, lean=4, roll=-2, bob=0.02},
		{t=0.125, hipR=18, kneeR=16, ankR=4, hipL=-12, kneeL=42, ankL=-4, shoR=-14, shoL=12, yaw=-3, lean=3, roll=-1, bob=0.07},
		{t=0.25, hipR=0, kneeR=22, ankR=-8, hipL=0, kneeL=58, ankL=10, shoR=0, shoL=0, yaw=0, lean=3, roll=0, bob=0.11},
		{t=0.375, hipR=-18, kneeR=12, ankR=-14, hipL=16, kneeL=20, ankL=6, shoR=14, shoL=-12, yaw=4, lean=4, roll=1, bob=0.06},
		{t=0.5, hipR=-28, kneeR=8, ankR=-16, hipL=28, kneeL=10, ankL=14, shoR=22, shoL=-24, yaw=6, lean=4, roll=2, bob=0.02},
		{t=0.625, hipR=-12, kneeR=42, ankR=-4, hipL=18, kneeL=16, ankL=4, shoR=12, shoL=-14, yaw=3, lean=3, roll=1, bob=0.07},
		{t=0.75, hipR=0, kneeR=58, ankR=10, hipL=0, kneeL=22, ankL=-8, shoR=0, shoL=0, yaw=0, lean=3, roll=0, bob=0.11},
		{t=0.875, hipR=16, kneeR=20, ankR=6, hipL=-18, kneeL=12, ankL=-14, shoR=-12, shoL=14, yaw=-4, lean=4, roll=-1, bob=0.06},
		{t=1, hipR=28, kneeR=10, ankR=14, hipL=-28, kneeL=8, ankL=-16, shoR=-24, shoL=22, yaw=-6, lean=4, roll=-2, bob=0.02},
	},
}

-- Chase run, 0.55s. Bigger stride, harder arm pump, more forward lean.
-- CLIPMETA	ChaseRun	0.55	true	Movement	9
CLIPS.ChaseRun = {
	priority = "Movement",
	loop = true,
	fade = 0.16,
	easing = "Cubic",
	kind = "loco",
	armOut = 8,
	neckX = 12, -- levels the head against the forward lean
	elbowBackBase = 22,
	elbowBackScale = 0.48,
	elbowFwdBase = 16,
	elbowFwdScale = 0.12,
	keys = {
		{t=0, hipR=44, kneeR=14, ankR=18, hipL=-42, kneeL=12, ankL=-22, shoR=-40, shoL=36, yaw=-8, lean=16, roll=-3, bob=0.03},
		{t=0.0688, hipR=30, kneeR=22, ankR=6, hipL=-18, kneeL=62, ankL=-4, shoR=-24, shoL=20, yaw=-4, lean=15, roll=-2, bob=0.09},
		{t=0.1375, hipR=0, kneeR=28, ankR=-12, hipL=6, kneeL=78, ankL=16, shoR=0, shoL=2, yaw=0, lean=14, roll=0, bob=0.16},
		{t=0.2063, hipR=-30, kneeR=16, ankR=-20, hipL=26, kneeL=30, ankL=8, shoR=24, shoL=-22, yaw=5, lean=15, roll=2, bob=0.08},
		{t=0.275, hipR=-42, kneeR=12, ankR=-22, hipL=44, kneeL=14, ankL=18, shoR=36, shoL=-40, yaw=8, lean=16, roll=3, bob=0.03},
		{t=0.3438, hipR=-18, kneeR=62, ankR=-4, hipL=30, kneeL=22, ankL=6, shoR=20, shoL=-24, yaw=4, lean=15, roll=2, bob=0.09},
		{t=0.4125, hipR=6, kneeR=78, ankR=16, hipL=0, kneeL=28, ankL=-12, shoR=2, shoL=0, yaw=0, lean=14, roll=0, bob=0.16},
		{t=0.4813, hipR=26, kneeR=30, ankR=8, hipL=-30, kneeL=16, ankL=-20, shoR=-22, shoL=24, yaw=-5, lean=15, roll=-2, bob=0.08},
		{t=0.55, hipR=44, kneeR=14, ankR=18, hipL=-42, kneeL=12, ankL=-22, shoR=-40, shoL=36, yaw=-8, lean=16, roll=-3, bob=0.03},
	},
}

-- Outstretched hands. Looped hold so the catch beat does not pop back to rest.
-- Shoulders sit near +92 deg X (forward) and 18 deg out. Both arms weighted.
-- Ease in is the 0.35s fade, then this loop holds.
-- CLIPMETA	OutstretchedHands	1.2	true	Action	9
CLIPS.OutstretchedHands = {
	priority = "Action",
	loop = true,
	fade = 0.35,
	easing = "Cubic",
	kind = "hold",
	keys = {
		{t=0, breath=0},
		{t=0.15, breath=0.7071},
		{t=0.3, breath=1},
		{t=0.45, breath=0.7071},
		{t=0.6, breath=0},
		{t=0.75, breath=-0.7071},
		{t=0.9, breath=-1},
		{t=1.05, breath=-0.7071},
		{t=1.2, breath=0},
	},
}

-- Intern mill: a little faster than Dan's idle, looks around, shifts weight.
-- CLIPMETA	InternIdle	2.0	true	Idle	9
CLIPS.InternIdle = {
	priority = "Idle",
	loop = true,
	fade = 0.16,
	easing = "Cubic",
	kind = "iidle",
	keys = {
		{t=0, chest=0, yaw=0, roll=0, lift=0, neckY=0, arm=0, shift=0},
		{t=0.25, chest=0.8, yaw=2.1213, roll=3.5355, lift=0.015, neckY=5.6569, arm=3.5355, shift=0.7071},
		{t=0.5, chest=0, yaw=3, roll=5, lift=0, neckY=8, arm=5, shift=1},
		{t=0.75, chest=-0.8, yaw=2.1213, roll=3.5355, lift=0.015, neckY=5.6569, arm=3.5355, shift=0.7071},
		{t=1, chest=0, yaw=0, roll=0, lift=0, neckY=0, arm=0, shift=0},
		{t=1.25, chest=0.8, yaw=-2.1213, roll=-3.5355, lift=0.015, neckY=-5.6569, arm=-3.5355, shift=-0.7071},
		{t=1.5, chest=0, yaw=-3, roll=-5, lift=0, neckY=-8, arm=-5, shift=-1},
		{t=1.75, chest=-0.8, yaw=-2.1213, roll=-3.5355, lift=0.015, neckY=-5.6569, arm=-3.5355, shift=-0.7071},
		{t=2, chest=0, yaw=0, roll=0, lift=0, neckY=0, arm=0, shift=0},
	},
}

-- Intern chase. Shorter cycle than Dan's run, arms pump a bit harder.
-- CLIPMETA	InternChase	0.48	true	Movement	9
CLIPS.InternChase = {
	priority = "Movement",
	loop = true,
	fade = 0.14,
	easing = "Cubic",
	kind = "loco",
	armOut = 7,
	neckX = 10,
	elbowBackBase = 20,
	elbowBackScale = 0.50,
	elbowFwdBase = 14,
	elbowFwdScale = 0.14,
	keys = {
		{t=0, hipR=40, kneeR=16, ankR=16, hipL=-38, kneeL=14, ankL=-20, shoR=-44, shoL=40, yaw=-10, lean=12, roll=-4, bob=0.02},
		{t=0.06, hipR=26, kneeR=24, ankR=4, hipL=-14, kneeL=64, ankL=-2, shoR=-26, shoL=22, yaw=-5, lean=11, roll=-2, bob=0.07},
		{t=0.12, hipR=0, kneeR=30, ankR=-12, hipL=8, kneeL=74, ankL=14, shoR=2, shoL=0, yaw=0, lean=10, roll=0, bob=0.12},
		{t=0.18, hipR=-26, kneeR=18, ankR=-18, hipL=24, kneeL=28, ankL=6, shoR=26, shoL=-24, yaw=6, lean=11, roll=2, bob=0.06},
		{t=0.24, hipR=-38, kneeR=14, ankR=-20, hipL=40, kneeL=16, ankL=16, shoR=40, shoL=-44, yaw=10, lean=12, roll=4, bob=0.02},
		{t=0.3, hipR=-14, kneeR=64, ankR=-2, hipL=26, kneeL=24, ankL=4, shoR=22, shoL=-26, yaw=5, lean=11, roll=2, bob=0.07},
		{t=0.36, hipR=8, kneeR=74, ankR=14, hipL=0, kneeL=30, ankL=-12, shoR=0, shoL=2, yaw=0, lean=10, roll=0, bob=0.12},
		{t=0.42, hipR=24, kneeR=28, ankR=6, hipL=-26, kneeL=18, ankL=-18, shoR=-24, shoL=26, yaw=-6, lean=11, roll=-2, bob=0.06},
		{t=0.48, hipR=40, kneeR=16, ankR=16, hipL=-38, kneeL=14, ankL=-20, shoR=-44, shoL=40, yaw=-10, lean=12, roll=-4, bob=0.02},
	},
}

-- Intern escort. Slow walk, both arms reaching forward the whole cycle.
-- shoR/shoL are sway on top of DRAG_REACH_DEG, so the arms never drop.
-- CLIPMETA	InternDrag	1.15	true	Action	9
CLIPS.InternDrag = {
	priority = "Action",
	loop = true,
	fade = 0.2,
	easing = "Cubic",
	kind = "drag",
	keys = {
		{t=0, hipR=22, kneeR=8, ankR=10, hipL=-20, kneeL=6, ankL=-12, shoR=-4, shoL=5, yaw=-4, lean=10, roll=-1, bob=0.01},
		{t=0.1437, hipR=14, kneeR=12, ankR=2, hipL=-8, kneeL=36, ankL=-2, shoR=-2, shoL=3, yaw=-2, lean=9, roll=0, bob=0.04},
		{t=0.2875, hipR=0, kneeR=16, ankR=-6, hipL=2, kneeL=48, ankL=8, shoR=0, shoL=0, yaw=0, lean=8, roll=0, bob=0.06},
		{t=0.4312, hipR=-14, kneeR=10, ankR=-12, hipL=12, kneeL=18, ankL=4, shoR=3, shoL=-2, yaw=2, lean=9, roll=1, bob=0.03},
		{t=0.575, hipR=-20, kneeR=6, ankR=-12, hipL=22, kneeL=8, ankL=10, shoR=5, shoL=-4, yaw=4, lean=10, roll=1, bob=0.01},
		{t=0.7188, hipR=-8, kneeR=36, ankR=-2, hipL=14, kneeL=12, ankL=2, shoR=3, shoL=-2, yaw=2, lean=9, roll=0, bob=0.04},
		{t=0.8625, hipR=2, kneeR=48, ankR=8, hipL=0, kneeL=16, ankL=-6, shoR=0, shoL=0, yaw=0, lean=8, roll=0, bob=0.06},
		{t=1.0062, hipR=12, kneeR=18, ankR=4, hipL=-14, kneeL=10, ankL=-12, shoR=-2, shoL=3, yaw=-2, lean=9, roll=-1, bob=0.03},
		{t=1.15, hipR=22, kneeR=8, ankR=10, hipL=-20, kneeL=6, ankL=-12, shoR=-4, shoL=5, yaw=-4, lean=10, roll=-1, bob=0.01},
	},
}

DanAnimations.Order = {
	"Idle",
	"PatrolWalk",
	"ChaseRun",
	"OutstretchedHands",
	"InternIdle",
	"InternChase",
	"InternDrag",
}

local R15_PARTS = {
	HumanoidRootPart = true,
	LowerTorso = true,
	UpperTorso = true,
	Head = true,
	LeftUpperArm = true,
	LeftLowerArm = true,
	LeftHand = true,
	RightUpperArm = true,
	RightLowerArm = true,
	RightHand = true,
	LeftUpperLeg = true,
	LeftLowerLeg = true,
	LeftFoot = true,
	RightUpperLeg = true,
	RightLowerLeg = true,
	RightFoot = true,
}

-- part name -> Motor6D that Transform is applied to
DanAnimations.PartToMotor = {
	LowerTorso = "Root",
	UpperTorso = "Waist",
	Head = "Neck",
	LeftUpperArm = "LeftShoulder",
	LeftLowerArm = "LeftElbow",
	LeftHand = "LeftWrist",
	RightUpperArm = "RightShoulder",
	RightLowerArm = "RightElbow",
	RightHand = "RightWrist",
	LeftUpperLeg = "LeftHip",
	LeftLowerLeg = "LeftKnee",
	LeftFoot = "LeftAnkle",
	RightUpperLeg = "RightHip",
	RightLowerLeg = "RightKnee",
	RightFoot = "RightAnkle",
}

local function jointsFor(clip, sample)
	if clip.kind == "loco" then
		return locomotionJoints(sample, clip)
	elseif clip.kind == "drag" then
		return dragJoints(sample)
	elseif clip.kind == "hold" then
		return holdJoints(sample)
	elseif clip.kind == "idle" then
		return idleJoints(sample)
	elseif clip.kind == "iidle" then
		return internIdleJoints(sample)
	end
	error("Unknown clip kind " .. tostring(clip.kind))
end

local function validateTree(inst, seen)
	if inst:IsA("Pose") then
		if not R15_PARTS[inst.Name] then
			error("[DanAnimations] Pose '" .. inst.Name .. "' is not an R15 part name")
		end
		seen[inst.Name] = true
	end
	for _, child in inst:GetChildren() do
		validateTree(child, seen)
	end
end

local builtFolder = nil
local sequences = {}
local idCache = {}
local animObjects = {}
local trackState = {} -- [Humanoid] = { tracks = {}, current = nil }

local function describeList()
	local list = {}
	for _, name in DanAnimations.Order do
		local clip = CLIPS[name]
		list[#list + 1] = {
			Name = name,
			Duration = clip.keys[#clip.keys].t,
			Loop = clip.loop,
			Priority = clip.priority,
			Keyframes = #clip.keys,
			Fade = clip.fade,
		}
	end
	return list
end

function DanAnimations.Describe()
	return describeList()
end

function DanAnimations.Build(parent)
	if builtFolder and builtFolder.Parent then
		return builtFolder
	end

	local shared = parent
	if not shared then
		shared = ReplicatedStorage:FindFirstChild("20HoursDan")
		if not shared then
			shared = Instance.new("Folder")
			shared.Name = "20HoursDan"
			shared.Parent = ReplicatedStorage
		end
	end

	local folder = shared:FindFirstChild("KeyframeSequences")
	if folder then
		folder:ClearAllChildren()
	else
		folder = Instance.new("Folder")
		folder.Name = "KeyframeSequences"
		folder.Parent = shared
	end

	table.clear(sequences)

	for _, name in DanAnimations.Order do
		local clip = CLIPS[name]
		local easing = EASING[clip.easing] or Enum.PoseEasingStyle.Cubic
		local frames = {}
		for _, sample in clip.keys do
			local joints = jointsFor(clip, sample)
			frames[#frames + 1] = makeKeyframe(sample.t, joints, easing)
		end
		local kfs = makeSequence(name, clip.priority, clip.loop, easing, frames)
		local seen = {}
		validateTree(kfs, seen)
		-- every body part except we always include all 16 names
		for partName in R15_PARTS do
			if not seen[partName] then
				error("[DanAnimations] " .. name .. " is missing pose " .. partName)
			end
		end
		kfs.Parent = folder
		sequences[name] = kfs
	end

	builtFolder = folder

	print("[DanAnimations] KeyframeSequences under " .. folder:GetFullName())
	for _, info in describeList() do
		print(string.format(
			"[DanAnimations] %-18s %4.2fs  loop=%-5s  %-8s  keys=%d",
			info.Name,
			info.Duration,
			tostring(info.Loop),
			info.Priority,
			info.Keyframes
		))
	end

	return folder
end

local function stateFor(humanoid)
	local state = trackState[humanoid]
	if state then
		return state
	end
	state = { tracks = {}, current = nil }
	trackState[humanoid] = state
	humanoid.Destroying:Connect(function()
		trackState[humanoid] = nil
	end)
	return state
end

local function animationIdFor(name)
	if idCache[name] then
		return idCache[name]
	end
	local published = DanAnimations.PublishedIds[name]
	if type(published) == "string" and published ~= "" then
		idCache[name] = published
		return published
	end
	local kfs = sequences[name]
	if not kfs then
		DanAnimations.Build()
		kfs = sequences[name]
	end
	local id = KeyframeSequenceProvider:RegisterKeyframeSequence(kfs)
	idCache[name] = id
	return id
end

local function loadTrack(humanoid, name)
	local state = stateFor(humanoid)
	local existing = state.tracks[name]
	if existing then
		return existing
	end
	local anim = animObjects[name]
	if not anim then
		anim = Instance.new("Animation")
		anim.Name = name
		anim.AnimationId = animationIdFor(name)
		animObjects[name] = anim
	end
	local track = nil
	local ok, result = pcall(function()
		return humanoid:LoadAnimation(anim)
	end)
	if ok then
		track = result
	else
		local animator = humanoid:FindFirstChildOfClass("Animator")
		if not animator then
			animator = Instance.new("Animator")
			animator.Parent = humanoid
		end
		track = animator:LoadAnimation(anim)
	end
	local clip = CLIPS[name]
	track.Priority = PRIORITY[clip.priority]
	track.Looped = clip.loop
	state.tracks[name] = track
	return track
end

--[[
	Play name on humanoid. Crossfades out any other clip this module started
	on that humanoid. fadeTime defaults to the clip's authored fade
	(0.35 for OutstretchedHands, ~0.16-0.2 otherwise).
	Calling Play again with the same name does not restart the cycle.
]]
function DanAnimations.Play(humanoid, name, fadeTime)
	if not CLIPS[name] then
		error("[DanAnimations] Unknown clip '" .. tostring(name) .. "'")
	end
	if not sequences[name] then
		DanAnimations.Build()
	end
	local clip = CLIPS[name]
	local fade = fadeTime
	if fade == nil then
		fade = clip.fade or 0.18
	end
	local state = stateFor(humanoid)
	local track = loadTrack(humanoid, name)
	if state.current == name and track.IsPlaying then
		return track
	end
	for otherName, other in state.tracks do
		if otherName ~= name and other.IsPlaying then
			other:Stop(fade)
		end
	end
	track.Priority = PRIORITY[clip.priority]
	track.Looped = clip.loop
	track:Play(fade, 1, 1)
	state.current = name
	return track
end

function DanAnimations.Stop(humanoid, fadeTime)
	local state = trackState[humanoid]
	if not state then
		return
	end
	local fade = fadeTime or 0.18
	for _, track in state.tracks do
		if track.IsPlaying then
			track:Stop(fade)
		end
	end
	state.current = nil
end

return DanAnimations
