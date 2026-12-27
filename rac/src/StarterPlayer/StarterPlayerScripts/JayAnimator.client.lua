local RunService=game:GetService("RunService")
local CollectionService=game:GetService("CollectionService")
local Modules=game:GetService("ReplicatedStorage"):WaitForChild("JayModules")
local Config=require(Modules:WaitForChild("Config"))
local Motion=require(Modules:WaitForChild("JayMotion"))
local Movement=require(Modules:WaitForChild("NpcMotion"))
local bound=setmetatable({},{__mode="k"})
local function bind(jay)
    if bound[jay] then return end
    local visual=jay:FindFirstChild("JayPolishedVisual")
    if not visual then return end
    local motors={}
    for _,m in ipairs(visual:GetDescendants()) do if m:IsA("Motor6D") then motors[m.Name]=m end end
    -- Streaming can deliver the visual before its joints. Retry on the next bind pass.
    if not motors.Waist or not motors.LeftHip or not motors.RightHip then return end
    bound[jay]=true
    local previous={}; local gaitPhase=0; local filteredSpeed=0; local gait="Idle"; local duck=0
    local root=jay:FindFirstChild("HumanoidRootPart")
    local lastPosition=root and root.Position
    local conn
    conn=RunService.PreSimulation:Connect(function(dt)
        if not jay:IsDescendantOf(workspace) or not visual.Parent then conn:Disconnect(); bound[jay]=nil; return end
        local now=workspace:GetServerTimeNow()
        local action=jay:GetAttribute("JayAction")
        local active=action and now<(jay:GetAttribute("JayActionEnd") or 0)
        root=jay:FindFirstChild("HumanoidRootPart")
        local position=root and root.Position
        local speed=0
        if position and lastPosition and dt>0 then
            local delta=position-lastPosition
            speed=Vector3.new(delta.X,0,delta.Z).Magnitude/dt
            if speed>100 then speed=0 end -- Teleports must not advance a stride.
        end
        lastPosition=position
        -- Velocity is stable between replication packets; frame displacement is not.
        if root then
            local velocity=root.AssemblyLinearVelocity
            local physicalSpeed=Vector3.new(velocity.X,0,velocity.Z).Magnitude
            if physicalSpeed<100 then speed=physicalSpeed*.85+math.min(speed,50)*.15 end
        end
        filteredSpeed=Movement.smooth(filteredSpeed,speed,dt,13)
        gait=Movement.gait(filteredSpeed,gait,jay:GetAttribute("JayLocomotion")=="Run" or filteredSpeed>18)
        local threat=active and action=="Threat"
        local fullBody=active and not threat
        local state=if fullBody then action else gait
        local run=state=="Run"
        if state=="Walk" or run then
            gaitPhase=Movement.advance(gaitPhase,filteredSpeed,dt,run)
        end
        local start=jay:GetAttribute("JayActionStart") or now
        local elapsed=math.max(0,now-start)
        local pose=Motion.Pose(state,if fullBody then elapsed else now,if fullBody then nil else gaitPhase)
        if threat then Motion.Threat(pose,elapsed) end
        -- One local pose writer. Lead with the shoulder, keep the feet on their gait,
        -- counter-rotate the head and let capture actions take priority.
        local target=if fullBody then 0 else (jay:GetAttribute("DoorwayBlend") or 0)
        duck=Movement.smooth(duck,target,dt,if target>duck then 19 else 11)
        if not fullBody and duck>0.005 then
            Motion.Doorway(pose,duck,run)
        end
        local transition=1-math.exp(-dt*18)
        for name,m in pairs(motors) do
            local result=(previous[name] or CFrame.identity):Lerp(pose[name] or CFrame.identity,transition)
            m.Transform=result; previous[name]=result
        end
    end)
end
while true do
    local named=workspace:FindFirstChild("Jay")
    if named then bind(named) end
    for _,jay in ipairs(CollectionService:GetTagged(Config.Tags.Jay)) do bind(jay) end
    task.wait(.5)
end
