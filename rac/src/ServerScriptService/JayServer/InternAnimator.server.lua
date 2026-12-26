--[[
	Script: InternAnimator
	Place in: ServerScriptService.20HoursDan.InternAnimator

	NEW script. Does not edit InternSystem.

	Watches Workspace models named Intern_* (InternSystem already names them
	that way) or with attribute IsIntern = true.

	Clip choice, first match wins:
	  - attribute InternPose == "Chase" | "Drag" | "Idle"  (optional override)
	  - attribute HasCaughtPlayer == true                  (InternSystem already
	    sets this on escort)                               -> InternDrag
	  - moving                                             -> InternChase
	  - still for ~0.3s                                    -> InternIdle

	Uses the same DanAnimations module as Dan. Clips are a bit snappier.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage:WaitForChild("JayModules")
local DanAnimations = require(Shared:WaitForChild("DanAnimations"))

local STILL_TIME = 0.3
local MOVE_DIR = 0.05
local MOVE_SPEED = 1.25

local POSE_TO_CLIP = {
	Chase = "InternChase",
	Drag = "InternDrag",
	Idle = "InternIdle",
}

DanAnimations.Build()

local function isIntern(inst: Instance): boolean
	if not inst:IsA("Model") then
		return false
	end
	if inst:GetAttribute("IsIntern") == true then
		return true
	end
	return string.sub(inst.Name, 1, 7) == "Intern_"
end

local function isMoving(model: Model, humanoid: Humanoid): boolean
	if humanoid.MoveDirection.Magnitude > MOVE_DIR then
		return true
	end
	local root = model:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") then
		return false
	end
	local v = root.AssemblyLinearVelocity
	return Vector3.new(v.X, 0, v.Z).Magnitude > MOVE_SPEED
end

local function desired(model: Model, humanoid: Humanoid, stillFor: number): string
	local override = model:GetAttribute("InternPose")
	if type(override) == "string" and POSE_TO_CLIP[override] then
		return POSE_TO_CLIP[override]
	end
	if model:GetAttribute("HasCaughtPlayer") == true then
		return "InternDrag"
	end
	if stillFor < STILL_TIME then
		return "InternChase"
	end
	return "InternIdle"
end

local watching = {}
local warnedRig = false

local function watch(model: Model)
	if watching[model] then
		return
	end
	watching[model] = true
	task.spawn(function()
		local humanoid = model:WaitForChild("Humanoid", 10)
		if not humanoid or not humanoid:IsA("Humanoid") or not model.Parent then
			watching[model] = nil
			return
		end
		if not model:FindFirstChild("UpperTorso") and not warnedRig then
			warnedRig = true
			warn("[InternAnimator] " .. model.Name .. " has no UpperTorso. Intern clips are R15.")
		end

		local current: string? = nil
		local stillFor = STILL_TIME
		if isMoving(model, humanoid) then
			stillFor = 0
		end
		local function apply()
			if not model.Parent or not humanoid.Parent then
				return
			end
			local name = desired(model, humanoid, stillFor)
			if name == current then
				return
			end
			current = name
			DanAnimations.Play(humanoid, name)
		end

		model:GetAttributeChangedSignal("InternPose"):Connect(apply)
		model:GetAttributeChangedSignal("HasCaughtPlayer"):Connect(apply)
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

		DanAnimations.Stop(humanoid, 0.12)
		watching[model] = nil
	end)
end

local function consider(inst: Instance)
	if not inst:IsA("Model") then
		return
	end
	if isIntern(inst) then
		watch(inst)
	end
end

local function hook(inst: Instance)
	if not inst:IsA("Model") then
		return
	end
	consider(inst)
	inst:GetAttributeChangedSignal("IsIntern"):Connect(function()
		consider(inst)
	end)
	inst:GetPropertyChangedSignal("Name"):Connect(function()
		consider(inst)
	end)
end

for _, child in Workspace:GetChildren() do
	hook(child)
end

Workspace.ChildAdded:Connect(hook)

print("[InternAnimator] Watching Intern_* (and IsIntern). InternSystem is unchanged.")
