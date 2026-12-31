class_name RCCurtain
extends CanvasLayer
## What's on screen while something loads: wide sheets of colour glide across, slow right down while it's waiting, drifting a little,
## then pick up again and carry on off the other side with what's behind them ready. The game opens with one (start.gd), and maps
## load behind one.
##
## Files load on other threads, so it keeps moving. What can't be done there stops everything for a moment, so before that the
## drifting eases to a stop by itself, and there's nothing moving to be seen to stop.
##
## This is up before the rest of the game's been read, so it can only name scripts that need little themselves: never RCUi.

const COMING := 1.25 # seconds to get to where it waits
const GOING := 1.05
const QUICK := 0.80 # and both of them, for a map
const RAPID := 0.42 # and if there's nothing to load
const REST := 3.10 # how far it's come when it waits (build/curtain.gdshader), and when it's gone
const GONE := 6.7
const START := -0.72
const EASE_DOWN := 0.45 # for the drifting to stop, and start again
const LEAST := 0.25 # it's up for at least this long, to be read
const FILES := 0.7 # the share of the line that's for loading files
const SLOW := 0.05 # a frame longer than this, and it isn't ready to be seen
const PATIENCE := 2.0 # but it's only given this long to settle down
const LINE := 420.0 # how long the line is, on a screen 1080 high
const PALE := Color(0.905, 0.925, 0.940)
## The sheets' colours (dark, deep, mid, broad and the thin lines), what's written faintly, and how strongly the ground's marked on
## them. The bay's are its steel, the blue and pale paint robots start with, and its amber. The yard's are its moss, grass and rock.
const LOOKS := {
	bay = { sheets = [Color(0.040, 0.058, 0.080), Color(0.115, 0.185, 0.265), Color(0.215, 0.445, 0.720), Color(0.835, 0.865, 0.885), Color(1.0, 0.690, 0.130)],
		faint = Color(0.190, 0.260, 0.335), marked = 0.0 },
	yard = { sheets = [Color(0.048, 0.062, 0.052), Color(0.140, 0.195, 0.150), Color(0.375, 0.465, 0.270), Color(0.815, 0.800, 0.745), Color(1.0, 0.690, 0.130)],
		faint = Color(0.215, 0.275, 0.215), marked = 0.075 },
}

static var _up: RCCurtain

var _sheets := ColorRect.new()
var _look := ShaderMaterial.new()
var _title := Control.new()
var _style: Dictionary
var _says := ""
var _under := ""
var _files := PackedStringArray()
var _asked := false
var _sent := 0 # how many of them have been asked for
var _kept := [] # what's been loaded, until it's in use
var _work: Dictionary # what can only be done with everything stopped, a piece at a time, by what to call it
var _doing := "" # what it says it's doing, roughly
var _said := 0 # and when it last changed
var _opening := false
var _rapid := false
var _coming := 0.0
var _going := 0.0
var _drift := 0.0
var _pace := 1.0 # how fast it's drifting, of what it does when it's free to
var _still := false
var _share := 0.0 # how long the line is, of all it can be
var _aim := 0.0 # and how long it should be, which it catches up with smoothly
var _sounds := {}

## Whether there's one up. It takes every key and click until it starts to leave.
static func is_up() -> bool:
	return is_instance_valid(_up)

## Loads these files behind one that says this, then does the rest of the work, a piece to a frame. With no files, it's over in a
## moment. False if there's one up already.
static func across(says: String, under: String, files: PackedStringArray, work: Dictionary, style := "bay", opening := false) -> bool:
	if is_up():
		return false
	var made := RCCurtain.new()
	_up = made
	made._files = files
	made._work = work
	made._opening = opening
	made._rapid = files.is_empty()
	made._style = LOOKS[style]
	made._says = says
	made._under = under
	(Engine.get_main_loop() as SceneTree).root.add_child.call_deferred(made)
	return true

func _ready() -> void:
	layer = 100
	process_mode = PROCESS_MODE_ALWAYS
	_look.shader = load("res://build/curtain.gdshader")
	_look.set_shader_parameter("dark", 1.0 if _opening else 0.0)
	_look.set_shader_parameter("colors", PackedVector3Array(_style.sheets.map(func(one: Color) -> Vector3: return Vector3(one.r, one.g, one.b))))
	_look.set_shader_parameter("marked", _style.marked)
	if _style.marked:
		_look.set_shader_parameter("ground", load("res://build/curtain_ground.png"))
	_sheets.material = _look
	_sheets.set_anchors_preset(Control.PRESET_FULL_RECT)
	_sheets.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_sheets)
	_title.set_anchors_preset(Control.PRESET_FULL_RECT)
	_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title.draw.connect(_draw_title)
	add_child(_title)
	get_viewport().size_changed.connect(_fit)
	_fit()
	_tell()
	for named: String in ["curtain_come", "curtain_go"]:
		var player := AudioStreamPlayer.new()
		player.stream = load("res://audio/%s.wav" % named)
		player.bus = RCSound.BAY
		player.volume_linear = 0.7 if _opening else 0.45
		player.pitch_scale = 1.6 if _rapid else 1.0
		add_child(player)
		_sounds[named] = player
	_run()

func _fit() -> void:
	_look.set_shader_parameter("view", _sheets.get_viewport_rect().size)

func _input(_event: InputEvent) -> void:
	if _going == 0.0:
		get_viewport().set_input_as_handled()

func _run() -> void:
	await get_tree().process_frame # the first one's long
	_play("curtain_come")
	if _opening:
		_ask()
	await _slide("_coming", RAPID if _rapid else COMING if _opening else QUICK)
	if not _rapid:
		await _load()
	for piece: String in _work:
		_doing = piece
		await get_tree().process_frame # so it's on the screen first
		await _work[piece].call() # some of it takes a few frames
		await get_tree().process_frame
	_doing = "Light and shadow"
	_aim = 1.0
	get_parent().move_child.call_deferred(self, -1) # so it still hears the keys before what's just been added
	var patience := Time.get_ticks_msec() + PATIENCE * 1000.0
	var good := 0
	while good < 5 and Time.get_ticks_msec() < patience: # the first few frames of anything new are slow
		var was := Time.get_ticks_usec()
		await get_tree().process_frame
		good = good + 1 if Time.get_ticks_usec() - was < SLOW * 1e6 else 0
	_kept.clear()
	_look.set_shader_parameter("dark", 0.0)
	_still = false
	_play("curtain_go")
	await _slide("_going", RAPID if _rapid else GOING if _opening else QUICK)
	queue_free()

func _load() -> void:
	if not _opening: # models bring shaders with them, which would make it stutter
		_ask()
	var began := Time.get_ticks_msec()
	while _loaded() < 1.0 or _share < FILES - 0.005 or Time.get_ticks_msec() - began < LEAST * 1000.0:
		await get_tree().process_frame
	_still = true
	while _pace > 0.0:
		await get_tree().process_frame
	for file in _files:
		_kept.append(ResourceLoader.load_threaded_get(file))
	await _warm_up()

func _ask() -> void:
	_asked = true
	if _opening: # the rest follow, in _loaded
		return
	_sent = _files.size()
	for file in _files:
		ResourceLoader.load_threaded_request(file, "", true)

# A shader stops everything for a moment the first time it's used, so they're used here, one to a frame, and the line gets a little longer with each.
func _warm_up() -> void:
	var shaders := _kept.filter(func(one: Resource) -> bool: return one is Shader and (one as Shader).get_mode() == Shader.MODE_SPATIAL)
	for i in shaders.size():
		_doing = "Shaders: " + (shaders[i] as Shader).resource_path.get_file().get_basename().replace("_", " ")
		await get_tree().process_frame
		var look := ShaderMaterial.new()
		look.shader = shaders[i]
		_kept.append(look)
		_aim = lerpf(FILES, 0.95, (i + 1.0) / shaders.size())

func _slide(what: String, seconds: float) -> void:
	while get(what) < 1.0:
		await get_tree().process_frame
		set(what, minf(get(what) + _step() / seconds, 1.0))

# However long a frame really took, nothing jumps.
func _step() -> float:
	return minf(get_process_delta_time(), 1.0 / 30.0)

## How much of it is, from 0 to 1.
func _loaded() -> float:
	var share := 0.0
	var part := []
	var waiting := ""
	# The game opens with these one at a time, on one thread. All at once is half a second quicker, but the graphics driver crashed one time in five:
	# they bring hundreds of pictures with them, and this is being drawn meanwhile, on a thread of its own.
	while _opening and _sent < _files.size() and (_sent == 0 or ResourceLoader.load_threaded_get_status(_files[_sent - 1]) != ResourceLoader.THREAD_LOAD_IN_PROGRESS):
		ResourceLoader.load_threaded_request(_files[_sent])
		_sent += 1
	for file in _files.slice(0, _sent):
		var how := ResourceLoader.load_threaded_get_status(file, part)
		share += part[0] if how == ResourceLoader.THREAD_LOAD_IN_PROGRESS else 1.0 # if it couldn't be, whatever needs it says so
		if how == ResourceLoader.THREAD_LOAD_IN_PROGRESS and not waiting:
			waiting = file
	if waiting and Time.get_ticks_msec() - _said > 90: # long enough to be seen to say something
		_doing = RCMapFiles.called(waiting)
		_said = Time.get_ticks_msec()
	return share / _files.size() if _files else 1.0

func _process(_delta: float) -> void:
	var step := _step()
	_pace = move_toward(_pace, 0.0 if _still else 1.0, step / EASE_DOWN)
	_drift += step * smoothstep(0.0, 1.0, _pace)
	if _asked and not _kept and _going == 0.0:
		_aim = maxf(_aim, _loaded() * FILES)
	_share = move_toward(_share, _aim, step * 1.6)
	_tell()
	_title.queue_redraw()

func _tell() -> void:
	# In fast and slowing all the way, then off slowly and faster: one long movement with a pause in it.
	var travel := lerpf(START, REST, 1.0 - pow(1.0 - _coming, 3.2))
	if _going > 0.0:
		travel = lerpf(REST, GONE, pow(_going, 2.4))
	_look.set_shader_parameter("travel", travel + _drift * 0.012)
	_look.set_shader_parameter("drift", _drift)

# What it says, low on the left, and a thin line for how far it's got.
func _draw_title() -> void:
	var seen := smoothstep(0.55, 1.0, _coming)
	var leaving := smoothstep(0.0, 0.42, _going)
	if seen <= 0.0 or leaving >= 1.0:
		return
	var view := _title.size
	var tall := view.y / 1080.0
	var at := Vector2(110.0 - 46.0 * pow(1.0 - seen, 2.0) + 90.0 * leaving * leaving, 0)
	_title.modulate.a = seen * (1.0 - leaving)
	_title.draw_set_transform(Vector2(at.x * tall, view.y - 128.0 * tall), 0.0, Vector2.ONE * tall)
	var big := RCLettering.font(600, 100)
	var small := RCLettering.font(400, 100)
	_title.draw_string(big, Vector2(-5, -34), _says, HORIZONTAL_ALIGNMENT_LEFT, -1, 92, PALE)
	if _under:
		_title.draw_string(small, Vector2(0, -136), _under, HORIZONTAL_ALIGNMENT_LEFT, -1, 27, _style.sheets[4])
	if _rapid:
		return
	_title.draw_rect(Rect2(0, 0, LINE, 3), Color(PALE, 0.16))
	_title.draw_rect(Rect2(0, 0, LINE * _share, 3), PALE)
	_title.draw_string(small, Vector2(0, 34), _doing, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, _style.faint)

func _play(named: String) -> void:
	_sounds[named].play()

func _exit_tree() -> void:
	if _up == self:
		_up = null
