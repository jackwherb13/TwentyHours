-- RacNoJump (client): the local player can never jump (desktop, gamepad, mobile), except while the
-- server says the player is inside the RAC volleyball gym jump zone (player attribute RacGymJump = true)
-- and no local lock is active. The client also checks its own root position against GymJumpZone, so
-- leaving the zone locks jumping again on the same client tick, before the attribute replicates.
-- Mirrors the server lock on this client, which owns the character's physics:
-- JumpPower/JumpHeight pinned to 0, Jumping state off, Humanoid.Jump forced false.
-- Space / ButtonA are NOT sunk: the intro START screen uses Space and ButtonA to start,
-- so instead the CharacterJump action is sunk and JumpRequest clears Humanoid.Jump.
-- The mobile jump button is hidden.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local ContextActionService = game:GetService("ContextActionService")

local player = Players.LocalPlayer
local JUMPING = Enum.HumanoidStateType.Jumping
local Zone = require(script.Parent:WaitForChild("GymJumpZone"))

local current: Humanoid? = nil

-- true while jumping is allowed on this client
local gymAllowed = false
local jumpButtons: { GuiObject } = {}

local function computeAllowed(): boolean
	if player:GetAttribute(Zone.ATTRIBUTE) ~= true then
		return false
	end
	local char = player.Character
	local hum = current
	if not (char and hum and hum.Parent == char) then
		return false
	end
	local hrp = char:FindFirstChild("HumanoidRootPart")
	if not (hrp and hrp:IsA("BasePart")) then
		return false
	end
	if not Zone.inZone(hrp.Position) then
		return false
	end
	return Zone.lockReason(player, char, hum, hrp) == nil
end

local function refreshButtons()
	for _, b in ipairs(jumpButtons) do
		if b.Parent then
			b.Visible = gymAllowed
			b.Active = gymAllowed
		end
	end
end

local conns: { RBXScriptConnection } = {}

-- Zone enter/exit log (client side). Logs the reason when jumping stays off although the root is in the zone.
local function logZoneClient(allowed: boolean)
	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if allowed then
		print(("RACNOJUMP|ZONE|enter|%s|client"):format(player.Name))
		return
	end
	local reason = "unknown"
	if hrp and hrp:IsA("BasePart") then
		if not Zone.inZone(hrp.Position) then
			reason = ("leftzone@%.1f,%.1f,%.1f"):format(hrp.Position.X, hrp.Position.Y, hrp.Position.Z)
		elseif player:GetAttribute(Zone.ATTRIBUTE) ~= true then
			reason = "server-attribute-off"
		else
			reason = "lock:" .. tostring(Zone.lockReason(player, char, current, hrp))
		end
	end
	print(("RACNOJUMP|ZONE|exit|%s|client|reason=%s"):format(player.Name, reason))
end

local function clamp(hum: Humanoid)
	if gymAllowed then
		return
	end
	if hum.UseJumpPower ~= true then
		hum.UseJumpPower = true
	end
	if hum.JumpPower ~= 0 then
		hum.JumpPower = 0
	end
	if hum.JumpHeight ~= 0 then
		hum.JumpHeight = 0
	end
	if hum.Jump then
		hum.Jump = false
	end
	if hum:GetStateEnabled(JUMPING) then
		hum:SetStateEnabled(JUMPING, false)
	end
end

local function dropConns()
	for _, c in ipairs(conns) do
		c:Disconnect()
	end
	table.clear(conns)
end

local function lock(char: Model)
	local hum = char:FindFirstChildOfClass("Humanoid") or char:WaitForChild("Humanoid", 15)
	if not (hum and hum:IsA("Humanoid")) or player.Character ~= char then
		return
	end
	dropConns()
	current = hum
	clamp(hum)
	table.insert(conns, hum:GetPropertyChangedSignal("JumpPower"):Connect(function()
		if gymAllowed then
			return
		end
		if hum.JumpPower ~= 0 then
			hum.JumpPower = 0
		end
	end))
	table.insert(conns, hum:GetPropertyChangedSignal("JumpHeight"):Connect(function()
		if gymAllowed then
			return
		end
		if hum.JumpHeight ~= 0 then
			hum.JumpHeight = 0
		end
	end))
	table.insert(conns, hum:GetPropertyChangedSignal("UseJumpPower"):Connect(function()
		if gymAllowed then
			return
		end
		if hum.UseJumpPower ~= true then
			hum.UseJumpPower = true
			clamp(hum)
		end
	end))
	table.insert(conns, hum:GetPropertyChangedSignal("Jump"):Connect(function()
		if gymAllowed then
			return
		end
		if hum.Jump then
			hum.Jump = false
		end
	end))
	print(("RACNOJUMP|CLIENT|locked|%s"):format(player.Name))
end

player.CharacterAdded:Connect(function(char)
	task.spawn(lock, char)
end)
if player.Character then
	task.spawn(lock, player.Character)
end

-- Default controls ask to jump through JumpRequest; clear the flag straight away.
UserInputService.JumpRequest:Connect(function()
	local hum = current
	if gymAllowed then
		return
	end
	if hum and hum.Jump then
		hum.Jump = false
	end
end)

-- Sink only the jump action (leaves Space/ButtonA free for the START screen and UI).
pcall(function()
	ContextActionService:BindActionAtPriority("RacNoJumpSink", function()
		if gymAllowed then
			return Enum.ContextActionResult.Pass
		end
	local hum = current
		if hum and hum.Jump then
			hum.Jump = false
		end
		return Enum.ContextActionResult.Sink
	end, false, Enum.ContextActionPriority.High.Value + 500, Enum.PlayerActions.CharacterJump)
end)

-- Safety net at 10 Hz on Heartbeat (off RenderStepped critical path); Jump/JumpPower/JumpHeight
-- property signals, JumpRequest, and the CAS CharacterJump sink still clamp immediately.
local njAccum = 0
RunService.Heartbeat:Connect(function(dt)
	njAccum += dt
	-- while jumping is allowed (or the server says it is), re-check every frame so leaving the zone
	-- or a lock starting re-locks on the same tick; otherwise keep the old 10 Hz safety net
	if not (gymAllowed or player:GetAttribute(Zone.ATTRIBUTE) == true) and njAccum < 0.1 then
		return
	end
	njAccum = 0
	local hum = current
	if hum and hum.Parent then
		local allowed = computeAllowed()
		if allowed ~= gymAllowed then
			gymAllowed = allowed
			logZoneClient(allowed)
			if allowed then
				-- entering: mirror the server (UseJumpPower true, JumpPower 50, Jumping on)
				hum.UseJumpPower = true
				hum.JumpPower = Zone.GYM_JUMP_POWER
				if hum.JumpHeight ~= 7.2 then
					hum.JumpHeight = 7.2
				end
				hum:SetStateEnabled(JUMPING, true)
			else
				clamp(hum) -- leaving or locked: back to 0 on this same tick
			end
			refreshButtons()
		elseif allowed then
			if hum.UseJumpPower ~= true then
				hum.UseJumpPower = true
			end
			if hum.JumpPower ~= Zone.GYM_JUMP_POWER then
				hum.JumpPower = Zone.GYM_JUMP_POWER
			end
			if not hum:GetStateEnabled(JUMPING) then
				hum:SetStateEnabled(JUMPING, true)
			end
		else
			clamp(hum)
		end
	end
end)

-- React at once to the server attribute and to local lock signals (the 10 Hz loop is the fallback).
local function recheck()
local hum = current
if not (hum and hum.Parent) then
return
end
local allowed = computeAllowed()
if allowed ~= gymAllowed then
gymAllowed = allowed
logZoneClient(allowed)
if allowed then
	hum.UseJumpPower = true
	hum.JumpPower = Zone.GYM_JUMP_POWER
	if hum.JumpHeight ~= 7.2 then
		hum.JumpHeight = 7.2
	end
	hum:SetStateEnabled(JUMPING, true)
else
	clamp(hum)
end
refreshButtons()
end
end
player:GetAttributeChangedSignal(Zone.ATTRIBUTE):Connect(recheck)
player:GetAttributeChangedSignal("DanControlsLocked"):Connect(recheck)
player:GetAttributeChangedSignal("RacIntroDone"):Connect(recheck)

-- Mobile: hide the jump button (it is created by the default TouchGui, sometimes late).
local function hideJump(gui: Instance)
	if gui.Name == "JumpButton" and gui:IsA("GuiObject") then
		table.insert(jumpButtons, gui)
		gui.Visible = gymAllowed
		gui.Active = gymAllowed
	end
end
task.spawn(function()
	local pg = player:WaitForChild("PlayerGui")
	for _, d in ipairs(pg:GetDescendants()) do
		hideJump(d)
	end
	pg.DescendantAdded:Connect(hideJump)
end)

print("RACNOJUMP|CLIENT|ready")
