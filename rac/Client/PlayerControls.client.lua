--[[
	LocalScript: PlayerControls
	Place in: StarterPlayer.StarterPlayerScripts.20HoursDan.PlayerControls

	1) Shift sprint (always on, works with Roblox's default controls).
	2) FALLBACK WASD / arrows + Space jump. Only drives the Humanoid when Roblox's
	   default PlayerModule / ControlModule is truly missing or has no active
	   controller for > FALLBACK_GRACE seconds (e.g. a broken PlayerModule).
	   While the default controls work this script never calls Humanoid:Move,
	   so the two never fight (gamepad / touch keep working too).
	3) Self-heal (first HEAL_WINDOW s after spawn only): if WalkSpeed spawned at 0
	   and the player presses a move key while not caught, restore walk speed and
	   re-enable default controls. Later WalkSpeed=0 freezes (Dan/Jay/hide/catch
	   locks) are always respected.
]]

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local StarterPlayer = game:GetService("StarterPlayer")

local player = Players.LocalPlayer
local WALK = (StarterPlayer.CharacterWalkSpeed > 0) and StarterPlayer.CharacterWalkSpeed or 16
local SPRINT = math.max(24, WALK)
local FALLBACK_GRACE = 2.5 -- seconds without default controls before fallback kicks in
local HEAL_WINDOW = 10 -- seconds after spawn where a stuck WalkSpeed 0 is repaired

local MOVE_KEYS = {
	[Enum.KeyCode.W] = Vector2.new(0, 1),
	[Enum.KeyCode.Up] = Vector2.new(0, 1),
	[Enum.KeyCode.S] = Vector2.new(0, -1),
	[Enum.KeyCode.Down] = Vector2.new(0, -1),
	[Enum.KeyCode.A] = Vector2.new(-1, 0),
	[Enum.KeyCode.Left] = Vector2.new(-1, 0),
	[Enum.KeyCode.D] = Vector2.new(1, 0),
	[Enum.KeyCode.Right] = Vector2.new(1, 0),
}

local down: { [Enum.KeyCode]: boolean } = {}

local spawnedAt = os.clock()

local function locked(): boolean
	if player:GetAttribute("DanControlsLocked") == true then
		return true
	end
	local char = player.Character
	return char ~= nil and (char:GetAttribute("MonsterCaptured") == true or char:GetAttribute("DanCaptured") == true)
end

-- ── Default controls detection ──────────────────────────────────────────────
local cachedModule: Instance? = nil
local cachedControls: any = nil

local function getDefaultControls(): any
	local ps = player:FindFirstChild("PlayerScripts")
	local pm = ps and ps:FindFirstChild("PlayerModule")
	if not pm or not pm:IsA("ModuleScript") then
		cachedModule, cachedControls = nil, nil
		return nil
	end
	if pm ~= cachedModule then
		cachedModule, cachedControls = pm, nil
		local ok, mod = pcall(require, pm)
		if ok and type(mod) == "table" and mod.GetControls then
			local okC, controls = pcall(function()
				return mod:GetControls()
			end)
			if okC then
				cachedControls = controls
			end
		end
	end
	return cachedControls
end

local function defaultControlsWork(): boolean
	local controls = getDefaultControls()
	if not controls then
		return false
	end
	if type(controls.GetActiveController) == "function" then
		local ok, active = pcall(controls.GetActiveController, controls)
		return ok and active ~= nil
	end
	return true -- unknown ControlModule version: assume it works
end

local function enableDefaultControls()
	local controls = getDefaultControls()
	if controls and type(controls.Enable) == "function" then
		pcall(controls.Enable, controls)
	end
end

-- ── Input tracking ──────────────────────────────────────────────────────────
UserInputService.InputBegan:Connect(function(input, processed)
	if input.KeyCode == Enum.KeyCode.LeftShift or input.KeyCode == Enum.KeyCode.RightShift then
		if not UserInputService:GetFocusedTextBox() then
			down[input.KeyCode] = true -- sprint even if Shift-lock also uses Shift
		end
		return
	end
	if processed or UserInputService:GetFocusedTextBox() then
		return -- typing in chat / TextBox
	end
	down[input.KeyCode] = true
end)

UserInputService.InputEnded:Connect(function(input)
	down[input.KeyCode] = nil
end)

UserInputService.WindowFocusReleased:Connect(function()
	table.clear(down)
end)

local function sprinting(): boolean
	return down[Enum.KeyCode.LeftShift] == true or down[Enum.KeyCode.RightShift] == true
end

local function keyMove(): Vector2
	local v = Vector2.zero
	for key, dir in MOVE_KEYS do
		if down[key] then
			v += dir
		end
	end
	return v
end

-- ── Per-frame ───────────────────────────────────────────────────────────────
local missingSince: number? = nil
local fallbackActive = false
local fallbackWasMoving = false

local function setFallback(on: boolean)
	if on == fallbackActive then
		return
	end
	fallbackActive = on
	if on then
		warn("[20HourWeeks] Default PlayerModule controls missing — using fallback WASD controller")
	else
		print("[20HourWeeks] Default controls detected — fallback controller off")
	end
end

RunService.RenderStepped:Connect(function()
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if not hum or not hrp or hum.Health <= 0 then
		return
	end

	-- Decide if the fallback is needed (only when default controls are truly gone)
	if defaultControlsWork() then
		missingSince = nil
		setFallback(false)
	else
		local now = os.clock()
		missingSince = missingSince or now
		if now - missingSince >= FALLBACK_GRACE then
			setFallback(true)
		end
	end

	if locked() or hum.SeatPart or hum.PlatformStand or (hrp :: BasePart).Anchored then
		if fallbackWasMoving then
			hum:Move(Vector3.zero, false)
			fallbackWasMoving = false
		end
		return
	end

	local move = keyMove()

	-- Self-heal a WalkSpeed stuck at 0 right after spawn (not caught, trying to move)
	if hum.WalkSpeed == 0 then
		if move.Magnitude > 0 and os.clock() - spawnedAt < HEAL_WINDOW then
			hum.WalkSpeed = WALK
			enableDefaultControls()
		else
			return
		end
	end

	-- Shift sprint (works with default or fallback controls)
	local speed = sprinting() and SPRINT or WALK
	if hum.WalkSpeed ~= speed then
		hum.WalkSpeed = speed
	end

	if not fallbackActive then
		return -- default ControlModule is driving the Humanoid
	end

	-- Fallback driver: camera-relative WASD
	local cam = workspace.CurrentCamera
	if cam and move.Magnitude > 0 then
		local look = Vector3.new(cam.CFrame.LookVector.X, 0, cam.CFrame.LookVector.Z)
		local right = Vector3.new(cam.CFrame.RightVector.X, 0, cam.CFrame.RightVector.Z)
		local dir = Vector3.zero
		if look.Magnitude > 0 then
			dir += look.Unit * move.Y
		end
		if right.Magnitude > 0 then
			dir += right.Unit * move.X
		end
		if dir.Magnitude > 0 then
			hum:Move(dir.Unit, false)
			fallbackWasMoving = true
		end
	elseif fallbackWasMoving then
		hum:Move(Vector3.zero, false)
		fallbackWasMoving = false
	end

	if down[Enum.KeyCode.Space] and hum.FloorMaterial ~= Enum.Material.Air then
		hum.Jump = true
	end
end)

player.CharacterAdded:Connect(function(char)
	table.clear(down)
	spawnedAt = os.clock()
	missingSince = nil
	fallbackWasMoving = false
	local hum = char:WaitForChild("Humanoid", 8) :: Humanoid?
	if hum and hum.WalkSpeed < 1 and not locked() then
		hum.WalkSpeed = WALK
	end
	task.defer(enableDefaultControls)
	print("[20HourWeeks] PlayerControls ready (default controls:", defaultControlsWork(), ")")
end)

print("[20HourWeeks] PlayerControls loaded")
