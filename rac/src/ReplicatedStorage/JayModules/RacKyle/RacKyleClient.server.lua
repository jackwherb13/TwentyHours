-- RacKyleClient (Script, RunContext = Client via meta)  -- Grok Bot "RAC builder", Dec 17 2026 (kyle1)
-- Client side of RacKyle:
--   1. Kyle's face: decodes KyleFacePixels (Sleep / Awake, 160x208 RGBA8, base64) into two EditableImages and puts the
--      right one on Workspace.RacTrainer.HeadRig.HeadShell.FaceDecal (a Decal: lit like everything else, no glow).
--      Swaps when the model attribute FaceAwake changes.
--   2. The eat scare: when ReplicatedStorage.RacTrainerEat fires for THIS player, a full-screen face (Eat, 224x224)
--      slams in, zooms and shakes with a red pulse for ~1.1 s, with a 2D roar + chomp, then cuts to black until the
--      character dies and respawns (the game's normal respawn).
-- Sounds: roar 9113980319, chomp 9119559515 (never 9114826037). Output lines: RACKYLE|CLIENT|...
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local AssetService = game:GetService("AssetService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local player = Players.LocalPlayer

local function log(fmt, ...)
	print("RACKYLE|CLIENT|" .. string.format(fmt, ...))
end

local lut = table.create(256, -1)
do
	local chars = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
	for i = 1, #chars do
		lut[string.byte(chars, i)] = i - 1
	end
end
local function decode(img)
	local w, h, ch, data = img.Width, img.Height, img.Channels, img.Data
	local n = #data
	local raw = buffer.create(math.floor(n / 4) * 3 + 3)
	local o, i = 0, 1
	while i <= n do
		local a = lut[string.byte(data, i)]
		local b = lut[string.byte(data, i + 1)]
		local c = lut[string.byte(data, i + 2)]
		local d = lut[string.byte(data, i + 3)]
		if not a or not b or a < 0 or b < 0 then
			break
		end
		buffer.writeu8(raw, o, bit32.bor(bit32.lshift(a, 2), bit32.rshift(b, 4)))
		o += 1
		if c and c >= 0 then
			buffer.writeu8(raw, o, bit32.band(bit32.bor(bit32.lshift(b, 4), bit32.rshift(c, 2)), 255))
			o += 1
			if d and d >= 0 then
				buffer.writeu8(raw, o, bit32.band(bit32.bor(bit32.lshift(c, 6), d), 255))
				o += 1
			end
		end
		i += 4
	end
	if o ~= w * h * ch then
		error(("decoded %d bytes, expected %d"):format(o, w * h * ch))
	end
	local rgba = buffer.create(w * h * 4)
	for k = 0, w * h - 1 do
		buffer.writeu8(rgba, k * 4, buffer.readu8(raw, k * ch))
		buffer.writeu8(rgba, k * 4 + 1, buffer.readu8(raw, k * ch + 1))
		buffer.writeu8(rgba, k * 4 + 2, buffer.readu8(raw, k * ch + 2))
		buffer.writeu8(rgba, k * 4 + 3, ch == 4 and buffer.readu8(raw, k * ch + 3) or 255)
	end
	local ei = AssetService:CreateEditableImage({ Size = Vector2.new(w, h) })
	if not ei then
		error("CreateEditableImage returned nil (memory budget?)")
	end
	ei:WritePixelsBuffer(Vector2.zero, Vector2.new(w, h), rgba)
	return ei
end

local px = require(script.Parent:WaitForChild("KyleFacePixels", 30))
local faces = {}
local eatImage

---------------------------------------------------------------- 1. face on the head
task.spawn(function()
	local t0 = os.clock()
	local ok, err = pcall(function()
		faces.Sleep = Content.fromObject(decode(px.Sleep))
		faces.Awake = Content.fromObject(decode(px.Awake))
		local m = workspace:WaitForChild("RacTrainer", 300)
		if not m then
			error("Workspace.RacTrainer never appeared")
		end
		local rig = m:WaitForChild("HeadRig", 30)
		local shell = rig and rig:WaitForChild("HeadShell", 30)
		local decal = shell and shell:WaitForChild("FaceDecal", 30)
		if not decal then
			error("FaceDecal not found")
		end
		local function apply()
			decal.TextureContent = m:GetAttribute("FaceAwake") and faces.Awake or faces.Sleep
		end
		apply()
		m:GetAttributeChangedSignal("FaceAwake"):Connect(apply)
		log("FACE|drawn|2 EditableImages %dx%d on %s|%.2fs", px.Sleep.Width, px.Sleep.Height, decal:GetFullName(), os.clock() - t0)
	end)
	if not ok then
		log("FACE|FAILED|%s", tostring(err))
	end
end)

---------------------------------------------------------------- 2. eat scare
local function eatScare()
	if not eatImage then
		local ok, e = pcall(function()
			return Content.fromObject(decode(px.Eat))
		end)
		if ok then
			eatImage = e
		else
			log("EAT|image FAILED|%s", tostring(e))
		end
	end
	local pg = player:WaitForChild("PlayerGui")
	local gui = Instance.new("ScreenGui")
	gui.Name = "RacTrainerEatScare"
	gui.IgnoreGuiInset = true
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 150
	gui.Parent = pg
	local bg = Instance.new("Frame")
	bg.Size = UDim2.fromScale(1, 1)
	bg.BackgroundColor3 = Color3.new(0, 0, 0)
	bg.BorderSizePixel = 0
	bg.Parent = gui
	local img = Instance.new("ImageLabel")
	img.AnchorPoint = Vector2.new(0.5, 0.5)
	img.Position = UDim2.fromScale(0.5, 0.5)
	img.Size = UDim2.fromScale(0.6, 0.6)
	img.BackgroundTransparency = 1
	img.ScaleType = Enum.ScaleType.Crop
	if eatImage then
		img.ImageContent = eatImage
	end
	img.Parent = bg
	local ar = Instance.new("UIAspectRatioConstraint")
	ar.AspectRatio = 1
	ar.DominantAxis = Enum.DominantAxis.Width
	ar.Parent = img
	local red = Instance.new("Frame")
	red.Size = UDim2.fromScale(1, 1)
	red.BackgroundColor3 = Color3.fromRGB(120, 0, 0)
	red.BackgroundTransparency = 1
	red.BorderSizePixel = 0
	red.ZIndex = 3
	red.Parent = bg
	for _, spec in ipairs({ { "rbxassetid://9113980319", 3, 0.95 }, { "rbxassetid://9119559515", 3.5, 1.05 } }) do
		local s = Instance.new("Sound")
		s.SoundId = spec[1]
		s.Volume = spec[2]
		s.PlaybackSpeed = spec[3]
		s.Parent = gui
		s:Play()
	end
	local cam = workspace.CurrentCamera
	local t = 0
	local conn
	conn = RunService.RenderStepped:Connect(function(dt)
		t += dt
		local k = math.clamp(t / 0.22, 0, 1)
		local zoom = 0.6 + 0.9 * (1 - (1 - k) ^ 3) + 0.25 * math.clamp((t - 0.22) / 0.9, 0, 1)
		local shake = 0.025 * (1 - math.clamp(t / 1.2, 0, 1)) + 0.008
		img.Size = UDim2.fromScale(zoom, zoom)
		img.Position = UDim2.fromScale(0.5 + (math.random() - 0.5) * shake * 2, 0.5 + (math.random() - 0.5) * shake * 2)
		img.Rotation = (math.random() - 0.5) * 6 * (1 - math.clamp(t / 1.2, 0, 1))
		red.BackgroundTransparency = 0.55 + 0.4 * math.abs(math.sin(t * 22))
		if cam then
			cam.CFrame = cam.CFrame * CFrame.Angles((math.random() - 0.5) * 0.02, (math.random() - 0.5) * 0.02, 0)
		end
	end)
	task.delay(1.15, function()
		conn:Disconnect()
		img.Visible = false
		red.BackgroundTransparency = 1
	end)
	-- stay black until the new character arrives (or 8 s at most)
	local done = false
	local cConn
	cConn = player.CharacterAdded:Connect(function()
		done = true
	end)
	local t0 = os.clock()
	while not done and os.clock() - t0 < 8 do
		task.wait(0.1)
	end
	cConn:Disconnect()
	gui:Destroy()
end

local remote = ReplicatedStorage:WaitForChild("RacTrainerEat", 300)
if remote then
	remote.OnClientEvent:Connect(function()
		if ReplicatedStorage:GetAttribute("RacGameStarted") ~= true then
			log("GATE|eat scare ignored before start")
			return -- start1: game not started yet
		end
		log("EAT|scare shown")
		task.spawn(eatScare)
	end)
else
	log("FAILED|ReplicatedStorage.RacTrainerEat never appeared")
end
