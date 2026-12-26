-- Script (RunContext = Client): ReplicatedStorage/JayModules/RacFrisbee/FrisbeeClient.server.lua
-- rb68 Frisbee: client throw input (click or tap toward aim point) and HUD hint.
-- Whoosh sound skipped (no verified Roblox whoosh audio asset in repo); hook left clean below.

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

if not RunService:IsClient() then
	return
end

local ITEM_ID = "Frisbee"
local CLIENT_COOLDOWN = 0.30
local AIM_MAX_DIST = 180

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local stateFolder = ReplicatedStorage:WaitForChild("JayHotbarState")

local remotesFolder = ReplicatedStorage:WaitForChild("RacFrisbeeRemotes", 15)
if not remotesFolder then
	warn("[RacFrisbee] RacFrisbeeRemotes not found")
	return
end
local ThrowFrisbee = remotesFolder:WaitForChild("ThrowFrisbee")

-- Subtle HUD hint shown only while Frisbee is selected (matches RacBoostItemsHud layout)
local hud = Instance.new("ScreenGui")
hud.Name = "RacFrisbeeHud"
hud.ResetOnSpawn = false
hud.IgnoreGuiInset = true
hud.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
hud.Parent = playerGui

local hintLabel = Instance.new("TextLabel")
hintLabel.Name = "ThrowHint"
hintLabel.AnchorPoint = Vector2.new(0.5, 1)
hintLabel.Position = UDim2.new(0.5, 0, 1, -108)
hintLabel.Size = UDim2.fromOffset(360, 20)
hintLabel.BackgroundTransparency = 1
hintLabel.Font = Enum.Font.GothamMedium
hintLabel.TextSize = 13
hintLabel.TextColor3 = Color3.fromRGB(215, 222, 230)
hintLabel.TextStrokeTransparency = 0.45
hintLabel.Text = ""
hintLabel.Parent = hud

local function updateHint()
	if stateFolder:GetAttribute("SelectedItem") == ITEM_ID then
		hintLabel.Text = "Click or tap to throw Frisbee"
	else
		hintLabel.Text = ""
	end
end
updateHint()
stateFolder:GetAttributeChangedSignal("SelectedItem"):Connect(updateHint)

local function computeAimPoint(screenPos)
	local cam = Workspace.CurrentCamera
	if not cam then
		return nil
	end
	local ray = cam:ViewportPointToRay(screenPos.X, screenPos.Y)
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.RespectCanCollide = true
	local excl = {}
	if player.Character then
		table.insert(excl, player.Character)
	end
	local flights = Workspace:FindFirstChild("RacFrisbeeFlights")
	if flights then
		table.insert(excl, flights)
	end
	params.FilterDescendantsInstances = excl
	local hit = Workspace:Raycast(ray.Origin, ray.Direction * AIM_MAX_DIST, params)
	if hit then
		return hit.Position
	end
	return ray.Origin + ray.Direction * 120
end

local lastThrowAt = 0

local function tryThrow(screenPos)
	if stateFolder:GetAttribute("SelectedItem") ~= ITEM_ID then
		return
	end
	if ReplicatedStorage:GetAttribute("RacGameStarted") ~= true then
		return
	end
	if Workspace:GetAttribute("RacEndingActive") == true or ReplicatedStorage:GetAttribute("RacEndingStarted") == true then
		return
	end
	local cam = Workspace.CurrentCamera
	if cam and cam.CameraType == Enum.CameraType.Scriptable then
		return
	end
	local now = os.clock()
	if now - lastThrowAt < CLIENT_COOLDOWN then
		return
	end
	lastThrowAt = now

	local aimPoint = computeAimPoint(screenPos)
	ThrowFrisbee:FireServer(aimPoint)
end

UserInputService.InputBegan:Connect(function(input, gameProcessed)
	if gameProcessed then
		return
	end
	if input.UserInputType == Enum.UserInputType.MouseButton1 then
		tryThrow(UserInputService:GetMouseLocation())
	elseif input.UserInputType == Enum.UserInputType.Touch then
		tryThrow(input.Position)
	end
end)
