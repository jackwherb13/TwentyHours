-- Script (RunContext = Server): short quest hints around the RAC so a lost player can get back on track.
-- No lights, no neon. Signs sit on nearby walls and stay readable in the dark.

local Workspace = game:GetService("Workspace")
local RunService = game:GetService("RunService")

if not RunService:IsServer() then
	return
end
if Workspace:FindFirstChild("RacQuestHints") then
	return
end

local folder = Instance.new("Folder")
folder.Name = "RacQuestHints"
folder.Parent = Workspace

local HINTS = {
}

local function sign(hint)
	local part = Instance.new("Part")
	part.Name = hint.name
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = Enum.Material.SmoothPlastic
	part.Color = Color3.fromRGB(28, 28, 30)
	part.Size = Vector3.new(7.2, 3.4, 0.12)
	part.CFrame = CFrame.lookAt(hint.pos, hint.pos + hint.face)
	part.Parent = folder

	local gui = Instance.new("SurfaceGui")
	gui.Name = "HintGui"
	gui.Face = Enum.NormalId.Front
	gui.LightInfluence = 1
	gui.Brightness = 1
	gui.AlwaysOnTop = false
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 40
	gui.Parent = part

	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = UDim2.fromScale(0.92, 0.88)
	label.Position = UDim2.fromScale(0.04, 0.06)
	label.Font = Enum.Font.GothamBold
	label.TextScaled = true
	label.TextWrapped = true
	label.TextColor3 = Color3.fromRGB(232, 226, 210)
	label.Text = hint.text
	label.Parent = gui
end

for _, hint in ipairs(HINTS) do
	sign(hint)
end

print("[RacQuestHints] placed " .. tostring(#HINTS) .. " signs")
