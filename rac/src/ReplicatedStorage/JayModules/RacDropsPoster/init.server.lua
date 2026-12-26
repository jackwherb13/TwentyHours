-- Script (RunContext = Server): ReplicatedStorage/JayModules/RacDropsPoster/init.server.lua
-- rbPOSTER: "ChestDropsPoster" - chest drop odds board in Hallway West, by the Athletic Training room.
-- Gabe (9:25 PM): poster with all chest items, rarities and drop chances, big and readable, tier colours.
-- Gabe (9:26 PM): "not near spawn, in the hallway by training room."
--
-- Placement: the Athletic Training entrance is the double door at the west end of the Athletic Recovery
-- corridor (door around X -7.1, Z -7.7). Walking toward that door, the right-hand wall is the corridor's
-- south wall. The poster hangs on that wall, just before the door.
-- It is its own anchored, non-colliding thin part; nothing in the training room is moved or reparented.
-- Runtime raycasts snap it flush to the visible wall face and check the footprint is clear.
--
-- Content is built at runtime from the live loot table (RacBoostItems/Config.LootChests.Pool, filtered the
-- same way the server roll filters it via Logic.buildActivePool) and RacBoostItems/Rarity tiers/colours.
-- Those modules are only read. Icons are flat 2D tier-coloured markers (no ViewportFrame, so nothing can
-- render self-lit in the dark). SurfaceGui LightInfluence = 1, no Neon, no lights.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")
local RunService = game:GetService("RunService")

if not RunService:IsServer() then
	return
end

local Modules = ReplicatedStorage:WaitForChild("JayModules")

local POSTER_NAME = "ChestDropsPoster"
local FOLDER_NAME = "RacDropsPoster"
-- posterfix (Dec 23 2026): the board was 6.4 wide centred at X 1.6 (X -1.60..4.80). Its left 0.67 studs
-- (X -1.60..-0.93) sat behind the TrainingShellCorner_EastNorth column, which sticks out to Z -11.57 in front of
-- the poster face (Z -12.05), so the left edge of the title, item names and legend was hidden.
-- New board: left edge X -0.70 (0.23 clear of the column face at X -0.93), right edge X 6.40
-- (0.55 clear of the panel/opening on the wall at X 6.95). Same height and centre height.
local WIDTH = 7.1
-- posterbig (Dec 23 1:31 PM): Gabe: lettering still way too small. Board grows UP/DOWN only (same X -0.70..6.40,
-- clear of the corner column on the left and the hint closet opening on the right): Y 0.25..8.35.
local HEIGHT = 8.1 -- recovery corridor ceiling is about 8.58
local THICK = 0.08
local CENTER_Y = 4.3
local TARGET_X = 2.85 -- centre; left edge -0.70, right edge 6.40
local HALL_Z = -7.6 -- middle of the Athletic Recovery corridor
local SEARCH_DIR = Vector3.new(0, 0, -1) -- toward the corridor south wall (player's right when facing the door)
local SEARCH_DIST = 10
local PPS = 100 -- SurfaceGui pixels per stud
local WALL_GAP = 0.08 -- posterbig: gap between wall face and back of board (fallback face Z -12.15 vs real wall face -12.13)
local part_gap_log = WALL_GAP

local function fmt(v)
	return string.format("%.2f,%.2f,%.2f", v.X, v.Y, v.Z)
end

local function tryRequire(parent, name)
	local ok, mod = pcall(function()
		local m = parent and parent:WaitForChild(name, 10)
		return m and require(m)
	end)
	if ok and type(mod) == "table" then
		return mod
	end
	return nil
end

-- ---------- loot rows (live data) ----------
local function buildRows()
	local boost = Modules:WaitForChild("RacBoostItems", 15)
	local Config = tryRequire(boost, "Config")
	local Logic = tryRequire(boost, "Logic")
	local Rarity = tryRequire(boost, "Rarity")
	local Items = tryRequire(Modules, "Items")
	local pool = Config and Config.LootChests and Config.LootChests.Pool
	if type(pool) ~= "table" then
		return nil, 0, "no_pool"
	end
	local active, total = {}, 0
	if Logic and type(Logic.buildActivePool) == "function" then
		local ok, a, _, t = pcall(Logic.buildActivePool, pool, Items)
		if ok and type(a) == "table" then
			active, total = a, tonumber(t) or 0
		end
	end
	if #active == 0 then
		for _, e in ipairs(pool) do
			local id = type(e) == "table" and e.itemId
			local w = type(e) == "table" and tonumber(e.weight) or 0
			local registered = true
			if Items and type(id) == "string" then
				registered = (type(Items.Labels) == "table" and Items.Labels[id] ~= nil) or Items[id] ~= nil
			end
			if type(id) == "string" and w > 0 and registered then
				table.insert(active, { itemId = id, rarity = e.rarity, weight = w })
				total += w
			end
		end
	end
	if #active == 0 or total <= 0 then
		return nil, 0, "empty_pool"
	end
	local rows = {}
	for _, e in ipairs(active) do
		local tier = "COMMON"
		if Rarity and type(Rarity.resolve) == "function" then
			local ok, t = pcall(Rarity.resolve, e.itemId, e.rarity, pool)
			if ok and type(t) == "string" then
				tier = t
			end
		elseif type(e.rarity) == "string" then
			tier = string.upper(e.rarity)
		end
		local color = Color3.fromRGB(176, 176, 176)
		local order = 1
		if Rarity and type(Rarity.Tiers) == "table" and Rarity.Tiers[tier] then
			color = Rarity.Tiers[tier].Color3 or color
			order = Rarity.Tiers[tier].order or order
		end
		local label = e.itemId
		if Items and type(Items.Labels) == "table" and type(Items.Labels[e.itemId]) == "string" then
			label = Items.Labels[e.itemId]
		end
		table.insert(rows, {
			itemId = e.itemId,
			label = label,
			tier = tier,
			color = color,
			order = order,
			pct = e.weight / total * 100,
		})
	end
	table.sort(rows, function(a, b)
		if a.order ~= b.order then
			return a.order > b.order -- Legendary first
		end
		if math.abs(a.pct - b.pct) > 1e-6 then
			return a.pct > b.pct
		end
		return a.label < b.label
	end)
	local tiers = {}
	if Rarity and type(Rarity.Tiers) == "table" then
		for name, t in pairs(Rarity.Tiers) do
			table.insert(tiers, { name = name, color = t.Color3, order = t.order or 0 })
		end
		table.sort(tiers, function(a, b)
			return a.order > b.order
		end)
	end
	return rows, #active, "ok", tiers
end

-- ---------- placement ----------
local function rayParams()
	local p = RaycastParams.new()
	p.FilterType = Enum.RaycastFilterType.Exclude
	p.RespectCanCollide = false
	local excl = {}
	for _, pl in ipairs(game:GetService("Players"):GetPlayers()) do
		if pl.Character then
			table.insert(excl, pl.Character)
		end
	end
	local f = Workspace:FindFirstChild(FOLDER_NAME)
	if f then
		table.insert(excl, f)
	end
	p.FilterDescendantsInstances = excl
	return p
end

-- nearest visible surface (skip fully invisible collider parts) from origin along dir
local function visibleHit(origin, dir, params)
	local from = origin
	local travelled = 0
	for _ = 1, 8 do
		local hit = Workspace:Raycast(from, dir * (SEARCH_DIST - travelled), params)
		if not hit then
			return nil
		end
		local inst = hit.Instance
		if inst and inst:IsA("BasePart") and inst.Transparency >= 0.95 then
			travelled += (hit.Position - from).Magnitude + 0.02
			from = hit.Position + dir * 0.02
			if travelled >= SEARCH_DIST then
				return nil
			end
		else
			return hit
		end
	end
	return nil
end

local function placePoster(folder)
	local params = rayParams()
	local best = nil
	for _, dx in ipairs({ 0, -0.6, 0.6, -1.2, 1.2 }) do
		local origin = Vector3.new(TARGET_X + dx, CENTER_Y, HALL_Z)
		local hit = visibleHit(origin, SEARCH_DIR, params)
		if hit and math.abs(hit.Normal.Z) > 0.8 then
			-- footprint check: rays across the poster width/height should hit the same plane (+-0.15)
			local okCount, total = 0, 0
			for _, ox in ipairs({ -WIDTH / 2 + 0.3, 0, WIDTH / 2 - 0.3 }) do
				for _, oy in ipairs({ -HEIGHT / 2 + 0.3, 0, HEIGHT / 2 - 0.3 }) do
					total += 1
					local o = Vector3.new(TARGET_X + dx + ox, CENTER_Y + oy, HALL_Z)
					local h = visibleHit(o, SEARCH_DIR, params)
					if h and math.abs(h.Position.Z - hit.Position.Z) <= 0.15 and math.abs(h.Normal.Z) > 0.8 then
						okCount += 1
					end
				end
			end
			local cand = { dx = dx, hit = hit, ok = okCount, total = total }
			if not best or cand.ok > best.ok then
				best = cand
			end
			if okCount == total then
				break
			end
		end
	end
	return best
end

-- ---------- drawing ----------
local function frame(parent, name, pos, size, color, transparency)
	local f = Instance.new("Frame")
	f.Name = name
	f.BorderSizePixel = 0
	f.BackgroundColor3 = color
	f.BackgroundTransparency = transparency or 0
	f.Position = pos
	f.Size = size
	f.Parent = parent
	return f
end

local function label(parent, name, pos, size, text, color, font, align)
	local t = Instance.new("TextLabel")
	t.Name = name
	t.BackgroundTransparency = 1
	t.Position = pos
	t.Size = size
	t.Font = font or Enum.Font.GothamBold
	t.TextScaled = true
	t.TextColor3 = color
	t.TextXAlignment = align or Enum.TextXAlignment.Left
	t.Text = text
	-- postersize (Dec 23 6:34 PM): TextScaled turns wrapping on implicitly; forcing TextWrapped = false AFTER it
	-- (added in posterfix) left the text at the default ~14 px instead of filling the label. Keep wrapping on;
	-- labels are wide enough that no text wraps, and long names shrink to fit the width.
	t.TextWrapped = true
	t.TextTruncate = Enum.TextTruncate.None
	t.Parent = parent
	return t
end

-- posterscale (Dec 23 1:54 PM): no UITextSizeConstraint. The old MaxTextSize caps (100 px here, 34-40 px before)
-- are pixel limits, so on a canvas with more pixels than assumed they hold TextScaled text at a tiny fixed size.
-- Unconstrained TextScaled fills the scale-sized label regardless of the canvas pixel size.
-- postersize: generous cap only as a safety net (well above any label height on this board).
local function maxText(t)
	local c = Instance.new("UITextSizeConstraint")
	c.MaxTextSize = 400
	c.MinTextSize = 8
	c.Parent = t
	return t
end

-- posterbig (Dec 23 2026): bigger lettering. Scale-unit layout, one column of 10 tall rows on the taller board.
-- The RARITY text column and the legend are cut: the item NAME is drawn in its rarity colour
-- (RacBoostItems/Rarity.Tiers, the same table the chest wheel uses). Chance shown without decimals.
local function drawPoster(part, face, rows, tiers)
	local gui = Instance.new("SurfaceGui")
	gui.Name = "ChestDropsGui"
	gui.Face = face
	gui.LightInfluence = 1
	gui.Brightness = 1
	gui.AlwaysOnTop = false
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = PPS
	gui.Parent = part

	local paper = frame(gui, "Paper", UDim2.fromScale(0, 0), UDim2.fromScale(1, 1), Color3.fromRGB(22, 22, 26))
	local border = Instance.new("UIStroke")
	border.Color = Color3.fromRGB(214, 210, 198)
	border.Thickness = 6
	border.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	border.Parent = paper
	local inset = frame(paper, "InnerBorder", UDim2.fromScale(0.018, 0.016), UDim2.fromScale(0.964, 0.968), Color3.fromRGB(22, 22, 26))
	local ib = Instance.new("UIStroke")
	ib.Color = Color3.fromRGB(120, 116, 106)
	ib.Thickness = 2
	ib.Parent = inset

	local hdr = Color3.fromRGB(170, 168, 160)
	local L, RW = 0.03, 0.94
	-- columns as fractions of the content width
	-- shared column widths (fractions of the content width), same for header and every row
	local nameX, nameW = 0.030, 0.600
	local tierX, tierW = 0.645, 0.205
	local pctX, pctW = 0.862, 0.133

	local function cell(parent, name, x, w, h, text, color, font, align)
		local t = label(parent, name, UDim2.fromScale(x, 0.5), UDim2.fromScale(w, h), text, color, font, align)
		t.AnchorPoint = Vector2.new(0, 0.5)
		t.TextYAlignment = Enum.TextYAlignment.Center
		maxText(t)
		return t
	end

	-- title ~12% of board height
	local title = label(paper, "Title", UDim2.fromScale(0.03, 0.012), UDim2.fromScale(0.94, 0.120), "CHEST DROPS", Color3.fromRGB(245, 242, 232), Enum.Font.GothamBlack, Enum.TextXAlignment.Center)
	maxText(title)
	frame(paper, "TitleRule", UDim2.fromScale(0.03, 0.138), UDim2.fromScale(0.94, 0.005), Color3.fromRGB(214, 210, 198))

	local headY, headH = 0.146, 0.050
	local rowsTop, rowsBot = 0.200, 0.990
	local head = frame(paper, "Header", UDim2.fromScale(L, headY), UDim2.fromScale(RW, headH), Color3.fromRGB(22, 22, 26), 1)
	cell(head, "HeadItem", nameX, nameW, 0.80, "ITEM", hdr, Enum.Font.GothamBold)
	cell(head, "HeadTier", tierX, tierW, 0.80, "RARITY", hdr, Enum.Font.GothamBold)
	cell(head, "HeadPct", pctX, pctW, 0.80, "CHANCE", hdr, Enum.Font.GothamBold, Enum.TextXAlignment.Right)

	local n = math.max(#rows, 1)
	local rowH = (rowsBot - rowsTop) / n
	for i, r in ipairs(rows) do
		local y = rowsTop + (i - 1) * rowH
		local row = frame(paper, "Row_" .. r.itemId, UDim2.fromScale(L, y + rowH * 0.05), UDim2.fromScale(RW, rowH * 0.90), Color3.fromRGB(34, 34, 40), (i % 2 == 0) and 0.25 or 0)
		frame(row, "TierStripe", UDim2.fromScale(0, 0), UDim2.fromScale(0.014, 1), r.color)
		cell(row, "ItemName", nameX, nameW, 0.84, r.label, r.color, Enum.Font.GothamBold)
		-- rarity in its tier colour (r.color = RacBoostItems/Rarity.Tiers[tier].Color3, same table as the chest wheel)
		cell(row, "TierName", tierX, tierW, 0.84, r.tier, r.color, Enum.Font.GothamBlack)
		cell(row, "Chance", pctX, pctW, 0.84, string.format("%d%%", math.floor(r.pct + 0.5)), Color3.fromRGB(245, 243, 236), Enum.Font.GothamBlack, Enum.TextXAlignment.Right)
	end
end

local function build()
	-- exactly one poster
	for _, d in ipairs(Workspace:GetDescendants()) do
		if d.Name == POSTER_NAME then
			d:Destroy()
		end
	end
	local folder = Workspace:FindFirstChild(FOLDER_NAME)
	if not folder then
		folder = Instance.new("Folder")
		folder.Name = FOLDER_NAME
		folder.Parent = Workspace
	end

	local rows, count, why, tiers = buildRows()
	if not rows then
		warn("RACPOSTER|drops|FAIL|" .. tostring(why))
		return
	end

	local best = placePoster(folder)
	local faceZ, normal
	if best then
		normal = best.hit.Normal
		faceZ = best.hit.Position.Z
	else
		normal = Vector3.new(0, 0, 1)
		faceZ = -12.15 -- corridor face of the south wall, right of the training-room door
	end
	-- Right-hand wall as you face the training-room door from the recovery corridor.
	local cx = TARGET_X + (best and best.dx or 0)
	local n = Vector3.new(0, 0, 1) -- face into the corridor
	-- posterbig: back of the board at least 0.05 off the wall face (was 0.02) so it never z-fights
	local center = Vector3.new(cx, CENTER_Y, faceZ) + n * (THICK / 2 + WALL_GAP)
	part_gap_log = WALL_GAP

	local part = Instance.new("Part")
	part.Name = POSTER_NAME
	part.Anchored = true
	part.CanCollide = true
	part.CanQuery = true
	part.CanTouch = false
	part.CastShadow = false
	part.Material = Enum.Material.SmoothPlastic
	part.Color = Color3.fromRGB(22, 22, 26)
	part.Size = Vector3.new(WIDTH, HEIGHT, THICK)
	-- Front face looks along the wall normal, into the hallway.
	part.CFrame = CFrame.lookAt(center, center + n)
	part.Parent = folder

	drawPoster(part, Enum.NormalId.Front, rows, tiers)

	print(string.format(
		"RACPOSTER|drops|pos=%s|face=%s|rows=%d|snap=%s|footprint=%s|size=%.1fx%.1f|x=%.2f..%.2f|layout=postersize|wrap=on|namecolor=rarity|raritycol=on|gap=%.2f",
		fmt(center),
		fmt(n),
		count,
		best and ("hit:" .. best.hit.Instance:GetFullName()) or "fallback",
		best and string.format("%d/%d", best.ok, best.total) or "n/a",
		WIDTH,
		HEIGHT,
		center.X - WIDTH / 2,
		center.X + WIDTH / 2,
		part_gap_log
	))
	for _, r in ipairs(rows) do
		print(string.format("RACPOSTER|row|%s|%s|%.1f%%", r.itemId, r.tier, r.pct))
	end
end

local function waitReady()
	local t0 = os.clock()
	while Workspace:GetAttribute("RacFloor1Ready") ~= true and os.clock() - t0 < 25 do
		task.wait(0.25)
	end
	-- Training shell walls are built after floor 1. Wait until they exist so the poster snaps to the real wall.
	while os.clock() - t0 < 40 do
		local details = Workspace:FindFirstChild("RacDetails")
		local training = details and details:FindFirstChild("AthleticTraining")
		if training and training:FindFirstChild("TrainingShellFill") then
			break
		end
		task.wait(0.25)
	end
	task.wait(0.5)
end

task.spawn(function()
	waitReady()
	local ok, err = pcall(build)
	if not ok then
		warn("RACPOSTER|drops|ERROR|" .. tostring(err))
	end
end)
