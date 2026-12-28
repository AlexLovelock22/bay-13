class_name RCPropCase
extends Control
## Everything the mover (build/mover.gd) can put in the yard, as pictures to pick from. The mouse is free while it's open.

signal picked(thing: Dictionary)

## Each row, and what's in it, as RCYard.things has them but for where.
const ROWS := [
	["CONTAINERS", [
		{ "what": "Container", "paint": "RUST" }, { "what": "Container", "paint": "BLUE" }, { "what": "Container", "paint": "OCHRE" }, { "what": "Container", "paint": "OLIVE" },
		{ "what": "Container", "paint": "OCHRE", "high": 2 },
		{ "what": "ContainerOpen", "paint": "RUST" }, { "what": "ContainerOpen", "paint": "BLUE" }, { "what": "ContainerOpen", "paint": "OCHRE" }, { "what": "ContainerOpen", "paint": "OLIVE" }]],
	["FUEL AND DRUMS", [{ "what": "Tank" }, { "what": "DrumPallet" }, { "what": "DrumSpill" }, { "what": "Drum", "paint": "OLIVE" }, { "what": "Drum", "paint": "BLUE" }, { "what": "DrumBeaten", "paint": "RUST" }]],
	["CRATES", [{ "what": "CargoCrate" }, { "what": "CargoBurst" }, { "what": "CargoStack" }, { "what": "CargoLong" }, { "what": "CargoTank" }, { "what": "CargoMachine" }]],
	["SCRAP", [{ "what": "Heap", "kind": "high", "size": 1.0 }, { "what": "Heap", "kind": "low", "size": 1.0 }, { "what": "Heap", "kind": "flat", "size": 1.0 }, { "what": "Heap", "kind": "high", "size": 1.8 },
		{ "what": "ScrapPlates" }, { "what": "ScrapBits", "size": 1.0 }]],
	["ROCK", [{ "what": "Rock", "kind": 0, "size": 2.5 }, { "what": "Rock", "kind": 1, "size": 2.5 }, { "what": "Rock", "kind": 2, "size": 2.5 }, { "what": "Rock", "kind": 3, "size": 2.5 }, { "what": "Rock", "kind": 4, "size": 3.3 }, { "what": "Rock", "kind": 5, "size": 3.3 },
		{ "what": "Ledge", "kind": 0, "size": 1.2, "bits": [] }, { "what": "Ledge", "kind": 1, "size": 1.2, "bits": [] }, { "what": "Ledge", "kind": 2, "size": 1.2, "bits": [] }]],
	["BIG ROCKS", [{ "what": "Crag", "kind": 3, "size": 0.8 }, { "what": "Crag", "kind": 2, "size": 0.8 }, { "what": "Crag", "kind": 5, "size": 0.8 }, { "what": "Crag", "kind": 0, "size": 0.8 }, { "what": "Crag", "kind": 6, "size": 0.8 },
		{ "what": "Crag", "kind": 1, "size": 0.8 }, { "what": "Crag", "kind": 4, "size": 0.8 }]],
]
const TILE := Vector2(112, 78)
const GAP := 8.0
const HEAD := 24.0 # over each row, for its name
const EDGE := 26.0
const TOP := 58.0
const PICTURE := 224 # pixels

var _mover: RCMover
var _pictures := {} # row and place in it -> what it looks like
var _over := Vector2i(-1, -1)

func _init(mover: RCMover) -> void:
	_mover = mover
	set_anchors_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP
	hide()

func open() -> void:
	show()
	_over = Vector2i(-1, -1)
	_mover._drive._camera.held = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	RCSound.menu("open")
	if _pictures.is_empty():
		_take_pictures()

func close() -> void:
	if visible:
		hide()
		_mover._drive._camera.held = false
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _process(_delta: float) -> void:
	if visible:
		if _mover._drive.get_parent()._settings.is_open(): # that has the mouse now, and gives it back
			hide()
		queue_redraw()

func _input(event: InputEvent) -> void:
	if visible and event is InputEventKey and event.is_pressed() and not event.is_echo() and RCKeys.code_of(event) in [RCMover.CASE, RCMover.START]:
		close()
		get_viewport().set_input_as_handled()

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var was := _over
		_over = _at(event.position)
		if _over != was and _over.x >= 0:
			RCSound.menu("point")
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_RIGHT:
			close()
		elif event.button_index == MOUSE_BUTTON_LEFT:
			_over = _at(event.position)
			if _over.x >= 0:
				close()
				picked.emit((ROWS[_over.x][1][_over.y] as Dictionary).duplicate(true))
			elif not _box().has_point(event.position):
				close()
	accept_event()

func _box() -> Rect2:
	var most := 0
	for row: Array in ROWS:
		most = maxi(most, row[1].size())
	var big := Vector2(EDGE * 2 + most * (TILE.x + GAP) - GAP, TOP + ROWS.size() * (HEAD + TILE.y + GAP) + EDGE - GAP)
	return Rect2(((size - big) / 2.0).round(), big)

func _tile(row: int, place: int) -> Rect2:
	return Rect2(_box().position + Vector2(EDGE + place * (TILE.x + GAP), TOP + row * (HEAD + TILE.y + GAP) + HEAD), TILE)

func _at(spot: Vector2) -> Vector2i:
	for row in ROWS.size():
		for place in ROWS[row][1].size():
			if _tile(row, place).has_point(spot):
				return Vector2i(row, place)
	return Vector2i(-1, -1)

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.35))
	var box := _box()
	RCUi.panel(self, box, RCUi.CYAN)
	RCUi.say(self, "PROP CASE", box.position + Vector2(EDGE, 40), 26, RCUi.ARMOUR, HORIZONTAL_ALIGNMENT_LEFT, 700)
	RCUi.say(self, _name_of(_over) if _over.x >= 0 else "Click one to carry it out", Vector2(box.end.x - EDGE, box.position.y + 38), 17, RCUi.CYAN if _over.x >= 0 else Color(RCUi.ARMOUR, 0.7), HORIZONTAL_ALIGNMENT_RIGHT)
	for row in ROWS.size():
		RCUi.say(self, ROWS[row][0], _tile(row, 0).position + Vector2(0, -7), 13, Color(RCUi.ARMOUR, 0.75), HORIZONTAL_ALIGNMENT_LEFT)
		for place in ROWS[row][1].size():
			var on := Vector2i(row, place)
			var tile := _tile(row, place)
			RCUi.plate(self, tile, Color(RCUi.RECESS, 0.92), RCUi.CYAN if on == _over else RCUi.EDGE)
			if _pictures.has(on):
				var wide := TILE.y - 4.0
				draw_texture_rect(_pictures[on], Rect2(tile.get_center() - Vector2.ONE * wide * 0.5, Vector2.ONE * wide), false)

func _name_of(on: Vector2i) -> String:
	var thing: Dictionary = ROWS[on.x][1][on.y]
	return RCMover.NAMES.get(thing.what, thing.what) + (", %d high" % thing.high if thing.has("high") else ", big" if thing.what == "Heap" and thing.size > 1.0 else "")

# Stands each in the yard for a moment, and takes what it's drawn with to be photographed.
func _take_pictures() -> void:
	for row in ROWS.size():
		for place in ROWS[row][1].size():
			var thing: Dictionary = ROWS[row][1][place].duplicate(true)
			thing.merge({ "at": Vector2(210, -10), "turn": 0.0, "side": "right" })
			var models := Node3D.new()
			var bounds := AABB()
			for node: MeshInstance3D in _mover.models_of(thing):
				models.add_child(node)
				node.visibility_range_end = 0.0
				var its := node.transform * node.mesh.get_aabb()
				bounds = bounds.merge(its) if bounds.size else its
			var room := RCInventory.studio(Vector2i.ONE * PICTURE, bounds, Vector3(0.75, 0.55, 1.0), 2.05)
			for lamp in room.get_children():
				if lamp is DirectionalLight3D:
					lamp.light_energy *= 5.0 if thing.what in ["Rock", "Ledge", "Crag"] else 2.2 # there's no daylight in there
			room.add_child(models)
			add_child(room)
			_pictures[Vector2i(row, place)] = ImageTexture.new()
			RCInventory.take(room, _pictures[Vector2i(row, place)])
			if place % 4 == 3: # not all at once
				await get_tree().process_frame
