-- RacJumpDiag (client): jump-feel diagnostics for the RAC gym. Read-only; changes nothing.
-- Once a second:  JUMPDIAG|grav=..|useJP=..|JP=..|JH=..|hip=..|scale=..|state=..|gym=..|rootY=..
-- Once per jump:  JUMPDIAG|JUMP|rise=..|air=..|vyMax=..|from=..|to=..|apexState=..|grav=..|JP=..
-- Baseline JumpPower 50, gravity 196.2: rise about 6.37, air about 0.51 s, vyMax about 50.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local player = Players.LocalPlayer
local JUMPING = Enum.HumanoidStateType.Jumping
local FREEFALL = Enum.HumanoidStateType.Freefall

local function scaleOf(hum: Humanoid): string
	local v = hum:FindFirstChild("BodyHeightScale")
	if v and v:IsA("NumberValue") then
		return string.format("%.3f", v.Value)
	end
	return "n/a"
end

local function gymFlag(): string
	local a = player:GetAttribute("RacGymJump")
	return tostring(a == true)
end

type Jump = { t0: number, y0: number, apex: number, vyMax: number, apexState: string }

local function watch(char: Model)
	local hum = char:WaitForChild("Humanoid", 15)
	local hrp = char:WaitForChild("HumanoidRootPart", 15)
	if not (hum and hum:IsA("Humanoid") and hrp and hrp:IsA("BasePart")) then
		return
	end
	local jump: Jump? = nil
	local lastLog = 0
	local conn: RBXScriptConnection
	conn = RunService.Heartbeat:Connect(function()
		if player.Character ~= char or not hrp.Parent then
			conn:Disconnect()
			return
		end
		local now = os.clock()
		local y = hrp.Position.Y
		local vy = hrp.AssemblyLinearVelocity.Y
		local state = hum:GetState()

		if now - lastLog >= 1 then
			lastLog = now
			print(string.format(
				"JUMPDIAG|grav=%.1f|useJP=%s|JP=%.1f|JH=%.2f|hip=%.2f|scale=%s|state=%s|gym=%s|rootY=%.2f",
				workspace.Gravity, tostring(hum.UseJumpPower), hum.JumpPower, hum.JumpHeight,
				hum.HipHeight, scaleOf(hum), state.Name, gymFlag(), y))
		end

		if not jump then
			if state == JUMPING and vy > 5 then
				jump = { t0 = now, y0 = y, apex = y, vyMax = vy, apexState = state.Name }
			end
			return
		end
		local j = jump :: Jump
		if y > j.apex then
			j.apex = y
			j.apexState = state.Name
		end
		if vy > j.vyMax then
			j.vyMax = vy
		end
		-- Landed: back on the ground, or no longer airborne, or the character died.
		local airborne = state == JUMPING or state == FREEFALL
		if (not airborne and now - j.t0 > 0.05) or hum.Health <= 0 then
			jump = nil
			print(string.format(
				"JUMPDIAG|JUMP|rise=%.2f|air=%.2f|vyMax=%.1f|from=%.2f|to=%.2f|apexState=%s|grav=%.1f|JP=%.1f|gym=%s",
				j.apex - j.y0, now - j.t0, j.vyMax, j.y0, y, j.apexState, workspace.Gravity, hum.JumpPower, gymFlag()))
		elseif now - j.t0 > 6 then
			jump = nil
		end
	end)
end

player.CharacterAdded:Connect(function(char)
	task.spawn(watch, char)
end)
if player.Character then
	task.spawn(watch, player.Character)
end
print("JUMPDIAG|ready")
