-- Script (RunContext Client): ReplicatedStorage/JayModules/RacCigarRoom/CigarClient  (Grok Bot, Dec 16 2026, rev 3)
-- Client half of the Trial of Joe Wirth:
--   1. cuts this client's copy of the RAC_Tour meshes the server tagged (C.CarveTag + C.CarveAttr): the baked wood door
--      in the brick bay and the wall between the two rooms. EditableMesh edits made on the server never replicate.
--      Meshes RacClosets also cuts are left to RacClosets.ClientCarve (the server merged our boxes into its list).
--   2. renders the trial: dark-parchment + gold subtitle banner (typewriter), FOV tension, camera shake, a choking
--      crimson/black vignette for "POORLY", a soft warm flash for "WISELY". Screen UI only: nothing lit in the world.
-- Output lines: RACCIGAR|CLIENT|...
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")
local AssetService = game:GetService("AssetService")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local SoundService = game:GetService("SoundService")

local C = require(script.Parent:WaitForChild("Config"))
local function log(fmt, ...) print("RACCIGAR|CLIENT|" .. string.format(fmt, ...)) end
if not C.Enabled then return end

-- Monty Python-inspired trial SFX (TrialSfx module, Dec 17 2026). Never blocks the trial UI if it fails.
local TrialSfx
do
	local mod = script.Parent:FindFirstChild("TrialSfx")
	if mod then
		local ok, m = pcall(require, mod)
		if ok and type(m) == "table" then
			TrialSfx = m
			local okStart, err = pcall(m.start)
			if not okStart then log("WARN|TrialSfx start failed: %s", tostring(err)) end
		else
			log("WARN|TrialSfx require failed: %s", tostring(m))
		end
	end
end
local player = Players.LocalPlayer

---------------------------------------------------------------- 1. mesh cuts
local Carve
do
	local closets = script.Parent.Parent:FindFirstChild("RacClosets")
	local mc = closets and closets:FindFirstChild("MeshCarve")
	if mc then
		local ok, m = pcall(require, mc)
		if ok then Carve = m else log("WARN|MeshCarve require failed: %s", tostring(m)) end
	end
end
local live, carveState, queue, running = {}, {}, {}, false
local retries = 0
local RETRY_DELAYS = { 5, 10, 15, 20, 30 }
local function carveOne(mp)
	local spec = mp:GetAttribute(C.CarveAttr)
	if type(spec) ~= "string" or spec == "" then carveState[mp] = nil; return end
	if CollectionService:HasTag(mp, "RacClosetCarve") then carveState[mp] = "done"; log("left to RacClosets|%s", mp:GetFullName()); return end
	local list = Carve.decode(spec)
	for attempt = 1, 3 do
		if not mp.Parent then carveState[mp] = nil; return end
		local ok, info, em = Carve.carveMesh(AssetService, mp, list, true)
		if ok == true then
			-- rev 3: when RacClosets/MeshCarve bakes the cut it releases the EditableMesh and returns em == nil
			if em ~= nil then live[mp] = em else live[mp] = nil end
			carveState[mp] = "done"
			log("mesh ok|%s|%s", mp:GetFullName(), tostring(info))
			return
		elseif ok == "untouched" then
			carveState[mp] = "done"
			log("untouched|%s", mp:GetFullName())
			return
		end
		log("FAILED|attempt %d|%s|%s", attempt, mp:GetFullName(), tostring(info))
		if string.find(tostring(info), "no faces", 1, true) or string.find(tostring(info), "Empty Result", 1, true) then
			-- wor18: every face of this mesh was inside the cut (e.g. ceiling rectangle_lights112), so the carved
			-- result is empty and can never be baked. Hide this client's copy instead; retrying cannot help.
			mp.LocalTransparencyModifier = 1
			mp.CanCollide = false
			mp.CanQuery = false
			carveState[mp] = "done"
			log("mesh ok|%s|cut removed every face; hidden on this client", mp:GetFullName())
			return
		end
		if string.find(tostring(info), "not accessible", 1, true) then break end
		task.wait(2 * attempt)
	end
	carveState[mp] = "failed"
end
local function pump()
	if running or not Carve then return end
	running = true
	task.spawn(function()
		while #queue > 0 do
			-- rev 3: smallest meshes first, so the thin wall/door meshes that matter are cut before the memory budget runs out
			table.sort(queue, function(a, b)
				local va = a.Size.X * a.Size.Y * a.Size.Z
				local vb = b.Size.X * b.Size.Y * b.Size.Z
				return va < vb
			end)
			local mp = table.remove(queue, 1)
			local ok, err = pcall(carveOne, mp)
			if not ok then carveState[mp] = "failed"; log("FAILED|%s|error %s", mp:GetFullName(), (string.gsub(tostring(err), "\n", " / "))) end
			task.wait()
		end
		running = false
		local nOk, nFail = 0, 0
		for _, s in pairs(carveState) do
			if s == "done" then nOk += 1 elseif s == "failed" then nFail += 1 end
		end
		log("carve done|ok %d|failed %d", nOk, nFail)
		-- rev 3: memory-budget failures ("EditableMesh: nil") often clear later; retry failed meshes in the background
		-- after 5, 10, 15, 20, 30 s, like RacClosets.ClientCarve, so a wall left across the divider gets cut later.
		if nFail > 0 and retries < #RETRY_DELAYS then
			retries += 1
			local wait_ = RETRY_DELAYS[retries]
			log("retry %d scheduled in %d s|failed %d", retries, wait_, nFail)
			task.delay(wait_, function()
				while running do task.wait(0.5) end
				for mp, st in pairs(carveState) do
					if st == "failed" and mp.Parent then
						carveState[mp] = "queued"
						table.insert(queue, mp)
					end
				end
				pump()
			end)
		end
	end)
end
local function addMesh(inst)
	if not inst:IsA("MeshPart") or carveState[inst] then return end
	carveState[inst] = "queued"
	table.insert(queue, inst)
	inst.AncestryChanged:Connect(function(_, parent)
		if parent == nil then live[inst] = nil; carveState[inst] = nil end
	end)
	pump()
end
CollectionService:GetInstanceAddedSignal(C.CarveTag):Connect(addMesh)
for _, inst in ipairs(CollectionService:GetTagged(C.CarveTag)) do addMesh(inst) end
if not Carve then log("WARN|no MeshCarve module; the doorway/dividing wall will not be cut on this client") end

---------------------------------------------------------------- 2. trial UI
local COL = C.Colors
local gui = Instance.new("ScreenGui")
gui.Name = "RacCigarTrialGui"
gui.ResetOnSpawn = false
gui.IgnoreGuiInset = true
gui.DisplayOrder = 60
gui.Parent = player:WaitForChild("PlayerGui")

local function frame(name, props, parent)
	local f = Instance.new("Frame")
	f.Name = name
	f.BorderSizePixel = 0
	for k, v in pairs(props) do f[k] = v end
	f.Parent = parent or gui
	return f
end

-- vignette: four edge frames fading inward (tinted crimson/black on demand)
local vig = frame("Vignette", { Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1 })
local vigEdges = {}
for _, spec in ipairs({
	{ "Top", UDim2.fromScale(1, 0.38), UDim2.fromScale(0, 0), 90 },
	{ "Bottom", UDim2.fromScale(1, 0.38), UDim2.fromScale(0, 0.62), -90 },
	{ "Left", UDim2.fromScale(0.32, 1), UDim2.fromScale(0, 0), 0 },
	{ "Right", UDim2.fromScale(0.32, 1), UDim2.fromScale(0.68, 0), 180 },
}) do
	local e = frame("Vig" .. spec[1], { Size = spec[2], Position = spec[3], BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 1 }, vig)
	local g = Instance.new("UIGradient")
	g.Rotation = spec[4]
	g.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(1, 1) })
	g.Parent = e
	table.insert(vigEdges, e)
end
local choke = frame("Choke", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.fromRGB(70, 0, 6), BackgroundTransparency = 1 })
local black = frame("Blackout", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.new(0, 0, 0), BackgroundTransparency = 1 })
local flash = frame("WarmFlash", { Size = UDim2.fromScale(1, 1), BackgroundColor3 = Color3.fromRGB(255, 236, 190), BackgroundTransparency = 1 })

-- the banner
local banner = frame("Banner", {
	AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.74), Size = UDim2.fromScale(0.62, 0.14), -- rev 6: 0.8 -> 0.74, clear of the hotbar
	BackgroundColor3 = Color3.fromRGB(34, 24, 14), BackgroundTransparency = 0.1, Visible = false,
})
do
	local c = Instance.new("UICorner"); c.CornerRadius = UDim.new(0, 6); c.Parent = banner
	local s = Instance.new("UIStroke"); s.Color = Color3.fromRGB(176, 141, 62); s.Thickness = 2; s.Parent = banner
	local g = Instance.new("UIGradient")
	g.Color = ColorSequence.new(Color3.fromRGB(70, 50, 28), Color3.fromRGB(30, 20, 12))
	g.Rotation = 90
	g.Parent = banner
end
local title = Instance.new("TextLabel")
title.Name = "Title"
title.BackgroundTransparency = 1
title.Position = UDim2.fromScale(0.03, 0.04)
title.Size = UDim2.fromScale(0.94, 0.24)
title.Font = Enum.Font.Antique
title.TextScaled = true
title.TextColor3 = Color3.fromRGB(176, 141, 62)
title.Text = "THE TRIAL OF JOE WIRTH"
title.Parent = banner
local body = Instance.new("TextLabel")
body.Name = "Line"
body.BackgroundTransparency = 1
body.Position = UDim2.fromScale(0.04, 0.3)
body.Size = UDim2.fromScale(0.92, 0.62)
body.Font = Enum.Font.Garamond
body.TextScaled = true
body.TextWrapped = true
body.TextColor3 = COL.PlaqueText
body.Text = ""
body.Parent = banner
do
	local lim = Instance.new("UITextSizeConstraint"); lim.MaxTextSize = 40; lim.Parent = body
end

local seq = 0 -- bumps on every new sequence/reset so stale coroutines stop
local function tween(obj, t, goals, style)
	local tw = TweenService:Create(obj, TweenInfo.new(t, style or Enum.EasingStyle.Sine, Enum.EasingDirection.Out), goals)
	tw:Play()
	return tw
end

local camera = workspace.CurrentCamera
local baseFov
local shakeAmp = 0
local shakeBound = false
local function setShake(a)
	shakeAmp = a
	if a > 0 and not shakeBound then
		shakeBound = true
		RunService:BindToRenderStep("RacCigarShake", Enum.RenderPriority.Camera.Value + 1, function()
			if shakeAmp <= 0 then return end
			local t = os.clock() * 31
			camera = workspace.CurrentCamera
			camera.CFrame = camera.CFrame * CFrame.Angles(math.noise(t, 0.3) * shakeAmp, math.noise(0.7, t) * shakeAmp, math.noise(t, t) * shakeAmp * 0.5)
		end)
	elseif a <= 0 and shakeBound then
		shakeBound = false
		RunService:UnbindFromRenderStep("RacCigarShake")
	end
end
local function setFov(target, t)
	camera = workspace.CurrentCamera
	baseFov = baseFov or camera.FieldOfView
	tween(camera, t or 1.5, { FieldOfView = target or baseFov })
end
local function setVignette(alpha, color, t)
	for _, e in ipairs(vigEdges) do
		e.BackgroundColor3 = color or Color3.new(0, 0, 0)
		tween(e, t or 1, { BackgroundTransparency = 1 - alpha })
	end
end

local function clearFx()
	seq += 1
	setShake(0)
	setVignette(0, nil, 0.6)
	tween(choke, 0.6, { BackgroundTransparency = 1 })
	tween(black, 0.8, { BackgroundTransparency = 1 })
	tween(flash, 0.4, { BackgroundTransparency = 1 })
	banner.Visible = false
	if baseFov then setFov(baseFov, 0.8) end
end

-- shows lines one after another; onLine(i) fires as each starts. Returns false if interrupted.
local function playLines(lines, vars, onLine)
	seq += 1
	local my = seq
	banner.Visible = true
	for i, ln in ipairs(lines) do
		if seq ~= my then return false end
		local text = ln[1]
		for k, v in pairs(vars or {}) do text = string.gsub(text, "{" .. k .. "}", tostring(v)) end
		if onLine then task.spawn(onLine, i) end
		body.Text = text
		body.MaxVisibleGraphemes = 0
		local n = utf8.len(text) or #text
		local typed = 0
		local t0 = os.clock()
		while typed < n do
			task.wait(C.Timing.TypePerChar)
			if seq ~= my then return false end
			typed = math.min(n, math.floor((os.clock() - t0) / C.Timing.TypePerChar))
			body.MaxVisibleGraphemes = typed
		end
		body.MaxVisibleGraphemes = -1
		local rest = ln[2] - (os.clock() - t0)
		if rest > 0 then task.wait(rest) end
	end
	if seq == my then banner.Visible = false end
	return seq == my
end

local function playLocal(id, vol)
	local s = Instance.new("Sound")
	s.SoundId = "rbxassetid://" .. tostring(id)
	s.Volume = vol or 1
	s.Parent = gui
	SoundService:PlayLocalSound(s)
	task.delay(8, function() s:Destroy() end)
end

local evt = ReplicatedStorage:WaitForChild("JayRemotes"):WaitForChild(C.RemoteName)
evt.OnClientEvent:Connect(function(kind, data)
	data = data or {}
	if kind == "Intro" then
		clearFx()
		setVignette(0.55, nil, 2)
		setFov((baseFov or workspace.CurrentCamera.FieldOfView) - 8, 3)
		setShake(0.004)
		task.delay(0.6, function() setShake(0) end)
		task.spawn(playLines, C.Lines.Intro, { name = data.name or "Traveler" }, function(i)
			if i == #C.Lines.Intro then setShake(0.002); task.delay(1.2, function() setShake(0) end) end
		end)
	elseif kind == "Poorly" then
		local me = data.chooser == player.UserId
		task.spawn(playLines, C.Lines.Poorly, {}, function(i)
			if not me then
				if i == 3 then setVignette(0.7, Color3.fromRGB(60, 0, 6), 1) end
				return
			end
			if i == 1 then
				setShake(0.004)
				setFov((baseFov or 70) - 14, 2.5)
			elseif i == 2 then
				setShake(0.01)
				setVignette(0.8, Color3.fromRGB(70, 0, 6), 2.5)
				tween(choke, 3, { BackgroundTransparency = 0.6 })
			elseif i == 3 then
				setShake(0.02)
				tween(choke, 2.5, { BackgroundTransparency = 0.35 })
			elseif i == 4 then
				setShake(0.035)
				tween(black, C.Lines.Poorly[4][2], { BackgroundTransparency = 0.15 })
			elseif i == 5 then
				playLocal(C.Sounds.DeathScream, 0.8)
				setShake(0.05)
				tween(black, 0.4, { BackgroundTransparency = 0 })
				task.delay(1.2, function() setShake(0) end)
			end
		end)
	elseif kind == "Wisely" then
		task.spawn(playLines, C.Lines.Wisely, {}, function(i)
			if i == 1 then
				setShake(0.003)
			elseif i == 3 then
				setShake(0)
				flash.BackgroundTransparency = 0.45
				tween(flash, 1.4, { BackgroundTransparency = 1 })
				setVignette(0.25, nil, 1.5)
				if baseFov then setFov(baseFov, 2) end
			elseif i == 5 then
				setVignette(0, nil, 2)
			end
		end)
	elseif kind == "Unlocked" then
		setShake(0)
	elseif kind == "Reset" then
		clearFx()
	end
end)

player.CharacterAdded:Connect(function()
	task.wait(0.2)
	clearFx()
end)
log("ready|%d tagged mesh(es)", #CollectionService:GetTagged(C.CarveTag))
