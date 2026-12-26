-- Ensures ReplicatedStorage.RacScreenShakeEvent is created at server boot.
local RunService = game:GetService("RunService")
if not RunService:IsServer() then
	return
end
require(script.Parent)
