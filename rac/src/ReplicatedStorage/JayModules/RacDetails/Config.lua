-- RacDetails/Config: every floor-1 prop, where it goes, and how to turn it off.
--
-- HOW TO EDIT
--   * Everything off:   Enabled = false
--   * One prop off:     add  enabled = false  to its line
--   * Move a prop:      change at = { X, Z }  (studs; +X is LEFT on Gabe's floor plan, +Z is UP the page)
--   * wall = "+X"/"-X"/"+Z"/"-Z": which way to look from 'at' for the wall it sits against.
--     The script finds the real wall, faces the prop away from it, and slides along the wall
--     (Config.Slides) if the first spot is blocked. No wall = free-standing at 'at' (yaw in degrees).
--   * alignTo = "-Z": a free prop turns to match the wall found in that direction (used in the
--     slightly rotated RAC Gym).
--   * collide = false makes every part of that prop walk-through.
-- Props that cannot be placed safely are skipped, never forced. See the Output window or the
-- "Skipped" attribute on Workspace.RacDetails for the reason.

local C = {}

C.Enabled = true
C.FolderName = "RacDetails"
C.StartDelay = 2 -- seconds before waiting for the structural pass
C.ReadyAttribute = "RacFloor1Ready" -- workspace attribute set by RacFloor1 when its build is done
C.ReadyTimeout = 30 -- seconds to wait for it before building anyway

C.FloorY = -0.11 -- floor 1 walk surface
C.FloorTolerance = 3.2 -- QA2: real RAC_Tour floors sit at Y 1.4..2.6 (was 1.2, which rejected them); floor 2 is higher
C.ProbeHeight = 4
C.WallProbeY = 3 -- height of the ray that finds walls
C.WallReach = 12
C.WallGap = 0.05
C.WallTolerance = 0.45
C.DoorClearance = 4 -- studs kept clear around any door / stair part
C.PathClearance = 6 -- studs of open floor required in front of solid props
C.Slides = { 0, 1.5, -1.5, 3, -3, 5, -5, 6.5, -6.5, 8, -8, 10, -10, 12, -12 } -- QA2: slide further along the wall past existing furniture
C.FreeJitter = { { 0, 0 }, { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 }, { 2, 0 }, { -2, 0 }, { 0, 2 }, { 0, -2 }, { 3, 0 }, { -3, 0 }, { 0, 3 }, { 0, -3 } } -- QA2
C.AvoidNames = { "door", "stair", "step", "ladder", "escalator", "elevator", "entry", "gate", "racf1entry" }
C.DoorDecalWait = 20 -- seconds after building before looking for the locker-room door panels
C.FlatKinds = { "LynnPennant", "LynnScheduleBoard", "LynnExtinguisher", "LynnBallRack", "DoorDecalPanel", "MasonFlag", "CameraDome", "GreenScoreboard", "ExitSign", "Sign", "Banner", "AED", "Clock", "Bulletin", "Whiteboard", "RotationBoard", "Mirror", "Hairdryer", "WallPad", "USFlag", "Scoreboard", "SoapDispenser" , "GymDoorDressing" }

-- The atmosphere worker already adds a vending glow light and scoreboard lights, so the props here
-- only glow faintly through their own surfaces. Set VendingLight > 0 for an extra PointLight.
C.Glow = { Flicker = true, VendingLight = 0, ScoreboardBrightness = 0.35 }

local G, Y = "#005239", "#FFC733"

-- REAL rosters, copied exactly from gomason.com on 2026-12-16 (edit here when the roster changes).
-- Men:   2027 Men's Volleyball Roster   https://gomason.com/sports/mens-volleyball/roster
-- Women: 2026 Women's Volleyball Roster https://gomason.com/sports/womens-volleyball/roster
--        (no 2027 women's roster exists yet; /roster/2027 redirects to the 2026 page)
-- Format: { jersey number, "Name" }. One locker per player; lockers are split into banks below.
local MEN_ROSTER = {
	{ 1, "Aidan Weltin" }, { 2, "Derrick Campbell" }, { 3, "Brady Ruth" }, { 4, "Robert Evangelista" }, { 5, "Sebastian Sanchez" },
	{ 6, "Aldis Kins" }, { 7, "Alexander Lillie" }, { 9, "Alex Venes" }, { 11, "Gabe Metcalf" }, { 12, "Michael Schofield" },
	{ 13, "Jackson Herbert" }, { 14, "Patrick Verdes" }, { 15, "Jack Lopez" }, { 17, "Derek Nagel" }, { 19, "Stef Kins" },
	{ 20, "Brodie Heshler" }, { 21, "Wyatt Berchtold" }, { 22, "David Hill" }, { 23, "Robby Nardoni" }, { 27, "Logan Jalosinski" },
}
local WOMEN_ROSTER = {
	{ 1, "Mia Hazelett" }, { 2, "Rylee Kinnell" }, { 4, "Caroline Rodriguez" }, { 5, "Kiera Hamilton" }, { 6, "McKenna Reynolds" },
	{ 8, "Chelsea Colter" }, { 9, "Avery Booker" }, { 10, "Jenna Hunt" }, { 11, "Nia Thompson" }, { 12, "Ava Cheney" },
	{ 13, "Camryn Weldon" }, { 14, "Morgan Inemer" }, { 15, "Gabriella Gelfound" }, { 16, "Ady Bollinger" }, { 17, "Jordan Lucas" },
	{ 18, "Autumn Martinez-Robinson" }, { 19, "Alexa Stutzman" }, { 20, "Meredith Brown" },
}
local function slice(t, a, b)
	local out = {}
	for i = a, math.min(b, #t) do
		table.insert(out, t[i])
	end
	return out
end

local MEN_SCHEDULE = "MASON MEN'S VOLLEYBALL\nSPRING 2027\n\nPRACTICE 6:00 AM\nRAC GYM\n\nFILM 2:00 PM\nLIFT 3:30 PM\n\nBE ON TIME"
local WOMEN_SCHEDULE = "MASON WOMEN'S VOLLEYBALL\nWEEKLY PLAN\n\nLIFT 5:45 AM - RAC\nPRACTICE 7:00 AM\nRAC GYM\n\nTREATMENT 1:00 PM\nATHLETIC RECOVERY"

C.Props = {
	--------------------------------------------------------------------
	-- Both volleyball locker rooms are the GameAdditions floors, side by side, entrances on the
	-- north wall (Z ~33) off the west-stairs corridor. On Gabe's plan +X is LEFT, so men's (more
	-- negative X) is on the RIGHT and women's is on the LEFT.
	--   Men's floor:   X -22.78..-11.50, Z 3.73..33.03, centre X -17.14
	--   Women's floor: X -11.05..-0.32,  Z 3.73..33.03, centre X -5.69
	-- Walk-in from the photos, north to south:
	--   vestibule (Z 28.4..33): slate/beige door, fridge facing you, jersey mural on your right (west wall)
	--   cubby aisle (Z 10.4..28.4): wood cubbies on both long walls, molten cart, bins, stool, banner
	--   south end (Z 3.7..10.4): two showers on the west wall, GM VOLLEYBALL on the east wall
	-- yaw 0 on a north door: local -Z points south, into the room.
	-- yaw 180 on the fridge: glass faces north, toward the door.
	--------------------------------------------------------------------
	-- rbSWAP: Men's VB Locker Room moved to +X (X -11.05..-0.27, Z 4..33), mirrored across X
	{ id = "MVB_DoorDecalPanel", enabled = false, kind = "DoorDecalPanel", room = "Mens VB Locker Room", at = { -5.69, 31.5 }, wall = "+Z", w = 3.2, h = 7.2 },
	{ id = "MVB_LockerEntry", kind = "LockerRoomDoor", room = "Mens VB Locker Room", at = { -6.37, 30.25 }, yaw = 270, w = 4.0, h = 7.0, wallT = 0.4, frameW = 0.25, lettersW = 4.0, lettersH = 0.62, hingeSide = "left", swing = "out", style = "mens", roomNumber = "1210", closed = true, hinged = true, lockerDoor = true, doorAttr = "RacMens", skipOverlap = true, ignoreDoorClearance = true, jitter = { { 0, 0 } } },
	{ id = "MVB_NutritionFridge", enabled = false, --[[ rb8: entrance kept blank (Gabe) ]] kind = "NutritionFridge", room = "Mens VB Locker Room", at = { -5.69, 29.0 }, yaw = 180, collide = false, skipOverlap = true, ignoreDoorClearance = true, jitter = { { 0, 0 } } },
	{ id = "MVB_JerseyMural", enabled = false, --[[ rb8: entrance kept blank (Gabe) ]] kind = "JerseyMural", room = "Mens VB Locker Room", at = { -3.2, 30.6 }, wall = "+X", w = 3.2, h = 6.4, y = 0.4, skipOverlap = true, ignoreDoorClearance = true },
	{ id = "MVB_GMTileLogo", kind = "GMTileLogo", room = "Mens VB Locker Room", at = { -8.5, 6.6 }, wall = "-X", w = 4.2, h = 3.6, y = 2.4, showTile = true, skipOverlap = true, jitter = { { 0, 0 } } },
	{ id = "MVB_AllAmericansBanner", enabled = false, --[[ rbMENSBOX: disabled ]] kind = "AllAmericansBanner", room = "Mens VB Locker Room", at = { -4.0, 11.3 }, yaw = 180, w = 2.0, h = 6.0, y = 1.0, skipOverlap = true, collide = false, jitter = { { 0, 0 } } },
	{ id = "MVB_MoltenBallCart", kind = "MoltenBallCart", room = "Mens VB Locker Room", at = { -3.6, 22.0 }, yaw = 270, l = 3.4, w = 2.2, h = 3.1, collide = false, skipOverlap = true, ignoreDoorClearance = true, jitter = { { 0, 0 } } },
	{ id = "MVB_BruteBin", kind = "BruteBin", room = "Mens VB Locker Room", at = { -1.58, 29.50 }, collide = false, skipOverlap = true, ignoreDoorClearance = true, jitter = { { 0, 0 } }, mvbMove = true }, -- rbSWAP: east north pocket of +X room
	{ id = "MVB_GreenBruteBin", kind = "GreenBruteBin", room = "Mens VB Locker Room", at = { -9.50, 4.72 }, collide = false, skipOverlap = true, jitter = { { 0, 0 } }, mvbMove = true }, -- rbSWAP: end room west side, scaled to 0.6 in init, flush to south wall Z 4.00
	{ id = "MVB_WoodStool", kind = "WoodStool", room = "Mens VB Locker Room", at = { -2.85, 29.50 }, collide = false, skipOverlap = true, ignoreDoorClearance = true, jitter = { { 0, 0 } }, mvbMove = true }, -- rbSWAP: west of MVB_BruteBin in east north pocket, clear of entry X -6.37
	{ id = "MVB_LaundryCart", kind = "LaundryCart", room = "Mens VB Locker Room", at = { -10.95, 7.4 }, wall = "-X", w = 2.4, h = 3.2, skipOverlap = true, jitter = { { 0, 0 } } },
	{ id = "MVB_Schedule", enabled = false, --[[ rb8: entrance kept blank (Gabe) ]] kind = "Sign", room = "Mens VB Locker Room", at = { -8.2, 31.0 }, wall = "+Z", w = 2.2, h = 2.8, y = 4.2, text = MEN_SCHEDULE, bg = "#0B3D2E", skipOverlap = true },
	{ id = "MVB_FloorShoes", kind = "FloorShoes", room = "Mens VB Locker Room", at = { -6.2, 18.2 }, yaw = -25, collide = false, skipOverlap = true, jitter = { { 0, 0 } } },

	--------------------------------------------------------------------
	-- rbSWAP: Women's VB Locker Room moved to -X (X -22.76..-11.48, Z 4..33).
	-- Beige keypad door, room 1224, code 70842.
	--------------------------------------------------------------------
	{ id = "WVB_DoorDecalPanel", enabled = false, kind = "DoorDecalPanel", room = "Womens VB Locker Room", at = { -17.14, 31.5 }, wall = "+Z", w = 3.2, h = 7.2 },
	{ id = "WVB_LockerEntry", kind = "LockerRoomDoor", room = "Womens VB Locker Room", at = { -13.05, 30.25 }, yaw = 90, w = 4.0, h = 7.0, wallT = 0.4, frameW = 0.25, hingeSide = "right", swing = "out", style = "womens", signText = "Women's\nLocker Room", roomNumber = "1224", closed = true, hinged = true, lockerDoor = true, doorAttr = "RacWomens", skipOverlap = true, ignoreDoorClearance = true, jitter = { { 0, 0 } } },
	{ id = "WVB_NutritionFridge", enabled = false, --[[ rb8: entrance kept blank (Gabe) ]] kind = "NutritionFridge", room = "Womens VB Locker Room", at = { -21.5, 30.3 }, yaw = 270, title = "THE MATT CROSON NUTRITION STATION", collide = false, skipOverlap = true, ignoreDoorClearance = true, jitter = { { 0, 0 } } },
	{ id = "WVB_JerseyMural", enabled = false, --[[ rb8: entrance kept blank (Gabe) ]] kind = "JerseyMural", room = "Womens VB Locker Room", at = { -18.6, 31.0 }, wall = "+Z", w = 3.2, h = 6.4, y = 0.4, skipOverlap = true, ignoreDoorClearance = true },
	{ id = "WVB_GMTileLogo", kind = "GMTileLogo", room = "Womens VB Locker Room", at = { -16.45, 4.6 }, wall = "-Z", slides = { 0 }, w = 4.2, h = 3.6, y = 2.4, showTile = true, skipOverlap = true, jitter = { { 0, 0 } } }, -- rbSWAP: end room back wall (Z 4.00), between west shelves and WVB_GreenBruteBin (-13.00)
	{ id = "WVB_AllAmericansBanner", kind = "AllAmericansBanner", room = "Womens VB Locker Room", at = { -15.38, 7.4 }, yaw = 90, w = 2.0, h = 6.0, y = 1.0, skipOverlap = true, collide = false, jitter = { { 0, 0 } } }, -- rbSWAP: hangs on east shower west face in -X room, facing -X
	{ id = "WVB_MoltenBallCart", enabled = false, worker4 = true, kind = "MoltenBallCart", room = "Womens VB Locker Room", at = { -20.1, 22.5 }, yaw = 90, l = 3.4, w = 2.2, h = 3.1, collide = false, skipOverlap = true, jitter = { { 0, 0 } } },
	{ id = "WVB_BruteBin", kind = "BruteBin", room = "Womens VB Locker Room", at = { -20.06, 16.2 }, collide = false, skipOverlap = true, jitter = { { 0, 0 } } },
	{ id = "WVB_GreenBruteBin", kind = "GreenBruteBin", room = "Womens VB Locker Room", at = { -13.00, 4.72 }, collide = false, skipOverlap = true, jitter = { { 0, 0 } } },
	{ id = "WVB_WoodStool", kind = "WoodStool", room = "Womens VB Locker Room", at = { -20.64, 19.0 }, collide = false, skipOverlap = true, jitter = { { 0, 0 } } }, -- rbSWAP: against west bank front in -X room
	{ id = "WVB_LaundryCart", kind = "LaundryCart", room = "Womens VB Locker Room", at = { -12.90, 18.5 }, yaw = 90, w = 2.4, h = 3.2, skipOverlap = true, jitter = { { 0, 0 } } }, -- rbSWAP: back flush on east bank front in -X room
	{ id = "WVB_Schedule", enabled = false, --[[ rb8: entrance kept blank (Gabe) ]] kind = "Sign", room = "Womens VB Locker Room", at = { -22.5, 30.5 }, wall = "-X", w = 2.2, h = 2.8, y = 4.2, text = WOMEN_SCHEDULE, bg = "#0B3D2E", skipOverlap = true },
	{ id = "WVB_FloorShoes", kind = "FloorShoes", room = "Womens VB Locker Room", at = { -16.66, 18.2 }, yaw = 25, collide = false, skipOverlap = true, jitter = { { 0, 0 } } },
	{ id = "WVB_HallBins", enabled = false, worker4 = true, kind = "Bins", room = "Womens VB Locker Room", at = { -3.4, 35.4 }, yaw = 180, collide = false, skipOverlap = true, jitter = { { 0, 0 } } },

	-- Men's Restroom (South), lower: message on the mirror
	{ id = "Restroom_MirrorMessage", kind = "Mirror", room = "Mens Restroom South", at = { 72, 24 }, wall = "+X", w = 5, h = 3.2, y = 5.2, text = "IT'S BEEN\n20 HOURS\nWHY ARE YOU STILL HERE" },
	{ id = "Recovery_WetFloor", kind = "WetFloor", room = "Athletic Recovery", at = { 48, -4 }, wall = "+Z", collide = false },
	{ id = "Recovery_Puddle", kind = "Puddle", room = "Athletic Recovery", at = { 45, -5.5 }, size = 3 },

	--------------------------------------------------------------------
	-- RAC Gym volleyball court, matched to Gabe's photos (gym straightened by RacFloor1)
	--------------------------------------------------------------------
	{ id = "Gym_VBCourt", kind = "VBCourt", room = "RAC Gym", at = { 28, 91 }, alignTo = "-Z", length = 60, width = 30, basketball = false, bbLength = 84, bbWidth = 46, collide = false }, -- rbNOBB: basketball lines off (Gabe)
	{ id = "Gym_VolleyballNet", kind = "VBNetPhoto", room = "RAC Gym", at = { 28, 91 }, alignTo = "-Z", yaw = 90, courtWidth = 30 }, -- QA3: turned 90 deg so the net crosses the court short axis
	{ id = "Gym_RefStand", kind = "RefStand", room = "RAC Gym", at = { 47, 91 }, alignTo = "-Z", yaw = 0 }, -- QA3: stays at the +X post of the rotated net, turned to face it
	{ id = "Gym_BallCart1", kind = "BallCart", room = "RAC Gym", at = { 50, 76 }, alignTo = "-Z" },
	{ id = "Gym_BallCart2", kind = "BallCart", room = "RAC Gym", at = { 50, 106 }, alignTo = "-Z" },
	{ id = "Gym_ScorerTable", kind = "ScorerTable", room = "RAC Gym", at = { 51, 91 }, alignTo = "-Z", yaw = -90, w = 8 },
	{ id = "Gym_TeamBench_Home", kind = "TeamBench", room = "RAC Gym", at = { 50, 82 }, alignTo = "-Z", yaw = -90, w = 10, text = "MASON - HOME" },
	{ id = "Gym_TeamBench_Away", kind = "TeamBench", room = "RAC Gym", at = { 50, 100 }, alignTo = "-Z", yaw = -90, w = 10, text = "VISITORS" },
	{ id = "Gym_MoltenBall1", kind = "MoltenBall", room = "RAC Gym", at = { 46.0, 71.5 }, collide = false, jitter = { { 0, 0 } } }, -- rbBALLS: moved off the main court (was 20, 80) for the crate maze; east sideline beside the scorer side
	{ id = "Gym_MoltenBall2", kind = "MoltenBall", room = "RAC Gym", at = { 23.0, 56.8 }, collide = false, jitter = { { 0, 0 } } }, -- rbBALLS: moved off the main court (was 38, 104) for the crate maze; south sideline
	{ id = "Gym_MoltenBall3", kind = "MoltenBall", room = "RAC Gym", at = { -1.0, 48.9 }, collide = false, jitter = { { 0, 0 } } }, -- rbBALLS2: moved from (8, 112) (inside the obby area) to the south wall, west of the south stair entry
	-- Bleachers along the west long wall (left on the plan = +X)
	-- Wall pads on the lower walls
	{ id = "Gym_Pad_E1", kind = "WallPad", room = "RAC Gym", at = { -14, 67 }, wall = "-X", reach = 20, w = 16, collide = false, skipIfStructuralPads = true, slides = { 0, 1, -1, 2, -2, 3, -3 }, wallProbeY = 15, lift = 12.6, fix = true }, -- rb43: east bleachers cover the lower east wall; mounted above them (Y 12.8..18.8), Z 59..75
	{ id = "Gym_Pad_E2", kind = "WallPad", room = "RAC Gym", at = { -14, 88 }, wall = "-X", reach = 20, w = 16, h = 5, collide = false, skipIfStructuralPads = true, slides = { 0, 1, -1, 2, -2 }, wallProbeY = 15, lift = 9.3, fix = true }, -- rb43: mounted above the bleachers but below the windows scoreboard (Y 9.5..14.5), Z 80..96
	{ id = "Gym_Pad_E3", kind = "WallPad", room = "RAC Gym", at = { -14, 115 }, wall = "-X", reach = 20, w = 16, collide = false, skipIfStructuralPads = true, slides = { 0, 1, -1, 2, -2, 3, -3 }, wallProbeY = 15, lift = 11.0, fix = true, logOverlaps = true, rb48Fallback = true }, -- rb55: lift 12.6 -> 11.0 so the pad top (~19.6) clears the RAC_Tour ledge collision at Y 20.42..20.87, Z 115.6..125.8; +2 lift fallback removed (it pushed the pad into that ledge) -- rb48: log overlap-box parts; fallback +-4/+-8 along the wall and lift +2 -- rb43: mounted above the bleachers (Y 12.8..18.8), Z 107..123
	{ id = "Gym_Pad_S1", kind = "WallPad", room = "RAC Gym", at = { 60, 54 }, wall = "-Z", reach = 20, w = 16, collide = false, skipIfStructuralPads = true },
	{ id = "Gym_Pad_S2", kind = "WallPad", room = "RAC Gym", at = { 5, 54 }, wall = "-Z", reach = 20, w = 16, collide = false, skipIfStructuralPads = true },
	{ id = "Gym_Pad_N1", kind = "WallPad", room = "RAC Gym", at = { 60, 130 }, wall = "+Z", reach = 20, w = 16, collide = false, skipIfStructuralPads = true },
	{ id = "Gym_Pad_N2", kind = "WallPad", room = "RAC Gym", at = { 0, 128 }, wall = "+Z", reach = 20, w = 16, collide = false, skipIfStructuralPads = true },
	{ id = "Gym_Bins1", kind = "Bins", room = "RAC Gym", at = { -18, 62 }, skipOverlap = true, wall = "-X", reach = 20 },
	{ id = "Gym_Bins2", kind = "Bins", room = "RAC Gym", at = { -18, 122 }, skipOverlap = true, wall = "-X", reach = 20 },
	{ id = "Gym_Camera1", kind = "CameraDome", room = "RAC Gym", at = { -20, 80 }, wall = "-X", reach = 20, y = 9 },
	{ id = "Gym_Camera2", kind = "CameraDome", room = "RAC Gym", at = { 76, 92 }, wall = "+X", reach = 20, y = 11 },
	-- Banners and flag, hung high on the end walls
	{ id = "Gym_Banner_NCAA_WVB", kind = "Banner", room = "RAC Gym", at = { 45, 130 }, wall = "+Z", reach = 20, y = 20, bg = "#F2F0E6", fg = "#1F3F3A", title = "NCAA WOMEN'S VOLLEYBALL", sub = "1999  2001  2002" },
	{ id = "Gym_Banner_CAA_WVB", kind = "Banner", room = "RAC Gym", at = { 36, 130 }, wall = "+Z", reach = 20, y = 20, bg = "#F2F0E6", fg = "#1F3F3A", title = "CAA WOMEN'S VOLLEYBALL", sub = "CHAMPIONS" },
	{ id = "Gym_Banner_CAA_WR", kind = "Banner", room = "RAC Gym", at = { 71, 129 }, wall = "+Z", reach = 20, y = 24.6, slides = { 0, 2.5, -2.5, 5, -88, -42.5 }, wallProbeY = 15, fix = true, rb48Fallback = true, bg = "#F2F0E6", fg = "#1F3F3A", title = "CAA WRESTLING", sub = "CHAMPIONS" }, -- caawr1: was at X 28.5 (skipped: wall not continuous at -3.0,29.0). Candidates in order, X = 71 + slide: 71, 73.5, 68.5, 76 (east end of the north wall, clear of the other banners, the scoreboard and the hoop supports), -17 (west end), 28.5 (original spot, last). Probe at Y 15 clears the pocket crate stack (top ~8.8). fix + rb48Fallback log placed/won/skipped.
	{ id = "Gym_Banner_EIVA_MVB", kind = "Banner", room = "RAC Gym", at = { 21.5, 129 }, wall = "+Z", reach = 20, y = 24.6, slides = { 0 }, wallProbeY = 8, bg = "#F2F0E6", fg = "#1F3F3A", title = "EIVA MEN'S VOLLEYBALL", sub = "CHAMPIONS" },
	{ id = "Gym_Banner_A10", kind = "Banner", room = "RAC Gym", at = { 60, 54 }, wall = "-Z", reach = 20, y = 20, w = 7, h = 4, title = "A-10", sub = "ATLANTIC 10 CONFERENCE" },
	{ id = "Gym_Banner_EIVAFlag", kind = "Banner", room = "RAC Gym", at = { 50, 54 }, wall = "-Z", reach = 20, y = 20, w = 8, h = 4, bg = "#FFFFFF", fg = "#1F3F8F", title = "EIVA", sub = "EASTERN INTERCOLLEGIATE VOLLEYBALL" },
	{ id = "Gym_Banner_Acosta", kind = "Banner", room = "RAC Gym", at = { 15.5, 130.6 }, wall = "+Z", reach = 20, y = 12, slides = { 0 }, w = 5, h = 8, wallProbeY = 15, fix = true, allowOpening = true, ignoreNoCollide = true, skipOverlap = true, rb48Fallback = false, bg = G, fg = Y, title = "8", sub = "UVALDO ACOSTA\n1985-1988" }, -- rb43: X -20 probe started inside the bleacher; y 16.3 keeps the top under the Y 20.66 wall step
	{ id = "Gym_USFlag", kind = "USFlag", room = "RAC Gym", at = { 5, 126 }, wall = "+Z", reach = 20, y = 19, fix = true }, -- rb43: Z 130 was inside the north wall collider; y 19 keeps the top under the Y 22.16 ledge
	-- Green HOME / GUEST / PERIOD scoreboards: end wall and above the viewing windows
	{ id = "Gym_Scoreboard_End", kind = "Scoreboard", room = "RAC Gym", at = { 28, 54 }, wall = "-Z", reach = 20, y = 14, w = 12, h = 4 }, -- rb60b: ref 5dcb06e1 shows a black scoreboard with amber text; was GreenScoreboard
	{ id = "Gym_Scoreboard_Windows", kind = "Scoreboard", room = "RAC Gym", at = { -20, 91 }, wall = "-X", reach = 20, y = 17, w = 12, h = 4 }, -- rb60b: black body + amber text like the ref; was GreenScoreboard
	{ id = "Gym_ExitSign1", kind = "ExitSign", room = "RAC Gym", at = { -20, 70 }, wall = "-X", reach = 20, y = 9.5 },
	{ id = "Gym_ExitSign2", kind = "ExitSign", room = "RAC Gym", at = { 40, 54 }, wall = "-Z", reach = 20, y = 9.5 },
	-- Ceiling: retractable hoops, speaker clusters, rolled-up divider curtain
	{ id = "Gym_Hoop_N", kind = "HangingHoop", room = "RAC Gym", at = { 28, 126 }, wall = "+Z", reach = 20, y = 15, skipOverlap = true },
	{ id = "Gym_Hoop_S", kind = "HangingHoop", room = "RAC Gym", at = { 28, 56 }, wall = "-Z", reach = 20, y = 15, yaw = 180, skipOverlap = true },
	{ id = "Gym_Hoop_Side1", kind = "HangingHoop", room = "RAC Gym", at = { -18, 80 }, wall = "-X", reach = 20, y = 15, skipOverlap = true },
	{ id = "Gym_Hoop_Side2", kind = "HangingHoop", room = "RAC Gym", at = { -18, 104 }, wall = "-X", reach = 20, y = 15, skipOverlap = true },
	{ id = "Gym_Speakers1", kind = "Speakers", room = "RAC Gym", at = { 10, 80 }, y = 24, skipOverlap = true, collide = false },
	{ id = "Gym_Speakers2", kind = "Speakers", room = "RAC Gym", at = { 45, 104 }, y = 24, skipOverlap = true, collide = false },
	{ id = "Gym_RolledCurtain", kind = "RolledCurtain", room = "RAC Gym", at = { 28, 91 }, alignTo = "-Z", w = 70, y = 23, skipOverlap = true, collide = false },
	-- Glass double doors: dress the padding around the gym's south doors (structural owns the doors)
	{ id = "Gym_DoorDressing_S1", kind = "GymDoorDressing", room = "RAC Gym", at = { 13.97, 53 }, wall = "-Z", reach = 20, w = 7, skipOverlap = true, ignoreDoorClearance = true, collide = false, slides = { 0 }, wallProbeY = 9.5, allowOpening = true, modelName = "Gym_SouthDressing_S1" }, -- rbGYMPHOTO: centred on RacGym_SouthToStairs X 13.97; probe above the 8-stud opening
	{ id = "Gym_HallSign", kind = "Sign", room = "RAC Gym Hallway", at = { 40, 47.5 }, wall = "+Z", w = 6, h = 1.6, y = 7.5, text = "RAC GYM - HOME OF MASON VOLLEYBALL" },

	--------------------------------------------------------------------
	-- Lobby / front desk (west wall of the building is at about X 154.7)
	-- The AED, trophy case and equipment checkout are built by the Rooms worker (Workspace.RacRooms),
	-- so they are not repeated here.
	--------------------------------------------------------------------
	{ id = "Lobby_WelcomeBanner", kind = "Sign", room = "Front Desk", at = { 150, 50 }, wall = "+Z", w = 14, h = 2.6, y = 8.5, text = "GEORGE MASON UNIVERSITY\nRECREATION & ATHLETIC COMPLEX", bg = G, fg = Y },
	{ id = "Lobby_HoursSign", kind = "Sign", room = "Front Desk", at = { 139.5, 50 }, wall = "+Z", w = 3, h = 4, y = 5.5, text = "CHANGED HOURS\n\nAREA CLOSED\nuntil further notice\n\n- RAC Mgmt", bg = "#FFFFFF", fg = "#B00000", trim = "#B00000" },
	{ id = "Lobby_LostFound", kind = "LostFound", room = "Front Desk", at = { 152, 50 }, wall = "+X" },
	{ id = "Lobby_Clock", kind = "Clock", room = "Front Desk", at = { 152, 44 }, wall = "+X", y = 8 },
	{ id = "Lobby_GymBag1", kind = "GymBag", room = "Front Desk", at = { 152.5, 37.5 }, yaw = 15, color = "#1F1F1F", collide = false },
	{ id = "Lobby_GymBag2", kind = "GymBag", room = "Front Desk", at = { 151.5, 34.5 }, yaw = -30, color = G, collide = false },
	{ id = "Lobby_BulletinBoard", kind = "Bulletin", room = "Front Desk", at = { 112, 15.5 }, wall = "-X", w = 5, h = 3.5, y = 5,
		flyers = {
			{ text = "INTRAMURAL\nVOLLEYBALL\nSIGN UPS", bg = Y, fg = G, x = -1.6, y = 0.7, w = 1.3, h = 1.5, r = -4 },
			{ text = "SUNRISE YOGA\n6 AM\nRAC 2", bg = "#D6EAF8", x = -1.5, y = -0.9, w = 1.3, h = 1.2, r = 3 },
			{ photo = true, title = "MISSING", text = "HAVE YOU SEEN THIS ATHLETE?\nLast seen: RAC floor 1\nworking his 20th hour", x = 0.1, y = 0.05, w = 1.7, h = 2.7, r = 1 },
			{ text = "LOST:\nAIRPODS\nreward", bg = "#FFFFFF", x = 1.7, y = 0.9, w = 1.1, h = 1.0, r = 6 },
			{ text = "MASON VB\nHOME MATCH\nFRI 7PM", bg = G, fg = Y, x = 1.7, y = -0.6, w = 1.2, h = 1.4, r = -3 },
		} },
	{ id = "Lobby_Wayfinding", kind = "Sign", room = "RAC Gym Hallway 2", at = { 100, 36 }, wall = "-Z", w = 7, h = 1.8, y = 7, text = "<- LOCKER ROOMS   RAC GYM ^   LINN GYM v" },

	--------------------------------------------------------------------
	-- Lower Fitness + Weight Rooms
	--------------------------------------------------------------------
	{ id = "Fitness_RubberFloor", kind = "RubberFloor", room = "Lower Fitness", at = { 135, 2 }, w = 50, l = 50, collide = false },
	{ id = "Fitness_Treadmill1", enabled = false, --[[ rbTREAD: removed front lobby treadmill (Gabe) ]] kind = "Treadmill", room = "Lower Fitness", at = { 151, 25 }, wall = "+X" },
	{ id = "Fitness_SpilledBottle", kind = "WaterBottle", room = "Lower Fitness", at = { 149, 14 }, yaw = 35, collide = false },
	{ id = "Weights_Cubbies", kind = "Cubbies", room = "Weight Room 1", at = { 153, -6 }, wall = "+X", w = 7 },
	{ id = "Weights_WaterStation", kind = "WaterStation", room = "Weight Room 1", at = { 153, -15.5 }, wall = "+X" },
	{ id = "Weights_HammerRow", kind = "Machine", room = "Weight Room 1", at = { 146, -22 }, wall = "-Z", style = "plate", label = "ISO-LATERAL ROW" },
	{ id = "Weights_HammerPress", kind = "Machine", room = "Weight Room 1", at = { 140, -22 }, wall = "-Z", style = "plate", label = "CHEST PRESS" },
	{ id = "Weights_MatrixCable", kind = "Machine", room = "Weight Room 1", at = { 113, -22 }, wall = "-Z", style = "cable", label = "LAT PULLDOWN" },
	{ id = "Weights_Whiteboard", kind = "Whiteboard", room = "Weight Room 1", at = { 120, -22 }, wall = "-Z", w = 6, h = 3.5, y = 5,
		text = "GROUP FITNESS - RAC\n6:00a  SPIN\n7:30a  HIIT\n12:00p VB TEAM LIFT\n5:30p  ZUMBA\n<font color='#C0392B'>11:59p  ???  DON'T STAY</font>" },
	{ id = "FreeWeights_RubberFloor", kind = "RubberFloor", room = "Free Weights", at = { 139, -39 }, w = 54, l = 24, collide = false },
	{ id = "FreeWeights_DumbbellRack", kind = "DumbbellRack", room = "Free Weights", at = { 140, -48 }, wall = "-Z", w = 10 },
	{ id = "FreeWeights_Dumbbell1", kind = "Dumbbell", room = "Free Weights", at = { 146, -46.5 }, yaw = 30, collide = false },
	{ id = "FreeWeights_Dumbbell2", kind = "Dumbbell", room = "Free Weights", at = { 133, -47 }, yaw = -70, size = 0.7, collide = false },
	{ id = "FreeWeights_Plate", kind = "Plate", room = "Free Weights", at = { 135, -44.5 }, collide = false },

	--------------------------------------------------------------------
	-- Linn Gym (signs say Linn, the real spelling)
	--------------------------------------------------------------------
	{ id = "Linn_DividerCurtain", kind = "Curtain", room = "Linn Gym", at = { 55.5, -68 }, yaw = 0, w = 85, drawn = 0.5, skipOverlap = true, collide = false },
	{ id = "Linn_SignA", kind = "Sign", room = "Linn Gym", at = { 16, -42 }, wall = "-X", w = 6, h = 1.8, y = 9, text = "LINN GYM - COURT A" },
	{ id = "Linn_SignB", kind = "Sign", room = "Linn Gym", at = { 16, -95 }, wall = "-X", w = 6, h = 1.8, y = 9, text = "LINN GYM - COURT B" },
	{ id = "Linn_Ball1", kind = "Ball", room = "Linn Gym", at = { 92, -112 }, ball = "basketball", collide = false },
	{ id = "Linn_Ball2", kind = "Ball", room = "Linn Gym", at = { 17, -114 }, ball = "basketball", collide = false },
	{ id = "Linn_Ball3", kind = "Ball", room = "Linn Gym", at = { 58, -72 }, ball = "volleyball", collide = false },
	{ id = "Linn_Ball4", kind = "Ball", room = "Linn Gym", at = { 80, -40 }, ball = "basketball", collide = false },
	{ id = "Hall1_Sign", kind = "Sign", room = "Linn Gym Hallway 1", at = { 88, -3 }, wall = "+Z", w = 6, h = 1.6, y = 7.5, text = "LINN GYM ->   ATHLETIC RECOVERY ->" },
	{ id = "Hall2_Sign", kind = "Sign", room = "Linn Gym Hallway 2", at = { 104, -60 }, wall = "+X", w = 5, h = 1.6, y = 7.5, text = "LINN GYM  |  ROOM N1  N2" },
	-- rbLYNN: dress the bare Linn Gym walls left by the retired clue (south wall) and golf hint tapes (west wall).
	-- Wall items use the banner wall probe (wall + reach); slides = { 0 } so they never slide into a doorway.
	{ id = "Linn_Pennant_W1", kind = "LynnPennant", room = "Linn Gym", at = { 13, -58 }, wall = "-X", reach = 6, slides = { 0 }, wallProbeY = 9, w = 2.4, h = 4.5, y = 9, collide = false, ignoreNoCollide = true },
	{ id = "Linn_Clock_W1", kind = "Clock", room = "Linn Gym", at = { 13, -84 }, wall = "-X", reach = 6, slides = { 0 }, wallProbeY = 8.5, r = 1.1, y = 8.5, collide = false, ignoreNoCollide = true },
	{ id = "Linn_TextBanner_S1", kind = "Banner", room = "Linn Gym", at = { 47, -121 }, wall = "-Z", reach = 6, slides = { 0 }, allowOpening = true, wallProbeY = 9.5, w = 8, h = 3, y = 9.5, bg = G, fg = Y, title = "MASON ATHLETICS", sub = "", collide = false, ignoreNoCollide = true },
	{ id = "Linn_ScheduleBoard_S1", kind = "LynnScheduleBoard", room = "Linn Gym", at = { 66, -121 }, wall = "-Z", reach = 6, slides = { 0 }, allowOpening = true, wallProbeY = 7, w = 5, h = 3.2, y = 7, collide = false, ignoreNoCollide = true },
	{ id = "Linn_Extinguisher_E1", kind = "LynnExtinguisher", room = "Linn Gym", at = { 99, -112 }, wall = "+X", reach = 6, slides = { 0 }, wallProbeY = 3.6, collide = false, ignoreNoCollide = true },
	{ id = "Linn_BallRack_E1", kind = "LynnBallRack", room = "Linn Gym", at = { 99, -118 }, wall = "+X", reach = 6, slides = { 0 }, wallProbeY = 1.5, collide = false, ignoreNoCollide = true },

	--------------------------------------------------------------------
	-- Freshens (juice bar + lounge)
	--------------------------------------------------------------------
	{ id = "Freshens_VendingMachine", kind = "VendingMachine", room = "Freshens", at = { 124, 57 }, wall = "+X", glow = true, light = 0, flicker = true },
	{ id = "Freshens_Sign", kind = "Sign", room = "Freshens", at = { 110, 76 }, wall = "+Z", w = 10, h = 2.4, y = 7, text = "FRESHENS\nSMOOTHIES - WRAPS - LOUNGE", bg = "#F39C12", fg = "#FFFFFF", trim = G },
}

--------------------------------------------------------------------
-- rb9: Athletic Training Room (unnamed room south of Hallway West / the men's locker room).
-- Bounds from Gabe's floor plan (X = (932.5 - px) / 4.0925, Z = (732 - py) / 4.08). init re-measures the
-- walls by raycast at runtime and logs TRAINING|BOUNDS. The inner box is the monster spot: it stays EMPTY,
-- gets glass on the three sides the player sees and a solid wall on BackSide. Nothing here is a light.
-- Every training prop name avoids "door" (JayDoors hijacks those).
--------------------------------------------------------------------
C.Training = {
	Enabled = true,
	Room = { x1 = -35.0, x2 = -1.6, z1 = -39.8, z2 = -2.7 },
	Box = { x1 = -35.0, x2 = -20.6, z1 = -30.0, z2 = -19.1 }, -- monster box: no props inside, ever
	BackSide = "-X", -- shared with the room's outer west wall (plan right side); solid, never glass
	KeepOutMargin = 0.6, -- props must stay this far outside the box
	MeasureSeed = { -12, -34 }, -- open floor inside the room (outside the box) for the bounds rays
	Glass = { Color = Color3.fromRGB(205, 228, 235), Transparency = 0.55, Thickness = 0.4, MinHeight = 8, MaxHeight = 8.6, DefaultHeight = 8.58 }, -- rb20: glass stops at the new 8.58 ceiling
	WallColor = Color3.fromRGB(205, 205, 198), -- back-wall fallback when no outer wall can be sampled
	-- rb20: Open prompt swings the lid; "Grab Heat Pack" on the real item inside; respawns after Respawn s
	HeatPack = { ItemId = "HeatPack", Cooldown = 4, LidOpenTime = 15, PromptDistance = 8, Respawn = 20, ItemY = 3.18 },
	-- rb20: ceiling + perimeter walls the scan never had (RacRooms built walls only for Z -40..-12 and no ceiling).
	-- Sides: axis = direction the wall runs; line = room-side face; out = +1/-1 away from the room on the other axis.
	RoomShell = {
		Enabled = true,
		CeilingHeight = 8.58, -- corridor ceiling and the RacRooms wall tops
		CeilingThickness = 0.5,
		CeilingCell = 2,
		CeilingRects = { { -34.9, -1.6, -39.9, -12.13 }, { -34.9, -7.6, -12.13, -3.02 } }, -- {x0, x1, z0, z1}
		WallThickness = 0.25,
		WallYs = { 1, 3, 5, 7, 8.2 },
		Sides = {
			{ name = "West", axis = "Z", line = -34.9, out = -1, from = -39.9, to = -3.02 },
			{ name = "South", axis = "X", line = -39.9, out = -1, from = -34.9, to = -1.6 },
			{ name = "East", axis = "Z", line = -1.6, out = 1, from = -39.9, to = -11.7 },
			{ name = "North", axis = "X", line = -3.02, out = 1, from = -34.9, to = -7.0 },
			{ name = "CorridorEnd", axis = "X", line = -12.45, out = 1, from = -7.9, to = -1.3 },
			-- the partition with the double door: never fill the opening (Z -10.07..-5.32 below Y 5.8)
			{ name = "Partition", axis = "Z", line = -8.0, out = 1, from = -12.13, to = -3.02, skipFrom = -10.07, skipTo = -5.32, skipTop = 5.8 },
		},
	},
	-- rb10: opening cut into the north wall (Z ~ -2.8) so players and NPCs can enter from Hallway West.
	-- rb13: disabled. It only removed an invisible collider in a wall that still looks solid (Hallway West side).
	Entrance = { Enabled = false, CenterX = -10, Width = 5, Height = 8, WallZ = -2.82, ScanX1 = -36, ScanX2 = 1 },
	-- rb12: real entrances, tried in order at runtime until a PathfindingService path (AgentRadius 2, AgentHeight 5)
	-- from the outside point reaches PathTarget. wallAxis "X" = wall runs along X (line is a Z value); "Z" = along Z.
	-- out = hallway floor outside, inn = room floor just inside, via = extra lane points before PathTarget.
	PathTarget = { -15, -14 },
	CorridorPoint = { 15, -7.5 }, -- middle of the Athletic Recovery corridor, for the end-to-end path check
	-- rb13: the entrance is directly under the RacRooms "ATHLETIC TRAINING ROOM / Volleyball | Wrestling" sign
	-- (RacRoomsBuild layoutRecoveryHall: corridor minX wall, centred on the corridor Z). Found at runtime; FallbackSign
	-- is only used if no sign text is found. WallDepth = sign face to the far side of the wall colliders (-7.14 -> -8.18).
	SignDoorway = {
		Enabled = true,
		Width = 5,
		Height = 7, -- rb17: sign is no longer lifted, so the opening can be ~7 tall under the 8.58 ceiling
		MinHeight = 6.0,
		-- rb17: Gabe (9:16 PM) "next to that, not under". Keep the sign where it is; put the opening beside it.
		-- rb19: Gabe (9:39 PM photo): the entrance goes exactly where the double door sits under the sign, and the
		-- rb18 corridor-end cut must be wall again. "door" = DoorRect below; "beside" = rb17/rb18 behaviour.
		Placement = "door",
		-- the double door under the sign is RAC_Tour mesh geometry (athletic_recovery_lightmap s1/s2: rb16 removed its
		-- triangles over Z -10.02..-5.37, Y 0..5.23). Opening = that footprint. visTop = top of the mesh cut (door
		-- height, frame above stays); colTop = top of the collider cut (just under the sign, so heads clear).
		DoorRect = { lo = -10.02, hi = -5.37, visTop = 5.25, colTopUnderSign = 0.15, colTopMax = 5.75, colTopMin = 5.3,
			dumpBox = { -9.6, 0, -10.8, -5.4, 6.5, -4.6 } },
		-- rb19: after the opening, prove the rb18 corner gap is wall; add a collidable concrete fill if rays get through
		GapFill = { name = "corridor-end south wall", line = -12.13, xs = { -6.6, -4.6, -2.6 }, ys = { 1, 3, 5, 7 }, from = -9.0,
			lo = -7.1, hi = -2.1, thick = 0.6 },
		LiftSign = false,
		HeaderMin = 0.8, -- keep at least this much wall above the opening
		WallRange = { -12.3, -2.8 }, -- the partition the sign hangs on runs Z -12.3..-2.8 (X ~ -7.1..-8.2)
		SignGap = 0.3,
		MinWidth = 4,
		LockerFloorPoint = { -9.7, 30.6 }, -- locker-entry lobby, for the TRAINING|LEVEL check
		-- if neither side of the partition fits, the wall around the corner: the corridor-end south wall (plan row 782,
		-- Z -12.2, X +1.8..-7.4; collider RAC_Tour._Collision.c Z -12.53..-12.13), opening straight into the room.
		Corner = {
			name = "corridor-end south wall",
			normal = { 0, 1 }, -- hallway side is +Z
			line = -12.13,
			center = -4.6, -- X -7.1..-2.1: between the partition (X -7.27) and the room's east wall (X -1.6)
			maxWidth = 5,
			depth = 0.6,
			out = { -4.6, -8.5 },
			inn = { -4.6, -16.0 },
			via = {},
		}, -- the corridor ceiling is at Y 8.58; the lifted sign must fit under it
		SignName = "TrainingRoomSign", -- the hallway-facing one; RacRooms' RoomSign with the same text is INSIDE the room
		-- rb16: room = main body + north strip; the corridor end (X -7..-1.5, Z -12.3..-2.8) is NOT room (rb15 scored the
		-- real hallway sign 0 because its front point fell in the old single rect)
		RoomRects = { { -35, -1.5, -40, -12.3 }, { -35, -7.6, -12.3, -2.5 } }, -- {x1, x2, z1, z2}
		RebuildHidesMesh = false, -- rb16: never hide a whole RAC_Tour room mesh; mesh-cut only the opening
		MeshCut = true, -- rb15: cut RAC_Tour wall meshes with EditableMesh (needs Game Settings > Security > Allow Mesh / Image APIs)
		FallbackRb12 = false, -- rb17: the corner opening IS the rb12 corridor-end spot, now cut visibly -- if the under-sign path fails, also open the rb12 corridor-end spot
		WallDepth = 1.3,
		OutDist = 3.5, -- hallway point in front of the sign
		InDist = 4.0, -- room point behind the wall
		Via = { { -11.0, -13.5 } }, -- passes east of the treatment tables (X <= -13.2, Z >= -10.8)
		FallbackSign = { x = -7.14, y = 6.98, z = -7.65, face = { 1, 0 } },
		RebuildMaxSize = 45,
		WallLook = { 196, 192, 184, "Concrete" },
		CeilingLook = { 205, 203, 196, "Concrete" },
	},
	-- rb12 candidates, disabled in rb13 (renamed so the rb12 pass skips): the corridor-end cut was invisible.
	DoorwaysRb12 = {
		{ name = "RecoveryCorridorEnd", wallAxis = "X", line = -12.3, center = -4.4, w = 5, h = 8, out = { -4.4, -7.5 }, inn = { -4.4, -16.0 } },
		{ name = "RecoveryGlassPartition", wallAxis = "Z", line = -7.7, center = -8.0, w = 5, h = 8, out = { -3.5, -8.0 }, inn = { -10.5, -8.0 }, via = { { -11.0, -13.5 } } },
		{ name = "HallwayWestNorthWall", wallAxis = "X", line = -2.82, center = -10.0, w = 5, h = 8, out = { -10.0, 0.5 }, inn = { -10.0, -5.5 }, via = { { -11.5, -12.0 } } },
	},
}

do
	local R = "Athletic Training"
	local J = { { 0, 0 }, { 0.5, 0 }, { -0.5, 0 }, { 0, 0.5 }, { 0, -0.5 }, { 1, 0 }, { -1, 0 }, { 0, 1 }, { 0, -1 } }
	local function add(e)
		e.room = R
		e.training = true
		e.ignoreNoCollide = true -- RAC_Tour decor meshes are non-colliding; real walls/furniture still block
		e.keepOut = C.Training.Box
		e.jitter = e.jitter or J
		table.insert(C.Props, e)
	end
	-- Row of padded treatment / taping tables, heads toward the north wall (Z -2.7). Entrance corner (X > -11, Z > -15) left open.
	for i, x in ipairs({ -14.5, -18.5, -22.5, -26.5 }) do
		add({ id = "AT_TreatmentTable" .. i, kind = "ATTreatmentTable", at = { x, -7.6 }, yaw = 0, n = i })
	end
	-- West wall, north of the box: taping counter with sink + upper supply cabinets, then a supply shelf.
	add({ id = "AT_TapingStation", kind = "ATTapingStation", at = { -34.4, -9.0 }, yaw = -90, w = 8 })
	add({ id = "AT_SupplyShelf", kind = "ATSupplyShelf", at = { -34.4, -15.2 }, yaw = -90 })
	-- East wall (X -1.6): rehab corner.
	add({ id = "AT_ExerciseBike", kind = "ATExerciseBike", at = { -5.0, -22.0 }, yaw = 90 })
	-- rb14: disabled (its only spot overlaps the RacRooms TapingStation counter)
	add({ id = "AT_DumbbellRack", kind = "DumbbellRack", at = { -2.2, -27.5 }, yaw = 90, w = 6, enabled = false })
	add({ id = "AT_FoamRollerRack", enabled = false, --[[ rb11: duplicate of RacRooms props ]] kind = "ATFoamRollerRack", at = { -2.2, -32.5 }, yaw = 90 })
	add({ id = "AT_StabilityBalls", kind = "ATStabilityBalls", at = { -2.2, -36.5 }, yaw = 90 })
	-- South wall (Z -39.8), facing north: ice machine, whirlpool, trash, trainer cart, heat-pack cabinet at the far end.
	add({ id = "AT_IceMachine", enabled = false, --[[ rb11: duplicate of RacRooms props ]] kind = "ATIceMachine", at = { -8.0, -39.2 }, yaw = 180 })
	add({ id = "AT_Whirlpool", enabled = false, --[[ rb11: duplicate of RacRooms props ]] kind = "ATWhirlpool", at = { -13.5, -39.2 }, yaw = 180 })
	add({ id = "AT_TrashCan", kind = "GreenBruteBin", at = { -18.0, -38.4 }, yaw = 0, color = "#5E6366", clothes = false })
	add({ id = "AT_TrainerCart", kind = "TrainerCart", at = { -24.5, -39.2 }, yaw = 180 })
	add({ id = "AT_HeatPackCabinet", enabled = false, --[[ rbWARN: the Config pass always skipped this spot (overlaps RacRooms ColdTub WallR); rb11FixCabinetAndRack in init places it on the west wall from this entry ]] kind = "ATHeatPackCabinet", at = { -31.5, -39.55 }, yaw = 180, jitter = { { 0, 0 }, { 0.5, 0 }, { -0.5, 0 }, { 0, 0.5 }, { 1, 0 }, { -1, 0 } } }) -- rb11: no southward jitter into the wall; rb11 pass places it if this fails
end

-- Vending light strength comes from C.Glow so it can be changed in one place.
for _, e in ipairs(C.Props) do
	if e.kind == "VendingMachine" then
		e.light = C.Glow.VendingLight
	elseif e.kind == "Scoreboard" then
		e.brightness = C.Glow.ScoreboardBrightness
	end
end

-- Door decals: GM + VOLLEYBALL on the slate locker-room doors built by RacFloor1 (models
-- Workspace.RacFloor1Fixes.RacF1Entry_<doorId>). "from" is a point inside the room, used to pick
-- which face of the door gets the decal. If the door isn't found, the fallback wall panel stays.
C.DoorDecals = {
	-- rb45: re-targeted from MensLocker_North / WomensLocker_North (which don't exist) to the RacDetails entry leaves
	{ doorId = "MVB_LockerEntry", entryLeaf = true, from = { -17.14, 26 }, fallbackId = "MVB_DoorDecalPanel" },
	{ doorId = "WVB_LockerEntry", entryLeaf = true, from = { -5.69, 26 }, fallbackId = "WVB_DoorDecalPanel" },
}

--------------------------------------------------------------------
-- LOCKER LAYOUTS. Both rooms are long north-south. A = west wall (minX), B = east wall (maxX).
-- The cubby aisle stops short of the north door (maxZ 28.4) and short of the showers (minZ 10.4).
-- init.server.lua overrides each rectangle from RacMens/RacWomens cubby-zone attributes.
--------------------------------------------------------------------
C.LockerLayouts = {
	{
		prefix = "MVB", room = "Mens VB Locker Room", header = "MASON MEN'S VOLLEYBALL", roster = MEN_ROSTER,
		axis = "Z", minX = -11.05, maxX = -0.32, minZ = 10.4, maxZ = 28.4, -- rbSWAP: +X room
		counts = { 10, 10 },
		endPanelA = "left",
		endPanelB = "right",
		inset = 0.2,
		-- rbSWAP: in +X room, west bank (A) stops at 27.95 to clear LockerEntry_WallS (Z 28.01..28.17); east bank (B) runs to 28.25
		bankZ = { A = { 17.45, 27.95 }, B = { 17.45, 28.25 } },
		fullHeight = 7.0, -- rb50: keep the 7-stud cubby height even though the cells are narrow
	},
	{
		prefix = "WVB", room = "Womens VB Locker Room", header = "MASON WOMEN'S VOLLEYBALL", roster = WOMEN_ROSTER,
		axis = "Z", minX = -22.78, maxX = -11.50, minZ = 10.4, maxZ = 28.4, -- rbSWAP: -X room
		counts = { 9, 9 },
		endPanelA = "left",
		endPanelB = "right",
		inset = 0.2,
		-- rbSWAP: in -X room, west bank (A) runs to 28.20; east bank (B) stops at 27.95 to clear LockerEntry_WallS (Z 28.01..28.17)
		bankZ = { A = { 13.50, 28.20 }, B = { 13.50, 27.95 } },
		fullHeight = 7.0,
	},
}

function C.BuildLockerBanks(lay)
	local roster = lay.roster
	local banks = {}
	local start = 1
	for k, side in ipairs({ "A", "B" }) do
		local c = lay.counts[k]
		local names = slice(roster, start, start + c - 1)
		start += c
		local e = {
			id = lay.prefix .. "_Cubbies_" .. (side == "A" and "Right" or "Left"),
			kind = "CubbyLockers",
			room = lay.room,
			names = names,
			header = lay.header,
			cellWidth = lay.cellWidth,
			lockerBank = true,
			slides = { 0, 0.25, -0.25, 0.5, -0.5, 0.75, -0.75 },
			endPanel = side == "A" and lay.endPanelA or lay.endPanelB,
		}
		if side == "B" then e.colorShift = 1 end
		e.ignoreDoorClearance = true
		e.reach = 8
		e.slides = { 0, 0.3, -0.3 }
		if lay.axis == "Z" then
			local lo, hi = lay.minZ + lay.inset, lay.maxZ - lay.inset
			-- rb50: men's banks run Z 17.45..28.25 (one row of 10 each)
			if (lay.prefix == "MVB" or lay.prefix == "WVB") and lay.bankZ and lay.bankZ[side] then -- rb59: women's banks use bankZ/fullHeight too
				lo, hi = lay.bankZ[side][1], lay.bankZ[side][2]
				e.mvb = true
				e.slides = { 0 }
				if lay.fullHeight then
					e.cubbyHeight = lay.fullHeight -- rb50: full-height lockers, height not scaled with the narrow cells
				end
			end
			local span = math.max(hi - lo, 1)
			e.cellWidth = span / c
			local mid = (lo + hi) / 2
			local cx = (lay.minX + lay.maxX) / 2
			e.at = { cx, mid }
			e.wall = side == "A" and "-X" or "+X"
		else
			local lo, hi = lay.minX + lay.inset, lay.maxX - lay.inset
			local len = c * lay.cellWidth
			local mid = (lo + hi) / 2
			e.at = side == "A" and { mid, lay.maxZ - 1.0 } or { mid, lay.minZ + 1.0 }
			e.wall = side == "A" and "+Z" or "-Z"
		end
		table.insert(banks, e)
	end
	return banks
end

do
	local at = 1
	for _, lay in ipairs(C.LockerLayouts) do
		local banks = C.BuildLockerBanks(lay)
		for j = #banks, 1, -1 do
			table.insert(C.Props, at, banks[j])
		end
	end
end

-- rb21: put Kyle (an NPC built by a script saved in the place) inside the monster glass box, scaled to fit.
-- rb22: robust match (name contains "kyle", a kyle-named script inside a rig, or the nearest non-player rig to the
-- "[Kyle] Character ready" point), surveys at t0/3/10/30 s, Heartbeat enforcement after FightCount re-pivots in 15 s.
C.KyleInBox = { Enabled = true, MaxHeight = 7, MinHeight = 3, Margin = 0.6, Box = { -35, -20.6, -30, -19.1 }, Center = { -27.8, -24.55 },
	FloorY = 0, Watch = 1, WaitTimeout = 90, SpawnPoint = { 4.98, 7.5, 2.72 }, SpawnRadius = 8, FightCount = 3,
	NotNames = { "dan", "jay", "sam", "stephanie", "joe" } } -- never grab these by proximity (other AIs)

-- rb23: remove heat pack pickups outside the training room so the cabinet is the only source.
C.HeatPackOutsideRemoval = { Enabled = true, Bounds = { -34.9, -1.6, -39.9, -3.02 }, Resweep = 5 }

-- rb24: BAKED MODE. When the place has a Workspace.RacDetails stamped RacBaked = true (pasted from a Play copy, then
-- StudioBake.run() in Edit mode, then saved), the script keeps it exactly as saved and only wires behaviour.
-- false = ignore the baked folder and rebuild everything at runtime like before.
C.UseBakedFolder = true

C.LOCKER_EXT_VARIANT = "C" -- rbPHASE2 locker extension variant C: both rooms extend back into the south strip; nil = off
return C
