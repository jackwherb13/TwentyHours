-- Script (RunContext = Server): ReplicatedStorage/JayModules/RacVapeOffice  (Grok Bot, Dec 16 2026; baked Dec 17 2026)
-- Gabe (11:14 PM PT): "put the vape item in jays office".  (11:25 PM PT): "make a little drawer you have to get it out of".
-- Gabe (Dec 17, 7:59 AM PT): "make it so that all of your changes are actually in the files of the game and dont just happen
-- whenever the game starts so that i can adjust them when im flying around."
--
-- The drawer chest now lives in the place as Workspace.VapeDrawerChest (Rojo: src/Workspace/VapeDrawerChest.rbxmx): housing
-- (plinth, bottom, sides, back, top) + DrawerTray (bottom, 3 low sides, DrawerFront, metal Pull) + ProximityPrompt
-- "VapeDrawerPrompt" ("Open" / "Drawer") + creak Sound on the Pull. On Play this script ADOPTS that model wherever Gabe
-- moved/rotated it in Studio (never deleted or rebuilt):
--   * the Geek Bar (Workspace.JayPickups.Pickup_JaysGeekBar, ItemId JaysGeekBar, an edit-time pickup saved in the place) is
--     tucked onto the TrayBottom at the tray's current Studio CFrame;
--   * the tray + Geek Bar slide along the chest's own current facing axis (Housing.Back -> DrawerFront) when opened/closed,
--     with a small creak (rbxassetid://9112893331);
--   * the Geek Bar's PickupPrompt is disabled while the drawer is closed and enabled once it is open.
-- Fallback only if Workspace.VapeDrawerChest is missing: build the same chest procedurally at the first clear spot inside
-- Workspace.RAC_Tour.NorthEast2.JayOffice (RacNorthEast2's room).
-- No lights, no Neon, no other script edited. Logs: RACVAPE|...  _G.__RAC_BAKE_SIM is set only by the box bake tool (Lune).

local CollectionService = game:GetService("CollectionService")

local SIM = rawget(_G, "__RAC_BAKE_SIM") == true
local SLIDE = 1.5
local TWEEN_TIME = 0.55
local CREAK_ID = "rbxassetid://9112893331"
local CHEST_NAME = "VapeDrawerChest"
-- Baked spot (west wall, south end of JayOffice, front facing into the room toward world -X; floor top Y 0.06).
local BAKE_POS = Vector3.new(133.35, 0.06, -121.00)
local BAKE_FRONT = Vector3.new(-1, 0, 0)

local function log(fmt, ...)
	print("RACVAPE|" .. string.format(fmt, ...))
end
local function v3(v)
	return string.format("%.2f,%.2f,%.2f", v.X, v.Y, v.Z)
end

local function partsOf(inst)
	local parts = {}
	if inst:IsA("BasePart") then
		table.insert(parts, inst)
	end
	for _, p in ipairs(inst:GetDescendants()) do
		if p:IsA("BasePart") then
			table.insert(parts, p)
		end
	end
	return parts
end

local function partBox(p)
	local cf, s = p.CFrame, p.Size / 2
	local e = Vector3.new(
		math.abs(cf.RightVector.X) * s.X + math.abs(cf.UpVector.X) * s.Y + math.abs(cf.LookVector.X) * s.Z,
		math.abs(cf.RightVector.Y) * s.X + math.abs(cf.UpVector.Y) * s.Y + math.abs(cf.LookVector.Y) * s.Z,
		math.abs(cf.RightVector.Z) * s.X + math.abs(cf.UpVector.Z) * s.Y + math.abs(cf.LookVector.Z) * s.Z
	)
	return p.Position - e, p.Position + e
end

local function boundsOf(inst)
	local lo, hi
	for _, p in ipairs(partsOf(inst)) do
		local a, b = partBox(p)
		lo = lo and lo:Min(a) or a
		hi = hi and hi:Max(b) or b
	end
	return lo, hi
end

local WOOD = Color3.fromRGB(112, 78, 50)
local WOOD_DARK = Color3.fromRGB(84, 58, 38)
local TRAY_WOOD = Color3.fromRGB(150, 112, 74)
local METAL = Color3.fromRGB(120, 122, 126)

local function mkPart(parent, name, size, cf, color, material, collide)
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material or Enum.Material.Wood
	p.Anchored = true
	p.CanCollide = collide ~= false
	p.CanTouch = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

-- Chest dimensions (local: +Z = front, where the tray slides out).
local W, D = 2.2, 1.9 -- outer width (X), depth (Z)
local baseH = 0.15 -- plinth
local sideT, backT, topT = 0.1, 0.1, 0.1
local trayBottomT, trayWallT, frontT = 0.08, 0.06, 0.1
local trayWallH = 0.3
local function chestHeight(innerH)
	return baseH + sideT + trayBottomT + innerH + topT
end

-- Build the chest at base (floor level, LookVector = -front). Returns the unparented Model.
local function buildChest(base, innerH)
	local trayBottomY = baseH + sideT -- tray bottom rests on top of the housing bottom
	local trayBottomTop = trayBottomY + trayBottomT -- vape rests here
	local topUnder = trayBottomTop + innerH
	local H = topUnder + topT
	local frontFaceZ = D / 2 -- front face outer plane (closed)

	local chest = Instance.new("Model")
	chest.Name = CHEST_NAME
	local housing = Instance.new("Model")
	housing.Name = "Housing"
	housing.Parent = chest
	local plinth = mkPart(housing, "Plinth", Vector3.new(W - 0.2, baseH, D - 0.2), base * CFrame.new(0, baseH / 2, 0), WOOD_DARK, Enum.Material.Wood, true)
	mkPart(housing, "Bottom", Vector3.new(W, sideT, D), base * CFrame.new(0, baseH + sideT / 2, 0), WOOD, Enum.Material.Wood, true)
	mkPart(housing, "SideLeft", Vector3.new(sideT, H - baseH, D), base * CFrame.new(-(W - sideT) / 2, baseH + (H - baseH) / 2, 0), WOOD, Enum.Material.Wood, true)
	mkPart(housing, "SideRight", Vector3.new(sideT, H - baseH, D), base * CFrame.new((W - sideT) / 2, baseH + (H - baseH) / 2, 0), WOOD, Enum.Material.Wood, true)
	mkPart(housing, "Back", Vector3.new(W - 2 * sideT, H - baseH, backT), base * CFrame.new(0, baseH + (H - baseH) / 2, -(D - backT) / 2), WOOD, Enum.Material.Wood, true)
	mkPart(housing, "Top", Vector3.new(W + 0.1, topT, D + 0.1), base * CFrame.new(0, topUnder + topT / 2, 0), WOOD_DARK, Enum.Material.Wood, true)

	local tray = Instance.new("Model")
	tray.Name = "DrawerTray"
	tray.Parent = chest
	local innerW = W - 2 * sideT
	local trayW = innerW - 0.06
	local trayBackZ = -(D / 2 - backT) + 0.04
	local trayFrontZ = frontFaceZ - frontT -- inner face of the front
	local trayD = trayFrontZ - trayBackZ
	local trayCZ = (trayFrontZ + trayBackZ) / 2
	mkPart(tray, "TrayBottom", Vector3.new(trayW, trayBottomT, trayD), base * CFrame.new(0, trayBottomY + trayBottomT / 2, trayCZ), TRAY_WOOD, Enum.Material.Wood, false)
	local wallY = trayBottomTop + trayWallH / 2
	mkPart(tray, "TraySideLeft", Vector3.new(trayWallT, trayWallH, trayD), base * CFrame.new(-(trayW - trayWallT) / 2, wallY, trayCZ), TRAY_WOOD, Enum.Material.Wood, false)
	mkPart(tray, "TraySideRight", Vector3.new(trayWallT, trayWallH, trayD), base * CFrame.new((trayW - trayWallT) / 2, wallY, trayCZ), TRAY_WOOD, Enum.Material.Wood, false)
	mkPart(tray, "TrayBack", Vector3.new(trayW, trayWallH, trayWallT), base * CFrame.new(0, wallY, trayBackZ + trayWallT / 2), TRAY_WOOD, Enum.Material.Wood, false)
	local frontH = topUnder - baseH - 0.04
	local front = mkPart(tray, "DrawerFront", Vector3.new(innerW - 0.04, frontH, frontT), base * CFrame.new(0, baseH + 0.02 + frontH / 2, frontFaceZ - frontT / 2), WOOD_DARK, Enum.Material.Wood, true)
	local pullY = baseH + 0.02 + frontH * 0.55
	mkPart(tray, "PullPostL", Vector3.new(0.06, 0.06, 0.16), base * CFrame.new(-0.25, pullY, frontFaceZ + 0.08), METAL, Enum.Material.Metal, false)
	mkPart(tray, "PullPostR", Vector3.new(0.06, 0.06, 0.16), base * CFrame.new(0.25, pullY, frontFaceZ + 0.08), METAL, Enum.Material.Metal, false)
	local pull = mkPart(tray, "Pull", Vector3.new(0.62, 0.07, 0.07), base * CFrame.new(0, pullY, frontFaceZ + 0.16), METAL, Enum.Material.Metal, false)
	tray.PrimaryPart = front
	chest.PrimaryPart = plinth

	local creak = Instance.new("Sound")
	creak.Name = "DrawerSlideSound"
	creak.SoundId = CREAK_ID
	creak.Volume = 0.45
	creak.RollOffMaxDistance = 30
	creak.Parent = pull

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "VapeDrawerPrompt"
	prompt.ActionText = "Open"
	prompt.ObjectText = "Drawer"
	prompt.RequiresLineOfSight = false
	prompt.MaxActivationDistance = 7
	prompt.HoldDuration = 0
	prompt.Parent = pull
	return chest
end

if SIM then
	-- bake tool: the chest exactly as it goes into src/Workspace/VapeDrawerChest.rbxmx
	local chest = buildChest(CFrame.lookAt(BAKE_POS, BAKE_POS - BAKE_FRONT), 1.25)
	chest.Parent = workspace
	return
end

-- Fallback: procedural placement inside JayOffice (only when Workspace.VapeDrawerChest is missing).
local function buildFallbackChest(model, vapeH)
	local tour = workspace:WaitForChild("RAC_Tour", 120)
	local ne2 = tour and tour:WaitForChild("NorthEast2", 120)
	local jay = ne2 and ne2:WaitForChild("JayOffice", 120)
	if not jay then
		error("Workspace.VapeDrawerChest missing and Workspace.RAC_Tour.NorthEast2.JayOffice not found; vape left where it was")
	end
	jay:WaitForChild("FlippedDesk", 60)
	task.wait(6) -- let RacNorthEast2 finish building / moving loose props (JAYPATH)
	local carpet = jay:FindFirstChild("Carpet")
	local cLo, cHi = boundsOf(carpet or jay)
	local floorY = cHi.Y
	local room = { minX = cLo.X - 0.1, maxX = cHi.X + 0.1, minZ = cLo.Z - 0.1, maxZ = cHi.Z + 0.1 }
	log("OFFICE %s|interior x %.2f..%.2f z %.2f..%.2f|floor top Y %.2f", jay:GetFullName(), room.minX, room.maxX, room.minZ, room.maxZ, floorY)
	local innerH = math.max(1.25, vapeH + 0.2)
	local H = chestHeight(innerH)
	local candidates = {
		{ "west wall, south end, front facing into the room (-X)", room.maxX - 0.2 - D / 2, room.minZ + 1.5, Vector3.new(-1, 0, 0) },
		{ "south wall, west end, front facing north", room.maxX - 2.6, room.minZ + 0.2 + D / 2, Vector3.new(0, 0, 1) },
		{ "west wall, middle, front facing -X", room.maxX - 0.2 - D / 2, room.minZ + 3.4, Vector3.new(-1, 0, 0) },
		{ "south wall, middle-west, front facing north", room.maxX - 4.6, room.minZ + 0.2 + D / 2, Vector3.new(0, 0, 1) },
		{ "east wall, south end, front facing +X", room.minX + 0.2 + D / 2, room.minZ + 4.2, Vector3.new(1, 0, 0) },
	}
	local ignoreNames = { Carpet = true, Paper = true, Folder = true, Stain = true, Book = true, WallDrip = true, WallBase = true, WallFinish = true }
	local function clearBox(cf, size)
		local op = OverlapParams.new()
		op.FilterType = Enum.RaycastFilterType.Exclude
		op.FilterDescendantsInstances = { model }
		op.RespectCanCollide = false
		local blockers = {}
		for _, h in ipairs(workspace:GetPartBoundsInBox(cf, size, op)) do
			if not ignoreNames[h.Name] and (h.Transparency < 0.95 or h.CanCollide) then
				local _, b = partBox(h)
				if b.Y > floorY + 0.2 then table.insert(blockers, h:GetFullName()) end
			end
		end
		return #blockers == 0, blockers
	end
	for _, c in ipairs(candidates) do
		local pos = Vector3.new(c[2], floorY, c[3])
		local cf = CFrame.lookAt(pos, pos - c[4]) -- LookVector = -front, so local +Z = front
		local centre = cf * CFrame.new(0, (H + 0.1) / 2 + 0.05, (SLIDE + 1.2) / 2)
		local okClear, blockers = clearBox(centre, Vector3.new(W + 0.2, H, D + SLIDE + 1.2))
		if okClear then
			local chest = buildChest(cf, innerH)
			chest:SetAttribute("RacRuntimeBuilt", true)
			chest.Parent = workspace
			log("FALLBACK chest built procedurally|%s|centre %.2f,%.2f", c[1], c[2], c[3])
			return chest
		end
		log("SPOT blocked %s|by %s", c[1], table.concat(blockers, ", "))
	end
	error("no clear spot for the drawer chest in Jay's office; vape left where it was")
end

task.spawn(function()
	local ok, err = pcall(function()
		-- 1. the vape pickup
		local model
		local jp = workspace:FindFirstChild("JayPickups") or workspace:WaitForChild("JayPickups", 30)
		if jp then
			model = jp:FindFirstChild("Pickup_JaysGeekBar")
		end
		if not model then
			for _, inst in ipairs(CollectionService:GetTagged("JayPickup")) do
				if inst:GetAttribute("ItemId") == "JaysGeekBar" and inst:IsDescendantOf(workspace) then
					model = inst
					break
				end
			end
		end
		if not model then
			for _, inst in ipairs(workspace:GetDescendants()) do
				if inst:GetAttribute("ItemId") == "JaysGeekBar" then
					model = inst
					break
				end
			end
		end
		if not model then
			error("vape pickup not found (Workspace.JayPickups.Pickup_JaysGeekBar)")
		end
		local oldLo, oldHi = boundsOf(model)
		if not oldLo then
			error("vape pickup has no parts")
		end
		local oldC = (oldLo + oldHi) / 2
		log("FOUND %s|ItemId %s|old centre %s|bottom Y %.2f|height %.2f", model:GetFullName(), tostring(model:GetAttribute("ItemId")), v3(oldC), oldLo.Y, oldHi.Y - oldLo.Y)

		-- 2. the chest: adopt the baked Studio copy, else build the fallback
		local chest = workspace:FindFirstChild(CHEST_NAME)
		if chest and chest:GetAttribute("RacRuntimeBuilt") then
			chest:Destroy() -- leftover fallback copy from an earlier run
			chest = nil
		end
		if chest then
			log("BAKED|adopted existing Workspace.VapeDrawerChest|pivot %s|parts %d", v3(chest:GetPivot().Position), #partsOf(chest))
		else
			chest = buildFallbackChest(model, oldHi.Y - oldLo.Y)
		end
		local tray = chest:FindFirstChild("DrawerTray")
		local trayBottom = tray and tray:FindFirstChild("TrayBottom")
		local front = tray and tray:FindFirstChild("DrawerFront")
		local pull = tray and tray:FindFirstChild("Pull")
		local housing = chest:FindFirstChild("Housing")
		local back = housing and housing:FindFirstChild("Back")
		if not (tray and trayBottom and front and pull) then
			error("VapeDrawerChest is missing DrawerTray / TrayBottom / DrawerFront / Pull; vape left where it was")
		end

		-- 3. slide axis = the chest's own current facing (back panel -> drawer front), flattened
		local frontDir
		if back then
			local d = front.Position - back.Position
			d = Vector3.new(d.X, 0, d.Z)
			if d.Magnitude > 0.2 then frontDir = d.Unit end
		end
		if not frontDir then
			local lv = -front.CFrame.LookVector
			frontDir = Vector3.new(lv.X, 0, lv.Z).Magnitude > 1e-3 and Vector3.new(lv.X, 0, lv.Z).Unit or Vector3.new(0, 0, 1)
		end

		-- 4. tuck the Geek Bar onto the tray bottom at the tray's current Studio CFrame
		local top = (trayBottom.CFrame * CFrame.new(0, trayBottom.Size.Y / 2, 0)).Position
		local delta = Vector3.new(top.X - oldC.X, top.Y + 0.01 - oldLo.Y, top.Z - oldC.Z)
		if model:IsA("Model") then
			model:PivotTo(model:GetPivot() + delta)
		else
			model.CFrame = model.CFrame + delta
		end
		for _, p in ipairs(partsOf(model)) do
			p.Anchored = true
		end
		local vLo, vHi = boundsOf(model)
		log("VAPE placed %s|from %s|to %s|bottom Y %.2f|on %s (closed)|slide axis %s", model:GetFullName(), v3(oldC), v3((vLo + vHi) / 2), vLo.Y, trayBottom:GetFullName(), v3(frontDir))

		-- 5. prompts
		local function vapePrompt()
			return model.Parent and model:FindFirstChildWhichIsA("ProximityPrompt", true) or nil
		end
		for _ = 1, 40 do
			if vapePrompt() then break end
			task.wait(0.25)
		end
		local isOpen = false
		local moving = false
		local function vapeAlive()
			return model.Parent ~= nil and not model:GetAttribute("Taken")
		end
		local function gateVape(enabled)
			local pr = vapePrompt()
			if pr then
				pr.Enabled = enabled and vapeAlive()
				if enabled then
					pr.RequiresLineOfSight = false
				end
			end
			return pr
		end
		gateVape(false)

		local drawerPrompt = pull:FindFirstChild("VapeDrawerPrompt")
		if not (drawerPrompt and drawerPrompt:IsA("ProximityPrompt")) then
			drawerPrompt = Instance.new("ProximityPrompt")
			drawerPrompt.Name = "VapeDrawerPrompt"
			drawerPrompt.ObjectText = "Drawer"
			drawerPrompt.RequiresLineOfSight = false
			drawerPrompt.MaxActivationDistance = 7
			drawerPrompt.HoldDuration = 0
			drawerPrompt.Parent = pull
		end
		drawerPrompt.ActionText = "Open"
		drawerPrompt.Enabled = true
		local creak = pull:FindFirstChild("DrawerSlideSound")
		if not (creak and creak:IsA("Sound")) then
			creak = Instance.new("Sound")
			creak.Name = "DrawerSlideSound"
			creak.SoundId = CREAK_ID
			creak.Volume = 0.45
			creak.RollOffMaxDistance = 30
			creak.Parent = pull
		end

		local trayOffset = 0
		local function setTray(offset)
			local d = frontDir * (offset - trayOffset)
			tray:PivotTo(tray:GetPivot() + d)
			if vapeAlive() then
				if model:IsA("Model") then
					model:PivotTo(model:GetPivot() + d)
				else
					model.CFrame = model.CFrame + d
				end
			end
			trayOffset = offset
		end

		local function animate(toOpen)
			moving = true
			drawerPrompt.Enabled = false
			gateVape(false) -- can't take it while the tray is moving
			pcall(function() creak:Play() end)
			local from = trayOffset
			local to = toOpen and SLIDE or 0
			local t0 = os.clock()
			while true do
				local a = math.clamp((os.clock() - t0) / TWEEN_TIME, 0, 1)
				local s = 0.5 - 0.5 * math.cos(math.pi * a) -- smooth in/out
				setTray(from + (to - from) * s)
				if a >= 1 then break end
				task.wait()
			end
			isOpen = toOpen
			local pr = gateVape(isOpen)
			drawerPrompt.ActionText = isOpen and "Close" or "Open"
			drawerPrompt.Enabled = true
			moving = false
			local vlo, vhi
			if vapeAlive() then vlo, vhi = boundsOf(model) end
			log("%s|tray offset %.2f|vape %s|vape prompt %s",
				isOpen and "OPENED" or "CLOSED", trayOffset,
				vlo and ("at " .. v3((vlo + vhi) / 2)) or "taken/removed",
				pr and ("Enabled=" .. tostring(pr.Enabled)) or "none")
		end

		drawerPrompt.Triggered:Connect(function(player)
			if moving then return end
			log("TRIGGER %s by %s", isOpen and "close" or "open", player and player.Name or "?")
			task.spawn(animate, not isOpen)
		end)

		log("READY|drawer prompt on %s|vape prompt %s (disabled while closed)", pull:GetFullName(),
			vapePrompt() and vapePrompt():GetFullName() or "not found yet")

		-- 6. keep the gate: while closed, the vape prompt stays disabled (Inventory or others may re-enable it)
		while true do
			task.wait(0.25)
			if not vapeAlive() then
				log("VAPE picked up or removed; drawer stays usable")
				break
			end
			local pr = vapePrompt()
			if pr and not moving then
				if not isOpen and pr.Enabled then
					pr.Enabled = false
				elseif isOpen and not pr.Enabled then
					pr.Enabled = true
					pr.RequiresLineOfSight = false
				end
			end
		end
	end)
	if not ok then
		log("ERROR %s", tostring(err))
	end
end)
