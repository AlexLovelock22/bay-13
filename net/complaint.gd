class_name RCComplaint
extends Control
## Reporting another player to whoever looks after the game, from the settings during a match: first who, then what for. They see it on the
## accounts service's /staff page (accounts/Staff.cs). There's nothing to type, so it's no trouble with a controller.

## As the accounts service knows them, and what they're called here. The server's told which by its place, so add to the end only.
const REASONS := {
	"cheating": "Cheating",
	"name": "Offensive name",
	"spoiling": "Spoiling it for their own team",
	"other": "Something else",
}
const MOST := 14 # names there's room for

var _plate := RCPlate.new()
var _title := RCUi.text(28, Color.WHITE, 700)
var _about := RCInventory._text(18, RCInventory.QUIET)
var _list := VBoxContainer.new()
var _back: Button
var _client: RCClient

func _ready() -> void:
	hide()
	mouse_filter = MOUSE_FILTER_STOP # nothing behind it can be clicked
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(_plate)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 14)
	_plate.add_child(rows)
	_about.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_about.custom_minimum_size.x = 520
	_list.add_theme_constant_override("separation", 6)
	rows.add_child(_title)
	rows.add_child(_about)
	rows.add_child(_list)
	var foot := HBoxContainer.new()
	foot.alignment = BoxContainer.ALIGNMENT_END
	rows.add_child(foot)
	_back = RCSettings._button(foot, "Never mind", hide)
	_back.custom_minimum_size = Vector2(170, 40)
	RCSettings._paint(_back, false)
	_plate.resized.connect(_centre)
	get_viewport().size_changed.connect(_centre)

## Whether there's a match, and a server that'd know who to tell.
static func can(client: RCClient) -> bool:
	return is_instance_valid(client) and client.inside and client.accounted

func open(client: RCClient) -> void:
	_client = client
	show()
	var met: Array = client.met.keys()
	met.reverse() # whoever came last is likelier than somebody who's long gone
	var choices := []
	for number: int in met.slice(0, MOST):
		var who: Dictionary = client.met[number]
		var says := "%s   (%s%s)" % [who.named, "your team" if who.team == client.team else "enemy", "" if client.is_here(number) else ", has left"]
		choices.append([says, _ask_why.bind(number, who.named)] if not client.reported.has(number) else [who.named + "   (reported)", Callable()])
	_fill("Report a player", "Who is it? Bots aren't listed." if choices else "There's nobody but bots in this match.", choices, "Never mind")
	_plate.arrive()

func _ask_why(number: int, named: String) -> void:
	var choices := []
	for i in REASONS.size():
		choices.append([REASONS.values()[i], _tell.bind(number, i)])
	_fill("Report %s" % named, "What for?", choices, "Never mind")

func _tell(number: int, reason: int) -> void:
	if can(_client):
		_client.report(number, reason)
	_fill("Thank you", "The game's staff will have a look.", [], "Close")

func _fill(title: String, about: String, choices: Array, back: String) -> void:
	_title.text = title
	_about.text = about
	for old in _list.get_children():
		_list.remove_child(old)
		old.queue_free()
	for choice: Array in choices:
		var button := RCSettings._button(_list, choice[0], choice[1] if choice[1] else func() -> void: pass)
		button.custom_minimum_size = Vector2(520, 36)
		button.disabled = not choice[1]
		RCSettings._paint(button, false)
	_back.text = back
	_plate.reset_size()
	_centre()

func _centre() -> void:
	var view := get_viewport_rect().size
	_plate.scale = Vector2.ONE * view.y / 1080.0
	_plate.position = (view - _plate.size * _plate.scale) / 2.0
