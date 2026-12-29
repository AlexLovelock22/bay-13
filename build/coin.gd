class_name RCCoin
extends RefCounted
## What things cost, drawn as something you could pick up off the bay's floor. A tech point is a round power cell, lit in its
## tier's colour, with its tier's number in the middle. The code calls cores bolts, as they used to be. Both are pictures of models: see
## tools/make_core.py and tools/make_tech_points.py.

enum { TECH, BOLTS }
const CORE := preload("res://build/core.png")
## By tier, and first the one with no number on, for no tier in particular.
const POINTS: Array[Texture2D] = [preload("res://build/tech_any.png"), preload("res://build/tech_1.png"), preload("res://build/tech_2.png"),
	preload("res://build/tech_3.png"), preload("res://build/tech_4.png"), preload("res://build/tech_5.png")]

## Tier is which tech points they are, or 0 for no tier in particular. `lit` is how strongly it shines, 0 to 1 and a little over as some more comes in.
static func draw(on: CanvasItem, kind: int, at: Vector2, radius: float, lit := 1.0, tier := 0) -> void:
	if kind == TECH:
		_picture(on, POINTS[tier], RCTiers.colour(tier) if tier else RCUi.CYAN, at, radius, lit)
	else:
		_picture(on, CORE, RCUi.CYAN, at, radius, lit)

static func _picture(on: CanvasItem, of: Texture2D, glow: Color, at: Vector2, r: float, lit: float) -> void:
	# They're drawn much smaller than they are, which shimmers without this
	RenderingServer.canvas_item_set_default_texture_filter(on.get_canvas_item(), RenderingServer.CANVAS_ITEM_TEXTURE_FILTER_LINEAR_WITH_MIPMAPS)
	if lit > 1.0:
		on.draw_circle(at, r * 1.25, Color(glow, minf((lit - 1.0) * 0.35, 0.35)), true, -1.0, true)
	var shade := lerpf(0.45, 1.0, clampf(lit, 0.0, 1.0))
	on.draw_texture_rect(of, Rect2(at - Vector2.ONE * r * 1.25, Vector2.ONE * r * 2.5), false, Color(shade, shade, shade))

## "12 500"
static func spaced(number: int) -> String:
	var said := str(number)
	var at := said.length() - 3
	while at > 0:
		said = said.insert(at, " ")
		at -= 3
	return said

## Draws a price, its picture first, starting here. Says how wide it was.
static func price(on: CanvasItem, kind: int, amount: int, at: Vector2, big: int, color: Color, lit := 1.0, tier := 0) -> float:
	var radius := big * 0.56
	var says := spaced(amount)
	RCCoin.draw(on, kind, at + Vector2(radius, 0), radius, lit, tier)
	on.draw_string(RCUi.font(700), at + Vector2(radius * 2.0 + big * 0.38, big * 0.36), says, HORIZONTAL_ALIGNMENT_LEFT, -1, big, color)
	return price_width(amount, big)

static func price_width(amount: int, big: int) -> float:
	return big * 1.5 + RCUi.font(700).get_string_size(spaced(amount), HORIZONTAL_ALIGNMENT_LEFT, -1, big).x
