-- ModuleScript: item ids, labels, which Sam accepts
local Items = {}

Items.Candle = "Candle"
Items.Flashlight = Items.Candle -- old name kept as an alias
Items.Bennet = "Bennet"
Items.JoeWirthCigar = "JoeWirthCigar"
Items.JaysGeekBar = "JaysGeekBar"
Items.JaysFidgetSpinner = "JaysFidgetSpinner"
Items.HeatPack = "HeatPack"
Items.GolfClubs = "GolfClubs"
Items.RACKeycard = "RACKeycard"
Items.UpstairsKey = "UpstairsKey" -- RAC builder key1: opens the locked upstairs room (RacKeyRoom)
Items.CigarRoomKey = "CigarRoomKey" -- rev 4: Joe Wirth's Brass Key, given by Sam after the first 5 items; opens CigarTrialGate
Items.AlexLillySmellingSalts = "AlexLillySmellingSalts"
Items.BradyRuthEnergy = "BradyRuthEnergy"
Items.ChestGeekBar = "ChestGeekBar"
Items.GrabberHook = "GrabberHook" -- GrabberHook
Items.PaulsHelmet = "PaulsHelmet" -- helmet PaulsHelmet
Items.IndianaShorts = "IndianaShorts" -- rb67 IndianaShorts
Items.CrumbleCookie = "CrumbleCookie" -- CrumbleCookie
Items.Frisbee = "Frisbee" -- rb68 Frisbee
Items.JacksonDartJersey = "JacksonDartJersey" -- jersey JacksonDartJersey
Items.Volleyball = "Volleyball" -- RacVolleyball

Items.Labels = {
	Candle = "Candle",
	Bennet = "Bennet",
	JoeWirthCigar = "Joe's Cigar",
	JaysGeekBar = "Geek Bar",
	JaysFidgetSpinner = "Fidget",
	HeatPack = "Heat Pack",
	GolfClubs = "Golf Clubs",
	RACKeycard = "RAC Key",
	UpstairsKey = "Old Key",
	CigarRoomKey = "Wirth Brass Key",
	AlexLillySmellingSalts = "Lillie Smelling Salts",
	BradyRuthEnergy = "Brady Juice",
	ChestGeekBar = "Chest Geek Bar",
	GrabberHook = "Grabber Hook", -- GrabberHook
	PaulsHelmet = "Paul's Helmet", -- helmet PaulsHelmet
	IndianaShorts = "Indiana Shorts", -- rb67 IndianaShorts
	CrumbleCookie = "Crumble Cookie", -- CrumbleCookie
	Frisbee = "Frisbee", -- rb68 Frisbee
	JacksonDartJersey = "Jackson Dart Jersey", -- jersey JacksonDartJersey
	Volleyball = "Volleyball", -- RacVolleyball
}

-- First-phase turn-ins for Sam (order for world spawn markers only)
Items.SamQuest = {
	"Bennet",
	"JaysGeekBar",
	"JaysFidgetSpinner",
	"HeatPack",
	"GolfClubs",
}

-- Unlocked after all SamQuest items; giving this to Sam awards the RAC keycard
Items.FinalQuest = "JoeWirthCigar"

Items.SamQuestSet = {}
for _, id in ipairs(Items.SamQuest) do
	Items.SamQuestSet[id] = true
end

Items.IsSamQuest = function(id)
	return Items.SamQuestSet[id] == true
end

Items.IsFinalQuest = function(id)
	return id == Items.FinalQuest
end

return Items
