-- ServerScript: ReplicatedStorage/JayModules/RacVolleyball
-- Server-authoritative throwable Volleyball stun item (EPIC).
-- Click/tap/F -> spike arc with subtle Trail (LightEmission 0) -> loud gym SMACK + bounces ->
-- a DIRECT hit on Jay or Dan (before the first bounce or on it) holds that monster still for 2 s ->
-- rests as reusable RacItemDrop pickup. A miss just bounces, with no effect on the AI.
-- Hard rules: zero Light, zero Neon, zero BillboardGui, no "door" in names, never reuse 9114826037.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")
local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")
local PhysicsService = game:GetService("PhysicsService")

local Modules = ReplicatedStorage:WaitForChild("JayModules")
local Items = require(Modules:WaitForChild("Items"))
local ItemModels = require(Modules:WaitForChild("ItemModels"))
local Remotes = require(Modules:WaitForChild("Remotes"))
local RacInvLogic = require(Modules:WaitForChild("RacInventory"):WaitForChild("Logic"))
local RacScreenShake = require(Modules:WaitForChild("RacScreenShake"))

local ITEM_ID = "Volleyball"
local THROW_COOLDOWN = 2.0

-- Verified public-domain Roblox ProSoundEffects audio IDs (never 9114826037)
local SOUND_SMACK = "rbxassetid://9113337926"  -- ProSoundEffects: interior reverberant gym smacking hit
local SOUND_BOUNCE = "rbxassetid://9113262444" -- ProSoundEffects: crisp ball floor bounce

local ACTIVE_FOLDER_NAME = "RacVolleyballActive"
local DROP_TAG = "RacDropped"
local DROP_MODEL_NAME = "RacDroppedItem"
local DROP_FOLDER_NAME = "RacDroppedItems"

local remotesFolder = ReplicatedStorage:FindFirstChild("RacVolleyballRemotes")
if not remotesFolder then
	remotesFolder = Instance.new("Folder")
	remotesFolder.Name = "RacVolleyballRemotes"
	remotesFolder.Parent = ReplicatedStorage
end
local ThrowEvent = remotesFolder:FindFirstChild("ThrowVolleyball")
if not ThrowEvent then
	ThrowEvent = Instance.new("RemoteEvent")
	ThrowEvent.Name = "ThrowVolleyball"
	ThrowEvent.Parent = remotesFolder
end

local activeFolder = Workspace:FindFirstChild(ACTIVE_FOLDER_NAME)
if not activeFolder then
	activeFolder = Instance.new("Folder")
	activeFolder.Name = ACTIVE_FOLDER_NAME
	activeFolder.Parent = Workspace
end

local lastThrowAt = {} -- [Player] = os.clock()

local function fmtPos(p)
	return string.format("%.2f,%.2f,%.2f", p.X, p.Y, p.Z)
end

local function stripGlow(model)
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("Light") or d:IsA("BillboardGui") then
			d:Destroy()
		elseif d:IsA("BasePart") then
			if d.Material == Enum.Material.Neon then
				d.Material = Enum.Material.SmoothPlastic
			end
			d.CastShadow = false
		elseif d:IsA("Trail") or d:IsA("Beam") or d:IsA("ParticleEmitter") then
			d.LightEmission = 0
		elseif d:IsA("SurfaceGui") then
			d.LightInfluence = 1
			d.AlwaysOnTop = false
		end
	end
end

local function carriedByMonster(player, char)
	return char:GetAttribute("JayCaptured") == true
		or char:GetAttribute("MonsterCaptured") == true
		or char:GetAttribute("DanCaptured") == true
		or player:GetAttribute("DanControlsLocked") == true
end

-- ── Direct-hit stun (Gabe, Dec 21 2026 9:23 PM PT: "it makes them stand still for 2 seconds only when you hit them") ──
-- Only a DIRECT hit on Jay's or Dan's character, before the ball's first bounce or on that first bounce, stuns.
-- The monster is held in place for exactly 2 s by an invisible anchored RacBallStunAnchor part joined to its
-- HumanoidRootPart with a RigidConstraint (the root itself is never anchored, so JayCapture/DanCarry keep their own
-- Anchored save/restore untouched). Afterwards the anchor is removed and the previous physics state restored.
-- 6 s immunity after a stun ends. Never stuns during catch, carry, bike or game-over.
local STUN_SECONDS = 2.0
local STUN_IMMUNITY_SECONDS = 6.0
local HIT_RADIUS = 0.575 + 0.3 -- ball radius + small margin
local FIRST_BOUNCE_WINDOW = 0.15 -- seconds after the first bounce during which a touch still counts as "the first bounce"

local stunState = {
	Jay = { immuneUntil = 0, active = nil },
	Dan = { immuneUntil = 0, active = nil },
}

local function findMonster(who)
	if who == "Jay" then
		local tagged = CollectionService:GetTagged("JayNPC")
		for _, m in ipairs(tagged) do
			if m:IsA("Model") and m:IsDescendantOf(Workspace) then
				return m
			end
		end
		return Workspace:FindFirstChild("Jay")
	end
	return Workspace:FindFirstChild("Dan")
end

local function anyPlayerAttr(attrName)
	for _, p in ipairs(Players:GetPlayers()) do
		if p:GetAttribute(attrName) == true then
			return true
		end
		local c = p.Character
		if c and c:GetAttribute(attrName) == true then
			return true
		end
	end
	return false
end

-- Returns nil when the monster may be stunned, otherwise the ignore reason.
local function stunBlockReason(who, model, root)
	if Workspace:GetAttribute("RacEndingActive") == true or ReplicatedStorage:GetAttribute("RacEndingStarted") == true then
		return "gameover"
	end
	if anyPlayerAttr("RacDeathQuoteActive") then
		return "gameover"
	end
	local hum = model:FindFirstChildOfClass("Humanoid")
	if not hum or hum.Health <= 0 then
		return "dead"
	end
	if who == "Jay" then
		-- JayCapture / Attacks set JayCaptured on the victim while Jay grabs, carries or hangs them
		if anyPlayerAttr("JayCaptured") then
			return "carrying"
		end
	else
		-- DanCarry sets DanCarryPhase/DanCarryTarget on Dan for the catch, lift, carry, bike and quote sequence
		if model:GetAttribute("DanCarryPhase") ~= nil or model:GetAttribute("DanCarryTarget") ~= nil then
			return "carrying"
		end
		if anyPlayerAttr("DanCaptured") or anyPlayerAttr("MonsterCaptured") or anyPlayerAttr("DanControlsLocked") then
			return "carrying"
		end
	end
	if root.Anchored and ReplicatedStorage:GetAttribute("RacGameStarted") ~= true then
		return "not_started"
	end
	return nil
end

local function releaseStun(who, why)
	local st = stunState[who]
	local a = st.active
	if not a then
		return
	end
	st.active = nil
	if a.conn then
		a.conn:Disconnect()
	end
	if a.constraint and a.constraint.Parent then
		a.constraint:Destroy()
	end
	if a.anchorAtt and a.anchorAtt.Parent then
		a.anchorAtt:Destroy()
	end
	if a.rootAtt and a.rootAtt.Parent then
		a.rootAtt:Destroy()
	end
	if a.anchor and a.anchor.Parent then
		a.anchor:Destroy()
	end
	local root = a.root
	if root and root.Parent then
		-- put back the exact pre-stun pose offset from the saved spot only if the hold moved nothing else
		if a.baseCF then
			root.CFrame = CFrame.new(root.Position) * (a.baseCF - a.baseCF.Position)
		end
		root.AssemblyLinearVelocity = Vector3.zero
		root.AssemblyAngularVelocity = Vector3.zero
	end
	local model = a.model
	if model and model.Parent then
		model:SetAttribute("RacBallStunUntil", nil)
	end
	st.immuneUntil = os.clock() + STUN_IMMUNITY_SECONDS
	print(string.format("RACBALL|stun_end|%s|%s|immune=%ds", who, why or "done", STUN_IMMUNITY_SECONDS))
end

local function hitStagger(who, a, ballVel)
	-- brief hit-stagger: tilt the anchored hold ~12 degrees away from the ball's travel, then ease back.
	-- The root is never translated, so the monster stays on its navmesh/floor spot.
	local anchor = a.anchor
	local base = a.baseCF
	local flat = Vector3.new(ballVel.X, 0, ballVel.Z)
	local axis = Vector3.new(1, 0, 0)
	if flat.Magnitude > 0.05 then
		axis = Vector3.new(0, 1, 0):Cross(flat.Unit)
	end
	local tilt = CFrame.fromAxisAngle(axis, math.rad(12))
	local rot = base - base.Position
	local function pose(k)
		return CFrame.new(base.Position) * CFrame.new():Lerp(tilt, k) * rot
	end
	task.spawn(function()
		local t0 = os.clock()
		while os.clock() - t0 < 0.10 and stunState[who].active == a and anchor.Parent do
			anchor.CFrame = pose((os.clock() - t0) / 0.10)
			RunService.Heartbeat:Wait()
		end
		local t1 = os.clock()
		while os.clock() - t1 < 0.20 and stunState[who].active == a and anchor.Parent do
			anchor.CFrame = pose(1 - (os.clock() - t1) / 0.20)
			RunService.Heartbeat:Wait()
		end
		if stunState[who].active == a and anchor.Parent then
			anchor.CFrame = base
		end
	end)
end

local function applyStun(who, model, root, ballVel)
	local st = stunState[who]
	local anchor = Instance.new("Part")
	anchor.Name = "RacBallStunAnchor"
	anchor.Size = Vector3.new(0.2, 0.2, 0.2)
	anchor.Transparency = 1
	anchor.Anchored = true
	anchor.CanCollide = false
	anchor.CanTouch = false
	anchor.CanQuery = false
	anchor.CastShadow = false
	anchor.Massless = true
	anchor.CFrame = root.CFrame
	anchor.Parent = activeFolder

	local anchorAtt = Instance.new("Attachment")
	anchorAtt.Name = "RacBallStunAnchorAtt"
	anchorAtt.Parent = anchor
	local rootAtt = Instance.new("Attachment")
	rootAtt.Name = "RacBallStunRootAtt"
	rootAtt.Parent = root

	local rc = Instance.new("RigidConstraint")
	rc.Name = "RacBallStunHold"
	rc.Attachment0 = anchorAtt
	rc.Attachment1 = rootAtt
	rc.Parent = anchor

	local a = {
		model = model,
		root = root,
		anchor = anchor,
		anchorAtt = anchorAtt,
		rootAtt = rootAtt,
		baseCF = root.CFrame,
		constraint = rc,
		endsAt = os.clock() + STUN_SECONDS,
	}
	st.active = a
	model:SetAttribute("RacBallStunUntil", Workspace:GetServerTimeNow() + STUN_SECONDS)
	root.AssemblyLinearVelocity = Vector3.zero
	root.AssemblyAngularVelocity = Vector3.zero
	hitStagger(who, a, ballVel)

	a.conn = RunService.Heartbeat:Connect(function()
		if st.active ~= a then
			return
		end
		if not root.Parent or not model.Parent then
			releaseStun(who, "gone")
			return
		end
		-- catch/carry/bike/game-over started during the stun: let go immediately so nothing is held
		local reason = stunBlockReason(who, model, root)
		if reason and reason ~= "not_started" then
			releaseStun(who, "released_" .. reason)
			return
		end
		if os.clock() >= a.endsAt then
			releaseStun(who, "done")
		end
	end)
end

-- Direct hit on a monster. Returns true when the contact was with a monster (handled or ignored).
local function onMonsterHit(who, player, ballVel)
	local model = findMonster(who)
	local root = model and model:FindFirstChild("HumanoidRootPart")
	if not (model and root and root:IsA("BasePart")) then
		print(string.format("RACBALL|hit|%s|ignored why=not_found", who))
		return
	end
	local st = stunState[who]
	if st.active then
		print(string.format("RACBALL|hit|%s|ignored why=already_stunned", who))
		return
	end
	local reason = stunBlockReason(who, model, root)
	if reason then
		print(string.format("RACBALL|hit|%s|ignored why=%s", who, reason))
		return
	end
	local now = os.clock()
	if now < st.immuneUntil then
		print(string.format("RACBALL|hit|%s|ignored why=immune(rem=%.1f)", who, st.immuneUntil - now))
		return
	end
	applyStun(who, model, root, ballVel)
	print(string.format("RACBALL|hit|%s|stun 2s", who))
	if player and player.Parent then
		pcall(function()
			Remotes.SamStatus:FireClient(player, "Direct hit!")
		end)
	end
end

-- Closest distance from point p to a part's oriented box.
local function distToPart(part, p)
	local lp = part.CFrame:PointToObjectSpace(p)
	local h = part.Size * 0.5
	local c = Vector3.new(math.clamp(lp.X, -h.X, h.X), math.clamp(lp.Y, -h.Y, h.Y), math.clamp(lp.Z, -h.Z, h.Z))
	return (lp - c).Magnitude
end

-- Which monster (if any) the ball at position p overlaps. Most monster visuals are CanQuery/CanTouch false, so
-- this geometric test against the character's visible BaseParts (plus its HumanoidRootPart) is used.
local function monsterAtBall(p)
	for _, who in ipairs({ "Jay", "Dan" }) do
		local model = findMonster(who)
		if model then
			for _, d in ipairs(model:GetDescendants()) do
				if d:IsA("BasePart") and d.Name ~= "RacBallStunAnchor" then
					if d.Transparency < 1 or d.Name == "HumanoidRootPart" then
						if distToPart(d, p) <= HIT_RADIUS then
							return who
						end
					end
				end
			end
		end
	end
	return nil
end

local function monsterOfPart(part)
	for _, who in ipairs({ "Jay", "Dan" }) do
		local model = findMonster(who)
		if model and part:IsDescendantOf(model) then
			return who
		end
	end
	return nil
end

local function playBallSound(parentPart, soundId, volume, speed, maxRange, stopAfter)
	local s = Instance.new("Sound")
	s.Name = "RacBallSfx"
	s.SoundId = soundId
	s.Volume = volume
	s.PlaybackSpeed = speed
	s.RollOffMode = Enum.RollOffMode.InverseTapered
	s.RollOffMinDistance = 10
	s.RollOffMaxDistance = maxRange or 70
	s.Parent = parentPart
	s:Play()
	task.delay(stopAfter or 1.2, function()
		if s and s.Parent then
			pcall(function() s:Stop() end)
			s:Destroy()
		end
	end)
end

-- Fallback dropped-item builder if _G.RacItemDrop is not yet exported
local function spawnDroppedFallback(itemId, centre)
	local dropFolder = Workspace:FindFirstChild(DROP_FOLDER_NAME)
	if not dropFolder then
		dropFolder = Instance.new("Folder")
		dropFolder.Name = DROP_FOLDER_NAME
		dropFolder.Parent = Workspace
	end
	local model = ItemModels.Build(itemId)
	local handle = model.PrimaryPart or model:FindFirstChild("Handle")
	if not (handle and handle:IsA("BasePart")) then
		model:Destroy()
		return nil
	end
	stripGlow(model)
	local box = Instance.new("Part")
	box.Name = "RacDropCollider"
	box.Shape = Enum.PartType.Ball
	box.Size = Vector3.new(1.2, 1.2, 1.2)
	box.Transparency = 1
	box.Material = Enum.Material.SmoothPlastic
	box.Anchored = false
	box.CanCollide = true
	box.CanQuery = true
	box.CanTouch = false
	box.CastShadow = false
	box.CustomPhysicalProperties = PhysicalProperties.new(0.8, 0.6, 0.15, 1, 1)
	pcall(function()
		if PhysicsService:IsCollisionGroupRegistered("RacNE2Player") then
			box.CollisionGroup = "RacNE2Player"
		end
	end)
	box.CFrame = CFrame.new(centre)
	box.Parent = model
	local delta = box.CFrame * handle.CFrame:Inverse()
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") and d ~= box then
			d.Anchored = false
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
			d.Massless = true
			d.CastShadow = false
			d.CFrame = delta * d.CFrame
			local w = Instance.new("WeldConstraint")
			w.Name = "RacDropWeld"
			w.Part0 = box
			w.Part1 = d
			w.Parent = box
		end
	end
	model.PrimaryPart = box
	model.Name = DROP_MODEL_NAME
	model:SetAttribute("RacDropItem", itemId)
	CollectionService:AddTag(model, DROP_TAG)
	model.Parent = dropFolder
	pcall(function() box:SetNetworkOwner(nil) end)

	local prompt = Instance.new("ProximityPrompt")
	prompt.Name = "RacDropPickupPrompt"
	prompt.ActionText = "Pick up"
	prompt.ObjectText = Items.Labels[itemId] or itemId
	prompt.HoldDuration = 0
	prompt.MaxActivationDistance = 8
	prompt.RequiresLineOfSight = false
	prompt.Parent = box
	prompt.Triggered:Connect(function(player)
		if not model.Parent or model:GetAttribute("Taken") then return end
		local inv = _G.JayInventory
		if not (inv and inv.GiveItem) then return end
		model:SetAttribute("Taken", true)
		local ok, err = inv.GiveItem(player, itemId)
		if ok then
			print(string.format("RACINV|PICKUP_DROPPED|%s|%s|pos=%s", player.Name, itemId, fmtPos(model:GetPivot().Position)))
			Remotes.PickupNotify:FireClient(player, itemId)
			model:Destroy()
		else
			model:SetAttribute("Taken", nil)
			Remotes.SamStatus:FireClient(player, RacInvLogic.formatFullHint(err))
		end
	end)
	return model, box
end

local function convertToDroppedItem(restPos, thrower)
	local safePos = restPos + Vector3.new(0, 0.25, 0)
	-- worker's RacItemDrop API: ServerStorage.RacItemDropApi:Invoke("Spawn", itemId, player) builds a normal RacDropped
	-- pickup in front of the player (inventory untouched); we then move it to where the ball came to rest.
	local api = game:GetService("ServerStorage"):FindFirstChild("RacItemDropApi")
	if api and api:IsA("BindableFunction") and thrower and thrower.Parent and thrower.Character then
		local ok, model = pcall(function() return api:Invoke("Spawn", ITEM_ID, thrower) end)
		if ok and typeof(model) == "Instance" and model:IsA("Model") then
			pcall(function() model:PivotTo(CFrame.new(safePos)) end)
			return model
		end
	end
	return spawnDroppedFallback(ITEM_ID, safePos)
end

local function isValidImpactHit(hit, throwerChar, elapsed)
	if not hit or not hit:IsA("BasePart") then return false end
	if not hit.CanCollide then return false end
	if hit:IsDescendantOf(activeFolder) then return false end
	if elapsed < 0.25 and throwerChar and hit:IsDescendantOf(throwerChar) then
		return false
	end
	local avoidF = Workspace:FindFirstChild("DanAvoidZones")
	if avoidF and hit:IsDescendantOf(avoidF) then return false end
	return true
end

local function spawnProjectile(player, char, hrp, aimPoint)
	local origin = hrp.Position + Vector3.new(0, 1.5, 0)
	local rawDir
	if typeof(aimPoint) == "Vector3" then
		local delta = aimPoint - origin
		if delta.Magnitude > 0.5 then
			rawDir = delta.Unit
		end
	end
	if not rawDir then
		rawDir = hrp.CFrame.LookVector
	end
	-- Keep throw direction slightly buoyant so it arcs cleanly down halls
	local dir = rawDir.Unit

	-- Check wall right in front of player so ball never spawns inside a wall
	local castParams = RaycastParams.new()
	castParams.FilterType = Enum.RaycastFilterType.Exclude
	castParams.FilterDescendantsInstances = { char, activeFolder }
	castParams.RespectCanCollide = true
	castParams.IgnoreWater = true
	local forwardDist = 2.2
	local block = Workspace:Raycast(origin, dir * (forwardDist + 0.7), castParams)
	if block then
		forwardDist = math.max(0.6, block.Distance - 0.7)
	end
	local spawnPos = origin + dir * forwardDist

	local visual = ItemModels.Build(ITEM_ID)
	local handle = visual.PrimaryPart or visual:FindFirstChild("Handle")
	if not (handle and handle:IsA("BasePart")) then
		visual:Destroy()
		return false
	end
	stripGlow(visual)

	local projModel = Instance.new("Model")
	projModel.Name = "RacVolleyballProjectile"

	local ball = Instance.new("Part")
	ball.Name = "BallCollider"
	ball.Shape = Enum.PartType.Ball
	ball.Size = Vector3.new(1.15, 1.15, 1.15)
	ball.Transparency = 1
	ball.Material = Enum.Material.SmoothPlastic
	ball.Anchored = false
	ball.CanCollide = true
	ball.CanQuery = true
	ball.CanTouch = true
	ball.CastShadow = false
	ball.CustomPhysicalProperties = PhysicalProperties.new(0.45, 0.35, 0.72, 1, 1)
	pcall(function()
		if PhysicsService:IsCollisionGroupRegistered("RacNE2Player") then
			ball.CollisionGroup = "RacNE2Player"
		end
	end)
	ball.CFrame = CFrame.new(spawnPos, spawnPos + dir)
	ball.Parent = projModel

	local delta = ball.CFrame * handle.CFrame:Inverse()
	for _, d in ipairs(visual:GetDescendants()) do
		if d:IsA("BasePart") then
			d.Anchored = false
			d.CanCollide = false
			d.CanQuery = false
			d.CanTouch = false
			d.Massless = true
			d.CastShadow = false
			d.CFrame = delta * d.CFrame
			d.Parent = projModel
			local w = Instance.new("WeldConstraint")
			w.Name = "BallVisualWeld"
			w.Part0 = ball
			w.Part1 = d
			w.Parent = ball
		end
	end
	visual:Destroy()

	-- Subtle Trail with LightEmission = 0 (only visible in candle light, never glows in pitch black)
	local att0 = Instance.new("Attachment")
	att0.Name = "TrailTop"
	att0.Position = Vector3.new(0, 0.38, 0)
	att0.Parent = ball
	local att1 = Instance.new("Attachment")
	att1.Name = "TrailBot"
	att1.Position = Vector3.new(0, -0.38, 0)
	att1.Parent = ball
	local trail = Instance.new("Trail")
	trail.Name = "VolleyballTrail"
	trail.Attachment0 = att0
	trail.Attachment1 = att1
	trail.LightEmission = 0
	trail.LightInfluence = 1
	trail.Color = ColorSequence.new(Color3.fromRGB(238, 234, 218))
	trail.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.45),
		NumberSequenceKeypoint.new(1, 1.0),
	})
	trail.Lifetime = 0.30
	trail.MinLength = 0.15
	trail.FaceCamera = true
	trail.Parent = ball

	projModel.PrimaryPart = ball
	projModel.Parent = activeFolder
	pcall(function() ball:SetNetworkOwner(nil) end)

	-- Launch velocity + topspin
	local launchVel = dir * 62 + Vector3.new(0, 14, 0)
	ball.AssemblyLinearVelocity = launchVel
	local right = ball.CFrame.RightVector
	ball.AssemblyAngularVelocity = right * 14

	-- Crisp spike slap sound + subtle screen shake kick for thrower
	playBallSound(ball, SOUND_BOUNCE, 0.85, 1.45, 55, 0.5)
	RacScreenShake.Shake(player, "VolleyballThrow", 0.35, 0.22)
	print(string.format("RACBALL|throw|%s", player.Name))

	local launchedAt = os.clock()
	local firstImpacted = false
	local firstImpactAt = nil
	local monsterHitDone = false
	local prevPos = spawnPos
	local handleImpact
	local prevVel = launchVel

	-- Direct-hit test: only before the first bounce, or within FIRST_BOUNCE_WINDOW of it.
	local function checkMonsterHit(pos)
		if monsterHitDone then return end
		if firstImpacted and firstImpactAt and os.clock() - firstImpactAt > FIRST_BOUNCE_WINDOW then return end
		local who = monsterAtBall(pos)
		if not who then
			-- swept samples between the previous and current position (fast ball)
			local seg = pos - prevPos
			local steps = math.min(8, math.ceil(seg.Magnitude / 0.4))
			for i = 1, steps - 1 do
				who = monsterAtBall(prevPos + seg * (i / steps))
				if who then break end
			end
		end
		if who then
			monsterHitDone = true
			if not firstImpacted then
				-- the monster is the first thing the ball hits: big SMACK + impact log
				handleImpact(pos, prevVel.Magnitude)
			else
				playBallSound(ball, SOUND_SMACK, 1.6, 1.1, 95, 0.7)
			end
			onMonsterHit(who, player, prevVel)
		end
	end
	local lastBounceSfx = 0
	local restAccum = 0
	local finished = false
	local lastSafePos = spawnPos
	local touchConn, hbConn

	handleImpact = function(impactPos, speed)
		local now = os.clock()
		if not firstImpacted then
			firstImpacted = true
			lastBounceSfx = now
			-- Loud echoing gym volleyball SMACK on first impact
			playBallSound(ball, SOUND_SMACK, 1.45, 1.18, 90, 0.65)
			firstImpactAt = now
			print(string.format("RACBALL|impact|%s", fmtPos(impactPos)))
		elseif now - lastBounceSfx >= 0.16 and speed >= 6.0 then
			lastBounceSfx = now
			local vol = math.clamp(speed / 38.0, 0.40, 0.85)
			local pitch = 1.05 + math.clamp(speed / 90.0, 0, 0.22)
			playBallSound(ball, SOUND_BOUNCE, vol, pitch, 60, 0.55)
		end
	end

	local function finish(restPos)
		if finished then return end
		finished = true
		if touchConn then touchConn:Disconnect() end
		if hbConn then hbConn:Disconnect() end
		local finalPos = restPos or lastSafePos
		if projModel and projModel.Parent then
			projModel:Destroy()
		end
		convertToDroppedItem(finalPos, player)
	end

	touchConn = ball.Touched:Connect(function(hit)
		if finished then return end
		local elapsed = os.clock() - launchedAt
		if not isValidImpactHit(hit, char, elapsed) then
			return
		end
		local who = monsterOfPart(hit)
		if who then
			checkMonsterHit(ball.Position)
			if not firstImpacted then
				handleImpact(ball.Position, math.max(ball.AssemblyLinearVelocity.Magnitude, prevVel.Magnitude))
			end
			return
		end
		local speed = math.max(ball.AssemblyLinearVelocity.Magnitude, prevVel.Magnitude)
		handleImpact(ball.Position, speed)
	end)

	hbConn = RunService.Heartbeat:Connect(function(dt)
		if finished or not ball or not ball.Parent then
			finish(lastSafePos)
			return
		end
		local pos = ball.Position
		local vel = ball.AssemblyLinearVelocity
		local speed = vel.Magnitude
		local elapsed = os.clock() - launchedAt
		checkMonsterHit(pos)
		prevPos = pos

		if pos.Y > -60 then
			lastSafePos = pos
		else
			-- Void rescue
			finish(lastSafePos)
			return
		end

		-- Backup impact detector for high-speed hits where Touched may lag
		if not firstImpacted and elapsed > 0.08 then
			local dv = (vel - prevVel).Magnitude
			if dv > 18 then
				handleImpact(pos, math.max(speed, prevVel.Magnitude))
			end
		end
		prevVel = vel

		if firstImpacted then
			if speed < 1.8 then
				restAccum += dt
				if restAccum >= 0.45 then
					finish(pos)
					return
				end
			else
				restAccum = 0
			end
		end

		if elapsed >= 8.0 then
			if not firstImpacted then
				handleImpact(pos, speed)
			end
			finish(pos)
		end
	end)

	return true
end

local function onThrow(player, aimPoint)
	local now = os.clock()
	if lastThrowAt[player] and now - lastThrowAt[player] < THROW_COOLDOWN then
		return
	end
	if ReplicatedStorage:GetAttribute("RacGameStarted") ~= true then
		return
	end
	if Workspace:GetAttribute("RacEndingActive") == true or ReplicatedStorage:GetAttribute("RacEndingStarted") == true then
		return
	end
	if player:GetAttribute("RacEliminated") == true then
		return
	end
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	if not (hum and hrp and hum.Health > 0) then
		return
	end
	if carriedByMonster(player, char) then
		return
	end

	local inv = _G.JayInventory
	if not (inv and inv.GetSlots and inv.SetSlots) then
		return
	end
	local slots, sel = inv.GetSlots(player)
	if slots[sel] ~= ITEM_ID then
		return
	end

	lastThrowAt[player] = now
	slots[sel] = ""
	inv.SetSlots(player, slots, sel)

	local ok = spawnProjectile(player, char, hrp, aimPoint)
	if not ok then
		-- Restore item if projectile somehow failed to build
		inv.GiveItem(player, ITEM_ID)
	end
end

ThrowEvent.OnServerEvent:Connect(function(player, aimPoint)
	local ok, err = pcall(onThrow, player, aimPoint)
	if not ok then
		warn("RACBALL|ERROR|" .. player.Name .. "|" .. tostring(err))
	end
end)

Players.PlayerRemoving:Connect(function(player)
	lastThrowAt[player] = nil
end)

local function clearActive()
	releaseStun("Jay", "round_reset")
	releaseStun("Dan", "round_reset")
	for _, c in ipairs(activeFolder:GetChildren()) do
		c:Destroy()
	end
	stunState.Jay.immuneUntil = 0
	stunState.Dan.immuneUntil = 0
end

local wasStarted = ReplicatedStorage:GetAttribute("RacGameStarted") == true
ReplicatedStorage:GetAttributeChangedSignal("RacGameStarted"):Connect(function()
	local started = ReplicatedStorage:GetAttribute("RacGameStarted") == true
	if wasStarted and not started then
		clearActive()
	end
	wasStarted = started
end)
ReplicatedStorage:GetAttributeChangedSignal("RacRoundReset"):Connect(clearActive)

print("RACBALL|INIT|RacVolleyball ready|cooldown=2.0|stun=2s|immunity=6s|direct_hit_only")
