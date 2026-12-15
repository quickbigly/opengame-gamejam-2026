class_name Gestures
extends RefCounted
## Touch on the floe, as gestures: fed each finger's touches and drags (canvas pixels, wall-clock
## seconds), it turns them into what they mean. One finger that lifts where it landed is a tap (dig
## there); one held still for LONG_PRESS is a long press (Snow Cross, when the build has it); one
## that moves past MOVE_SLOP drags the view; two pinch to zoom and pan together. Every finger's end
## counts, cancelled or not (cancel() drops them all), so no finger is left holding the view.

## How far (canvas pixels) a finger moves before it's a drag, not a tap.
const MOVE_SLOP := 14.0
## How long (seconds) a still finger is held before it's a long press.
const LONG_PRESS := 0.45

## Whether a still finger held LONG_PRESS is a long press; otherwise it is still a tap on lifting.
var long_press_on := false

## Each finger down: index -> {"start", "at", "t0"}.
var _fingers := {}
## "" (no finger), "press" (one still finger: a tap so far), "pan" (one finger dragging), "pinch"
## (two fingers), "done" (the press was used up: nothing more until every finger lifts).
var mode := ""
var _press_index := -1


## A finger touched (pressed) or lifted. Returns what it meant, as actions (see the class doc):
## {"type": "tap" or "long_press", "at"}, {"type": "pan", "by"}, {"type": "zoom", "at", "factor"}.
func touch(index: int, at: Vector2, pressed: bool, now: float) -> Array:
	var actions: Array = []
	if pressed:
		if _fingers.has(index) or _fingers.size() >= 2:
			return actions
		_fingers[index] = {"start": at, "at": at, "t0": now}
		if _fingers.size() == 1:
			mode = "press"
			_press_index = index
		else:
			mode = "pinch"  # a second finger: never a tap now
		return actions
	if not _fingers.has(index):
		return actions
	if mode == "press" and index == _press_index:
		actions.append({"type": "tap", "at": at})
		mode = "done"
	_fingers.erase(index)
	if _fingers.is_empty():
		mode = ""
		_press_index = -1
	elif mode == "pinch":
		# One finger left of a pinch: it carries on dragging the view.
		mode = "pan"
		var left: Dictionary = _fingers.values()[0]
		left["start"] = left["at"]
	return actions


## A finger moved.
func drag(index: int, at: Vector2, _now: float) -> Array:
	var actions: Array = []
	if not _fingers.has(index):
		return actions
	var finger: Dictionary = _fingers[index]
	var was: Vector2 = finger["at"]
	match mode:
		"press":
			finger["at"] = at
			if at.distance_to(finger["start"]) > MOVE_SLOP:
				mode = "pan"
				actions.append({"type": "pan", "by": at - finger["start"]})
		"pan":
			finger["at"] = at
			actions.append({"type": "pan", "by": at - was})
		"pinch":
			var other: Dictionary = {}
			for i in _fingers:
				if i != index:
					other = _fingers[i]
			var them: Vector2 = other["at"]
			finger["at"] = at
			var centre_was := (was + them) * 0.5
			var centre := (at + them) * 0.5
			var span_was := was.distance_to(them)
			var span := at.distance_to(them)
			if centre != centre_was:
				actions.append({"type": "pan", "by": centre - centre_was})
			if span_was > 1.0 and span > 1.0 and not is_equal_approx(span, span_was):
				actions.append({"type": "zoom", "at": centre, "factor": span / span_was})
		_:
			finger["at"] = at
	return actions


## Each frame: a still finger held long enough becomes a long press (when long presses are on).
func update(now: float) -> Array:
	if mode != "press" or not long_press_on or not _fingers.has(_press_index):
		return []
	var finger: Dictionary = _fingers[_press_index]
	if now - float(finger["t0"]) < LONG_PRESS:
		return []
	mode = "done"
	return [{"type": "long_press", "at": finger["at"]}]


## Every finger lifted at once (the touch was cancelled, or the window lost focus).
func cancel() -> void:
	_fingers.clear()
	mode = ""
	_press_index = -1


## Whether one still finger is down (a tap or long press so far): the board previews a wall there.
func pressing() -> bool:
	return mode == "press"


## Where the pressing finger is, in canvas pixels.
func press_at() -> Vector2:
	return _fingers[_press_index]["at"] if _fingers.has(_press_index) else Vector2(-1, -1)


## How far (0 to 1) the pressing finger is towards a long press; 0 when none is coming.
func press_progress(now: float) -> float:
	if mode != "press" or not long_press_on or not _fingers.has(_press_index):
		return 0.0
	return clampf((now - float(_fingers[_press_index]["t0"])) / LONG_PRESS, 0.0, 1.0)


## How many fingers are down.
func fingers() -> int:
	return _fingers.size()
