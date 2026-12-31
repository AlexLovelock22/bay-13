class_name RCDrive
extends Node3D
## Takes the robot that was built to the test area (the map in build/arena.gd, with targets) and drives it there: the player's controls, chase camera
## and sounds. T goes and comes back. build/arena.gd runs the match; all this gives it is the player's controls.
## The numbers to tune are here, under Tune.

@export var tune := RCTuning.new() ## How robots and weapons behave (build/tuning.gd).
@export_group("Sound")
@export_range(0.0, 4.0) var sound_volume := 1.0 ## Wheels, hoverblades, thrusters and legs together (1 = as in RC26).
@export_range(0.0, 4.0) var weapon_volume := 1.0 ## 1 = as in RC26.
@export_group("Camera")
@export var camera_distance := 1.0
@export var camera_height := 0.6

signal fought ## They're back from the tutorial's fight, whether or not they saw it through.

var active := false
var client: RCClient # if this is a match on a server
var arena: RCArena # made the first time it's needed, for testing and matches both
var controls := RCControls.new()
var robot: RCRobot: # the player's. Null for a moment after it's destroyed
	get: return _mine.robot if _mine else null
var weapons: RCWeapons: # and its guns
	get: return _mine.robot.guns if _mine and _mine.robot else null
var heard: RCRobot: # the one whose engines you hear: yours, or the one you're watching
	get: return watcher.robot() if is_watching() else robot if robot or not _after else _after.robot()
var watcher: RCSpectator # in a match: a bot can take your place in it
var fight: RCFirstFight # the tutorial's, in place of the targets
var _after: RCKillCam # and who you see when you've been destroyed
var _hits: RCHitView # F4: what shots really hit
var _fx: RCEffects
var sky := false # looking round from the sky, with the robot left where it is. Only on your own
var sky_speed := 100.0 # m/s: the wheel changes it, and it's kept for next time
var _was_flying := Vector3.ZERO # the camera's speed, acceleration and braking, for building
const HAZE := Color(0.66, 0.73, 0.80) # over the river map, at the horizon. maps/haze.gdshaderinc has it too, and how thick it is
const VEILED := Color(0.82, 0.85, 0.875) # and where the sky's veiled: RCArena.DAY
var _was_ambient := 0.0
var _was_ambient_color := Color.WHITE
var _was_far := 0.0
var _painted := true # the river map's sky: the painted one, or the photo it's made from (K)
var _daylight: Sky # over the river map, in place of space
var _was_sky: Sky
var _mine: RCArena.Entry

@onready var _builder: RCBuilder = $"../Builder"
@onready var _camera: Camera3D = $"../Camera"
var _crosshair := RCCrosshair.new()
var sights := CanvasLayer.new()
var _status := RCStatus.new()
var _numbers := RCDamageNumbers.new()
var _tower_hud: RCTowerHud
var _probe := PhysicsShapeQueryParameters3D.new()
var _firing := false
var _second := false # right click held
var _whole := 0.0 # the share of the robot's health there was, to feel it being hit
var _leaving := 0.0 # seconds the controller's button for it has been held
const LEAVE_HOLD := 0.7
var _zoom := 1.0
var _zoom_wanted := 1.0
var _height := 0.6
var _height_wanted := 0.6
var _pivot := Vector3.ZERO
var _shake := 0.0
var _shake_age := 1.0
var _shake_phase := Vector3.ZERO
var _was_view := Transform3D()
var _was_sensitivity := 0.15
var _scoped := false
var _scope := 0.0 # eases from 0 to 1
var _scope_power := 1.0 # the zoom of the guns it was last for
var _hidden: Array[Node3D] = [] # the hangar, while in the test area

func _ready() -> void:
	process_priority = 50 # after the camera, before the pad's reflection
	Engine.physics_ticks_per_second = 120
	var ball := SphereShape3D.new()
	ball.radius = 0.15
	_probe.shape = ball
	_probe.collision_mask = RCRobot.WORLD_LAYER | RCRobot.EDGE_LAYER
	var sound := RCDriveAudio.new()
	sound.drive = self
	add_child(sound)
	add_child(sights)
	sights.add_child(_numbers)
	_crosshair.drive = self
	_crosshair.hide()
	sights.add_child(_crosshair)
	_status.drive = self
	sights.add_child(_status)
	if RCMover.can():
		sights.add_child(RCMover.new(self))
	# Several guns and hits at once add up to more than full volume.
	if AudioServer.get_bus_effect_count(0) == 0:
		AudioServer.add_bus_effect(0, AudioEffectHardLimiter.new())
	_set_running(false)

# --- Coming and going ---

## The same as start, behind a curtain, which is only there a moment if the map's been loaded already. What's to be done first is done once that's across.
func go(online: RCClient = null, first := Callable(), teaching := false) -> void:
	if active and not online or not _builder.has_seat():
		return
	if online: # it hears nothing until it has a map to put it on
		get_tree().multiplayer_poll = false
		online.process_mode = Node.PROCESS_MODE_DISABLED
	while RCCurtain.is_up():
		await get_tree().process_frame
	var work := func() -> void:
		if first: # in the same breath, or the garage thinks nobody's gone anywhere and opens again
			first.call()
		start(online, teaching)
		if online:
			online.process_mode = Node.PROCESS_MODE_INHERIT
			get_tree().multiplayer_poll = true
	RCCurtain.across("Breaker's Yard", online.mode().name.capitalize() if online else "Your first fight" if teaching else "Test area", PackedStringArray() if arena else RCMapFiles.LIST,
		{ "Putting the yard together": _make_arena, "Everyone's robots" if online else "Your robot": work }, "yard")

## In the test area, or in a match on a server. Both are on RCModes.MAP.
func start(online: RCClient = null, teaching := false) -> void:
	if active or not _builder.has_seat():
		return
	_builder.set_active(false)
	$"../Pad".set_active(false)
	for node in get_parent().get_children():
		if node is Node3D and node.visible and not node in [self, _builder, _camera, $"../Lightmap"]:
			node.hide()
			_hidden.append(node)
	_make_arena()
	_set_sky(true)
	RCHangarStore.put_away($"../Hangar")
	client = online
	arena.hurts = client == null
	arena.open()
	controls = RCControls.new()
	if client:
		_mine = arena.join(client.design, client.team, client.place, controls)
		client.mine = _mine
		client.arena = arena
		client.dealt.connect(_numbers.add)
		if client.bases:
			client.tower_dealt.connect(func(tower: RCCells, amount: float, where: Vector3) -> void: _numbers.add_to_tower(null, amount, where, tower))
			_tower_hud = RCTowerHud.new(arena, true)
			sights.add_child(_tower_hud) # under the match's own, so its marks don't cover the lists
		sights.add_child(client.hud)
		client.hud.going_home.connect(_go_home)
		watcher = RCSpectator.new(self, client)
		sights.add_child(watcher)
		_after = RCKillCam.new(client)
	elif teaching:
		_mine = arena.join(_builder.design.connected(), RCArena.YOURS, arena.test_start(), controls)
		fight = RCFirstFight.new(self, _mine)
		fight.won.connect(_go_home)
		sights.add_child(fight)
	else:
		_mine = arena.join(_builder.design.connected(), RCArena.YOURS, arena.test_start(), controls)
		arena.put_targets(_builder.design.connected())
		arena.put_towers(RCTiers.of_rank(_builder.design.rank), [RCArena.FOES, RCTower.NOBODY, RCTower.NOBODY]) # to try taking one off them too
		arena.put_bases(RCTiers.of_rank(_builder.design.rank))
		for tower in arena.cells:
			tower.hurt_by.connect(_numbers.add_to_tower.bind(tower))
		_tower_hud = RCTowerHud.new(arena)
		sights.add_child(_tower_hud)
	_on_spawned(_mine)
	_was_view = _camera.global_transform
	_camera.set_active(false)
	_was_sensitivity = _camera.sensitivity
	_scoped = false
	_scope = 0.0
	aim_lens()
	_camera._yaw = 180.0 + rad_to_deg(_mine.place.basis.get_euler().y)
	_camera._pitch = -10.0
	_camera._turn(0, 0)
	_shake = 0.0
	_pivot = _seat()
	_firing = false
	_second = false
	_leaving = 0.0
	_whole = 0.0
	active = true
	_crosshair.show()
	_set_running(true)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _make_arena() -> void:
	if arena:
		return
	_fx = RCEffects.new()
	_fx.shaken.connect(shake)
	arena = RCArena.new(tune, _fx, RCModes.MAP)
	arena.spawned.connect(_on_spawned)
	add_child(arena)

## The same as stop, behind a curtain. What's to be done after that is done before it leaves.
func back(after := Callable()) -> void:
	while RCCurtain.is_up():
		await get_tree().process_frame
	RCCurtain.across("Bay 13", "", PackedStringArray(), { "The bay": func() -> void:
		stop()
		if after:
			after.call() })

# The match is over. Only once, whatever they click.
func _go_home() -> void:
	if not RCCurtain.is_up():
		back()

func stop() -> void:
	if not active:
		return
	active = false
	_camera.pointing = false
	if client and not get_parent()._settings.is_open(): # the result had a pointer
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if is_watching():
		_watch(false)
	if sky:
		_toggle_sky()
	if watcher:
		watcher.queue_free()
		watcher = null
	_after = null
	if _hits:
		_hits.free()
		_hits = null
	_fx.watching = false
	_fx.with = null
	if client:
		client.leave()
		client = null
	_set_running(false)
	_crosshair.hide()
	_numbers.clear()
	if _tower_hud: # out of the way at once, as the towers it's about are gone before this frame's over
		sights.remove_child(_tower_hud)
		_tower_hud.queue_free()
		_tower_hud = null
	var taught := fight != null
	if fight:
		fight.free()
		fight = null
	arena.leave(_mine)
	_mine = null
	_fx.me = null
	arena.close()
	_set_sky(false)
	RCHangarStore.fetch()
	RCModels.light(null)
	for node in _hidden:
		node.show()
	_hidden.clear()
	$"../Pad".set_active(true)
	_camera.fov = RCSettings.lens("bay_view")
	_camera.sensitivity = _was_sensitivity
	_camera.stick_slow = 1.0
	_camera.global_transform = _was_view
	_camera.set_active(true)
	_builder.set_active(true)
	if taught:
		fought.emit()

# The player's robot is new, or back after being destroyed.
func _on_spawned(entry: RCArena.Entry) -> void:
	if entry == _mine:
		_fx.me = entry.robot
		var was_away := _after != null and _after.on
		if was_away:
			_after.end()
			if not is_watching():
				_fx.watching = false
				_fx.with = null
		if client and (client.turned or was_away) and not is_watching(): # a new round, on the other side, or back from looking at somebody else
			client.turned = false
			_camera._yaw = 180.0 + rad_to_deg(entry.place.basis.get_euler().y)
			_camera._pitch = -10.0
			_pivot = _seat()
		entry.robot.guns.hit.connect(_crosshair.show_hit)
		entry.robot.guns.dealt.connect(_numbers.add)

# Up into the sky, high over the middle, to fly round and look at the map from above. And back down to the robot.
func _toggle_sky() -> void:
	sky = not sky
	if sky:
		_camera.global_transform = Transform3D(Basis(), arena.position + Vector3(0, 540, 580) * RCRiver.EXTENT * RCRiver.bigger() / 424.0).looking_at(arena.position + Vector3(0, 25, 50))
		_camera.fov = 70.0
		_fly(true, sky_speed)
	else:
		_fly(false)
		if robot:
			_get_behind(robot)

# Lets the camera go where the keys send it, or stops that.
func _fly(on: bool, speed := 0.0) -> void:
	if on:
		_camera.sensitivity = _was_sensitivity
		_camera.stick_slow = 1.0
		_was_flying = Vector3(_camera.speed, _camera.acceleration, _camera.braking)
		_camera.speed = speed
		_camera.acceleration = 1e9 # it goes and stops at once
		_camera.braking = 1e9
		_camera.set_active(true)
	else:
		_camera.set_active(false)
		_camera.speed = _was_flying.x
		_camera.acceleration = _was_flying.y
		_camera.braking = _was_flying.z
		aim_lens()

func fly_speed() -> float:
	return _camera.speed

func _get_behind(who: RCRobot) -> void:
	_camera._yaw = rad_to_deg(who.body.global_basis.get_euler().y) + 180.0
	_camera._pitch = -10.0
	_camera._turn(0, 0)

# --- Watching ---

func is_watching() -> bool:
	return watcher != null and watcher.on

# A bot has your robot, and you've only the camera. Or you have it back.
func _watch(on: bool) -> void:
	_firing = false
	_second = false
	_scoped = false
	_scope = 0.0
	if on:
		if robot:
			robot.set_unseen(false)
		watcher.begin()
		aim_lens()
	else:
		if sky:
			_watch_free(false)
		watcher.end()
		controls.firing = false
		controls.reload = false
		controls.flip = false
		_fx.with = null
		if robot:
			_get_behind(robot)
			_pivot = _seat(robot)
	_fx.watching = on
	_crosshair.visible = not on
	_numbers.visible = not on

func _watch_free(on: bool) -> void:
	sky = on
	watcher.fly(on)
	if on:
		_fly(true, watcher.speed)
	else:
		watcher.speed = _camera.speed
		_fly(false)

# The next one along, or back to following one.
func _watch_next(way: int) -> void:
	if sky:
		_watch_free(false)
	else:
		watcher.next(way)
	if watcher.robot():
		_get_behind(watcher.robot())
		_pivot = _seat(watcher.robot())

# What the keys do instead while you're watching. False if it's one that does what it always does.
func _heard_watching(event: InputEvent) -> bool:
	if RCKeys.is_it(event, "sky") or RCGamepad.is_press(event, [JOY_BUTTON_Y]): # there's nothing to flip
		_watch_free(not sky)
	elif RCKeys.is_it(event, "fire"):
		_watch_next(1)
	elif RCKeys.is_it(event, "second"):
		_watch_next(-1)
	else:
		return ["reload", "flip", "spot"].any(func(what: String) -> bool: return RCKeys.is_it(event, what))
	return true

# A pale, hazy day out on the map, and space round the hangar.
func _set_sky(day: bool) -> void:
	var environment: Environment = $"../Environment".environment
	if not _was_sky:
		_was_sky = environment.sky
		_was_ambient = environment.ambient_light_energy
		_was_ambient_color = environment.ambient_light_color
		_daylight = Sky.new()
		var look := ShaderMaterial.new() # a photo of a cloudy sky
		look.shader = load("res://maps/river_sky.gdshader")
		look.set_shader_parameter("photo", _sky_photo())
		look.set_shader_parameter("noise", load("res://maps/textures/ground_noise.png"))
		_daylight.sky_material = look
		_daylight.process_mode = Sky.PROCESS_MODE_QUALITY
		_daylight.radiance_size = Sky.RADIANCE_SIZE_32
	environment.sky = _daylight if day else _was_sky
	if not _was_far:
		_was_far = _camera.far
	_camera.far = 7000.0 if day else _was_far # to the mountains round the map
	environment.ambient_light_energy = RCArena.DAY[arena.map][3] if day else _was_ambient
	environment.ambient_light_color = RCArena.DAY[arena.map][2] if day else _was_ambient_color
	environment.fog_enabled = day
	environment.adjustment_enabled = not day # the bay's colours are stronger; the yard's are as they come
	var veil: float = RCArena.DAY[arena.map][6] if day else 0.0
	(_daylight.sky_material as ShaderMaterial).set_shader_parameter("veil", veil)
	environment.fog_light_color = VEILED if veil > 0.5 else HAZE
	environment.fog_light_energy = 1.0
	environment.fog_mode = Environment.FOG_MODE_EXPONENTIAL # as maps/haze.gdshaderinc
	environment.fog_density = 0.00042 * (RCArena.DAY[arena.map][5] if day else 1.0)
	environment.fog_sun_scatter = 0.0
	environment.fog_sky_affect = 0.0
	# The canyon's contact shading is baked in, and robots there have RCRobot.shade_ground() instead: the real thing's slow.
	environment.ssao_enabled = not day and RCSettings.value("contact")
	RCMotionBlur.use(_camera, RCSettings.value("blur") if day else 0.0)
	get_viewport().positional_shadow_atlas_size = RCSettings.lamp_shadows(day)
	get_viewport().use_occlusion_culling = false # the canyon's Hider: costs more than it saves until there are trees and grass to hide

func _sky_photo() -> Texture2D:
	return load("res://maps/textures/sky_painted.webp" if _painted else "res://maps/textures/sky.webp")

# The painted sky, or the photo it's made from, to compare them. The river's reflections too.
func _swap_sky() -> void:
	_painted = not _painted
	(_daylight.sky_material as ShaderMaterial).set_shader_parameter("photo", _sky_photo())
	if RCRiver.water_look:
		RCRiver.water_look.set_shader_parameter("photo", _sky_photo())

func _set_running(on: bool) -> void:
	set_process(on)
	set_physics_process(on)

## What the one you're driving is called.
func robot_name() -> String:
	return _builder.robot_name()

# --- Controls ---

func _input(event: InputEvent) -> void: # which key is which is in build/keys.gd
	if not event.is_pressed() or event.is_echo() or not (event is InputEventKey or event is InputEventMouseButton or event is InputEventJoypadButton) or get_parent()._settings.is_typing() or RCChatBox.typing:
		return
	var looking := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	if event is InputEventMouseButton and not looking: # the click that brings the mouse back doesn't shoot
		return
	if client and client.over and RCGamepad.is_press(event, [JOY_BUTTON_A]):
		_go_home()
	elif event is InputEventJoypadButton and not looking:
		return
	elif watcher and client and event is InputEventKey and watcher.is_code(event.keycode):
		_watch(not watcher.on)
		RCSound.menu("open" if watcher.on else "close")
	elif is_watching() and client and _heard_watching(event):
		pass
	elif not active:
		if not RCKeys.is_it(event, "test_area") or _camera.held and ($"../Lobby".is_open() or $"../Garage".is_open()):
			return
		go()
	elif RCKeys.is_it(event, "leave"):
		back()
	elif RCKeys.is_it(event, "reload") and weapons and weapons.has_rails():
		controls.reload = true
		if client:
			client.reloaded()
	elif RCKeys.is_it(event, "reload") or RCKeys.is_it(event, "flip"):
		controls.flip = true
	elif RCKeys.is_it(event, "sky") and not client:
		_toggle_sky()
	elif RCKeys.is_it(event, "swap_sky") and _daylight and $"../Environment".environment.sky == _daylight:
		_swap_sky()
	elif RCKeys.is_it(event, "hitboxes"):
		_show_hits()
	elif not looking:
		return
	elif _after and _after.on and (RCKeys.is_it(event, "fire") or RCKeys.is_it(event, "second")):
		var was := client.following
		_after.next(1 if RCKeys.is_it(event, "fire") else -1)
		if client.following != was and _after.robot():
			_look_at_next(_after.robot())
	elif RCKeys.is_it(event, "spot") and client:
		client.hud.spot()
	elif RCKeys.is_it(event, "map") and client:
		client.hud.map.toggle()
	elif RCKeys.is_it(event, "fire"):
		_firing = true
	elif RCKeys.is_it(event, "second"):
		_scoped = weapons != null and weapons.zoom() > 1.0
		_second = true
	elif RCKeys.is_it(event, "closer") or RCKeys.is_it(event, "further"):
		var notch := 1 if RCKeys.is_it(event, "closer") else -1
		if sky:
			_camera.speed = clampf(_camera.speed * pow(1.2, notch), 3.0, 1000.0)
			if not is_watching():
				sky_speed = _camera.speed
		else:
			_zoom_wanted = clampf(_zoom_wanted - notch * 0.1, 0.6, 2.0)
	elif RCKeys.is_it(event, "view_up") or RCKeys.is_it(event, "view_down"):
		_height_wanted = clampf(_height_wanted + (0.1 if RCKeys.is_it(event, "view_up") else -0.1), 0.0, 2.0)
	else:
		return
	get_viewport().set_input_as_handled()

func _physics_process(delta: float) -> void:
	if is_watching():
		if client: # it's gone a moment before the curtain's across
			watcher.step(delta)
			client.step(delta, robot, controls)
		arena.step(delta)
		return
	controls.throttle = RCKeys.axis("ahead", "back")
	controls.steer = RCKeys.axis("right", "left")
	controls.climb = RCKeys.axis("higher", "lower_down")
	if sky or client and (client.is_held() or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED): # nothing stops while a menu's open, so don't drive from behind it
		controls.throttle = 0.0
		controls.steer = 0.0
		controls.climb = 0.0
	if client:
		client.step(delta, robot, controls)
	elif fight:
		fight.step(delta)
	arena.step(delta)

func _process(delta: float) -> void:
	_camera.pointing = client != null and client.over # the button on the result
	if client and client.over and client.left <= 0.0:
		_go_home()
	var looking := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	if not _camera.is_processing(): # it does it itself while it's flying
		_camera.turn_by_stick(delta)
	_leaving = _leaving + delta if looking and RCGamepad.any_down(RCKeys.pads("leave")) else 0.0
	if _leaving >= LEAVE_HOLD:
		_leaving = 0.0
		_go_home()
	if not looking or not RCKeys.held("fire"):
		_firing = false
	if not looking or not RCKeys.held("second"):
		_scoped = false
		_second = false
	_fx.volume = weapon_volume
	if is_watching():
		_fx.with = watcher.robot() if client else null
	arena.draw(delta)
	if is_watching():
		if not sky:
			_camera._turn(0, 0)
			if watcher.robot() and client:
				_chase(watcher.robot(), delta)
		if client:
			arena.act(delta) # the bot's said where the guns aim
		return
	if sky:
		controls.view = _camera.global_transform
		controls.firing = false
		controls.second = false
		return
	if robot:
		var whole := robot.wholeness()
		if whole < _whole - 0.002: # a shield can go up and down by a hair
			RCGamepad.buzz(0.25, 0.3 + (_whole - whole) * 3.0, 0.15)
		_whole = whole
		_move_camera(delta)
	else:
		_whole = 0.0 # so the next one doesn't start with a buzz
		controls.reload = false
		controls.flip = false
		_camera._turn(0, 0)
		if _after and _after.on:
			_look_after(delta)
	controls.view = _camera.global_transform
	var held := client != null and client.is_held()
	controls.firing = _firing and not held
	controls.second = _second and not held
	arena.act(delta)
	_shake_camera(delta)

func _show_hits() -> void:
	if _hits:
		_hits.queue_free()
		_hits = null
	else:
		_hits = RCHitView.new(arena)
		add_child(_hits)

# --- Camera ---

const SIGHTS := 0.5625 # half the view's height through sights that don't magnify, 1 m off: RC26's 90 degrees across, at 16:9

func _seat(who := robot) -> Vector3:
	return who.at * RCGrid.cell_to_godot(Vector3(who.design.seat.cell))

# While you wait to come back. The camera stays where it was if there's nobody to follow.
func _look_after(delta: float) -> void:
	var anew := _after.step(delta)
	var who := _after.robot()
	_fx.watching = who != null
	_fx.with = who
	if not who:
		return
	if anew:
		_look_at_next(who)
	_chase(who, delta)

func _look_at_next(who: RCRobot) -> void:
	_scoped = false
	_scope = 0.0
	aim_lens()
	_get_behind(who)
	_pivot = _seat(who)

## RC26's chase camera: further back and higher for bigger robots, and it looks over the robot rather than at it.
func _move_camera(delta: float) -> void:
	var power := weapons.zoom()
	if power > 1.0:
		_scope_power = power
	_scope = move_toward(_scope, float(_scoped and power > 1.0), delta / 0.18)
	robot.set_unseen(scoped() > 0.5)
	aim_lens()
	_camera._turn(0, 0) # without the last frame's shake
	var behind := _chase(robot, delta)
	_camera.global_position = behind.lerp(_pivot + robot.at.basis * robot.lookout(), scoped())

# Puts the camera behind a robot, and says where that is.
func _chase(who: RCRobot, delta: float) -> Vector3:
	_zoom = lerpf(_zoom, _zoom_wanted, minf(delta * 10.0, 1.0))
	_height = lerpf(_height, _height_wanted * camera_height / 0.6, minf(delta * 10.0, 1.0))
	_pivot = _pivot.lerp(_seat(who), 1.0 - exp(-lerpf(8.0, 20.0, _scope) * delta))
	var over := 0.0 if who != robot or is_watching() else 1.0 # there's nothing to aim at, so the robot itself is in the middle
	var from := _pivot + Vector3.UP * (1.5 + who.extent * 0.4) * lerpf(0.5, 1.0, over)
	var back := _camera.global_basis.z * (6.0 + who.extent * 1.6) * camera_distance * _zoom * lerpf(1.25, 1.0, over)
	var lift := _camera.global_basis.y * (0.8 + who.extent * 0.35) * _height * camera_distance * _zoom * over
	# Pull in front of anything in the way.
	_probe.transform = Transform3D(Basis(), from)
	_probe.motion = back + lift
	var clear := get_world_3d().direct_space_state.cast_motion(_probe)
	_camera.global_position = from + (back + lift) * (clear[0] if clear else 1.0)
	return _camera.global_position

## How wide the view is. The player picks how wide it is over the robot, but sights show the same to everyone.
func aim_lens() -> void:
	var wide := tan(deg_to_rad(RCSettings.lens("view")) / 2.0)
	var half := pow(wide, 1.0 - scoped()) * pow(SIGHTS / _scope_power, scoped())
	_camera.fov = rad_to_deg(2.0 * atan(half))
	_camera.sensitivity = _was_sensitivity * half / wide * lerpf(1.0, RCSettings.value("zoomed"), scoped()) # so aiming feels the same zoomed in
	_camera.stick_slow = half / wide * lerpf(1.0, RCSettings.value("pad_zoomed"), scoped())

## How far into the sights you are, 0 to 1.
func scoped() -> float:
	return smoothstep(0.0, 1.0, _scope)

## How many times closer things look now.
func zoom() -> float:
	return pow(_scope_power, scoped())

const SHAKE_TIME := 0.25
var _shake_time := SHAKE_TIME

## A quick wobble of this many degrees that dies away, with a small kick up like recoil.
func shake(strength: float, time := SHAKE_TIME) -> void:
	var left := _shake * pow(clampf(1.0 - _shake_age / _shake_time, 0.0, 1.0), 2.0)
	_shake = maxf(strength, left)
	_shake_time = time
	_shake_age = 0.0
	RCGamepad.buzz(0.12 + strength * 0.2, strength * 0.18, minf(time, 0.2))
	_shake_phase = Vector3(randf(), randf(), randf()) * TAU

func _shake_camera(delta: float) -> void:
	_shake_age += delta
	var left := clampf(1.0 - _shake_age / _shake_time, 0.0, 1.0)
	if left <= 0.0:
		return
	var amount := _shake * left * left * _camera.fov / RCSettings.lens("view")
	var phase := TAU * 16.0 * _shake_age
	_camera.rotation_degrees += Vector3(0.6 * sin(phase + _shake_phase.x) + 0.5 * left, 0.5 * sin(phase * 1.3 + _shake_phase.y), 0.35 * sin(phase * 0.8 + _shake_phase.z)) * amount
