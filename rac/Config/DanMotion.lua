-- Native joint animation: works in published games without uploaded animation IDs.
local Motion={}
local Movement=require(game:GetService("ReplicatedStorage"):WaitForChild("JayModules"):WaitForChild("NpcMotion"))
local function angle(x,y,z) return CFrame.Angles(math.rad(x or 0),math.rad(y or 0),math.rad(z or 0)) end
local Players=game:GetService("Players")
local function anyPlayerNear(pos,dist)
    for _,plr in ipairs(Players:GetPlayers()) do
        local ch=plr.Character
        local r=ch and (ch:FindFirstChild("HumanoidRootPart") or ch.PrimaryPart)
        if r and (r.Position-pos).Magnitude<=dist then return true end
    end
    return false
end
-- danbike1 perf: same math as Motion.Pose, written into a reused table.
function Motion.PoseInto(p,state,t,alpha,stridePhase,weight)
    table.clear(p)
    local moving=state=="Walk" or state=="Run" or state=="Carry"
    local s=math.sin(stridePhase or t*(state=="Run" and 12 or 8))*(weight or 1)
    if moving then
        local stride=state=="Run" and 37 or 25
        p.LeftHip=angle(s*stride);p.RightHip=angle(-s*stride)
        p.LeftKnee=angle(-math.max(0,-s)*38);p.RightKnee=angle(-math.max(0,s)*38)
        p.LeftShoulder=angle(-s*23,0,-5);p.RightShoulder=angle(s*23,0,5)
        p.Waist=angle(-4,s*2)
    else p.Waist=angle(math.sin(t*1.8)*.7) end
    p.LeftElbow=angle(12);p.RightElbow=angle(12)
    if state=="Lift" or state=="Carry" or state=="Lower" then
        local a=state=="Carry" and 1 or math.clamp(alpha or 0,0,1)
        p.LeftShoulder=angle(65+95*a,0,-12)
        p.RightShoulder=angle(65+95*a,0,12)
        p.LeftElbow=angle(35-20*a);p.RightElbow=angle(35-20*a)
        p.LeftWrist=angle(-15);p.RightWrist=angle(-15)
        p.Neck=angle(-8*a);p.Waist=angle(-5+7*a)
    elseif state=="Hold" then
        p.LeftShoulder=angle(80,0,-10);p.RightShoulder=angle(80,0,10)
    end
    return p
end
function Motion.Pose(state,t,alpha)
    return Motion.PoseInto({},state,t,alpha)
end
function Motion.Attach(model)
    local motors={}
    for _,m in ipairs(model:GetDescendants()) do if m:IsA("Motor6D") then motors[m]={rest=m.C0,name=m.Name} end end
    local gait,filtered,stride="Idle",0,0
    local root=model.HumanoidRootPart
    local state="Idle"
    -- danbike1 perf
    local pose={}
    local lastPoseAt=-math.huge
    local poseInterval=0
    local conn=game:GetService("RunService").Heartbeat:Connect(function(dt)
        if not model.Parent then return end
        local phase=model:GetAttribute("DanCarryPhase")
        local speed=Vector3.new(root.AssemblyLinearVelocity.X,0,root.AssemblyLinearVelocity.Z).Magnitude
        filtered=Movement.smooth(filtered,math.min(speed,32),dt,14)
        gait=Movement.gait(filtered,gait,state=="Run")
        local active=phase or gait
        local moving=gait~="Idle"
        if moving then stride=Movement.advance(stride,filtered,dt,active=="Run") end
        if not phase and model:GetAttribute("DanPose")=="OutstretchedHands" then active="Hold" end
        -- danbike1 perf: reuse one pose table; when no player is within 60 studs, rebuild the pose at ~10 Hz
        -- instead of every frame. Motors still lerp toward the latest pose every frame, so motion is unchanged in shape.
        local now=os.clock()
        if now-lastPoseAt>=poseInterval then
            lastPoseAt=now
            Motion.PoseInto(pose,active,workspace:GetServerTimeNow(),model:GetAttribute("DanCarryAlpha"),stride,math.clamp(filtered/5,0,1))
            poseInterval=anyPlayerNear(root.Position,60) and 0 or 0.1
        end
        for m,d in pairs(motors) do
            if m.Parent then m.Transform=CFrame.identity;m.C0=m.C0:Lerp(d.rest*(pose[d.name] or CFrame.identity),1-math.exp(-18*dt)) end
        end
    end)
    model.Destroying:Once(function() conn:Disconnect() end)
    return {Play=function(_,s) state=s end,Stop=function() state="Idle" end,GetState=function()return state end,Destroy=function()conn:Disconnect()end}
end
return Motion
