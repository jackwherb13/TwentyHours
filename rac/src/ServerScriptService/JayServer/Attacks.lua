-- ModuleScript: ServerScriptService/JayServer/Attacks
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Modules = ReplicatedStorage:WaitForChild("JayModules")
local Config = require(Modules:WaitForChild("Config"))
local Remotes = require(Modules:WaitForChild("Remotes"))
local AnimPlayer = require(Modules:WaitForChild("AnimPlayer"))

local PlayerState = require(script.Parent:WaitForChild("PlayerState"))
local HideUtil = require(script.Parent:WaitForChild("HideUtil"))

local Capture = require(script.Parent:WaitForChild("JayCapture"))
local JaySafeZones = require(Modules:WaitForChild("JaySafeZones")) -- rbJAYSAFE
local Attacks = {}

local function parts(player)
	local char = player.Character
	if not char then return end
	return char, char:FindFirstChildOfClass("Humanoid"), char:FindFirstChild("HumanoidRootPart")
end

local function jayRoot(jay)
	return jay:FindFirstChild("HumanoidRootPart")
end

-- WOR-60: Jay may only catch a player he is actually touching: HRP-to-HRP distance <= 3.0 studs AND a clear
-- ray from his chest (HRP + 1.5 Y) to the player's torso/HRP. Any CanCollide hit blocks; non-collidable or
-- fully transparent decoration is skipped, but door leaves / closed gates always block unless open.
Attacks.CatchRange = 3.0
local catchRejectLogAt = 0
local function catchRejectLog(dist, reason)
    local now = os.clock()
    if now - catchRejectLogAt >= 1 then
        catchRejectLogAt = now
        print(string.format("JAYCATCH|reject|dist=%.2f|reason=%s", dist, reason))
    end
end
local function catchPanelOpen(part)
    if part:GetAttribute("IsOpen") == true or part:GetAttribute("Open") == true then return true end
    local parent = part.Parent
    if parent and parent ~= workspace and (parent:GetAttribute("IsOpen") == true or parent:GetAttribute("Open") == true) then return true end
    for _, inst in ipairs({ part, parent }) do
        if inst and inst ~= workspace then
            for _, c in ipairs(inst:GetDescendants()) do
                if c:IsA("ProximityPrompt") and c.ActionText == "Close" then return true end
            end
        end
    end
    return false
end
local function catchIsBarrier(part)
    local n = part.Name:lower()
    if n:find("door", 1, true) or n:find("gate", 1, true) or n:find("slab", 1, true) or n:find("leaf", 1, true) then return true end
    for _, c in ipairs(part:GetChildren()) do
        if c:IsA("ProximityPrompt") and (c.Name == "DoorPrompt" or c.Name == "RacDoorPrompt") then return true end
    end
    local p = part.Parent
    if p and p:IsA("Model") then
        local pn = p.Name:lower()
        if pn:find("door", 1, true) or pn:find("gate", 1, true) then return true end
        for _, c in ipairs(p:GetChildren()) do
            if c:IsA("ProximityPrompt") and (c.Name == "DoorPrompt" or c.Name == "RacDoorPrompt") then return true end
        end
    end
    return false
end
-- returns clear:boolean, blockerFullName:string?
function Attacks.catchLineClear(jay, player, extraExclude)
    local char = player and player.Character
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    local root = jayRoot(jay)
    if not hrp or not root then return false, "noRoot" end
    local torso = char:FindFirstChild("UpperTorso") or char:FindFirstChild("Torso") or hrp
    local origin = root.Position + Vector3.new(0, 1.5, 0)
    local dir = torso.Position - origin
    if dir.Magnitude < 0.05 then return true end
    local exclude = { jay, char }
    for _, p in ipairs(game:GetService("Players"):GetPlayers()) do
        if p.Character and p.Character ~= char then table.insert(exclude, p.Character) end
    end
    for _, nm in ipairs({ "RacDroppedItems", "RacDropped" }) do
        local d = workspace:FindFirstChild(nm)
        if d then table.insert(exclude, d) end
    end
    if typeof(extraExclude) == "Instance" then table.insert(exclude, extraExclude)
    elseif type(extraExclude) == "table" then
        for _, inst in ipairs(extraExclude) do if typeof(inst) == "Instance" then table.insert(exclude, inst) end end
    end
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    params.IgnoreWater = true
    for _ = 1, 16 do
        params.FilterDescendantsInstances = exclude
        local hit = workspace:Raycast(origin, dir, params)
        if not hit then return true end
        local inst = hit.Instance
        if inst:IsA("BasePart") then
            if catchIsBarrier(inst) then
                if not catchPanelOpen(inst) then return false, inst:GetFullName() end
            elseif inst.CanCollide and inst.Transparency < 0.99 then
                return false, inst:GetFullName()
            end
        end
        table.insert(exclude, inst)
    end
    return false, "tooManyParts"
end
-- Full catch gate. logOk: print JAYCATCH|dist|los=ok when it passes. Rejects log at most once per second.
function Attacks.catchAllowed(jay, player, extraExclude, logOk)
    local char = player and player.Character
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    local root = jayRoot(jay)
    if not hrp or not root then return false end
    local dist = (hrp.Position - root.Position).Magnitude
    if dist > Attacks.CatchRange then
        catchRejectLog(dist, "range")
        return false, dist
    end
    local clear, blocker = Attacks.catchLineClear(jay, player, extraExclude)
    if not clear then
        catchRejectLog(dist, "los:" .. tostring(blocker))
        return false, dist
    end
    if logOk ~= false then print(string.format("JAYCATCH|dist=%.2f|los=ok", dist)) end
    return true, dist
end

-- Seen-hider locker grab: measure from Jay's HRP to the FRONT of the hide spot (the side players step out of,
-- part.CFrame * CFrame.new(0, 0, 4) in Hide.server, i.e. local +Z), and ray from Jay's chest to that front point.
local function hideFrontPoint(hideSpot)
    local part = hideSpot and hideSpot.Part
    if not part or not part:IsA("BasePart") then return nil end
    local half = part.Size.Z / 2
    local p = (part.CFrame * CFrame.new(0, 0, half)).Position
    return Vector3.new(p.X, p.Y, p.Z)
end
function Attacks.hideFrontAllowed(jay, player, hideSpot, logOk)
    local root = jayRoot(jay)
    local front = hideFrontPoint(hideSpot)
    if not root or not front then return false end
    local d = front - root.Position
    local dist = Vector3.new(d.X, 0, d.Z).Magnitude
    local function reject(reason)
        local now = os.clock()
        if now - catchRejectLogAt >= 1 then
            catchRejectLogAt = now
            print(string.format("JAYCATCH|reject|dist=%.2f|reason=%s|target=hidefront", dist, reason))
        end
    end
    if dist > Attacks.CatchRange then reject("range"); return false, dist end
    local char = player and player.Character
    local exclude = { jay }
    if char then table.insert(exclude, char) end
    for _, p in ipairs(game:GetService("Players"):GetPlayers()) do
        if p.Character and p.Character ~= char then table.insert(exclude, p.Character) end
    end
    if hideSpot.Instance then table.insert(exclude, hideSpot.Instance) end
    if hideSpot.Part then table.insert(exclude, hideSpot.Part) end
    for _, nm in ipairs({ "RacDroppedItems", "RacDropped" }) do
        local dd = workspace:FindFirstChild(nm)
        if dd then table.insert(exclude, dd) end
    end
    local origin = root.Position + Vector3.new(0, 1.5, 0)
    local target = Vector3.new(front.X, origin.Y, front.Z)
    local dir = target - origin
    local params = RaycastParams.new()
    params.FilterType = Enum.RaycastFilterType.Exclude
    params.IgnoreWater = true
    local clear, blocker = true, nil
    if dir.Magnitude >= 0.05 then
        for _ = 1, 16 do
            params.FilterDescendantsInstances = exclude
            local hit = workspace:Raycast(origin, dir, params)
            if not hit then break end
            local inst = hit.Instance
            if inst:IsA("BasePart") then
                if catchIsBarrier(inst) then
                    if not catchPanelOpen(inst) then clear, blocker = false, inst:GetFullName(); break end
                elseif inst.CanCollide and inst.Transparency < 0.99 then
                    clear, blocker = false, inst:GetFullName(); break
                end
            end
            table.insert(exclude, inst)
            if _ == 16 then clear, blocker = false, "tooManyParts" end
        end
    end
    if not clear then reject("los:" .. tostring(blocker)); return false, dist end
    if logOk ~= false then print(string.format("JAYCATCH|dist=%.2f|los=ok|target=hidefront", dist)) end
    return true, dist
end
-- FNAF mode: Jay just does the jumpscare, then it's game over (no slam / carry / hang)
local function jumpscareOnly(jay, player, hideSpot)
    local hideExclude = hideSpot and (hideSpot.Instance or hideSpot.Part) -- WOR-40 LOS
    if JaySafeZones.blocksHarm(player, jayRoot(jay), "jumpscareOnly", hideExclude) then return end -- rbJAYSAFE -- WOR-40 LOS
    if hideSpot then
        if not Attacks.hideFrontAllowed(jay, player, hideSpot, false) then return end -- seen hider: 3 studs to hide front
    elseif not Attacks.catchAllowed(jay, player, hideExclude, false) then return end -- WOR-60: 3 studs + chest LOS
    local t0 = os.clock()
    local original = player.Character
    local captured = Capture.Play(jay, player, hideSpot, false)
    if player.Character ~= original or not original or player:GetAttribute("RacEndingSafe") or player:GetAttribute("DanControlsLocked")
        or original:GetAttribute("MonsterCaptured") or original:GetAttribute("StephanieCaptured") then return end
    if not captured then
        -- A failed grab animation must not leave a player standing in Jay's hands.
        local char = player.Character
        local hrp = char and char:FindFirstChild("HumanoidRootPart")
        local root = jay:FindFirstChild("HumanoidRootPart")
        local hum = char and char:FindFirstChildOfClass("Humanoid")
        if not (hrp and root and hum and hum.Health > 0) then return end
        local flat = Vector3.new(hrp.Position.X - root.Position.X, 0, hrp.Position.Z - root.Position.Z).Magnitude
        if hideSpot then
            if not Attacks.hideFrontAllowed(jay, player, hideSpot, false) then return end
        else
            if flat > Attacks.CatchRange then return end -- WOR-60: was (Config.ContactRange or 7) + 2.5
            if not Attacks.catchLineClear(jay, player, hideExclude) then return end -- WOR-60
        end
        if JaySafeZones.blocksHarm(player, root, "failedGrab", hideExclude) then return end -- rbJAYSAFE -- WOR-40 LOS
        print("[JayAI] grab missed, finishing kill on " .. player.Name)
    end
    local left = (Config.JumpScareSeconds or 1.4) - (os.clock() - t0)
    if left > 0 then task.wait(left) end
    if player.Character ~= original or player:GetAttribute("RacEndingSafe") then return end
    if JaySafeZones.blocksHarm(player, jayRoot(jay), "jumpscareKill", hideExclude) then return end -- rbJAYSAFE -- WOR-40 LOS
    PlayerState.killNow(player, jayRoot(jay), hideExclude) -- WOR-40 LOS
    print("[JayAI] killed " .. player.Name)
end

function Attacks.grabSlam(jay, player)
    if JaySafeZones.blocksHarm(player, jayRoot(jay), "grabSlam") then return end -- rbJAYSAFE
    if not Config.JayJumpscareOnly and not Attacks.catchAllowed(jay, player, nil, false) then return end -- WOR-60
    if Config.JayJumpscareOnly then return jumpscareOnly(jay, player) end
    Remotes.AttackFX:FireAllClients("Grab", jay, player)
    if not Capture.Play(jay,player,nil,false) then return end
    Remotes.AttackFX:FireAllClients("Slam", jay, player)
    if JaySafeZones.blocksHarm(player, jayRoot(jay), "grabSlamKill") then return end -- WOR-40 LOS
    Remotes.JumpScare:FireClient(player,"GrinKill")
    PlayerState.killNow(player, jayRoot(jay)) -- WOR-40 LOS
end

function Attacks.officeHang(jay, player, alreadyLifted)
    if not alreadyLifted and JaySafeZones.blocksHarm(player, jayRoot(jay), "officeHang") then return end -- rbJAYSAFE
    if not alreadyLifted and not Config.JayJumpscareOnly and not Attacks.catchAllowed(jay, player, nil, false) then return end -- WOR-60
    if Config.JayJumpscareOnly then if not alreadyLifted then jumpscareOnly(jay, player) end return end
    local char, hum, hrp=parts(player)
    local root=jayRoot(jay)
    local jayHum=jay:FindFirstChildOfClass("Humanoid")
    if not (char and hum and hrp and root and jayHum) or hum.Health<=0 then return end
    local anchor=HideUtil.findOfficeAnchor()
    if not anchor or not anchor:IsA("BasePart") then Attacks.grabSlam(jay,player); return end
    if not alreadyLifted and not Capture.Play(jay,player,nil,true) then return end
    local saved={anchored=hrp.Anchored,platform=hum.PlatformStand,auto=hum.AutoRotate,speed=hum.WalkSpeed,parts={}}
    char:SetAttribute("JayCaptured",true)
    PlayerState.setCaptured(player,true)
    hrp.Anchored=true; hum.PlatformStand=true; hum.AutoRotate=false; hum.WalkSpeed=0
    for _,p in ipairs(char:GetDescendants()) do if p:IsA("BasePart") then saved.parts[p]=p.CanCollide; p.CanCollide=false end end
    local hung=false
    local carryConnection
    local ok,err=xpcall(function()
        AnimPlayer.play(jay,"Jay_Office_Carry")
        Remotes.VictimAnim:FireClient(player,"Victim_Carried")
        local Rig=require(Modules.JayRig)
        local start=workspace:GetServerTimeNow()
        carryConnection=RunService.Heartbeat:Connect(function()
            if hrp.Parent and root.Parent and player.Character==char then
                local hand=Rig.HandCFrame(jay,"Carry",workspace:GetServerTimeNow()-start)
                hrp.CFrame=CFrame.new(hand.Position-Vector3.new(0,.55,0))*root.CFrame.Rotation*CFrame.Angles(0,math.pi,.1)
            end
        end)
        jayHum.WalkSpeed=Config.WalkSpeed
        local deadline=os.clock()+14
        while os.clock()<deadline and root.Parent and player.Character==char and hum.Health>0 and jayHum.Health>0 do
            if (root.Position-anchor.Position).Magnitude<6 then break end
            local path=game:GetService("PathfindingService"):CreatePath({AgentRadius=2.2,AgentHeight=9,AgentCanJump=false})
            local found=pcall(function() path:ComputeAsync(root.Position,anchor.Position) end)
            local points=found and path.Status==Enum.PathStatus.Success and path:GetWaypoints() or {}
            jayHum:MoveTo(points[2] and points[2].Position or anchor.Position)
            task.wait(.4)
        end
        carryConnection:Disconnect(); carryConnection=nil
        if player.Character~=char or hum.Health<=0 or jayHum.Health<=0 or not anchor.Parent then return end
        if (root.Position-anchor.Position).Magnitude>8 then return end
        AnimPlayer.play(jay,"Jay_Office_WallHang")
        Remotes.AttackFX:FireAllClients("Hang",jay,player)
        Remotes.VictimAnim:FireClient(player,"Victim_WallHung")
        hrp.CFrame=anchor.CFrame*CFrame.new(Config.OfficeHangOffset)*CFrame.Angles(0,0,math.rad(180))
        PlayerState.startBleed(player)
        hung=true
        local prompt=Instance.new("ProximityPrompt")
        prompt.Name="JayRescue"; prompt.ObjectText="Hanging teammate"; prompt.ActionText="Take down"
        prompt.HoldDuration=Config.RescueHoldSeconds; prompt.MaxActivationDistance=10; prompt.RequiresLineOfSight=false; prompt.Parent=hrp
        prompt.Triggered:Connect(function(rescuer)
            local rr=rescuer.Character and rescuer.Character:FindFirstChild("HumanoidRootPart")
            if rescuer==player or not rr or (rr.Position-hrp.Position).Magnitude>12 then return end
            prompt:Destroy(); PlayerState.rescue(player); Remotes.AttackFX:FireAllClients("Rescued",jay,player)
        end)
    end,debug.traceback)
    if carryConnection then carryConnection:Disconnect() end
    for part,collide in pairs(saved.parts) do if part.Parent then part.CanCollide=collide end end
    if char.Parent then char:SetAttribute("JayCaptured",nil) end
    if not hung then
        PlayerState.setCaptured(player,false)
        if hrp.Parent then hrp.Anchored=saved.anchored; hrp.AssemblyLinearVelocity=Vector3.zero end
        if hum.Parent then hum.PlatformStand=saved.platform; hum.AutoRotate=saved.auto; hum.WalkSpeed=saved.speed end
    end
    if jayHum.Parent then jayHum.WalkSpeed=Config.WalkSpeed end
    AnimPlayer.stop(jay,"Jay_Office_Carry")
    if not ok then warn("[Jay] Carry cleanup:",err) end
end

function Attacks.feetDragThenOffice(jay, player, hideSpot)
    local hideExclude = hideSpot and (hideSpot.Instance or hideSpot.Part) -- WOR-40 LOS
    if JaySafeZones.blocksHarm(player, jayRoot(jay), "feetDrag", hideExclude) then return end -- rbJAYSAFE -- WOR-40 LOS
    if not Attacks.hideFrontAllowed(jay, player, hideSpot) then return end -- seen hider: 3 studs to hide front + chest ray
    if Config.JayJumpscareOnly then return jumpscareOnly(jay, player, hideSpot) end
    Remotes.AttackFX:FireAllClients("FeetDrag",jay,player)
    Remotes.JumpScare:FireClient(player,"Dragged")
    if Capture.Play(jay,player,hideSpot,true) then
        Attacks.officeHang(jay,player,true)
    end
end

return Attacks
