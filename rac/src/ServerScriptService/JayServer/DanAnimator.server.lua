-- DanAI owns both authored and stock rigs through AnimUtil. Do not run two animation controllers.
local group = game:GetService("ServerScriptService"):FindFirstChild("20HoursDan")
local driver = group and group:FindFirstChild("DanAI")
if driver and driver:IsA("Script") and driver.Enabled then return end
local existing = workspace:WaitForChild("Dan",60)
if not existing or existing:FindFirstChild("DanAuthoredRig") then return end
--[[
	Script: DanAnimator
	Place in: ServerScriptService.20HoursDan.DanAnimator

	NEW script. Standalone fallback when DanAI is absent.

	Drives Workspace.Dan (or Config.Workspace.DanModel, read-only) from:
	  - attribute DanPose == "OutstretchedHands"  (Action, holds, does not walk)
	  - else moving and WalkSpeed > 19           -> ChaseRun
	  - else moving and WalkSpeed <= 19          -> PatrolWalk
	  - else still                               -> Idle

	Existing DanAI already sets WalkSpeed to 17 (patrol) and 23 (chase), so
	those clips follow it with no edits to DanAI.

	Also listens to the bindables DanAI already uses:
	  EscortArriveNearDan -> sets DanPose to OutstretchedHands
	  EndEscortFocus      -> clears it
	A missed EndEscortFocus clears itself after 8s. Setting DanPose yourself
	still works; this script does not require DanAI to know about it.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("JayModules")
local DanAnimations = require(Shared:WaitForChild("DanAnimations"))

local RUN_ABOVE = 19
local STILL_TIME = 0.6 -- (was 0.3) no Idle flicker on brief pauses
local MOVE_DIR = 0.05
local MOVE_SPEED = 1.25
local HANDS_TIMEOUT = 8

local danName = "Dan"
do
	local configModule = Shared:FindFirstChild("Config")
	if configModule and configModule:IsA("ModuleScript") then
		local ok, cfg = pcall(require, configModule)
		if ok and type(cfg) == "table" and type(cfg.Workspace) == "table" and type(cfg.Workspace.DanModel) == "string" then
			danName = cfg.Workspace.DanModel
		end
	end
end

DanAnimations.Build()

local currentDan: Model? = nil
local handsToken = 0
local warnedRig = false

local handsWanted = false

local function applyHandsTo(model: Model?)
	if not model or not model.Parent then
		return
	end
	if handsWanted then
		if model:GetAttribute("DanPose") ~= "OutstretchedHands" then
			model:SetAttribute("DanPose", "OutstretchedHands")
		end
	elseif model:GetAttribute("DanPose") == "OutstretchedHands" then
		model:SetAttribute("DanPose", nil)
	end
end

local function setHands(on: boolean)
	handsWanted = on
	handsToken += 1
	local token = handsToken
	applyHandsTo(currentDan)
	if not on then
		return
	end
	task.delay(HANDS_TIMEOUT, function()
		if token ~= handsToken then
			return
		end
		handsWanted = false
		applyHandsTo(currentDan)
	end)
end

task.spawn(function()
	local arrive = Shared:WaitForChild("EscortArriveNearDan", 30)
	local done = Shared:WaitForChild("EndEscortFocus", 30)
	if not arrive or not done then
		warn("[DanAnimator] Escort bindables not found. OutstretchedHands still plays if DanPose is set.")
		return
	end
	arrive.Event:Connect(function()
		setHands(true)
	end)
	done.Event:Connect(function()
		setHands(false)
	end)
end)

local function isMoving(model: Model, humanoid: Humanoid): boolean
	-- Real ground speed only: MoveDirection stays on while he pushes against
	-- something, which looked like walking in place.
	local root = model:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") then
		return false
	end
	local v = root.AssemblyLinearVelocity
	return Vector3.new(v.X, 0, v.Z).Magnitude > MOVE_SPEED
end

local function desired(model: Model, humanoid: Humanoid, stillFor: number): string
	if model:GetAttribute("DanPose") == "OutstretchedHands" then
		return "OutstretchedHands"
	end
	if stillFor < STILL_TIME then
		if humanoid.WalkSpeed > RUN_ABOVE then
			return "ChaseRun"
		end
		return "PatrolWalk"
	end
	return "Idle"
end

local function bind(model: Model)
	local humanoid = model:WaitForChild("Humanoid", 30)
	if not humanoid or not humanoid:IsA("Humanoid") then
		return
	end
	model:WaitForChild("HumanoidRootPart", 30)
	if not model:FindFirstChild("UpperTorso") and not warnedRig then
		warnedRig = true
		warn("[DanAnimator] " .. model.Name .. " has no UpperTorso. These clips need an R15 rig, not R6.")
	end

	currentDan = model
	applyHandsTo(model)
	local current: string? = nil
	local stillFor = STILL_TIME
	if isMoving(model, humanoid) then
		stillFor = 0
	end
	local alive = true

	local function apply()
		if not alive or not model.Parent or not humanoid.Parent then
			return
		end
		local name = desired(model, humanoid, stillFor)
		if name == current then
			return
		end
		local prev = current
		current = name
		DanAnimations.Play(humanoid, name)
		print("[DanAnimator]", prev, "->", name)
	end

	model:GetAttributeChangedSignal("DanPose"):Connect(apply)
	apply()

	while model.Parent and humanoid.Parent do
		local dt = task.wait(0.1)
		if isMoving(model, humanoid) then
			stillFor = 0
		else
			stillFor += dt
		end
		apply()
	end

	alive = false
	DanAnimations.Stop(humanoid, 0.15)
	if currentDan == model then
		currentDan = nil
	end
end

print("[DanAnimator] Watching Workspace." .. danName .. ". DanAI is unchanged.")

while true do
	local model = Workspace:WaitForChild(danName)
	if model:IsA("Model") then
		bind(model)
	end
	if model.Parent then
		model.AncestryChanged:Wait()
	end
	task.wait(0.5)
end
