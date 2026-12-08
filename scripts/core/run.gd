class_name Run
extends RefCounted
## One run from stage 1 to victory or game over: lives, score, XP, level-ups and upgrades.
## Builds each stage's Board with the upgrades applied and scores the Board's events.
##
## Flow: start_stage() -> feed every board event to handle_event() -> when the board clears,
## finish_stage() -> while pending_levels > 0: open_offer(), then reroll() or pick() ->
## advance() -> start_stage() ...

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

## How hard the run is. limit and speed scale the stage table's huddle limit and creature speed;
## lives is how many mittens the run starts with and cap how many a clear tops up to.
const DIFFICULTIES := {
	"relaxed": {"label": "Relaxed", "limit": 1.4, "speed": 0.85, "lives": 5, "cap": 7},
	"normal": {"label": "Normal", "limit": 1.0, "speed": 1.0, "lives": 3, "cap": 5},
	"expedition": {"label": "Expedition", "limit": 0.9, "speed": 1.08, "lives": 2, "cap": 5},
}
const DIFFICULTY_ORDER: Array[String] = ["relaxed", "normal", "expedition"]
## standard: a run as chosen. daily: today's shared seed, at Normal. zen: no mitten is ever
## lost (no best score). seeded: a seed the player typed in.
const MODES: Array[String] = ["standard", "daily", "zen", "seeded"]

var rng := RandomNumberGenerator.new()
var run_seed: int
var difficulty := "normal"
var mode := "standard"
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

# This stage so far.
var stage_points := 0
var capture_points := 0
var combo_points := 0
var lives_lost := 0
## The most spaces one wall packed this stage, and the walls a ball knocked a half of.
var best_regions := 0
var _knocked := {}


## For `dev -Balance --tune`: difficulty numbers (limit, speed, lives, cap) every run uses
## instead of its difficulty's own. Empty in the game.
static var tuning_override := {}
## For `dev -Balance --no-terrain`: "igloos", "holes" or "all" leaves those out of every stage.
static var no_terrain := ""


func _init(seed_value: int, run_difficulty := "normal", run_mode := "standard") -> void:
	run_seed = seed_value
	rng.seed = seed_value
	difficulty = run_difficulty if DIFFICULTIES.has(run_difficulty) else "normal"
	mode = run_mode if MODES.has(run_mode) else "standard"
	lives = start_lives()


## The difficulty's numbers (DIFFICULTIES), with any of them replaced by tuning_override.
func tuning() -> Dictionary:
	return DIFFICULTIES[difficulty].merged(tuning_override, true)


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


func stage_multiplier() -> float:
	return 1.0 + STAGE_MULTIPLIER_STEP * stage


func point_multiplier() -> float:
	return stage_multiplier() * (1.0 + 0.15 * stacks("greed"))


## Clearing a stage tops lives up to this many.
func max_lives() -> int:
	return tuning()["cap"] + stacks("spare")


func xp_multiplier() -> float:
	return 1.0 + 0.2 * stacks("study")


func xp_needed(for_level := -1) -> float:
	var at := level if for_level < 0 else for_level
	return XP_BASE * pow(XP_GROWTH, at - 1)


func pen_limit() -> float:
	return StageTable.stage(stage)["limit"] * tuning()["limit"] * pow(1.08, stacks("loose_fit"))


func ball_count() -> int:
	return StageTable.stage(stage)["balls"]


## The stage's ball speed, as a multiple of the base speed.
func ball_speed() -> float:
	return StageTable.stage(stage)["speed"] * tuning()["speed"]


func ball_kinds() -> Array:
	return StageTable.stage(stage)["kinds"]


## The stage's floe shape (a FloeShape id).
func floe_shape() -> String:
	return shape_override if shape_override != "" else StageTable.stage(stage)["shape"]


## How many meltwater pools the stage's floe has.
func pool_count() -> int:
	return pools_override if pools_override >= 0 else StageTable.stage(stage).get("pools", 0)


func active() -> String:
	return Upgrades.held_active(upgrades)


## Builds the board for the current stage with every upgrade applied.
func start_stage() -> Board:
	var plan := StageTable.stage(stage)
	var igloos: int = 0 if no_terrain in ["igloos", "all"] else plan.get("igloos", 0)
	var holes: int = 0 if no_terrain in ["holes", "all"] else plan.get("holes", 0)
	var grid := Grid.new(Grid.DEFAULT_WIDTH, Grid.DEFAULT_HEIGHT, floe_shape(), pool_count(), run_seed * 31 + stage, igloos, holes)
	board = Board.new(pen_limit(), lives, grid)
	board.wall_speed = Board.WALL_SPEED * pow(1.2, stacks("quick_build"))
	board.max_walls = 2 if has("twin_crews") else 1
	if has("twin_crews"):
		board.wall_speed *= 1.5
	board.last_stretch = 5.0 if has("last_stretch") else 0.0
	board.stun_time = 1.0 if has("stun") else 0.0
	board.close_calls = 1 if has("close_call") else 0
	board.auto_lock = 0.35 if has("auto_lock") else 0.0
	board.shield_hits = 2 if has("hardened_tip") else 0
	board.crossbeam = has("crossbeam")
	board.head_start = 2.0 * stacks("long_handles")
	board.infinite_lives = is_zen()
	board.active = active()
	if board.active != "":
		board.active_cost = Upgrades.find(board.active)["cost"]
		board.active_charge = board.active_cost  # every stage starts with it ready
	var speed := Ball.DEFAULT_SPEED * ball_speed() * pow(0.92, stacks("thick_air"))
	var radius := Ball.DEFAULT_RADIUS * pow(0.9, stacks("shrink"))
	board.spawn_balls(ball_count(), rng, speed, radius, ball_kinds())
	board.take_events()
	stage_points = 0
	capture_points = 0
	combo_points = 0
	lives_lost = 0
	best_regions = 0
	_knocked.clear()
	goal = StageGoals.roll(run_seed, stage, ball_count())
	return board


func handle_event(event: Dictionary) -> void:
	match event["type"]:
		"wall_finished":
			best_regions = maxi(best_regions, event["regions"])
			var knocked: bool = _knocked.has(event["wall_id"])
			_knocked.erase(event["wall_id"])
			if event.get("solid", 1) > 0 and not knocked:
				streak += 1
			_score_wall(event["cells"], event["regions"])
		"half_broken":
			_knocked[event["wall_id"]] = true
			streak = 0
			if event["costs_life"]:
				lives_lost += 1
				if has("insurance"):
					bonus_rerolls += 1
					if lives_lost == 1:
						pending_levels += 1  # the stage's first: a bonus pick at the clear
		"half_shielded":
			_knocked[event["wall_id"]] = true
			streak = 0
	if board:
		lives = board.lives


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
	})


## A summary of the run so far, for the local run log and the balance report.
func summary(victory: bool) -> Dictionary:
	return {
		"seed": run_seed,
		"difficulty": difficulty,
		"mode": mode,
		"goals_met": goals_met,
		"stage": stage,
		"victory": victory,
		"endless": endless,
		"score": score,
		"level": level,
		"upgrades": upgrades.duplicate(),
		"stages": history.duplicate(),
	}


func advance() -> void:
	stage += 1


func rerolls_per_offer() -> int:
	return BASE_REROLLS + stacks("reroll")


func open_offer() -> void:
	rerolls_left = rerolls_per_offer() + bonus_rerolls
	bonus_rerolls = 0
	offer = Upgrades.roll(rng, upgrades, OFFER_SIZE, banished)


func reroll() -> bool:
	if rerolls_left <= 0:
		return false
	rerolls_left -= 1
	offer = Upgrades.roll(rng, upgrades, OFFER_SIZE, banished)
	return true


## Banishes an offered upgrade from the run's pool and deals another card in its place (none if
## the pool has run dry). Returns false if no banishes are left.
func banish(index: int) -> bool:
	if banishes_left <= 0 or index < 0 or index >= offer.size():
		return false
	banishes_left -= 1
	banished.append(offer[index])
	var replacement := Upgrades.roll(rng, upgrades, 1, banished + Array(offer))
	if replacement.is_empty():
		offer.remove_at(index)
	else:
		offer[index] = replacement[0]
	return true


func pick(index: int) -> String:
	if index < 0 or index >= offer.size():
		return ""
	var id := offer[index]
	if Upgrades.is_active(id):
		var held := active()
		if held != "" and held != id:
			upgrades.erase(held)  # one active slot: the new one replaces it
	upgrades[id] = stacks(id) + 1

	if id == "spare":
		lives += 1
		if board:
			board.lives = lives  # shown in the HUD until the next stage starts
	pending_levels = maxi(0, pending_levels - 1)
	offer.clear()
	return id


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
