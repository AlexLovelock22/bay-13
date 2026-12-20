class_name RCPlayer
extends RefCounted
## Who is playing. Everything that needs to know asks here and nowhere else, so that signing in some other way (Steam) only
## means changing this file. For now it's a number made up the first time the game runs, and whatever name they type.
## Nothing checks it, so it mustn't decide anything that's worth cheating for.

const FILE := "user://player.cfg"
const LOBBY := "user://multiplayer.cfg" # where the name was kept before there was this

static var _id := ""
static var _named := ""

## The same every time, and nobody else's. Fit for a file's name.
static func id() -> String:
	_load()
	return _id

static func named() -> String:
	_load()
	return _named

static func set_named(to: String) -> void:
	_load()
	if to != _named:
		_named = to
		_save()

## What's theirs is kept in here: user://players/<id>/
static func folder() -> String:
	return "user://players/%s/" % id()

static func _load() -> void:
	if _id:
		return
	var file := ConfigFile.new()
	file.load(FILE)
	var before := ConfigFile.new()
	before.load(LOBBY)
	_id = str(file.get_value("player", "id", "")).validate_filename()
	_named = str(file.get_value("player", "name", before.get_value("multiplayer", "name", "Player")))
	if not _id:
		_id = "local-" + Crypto.new().generate_random_bytes(8).hex_encode()
		_save()

static func _save() -> void:
	var file := ConfigFile.new()
	file.set_value("player", "id", _id)
	file.set_value("player", "name", _named)
	if file.save(FILE) != OK:
		push_warning("Couldn't save who's playing")
