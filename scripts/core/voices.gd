class_name Voices
extends RefCounted
## Creature voices: every kind has one (Audio's voice_<kind>), heard when its huddle locks and
## when it breaks a wall. A voice is panned toward where its creature is on screen, and at most
## MAX_AT_ONCE sound at once (Audio keeps two players for them): a huddle of many kinds voices its
## rarest two.

const MAX_AT_ONCE := 2
## How far to one side a voice at the screen's edge is panned (1 would be hard left or right).
const PAN_WIDTH := 0.8


## The voice of a kind of creature.
static func sound_for(kind: int) -> String:
	return "voice_" + str(Ball.KIND_NAMES[kind]).to_lower()


## The pan for a creature `x` pixels across a screen `width` wide: -PAN_WIDTH at the left edge,
## 0 in the middle, PAN_WIDTH at the right.
static func pan(x: float, width: float) -> float:
	if width <= 0.0:
		return 0.0
	return clampf((x / width) * 2.0 - 1.0, -1.0, 1.0) * PAN_WIDTH


## Which creatures of `balls` speak: one per kind, the rarest kinds first (the later in Ball.Kind),
## and at most MAX_AT_ONCE.
static func speakers(balls: Array[Ball]) -> Array[Ball]:
	var by_kind := {}
	for ball in balls:
		if not by_kind.has(ball.kind):
			by_kind[ball.kind] = ball
	var kinds := by_kind.keys()
	kinds.sort()
	kinds.reverse()
	var found: Array[Ball] = []
	for kind in kinds.slice(0, MAX_AT_ONCE):
		found.append(by_kind[kind])
	return found
