--[[
	ModuleScript: SoundUtil
	One-shots and looped sounds from Config asset ids.
]]

local Debris = game:GetService("Debris")

local SoundUtil = {}

function SoundUtil.PlayAt(parent: Instance, soundId: number, volume: number?, maxDist: number?)
	if typeof(soundId) ~= "number" or soundId <= 0 then
		return nil
	end
	local s = Instance.new("Sound")
	s.Name = "TwentyHoursTempSound"
	s.SoundId = "rbxassetid://" .. tostring(soundId)
	s.Volume = volume or 1
	s.RollOffMaxDistance = maxDist or 40
	s.Looped = false
	s.Parent = parent
	s:Play()
	Debris:AddItem(s, 30)
	return s
end

--[[
	Loop a sound on `parent` until StopLooped is called or parent is destroyed.
	Name: TwentyHoursBikeSting
]]
function SoundUtil.PlayLooped(parent: Instance, soundId: number, volume: number?, maxDist: number?): Sound?
	if typeof(soundId) ~= "number" or soundId <= 0 then
		warn("[SoundUtil] BikeSeatSoundId is 0 — upload assets/echo-bike-sting.ogg and paste the id in Config")
		return nil
	end
	local existing = parent:FindFirstChild("TwentyHoursBikeSting")
	if existing and existing:IsA("Sound") then
		existing:Stop()
		existing:Destroy()
	end
	local s = Instance.new("Sound")
	s.Name = "TwentyHoursBikeSting"
	s.SoundId = "rbxassetid://" .. tostring(soundId)
	s.Volume = volume or 1
	s.RollOffMaxDistance = maxDist or 80
	s.Looped = true
	s.Parent = parent
	s:Play()
	return s
end

function SoundUtil.StopLooped(parent: Instance)
	local s = parent and parent:FindFirstChild("TwentyHoursBikeSting")
	if s and s:IsA("Sound") then
		s:Stop()
		s:Destroy()
	end
end

return SoundUtil
