local RunService=game:GetService("RunService")
local PathUtil=require(script.Parent:WaitForChild("PathUtil"))
local Carry={}
local function ease(a) a=math.clamp(a,0,1);return a*a*(3-2*a) end
function Carry.Run(dan,player,character,bike,controls,config)
    local hum=character:FindFirstChildOfClass("Humanoid")
    local root=character:FindFirstChild("HumanoidRootPart")
    local dh=dan:FindFirstChildOfClass("Humanoid")
    local dr=dan:FindFirstChild("HumanoidRootPart")
    local seat=(bike:IsA("Seat") or bike:IsA("VehicleSeat")) and bike or bike:FindFirstChildWhichIsA("Seat",true) or bike:FindFirstChildWhichIsA("VehicleSeat",true)
    if not hum or not root or not dh or not dr or not seat then return false,"Missing rig or bike seat" end
    local function ending()
        return player:GetAttribute("RacEndingSafe") or workspace:GetAttribute("RacEndingActive")
    end
    if ending() or player:GetAttribute("RacEliminated") or character:GetAttribute("JayCaptured") or character:GetAttribute("StephanieCaptured") then return false,"Unavailable player" end
    if hum.Health<=0 or root.Anchored or hum.Sit or character:GetAttribute("MonsterCaptured") or player:GetAttribute("DanControlsLocked") then return false,"Unavailable player" end
    if seat.Occupant or bike:GetAttribute("DanReservedBy") then return false,"Bike occupied" end
    if (player:GetAttribute("DanCatchImmuneUntil") or 0)>workspace:GetServerTimeNow() then return false,"Cooldown" end
    local saved={speed=hum.WalkSpeed,jump=hum.JumpPower,height=hum.JumpHeight,auto=hum.AutoRotate,platform=hum.PlatformStand,anchor=root.Anchored,danSpeed=dh.WalkSpeed,ghostRestore=nil,danOwnerAuto=nil}
    local seated=false
    local completed=false
    -- danbike1: post-catch carry route along the hallway node chain in Config.DanCarryRouteNodes / DanCarryRouteEdges.
    -- Only called from Carry.Run. Straight Humanoid:MoveTo legs, no pathfinding, no changes to patrol/chase/PathUtil.
    local function flatDist(a, b)
        return Vector3.new(a.X-b.X,0,a.Z-b.Z).Magnitude
    end
    local function fmtPos(p)
        return string.format("(%.1f, %.1f, %.1f)",p.X,p.Y,p.Z)
    end
    -- danbike1: sample a straight leg; reject it if it crosses a stair no-go zone (read-only PathUtil.InsideStairZone).
    local function crossesStairs(a, b): boolean
        local check=PathUtil.InsideStairZone
        if type(check)~="function" then return false end
        local n=math.max(1,math.ceil(flatDist(a,b)/0.5))
        for i=0,n do
            if check(a:Lerp(b,i/n)) then return true end
        end
        return false
    end
    -- Straight-line clearance for Dan + carried body: rays at 3 heights, centre and +/- sideways offsets.
    local function lineClear(a, b, radius, ignore)
        local flat=Vector3.new(b.X-a.X,0,b.Z-a.Z)
        local side=flat.Magnitude>0.05 and Vector3.new(-flat.Z,0,flat.X).Unit or Vector3.xAxis
        local rp=RaycastParams.new()
        rp.FilterType=Enum.RaycastFilterType.Exclude
        rp.FilterDescendantsInstances=ignore
        rp.RespectCanCollide=true
        for _,off in { 0, radius*0.75, -radius*0.75 } do
            for _,h in { -1.0, 0.5, 2.5 } do
                local shift=side*off+Vector3.new(0,h,0)
                local from=a+shift
                local dir=(b+shift)-from
                if dir.Magnitude>0.05 and workspace:Raycast(from,dir,rp) then
                    return false
                end
            end
        end
        return true
    end
    local function walkCarryRoute(dan,dh,dr,bikeGoal,ignore,deadline,config,check)
        local nodes=config.DanCarryRouteNodes
        local n=#nodes
        local radius=config.DanCarryRouteRadius or 2
        local arrive=config.DanCarryRouteArrive or 2
        local reissue=config.DanCarryRouteReissueSeconds or 3
        local stuckSeconds=config.DanCarryRouteStuckSeconds or 2.5
        local legSeconds=config.DanCarryRouteLegSeconds or 6
        local who=tostring(dan:GetAttribute("DanCarryTarget") or "")
        -- adjacency from edges (undirected)
        local adj={}
        for i=1,n do adj[i]={} end
        local index={}
        for i,nd in nodes do index[nd.id]=i end
        for _,e in config.DanCarryRouteEdges or {} do
            local a,b=index[e[1]],index[e[2]]
            if a and b then table.insert(adj[a],b);table.insert(adj[b],a) end
        end
        local function nodePos(i)
            return nodes[i].pos
        end
        -- end node: chain node closest to the runtime bike approach point
        local endIdx,endD=1,math.huge
        for i=1,n do
            local d=flatDist(nodePos(i),bikeGoal)
            if d<endD then endIdx,endD=i,d end
        end
        -- start node: nearest node reachable in a straight clear line from Dan
        local order={}
        for i=1,n do table.insert(order,i) end
        table.sort(order,function(a,b) return flatDist(dr.Position,nodePos(a))<flatDist(dr.Position,nodePos(b)) end)
        local startIdx=nil
        for _,i in order do
            if lineClear(dr.Position,nodePos(i),radius,ignore) and not crossesStairs(dr.Position,nodePos(i)) then startIdx=i;break end
        end
        if not startIdx then
            print("RACDANCARRY|fallback|no node reachable in a straight line from "..fmtPos(dr.Position))
            return false
        end
        -- BFS chain from start to end
        local prev={[startIdx]=false}
        local queue={startIdx}
        local head=1
        while head<=#queue and prev[endIdx]==nil do
            local cur=queue[head];head+=1
            for _,nb in adj[cur] do
                if prev[nb]==nil then prev[nb]=cur;table.insert(queue,nb) end
            end
        end
        if prev[endIdx]==nil then
            print("RACDANCARRY|fallback|no chain from "..nodes[startIdx].id.." to "..nodes[endIdx].id)
            return false
        end
        local chain={}
        local c=endIdx
        while c do table.insert(chain,1,c); c=prev[c] or nil end
        local legs={}
        for _,i in chain do table.insert(legs,{id=nodes[i].id,pos=nodePos(i)}) end
        table.insert(legs,{id="BIKE",pos=bikeGoal})
        print(string.format("RACDANCARRY|route|start=%s|end=%s|legs=%d|from %s|bike goal %s|target %s",nodes[startIdx].id,nodes[endIdx].id,#legs,fmtPos(dr.Position),fmtPos(bikeGoal),who))
        local k=1
        while k<=#legs do
            local leg=legs[k]
            local target=leg.pos
            print(string.format("RACDANCARRY|node=%s|pos=%s|dan=%s",leg.id,fmtPos(target),fmtPos(dr.Position)))
            local legStart=os.clock()
            local lastMove=-math.huge
            local best=flatDist(dr.Position,target)
            local bestAt=os.clock()
            local done=false
            while true do
                check()
                if os.clock()>deadline then
                    print("RACDANCARRY|fallback|carry deadline reached at node="..leg.id)
                    return false
                end
                local d=flatDist(dr.Position,target)
                if d<=arrive then done=true;break end
                local now=os.clock()
                if d<best-0.25 then best=d;bestAt=now end
                if PathUtil.InsideStairZone and PathUtil.InsideStairZone(dr.Position) then
                print(string.format("RACDANCARRY|stuck_skip|node=%s|reason=stair_zone|dan=%s",leg.id,fmtPos(dr.Position)))
                break
            end
            if now-bestAt>=stuckSeconds or now-legStart>=legSeconds then
                    print(string.format("RACDANCARRY|stuck_skip|node=%s|pos=%s|dan=%s|dist=%.1f|leg %.1f s|no progress %.1f s",leg.id,fmtPos(target),fmtPos(dr.Position),d,now-legStart,now-bestAt))
                    break
                end
                if now-lastMove>=reissue then
                    dh:MoveTo(Vector3.new(target.X,dr.Position.Y,target.Z))
                    lastMove=now
                end
                RunService.Heartbeat:Wait()
            end
            if done then
                print(string.format("RACDANCARRY|arrived|node=%s|pos=%s|dan=%s",leg.id,fmtPos(target),fmtPos(dr.Position)))
            end
            k+=1
        end
        if flatDist(dr.Position,bikeGoal)<=arrive+1 then
            return true
        end
        -- skipped the bike leg while stuck: accept only if close enough to hand the player over
        return flatDist(dr.Position,bikeGoal)<=arrive+3
    end
    local remotes=game:GetService("ReplicatedStorage"):WaitForChild(config.SharedFolderName):WaitForChild("Remotes")
    local soundEvent=remotes:WaitForChild(config.Remotes.BikeSting)
    local blackoutEvent=remotes:WaitForChild(config.Remotes.StartBlackout)
    -- danbike1: victim-only death quote (RACDANCATCH). Created here if missing so RemotesBootstrap stays untouched.
    local quoteEvent=remotes:FindFirstChild("DanDeathQuote")
    if not quoteEvent then
        quoteEvent=Instance.new("RemoteEvent");quoteEvent.Name="DanDeathQuote";quoteEvent.Parent=remotes
    end
    local function valid()
        return not ending() and dan:IsDescendantOf(workspace) and dh.Health>0 and player.Parent and player.Character==character and character.Parent and hum.Health>0 and seat:IsDescendantOf(workspace)
    end
    local function alive() assert(valid(),"Carry cancelled") end
    local function phase(name,a)
        dan:SetAttribute("DanCarryPhase",name);dan:SetAttribute("DanCarryAlpha",a or 1)
    end
    local function overhead()
        local left=dan:FindFirstChild("LeftHand");local right=dan:FindFirstChild("RightHand")
        local center=left and right and (left.Position+right.Position)/2 or (dr.CFrame*CFrame.new(0,3.55,-.15)).Position
        -- Lie across his palms, with the torso resting directly above the hands.
        return CFrame.new(center+Vector3.new(0,root.Size.X*.5+.08,0))*dr.CFrame.Rotation*CFrame.Angles(0,0,math.pi/2)
    end
    local follow
    local ok,err=xpcall(function()
        alive()
        bike:SetAttribute("DanReservedBy",player.UserId)
        character:SetAttribute("MonsterCaptured",true);character:SetAttribute("DanCaptured",true)
        player:SetAttribute("DanControlsLocked",true)
        dan:SetAttribute("DanCarryTarget",player.UserId)
        controls:FireClient(player,false)
        dh:MoveTo(dr.Position);dh.WalkSpeed=0
        root:SetNetworkOwner(nil)
        -- Dan is simulated by the server while carrying, so the carried player's
        -- client can never push/jitter him.
        pcall(function() saved.danOwnerAuto=dr:GetNetworkOwnershipAuto();dr:SetNetworkOwner(nil) end)
        -- Carried body: no collisions (CanCollide=false + non-colliding group), no mass.
        saved.ghostRestore=PathUtil.GhostCarried(character)
        root.Anchored=true;hum.PlatformStand=true;hum.AutoRotate=false;hum.WalkSpeed=0;hum.JumpPower=0;hum.JumpHeight=0
        local from=root.CFrame
        local start=os.clock();local lift=config.LiftSeconds or 1.2
        phase("Lift",0)
        while os.clock()-start<lift do
            alive();local a=ease((os.clock()-start)/lift)
            dan:SetAttribute("DanCarryAlpha",a);root.CFrame=from:Lerp(overhead(),a)
            RunService.Heartbeat:Wait()
        end
        phase("Carry")
        follow=RunService.Heartbeat:Connect(function() if valid() then root.CFrame=overhead() end end)
        dh.WalkSpeed=config.DanWalkSpeed or 14
        -- rbDAN (Gabe, Dec 23 2026): no walk/route to the EchoBike any more. After the lift,
        -- Dan (with the caught player overhead) is teleported straight to the same clear
        -- floor-2 spot beside the bike seat that the old timeout fallback used.
        local ignore=PathUtil.CharacterIgnoreList({dan,character})
        local tiers=config.CarryAgentTiers
        local clearance=math.max(3,(tiers and tiers[1] and tiers[1].AgentRadius) or 3.25)
        local goals=PathUtil.BikeApproachPoints(bike,seat,ignore,clearance)
        alive()
        assert(not seat.Occupant or seat.Occupant==hum,"Bike became occupied")
        local reached=false
        do
            local fromPos=dr.Position
            dh:MoveTo(dr.Position) -- clear any pending MoveTo / route
            local minY=dan:GetAttribute("DanFloorMinY")
            local best
            for _,g in goals do
                if (not minY or g.Y>=minY) and not (PathUtil.InsideStairZone and PathUtil.InsideStairZone(g+Vector3.new(0,1,0))) then best=g;break end
            end
            best=best or goals[1]
            if best then
                local hip=dh.HipHeight>0 and dh.HipHeight or 2
                local stand=dan:GetAttribute("DanStandOffset") -- rbDAN: root height above floor, recorded by DanAI at spawn
                if type(stand)~="number" or stand<=0 then stand=hip+dr.Size.Y/2 end
                local at=best+Vector3.new(0,stand+.1,0)
                local face=Vector3.new(seat.Position.X,at.Y,seat.Position.Z)
                local targetRoot=if (face-at).Magnitude>.1 then CFrame.lookAt(at,face) else CFrame.new(at)*dr.CFrame.Rotation
                dan:PivotTo(targetRoot*dr.CFrame:ToObjectSpace(dan:GetPivot()))
                for _,p in ipairs(dan:GetDescendants()) do
                    if p:IsA("BasePart") and not p.Anchored then
                        p.AssemblyLinearVelocity=Vector3.zero;p.AssemblyAngularVelocity=Vector3.zero
                    end
                end
                dh:MoveTo(dr.Position)
                root.CFrame=overhead()
                print(string.format("DANCATCH|teleport|bike=%.1f,%.1f,%.1f|from=%.1f,%.1f,%.1f|phase=carry",dr.Position.X,dr.Position.Y,dr.Position.Z,fromPos.X,fromPos.Y,fromPos.Z))
                reached=true
            end
        end
        assert(reached,"No walkable route to EchoBike")
        dh:MoveTo(dr.Position);dh.WalkSpeed=0
        local facing=Vector3.new(seat.Position.X,dr.Position.Y,seat.Position.Z)
        if (facing-dr.Position).Magnitude>.1 then dr.CFrame=CFrame.lookAt(dr.Position,facing) end
        follow:Disconnect();follow=nil
        from=root.CFrame;start=os.clock();phase("Lower",1)
        local mount=seat.CFrame*CFrame.new(0,2,0)
        while os.clock()-start<1.1 do
            alive();assert(not seat.Occupant or seat.Occupant==hum,"Bike became occupied")
            local a=ease((os.clock()-start)/1.1)
            dan:SetAttribute("DanCarryAlpha",1-a);root.CFrame=from:Lerp(mount,a)
            RunService.Heartbeat:Wait()
        end
        alive()
        root.CFrame=mount;root.AssemblyLinearVelocity=Vector3.zero;root.AssemblyAngularVelocity=Vector3.zero
        root.Anchored=false;hum.PlatformStand=false;hum:ChangeState(Enum.HumanoidStateType.GettingUp)
        for _=1,12 do
            alive();assert(not seat.Occupant or seat.Occupant==hum,"Bike became occupied")
            seat:Sit(hum);task.wait(.1)
            if seat.Occupant==hum then seated=true;break end
        end
        assert(seated,"Bike seat did not attach")
        phase("Seated",0)
        -- rbBIKESND (Gabe, Dec 23 2026 6:34 PM): the EchoBike sound 74590306652090 plays again.
        -- Fire BikeSting(true) once when the player is seated; the client fades it in, and the
        -- cleanup below sends BikeSting(false) so it fades out. Needs Config.BikeSeatSoundId set.
        soundEvent:FireClient(player,true)
        print("DANBIKE|sound|fired|player="..player.Name.."|path=teleport|id="..tostring(config.BikeSeatSoundId or 0))
        print("[DanCarry] Seated",player.Name,"on EchoBike")
        local function ride(seconds)
            local untilTime=os.clock()+seconds
            while os.clock()<untilTime do
                alive()
                assert(seat.Occupant==hum,"Player left bike")
                task.wait(.05)
            end
        end
        -- danbike1: seated, pedaling, screaming for DanBikePedalSeconds (3 s), then death + victim-only cardio quote.
        -- The old blackout fade (StartBlackout) is no longer sent; the quote screen replaces it.
        local who=player.Name.."|"..tostring(player.UserId)
        local pedalSeconds=config.DanBikePedalSeconds or 3
        print("RACDANCATCH|bike_start|"..who.."|pedal "..tostring(pedalSeconds).." s|seat "..seat:GetFullName())
        character:SetAttribute("DanBikePedaling",true)
        -- Bike death is the ride and the kill. The looped scream read as a random moan, so it stays off.
        ride(pedalSeconds)
        alive()
        if character.Parent then character:SetAttribute("DanBikePedaling",nil) end
        completed=true
        hum.Health=0
        print("RACDANCATCH|kill|"..who.."|Humanoid.Health=0 after "..tostring(pedalSeconds).." s on the EchoBike")
        local quotes=config.DanDeathQuotes
        local idx=(type(quotes)=="table" and #quotes>0) and math.random(1,#quotes) or 0
        player:SetAttribute("RacDeathQuoteActive",true)
        quoteEvent:FireClient(player,idx)
        print("RACDANCATCH|quote|idx="..tostring(idx).."|"..who)
    end,debug.traceback)
    if follow then follow:Disconnect() end
    if ending() and hum.Parent then hum.Sit = false end
    if not ok and not ending() and not seated and root.Parent and dr.Parent then
        -- Carry failed: stand the player on clear floor next to Dan instead of
        -- dropping them from overhead into whatever is below.
        pcall(function()
            local ign=PathUtil.CharacterIgnoreList({dan,character})
            local spot
            for _,off in {dr.CFrame.LookVector*3,dr.CFrame.RightVector*3,-dr.CFrame.RightVector*3,-dr.CFrame.LookVector*3} do
                local g=PathUtil.GroundPoint(dr.Position+off,ign,2,10)
                if g and PathUtil.IsSpotClear(g,ign,1.2,4.5) then spot=g;break end
            end
            spot=spot or PathUtil.GroundPoint(dr.Position,ign,2,10)
            if spot then
                local hh=hum.HipHeight>0 and hum.HipHeight or 2
                root.CFrame=CFrame.new(spot+Vector3.new(0,hh+root.Size.Y/2+.25,0))*dr.CFrame.Rotation
            end
        end)
    end
    if root.Parent then
        root.Anchored=saved.anchor;root.AssemblyLinearVelocity=Vector3.zero;root.AssemblyAngularVelocity=Vector3.zero
        if not saved.anchor then pcall(function()root:SetNetworkOwnershipAuto()end) end
    end
    if hum.Parent then
        hum.PlatformStand=saved.platform;hum.AutoRotate=saved.auto;hum.WalkSpeed=saved.speed;hum.JumpPower=saved.jump;hum.JumpHeight=saved.height
    end
    if saved.ghostRestore then saved.ghostRestore() end
    -- rbDAN: keep Dan simulated by the server after the carry (auto ownership made him lag)
    if dr.Parent and not dr.Anchored then pcall(function() if dr:CanSetNetworkOwnership() then dr:SetNetworkOwner(nil) end end) end
    if character.Parent then character:SetAttribute("MonsterCaptured",nil);character:SetAttribute("DanCaptured",nil);character:SetAttribute("DanBikePedaling",nil) end
    if player.Parent then
        player:SetAttribute("DanControlsLocked",false);player:SetAttribute("DanCatchImmuneUntil",workspace:GetServerTimeNow()+15)
        soundEvent:FireClient(player,false)
        if not completed then blackoutEvent:FireClient(player,0,false) end
        controls:FireClient(player,true)
    end
    if bike.Parent then bike:SetAttribute("DanReservedBy",nil) end
    if dan.Parent then
        dan:SetAttribute("DanCarryPhase",nil);dan:SetAttribute("DanCarryTarget",nil);dan:SetAttribute("DanCarryAlpha",nil)
        dan:SetAttribute("DanCarryResult",ok and "BlackoutComplete" or "Released: "..tostring(err))
        dh.WalkSpeed=saved.danSpeed
    end
    if completed and player.Parent then
        -- danbike1: fallback only. The victim's DanGameOver client clears RacDeathQuoteActive when the quote
        -- screen is removed; this clears it anyway if that client never reports back.
        task.delay(config.DanDeathQuoteMaxSeconds or 12,function()
            if player.Parent and player:GetAttribute("RacDeathQuoteActive")==true then player:SetAttribute("RacDeathQuoteActive",false) end
        end)
    end
    return ok,err
end
return Carry
