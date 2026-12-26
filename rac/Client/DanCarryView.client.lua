local Players=game:GetService("Players")
local RunService=game:GetService("RunService")
local player=Players.LocalPlayer
local saved
local function restore()
    if not saved then return end
    local camera=workspace.CurrentCamera
    camera.CameraType=saved.kind;camera.CameraSubject=saved.subject;camera.FieldOfView=saved.fov
    for part,value in pairs(saved.visibility) do if part.Parent then part.LocalTransparencyModifier=value end end
    saved=nil
end
-- danbike1 perf: the camera step is bound only while Dan is carrying the local player.
local BIND="DanOverheadCarryCamera"
local bound=false
local ray=RaycastParams.new()
ray.FilterType=Enum.RaycastFilterType.Exclude
local cachedChar,cachedParts=nil,nil
local function carriedParts(char)
    if cachedChar~=char or not cachedParts then
        cachedChar=char;cachedParts={}
        for _,part in ipairs(char:GetDescendants()) do
            if part:IsA("BasePart") then table.insert(cachedParts,part) end
        end
    end
    return cachedParts
end
local function step(dt)
    local dan=workspace:FindFirstChild("Dan")
    local root=dan and dan:FindFirstChild("HumanoidRootPart")
    local char=player.Character
    local hum=char and char:FindFirstChildOfClass("Humanoid")
    local phase=dan and dan:GetAttribute("DanCarryPhase")
    local active=phase~="Seated" and phase~="Blackout" and root and hum and hum.Health>0 and dan:GetAttribute("DanCarryTarget")==player.UserId
    if not active then restore();return end
    local camera=workspace.CurrentCamera
    if not saved then saved={kind=camera.CameraType,subject=camera.CameraSubject,fov=camera.FieldOfView,visibility={}} end
    -- First-person transparency must not leave the carried player invisible.
    for _,part in ipairs(carriedParts(char)) do
        if part.Parent then
            if saved.visibility[part]==nil then saved.visibility[part]=part.LocalTransparencyModifier end
            part.LocalTransparencyModifier=0
        end
    end
    camera.CameraType=Enum.CameraType.Scriptable;camera.FieldOfView=65
    local target=root.Position+Vector3.new(0,2.4,0)
    local desired=(root.CFrame*CFrame.new(7,5.5,9)).Position
    ray.FilterDescendantsInstances={dan,char}
    local hit=workspace:Raycast(target,desired-target,ray)
    if hit then desired=hit.Position+(target-hit.Position).Unit*.45 end
    camera.CFrame=camera.CFrame:Lerp(CFrame.lookAt(desired,target),1-math.exp(-10*dt))
end
local watched={}
local function refresh()
    local dan=workspace:FindFirstChild("Dan")
    local want=dan~=nil and dan:GetAttribute("DanCarryTarget")==player.UserId
    if want and not bound then
        bound=true
        RunService:BindToRenderStep(BIND,Enum.RenderPriority.Last.Value+15,step)
    elseif not want and bound then
        bound=false
        RunService:UnbindFromRenderStep(BIND)
        restore()
        cachedChar,cachedParts=nil,nil
    end
end
local function watchDan()
    local dan=workspace:FindFirstChild("Dan")
    if dan and not watched[dan] then
        watched[dan]=true
        dan:GetAttributeChangedSignal("DanCarryTarget"):Connect(refresh)
    end
    refresh()
end
workspace.ChildAdded:Connect(function(child) if child.Name=="Dan" then watchDan() end end)
workspace.ChildRemoved:Connect(function(child) if child.Name=="Dan" then refresh() end end)
watchDan()
script.Destroying:Connect(function() bound=false;RunService:UnbindFromRenderStep(BIND);restore() end)
