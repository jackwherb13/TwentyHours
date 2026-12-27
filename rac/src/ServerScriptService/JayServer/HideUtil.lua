-- ModuleScript: ServerScriptService/JayServer/HideUtil
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Config = require(ReplicatedStorage:WaitForChild("JayModules"):WaitForChild("Config"))

local HideUtil = {}

local function asSpot(inst, kind)
	local part = inst:IsA("BasePart") and inst or inst:FindFirstChildWhichIsA("BasePart", true)
	if not part then return nil end
	return { Instance = inst, Kind = kind, Part = part }
end

function HideUtil.getHideSpots()
	local spots = {}
	for _, inst in ipairs(CollectionService:GetTagged(Config.Tags.Locker)) do
		local s = asSpot(inst, "Locker")
		if s then table.insert(spots, s) end
	end
	for _, inst in ipairs(CollectionService:GetTagged(Config.Tags.PingPong)) do
		local s = asSpot(inst, "PingPong")
		if s then table.insert(spots, s) end
	end
	-- Name fallbacks (no Tag Editor required)
	for _, inst in ipairs(workspace:GetDescendants()) do
		if inst:IsA("BasePart") then
			if inst.Name == "JayLocker" or inst.Name == "JayLocker" then
				table.insert(spots, asSpot(inst, "Locker"))
			elseif inst.Name == "JayPingPong" or inst.Name == "JayPingPongHide" then
				table.insert(spots, asSpot(inst, "PingPong"))
			end
		end
	end
	return spots
end

function HideUtil.jayCanSeeEnter(jayHead, hidePart, playerRoot)
	local origin = jayHead.Position
	local dir = playerRoot.Position - origin
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local jay = workspace:FindFirstChild("Jay") or jayHead:FindFirstAncestorOfClass("Model")
	params.FilterDescendantsInstances = { jay }
	local result = workspace:Raycast(origin, dir, params)
	if not result then return true end
	local hit = result.Instance
	return hit:IsDescendantOf(playerRoot.Parent)
end

function HideUtil.findOfficeAnchor()
	local anchors = CollectionService:GetTagged(Config.Tags.HangAnchor)
	if #anchors > 0 then
		local a = anchors[1]
		return a:IsA("BasePart") and a or a:FindFirstChildWhichIsA("BasePart", true)
	end
	local named = workspace:FindFirstChild("JayHangAnchor", true)
	if named then
		return named:IsA("BasePart") and named or named:FindFirstChildWhichIsA("BasePart", true)
	end
	local offices = CollectionService:GetTagged(Config.Tags.Office)
	if #offices > 0 then
		local o = offices[1]
		return o:IsA("BasePart") and o or o:FindFirstChildWhichIsA("BasePart", true)
	end
	return workspace:FindFirstChild("JayOffice", true)
end

return HideUtil
