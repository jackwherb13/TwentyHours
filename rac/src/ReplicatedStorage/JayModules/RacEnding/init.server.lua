-- Script (RunContext = Server): ReplicatedStorage/JayModules/RacEnding
-- RAC ending server controller (reworked Dec 21 2026).
-- After JayServer/Inventory unlocks the RAC front exit with the RAC Keycard (Workspace.RACExitUnlocked),
-- this script triggers the finale:
--   * sets ReplicatedStorage attribute RacEndingStarted = true (consumed by JayModules/RacEndingSky)
--   * sets Workspace attribute RacEndingActive = true (NightLock steps aside; BoostItems/Hotbar observe it)
--   * fades clients to black, waits FadeHold, teleports everyone cleanly onto Workspace.RacEndingPlaza.DanceSpots,
--     protects players, assigns Dance 1, and fires Arrived so the client fades in on the cinematic showcase
--   * replicates dance switching via player attributes RacEndingDance (1-4) + RacEndingDanceStart
-- Lighting (night sky, ambient, exposure, atmosphere, plaza lamps) is left to JayModules/RacEndingSky.
-- Studio test: set Workspace attribute RACExitUnlocked = true, or run:
--   game.ReplicatedStorage.JayModules.RacEnding.StartEnding:Fire()

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(script:WaitForChild("Config"))
local PlazaSpec = require(script:WaitForChild("PlazaSpec"))
if not Config.Enabled then return end

local function log(fmt, ...)
	print("[RacEnding] " .. string.format(fmt, ...))
end

-- Ensure RacEndingStarted starts false so RacEndingSky waits cleanly for the finale
ReplicatedStorage:SetAttribute(Config.StartedAttribute, false)

---------------------------------------------------------------- remote & studio hook
local remote = ReplicatedStorage:FindFirstChild(Config.RemoteName)
if not remote then
	remote = Instance.new("RemoteEvent")
	remote.Name = Config.RemoteName
	remote.Parent = ReplicatedStorage
end
local startHook = script:FindFirstChild("StartEnding")
if not startHook then
	startHook = Instance.new("BindableEvent")
	startHook.Name = "StartEnding"
	startHook.Parent = script
end

---------------------------------------------------------------- plaza (static model, rebuilt only if missing)
local ENUM_PROPS = {
	Material = "Material",
	Shape = "PartType",
	Face = "NormalId",
	Font = "Font",
	SizingMode = "SurfaceGuiSizingMode",
	TopSurface = "SurfaceType",
	BottomSurface = "SurfaceType",
}
local function buildNode(node, parent)
	local inst = Instance.new(node.c)
	inst.Name = node.n
	local p = node.p
	local pos, yaw, rot = p.Pos, p.Yaw, p.Rot
	for k, v in pairs(p) do
		if k ~= "Pos" and k ~= "Yaw" and k ~= "Rot" then
			local value = v
			if ENUM_PROPS[k] then
				value = (Enum :: any)[ENUM_PROPS[k]][v]
			elseif type(v) == "table" and v.t == "UD2" then
				value = UDim2.new(v.v[1], v.v[2], v.v[3], v.v[4])
			elseif k == "Size" then
				value = Vector3.new(v[1], v[2], v[3])
			elseif type(v) == "table" and (k == "Color" or k == "TextColor3") then
				value = Color3.fromRGB(v[1], v[2], v[3])
			end
			(inst :: any)[k] = value
		end
	end
	if pos then
		local cf = CFrame.new(pos[1], pos[2], pos[3])
		if yaw then cf = cf * CFrame.Angles(0, math.rad(yaw), 0) end
		if rot then cf = cf * CFrame.Angles(math.rad(rot[1]), math.rad(rot[2]), math.rad(rot[3])) end
		inst.CFrame = cf
	end
	for k, v in pairs(node.a or {}) do inst:SetAttribute(k, v) end
	for _, child in ipairs(node.k or {}) do buildNode(child, inst) end
	inst.Parent = parent
	return inst
end

local plaza = Workspace:FindFirstChild(Config.PlazaName)
if not plaza then
	plaza = buildNode(PlazaSpec.build(), Workspace)
	log("plaza model missing, built from PlazaSpec (%d parts)", #plaza:GetDescendants())
else
	log("using static plaza model %s", plaza:GetFullName())
end
-- lag pass 2: decorative lamp collars and the plaque face are non-colliding; no Touched uses them
do
	local n = 0
	for _, d in ipairs(plaza:GetDescendants()) do
		if d:IsA("BasePart") and d.CanTouch and not d.CanCollide and (d.Name == "Collar" or (d.Name == "Face" and d.Parent and d.Parent.Name == "EscapePlaque")) then
			d.CanTouch = false
			n += 1
		end
	end
	if n > 0 then log("LAGPASS|plaza deco CanTouch off|%d", n) end
end

---------------------------------------------------------------- state
local active = false
local epoch = 0
local participants = {} -- ordered list of players on Spot1..Spot4
local extras = {}
local beatLength = 60 / Config.BPM
local barLength = beatLength * Config.BeatsPerBar
local lastRequest = {}

---------------------------------------------------------------- spots
local function fallbackSpot(i)
	local c = Config.Center
	local a = math.rad(Config.SpotAngles[i] or 0)
	local pos = c + Vector3.new(math.sin(a), 0, -math.cos(a)) * Config.SpotRadius
	local face = c + Vector3.new(0, 0, Config.FaceDistance)
	return CFrame.lookAt(pos, Vector3.new(face.X, pos.Y, face.Z))
end
local function spotCFrame(i)
	local folder = plaza and plaza:FindFirstChild(Config.SpotsFolder)
	local s = folder and folder:FindFirstChild("Spot" .. i)
	if s and s:IsA("BasePart") then return s.CFrame end
	return fallbackSpot(i)
end
local function extraCFrame(j)
	local base = spotCFrame(1)
	local c = Config.Center
	local back = -Vector3.new(base.LookVector.X, 0, base.LookVector.Z)
	if back.Magnitude < 0.01 then back = Vector3.new(0, 0, -1) end
	back = back.Unit
	local side = Vector3.new(-back.Z, 0, back.X)
	local offset = ((j - 1) % 6 - 2.5) * 2.6
	local pos = Vector3.new(c.X, base.Position.Y, c.Z) + back * Config.ExtraRadius + side * offset
	return CFrame.lookAt(pos, pos - back)
end

---------------------------------------------------------------- ground snap + teleport
local function rayParams()
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local ex = {}
	for _, p in ipairs(Players:GetPlayers()) do
		if p.Character then table.insert(ex, p.Character) end
	end
	params.FilterDescendantsInstances = ex
	return params
end
local function groundY(pos)
	local origin = Vector3.new(pos.X, pos.Y + Config.GroundRayHeight, pos.Z)
	local hit = Workspace:Raycast(origin, Vector3.new(0, -(Config.GroundRayHeight + Config.GroundRayDepth), 0), rayParams())
	if hit then return hit.Position.Y end
	return 0.2
end
local function rootHeight(char, hum)
	local hrp = char:FindFirstChild("HumanoidRootPart")
	if hum.RigType == Enum.HumanoidRigType.R15 then
		return hum.HipHeight + (hrp and hrp.Size.Y / 2 or 1)
	end
	return 3
end
local function placeCharacter(player, cf)
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if not (hum and hrp) then return false end
	hum.Sit = false
	if hrp.Anchored then hrp.Anchored = false end
	local y = groundY(cf.Position) + rootHeight(char, hum) + 0.05
	local look = Vector3.new(cf.LookVector.X, 0, cf.LookVector.Z)
	if look.Magnitude < 0.01 then look = Vector3.new(0, 0, 1) end
	local pos = Vector3.new(cf.X, y, cf.Z)
	char:PivotTo(CFrame.lookAt(pos, pos + look.Unit))
	hrp.AssemblyLinearVelocity = Vector3.zero
	hrp.AssemblyAngularVelocity = Vector3.zero
	return true
end

---------------------------------------------------------------- protection
local function protect(player)
	player:SetAttribute(Config.SafeAttribute, true)
	local char = player.Character
	if not char then return end
	char:SetAttribute(Config.SafeAttribute, true)
	local ff = char:FindFirstChild(Config.ShieldName)
	if not ff then
		ff = Instance.new("ForceField")
		ff.Name = Config.ShieldName
		ff.Visible = false
		ff.Parent = char
	end
	local hum = char:FindFirstChildOfClass("Humanoid")
	if hum and hum.Health > 0 and hum.Health < hum.MaxHealth then
		hum.Health = hum.MaxHealth
	end
end

---------------------------------------------------------------- dances
local function setDance(player, id)
	if id == nil then
		player:SetAttribute("RacEndingDance", nil)
		return
	end
	local now = Workspace:GetServerTimeNow()
	local start = epoch + math.floor(math.max(0, now - epoch) / barLength) * barLength
	player:SetAttribute("RacEndingDanceStart", start)
	player:SetAttribute("RacEndingDance", id)
	player:SetAttribute("RacEndingLastDance", id)
end

remote.OnServerEvent:Connect(function(player, action, arg)
	if not active then return end
	local t = os.clock()
	if lastRequest[player] and t - lastRequest[player] < 0.15 then return end
	lastRequest[player] = t
	if action == "Dance" then
		local id = tonumber(arg)
		if id and id == math.floor(id) and id >= 1 and id <= #Config.Dances then
			setDance(player, id)
		end
	elseif action == "Stop" then
		setDance(player, nil)
	elseif action == "Resume" then
		setDance(player, player:GetAttribute("RacEndingLastDance") or Config.DefaultDance)
	end
end)

---------------------------------------------------------------- gathering
local function slotOf(player)
	for i, p in ipairs(participants) do if p == player then return "spot", i end end
	for j, p in ipairs(extras) do if p == player then return "extra", j end end
	return nil
end
local function assign(player)
	local kind, i = slotOf(player)
	if kind then return kind, i end
	if #participants < Config.MaxDancers then
		table.insert(participants, player)
		return "spot", #participants
	end
	table.insert(extras, player)
	return "extra", #extras
end
local function aliveCharacter(player)
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	return char ~= nil and char.Parent ~= nil and hum ~= nil and hrp ~= nil and hum.Health > 0
end
local function gather(player)
	local kind, i = assign(player)
	local cf = kind == "spot" and spotCFrame(i) or extraCFrame(i)
	protect(player)
	placeCharacter(player, cf)
end

local function resetEnding()
	if not active then return end
	active = false
	table.clear(participants)
	table.clear(extras)
	ReplicatedStorage:SetAttribute(Config.StartedAttribute, false)
	for _, p in ipairs(Players:GetPlayers()) do
		p:SetAttribute("RacEndingDance", nil)
	end
	log("ending reset (RacEndingActive cleared)")
end

local function startEnding(trigger)
	if active then return end
	active = true
	epoch = Workspace:GetServerTimeNow() + Config.FadeHold
	-- Signal RacEndingSky and all listeners at the exact moment the ending begins
	ReplicatedStorage:SetAttribute(Config.StartedAttribute, true)
	Workspace:SetAttribute("RacEndingStart", epoch)
	Workspace:SetAttribute("RacEndingActive", true)
	log("ending started by %s (RacEndingStarted=true)", trigger and trigger.Name or "StartEnding")

	-- Step 1: fade clients cleanly to black before moving anyone
	remote:FireAllClients("Begin", epoch)
	if trigger then assign(trigger) end
	for _, p in ipairs(Players:GetPlayers()) do
		assign(p)
		protect(p)
	end

	-- Step 2: wait for screen to reach black, then place everyone and start Dance 1
	task.wait(Config.FadeHold)
	if not active then return end
	local gathered = {}
	for _, p in ipairs(Players:GetPlayers()) do
		-- duo fix: a partner who is dead or mid-respawn (e.g. Hardcore eliminated, no character) gets a fresh
		-- character for the finale; CharacterAdded -> onCharacter gathers it onto their plaza spot.
		if not aliveCharacter(p) then
			task.spawn(function()
				if p.Parent and active and not aliveCharacter(p) then
					pcall(function() p:LoadCharacter() end)
				end
			end)
		end
		gather(p)
		setDance(p, Config.DefaultDance)
		table.insert(gathered, p.Name)
	end
	print("RACDUO|ending_gather|" .. table.concat(gathered, ","))
	-- Step 3: notify clients to fade in on the already-dancing plaza showcase
	remote:FireAllClients("Arrived", epoch)
	log("gathered %d dancer(s) + %d extra", #participants, #extras)
end
startHook.Event:Connect(function(player) task.spawn(startEnding, player) end)

-- If RacEndingActive is cleared in Studio/round reset, also reset RacEndingStarted
Workspace:GetAttributeChangedSignal("RacEndingActive"):Connect(function()
	if Workspace:GetAttribute("RacEndingActive") ~= true and active then
		resetEnding()
	end
end)

---------------------------------------------------------------- instant start: the RAC Keycard unlocked the front exit
local function unlocker()
	local uid = Workspace:GetAttribute("RACExitUnlockedBy")
	if type(uid) == "number" then
		local p = Players:GetPlayerByUserId(uid)
		if p then return p end
	end
	local exitPos = Vector3.new(143, 3, 54.5)
	local best, bestD = nil, math.huge
	for _, p in ipairs(Players:GetPlayers()) do
		local hrp = p.Character and p.Character:FindFirstChild("HumanoidRootPart")
		if hrp then
			local d = (hrp.Position - exitPos).Magnitude
			if d < bestD then best, bestD = p, d end
		end
	end
	return best or Players:GetPlayers()[1]
end
local function onUnlocked()
	if active or not Config.Enabled then return end
	if Workspace:GetAttribute(Config.UnlockAttribute) == true then
		task.spawn(startEnding, unlocker())
	end
end
Workspace:GetAttributeChangedSignal(Config.UnlockAttribute):Connect(onUnlocked)
task.defer(onUnlocked)

---------------------------------------------------------------- backup trigger: outside the RAC after unlock
local R = Config.OutsideRegion
local function isOutside(player)
	local hrp = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	if not hrp then return false end
	local p = hrp.Position
	return p.X >= R.minX and p.X <= R.maxX and p.Z >= R.minZ and p.Z <= R.maxZ and p.Y >= R.minY and p.Y <= R.maxY
end
local function unlocked()
	return Workspace:GetAttribute(Config.UnlockAttribute) == true
end

local pad = plaza and plaza:FindFirstChild(Config.TriggerPadName, true)
if pad and pad:IsA("BasePart") then
	pad.Touched:Connect(function(hit)
		if active or not unlocked() then return end
		local char = hit and hit.Parent
		local player = char and Players:GetPlayerFromCharacter(char)
		if player then task.spawn(startEnding, player) end
	end)
end

task.spawn(function()
	while true do
		if not active and unlocked() then
			for _, p in ipairs(Players:GetPlayers()) do
				if isOutside(p) then
					task.spawn(startEnding, p)
					break
				end
			end
		end
		task.wait(Config.PollInterval)
	end
end)

---------------------------------------------------------------- respawns + late joiners + upkeep
local function onCharacter(player, char)
	if not active then return end
	char:WaitForChild("HumanoidRootPart", 10)
	char:WaitForChild("Humanoid", 10)
	task.wait(0.2)
	if not active or player.Character ~= char then return end
	gather(player)
	if not player:GetAttribute("RacEndingDance") then
		setDance(player, player:GetAttribute("RacEndingLastDance") or Config.DefaultDance)
	end
end
local function hookPlayer(player)
	player.CharacterAdded:Connect(function(char) onCharacter(player, char) end)
end
for _, p in ipairs(Players:GetPlayers()) do hookPlayer(p) end
Players.PlayerAdded:Connect(function(player)
	hookPlayer(player)
	if active and player.Character then task.spawn(onCharacter, player, player.Character) end
end)
Players.PlayerRemoving:Connect(function(player)
	lastRequest[player] = nil
	for i, p in ipairs(participants) do if p == player then table.remove(participants, i) break end end
	for i, p in ipairs(extras) do if p == player then table.remove(extras, i) break end end
end)

task.spawn(function()
	while true do
		task.wait(Config.HealInterval)
		if active then
			for _, p in ipairs(Players:GetPlayers()) do protect(p) end
		end
	end
end)

script:SetAttribute("Ready", true)
