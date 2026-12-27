-- Script (RunContext = Client): ReplicatedStorage/JayModules/RacClosets/ClientCarve  (Grok Bot, Dec 16 2026, rev 5)
-- Cuts the three closet doorways (and the closet volumes behind them) out of THIS client's copy of the RAC_Tour
-- wall meshes. The server (RacClosets) tags each mesh that needs it with "RacClosetCarve" and puts the hole boxes
-- in its "RacClosetHoles" attribute. EditableMesh edits made on the server never reach clients, so this runs here.
-- Output lines: RACCLOSET|CLIENT|...
local CollectionService = game:GetService("CollectionService")
local AssetService = game:GetService("AssetService")
local Carve = require(script.Parent:WaitForChild("MeshCarve"))

local function log(fmt, ...) print("RACCLOSET|CLIENT|" .. string.format(fmt, ...)) end

local live = {} -- [MeshPart] = EditableMesh, only for an unbaked cut (must stay referenced or the cut mesh disappears)
local state = {} -- [MeshPart] = "queued" | "done" | "failed"
local queue = {}
local running = false

-- wall-fix: a mesh whose cut failed (e.g. EditableMesh memory budget full) is retried later, in the background,
-- so a chunk that could not be cut at start-up does not stay as a wall across the closet doorways for the session.
local RETRY_DELAYS = { 5, 10, 15, 20, 30, 30, 45, 60 }
local retryRound = {} -- [MeshPart] = how many background retry rounds were done

local function carveOne(mp, attempts, tag)
	local spec = mp:GetAttribute(Carve.ATTR)
	if type(spec) ~= "string" or spec == "" then state[mp] = nil; return end
	local list = Carve.decode(spec)
	if #list == 0 then state[mp] = "failed"; log("FAILED|%s|no holes in attribute", mp:GetFullName()); return end
	for attempt = 1, attempts do
		if not mp.Parent then state[mp] = nil; return end
		local ok, info, em = Carve.carveMesh(AssetService, mp, list, true)
		if ok == true then
			live[mp] = em -- nil when the cut was baked and its EditableMesh released
			state[mp] = "done"
			log("mesh ok|%s%s|%s", tag or "", mp:GetFullName(), tostring(info))
			return
		elseif ok == "untouched" then
			state[mp] = "done"
			log("untouched|%s", mp:GetFullName())
			return
		end
		log("FAILED|%sattempt %d|%s|%s", tag or "", attempt, mp:GetFullName(), tostring(info))
		if string.find(tostring(info), "not accessible", 1, true) then break end
		if attempt < attempts then task.wait(2 * attempt) end
	end
	state[mp] = "failed"
end

local retrying = false
local function scheduleRetries()
	if retrying then return end
	retrying = true
	task.spawn(function()
		while true do
			local pending = {}
			for mp, s in pairs(state) do
				if s == "failed" and mp.Parent and (retryRound[mp] or 0) < #RETRY_DELAYS then table.insert(pending, mp) end
			end
			if #pending == 0 then break end
			local round = math.huge
			for _, mp in ipairs(pending) do round = math.min(round, (retryRound[mp] or 0) + 1) end
			task.wait(RETRY_DELAYS[round])
			while running do task.wait(0.5) end
			for _, mp in ipairs(pending) do
				if state[mp] == "failed" and mp.Parent then
					retryRound[mp] = (retryRound[mp] or 0) + 1
					state[mp] = "queued"
					local ok, err = pcall(carveOne, mp, 1, "retry " .. retryRound[mp] .. "|")
					if not ok then state[mp] = "failed"; log("FAILED|%s|error %s", mp:GetFullName(), (string.gsub(tostring(err), "\n", " / "))) end
					task.wait(0.5)
				end
			end
			local nOk, nFail = 0, 0
			for _, s in pairs(state) do
				if s == "done" then nOk += 1 elseif s == "failed" then nFail += 1 end
			end
			log("retry done|ok %d|failed %d", nOk, nFail)
		end
		retrying = false
	end)
end

local function pump()
	if running then return end
	running = true
	task.spawn(function()
		while #queue > 0 do
			local mp = table.remove(queue, 1)
			local ok, err = pcall(carveOne, mp, 3)
			if not ok then state[mp] = "failed"; log("FAILED|%s|error %s", mp:GetFullName(), (string.gsub(tostring(err), "\n", " / "))) end
			task.wait()
		end
		running = false
		local nOk, nFail = 0, 0
		for _, s in pairs(state) do
			if s == "done" then nOk += 1 elseif s == "failed" then nFail += 1 end
		end
		log("done|ok %d|failed %d", nOk, nFail)
		if nFail > 0 then scheduleRetries() end
	end)
end

local function add(inst)
	if not inst:IsA("MeshPart") or state[inst] then return end
	state[inst] = "queued"
	table.insert(queue, inst)
	inst.AncestryChanged:Connect(function(_, parent)
		if parent == nil then live[inst] = nil; state[inst] = nil end
	end)
	pump()
end

CollectionService:GetInstanceAddedSignal(Carve.TAG):Connect(add)
for _, inst in ipairs(CollectionService:GetTagged(Carve.TAG)) do add(inst) end
log("ready|%d tagged mesh(es) present", #CollectionService:GetTagged(Carve.TAG))
