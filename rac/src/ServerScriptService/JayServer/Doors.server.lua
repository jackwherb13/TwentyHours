-- Script: ServerScriptService.JayServer.Doors
-- Makes doors open/close with a ProximityPrompt.
-- Include: CollectionService tag "JayDoor", OR Name contains "Door" (Model or BasePart).
local CollectionService = game:GetService("CollectionService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local TAG = "JayDoor"
local OPEN_ANGLE = 90 -- degrees
local TWEEN_TIME = 0.45
local PROMPT_DISTANCE = 10

local setup = {} -- [instance] = true

local function isStephanieEncounter(inst)
    local current=inst
    while current and current~=Workspace do
        local marker=current:FindFirstChild("IsStephanieEncounter")
        if (marker and marker:IsA("BoolValue") and marker.Value) or current.Name=="Stephanie Door" then return true end
        current=current.Parent
    end
    return false
end

local function getDoorPart(inst)
	if inst:IsA("BasePart") then
		return inst
	end
	if inst:IsA("Model") then
		if inst.PrimaryPart then
			return inst.PrimaryPart
		end
		local best, bestVol = nil, 0
		for _, d in ipairs(inst:GetDescendants()) do
			if d:IsA("BasePart") then
				local vol = d.Size.X * d.Size.Y * d.Size.Z
				if vol > bestVol then
					bestVol = vol
					best = d
				end
			end
		end
		return best
	end
	return nil
end

local function hingeSideFromPart(part)
	-- Prefer Attribute HingeSide = "Left" | "Right"
	local parent = part.Parent
	local side = part:GetAttribute("HingeSide")
		or (parent and parent:GetAttribute("HingeSide"))
		or "Left"
	if side ~= "Right" then
		side = "Left"
	end
	return side
end

local function makePrompt(parent)
	local existing = parent:FindFirstChild("DoorPrompt")
	if existing and existing:IsA("ProximityPrompt") then
		return existing
	end
	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "DoorPrompt"
	prompt.ActionText = "Open"
	prompt.ObjectText = "Door"
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = PROMPT_DISTANCE
	prompt.RequiresLineOfSight = false
	prompt.Parent = parent
	return prompt
end

local function setupDoor(inst)
	if isStephanieEncounter(inst) then return end
	if setup[inst] then
		return
	end
	local part = getDoorPart(inst)
	if not part then
		return
	end
	setup[inst] = true
	setup[part] = true

	part.Anchored = true
	-- Closed leaves stay solid, but pathfinding can route through them. Jay opens the door when he gets close.
	local modifier = part:FindFirstChild("JayDoorPass")
	if not modifier then
		modifier = Instance.new("PathfindingModifier")
		modifier.Name = "JayDoorPass"
		modifier.Parent = part
	end
	modifier.PassThrough = true

	local side = hingeSideFromPart(part)
	local closedCF = part.CFrame
	local size = part.Size
	local hingeOffset = (side == "Right") and (size.X * 0.5) or (-size.X * 0.5)
	-- Hinge in local door space (left/right edge)
	local hingeClosed = closedCF * CFrame.new(hingeOffset, 0, 0)
	local openAngle = part:GetAttribute("OpenAngle") or (inst:GetAttribute("OpenAngle")) or OPEN_ANGLE
	if typeof(openAngle) ~= "number" then
		openAngle = OPEN_ANGLE
	end
	-- Open by rotating around world Y at hinge
	local openCF = hingeClosed
		* CFrame.Angles(0, math.rad(side == "Right" and -openAngle or openAngle), 0)
		* CFrame.new(-hingeOffset, 0, 0)

	local isOpen = false
	local busy = false
	local promptParent = part
	local prompt = makePrompt(promptParent)

	local function setOpen(wantOpen)
		if busy or wantOpen == isOpen then
			return
		end
		busy = true
		local goal = wantOpen and openCF or closedCF
		local tween = TweenService:Create(
			part,
			TweenInfo.new(TWEEN_TIME, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ CFrame = goal }
		)
		tween:Play()
		tween.Completed:Wait()
		isOpen = wantOpen
		prompt.ActionText = isOpen and "Close" or "Open"
		busy = false
	end

	prompt.Triggered:Connect(function()
		setOpen(not isOpen)
	end)

	-- Jay cannot use the prompt. Open for him when he walks up, then close after he leaves.
	task.spawn(function()
		local openedForJay = false
		while part.Parent do
			local jay = Workspace:FindFirstChild("Jay")
			local hrp = jay and jay:FindFirstChild("HumanoidRootPart")
			local near = hrp and (hrp.Position - part.Position).Magnitude <= 10 and math.abs(hrp.Position.Y - part.Position.Y) < 8
			if near and not isOpen then
				setOpen(true)
				openedForJay = true
			elseif openedForJay and isOpen and not near then
				local playerNear = false
				for _, pl in ipairs(game:GetService("Players"):GetPlayers()) do
					local pr = pl.Character and pl.Character:FindFirstChild("HumanoidRootPart")
					if pr and (pr.Position - part.Position).Magnitude < 7 then
						playerNear = true
						break
					end
				end
				if not playerNear then
					setOpen(false)
					openedForJay = false
				end
			end
			task.wait(0.2)
		end
	end)
end

local function looksLikeDoor(inst)
	if isStephanieEncounter(inst) then return false end
	if CollectionService:HasTag(inst, TAG) then
		return true
	end
	local name = string.lower(inst.Name)
	if string.find(name, "door", 1, true) then
		-- Skip tiny stuff / scripts
		if inst:IsA("BasePart") or inst:IsA("Model") then
			return true
		end
	end
	return false
end

local function scan(root)
	for _, inst in ipairs(root:GetDescendants()) do
		if looksLikeDoor(inst) then
			setupDoor(inst)
		end
	end
end

scan(Workspace)

Workspace.DescendantAdded:Connect(function(inst)
	task.defer(function()
		if looksLikeDoor(inst) then
			setupDoor(inst)
		end
	end)
end)

CollectionService:GetInstanceAddedSignal(TAG):Connect(function(inst)
	setupDoor(inst)
end)

print("[JayDoors] Door system ready (tag JayDoor or name contains Door)")
