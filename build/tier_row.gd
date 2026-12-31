class_name RCTierRow
extends HBoxContainer
## T1 to T5, to choose which tier to look at, in the blueprints.

signal picked(tier: int)

const LEAN := 9.0

var _buttons: Array[Button] = []
var _on := 0

func _init(wide := 50.0) -> void:
	add_theme_constant_override("separation", 5 - int(LEAN))
	for tier in range(1, RCTiers.COUNT + 1):
		var button := Button.new()
		RCForge._blank(button)
		button.custom_minimum_size = Vector2(wide, 40)
		button.tooltip_text = "Tier %d" % tier
		button.pressed.connect(func() -> void:
			RCSound.menu("press")
			picked.emit(tier))
		button.draw.connect(_draw_one.bind(button, tier))
		add_child(button)
		_buttons.append(button)

func _draw_one(button: Button, tier: int) -> void:
	var color := RCTiers.colour(tier)
	var big := button.size
	var lean := 0.0 if button.position.x < 1.0 else LEAN # the first's upright on the left
	var plate := PackedVector2Array([Vector2.ZERO, Vector2(big.x - LEAN, 0), big, Vector2(lean, big.y)])
	button.draw_colored_polygon(plate, color if tier == _on else Color(1, 1, 1, 0.16 if button.is_hovered() else 0.07))
	button.draw_string(RCUi.font(750), Vector2(0, big.y / 2.0 + 8.0), str(tier), HORIZONTAL_ALIGNMENT_CENTER, big.x, 23, RCUi.INK if tier == _on else color)

## Lights up the chosen one, in its colour. Those that can't be used yet are dim: usable takes a tier. With a part, only the tiers there are of it are shown.
func show_tier(chosen: int, usable: Callable, part := -1) -> void:
	visible = part < 0 or RCTiers.named(RCTiers.first(part)) != RCGrid.NAMES[part] # nothing to choose between
	_on = chosen
	for tier in range(1, RCTiers.COUNT + 1):
		var button := _buttons[tier - 1]
		button.visible = part < 0 or RCTiers.at(part, tier) >= 0
		button.modulate.a = 1.0 if tier == chosen or usable.call(tier) else 0.5
		button.queue_redraw()

## A part's tier in the corner of its picture, from the top right.
static func badge(on: CanvasItem, corner: Vector2, tier: int, tall := 20.0) -> void:
	var wide := tall * 1.6
	on.draw_colored_polygon(PackedVector2Array([corner - Vector2(wide, 0), corner, corner + Vector2(0, tall), corner + Vector2(-wide + tall * 0.45, tall)]), RCTiers.colour(tier))
	on.draw_string(RCUi.font(700), corner + Vector2(-wide + tall * 0.35, tall * 0.76), "T%d" % tier, HORIZONTAL_ALIGNMENT_CENTER, wide - tall * 0.35, roundi(tall * 0.7), RCUi.INK)
