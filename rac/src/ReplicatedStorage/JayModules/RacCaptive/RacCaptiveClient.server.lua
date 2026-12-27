-- RacCaptiveClient (Script, RunContext = Client)  -- Grok Bot "RAC builder", Dec 17 2026 (cap1)
-- Idle motion for Workspace.RacCaptive (built by the RacCaptive server script), on THIS client only:
--   * very slow breathing: the torso, neck and head rock a hair around the pelvis (arms stay on the bars);
--   * every 5-14 s a sharp head twitch, with the bars rattling quietly (Sound BarRattle, 10-stud range);
--   * within 9 studs his head slowly lifts and turns to look at you; it sinks back when you leave.
-- No lights, no GUIs, no sounds other than BarRattle. Output lines: RACCAPTIVE|CLIENT|...
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local function log(fmt, ...)
	print("RACCAPTIVE|CLIENT|" .. string.format(fmt, ...))
end

local m = workspace:WaitForChild("RacCaptive", 240)
if not m then
	log("FAILED|Workspace.RacCaptive never appeared")
	return
end
do
	local t0 = os.clock()
	while not m:GetAttribute("Built") and os.clock() - t0 < 30 do
		task.wait(0.2)
	end
end
local spine = m:GetAttribute("PivotSpine")
local neck = m:GetAttribute("PivotNeck")
local side = m:GetAttribute("AxisSide")
local headFlat = m:GetAttribute("HeadFwdFlat")
if typeof(spine) ~= "Vector3" or typeof(neck) ~= "Vector3" or typeof(side) ~= "Vector3" or typeof(headFlat) ~= "Vector3" then
	log("FAILED|pivot attributes missing")
	return
end
task.wait(0.5) -- let the last parts replicate

local parts, base, groups = {}, {}, {}
for _, d in ipairs(m:GetDescendants()) do
	if d:IsA("BasePart") then
		local g = d:GetAttribute("CapGroup")
		if g == "upper" or g == "head" then
			table.insert(parts, d)
			table.insert(base, d.CFrame)
			table.insert(groups, g)
		end
	end
end
local rattle = m:FindFirstChild("BarRattle", true)
log("READY|%d moving parts|rattle %s", #parts, rattle and "yes" or "no")

local UP = Vector3.yAxis
local function about(p, axis, ang)
	return CFrame.new(p) * CFrame.fromAxisAngle(axis, ang) * CFrame.new(-p)
end
local rng = Random.new()
local lift, yaw, twist = 0, 0, 0
local twitchLeft, twitchDir = 0, 1
local nextTwitch = os.clock() + rng:NextNumber(4, 8)
local looking = false
local cfs = table.create(#parts)
local localPlayer = Players.LocalPlayer
local cachedHrp = localPlayer.Character and localPlayer.Character:FindFirstChild("HumanoidRootPart")
localPlayer.CharacterAdded:Connect(function(ch)
	cachedHrp = ch:WaitForChild("HumanoidRootPart", 10)
end)
localPlayer.CharacterRemoving:Connect(function()
	cachedHrp = nil
end)

RunService.RenderStepped:Connect(function(dt)
	local cam = workspace.CurrentCamera
	if not cam or not m.Parent then
		return
	end
	local camDist = (cam.CFrame.Position - neck).Magnitude
	if camDist > 45 then
		return
	end
	local now = os.clock()
	local breath = math.sin(now * 2 * math.pi / 4.8) * 0.014

	local tgtLift, tgtYaw = 0, 0
	local hrp = (cachedHrp and cachedHrp.Parent) and cachedHrp or nil
	if hrp then
		local d = hrp.Position - neck
		if d.Magnitude < 9 then
			tgtLift = -0.42 -- negative about his left axis = chin up
			local flat = Vector3.new(d.X, 0, d.Z)
			if flat.Magnitude > 0.1 then
				local u = flat.Unit
				tgtYaw = math.clamp(math.atan2(headFlat:Cross(u).Y, headFlat:Dot(u)), -0.7, 0.7)
			end
			if not looking then
				looking = true
				log("LOOK|player within %.1f studs", d.Magnitude)
			end
		else
			looking = false
		end
	end
	local k = 1 - math.exp(-dt * 0.8)
	lift += (tgtLift - lift) * k
	yaw += (tgtYaw - yaw) * k

	if now >= nextTwitch then
		twitchLeft = 0.13
		twitchDir = rng:NextNumber() < 0.5 and -1 or 1
		nextTwitch = now + rng:NextNumber(5, 14)
		if rattle and camDist < 10 then
			rattle.PlaybackSpeed = rng:NextNumber(0.5, 0.62)
			rattle:Play()
		end
	end
	local tw = 0
	if twitchLeft > 0 then
		twitchLeft -= dt
		tw = twitchDir * 0.2
		twist += (tw - twist) * 0.6
	else
		twist += (0 - twist) * (1 - math.exp(-dt * 2.5))
	end

	local U = about(spine, side, breath)
	local H = about(neck, UP, yaw) * about(neck, side, lift) * about(neck, headFlat, twist)
	for i, p in ipairs(parts) do
		if groups[i] == "head" then
			cfs[i] = U * H * base[i]
		else
			cfs[i] = U * base[i]
		end
	end
	workspace:BulkMoveTo(parts, cfs, Enum.BulkMoveMode.FireCFrameChanged)
end)
