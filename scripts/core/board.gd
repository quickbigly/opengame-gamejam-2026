class_name Board
extends RefCounted
## One stage in play: the grid, balls, walls, lives and pens. Pure logic, stepped at a fixed
## rate by whoever owns it. Things that happen are queued as events; drain them with
## take_events() to drive sound, effects and score.
##
## Events are dictionaries with a "type" key:
##   wall_started   {wall_id, cell, vertical, cross, diagonal, crew}
##   half_broken    {wall_id, rect, spared, costs_life, kind, at}  a ball (or the leopard seal) hit
##                  a growing half. It costs a life unless spared (Close Call) or the same ball just
##                  broke another half of it. kind is the ball's (-1 for the seal), at where it hit
##   half_shielded  {wall_id, rect, igloo}   a ball hit a growing half, which a shield (or Igloo,
##                  for the stage's first wall) saved
##   half_completed {wall_id, cells}         a half turned solid
##   half_stopped   {wall_id, cell, by}      a half stopped short: by "egg" or "tether"
##   captured       {wall_id, cells, regions}  empty regions were filled
##   wall_finished  {wall_id, cells, regions, solid, length, cross, block}  no half of the wall is
##                  still growing; totals for it (solid: halves that set, 0 if every half broke;
##                  length: cells the wall itself filled; block: an Ice Block, not a wall)
##   near_miss      {wall_id, at}           a free ball came within NEAR_MISS of a growing half and
##                  got away without touching it (once per ball per wall)
##   pen_locked     {region, area, limit, cell, wall_id, domino}  cell: one cell inside the pen
##   ball_split     {position}              a Splitter became two balls
##   active_used    {id, at, slot}          an active ability fired (at: cell position)
##   dove           {from, to}              a ball went down a breathing hole and came up another
##   rock_hop       {from, to}              a rockhopper jumped a wall
##   seal_woke      {position}              an elephant seal woke and charges
##   tether_snapped {position, costs_life}  a mated pair was split; the tether snapped
##   fish_caught    {piles, at}             a capture took fish piles (an active charge each)
##   wall_cracking  {wall_id, cells, at}    a wall on thin ice will crumble at board time `at`
##   wall_crumbled  {wall_id, cells}        ...and has: its cells are open ice again
##   fault_grew     {cells}                 the fault line cracked further (cells: all cracked)
##   floe_sank      {cells}                 the fault reached the far rim; a side sank
##   wind_changed   {direction}             the wind turned (a unit vector)
##   leopard_warning {cell}                 bubbles at a breathing hole: the leopard seal is coming
##   leopard_surfaced {cell, bitten}        it came up, breaking `bitten` growing halves near the hole
##   berg_frozen    {rect}                  a drifting berg got stuck and became snow
##   netted         {position}              Net caught a creature
##   ice_block      {wall_id, cells}        Ice Block set a straight segment of snow
##   swap_armed     {a, b}                  Swap picked two creatures; press again to swap
##   swapped        {a, b}                  ...and they traded places
##   rewound        {}                      Rewind put the board back about 3 s
##   pools_thawed   {cells}                 Thaw: the meltwater spread a cell (the new pool cells)
##   bull_pushed    {wall_id, rect, at}     the Old Bull shoved a growing half back (no mitten lost)
##   leopard_left   {}                      every breathing hole is sealed: the leopard seal leaves
##   storm_warning  {cells, at}             the Storm will sink the floe's outer ring at board time `at`
##   storm_sank     {cells}                 ...and has (cells under a creature stay)
##   (Zen: infinite_lives) a hit still reports half_broken with costs_life, but no life goes
##   cleared        {}                       every ball is in a locked pen
##   game_over      {}

enum State { PLAYING, CLEARED, GAME_OVER }

const STEP := 1.0 / 120.0
const WALL_SPEED := 14.0  # cells per second, per half
const START_LIVES := 3
## Balls spawn at least this far apart, in cells, when there's room.
const SPAWN_SPACING := 6.0
## A Splitter splits once its region is smaller than this fraction of the playable area.
const SPLIT_FRACTION := 0.5
## After a shield saves a half, the half ignores balls this long so the ball can get clear.
const SHIELD_GRACE := 0.3
const FREEZE_TIME := 3.0
## A + wall's halves (Crossbeam) grow this much faster than a plain wall's.
const CROSS_SPEED := 1.3
## For this long after a ball breaks or is shielded by a half, its touching the same wall's other
## halves costs nothing more (a ball passing through the origin touches every half).
const REPEAT_HIT_TIME := 0.5
## A ball whose edge passes within this many cells of a growing half, and gets away, is a near miss.
const NEAR_MISS := 0.5
## Blizzard (an active): every crew digs this much faster for this long.
const BLIZZARD_SPEED := 3.0
const BLIZZARD_TIME := 3.0
## Whistle (an active): every penguin stops this long to listen, then heads for the pointer.
const WHISTLE_LISTEN := 1.5

## Creatures that steer (Board.interact): range in cells and turn rate in radians a second.
const SHY_RANGE := 6.0
const SHY_RATE := 2.2
const CHICK_RANGE := 8.0
const CHICK_RATE := 1.2
const EMPEROR_RANGE := 8.0
const EMPEROR_RATE := 0.3
## A mated pair's tether, in cells between their centres.
const TETHER := 6.0
## An elephant seal wakes when a wall sets this close (cells from its edge).
const SEAL_WAKE := 3.0
## Wind: how hard it turns every creature's heading, and walls between changes of direction.
const WIND_RATE := 0.15
const WIND_WALLS := 4
## Snowdrifts: a crew digs this much faster through one.
const DRIFT_DIG := 1.5
## Thin ice: an unanchored wall across it crumbles this long after it finishes.
const CRUMBLE_TIME := 3.0
## Cracks: each finished wall extends the fault line by this many cells.
const FAULT_STEP := 3
## Drifting bergs move a cell (each way) this often, in seconds.
const BERG_STEP_TIME := 1.0
## The leopard seal: seconds between surfacings, the warning before one, and its reach in cells.
const LEOPARD_EVERY := 6.0
const LEOPARD_WARN := 1.5
const LEOPARD_REACH := 2.0
const LEOPARD_FIRST := 8.0
## Phase 3. Thaw (a mutator): finished walls between the pools spreading a cell. The Storm (stage
## 12's boss): finished walls between sinkings of the outer ring, and the warning before each.
## The Leopard Seal (stage 8's boss) surfaces this often, and reaches this far.
const THAW_WALLS := 5
const STORM_WALLS := 3
const STORM_WARN := 1.0
## The Storm sinks this many rings at most, then blows over (so the room can't shrink forever).
const STORM_RINGS := 3
const BOSS_LEOPARD_EVERY := 3.0
const BOSS_LEOPARD_REACH := 4.0

## Upgrades (set by Run): Slow Tip's reach and slowdown; Huddle Instinct's slowdown; Fish Scent's
## pull; Domino's reach over the limit; Crowd Warmth's room per extra creature.
const SLOW_TIP_RANGE := 3.0
const SLOW_TIP := 0.35
const INSTINCT_SLOW := 0.7
const SCENT_TIME := 2.0
const SCENT_RATE := 0.9
const SCENT_RANGE := 14.0
## ...and they slow to this while they sniff (the pull alone measured -0.4 stages).
const SCENT_SLOW := 0.6
const DOMINO_OVER := 0.75
## A run's most_huddle: a generous limit stacked with perks once made the open floe count as a
## huddle, so the stage cleared before it was played.
const MOST_HUDDLE := 0.5
const CROWD_WARMTH := 0.15
## Crowd Warmth counts this many creatures after the first at most (past it, a krill swarm's whole
## floe was room enough to clear stage 11 before a wall was dug).
const CROWD_WARMTH_MAX := 4
## Actives: Ice Block's length; Swap's window to confirm; Rewind's reach and snapshot spacing.
const ICE_BLOCK_LENGTH := 8
const SWAP_WINDOW := 3.0
const REWIND_BACK := 3.0
const SNAPSHOT_EVERY := 0.5


## A region with balls in it, measured against its limit.
class Pen extends RefCounted:
	var region: int
	var area: int
	## The weight of its heaviest ball: a shared huddle gets no more room than its biggest
	## creature would alone.
	var weight := 0.0
	var limit := 0.0
	var locked := false
	var balls: Array[Ball] = []
	## The middle of its cells, in cell units.
	var centroid := Vector2.ZERO


var grid: Grid
var balls: Array[Ball] = []
## Halves that are still growing. Solid halves live on as filled cells; broken ones are gone.
var halves: Array[WallHalf] = []
var lives: int
## Each pen may hold up to this fraction of the playable area per ball.
var pen_limit: float
## The most of the floe one space holding every creature may have room for (0: no cap), so a
## generous limit never lets the open floe count as a huddle.
var room_cap := 0.0
## Whether the stage may never start won (a run's stage, not a showcase or a test board): until the
## first wall is started, if every creature's space would huddle, none does.
var never_starts_won := false
## The most of the floe any one space may huddle at, after every bonus (difficulty, Roomy Huddles,
## Crowd Warmth, Close Enough, Domino); 0 for no cap (a showcase's colony huddles the whole isle).
var most_huddle := 0.0
var state := State.PLAYING
var regions: Grid.Regions
var pens: Array[Pen] = []
var captured_cells := 0

# Modifiers, set by upgrades before play starts.
var max_walls := 1
var wall_speed := WALL_SPEED
## A half this many cells or fewer from finishing completes at once.
var last_stretch := 0.0
## Balls freeze this long whenever a wall finishes with no other wall still building, so a
## frozen ball can never sit in a growing half's path.
var stun_time := 0.0
## Ball hits on growing halves that don't cost a life.
var close_calls := 0
## A pen locks when its area is within this fraction over its limit.
var auto_lock := 0.0
## Ball hits on growing halves left to shrug off this stage (Hardened Tip): the ball bounces off
## and the half keeps growing.
var shield_hits := 0
## Walls can be built as a + (four halves).
var crossbeam := false
## Walls can be built on the diagonals (Diagonal Walls).
var diagonal_walls := false
## Crews digging (Local co-op: 2). Each crew may have max_walls walls building at once; with one
## crew, max_walls is the whole board's. Every wall remembers the crew that started it (wall_crew):
## co-op colours walls by it, and hot-seat versus scores each player's walls.
var crews := 1
## Each half starts this many cells grown (Long Handles), as far as no ball is in the way.
var head_start := 0.0
## Zen: hits break walls but never take a life.
var infinite_lives := false
## Slow Tip, Reinforced, Huddle Instinct, Fish Scent, Domino and Crowd Warmth.
var slow_tip := false
var reinforced := false
var huddle_instinct := false
var fish_scent := false
var domino := false
var crowd_warmth := false
## Igloo: walls left this stage that nothing can break (the stage's first).
var unbreakable_walls := 0
## The active abilities ("freeze", "repel", "whistle", "blizzard", "net", "ice_block", "swap",
## "rewind" or ""), each with how many walls it takes to recharge and its charge (walls completed
## since it was last used; ready at its cost). The second slot is Two Active Slots' E key.
var active := ""
var active_cost := 0
var active_charge := 0
var second_active := ""
var second_cost := 0
var second_charge := 0

# Hazards, set by Run from the stage.
## Seed for the stage's hazards (wind, the leopard seal, spawn extras): from the run seed and stage.
var hazard_seed := 0
## Wind blows (it changes direction every WIND_WALLS walls); its direction, a unit vector.
var wind_on := false
var wind := Vector2.ZERO
## The leopard seal circles under the floe and surfaces at breathing holes.
var leopard := false
## "under" (circling) or "warning" (bubbles at leopard_cell), and seconds to its next surfacing.
var leopard_phase := "under"
var leopard_timer := LEOPARD_FIRST
var leopard_cell := Vector2i(-1, -1)
## The hole it last came up at, in cells (where it circles from).
var leopard_from := Vector2(-1, -1)
## Fog: only the lantern around the pointer is lit (drawn by the field; rules unchanged).
var fog := false
## Seconds between the leopard seal's surfacings (shorter for the Leopard Seal boss).
var leopard_every := LEOPARD_EVERY
## How near its hole (cells) a surfacing leopard seal breaks growing halves (further for the boss).
var leopard_reach := LEOPARD_REACH
## Thaw: the meltwater pools spread a cell every THAW_WALLS walls.
var thaw := false
## The stage's boss ("", "bull", "leopard" or "storm"; StageTable.BOSSES). The Old Bull is a
## creature (Ball.Kind.BULL); the leopard boss also clears the stage when its last hole is sealed;
## the Storm sinks the outer ring every STORM_WALLS walls.
var boss := ""
## The Storm: the ring it will sink (shown while it warns) and when, or -1 when none is coming.
var storm_cells := PackedVector2Array()
var storm_at := -1.0
## Floe cells the Storm has sunk: the room per penguin is a share of the floe that's left.
var storm_sunk := 0
## Rings the Storm has sunk so far (up to STORM_RINGS).
var storm_rings := 0
## Where the pointer is, in cells ((-1, -1) when unknown): a shy penguin turns away from it.
var cursor := Vector2(-1, -1)

## Seconds of play so far, and walls started (for run stats and the balance bot).
var time := 0.0
## Calls to step() so far, never put back by Rewind: what a replay keys its inputs to.
var steps := 0
## Replays (Replay): while recording, every input that changed the stage is logged with the step it
## came before: ["wall", step, x, y, vertical, cross, diagonal, crew] for a wall started,
## ["active", step, at.x, at.y, slot, vertical] for an active fired, and ["cursor", step, x, y] when
## the pointer moved while a shy penguin (the only creature that heeds it) is free on the floe.
## Feeding the same inputs to the same stage at the same steps plays it again exactly.
var recording := false
var inputs: Array = []
var _logged_cursor := Vector2(-1, -1)
var walls_started := 0

var _next_wall_id := 0
var _events: Array[Dictionary] = []
var _freeze := 0.0
var _blizzard := 0.0
## Ball and wall pairs now within NEAR_MISS of each other: "wall_id:ball id" -> true; and the
## pairs already reported or broken, so each pair counts once.
var _near := {}
var _near_done := {}
## Per wall still in progress: {cells, regions, solid, halves, length, wall_cells, ends, cross,
## block} so far.
var _wall_stats := {}
## Per wall: the last ball that hit it, until when that counts as the same hit, and what it did.
var _wall_hits := {}
## Igloo's unbreakable walls: wall id -> true.
var _unbreakable := {}
## Walls on thin ice waiting to crumble: {wall_id, cells, at}.
var _crumbling: Array[Dictionary] = []
## Per drifting berg (grid.bergs, same order): {dir, timer, from (Rect2i), moved_at}.
var berg_state: Array[Dictionary] = []
var _walls_for_wind := 0
var _walls_for_thaw := 0
var _walls_for_storm := 0
## Fish Scent: {at, until} while a fresh capture pulls creatures toward it.
var _scent := {}
## Swap: the two creatures picked by the first press, and until when the second press swaps them.
var _swap_pair: Array[Ball] = []
var _swap_until := 0.0
## Rewind: snapshots every SNAPSHOT_EVERY seconds, oldest first, and time to the next.
var _snapshots: Array[Dictionary] = []
var _snapshot_timer := 0.0
var _hazard_rng: RandomNumberGenerator
## Whether any egg or mated pair is on the board (halves then check for stopping short).
var _stoppers := false
## The crew that started each wall still known: wall id -> crew.
var _wall_crew := {}


func _init(limit_fraction: float, start_lives := START_LIVES, board_grid: Grid = null) -> void:
	pen_limit = limit_fraction
	lives = start_lives
	grid = board_grid if board_grid else Grid.new()
	_update_pens()


func _rng() -> RandomNumberGenerator:
	if _hazard_rng == null:
		_hazard_rng = RandomNumberGenerator.new()
		_hazard_rng.seed = hash([hazard_seed, "hazards"])
	return _hazard_rng


## Places balls at random open cell centres, moving diagonally in random directions. The first
## balls take their kinds from `kinds` (Ball.Kind values); the rest are Basic. A krill entry
## spawns a whole swarm there, and two mated-pair entries a pair, the second beside the first
## (from the stage's own seed, not `rng`).
func spawn_balls(count: int, rng: RandomNumberGenerator, speed := Ball.DEFAULT_SPEED, radius := Ball.DEFAULT_RADIUS, kinds: Array = []) -> void:
	var extra := RandomNumberGenerator.new()
	extra.seed = hash([hazard_seed, "spawn"])
	var waiting: Ball = null
	for i in count:
		var kind: Ball.Kind = kinds[i] if i < kinds.size() else Ball.Kind.BASIC
		var kind_radius := radius * Ball.radius_scale(kind)
		var best := Vector2.ZERO
		var best_gap := -1.0
		for attempt in 40:
			var cell := Vector2i(rng.randi_range(1, grid.width - 2), rng.randi_range(1, grid.height - 2))
			var at := Vector2(cell) + Vector2(0.5, 0.5)
			if grid.is_filled(cell) or grid.is_hole(cell) or Ball.new(at, Vector2.ZERO, kind_radius).overlaps_filled(grid, at):
				continue
			var gap := INF
			for other in balls:
				gap = minf(gap, at.distance_to(other.position))
			if gap > best_gap:
				best = at
				best_gap = gap
			if gap >= SPAWN_SPACING:
				break
		if best_gap < 0.0:
			best = _any_spawn_spot(rng, kind_radius)  # a shaped floe can miss 40 times running
		var x_sign := 1 if rng.randi() % 2 == 0 else -1
		var y_sign := 1 if rng.randi() % 2 == 0 else -1
		var turn_sign := 1 if rng.randi() % 2 == 0 else -1
		match kind:
			Ball.Kind.KRILL:
				for k in Ball.KRILL_COUNT:
					var heading := Vector2.from_angle(PI / 8.0 + k * TAU / Ball.KRILL_COUNT)
					balls.append(Ball.of_kind(kind, best, heading, speed, radius))
			Ball.Kind.PAIR:
				if waiting == null:
					waiting = Ball.of_kind(kind, best, Vector2(x_sign, y_sign), speed, radius)
					waiting.pair_id = i
					balls.append(waiting)
				else:
					var mate := Ball.of_kind(kind, _beside(waiting.position, kind_radius, extra), Vector2(-x_sign, y_sign), speed, radius)
					mate.pair_id = waiting.pair_id
					balls.append(mate)
					waiting = null
			_:
				balls.append(Ball.of_kind(kind, best, Vector2(x_sign, y_sign), speed, radius, turn_sign))
	_stoppers = false
	for ball in balls:
		if ball.kind in [Ball.Kind.EGG, Ball.Kind.PAIR]:
			_stoppers = true
	_update_pens()


## An open spot 2 to 4 cells from `at` where a ball of this radius fits (a mate's place).
func _beside(at: Vector2, radius: float, rng: RandomNumberGenerator) -> Vector2:
	for attempt in 40:
		var spot := (at + Vector2.from_angle(rng.randf() * TAU) * rng.randf_range(2.0, 4.0)).floor() + Vector2(0.5, 0.5)
		if grid.is_open(Vector2i(spot)) and not grid.is_hole(Vector2i(spot)) and not Ball.new(spot, Vector2.ZERO, radius).overlaps_filled(grid, spot):
			return spot
	return at


## A random open cell centre where a ball of this radius fits, for when random probes keep
## landing on ridges. Falls back to any open cell.
func _any_spawn_spot(rng: RandomNumberGenerator, radius: float) -> Vector2:
	var fits := PackedVector2Array()
	var open := PackedVector2Array()
	for y in grid.height:
		for x in grid.width:
			var cell := Vector2i(x, y)
			if grid.is_filled(cell):
				continue
			var at := Vector2(cell) + Vector2(0.5, 0.5)
			open.append(at)
			if not Ball.new(at, Vector2.ZERO, radius).overlaps_filled(grid, at):
				fits.append(at)
	var spots := fits if not fits.is_empty() else open
	return spots[rng.randi_range(0, spots.size() - 1)]


func add_ball(ball: Ball) -> void:
	place_balls([ball])


## Puts creatures on the board where they are (a hand-made floe's starts), then measures the pens
## once: added one by one, the first alone in a small space would clear the stage at once.
func place_balls(new_balls: Array[Ball]) -> void:
	for ball in new_balls:
		balls.append(ball)
		if ball.kind in [Ball.Kind.EGG, Ball.Kind.PAIR]:
			_stoppers = true
	_update_pens()


func take_events() -> Array[Dictionary]:
	var events := _events
	_events = []
	return events


## The most cells any one space may huddle at (most_huddle of what the Storm has left of the
## floe), or INF with no cap.
func most_huddle_cells() -> float:
	return most_huddle * (grid.playable_area - storm_sunk) if most_huddle > 0.0 else INF


## The area at which a space with this limit locks: over it by Close Enough's share, never past
## most_huddle_cells().
func lock_area(limit: float) -> float:
	return minf(limit * (1.0 + auto_lock), most_huddle_cells())


## The pen limit for one ball, in cells: a share of the floe (what the Storm has left of it; a
## fault line's sinking doesn't count).
func pen_limit_cells() -> float:
	var limit := pen_limit
	if room_cap > 0.0:
		var weight := 0.0
		for ball in balls:
			weight = maxf(weight, ball.weight)
		limit = minf(limit, room_cap / room_for(weight, has_bull(balls)))
	return limit * (grid.playable_area - storm_sunk)


func walls_building() -> int:
	var ids := {}
	for half in halves:
		ids[half.wall_id] = true
	return ids.size()


## Walls one crew has building.
func crew_walls_building(crew: int) -> int:
	var ids := {}
	for half in halves:
		if _wall_crew.get(half.wall_id, 0) == crew:
			ids[half.wall_id] = true
	return ids.size()


## The crew that started a wall (0 if not known).
func wall_crew(wall_id: int) -> int:
	return _wall_crew.get(wall_id, 0)


## Whether a crew can start no more walls now: with one crew, the board's max_walls; with more,
## each crew's own.
func crew_busy(crew := 0) -> bool:
	if crews > 1:
		return crew_walls_building(clampi(crew, 0, crews - 1)) >= max_walls
	return walls_building() >= max_walls


func locked_count() -> int:
	var count := 0
	for ball in balls:
		if ball.locked:
			count += 1
	return count


func is_frozen() -> bool:
	return _freeze > 0.0


func freeze_left() -> float:
	return _freeze


func blizzard_left() -> float:
	return _blizzard


## How fast a half grows now, in cells a second, before its own speed (a + wall's halves).
func current_wall_speed() -> float:
	return wall_speed * (BLIZZARD_SPEED if _blizzard > 0.0 else 1.0)


# --- Actives ------------------------------------------------------------------------------------

func slot_id(slot := 0) -> String:
	return active if slot == 0 else second_active


func slot_cost(slot := 0) -> int:
	return active_cost if slot == 0 else second_cost


func slot_charge(slot := 0) -> int:
	return active_charge if slot == 0 else second_charge


func _set_charge(slot: int, charge: int) -> void:
	if slot == 0:
		active_charge = clampi(charge, 0, active_cost)
	else:
		second_charge = clampi(charge, 0, second_cost)


## Adds a charge to every held active (a wall finished, a fish pile caught).
func _charge_actives(amount: int) -> void:
	for slot in 2:
		if slot_id(slot) != "":
			_set_charge(slot, slot_charge(slot) + amount)


func active_ready(slot := 0) -> bool:
	return slot_id(slot) != "" and state == State.PLAYING and slot_charge(slot) >= slot_cost(slot)


## Whether Swap has picked its two creatures and waits for the second press.
func swap_armed() -> bool:
	return not _swap_pair.is_empty() and time < _swap_until


func swap_pair() -> Array[Ball]:
	var none: Array[Ball] = []
	return _swap_pair if swap_armed() else none


## Fires an active ability. `at` is the cursor, in cells; `vertical` the way an Ice Block lies.
## Returns false if it isn't ready or can't fire there. Swap's first press picks its pair and
## returns true without spending the charge.
func use_active(at: Vector2, slot := 0, vertical := false) -> bool:
	if not active_ready(slot):
		return false
	var id := slot_id(slot)
	match id:
		"freeze":
			_freeze = maxf(_freeze, FREEZE_TIME)
		"repel", "whistle":
			var sign := 1.0 if id == "repel" else -1.0  # the whistle calls them in
			for ball in balls:
				var away := (ball.position - at) * sign
				if absf(away.x) > 0.01:
					ball.velocity.x = absf(ball.velocity.x) * signf(away.x)
				if absf(away.y) > 0.01:
					ball.velocity.y = absf(ball.velocity.y) * signf(away.y)
			if id == "whistle":
				_freeze = maxf(_freeze, WHISTLE_LISTEN)  # they stop to listen first
		"blizzard":
			_blizzard = BLIZZARD_TIME
		"net":
			var caught := _nearest_free(at, 1)
			if caught.is_empty():
				return false
			caught[0].netted = true
			_events.append({"type": "netted", "position": caught[0].position})
		"ice_block":
			if not _place_ice_block(Vector2i(at.floor()), vertical):
				return false
		"swap":
			if not swap_armed():
				var pair := _nearest_free(at, 2)
				if pair.size() < 2:
					return false
				_swap_pair = pair
				_swap_until = time + SWAP_WINDOW
				_events.append({"type": "swap_armed", "a": pair[0].position, "b": pair[1].position})
				_log_active(at, slot, vertical)
				return true
			if not _do_swap():
				return false
		"rewind":
			if _snapshots.is_empty():
				return false
			_rewind(slot)
	_set_charge(slot, 0)
	_events.append({"type": "active_used", "id": id, "at": at, "slot": slot})
	_log_active(at, slot, vertical)
	return true


func _log_active(at: Vector2, slot: int, vertical: bool) -> void:
	if recording:
		inputs.append(["active", steps, at.x, at.y, slot, vertical])


## The `count` free creatures nearest `at` (not huddled, not eggs, not already netted).
func _nearest_free(at: Vector2, count: int) -> Array[Ball]:
	var free: Array[Ball] = []
	for ball in balls:
		if not ball.locked and ball.kind != Ball.Kind.EGG and not ball.netted:
			free.append(ball)
	free.sort_custom(func(a: Ball, b: Ball) -> bool: return a.position.distance_squared_to(at) < b.position.distance_squared_to(at))
	return free.slice(0, count)


## Swap's second press: the pair trade places, if each fits where the other is.
func _do_swap() -> bool:
	var a := _swap_pair[0]
	var b := _swap_pair[1]
	_swap_pair = []
	if a.locked or b.locked or not balls.has(a) or not balls.has(b):
		return false
	var a_at := a.position
	var b_at := b.position
	if a.overlaps_filled(grid, b_at) or b.overlaps_filled(grid, a_at):
		return false
	a.position = b_at
	b.position = a_at
	_events.append({"type": "swapped", "a": a_at, "b": b_at})
	_update_pens()
	return true


## The cells an Ice Block at `cell` would fill: up to ICE_BLOCK_LENGTH in a line through it, short
## of filled cells. Empty if it can't go there (filled, a creature or a growing wall in the way).
func ice_block_cells(cell: Vector2i, vertical: bool) -> PackedVector2Array:
	var result := PackedVector2Array()
	if grid.is_filled(cell):
		return result
	var axis := Vector2i.DOWN if vertical else Vector2i.RIGHT
	result.append(Vector2(cell))
	var forward := 1
	var back := 1
	while result.size() < ICE_BLOCK_LENGTH:
		var grew := false
		if grid.is_open(cell + axis * forward):
			result.append(Vector2(cell + axis * forward))
			forward += 1
			grew = true
		if result.size() < ICE_BLOCK_LENGTH and grid.is_open(cell - axis * back):
			result.append(Vector2(cell - axis * back))
			back += 1
			grew = true
		if not grew:
			break
	for c in result:
		var box := Rect2(c, Vector2.ONE)
		for ball in balls:
			if ball.overlaps_rect(box):
				return PackedVector2Array()
		for half in halves:
			for b in half.boxes():
				if b.intersects(box):
					return PackedVector2Array()
	return result


func _place_ice_block(cell: Vector2i, vertical: bool) -> bool:
	var cells := ice_block_cells(cell, vertical)
	if cells.is_empty():
		return false
	var id := _next_wall_id
	_next_wall_id += 1
	_wall_stats[id] = _new_stats(1, false)
	_wall_stats[id]["solid"] = 1
	_wall_stats[id]["block"] = true
	_wall_stats[id]["length"] = cells.size()
	grid.fill_cells(cells)
	_events.append({"type": "ice_block", "wall_id": id, "cells": cells})
	_capture(id)
	_finish_walls()
	return true


func _rewind(slot: int) -> void:
	var snap: Dictionary = _snapshots[0]
	var charges := [active_charge, second_charge]
	var lives_now := lives
	restore(snap)
	lives = maxi(lives, lives_now)
	active_charge = charges[0]
	second_charge = charges[1]
	_snapshots.clear()
	_snapshot_timer = SNAPSHOT_EVERY
	_events.append({"type": "rewound"})


# --- Snapshots ------------------------------------------------------------------------------------

## Everything the stage's play depends on, copied: restore() puts it back. Upgrade settings and
## held actives aren't in it (they don't change in a stage), nor the charges.
func snapshot() -> Dictionary:
	var ball_copies: Array[Ball] = []
	for ball in balls:
		ball_copies.append(ball.copy())
	var half_copies: Array[WallHalf] = []
	for half in halves:
		half_copies.append(half.copy())
	return {
		"grid": grid.copy(), "balls": ball_copies, "halves": half_copies, "lives": lives,
		"state": state, "time": time, "freeze": _freeze, "blizzard": _blizzard,
		"walls_started": walls_started, "next_wall_id": _next_wall_id, "captured_cells": captured_cells,
		"shield_hits": shield_hits, "close_calls": close_calls, "unbreakable_walls": unbreakable_walls,
		"unbreakable": _unbreakable.duplicate(), "wall_stats": _wall_stats.duplicate(true),
		"crumbling": _crumbling.duplicate(true), "berg_state": berg_state.duplicate(true),
		"wind": wind, "walls_for_wind": _walls_for_wind, "scent": _scent.duplicate(),
		"leopard": [leopard_phase, leopard_timer, leopard_cell, leopard_from, leopard], "wall_crew": _wall_crew.duplicate(),
		"thaw": _walls_for_thaw, "storm": [_walls_for_storm, storm_cells, storm_at, storm_sunk, storm_rings],
	}


## Puts the board back as a snapshot had it. The grid is a fresh copy whose version moves on, so
## anything caching the old one sees the change.
func restore(snap: Dictionary) -> void:
	var old_version := grid.version
	var old_water := grid.water_version
	grid = (snap["grid"] as Grid).copy()
	grid.version = old_version + 1
	grid.water_version = maxi(old_water, grid.water_version) + 1
	balls.clear()
	for ball: Ball in snap["balls"]:
		balls.append(ball.copy())
	halves.clear()
	for half: WallHalf in snap["halves"]:
		halves.append(half.copy())
	lives = snap["lives"]
	state = snap["state"]
	time = snap["time"]
	_freeze = snap["freeze"]
	_blizzard = snap["blizzard"]
	walls_started = snap["walls_started"]
	_next_wall_id = snap["next_wall_id"]
	captured_cells = snap["captured_cells"]
	shield_hits = snap["shield_hits"]
	close_calls = snap["close_calls"]
	unbreakable_walls = snap["unbreakable_walls"]
	_unbreakable = snap["unbreakable"].duplicate()
	_wall_stats = snap["wall_stats"].duplicate(true)
	_crumbling.assign(snap["crumbling"].duplicate(true))
	berg_state.assign(snap["berg_state"].duplicate(true))
	wind = snap["wind"]
	_walls_for_wind = snap["walls_for_wind"]
	_scent = snap["scent"].duplicate()
	leopard_phase = snap["leopard"][0]
	leopard_timer = snap["leopard"][1]
	leopard_cell = snap["leopard"][2]
	leopard_from = snap["leopard"][3]
	leopard = snap["leopard"][4]
	_walls_for_thaw = snap["thaw"]
	_walls_for_storm = snap["storm"][0]
	storm_cells = snap["storm"][1]
	storm_at = snap["storm"][2]
	storm_sunk = snap["storm"][3]
	storm_rings = snap["storm"][4]
	_wall_crew = snap.get("wall_crew", {}).duplicate()
	_near.clear()
	_near_done.clear()
	_wall_hits.clear()
	_swap_pair = []
	_update_pens()


# --- Walls --------------------------------------------------------------------------------------

func pen_for_region(region: int) -> Pen:
	for pen in pens:
		if pen.region == region:
			return pen
	return null


func can_start_wall(cell: Vector2i, crew := 0) -> bool:
	return start_blocker(cell, crew) == ""


## Why a wall can't start at a cell: "" if it can; "over" (the stage has ended), "filled",
## "pool" (meltwater: walls cross it but never start on it), "busy" (as many walls building as
## the crew may have), "wall" (a growing half is there), "ball" or "tether" (a mated pair's tether
## crosses it).
func start_blocker(cell: Vector2i, crew := 0) -> String:
	if state != State.PLAYING:
		return "over"
	if grid.is_filled(cell):
		return "filled"
	if grid.is_pool(cell):
		return "pool"
	if crew_busy(crew):
		return "busy"
	var rect := Rect2(cell, Vector2.ONE)
	for half in halves:
		for box in half.boxes():
			if box.intersects(rect):
				return "wall"
	for ball in balls:
		if ball.overlaps_rect(rect):
			return "ball"
	for tether in tethers():
		if segment_hits_rect(tether[0], tether[1], rect):
			return "tether"
	return ""


## Each mated pair's tether as [one end, the other] (centres, in cells).
func tethers() -> Array:
	var ends := {}
	var result := []
	for ball in balls:
		if ball.pair_id < 0:
			continue
		if ends.has(ball.pair_id):
			result.append([ends[ball.pair_id], ball.position])
		else:
			ends[ball.pair_id] = ball.position
	return result


## Whether the segment from a to b crosses or touches the rect.
static func segment_hits_rect(a: Vector2, b: Vector2, rect: Rect2) -> bool:
	if rect.has_point(a) or rect.has_point(b):
		return true
	var corners := [rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)]
	for i in 4:
		if Geometry2D.segment_intersects_segment(a, b, corners[i], corners[(i + 1) % 4]) != null:
			return true
	return false


## The directions a wall's halves grow in. A cross (Crossbeam) grows all four ways; a diagonal
## wall (Diagonal Walls) 1 = "\" (down-right and up-left), 2 = "/" (up-right and down-left).
static func wall_directions(vertical: bool, cross := false, diagonal := 0) -> Array[Vector2i]:
	if cross:
		return [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]
	if diagonal == 1:
		return [Vector2i(-1, -1), Vector2i(1, 1)]
	if diagonal == 2:
		return [Vector2i(1, -1), Vector2i(-1, 1)]
	if vertical:
		return [Vector2i.UP, Vector2i.DOWN]
	return [Vector2i.LEFT, Vector2i.RIGHT]


func _new_stats(half_count: int, cross: bool) -> Dictionary:
	return {"cells": 0, "regions": 0, "solid": 0, "halves": half_count, "length": 0,
		"wall_cells": PackedVector2Array(), "ends": [], "cross": cross, "block": false}


## Starts a wall at an open cell. Returns false if it can't be built there right now.
## `cross` builds a + wall, if Crossbeam allows it; `diagonal` (1 or 2) a diagonal one, if
## Diagonal Walls does. `crew` is the crew that digs it (0 or 1: co-op's crews, versus's players).
func start_wall(cell: Vector2i, vertical: bool, cross := false, diagonal := 0, crew := 0) -> bool:
	crew = clampi(crew, 0, 1)
	if not can_start_wall(cell, crew):
		return false
	cross = cross and crossbeam
	if not diagonal_walls or cross:
		diagonal = 0
	var id := _next_wall_id
	_next_wall_id += 1
	walls_started += 1
	var directions := wall_directions(vertical, cross, diagonal)
	for direction in directions:
		var half := WallHalf.new(id, cell, direction)
		if cross:
			half.speed = CROSS_SPEED
		if head_start > 0.0:
			_give_head_start(half)
		halves.append(half)
	if unbreakable_walls > 0:
		unbreakable_walls -= 1
		_unbreakable[id] = true
	_wall_stats[id] = _new_stats(directions.size(), cross)
	_wall_crew[id] = crew
	_events.append({"type": "wall_started", "wall_id": id, "cell": cell, "vertical": vertical, "cross": cross, "diagonal": diagonal, "crew": crew})
	if recording:
		inputs.append(["wall", steps, cell.x, cell.y, vertical, cross, diagonal, crew])
	return true


## Whether nothing can break this wall (Igloo).
func is_unbreakable(wall_id: int) -> bool:
	return _unbreakable.has(wall_id)


## Long Handles: grows a new half up to head_start cells at once, short of the first ball in
## its way (it never starts on top of one) and of where it would set.
func _give_head_start(half: WallHalf) -> void:
	var most := minf(head_start, half.target_length(grid) - 0.01)
	half.length = maxf(0.0, most)
	while half.length > 0.0 and _touching_ball(half) != null:
		half.length = maxf(0.0, half.length - 0.25)


## Adaptive music (Audio.tension): whether any free creature is within TENSION_CELLS of a growing
## half's tip (measured from its edge).
const TENSION_CELLS := 3.0


func tension() -> bool:
	if state != State.PLAYING:
		return false
	for half in halves:
		if not half.is_growing():
			continue
		var tip := Vector2(half.origin) + Vector2(0.5, 0.5) + Vector2(half.direction) * half.length
		for ball in balls:
			if ball.locked or ball.is_still():
				continue
			if ball.position.distance_to(tip) - ball.radius <= TENSION_CELLS:
				return true
	return false


# --- Steering -----------------------------------------------------------------------------------

## What steers the creatures now (see interact): the pointer, the growing tips, the wind, Slow
## Tip, Huddle Instinct and Fish Scent.
func context() -> Dictionary:
	var tips := PackedVector2Array()
	for half in halves:
		if half.is_growing():
			tips.append(Vector2(half.origin) + Vector2(0.5, 0.5) + Vector2(half.direction) * half.length)
	return {"cursor": cursor, "tips": tips, "wind": wind, "slow_tip": slow_tip,
		"instinct": huddle_instinct, "scent": _scent.get("at", Vector2(-1, -1)) if time < _scent.get("until", 0.0) else Vector2(-1, -1)}


## Turns and slows the creatures for one step, before they move: a shy penguin turns from the
## pointer, a chick toward the nearest crew, penguins toward an emperor, everyone with the wind and
## toward a Fish Scent; Slow Tip and Huddle Instinct slow them; a mated pair's tether holds them.
## Static, so the bot's prediction (Bot) steers its copies the same way.
static func interact(balls: Array[Ball], ctx: Dictionary, dt: float) -> void:
	var tips: PackedVector2Array = ctx["tips"]
	var cursor: Vector2 = ctx["cursor"]
	var wind_way: Vector2 = ctx["wind"]
	var scent: Vector2 = ctx["scent"]
	var emperors := PackedVector2Array()
	var mates := {}
	for ball in balls:
		if ball.kind == Ball.Kind.EMPEROR:
			emperors.append(ball.position)
		if ball.pair_id >= 0:
			if mates.has(ball.pair_id):
				_hold_tether(mates[ball.pair_id], ball)
			else:
				mates[ball.pair_id] = ball
	for ball in balls:
		ball.drag = 1.0
		if ball.is_still() or ball.locked:
			continue
		match ball.kind:
			Ball.Kind.SHY:
				if cursor.x >= 0.0 and ball.position.distance_to(cursor) < SHY_RANGE:
					ball.bend_toward((ball.position - cursor).normalized(), SHY_RATE, dt)
			Ball.Kind.CHICK:
				var nearest := Vector2.ZERO
				var best := CHICK_RANGE
				for tip in tips:
					var d := ball.position.distance_to(tip)
					if d < best:
						best = d
						nearest = tip
				if best < CHICK_RANGE:
					ball.bend_toward((nearest - ball.position).normalized(), CHICK_RATE, dt)
		if not emperors.is_empty() and ball.kind in Ball.PENGUINS:
			var nearest := Vector2.ZERO
			var best := EMPEROR_RANGE
			for at in emperors:
				var d := ball.position.distance_to(at)
				if d < best and d > 0.01:
					best = d
					nearest = at
			if best < EMPEROR_RANGE:
				ball.bend_toward((nearest - ball.position).normalized(), EMPEROR_RATE, dt)
		if wind_way != Vector2.ZERO:
			ball.bend_toward(wind_way, WIND_RATE, dt)
		if scent.x >= 0.0 and ball.position.distance_to(scent) < SCENT_RANGE:
			ball.bend_toward((scent - ball.position).normalized(), SCENT_RATE, dt)
			ball.drag *= SCENT_SLOW
		if ctx["slow_tip"]:
			for tip in tips:
				if ball.position.distance_to(tip) - ball.radius < SLOW_TIP_RANGE:
					ball.drag *= SLOW_TIP
					break
		if ctx["instinct"] and ball.snug:
			ball.drag *= INSTINCT_SLOW


## A mated pair at full stretch: each one heading further away turns back along the tether.
static func _hold_tether(a: Ball, b: Ball) -> void:
	var span := b.position - a.position
	if span.length() <= TETHER:
		return
	var out := span.normalized()
	var b_out := b.velocity.dot(out)
	if b_out > 0.0:
		b.velocity -= 2.0 * b_out * out
	var a_out := a.velocity.dot(-out)
	if a_out > 0.0:
		a.velocity += 2.0 * a_out * out


# --- Stepping -----------------------------------------------------------------------------------

## Advances the stage by dt seconds (normally STEP).
func step(dt := STEP) -> void:
	if recording and cursor != _logged_cursor and _heeds_cursor():
		_logged_cursor = cursor
		inputs.append(["cursor", steps, cursor.x, cursor.y])
	steps += 1
	if state == State.GAME_OVER:
		return
	if state == State.PLAYING:
		time += dt
	if _freeze > 0.0:
		_freeze = maxf(0.0, _freeze - dt)
	else:
		interact(balls, context(), dt)
		for ball in balls:
			var dives := ball.dives
			var hops := ball.hops
			ball.step(grid, dt)
			if ball.dives != dives:
				_events.append({"type": "dove", "from": ball.dived_from, "to": ball.position})
			if ball.hops != hops:
				_events.append({"type": "rock_hop", "from": ball.hopped_from, "to": ball.position})
	if state != State.PLAYING:
		return

	_step_hazards(dt)
	if state != State.PLAYING:
		return

	var speed := current_wall_speed()
	if _blizzard > 0.0:
		_blizzard = maxf(0.0, _blizzard - dt)
	var completed: Array[WallHalf] = []
	for half in halves:
		if not half.is_growing():
			continue
		if _stoppers:
			_stop_short(half)
		var done := half.grow(grid, speed * half.speed * dt * _dig_factor(half), last_stretch)
		var ball := _touching_ball(half)
		var touched := ball != null
		if half.grace > 0.0:
			half.grace = maxf(0.0, half.grace - dt)
			if touched:
				continue  # the deflected ball is still getting clear; don't set over it
		if touched:
			_hit(half, ball)
		elif done and not _airborne_over(half):
			# A half under a puffin in mid-hop waits to set until it's clear, so no ball ever ends
			# up inside snow; if the puffin lands on it, that's a hit like any other.
			completed.append(half)

	if _check_game_over():
		return

	for half in completed:
		if half.is_growing():  # an earlier capture this step may have finished it already
			_solidify(half)
	var broke := halves.any(func(h: WallHalf) -> bool: return h.state == WallHalf.State.BROKEN)
	halves = halves.filter(func(h: WallHalf) -> bool: return h.is_growing())
	if broke and state == State.PLAYING:
		_update_pens()  # a space a broken half was digging in may huddle now
	_watch_near_misses()
	_finish_walls()


## Whether the pointer can steer anything now: a free shy penguin (see interact).
func _heeds_cursor() -> bool:
	for ball in balls:
		if ball.kind == Ball.Kind.SHY and not ball.locked:
			return true
	return false


func _check_game_over() -> bool:
	if lives > 0:
		return false
	lives = 0
	halves.clear()
	state = State.GAME_OVER
	_finish_walls()
	_events.append({"type": "game_over"})
	return true


## A crew digs faster through a snowdrift.
func _dig_factor(half: WallHalf) -> float:
	var tip := Vector2(half.origin) + Vector2(0.5, 0.5) + Vector2(half.direction) * half.length
	var cell := Vector2i(tip.floor())
	return DRIFT_DIG if grid.terrain_at(cell) == Grid.TERRAIN_DRIFT else 1.0


## Stops a half short of an egg or a mated pair's tether as its tip reaches it: it then sets
## there, as at a filled cell. A tether across the part already dug cuts it back to there.
func _stop_short(half: WallHalf) -> void:
	var tip_cell := ceili(half.length + 0.5)
	var lines := tethers()
	for i in range(1, mini(half.reach(grid), tip_cell + 1)):
		var cell := half.origin + half.direction * i
		var box := Rect2(cell, Vector2.ONE)
		var by := ""
		for ball in balls:
			if ball.kind == Ball.Kind.EGG and ball.overlaps_rect(box):
				by = "egg"
				break
		if by == "":
			for line in lines:
				if segment_hits_rect(line[0], line[1], box):
					by = "tether"
					break
		if by != "":
			if half.stop_reach < 0 or i < half.stop_reach:
				half.stop_reach = i
				_events.append({"type": "half_stopped", "wall_id": half.wall_id, "cell": cell, "by": by})
			return


## A ball (or the leopard seal, `ball` null) hits a growing half: a shield or Igloo saves it, or
## it breaks and costs a life, unless it's the same hit on another half of the wall.
func _hit(half: WallHalf, ball: Ball) -> void:
	# A wall dug into a sleeping huddle wakes the creature it reaches, which slides on as a
	# huddled one did before piles (its place is given again once the grid changes): asleep, the
	# Old Bull never moved off a half he shoved back, so it grew into him again for ever.
	if ball and ball.in_pile():
		ball.wake_from_pile()
	var previous: Dictionary = _wall_hits.get(half.wall_id, {})
	var repeat: bool = previous.get("ball") == ball and time < previous.get("until", 0.0) and not previous.is_empty()
	if ball and ball.kind == Ball.Kind.BULL:
		_bull_push(half, ball, repeat and previous["kind"] == "pushed")
		return
	var igloo := _unbreakable.has(half.wall_id)
	if ball and ball.netted and (igloo or shield_hits > 0 or (repeat and previous["kind"] == "shielded")):
		# A shield bounces the ball away; a netted one couldn't move, so the half would wait on it
		# for ever (and the net waits for a wall to finish). The bump frees it.
		ball.netted = false
	if repeat and previous["kind"] == "shielded":
		half.grace = SHIELD_GRACE
	elif not repeat and (igloo or shield_hits > 0):
		if not igloo:
			shield_hits -= 1
		half.grace = SHIELD_GRACE
		_wall_hits[half.wall_id] = {"ball": ball, "until": time + REPEAT_HIT_TIME, "kind": "shielded"}
		_deflect_from(half)
		if ball:
			_near_done["%d:%d" % [half.wall_id, ball.get_instance_id()]] = true  # a bump, not a miss
		_events.append({"type": "half_shielded", "wall_id": half.wall_id, "rect": half.rect(), "igloo": igloo})
	else:
		half.state = WallHalf.State.BROKEN
		var spared := not repeat and close_calls > 0
		if spared:
			close_calls -= 1
		elif not repeat and not infinite_lives:
			lives -= 1
		_forget_near(half.wall_id)
		if not repeat:
			_wall_hits[half.wall_id] = {"ball": ball, "until": time + REPEAT_HIT_TIME, "kind": "broken"}
		_events.append({"type": "half_broken", "wall_id": half.wall_id, "rect": half.rect(), "spared": spared, "costs_life": not repeat and not spared,
				"kind": ball.kind if ball else -1, "at": ball.position if ball else half.rect().get_center()})


## The Old Bull bumps a growing half: he shoves it back BULL_PUSH cells (no mitten lost) and
## bounces off it, and it lets him get clear. A netted bull is freed, or the half would wait on him
## for ever. Once per bump: a repeat within REPEAT_HIT_TIME only lets him get clear again.
func _bull_push(half: WallHalf, ball: Ball, repeat: bool) -> void:
	ball.netted = false
	half.grace = SHIELD_GRACE
	if not repeat:
		half.length = maxf(0.0, half.length - Ball.BULL_PUSH)
		_wall_hits[half.wall_id] = {"ball": ball, "until": time + REPEAT_HIT_TIME, "kind": "pushed"}
		_near_done["%d:%d" % [half.wall_id, ball.get_instance_id()]] = true  # a bump, not a miss
		_events.append({"type": "bull_pushed", "wall_id": half.wall_id, "rect": half.rect(), "at": ball.position})
	_deflect_from(half)


## Tracks free balls passing close to growing halves; one that gets away is a near miss.
func _watch_near_misses() -> void:
	var now := {}
	for half in halves:
		if not half.is_growing():
			continue
		for ball in balls:
			if ball.locked or ball.is_airborne() or ball.is_still():
				continue
			var gap := half.gap_to(ball.position, ball.radius)
			if gap <= 0.0 or gap >= NEAR_MISS:
				continue
			var key := "%d:%d" % [half.wall_id, ball.get_instance_id()]
			if not _near_done.has(key):
				now[key] = ball.position
	for key in _near:
		if not now.has(key):
			# Out of range (or its wall set) without a hit: it got away.
			_near_done[key] = true
			_events.append({"type": "near_miss", "wall_id": (key as String).get_slice(":", 0).to_int(), "at": _near[key]})
	_near = now


## A wall broke: its close passes don't count as near misses.
func _forget_near(wall_id: int) -> void:
	var prefix := "%d:" % wall_id
	for key in _near.keys():
		if (key as String).begins_with(prefix):
			_near.erase(key)
			_near_done[key] = true
	# Later passes by other balls still count; only the ones in range at the break are dropped.


## The first ball touching the half. A puffin in mid-hop is over it, not touching it; an egg
## stops a half rather than breaking it.
func _touching_ball(half: WallHalf) -> Ball:
	for ball in balls:
		if ball.kind != Ball.Kind.EGG and not ball.is_airborne() and half.touches(ball.position, ball.radius):
			return ball
	return null


func _airborne_over(half: WallHalf) -> bool:
	for ball in balls:
		if ball.is_airborne() and half.touches(ball.position, ball.radius):
			return true
	return false


## Bounces every ball touching the half away from it, as if it were solid.
func _deflect_from(half: WallHalf) -> void:
	for ball in balls:
		if ball.is_airborne() or ball.is_still():
			continue
		for rect in half.boxes():
			if not ball.overlaps_rect(rect):
				continue
			var away := ball.position - ball.position.clamp(rect.position, rect.end)
			if away.length_squared() < 0.000001:
				# The centre is inside the half: leave across its short side.
				away = ball.position - rect.get_center()
				if rect.size.x > rect.size.y:
					away.x = 0.0
				else:
					away.y = 0.0
			if absf(away.x) > absf(away.y):
				ball.velocity.x = absf(ball.velocity.x) * signf(away.x)
			else:
				ball.velocity.y = absf(ball.velocity.y) * signf(away.y)
			break


func _solidify(half: WallHalf) -> void:
	var cells := half.cells(grid)
	var end := half.end_cell(grid)
	half.state = WallHalf.State.SOLID
	grid.fill_cells(cells)
	if reinforced and not half.is_diagonal():
		_reinforce(half, cells)
	if _wall_stats.has(half.wall_id):
		var stats: Dictionary = _wall_stats[half.wall_id]
		stats["solid"] += 1
		stats["length"] += cells.size()
		var wall_cells: PackedVector2Array = stats["wall_cells"]
		wall_cells.append_array(cells)
		stats["wall_cells"] = wall_cells  # a packed array is copied on read: store it back
		stats["ends"].append(end)
	_events.append({"type": "half_completed", "wall_id": half.wall_id, "cells": cells})
	_wake_seals(cells)
	_capture(half.wall_id)


## Reinforced: a half sets two cells thick, the second row beside it on open ice where no creature
## is.
func _reinforce(half: WallHalf, cells: PackedVector2Array) -> void:
	var side := Vector2(absi(half.direction.y), absi(half.direction.x))
	var extra := PackedVector2Array()
	for c in cells:
		var cell := Vector2i(c + side)
		if not grid.is_open(cell):
			continue
		var box := Rect2(cell, Vector2.ONE)
		var clear := true
		for ball in balls:
			if ball.overlaps_rect(box):
				clear = false
				break
		if clear:
			extra.append(Vector2(cell))
	grid.fill_cells(extra)


## Wakes every sleeping elephant seal within SEAL_WAKE of the new snow.
func _wake_seals(cells: PackedVector2Array) -> void:
	for ball in balls:
		if ball.kind != Ball.Kind.SEAL or ball.awake or ball.locked:
			continue
		for c in cells:
			var box := Rect2(c, Vector2.ONE)
			if ball.position.distance_to(ball.position.clamp(box.position, box.end)) - ball.radius <= SEAL_WAKE:
				ball.wake()
				_events.append({"type": "seal_woke", "position": ball.position})
				break


## Fills every region that no ball touches, then re-measures the pens.
func _capture(wall_id: int) -> void:
	regions = grid.find_regions()
	var occupied := _occupied(regions)

	# Fill every unoccupied region in one pass, and drop those cells from the regions, which
	# then stay right for _update_pens (a capture only removes regions).
	var region_count := 0
	var empty := PackedByteArray()
	empty.resize(regions.count())
	for region in regions.count():
		if not occupied.has(region):
			empty[region] = 1
			region_count += 1
	var captured := PackedVector2Array()
	if region_count > 0:
		var labels := regions.labels
		var areas := regions.areas
		for index in labels.size():
			var region := labels[index]
			if region != Grid.Regions.NONE and empty[region] == 1:
				captured.append(Vector2(grid.cell_of(index)))
				labels[index] = Grid.Regions.NONE
		for region in areas.size():
			if empty[region] == 1:
				areas[region] = 0
		regions.labels = labels
		regions.areas = areas
		grid.fill_cells(captured)
	if region_count > 0:
		captured_cells += captured.size()
		if _wall_stats.has(wall_id):
			_wall_stats[wall_id]["cells"] += captured.size()
			_wall_stats[wall_id]["regions"] += region_count
		_events.append({"type": "captured", "wall_id": wall_id, "cells": captured, "regions": region_count})
		_catch_fish(captured)
		if fish_scent:
			var sum := Vector2.ZERO
			for c in captured:
				sum += c
			_scent = {"at": sum / captured.size() + Vector2(0.5, 0.5), "until": time + SCENT_TIME}

	# A growing half whose path was captured has nothing left to fill.
	for half in halves:
		if half.is_growing() and grid.is_filled(half.origin) and grid.is_filled(half.origin + half.direction):
			half.state = WallHalf.State.SOLID
	_split_splitters()
	_snap_tethers()
	_update_pens(false, wall_id)


## Regions any ball touches: region id -> true.
func _occupied(found: Grid.Regions) -> Dictionary:
	var occupied := {}
	for ball in balls:
		var area := Ball.cells_under(ball.position, ball.radius)
		for y in range(area.position.y, area.end.y):
			for x in range(area.position.x, area.end.x):
				var region := found.region_at(Vector2i(x, y))
				if region != Grid.Regions.NONE:
					occupied[region] = true
	return occupied


## Captured fish piles: an active charge each, and the event that pays their experience.
func _catch_fish(captured: PackedVector2Array) -> void:
	var fish := PackedVector2Array()
	for c in captured:
		if grid.terrain_at(Vector2i(c)) == Grid.TERRAIN_FISH:
			fish.append(c)
			grid.clear_terrain(Vector2i(c))
	if fish.is_empty():
		return
	# A pile is a patch of fish cells; count the patches by flood fill over the fish cells.
	var left := {}
	for c in fish:
		left[Vector2i(c)] = true
	var piles := 0
	var sum := Vector2.ZERO
	while not left.is_empty():
		piles += 1
		var stack: Array = [left.keys()[0]]
		left.erase(stack[0])
		while not stack.is_empty():
			var at: Vector2i = stack.pop_back()
			sum += Vector2(at)
			for n in [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP, Vector2i(1, 1), Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1)]:
				if left.has(at + n):
					left.erase(at + n)
					stack.append(at + n)
	_charge_actives(piles)
	_events.append({"type": "fish_caught", "piles": piles, "at": sum / fish.size() + Vector2(0.5, 0.5)})


## A mated pair split into two regions: the tether snaps (a mitten), and they're plain penguins.
func _snap_tethers() -> void:
	var first := {}
	for ball in balls:
		if ball.pair_id < 0:
			continue
		if not first.has(ball.pair_id):
			first[ball.pair_id] = ball
			continue
		var mate: Ball = first[ball.pair_id]
		if regions.region_at(ball.cell()) == regions.region_at(mate.cell()):
			continue
		for one in [ball, mate]:
			one.pair_id = -1
			one.kind = Ball.Kind.BASIC
		var costs := not infinite_lives
		if costs:
			lives -= 1
		_events.append({"type": "tether_snapped", "position": (ball.position + mate.position) * 0.5, "costs_life": costs})
	_stoppers = false
	for ball in balls:
		if ball.kind == Ball.Kind.EGG or ball.pair_id >= 0:
			_stoppers = true


## Splits each Splitter whose region has dropped below SPLIT_FRACTION of the field into two
## Basic balls heading apart, each the size the snowball started at (not the snow it gathered).
func _split_splitters() -> void:
	for ball in balls.duplicate():
		if ball.kind != Ball.Kind.SPLITTER:
			continue
		var region := regions.region_at(ball.cell())
		if region == Grid.Regions.NONE or regions.area(region) >= grid.playable_area * SPLIT_FRACTION:
			continue
		balls.erase(ball)
		for x_flip in [1.0, -1.0]:
			var heading := Vector2(ball.velocity.x * x_flip, ball.velocity.y)
			var chick := Ball.of_kind(Ball.Kind.BASIC, ball.position, heading, ball.velocity.length(), ball.base_radius)
			chick.drowsy = ball.drowsy
			balls.append(chick)
		_events.append({"type": "ball_split", "position": ball.position})


## Reports each wall that has no half left growing.
func _finish_walls() -> void:
	var growing := {}
	for half in halves:
		if half.is_growing():
			growing[half.wall_id] = true
	for id in _wall_stats.keys():
		if growing.has(id):
			continue
		var stats: Dictionary = _wall_stats[id]
		_wall_stats.erase(id)
		_wall_hits.erase(id)
		var block: bool = stats["block"]
		if stats["solid"] > 0 and not block:
			_charge_actives(1)
		if stats["solid"] > 0 and stun_time > 0.0 and growing.is_empty() and state == State.PLAYING and not block:
			_freeze = maxf(_freeze, stun_time)
		if not block:
			for ball in balls:
				ball.netted = false
			if stats["solid"] > 0 and state == State.PLAYING:
				_after_wall(id, stats)
		_events.append({"type": "wall_finished", "wall_id": id, "cells": stats["cells"], "regions": stats["regions"],
			"solid": stats["solid"], "length": stats["length"], "cross": stats["cross"], "block": block})


## What a finished wall sets going: thin ice under it, the fault line and the wind.
func _after_wall(id: int, stats: Dictionary) -> void:
	var cells: PackedVector2Array = stats["wall_cells"]
	var thin := false
	for c in cells:
		if grid.is_thin(Vector2i(c)):
			thin = true
			break
	if thin:
		var anchored: bool = stats["solid"] == stats["halves"]
		for end: Vector2i in stats["ends"]:
			if not grid.is_filled(end) or grid.is_thin(end):
				anchored = false
		if not anchored:
			_crumbling.append({"wall_id": id, "cells": cells, "at": time + CRUMBLE_TIME})
			_events.append({"type": "wall_cracking", "wall_id": id, "cells": cells, "at": time + CRUMBLE_TIME})
	if not grid.fault.is_empty() and not grid.fault_complete():
		var done := grid.extend_fault(FAULT_STEP)
		_events.append({"type": "fault_grew", "cells": grid.cracked_cells()})
		if done:
			_sink_fault()
	if wind_on:
		_walls_for_wind += 1
		if _walls_for_wind % WIND_WALLS == 0:
			_turn_wind()
	if thaw:
		_walls_for_thaw += 1
		if _walls_for_thaw % THAW_WALLS == 0:
			var grown := grid.grow_pools({})
			if not grown.is_empty():
				_events.append({"type": "pools_thawed", "cells": grown})
	if boss == "storm":
		_walls_for_storm += 1
		if _walls_for_storm % STORM_WALLS == 0 and storm_at < 0.0 and storm_rings < STORM_RINGS:
			storm_cells = grid.outer_ring()
			if not storm_cells.is_empty():
				storm_at = time + STORM_WARN
				_events.append({"type": "storm_warning", "cells": storm_cells, "at": storm_at})


## Picks a new wind direction (one of eight, never the one it had).
func _turn_wind() -> void:
	var before := wind
	for attempt in 8:
		wind = Vector2.from_angle(_rng().randi_range(0, 7) * TAU / 8.0)
		if not wind.is_equal_approx(before):
			break
	_events.append({"type": "wind_changed", "direction": wind})


## Starts the wind (Run, once the stage's hazards are set).
func start_wind() -> void:
	wind_on = true
	wind = Vector2.from_angle(_rng().randi_range(0, 7) * TAU / 8.0)


## The fault has crossed the floe: every side of it with no creature in it sinks.
func _sink_fault() -> void:
	var opened: Array[Vector2i] = []
	for cell in grid.fault:
		if grid.fill(cell):
			opened.append(cell)
	var found := grid.find_regions()
	for cell in opened:
		grid.unfill(cell)
	var occupied := _occupied(found)
	var sunk := PackedVector2Array()
	for index in found.labels.size():
		var region := found.labels[index]
		if region != Grid.Regions.NONE and not occupied.has(region):
			sunk.append(Vector2(grid.cell_of(index)))
	if sunk.is_empty():
		return
	grid.sink(sunk)
	_events.append({"type": "floe_sank", "cells": sunk})
	_update_pens()


# --- Hazards and timers -------------------------------------------------------------------------

func _step_hazards(dt: float) -> void:
	if not _swap_pair.is_empty() and time >= _swap_until:
		_swap_pair = []
	if not _crumbling.is_empty():
		_crumble_due()
	if not grid.bergs.is_empty():
		_drift_bergs(dt)
	if leopard:
		_step_leopard(dt)
		if state != State.PLAYING:
			return
	if storm_at >= 0.0 and time >= storm_at:
		_sink_ring()
		if state != State.PLAYING:
			return
	if active == "rewind" or second_active == "rewind":
		_snapshot_timer -= dt
		if _snapshot_timer <= 0.0:
			_snapshot_timer += SNAPSHOT_EVERY
			_snapshots.append(snapshot())
			while _snapshots.size() > int(REWIND_BACK / SNAPSHOT_EVERY) + 1:
				_snapshots.pop_front()


## The Storm sinks the ring it warned of: every cell of it that no creature stands on becomes sea.
## A growing half over a sinking cell breaks (a mitten); an open space the sinking leaves with no
## creature in it packs into snow, as a capture would.
func _sink_ring() -> void:
	storm_at = -1.0
	# The cells a creature stands on, from each creature's own few cells (testing every ring cell
	# against every creature took the web build 14 ms as the ring sank).
	var stood := {}
	for ball in balls:
		var area := Ball.cells_under(ball.position, ball.radius)
		for y in range(area.position.y, area.end.y):
			for x in range(area.position.x, area.end.x):
				if ball.overlaps_rect(Rect2(x, y, 1, 1)):
					stood[Vector2i(x, y)] = true
	var sinking := PackedVector2Array()
	for c in storm_cells:
		var cell := Vector2i(c)
		if grid.is_off(cell) or grid.is_berg(cell) or grid.is_igloo(cell) or stood.has(cell):
			continue
		sinking.append(c)
	storm_cells = PackedVector2Array()
	if sinking.is_empty():
		return
	for half in halves:
		if not half.is_growing():
			continue
		var caught := false
		for b in half.boxes():
			for c in sinking:
				if b.intersects(Rect2(c, Vector2.ONE)):
					caught = true
					break
			if caught:
				break
		if caught:
			_hit(half, null)
	grid.sink(sinking)
	storm_sunk += sinking.size()
	storm_rings += 1
	_events.append({"type": "storm_sank", "cells": sinking})
	if _check_game_over():
		return
	halves = halves.filter(func(h: WallHalf) -> bool: return h.is_growing())
	_capture(-1)
	_finish_walls()


## The Storm: finished walls until it next warns, or -1 once it has blown over.
func storm_walls_left() -> int:
	if storm_rings >= STORM_RINGS:
		return -1  # it has blown over
	return STORM_WALLS - _walls_for_storm % STORM_WALLS


## Walls on thin ice whose time has come crumble back to open ice.
func _crumble_due() -> void:
	var left: Array[Dictionary] = []
	var any := false
	for entry in _crumbling:
		if time < entry["at"]:
			left.append(entry)
			continue
		var opened := PackedVector2Array()
		for c in entry["cells"]:
			if grid.unfill(Vector2i(c)):
				opened.append(c)
		_events.append({"type": "wall_crumbled", "wall_id": entry["wall_id"], "cells": opened})
		any = true
	_crumbling = left
	if any:
		_update_pens()


## Walls on thin ice still to crumble: {wall_id, cells, at}.
func crumbling() -> Array[Dictionary]:
	return _crumbling


## Moves each drifting berg a cell each way every BERG_STEP_TIME. It bounces off snow, creatures
## and growing walls; walled in by snow on every side, it freezes into the snow.
func _drift_bergs(dt: float) -> void:
	while berg_state.size() < grid.bergs.size():
		var rect := grid.bergs[berg_state.size()]
		var h := absi(hash([hazard_seed, rect.position]))
		berg_state.append({"dir": Vector2i(1 if h % 2 == 0 else -1, 1 if (h / 2) % 2 == 0 else -1),
			"timer": BERG_STEP_TIME, "from": rect, "moved_at": -10.0})
	var changed := false
	for i in range(grid.bergs.size() - 1, -1, -1):
		var berg: Dictionary = berg_state[i]
		berg["timer"] -= dt
		if berg["timer"] > 0.0:
			continue
		berg["timer"] += BERG_STEP_TIME
		var rect := grid.bergs[i]
		var dir: Vector2i = berg["dir"]
		var walled_in := true
		var moved := false
		for way in [dir, Vector2i(-dir.x, dir.y), Vector2i(dir.x, -dir.y), -dir]:
			var to := Rect2i(rect.position + way, rect.size)
			var blocker := _berg_blocker(rect, to)
			if blocker == "":
				grid.move_berg(i, to)
				berg["dir"] = way
				berg["from"] = rect
				berg["moved_at"] = time
				moved = true
				changed = true
				break
			if blocker != "filled":
				walled_in = false
		if not moved and walled_in:
			grid.freeze_berg(i)
			berg_state.remove_at(i)
			_events.append({"type": "berg_frozen", "rect": rect})
			changed = true
	if changed:
		_update_pens()


## What stops a berg moving from `from` to `to`: "" for nothing, else "filled", "ball" or "wall".
func _berg_blocker(from: Rect2i, to: Rect2i) -> String:
	for y in range(to.position.y, to.end.y):
		for x in range(to.position.x, to.end.x):
			var cell := Vector2i(x, y)
			if not from.has_point(cell) and grid.is_filled(cell):
				return "filled"
	var box := Rect2(to)
	for ball in balls:
		if ball.overlaps_rect(box):
			return "ball"
	for half in halves:
		for b in half.boxes():
			if b.intersects(box):
				return "wall"
	return ""


## The leopard seal: circles under the floe, sends bubbles up a breathing hole LEOPARD_WARN before
## it surfaces there, and breaks every growing half within leopard_reach of the hole.
func _step_leopard(dt: float) -> void:
	leopard_timer -= dt
	if leopard_phase == "under" and leopard_timer <= LEOPARD_WARN:
		var open: Array[Vector2i] = []
		for pair in grid.hole_pairs():
			for cell: Vector2i in pair:
				if grid.is_hole(cell):
					open.append(cell)
		if open.is_empty():
			# Every hole is sealed: it has nowhere to come up, and leaves.
			leopard = false
			leopard_phase = "under"
			_events.append({"type": "leopard_left"})
			if boss == "leopard":
				_clear_stage()
			return
		leopard_cell = open[_rng().randi_range(0, open.size() - 1)]
		leopard_phase = "warning"
		_events.append({"type": "leopard_warning", "cell": leopard_cell})
	elif leopard_phase == "warning" and leopard_timer <= 0.0:
		leopard_phase = "under"
		leopard_timer = leopard_every
		var centre := Vector2(leopard_cell) + Vector2(0.5, 0.5)
		leopard_from = centre
		var bitten := 0
		for half in halves:
			if half.is_growing() and half.gap_to(centre, 0.0) <= leopard_reach:
				_hit(half, null)
				bitten += 1
		# "bitten": the growing halves it broke (the field says so: a wall lost to it otherwise
		# looked like nothing at all).
		_events.append({"type": "leopard_surfaced", "cell": leopard_cell, "bitten": bitten})
		_check_game_over()


## Where the leopard seal is under the ice, in cells: drifting from the hole it last used toward
## the next (or circling the floe's middle before its first).
func leopard_position() -> Vector2:
	var middle := Vector2(grid.width, grid.height) * 0.5
	var from := leopard_from if leopard_from.x >= 0.0 else middle
	if leopard_phase == "warning":
		return Vector2(leopard_cell) + Vector2(0.5, 0.5)
	var swirl := Vector2.from_angle(time * 0.7) * 5.0
	return from.lerp(middle + swirl, clampf(1.0 - leopard_timer / leopard_every, 0.0, 1.0) * 0.8)


# --- Pens ---------------------------------------------------------------------------------------

## How many penguins' worth of room a huddle gets, from its heaviest creature's weight (Pen.weight):
## that weight, but never less than one penguin's (a lone chick or krill isn't squeezed into a
## sliver). More creatures in one huddle never make it bigger.
static func room_weight(weight: float) -> float:
	return maxf(weight, 1.0)


## The room a space gets, in penguins: its heaviest creature's weight (room_weight); with the Old
## Bull in it, his room.
static func room_for(weight: float, with_bull: bool) -> float:
	return Ball.BULL_WEIGHT if with_bull else room_weight(weight)


static func has_bull(pen_balls: Array[Ball]) -> bool:
	for ball in pen_balls:
		if ball.kind == Ball.Kind.BULL:
			return true
	return false


## Re-measures the pens. `fresh`: find the regions again first (false when they're known current).
## `wall_id`: the wall whose capture this follows, for pen_locked.
func _update_pens(fresh := true, wall_id := -1) -> void:
	if fresh:
		regions = grid.find_regions()
	pens.clear()
	var by_region := {}
	for ball in balls:
		var region := regions.region_at(ball.cell())
		if region == Grid.Regions.NONE:
			continue
		var pen: Pen = by_region.get(region)
		if pen == null:
			pen = Pen.new()
			pen.region = region
			pen.area = regions.area(region)
			by_region[region] = pen
			pens.append(pen)
		pen.weight = maxf(pen.weight, ball.weight)
		pen.balls.append(ball)

	# Centroids: sum the cell centres of each region that holds a ball.
	var wanted := PackedByteArray()
	wanted.resize(regions.count())
	for region in by_region:
		wanted[region] = 1
	var sum_x := PackedFloat64Array()
	var sum_y := PackedFloat64Array()
	sum_x.resize(regions.count())
	sum_y.resize(regions.count())
	var labels := regions.labels
	var w := grid.width
	for index in labels.size():
		var region := labels[index]
		if region != Grid.Regions.NONE and wanted[region] == 1:
			sum_x[region] += index % w + 0.5
			sum_y[region] += index / w + 0.5
	var sums := {}
	for region in by_region:
		sums[region] = Vector2(sum_x[region], sum_y[region])

	# Spaces with a wall still digging in them: a space only huddles once every wall in it has set
	# or broken (a huddle already made stays made when a wall is dug into it).
	var digging := {}
	for half in halves:
		if half.is_growing():
			for i in half.reach(grid):
				var region := regions.region_at(half.origin + half.direction * i)
				if region != Grid.Regions.NONE:
					digging[region] = true

	var any_new := false
	var most := most_huddle_cells()
	for pen in pens:
		var bull := has_bull(pen.balls)
		pen.limit = pen_limit_cells() * room_for(pen.weight, bull)
		if crowd_warmth and not bull:
			pen.limit *= 1.0 + CROWD_WARMTH * mini(pen.balls.size() - 1, CROWD_WARMTH_MAX)
		pen.limit = minf(pen.limit, most)
		pen.locked = pen.area <= lock_area(pen.limit)
		if not pen.locked and storm_sunk > 0 and pen.balls.all(func(b: Ball) -> bool: return b.locked):
			# A huddle made before the Storm shrank the room stays made.
			var share := float(grid.playable_area - storm_sunk) / grid.playable_area
			pen.locked = pen.area <= minf(pen.limit / share * (1.0 + auto_lock), most / share)
		if pen.locked and digging.has(pen.region) and not pen.balls.all(func(b: Ball) -> bool: return b.locked):
			pen.locked = false
		pen.centroid = sums[pen.region] / pen.area
	if never_starts_won and walls_started == 0 and not pens.is_empty() and pens.all(func(p: Pen) -> bool: return p.locked):
		# Before the player has dug anything the creatures stay loose (the capture of their first
		# wall huddles them), so the stage can't clear before it's played.
		for pen in pens:
			pen.locked = false
	for pen in pens:
		any_new = _lock_pen(pen, wall_id, false) or any_new
	if domino and any_new:
		for pen in pens:
			if not pen.locked and pen.area <= minf(pen.limit * (1.0 + DOMINO_OVER), most):
				pen.locked = true
				_lock_pen(pen, wall_id, true)
	for pen in pens:
		for ball in pen.balls:
			ball.snug = huddle_instinct and not pen.locked and pen.area < 2.0 * pen.limit
	_settle_piles()

	_check_clear()


## Clears the stage once every creature is huddled, no wall is still digging and no wall is still
## to crumble, so a stage never ends with a wall left open.
func _check_clear() -> void:
	if state != State.PLAYING or balls.is_empty() or locked_count() != balls.size() or not _crumbling.is_empty():
		return
	for half in halves:
		if half.is_growing():
			return
	_clear_stage()


## Gives each locked huddle's creatures their places in its pile (Huddle), keeping the places of
## a pile that still fits its space.
func _settle_piles() -> void:
	for pen in pens:
		if not pen.locked:
			continue
		var fits := true
		for ball in pen.balls:
			if ball.pile_at.x < 0.0 or regions.region_at(Vector2i(ball.pile_at.floor())) != pen.region \
					or grid.circle_hits_filled(ball.pile_at, ball.radius):
				fits = false
				break
		if fits:
			continue
		var spots := Huddle.pile(grid, regions.cells(pen.region), pen.centroid, pen.balls)
		for i in pen.balls.size():
			var ball: Ball = pen.balls[i]
			if ball.pile_at != spots[i]:
				ball.pile_at = spots[i]
				ball.pile_stuck = 0.0
				ball.settled = false


func _clear_stage() -> void:
	if state != State.PLAYING:
		return
	state = State.CLEARED
	halves.clear()
	_events.append({"type": "cleared"})


## Marks a pen's balls as its lock state says; reports a pen that just locked, with the kinds of the
## creatures it just huddled (for the bestiary). Returns whether it did.
func _lock_pen(pen: Pen, wall_id: int, by_domino: bool) -> bool:
	var newly_locked := false
	var kinds: Array[int] = []
	for ball in pen.balls:
		if pen.locked and not ball.locked:
			newly_locked = true
			kinds.append(ball.kind)
		ball.locked = pen.locked
		if pen.locked:
			ball.netted = false
		elif ball.pile_at.x >= 0.0:
			ball.wake_from_pile()
	if newly_locked:
		_events.append({"type": "pen_locked", "region": pen.region, "area": pen.area, "limit": pen.limit,
			"cell": pen.balls[0].cell(), "wall_id": wall_id, "domino": by_domino, "kinds": kinds})
	return newly_locked
