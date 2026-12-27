--[[
	Script: RemotesBootstrap
	Place in: ServerScriptService.20HoursDan.RemotesBootstrap

	IMPORTANT: Name this so it runs before DanAI
	(e.g. keep the name "RemotesBootstrap", or prefix "0_" / "A_").

	Ensures ReplicatedStorage.20HoursDan exists with:
	  - Remotes/* RemoteEvents (client camera / blackout / controls)
	  - EscortArriveNearDan / EndEscortFocus BindableEvents (server ↔ server)
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

-- Older Team Create places preserve scripts outside the current Rojo manifest.
-- Retire only the known NPC scripts without deleting any Studio instances.
local server = game:GetService("ServerScriptService")
for _, item in ipairs({{"20HoursDan","InternSystem"},{"JayServer","InternAnimator"},{"JayServer","InternAppearance"}}) do
	local folder = server:FindFirstChild(item[1])
	local legacy = folder and folder:FindFirstChild(item[2])
	if legacy and legacy:IsA("Script") then legacy.Enabled = false end
end

local FOLDER = "20HoursDan"
local REMOTE_NAMES = {
	"FocusDanHands",
	"EndFocusDanHands",
	"StartBlackout",
	"SetControlsEnabled",
	"BikeSting", -- FireClient(start: boolean) loop bike audio until death
}
local BINDABLE_NAMES = {
	"EscortArriveNearDan",
	"EndEscortFocus",
}

local shared = ReplicatedStorage:FindFirstChild(FOLDER)
if not shared then
	shared = Instance.new("Folder")
	shared.Name = FOLDER
	shared.Parent = ReplicatedStorage
end

local remotes = shared:FindFirstChild("Remotes")
if not remotes then
	remotes = Instance.new("Folder")
	remotes.Name = "Remotes"
	remotes.Parent = shared
end

for _, name in REMOTE_NAMES do
	if not remotes:FindFirstChild(name) then
		local ev = Instance.new("RemoteEvent")
		ev.Name = name
		ev.Parent = remotes
	end
end

for _, name in BINDABLE_NAMES do
	if not shared:FindFirstChild(name) then
		local be = Instance.new("BindableEvent")
		be.Name = name
		be.Parent = shared
	end
end

print("[20HoursDan] Remotes + Bindables ready under ReplicatedStorage." .. FOLDER)
