--!strict
-- Front-door opening, world studs (between the door jamb colliders at X ~141.5..142.06 and X ~144.34..144.87)
local EXIT_OPEN_X0 = 142.08
local EXIT_OPEN_X1 = 144.32
local EXIT_ZONE = { x0 = 141.0, x1 = 145.4, y0 = 0.1, y1 = 5.05, z0 = 52.9, z1 = 55.0 }

local function worldBox(p)
	local cf = p.CFrame
	local s = p.Size
	local rv, uv, lv = cf.RightVector, cf.UpVector, cf.LookVector
	local hx = (math.abs(rv.X) * s.X + math.abs(uv.X) * s.Y + math.abs(lv.X) * s.Z) / 2
	local hy = (math.abs(rv.Y) * s.X + math.abs(uv.Y) * s.Y + math.abs(lv.Y) * s.Z) / 2
	local hz = (math.abs(rv.Z) * s.X + math.abs(uv.Z) * s.Y + math.abs(lv.Z) * s.Z) / 2
	local c = cf.Position
	return c.X - hx, c.X + hx, c.Y - hy, c.Y + hy, c.Z - hz, c.Z + hz
end

local function inExitZone(p)
	local x0, x1, y0, y1, z0, z1 = worldBox(p)
	local z = EXIT_ZONE
	return x1 > z.x0 and x0 < z.x1 and y1 > z.y0 and y0 < z.y1 and z1 > z.z0 and z0 < z.z1
end

-- Cut the doorway out of a big axis-aligned collision slab: keep a left and a right piece, switch the original off.
local function splitSlabAroundOpening(p)
	local x0, x1, y0, y1, z0, z1 = worldBox(p)
	local cf = p.CFrame
	local size = p.Size
	local c = cf.Position
	local function piece(a, b, name)
		if b - a < 0.05 then
			return
		end
		local n = p:Clone()
		n.Name = name
		-- A long slab may run along local Z after a quarter turn.
		n.Size = if math.abs(cf.RightVector.X) > 0.999
			then Vector3.new(b - a, size.Y, size.Z)
			else Vector3.new(size.X, size.Y, b - a)
		n.CFrame = cf.Rotation + Vector3.new((a + b) / 2, c.Y, c.Z)
		n.CanCollide = true
		n:SetAttribute("RACExitPiece", true)
		n.Parent = p.Parent
	end
	piece(x0, math.min(EXIT_OPEN_X0, x1), "RACExitWallLeft")
	piece(math.max(EXIT_OPEN_X1, x0), x1, "RACExitWallRight")
	p.CanCollide = false
	p:SetAttribute("RACExitOpened", true)
end

local function openFrontDoorway(Workspace)
	local tour = Workspace:FindFirstChild("RAC_Tour")
	local col = tour and tour:FindFirstChild("_Collision")
	if not col then
		warn("[JayInventory] RAC exit: RAC_Tour._Collision not found; doorway colliders left as they were")
		return 0, 0
	end
	local split, disabled = 0, 0
	for _, p in ipairs(col:GetChildren()) do
		if p:IsA("BasePart") and p.CanCollide and not p:GetAttribute("RACExitPiece") and inExitZone(p) then
			local x0, x1 = worldBox(p)
			local axisAligned = math.abs(p.CFrame.RightVector.X) > 0.999 or math.abs(p.CFrame.RightVector.Z) > 0.999
			if (x1 - x0) > 8 and axisAligned and x0 < EXIT_OPEN_X0 and x1 > EXIT_OPEN_X1 then
				-- wall-wide slab: cut only the doorway out of it
				splitSlabAroundOpening(p)
				split += 1
			else
				local cx = (x0 + x1) / 2
				if cx > EXIT_OPEN_X0 and cx < EXIT_OPEN_X1 and (x1 - x0) < 4 then
					-- door leaf collider inside the opening
					p.CanCollide = false
					p:SetAttribute("RACExitOpened", true)
					disabled += 1
				end
			end
		end
	end
	-- also let the player through any exit door leaf that is itself collidable
	local ga = Workspace:FindFirstChild("GameAdditions")
	local exitDoor = ga and ga:FindFirstChild("ExitDoor")
	if exitDoor then
		for _, d in ipairs(exitDoor:GetDescendants()) do
			if d:IsA("BasePart") and d.CanCollide and string.find(string.lower(d.Name), "door", 1, true) then
				d.CanCollide = false
				d.Transparency = math.max(d.Transparency, 0.7)
			end
		end
	end
	return split, disabled
end

return openFrontDoorway
