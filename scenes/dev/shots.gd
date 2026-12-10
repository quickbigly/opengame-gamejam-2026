extends Node
## A scripted tour of the game's screens that saves a screenshot of each, for checking the look
## without playing. Leaves the player's saved settings as it found them (it doesn't save scores).
##   dev -Shots --out=C:/some/folder

var _out := "user://shots"
var _main: Node


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = arg.trim_prefix("--out=")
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

	for key in saved:
		Settings.set_value(key, saved[key])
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
