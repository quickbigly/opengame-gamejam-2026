class_name Ball
extends RefCounted
## A ball bouncing around the grid. Positions and sizes are in cells: cell (x, y) covers
## [x, x + 1) × [y, y + 1).

enum Kind { BASIC, SWIFT, BIG, SPLITTER, DRIFTER }

const DEFAULT_RADIUS := 0.35
const DEFAULT_SPEED := 10.0  # cells per second
## Each substep moves the ball at most this fraction of its radius, so it can't skip a wall.
const MAX_STEP_OF_RADIUS := 0.5

## Rule names, used by the test hooks and the balance tools. Players see KIND_LABELS.
const KIND_NAMES := ["Basic", "Swift", "Big", "Splitter", "Drifter"]
const KIND_LABELS := ["Penguin", "Puffin", "Walrus", "Snowball", "Tuber"]
const KIND_TEXT := [
	"Belly-slides: each bounce slows it, and it picks up speed again down every long run.",
	"Not a penguin, and in a hurry: 1.5× as fast. Every few seconds it crouches and hops, and in the air it clears a growing wall.",
	"Twice the size, and counts as 1.5 penguins toward its huddle's limit. Every few seconds it slumps down for a rest.",
	"Two chicks in a snowball that gathers snow as it rolls. It bursts into two penguins the first time its space drops below half the floe.",
	"Spins in an inner tube, so its path curves. Each bounce spins it the other way, hard, and the spin dies down as it slides.",
]
const SWIFT_SPEED := 1.5
const BIG_RADIUS := 2.0
const BIG_WEIGHT := 1.5
## How fast a Drifter's heading turns, in radians per second, when it has slid a while. Its
## turning circle (speed / rate, 20 cells at the default speed) is wider than the field, so it
## always meets a wall.
const DRIFT_RATE := 0.5

## Penguin (Basic): a bounce drops its pace to SLIDE_MIN, and it gains SLIDE_GAIN a second back
## up to SLIDE_MAX (0.9 to 1.1 takes 1 s of sliding).
const SLIDE_MIN := 0.9
const SLIDE_MAX := 1.1
const SLIDE_GAIN := 0.2
## Puffin (Swift): one hop every HOP_EVERY seconds of moving. It crouches for CROUCH_TIME, then
## is in the air for HOP_TIME; in the air it passes over growing halves without touching them.
const HOP_EVERY := 2.4
const CROUCH_TIME := 0.3
const HOP_TIME := 0.45
## Walrus (Big): one rest every REST_EVERY seconds. It slows to a stop over REST_EASE, lies
## still for REST_TIME, then gets going again over REST_EASE.
const REST_EVERY := 6.5
const REST_TIME := 0.7
const REST_EASE := 0.4
## Snowball (Splitter): grows SNOW_GROWTH of its first radius a second, up to SNOW_MAX times it,
## whenever the bigger ball still fits where it is.
const SNOW_GROWTH := 0.02
const SNOW_MAX := 1.4
## Tuber (Drifter): a bounce reverses its spin and kicks its turn rate to SPIN_KICK × DRIFT_RATE;
## the extra dies away with this time constant, in seconds.
const SPIN_KICK := 1.4
const SPIN_SETTLE := 1.5

var position: Vector2
var velocity: Vector2
var radius: float
var kind := Kind.BASIC
## How many balls this one counts as toward a pen's limit.
var weight := 1.0
## Radians per second the velocity turns by (Drifters only).
var turn_rate := 0.0
## Set by the board when the ball is in a locked pen.
var locked := false
## How much of `velocity` it moves at right now: a penguin's slide, a walrus's rest. `velocity`
## keeps the heading and the full speed, so everything that reads it (bounces, Repel, the
## Splitter's burst) sees the kind's real speed.
var pace := 1.0
## Seconds into its kind's habit cycle (a puffin's hops, a walrus's rests). Runs only while the
## ball moves, so Freeze and Cold Snap hold it too.
var clock := 0.0
## Its radius when it was made (a snowball grows from it; its chicks are this size).
var base_radius: float
## Breathing holes (Grid): the cell index of the hole it last came out of, while its centre is
## still on it (it can't dive straight back in), else -1; how many times it has dived, and the
## hole it last went into (cell units, its centre).
var hole := -1
var dives := 0
var dived_from := Vector2.ZERO


func _init(start: Vector2, start_velocity: Vector2, ball_radius := DEFAULT_RADIUS) -> void:
	position = start
	velocity = start_velocity
	radius = ball_radius
	base_radius = ball_radius


## A ball of the given kind. Speed and radius are the base values before the kind's own changes;
## turn_sign (+1 or -1) is which way a Drifter curves.
static func of_kind(ball_kind: Kind, start: Vector2, direction: Vector2, speed := DEFAULT_SPEED, base_radius := DEFAULT_RADIUS, turn_sign := 1) -> Ball:
	var kind_speed := speed * (SWIFT_SPEED if ball_kind == Kind.SWIFT else 1.0)
	var kind_radius := base_radius * (BIG_RADIUS if ball_kind == Kind.BIG else 1.0)
	var ball := Ball.new(start, direction.normalized() * kind_speed, kind_radius)
	ball.kind = ball_kind
	if ball_kind == Kind.BIG:
		ball.weight = BIG_WEIGHT
	elif ball_kind == Kind.DRIFTER:
		ball.turn_rate = DRIFT_RATE * signi(turn_sign)
	# Habit cycles start at a point set by where the ball starts, so a crowd doesn't hop or rest in
	# step, and a seeded run stays the same without drawing more random numbers.
	var cycle := HOP_EVERY if ball_kind == Kind.SWIFT else REST_EVERY
	ball.clock = fposmod(start.x * 0.618 + start.y * 0.382, 1.0) * cycle * 0.8
	return ball


func copy() -> Ball:
	var twin := Ball.new(position, velocity, radius)
	twin.kind = kind
	twin.weight = weight
	twin.turn_rate = turn_rate
	twin.locked = locked
	twin.pace = pace
	twin.clock = clock
	twin.base_radius = base_radius
	twin.hole = hole
	twin.dives = dives
	twin.dived_from = dived_from
	return twin


## A puffin in the air: it passes over growing halves without touching them.
func is_airborne() -> bool:
	return kind == Kind.SWIFT and fposmod(clock, HOP_EVERY) >= HOP_EVERY - HOP_TIME


## How far through its hop a puffin is (0 to 1), or -1 on the ground.
func hop_progress() -> float:
	if not is_airborne():
		return -1.0
	return (fposmod(clock, HOP_EVERY) - (HOP_EVERY - HOP_TIME)) / HOP_TIME


## How far into its crouch before a hop a puffin is (0 to 1), or -1 when it isn't crouching.
func crouch_progress() -> float:
	if kind != Kind.SWIFT:
		return -1.0
	var into := fposmod(clock, HOP_EVERY) - (HOP_EVERY - HOP_TIME - CROUCH_TIME)
	return into / CROUCH_TIME if into >= 0.0 and into < CROUCH_TIME else -1.0


## A walrus's pace at a point in its rest cycle: 1 while moving, easing to 0, still, easing back.
static func rest_pace(at: float) -> float:
	var t := fposmod(at, REST_EVERY)
	var slow_from := REST_EVERY - REST_TIME - 2.0 * REST_EASE
	if t < slow_from:
		return 1.0
	t -= slow_from
	if t < REST_EASE:
		return smoothstep(1.0, 0.0, t / REST_EASE)
	t -= REST_EASE
	if t < REST_TIME:
		return 0.0
	return smoothstep(0.0, 1.0, (t - REST_TIME) / REST_EASE)


## Runs the kind's habit for dt seconds: the clock, the walrus's rests, a penguin regaining
## speed, a snowball growing and a tube's spin settling.
func _habit(grid: Grid, dt: float) -> void:
	clock += dt
	match kind:
		Kind.BASIC:
			pace = minf(SLIDE_MAX, pace + SLIDE_GAIN * dt)
		Kind.BIG:
			pace = rest_pace(clock)
		Kind.SPLITTER:
			var was := radius
			radius = minf(base_radius * SNOW_MAX, radius + base_radius * SNOW_GROWTH * dt)
			if radius > was and overlaps_filled(grid, position):
				radius = was  # no room to grow here
		Kind.DRIFTER:
			var settled := DRIFT_RATE * signf(turn_rate)
			turn_rate = settled + (turn_rate - settled) * exp(-dt / SPIN_SETTLE)


## What a bounce does to the kind: a penguin loses speed, a tube spins hard the other way.
func _bounced() -> void:
	match kind:
		Kind.BASIC:
			pace = SLIDE_MIN
		Kind.DRIFTER:
			turn_rate = -signf(turn_rate) * DRIFT_RATE * SPIN_KICK


## A diagonal velocity with the given speed. Each sign is +1 or -1.
static func diagonal(speed: float, x_sign: int, y_sign: int) -> Vector2:
	return Vector2(x_sign, y_sign).normalized() * speed


static func circle_overlaps_rect(center: Vector2, r: float, rect: Rect2) -> bool:
	var nearest := center.clamp(rect.position, rect.end)
	return center.distance_squared_to(nearest) < r * r


## The cells a circle's bounding box touches, inclusive.
static func cells_under(center: Vector2, r: float) -> Rect2i:
	var top_left := Vector2i(floori(center.x - r), floori(center.y - r))
	var bottom_right := Vector2i(floori(center.x + r), floori(center.y + r))
	return Rect2i(top_left, bottom_right - top_left + Vector2i.ONE)


func cell() -> Vector2i:
	return Vector2i(floori(position.x), floori(position.y))


func overlaps_rect(rect: Rect2) -> bool:
	return circle_overlaps_rect(position, radius, rect)


func overlaps_filled(grid: Grid, at: Vector2) -> bool:
	var area := cells_under(at, radius)
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			var c := Vector2i(x, y)
			if grid.is_filled(c) and circle_overlaps_rect(at, radius, Rect2(c, Vector2.ONE)):
				return true
	return false


## Moves the ball for dt seconds, bouncing off filled cells one axis at a time.
func step(grid: Grid, dt: float) -> void:
	_habit(grid, dt)
	var distance := velocity.length() * pace * dt
	var substeps := maxi(1, ceili(distance / (radius * MAX_STEP_OF_RADIUS)))
	var sub_dt := dt / substeps
	var move_dt := sub_dt * pace
	for i in substeps:
		if turn_rate != 0.0:
			velocity = velocity.rotated(turn_rate * move_dt)
		var bounced := false
		var moved_x := position + Vector2(velocity.x * move_dt, 0.0)
		if overlaps_filled(grid, moved_x):
			velocity.x = -velocity.x
			bounced = true
		else:
			position = moved_x
		var moved_y := position + Vector2(0.0, velocity.y * move_dt)
		if overlaps_filled(grid, moved_y):
			velocity.y = -velocity.y
			bounced = true
		else:
			position = moved_y
		if bounced:
			_bounced()
		if grid.has_holes():
			_use_holes(grid)


## A ball whose centre comes onto a breathing hole comes out of its partner, heading the same
## way, if the grid says the partner leads somewhere and it fits there. A puffin in mid-hop
## passes over.
func _use_holes(grid: Grid) -> void:
	var at := cell()
	var index := grid.index_of(at) if grid.in_bounds(at) else -1
	if index == hole:
		return
	hole = -1
	if index < 0 or is_airborne():
		return
	var exit := grid.hole_exit(index)
	if exit < 0:
		return
	var to := Vector2(grid.cell_of(exit)) + Vector2(0.5, 0.5)
	if overlaps_filled(grid, to):
		return
	dived_from = position
	position = to
	hole = exit
	dives += 1
