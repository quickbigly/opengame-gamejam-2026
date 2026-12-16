extends Node2D
## Shows a Board: steps it at a fixed rate, plays the board's sounds and takes wall input. The
## board itself (floor, cells, walls, creatures) is 3D, seen through a fixed isometric camera
## (iso_board.gd, IsoProjection); this node draws the HUD, the marks and the effects on top, at
## projected points. Every board event is re-emitted as board_event for the run.
##
## Effects run on wall-clock time, so they keep fading while the board is held by a hit-stop or
## a pause. Reduced motion (Settings) turns off shake, particles, rings, the capture sweep's
## stagger and the moving stripes; fades stay.
##
## Modes (Phase 5): in co-op the mouse digs for the blue crew and the keyboard cursor for the
## orange one, each with its own direction and wall slot; in hot-seat versus each wall is dug by
## the crew whose turn it is. Both colour every wall by its crew. Puzzle and custom floes show
## their walls against par; versus shows both crews' scores and whose turn it is.

signal board_event(event: Dictionary)
## The player switched the wall direction.
signal turned
## The board advanced one step (for a test autoplayer; see TestHooks).
signal stepped_once
## An on-screen touch button the game (main.gd) answers: "pause", "tip" (the tip box: hide tips),
## "replay_stop" or "replay_speed".
signal touch_button(button: String)

## Where the board fits at the default zoom: the whole canvas but a strip along the top for
## the HUD's readings. The HUD's other parts sit in the corners the floe leaves empty.
const FIT_AREA := Rect2(16, 56, 1248, 652)
## Roughly a cell's size on the canvas at the default zoom, for nearness tests.
const CELL := 20.0
const MAX_STEPS_PER_FRAME := 12
## Under the stepped clock (TestHooks), the most board steps run in one frame.
const STEPPED_MAX_PER_FRAME := 240

## Seconds the board holds still after a wall breaks, and for a beat after a near miss.
const HIT_STOP := 0.09
const NEAR_MISS_STOP := 0.06
## The last huddle: the camera eases in this much over this long, toward it.
const FINAL_ZOOM := 1.1
const FINAL_ZOOM_TIME := 0.6
## Combo callouts by how many spaces one wall packed (2, 3, 4 or more).
const COMBO_WORDS := ["Double!", "Triple!", "Avalanche!"]
const SHAKE_BREAK := 7.0
const SHAKE_DECAY := 30.0
## The capture sweep: each cell lights this long after the one before it, by distance from
## where the wall started, up to SWEEP_MAX, then fades into the wall colour over SWEEP_FADE.
const SWEEP_PER_CELL := 0.014
const SWEEP_MAX := 0.45
const SWEEP_FADE := 0.35
const SNAP_TIME := 0.32
const LOCK_PULSE := 0.9
const FLASH_MAX := 0.14
## Pitch steps (semitones) for each pen that locks in a stage: a rising pentatonic run.
const LOCK_STEPS := [0, 2, 4, 7, 9, 12, 14, 16, 19, 21, 24]
## A growing half warns (a pulsing outline) while a free ball is this close, in cells.
const DANGER_CELLS := 2.0
## The camera: zoom per wheel notch, and key panning speed in canvas pixels a second.
const ZOOM_STEP := 1.12
const PAN_SPEED := 700.0
## The keyboard cursor (Settings' "Arrow keys aim") keeps this far inside the window; the view
## pans to follow it past that.
const CURSOR_MARGIN := 90.0
## Touch: the on-screen Turn button's side, and the smaller Pause button's, in HUD units (the HUD
## is drawn scaled by Text size, which small screens start at 150%).
const TOUCH_BUTTON := 76.0
const TOUCH_SMALL := 56.0
## Actives a tap on their button only arms: the next tap on the floe says where they go.
const AIMED_ACTIVES := ["repel", "whistle", "net", "ice_block", "swap"]
## Survey's path preview: how far ahead, how often it's worked out, how fine its steps.
const SURVEY_AHEAD := 1.0
const SURVEY_EVERY := 0.1
const SURVEY_DT := 1.0 / 60.0
## Fog: how far the lantern round the pointer reaches, in cells.
const FOG_RADIUS := 8.0

var board: Board
## The run the board belongs to, for the HUD. Null on the title screen.
var run: Run
## Whether the board is stepped.
var running := false
## Whether clicks and keys build walls.
var input_enabled := false
var vertical := false
## With Diagonal Walls, 1 or 2 when the next wall runs on a diagonal (Board.wall_directions).
var diagonal := 0
## Co-op: the keyboard crew's own direction (the mouse crew's is `vertical` and `diagonal`).
var key_vertical := true
var key_diagonal := 0
var hover_cell := Vector2i(-1, -1)
## Where the last mouse event put the pointer, in viewport pixels. Read from events, not the OS
## cursor, so pushed events (scenes/dev/film.gd) aim exactly like a real mouse.
var _pointer := Vector2(-1000, -1000)
## The tutorial tip to show over the field, or "".
var tip := ""
## Whether a menu screen is up over the field: the HUD then keeps only its top readings.
var menu_open := false
## Seconds of board time run this frame under the stepped clock (0 otherwise).
var stepped_seconds := 0.0

var _accumulator := 0.0
var _now := 0.0
var _hit_stop := 0.0
var _shake := 0.0
var _flash := 0.0
var _font: Font
## A soft radial blob (the 3D board's light pool under each creature).
var _glow_texture: Texture2D
var _wall_origins := {}
## Captured cells still sweeping in: Vector2i -> the time each lights up.
var _sweep := {}
var _snaps: Array[Dictionary] = []
## Pens that just locked: {cell, t0}.
var _pulses: Array[Dictionary] = []
var _rings: Array[Dictionary] = []
var _particles: Array[Dictionary] = []
var _floaters: Array[Dictionary] = []
## Crews on the floe after their wall: cheering where a capture's halves set, slumped where a half
## broke: {"at" (cells), "pose" ("cheer" or "slump"), "color", "t0"}. Each wall's set tips wait in
## _wall_tips ([at, color] each) until its capture, or its end without one.
var _crew_poses: Array[Dictionary] = []
var _wall_tips := {}
const CREW_POSE_TIME := 1.4
## The stage's weather (StageTable.weather), shown by the sea.
var weather := StageTable.WEATHER_PLAIN.duplicate()
## Lost mittens on their way from the HUD to the floe: {"from" (HUD pip, canvas), "to" (cells), "t0"}.
var _mittens: Array[Dictionary] = []
var _locks_this_stage := 0
var _tip_shown := ""
var _tip_since := 0.0
## The tip sits at the bottom of the field, or the top when the bottom is busy (see _place_tip).
var _tip_top := false
var _tip_busy := 0.0
## 0 to 1: how far the tip has faded to let the play under it show, when it can't move away.
var _tip_fade := 0.0
var _rng := RandomNumberGenerator.new()
## What the hover preview showed last frame: "none", "ok", "busy", "blocked" or "filled".
var _preview_mode := "none"
## Growing halves drawn with the danger outline last frame.
var _danger_count := 0
## Where each pen's meter sits (region id -> canvas point), and the layout it was placed for.
var _meter_at := {}
var _meter_key := ""
var _last_refusal := -10.0
## The final huddle's zoom: where it eases toward, when it began and how much it has zoomed so
## far (undone when the next board shows). Empty when there's none.
var _final_zoom := {}
## Where the last pen locked, in cells (the final huddle zooms toward it).
var _last_lock := Vector2(-1, -1)
## Meltwater cells that carry a ripple mark (a sparse scatter of the board's pools), so pools
## never read by colour alone.
## Where the HUD drew the mark showing which way the next wall grows (for the test state).
var _direction_mark := Rect2()
var _hud_layer: Node2D
## The 2D overlay is split by how often it changes, because every draw_* call costs a GDScript
## call on each redraw (the web build's frame budget at stage 12 is tight): the fish piles under
## everything (drawn again when the grid or the view changes), the pen meters (when a meter
## changes), and the floaters, tip and flash over them (each frame while any shows). This node's
## own _draw keeps only what moves every frame.
var _under_layer: Node2D
var _under_drawn := ""
var _meters_layer: Node2D
var _meters_drawn := ""
var _top_layer: Node2D
var _top_busy := false
## The keyboard cursor's cell, and whether it (not the mouse) is aiming: arrow keys take over,
## moving the mouse gives the aim back.
var key_cell := Vector2i(-1, -1)
var _key_aiming := false
## What the HUD layer last drew (see _hud_key).
var _hud_drawn := ""
var _controls_layer: Node2D
var _hud_play_layer: Node2D
var _controls_drawn := ""
## Frames until the HUD's key is checked again (see _process), and what forces it sooner.
var _hud_wait := 0
var _hud_events := false
## A busy frame: the board's events or a click came this frame, or the HUD redraws on it. The fish
## and the pen meters wait on one (_redraw_layers).
var _hud_events_now := false
## The HUD's check waits for the frame after the events that forced it.
var _hud_due := false
## Busy frames the fish and pen meters have waited through (see _redraw_layers).
var _layers_waited := 0
const LAYERS_WAIT_MOST := 3
var _hud_menu := false
const HUD_CHECK_EVERY := 4
## Survey: each free creature's path over the next second, worked out every SURVEY_EVERY seconds.
var _survey: Array[PackedVector2Array] = []
var _survey_at := -1.0
## Fish piles on the floe (their cells), cached per grid version.
var _fish_cells := PackedVector2Array()
var _fish_key := ""
## Visual cues for sounds (Captions): the captions up now (with Sound captions on), the breaks and
## locks to point at when they happen off the edge of the view ({cells, kind, t0}), and whether the
## tension stem was up last frame.
var _captions: Array[Dictionary] = []
## Replays (Replay): while one is watched, the player feeding the board its inputs, what the HUD
## says about it and how fast it plays (1, 2 or 4 times); on a Daily Floe, the day's best run whose
## walls show faintly as a ghost (null for none).
var replay: Replay.Player
var replay_label := ""
var replay_speed := 1.0
var ghost: Replay
var _edge_cues: Array[Dictionary] = []
var _tension_was := false
## Touch (Gestures): on once a finger touches the screen, off again when a real mouse moves. With it
## on, the HUD shows thumb-sized Turn and Pause buttons, the actives become buttons, and the floe
## takes taps, long presses, drags and pinches.
var touch_mode := false
var _gestures := Gestures.new()
## Fingers that landed on an on-screen button rather than the floe (index -> button).
var _button_fingers := {}
## An aimed active (AIMED_ACTIVES) armed by its button, waiting for a tap on the floe: its slot, or -1.
var touch_armed := -1
## The camera as plain math: how the 3D board maps to the canvas, and back for picking.
var iso: IsoProjection
## The 3D board (iso_board.gd): draws the floor, cells, walls and creatures under this node.
var _iso_board: Node3D


func _ready() -> void:
	_font = UiStyle.body()
	_rng.randomize()
	var gradient := Gradient.new()
	gradient.set_color(0, Color(1, 1, 1, 1))
	gradient.set_color(1, Color(1, 1, 1, 0))
	gradient.add_point(0.35, Color(1, 1, 1, 0.45))
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = Vector2(0.5, 0.5)
	texture.fill_to = Vector2(1.0, 0.5)
	texture.width = 64
	texture.height = 64
	_glow_texture = texture
	iso = IsoProjection.new(Grid.DEFAULT_WIDTH, Grid.DEFAULT_HEIGHT)
	iso.fit(FIT_AREA)
	_iso_board = preload("res://scenes/game/iso_board.gd").new()
	_iso_board.field = self
	add_child(_iso_board)
	_under_layer = _new_layer(_draw_under_layer)
	_under_layer.show_behind_parent = true
	_meters_layer = _new_layer(_draw_meters_layer)
	_top_layer = _new_layer(_draw_top_layer)
	# The HUD (all but the experience bar) on its own canvas item, drawn again only when what
	# it shows changes: text with outlines and slabs cost the web build a few ms a frame.
	_hud_layer = _new_layer(_draw_hud_layer)
	# The controls' key slabs and words, the HUD's costliest part, change only when a setting or
	# the wall's way does: they're a canvas item of their own, inside the HUD's (and its scale).
	_controls_layer = Node2D.new()
	_controls_layer.draw.connect(_draw_controls_layer)
	_hud_layer.add_child(_controls_layer)
	# The HUD's lines for play only (the goal, bounty, boss and abilities): drawn behind a menu
	# too, too faint to see there, so a menu opening or closing never redraws the HUD.
	_hud_play_layer = Node2D.new()
	_hud_play_layer.draw.connect(_draw_hud_play_layer)
	_hud_layer.add_child(_hud_play_layer)
	Audio.played.connect(_on_sound)


func _new_layer(drawer: Callable) -> Node2D:
	var layer := Node2D.new()
	layer.draw.connect(drawer)
	add_child(layer)
	return layer


func show_board(new_board: Board, new_run: Run) -> void:
	_hud_events = true
	weather = StageTable.weather(new_run.plan(), new_run.mutators()) if new_run else StageTable.WEATHER_PLAIN.duplicate()
	if not _glyphs_warm:
		_top_layer.queue_redraw()
	# The flying mitten's picture, made now: rasterising it as the first wall breaks stalled
	# that frame.
	Sprites.icon("mitten", MITTEN_SIZE)
	if not _final_zoom.is_empty():
		iso.zoom_at(_final_zoom["at"], 1.0 / _final_zoom["done"])
		_final_zoom = {}
		_camera_moved()
	_last_lock = Vector2(-1, -1)
	if new_run:
		_iso_board.warm_decor()  # a stage: its captures may need any decor from the first wall
	board = new_board
	run = new_run
	_accumulator = 0.0
	_hit_stop = 0.0
	_flash = 0.0
	_shake = 0.0
	_wall_origins.clear()
	_wall_tips.clear()
	_crew_poses.clear()
	_later_voices.clear()
	_sweep.clear()
	_snaps.clear()
	_pulses.clear()
	_rings.clear()
	_particles.clear()
	_floaters.clear()
	_captions.clear()
	_edge_cues.clear()
	_locks_this_stage = 0
	if _coop():
		# The keyboard crew starts at the floe's middle, aiming, each stage.
		_key_aiming = true
		key_cell = Vector2i(board.grid.width / 2, board.grid.height / 2)
	queue_redraw()


func _reduced() -> bool:
	return Settings.reduced_motion()


## How fast the board runs, as a share of real time: the Game speed setting during a run (the
## title's demo always runs at full speed).
func game_speed() -> float:
	if replay:
		return replay_speed
	return Settings.value("game_speed") if run else 1.0


## Eases the camera toward the last huddle while a stage ends (not under reduced motion).
func _ease_final_zoom() -> void:
	if _final_zoom.is_empty():
		return
	var k := clampf((_now - _final_zoom["t0"]) / FINAL_ZOOM_TIME, 0.0, 1.0)
	var want := lerpf(1.0, FINAL_ZOOM, 1.0 - pow(1.0 - k, 3.0))
	if want != _final_zoom["done"]:
		iso.zoom_at(_final_zoom["at"], want / _final_zoom["done"])
		_final_zoom["done"] = want
		_camera_moved()


## How faint the controls and the HUD's play lines are behind a menu: not hidden, and not 0,
## which the renderer skips, so they're drawn and ready as play starts.
const UNDER_MENU_ALPHA := 0.01


func _process(delta: float) -> void:
	_frames_run += 1
	if not _glyphs_warm and _frames_run == WARM_GLYPHS_AFTER + 1:
		_top_layer.queue_redraw()
	stepped_seconds = 0.0
	var stepped: bool = board and running and run and TestHooks.stepped
	if board and replay == null:
		board.cursor = _pointer_cells() if input_enabled else Vector2(-1, -1)
	if stepped:
		# Test builds only: the page decides how far the board moves (TestHooks).
		# Steps keep counting after the board ends, so the end-of-stage delay waits for them too.
		for i in TestHooks.take_steps(STEPPED_MAX_PER_FRAME):
			stepped_seconds += Board.STEP
			if board.state != Board.State.PLAYING or (replay and replay.done(board)):
				continue
			if replay:
				replay.feed(board)
			board.step()
			for event in board.take_events():
				_emit(event)
			stepped_once.emit()
	elif board and running:
		if _hit_stop > 0.0:
			_hit_stop -= delta
		else:
			_accumulator = minf(_accumulator + delta * game_speed(), Board.STEP * MAX_STEPS_PER_FRAME)
			while _accumulator >= Board.STEP and _hit_stop <= 0.0:
				if replay:
					if replay.done(board):
						_accumulator = 0.0
						break
					replay.feed(board)
				board.step()
				_accumulator -= Board.STEP
				for event in board.take_events():
					_emit(event)
				stepped_once.emit()
	if board and running and run:
		Audio.tension(board.tension())
		var tension_now: bool = Audio.tension_on()
		if tension_now and not _tension_was:
			_caption(Captions.TENSION)
		_tension_was = tension_now
	# Under the stepped clock the effects wait for the steps too, so a capture shows the moment
	# it was taken at, however long the test took to look.
	var effect_delta := stepped_seconds if stepped else delta
	_now += effect_delta
	_flash = maxf(0.0, _flash - effect_delta * 2.5)
	_shake = maxf(0.0, _shake - effect_delta * SHAKE_DECAY)
	if _shake > 0.0 and (not _reduced() or TestHooks.planted("shake_ignores_reduced")):
		position = Vector2(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1)) * _shake
	else:
		position = Vector2.ZERO
	_update_particles(effect_delta)
	_ease_final_zoom()
	if tip != _tip_shown:
		_tip_shown = tip
		_tip_since = _now
	_place_tip(effect_delta)
	_pan_with_keys(delta)
	if _gestures.fingers() > 0:
		_touch_actions(_gestures.update(_wall_clock()))
	hover_cell = key_cell if _keys_aim() else _cell_at(_mouse())
	_hud_layer.scale = Vector2.ONE * Settings.ui_scale()
	queue_redraw()
	# The HUD's key takes a while to build, and what it shows mostly changes with the board's
	# events: it's checked on the frame after one with events (off that busy frame: a wall starting
	# or breaking), when a menu opens or closes, and every few frames otherwise.
	# Under a menu the controls and the play lines are drawn too faint to see: drawing them first
	# as play started made that the stage's slowest frame on the web build.
	_controls_layer.modulate.a = UNDER_MENU_ALPHA if menu_open else 1.0
	_hud_play_layer.modulate.a = UNDER_MENU_ALPHA if menu_open else 1.0
	_hud_wait -= 1
	_hud_events_now = _hud_events
	_hud_events = false
	if _hud_events_now and not _hud_due and menu_open == _hud_menu:
		_hud_due = true
	elif _hud_wait <= 0 or _hud_due or _hud_events_now or menu_open != _hud_menu:
		_hud_wait = HUD_CHECK_EVERY
		_hud_due = false
		_hud_menu = menu_open
		var hud := _hud_key()
		var hud_now := hud != _hud_drawn
		if hud_now:
			_hud_events_now = true
			_hud_drawn = hud
			_hud_layer.queue_redraw()
			_hud_play_layer.queue_redraw()
		var controls := _controls_key()
		if controls != _controls_drawn:
			if hud_now and not menu_open:
				# Both change in play: the controls wait a frame, so the two redraws (each a
				# few milliseconds on the web) don't land on one frame.
				_hud_wait = 1
			else:
				_controls_drawn = controls
				_controls_layer.queue_redraw()
	_redraw_layers()
	_iso_board.sync()


## What the 3D board's cells show at rest; it rebuilds them when this changes. (It animates
## sweeps, lock pulses and snaps over that on its own.)
func _cells_signature() -> Array:
	# An array, not a string: it's checked every frame, and formatting one cost more.
	if board == null:
		return ["none", get_viewport_rect().size]
	return [board.get_instance_id(), board.grid.version, board.grid.open_count(), board.locked_count(),
		board.pens.size(), Settings.value("show_grid"), Palette.colorblind, get_viewport_rect().size]


## Plays an event's sound and effects, passes it on, then shows what it scored.
func _emit(event: Dictionary) -> void:
	_hud_events = true
	var score_before := run.score if run else 0
	var level_before := run.level if run else 0
	_on_event(event)
	board_event.emit(event)
	if run == null:
		return
	if run.versus and event["type"] == "wall_finished" and not run.versus.last.is_empty():
		_versus_floaters(event)
	elif event["type"] == "wall_finished" and run.score > score_before and not run.is_one_floe():
		var at := _wall_point(event["wall_id"])
		var text := "+" + Run.thousands(run.score - score_before)
		if event["regions"] >= 2:
			text += "   Combo ×%d" % run.combo_multiplier(event["regions"])
			var word: String = COMBO_WORDS[mini(event["regions"] - 2, COMBO_WORDS.size() - 1)]
			_float(word, at + Vector2(0, -34), Palette.c("xp"), 28)
			Audio.play("combo", pow(2.0, 2.0 * (mini(event["regions"], 5) - 2) / 12.0))
		if run.has("streak") and run.streak >= 2:
			text += "   Streak ×%d" % run.streak
		_float(text, at, Palette.c("text"), 18)
	if run.level > level_before and not run.is_one_floe() and run.cards_between():
		Audio.play("level_up")
		var bar := _xp_bar_rect()
		_float("Level up!", bar.get_center() + Vector2(0, 90), Palette.c("xp"), 20)
		_burst(bar.get_center(), Palette.c("xp"), 24, 160.0)
		_ring(bar.get_center(), 10.0, 90.0, 0.6, Palette.c("xp"))


## Versus: the points a wall scored, for its crew, and whose turn it is now if it changed.
func _versus_floaters(event: Dictionary) -> void:
	var last: Dictionary = run.versus.last
	var at := _wall_point(event["wall_id"])
	if last["points"] > 0:
		var text := "+%s  %s" % [Run.thousands(last["points"]), Versus.player_name(last["player"])]
		if event["regions"] >= 2:
			text += "   Combo ×%d" % event["regions"]
		_float(text, at, _crew_color(last["player"]), 18)
	if last["ended_turn"] and board.state == Board.State.PLAYING:
		var turn: int = run.versus.turn
		_float("%s's turn" % Versus.player_name(turn), _field_rect().get_center() + Vector2(0, -60), _crew_color(turn), 24)
		Audio.play("turn", 0.9 if turn == 0 else 1.2)
	run.versus.last = {}


func _on_event(event: Dictionary) -> void:
	match event["type"]:
		"wall_started":
			_wall_origins[event["wall_id"]] = event["cell"]
			Audio.play("wall_start")
			_floor_ring(Vector2(event["cell"]) + Vector2(0.5, 0.5), 4.0, 26.0, 0.25, Palette.c("text"))
		"wall_finished":
			_wall_tips.erase(event["wall_id"])  # set without a capture: no cheer
		"half_completed":
			_snaps.append({"cells": _cells_bounds(event["cells"]), "t0": _now})
			var set_cells: PackedVector2Array = event["cells"]
			if not set_cells.is_empty():
				var way := (set_cells[-1] - set_cells[0]).sign() if set_cells.size() > 1 else Vector2.ZERO
				var tips: Array = _wall_tips.get(event["wall_id"], [])
				tips.append([set_cells[-1] + Vector2(0.5, 0.5) + way * 0.3, _wall_color(event["wall_id"], way)])
				_wall_tips[event["wall_id"]] = tips
			Audio.play("snap", _rng.randf_range(0.97, 1.05))
		"captured":
			_start_sweep(event["wall_id"], event["cells"])
			for tip: Array in _wall_tips.get(event["wall_id"], []):
				_crew_poses.append({"at": tip[0], "pose": "cheer", "color": tip[1], "t0": _now})
			_wall_tips.erase(event["wall_id"])
			var size: int = event["cells"].size()
			Audio.play("capture", clampf(1.25 - size / 1200.0, 0.8, 1.25))
		"half_broken":
			var rect := _rect_to_screen(event["rect"], IsoProjection.BLOCK_HEIGHT)
			_slump_at(event["wall_id"], event["rect"])
			if not event["spared"] and not event["costs_life"]:
				_shards(event["rect"])  # another half of a wall that already cost a life this step
			elif event["spared"]:
				_flash = maxf(_flash, 0.4)
				Audio.play("break", 1.3, -6.0)
				_float("Thin ice!", rect.get_center(), Palette.c("xp"), 18)
			else:
				_flash = 1.0
				_shake = SHAKE_BREAK
				_hit_stop = HIT_STOP
				_edge_cue((event["rect"] as Rect2).get_center(), "break")
				Audio.play("break")
				# The creature's indignant call a beat after the crack (and off the break's
				# busy frames, where a second sound start cost the web build a frame).
				_later_voices.append({"t": _now + BREAK_VOICE_DELAY, "kind": event["kind"], "at": event["at"]})
				var cracked := "Turn over!" if run and run.versus else "Crack!"
				_float(cracked if board.infinite_lives else "-1 mitten", rect.get_center(), Palette.c("bad"), 20)
				_shards(event["rect"])
				if not board.infinite_lives:
					_lose_mitten((event["rect"] as Rect2).get_center())
		"half_shielded":
			var at := _rect_to_screen(event["rect"], IsoProjection.BLOCK_HEIGHT).get_center()
			_floor_ring((event["rect"] as Rect2).get_center(), 6.0, 40.0, 0.35, Palette.c("text"), 2.0, IsoProjection.BLOCK_HEIGHT)
			_edge_cue((event["rect"] as Rect2).get_center(), "shield")
			Audio.play("shield")
			_float("Packed snow!", at, Palette.c("text"), 16)
		"pen_locked":
			_last_lock = Vector2(event["cell"]) + Vector2(0.5, 0.5)
			_pulses.append({"cell": event["cell"], "t0": _now})
			var step: int = LOCK_STEPS[mini(_locks_this_stage, LOCK_STEPS.size() - 1)]
			_locks_this_stage += 1
			_edge_cue(_last_lock, "lock")
			Audio.play("lock", pow(2.0, step / 12.0))
			_huddle_voices(event["region"])
			_floor_ring(Vector2(event["cell"]) + Vector2(0.5, 0.5), 8.0, 70.0, 0.7, Palette.c("good"))
		"dove":
			Audio.play("plop")
			_floor_ring(event["from"], 4.0, 26.0, 0.3, Palette.c("hole_rim"))
			_floor_ring(event["to"], 4.0, 30.0, 0.35, Palette.c("hole_rim"))
		"ball_split":
			Audio.play("split")
			_floor_ring(event["position"], 4.0, 36.0, 0.35, Palette.c("ball"))
		"active_used":
			match event["id"]:
				"freeze":
					Audio.play("freeze")
					_floor_ring(event["at"], 10.0, 260.0, 0.7, Palette.c("frozen"), 4.0)
				"whistle":
					Audio.play("whistle")
					# A ring closing in on the pointer: the penguins are called to it.
					_floor_ring(event["at"], 320.0, 10.0, 0.6, Palette.c("xp"), 4.0)
				"blizzard":
					Audio.play("blizzard")
					_float("Blizzard!", _to_screen(event["at"]) + Vector2(0, -20), Palette.c("text"), 20)
					_floor_ring(event["at"], 10.0, 420.0, 0.8, Palette.c("text"), 3.0)
				"net", "ice_block", "swap", "rewind":
					pass  # their own events (netted, ice_block, swapped, rewound) play them
				_:
					Audio.play("repel")
					_floor_ring(event["at"], 10.0, 320.0, 0.6, Palette.c("text"), 4.0)
		"half_stopped":
			Audio.play("snap", 0.85, -4.0)
			_floor_ring(Vector2(event["cell"]) + Vector2(0.5, 0.5), 4.0, 22.0, 0.3, Palette.c("tether") if event["by"] == "tether" else Palette.c("text"))
		"rock_hop":
			Audio.play("voice_hopper", _rng.randf_range(0.95, 1.08))
			_floor_ring(event["to"], 4.0, 24.0, 0.3, Palette.c("ball_mark"))
		"seal_woke":
			Audio.play("voice_seal")
			_float("Seal awake!", _to_screen(event["position"]) + Vector2(0, -30), Palette.c("xp"), 16)
			_floor_ring(event["position"], 6.0, 50.0, 0.4, Palette.c("xp"))
		"tether_snapped":
			Audio.play("tether_snap")
			var snap_at := _to_screen(event["position"])
			_float("Tether snapped!" if not event["costs_life"] else "Tether snapped: -1 mitten", snap_at + Vector2(0, -24), Palette.c("bad"), 18)
			if event["costs_life"]:
				_edge_cue(event["position"], "break")
				_flash = maxf(_flash, 0.7)
				_shake = SHAKE_BREAK * 0.6
				_lose_mitten(event["position"])
			_burst(snap_at, Palette.c("tether"), 14, 120.0)
		"fish_caught":
			Audio.play("fish")
			var fish_at := _to_screen(event["at"])
			var piles: int = event["piles"]
			_float("Fish ×%d: +%d charge" % [piles, piles] if board.active != "" else "Fish ×%d" % piles, fish_at + Vector2(0, -20), Palette.c("fish"), 18)
			_burst(fish_at, Palette.c("fish"), 12, 110.0)
		"wall_cracking":
			Audio.play("crumble", 1.35, -8.0)
			_float("Thin ice: it will crumble", _wall_point(event["wall_id"]) + Vector2(0, -30), Palette.c("bad"), 16)
		"wall_crumbled":
			Audio.play("crumble")
			var cells: PackedVector2Array = event["cells"]
			if not cells.is_empty():
				_shards(_cells_bounds(cells))
		"fault_grew":
			Audio.play("crumble", 0.7, -10.0)
		"floe_sank":
			Audio.play("crumble", 0.6)
			var sunk: PackedVector2Array = event["cells"]
			_float("The floe split!", _to_screen(_cells_bounds(sunk).get_center()), Palette.c("text"), 22)
			_shake = SHAKE_BREAK * 0.8
		"wind_changed":
			Audio.play("wind")
			_float("The wind turns", _field_rect().get_center() + Vector2(0, -60), Palette.c("text"), 18)
		"leopard_warning":
			_edge_cue(Vector2(event["cell"]) + Vector2(0.5, 0.5), "warning")
			Audio.play("leopard_warn")
		"leopard_surfaced":
			_edge_cue(Vector2(event["cell"]) + Vector2(0.5, 0.5), "break")
			Audio.play("leopard_surface")
			_floor_ring(Vector2(event["cell"]) + Vector2(0.5, 0.5), 8.0, board.leopard_reach * iso.scale * 1.2, 0.5, Palette.c("bad"), 3.0)
			_shake = maxf(_shake, SHAKE_BREAK * 0.5)
		"berg_frozen":
			Audio.play("snap", 0.7)
		"netted":
			Audio.play("net")
			_floor_ring(event["position"], 30.0, 6.0, 0.35, Palette.c("net"), 3.0)
		"ice_block":
			Audio.play("ice_block")
			_snaps.append({"cells": _cells_bounds(event["cells"]), "t0": _now})
		"swap_armed":
			Audio.play("swap", 0.8, -6.0)
		"swapped":
			Audio.play("swap")
			_floor_ring(event["a"], 4.0, 30.0, 0.35, Palette.c("xp"))
			_floor_ring(event["b"], 4.0, 30.0, 0.35, Palette.c("xp"))
		"rewound":
			Audio.play("rewind")
			_float("Rewind!", _field_rect().get_center() + Vector2(0, -60), Palette.c("frozen"), 24)
			_sweep.clear()
			_snaps.clear()
			_meter_key = ""
		"bull_pushed":
			Audio.play("bull_push", _rng.randf_range(0.95, 1.04))
			var push_at := _rect_to_screen(event["rect"], IsoProjection.BLOCK_HEIGHT).get_center()
			_float("Shoved back!", push_at + Vector2(0, -20), Palette.c("xp"), 16)
			_floor_ring(event["at"], 6.0, 60.0, 0.4, Palette.c("ball_mark"), 3.0)
			_shake = maxf(_shake, SHAKE_BREAK * 0.3)
		"leopard_left":
			Audio.play("leopard_surface", 0.8, -6.0)
			_float("The leopard seal swims off", _field_rect().get_center() + Vector2(0, -60), Palette.c("good"), 22)
		"pools_thawed":
			Audio.play("plop", 0.75)
			_float("The ice thaws", _field_rect().get_center() + Vector2(0, -60), Palette.c("text"), 18)
		"storm_warning":
			Audio.play("storm_warn")
			_float("Storm! Clear the edge", _field_rect().get_center() + Vector2(0, -60), Palette.c("bad"), 22)
		"storm_sank":
			Audio.play("storm_sink")
			_shake = maxf(_shake, SHAKE_BREAK * 0.8)
			_float("The edge sinks", _field_rect().get_center() + Vector2(0, -60), Palette.c("text"), 20)
		"near_miss":
			Audio.play("near_miss", _rng.randf_range(0.96, 1.06))
			_float("Close!", _to_screen(event["at"]) + Vector2(0, -18), Palette.c("xp"), 17)
			if not _reduced():
				_hit_stop = maxf(_hit_stop, NEAR_MISS_STOP)
		"cleared":
			Audio.play("clear")
			Audio.stinger()
			for pen in board.pens:
				_burst(_to_screen(pen.centroid), Palette.c("good"), 16, 140.0)
			if not _reduced() and run and _last_lock.x >= 0.0:
				_final_zoom = {"at": _to_screen(_last_lock), "t0": _now, "done": 1.0}
		"game_over":
			Audio.play("game_over")


## Any finger anywhere (a menu's too) puts the HUD in touch mode, before the menus take the event.
func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch and event.pressed and not touch_mode:
		touch_mode = true
		_hud_events = true


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch or event is InputEventScreenDrag:
		_touch_input(event)
		return
	if event is InputEventMouse and event.device == InputEvent.DEVICE_ID_EMULATION:
		return  # a finger's copy as a mouse, for the menus: the touch itself did the work
	if event is InputEventMouseMotion and touch_mode and event.relative.length() > 3.0:
		touch_mode = false  # a real mouse moved: back to the mouse's HUD
		touch_armed = -1
		_hud_events = true
	if event is InputEventKey or event is InputEventMouseButton:
		_hud_events = true  # a key or click may turn, aim or use an active: check the HUD
	if event is InputEventMouse:
		_pointer = event.position
		if event is InputEventMouseMotion and not _coop():
			_key_aiming = false
	if input_enabled and board and _keyboard_cursor_input(event):
		get_viewport().set_input_as_handled()
		return
	if input_enabled and board and _camera_input(event):
		get_viewport().set_input_as_handled()
		return
	if not input_enabled or board == null:
		return
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_LEFT:
			_try_wall(_cell_at(_mouse()), event.shift_pressed, _turn_crew())
			get_viewport().set_input_as_handled()
		elif event.button_index == MOUSE_BUTTON_RIGHT and not TestHooks.planted("no_right_turn"):
			_turn()
			get_viewport().set_input_as_handled()
	elif event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_SPACE:
			_turn(1 if _coop() else 0)
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_H:
			Settings.set_value("show_controls", not Settings.value("show_controls"))
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_Q or event.keycode == KEY_E:
			# Q fires the first active, E the second (Second Pocket).
			var slot := 0 if event.keycode == KEY_Q else 1
			var at := Vector2(key_cell) + Vector2(0.5, 0.5) if _keys_aim() else _cells_at(_mouse())
			if not board.use_active(at, slot, vertical) and board.slot_id(slot) != "":
				Audio.play("blocked")
			get_viewport().set_input_as_handled()


## The camera controls, during play: the mouse wheel (or a trackpad pinch) zooms at the
## pointer, a middle-button drag (or a two-finger trackpad swipe) pans, and C re-centres. WASD and
## the arrow keys pan too (see _pan_with_keys). Returns whether it used the event.
func _camera_input(event: InputEvent) -> bool:
	var at := _mouse()
	if event is InputEventMouseButton and event.pressed:
		match event.button_index:
			MOUSE_BUTTON_WHEEL_UP:
				iso.zoom_at(at, ZOOM_STEP)
			MOUSE_BUTTON_WHEEL_DOWN:
				iso.zoom_at(at, 1.0 / ZOOM_STEP)
			MOUSE_BUTTON_MIDDLE:
				pass  # the drag below does the work
			_:
				return false
		_camera_moved()
		return true
	if event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_MIDDLE:
		iso.pan(event.relative)
		_camera_moved()
		return true
	if event is InputEventMagnifyGesture:
		iso.zoom_at(at, event.factor)
		_camera_moved()
		return true
	if event is InputEventPanGesture:
		iso.pan(-event.delta * 12.0)
		_camera_moved()
		return true
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_C, KEY_HOME:
				iso.reset()
			KEY_EQUAL, KEY_KP_ADD:
				iso.zoom_at(FIT_AREA.get_center(), ZOOM_STEP)
			KEY_MINUS, KEY_KP_SUBTRACT:
				iso.zoom_at(FIT_AREA.get_center(), 1.0 / ZOOM_STEP)
			_:
				return false
		_camera_moved()
		return true
	return false


# --- Touch ------------------------------------------------------------------------------------

## Seconds on the wall clock: gestures time a long press in real time, whatever the game's speed.
func _wall_clock() -> float:
	return Time.get_ticks_msec() / 1000.0


## A finger on the screen: on a button it presses that button at once; on the floe it goes to the
## gestures (tap digs, a long press digs a Snow Cross, one finger drags the view, two pinch it).
func _touch_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed:
			if not touch_mode:
				touch_mode = true
				_hud_events = true
			var button := touch_button_at(event.position)
			if button != "" and _gestures.fingers() == 0:
				_button_fingers[event.index] = button
				_press_touch_button(button)
				get_viewport().set_input_as_handled()
				return
		elif _button_fingers.has(event.index):
			_button_fingers.erase(event.index)
			return
		if event.canceled:
			cancel_touches()
			return
	elif _button_fingers.has(event.index):
		return
	if not input_enabled or board == null or menu_open:
		_gestures.cancel()
		return
	_gestures.long_press_on = board.crossbeam
	var now := _wall_clock()
	var actions: Array
	if event is InputEventScreenTouch:
		actions = _gestures.touch(event.index, event.position, event.pressed, now)
	else:
		actions = _gestures.drag(event.index, event.position, now)
	_touch_actions(actions)
	get_viewport().set_input_as_handled()


## Does what the gestures made of the fingers. While one finger rests on the floe the wall's preview
## follows it; otherwise the pointer is off the board.
func _touch_actions(actions: Array) -> void:
	for action in actions:
		match action["type"]:
			"tap", "long_press":
				_hud_events = true
				_pointer = action["at"]
				if touch_armed >= 0:
					var slot := touch_armed
					touch_armed = -1
					if not board.use_active(_cells_at(_mouse()), slot, vertical):
						Audio.play("blocked")
				else:
					_try_wall(_cell_at(_mouse()), action["type"] == "long_press", _turn_crew())
			"pan":
				iso.pan(action["by"])
				_camera_moved()
			"zoom":
				iso.zoom_at(get_global_transform_with_canvas().affine_inverse() * action["at"], action["factor"])
				_camera_moved()
	_pointer = _gestures.press_at() if _gestures.pressing() else Vector2(-1000, -1000)


## Every finger let go at once: the system cancelled the touch, or the window lost focus.
func cancel_touches() -> void:
	_gestures.cancel()
	_button_fingers.clear()
	if touch_mode:
		_pointer = Vector2(-1000, -1000)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		cancel_touches()


## The on-screen buttons, in HUD units: Turn and Pause bottom left (Stop and Speed while a replay
## plays), and each held active bottom right, where the HUD shows it. None without touch.
func touch_rects() -> Dictionary:
	var rects := {}
	if not touch_mode or board == null or run == null:
		return rects
	var view := _hud_view()
	var bottom := view.y - HUD_MARGIN
	if replay_label != "":
		rects["replay_stop"] = Rect2(HUD_MARGIN, bottom - TOUCH_SMALL, 120.0, TOUCH_SMALL)
		rects["replay_speed"] = Rect2(HUD_MARGIN + 136.0, bottom - TOUCH_SMALL, 140.0, TOUCH_SMALL)
		return rects
	rects["turn"] = Rect2(HUD_MARGIN, bottom - TOUCH_BUTTON, TOUCH_BUTTON, TOUCH_BUTTON)
	rects["pause"] = Rect2(HUD_MARGIN, bottom - TOUCH_BUTTON - 16.0 - TOUCH_SMALL, TOUCH_SMALL, TOUCH_SMALL)
	for slot in 2:
		if board.slot_id(slot) == "":
			continue
		rects["active%d" % slot] = Rect2(view.x - HUD_MARGIN - 300.0, bottom - 54.0, 300.0, 58.0)
		bottom -= 58.0
	return rects


## The on-screen button under a canvas point, or "".
func touch_button_at(point: Vector2) -> String:
	if menu_open or not (input_enabled or replay_label != ""):
		return ""
	if tip != "" and input_enabled and _tip_box(_tip_top).has_point(get_global_transform_with_canvas().affine_inverse() * point):
		return "tip"
	var at := point / Settings.ui_scale()
	var rects := touch_rects()
	for button in rects:
		if (rects[button] as Rect2).grow(6.0).has_point(at):
			return button
	return ""


func _press_touch_button(button: String) -> void:
	_hud_events = true
	match button:
		"turn":
			_turn()
		"pause", "replay_stop", "replay_speed", "tip":
			touch_button.emit(button)
		"active0", "active1":
			var slot := 0 if button == "active0" else 1
			var id := board.slot_id(slot)
			if not board.active_ready(slot):
				Audio.play("blocked")
			elif id in AIMED_ACTIVES and not (id == "swap" and board.swap_armed()):
				# Armed: the next tap on the floe says where. Its button again disarms it.
				touch_armed = -1 if touch_armed == slot else slot
				Audio.play("ui_select" if touch_armed == slot else "ui_back")
			elif not board.use_active(Vector2(board.grid.width, board.grid.height) * 0.5, slot, vertical):
				Audio.play("blocked")


## A ring closing round the finger while a long press for a Snow Cross builds up.
func _draw_press_ring() -> void:
	var progress := _gestures.press_progress(_wall_clock())
	if progress <= 0.15:
		return
	var at := _mouse()
	var sweep := (progress - 0.15) / 0.85
	draw_arc(at, 34.0, -PI * 0.5, -PI * 0.5 + TAU * sweep, 40, Color(Palette.c("ink"), 0.6), 7.0, true)
	draw_arc(at, 34.0, -PI * 0.5, -PI * 0.5 + TAU * sweep, 40, Palette.c("text"), 4.0, true)


## Whether the keyboard cursor is on and aiming now.
func _keys_aim() -> bool:
	return _key_aiming and Settings.value("keyboard_cursor") and not _coop()


## The keyboard cursor (Settings' "Arrow keys aim"): the arrow keys move a cell cursor, each to
## the grid direction that runs most nearly that way on screen; Enter digs there (Shift+Enter a
## + wall). The view follows the cursor. Returns whether it used the event.
func _keyboard_cursor_input(event: InputEvent) -> bool:
	if not (event is InputEventKey and event.pressed) or not (Settings.value("keyboard_cursor") or _coop()):
		return false
	var screen_way := Vector2.ZERO
	match event.keycode:
		KEY_LEFT: screen_way = Vector2.LEFT
		KEY_RIGHT: screen_way = Vector2.RIGHT
		KEY_UP: screen_way = Vector2.UP
		KEY_DOWN: screen_way = Vector2.DOWN
		KEY_ENTER, KEY_KP_ENTER:
			if event.echo:
				return true
			if not _key_aiming:
				_start_key_cursor()
			if _coop():
				_try_wall(key_cell, event.shift_pressed, 1, key_vertical, key_diagonal)
			else:
				_try_wall(key_cell, event.shift_pressed, _turn_crew())
			return true
		_:
			return false
	if not _key_aiming:
		_start_key_cursor()
	else:
		var best := Vector2i.ZERO
		var best_dot := -INF
		for step in [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]:
			var on_screen := (_to_screen(Vector2(step)) - _to_screen(Vector2.ZERO)).normalized()
			if on_screen.dot(screen_way) > best_dot:
				best_dot = on_screen.dot(screen_way)
				best = step
		key_cell = (key_cell + best).clamp(Vector2i.ZERO, Vector2i(board.grid.width - 1, board.grid.height - 1))
	_follow_key_cell()
	return true


## Puts the keyboard cursor where the pointer is (or the floe's centre; in co-op, always the
## centre, as the mouse is the other crew's) and gives it the aim.
func _start_key_cursor() -> void:
	_key_aiming = true
	var under := _cell_at(_mouse())
	var centre := Vector2i(board.grid.width / 2, board.grid.height / 2)
	key_cell = under if board.grid.in_bounds(under) and not _coop() else centre


## Pans the view so the keyboard cursor stays CURSOR_MARGIN inside the window.
func _follow_key_cell() -> void:
	var at := _cell_center(key_cell)
	var keep := _iso_window().grow(-CURSOR_MARGIN)
	var inside := at.clamp(keep.position, keep.end)
	if inside != at:
		iso.pan(inside - at)
		_camera_moved()


## WASD (and the arrow keys, unless they aim) pan the view while held.
func _pan_with_keys(delta: float) -> void:
	if not (input_enabled and board):
		return
	var arrows: bool = not Settings.value("keyboard_cursor") and not _coop()
	var push := Vector2.ZERO
	if Input.is_key_pressed(KEY_A) or (arrows and Input.is_key_pressed(KEY_LEFT)):
		push.x += 1.0
	if Input.is_key_pressed(KEY_D) or (arrows and Input.is_key_pressed(KEY_RIGHT)):
		push.x -= 1.0
	if Input.is_key_pressed(KEY_W) or (arrows and Input.is_key_pressed(KEY_UP)):
		push.y += 1.0
	if Input.is_key_pressed(KEY_S) or (arrows and Input.is_key_pressed(KEY_DOWN)):
		push.y -= 1.0
	if push != Vector2.ZERO:
		iso.pan(push.normalized() * PAN_SPEED * delta)
		_camera_moved()


func _camera_moved() -> void:
	_meter_key = ""  # meters are placed in canvas pixels; place them again


## Fits the whole board inside `area` (canvas pixels) and makes that the view C returns to (the
## floe editor leaves room for its panel).
func fit_to(area: Rect2) -> void:
	iso.fit(area)
	_camera_moved()


## Back to the game's own fit.
func refit() -> void:
	fit_to(FIT_AREA)


## The cell under a canvas point.
func cell_under(point: Vector2) -> Vector2i:
	return _cell_at(get_global_transform_with_canvas().affine_inverse() * point)


## Co-op: two crews, the mouse's and the keys'.
func _coop() -> bool:
	return run != null and run.mode == "coop"


## The crew a wall dug now belongs to: the player whose turn it is in versus, else the mouse's (0).
func _turn_crew() -> int:
	return run.versus.turn if run and run.versus else 0


## The part of the canvas the 3D board shows through, and where the pointer picks cells: all of
## it. A zoomed board runs under the HUD, whose text has a dark edge so it reads over the ice.
func _iso_window() -> Rect2:
	return Rect2(Vector2.ZERO, get_viewport_rect().size)


## The pointer in the field's own coordinates (it moves when the screen shakes).
func _mouse() -> Vector2:
	return get_global_transform_with_canvas().affine_inverse() * _pointer


## Space: the next wall turns. With Diagonal Walls it cycles across, down, then the diagonals.
## `crew` 1 turns the keyboard crew's wall in co-op.
func _turn(crew := 0) -> void:
	_hud_events = true
	var now_vertical := key_vertical if crew == 1 else vertical
	var now_diagonal := key_diagonal if crew == 1 else diagonal
	if board and board.diagonal_walls:
		var order := [[false, 0], [true, 0], [false, 1], [false, 2]]
		var at := 0
		for i in order.size():
			if order[i][0] == now_vertical and order[i][1] == now_diagonal:
				at = i
		var next: Array = order[(at + 1) % order.size()]
		now_vertical = next[0]
		now_diagonal = next[1]
	else:
		now_vertical = not now_vertical
		now_diagonal = 0
	if crew == 1:
		key_vertical = now_vertical
		key_diagonal = now_diagonal
	else:
		vertical = now_vertical
		diagonal = now_diagonal
	Audio.play("turn", 1.12 if now_vertical or now_diagonal != 0 else 1.0)
	turned.emit()


## The pointer (or the keyboard cursor) on the board, in cells; (-1, -1) off it.
func _pointer_cells() -> Vector2:
	if _keys_aim():
		return Vector2(key_cell) + Vector2(0.5, 0.5)
	var at := _cells_at(_mouse())
	if board and board.grid.in_bounds(Vector2i(at.floor())):
		return at
	return Vector2(-1, -1)


## Digs a wall at a cell for a crew, its way (`along`: vertical; `slant`: diagonal), by default the
## way the mouse crew's next wall runs.
func _try_wall(cell: Vector2i, cross: bool, crew := 0, along: Variant = null, slant: Variant = null) -> void:
	var wall_vertical: bool = vertical if along == null else along
	var wall_diagonal: int = diagonal if slant == null else slant
	var blocker := board.start_blocker(cell, crew)
	if board.start_wall(cell, wall_vertical, cross, wall_diagonal if board.diagonal_walls else 0, crew):
		return
	if board.grid.in_bounds(cell) and board.state == Board.State.PLAYING:
		Audio.play("blocked")
		_floor_ring(Vector2(cell) + Vector2(0.5, 0.5), 4.0, 18.0, 0.25, Palette.c("bad"))
		# Say why, at most twice a second: a refused click otherwise does nothing a player can read.
		var busy := "Your crew is still digging" if _coop() else "Wall still building"
		var why: String = {"busy": busy, "ball": "A penguin is in the way", "wall": "A wall is in the way",
			"pool": "Too slushy: start on solid ice", "tether": "A mated pair's tether is in the way"}.get(blocker, "")
		if why != "" and _now - _last_refusal > 0.5:
			_last_refusal = _now
			_float(why, _cell_center(cell) + Vector2(0, -14), Palette.c("text"), 15)


# --- Effects ----------------------------------------------------------------------------------


func _start_sweep(wall_id: int, cells: PackedVector2Array) -> void:
	var from: Vector2 = Vector2(_wall_origins.get(wall_id, Vector2i(cells[0])))
	var stagger := not _reduced()
	for c in cells:
		var delay := minf(c.distance_to(from) * SWEEP_PER_CELL, SWEEP_MAX) if stagger else 0.0
		_sweep[Vector2i(c)] = _now + delay


func _ring(at: Vector2, r0: float, r1: float, life: float, color: Color, width := 2.0) -> void:
	if _reduced():
		return
	_rings.append({"at": at, "r0": r0, "r1": r1, "t0": _now, "life": life, "color": color, "width": width})


## A ring that spreads across the ice (an ellipse as drawn) from `cells`, raised to `height`.
## Radii are in canvas pixels at the zoom it starts at, as for _ring.
func _floor_ring(cells: Vector2, r0: float, r1: float, life: float, color: Color, width := 2.0, height := 0.0) -> void:
	if _reduced():
		return
	_rings.append({"cells": cells, "height": height, "r0": r0 / iso.scale, "r1": r1 / iso.scale, "t0": _now,
		"life": life, "color": color, "width": width})


func _burst(at: Vector2, color: Color, count: int, speed: float) -> void:
	if _reduced():
		return
	for i in count:
		var angle := _rng.randf() * TAU
		var velocity := Vector2.from_angle(angle) * speed * _rng.randf_range(0.4, 1.0)
		_particles.append({"pos": at, "vel": velocity, "t0": _now, "life": _rng.randf_range(0.4, 0.8), "color": color, "size": _rng.randf_range(2.0, 4.0)})


## Bits of a broken half (`rect`, in cells) flying apart: 3D chunks on the board.
func _shards(rect: Rect2) -> void:
	if _reduced():
		return
	_iso_board.shatter(rect, _rng)


func _float(text: String, at: Vector2, color: Color, size: int) -> void:
	_floaters.append({"text": text, "at": at, "t0": _now, "color": color, "size": size})


func _update_particles(delta: float) -> void:
	while not _later_voices.is_empty() and _now >= float(_later_voices[0]["t"]):
		var due: Dictionary = _later_voices.pop_front()
		_voice_of(due["kind"], due["at"])
	for p in _particles:
		p["pos"] += p["vel"] * delta
		p["vel"] *= exp(-3.0 * delta)
	_particles = _particles.filter(func(p: Dictionary) -> bool: return _now - p["t0"] < p["life"])
	_rings = _rings.filter(func(r: Dictionary) -> bool: return _now - r["t0"] < r["life"])
	_floaters = _floaters.filter(func(f: Dictionary) -> bool: return _now - f["t0"] < 1.2)
	_crew_poses = _crew_poses.filter(func(c: Dictionary) -> bool: return _now - c["t0"] < CREW_POSE_TIME)
	_mittens = _mittens.filter(func(m: Dictionary) -> bool: return _now - m["t0"] < MITTEN_FLIGHT + MITTEN_REST)
	_captions = Captions.expire(_captions, _now)
	_edge_cues = _edge_cues.filter(func(c: Dictionary) -> bool: return _now - c["t0"] < Captions.EDGE_LIFE)
	_snaps = _snaps.filter(func(s: Dictionary) -> bool: return _now - s["t0"] < SNAP_TIME)
	_pulses = _pulses.filter(func(p: Dictionary) -> bool: return _now - p["t0"] < LOCK_PULSE)


# --- Geometry ---------------------------------------------------------------------------------


## A canvas point as a position on the floor, in cells: where the pointer's line of sight meets
## the floor, so a click on a block's top aims at the cell behind it; walls can't start on
## filled cells anyway.
func _cells_at(point: Vector2) -> Vector2:
	return iso.screen_to_cell(point)


func _cell_at(point: Vector2) -> Vector2i:
	if not _iso_window().has_point(point):
		return Vector2i(-1, -1)  # under the frame: the board there is hidden
	var local := _cells_at(point)
	return Vector2i(floori(local.x), floori(local.y))


## A floor position in cells (optionally raised, in cells) on the canvas.
func _to_screen(cells: Vector2, height := 0.0) -> Vector2:
	return iso.cell_to_screen(cells, height)


## The same, for outside callers (scenes/dev/film.gd aims the pointer with it).
func cell_to_screen(cells: Vector2) -> Vector2:
	return _to_screen(cells)


## How the floor maps to the canvas, for the test state: the canvas point of cell corner (0, 0)
## and the canvas step for one cell along x and along y. The map is affine.
func floor_state() -> Dictionary:
	var o := _to_screen(Vector2.ZERO)
	var x := _to_screen(Vector2.RIGHT) - o
	var y := _to_screen(Vector2.DOWN) - o
	return {"origin": [snappedf(o.x, 0.001), snappedf(o.y, 0.001)], "x": [snappedf(x.x, 0.001), snappedf(x.y, 0.001)],
		"y": [snappedf(y.x, 0.001), snappedf(y.y, 0.001)]}


func _cell_center(cell: Vector2i) -> Vector2:
	return _to_screen(Vector2(cell) + Vector2(0.5, 0.5))


## A rect of cells on the canvas: the bounding box of the rect raised from the floor to `height`.
func _rect_to_screen(rect: Rect2, height := 0.0) -> Rect2:
	return iso.rect_to_screen(rect, 0.0, height)


## Fills (or outlines, given a width) a rect of cells on the floor, or raised to `height`, as the
## polygon it projects to.
func _draw_cells_rect(rect: Rect2, color: Color, width := -1.0, height := 0.0) -> void:
	var points := iso.rect_polygon(rect, height)
	if width < 0.0:
		# A quad as a primitive, batched (a polygon gets its own GPU buffer: see _draw_strip).
		draw_primitive(points, PackedColorArray([color, color, color, color]), PackedVector2Array())
	else:
		points.append(points[0])
		_draw_strip(points, color, width)


## The rect a list of cells covers, in cells.
func _cells_bounds(cells: PackedVector2Array) -> Rect2:
	var rect := Rect2(cells[0], Vector2.ONE)
	for c in cells:
		rect = rect.expand(c).expand(c + Vector2.ONE)
	return rect


func _wall_point(wall_id: int) -> Vector2:
	if _wall_origins.has(wall_id):
		return _cell_center(_wall_origins[wall_id])
	return _field_rect().get_center()


## The field's bounding box on the canvas, kept inside the window when zoomed in.
func _field_rect() -> Rect2:
	var box := iso.rect_to_screen(Rect2(Vector2.ZERO, Vector2(board.grid.width, board.grid.height)), 0.0, IsoProjection.BORDER_HEIGHT)
	var clipped := box.intersection(_iso_window())
	return clipped if clipped.has_area() else _iso_window()


## The experience bar: a hairline along the top edge of the screen.
func _xp_bar_rect() -> Rect2:
	return Rect2(0, 0, get_viewport_rect().size.x, 4)


# --- Drawing ----------------------------------------------------------------------------------


func _draw() -> void:
	if board == null:
		return
	_draw_holes()
	_draw_fault()
	_draw_ghost()
	_draw_leopard()
	if input_enabled:
		_draw_preview()
		_draw_survey()
		_draw_press_ring()
	_draw_halves()
	_draw_storm()
	_draw_crumbling()
	_draw_snaps()
	_draw_balls()
	_draw_tethers()
	_draw_wind()
	_draw_rings_and_particles()
	if board.fog:
		_draw_fog()
	if run:
		if not run.is_one_floe() and run.cards_between():
			_draw_xp_bar()


## What the layers show, as keys: a layer draws again only when its key changes (the top layer
## each frame while it shows anything, and once more to clear).
func _redraw_layers() -> void:
	var busy := board != null and (_flash > 0.0 or not menu_open and (tip != "" or not _floaters.is_empty() or not _mittens.is_empty()
		or not _captions.is_empty() or not _edge_cues.is_empty()))
	if busy or _top_busy:
		_top_layer.queue_redraw()
	_top_busy = busy
	# On a busy frame (the board's events, or the HUD redrawing) the fish and the pen meters wait,
	# and the meters wait a frame more after the fish redraw, for at most LAYERS_WAIT_MOST frames
	# (twice that for the meters behind the fish): a capture redrew the HUD, the fish and the
	# meters on one frame, the slowest of the stage on the web build.
	var waited := _layers_waited
	_layers_waited += 1
	if _hud_events_now and waited < LAYERS_WAIT_MOST:
		return
	var under := ""
	if board:
		under = "%d %d %s %s %s %s" % [board.grid.get_instance_id(), board.grid.version, iso.scale, iso.anchor, iso.target, Palette.colorblind]
	if under != _under_drawn:
		_under_drawn = under
		_under_layer.queue_redraw()
		if waited < LAYERS_WAIT_MOST * 2:
			return
	# (The pen meters' layer draws nothing now: the pen line is in the HUD.)
	_layers_waited = 0


func _draw_under_layer() -> void:
	if board:
		_draw_fish(_under_layer)


func _draw_meters_layer() -> void:
	if _meters_drawn != "":
		_draw_pen_meters(_meters_layer)


func _draw_top_layer() -> void:
	if board == null:
		return
	var ci := _top_layer
	if not _glyphs_warm and _frames_run > WARM_GLYPHS_AFTER:
		_warm_glyphs(ci)
	if not menu_open:
		_draw_mittens(ci)
		_draw_floaters(ci)
		_draw_tip(ci)
		_draw_edge_cues(ci)
		_draw_captions(ci)
	if _flash > 0.0:
		var view := get_viewport_rect().size
		var red := Palette.c("bad")
		ci.draw_rect(Rect2(-position, view), Color(red, FLASH_MAX * _flash))
		ci.draw_rect(_field_rect().grow(3.0), Color(red, _flash), false, 4.0)


## The ghost (a Daily Floe's best run today): each half it had set by this step on this floe, as a
## faint footprint on the ice with a dashed edge (each cell of a diagonal one).
func _draw_ghost() -> void:
	if ghost == null or run == null:
		return
	var walls := ghost.ghost_walls(run.stage, run.route, board.steps)
	if walls.is_empty():
		return
	var shade := Color(Palette.c("ghost"), 0.16)
	var edge := Color(Palette.c("ghost"), 0.6)
	for cells in walls:
		var rect := _cells_bounds(cells)
		if rect.size.x * rect.size.y > cells.size() + 0.5:
			for c in cells:
				_draw_cells_rect(Rect2(c, Vector2.ONE).grow(-0.1), shade)
			continue
		_draw_cells_rect(rect.grow(-0.08), shade)
		var corners := iso.rect_polygon(rect.grow(-0.08), 0.0)
		for i in 4:
			_draw_dashed_screen(corners[i], corners[(i + 1) % 4], edge, 1.5)


## A dashed line between two canvas points.
func _draw_dashed_screen(a: Vector2, b: Vector2, color: Color, width: float) -> void:
	var dashes := maxi(1, int(a.distance_to(b) / 6.0))
	var pairs := PackedVector2Array()
	for i in range(0, dashes, 2):
		pairs.append(a.lerp(b, float(i) / dashes))
		pairs.append(a.lerp(b, minf(1.0, float(i + 1) / dashes)))
	draw_multiline(pairs, color, width)


## A snow lip round each open breathing hole, and a slow swell in it (still under reduced motion).
func _draw_holes() -> void:
	if not board.grid.has_holes():
		return
	var rim := Palette.c("hole_rim")
	var swell := 0.0 if _reduced() else _now * 2.2
	for pair in board.grid.hole_pairs():
		for cell: Vector2i in pair:
			if not board.grid.is_hole(cell):
				continue
			var centre := Vector2(cell) + Vector2(0.5, 0.5)
			for ring in 2:
				var radius := 0.46 if ring == 0 else 0.22 + 0.06 * sin(swell + cell.x + cell.y)
				var points := PackedVector2Array()
				for i in 13:
					points.append(_to_screen(centre + Vector2.from_angle(i * TAU / 12.0) * radius))
				_draw_strip(points, rim if ring == 0 else Color(rim, 0.35), 2.0 if ring == 0 else 1.0)


## A line through `points` as separate segments. Godot's web renderer turns a wide or
## antialiased polyline into a polygon with its own GPU buffer, made and freed on every redraw (at
## stage 12 that halved the frame rate); plain segments are batched with the rest of the frame.
## One draw for all the segments (a wide line each is its own draw on the web build).
func _draw_strip(points: PackedVector2Array, color: Color, width: float) -> void:
	if points.size() < 2:
		return
	var pairs := PackedVector2Array()
	pairs.resize((points.size() - 1) * 2)
	for i in points.size() - 1:
		pairs[i * 2] = points[i]
		pairs[i * 2 + 1] = points[i + 1]
	draw_multiline(pairs, color, width)


## A white disc, drawn tinted as a dot: dots as textured squares are drawn together, where
## each draw_circle was a draw of its own.
static var DISC: Texture2D = _disc(32)


static func _disc(size: int) -> Texture2D:
	var image := Image.create_empty(size, size, false, Image.FORMAT_LA8)
	var centre := Vector2(size, size) * 0.5
	for y in size:
		for x in size:
			var cover := clampf(size * 0.5 - Vector2(x + 0.5, y + 0.5).distance_to(centre) + 0.5, 0.0, 1.0)
			image.set_pixel(x, y, Color(1, 1, 1, cover))
	return ImageTexture.create_from_image(image)


func _draw_dot(at: Vector2, radius: float, color: Color) -> void:
	draw_texture_rect(DISC, Rect2(at - Vector2(radius, radius), Vector2(radius, radius) * 2.0), false, color)


## The wall a click would build. Its path shows only when the click would work, so a coloured
## band never reads as "where a wall will end". While every crew is busy it shows a grey outline; on a ball or a growing wall, just the cell in red. Over a filled cell, a small
## mark beside the cursor still shows which way the next wall will grow.
func _draw_preview() -> void:
	_preview_mode = "none"
	if board.state != Board.State.PLAYING:
		return
	if _coop():
		# The keyboard crew's cursor, outlined in its parka, and its own wall's path.
		if _key_aiming:
			_draw_cells_rect(Rect2(key_cell, Vector2.ONE).grow(0.12), _crew_color(1), 3.0)
			var mode_now := _preview_mode
			_draw_preview_at(key_cell, key_vertical, key_diagonal, 1, false)
			_preview_mode = mode_now
		if board.grid.in_bounds(hover_cell):
			_draw_cells_rect(Rect2(hover_cell, Vector2.ONE).grow(0.12), _crew_color(0), 2.0)
	if not board.grid.in_bounds(hover_cell):
		return
	if _keys_aim():
		# The keyboard cursor: a bright outline on its cell, wherever it is.
		_draw_cells_rect(Rect2(key_cell, Vector2.ONE).grow(0.12), Palette.c("text"), 2.5)
	_draw_preview_at(hover_cell, vertical, diagonal, _turn_crew(), true)


## One crew's preview at a cell, its way. `pointer`: the mouse's (its direction mark follows the
## pointer over a filled cell).
func _draw_preview_at(cell: Vector2i, along: bool, slant: int, crew: int, pointer: bool) -> void:
	var dim := Palette.c("text_dim")
	var cell_rect := Rect2(cell, Vector2.ONE)
	var origin := _rect_to_screen(cell_rect)
	if board.grid.is_filled(cell):
		_preview_mode = "filled"
		if _shows_direction() and pointer:
			_draw_direction_icon(_mouse() + Vector2(20, 18), dim, self, along, slant)
		return
	var blocker := board.start_blocker(cell, crew)
	var old_red := blocker == "busy" and TestHooks.planted("red_busy_preview")
	if blocker == "busy" and not old_red:
		_preview_mode = "busy"
		_draw_cells_rect(cell_rect, Color(dim, 0.7), 1.5)
		_draw_direction_icon(origin.get_center() + Vector2(20, 18), dim, self, along, slant)
		return
	var color := Palette.c("preview") if blocker == "" else Palette.c("preview_blocked")
	_preview_mode = "ok" if blocker == "" else "blocked"
	if blocker != "" and not old_red:
		_draw_cells_rect(cell_rect, color)
		_draw_cells_rect(cell_rect, Color(color, color.a * 2.5), 2.0)
		return
	var cross := board.crossbeam and Input.is_key_pressed(KEY_SHIFT)
	for direction in Board.wall_directions(along, cross, 0 if cross or not board.diagonal_walls else slant):
		var half := WallHalf.new(0, cell, direction)
		half.length = half.target_length(board.grid)
		if half.is_diagonal():
			for box in half.boxes().slice(1):
				_draw_cells_rect(box, color)
			continue
		# Each half without its origin cell, which is painted once below.
		var back_side: Side = {Vector2i.RIGHT: SIDE_LEFT, Vector2i.LEFT: SIDE_RIGHT, Vector2i.DOWN: SIDE_TOP, Vector2i.UP: SIDE_BOTTOM}[direction]
		_draw_cells_rect(half.rect().grow_side(back_side, -1.0), color)
	_draw_cells_rect(cell_rect, color)
	_draw_cells_rect(cell_rect, Color(color, color.a * 2.5), 2.0)


## Whether the next wall's direction is shown off the field (off under its plant).
func _shows_direction() -> bool:
	return not TestHooks.planted("no_direction_icon")


## A small bar the way the next wall will grow: along the grid axis the wall will follow, as
## drawn on screen. `way` and `slant` default to the mouse crew's direction.
func _draw_direction_icon(centre: Vector2, color: Color, ci: CanvasItem = self, way: Variant = null, slant: Variant = null) -> void:
	var wall_vertical: bool = vertical if way == null else way
	var wall_diagonal: int = diagonal if slant == null else slant
	var along := iso.axis(wall_vertical)
	if wall_diagonal != 0 and board and board.diagonal_walls:
		along = (iso.axis(false) + iso.axis(true) * (1.0 if wall_diagonal == 1 else -1.0)).normalized()
	var long := along * 9.0
	var short := along.orthogonal() * 3.0
	ci.draw_line(centre - long, centre + long, color, 3.0)
	ci.draw_line(centre - long - short, centre - long + short, color, 2.0)
	ci.draw_line(centre + long - short, centre + long + short, color, 2.0)


## A growing half's colour: its crew's parka. Two crews share a wall (blue digs up and left, orange
## down and right), except in co-op and versus, where each wall is one crew's.
func _half_color(half: WallHalf) -> Color:
	return _wall_color(half.wall_id, Vector2(half.direction))


## The colour of a wall's half that grows `way`.
func _wall_color(wall_id: int, way: Vector2) -> Color:
	if run and (run.versus or _coop()):
		return _crew_color(board.wall_crew(wall_id))
	return Palette.c("half_a") if way.x + way.y < 0 else Palette.c("half_b")


## A broken half's crew slumps at its tip: the end of its cells away from where the wall started.
func _slump_at(wall_id: int, rect: Rect2) -> void:
	var start := Vector2(_wall_origins.get(wall_id, Vector2i(rect.position))) + Vector2(0.5, 0.5)
	var centre := rect.get_center()
	var tip := centre
	if rect.size.x >= rect.size.y:
		tip.x = rect.end.x - 0.5 if start.x <= centre.x else rect.position.x + 0.5
	if rect.size.y >= rect.size.x:
		tip.y = rect.end.y - 0.5 if start.y <= centre.y else rect.position.y + 0.5
	_crew_poses.append({"at": tip, "pose": "slump", "color": _wall_color(wall_id, (tip - start).sign()), "t0": _now})


static func _crew_color(crew: int) -> Color:
	return Palette.c("half_a") if crew == 0 else Palette.c("half_b")


## Outlines around the top of each growing 3D wall (which has its own colour and stripes): a
## pulsing red one while a ball is close, a white one while the walls are shielded.
func _draw_halves() -> void:
	_danger_count = 0
	for half in board.halves:
		var danger := _in_danger(half) and not TestHooks.planted("no_danger_cue")
		var outline := half.boxes()  # one box for a straight half, each cell's for a diagonal
		if danger:
			_danger_count += 1
			# A thick outline that pulses (steady under reduced motion).
			var beat := 1.0 if _reduced() else 0.55 + 0.45 * sin(_now * 18.0)
			for box in outline:
				_draw_cells_rect(box.grow(0.25), Color(Palette.c("bad"), beat), 3.0, IsoProjection.BLOCK_HEIGHT)
		if board.shield_hits > 0 or board.is_unbreakable(half.wall_id):
			for box in outline:
				_draw_cells_rect(box.grow(0.1), Palette.c("text"), 2.0, IsoProjection.BLOCK_HEIGHT)


## Whether a free ball is within DANGER_CELLS of a growing half (its edge, not its centre).
func _in_danger(half: WallHalf) -> bool:
	for ball in board.balls:
		if ball.locked or ball.kind == Ball.Kind.EGG:
			continue
		if half.gap_to(ball.position, ball.radius) < DANGER_CELLS:
			return true
	return false


## A flash on each new wall's top face.
func _draw_snaps() -> void:
	for snap in _snaps:
		var k: float = (_now - snap["t0"]) / SNAP_TIME
		var color := Color(1, 1, 1, 0.85 * (1.0 - k) * (1.0 - k))
		_draw_cells_rect((snap["cells"] as Rect2).grow(0.1 * (1.0 - k)), color, -1.0, IsoProjection.BLOCK_HEIGHT)


# --- Phase 2 marks ------------------------------------------------------------------------------
# Each mark has a shape as well as a colour, and holds still under reduced motion.


## The voices of a pen that just locked: its rarest two kinds (Voices), each panned toward
## where its creature is on screen.
func _huddle_voices(region: int) -> void:
	var penned: Array[Ball] = []
	for ball in board.balls:
		if board.regions.region_at(ball.cell()) == region:
			penned.append(ball)
	for ball in Voices.speakers(penned):
		_voice_of(ball.kind, ball.position, -4.0)


## Voices waiting for their moment: {t (effect clock), kind, at}, soonest first.
var _later_voices: Array[Dictionary] = []
const BREAK_VOICE_DELAY := 0.3


## A creature's voice from where it is (cells), panned by where that is on screen. Nothing for
## kind -1 (the leopard seal, which has its own sounds).
func _voice_of(kind: int, at: Vector2, gain_db := 0.0) -> void:
	if kind < 0:
		return
	Audio.voice(Voices.sound_for(kind), Voices.pan(_to_screen(at).x, get_viewport_rect().size.x), gain_db)


## A small fish on each fish-pile cell still open.
func _draw_fish(ci: CanvasItem) -> void:
	var fish_key := "%d %d" % [board.grid.get_instance_id(), board.grid.version]
	if _fish_key != fish_key:
		_fish_key = fish_key
		_fish_cells = board.grid.terrain_cells(Grid.TERRAIN_FISH)
	if _fish_cells.is_empty():
		return
	var body := Palette.c("fish")
	var edge := Palette.c("ink")
	var size := clampf(iso.scale * 0.28, 2.0, 9.0)
	# Every fish as one list of triangles: a draw each (four a fish) cost the web build 2 ms
	# whenever the floe changed.
	var points := PackedVector2Array()
	var colors := PackedColorArray()
	for c in _fish_cells:
		if not board.grid.is_open(Vector2i(c)):
			continue
		var at := _to_screen(c + Vector2(0.5, 0.5))
		var flip := 1.0 if int(c.x + c.y) % 2 == 0 else -1.0
		var tail := at + Vector2(-size * 1.3 * flip, 0.0)
		points.append_array([tail, tail + Vector2(-size * 0.7 * flip, -size * 0.6), tail + Vector2(-size * 0.7 * flip, size * 0.6)])
		colors.append_array([body, body, body])
		_add_fan(points, colors, at, Vector2(size * 1.25, size * 1.25 * 0.55), edge)
		_add_fan(points, colors, at, Vector2(size, size * 0.55), body)
		var eye := maxf(1.0, size * 0.18)
		_add_fan(points, colors, at + Vector2(size * 0.5 * flip, -size * 0.12), Vector2(eye, eye), edge)
	if points.is_empty():
		return
	var indices := PackedInt32Array()
	indices.resize(points.size())
	for i in points.size():
		indices[i] = i
	RenderingServer.canvas_item_add_triangle_array(ci.get_canvas_item(), indices, points, colors)


## An ellipse (radii `radii`) around `centre`, as FAN_STEPS triangles added to a triangle list.
const FAN_STEPS := 16
static var FAN_RING := _unit_ring(FAN_STEPS)


static func _add_fan(points: PackedVector2Array, colors: PackedColorArray, centre: Vector2, radii: Vector2, color: Color) -> void:
	for i in FAN_STEPS:
		points.append_array([centre, centre + FAN_RING[i] * radii, centre + FAN_RING[i + 1] * radii])
		colors.append_array([color, color, color])


## The fault line (Cracks): the cracked part as a dark jagged line, the rest of its course faint
## and dotted, so its way across the floe can be read before it gets there.
func _draw_fault() -> void:
	var fault := board.grid.fault
	if fault.is_empty():
		return
	var crack := Palette.c("crack")
	var cracked := board.grid.cracked_cells()
	var done := cracked.size()
	for i in fault.size() - 1:
		var a := _to_screen(Vector2(fault[i]) + Vector2(0.5, 0.5) + Vector2(0.18, -0.12) * (1.0 if i % 2 == 0 else -1.0))
		var b := _to_screen(Vector2(fault[i + 1]) + Vector2(0.5, 0.5) + Vector2(0.18, -0.12) * (1.0 if i % 2 == 1 else -1.0))
		if i + 1 < done:
			draw_line(a, b, crack, 3.0)
		elif i % 2 == 0:
			draw_line(a, a.lerp(b, 0.5), Color(crack, 0.35), 2.0)


## The leopard seal: a long dark shape under the ice, and bubbles with a "!" at the hole it's
## coming up through (still circles under reduced motion).
func _draw_leopard() -> void:
	if not board.leopard or board.state != Board.State.PLAYING:
		return
	var shade := Palette.c("leopard")
	if board.leopard_phase == "warning":
		var centre := Vector2(board.leopard_cell) + Vector2(0.5, 0.5)
		var k := 1.0 - board.leopard_timer / Board.LEOPARD_WARN
		for i in 3:
			var t := 0.3 * i if _reduced() else fposmod(_now * 1.6 + i * 0.33, 1.0)
			var r := 0.15 + 0.35 * t
			var points := PackedVector2Array()
			for j in 13:
				points.append(_to_screen(centre + Vector2.from_angle(j * TAU / 12.0) * r))
			_draw_strip(points, Color(Palette.c("ball_mark"), 0.9 - t * 0.6), 2.0)
		# The danger zone, filling in as it comes up.
		_draw_floor_ring(centre, board.leopard_reach + 0.5, Color(Palette.c("bad"), 0.35 + 0.55 * k), true)
		var mark := _to_screen(centre) + Vector2(0, -22)
		draw_string_outline(UiStyle.heading(), mark + Vector2(-20, 0), "!", HORIZONTAL_ALIGNMENT_CENTER, 40, 24, 5, Palette.c("ink"))
		draw_string(UiStyle.heading(), mark + Vector2(-20, 0), "!", HORIZONTAL_ALIGNMENT_CENTER, 40, 24, Palette.c("bad"))
		return
	var at := board.leopard_position()
	var heading := Vector2.from_angle(board.time * 0.7 + PI * 0.5)
	var points := PackedVector2Array()
	for j in 16:
		var a := j * TAU / 16.0
		var local := Vector2(cos(a) * 1.8, sin(a) * 0.55)
		points.append(_to_screen(at + local.rotated(heading.angle())))
	draw_colored_polygon(points, shade)
	# Its front flippers, so it reads as an animal and not a puddle.
	for side in [1.0, -1.0]:
		var root := at + heading * 0.5
		var tip := root + heading.rotated(side * 2.2) * 1.0
		draw_line(_to_screen(root), _to_screen(tip), shade, maxf(2.0, iso.scale * 0.25))


## Walls on thin ice that will crumble: an X on each cell and the seconds left.
func _draw_crumbling() -> void:
	for entry in board.crumbling():
		var bad := Palette.c("bad")
		var cells: PackedVector2Array = entry["cells"]
		for c in cells:
			var a := _to_screen(c + Vector2(0.2, 0.2), IsoProjection.BLOCK_HEIGHT)
			var b := _to_screen(c + Vector2(0.8, 0.8), IsoProjection.BLOCK_HEIGHT)
			var d := _to_screen(c + Vector2(0.8, 0.2), IsoProjection.BLOCK_HEIGHT)
			var e := _to_screen(c + Vector2(0.2, 0.8), IsoProjection.BLOCK_HEIGHT)
			draw_line(a, b, bad, 2.0)
			draw_line(d, e, bad, 2.0)
		if cells.is_empty():
			continue
		var left := maxf(0.0, entry["at"] - board.time)
		var centre := _to_screen(_cells_bounds(cells).get_center(), IsoProjection.BLOCK_HEIGHT) + Vector2(-30, -10)
		draw_string_outline(UiStyle.heading(), centre, "%.0f" % ceilf(left), HORIZONTAL_ALIGNMENT_CENTER, 60, 18, 5, Palette.c("ink"))
		draw_string(UiStyle.heading(), centre, "%.0f" % ceilf(left), HORIZONTAL_ALIGNMENT_CENTER, 60, 18, bad)


## Each mated pair's tether as a dashed rope (red once it's pulled tight); a sleeping seal's
## "Zz" and a sleeping huddle's; a netted creature's net; Swap's two picks joined by a dashed line.
## The Storm's warning: every cell of the ring about to sink, hatched and outlined, flashing (held
## steady under reduced motion), so it reads without colour or motion.
## The Storm's doomed ring as drawn: its cells' quads, outlines and slashes on the canvas, worked
## out once for the ring and the view (drawing them cell by cell cost the web build 4 ms a frame
## through the warning).
var _storm_key := []
var _storm_fill := PackedVector2Array()
var _storm_fill_index := PackedInt32Array()
var _storm_fill_colors := PackedColorArray()
var _storm_edges := PackedVector2Array()
var _storm_slashes := PackedVector2Array()


func _draw_storm() -> void:
	if board.storm_at < 0.0 or board.state != Board.State.PLAYING:
		return
	# The floor maps to the canvas affinely: three points fix the view.
	var key := [board.storm_cells, iso.cell_to_screen(Vector2.ZERO), iso.cell_to_screen(Vector2.RIGHT), iso.cell_to_screen(Vector2.DOWN)]
	if key != _storm_key:
		_storm_key = key
		_build_storm_shapes()
	var bad := Palette.c("bad")
	var pulse := 0.6 if _reduced() else 0.35 + 0.3 * absf(sin(_now * 9.0))
	_storm_fill_colors.fill(Color(bad, pulse * 0.45))
	RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), _storm_fill_index, _storm_fill, _storm_fill_colors)
	draw_multiline(_storm_edges, Color(bad, pulse + 0.2), 1.5)
	draw_multiline(_storm_slashes, Color(Palette.c("ink"), 0.6), 1.5)


func _build_storm_shapes() -> void:
	_storm_fill = PackedVector2Array()
	_storm_fill_index = PackedInt32Array()
	_storm_edges = PackedVector2Array()
	_storm_slashes = PackedVector2Array()
	for c in board.storm_cells:
		var rect := Rect2(c, Vector2.ONE)
		var base := _storm_fill.size()
		_storm_fill.append_array(iso.rect_polygon(rect, 0.0))
		_storm_fill_index.append_array(PackedInt32Array([base, base + 1, base + 2, base, base + 2, base + 3]))
		var edge := iso.rect_polygon(rect.grow(-0.08), 0.0)
		for i in edge.size():
			_storm_edges.append(edge[i])
			_storm_edges.append(edge[(i + 1) % edge.size()])
		_storm_slashes.append(_to_screen(c + Vector2(0.2, 0.2)))
		_storm_slashes.append(_to_screen(c + Vector2(0.8, 0.8)))
	_storm_fill_colors.resize(_storm_fill.size())


func _draw_tethers() -> void:
	var rope := Palette.c("tether")
	for line in board.tethers():
		var a: Vector2 = line[0]
		var b: Vector2 = line[1]
		var tight := a.distance_to(b) > Board.TETHER * 0.9
		_draw_dashed(a, b, Palette.c("bad") if tight else rope, 2.5)
	var heading := UiStyle.heading()
	for ball in board.balls:
		if ball.kind == Ball.Kind.SEAL and not ball.awake and not ball.locked:
			var bob := 0.0 if _reduced() else sin(_now * 2.0 + ball.position.x) * 3.0
			var at := _to_screen(ball.position) + Vector2(4, -ball.radius * iso.scale * 3.2 + bob)
			draw_string_outline(heading, at, "Zz", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, 5, Palette.c("ink"))
			draw_string(heading, at, "Zz", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Palette.c("text"))
		if ball.netted:
			var r := ball.radius + 0.35
			_draw_floor_ring(ball.position, r, Palette.c("net"), false)
			for k in 3:
				var off := (k - 1) * r * 0.6
				draw_line(_to_screen(ball.position + Vector2(-r * 0.8, off)), _to_screen(ball.position + Vector2(r * 0.8, off)), Color(Palette.c("net"), 0.8), 1.5)
				draw_line(_to_screen(ball.position + Vector2(off, -r * 0.8)), _to_screen(ball.position + Vector2(off, r * 0.8)), Color(Palette.c("net"), 0.8), 1.5)
	# A huddle asleep in its pile: one "Zz" over it.
	for pen in board.pens:
		if not _shows_locked(pen.locked) or pen.balls.is_empty():
			continue
		var sum := Vector2.ZERO
		var top := 0.0
		var asleep := true
		for ball in pen.balls:
			asleep = asleep and ball.in_pile() and ball.settled
			sum += ball.position
			top = maxf(top, ball.radius)
		if asleep:
			var bob := 0.0 if _reduced() else sin(_now * 1.6 + pen.region) * 3.0
			var at := _to_screen(sum / pen.balls.size()) + Vector2(6, -top * iso.scale * 3.4 + bob)
			draw_string_outline(heading, at, "Zz", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, 5, Palette.c("ink"))
			draw_string(heading, at, "Zz", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Palette.c("text"))
	var pair := board.swap_pair()
	if pair.size() == 2:
		for ball in pair:
			_draw_floor_ring(ball.position, ball.radius + 0.4, Palette.c("xp"), true)
		_draw_dashed(pair[0].position, pair[1].position, Palette.c("xp"), 2.0)


## A dashed line on the ice from a to b (in cells).
func _draw_dashed(a: Vector2, b: Vector2, color: Color, width: float) -> void:
	var length := a.distance_to(b)
	var dashes := maxi(1, int(length / 0.5))
	var pairs := PackedVector2Array()
	for i in range(0, dashes, 2):
		var t0 := float(i) / dashes
		var t1 := minf(1.0, float(i + 1) / dashes)
		pairs.append(_to_screen(a.lerp(b, t0)))
		pairs.append(_to_screen(a.lerp(b, t1)))
	draw_multiline(pairs, color, width)


## Blowing snow along the wind: short streaks drifting downwind (standing still under reduced
## motion, still pointing the way).
func _draw_wind() -> void:
	if not board.wind_on:
		return
	var way := board.wind
	var color := Color(Palette.c("ball_mark"), 0.55)
	var span := Vector2(board.grid.width, board.grid.height)
	var on_floor := iso.floor_transform()
	var reduced := _reduced()
	var streak := on_floor.basis_xform(way * 1.4)
	var left := -streak.normalized().rotated(0.5) * 6.0
	var right := -streak.normalized().rotated(-0.5) * 6.0
	var lines := PackedVector2Array()
	for i in 28:
		var seed_at := Vector2(fposmod(i * 7.31, 1.0), fposmod(i * 3.77 + 0.13, 1.0))
		var drift := Vector2.ZERO if reduced else way * _now * (5.0 + (i % 4))
		var at := on_floor * Vector2(fposmod(seed_at.x * span.x + drift.x, span.x), fposmod(seed_at.y * span.y + drift.y, span.y))
		var tip := at + streak
		lines.append_array([at, tip])
		# An arrowhead on every fourth, so the way reads from a still frame too.
		if i % 4 == 0:
			lines.append_array([tip, tip + left, tip, tip + right])
	draw_multiline(lines, color, 1.5)


## Survey: where each free creature slides in the next second, as a dotted path. The bot's
## prediction code steps copies of them (Board.interact, then Ball.step).
func _draw_survey() -> void:
	if run == null or not run.has("survey") or board.state != Board.State.PLAYING:
		return
	if _now - _survey_at >= SURVEY_EVERY or _now < _survey_at:
		_survey_at = _now
		_survey.clear()
		var clones: Array[Ball] = []
		for ball in board.balls:
			clones.append(ball.copy())
		var ctx := board.context()
		var frozen := board.freeze_left()
		for ball in clones:
			_survey.append(PackedVector2Array([ball.position]))
		for step in int(SURVEY_AHEAD / SURVEY_DT):
			if frozen > 0.0:
				frozen -= SURVEY_DT
			else:
				Board.interact(clones, ctx, SURVEY_DT)
				for ball in clones:
					ball.step(board.grid, SURVEY_DT)
			if step % 4 == 3:
				for i in clones.size():
					_survey[i].append(clones[i].position)
	var color := Color(Palette.c("ball_mark"), 0.85)
	for i in mini(_survey.size(), board.balls.size()):
		if board.balls[i].locked or board.balls[i].is_still():
			continue
		var path := _survey[i]
		for j in range(1, path.size()):
			_draw_dot(_to_screen(path[j]), 2.0 if j < path.size() - 1 else 3.5, Color(color, 1.0 - 0.6 * j / path.size()))


## Fog: dark beyond FOG_RADIUS of the pointer, with a soft edge. The HUD and the meters are
## drawn over it.
func _draw_fog() -> void:
	var centre := board.cursor if board.cursor.x >= 0.0 else Vector2(board.grid.width, board.grid.height) * 0.5
	var fog := Palette.c("fog")
	var clear := Color(fog, 0.0)
	var far := 400.0
	for i in 48:
		var a0 := Vector2.from_angle(i * TAU / 48.0)
		var a1 := Vector2.from_angle((i + 1) * TAU / 48.0)
		var inner := [_to_screen(centre + a0 * (FOG_RADIUS - 1.5)), _to_screen(centre + a1 * (FOG_RADIUS - 1.5))]
		var edge := [_to_screen(centre + a0 * FOG_RADIUS), _to_screen(centre + a1 * FOG_RADIUS)]
		var outer := [_to_screen(centre + a0 * far), _to_screen(centre + a1 * far)]
		draw_polygon(PackedVector2Array([inner[0], inner[1], edge[1], edge[0]]), PackedColorArray([clear, clear, fog, fog]))
		draw_colored_polygon(PackedVector2Array([edge[0], edge[1], outer[1], outer[0]]), fog)


## Marks on the ice under the creatures. The 3D board draws each creature (its shape is its
## mark, so kinds never read by colour alone); a puffin also kicks up snow behind it, a walrus
## sits in a dashed halo only with High-contrast creatures on, and a frozen creature in a ring of
## frost.
## High-contrast creatures (Settings) draws the marks solid and bolder, in ink where the ice is pale.
func _draw_balls() -> void:
	var frozen := board.is_frozen()
	var contrast: bool = Settings.value("high_contrast")
	var mark := Palette.c("ink") if contrast else Palette.c("ball_mark")
	var width := 3.5 if contrast else 2.0
	for ball in board.balls:
		var r := ball.radius * iso.scale
		var floor_at := _to_screen(ball.position)
		match ball.kind:
			Ball.Kind.SWIFT when not ball.is_airborne():
				# The way it's going, as drawn (the floor is turned and foreshortened). No snow is
				# kicked up while it's in the air, which shows the hop from above too.
				var heading := (_to_screen(ball.position + ball.velocity.normalized()) - floor_at).normalized()
				for i in 3:
					var alpha := 1.0 - i * 0.15 if contrast else 0.8 - i * 0.22
					_draw_dot(floor_at - heading * r * (1.8 + i * 1.2), r * (0.5 - i * 0.12) * (1.3 if contrast else 1.0), Color(mark, alpha))
			Ball.Kind.BIG when contrast:
				# Only with High-contrast creatures: the walrus model already reads as itself, and
				# a halo under him the whole stage looked like a stray effect (playtest).
				_draw_floor_ring(ball.position, ball.radius + 0.3, Color(mark, 0.95), true, width)
			Ball.Kind.BULL when contrast:
				# A double ring, with High-contrast creatures only (like the walrus's): he counts as 3
				# and won't share.
				_draw_floor_ring(ball.position, ball.radius + 0.3, Color(mark, 0.95), true, width)
				_draw_floor_ring(ball.position, ball.radius + 0.75, Color(mark, 0.95), false, width)
		if frozen:
			_draw_floor_ring(ball.position, ball.radius + 0.15, Color(Palette.c("frozen"), 0.9), false, width)


## A unit circle in 32 steps, closed.
static var UNIT_RING := _unit_ring(32)


static func _unit_ring(steps: int) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in steps + 1:
		var angle := TAU * i / steps
		points.append(Vector2(cos(angle), sin(angle)))
	return points


## A circle lying on the ice (an ellipse as drawn), dashed or solid.
func _draw_floor_ring(centre: Vector2, radius: float, color: Color, dashed: bool, width := 2.0) -> void:
	var on_floor := iso.floor_transform()
	var points := PackedVector2Array()
	points.resize(UNIT_RING.size())
	for i in UNIT_RING.size():
		points[i] = on_floor * (centre + UNIT_RING[i] * radius)
	if not dashed:
		_draw_strip(points, color, width)
		return
	var dashes := PackedVector2Array()
	for i in range(0, 32, 2):
		dashes.append(points[i])
		dashes.append(points[i + 1])
	draw_multiline(dashes, color, width)


func _draw_rings_and_particles() -> void:
	for ring in _rings:
		var k: float = (_now - ring["t0"]) / ring["life"]
		var eased := 1.0 - pow(1.0 - k, 3.0)
		var radius: float = lerpf(ring["r0"], ring["r1"], eased)
		var color := Color(ring["color"], 0.8 * (1.0 - k))
		var points := PackedVector2Array()
		for i in 49:
			var angle := TAU * i / 48.0
			if ring.has("cells"):
				points.append(_to_screen(ring["cells"] + Vector2(cos(angle), sin(angle)) * radius, ring["height"]))
			else:
				points.append(ring["at"] + Vector2(cos(angle), sin(angle)) * radius)
		_draw_strip(points, color, ring["width"])
	for p in _particles:
		var k: float = (_now - p["t0"]) / p["life"]
		var size: float = p["size"] * (1.0 - k * 0.5)
		draw_rect(Rect2(p["pos"] - Vector2(size, size) * 0.5, Vector2(size, size)), Color(p["color"], 1.0 - k))


## Whether to draw something as locked: false for everything under the hide_locks plant.
func _shows_locked(locked: bool) -> bool:
	return locked and not TestHooks.planted("hide_locks")


## Nothing on the ice: how big an open pen is against its limit is a line in the HUD
## (_draw_pen_line), since a number chip in the middle of the floe was in the way and said nothing
## about what it counted, and a locked pen shows by its rim and its sleeping creatures, not a
## padlock (playtest). The meters' places are still worked out, for the test state.
func _draw_pen_meters(_ci: CanvasItem) -> void:
	pass


## The open pen nearest to locking (its limit the largest share of its area) and how many other
## pens are open: [pen or null, others].
func _pen_to_show() -> Array:
	var best: Board.Pen = null
	var open := 0
	for pen in board.pens:
		if _shows_locked(pen.locked):
			continue
		open += 1
		if best == null or pen.limit / maxf(1.0, pen.area) > best.limit / maxf(1.0, best.area):
			best = pen
	return [best, maxi(0, open - 1)]


## The pen line's words, or "" when no pen is open (or the no_meter plant is on).
func _pen_line_text() -> String:
	if board == null or TestHooks.planted("no_meter"):
		return ""
	var shown := _pen_to_show()
	var pen: Board.Pen = shown[0]
	if pen == null:
		return ""
	var text := "Ice left %s  ·  locks at %s" % [Run.thousands(pen.area), Run.thousands(floori(pen.limit))]
	if shown[1] > 0:
		text += "  ·  +%d more pen%s" % [shown[1], "" if shown[1] == 1 else "s"]
	return text


## Under the huddle count: how much ice the open pen nearest to locking has, the most it may have
## to lock, and a bar that fills as it shrinks toward that.
func _draw_pen_line(ci: CanvasItem) -> void:
	var text := _pen_line_text()
	if text == "":
		return
	var pen: Board.Pen = _pen_to_show()[0]
	var view := _hud_view()
	UiStyle.draw_caps(ci, Vector2(view.x * 0.5 - 250.0, PEN_LINE_Y), text, Palette.c("text"), 500.0, HORIZONTAL_ALIGNMENT_CENTER, 12)
	var bar := Rect2(Vector2(view.x * 0.5 - PEN_BAR_WIDTH * 0.5, PEN_LINE_Y + 8.0), Vector2(PEN_BAR_WIDTH, 3.0))
	var fill := clampf(pen.limit / maxf(1.0, pen.area), 0.0, 1.0)
	ci.draw_rect(bar, Color(Palette.c("text_dim"), 0.3))
	ci.draw_rect(Rect2(bar.position, Vector2(maxf(3.0, bar.size.x * fill), bar.size.y)), Palette.c("xp"))


## Puts each pen's meter at the open cell nearest its centre that has room around it (5 by 3
## cells) and isn't on any growing wall's path, on the floor or as drawn: the chip is a flat
## rectangle on the canvas, so it is checked against each path cell's raised box there too.
## Worked out again only when walls start or set, or the camera moves.
var _pen_rings_key := []
var _pen_rings_cache := {}


## Places the pen meters clear of the walls; true if they moved (their key changed).
func _place_meters() -> bool:
	var key := "%d %d %d" % [board.get_instance_id(), board.grid.version, board.pens.size()]
	for half in board.halves:
		key += " %d%s%s" % [half.wall_id, half.origin, half.direction]
	if key == _meter_key:
		return false
	_meter_key = key
	var paths: Array[Rect2] = []
	for half in board.halves:
		var path := WallHalf.new(half.wall_id, half.origin, half.direction)
		path.length = path.target_length(board.grid)
		paths.append(path.rect())
	_meter_at.clear()
	# The floor maps to the canvas affinely, so a cell's box there is one box moved along.
	var origin := _to_screen(Vector2.ZERO)
	var step_x := _to_screen(Vector2.RIGHT) - origin
	var step_y := _to_screen(Vector2.DOWN) - origin
	var block := _rect_to_screen(Rect2(0, 0, 1, 1), IsoProjection.BLOCK_HEIGHT)
	# Each path as drawn: the whole path's box on the canvas, then each cell's (a wall block's
	# bounding box), so a chip far from a path skips its cells.
	var drawn: Array = []
	for path in paths:
		var cells: Array[Rect2] = []
		for y in range(floori(path.position.y), ceili(path.end.y)):
			for x in range(floori(path.position.x), ceili(path.end.x)):
				cells.append(Rect2(block.position + step_x * x + step_y * y, block.size))
		drawn.append([_rect_to_screen(path, IsoProjection.BLOCK_HEIGHT), cells])
	var labels := board.regions.labels
	var w := board.grid.width
	var centre := func(index: int) -> Vector2:
		return origin + step_x * (index % w + 0.5) + step_y * (index / w + 0.5)
	var pen_rings := _pen_rings()
	for pen in board.pens:
		# The pen's cells in rings around its centre, nearest first; the first that fits wins.
		var rings: Array[PackedInt32Array] = pen_rings[pen.region]
		for ring in rings:
			for index in ring:
				if _meter_fits(Vector2i(index % w, index / w), pen.region, paths, drawn):
					_meter_at[pen.region] = centre.call(index)
					break
			if _meter_at.has(pen.region):
				break
		if _meter_at.has(pen.region):
			continue
		# A pen too narrow for the room around it (often one a wall is cutting through): any
		# of its cells where the chip stays clear of the walls as drawn, or failing that the
		# nearest cell beside the pen where it does.
		for around in [rings, _rings_around(pen.centroid, -1)]:
			for ring in around:
				for index in ring:
					var at: Vector2 = centre.call(index)
					if not _meter_on_walls(at, drawn):
						_meter_at[pen.region] = at
						break
				if _meter_at.has(pen.region):
					break
			if _meter_at.has(pen.region):
				break
	return true


## _rings_around(pen.centroid, pen.region) for every pen at once, by region, in one pass over the
## grid (a pass a pen cost the web build 2 ms each time a wall started or set). Kept until the
## grid changes: a wall starting moves the meters but not the pens.
func _pen_rings() -> Dictionary:
	var key := [board.get_instance_id(), board.grid.version, board.pens.size()]
	if key == _pen_rings_key:
		return _pen_rings_cache
	_pen_rings_key = key
	var by_region := {}
	_pen_rings_cache = by_region
	var centres := {}
	for pen in board.pens:
		by_region[pen.region] = [] as Array[PackedInt32Array]
		centres[pen.region] = pen.centroid
	var labels := board.regions.labels
	var w := board.grid.width
	for index in labels.size():
		var region := labels[index]
		if not centres.has(region):
			continue
		var d := int(Vector2(index % w + 0.5, index / w + 0.5).distance_to(centres[region]))
		var rings: Array[PackedInt32Array] = by_region[region]
		while rings.size() <= d:
			rings.append(PackedInt32Array())
		rings[d].append(index)
	return by_region


## The grid's cells in `region` (every cell for -1) by their distance from `point`, in rings a
## cell wide: rings[d] holds the indices between d and d + 1 cells away.
func _rings_around(point: Vector2, region: int) -> Array[PackedInt32Array]:
	var labels := board.regions.labels
	var w := board.grid.width
	var rings: Array[PackedInt32Array] = []
	for index in labels.size():
		if region >= 0 and labels[index] != region:
			continue
		var d := int(Vector2(index % w + 0.5, index / w + 0.5).distance_to(point))
		while rings.size() <= d:
			rings.append(PackedInt32Array())
		rings[d].append(index)
	return rings


## The canvas rect a meter at `at` covers: its chip, bar and padlock (as _meter_state reports).
static func _meter_rect(at: Vector2) -> Rect2:
	return Rect2(at + Vector2(-42, -30), Vector2(84, 44))


func _meter_fits(cell: Vector2i, region: int, paths: Array[Rect2], drawn: Array) -> bool:
	var box := Rect2(Vector2(cell - Vector2i(2, 1)), Vector2(5, 3))
	for path in paths:
		if path.intersects(box):
			return false
	for y in range(cell.y - 1, cell.y + 2):
		for x in range(cell.x - 2, cell.x + 3):
			if board.regions.region_at(Vector2i(x, y)) != region:
				return false
	return not _meter_on_walls(_cell_center(cell), drawn)


## Whether a meter at `at` would cover any of the paths `drawn` (as _place_meters makes them).
func _meter_on_walls(at: Vector2, drawn: Array) -> bool:
	var chip := _meter_rect(at)
	for path in drawn:
		if not chip.intersects(path[0]):
			continue
		for rect: Rect2 in path[1]:
			if chip.intersects(rect):
				return true
	return false


## A small padlock, the mark of a locked pen.
## The HUD: bare readings in the screen's corners, no panels. Lives top left, how many are
## huddled top centre, score and stage top right, experience as a hairline along the top edge;
## the controls bottom left (unless hidden), the active ability bottom right.
const HUD_MARGIN := 24.0
## The pen line under the huddle count (_draw_pen_line), and its bar's width. What sits under it
## (the wind, a replay's or versus turn's words) starts PEN_LINE_ROOM further down.
const PEN_LINE_Y := 52.0
const PEN_BAR_WIDTH := 220.0
const PEN_LINE_ROOM := 26.0


## Experience: full and pulsing while upgrades wait. Drawn with the field each frame (it pulses).
func _draw_xp_bar() -> void:
	var bar := _xp_bar_rect()
	var c_xp := Palette.c("xp")
	draw_rect(bar, Color(Palette.c("ink"), 0.5))
	var fill := 1.0 if run.pending_levels > 0 else clampf(run.xp / run.xp_needed(), 0.0, 1.0)
	var glow := 1.0 if run.pending_levels == 0 or _reduced() else 0.7 + 0.3 * sin(_now * 6.0)
	draw_rect(Rect2(bar.position, Vector2(bar.size.x * fill, bar.size.y)), Color(c_xp, glow))


## Everything the HUD layer draws depends on: when this changes, it draws again.
func _hud_key() -> String:
	if board == null or run == null:
		return ""
	return "%s %s %s %s %d %s %s %s %s %d %d %d %d %d %d %d %s %s %s %s %s %s %s %s %s %s %s %d %s %s %s %s %s %s" % [
		diagonal, board.second_active, board.second_charge, board.second_cost, int(board.active_ready(1)),
		board.wind.snapped(Vector2(0.01, 0.01)) if board.wind_on else Vector2.ZERO, run.bounty, "%s%s" % [run.bounty_paid, board.swap_armed()],
		get_viewport_rect().size, board.lives, run.max_lives(),
		board.shield_hits, board.close_calls, board.locked_count(), board.balls.size(), run.stage, run.score,
		Settings.value("show_controls"), board.crossbeam, vertical, _shows_direction(), Palette.colorblind,
		board.active, board.active_charge, board.active_cost, int(board.active_ready()), run.is_endless_stage(),
		run.streak, run.goal_state(), run.mode, Settings.value("ui_scale"), Settings.value("keyboard_cursor"),
		_boss_line()[0], run.mutators()] + " %s %s %s %s %s %s %s %d %s %s" % [touch_mode, touch_armed, replay_label, replay_speed, ghost != null, str(run.versus.scores) + str(run.versus.turn) + str(run.versus.walls_left()) if run.versus else "",
		key_vertical, board.walls_started, key_diagonal, run.puzzle] + " " + _pen_line_text()


func _draw_hud_layer() -> void:
	if board == null or run == null:
		return
	_draw_hud(_hud_layer)


func _draw_hud_play_layer() -> void:
	if board != null and run != null and _hud_drawn != "":
		_draw_hud_play(_hud_play_layer)


## What the controls show, as a key: "" while there's no board or a menu is open.
func _controls_key() -> String:
	# Drawn behind a menu too (the stage's intro), only see-through there: drawing them first as
	# play started made that frame the slowest of the stage on the web build.
	if board == null or run == null:
		return ""
	return "%s %s %s %s %s %s %s %s %s %s %s %s %s %s %s %s %s %s" % [touch_mode, replay_label, replay_speed, Settings.value("show_controls"), Settings.value("keyboard_cursor"),
		_coop(), board.crossbeam, board.diagonal_walls, _shows_direction(), vertical, diagonal, key_vertical,
		key_diagonal, Palette.colorblind, _hud_view(), iso.axis(false).snapped(Vector2(0.01, 0.01)),
		iso.axis(true).snapped(Vector2(0.01, 0.01)), run.versus != null]


func _draw_controls_layer() -> void:
	_direction_mark = Rect2()
	if _controls_drawn != "":
		_draw_controls(_controls_layer)


## The HUD's canvas, in its own units: the window shrunk by the Text size setting (the HUD layer
## is drawn scaled up by it, so its corners stay in the window's corners).
func _hud_view() -> Vector2:
	return get_viewport_rect().size / Settings.ui_scale()


func _draw_hud(ci: CanvasItem) -> void:
	if run.versus:
		_draw_versus_hud(ci)
		return
	var view := _hud_view()
	var c_text := Palette.c("text")
	var c_dim := Palette.c("text_dim")
	var heading := UiStyle.heading()

	# Mittens, then any guards the walls have this stage (Packed Snow, Thin Ice).
	var pips := maxi(run.max_lives(), board.lives)
	var x := HUD_MARGIN
	for i in pips:
		UiStyle.draw_mitten(ci, Vector2(x, 16), i < board.lives, 26.0)
		x += 27.0
	x += 10.0
	var guards := [[board.shield_hits, "Packed snow"], [board.close_calls, "Thin ice"]]
	if run.has("streak"):
		guards.append([run.streak, "Streak"])
	if board.infinite_lives:
		guards.push_front([1, "Zen"])
	for guard in guards:
		if guard[0] <= 0:
			continue
		var text: String = guard[1] if guard[1] == "Zen" else "%s ×%d" % [guard[1], guard[0]]
		UiStyle.draw_caps(ci, Vector2(x, 34), text, c_dim)
		x += UiStyle.caps().get_string_size(text.to_upper(), HORIZONTAL_ALIGNMENT_LEFT, -1, 11).x + 16.0

	_draw_huddle_count(ci)

	# Score, with the stage over it.
	var right := view.x - HUD_MARGIN
	var endless := run.is_endless_stage()
	var stage := "Endless %d" % (run.stage - run.stage_count()) if endless else "Stage %d / %d" % [run.stage, run.stage_count()]
	match run.mode:
		"daily": stage = "Daily  ·  " + stage
		"weekly": stage = "Weekly  ·  " + stage
		"coop": stage = "Co-op  ·  " + stage
		"puzzle": stage = "Puzzle %d  ·  %s" % [run.puzzle + 1, Puzzles.puzzle_name(run.puzzle)]
		"custom": stage = run.layout.name if run.layout.name != "" else "Your floe"
	UiStyle.draw_caps(ci, Vector2(right - 300.0, 20), stage, c_dim, 300.0, HORIZONTAL_ALIGNMENT_RIGHT)
	if run.layout:
		# Hand-made floes count walls against par instead of points.
		var par := run.layout.par
		var walls_text := "Walls %d" % board.walls_started + ("  /  par %d" % par if par > 0 else "")
		var over := par > 0 and board.walls_started > par
		UiStyle.draw_text(ci, Vector2(right - 300.0, 46), walls_text, heading, 26, Palette.c("xp") if over else c_text, 300.0, HORIZONTAL_ALIGNMENT_RIGHT)
		if over:
			UiStyle.draw_caps(ci, Vector2(right - 300.0, 66), "Over par", Palette.c("xp"), 300.0, HORIZONTAL_ALIGNMENT_RIGHT)
	else:
		UiStyle.draw_text(ci, Vector2(right - 300.0, 46), Run.thousands(run.score), heading, 26, c_text, 300.0, HORIZONTAL_ALIGNMENT_RIGHT)
	# Wind: an arrow the way it blows, as drawn, under the huddle count.
	if board.wind_on:
		var centre := Vector2(view.x * 0.5 + 30.0, 64.0 + PEN_LINE_ROOM)
		var way := (_to_screen(Vector2(10, 10) + board.wind) - _to_screen(Vector2(10, 10))).normalized()
		UiStyle.draw_caps(ci, Vector2(view.x * 0.5 - 50.0, 70.0 + PEN_LINE_ROOM), "Wind", c_dim)
		ci.draw_line(centre - way * 12.0, centre + way * 12.0, c_text, 3.0)
		ci.draw_line(centre + way * 12.0, centre + way * 12.0 - way.rotated(0.55) * 8.0, c_text, 3.0)
		ci.draw_line(centre + way * 12.0, centre + way * 12.0 - way.rotated(-0.55) * 8.0, c_text, 3.0)


## The HUD's lines for play only, on their own canvas item (faint behind a menu).
func _draw_hud_play(ci: CanvasItem) -> void:
	var view := _hud_view()
	var c_dim := Palette.c("text_dim")
	if run.versus:
		var versus := run.versus
		var left_walls := versus.walls_left()
		var turn_text := "%s  ·  %d wall%s left this turn" % [Versus.player_name(versus.turn), left_walls, "" if left_walls == 1 else "s"]
		UiStyle.draw_caps(ci, Vector2(view.x * 0.5 - 250.0, 66 + PEN_LINE_ROOM), turn_text, _crew_color(versus.turn), 500.0, HORIZONTAL_ALIGNMENT_CENTER)
		_draw_pen_line(ci)
		return
	var right := view.x - HUD_MARGIN
	# The stage's goal under the score: dim while open, green once met, red once out of reach,
	# and each says so in words, so it never reads by colour alone.
	var goal_state := run.goal_state()
	if goal_state != "none":
		var goal_color: Color = {"met": Palette.c("good"), "failed": Palette.c("bad")}.get(goal_state, c_dim)
		var mark: String = {"met": "Goal met  ·  ", "failed": "Goal missed  ·  "}.get(goal_state, "Goal  ·  ")
		var goal_text: String = mark + run.goal["text"]
		UiStyle.draw_caps(ci, Vector2(right - 420.0, 66), goal_text, goal_color, 420.0, HORIZONTAL_ALIGNMENT_RIGHT)
	# Bounty: the kind of wall it names, then "paid" in words once built.
	if run.bounty != "":
		var paid := run.bounty_paid
		var bounty_text: String = ("Bounty paid  ·  " if paid else "Bounty ×%d  ·  " % Run.BOUNTY_TIMES) + Run.BOUNTIES[run.bounty]
		UiStyle.draw_caps(ci, Vector2(right - 420.0, 84), bounty_text, Palette.c("good") if paid else c_dim, 420.0, HORIZONTAL_ALIGNMENT_RIGHT)
	# The boss and the stage's mutators, under the bounty: what the boss is up to, in words.
	var boss_line := _boss_line()
	if boss_line[0] != "":
		UiStyle.draw_caps(ci, Vector2(right - 420.0, 102), boss_line[0], boss_line[1], 420.0, HORIZONTAL_ALIGNMENT_RIGHT)
	var names: Array[String] = []
	for id in run.mutators():
		names.append(StageTable.MUTATORS[id]["name"])
	if not names.is_empty():
		UiStyle.draw_caps(ci, Vector2(right - 420.0, 120), "  ·  ".join(names), Palette.c("epic"), 420.0, HORIZONTAL_ALIGNMENT_RIGHT)
	# A replay says so, in words, under the huddle count; so does a ghost.
	var under := ""
	if replay_label != "":
		under = "%s  ·  ×%d" % [replay_label, int(replay_speed)]
	elif ghost:
		under = "Ghost  ·  today's best run"
	if under != "":
		UiStyle.draw_caps(ci, Vector2(view.x * 0.5 - 250.0, (66 if not board.wind_on else 88) + PEN_LINE_ROOM), under, Palette.c("ghost"), 500.0, HORIZONTAL_ALIGNMENT_CENTER)
	_draw_pen_line(ci)
	_draw_active(ci)


## Versus: each crew's score in its corner, in its colour and by name; whose turn it is, and the
## walls left in it, under the huddle count. The turn is said in words as well as colour.
func _draw_versus_hud(ci: CanvasItem) -> void:
	var view := _hud_view()
	var heading := UiStyle.heading()
	var versus := run.versus
	for player in 2:
		var mine := versus.turn == player
		var x := HUD_MARGIN if player == 0 else view.x - HUD_MARGIN - 300.0
		var align := HORIZONTAL_ALIGNMENT_LEFT if player == 0 else HORIZONTAL_ALIGNMENT_RIGHT
		var label := Versus.player_name(player) + ("  ·  your turn" if mine else "")
		UiStyle.draw_caps(ci, Vector2(x, 20), label, _crew_color(player) if mine else Palette.c("text_dim"), 300.0, align)
		UiStyle.draw_text(ci, Vector2(x, 46), Run.thousands(versus.scores[player]), heading, 26, _crew_color(player), 300.0, align)
	_draw_huddle_count(ci)


## Top centre: a penguin and how many creatures are huddled of how many are on the floe, green once
## everyone's in.
func _draw_huddle_count(ci: CanvasItem) -> void:
	var view := _hud_view()
	var heading := UiStyle.heading()
	var huddled := board.locked_count()
	var all_in := huddled == board.balls.size()
	var count := "%d / %d" % [huddled, board.balls.size()]
	var count_width := heading.get_string_size(count, HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x
	var penguin := Sprites.icon("penguin", 26.0)
	var left := view.x * 0.5 - (count_width + penguin.get_width() + 6.0) * 0.5
	ci.draw_texture(penguin, Vector2(left, 16))
	UiStyle.draw_text(ci, Vector2(left + penguin.get_width() + 6.0, 39), count, heading, 24, Palette.c("good") if all_in else Palette.c("text"))


## The HUD's boss line: [text, colour]; text "" when there's no boss.
func _boss_line() -> Array:
	match board.boss:
		"bull":
			return ["The Old Bull won't share his room", Palette.c("text_dim")]
		"leopard":
			if not board.leopard:
				return ["The leopard seal has gone", Palette.c("good")]
			var open := 0
			for pair in board.grid.hole_pairs():
				for cell: Vector2i in pair:
					if board.grid.is_hole(cell):
						open += 1
			return ["Leopard seal  ·  %d holes open" % open, Palette.c("text_dim")]
		"storm":
			if board.storm_at >= 0.0:
				return ["Storm  ·  the edge sinks now", Palette.c("bad")]
			var left := board.storm_walls_left()
			if left < 0:
				return ["The storm has blown over", Palette.c("good")]
			return ["Storm  ·  the edge sinks in %d wall%s" % [left, "" if left == 1 else "s"], Palette.c("text_dim")]
	return ["", Color.WHITE]


## Lines of keys and words, built up from `bottom` (no direction mark).
func _draw_key_lines(ci: CanvasItem, lines: Array, bottom: float) -> void:
	var y := bottom - lines.size() * 28.0
	for line in lines:
		var at := Vector2(HUD_MARGIN, y)
		var keys_width := UiStyle.draw_keys(ci, at, line[0])
		UiStyle.draw_text(ci, at + Vector2(keys_width + 8.0, 16.0), line[1], _font, 14, Palette.c("text_dim"))
		y += 28.0


## Bottom left: each control as its keys and a word, built up from the bottom. With the
## controls hidden (Settings, or H), only the mark showing which way the next wall grows stays.
func _draw_controls(ci: CanvasItem) -> void:
	var view := _hud_view()
	var bottom := view.y - HUD_MARGIN
	if touch_mode:
		_draw_touch_buttons(ci)
		return
	if not Settings.value("show_controls"):
		if _shows_direction():
			var centre := Vector2(HUD_MARGIN + 14.0, bottom - 10.0)
			_direction_mark = Rect2(centre - Vector2(14, 14), Vector2(28, 28))
			_draw_direction_icon(centre, Palette.c("text"), ci)
		return
	var keys: bool = Settings.value("keyboard_cursor")
	if replay_label != "":
		_draw_key_lines(ci, [[["Esc"], "stop the replay"], [["F"], "speed ×%d" % int(replay_speed)], [["H"], "hide"]], bottom)
		return
	var lines := [[["Click"], "build"], [["Space"], "turn"]]
	if keys:
		lines = [[["Arrows"], "aim"], [["Enter"], "build"], [["Space"], "turn"]]
	if _coop():
		# Two crews: the mouse's (blue) and the keys' (orange), each named on its line.
		lines = [[["Click"], "blue crew builds"], [["Right-click"], "blue turns"], [["Arrows"], "orange crew aims"],
			[["Enter"], "orange builds"], [["Space"], "orange turns"]]
	if board.crossbeam:
		lines.append([["Shift", "+", "Enter" if keys else "Click"], "cross"])
	if board.diagonal_walls:
		lines[lines.size() - (2 if board.crossbeam else 1)][1] = "turn, diagonals"
	lines.append([["Wheel", " ", "WASD", " ", "C"], "view"])
	lines.append([["Esc"], "pause"])
	lines.append([["H"], "hide"])
	var y := bottom - lines.size() * 28.0
	for line in lines:
		var at := Vector2(HUD_MARGIN, y)
		var keys_width := UiStyle.draw_keys(ci, at, line[0])
		UiStyle.draw_text(ci, at + Vector2(keys_width + 8.0, 16.0), line[1], _font, 14, Palette.c("text_dim"))
		var mark_crew := -1
		if _coop():
			mark_crew = 0 if line[0][0] == "Right-click" else (1 if line[0][0] == "Space" else -1)
		elif line[0][0] == "Space":
			mark_crew = 0
		if mark_crew >= 0 and _shows_direction():
			# Which way the next wall grows, always in view (each crew's, in co-op).
			var word_width := _font.get_string_size(line[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
			var centre := at + Vector2(keys_width + word_width + 30.0, 10.0)
			if mark_crew == 0:
				_direction_mark = Rect2(centre - Vector2(14, 14), Vector2(28, 28))
				_draw_direction_icon(centre, _crew_color(0) if _coop() else Palette.c("text"), ci)
			else:
				_draw_direction_icon(centre, _crew_color(1), ci, key_vertical, key_diagonal)
		y += 28.0


## Touch: the on-screen buttons bottom left (touch_rects), each a slab with its word, the Turn
## button showing which way the next wall grows.
func _draw_touch_buttons(ci: CanvasItem) -> void:
	var rects := touch_rects()
	var c_text := Palette.c("text")
	var face := Color(Palette.c("ink"), 0.6)
	var side := Color(Palette.c("text_dim"), 0.6)
	for button in rects:
		if button.begins_with("active"):
			continue  # drawn with the actives (_draw_active)
		var rect: Rect2 = rects[button]
		UiStyle.draw_slab(ci, rect, face, side)
		match button:
			"turn":
				_direction_mark = Rect2(rect.get_center() + Vector2(-14, -22), Vector2(28, 28))
				var mark := rect.get_center() + Vector2(0, -8)
				ci.draw_set_transform(mark, 0.0, Vector2(1.6, 1.6))
				_draw_direction_icon(Vector2.ZERO, c_text, ci)
				ci.draw_set_transform(Vector2.ZERO)
				UiStyle.draw_caps(ci, Vector2(rect.position.x, rect.end.y - 12.0), "Turn", c_text, rect.size.x, HORIZONTAL_ALIGNMENT_CENTER, 12)
			"pause":
				var centre := rect.get_center()
				for dx in [-6.0, 6.0]:
					ci.draw_rect(Rect2(centre + Vector2(dx - 3.0, -10.0), Vector2(6, 20)), c_text)
			"replay_stop":
				UiStyle.draw_text(ci, Vector2(rect.position.x, rect.get_center().y + 6.0), "Stop", UiStyle.heading(), 18, c_text, rect.size.x, HORIZONTAL_ALIGNMENT_CENTER)
			"replay_speed":
				UiStyle.draw_text(ci, Vector2(rect.position.x, rect.get_center().y + 6.0), "Speed ×%d" % int(replay_speed), UiStyle.heading(), 18, c_text, rect.size.x, HORIZONTAL_ALIGNMENT_CENTER)
	if board and board.crossbeam and replay_label == "" and rects.has("turn"):
		var turn: Rect2 = rects["turn"]
		UiStyle.draw_caps(ci, Vector2(turn.end.x + 14.0, turn.end.y - 12.0), "Hold the floe: Snow Cross", Palette.c("text_dim"), -1.0, HORIZONTAL_ALIGNMENT_LEFT, 11)


## Bottom right: each held active (two with Second Pocket), its charge as pips and its key (Q,
## then E above it), all green when ready.
func _draw_active(ci: CanvasItem) -> void:
	var view := _hud_view()
	var right := view.x - HUD_MARGIN
	var bottom := view.y - HUD_MARGIN
	for slot in 2:
		var id := board.slot_id(slot)
		if id == "":
			continue
		var ready := board.active_ready(slot)
		var accent := Palette.c("good") if ready else Palette.c("xp")
		var key := "Q" if slot == 0 else "E"
		var key_width := UiStyle.key_width(key, 14)
		if touch_mode:
			# A button: tapped, it fires (or arms, for one aimed at the floe: then it's ringed).
			var button := Rect2(right - 300.0, bottom - 54.0, 300.0, 58.0)
			UiStyle.draw_slab(ci, button, Color(Palette.c("ink"), 0.55), Color(Palette.c("text_dim"), 0.6))
			key = "Tap"
			if touch_armed == slot:
				ci.draw_style_box(UiStyle.slab(Palette.c("good"), Color.TRANSPARENT, 0, 3, 3.0), button)
				key = "Now tap the floe"
			key_width = UiStyle.key_width(key, 14)
			right -= 10.0
		UiStyle.draw_key(ci, Vector2(right - key_width, bottom - 26.0), key, 1.0, Palette.c("good") if ready else Color.TRANSPARENT, 14)
		var segments := maxi(1, board.slot_cost(slot))
		var pip := Vector2(14, 9)
		var pips_width := segments * (pip.x + 4.0) - 4.0
		UiStyle.draw_pips(ci, Vector2(right - key_width - 12.0 - pips_width, bottom - 17.0), board.slot_charge(slot), segments, accent, pip)
		var active_name: String = Upgrades.find(id)["name"]
		if id == "swap" and board.swap_armed():
			active_name += "  ·  press again"
		UiStyle.draw_caps(ci, Vector2(right - 300.0, bottom - 36.0), active_name, Palette.c("good") if ready else Palette.c("text_dim"), 300.0, HORIZONTAL_ALIGNMENT_RIGHT)
		right = view.x - HUD_MARGIN
		bottom -= 58.0


func _draw_floaters(ci: CanvasItem) -> void:
	var reduced := _reduced()
	for f in _floaters:
		var k: float = (_now - f["t0"]) / 1.2
		var rise := 0.0 if reduced else 36.0 * (1.0 - pow(1.0 - k, 2.0))
		var alpha := minf(1.0, (1.0 - k) * 2.5)
		var at: Vector2 = f["at"] + Vector2(-150, -rise)
		var font := UiStyle.heading()
		ci.draw_string_outline(font, at, f["text"], HORIZONTAL_ALIGNMENT_CENTER, 300, f["size"] + 2, 6, Color(Palette.c("ink"), alpha * 0.8))
		ci.draw_string(font, at, f["text"], HORIZONTAL_ALIGNMENT_CENTER, 300, f["size"] + 2, Color(f["color"], alpha))


## A lost mitten flies from its place in the HUD (the pip that just emptied) onto the floe
## where it was lost, tumbling, and lies there a moment before it fades. Under reduced motion it
## doesn't fly: it shows where it was lost, still, and fades.
const MITTEN_FLIGHT := 0.75
const MITTEN_REST := 0.6
const MITTEN_SIZE := 26.0


func _lose_mitten(at_cells: Vector2) -> void:
	# The HUD draws mitten i at (HUD_MARGIN + 27 i, 16) in its own units, scaled by Text size.
	var pip := Vector2(HUD_MARGIN + 27.0 * maxi(board.lives, 0), 16.0) + Vector2.ONE * MITTEN_SIZE * 0.5
	_mittens.append({"from": pip * Settings.ui_scale(), "to": at_cells, "t0": _now})


## Where a lost mitten is drawn now: [centre, turn, scale, alpha].
func _mitten_pose(m: Dictionary) -> Array:
	var t: float = _now - m["t0"]
	var land := _to_screen(m["to"], IsoProjection.TILE_HEIGHT)
	var rest_alpha := clampf(1.0 - (t - MITTEN_FLIGHT) / MITTEN_REST, 0.0, 1.0)
	if _reduced():
		return [land, 0.0, 1.0, clampf(1.0 - t / (MITTEN_FLIGHT + MITTEN_REST), 0.0, 1.0)]
	if t >= MITTEN_FLIGHT:
		return [land, 2.6, 0.8, rest_alpha]
	var k := t / MITTEN_FLIGHT
	var eased := 1.0 - pow(1.0 - k, 2.0)
	var from: Vector2 = m["from"]
	# Up and over in an arc, landing on the floe.
	var lift := sin(PI * k) * minf(160.0, from.distance_to(land) * 0.35)
	var at := from.lerp(land, eased) + Vector2(0.0, -lift)
	return [at, k * 2.6, lerpf(1.25, 0.8, k), 1.0]


func _draw_mittens(ci: CanvasItem) -> void:
	if _mittens.is_empty():
		return
	var texture := Sprites.icon("mitten", MITTEN_SIZE)
	var half := texture.get_size() * 0.5
	for m in _mittens:
		var pose := _mitten_pose(m)
		ci.draw_set_transform(pose[0], pose[1], Vector2.ONE * pose[2])
		ci.draw_texture(texture, -half, Color(1, 1, 1, pose[3]))
	ci.draw_set_transform(Vector2.ZERO)


## The floaters' letters at their sizes, drawn once off the screen when the first stage starts:
## a font draws a letter at a size for the first time slowly (it renders it then), and the first
## "Crack!" made its frame the stage's slowest on the web build.
static var _glyphs_warm := false
## Not on the title's first frames, though: they wait for nothing they don't show (warming them
## there held the title up on a slow laptop). Frames this node has run, to tell.
const WARM_GLYPHS_AFTER := 3
var _frames_run := 0
const WARM_FLOATERS: Array[String] = ["-1 mitten", "Crack!", "Thin ice!", "Packed snow!", "Shoved back!", "Close!"]
const FLOATER_SIZES: Array[int] = [17, 18, 19, 20, 22, 24, 26, 30]


func _warm_glyphs(ci: CanvasItem) -> void:
	_glyphs_warm = true
	var letters := ""
	for code in range(33, 127):
		letters += char(code)
	letters += "×·"
	var font := UiStyle.heading()
	for size in FLOATER_SIZES:
		ci.draw_string_outline(font, Vector2(-4000, -4000), letters, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 6, Color.BLACK)
		ci.draw_string(font, Vector2(-4000, -4000), letters, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color.WHITE)
	# The controls' keycaps and words, which first show as play starts (rasterising them then
	# made that frame the stage's slowest on the web build).
	var off := Vector2(-4000, -4000)
	ci.draw_string(UiStyle.heading(), off, letters, HORIZONTAL_ALIGNMENT_LEFT, -1, UiStyle.KEY_SIZE, Color.WHITE)
	for pair in [[_font, 14], [UiStyle.body(), 12]]:
		ci.draw_string_outline(pair[0], off, letters, HORIZONTAL_ALIGNMENT_LEFT, -1, pair[1], 5, Color.BLACK)
		ci.draw_string(pair[0], off, letters, HORIZONTAL_ALIGNMENT_LEFT, -1, pair[1], Color.WHITE)
	# The tips' letters, which first show as play starts.
	ci.draw_string(_font, Vector2(-4000, -4000), letters, HORIZONTAL_ALIGNMENT_LEFT, -1, TIP_SIZE, Color.WHITE)
	# A sleeping huddle's or seal's "Zz" (its own size and outline).
	ci.draw_string_outline(font, Vector2(-4000, -4000), "Zz", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, 5, Color.BLACK)
	ci.draw_string(font, Vector2(-4000, -4000), "Zz", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color.WHITE)
	# The commonest floaters, laid out as _draw_floaters lays them out (a line is shaped the first
	# time it's drawn, and "-1 mitten" made the first break's frame the slowest), and the flying
	# mitten, turned as it flies.
	for text in WARM_FLOATERS:
		for size in [16, 18, 20]:
			ci.draw_string_outline(font, off, text, HORIZONTAL_ALIGNMENT_CENTER, 300, size + 2, 6, Color.BLACK)
			ci.draw_string(font, off, text, HORIZONTAL_ALIGNMENT_CENTER, 300, size + 2, Color.WHITE)
	ci.draw_set_transform(off, 1.0, Vector2.ONE * 1.1)
	ci.draw_texture(Sprites.icon("mitten", MITTEN_SIZE), Vector2.ZERO, Color(1, 1, 1, 0.5))
	ci.draw_set_transform(Vector2.ZERO)
	# And a break's flash, where it will be, too faint to see: the first break's frame drew twice
	# as slowly on the web build until the flash had been drawn once.
	ci.draw_rect(Rect2(-position, get_viewport_rect().size), Color(Palette.c("bad"), 0.004))
	ci.draw_rect(_field_rect().grow(3.0), Color(Palette.c("bad"), 0.004), false, 4.0)


# --- Visual cues for sounds ----------------------------------------------------------------------


## A sound just started (Audio.played): its caption, with Sound captions on, during a run's play.
func _on_sound(sound_name: String) -> void:
	_caption(Captions.text(sound_name))


func _caption(text: String) -> void:
	if text == "" or board == null or run == null or menu_open or not Settings.value("sound_captions"):
		return
	Captions.add(_captions, text, _now)


## Something heard that happened at `cells`: a marker at the window's edge points at it while it's
## off the view (Captions.edge_marker). `kind`: "break", "lock", "shield" or "warning".
func _edge_cue(cells: Vector2, kind: String) -> void:
	if run == null:
		return
	_edge_cues.append({"cells": cells, "kind": kind, "t0": _now})


## Each edge cue whose place is off the view: a dark disc at the window's edge with the cue's mark
## (a padlock for a lock, "!" for a break or a warning, a ring for packed snow) and an arrowhead
## pointing the way. Shape as well as colour; it fades, and never moves under reduced motion.
func _draw_edge_cues(ci: CanvasItem) -> void:
	var window := _iso_window()
	for cue in _edge_cues:
		var placed := Captions.edge_marker(_to_screen(cue["cells"]), window)
		if placed.is_empty():
			continue
		var at: Vector2 = placed[0]
		var way: Vector2 = placed[1]
		var k: float = (_now - cue["t0"]) / Captions.EDGE_LIFE
		var alpha := clampf((1.0 - k) * 3.0, 0.0, 1.0)
		var color: Color = {"lock": Palette.c("good"), "shield": Palette.c("text")}.get(cue["kind"], Palette.c("bad"))
		var radius := 17.0 * Settings.ui_scale()
		var tip := at + way * (radius + 11.0)
		var side := way.orthogonal() * 8.0
		ci.draw_colored_polygon(PackedVector2Array([tip, at + way * radius + side, at + way * radius - side]), Color(color, alpha))
		ci.draw_texture_rect(DISC, Rect2(at - Vector2.ONE * (radius + 2.0), Vector2.ONE * (radius + 2.0) * 2.0), false, Color(color, alpha))
		ci.draw_texture_rect(DISC, Rect2(at - Vector2.ONE * radius, Vector2.ONE * radius * 2.0), false, Color(Palette.c("ink"), 0.9 * alpha))
		match cue["kind"]:
			"lock":
				var icon := Sprites.icon("penguin", 22.0)
				ci.draw_texture(icon, at - icon.get_size() * 0.5, Color(1, 1, 1, alpha))
			"shield":
				var ring := PackedVector2Array()
				for i in 17:
					ring.append(at + Vector2.from_angle(i * TAU / 16.0) * radius * 0.5)
				ci.draw_polyline(ring, Color(color, alpha), 3.0)
			_:
				var size := int(22 * Settings.ui_scale())
				ci.draw_string(UiStyle.heading(), at + Vector2(-radius, size * 0.36), "!", HORIZONTAL_ALIGNMENT_CENTER, radius * 2.0, size, Color(color, alpha))


## Sound captions: a line each at the bottom of the screen, newest lowest, on a slab of dark ice.
func _draw_captions(ci: CanvasItem) -> void:
	if _captions.is_empty():
		return
	var scale_by := Settings.ui_scale()
	var size := int(15 * scale_by)
	var font := UiStyle.heading()
	var view := get_viewport_rect().size
	var y := view.y - 14.0 * scale_by
	for i in range(_captions.size() - 1, -1, -1):
		var entry := _captions[i]
		var text := Captions.line(entry)
		var alpha := clampf((Captions.LIFE - (_now - float(entry["t0"]))) * 3.0, 0.0, 1.0)
		var width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x + 28.0 * scale_by
		var box := Rect2(view.x * 0.5 - width * 0.5 - position.x, y - position.y - size - 8.0 * scale_by, width, size + 14.0 * scale_by)
		UiStyle.draw_slab(ci, box, Color(Palette.c("ink"), 0.85 * alpha), Color(Palette.c("text_dim"), 0.5 * alpha), 2)
		ci.draw_string(font, Vector2(box.position.x, box.end.y - 9.0 * scale_by), text, HORIZONTAL_ALIGNMENT_CENTER, width, size, Color(Palette.c("text"), alpha))
		y -= size + 20.0 * scale_by


## Sound captions and edge cues up now, for the test state.
func cues_state() -> Dictionary:
	var edges: Array = []
	for cue in _edge_cues:
		var placed := Captions.edge_marker(_to_screen(cue["cells"]), _iso_window())
		if not placed.is_empty():
			edges.append({"kind": cue["kind"], "at": [roundi(placed[0].x), roundi(placed[0].y)]})
	var lines: Array = []
	for entry in _captions:
		lines.append(Captions.line(entry))
	return {"captions": lines, "edges": edges}


## The tutorial tip: a slab of dark ice at the bottom of the field, with Tab (which hides tips)
## at its end. It never takes clicks.
const TIP_WIDTH := 640.0
## Seconds the tip's edge of the field must stay busy before the tip moves to the other edge.
const TIP_MOVE_AFTER := 0.4
const TIP_SIZE := 17


func _tip_text_width() -> float:
	return TIP_WIDTH - 56.0 - UiStyle.key_width("Tab")


func _tip_box(top: bool) -> Rect2:
	var field := _field_rect()
	var size := _font.get_multiline_string_size(tip, HORIZONTAL_ALIGNMENT_LEFT, _tip_text_width(), TIP_SIZE)
	var height := maxf(size.y, UiStyle.KEY_HEIGHT) + 30.0
	# At the top, clear of the HUD's readings (a zoomed-in floe runs under them), at any Text size.
	var y := maxf(field.position.y, FIT_AREA.position.y * Settings.ui_scale()) + 12.0 if top else field.end.y - height - 12.0
	return Rect2(field.get_center().x - TIP_WIDTH * 0.5, y, TIP_WIDTH, height)


## Whether play is going on under a tip box: a ball, a growing wall or a pen's meter.
func _tip_covers_play(box: Rect2) -> bool:
	var near := box.grow(CELL)
	for ball in board.balls:
		if near.has_point(_to_screen(ball.position)):
			return true
	for half in board.halves:
		if _rect_to_screen(half.rect()).intersects(near):
			return true
	for pen in board.pens:
		if near.has_point(_to_screen(pen.centroid)):
			return true
	return false


## Moves the tip to the other edge of the field once its edge has been busy for a moment and
## the other edge is clear, so it never sits over the play for long.
## If both edges are busy, it fades until its own edge clears.
func _place_tip(delta: float) -> void:
	var fade_to := 0.0
	if tip == "" or board == null:
		_tip_busy = 0.0
	elif not _tip_covers_play(_tip_box(_tip_top)):
		_tip_busy = 0.0
	else:
		_tip_busy += delta
		if _tip_busy >= TIP_MOVE_AFTER and not TestHooks.planted("tip_stays_put"):
			if not _tip_covers_play(_tip_box(not _tip_top)):
				_tip_top = not _tip_top
				_tip_busy = 0.0
				_tip_since = _now - 0.15  # a quick fade in at the new place
			else:
				fade_to = 1.0
	_tip_fade = move_toward(_tip_fade, fade_to, delta * 5.0)


func _draw_tip(ci: CanvasItem) -> void:
	if tip == "":
		return
	var alpha := clampf((_now - _tip_since) / 0.3, 0.0, 1.0) * (1.0 - 0.75 * _tip_fade)
	var box := _tip_box(_tip_top)
	UiStyle.draw_slab(ci, box, Color(Palette.c("ink"), 0.9 * alpha), Color(Palette.c("xp"), alpha), 4)
	var text_size := _font.get_multiline_string_size(tip, HORIZONTAL_ALIGNMENT_LEFT, _tip_text_width(), TIP_SIZE)
	var top := box.position.y + (box.size.y - 4.0 - text_size.y) * 0.5 + _font.get_ascent(TIP_SIZE)
	ci.draw_multiline_string(_font, Vector2(box.position.x + 28.0, top), tip, HORIZONTAL_ALIGNMENT_LEFT, _tip_text_width(), TIP_SIZE, -1, Color(Palette.c("text"), alpha))
	var key_at := Vector2(box.end.x - 22.0 - UiStyle.key_width("Tab"), box.position.y + (box.size.y - 4.0 - UiStyle.KEY_HEIGHT) * 0.5)
	UiStyle.draw_key(ci, key_at, "Hide" if touch_mode else "Tab", alpha * 0.8)


## Effects now on screen, for the test state (reduced-motion checks).
func effects_state() -> Dictionary:
	return {"offset": [snappedf(position.x, 0.01), snappedf(position.y, 0.01)], "shake": snappedf(_shake, 0.01),
		"flash": snappedf(_flash, 0.01), "particles": _particles.size() + _iso_board.shard_count(), "rings": _rings.size(),
		"mittens": _mittens_state(),
		"sweeping": _sweep.size(), "tip_box": _tip_rect_state(), "preview": _preview_mode,
		"danger": _danger_count, "meters": _meter_state(), "pen_line": _pen_line_state(), "cues": cues_state(), "touch": touch_state(),
		"direction_mark": _scaled_mark(), "key_cell": [key_cell.x, key_cell.y] if _keys_aim() else []}


## Touch, for tests: whether it's on, the armed active's slot, what the fingers are doing, and
## each on-screen button as [x, y, width, height] on the canvas.
func touch_state() -> Dictionary:
	var buttons := {}
	var rects := touch_rects()
	var scale_by := Settings.ui_scale()
	for button in rects:
		var rect: Rect2 = rects[button]
		buttons[button] = [roundi(rect.position.x * scale_by), roundi(rect.position.y * scale_by), roundi(rect.size.x * scale_by), roundi(rect.size.y * scale_by)]
	return {"mode": touch_mode, "armed": touch_armed, "gesture": _gestures.mode, "buttons": buttons}


## Each lost mitten in flight or at rest: [x, y, alpha] on the canvas.
func _mittens_state() -> Array:
	var found: Array = []
	for m in _mittens:
		var pose := _mitten_pose(m)
		found.append([roundi(pose[0].x), roundi(pose[0].y), snappedf(pose[3], 0.01)])
	return found


## The direction mark on the canvas (the HUD layer draws it scaled by Text size).
func _scaled_mark() -> Array:
	var mark := Rect2(_direction_mark.position * Settings.ui_scale(), _direction_mark.size * Settings.ui_scale())
	return [roundi(mark.position.x), roundi(mark.position.y), roundi(mark.size.x), roundi(mark.size.y)]


## Each pen's meter as [x, y, width, height] in canvas pixels: its text, bar and padlock.
func _meter_state() -> Array:
	var found: Array = []
	if board == null or run == null:
		return found
	_place_meters()  # up to date with this step, not the last frame drawn
	for pen in board.pens:
		var chip := _meter_rect(_meter_at.get(pen.region, _to_screen(pen.centroid)))
		found.append([roundi(chip.position.x), roundi(chip.position.y), roundi(chip.size.x), roundi(chip.size.y)])
	return found


## The pen line, for tests: its words ("" when none) and its rect on the canvas, [x, y, w, h].
func _pen_line_state() -> Dictionary:
	var text := _pen_line_text() if board != null and run != null else ""
	var scale_by := Settings.ui_scale()
	var view := _hud_view()
	var rect := Rect2(Vector2(view.x * 0.5 - 250.0, PEN_LINE_Y - 12.0) * scale_by, Vector2(500.0, 24.0) * scale_by)
	return {"text": text, "rect": [roundi(rect.position.x), roundi(rect.position.y), roundi(rect.size.x), roundi(rect.size.y)]}


func _tip_rect_state() -> Array:
	if tip == "" or board == null:
		return []
	var box := _tip_box(_tip_top)
	return [roundi(box.position.x), roundi(box.position.y), roundi(box.size.x), roundi(box.size.y), snappedf(_tip_fade, 0.01)]
