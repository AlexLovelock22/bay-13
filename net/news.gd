class_name RCNews
extends RefCounted
## What the server says about everyone (net/server.gd): how many have the game open, and what's going on in each tier. The BATTLE screen
## shows it (net/queue_board.gd).

const EACH := 6 # numbers for each tier

var online := 0
var _tiers := PackedInt32Array() # for each: in the queue, playing, seconds until its match starts or -1, matches going, and the first one's score, best first
var _came := Time.get_ticks_msec()

## Null if that's not what they are.
static func read(numbers: PackedInt32Array) -> RCNews:
	if numbers.size() != 1 + EACH * RCTiers.COUNT:
		return null
	var news := RCNews.new()
	news.online = maxi(numbers[0], 0)
	news._tiers = numbers.slice(1)
	return news

func queued(tier: int) -> int:
	return _tiers[(tier - 1) * EACH]

func playing(tier: int) -> int:
	return _tiers[(tier - 1) * EACH + 1]

## Seconds until that tier's queue goes in, or -1 if it isn't counting down.
func until(tier: int) -> int:
	var then := _tiers[(tier - 1) * EACH + 2]
	@warning_ignore("integer_division")
	return maxi(then - (Time.get_ticks_msec() - _came) / 1000, 0) if then >= 0 else -1

func matches(tier: int) -> int:
	return _tiers[(tier - 1) * EACH + 3]

func score(tier: int) -> Vector2i:
	return Vector2i(_tiers[(tier - 1) * EACH + 4], _tiers[(tier - 1) * EACH + 5])

static func clock(seconds: int) -> String:
	@warning_ignore("integer_division")
	return "%d:%02d" % [seconds / 60, seconds % 60]

## What's going on in a tier, in a few words.
func says(tier: int) -> String:
	if until(tier) >= 0:
		return "Starting in %s" % clock(until(tier))
	if queued(tier):
		return "Waiting for room"
	if matches(tier) > 1:
		return "%d matches on" % matches(tier)
	if matches(tier):
		return "Match on: %d to %d" % [score(tier).x, score(tier).y]
	return "Empty"
