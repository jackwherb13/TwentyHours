-- LocalScript: ReplicatedFirst/RacEvilIntro (evilintro2)
-- Scary title "JAY HAS GONE EVIL" / "ESCAPE THE RAC" shown ONLY when the actual game round starts for this
-- player: the moment RacIntro releases their movement after PLAY and the lit intro / flicker / blackout boom.
-- Trigger: LocalPlayer attribute RacIntroDone == true (set by RacIntro server at movement release, and for
-- late joiners who skip straight into the game). Per player, so solo and duos both work. Re-armed when
-- RacIntroDone goes back to false on a Studio round reset.
-- Never shown during loading or the start menu. 3.0 s total including fades, then the gui and drone are destroyed.
-- Backdrop is not Active, so it never swallows clicks or movement input.
-- Black background, blood-red distressed Creepster text, flicker/glitch, slight shake, low drone
-- (rbxassetid://9112825337 "Machine Room 2", slowed, trimmed to the 3 s).
-- ScreenGui + Sound only: no lights, no Neon, no world GUIs. No "door" in any name.
-- Log tag: EVILINTRO|...

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local SoundService = game:GetService("SoundService")
local RunService = game:GetService("RunService")

local player = Players.LocalPlayer
if not player then return end
local playerGui = player:WaitForChild("PlayerGui")

local DRONE_ID = "rbxassetid://9112825337" -- Machine Room 2 (SFX), low industrial ambience; never 9114826037 / 9114397739
local TOTAL = 3.0
local FADE_IN = 0.35
local FADE_OUT = 0.6
local BLOOD = Color3.fromRGB(150, 8, 8)
local BLOOD_DARK = Color3.fromRGB(70, 2, 2)
local BLOOD_BRIGHT = Color3.fromRGB(205, 20, 16)

local showing = false
local armed = true -- becomes false after a showing; re-armed when RacIntroDone goes false (round reset)

local function playTitle(trigger)
	if showing then return end
	showing = true
	armed = false
	local old = playerGui:FindFirstChild("RacEvilIntroGui")
	if old then old:Destroy() end

	local shownAt = os.clock()

	local gui = Instance.new("ScreenGui")
	gui.Name = "RacEvilIntroGui"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 1800
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

	local bg = Instance.new("Frame")
	bg.Name = "Backdrop"
	bg.Size = UDim2.fromScale(1, 1)
	bg.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
	bg.BackgroundTransparency = 0
	bg.BorderSizePixel = 0
	bg.Active = false -- never swallow input
	bg.Parent = gui

	local holder = Instance.new("Frame")
	holder.Name = "TitleHolder"
	holder.AnchorPoint = Vector2.new(0.5, 0.5)
	holder.Position = UDim2.fromScale(0.5, 0.5)
	holder.Size = UDim2.fromScale(1, 1)
	holder.BackgroundTransparency = 1
	holder.Active = false
	holder.Parent = bg

	local function makeLine(name, text, y, height, color)
		local l = Instance.new("TextLabel")
		l.Name = name
		l.BackgroundTransparency = 1
		l.AnchorPoint = Vector2.new(0.5, 0.5)
		l.Position = UDim2.fromScale(0.5, y)
		l.Size = UDim2.new(0.86, 0, 0, height)
		l.Font = Enum.Font.Creepster
		l.Text = text
		l.TextColor3 = color
		l.TextScaled = true
		l.TextTransparency = 1
		l.Active = false
		l.Parent = holder
		local st = Instance.new("UIStroke")
		st.Color = BLOOD_DARK
		st.Thickness = 2
		st.Transparency = 1
		st.Parent = l
		return l, st
	end

	local line1, stroke1 = makeLine("EvilLine", "JAY HAS GONE EVIL", 0.43, 110, BLOOD)
	local line2, stroke2 = makeLine("EscapeLine", "ESCAPE THE RAC", 0.58, 90, BLOOD_BRIGHT)

	-- Distressed look: thin black scratch bars across the letters.
	local scratches = {}
	for i = 1, 8 do
		local s = Instance.new("Frame")
		s.Name = "Scratch" .. i
		s.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
		s.BackgroundTransparency = 0.15
		s.BorderSizePixel = 0
		s.Active = false
		s.AnchorPoint = Vector2.new(0.5, 0.5)
		s.Size = UDim2.new(0.9, 0, 0, (i % 3) + 1)
		s.Position = UDim2.fromScale(0.5, 0.36 + i * 0.035)
		s.Rotation = ((i * 37) % 7) - 3
		s.ZIndex = 3
		s.Parent = holder
		scratches[i] = s
	end

	-- Glitch slices.
	local glitches = {}
	for i = 1, 3 do
		local g = Instance.new("Frame")
		g.Name = "Glitch" .. i
		g.BackgroundColor3 = (i % 2 == 0) and BLOOD_BRIGHT or Color3.fromRGB(20, 0, 0)
		g.BackgroundTransparency = 0.35
		g.BorderSizePixel = 0
		g.Active = false
		g.AnchorPoint = Vector2.new(0.5, 0.5)
		g.Size = UDim2.new(0.5, 0, 0, 6)
		g.Visible = false
		g.ZIndex = 4
		g.Parent = holder
		glitches[i] = g
	end

	gui.Parent = playerGui
	print("EVILINTRO|shown trigger=" .. tostring(trigger))

	-- Low drone, local only, trimmed to the 3 s.
	local drone = Instance.new("Sound")
	drone.Name = "EvilIntroDrone"
	drone.SoundId = DRONE_ID
	drone.Volume = 0
	drone.PlaybackSpeed = 0.6
	drone.Looped = false
	drone.Parent = SoundService
	local soundOk = pcall(function()
		drone:Play()
		TweenService:Create(drone, TweenInfo.new(0.4), { Volume = 0.7 }):Play()
	end)
	print("EVILINTRO|drone id=9112825337 ok=" .. tostring(soundOk))

	-- Text fades in.
	for _, pair in ipairs({ { line1, stroke1 }, { line2, stroke2 } }) do
		TweenService:Create(pair[1], TweenInfo.new(FADE_IN, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { TextTransparency = 0 }):Play()
		TweenService:Create(pair[2], TweenInfo.new(FADE_IN), { Transparency = 0.2 }):Play()
	end

	-- Flicker / glitch / shake.
	local rng = Random.new()
	local fading = false
	local fxConn
	fxConn = RunService.RenderStepped:Connect(function()
		if not gui.Parent then
			if fxConn then fxConn:Disconnect() end
			return
		end
		local amp = fading and 2 or 4
		holder.Position = UDim2.new(0.5, rng:NextNumber(-amp, amp), 0.5, rng:NextNumber(-amp, amp))
		if fading then return end
		local t = os.clock() - shownAt
		if t < FADE_IN then return end -- let the fade-in finish first
		if rng:NextNumber() < 0.12 then
			line1.TextTransparency = rng:NextNumber(0.35, 0.8)
			line2.TextTransparency = rng:NextNumber(0.25, 0.65)
		else
			line1.TextTransparency = 0
			line2.TextTransparency = 0
		end
		if rng:NextNumber() < 0.06 then
			local first = rng:NextInteger(1, 2) == 1
			local which = first and line1 or line2
			local baseY = first and 0.43 or 0.58
			which.Position = UDim2.new(0.5, rng:NextNumber(-18, 18), baseY, 0)
			local g = glitches[rng:NextInteger(1, 3)]
			g.Position = UDim2.new(0.5, rng:NextNumber(-60, 60), baseY + rng:NextNumber(-0.04, 0.04), 0)
			g.Size = UDim2.new(rng:NextNumber(0.25, 0.7), 0, 0, rng:NextInteger(3, 9))
			g.Visible = true
			task.delay(0.07, function()
				g.Visible = false
				which.Position = UDim2.fromScale(0.5, baseY)
			end)
		end
	end)

	-- Hold until TOTAL - FADE_OUT, then fade out so the whole thing ends at TOTAL.
	local holdUntil = shownAt + TOTAL - FADE_OUT
	while os.clock() < holdUntil do
		task.wait(0.03)
	end

	fading = true
	for _, s in ipairs(scratches) do s.Visible = false end
	for _, g in ipairs(glitches) do g.Visible = false end
	line1.TextTransparency = 0
	line2.TextTransparency = 0
	for _, pair in ipairs({ { line1, stroke1 }, { line2, stroke2 } }) do
		TweenService:Create(pair[1], TweenInfo.new(FADE_OUT), { TextTransparency = 1 }):Play()
		TweenService:Create(pair[2], TweenInfo.new(FADE_OUT), { Transparency = 1 }):Play()
	end
	TweenService:Create(bg, TweenInfo.new(FADE_OUT), { BackgroundTransparency = 1 }):Play()
	pcall(function()
		TweenService:Create(drone, TweenInfo.new(FADE_OUT), { Volume = 0 }):Play()
	end)
	while os.clock() < shownAt + TOTAL do
		task.wait(0.02)
	end
	if fxConn then fxConn:Disconnect() end
	gui:Destroy()
	pcall(function() drone:Stop() end)
	drone:Destroy()
	showing = false
	print(string.format("EVILINTRO|done secs=%.1f", os.clock() - shownAt))
end

local function check(trigger)
	local done = player:GetAttribute("RacIntroDone")
	if done == true and armed then
		task.spawn(playTitle, trigger)
	elseif done == false then
		armed = true -- round reset re-armed the intro
	end
end

player:GetAttributeChangedSignal("RacIntroDone"):Connect(function()
	check("RacIntroDone")
end)
-- Late joiner / already released before this script connected.
if player:GetAttribute("RacIntroDone") == true then
	check("RacIntroDone_already")
end
