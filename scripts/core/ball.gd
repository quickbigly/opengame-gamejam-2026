class_name Ball
extends RefCounted
## A ball bouncing around the grid. Positions and sizes are in cells: cell (x, y) covers
## [x, x + 1) × [y, y + 1).

enum Kind { BASIC, SWIFT, BIG, SPLITTER, DRIFTER, SKATER, SHY, CHICK, PAIR, HOPPER, EGG, EMPEROR, SEAL, KRILL, BULL }

const DEFAULT_RADIUS := 0.35
const DEFAULT_SPEED := 10.0  # cells per second
## Each substep moves the ball at most this fraction of its radius, so it can't skip a wall.
const MAX_STEP_OF_RADIUS := 0.5

## Rule names, used by the test hooks and the balance tools. Players see KIND_LABELS.
const KIND_NAMES := ["Basic", "Swift", "Big", "Splitter", "Drifter", "Skater", "Shy", "Chick", "Pair", "Hopper",
	"Egg", "Emperor", "Seal", "Krill", "Bull"]
const KIND_LABELS := ["Penguin", "Puffin", "Walrus", "Snowball", "Tuber", "Speed skater", "Shy penguin",
	"Curious chick", "Mated pair", "Rockhopper", "Egg", "Emperor", "Elephant seal", "Krill swarm", "The Old Bull"]
const KIND_TEXT := [
	"Belly-slides: each bounce slows it, and it picks up speed again down every long run.",
	"Not a penguin, and in a hurry: 1.5× as fast. Every few seconds it crouches and hops, and in the air it clears a growing wall.",
	"Twice the size, and counts as 1.5 penguins toward its huddle's limit. Every few seconds it slumps down for a rest.",
	"Two chicks in a snowball that gathers snow as it rolls. It bursts into two penguins the first time its space drops below half the floe.",
	"Spins in an inner tube, so its path curves. Each bounce spins it the other way, hard, and the spin dies down as it slides.",
	"On skates: every bounce makes it 10% faster, up to 1.4×, and it eases back over 3 s.",
	"Hides its eyes: it turns away from your pointer whenever the pointer is within 6 cells.",
	"Wants to see the digging: it bends toward the nearest crew within 8 cells.",
	"Two penguins on a 6-cell tether. Both must huddle together: a wall stops short of the tether, and if you split them anyway it snaps and costs a mitten.",
	"Jumps over a finished wall one cell thick, every few seconds. It never lands in snow, and a huddled one stays put.",
	"Never moves, and counts as one penguin. A wall that reaches it stops there instead of breaking.",
	"A big penguin the others follow: every penguin within 8 cells drifts toward it.",
	"Asleep until a wall sets within 3 cells of it. Then it charges in a straight line at 1.6× until it bumps into something, and dozes off again. Counts as 1.5.",
	"Eight tiny krill that spread out across the floe. Each counts as a quarter of a penguin.",
	"A huge old walrus who counts as 3 penguins. Penguins can huddle with him, but a huddle with him in it gets 3 penguins' room, however many join him. When he bumps a growing wall he shoves it back a cell instead of breaking it, and he rests twice as long.",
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
## Speed skater: each bounce adds SKATE_STEP to its pace, up to SKATE_MAX; it loses
## (SKATE_MAX - 1) every SKATE_EASE seconds back down to 1.
const SKATE_STEP := 0.1
const SKATE_MAX := 1.4
const SKATE_EASE := 3.0
## Curious chick: its size, as a share of a penguin's.
const CHICK_RADIUS := 0.75
## Rockhopper: seconds between hops over a wall.
const HOP_COOLDOWN := 3.0
## Egg, emperor, elephant seal and krill sizes (× a penguin's radius) and weights.
const EGG_RADIUS := 1.2
const EMPEROR_RADIUS := 1.35
const SEAL_RADIUS := 1.7
const SEAL_WEIGHT := 1.5
## Elephant seal: its pace while it charges.
const SEAL_CHARGE := 1.6
const KRILL_RADIUS := 0.55
const KRILL_WEIGHT := 0.25
## Krill in a swarm.
const KRILL_COUNT := 8
## The Old Bull (stage 4's boss): his size and weight, how far he shoves a growing half back when he
## bumps it, and how long he lies still when he rests (twice a walrus's).
const BULL_RADIUS := 2.4
const BULL_WEIGHT := 3.0
const BULL_PUSH := 1.0
const BULL_REST := REST_TIME * 2.0
## Huddled: once its space locks it waddles this fast (cells per second) to its place in the
## pile (Huddle), and falls asleep there; one that makes no headway for PILE_GIVE_UP seconds
## sleeps where it is.
const WADDLE_SPEED := 1.6
const PILE_GIVE_UP := 0.6
## Kinds that are penguins (an emperor draws these).
const PENGUINS: Array[int] = [Kind.BASIC, Kind.SKATER, Kind.SHY, Kind.CHICK, Kind.PAIR, Kind.HOPPER]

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
## Set by the board each step (Board.interact): how much its speed is cut (Slow Tip, Huddle
## Instinct), 1 for none.
var drag := 1.0
## Drowsy: every kind rests now and then, as a walrus does.
var drowsy := false
## Huddle Instinct: in a space under twice its limit (set by the board with the pens).
var snug := false
## Net (an active): held still until the next wall finishes.
var netted := false
## Mated pair: the id it shares with its partner, -1 for none.
var pair_id := -1
## Elephant seal: charging (else asleep).
var awake := false
## Rockhopper: seconds before it can hop again, hops so far and where the last one started.
var hop_wait := 0.0
var hops := 0
## Huddled: its place in the pile ((-1, -1) for none, set by the board while its space is locked),
## seconds it has made no headway toward it, and whether it's asleep there.
var pile_at := Vector2(-1, -1)
var pile_stuck := 0.0
var settled := false
var hopped_from := Vector2.ZERO


func _init(start: Vector2, start_velocity: Vector2, ball_radius := DEFAULT_RADIUS) -> void:
	position = start
	velocity = start_velocity
	radius = ball_radius
	base_radius = ball_radius


## A ball of the given kind. Speed and radius are the base values before the kind's own changes;
## turn_sign (+1 or -1) is which way a Drifter curves.
static func of_kind(ball_kind: Kind, start: Vector2, direction: Vector2, speed := DEFAULT_SPEED, base_radius := DEFAULT_RADIUS, turn_sign := 1) -> Ball:
	var kind_speed := speed * (SWIFT_SPEED if ball_kind == Kind.SWIFT else 1.0)
	var kind_radius := base_radius * radius_scale(ball_kind)
	var ball := Ball.new(start, direction.normalized() * kind_speed, kind_radius)
	ball.base_radius = kind_radius if ball_kind != Kind.SPLITTER else base_radius
	ball.kind = ball_kind
	match ball_kind:
		Kind.BIG:
			ball.weight = BIG_WEIGHT
		Kind.SEAL:
			ball.weight = SEAL_WEIGHT
			ball.pace = 0.0  # asleep
		Kind.KRILL:
			ball.weight = KRILL_WEIGHT
		Kind.BULL:
			ball.weight = BULL_WEIGHT
		Kind.EGG:
			ball.velocity = Vector2.ZERO
			ball.pace = 0.0
		Kind.DRIFTER:
			ball.turn_rate = DRIFT_RATE * signi(turn_sign)
	# Habit cycles start at a point set by where the ball starts, so a crowd doesn't hop or rest in
	# step, and a seeded run stays the same without drawing more random numbers.
	var cycle := HOP_EVERY if ball_kind == Kind.SWIFT else REST_EVERY
	ball.clock = fposmod(start.x * 0.618 + start.y * 0.382, 1.0) * cycle * 0.8
	return ball


## Each kind's size, as a multiple of the stage's base radius.
static func radius_scale(ball_kind: Kind) -> float:
	match ball_kind:
		Kind.BIG:
			return BIG_RADIUS
		Kind.CHICK:
			return CHICK_RADIUS
		Kind.EGG:
			return EGG_RADIUS
		Kind.EMPEROR:
			return EMPEROR_RADIUS
		Kind.SEAL:
			return SEAL_RADIUS
		Kind.KRILL:
			return KRILL_RADIUS
		Kind.BULL:
			return BULL_RADIUS
	return 1.0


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
	twin.drag = drag
	twin.drowsy = drowsy
	twin.snug = snug
	twin.netted = netted
	twin.pair_id = pair_id
	twin.awake = awake
	twin.hop_wait = hop_wait
	twin.hops = hops
	twin.hopped_from = hopped_from
	twin.pile_at = pile_at
	twin.pile_stuck = pile_stuck
	twin.settled = settled
	return twin


## Whether it can move at all (an egg never does; a netted creature waits).
func is_still() -> bool:
	return kind == Kind.EGG or netted


## Bends its heading toward `direction` (a unit vector) by at most `rate` radians a second.
func bend_toward(direction: Vector2, rate: float, dt: float) -> void:
	if velocity == Vector2.ZERO or direction == Vector2.ZERO:
		return
	var angle := velocity.angle_to(direction)
	var most := rate * dt
	velocity = velocity.rotated(clampf(angle, -most, most))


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
## `still` is how long it lies still (the Old Bull's is longer; his cycle grows by the difference).
static func rest_pace(at: float, still := REST_TIME) -> float:
	var cycle := REST_EVERY + still - REST_TIME
	var t := fposmod(at, cycle)
	var slow_from := cycle - still - 2.0 * REST_EASE
	if t < slow_from:
		return 1.0
	t -= slow_from
	if t < REST_EASE:
		return smoothstep(1.0, 0.0, t / REST_EASE)
	t -= REST_EASE
	if t < still:
		return 0.0
	return smoothstep(0.0, 1.0, (t - still) / REST_EASE)


## Runs the kind's habit for dt seconds: the clock, the walrus's rests, a penguin regaining
## speed, a snowball growing, a tube's spin settling and a skater easing back.
func _habit(grid: Grid, dt: float) -> void:
	clock += dt
	hop_wait = maxf(0.0, hop_wait - dt)
	match kind:
		Kind.BASIC, Kind.PAIR, Kind.SHY, Kind.CHICK, Kind.EMPEROR:
			pace = minf(SLIDE_MAX, pace + SLIDE_GAIN * dt)
		Kind.SKATER:
			pace = maxf(1.0, pace - (SKATE_MAX - 1.0) / SKATE_EASE * dt)
		Kind.BIG:
			pace = rest_pace(clock)
		Kind.BULL:
			pace = rest_pace(clock, BULL_REST)
		Kind.SPLITTER:
			var was := radius
			radius = minf(base_radius * SNOW_MAX, radius + base_radius * SNOW_GROWTH * dt)
			if radius > was and overlaps_filled(grid, position):
				radius = was  # no room to grow here
		Kind.DRIFTER:
			var settled := DRIFT_RATE * signf(turn_rate)
			turn_rate = settled + (turn_rate - settled) * exp(-dt / SPIN_SETTLE)


## What a bounce does to the kind: a penguin loses speed, a tube spins hard the other way, a
## skater speeds up and a charging seal dozes off.
func _bounced() -> void:
	match kind:
		Kind.BASIC, Kind.PAIR, Kind.SHY, Kind.CHICK, Kind.EMPEROR:
			pace = SLIDE_MIN
		Kind.SKATER:
			pace = minf(SKATE_MAX, pace + SKATE_STEP)
		Kind.SEAL:
			if awake:
				awake = false
				pace = 0.0
		Kind.DRIFTER:
			turn_rate = -signf(turn_rate) * DRIFT_RATE * SPIN_KICK


## An elephant seal wakes and charges.
func wake() -> void:
	if kind == Kind.SEAL and not awake:
		awake = true
		pace = SEAL_CHARGE


## Its pace with a drowsy rest cycle on top (Drowsy), for kinds that don't rest already.
func _drowsy_pace() -> float:
	if not drowsy or kind == Kind.BIG or kind == Kind.BULL:
		return 1.0
	return rest_pace(clock)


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
	return grid.circle_hits_filled(at, radius)


## Moves the ball for dt seconds, bouncing off filled cells one axis at a time.
func step(grid: Grid, dt: float) -> void:
	if is_still():
		# An egg (or a netted creature) keeps its place in a pile, so it's asleep there at once.
		if locked and pile_at.x >= 0.0 and position.is_equal_approx(pile_at):
			settled = true
		return
	if locked and pile_at.x >= 0.0:
		_waddle(grid, dt)
		return
	_habit(grid, dt)
	var at := cell()
	var ground := grid.slide_factor(grid.index_of(at)) if grid.in_bounds(at) else 1.0
	var speed := pace * ground * drag * _drowsy_pace()
	var distance := velocity.length() * speed * dt
	var substeps := maxi(1, ceili(distance / (radius * MAX_STEP_OF_RADIUS)))
	var sub_dt := dt / substeps
	var move_dt := sub_dt * speed
	for i in substeps:
		if turn_rate != 0.0:
			velocity = velocity.rotated(turn_rate * sub_dt * pace)
		var bounced := false
		var moved_x := position + Vector2(velocity.x * move_dt, 0.0)
		if overlaps_filled(grid, moved_x):
			if not _try_hop(grid, Vector2i(signi(int(signf(velocity.x))), 0)):
				velocity.x = -velocity.x
				bounced = true
		else:
			position = moved_x
		var moved_y := position + Vector2(0.0, velocity.y * move_dt)
		if overlaps_filled(grid, moved_y):
			if not _try_hop(grid, Vector2i(0, int(signf(velocity.y)))):
				velocity.y = -velocity.y
				bounced = true
		else:
			position = moved_y
		if bounced:
			_bounced()
			if kind == Kind.SEAL and pace == 0.0:
				return  # dozed off against what it hit
		if grid.has_holes():
			_use_holes(grid)


## Huddled: a step toward its place in the pile, never into snow (so never out of its space),
## and asleep once there or once it stops getting closer.
func _waddle(grid: Grid, dt: float) -> void:
	if settled:
		return
	var before := position.distance_to(pile_at)
	var stride := WADDLE_SPEED * dt
	if before <= stride:
		if not overlaps_filled(grid, pile_at):
			position = pile_at
		settled = true
		return
	var way := (pile_at - position) / before * stride
	var moved_x := position + Vector2(way.x, 0.0)
	if not overlaps_filled(grid, moved_x):
		position = moved_x
	var moved_y := position + Vector2(0.0, way.y)
	if not overlaps_filled(grid, moved_y):
		position = moved_y
	if position.distance_to(pile_at) > before - stride * 0.25:
		pile_stuck += dt
		if pile_stuck >= PILE_GIVE_UP:
			settled = true
	else:
		pile_stuck = 0.0


## Leaves the pile: its space is no longer locked, so it slides on as it was.
func wake_from_pile() -> void:
	pile_at = Vector2(-1, -1)
	pile_stuck = 0.0
	settled = false


## Whether it's on its way to the pile or asleep in it.
func in_pile() -> bool:
	return locked and pile_at.x >= 0.0


## A rockhopper meeting a finished wall one cell thick hops over it, if it can land on open ice
## on the far side; else it bounces. Never over the rim, a ridge, an igloo or a berg, and never
## while huddled.
func _try_hop(grid: Grid, way: Vector2i) -> bool:
	if kind != Kind.HOPPER or hop_wait > 0.0 or locked or way == Vector2i.ZERO:
		return false
	var probe := position + Vector2(way) * (radius + 0.5)  # the cell its edge is about to enter
	var wall := Vector2i(floori(probe.x), floori(probe.y))
	if not grid.is_filled(wall) or grid.is_fixed(wall) or grid.is_berg(wall):
		return false
	var beyond := wall + way
	if grid.is_filled(beyond):
		return false
	var landing := position
	if way.x != 0:
		landing.x = (beyond.x + radius + 0.02) if way.x > 0 else (beyond.x + 1.0 - radius - 0.02)
	else:
		landing.y = (beyond.y + radius + 0.02) if way.y > 0 else (beyond.y + 1.0 - radius - 0.02)
	if overlaps_filled(grid, landing):
		return false
	hopped_from = position
	position = landing
	hop_wait = HOP_COOLDOWN
	hops += 1
	return true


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
