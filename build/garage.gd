class_name RCGarage
extends RefCounted
## The robots a player has saved: a file for each in their folder (build/player.gd), and garage.json with their order and which
## one's out on the pad. build/garage_menu.gd shows them and build/builder.gd builds them.

const SLOTS := 40
const NAME_LENGTH := 24
const STARTER := "res://robots/starter.json" # what everyone has in their garage to begin with. The parts for it come with it, but for one wheel (RCStash.TREE)
const OLD := "user://robot.json" # the only robot there was, before garages. It's copied in and left where it is

static var changes := 0 ## Goes up whenever a robot's saved or deleted, for whoever keeps them anywhere else (build/account.gd).
static var _changed := {} # key -> what changes was when that one last did
static var _order: Array[String] = [] # each robot's key, which is its file's name
static var _names := {} # key -> name
static var _current := ""

static func keys() -> Array[String]:
	_load()
	return _order

## The one that's out on the pad.
static func current() -> String:
	_load()
	return _current

static func name_of(key: String) -> String:
	_load()
	return _names.get(key, "")

static func path(key: String) -> String:
	return _folder() + key + ".json"

static func is_full() -> bool:
	return keys().size() >= SLOTS

static func choose(key: String) -> void:
	if key in keys():
		_current = key
		_save_list()

## Keeps a robot. The file is only replaced once the new one is safely written. Says whether it worked.
static func store(key: String, parts: Array) -> bool:
	if RCPlayer.is_nobody():
		return false
	DirAccess.make_dir_recursive_absolute(_folder())
	# Not name_of: that loads the garage, and an empty one is filled by coming here.
	var to := path(key)
	var file := FileAccess.open(to + ".new", FileAccess.WRITE)
	if not file or not file.store_string(JSON.stringify({ version = 1, name = _names.get(key, ""), parts = parts })):
		push_warning("Couldn't save the robot: %s" % error_string(FileAccess.get_open_error()))
		return false
	file.close()
	changes += 1
	_changed[key] = changes
	return DirAccess.rename_absolute(to + ".new", to) == OK

## Its parts, as RCDesign.from_data takes them. Empty if the file can't be read.
static func parts_of(key: String) -> Array:
	var data := _read(path(key))
	return data.parts if data.get("parts") is Array else []

## Adds a robot and returns its key, or "" if there's no room or it couldn't be saved.
static func add(named: String, parts: Array, after := "") -> String:
	if is_full() or RCPlayer.is_nobody():
		return ""
	return _add(named, parts, after)

static func _add(named: String, parts: Array, after := "") -> String:
	var key := "robot-" + Crypto.new().generate_random_bytes(5).hex_encode()
	_names[key] = named.left(NAME_LENGTH)
	if not store(key, parts):
		_names.erase(key)
		return ""
	_order.insert(_order.find(after) + 1 if after in _order else _order.size(), key)
	_save_list()
	return key

static func add_empty() -> String:
	return add(_free_name(), _empty())

## The robot everyone starts with, as it was: the one that's still here, or a new one. "" if there's no room for it.
static func starter() -> String:
	for key in keys():
		if is_starter(key):
			return key
	return add(_free_name("Starter", false), _starter())

static func is_starter(key: String) -> bool:
	return _sorted(parts_of(key)) == _sorted(_starter())

# Taking a part off and putting it back changes only their order.
static func _sorted(parts: Array) -> Array:
	var made := parts.duplicate()
	made.sort_custom(_goes_first)
	return made

## Every robot goes with the deleted ones, and there's just the one everyone starts with, out on the pad. False, with one still here, if it couldn't be saved.
static func start_over() -> bool:
	var old := Array(keys())
	for key: String in old.slice(1):
		remove(key)
	_names[old[0]] = "" # or the new one would be Starter 2
	var made := _add("Starter", _starter())
	if made:
		remove(old[0])
		choose(made)
	return made != ""

static func _goes_first(a: Variant, b: Variant) -> bool:
	return str(a) < str(b)

static func copy(key: String) -> String:
	return add(_free_name(name_of(key).left(NAME_LENGTH - 8) + " copy", false), parts_of(key), key)

static func rename(key: String, to: String) -> void:
	to = to.strip_edges().left(NAME_LENGTH)
	if not to or to == name_of(key):
		return
	var parts := parts_of(key)
	if parts:
		_names[key] = to
		store(key, parts)

## Takes a robot out. Its file goes in the folder called deleted, in case it's missed. There's always one robot left.
static func remove(key: String) -> void:
	var at := keys().find(key)
	if at < 0:
		return
	DirAccess.make_dir_recursive_absolute(_folder() + "deleted")
	DirAccess.rename_absolute(path(key), _folder() + "deleted/" + key + ".json")
	changes += 1
	_order.remove_at(at)
	_names.erase(key)
	if _order.is_empty():
		_add(_free_name(), _empty())
	if _current == key:
		_current = _order[mini(at, _order.size() - 1)]
	_save_list()

# --- For keeping them on the server too (build/account.gd) ---

## Somebody else is playing: it'll look in their folder when it's next asked.
static func forget() -> void:
	_order.clear()
	_names.clear()
	_current = ""

## Puts one here as it is on the server, whether or not there was one.
static func put(key: String, named: String, parts: Array) -> bool:
	_load()
	_names[key] = named.left(NAME_LENGTH)
	if not store(key, parts):
		return false
	if not key in _order:
		_order.append(key)
		_save_list()
	return true

## Keeps a copy of one with the deleted ones, for when there's no room for both of two different versions.
static func set_aside(key: String) -> void:
	DirAccess.make_dir_recursive_absolute(_folder() + "deleted")
	DirAccess.copy_absolute(path(key), _folder() + "deleted/%s_%d.json" % [key, int(Time.get_unix_time_from_system())])

## A number that's different whenever that one is.
static func changed(key: String) -> int:
	return _changed.get(key, 0)

static func was_deleted(key: String) -> bool:
	return FileAccess.file_exists(_folder() + "deleted/" + key + ".json")

## Puts them in that order. Any it doesn't say go at the end, as they were.
static func arrange(order: Array) -> void:
	var made: Array[String] = []
	for key: Variant in order + keys():
		if key in _order and not key in made:
			made.append(key)
	if made != _order:
		_order = made
		_save_list()

# --- Files ---

static func _folder() -> String:
	return RCPlayer.folder() + "garage/"

static func _starter() -> Array:
	return _read(STARTER).get("parts", _empty())

static func _empty() -> Array:
	var design := RCDesign.new()
	design.reset()
	design.lift = RCBuilder.START_LIFT
	return design.to_data()

# "Robot 2", or whatever it starts with, that isn't taken.
static func _free_name(start := "Robot", numbered := true) -> String:
	if not numbered and not start in _names.values():
		return start
	var number := 1 if numbered else 2
	while "%s %d" % [start, number] in _names.values():
		number += 1
	return "%s %d" % [start, number]

static func _read(from: String) -> Dictionary:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(from)) if FileAccess.file_exists(from) else null
	return data if data is Dictionary else {}

static func _save_list() -> void:
	if RCPlayer.is_nobody():
		return
	var file := FileAccess.open(_folder() + "garage.json", FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify({ version = 1, order = _order, current = _current }))

static func _load() -> void:
	if _order or RCPlayer.is_nobody(): # then there aren't any
		return
	var list := _read(_folder() + "garage.json")
	var there: Array = Array(DirAccess.get_files_at(_folder()) if DirAccess.dir_exists_absolute(_folder()) else PackedStringArray()).filter(
		func(file: String) -> bool: return file.begins_with("robot-") and file.ends_with(".json") and file.count(".") == 1 and not "_before_" in file).map(
		func(file: String) -> String: return file.get_basename())
	var order: Array = list.order if list.get("order") is Array else []
	for key: Variant in order + there: # any it doesn't list go at the end
		if key in there and not key in _order:
			_order.append(str(key))
			_names[key] = str(_read(path(key)).get("name", key)).left(NAME_LENGTH)
	if _order.is_empty():
		var old := _read(OLD) if not RCPlayer.is_signed_in() else {}
		if old.get("parts") is Array:
			_add("Robot 1", old.parts)
		else:
			_add("Starter", _starter())
	if _order.is_empty(): # it can't be saved, but it can still be built
		_order.append("robot-1")
		_names["robot-1"] = "Robot 1"
	_current = str(list.get("current", ""))
	if not _current in _order:
		_current = _order[0]
	_save_list()
