-- LocalScript: ReplicatedFirst/RacFirstLoading (loading2)
-- Shows the RAC LOADING screen on the very first frame, before ReplicatedStorage scripts run, and removes
-- Roblox's default loading screen. RacGameModeClient (ReplicatedStorage/JayModules/RacGameMode) adopts this
-- gui, decides when loading is done and logs RACMODE|loading_done. This script only clears the gui itself if
-- RacGameModeClient never claims it (attribute RacLoadingClaimed) within 3 s after loading is done, or if
-- RacGameMode is missing. ScreenGui only: no lights, no Neon, no glow. No "door" in any name.
-- Log tag: RACMODE|...

local ReplicatedFirst = game:GetService("ReplicatedFirst")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

pcall(function()
	ReplicatedFirst:RemoveDefaultLoadingScreen()
end)

local player = Players.LocalPlayer
if not player then return end
local playerGui = player:WaitForChild("PlayerGui")

local function gameAlreadyStarted()
	return ReplicatedStorage:GetAttribute("RacGameStarted") == true
		or ReplicatedStorage:GetAttribute("RacStartPressed") == true
end

-- A late joiner after PLAY / the boom never sees the start menu, so no LOADING screen either.
if gameAlreadyStarted() then
	return
end
if playerGui:FindFirstChild("RacModeLoadingGui") then
	return
end

local shownAt = os.clock()

local gui = Instance.new("ScreenGui")
gui.Name = "RacModeLoadingGui"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.DisplayOrder = 1700 -- above the menu (1600) and RacIntroUI (1500)
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui:SetAttribute("RacLoadingShownAt", shownAt)
gui:SetAttribute("RacLoadingSrc", "first")

local bg = Instance.new("Frame")
bg.Name = "Backdrop"
bg.Size = UDim2.fromScale(1, 1)
bg.BackgroundColor3 = Color3.fromRGB(10, 10, 14)
bg.BackgroundTransparency = 0
bg.BorderSizePixel = 0
bg.Parent = gui

local label = Instance.new("TextLabel")
label.Name = "LoadingText"
label.BackgroundTransparency = 1
label.AnchorPoint = Vector2.new(0.5, 0.5)
label.Position = UDim2.fromScale(0.5, 0.47)
label.Size = UDim2.new(0, 360, 0, 48)
label.Font = Enum.Font.GothamBlack
label.Text = "LOADING"
label.TextColor3 = Color3.fromRGB(242, 238, 230)
label.TextScaled = true
label.Parent = bg

local barBg = Instance.new("Frame")
barBg.Name = "BarBg"
barBg.AnchorPoint = Vector2.new(0.5, 0.5)
barBg.Position = UDim2.fromScale(0.5, 0.55)
barBg.Size = UDim2.new(0, 260, 0, 6)
barBg.BackgroundColor3 = Color3.fromRGB(34, 34, 46)
barBg.BorderSizePixel = 0
barBg.Parent = bg
local c1 = Instance.new("UICorner")
c1.CornerRadius = UDim.new(0, 3)
c1.Parent = barBg

local bar = Instance.new("Frame")
bar.Name = "BarFill"
bar.Size = UDim2.new(0.3, 0, 1, 0)
bar.BackgroundColor3 = Color3.fromRGB(218, 168, 72)
bar.BorderSizePixel = 0
bar.Parent = barBg
local c2 = Instance.new("UICorner")
c2.CornerRadius = UDim.new(0, 3)
c2.Parent = bar

gui.Parent = playerGui
print("RACMODE|loading_shown src=first")

task.spawn(function()
	local n = 0
	while gui.Parent do
		n = (n + 1) % 4
		label.Text = "LOADING" .. string.rep(".", n)
		task.wait(0.4)
	end
end)
TweenService:Create(bar, TweenInfo.new(1.1, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), {
	Position = UDim2.new(0.7, 0, 0, 0),
}):Play()

-- Safety net only: the normal clear is done by RacGameModeClient.
local FALLBACK = 25
local CLAIM_GRACE = 3
local doneAt = nil
while gui.Parent do
	local claimed = gui:GetAttribute("RacLoadingClaimed") == true
	local ready = ReplicatedStorage:GetAttribute("RacLoadReady") == true
	local elapsed = os.clock() - shownAt
	if gameAlreadyStarted() and not claimed then
		gui:Destroy() -- RacGameModeClient logs loading_done (single owner of that log)
		break
	end
	if ready or elapsed >= FALLBACK then
		doneAt = doneAt or os.clock()
		-- claimed: RacGameModeClient owns the clear and the log
		if not claimed and os.clock() - doneAt >= CLAIM_GRACE then
			gui:Destroy()
			print(string.format("RACMODE|WARN|loading_cleared_unclaimed secs=%.1f", elapsed))
			break
		end
	end
	task.wait(0.1)
end
