extends Node
## Runs the game's flow: title -> stage intro -> play -> stage clear -> an event (every third
## clear) -> upgrade picks -> the route to the next floe -> its intro, ending in victory after the
## last stage (with the offer to go on into Endless) or game over. Bosses and Endless biomes bring
## their own music, and a biome its own look (Palette.biome). Play pauses with Esc or P, or when
## the window loses focus. Settings open from the title or the pause screen. Each finished run is
## appended to the run log, so real runs can be compared with the balance bot's
## (`dev -Balance --real`).
##
## Between runs (Progress, in the save): the bestiary fills as stages start and creatures huddle,
## a finished run pays field notes for the unlock tree and may unlock leaders, wardrobe items and
## the next rung of the difficulty ladder. A run is saved at every step between two stages (and
## as each stage starts, from its intro), so Continue on the title picks it up there; a stage
## left halfway starts again from its intro.
##
## More modes (Phase 5): the Weekly challenge (the ISO week's seed and two mutators), co-op (two
## crews on one board), puzzle floes (Puzzles: hand-made, scored in stars against a par), the
## floe editor (scenes/game/editor.gd, test-played as a custom floe) and hot-seat versus (Versus).
## Puzzle, custom and versus play one floe and end on its result: no upgrades, no best score, no
## progress, nothing saved mid-run. Puzzle stars and the editor's draft are kept in the save.
##
## Reach (Phase 7): every run that can be built again stage by stage (Replay.can_record) is
## recorded as it's played. The end screen's Watch replay plays the run back, stage by stage, from
## each stage's start and its logged inputs (Esc stops, F changes the speed); the last run's replay
## is kept in a file, as is the day's best Daily Floe, whose walls a later Daily Floe run shows
## faintly as a ghost.
##
## Command-line options (after --, e.g. `dev --seed=42 --stage=6`):
##   --seed=N    seed for the run
##   --stage=N   start the run at stage N (for testing; past the last stage is Endless)
##   --shape=ID  play every stage on this floe shape (for testing; a FloeShape id)
##   --route=N   take route N (0 or 1) to the starting stage (for testing)

enum Screen { TITLE, INTRO, PLAYING, PAUSED, ENDING, CLEAR, PICK, OVER, EVENT, ROUTE, EDITOR, REPLAY }

## The victory's view: the floe drawn large with its middle low on the screen, so the colony
## gathers under the end screen's buttons with the aurora above.
const VICTORY_VIEW := Rect2(-200, 280, 1680, 720)
## The save's [run] section: a run saved between stages (SaveFile).
const RUN_SECTION := "run"
## The save's puzzle stars ([puzzles]: id -> {stars, walls}) and the editor's floe ([editor] draft:
## a share code). The Weekly challenge's and co-op's bests are in [weekly] and [coop].
const PUZZLE_SECTION := "puzzles"
const EDITOR_SECTION := "editor"
## Written by `dev -Web` and `dev -WebTest` before exporting: the commit the build came from.
const BUILD_ID_PATH := "res://build_id.txt"
## Pause after the last pen locks or the last life goes, before the screen changes.
const END_DELAY := 1.2

var screen := Screen.TITLE
var run: Run

var _field: Node2D
var _screens: CanvasLayer
var _end_timer := 0.0
var _seed := 0
var _start_stage := 1
var _shape_override := ""
var _pools_override := -1
var _start_route := 0
## Best score and stage per difficulty, from standard runs: {difficulty: {score, stage}}. The
## Normal one lives in save.cfg's [best] section (as it always has), the others in
## [best_<difficulty>]. Today's Daily Floe best is in [daily], keyed by date.
var _bests := {}
var _daily_best := {}
## This week's best in the Weekly challenge {week, score}, and co-op's best {score, stage}.
var _weekly_best := {}
var _coop_best := {}
## Puzzle stars: Puzzles.id() -> {stars, walls} (the best clear).
var _puzzle_stars := {}
## The floe editor (scenes/game/editor.gd), and the floe it had open (a share code) when last left.
var _editor: Node2D
var _editor_draft := ""
var _tutorial: Tutorial
## Whether settings were opened from the pause screen (else from the title).
var _settings_from_pause := false
var _in_settings := false
var _build_id := "dev"
## Test builds with autoplay=<tier> only: the bot that advises the browser test (TestHooks).
var _advisor: Bot
## What carries over between runs (the bestiary, field notes, unlocks, the ladder, the wardrobe).
var _progress := Progress.new()
## The saved run, as the save's [run] section holds it ({} for none): {run, at, mode, seed}.
var _saved := {}
## Replays (Replay): the run being recorded, the last finished run's, today's best Daily Floe (the
## ghost), and while one is watched: it, the stage shown, the end screen to go back to (show_end's
## arguments) or "title", and the wait after each stage's end.
var _replay: Replay
var _last_replay: Replay
var _ghost: Replay
var _watching: Replay
var _watch_index := -1
var _watch_return: Variant = "title"
var _end_args: Array = []


func _ready() -> void:
	_seed = randi()
	if FileAccess.file_exists(BUILD_ID_PATH):
		_build_id = FileAccess.get_file_as_string(BUILD_ID_PATH).strip_edges()
	for arg in OS.get_cmdline_user_args():
		var parts := arg.trim_prefix("--").split("=")
		if parts.size() != 2:
			continue
		match parts[0]:
			"seed": _seed = parts[1].to_int()
			"stage": _start_stage = clampi(parts[1].to_int(), 1, 99)
			"shape": _shape_override = parts[1] if FloeShape.is_shape(parts[1]) else ""
			"pools": _pools_override = clampi(parts[1].to_int(), 0, 8)
			"route": _start_route = clampi(parts[1].to_int(), 0, 1)
	if TestHooks.start_stage > 0:
		_start_stage = TestHooks.start_stage

	_field = preload("res://scenes/game/field.gd").new()
	_field.board_event.connect(_on_board_event)
	_field.turned.connect(func() -> void: _tutorial_event("turned"))
	if TestHooks.autoplay != "":
		_field.stepped_once.connect(func() -> void:
			if _advisor and screen == Screen.PLAYING:
				_advisor.update())
	add_child(_field)
	_editor = preload("res://scenes/game/editor.gd").new()
	_editor.field = _field
	add_child(_editor)
	_screens = preload("res://scenes/ui/screens.gd").new()
	add_child(_screens)
	_screens.start_pressed.connect(_start_run)
	_screens.daily_pressed.connect(_start_run.bind("daily"))
	_screens.weekly_pressed.connect(_start_run.bind("weekly"))
	_screens.coop_pressed.connect(_start_run.bind("coop"))
	_screens.zen_pressed.connect(_start_run.bind("zen"))
	_screens.puzzle_pressed.connect(_start_puzzle)
	_screens.versus_pressed.connect(_start_versus.bind(-1))
	_screens.editor_pressed.connect(_open_editor)
	_screens.editor_test_pressed.connect(_test_floe)
	_screens.editor_closed.connect(_close_editor)
	_screens.seed_pressed.connect(func(value: int) -> void: _start_run("seeded", value))
	_screens.banish_pressed.connect(_on_banish)
	_screens.begin_pressed.connect(_begin_play)
	_screens.continue_pressed.connect(_after_clear)
	_screens.pick_pressed.connect(_on_pick)
	_screens.reroll_pressed.connect(_on_reroll)
	_screens.again_pressed.connect(_restart)
	_screens.title_pressed.connect(_quit_play)
	_screens.endless_pressed.connect(_go_endless)
	_screens.settings_pressed.connect(_open_settings)
	_screens.settings_closed.connect(_close_settings)
	_screens.resume_pressed.connect(_resume)
	_screens.restart_pressed.connect(_restart)
	_screens.route_pressed.connect(_on_route)
	_screens.trade_pressed.connect(func(index: int) -> void: _event_done(run.trade(index) if _in_event() else false))
	_screens.gamble_pressed.connect(func() -> void: _event_done(run.gamble() if _in_event() else false))
	_screens.elder_pressed.connect(func(id: String) -> void: _event_done(run.consult_elder(id) if _in_event() else false))
	_screens.leave_pressed.connect(_leave_event)
	_screens.continue_run_pressed.connect(_continue_run)
	_screens.progress_changed.connect(_on_progress_changed)
	_screens.watch_pressed.connect(_watch_replay)
	_field.touch_button.connect(_on_touch_button)

	_load_best()
	_apply_wardrobe()
	_screens.progress = _progress
	_screens.puzzle_stars = _puzzle_stars
	_show_title()
	print("Iced In ready")


## On the web, mirrors a short summary to window.boxedIn whenever it changes, so a browser test
## can see where the game is in any build. Test builds also get the full state (test_state()).
func _summary_state() -> Dictionary:
	var state := {"build": _build_id, "screen": Screen.keys()[screen], "vertical": _field.vertical, "diagonal": _field.diagonal,
		"settings": _in_settings}
	if run:
		state.merge({"stage": run.stage, "lives": run.board.lives if run.board else run.lives,
			"score": run.score, "level": run.level})
	return state


var _published := ""


func _process(delta: float) -> void:
	_field.menu_open = _screens.is_open()
	Audio.in_play = (screen == Screen.PLAYING or screen == Screen.REPLAY) and not _field.menu_open
	if OS.has_feature("web"):
		var summary := JSON.stringify(_summary_state())
		if summary != _published:
			_published = summary
			JavaScriptBridge.eval("window.boxedIn = %s;" % summary, true)
	if TestHooks.enabled and not TestHooks.quiet:
		TestHooks.publish(test_state())
	# A phone held upright: the game asks for it sideways, and play waits under the card.
	var portrait := _portrait()
	if portrait != _screens.rotate_shown():
		_screens.show_rotate(portrait)
		if portrait:
			_field.cancel_touches()
			_pause()
	if screen == Screen.REPLAY:
		_update_watch(_field.stepped_seconds if TestHooks.stepped else delta)
		return
	if screen == Screen.PLAYING and _tutorial:
		# Tips time out on board time under the stepped clock, so they wait for a slow player.
		_tutorial.update(_field.stepped_seconds if TestHooks.stepped else delta)
		_field.tip = _tutorial.text(_field.touch_mode)
	if screen != Screen.ENDING:
		return
	_end_timer -= _field.stepped_seconds if TestHooks.stepped else delta
	if _end_timer > 0.0:
		return
	if run.is_one_floe():
		_show_floe_result(run.board.state == Board.State.CLEARED)
		return
	if _replay:
		_replay.end_stage(run.board)
	if run.board.state == Board.State.CLEARED:
		var breakdown := run.finish_stage()
		if _records():
			_progress.stage_cleared(run)
			_save_progress()
		if run.is_final_stage():
			_show_end(true)
		else:
			screen = Screen.CLEAR
			_save_run("between")
			var tips_finished := _tutorial != null and run.stage == 2
			if tips_finished:
				Settings.set_value("tips", false)
			_screens.show_clear(run, breakdown, tips_finished)
	else:
		run.fail_stage()
		_show_end(false)


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	var pause_key: bool = event.keycode == KEY_P or event.keycode == KEY_ESCAPE
	if screen == Screen.PLAYING:
		if event.keycode == KEY_ESCAPE and TestHooks.planted("esc_quits"):
			get_viewport().set_input_as_handled()
			_show_title()
		elif pause_key:
			get_viewport().set_input_as_handled()
			_pause()
		elif event.keycode == KEY_TAB and _field.tip != "":
			get_viewport().set_input_as_handled()
			_hide_tips()
	elif screen == Screen.PAUSED and not _in_settings and event.keycode == KEY_P:
		get_viewport().set_input_as_handled()
		_resume()
	elif screen == Screen.REPLAY:
		if pause_key:
			get_viewport().set_input_as_handled()
			_stop_watching()
		elif event.keycode == KEY_F or event.keycode == KEY_SPACE:
			get_viewport().set_input_as_handled()
			_cycle_replay_speed()


## A touch screen taller than it is wide.
func _portrait() -> bool:
	var window := DisplayServer.window_get_size()
	return window.y > window.x and (_field.touch_mode or DisplayServer.is_touchscreen_available())


## The field's on-screen touch buttons: Pause in play, Stop and Speed in a replay.
func _on_touch_button(button: String) -> void:
	match button:
		"pause":
			if screen == Screen.PLAYING:
				_pause()
		"tip":
			if screen == Screen.PLAYING and _field.tip != "":
				_hide_tips()
		"replay_stop":
			if screen == Screen.REPLAY:
				_stop_watching()
		"replay_speed":
			if screen == Screen.REPLAY:
				_cycle_replay_speed()


## Tab (or a tap on the tip): the tips go, for good (Settings' Tutorial tips).
func _hide_tips() -> void:
	_tutorial = null
	_field.tip = ""
	Settings.set_value("tips", false)


## A replay plays at 1, 2 or 4 times speed, in turn.
func _cycle_replay_speed() -> void:
	_field.replay_speed = {1.0: 2.0, 2.0: 4.0}.get(_field.replay_speed, 1.0)
	Audio.play("ui_select")


func _notification(what: int) -> void:
	var focus_lost := what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT
	if focus_lost and screen == Screen.PLAYING:
		_pause()


func _show_title() -> void:
	if _records():
		_save_progress()  # the bestiary's counts from a stage left halfway
	screen = Screen.TITLE
	run = null
	_replay = null
	_end_watch()
	_editor.close()
	_field.refit()
	Palette.biome = ""
	Palette.set_day(Palette.DAY)
	_tutorial = null
	_in_settings = false
	Audio.duck(false)
	Audio.music("menu")
	# A small floe with three penguins sliding about on it, behind the menu.
	_field.show_board(Showcase.title_board(_seed), null)
	_field.tip = ""
	_field.running = true
	_field.input_enabled = false
	_screens.saved_run = _saved_summary()
	_screens.can_watch = _last_replay != null and not _last_replay.is_empty()
	_screens.show_title(_title_bests())


## Ends a run from the pause or result screen: back to where its mode lives (the puzzle list,
## the editor), or the title.
func _quit_play() -> void:
	var mode := run.mode if run else ""
	_show_title()
	if mode == "puzzle":
		_screens.show_puzzles()
	elif mode == "custom":
		_open_editor()


## What the title shows: each difficulty's best, today's Daily Floe best, this week's Weekly
## challenge best and co-op's.
func _title_bests() -> Dictionary:
	var bests := _bests.duplicate(true)
	if _daily_best.get("date", "") == Run.today():
		bests["daily"] = _daily_best
	if _weekly_best.get("week", "") == Run.this_week():
		bests["weekly"] = _weekly_best
	if not _coop_best.is_empty():
		bests["coop"] = _coop_best
	return bests


## The last run's mode and seed, so Play again and Restart replay a seeded or daily run as it was
## (a standard or Zen run gets a fresh seed).
var _last_mode := "standard"
var _last_seed := -1


## Starts a run. mode: "standard" (difficulty from the title), "daily" (today's seed, Normal),
## "weekly" (this week's seed and mutators, Normal), "zen", "coop" or "seeded" (the given seed).
func _start_run(mode := "standard", seed_value := -1) -> void:
	Audio.duck(false)
	_in_settings = false
	var difficulty: String = Settings.value("difficulty")
	if not _progress.difficulties().has(difficulty):
		difficulty = "expedition" if difficulty.begins_with("expedition") else "normal"
	var run_seed := _seed
	match mode:
		"daily":
			difficulty = "normal"
			run_seed = Run.daily_seed(Run.today())
		"seeded":
			run_seed = seed_value if seed_value >= 0 else _seed
	_last_mode = mode
	_last_seed = run_seed if mode == "seeded" else -1
	run = Run.for_week(Run.this_week()) if mode == "weekly" else Run.new(run_seed, difficulty, mode)
	run.stage = _start_stage
	run.route = _start_route
	run.endless = StageTable.is_endless(_start_stage)
	run.shape_override = _shape_override
	run.pools_override = _pools_override
	if TestHooks.autoplay != "":
		_advisor = Bot.new(TestHooks.autoplay, run.run_seed * 7919 + 17)
		_advisor.advise_only = true
	run.start_with_leader(Leaders.CREW if mode in ["daily", "weekly"] else _progress.chosen_leader())
	_progress.apply_unlocks(run)
	_seed = randi()
	_save_run("stage")
	_replay = Replay.for_run(run)
	_begin_stage()


## Plays the run's floe or run again: the same puzzle, the editor's floe, the same versus floe, or
## a run of the same mode (and seed, for a seeded one).
func _restart() -> void:
	_field.refit()  # from the victory's view
	if run and run.mode == "puzzle":
		_start_puzzle(run.puzzle)
	elif run and run.mode == "custom":
		_start_floe(run.layout)
	elif run and run.mode == "versus":
		_start_versus(run.run_seed)
	else:
		_start_run(_last_mode, _last_seed)


## A puzzle floe (Puzzles), from its intro.
func _start_puzzle(index: int) -> void:
	if index < 0 or index >= Puzzles.count():
		return
	_start_floe(Puzzles.layout(index), index)


## A hand-made floe: a puzzle (`puzzle_index`) or the editor's (-1). Played as one stage.
func _start_floe(floe: FloeLayout, puzzle_index := -1) -> void:
	Audio.duck(false)
	_in_settings = false
	_editor.close()
	_field.refit()
	run = Run.for_layout(floe.copy(), puzzle_index)
	_last_mode = run.mode
	_advisor = null
	_replay = null
	_begin_stage()


## Hot-seat versus on a floe from the stage table (Versus.floe_stage), by `seed_value` (a fresh
## one for -1).
func _start_versus(seed_value := -1) -> void:
	Audio.duck(false)
	_in_settings = false
	var run_seed := seed_value if seed_value >= 0 else _seed
	_seed = randi()
	run = Run.new(run_seed, "normal", "versus")
	run.stage = Versus.floe_stage(run_seed)
	_last_mode = "versus"
	_advisor = null
	_replay = null
	_begin_stage()


# --- The floe editor ------------------------------------------------------------------------------

## Opens the editor on the floe it last had (the save's draft), or an open floe.
func _open_editor() -> void:
	screen = Screen.EDITOR
	run = null
	_in_settings = false
	_tutorial = null
	Palette.biome = ""
	Palette.set_day(Palette.DAY)
	Audio.music("menu")
	var floe := FloeLayout.from_code(_editor_draft) if _editor_draft != "" else null
	_editor.open(floe if floe else FloeLayout.new())
	_screens.show_editor(_editor)


## The editor's Test play: its floe as a custom one, if it's ready (else the panel says why).
func _test_floe() -> void:
	if screen != Screen.EDITOR:
		return
	if not _editor.layout.problems().is_empty():
		Audio.play("blocked")
		return
	_keep_draft()
	_start_floe(_editor.layout)


## Leaves the editor for the modes page, keeping its floe.
func _close_editor() -> void:
	if screen != Screen.EDITOR:
		return
	_keep_draft()
	_editor.close()
	_field.refit()
	_show_title()
	_screens.show_modes()


func _keep_draft() -> void:
	_editor_draft = _editor.layout.to_code()
	SaveFile.update(func(config: ConfigFile) -> void: config.set_value(EDITOR_SECTION, "draft", _editor_draft))


## Picks up the saved run where it was left: its next stage's intro, or the screen between two
## stages it was on.
func _continue_run() -> void:
	var saved_run := Run.from_save(_saved.get("run", {}))
	if saved_run == null:
		_clear_saved_run()
		Audio.play("blocked")
		_show_title()
		return
	Audio.duck(false)
	_in_settings = false
	run = saved_run
	_last_mode = str(_saved.get("mode", run.mode))
	_last_seed = int(_saved.get("seed", -1))
	_advisor = null
	_replay = Replay.for_run(run)  # from the stage it goes on at
	if TestHooks.autoplay != "":
		_advisor = Bot.new(TestHooks.autoplay, run.run_seed * 7919 + 17)
		_advisor.advise_only = true
	if _saved.get("at", "stage") == "stage":
		_begin_stage()
	elif run.event != "":
		screen = Screen.EVENT
		_screens.show_event(run)
	elif not run.offer.is_empty():
		screen = Screen.PICK
		_screens.show_pick(run)
	else:
		_after_clear()


func _begin_stage() -> void:
	screen = Screen.INTRO
	Palette.biome = run.biome()
	Palette.set_day(run.day_time())
	Audio.music(stage_music(run))
	if _replay:
		_replay.begin_stage(run)
	_field.show_board(run.start_stage(), run)
	if _replay:
		Replay.record(run.board)
	# A Daily Floe run shows the day's best run's walls on the same floe, faintly.
	_field.ghost = _ghost if run.mode == "daily" and _ghost and _ghost.is_ghost_for(Run.today()) else null
	if _records():
		_progress.meet_stage(run)
		_save_progress()
	if _advisor:
		_advisor.begin(run.board)
	_field.running = false
	_field.input_enabled = false
	_field.tip = ""
	var tips: bool = Settings.value("tips") and Tutorial.has_tips(run.stage) and not run.is_one_floe() and run.mode != "coop"
	_tutorial = Tutorial.new(run.stage) if tips else null
	_screens.show_intro(run)


func _begin_play() -> void:
	screen = Screen.PLAYING
	_screens.hide_all()
	_field.running = true
	_field.input_enabled = true


## The music for a stage: its boss's, its Endless biome's, or the play rotation.
static func stage_music(for_run: Run) -> String:
	if for_run.boss() != "":
		return StageTable.BOSSES[for_run.boss()]["music"]
	if for_run.biome() != "":
		return StageTable.BIOMES[for_run.biome()]["music"]
	return "play"


func _pause() -> void:
	if screen != Screen.PLAYING:
		return
	screen = Screen.PAUSED
	_field.running = false
	_field.input_enabled = false
	Audio.duck(true)
	Audio.play("ui_back")
	_screens.show_pause(run)


func _resume() -> void:
	if screen != Screen.PAUSED:
		return
	Audio.duck(false)
	Audio.play("ui_select")
	_begin_play()


func _open_settings() -> void:
	_settings_from_pause = screen == Screen.PAUSED
	_in_settings = true
	_screens.show_settings()


func _close_settings() -> void:
	_in_settings = false
	if _settings_from_pause and screen == Screen.PAUSED:
		_screens.show_pause(run)
	else:
		_screens.show_title(_title_bests())


func _on_board_event(event: Dictionary) -> void:
	if screen == Screen.REPLAY and run:
		run.handle_event(event)  # the score and the HUD, nothing kept
		return
	# The step that clears a stage reports "cleared" before its "wall_finished", so events still
	# count while the stage ends; otherwise the clearing wall's capture would never score.
	if run == null or not (screen == Screen.PLAYING or screen == Screen.ENDING):
		return
	if _replay:
		_replay.note_event(event, run.board)
	run.handle_event(event)
	if _records():
		_progress.on_event(event)
	if screen != Screen.PLAYING:
		return
	_tutorial_event(event["type"])
	if event["type"] == "cleared" or event["type"] == "game_over":
		screen = Screen.ENDING
		_end_timer = END_DELAY
		_field.input_enabled = false
		_field.tip = ""


func _tutorial_event(type: String) -> void:
	if _tutorial:
		_tutorial.on_event(type)
		_field.tip = _tutorial.text(_field.touch_mode)


func _after_clear() -> void:
	if not run.cards_between():
		# Relaxed: no picks, events or route choice; on to the table's floe.
		run.pending_levels = 0
		run.advance(0)
		_save_run("stage")
		_begin_stage()
		return
	if run.event_due():
		screen = Screen.EVENT
		run.open_event()
		Audio.play("goal")
		_screens.show_event(run)
	elif run.pending_levels > 0:
		screen = Screen.PICK
		run.open_offer()
		_screens.show_pick(run)
	else:
		screen = Screen.ROUTE
		_screens.show_route(run)
	_save_run("between")


func _on_route(index: int) -> void:
	if screen != Screen.ROUTE or index < 0 or index >= run.routes().size():
		return
	run.advance(index)
	_save_run("stage")
	_begin_stage()


func _in_event() -> bool:
	return screen == Screen.EVENT and run != null and run.event != ""


## A choice at the event: taken (on to the picks or the route), or refused with a bump.
func _event_done(taken: bool) -> void:
	if not taken:
		Audio.play("blocked")
		return
	Audio.play("pick")
	_after_clear()


func _leave_event() -> void:
	if not _in_event():
		return
	Audio.play("ui_back")
	run.close_event()
	_after_clear()


func _on_pick(index: int) -> void:
	if screen != Screen.PICK:
		return
	Audio.play("pick")
	if TestHooks.planted("double_pick") and index >= 0 and index < run.offer.size():
		run.upgrades[run.offer[index]] = run.stacks(run.offer[index]) + 1
	run.pick(index)
	_after_clear()


func _on_reroll() -> void:
	if screen == Screen.PICK and run.reroll():
		_save_run("between")
		_screens.show_pick(run)


func _on_banish(index: int) -> void:
	if screen != Screen.PICK:
		return
	if run.banish(index):
		Audio.play("banish")
		_save_run("between")
		_screens.show_pick(run)
		if run.offer.is_empty():
			# Nothing left to offer: the pick is spent.
			run.pending_levels = maxi(0, run.pending_levels - 1)
			_after_clear()
	else:
		Audio.play("blocked")


func _go_endless() -> void:
	if screen != Screen.OVER or run == null:
		return
	run.endless = true
	_field.refit()  # from the victory's view
	_after_clear()


func _show_end(victory: bool) -> void:
	screen = Screen.OVER
	Audio.music("menu")
	if victory:
		Audio.play("victory")
	var best_score := 0
	var new_best := false
	match run.mode:
		"standard":
			var best: Dictionary = _bests.get(run.difficulty_key(), {"score": 0, "stage": 0})
			new_best = run.score > best["score"]
			best["score"] = maxi(best["score"], run.score)
			best["stage"] = maxi(best["stage"], run.stage)
			_bests[run.difficulty_key()] = best
			best_score = best["score"]
		"daily":
			var today := Run.today()
			var before: int = _daily_best.get("score", 0) if _daily_best.get("date", "") == today else 0
			new_best = run.score > before
			_daily_best = {"date": today, "score": maxi(before, run.score)}
			best_score = _daily_best["score"]
		"weekly":
			# A run from last week that ends this week keeps its best out of this week's.
			var before: int = _weekly_best.get("score", 0) if _weekly_best.get("week", "") == run.week else 0
			new_best = run.score > before
			best_score = maxi(before, run.score)
			if run.week == Run.this_week() or _weekly_best.get("week", "") == run.week:
				_weekly_best = {"week": run.week, "score": best_score}
		"coop":
			var before: int = _coop_best.get("score", 0)
			new_best = run.score > before
			_coop_best = {"score": maxi(before, run.score), "stage": maxi(int(_coop_best.get("stage", 0)), run.stage)}
			best_score = _coop_best["score"]
	_save_best()
	_log_run(victory)
	var rewards := {}
	if _records():
		rewards = _progress.finish_run(run, victory)
		_save_progress()
		_apply_wardrobe()
	_clear_saved_run()
	_keep_replay(victory, new_best)
	_end_args = [run, victory, best_score, new_best, rewards]
	_present_end()


## The end screen (show_end's arguments in _end_args), over the victory's colony or the last floe.
func _present_end() -> void:
	var victory: bool = _end_args[1]
	screen = Screen.OVER
	if victory:
		# Behind the victory screen, the colony gathers into one huddle under the aurora.
		Palette.biome = ""
		Palette.set_day(1.0)
		_field.show_board(Showcase.colony_board(_field._reduced()), null)
		_field.fit_to(VICTORY_VIEW)
		_field.tip = ""
		_field.running = true
		_field.input_enabled = false
	_screens.can_watch = _last_replay != null and not _last_replay.is_empty()
	_screens.show_end(_end_args[0], victory, _end_args[2], _end_args[3], _end_args[4])


# --- Replays ----------------------------------------------------------------------------------------

## The finished run's replay becomes the last one (kept in a file), and the day's ghost too when it
## beat today's best Daily Floe.
func _keep_replay(victory: bool, new_best: bool) -> void:
	if _replay == null:
		return
	_replay.finish(run, victory)
	_last_replay = _replay
	_replay = null
	if TestHooks.planted("no_replay"):
		_last_replay = null
		return
	_last_replay.store(Replay.last_path)
	if run.mode == "daily" and new_best:
		_ghost = _last_replay
		_ghost.store(Replay.ghost_path)


## Watches the last run's replay from its first stage; afterwards back to the end screen if it's
## up, else the title.
func _watch_replay() -> void:
	if _last_replay == null or _last_replay.is_empty() or screen == Screen.REPLAY:
		Audio.play("blocked")
		return
	_watch_return = "end" if screen == Screen.OVER and not _end_args.is_empty() else "title"
	_watching = _last_replay
	Audio.duck(false)
	_watch_stage(0)


## Shows stage `index` of the replay being watched, built from its start, its inputs fed to the board.
func _watch_stage(index: int) -> void:
	var built := _watching.build_stage(index)
	if built.is_empty():
		_stop_watching()
		return
	_watch_index = index
	screen = Screen.REPLAY
	run = built[0]
	_tutorial = null
	_screens.hide_all()
	Palette.biome = run.biome()
	Palette.set_day(run.day_time())
	Audio.music(stage_music(run))
	_field.refit()
	_field.show_board(built[1], run)
	_field.ghost = null
	var record: Dictionary = _watching.stages[index]
	_field.replay = Replay.Player.new(record["inputs"], int(record["steps"]))
	_field.replay_label = "Replay  ·  %s  ·  %d of %d" % [_screens._stage_name(run.stage), index + 1, _watching.stages.size()]
	_field.tip = ""
	_field.running = true
	_field.input_enabled = false
	_end_timer = END_DELAY


## While a replay plays: on to the next stage once this one has played out, or back at the end.
func _update_watch(delta: float) -> void:
	if not _field.replay.done(run.board) and run.board.state == Board.State.PLAYING:
		_end_timer = END_DELAY
		return
	_end_timer -= delta
	if _end_timer > 0.0:
		return
	if _watch_index + 1 < _watching.stages.size():
		_watch_stage(_watch_index + 1)
	else:
		_stop_watching()


## Stops watching: back to the end screen the replay was started from, or the title.
func _stop_watching() -> void:
	if screen != Screen.REPLAY:
		return
	Audio.play("ui_back")
	_end_watch()
	if _watch_return == "end" and not _end_args.is_empty():
		run = _end_args[0]
		Audio.music("menu")
		if not _end_args[1]:
			# Back to the run's own last floe behind the end screen.
			Palette.biome = run.biome()
			Palette.set_day(run.day_time())
			_field.show_board(run.board, run)
			_field.input_enabled = false
		_present_end()
	else:
		_show_title()


func _end_watch() -> void:
	_watching = null
	_watch_index = -1
	_field.replay = null
	_field.replay_label = ""
	_field.replay_speed = 1.0


## The end of a one-floe mode: a puzzle's stars (kept when they beat the best), the editor floe's
## walls against its par, or versus's winner.
func _show_floe_result(cleared: bool) -> void:
	screen = Screen.OVER
	Audio.music("menu")
	Audio.play("victory" if cleared else "game_over")
	var walls := run.board.walls_started
	var result := {"cleared": cleared, "walls": walls}
	if run.mode == "puzzle":
		var id := Puzzles.id(run.puzzle)
		var best: Dictionary = _puzzle_stars.get(id, {})
		var stars := Puzzles.stars(Puzzles.par(run.puzzle), walls, cleared)
		result["stars"] = stars
		result["best"] = best.duplicate()
		var better := stars > int(best.get("stars", 0)) or (cleared and stars == int(best.get("stars", 0)) and walls < int(best.get("walls", 999)))
		result["new_best"] = cleared and better
		if cleared and better:
			_puzzle_stars[id] = {"stars": stars, "walls": walls}
			_save_puzzles()
	_screens.show_floe_result(run, result)


func _save_puzzles() -> void:
	SaveFile.update(func(config: ConfigFile) -> void:
		for id in _puzzle_stars:
			config.set_value(PUZZLE_SECTION, id, _puzzle_stars[id]))


func _log_run(victory: bool) -> void:
	var entry := run.summary(victory)
	entry["date"] = Time.get_datetime_string_from_system()
	entry["staged"] = _start_stage != 1
	entry["source"] = TestHooks.run_source()
	entry["build"] = _build_id
	entry["game_speed"] = Settings.value("game_speed")
	RunLog.append(entry)


## A difficulty key's best-score section: [best] for Normal (as it always was), else
## [best_relaxed], [best_expedition], [best_expedition_2]...
static func _best_section(key: String) -> String:
	return "best" if key == "normal" else "best_" + key


## Reads the best scores, the progress and any saved run.
func _load_best() -> void:
	var config := SaveFile.open()
	for key in Settings.entry_of("difficulty")["options"]:
		var section := _best_section(key)
		if config.has_section(section):
			_bests[key] = {"score": int(config.get_value(section, "score", 0)), "stage": int(config.get_value(section, "stage", 0))}
	if config.has_section("daily"):
		_daily_best = {"date": str(config.get_value("daily", "date", "")), "score": int(config.get_value("daily", "score", 0))}
	if config.has_section("weekly"):
		_weekly_best = {"week": str(config.get_value("weekly", "week", "")), "score": int(config.get_value("weekly", "score", 0))}
	if config.has_section("coop"):
		_coop_best = {"score": int(config.get_value("coop", "score", 0)), "stage": int(config.get_value("coop", "stage", 0))}
	_puzzle_stars.clear()
	if config.has_section(PUZZLE_SECTION):
		for id in config.get_section_keys(PUZZLE_SECTION):
			var entry: Variant = config.get_value(PUZZLE_SECTION, id)
			if entry is Dictionary:
				_puzzle_stars[id] = {"stars": clampi(int(entry.get("stars", 0)), 0, 3), "walls": int(entry.get("walls", 0))}
	_editor_draft = str(config.get_value(EDITOR_SECTION, "draft", ""))
	_progress = Progress.read_from(config)
	_last_replay = Replay.load_from(Replay.last_path)
	_ghost = Replay.load_from(Replay.ghost_path)
	if _ghost and not _ghost.is_ghost_for(Run.today()):
		_ghost = null
	var saved: Variant = SaveFile.unpack(config.get_value(RUN_SECTION, "data", ""))
	_saved = saved if saved is Dictionary and saved.get("run") is Dictionary and Run.from_save(saved["run"]) != null else {}


func _save_best() -> void:
	if TestHooks.planted("no_best_save"):
		return
	SaveFile.update(func(config: ConfigFile) -> void:
		for key in _bests:
			config.set_value(_best_section(key), "score", _bests[key]["score"])
			config.set_value(_best_section(key), "stage", _bests[key]["stage"])
		if not _daily_best.is_empty():
			config.set_value("daily", "date", _daily_best["date"])
			config.set_value("daily", "score", _daily_best["score"])
		if not _weekly_best.is_empty():
			config.set_value("weekly", "week", _weekly_best["week"])
			config.set_value("weekly", "score", _weekly_best["score"])
		if not _coop_best.is_empty():
			config.set_value("coop", "score", _coop_best["score"])
			config.set_value("coop", "stage", _coop_best["stage"]))


## Whether this run counts toward the progress and is saved: not a staged start (--stage,
## --shape, --pools), and not a one-floe mode (puzzle, custom, versus).
func _records() -> bool:
	return run != null and not run.is_one_floe() and _start_stage == 1 and _shape_override == "" and _pools_override < 0


func _save_progress() -> void:
	SaveFile.update(func(config: ConfigFile) -> void: _progress.write_to(config))


## The screens changed the progress (a node bought, a leader or wardrobe item chosen).
func _on_progress_changed() -> void:
	_save_progress()
	_apply_wardrobe()


## Dresses the colony from the wardrobe: the plain penguins' hat and scarf, the crews' parka and
## the igloos' skin.
func _apply_wardrobe() -> void:
	Creature.hat = _progress.worn("hat")
	Creature.scarf = _progress.worn("scarf")
	Sprites.parka = _progress.worn("parka")
	Decor.set_igloo_skin(_progress.worn("igloo"))


## Saves the run as it stands: `at` "stage" to start its current stage from the intro, "between"
## to go on from the clear, event, pick or route screen.
func _save_run(at: String) -> void:
	if not _records():
		return
	_saved = {"run": run.to_save(), "at": at, "mode": _last_mode, "seed": _last_seed}
	SaveFile.update(func(config: ConfigFile) -> void: config.set_value(RUN_SECTION, "data", SaveFile.pack(_saved)))


func _clear_saved_run() -> void:
	_saved = {}
	SaveFile.update(func(config: ConfigFile) -> void:
		if config.has_section(RUN_SECTION):
			config.erase_section(RUN_SECTION))


## What Continue on the title says about the saved run, or {} for none.
func _saved_summary() -> Dictionary:
	var saved_run := Run.from_save(_saved.get("run", {}))
	if saved_run == null:
		return {}
	return {"stage": saved_run.stage, "score": saved_run.score, "mode": saved_run.mode,
		"difficulty": saved_run.difficulty_label(), "leader": Leaders.find(saved_run.leader)["name"],
		"between": _saved.get("at", "stage") == "between"}


## Everything a test needs to know, read-only and rebuilt from the real state. Published by
## TestHooks in test builds only. Cells are in grid units; on the canvas,
## screen = floor.origin + cell.x * floor.x + cell.y * floor.y (field.floor_state()).
func test_state() -> Dictionary:
	var state := _summary_state()
	var normal: Dictionary = _bests.get("normal", {"score": 0, "stage": 0})
	state.merge({"tip": _field.tip, "best": {"score": normal["score"], "stage": normal["stage"]}, "bests": _title_bests(),
		"progress": {"notes": _progress.notes, "unlocked": _progress.unlocked.duplicate(), "ladder": _progress.ladder,
			"leader": _progress.chosen_leader(), "met": _progress.met.size(), "runs": _progress.stats["runs"]},
		"saved_run": _saved_summary(),
		"settings_values": Settings.values(), "music": Audio.now_playing(), "music_ready": Audio.music_ready(), "field": {"floor": _field.floor_state()}, "hover": [_field.hover_cell.x, _field.hover_cell.y],
		"controls": _screens.controls(), "effects": _field.effects_state(),
		"replay": {"watching": _watch_index, "last": _last_replay != null and not _last_replay.is_empty(),
			"ghost": _field.ghost != null, "speed": _field.replay_speed,
			"inputs": run.board.inputs.size() if run and run.board else 0,
			"stages": _last_replay.stages.map(func(r: Dictionary) -> Array: return [r["stage"], r["steps"], (r["inputs"] as Array).size(), r["result"]]) if _last_replay else []},
		"rotate": _screens.rotate_shown(), "small_screen": Settings.small_screen()})
	if _advisor:
		var advice: Array = []
		for entry in _advisor.advice:
			var item := entry.duplicate()
			if item.has("cell"):
				item["cell"] = [item["cell"].x, item["cell"].y]
			if item.has("at"):
				item["at"] = [item["at"].x, item["at"].y]
			advice.append(item)
		state["advice"] = advice
	if run:
		state["run"] = {"seed": run.run_seed, "difficulty": run.difficulty, "ascension": run.ascension,
			"leader": run.leader, "locked": run.locked.size(), "mode": run.mode,
			"goal": run.goal.get("id", ""), "goal_state": run.goal_state(), "streak": run.streak,
			"banishes_left": run.banishes_left, "banished": run.banished.duplicate(), "endless": run.endless, "xp": int(run.xp),
			"xp_needed": int(run.xp_needed()), "pending_levels": run.pending_levels,
			"upgrades": run.upgrades.duplicate(), "offer": run.offer.duplicate(),
			"rerolls_left": run.rerolls_left, "route": run.route, "fish": run.fish, "event": run.event,
			"event_offer": run.event_offer.duplicate(), "mutators": run.mutators().duplicate(), "boss": run.boss(),
			"biome": run.biome(), "week": run.week, "puzzle": run.puzzle}
		if run.versus:
			state["run"]["versus"] = {"turn": run.versus.turn, "scores": run.versus.scores.duplicate(),
				"walls_left": run.versus.walls_left()}
	var board := _field.board as Board
	if board and run:
		var rows: Array[String] = []
		for y in board.grid.height:
			var row := ""
			for x in board.grid.width:
				row += "#" if board.grid.is_filled(Vector2i(x, y)) else "."
			rows.append(row)
		var balls: Array = []
		for ball in board.balls:
			balls.append({"x": snappedf(ball.position.x, 0.01), "y": snappedf(ball.position.y, 0.01),
				"vx": snappedf(ball.velocity.x, 0.01), "vy": snappedf(ball.velocity.y, 0.01),
				"r": snappedf(ball.radius, 0.01), "kind": Ball.KIND_NAMES[ball.kind], "locked": ball.locked})
		var halves: Array = []
		for half in board.halves:
			var rect := half.rect()
			halves.append({"wall": half.wall_id, "dir": [half.direction.x, half.direction.y],
				"rect": [snappedf(rect.position.x, 0.01), snappedf(rect.position.y, 0.01),
					snappedf(rect.size.x, 0.01), snappedf(rect.size.y, 0.01)]})
		var pens: Array = []
		for pen in board.pens:
			pens.append({"area": pen.area, "limit": snappedf(pen.limit, 0.1), "locked": pen.locked,
				"balls": pen.balls.size(), "centre": [snappedf(pen.centroid.x, 0.1), snappedf(pen.centroid.y, 0.1)]})
		state["board"] = {"state": Board.State.keys()[board.state], "time": snappedf(board.time, 0.001),
			"lives": board.lives, "pen_limit_cells": snappedf(board.pen_limit_cells(), 0.1),
			"walls_building": board.walls_building(), "max_walls": board.max_walls,
			"wall_speed": board.wall_speed, "walls_started": board.walls_started,
			"crossbeam": board.crossbeam, "active": board.active, "active_ready": board.active_ready(),
			"active_charge": board.active_charge, "active_cost": board.active_cost,
			"second_active": board.second_active, "second_ready": board.active_ready(1),
			"second_charge": board.second_charge, "second_cost": board.second_cost,
			"diagonal_walls": board.diagonal_walls, "wind": [snappedf(board.wind.x, 0.01), snappedf(board.wind.y, 0.01)],
			"leopard": board.leopard_phase if board.leopard else "", "fog": board.fog,
			"crumbling": board.crumbling().size(), "tethers": board.tethers().size(),
			"thaw": board.thaw, "boss": board.boss, "storm_at": snappedf(board.storm_at, 0.01),
			"frozen": board.is_frozen(), "shield_hits": board.shield_hits, "head_start": board.head_start,
			"infinite_lives": board.infinite_lives, "blizzard": snappedf(board.blizzard_left(), 0.01), "crews": board.crews,
			"rows": rows, "balls": balls, "halves": halves, "pens": pens}
	return state
