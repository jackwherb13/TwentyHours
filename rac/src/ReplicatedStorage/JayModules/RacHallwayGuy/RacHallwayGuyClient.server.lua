-- RacHallwayGuyClient (Script, RunContext = Client)  -- Grok Bot "RAC builder", Dec 17 2026 (hg1)
-- Motion and voice for Workspace.RacHallwayGuy (built by the RacHallwayGuy server script), on THIS client only:
--   * very slow breathing (torso, neck and head rock a hair around the pelvis) and a slow, lazy head sway;
--   * within 12 studs his head SNAPS round to stare at you (fast), and drifts back slowly once you leave;
--   * voice: the Sound HallwayGuyVoice in his head plays once when you first come within 10 studs, then re-arms
--     after 20 s (it plays again the next time you step inside 10 studs). Skipped cleanly while VOICE_ID is 0.
-- No lights, no GUIs. Output lines: RACHALLGUY|CLIENT|...
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local SNAP_DIST = 12
local VOICE_DIST = 10
local VOICE_REARM = 20

local function log(fmt, ...)
	print("RACHALLGUY|CLIENT|" .. string.format(fmt, ...))
end

local m = workspace:WaitForChild("RacHallwayGuy", 240)
if not m then
	log("FAILED|Workspace.RacHallwayGuy never appeared")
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
		local g = d:GetAttribute("HgGroup")
		if g == "upper" or g == "head" then
			table.insert(parts, d)
			table.insert(base, d.CFrame)
			table.insert(groups, g)
		end
	end
end
local voice = m:FindFirstChild("HallwayGuyVoice", true)
local voiceReady = m:GetAttribute("VoiceReady") == true and voice ~= nil and voice:IsA("Sound") and voice.SoundId ~= ""
log("READY|%d moving parts|voice %s", #parts, voiceReady and "ready" or "missing id (skipped)")

local UP = Vector3.yAxis
local function about(p, axis, ang)
	return CFrame.new(p) * CFrame.fromAxisAngle(axis, ang) * CFrame.new(-p)
end
local yaw, pitch = 0, 0
local looking = false
local inVoice = false
local armedAt = 0
local skipLogged = false
local cfs = table.create(#parts)
local localPlayer = Players.LocalPlayer
local cachedHrp = localPlayer.Character and localPlayer.Character:FindFirstChild("HumanoidRootPart")
localPlayer.CharacterAdded:Connect(function(ch)
	cachedHrp = ch:WaitForChild("HumanoidRootPart", 10)
end)
localPlayer.CharacterRemoving:Connect(function()
	cachedHrp = nil
end)
local gameStartedCached = ReplicatedStorage:GetAttribute("RacGameStarted") == true
ReplicatedStorage:GetAttributeChangedSignal("RacGameStarted"):Connect(function()
	gameStartedCached = ReplicatedStorage:GetAttribute("RacGameStarted") == true
end)

RunService.RenderStepped:Connect(function(dt)
	local cam = workspace.CurrentCamera
	if not cam or not m.Parent then
		return
	end
	local camDist = (cam.CFrame.Position - neck).Magnitude
	if camDist > 50 then
		return
	end
	local now = os.clock()
	local breath = math.sin(now * 2 * math.pi / 5.2) * 0.012

	local tgtYaw = math.sin(now * 2 * math.pi / 9.0) * 0.06 -- lazy idle sway
	local tgtPitch = math.sin(now * 2 * math.pi / 13.0) * 0.03
	local hrp = (gameStartedCached and cachedHrp and cachedHrp.Parent) and cachedHrp or nil
	local dist = math.huge
	if hrp then
		local target = hrp.Position + Vector3.new(0, 1.5, 0) -- roughly the player's face
		local d = target - neck
		dist = (hrp.Position - neck).Magnitude
		if dist < SNAP_DIST then
			local flat = Vector3.new(d.X, 0, d.Z)
			if flat.Magnitude > 0.1 then
				local u = flat.Unit
				tgtYaw = math.clamp(math.atan2(headFlat:Cross(u).Y, headFlat:Dot(u)), -1.35, 1.35)
				tgtPitch = -math.clamp(math.atan2(d.Y, flat.Magnitude), -0.5, 0.6) -- negative about his side axis = chin up
			end
			if not looking then
				looking = true
				log("SNAP|player within %.1f studs", dist)
			end
		else
			looking = false
		end

		-- voice: once on entering 10 studs, re-armed 20 s after it played
		if dist < VOICE_DIST then
			if not inVoice then
				inVoice = true
				if voiceReady then
					if now >= armedAt then
						armedAt = now + VOICE_REARM
						voice.PlaybackSpeed = 1
						voice:Play()
						log("VOICE|played at %.1f studs|re-arms in %ds", dist, VOICE_REARM)
					end
				elseif not skipLogged then
					skipLogged = true
					log("VOICE missing id|playback skipped")
				end
			end
		else
			inVoice = false
		end
	end
	local k = looking and (1 - math.exp(-dt * 24)) or (1 - math.exp(-dt * 1.1))
	yaw += (tgtYaw - yaw) * k
	pitch += (tgtPitch - pitch) * k

	local U = about(spine, side, breath)
	local Hh = about(neck, UP, yaw) * about(neck, side, pitch)
	for i, p in ipairs(parts) do
		if groups[i] == "head" then
			cfs[i] = U * Hh * base[i]
		else
			cfs[i] = U * base[i]
		end
	end
	workspace:BulkMoveTo(parts, cfs, Enum.BulkMoveMode.FireCFrameChanged)
end)
