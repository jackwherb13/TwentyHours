-- Script (RunContext = Server): ReplicatedStorage/JayModules/RacExteriorFacade
-- Companion runtime script for the static Workspace.RacExteriorFacade Studio model
-- (src/Workspace/RacExteriorFacade.rbxmx).
-- Responsibilities:
--   1. Verify the static Workspace.RacExteriorFacade model is loaded and report part count.
--   2. Displace (never delete) any conflicting non-protected parts protruding into the
--      plaza-facing facade envelope (X 85.5..213.5, Y 0.2..30.0, Z 79.55..100.5) into
--      ServerStorage.RacExteriorHidden.
--   3. Log Workspace.RacRooms.Shell.MultiUse.Wall status (covered behind Z=79.35 backing
--      so the Multi-Use interior keeps its wall while the plaza sees only the new facade).
--   4. Emit single summary log line: RACEXTERIOR|done|parts=N|hidden=M|anchor=(143.0,0.0,88.0)

local Workspace = game:GetService("Workspace")
local ServerStorage = game:GetService("ServerStorage")
local Players = game:GetService("Players")

local MODEL_NAME = "RacExteriorFacade"
local HIDDEN_FOLDER_NAME = "RacExteriorHidden"
local ANCHOR_STR = "(143.0,0.0,88.0)"

-- Protected top-level ancestors we never displace
local PROTECTED_ROOTS = {
	RAC_Tour = true,
	RacEndingPlaza = true,
	RacExteriorFacade = true,
	Terrain = true,
	Camera = true,
}

-- Facade front envelope (strictly outside RAC_Tour Z <= 79.2 and MultiUse.Wall maxZ ~79.0)
local ZONE = {
	minX = 85.5,
	maxX = 213.5,
	minY = 0.2,
	maxY = 30.0,
	minZ = 79.55,
	maxZ = 100.5,
}

local function isPlayerDescendant(inst: Instance): boolean
	for _, plr in ipairs(Players:GetPlayers()) do
		if plr.Character and inst:IsDescendantOf(plr.Character) then
			return true
		end
	end
	return false
end

local function topWorkspaceAncestor(inst: Instance): Instance?
	local cur: Instance? = inst
	while cur and cur.Parent and cur.Parent ~= Workspace do
		cur = cur.Parent
	end
	return cur
end

local function getHiddenFolder(): Folder
	local existing = ServerStorage:FindFirstChild(HIDDEN_FOLDER_NAME)
	if existing and existing:IsA("Folder") then
		return existing
	end
	local f = Instance.new("Folder")
	f.Name = HIDDEN_FOLDER_NAME
	f.Parent = ServerStorage
	return f
end

local function partProtrudesIntoFacade(p: BasePart): boolean
	if p.Transparency >= 0.99 then
		return false
	end
	local pos = p.Position
	local sz = p.Size
	local maxZ = pos.Z + sz.Z * 0.5
	local minZ = pos.Z - sz.Z * 0.5
	if maxZ < ZONE.minZ or minZ > ZONE.maxZ then
		return false
	end
	if pos.X < ZONE.minX or pos.X > ZONE.maxX then
		return false
	end
	if pos.Y < ZONE.minY or pos.Y > ZONE.maxY then
		return false
	end
	return true
end

local function run()
	-- Wait briefly for static model and runtime rooms to finish streaming/building
	local facade = Workspace:WaitForChild(MODEL_NAME, 15)
	if not facade then
		print("RACEXTERIOR|fail|missing Workspace." .. MODEL_NAME)
		return
	end

	-- Give RacRooms a short beat to finish building MultiUse shell so we can report its wall status
	task.wait(2.5)

	local partCount = 0
	for _, desc in ipairs(facade:GetDescendants()) do
		if desc:IsA("BasePart") then
			partCount += 1
		end
	end

	-- Report MultiUse.Wall status for Worker 4 coordination (covered by Z=79.35 backing, not deleted)
	local rooms = Workspace:FindFirstChild("RacRooms")
	local shell = rooms and rooms:FindFirstChild("Shell")
	local multiUse = shell and shell:FindFirstChild("MultiUse")
	local multiWall = multiUse and multiUse:FindFirstChild("Wall")
	if multiWall and multiWall:IsA("BasePart") then
		local mwMaxZ = multiWall.Position.Z + multiWall.Size.Z * 0.5
		print(string.format(
			"RACEXTERIOR|info|MultiUseWall=%s|pos=(%.2f,%.2f,%.2f)|size=(%.2f,%.2f,%.2f)|maxZ=%.2f|covered=%s",
			multiWall:GetFullName(),
			multiWall.Position.X, multiWall.Position.Y, multiWall.Position.Z,
			multiWall.Size.X, multiWall.Size.Y, multiWall.Size.Z,
			mwMaxZ,
			tostring(mwMaxZ <= 79.35)
		))
	end

	-- Displace any non-protected visible parts protruding into the new facade envelope
	local hidden = 0
	local hiddenFolder: Folder? = nil
	for _, desc in ipairs(Workspace:GetDescendants()) do
		if desc:IsA("BasePart") and not isPlayerDescendant(desc) then
			local top = topWorkspaceAncestor(desc)
			if top and not PROTECTED_ROOTS[top.Name] then
				-- Never touch RacRooms interior walls behind Z=79.55
				if partProtrudesIntoFacade(desc) then
					local hf = hiddenFolder or getHiddenFolder()
					hiddenFolder = hf
					local ok, err = pcall(function()
						desc:SetAttribute("RacExteriorOrigParent", desc.Parent and desc.Parent:GetFullName() or "")
						desc.Parent = hf
					end)
					if ok then
						hidden += 1
						print("RACEXTERIOR|displaced|" .. desc:GetFullName())
					else
						print("RACEXTERIOR|fail|displace|" .. desc:GetFullName() .. "|" .. tostring(err))
					end
				end
			end
		end
	end

	print(string.format("RACEXTERIOR|done|parts=%d|hidden=%d|anchor=%s", partCount, hidden, ANCHOR_STR))
end

task.spawn(function()
	local ok, err = pcall(run)
	if not ok then
		print("RACEXTERIOR|fail|runtime|" .. tostring(err))
	end
end)
