class_name RCCoin
extends RefCounted
## What things cost, drawn as something you could pick up off the bay's floor. A tech point is a power cell, lit like the hubs on
## the walker legs, in its tier's colour; bolts are bolts, seen from above, with the three amber marks a strong one has on its head.

enum { TECH, BOLTS }

## Tier is which tech points they are, or 0 for no tier in particular. `lit` is how strongly it shines, 0 to 1 and a little over as some more comes in.
static func draw(on: CanvasItem, kind: int, at: Vector2, radius: float, lit := 1.0, tier := 0) -> void:
	on.draw_circle(at + Vector2(0, radius * 0.12), radius * 1.08, Color(0, 0, 0, 0.45), true, -1.0, true)
	if kind == TECH:
		_cell(on, at, radius, lit, RCTiers.colour(tier) if tier else RCUi.CYAN)
	else:
		_bolt(on, at, radius, lit)

static func _ring(at: Vector2, radius: float, corners: int, turn: float) -> PackedVector2Array:
	var made := PackedVector2Array()
	for i in corners:
		made.append(at + Vector2.from_angle(turn + TAU * i / corners) * radius)
	return made

static func _cell(on: CanvasItem, at: Vector2, r: float, lit: float, color: Color) -> void:
	for i in 3: # the lugs that lock it in
		var way := Vector2.from_angle(-PI / 2.0 + TAU * i / 3.0)
		var side := way.orthogonal() * r * 0.30
		on.draw_colored_polygon(PackedVector2Array([at + way * r * 1.06 + side * 0.8, at + way * r * 1.06 - side * 0.8, at + way * r * 0.6 - side, at + way * r * 0.6 + side]), Color(0.80, 0.81, 0.79))
	on.draw_circle(at, r * 0.90, Color(0.24, 0.27, 0.30), true, -1.0, true)
	on.draw_arc(at, r * 0.84, PI * 1.05, PI * 1.95, 20, Color(0.62, 0.66, 0.70), r * 0.09, true)
	on.draw_circle(at, r * 0.70, Color(0.02, 0.05, 0.07), true, -1.0, true)
	on.draw_circle(at, r * 0.66, Color(color, 0.22 * lit), true, -1.0, true)
	on.draw_arc(at, r * 0.54, 0.0, TAU, 28, color.darkened(0.5).lerp(color, minf(lit, 1.0)), r * 0.17, true)
	on.draw_circle(at, r * 0.25, color.lightened(0.5).lerp(Color.WHITE, clampf(lit - 0.4, 0.0, 1.0)), true, -1.0, true)

static func _bolt(on: CanvasItem, at: Vector2, r: float, lit: float) -> void:
	var out := _ring(at, r, 6, -PI / 2.0)
	var into := _ring(at, r * 0.80, 6, -PI / 2.0)
	for i in 6: # its sides, each catching the light its own way
		var next := (i + 1) % 6
		var way := (out[i] + out[next]) / 2.0 - at
		var shade := 0.46 + 0.30 * way.normalized().dot(Vector2(-0.45, -0.89))
		on.draw_colored_polygon(PackedVector2Array([out[i], out[next], into[next], into[i]]), Color(shade, shade * 1.02, shade * 1.05))
	on.draw_colored_polygon(into, Color(0.50, 0.52, 0.55))
	on.draw_circle(at, r * 0.66, Color(0.64, 0.67, 0.70), true, -1.0, true)
	on.draw_arc(at, r * 0.64, PI * 0.1, PI * 0.9, 20, Color(0.34, 0.36, 0.39), r * 0.08, true)
	for i in 3:
		var way := Vector2.from_angle(-PI / 2.0 + TAU * i / 3.0)
		on.draw_line(at + way * r * 0.16, at + way * r * 0.56, Color(0.45, 0.20, 0.0).lerp(Color(1.0, 0.56, 0.06), minf(lit, 1.0)), r * 0.19, true)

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
