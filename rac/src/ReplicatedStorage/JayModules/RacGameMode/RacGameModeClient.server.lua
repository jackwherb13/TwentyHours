-- Script (RunContext = Client): ReplicatedStorage/JayModules/RacGameMode/RacGameModeClient
-- Start menu (Survival / Hardcore + Duos lobby + How to Play), Survival death counter HUD,
-- Hardcore 1-life spectate & Game Over + Restart UI.
-- ScreenGui only: zero world Lights, zero Neon, zero "door" in any instance name.
-- Log tags: RACMODE|... and RACDUO|...

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SocialService = game:GetService("SocialService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")

local player = Players.LocalPlayer
if not player then return end
print("RACMODE|client_boot|RacGameModeClient started")

local Logic = require(script.Parent:WaitForChild("Logic"))
local remotes = ReplicatedStorage:WaitForChild("RacGameModeRemotes", 30)
if not remotes then
	warn("RACMODE|WARN|remotes_missing")
	return
end

local selectModeEv = remotes:WaitForChild("SelectMode")
local pressPlayEv = remotes:WaitForChild("PressPlay")
local restartEv = remotes:WaitForChild("RequestRestart")
local stateSyncEv = remotes:WaitForChild("StateSync")
local notifyEv = remotes:WaitForChild("EventNotify")

local playerGui = player:WaitForChild("PlayerGui")
local joinClock = os.clock()
-- GM-11: did this client join after the shared RacIntroBiosDone was already set?
local joinedAfterSharedBios = ReplicatedStorage:GetAttribute("RacIntroBiosDone") == true
local ownBiosDone = false

local currentSnap = {
	hostUserId = ReplicatedStorage:GetAttribute("RacHostUserId") or 0,
	selectedMode = ReplicatedStorage:GetAttribute("RacMode") or Logic.DEFAULT_MODE,
	startPressed = ReplicatedStorage:GetAttribute("RacStartPressed") == true,
	gameStarted = ReplicatedStorage:GetAttribute("RacGameStarted") == true,
	gameOver = ReplicatedStorage:GetAttribute("RacHardcoreGameOver") == true,
	isDuo = ReplicatedStorage:GetAttribute("RacDuo") == true,
	playerCount = ReplicatedStorage:GetAttribute("RacPlayerCount") or #Players:GetPlayers(),
	players = {},
}

local function logMode(fmt, ...)
	print("RACMODE|" .. string.format(fmt, ...))
end

local function logDuo(fmt, ...)
	print("RACDUO|" .. string.format(fmt, ...))
end

local function isLocalHost()
	return currentSnap.hostUserId == player.UserId
end

---------------------------------------------------------------- UI helpers
local function addCorner(inst, radius)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, radius)
	c.Parent = inst
	return c
end

local function addStroke(inst, color, thickness, transparency)
	local s = Instance.new("UIStroke")
	s.Color = color
	s.Thickness = thickness or 1.5
	s.Transparency = transparency or 0
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = inst
	return s
end

local COLORS = {
	Bg = Color3.fromRGB(10, 10, 14),
	Panel = Color3.fromRGB(18, 18, 24),
	Card = Color3.fromRGB(24, 24, 32),
	CardHover = Color3.fromRGB(32, 32, 42),
	Survival = Color3.fromRGB(218, 168, 72),
	SurvivalBg = Color3.fromRGB(36, 30, 18),
	Hardcore = Color3.fromRGB(210, 44, 44),
	HardcoreBg = Color3.fromRGB(40, 16, 18),
	Text = Color3.fromRGB(242, 238, 230),
	Muted = Color3.fromRGB(172, 168, 160),
	Border = Color3.fromRGB(64, 64, 76),
	PlayGreen = Color3.fromRGB(186, 38, 38),
	ButtonDark = Color3.fromRGB(34, 34, 46),
}

---------------------------------------------------------------- Start Menu UI
local menuGui = nil
local menuVisible = false
local menuRefs = {}
local menuKeyConn = nil
local menuShownOnce = false
local loadReady = false -- loading1
local tryShowMenu -- loading1: forward declaration (finishLoading calls it)

local function updateMenuVisuals()
	if not menuGui or not menuRefs.survivalCard then return end
	local host = isLocalHost()
	local mode = currentSnap.selectedMode or Logic.DEFAULT_MODE
	local count = math.max(currentSnap.playerCount or 0, #Players:GetPlayers())

	menuRefs.lobbyLabel.Text = Logic.formatLobbyText(count)

	local isSurv = (mode == Logic.MODES.Survival)
	menuRefs.survivalCard.BackgroundColor3 = isSurv and COLORS.SurvivalBg or COLORS.Card
	menuRefs.survivalStroke.Color = isSurv and COLORS.Survival or COLORS.Border
	menuRefs.survivalStroke.Thickness = isSurv and 3 or 1.5
	menuRefs.survivalBadge.Visible = isSurv

	menuRefs.hardcoreCard.BackgroundColor3 = (not isSurv) and COLORS.HardcoreBg or COLORS.Card
	menuRefs.hardcoreStroke.Color = (not isSurv) and COLORS.Hardcore or COLORS.Border
	menuRefs.hardcoreStroke.Thickness = (not isSurv) and 3 or 1.5
	menuRefs.hardcoreBadge.Visible = not isSurv

	if host then
		menuRefs.playBtn.Visible = true
		menuRefs.playBtn.Active = true
		menuRefs.playBtn.AutoButtonColor = true
		menuRefs.playBtn.Text = "PLAY  (" .. string.upper(mode) .. ")"
		menuRefs.playBtn.BackgroundColor3 = isSurv and Color3.fromRGB(176, 126, 38) or COLORS.Hardcore
		menuRefs.waitLabel.Visible = false
		menuRefs.roleHint.Text = "You are Host  •  Pick a mode and press PLAY"
	else
		menuRefs.playBtn.Visible = false
		menuRefs.waitLabel.Visible = true
		menuRefs.waitLabel.Text = string.format("Waiting for host...  (Selected: %s)", mode)
		menuRefs.roleHint.Text = "Duos Partner  •  Host selects the mode"
	end

	-- Disable invite button if server is already 2/2
	if menuRefs.inviteBtn then
		menuRefs.inviteBtn.Visible = (count < Logic.MAX_PLAYERS)
	end
end

local function closeMenu(fade)
	if menuKeyConn then
		menuKeyConn:Disconnect()
		menuKeyConn = nil
	end
	menuVisible = false
	if not menuGui then return end
	local g = menuGui
	menuGui = nil
	menuRefs = {}
	if fade and g:FindFirstChild("Backdrop") then
		local bd = g.Backdrop
		TweenService:Create(bd, TweenInfo.new(0.4, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			BackgroundTransparency = 1,
		}):Play()
		if bd:FindFirstChild("Container") then
			bd.Container.Visible = false
		end
		task.delay(0.42, function()
			if g.Parent then g:Destroy() end
		end)
	else
		g:Destroy()
	end
end

local function buildMenu()
	if menuGui then return end
	menuVisible = true

	local gui = Instance.new("ScreenGui")
	gui.Name = "RacModeMenuGui"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 1600 -- above RacIntroUI (1500), so the menu is visible and clickable during the bios flyover
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = playerGui
	menuGui = gui

	local backdrop = Instance.new("Frame")
	backdrop.Name = "Backdrop"
	backdrop.Size = UDim2.fromScale(1, 1)
	backdrop.BackgroundColor3 = COLORS.Bg
	backdrop.BackgroundTransparency = 0.25
	backdrop.BorderSizePixel = 0
	backdrop.Parent = gui

	local container = Instance.new("Frame")
	container.Name = "Container"
	container.AnchorPoint = Vector2.new(0.5, 0.5)
	container.Position = UDim2.fromScale(0.5, 0.5)
	container.Size = UDim2.new(0.92, 0, 0.88, 0)
	container.BackgroundColor3 = COLORS.Panel
	container.BackgroundTransparency = 0.06
	container.BorderSizePixel = 0
	container.Parent = backdrop
	addCorner(container, 14)
	addStroke(container, Color3.fromRGB(90, 32, 32), 2, 0.2)

	local sizeCap = Instance.new("UISizeConstraint")
	sizeCap.MaxSize = Vector2.new(820, 600)
	sizeCap.MinSize = Vector2.new(310, 420)
	sizeCap.Parent = container

	local pad = Instance.new("UIPadding")
	pad.PaddingTop = UDim.new(0, 16)
	pad.PaddingBottom = UDim.new(0, 16)
	pad.PaddingLeft = UDim.new(0, 20)
	pad.PaddingRight = UDim.new(0, 20)
	pad.Parent = container

	-- Header row
	local header = Instance.new("Frame")
	header.Name = "Header"
	header.Size = UDim2.new(1, 0, 0, 56)
	header.BackgroundTransparency = 1
	header.Parent = container

	local title = Instance.new("TextLabel")
	title.Name = "Title"
	title.BackgroundTransparency = 1
	title.Size = UDim2.new(0.58, 0, 0, 34)
	title.Font = Enum.Font.GothamBlack
	title.Text = "20 HOUR WEEKS"
	title.TextColor3 = COLORS.Text
	title.TextScaled = true
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.Parent = header

	local roleHint = Instance.new("TextLabel")
	roleHint.Name = "RoleHint"
	roleHint.BackgroundTransparency = 1
	roleHint.Position = UDim2.new(0, 0, 0, 34)
	roleHint.Size = UDim2.new(0.62, 0, 0, 20)
	roleHint.Font = Enum.Font.GothamMedium
	roleHint.Text = "Pick a mode and press PLAY"
	roleHint.TextColor3 = COLORS.Muted
	roleHint.TextScaled = true
	roleHint.TextXAlignment = Enum.TextXAlignment.Left
	roleHint.Parent = header

	-- Lobby pill + Invite Friend button (top-right)
	local lobbyBox = Instance.new("Frame")
	lobbyBox.Name = "LobbyBox"
	lobbyBox.AnchorPoint = Vector2.new(1, 0)
	lobbyBox.Position = UDim2.new(1, 0, 0, 2)
	lobbyBox.Size = UDim2.new(0.4, 0, 0, 44)
	lobbyBox.BackgroundTransparency = 1
	lobbyBox.Parent = header

	local lobbyLayout = Instance.new("UIListLayout")
	lobbyLayout.FillDirection = Enum.FillDirection.Horizontal
	lobbyLayout.HorizontalAlignment = Enum.HorizontalAlignment.Right
	lobbyLayout.VerticalAlignment = Enum.VerticalAlignment.Center
	lobbyLayout.Padding = UDim.new(0, 8)
	lobbyLayout.Parent = lobbyBox

	local lobbyLabel = Instance.new("TextLabel")
	lobbyLabel.Name = "LobbyCount"
	lobbyLabel.Size = UDim2.new(0, 108, 0, 36)
	lobbyLabel.BackgroundColor3 = COLORS.ButtonDark
	lobbyLabel.Font = Enum.Font.GothamBold
	lobbyLabel.Text = "Players 1/2"
	lobbyLabel.TextColor3 = COLORS.Text
	lobbyLabel.TextSize = 15
	lobbyLabel.Parent = lobbyBox
	addCorner(lobbyLabel, 8)
	addStroke(lobbyLabel, COLORS.Border, 1, 0.3)

	local inviteBtn = Instance.new("TextButton")
	inviteBtn.Name = "InviteFriend"
	inviteBtn.Size = UDim2.new(0, 124, 0, 36)
	inviteBtn.BackgroundColor3 = Color3.fromRGB(48, 72, 118)
	inviteBtn.Font = Enum.Font.GothamBold
	inviteBtn.Text = "+ Invite Friend"
	inviteBtn.TextColor3 = COLORS.Text
	inviteBtn.TextSize = 14
	inviteBtn.AutoButtonColor = true
	inviteBtn.Parent = lobbyBox
	addCorner(inviteBtn, 8)
	addStroke(inviteBtn, Color3.fromRGB(92, 130, 200), 1, 0.25)

	inviteBtn.Activated:Connect(function()
		task.spawn(function()
			local okCan, canSend = pcall(function()
				return SocialService:CanSendGameInviteAsync(player)
			end)
			if okCan and canSend then
				local okPrompt, errPrompt = pcall(function()
					SocialService:PromptGameInvite(player)
				end)
				if not okPrompt then
					logMode("WARN|invite_prompt_failed|err=%s", tostring(errPrompt))
				end
			else
				inviteBtn.Text = "Unavailable"
				task.delay(1.8, function()
					if inviteBtn.Parent then inviteBtn.Text = "+ Invite Friend" end
				end)
			end
		end)
	end)

	-- Mode cards row
	local cardsRow = Instance.new("Frame")
	cardsRow.Name = "ModeCards"
	cardsRow.Position = UDim2.new(0, 0, 0, 68)
	cardsRow.Size = UDim2.new(1, 0, 0, 168)
	cardsRow.BackgroundTransparency = 1
	cardsRow.Parent = container

	local function makeCard(name, posX, modeKey, heading, desc, accent)
		local btn = Instance.new("TextButton")
		btn.Name = name
		btn.Position = UDim2.new(posX, 0, 0, 0)
		btn.Size = UDim2.new(0.485, 0, 1, 0)
		btn.BackgroundColor3 = COLORS.Card
		btn.Text = ""
		btn.AutoButtonColor = true
		btn.Parent = cardsRow
		addCorner(btn, 12)
		local stroke = addStroke(btn, COLORS.Border, 1.5, 0)

		local cPad = Instance.new("UIPadding")
		cPad.PaddingTop = UDim.new(0, 14)
		cPad.PaddingBottom = UDim.new(0, 14)
		cPad.PaddingLeft = UDim.new(0, 16)
		cPad.PaddingRight = UDim.new(0, 16)
		cPad.Parent = btn

		local badge = Instance.new("TextLabel")
		badge.Name = "SelectedBadge"
		badge.AnchorPoint = Vector2.new(1, 0)
		badge.Position = UDim2.new(1, 0, 0, 0)
		badge.Size = UDim2.new(0, 88, 0, 22)
		badge.BackgroundColor3 = accent
		badge.Font = Enum.Font.GothamBlack
		badge.Text = "SELECTED"
		badge.TextColor3 = Color3.fromRGB(16, 16, 18)
		badge.TextSize = 11
		badge.Visible = false
		badge.Parent = btn
		addCorner(badge, 6)

		local h = Instance.new("TextLabel")
		h.Name = "Heading"
		h.BackgroundTransparency = 1
		h.Position = UDim2.new(0, 0, 0, 4)
		h.Size = UDim2.new(0.7, 0, 0, 32)
		h.Font = Enum.Font.GothamBlack
		h.Text = heading
		h.TextColor3 = accent
		h.TextScaled = true
		h.TextXAlignment = Enum.TextXAlignment.Left
		h.Parent = btn

		local d = Instance.new("TextLabel")
		d.Name = "Description"
		d.BackgroundTransparency = 1
		d.Position = UDim2.new(0, 0, 0, 46)
		d.Size = UDim2.new(1, 0, 0, 66)
		d.Font = Enum.Font.GothamMedium
		d.Text = desc
		d.TextColor3 = COLORS.Text
		d.TextSize = 17
		d.TextWrapped = true
		d.TextXAlignment = Enum.TextXAlignment.Left
		d.TextYAlignment = Enum.TextYAlignment.Top
		d.Parent = btn

		local keyHint = Instance.new("TextLabel")
		keyHint.Name = "KeyHint"
		keyHint.BackgroundTransparency = 1
		keyHint.AnchorPoint = Vector2.new(0, 1)
		keyHint.Position = UDim2.new(0, 0, 1, 0)
		keyHint.Size = UDim2.new(1, 0, 0, 20)
		keyHint.Font = Enum.Font.Gotham
		keyHint.Text = (modeKey == Logic.MODES.Survival) and "[1] or Tap to select" or "[2] or Tap to select"
		keyHint.TextColor3 = COLORS.Muted
		keyHint.TextSize = 13
		keyHint.TextXAlignment = Enum.TextXAlignment.Left
		keyHint.Parent = btn

		btn.Activated:Connect(function()
			if not isLocalHost() then return end
			currentSnap.selectedMode = modeKey
			updateMenuVisuals()
			selectModeEv:FireServer(modeKey)
		end)

		return btn, stroke, badge
	end

	local survCard, survStroke, survBadge = makeCard(
		"SurvivalCard", 0, Logic.MODES.Survival,
		"SURVIVAL",
		"Unlimited lives.\nDeaths are counted.",
		COLORS.Survival
	)
	local hardCard, hardStroke, hardBadge = makeCard(
		"HardcoreCard", 0.515, Logic.MODES.Hardcore,
		"HARDCORE",
		"One life.\nDie and it's game over.",
		COLORS.Hardcore
	)

	-- Play / Waiting row
	local actionRow = Instance.new("Frame")
	actionRow.Name = "ActionRow"
	actionRow.Position = UDim2.new(0, 0, 0, 248)
	actionRow.Size = UDim2.new(1, 0, 0, 56)
	actionRow.BackgroundTransparency = 1
	actionRow.Parent = container

	local playBtn = Instance.new("TextButton")
	playBtn.Name = "PlayButton"
	playBtn.AnchorPoint = Vector2.new(0.5, 0)
	playBtn.Position = UDim2.new(0.5, 0, 0, 0)
	playBtn.Size = UDim2.new(0.62, 0, 1, 0)
	playBtn.BackgroundColor3 = COLORS.Hardcore
	playBtn.Font = Enum.Font.GothamBlack
	playBtn.Text = "PLAY"
	playBtn.TextColor3 = COLORS.Text
	playBtn.TextSize = 22
	playBtn.Parent = actionRow
	addCorner(playBtn, 10)
	addStroke(playBtn, Color3.fromRGB(255, 220, 200), 1.5, 0.4)

	playBtn.Activated:Connect(function()
		if not isLocalHost() then return end
		playBtn.Active = false
		playBtn.Text = "STARTING..."
		pressPlayEv:FireServer()
	end)

	local waitLabel = Instance.new("TextLabel")
	waitLabel.Name = "WaitingLabel"
	waitLabel.Size = UDim2.fromScale(1, 1)
	waitLabel.BackgroundColor3 = COLORS.ButtonDark
	waitLabel.Font = Enum.Font.GothamBold
	waitLabel.Text = "Waiting for host..."
	waitLabel.TextColor3 = COLORS.Survival
	waitLabel.TextSize = 18
	waitLabel.Visible = false
	waitLabel.Parent = actionRow
	addCorner(waitLabel, 10)
	addStroke(waitLabel, COLORS.Border, 1, 0.3)

	-- How to Play panel
	local helpBox = Instance.new("Frame")
	helpBox.Name = "HowToPlay"
	helpBox.Position = UDim2.new(0, 0, 0, 318)
	helpBox.Size = UDim2.new(1, 0, 1, -318)
	helpBox.BackgroundColor3 = Color3.fromRGB(14, 14, 19)
	helpBox.BorderSizePixel = 0
	helpBox.Parent = container
	addCorner(helpBox, 10)
	addStroke(helpBox, COLORS.Border, 1, 0.4)

	local hPad = Instance.new("UIPadding")
	hPad.PaddingTop = UDim.new(0, 10)
	hPad.PaddingBottom = UDim.new(0, 10)
	hPad.PaddingLeft = UDim.new(0, 14)
	hPad.PaddingRight = UDim.new(0, 14)
	hPad.Parent = helpBox

	local helpTitle = Instance.new("TextLabel")
	helpTitle.Name = "HelpTitle"
	helpTitle.BackgroundTransparency = 1
	helpTitle.Size = UDim2.new(1, 0, 0, 22)
	helpTitle.Font = Enum.Font.GothamBlack
	helpTitle.Text = "HOW TO PLAY"
	helpTitle.TextColor3 = COLORS.Survival
	helpTitle.TextSize = 14
	helpTitle.TextXAlignment = Enum.TextXAlignment.Left
	helpTitle.Parent = helpBox

	local helpBody = Instance.new("TextLabel")
	helpBody.Name = "HelpBody"
	helpBody.BackgroundTransparency = 1
	helpBody.Position = UDim2.new(0, 0, 0, 26)
	helpBody.Size = UDim2.new(1, 0, 1, -26)
	helpBody.Font = Enum.Font.Gotham
	helpBody.TextColor3 = COLORS.Text
	helpBody.TextSize = 14
	helpBody.TextWrapped = true
	helpBody.TextXAlignment = Enum.TextXAlignment.Left
	helpBody.TextYAlignment = Enum.TextYAlignment.Top
	helpBody.TextScaled = true
	local helpTextCap = Instance.new("UITextSizeConstraint")
	helpTextCap.MaxTextSize = 14
	helpTextCap.Parent = helpBody
	helpBody.Text = table.concat({
		"• GOAL: Bring 5 quest items to Sam, unlock the Cigar Room with his Brass Key, win the Cigar, trade it for the RAC Keycard, and escape.",
		"• CANDLE: Always lit in your off hand. It can't be dropped.",
		"• 2 SLOTS: Keys 1 and 2 hold your items. Both full? \"Hands full\" shows, and items stay where they are.",
		"• CHESTS: Open chests to find boosts.",
		"• KEYPADS: Find keypad codes to open locked rooms.",
		"• HIDE: Jay and Dan hunt you in the dark. Hide from them.",
		"• MODES: Survival = unlimited lives, deaths are counted. Hardcore = one life.",
	}, "\n")
	helpBody.Parent = helpBox

	menuRefs = {
		lobbyLabel = lobbyLabel,
		inviteBtn = inviteBtn,
		roleHint = roleHint,
		survivalCard = survCard,
		survivalStroke = survStroke,
		survivalBadge = survBadge,
		hardcoreCard = hardCard,
		hardcoreStroke = hardStroke,
		hardcoreBadge = hardBadge,
		playBtn = playBtn,
		waitLabel = waitLabel,
	}

	-- Keyboard navigation while menu is open (1/2 or Left/Right select, Enter plays)
	menuKeyConn = UserInputService.InputBegan:Connect(function(input, gameProcessed)
		if gameProcessed or not menuVisible or not isLocalHost() then return end
		local kc = input.KeyCode
		if kc == Enum.KeyCode.One or kc == Enum.KeyCode.Left then
			currentSnap.selectedMode = Logic.MODES.Survival
			updateMenuVisuals()
			selectModeEv:FireServer(Logic.MODES.Survival)
		elseif kc == Enum.KeyCode.Two or kc == Enum.KeyCode.Right then
			currentSnap.selectedMode = Logic.MODES.Hardcore
			updateMenuVisuals()
			selectModeEv:FireServer(Logic.MODES.Hardcore)
		elseif kc == Enum.KeyCode.Return or kc == Enum.KeyCode.KeypadEnter then
			if menuRefs.playBtn and menuRefs.playBtn.Active then
				menuRefs.playBtn.Active = false
				menuRefs.playBtn.Text = "STARTING..."
				pressPlayEv:FireServer()
			end
		end
	end)

	updateMenuVisuals()
end

---------------------------------------------------------------- Gameplay HUD (Survival Death Counter / Hardcore Status)
local hudGui = nil
local hudPillLabel = nil
local spectateBanner = nil
local spectatingUserId = nil
local spectateConn = nil

local function ensureHud()
	if hudGui and hudGui.Parent then return end
	local gui = Instance.new("ScreenGui")
	gui.Name = "RacModeHudGui"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 40
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = playerGui
	hudGui = gui

	local pill = Instance.new("Frame")
	pill.Name = "ModePill"
	pill.Position = UDim2.new(0, 14, 0, 56)
	pill.Size = UDim2.new(0, 250, 0, 32)
	pill.BackgroundColor3 = Color3.fromRGB(14, 14, 18)
	pill.BackgroundTransparency = 0.25
	pill.BorderSizePixel = 0
	pill.Visible = false
	pill.Parent = gui
	addCorner(pill, 8)
	addStroke(pill, Color3.fromRGB(90, 80, 66), 1.2, 0.35)

	local lbl = Instance.new("TextLabel")
	lbl.Name = "PillText"
	lbl.BackgroundTransparency = 1
	lbl.Position = UDim2.new(0, 10, 0, 0)
	lbl.Size = UDim2.new(1, -20, 1, 0)
	lbl.Font = Enum.Font.GothamBold
	lbl.TextColor3 = COLORS.Text
	lbl.TextSize = 14
	lbl.TextXAlignment = Enum.TextXAlignment.Left
	lbl.Text = ""
	lbl.Parent = pill
	hudPillLabel = lbl

	local spec = Instance.new("Frame")
	spec.Name = "SpectateBanner"
	spec.AnchorPoint = Vector2.new(0.5, 0)
	spec.Position = UDim2.new(0.5, 0, 0, 64)
	spec.Size = UDim2.new(0, 420, 0, 58)
	spec.BackgroundColor3 = Color3.fromRGB(32, 12, 14)
	spec.BackgroundTransparency = 0.12
	spec.BorderSizePixel = 0
	spec.Visible = false
	spec.Parent = gui
	addCorner(spec, 10)
	addStroke(spec, COLORS.Hardcore, 2, 0.15)

	local sTitle = Instance.new("TextLabel")
	sTitle.Name = "SpecTitle"
	sTitle.BackgroundTransparency = 1
	sTitle.Position = UDim2.new(0, 12, 0, 6)
	sTitle.Size = UDim2.new(1, -24, 0, 26)
	sTitle.Font = Enum.Font.GothamBlack
	sTitle.TextColor3 = COLORS.Hardcore
	sTitle.TextSize = 16
	sTitle.Text = "YOU DIED  •  SPECTATING PARTNER"
	sTitle.Parent = spec

	local sSub = Instance.new("TextLabel")
	sSub.Name = "SpecSub"
	sSub.BackgroundTransparency = 1
	sSub.Position = UDim2.new(0, 12, 0, 32)
	sSub.Size = UDim2.new(1, -24, 0, 20)
	sSub.Font = Enum.Font.Gotham
	sSub.TextColor3 = COLORS.Muted
	sSub.TextSize = 13
	sSub.Text = "Hardcore Duos — Game over if both players die"
	sSub.Parent = spec

	spectateBanner = spec
end

local function updateHud()
	ensureHud()
	local pill = hudGui and hudGui:FindFirstChild("ModePill")
	if not pill or not hudPillLabel then return end

	local started = (currentSnap.gameStarted == true) or (ReplicatedStorage:GetAttribute("RacGameStarted") == true)
	local ending = (workspace:GetAttribute("RacEndingActive") == true)
	pill.Visible = started and (not ending)
	if not pill.Visible then return end

	local mode = currentSnap.selectedMode or ReplicatedStorage:GetAttribute("RacMode") or Logic.DEFAULT_MODE
	-- GM-10: duo comes from the round's RacDuo snapshot, not from the current player count
	local isDuo = (currentSnap.isDuo == true) or (ReplicatedStorage:GetAttribute("RacDuo") == true)
	local myDeaths = player:GetAttribute("RacDeaths") or 0
	local partnerDeaths = nil
	local aliveCount = 0
	local totalPlayers = 0

	for _, p in ipairs(currentSnap.players or {}) do
		totalPlayers += 1
		if not p.eliminated then aliveCount += 1 end
		if p.userId == player.UserId then
			myDeaths = p.deaths or myDeaths
		else
			partnerDeaths = p.deaths or 0
		end
	end
	if totalPlayers == 0 then
		totalPlayers = #Players:GetPlayers()
		aliveCount = totalPlayers
	end

	if mode == Logic.MODES.Survival then
		if isDuo and partnerDeaths ~= nil then
			hudPillLabel.Text = string.format("SURVIVAL  •  YOU: %d  |  PARTNER: %d", myDeaths, partnerDeaths)
			pill.Size = UDim2.new(0, 290, 0, 32)
		else
			hudPillLabel.Text = string.format("SURVIVAL  •  DEATHS: %d", myDeaths)
			pill.Size = UDim2.new(0, 220, 0, 32)
		end
		hudPillLabel.TextColor3 = COLORS.Survival
	else
		if isDuo then
			hudPillLabel.Text = string.format("HARDCORE DUOS  •  ALIVE: %d/%d", aliveCount, math.max(2, totalPlayers))
			pill.Size = UDim2.new(0, 250, 0, 32)
		else
			hudPillLabel.Text = "HARDCORE  •  1 LIFE"
			pill.Size = UDim2.new(0, 195, 0, 32)
		end
		hudPillLabel.TextColor3 = COLORS.Hardcore
	end
end

-- ---------------------------------------------------------------- Wait for death quote screens
-- Lets the scream + death quote finish before the Hardcore overlay / spectate appears.
-- Jay deaths show ScreenGui "JayGameOver"; Dan deaths show ScreenGui "DanGameOver" (worker 4), and the victim's
-- player attribute RacDeathQuoteActive is true from the kill until that quote closes.
local function jayGameOverUp()
	return playerGui:FindFirstChild("JayGameOver") ~= nil
end

local function danGameOverUp()
	return playerGui:FindFirstChild("DanGameOver") ~= nil
end

local function deathQuoteActive()
	return player:GetAttribute("RacDeathQuoteActive") == true
end

-- Never let game over / spectate cover the Jay death screen (8.5 s cap).
local function waitWhileJayGameOver(cap)
	local deadline = os.clock() + (cap or 8.5)
	while jayGameOverUp() and os.clock() < deadline do
		task.wait(0.15)
	end
end

-- Wait until DanGameOver is gone (13 s cap: the screen closes ~7.1 s after the kill).
local function waitWhileDanGameOver()
	local deadline = os.clock() + 13
	while danGameOverUp() and os.clock() < deadline do
		task.wait(0.15)
	end
end

-- Wait until RacDeathQuoteActive becomes false or nil (13 s cap; server fallback clears it at 12 s).
local function waitWhileDeathQuoteActive()
	local deadline = os.clock() + 13
	while deathQuoteActive() and os.clock() < deadline do
		task.wait(0.15)
	end
end

-- The dead player's own death:
--   * Jay: wait up to 3 s for JayGameOver, then until it goes (8.5 s cap).
--   * Dan: same, for DanGameOver (until gone, 13 s cap).
--   * RacDeathQuoteActive true: wait until it is false/nil (13 s cap).
--   * other deaths (Kyle, cigar, intern) with no screen: wait at least 6 s after death.
local function waitForOwnDeathScreen()
	local t0 = os.clock()
	while os.clock() - t0 < 3 do
		if jayGameOverUp() or danGameOverUp() or deathQuoteActive() then break end
		task.wait(0.1)
	end
	if jayGameOverUp() then
		waitWhileJayGameOver(8.5)
	elseif danGameOverUp() or deathQuoteActive() then
		waitWhileDanGameOver()
	else
		local remain = 6 - (os.clock() - t0)
		if remain > 0 then task.wait(remain) end
	end
	waitWhileJayGameOver(8.5)
	waitWhileDanGameOver()
	waitWhileDeathQuoteActive()
end

-- GM-2: the surviving partner waits about 7 s after the second death.
local function waitForPartnerDeathScreen()
	task.wait(7)
	waitWhileJayGameOver(8.5)
end

---------------------------------------------------------------- Hardcore Spectating
local spectateMissingSince = nil
local spectateFellBack = false

local function endingActive()
	return workspace:GetAttribute("RacEndingActive") == true
end

-- GM-4: always restore CameraType Custom, even when this player has no humanoid (Hardcore corpse removed).
local function restoreOwnCamera()
	local cam = workspace.CurrentCamera
	if not cam then return end
	if endingActive() then return end -- the ending owns the camera
	cam.CameraType = Enum.CameraType.Custom
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if hum then
		cam.CameraSubject = hum
	end
end

local function stopSpectating()
	spectatingUserId = nil
	spectateMissingSince = nil
	spectateFellBack = false
	if spectateConn then
		spectateConn:Disconnect()
		spectateConn = nil
	end
	if spectateBanner then
		spectateBanner.Visible = false
	end
	restoreOwnCamera()
end

-- GM-4: when a new character appears and we're not spectating, point the camera back at it.
player.CharacterAdded:Connect(function(char)
	if spectatingUserId then return end
	local hum = char:WaitForChild("Humanoid", 10)
	local cam = workspace.CurrentCamera
	if hum and cam and not spectatingUserId and not endingActive() and cam.CameraType ~= Enum.CameraType.Scriptable then
		cam.CameraSubject = hum
	end
end)

local function startSpectating(targetUserId, targetName)
	if endingActive() then return end
	ensureHud()
	spectatingUserId = targetUserId
	spectateMissingSince = nil
	spectateFellBack = false
	if spectateBanner then
		local t = spectateBanner:FindFirstChild("SpecTitle")
		if t then
			t.Text = "YOU DIED  •  SPECTATING " .. string.upper(targetName or "PARTNER")
		end
		spectateBanner.Visible = true
	end
	-- GM-3: set Custom once on entering spectate (unless a scripted camera / the ending is running)
	do
		local cam = workspace.CurrentCamera
		if cam and not endingActive() and cam.CameraType ~= Enum.CameraType.Scriptable then
			cam.CameraType = Enum.CameraType.Custom
		end
	end
	if spectateConn then spectateConn:Disconnect() end
	spectateConn = RunService.RenderStepped:Connect(function()
		if not spectatingUserId then return end
		local cam = workspace.CurrentCamera
		if not cam then return end
		-- GM-3: never fight a Scriptable scare / ending camera; just wait until it hands back
		if endingActive() or cam.CameraType == Enum.CameraType.Scriptable then return end

		local target = Players:GetPlayerByUserId(spectatingUserId)
		local char = target and target.Character
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		if hum and hum.Health > 0 then
			spectateMissingSince = nil
			spectateFellBack = false
			if cam.CameraType ~= Enum.CameraType.Custom then
				cam.CameraType = Enum.CameraType.Custom
			end
			if cam.CameraSubject ~= hum then
				cam.CameraSubject = hum
			end
			return
		end
		-- GM-4: target missing for about 1 s -> fall back to this player's own camera
		spectateMissingSince = spectateMissingSince or os.clock()
		if not spectateFellBack and os.clock() - spectateMissingSince >= 1 then
			spectateFellBack = true
			local ownChar = player.Character
			local ownHum = ownChar and ownChar:FindFirstChildOfClass("Humanoid")
			cam.CameraType = Enum.CameraType.Custom
			if ownHum then cam.CameraSubject = ownHum end
			logDuo("spectate_fallback|local=%s|target_missing", player.Name)
		end
	end)
	logDuo("spectate_cam|local=%s|target=%s", player.Name, tostring(targetName or targetUserId))
end

---------------------------------------------------------------- Hardcore GAME OVER UI
local gameOverGui = nil
local gameOverKeyConn = nil

local function closeGameOver()
	if gameOverKeyConn then
		gameOverKeyConn:Disconnect()
		gameOverKeyConn = nil
	end
	if gameOverGui then
		gameOverGui:Destroy()
		gameOverGui = nil
	end
end

local function showHardcoreGameOver(isDuo)
	stopSpectating()
	if gameOverGui then return end

	local gui = Instance.new("ScreenGui")
	gui.Name = "RacHardcoreGameOverGui"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 190 -- GM-2: below JayGameOver (200), so it can never cover the death quote
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = playerGui
	gameOverGui = gui

	local bg = Instance.new("Frame")
	bg.Name = "Backdrop"
	bg.Size = UDim2.fromScale(1, 1)
	bg.BackgroundColor3 = Color3.fromRGB(6, 4, 6)
	bg.BackgroundTransparency = 1
	bg.BorderSizePixel = 0
	bg.Parent = gui

	local card = Instance.new("Frame")
	card.Name = "Card"
	card.AnchorPoint = Vector2.new(0.5, 0.5)
	card.Position = UDim2.fromScale(0.5, 0.5)
	card.Size = UDim2.new(0.86, 0, 0, 280)
	card.BackgroundColor3 = Color3.fromRGB(18, 10, 12)
	card.BackgroundTransparency = 0.08
	card.BorderSizePixel = 0
	card.Parent = bg
	addCorner(card, 14)
	addStroke(card, COLORS.Hardcore, 2.5, 0.1)

	local cap = Instance.new("UISizeConstraint")
	cap.MaxSize = Vector2.new(540, 300)
	cap.Parent = card

	local title = Instance.new("TextLabel")
	title.Name = "Title"
	title.BackgroundTransparency = 1
	title.Position = UDim2.new(0, 20, 0, 28)
	title.Size = UDim2.new(1, -40, 0, 64)
	title.Font = Enum.Font.GothamBlack
	title.Text = "GAME OVER"
	title.TextColor3 = COLORS.Hardcore
	title.TextScaled = true
	title.Parent = card

	local sub = Instance.new("TextLabel")
	sub.Name = "Subtitle"
	sub.BackgroundTransparency = 1
	sub.Position = UDim2.new(0, 24, 0, 102)
	sub.Size = UDim2.new(1, -48, 0, 48)
	sub.Font = Enum.Font.GothamMedium
	sub.Text = isDuo
		and "HARDCORE DUOS — Both players died.\nYour run has ended."
		or "HARDCORE MODE — You died on your only life.\nYour run has ended."
	sub.TextColor3 = COLORS.Text
	sub.TextSize = 17
	sub.TextWrapped = true
	sub.Parent = card

	local restartBtn = Instance.new("TextButton")
	restartBtn.Name = "RestartButton"
	restartBtn.AnchorPoint = Vector2.new(0.5, 1)
	restartBtn.Position = UDim2.new(0.5, 0, 1, -28)
	restartBtn.Size = UDim2.new(0.68, 0, 0, 56)
	restartBtn.BackgroundColor3 = COLORS.Hardcore
	restartBtn.Font = Enum.Font.GothamBlack
	restartBtn.Text = "RESTART"
	restartBtn.TextColor3 = COLORS.Text
	restartBtn.TextSize = 22
	restartBtn.Parent = card
	addCorner(restartBtn, 10)
	addStroke(restartBtn, Color3.fromRGB(255, 200, 200), 1.5, 0.35)

	local function triggerRestart()
		if not restartBtn.Active then return end
		restartBtn.Active = false
		restartBtn.Text = RunService:IsStudio() and "ENDING SESSION..." or "RESTARTING..."
		restartEv:FireServer()
	end

	-- GM-1: only the host gets RESTART; the partner sees "Waiting for host…"
	local function refreshRestartRole()
		if not restartBtn.Parent then return end
		if isLocalHost() then
			if restartBtn.Text == "WAITING FOR HOST…" then
				restartBtn.Text = "RESTART"
				restartBtn.Active = true
			end
			restartBtn.AutoButtonColor = true
		else
			restartBtn.Active = false
			restartBtn.AutoButtonColor = false
			restartBtn.Text = "WAITING FOR HOST…"
		end
	end
	refreshRestartRole()

	restartBtn.Activated:Connect(function()
		if not isLocalHost() then return end
		triggerRestart()
	end)
	gameOverKeyConn = UserInputService.InputBegan:Connect(function(input, gp)
		if gp or not isLocalHost() then return end
		if input.KeyCode == Enum.KeyCode.Return or input.KeyCode == Enum.KeyCode.KeypadEnter then
			triggerRestart()
		end
	end)
	local hostConn = ReplicatedStorage:GetAttributeChangedSignal("RacHostUserId"):Connect(refreshRestartRole)
	gui.Destroying:Connect(function() hostConn:Disconnect() end)

	TweenService:Create(bg, TweenInfo.new(0.6, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		BackgroundTransparency = 0.14,
	}):Play()
	logMode("gameover_ui_shown|player=%s|isDuo=%s", player.Name, tostring(isDuo))
end

---------------------------------------------------------------- loading1: LOADING screen before the start menu
-- Full-screen LOADING until ReplicatedStorage.RacLoadReady == true (server: RacFloor1Ready + server_ready,
-- or its 20 s fallback). Client fallback at 25 s so this screen can never hang. ScreenGui only: no lights.
local LOAD_CLIENT_FALLBACK = 25
local loadingGui = nil
local loadingDone = false
local loadClock = os.clock()

local function serverLoadReady()
	return ReplicatedStorage:GetAttribute("RacLoadReady") == true
end

local function gameAlreadyStarted()
	return ReplicatedStorage:GetAttribute("RacGameStarted") == true
		or ReplicatedStorage:GetAttribute("RacStartPressed") == true
end

local function showLoading()
	-- loading2: RacFirstLoading (ReplicatedFirst) may already have built this gui on the first frame: adopt it.
	local existing = playerGui:FindFirstChild("RacModeLoadingGui")
	if existing and existing:IsA("ScreenGui") then
		existing:SetAttribute("RacLoadingClaimed", true)
		local t0 = existing:GetAttribute("RacLoadingShownAt")
		if type(t0) == "number" then loadClock = t0 end
		loadingGui = existing
		return
	end
	local gui = Instance.new("ScreenGui")
	gui.Name = "RacModeLoadingGui"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 1700 -- above the menu (1600) and RacIntroUI (1500)
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui:SetAttribute("RacLoadingShownAt", os.clock())
	gui:SetAttribute("RacLoadingClaimed", true)
	local bg = Instance.new("Frame")
	bg.Name = "Backdrop"
	bg.Size = UDim2.fromScale(1, 1)
	bg.BackgroundColor3 = COLORS.Bg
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
	label.TextColor3 = COLORS.Text
	label.TextScaled = true
	label.Parent = bg
	local barBg = Instance.new("Frame")
	barBg.Name = "BarBg"
	barBg.AnchorPoint = Vector2.new(0.5, 0.5)
	barBg.Position = UDim2.fromScale(0.5, 0.55)
	barBg.Size = UDim2.new(0, 260, 0, 6)
	barBg.BackgroundColor3 = COLORS.ButtonDark
	barBg.BorderSizePixel = 0
	barBg.Parent = bg
	addCorner(barBg, 3)
	local bar = Instance.new("Frame")
	bar.Name = "BarFill"
	bar.Size = UDim2.new(0.3, 0, 1, 0)
	bar.BackgroundColor3 = COLORS.Survival
	bar.BorderSizePixel = 0
	bar.Parent = barBg
	addCorner(bar, 3)
	gui.Parent = playerGui
	loadingGui = gui
	logMode("loading_shown src=client")
	task.spawn(function()
		local n = 0
		while loadingGui == gui and gui.Parent do
			n = (n + 1) % 4
			label.Text = "LOADING" .. string.rep(".", n)
			task.wait(0.4)
		end
	end)
	local slide = TweenService:Create(bar, TweenInfo.new(1.1, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true), {
		Position = UDim2.new(0.7, 0, 0, 0),
	})
	slide:Play()
end

local function finishLoading(reason)
	if loadingDone then return end
	loadingDone = true
	loadReady = true
	if loadingGui then
		local g = loadingGui
		loadingGui = nil
		g:Destroy()
	end
	logMode("loading_done secs=%.1f reason=%s", os.clock() - loadClock, reason)
	if not gameAlreadyStarted() then
		tryShowMenu()
	end
end

---------------------------------------------------------------- Menu trigger watcher
tryShowMenu = function()
	if menuShownOnce or menuVisible then return end
	if not loadReady then return end -- loading1: LOADING screen stays until the server is ready
	local isIntroPresent = ReplicatedStorage:FindFirstChild("JayModules") ~= nil
		and ReplicatedStorage.JayModules:FindFirstChild("RacIntro") ~= nil
	local biosDone = (ReplicatedStorage:GetAttribute("RacIntroBiosDone") == true)
	-- Start button fix: with the rb53 hook the intro hides its START button and ignores clicks, and the
	-- bios flyover runs ~95 s, so waiting for RacIntroBiosDone left nothing to press. Show the menu now;
	-- it sits above RacIntroUI. The intro server still holds the start until the bios are done or time out.
	if isIntroPresent then biosDone = true end
	-- GM-11: a partner who joined after the shared bios signal waits for their OWN bios to finish.
	-- RacIntro destroys its "BioLayer" (PlayerGui.RacIntroUI) right after this client's bios pass ends.
	if biosDone and joinedAfterSharedBios and not ownBiosDone then
		local ui = playerGui:FindFirstChild("RacIntroUI")
		if ui and ui:FindFirstChild("BioLayer", true) == nil then
			ownBiosDone = true
		end
	end
	local fallbackFired = (os.clock() - joinClock) >= Logic.BIOS_FALLBACK_SECONDS
	if biosDone and Logic.needsOwnBios(joinedAfterSharedBios, ownBiosDone, fallbackFired) then
		return
	end
	local checkState = {
		startPressed = currentSnap.startPressed or (ReplicatedStorage:GetAttribute("RacStartPressed") == true),
		gameStarted = currentSnap.gameStarted or (ReplicatedStorage:GetAttribute("RacGameStarted") == true),
	}
	local decision = Logic.shouldShowMenu(checkState, isIntroPresent, biosDone, os.clock() - joinClock)
	if not decision.show then return end

	menuShownOnce = true
	if decision.warnMissingBios then
		logMode("WARN|bios_signal_missing|reason=%s|elapsed=%.1f", decision.reason, os.clock() - joinClock)
	end
	buildMenu()
	logMode("menu_shown|reason=%s|isHost=%s|mode=%s|players=%d",
		decision.reason, tostring(isLocalHost()), tostring(currentSnap.selectedMode), currentSnap.playerCount or #Players:GetPlayers())
end

local function armMenuWatcher()
	menuShownOnce = false
	joinClock = os.clock()
	task.spawn(function()
		while not menuShownOnce do
			if ReplicatedStorage:GetAttribute("RacGameStarted") == true
				or ReplicatedStorage:GetAttribute("RacStartPressed") == true
			then
				return
			end
			tryShowMenu()
			if menuShownOnce then return end
			task.wait(0.4)
		end
	end)
end

---------------------------------------------------------------- Event wiring
stateSyncEv.OnClientEvent:Connect(function(snap)
	if type(snap) ~= "table" then return end
	currentSnap = snap
	if snap.startPressed or snap.gameStarted then
		if menuVisible then closeMenu(true) end
	elseif menuVisible then
		updateMenuVisuals()
	end
	updateHud()
end)

notifyEv.OnClientEvent:Connect(function(payload)
	if type(payload) ~= "table" then return end
	if payload.kind == "Spectate" then
		task.spawn(function()
			waitForOwnDeathScreen()
			if not currentSnap.gameOver and (ReplicatedStorage:GetAttribute("RacHardcoreGameOver") ~= true) then
				startSpectating(payload.targetUserId, payload.targetName)
			end
		end)
	elseif payload.kind == "GameOver" then
		currentSnap.gameOver = true
		local iDied = payload.lastDeadUserId == player.UserId -- partner left: survivor uses the 7 s wait
		task.spawn(function()
			if iDied then
				waitForOwnDeathScreen()
			else
				waitForPartnerDeathScreen()
			end
			if ReplicatedStorage:GetAttribute("RacHardcoreGameOver") == true then
				showHardcoreGameOver(payload.isDuo == true)
			end
		end)
	elseif payload.kind == "Restarting" then
		if gameOverGui then
			local card = gameOverGui:FindFirstChild("Backdrop") and gameOverGui.Backdrop:FindFirstChild("Card")
			local btn = card and card:FindFirstChild("RestartButton")
			if btn and isLocalHost() then
				btn.Active = false
				btn.Text = payload.isStudio and "ENDING SESSION..." or "RESTARTING..."
			end
		end
	elseif payload.kind == "RestartFailed" then
		if gameOverGui then
			local card = gameOverGui:FindFirstChild("Backdrop") and gameOverGui.Backdrop:FindFirstChild("Card")
			local btn = card and card:FindFirstChild("RestartButton")
			if btn and isLocalHost() then
				btn.Active = true
				btn.Text = "RESTART FAILED, PLEASE REJOIN"
			end
		end
	elseif payload.kind == "RoundReset" then
		stopSpectating()
		closeGameOver()
		closeMenu(false)
		if payload.snapshot then currentSnap = payload.snapshot end
		updateHud()
		armMenuWatcher()
	end
end)

ReplicatedStorage:GetAttributeChangedSignal("RacIntroBiosDone"):Connect(tryShowMenu)
ReplicatedStorage:GetAttributeChangedSignal("RacStartPressed"):Connect(function()
	if ReplicatedStorage:GetAttribute("RacStartPressed") == true then
		currentSnap.startPressed = true
		if menuVisible then closeMenu(true) end
	end
end)
ReplicatedStorage:GetAttributeChangedSignal("RacGameStarted"):Connect(function()
	if ReplicatedStorage:GetAttribute("RacGameStarted") == true then
		currentSnap.gameStarted = true
		if menuVisible then closeMenu(true) end
	end
	updateHud()
end)
workspace:GetAttributeChangedSignal("RacEndingActive"):Connect(function()
	if endingActive() then stopSpectating() end
	updateHud()
end)
player:GetAttributeChangedSignal("RacDeaths"):Connect(updateHud)
Players.PlayerAdded:Connect(function()
	if menuVisible then updateMenuVisuals() end
	updateHud()
end)
Players.PlayerRemoving:Connect(function()
	if menuVisible then updateMenuVisuals() end
	updateHud()
end)

-- Boot: skip menu if already started, otherwise wait for RacIntroBiosDone (with 160s fallback)
updateHud()
if not gameAlreadyStarted() then
	if serverLoadReady() then
		local existing = playerGui:FindFirstChild("RacModeLoadingGui")
		if existing then
			loadingGui = existing
			existing:SetAttribute("RacLoadingClaimed", true)
			local t0 = existing:GetAttribute("RacLoadingShownAt")
			if type(t0) == "number" then loadClock = t0 end
		end
		finishLoading("already_ready") -- duo partner joining after load: straight to the menu
	else
		showLoading()
		task.spawn(function()
			while not loadingDone do
				if serverLoadReady() then
					finishLoading("server_ready")
				elseif gameAlreadyStarted() then
					finishLoading("game_started")
				elseif os.clock() - loadClock >= LOAD_CLIENT_FALLBACK then
					finishLoading("client_fallback")
				end
				if loadingDone then break end
				task.wait(0.1)
			end
		end)
	end
	armMenuWatcher()
else
	-- loading2: joined after PLAY / the boom: never leave a first-frame LOADING gui up
	local existing = playerGui:FindFirstChild("RacModeLoadingGui")
	if existing then existing:Destroy() end
end
