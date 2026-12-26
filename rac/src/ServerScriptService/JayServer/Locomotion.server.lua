local Modules=game:GetService("ReplicatedStorage"):WaitForChild("JayModules")
local Rig=require(Modules:WaitForChild("JayRig"))
local Config=require(Modules.Config)
local CollectionService=game:GetService("CollectionService")
local jay=CollectionService:GetTagged(Config.Tags.Jay)[1] or workspace:WaitForChild("Jay")
Rig.Build(jay)
local root=jay:WaitForChild("HumanoidRootPart")
while jay.Parent do
    local speed=(root.AssemblyLinearVelocity*Vector3.new(1,0,1)).Magnitude
    local motion=speed<.7 and "Idle" or (speed>Config.WalkSpeed+1 and "Run" or "Walk")
    if motion~=jay:GetAttribute("JayLocomotion") then
        jay:SetAttribute("JayLocomotionStart",workspace:GetServerTimeNow())
        jay:SetAttribute("JayLocomotion",motion)
    end
    task.wait(.1)
end
