--[[
	Synced by the 20 Hour Weeks Rojo project as ServerScriptService.JayServer.SpawnFix
	so it REPLACES jay-rojo's SpawnFix in this place.

	jay-rojo's SpawnFix is for the Jay game: it disables every other SpawnLocation,
	creates an invisible non-collidable pad at (-5.6, 0.18, 19.7) and snaps players
	there. In 20 Hour Weeks that fights RACBuild / 20HoursDan.SpawnFix and drops
	players in the wrong place (sky / inside geometry).

	Spawning here is owned by ServerScriptService.20HoursDan.SpawnFix.
	(jay-rojo itself is unchanged.)
]]
