-- Script (RunContext = Client): shows the saved top 10 finish times.
-- Visible in the lobby, and again when the ending starts. A duo time lists both names.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local folder = ReplicatedStorage:WaitForChild("RacLeaderboard", 60)
if not folder then
	return
end
local boardValue = folder:WaitForChild("Board", 30)
if not boardValue then
	return
end

local gui = Instance.new("ScreenGui")
gui.Name = "RacLeaderboardGui"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.DisplayOrder = 35
gui.Parent = playerGui

local panel = Instance.new("Frame")
panel.Name = "Panel"
panel.AnchorPoint = Vector2.new(1, 0)
panel.Position = UDim2.new(1, -16, 0, 56)
panel.Size = UDim2.fromOffset(280, 268)
panel.BackgroundColor3 = Color3.fromRGB(12, 12, 14)
panel.BackgroundTransparency = 0.25
panel.BorderSizePixel = 0
panel.Parent = gui

local title = Instance.new("TextLabel")
title.BackgroundTransparency = 1
title.Position = UDim2.fromOffset(12, 8)
title.Size = UDim2.new(1, -24, 0, 24)
title.Font = Enum.Font.GothamBold
title.TextSize = 18
title.TextXAlignment = Enum.TextXAlignment.Left
title.TextColor3 = Color3.fromRGB(236, 232, 220)
title.Text = "TOP 10"
title.Parent = panel

local rows = {}
local MEDAL = {
	Color3.fromRGB(212, 175, 55),
	Color3.fromRGB(192, 196, 202),
	Color3.fromRGB(176, 112, 64),
}
for i = 1, 10 do
	local row = Instance.new("TextLabel")
	row.Name = "Row" .. i
	row.BackgroundTransparency = 1
	row.Position = UDim2.fromOffset(12, 34 + (i - 1) * 22)
	row.Size = UDim2.new(1, -24, 0, 20)
	row.Font = Enum.Font.GothamBold
	row.TextSize = 14
	row.TextXAlignment = Enum.TextXAlignment.Left
	row.TextColor3 = MEDAL[i] or Color3.fromRGB(220, 216, 206)
	row.Text = ""
	row.Parent = panel
	rows[i] = row
end

local function format(t)
	local m = math.floor(t / 60)
	local s = t - m * 60
	return string.format("%d:%05.2f", m, s)
end

local function refresh()
	local raw = boardValue.Value
	for _, row in ipairs(rows) do
		row.Text = ""
	end
	if raw == "" then
		rows[1].TextColor3 = Color3.fromRGB(200, 196, 186)
		rows[1].Text = "No finishes yet."
		return
	end
	local i = 0
	for row in string.gmatch(raw, "[^\n]+") do
		local timeText, names = string.match(row, "^([^\t]+)\t(.+)$")
		local t = tonumber(timeText)
		if t and names then
			i += 1
			if rows[i] then
				rows[i].TextColor3 = MEDAL[i] or Color3.fromRGB(220, 216, 206)
				rows[i].Text = string.format("%d.  %s   %s", i, format(t), names)
			end
		end
	end
	if i == 0 then
		rows[1].Text = "No finishes yet."
	end
end

local function endingUp()
	return Workspace:GetAttribute("RacEndingActive") == true or ReplicatedStorage:GetAttribute("RacEndingStarted") == true
end

local function menuUp()
	return ReplicatedStorage:GetAttribute("RacGameStarted") ~= true
end

local function refreshVisible()
	panel.Visible = menuUp() or endingUp()
	refresh()
end

boardValue:GetPropertyChangedSignal("Value"):Connect(refresh)
ReplicatedStorage:GetAttributeChangedSignal("RacGameStarted"):Connect(refreshVisible)
ReplicatedStorage:GetAttributeChangedSignal("RacEndingStarted"):Connect(refreshVisible)
Workspace:GetAttributeChangedSignal("RacEndingActive"):Connect(refreshVisible)
refreshVisible()
