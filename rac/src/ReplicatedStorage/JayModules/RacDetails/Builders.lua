-- RacDetails/Builders: procedural props for floor 1 of the RAC.
-- Local space for every builder: origin = floor point on the wall (or the prop centre for free props),
-- X = along the wall, Y = up, and distance OUT from the wall is "d" (local -Z).
-- No asset IDs are used anywhere; everything is Parts + SurfaceGui text.
-- Never put the word "door" in a part name: Doors.server.lua turns those into interactive doors.

local B = {}

local GREEN = "#005239" -- Mason Green
local GOLD = "#FFC733" -- Mason Gold
local DARKGREEN = "#0B3A2C"
local Mat = Enum.Material
local okRubber, RUBBER = pcall(function()
	return Enum.Material.Rubber
end)
if not okRubber then
	RUBBER = Enum.Material.Fabric
end
local CYL = Enum.PartType.Cylinder
local BALL = Enum.PartType.Ball
local CYL_Z = CFrame.Angles(0, math.rad(90), 0) -- cylinder axis along local Z
local CYL_Y = CFrame.Angles(0, 0, math.rad(90)) -- cylinder axis vertical

local function col(c)
	if typeof(c) == "Color3" then
		return c
	end
	return Color3.fromHex(c)
end

-- P(model, name, sizeX, sizeY, sizeZ, x, y, d, color, material, opts)
-- opts: solid (collides), t (transparency), shape, rot (extra CFrame), refl, noShadow
local function P(m, name, sx, sy, sz, x, y, d, color, mat, o)
	o = o or {}
	local p = Instance.new("Part")
	if o.shape then
		p.Shape = o.shape
	end
	p.Name = name
	p.Size = Vector3.new(sx, sy, sz)
	p.CFrame = CFrame.new(x, y, -d) * (o.rot or CFrame.identity)
	p.Color = col(color or "#808080")
	p.Material = mat or Mat.SmoothPlastic
	p.Anchored = true
	p.CanCollide = o.solid == true
	p.CanQuery = o.solid == true
	p.CanTouch = false
	p.Transparency = o.t or 0
	p.Reflectance = o.refl or 0
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.CastShadow = not o.noShadow
	p.Parent = m
	if o.glowKeep then
		p:SetAttribute("RacGlowKeep", true)
	end
	return p
end

-- T(part, text, opts): text on the part's Front face (which faces out from the wall).
-- opts: color, bg, font, glow (ignores darkness), brightness, rich, xa, ya, face, rotation, tt
local function T(p, text, o)
	o = o or {}
	local g = Instance.new("SurfaceGui")
	g.Name = "Text"
	g.Face = o.face or Enum.NormalId.Front
	g.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	g.PixelsPerStud = o.pps or 50
	g.LightInfluence = o.glow and 0 or 1
	g.Brightness = o.brightness or 1
	g.ClipsDescendants = true
	local l = Instance.new("TextLabel")
	l.Name = "Label"
	l.Size = UDim2.fromScale(1, 1)
	l.BackgroundTransparency = o.bg and 0 or 1
	if o.bg then
		l.BackgroundColor3 = col(o.bg)
	end
	l.BorderSizePixel = 0
	l.Text = text
	l.RichText = o.rich == true
	l.TextColor3 = col(o.color or "#111111")
	l.TextTransparency = o.tt or 0
	l.TextScaled = o.scaled ~= false -- rb7: scaled = false + textSize for fixed-size wall lettering
	if o.textSize then
		l.TextSize = o.textSize
	end
	l.TextWrapped = true
	l.Font = o.font or Enum.Font.GothamBold
	l.TextXAlignment = o.xa or Enum.TextXAlignment.Center
	l.TextYAlignment = o.ya or Enum.TextYAlignment.Center
	l.Rotation = o.rotation or 0
	local pad = Instance.new("UIPadding")
	local px = UDim.new(o.pad or 0.06, 0)
	pad.PaddingLeft, pad.PaddingRight, pad.PaddingTop, pad.PaddingBottom = px, px, px, px
	pad.Parent = l
	l.Parent = g
	g.Parent = p
	if o.glow then
		g:SetAttribute("RacGlowKeep", true)
	end
	return g
end

B._P, B._T, B.GREEN, B.GOLD = P, T, GREEN, GOLD

----------------------------------------------------------------------------
-- Flat wall items
----------------------------------------------------------------------------
function B.Sign(m, e)
	local w, h, y = e.w or 4, e.h or 2, e.y or 6
	if e.trim ~= false then
		P(m, "SignTrim", w + 0.2, h + 0.2, 0.08, 0, y, 0.04, e.trim or GOLD)
	end
	local face = P(m, "SignFace", w, h, 0.1, 0, y, 0.13, e.bg or GREEN)
	T(face, e.text or "", { color = e.fg or "#FFFFFF", font = e.font, rich = e.rich, xa = e.xa })
end

function B.Banner(m, e)
	local w, h, y = e.w or 6, e.h or 9, e.y or 13
	P(m, "BannerRod", w + 0.6, 0.2, 0.2, 0, y + h / 2 + 0.1, 0.2, "#B0B0B0", Mat.Metal)
	local cloth = P(m, "BannerCloth", w, h, 0.06, 0, y, 0.15, e.bg or GREEN, Mat.Fabric)
	P(m, "BannerTrimTop", w, 0.25, 0.07, 0, y + h / 2 - 0.4, 0.17, GOLD, Mat.Fabric)
	P(m, "BannerTrimBottom", w, 0.25, 0.07, 0, y - h / 2 + 0.4, 0.17, GOLD, Mat.Fabric)
	T(cloth, "<b>" .. (e.title or "") .. "</b>\n" .. (e.sub or ""), { color = e.fg or GOLD, rich = true, pad = 0.12 })
end

function B.AED(m, e)
	local y = e.y or 4.5
	P(m, "AEDCabinet", 1.6, 2.1, 0.5, 0, y, 0.25, "#F4F4F4", Mat.SmoothPlastic)
	P(m, "AEDUnit", 0.9, 0.9, 0.3, 0, y - 0.25, 0.3, "#FFD000")
	P(m, "AEDWindow", 1.3, 1.2, 0.02, 0, y - 0.25, 0.51, "#DDEEEE", Mat.Glass, { t = 0.45 })
	local lab = P(m, "AEDLabel", 1.4, 0.45, 0.02, 0, y + 0.75, 0.51, "#00A651")
	T(lab, "AED", { color = "#FFFFFF" })
end

function B.Clock(m, e)
	local y, r = e.y or 8, e.r or 2
	P(m, "ClockRim", 0.25, r + 0.25, r + 0.25, 0, y, 0.12, GREEN, nil, { shape = CYL, rot = CYL_Z })
	P(m, "ClockFace", 0.06, r, r, 0, y, 0.28, "#F2F0E6", nil, { shape = CYL, rot = CYL_Z })
	-- Stopped at 3:00, second hand frozen.
	P(m, "HourHand", r * 0.3, 0.1, 0.04, r * 0.15, y, 0.33, "#111111")
	P(m, "MinuteHand", 0.07, r * 0.42, 0.04, 0, y + r * 0.21, 0.35, "#111111")
	P(m, "SecondHand", 0.03, r * 0.45, 0.03, 0, y, 0.37, "#B00000", nil, { rot = CFrame.Angles(0, 0, math.rad(-150)) * CFrame.new(0, r * 0.2, 0) })
	P(m, "ClockHub", 0.1, 0.15, 0.15, 0, y, 0.38, "#111111", nil, { shape = CYL, rot = CYL_Z })
end

function B.Bulletin(m, e)
	local w, h, y = e.w or 6, e.h or 4, e.y or 5
	P(m, "BoardFrame", w + 0.3, h + 0.3, 0.12, 0, y, 0.06, "#6B4A2B", Mat.Wood)
	P(m, "Cork", w, h, 0.06, 0, y, 0.15, "#B5875A", Mat.Fabric)
	for i, f in ipairs(e.flyers or {}) do
		local rot = CFrame.Angles(0, 0, math.rad(f.r or 0))
		local fx, fy, fw, fh = f.x or 0, y + (f.y or 0), f.w or 1.2, f.h or 1.5
		if f.photo then
			local sheet = P(m, "Poster" .. i, fw, fh, 0.02, fx, fy, 0.19, f.bg or "#F7F7F2", nil, { rot = rot })
			local head = P(m, "PosterHeader" .. i, fw * 0.9, fh * 0.2, 0.01, 0, 0, 0, f.bg or "#F7F7F2")
			head.CFrame = sheet.CFrame * CFrame.new(0, fh * 0.37, -0.02)
			T(head, f.title or "MISSING", { color = "#000000", font = Enum.Font.Arial })
			local photo = P(m, "PosterPhoto" .. i, fw * 0.55, fh * 0.38, 0.01, 0, 0, 0, "#2A2A2A")
			photo.CFrame = sheet.CFrame * CFrame.new(0, fh * 0.06, -0.02)
			T(photo, "?", { color = "#777777", font = Enum.Font.Arial })
			local cap = P(m, "PosterCaption" .. i, fw * 0.92, fh * 0.3, 0.01, 0, 0, 0, f.bg or "#F7F7F2")
			cap.CFrame = sheet.CFrame * CFrame.new(0, -fh * 0.3, -0.02)
			T(cap, f.text or "", { color = "#111111", font = Enum.Font.Arial })
		else
			local sheet = P(m, "Flyer" .. i, fw, fh, 0.02, fx, fy, 0.19, f.bg or "#FFFFFF", nil, { rot = rot })
			T(sheet, f.text or "", { color = f.fg or "#111111", font = f.font })
		end
		P(m, "Pin" .. i, 0.12, 0.12, 0.12, fx, fy + fh / 2 - 0.12, 0.23, "#C0392B", nil, { shape = BALL })
	end
end

function B.Whiteboard(m, e)
	local w, h, y = e.w or 7, e.h or 4, e.y or 5
	P(m, "WBFrame", w + 0.2, h + 0.2, 0.1, 0, y, 0.05, "#C0C4C8", Mat.Metal)
	local board = P(m, "WB", w, h, 0.05, 0, y, 0.12, "#FAFAFA", nil, { refl = 0.05 })
	P(m, "WBTray", w * 0.6, 0.12, 0.3, 0, y - h / 2 - 0.15, 0.25, "#C0C4C8", Mat.Metal)
	P(m, "MarkerRed", 0.5, 0.1, 0.1, -0.8, y - h / 2 - 0.05, 0.25, "#C0392B")
	P(m, "MarkerBlue", 0.5, 0.1, 0.1, -0.1, y - h / 2 - 0.05, 0.25, "#1E3A8A")
	T(board, e.text or "", { rich = true, color = "#1E3A8A", font = Enum.Font.PermanentMarker, xa = Enum.TextXAlignment.Left, ya = Enum.TextYAlignment.Top, pad = 0.04 })
end

function B.Mirror(m, e)
	local w, h, y = e.w or 6, e.h or 3.5, e.y or 5
	P(m, "MirrorFrame", w + 0.2, h + 0.2, 0.08, 0, y, 0.04, "#8A8F94", Mat.Metal)
	local glass = P(m, "MirrorGlass", w, h, 0.04, 0, y, 0.1, "#C9D3D6", Mat.Glass, { refl = 0.35 })
	T(glass, e.text or "", { color = e.ink or "#A9B3B5", font = Enum.Font.IndieFlower, rotation = -3, tt = 0.15, pad = 0.1 })
	P(m, "Smudge", w * 0.3, h * 0.15, 0.01, w * 0.25, y - h * 0.3, 0.13, "#DDE4E6", nil, { t = 0.6, rot = CFrame.Angles(0, 0, math.rad(12)) })
end

function B.Hairdryer(m, e)
	local y = e.y or 4.5
	P(m, "DryerBody", 0.9, 1.2, 0.5, 0, y, 0.25, "#F2F2F2")
	P(m, "DryerNozzle", 0.35, 0.35, 0.5, 0, y - 0.5, 0.55, "#D8D8D8", nil, { rot = CFrame.Angles(math.rad(30), 0, 0) })
	local lab = P(m, "DryerLabel", 0.6, 0.25, 0.01, 0, y + 0.3, 0.51, "#F2F2F2")
	T(lab, "PUSH", { color = "#444444" })
end

function B.WallPad(m, e)
	local w, h = e.w or 16, e.h or 6
	P(m, "Padding", w, h, 0.35, 0, h / 2 + 0.2, 0.18, e.color or DARKGREEN, Mat.Fabric)
	local n = math.floor(w / 4)
	for i = 1, n - 1 do
		P(m, "Seam" .. i, 0.06, h, 0.02, -w / 2 + i * w / n, h / 2 + 0.2, 0.36, "#062519")
	end
end

function B.USFlag(m, e)
	local w, h, y = e.w or 9, e.h or 5, e.y or 12
	local sh = h / 13
	for i = 0, 12 do
		P(m, "Stripe" .. i, w, sh, 0.04, 0, y + h / 2 - sh * (i + 0.5), 0.1, i % 2 == 0 and "#B22234" or "#FFFFFF", Mat.Fabric)
	end
	local canton = P(m, "Canton", w * 0.4, sh * 7, 0.02, -w / 2 + w * 0.2, y + h / 2 - sh * 3.5, 0.13, "#3C3B6E", Mat.Fabric)
	T(canton, "* * * * * *\n * * * * *\n* * * * * *\n * * * * *\n* * * * * *", { color = "#FFFFFF", font = Enum.Font.Code })
end

function B.Scoreboard(m, e)
	local w, h, y = e.w or 10, e.h or 5, e.y or 13
	P(m, "ScoreBracket", 0.3, 0.3, 1.0, 0, y + h / 2 + 0.2, 0.5, "#333333", Mat.Metal)
	P(m, "ScoreBox", w, h, 0.8, 0, y, 1.1, "#0E0E0E")
	local face = P(m, "ScoreFace", w - 0.4, h - 0.4, 0.02, 0, y, 1.52, "#050505")
	T(face, e.text or "<font color='#FFC733'>HOME</font>   00 : 00   <font color='#C0392B'>GUEST</font>\nPERIOD 4      0:00", {
		rich = true, brightness = e.brightness or 0.35, color = "#E0A030", font = Enum.Font.Arcade, -- no glow: dark-audit
	})
end

----------------------------------------------------------------------------
-- Lobby / front desk
----------------------------------------------------------------------------
function B.Counter(m, e)
	local w = e.w or 16
	local gap = e.staffGap or 4 -- open staff space between the wall and the counter
	local dc = gap + 1.5
	P(m, "CounterBody", w, 3.4, 3, 0, 1.7, dc, GREEN, nil, { solid = true })
	P(m, "CounterTop", w + 0.4, 0.2, 3.4, 0, 3.5, dc, "#D9D4C7", Mat.Marble, { solid = true })
	local stripe = P(m, "GoldStripe", w, 0.45, 0.05, 0, 3.0, dc + 1.53, GOLD)
	T(stripe, "MASON RECREATION  -  RAC FRONT DESK", { color = GREEN })
	local cols = math.max(2, math.floor(w / 2))
	for c = 1, cols do
		for r = 1, 2 do
			local cx = -w / 2 + (c - 0.5) * (w / cols)
			local cy = 0.55 + (r - 1) * 1.0
			P(m, "Cubby" .. c .. "_" .. r, w / cols - 0.25, 0.8, 0.06, cx, cy + 0.4, dc + 1.52, "#06261C")
			if (c * 7 + r * 3) % 5 == 0 then
				P(m, "CubbyBag" .. c .. "_" .. r, w / cols - 0.6, 0.5, 0.4, cx, cy + 0.3, dc + 1.6, ({ "#1F3A93", "#8E44AD", "#222222" })[(c % 3) + 1], Mat.Fabric)
			end
		end
	end
	-- Mason ID scanner
	local sx = -w / 2 + 1.6
	P(m, "IDScanner", 0.7, 0.5, 0.45, sx, 3.85, dc + 1.0, "#1A1A1A", nil, { solid = false })
	P(m, "ScannerLED", 0.35, 0.06, 0.02, sx, 3.98, dc + 1.24, "#FF2020", Mat.SmoothPlastic) -- non-emissive (dark-audit)
	local tag = P(m, "ScannerTag", 0.8, 0.3, 0.02, sx, 3.4, dc + 1.56, "#FFFFFF")
	T(tag, "TAP MASON ID", { color = GREEN })
	-- Sign-in clipboard (patron side)
	P(m, "SignInClipboard", 1.2, 0.05, 1.6, 1.0, 3.63, dc + 0.6, "#8B5A2B", Mat.Wood)
	local sheet = P(m, "SignInSheet", 1.05, 0.02, 1.4, 1.0, 3.67, dc + 0.6, "#F5F5F0")
	T(sheet, e.signIn or "SIGN-IN", { face = Enum.NormalId.Top, font = Enum.Font.Code, xa = Enum.TextXAlignment.Left, ya = Enum.TextYAlignment.Top, pad = 0.05 })
	P(m, "Pen", 0.06, 0.06, 0.9, 1.75, 3.66, dc + 0.6, "#1E3A8A", nil, { rot = CFrame.Angles(0, math.rad(25), 0) })
	-- Court reservation clipboard
	P(m, "CourtClipboard", 1.2, 0.05, 1.6, 3.4, 3.63, dc + 0.4, "#8B5A2B", Mat.Wood)
	local court = P(m, "CourtSheet", 1.05, 0.02, 1.4, 3.4, 3.67, dc + 0.4, "#FFFDE7")
	T(court, e.courts or "COURT RESERVATIONS", { face = Enum.NormalId.Top, font = Enum.Font.Code, xa = Enum.TextXAlignment.Left, ya = Enum.TextYAlignment.Top, pad = 0.05 })
	-- Staff monitor and a desk bell
	P(m, "MonitorStand", 0.3, 0.6, 0.3, -2, 3.9, dc - 0.6, "#222222")
	P(m, "Monitor", 2.0, 1.2, 0.12, -2, 4.7, dc - 0.6, "#111111")
	P(m, "DeskBell", 0.4, 0.25, 0.4, -0.6, 3.72, dc + 1.1, "#C9A227", Mat.Metal, { shape = BALL })
	-- Staff chair, pushed back and tipped over
	P(m, "ChairSeat", 1.4, 0.25, 1.4, 4.5, 0.25, gap - 1.6, "#202020", nil, { rot = CFrame.Angles(0, math.rad(30), math.rad(80)) })
end

function B.EquipmentCage(m, e)
	local w, h, d = e.w or 9, e.h or 8, e.d or 3.5
	local mesh = { t = 0.72, solid = true }
	P(m, "CageMeshFront", w, h, 0.1, 0, h / 2, d, "#6E7377", Mat.Metal, mesh)
	P(m, "CageMeshLeft", 0.1, h, d, -w / 2, h / 2, d / 2, "#6E7377", Mat.Metal, mesh)
	P(m, "CageMeshRight", 0.1, h, d, w / 2, h / 2, d / 2, "#6E7377", Mat.Metal, mesh)
	P(m, "CageTop", w, 0.1, d, 0, h, d / 2, "#6E7377", Mat.Metal, { t = 0.72 })
	for i, x in ipairs({ -w / 2, w / 2 }) do
		P(m, "CagePost" .. i, 0.2, h, 0.2, x, h / 2, d, "#3D4144", Mat.Metal)
	end
	-- Ball rack (left half)
	local rx = -w / 4
	for s, sy in ipairs({ 0.6, 2.2 }) do
		P(m, "BallShelf" .. s, w / 2 - 0.6, 0.15, d - 0.8, rx, sy, d / 2, "#555555", Mat.Metal)
		for b = 1, 3 do
			local kind = (s + b) % 3
			local c = kind == 0 and "#C8571B" or (kind == 1 and "#F2F2F2" or "#F4D03F")
			P(m, "Ball" .. s .. "_" .. b, 1.0, 1.0, 1.0, rx - 1.3 + (b - 1) * 1.3, sy + 0.58, d / 2, c, nil, { shape = BALL })
		end
	end
	-- Racquet shelves (right half)
	local qx = w / 4
	for s, sy in ipairs({ 2.0, 4.0 }) do
		P(m, "RacquetShelf" .. s, w / 2 - 0.6, 0.15, d - 0.8, qx, sy, d / 2, "#555555", Mat.Metal)
		for q = 1, 3 do
			local x = qx - 1.2 + (q - 1) * 1.2
			P(m, "RacquetHead" .. s .. "_" .. q, 0.08, 1.1, 0.9, x, sy + 1.2, d / 2, q == 2 and "#C0392B" or "#2C3E50", nil, { shape = CYL, rot = CYL_Z * CFrame.Angles(0, 0, 0) })
			P(m, "RacquetHandle" .. s .. "_" .. q, 0.12, 0.7, 0.12, x, sy + 0.4, d / 2, "#111111")
		end
	end
	local sign = P(m, "CageSign", w - 1, 0.9, 0.08, 0, h + 0.6, d, GREEN)
	T(sign, "EQUIPMENT CHECKOUT  -  MASON ID REQUIRED", { color = GOLD })
	local closed = P(m, "ClosedTag", 1.6, 0.8, 0.03, 1.2, h * 0.55, d + 0.08, "#FFFFFF", nil, { rot = CFrame.Angles(0, 0, math.rad(-6)) })
	T(closed, "CLOSED", { color = "#B00000" })
end

function B.TrophyCase(m, e)
	local w, h, d = e.w or 8, e.h or 7, e.d or 2
	P(m, "CaseBase", w, 2.2, d, 0, 1.1, d / 2, "#5A3A22", Mat.Wood, { solid = true })
	P(m, "CaseBack", w, h - 2.2, 0.1, 0, 2.2 + (h - 2.2) / 2, 0.05, GREEN, Mat.Fabric, { solid = true })
	P(m, "CaseGlass", w, h - 2.2, 0.06, 0, 2.2 + (h - 2.2) / 2, d, "#DDEEF2", Mat.Glass, { t = 0.8, solid = true })
	P(m, "CaseSideL", 0.15, h - 2.2, d, -w / 2, 2.2 + (h - 2.2) / 2, d / 2, "#5A3A22", Mat.Wood, { solid = true })
	P(m, "CaseSideR", 0.15, h - 2.2, d, w / 2, 2.2 + (h - 2.2) / 2, d / 2, "#5A3A22", Mat.Wood, { solid = true })
	P(m, "CaseTop", w + 0.2, 0.3, d + 0.1, 0, h + 0.15, d / 2, "#5A3A22", Mat.Wood)
	local header = P(m, "CaseHeader", w - 0.6, 0.55, 0.04, 0, h - 0.35, 0.12, GREEN)
	T(header, e.title or "MASON ATHLETICS - CHAMPIONS", { color = GOLD })
	local shelves = { 3.6, 5.0 }
	for s, sy in ipairs(shelves) do
		P(m, "Shelf" .. s, w - 0.3, 0.08, d - 0.3, 0, sy, d / 2, "#DDEEF2", Mat.Glass, { t = 0.5 })
	end
	local items = e.items or {}
	for i, it in ipairs(items) do
		local s = ((i - 1) % 2) + 1
		local slot = math.floor((i - 1) / 2)
		local x = -w / 2 + 1.2 + slot * 2.0
		local sy = s == 1 and 2.25 or shelves[1] + 0.05
		if it.kind == "cup" then
			P(m, "TrophyBase" .. i, 0.6, 0.35, 0.6, x, sy + 0.18, d / 2, "#2B2B2B")
			P(m, "TrophyStem" .. i, 0.6, 0.15, 0.15, x, sy + 0.6, d / 2, "#D4AF37", Mat.Metal, { shape = CYL, rot = CYL_Y })
			P(m, "TrophyCup" .. i, 0.7, 0.7, 0.7, x, sy + 1.1, d / 2, "#D4AF37", Mat.Metal, { shape = BALL })
		elseif it.kind == "ball" then
			P(m, "SignedBall" .. i, 0.9, 0.9, 0.9, x, sy + 0.5, d / 2, "#F2F2F2", nil, { shape = BALL })
		end
		local plaque = P(m, "Plaque" .. i, 1.7, 0.6, 0.05, x, sy + (it.kind == "plaque" and 0.6 or 0.15) + (it.kind == "plaque" and 0 or 0), d * 0.3, "#3E2A18", Mat.Wood)
		T(plaque, it.text or "", { color = GOLD, font = Enum.Font.Garamond })
	end
end

function B.LostFound(m, e)
	P(m, "Tote", 3, 2.2, 2, 0, 1.1, 1.0, "#2F5D8C", nil, { solid = true })
	local lab = P(m, "ToteLabel", 2.4, 0.6, 0.02, 0, 1.6, 2.01, "#FFFFFF")
	T(lab, "LOST & FOUND", { color = "#111111" })
	P(m, "Hoodie", 1.4, 0.5, 1.1, -0.5, 2.3, 1.0, GREEN, Mat.Fabric, { rot = CFrame.Angles(0, 0.3, 0.2) })
	P(m, "Shoe", 0.9, 0.35, 0.4, 0.7, 2.25, 0.8, "#EEEEEE", nil, { rot = CFrame.Angles(0, 0.8, 0) })
	P(m, "Bottle", 0.3, 0.9, 0.3, 0.9, 2.5, 1.4, "#4A90D9", nil, { t = 0.2 })
	local id = P(m, "InternID", 0.55, 0.02, 0.36, 0.1, 2.24, 1.55, "#FFFFFF", nil, { rot = CFrame.Angles(0, 0.4, 0) })
	T(id, "MASON INTERN\nACCESS: ALL HOURS", { face = Enum.NormalId.Top, color = GREEN })
end

function B.GymBag(m, e)
	local c = e.color or "#1F1F1F"
	P(m, "Bag", 2.0, 0.9, 0.9, 0, 0.45, 0, c, Mat.Fabric, { shape = CYL })
	P(m, "BagEndL", 0.05, 0.9, 0.9, -1.0, 0.45, 0, GOLD, Mat.Fabric, { shape = CYL })
	P(m, "Strap", 1.6, 0.06, 0.12, 0, 0.95, 0, "#111111", nil, { rot = CFrame.Angles(0, 0, math.rad(8)) })
end

----------------------------------------------------------------------------
-- Fitness
----------------------------------------------------------------------------
function B.Treadmill(m, e)
	P(m, "Deck", 2.8, 0.6, 6, 0, 0.3, 3.5, "#2B2B2B", nil, { solid = true })
	P(m, "Belt", 2.0, 0.05, 5.4, 0, 0.62, 3.6, "#151515", Mat.Fabric)
	P(m, "MotorHood", 2.8, 0.8, 0.9, 0, 0.7, 0.9, "#3A3A3A", nil, { solid = true })
	for i, x in ipairs({ -1.3, 1.3 }) do
		P(m, "Upright" .. i, 0.2, 3.6, 0.2, x, 2.4, 1.1, "#9A9A9A", Mat.Metal)
		P(m, "Handrail" .. i, 0.15, 0.15, 1.6, x, 3.6, 1.9, "#9A9A9A", Mat.Metal)
	end
	P(m, "Console", 2.8, 1.0, 0.6, 0, 4.4, 1.1, "#333333")
	local screen = P(m, "Screen", 1.4, 0.6, 0.02, 0, 4.45, 1.42, "#0A0A0A")
	if e.outOfOrder then
		local note = P(m, "OOOSign", 1.6, 1.0, 0.03, 0, 4.3, 1.45, "#FFFFFF", nil, { rot = CFrame.Angles(0, 0, math.rad(4)) })
		T(note, "OUT OF ORDER\nsorry - staff", { color = "#C00000", font = Enum.Font.PermanentMarker })
		for i, a in ipairs({ 16, -16 }) do
			local tape = P(m, "CautionTape" .. i, 3.0, 0.25, 0.03, 0, 3.0, 1.25 + i * 0.02, "#F2C200", nil, { rot = CFrame.Angles(0, 0, math.rad(a)) })
			T(tape, "CAUTION  CAUTION", { color = "#111111" })
		end
	else
		T(screen, "0:00  0.0 MPH", { glow = false, color = "#2E7D32", font = Enum.Font.Arcade })
	end
end

function B.Elliptical(m, e)
	P(m, "Base", 1.8, 0.4, 6, 0, 0.2, 3.2, "#2B2B2B", nil, { solid = true })
	P(m, "Flywheel", 1.6, 2.4, 1.2, 0, 1.4, 0.9, "#3A3A3A", nil, { solid = true })
	P(m, "BrandPlate", 1.0, 0.3, 0.02, 0, 2.2, 1.51, "#9A9A9A", Mat.Metal)
	for i, x in ipairs({ -0.6, 0.6 }) do
		P(m, "Pedal" .. i, 0.5, 0.15, 1.3, x, 1.1 + i * 0.25, 3.8 + i * 0.3, "#444444")
		P(m, "PedalArm" .. i, 0.15, 0.15, 3.0, x, 1.2, 2.4, "#777777", Mat.Metal, { rot = CFrame.Angles(math.rad(-8), 0, 0) })
		P(m, "Handle" .. i, 0.12, 4.0, 0.12, x * 1.4, 3.3, 1.9, "#777777", Mat.Metal, { rot = CFrame.Angles(math.rad(i == 1 and 14 or -6), 0, 0) })
	end
	P(m, "Console", 1.4, 0.8, 0.4, 0, 4.6, 1.2, "#333333")
end

function B.Machine(m, e)
	local cable = e.style == "cable"
	local frame = cable and "#2E2E2E" or "#9AA0A6"
	local accent = cable and "#B8BEC4" or "#1A1A1A"
	P(m, "BaseRail", 3.6, 0.3, 4.6, 0, 0.15, 2.5, frame, Mat.Metal, { solid = true })
	P(m, "Upright", 0.5, 6, 0.5, 0, 3, 0.6, frame, Mat.Metal, { solid = true })
	P(m, "TopBeam", 0.5, 0.5, 3, 0, 5.9, 1.8, frame, Mat.Metal)
	P(m, "Seat", 1.4, 0.35, 1.4, 0, 1.7, 3.6, "#141414", Mat.Fabric)
	P(m, "SeatPost", 0.3, 1.4, 0.3, 0, 0.9, 3.6, frame, Mat.Metal)
	P(m, "BackPad", 1.4, 2.2, 0.35, 0, 3.0, 4.3, "#141414", Mat.Fabric)
	if cable then
		for i = 0, 11 do
			P(m, "Stack" .. i, 1.4, 0.22, 0.8, 0, 0.6 + i * 0.25, 1.4, "#111111", Mat.Metal)
		end
		P(m, "Cable", 0.05, 4.4, 0.05, 0, 3.8, 2.6, "#CCCCCC", Mat.Metal)
		P(m, "Pulley", 0.2, 0.5, 0.5, 0, 5.6, 2.8, accent, Mat.Metal, { shape = CYL })
	else
		for i, x in ipairs({ -1.6, 1.6 }) do
			P(m, "Arm" .. i, 0.3, 0.3, 3.2, x * 0.7, 3.2, 2.6, frame, Mat.Metal, { rot = CFrame.Angles(math.rad(-15), 0, 0) })
			P(m, "Horn" .. i, 0.9, 0.2, 0.2, x, 3.0, 1.4, accent, Mat.Metal, { shape = CYL })
			P(m, "LoadedPlate" .. i, 0.25, 1.8, 1.8, x, 3.0, 1.4, "#111111", nil, { shape = CYL })
		end
	end
	local lab = P(m, "MachineLabel", 0.48, 1.4, 0.02, 0, 4.2, 0.86, accent)
	T(lab, e.label or "ISO-LATERAL ROW", { color = cable and "#111111" or "#FFFFFF", rotation = 0 })
end

function B.Cubbies(m, e)
	local w, h, d = e.w or 7, e.h or 4, e.d or 1.6
	P(m, "CubbyShell", w, h, d, 0, h / 2, d / 2, "#C9B48A", Mat.Wood, { solid = true })
	local cols, rows = math.floor(w / 1.4), 3
	for c = 1, cols do
		for r = 1, rows do
			local cx = -w / 2 + (c - 0.5) * (w / cols)
			local cy = 0.2 + (r - 0.5) * ((h - 0.4) / rows)
			P(m, "Slot" .. c .. "_" .. r, w / cols - 0.2, (h - 0.4) / rows - 0.2, 0.04, cx, cy, d + 0.01, "#3B2F1E")
			if (c + r * 2) % 4 == 1 then
				P(m, "LeftBag" .. c .. "_" .. r, w / cols - 0.5, 0.6, 0.5, cx, cy - 0.1, d + 0.15, ({ "#1F3A93", "#111111", "#7B241C" })[(c % 3) + 1], Mat.Fabric)
			end
		end
	end
	local sign = P(m, "CubbySign", w, 0.9, 0.08, 0, h + 0.8, 0.12, GREEN)
	T(sign, e.text or "NO BAGS ON FITNESS FLOOR - USE CUBBIES", { color = GOLD })
end

function B.WaterStation(m, e)
	P(m, "StationBody", 2, 5, 1.2, 0, 2.5, 0.6, "#B8BEC4", Mat.Metal, { solid = true })
	P(m, "Recess", 1.4, 1.3, 0.05, 0, 4.0, 1.21, "#2A2A2A")
	P(m, "Basin", 1.8, 0.4, 0.8, 0, 2.6, 1.5, "#A7ADB3", Mat.Metal)
	local screen = P(m, "Counter", 1.0, 0.4, 0.02, 0, 4.85, 1.22, "#061A0C")
	T(screen, e.counterText or "BOTTLES SAVED 20,000", { brightness = 0.6, color = "#3CFF6B", font = Enum.Font.Arcade }) -- no glow: dark-audit
	local lab = P(m, "StationLabel", 1.6, 0.4, 0.02, 0, 3.1, 1.22, GREEN)
	T(lab, "FILL HERE", { color = "#FFFFFF" })
end

function B.DumbbellRack(m, e)
	local w = e.w or 10
	P(m, "RackFrame", w, 0.2, 2.2, 0, 1.4, 1.2, "#333333", Mat.Metal, { solid = true })
	P(m, "RackFrame2", w, 0.2, 2.2, 0, 2.6, 1.0, "#333333", Mat.Metal, { solid = true })
	for i, x in ipairs({ -w / 2 + 0.2, w / 2 - 0.2 }) do
		P(m, "RackLeg" .. i, 0.3, 2.8, 2.2, x, 1.4, 1.2, "#333333", Mat.Metal, { solid = true })
	end
	local n = math.floor(w / 1.1)
	for tier, ty in ipairs({ 1.8, 3.0 }) do
		for i = 1, n do
			if not ((i == 3 and tier == 1) or (i == 7 and tier == 1) or (i == 5 and tier == 2)) then -- missing pairs
				local x = -w / 2 + (i - 0.5) * (w / n)
				local s = 0.45 + i * 0.03 + tier * 0.05
				P(m, "DBHandle" .. tier .. "_" .. i, 1.1, 0.14, 0.14, x, ty, 1.1, "#9A9A9A", Mat.Metal, { shape = CYL, rot = CYL_Z })
				P(m, "DBHeadA" .. tier .. "_" .. i, 0.35, s, s, x, ty, 0.55, "#1A1A1A", nil, { shape = CYL, rot = CYL_Z })
				P(m, "DBHeadB" .. tier .. "_" .. i, 0.35, s, s, x, ty, 1.65, "#1A1A1A", nil, { shape = CYL, rot = CYL_Z })
			end
		end
	end
	local lab = P(m, "RackLabel", 3, 0.4, 0.02, 0, 0.9, 2.31, "#111111")
	T(lab, "RE-RACK YOUR WEIGHTS", { color = GOLD })
end

function B.Dumbbell(m, e)
	local s = e.size or 0.6
	P(m, "Handle", 1.1, 0.14, 0.14, 0, s / 2, 0, "#9A9A9A", Mat.Metal, { shape = CYL })
	P(m, "HeadA", 0.35, s, s, -0.55, s / 2, 0, "#1A1A1A", nil, { shape = CYL })
	P(m, "HeadB", 0.35, s, s, 0.55, s / 2, 0, "#1A1A1A", nil, { shape = CYL })
end

function B.Plate(m, e)
	local s = e.size or 2.2
	local p = P(m, "Plate", 0.22, s, s, 0, 0.12, 0, "#151515", nil, { shape = CYL, rot = CYL_Y })
	P(m, "PlateHub", 0.24, 0.35, 0.35, 0, 0.13, 0, "#888888", Mat.Metal, { shape = CYL, rot = CYL_Y })
	return p
end

function B.Barbell(m, e)
	local L = e.length or 7
	P(m, "Bar", L, 0.12, 0.12, 0, 0.75, 0, "#B0B0B0", Mat.Metal, { shape = CYL })
	P(m, "PlateL", 0.25, 1.5, 1.5, -L / 2 + 0.8, 0.75, 0, "#151515", nil, { shape = CYL })
	P(m, "PlateR", 0.25, 1.5, 1.5, L / 2 - 0.8, 0.75, 0, "#151515", nil, { shape = CYL })
	P(m, "CollarL", 0.2, 0.3, 0.3, -L / 2 + 1.05, 0.75, 0, "#C0392B", nil, { shape = CYL })
	-- one plate rolled away and fell flat
	P(m, "LoosePlate", 0.22, 1.5, 1.5, L / 2 + 0.9, 0.12, 1.6, "#151515", nil, { shape = CYL, rot = CYL_Y })
end

function B.RubberFloor(m, e)
	local f = P(m, "RubberFloor", e.w or 20, 0.04, e.l or 20, 0, e.lift or 0.03, 0, e.color or "#B89A6E", RUBBER, { noShadow = true })
	f:SetAttribute("RacFlooring", true)
end

----------------------------------------------------------------------------
-- Locker rooms, showers, restrooms
----------------------------------------------------------------------------
function B.LockerBank(m, e)
	local n, lw, h, d = e.count or 4, 1.4, e.h or 6.5, 1.5
	local w = n * lw
	local c = e.color or "#3A5F8F"
	P(m, "LockerShell", w, h, d, 0, h / 2, d / 2, c, Mat.Metal, { solid = true })
	P(m, "LockerTop", w, 0.4, d + 0.4, 0, h + 0.2, d / 2 + 0.2, c, Mat.Metal, { rot = CFrame.Angles(math.rad(-10), 0, 0) })
	for i = 1, n do
		local x = -w / 2 + (i - 0.5) * lw
		if i == e.open then
			P(m, "LockerInterior" .. i, lw - 0.15, h - 0.4, 0.03, x, h / 2, d + 0.01, "#101418")
			P(m, "HangingShirt" .. i, 0.9, 1.6, 0.15, x, h - 1.6, d - 0.1, GREEN, Mat.Fabric)
			local hinge = CFrame.new(x - lw / 2 + 0.05, h / 2, -(d + 0.03))
			local panel = P(m, "LockerPanel" .. i, lw - 0.1, h - 0.3, 0.06, 0, 0, 0, c, Mat.Metal)
			panel.CFrame = hinge * CFrame.Angles(0, math.rad(-105), 0) * CFrame.new((lw - 0.1) / 2, 0, 0)
		else
			local panel = P(m, "LockerPanel" .. i, lw - 0.1, h - 0.3, 0.04, x, h / 2, d + 0.02, c, Mat.Metal)
			T(panel, tostring((e.firstNumber or 101) + i - 1) .. "\n\n= = =\n= = =", { color = "#DDDDDD", pad = 0.2 })
			P(m, "LockerHandle" .. i, 0.12, 0.5, 0.08, x + 0.5, h * 0.55, d + 0.08, "#BBBBBB", Mat.Metal)
			if i == e.lock then
				P(m, "ComboLock" .. i, 0.3, 0.36, 0.14, x + 0.5, h * 0.55 - 0.45, d + 0.14, "#2B2B2B", Mat.Metal)
				P(m, "LockDial" .. i, 0.05, 0.24, 0.24, x + 0.5, h * 0.55 - 0.48, d + 0.23, "#CCCCCC", Mat.Metal, { shape = CYL, rot = CYL_Z })
				P(m, "Shackle" .. i, 0.22, 0.25, 0.05, x + 0.5, h * 0.55 - 0.15, d + 0.14, "#AAAAAA", Mat.Metal)
			end
		end
	end
end

function B.BenchTowel(m, e)
	local w = e.w or 5
	P(m, "BenchTop", w, 0.25, 1.3, 0, 1.5, 0.75, "#B58A5A", Mat.Wood, { solid = true })
	for i, x in ipairs({ -w / 2 + 0.4, w / 2 - 0.4 }) do
		P(m, "BenchLeg" .. i, 0.2, 1.4, 1.1, x, 0.7, 0.75, "#777777", Mat.Metal, { solid = true })
	end
	P(m, "Towel", 1.2, 0.12, 1.0, 0.8, 1.68, 0.75, "#F4F4F0", Mat.Fabric)
	P(m, "TowelDrape", 1.2, 0.9, 0.08, 0.8, 1.2, 1.42, "#F4F4F0", Mat.Fabric, { rot = CFrame.Angles(math.rad(-8), 0, 0) })
	if e.phone then
		local ph = P(m, "Phone", 0.35, 0.04, 0.7, -1.2, 1.65, 0.7, "#111111")
		T(ph, "37 missed calls", { face = Enum.NormalId.Top, brightness = 0.4, color = "#FFFFFF" }) -- no glow: dark-audit
	end
end

function B.TowelBin(m, e)
	P(m, "Bin", 2.6, 2.4, 1.8, 0, 1.2, 0.95, "#5D6D7E", Mat.Fabric, { solid = true })
	P(m, "BinRim", 2.7, 0.15, 1.9, 0, 2.45, 0.95, "#333333", Mat.Metal)
	for i = 1, 4 do
		P(m, "BinTowel" .. i, 0.9, 0.35, 0.7, -0.8 + (i - 1) * 0.55, 2.4 + (i % 2) * 0.12, 0.95 + (i % 2 == 0 and 0.3 or -0.3), "#F4F4F0", Mat.Fabric, { rot = CFrame.Angles(0, i * 0.5, 0.15) })
	end
	local sign = P(m, "TowelSign", 2.6, 1.3, 0.06, 0, 4.4, 0.05, "#FFFFFF")
	T(sign, e.text or "$1 TOWEL RENTAL\nask at the front desk", { color = GREEN })
end

function B.SoapDispenser(m, e)
	local y = e.y or 4.2
	P(m, "Dispenser", 0.6, 0.9, 0.4, 0, y, 0.2, "#EDEDED")
	P(m, "DispenserWindow", 0.3, 0.3, 0.02, 0, y + 0.1, 0.41, "#7FB3D5", nil, { t = 0.3 })
end

function B.ShowerStall(m, e)
	local w = e.w or 4
	local d = e.d or 3.4
	P(m, "ShowerPipe", 0.15, 3.4, 0.15, 0, 4.6, 0.12, "#C0C0C0", Mat.Metal)
	P(m, "ShowerArm", 0.12, 0.12, 0.6, 0, 6.3, 0.4, "#C0C0C0", Mat.Metal)
	P(m, "ShowerHead", 0.5, 0.15, 0.5, 0, 6.2, 0.7, "#C0C0C0", Mat.Metal, { shape = CYL, rot = CYL_Y })
	P(m, "Knob", 0.25, 0.25, 0.25, 0, 3.8, 0.15, "#D0D0D0", Mat.Metal, { shape = BALL })
	P(m, "Soap", 0.5, 0.8, 0.35, 1.2, 4.4, 0.18, "#EDEDED")
	P(m, "Drain", 0.6, 0.02, 0.6, 0, 0.01, 1.4, "#555555", Mat.Metal, { shape = CYL, rot = CYL_Y })
	P(m, "CurtainRod", w, 0.08, 0.08, 0, 7.0, d, "#C0C0C0", Mat.Metal)
	-- half drawn: closed over the left half with folds, bunched on the right
	local folds = 5
	for i = 1, folds do
		local fx = -w / 2 + (i - 0.5) * (w * 0.55 / folds)
		P(m, "Curtain" .. i, w * 0.55 / folds + 0.05, 6.0, 0.05, fx, 3.95, d + ((i % 2 == 0) and 0.12 or -0.04), e.color or "#DCE6E8", Mat.Fabric, { t = 0.2 })
	end
	P(m, "CurtainBunch", 0.5, 6.0, 0.35, w / 2 - 0.4, 3.95, d, e.color or "#DCE6E8", Mat.Fabric, { t = 0.1 })
end

function B.WetFloor(m, e)
	local d0 = e.d or 1.4
	for i, a in ipairs({ 16, -16 }) do
		local panel = P(m, "WetPanel" .. i, 1.3, 2.4, 0.06, 0, 1.15, d0 + (i == 1 and -0.33 or 0.33), "#F7D51D", nil, { rot = CFrame.Angles(math.rad(a), i == 1 and math.pi or 0, 0) })
		T(panel, "CAUTION\n\nWET FLOOR", { color = "#111111", pad = 0.1 })
	end
end

function B.Puddle(m, e)
	local r = e.size or 3
	local p = P(m, "Puddle", 0.02, r, r, 0, 0.015, 0, "#8FB4C4", Mat.Glass, { shape = CYL, rot = CYL_Y, t = 0.55, refl = 0.3, noShadow = true })
	P(m, "PuddleLobe", 0.02, r * 0.6, r * 0.6, r * 0.45, 0.016, r * 0.2, "#8FB4C4", Mat.Glass, { shape = CYL, rot = CYL_Y, t = 0.55, refl = 0.3, noShadow = true })
	return p
end

function B.WaterBottle(m, e)
	P(m, "BottleBody", 1.0, 0.36, 0.36, 0, 0.18, 0, GREEN, nil, { shape = CYL, t = 0.1 })
	P(m, "BottleCap", 0.2, 0.3, 0.3, 0.6, 0.18, 0, GOLD, nil, { shape = CYL })
	P(m, "Spill", 0.02, 2.0, 2.0, 1.5, 0.015, 0.3, "#8FB4C4", Mat.Glass, { shape = CYL, rot = CYL_Y, t = 0.55, refl = 0.3, noShadow = true })
end

----------------------------------------------------------------------------
-- Gyms
----------------------------------------------------------------------------
function B.Ball(m, e)
	local s = e.size or 1.0
	local c = e.ball == "volleyball" and "#F2F2F2" or "#C8571B"
	P(m, "Ball", s, s, s, 0, s / 2, 0, c, nil, { shape = BALL })
	if e.ball == "volleyball" then
		P(m, "Panel", s * 0.2, s * 1.01, s * 1.01, 0, s / 2, 0, "#1F4E9C", nil, { shape = CYL })
	end
end

function B.VolleyballNet(m, e)
	local L = e.length or 32
	for i, z in ipairs({ -L / 2, L / 2 }) do
		P(m, "NetPost" .. i, 0.4, 8.6, 0.4, 0, 4.3, z, "#9A9A9A", Mat.Metal, { solid = true })
		P(m, "PostPad" .. i, 0.8, 5, 0.8, 0, 2.5, z, GREEN, Mat.Fabric)
	end
	P(m, "Net", 0.06, 3.4, L - 0.6, 0, 6.3, 0, "#EDEDED", Mat.Fabric, { t = 0.6 })
	P(m, "NetTape", 0.08, 0.25, L - 0.6, 0, 7.95, 0, "#FFFFFF", Mat.Fabric)
	P(m, "NetBottomTape", 0.08, 0.15, L - 0.6, 0, 4.65, 0, "#FFFFFF", Mat.Fabric)
	for i, z in ipairs({ -(e.courtWidth or 32) / 2, (e.courtWidth or 32) / 2 }) do
		P(m, "Antenna" .. i, 0.06, 2.8, 0.06, 0, 9.2, z, i == 1 and "#FF0000" or "#FFFFFF")
	end
end

function B.Curtain(m, e)
	local W = e.w or 85
	local drawn = e.drawn or 0.5
	local top = e.top or 15.5
	P(m, "CurtainRail", W, 0.25, 0.25, 0, top, 0, "#7F8C8D", Mat.Metal)
	local cw = W * drawn
	local n = math.max(2, math.floor(cw / 3))
	for i = 1, n do
		local x = -W / 2 + (i - 0.5) * (cw / n)
		local off = (i % 2 == 0) and 0.35 or -0.35
		P(m, "CurtainLower" .. i, cw / n + 0.1, 7.5, 0.08, x, 3.85, off, "#0F3D2E", Mat.Fabric)
		P(m, "CurtainMesh" .. i, cw / n + 0.1, top - 8, 0.06, x, 7.6 + (top - 8) / 2, off, "#2E5E4E", Mat.Fabric, { t = 0.55 })
	end
	P(m, "CurtainBundle", 1.4, top - 0.3, 1.4, -W / 2 + cw + 0.7, (top - 0.3) / 2, 0, "#0F3D2E", Mat.Fabric, { shape = CYL, rot = CYL_Y })
end

----------------------------------------------------------------------------
-- Freshens
----------------------------------------------------------------------------
function B.VendingMachine(m, e)
	local w, h, d = 3.6, 7, 3
	P(m, "VendBody", w, h, d, 0, h / 2, d / 2, "#1C1C1C", nil, { solid = true })
	local glass = P(m, "VendGlass", 2.3, 4.6, 0.06, -0.55, 4.2, d + 0.03, "#CFE8FF", Mat.Glass, { t = 0.45 })
	glass.CastShadow = false
	-- dark-audit: backlight is never Neon and never tagged RacGlowKeep (e.glow ignored)
	local back = P(m, "VendBacklight", 2.2, 4.5, 0.05, -0.55, 4.2, d - 0.35, e.glowColor or "#BFE3FF", Mat.SmoothPlastic, { t = 0.55 })
	local colors = { "#C0392B", "#F1C40F", "#27AE60", "#2980B9", "#8E44AD", "#E67E22" }
	for r = 1, 5 do
		P(m, "VendShelf" .. r, 2.2, 0.06, 0.9, -0.55, 2.2 + (r - 1) * 0.9, d - 0.6, "#888888", Mat.Metal)
		for c = 1, 5 do
			if not (r == 3 and c == 2) and not (r == 5 and c == 4) then
				P(m, "Snack" .. r .. "_" .. c, 0.32, 0.55, 0.3, -1.5 + c * 0.38, 2.5 + (r - 1) * 0.9, d - 0.45, colors[((r + c) % #colors) + 1])
			end
		end
	end
	-- one snack stuck hanging off its coil
	P(m, "StuckSnack", 0.32, 0.55, 0.3, -1.12 + 0.38, 4.25, d - 0.2, "#F1C40F", nil, { rot = CFrame.Angles(math.rad(35), 0, 0) })
	local keypad = P(m, "Keypad", 0.8, 1.6, 0.04, 1.25, 4.4, d + 0.02, "#2C2C2C")
	T(keypad, "A1 B2\nC3 D4\n\nEXACT\nCHANGE", { brightness = 0.5, color = "#7CFC00", font = Enum.Font.Code }) -- no glow: dark-audit
	P(m, "CoinSlot", 0.3, 0.08, 0.04, 1.25, 3.3, d + 0.03, "#999999", Mat.Metal)
	P(m, "Chute", 2.3, 0.9, 0.05, -0.55, 1.1, d + 0.02, "#0E0E0E")
	local header = P(m, "VendHeader", w - 0.2, 0.7, 0.04, 0, h - 0.5, d + 0.02, "#B00020")
	T(header, e.text or "ICE COLD  -  REFRESH", { color = "#FFFFFF", brightness = 0.6 }) -- no glow: dark-audit
	-- dark-audit: no PointLight on the vending machine (e.light ignored)
	local _ = back
end

----------------------------------------------------------------------------
-- Mason Volleyball (locker rooms + RAC Gym)
----------------------------------------------------------------------------
local function shoes(m, tag, x, y, d, c)
	P(m, tag .. "ShoeL", 0.45, 0.35, 0.95, x - 0.28, y + 0.17, d, c or "#F4F4F4", nil, { rot = CFrame.Angles(0, 0.15, 0) })
	P(m, tag .. "ShoeR", 0.45, 0.35, 0.95, x + 0.28, y + 0.17, d + 0.1, c or "#F4F4F4", nil, { rot = CFrame.Angles(0, -0.25, 0) })
	P(m, tag .. "SoleL", 0.47, 0.08, 0.97, x - 0.28, y + 0.04, d, "#C0392B", nil, { rot = CFrame.Angles(0, 0.15, 0) })
end
local function kneepads(m, tag, x, y, d)
	P(m, tag .. "KneeL", 0.5, 0.45, 0.45, x - 0.3, y + 0.22, d, "#111111", Mat.Fabric, { shape = CYL, rot = CYL_Z })
	P(m, tag .. "KneeR", 0.5, 0.45, 0.45, x + 0.3, y + 0.22, d + 0.15, "#111111", Mat.Fabric, { shape = CYL, rot = CYL_Z * CFrame.Angles(0.3, 0, 0) })
end

function B.TeamLockers(m, e)
	local names = e.names or { "1 PLAYER" }
	local n = #names
	local lw, h, d = 2.2, 7, 1.8
	local w = n * lw
	local wood = e.style == "metal" and "#5B6770" or "#9C6A3A"
	local mat = e.style == "metal" and Mat.Metal or Mat.Wood
	P(m, "LockerBack", w, h, 0.1, 0, h / 2, 0.05, wood, mat, { solid = true })
	P(m, "LockerCap", w + 0.2, 0.35, d + 0.1, 0, h + 0.17, d / 2, wood, mat)
	local trim = P(m, "LockerTrim", w + 0.2, 0.35, 0.03, 0, h + 0.17, d + 0.12, GREEN)
	T(trim, e.header or "MASON VOLLEYBALL", { color = GOLD })
	for i = 0, n do
		P(m, "Divider" .. i, 0.15, h, d, -w / 2 + i * lw, h / 2, d / 2, wood, mat, { solid = true })
	end
	for i, pl in ipairs(names) do
		local x = -w / 2 + (i - 0.5) * lw
		local num = tostring(pl[1])
		local plate = P(m, "Nameplate" .. i, lw - 0.25, 0.8, 0.05, x, h - 0.55, d - 0.02, GREEN)
		T(plate, "#" .. num .. "\n" .. string.upper(pl[2]), { color = GOLD, pad = 0.04 })
		P(m, "TopShelf" .. i, lw - 0.15, 0.12, d - 0.2, x, h - 1.15, d / 2, wood, mat)
		P(m, "HangerRod" .. i, lw - 0.15, 0.06, 0.06, x, h - 1.45, 0.7, "#BBBBBB", Mat.Metal)
		P(m, "Seat" .. i, lw - 0.15, 0.2, d - 0.1, x, 1.6, d / 2, wood, mat, { solid = true })
		P(m, "SeatFront" .. i, lw - 0.15, 1.5, 0.06, x, 0.75, d - 0.03, wood, mat, { solid = true })
		if i ~= e.empty then
			local green = (i + (e.colorShift or 0)) % 2 == 1
			local jc, nc = green and GREEN or GOLD, green and GOLD or GREEN
			local jersey = P(m, "Jersey" .. i, 1.4, 1.9, 0.15, x, h - 2.55, 0.7, jc, Mat.Fabric)
			T(jersey, "MASON\n" .. num, { color = nc, font = Enum.Font.SourceSansBold })
			P(m, "SleeveL" .. i, 0.5, 0.5, 0.14, x - 0.85, h - 1.85, 0.7, jc, Mat.Fabric, { rot = CFrame.Angles(0, 0, math.rad(-30)) })
			P(m, "SleeveR" .. i, 0.5, 0.5, 0.14, x + 0.85, h - 1.85, 0.7, jc, Mat.Fabric, { rot = CFrame.Angles(0, 0, math.rad(30)) })
			if i % 3 == 1 then
				shoes(m, "Locker" .. i, x, 1.7, d / 2 + 0.2)
			elseif i % 3 == 2 then
				kneepads(m, "Locker" .. i, x, 1.7, d / 2 + 0.3)
			else
				P(m, "Ball" .. i, 1.0, 1.0, 1.0, x, h - 0.6, d / 2, "#F2F2F2", nil, { shape = BALL })
			end
		end
	end
end

function B.Clutter(m, e)
	-- small floor clutter: shoes, kneepads, tape, ice bag (non-colliding)
	local what = e.items or { "shoes" }
	for i, it in ipairs(what) do
		local x = (i - (#what + 1) / 2) * 1.4
		if it == "shoes" then
			shoes(m, "C" .. i, x, 0, 0, e.color)
		elseif it == "kneepads" then
			kneepads(m, "C" .. i, x, 0, 0)
		elseif it == "tape" then
			P(m, "TapeRoll" .. i, 0.25, 0.5, 0.5, x, 0.12, 0, "#F4F4F4", nil, { shape = CYL, rot = CYL_Y })
			P(m, "TapeStrip" .. i, 1.6, 0.01, 0.15, x + 0.9, 0.01, 0.2, "#F4F4F4", nil, { rot = CFrame.Angles(0, 0.4, 0) })
		elseif it == "ice" then
			P(m, "IceBag" .. i, 0.9, 0.35, 0.7, x, 0.17, 0, "#DDEEFF", Mat.Glass, { t = 0.35 })
			P(m, "Melt" .. i, 0.02, 1.4, 1.4, x, 0.012, 0, "#8FB4C4", Mat.Glass, { shape = CYL, rot = CYL_Y, t = 0.55, refl = 0.3 })
		end
	end
end

function B.BallBag(m, e)
	P(m, "BagMesh", 2.2, 2.4, 2.2, 0, 1.2, 0, "#111111", Mat.Fabric, { shape = CYL, rot = CYL_Y, t = 0.55 })
	for i = 1, 7 do
		local a = i * 0.9
		P(m, "BagBall" .. i, 0.95, 0.95, 0.95, math.cos(a) * 0.5, 0.5 + math.floor((i - 1) / 3) * 0.75, math.sin(a) * 0.5, i % 2 == 0 and "#F2F2F2" or "#FFC733", nil, { shape = BALL })
	end
	P(m, "Drawstring", 0.05, 0.05, 1.5, 0.9, 2.3, 0.4, "#FFFFFF", nil, { rot = CFrame.Angles(0.6, 0.3, 0) })
	P(m, "LooseBall", 0.95, 0.95, 0.95, 1.7, 0.48, 0.8, "#F2F2F2", nil, { shape = BALL })
end

function B.TrainerCart(m, e)
	P(m, "CartTop", 3, 0.15, 1.6, 0, 2.8, 0.85, "#B8BEC4", Mat.Metal, { solid = true })
	P(m, "CartShelf", 3, 0.15, 1.6, 0, 1.0, 0.85, "#B8BEC4", Mat.Metal)
	for i, xz in ipairs({ { -1.4, 0.15 }, { 1.4, 0.15 }, { -1.4, 1.55 }, { 1.4, 1.55 } }) do
		P(m, "CartLeg" .. i, 0.12, 2.8, 0.12, xz[1], 1.4, xz[2], "#888888", Mat.Metal, { solid = true })
	end
	-- orange team water jug with a gold lid
	P(m, "WaterJug", 1.2, 1.3, 1.2, -0.8, 3.55, 0.85, "#E8731C", nil, { shape = CYL, rot = CYL_Y })
	P(m, "JugLid", 0.25, 1.25, 1.25, -0.8, 4.3, 0.85, GOLD, nil, { shape = CYL, rot = CYL_Y })
	P(m, "JugSpigot", 0.15, 0.15, 0.3, -0.8, 3.2, 1.5, "#FFFFFF")
	for i = 1, 4 do
		P(m, "Tape" .. i, 0.25, 0.45, 0.45, 0.3 + (i - 1) * 0.35, 3.1, 0.6 + (i % 2) * 0.4, "#F4F4F4", nil, { shape = CYL, rot = CYL_Y })
	end
	P(m, "IceBagA", 0.9, 0.3, 0.6, 0.9, 1.25, 0.8, "#DDEEFF", Mat.Glass, { t = 0.35 })
	P(m, "IceBagB", 0.9, 0.3, 0.6, 0.2, 1.25, 1.0, "#DDEEFF", Mat.Glass, { t = 0.35, rot = CFrame.Angles(0, 0.5, 0) })
	P(m, "IceCooler", 1.4, 0.9, 0.9, -0.6, 1.55, 0.85, "#2C5F8A")
	local lab = P(m, "CartLabel", 2.6, 0.5, 0.02, 0, 2.3, 1.67, GREEN)
	T(lab, "ATHLETIC TRAINING - VOLLEYBALL", { color = GOLD })
end

-- Whiteboard with the six rotations (positions 4 3 2 front / 5 6 1 back) + a serve-receive panel.
function B.RotationBoard(m, e)
	local w, h, y = e.w or 7, e.h or 4, e.y or 5
	P(m, "WBFrame", w + 0.2, h + 0.2, 0.1, 0, y, 0.05, "#C0C4C8", Mat.Metal)
	P(m, "WB", w, h, 0.05, 0, y, 0.12, "#FAFAFA", nil, { refl = 0.05 })
	local order = e.order or { "S", "OH", "MB", "OP", "OH", "MB" } -- position 1..6 in rotation 1
	local cw, ch = w / 4.2, h / 2.6
	for r = 1, 6 do
		local col_, row = (r - 1) % 3, math.floor((r - 1) / 3)
		local cx = -w / 2 + 0.25 + cw / 2 + col_ * (cw + 0.12)
		local cy = y + h / 2 - 0.2 - ch / 2 - row * (ch + 0.25)
		local function at(pos)
			return order[((pos - 1 + (r - 1)) % 6) + 1]
		end
		local court = P(m, "Rot" .. r, cw, ch, 0.02, cx, cy, 0.15, "#FAFAFA")
		T(court, string.format("<font color='#C0392B'>R%d</font>\n%s %s %s\n%s %s %s", r, at(4), at(3), at(2), at(5), at(6), at(1)), {
			rich = true, color = "#1E3A8A", font = Enum.Font.PermanentMarker, pad = 0.04,
		})
		P(m, "RotNet" .. r, cw, 0.05, 0.01, cx, cy + ch / 2 - 0.02, 0.17, "#C0392B")
	end
	local sr = P(m, "ServeReceive", w * 0.26, h - 0.4, 0.02, w / 2 - w * 0.13 - 0.15, y, 0.15, "#FAFAFA")
	T(sr, e.serveReceive or "SERVE RECEIVE\nW: OH  L  OH\nS hides R1\nMB release\n\nSERVE TOUGH\nNO FREE BALLS", { color = "#111111", font = Enum.Font.PermanentMarker, pad = 0.04 })
	P(m, "WBTray", w * 0.6, 0.12, 0.3, 0, y - h / 2 - 0.15, 0.25, "#C0C4C8", Mat.Metal)
end

function B.RefStand(m, e)
	P(m, "StandPlatform", 1.8, 0.2, 1.8, 0, 4.2, 0, "#7F8C8D", Mat.Metal, { solid = true })
	for i, xz in ipairs({ { -0.8, -0.8 }, { 0.8, -0.8 }, { -0.8, 0.8 }, { 0.8, 0.8 } }) do
		P(m, "StandLeg" .. i, 0.15, 4.2, 0.15, xz[1], 2.1, xz[2], "#7F8C8D", Mat.Metal, { solid = true })
	end
	for i = 1, 4 do
		P(m, "StandRung" .. i, 1.4, 0.12, 0.4, 0, i * 0.85, 1.0 + i * 0.05, "#95A5A6", Mat.Metal)
	end
	P(m, "StandRail", 1.8, 1.2, 0.1, 0, 4.9, -0.85, "#7F8C8D", Mat.Metal)
	local pad = P(m, "StandPad", 1.8, 2.8, 0.25, 0, 1.6, -0.95, GREEN, Mat.Fabric)
	T(pad, "MASON", { color = GOLD })
	P(m, "Whistle", 0.3, 0.15, 0.2, 0.5, 4.38, 0.2, "#C0C0C0", Mat.Metal)
end

function B.TeamBench(m, e)
	local w = e.w or 12
	P(m, "BenchSeat", w, 0.3, 1.4, 0, 1.6, 0, GREEN, Mat.Fabric, { solid = true })
	P(m, "BenchBack", w, 1.4, 0.25, 0, 2.6, 0.7, GREEN, Mat.Fabric)
	local strip = P(m, "BenchStrip", w, 0.4, 0.02, 0, 2.9, 0.56, GOLD)
	T(strip, e.text or "GEORGE MASON VOLLEYBALL", { color = GREEN, face = Enum.NormalId.Front })
	for i = 0, 3 do
		P(m, "BenchLeg" .. i, 0.15, 1.5, 1.2, -w / 2 + 0.4 + i * (w - 0.8) / 3, 0.75, 0, "#555555", Mat.Metal, { solid = true })
	end
	P(m, "BenchTowel", 1.2, 0.12, 1.0, -w / 4, 1.8, 0, "#F4F4F0", Mat.Fabric)
	P(m, "BenchBottle", 0.35, 1.0, 0.35, w / 4, 2.25, 0, GREEN, nil, { shape = CYL, rot = CYL_Y })
	shoes(m, "Bench", w / 3, 0, -1.1)
end

function B.BallCart(m, e)
	P(m, "CartBase", 3, 0.2, 2, 0, 0.6, 0, "#7F8C8D", Mat.Metal, { solid = true })
	for i, xz in ipairs({ { -1.4, -0.9 }, { 1.4, -0.9 }, { -1.4, 0.9 }, { 1.4, 0.9 } }) do
		P(m, "CartPost" .. i, 0.1, 2.6, 0.1, xz[1], 1.9, xz[2], "#7F8C8D", Mat.Metal, { solid = true })
		P(m, "Wheel" .. i, 0.15, 0.45, 0.45, xz[1], 0.25, xz[2], "#111111", nil, { shape = CYL })
	end
	P(m, "CartRim", 3.0, 0.1, 2.0, 0, 3.2, 0, "#7F8C8D", Mat.Metal, { t = 0.2 })
	local k = 0
	for layer = 0, 2 do
		for ix = 0, 2 do
			for iz = 0, 1 do
				k += 1
				if not (layer == 2 and (ix + iz) % 2 == 1) then
					P(m, "CartBall" .. k, 0.95, 0.95, 0.95, -0.95 + ix * 0.95, 1.2 + layer * 0.9, -0.45 + iz * 0.9, (k % 3 == 0) and "#FFC733" or ((k % 3 == 1) and "#F2F2F2" or "#1F4E9C"), nil, { shape = BALL })
				end
			end
		end
	end
end

function B.ScorerTable(m, e)
	local w = e.w or 8
	P(m, "TableTop", w, 0.2, 2.2, 0, 2.8, 0, "#2B2B2B", nil, { solid = true })
	local skirt = P(m, "TableSkirt", w, 2.6, 0.1, 0, 1.4, 1.1, GREEN, Mat.Fabric, { solid = true })
	T(skirt, "<b>GEORGE MASON</b>\n<font color='#FFFFFF'>VOLLEYBALL</font>", { color = GOLD, rich = true })
	-- skirt faces local -Z (toward the court)
	skirt.CFrame = CFrame.new(0, 1.4, -1.1)
	local flip = P(m, "FlipScore", 1.6, 1.0, 0.4, -w / 4, 3.4, -0.6, "#F4F4F4")
	T(flip, "24 : 24", { color = "#111111", font = Enum.Font.SourceSansBold })
	P(m, "Scoresheet", 1.0, 0.02, 1.3, w / 4, 2.92, 0, "#FFFFFF")
	P(m, "Buzzer", 0.5, 0.3, 0.4, 0.3, 3.05, 0.3, "#C0392B")
	for i, x in ipairs({ -w / 4, w / 4 }) do
		P(m, "ChairSeat" .. i, 1.3, 0.2, 1.3, x, 1.6, -1.9, "#1A1A1A", nil, { solid = true })
		P(m, "ChairBack" .. i, 1.3, 1.4, 0.15, x, 2.4, -2.55, "#1A1A1A")
	end
end

function B.CourtLines(m, e)
	local L, W, t = e.length or 64, e.width or 32, e.line or 0.18
	local c = e.color or "#F4F4F4"
	local function line(name, sx, sz, x, z)
		local p = P(m, name, sx, 0.03, sz, x, e.lift or 0.02, -z, c, nil, { noShadow = true })
		p:SetAttribute("RacFlooring", true)
	end
	line("Sideline1", L, t, 0, -W / 2)
	line("Sideline2", L, t, 0, W / 2)
	line("Endline1", t, W, -L / 2, 0)
	line("Endline2", t, W, L / 2, 0)
	line("CenterLine", t, W, 0, 0)
	local atk = e.attack or 10.7
	line("Attack1", t, W, -atk, 0)
	line("Attack2", t, W, atk, 0)
	local logo = P(m, "CenterLogo", 8, 0.03, 8, -L / 4, e.lift or 0.02, 0, GREEN, nil, { noShadow = true, t = 0.15 })
	logo:SetAttribute("RacFlooring", true)
	T(logo, "M", { face = Enum.NormalId.Top, color = GOLD, font = Enum.Font.GothamBlack })
end

----------------------------------------------------------------------------
-- Round 2: matched to Gabe's real photos of the men's VB locker room + RAC Gym
----------------------------------------------------------------------------
local HONEY = "#C8965A"
local HONEY_DARK = "#A8763F"
local SLATE = "#5C6B7A"
local GREY_PART = "#9A9EA3"
local CHROME = "#D5D8DC"
local RED_BIN = "#C0392B"
local ORANGE = "#E08A1E"

-- Block letters built from parts (no font assets): used for the big GM logo.
local GLYPH = {
	G = { "01110", "10001", "10000", "10111", "10001", "10001", "01110" },
	M = { "10001", "11011", "10101", "10101", "10001", "10001", "10001" },
}
local function blockText(m, text, cx, cy, d, h, color, prefix)
	local rows = 7
	local cell = h / rows
	local cols = 5
	local gap = 1
	local totalW = (#text * cols + (#text - 1) * gap) * cell
	local x0 = cx - totalW / 2
	for gi = 1, #text do
		local g = GLYPH[text:sub(gi, gi)]
		if g then
			for r = 1, rows do
				local line = g[r]
				local c = 1
				while c <= cols do
					if line:sub(c, c) == "1" then
						local c2 = c
						while c2 < cols and line:sub(c2 + 1, c2 + 1) == "1" do
							c2 += 1
						end
						local w = (c2 - c + 1) * cell
						local x = x0 + ((gi - 1) * (cols + gap) + c - 1) * cell + w / 2
						local y = cy + h / 2 - (r - 0.5) * cell
						P(m, prefix .. gi .. "_" .. r .. "_" .. c, w, cell * 1.02, 0.03, x, y, d, color)
						c = c2
					end
					c += 1
				end
			end
		end
	end
end

-- Five-point star from two thin bars + a vertical bar (reads as a star at a glance, plus a gold disc behind)
local function star(m, name, x, y, d, s, color)
	P(m, name .. "A", s, s * 0.38, 0.02, x, y, d, color, nil, { rot = CFrame.Angles(0, 0, math.rad(90)) })
	P(m, name .. "B", s, s * 0.38, 0.02, x, y + s * 0.08, d + 0.005, color, nil, { rot = CFrame.Angles(0, 0, math.rad(30)) })
	P(m, name .. "C", s, s * 0.38, 0.02, x, y + s * 0.08, d + 0.01, color, nil, { rot = CFrame.Angles(0, 0, math.rad(150)) })
end

local function courtShoe(m, tag, x, y, d, yaw, c)
	local rot = CFrame.Angles(0, math.rad(yaw or 0), 0)
	P(m, tag .. "Upper", 0.42, 0.32, 0.95, x, y + 0.2, d, c or "#F2F2F2", nil, { rot = rot })
	P(m, tag .. "Sole", 0.46, 0.08, 0.98, x, y + 0.04, d, "#1F4E9C", nil, { rot = rot })
	P(m, tag .. "Toe", 0.4, 0.18, 0.3, x, y + 0.13, d, c or "#F2F2F2", nil, { rot = rot * CFrame.new(0, 0, 0.4) })
end

-- Mason VB cubby lockers, matched to Gabe's photos (qa/locker-gap-spec.md sections 1D and 3.2).
-- Each unit, bottom to top: shoe shelf (~0.5) | open hanging bay with chrome rod (~4.0) + hangers |
-- arched header valance (~4.1-4.5) with the dark-green nameplate "SURNAME #N" + GM mark |
-- hinged honey-wood cabinet door (~4.6-6.4) with engraved "MASON VOLLEYBALL" + chrome bar pull |
-- open top shelf (~6.5) with MASON boxes | shoes + foam roller on top.
-- Optional e.endPanel = "left" | "right" | "both" | true -> honey-wood end panel(s) printed in green:
-- "AVCA/SPORTS IMPORTS NATIONAL PLAYER OF THE WEEK" and "EIVA HALL OF FAME".
function B.CubbyLockers(m, e)
	local names = e.names or { { 0, "PLAYER" } }
	local n = #names
	-- Size options (all optional):
	--   e.scale                              uniform multiplier (default 1)
	--   e.cubbyWidth  (alias e.lw) or e.cellWidth   studs per cubby column
	--   e.cubbyHeight (alias e.h)            overall cubby height
	--   e.cubbyDepth  (alias e.d)            cubby depth out from the wall
	-- Defaults (photo spec): cell width 2.0, height 7.0, depth 1.7.
	-- Width: explicit cubbyWidth/lw/cellWidth, else 2.0 * scale.
	-- Height/depth: explicit override, else default * (lw / 2.0), so they follow the width.
	local DEF_LW, DEF_H, DEF_D = 2.0, 7.0, 1.7
	local scale = e.scale or 1
	local lw = e.cubbyWidth or e.lw or e.cellWidth or (DEF_LW * scale)
	local ratio = lw / DEF_LW
	local h = e.cubbyHeight or e.h or (DEF_H * ratio)
	local d = e.cubbyDepth or e.d or (DEF_D * ratio)
	local sx, sy, sz = lw / DEF_LW, h / DEF_H, d / DEF_D
	local sp = math.min(sx, sy, sz) -- small props (shoes, gear) scale uniformly so they keep their shape
	local scaled = not (sx == 1 and sy == 1 and sz == 1)
	local w = n * lw
	local WOOD = "#C4A06E" -- honey wood RGB 196,160,110 (photos)
	local WOOD_DARK = "#A8854F"
	local WOOD_EDGE = "#B08D58"
	local CHROME = "#C9CDD1"
	local ENGRAVED = "#785F3C" -- MASON VOLLEYBALL logo, engraved look RGB 120,95,60
	local PLATE = e.plateBg or GREEN -- dark green RGB 0,82,57
	local DIVT = 0.1 * sx -- divider thickness
	local innerW = lw - DIVT -- clear width between dividers
	local front = d - 0.17 * sz -- carcass front; cabinet panel/pull occupy front..d
	local function shoe(tag, x, y, dd, yaw, c)
		local rot = CFrame.Angles(0, math.rad(yaw or 0), 0)
		P(m, tag .. "Upper", 0.42 * sp, 0.32 * sp, 0.95 * sp, x, y + 0.2 * sp, dd, c or "#F2F2F2", nil, { rot = rot })
		P(m, tag .. "Sole", 0.46 * sp, 0.08 * sp, 0.98 * sp, x, y + 0.04 * sp, dd, "#1F4E9C", nil, { rot = rot })
		P(m, tag .. "Toe", 0.4 * sp, 0.18 * sp, 0.3 * sp, x, y + 0.13 * sp, dd, c or "#F2F2F2", nil, { rot = rot * CFrame.new(0, 0, 0.4 * sp) })
	end
	local function surname(full)
		local s = string.upper(tostring(full or "PLAYER"))
		return s:match("(%S+)%s*$") or s
	end

	-- carcass
	P(m, "Back", w, h, 0.08 * sz, 0, h / 2, 0.04 * sz, WOOD_DARK, Mat.Wood, { solid = true })
	P(m, "Base", w, 0.3 * sy, d, 0, 0.15 * sy, d / 2, WOOD_DARK, Mat.Wood, { solid = true })
	P(m, "Top", w, 0.15 * sy, d, 0, h - 0.075 * sy, d / 2, WOOD, Mat.Wood)
	for i = 0, n do
		local dx = -w / 2 + i * lw
		if i == 0 then dx += DIVT / 2 elseif i == n then dx -= DIVT / 2 end
		P(m, "Divider" .. i, DIVT, h, d, dx, h / 2, d / 2, WOOD, Mat.Wood, { solid = true })
	end

	for i, pl in ipairs(names) do
		local x = -w / 2 + (i - 0.5) * lw
		local green = (i + (e.colorShift or 0)) % 2 == 1
		local jc, nc = green and GREEN or GOLD, green and GOLD or GREEN

		-- 1. shoe shelf at ~0.5 with court shoes
		P(m, "ShoeShelf" .. i, innerW, 0.08 * sy, d - 0.1 * sz, x, 0.5 * sy, d / 2, WOOD, Mat.Wood)
		shoe("LowShoe" .. i .. "L", x - 0.3 * sx, 0.54 * sy, d / 2 + 0.05 * sz, 85 + 5 * ((i % 3) - 1), i % 3 == 0 and "#1A1A1A" or "#F2F2F2")
		shoe("LowShoe" .. i .. "R", x + 0.3 * sx, 0.54 * sy, d / 2 - 0.05 * sz, 95 - 4 * (i % 3), i % 3 == 0 and "#1A1A1A" or "#F2F2F2")

		-- 2. open hanging bay: chrome rod at ~4.0, hangers, green/gold jersey, gear, mesh organizer
		local rodY = 4.0 * sy
		P(m, "Rod" .. i, innerW, 0.06 * sp, 0.06 * sp, x, rodY, 0.55 * sz, CHROME, Mat.Metal, { shape = CYL, refl = 0.2 })
		for k, hx in ipairs({ -0.5, 0, 0.5 }) do
			local hxp = x + hx * sx
			P(m, "HangerHook" .. i .. "_" .. k, 0.03 * sp, 0.18 * sy, 0.03 * sp, hxp, rodY - 0.08 * sy, 0.55 * sz, CHROME, Mat.Metal)
			P(m, "HangerBar" .. i .. "_" .. k, 0.8 * sx, 0.03 * sy, 0.04 * sz, hxp, rodY - 0.2 * sy, 0.55 * sz, k == 2 and "#E8E4DA" or CHROME, Mat.SmoothPlastic)
		end
		P(m, "JerseyShoulder" .. i, math.min(0.7 * sx, innerW - 0.6 * sx), 0.25 * sy, 0.08 * sz, x, rodY - 0.3 * sy, 0.6 * sz, jc, Mat.Fabric)
		local jersey = P(m, "Jersey" .. i, math.min(1.1 * sx, innerW - 0.5 * sx), 1.6 * sy, 0.08 * sz, x, rodY - 1.05 * sy, 0.6 * sz, jc, Mat.Fabric)
		T(jersey, tostring(pl[1]), { color = nc, font = Enum.Font.SourceSansBold })
		if i % 3 == 2 then
			local ox = x + innerW / 2 - 0.28 * sx
			P(m, "Organizer" .. i, 0.45 * sx, 2.2 * sy, 0.06 * sz, ox, rodY - 1.3 * sy, 0.25 * sz, "#2A2A2A", Mat.Fabric, { t = 0.25 })
			for k = 1, 3 do
				P(m, "OrgShoe" .. i .. "_" .. k, 0.38 * sx, 0.28 * sy, 0.3 * sz, ox, rodY - 0.55 * sy - k * 0.5 * sy, 0.4 * sz, k % 2 == 0 and "#F2F2F2" or "#DDDDDD")
			end
		end
		P(m, "GearGreen" .. i, innerW - 0.3 * sx, 0.5 * sy, math.min(1.0 * sz, d - 0.3 * sz), x, 1.05 * sy, d / 2, i % 3 == 0 and GOLD or GREEN, Mat.Fabric, { rot = CFrame.Angles(0, 0.04 * ((i % 3) - 1), 0) })
		if i % 2 == 0 then
			P(m, "GearBag" .. i, math.min(0.9 * sp, innerW - 0.3 * sx), 0.55 * sy, 0.6 * sz, x, 1.55 * sy, d / 2, "#1A1A1A", Mat.Fabric)
		end

		-- 3. arched header valance ~4.1-4.5 with the green nameplate
		local plateH = math.max(0.3, 0.35 * sy)
		local valTop = 4.5 * sy
		local valH = math.max(0.4 * sy, plateH + 0.04 * sy)
		local valBot = valTop - valH
		local valY = (valTop + valBot) / 2
		P(m, "Valance" .. i, innerW, valH, 0.08 * sz, x, valY, front - 0.04 * sz, WOOD, Mat.Wood)
		-- arch: stepped underside, sides hang lower and the centre rises, suggesting the curved valance
		local seg = innerW / 6
		local drops = { 0.1, 0.05, 0, 0, 0.05, 0.1 }
		for k = 1, 6 do
			local drop = drops[k] * sy
			if drop > 0.005 then
				P(m, "ArchStep" .. i .. "_" .. k, seg + 0.002, drop, 0.08 * sz, x - innerW / 2 + (k - 0.5) * seg, valBot - drop / 2, front - 0.04 * sz, WOOD, Mat.Wood)
			end
		end
		local plateW = math.min(1.6 * sx, innerW - 0.1 * sx)
		local plate = P(m, "Nameplate" .. i, plateW, plateH, 0.03 * sz, x, valY, front + 0.015 * sz, PLATE)
		-- Nameplate layout in ONE SurfaceGui on the plate, with strictly separate horizontal regions:
		--   [pad][ GM strip ][gap][ SURNAME #N text region ][pad]
		-- GM strip = 17% of plate width, or 14% when the name text is long (>= 14 chars).
		local nameText = surname(pl[2]) .. " #" .. tostring(pl[1])
		local gmFrac = #nameText >= 14 and 0.14 or 0.17
		local padFrac, gapFrac = 0.02, 0.03
		local gmX0, gmX1 = padFrac, padFrac + gmFrac
		local txX0, txX1 = gmX1 + gapFrac, 1 - padFrac
		local g = Instance.new("SurfaceGui")
		g.Name = "Text"
		g.Face = Enum.NormalId.Front
		g.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
		g.PixelsPerStud = 50
		g.LightInfluence = 1
		g.Brightness = 1
		g.ClipsDescendants = true
		g.Parent = plate
		local gmL = Instance.new("TextLabel")
		gmL.Name = "GM"
		gmL.BackgroundTransparency = 1
		gmL.BorderSizePixel = 0
		gmL.Position = UDim2.fromScale(gmX0, 0.15)
		gmL.Size = UDim2.fromScale(gmX1 - gmX0, 0.7)
		gmL.Text = "GM"
		gmL.TextColor3 = col(GOLD)
		gmL.TextScaled = true
		gmL.Font = Enum.Font.GothamBlack
		gmL.Parent = g
		local gmC = Instance.new("UITextSizeConstraint")
		gmC.MaxTextSize = 40
		gmC.Parent = gmL
		local nameL = Instance.new("TextLabel")
		nameL.Name = "Label"
		nameL.BackgroundTransparency = 1
		nameL.BorderSizePixel = 0
		nameL.Position = UDim2.fromScale(txX0, 0.08)
		nameL.Size = UDim2.fromScale(txX1 - txX0, 0.84)
		nameL.Text = nameText
		nameL.TextColor3 = col("#FFFFFF")
		nameL.TextScaled = true
		nameL.TextWrapped = true
		nameL.Font = Enum.Font.GothamBold
		nameL.Parent = g
		local nameC = Instance.new("UITextSizeConstraint")
		nameC.MaxTextSize = 48
		nameC.Parent = nameL

		-- 4. hinged honey-wood cabinet door ~4.6-6.4 with MASON VOLLEYBALL + chrome bar pull
		local doorBot, doorTop = 4.6 * sy, 6.4 * sy
		local doorW = math.min(1.6 * sx, innerW - 0.12 * sx)
		local doorY = (doorTop + doorBot) / 2
		local cd = P(m, "CabinetPanel" .. i, doorW, doorTop - doorBot, 0.07 * sz, x, doorY, front + 0.035 * sz, WOOD, Mat.Wood)
		T(cd, "MASON\nVOLLEYBALL", { color = ENGRAVED, font = Enum.Font.GothamBlack, pad = 0.2 })
		P(m, "CabinetPanelFrame" .. i, doorW - 0.2 * sx, 0.025 * sy, 0.012 * sz, x, doorTop - 0.12 * sy, front + 0.076 * sz, WOOD_EDGE, Mat.Wood)
		P(m, "CabinetPanelFrameB" .. i, doorW - 0.2 * sx, 0.025 * sy, 0.012 * sz, x, doorBot + 0.12 * sy, front + 0.076 * sz, WOOD_EDGE, Mat.Wood)
		for _, hy in ipairs({ doorBot + 0.25 * sy, doorTop - 0.25 * sy }) do
			P(m, "CabinetHinge" .. i, 0.06 * sx, 0.16 * sy, 0.03 * sz, x + doorW / 2 - 0.02 * sx, hy, front + 0.085 * sz, CHROME, Mat.Metal, { refl = 0.2 })
		end
		local pullX = x - doorW / 2 + 0.12 * sx
		P(m, "CabinetPull" .. i, 0.05 * sp, 0.55 * sy, 0.05 * sp, pullX, doorY, front + 0.15 * sz, CHROME, Mat.Metal, { refl = 0.25 })
		for _, py in ipairs({ doorY - 0.24 * sy, doorY + 0.24 * sy }) do
			P(m, "CabinetPullPost" .. i, 0.04 * sp, 0.04 * sp, 0.08 * sz, pullX, py, front + 0.11 * sz, CHROME, Mat.Metal)
		end
		-- white binder standing beside the cabinet door (photo)
		local gapSide = (innerW - doorW) / 2
		if gapSide >= 0.05 * sx then
			P(m, "Binder" .. i, math.min(0.1 * sx, gapSide * 0.8), 1.1 * sy, 0.9 * sz, x + doorW / 2 + gapSide / 2, doorBot + 0.55 * sy, front - 0.5 * sz, "#F4F4F0")
		end

		-- 5. open top shelf ~6.5 with MASON cardboard boxes
		P(m, "TopShelf" .. i, innerW, 0.08 * sy, d - 0.1 * sz, x, 6.5 * sy, d / 2, WOOD, Mat.Wood)
		local boxH = math.min(0.38 * sy, h - 0.15 * sy - 6.54 * sy)
		if boxH > 0.05 then
			local nb = i % 2 == 0 and 2 or 1
			for k = 1, nb do
				local bx = nb == 1 and x or (x + (k == 1 and -1 or 1) * innerW * 0.25)
				local bw = nb == 1 and math.min(1.2 * sx, innerW - 0.2 * sx) or (innerW * 0.46)
				local box = P(m, "GearBox" .. i .. "_" .. k, bw, boxH, math.min(1.1 * sz, d - 0.25 * sz), bx, 6.54 * sy + boxH / 2, d / 2 + 0.05 * sz, "#C8A678", Mat.Wood)
				T(box, "MASON", { color = GREEN, font = Enum.Font.GothamBlack })
			end
		end

		-- 6. shoes and a foam roller on top of the bank
		local topC = ({ "#F2F2F2", "#1A1A1A", "#F2F2F2", "#E8E4DA" })[(i - 1) % 4 + 1]
		shoe("Top" .. i .. "L", x - 0.3 * sx, h, d / 2 + 0.08 * sz, 80 + 6 * ((i % 3) - 1), topC)
		shoe("Top" .. i .. "R", x + 0.3 * sx, h, d / 2 - 0.08 * sz, 100 - 4 * (i % 3), topC)
		if i % 3 == 0 or (n < 3 and i == n) then
			local rr = 0.2 * sp
			P(m, "TopRoller" .. i, math.min(1.2 * sx, innerW - 0.1 * sx), rr * 2, rr * 2, x, h + rr, 0.3 * sz, "#1C1C1C", RUBBER, { shape = CYL })
		end
	end

	-- optional end panel(s) with the green Player-of-the-Week / EIVA Hall of Fame lists
	local ep = e.endPanel
	if ep then
		local sides = {}
		if ep == "left" or ep == "both" or ep == true then
			table.insert(sides, -1)
		end
		if ep == "right" or ep == "both" or ep == true then
			table.insert(sides, 1)
		end
		local pt = 0.1 * sp
		for _, sgn in ipairs(sides) do
			local tag = sgn < 0 and "L" or "R"
			local px = sgn * (w / 2 + pt / 2)
			local face = sgn < 0 and Enum.NormalId.Left or Enum.NormalId.Right
			P(m, "EndPanel" .. tag, pt, h, d, px, h / 2, d / 2, WOOD, Mat.Wood, { solid = true })
			local up = P(m, "EndPanelTopText" .. tag, pt, h * 0.36, d * 0.9, px, h * 0.76, d / 2, WOOD, Mat.Wood, { t = 1, noShadow = true })
			T(up, "AVCA/SPORTS IMPORTS\nNATIONAL PLAYER\nOF THE WEEK", { color = GREEN, face = face, font = Enum.Font.GothamBlack, pad = 0.04 })
			local lo = P(m, "EndPanelBotText" .. tag, pt, h * 0.3, d * 0.9, px, h * 0.24, d / 2, WOOD, Mat.Wood, { t = 1, noShadow = true })
			T(lo, "EIVA HALL OF FAME", { color = GREEN, face = face, font = Enum.Font.GothamBlack, ya = Enum.TextYAlignment.Top, pad = 0.04 })
		end
	end
end

-- Slate blue-grey steel door look: GM logo + VOLLEYBALL. Used on the door panel itself (SurfaceGui) or as a wall panel.
function B.doorDecalGui(panel, face)
	local g = Instance.new("SurfaceGui")
	g.Name = "RacDetailsDecalGM"
	g.Face = face
	g.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	g.PixelsPerStud = 60
	g.LightInfluence = 1
	local logo = Instance.new("TextLabel")
	logo.BackgroundTransparency = 1
	logo.Size = UDim2.fromScale(0.8, 0.34)
	logo.Position = UDim2.fromScale(0.1, 0.2)
	logo.Text = "GM"
	logo.Font = Enum.Font.GothamBlack
	logo.TextScaled = true
	logo.TextColor3 = Color3.fromHex(GREEN)
	logo.Parent = g
	local sub = Instance.new("TextLabel")
	sub.BackgroundTransparency = 1
	sub.Size = UDim2.fromScale(0.8, 0.1)
	sub.Position = UDim2.fromScale(0.1, 0.56)
	sub.Text = "VOLLEYBALL"
	sub.Font = Enum.Font.GothamBold
	sub.TextScaled = true
	sub.TextColor3 = Color3.new(1, 1, 1)
	sub.Parent = g
	g.Parent = panel
	return g
end

function B.DoorDecalPanel(m, e)
	local w, h, y = e.w or 3.6, e.h or 7.2, (e.h or 7.2) / 2
	local panel = P(m, "SlatePanel", w, h, 0.08, 0, y, 0.06, SLATE, Mat.Metal)
	blockText(m, "GM", 0, y + 1.1, 0.105, 2.5, GOLD, "GMOutline") -- thin gold outline around the green GM
	blockText(m, "GM", 0, y + 1.1, 0.12, 2.3, GREEN, "GM")
	P(m, "VisionWindow", 0.9, 0.45, 0.03, 0, h - 0.9, 0.1, "#1B2228", Mat.Glass)
	P(m, "VisionFrame", 1.05, 0.6, 0.02, 0, h - 0.9, 0.09, "#3E4A55", Mat.Metal)
	P(m, "Closer", 1.2, 0.25, 0.2, 0.3, h - 0.25, 0.16, "#AEB4BA", Mat.Metal)
	P(m, "Latch", 0.12, 0.5, 0.12, w / 2 - 0.35, 3.3, 0.14, CHROME, Mat.Metal)
	local sub = P(m, "VolleyballText", w * 0.8, 0.7, 0.02, 0, y - 0.9, 0.12, SLATE)
	T(sub, "VOLLEYBALL", { color = "#FFFFFF" })
	return panel
end

function B.BruteBin(m, e)
	-- CYL_Y turns the cylinder's X axis vertical, so sx is the HEIGHT and sy/sz the diameter (was swapped: BinBase sank to Y -0.85).
	P(m, "BinBody", 2.4, 2.2, 2.2, 0, 1.45, 0, "#D0261C", nil, { shape = CYL, rot = CYL_Y, solid = true })
	for i, x in ipairs({ -1.15, 1.15 }) do
		P(m, "BinHandle" .. i, 0.25, 0.18, 0.9, x, 2.35, 0, "#B01F17")
	end
	local lbl = P(m, "BinLabel", 1.0, 0.35, 0.01, 0, 1.5, 1.11, "#D0261C")
	T(lbl, "BRUTE", { color = "#F4F4F0", font = Enum.Font.GothamBlack })
	P(m, "BinRim", 0.2, 2.4, 2.4, 0, 2.65, 0, "#A5281B", nil, { shape = CYL, rot = CYL_Y })
	P(m, "BinBase", 0.3, 2.3, 2.3, 0, 0.3, 0, "#8E2218", nil, { shape = CYL, rot = CYL_Y })
	for i, a in ipairs({ 0.6, 2.7, 4.8 }) do
		P(m, "Caster" .. i, 0.18, 0.3, 0.3, math.cos(a) * 0.8, 0.15, math.sin(a) * 0.8, "#222222", nil, { shape = CYL })
	end
	P(m, "Liner", 0.5, 2.3, 2.3, 0, 2.6, 0, "#E8E8E8", Mat.Fabric, { shape = CYL, rot = CYL_Y, t = 0.1 })
end

function B.LaundryCart(m, e)
	local w, d, h = 3.2, 2.0, 3.0
	local wire = "#B0B6BC"
	-- Wall-anchored like CubbyLockers/SinkCounter: d = 0 is the wall, +d goes out into the room.
	-- The cart used to be centred on d = 0, so its back stuck ~1 stud into/behind the wall. Shift it
	-- forward by d/2 so the back sits flush at the wall anchor (d = 0) and the front is at d.
	local off = d / 2
	for i, xz in ipairs({ { -w / 2, -d / 2 }, { w / 2, -d / 2 }, { -w / 2, d / 2 }, { w / 2, d / 2 } }) do
		P(m, "Post" .. i, 0.1, h + 0.3, 0.1, xz[1], 0.2 + (h + 0.3) / 2, xz[2] + off, wire, Mat.Metal, { solid = true })
		P(m, "Wheel" .. i, 0.12, 0.45, 0.45, xz[1], 0.22, xz[2] + off, "#333333", nil, { shape = CYL })
	end
	for k, y in ipairs({ 0.6, 1.6, 3.4 }) do
		P(m, "RailF" .. k, w, 0.07, 0.07, 0, y, -d / 2 + off, wire, Mat.Metal)
		P(m, "RailB" .. k, w, 0.07, 0.07, 0, y, d / 2 + off, wire, Mat.Metal)
		P(m, "RailL" .. k, 0.07, 0.07, d, -w / 2, y, off, wire, Mat.Metal)
		P(m, "RailR" .. k, 0.07, 0.07, d, w / 2, y, off, wire, Mat.Metal)
	end
	for i = 1, 7 do
		P(m, "BarF" .. i, 0.04, h, 0.04, -w / 2 + i * w / 8, 0.5 + h / 2, -d / 2 + off, wire, Mat.Metal)
		P(m, "BarB" .. i, 0.04, h, 0.04, -w / 2 + i * w / 8, 0.5 + h / 2, d / 2 + off, wire, Mat.Metal)
	end
	for i = 1, 4 do
		P(m, "BarL" .. i, 0.04, h, 0.04, -w / 2, 0.5 + h / 2, -d / 2 + i * d / 5 + off, wire, Mat.Metal)
		P(m, "BarR" .. i, 0.04, h, 0.04, w / 2, 0.5 + h / 2, -d / 2 + i * d / 5 + off, wire, Mat.Metal)
	end
	P(m, "CartFloor", w - 0.1, 0.05, d - 0.1, 0, 0.55, off, wire, Mat.Metal)
	P(m, "LaundryGreen", 1.6, 0.8, 1.4, -0.5, 1.1, off, GREEN, Mat.Fabric, { rot = CFrame.Angles(0, 0.3, 0) })
	P(m, "LaundryGold", 1.3, 0.6, 1.2, 0.7, 1.0, 0.1 + off, GOLD, Mat.Fabric, { rot = CFrame.Angles(0, -0.4, 0) })
	P(m, "LaundryWhite", 1.2, 0.5, 1.0, 0.1, 1.6, -0.2 + off, "#F4F4F0", Mat.Fabric, { rot = CFrame.Angles(0, 0.8, 0) })
	P(m, "Handle", w + 0.1, 0.1, 0.1, 0, 3.7, d / 2 + 0.1 + off, wire, Mat.Metal)
end

function B.BarStool(m, e)
	P(m, "Seat", 0.3, 1.4, 1.4, 0, 2.45, 0, HONEY, Mat.Wood, { shape = CYL, rot = CYL_Y, solid = true })
	for i, a in ipairs({ 0.5, 2.6, 4.7 }) do
		P(m, "Leg" .. i, 0.14, 2.4, 0.14, math.cos(a) * 0.45, 1.2, math.sin(a) * 0.45, HONEY_DARK, Mat.Wood, { rot = CFrame.Angles(math.sin(a) * 0.12, 0, -math.cos(a) * 0.12) })
	end
	P(m, "SeatRim", 0.12, 1.5, 1.5, 0, 2.3, 0, HONEY_DARK, Mat.Wood, { shape = CYL, rot = CYL_Y })
	for i = 1, 8 do
		local a1, a2 = (i - 1) * math.pi / 4, i * math.pi / 4
		local r = 0.62
		local x1, z1, x2, z2 = math.cos(a1) * r, math.sin(a1) * r, math.cos(a2) * r, math.sin(a2) * r
		local seg = P(m, "FootRing" .. i, 0.07, 0.07, math.sqrt((x2 - x1) ^ 2 + (z2 - z1) ^ 2) + 0.02, 0, 0.8, 0, HONEY_DARK, Mat.Wood)
		seg.CFrame = CFrame.lookAt(Vector3.new((x1 + x2) / 2, 0.8, -(z1 + z2) / 2), Vector3.new(x2, 0.8, -z2))
	end
end

function B.FoldingChair(m, e)
	P(m, "Seat", 1.5, 0.1, 1.4, 0, 1.6, 0, "#151515")
	P(m, "Back", 1.5, 1.2, 0.1, 0, 2.9, -0.65, "#151515", nil, { rot = CFrame.Angles(math.rad(-6), 0, 0) })
	for i, x in ipairs({ -0.7, 0.7 }) do
		P(m, "LegA" .. i, 0.08, 3.4, 0.08, x, 1.7, 0, "#222222", Mat.Metal, { rot = CFrame.Angles(math.rad(12), 0, 0) })
		P(m, "LegB" .. i, 0.08, 1.7, 0.08, x, 0.85, 0.1, "#222222", Mat.Metal, { rot = CFrame.Angles(math.rad(-14), 0, 0) })
	end
end

function B.MetalStool(m, e)
	P(m, "Seat", 0.15, 1.2, 1.2, 0, 1.75, 0, "#9AA0A6", Mat.Metal, { shape = CYL, rot = CYL_Y })
	for i, a in ipairs({ 0.4, 2.5, 4.6 }) do
		P(m, "Leg" .. i, 0.1, 1.75, 0.1, math.cos(a) * 0.45, 0.87, math.sin(a) * 0.45, "#8A9096", Mat.Metal)
	end
end

function B.MoltenBall(m, e)
	local s = e.size or 0.95
	P(m, "BallWhite", s, s, s, 0, s / 2, 0, "#F4F4F4", nil, { shape = BALL })
	P(m, "BandRed", s * 0.25, s * 1.01, s * 1.01, 0, s / 2, 0, "#C8102E", nil, { shape = CYL, rot = CFrame.Angles(0, 0, math.rad(20)) })
	P(m, "BandBlue", s * 0.18, s * 1.015, s * 1.015, 0, s / 2, 0, "#1F3F8F", nil, { shape = CYL, rot = CFrame.Angles(0, 0, math.rad(-35)) })
	local lab = P(m, "MoltenMark", 0.01, 0.2, 0.45, s * 0.42, s * 0.62, 0.2, "#F4F4F4", nil, { t = 1 })
	T(lab, "MOLTEN", { color = "#111111", font = Enum.Font.SourceSansBold })
	lab.Transparency = 1
end

function B.FloorShoes(m, e)
	courtShoe(m, "A", -0.3, 0, 0, e.yawA or 10, e.color or "#F2F2F2")
	courtShoe(m, "B", 0.35, 0, 0.15, e.yawB or -25, e.color or "#F2F2F2")
end

function B.SinkCounter(m, e)
	local w, d = e.w or 6, 2.2
	P(m, "Counter", w, 0.3, d, 0, 2.9, d / 2, "#E6DCC4", Mat.Marble, { solid = true })
	P(m, "CounterFront", w, 0.5, 0.15, 0, 2.55, d - 0.05, "#E6DCC4", Mat.Marble)
	P(m, "Basin", 1.8, 0.25, 1.3, 0, 2.85, d / 2 + 0.1, "#F8F8F6")
	P(m, "Faucet", 0.12, 0.7, 0.12, 0, 3.4, 0.35, CHROME, Mat.Metal)
	P(m, "Spout", 0.1, 0.1, 0.5, 0, 3.7, 0.6, CHROME, Mat.Metal)
	P(m, "FaucetHandle", 0.5, 0.08, 0.08, 0, 3.55, 0.35, CHROME, Mat.Metal)
	P(m, "PaperUnderPipe", 0.3, 0.3, 0.3, 0, 0.7, d / 2, CHROME, Mat.Metal, { shape = CYL, rot = CYL_Y })
	P(m, "DrainPipe", 0.25, 1.6, 0.25, 0, 1.6, d / 2, CHROME, Mat.Metal)
	-- black wall paper-towel dispenser
	P(m, "PaperTowelDispenser", 1.3, 1.7, 0.8, w / 2 - 0.9, 5.6, 0.4, "#141414")
	P(m, "PaperTowel", 1.0, 0.35, 0.02, w / 2 - 0.9, 4.7, 0.6, "#F4F4F0")
	-- framed photo
	P(m, "PhotoFrame", 1.6, 2.1, 0.1, -w / 2 + 1.0, 6.0, 0.05, "#1A1A1A")
	local ph = P(m, "Photo", 1.3, 1.8, 0.02, -w / 2 + 1.0, 6.0, 0.11, "#D9CBB0")
	T(ph, "MASON\nVOLLEYBALL\nTEAM", { color = GREEN, font = Enum.Font.Garamond })
end

function B.MasonFlag(m, e)
	local w, h, y = e.w or 4.5, e.h or 3, e.y or 7.5
	P(m, "FlagPole", 0.1, 0.1, 0.6, -w / 2 - 0.1, y + h / 2, 0.3, CHROME, Mat.Metal)
	local f = P(m, "Flag", w, h, 0.05, 0, y, 0.5, GREEN, Mat.Fabric)
	P(m, "FlagStripe", w, 0.35, 0.02, 0, y - h / 2 + 0.4, 0.53, GOLD, Mat.Fabric)
	T(f, "MASON\nVOLLEYBALL", { color = GOLD, font = Enum.Font.GothamBlack })
end

function B.ToiletPartition(m, e)
	local L, h = e.l or 6, 6.6
	P(m, "Partition", 0.15, h - 1.0, L, 0, 1.0 + (h - 1.0) / 2, 0, GREY_PART, Mat.Metal, { solid = true })
	P(m, "StallPanel", 0.12, h - 1.2, 2.4, 0.0, 1.0 + (h - 1.2) / 2, L / 2 - 1.3, "#A6AAAF", Mat.Metal)
	P(m, "HeadRail", 0.2, 0.2, L, 0, h, 0, "#7F8489", Mat.Metal)
	-- green "AM I HYDRATED?" chart
	local side = e.posterSide == "left" and -1 or 1
	P(m, "PosterBorder", 0.02, 2.75, 1.95, 0.075 + (side < 0 and -0.06 or 0.06), 4.6, L * 0.2, "#F4F4F0")
	local p = P(m, "HydrationPoster", 0.03, 2.6, 1.8, 0.1, 4.6, L * 0.2, "#0E4D2E")
	local shades = { "#F6F6D8", "#F1EFB0", "#E9E07A", "#DCC53E", "#C9A21E", "#9C6B14", "#6E4410" }
	for i, c in ipairs(shades) do
		P(m, "Swatch" .. i, 0.02, 0.24, 0.4, 0.13, 5.35 - (i - 1) * 0.28, L * 0.2 - 0.55, c)
	end
	local title = P(m, "PosterTitle", 0.02, 0.4, 1.7, 0.13, 5.72, L * 0.2, "#0E4D2E")
	T(title, "AM I HYDRATED?\nUrine Color Chart", { color = "#FFFFFF", face = Enum.NormalId.Right })
	for _, side in ipairs({ "Right", "Left" }) do
		if (side == "Right") == (e.posterSide ~= "left") then
			p.Transparency = 0
		end
	end
end

function B.Urinal(m, e)
	P(m, "UrinalBody", 1.4, 2.2, 1.0, 0, 2.3, 0.5, "#F4F4F2", nil, { solid = true })
	P(m, "UrinalLip", 1.5, 0.25, 1.1, 0, 1.3, 0.55, "#EDEDEB")
	P(m, "FlushPipe", 0.15, 1.6, 0.15, 0, 4.2, 0.2, CHROME, Mat.Metal)
	P(m, "FlushValve", 0.45, 0.6, 0.45, 0, 3.8, 0.3, CHROME, Mat.Metal)
	P(m, "FlushHandle", 0.08, 0.08, 0.5, 0.35, 3.9, 0.45, CHROME, Mat.Metal)
	P(m, "AccessPanel", 1.2, 1.2, 0.05, 0, 6.3, 0.03, "#C4C8CB", Mat.Metal)
	P(m, "AccessPanelInset", 1.0, 1.0, 0.02, 0, 6.3, 0.06, "#B4B8BB", Mat.Metal)
end

-- Mason Volleyball shower curtain: white with green and gold stripes, gold star, MASON VOLLEYBALL text.
function B.VBShowerCurtain(m, e)
	local w = e.w or 4
	local d = e.d or 3.2
	local h = 6.0
	P(m, "CurtainRod", w + 0.2, 0.08, 0.08, 0, 7.0, d, CHROME, Mat.Metal)
	local open = e.open or 0.35 -- fraction bunched to one side
	local cw = w * (1 - open)
	local n = 6
	for i = 1, n do
		local x = -w / 2 + (i - 0.5) * (cw / n)
		local off = (i % 2 == 0) and 0.1 or -0.08
		P(m, "Curtain" .. i, cw / n + 0.04, h, 0.04, x, 3.9, d + off, "#F7F7F4", Mat.Fabric)
	end
	local cx = -w / 2 + cw / 2
	P(m, "StripeGreen1", cw, 0.5, 0.02, cx, 2.4, d + 0.13, GREEN, Mat.Fabric)
	P(m, "StripeGold1", cw, 0.25, 0.02, cx, 2.85, d + 0.135, GOLD, Mat.Fabric)
	P(m, "StripeGold2", cw, 0.25, 0.02, cx, 1.95, d + 0.135, GOLD, Mat.Fabric)
	P(m, "StripeGreen2", cw, 0.35, 0.02, cx, 1.3, d + 0.13, GREEN, Mat.Fabric)
	star(m, "Star", cx, 5.2, d + 0.13, 0.9, GOLD)
	local txt = P(m, "CurtainText", cw * 0.9, 0.6, 0.01, cx, 3.7, d + 0.14, "#F7F7F4")
	T(txt, "MASON VOLLEYBALL", { color = GREEN, font = Enum.Font.GothamBlack })
	P(m, "CurtainBunch", 0.45, h, 0.4, w / 2 - 0.3, 3.9, d, "#F7F7F4", Mat.Fabric)
	if e.fixtures ~= false then
		-- handheld shower hose, black soap dispenser, stainless grab bar, corner seat
		P(m, "SlideBar", 0.08, 2.6, 0.08, 1.1, 5.0, 0.2, CHROME, Mat.Metal)
		P(m, "HandShower", 0.25, 0.6, 0.25, 1.1, 5.9, 0.35, CHROME, Mat.Metal, { rot = CFrame.Angles(math.rad(30), 0, 0) })
		P(m, "Hose", 0.06, 2.6, 0.06, 1.25, 4.4, 0.45, "#B8BCC0", nil, { rot = CFrame.Angles(0.05, 0, 0.08) })
		P(m, "BlackSoap", 0.6, 0.9, 0.4, -1.2, 4.6, 0.2, "#141414")
		P(m, "GrabBar", 2.4, 0.12, 0.12, 0, 3.2, 0.35, CHROME, Mat.Metal)
		for i, x in ipairs({ -1.1, 1.1 }) do
			P(m, "GrabMount" .. i, 0.12, 0.12, 0.35, x, 3.2, 0.17, CHROME, Mat.Metal)
		end
		local seat = P(m, "CornerSeat", 1.5, 0.2, 1.5, -w / 2 + 0.8, 1.6, 0.8, "#F4F4F2")
		seat.CFrame = CFrame.new(-w / 2 + 0.8, 1.6, -0.8) * CFrame.Angles(0, math.rad(45), 0)
	end
end

----------------------------------------------------------------------------
-- RAC Gym (photos)
----------------------------------------------------------------------------
function B.VBCourt(m, e)
	local L, W = e.length or 60, e.width or 30
	local lift = e.lift or 0.03
	local function fl(p)
		p:SetAttribute("RacFlooring", true)
		return p
	end
	-- maple floor tint over the volleyball area surround is left to the map; paint the green court
	fl(P(m, "GreenCourt", W + 8, 0.03, L + 8, 0, lift, 0, GREEN, nil, { noShadow = true }))
	local t = 0.18
	local function line(name, sx, sz, x, z)
		fl(P(m, name, sx, 0.03, sz, x, lift + 0.01, -z, "#FFFFFF", nil, { noShadow = true }))
	end
	line("Side1", t, L, -W / 2, 0)
	line("Side2", t, L, W / 2, 0)
	line("End1", W, t, 0, -L / 2)
	line("End2", W, t, 0, L / 2)
	line("Center", W, t, 0, 0)
	line("Attack1", W, t, 0, -10)
	line("Attack2", W, t, 0, 10)
	-- centre GM logo (gold outline disc, green field, gold GM) and PATRIOTS along a sideline
	fl(P(m, "LogoGold", 0.03, 11, 11, 0, lift + 0.012, 0, GOLD, nil, { shape = CYL, rot = CYL_Y, noShadow = true }))
	fl(P(m, "LogoGreen", 0.03, 9.6, 9.6, 0, lift + 0.016, 0, GREEN, nil, { shape = CYL, rot = CYL_Y, noShadow = true }))
	local logo = fl(P(m, "LogoGM", 6, 0.02, 6, 0, lift + 0.022, 0, GREEN, nil, { noShadow = true, t = 1 }))
	T(logo, "GM", { face = Enum.NormalId.Top, color = GOLD, font = Enum.Font.GothamBlack })
	-- white basketball lines on the maple around the green volleyball area
	if e.basketball ~= false then
		local BL, BW = e.bbLength or 84, e.bbWidth or 46
		local lt = 0.2
		local function bl(name, sx, sz, x, z)
			fl(P(m, name, sx, 0.03, sz, x, lift + 0.004, -z, "#FFFFFF", nil, { noShadow = true }))
		end
		bl("BB_Side1", lt, BL, -BW / 2, 0)
		bl("BB_Side2", lt, BL, BW / 2, 0)
		bl("BB_End1", BW, lt, 0, -BL / 2)
		bl("BB_End2", BW, lt, 0, BL / 2)
		bl("BB_Half", BW, lt, 0, 0)
		local function ring(name, r, x, z, thick)
			local seg = 40
			for i = 0, seg - 1 do
				local a = i / seg * math.pi * 2
				local px, pz = x + math.cos(a) * r, z + math.sin(a) * r
				local p = P(m, name .. i, 2 * math.pi * r / seg + 0.05, 0.03, thick or lt, px, lift + 0.004, -pz, "#FFFFFF", nil, { noShadow = true, rot = CFrame.Angles(0, -a, 0) })
				p:SetAttribute("RacFlooring", true)
			end
		end
		ring("BB_Center", 6, 0, 0)
		for _, s in ipairs({ -1, 1 }) do
			local ez = s * BL / 2
			-- key / free-throw lane and circle
			bl("BB_LaneA" .. s, lt, 17, -6, ez - s * 8.5)
			bl("BB_LaneB" .. s, lt, 17, 6, ez - s * 8.5)
			bl("BB_FTLine" .. s, 12, lt, 0, ez - s * 17)
			ring("BB_FTCircle" .. s, 6, 0, ez - s * 17)
			-- three-point arc (approximate) + straight corners
			local seg = 28
			for i = 0, seg - 1 do
				local a = math.pi * (i + 0.5) / seg
				local px, pz = math.cos(a) * 21, ez - s * (4 + math.sin(a) * 21)
				local p = P(m, "BB_Three" .. s .. "_" .. i, 2.4, 0.03, lt, px, lift + 0.004, -pz, "#FFFFFF", nil, { noShadow = true, rot = CFrame.Angles(0, s * a, 0) })
				p:SetAttribute("RacFlooring", true)
			end
			bl("BB_CornerA" .. s, lt, 4.5, -21, ez - s * 2.25)
			bl("BB_CornerB" .. s, lt, 4.5, 21, ez - s * 2.25)
		end
	end
	local pat = fl(P(m, "Patriots", 3.2, 0.02, 22, W / 2 + 2.2, lift + 0.022, 0, GREEN, nil, { noShadow = true, t = 1 }))
	T(pat, "PATRIOTS", { face = Enum.NormalId.Top, color = GOLD, font = Enum.Font.GothamBlack, rotation = 90 })
end

function B.VBNetPhoto(m, e)
	local L = e.length or 36
	local cw = (e.courtWidth or 30) / 2 + 1.5
	-- posts just outside the sidelines: green padded Mason post one side, red pad on the other
	P(m, "PostGreen", 0.4, 8.8, 0.4, 0, 4.4, -cw, "#9A9A9A", Mat.Metal, { solid = true })
	P(m, "PadGreen", 0.9, 5.5, 0.9, 0, 2.75, -cw, GREEN, Mat.Fabric)
	local pg = P(m, "PadGreenText", 0.92, 2.0, 0.92, 0, 3.2, -cw, GREEN, nil, { t = 1 })
	T(pg, "MASON", { color = GOLD, rotation = 90 })
	P(m, "PostRed", 0.4, 8.8, 0.4, 0, 4.4, cw, "#9A9A9A", Mat.Metal, { solid = true })
	P(m, "PadRed", 0.9, 5.5, 0.9, 0, 2.75, cw, "#B0202A", Mat.Fabric)
	P(m, "Net", 0.06, 3.3, 2 * cw - 0.4, 0, 6.35, 0, "#1A1A1A", Mat.Fabric, { t = 0.45 })
	P(m, "NetTape", 0.08, 0.28, 2 * cw - 0.4, 0, 7.95, 0, "#FFFFFF", Mat.Fabric)
	P(m, "NetBottom", 0.08, 0.12, 2 * cw - 0.4, 0, 4.75, 0, "#FFFFFF", Mat.Fabric)
	for i, z in ipairs({ -(e.courtWidth or 30) / 2, (e.courtWidth or 30) / 2 }) do
		for k = 0, 5 do
			P(m, "Antenna" .. i .. "_" .. k, 0.07, 0.45, 0.07, 0, 8.2 + k * 0.45, z, k % 2 == 0 and "#D0202A" or "#FFFFFF")
		end
	end
end

function B.Bleachers(m, e)
	local w, rows = e.w or 40, e.rows or 10
	local rise, run = 0.75, 0.8
	for r = 1, rows do
		local d = (r - 0.5) * run
		local y = r * rise
		P(m, "Step" .. r, w, 0.12, run, 0, y - rise + 0.06, d, "#8C9196", Mat.Metal, { solid = r == 1 })
		P(m, "Bench" .. r, w - 0.2, 0.18, 0.55, 0, y + 0.1, d + 0.05, "#0E4A36", Mat.SmoothPlastic)
		P(m, "Riser" .. r, w, rise, 0.08, 0, y - rise / 2, d - run / 2, "#1B5E45", nil)
	end
	local depth = rows * run
	local top = rows * rise
	-- gold panels at the aisle ends
	for i, x in ipairs({ -w / 2 + 1.2, w / 2 - 1.2, 0 }) do
		for r = 1, rows do
			P(m, "GoldPanel" .. i .. "_" .. r, 2.2, rise - 0.05, 0.06, x, (r - 0.5) * rise, (r - 1) * run + 0.02, GOLD, nil)
		end
	end
	-- black curved handrails along the aisles
	for i, x in ipairs({ -w / 2 + 1.2, w / 2 - 1.2, 0 }) do
		P(m, "Rail" .. i, 0.12, 0.12, depth + 1.2, x, top / 2 + 3.0, depth / 2, "#111111", Mat.Metal, { rot = CFrame.Angles(math.atan2(top, depth), 0, 0) })
		for k = 0, 3 do
			local dd = k * depth / 3
			P(m, "RailPost" .. i .. "_" .. k, 0.1, 3.0, 0.1, x, (dd / depth) * top + 1.5, dd, "#111111", Mat.Metal)
		end
	end
	P(m, "BleacherBlock", w, top, 0.3, 0, top / 2, depth, "#1B5E45", nil, { solid = true })
end

function B.Bins(m, e)
	P(m, "RecycleBin", 1.6, 2.6, 1.6, -1.0, 1.3, 0.85, "#1F5FBF", nil, { solid = true })
	local rl = P(m, "RecycleLabel", 1.2, 0.6, 0.02, -1.0, 1.8, 1.66, "#1F5FBF")
	T(rl, "RECYCLE", { color = "#FFFFFF" })
	P(m, "TrashBin", 1.6, 2.4, 1.6, 1.0, 1.2, 0.85, "#8A8F94", nil, { solid = true })
	P(m, "TrashLiner", 1.7, 0.4, 1.7, 1.0, 2.3, 0.85, "#E8E8E8", Mat.Fabric, { t = 0.1 })
end

function B.CameraDome(m, e)
	local y = e.y or 9
	P(m, "CamBase", 0.2, 0.7, 0.7, 0, y, 0.1, "#E8E8E8", nil, { shape = CYL, rot = CYL_Z })
	P(m, "CamDome", 0.5, 0.55, 0.55, 0, y - 0.1, 0.3, "#202428", Mat.Glass, { shape = BALL, t = 0.2 })
end

function B.GreenScoreboard(m, e)
	local w, h, y = e.w or 12, e.h or 4, e.y or 16
	P(m, "SBBox", w, h, 0.6, 0, y, 0.3, "#0B2A20")
	local f = P(m, "SBFace", w - 0.3, h - 0.3, 0.02, 0, y, 0.61, "#061A13")
	T(f, "<b>HOME</b>        <b>GUEST</b>\n" .. (e.score or "00 : 00") .. "\nPERIOD  " .. (e.period or "1"), {
		rich = true, brightness = e.brightness or 0.3, color = "#E8B23A", font = Enum.Font.Arcade, -- no glow: dark-audit
	})
end

function B.ExitSign(m, e)
	local y = e.y or 9.5
	local s = P(m, "ExitSign", 2.2, 0.9, 0.15, 0, y, 0.1, "#1A1A1A")
	T(s, "EXIT", { glow = true, brightness = e.brightness or 0.35, color = "#FF3B30", font = Enum.Font.GothamBlack })
end

function B.HangingHoop(m, e)
	local y = e.y or 17
	P(m, "HoopArm", 0.4, 5, 0.4, 0, y + 3, 0, "#1C1C1C", Mat.Metal, { rot = CFrame.Angles(math.rad(20), 0, 0) })
	P(m, "Backboard", 6, 3.5, 0.15, 0, y, e.hoopReach or 6, "#E8EEF2", Mat.Glass, { t = 0.35 })
	P(m, "BackboardFrame", 6.1, 0.15, 0.2, 0, y + 1.75, e.hoopReach or 6, "#222222", Mat.Metal)
	P(m, "Target", 2, 1.4, 0.02, 0, y - 0.6, (e.hoopReach or 6) + 0.1, "#E8EEF2", nil, { t = 1 })
	P(m, "Rim", 0.08, 1.5, 1.5, 0, y - 1.3, (e.hoopReach or 6) + 0.8, ORANGE, Mat.Metal, { shape = CYL, rot = CYL_Y })
end

function B.Speakers(m, e)
	local y = e.y or 20
	for i, off in ipairs({ { -1.2, 0 }, { 1.2, 0 }, { 0, -1.2 }, { 0, 1.2 } }) do
		P(m, "Speaker" .. i, 1.6, 1.6, 1.8, off[1], y, off[2] + 1, "#0E0E0E", nil, { rot = CFrame.Angles(math.rad(-20), math.atan2(off[1], 1), 0) })
	end
	P(m, "SpeakerHang", 0.2, 4, 0.2, 0, y + 2.8, 0, "#333333", Mat.Metal)
end

function B.RolledCurtain(m, e)
	local w = e.w or 60
	local y = e.y or 22
	P(m, "RolledDivider", w, 2.2, 2.2, 0, y, 1.2, "#0C0C0C", Mat.Fabric, { shape = CYL })
	for i, x in ipairs({ -w / 2 + 1, 0, w / 2 - 1 }) do
		P(m, "CurtainHanger" .. i, 0.15, 3, 0.15, x, y + 2.2, 1.2, "#333333", Mat.Metal)
	end
end


-- Dressing around an existing glass-panel double door set in the green padding:
-- green padded side panels and header, EXIT sign above, faint red glow.
function B.GymDoorDressing(m, e)
	local w = e.w or 7
	P(m, "PadLeft", 1.6, 6.2, 0.35, -w / 2 - 0.8, 3.1, 0.2, "#0B3A2C", Mat.Fabric)
	P(m, "PadRight", 1.6, 6.2, 0.35, w / 2 + 0.8, 3.1, 0.2, "#0B3A2C", Mat.Fabric)
	P(m, "PadHeader", w + 3.2, 1.2, 0.35, 0, 7.6, 0.2, "#0B3A2C", Mat.Fabric)
	local s = P(m, "ExitSign", 2.2, 0.9, 0.15, 0, 8.9, 0.3, "#1A1A1A")
	T(s, "EXIT", { glow = false, brightness = e.brightness or 0.35, color = "#FF3B30", font = Enum.Font.GothamBlack })
end

----------------------------------------------------------------------------
-- Round 3: locker room doors + photo-5 props.
-- Darkness rule: no lights, no Neon, every SurfaceGui LightInfluence = 1 (nothing visible without the flashlight).
----------------------------------------------------------------------------
local function litGui(part, face, pps)
	local g = Instance.new("SurfaceGui")
	g.Name = "Text"
	g.Face = face or Enum.NormalId.Front
	g.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	g.PixelsPerStud = pps or 50
	g.LightInfluence = 1
	g.Brightness = 1
	g.AlwaysOnTop = false
	g.ClipsDescendants = true
	g.Parent = part
	return g
end

local function litLabel(g, text, x, y, w, h, color, font, xa, maxSize)
	local l = Instance.new("TextLabel")
	l.Name = "Label"
	l.BackgroundTransparency = 1
	l.BorderSizePixel = 0
	l.Position = UDim2.fromScale(x, y)
	l.Size = UDim2.fromScale(w, h)
	l.Text = text
	l.TextColor3 = col(color)
	l.TextScaled = true
	l.TextWrapped = false
	l.Font = font or Enum.Font.GothamBold
	l.TextXAlignment = xa or Enum.TextXAlignment.Center
	if maxSize then
		local c = Instance.new("UITextSizeConstraint")
		c.MaxTextSize = maxSize
		c.Parent = l
	end
	l.Parent = g
	return l
end

-- A part that rides on a swinging door leaf: unanchored, massless, non-colliding, welded to the leaf,
-- so it follows when Doors.server.lua tweens the (anchored) leaf's CFrame.
local function onLeaf(leaf, p)
	p.Anchored = false
	p.Massless = true
	p.CanCollide = false
	p.CanQuery = false
	local wc = Instance.new("WeldConstraint")
	wc.Name = "LeafWeld"
	wc.Part0 = leaf
	wc.Part1 = p
	wc.Parent = p
	return p
end

-- Hinged steel locker room door that works with ServerScriptService.JayServer.Doors (Doors.server.lua).
-- Anchor: origin = floor (y = 0) at the centre of the doorway, x = along the wall, d = 0 = the wall's
-- centre plane (where the leaf sits when closed). +d = INSIDE the locker room, -d = the hallway (outside).
-- In init.server.lua terms the model's local -Z (LookVector) points into the room.
-- Doors.server.lua contract: the only BasePart whose name contains "door" is "DoorLeaf" (also the
-- model's PrimaryPart, so a model id containing "Door" resolves to the same leaf). It is Anchored,
-- CanCollide, carries HingeSide = "Left"/"Right" and OpenAngle (+90 swings in to +d, -90 swings out).
-- Hardware on the leaf is welded (WeldConstraint) + unanchored so it swings with it. Frame and signage
-- are separate anchored parts and never move. No other part name contains "door".
-- e.style "mens" (default, alias "slate") | "womens" (alias "beige"); e.w outer frame width (4.0); e.h outer frame height (7.6);
-- e.hingeSide "left" | "right" as seen from the hallway (mens default "right", womens "left");
-- e.swing "in" (default) | "out"; e.wallT wall thickness / jamb depth (0.5); e.frameW frame face (0.35);
-- e.letters (mens, default true); e.signText; e.roomNumber (mens default "1210").
function B.LockerRoomDoor(m, e)
	local st = string.lower(tostring(e.style or "mens"))
	local mens = not (st == "womens" or st == "women" or st == "beige") -- "mens" / "slate" = mens
	local W, H = e.w or 4.0, e.h or 7.6
	local wallT = e.wallT or 0.5
	local ft = e.frameW or 0.35
	local openW, openH = W - 2 * ft, H - ft
	local leafW, leafH, leafT = openW - 0.06, openH - 0.06, 0.15
	local leafBot = 0.03
	local leafY = leafBot + leafH / 2
	local hs = string.lower(tostring(e.hingeSide or (mens and "right" or "left")))
	local hinge = hs == "right" and "Right" or "Left"
	-- From the hallway you look toward +d (local -Z), so hallway-right = local +X.
	local hx = hinge == "Right" and 1 or -1
	local lx = -hx
	local LEAF = mens and "#5C6872" or "#BEB2A0"
	local FRAME = mens and "#C8BEAA" or "#B4A892"
	local STEEL = "#B9BEC3"
	local CHR = "#C9CDD1"
	local inF, outF = leafT / 2, -leafT / 2
	local wallOut = -wallT / 2 -- hallway wall face

	-- stationary frame
	-- rb7: slim casing = thin trim on each wall face (0.05 proud) + a liner through the reveal. No deep jamb box.
	local faceD = wallT / 2
	for _, sd in ipairs({ -1, 1 }) do
		local dd = sd * (faceD + 0.025)
		P(m, "FrameJambL", ft, H, 0.05, -W / 2 + ft / 2, H / 2, dd, FRAME, Mat.Metal, { solid = true })
		P(m, "FrameJambR", ft, H, 0.05, W / 2 - ft / 2, H / 2, dd, FRAME, Mat.Metal, { solid = true })
		P(m, "FrameHead", W, ft, 0.05, 0, H - ft / 2, dd, FRAME, Mat.Metal, { solid = true })
	end
	P(m, "RevealLinerL", 0.04, H - ft, wallT, -openW / 2 - 0.02, (H - ft) / 2, 0, FRAME, Mat.Metal, { solid = true })
	P(m, "RevealLinerR", 0.04, H - ft, wallT, openW / 2 + 0.02, (H - ft) / 2, 0, FRAME, Mat.Metal, { solid = true })
	P(m, "RevealLinerHead", openW + 0.08, 0.04, wallT, 0, openH + 0.02, 0, FRAME, Mat.Metal, { solid = true })
	P(m, "FrameStrike", 0.04, 0.5, 0.12, lx * (openW / 2 - 0.01), 3.4, 0, CHR, Mat.Metal, { refl = 0.2 })

	-- the swinging leaf
	local leaf = P(m, "EntryLeaf", leafW, leafH, leafT, 0, leafY, 0, LEAF, Mat.Metal, { solid = true })
	leaf:SetAttribute("HingeSide", hinge)
	leaf:SetAttribute("OpenAngle", e.swing == "out" and -90 or 90)
	leaf:SetAttribute("Swing", e.swing == "out" and "out" or "in")
	leaf:SetAttribute("LockerEntry", true) -- RacDetails init hinges it (keypad + NPC auto-open), not Doors.server.lua
	leaf:SetAttribute("RacDoor", true)
	m.PrimaryPart = leaf
	local function hw(name, sx, sy, sz, x, y, d, c, mat, o)
		return onLeaf(leaf, P(m, name, sx, sy, sz, x, y, d, c, mat, o))
	end
	local lxp = lx * (leafW / 2 - 0.32)
	local function lever(tag, side, y)
		local f = side > 0 and inF or outF
		hw("LeverRose" .. tag, 0.06, 0.28, 0.28, lxp, y, f + side * 0.03, CHR, Mat.Metal, { shape = CYL, rot = CYL_Z, refl = 0.2 })
		hw("LeverNeck" .. tag, 0.05, 0.05, 0.16, lxp, y, f + side * 0.11, CHR, Mat.Metal)
		hw("Lever" .. tag, 0.55, 0.07, 0.07, lxp + hx * 0.25, y, f + side * 0.2, CHR, Mat.Metal, { refl = 0.2 })
	end
	local kickH = mens and 1.0 or 0.8
	hw("KickPlateOut", leafW - 0.08, kickH, 0.02, 0, leafBot + kickH / 2 + 0.02, outF - 0.01, STEEL, Mat.Metal, { refl = 0.15 })
	hw("KickPlateIn", leafW - 0.08, kickH, 0.02, 0, leafBot + kickH / 2 + 0.02, inF + 0.01, STEEL, Mat.Metal, { refl = 0.15 })
	lever("In", 1, 3.4)

	if mens then
		lever("Out", -1, 3.4)
		-- overhead closer on the inside (push) face near the hinge, arm reaching toward the latch side
		local top = leafBot + leafH
		local cs = e.swing == "out" and -1 or 1 -- closer sits on the face the door swings toward
		local cf0 = cs > 0 and inF or outF
		hw("CloserBody", 1.6, 0.4, 0.3, hx * (leafW / 2 - 0.95), top - 0.3, cf0 + cs * 0.15, "#A9AFB5", Mat.Metal)
		hw("CloserArm", 1.1, 0.07, 0.07, hx * (leafW / 2 - 0.95) - hx * 1.1, top - 0.18, cf0 + cs * 0.34, "#A9AFB5", Mat.Metal)
		hw("CloserShoe", 0.3, 0.12, 0.12, hx * (leafW / 2 - 0.95) - hx * 1.6, top - 0.12, cf0 + cs * 0.34, "#A9AFB5", Mat.Metal)
		-- keypad lock on the corridor face, latch side, above the lever (same unit as the women's door, photo 4)
		hw("KeypadLock", 0.26, 0.62, 0.08, lxp, 4.25, outF - 0.04, CHR, Mat.Metal, { refl = 0.2 })
		local mkeys = hw("KeypadKeys", 0.18, 0.4, 0.01, lxp, 4.3, outF - 0.085, "#D9DDE0")
		T(mkeys, "1 2\n3 4\n5 6\n7 8\n9 0", { color = "#333333", face = Enum.NormalId.Back, font = Enum.Font.GothamBold, pad = 0.04 })
		hw("SignPlateIn", 1.0, 0.35, 0.02, 0, top - 0.55, inF + 0.01, "#8E959C", Mat.Metal)
		-- GM (green, gold outline) over white VOLLEYBALL on the inside face; lives on the leaf, swings with it
		local g = litGui(leaf, Enum.NormalId.Front, 60)
		g.Name = "RacDetailsDecalGM"
		local gm = litLabel(g, "GM", 0.12, 0.15, 0.76, 0.19, GREEN, Enum.Font.GothamBlack)
		gm.TextStrokeColor3 = col(GOLD)
		gm.TextStrokeTransparency = 0
		litLabel(g, "VOLLEYBALL", 0.08, 0.355, 0.84, 0.06, "#FFFFFF", Enum.Font.GothamBlack)

		-- stationary hallway signage
		if e.letters ~= false then
			local by = H + 0.25
			local lw, lxo = e.lettersW or 7.0, e.lettersX or 0
			local lh = e.lettersH -- optional smaller line height for low ceilings
			local y2, y1 = by + 0.4, by + 1.3
			if lh then
				y2 = H + 0.1 + lh / 2
				y1 = y2 + lh + 0.08
			end
			local l2 = P(m, "StalickLettersLine2", math.min(4.4, lw), lh or 0.8, 0.06, lxo, y2, wallOut - 0.03, "#006241", nil, { t = 1, noShadow = true })
			l2.Transparency = 1
			T(l2, "LOCKER ROOM", { color = "#006241", face = Enum.NormalId.Back, font = Enum.Font.GothamBlack, pad = 0.02, scaled = false, textSize = math.floor((lh or 0.8) * 50 * 0.95) })
			local l1 = P(m, "StalickLettersLine1", lw, lh or 0.75, 0.06, lxo, y1, wallOut - 0.03, "#006241", nil, { t = 1, noShadow = true })
			l1.Transparency = 1
			T(l1, "THE COACH WAYNE STALICK", { color = "#006241", face = Enum.NormalId.Back, font = Enum.Font.GothamBlack, pad = 0.02, scaled = false, textSize = math.floor((lh or 0.75) * 50 * 0.8) })
		end
		local px = -W / 2 - 0.75 -- left of the frame as seen from the hallway
		local plaque = P(m, "ADAPlaque", 0.9, 0.9, 0.05, px, 5.15, wallOut - 0.025, "#F4F4F0")
		T(plaque, e.signText or "Men's\nVolleyball\nLocker\nRoom", { color = "#111111", face = Enum.NormalId.Back, font = Enum.Font.GothamBold, pad = 0.1 })
		local band = P(m, "ADAPlaqueBand", 0.9, 0.3, 0.05, px, 4.55, wallOut - 0.025, GREEN)
		T(band, e.roomNumber or "1210", { color = "#FFFFFF", face = Enum.NormalId.Back, font = Enum.Font.GothamBold, pad = 0.12 })
		for k = 1, 5 do
			P(m, "BrailleDot" .. k, 0.05, 0.05, 0.05, px - 0.24 + k * 0.08, 4.76, wallOut - 0.06, "#E4E4DE", nil, { shape = BALL })
		end
	else
		-- womens (photo 4): 3 butt hinges, keypad lock + pull plate on the outside latch side, kick plate
		for k, y in ipairs({ 1.0, 3.7, 6.4 }) do
			P(m, "ButtHinge" .. k, 0.1, 0.4, 0.1, hx * (leafW / 2 + 0.015), y, outF - 0.02, CHR, Mat.Metal, { shape = CYL, rot = CYL_Y, refl = 0.2 })
		end
		hw("KeypadLock", 0.26, 0.62, 0.08, lxp, 4.25, outF - 0.04, CHR, Mat.Metal, { refl = 0.2 })
		local keys = hw("KeypadKeys", 0.18, 0.4, 0.01, lxp, 4.3, outF - 0.085, "#D9DDE0")
		T(keys, "1 2\n3 4\n5 6\n7 8\n9 0", { color = "#333333", face = Enum.NormalId.Back, font = Enum.Font.GothamBold, pad = 0.04 })
		hw("KeypadLever", 0.42, 0.06, 0.06, lxp + hx * 0.18, 3.93, outF - 0.12, CHR, Mat.Metal)
		hw("PullPlate", 0.6, 1.0, 0.02, lxp, 3.15, outF - 0.01, "#8B9095", Mat.Metal)
		hw("PullBar", 0.06, 0.75, 0.06, lxp, 3.15, outF - 0.13, CHR, Mat.Metal, { refl = 0.2 })
		for k, y in ipairs({ 2.82, 3.48 }) do
			hw("PullPost" .. k, 0.05, 0.05, 0.12, lxp, y, outF - 0.07, CHR, Mat.Metal)
		end
		-- small white sign with a green band, right of the door as seen from the hallway
		local sx = W / 2 + 0.7
		local sign = P(m, "RoomSign", 0.8, 0.6, 0.05, sx, 5.1, wallOut - 0.025, "#F4F4F0")
		T(sign, e.signText or "Women's\nLocker Room", { color = "#111111", face = Enum.NormalId.Back, font = Enum.Font.GothamBold, pad = 0.1 })
		local band = P(m, "RoomSignBand", 0.8, 0.25, 0.05, sx, 4.68, wallOut - 0.025, GREEN)
		if e.roomNumber then
			T(band, e.roomNumber, { color = "#FFFFFF", face = Enum.NormalId.Back, font = Enum.Font.GothamBold, pad = 0.12 })
		end
	end
	-- rubber wedge on the floor just inside the door (entrance photo)
	P(m, "FloorStop", 0.35, 0.07, 0.5, 1.15, 0.04, 1.1, "#222222")
	return leaf
end

-- Tall white NCAA / NAIA All-Americans banner (photo 5, right). Wall/end-panel mounted:
-- back flush at d = 0, face toward +d. e.w (2.0), e.h (6.0), e.y bottom edge height (1.0), e.ncaa / e.naia = { {name, year}, ... }.
local NCAA_AA = {
	{ "Willie Hughes", "1983" }, { "Willie Hughes  (2nd Team)", "1984" }, { "Ric Lucas  (Honorable Mention)", "1984" },
	{ "John Henwood", "1984" }, { "Ric Lucas", "1985" }, { "Scott Graf", "1985" }, { "Moyo Kasim", "1984-87" },
	{ "Kris Grunwald  (Honorable Mention)", "1988" }, { "Uvaldo Acosta", "1986-88" }, { "Rob Bailey", "1989" },
	{ "Kris Grunwald", "1989" }, { "Mike Mauro  (3rd Team)", "1995" }, { "Shaun Powell", "2006" },
	{ "Kyle Gramit  (2nd Team)", "2008" }, { "Johnny Gomez  (Honorable Mention)", "2016" },
	{ "Brian Negron  (Honorable Mention)", "2018" }, { "Hayden Wagner  (Honorable Mention)", "2018" },
	{ "Hayden Wagner  (Honorable Mention)", "2021" }, { "Brad Creamer  (Honorable Mention)", "2021" },
	{ "Omar Hoyos  (Honorable Mention)", "2024" }, { "Paul Wyszynski  (Honorable Mention)", "2024" },
}
local NAIA_AA = { { "Peter Germanis", "1978" }, { "Doug Porter", "1978" }, { "John Hughes", "1979" } }
function B.AllAmericansBanner(m, e)
	local w, h = e.w or 2.0, e.h or 6.0
	local y0 = e.y or 1.0
	local ncaa, naia = e.ncaa or NCAA_AA, e.naia or NAIA_AA
	P(m, "AABanner", w, h, 0.04, 0, y0 + h / 2, 0.02, "#F2F2EE", Mat.Fabric)
	local fd = 0.045
	local function band(name, top, frac)
		-- a transparent text carrier spanning [top, top - frac*h] of the banner
		local bh = frac * h
		return P(m, name, w * 0.92, bh, 0.01, 0, y0 + h - top * h - bh / 2, fd, "#F2F2EE", nil, { t = 1, noShadow = true }), bh
	end
	local function header(name, top, frac, text)
		local p = band(name, top, frac)
		local g = litGui(p, Enum.NormalId.Front, 60)
		litLabel(g, text[1], 0.2, 0.0, 0.6, 0.46, GREEN, Enum.Font.GothamBlack)
		litLabel(g, text[2], 0.0, 0.5, 1.0, 0.5, GREEN, Enum.Font.GothamBlack)
	end
	local function list(name, top, frac, rows)
		local p = band(name, top, frac)
		local g = litGui(p, Enum.NormalId.Front, 80)
		local n = math.max(#rows, 1)
		local rh = 1 / n
		for i, r in ipairs(rows) do
			litLabel(g, r[1], 0.0, (i - 1) * rh + rh * 0.08, 0.76, rh * 0.84, "#141414", Enum.Font.GothamBold, Enum.TextXAlignment.Left, 18)
			litLabel(g, r[2], 0.78, (i - 1) * rh + rh * 0.08, 0.22, rh * 0.84, "#141414", Enum.Font.GothamBold, Enum.TextXAlignment.Right, 18)
		end
	end
	local nrows = math.max(#ncaa, 1)
	local listFrac = math.min(0.52, 0.024 * nrows)
	header("AANcaaHeader", 0.04, 0.11, { "NCAA", "ALL-AMERICANS" })
	list("AANcaaList", 0.17, listFrac, ncaa)
	local t2 = 0.17 + listFrac + 0.06
	header("AANaiaHeader", t2, 0.1, { "NAIA", "ALL-AMERICANS" })
	list("AANaiaList", t2 + 0.12, math.min(0.94 - (t2 + 0.12), 0.024 * math.max(#naia, 1)), naia)
end

-- Painted GM (green, gold outline) over green VOLLEYBALL on a cream 4.25" tile wall panel (photo 5, back wall).
-- Wall mounted: back flush at d = 0, face toward +d. e.w (7), e.h (4.5), e.y bottom edge (2.8),
-- e.showTile (true; false = paint only, straight onto the existing wall).
function B.GMTileLogo(m, e)
	local w, h = e.w or 7, e.h or 4.5
	local y0 = e.y or 2.8
	local cy = y0 + h / 2
	local base = 0
	if e.showTile ~= false then
		P(m, "TilePanel", w, h, 0.06, 0, cy, 0.03, e.tileColor or "#E2D6BC", Mat.SmoothPlastic)
		local tile = 0.354
		local GROUT = "#CBBE9F"
		for i = 1, math.floor(w / tile) do
			local x = -w / 2 + i * tile
			if x < w / 2 - 0.05 then
				P(m, "GroutV" .. i, 0.025, h, 0.005, x, cy, 0.0625, GROUT, nil, { noShadow = true })
			end
		end
		for j = 1, math.floor(h / tile) do
			local y = y0 + j * tile
			if y < y0 + h - 0.05 then
				P(m, "GroutH" .. j, w, 0.025, 0.005, 0, y, 0.0625, GROUT, nil, { noShadow = true })
			end
		end
		base = 0.065
	end
	local gmH = math.min(h * 0.5, w * 0.43 * 7 / 11)
	local gmY = cy + h * 0.13
	blockText(m, "GM", 0, gmY, base + 0.02, gmH * 1.08, GOLD, "GMTileOutline")
	blockText(m, "GM", 0, gmY, base + 0.045, gmH, GREEN, "GMTile")
	local vb = P(m, "GMTileVolleyball", w * 0.66, h * 0.16, 0.01, 0, cy - h * 0.27, base + 0.03, GREEN, nil, { t = 1, noShadow = true })
	local g = litGui(vb, Enum.NormalId.Front, 60)
	litLabel(g, "VOLLEYBALL", 0, 0, 1, 1, GREEN, Enum.Font.GothamBlack)
end

-- Same as BruteBin, in Brute/Mason green, with clothes piled on top (photo 5). Free prop centred on its origin.
function B.GreenBruteBin(m, e)
	local BODY, DARK, RIM = e.color or "#1E6B3A", "#165A2F", "#124A27"
	P(m, "BinBody", 2.4, 2.2, 2.2, 0, 1.45, 0, BODY, nil, { shape = CYL, rot = CYL_Y, solid = true })
	for i, x in ipairs({ -1.15, 1.15 }) do
		P(m, "BinHandle" .. i, 0.25, 0.18, 0.9, x, 2.35, 0, DARK)
	end
	local lbl = P(m, "BinLabel", 1.0, 0.35, 0.01, 0, 1.5, 1.11, BODY)
	T(lbl, "BRUTE", { color = "#F4F4F0", font = Enum.Font.GothamBlack })
	P(m, "BinRim", 0.2, 2.4, 2.4, 0, 2.65, 0, RIM, nil, { shape = CYL, rot = CYL_Y })
	P(m, "BinBase", 0.3, 2.3, 2.3, 0, 0.3, 0, "#0F3F21", nil, { shape = CYL, rot = CYL_Y })
	for i, a in ipairs({ 0.6, 2.7, 4.8 }) do
		P(m, "Caster" .. i, 0.18, 0.3, 0.3, math.cos(a) * 0.8, 0.15, math.sin(a) * 0.8, "#222222", nil, { shape = CYL })
	end
	if e.clothes ~= false then
		P(m, "PileBlack", 1.6, 0.45, 1.3, -0.1, 2.85, 0.1, "#1A1A1A", Mat.Fabric, { rot = CFrame.Angles(0.1, 0.4, 0.05) })
		P(m, "PileGreen", 1.2, 0.35, 1.0, 0.3, 3.05, -0.2, GREEN, Mat.Fabric, { rot = CFrame.Angles(-0.1, -0.5, 0.1) })
		P(m, "PileWhite", 0.9, 0.25, 0.5, -0.4, 3.15, 0.3, "#F2F2F2", Mat.Fabric, { rot = CFrame.Angles(0, 1.1, -0.1) })
	end
end

-- Folding black fabric Molten ball cart: metal X-frame ends, wheels, "molten" print on both long sides,
-- full of red/white/blue volleyballs. Free prop: origin = floor centre, x = long axis (e.l 3.4),
-- d = short axis (e.w 2.4), rim height e.h (3.1), e.balls (default 14, max 14).
function B.MoltenBallCart(m, e)
	local L, Wd, H = e.l or 3.4, e.w or 2.4, e.h or 3.1
	local FR = "#2B2B2B"
	local legBot = 0.45
	P(m, "RailFront", L, 0.08, 0.08, 0, H, Wd / 2, FR, Mat.Metal)
	P(m, "RailBack", L, 0.08, 0.08, 0, H, -Wd / 2, FR, Mat.Metal)
	P(m, "RailEndL", 0.08, 0.08, Wd, -L / 2, H, 0, FR, Mat.Metal)
	P(m, "RailEndR", 0.08, 0.08, Wd, L / 2, H, 0, FR, Mat.Metal)
	local legLen = math.sqrt(Wd ^ 2 + (H - legBot) ^ 2)
	local ang = math.atan2(Wd, H - legBot)
	for i, sx in ipairs({ -1, 1 }) do
		for k, sg in ipairs({ -1, 1 }) do
			P(m, "XLeg" .. i .. "_" .. k, 0.07, legLen, 0.07, sx * (L / 2 - 0.05), (H + legBot) / 2, 0, FR, Mat.Metal, { rot = CFrame.Angles(sg * ang, 0, 0), solid = k == 1 })
		end
		P(m, "FootBar" .. i, 0.07, 0.07, Wd, sx * (L / 2 - 0.05), legBot, 0, FR, Mat.Metal)
		for k, sg in ipairs({ -1, 1 }) do
			P(m, "Wheel" .. i .. "_" .. k, 0.12, 0.42, 0.42, sx * (L / 2 - 0.05), 0.21, sg * (Wd / 2 - 0.25), "#151515", RUBBER, { shape = CYL })
			P(m, "WheelFork" .. i .. "_" .. k, 0.06, 0.25, 0.06, sx * (L / 2 - 0.05), 0.4, sg * (Wd / 2 - 0.25), FR, Mat.Metal)
		end
	end
	P(m, "CrossBar", L - 0.1, 0.07, 0.07, 0, (H + legBot) / 2, 0, FR, Mat.Metal)
	local bagH = 1.5
	local bagY = H - bagH / 2
	local front = P(m, "FabricFront", L - 0.1, bagH, 0.04, 0, bagY, Wd / 2 - 0.04, "#111111", Mat.Fabric)
	T(front, "molten", { color = "#F4F4F4", font = Enum.Font.GothamBold, pad = 0.18 })
	local back = P(m, "FabricBack", L - 0.1, bagH, 0.04, 0, bagY, -Wd / 2 + 0.04, "#111111", Mat.Fabric)
	T(back, "molten", { color = "#F4F4F4", face = Enum.NormalId.Back, font = Enum.Font.GothamBold, pad = 0.18 })
	P(m, "FabricEndL", 0.04, bagH, Wd - 0.1, -L / 2 + 0.06, bagY, 0, "#111111", Mat.Fabric)
	P(m, "FabricEndR", 0.04, bagH, Wd - 0.1, L / 2 - 0.06, bagY, 0, "#111111", Mat.Fabric)
	local floorY = H - bagH
	P(m, "FabricBottom", L - 0.1, 0.05, Wd - 0.1, 0, floorY, 0, "#111111", Mat.Fabric, { solid = true })
	local s = 0.9
	local spots = {}
	for _, x in ipairs({ -1.0, 0, 1.0 }) do
		for _, dd in ipairs({ -0.5, 0.5 }) do
			table.insert(spots, { x, floorY + 0.03 + s / 2, dd })
		end
	end
	for _, x in ipairs({ -1.0, 0, 1.0 }) do
		for _, dd in ipairs({ -0.5, 0.5 }) do
			table.insert(spots, { x + 0.08, floorY + 0.03 + s * 1.4, dd - 0.06 })
		end
	end
	table.insert(spots, { -0.45, floorY + 0.03 + s * 2.2, 0.05 })
	table.insert(spots, { 0.5, floorY + 0.03 + s * 2.15, -0.1 })
	local sxL, sdW = (L - 0.3) / 3.4, (Wd - 0.3) / 2.4
	for i = 1, math.min(e.balls or #spots, #spots) do
		local sp = spots[i]
		local x, y, dd = sp[1] * math.min(1, sxL), sp[2], sp[3] * math.min(1, sdW)
		local a = i * 0.9
		P(m, "Ball" .. i, s, s, s, x, y, dd, "#F4F4F4", nil, { shape = BALL })
		P(m, "BallRed" .. i, s * 0.25, s * 1.01, s * 1.01, x, y, dd, "#C8102E", nil, { shape = CYL, rot = CFrame.Angles(a, a * 0.5, math.rad(20)) })
		P(m, "BallBlue" .. i, s * 0.18, s * 1.015, s * 1.015, x, y, dd, "#1F3F8F", nil, { shape = CYL, rot = CFrame.Angles(a, a * 0.5, math.rad(-35)) })
	end
end


-- Round 3 batch 2: nutrition fridge, jersey mural, wood stool (photos 3 and 5).
-- Darkness rule: no lights, no Neon, every SurfaceGui LightInfluence = 1 (nothing visible without the flashlight).
----------------------------------------------------------------------------
-- Avantco two-glass-door merchandiser (photo 3), with the "THE MATT CROSON NUTRITION STATION" header.
-- Free/wall prop: origin = floor (y = 0) at the centre of the BACK face, back flush at d = 0,
-- glass doors face +d (local -Z). At yaw 0 the glass therefore faces world -Z.
-- e.w (4.0), e.h (6.5, top of the header), e.d (2.5, depth); e.title or e.header (banner text).
function B.NutritionFridge(m, e)
	local w, h, dp = e.w or 4.0, e.h or 6.5, e.d or e.depth or 2.5
	local title = e.title or e.header or "THE MATT CROSON NUTRITION STATION"
	local BLACK, FRAME, GREY, GREYD = "#141414", "#1E1E1E", "#B9BCBD", "#9A9D9F"
	local foot = 0.12 * h / 6.5
	local headH = 0.09 * h
	local baseTop = 0.215 * h
	local glassTop = h - headH
	local t = 0.08 -- panel thickness
	-- feet / casters
	for i, sx in ipairs({ -1, 1 }) do
		for j, sd in ipairs({ 0.25, dp - 0.25 }) do
			P(m, "FridgeFoot" .. i .. "_" .. j, 0.18, foot, 0.18, sx * (w / 2 - 0.3), foot / 2, sd, "#0A0A0A")
		end
	end
	-- shell: back, sides, top, interior liner
	P(m, "FridgeBack", w, h - foot, t, 0, foot + (h - foot) / 2, t / 2, BLACK, Mat.Metal, { solid = true })
	P(m, "FridgeSideL", t, h - foot, dp, -w / 2 + t / 2, foot + (h - foot) / 2, dp / 2, BLACK, Mat.Metal, { solid = true })
	P(m, "FridgeSideR", t, h - foot, dp, w / 2 - t / 2, foot + (h - foot) / 2, dp / 2, BLACK, Mat.Metal, { solid = true })
	P(m, "FridgeTop", w, t, dp, 0, h - t / 2, dp / 2, BLACK, Mat.Metal)
	P(m, "FridgeLiner", w - 2 * t, glassTop - baseTop, 0.02, 0, (baseTop + glassTop) / 2, t + 0.01, "#D8E2E4", Mat.SmoothPlastic, { noShadow = true })
	P(m, "FridgeFloor", w - 2 * t, 0.04, dp - 2 * t, 0, baseTop + 0.02, dp / 2, "#C9D3D6", Mat.SmoothPlastic)
	-- grey louvered compressor base
	P(m, "FridgeBase", w, baseTop - foot, dp, 0, foot + (baseTop - foot) / 2, dp / 2, GREY, Mat.Metal, { solid = true })
	local louTop = foot + (baseTop - foot) * 0.72
	local louBot = foot + (baseTop - foot) * 0.08
	local nL = 6
	for i = 1, nL do
		local y = louBot + (i - 0.5) * (louTop - louBot) / nL
		P(m, "FridgeLouver" .. i, w * 0.8, (louTop - louBot) / nL * 0.45, 0.04, w * 0.06, y, dp + 0.015, GREYD, Mat.Metal, { rot = CFrame.Angles(math.rad(-25), 0, 0), noShadow = true })
	end
	local logo = P(m, "FridgeBrand", w * 0.26, (baseTop - foot) * 0.24, 0.01, -w * 0.33, baseTop - (baseTop - foot) * 0.15, dp + 0.006, GREY, nil, { t = 1, noShadow = true })
	local lg = litGui(logo, Enum.NormalId.Front, 80)
	litLabel(lg, "AVANTCO", 0, 0.25, 1, 0.75, "#1B2A4A", Enum.Font.Antique)
	litLabel(lg, "REFRIGERATION", 0.2, 0, 0.7, 0.25, "#1B2A4A", Enum.Font.Gotham)
	P(m, "FridgeSwitch1", 0.12, 0.16, 0.02, w * 0.24, baseTop - (baseTop - foot) * 0.15, dp + 0.01, "#6B1E1E", nil, { noShadow = true })
	P(m, "FridgeSwitch2", 0.12, 0.16, 0.02, w * 0.30, baseTop - (baseTop - foot) * 0.15, dp + 0.01, "#1E4A2A", nil, { noShadow = true })
	local disp = P(m, "FridgeDisplay", 0.34, 0.18, 0.02, w * 0.39, baseTop - (baseTop - foot) * 0.15, dp + 0.01, "#0A0A0A", nil, { noShadow = true })
	local dg = litGui(disp, Enum.NormalId.Front, 80)
	litLabel(dg, "45", 0, 0, 1, 1, "#8E1A1A", Enum.Font.Code) -- dark red digits: readable only under the flashlight
	-- glass doors with black frames, centre mullion and dark vertical handles
	local dFront = dp - 0.03
	local gY0, gY1 = baseTop, glassTop
	local gMid = (gY0 + gY1) / 2
	local fw = 0.07 * w -- frame rail width
	for i, sx in ipairs({ -1, 1 }) do
		local cx = sx * w / 4
		local dw = w / 2
		P(m, "GlassPane" .. i, dw - 2 * fw, gY1 - gY0 - 2 * fw, 0.04, cx, gMid, dFront, "#D6EEF2", Mat.Glass, { t = 0.55, refl = 0.1 })
		P(m, "PaneRailTop" .. i, dw, fw, 0.07, cx, gY1 - fw / 2, dFront, FRAME)
		P(m, "PaneRailBot" .. i, dw, fw, 0.07, cx, gY0 + fw / 2, dFront, FRAME)
		P(m, "PaneStileOut" .. i, fw, gY1 - gY0, 0.07, sx * (w / 2 - fw / 2), gMid, dFront, FRAME)
		P(m, "PaneStileIn" .. i, fw, gY1 - gY0, 0.07, sx * fw / 2, gMid, dFront, FRAME)
		P(m, "PaneHandle" .. i, 0.06, (gY1 - gY0) * 0.22, 0.08, sx * (fw + 0.08), gMid - (gY1 - gY0) * 0.08, dFront + 0.07, "#2A2A2A", Mat.Metal)
	end
	-- wire shelves + stock
	local shelves = 4
	local sBot, sTop = baseTop + 0.12 * (glassTop - baseTop), baseTop + 0.86 * (glassTop - baseTop)
	local drink = { "#E8641B", "#2E78C8", "#D8D22A", "#C8262E", "#4FA83A", "#F2F2F2" }
	for s = 1, shelves do
		local y = sBot + (s - 1) * (sTop - sBot) / (shelves - 1)
		P(m, "WireShelf" .. s, w - 2 * t - 0.04, 0.03, dp - 2 * t - 0.1, 0, y, dp / 2, "#E4E8EA", Mat.Metal, { noShadow = true })
		P(m, "ShelfLip" .. s, w - 2 * t - 0.04, 0.06, 0.02, 0, y + 0.02, dp - t - 0.08, "#E4E8EA", Mat.Metal, { noShadow = true })
		local n = 7
		for k = 1, n do
			local x = -(w - 0.6) / 2 + (k - 0.5) * (w - 0.6) / n
			local dd = dp * (0.35 + 0.25 * ((k + s) % 2))
			if (k + s) % 3 == 0 then
				P(m, "SnackBox" .. s .. "_" .. k, 0.32, 0.42, 0.22, x, y + 0.225, dd, drink[(k * 2 + s) % #drink + 1])
			else
				P(m, "Bottle" .. s .. "_" .. k, 0.46, 0.2, 0.2, x, y + 0.25, dd, drink[(k + s) % #drink + 1], Mat.SmoothPlastic, { shape = CYL, rot = CYL_Y })
				P(m, "BottleCap" .. s .. "_" .. k, 0.06, 0.1, 0.1, x, y + 0.51, dd, "#F4F4F4", nil, { shape = CYL, rot = CYL_Y })
			end
		end
	end
	-- top header banner: court photo look (tan floor, green border) with yellow block letters
	local hb = P(m, "HeaderBanner", w, headH, 0.06, 0, h - headH / 2, dp + 0.03, "#C9A46A", Mat.SmoothPlastic)
	local hg = litGui(hb, Enum.NormalId.Front, 80)
	local border = Instance.new("Frame")
	border.Name = "CourtBorder"
	border.Size = UDim2.fromScale(1, 1)
	border.BackgroundColor3 = col("#2F5E3A")
	border.BorderSizePixel = 0
	border.Parent = hg
	local floorF = Instance.new("Frame")
	floorF.Name = "CourtFloor"
	floorF.Position = UDim2.fromScale(0.015, 0.12)
	floorF.Size = UDim2.fromScale(0.97, 0.76)
	floorF.BackgroundColor3 = col("#C9A46A")
	floorF.BorderSizePixel = 0
	floorF.Parent = hg
	local crowd = Instance.new("Frame")
	crowd.Name = "Crowd"
	crowd.Size = UDim2.fromScale(1, 0.14)
	crowd.BackgroundColor3 = col("#6E7F8C")
	crowd.BorderSizePixel = 0
	crowd.Parent = hg
	local words = {}
	for wd in string.gmatch(title, "%S+") do
		table.insert(words, wd)
	end
	local txt = title
	if #words >= 4 then
		-- two lines like the photo: "THE MATT CROSON" / "NUTRITION STATION"
		local half = math.ceil(#words / 2)
		txt = table.concat(words, " ", 1, half) .. "\n" .. table.concat(words, " ", half + 1)
	end
	local hl = litLabel(hg, txt, 0.02, 0.1, 0.96, 0.84, "#F2E14A", Enum.Font.GothamBlack)
	hl.TextWrapped = true
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 1.5
	stroke.Color = col("#1A1A1A")
	stroke.Parent = hl
	-- green basket sitting on top of the fridge (entrance photo)
	P(m, "TopBasket", 1.15, 0.28, 0.72, w * 0.18, h + 0.14, dp * 0.62, "#1F6B3A", nil, { solid = true })
	P(m, "TopBasketRim", 1.22, 0.06, 0.78, w * 0.18, h + 0.3, dp * 0.62, "#174E2A")
end

-- Tall wall graphic of hanging white Mason jerseys (#14, #18) on a dark background with gold gothic
-- script ("I am ... Brother's ..."), photo 3 right wall. Wall mounted: back flush at d = 0, face toward +d.
-- e.w (4), e.h (7), e.y bottom edge (0, the mural runs to the floor in the photo); e.script overrides the lettering.
function B.JerseyMural(m, e)
	local w, h = e.w or 4, e.h or 7
	local y0 = e.y or 0
	local panel = P(m, "MuralPanel", w, h, 0.04, 0, y0 + h / 2, 0.02, "#1B1E22", Mat.SmoothPlastic)
	local g = litGui(panel, Enum.NormalId.Front, 60)
	-- painted background: dark top, warm gold floor at the bottom, soft vertical light streaks
	local floorBand = Instance.new("Frame")
	floorBand.Name = "MuralFloor"
	floorBand.Position = UDim2.fromScale(0, 0.72)
	floorBand.Size = UDim2.fromScale(1, 0.28)
	floorBand.BackgroundColor3 = col("#6E6236")
	floorBand.BorderSizePixel = 0
	floorBand.Parent = g
	for i, x in ipairs({ 0.08, 0.47, 0.9 }) do
		local st = Instance.new("Frame")
		st.Name = "Streak" .. i
		st.Position = UDim2.fromScale(x, 0.2)
		st.Size = UDim2.fromScale(0.03, 0.6)
		st.BackgroundColor3 = col("#3A4048")
		st.BorderSizePixel = 0
		st.Parent = g
	end
	-- locker tops above the jerseys
	for i, x in ipairs({ 0.05, 0.36, 0.66 }) do
		local lk = Instance.new("Frame")
		lk.Name = "LockerTop" .. i
		lk.Position = UDim2.fromScale(x, 0.0)
		lk.Size = UDim2.fromScale(0.26, 0.13)
		lk.BackgroundColor3 = col("#2A2D31")
		lk.BorderSizePixel = 0
		lk.Parent = g
	end
	local function jersey(tag, x, y, jw, jh, num)
		local body = Instance.new("Frame")
		body.Name = "Jersey" .. tag
		body.Position = UDim2.fromScale(x, y)
		body.Size = UDim2.fromScale(jw, jh)
		body.BackgroundColor3 = col("#ECEEF0")
		body.BorderSizePixel = 0
		body.Parent = g
		for k, sx in ipairs({ 0, 1 }) do
			local sl = Instance.new("Frame")
			sl.Name = "Sleeve" .. tag .. k
			sl.Position = UDim2.fromScale(sx == 0 and -0.18 or 0.86, 0.04)
			sl.Size = UDim2.fromScale(0.32, 0.26)
			sl.BackgroundColor3 = col("#ECEEF0")
			sl.BorderSizePixel = 0
			sl.Rotation = sx == 0 and 12 or -12
			sl.Parent = body
		end
		local neck = Instance.new("Frame")
		neck.Name = "Neck" .. tag
		neck.Position = UDim2.fromScale(0.38, 0)
		neck.Size = UDim2.fromScale(0.24, 0.05)
		neck.BackgroundColor3 = col("#2B3A34")
		neck.BorderSizePixel = 0
		neck.Parent = body
		litLabel(body, "MASON", 0.1, 0.07, 0.8, 0.13, "#2F4A3C", Enum.Font.GothamBlack)
		litLabel(body, num, 0.15, 0.24, 0.7, 0.62, "#2F4A3C", Enum.Font.GothamBlack)
	end
	jersey("14", 0.12, 0.15, 0.34, 0.42, "14")
	jersey("18", 0.52, 0.17, 0.36, 0.44, "18")
	-- shoes on the floor under the jerseys
	for i, x in ipairs({ 0.2, 0.32, 0.62, 0.74 }) do
		local sh = Instance.new("Frame")
		sh.Name = "MuralShoe" .. i
		sh.Position = UDim2.fromScale(x, 0.86)
		sh.Size = UDim2.fromScale(0.08, 0.07)
		sh.BackgroundColor3 = col("#1A1A1A")
		sh.BorderSizePixel = 0
		sh.Parent = g
	end
	local script1 = e.script
	if script1 then
		local sl = litLabel(g, script1, 0.04, 0.6, 0.92, 0.14, GOLD, Enum.Font.GrenzeGotisch)
		sl.Rotation = -4
	else
		local a = litLabel(g, "I am", 0.62, 0.57, 0.36, 0.12, GOLD, Enum.Font.GrenzeGotisch)
		a.Rotation = -6
		local b = litLabel(g, "Brother's", 0.1, 0.64, 0.62, 0.15, GOLD, Enum.Font.GrenzeGotisch)
		b.Rotation = -8
	end
end

-- Round wooden stool: dark stained round seat with a worn top, four splayed legs and a square rung
-- frame (photos 5 and mens-locker). Free prop centred on its origin (0, 0, 0), floor at y = 0.
-- e.h seat height (2.5); e.r or e.d seat diameter (1.4).
function B.WoodStool(m, e)
	local h = e.h or 2.5
	local dia = e.r or e.d or 1.4
	local WOOD, WOODD = e.color or "#6B4630", "#553625"
	local seatT = 0.14
	P(m, "StoolSeat", seatT, dia, dia, 0, h - seatT / 2, 0, WOOD, Mat.Wood, { shape = CYL, rot = CYL_Y, solid = true })
	P(m, "StoolSeatEdge", seatT * 0.6, dia * 0.98, dia * 0.98, 0, h - seatT - seatT * 0.3 + 0.001, 0, WOODD, Mat.Wood, { shape = CYL, rot = CYL_Y })
	local topR, botR = dia * 0.3, dia * 0.42
	local legTop, legBot = h - seatT, 0
	local legLen = math.sqrt((botR - topR) ^ 2 + (legTop - legBot) ^ 2)
	local rungY = h * 0.36
	local rungR = topR + (botR - topR) * (legTop - rungY) / (legTop - legBot)
	local pts = {}
	for i = 1, 4 do
		local a = math.pi / 4 + (i - 1) * math.pi / 2
		local tx, tz = math.cos(a) * topR, math.sin(a) * topR
		local bx, bz = math.cos(a) * botR, math.sin(a) * botR
		local leg = P(m, "StoolLeg" .. i, 0.11, legLen, 0.11, (tx + bx) / 2, (legTop + legBot) / 2, (tz + bz) / 2, WOODD, Mat.Wood)
		-- tilt outward: local +Y runs from the foot up to the seat underside
		local up = Vector3.new(tx - bx, legTop - legBot, -(tz - bz)).Unit
		local xa = Vector3.new(-math.sin(a), 0, -math.cos(a))
		leg.CFrame = CFrame.fromMatrix(Vector3.new((tx + bx) / 2, (legTop + legBot) / 2, -(tz + bz) / 2), xa, up)
		pts[i] = { math.cos(a) * rungR, math.sin(a) * rungR }
	end
	for i = 1, 4 do
		local p1, p2 = pts[i], pts[i % 4 + 1]
		local len = math.sqrt((p2[1] - p1[1]) ^ 2 + (p2[2] - p1[2]) ^ 2)
		local seg = P(m, "StoolRung" .. i, 0.07, 0.07, len + 0.04, 0, rungY, 0, WOODD, Mat.Wood)
		seg.CFrame = CFrame.lookAt(Vector3.new((p1[1] + p2[1]) / 2, rungY, -(p1[2] + p2[2]) / 2), Vector3.new(p2[1], rungY, -p2[2]))
	end
end

return B
