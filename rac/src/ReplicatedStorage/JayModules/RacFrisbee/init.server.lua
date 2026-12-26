-- Script (RunContext = Server): ReplicatedStorage/JayModules/RacFrisbee/init.server.lua
-- rb68 Frisbee: server-authoritative throwable frisbee with aerodynamic glide, lift, drag,
-- hyzer curve, floor skid, wall bounce, optional mid-air catch, and RacItemDrop landing.
-- Zero Neon, zero Lights, no monster-distraction effect, reusable (never consumed).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")
local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")

if not RunService:IsServer() then
	return
end

local Modules = ReplicatedStorage:WaitForChild("JayModules")
local Items = require(Modules:WaitForChild("Items"))
local ItemModels = require(Modules:WaitForChild("ItemModels"))
local Remotes = require(Modules:WaitForChild("Remotes"))
local RacInvLogic = require(Modules:WaitForChild("RacInventory"):WaitForChild("Logic"))

local ITEM_ID = "Frisbee"
local DROP_TAG = "RacDropped"
local DROP_MODEL_NAME = "RacDroppedItem"
local DROPPED_FOLDER_NAME = "RacDroppedItems"
local FLIGHTS_FOLDER_NAME = "RacFrisbeeFlights"

-- Flight model parameters
local COOLDOWN = 0.35
local LAUNCH_SPEED = 54.0      -- studs/s initial throw speed
local LAUNCH_UP_BIAS = 2.0     -- slight upward nose bias for flat throws
local MIN_PITCH_RAD = math.rad(-20)
local MAX_PITCH_RAD = math.rad(28)
local GRAVITY = 28.0           -- studs/s^2 (reduced effective gravity for flat disc)
local LIFT_PER_SPEED = 0.50    -- aerodynamic lift per stud/s of horizontal speed
local MAX_LIFT_RATIO = 0.92    -- max fraction of gravity offset by lift
local AIR_DRAG = 0.52          -- exponential horizontal drag per second
local HYZER_BASE = 3.2         -- studs/s^2 lateral curve (leftward RHBH)
local HYZER_FADE = 4.8         -- extra lateral fade as speed drops
local SPIN_RATE_INIT = 26.0    -- rad/s visual spin
local WALL_RESTITUTION = 0.38  -- bounce factor off walls
local FLOOR_FRICTION = 5.5     -- exponential skid deceleration on floor
local FLOOR_SETTLE_SPEED = 1.2 -- studs/s below which skidding disc settles
local DISC_RADIUS = 0.62       -- half of 1.24-stud disc diameter
local MAX_FLIGHT_TIME = 7.0    -- safety cap (seconds)
local MAX_SKID_TIME = 1.4      -- safety cap while skidding (seconds)
local VOID_Y = -75.0           -- rescue threshold
local CATCH_RADIUS = 3.2       -- studs from player root for mid-air catch
local SELF_CATCH_GRACE = 0.35  -- seconds before thrower can catch own disc
local OTHER_CATCH_GRACE = 0.10 -- seconds before another player can catch

-- Remotes
local remotesFolder = ReplicatedStorage:FindFirstChild("RacFrisbeeRemotes")
if not remotesFolder then
	remotesFolder = Instance.new("Folder")
	remotesFolder.Name = "RacFrisbeeRemotes"
	remotesFolder.Parent = ReplicatedStorage
end

local ThrowFrisbee = remotesFolder:FindFirstChild("ThrowFrisbee")
if not ThrowFrisbee then
	ThrowFrisbee = Instance.new("RemoteEvent")
	ThrowFrisbee.Name = "ThrowFrisbee"
	ThrowFrisbee.Parent = remotesFolder
end

local droppedFolder = Workspace:FindFirstChild(DROPPED_FOLDER_NAME)
if not droppedFolder then
	droppedFolder = Instance.new("Folder")
	droppedFolder.Name = DROPPED_FOLDER_NAME
	droppedFolder.Parent = Workspace
end

local flightsFolder = Workspace:FindFirstChild(FLIGHTS_FOLDER_NAME)
if not flightsFolder then
	flightsFolder = Instance.new("Folder")
	flightsFolder.Name = FLIGHTS_FOLDER_NAME
	flightsFolder.Parent = Workspace
end

local lastThrowAt = {} -- [Player] = os.clock()
local activeFlights = {}
local dropSerial = 100000 -- distinct range from RacItemDrop's serial

local function fmtPos(p)
	return string.format("%.2f,%.2f,%.2f", p.X, p.Y, p.Z)
end

local function isFiniteVec3(v)
	return typeof(v) == "Vector3"
		and v.X == v.X and math.abs(v.X) < 1e6
		and v.Y == v.Y and math.abs(v.Y) < 1e6
		and v.Z == v.Z and math.abs(v.Z) < 1e6
end

local function carriedByMonster(player, char)
	if player:GetAttribute("JayCaptured") == true
		or player:GetAttribute("DanCaptured") == true
		or player:GetAttribute("IsCaptured") == true
		or player:GetAttribute("RacCarried") == true
	then
		return true
	end
	if char then
		if char:GetAttribute("CarriedBy") ~= nil or char:GetAttribute("IsCaptured") == true then
			return true
		end
		local hrp = char:FindFirstChild("HumanoidRootPart")
		if hrp then
			for _, w in ipairs(hrp:GetChildren()) do
				if w:IsA("WeldConstraint") or w:IsA("Weld") then
					local other = (w.Part0 == hrp) and w.Part1 or w.Part0
					if other and other.Parent and (other.Parent.Name == "Jay" or other.Parent.Name == "Dan") then
						return true
					end
				end
			end
		end
	end
	return false
end

local function stripGlow(model)
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("Light") then
			d:Destroy()
		elseif d:IsA("BasePart") and d.Material == Enum.Material.Neon then
			d.Material = Enum.Material.SmoothPlastic
		end
	end
end

-- Build a standard RacItemDrop-compatible pickup model (RacDropped tag, collider, "Pick up" prompt)
local function pickupDroppedFrisbee(player, model)
	if not model.Parent or model:GetAttribute("Taken") then
		return
	end
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not hum or hum.Health <= 0 then
		return
	end
	local inv = _G.JayInventory
	if not (inv and inv.GiveItem) then
		return
	end
	model:SetAttribute("Taken", true)
	local ok, err = inv.GiveItem(player, ITEM_ID)
	if ok then
		print(string.format("RACINV|PICKUP_DROPPED|%s|%s|pos=%s", player.Name, ITEM_ID, fmtPos(model:GetPivot().Position)))
		Remotes.PickupNotify:FireClient(player, ITEM_ID)
		model:Destroy()
	else
		model:SetAttribute("Taken", nil)
		Remotes.SamStatus:FireClient(player, RacInvLogic.formatFullHint(err))
		print(string.format("RACINV|PICKUP_DROPPED_BLOCKED|%s|%s|%s", player.Name, ITEM_ID, tostring(err)))
	end
end

local function spawnDroppedFrisbee(landPos, throwerUserId)
	local model = ItemModels.Build(ITEM_ID)
	local handle = model.PrimaryPart or model:FindFirstChild("Handle")
	if not handle or not handle:IsA("BasePart") then
		model:Destroy()
		return nil
	end
	stripGlow(model)

	-- Measure visual bounds in handle space (same pattern as RacItemDrop)
	local lo = Vector3.new(math.huge, math.huge, math.huge)
	local hi = -lo
	local hInv = handle.CFrame:Inverse()
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") then
			local rel = hInv * d.CFrame
			local s = d.Size
			for _, sx in ipairs({ -0.5, 0.5 }) do
				for _, sy in ipairs({ -0.5, 0.5 }) do
					for _, sz in ipairs({ -0.5, 0.5 }) do
						local p = rel * Vector3.new(s.X * sx, s.Y * sy, s.Z * sz)
						lo = Vector3.new(math.min(lo.X, p.X), math.min(lo.Y, p.Y), math.min(lo.Z, p.Z))
						hi = Vector3.new(math.max(hi.X, p.X), math.max(hi.Y, p.Y), math.max(hi.Z, p.Z))
					end
				end
			end
		end
	end
	if lo.X == math.huge then
		lo, hi = -handle.Size / 2, handle.Size / 2
	end
	local size = hi - lo
	local boxSize = Vector3.new(
		math.clamp(size.X + 0.1, 0.5, 6),
		math.clamp(size.Y + 0.1, 0.4, 6),
		math.clamp(size.Z + 0.1, 0.5, 6)
	)
	local centreLocal = (lo + hi) / 2
	local spawnCentre = landPos + Vector3.new(0, boxSize.Y * 0.5 + 0.04, 0)

	local box = Instance.new("Part")
	box.Name = "RacDropCollider"
	box.Size = boxSize
	box.Transparency = 1
	box.Material = Enum.Material.SmoothPlastic
	box.Anchored = false
	box.CanCollide = true
	box.CanQuery = true
	box.CanTouch = false
	box.Massless = false
	pcall(function()
		local PhysicsService = game:GetService("PhysicsService")
		if PhysicsService:IsCollisionGroupRegistered("RacNE2Player") then
			box.CollisionGroup = "RacNE2Player"
		end
	end)
	box.CustomPhysicalProperties = PhysicalProperties.new(1.2, 0.6, 0.05, 1, 1)
	box.CFrame = CFrame.new(spawnCentre)
	box.Parent = model

	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") and d ~= box then
			d.Anchored = false
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
			d.Massless = true
		end
	end

	local handleTarget = box.CFrame * CFrame.new(-centreLocal)
	local delta = handleTarget * handle.CFrame:Inverse()
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") and d ~= box then
			d.CFrame = delta * d.CFrame
		end
	end
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") and d ~= box then
			local w = Instance.new("WeldConstraint")
			w.Name = "RacDropWeld"
			w.Part0 = box
			w.Part1 = d
			w.Parent = box
		end
	end
	model.PrimaryPart = box

	dropSerial += 1
	model.Name = DROP_MODEL_NAME
	model:SetAttribute("RacDropItem", ITEM_ID)
	model:SetAttribute("RacDropId", dropSerial)
	if throwerUserId then
		model:SetAttribute("RacDroppedBy", throwerUserId)
	end
	CollectionService:AddTag(model, DROP_TAG)
	model.Parent = droppedFolder

	pcall(function()
		box:SetNetworkOwner(nil)
	end)

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "RacDropPickupPrompt"
	prompt.ActionText = "Pick up"
	prompt.ObjectText = Items.Labels[ITEM_ID] or ITEM_ID
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 8
	prompt.RequiresLineOfSight = false
	prompt.Parent = box

	prompt.Triggered:Connect(function(player)
		pickupDroppedFrisbee(player, model)
	end)

	local conn
	conn = box:GetPropertyChangedSignal("Position"):Connect(function()
		if box.Position.Y < -80 then
			model:PivotTo(CFrame.new(spawnCentre))
			box.AssemblyLinearVelocity = Vector3.zero
			print(string.format("RACINV|DROP_RESCUED|%s|%s", ITEM_ID, fmtPos(spawnCentre)))
		end
	end)
	model.Destroying:Connect(function()
		if conn then
			conn:Disconnect()
		end
	end)

	return model, box
end

local function makeFlightVisual(startPos)
	local model = ItemModels.Build(ITEM_ID)
	stripGlow(model)
	model.Name = "RacFrisbeeInFlight"
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") then
			d.Anchored = true
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
			d.Massless = true
		end
	end
	model:PivotTo(CFrame.new(startPos))
	model.Parent = flightsFolder
	return model
end

local function makeRayParams(ignoreChar)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.RespectCanCollide = true
	local excl = { flightsFolder, droppedFolder }
	if ignoreChar and ignoreChar.Parent then
		table.insert(excl, ignoreChar)
	end
	params.FilterDescendantsInstances = excl
	return params
end

local function tryMidAirCatch(flight)
	local inv = _G.JayInventory
	if not (inv and inv.HasEmptySlot and inv.GiveItem) then
		return false
	end
	for _, p in ipairs(Players:GetPlayers()) do
		local grace = (p == flight.thrower) and SELF_CATCH_GRACE or OTHER_CATCH_GRACE
		if flight.elapsed >= grace then
			local char = p.Character
			local hum = char and char:FindFirstChildOfClass("Humanoid")
			local hrp = char and char:FindFirstChild("HumanoidRootPart")
			if hum and hrp and hum.Health > 0 and p:GetAttribute("RacEliminated") ~= true and not carriedByMonster(p, char) then
				if (hrp.Position - flight.pos).Magnitude <= CATCH_RADIUS then
					if inv.HasEmptySlot(p) then
						local ok = inv.GiveItem(p, ITEM_ID)
						if ok then
							print(string.format("RACBOOST|FRISBEE|catch|%s", p.Name))
							Remotes.PickupNotify:FireClient(p, ITEM_ID)
							return true
						end
					end
				end
			end
		end
	end
	return false
end

local function settleFlight(flight, landPos)
	if flight.model and flight.model.Parent then
		flight.model:Destroy()
	end
	flight.done = true
	local finalPos = landPos or flight.lastSafePos or flight.pos
	spawnDroppedFrisbee(finalPos, flight.throwerUserId)
	print(string.format("RACBOOST|FRISBEE|land|pos=%s", fmtPos(finalPos)))
end

local function stepFlight(flight, dt)
	flight.elapsed += dt
	if flight.elapsed >= MAX_FLIGHT_TIME or flight.pos.Y < VOID_Y then
		settleFlight(flight, flight.lastSafePos)
		return
	end

	-- Mid-air catch check while airborne
	if not flight.skidding then
		if tryMidAirCatch(flight) then
			if flight.model and flight.model.Parent then
				flight.model:Destroy()
			end
			flight.done = true
			return
		end
	end

	local ignoreChar = (flight.elapsed < 0.25) and flight.throwerChar or nil
	local rayParams = makeRayParams(ignoreChar)

	if flight.skidding then
		flight.skidElapsed += dt
		local decay = math.exp(-FLOOR_FRICTION * dt)
		flight.vel = Vector3.new(flight.vel.X * decay, 0, flight.vel.Z * decay)
		flight.spinRate = math.max(0, flight.spinRate * math.exp(-3.2 * dt))
		flight.spinAngle += flight.spinRate * dt

		local speed = flight.vel.Magnitude
		if speed < FLOOR_SETTLE_SPEED or flight.skidElapsed >= MAX_SKID_TIME then
			settleFlight(flight, flight.pos)
			return
		end

		local stepVec = flight.vel * dt
		local fwdHit = Workspace:Raycast(flight.pos + Vector3.new(0, 0.1, 0), stepVec + stepVec.Unit * DISC_RADIUS * 0.5, rayParams)
		if fwdHit and fwdHit.Normal.Y < 0.55 then
			local n = Vector3.new(fwdHit.Normal.X, 0, fwdHit.Normal.Z)
			if n.Magnitude > 1e-3 then
				n = n.Unit
				flight.vel = (flight.vel - 2 * flight.vel:Dot(n) * n) * WALL_RESTITUTION
				flight.pos = fwdHit.Position + n * 0.35
			else
				settleFlight(flight, flight.pos)
				return
			end
		else
			flight.pos += stepVec
		end

		-- Keep snapped to floor while skidding; if floor drops out, go airborne again
		local downHit = Workspace:Raycast(flight.pos + Vector3.new(0, 0.35, 0), Vector3.new(0, -1.2, 0), rayParams)
		if downHit and downHit.Normal.Y >= 0.55 then
			flight.pos = Vector3.new(flight.pos.X, downHit.Position.Y + 0.08, flight.pos.Z)
			flight.lastSafePos = flight.pos
		else
			flight.skidding = false
		end

		if flight.model and flight.model.Parent then
			flight.model:PivotTo(CFrame.new(flight.pos) * CFrame.Angles(0, flight.spinAngle, 0))
		end
		return
	end

	-- Airborne aerodynamic step: lift, drag, gravity, and hyzer curve
	local horizVel = Vector3.new(flight.vel.X, 0, flight.vel.Z)
	local horizSpeed = horizVel.Magnitude

	-- Drag on horizontal speed
	local dragFactor = math.exp(-AIR_DRAG * dt)
	horizVel *= dragFactor
	horizSpeed = horizVel.Magnitude

	-- Hyzer curve (gentle leftward arc, fading more as speed drops)
	if horizSpeed > 1.5 then
		local fwd = horizVel / horizSpeed
		local left = Vector3.new(fwd.Z, 0, -fwd.X) -- 90 deg left of forward in XZ
		local slowFrac = 1 - math.clamp(horizSpeed / LAUNCH_SPEED, 0, 1)
		local hyzerAccel = HYZER_BASE + HYZER_FADE * slowFrac
		horizVel += left * (hyzerAccel * dt)
	end

	-- Lift vs gravity
	local lift = math.min(GRAVITY * MAX_LIFT_RATIO, horizSpeed * LIFT_PER_SPEED)
	local vy = flight.vel.Y + (lift - GRAVITY) * dt
	flight.vel = Vector3.new(horizVel.X, vy, horizVel.Z)

	-- Raycast movement step
	local delta = flight.vel * dt
	local dist = delta.Magnitude
	if dist > 1e-4 then
		local castVec = delta + (delta / dist) * (DISC_RADIUS * 0.45)
		local hit = Workspace:Raycast(flight.pos, castVec, rayParams)
		if hit then
			if hit.Normal.Y >= 0.55 then
				-- Hit floor: transition to skid
				flight.pos = hit.Position + Vector3.new(0, 0.08, 0)
				flight.lastSafePos = flight.pos
				flight.vel = Vector3.new(flight.vel.X * 0.85, 0, flight.vel.Z * 0.85)
				flight.skidding = true
				flight.skidElapsed = 0
				flight.bankAngle = 0
			else
				-- Hit wall or ceiling: bounce off and drop
				local n = hit.Normal
				local reflected = (flight.vel - 2 * flight.vel:Dot(n) * n) * WALL_RESTITUTION
				flight.vel = Vector3.new(reflected.X, math.min(reflected.Y, 1.5), reflected.Z)
				flight.pos = hit.Position + n * 0.35
				flight.spinRate *= 0.6
			end
		else
			flight.pos += delta
			flight.lastSafePos = flight.pos
		end
	end

	-- Visual spin + flat flight attitude with subtle hyzer bank
	flight.spinAngle += flight.spinRate * dt
	local flatDir = Vector3.new(flight.vel.X, 0, flight.vel.Z)
	if flatDir.Magnitude > 0.2 then
		flight.lastFlatDir = flatDir.Unit
	end
	local slowFrac = 1 - math.clamp(horizSpeed / LAUNCH_SPEED, 0, 1)
	local targetBank = math.rad(10 + 10 * slowFrac) -- slight hyzer tilt
	flight.bankAngle += (targetBank - flight.bankAngle) * math.min(1, dt * 8)
	local pitchTilt = math.clamp(math.atan2(flight.vel.Y, math.max(horizSpeed, 1)), math.rad(-18), math.rad(18))

	if flight.model and flight.model.Parent then
		local baseCF = CFrame.lookAt(flight.pos, flight.pos + flight.lastFlatDir)
		flight.model:PivotTo(baseCF * CFrame.Angles(pitchTilt * 0.35, 0, flight.bankAngle) * CFrame.Angles(0, flight.spinAngle, 0))
	end
end

RunService.Heartbeat:Connect(function(dt)
	if #activeFlights == 0 then
		return
	end
	local clampedDt = math.min(dt, 0.05)
	for i = #activeFlights, 1, -1 do
		local flight = activeFlights[i]
		local ok, err = pcall(stepFlight, flight, clampedDt)
		if not ok then
			warn("RACBOOST|FRISBEE|STEP_ERROR|" .. tostring(err))
			pcall(settleFlight, flight, flight.lastSafePos)
		end
		if flight.done then
			table.remove(activeFlights, i)
		end
	end
end)

local function onThrow(player, aimPoint)
	local now = os.clock()
	if lastThrowAt[player] and now - lastThrowAt[player] < COOLDOWN then
		return
	end
	lastThrowAt[player] = now

	if ReplicatedStorage:GetAttribute("RacGameStarted") ~= true then
		return
	end
	if Workspace:GetAttribute("RacEndingActive") == true or ReplicatedStorage:GetAttribute("RacEndingStarted") == true then
		return
	end

	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if not hum or not hrp or hum.Health <= 0 then
		return
	end
	if player:GetAttribute("RacEliminated") == true or carriedByMonster(player, char) then
		return
	end

	local inv = _G.JayInventory
	if not (inv and inv.RemoveSelectedIf) then
		return
	end
	local removed = inv.RemoveSelectedIf(player, ITEM_ID)
	if not removed then
		return
	end

	local origin = hrp.Position + Vector3.new(0, 1.15, 0)
	local dir
	if isFiniteVec3(aimPoint) and (aimPoint - origin).Magnitude > 0.5 then
		dir = (aimPoint - origin).Unit
	else
		dir = hrp.CFrame.LookVector
	end

	-- Clamp pitch so the frisbee always launches flat-ish like a real disc
	local horiz = Vector3.new(dir.X, 0, dir.Z)
	local horizMag = horiz.Magnitude
	local flatDir = (horizMag > 1e-3) and (horiz / horizMag) or hrp.CFrame.LookVector
	local pitch = math.clamp(math.atan2(dir.Y, math.max(horizMag, 1e-3)), MIN_PITCH_RAD, MAX_PITCH_RAD)
	local launchDir = (flatDir * math.cos(pitch) + Vector3.new(0, math.sin(pitch), 0)).Unit

	-- Check immediate wall clearance in front of player so disc never spawns inside a wall
	local rayParams = makeRayParams(char)
	local spawnOffset = flatDir * 1.8
	local clearHit = Workspace:Raycast(origin, spawnOffset, rayParams)
	local startPos = if clearHit then (clearHit.Position - flatDir * 0.4) else (origin + spawnOffset)

	local vel = launchDir * LAUNCH_SPEED + Vector3.new(0, LAUNCH_UP_BIAS, 0)
	local model = makeFlightVisual(startPos)

	table.insert(activeFlights, {
		thrower = player,
		throwerUserId = player.UserId,
		throwerChar = char,
		model = model,
		pos = startPos,
		lastSafePos = startPos,
		vel = vel,
		lastFlatDir = flatDir,
		spinAngle = 0,
		spinRate = SPIN_RATE_INIT,
		bankAngle = math.rad(10),
		elapsed = 0,
		skidding = false,
		skidElapsed = 0,
		done = false,
	})

	print(string.format("RACBOOST|FRISBEE|throw|%s", player.Name))
end

ThrowFrisbee.OnServerEvent:Connect(function(player, aimPoint)
	local ok, err = pcall(onThrow, player, aimPoint)
	if not ok then
		warn("RACBOOST|FRISBEE|THROW_ERROR|" .. player.Name .. "|" .. tostring(err))
	end
end)

Players.PlayerRemoving:Connect(function(player)
	lastThrowAt[player] = nil
end)

local function clearFlights()
	for i = #activeFlights, 1, -1 do
		local f = activeFlights[i]
		if f.model and f.model.Parent then
			f.model:Destroy()
		end
		table.remove(activeFlights, i)
	end
end

local wasStarted = ReplicatedStorage:GetAttribute("RacGameStarted") == true
ReplicatedStorage:GetAttributeChangedSignal("RacGameStarted"):Connect(function()
	local started = ReplicatedStorage:GetAttribute("RacGameStarted") == true
	if wasStarted and not started then
		clearFlights()
	end
	wasStarted = started
end)
ReplicatedStorage:GetAttributeChangedSignal("RacRoundReset"):Connect(clearFlights)

print("RACBOOST|FRISBEE|INIT|RacFrisbee ready")
