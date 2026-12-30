class_name RCWayBack
extends RefCounted
## Where the match is that you've lost the line to, so you can get back into it (net/lobby.gd asks). It's in a file, as it may have been the
## game that crashed. The server keeps your place for RCMatch.HELD, with a bot driving your robot.

const FILE := "user://way_back.cfg"
const EVERY := 10.0 # seconds between writing down that you're still in it

static var off := false ## For anyone who isn't the player, as these files are theirs (tools/pretend_friend.gd).

static func keep(address: String) -> void:
	if off:
		return
	var file := ConfigFile.new()
	file.set_value("match", "address", address)
	file.set_value("match", "who", RCPlayer.id())
	file.set_value("match", "seen", int(Time.get_unix_time_from_system()))
	file.save(FILE)

## It's over, or you don't want it.
static func drop() -> void:
	if not off and FileAccess.file_exists(FILE):
		DirAccess.remove_absolute(FILE)

## Where it is, or "" if there isn't one that would still have you.
static func address() -> String:
	if not FileAccess.file_exists(FILE):
		return ""
	var file := ConfigFile.new()
	if file.load(FILE) != OK or str(file.get_value("match", "who", "")) != RCPlayer.id():
		return ""
	var ago := Time.get_unix_time_from_system() - float(file.get_value("match", "seen", 0))
	return str(file.get_value("match", "address", "")) if ago >= -5.0 and ago < RCMatch.HELD else ""
