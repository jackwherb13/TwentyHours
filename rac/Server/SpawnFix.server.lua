--[[
	Script: SpawnFix
	Place in: ServerScriptService.20HoursDan.SpawnFix

	Puts each freshly spawned character on solid ground and makes sure nothing
	leaves the player frozen. Does not edit map geometry or other SpawnLocations.

	  * Waits for HumanoidRootPart after CharacterAdded.
	  * Checks a few times during the first ~3 s (covers late re-positioning).
	  * Only teleports if the player is clearly in the sky (> SKY_MARGIN studs
	    above ground) or over the void / below FallenPartsDestroyHeight.
	  * Target: player.RespawnLocation / "LobbySpawn" / lowest usable enabled
	    SpawnLocation (ground found by raycast down from just above its top),
	    else ground straight below the player.
	  * Raycasts ignore every character / NPC (any Model with a Humanoid) and
	    non-collidable parts, so the player never lands on Dan, interns or triggers.
	  * Un-freezes at spawn: unanchors character parts, PlatformStand=false,
	    WalkSpeed/JumpPower/JumpHeight restored if 0.
]]

local Players = game:GetService("Players")
local StarterPlayer = game:GetService("StarterPlayer")
local Workspace = game:GetService("Workspace")

local SKY_MARGIN = 8 -- studs above standing height before we call it a sky spawn
local RAY_LEN = 4096
local CHECK_TIMES = { 0.1, 1.0, 3.0 } -- seconds after spawn to re-check

local function defaultWalkSpeed(): number
	local v = StarterPlayer.CharacterWalkSpeed
	return if v and v > 0 then v else 16
end

local function defaultJumpPower(): number
	local v = StarterPlayer.CharacterJumpPower
	return if v and v > 0 then v else 50
end

local function defaultJumpHeight(): number
	local v = StarterPlayer.CharacterJumpHeight
	return if v and v > 0 then v else 7.2
end

-- Every Model with a Humanoid (players, Dan, interns, other NPCs)
local function characterModels(): { Instance }
	local list = {}
	for _, p in Players:GetPlayers() do
		if p.Character then
			table.insert(list, p.Character)
		end
	end
	for _, d in Workspace:GetDescendants() do
		if d:IsA("Humanoid") and d.Parent and d.Parent:IsA("Model") then
			table.insert(list, d.Parent)
		end
	end
	return list
end

-- Raycast straight down; skips non-collidable parts (triggers, invisible zones)
local function groundBelow(origin: Vector3, ignore: { Instance }): RaycastResult?
	local skip = table.clone(ignore)
	for _ = 1, 16 do
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.FilterDescendantsInstances = skip
		params.IgnoreWater = false
		local hit = Workspace:Raycast(origin, Vector3.new(0, -RAY_LEN, 0), params)
		if not hit then
			return nil
		end
		local inst = hit.Instance
		if inst:IsA("Terrain") or (inst:IsA("BasePart") and inst.CanCollide) then
			return hit
		end
		table.insert(skip, inst)
	end
	return nil
end

-- Distance from ground to HumanoidRootPart centre when standing
local function standOffset(hum: Humanoid?, hrp: BasePart): number
	local half = hrp.Size.Y * 0.5
	if hum and hum.RigType == Enum.HumanoidRigType.R6 then
		return 2 + half + 0.25 -- R6 legs are 2 studs, HipHeight is 0
	end
	local hip = (hum and hum.HipHeight > 0) and hum.HipHeight or 2
	return hip + half + 0.25
end

local function isUsablePad(pad: SpawnLocation): boolean
	return pad.Enabled and pad.Position.Y > Workspace.FallenPartsDestroyHeight + 50
end

-- Pad to use: the player's RespawnLocation (e.g. RAC LobbySpawn set by RACBuild)
-- if usable, else a pad named "LobbySpawn", else the lowest enabled, non-void
-- SpawnLocation (sky pads are usually way up)
local function pickSpawnPad(player: Player?): SpawnLocation?
	local preferred = player and player.RespawnLocation
	if preferred and preferred:IsDescendantOf(Workspace) and isUsablePad(preferred) then
		return preferred
	end
	local lobby = Workspace:FindFirstChild("LobbySpawn", true)
	if lobby and lobby:IsA("SpawnLocation") and isUsablePad(lobby) then
		return lobby
	end
	local best: SpawnLocation? = nil
	for _, inst in Workspace:GetDescendants() do
		if inst:IsA("SpawnLocation") and isUsablePad(inst) then
			if not best or inst.Position.Y < best.Position.Y then
				best = inst
			end
		end
	end
	return best
end

-- Ground point to stand on for a pad (pad top if collidable, else ground under it)
local function padGround(pad: SpawnLocation, ignore: { Instance }): Vector3
	local top = (pad.CFrame * CFrame.new(0, pad.Size.Y * 0.5, 0)).Position
	local hit = groundBelow(top + Vector3.new(0, 3, 0), ignore)
	if hit then
		return hit.Position
	end
	return top
end

local function unfreeze(char: Model, hum: Humanoid?, hrp: BasePart)
	for _, d in char:GetDescendants() do
		if d:IsA("BasePart") and d.Anchored then
			d.Anchored = false
		end
	end
	hrp.AssemblyLinearVelocity = Vector3.zero
	hrp.AssemblyAngularVelocity = Vector3.zero
	if hum then
		hum.PlatformStand = false
		hum.AutoRotate = true
		if hum.WalkSpeed < 1 then
			hum.WalkSpeed = defaultWalkSpeed()
		end
		if hum.UseJumpPower then
			if hum.JumpPower < 1 then
				hum.JumpPower = defaultJumpPower()
			end
		elseif hum.JumpHeight < 0.5 then
			hum.JumpHeight = defaultJumpHeight()
		end
		hum:SetStateEnabled(Enum.HumanoidStateType.Jumping, true)
		hum:SetStateEnabled(Enum.HumanoidStateType.Running, true)
	end
end

-- Returns true if we moved the character
local function placeIfInSky(player: Player, char: Model, hum: Humanoid?, hrp: BasePart): boolean
	if hum and (hum.Health <= 0 or hum.SeatPart) then
		return false
	end
	if player:GetAttribute("DanControlsLocked") or char:GetAttribute("MonsterCaptured") then
		return false -- caught / escorted: DanAI or InternSystem owns the position
	end

	local ignore = characterModels()
	local offset = standOffset(hum, hrp)
	local pos = hrp.Position
	local destroyY = Workspace.FallenPartsDestroyHeight

	local below = groundBelow(pos + Vector3.new(0, 2, 0), ignore)
	local inVoid = (not below) or pos.Y < destroyY + 25
	local height = below and (pos.Y - (below.Position.Y + offset)) or math.huge
	if not inVoid and height <= SKY_MARGIN then
		return false -- already on / near the ground: leave movement alone
	end

	local groundPos: Vector3? = nil
	local pad = pickSpawnPad(player)
	if pad then
		groundPos = padGround(pad, ignore)
		player.RespawnLocation = pad
	elseif below then
		groundPos = below.Position
	end
	if not groundPos then
		warn("[20HourWeeks] SpawnFix: no SpawnLocation and no ground under", player.Name, "at", pos)
		return false
	end

	local look = hrp.CFrame.LookVector
	local flat = Vector3.new(look.X, 0, look.Z)
	local target = groundPos + Vector3.new(0, offset, 0)
	local cf = if flat.Magnitude > 0.01 then CFrame.lookAt(target, target + flat.Unit) else CFrame.new(target)
	char:PivotTo(cf)
	hrp.AssemblyLinearVelocity = Vector3.zero
	hrp.AssemblyAngularVelocity = Vector3.zero
	print(
		string.format(
			"[20HourWeeks] SpawnFix: moved %s from %.1f studs up%s to %s",
			player.Name,
			height == math.huge and -1 or height,
			if pad then " (pad " .. pad:GetFullName() .. ")" else " (ground below)",
			tostring(target)
		)
	)
	return true
end

local function onCharacter(player: Player, char: Model)
	local hrp = char:WaitForChild("HumanoidRootPart", 10) :: BasePart?
	if not hrp then
		return
	end
	local hum = char:FindFirstChildOfClass("Humanoid") or char:WaitForChild("Humanoid", 5) :: Humanoid?

	unfreeze(char, hum, hrp)

	local elapsed = 0
	for _, t in CHECK_TIMES do
		task.wait(math.max(t - elapsed, 0))
		elapsed = t
		if not char.Parent or player.Character ~= char then
			return
		end
		if placeIfInSky(player, char, hum, hrp) then
			unfreeze(char, hum, hrp)
		end
	end
end

local function hook(player: Player)
	if not player.RespawnLocation then
		local pad = pickSpawnPad(player)
		if pad then
			player.RespawnLocation = pad
		end
	end
	player.CharacterAdded:Connect(function(char)
		task.spawn(onCharacter, player, char)
	end)
	if player.Character then
		task.spawn(onCharacter, player, player.Character)
	end
end

Players.PlayerAdded:Connect(hook)
for _, p in Players:GetPlayers() do
	hook(p)
end

if not pickSpawnPad() then
	warn("[20HourWeeks] SpawnFix: no enabled SpawnLocation in Workspace — add one on the ground floor")
end
print("[20HourWeeks] SpawnFix ready")
