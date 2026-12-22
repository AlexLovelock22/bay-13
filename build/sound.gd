class_name RCSound
extends RefCounted
## The three groups every sound belongs to, each with its own volume in the settings, and the menus' own sounds.

const WEAPONS := &"Weapons" # and hits, explosions and healing
const ENGINES := &"Engines" # wheels, hoverblades, thrusters and legs
const BAY := &"Bay" # the build gun and menus
const GROUPS := [WEAPONS, ENGINES, BAY]
const VERSIONS := { menu_point = 3, menu_press = 3 } # the ones with more than one recording
const LEVEL := 0.55
## What you hear when you've moved a volume: the group's sound, and how loud the game plays it.
const SAMPLES := { &"Master": ["build_place_1", 0.55, BAY], WEAPONS: ["laser_fire_1", 0.45, WEAPONS], ENGINES: ["thruster", 0.16, ENGINES], BAY: ["build_place_1", 0.55, BAY] }
const SAMPLE_TIME := 0.9 # seconds, as some of them go on for ever

static var _players := {}
static var _sample: AudioStreamPlayer
static var _fading: Tween
static var _pointed := 0

static func setup() -> void:
	for group: StringName in GROUPS:
		if AudioServer.get_bus_index(group) < 0:
			AudioServer.add_bus()
			AudioServer.set_bus_name(AudioServer.bus_count - 1, group)

## From 0 to 1, where 1 is the game as it was mixed. Squared, as half the power doesn't sound like half as loud.
static func set_volume(group: StringName, to: float) -> void:
	setup()
	AudioServer.set_bus_volume_linear(AudioServer.get_bus_index(group), to * to)

## How loud a group is right now, 0 to 1 up a meter that covers 48 decibels.
static func level(group: StringName) -> float:
	var bus := AudioServer.get_bus_index(group)
	if bus < 0:
		return 0.0
	return clampf(1.0 + maxf(AudioServer.get_bus_peak_volume_left_db(bus, 0), AudioServer.get_bus_peak_volume_right_db(bus, 0)) / 48.0, 0.0, 1.0)

## One of the menus' sounds: point, press, open, close, slide, set or no.
static func menu(named: String) -> void:
	if named == "point": # running the mouse down a list shouldn't rattle
		if Time.get_ticks_msec() - _pointed < 35:
			return
		_pointed = Time.get_ticks_msec()
	named = "menu_" + named
	if not is_instance_valid(_players.get(named)):
		var versions := AudioStreamRandomizer.new()
		versions.random_pitch = 1.03
		var many: int = VERSIONS.get(named, 0)
		for i in maxi(many, 1):
			versions.add_stream(i, load("res://audio/%s%s.wav" % [named, "_%d" % (i + 1) if many else ""]))
		_players[named] = _player(versions, BAY, LEVEL)
	_play(_players[named])

## Any sound there is, as loud and as high as it's asked for.
static func play(named: String, group: StringName, loud := 1.0, pitch := 1.0) -> void:
	if not is_instance_valid(_players.get(named)):
		_players[named] = _player(load("res://audio/%s.wav" % named), group, loud)
	_players[named].volume_linear = loud
	_players[named].pitch_scale = pitch
	_play(_players[named])

static func sample(group: StringName) -> void:
	if not is_instance_valid(_sample):
		_sample = _player(null, BAY, 1.0)
	if _fading:
		_fading.kill()
	_sample.stream = load("res://audio/%s.wav" % SAMPLES[group][0])
	_sample.volume_linear = SAMPLES[group][1]
	_sample.bus = SAMPLES[group][2]
	_play(_sample)
	_fading = _sample.get_tree().create_tween().set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	_fading.tween_property(_sample, "volume_linear", 0.0, 0.3).set_delay(SAMPLE_TIME - 0.3)
	_fading.tween_callback(_sample.stop)

# They go on the root, as they mustn't stop when the game does or when a menu goes.
static func _player(stream: AudioStream, group: StringName, loud: float) -> AudioStreamPlayer:
	setup()
	var made := AudioStreamPlayer.new()
	made.stream = stream
	made.bus = group
	made.volume_linear = loud
	made.max_polyphony = 3
	made.process_mode = Node.PROCESS_MODE_ALWAYS
	(Engine.get_main_loop() as SceneTree).root.add_child(made)
	return made

static func _play(player: AudioStreamPlayer) -> void:
	if player.is_inside_tree():
		player.play()
