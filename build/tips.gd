class_name RCTips
extends CanvasLayer
## What things are, on a card, the first time somebody comes across them on their own: a robot of the next tier up, and being paid. Each is only
## ever shown once, asks for nothing, and goes by itself. The tutorial (build/tutorial.gd) says the rest.

const STAY := 18.0 # seconds
const FADE := 0.6
const EDGE := 24.0
const FILE := "tips.cfg"

var _card := RCPlate.new()
var _title := RCUi.text(26, Color.WHITE, 700)
var _says := RCUi.text(17, Color(0.80, 0.84, 0.87))
var _next: Array[Dictionary] = []
var _left := 0.0

@onready var _garage: RCGarageMenu = $"../Garage"
@onready var _builder: RCBuilder = $"../Builder"
@onready var _drive: RCDrive = $"../Drive"
@onready var _lobby: RCLobby = $"../Lobby"
@onready var _tutorial: RCTutorial = $"../Tutorial"

func _ready() -> void:
	layer = 18 # under the tutorial
	hide()
	add_child(_card)
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 12)
	_card.add_child(rows)
	_says.custom_minimum_size.x = 400
	_says.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rows.add_child(_title)
	rows.add_child(_says)
	_builder._hud._rank.climbed.connect(_on_climbed)
	_lobby.paid.connect(_on_paid)

func _on_climbed(tier: int) -> void:
	_tell("tier", "THAT'S A TIER %d ROBOT" % tier, ("From now on this one fights other T%d robots, and is paid T%d tech points: each worth more than a T%d one.\n\n" % [tier, tier, tier - 1])
			+ "If you'd rather stay in T%d matches with it, take parts off till the line's back in T%d." % [tier - 1, tier - 1])

func _on_paid(pay: PackedInt32Array) -> void:
	var points := pay[RCPay.POINTS]
	var tier := pay[RCPay.TIER]
	_tell("paid", "YOUR FIRST PAY", "%s cores, to print more parts with in the Forge ({forge}).\n\n%s" % [RCCoin.spaced(RCPay.bolts(pay)),
			"And %s T%d tech point%s, to unlock new parts with on the blueprints ({blueprints})." % [RCCoin.spaced(points), tier, "" if points == 1 else "s"] if points
			else "There are tech points too, which unlock new parts, but only if you see a match through to the end."])

func _tell(which: String, title: String, says: String) -> void:
	if _tutorial.is_running() or RCPlayer.is_nobody():
		return
	var file := ConfigFile.new()
	file.load(RCPlayer.folder() + FILE) # there may not be one yet
	if file.get_value("seen", which, false):
		return
	file.set_value("seen", which, true)
	file.save(RCPlayer.folder() + FILE)
	_next.append({ title = title, says = says })

## They're starting over.
static func forget() -> void:
	if FileAccess.file_exists(RCPlayer.folder() + FILE):
		DirAccess.remove_absolute(RCPlayer.folder() + FILE)

func _process(delta: float) -> void:
	if _left <= 0.0 and _next.is_empty():
		return
	visible = _left > 0.0 and _is_clear()
	if not _is_clear():
		return
	if _left <= 0.0:
		var one: Dictionary = _next.pop_front()
		_title.text = one.title
		_says.text = RCKeys.fill(one.says)
		_card.reset_size()
		_left = STAY
		show()
		_card.arrive()
	_left -= delta
	if _left <= 0.0:
		hide()
		return
	_card.modulate.a = minf(_left / FADE, 1.0)
	var view := _card.get_viewport_rect().size
	var by := minf(view.y / 1080.0, view.x / 1500.0)
	_card.scale = Vector2.ONE * by
	_card.position = Vector2(EDGE * by, view.y * 0.45 - _card.size.y * by / 2.0).round()

# Only while they're in the bay with nothing else open.
func _is_clear() -> bool:
	return not (_drive.active or RCCurtain.is_up() or _lobby.is_open() or _lobby.has_banner() or _garage.is_open() or _tutorial.is_running()
			or $".."._settings.is_open() or _builder._hud.inventory.is_open() or _builder.bare or RCPlayer.is_nobody())
