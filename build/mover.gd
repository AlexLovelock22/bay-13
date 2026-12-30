class_name RCMover
extends Control
## Moves about what stands in the yard (RCYard.things: containers, drums, scrap, rocks), in the test area. E starts and stops it. You fly, look at a thing and
## click to pick it up, and it goes where you look until you click again. Q opens a case of more to put out (build/prop_case.gd). Every change is written to maps/yard_layout.json at once, so it's only there
## when the game's run from its project. The ground, the grass and the shadows know nothing of it until "Update yard.bat" is run.

const START := KEY_E
const CASE := KEY_Q
const LOOKS := KEY_L
const FAR := 1500.0
const NEAR := 4.0 # metres off its middle that will still do
const NAMES := { "ContainerOpen": "Open container", "Drum": "Oil drum", "DrumBeaten": "Oil drum", "DrumPallet": "Pallet of drums", "DrumSpill": "Knocked-over drums", "Tank": "Fuel tank",
	"Heap": "Scrap heap", "ScrapPlates": "Stack of plates", "ScrapBits": "Bits of scrap", "Rock": "Boulder", "Crag": "Big rock", "Ledge": "Rock ledge", "CargoCrate": "Crate", "CargoLong": "Long crate",
	"CargoTank": "Cargo tank", "CargoMachine": "Machine", "CargoStack": "Stack of crates", "CargoBurst": "Burst crate" }
const GROWS := ["Rock", "Crag", "Ledge", "Heap", "ScrapBits"] # what can be made bigger and smaller
const SIDE_NAMES := { "both": "on both sides", "left": "on the left only", "right": "on the right only" }

var on := false
var speed := 40.0 # m/s: the wheel changes it, and it's kept for next time
var _drive: RCDrive
var _keys := RCKeyHints.new()
var _case := RCPropCase.new(self)
var _looks := RCLookPanel.new(self)
var _aimed := -1 # which of RCYard.things you're looking at
var _side := 1.0 # and which side's
var _held := -1
var _was := {} # what's held, as it was. Nothing if it's a new one
var _off := Vector2.ZERO # from the spot you're looking at to its middle, so it doesn't jump when it's picked up
var _done := [] # what can be undone, last of all the newest: each is a list of [number, what it was, what it became]
var _undone := []
var _meshes := {} # mesh -> its triangles
var _ray := PhysicsRayQueryParameters3D.new()
var _glow := StandardMaterial3D.new()
var _says := ""
var _says_for := 0.0

## Only from the project: there's nothing to write to in a released game.
static func can() -> bool:
	return OS.has_feature("editor")

func _init(drive: RCDrive) -> void:
	_drive = drive
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_preset(PRESET_FULL_RECT)
	_ray.collision_mask = RCRobot.WORLD_LAYER
	_glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_glow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	add_child(_keys)
	add_child(_case)
	add_child(_looks)
	_case.picked.connect(_take_out)

func _process(delta: float) -> void:
	visible = _drive.active and not _drive.client
	if on and not (visible and _drive.sky): # gone back to the robot, or to the bay
		_case.close()
		_looks.close()
		_stop()
	_show_keys()
	if not visible:
		return
	_says_for -= delta
	if on and _drive.sky:
		speed = _drive._camera.speed
	if on:
		if _case.visible or _looks.visible:
			pass
		elif _held < 0:
			_aim()
		else:
			_carry()
	queue_redraw()

func _input(event: InputEvent) -> void:
	if not visible or RCChatBox.typing or not event.is_pressed() or event.is_echo() or _looks.visible or Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	var code := RCKeys.code_of(event)
	if code == START:
		if on:
			_drive._toggle_sky() # and _process does the rest
		else:
			_start()
	elif not on:
		return
	elif code == KEY_Z and event.ctrl_pressed and not event.shift_pressed:
		_go_back(_done, _undone, 1)
	elif code == KEY_Y and event.ctrl_pressed or code == KEY_Z and event.ctrl_pressed:
		_go_back(_undone, _done, 2)
	elif code == CASE:
		_let_go()
		_point_at(-1)
		_case.open()
	elif code == LOOKS:
		_let_go()
		_point_at(-1)
		_looks.open()
	elif code == RCKeys.LMB:
		if _held >= 0:
			_put_down()
		elif _aimed >= 0:
			_pick_up(_aimed, RCYard.things[_aimed].duplicate(true))
	elif code == RCKeys.RMB:
		_let_go()
	elif code == KEY_C:
		if _held < 0 and _aimed >= 0:
			var number := _next()
			RCYard.things[number] = RCYard.things[_aimed].duplicate(true)
			_stand(number)
			_pick_up(number, {})
	elif code in [KEY_X, KEY_DELETE]:
		_delete()
	elif code == KEY_M:
		if _held < 0 and _aimed >= 0:
			_mirror()
	elif _held >= 0 and code in [RCKeys.WHEEL_UP, RCKeys.WHEEL_DOWN] and event.alt_pressed:
		_resize(1 if code == RCKeys.WHEEL_UP else -1)
	elif _held >= 0 and code in [RCKeys.WHEEL_UP, RCKeys.WHEEL_DOWN]:
		_turn((1.0 if event.ctrl_pressed else 5.0) * (1.0 if code == RCKeys.WHEEL_UP else -1.0))
	elif _held >= 0 and code == KEY_R:
		_turn(90.0)
	else:
		return
	get_viewport().set_input_as_handled()

# --- Coming and going ---

func _start() -> void:
	on = true
	if _drive.sky:
		speed = _drive._camera.speed
	else: # from where you are
		_drive.sky = true
		_drive._camera.fov = 70.0
		_drive._fly(true, speed)
	_drive._crosshair.hide()
	RCSun.stop(_drive.arena)
	RCSound.menu("open")

func _stop() -> void:
	if _held >= 0:
		_put_down()
	_point_at(-1)
	on = false
	_drive._crosshair.visible = _drive.active
	RCSound.menu("close")

# --- Looking ---

# The thing in the middle of the view, if the ground or the ship isn't in front of it.
func _aim() -> void:
	var camera := _drive._camera
	var from := camera.global_position
	var way := -camera.global_basis.z
	var nearest := FAR
	var hit := _look()
	if hit:
		nearest = from.distance_to(hit.position) + 1.0 # what it bumps into is only roughly its shape
	var found := Vector2i(-1, 0)
	for key: Vector2i in _drive.arena.stood:
		for node: MeshInstance3D in _drive.arena.stood[key][0]:
			var back := node.global_transform.affine_inverse()
			var start := back * from
			var along := (back.basis * way).normalized()
			var box := node.mesh.get_aabb()
			if not box.has_point(start) and box.intersects_ray(start, along) == null:
				continue
			if not _meshes.has(node.mesh):
				_meshes[node.mesh] = node.mesh.generate_triangle_mesh()
			var touched: Dictionary = _meshes[node.mesh].intersect_ray(start, along)
			if touched:
				var far := from.distance_to(node.global_transform * touched.position)
				if far < nearest:
					nearest = far
					found = key
	if found.x < 0 and hit: # nothing right there, but some are mostly gaps
		var at: Vector3 = _drive.arena.scene.global_transform.affine_inverse() * hit.position
		var near := NEAR
		for key: Vector2i in _drive.arena.stood:
			var one: Dictionary = RCYard.things[key.x]
			var off := Vector3(one.at.x * key.y, at.y, one.at.y).distance_to(at)
			if off < near:
				near = off
				found = key
	_side = float(found.y)
	_point_at(found.x)

func _look() -> Dictionary:
	var camera := _drive._camera
	_ray.from = camera.global_position
	_ray.to = _ray.from - camera.global_basis.z * FAR
	return camera.get_world_3d().direct_space_state.intersect_ray(_ray)

# The spot on the ground you're looking at, as RCYard.things has it: the right side's.
func _spot() -> Variant:
	var hit := _look()
	if not hit:
		return null
	var at := _drive.arena.scene.global_transform.affine_inverse() * (hit.position as Vector3)
	return Vector2(at.x * _side, at.z)

func _point_at(number: int) -> void:
	if number != _aimed:
		_light(_aimed, false)
		_aimed = number
		_light(_aimed, true)

func _light(number: int, lit: bool) -> void:
	_glow.albedo_color = Color(RCUi.AMBER if _held >= 0 else RCUi.CYAN, 0.28)
	for side in [-1, 1]:
		for node: MeshInstance3D in _drive.arena.stood.get(Vector2i(number, side), [[]])[0]:
			node.material_overlay = _glow if lit else null

# --- Moving ---

func _pick_up(number: int, was: Dictionary) -> void:
	_held = number
	_was = was
	_lift()
	var spot: Variant = _spot()
	_off = RCYard.things[number].at - spot if spot != null else Vector2.ZERO
	if _off.length() > 20.0: # seen over the top of it, that's a long way behind
		_off = Vector2.ZERO
	RCSound.menu("open")

# It's lit up, and not in its own way.
func _lift() -> void:
	var number := _held
	_point_at(number)
	_light(number, true)
	for side: float in RCYard.SIDES[RCYard.things[number].side]:
		for node: Node in _drive.arena.stood[Vector2i(number, int(side))][1]:
			node.free()
		_drive.arena.stood[Vector2i(number, int(side))][1] = []

# A new one from the case, to be put down where you're looking.
func _take_out(thing: Dictionary) -> void:
	var camera := _drive._camera
	var hit := _look()
	var at: Vector3 = _drive.arena.scene.global_transform.affine_inverse() * (hit.position if hit else camera.global_position - camera.global_basis.z * 40.0)
	_side = 1.0 if at.x >= 0.0 else -1.0
	thing.merge({ "at": Vector2(at.x * _side, at.z), "turn": 0.0, "side": "both" })
	var number := _next()
	RCYard.things[number] = thing
	_stand(number)
	_pick_up(number, {})
	_off = Vector2.ZERO

func _next() -> int:
	return RCYard.things.keys().max() + 1 if RCYard.things else 0

## What one's drawn with, out of the map.
func models_of(thing: Dictionary) -> Array:
	var number := _next()
	RCYard.things[number] = thing
	_stand(number)
	var nodes: Array = _drive.arena.stood[Vector2i(number, 1)][0]
	for node: Node in nodes:
		_drive.arena.scene.remove_child(node)
	_drive.arena.stood[Vector2i(number, 1)][0] = []
	_set_one(number, {})
	return nodes

func _carry() -> void:
	var spot: Variant = _spot()
	if spot != null:
		_change(func(one: Dictionary) -> void: one.at = spot + _off)

func _resize(by: int) -> void:
	var one: Dictionary = RCYard.things[_held]
	if one.what in GROWS:
		one.size = snappedf(clampf(one.size * pow(1.1, by), 0.3, 6.0), 0.01)
		_set_one(_held, one)
		_lift()

func _turn(degrees: float) -> void:
	_change(func(one: Dictionary) -> void: one.turn += deg_to_rad(degrees) * _side)

# Changes where the held one is, and takes what it's drawn with along.
func _change(how: Callable) -> void:
	var one: Dictionary = RCYard.things[_held]
	var sides: Array = RCYard.SIDES[one.side]
	var from := sides.map(func(side: float) -> Transform3D: return RCYard.where(one, side))
	how.call(one)
	for i in sides.size():
		var by: Transform3D = RCYard.where(one, sides[i]) * from[i].affine_inverse()
		for node: Node3D in _drive.arena.stood[Vector2i(_held, int(sides[i]))][0]:
			node.transform = by * node.transform

func _put_down() -> void:
	var number := _held
	_held = -1
	_set_one(number, RCYard.things[number])
	_note([[number, _was, RCYard.things[number].duplicate(true)]])
	RCSound.menu("close")

# Puts it back where it was.
func _let_go() -> void:
	if _held >= 0:
		var number := _held
		_held = -1
		_set_one(number, _was)

func _delete() -> void:
	var number := _held if _held >= 0 else _aimed
	if number < 0:
		return
	var was: Dictionary = _was if _held >= 0 else RCYard.things[number].duplicate(true)
	_held = -1
	_set_one(number, {})
	if was: # not a copy that was never put down
		_note([[number, was, {}]])

# One that's the same on both sides becomes two, each its own side's, and one that isn't gets put on both.
func _mirror() -> void:
	var was: Dictionary = RCYard.things[_aimed].duplicate(true)
	var now := was.duplicate(true)
	var changes := []
	if was.side == "both":
		now.side = "left" if _side < 0.0 else "right"
		var other := was.duplicate(true)
		other.side = "right" if _side < 0.0 else "left"
		changes.append([_next(), {}, other])
	else:
		now.side = "both"
	changes.append([_aimed, was, now])
	for change: Array in changes:
		_set_one(change[0], change[2])
	_note(changes)

func _go_back(from: Array, to: Array, which: int) -> void:
	_let_go()
	if from.is_empty():
		_say("Nothing to %s" % ("undo" if which == 1 else "redo"))
		return
	var changes: Array = from.pop_back()
	for change: Array in changes:
		_set_one(change[0], change[which])
	to.append(changes)
	_save("Undone" if which == 1 else "Done again")

func _note(changes: Array) -> void:
	_done.append(changes)
	_undone.clear()
	_save("Saved")

func _save(says: String) -> void:
	_say(says if RCYard.save() else "COULDN'T SAVE: maps/yard_layout.json can't be written to")

func _say(what: String) -> void:
	_says = what
	_says_for = 2.5

# Makes that number this, or nothing at all, and stands it up again.
func _set_one(number: int, one: Dictionary) -> void:
	if number == _aimed:
		_point_at(-1)
	for side in [-1, 1]:
		var key := Vector2i(number, side)
		for nodes: Array in _drive.arena.stood.get(key, []):
			for node: Node in nodes:
				node.free()
		_drive.arena.stood.erase(key)
	if one:
		RCYard.things[number] = one.duplicate(true)
		_stand(number)
	else:
		RCYard.things.erase(number)

func _stand(number: int) -> void:
	var arena := _drive.arena
	for side: float in RCYard.SIDES[RCYard.things[number].side]:
		RCYard.stand(arena, number, side)
		for node: Node3D in arena.stood[Vector2i(number, int(side))][1]: # as RCRiver.build does with all the rest
			node.transform = RCRiver.lie() * node.transform

# --- What's on the screen ---

func _show_keys() -> void:
	var rows := [[[[START], "Move things"]]]
	if on and _held >= 0:
		rows = [[[[RCKeys.LMB], "Put down"], [[RCKeys.RMB], "Put it back"], [[RCKeys.WHEEL_UP], "Turn"], [[KEY_CTRL, RCKeys.WHEEL_UP], "Turn a little"], [[KEY_R], "Quarter turn"], [[KEY_X], "Delete"]]]
		if RCYard.things[_held].what in GROWS:
			rows[0].insert(5, [[KEY_ALT, RCKeys.WHEEL_UP], "Size"])
	elif on:
		rows = [[[[RCKeys.LMB], "Pick up"], [[CASE], "Prop case"], [[LOOKS], "Ground and plants"], [[KEY_C], "Copy"], [[KEY_X], "Delete"], [[KEY_M], "One side / both"], [[KEY_CTRL, KEY_Z], "Undo"], [[KEY_CTRL, KEY_Y], "Redo"], [[RCKeys.WHEEL_UP], "Flying speed"], [[START], "Back to your robot"]]]
	if _looks.visible:
		rows = [[[[RCKeys.RMB], "Hold to look and fly"], [[LOOKS], "Close"]]]
	if rows != _keys.only:
		_keys.only = rows
		_keys._lay_out()
	var needs := _keys.custom_minimum_size
	_keys.size = needs
	_keys.position = Vector2((size.x - needs.x) / 2.0, size.y - needs.y - 14.0)

func _draw() -> void:
	if not on:
		return
	if _looks.visible:
		return
	var middle := size / 2.0
	draw_circle(middle, 3.5, Color(0, 0, 0, 0.6))
	draw_circle(middle, 2.2, RCUi.AMBER if _held >= 0 else RCUi.CYAN if _aimed >= 0 else Color.WHITE)
	var number := _held if _held >= 0 else _aimed
	if number >= 0:
		var one: Dictionary = RCYard.things[number]
		RCUi.say(self, "%s, %s" % [NAMES.get(one.what, one.what), SIDE_NAMES[one.side]], Vector2(middle.x, size.y - 74.0), 18, RCUi.AMBER if _held >= 0 else RCUi.CYAN)
	if _says_for > 0.0:
		RCUi.say(self, _says, Vector2(middle.x, size.y - 100.0), 16, Color.WHITE)
