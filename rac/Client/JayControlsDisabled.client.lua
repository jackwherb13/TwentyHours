--[[
	Synced by the 20 Hour Weeks Rojo project as StarterPlayerScripts.JayControls
	so it REPLACES jay-rojo's JayControls in this place.

	jay-rojo's JayControls snaps the character to the Jay spawn pad on every spawn
	and calls Humanoid:Move every frame, double-driving on top of Roblox's default
	PlayerModule (and zeroing gamepad/touch input).

	Movement here = Roblox default controls + 20HoursDan.PlayerControls
	(Shift sprint, fallback WASD only if the default controls are missing).
	(jay-rojo itself is unchanged.)
]]
