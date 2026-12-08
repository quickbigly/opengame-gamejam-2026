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

	for key in saved:
		Settings.set_value(key, saved[key])
	get_tree().quit()
