-- RacDetails/CubbyBuilder (rb64b): optimized copy of Builders.CubbyLockers (worker 3's Builders.lua is left untouched).
-- Same signature and same look from the aisle; fewer parts. RacDetails init uses this for kind "CubbyLockers"
-- and falls back to Builders.CubbyLockers if this module is missing or fails to load.
-- Never put the word "door" in a part name.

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



local function CubbyLockers(m, e)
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
	-- rbLOCK fix 3: men's banks keep the photo depth 1.7 instead of shrinking with the narrow cells (~1.07 wide).
	local mensBank = type(e.id) == "string" and e.id:sub(1, 4) == "MVB_"
	local d = e.cubbyDepth or e.d or (mensBank and DEF_D or (DEF_D * ratio))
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

	-- rb64b: merged co-planar strips. Each per-cubby piece spanned the clear width between its dividers
	-- (innerW = lw - DIVT); one strip from the inner face of Divider0 to the inner face of Divider n covers the
	-- same visible area, and the joints it adds sit inside the dividers (same material and colour), so the
	-- aisle view is unchanged.
	local spanW = w - 2 * DIVT
	P(m, "ShoeShelf", spanW, 0.08 * sy, d - 0.1 * sz, 0, 0.5 * sy, d / 2, WOOD, Mat.Wood)
	P(m, "Rod", spanW, 0.06 * sp, 0.06 * sp, 0, 4.0 * sy, 0.55 * sz, CHROME, Mat.Metal, { shape = CYL, refl = 0.2, noShadow = true })
	do
		local plateH = math.max(0.3, 0.35 * sy)
		local valTop = 4.5 * sy
		local valH = math.max(0.4 * sy, plateH + 0.04 * sy)
		local valBot = valTop - valH
		local valY = (valTop + valBot) / 2
		P(m, "Valance", spanW, valH, 0.08 * sz, 0, valY, front - 0.04 * sz, WOOD, Mat.Wood)
		-- arch: stepped underside, sides hang lower and the centre rises, suggesting the curved valance.
		-- Per cubby the steps were k=1,2 (left) and k=5,6 (right). Step 6 of cubby i and step 1 of cubby i+1
		-- (both drop 0.1) touch opposite faces of the divider between them, so they become one piece across it;
		-- same for step 5 of i and step 2 of i+1 (drop 0.05). End steps at the bank ends stay as they were.
		local seg = innerW / 6
		local sw = seg + 0.002
		local function stepX(i, k)
			local x = -w / 2 + (i - 0.5) * lw
			return x - innerW / 2 + (k - 0.5) * seg
		end
		local function archPiece(name, drop, x0, x1)
			drop *= sy
			P(m, name, x1 - x0, drop, 0.08 * sz, (x0 + x1) / 2, valBot - drop / 2, front - 0.04 * sz, WOOD, Mat.Wood, { noShadow = true })
		end
		archPiece("ArchStep1_1", 0.1, stepX(1, 1) - sw / 2, stepX(1, 1) + sw / 2)
		archPiece("ArchStep1_2", 0.05, stepX(1, 2) - sw / 2, stepX(1, 2) + sw / 2)
		archPiece("ArchStep" .. n .. "_5", 0.05, stepX(n, 5) - sw / 2, stepX(n, 5) + sw / 2)
		archPiece("ArchStep" .. n .. "_6", 0.1, stepX(n, 6) - sw / 2, stepX(n, 6) + sw / 2)
		for i = 1, n - 1 do
			archPiece("ArchStep" .. i .. "_6", 0.1, stepX(i, 6) - sw / 2, stepX(i + 1, 1) + sw / 2)
			archPiece("ArchStep" .. i .. "_5", 0.05, stepX(i, 5) - sw / 2, stepX(i + 1, 2) + sw / 2)
		end
	end
	P(m, "TopShelf", spanW, 0.08 * sy, d - 0.1 * sz, 0, 6.5 * sy, d / 2, WOOD, Mat.Wood)

	for i, pl in ipairs(names) do
		local x = -w / 2 + (i - 0.5) * lw
		local green = (i + (e.colorShift or 0)) % 2 == 1
		local jc, nc = green and GREEN or GOLD, green and GOLD or GREEN

		-- 1. shoe shelf at ~0.5 with court shoes
		-- rb64b: ShoeShelf is one merged strip for the whole bank (see above)
		shoe("LowShoe" .. i .. "L", x - 0.3 * sx, 0.54 * sy, d / 2 + 0.05 * sz, 85 + 5 * ((i % 3) - 1), i % 3 == 0 and "#1A1A1A" or "#F2F2F2")
		shoe("LowShoe" .. i .. "R", x + 0.3 * sx, 0.54 * sy, d / 2 - 0.05 * sz, 95 - 4 * (i % 3), i % 3 == 0 and "#1A1A1A" or "#F2F2F2")

		-- 2. open hanging bay: chrome rod at ~4.0, hangers, green/gold jersey, gear, mesh organizer
		local rodY = 4.0 * sy
		-- rb64b: Rod is one merged rod for the whole bank (see above)
		for k, hx in ipairs({ -0.5, 0, 0.5 }) do
			local hxp = x + hx * sx
			P(m, "HangerHook" .. i .. "_" .. k, 0.03 * sp, 0.18 * sy, 0.03 * sp, hxp, rodY - 0.08 * sy, 0.55 * sz, CHROME, Mat.Metal, { noShadow = true })
			P(m, "HangerBar" .. i .. "_" .. k, 0.8 * sx, 0.03 * sy, 0.04 * sz, hxp, rodY - 0.2 * sy, 0.55 * sz, k == 2 and "#E8E4DA" or CHROME, Mat.SmoothPlastic, { noShadow = true })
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
		-- rb64b: Valance is one merged strip for the whole bank (see above)
		-- rb64b: arch steps are built before the loop (steps beside each divider merged across it)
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
		P(m, "CabinetPanelFrame" .. i, doorW - 0.2 * sx, 0.025 * sy, 0.012 * sz, x, doorTop - 0.12 * sy, front + 0.076 * sz, WOOD_EDGE, Mat.Wood, { noShadow = true })
		P(m, "CabinetPanelFrameB" .. i, doorW - 0.2 * sx, 0.025 * sy, 0.012 * sz, x, doorBot + 0.12 * sy, front + 0.076 * sz, WOOD_EDGE, Mat.Wood, { noShadow = true })
		for _, hy in ipairs({ doorBot + 0.25 * sy, doorTop - 0.25 * sy }) do
			P(m, "CabinetHinge" .. i, 0.06 * sx, 0.16 * sy, 0.03 * sz, x + doorW / 2 - 0.02 * sx, hy, front + 0.085 * sz, CHROME, Mat.Metal, { refl = 0.2, noShadow = true })
		end
		local pullX = x - doorW / 2 + 0.12 * sx
		P(m, "CabinetPull" .. i, 0.05 * sp, 0.55 * sy, 0.05 * sp, pullX, doorY, front + 0.15 * sz, CHROME, Mat.Metal, { refl = 0.25, noShadow = true })
		for _, py in ipairs({ doorY - 0.24 * sy, doorY + 0.24 * sy }) do
			P(m, "CabinetPullPost" .. i, 0.04 * sp, 0.04 * sp, 0.08 * sz, pullX, py, front + 0.11 * sz, CHROME, Mat.Metal, { noShadow = true })
		end
		-- white binder standing beside the cabinet door (photo)
		local gapSide = (innerW - doorW) / 2
		if gapSide >= 0.05 * sx then
			P(m, "Binder" .. i, math.min(0.1 * sx, gapSide * 0.8), 1.1 * sy, 0.9 * sz, x + doorW / 2 + gapSide / 2, doorBot + 0.55 * sy, front - 0.5 * sz, "#F4F4F0")
		end

		-- 5. open top shelf ~6.5 with MASON cardboard boxes
		-- rb64b: TopShelf is one merged strip for the whole bank (see above)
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

		-- rbLOCK fix 7: shoes + foam rollers back on top of the bank (photos 5 and 6 show them); removed in rb64b.
		-- One part per shoe (was 3) to keep the part count down.
		local topC = ({ "#F2F2F2", "#1A1A1A", "#F2F2F2", "#E8E4DA" })[(i - 1) % 4 + 1]
		P(m, "TopShoe" .. i .. "L", 0.44 * sp, 0.36 * sp, 0.95 * sp, x - 0.3 * sx, h + 0.18 * sp, d / 2 + 0.08 * sz, topC, nil, { rot = CFrame.Angles(0, math.rad(80 + 6 * ((i % 3) - 1)), 0) })
		P(m, "TopShoe" .. i .. "R", 0.44 * sp, 0.36 * sp, 0.95 * sp, x + 0.3 * sx, h + 0.18 * sp, d / 2 - 0.08 * sz, topC, nil, { rot = CFrame.Angles(0, math.rad(100 - 4 * (i % 3)), 0) })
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

return CubbyLockers
