-- Script (RunContext = Client): ReplicatedStorage/JayModules/RacLockerKeypadClient  (added by Grok Bot, Dec 16 2026)
-- Number pad for the volleyball locker room entry keypads. RacDetails (server) fires RacLockerRemotes.OpenPad when a
-- player uses a keypad's "Enter code" prompt; this shows a dark pad (0-9, Clear, Enter, X). The SERVER checks the code
-- (RacLockerRemotes.SubmitCode); the client never knows it. Right code: green flash + the door swings open.
-- Wrong code: red flash + the pad shakes. ScreenGui only: no lights, nothing in the world gets brighter.
-- RacLockerKeypadClient.meta.json sets RunContext = Client (same pattern as RacNorthEast2Client).
local BEEP_SOUND = "rbxasset://sounds/electronicpingshort.wav" -- built into the Roblox client (already used by RacNorthEast2Client)
local MAX_DIGITS = 8

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local ContextActionService = game:GetService("ContextActionService")
local UserInputService = game:GetService("UserInputService")
local SoundService = game:GetService("SoundService")

local player = Players.LocalPlayer
local remotes = ReplicatedStorage:WaitForChild("RacLockerRemotes", 300)
if not remotes then return end
local padEvent = remotes:WaitForChild("OpenPad")
local submit = remotes:WaitForChild("SubmitCode")
local playerGui = player:WaitForChild("PlayerGui")

local function beep(vol, speed)
	local s = Instance.new("Sound")
	s.SoundId = BEEP_SOUND
	s.Volume = vol
	s.PlaybackSpeed = speed
	s.Parent = SoundService
	s:Play()
	task.delay(3, function() s:Destroy() end)
end

local gui, panel, display, title, closeBtn
local padOpen, busy, entered, doorId, padPos = false, false, "", nil, nil
local padHbConn = nil
local mouseSaved
local MOUSE_STEP = "RacLockerKeypadMouse"
local PANEL_BG = Color3.fromRGB(28, 28, 30)

local function freeMouse()
	if not padOpen then return end
	UserInputService.MouseBehavior = Enum.MouseBehavior.Default
	UserInputService.MouseIconEnabled = true
	if closeBtn then closeBtn.Modal = true end
end
local function restoreMouse()
	pcall(function() RunService:UnbindFromRenderStep(MOUSE_STEP) end)
	if closeBtn then closeBtn.Modal = false end
	if mouseSaved then
		UserInputService.MouseBehavior = mouseSaved.behavior
		UserInputService.MouseIconEnabled = mouseSaved.icon
		mouseSaved = nil
	end
end
local function refresh()
	if display then display.Text = (#entered > 0) and string.rep("* ", #entered) or "- - - - -" end
end
local KEYPAD_ACTION = "RacLockerKeypadKeys"
local bindKeypadKeys
local function unbindKeypadKeys()
	pcall(function() ContextActionService:UnbindAction(KEYPAD_ACTION) end)
end
local function closePad()
	local was = padOpen
	padOpen = false
	if padHbConn then padHbConn:Disconnect(); padHbConn = nil end
	unbindKeypadKeys()
	entered = ""
	doorId = nil
	if gui then gui.Enabled = false end
	if was or mouseSaved then restoreMouse() end
end
local function flash(color)
	panel.BackgroundColor3 = color
	TweenService:Create(panel, TweenInfo.new(0.5), { BackgroundColor3 = PANEL_BG }):Play()
end
local function shake()
	local base = UDim2.new(0.5, -120, 0.5, -170)
	for i = 1, 6 do
		panel.Position = base + UDim2.fromOffset((i % 2 == 0) and 10 or -10, 0)
		task.wait(0.04)
	end
	panel.Position = base
end
local function trySubmit()
	if busy or #entered == 0 or not doorId then return end
	busy = true
	local code, id = entered, doorId
	local ok, res = pcall(function() return submit:InvokeServer(id, code) end)
	busy = false
	if ok and res == true then
		beep(0.6, 1.4)
		flash(Color3.fromRGB(30, 110, 50))
		title.Text = "ACCESS GRANTED"
		task.delay(0.4, closePad)
	else
		beep(0.9, 0.55)
		flash(Color3.fromRGB(150, 25, 25))
		title.Text = "WRONG CODE"
		entered = ""
		refresh()
		task.spawn(shake)
	end
end
local function press(k)
	if not padOpen or busy then return end
	if k == "C" then
		entered = ""
	elseif k == "E" then
		task.defer(trySubmit)
		return
	elseif #entered < MAX_DIGITS then
		entered ..= k
		beep(0.25, 1.1)
	end
	refresh()
end
local function build()
	gui = Instance.new("ScreenGui")
	gui.Name = "RacLockerKeypad"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 50
	gui.Enabled = false
	gui.Parent = playerGui
	panel = Instance.new("Frame")
	panel.Size = UDim2.fromOffset(240, 370)
	panel.Position = UDim2.new(0.5, -120, 0.5, -170)
	panel.BackgroundColor3 = PANEL_BG
	panel.BorderSizePixel = 0
	panel.Parent = gui
	local c = Instance.new("UICorner"); c.CornerRadius = UDim.new(0, 10); c.Parent = panel
	title = Instance.new("TextLabel")
	title.Size = UDim2.new(1, -50, 0, 22)
	title.Position = UDim2.fromOffset(12, 8)
	title.BackgroundTransparency = 1
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.TextColor3 = Color3.fromRGB(170, 166, 156)
	title.Font = Enum.Font.GothamBold
	title.TextSize = 13
	title.Parent = panel
	display = Instance.new("TextLabel")
	display.Size = UDim2.new(1, -24, 0, 46)
	display.Position = UDim2.fromOffset(12, 34)
	display.BackgroundColor3 = Color3.fromRGB(14, 16, 14)
	display.TextColor3 = Color3.fromRGB(120, 170, 120)
	display.Font = Enum.Font.Code
	display.TextSize = 28
	display.BorderSizePixel = 0
	display.Parent = panel
	closeBtn = Instance.new("TextButton")
	closeBtn.Name = "CloseX"
	closeBtn.Size = UDim2.fromOffset(28, 28)
	closeBtn.Position = UDim2.new(1, -36, 0, 5)
	closeBtn.BackgroundColor3 = Color3.fromRGB(90, 34, 34)
	closeBtn.Text = "X"
	closeBtn.TextColor3 = Color3.fromRGB(220, 214, 204)
	closeBtn.Font = Enum.Font.GothamBold
	closeBtn.TextSize = 16
	closeBtn.BorderSizePixel = 0
	closeBtn.Parent = panel
	local xc = Instance.new("UICorner"); xc.CornerRadius = UDim.new(0, 6); xc.Parent = closeBtn
	closeBtn.Activated:Connect(closePad)
	local keys = { "1", "2", "3", "4", "5", "6", "7", "8", "9", "C", "0", "E" }
	for i, k in ipairs(keys) do
		local col, row = (i - 1) % 3, math.floor((i - 1) / 3)
		local b = Instance.new("TextButton")
		b.Size = UDim2.fromOffset(64, 56)
		b.Position = UDim2.fromOffset(12 + col * 74, 92 + row * 64)
		b.BackgroundColor3 = (k == "E" and Color3.fromRGB(32, 72, 44)) or (k == "C" and Color3.fromRGB(78, 70, 44)) or Color3.fromRGB(58, 58, 62)
		b.Text = (k == "E") and "Enter" or ((k == "C") and "Clear" or k)
		b.TextColor3 = Color3.fromRGB(214, 210, 200)
		b.Font = Enum.Font.GothamBold
		b.TextSize = (k == "E" or k == "C") and 16 or 26
		b.AutoButtonColor = true
		b.BorderSizePixel = 0
		b.Parent = panel
		local bc = Instance.new("UICorner"); bc.CornerRadius = UDim.new(0, 6); bc.Parent = b
		b.Activated:Connect(function() press(k) end)
	end
	local hint = Instance.new("TextLabel")
	hint.Size = UDim2.new(1, -16, 0, 14)
	hint.Position = UDim2.new(0, 8, 1, -18)
	hint.BackgroundTransparency = 1
	hint.Text = "Number keys work too  |  Enter submits  |  Esc closes"
	hint.TextColor3 = Color3.fromRGB(120, 118, 112)
	hint.Font = Enum.Font.Gotham
	hint.TextSize = 11
	hint.Parent = panel
end

padEvent.OnClientEvent:Connect(function(id, label)
	if type(id) ~= "string" then return end
	if not gui then build() end
	doorId = id
	entered = ""
	title.Text = string.upper(tostring(label or "Keypad"))
	refresh()
	gui.Enabled = true
	if not padOpen then mouseSaved = { behavior = UserInputService.MouseBehavior, icon = UserInputService.MouseIconEnabled } end
	padOpen = true
	bindKeypadKeys()
	local hrp = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	padPos = hrp and hrp.Position or nil
	freeMouse()
	pcall(function() RunService:UnbindFromRenderStep(MOUSE_STEP) end)
	RunService:BindToRenderStep(MOUSE_STEP, Enum.RenderPriority.Camera.Value + 1, freeMouse)
	if padHbConn then padHbConn:Disconnect() end
	local padAccum = 0
	padHbConn = RunService.Heartbeat:Connect(function(dt)
		if not padOpen then
			if padHbConn then padHbConn:Disconnect(); padHbConn = nil end
			return
		end
		padAccum += dt
		if padAccum < 0.1 then return end
		padAccum = 0
		local char = player.Character
		local hrp = char and char:FindFirstChild("HumanoidRootPart")
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		if not hrp or (hum and hum.Health <= 0) or (padPos and (hrp.Position - padPos).Magnitude > 10) then closePad() end
	end)
end)

local keyMap = {
	[Enum.KeyCode.Zero] = "0", [Enum.KeyCode.One] = "1", [Enum.KeyCode.Two] = "2", [Enum.KeyCode.Three] = "3", [Enum.KeyCode.Four] = "4",
	[Enum.KeyCode.Five] = "5", [Enum.KeyCode.Six] = "6", [Enum.KeyCode.Seven] = "7", [Enum.KeyCode.Eight] = "8", [Enum.KeyCode.Nine] = "9",
	[Enum.KeyCode.KeypadZero] = "0", [Enum.KeyCode.KeypadOne] = "1", [Enum.KeyCode.KeypadTwo] = "2", [Enum.KeyCode.KeypadThree] = "3",
	[Enum.KeyCode.KeypadFour] = "4", [Enum.KeyCode.KeypadFive] = "5", [Enum.KeyCode.KeypadSix] = "6", [Enum.KeyCode.KeypadSeven] = "7",
	[Enum.KeyCode.KeypadEight] = "8", [Enum.KeyCode.KeypadNine] = "9",
}
-- Sink keypad keys via ContextActionService while open so 1/2 do not also switch JayHotbar slots.
bindKeypadKeys = function()
	unbindKeypadKeys()
	ContextActionService:BindActionAtPriority(KEYPAD_ACTION, function(_, state, input)
		if not padOpen then return Enum.ContextActionResult.Pass end
		if state ~= Enum.UserInputState.Begin then return Enum.ContextActionResult.Sink end
		local k = keyMap[input.KeyCode]
		if k then press(k)
		elseif input.KeyCode == Enum.KeyCode.Backspace then press("C")
		elseif input.KeyCode == Enum.KeyCode.Return or input.KeyCode == Enum.KeyCode.KeypadEnter then press("E") end
		return Enum.ContextActionResult.Sink
	end, false, Enum.ContextActionPriority.High.Value + 400,
		Enum.KeyCode.Zero, Enum.KeyCode.One, Enum.KeyCode.Two, Enum.KeyCode.Three, Enum.KeyCode.Four,
		Enum.KeyCode.Five, Enum.KeyCode.Six, Enum.KeyCode.Seven, Enum.KeyCode.Eight, Enum.KeyCode.Nine,
		Enum.KeyCode.KeypadZero, Enum.KeyCode.KeypadOne, Enum.KeyCode.KeypadTwo, Enum.KeyCode.KeypadThree, Enum.KeyCode.KeypadFour,
		Enum.KeyCode.KeypadFive, Enum.KeyCode.KeypadSix, Enum.KeyCode.KeypadSeven, Enum.KeyCode.KeypadEight, Enum.KeyCode.KeypadNine,
		Enum.KeyCode.Backspace, Enum.KeyCode.Return, Enum.KeyCode.KeypadEnter)
end
-- Escape is checked via InputBegan because the Roblox menu marks it processed before CAS.
UserInputService.InputBegan:Connect(function(input)
	if padOpen and input.KeyCode == Enum.KeyCode.Escape then closePad() end
end)
player.CharacterAdded:Connect(closePad)
