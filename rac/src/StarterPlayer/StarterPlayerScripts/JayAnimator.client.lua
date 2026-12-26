local RunService=game:GetService("RunService")
local CollectionService=game:GetService("CollectionService")
local Modules=game:GetService("ReplicatedStorage"):WaitForChild("JayModules")
local Motion=require(Modules:WaitForChild("JayMotion"))
local Config=require(Modules.Config)
local bound=setmetatable({},{__mode="k"})
local function bind(jay)
    if bound[jay] then return end
    local visual=jay:FindFirstChild("JayPolishedVisual")
    if not visual then return end
    bound[jay]=true
    local motors={}
    for _,m in ipairs(visual:GetDescendants()) do if m:IsA("Motor6D") then motors[m.Name]=m end end
    local previous={}; local gaitPhase=0; local filteredSpeed=0; local movingLastFrame=false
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
        filteredSpeed+=(speed-filteredSpeed)*(1-math.exp(-math.min(dt,.1)*7))
        local requested=jay:GetAttribute("JayLocomotion") or "Idle"
        local state="Idle"
        if filteredSpeed>(movingLastFrame and .35 or .85) then
            state=(requested=="Run" or filteredSpeed>18) and "Run" or "Walk"
        end
        movingLastFrame=state~="Idle"
        if active then state=action end
        local run=state=="Run"
        if state=="Walk" or run then
            gaitPhase+=math.min(dt,.1)*(run and 10.5 or 7)*math.clamp(filteredSpeed/(run and 24 or 16),.15,1.6)
            gaitPhase=gaitPhase%(math.pi*2)
        end
        local start=jay:GetAttribute("JayActionStart") or now
        local pose=Motion.Pose(state,active and math.max(0,now-start) or now,not active and gaitPhase or nil)
        local transition=1-math.exp(-dt*14)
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
