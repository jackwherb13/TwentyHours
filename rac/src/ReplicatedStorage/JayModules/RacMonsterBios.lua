-- RacMonsterBios (ModuleScript): ReplicatedStorage.JayModules.RacMonsterBios
-- Editable monster roster shown as alternating ScreenGui bio cards during the RAC intro flyover.
-- Edit the Bios table below to change names, roles, bios, survival hints, durations, or shot pairings.
-- Pictures are rendered locally via ViewportFrame clones of the real in-game models (no uploaded images).

local M = {}

-- Card display defaults
M.DefaultDuration = 3.5 -- seconds each bio card stays on screen (~3-4 s)
M.FadeIn = 0.35 -- quick smooth fade into the card
M.FadeOut = 0.35 -- quick smooth fade back out to the next shot

-- Easy-to-edit monster bios table.
-- Fields:
--   id        : unique key
--   name      : headline shown on the card
--   role      : short location/role subtitle
--   bio       : 1-2 short, creepy, in-world lines
--   hint      : accurate "what it does" survival hint from actual game mechanics
--   afterShot : name of the IntroConfig.Tour.Shots entry this card follows
--   duration  : seconds on screen (defaults to M.DefaultDuration)
--   lookup    : { root = "Workspace" | "ReplicatedStorage", path = { ... }, tag = optional CollectionService tag }
--   camYaw    : degrees around Y for ViewportFrame camera angle (0 = front)
--   camPitch  : degrees pitch down toward model
--   zoom      : multiplier on bounding-box distance (lower = closer)
--   focusY    : vertical focus offset as fraction of model height (-0.5..0.5, 0.12 = chest/head)
M.Bios = {
	{
		id = "Jay",
		name = "JAY",
		role = "FLOOR 1  -  RAC GYM & HALLWAYS",
		bio = "Wanders the RAC floor hunting anyone he spots or hears. Never let him watch you slip into a closet.",
		hint = "Puff a Geek Bar to stun him and break away.",
		afterShot = "RAC Gym",
		duration = 3.5,
		lookup = { root = "Workspace", path = { "Jay" }, tag = "Jay" },
		camYaw = 18,
		camPitch = 8,
		zoom = 1.15,
		focusY = 0.12,
	},
	{
		id = "Dan",
		name = "DAN",
		role = "SECOND FLOOR  -  UPPER CORRIDOR",
		bio = "Patrols the second floor without stopping. If he catches you, he lifts you off your feet and carries you straight to the Echo Bike.",
		hint = "He avoids the stairs — drop to Floor 1 when he closes in.",
		afterShot = "Second Floor Corridor",
		duration = 3.6,
		lookup = { root = "Workspace", path = { "Dan" } },
		camYaw = -16,
		camPitch = 8,
		zoom = 1.15,
		focusY = 0.12,
	},
	{
		id = "Interns",
		name = "THE INTERNS",
		role = "SECOND FLOOR  -  DAN'S MINIONS",
		bio = "Spawn near Dan and sprint after anyone caught upstairs. They don't finish you themselves — they drag you straight back to Dan.",
		hint = "Outrun their short chase window and they vanish.",
		afterShot = "Multi-Use Room",
		duration = 3.4,
		lookup = { root = "ReplicatedStorage", path = { "InternTemplate" }, fallbackPrefix = "Intern" },
		camYaw = 14,
		camPitch = 8,
		zoom = 1.18,
		focusY = 0.12,
	},
	{
		id = "Kyle",
		name = "KYLE",
		role = "FLOOR 1  -  ATHLETIC TRAINING ROOM",
		bio = "Sleeps behind the glass in the Athletic Training Room while cookies litter the floor. Step on even one and the glass won't hold him.",
		hint = "Weave cleanly between the cookies to reach the heat pack cabinet.",
		afterShot = "Athletic Training Room",
		duration = 3.0, -- rb54: was 3.6, shorter so the card finishes before early START presses
		lookup = { root = "Workspace", path = { "Kyle" } },
		camYaw = 12,
		camPitch = 6,
		zoom = 1.15,
		focusY = 0.10,
	},
	{
		id = "Stephanie",
		name = "STEPHANIE",
		role = "FLOOR 1  -  LINN GYM HALLWAY CLOSETS",
		bio = "Waits in the dark behind the third closet door, and hers looks exactly like the empty two. Open it and she bursts out, screaming, and tears into you.",
		hint = "Leave the closets alone unless you need what's inside — her prompt reads \"Closet\" like the others.",
		afterShot = "Linn Gym Hallway Closets",
		showOnCard = false, -- rbNOSTEPH (Gabe, Dec 22): "Delete Stephanie card from the beginning opening." Entry kept for other readers.
		duration = 3.0, -- rb54: was 3.5, shorter so the card finishes before early START presses
		lookup = { root = "Workspace", path = { "Stephanie Door", "Stephanie" } },
		camYaw = 14,
		camPitch = 6,
		zoom = 1.15,
		focusY = 0.12,
	},
	{
		id = "HallwayGuy",
		name = "THE HALLWAY GUY",
		role = "BASEMENT  -  NARROWING DEAD END",
		bio = "Sits on the floor where the basement corridor starts to squeeze narrower and lower. Get too close and his head snaps straight to you.",
		hint = "Watch the walls tighten — don't linger in the dead end.",
		afterShot = "Basement Dead-End Corridor",
		duration = 3.5,
		lookup = { root = "Workspace", path = { "RacHallwayGuy" } },
		camYaw = 22,
		camPitch = 12,
		zoom = 1.25,
		focusY = 0.08,
	},
	{
		id = "GrinMan",
		name = "THE GRINNING MAN",
		role = "BASEMENT  -  FAR DEAD END",
		bio = "Freezes the instant your light hits him, grinning too wide in the dark. Look away or lose your flame and he crawls closer.",
		hint = "Keep your light on him and back out of the basement — if he reaches you, your light dies.",
		afterShot = "Basement Far Dead End",
		duration = 3.5,
		lookup = { root = "Workspace", path = { "RacGrinMan" } },
		camYaw = 18,
		camPitch = 10,
		zoom = 1.22,
		focusY = 0.10,
	},
	{
		id = "Crawler",
		name = "THE CRAWLER",
		role = "BASEMENT  -  STORAGE CAGE 2",
		bio = "Standing in the second storage cage where a blank mannequin used to be, the Crawler rattles the bars and follows you with sunken eyes. Stay too close or grab something nearby and it bursts out, crawling after you through the basement, but never up the stairs. If it catches you it screams into your face, knocks you down and leaves you slowed, though it only comes for each person once per round.",
		hint = "Run for the stairs; it won't climb them.",
		afterShot = "Basement Storage Cage 2",
		duration = 3.8,
		lookup = { root = "Workspace", path = { "RacCrawler" } },
		camYaw = -16,
		camPitch = 10,
		zoom = 1.20,
		focusY = 0.08,
	},
	{
		id = "Captive",
		name = "THE CAPTIVE",
		role = "BASEMENT  -  STORAGE CAGES",
		bio = "Locked behind the basement bars, breathing slow and rattling the iron. Step too close and his head lifts to track you.",
		hint = "Keep your distance from the cell bars in the storage room.",
		afterShot = "Basement Storage Cages",
		duration = 3.4,
		lookup = { root = "Workspace", path = { "RacCaptive" } },
		camYaw = -20,
		camPitch = 10,
		zoom = 1.25,
		focusY = 0.08,
	},
	{
		id = "RatMan",
		name = "RAT-MAN",
		role = "BASEMENT  -  NORTH CORRIDOR",
		bio = "Waits motionless in the pitch-black basement until you walk right up to him. Too close and he lunges straight at your face.",
		hint = "Sweep your beam ahead — he freezes you if he catches you off guard.",
		afterShot = "Basement North Corridor",
		duration = 3.5,
		lookup = { root = "Workspace", path = { "RacBasement", "RatMan" } },
		camYaw = 10,
		camPitch = 6,
		zoom = 1.05,
		focusY = 0.16,
	},
}

-- Index by afterShot name for O(1) lookup during the alternating flyover
M.ByShot = {}
for _, entry in ipairs(M.Bios) do
	if entry.afterShot and entry.showOnCard ~= false then -- rbNOSTEPH: hidden cards are never paired with a shot
		M.ByShot[entry.afterShot] = entry
	end
end

return M
