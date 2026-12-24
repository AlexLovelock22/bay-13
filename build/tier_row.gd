class_name RCTierRow
extends HBoxContainer
## T1 to T5, to choose which tier to look at: in the inventory, the Forge and the blueprints.

signal picked(tier: int)

var _buttons: Array[Button] = []

func _init(wide := 50.0) -> void:
	add_theme_constant_override("separation", 6)
	size_flags_vertical = SIZE_SHRINK_CENTER
	for tier in range(1, RCTiers.COUNT + 1):
		var button := RCSettings._button(self, "T%d" % tier, func() -> void: picked.emit(tier))
		button.custom_minimum_size = Vector2(wide, 36)
		button.add_theme_font_override("font", RCUi.font(700))
		_buttons.append(button)

## Lights up the chosen one, in its colour. Those that can't be used yet are dim: usable takes a tier. With a part, only the tiers there are of it are shown.
func show_tier(chosen: int, usable: Callable, part := -1) -> void:
	visible = part < 0 or RCTiers.named(RCTiers.first(part)) != RCGrid.NAMES[part] # nothing to choose between
	for tier in range(1, RCTiers.COUNT + 1):
		var button := _buttons[tier - 1]
		var colour := RCTiers.colour(tier)
		var on := tier == chosen
		var back := colour.darkened(0.62) if on else RCUi.FRAME.lightened(0.06)
		button.add_theme_stylebox_override("normal", RCUi.box(back, colour if on else RCUi.EDGE, 5))
		button.add_theme_stylebox_override("hover", RCUi.box(back.lightened(0.12), Color(colour, 1.0 if on else 0.6), 5))
		button.add_theme_stylebox_override("pressed", RCUi.box(back.lightened(0.2), colour, 5))
		for state: String in ["font_color", "font_hover_color", "font_pressed_color"]:
			button.add_theme_color_override(state, Color.WHITE if on else colour)
		button.visible = part < 0 or RCTiers.at(part, tier) >= 0
		button.modulate.a = 1.0 if on or usable.call(tier) else 0.45

## A part's tier in the corner of its picture, from the top right.
static func badge(on: CanvasItem, corner: Vector2, tier: int, tall := 20.0) -> void:
	var wide := tall * 1.6
	on.draw_colored_polygon(PackedVector2Array([corner - Vector2(wide, 0), corner, corner + Vector2(0, tall), corner + Vector2(-wide + tall * 0.45, tall)]), RCTiers.colour(tier))
	on.draw_string(RCUi.font(700), corner + Vector2(-wide + tall * 0.35, tall * 0.76), "T%d" % tier, HORIZONTAL_ALIGNMENT_CENTER, wide - tall * 0.35, roundi(tall * 0.7), RCUi.INK)
