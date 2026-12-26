-- helmet PaulsHelmet
-- RacPaulsHelmetClient (Script, RunContext = Client): click / F while "PaulsHelmet" is the selected hotbar item
-- asks the server to put it on. Also tells the server when a scare's screen shake happened, so the server can
-- halve that scare's stun and knock the helmet off. Read-only apart from its own remote and a small hint label.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

if not RunService:IsClient() then
	return
end

local player = Players.LocalPlayer
local ITEM = "PaulsHelmet"

local folder = ReplicatedStorage:WaitForChild("RacHelmetRemotes", 60)
if not folder then
	return
end
local UseHelmet = folder:WaitForChild("UseHelmet", 30)
local ScareSeen = folder:WaitForChild("ScareSeen", 30)
local stateFolder = ReplicatedStorage:WaitForChild("JayHotbarState", 60)

local lastInputAt = 0
UserInputService.InputBegan:Connect(function(input, gameProcessed)
	if gameProcessed or not stateFolder then
		return
	end
	if input.UserInputType ~= Enum.UserInputType.MouseButton1 and input.KeyCode ~= Enum.KeyCode.F then
		return
	end
	if stateFolder:GetAttribute("SelectedItem") ~= ITEM then
		return
	end
	local now = os.clock()
	if now - lastInputAt < 0.3 then
		return
	end
	lastInputAt = now
	UseHelmet:FireServer()
end)

-- scare detection: every RacScreenShake (server-fired or client-hooked catches) prints through this event path.
-- Listening to the same signals the shake client uses keeps other scripts untouched.
local lastSeen = 0
local function scare(src)
	local now = os.clock()
	if now - lastSeen < 0.3 then
		return
	end
	lastSeen = now
	if player:GetAttribute("RacHelmetArmed") == true then
		ScareSeen:FireServer(src)
	end
end

local function hookRemote(parentName, remoteName, src, filter)
	task.spawn(function()
		local parent = parentName and ReplicatedStorage:WaitForChild(parentName, 120) or ReplicatedStorage
		local ev = parent and parent:WaitForChild(remoteName, 120)
		if ev and ev:IsA("RemoteEvent") then
			ev.OnClientEvent:Connect(function(a)
				if not filter or filter(a) then
					scare(src or tostring(a))
				end
			end)
		end
	end)
end

hookRemote(nil, "RacScreenShakeEvent", nil)
hookRemote("JayRemotes", "JumpScare", "JayCatch", function(kind) return kind == "Catch" end)
task.spawn(function()
	local dan = ReplicatedStorage:WaitForChild("20HoursDan", 120)
	local remotes = dan and dan:WaitForChild("Remotes", 60)
	local fh = remotes and remotes:WaitForChild("FocusDanHands", 60)
	if fh and fh:IsA("RemoteEvent") then
		fh.OnClientEvent:Connect(function() scare("DanCatch") end)
	end
end)
hookRemote("RacNE2Remotes", "Scare", "JayOffice")
hookRemote(nil, "RacTrainerEat", "Kyle")
hookRemote(nil, "RacCrawlerJumpscare", "Crawler")
hookRemote(nil, "RacGrinManScare", "GrinMan")

-- small hint while the helmet is selected
local hint
task.spawn(function()
	local pg = player:WaitForChild("PlayerGui")
	local gui = Instance.new("ScreenGui")
	gui.Name = "RacHelmetHint"
	gui.ResetOnSpawn = false
	gui.Parent = pg
	hint = Instance.new("TextLabel")
	hint.BackgroundTransparency = 1
	hint.AnchorPoint = Vector2.new(0.5, 1)
	hint.Position = UDim2.new(0.5, 0, 1, -120)
	hint.Size = UDim2.fromOffset(420, 24)
	hint.Font = Enum.Font.GothamMedium
	hint.TextSize = 16
	hint.TextColor3 = Color3.fromRGB(220, 220, 225)
	hint.TextStrokeTransparency = 0.4
	hint.Text = ""
	hint.Parent = gui
	if stateFolder then
		local function refresh()
			if stateFolder:GetAttribute("SelectedItem") == ITEM then
				hint.Text = "Click or [F] to put on Paul's Helmet"
			elseif player:GetAttribute("RacWorn_PaulsHelmet") == true then
				hint.Text = player:GetAttribute("RacHelmetArmed") == true and "Paul's Helmet on: next scare halved" or ""
			else
				hint.Text = ""
			end
		end
		stateFolder:GetAttributeChangedSignal("SelectedItem"):Connect(refresh)
		player:GetAttributeChangedSignal("RacWorn_PaulsHelmet"):Connect(refresh)
		player:GetAttributeChangedSignal("RacHelmetArmed"):Connect(refresh)
		refresh()
	end
end)
