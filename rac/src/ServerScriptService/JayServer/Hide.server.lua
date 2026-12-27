local Players=game:GetService("Players")
local CollectionService=game:GetService("CollectionService")
local Modules=game:GetService("ReplicatedStorage"):WaitForChild("JayModules")
local Config=require(Modules.Config)
local PlayerState=require(script.Parent.PlayerState)
local HideUtil=require(script.Parent.HideUtil)
local occupancy=setmetatable({},{__mode="k"})
local function attachPrompt(spot)
    local part=spot.Part
    if not part or part:FindFirstChild("JayHidePrompt") then return end
    local prompt=Instance.new("ProximityPrompt")
    prompt.Name="JayHidePrompt"; prompt.ObjectText=spot.Kind=="Locker" and "Locker" or "Ping pong table"
    prompt.ActionText="Hide / Exit"; prompt.HoldDuration=.3; prompt.MaxActivationDistance=6; prompt.RequiresLineOfSight=false; prompt.Parent=part
    prompt.Triggered:Connect(function(player)
        local char=player.Character
        local hum=char and char:FindFirstChildOfClass("Humanoid")
        local hrp=char and char:FindFirstChild("HumanoidRootPart")
        if not hum or not hrp or hum.Health<=0 or not PlayerState.isCapturable(player) or (hrp.Position-part.Position).Magnitude>10 then return end
        local old=PlayerState.getHide(player)
        if old then
            if old.Part~=part then return end
            PlayerState.setHide(player,nil); player:SetAttribute("JaySeenEnteringHide",false)
            hum.WalkSpeed=16; hrp.Anchored=false; hrp.CFrame=part.CFrame*CFrame.new(0,0,4)
            occupancy[part]=nil
            return
        end
        if not PlayerState.isCapturable(player) or hrp.Anchored or hum.PlatformStand then return end
        local occupied=occupancy[part]
        if occupied and PlayerState.isHiding(occupied) and PlayerState.getHide(occupied).Part==part then return end
        local jay=CollectionService:GetTagged(Config.Tags.Jay)[1] or workspace:FindFirstChild("Jay")
        local visual=jay and jay:FindFirstChild("JayPolishedVisual")
        local head=visual and visual:FindFirstChild("Head") or jay and jay:FindFirstChild("Head")
        local seen=head and (head.Position-hrp.Position).Magnitude<=Config.DetectionRange and HideUtil.jayCanSeeEnter(head,part,hrp)
        player:SetAttribute("JaySeenEnteringHide",seen==true)
        occupancy[part]=player
        hum.WalkSpeed=0
        hrp.CFrame=spot.Kind=="Locker" and part.CFrame or part.CFrame*CFrame.new(0,-1.5,0)
        hrp.Anchored=true
        PlayerState.setHide(player,spot)
    end)
end
local function refresh() for _,spot in ipairs(HideUtil.getHideSpots()) do attachPrompt(spot) end end
refresh()
CollectionService:GetInstanceAddedSignal(Config.Tags.Locker):Connect(refresh)
CollectionService:GetInstanceAddedSignal(Config.Tags.PingPong):Connect(refresh)
Players.PlayerRemoving:Connect(function(player) for p,occupant in pairs(occupancy) do if occupant==player then occupancy[p]=nil end end end)
