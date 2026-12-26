-- Upgrades the existing Workspace.Jay in place. Never creates a second NPC.
local Data=require(script.Parent.JayGeometry)
local Motion=require(script.Parent.JayMotion)
local Rig={}
local function v(t) return Vector3.new(t[1],t[2],t[3]) end
-- Turns Jay's whole visual 180 degrees around his root so his face points the way he walks.
-- Controlled by Config.JayFlipFacing; runs once per rig (attribute JayFacingFlipped).
local function fixFacing(jay,visual)
    local ok,Config=pcall(require,script.Parent.Config)
    if not ok or not Config.JayFlipFacing or not visual or jay:GetAttribute("JayFacingFlipped") then return end
    local root=jay:FindFirstChild("HumanoidRootPart")
    for _,m in ipairs(visual:GetDescendants()) do
        if m:IsA("Motor6D") and m.Part0==root then
            m.C0=m.C0*CFrame.Angles(0,math.pi,0)
            jay:SetAttribute("JayFacingFlipped",true)
            return
        end
    end
    warn("[JayRig] JayFlipFacing: no root Motor6D found on JayPolishedVisual")
end
function Rig.Build(jay)
    local existing=jay:FindFirstChild("JayPolishedVisual")
    -- A rig saved in Studio is authoritative. Never regenerate its appearance.
    if existing then
        fixFacing(jay,existing)
        local height=jay:GetAttribute("JayStandingHipHeight")
        if height then jay:WaitForChild("Humanoid").HipHeight=height end
        return existing
    end
    local root=jay:WaitForChild("HumanoidRootPart")
    local hum=jay:WaitForChild("Humanoid")
    hum.RequiresNeck=false
    hum.BreakJointsOnDeath=false
    for _,p in ipairs(jay:GetDescendants()) do
        if p:IsA("BasePart") and p~=root then
            p:SetAttribute("JayOriginalTransparency",p.Transparency)
            p:SetAttribute("JayOriginalCanCollide",p.CanCollide)
            p.Transparency=1; p.CanCollide=false; p.CanQuery=false; p.CanTouch=false; p.Massless=true; p.Anchored=false
        elseif p:IsA("Decal") or p:IsA("Texture") then
            p:SetAttribute("JayOriginalTransparency",p.Transparency); p.Transparency=1
        end
    end
    local visual=Instance.new("Model"); visual.Name="JayPolishedVisual"
    visual.ModelStreamingMode=Enum.ModelStreamingMode.Atomic
    local parts={HumanoidRootPart=root}
    local origin=root.CFrame*CFrame.new(0,-Data.rootHeight,0)
    for _,d in ipairs(Data.parts) do
        local p=Instance.new("Part")
        p.Name=d.name; p.Size=v(d.size); p.Color=Color3.new(table.unpack(d.color))
        p.Material=d.emission and Enum.Material.Neon or Enum.Material.SmoothPlastic
        p.CFrame=origin*CFrame.new(v(d.pos))*CFrame.Angles(math.rad(d.rot[1]),math.rad(d.rot[2]),math.rad(d.rot[3]))
        p.CanCollide=false; p.CanTouch=false; p.CanQuery=false; p.Massless=true
        p.TopSurface=Enum.SurfaceType.Smooth; p.BottomSurface=Enum.SurfaceType.Smooth
        p.Parent=visual
        if d.shape=="Ball" then local m=Instance.new("SpecialMesh"); m.MeshType=Enum.MeshType.Sphere; m.Parent=p end
        if d.owner==d.name then parts[d.name]=p
        else local w=Instance.new("WeldConstraint"); w.Part0=parts[d.owner]; w.Part1=p; w.Parent=p end
    end
    for _,d in ipairs(Data.joints) do
        local m=Instance.new("Motor6D"); m.Name=d.name
        m.Part0=parts[d.parent]; m.Part1=parts[d.child]
        m.C0=CFrame.new(v(d.pivot)-v(Data.centers[d.parent]))
        m.C1=CFrame.new(v(d.pivot)-v(Data.centers[d.child]))
        m.Parent=parts[d.child]
    end
    local grip=Instance.new("Attachment"); grip.Name="JayGrip"; grip.Position=Vector3.new(0,-.5,-.3); grip.Parent=parts.RightHand
    local patch=visual:FindFirstChild("ChestPatchGreen")
    if patch then
        local gui=Instance.new("SurfaceGui"); gui.Face=Enum.NormalId.Front; gui.CanvasSize=Vector2.new(256,160); gui.Parent=patch
        local label=Instance.new("TextLabel"); label.Size=UDim2.fromScale(1,1); label.BackgroundTransparency=1
        label.Text="COACH\nHOSSACK"; label.Font=Enum.Font.GothamBold; label.TextScaled=true; label.TextColor3=Color3.fromRGB(220,198,123); label.Parent=gui
    end
    root.Transparency=1; root.Size=Vector3.new(2,2,1); root.CanCollide=true; root.Anchored=false
    hum.HipHeight=3.25
    visual.PrimaryPart=parts.LowerTorso
    visual.Parent=jay
    fixFacing(jay,visual)
    jay:SetAttribute("JayRigVersion",1)
    pcall(function() root:SetNetworkOwner(nil) end)
    return visual
end
function Rig.HandCFrame(jay,state,t)
    local root=jay:FindFirstChild("HumanoidRootPart")
    if not root then return CFrame.identity end
    local pose=Motion.Pose(state,t)
    local visual=jay:FindFirstChild("JayPolishedVisual")
    if visual then
        local liveFrames={[root]=root.CFrame}
        for _,d in ipairs(Data.joints) do
            local child=visual:FindFirstChild(d.child)
            local joint=child and child:FindFirstChild(d.name)
            if joint and joint:IsA("Motor6D") and liveFrames[joint.Part0] then
                liveFrames[joint.Part1]=liveFrames[joint.Part0]*joint.C0*(pose[d.name] or CFrame.identity)*joint.C1:Inverse()
            end
        end
        local hand=visual:FindFirstChild("RightHand")
        if hand and liveFrames[hand] then
            local grip=hand:FindFirstChild("JayGrip")
            return liveFrames[hand]*(grip and grip.CFrame or CFrame.new(0,-.55,-.35))
        end
    end
    local frames={HumanoidRootPart=root.CFrame}
    for _,d in ipairs(Data.joints) do
        frames[d.child]=frames[d.parent]*CFrame.new(v(d.pivot)-v(Data.centers[d.parent]))*(pose[d.name] or CFrame.identity)*CFrame.new(v(Data.centers[d.child])-v(d.pivot))
    end
    return frames.RightHand*CFrame.new(0,-.55,-.35)
end
return Rig
