-- RacBasementWhisper (Script, Server)  -- WOR-39 npc hint  -- Grok Bot, Dec 22 2026
-- Gabe (Dec 23 2026, 11:40 AM PT), FINAL SPEC: the red-shorts guy's whisper gives ONLY the men's VB locker room code.
-- The subtitle is ONE line: "the locker room code... 2 5 1 3 4" (digits spaced). The safe-colour line and all colour
-- lookups (RacGolfSafeSeq) are removed, and there is no Jay office code.
-- Locker code, read live on each Listen: workspace attribute RacMvbCode (set by RacNorthEast2), then
-- LOCKER_CODES.MVB_LockerEntry from RacDetails' source, then the fallback 25134. Never nil.
-- Adds, without changing his existing behaviour (idle motion, head snap, voice stay in RacHallwayGuy/RacHallwayGuyClient):
--   * a ProximityPrompt "Listen" on his BodyHitbox (RequiresLineOfSight true, MaxActivationDistance 6);
--   * on trigger, sends the line to that player only through ReplicatedStorage.RacWhisperEvent. The client module
--     RacWhisperSubtitle (RunContext = Client) shows it as a ScreenGui subtitle (~9 s). No BillboardGui / world text.
-- Horror rules: no lights, no Neon, no forbidden word in any name.
-- Logs: RACWHISPER|READY|..., RACWHISPER|SHOWN|<player>|code=<src>, RACCODE|MENSLOCKER|hint=basement_npc.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

if not RunService:IsServer() then
	return
end
if workspace:GetAttribute("RacBasementWhisperStarted") then
	return
end
workspace:SetAttribute("RacBasementWhisperStarted", true)

local SHOW_SECONDS = 9
local COOLDOWN_SECONDS = 10 -- per player; triggers during the cooldown are ignored and not logged

-- lockeronly-1: the code is always available. RacMvbCode, then RacDetails source, then 25134.
local FALLBACK_MVB_CODE = "25134" -- RacDetails LOCKER_CODES.MVB_LockerEntry
local function detailsSourceCode()
	local ok, m = pcall(function()
		local det = script.Parent:FindFirstChild("RacDetails")
		if not det then
			return nil
		end
		local containers = {}
		if det:IsA("LuaSourceContainer") then
			table.insert(containers, det)
		end
		for _, d in ipairs(det:GetDescendants()) do
			if d:IsA("LuaSourceContainer") then
				table.insert(containers, d)
			end
		end
		for _, c in ipairs(containers) do
			local found = string.match(c.Source, 'MVB_LockerEntry%s*=%s*"(%d+)"')
			if found then
				return found
			end
		end
		return nil
	end)
	if ok and type(m) == "string" then
		return m
	end
	return nil
end

-- returns digits string (never nil), plus where it came from
local function readLockerCode()
	local c = workspace:GetAttribute("RacMvbCode")
	if type(c) == "number" then
		c = tostring(c)
	end
	if type(c) == "string" then
		local digits = string.gsub(c, "%D", "")
		if digits ~= "" then
			return digits, "RacMvbCode"
		end
	end
	local m = detailsSourceCode()
	if m then
		return m, "RacDetails.Source"
	end
	return FALLBACK_MVB_CODE, "fallback25134"
end

-- lockeronly-1: one subtitle line
local function hintLine(code)
	local digits = {}
	for d in string.gmatch(code or "", "%d") do
		table.insert(digits, d)
	end
	return "the locker room code... " .. table.concat(digits, " ")
end

local guy = workspace:WaitForChild("RacHallwayGuy", 240)
if not guy then
	print("RACWHISPER|ERROR|Workspace.RacHallwayGuy not found after 240s; no Listen prompt")
	return
end
do
	local t0 = os.clock()
	while not guy:GetAttribute("Built") and os.clock() - t0 < 30 do
		task.wait(0.2)
	end
end
local anchor = guy:FindFirstChild("BodyHitbox") or guy:FindFirstChild("Cranium", true) or guy:FindFirstChildWhichIsA("BasePart", true)
if not anchor then
	print("RACWHISPER|ERROR|no part on RacHallwayGuy to hold the prompt")
	return
end

local prompt = anchor:FindFirstChild("ListenPrompt") or Instance.new("ProximityPrompt")
prompt.Name = "ListenPrompt"
prompt.ActionText = "Listen"
prompt.ObjectText = ""
prompt.KeyboardKeyCode = Enum.KeyCode.E
prompt.HoldDuration = 0.5
prompt.MaxActivationDistance = 6
prompt.RequiresLineOfSight = true
prompt.Enabled = true
prompt.Parent = anchor

local lastByUser = {}

-- whispergui-1: per-player subtitle through a RemoteEvent (only the listening player's client gets it)
local REMOTE_NAME = "RacWhisperEvent"
local whisperEvent = ReplicatedStorage:FindFirstChild(REMOTE_NAME)
if whisperEvent and not whisperEvent:IsA("RemoteEvent") then
	whisperEvent = nil
end
if not whisperEvent then
	whisperEvent = Instance.new("RemoteEvent")
	whisperEvent.Name = REMOTE_NAME
	whisperEvent.Parent = ReplicatedStorage
end

local function showFor(player, line, src)
	whisperEvent:FireClient(player, line, SHOW_SECONDS)
	print(("RACWHISPER|SHOWN|%s|code=%s"):format(player.Name, tostring(src)))
end

prompt.Triggered:Connect(function(player)
	if not player then
		return
	end
	local now = os.clock()
	if (lastByUser[player.UserId] or -math.huge) + COOLDOWN_SECONDS > now then
		return
	end
	lastByUser[player.UserId] = now
	local code, src = readLockerCode() -- read fresh at Triggered time, never nil
	if not player.Parent then
		return
	end
	showFor(player, hintLine(code), src)
	print("RACCODE|MENSLOCKER|hint=basement_npc")
end)

Players.PlayerRemoving:Connect(function(player)
	lastByUser[player.UserId] = nil
end)

task.spawn(function()
	task.wait(2)
	local code, src = readLockerCode()
	print(("RACWHISPER|READY|Listen prompt on %s|locker code %s (%s)|line %s"):format(anchor:GetFullName(), tostring(code), src, hintLine(code)))
	if src ~= "RacMvbCode" then
		print(("RACWHISPER|WARN|RacMvbCode attribute missing at READY; using %s=%s"):format(src, tostring(code)))
	end
end)
