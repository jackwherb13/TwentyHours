-- Script (RunContext = Client): ReplicatedStorage/JayModules/RacNE2DreadClient  (added by Grok Bot, Dec 16 2026, 8:58 PM)
-- The office chair "WatchingChair" (built by RacNE2Dread on the server) slowly turns and creeps toward the player
-- only while the player is NOT looking at it (camera look vs direction to the chair). Movement is local to this client.
-- No lights, no GUI, no Lighting changes.

local Players = game:GetService("Players")

-- NE2 debug log flag (Dec 21 2026): chatty NE2 debug prints are off by default. Turn them back on with
-- workspace attribute NE2Debug = true (Studio: Workspace > Attributes), or set NE2_DEBUG = true here.
local NE2_DEBUG = false
local function dbg(...)
	if NE2_DEBUG or workspace:GetAttribute("NE2Debug") == true then print(...) end
end
local player = Players.LocalPlayer
local tour = workspace:WaitForChild("RAC_Tour", 120)
local root = tour and tour:WaitForChild("NorthEast2", 120)
local office = root and root:WaitForChild("Office", 60)
local dread = office and office:WaitForChild("Dread", 120)
local chair = dread and dread:WaitForChild("WatchingChair", 30)
if not (chair and chair:IsA("Model")) then
	print("NE2|DREADSFX client: WatchingChair not found; chair scare off")
	return
end

local home = chair:GetPivot()
local homePos = home.Position
-- static files (Dec 17 2026): the server may move the chair to where Gabe put it in Studio after we read "home"
local function rehome() home = chair:GetPivot(); homePos = home.Position end
if root then root:GetAttributeChangedSignal("RacNE2Bound_D"):Connect(rehome) end
local moves = 0
local lastMove = 0

local function seen(cam, pos)
	local to = pos - cam.CFrame.Position
	if to.Magnitude < 0.1 then return true end
	local dot = cam.CFrame.LookVector:Dot(to.Unit)
	if dot < 0.55 then return false end -- outside a ~55 degree cone: not looked at
	-- in front of the camera: still "not seen" if a wall is between
	local rp = RaycastParams.new()
	rp.FilterType = Enum.RaycastFilterType.Exclude
	local ex = { chair }
	if player.Character then table.insert(ex, player.Character) end
	rp.FilterDescendantsInstances = ex
	local hit = workspace:Raycast(cam.CFrame.Position, to, rp)
	return hit == nil or (hit.Position - pos).Magnitude < 2.5
end

print("NE2|DREADSFX client: watching chair ready at " .. tostring(homePos))
while chair.Parent do
	task.wait(0.5)
	local cam = workspace.CurrentCamera
	local char = player.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if cam and hrp then
		local pos = chair:GetPivot().Position
		local dist = (Vector3.new(hrp.Position.X, pos.Y, hrp.Position.Z) - pos).Magnitude
		local now = os.clock()
		if dist < 40 and dist > 3 and now - lastMove > 2.5 and not seen(cam, pos + Vector3.new(0, 1.8, 0)) then
			lastMove = now
			-- face the player, and creep up to 0.35 studs toward them, never more than 4 studs from home
			local target = Vector3.new(hrp.Position.X, pos.Y, hrp.Position.Z)
			local dir = target - pos
			local step = dir.Magnitude > 0.05 and dir.Unit * math.min(0.35, dir.Magnitude) or Vector3.zero
			local newPos = pos + step
			local fromHome = newPos - homePos
			if fromHome.Magnitude > 4 then newPos = homePos + fromHome.Unit * 4 end
			local look = Vector3.new(hrp.Position.X, newPos.Y, hrp.Position.Z)
			local goal = (look - newPos).Magnitude > 0.05 and CFrame.lookAt(newPos, look) or CFrame.new(newPos)
			local start = chair:GetPivot()
			local steps = 12
			for i = 1, steps do
				chair:PivotTo(start:Lerp(goal, i / steps))
				task.wait(0.08)
			end
			moves += 1
			chair:SetAttribute("MovedAt", now) -- server plays the quiet chair creak
			if moves % 3 == 1 then
				dbg(("NE2|DREADSFX client watchingchair moved #%d (unseen), %.1f studs from home"):format(moves, (newPos - homePos).Magnitude))
			end
		elseif dist > 60 and (pos - homePos).Magnitude > 0.05 then
			chair:PivotTo(home) -- player far away: back to where it started
		end
	end
end
