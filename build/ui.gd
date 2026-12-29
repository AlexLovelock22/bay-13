class_name RCUi
extends RefCounted
## What every menu is made of. They're meant to look like more of the bay's own equipment: gunmetal frames with two corners cut
## off, off-white armour for the name plates, a little hazard tape. Cyan is something live or chosen, amber wants a look, red is
## trouble. Things move like machinery: quick, with weight, and they stop with a clunk.

const ARMOUR := Color(0.83, 0.84, 0.82)
const INK := Color(0.08, 0.09, 0.105) # lettering on armour
const FRAME := Color(0.085, 0.098, 0.115)
const EDGE := Color(0.27, 0.30, 0.33)
const RECESS := Color(0.032, 0.040, 0.050)
const CYAN := Color(0.36, 0.88, 1.0)
const AMBER := Color(1.0, 0.66, 0.24)
const RED := Color(1.0, 0.36, 0.28)
const HAZARD := Color(0.93, 0.68, 0.12)

static var _fonts := {}

## Close to the lettering painted on the walls. It comes with Windows; anywhere else it's Godot's own.
static func font(weight := 600, width := 100) -> Font:
	var key := weight * 1000 + width
	if not _fonts.has(key):
		var base := SystemFont.new()
		base.font_names = ["Bahnschrift", "DIN Alternate"]
		base.generate_mipmaps = true # which has Godot copy its picture before drawing with it. Otherwise letters go missing, now that drawing has its own thread
		var made := FontVariation.new()
		made.base_font = base
		var axes := TextServerManager.get_primary_interface()
		made.variation_opentype = { axes.name_to_tag("wght"): weight, axes.name_to_tag("wdth"): width }
		_fonts[key] = made
	return _fonts[key]

## Two corners cut off, top left and bottom right.
static func box(back: Color, border := Color.TRANSPARENT, margin := 10, cut := 8) -> StyleBoxFlat:
	var made := StyleBoxFlat.new()
	made.bg_color = back
	made.border_color = border
	made.set_border_width_all(2)
	made.corner_detail = 1 # straight across instead of round
	made.corner_radius_top_left = cut
	made.corner_radius_bottom_right = cut
	made.set_content_margin_all(margin)
	return made

static func text(size: int, color: Color, weight := 500) -> Label:
	var label := Label.new()
	label.add_theme_font_override("font", font(weight))
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	return label

## A menu's name, on a plate of armour.
class Title extends Label:
	func _init(says := "") -> void:
		text = says
		add_theme_font_override("font", RCUi.font(700, 88))
		add_theme_font_size_override("font_size", 30)
		add_theme_color_override("font_color", RCUi.INK)
		var plate := RCUi.box(RCUi.ARMOUR, RCUi.ARMOUR.darkened(0.25), 5, 12)
		plate.content_margin_left = 34
		plate.content_margin_right = 104
		add_theme_stylebox_override("normal", plate)
		size_flags_horizontal = Control.SIZE_EXPAND
		size_flags_vertical = Control.SIZE_SHRINK_CENTER

	func _draw() -> void:
		RCUi.bolt(self, Vector2(18, size.y / 2.0), 4.5)
		RCUi.hazard(self, Rect2(size.x - 82, 9, 62, size.y - 18))

## The same, with a little more room between the letters, as on the bar along the top.
static func spaced(weight: int) -> FontVariation:
	var key := -weight
	if not _fonts.has(key):
		var made: FontVariation = font(weight).duplicate()
		made.spacing_glyph = 1
		_fonts[key] = made
	return _fonts[key]

## A hollow in a housing for something to stand in: dark at the top, and lit from its floor. Two corners are cut off.
static func hollow(on: CanvasItem, size: Vector2, light: Color, cut := 30.0) -> void:
	var shape := PackedVector2Array([Vector2(cut, 0), Vector2(size.x, 0), Vector2(size.x, size.y - cut), Vector2(size.x - cut, size.y), Vector2(0, size.y), Vector2(0, cut)])
	var paints := PackedColorArray()
	for at in shape:
		paints.append(RECESS.darkened(0.4).lerp(RECESS.lerp(light, 0.16), at.y / size.y))
	on.draw_polygon(shape, paints)
	var dark := Color(0, 0, 0, 0.75)
	on.draw_polygon(PackedVector2Array([Vector2(cut, 0), Vector2(size.x, 0), Vector2(size.x, 26), Vector2(cut - 26, 26)]), PackedColorArray([dark, dark, Color(dark, 0), Color(dark, 0)]))
	on.draw_line(Vector2(0, size.y + 2), Vector2(size.x - cut, size.y + 2), Color(1, 1, 1, 0.13), 1.5, true) # light on its lower lip

## Its edge, to go over whatever's in it.
static func hollow_edge(on: CanvasItem, size: Vector2, cut := 30.0) -> void:
	on.draw_polyline(PackedVector2Array([Vector2(cut, 0), Vector2(size.x, 0), Vector2(size.x, size.y - cut), Vector2(size.x - cut, size.y), Vector2(0, size.y), Vector2(0, cut), Vector2(cut, 0)]), Color(0, 0, 0, 0.8), 2.5, true)

static var _brushed: ImageTexture

## Brushed metal: long faint scratches, all one way.
static func _grain() -> ImageTexture:
	if not _brushed:
		var rng := RandomNumberGenerator.new()
		rng.seed = 13
		var image := Image.create(256, 128, false, Image.FORMAT_RGB8)
		for y in 128:
			var whole := rng.randf_range(0.90, 1.0)
			var at := 0
			while at < 256:
				var long := rng.randi_range(30, 120)
				var here := clampf(whole + rng.randf_range(-0.05, 0.03), 0.0, 1.0)
				for x in range(at, mini(at + long, 256)):
					image.set_pixel(x, y, Color(here, here, here))
				at += long
		_brushed = ImageTexture.create_from_image(image)
	return _brushed

## A piece of the bay's equipment: brushed metal, lit from above, with a shadow under it. The corners go clockwise. Seen is less than 1 for one that's fading.
static func metal(on: CanvasItem, shape: PackedVector2Array, top := FRAME.lightened(0.13), bottom := FRAME.darkened(0.18), shadow := 14.0, seen := 1.0) -> void:
	if on.texture_repeat != CanvasItem.TEXTURE_REPEAT_ENABLED:
		on.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	var box := Rect2(shape[0], Vector2.ZERO)
	for at in shape:
		box = box.expand(at)
	var colors := PackedColorArray()
	var grain := PackedVector2Array()
	for at in shape:
		colors.append(top.lerp(bottom, (at.y - box.position.y) / maxf(box.size.y, 1.0)) * Color(1, 1, 1, seen))
		grain.append(at / Vector2(512, 128))
	var dark := Color(0, 0, 0, 0.45 * seen)
	for i in shape.size(): # under every edge that faces down
		var a := shape[i]
		var b := shape[(i + 1) % shape.size()]
		if a.x - b.x > 1.0 and shadow:
			on.draw_polygon(PackedVector2Array([a, b, b + Vector2(0, shadow), a + Vector2(0, shadow)]), PackedColorArray([dark, dark, Color(dark, 0), Color(dark, 0)]))
	on.draw_polygon(shape, colors, grain, _grain())
	for i in shape.size(): # its edges: light catches the ones that face up
		var a := shape[i]
		var b := shape[(i + 1) % shape.size()]
		var way := (b - a).normalized()
		var into := Vector2(-way.y, way.x)
		on.draw_line(a + into * 2.5, b + into * 2.5, Color(1, 1, 1, 0.16 * into.y * seen) if into.y > 0.05 else Color(0, 0, 0, (0.12 - 0.25 * minf(into.y, 0.0)) * seen), 1.5, true)
	on.draw_polyline(shape + PackedVector2Array([shape[0]]), Color(EDGE, seen), 2.0, true)

## A box with two corners cut off, top left and bottom right.
static func cut(box_: Rect2, by := 16.0) -> PackedVector2Array:
	var a := box_.position
	var b := box_.end
	return PackedVector2Array([Vector2(a.x + by, a.y), Vector2(b.x, a.y), Vector2(b.x, b.y - by), Vector2(b.x - by, b.y), Vector2(a.x, b.y), Vector2(a.x, a.y + by)])

## Something hung from the top of the screen, as the bar at home is: this far out each side of the middle, and that much less at its foot.
static func hung(half: float, deep: float, lean: float) -> PackedVector2Array:
	return PackedVector2Array([Vector2(-half, -4), Vector2(half, -4), Vector2(half - lean, deep), Vector2(lean - half, deep)])

## A thin lamp from here to there, and its glow.
static func lamp(on: CanvasItem, from: Vector2, to: Vector2, color: Color) -> void:
	on.draw_line(from, to, Color(color, 0.3 * color.a), 7.0, true)
	on.draw_line(from, to, color.lightened(0.25), 2.5, true)

## A piece of metal with a lamp along its top edge.
static func panel(on: CanvasItem, box_: Rect2, light := Color.TRANSPARENT, by := 16.0, seen := 1.0) -> void:
	metal(on, cut(box_, by), FRAME.lightened(0.11), FRAME.darkened(0.22), 12.0, seen)
	if light.a > 0.0:
		lamp(on, box_.position + Vector2(by + 3, 0), Vector2(box_.end.x - 3, box_.position.y), Color(light, light.a * seen))

static func bolt(on: CanvasItem, at: Vector2, radius := 4.0) -> void:
	on.draw_circle(at + Vector2(0, 1), radius + 1.0, Color(0, 0, 0, 0.45), true, -1.0, true)
	on.draw_circle(at, radius, Color(0.42, 0.45, 0.48), true, -1.0, true)
	on.draw_line(at + Vector2(-radius, radius) * 0.5, at + Vector2(radius, -radius) * 0.5, Color(0.12, 0.13, 0.15), 1.5, true)

## Hazard tape. Slide it along to make it run.
static func hazard(on: CanvasItem, rect: Rect2, slide := 0.0, color := HAZARD) -> void:
	on.draw_rect(rect, Color(0.07, 0.07, 0.075))
	var wide := maxf(rect.size.y * 0.6, 8.0)
	var lean := rect.size.y * 0.8
	var whole := PackedVector2Array([rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)])
	var x := rect.position.x - lean - wide * 2.0 + fposmod(slide, wide * 2.0)
	while x < rect.end.x:
		var stripe := PackedVector2Array([Vector2(x + lean, rect.position.y), Vector2(x + lean + wide, rect.position.y), Vector2(x + wide, rect.end.y), Vector2(x, rect.end.y)])
		for part in Geometry2D.intersect_polygons(stripe, whole):
			if area(part) > 0.6: # a sliver at the very end can be too thin to draw
				on.draw_colored_polygon(part, color)
		x += wide * 2.0

static func area(shape: PackedVector2Array) -> float:
	var twice := 0.0
	for i in shape.size():
		twice += shape[i].cross(shape[(i + 1) % shape.size()])
	return absf(twice) / 2.0

# --- On the match screen, which is drawn rather than made of controls ---

static var _plates := {}

## A dark plate with two corners cut off.
static func plate(on: CanvasItem, rect: Rect2, back := Color(RECESS, 0.66), border := Color(EDGE, 0.55), cut := 10) -> void:
	var key := [back, border, cut]
	if not _plates.has(key):
		_plates[key] = box(back, border, 0, cut)
	on.draw_style_box(_plates[key], rect)

## Lettering with a dark edge, to be read over anything. It's at the left, middle or right of where it's put.
static func say(on: CanvasItem, what: String, at: Vector2, size: int, color: Color, side := HORIZONTAL_ALIGNMENT_CENTER, weight := 600, width := 100) -> void:
	var with := font(weight, width)
	if RCPadIcons.is_in(what):
		_say_with_buttons(on, what, at, size, color, side, weight, width)
		return
	if side != HORIZONTAL_ALIGNMENT_LEFT:
		at.x -= with.get_string_size(what, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x * (0.5 if side == HORIZONTAL_ALIGNMENT_CENTER else 1.0)
	on.draw_string_outline(with, at, what, HORIZONTAL_ALIGNMENT_LEFT, -1, size, clampi(size / 5, 3, 6), Color(0, 0, 0, 0.5 * color.a))
	on.draw_string(with, at, what, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)

static func _say_with_buttons(on: CanvasItem, what: String, at: Vector2, size: int, color: Color, side: HorizontalAlignment, weight: int, width: int) -> void:
	var with := font(weight, width)
	var tall := size * 1.3
	var pieces := [] # words, and the numbers of buttons
	var words := ""
	var long := 0.0
	for i in what.length() + 1:
		var button := RCPadIcons.button_at(what, i) if i < what.length() else -1
		if button < 0 and i < what.length():
			words += what[i]
			continue
		if words:
			pieces.append(words)
			long += with.get_string_size(words, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
			words = ""
		if button >= 0:
			pieces.append(button)
			long += RCPadIcons.wide(button, tall)
	if side != HORIZONTAL_ALIGNMENT_LEFT:
		at.x -= long * (0.5 if side == HORIZONTAL_ALIGNMENT_CENTER else 1.0)
	for piece: Variant in pieces:
		if piece is int:
			RCPadIcons.draw(on, piece, at - Vector2(0, size * 0.36), tall, color)
			at.x += RCPadIcons.wide(piece, tall)
		else:
			say(on, piece, at, size, color, HORIZONTAL_ALIGNMENT_LEFT, weight, width)
			at.x += with.get_string_size(piece, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x

## Several at once, all the same size: each [what, where, color].
static func say_all(on: CanvasItem, all: Array[Array], size: int, side := HORIZONTAL_ALIGNMENT_CENTER, weight := 600, width := 100) -> void:
	var with := font(weight, width)
	for one in all:
		if side != HORIZONTAL_ALIGNMENT_LEFT:
			one[1].x -= with.get_string_size(one[0], HORIZONTAL_ALIGNMENT_LEFT, -1, size).x * (0.5 if side == HORIZONTAL_ALIGNMENT_CENTER else 1.0)
		on.draw_string_outline(with, one[1], one[0], HORIZONTAL_ALIGNMENT_LEFT, -1, size, clampi(size / 5, 3, 6), Color(0, 0, 0, 0.5 * one[2].a))
	for one in all:
		on.draw_string(with, one[1], one[0], HORIZONTAL_ALIGNMENT_LEFT, -1, size, one[2])

## The same row of lamps as build/gauge.gd. Backwards fills it from the right.
static func lamps(on: CanvasItem, rect: Rect2, count: int, share: float, color: Color, backwards := false) -> void:
	var step := rect.size.x / count
	var lean := rect.size.y * 0.35
	var gap := minf(3.0, step * 0.3)
	var points := PackedVector2Array()
	var colors := PackedColorArray()
	var corners := PackedInt32Array()
	for i in count: # all in one go, which is far quicker to draw than one at a time
		var lit := clampf(share * count - (count - 1 - i if backwards else i), 0.0, 1.0)
		var a := rect.position + Vector2(i * step, 0)
		var its := Color(0.14, 0.165, 0.19, 0.85 * color.a).lerp(color, lit)
		for corner: int in [0, 1, 2, 0, 2, 3]:
			corners.append(points.size() + corner)
		points.append_array([a + Vector2(lean, 0), a + Vector2(lean + step - gap, 0), a + Vector2(step - gap, rect.size.y), a + Vector2(0, rect.size.y)])
		colors.append_array([its, its, its, its])
	RenderingServer.canvas_item_add_triangle_array(on.get_canvas_item(), corners, points, colors)

const CAP_SIZE := 10
const PAD_CAP := 17.0 # how tall a controller's button is there

static func cap_width(key: String) -> float:
	if key and RCPadIcons.button_at(key, 0) >= 0:
		return RCPadIcons.wide(RCPadIcons.button_at(key, 0), PAD_CAP)
	return font(600).get_string_size(key, HORIZONTAL_ALIGNMENT_LEFT, -1, CAP_SIZE).x + 10.0 if key else 0.0

## A small key, in outline, or a controller's button, to go after what it does. It starts here, and this is its middle up and down.
static func key_cap(on: CanvasItem, key: String, at: Vector2, color: Color) -> void:
	if not key:
		return
	if RCPadIcons.button_at(key, 0) >= 0:
		RCPadIcons.draw(on, RCPadIcons.button_at(key, 0), at, PAD_CAP, Color(color, minf(color.a * 1.35, 1.0)))
		return
	var wide := cap_width(key)
	var a := at - Vector2(0, 8)
	var b := at + Vector2(wide, 7)
	on.draw_polyline(PackedVector2Array([a + Vector2(3, 0), Vector2(b.x, a.y), b - Vector2(0, 3), b - Vector2(3, 0), Vector2(a.x, b.y), a + Vector2(0, 3), a + Vector2(3, 0)]), Color(color, color.a * 0.6), 1.0, true)
	on.draw_string(font(600), Vector2(a.x, at.y + 3), key, HORIZONTAL_ALIGNMENT_CENTER, wide, CAP_SIZE, color)

# --- Moving ---

## Ready to be moved, turned or stretched about its middle, wherever its container puts it.
static func loosen(what: Control) -> void:
	what.offset_transform_enabled = true
	what.offset_transform_pivot_ratio = Vector2(0.5, 0.5)

## A new move for this control, in place of whatever it was doing.
static func move(what: Control, trans := Tween.TRANS_BACK, ease_ := Tween.EASE_OUT) -> Tween:
	if what.has_meta("moving") and what.get_meta("moving"):
		what.get_meta("moving").kill()
	var made := what.create_tween().set_parallel().set_trans(trans).set_ease(ease_)
	what.set_meta("moving", made)
	return made

## Buttons swell when you point at them and give when they're pressed.
static func enliven(button: Button) -> void:
	loosen(button)
	var to := func(size: float, seconds: float) -> void:
		move(button).tween_property(button, "offset_transform_scale", Vector2.ONE * size, seconds)
	button.mouse_entered.connect(func() -> void:
		if not button.disabled:
			to.call(1.06, 0.16)
			RCSound.menu("point"))
	button.mouse_exited.connect(to.bind(1.0, 0.18))
	button.button_down.connect(to.bind(0.93, 0.05))
	button.button_down.connect(RCSound.menu.bind("press"))
	button.button_up.connect(to.bind(1.0, 0.22))

## Knocks something about for a moment, to say no.
static func shake(what: Control, by := 9.0) -> void:
	loosen(what)
	var made := what.create_tween()
	for i in 5:
		made.tween_property(what, "offset_transform_position:x", by * (1.0 - i / 5.0) * (1 if i % 2 else -1), 0.035)
	made.tween_property(what, "offset_transform_position:x", 0.0, 0.04)
