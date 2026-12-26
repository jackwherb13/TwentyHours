--[[
	Script: InternSystem
	Place in: ServerScriptService.20HoursDan.InternSystem

	Spawns "intern" minions every InternSpawnInterval seconds near Dan.
	Each intern:
	  - Chases hunt target for InternChaseSeconds, then despawns UNLESS they caught the player
	  - On catch: escort (CFrame-follow / weld) player back to Dan
	  - When within EscortArriveDistance of Dan: fire FocusDanHands camera beat
	  - Stay alive until escort completes (player near Dan)

	Template: ReplicatedStorage.InternTemplate (Model with Humanoid + HRP)
	Gabe: rename via Config.Workspace.InternTemplate / InternTemplateParent
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("20HoursDan")
local Config = require(Shared:WaitForChild("Config"))
local HuntTarget = require(Shared:WaitForChild("HuntTarget"))
local PathUtil = require(Shared:WaitForChild("PathUtil"))
local SoundUtil = require(Shared:WaitForChild("SoundUtil"))
local Vision = require(Shared:WaitForChild("Vision"))
local AnimUtil = require(Shared:WaitForChild("AnimUtil"))

local Remotes = Shared:WaitForChild("Remotes")
local SetControlsEnabled = Remotes:WaitForChild(Config.Remotes.SetControlsEnabled)
local StartBlackout = Remotes:WaitForChild(Config.Remotes.StartBlackout)
local BikeSting = Remotes:WaitForChild(Config.Remotes.BikeSting)

local EscortArriveNearDan = Shared:WaitForChild("EscortArriveNearDan") :: BindableEvent
local EndEscortFocus = Shared:WaitForChild("EndEscortFocus") :: BindableEvent

local activeInterns: { Model } = {}
local animControllers: { [Model]: any } = {}

local function getDan(): (Model?, Humanoid?, BasePart?)
	local dan = Workspace:FindFirstChild(Config.Workspace.DanModel)
	if not dan or not dan:IsA("Model") then
		return nil, nil, nil
	end
	local hum = dan:FindFirstChildOfClass("Humanoid")
	local root = dan:FindFirstChild("HumanoidRootPart") :: BasePart?
	return dan :: Model, hum, root
end

local function getInternTemplate(): Model?
	local parent: Instance?
	if Config.InternTemplateParent == "Workspace" then
		parent = Workspace
	else
		parent = ReplicatedStorage
	end
	local t = parent:FindFirstChild(Config.Workspace.InternTemplate)
	if t and t:IsA("Model") then
		return t
	end
	-- Fallback: also check ReplicatedStorage.20HoursDan
	local alt = Shared:FindFirstChild(Config.Workspace.InternTemplate)
	if alt and alt:IsA("Model") then
		return alt :: Model
	end
	return nil
end

local function countAliveInterns(): number
	local n = 0
	for i = #activeInterns, 1, -1 do
		local m = activeInterns[i]
		if not m.Parent then
			table.remove(activeInterns, i)
		else
			n += 1
		end
	end
	return n
end

local function destroyIntern(intern: Model)
	for i, m in activeInterns do
		if m == intern then
			table.remove(activeInterns, i)
			break
		end
	end
	local ctrl = animControllers[intern]
	if ctrl then
		pcall(function()
			ctrl:Destroy()
		end)
		animControllers[intern] = nil
	end
	if intern.Parent then
		intern:Destroy()
	end
end

local function setPlayerControls(player: Player, enabled: boolean)
	SetControlsEnabled:FireClient(player, enabled)
end

--[[
	Escort: disable controls, CFrame-follow or weld player to intern, path to Dan.
]]
local function getEchoBike(): Instance?
	return Workspace:FindFirstChild(Config.Workspace.EchoBike, true)
end

local function getBikeMountCFrame(): CFrame
	local echoBike = getEchoBike()
	if not echoBike then
		local _, _, danRoot = getDan()
		return danRoot and danRoot.CFrame or CFrame.new()
	end
	local seat = echoBike:FindFirstChildWhichIsA("VehicleSeat", true) or echoBike:FindFirstChildWhichIsA("Seat", true)
	if seat then
		return seat.CFrame * CFrame.new(0, 2, 0)
	end
	if echoBike:IsA("Model") and echoBike.PrimaryPart then
		return echoBike.PrimaryPart.CFrame * CFrame.new(0, 3, 0)
	end
	local part = echoBike:FindFirstChildWhichIsA("BasePart", true)
	if part then
		return part.CFrame * CFrame.new(0, 3, 0)
	end
	return CFrame.new()
end

--[[
	Lift player, carry to EchoBike, slow blackout, kill.
]]
local function escortPlayerToDan(intern: Model, player: Player, character: Model)
	local internHum = intern:FindFirstChildOfClass("Humanoid")
	local internRoot = intern:FindFirstChild("HumanoidRootPart") :: BasePart?
	local playerRoot = character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local playerHum = character:FindFirstChildOfClass("Humanoid")

	if not internHum or not internRoot or not playerRoot or not playerHum then
		destroyIntern(intern)
		return
	end

	intern:SetAttribute("HasCaughtPlayer", true)
	print("[Interns] Caught", player.Name, "— lifting to EchoBike")

	local escortAnim = animControllers[intern]
	if not escortAnim then
		escortAnim = AnimUtil.Attach(intern, Config.Animations)
		animControllers[intern] = escortAnim
	end
	escortAnim:Play("Lift")
	escortAnim:Play("Hold")

	if Config.DisableControlsOnCatch then
		setPlayerControls(player, false)
	end
	playerHum.PlatformStand = true
	playerHum.AutoRotate = false
	playerRoot.AssemblyLinearVelocity = Vector3.zero
	playerRoot.CFrame = internRoot.CFrame * CFrame.new(0, 2.6, -1.1)

	local weld = Instance.new("WeldConstraint")
	weld.Name = "InternCarryWeld"
	weld.Part0 = internRoot
	weld.Part1 = playerRoot
	weld.Parent = internRoot
	-- Carried body can't snag walls/props or weigh the intern down, and the
	-- server simulates the welded intern+player assembly (no client jitter).
	local restoreCarried = PathUtil.GhostCarried(character)
	pcall(function()
		internRoot:SetNetworkOwner(nil)
	end)

	task.wait(Config.LiftSeconds or 1.2)

	local mount = getBikeMountCFrame()
	local bikePos = mount.Position

	-- Same carry pathing as Dan: clear floor spot beside the seat, big agent,
	-- wait per waypoint, re-path on Blocked/stuck, no blind straight lines.
	local echoBikeForPath = getEchoBike()
	local seatForPath = echoBikeForPath
		and ((echoBikeForPath:IsA("Seat") or echoBikeForPath:IsA("VehicleSeat")) and echoBikeForPath
			or echoBikeForPath:FindFirstChildWhichIsA("VehicleSeat", true)
			or echoBikeForPath:FindFirstChildWhichIsA("Seat", true))
	local ignore = PathUtil.CharacterIgnoreList({ intern, character })
	local goals: { Vector3 }
	if echoBikeForPath and seatForPath then
		local tiers = Config.CarryAgentTiers
		local clearance = math.max(3, (tiers and tiers[1] and tiers[1].AgentRadius) or 3.25)
		goals = PathUtil.BikeApproachPoints(echoBikeForPath, seatForPath :: BasePart, ignore, clearance)
	else
		goals = { PathUtil.GroundPoint(bikePos, ignore) or bikePos }
	end

	escortAnim:Play("Walk")
	local lastFocus = 0
	pcall(PathUtil.WalkCarry, internHum, internRoot, goals, {
		deadline = os.clock() + (Config.CarryToBikeTimeout or 25),
		ignore = ignore,
		arrive = 2,
		check = function()
			if not intern.Parent or not character.Parent then
				error("Intern carry cancelled", 0)
			end
		end,
		onStep = function()
			-- Camera beat near Dan if we pass him
			local _, _, dRoot = getDan()
			if dRoot and os.clock() - lastFocus > 1 and (internRoot.Position - dRoot.Position).Magnitude <= Config.EscortArriveDistance then
				lastFocus = os.clock()
				EscortArriveNearDan:Fire(player)
			end
		end,
	})
	if intern.Parent then
		internHum:MoveTo(internRoot.Position)
	end

	if weld.Parent then
		weld:Destroy()
	end
	restoreCarried()
	pcall(function()
		playerRoot:SetNetworkOwnershipAuto()
	end)
	character:PivotTo(mount)
	local echoBike = getEchoBike()
	local seat = echoBike and (echoBike:FindFirstChildWhichIsA("VehicleSeat", true) or echoBike:FindFirstChildWhichIsA("Seat", true))
	if seat then
		pcall(function()
			(seat :: Seat):Sit(playerHum)
		end)
	end

	EndEscortFocus:Fire(player)
	print("[Interns] Seated on EchoBike — slow blackout kill")
	SoundUtil.PlayLooped(playerRoot, Config.BikeSeatSoundId or 0, Config.BikeSeatSoundVolume, Config.BikeSeatSoundRollOff)
	BikeSting:FireClient(player, true)
	task.wait(math.min(Config.BikeRideSeconds or 5, 2))
	StartBlackout:FireClient(player, Config.BlackoutDuration, true)
	task.wait((Config.BlackoutDuration or 6) + 0.4)

	if playerHum and playerHum.Parent then
		playerHum.Health = 0
	end
	BikeSting:FireClient(player, false)
	if playerRoot and playerRoot.Parent then
		SoundUtil.StopLooped(playerRoot)
	end
	player:SetAttribute("DanControlsLocked", false)

	destroyIntern(intern)
end

local function runInternAI(intern: Model)
	local hum = intern:FindFirstChildOfClass("Humanoid")
	local root = intern:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not hum or not root then
		destroyIntern(intern)
		return
	end

	hum.WalkSpeed = Config.InternWalkSpeed
	Vision.DisableJump(hum)
	intern:SetAttribute("HasCaughtPlayer", false)

	local internAnim = AnimUtil.Attach(intern, Config.Animations)
	animControllers[intern] = internAnim
	internAnim:Play("Idle")

	local spawnClock = os.clock()
	local caught = false
	local cancelled = false

	local function cancelFn()
		return cancelled or not intern.Parent or caught
	end

	while intern.Parent and not caught do
		local elapsed = os.clock() - spawnClock
		if elapsed >= Config.InternChaseSeconds then
			-- Time up — despawn unless caught (caught breaks out earlier)
			print("[Interns] Chase timeout — despawning intern")
			cancelled = true
			destroyIntern(intern)
			return
		end

		local character = HuntTarget.GetHuntCharacter(root.Position)
		local player = HuntTarget.GetHuntPlayer(root.Position)
		local targetRoot = HuntTarget.GetRootPart(character)

		if character and player and targetRoot then
			local dist = (root.Position - targetRoot.Position).Magnitude
			if dist <= Config.CatchRadius then
				caught = true
				cancelled = true
				intern:SetAttribute("Aggro", true)
				escortPlayerToDan(intern, player, character)
				return
			end

			local aggro = intern:GetAttribute("Aggro") == true
			local spot = Config.InternDetectRadius or Config.DetectRadius
			local chaseRange = Vision.ChaseRange()
			local canPursue = Vision.CanSee(root, targetRoot, if aggro then chaseRange else spot, aggro)

			if canPursue then
				if not aggro then
					intern:SetAttribute("Aggro", true)
				end
				internAnim:Play("Run")
				task.spawn(function()
					PathUtil.MoveToward(hum, targetRoot.Position, cancelFn)
				end)
			else
				if aggro and dist > chaseRange then
					intern:SetAttribute("Aggro", false)
				end
				-- Out of vision / range: mill near Dan
				internAnim:Play("Walk")
				local _, _, danRoot = getDan()
				if danRoot then
					local offset = Vector3.new(math.random(-8, 8), 0, math.random(-8, 8))
					task.spawn(function()
						PathUtil.MoveToward(hum, danRoot.Position + offset, cancelFn)
					end)
				end
			end
		else
			-- No target: mill near Dan
			internAnim:Play("Walk")
			local _, _, danRoot = getDan()
			if danRoot then
				local offset = Vector3.new(math.random(-8, 8), 0, math.random(-8, 8))
				task.spawn(function()
					PathUtil.MoveToward(hum, danRoot.Position + offset, cancelFn)
				end)
			end
		end

		task.wait(Config.PathRecomputeInterval)
	end
end

local function danSeesPlayer(danRoot: BasePart): boolean
	local character = HuntTarget.GetHuntCharacter(danRoot.Position)
	local targetRoot = HuntTarget.GetRootPart(character)
	if not targetRoot then
		return false
	end
	return Vision.CanSee(danRoot, targetRoot, Config.DetectRadius, false)
end

local function spawnIntern()
	if countAliveInterns() >= Config.MaxInternsAlive then
		return
	end

	local template = getInternTemplate()
	if not template then
		-- Appearance.server.lua creates InternTemplate if missing; wait briefly
		local deadline = os.clock() + 10
		while not template and os.clock() < deadline do
			task.wait(0.25)
			template = getInternTemplate()
		end
	end
	if not template then
		warn("[Interns] Missing InternTemplate — put a Model named", Config.Workspace.InternTemplate, "in", Config.InternTemplateParent, "(or wait for Appearance to create it)")
		return
	end
	-- Prefer a fully styled template
	if not template:GetAttribute("AppearanceReady") then
		local deadline = os.clock() + 5
		while not template:GetAttribute("AppearanceReady") and os.clock() < deadline do
			task.wait(0.1)
		end
	end

	local dan, _, danRoot = getDan()
	if not dan or not danRoot then
		warn("[Interns] Dan not found — cannot spawn near him")
		return
	end

	-- Only spawn when Dan currently sees a player
	if not danSeesPlayer(danRoot) then
		return
	end

	local clone = template:Clone()
	clone.Name = "Intern_" .. tostring(os.clock())
	clone.Parent = Workspace

	-- Unanchor if template was anchored for storage
	for _, d in clone:GetDescendants() do
		if d:IsA("BasePart") then
			d.Anchored = false
		end
	end

	local offset = Config.InternSpawnOffset
		+ Vector3.new(math.random(-2, 2), 0, math.random(-2, 2))
	clone:PivotTo(danRoot.CFrame * CFrame.new(offset))

	table.insert(activeInterns, clone)
	print("[Interns] Spawned", clone.Name)
	task.spawn(runInternAI, clone)
end

-- Spawn loop
task.spawn(function()
	-- rb33 (Gabe, Dec 17 2026): no interns spawn until the intro blackout boom (RacGameStarted = true)
	local startedSignal = ReplicatedStorage:GetAttributeChangedSignal("RacGameStarted")
	local released = false
	local conn = startedSignal:Connect(function()
		if ReplicatedStorage:GetAttribute("RacGameStarted") == true then released = true end
	end)
	while not released and ReplicatedStorage:GetAttribute("RacGameStarted") ~= true do
		startedSignal:Wait()
	end
	conn:Disconnect()
	-- Wait briefly for DanAI / world to load
	task.wait(2)
	while true do
		local ok, err = true, nil
		if Config.InternsEnabled ~= false then ok, err = pcall(spawnIntern) end
		if not ok then
			warn("[Interns] spawn error:", err)
		end
		task.wait(Config.InternSpawnInterval)
	end
end)

print("[Interns] Spawner online — interval", Config.InternSpawnInterval, "s, chase", Config.InternChaseSeconds, "s")
