class_name RCIcons
extends RefCounted
## The garage's small line drawings, all on one picture (build/icons.svg), five to a row.

const ALL := ["garage", "inventory", "forge", "blueprints", "test", "friends", "gear", "win", "kill", "play", "tick", "cpu", "health", "weight", "parts", "build", "paint", "copy", "del", "all", "lock"]
const PICTURE := preload("res://build/icons.svg")

## With its middle here, and this big across.
static func draw(on: CanvasItem, named: String, at: Vector2, big: float, color: Color) -> void:
	RenderingServer.canvas_item_set_default_texture_filter(on.get_canvas_item(), RenderingServer.CANVAS_ITEM_TEXTURE_FILTER_LINEAR_WITH_MIPMAPS)
	var i := ALL.find(named)
	@warning_ignore("integer_division")
	var cell := Vector2(i % 5, i / 5)
	var one := PICTURE.get_size() / Vector2(5, 5)
	var all := Vector2.ONE * big * 32.0 / 24.0 # there's room round each
	on.draw_texture_rect_region(PICTURE, Rect2(at - all / 2.0, all), Rect2(cell * one, one), color)

## A ring that fills up from the top, to go round one.
static func ring(on: CanvasItem, at: Vector2, radius: float, full: float, color: Color, wide := 3.0) -> void:
	on.draw_arc(at, radius, 0.0, TAU, 48, Color(1, 1, 1, 0.14), wide, true)
	if full > 0.0:
		on.draw_arc(at, radius, -PI / 2.0, -PI / 2.0 + TAU * minf(full, 1.0), 48, color, wide, true)
