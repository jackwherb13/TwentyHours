--[[
	DanGround (Script) -> ServerScriptService

	DAN ONLY. Keeps Dan on the ground: no jumping, no climbing.
	Applies to Workspace.Dan (or Config.Workspace.DanModel) only.
	Jay is NOT in TARGETS and is never touched.
	Player characters are never touched.

	Per Humanoid:
	  JumpPower = 0, JumpHeight = 0, MaxSlopeAngle = 35
	  Jumping and Climbing states disabled
	  Jump requests cancelled; Jumping/Climbing forced to Running/Freefall
	Also, on Dan only: child Script/LocalScript named "Animate" is disabled
	(not destroyed) so stock walk does not blend with DanAnimator clips.

	Does not change WalkSpeed, attacks, AI, Jay, or any other Humanoid state.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local MAX_SLOPE = 35
local FORCE_SERVER_OWNERSHIP = true

local danName = "Dan"
for _, folderName in { "JayModules", "20HoursDan" } do
	local folder = ReplicatedStorage:FindFirstChild(folderName)
	local configModule = folder and folder:FindFirstChild("Config")
	if configModule and configModule:IsA("ModuleScript") then
		local ok, cfg = pcall(require, configModule)
		if ok and type(cfg) == "table" and type(cfg.Workspace) == "table" and type(cfg.Workspace.DanModel) == "string" then
			danName = cfg.Workspace.DanModel
			break
		end
	end
end
-- NEVER target Jay
if danName == "Jay" then
	warn("[DanGround] Config.Workspace.DanModel is 'Jay'; ignoring and using 'Dan'.")
	danName = "Dan"
end

-- DAN ONLY — Jay removed from TARGETS entirely
local TARGETS = { [danName] = true }

local locked: { [Humanoid]: boolean } = setmetatable({}, { __mode = "k" }) :: any

local function disableAnimate(model: Model)
	for _, c in model:GetChildren() do
		if c.Name == "Animate" and c:IsA("BaseScript") then
			pcall(function()
				(c :: any).Enabled = false
			end)
			pcall(function()
				(c :: any).Disabled = true
			end)
		end
	end
end

local function settle(hum: Humanoid)
	if hum.FloorMaterial == Enum.Material.Air then
		hum:ChangeState(Enum.HumanoidStateType.Freefall)
	else
		hum:ChangeState(Enum.HumanoidStateType.Running)
	end
end

local function lockHumanoid(model: Model, hum: Humanoid)
	if locked[hum] then
		return
	end
	locked[hum] = true

	local function apply()
		if hum.JumpPower ~= 0 then hum.JumpPower = 0 end
		if hum.JumpHeight ~= 0 then hum.JumpHeight = 0 end
		if hum.MaxSlopeAngle ~= MAX_SLOPE then hum.MaxSlopeAngle = MAX_SLOPE end
		hum:SetStateEnabled(Enum.HumanoidStateType.Jumping, false)
		hum:SetStateEnabled(Enum.HumanoidStateType.Climbing, false)
	end
	apply()

	hum:GetPropertyChangedSignal("JumpPower"):Connect(apply)
	hum:GetPropertyChangedSignal("JumpHeight"):Connect(apply)
	hum:GetPropertyChangedSignal("MaxSlopeAngle"):Connect(apply)
	hum:GetPropertyChangedSignal("Jump"):Connect(function()
		if hum.Jump then
			hum.Jump = false
		end
	end)
	hum.StateChanged:Connect(function(_, new)
		if new == Enum.HumanoidStateType.Jumping or new == Enum.HumanoidStateType.Climbing then
			hum.Jump = false
			settle(hum)
		end
	end)

	if FORCE_SERVER_OWNERSHIP then
		local hrp = model:FindFirstChild("HumanoidRootPart")
		if hrp and hrp:IsA("BasePart") and not hrp.Anchored then
			pcall(function()
				if hrp:CanSetNetworkOwnership() then
					hrp:SetNetworkOwner(nil)
				end
			end)
		end
	end

	print("[DanGround] Ground-locked " .. model:GetFullName())
end

local function consider(inst: Instance)
	if not inst:IsA("Model") or not TARGETS[inst.Name] then
		return
	end
	-- Explicit Jay guard
	if inst.Name == "Jay" then
		return
	end
	if Players:GetPlayerFromCharacter(inst) then
		return
	end
	task.spawn(function()
		local hum = inst:FindFirstChildOfClass("Humanoid")
		if not hum then
			local t = 0
			while not hum and inst.Parent and t < 30 do
				t += task.wait(0.25)
				hum = inst:FindFirstChildOfClass("Humanoid")
			end
		end
		if not hum or not inst.Parent then
			return
		end
		task.wait(0.1)
		if inst.Name == danName then
			disableAnimate(inst)
			inst.ChildAdded:Connect(function(c)
				if c.Name == "Animate" then
					task.defer(disableAnimate, inst)
				end
			end)
		end
		lockHumanoid(inst, hum)
	end)
end

for _, child in Workspace:GetChildren() do
	consider(child)
end
Workspace.ChildAdded:Connect(consider)

print("[DanGround] Watching Workspace." .. danName .. " ONLY (no Jay). No jump, no climb, MaxSlopeAngle " .. MAX_SLOPE .. ".")
