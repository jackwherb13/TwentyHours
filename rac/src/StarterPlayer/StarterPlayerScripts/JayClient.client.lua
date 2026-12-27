-- LocalScript: StarterPlayer.StarterPlayerScripts.JayClient
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Lighting = game:GetService("Lighting")

local player = Players.LocalPlayer
local Modules = ReplicatedStorage:WaitForChild("JayModules")
local Remotes = require(Modules:WaitForChild("Remotes"))
local AnimPlayer = require(Modules:WaitForChild("AnimPlayer"))
local Config = require(Modules:WaitForChild("Config"))

local function flash(color, seconds, transparency)
	local gui = Instance.new("ScreenGui")
	gui.IgnoreGuiInset = true
	gui.Parent = player:WaitForChild("PlayerGui")
	local frame = Instance.new("Frame")
	frame.Size = UDim2.fromScale(1, 1)
	frame.BackgroundColor3 = color
	frame.BackgroundTransparency = transparency or 0.5
	frame.BorderSizePixel = 0
	frame.Parent = gui
	TweenService:Create(frame, TweenInfo.new(seconds or 0.5), { BackgroundTransparency = 1 }):Play()
	task.delay((seconds or 0.5) + 0.05, function() gui:Destroy() end)
end

local RunService = game:GetService("RunService")

-- FNAF-style death screen: TV static, then black screen with a random death quote
local function pickDeathQuote()
	local quotes = Config.DeathQuotes
	if type(quotes) == "table" and #quotes > 0 then
		return quotes[math.random(1, #quotes)]
	end
	return Config.DeathQuoteFallback or "GAME OVER"
end

local function ending()
	return workspace:GetAttribute("RacEndingActive") or ReplicatedStorage:GetAttribute("RacEndingStarted")
end
local function showGameOver()
	if ending() then return end
	local gui = Instance.new("ScreenGui")
	gui.Name = "JayGameOver"
	gui.IgnoreGuiInset = true; gui.ResetOnSpawn = false; gui.DisplayOrder = 200
	gui.Parent = player:WaitForChild("PlayerGui")
	local bg = Instance.new("Frame")
	bg.Size = UDim2.fromScale(1, 1); bg.BorderSizePixel = 0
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
	local staticEnd = os.clock() + (Config.GameOverStaticSeconds or 1.2)
	while os.clock() < staticEnd do
		for _, f in ipairs(cells) do
			local v = math.random()
			f.BackgroundColor3 = Color3.new(v, v, v)
		end
		task.wait(0.03)
	end
	for _, f in ipairs(cells) do f:Destroy() end
	local quote = pickDeathQuote()
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.AnchorPoint = Vector2.new(1, 1)
	label.Position = UDim2.new(1, -40, 1, -30)
	-- wide enough for long quotes; wraps + scales to fit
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
	task.wait(Config.GameOverSeconds or 5)
	TweenService:Create(bg, TweenInfo.new(0.8), { BackgroundTransparency = 1 }):Play()
	TweenService:Create(label, TweenInfo.new(0.8), { TextTransparency = 1 }):Play()
	task.delay(0.9, function() gui:Destroy() end)
end
-- FNAF-style jumpscare: camera locked on Jay's face with heavy shake + scream
local scaring = false
local function fnafJumpscare(jay)
	if ending() or scaring or not jay then return end
	local root = jay:FindFirstChild("HumanoidRootPart")
	if not root then return end
	local visual = jay:FindFirstChild("JayPolishedVisual")
	local head = (visual and visual:FindFirstChild("Head", true)) or jay:FindFirstChild("Head", true) or root
	scaring = true
	local cam = workspace.CurrentCamera
	local oldType, oldFov, oldSubject = cam.CameraType, cam.FieldOfView, cam.CameraSubject
	local gui = Instance.new("ScreenGui")
	gui.Name = "JayCatchCamera"
	gui.IgnoreGuiInset = true; gui.DisplayOrder = 100
	gui.Parent = player:WaitForChild("PlayerGui")
	local tint = Instance.new("Frame")
	tint.Size = UDim2.fromScale(1, 1); tint.BorderSizePixel = 0
	tint.BackgroundColor3 = Color3.fromRGB(120, 0, 0); tint.BackgroundTransparency = 0.85
	tint.Parent = gui
	cam.CameraType = Enum.CameraType.Scriptable
	local duration = Config.JumpScareSeconds or 1.4
	local start = os.clock()
	local conn
	conn = RunService.RenderStepped:Connect(function()
		local t = os.clock() - start
		if ending() or t >= duration or not head.Parent then return end
		local face = head.Position
		local look = root.CFrame.LookVector
		local lunge = math.max(0, 3.2 - t * 6) -- Jay lunges into the screen
		local shake = (1 - t / duration) * 0.45 + 0.08
		local jitter = Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * shake
		cam.FieldOfView = 55 + math.sin(t * 60) * 4
		cam.CFrame = CFrame.lookAt(face + look * (1.8 + lunge) + jitter, face + jitter * 0.5)
			* CFrame.Angles(0, 0, (math.random() - 0.5) * shake * 0.4)
		tint.BackgroundTransparency = 0.7 + math.sin(t * 40) * 0.15
	end)
	task.wait(duration)
	conn:Disconnect()
	if ending() then scaring = false; gui:Destroy(); return end
	tint.BackgroundColor3 = Color3.new(0, 0, 0); tint.BackgroundTransparency = 0
	cam.CameraType = oldType; cam.FieldOfView = oldFov
	if oldSubject and oldSubject.Parent then cam.CameraSubject = oldSubject end
	if Config.JayJumpscareOnly then
		scaring = false
		task.spawn(showGameOver)
		task.delay(0.3, function() gui:Destroy() end)
		return
	end
	TweenService:Create(tint, TweenInfo.new(0.6), { BackgroundTransparency = 1 }):Play()
	task.delay(0.7, function() gui:Destroy() end)
	scaring = false
end
workspace:GetAttributeChangedSignal("RacEndingActive"):Connect(function()
	if not ending() then return end
	local pg = player:FindFirstChild("PlayerGui")
	for _, name in {"JayGameOver", "JayCatchCamera"} do
		local overlay = pg and pg:FindFirstChild(name)
		if overlay then overlay.Enabled = false end
	end
end)
Remotes.JumpScare.OnClientEvent:Connect(function(kind, jay)
	if ending() then return end
	if kind == "Catch" then
		task.spawn(fnafJumpscare, jay)
		return
	end
	if kind == "Approach" then
		flash(Color3.fromRGB(0, 0, 0), 0.46, 0.86)
	elseif kind == "GrinKill" then
		flash(Color3.fromRGB(0, 0, 0), 0.9, 0.15)
	elseif kind == "Dragged" then
		flash(Color3.fromRGB(80, 0, 0), 0.5, 0.4)
	end
end)

local bleedGui
Remotes.BleedState.OnClientEvent:Connect(function(bleeding)
	if bleeding then
		if bleedGui then return end
		bleedGui = Instance.new("ScreenGui")
		bleedGui.Parent = player.PlayerGui
		local label = Instance.new("TextLabel")
		label.Size = UDim2.new(1, 0, 0, 42)
		label.Position = UDim2.new(0, 0, 0.1, 0)
		label.BackgroundTransparency = 1
		label.Text = "Hung in Jay's office — bleeding out. Teammate: hold to take you down."
		label.TextColor3 = Color3.fromRGB(220, 50, 50)
		label.TextScaled = true
		label.Font = Enum.Font.GothamBold
		label.Parent = bleedGui
	elseif bleedGui then
		bleedGui:Destroy()
		bleedGui = nil
	end
end)

Remotes.VictimAnim.OnClientEvent:Connect(function(key)
	local char = player.Character
	if char then
		AnimPlayer.play(char, key)
	end
end)

Remotes.AttackFX.OnClientEvent:Connect(function(kind, _jay, victim)
	if victim ~= player then return end
	if kind == "Slam" then flash(Color3.fromRGB(90, 0, 0), 0.3, 0.4)
	elseif kind == "Hang" then flash(Color3.fromRGB(40, 0, 0), 0.55, 0.4)
	elseif kind == "Rescued" then flash(Color3.fromRGB(40, 140, 70), 0.45, 0.45)
	end
end)
