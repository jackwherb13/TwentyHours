-- RacScreenShake (ModuleScript) -- shared jump-scare screen shake server API (shake1)
-- Server usage:
--   local RacScreenShake = require(ReplicatedStorage:WaitForChild("JayModules"):WaitForChild("RacScreenShake"))
--   RacScreenShake.Shake(player, "SourceName", intensity?, duration?)
-- Fires ReplicatedStorage.RacScreenShakeEvent to that player only, and logs:
--   RACSHAKE|fired source=<src> player=<name>
-- Hard rules: no Lights, no Neon, no GUI glow, no new sounds, no "door" in any new instance name.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local REMOTE_NAME = "RacScreenShakeEvent"
local RacScreenShake = {}

local function ensureRemote()
	local existing = ReplicatedStorage:FindFirstChild(REMOTE_NAME)
	if existing and existing:IsA("RemoteEvent") then
		return existing
	end
	if RunService:IsServer() then
		local ev = Instance.new("RemoteEvent")
		ev.Name = REMOTE_NAME
		ev.Parent = ReplicatedStorage
		return ev
	end
	return ReplicatedStorage:WaitForChild(REMOTE_NAME, 30)
end

local remote = ensureRemote()

function RacScreenShake.Shake(player, source, intensity, duration)
	if not RunService:IsServer() then
		return
	end
	if typeof(player) ~= "Instance" or not player:IsA("Player") then
		return
	end
	if not remote or not remote.Parent then
		remote = ensureRemote()
	end
	if not remote then
		return
	end
	local src = tostring(source or "Unknown")
	local inten = tonumber(intensity) or 1.0
	local dur = tonumber(duration) or 0.5
	remote:FireClient(player, src, inten, dur)
	print(("RACSHAKE|fired source=%s player=%s"):format(src, player.Name))
end

return RacScreenShake
