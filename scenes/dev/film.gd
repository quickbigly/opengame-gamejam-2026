extends Node
## Films a run played by the bot, for a gameplay video. The bot (TestHooks autoplay, advise
## only) decides; this script does what it says with real pushed mouse and key events, and draws
## a cursor so a viewer can see each click. It also clicks through the menus. Run it under
## Godot's Movie Maker, which steps the game by exactly 1/fps per frame (`dev -Film --seed=7`):
##
##   godot --path . --write-movie <out>/frame.png --fixed-fps 60 res://scenes/dev/film.tscn \
##     -- --autoplay=average --persona=film --quiet --seed=N [--until=STAGE]
##
## --until=N ends the film after stage N's clear screen (default: the whole run).
## --sound-log=PATH writes each effect played as "frame<TAB>name" lines; --sfx-only mutes the
## Music bus (for the sound showcase, build/video/iced-in-sounds.mp4). It restores the
## player's settings, best score and run log as it found them.

const Main := preload("res://scripts/main.gd")
## Seconds of play after which a stage counts as stuck and the film stops.
const STAGE_LIMIT := 150.0
## Seconds on one menu screen after which the film stops: its click isn't landing.
const MENU_LIMIT := 30.0
const BEST_FILES := ["user://save.cfg", "user://runs.jsonl"]
## Upgrades it prefers, so the film shows the ones that look different; then the strongest.
const PREFER := ["crossbeam", "repel", "twin_crews", "freeze", "hardened_tip", "thick_air", "quick_build",
	"close_call", "spare", "last_stretch", "study", "greed", "second_wind", "reroll", "auto_lock",
	"snug_reward", "chain", "stun", "shrink", "loose_fit"]

var _main: Node
var _field: Node2D
var _until := 999
var _cursor: Cursor
var _saved_settings := {}
var _saved_files := {}
var _frame := 0
var _pauses := 0
var _last_screen := -1
var _screen_since := 0

# The pointer glides to where the bot plans to click, arriving on the board-time it clicks.
var _from := Vector2(640, 420)
var _to := Vector2(640, 420)
var _t0 := 0.0
var _t1 := 0.0
var _plan_seen := {}
var _last_advice := 0
var _busy := false
var _done := false
var _looked_over := false
var _sound_log: FileAccess


class Cursor extends Node2D:
	var rings: Array = []  # [position, age, colour]

	func _process(delta: float) -> void:
		for ring in rings:
			ring[1] += delta
		rings = rings.filter(func(ring: Array) -> bool: return ring[1] < 0.35)
		queue_redraw()

	func ring(color: Color) -> void:
		rings.append([position, 0.0, color])

	func _draw() -> void:
		for ring in rings:
			var k: float = ring[1] / 0.35
			draw_arc(to_local(ring[0]), 6.0 + 22.0 * k, 0.0, TAU, 32, Color(ring[2], 1.0 - k), 3.0)
		var arrow := PackedVector2Array([Vector2(0, 0), Vector2(0, 22), Vector2(6, 17), Vector2(10, 26),
			Vector2(14, 24), Vector2(10, 16), Vector2(17, 16)])
		draw_colored_polygon(arrow, Color.WHITE)
		arrow.append(Vector2.ZERO)
		draw_polyline(arrow, Color(0.05, 0.06, 0.1), 1.6)


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--until="):
			_until = arg.trim_prefix("--until=").to_int()
		elif arg.begins_with("--sound-log="):
			_sound_log = FileAccess.open(arg.trim_prefix("--sound-log="), FileAccess.WRITE)
			Audio.played.connect(func(sound_name: String) -> void:
				_sound_log.store_line("%d\t%s" % [_frame, sound_name]))
		elif arg == "--sfx-only":
			AudioServer.set_bus_mute(AudioServer.get_bus_index("Music"), true)
	for entry in Settings.SCHEMA:
		_saved_settings[entry["key"]] = Settings.value(entry["key"])
	for path in BEST_FILES:
		_saved_files[path] = FileAccess.get_file_as_bytes(path) if FileAccess.file_exists(path) else null
	Settings.set_value("tips", false)
	Settings.set_value("reduced_motion", false)
	Settings.set_value("colorblind", false)
	assert(TestHooks.autoplay != "", "film needs --autoplay=<tier>")

	_main = preload("res://scenes/main.tscn").instantiate()
	add_child(_main)
	_field = _main._field
	var layer := CanvasLayer.new()
	layer.layer = 100
	add_child(layer)
	_cursor = Cursor.new()
	_cursor.position = _from
	layer.add_child(_cursor)
	_direct.call_deferred()


## Only this script's events reach the game, so a real mouse over the window changes nothing.
func _input(event: InputEvent) -> void:
	if not _busy and (event is InputEventMouse or event is InputEventKey):
		get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	_frame += 1
	if _main.screen != _last_screen:
		_last_screen = _main.screen
		_screen_since = _frame
		print("frame %d (%.1f s): %s, stage %d" % [_frame, _frame / 60.0, Main.Screen.keys()[_last_screen], _main.run.stage if _main.run else 0])
	if _main.screen == Main.Screen.PAUSED:
		_pauses += 1  # the window lost focus; the film never pauses on purpose
		_main._resume()
	if _main.screen not in [Main.Screen.PLAYING, Main.Screen.ENDING, Main.Screen.OVER] \
			and (_frame - _screen_since) / 60.0 > MENU_LIMIT:
		_finish(1, "stuck on %s for %d s; the button isn't where the film clicks" % [Main.Screen.keys()[_main.screen], MENU_LIMIT])
		return
	if _main.screen != Main.Screen.PLAYING or _main._advisor == null:
		return
	var board: Board = _field.board
	if board.time > STAGE_LIMIT:
		_finish(1, "stage %d still going after %d s of play; the bot's clicks aren't landing" % [_main.run.stage, STAGE_LIMIT])
		return
	var plan: Dictionary = _main._advisor._plan
	if not plan.is_empty() and plan != _plan_seen:
		_plan_seen = plan
		_glide(_cell_point(plan["cell"]), board.time, plan["at"] - Board.STEP)
		if plan["vertical"] != _field.vertical:
			_push_button(MOUSE_BUTTON_RIGHT)
	if board.time < _t1:
		var k := clampf((board.time - _t0) / maxf(_t1 - _t0, 0.001), 0.0, 1.0)
		_move(_from.lerp(_to, k * k * (3.0 - 2.0 * k)))
	for entry: Dictionary in _main._advisor.advice:
		if entry["id"] <= _last_advice:
			continue
		_last_advice = entry["id"]
		if entry["kind"] == "wall":
			_move(_cell_point(entry["cell"]))
			if entry["vertical"] != _field.vertical:
				_push_button(MOUSE_BUTTON_RIGHT)
			_push_button(MOUSE_BUTTON_LEFT, entry["cross"])
		else:
			_move(_field.cell_to_screen(entry["at"]))
			_push_key(KEY_Q)
			_cursor.ring(Palette.c("frozen"))
		_t1 = 0.0


func _cell_point(cell: Vector2i) -> Vector2:
	return _field.cell_to_screen(Vector2(cell) + Vector2(0.5, 0.5))


func _glide(to: Vector2, t0: float, t1: float) -> void:
	_from = _cursor.position
	_to = to
	_t0 = t0
	_t1 = maxf(t1, t0 + 0.05)


func _move(at: Vector2) -> void:
	_cursor.position = at
	var motion := InputEventMouseMotion.new()
	motion.position = at
	motion.global_position = at
	_push(motion)


func _push(event: InputEvent) -> void:
	_busy = true
	get_viewport().push_input(event)
	_busy = false


func _push_button(button: MouseButton, shift := false) -> void:
	for pressed in [true, false]:
		var click := InputEventMouseButton.new()
		click.button_index = button
		click.pressed = pressed
		click.shift_pressed = shift
		click.position = _cursor.position
		click.global_position = _cursor.position
		_push(click)
	_cursor.ring(Color.WHITE if button == MOUSE_BUTTON_LEFT else Palette.c("xp"))


func _push_key(key: Key) -> void:
	for pressed in [true, false]:
		var press := InputEventKey.new()
		press.keycode = key
		press.physical_keycode = key
		press.pressed = pressed
		_push(press)


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


## Glides the pointer to a point over `seconds` of engine time.
func _travel(to: Vector2, seconds := 0.45) -> void:
	var from := _cursor.position
	var t := 0.0
	while t < seconds:
		await get_tree().process_frame
		t += get_process_delta_time()
		var k := clampf(t / seconds, 0.0, 1.0)
		_move(from.lerp(to, k * k * (3.0 - 2.0 * k)))


## Moves to the menu button whose text starts with `text` (or the card for `upgrade`) and clicks it.
func _press(text: String, upgrade := "") -> void:
	var target: Dictionary = {}
	for control: Dictionary in _main._screens.controls():
		var label: String = control.get("text", "")
		if (upgrade != "" and control.get("upgrade", "") == upgrade) or (upgrade == "" and text != "" and label.begins_with(text)):
			target = control
			break
	if target.is_empty():
		_finish(1, "no control " + text + upgrade)
		return
	var rect: Array = target["rect"]
	await _travel(Vector2(rect[0] + rect[2] * 0.5, rect[1] + rect[3] * 0.55))
	await _wait(0.2)
	_push_button(MOUSE_BUTTON_LEFT)


func _choose_upgrade() -> String:
	var run: Run = _main.run
	var best := ""
	var best_key := -INF
	for id: String in run.offer:
		var rank := PREFER.find(id)
		var key := -float(rank if rank >= 0 else PREFER.size())
		if Upgrades.is_active(id) and run.active() != "" and run.active() != id:
			key -= 100.0  # keep the active it has
		if key > best_key:
			best_key = key
			best = id
	return best


func _direct() -> void:
	await _wait(2.5)
	await _press("Start run")
	while not _done:
		await get_tree().process_frame
		match _main.screen:
			Main.Screen.INTRO:
				await _wait(2.2 if _main.run.stage == 1 else 1.4)
				await _press("Start stage")
			Main.Screen.CLEAR:
				await _wait(2.4)
				if _main.run.stage >= _until:
					await _wait(0.6)
					break
				await _press("Pick upgrade" if _main.run.pending_levels > 0 else "Next stage")
			Main.Screen.PICK:
				await _wait(1.0)
				if not _looked_over:  # look over each card once, as a person does at first
					_looked_over = true
					for id: String in _main.run.offer.duplicate():
						await _press_hover(id)
				await _press("", _choose_upgrade())
				await _wait(0.4)
			Main.Screen.OVER:
				await _wait(5.0)
				break
	_finish(0, "")


## Puts the player's settings, best score and run log back, then quits with `code`.
func _finish(code: int, error: String) -> void:
	if _done:
		return
	_done = true
	if error != "":
		push_error("film: " + error)
	if _sound_log:
		_sound_log.close()
	print("film done: frames %d, stage %d, score %d, pauses %d" % [_frame, _main.run.stage, _main.run.score, _pauses])
	for key in _saved_settings:
		Settings.set_value(key, _saved_settings[key])
	for path: String in _saved_files:
		var bytes: Variant = _saved_files[path]
		if bytes == null:
			if FileAccess.file_exists(path):
				DirAccess.remove_absolute(path)
		else:
			FileAccess.open(path, FileAccess.WRITE).store_buffer(bytes)
	get_tree().quit(code)


func _press_hover(upgrade: String) -> void:
	for control: Dictionary in _main._screens.controls():
		if control.get("upgrade", "") == upgrade:
			var rect: Array = control["rect"]
			await _travel(Vector2(rect[0] + rect[2] * 0.5, rect[1] + rect[3] * 0.55), 0.35)
			await _wait(0.5)
			return
