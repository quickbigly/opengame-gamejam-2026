class_name Run
extends RefCounted
## One run from stage 1 to victory or game over: lives, score, XP, level-ups and upgrades.
## Builds each stage's Board with the upgrades applied and scores the Board's events.
##
## Flow: start_stage() -> feed every board event to handle_event() -> when the board clears,
## finish_stage() -> if event_due(): open_event(), then trade(), gamble(), consult_elder() or
## close_event() -> while pending_levels > 0: open_offer(), then reroll() or pick() ->
## routes() to choose the next floe -> advance(route) -> start_stage() ...
##
## The stage's plan (StageTable.variants for the stage and the route taken) says what is on the
## floe, its mutators and its boss; plan() is what every rule here reads.

const START_LIVES := 3
## Clearing a stage gives lives up to this many (plus one per Spare).
const MAX_LIVES := 5
const CELL_POINTS := 10
const SQUEEZE_POINTS := 25
const CLEAN_BONUS := 0.25
const STAGE_MULTIPLIER_STEP := 0.15
## Level n needs XP_BASE Ã— XP_GROWTH^(nâˆ’1) XP. The design doc's 800 Ã— 1.3 levelled up about
## five times on stage 1 alone; this gives roughly one level per stage. Tuned in M3.
const XP_BASE := 5000.0
const XP_GROWTH := 1.35
const BASE_REROLLS := 1
const OFFER_SIZE := 3
## Upgrades a run may banish from its pool.
const BANISHES := 2
## Mitten Insurance: experience paid for each mitten lost.
## Hot Streak: extra capture points per wall in the streak, up to STREAK_MAX times.
const STREAK_STEP := 0.2
const STREAK_MAX := 2.0
## A met stage goal pays this share of the current level's experience. (A whole bonus pick, the
## first idea, lifted the average bot's Normal wins by 10 points, and half a level by 8.)
const GOAL_XP_SHARE := 0.25
## Close Shave: points (before the stage and Fish Tax multipliers) for each near miss.
const CLOSE_SHAVE_POINTS := 600
## Bounty: the named wall's capture points are multiplied by BOUNTY_TIMES (at least as if it took
## BOUNTY_FLOOR cells). Tripled, at 30, measured +0.2 stages.
const BOUNTY_FLOOR := 40
const BOUNTY_TIMES := 5
## A fish pile caught pays this share of the current level's experience (and an active charge).
const FISH_XP_SHARE := 0.1
## Events between stages, after every EVENT_EVERY clears (never after the last stage): a trading
## post (an upgrade for fish caught), a gamble (a mitten for an Epic upgrade) or an elder (give up
## an upgrade for a level's experience). The trading post's prices in fish, by rarity.
const EVENT_EVERY := 3
const EVENTS: Array[String] = ["trader", "gamble", "elder"]
const TRADER_CARDS := 3
const FISH_PRICES := [1, 2, 3, 1, 3]
## The kinds of wall Bounty names: id -> text.
const BOUNTIES := {
	"triple": "A wall that packs 3 spaces",
	"long": "A wall 24 cells long or more",
	"lock": "A wall that huddles a creature",
	"big": "A wall that packs 120 cells or more",
}

## How hard the run is. Relaxed is the casual one: no cards between stages (cards_between()).
## limit and speed scale the stage table's huddle limit and creature speed;
## lives is how many mittens the run starts with and cap how many a clear tops up to; room
## (Board.room_cap, 0 for none) caps a huddle holding every creature at that share of the floe, so
## a generous limit never makes a stage that starts won.
const DIFFICULTIES := {
	"relaxed": {"label": "Relaxed", "limit": 3.0, "speed": 0.8, "lives": 5, "cap": 7, "room": 0.9},
	"normal": {"label": "Normal", "limit": 1.0, "speed": 1.0, "lives": 3, "cap": 5, "room": 0.0},
	"expedition": {"label": "Expedition", "limit": 0.9, "speed": 1.08, "lives": 2, "cap": 5, "room": 0.0},
}
const DIFFICULTY_ORDER: Array[String] = ["relaxed", "normal", "expedition"]
## standard: a run as chosen. daily: today's shared seed, at Normal. zen: no mitten is ever
## lost (no best score). seeded: a seed the player typed in. weekly: the ISO week's shared seed
## with its two mutators on every floe, at Normal. coop: a run for two crews on one board (one on
## the mouse, one on the keys). puzzle: one hand-made floe (Puzzles), no upgrades, scored in
## walls against its par. custom: a floe from the editor (FloeLayout), played the same way.
## versus: hot-seat versus on one floe (Versus), no upgrades and no mittens lost.
const MODES: Array[String] = ["standard", "daily", "zen", "seeded", "weekly", "coop", "puzzle", "custom", "versus"]
## Modes that play one floe and stop: no upgrades, events or routes, and no best score or progress.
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
	"One fewer reroll on every pick.",
]
const LADDER_LIMIT := 0.85
const LADDER_SPEED := 1.12
## Mittens Expedition +2 takes off the most a run can hold.
const LADDER_CAP := 2
## Meltwater pools Expedition +3 adds to every floe.
const LADDER_POOLS := 2
## A run saved between stages (to_save) carries this; a save from another version is dropped.
const SAVE_VERSION := 1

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
var level := 1
## XP toward the next level.
var xp := 0.0
var pending_levels := 0
## {upgrade id: stacks}
var upgrades := {}
var board: Board
var offer: Array[String] = []
var rerolls_left := 0
## Set once the player keeps going after the last stage.
var endless := false
## For testing (main.gd's --shape): every stage uses this floe shape instead of its own.
var shape_override := ""
## For testing (main.gd's --pools): every stage has this many meltwater pools, if 0 or more.
var pools_override := -1
## One entry per stage played: {stage, cleared, time, walls, lives_lost, points, upgrades}.
var history: Array[Dictionary] = []
## The route taken to this stage (0: the table's floe, 1: the harder one; StageTable.variants).
var route := 0
## Fish piles caught this run, not yet spent at a trading post.
var fish := 0
## The event open between stages ("" for none, else one of EVENTS), what it offers (the trading
## post's upgrades, or the gamble's one), and every event so far: {stage, kind, took}.
var event := ""
var event_offer: Array[String] = []
var events: Array[Dictionary] = []
## Upgrade ids banished from this run's pool, and banishes left.
var banished: Array[String] = []
var banishes_left := BANISHES
## Hot Streak: walls in a row that nothing knocked down (kept across stages).
var streak := 0
## Mitten Insurance: extra rerolls waiting for the next pick.
var bonus_rerolls := 0
## This stage's optional goal (StageGoals), or {}; and how many goals the run has met.
var goal := {}
var goals_met := 0
## Bounty: this stage's named kind of wall (a BOUNTIES id, or ""), and whether one was built.
var bounty := ""
var bounty_paid := false
## For the field: whether the last finished wall paid the bounty.
var last_bounty := false
## What Progress has already paid for this run ({} until it first ends): {notes, goals, won}. A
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
## The most spaces one wall packed this stage, and the walls a ball knocked a half of.
var best_regions := 0
var _knocked := {}
## Walls (by id) that locked a pen this stage, for Bounty.
var _locked_by := {}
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
	if id == "scout":
		banishes_left += Leaders.SCOUT_BANISHES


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


## Whether the run stops between stages for cards: upgrade picks, events and the route choice.
## Relaxed is the casual difficulty and goes straight on from a clear to the next stage.
func cards_between() -> bool:
	return difficulty != "relaxed"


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


## The stage's plan as played: its variant for the route taken (StageTable.variants), with the
## run's own mutators; or a hand-made floe's (FloeLayout.plan).
func plan() -> Dictionary:
	if layout:
		return layout.plan()
	if _plan_key != [stage, route]:
		var options := StageTable.variants(stage, run_seed, _locks())
		_plan = _with_run_mutators(options[clampi(route, 0, options.size() - 1)])
		_plan_key = [stage, route]
	return _plan


## The routes to the next stage, to choose between before advance().
func routes() -> Array[Dictionary]:
	var options := StageTable.variants(stage + 1, run_seed, _locks())
	for i in options.size():
		options[i] = _with_run_mutators(options[i])
	return options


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


## Upgrades no offer may hold: those banished this run, and those the unlock tree still locks.
func excluded() -> Array:
	return banished + locked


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
		* (Leaders.QUARTERMASTER_POINTS if has_leader("quartermaster") else 1.0)


## Clearing a stage tops lives up to this many.
func max_lives() -> int:
	return tuning()["cap"] + stacks("spare")


func xp_multiplier() -> float:
	return (1.0 + 0.2 * stacks("study")) * (StageTable.FRENZY_XP if has_mutator("frenzy") else 1.0)


func xp_needed(for_level := -1) -> float:
	var at := level if for_level < 0 else for_level
	return XP_BASE * pow(XP_GROWTH, at - 1)


func pen_limit() -> float:
	return plan()["limit"] * tuning()["limit"] * pow(1.08, stacks("loose_fit")) * (1.3 if has("heavy_shovels") else 1.0) \
		* (Leaders.DIGGER_LIMIT if has_leader("digger") else 1.0) * (Versus.LIMIT_SCALE if versus else 1.0)


func ball_count() -> int:
	return plan()["balls"]


## The stage's ball speed, as a multiple of the base speed.
func ball_speed() -> float:
	return plan()["speed"] * tuning()["speed"] * (1.1 if has("blizzard_contract") else 1.0) * (StageTable.FRENZY_SPEED if has_mutator("frenzy") else 1.0)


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
	if mode == "coop":
		board.crews = 2
	board.hazard_seed = hash([run_seed, stage, "hazards"])
	board.wall_speed = Board.WALL_SPEED * pow(1.2, stacks("quick_build"))
	board.max_walls = 2 if has("twin_crews") else 1
	if has("twin_crews"):
		board.wall_speed *= 1.5
	if has("heavy_shovels"):
		board.wall_speed *= 0.85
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
	_knocked.clear()
	_locked_by.clear()
	goal = {} if is_one_floe() else StageGoals.roll(run_seed, stage, ball_count())
	bounty = roll_bounty(run_seed, stage) if has("bounty") else ""
	bounty_paid = false
	last_bounty = false
	return board


## The kind of wall Bounty names for a stage, from the run's seed and the stage (never the run's
## own random numbers).
static func roll_bounty(seed_value: int, stage_number: int) -> String:
	var picker := RandomNumberGenerator.new()
	picker.seed = hash([seed_value, stage_number, "bounty"])
	var ids := BOUNTIES.keys()
	return ids[picker.randi_range(0, ids.size() - 1)]


## Whether a finished wall is the kind Bounty names.
func _is_bounty(event: Dictionary) -> bool:
	match bounty:
		"triple":
			return event["regions"] >= 3
		"long":
			return event.get("length", 0) >= 24
		"lock":
			return _locked_by.has(event["wall_id"])
		"big":
			return event["cells"] >= 120
	return false


func handle_event(event: Dictionary) -> void:
	if versus:
		versus.handle_event(event, board)
	match event["type"]:
		"wall_finished":
			best_regions = maxi(best_regions, event["regions"])
			var knocked: bool = _knocked.has(event["wall_id"])
			_knocked.erase(event["wall_id"])
			if event.get("solid", 1) > 0 and not knocked:
				streak += 1
			_score_wall(event["cells"], event["regions"])
			last_bounty = false
			if bounty != "" and not bounty_paid and not event.get("block", false) and event.get("solid", 1) > 0 and _is_bounty(event):
				bounty_paid = true
				last_bounty = true
				capture_points += _award(maxi(event["cells"], BOUNTY_FLOOR) * CELL_POINTS * (BOUNTY_TIMES - 1))
		"pen_locked":
			if event.get("wall_id", -1) >= 0:
				_locked_by[event["wall_id"]] = true
		"near_miss":
			if has("close_shave"):
				_award(CLOSE_SHAVE_POINTS)
		"fish_caught":
			fish += event["piles"] * (Leaders.ANGLER_FISH if has_leader("angler") else 1)
			_gain_xp(xp_needed() * FISH_XP_SHARE * event["piles"])
		"tether_snapped":
			if event["costs_life"]:
				_lost_life()
		"half_broken":
			_knocked[event["wall_id"]] = true
			streak = 0
			if event["costs_life"]:
				_lost_life()
		"half_shielded":
			_knocked[event["wall_id"]] = true
			streak = 0
	if board:
		lives = board.lives


## A mitten lost (a broken wall, a snapped tether), and what Mitten Insurance pays for it.
func _lost_life() -> void:
	lives_lost += 1
	if has("insurance"):
		bonus_rerolls += 1
		if lives_lost == 1:
			pending_levels += 1  # the stage's first: a bonus pick at the clear


## Hot Streak's bonus on this wall's capture points: +10% for each wall in the streak before it.
func streak_multiplier() -> float:
	return minf(1.0 + STREAK_STEP * maxi(0, streak - 1), STREAK_MAX) if has("streak") else 1.0


func combo_multiplier(regions: int) -> int:
	if regions < 2:
		return 1
	return regions + (1 if has("chain") else 0)


func _score_wall(cells: int, regions: int) -> void:
	if cells <= 0:
		return
	var plain := _award(cells * CELL_POINTS * streak_multiplier())
	capture_points += plain
	var multiplier := combo_multiplier(regions)
	if multiplier > 1:
		combo_points += _award(cells * CELL_POINTS * (multiplier - 1))


## Adds base points with the stage and Greed multipliers, plus the XP they earn.
func _award(base: float) -> int:
	return _add_points(roundi(base * point_multiplier()))


func _add_points(points: int) -> int:
	score += points
	stage_points += points
	_gain_xp(points * xp_multiplier())
	return points


## Adds experience on its own (no points), levelling up as often as it fills the bar.
func _gain_xp(amount: float) -> void:
	xp += amount
	while xp >= xp_needed():
		xp -= xp_needed()
		level += 1
		pending_levels += 1


## Scores the clear and grants the clear's lives. Returns the stage's breakdown.
func finish_stage() -> Dictionary:
	var squeeze_base := 0.0
	for pen in board.pens:
		squeeze_base += SQUEEZE_POINTS * maxf(0.0, pen.limit - pen.area)
	var squeeze := _award(squeeze_base * pow(2.0, stacks("snug_reward")))
	if has("overflow"):
		_gain_xp(squeeze * xp_multiplier())
	var clean := 0
	if lives_lost == 0:
		clean = _add_points(roundi(stage_points * CLEAN_BONUS))
	var lives_gained := clampi(max_lives() - board.lives, 0, 1 + (1 if has("second_wind") else 0))
	lives = board.lives + lives_gained
	board.lives = lives  # the HUD behind the clear screen shows the board
	var goal_done := goal_met()
	if goal_done:
		goals_met += 1
		_gain_xp(xp_needed() * GOAL_XP_SHARE)
	var route_pick: bool = plan().get("reward", "") == "pick"
	if route_pick:
		pending_levels += 1  # the harder route's reward
	_record_stage(true)
	return {
		"captures": capture_points,
		"combos": combo_points,
		"squeeze": squeeze,
		"clean": clean,
		"total": stage_points,
		"lives_gained": lives_gained,
		"goal": goal.get("text", ""),
		"goal_met": goal_done,
		"route_pick": route_pick,
	}


## The goal as play stands: "none", "open" (still to win or lose), "met" or "failed". A huddle's
## snugness is only judged at the clear, so that goal stays open until then.
func goal_state() -> String:
	if goal.is_empty() or board == null:
		return "none"
	match goal["id"]:
		"few_walls":
			return "failed" if board.walls_started > goal["target"] else "open"
		"no_loss":
			return "failed" if lives_lost > 0 else "open"
		"combo":
			return "met" if best_regions >= 2 else "open"
	return "open"


## Whether this stage's goal has been met, as things stand.
func goal_met() -> bool:
	if goal.is_empty() or board == null:
		return false
	return StageGoals.met(goal, board.walls_started, lives_lost, best_regions, board.pens)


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
		"goal": goal.get("id", ""),
		"goal_met": cleared and goal_met(),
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
		"goals_met": goals_met,
		"stage": stage,
		"victory": victory,
		"endless": endless,
		"score": score,
		"level": level,
		"upgrades": upgrades.duplicate(),
		"stages": history.duplicate(),
		"events": events.duplicate(true),
		"fish": fish,
	}


## On to the next stage, by `route` (an index into routes()).
func advance(next_route := 0) -> void:
	stage += 1
	route = next_route


# --- Events between stages ----------------------------------------------------------------------

## Whether an event waits after this clear: every EVENT_EVERY stages, never after the last one, and
## once per stage.
func event_due() -> bool:
	if not cards_between() or stage % EVENT_EVERY != 0 or is_final_stage():
		return false
	for entry in events:
		if entry["stage"] == stage:
			return false
	return not available_events().is_empty()


## The events that make sense now: a gamble needs a mitten to spare and an Epic to win, an elder an
## upgrade to give up.
func available_events() -> Array[String]:
	var result: Array[String] = ["trader"]
	if lives >= 2 and not _gamble_prize().is_empty():
		result.append("gamble")
	if not upgrades.is_empty():
		result.append("elder")
	return result


## A random number source for this stage's event, from the run's seed (never `rng`, so the upgrade
## offers stay what they were).
func _event_rng(purpose: String) -> RandomNumberGenerator:
	var picker := RandomNumberGenerator.new()
	picker.seed = hash([run_seed, stage, "event", purpose])
	return picker


## Opens this stage's event: which one, and what it offers.
func open_event() -> void:
	var kinds := available_events()
	event = kinds[_event_rng("kind").randi_range(0, kinds.size() - 1)]
	event_offer.clear()
	match event:
		"trader":
			event_offer = Upgrades.roll(_event_rng("trader"), upgrades, TRADER_CARDS, excluded(), stage)
		"gamble":
			event_offer = [_gamble_prize()]
	events.append({"stage": stage, "kind": event, "took": ""})


## The Epic the gamble offers (never an evolution), or "".
func _gamble_prize() -> String:
	var epics: Array[String] = []
	for upgrade in Upgrades.available(upgrades, excluded(), stage):
		if upgrade["rarity"] == Upgrades.Rarity.EPIC and not upgrade.has("needs"):
			epics.append(upgrade["id"])
	if epics.is_empty():
		return ""
	return epics[_event_rng("gamble").randi_range(0, epics.size() - 1)]


## What an upgrade costs at the trading post, in fish.
static func fish_price(id: String) -> int:
	return FISH_PRICES[Upgrades.find(id)["rarity"]]


## Buys the trading post's card `index` with fish. False if there's no such card or too few fish.
func trade(index: int) -> bool:
	if event != "trader" or index < 0 or index >= event_offer.size():
		return false
	var id := event_offer[index]
	if fish < fish_price(id):
		return false
	fish -= fish_price(id)
	_take(id)
	_close_event(id)
	return true


## Takes the gamble: a mitten for its Epic. False if it isn't open or this is the last mitten.
func gamble() -> bool:
	if event != "gamble" or event_offer.is_empty() or lives < 2:
		return false
	lives -= 1
	if board:
		board.lives = lives
	var id := event_offer[0]
	_take(id)
	_close_event(id)
	return true


## Gives an upgrade (one stack) back to the elder, for a whole level's experience.
func consult_elder(id: String) -> bool:
	if event != "elder" or not has(id):
		return false
	upgrades[id] -= 1
	if upgrades[id] <= 0:
		upgrades.erase(id)
	var held := actives()
	while held.size() > active_slots():
		upgrades.erase(held.pop_front())  # gave up Second Pocket: the older active goes with it
	_gain_xp(xp_needed())
	_close_event(id)
	return true


## Leaves the event without taking anything.
func close_event() -> void:
	_close_event("")


func _close_event(took: String) -> void:
	if event == "":
		return
	events[events.size() - 1]["took"] = took
	event = ""
	event_offer.clear()


func rerolls_per_offer() -> int:
	return maxi(0, BASE_REROLLS + stacks("reroll") - (1 if ascension >= 5 else 0) - (1 if has_leader("angler") else 0))


## Cards on each pick: OFFER_SIZE, or Scout Wren's fewer.
func offer_size() -> int:
	return Leaders.SCOUT_OFFER if has_leader("scout") else OFFER_SIZE


func open_offer() -> void:
	rerolls_left = rerolls_per_offer() + bonus_rerolls
	bonus_rerolls = 0
	offer = Upgrades.roll(rng, upgrades, offer_size(), excluded(), stage)


func reroll() -> bool:
	if rerolls_left <= 0:
		return false
	rerolls_left -= 1
	offer = Upgrades.roll(rng, upgrades, offer_size(), excluded(), stage)
	return true


## Banishes an offered upgrade from the run's pool and deals another card in its place (none if
## the pool has run dry). Returns false if no banishes are left.
func banish(index: int) -> bool:
	if banishes_left <= 0 or index < 0 or index >= offer.size():
		return false
	banishes_left -= 1
	banished.append(offer[index])
	var replacement := Upgrades.roll(rng, upgrades, 1, excluded() + Array(offer), stage)
	if replacement.is_empty():
		offer.remove_at(index)
	else:
		offer[index] = replacement[0]
	return true


func pick(index: int) -> String:
	if index < 0 or index >= offer.size():
		return ""
	var id := offer[index]
	_take(id)
	pending_levels = maxi(0, pending_levels - 1)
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

## Everything a run needs to go on from between two stages (the clear, an event, the picks or the
## route): no board, which the next stage builds anew. The random number generator's state is
## kept, so the next offer, reroll and floe are what they would have been.
func to_save() -> Dictionary:
	return {
		"version": SAVE_VERSION, "seed": run_seed, "rng_state": rng.state, "difficulty": difficulty,
		"ascension": ascension, "mode": mode, "leader": leader, "locked": locked.duplicate(),
		"locked_kinds": locked_kinds.duplicate(), "locked_shapes": locked_shapes.duplicate(),
		"stage": stage, "lives": lives, "score": score, "level": level, "xp": xp,
		"pending_levels": pending_levels, "upgrades": _upgrade_pairs(), "offer": offer.duplicate(),
		"rerolls_left": rerolls_left, "endless": endless, "shape_override": shape_override,
		"pools_override": pools_override, "history": history.duplicate(true), "route": route, "fish": fish,
		"event": event, "event_offer": event_offer.duplicate(), "events": events.duplicate(true),
		"banished": banished.duplicate(), "banishes_left": banishes_left, "streak": streak,
		"bonus_rerolls": bonus_rerolls, "goals_met": goals_met, "paid": paid.duplicate(),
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
	run.xp = float(data.get("xp", 0.0))
	run.pending_levels = maxi(0, int(data.get("pending_levels", 0)))
	run.upgrades = {}
	for pair in data.get("upgrades", []):
		if pair is Array and pair.size() == 2 and not Upgrades.find(str(pair[0])).is_empty():
			run.upgrades[str(pair[0])] = int(pair[1])
	run.offer.assign(data.get("offer", []))
	run.rerolls_left = int(data.get("rerolls_left", 0))
	run.endless = bool(data.get("endless", false))
	run.shape_override = str(data.get("shape_override", ""))
	run.pools_override = int(data.get("pools_override", -1))
	run.history.assign(data.get("history", []))
	run.route = int(data.get("route", 0))
	run.fish = int(data.get("fish", 0))
	run.event = str(data.get("event", ""))
	run.event_offer.assign(data.get("event_offer", []))
	run.events.assign(data.get("events", []))
	run.banished.assign(data.get("banished", []))
	run.banishes_left = int(data.get("banishes_left", BANISHES))
	run.streak = int(data.get("streak", 0))
	run.bonus_rerolls = int(data.get("bonus_rerolls", 0))
	run.goals_met = int(data.get("goals_met", 0))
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
