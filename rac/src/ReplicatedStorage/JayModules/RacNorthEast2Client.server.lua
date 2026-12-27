-- Script (RunContext = Client): ReplicatedStorage/JayModules/RacNorthEast2Client  (added by Grok Bot, Dec 16 2026)
-- Client half of RacNorthEast2 (Jay's office). RacNorthEast2Client.meta.json sets RunContext = Client, so it runs
-- from ReplicatedStorage on every client, like RacAtmosphereClient. (A .client.lua under StarterPlayerScripts would
-- need a new default.project.json entry, and the running Rojo server never picks those up.)
--   1. Keypad number pad (opened by the server when the ProximityPrompt fires). The SERVER checks the code.
--   2. Opening Jay's office plays the door slam on the server. There is no jumpscare.
--   3. Franco Roark's dying wish, once per player, the first time they enter Jay's office after it opens.
--      Subtitles bottom-centre; voice plays from Franco's head.

local FRANCO_VOICE_ID = 0 -- Gabe: upload audio/franco_dying_wish.ogg (24.8 s) to Roblox, paste its asset ID here. 0 = subtitles only.
local FRANCO_LINES = { -- seconds from the start of the audio
	{ 0.00, 2.94, "Oye... you got in. Took you long enough, bro." },
	{ 3.54, 7.79, "Jay locked me in here. I been here since my first shift." },
	{ 8.39, 13.13, "Twenty hour weeks... they never end. The clock never moves." },
	{ 13.73, 19.69, "My last wish? Escape. Get out of the RAC... for me." },
	{ 20.29, 23.88, "Don't let him catch you. Wepa... go." },
}
local BEEP_SOUND = "rbxasset://sounds/electronicpingshort.wav" -- built into the Roblox client, not an uploaded asset

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local ContextActionService = game:GetService("ContextActionService")
local UserInputService = game:GetService("UserInputService")
local SoundService = game:GetService("SoundService")

local player = Players.LocalPlayer
local remotes = ReplicatedStorage:WaitForChild("RacNE2Remotes", 300)
if not remotes then return end
local padEvent = remotes:WaitForChild("OpenPad")
local scareEvent = remotes:WaitForChild("Scare")
local submit = remotes:WaitForChild("SubmitCode")
local playerGui = player:WaitForChild("PlayerGui")
-- jumpscare sfx (Dec 17 2026, Gabe 8:49 AM): shriek + stab layers on top of the locker-slam sting
local JumpscareSfx = require(script.Parent:WaitForChild("RacJumpscareSfx"))
local ne2ExtraGroup = JumpscareSfx.group("RacNE2JumpscareSfx", { distortion = 0.5, eq = { 0, 3, 6 }, reverb = { decay = 1.0, wet = -9 } })
local NE2_EXTRA = {
	{ name = "HighShriek", id = JumpscareSfx.IDS.HighShriek, vol = 3.6, speed = 1.0, maxLen = 2.2 },
	{ name = "MetalScream", id = JumpscareSfx.IDS.RobotScream, vol = 3.2, speed = 1.15, maxLen = 2.2 },
	{ name = "Stab", id = JumpscareSfx.IDS.FleshStab, vol = 4.0, speed = 1.0, delay = 0.05, maxLen = 1.5 },
}
JumpscareSfx.preload("JayOffice", NE2_EXTRA)

local function playUi(id, volume, speed)
	local s = Instance.new("Sound")
	s.SoundId = id
	s.Volume = volume or 0.6
	s.PlaybackSpeed = speed or 1
	s.Parent = SoundService
	s:Play()
	task.delay(4, function() s:Destroy() end)
	return s
end

---------------------------------------------------------------- 1. keypad GUI
local padGui, padOpen, entered, display, panel, busy = nil, false, "", nil, nil, false
local padHbConn, cachedKeypad = nil, nil
local modalBtn = nil
local mouseSaved = nil -- MouseBehavior / MouseIconEnabled from before the pad opened
local MOUSE_STEP = "RacNE2KeypadMouse"
-- While the pad is open the mouse must be free: first person / mouse lock keeps it locked to the centre, so the
-- camera turns and clicks never reach the buttons. Modal on a visible button frees it; the per-frame set (after the
-- camera step) keeps it free if something else locks it again.
local function freeMouse()
	if not padOpen then return end
	UserInputService.MouseBehavior = Enum.MouseBehavior.Default
	UserInputService.MouseIconEnabled = true
	if modalBtn then modalBtn.Modal = true end
end
local function unlockMouse()
	freeMouse()
	pcall(function() RunService:UnbindFromRenderStep(MOUSE_STEP) end)
	RunService:BindToRenderStep(MOUSE_STEP, Enum.RenderPriority.Camera.Value + 1, freeMouse)
end
local function restoreMouse()
	pcall(function() RunService:UnbindFromRenderStep(MOUSE_STEP) end)
	if modalBtn then modalBtn.Modal = false end
	if mouseSaved then
		UserInputService.MouseBehavior = mouseSaved.behavior
		UserInputService.MouseIconEnabled = mouseSaved.icon
		mouseSaved = nil
	end
end
local function refreshDisplay()
	if not display then return end
	local t = {}
	for i = 1, 4 do t[i] = (i <= #entered) and "*" or "_" end
	display.Text = table.concat(t, " ")
end
local KEYPAD_ACTION = "RacNE2KeypadKeys"
local bindKeypadKeys
local function unbindKeypadKeys()
	pcall(function() ContextActionService:UnbindAction(KEYPAD_ACTION) end)
end
local function closePad()
	local wasOpen = padOpen
	padOpen = false
	if padHbConn then padHbConn:Disconnect(); padHbConn = nil end
	entered = ""
	unbindKeypadKeys()
	if padGui then padGui.Enabled = false end
	if wasOpen or mouseSaved then restoreMouse() end
end
local function flash(color)
	if not panel then return end
	panel.BackgroundColor3 = color
	TweenService:Create(panel, TweenInfo.new(0.5), { BackgroundColor3 = Color3.fromRGB(46, 46, 44) }):Play()
end
local function trySubmit()
	if busy or #entered ~= 4 then return end
	busy = true
	local code = entered
	local ok, res = pcall(function() return submit:InvokeServer(code) end)
	busy = false
	if ok and res == true then
		playUi(BEEP_SOUND, 0.6, 1.4)
		flash(Color3.fromRGB(30, 120, 50))
		task.delay(0.35, closePad)
	else
		playUi(BEEP_SOUND, 0.9, 0.55)
		playUi(BEEP_SOUND, 0.9, 0.5)
		flash(Color3.fromRGB(190, 20, 20))
		entered = ""
		refreshDisplay()
	end
end
local function press(k)
	if not padOpen or busy then return end
	if k == "C" then
		entered = ""
	elseif #entered < 4 then
		entered ..= k
		playUi(BEEP_SOUND, 0.25, 1.1)
	end
	refreshDisplay()
	if #entered == 4 then task.defer(trySubmit) end
end
local function buildPad()
	padGui = Instance.new("ScreenGui")
	padGui.Name = "RacNE2Keypad"
	padGui.ResetOnSpawn = false
	padGui.DisplayOrder = 50
	padGui.Enabled = false
	padGui.Parent = playerGui
	panel = Instance.new("Frame")
	panel.Size = UDim2.fromOffset(240, 344)
	panel.Position = UDim2.new(0.5, -120, 0.5, -165)
	panel.BackgroundColor3 = Color3.fromRGB(46, 46, 44)
	panel.BorderSizePixel = 0
	panel.Parent = padGui
	local c = Instance.new("UICorner"); c.CornerRadius = UDim.new(0, 10); c.Parent = panel
	display = Instance.new("TextLabel")
	display.Size = UDim2.new(1, -30, 0, 50)
	display.Position = UDim2.fromOffset(15, 15)
	display.BackgroundColor3 = Color3.fromRGB(20, 26, 20)
	display.TextColor3 = Color3.fromRGB(150, 220, 150)
	display.Font = Enum.Font.Code
	display.TextSize = 32
	display.BorderSizePixel = 0
	display.Parent = panel
	-- X button in the top-right corner of the pad (also the Modal button that frees the mouse)
	modalBtn = Instance.new("TextButton")
	modalBtn.Name = "CloseX"
	modalBtn.Size = UDim2.fromOffset(30, 30)
	modalBtn.Position = UDim2.new(1, -6, 0, -34)
	modalBtn.BackgroundColor3 = Color3.fromRGB(120, 40, 40)
	modalBtn.Text = "X"
	modalBtn.TextColor3 = Color3.fromRGB(235, 230, 220)
	modalBtn.Font = Enum.Font.GothamBold
	modalBtn.TextSize = 18
	modalBtn.BorderSizePixel = 0
	modalBtn.Modal = false
	modalBtn.Parent = panel
	local xc = Instance.new("UICorner"); xc.CornerRadius = UDim.new(0, 6); xc.Parent = modalBtn
	modalBtn.Activated:Connect(function() closePad() end)
	local hint = Instance.new("TextLabel")
	hint.Size = UDim2.new(1, -16, 0, 16)
	hint.Position = UDim2.new(0, 8, 1, -18)
	hint.BackgroundTransparency = 1
	hint.Text = "Type 2 0 1 1 on the keyboard or click  |  Esc / X closes"
	hint.TextColor3 = Color3.fromRGB(170, 166, 156)
	hint.Font = Enum.Font.Gotham
	hint.TextSize = 11
	hint.Parent = panel
	local keys = { "1", "2", "3", "4", "5", "6", "7", "8", "9", "C", "0", "X" }
	for i, k in ipairs(keys) do
		local col, row = (i - 1) % 3, math.floor((i - 1) / 3)
		local b = Instance.new("TextButton")
		b.Size = UDim2.fromOffset(62, 52)
		b.Position = UDim2.fromOffset(15 + col * 72, 80 + row * 60)
		b.BackgroundColor3 = (k == "X" and Color3.fromRGB(120, 40, 40)) or (k == "C" and Color3.fromRGB(110, 100, 60)) or Color3.fromRGB(190, 184, 170)
		b.Text = (k == "X") and "Close" or ((k == "C") and "Clear" or k)
		b.TextColor3 = Color3.fromRGB(20, 20, 20)
		b.Font = Enum.Font.GothamBold
		b.TextSize = (k == "X" or k == "C") and 16 or 26
		b.AutoButtonColor = true
		b.BorderSizePixel = 0
		b.Parent = panel
		local bc = Instance.new("UICorner"); bc.CornerRadius = UDim.new(0, 6); bc.Parent = b
		b.Activated:Connect(function()
			if k == "X" then closePad() else press(k) end
		end)
	end
end
padEvent.OnClientEvent:Connect(function()
	if not padGui then buildPad() end
	entered = ""
	refreshDisplay()
	padGui.Enabled = true
	if not padOpen then
		mouseSaved = { behavior = UserInputService.MouseBehavior, icon = UserInputService.MouseIconEnabled }
	end
	padOpen = true
	unlockMouse()
	bindKeypadKeys()
	if not cachedKeypad or not cachedKeypad.Parent then
		local kp = workspace:FindFirstChild("RAC_Tour")
		kp = kp and kp:FindFirstChild("NorthEast2")
		kp = kp and kp:FindFirstChild("JayOffice")
		kp = kp and kp:FindFirstChild("JayEntry")
		cachedKeypad = kp and kp:FindFirstChild("Keypad") or nil
	end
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
		if not hrp or remotes:GetAttribute("Opened") == true then closePad() return end
		local hum = char:FindFirstChildOfClass("Humanoid")
		if hum and hum.Health <= 0 then closePad() return end
		if cachedKeypad and cachedKeypad.Parent and (hrp.Position - cachedKeypad.Position).Magnitude > 12 then closePad() end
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
		elseif input.KeyCode == Enum.KeyCode.Backspace then closePad()
		elseif input.KeyCode == Enum.KeyCode.Return or input.KeyCode == Enum.KeyCode.KeypadEnter then trySubmit() end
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
player.CharacterRemoving:Connect(function() closePad() end)
local function hookDeath(char)
	local hum = char:WaitForChild("Humanoid", 10)
	if hum then hum.Died:Connect(function() closePad() end) end
end
if player.Character then task.spawn(hookDeath, player.Character) end
player.CharacterAdded:Connect(function(char) closePad(); task.spawn(hookDeath, char) end)
-- walk away, death or opened = pad closes (Heartbeat connected only while padOpen)

---------------------------------------------------------------- 2. jumpscare (GUI only, ~1.5 s)
local scareDoneAt = nil
local function jumpscare()
	local t0 = os.clock()
	scareDoneAt = t0 + 1.5
	closePad()
	local g = Instance.new("ScreenGui")
	g.Name = "RacNE2Jumpscare"
	g.IgnoreGuiInset = true
	g.ResetOnSpawn = false
	g.DisplayOrder = 1000
	g.Parent = playerGui
	local bg = Instance.new("Frame")
	bg.Size = UDim2.fromScale(1, 1)
	bg.BackgroundColor3 = Color3.new(0, 0, 0)
	bg.BackgroundTransparency = 0.05
	bg.BorderSizePixel = 0
	bg.Parent = g
	-- the face: grey-white oval, hollow black eyes with pin pupils, a long torn mouth
	local face = Instance.new("Frame")
	face.AnchorPoint = Vector2.new(0.5, 0.5)
	face.Position = UDim2.fromScale(0.5, 0.52)
	face.Size = UDim2.fromScale(0.15, 0.2)
	face.BackgroundColor3 = Color3.fromRGB(150, 146, 136)
	face.BorderSizePixel = 0
	face.Parent = bg
	local ar = Instance.new("UIAspectRatioConstraint"); ar.AspectRatio = 0.78; ar.Parent = face
	local fc = Instance.new("UICorner"); fc.CornerRadius = UDim.new(0.48, 0); fc.Parent = face
	local function part(color, pos, size, round, rot)
		local f = Instance.new("Frame")
		f.AnchorPoint = Vector2.new(0.5, 0.5)
		f.Position = pos
		f.Size = size
		f.Rotation = rot or 0
		f.BackgroundColor3 = color
		f.BorderSizePixel = 0
		f.Parent = face
		if round then local c = Instance.new("UICorner"); c.CornerRadius = UDim.new(0.5, 0); c.Parent = f end
		return f
	end
	part(Color3.fromRGB(70, 64, 58), UDim2.fromScale(0.5, 0.2), UDim2.fromScale(0.9, 0.08), true, -3) -- brow shadow
	local eyeL = part(Color3.new(0, 0, 0), UDim2.fromScale(0.3, 0.38), UDim2.fromScale(0.26, 0.2), true, -8)
	local eyeR = part(Color3.new(0, 0, 0), UDim2.fromScale(0.7, 0.38), UDim2.fromScale(0.26, 0.2), true, 8)
	for _, e in ipairs({ eyeL, eyeR }) do
		local p = Instance.new("Frame")
		p.AnchorPoint = Vector2.new(0.5, 0.5); p.Position = UDim2.fromScale(0.5, 0.55); p.Size = UDim2.fromScale(0.16, 0.2)
		p.BackgroundColor3 = Color3.fromRGB(230, 230, 220); p.BorderSizePixel = 0; p.Parent = e
		local c = Instance.new("UICorner"); c.CornerRadius = UDim.new(0.5, 0); c.Parent = p
	end
	part(Color3.fromRGB(60, 54, 48), UDim2.fromScale(0.5, 0.56), UDim2.fromScale(0.08, 0.12), true) -- nose
	local mouth = part(Color3.new(0, 0, 0), UDim2.fromScale(0.5, 0.76), UDim2.fromScale(0.62, 0.16), true, 2)
	for i = 0, 6 do -- teeth
		local tth = Instance.new("Frame")
		tth.Size = UDim2.fromScale(0.08, 0.4); tth.Position = UDim2.fromScale(0.1 + i * 0.12, (i % 2 == 0) and 0 or 0.6)
		tth.BackgroundColor3 = Color3.fromRGB(196, 190, 170); tth.BorderSizePixel = 0; tth.Parent = mouth
	end
	local words = Instance.new("TextLabel")
	words.BackgroundTransparency = 1
	words.Size = UDim2.fromScale(1, 0.14)
	words.Position = UDim2.fromScale(0, 0.84)
	words.Text = "HE'S STILL HERE"
	words.Font = Enum.Font.Creepster
	words.TextScaled = true
	words.TextColor3 = Color3.fromRGB(150, 16, 16)
	words.TextTransparency = 1
	words.Parent = bg
	-- sting (existing sound ID from the server, never the catch scream)
	local id = tonumber(remotes:GetAttribute("JumpscareSoundId")) or 0
	if id > 0 then
		local s = playUi("rbxassetid://" .. id, 3, 0.8)
		local d = Instance.new("DistortionSoundEffect"); d.Level = 0.55; d.Parent = s
		playUi("rbxassetid://" .. id, 2, 0.55)
	end
	pcall(JumpscareSfx.play, "JayOffice", NE2_EXTRA, ne2ExtraGroup) -- jumpscare sfx: shriek + metal scream + stab
	-- slam in
	TweenService:Create(face, TweenInfo.new(0.12, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Size = UDim2.fromScale(0.95, 1.25) }):Play()
	task.delay(0.15, function()
		TweenService:Create(face, TweenInfo.new(0.9, Enum.EasingStyle.Linear), { Size = UDim2.fromScale(1.08, 1.4), Rotation = 3 }):Play()
		TweenService:Create(words, TweenInfo.new(0.15), { TextTransparency = 0 }):Play()
	end)
	-- camera shake (0.6 s, decaying); camera type is never changed
	local cam = workspace.CurrentCamera
	local name = "RacNE2Shake"
	RunService:BindToRenderStep(name, Enum.RenderPriority.Camera.Value + 1, function()
		local e = os.clock() - t0
		if e > 0.6 then RunService:UnbindFromRenderStep(name) return end
		local a = (1 - e / 0.6) * 0.06
		cam.CFrame = cam.CFrame * CFrame.Angles((math.random() - 0.5) * a, (math.random() - 0.5) * a, (math.random() - 0.5) * a * 0.5)
	end)
	-- out by 1.5 s
	task.delay(1.1, function()
		TweenService:Create(bg, TweenInfo.new(0.4), { BackgroundTransparency = 1 }):Play()
		TweenService:Create(face, TweenInfo.new(0.4), { BackgroundTransparency = 1 }):Play()
		TweenService:Create(words, TweenInfo.new(0.4), { TextTransparency = 1 }):Play()
		for _, d in ipairs(face:GetDescendants()) do
			if d:IsA("Frame") then TweenService:Create(d, TweenInfo.new(0.4), { BackgroundTransparency = 1 }):Play() end
		end
	end)
	task.delay(1.5, function()
		pcall(function() RunService:UnbindFromRenderStep(name) end)
		g:Destroy()
	end)
end
scareEvent.OnClientEvent:Connect(function(kind)
	-- Opening Jay's office is the door and the slam only. No face scare.
	if kind == "Jumpscare" then return end
end)

-- portal fallback (server prints NE2|JAYCUT method=c): a 0.3 s black fade while the server moves the character.
-- ScreenGui only, no light of any kind.
task.spawn(function()
	local fadeEvent = remotes:WaitForChild("Fade", 10)
	if not fadeEvent then return end
	fadeEvent.OnClientEvent:Connect(function(total)
		total = tonumber(total) or 0.3
		local g = Instance.new("ScreenGui")
		g.Name = "RacNE2Fade"
		g.IgnoreGuiInset = true
		g.DisplayOrder = 999
		g.ResetOnSpawn = false
		local f = Instance.new("Frame")
		f.Size = UDim2.fromScale(1, 1)
		f.BackgroundColor3 = Color3.new(0, 0, 0)
		f.BackgroundTransparency = 1
		f.BorderSizePixel = 0
		f.Parent = g
		g.Parent = playerGui
		TweenService:Create(f, TweenInfo.new(total * 0.35), { BackgroundTransparency = 0 }):Play()
		task.delay(total * 0.55, function()
			local t = TweenService:Create(f, TweenInfo.new(total * 0.45), { BackgroundTransparency = 1 })
			t:Play()
			t.Completed:Wait()
			g:Destroy()
		end)
	end)
end)


---------------------------------------------------------------- 3. Franco's dying wish
local francoPlayed = false
local function subtitles(startAt)
	local g = Instance.new("ScreenGui")
	g.Name = "RacNE2Subtitles"
	g.ResetOnSpawn = false
	g.DisplayOrder = 60
	g.Parent = playerGui
	local lbl = Instance.new("TextLabel")
	lbl.AnchorPoint = Vector2.new(0.5, 1)
	lbl.Position = UDim2.new(0.5, 0, 1, -70)
	lbl.Size = UDim2.new(0.8, 0, 0, 64)
	lbl.BackgroundTransparency = 1
	lbl.Font = Enum.Font.GothamMedium
	lbl.TextSize = 26
	lbl.TextWrapped = true
	lbl.TextColor3 = Color3.new(1, 1, 1)
	lbl.TextStrokeColor3 = Color3.new(0, 0, 0)
	lbl.TextStrokeTransparency = 0
	lbl.Text = ""
	lbl.Parent = g
	local conn
	local subAccum, lastCur = 0.1, nil
	conn = RunService.Heartbeat:Connect(function(dt)
		subAccum += dt
		if subAccum < 0.1 then return end
		subAccum = 0
		local e = os.clock() - startAt
		local cur = ""
		for _, l in ipairs(FRANCO_LINES) do
			if e >= l[1] and e < l[2] then cur = "Franco: " .. l[3] break end
		end
		if cur ~= lastCur then
			lastCur = cur
			lbl.Text = cur
		end
		if e > FRANCO_LINES[#FRANCO_LINES][2] + 0.3 then
			conn:Disconnect()
			g:Destroy()
		end
	end)
end
local function francoSpeak()
	local startAt = os.clock()
	if FRANCO_VOICE_ID ~= 0 then
		local fv = remotes:FindFirstChild("FrancoHead")
		local head = fv and fv.Value
		if head then
			local s = Instance.new("Sound")
			s.Name = "FrancoVoice"
			s.SoundId = "rbxassetid://" .. tostring(FRANCO_VOICE_ID)
			s.Volume = 0.55
			s.RollOffMode = Enum.RollOffMode.InverseTapered
			s.RollOffMinDistance = 6
			s.RollOffMaxDistance = 40
			local eq = Instance.new("EqualizerSoundEffect"); eq.LowGain = -6; eq.MidGain = 0; eq.HighGain = 2; eq.Parent = s
			local rv = Instance.new("ReverbSoundEffect"); rv.DecayTime = 0.8; rv.WetLevel = -14; rv.Parent = s
			s.Parent = head
			if not s.IsLoaded then s.Loaded:Wait() end
			startAt = os.clock()
			s:Play()
			task.delay(30, function() s:Destroy() end)
		end
	end
	subtitles(startAt)
end
task.spawn(function()
	while not francoPlayed do
		task.wait(0.25)
		if remotes:GetAttribute("Opened") == true then
			local char = player.Character
			local hrp = char and char:FindFirstChild("HumanoidRootPart")
			if hrp then
				local p = hrp.Position
				local inside = p.X > remotes:GetAttribute("JayMinX") and p.X < remotes:GetAttribute("JayMaxX")
					and p.Z > remotes:GetAttribute("JayMinZ") and p.Z < remotes:GetAttribute("JayMaxZ") - 0.5
					and math.abs(p.Y - (remotes:GetAttribute("JayFloorY") or 0)) < 8
				if inside then
					francoPlayed = true
					local wait = 0
					if scareDoneAt then wait = math.max(0, scareDoneAt + 2 - os.clock()) end
					task.delay(wait, francoSpeak)
				end
			end
		end
	end
end)
