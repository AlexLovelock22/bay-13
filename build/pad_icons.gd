class_name RCPadIcons
extends RefCounted
## Pictures of a controller's buttons, to go wherever a key would be shown. In some text a button is one character, that no letter uses,
## so it can be put in with the words (`of`), and RCUi.say and RCUi.key_cap draw it. Labels can't: those get its name (`word`).

const LEFT := 110 # the sticks themselves, not clicking them
const RIGHT := 111
const DPAD := 112 # all of it
const FROM := 0xE100
const BACK := Color(0.05, 0.06, 0.07)
const WAYS := { JOY_BUTTON_DPAD_UP: Vector2.UP, JOY_BUTTON_DPAD_DOWN: Vector2.DOWN, JOY_BUTTON_DPAD_LEFT: Vector2.LEFT, JOY_BUTTON_DPAD_RIGHT: Vector2.RIGHT }
const SIDES := [JOY_BUTTON_LEFT_SHOULDER, JOY_BUTTON_RIGHT_SHOULDER, RCGamepad.LT, RCGamepad.RT]
const PAINT := { JOY_BUTTON_A: Color(0.46, 0.84, 0.36), JOY_BUTTON_B: Color(1.0, 0.40, 0.34), JOY_BUTTON_X: Color(0.36, 0.68, 1.0), JOY_BUTTON_Y: Color(1.0, 0.80, 0.26) }
const SONY_PAINT := { JOY_BUTTON_A: Color(0.55, 0.72, 1.0), JOY_BUTTON_B: Color(1.0, 0.45, 0.42), JOY_BUTTON_X: Color(0.96, 0.58, 0.82), JOY_BUTTON_Y: Color(0.38, 0.86, 0.70) }
## What they're called. Godot goes by where they are, so A is always the bottom one.
const NAMES := {
	"xbox": { JOY_BUTTON_A: "A", JOY_BUTTON_B: "B", JOY_BUTTON_X: "X", JOY_BUTTON_Y: "Y", JOY_BUTTON_LEFT_SHOULDER: "LB", JOY_BUTTON_RIGHT_SHOULDER: "RB",
		RCGamepad.LT: "LT", RCGamepad.RT: "RT", JOY_BUTTON_BACK: "View", JOY_BUTTON_START: "Menu" },
	"sony": { JOY_BUTTON_A: "Cross", JOY_BUTTON_B: "Circle", JOY_BUTTON_X: "Square", JOY_BUTTON_Y: "Triangle", JOY_BUTTON_LEFT_SHOULDER: "L1", JOY_BUTTON_RIGHT_SHOULDER: "R1",
		RCGamepad.LT: "L2", RCGamepad.RT: "R2", JOY_BUTTON_BACK: "Create", JOY_BUTTON_START: "Options" },
	"nintendo": { JOY_BUTTON_A: "B", JOY_BUTTON_B: "A", JOY_BUTTON_X: "Y", JOY_BUTTON_Y: "X", JOY_BUTTON_LEFT_SHOULDER: "L", JOY_BUTTON_RIGHT_SHOULDER: "R",
		RCGamepad.LT: "ZL", RCGamepad.RT: "ZR", JOY_BUTTON_BACK: "Minus", JOY_BUTTON_START: "Plus" },
}
const ANY := { JOY_BUTTON_LEFT_STICK: "left stick click", JOY_BUTTON_RIGHT_STICK: "right stick click", JOY_BUTTON_DPAD_UP: "D-pad up", JOY_BUTTON_DPAD_DOWN: "D-pad down",
	JOY_BUTTON_DPAD_LEFT: "D-pad left", JOY_BUTTON_DPAD_RIGHT: "D-pad right", LEFT: "left stick", RIGHT: "right stick", DPAD: "D-pad" }

## For a sentence.
static func word(button: int) -> String:
	return NAMES[RCGamepad.make].get(button, ANY.get(button, ""))

static func of(button: int) -> String:
	return char(FROM + button)

## The button a character stands for, or -1 if it's just a letter.
static func button_at(text: String, i: int) -> int:
	var code := text.unicode_at(i) - FROM
	return code if code >= 0 and code <= DPAD else -1

static func is_in(text: String) -> bool:
	for i in text.length():
		if button_at(text, i) >= 0:
			return true
	return false

static func wide(button: int, tall: float) -> float:
	return tall * 1.45 if button in SIDES else tall

## Starts here, and this is its middle up and down. The coloured ones are always their own colour, and as see-through as this one.
static func draw(on: CanvasItem, button: int, at: Vector2, tall: float, color: Color, lit := 0.0) -> void:
	var r := tall / 2.0
	var mid := at + Vector2(wide(button, tall) / 2.0, 0.0)
	var thin := maxf(tall * 0.085, 1.2)
	var back := Color(BACK.lerp(RCUi.CYAN, lit * 0.6), 0.9 * color.a)
	if button in PAINT:
		var paint := Color((SONY_PAINT if RCGamepad.make == "sony" else PAINT if RCGamepad.make == "xbox" else { }).get(button, Color(color, 1.0)), color.a)
		on.draw_circle(mid, r, back, true, -1.0, true)
		on.draw_arc(mid, r - thin / 2.0, 0.0, TAU, 28, Color(paint, color.a * 0.75), thin, true)
		if RCGamepad.make == "sony":
			_shape(on, button, mid, r * 0.44, paint, thin * 1.2)
		else:
			_letter(on, word(button), mid, tall * 0.70, paint)
	elif button in SIDES:
		var half := Vector2(tall * 0.725, r * 0.84)
		var cut := tall * 0.3 # the corner that's round on the real one
		var outer := -1.0 if button in [JOY_BUTTON_LEFT_SHOULDER, RCGamepad.LT] else 1.0
		var ring := PackedVector2Array([mid + Vector2(-outer * half.x, -half.y), mid + Vector2(outer * (half.x - cut), -half.y), mid + Vector2(outer * half.x, cut - half.y),
			mid + Vector2(outer * half.x, half.y), mid + Vector2(-outer * half.x, half.y)])
		on.draw_colored_polygon(ring, back)
		ring.append(ring[0])
		on.draw_polyline(ring, Color(color, color.a * 0.75), thin, true)
		_letter(on, word(button), mid, tall * 0.58, color)
	elif button == DPAD or button in WAYS:
		var arm := r * 0.36
		var far := r * 0.94
		on.draw_colored_polygon(PackedVector2Array([mid + Vector2(-arm, -far), mid + Vector2(arm, -far), mid + Vector2(arm, -arm), mid + Vector2(far, -arm), mid + Vector2(far, arm), mid + Vector2(arm, arm),
			mid + Vector2(arm, far), mid + Vector2(-arm, far), mid + Vector2(-arm, arm), mid + Vector2(-far, arm), mid + Vector2(-far, -arm), mid + Vector2(-arm, -arm)]),
			Color(color, color.a * (0.9 if button == DPAD else 0.38)).lerp(RCUi.CYAN, lit * 0.6))
		if button in WAYS:
			var way: Vector2 = WAYS[button]
			var side := way.orthogonal() * arm
			on.draw_colored_polygon(PackedVector2Array([mid + side, mid + way * far + side, mid + way * far - side, mid - side]), Color(RCUi.CYAN, color.a))
	elif button in [LEFT, RIGHT, JOY_BUTTON_LEFT_STICK, JOY_BUTTON_RIGHT_STICK]:
		var says := "L" if button in [LEFT, JOY_BUTTON_LEFT_STICK] else "R"
		var clicks := button in [JOY_BUTTON_LEFT_STICK, JOY_BUTTON_RIGHT_STICK]
		on.draw_circle(mid, r, back, true, -1.0, true)
		if clicks: # a whole ring, pushed in
			on.draw_arc(mid, r - thin / 2.0, 0.0, TAU, 28, color, thin, true)
			says += "3" if RCGamepad.make == "sony" else "S"
		else: # four pieces, for the ways it goes
			for i in 4:
				on.draw_arc(mid, r - thin / 2.0, i * PI / 2.0 - 0.5, i * PI / 2.0 + 0.5, 8, color, thin, true)
		_letter(on, says, mid, tall * (0.50 if clicks else 0.62), color)
	else: # the two small ones in the middle
		on.draw_circle(mid, r, back, true, -1.0, true)
		on.draw_arc(mid, r - thin / 2.0, 0.0, TAU, 28, Color(color, color.a * 0.75), thin, true)
		var s := r * 0.46
		if RCGamepad.make == "nintendo":
			on.draw_line(mid - Vector2(s, 0), mid + Vector2(s, 0), color, thin * 1.3, true)
			if button == JOY_BUTTON_START:
				on.draw_line(mid - Vector2(0, s), mid + Vector2(0, s), color, thin * 1.3, true)
		elif button == JOY_BUTTON_START: # three lines
			for i in 3:
				on.draw_line(mid + Vector2(-s, (i - 1) * s * 0.75), mid + Vector2(s, (i - 1) * s * 0.75), color, thin, true)
		elif RCGamepad.make == "sony": # three rays
			for i in 3:
				var ray := Vector2.UP.rotated((i - 1) * 0.6)
				on.draw_line(mid + Vector2(0, s) + ray * s * 0.8, mid + Vector2(0, s) + ray * s * 2.0, color, thin, true)
		else: # two windows
			on.draw_rect(Rect2(mid - Vector2(s, s), Vector2(s, s) * 1.3), color, false, thin)
			on.draw_rect(Rect2(mid - Vector2(s, s) * 0.3, Vector2(s, s) * 1.3), color)

static func _letter(on: CanvasItem, says: String, mid: Vector2, big: float, color: Color) -> void:
	var size := maxi(roundi(big), 6)
	var long := RCUi.font(700).get_string_size(says, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	on.draw_string(RCUi.font(700), mid + Vector2(-long / 2.0, size * 0.36), says, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)

static func _shape(on: CanvasItem, button: int, mid: Vector2, s: float, color: Color, thin: float) -> void:
	match button:
		JOY_BUTTON_A:
			on.draw_line(mid - Vector2(s, s), mid + Vector2(s, s), color, thin, true)
			on.draw_line(mid + Vector2(-s, s), mid + Vector2(s, -s), color, thin, true)
		JOY_BUTTON_B:
			on.draw_arc(mid, s * 1.1, 0.0, TAU, 20, color, thin, true)
		JOY_BUTTON_X:
			on.draw_rect(Rect2(mid - Vector2(s, s), Vector2(s, s) * 2.0), color, false, thin)
		JOY_BUTTON_Y:
			on.draw_polyline(PackedVector2Array([mid + Vector2(0, -s * 1.2), mid + Vector2(s * 1.1, s * 0.75), mid + Vector2(-s * 1.1, s * 0.75), mid + Vector2(0, -s * 1.2)]), color, thin, true)

## A row of [[buttons], what they do], from here. `side` is how far along it this is: 0, 0.5 or 1.
static func row(on: CanvasItem, hints: Array, at: Vector2, tall: float, side: float) -> void:
	var size := roundi(tall * 0.72)
	var with := RCUi.font(500)
	var long := -tall
	for hint: Array in hints:
		for button: int in hint[0]:
			long += wide(button, tall) + tall * 0.18
		long += with.get_string_size(hint[1], HORIZONTAL_ALIGNMENT_LEFT, -1, size).x + tall * 1.2
	var x := at.x - long * side
	RCUi.plate(on, Rect2(x - tall * 0.7, at.y - tall * 0.8, long + tall * 1.4, tall * 1.6), Color(RCUi.FRAME, 0.86), Color(RCUi.EDGE, 0.55), 6)
	for hint: Array in hints:
		for button: int in hint[0]:
			draw(on, button, Vector2(x, at.y), tall, RCUi.ARMOUR, float(RCKeys.is_button_down(button)))
			x += wide(button, tall) + tall * 0.18
		x += tall * 0.2
		on.draw_string(with, Vector2(x, at.y + size * 0.36), hint[1], HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(0.86, 0.89, 0.91))
		x += with.get_string_size(hint[1], HORIZONTAL_ALIGNMENT_LEFT, -1, size).x + tall
