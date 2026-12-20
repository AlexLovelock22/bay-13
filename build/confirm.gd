class_name RCConfirm
extends PanelContainer
## "Are you sure?", in the middle of the screen.

var _title := RCInventory._text(26, Color.WHITE)
var _about := RCInventory._text(18, RCInventory.QUIET)
var _yes: Callable
var _no: Callable

func _ready() -> void:
	hide()
	add_theme_stylebox_override("panel", RCInventory._box(Color(0.06, 0.03, 0.035, 0.98), Color(0.85, 0.25, 0.2, 0.9), 26))
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 14)
	add_child(rows)
	rows.add_child(_title)
	rows.add_child(_about)
	var answers := HBoxContainer.new()
	answers.add_theme_constant_override("separation", 12)
	answers.alignment = BoxContainer.ALIGNMENT_END
	rows.add_child(answers)
	var keep := RCSettings._button(answers, "Keep it", func() -> void: _answer(_no))
	RCSettings._paint(keep, false)
	var go := RCSettings._button(answers, "Yes, delete it", func() -> void: _answer(_yes))
	redden(go, 1.0)
	for button: Button in [keep, go]:
		button.custom_minimum_size = Vector2(170, 40)
	resized.connect(_centre)
	get_viewport().size_changed.connect(_centre)

func ask(title: String, about: String, yes: Callable, no: Callable) -> void:
	_title.text = title
	_about.text = about
	_yes = yes
	_no = no
	show()
	reset_size()
	_centre()

func _answer(what: Callable) -> void:
	hide()
	what.call()

func _centre() -> void:
	var view := get_viewport_rect().size
	scale = Vector2.ONE * view.y / 1080.0
	position = (view - size * scale) / 2.0

## For buttons that delete things.
static func redden(button: Button, strength: float) -> void:
	var back := Color(0.07, 0.10, 0.15, 0.9).lerp(Color(0.62, 0.10, 0.08, 0.95), strength)
	for state: Array in [["normal", 0.0], ["disabled", 0.0], ["hover", 0.12], ["pressed", 0.2]]:
		button.add_theme_stylebox_override(state[0], RCInventory._box(back.lightened(state[1]), Color(0.95, 0.35, 0.28, 0.8), 5))
