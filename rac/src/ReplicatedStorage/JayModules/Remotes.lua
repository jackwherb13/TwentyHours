-- ModuleScript: ReplicatedStorage/JayModules/Remotes
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local folder = ReplicatedStorage:FindFirstChild("JayRemotes")
if not folder then
	folder = Instance.new("Folder")
	folder.Name = "JayRemotes"
	folder.Parent = ReplicatedStorage
end

local function ensure(className, name)
	local r = folder:FindFirstChild(name)
	if r then return r end
	r = Instance.new(className)
	r.Name = name
	r.Parent = folder
	return r
end

return {
	Folder = folder,
	AttackFX = ensure("RemoteEvent", "AttackFX"),
	JumpScare = ensure("RemoteEvent", "JumpScare"),
	HideState = ensure("RemoteEvent", "HideState"),
	BleedState = ensure("RemoteEvent", "BleedState"),
	VictimAnim = ensure("RemoteEvent", "VictimAnim"),
	-- Inventory / Sam
	InventorySync = ensure("RemoteEvent", "InventorySync"), -- server -> client {slots}, selected
	SelectSlot = ensure("RemoteEvent", "SelectSlot"), -- client -> server slotIndex
	GiveToSam = ensure("RemoteEvent", "GiveToSam"), -- client -> server
	SamStatus = ensure("RemoteEvent", "SamStatus"), -- server -> client turnedIn count / message
	PickupNotify = ensure("RemoteEvent", "PickupNotify"),
}
