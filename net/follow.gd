class_name RCFollow
extends RefCounted
## Moves a robot that's being driven on another computer to where it's reported to be.
## Reports arrive unevenly, so it's shown a little in the past, just long enough ago that the next report is nearly always here
## already, and glides from one to the next. The server doesn't show anyone anything: it uses the newest.

const WINDOW := 1.0 # seconds of reports looked at to judge how late they come, and the same again before that
const MOST_LATE := 0.25
const GUESS := 0.1 # seconds it carries on at the same speed when nothing arrives
const KEPT := 120

var smooth := true
var delay := 0.0 # seconds in the past it's being shown, not counting the trip here
var _states: Array[RCState] = []
var _low := INF # the shortest and longest that reports took to get here. The two clocks aren't set alike, so only the
var _high := -INF # difference means anything
var _low_before := INF
var _high_before := -INF
var _window := 0.0
var _play := -INF # the moment being shown, by their clock
var _shown := 0.0 # the moment it's really at, which is that unless nothing had arrived, and the one before
var _shown_before := 0.0
var _jumps := -1
var _reloads := -1

static func now() -> float:
	return Time.get_ticks_usec() / 1000000.0

func newest() -> RCState:
	return _states.back() if _states else null

func add(state: RCState) -> void:
	if _states and state.time <= _states.back().time:
		return # overtaken by a later one
	_states.append(state)
	if _states.size() > KEPT:
		_states.pop_front()
	var arrived := now()
	if arrived - _window > WINDOW:
		_low_before = _low
		_high_before = _high
		_low = INF
		_high = -INF
		_window = arrived
	_low = minf(_low, arrived - state.time)
	_high = maxf(_high, arrived - state.time)

## It's back at its start: what's known is about the robot that was destroyed.
func forget() -> void:
	_states.clear()
	_jumps = -1

## The moment it's being drawn at, between two physics steps, by their clock.
func shown() -> float:
	return lerpf(_shown_before, _shown, Engine.get_physics_interpolation_fraction())

## Where it was at a moment, or null if that's too long ago to know.
func at_time(when: float) -> RCState:
	if not _states or when < _states[0].time - 0.1:
		return null
	var i := _states.size() - 1
	while i > 0 and _states[i].time > when:
		i -= 1
	return _between(i, when)

func _between(i: int, when: float) -> RCState:
	var from := _states[i]
	if when <= from.time:
		return from
	if i == _states.size() - 1:
		return from.ahead(minf(when - from.time, GUESS))
	var to := _states[i + 1]
	if to.jumps != from.jumps or to.epoch != from.epoch:
		return from
	return from.blend(to, (when - from.time) / (to.time - from.time))

## Every physics step.
func step(entry: RCArena.Entry, delta: float) -> void:
	if not _states:
		return
	var state := _due(delta) if smooth else newest()
	var controls := entry.controls
	controls.throttle = state.throttle
	controls.steer = state.steer
	controls.climb = state.climb
	controls.firing = state.firing
	controls.second = state.second
	controls.view = state.view()
	if _reloads >= 0 and state.reloads != _reloads:
		controls.reload = true
	_reloads = state.reloads
	var jumps := state.epoch << 8 | state.jumps
	entry.robot.follow(delta, state, jumps != _jumps)
	_jumps = jumps

func _due(delta: float) -> RCState:
	var low := minf(_low, _low_before)
	var high := minf(maxf(_high, _high_before), low + MOST_LATE)
	delay = high - low + 1.0 / RCLink.RATE
	var wanted := now() - low - delay
	_play += delta
	if absf(wanted - _play) > 0.3:
		_play = wanted
	else:
		_play += (wanted - _play) * minf(delta * 2.0, 1.0) # a touch faster or slower, rather than a jump
	while _states.size() > 1 and _states[1].time <= _play:
		_states.pop_front()
	_shown_before = _shown
	_shown = clampf(_play, _states[0].time, _states.back().time + GUESS)
	return _between(0, _play)
