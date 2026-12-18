class_name Run
extends RefCounted
## One run of a tier's twelve stages, to victory or game over: lives, score and upgrades.
## Builds each stage's Board with the upgrades applied and scores the Board's events.
##
## Flow: start_stage() -> feed every board event to handle_event() -> when the board clears,
## finish_stage() -> if pending_levels > 0 (every UPGRADE_EVERY clears): open_offer(), then pick()
## one of three -> advance() -> start_stage() ...
##
## The stage's plan (StageTable.stage for the stage and the run's tier) says what is on the floe,
## its mutators and its boss; plan() is what every rule here reads.

const START_LIVES := 3
## Clearing a stage gives lives up to this many (plus one per Spare), at Normal.
const MAX_LIVES := 6
const CELL_POINTS := 10
const SQUEEZE_POINTS := 25
const CLEAN_BONUS := 0.25
const STAGE_MULTIPLIER_STEP := 0.15
## One upgrade pick (of OFFER_SIZE cards) after every UPGRADE_EVERY stages cleared, never more
## than one between two stages: no rerolls, banishes or bonus picks.
const UPGRADE_EVERY := 2
const OFFER_SIZE := 3
## A fish pile caught pays these points (before the stage and Fish Tax multipliers).
const FISH_POINTS := 300

## The three tiers: each is its own run of twelve stages from its own table (StageTable.TIERS).
## limit and speed scale the tier's huddle limit and creature speed, dig the crews' digging speed;
## lives is how many mittens the run starts with and cap how many a clear tops up to; room
## (Board.room_cap, 0 for none) caps a huddle holding every creature at that share of the floe
## (Board.most_huddle caps every space, after every bonus, and no stage starts won).
## Retuned when the picks went and a shared huddle stopped getting room per creature (60 bot runs
## a tier would be better; these are 30, docs/design.md has the numbers).
const DIFFICULTIES := {
	"relaxed": {"label": "Relaxed", "limit": 3.0, "speed": 0.65, "lives": 7, "cap": 9, "room": 0.9, "dig": 1.8},
	"normal": {"label": "Normal", "limit": 2.0, "speed": 0.8, "lives": 6, "cap": 9, "room": 0.0, "dig": 1.6},
	"expedition": {"label": "Expedition", "limit": 2.2, "speed": 0.85, "lives": 6, "cap": 8, "room": 0.0, "dig": 1.7},
}
const DIFFICULTY_ORDER: Array[String] = ["relaxed", "normal", "expedition"]
## standard: a run as chosen. daily: today's shared seed, at Normal. zen: no mitten is ever
## lost (no best score). seeded: a seed the player typed in. weekly: the ISO week's shared seed
## with its two mutators on every floe, at Normal. coop: a run for two crews on one board (one on
## the mouse, one on the keys). puzzle: one hand-made floe (Puzzles), no upgrades, scored in
## walls against its par. custom: a floe from the editor (FloeLayout), played the same way.
## versus: hot-seat versus on one floe (Versus), no upgrades and no mittens lost.
const MODES: Array[String] = ["standard", "daily", "zen", "seeded", "weekly", "coop", "puzzle", "custom", "versus"]
## Modes that play one floe and stop: no upgrades, and no best score or progress.
const ONE_FLOE_MODES: Array[String] = ["puzzle", "custom", "versus"]
## The Weekly challenge's mutators: this many of StageTable.MUTATOR_ORDER, from the week's seed.
const WEEKLY_MUTATORS := 2
## The difficulty ladder: winning at Expedition +N unlocks +N+1 (Progress). Each rung adds its
## rule to every rung below it.
const LADDER: Array[String] = [
	"Huddle limit −15%.",
	"Two fewer mittens at most.",
	"Every floe has two more meltwater pools.",
	"Creatures slide 12% faster.",
	"One more creature on every floe.",
]
const LADDER_LIMIT := 0.85
const LADDER_SPEED := 1.12
## Mittens Expedition +2 takes off the most a run can hold.
const LADDER_CAP := 2
## Meltwater pools Expedition +3 adds to every floe.
const LADDER_POOLS := 2
## A run saved between stages (to_save) carries this; a save from another version is dropped.
const SAVE_VERSION := 2

var rng := RandomNumberGenerator.new()
var run_seed: int
var difficulty := "normal"
## Expedition +N (0 for none, or another difficulty): LADDER's first N rules.
var ascension := 0
var mode := "standard"
## Who leads the run (Leaders).
var leader := Leaders.CREW
## Locked by the unlock tree (Unlocks), in a standard run: upgrades kept out of every offer, and
## creatures (Ball.Kind) and floe shapes kept out of Endless and the hard route.
var locked: Array[String] = []
var locked_kinds: Array[int] = []
var locked_shapes: Array[String] = []
var stage := 1
var lives := START_LIVES
var score := 0
## 1 + the upgrades picked so far.
var level := 1
## Picks waiting: 1 after every UPGRADE_EVERY clears, 0 otherwise.
var pending_levels := 0
## {upgrade id: stacks}
var upgrades := {}
var board: Board
var offer: Array[String] = []
## Set once the player keeps going after the last stage.
var endless := false
## For testing (main.gd's --shape): every stage uses this floe shape instead of its own.
var shape_override := ""
## For testing (main.gd's --pools): every stage has this many meltwater pools, if 0 or more.
var pools_override := -1
## One entry per stage played: {stage, cleared, time, walls, lives_lost, points, upgrades}.
var history: Array[Dictionary] = []
## Always 0: the one route to each stage (kept for replays and saves of earlier builds).
var route := 0
## Fish piles caught this run.
var fish := 0
## What Progress has already paid for this run ({} until it first ends): {notes, won}. A
## won run that goes on into Endless is paid again only for what it adds.
var paid := {}
## Mutators on every floe of the run (the Weekly challenge's), where each suits the floe
## (StageTable.mutator_fits), and the ISO week it's for ("2026-W50"; "" for none).
var run_mutators: Array[String] = []
var week := ""
## A hand-made floe (puzzle or custom): the only stage, laid out cell by cell. Null for the
## stage table's floes. `puzzle` is its index in Puzzles (-1 for none).
var layout: FloeLayout = null
var puzzle := -1
## Hot-seat versus's turns and scores (Versus), or null.
var versus: Versus = null

# This stage so far.
var stage_points := 0
var capture_points := 0
var combo_points := 0
var lives_lost := 0
## The most spaces one wall packed this stage.
var best_regions := 0
var _plan := {}
var _plan_key := []


## For `dev -Balance --tune`: difficulty numbers (limit, speed, lives, cap) every run uses
## instead of its difficulty's own. Empty in the game.
static var tuning_override := {}
## For `dev -Balance --no-terrain`: "igloos", "holes" or "all" leaves those out of every stage.
static var no_terrain := ""


## `run_difficulty` is a difficulty key: "normal", or "expedition_3" for Expedition +3.
func _init(seed_value: int, run_difficulty := "normal", run_mode := "standard") -> void:
	run_seed = seed_value
	rng.seed = seed_value
	var parsed := parse_key(run_difficulty)
	difficulty = parsed[0]
	ascension = parsed[1]
	mode = run_mode if MODES.has(run_mode) else "standard"
	lives = start_lives()
	if mode == "versus":
		versus = Versus.new()


## A run of one hand-made floe: a puzzle (`puzzle_index` in Puzzles) or the editor's (-1).
static func for_layout(floe: FloeLayout, puzzle_index := -1) -> Run:
	var run := Run.new(0, "normal", "puzzle" if puzzle_index >= 0 else "custom")
	run.layout = floe
	run.puzzle = puzzle_index
	run.lives = floe.lives
	return run


## A Weekly challenge run for an ISO week ("2026-W50").
static func for_week(week_key: String) -> Run:
	var run := Run.new(weekly_seed(week_key), "normal", "weekly")
	run.week = week_key
	run.run_mutators = weekly_mutators(week_key)
	return run


## The difficulty's numbers (DIFFICULTIES) with the ladder's rungs applied, and any of them
## replaced by tuning_override.
func tuning() -> Dictionary:
	var numbers: Dictionary = DIFFICULTIES[difficulty].duplicate()
	if ascension >= 1:
		numbers["limit"] *= LADDER_LIMIT
	if ascension >= 2:
		numbers["cap"] -= LADDER_CAP
	if ascension >= 4:
		numbers["speed"] *= LADDER_SPEED
	return numbers.merged(tuning_override, true)


## The difficulty as one key: "relaxed", "normal", "expedition" or "expedition_3" (+3).
func difficulty_key() -> String:
	return "%s_%d" % [difficulty, ascension] if ascension > 0 else difficulty


## The difficulty's name: "Normal", "Expedition +3".
func difficulty_label() -> String:
	return key_label(difficulty_key())


## Splits a difficulty key into [difficulty, ascension]; an unknown one is Normal.
static func parse_key(key: String) -> Array:
	var parts := key.split("_")
	var base := parts[0]
	if not DIFFICULTIES.has(base):
		return ["normal", 0]
	var rung := clampi(parts[1].to_int(), 0, LADDER.size()) if parts.size() > 1 and base == "expedition" else 0
	return [base, rung]


static func key_label(key: String) -> String:
	var parsed := parse_key(key)
	var label: String = DIFFICULTIES[parsed[0]]["label"]
	return label + (" +%d" % parsed[1] if parsed[1] > 0 else "")


## Leads the run with a leader (Leaders), before the first stage: its starting upgrades.
func start_with_leader(id: String) -> void:
	if Leaders.find(id).is_empty():
		id = Leaders.CREW
	leader = id
	var start: Dictionary = Leaders.find(id)["start"]
	for upgrade in start:
		for i in int(start[upgrade]):
			_take(upgrade)


func has_leader(id: String) -> bool:
	return leader == id


func start_lives() -> int:
	return tuning()["lives"]


## Whether a hit never costs a mitten (Zen).
func is_zen() -> bool:
	return mode == "zen"


## A day's shared seed: the same for every player on that UTC date ("2026-12-08").
static func daily_seed(date: String) -> int:
	return absi(hash("iced-in daily " + date)) % 1000000000


## Today's UTC date, as daily_seed() takes it.
static func today() -> String:
	return Time.get_date_string_from_system(true)


## A week's shared seed: the same for every player in that ISO week ("2026-W50").
static func weekly_seed(week_key: String) -> int:
	return absi(hash("iced-in weekly " + week_key)) % 1000000000


## The week's mutators: WEEKLY_MUTATORS of StageTable.MUTATOR_ORDER, from the week's seed, in
## the table's order.
static func weekly_mutators(week_key: String) -> Array[String]:
	var pool: Array[String] = StageTable.MUTATOR_ORDER.duplicate()
	var picker := RandomNumberGenerator.new()
	picker.seed = hash([week_key, "weekly mutators"])
	var chosen: Array[String] = []
	while chosen.size() < WEEKLY_MUTATORS and not pool.is_empty():
		chosen.append(pool.pop_at(picker.randi_range(0, pool.size() - 1)))
	chosen.sort_custom(func(a: String, b: String) -> bool:
		return StageTable.MUTATOR_ORDER.find(a) < StageTable.MUTATOR_ORDER.find(b))
	return chosen


## The ISO 8601 week a UTC date falls in ("2026-12-10" -> "2026-W50"): weeks start on Monday,
## and week 1 is the one with the year's first Thursday.
static func iso_week(date: String) -> String:
	var parts := date.split("-")
	if parts.size() != 3:
		return ""
	var unix := Time.get_unix_time_from_datetime_dict({"year": parts[0].to_int(), "month": parts[1].to_int(), "day": parts[2].to_int()})
	var day := int(unix / 86400)
	var weekday := posmod(day + 3, 7)  # 1970-01-01 was a Thursday: 0 is Monday
	var thursday := day - weekday + 3
	var thursday_date := Time.get_datetime_dict_from_unix_time(thursday * 86400)
	var year: int = thursday_date["year"]
	var first := Time.get_unix_time_from_datetime_dict({"year": year, "month": 1, "day": 1}) / 86400
	return "%d-W%02d" % [year, (thursday - int(first)) / 7 + 1]


## This UTC week, as weekly_seed() takes it.
static func this_week() -> String:
	return iso_week(today())


## Whether this run plays one floe and stops (a puzzle, the editor's floe, versus).
func is_one_floe() -> bool:
	return ONE_FLOE_MODES.has(mode)


## Whether the run stops between stages for upgrade picks: none does, so play is never interrupted
## (a run's upgrades come from its leader only).
func cards_between() -> bool:
	return false


## Whether walls break without a mitten lost: Zen, and versus (where a break ends the turn).
func spares_mittens() -> bool:
	return mode == "zen" or mode == "versus"


func stacks(id: String) -> int:
	return upgrades.get(id, 0)


func has(id: String) -> bool:
	return stacks(id) > 0


func stage_count() -> int:
	return StageTable.count()


func is_final_stage() -> bool:
	return not endless and stage >= stage_count()


func is_endless_stage() -> bool:
	return StageTable.is_endless(stage)


## The stage's plan as played: its tier's row (StageTable.variants), with the run's own
## mutators; or a hand-made floe's (FloeLayout.plan).
func plan() -> Dictionary:
	if layout:
		return layout.plan()
	if _plan_key != [stage, difficulty]:
		_plan = _with_run_mutators(StageTable.variants(stage, run_seed, _locks(), difficulty)[0])
		_plan_key = [stage, difficulty]
	return _plan


## A plan with the run's mutators added, each where it suits the floe and isn't there already.
func _with_run_mutators(stage_plan: Dictionary) -> Dictionary:
	if run_mutators.is_empty():
		return stage_plan
	var result := stage_plan.duplicate(true)
	var mutators: Array = result.get("mutators", []).duplicate()
	for id in run_mutators:
		result["mutators"] = mutators
		if StageTable.mutator_fits(id, result):
			mutators.append(id)
	result["mutators"] = mutators
	return result


## What the unlock tree keeps out of the stage table's draws: {"kinds", "shapes"}.
func _locks() -> Dictionary:
	if locked_kinds.is_empty() and locked_shapes.is_empty():
		return {}
	return {"kinds": locked_kinds, "shapes": locked_shapes}


## Upgrades no offer may hold: those the unlock tree still locks.
func excluded() -> Array:
	return locked.duplicate()


## The stage's mutators (StageTable.MUTATORS ids).
func mutators() -> Array:
	return plan().get("mutators", [])


func has_mutator(id: String) -> bool:
	return mutators().has(id)


## The stage's boss (a StageTable.BOSSES id), or "".
func boss() -> String:
	return plan().get("boss", "")


## Where the stage stands in the day arc (Palette.DAY_ARC): dawn on stage 1, the aurora's night on
## the last table stage, and night on through Endless. One-floe modes keep the plain day.
func day_time() -> float:
	if is_one_floe():
		return Palette.DAY
	if is_endless_stage():
		return 1.0
	return clampf(float(stage - 1) / float(maxi(1, stage_count() - 1)), 0.0, 1.0)


## The Endless biome the stage is in, or "" before Endless.
func biome() -> String:
	return StageTable.biome(stage)


func stage_multiplier() -> float:
	return 1.0 + STAGE_MULTIPLIER_STEP * stage


func point_multiplier() -> float:
	return stage_multiplier() * (1.0 + 0.15 * stacks("greed")) * (1.75 if has("blizzard_contract") else 1.0) \
		* (Leaders.QUARTERMASTER_POINTS if has_leader("quartermaster") else 1.0) \
		* (StageTable.FRENZY_POINTS if has_mutator("frenzy") else 1.0)


## Clearing a stage tops lives up to this many.
func max_lives() -> int:
	return tuning()["cap"] + stacks("spare")


func pen_limit() -> float:
	return plan()["limit"] * tuning()["limit"] * pow(1.08, stacks("loose_fit")) * (1.3 if has("heavy_shovels") else 1.0) \
		* (Leaders.DIGGER_LIMIT if has_leader("digger") else 1.0) * (Versus.LIMIT_SCALE if versus else 1.0)


## The stage's creatures: one more from Expedition +5 (never for a hand-made floe).
func ball_count() -> int:
	return plan()["balls"] + (1 if ascension >= 5 and layout == null else 0)


## The stage's ball speed, as a multiple of the base speed.
func ball_speed() -> float:
	# A hand-made floe (a puzzle or the editor's) moves at its own speed, never a tier's.
	return plan()["speed"] * (1.0 if layout else tuning()["speed"]) * (1.1 if has("blizzard_contract") else 1.0) * (StageTable.FRENZY_SPEED if has_mutator("frenzy") else 1.0) \
		* (Leaders.SCOUT_SPEED if has_leader("scout") and not layout else 1.0)


func ball_kinds() -> Array:
	return plan()["kinds"]


## The stage's floe shape (a FloeShape id).
func floe_shape() -> String:
	return shape_override if shape_override != "" else plan()["shape"]


## How many meltwater pools the stage's floe has (LADDER_POOLS more from Expedition +3).
func pool_count() -> int:
	if pools_override >= 0:
		return pools_override
	return plan().get("pools", 0) + (LADDER_POOLS if ascension >= 3 else 0)


## The first held active (the Q key), or "".
func active() -> String:
	return Upgrades.held_active(upgrades)


## Every held active, oldest first: Q, then E with Second Pocket.
func actives() -> Array[String]:
	return Upgrades.held_actives(upgrades)


## How many actives the run can hold.
func active_slots() -> int:
	return 2 if has("two_slots") else 1


## The stage's hazards for Grid: patches of slick ice, drifts, thin ice and fish, bergs, cracks.
func hazards() -> Dictionary:
	var stage_plan := plan()
	var result := {}
	for key in ["slick", "drift", "thin", "fish", "berg", "cracks"]:
		if stage_plan.has(key) and no_terrain != "all":
			result[key] = stage_plan[key]
	return result


## Walls an active takes to refill: its cost, one fewer with Second Pocket (never under 1).
func active_cost(id: String) -> int:
	return maxi(1, int(Upgrades.find(id)["cost"]) - (1 if has("two_slots") else 0))


## Builds the board for the current stage with every upgrade applied.
func start_stage() -> Board:
	var stage_plan := plan()
	var igloos: int = 0 if no_terrain in ["igloos", "all"] else stage_plan.get("igloos", 0)
	var holes: int = 0 if no_terrain in ["holes", "all"] else stage_plan.get("holes", 0)
	var grid := layout.make_grid() if layout else \
		Grid.new(Grid.DEFAULT_WIDTH, Grid.DEFAULT_HEIGHT, floe_shape(), pool_count(), run_seed * 31 + stage, igloos, holes, hazards())
	board = Board.new(pen_limit(), lives, grid)
	board.room_cap = tuning()["room"]
	board.never_starts_won = true
	board.most_huddle = Board.MOST_HUDDLE
	if mode == "coop":
		board.crews = 2
	board.hazard_seed = hash([run_seed, stage, "hazards"])
	# A one-floe mode (a puzzle, the editor's floe, versus) digs at the plain speed whatever the
	# tier, so a puzzle plays as its par was solved.
	var dig: float = 1.0 if is_one_floe() else tuning().get("dig", 1.0)
	board.wall_speed = Board.WALL_SPEED * pow(1.2, stacks("quick_build")) * dig
	board.max_walls = 2 if has("twin_crews") else 1
	if has("twin_crews"):
		board.wall_speed *= 1.5
	if has("heavy_shovels"):
		board.wall_speed *= 0.85
	if has_leader("angler"):
		board.wall_speed *= Leaders.ANGLER_DIG
	if has("reinforced"):
		board.wall_speed *= 1.2
	board.last_stretch = 5.0 if has("last_stretch") else 0.0
	if has("snowblower"):
		board.wall_speed *= 2.5
		board.last_stretch = 8.0
	board.stun_time = 1.0 if has("stun") else 0.0
	board.close_calls = 1 if has("close_call") else 0
	board.auto_lock = 0.35 if has("auto_lock") else 0.0
	board.shield_hits = 2 if has("hardened_tip") else 0
	board.crossbeam = has("crossbeam")
	board.head_start = 2.0 * stacks("long_handles")
	board.infinite_lives = spares_mittens()
	board.slow_tip = has("slow_tip")
	board.reinforced = has("reinforced")
	board.huddle_instinct = has("huddle_instinct")
	board.fish_scent = has("fish_scent")
	board.domino = has("domino")
	board.crowd_warmth = has("crowd_warmth")
	board.unbreakable_walls = 1 if has("igloo") else 0
	board.diagonal_walls = has("diagonal_walls")
	var held := actives()
	if held.size() > 0:
		board.active = held[0]
		board.active_cost = active_cost(held[0])
		board.active_charge = board.active_cost  # every stage starts with it ready
	if held.size() > 1:
		board.second_active = held[1]
		board.second_cost = active_cost(held[1])
		board.second_charge = board.second_cost
	board.leopard = stage_plan.get("leopard", false) and no_terrain != "all"
	board.fog = stage_plan.get("fog", false) or has_mutator("midnight")
	board.thaw = has_mutator("thaw")
	board.boss = boss()
	if board.boss == "leopard":
		board.leopard_every = Board.BOSS_LEOPARD_EVERY
		board.leopard_reach = Board.BOSS_LEOPARD_REACH
	if (stage_plan.get("wind", false) and no_terrain != "all") or has_mutator("blizzard"):
		board.start_wind()
	var speed := Ball.DEFAULT_SPEED * ball_speed() * pow(0.92, stacks("thick_air"))
	var radius := Ball.DEFAULT_RADIUS * pow(0.9, stacks("shrink"))
	if layout:
		board.place_balls(layout.make_balls(speed, radius))
	else:
		board.spawn_balls(ball_count(), rng, speed, radius, ball_kinds())
	if has("drowsy"):
		for ball in board.balls:
			ball.drowsy = true
	board.take_events()
	stage_points = 0
	capture_points = 0
	combo_points = 0
	lives_lost = 0
	best_regions = 0
	return board


func handle_event(event: Dictionary) -> void:
	if versus:
		versus.handle_event(event, board)
	match event["type"]:
		"wall_finished":
			best_regions = maxi(best_regions, event["regions"])
			_score_wall(event["cells"], event["regions"])
		"fish_caught":
			fish += event["piles"]
			_award(FISH_POINTS * event["piles"] * (Leaders.ANGLER_FISH if has_leader("angler") else 1))
		"tether_snapped":
			if event["costs_life"]:
				_lost_life()
		"half_broken":
			if event["costs_life"]:
				_lost_life()
	if board:
		lives = board.lives


## A mitten lost (a broken wall, a snapped tether).
func _lost_life() -> void:
	lives_lost += 1


func combo_multiplier(regions: int) -> int:
	if regions < 2:
		return 1
	return regions + (1 if has("chain") else 0)


func _score_wall(cells: int, regions: int) -> void:
	if cells <= 0:
		return
	var plain := _award(cells * CELL_POINTS)
	capture_points += plain
	var multiplier := combo_multiplier(regions)
	if multiplier > 1:
		combo_points += _award(cells * CELL_POINTS * (multiplier - 1))


## Adds base points with the stage and Greed multipliers.
func _award(base: float) -> int:
	return _add_points(roundi(base * point_multiplier()))


func _add_points(points: int) -> int:
	score += points
	stage_points += points
	return points


## Scores the clear, grants the clear's lives, and every UPGRADE_EVERY clears one upgrade pick
## (never more than one waiting). Returns the stage's breakdown.
func finish_stage() -> Dictionary:
	var squeeze_base := 0.0
	for pen in board.pens:
		squeeze_base += SQUEEZE_POINTS * maxf(0.0, pen.limit - pen.area)
	var squeeze := _award(squeeze_base * pow(2.0, stacks("snug_reward")))
	var clean := 0
	if lives_lost == 0:
		clean = _add_points(roundi(stage_points * CLEAN_BONUS))
	var lives_gained := clampi(max_lives() - board.lives, 0, 1 + (1 if has("second_wind") else 0))
	lives = board.lives + lives_gained
	board.lives = lives  # the HUD behind the clear screen shows the board
	if not is_one_floe() and cards_between() and upgrade_due():
		pending_levels = 1
	_record_stage(true)
	return {
		"captures": capture_points,
		"combos": combo_points,
		"squeeze": squeeze,
		"clean": clean,
		"total": stage_points,
		"lives_gained": lives_gained,
		"upgrade": pending_levels > 0,
	}


## Whether clearing this stage earns a pick: every UPGRADE_EVERY stages.
func upgrade_due() -> bool:
	return stage % UPGRADE_EVERY == 0


## Records a stage lost to running out of lives.
func fail_stage() -> void:
	lives = 0
	_record_stage(false)


func _record_stage(cleared: bool) -> void:
	history.append({
		"stage": stage,
		"cleared": cleared,
		"time": snappedf(board.time, 0.01),
		"walls": board.walls_started,
		"lives_lost": lives_lost,
		"points": stage_points,
		"upgrades": upgrades.keys(),
		"shape": board.grid.shape,
		"route": route,
		"boss": boss(),
		"mutators": mutators().duplicate(),
	})


## A summary of the run so far, for the local run log and the balance report.
func summary(victory: bool) -> Dictionary:
	return {
		"seed": run_seed,
		"difficulty": difficulty,
		"ascension": ascension,
		"leader": leader,
		"mode": mode,
		"week": week,
		"mutators": run_mutators.duplicate(),
		"puzzle": puzzle,
		"stage": stage,
		"victory": victory,
		"endless": endless,
		"score": score,
		"level": level,
		"upgrades": upgrades.duplicate(),
		"stages": history.duplicate(),
		"fish": fish,
	}


## On to the next stage.
func advance() -> void:
	stage += 1
	route = 0


# --- The upgrade pick ---------------------------------------------------------------------------

## Cards on each pick.
func offer_size() -> int:
	return OFFER_SIZE


## Deals the pick's cards (none once the pool is empty: then the pick is spent).
func open_offer() -> void:
	offer = Upgrades.roll(rng, upgrades, offer_size(), excluded(), stage)
	if offer.is_empty():
		pending_levels = 0


## Takes one of the cards: the pick is spent, and the others go.
func pick(index: int) -> String:
	if index < 0 or index >= offer.size():
		return ""
	var id := offer[index]
	_take(id)
	level += 1
	pending_levels = 0
	offer.clear()
	return id


## Adds one stack of an upgrade: a new active replaces the oldest when the slots are full, an
## evolution replaces its ingredients, and Spare gives its mitten at once.
func _take(id: String) -> void:
	if Upgrades.is_active(id) and not has(id):
		var held := actives()
		while held.size() >= active_slots():
			upgrades.erase(held.pop_front())  # the slots are full: the new one replaces the oldest
	var needs: Dictionary = Upgrades.find(id).get("needs", {})
	for need in needs:
		upgrades.erase(need)  # an evolution replaces its ingredients
	upgrades[id] = stacks(id) + 1
	if id == "spare":
		lives += 1
		if board:
			board.lives = lives  # shown in the HUD until the next stage starts


# --- Saving between stages -----------------------------------------------------------------------

## Everything a run needs to go on from between two stages (the clear or the pick): no board,
## which the next stage builds anew. The random number generator's state is kept, so the next
## offer and floe are what they would have been.
func to_save() -> Dictionary:
	return {
		"version": SAVE_VERSION, "seed": run_seed, "rng_state": rng.state, "difficulty": difficulty,
		"ascension": ascension, "mode": mode, "leader": leader, "locked": locked.duplicate(),
		"locked_kinds": locked_kinds.duplicate(), "locked_shapes": locked_shapes.duplicate(),
		"stage": stage, "lives": lives, "score": score, "level": level,
		"pending_levels": pending_levels, "upgrades": _upgrade_pairs(), "offer": offer.duplicate(),
		"endless": endless, "shape_override": shape_override, "pools_override": pools_override,
		"history": history.duplicate(true), "route": route, "fish": fish, "paid": paid.duplicate(),
		"run_mutators": run_mutators.duplicate(), "week": week,
	}


## The upgrades held as [id, stacks] pairs in the order they were taken (a save file sorts a
## dictionary's keys, and the order says which active is Q and which E).
func _upgrade_pairs() -> Array:
	var pairs := []
	for id in upgrades:
		pairs.append([id, upgrades[id]])
	return pairs


## A run from to_save(), or null if it isn't one this version can go on with.
static func from_save(data: Dictionary) -> Run:
	if int(data.get("version", 0)) != SAVE_VERSION or not data.has("seed") or not data.has("rng_state"):
		return null
	var run := Run.new(int(data["seed"]), str(data.get("difficulty", "normal")), str(data.get("mode", "standard")))
	run.ascension = clampi(int(data.get("ascension", 0)), 0, LADDER.size()) if run.difficulty == "expedition" else 0
	run.rng.state = int(data["rng_state"])
	run.leader = str(data.get("leader", Leaders.CREW)) if not Leaders.find(str(data.get("leader", ""))).is_empty() else Leaders.CREW
	run.locked.assign(data.get("locked", []))
	run.locked_kinds.assign(data.get("locked_kinds", []))
	run.locked_shapes.assign(data.get("locked_shapes", []))
	run.stage = maxi(1, int(data.get("stage", 1)))
	run.lives = int(data.get("lives", run.lives))
	run.score = int(data.get("score", 0))
	run.level = maxi(1, int(data.get("level", 1)))
	run.pending_levels = clampi(int(data.get("pending_levels", 0)), 0, 1)
	run.upgrades = {}
	for pair in data.get("upgrades", []):
		if pair is Array and pair.size() == 2 and not Upgrades.find(str(pair[0])).is_empty():
			run.upgrades[str(pair[0])] = int(pair[1])
	run.offer.assign(data.get("offer", []))
	run.endless = bool(data.get("endless", false))
	run.shape_override = str(data.get("shape_override", ""))
	run.pools_override = int(data.get("pools_override", -1))
	run.history.assign(data.get("history", []))
	run.fish = int(data.get("fish", 0))
	var saved_paid: Variant = data.get("paid", {})
	run.paid = saved_paid.duplicate() if saved_paid is Dictionary else {}
	for id in data.get("run_mutators", []):
		if StageTable.MUTATORS.has(str(id)):
			run.run_mutators.append(str(id))
	run.week = str(data.get("week", ""))
	if run.is_one_floe():
		return null  # one-floe modes are never saved
	return run


## 12345 -> "12,345"
static func thousands(value: int) -> String:
	var digits := str(absi(value))
	var result := ""
	while digits.length() > 3:
		result = "," + digits.substr(digits.length() - 3) + result
		digits = digits.substr(0, digits.length() - 3)
	return ("-" if value < 0 else "") + digits + result


## 0.2 -> "20%", 0.055 -> "5.5%"
static func percent(fraction: float) -> String:
	var text := String.num(fraction * 100.0, 1)
	return text.trim_suffix(".0") + "%"
