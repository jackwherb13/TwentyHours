local Config=require(script.Parent.Config)
local Motion=require(script.Parent.JayMotion)
local RunService=game:GetService("RunService")
local AnimPlayer={}
local cache=setmetatable({},{__mode="k"})
local custom={
    Jay_GrabSlam_Grab="Pickup", Jay_Office_Grab="Pickup",
    Jay_LockerGrab="LockerGrab", Jay_FeetDrag="LockerGrab",
    Jay_Office_Carry="Carry", Jay_Office_WallHang="Hang",
    Jay_JumpScareApproach="Threat",
}
function AnimPlayer.play(model,key,fade)
    if RunService:IsServer() and model:GetAttribute("JayRigVersion") then
        local state=custom[key]
        if state then
            local now=workspace:GetServerTimeNow()
            model:SetAttribute("JayActionStart",now)
            model:SetAttribute("JayActionEnd",now+(Motion.Duration[state] or 1.2))
            model:SetAttribute("JayAction",state)
            return nil
        end
        if key:sub(1,4)=="Jay_" then return nil end
    end
    local info=Config.Animations[key]
    if not info or not info.Id or info.Id=="rbxassetid://0" then return nil end
    local humanoid=model:FindFirstChildOfClass("Humanoid")
    local controller=humanoid or model:FindFirstChildOfClass("AnimationController")
    if not controller then return nil end
    local animator=controller:FindFirstChildOfClass("Animator")
    if not animator then animator=Instance.new("Animator"); animator.Parent=controller end
    cache[model]=cache[model] or {}
    local track=cache[model][key]
    if not track then
        local anim=Instance.new("Animation"); anim.AnimationId=info.Id
        local ok,result=pcall(function() return animator:LoadAnimation(anim) end)
        anim:Destroy()
        if not ok then warn("[JayAnimation]",result); return nil end
        track=result; cache[model][key]=track
        if info.Priority then track.Priority=info.Priority end
    end
    if not track.IsPlaying then track:Play(fade or .12) end
    return track
end
function AnimPlayer.stop(model,key,fade)
    if custom[key] and model:GetAttribute("JayAction")==custom[key] then model:SetAttribute("JayActionEnd",0) end
    local track=cache[model] and cache[model][key]
    if track then track:Stop(fade or .12) end
end
return AnimPlayer
