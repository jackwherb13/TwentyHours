--[[
	ModuleScript: AnimUtil
	Place in: ReplicatedStorage.20HoursDan.AnimUtil

	Loads AnimationTracks on Humanoid.Animator and exposes a tiny state machine:
	  controller:Play("Walk" | "Run" | "Idle" | "Hold")

	Animation asset ids come from Config.Animations (see comments there for the
	R15 catalog verification notes). Hold also applies a simple Weld/CFrame
	arm-raise pose so carrying still looks intentional if the hold track fails.
]]

local AnimUtil = {}

export type Controller = {
	Play: (self: Controller, state: string) -> (),
	Stop: (self: Controller) -> (),
	GetState: (self: Controller) -> string?,
	Destroy: (self: Controller) -> (),
}

local function ensureAnimator(humanoid: Humanoid): Animator
	local animator = humanoid:FindFirstChildOfClass("Animator")
	if not animator then
		animator = Instance.new("Animator")
		animator.Parent = humanoid
	end
	return animator
end

local function loadTrack(animator: Animator, animId: number): AnimationTrack?
	if typeof(animId) ~= "number" or animId <= 0 then
		return nil
	end
	local anim = Instance.new("Animation")
	anim.AnimationId = "rbxassetid://" .. tostring(animId)
	local ok, track = pcall(function()
		return animator:LoadAnimation(anim)
	end)
	anim:Destroy()
	if ok and track then
		track.Looped = true
		track.Priority = Enum.AnimationPriority.Action
		return track
	end
	warn("[AnimUtil] Failed to load animation", animId, track)
	return nil
end

--[[
	Lightweight hold pose: weld invisible "HoldPose" markers that nudge the
	upper arms forward when a Motor6D-based raise isn't available. Prefer the
	Hold AnimationTrack; this is a visual backup for escort/catch.
]]
local function applyHoldPose(character: Model, enabled: boolean)
	local folder = character:FindFirstChild("AnimUtilHoldPose")
	if not enabled then
		if folder then
			folder:Destroy()
		end
		return
	end
	if folder then
		return
	end

	folder = Instance.new("Folder")
	folder.Name = "AnimUtilHoldPose"
	folder.Parent = character

	local function armMarker(limbName: string, offset: CFrame)
		local limb = character:FindFirstChild(limbName)
		if not limb or not limb:IsA("BasePart") then
			return
		end
		local marker = Instance.new("Part")
		marker.Name = limbName .. "HoldMarker"
		marker.Size = Vector3.new(0.2, 0.2, 0.2)
		marker.Transparency = 1
		marker.CanCollide = false
		marker.CanQuery = false
		marker.CanTouch = false
		marker.Massless = true
		marker.Anchored = false
		marker.CFrame = limb.CFrame * offset
		marker.Parent = folder

		local weld = Instance.new("WeldConstraint")
		weld.Part0 = limb
		weld.Part1 = marker
		weld.Parent = marker

		-- Soft visual: thin bar across forearms suggesting a carry cradle
		local bar = Instance.new("Part")
		bar.Name = limbName .. "CarryBar"
		bar.Size = Vector3.new(0.15, 0.15, 0.9)
		bar.Color = Color3.fromRGB(40, 40, 45)
		bar.Material = Enum.Material.SmoothPlastic
		bar.Transparency = 0.35
		bar.CanCollide = false
		bar.CanQuery = false
		bar.CanTouch = false
		bar.Massless = true
		bar.Anchored = false
		bar.CFrame = limb.CFrame * offset * CFrame.new(0, 0, -0.4)
		bar.Parent = folder
		local w2 = Instance.new("WeldConstraint")
		w2.Part0 = limb
		w2.Part1 = bar
		w2.Parent = bar
	end

	armMarker("LeftUpperArm", CFrame.new(0, 0.2, -0.3) * CFrame.Angles(math.rad(-70), 0, math.rad(20)))
	armMarker("RightUpperArm", CFrame.new(0, 0.2, -0.3) * CFrame.Angles(math.rad(-70), 0, math.rad(-20)))
	armMarker("LeftLowerArm", CFrame.new(0, 0, -0.2))
	armMarker("RightLowerArm", CFrame.new(0, 0, -0.2))
end

--[[
	Attach a controller to a character Model.
	animIds: table with keys Idle/Walk/Run/Hold (numbers), typically Config.Animations
]]
function AnimUtil.Attach(character: Model, animIds: { [string]: number }): Controller
    if character:FindFirstChild("DanAuthoredRig") then
        while not character:GetAttribute("DanRigReady") do task.wait() end
        return require(script.Parent:WaitForChild("DanMotion")).Attach(character)
    end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	assert(humanoid, "[AnimUtil] Character needs a Humanoid")
	local animator = ensureAnimator(humanoid)

	local tracks: { [string]: AnimationTrack } = {}
	local order = { "Idle", "Walk", "Run", "Hold", "Lift" }
	for _, key in order do
		local id = animIds and animIds[key]
		if typeof(id) == "number" and id > 0 then
			local track = loadTrack(animator, id)
			if track then
				if key == "Idle" then
					track.Priority = Enum.AnimationPriority.Idle
				elseif key == "Walk" or key == "Run" then
					track.Priority = Enum.AnimationPriority.Movement
				else
					track.Priority = Enum.AnimationPriority.Action
				end
				tracks[key] = track
			end
		end
	end

	local current: string? = nil

	local controller = {} :: Controller

	function controller:Play(state: string)
		local key = state
		-- normalize aliases
		if key == "walk" then
			key = "Walk"
		elseif key == "run" then
			key = "Run"
		elseif key == "idle" then
			key = "Idle"
		elseif key == "hold" or key == "carry" or key == "Hold" or key == "Carry" then
			key = "Hold"
		elseif key == "lift" or key == "Lift" then
			if tracks["Lift"] then
				key = "Lift"
			else
				key = "Hold"
			end
		end

		if current == key then
			return
		end

		for name, track in tracks do
			if name ~= key and track.IsPlaying then
				track:Stop(0.15)
			end
		end

		local track = tracks[key]
		if track then
			if not track.IsPlaying then
				local speed = 1
				if key == "Run" then
					speed = 1.15
				elseif key == "Hold" then
					speed = 0.6
				end
				track:Play(0.15, 1, speed)
			end
		end

		applyHoldPose(character, key == "Hold" or key == "Lift")
		current = key
	end

	function controller:Stop()
		for _, track in tracks do
			if track.IsPlaying then
				track:Stop(0.1)
			end
		end
		applyHoldPose(character, false)
		current = nil
	end

	function controller:GetState()
		return current
	end

	local step: RBXScriptConnection? = nil
	function controller:Destroy()
		if step then step:Disconnect() end
		self:Stop()
		for _, track in tracks do
			track:Destroy()
		end
		table.clear(tracks)
	end

	-- Standard rig fallback. Leave the authored rig to DanMotion above.
	local root = character:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		local filtered = 0
		step = game:GetService("RunService").Heartbeat:Connect(function(dt)
			local v = root.AssemblyLinearVelocity
			local speed = math.min(Vector3.new(v.X, 0, v.Z).Magnitude, 32)
			filtered += (speed - filtered) * (1 - math.exp(-14 * dt))
			if current == "Walk" or current == "Run" then
				local track = tracks[current]
				if track and track.IsPlaying then
					track:AdjustSpeed(math.clamp(filtered / (if current == "Run" then 20 else 17), 0, 1.45))
				end
			end
		end)
		character.Destroying:Once(function() if step then step:Disconnect() end end)
	end

	-- Default idle if available
	if tracks.Idle then
		controller:Play("Idle")
	end

	return controller
end

-- Convenience: one-shot load without full controller
function AnimUtil.LoadTrack(humanoid: Humanoid, animId: number): AnimationTrack?
	return loadTrack(ensureAnimator(humanoid), animId)
end

return AnimUtil
