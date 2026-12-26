-- Script (RunContext = Client): ReplicatedStorage/JayModules/RacWhisperSubtitle  -- whispergui-1  -- Grok Bot, Dec 23 2026
-- Gabe (Dec 23 2026, 11:40 AM PT), FINAL SPEC: the subtitle is ONE line, "the locker room code... 2 5 1 3 4".
-- RacBasementWhisper (server) fires ReplicatedStorage.RacWhisperEvent to the listening player only, with that line.
-- Shown as a ScreenGui subtitle in the lower-middle of THAT player's screen only: Creepster typewriter, hold, fade out
-- by about 9 s total. A new Listen replaces the subtitle instead of stacking a second one.
-- Scale sizing + TextScaled/TextWrapped + safe-area insets keep it fully on screen on small / mobile resolutions.
-- Screen overlay only (not in the world, cannot clip into walls): no BillboardGui, no lights, no Neon.
-- RacWhisperSubtitle.meta.json sets RunContext = Client (same pattern as RacLockerKeypadClient).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

if not RunService:IsClient() then
	return
end

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local GUI_NAME = "RacWhisperSubtitle"
local DEFAULT_SECONDS = 9
local TYPE_SECONDS_MAX = 1.8
local TYPE_SECONDS_PER_CHAR = 0.045
local FADE_SECONDS = 1.0
local TEXT_COLOR = Color3.fromRGB(150, 140, 130)

local token = 0

local function graphemeCount(s)
	local n = utf8.len(s)
	if type(n) == "number" then
		return n
	end
	return #s
end

local function buildGui()
	local old = playerGui:FindFirstChild(GUI_NAME)
	if old then
		old:Destroy()
	end
	local gui = Instance.new("ScreenGui")
	gui.Name = GUI_NAME
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 50
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	pcall(function()
		gui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets -- stay out of notches / cutouts on mobile
	end)

	local box = Instance.new("Frame")
	box.Name = "Subtitle"
	box.AnchorPoint = Vector2.new(0.5, 0.5)
	box.Position = UDim2.fromScale(0.5, 0.8)
	box.Size = UDim2.fromScale(0.7, 0.11)
	box.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
	box.BackgroundTransparency = 0.45
	box.BorderSizePixel = 0
	box.Parent = gui
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 10)
	corner.Parent = box
	local size = Instance.new("UISizeConstraint")
	size.MaxSize = Vector2.new(900, 120)
	size.MinSize = Vector2.new(0, 0) -- no minimum: never wider than the screen
	size.Parent = box
	local aspect = Instance.new("UIAspectRatioConstraint")
	aspect.AspectRatio = 7
	aspect.AspectType = Enum.AspectType.ScaleWithParentSize
	aspect.DominantAxis = Enum.DominantAxis.Width
	aspect.Parent = box

	local label = Instance.new("TextLabel")
	label.Name = "Line"
	label.BackgroundTransparency = 1
	label.AnchorPoint = Vector2.new(0.5, 0.5)
	label.Position = UDim2.fromScale(0.5, 0.5)
	label.Size = UDim2.fromScale(0.94, 0.8)
	label.Font = Enum.Font.Creepster
	label.TextScaled = true
	label.TextWrapped = true
	label.TextColor3 = TEXT_COLOR
	label.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
	label.TextStrokeTransparency = 0.2
	label.TextTransparency = 0
	label.MaxVisibleGraphemes = 0
	label.Parent = box
	local c = Instance.new("UITextSizeConstraint")
	c.MinTextSize = 8
	c.MaxTextSize = 44
	c.Parent = label

	gui.Parent = playerGui
	return gui, box, label
end

local function typeLine(label, text, myToken)
	local n = graphemeCount(text)
	local dur = math.min(TYPE_SECONDS_MAX, n * TYPE_SECONDS_PER_CHAR)
	local t0 = os.clock()
	while token == myToken and label.Parent do
		local a = if dur > 0 then math.clamp((os.clock() - t0) / dur, 0, 1) else 1
		label.MaxVisibleGraphemes = math.floor(n * a + 0.0001)
		if a >= 1 then
			break
		end
		RunService.Heartbeat:Wait()
	end
	if token == myToken and label.Parent then
		label.MaxVisibleGraphemes = -1
	end
end

local function show(line, seconds)
	token += 1
	local myToken = token
	seconds = if type(seconds) == "number" and seconds > 2 then seconds else DEFAULT_SECONDS
	line = if type(line) == "string" then line else ""
	if line == "" then
		return
	end
	local gui, box, label = buildGui()
	label.Text = line
	local started = os.clock()
	typeLine(label, line, myToken)
	if token ~= myToken then
		return
	end
	local fadeAt = started + seconds - FADE_SECONDS
	while token == myToken and os.clock() < fadeAt do
		task.wait(0.1)
	end
	if token ~= myToken or not gui.Parent then
		return
	end
	local info = TweenInfo.new(FADE_SECONDS, Enum.EasingStyle.Linear)
	TweenService:Create(box, info, { BackgroundTransparency = 1 }):Play()
	TweenService:Create(label, info, { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
	task.wait(FADE_SECONDS + 0.05)
	if token == myToken and gui.Parent then
		gui:Destroy()
	end
end

local ev = ReplicatedStorage:WaitForChild("RacWhisperEvent", 600)
if ev and ev:IsA("RemoteEvent") then
	ev.OnClientEvent:Connect(function(line, seconds)
		task.spawn(show, line, seconds)
	end)
	print("RACWHISPER|CLIENT|subtitle ready")
else
	warn("RACWHISPER|CLIENT|RacWhisperEvent not found; subtitle off")
end
