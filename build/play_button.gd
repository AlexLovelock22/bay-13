class_name RCPlayButton
extends RCBattleDoor
## PLAY, in the corner of the BATTLE screen: the same door as BATTLE in the garage, in the other corner and so leaning in from the other side.

var says := "Play"
var ready_ := true: ## Whether there's anything to play. It can still be clicked, to be told why not.
	set(to):
		ready_ = to
		dead = not ready_ and not busy
var busy := false: ## Looking for a match, or anything else that a click calls off.
	set(to):
		busy = to
		waiting = to
		dead = not ready_ and not busy

func _init() -> void:
	super()
	_shape = PackedVector2Array([Vector2.ZERO, Vector2(BIG.x, 0), BIG, Vector2(LEAN, BIG.y)])

func _draw_name() -> void:
	var big := 86
	while big > 40 and RCUi.font(750).get_string_size(says, HORIZONTAL_ALIGNMENT_LEFT, -1, big).x > BIG.x - 200.0:
		big -= 2
	_write(says, big, "" if dead or waiting else RCPadIcons.word(JOY_BUTTON_A) if RCGamepad.used else "Enter")
