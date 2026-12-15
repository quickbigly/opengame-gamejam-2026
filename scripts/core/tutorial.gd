class_name Tutorial
extends RefCounted
## The tips shown during stages 1 and 2: one at a time, each until the player has done what it
## teaches or for a few seconds. Feed it board events (and "turned") and the time that passes.
## `tip` is the current text, or "" when there's nothing to show.

## Each step: text, and either "until" (an event type that ends it) or "seconds" (how long it
## shows). A step with neither shows for the rest of the stage. "skip_after" ends a step anyway
## once that many walls have been started. "touch" is the text said with touch (text()).
const STEPS := {
	1: [
		{"text": "Click open ice to start a snow wall. Two crews dig it both ways from where you click.",
			"touch": "Tap open ice to start a snow wall. Two crews dig it both ways from where you tap.",
			"until": "wall_started"},
		{"text": "Right-click or Space turns your next wall. The outline shows which way it will go.",
			"touch": "The Turn button turns your next wall. The outline shows which way it will go.",
			"until": "turned", "skip_after": 4},
		{"text": "A penguin that bumps a wall still being dug knocks it down, and you lose a mitten. Finished walls are safe.",
			"seconds": 7.0},
		{"text": "Ice with no penguin on it packs into snow. Cut the penguin's space down until it fits the limit (area / limit).",
			"until": "cleared"},
	],
	2: [
		{"text": "Two penguins. A space with two of them may be up to twice the limit.",
			"seconds": 8.0},
		{"text": "A space that fits turns into a huddle and glows. Huddle every penguin to clear the stage.",
			"until": "cleared"},
	],
}

var tip := ""
## The current step's words for touch ("" when they're the same as tip's).
var _touch_tip := ""
var _steps: Array = []
var _index := -1
var _timer := 0.0
var _walls := 0
## Event types seen so far: a step whose event has already happened is skipped.
var _seen := {}


func _init(stage: int) -> void:
	_steps = STEPS.get(stage, [])
	_next()


static func has_tips(stage: int) -> bool:
	return STEPS.has(stage)


## The tip in the player's words: with touch, taps and the Turn button for clicks and keys.
func text(touch: bool) -> String:
	return _touch_tip if touch and _touch_tip != "" else tip


func on_event(type: String) -> void:
	_seen[type] = true
	if type == "wall_started":
		_walls += 1
	if _index >= _steps.size():
		return
	var step: Dictionary = _steps[_index]
	if step.get("until", "") == type or (step.has("skip_after") and _walls >= step["skip_after"]):
		_next()


func update(delta: float) -> void:
	if _index >= _steps.size() or not _steps[_index].has("seconds"):
		return
	_timer -= delta
	if _timer <= 0.0:
		_next()


func _next() -> void:
	_index += 1
	while _index < _steps.size() and _seen.has(_steps[_index].get("until", "")):
		_index += 1
	if _index >= _steps.size():
		tip = ""
		_touch_tip = ""
		return
	var step: Dictionary = _steps[_index]
	tip = step["text"]
	_touch_tip = step.get("touch", "")
	_timer = step.get("seconds", 0.0)
