-- Script (RunContext = Client): speedrun clock.
-- Stays at 0:00.00 until the real game has started (RacGameStarted, the blackout)
-- and the player actually moves. Then it counts up. It does not run during the menu or intro.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local gui = Instance.new("ScreenGui")
gui.Name = "RacSpeedrunTimer"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.DisplayOrder = 40
gui.Parent = playerGui

local label = Instance.new("TextLabel")
label.Name = "Clock"
label.AnchorPoint = Vector2.new(0.5, 0)
label.Position = UDim2.new(0.5, 0, 0, 12)
label.Size = UDim2.fromOffset(180, 36)
label.BackgroundTransparency = 1
label.Font = Enum.Font.GothamBold
label.TextSize = 28
label.TextColor3 = Color3.fromRGB(236, 232, 220)
label.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
label.TextStrokeTransparency = 0.25
label.Text = "0:00.00"
label.Parent = gui

local startedAt = nil
local armed = false
local lastPos = nil

local function gameLive()
	return ReplicatedStorage:GetAttribute("RacGameStarted") == true
end

local function format(t)
	local m = math.floor(t / 60)
	local s = t - m * 60
	return string.format("%d:%05.2f", m, s)
end

RunService.Heartbeat:Connect(function()
	local finished = ReplicatedStorage:GetAttribute("RacRunFinishTime")
	if type(finished) == "number" then
		label.Text = format(finished)
		return
	end
	local serverStart = ReplicatedStorage:GetAttribute("RacRunStartedAt")
	if type(serverStart) == "number" then
		label.Text = format(math.max(0, Workspace:GetServerTimeNow() - serverStart))
		return
	end
	if not gameLive() then
		label.Text = "0:00.00"
	end
end)
