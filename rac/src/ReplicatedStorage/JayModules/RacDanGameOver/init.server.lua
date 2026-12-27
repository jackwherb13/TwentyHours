-- RacDanGameOver (client, temporary-style module owned by the RAC build): Dan's EchoBike death quote.
-- DanCarry (server) fires ReplicatedStorage.20HoursDan.Remotes.DanDeathQuote to the victim only, right after
-- the victim dies on the EchoBike. Only that victim's client shows the ScreenGui "DanGameOver", drawn like
-- JayClient's JayGameOver: TV static, then black with a random quote in the bottom-right corner.
-- Also drives the seated pedal bob (character attribute DanBikePedaling) on every client.
-- Signals for RacGameMode:
--   * PlayerGui child "DanGameOver" exists from the kill until the quote has faded out.
--   * LocalPlayer attribute RacDeathQuoteActive: true while the screen exists, false once it is gone.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local RunService = game:GetService("RunService")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local Shared = ReplicatedStorage:WaitForChild("20HoursDan", 120)
if not Shared then
	return
end
local Config = require(Shared:WaitForChild("Config"))

local GUI_NAME = "DanGameOver"
local ATTR = "RacDeathQuoteActive"
local STATIC_SECONDS = 1.2 -- same as JayClient (Config.GameOverStaticSeconds or 1.2)
local QUOTE_SECONDS = 5 -- same as JayClient (Config.GameOverSeconds or 5)
local FADE_SECONDS = 0.8

local function pickQuote(idx: number?)
	local quotes = Config.DanDeathQuotes
	if type(quotes) == "table" and #quotes > 0 then
		if type(idx) == "number" and quotes[idx] then
			return quotes[idx], idx
		end
		local i = math.random(1, #quotes)
		return quotes[i], i
	end
	return "GAME OVER", 0
end

workspace:GetAttributeChangedSignal("RacEndingActive"):Connect(function()
	if not workspace:GetAttribute("RacEndingActive") then return end
	local overlay = playerGui:FindFirstChild(GUI_NAME)
	if overlay then overlay.Enabled = false end
	player:SetAttribute(ATTR, false)
end)

local showing = false
local function showGameOver(idx: number?)
	if showing or workspace:GetAttribute("RacEndingActive") then
		return
	end
	showing = true
	local old = playerGui:FindFirstChild(GUI_NAME)
	if old then
		old:Destroy()
	end
	local gui = Instance.new("ScreenGui")
	gui.Name = GUI_NAME
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 200 -- same as JayGameOver, above the game-over card (190)
	gui.Parent = playerGui
	player:SetAttribute(ATTR, true)

	local bg = Instance.new("Frame")
	bg.Size = UDim2.fromScale(1, 1)
	bg.BorderSizePixel = 0
	bg.BackgroundColor3 = Color3.new(0, 0, 0)
	bg.Parent = gui
	-- static noise
	local cols, rows, cells = 48, 27, {}
	for y = 0, rows - 1 do
		for x = 0, cols - 1 do
			local f = Instance.new("Frame")
			f.BorderSizePixel = 0
			f.Size = UDim2.fromScale(1 / cols + 0.001, 1 / rows + 0.001)
			f.Position = UDim2.fromScale(x / cols, y / rows)
			f.Parent = bg
			cells[#cells + 1] = f
		end
	end
	local staticEnd = os.clock() + STATIC_SECONDS
	while os.clock() < staticEnd do
		for _, f in ipairs(cells) do
			local v = math.random()
			f.BackgroundColor3 = Color3.new(v, v, v)
		end
		task.wait(0.03)
	end
	for _, f in ipairs(cells) do
		f:Destroy()
	end
	local quote, usedIdx = pickQuote(idx)
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.AnchorPoint = Vector2.new(1, 1)
	label.Position = UDim2.new(1, -40, 1, -30)
	label.Size = UDim2.new(0.82, 0, 0.28, 0)
	label.Font = Enum.Font.Arcade
	label.Text = quote
	label.TextColor3 = Color3.new(1, 1, 1)
	label.TextScaled = true
	label.TextWrapped = true
	label.TextXAlignment = Enum.TextXAlignment.Right
	label.TextYAlignment = Enum.TextYAlignment.Bottom
	label.Parent = bg
	local sizeConstraint = Instance.new("UITextSizeConstraint")
	sizeConstraint.MaxTextSize = 48
	sizeConstraint.MinTextSize = 14
	sizeConstraint.Parent = label
	print(string.format("RACDANCATCH|quote|idx=%d|%s|%d|shown", usedIdx, player.Name, player.UserId))
	task.wait(QUOTE_SECONDS)
	TweenService:Create(bg, TweenInfo.new(FADE_SECONDS), { BackgroundTransparency = 1 }):Play()
	TweenService:Create(label, TweenInfo.new(FADE_SECONDS), { TextTransparency = 1 }):Play()
	task.wait(0.9)
	gui:Destroy()
	player:SetAttribute(ATTR, false)
	print(string.format("RACDANCATCH|quote|idx=%d|%s|%d|closed", usedIdx, player.Name, player.UserId))
	showing = false
end

task.spawn(function()
	local remotes = Shared:WaitForChild("Remotes", 120)
	if not remotes then
		return
	end
	-- DanCarry creates DanDeathQuote on the server if it is missing; wait for replication.
	local ev = remotes:WaitForChild("DanDeathQuote", 600)
	if ev and ev:IsA("RemoteEvent") then
		ev.OnClientEvent:Connect(function(idx)
			task.spawn(showGameOver, idx)
		end)
	end
end)

------------------------------------------------------------------ pedal bob while seated on the EchoBike
-- Procedural: legs circle as if pedaling. Runs on every client for any character with DanBikePedaling = true.
local PEDAL_RATE = 7 -- radians per second
local tracked: { [Model]: boolean } = {}

local function motorsOf(char: Model)
	local m = {}
	for _, d in ipairs(char:GetDescendants()) do
		if d:IsA("Motor6D") then
			if d.Name == "LeftHip" or d.Name == "RightHip" or d.Name == "LeftKnee" or d.Name == "RightKnee"
				or d.Name == "Left Hip" or d.Name == "Right Hip" then
				m[d.Name] = d
			end
		end
	end
	return m
end

RunService:BindToRenderStep("DanBikePedal", Enum.RenderPriority.Last.Value, function()
	local t = os.clock() * PEDAL_RATE
	for char in pairs(tracked) do
		if not char.Parent or char:GetAttribute("DanBikePedaling") ~= true then
			tracked[char] = nil
		else
			local m = motorsOf(char)
			local l, r = math.sin(t), math.sin(t + math.pi)
			if m.LeftHip then
				m.LeftHip.Transform = CFrame.Angles(math.rad(-55 + 22 * l), 0, 0)
			end
			if m.RightHip then
				m.RightHip.Transform = CFrame.Angles(math.rad(-55 + 22 * r), 0, 0)
			end
			if m.LeftKnee then
				m.LeftKnee.Transform = CFrame.Angles(math.rad(-35 - 25 * math.max(0, l)), 0, 0)
			end
			if m.RightKnee then
				m.RightKnee.Transform = CFrame.Angles(math.rad(-35 - 25 * math.max(0, r)), 0, 0)
			end
			-- R6 fallback
			if m["Left Hip"] then
				m["Left Hip"].Transform = CFrame.Angles(0, 0, math.rad(22 * l))
			end
			if m["Right Hip"] then
				m["Right Hip"].Transform = CFrame.Angles(0, 0, math.rad(-22 * r))
			end
		end
	end
end)

local function watch(char: Instance)
	if not char:IsA("Model") then
		return
	end
	local function check()
		if char:GetAttribute("DanBikePedaling") == true then
			tracked[char] = true
		end
	end
	char:GetAttributeChangedSignal("DanBikePedaling"):Connect(check)
	check()
end
for _, c in ipairs(workspace:GetChildren()) do
	if Players:GetPlayerFromCharacter(c) then
		watch(c)
	end
end
workspace.ChildAdded:Connect(function(c)
	task.defer(function()
		if Players:GetPlayerFromCharacter(c) then
			watch(c)
		end
	end)
end)
for _, p in ipairs(Players:GetPlayers()) do
	p.CharacterAdded:Connect(watch)
	if p.Character then
		watch(p.Character)
	end
end
Players.PlayerAdded:Connect(function(p)
	p.CharacterAdded:Connect(watch)
end)
