-- Shared, reversible pickup used by the existing Jay attack functions.
local RunService=game:GetService("RunService")
local Modules=game:GetService("ReplicatedStorage"):WaitForChild("JayModules")
local Motion=require(Modules.JayMotion)
local Rig=require(Modules.JayRig)
local AnimPlayer=require(Modules.AnimPlayer)
local PlayerState=require(script.Parent.PlayerState)
local Remotes=require(Modules.Remotes)
local Capture={}
local Config=require(Modules.Config)
local JaySafeZones=require(Modules:WaitForChild("JaySafeZones")) -- rbJAYSAFE
local Debris=game:GetService("Debris")

-- One spatial scream when Jay catches someone (Config.CatchScreamSoundId)
local function playScream(jay,player)
	local id=tonumber(Config.CatchScreamSoundId) or 0
	if id<=0 then warn("[JayCapture] CatchScreamSoundId not set - no scream"); Remotes.JumpScare:FireClient(player,"Catch",jay,nil) return end
	local asset="rbxassetid://"..id
	local vol=Config.CatchScreamVolume or 1.45
	-- 3D scream from Jay so everyone nearby hears it
	local src=jay:FindFirstChild("HumanoidRootPart")
	if src then
		local s=Instance.new("Sound")
		s.Name="JayCatchScream"; s.SoundId=asset; s.Volume=vol
		s.RollOffMode=Enum.RollOffMode.Linear
		s.RollOffMinDistance=9; s.RollOffMaxDistance=Config.CatchScreamHearDistance or 95
		s.Parent=src; s:Play(); Debris:AddItem(s,15)
	end
	-- The camera effect must not play a second copy of the scream.
	Remotes.JumpScare:FireClient(player,"Catch",jay)
end
function Capture.Play(jay,player,locker,carryAfter)
    local char=player.Character
    local victim=char and char:FindFirstChild("HumanoidRootPart")
    local vh=char and char:FindFirstChildOfClass("Humanoid")
    local root=jay:FindFirstChild("HumanoidRootPart")
    local hum=jay:FindFirstChildOfClass("Humanoid")
    if not char or not victim or not vh or not root or not hum or vh.Health<=0 then return false end
    if player:GetAttribute("RacEndingSafe") or player:GetAttribute("RacEliminated") or player:GetAttribute("DanControlsLocked")
        or char:GetAttribute("DanCaptured") or char:GetAttribute("MonsterCaptured") or char:GetAttribute("StephanieCaptured") then return false end
    local lockerExclude = locker and (locker.Instance or locker.Part) -- WOR-40 LOS
    if JaySafeZones.blocksHarm(player, root, "capture", lockerExclude) then return false end -- rbJAYSAFE -- WOR-40 LOS: no grab, no scream
    local introShield = char:GetAttribute("RacIntroSetJayCaptured")==true or char:GetAttribute("RacIntroShield")==true
    local catchOpen = player:GetAttribute("RacCatchOpen")==true
    if char:GetAttribute("JayCaptured") and not (introShield and catchOpen) then return false end
    if introShield and catchOpen then
        char:SetAttribute("JayCaptured", nil)
        char:SetAttribute("RacIntroSetJayCaptured", nil)
        char:SetAttribute("RacIntroShield", nil)
    end
    Rig.Build(jay)
    local state=locker and "LockerGrab" or "Pickup"
    local saved={anchored=(not locker) and victim.Anchored,speed=locker and 16 or vh.WalkSpeed,auto=vh.AutoRotate,platform=vh.PlatformStand,parts={},rootAnchored=root.Anchored,jayAuto=hum.AutoRotate,jaySpeed=hum.WalkSpeed}
    local initial=victim.CFrame
    char:SetAttribute("JayCaptured",true)
    PlayerState.setCaptured(player,true)
    if locker then PlayerState.setHide(player,nil) end
    local completed=false
    local ok,err=xpcall(function()
        hum:MoveTo(root.Position); hum.AutoRotate=false; hum.WalkSpeed=0; root.Anchored=true
        local pos=Vector3.new(victim.Position.X,root.Position.Y,victim.Position.Z)
        if (pos-root.Position).Magnitude>.1 then root.CFrame=CFrame.lookAt(root.Position,pos) end
        for _,p in ipairs(char:GetDescendants()) do if p:IsA("BasePart") then saved.parts[p]=p.CanCollide; p.CanCollide=false end end
        victim.Anchored=true; vh.AutoRotate=false; vh.PlatformStand=true; vh.WalkSpeed=0
        pcall(playScream,jay,player)
        AnimPlayer.play(jay,locker and "Jay_LockerGrab" or "Jay_GrabSlam_Grab")
        local start=workspace:GetServerTimeNow()
        local endTime=carryAfter and (locker and 2.85 or 2.2) or Motion.Duration[state]
        while jay.Parent and player.Character==char and char.Parent and vh.Health>0 and hum.Health>0 and not player:GetAttribute("RacEndingSafe") do
            local t=workspace:GetServerTimeNow()-start
            if t>=endTime then completed=true; break end
            if t>=Motion.Contact[state] then
                local grip=Rig.HandCFrame(jay,state,t)
                local goal=CFrame.new(grip.Position-Vector3.new(0,.55,0))*root.CFrame.Rotation*CFrame.Angles(0,math.pi,.1)
                local blend=math.clamp((t-Motion.Contact[state])/.22,0,1)
                victim.CFrame=initial:Lerp(goal,blend*blend*(3-2*blend))
            end
            RunService.Heartbeat:Wait()
        end
    end,debug.traceback)
    if root.Parent then root.Anchored=saved.rootAnchored end
    if hum.Parent then hum.AutoRotate=saved.jayAuto; hum.WalkSpeed=saved.jaySpeed end
    for p,c in pairs(saved.parts) do if p.Parent then p.CanCollide=c end end
    if victim.Parent then victim.Anchored=saved.anchored; victim.AssemblyLinearVelocity=Vector3.zero end
    if vh.Parent then vh.WalkSpeed=saved.speed; vh.AutoRotate=saved.auto; vh.PlatformStand=saved.platform end
    if char.Parent then char:SetAttribute("JayCaptured",nil) end
    PlayerState.setCaptured(player,false)
    if not ok then warn("[JayCapture] Restored character after error:",err) end
    return ok and completed and player.Character==char and vh.Health>0
end
return Capture
