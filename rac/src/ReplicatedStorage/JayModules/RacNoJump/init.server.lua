-- RacNoJump (server): the player can never jump, except inside the RAC volleyball gym jump zone
-- (GymJumpZone module; gym-only parkour). Inside the zone and with no other lock active, the player gets
-- UseJumpPower true, JumpPower 50 and the Jumping state on, and the attribute RacGymJump = true is set so
-- the client allows jumping too. Everywhere else, and whenever another lock is active, the old lock applies.
-- JumpPower/JumpHeight are pinned to 0 and the Jumping state is switched off on every
-- player character (spawn + every respawn). Other systems restore jumping on purpose
-- (RacIntro release, SpawnFix unfreeze, DanCarry release, ClientEffects controls-on,
-- RacBasementScares unfreeze, RacKyle leaving the training room), so this re-clamps
-- whenever JumpPower/JumpHeight change and re-checks every Heartbeat, because
-- SetStateEnabled has no change signal.
-- Only player characters are touched: NPCs (Dan, Jay, interns, Kyle) are never looked at.
-- Walking, sprinting, stairs (step-up, not jumping) and sitting/hiding are untouched.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local JUMPING = Enum.HumanoidStateType.Jumping
local Zone = require(script:WaitForChild("GymJumpZone"))

-- Per-player gym state: allowed = zone says jumping is on; lastLog = os.clock of last enter/exit line.
local gym: { [Player]: { allowed: boolean, lastLog: number } } = {}

local function logZone(plr: Player, kind: string, reason: string?)
	local g = gym[plr]
	if not g then
		return
	end
	local now = os.clock()
	if now - g.lastLog < 2 then
		return
	end
	g.lastLog = now
	if reason then
		print(("RACNOJUMP|ZONE|%s|%s|reason=%s"):format(kind, plr.Name, reason))
	else
		print(("RACNOJUMP|ZONE|%s|%s"):format(kind, plr.Name))
	end
end

-- Why jumping is off for this player right now (for the exit log).
local function zoneExitReason(plr: Player, hum: Humanoid): string
	local char = hum.Parent
	if not (char and char:IsA("Model")) then
		return "nocharacter"
	end
	local hrp = char:FindFirstChild("HumanoidRootPart")
	if not (hrp and hrp:IsA("BasePart")) then
		return "noroot"
	end
	if not Zone.inZone(hrp.Position) then
		return ("leftzone@%.1f,%.1f,%.1f"):format(hrp.Position.X, hrp.Position.Y, hrp.Position.Z)
	end
	return "lock:" .. tostring(Zone.lockReason(plr, char, hum, hrp))
end

-- Server decides: in the zone, and no other lock active.
local function gymAllows(plr: Player, hum: Humanoid): boolean
	local char = hum.Parent
	if not (char and char:IsA("Model")) then
		return false
	end
	local hrp = char:FindFirstChild("HumanoidRootPart")
	if not (hrp and hrp:IsA("BasePart")) then
		return false
	end
	if not Zone.inZone(hrp.Position) then
		return false
	end
	return Zone.lockReason(plr, char, hum, hrp) == nil
end

local function applyGym(plr: Player, hum: Humanoid, allowed: boolean)
	if allowed then
		if hum.UseJumpPower ~= true then
			hum.UseJumpPower = true
		end
		if hum.JumpPower ~= Zone.GYM_JUMP_POWER then
			hum.JumpPower = Zone.GYM_JUMP_POWER
		end
		if not hum:GetStateEnabled(JUMPING) then
			hum:SetStateEnabled(JUMPING, true)
		end
	end
	if plr:GetAttribute(Zone.ATTRIBUTE) ~= allowed then
		plr:SetAttribute(Zone.ATTRIBUTE, allowed)
	end
end

-- Re-evaluate one player now (every 0.2 s, and right away when a lock signal changes).
local evaluate: { [Humanoid]: () -> () } = {}

local tracked: { [Humanoid]: { conns: { RBXScriptConnection }, name: string } } = {}

local function clamp(hum: Humanoid)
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

local function untrack(hum: Humanoid)
	local t = tracked[hum]
	if not t then
		return
	end
	tracked[hum] = nil
	evaluate[hum] = nil
	for _, c in ipairs(t.conns) do
		c:Disconnect()
	end
end

local function lock(hum: Humanoid, plr: Player)
	if tracked[hum] then
		local ev = evaluate[hum]
		if ev then ev() else clamp(hum) end
		return
	end
	local conns: { RBXScriptConnection } = {}
	tracked[hum] = { conns = conns, name = plr.Name }
	local g = gym[plr]
	if not g then
		g = { allowed = false, lastLog = -10 }
		gym[plr] = g
	end
	local function eval()
		if not hum.Parent then
			return
		end
		local allowed = gymAllows(plr, hum)
		if allowed ~= g.allowed then
			g.allowed = allowed
			if not allowed then
				clamp(hum) -- leaving: lock again on this same tick
			end
			applyGym(plr, hum, allowed)
			logZone(plr, allowed and "enter" or "exit", if allowed then nil else zoneExitReason(plr, hum))
		elseif allowed then
			applyGym(plr, hum, true)
		else
			clamp(hum)
			applyGym(plr, hum, false)
		end
	end
	evaluate[hum] = eval
	g.allowed = false
	eval()
	for _, attr in ipairs({ "DanControlsLocked", "RacIntroDone" }) do
		table.insert(conns, plr:GetAttributeChangedSignal(attr):Connect(eval))
	end
	local charModel = hum.Parent
	if charModel then
		for _, attr in ipairs({ "MonsterCaptured", "DanCaptured" }) do
			table.insert(conns, charModel:GetAttributeChangedSignal(attr):Connect(eval))
		end
	end
	table.insert(conns, hum:GetPropertyChangedSignal("WalkSpeed"):Connect(function()
		if g.allowed and hum.WalkSpeed <= 0 then
			eval()
		end
	end))
	table.insert(conns, hum:GetPropertyChangedSignal("JumpPower"):Connect(function()
		if g.allowed then
			return
		end
		if hum.JumpPower ~= 0 then
			hum.JumpPower = 0
		end
	end))
	table.insert(conns, hum:GetPropertyChangedSignal("JumpHeight"):Connect(function()
		if g.allowed then
			return
		end
		if hum.JumpHeight ~= 0 then
			hum.JumpHeight = 0
		end
	end))
	table.insert(conns, hum:GetPropertyChangedSignal("UseJumpPower"):Connect(function()
		if g.allowed then
			return
		end
		if hum.UseJumpPower ~= true then
			hum.UseJumpPower = true
			clamp(hum)
		end
	end))
	table.insert(conns, hum.AncestryChanged:Connect(function()
		if not hum:IsDescendantOf(game) then
			untrack(hum)
		end
	end))
	print(("RACNOJUMP|SERVER|locked|%s|JumpPower %.1f|JumpHeight %.1f|Jumping state %s"):format(
		plr.Name, hum.JumpPower, hum.JumpHeight, tostring(hum:GetStateEnabled(JUMPING))))
end

local function onCharacter(plr: Player, char: Model)
	local hum = char:FindFirstChildOfClass("Humanoid") or char:WaitForChild("Humanoid", 15)
	if hum and hum:IsA("Humanoid") and char.Parent then
		lock(hum, plr)
	end
end

local function onPlayer(plr: Player)
	plr.CharacterAdded:Connect(function(char)
		task.spawn(onCharacter, plr, char)
	end)
	plr.CharacterRemoving:Connect(function(char)
		local hum = char:FindFirstChildOfClass("Humanoid")
		if hum then
			untrack(hum)
		end
	end)
	if plr.Character then
		task.spawn(onCharacter, plr, plr.Character)
	end
end

Players.PlayerAdded:Connect(onPlayer)
Players.PlayerRemoving:Connect(function(plr)
	gym[plr] = nil
	for hum, t in pairs(tracked) do
		if t.name == plr.Name and (not hum.Parent or hum.Parent.Parent == nil) then
			untrack(hum)
		end
	end
end)
for _, plr in ipairs(Players:GetPlayers()) do
	onPlayer(plr)
end

-- Catch anything that re-enables the Jumping state (no change signal for that).
-- Property changes (JumpPower/JumpHeight/UseJumpPower) are clamped instantly by signals above;
-- 5 Hz safety poll avoids 60 Hz C-bridge calls per player.
local njAccum = 0
RunService.Heartbeat:Connect(function(dt)
	njAccum += dt
	if njAccum < 0.2 then
		return
	end
	njAccum = 0
	for hum in pairs(tracked) do
		if not hum.Parent then
			untrack(hum)
		else
			local ev = evaluate[hum]
			if ev then
				ev()
			else
				clamp(hum)
			end
			end
	end
end)

print("RACNOJUMP|SERVER|ready")
print("RACNOJUMP|gymzone|zones|" .. Zone.describe())
