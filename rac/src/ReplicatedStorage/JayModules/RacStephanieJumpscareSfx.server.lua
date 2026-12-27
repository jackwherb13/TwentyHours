-- Script (RunContext = Client): ReplicatedStorage/JayModules/RacStephanieJumpscareSfx  (added by Grok Bot, Dec 17 2026)
-- Gabe 8:49 AM: "you need to do the Stephanie jump scare". Stephanie's encounter (Workspace."Stephanie Door",
-- Script StephanieController + LocalScript View) is saved in the place, not in the Rojo files, and plays no sound.
-- This client script only listens: when the encounter's attribute StephanieState becomes "Attack" and
-- StephanieTarget is this player, it plays the scare sounds locally, timed to her animation:
--   t=0.00 closet swings open: harsh metallic robot scream + high ripping shriek
--   t=0.80 she comes through the opening: hysterical female scream (pitched up, distorted)
--   t=1.75, 2.20, 2.65, 3.10 (her Config.HitTimes): knife / flesh stabs
-- Nothing in the encounter, RacClosets, lights or Lighting is changed. Never the catch scream 9114826037.
-- Log tag: JUMPSCARE_SFX| Stephanie ...

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
if not RunService:IsClient() then return end

local player = Players.LocalPlayer
if not player then return end

local J = require(script.Parent:WaitForChild("RacJumpscareSfx"))

local HIT_TIMES = { 1.75, 2.20, 2.65, 3.10 } -- StephanieController Config.HitTimes (place)
local REVEAL = 0.8 -- Config.RevealDuration

local group = J.group("StephanieJumpscareSfx", { distortion = 0.45, eq = { -2, 3, 6 }, reverb = { decay = 1.1, wet = -8 } })

local OPEN = {
	{ name = "MetalScream", id = J.IDS.RobotScream, vol = 4.0, speed = 1.0, maxLen = 3.5 },
	{ name = "HighShriek", id = J.IDS.HighShriek, vol = 3.2, speed = 1.1, maxLen = 3.5 },
}
local LUNGE = {
	{ name = "FemaleScream", id = J.IDS.FemaleScream, vol = 4.5, speed = 1.2, maxLen = 3.2 },
}
local HITS = {
	{ name = "Stab1", id = J.IDS.KnifeStab, vol = 5.0, speed = 1.0, maxLen = 1.5 },
	{ name = "Stab2", id = J.IDS.FleshStab, vol = 5.0, speed = 0.95, maxLen = 1.5 },
	{ name = "Stab3", id = J.IDS.KnifeStab, vol = 5.0, speed = 1.12, maxLen = 1.5 },
	{ name = "Stab4", id = J.IDS.FleshStab, vol = 5.0, speed = 1.05, maxLen = 1.5 },
}
do
	local all = {}
	for _, t in ipairs({ OPEN, LUNGE, HITS }) do for _, L in ipairs(t) do table.insert(all, L) end end
	J.preload("Stephanie", all)
end

local hooked = setmetatable({}, { __mode = "k" })
local lastStart = nil

local function onState(enc)
	if enc:GetAttribute("StephanieState") ~= "Attack" then return end
	local start = enc:GetAttribute("StephanieStart")
	local function isTarget()
		local tgt = enc:GetAttribute("StephanieTarget")
		return tgt == nil or tgt == player.UserId
	end
	task.defer(function()
		if not isTarget() then return end
		if start ~= nil and start == lastStart then return end
		lastStart = start
		J.play("Stephanie", OPEN, group)
		task.delay(REVEAL, function() J.play("Stephanie", LUNGE, group) end)
		for i, ht in ipairs(HIT_TIMES) do
			task.delay(ht, function() J.play("Stephanie", { HITS[i] }, group) end)
		end
	end)
end

local function hook(inst)
	if hooked[inst] then return end
	if inst:GetAttribute("StephanieState") == nil then return end
	hooked[inst] = true
	inst:GetAttributeChangedSignal("StephanieState"):Connect(function() onState(inst) end)
	J.log("Stephanie watching " .. inst:GetFullName())
end

for _, d in ipairs(workspace:GetDescendants()) do hook(d) end
workspace.DescendantAdded:Connect(function(d)
	if d:GetAttribute("StephanieState") ~= nil then hook(d) return end
	-- attributes can arrive a moment after the instance
	task.defer(hook, d)
end)
