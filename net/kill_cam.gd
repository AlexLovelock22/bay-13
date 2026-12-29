class_name RCKillCam
extends RefCounted
## Who you see while you wait to come back: whoever destroyed you, for a few seconds, then your own team, one at a time.
## build/drive.gd moves the camera, and net/match_hud.gd says who it is.

const PAUSE := 0.7 # seconds of your own robot coming apart first
const KILLER := 5.0 # and of whoever did it, if you're gone that long

var on := false
var _client: RCClient
var _killer := -1 # -1 once you've seen enough of them, or if it was nobody
var _for := 0.0

func _init(client: RCClient) -> void:
	_client = client
	client.destroyed.connect(func(number: int, by: int) -> void:
		if client.is_me(number):
			on = true
			_for = 0.0
			_killer = -1 if client.is_me(by) else by
			client.following = -1)

func end() -> void:
	on = false
	_client.following = -1

## The robot you're following, if there's one.
func robot() -> RCRobot:
	return _client.beside() if on else null

## Whether it's somebody new.
func step(delta: float) -> bool:
	_for += delta
	if _for < PAUSE:
		return false
	var was := _client.following
	if _killer >= 0 and _for < PAUSE + KILLER and _client.is_alive(_killer):
		_client.following = _killer
	else:
		if _killer >= 0:
			_killer = -1
			_client.following = -1
		if not _client.is_alive(_client.following):
			next(1)
	return _client.following >= 0 and _client.following != was

## The next of your team, or the one before. Not till you've seen who did it.
func next(way: int) -> void:
	if _killer >= 0 or _for < PAUSE:
		return
	var mates := _client.everyone().filter(func(who: Array) -> bool: return who[1] == _client.team and not _client.is_me(who[0])).map(func(who: Array) -> int: return who[0])
	mates.sort()
	var at := mates.find(_client.following)
	_client.following = -1 if not mates else mates[0] if at < 0 else mates[posmod(at + way, mates.size())]
