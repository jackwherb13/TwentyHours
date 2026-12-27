-- Script (RunContext = Server): wall marks were separate cards floating in front of the walls.
-- The walls already have their own surface. Remove the overlay cards so the wall itself is what you see.
-- Hall grime cards are the same kind of overlay and come off too.

local Workspace = game:GetService("Workspace")

if Workspace:GetAttribute("RacSurfaceDecalsFixed") == true then
	return
end

local function waitAttr(name, timeout)
	local t0 = os.clock()
	while Workspace:GetAttribute(name) ~= true and os.clock() - t0 < timeout do
		task.wait(0.25)
	end
end

waitAttr("RacFloor1Ready", 20)
task.wait(0.5)

local removed = 0
for _, folderName in ipairs({ "RacSurfaceDecals", "RacSurfaceDecalsHalls" }) do
	local folder = Workspace:FindFirstChild(folderName)
	if folder then
		for _, inst in ipairs(folder:GetDescendants()) do
			if inst:IsA("Decal") or inst:IsA("Texture") then
				inst.Transparency = 1
			elseif inst:IsA("SurfaceGui") then
				inst.Enabled = false
			elseif inst:IsA("BasePart") then
				inst.Transparency = 1
				inst.CanCollide = false
				inst.CanQuery = false
				inst.CanTouch = false
			end
		end
		removed += 1
	end
end

Workspace:SetAttribute("RacSurfaceDecalsFixed", true)
print(("[RacSurfaceDecalsFix] removed overlay cards from %d folder(s); walls keep their own surface"):format(removed))
