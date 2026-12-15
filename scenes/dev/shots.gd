extends Node
## A scripted tour of the game's screens that saves a screenshot of each, for checking the look
## without playing. It plays on a scratch save (SHOTS_SAVE), so the player's own settings, scores,
## progress and saved run are never touched.
##   dev -Shots --out=C:/some/folder
##   dev -Shots --out=C:/some/folder --phase=4   just the Phase 4 screens (camp, saved run)
##   dev -Shots --out=C:/some/folder --phase=5   just the Phase 5 modes (weekly, puzzles, editor,
##                                               versus, co-op)
##   dev -Shots --out=C:/some/folder --phase=6   just the Phase 6 presentation (live title, day
##                                               arc, mitten, crews, huddle, weather, sea life,
##                                               the victory colony)
##   dev -Shots --out=C:/some/folder --phase=7   just Phase 7's reach (high-contrast creatures,
##                                               sound cues and captions, the share card, replays
##                                               and ghosts, touch and phone-sized screens)

const SHOTS_SAVE := "user://shots_save.cfg"
const SHOTS_REPLAY := "user://shots_replay.bin"
const SHOTS_GHOST := "user://shots_ghost.bin"

var _out := "user://shots"
var _main: Node
## --phase=4, 5 or 6: only that phase's screens.
var _phase := 0


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = arg.trim_prefix("--out=")
		if arg.begins_with("--phase="):
			_phase = arg.trim_prefix("--phase=").to_int()
	DirAccess.make_dir_recursive_absolute(_out)
	_tour.call_deferred()


func _shot(file_name: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(_out.path_join(file_name + ".png"))
	print("saved ", file_name)


func _push_wheel(at: Vector2) -> void:
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	wheel.position = at
	wheel.pressed = true
	Input.parse_input_event(wheel)


func _key(keycode: Key, pressed: bool) -> InputEventKey:
	var key := InputEventKey.new()
	key.keycode = keycode
	key.physical_keycode = keycode
	key.pressed = pressed
	return key


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _tour() -> void:
	SaveFile.path = SHOTS_SAVE
	Replay.last_path = SHOTS_REPLAY
	Replay.ghost_path = SHOTS_GHOST
	for path in [SHOTS_SAVE, SHOTS_REPLAY, SHOTS_GHOST]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
	var saved := {}
	for entry in Settings.SCHEMA:
		saved[entry["key"]] = Settings.value(entry["key"])
	Settings.set_value("tips", true)
	Settings.set_value("show_controls", true)
	Settings.set_value("reduced_motion", false)
	Settings.set_value("colorblind", false)

	_main = preload("res://scenes/main.tscn").instantiate()
	add_child(_main)
	await _wait(1.5)
	if _phase == 4:
		await _phase_four()
		_finish(saved)
		return
	if _phase == 5:
		await _phase_five()
		_finish(saved)
		return
	if _phase == 6:
		await _phase_six()
		_finish(saved)
		return
	if _phase == 7:
		await _phase_seven()
		_finish(saved)
		return
	await _shot("01_title")

	_main._start_run()
	await _wait(0.5)
	await _shot("02_intro")
	_main._begin_play()
	await _wait(0.3)
	await _shot("03_play_tip")
	var field: Node2D = _main._field
	field._try_wall(Vector2i(30, 16), false)
	await _wait(0.12)
	await _shot("04_growing")
	await _wait(1.2)
	field._try_wall(Vector2i(38, 8), true)
	await _wait(1.0)
	await _shot("05_captured")

	_main._pause()
	await _wait(0.3)
	await _shot("06_pause")
	_main._open_settings()
	await _wait(0.3)
	await _shot("07_settings")
	_main._close_settings()
	_main._resume()

	# A later stage with an active ability and Crossbeam, for the HUD columns.
	var run := Run.new(5)
	run.stage = 10
	run.upgrades = {"freeze": 1, "crossbeam": 1, "quick_build": 2}
	run.level = 7
	_main.run = run
	_main._begin_stage()
	_main._begin_play()
	await _wait(0.8)
	field._try_wall(Vector2i(24, 10), true)
	await _wait(0.1)
	await _shot("08_late_stage")

	Settings.set_value("colorblind", true)
	await _wait(0.6)
	await _shot("09_colorblind")
	Settings.set_value("colorblind", false)

	# The camera: zoom in at a point with the wheel, as a player would, then pan.
	for i in 6:
		_push_wheel(Vector2(760, 330))
	Input.parse_input_event(_key(KEY_D, true))
	await _wait(0.25)
	Input.parse_input_event(_key(KEY_D, false))
	await _wait(0.3)
	# The pointer over a cell's drawn centre must pick that cell.
	var cell := Vector2i(30, 12)
	var motion := InputEventMouseMotion.new()
	motion.position = field.cell_to_screen(Vector2(cell) + Vector2(0.5, 0.5))
	Input.parse_input_event(motion)
	await _wait(0.1)
	print("zoom %.2f, pointer on %s picks %s" % [field.iso.zoom(), cell, field.hover_cell])
	await _shot("09b_zoomed")
	field.iso.reset()

	Settings.set_value("show_controls", false)
	await _wait(0.2)
	await _shot("09c_controls_hidden")
	Settings.set_value("show_controls", true)

	_main.screen = _main.Screen.CLEAR
	run.pending_levels = 2
	_main._screens.show_clear(run, {"total": 1840, "captures": 1200, "combos": 0, "squeeze": 640, "clean": 0, "lives_gained": 1})
	await _wait(0.3)
	await _shot("09d_clear")
	_main._after_clear()
	await _wait(0.3)
	await _shot("10_pick")

	_main._screens.show_end(run, true, 123456, true)
	await _wait(0.3)
	await _shot("11_victory")

	# The pause screen with a build to show, and the modes and history pages.
	run.upgrades = {"freeze": 1, "crossbeam": 1, "quick_build": 2, "streak": 1, "greed": 3, "close_call": 1}
	_main.screen = _main.Screen.PLAYING
	_main._pause()
	await _wait(0.3)
	await _shot("11b_pause_build")
	_main._resume()
	_main._screens.show_modes()
	await _wait(0.3)
	await _shot("11c_modes")
	_main._screens.show_history()
	await _wait(0.3)
	await _shot("11d_history")
	# A Zen run on Relaxed, stage 3: its intro (with a goal) and HUD.
	Settings.set_value("difficulty", "relaxed")
	_main._start_run("zen")
	_main.run.stage = 3
	_main._begin_stage()
	await _wait(0.3)
	await _shot("11e_intro_goal")
	_main._begin_play()
	await _wait(0.5)
	await _shot("11f_zen_hud")
	# Text at 150% with the keyboard cursor on: the HUD, the settings and the pick screen.
	Settings.set_value("ui_scale", "1.5")
	Settings.set_value("keyboard_cursor", true)
	Input.parse_input_event(_key(KEY_RIGHT, true))
	Input.parse_input_event(_key(KEY_RIGHT, false))
	await _wait(0.3)
	await _shot("11g_hud_150")
	_main._pause()
	_main._open_settings()
	await _wait(0.3)
	await _shot("11h_settings_150")
	_main._close_settings()
	await _wait(0.2)
	await _shot("11i_pause_150")
	_main._resume()
	_main.screen = _main.Screen.PICK
	_main.run.pending_levels = 1
	_main.run.open_offer()
	_main._screens.show_pick(_main.run)
	await _wait(0.3)
	await _shot("11j_pick_150")
	Settings.set_value("ui_scale", "1.0")
	Settings.set_value("keyboard_cursor", false)
	Settings.set_value("difficulty", "normal")
	_main.run = run

	# Every floe shape, the first with its stage intro.
	for shape in FloeShape.ALL:
		run.shape_override = shape
		_main._begin_stage()
		if shape == FloeShape.CORNERS:
			await _wait(0.3)
			await _shot("12_shape_intro")
		_main._begin_play()
		await _wait(0.8)
		await _shot("13_shape_" + shape)

	# Meltwater: its first stage, intro and board.
	run.shape_override = ""
	run.stage = 4
	_main._begin_stage()
	await _wait(0.3)
	await _shot("14_meltwater_intro")
	_main._begin_play()
	await _wait(0.8)
	await _shot("15_meltwater")

	# Igloos and breathing holes: their first stages' intros, and stage 9's board with both.
	for stage_number in [3, 5]:
		run.stage = stage_number
		_main._begin_stage()
		await _wait(0.3)
		await _shot("16_terrain_intro_%d" % stage_number)
	run.stage = 9
	_main._begin_stage()
	_main._begin_play()
	await _wait(1.2)
	await _shot("17_igloos_holes")

	await _phase_two(run, field)
	await _phase_three(run)
	await _phase_four()
	await _phase_five()
	await _phase_six()
	await _phase_seven()

	_finish(saved)


## Puts the settings back as they were, drops the scratch save and quits.
func _finish(saved: Dictionary) -> void:
	for key in saved:
		Settings.set_value(key, saved[key])
	for path in [SHOTS_SAVE, SHOTS_REPLAY, SHOTS_GHOST]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
	get_tree().quit()


## Phase 2: each new creature and hazard's first intro and board, the hazards' marks in play,
## both palettes and reduced motion, the new actives, Survey, Diagonal Walls, fog and the new
## kinds of upgrade card.
func _phase_two(run: Run, field: Node2D) -> void:
	run.shape_override = ""
	run.upgrades = {}
	for stage_number in [2, 3, 5, 6, 7, 8, 9, 10, 11]:
		run.stage = stage_number
		_main._begin_stage()
		await _wait(0.3)
		await _shot("18_intro_%02d" % stage_number)
		_main._begin_play()
		await _wait(1.0)
		await _shot("19_board_%02d" % stage_number)
	var board: Board = run.board
	# Stage 8's leopard seal, bubbling up a hole.
	run.stage = 8
	_main._begin_stage()
	_main._begin_play()
	run.board.leopard_timer = Board.LEOPARD_WARN * 0.5
	await _wait(0.4)
	await _shot("20_leopard_warning")
	# Stage 10's fault line most of the way across, and a wall cracking on thin ice (stage 7).
	run.stage = 10
	_main._begin_stage()
	_main._begin_play()
	run.board.grid.extend_fault(run.board.grid.fault.size() - 4)
	await _wait(0.4)
	await _shot("21_fault")
	run.stage = 7
	_main._begin_stage()
	_main._begin_play()
	board = run.board
	var thin := board.grid.terrain_cells(Grid.TERRAIN_THIN)
	if not thin.is_empty():
		var cells := PackedVector2Array([thin[0]])
		board.grid.fill_cells(cells)
		board._crumbling.append({"wall_id": 99, "cells": cells, "at": board.time + Board.CRUMBLE_TIME})
	await _wait(0.4)
	await _shot("22_crumbling_tether")
	# Two actives, Bounty, Survey and Diagonal Walls on a busy stage; then the actives in use.
	run.stage = 12
	run.upgrades = {"two_slots": 1, "net": 1, "swap": 1, "bounty": 1, "survey": 1, "diagonal_walls": 1}
	_main._begin_stage()
	_main._begin_play()
	await _wait(0.6)
	board = run.board
	var motion := InputEventMouseMotion.new()
	motion.position = field.cell_to_screen(Vector2(22.5, 14.5))
	Input.parse_input_event(motion)
	field.diagonal = 1
	await _wait(0.3)
	await _shot("23_two_slots_survey_diagonal")
	board.use_active(Vector2(22.5, 14.5), 0)
	board.use_active(Vector2(22.5, 14.5), 1)
	await _wait(0.3)
	await _shot("24_net_swap")
	field._try_wall(Vector2i(22, 14), false)
	await _wait(0.4)
	await _shot("25_diagonal_wall")
	# Reduced motion and the colour-blind palette over the hazards.
	run.upgrades = {}
	run.stage = 11
	_main._begin_stage()
	_main._begin_play()
	Settings.set_value("reduced_motion", true)
	Settings.set_value("colorblind", true)
	await _wait(0.8)
	await _shot("26_hazards_reduced_colorblind")
	Settings.set_value("reduced_motion", false)
	Settings.set_value("colorblind", false)
	# Fog (a Phase 3 mutator; forced on here).
	run.board.fog = true
	await _wait(0.3)
	await _shot("27_fog")
	run.board.fog = false
	# The new card kinds: a trade-off, an evolution and a Legendary, with a synergy.
	run.stage = 7
	run.upgrades = {"quick_build": 3, "last_stretch": 1, "greed": 1}
	_main.screen = _main.Screen.PICK
	run.pending_levels = 1
	run.offer.assign(["blizzard_contract", "snowblower", "two_slots"])
	_main._screens.show_pick(run)
	await _wait(0.3)
	await _shot("28_pick_new_cards")
	Settings.set_value("colorblind", true)
	_main._screens.show_pick(run)
	await _wait(0.3)
	await _shot("29_pick_new_cards_colorblind")
	Settings.set_value("colorblind", false)


## Phase 3: the route map, each event, each boss's intro and its moment, a mutator's intro and
## the three Endless biomes, in both palettes and with reduced motion.
func _phase_three(run: Run) -> void:
	run.upgrades = {"quick_build": 2, "greed": 1, "net": 1}
	run.endless = false
	# The clear screen promising an event, then each event.
	run.stage = 6
	run.route = 0
	_main._begin_stage()
	_main.screen = _main.Screen.CLEAR
	run.pending_levels = 1
	_main._screens.show_clear(run, {"total": 960, "captures": 700, "combos": 0, "squeeze": 260, "clean": 0, "lives_gained": 0, "route_pick": false})
	await _wait(0.3)
	await _shot("30_clear_event_due")
	run.fish = 3
	_main.screen = _main.Screen.EVENT
	run.event = "trader"
	run.event_offer.assign(["stun", "survey", "two_slots"])
	_main._screens.show_event(run)
	await _wait(0.3)
	await _shot("31_event_trader")
	run.event = "gamble"
	run.event_offer.assign([run._gamble_prize()])
	_main._screens.show_event(run)
	await _wait(0.3)
	await _shot("32_event_gamble")
	run.event = "elder"
	run.event_offer.assign([])
	_main._screens.show_event(run)
	await _wait(0.3)
	await _shot("33_event_elder")
	run.event = ""
	# The route map after stage 5, both palettes; then the hard route's intro with its mutator.
	run.stage = 5
	_main.screen = _main.Screen.ROUTE
	_main._screens.show_route(run)
	await _wait(0.3)
	await _shot("34_route")
	Settings.set_value("colorblind", true)
	_main._screens.show_route(run)
	await _wait(0.3)
	await _shot("35_route_colorblind")
	Settings.set_value("colorblind", false)
	_main._on_route(1)
	await _wait(0.3)
	await _shot("36_intro_hard_route")
	_main._begin_play()
	await _wait(0.8)
	await _shot("37_board_hard_route")
	# The bosses: each intro and its moment.
	run.upgrades = {}
	run.route = 0
	run.stage = 4
	_main._begin_stage()
	await _wait(0.3)
	await _shot("38_boss_bull_intro")
	_main._begin_play()
	var bull: Ball = null
	for ball in run.board.balls:
		if ball.kind == Ball.Kind.BULL:
			bull = ball
	if bull:
		bull.velocity = Vector2(-absf(bull.velocity.length()), 0.0)
		_main._field._try_wall(Vector2i(maxi(2, int(bull.position.x) - 6), int(bull.position.y)), false)
	await _wait(0.5)
	await _shot("39_boss_bull")
	run.stage = 8
	_main._begin_stage()
	await _wait(0.3)
	await _shot("40_boss_leopard_intro")
	_main._begin_play()
	run.board.leopard_timer = Board.LEOPARD_WARN * 0.5
	await _wait(0.4)
	await _shot("41_boss_leopard")
	run.stage = 12
	_main._begin_stage()
	await _wait(0.3)
	await _shot("42_boss_storm_intro")
	_main._begin_play()
	for i in Board.STORM_WALLS:
		run.board._after_wall(900 + i, {"wall_cells": PackedVector2Array(), "solid": 1, "halves": 2, "ends": []})
	await _wait(0.6)
	await _shot("43_storm_warning")
	Settings.set_value("reduced_motion", true)
	Settings.set_value("colorblind", true)
	await _wait(0.3)
	await _shot("44_storm_warning_reduced_colorblind")
	Settings.set_value("reduced_motion", false)
	Settings.set_value("colorblind", false)
	await _wait(1.2)
	await _shot("45_storm_sank")
	# Endless: the three biomes' first intros and boards; the aurora with reduced motion and the
	# colour-blind palette too.
	run.endless = true
	var count := StageTable.count()
	for biome_start in [count + 1, count + 7, count + 13]:
		run.stage = biome_start
		_main._begin_stage()
		await _wait(0.3)
		await _shot("46_biome_intro_%s" % run.biome())
		_main._begin_play()
		await _wait(1.0)
		await _shot("47_biome_%s" % run.biome())
	Settings.set_value("reduced_motion", true)
	Settings.set_value("colorblind", true)
	await _wait(0.5)
	await _shot("48_biome_aurora_reduced_colorblind")
	Settings.set_value("reduced_motion", false)
	Settings.set_value("colorblind", false)
	run.endless = false
	Palette.biome = ""
	Palette.set_day(Palette.DAY)


## Phase 4: the title with a saved run, a leader and the ladder; the camp and each of its pages
## (field notes, bestiary, leaders, wardrobe), at 100% and 150%; a run's intro with its leader and
## rung; and the end screen with what the run earned.
func _phase_four() -> void:
	var progress: Progress = _main._progress
	progress.notes = 6
	progress.notes_earned = 20
	progress.unlocked.assign(["old_tricks", "new_actives", "cousins"])
	progress.stats = {"runs": 6, "wins": 1, "best_stage": 15, "goals": 11, "fish": 25, "huddled": 214, "dailies": 1}
	progress.wins = {"expedition": 1}
	progress.ladder = 1
	progress.beaten = {Bestiary.boss_id("bull"): 3}
	for stage_number in range(1, 9):
		var plan := StageTable.stage(stage_number)
		var kinds: Array = [Ball.Kind.BASIC]
		kinds.append_array(plan["kinds"])
		for id in Bestiary.on_stage(plan, kinds, plan.get("pools", 0)):
			progress.met[id] = int(progress.met.get(id, 0)) + 2
	progress.huddled = {Bestiary.kind_id(Ball.Kind.BASIC): 140, Bestiary.kind_id(Ball.Kind.EGG): 12}
	progress.leader = "digger"
	progress.wardrobe = {"hat": "top_hat", "scarf": "stripes", "parka": "fur", "igloo": "blue"}
	_main._apply_wardrobe()
	Settings.set_value("difficulty", "expedition_1")
	# A saved run to continue, on the title.
	var saved := Run.new(77, "expedition_1")
	saved.start_with_leader("digger")
	saved.stage = 5
	saved.score = 48210
	_main.run = saved
	_main._save_run("between")
	_main._show_title()
	await _wait(0.5)
	await _shot("50_title_continue_leader")
	# A higher rung's rule line, at 150%: the longest the title gets.
	progress.ladder = 2
	Settings.set_value("difficulty", "expedition_2")
	Settings.set_value("ui_scale", "1.5")
	_main._show_title()
	await _wait(0.5)
	await _shot("50b_title_rung_150")
	Settings.set_value("ui_scale", "1.0")
	progress.ladder = 1
	Settings.set_value("difficulty", "expedition_1")
	var screens: CanvasLayer = _main._screens
	for scale_text in ["1.0", "1.5"]:
		Settings.set_value("ui_scale", scale_text)
		var tag := "" if scale_text == "1.0" else "_150"
		screens.show_camp()
		await _wait(0.3)
		await _shot("51_camp" + tag)
		screens.show_unlocks()
		await _wait(0.3)
		await _shot("52_field_notes" + tag)
		screens.show_bestiary()
		await _wait(0.6)
		await _shot("53_bestiary" + tag)
		screens.show_leaders()
		await _wait(0.3)
		await _shot("54_leaders" + tag)
		screens.show_wardrobe()
		await _wait(0.6)
		await _shot("55_wardrobe" + tag)
	Settings.set_value("ui_scale", "1.0")
	# The bestiary on a boss, and on one not met yet.
	screens.show_bestiary()
	await _wait(0.2)
	for node in screens.find_children("*", "Button", true, false):
		if node.get_meta("bestiary", "") == Bestiary.boss_id("bull"):
			(node as Button).grab_focus()
	await _wait(0.5)
	await _shot("56_bestiary_boss")
	# Continue: the saved run picks up at its route.
	_main._continue_run()
	await _wait(0.4)
	await _shot("57_continued_route")
	_main._on_route(0)
	await _wait(0.4)
	await _shot("58_intro_leader_rung")
	_main._begin_play()
	await _wait(1.0)
	await _shot("59_board_wardrobe")
	_main.screen = _main.Screen.OVER
	_main._screens.show_end(saved, false, 48210, false, {"notes": 7, "unlocked": ["Leader: Old Salt", "Hat: Top hat"]})
	await _wait(0.3)
	await _shot("60_end_rewards")
	Settings.set_value("difficulty", "normal")
	_main._clear_saved_run()


## Phase 5: the title's Weekly challenge, the modes page, puzzle floes (list, intro, board,
## result, pause), the floe editor and its test play, hot-seat versus and co-op.
func _phase_five() -> void:
	var screens: CanvasLayer = _main._screens
	var field: Node2D = _main._field
	_main._show_title()
	await _wait(0.5)
	await _shot("70_title_weekly")
	screens.show_modes()
	await _wait(0.3)
	await _shot("71_modes")
	# Some stars already, so the list shows all three looks.
	_main._puzzle_stars.merge({Puzzles.id(0): {"stars": 3, "walls": 1}, Puzzles.id(1): {"stars": 2, "walls": 4},
		Puzzles.id(2): {"stars": 1, "walls": 9}, Puzzles.id(3): {"stars": 3, "walls": 2}}, true)
	screens.puzzle_stars = _main._puzzle_stars
	screens.show_puzzles()
	await _wait(0.3)
	await _shot("72_puzzles")
	var court := 17
	_main._start_puzzle(court)
	await _wait(0.4)
	await _shot("73_puzzle_intro")
	_main._begin_play()
	await _wait(1.2)
	await _shot("74_puzzle_board")
	_main._pause()
	await _wait(0.3)
	await _shot("75_puzzle_pause")
	_main._resume()
	_main.run.board.walls_started = Puzzles.par(court) + 1
	_main._show_floe_result(true)
	await _wait(0.4)
	await _shot("76_puzzle_result")

	# The editor, on a puzzle's floe, then with something wrong.
	_main._show_title()
	_main._open_editor()
	_main._editor.load_layout(Puzzles.layout(court))
	_main._editor.tool = "creature"
	await _wait(0.5)
	await _shot("77_editor")
	var floe: FloeLayout = _main._editor.layout
	floe.place_hole(Vector2i(6, 4))
	_main._editor.rules_changed()
	await _wait(0.3)
	await _shot("78_editor_problem")
	floe.remove_at(Vector2i(6, 4))
	floe.name = "Court of the emperors"
	floe.par = 6
	_main._editor.rules_changed()
	_main._test_floe()
	await _wait(0.4)
	await _shot("79_custom_intro")
	_main._begin_play()
	_main.run.board.walls_started = 7
	_main._show_floe_result(true)
	await _wait(0.4)
	await _shot("80_custom_result")

	# Hot-seat versus: the intro, the board mid-match (orange to play) and the result.
	_main._start_versus(4)
	await _wait(0.4)
	await _shot("81_versus_intro")
	_main._begin_play()
	var versus: Versus = _main.run.versus
	versus.scores = [1840, 2210] as Array[int]
	versus.walls = [3, 3] as Array[int]
	versus.breaks = [1, 0] as Array[int]
	versus.turn = 1
	versus.turns = 4
	versus.walls_this_turn = 1
	await _wait(1.2)
	await _shot("82_versus_hud")
	_main._show_floe_result(true)
	await _wait(0.4)
	await _shot("83_versus_result")

	# Co-op: both crews digging at once.
	_main._start_run("coop")
	await _wait(0.4)
	await _shot("84_coop_intro")
	_main._begin_play()
	await _wait(0.5)
	field._try_wall(Vector2i(16, 16), false, 0)
	field.key_cell = Vector2i(34, 12)
	field._try_wall(Vector2i(34, 12), false, 1, false)
	await _wait(0.8)
	await _shot("85_coop_hud")

	# The Weekly challenge's intro: its mutators on the first floe.
	_main._start_run("weekly")
	await _wait(0.4)
	await _shot("86_weekly_intro")
	_main._show_title()


## Phase 6: the live title floe; the day from dawn to the aurora (both palettes at night); a lost
## mitten in flight and the crew slumping; a crew cheering; a windy stage's blown snow and
## Midnight's haze; a whale breaching and orcas passing; and the victory colony gathering and
## asleep, with reduced motion too.
func _phase_six() -> void:
	var field: Node2D = _main._field
	_main._show_title()
	await _wait(1.5)
	await _shot("90_title_live")
	var run := Run.new(6)
	_main.run = run
	for stage_number in [1, 6, 9, 12]:
		run.stage = stage_number
		_main._begin_stage()
		_main._begin_play()
		await _wait(0.8)
		await _shot("91_day_stage_%02d" % stage_number)
	Settings.set_value("colorblind", true)
	await _wait(0.4)
	await _shot("92_aurora_colorblind")
	Settings.set_value("colorblind", false)
	# Stage 6 is windy: the snow blows along the wind. Then the same floe at Midnight.
	run.stage = 6
	_main._begin_stage()
	_main._begin_play()
	await _wait(1.0)
	await _shot("93_weather_windy")
	field.weather = StageTable.weather({}, ["midnight"])
	await _wait(0.5)
	await _shot("94_weather_midnight")
	# A wall broken: the mitten leaves the HUD for the floe, and the crew slumps at the tip.
	run.stage = 2
	_main._begin_stage()
	_main._begin_play()
	await _wait(0.5)
	field._emit({"type": "half_broken", "wall_id": -1, "rect": Rect2(20, 8, 1, 9), "spared": false,
		"costs_life": true, "kind": Ball.Kind.BASIC, "at": Vector2(20.5, 16.5)})
	await _wait(0.3)
	await _shot("95_mitten_flight")
	await _wait(0.7)
	await _shot("96_mitten_landed_slump")
	# A capture: the crew at the wall's tip cheers.
	field._crew_poses.append({"at": Vector2(30.5, 12.5), "pose": "cheer", "color": field._crew_color(0), "t0": field._now})
	await _wait(0.25)
	await _shot("97_crew_cheer")
	# Sea life: jump the effect clock to a breach and to a passing pod.
	var t := 0.0
	while t < 2000.0 and not (SeaLife.whale(t, Sea.FLOE).get("u", -1.0) > 0.45 and SeaLife.whale(t, Sea.FLOE).get("u", -1.0) < 0.5):
		t += 0.05
	field._now = t
	await _wait(0.1)
	await _shot("98_whale_breach")
	t = 0.0
	while t < 2000.0 and SeaLife.orcas(t, Sea.FLOE).is_empty():
		t += 0.5
	field._now = t + SeaLife.ORCA_TIME * 0.5
	await _wait(0.1)
	await _shot("99_orcas")
	# The victory: the colony gathers under the aurora, then sleeps in its huddle.
	_main._show_end(true)
	await _wait(1.0)
	await _shot("100_victory_gathering")
	await _wait(9.0)
	await _shot("101_victory_asleep")
	Settings.set_value("reduced_motion", true)
	_main._show_end(true)
	await _wait(0.6)
	await _shot("102_victory_reduced")
	Settings.set_value("reduced_motion", false)
	Palette.biome = ""
	Palette.set_day(Palette.DAY)
	_main._show_title()



## Phase 7: high-contrast creatures (off, then on, close up, in both palettes).
func _phase_seven() -> void:
	var field: Node2D = _main._field
	var run := Run.new(7)
	_main.run = run
	run.stage = 10
	_main._begin_stage()
	_main._begin_play()
	await _wait(0.6)
	field.iso.zoom_at(Vector2(640, 380), 2.2)
	field._camera_moved()
	await _wait(0.4)
	await _shot("110_contrast_off")
	Settings.set_value("high_contrast", true)
	await _wait(0.3)
	await _shot("111_contrast_on")
	Settings.set_value("colorblind", true)
	await _wait(0.3)
	await _shot("112_contrast_colorblind")
	Settings.set_value("colorblind", false)
	Settings.set_value("high_contrast", false)
	# Sound captions, and edge cues for a break and a lock off the zoomed-in view.
	Settings.set_value("sound_captions", true)
	field.iso.zoom_at(field.cell_to_screen(Vector2(6, 6)), 2.0)
	field._camera_moved()
	field._emit({"type": "half_broken", "wall_id": -1, "rect": Rect2(40, 20, 1, 6), "spared": false,
		"costs_life": true, "kind": Ball.Kind.BASIC, "at": Vector2(40.5, 23.0)})
	field._emit({"type": "pen_locked", "region": 0, "area": 20, "limit": 30.0, "cell": Vector2i(44, 4), "wall_id": -1, "domino": false})
	Audio.play("near_miss")
	await _wait(0.5)
	await _shot("113_captions_edge_cues")
	Settings.set_value("ui_scale", "1.5")
	await _wait(0.2)
	await _shot("114_captions_150")
	Settings.set_value("ui_scale", "1.0")
	Settings.set_value("sound_captions", false)
	field.refit()
	# The share card: the end screen's button, and the card itself, won and lost.
	run = Run.new(12345, "expedition", "daily")
	run.stage = 9
	run.score = 48210
	run.leader = "digger"
	run.upgrades = {"quick_build": 3, "crossbeam": 1, "freeze": 1, "streak": 1, "long_handles": 2, "blizzard_contract": 1, "snowblower": 1}
	_main.run = run
	_main._show_end(false)
	await _wait(0.6)
	await _shot("115_end_share_button")
	var screens: CanvasLayer = _main._screens
	var lost: Image = await ShareCardView.render(screens, ShareCard.content(run, false))
	lost.save_png(_out.path_join("116_share_card_lost.png"))
	print("saved 116_share_card_lost")
	run.mode = "standard"
	run.stage = 13
	for id in ["last_stretch", "twin_crews", "overflow", "insurance", "survey", "fish_scent", "bounty", "domino", "igloo", "reinforced", "slow_tip", "drowsy", "crowd_warmth", "close_shave", "huddle_instinct", "whistle", "net", "rewind", "two_slots", "diagonal_walls"]:
		run.upgrades[id] = 1
	var won: Image = await ShareCardView.render(screens, ShareCard.content(run, true))
	won.save_png(_out.path_join("117_share_card_won.png"))
	print("saved 117_share_card_won")
	await _replay_shots()


## Replays and ghosts: today's Daily Floe played by the bot (sped up), its replay watched from the end
## screen, then a second Daily Floe run with the first one's walls as a ghost.
func _replay_shots() -> void:
	var field: Node2D = _main._field
	_main._daily_best = {}  # so this run is today's best and leaves a ghost
	_main._start_run("daily")
	_main._begin_play()
	var bot := Bot.new("expert", 99)
	bot.begin(_main.run.board)
	var act := func() -> void: bot.update()
	field.stepped_once.connect(act)
	Engine.time_scale = 4.0
	var waited := 0.0
	while _main.run.board.state == Board.State.PLAYING and waited < 30.0:
		await _wait(0.25)
		waited += 0.25
	await _wait(1.5)
	Engine.time_scale = 1.0
	field.stepped_once.disconnect(act)
	_main._show_end(false)
	await _wait(0.5)
	await _shot("118_end_watch_button")
	_main._watch_replay()
	await _wait(2.5)
	await _shot("119_replay_playing")
	Input.parse_input_event(_key(KEY_F, true))
	Input.parse_input_event(_key(KEY_F, false))
	await _wait(0.3)
	await _shot("120_replay_faster")
	Input.parse_input_event(_key(KEY_ESCAPE, true))
	Input.parse_input_event(_key(KEY_ESCAPE, false))
	await _wait(0.5)
	await _shot("121_replay_stopped")
	# A new Daily Floe run: the first one's walls show faintly as they went up.
	_main._start_run("daily")
	_main._begin_play()
	_main._tutorial = null
	field.tip = ""
	Engine.time_scale = 4.0
	await _wait(8.0)
	Engine.time_scale = 1.0
	await _shot("122_daily_ghost")
	_main._show_title()
	await _touch_shots()


## A finger on the screen, as the web build gets it from a phone (index 0 also arrives as a mouse).
func _touch(index: int, at: Vector2, pressed: bool) -> void:
	var touch := InputEventScreenTouch.new()
	touch.index = index
	touch.position = at
	touch.pressed = pressed
	Input.parse_input_event(touch)


func _touch_drag(index: int, at: Vector2, relative: Vector2) -> void:
	var drag := InputEventScreenDrag.new()
	drag.index = index
	drag.position = at
	drag.relative = relative
	Input.parse_input_event(drag)


## A shot as a phone held sideways shows it: the game's 16:9 picture letterboxed into 844 x 390
## (an iPhone's screen in CSS pixels), so text and buttons are judged at the size a thumb meets.
func _phone_shot(file_name: String) -> void:
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	image.convert(Image.FORMAT_RGB8)
	image.resize(693, 390, Image.INTERPOLATE_LANCZOS)
	var phone := Image.create_empty(844, 390, false, Image.FORMAT_RGB8)
	phone.fill(Color.BLACK)
	phone.blit_rect(image, Rect2i(Vector2i.ZERO, image.get_size()), Vector2i((844 - 693) / 2, 0))
	phone.save_png(_out.path_join(file_name + ".png"))
	print("saved ", file_name)


## The centre of an on-screen touch button, on the canvas.
func _button_at(field: Node2D, button: String) -> Vector2:
	var rect: Array = field.touch_state()["buttons"].get(button, [0, 0, 0, 0])
	return Vector2(rect[0] + rect[2] * 0.5, rect[1] + rect[3] * 0.5)


## Touch and phones: the interface at 150% (a phone's default), the touch HUD, a tap digging, a
## held finger's Snow Cross, a pinch, an armed active, the pause menu and title at phone size, and
## the card asking for the phone sideways.
func _touch_shots() -> void:
	var field: Node2D = _main._field
	Settings.set_value("ui_scale", "1.5")
	Settings.set_value("tips", true)
	await _wait(0.3)
	_touch(0, Vector2(640, 600), true)  # the first touch, on the title: touch from here on
	_touch(0, Vector2(640, 600), false)
	await _wait(0.2)
	await _phone_shot("123_phone_title")
	var run := Run.new(7)
	_main.run = run
	_main._begin_stage()
	_main._begin_play()
	await _wait(0.8)
	await _phone_shot("124_phone_play")
	# A finger resting on open ice previews the wall; lifting digs it.
	var board: Board = run.board
	var target: Vector2 = field.cell_to_screen(Vector2(10.5, 12.5))
	var before := board.walls_started
	_touch(0, target, true)
	await _wait(0.25)
	await _phone_shot("125_phone_press_preview")
	_touch(0, target, false)
	await _wait(0.3)
	print("tap dug a wall: ", board.walls_started > before)
	_touch(0, _button_at(field, "turn"), true)
	_touch(0, _button_at(field, "turn"), false)
	await _wait(0.3)
	await _phone_shot("126_phone_turned")
	# Two fingers spread: the view zooms between them.
	_touch(0, Vector2(560, 400), true)
	_touch(1, Vector2(720, 400), true)
	for i in 8:
		_touch_drag(1, Vector2(720 + (i + 1) * 15, 400), Vector2(15, 0))
		_touch_drag(0, Vector2(560 - (i + 1) * 15, 400), Vector2(-15, 0))
		await get_tree().process_frame
	_touch(1, Vector2(840, 400), false)
	_touch(0, Vector2(440, 400), false)
	await _wait(0.3)
	await _phone_shot("127_phone_pinched")
	field.refit()
	# Snow Cross and two actives: a held finger closes its ring, the Net's button arms it.
	run = Run.new(7)
	_main.run = run
	run.stage = 3
	run.upgrades = {"crossbeam": 1, "two_slots": 1, "net": 1, "freeze": 1}
	_main._begin_stage()
	_main._begin_play()
	await _wait(0.8)
	board = run.board
	target = field.cell_to_screen(Vector2(14.5, 10.5))
	_touch(0, target, true)
	await _wait(Gestures.LONG_PRESS * 0.7)
	await _phone_shot("128_phone_long_press")
	await _wait(Gestures.LONG_PRESS * 0.5)
	_touch(0, target, false)
	print("long press dug a cross: ", board.halves.size() >= 4)
	await _wait(0.4)
	var net := "active0" if board.slot_id(0) == "net" else "active1"
	_touch(0, _button_at(field, net), true)
	_touch(0, _button_at(field, net), false)
	await _wait(0.3)
	await _phone_shot("129_phone_active_armed")
	_touch(0, _button_at(field, "pause"), true)
	_touch(0, _button_at(field, "pause"), false)
	await _wait(0.4)
	await _phone_shot("130_phone_pause")
	# Held upright: the card over everything.
	var window := DisplayServer.window_get_size()
	DisplayServer.window_set_size(Vector2i(405, 720))
	await _wait(0.5)
	await _shot("131_phone_portrait")
	DisplayServer.window_set_size(window)
	await _wait(0.5)
	_main._show_title()
	field.touch_mode = false
	Settings.set_value("ui_scale", "1.0")
