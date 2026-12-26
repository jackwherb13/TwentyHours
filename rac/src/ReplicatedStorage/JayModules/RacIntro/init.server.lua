-- RacIntro (Script, RunContext = Server): opening sequence for 20 Hour Weeks (Gabe, Dec 17 2026).
--   * Works out when the map is fully built and publishes that for the START screen (RacIntroClient).
--   * Until a player presses START, their character waits on an invisible pad high above the front of the RAC,
--     shielded from Dan (DanCatchImmuneUntil) and Jay (JayCaptured, which Jay's own PlayerState skips).
--   * START -> the character stands just inside the RAC's front doors, movement held, and the client plays
--     lights on -> flicker -> power-out boom -> blackout. Then movement is released (+ a short grace).
--   * Once per session: respawns after that never show the screen or the sequence again.
-- Lighting is never changed here. NightLock keeps the server's horror lighting exactly as it was; the "lights on"
-- look is client-only and is destroyed at the boom.
-- Log tag: INTRO|SERVER|...

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")
local RunService = game:GetService("RunService")
if not RunService:IsServer() then return end

local C = require(script:WaitForChild("IntroConfig"))
-- rb33 (Gabe, Dec 17 2026): monsters (Dan, Jay, interns) stay frozen until the blackout boom. This replicated flag is
-- false from server start and becomes true at the boom (see runIntro). If the intro is disabled there is no boom,
-- so the game counts as started right away.
-- rb39 FIX: previous `C.Enabled == true and false or true` always evaluated to `true` in Lua!
-- Always initialize RacGameStarted = false at server boot when the intro is enabled (never resets after boom).
ReplicatedStorage:SetAttribute("RacGameStarted", not C.Enabled)
if not C.Enabled then
	print("INTRO|SERVER|disabled (IntroConfig.Enabled = false)")
	return
end

local function log(fmt, ...)
	print("INTRO|SERVER|" .. string.format(fmt, ...))
end
local function now() return workspace:GetServerTimeNow() end

---------------------------------------------------------------- remotes
local old = ReplicatedStorage:FindFirstChild("RacIntroRemotes")
if old then old:Destroy() end
local remotes = Instance.new("Folder")
remotes.Name = "RacIntroRemotes"
local startEvent = Instance.new("RemoteEvent")
startEvent.Name = "Start" -- client -> server: START pressed
startEvent.Parent = remotes
local seqEvent = Instance.new("RemoteEvent")
seqEvent.Name = "Sequence" -- server -> client: ("ready", frontCF) / ("begin", startAt, info) / ("rejected", reason)
seqEvent.Parent = remotes
-- rb53: client -> server: this client's flyover + monster bios sequence finished (server sets RacIntroBiosDone)
local biosEvent = Instance.new("RemoteEvent")
biosEvent.Name = "BiosDone"
biosEvent.Parent = remotes
remotes:SetAttribute("Ready", false)
remotes:SetAttribute("Status", "Starting up")
remotes:SetAttribute("Progress", 0)
remotes.Parent = ReplicatedStorage

---------------------------------------------------------------- helpers
local function charsList()
	local list = {}
	for _, p in ipairs(Players:GetPlayers()) do
		if p.Character then table.insert(list, p.Character) end
	end
	for _, d in ipairs(workspace:GetDescendants()) do
		if d:IsA("Humanoid") and d.Parent then table.insert(list, d.Parent) end
	end
	return list
end

local function floorAt(x, z, fromY)
	local rp = RaycastParams.new()
	rp.FilterType = Enum.RaycastFilterType.Exclude
	rp.FilterDescendantsInstances = charsList()
	rp.RespectCanCollide = true
	rp.IgnoreWater = true
	local hit = workspace:Raycast(Vector3.new(x, fromY or 7, z), Vector3.new(0, -30, 0), rp)
	return hit and hit.Position.Y or nil, hit and hit.Instance or nil
end

local function clearAt(pos)
	local op = OverlapParams.new()
	op.FilterType = Enum.RaycastFilterType.Exclude
	op.FilterDescendantsInstances = charsList()
	op.RespectCanCollide = true
	local parts = workspace:GetPartBoundsInBox(CFrame.new(pos + Vector3.new(0, 2.9, 0)), Vector3.new(2.2, 5.2, 2.2), op)
	return #parts == 0, parts[1]
end

---------------------------------------------------------------- front of the RAC
local frontCF -- where the character stands (HumanoidRootPart CFrame), computed once the map is built
local frontWhy = "default"

local function computeFront()
	local look = nil
	local base = nil
	local sp = workspace:FindFirstChild(C.SpawnPartName, true)
	if sp and sp:IsA("BasePart") then
		base = sp.Position
		look = Vector3.new(sp.CFrame.LookVector.X, 0, sp.CFrame.LookVector.Z)
		frontWhy = "Workspace part " .. sp:GetFullName()
	else
		base = C.FrontSpawn
		look = Vector3.new(C.FrontLookAt.X - base.X, 0, C.FrontLookAt.Z - base.Z)
		frontWhy = "IntroConfig.FrontSpawn"
	end
	if look.Magnitude < 0.01 then look = -Vector3.xAxis end
	look = look.Unit
	-- try the spot, then rings around it, until there's floor under it and room to stand
	local tries = { Vector2.zero }
	for r = 1, C.FrontSearchRadius do
		for i = 0, 7 do
			local a = i * math.pi / 4
			table.insert(tries, Vector2.new(math.cos(a) * r, math.sin(a) * r))
		end
	end
	for _, o in ipairs(tries) do
		local x, z = base.X + o.X, base.Z + o.Y
		local fy, fpart = floorAt(x, z, (sp and sp.Position.Y + 4) or 7) -- start under any lobby ceiling
		if fy then
			local feet = Vector3.new(x, fy, z)
			local ok, blocker = clearAt(feet)
			if ok then
				local hrpPos = feet + Vector3.new(0, 3, 0)
				log("front|%s|stand at %.2f,%.2f,%.2f (floor Y %.2f on %s)|facing %.2f,%.2f|offset %.1f from the configured spot",
					frontWhy, hrpPos.X, hrpPos.Y, hrpPos.Z, fy, fpart and fpart:GetFullName() or "?", look.X, look.Z, o.Magnitude)
				return CFrame.lookAt(hrpPos, hrpPos + look)
			elseif o.Magnitude == 0 then
				log("front|configured spot blocked by %s, searching nearby", blocker and blocker:GetFullName() or "?")
			end
		end
	end
	local hrpPos = Vector3.new(base.X, (base.Y ~= 0 and base.Y or 0) + 3, base.Z)
	warn("INTRO|SERVER|front|no clear floor found near the configured spot; using it anyway")
	return CFrame.lookAt(hrpPos, hrpPos + look)
end

---------------------------------------------------------------- holding pad (START screen)
local holdCF
local function ensureHoldPad()
	local pad = workspace:FindFirstChild(C.HoldPadName)
	local center = (frontCF and frontCF.Position or Vector3.new(C.FrontSpawn.X, 0, C.FrontSpawn.Z))
	local padPos = Vector3.new(center.X, C.HoldHeight, center.Z)
	if not pad then
		pad = Instance.new("Part")
		pad.Name = C.HoldPadName
		pad.Anchored = true
		pad.CanCollide = true
		pad.CanQuery = true -- SpawnFix's ground ray must see it (so it never "rescues" a waiting player)
		pad.CanTouch = false
		pad.Transparency = 1
		pad.CastShadow = false
		pad.Size = Vector3.new(12, 1, 12)
		pad.Parent = workspace
	end
	pad.CFrame = CFrame.new(padPos)
	holdCF = CFrame.lookAt(padPos + Vector3.new(0, 3.5, 0), padPos + Vector3.new(0, 3.5, 0) + (frontCF and frontCF.LookVector or -Vector3.xAxis))
	return pad
end
ensureHoldPad()

---------------------------------------------------------------- shields (no catches while on the screen / in the intro)
local function shield(player, untilTime)
	player:SetAttribute("DanCatchImmuneUntil", math.max(player:GetAttribute("DanCatchImmuneUntil") or 0, untilTime))
	local char = player.Character
	if char then
		char:SetAttribute("RacIntroShield", true)
		-- Keep the intro flag set even if JayCaptured was already true, otherwise unshield cannot clear it.
		if char:GetAttribute("JayCaptured") ~= true or char:GetAttribute("RacIntroSetJayCaptured") == true then
			char:SetAttribute("JayCaptured", true) -- Jay's PlayerState.isCapturable / JayCapture skip this character
			char:SetAttribute("RacIntroSetJayCaptured", true)
		end
	end
end
local function unshield(player)
	local char = player.Character
	if char and (char:GetAttribute("RacIntroSetJayCaptured") or char:GetAttribute("RacIntroShield")) then
		char:SetAttribute("JayCaptured", nil)
		char:SetAttribute("RacIntroSetJayCaptured", nil)
	end
	if char then char:SetAttribute("RacIntroShield", nil) end
	player:SetAttribute("RacCatchOpen", true)
end

---------------------------------------------------------------- per-player state
-- state: "menu" (START screen) -> "intro" (sequence) -> "done"
local states = {}
local function setState(player, s)
	states[player] = s
	player:SetAttribute("RacIntroState", s)
end

local function rootOf(player)
	local ch = player.Character
	return ch and ch:FindFirstChild("HumanoidRootPart"), ch and ch:FindFirstChildOfClass("Humanoid")
end

---------------------------------------------------------------- rb58: duo spacing (side offsets by stable slot)
-- Slot = order players were first seen by this script (stable across respawns and rb57 re-parks).
-- 1 player: no offset. 2 players: -3 / +3 studs along the CFrame's RightVector. More: -3, 0, +3, ...
local slots = {}
local respaceParked -- rb58 forward declaration
local nextSlot = 0
local function slotOf(player)
	if not slots[player] then
		nextSlot += 1
		slots[player] = nextSlot
	end
	return slots[player]
end
local function wantedOffset(player)
	local present = {}
	for p in pairs(slots) do
		if p.Parent then table.insert(present, slots[p]) end
	end
	table.sort(present)
	if #present <= 1 then return 0 end
	local rank = 1
	for i, s in ipairs(present) do
		if s == slotOf(player) then rank = i end
	end
	if #present == 2 then return rank == 1 and -3 or 3 end
	return (rank - (#present + 1) / 2) * 3
end
-- side offset that doesn't put the character inside a wall: raycast sideways, else try forward/back
local function safeOffsetCF(base, player, where)
	local want = wantedOffset(player)
	local slot = slotOf(player)
	if want == 0 then return base, slot, 0, "centre" end
	local rp = RaycastParams.new()
	rp.FilterType = Enum.RaycastFilterType.Exclude
	rp.FilterDescendantsInstances = charsList()
	rp.RespectCanCollide = true
	local right = base.RightVector
	local function clearDist(dir, dist)
		local hit = workspace:Raycast(base.Position, dir * (dist + 1.5), rp)
		if not hit then return dist end
		return math.max(0, (hit.Position - base.Position).Magnitude - 1.5)
	end
	local dir = want > 0 and right or -right
	local got = clearDist(dir, math.abs(want))
	if got >= math.abs(want) - 0.05 then
		return base + dir * got, slot, (want > 0 and got or -got), "side"
	end
	-- sideways blocked: fall back to forward/back along LookVector
	local look = base.LookVector
	local fb = want > 0 and look or -look
	local got2 = clearDist(fb, math.abs(want))
	if got2 >= 1 then
		return base + fb * got2, slot, (want > 0 and got2 or -got2), "forward/back"
	end
	if got >= 1 then
		return base + dir * got, slot, (want > 0 and got or -got), "side-clamped"
	end
	return base, slot, 0, "blocked"
end
local lastLogged = {}
local function logSlot(player, where, slot, off, how, cf)
	local key = string.format("%s|%d|%.2f|%s", where, slot, off, how)
	if lastLogged[player] == key then return end
	lastLogged[player] = key
	log("SLOT|%s|%s|slot=%d|offset=%.2f|%s|at %.2f,%.2f,%.2f", player.Name, where, slot, off, how, cf.X, cf.Y, cf.Z)
end

local function park(player, why)
	local hrp = rootOf(player)
	if not hrp then return end
	ensureHoldPad()
	hrp.Anchored = true
	slotOf(player)
	local cf, slot, off, how = safeOffsetCF(holdCF, player, "hold")
	player.Character:PivotTo(cf)
	if why or off ~= 0 then logSlot(player, "hold", slot, off, how, cf) end
	hrp.AssemblyLinearVelocity = Vector3.zero
	if why then log("park|%s|%s|waiting on the START screen at %.0f,%.0f,%.0f", player.Name, why, holdCF.X, holdCF.Y, holdCF.Z) end
end

local function onCharacter(player, char)
	local hrp = char:WaitForChild("HumanoidRootPart", 10)
	if not hrp or player.Character ~= char then return end
	if states[player] == "done" then return end
	if states[player] == "menu" then
		shield(player, now() + 3600)
		park(player, "spawned")
		-- keep them there (SpawnFix and other spawn scripts run in the first seconds)
		task.spawn(function()
			while char.Parent and player.Parent and states[player] == "menu" and player.Character == char do
				local r = char:FindFirstChild("HumanoidRootPart")
				local target = holdCF and select(1, safeOffsetCF(holdCF, player, "hold")) or holdCF
				if r and ((r.Position - target.Position).Magnitude > 6 or not r.Anchored) then
					park(player, nil)
				end
				shield(player, now() + 3600)
				task.wait(0.5)
			end
		end)
	end
end

-- rb53 start-menu hook (worker 3's RacGameMode). Handshake attributes live on ReplicatedStorage:
--   RacIntroBiosDone (set here) -> RacGameMode shows its menu; host presses Play -> RacMode, RacDuo, RacStartPressed=true.
--   RacGameMode never sets RacGameStarted; this script does, at the single blackout boom.
local function gameModePresent()
	local mods = ReplicatedStorage:FindFirstChild("JayModules")
	if mods and mods:FindFirstChild("RacGameMode") then return true end
	for _, a in ipairs({ "RacMode", "RacDuo", "RacStartPressed" }) do
		if ReplicatedStorage:GetAttribute(a) ~= nil then return true end
	end
	return false
end
local hook = { on = false, boomDone = false, startAt = nil, biosPlayers = {} }
local round = { id = 0, lastSeq = nil, resetAt = nil } -- rb57: Studio Hardcore re-arm (RacRoundReset)
local function hookOn()
	if not hook.on and gameModePresent() then
		hook.on = true
		remotes:SetAttribute("StartMenuHook", true) -- clients read this (replicated)
		log("rb53|start-menu hook on (RacGameMode present)")
	end
	return hook.on
end
hookOn()
task.spawn(function() -- RacGameMode may be added a moment after this script starts
	local jm = ReplicatedStorage:WaitForChild("JayModules", 60)
	if jm then
		hookOn()
		jm.ChildAdded:Connect(function() hookOn() end)
	end
end)
for _, a in ipairs({ "RacMode", "RacDuo", "RacStartPressed" }) do
	ReplicatedStorage:GetAttributeChangedSignal(a):Connect(function() hookOn() end)
end

local function startedOrDone()
	return hook.boomDone or ReplicatedStorage:GetAttribute("RacGameStarted") == true
end

local function skipToGame(player, why)
	-- joined after the boom: no START screen, no intro, no second blackout; straight into the dark game
	setState(player, "done")
	player:SetAttribute("RacIntroSkip", true)
	player:SetAttribute("RacIntroDone", true)
	player:SetAttribute("RacCatchOpen", true)
	log("late-join|%s|%s|skipped intro, straight to the game", player.Name, why)
end

local catchUpLate -- rb53 forward declaration
Players.PlayerAdded:Connect(function(player)
	if startedOrDone() then
		skipToGame(player, "joined after RacGameStarted")
		player.CharacterAdded:Connect(function(char)
			if states[player] == "menu" then
				-- rb57: after a Studio round reset this late joiner plays the intro again, so park like startup
				task.spawn(onCharacter, player, char)
				task.defer(catchUpLate, player)
				return
			end
			task.defer(function()
				local hrp = char:WaitForChild("HumanoidRootPart", 10)
				if hrp and frontCF and player.Character == char then
					slotOf(player)
					local lcf, lslot, loff, lhow = safeOffsetCF(frontCF, player, "front-late")
					char:PivotTo(lcf)
					logSlot(player, "front-late", lslot, loff, lhow, lcf)
				end
			end)
		end)
		return
	end
	setState(player, "menu")
	player.CharacterAdded:Connect(function(char)
		task.spawn(onCharacter, player, char)
		task.defer(catchUpLate, player) -- rb53: joined after Play, before the boom
	end)
	if player.Character then
		task.spawn(onCharacter, player, player.Character)
		task.defer(catchUpLate, player)
	end
	log("player|%s joined|START screen", player.Name)
	slotOf(player)
	task.defer(respaceParked, player) -- rb58: earlier players move to their side slot
end)
for _, p in ipairs(Players:GetPlayers()) do
	if startedOrDone() then skipToGame(p, "present after RacGameStarted") continue end
	setState(p, "menu")
	p.CharacterAdded:Connect(function(char)
		task.spawn(onCharacter, p, char)
		task.defer(catchUpLate, p) -- rb58: same as PlayerAdded
	end)
	if p.Character then
		task.spawn(onCharacter, p, p.Character)
		task.defer(catchUpLate, p)
	end
end
Players.PlayerRemoving:Connect(function(p) states[p] = nil; slots[p] = nil; lastLogged[p] = nil end)
Players.PlayerRemoving:Connect(function() task.defer(respaceParked, nil) end) -- rb58
respaceParked = function(except)
	for _, p in ipairs(Players:GetPlayers()) do
		if p ~= except and states[p] == "menu" and p.Character then park(p, nil) end
	end
end


---------------------------------------------------------------- readiness
local ready = false
task.spawn(function()
	local t0 = os.clock()
	local n = #C.Required
	local cap = C.RequiredTotalCap or 60
	for i, req in ipairs(C.Required) do
		remotes:SetAttribute("Status", req.label)
		remotes:SetAttribute("Progress", (i - 1) / (n + 1))
		local s = os.clock()
		local ok = false
		while os.clock() - s < C.RequiredTimeout and os.clock() - t0 < cap do
			if req.kind == "attr" then ok = workspace:GetAttribute(req.name) == true
			else ok = workspace:FindFirstChild(req.name) ~= nil end
			if ok then break end
			task.wait(0.25)
		end
		if ok then
			log("ready-step|%s|%s ok after %.1f s", req.label, req.name, os.clock() - s)
		else
			warn(string.format("INTRO|SERVER|ready-step|%s|%s NOT seen after %.1f s (step cap %d s, total cap %d s), continuing",
				req.label, req.name, os.clock() - s, C.RequiredTimeout, cap))
		end
	end
	remotes:SetAttribute("Status", "Finishing up")
	remotes:SetAttribute("Progress", n / (n + 1))
	local s = os.clock()
	local seen = {}
	while os.clock() - s < C.OptionalTimeout do
		local all = true
		for _, a in ipairs(C.Optional) do
			if workspace:GetAttribute(a) == true then seen[a] = true else all = false end
		end
		if all then break end
		task.wait(0.25)
	end
	if os.clock() - s >= C.OptionalTimeout then log("ready-step|optional wait hit its %.1f s cap", C.OptionalTimeout) end
	local opt = {}
	for _, a in ipairs(C.Optional) do table.insert(opt, a .. "=" .. tostring(seen[a] == true)) end
	task.wait(C.SettleSeconds)
	frontCF = computeFront()
	ensureHoldPad()
	remotes:SetAttribute("FrontCFrame", frontCF)
	remotes:SetAttribute("Status", "Ready")
	remotes:SetAttribute("Progress", 1)
	remotes:SetAttribute("ReadyAt", now())
	remotes:SetAttribute("Ready", true) -- race-free: clients check this attribute first ...
	ready = true
	seqEvent:FireAllClients("ready", frontCF) -- ... and also get this event if they were already waiting
	-- anyone already waiting moves to the new pad spot
	for _, p in ipairs(Players:GetPlayers()) do
		if states[p] == "menu" then park(p, nil) end
	end
	log("ready|map built in %.1f s|optional %s|streaming %s", os.clock() - t0, table.concat(opt, " "), tostring(workspace.StreamingEnabled))
end)

---------------------------------------------------------------- the sequence
local function defaults()
	local ws = StarterPlayer.CharacterWalkSpeed
	local jp = StarterPlayer.CharacterJumpPower
	local jh = StarterPlayer.CharacterJumpHeight
	return (ws and ws > 0) and ws or 16, (jp and jp > 0) and jp or 50, (jh and jh > 0) and jh or 7.2
end

local function runIntro(player, sharedBoomAt)
	setState(player, "intro")
	local char = player.Character
	local hrp, hum = rootOf(player)
	if not (char and hrp and hum) then
		setState(player, "menu")
		seqEvent:FireClient(player, "rejected", "Your character is still loading. Try again in a moment.")
		return
	end
	local flickerEnd = C.LeadIn + C.LitSeconds + C.FlickerSeconds
	local releaseAt = flickerEnd + C.AfterBoomSeconds
	local myRound = round.id
	shield(player, 0)
	player:SetAttribute("DanCatchImmuneUntil", now() + releaseAt + C.GraceSeconds + 2) -- replaces the START-screen hour
	if workspace.StreamingEnabled then
		pcall(function() player:RequestStreamAroundAsync(frontCF.Position, 5) end)
	end
	-- stand them at the front, movement held (they can still look around)
	local saved = { ws = hum.WalkSpeed, jp = hum.JumpPower, jh = hum.JumpHeight }
	local dws, djp, djh = defaults()
	slotOf(player)
	local fcf, fslot, foff, fhow = safeOffsetCF(frontCF, player, "front")
	char:PivotTo(fcf)
	logSlot(player, "front", fslot, foff, fhow, fcf)
	hrp.AssemblyLinearVelocity = Vector3.zero
	hrp.Anchored = false
	hum.WalkSpeed, hum.JumpPower, hum.JumpHeight = 0, 0, 0
	local hold = true
	task.spawn(function() -- JaySprint & co. may change WalkSpeed; keep it at 0 until release
		while hold and hum.Parent do
			if hum.WalkSpeed ~= 0 then hum.WalkSpeed = 0 end
			if hum.JumpPower ~= 0 then hum.JumpPower = 0 end
			if hum.JumpHeight ~= 0 then hum.JumpHeight = 0 end
			task.wait()
		end
	end)
	local t0 = now()
	log("start|%s|teleported to the front of the RAC %.2f,%.2f,%.2f (%s)|movement held", player.Name, frontCF.X, frontCF.Y, frontCF.Z, frontWhy)
	seqEvent:FireClient(player, "begin", t0, { frontCF = frontCF })
	task.delay(C.LeadIn, function() log("lights-on|%s|client lights the RAC (client-only, under the camera)", player.Name) end)
	task.delay(C.LeadIn + C.LitSeconds, function() log("flicker|%s", player.Name) end)
	if not sharedBoomAt then -- rb53 hook: one server-wide boom is scheduled by startFromMenu
	task.delay(flickerEnd, function()
		if myRound ~= round.id then return end -- rb57
		if hook.boomDone then return end
		hook.boomDone = true
		-- rb37: single-signal same-frame blackout. Set RacGameStarted = true and fire the client blackout
		-- event on the exact same server frame so server and client switch together without drifting.
		local boomT = workspace:GetServerTimeNow()
		if ReplicatedStorage:GetAttribute("RacGameStarted") ~= true then
			ReplicatedStorage:SetAttribute("RacGameStarted", true) -- monsters released at the boom (never set back)
		end
		seqEvent:FireAllClients("blackout", boomT)
		-- Count server-side enabled non-exit lights after blackout (printed only after blackout)
		local srvLights = 0
		for _, d in ipairs(workspace:GetDescendants()) do
			if d:IsA("Light") and d.Enabled then
				local isExit = false
				local cur = d
				while cur and cur ~= game do
					if string.find(string.lower(cur.Name), "exit", 1, true) then isExit = true break end
					cur = cur.Parent
				end
				if not isExit then srvLights += 1 end
			end
		end
		print(string.format("INTRO|BLACKOUT|lights=%d|frame=%d|side=server|player=%s", srvLights, math.floor(os.clock() * 60), player.Name))
	end)
	end -- rb53 hook: the start-menu path still releases movement and clears the intro shield below
	task.delay(releaseAt, function()
		if myRound ~= round.id then hold = false return end -- rb57: stale release from a previous round
		hold = false
		if hum.Parent then
			hum.WalkSpeed = (saved.ws and saved.ws > 0) and saved.ws or dws
			hum.JumpPower = (saved.jp and saved.jp > 0) and saved.jp or djp
			hum.JumpHeight = (saved.jh and saved.jh > 0) and saved.jh or djh
		end
		setState(player, "done")
		player:SetAttribute("RacIntroDone", true)
		log("game-started|%s|movement released (WalkSpeed %.1f)|catch grace %d s", player.Name, hum.WalkSpeed, C.GraceSeconds)
		task.delay(C.GraceSeconds, function()
			if myRound ~= round.id then return end -- rb57: stale grace timer from a previous round
			if player.Parent then
				unshield(player)
				log("grace-over|%s|Dan and Jay can catch you now", player.Name)
			end
		end)
	end)
end

---------------------------------------------------------------- rb53: hold for worker 3's start menu, then ONE boom
biosEvent.OnServerEvent:Connect(function(player, clientRound)
	if type(clientRound) == "number" and clientRound ~= round.id then return end -- rb57: report from an earlier round
	hook.biosPlayers[player] = true
	if ReplicatedStorage:GetAttribute("RacIntroBiosDone") ~= true then
		ReplicatedStorage:SetAttribute("RacIntroBiosDone", true)
		print("INTRO|BIOSDONE|by=" .. player.Name)
	end
end)
Players.PlayerRemoving:Connect(function(p) hook.biosPlayers[p] = nil end)

local function startFromMenu(why)
	if hook.startAt or startedOrDone() then return end
	hook.startAt = now()
	print(string.format("INTRO|START_PRESSED|t=%.2f|mode=%s|duo=%s|why=%s", hook.startAt,
		tostring(ReplicatedStorage:GetAttribute("RacMode")), tostring(ReplicatedStorage:GetAttribute("RacDuo")), why))
	local flickerEnd = C.LeadIn + C.LitSeconds + C.FlickerSeconds
	local boomAt = hook.startAt + flickerEnd
	for _, p in ipairs(Players:GetPlayers()) do
		if states[p] == "menu" then
			runIntro(p, true) -- teleport to the front, movement held, client "begin" (flicker runs on the shared clock)
		end
	end
	local myRound = round.id
	task.delay(math.max(0, boomAt - now()), function()
		if myRound ~= round.id then return end -- rb57: stale boom scheduled before a round reset
		if hook.boomDone then return end
		hook.boomDone = true
		local boomT = workspace:GetServerTimeNow()
		if ReplicatedStorage:GetAttribute("RacGameStarted") ~= true then
			ReplicatedStorage:SetAttribute("RacGameStarted", true) -- monsters released at the boom (never set back)
		end
		seqEvent:FireAllClients("blackout", boomT)
		print(string.format("INTRO|BLACKOUT|frame=%d|side=server|why=RacStartPressed|players=%d|round=%d", math.floor(os.clock() * 60), #Players:GetPlayers(), round.id))
	end)
end

-- a player who joins after Play was pressed but before the boom joins the running sequence
catchUpLate = function(player)
	if hook.startAt and not startedOrDone() and states[player] == "menu" then
		runIntro(player, true)
	end
end

-- rb53b: never block forever. Expected length of one flyover + bios pass, from the shot and card durations:
--   per shot: max(ShotSeconds - FadeOut, 0.5) + FadeOut; per bio card: duration + bios FadeOut.
local function biosPassSeconds()
	local tour = C.Tour or {}
	local shotSec = tour.ShotSeconds or 3.2
	local perShot = math.max(shotSec - (tour.FadeOut or 0.35), 0.5) + (tour.FadeOut or 0.35)
	local nShots = #(tour.Shots or {})
	local cards, cardSum, fadeOut = 0, 0, 0.35
	pcall(function()
		local mod = require(script.Parent.Parent:WaitForChild("RacMonsterBios", 5))
		fadeOut = mod.FadeOut or 0.35
		for _, e in ipairs(mod.Bios or {}) do
			cards += 1
			cardSum += (e.duration or mod.DefaultDuration or 3.5) + fadeOut
		end
	end)
	return nShots * perShot + cardSum, nShots, cards
end
local BIOS_PASS, BIOS_SHOTS, BIOS_CARDS = biosPassSeconds()
local BIOS_LOAD_ALLOWANCE = 25 -- client load + map build before the first shot (map ready was ~5 s in earlier Plays)
local BIOS_MARGIN = 20
local START_PRESSED_GRACE = 20
log("rb53b|bios pass %.1f s (%d shots, %d cards)|timeout %.1f s after the first player joins",
	BIOS_PASS, BIOS_SHOTS, BIOS_CARDS, BIOS_LOAD_ALLOWANCE + BIOS_PASS + BIOS_MARGIN)

local function markBiosDoneByTimeout(why)
	if ReplicatedStorage:GetAttribute("RacIntroBiosDone") == true then return end
	ReplicatedStorage:SetAttribute("RacIntroBiosDone", true)
	print("INTRO|BIOSDONE|by=timeout|" .. why)
end

local function runRoundGate(roundStartAt)
	-- wait until the intro presentation is over: bios reported done, or a timeout
	local myRound = round.id
	local firstPlayerAt = roundStartAt
	local startPressedAt = nil
	while not startedOrDone() and myRound == round.id do
		hookOn()
		if ReplicatedStorage:GetAttribute("RacIntroBiosDone") == true then
			if hook.on then break end
		else
			if ReplicatedStorage:GetAttribute("RacStartPressed") == true and startPressedAt == nil then
				startPressedAt = os.clock()
			end
			local sinceFirst = os.clock() - firstPlayerAt
			if sinceFirst >= BIOS_LOAD_ALLOWANCE + BIOS_PASS + BIOS_MARGIN then
				markBiosDoneByTimeout(string.format("%.1f s after %s, limit %.1f s", sinceFirst, myRound == 0 and "first player" or "round reset", BIOS_LOAD_ALLOWANCE + BIOS_PASS + BIOS_MARGIN))
			elseif startPressedAt and os.clock() - startPressedAt >= START_PRESSED_GRACE then
				markBiosDoneByTimeout(string.format("RacStartPressed %.0f s ago", os.clock() - startPressedAt))
			end
		end
		task.wait(0.1)
	end
	if myRound ~= round.id then return end -- rb57: a reset superseded this round's gate
	if startedOrDone() or not hook.on then return end
	if ReplicatedStorage:GetAttribute("RacStartPressed") == true then
		startFromMenu("already pressed by end of intro")
		return
	end
	print("INTRO|HOLD|waiting_start|lit intro held, Jay gated, RacGameStarted=false|round=" .. myRound)
	while ReplicatedStorage:GetAttribute("RacStartPressed") ~= true and not startedOrDone() and myRound == round.id do
		task.wait(0.05)
	end
	if myRound ~= round.id then return end
	if not startedOrDone() then startFromMenu("RacStartPressed") end
end

task.spawn(runRoundGate, os.clock())

---------------------------------------------------------------- rb57: Studio Hardcore round reset (worker 3's RacGameMode)
-- RacGameMode sets RacStartPressed/RacGameStarted/RacIntroBiosDone = false, then RacRoundReset = seq, fires
-- JayModules.RacGameMode.RoundReset(seq) and respawns players with LoadCharacter(). Re-arm the intro for a new round.
local function rearmRound(seq, source)
	seq = tonumber(seq) or ((round.lastSeq or 0) + 1)
	if round.lastSeq ~= nil and seq <= round.lastSeq then
		log("rb57|round reset seq %d from %s ignored (already handled seq %d)", seq, source, round.lastSeq)
		return
	end
	round.lastSeq = seq
	round.id += 1
	round.resetAt = os.clock()
	hook.boomDone = false
	hook.startAt = nil
	table.clear(hook.biosPlayers)
	if ReplicatedStorage:GetAttribute("RacGameStarted") ~= false then
		ReplicatedStorage:SetAttribute("RacGameStarted", false)
	end
	ReplicatedStorage:SetAttribute("RacIntroBiosDone", false)
	remotes:SetAttribute("IntroRound", round.id) -- clients replay the bios when this changes
	for _, p in ipairs(Players:GetPlayers()) do
		p:SetAttribute("RacIntroDone", false)
		p:SetAttribute("RacIntroSkip", nil)
		setState(p, "menu")
		p:SetAttribute("RacCatchOpen", false)
		shield(p, now() + 3600)
		if p.Character then park(p, "round reset") end
	end
	seqEvent:FireAllClients("rearm", round.id, seq)
	print(string.format("INTRO|ROUNDRESET|seq=%d|round=%d|source=%s|players=%d|lit intro re-armed, waiting for bios",
		seq, round.id, source, #Players:GetPlayers()))
	task.spawn(runRoundGate, round.resetAt)
end

ReplicatedStorage:GetAttributeChangedSignal("RacRoundReset"):Connect(function()
	local seq = ReplicatedStorage:GetAttribute("RacRoundReset")
	if seq ~= nil then rearmRound(seq, "attribute") end
end)
task.spawn(function()
	local jm = ReplicatedStorage:WaitForChild("JayModules", 120)
	local gm = jm and jm:WaitForChild("RacGameMode", 120)
	local be = gm and gm:WaitForChild("RoundReset", 120)
	if be and be:IsA("BindableEvent") then
		be.Event:Connect(function(seq) rearmRound(seq, "bindable") end)
		log("rb57|listening for RacGameMode.RoundReset")
	end
end)
remotes:SetAttribute("IntroRound", 0)

ReplicatedStorage:GetAttributeChangedSignal("RacStartPressed"):Connect(function()
	hookOn()
end)

local lastPress = {}
startEvent.OnServerEvent:Connect(function(player)
	if hookOn() then
		log("start-ignored|%s|rb53 start-menu hook: only the host's Play (RacStartPressed) starts the game", player.Name)
		return
	end
	local t = os.clock()
	if lastPress[player] and t - lastPress[player] < 1 then return end
	lastPress[player] = t
	if states[player] ~= "menu" then
		log("start-ignored|%s|state %s", player.Name, tostring(states[player]))
		return
	end
	if not ready then
		log("start-ignored|%s|map not ready yet", player.Name)
		seqEvent:FireClient(player, "rejected", "Still loading the RAC...")
		return
	end
	log("start-pressed|%s", player.Name)
	runIntro(player)
end)

log("online|waiting for the map")
