--[[
	ModuleScript: Vision
	FOV + optional line-of-sight checks for Dan / Interns.
]]

local Config = require(script.Parent:WaitForChild("Config"))

local Vision = {}

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

function Vision.DisableJump(humanoid: Humanoid)
	humanoid.JumpPower = 0
	humanoid.JumpHeight = 0
	humanoid:SetStateEnabled(Enum.HumanoidStateType.Jumping, false)
	humanoid:SetStateEnabled(Enum.HumanoidStateType.Climbing, false)
end

--[[
	Can the observer "see" the target?
	- within maxDist
	- inside horizontal FOV cone (Config.ViewAngleDegrees from LookVector)
	- optional raycast LOS to target character
]]
function Vision.CanSee(observerRoot: BasePart, targetRoot: BasePart, maxDist: number, alreadyAggro: boolean?): boolean
	local to = targetRoot.Position - observerRoot.Position
	local dist = to.Magnitude
	if dist > maxDist then
		return false
	end

	-- Once aggro'd, only distance matters for keeping chase (still optional LOS)
	if not alreadyAggro then
		local look = flat(observerRoot.CFrame.LookVector)
		local dir = flat(to)
		if look.Magnitude < 0.05 or dir.Magnitude < 0.05 then
			return dist <= 3 -- basically on top of them
		end
		look = look.Unit
		dir = dir.Unit
		local dot = look:Dot(dir)
		local cosHalf = math.cos(math.rad(Config.ViewAngleDegrees))
		if dot < cosHalf then
			return false
		end
	end

	if Config.RequireLineOfSight then
		local origin = observerRoot.Position + Vector3.new(0, Config.EyeHeight or 1.5, 0)
		local targetPos = targetRoot.Position + Vector3.new(0, 1.5, 0)
		local delta = targetPos - origin
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		local ignore = { observerRoot.Parent }
		if targetRoot.Parent then
			-- include nothing else; we want to hit the character
		end
		params.FilterDescendantsInstances = ignore
		local hit = workspace:Raycast(origin, delta, params)
		if hit then
			local model = hit.Instance:FindFirstAncestorOfClass("Model")
			if model ~= targetRoot.Parent then
				return false
			end
		end
	end

	return true
end

function Vision.SpotRange(): number
	return Config.DetectRadius
end

function Vision.ChaseRange(): number
	return Config.ChasePersistRadius or 30
end

return Vision
