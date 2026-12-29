class_name RCReport
extends Node
## Keeps a report of how the game runs on this computer: what's in it, the settings, frame rates in each place, stutters and
## errors. One text file for each time the game is played, in user://reports. It's never sent anywhere: a button in the
## settings menu shows the file, for whoever wants to pass it on.
## It's saved as it goes, so there's one even if the game crashes; the next time it starts, that gets its log added.

const FOLDER := "user://reports"
const KEEP := 20
const SAVE_EVERY := 5.0 # seconds
const ABANDONED := 40 # seconds without being saved before an unfinished report's game is taken to be gone
const SETTLING := 1.5 # seconds that aren't counted after going somewhere or changing a setting, while things load
const STUTTER := 50.0 # ms
const FINISHED := "Closed normally after"
const SMALLEST := 2.0 # seconds somewhere before it's worth a mention

## How it ran in one place, with one lot of settings.
class Spell:
	var place := ""
	var look := ""
	var time := 0.0 # ms
	var frames := 0
	var bins := PackedInt32Array() # how many frames took each tenth of a ms, up to 200
	var worst := 0.0
	var stutters := 0
	var gpu := 0.0
	var cpu := 0.0
	var timed := 0 # how many of its frames those two are from
	var robots := 0
	var pings := 0.0
	var pinged := 0
	var worst_ping := 0

	func _init() -> void:
		bins.resize(2000)

	func add(ms: float) -> void:
		time += ms
		frames += 1
		bins[mini(int(ms * 10.0), 1999)] += 1
		worst = maxf(worst, ms)
		stutters += int(ms > STUTTER)

	## The frame rate that all but this share of frames reach.
	func low(share: float) -> float:
		var left := maxi(1, int(frames * share))
		for i in range(1999, 0, -1):
			left -= bins[i]
			if left <= 0:
				return 10000.0 / (i + 0.5)
		return 10000.0

	func text() -> String:
		var lines := "%s, for %s\n  %s\n" % [place, RCReport._clock(time / 1000.0), look]
		lines += "  Average %d FPS, 1%% low %d, 0.1%% low %d, slowest frame %d ms, %d stutters over %d ms\n" % [
			frames * 1000.0 / time, low(0.01), low(0.001), worst, stutters, STUTTER]
		lines += "  Each frame: %.1f ms, of which the main view is %.1f ms on the graphics card and %.1f ms on the processor\n" % [
			time / frames, gpu / maxi(timed, 1), cpu / maxi(timed, 1)]
		if pinged:
			lines += "  Up to %d robots. Ping %d ms on average, %d at worst\n" % [robots, pings / pinged, worst_ping]
		return lines

const TIME_EVERY := 0.5 # seconds between asking how long drawing takes

## Hears every error the game has. They can come from any thread.
class Ears extends Logger:
	var errors := {} # what -> how many times
	var lock := Mutex.new()

	func _log_error(function: String, file: String, line: int, code: String, rationale: String, _notify: bool, type: int, _traces: Array[ScriptBacktrace]) -> void:
		if type == ERROR_TYPE_WARNING:
			return
		var what := "%s (%s:%d, %s)" % [rationale if rationale else code, file, line, function]
		lock.lock()
		if errors.has(what) or errors.size() < 40:
			errors[what] = errors.get(what, 0) + 1
		lock.unlock()

	func text() -> String:
		var lines := ""
		lock.lock()
		for what: String in errors:
			lines += "  %d x %s\n" % [errors[what], what]
		lock.unlock()
		return lines

var _started := Time.get_datetime_string_from_system().replace(":", "-")
var _path := ""
var _spells: Array[Spell] = []
var _spell: Spell
var _bumps: Array[Array] = [] # the worst stutters: [ms, when, where]
var _ears := Ears.new()
var _driver := PackedStringArray()
var _asking := -1 # the thread that finds out about the driver, which can take a second
var _last := 0 # microseconds
var _settling := 4.0
var _until_look := 0.0
var _until_time := 0.0
var _until_save := 5.0
var _until_check := ABANDONED + 2.0

func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS
	_path = "%s/Bay 13 %s.txt" % [FOLDER, _started]
	DirAccess.make_dir_recursive_absolute(FOLDER)
	OS.add_logger(_ears)
	print("Report %s" % _started) # which log goes with which report
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	_asking = WorkerThreadPool.add_task(func() -> void: _driver = OS.get_video_adapter_driver_info())
	_clear_old()
	_check_last()

func _exit_tree() -> void:
	_hear_driver()
	save("%s %s.\n" % [FINISHED, _clock(Time.get_ticks_msec() / 1000.0)])
	OS.remove_logger(_ears)

func _process(_delta: float) -> void:
	var now := Time.get_ticks_usec()
	var ms := (now - _last) / 1000.0
	var first := _last == 0
	_last = now
	if first:
		return
	_until_look -= ms / 1000.0
	if _until_look <= 0.0:
		_until_look = 0.25
		if _asking >= 0 and WorkerThreadPool.is_task_completed(_asking):
			_hear_driver()
		_look_round()
	_until_save -= ms / 1000.0
	if _until_save <= 0.0:
		_until_save = SAVE_EVERY
		save()
		_last = Time.get_ticks_usec() # that isn't the game's doing
	if _until_check > 0.0:
		_until_check -= ms / 1000.0
		if _until_check <= 0.0:
			_check_last()
	_settling -= ms / 1000.0
	if _settling > 0.0 or not _spell or not get_window().has_focus(): # in the background it's slowed down
		return
	_spell.add(ms)
	_until_time -= ms / 1000.0
	if _until_time <= 0.0:
		_until_time = TIME_EVERY
		_time_drawing()
	if ms > STUTTER:
		_bumps.append([ms, Time.get_ticks_msec() / 1000.0, _spell.place])
		_bumps.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
		_bumps.resize(mini(_bumps.size(), 15))

# Asking waits for the thread that draws to catch up, so it's not done every frame.
func _time_drawing() -> void:
	var view := get_viewport().get_viewport_rid()
	_spell.gpu += RenderingServer.viewport_get_measured_render_time_gpu(view)
	_spell.cpu += RenderingServer.viewport_get_measured_render_time_cpu(view) + RenderingServer.get_frame_setup_time_cpu()
	_spell.timed += 1

func _hear_driver() -> void:
	if _asking >= 0:
		WorkerThreadPool.wait_for_task_completion(_asking)
		_asking = -1

# Where they are, and whether anything's been changed.
func _look_round() -> void:
	var drive: RCDrive = $"../Drive"
	var place := "Building"
	if drive.active:
		place = "Multiplayer" if drive.client else "Test area"
	var size := get_window().size
	var look := "%d x %d, %s" % [size.x, size.y, settings_text()]
	if not _spell or _spell.place != place or _spell.look != look:
		if _spell:
			_settling = maxf(_settling, SETTLING)
		_spell = null
		for spell in _spells:
			if spell.place == place and spell.look == look:
				_spell = spell
		if not _spell:
			_spell = Spell.new()
			_spell.place = place
			_spell.look = look
			_spells.append(_spell)
			if _spells.size() > 40:
				_spells.pop_front()
	if drive.active and drive.client:
		var ping := drive.client.ping()
		_spell.robots = maxi(_spell.robots, drive.client.robots())
		_spell.pings += ping
		_spell.pinged += 1
		_spell.worst_ping = maxi(_spell.worst_ping, ping)

static func settings_text() -> String:
	var said := PackedStringArray()
	for rows: Array in RCSettings.ROWS.values():
		for row: Array in rows:
			said.append("%s %s" % [row[1], RCSettings.said(row)])
	return ", ".join(said)

static func _clock(seconds: float) -> String:
	return "%d min %02d s" % [int(seconds) / 60, int(seconds) % 60]

## Saves it, and shows it in its folder.
func show_file() -> void:
	save()
	OS.shell_show_in_file_manager(ProjectSettings.globalize_path(_path))

func save(ending := "") -> void:
	var file := FileAccess.open(_path + ".part", FileAccess.WRITE) # a crash halfway through mustn't lose the last one
	if not file:
		return
	file.store_string(_text() + "\n" + ending)
	file.close()
	DirAccess.rename_absolute(_path + ".part", _path)

func _text() -> String:
	var program := OS.get_executable_path().get_basename() + ".pck" if OS.has_feature("template") else ""
	var kept := ConfigFile.new()
	kept.load(RCLobby.FILE)
	var text := "BAY 13 REPORT\n\nPlayer: %s\nStarted: %s\nGame: %s, network version %d, Godot %s\n" % [
		kept.get_value("multiplayer", "name", "Player"), _started.replace("T", " "),
		"built " + Time.get_datetime_string_from_unix_time(FileAccess.get_modified_time(program), true) if program else "run from the project",
		RCLink.VERSION, Engine.get_version_info().string]
	var memory := OS.get_memory_info()
	text += "\nTHIS COMPUTER\n  System: %s %s\n  Processor: %s, %d threads\n  Memory: %.0f GB, %.1f free\n" % [
		OS.get_distribution_name(), OS.get_version_alias(), OS.get_processor_name().strip_edges(), OS.get_processor_count(), memory.physical / 1073741824.0, memory.free / 1073741824.0]
	text += "  Graphics: %s (%s), driver %s, %s %s\n" % [RenderingServer.get_video_adapter_name(), RenderingServer.get_video_adapter_vendor(),
		_driver[1] if _asking < 0 and _driver.size() > 1 else "unknown",
		RenderingServer.get_current_rendering_driver_name(), RenderingServer.get_video_adapter_api_version()]
	text += "  Graphics memory in use by the game: %.1f GB\n" % (Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1073741824.0)
	var screen := get_window().current_screen
	var size := DisplayServer.screen_get_size(screen)
	text += "  Monitor: %d x %d at %d Hz\n" % [size.x, size.y, roundi(DisplayServer.screen_get_refresh_rate(screen))]
	text += "\nHOW IT RAN\n"
	for spell in _spells:
		if spell.time > SMALLEST * 1000.0:
			text += spell.text()
	if _bumps:
		text += "\nWORST STUTTERS\n"
		for bump in _bumps:
			text += "  %d ms, %s in, %s\n" % [bump[0], _clock(bump[1]), bump[2]]
	var errors := _ears.text()
	return _nameless(text + "\nERRORS\n" + (errors if errors else "  None\n"))

# Paths can have the name they use on this computer in them.
static func _nameless(text: String) -> String:
	var home := OS.get_environment("USERPROFILE")
	return text.replacen(home.replace("\\", "/"), "~").replacen(home, "~") if home else text

# --- The last time it was played ---

func _clear_old() -> void:
	var files := _files()
	for i in files.size() - KEEP:
		DirAccess.remove_absolute(FOLDER.path_join(files[i]))

# Oldest first: their names are when they started.
static func _files() -> Array[String]:
	var files: Array[String] = []
	for file in DirAccess.get_files_at(FOLDER):
		if file.begins_with("Bay 13 ") and file.ends_with(".txt"):
			files.append(file)
	files.sort()
	return files

# Any report that was never finished is from a game that crashed, or one that's still going.
func _check_last() -> void:
	var found := false
	for file in _files():
		var path := FOLDER.path_join(file)
		if path == _path or file.ends_with(" crashed.txt") or Time.get_unix_time_from_system() - FileAccess.get_modified_time(path) < ABANDONED:
			continue
		var text := FileAccess.get_file_as_string(path)
		if text.contains("\n" + FINISHED):
			continue
		found = true
		text += "\nTHIS ONE DIDN'T CLOSE PROPERLY: it crashed, froze, or was ended from outside.\n\nTHE END OF ITS LOG\n"
		text += _nameless(_log_of(file.trim_prefix("Bay 13 ").trim_suffix(".txt")))
		var out := FileAccess.open(path, FileAccess.WRITE)
		if not out:
			continue
		out.store_string(text)
		out.close()
		DirAccess.rename_absolute(path, path.trim_suffix(".txt") + " crashed.txt")
	if found:
		$"../Builder".say("Bay 13 didn't close properly last time. Reports, in the Esc menu, has the details.")

static func _log_of(started: String) -> String:
	for file in DirAccess.get_files_at("user://logs"):
		var text := FileAccess.get_file_as_string("user://logs".path_join(file))
		if text.contains("Report " + started):
			return text.right(8000)
	return "  Not found\n"
