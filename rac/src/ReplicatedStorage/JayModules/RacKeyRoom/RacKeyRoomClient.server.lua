-- Script (RunContext = Client): ReplicatedStorage/JayModules/RacKeyRoom/RacKeyRoomClient  (RAC builder, Dec 16 2026, key1)
-- Cuts the original standing-open leaf of the upstairs doorway out of THIS client's copy of the RAC_Tour mesh, so the
-- locked KeyGate does not look like a second leaf next to it. The server (RacKeyRoom) tags the mesh "RacKeyRoomCarve"
-- and puts the hole box in its "RacKeyRoomHoles" attribute (EditableMesh edits made on the server never reach clients).
-- Same carving code as RacClosets (MeshCarve, required read-only). Output lines: RACKEY|CLIENT|...
local CollectionService = game:GetService("CollectionService")
local AssetService = game:GetService("AssetService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local TAG, ATTR = "RacKeyRoomCarve", "RacKeyRoomHoles"
local function log(fmt, ...)
	print("RACKEY|CLIENT|" .. string.format(fmt, ...))
end

local okC, Carve = pcall(function()
	return require(ReplicatedStorage:WaitForChild("JayModules"):WaitForChild("RacClosets", 30):WaitForChild("MeshCarve", 30))
end)
if not okC or type(Carve) ~= "table" then
	log("FAILED|MeshCarve not available|%s", tostring(Carve))
	return
end

local live = {} -- [MeshPart] = EditableMesh (must stay referenced or the cut mesh disappears)
local state = {}
local queue = {}
local running = false

local function carveOne(mp)
	local spec = mp:GetAttribute(ATTR)
	if type(spec) ~= "string" or spec == "" then
		state[mp] = nil
		return
	end
	local list = Carve.decode(spec)
	if #list == 0 then
		state[mp] = "failed"
		log("FAILED|%s|no hole in attribute", mp:GetFullName())
		return
	end
	for attempt = 1, 3 do
		if not mp.Parent then
			state[mp] = nil
			return
		end
		local ok, info, em = Carve.carveMesh(AssetService, mp, list, true)
		if ok == true then
			live[mp] = em
			state[mp] = "done"
			log("leaf cut|%s|%s", mp:GetFullName(), tostring(info))
			return
		elseif ok == "untouched" then
			state[mp] = "done"
			log("untouched|%s", mp:GetFullName())
			return
		end
		log("FAILED|attempt %d|%s|%s", attempt, mp:GetFullName(), tostring(info))
		if string.find(tostring(info), "not accessible", 1, true) then
			break
		end
		task.wait(2 * attempt)
	end
	state[mp] = "failed"
end

local function pump()
	if running then
		return
	end
	running = true
	task.spawn(function()
		while #queue > 0 do
			local mp = table.remove(queue, 1)
			local ok, err = pcall(carveOne, mp)
			if not ok then
				state[mp] = "failed"
				log("FAILED|%s|error %s", mp:GetFullName(), (string.gsub(tostring(err), "\n", " / ")))
			end
			task.wait()
		end
		running = false
		local nOk, nFail = 0, 0
		for _, s in pairs(state) do
			if s == "done" then
				nOk += 1
			elseif s == "failed" then
				nFail += 1
			end
		end
		log("done|ok %d|failed %d", nOk, nFail)
	end)
end

local function add(inst)
	if not inst:IsA("MeshPart") or state[inst] then
		return
	end
	state[inst] = "queued"
	table.insert(queue, inst)
	inst.AncestryChanged:Connect(function(_, parent)
		if parent == nil then
			live[inst] = nil
			state[inst] = nil
		end
	end)
	pump()
end

CollectionService:GetInstanceAddedSignal(TAG):Connect(add)
for _, inst in ipairs(CollectionService:GetTagged(TAG)) do
	add(inst)
end
log("ready|%d tagged mesh(es) present", #CollectionService:GetTagged(TAG))
