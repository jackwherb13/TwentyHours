-- helmet PaulsHelmet
-- RacPaulsHelmet (server): "Paul's Helmet" chest item.
--   * Use (click / F) while the helmet is the selected hotbar item -> the helmet leaves the hotbar and is welded
--     onto the player's head (RacWearables), visible to everyone.
--   * While worn, the NEXT scare's screen shake is halved (RacScreenShake/RacScreenShakeClient, attribute
--     RacHelmetArmed) and scare stuns/slows are halved (observed here); then the helmet is "knocked off" and
--     dropped through RacItemDrop (BindableFunction ServerStorage.RacItemDropApi, "Spawn").
--   * Never touches catches, deaths, screams, death quotes or game over. Removed on death (RacWearables).
-- Logs: RACBOOST|HELMET|equip|..., RACBOOST|HELMET|absorb|..., RACBOOST|HELMET|drop|...

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")
local RunService = game:GetService("RunService")

if not RunService:IsServer() then
	return
end

local ITEM = "PaulsHelmet"
local ARMED_ATTR = "RacHelmetArmed"
local ABSORB_ATTR = "RacHelmetAbsorb"
local WORN_ATTR = "RacWorn_" .. ITEM
local ABSORB_WINDOW = 6 -- seconds after a scare starts during which its stun/slow is halved

local JayModules = ReplicatedStorage:WaitForChild("JayModules")
local RacWearables = require(JayModules:WaitForChild("RacWearables"))

local folder = ReplicatedStorage:FindFirstChild("RacHelmetRemotes")
if not folder then
	folder = Instance.new("Folder")
	folder.Name = "RacHelmetRemotes"
	folder.Parent = ReplicatedStorage
end
local function ensureRemote(name)
	local r = folder:FindFirstChild(name)
	if not r then
		r = Instance.new("RemoteEvent")
		r.Name = name
		r.Parent = folder
	end
	return r
end
local UseHelmet = ensureRemote("UseHelmet")
local ScareSeen = ensureRemote("ScareSeen")

local function log(kind, player, detail)
	print(string.format("RACBOOST|HELMET|%s|%s|%s", kind, player and player.Name or "?", detail or ""))
end

local state = {} -- [player] = { armed, scareAt, scareSrc, pendingDrop, watchConns, slowSaved }

local function st(player)
	local s = state[player]
	if not s then
		s = { armed = false, conns = {} }
		state[player] = s
	end
	return s
end

local function isWorn(player)
	return player:GetAttribute(WORN_ATTR) == true and RacWearables.IsWorn(player, ITEM)
end

local function setArmed(player, on)
	local s = st(player)
	s.armed = on
	player:SetAttribute(ARMED_ATTR, on or nil)
	player:SetAttribute("RacHelmetArmedSince", on and workspace:GetServerTimeNow() or nil) -- helmet PaulsHelmet
	if not on then
		s.scareAt = nil
	end
end

local function getSelected(player)
	local inv = _G.JayInventory
	if inv and inv.GetSlots then
		local slots, sel = inv.GetSlots(player)
		if slots and sel then
			return slots[sel], sel
		end
	end
	local f = player:FindFirstChild("JayInventory")
	if f then
		local sel = f:GetAttribute("SelectedSlot")
		local item = typeof(sel) == "number" and f:GetAttribute("Slot" .. sel)
		if typeof(item) == "string" then
			return item, sel
		end
	end
	return nil, nil
end

---------------------------------------------------------------- drop via RacItemDrop
local function spawnDrop(player)
	local api = ServerStorage:FindFirstChild("RacItemDropApi")
	if not api then
		api = ServerStorage:WaitForChild("RacItemDropApi", 10)
	end
	if not api or not api:IsA("BindableFunction") then
		return nil, "RacItemDropApi missing"
	end
	local ok, model, why = pcall(function()
		return api:Invoke("Spawn", ITEM, player)
	end)
	if not ok then
		return nil, tostring(model)
	end
	return model, why
end

local function doDrop(player, why)
	local s = st(player)
	s.pendingDrop = false
	if not isWorn(player) then
		return
	end
	RacWearables.Remove(player, ITEM, "knocked_off")
	player:SetAttribute(ABSORB_ATTR, nil)
	local model, err = spawnDrop(player)
	local pos = model and model:GetPivot().Position
	log("drop", player, string.format("why=%s|%s", why or "?", model and string.format("pos=%.1f,%.1f,%.1f", pos.X, pos.Y, pos.Z) or ("FAILED:" .. tostring(err))))
end

---------------------------------------------------------------- absorb
local function beginScare(player, src)
	local s = st(player)
	if not s.armed or not isWorn(player) then
		return false
	end
	setArmed(player, false)
	s.scareAt = os.clock()
	s.scareSrc = src
	s.pendingDrop = true
	s.stunHandled = false
	player:SetAttribute(ABSORB_ATTR, workspace:GetServerTimeNow())
	log("absorb", player, "scare=" .. tostring(src) .. "|shake=halved")
	return true
end

local function finishAbsorb(player, delaySec, why)
	local s = st(player)
	if not s.pendingDrop then
		return
	end
	s.pendingDrop = false
	local char = player.Character
	task.delay(delaySec or 0, function()
		if player.Parent and player.Character == char then
			doDrop(player, why)
		end
	end)
end

local function captured(player, char)
	return char:GetAttribute("JayCaptured") == true
		or char:GetAttribute("MonsterCaptured") == true
		or char:GetAttribute("DanCaptured") == true
		or player:GetAttribute("DanControlsLocked") == true
end

-- While the helmet is worn, remember when a stun/slow starts (it can start just before the shake signal arrives).
local function stunAllowed(player, char, hum)
	return hum.Health > 0 and not captured(player, char) and (isWorn(player) or st(player).pendingDrop == true)
end

local function watchCharacter(player, char)
	local s = st(player)
	for _, c in ipairs(s.conns) do
		c:Disconnect()
	end
	s.conns = {}
	s.stun = nil
	local hum = char:WaitForChild("Humanoid", 10)
	local hrp = char:WaitForChild("HumanoidRootPart", 10)
	if not hum or not hrp then
		return
	end
	local lastSpeed = hum.WalkSpeed

	local function tryHalve(stun)
		-- halve only the stun that belongs to the absorbed scare
		if stun.halved or not s.pendingDrop or not s.scareAt then
			return
		end
		if stun.t0 < s.scareAt - 1.5 or stun.t0 > s.scareAt + ABSORB_WINDOW then
			return
		end
		if stun.kind == "freeze" and s.scareSrc ~= "RatMan" then
			return -- unknown freeze length (or a lethal lock): leave timing alone
		end
		stun.halved = true
		s.stunHandled = true
		local full = stun.full
		local releaseAt = stun.t0 + full / 2
		task.delay(math.max(0, releaseAt - os.clock()), function()
			if not hum.Parent or hum.Health <= 0 or captured(player, char) then
				return
			end
			if stun.kind == "knockdown" and hum.PlatformStand then
				hum.PlatformStand = false
				pcall(function() hum:ChangeState(Enum.HumanoidStateType.GettingUp) end)
			elseif stun.kind == "freeze" and hum.WalkSpeed <= 0.05 and not hrp.Anchored then
				hum.WalkSpeed = stun.prev
				if hum.JumpPower == 0 then hum.JumpPower = 50 end
				if hum.JumpHeight == 0 then hum.JumpHeight = 7.2 end
			elseif stun.kind == "slow" and math.abs(hum.WalkSpeed - stun.slow) <= 1.0 then
				hum.WalkSpeed = stun.prev
			end
			log("absorb", player, string.format("stun=%s|halved to %.2fs of %.2fs", stun.kind, full / 2, full))
		end)
	end

	local function stunStarted(kind, full, extra)
		local stun = { kind = kind, full = full, t0 = os.clock(), prev = extra and extra.prev, slow = extra and extra.slow }
		s.stun = stun
		tryHalve(stun)
		-- helmet is knocked off when this stun ends (or after its full length at most)
		task.spawn(function()
			local deadline = stun.t0 + full + 0.5
			while os.clock() < deadline do
				if not hum.Parent then break end
				if kind == "knockdown" and not hum.PlatformStand then break end
				if kind == "freeze" and hum.WalkSpeed > 0.05 then break end
				if kind == "slow" and math.abs(hum.WalkSpeed - stun.slow) > 1.0 then break end
				task.wait(0.05)
			end
			if s.stun == stun then s.stun = nil end
			if stun.halved and s.pendingDrop then
				finishAbsorb(player, 0.1, "after_" .. kind)
			end
		end)
	end

	local function recentStun()
		local stun = s.stun
		if stun and os.clock() - stun.t0 <= 1.5 then
			return stun
		end
		return nil
	end
	s.recentStun = recentStun
	s.tryHalve = tryHalve

	table.insert(s.conns, hum:GetPropertyChangedSignal("PlatformStand"):Connect(function()
		if hum.PlatformStand and stunAllowed(player, char, hum) then
			stunStarted("knockdown", 1.2)
		end
	end))

	table.insert(s.conns, hum:GetPropertyChangedSignal("WalkSpeed"):Connect(function()
		local ws = hum.WalkSpeed
		local prev = lastSpeed
		if ws >= 10 then
			lastSpeed = ws
		end
		if not stunAllowed(player, char, hum) then
			return
		end
		if ws <= 0.05 and prev > 0.5 and not hrp.Anchored then
			stunStarted("freeze", 1.0, { prev = prev })
		elseif ws > 0.5 and ws < prev - 1.5 and prev >= 10 then
			stunStarted("slow", 4.0, { prev = prev, slow = ws })
		end
	end))
end

---------------------------------------------------------------- scare signals
ScareSeen.OnServerEvent:Connect(function(player, src)
	if typeof(src) ~= "string" then
		src = "?"
	end
	local s = st(player)
	if s.armed and isWorn(player) then
		beginScare(player, src)
		-- if no stun shows up shortly, the helmet is knocked off right after the shake
		local scareAt = s.scareAt
		local stun = s.recentStun and s.recentStun()
		if stun and s.tryHalve then
			s.tryHalve(stun) -- stun began just before the shake signal
		end
		task.delay(1.5, function()
			if s.pendingDrop and s.scareAt == scareAt and not s.stunHandled then
				finishAbsorb(player, 0, "no_stun")
			end
		end)
		-- safety: never keep the knocked-off helmet on the head
		task.delay(ABSORB_WINDOW + 3, function()
			if s.scareAt == scareAt and isWorn(player) and player:GetAttribute(ABSORB_ATTR) ~= nil then
				s.pendingDrop = true
				finishAbsorb(player, 0, "absorb_timeout")
			end
		end)
	end
end)

---------------------------------------------------------------- equip
local lastUse = {}
UseHelmet.OnServerEvent:Connect(function(player)
	local now = os.clock()
	if lastUse[player] and now - lastUse[player] < 0.4 then
		return
	end
	lastUse[player] = now
	local char = player.Character
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not hum or hum.Health <= 0 then
		return
	end
	local sel = getSelected(player)
	if sel ~= ITEM then
		return
	end
	if isWorn(player) then
		log("equip", player, "ignored=already_wearing")
		return
	end
	local inv = _G.JayInventory
	if not (inv and inv.RemoveSelectedIf) then
		return
	end
	if not inv.RemoveSelectedIf(player, ITEM) then
		return
	end
	local model, err = RacWearables.Wear(player, ITEM, { slot = "Head", offset = CFrame.new(0, 0.1, 0) })
	if not model then
		-- give it back rather than lose it
		if inv.GiveItem then inv.GiveItem(player, ITEM) end
		log("equip", player, "FAILED:" .. tostring(err))
		return
	end
	setArmed(player, true)
	player:SetAttribute(ABSORB_ATTR, nil)
	log("equip", player, "worn=head|absorb=armed")
end)

local function hookPlayer(player)
	local function onChar(char)
		setArmed(player, false)
		player:SetAttribute(ABSORB_ATTR, nil)
		local s = st(player)
		s.pendingDrop = false
		task.spawn(watchCharacter, player, char)
	end
	player.CharacterAdded:Connect(onChar)
	if player.Character then
		task.spawn(onChar, player.Character)
	end
	player:GetAttributeChangedSignal(WORN_ATTR):Connect(function()
		if player:GetAttribute(WORN_ATTR) ~= true then
			-- removed (death, knock-off)
			if st(player).armed then
				setArmed(player, false)
			end
			if not st(player).pendingDrop then
				player:SetAttribute(ABSORB_ATTR, nil)
			end
		end
	end)
end
Players.PlayerAdded:Connect(hookPlayer)
for _, p in ipairs(Players:GetPlayers()) do
	hookPlayer(p)
end
Players.PlayerRemoving:Connect(function(p)
	state[p] = nil
	lastUse[p] = nil
end)

print("RACBOOST|HELMET|init|RacPaulsHelmet server ready")
