-- Script (RunContext = Server): ReplicatedStorage/JayModules/RacEndingSky
-- Ending night sky + lit plaza visuals (Gabe, Dec 21 2026). Builds nothing and touches no Lighting property
-- until the ending starts. Turns on when either
--   * ReplicatedStorage attribute RacEndingStarted == true  (set by RacEnding startEnding), or
--   * RacEndingStarted is absent (nil) and Workspace attribute RacEndingActive == true (older RacEnding fallback)
-- When RacEndingStarted goes back to false (RacEnding resets it when Workspace.RacEndingActive clears), the
-- effects turn off, the saved Lighting values and the moved-aside Sky/Atmosphere are restored, and the module
-- can turn on again on the next true without duplicates.
-- Everything decorative lives under Workspace.RacEndingPlaza.RacEndingSky. It is parented INSIDE the plaza model on
-- purpose: NightLock (server + client) switches off every Light and de-Neons every part outside RacEndingPlaza,
-- even during the ending, so parts under a top-level Workspace.RacEndingSky would go dark.
-- Lighting effects are named RacEndingSky_*. Existing Sky/Atmosphere instances are moved (not destroyed) to
-- ServerStorage.RacEndingSky_Aside.

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local PREFIX = "RacEndingSky_"
local START_ATTR = "RacEndingStarted" -- ReplicatedStorage
local FALLBACK_ATTR = "RacEndingActive" -- Workspace (RacEnding init.server.lua: Workspace:SetAttribute("RacEndingActive", true))
local PLAZA_NAME = "RacEndingPlaza"

-- Plaza facts (src/Workspace/RacEndingPlaza.rbxmx): pavers top Y 0, lawn tops Y 0.06, dance floor top ~Y 0.22.
-- Dance circle centre (143, 142), gold ring radius 12.4; 8 existing plaza lamps on a ring of radius ~15.5.
local GROUND_Y = 0
local MOON = { YawDeg = 0, ElevationDeg = 32, FallbackClockTime = 0.5, FallbackLatitude = 41.7 } -- same aim as RacEnding Config.Moon
local RIPPLE_TEXTURE = "rbxasset://textures/particles/smoke_main.dds" -- built-in Roblox texture, already used in this codebase

local on = false
local folder: Folder? = nil
local rippleTextures: { Texture } = {}
local rippleConn: RBXScriptConnection? = nil
local savedLighting: { [string]: any }? = nil
local plazaLampState: { { inst: Instance, props: { [string]: any } } } = {}
local LIGHT_CAP = 12
local PLAZA_LIGHTS_ON = 0

local function log(fmt: string, ...: any)
	print("[RacEndingSky] " .. string.format(fmt, ...))
end

---------------------------------------------------------------- part helpers
local function deco(p: BasePart)
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
end

local function mkPart(name: string, size: Vector3, cf: CFrame, color: Color3, material: Enum.Material, parent: Instance): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material
	deco(p)
	p.Parent = parent
	return p
end

---------------------------------------------------------------- moon aim (ClockTime + latitude so the moon sits over the plaza, +Z, 32 deg up)
local moonClock, moonLat = MOON.FallbackClockTime, MOON.FallbackLatitude
local function aimMoon()
	local yaw, el = math.rad(MOON.YawDeg), math.rad(MOON.ElevationDeg)
	local target = Vector3.new(math.sin(yaw) * math.cos(el), math.sin(el), math.cos(yaw) * math.cos(el))
	local ok = pcall(function()
		local bestDot, bestClock, bestLat = -2, nil :: number?, nil :: number?
		local distinct = {}
		local function try(clock: number, lat: number)
			Lighting.ClockTime = clock % 24
			Lighting.GeographicLatitude = lat
			local d = Lighting:GetMoonDirection()
			distinct[string.format("%.2f,%.2f,%.2f", d.X, d.Y, d.Z)] = true
			local dot = d:Dot(target)
			if d.Y > 0.12 and dot > bestDot then
				bestDot, bestClock, bestLat = dot, clock % 24, lat
			end
		end
		for lat = -60, 60, 10 do
			for clock = 0, 23.5, 0.5 do try(clock, lat) end
		end
		if bestClock and bestLat then
			local c0, l0 = bestClock, bestLat
			for lat = l0 - 8, l0 + 8, 2 do
				for i = -5, 5 do try(c0 + i * 0.1, math.clamp(lat, -89, 89)) end
			end
		end
		local n = 0
		for _ in pairs(distinct) do n += 1 end
		if bestClock and bestLat and n > 3 then
			moonClock, moonLat = bestClock, bestLat
		end
	end)
	if not ok then log("moon aim unavailable, using fallback ClockTime %.2f", moonClock) end
end

---------------------------------------------------------------- lighting
local LIGHTING = {
	Brightness = 1.1,
	Ambient = Color3.fromRGB(34, 38, 68),
	OutdoorAmbient = Color3.fromRGB(72, 82, 128),
	EnvironmentDiffuseScale = 0.4,
	EnvironmentSpecularScale = 0.7,
	ExposureCompensation = 0.1,
	GlobalShadows = true,
	ShadowSoftness = 0.6, -- soft moonlight shadows; the moon is the only shadow caster
	FogColor = Color3.fromRGB(18, 20, 44),
	FogStart = 0,
	FogEnd = 100000,
}
local ATMOS = {
	Density = 0.3,
	Offset = 0.25,
	Color = Color3.fromRGB(112, 118, 190), -- blue-violet
	Decay = Color3.fromRGB(62, 52, 120), -- violet horizon falloff
	Glare = 0.25,
	Haze = 1.8, -- soft horizon glow
}

local asideNotes: { string } = {}
local function asideFolder(): Folder
	local b = ServerStorage:FindFirstChild(PREFIX .. "Aside")
	if not b then
		b = Instance.new("Folder")
		b.Name = PREFIX .. "Aside"
		b.Parent = ServerStorage
	end
	return b :: Folder
end

-- Move (never destroy) every Sky/Atmosphere that is not ours out of Lighting.
local function asideForeignSky()
	for _, c in ipairs(Lighting:GetChildren()) do
		if (c:IsA("Sky") or c:IsA("Atmosphere")) and string.sub(c.Name, 1, #PREFIX) ~= PREFIX then
			table.insert(asideNotes, c.ClassName .. ":" .. c.Name)
			c.Parent = asideFolder()
		end
	end
end

local function ensureChild(className: string, name: string): Instance
	local c = Lighting:FindFirstChild(name)
	if c and c.ClassName ~= className then
		c.Parent = asideFolder()
		c = nil
	end
	if not c then
		c = Instance.new(className)
		c.Name = name
	end
	return c :: Instance
end

local function applyLighting()
	asideForeignSky()
	local sky = ensureChild("Sky", PREFIX .. "Sky") :: Sky
	pcall(function()
		-- empty ids = Roblox default sky / sun / moon textures
		sky.SkyboxBk = ""
		sky.SkyboxDn = ""
		sky.SkyboxFt = ""
		sky.SkyboxLf = ""
		sky.SkyboxRt = ""
		sky.SkyboxUp = ""
		sky.MoonTextureId = ""
		sky.StarCount = 6000
		sky.MoonAngularSize = 24
		sky.SunAngularSize = 0
		sky.CelestialBodiesShown = true
	end)
	sky.Parent = Lighting
	local atm = ensureChild("Atmosphere", PREFIX .. "Atmosphere") :: Atmosphere
	for k, v in pairs(ATMOS) do pcall(function() (atm :: any)[k] = v end) end
	atm.Parent = Lighting

	local bloom = ensureChild("BloomEffect", PREFIX .. "Bloom") :: BloomEffect
	bloom.Intensity = 0.45 -- subtle
	bloom.Size = 32
	bloom.Threshold = 0.9
	bloom.Enabled = true
	bloom.Parent = Lighting
	local cc = ensureChild("ColorCorrectionEffect", PREFIX .. "ColorCorrection") :: ColorCorrectionEffect
	cc.TintColor = Color3.fromRGB(224, 228, 255)
	cc.Contrast = 0.1
	cc.Saturation = 0.08
	cc.Brightness = 0.02
	cc.Enabled = true
	cc.Parent = Lighting
	local sr = ensureChild("SunRaysEffect", PREFIX .. "SunRays") :: SunRaysEffect
	sr.Intensity = 0.06
	sr.Spread = 0.8
	sr.Enabled = true
	sr.Parent = Lighting

	for k, v in pairs(LIGHTING) do pcall(function() (Lighting :: any)[k] = v end) end
	Lighting.ClockTime = moonClock
	Lighting.GeographicLatitude = moonLat
end

---------------------------------------------------------------- lamp posts (up to 4 new, on the outer plaza lawns; only if the light budget allows)
local IRON = Color3.fromRGB(24, 24, 30)
local GOLD = Color3.fromRGB(196, 160, 80)
local WARM = Color3.fromRGB(255, 206, 140)
local LAMPS = {
	{ x = 118.5, z = 112, lawn = true },
	{ x = 165.5, z = 118, lawn = true },
	{ x = 118.5, z = 160, lawn = true },
	{ x = 168.5, z = 160, lawn = true },
}

local function buildLamp(i: number, x: number, z: number, baseY: number, parent: Instance)
	local m = Instance.new("Model")
	m.Name = "LampPost" .. i
	m.Parent = parent
	local base = mkPart("Base", Vector3.new(1.1, 0.5, 1.1), CFrame.new(x, baseY + 0.25, z), IRON, Enum.Material.Metal, m)
	-- collidable base+pole so players can't walk through; PassThrough keeps pathfinding unaffected
	base.CanCollide = true
	base.CanQuery = true
	base.CastShadow = true
	local mod = Instance.new("PathfindingModifier")
	mod.Name = "PassThrough"
	mod.PassThrough = true
	mod.Parent = base
	local pole = mkPart("Pole", Vector3.new(9.2, 0.34, 0.34), CFrame.new(x, baseY + 5.0, z) * CFrame.Angles(0, 0, math.rad(90)), IRON, Enum.Material.Metal, m)
	pole.Shape = Enum.PartType.Cylinder
	pole.CanCollide = true
	pole.CanQuery = true
	pole.CastShadow = true
	local mod2 = Instance.new("PathfindingModifier")
	mod2.Name = "PassThrough"
	mod2.PassThrough = true
	mod2.Parent = pole
	mkPart("Collar", Vector3.new(0.3, 0.7, 0.7), CFrame.new(x, baseY + 9.3, z) * CFrame.Angles(0, 0, math.rad(90)), GOLD, Enum.Material.Metal, m).Shape = Enum.PartType.Cylinder
	mkPart("LanternBase", Vector3.new(1.3, 0.18, 1.3), CFrame.new(x, baseY + 9.55, z), IRON, Enum.Material.Metal, m)
	local glass = mkPart("LanternGlass", Vector3.new(0.95, 1.3, 0.95), CFrame.new(x, baseY + 10.3, z), WARM, Enum.Material.Neon, m)
	glass.Transparency = 0.15
	mkPart("LanternCap", Vector3.new(1.5, 0.28, 1.5), CFrame.new(x, baseY + 11.08, z), IRON, Enum.Material.Metal, m)
	local fin = mkPart("Finial", Vector3.new(0.42, 0.42, 0.42), CFrame.new(x, baseY + 11.42, z), GOLD, Enum.Material.Metal, m)
	fin.Shape = Enum.PartType.Ball
	local light = Instance.new("PointLight")
	light.Name = "LampGlow"
	light.Color = Color3.fromRGB(255, 198, 136)
	light.Brightness = 1.6
	light.Range = 20
	light.Shadows = false
	light.Parent = glass
end

---------------------------------------------------------------- wet pavement (thin reflective slabs near lamps, off the dance circle and walkway)
-- { x, z, sizeX, sizeZ, yawDeg, surfaceY }
local PUDDLES = {
	{ 148.9, 167.1, 5.0, 3.2, 15, 0.06 }, -- south lawn, beyond plaza Lamp1
	{ 119.4, 136.0, 3.0, 5.2, -10, 0.06 }, -- west lawn, outside plaza Lamp6
	{ 159.1, 128.0, 3.2, 4.6, 10, GROUND_Y }, -- by plaza Lamp3 / Bench2
	{ 132.5, 158.0, 4.6, 3.0, -12, GROUND_Y }, -- by plaza Lamp8
	{ 121.3, 113.8, 4.4, 3.0, 20, 0.06 }, -- by new lamp (west lawn)
	{ 165.6, 114.0, 4.4, 3.0, -20, 0.06 }, -- by new lamp (east lawn)
	{ 120.4, 158.2, 4.2, 3.0, -15, 0.06 }, -- by new lamp (west lawn)
	{ 165.6, 158.0, 4.2, 3.0, 15, 0.06 }, -- by new lamp (east lawn)
}
local RIPPLE_PUDDLES = { [1] = true, [2] = true } -- no fountain in the plaza: soft ripples on two puddles

local function buildPuddles(parent: Instance)
	local ripples = 0
	for i, d in ipairs(PUDDLES) do
		local top = d[6] + 0.025
		local p = mkPart("WetPatch" .. i, Vector3.new(d[3], 0.03, d[4]),
			CFrame.new(d[1], top - 0.015, d[2]) * CFrame.Angles(0, math.rad(d[5]), 0),
			Color3.fromRGB(22, 26, 40), Enum.Material.Glass, parent)
		p.Reflectance = 0.22 -- subtle wet look (brief: ~0.15-0.25)
		p.Transparency = 0.12
		if RIPPLE_PUDDLES[i] then
			local t = Instance.new("Texture")
			t.Name = "RippleLight"
			t.Texture = RIPPLE_TEXTURE
			t.Face = Enum.NormalId.Top
			t.StudsPerTileU = 3.5
			t.StudsPerTileV = 3.5
			t.Transparency = 0.86
			t.Color3 = Color3.fromRGB(190, 215, 255)
			t.Parent = p
			table.insert(rippleTextures, t)
			ripples += 1
		end
	end
	return ripples
end

---------------------------------------------------------------- lit windows on the RAC glass faces around the plaza
-- Faces from RAC_Tour (Dec 17 export): front glass x 131.9..154.5 at z 54.6 (faces +Z); west-wing east glass
-- x 130.3 at z 55.9..76.7 (faces +X); west-wing south glass z 78.0 at x 84.5..131.2 (faces +Z).
type Face = { axis: string, plane: number, sign: number, a0: number, a1: number }
local FACES: { Face } = {
	{ axis = "X", plane = 54.6, sign = 1, a0 = 132.6, a1 = 153.9 },
	{ axis = "Z", plane = 130.3, sign = 1, a0 = 57.0, a1 = 76.0 },
	{ axis = "X", plane = 78.0, sign = 1, a0 = 86.0, a1 = 129.0 },
}
local ROWS = { { y = 3.6, h = 4.2 }, { y = 9.6, h = 3.6 }, { y = 16.0, h = 4.6 } }
local PANE_W = 3.0
local GAP = 1.3
local PANE_COLORS = { Color3.fromRGB(255, 206, 140), Color3.fromRGB(255, 190, 116), Color3.fromRGB(255, 222, 170) }

local function buildWindows(parent: Instance): number
	local panes = 0
	local idx = 0
	for fi, f in ipairs(FACES) do
		local span = f.a1 - f.a0
		local n = math.max(1, math.floor((span + GAP) / (PANE_W + GAP)))
		local used = n * PANE_W + (n - 1) * GAP
		local start = f.a0 + (span - used) / 2 + PANE_W / 2
		for ri, row in ipairs(ROWS) do
			for k = 1, n do
				idx += 1
				local a = start + (k - 1) * (PANE_W + GAP)
				-- ground-floor entrance of the front glass (exit around X 142-145): leave it dark
				local isEntrance = fi == 1 and ri == 1 and a > 139.5 and a < 147
				if not isEntrance and (idx * 7) % 5 ~= 0 then -- ~80% lit, the rest stay dark for variety
					panes += 1
					local off = f.plane + f.sign * 0.14
					local cf, size
					if f.axis == "X" then
						cf = CFrame.new(a, row.y, off)
						size = Vector3.new(PANE_W, row.h, 0.06)
					else
						cf = CFrame.new(off, row.y, a)
						size = Vector3.new(0.06, row.h, PANE_W)
					end
					local pane = mkPart("LitPane" .. panes, size, cf, PANE_COLORS[(idx % 3) + 1], Enum.Material.Neon, parent)
					pane.Transparency = 0.18 + ((idx * 3) % 4) * 0.06
					if idx % 3 == 0 then
						-- faint interior silhouette just behind the pane (toward the glass)
						local soff = f.plane + f.sign * 0.08
						local scf, ssize
						if f.axis == "X" then
							scf = CFrame.new(a + ((idx % 2 == 0) and 0.5 or -0.6), row.y - row.h / 2 + row.h * 0.32, soff)
							ssize = Vector3.new(0.9, row.h * 0.62, 0.03)
						else
							scf = CFrame.new(soff, row.y - row.h / 2 + row.h * 0.32, a + ((idx % 2 == 0) and 0.5 or -0.6))
							ssize = Vector3.new(0.03, row.h * 0.62, 0.9)
						end
						local s = mkPart("PaneSilhouette" .. panes, ssize, scf, Color3.fromRGB(40, 28, 24), Enum.Material.SmoothPlastic, parent)
						s.Transparency = 0.25
					end
				end
			end
		end
	end
	return panes
end

---------------------------------------------------------------- existing plaza lamps (ring of 8, radius 15.5): reuse and warm them
local function lightPlazaLamps(plaza: Instance)
	PLAZA_LIGHTS_ON = 0
	for _, d in ipairs(plaza:GetDescendants()) do
		if d:IsA("Light") and d:FindFirstAncestor("Lamps") then
			if PLAZA_LIGHTS_ON < LIGHT_CAP then
				table.insert(plazaLampState, { inst = d, props = { Enabled = d.Enabled, Shadows = d.Shadows, Color = d.Color, Brightness = d.Brightness } })
				d.Shadows = false
				d.Color = Color3.fromRGB(255, 200, 140)
				d.Enabled = true
				PLAZA_LIGHTS_ON += 1
			end
		elseif d:IsA("BasePart") and d:GetAttribute("RacEndingGlow") then
			table.insert(plazaLampState, { inst = d, props = { Material = d.Material, Color = d.Color, Transparency = d.Transparency } })
			d.Material = Enum.Material.Neon
			d.Color = Color3.fromRGB(255, 214, 150)
			d.Transparency = 0.1
		end
	end
end
local function restorePlazaLamps()
	for _, st in ipairs(plazaLampState) do
		if st.inst.Parent then
			for k, v in pairs(st.props) do pcall(function() (st.inst :: any)[k] = v end) end
		end
	end
	table.clear(plazaLampState)
end

---------------------------------------------------------------- save / restore Lighting
local SAVED_PROPS = { "Brightness", "Ambient", "OutdoorAmbient", "EnvironmentDiffuseScale", "EnvironmentSpecularScale",
	"ExposureCompensation", "GlobalShadows", "ShadowSoftness", "FogColor", "FogStart", "FogEnd", "ClockTime", "GeographicLatitude" }
local function saveLighting()
	local t = {}
	for _, k in ipairs(SAVED_PROPS) do
		local ok, v = pcall(function() return (Lighting :: any)[k] end)
		if ok then t[k] = v end
	end
	savedLighting = t
end

---------------------------------------------------------------- activation / deactivation
local function countAll(): (number, number, number)
	local lights, parts, panes = 0, 0, 0
	if folder then
		for _, d in ipairs(folder:GetDescendants()) do
			if d:IsA("Light") then lights += 1 end
			if d:IsA("BasePart") then
				parts += 1
				if string.sub(d.Name, 1, 7) == "LitPane" then panes += 1 end
			end
		end
	end
	return lights, parts, panes
end

-- RacEnding sets RacEndingStarted just before Workspace.RacEndingActive, and resets RacEndingStarted when
-- RacEndingActive clears. Belt and braces: once RacEndingActive has been true during this ending, it clearing
-- also turns the effects off even if RacEndingStarted were left true.
local sawActive = false
local function activeNow(): boolean
	return Workspace:GetAttribute(FALLBACK_ATTR) == true
end

local function turnOn(reason: string)
	if on then return end
	on = true
	sawActive = false
	print("RACENDSKY|TRIGGER " .. reason)

	saveLighting() -- before aimMoon touches ClockTime / latitude
	local plaza = Workspace:FindFirstChild(PLAZA_NAME) or Workspace:WaitForChild(PLAZA_NAME, 10)
	if plaza then lightPlazaLamps(plaza) end
	local root = Instance.new("Folder")
	root.Name = "RacEndingSky"
	folder = root

	local lampsFolder = Instance.new("Folder")
	lampsFolder.Name = "LampPosts"
	lampsFolder.Parent = root
	-- new outer lamps only while the light budget (existing plaza lamps included) allows
	local budget = LIGHT_CAP - PLAZA_LIGHTS_ON
	for i, l in ipairs(LAMPS) do
		if i <= budget then buildLamp(i, l.x, l.z, l.lawn and 0.06 or GROUND_Y, lampsFolder) end
	end
	local puddleFolder = Instance.new("Folder")
	puddleFolder.Name = "WetPavement"
	puddleFolder.Parent = root
	buildPuddles(puddleFolder)
	local winFolder = Instance.new("Folder")
	winFolder.Name = "LitWindows"
	winFolder.Parent = root
	buildWindows(winFolder)

	if plaza then
		root.Parent = plaza
	else
		root.Parent = Workspace
		log("WARNING plaza model %s missing; folder parented to Workspace (NightLock may darken it)", PLAZA_NAME)
	end

	aimMoon()
	applyLighting()

	-- keep the ending look if anything moves our sky aside or resets Lighting (only our own instances are touched)
	task.spawn(function()
		while on do
			task.wait(2)
			if not on then break end -- ending reset while waiting: do not re-apply the ending look
			local sky = Lighting:FindFirstChild(PREFIX .. "Sky")
			if not sky or Lighting.Brightness ~= LIGHTING.Brightness or Lighting:FindFirstChild(PREFIX .. "Bloom") == nil then
				applyLighting()
			else
				asideForeignSky()
			end
		end
	end)

	-- slow ripple drift on the puddle textures
	if #rippleTextures > 0 then
		local t0 = os.clock()
		rippleConn = RunService.Heartbeat:Connect(function()
			local t = os.clock() - t0
			for i, tex in ipairs(rippleTextures) do
				tex.OffsetStudsU = (t * 0.22 * i) % 3.5
				tex.OffsetStudsV = math.sin(t * 0.35 + i) * 0.6
			end
		end)
	end

	local lights, parts, panes = countAll()
	print(string.format("RACENDINGSKY|on|lights=%d|parts=%d", lights + PLAZA_LIGHTS_ON, parts))
	log("lights: %d existing plaza lamps reused + %d new lamp posts (cap %d)", PLAZA_LIGHTS_ON, lights, LIGHT_CAP)
	log("aside: %s", #asideNotes > 0 and table.concat(asideNotes, ",") or "none")
end

local function turnOff(reason: string)
	if not on then return end
	on = false
	if rippleConn then rippleConn:Disconnect(); rippleConn = nil end
	table.clear(rippleTextures)
	if folder then folder:Destroy(); folder = nil end
	restorePlazaLamps()
	for _, c in ipairs(Lighting:GetChildren()) do
		if string.sub(c.Name, 1, #PREFIX) == PREFIX then c:Destroy() end
	end
	local aside = ServerStorage:FindFirstChild(PREFIX .. "Aside")
	if aside then
		for _, c in ipairs(aside:GetChildren()) do c.Parent = Lighting end
	end
	table.clear(asideNotes)
	if savedLighting then
		for k, v in pairs(savedLighting) do pcall(function() (Lighting :: any)[k] = v end) end
		savedLighting = nil
	end
	print("RACENDINGSKY|off")
end

local function started(): boolean
	return ReplicatedStorage:GetAttribute(START_ATTR) == true
end
local function fallback(): boolean
	-- only when the new attribute does not exist at all (older RacEnding)
	return ReplicatedStorage:GetAttribute(START_ATTR) == nil and Workspace:GetAttribute(FALLBACK_ATTR) == true
end

local function check(reason: string)
	if on and sawActive and not activeNow() then
		turnOff(reason .. " (Workspace.RacEndingActive cleared)")
		sawActive = false
		return
	end
	if started() or fallback() then
		if not on then
			turnOn((started() and "ReplicatedStorage." .. START_ATTR or "Workspace." .. FALLBACK_ATTR .. " fallback") .. " (" .. reason .. ")")
		end
		if on and activeNow() then sawActive = true end
	elseif on then
		turnOff(reason)
		sawActive = false
	end
end

ReplicatedStorage:GetAttributeChangedSignal(START_ATTR):Connect(function() check("changed") end)
Workspace:GetAttributeChangedSignal(FALLBACK_ATTR):Connect(function()
	check("changed")
	if on and activeNow() then
		applyLighting()
	end
end)
check("startup")
