-- RacNoJump/GymJumpZone (ModuleScript): the gym-only jump zone and the "may this player jump" rule.
-- Required by RacNoJump/init.server.lua (server) and RacNoJump/RacNoJumpClient.server.lua (client).
-- Pure data + functions, no side effects.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Zone = {}

Zone.ATTRIBUTE = "RacGymJump" -- set on the Player by the server: true while jumping is allowed
Zone.GYM_JUMP_POWER = 50 -- StarterPlayer.CharacterJumpPower default (place file)

-- ==== ZONE BOXES (edit here) =====================================================
-- Each box: inside when min.X <= x <= max.X, min.Y <= y <= max.Y, min.Z <= z <= max.Z.
-- Positions are HumanoidRootPart positions (root sits about 3 studs above the feet).
-- Derived from the runtime census (Workspace.RAC_Tour._Collision, gym_floors mesh, racbleacher*):
--   west wall inner face X -23.02, east wall inner face X 79.97,
--   south wall inner face Z 50.38 (west part) / 51.96 (east part), north wall inner face Z 129.90,
--   gym floor top Y 0.
-- Y max 30 = floor + 30 (was 25, then 40; 30 clears the highest root apex ~25.4 and stays under the roof underside ~30.9). Floor 2 begins at Y 12.27 and the overlook walkway is above the
-- north wall (Z >= 129.4), both outside these X/Z bounds or handled by the exclusions below.
Zone.ZONES = {
	{ name = "VolleyballGym", min = Vector3.new(-23.02, 0.0, 50.38), max = Vector3.new(79.97, 30.0, 129.90) },
}

-- Exclusion boxes: inside one of these, jumping stays locked even if inside a zone.
-- Built-in side bleachers (racbleacher*, tops up to Y ~9) and the RacGymProps folded bleachers
-- (tops Y 3.4..3.54). Excluded only above floor + 3, so walking on the floor beside them is unaffected.
Zone.EXCLUDE_ABOVE_Y = 3.0
Zone.EXCLUSIONS = {
	{ name = "Bleachers_West_South", min = Vector3.new(-27.67, 0, 53.54), max = Vector3.new(-6.20, 25, 90.05) },
	{ name = "Bleachers_West_North", min = Vector3.new(-27.67, 0, 89.03), max = Vector3.new(-8.13, 25, 125.46) },
	{ name = "Bleachers_East_South", min = Vector3.new(64.70, 0, 57.71), max = Vector3.new(84.12, 25, 94.10) },
	{ name = "Bleachers_East_North", min = Vector3.new(62.89, 0, 93.14), max = Vector3.new(82.14, 25, 129.49) },
	{ name = "FoldedBleachers_MidWest", min = Vector3.new(-18.0, 0, 51.28), max = Vector3.new(-10.0, 25, 52.55) },
	{ name = "FoldedBleachers_South_A", min = Vector3.new(29.5, 0, 51.28), max = Vector3.new(37.5, 25, 52.55) },
	{ name = "FoldedBleachers_South_B", min = Vector3.new(38.5, 0, 51.28), max = Vector3.new(46.5, 25, 52.55) },
	{ name = "FoldedBleachers_NorthWest", min = Vector3.new(9.0, 0, 128.45), max = Vector3.new(17.0, 25, 129.75) },
	{ name = "FoldedBleachers_North", min = Vector3.new(46.0, 0, 128.45), max = Vector3.new(54.0, 25, 129.75) },
	-- Floor 2 slab reaches Z 57.74 on the west side of the gym (X < -23.5); belt and braces.
	{ name = "Floor2_WestEdge", min = Vector3.new(-30.0, 11.0, 40.0), max = Vector3.new(-23.5, 25, 60.0) },
}
-- ================================================================================

local function inBox(p: Vector3, b): boolean
	return p.X >= b.min.X and p.X <= b.max.X
		and p.Y >= b.min.Y and p.Y <= b.max.Y
		and p.Z >= b.min.Z and p.Z <= b.max.Z
end

-- Returns true if the position is inside a gym jump zone and not in an exclusion.
function Zone.inZone(p: Vector3): boolean
	local inside = false
	for _, b in ipairs(Zone.ZONES) do
		if inBox(p, b) then
			inside = true
			break
		end
	end
	if not inside then
		return false
	end
	if p.Y > Zone.EXCLUDE_ABOVE_Y then
		for _, b in ipairs(Zone.EXCLUSIONS) do
			if inBox(p, b) then
				return false
			end
		end
	end
	return true
end

-- Other systems that lock movement. Each wins over the gym zone.
--   RacIntro:        player attribute RacIntroDone ~= true while the intro holds the player
--   DanCarry:        player attribute DanControlsLocked, character MonsterCaptured / DanCaptured,
--                    Humanoid.PlatformStand, HumanoidRootPart.Anchored
--   RacKyle eat:     HumanoidRootPart.Anchored, WalkSpeed 0
--   RacKyle room:    no signal; the room is far outside the gym, and the generic WalkSpeed 0 rule applies
--   Basement scares: client-side freeze sets WalkSpeed 0 (no attribute)
--   generic:         WalkSpeed 0, PlatformStand, seated, anchored root, dead
function Zone.lockReason(plr: Player, char: Model?, hum: Humanoid?, hrp: BasePart?): string?
	if ReplicatedStorage:GetAttribute("RacGameStarted") ~= true and plr:GetAttribute("RacIntroDone") ~= true then
		return "intro"
	end
	if plr:GetAttribute("RacIntroDone") == false then
		return "intro"
	end
	if plr:GetAttribute("DanControlsLocked") == true then
		return "DanCarry"
	end
	if char then
		if char:GetAttribute("MonsterCaptured") == true or char:GetAttribute("DanCaptured") == true then
			return "captured"
		end
	end
	if hum then
		if hum.Health <= 0 then
			return "dead"
		end
		if hum.WalkSpeed <= 0 then
			return "WalkSpeed0"
		end
		if hum.PlatformStand or hum.Sit or hum.SeatPart then
			return "platformstand/seated"
		end
	end
	if hrp and hrp.Anchored then
		return "anchored"
	end
	return nil
end

function Zone.describe(): string
	local parts = {}
	for _, b in ipairs(Zone.ZONES) do
		table.insert(parts, ("%s X %.2f..%.2f Y %.2f..%.2f Z %.2f..%.2f"):format(b.name, b.min.X, b.max.X, b.min.Y, b.max.Y, b.min.Z, b.max.Z))
	end
	return table.concat(parts, "; ") .. (" | exclusions %d above Y %.1f"):format(#Zone.EXCLUSIONS, Zone.EXCLUDE_ABOVE_Y)
end

return Zone
