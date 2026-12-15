class_name Replay
extends RefCounted
## Replays and ghosts (Phase 7). A replay is a run's stages, each kept as where it started (the
## run as Run.to_save() had it, just before Run.start_stage()) and the inputs the board logged
## while it was played (Board.inputs: each wall, active and shy-penguin pointer move, keyed to the
## board step it came before). Playing one back builds each stage again from its start and feeds
## its inputs to the board at the same steps (Player): the same seed and the same inputs play the
## same stage, step for step.
##
## A replay also keeps each stage's walls as they set (the cells of each half, and the step), which
## is all a ghost needs: a Daily Floe run shows the walls of the day's best run faintly, as they
## went up (ghost_walls).
##
## The last finished run's replay is kept in last_path, the day's best Daily Floe in ghost_path (tests and
## the screenshot tour point them elsewhere).
## Both are binary (var_to_bytes), so every number comes back to the last bit.

const VERSION := 1
static var last_path := "user://replay_last.bin"
static var ghost_path := "user://ghost_daily.bin"

## The run's seed, mode, date (for the Daily Floe's ghost: Run.today()), final score and result.
var run_seed := 0
var mode := ""
var date := ""
var score := 0
var victory := false
## One per stage played, in order: {stage, route, start (Run.to_save()), inputs, walls
## ([step, PackedVector2Array of cells] per half that set), steps, result ("cleared", "game_over"
## or "left")}.
var stages: Array[Dictionary] = []


## Starts recording a run.
static func for_run(run: Run) -> Replay:
	var replay := Replay.new()
	replay.run_seed = run.run_seed
	replay.mode = run.mode
	replay.date = Run.today() if run.mode == "daily" else ""
	return replay


## Whether a run can be replayed: one whose stages can be saved and built again (Run.from_save),
## so not a puzzle, an editor floe or versus.
static func can_record(run: Run) -> bool:
	return run != null and not run.is_one_floe()


## A new stage is about to start: call before Run.start_stage(), then record(board) on its board.
func begin_stage(run: Run) -> void:
	stages.append({"stage": run.stage, "route": run.route, "start": run.to_save(), "inputs": [],
		"walls": [], "steps": 0, "result": "left"})


## Turns the board's input log on, for the stage begun last.
static func record(board: Board) -> void:
	board.recording = true
	board.inputs = []


## A board event during the stage begun last: a half that set is kept for the ghost.
func note_event(event: Dictionary, board: Board) -> void:
	if stages.is_empty() or event["type"] != "half_completed":
		return
	var cells: PackedVector2Array = event["cells"]
	if not cells.is_empty():
		stages[-1]["walls"].append([board.steps, cells])


## The stage begun last is over (or left): keep its inputs and how it ended.
func end_stage(board: Board) -> void:
	if stages.is_empty() or board == null:
		return
	var current: Dictionary = stages[-1]
	current["inputs"] = board.inputs.duplicate()
	current["steps"] = board.steps
	match board.state:
		Board.State.CLEARED: current["result"] = "cleared"
		Board.State.GAME_OVER: current["result"] = "game_over"
		_: current["result"] = "left"


## The run is over: its score and whether it won.
func finish(run: Run, won: bool) -> void:
	score = run.score
	victory = won


## Whether there's anything to watch: a stage with an input or more.
func is_empty() -> bool:
	for stage_record in stages:
		if not (stage_record["inputs"] as Array).is_empty():
			return false
	return true


# --- Playing back --------------------------------------------------------------------------------

## Plays a stage's inputs into its board: call feed() before each board.step(), and stop stepping
## once done() (the stage has played as far as it was played; -1 steps: never).
class Player extends RefCounted:
	var inputs: Array = []
	var until := -1
	var _next := 0

	func _init(stage_inputs: Array, stage_steps := -1) -> void:
		inputs = stage_inputs
		until = stage_steps

	## Gives the board every input logged for the step it's about to take.
	func feed(board: Board) -> void:
		while _next < inputs.size() and int(inputs[_next][1]) <= board.steps:
			Replay.apply(board, inputs[_next])
			_next += 1

	func done(board: Board) -> bool:
		return until >= 0 and board.steps >= until


## One logged input, given to the board as the player gave it.
static func apply(board: Board, input: Array) -> void:
	match str(input[0]):
		"wall":
			board.start_wall(Vector2i(int(input[2]), int(input[3])), bool(input[4]), bool(input[5]), int(input[6]), int(input[7]))
		"active":
			board.use_active(Vector2(float(input[2]), float(input[3])), int(input[4]), bool(input[5]))
		"cursor":
			board.cursor = Vector2(float(input[2]), float(input[3]))


## The run as a stage of this replay started, and its board, ready to play back: [run, board].
## Empty if the stage can't be built again (a save from another version).
func build_stage(index: int) -> Array:
	if index < 0 or index >= stages.size():
		return []
	var run := Run.from_save(stages[index]["start"])
	if run == null:
		return []
	return [run, run.start_stage()]


# --- Ghosts --------------------------------------------------------------------------------------

## The walls a ghost run had set by `step` on its record of `stage` (taken by `route`): each half's
## cells. Empty if the ghost never played that floe.
func ghost_walls(stage: int, route: int, step: int) -> Array[PackedVector2Array]:
	var found: Array[PackedVector2Array] = []
	for stage_record in stages:
		if int(stage_record["stage"]) != stage or int(stage_record["route"]) != route:
			continue
		for wall in stage_record["walls"]:
			if int(wall[0]) <= step:
				found.append(wall[1])
		break
	return found


## Whether this replay's ghost belongs to the Daily Floe of `day` (Run.today()).
func is_ghost_for(day: String) -> bool:
	return mode == "daily" and date == day and not stages.is_empty()


# --- Keeping ----------------------------------------------------------------------------------------

func to_dict() -> Dictionary:
	return {"version": VERSION, "seed": run_seed, "mode": mode, "date": date, "score": score,
		"victory": victory, "stages": stages.duplicate(true)}


## A replay from to_dict(), or null for anything else (another version, a damaged file).
static func from_dict(data: Variant) -> Replay:
	if not data is Dictionary or int(data.get("version", 0)) != VERSION or not data.get("stages") is Array:
		return null
	var replay := Replay.new()
	replay.run_seed = int(data.get("seed", 0))
	replay.mode = str(data.get("mode", ""))
	replay.date = str(data.get("date", ""))
	replay.score = int(data.get("score", 0))
	replay.victory = bool(data.get("victory", false))
	for stage_record: Variant in data["stages"]:
		if not stage_record is Dictionary or not stage_record.has_all(["stage", "start", "inputs", "walls"]):
			return null
		replay.stages.append(stage_record)
	return replay


## Writes the replay to `path`. Returns whether it was written.
func store(path: String) -> bool:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_var(to_dict())
	return true


## The replay kept at `path`, or null.
static func load_from(path: String) -> Replay:
	if not FileAccess.file_exists(path):
		return null
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return null
	return from_dict(file.get_var())
