extends CanvasLayer
## The menu screens, built in code: title, modes, run history, the camp (field notes, bestiary,
## leaders, wardrobe), stage intro, stage clear, the event between stages, upgrade pick, the route
## to the next floe, end of run, pause and settings; and Phase 5's puzzle list, a one-floe
## result (puzzle stars, the editor's test play, versus) and the floe editor's panel. One screen shows at a time over the field, straight on a veil over the
## sea (no panels; see UiStyle). Mouse, or arrows and Enter; Esc goes back where there's
## somewhere to go back to. Exactly one control has focus, and the pointer moves it. Focus
## changes and presses make a sound.

signal start_pressed
signal daily_pressed
signal zen_pressed
signal seed_pressed(value: int)
signal banish_pressed(index: int)
signal begin_pressed
signal continue_pressed
signal pick_pressed(index: int)
signal reroll_pressed
signal again_pressed
signal title_pressed
signal endless_pressed
signal settings_pressed
signal resume_pressed
signal restart_pressed
signal settings_closed
signal route_pressed(index: int)
signal trade_pressed(index: int)
signal gamble_pressed
signal elder_pressed(id: String)
signal leave_pressed
signal continue_run_pressed
signal weekly_pressed
signal coop_pressed
signal versus_pressed
signal puzzle_pressed(index: int)
signal editor_pressed
signal editor_test_pressed
signal editor_closed
## The player changed the progress here: bought a node, chose a leader or a wardrobe item.
signal progress_changed
## Watch the last run's replay (Replay), from the end screen or the run history.
signal watch_pressed

## Seconds a destructive button stays armed for its confirming second press.
const CONFIRM_TIME := 3.0
## Focus sounds are skipped this soon after a screen opens (its first focus is automatic).
const QUIET_AFTER_OPEN := 0.15
## Space kept clear at each side of a screen's content, and the room settings need for two columns.
const ROOM_MARGIN := 24.0
const SETTINGS_TWO_COLUMNS := 1000.0
## The floe editor's panel width, in the root's units (scenes/game/editor.gd leaves it room).
const EDITOR_PANEL_WIDTH := 400.0
## A stepper's ‹ and › buttons: their width (narrower beside a compact value) and their gap to it.
const STEPPER_ARROW := 40.0
const STEPPER_ARROW_COMPACT := 26.0
const STEPPER_GAP := 4
## The size of a results screen's lines (_summary_caps).
const SUMMARY_CAPS_SIZE := 17
## Huddle limits the editor offers, as shares of the floe per creature.
const EDITOR_LIMITS: Array[float] = [0.03, 0.04, 0.05, 0.06, 0.07, 0.08, 0.09, 0.1, 0.12, 0.14, 0.16, 0.18, 0.2, 0.25, 0.3, 0.35]

var _root: Control
## The card over everything asking for a phone to be turned sideways (null until first needed).
var _rotate: Control
var _cards: Array[Button] = []
## What Esc does on the current screen, if anything.
var _back_action := Callable()
var _opened_at := 0.0
## Seconds of engine time (never the wall clock, so `--write-movie` films it true).
var _clock := 0.0
## What the title last showed (main.gd's bests), for coming back to it from Modes.
var _title_bests := {}
## What the number keys do with a card (its index), when they don't pick an upgrade.
var _card_action := Callable()
## Between runs (main.gd sets it): what the camp pages show and change.
var progress := Progress.new()
## The run saved between stages, as main.gd sums it up ({} for none): stage, score, mode,
## difficulty, leader.
var saved_run := {}
## Puzzle stars (main.gd keeps them): Puzzles.id() -> {stars, walls}.
var puzzle_stars := {}
## Whether there's a replay of the last run to watch (main.gd sets it).
var can_watch := false
## The editor panel's refresh, while it's open (the editor's `changed` calls it).
var _editor_refresh := Callable()


## The game's name built from blocks of snow like the crews dig: each a square face over a
## darker side. "IN" is in the beak's orange.
class Wordmark extends Control:
	const CELL := 16.0
	const GAP := 2.0
	const SIDE := 5.0
	const LETTERS := {
		"C": [".####", "#....", "#....", "#....", ".####"],
		"E": ["#####", "#....", "####.", "#....", "#####"],
		"D": ["####.", "#...#", "#...#", "#...#", "####."],
		"I": ["###", ".#.", ".#.", ".#.", "###"],
		"N": ["#...#", "##..#", "#.#.#", "#..##", "#...#"],
		" ": ["..", "..", "..", "..", ".."],
	}
	const TEXT := "ICED IN"
	var _elapsed := 0.0

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(_columns() * CELL, 5 * CELL + SIDE + 12)

	func _columns() -> int:
		var count := 0
		for ch in TEXT:
			count += LETTERS[ch][0].length() + 1
		return count - 1

	func _process(delta: float) -> void:
		_elapsed += delta
		queue_redraw()

	func _draw() -> void:
		var reduced: bool = Settings.reduced_motion()
		var x0 := (size.x - _columns() * CELL) * 0.5
		var column := 0
		var in_from := _columns() - 9
		for ch in TEXT:
			var rows: Array = LETTERS[ch]
			for r in rows.size():
				var row: String = rows[r]
				for c in row.length():
					if row[c] != "#":
						continue
					var x := column + c
					var k := 1.0 if reduced else clampf((_elapsed - x * 0.022 - r * 0.03) / 0.25, 0.0, 1.0)
					if k <= 0.0:
						continue
					var face := Palette.c("xp") if x >= in_from else Palette.c("filled")
					var side := face.darkened(0.45) if x >= in_from else Palette.c("filled_rim")
					var at := Vector2(x0 + x * CELL + GAP * 0.5, 6.0 + r * CELL - (1.0 - k) * 14.0)
					var block := Vector2(CELL - GAP, CELL - GAP)
					draw_rect(Rect2(at + Vector2(0, SIDE), block), Color(side, k))
					draw_rect(Rect2(at, block), Color(face, k))
			column += rows[0].length() + 1


## One key, drawn as a keycap.
class KeyCap extends Control:
	var text := ""

	func _init(key_text := "") -> void:
		text = key_text
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(UiStyle.key_width(text), UiStyle.KEY_HEIGHT)
		size_flags_vertical = Control.SIZE_SHRINK_CENTER

	func _draw() -> void:
		UiStyle.draw_key(self, Vector2.ZERO, text, 1.0, Palette.c("text"))


## A row of three stars: earned ones filled in orange, the rest hollow outlines (so they never
## read by colour alone).
class StarRow extends Control:
	var stars := 0
	var star_size := 18.0

	func _init(earned := 0, size_px := 18.0) -> void:
		stars = earned
		star_size = size_px
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = Vector2(3 * size_px + 2 * size_px * 0.3, size_px)
		size_flags_horizontal = Control.SIZE_SHRINK_CENTER

	func _draw() -> void:
		var step := star_size * 1.3
		var x0 := (size.x - (2 * step + star_size)) * 0.5
		for i in 3:
			var centre := Vector2(x0 + i * step + star_size * 0.5, size.y * 0.5)
			var points := PackedVector2Array()
			for k in 10:
				var r := star_size * (0.5 if k % 2 == 0 else 0.22)
				points.append(centre + Vector2.from_angle(-PI / 2.0 + k * PI / 5.0) * r)
			if i < stars:
				draw_colored_polygon(points, Palette.c("xp"))
				points.append(points[0])
				draw_polyline(points, Palette.c("xp").darkened(0.4), 1.5)
			else:
				points.append(points[0])
				draw_polyline(points, Palette.c("text_dim"), 1.5)


## A small 3D stage for one model (a creature, an igloo) in the menus, seen from the game's own
## camera angle under the board's kind of light, turning slowly (still under reduced motion).
## Its own world, so nothing on the board shows in it.
class ModelView extends SubViewportContainer:
	var _viewport := SubViewport.new()
	var _turntable := Node3D.new()
	var _camera := Camera3D.new()
	var _time := 0.0

	## `view_size` in pixels; `span` is how many model units fit across; `height` is where the
	## camera aims, in model units above the ground.
	func _init(view_size: Vector2i, span := 7.0, height := 1.8) -> void:
		stretch = true
		custom_minimum_size = Vector2(view_size)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		_viewport.own_world_3d = true
		_viewport.transparent_bg = true
		_viewport.size = view_size
		add_child(_viewport)
		var iso := IsoProjection.new()
		_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
		_camera.keep_aspect = Camera3D.KEEP_WIDTH
		_camera.size = span
		_camera.transform = Transform3D(iso.basis, Vector3(0.0, height, 0.0) + iso.basis.z * 40.0)
		_camera.far = 100.0
		_viewport.add_child(_camera)
		var light := DirectionalLight3D.new()
		light.basis = Basis.looking_at(Vector3(-0.5, -1.0, 0.35).normalized())
		light.light_energy = 1.1
		_viewport.add_child(light)
		var environment := Environment.new()
		environment.background_mode = Environment.BG_CLEAR_COLOR
		environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		environment.ambient_light_color = Color(0.7, 0.75, 0.9)
		environment.ambient_light_energy = 0.45
		var world := WorldEnvironment.new()
		world.environment = environment
		_viewport.add_child(world)
		_viewport.add_child(_turntable)

	## A creature's model, standing still, facing the camera's right.
	static func creature(kind: Ball.Kind) -> Creature:
		var model := Creature.of_kind(kind)
		model.face(Vector2(1.0, 1.0), 0.0, true)
		model.set_tint(Color.WHITE)
		if kind == Ball.Kind.BIG or kind == Ball.Kind.BULL or kind == Ball.Kind.SEAL:
			model.scale = Vector3.ONE * 1.25
		elif kind == Ball.Kind.KRILL:
			model.scale = Vector3.ONE * 1.8
		return model

	## Shows a model (Creature or Decor), or nothing for null.
	func show_node(node: Node3D) -> void:
		for child in _turntable.get_children():
			child.queue_free()
		if node:
			_turntable.add_child(node)

	func _process(delta: float) -> void:
		_time += delta
		if not Settings.reduced_motion():
			_turntable.rotation.y = sin(_time * 0.5) * 0.6
		for child in _turntable.get_children():
			if child is Creature:
				(child as Creature).animate(_time, delta, 3.0, Settings.reduced_motion())
			elif child is Decor:
				(child as Decor).animate(_time, Settings.reduced_motion())


func _ready() -> void:
	_root = Control.new()
	add_child(_root)
	_apply_theme()
	Settings.changed.connect(_apply_theme)
	hide_all()
	_fit_root()


func _process(delta: float) -> void:
	_clock += delta
	# A few of the old screens' nodes a frame, each freed after its children (so each is a leaf
	# by then), until a millisecond has gone.
	var started := Time.get_ticks_usec()
	while not _trash.is_empty() and Time.get_ticks_usec() - started < TRASH_BUDGET_USEC:
		var old: Node = _trash.pop_front()
		if is_instance_valid(old):
			old.free()
	_fit_root()


## The screens are drawn scaled by the Text size setting: the root covers the window in its own
## (smaller) units. A screen taller than that scrolls (see _open).
func _fit_root() -> void:
	var scale_by := Settings.ui_scale()
	var size_in_units := get_viewport().get_visible_rect().size / scale_by
	if _root.scale.x != scale_by or _root.size != size_in_units:
		_root.scale = Vector2.ONE * scale_by
		_root.size = size_in_units
		for child in _root.get_children():
			if child is ScrollContainer:
				(child.get_child(0) as Control).custom_minimum_size = size_in_units

## Shows or hides the card asking for the phone to be turned sideways: over every screen, and it
## takes every touch while it's up.
func show_rotate(on: bool) -> void:
	if _rotate == null:
		if not on:
			return
		_rotate = ColorRect.new()
		(_rotate as ColorRect).color = Color(Palette.c("ink"), 0.94)
		_rotate.set_anchors_preset(Control.PRESET_FULL_RECT)
		_rotate.mouse_filter = Control.MOUSE_FILTER_STOP
		var words := Label.new()
		words.text = "Turn your phone sideways to play"
		words.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		words.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		words.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		words.set_anchors_preset(Control.PRESET_FULL_RECT)
		words.add_theme_font_override("font", UiStyle.heading())
		words.add_theme_font_size_override("font_size", 72)
		words.add_theme_color_override("font_color", Palette.c("text"))
		_rotate.add_child(words)
		add_child(_rotate)
	_rotate.visible = on


func rotate_shown() -> bool:
	return _rotate != null and _rotate.visible


func _apply_theme() -> void:
	_root.theme = _make_theme()


func is_open() -> bool:
	return _root.visible


## Nodes of the screens hidden by hide_all(), waiting to be freed: each after its children.
var _trash: Array[Node] = []
const TRASH_BUDGET_USEC := 1000


func hide_all() -> void:
	# The old screen is hidden now and freed a little at a time after (_process): freeing a whole
	# screen at once made the first frames of play the slowest of the stage on the web build.
	for child in _root.get_children():
		if child.is_queued_for_deletion() or not child.visible and child.process_mode == Node.PROCESS_MODE_DISABLED:
			continue
		child.visible = false
		child.process_mode = Node.PROCESS_MODE_DISABLED
		_queue_trash(child)
	_cards.clear()
	_back_action = Callable()
	_card_action = Callable()
	_editor_refresh = Callable()
	_root.visible = false


## `node` and everything under it, deepest first, onto the trash.
func _queue_trash(node: Node) -> void:
	for child in node.get_children():
		_queue_trash(child)
	_trash.append(node)


## The title. `bests`: per difficulty key, {score, stage}; "daily": {date, score} for today.
## With a saved run, Continue comes first. The difficulty row holds the ladder's unlocked rungs,
## and the leader row shows once a leader besides the Crew is unlocked.
func show_title(bests: Dictionary) -> void:
	_title_bests = bests
	var box := _open(560, 0.5)
	box.add_child(Wordmark.new())
	var best_label := _caps("", Palette.c("xp"))
	box.add_child(best_label)
	# On a ladder rung, the rule it adds (the intro tags the rung too).
	var rung_line := _caps("", Palette.c("text_dim"))
	var show_best := func() -> void:
		var best: Dictionary = bests.get(Settings.value("difficulty"), {})
		var score: int = best.get("score", 0)
		best_label.text = "Best  %s   ·   %s" % [Run.thousands(score), _stage_name(best.get("stage", 1))] if score > 0 else ""
		var rung: int = Run.parse_key(str(Settings.value("difficulty")))[1]
		rung_line.text = "+%d:  %s%s" % [rung, Run.LADDER[rung - 1], "  And every rung below." if rung > 1 else ""] if rung > 0 else ""
		if Settings.value("difficulty") == "relaxed":
			rung_line.text = "Casual  ·  no upgrade cards between stages"
		rung_line.visible = rung_line.text != ""
	if not progress.difficulties().has(Settings.value("difficulty")):
		Settings.set_value("difficulty", "expedition" if str(Settings.value("difficulty")).begins_with("expedition") else "normal")
	show_best.call()
	box.add_child(_spacer(10))
	if not saved_run.is_empty():
		var where := _stage_name(saved_run["stage"])
		box.add_child(_button("Continue  ·  %s" % where, continue_run_pressed.emit, true, 320))
		var about: Array[String] = [Run.thousands(saved_run["score"]), saved_run["difficulty"]]
		if saved_run["mode"] != "standard":
			about.append({"daily": "Daily floe", "zen": "Zen", "seeded": "Seeded"}.get(saved_run["mode"], ""))
		if saved_run["leader"] != Leaders.find(Leaders.CREW)["name"]:
			about.append(saved_run["leader"])
		box.add_child(_caps("   ·   ".join(PackedStringArray(about)) + "   ·   a new run ends this one"))
	var start := _button("Start run", start_pressed.emit, saved_run.is_empty())
	box.add_child(start)
	# The difficulty, and beside it the leader once there's a choice of one.
	var choices := HBoxContainer.new()
	choices.alignment = BoxContainer.ALIGNMENT_CENTER
	choices.add_theme_constant_override("separation", 12)
	var entry: Dictionary = Settings.entry_of("difficulty").duplicate()
	var keys := progress.difficulties()
	entry["option_labels"] = keys.map(func(key: String) -> String: return Run.key_label(key))
	entry["options"] = keys
	var leaders: Array[String] = []
	for id in Leaders.ids():
		if progress.has_leader(id):
			leaders.append(id)
	var choice := _choice_row(choices, entry, show_best)
	choice.custom_minimum_size = Vector2(260 if leaders.size() <= 1 else 250, 48)
	box.add_child(choices)
	box.add_child(rung_line)
	if leaders.size() > 1:
		var leader_line := _caps("", Palette.c("text_dim"))
		var show_leader := func() -> void:
			leader_line.text = Leaders.describe(progress.chosen_leader())
		var leader_button := _stepper(choices, leaders.map(func(id: String) -> String: return Leaders.find(id)["name"]),
			func() -> int: return leaders.find(progress.chosen_leader()),
			func(index: int) -> void:
				progress.leader = leaders[index]
				progress_changed.emit()
				show_leader.call())
		leader_button.set_meta("setting", "leader")
		leader_button.custom_minimum_size = Vector2(250, 48)
		show_leader.call()
		box.add_child(leader_line)
	var daily: Dictionary = bests.get("daily", {})
	var daily_text := "Daily floe"
	if daily.get("score", 0) > 0:
		daily_text += "  ·  %s" % Run.thousands(daily["score"])
	# The two shared seeds side by side: today's floe, and this week's challenge.
	var shared := HBoxContainer.new()
	shared.alignment = BoxContainer.ALIGNMENT_CENTER
	shared.add_theme_constant_override("separation", 12)
	var daily_button := _button(daily_text, daily_pressed.emit, false, 250)
	shared.add_child(daily_button)
	var weekly: Dictionary = bests.get("weekly", {})
	var weekly_text := "Weekly"
	if weekly.get("score", 0) > 0:
		weekly_text += "  ·  %s" % Run.thousands(weekly["score"])
	shared.add_child(_button(weekly_text, weekly_pressed.emit, false, 250))
	box.add_child(shared)
	var names: Array[String] = []
	for id in Run.weekly_mutators(Run.this_week()):
		names.append(StageTable.MUTATORS[id]["name"])
	box.add_child(_caps("This week:  " + "  +  ".join(names) + "  on every floe"))
	# Left and Right change the difficulty and the leader, so Up and Down go through both:
	# Start run, the difficulty, the leader, the Daily floe.
	var column: Array[Control] = [start, choice]
	if choices.get_child_count() > 1:
		column.append(choices.get_child(1))
	column.append(daily_button)
	for i in column.size() - 1:
		column[i].focus_neighbor_bottom = column[i].get_path_to(column[i + 1])
		column[i + 1].focus_neighbor_top = column[i + 1].get_path_to(column[i])
	box.add_child(_button("More modes", show_modes))
	var camp_text := "Camp"
	if progress.notes > 0 and _anything_to_buy():
		camp_text += "  ·  %d notes" % progress.notes
	box.add_child(_button(camp_text, show_camp))
	box.add_child(_button("Settings", settings_pressed.emit))
	_focus_first(box)


## Whether any unlock tree node is next in its branch and affordable now.
func _anything_to_buy() -> bool:
	for branch in Unlocks.BRANCHES:
		var node := Unlocks.next_in(branch, progress.unlocked)
		if not node.is_empty() and progress.notes >= int(node["cost"]):
			return true
	return false


# --- The camp: between runs ---------------------------------------------------------------------

## The camp: field notes and the unlock tree, the bestiary, the leaders and the wardrobe.
func show_camp() -> void:
	var box := _open(520)
	box.add_child(_label("Camp", 40, Palette.c("text")))
	box.add_child(_caps("Field notes  %d   ·   runs  %d   ·   creatures huddled  %s" % [progress.notes,
		progress.stats["runs"], Run.thousands(progress.stats["huddled"])]))
	box.add_child(_spacer(4))
	var bought := progress.unlocked.size()
	box.add_child(_button("Field notes  ·  %d / %d" % [bought, Unlocks.NODES.size()], show_unlocks))
	var met := 0
	var entries := Bestiary.entries()
	for entry in entries:
		if progress.met.has(entry["id"]):
			met += 1
	box.add_child(_button("Bestiary  ·  %d / %d" % [met, entries.size()], show_bestiary))
	box.add_child(_button("Leaders", show_leaders))
	box.add_child(_button("Wardrobe", show_wardrobe))
	box.add_child(_button("Back", _back_to_title))
	_back_action = _back_to_title
	_focus_first(box)


func _back_to_camp() -> void:
	Audio.play("ui_back")
	show_camp()


## The unlock tree: three branches side by side, each node in order. The next node in a branch
## can be bought with field notes; the ones after it wait.
func show_unlocks() -> void:
	var box := _open(1100)
	box.add_child(_label("Field notes", 40, Palette.c("text")))
	box.add_child(_caps("%d to spend   ·   %d earned" % [progress.notes, progress.notes_earned], Palette.c("xp")))
	box.add_child(_label("A note for every stage cleared and goal met, and %d more for a win. Standard runs draw from what's unlocked; Daily floes, seeds and Zen runs always have everything." % Unlocks.WIN_NOTES, 15, Palette.c("text_dim")))
	# Three branches side by side, or one under another when larger text leaves no room.
	var columns := GridContainer.new()
	columns.columns = 3 if _room() >= 3 * 320 + 48 else 1
	columns.add_theme_constant_override("h_separation", 24)
	columns.add_theme_constant_override("v_separation", 18)
	var centre := CenterContainer.new()
	centre.add_child(columns)
	var first: Control = null
	for branch in Unlocks.BRANCHES:
		var column := VBoxContainer.new()
		column.add_theme_constant_override("separation", 8)
		column.custom_minimum_size = Vector2(320, 0)
		column.add_child(_caps(Unlocks.BRANCH_NAMES[branch], Palette.c("xp")))
		for node in Unlocks.branch_nodes(branch):
			var id: String = node["id"]
			var owned := progress.unlocked.has(id)
			var next := Unlocks.is_next(id, progress.unlocked)
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 10)
			var name_label := _label(node["name"], 18, Palette.c("good") if owned else (Palette.c("text") if next else Palette.c("text_dim")))
			name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
			name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			name_label.autowrap_mode = TextServer.AUTOWRAP_OFF
			row.add_child(name_label)
			if owned:
				var done := _caps("✓ Unlocked", Palette.c("good"))
				done.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				row.add_child(done)
			elif next:
				var buy := _button("%d notes" % node["cost"], func() -> void:
					if progress.buy(id):
						Audio.play("pick")
						progress_changed.emit()
						show_unlocks()
					else:
						Audio.play("blocked"), false, 120)
				buy.custom_minimum_size.y = 36
				buy.set_meta("unlock", id)
				if progress.notes < int(node["cost"]):
					buy.modulate = Color(1, 1, 1, 0.55)
				row.add_child(buy)
				if first == null:
					first = buy
			else:
				var later := _caps("%d notes  ·  after the one above" % node["cost"])
				later.size_flags_vertical = Control.SIZE_SHRINK_CENTER
				row.add_child(later)
			column.add_child(row)
			var what := _label(Unlocks.describe(node), 14, Palette.c("text_dim") if not owned else Palette.c("text"))
			what.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
			what.custom_minimum_size = Vector2(320, 0)
			column.add_child(what)
		columns.add_child(column)
	box.add_child(centre)
	box.add_child(_spacer(4))
	var back := _button("Back", _back_to_camp)
	box.add_child(back)
	_back_action = _back_to_camp
	_focus_later(first if first else back)


## The bestiary: every creature, terrain, hazard and boss met so far (a "?" for the rest), and
## the focused one's model, habit and count.
func show_bestiary() -> void:
	var box := _open(1100)
	box.add_child(_label("Bestiary", 40, Palette.c("text")))
	var body := HBoxContainer.new()
	body.alignment = BoxContainer.ALIGNMENT_CENTER
	body.add_theme_constant_override("separation", 28)
	box.add_child(body)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 6)
	body.add_child(list)
	# Four columns and a wide panel, or three and a narrower one when larger text leaves less room.
	var wide := _room() >= 1000.0
	var panel := 400 if wide else 280
	var detail := VBoxContainer.new()
	detail.custom_minimum_size = Vector2(panel, 0)
	detail.add_theme_constant_override("separation", 8)
	body.add_child(detail)
	var view := ModelView.new(Vector2i(panel, 240 if wide else 180))
	detail.add_child(view)
	var title := _label("", 26, Palette.c("text"))
	detail.add_child(title)
	var count := _caps("", Palette.c("xp"))
	count.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	count.custom_minimum_size = Vector2(panel, 0)
	detail.add_child(count)
	var text := _label("", 16, Palette.c("text"))
	text.custom_minimum_size = Vector2(panel, 0)
	detail.add_child(text)
	var show_entry := func(entry: Dictionary) -> void:
		var id: String = entry["id"]
		if not progress.met.has(id):
			title.text = "?"
			count.text = "Not met yet"
			text.text = ""
			view.show_node(null)
			return
		title.text = entry["name"]
		match entry["group"]:
			"creature":
				count.text = "Huddled  %s   ·   met on %d stages" % [Run.thousands(int(progress.huddled.get(id, 0))), int(progress.met[id])]
			"boss":
				count.text = "Beaten  %d   ·   faced %d" % [int(progress.beaten.get(id, 0)), int(progress.met[id])]
			_:
				count.text = "Met on %d stages" % int(progress.met[id])
		text.text = entry["text"]
		view.show_node(ModelView.creature(entry["kind"]) if entry.has("kind") else null)
	var first: Control = null
	for group in [["creature", "Creatures"], ["hazard", "Terrain and hazards"], ["boss", "Bosses"]]:
		list.add_child(_caps(group[1], Palette.c("xp")))
		var grid := GridContainer.new()
		grid.columns = 4 if wide else 3
		grid.add_theme_constant_override("h_separation", 8)
		grid.add_theme_constant_override("v_separation", 6)
		for entry in Bestiary.entries():
			if entry["group"] != group[0]:
				continue
			var known := progress.met.has(entry["id"])
			var button := _button((entry["name"] as String).trim_prefix("The ") if known else "?", func() -> void: pass, false, 150)
			button.custom_minimum_size.y = 34
			button.add_theme_font_size_override("font_size", 14)
			button.clip_text = true
			button.set_meta("bestiary", entry["id"])
			if not known:
				button.modulate = Color(1, 1, 1, 0.5)
			button.focus_entered.connect(show_entry.bind(entry))
			grid.add_child(button)
			if first == null:
				first = button
		list.add_child(grid)
	box.add_child(_spacer(4))
	var back := _button("Back", _back_to_camp)
	box.add_child(back)
	_back_action = _back_to_camp
	_focus_later(first)


## The leaders: each one's perk and quirk, and what unlocks it. Choosing one leads the next
## standard run (a Daily floe is always led by the Crew).
func show_leaders() -> void:
	var box := _open(760)
	box.add_child(_label("Leaders", 40, Palette.c("text")))
	box.add_child(_caps("Leads every standard and seeded run   ·   a Daily floe is always the Crew's"))
	var first: Control = null
	for leader in Leaders.ALL:
		var id: String = leader["id"]
		var open := progress.has_leader(id)
		var leading := progress.chosen_leader() == id
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 18)
		var choose := _button(leader["name"], func() -> void:
			if progress.has_leader(id):
				progress.leader = id
				progress_changed.emit()
				show_leaders()
			else:
				Audio.play("blocked"), leading, 240)
		choose.set_meta("leader", id)
		if not open:
			choose.modulate = Color(1, 1, 1, 0.5)
		row.add_child(choose)
		var about := VBoxContainer.new()
		about.add_theme_constant_override("separation", 2)
		var state: String = "Leading" if leading else ("" if open else "Locked   ·   " + Progress.MILESTONES[leader["unlock"]] + _progress_note(leader["unlock"]))
		if state != "":
			about.add_child(_caps(state, Palette.c("good") if leading else Palette.c("text_dim")))
		if leader["perk"] == "":
			about.add_child(_label("No perk and no quirk: the run as it comes.", 15, Palette.c("text")))
		else:
			about.add_child(_label("Perk: " + leader["perk"], 15, Palette.c("good")))
			about.add_child(_label("Quirk: " + leader["quirk"], 15, Palette.c("trade")))
		for label in about.get_children():
			if label is Label and not (label as Label).uppercase:
				(label as Label).horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
				label.custom_minimum_size = Vector2(460, 0)
			elif label is Label:
				(label as Label).horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		row.add_child(about)
		box.add_child(row)
		if first == null or leading:
			first = choose
	box.add_child(_spacer(4))
	box.add_child(_button("Back", _back_to_camp))
	_back_action = _back_to_camp
	_focus_later(first)


## "  ·  12 / 25" for a milestone with a count, else "".
func _progress_note(milestone: String) -> String:
	var note := progress.milestone_progress(milestone)
	return "  ·  " + note if note != "" else ""


## The wardrobe: a hat and a scarf for the plain penguins, a parka for the crews and a skin for
## the igloos, each from those unlocked; what's still locked and how to unlock it underneath.
func show_wardrobe() -> void:
	var box := _open(1000)
	box.add_child(_label("Wardrobe", 40, Palette.c("text")))
	box.add_child(_caps("Only plain penguins dress up: every other creature keeps the mark that says what it is"))
	var body := HBoxContainer.new()
	body.alignment = BoxContainer.ALIGNMENT_CENTER
	body.add_theme_constant_override("separation", 30)
	box.add_child(body)
	var rows := VBoxContainer.new()
	rows.add_theme_constant_override("separation", 10)
	body.add_child(rows)
	var previews := VBoxContainer.new()
	previews.add_theme_constant_override("separation", 6)
	body.add_child(previews)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 6)
	previews.add_child(top)
	var view_width := 220 if _room() >= 920.0 else 170
	var penguin_view := ModelView.new(Vector2i(view_width, 240))
	top.add_child(penguin_view)
	var igloo_view := ModelView.new(Vector2i(view_width, 240), 3.2, 0.5)
	top.add_child(igloo_view)
	var crews := HBoxContainer.new()
	crews.alignment = BoxContainer.ALIGNMENT_CENTER
	crews.add_theme_constant_override("separation", 30)
	previews.add_child(crews)
	var refresh := func() -> void:
		Creature.hat = progress.worn("hat")
		Creature.scarf = progress.worn("scarf")
		Sprites.parka = progress.worn("parka")
		Decor.set_igloo_skin(progress.worn("igloo"))
		penguin_view.show_node(ModelView.creature(Ball.Kind.BASIC))
		igloo_view.show_node(Decor.make(Decor.Kind.IGLOO, 0))
		for child in crews.get_children():
			child.queue_free()
		for color_name in ["half_a", "half_b"]:
			var crew := TextureRect.new()
			crew.texture = Sprites.icon("crew", 96, Palette.c(color_name))
			crew.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
			crews.add_child(crew)
	var first: Control = null
	for slot in Cosmetics.SLOTS:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 16)
		var name_label := _label(Cosmetics.SLOT_NAMES[slot], 18, Palette.c("text"))
		name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		name_label.custom_minimum_size = Vector2(90, 0)
		name_label.autowrap_mode = TextServer.AUTOWRAP_OFF
		row.add_child(name_label)
		var open: Array[String] = []
		for id in Cosmetics.ids(slot):
			if progress.has_item(slot, id):
				open.append(id)
		var button := _stepper(row, open.map(func(id: String) -> String: return Cosmetics.find(slot, id)["name"]),
			func() -> int: return open.find(progress.worn(slot)),
			func(index: int) -> void:
				progress.wardrobe[slot] = open[index]
				progress_changed.emit()
				refresh.call())
		button.set_meta("setting", "wardrobe_" + slot)
		button.custom_minimum_size = Vector2(280, 40)
		rows.add_child(row)
		if first == null:
			first = button
	rows.add_child(_spacer(6))
	# The locked items set close together, so with all of them still locked the Back button fits
	# in a 720 px window.
	var locked := VBoxContainer.new()
	locked.add_theme_constant_override("separation", 2)
	for slot in Cosmetics.SLOTS:
		for item in Cosmetics.ITEMS[slot]:
			if progress.has_item(slot, item["id"]):
				continue
			if locked.get_child_count() == 0:
				rows.add_child(_caps("Still locked", Palette.c("xp")))
				rows.add_child(locked)
			var line := _label("%s: %s   ·   %s%s" % [Cosmetics.SLOT_NAMES[slot], item["name"], Progress.MILESTONES[item["unlock"]],
				_progress_note(item["unlock"])], 14, Palette.c("text_dim"))
			line.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
			line.custom_minimum_size = Vector2(400, 0)
			locked.add_child(line)
	refresh.call()
	box.add_child(_spacer(4))
	box.add_child(_button("Back", _back_to_camp))
	_back_action = _back_to_camp
	_focus_later(first)


## Puzzle floes, the floe editor, hot-seat versus, co-op, Zen, a seed of your own and the run
## history: two to a row, with a line under them saying what the focused one is.
func show_modes() -> void:
	var box := _open(560)
	box.add_child(_label("Modes", 40, Palette.c("text")))
	box.add_child(_spacer(4))
	var about := _caps("")
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 10)
	var total := Puzzles.total_stars(puzzle_stars)
	var entries := [
		["Puzzle floes  ·  %d / %d" % [total, Puzzles.count() * 3], show_puzzles, "Twenty hand-made floes: huddle everyone in par walls for three stars"],
		["Floe editor", editor_pressed.emit, "Paint a floe, test it, and share its code"],
		["Hot-seat versus", versus_pressed.emit, "Two players, one floe, taking turns: each crew scores its own walls"],
		["Co-op run", coop_pressed.emit, "Two crews on one board: one on the mouse, one on the arrow keys"],
		["Zen run", zen_pressed.emit, "No mittens lost, and no best score"],
		["Run history", show_history, "Your last twenty runs"],
	]
	var first: Button = null
	for entry in entries:
		var button := _button(entry[0], entry[1], false, 270)
		var text: String = entry[2]
		button.focus_entered.connect(func() -> void: about.text = text)
		grid.add_child(button)
		if first == null:
			first = button
	var center := CenterContainer.new()
	center.add_child(grid)
	box.add_child(center)
	box.add_child(about)
	box.add_child(_spacer(6))
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	var field := LineEdit.new()
	field.placeholder_text = "Seed"
	field.custom_minimum_size = Vector2(180, 48)
	field.max_length = 10
	field.alignment = HORIZONTAL_ALIGNMENT_CENTER
	field.set_meta("setting", "seed")
	row.add_child(field)
	var play_seed := func() -> void:
		var digits := field.text.strip_edges()
		if digits.is_valid_int():
			seed_pressed.emit(absi(digits.to_int()))
		else:
			Audio.play("blocked")
			field.grab_focus()
	field.text_submitted.connect(func(_text: String) -> void: play_seed.call())
	row.add_child(_button("Play seed", play_seed, false, 160))
	box.add_child(row)
	box.add_child(_spacer(6))
	box.add_child(_button("Back", _back_to_title))
	_back_action = _back_to_title
	_focus_later(first)


## The puzzle floes, four to a row, each with its stars. Arrows and Enter, or a click.
func show_puzzles() -> void:
	var box := _open(1000)
	box.add_child(_label("Puzzle floes", 40, Palette.c("text")))
	box.add_child(_caps("Stars  %d / %d   ·   three at par, two within %d walls of it   ·   every wall counts, broken ones too" % [
		Puzzles.total_stars(puzzle_stars), Puzzles.count() * 3, Puzzles.STAR_SLACK]))
	box.add_child(_spacer(4))
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 8)
	var first: Button = null
	for index in Puzzles.count():
		var cell := VBoxContainer.new()
		cell.add_theme_constant_override("separation", 2)
		var button := _button("%d  ·  %s" % [index + 1, Puzzles.puzzle_name(index)], puzzle_pressed.emit.bind(index), false, 228)
		button.custom_minimum_size.y = 42
		button.add_theme_font_size_override("font_size", 16)
		button.set_meta("puzzle", index)
		cell.add_child(button)
		var best: Dictionary = puzzle_stars.get(Puzzles.id(index), {})
		var line := HBoxContainer.new()
		line.alignment = BoxContainer.ALIGNMENT_CENTER
		line.add_theme_constant_override("separation", 8)
		line.add_child(StarRow.new(int(best.get("stars", 0)), 14.0))
		var walls := "best %d  ·  par %d" % [best["walls"], Puzzles.par(index)] if best.has("walls") else "par %d" % Puzzles.par(index)
		line.add_child(_caps(walls))
		cell.add_child(line)
		grid.add_child(cell)
		if first == null:
			first = button
	var center := CenterContainer.new()
	center.add_child(grid)
	box.add_child(center)
	box.add_child(_spacer(4))
	var back := func() -> void:
		Audio.play("ui_back")
		show_modes()
	box.add_child(_button("Back", back))
	_back_action = back
	_focus_later(first)


func _back_to_title() -> void:
	Audio.play("ui_back")
	show_title(_title_bests)


## The latest runs played (RunLog), newest first.
func show_history() -> void:
	var box := _open(760)
	box.add_child(_label("Run history", 40, Palette.c("text")))
	var entries := RunLog.recent(20)
	if entries.is_empty():
		box.add_child(_label("No runs yet.", 18, Palette.c("text_dim")))
	for entry in entries:
		var won: bool = entry.get("victory", false)
		box.add_child(_label(RunLog.describe(entry), 16, Palette.c("good") if won else Palette.c("text")))
	box.add_child(_spacer(6))
	var back := func() -> void:
		Audio.play("ui_back")
		show_modes()
	if can_watch:
		box.add_child(_button("Watch the last run", watch_pressed.emit, true, 300))
	box.add_child(_button("Back", back))
	_back_action = back
	_focus_first(box)


## What is on a floe besides its creatures, as words: its shape, terrain and hazards.
static func _floe_features(plan: Dictionary, shape: String, pools: int, no_terrain := "") -> Array[String]:
	var floe: Array[String] = []
	if shape != FloeShape.OPEN:
		floe.append(FloeShape.label(shape))
	for feature in [["pools", "meltwater"], ["igloos", "igloos"], ["holes", "breathing holes"], ["slick", "slick ice"],
			["drift", "drifts"], ["fish", "fish"], ["thin", "thin ice"], ["wind", "wind"], ["berg", "a berg"],
			["leopard", "a leopard seal"], ["cracks", "a fault line"]]:
		var amount: int = pools if feature[0] == "pools" else int(plan.get(feature[0], 0))
		if feature[0] in StageTable.HAZARDS and no_terrain == "all":
			amount = 0
		if amount > 0:
			var words: String = feature[1]
			floe.append(words if not floe.is_empty() else words[0].to_upper() + words.substr(1))
	return floe


func show_intro(run: Run) -> void:
	if run.is_one_floe():
		_show_floe_intro(run)
		return
	var box := _open(560)
	var heading := _stage_name(run.stage) if run.is_endless_stage() else "Stage %d of %d" % [run.stage, run.stage_count()]
	var tags: Array[String] = [heading]
	if run.biome() != "":
		tags.append(StageTable.BIOMES[run.biome()]["name"])
	var boss := run.boss()
	if boss != "":
		tags.append("Boss")
	box.add_child(_caps("   ·   ".join(PackedStringArray(tags + _run_tags(run)))))
	if boss != "":
		box.add_child(_label(StageTable.BOSSES[boss]["name"], 44, Palette.c("text")))
	var floe := _floe_features(run.plan(), run.floe_shape(), run.pool_count(), run.no_terrain)
	if not floe.is_empty():
		box.add_child(_label("  ·  ".join(floe), 17, Palette.c("text_dim")))
	box.add_child(_creatures(run.ball_count(), run.ball_kinds()))
	if boss != "":
		box.add_child(_tag_line("Win", StageTable.BOSSES[boss]["rule"], Palette.c("good")))
		box.add_child(_tag_line("Boss", StageTable.BOSSES[boss]["text"], Palette.c("bad")))
	for id in run.mutators():
		var mutator: Dictionary = StageTable.MUTATORS[id]
		box.add_child(_tag_line(mutator["name"], mutator["text"], Palette.c("epic")))
	if run.plan().get("reward", "") == "pick":
		box.add_child(_tag_line("Reward", "The hard way: an extra upgrade pick when you clear it.", Palette.c("good")))
	var biome := run.biome()
	if biome != "" and (run.stage - StageTable.count() - 1) % StageTable.ENDLESS_BIOME_STAGES == 0:
		box.add_child(_new_line("%s: new skies, new music, and a new mix of hazards for %d stages." % [StageTable.BIOMES[biome]["name"], StageTable.ENDLESS_BIOME_STAGES]))
	for kind in StageTable.new_kinds(run.stage):
		if boss != "" and kind == Ball.Kind.BULL:
			continue  # the Boss line says it
		box.add_child(_new_line(Ball.KIND_TEXT[kind]))
	if StageTable.first_pools(run.stage):
		box.add_child(_new_line(Bestiary.HAZARD_TEXT["pools"]))
	if StageTable.first_with(run.stage, "igloos"):
		box.add_child(_new_line(Bestiary.HAZARD_TEXT["igloos"]))
	if StageTable.first_with(run.stage, "holes"):
		box.add_child(_new_line(Bestiary.HAZARD_TEXT["holes"]))
	if run.no_terrain != "all":
		for hazard in StageTable.new_hazards(run.stage):
			box.add_child(_new_line(Bestiary.HAZARD_TEXT[hazard]))
	if not run.goal.is_empty():
		box.add_child(_tag_line("Goal", run.goal["text"] + ": bonus experience.", Palette.c("good")))
	if run.mode == "coop":
		box.add_child(_tag_line("Co-op", "Blue crew: click digs, right-click turns. Orange crew: arrows aim, Enter digs, Space turns.", Palette.c("half_a")))
	box.add_child(_spacer(6))
	box.add_child(_button("Start stage", begin_pressed.emit, true))
	_focus_first(box)


## The intro to a one-floe mode: a puzzle (its par and best), the editor's floe, or a versus match.
func _show_floe_intro(run: Run) -> void:
	var box := _open(560)
	var title := ""
	match run.mode:
		"puzzle":
			var best: Dictionary = puzzle_stars.get(Puzzles.id(run.puzzle), {})
			box.add_child(_caps("Puzzle %d of %d" % [run.puzzle + 1, Puzzles.count()]))
			title = Puzzles.puzzle_name(run.puzzle)
			box.add_child(_label(title, 44, Palette.c("text")))
			if not best.is_empty():
				box.add_child(StarRow.new(int(best.get("stars", 0)), 22.0))
		"custom":
			box.add_child(_caps("Your floe   ·   test play"))
			title = run.layout.name if run.layout.name != "" else "Your floe"
			box.add_child(_label(title, 44, Palette.c("text")))
		"versus":
			box.add_child(_caps("Hot-seat versus   ·   %s" % FloeShape.label(run.floe_shape())))
			box.add_child(_label("Blue crew starts", 44, Palette.c("half_a")))
	var floe := _layout_features(run.layout) if run.layout else _floe_features(run.plan(), run.floe_shape(), run.pool_count())
	if not floe.is_empty():
		box.add_child(_label("  ·  ".join(floe), 17, Palette.c("text_dim")))
	box.add_child(_creatures(run.ball_count(), run.ball_kinds()))
	if run.layout and run.layout.par > 0:
		box.add_child(_tag_line("Par", "%d walls: three stars at par, two within %d more. Every wall counts, broken ones too." % [run.layout.par, Puzzles.STAR_SLACK], Palette.c("good")))
	if run.layout:
		box.add_child(_tag_line("Mittens", "%d. No upgrades: just you and the floe." % run.layout.lives, Palette.c("bad")))
	if run.versus:
		box.add_child(_tag_line("Turns", "Blue's first turn is one wall, then %d walls a turn each. A broken wall ends a turn at once, but costs no mitten." % Versus.TURN_WALLS, Palette.c("xp")))
		box.add_child(_tag_line("Score", "Each crew scores what its own walls pack, as a share of the ice that was left. When everyone is huddled, the most points wins.", Palette.c("good")))
	box.add_child(_spacer(6))
	box.add_child(_button("Start match" if run.versus else "Start", begin_pressed.emit, true))
	_focus_first(box)


## What is on a hand-made floe besides its creatures, as words.
static func _layout_features(floe: FloeLayout) -> Array[String]:
	var words: Array[String] = []
	var found := {}
	for value in floe.terrain:
		found[value] = true
	for pair in [[Grid.TERRAIN_POOL, "meltwater"], [Grid.TERRAIN_SLICK, "slick ice"], [Grid.TERRAIN_DRIFT, "drifts"],
			[Grid.TERRAIN_THIN, "thin ice"], [Grid.TERRAIN_FISH, "fish"]]:
		if found.has(pair[0]):
			words.append(pair[1])
	if not floe.igloos.is_empty():
		words.append("igloos")
	if not floe.holes.is_empty():
		words.append("breathing holes")
	if not words.is_empty():
		words[0] = words[0][0].to_upper() + words[0].substr(1)
	return words


## How the run differs from a plain one, for headings: its mode and difficulty.
static func _run_tags(run: Run) -> Array[String]:
	return ShareCard.tags(run)


## A "New" tag and what's new beside it, for the stage intro.
func _new_line(what: String) -> Control:
	return _tag_line("New", what, Palette.c("xp"))


## A small tag and a line of text beside it.
func _tag_line(tag_text: String, what: String, tag_color: Color) -> Control:
	var line := HBoxContainer.new()
	line.alignment = BoxContainer.ALIGNMENT_CENTER
	line.add_theme_constant_override("separation", 10)
	var tag := _caps(tag_text, tag_color)
	tag.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.add_child(tag)
	var text := _label(what, 17, Palette.c("text"))
	# A wrapping label has no width of its own: in a centred row it shrinks to one letter
	# per line and pushes the Start button off the screen. Give it its text's width, up to
	# what the row has left beside the tag, so long lines wrap and the tag stays beside them.
	var room := 560.0 - tag.get_minimum_size().x - 10.0
	var wide := UiStyle.body().get_string_size(text.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x + 12.0
	text.custom_minimum_size = Vector2(minf(wide, room), 0)
	line.add_child(text)
	return line


## Who's on the ice: each kind's picture and how many, from a stage's ball count and its kinds.
## `small` draws them smaller (the route cards).
func _creatures(ball_count: int, kinds_list: Array, small := false) -> Control:
	var counts := {}
	for i in ball_count:
		var kind: int = kinds_list[i] if i < kinds_list.size() else Ball.Kind.BASIC
		counts[kind] = counts.get(kind, 0) + 1
	var kinds := counts.keys()
	kinds.sort()
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12 if small else 28)
	var tall := 30.0 if small else 56.0
	for kind in kinds:
		var item := HBoxContainer.new()
		item.add_theme_constant_override("separation", 2 if small else 6)
		var picture := TextureRect.new()
		var texture := Sprites.icon(Sprites.for_kind(kind)[0], tall)
		if texture.get_width() > tall * 1.15:
			texture = Sprites.icon(Sprites.for_kind(kind)[0], tall * tall * 1.15 / texture.get_width())
		picture.texture = texture
		picture.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
		picture.custom_minimum_size = Vector2(texture.get_width(), tall + 4.0)
		picture.tooltip_text = Ball.KIND_LABELS[kind]
		picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
		item.add_child(picture)
		item.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var count := _label("×%d" % counts[kind], 20 if small else 34, Palette.c("text"))
		count.mouse_filter = Control.MOUSE_FILTER_IGNORE
		count.autowrap_mode = TextServer.AUTOWRAP_OFF
		count.size_flags_vertical = Control.SIZE_SHRINK_END
		item.add_child(count)
		row.add_child(item)
	return row


func show_clear(run: Run, breakdown: Dictionary, _tips_finished := false) -> void:
	var box := _open(520)
	box.add_child(_summary_caps(("%s cleared" % _stage_name(run.stage)), Palette.c("good")))
	box.add_child(_label("+%s" % Run.thousands(breakdown["total"]), 64, Palette.c("xp")))
	var under := HBoxContainer.new()
	under.alignment = BoxContainer.ALIGNMENT_CENTER
	under.add_theme_constant_override("separation", 18)
	under.add_child(_summary_caps("Score  %s" % Run.thousands(run.score)))
	under.add_child(_mittens(run.lives, run.max_lives()))
	box.add_child(under)
	if breakdown.get("goal", "") != "":
		if breakdown["goal_met"]:
			box.add_child(_summary_caps("Goal met  ·  %s  ·  bonus experience" % breakdown["goal"], Palette.c("good")))
			Audio.play("goal")
		else:
			box.add_child(_summary_caps("Goal missed  ·  %s" % breakdown["goal"]))
	if breakdown.get("route_pick", false):
		box.add_child(_summary_caps("The hard way  ·  an extra upgrade pick", Palette.c("good")))
	if run.boss() != "":
		box.add_child(_summary_caps("%s beaten" % StageTable.BOSSES[run.boss()]["name"], Palette.c("xp")))
	box.add_child(_spacer(8))
	if run.event_due():
		box.add_child(_button("Something on the ice", continue_pressed.emit, true))
	elif run.pending_levels > 0 and run.cards_between():
		box.add_child(_button("Pick upgrade", continue_pressed.emit, true))
	else:
		box.add_child(_button("Next stage", continue_pressed.emit, true))
	_focus_first(box)


## The routes to the next stage, one card each: the table's floe and the hard way (or the boss's
## floe alone). Arrows and Enter, or 1 and 2.
func show_route(run: Run) -> void:
	var box := _open(820)
	var options := run.routes()
	var next := run.stage + 1
	var heading := _stage_name(next) if StageTable.is_endless(next) else "Stage %d of %d" % [next, run.stage_count()]
	box.add_child(_caps("   ·   ".join(PackedStringArray([heading] + _run_tags(run)))))
	box.add_child(_label("Choose your floe" if options.size() > 1 else "Next floe", 40, Palette.c("text")))
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 26)
	for i in options.size():
		var card := _route_card(options[i], i, run.no_terrain)
		row.add_child(card)
		_cards.append(card)
	box.add_child(row)
	_card_action = func(index: int) -> void: route_pressed.emit(index)
	if options.size() > 1:
		box.add_child(_caps("The hard way pays an extra upgrade pick"))
	_focus_later(_cards[0])


## One route as a card: what kind of floe, who's on it, its hazards and mutators, and its reward.
func _route_card(plan: Dictionary, index: int, no_terrain: String) -> Button:
	var card := Button.new()
	card.custom_minimum_size = Vector2(360, 300)
	card.set_meta("route", index)
	card.pressed.connect(func() -> void: route_pressed.emit(index))
	_wire_sounds(card, true)
	var hard: bool = plan.get("route", 0) == 1
	var boss: String = plan.get("boss", "")
	var edge_color := Palette.c("bad") if boss != "" else (Palette.c("epic") if hard else Palette.c("common"))
	var edge := 11 if hard or boss != "" else 3
	for state in ["normal", "hover", "pressed", "hover_pressed"]:
		var style := StyleBoxFlat.new()
		style.skew = Vector2(UiStyle.SKEW * 0.3, 0)
		style.anti_aliasing = true
		style.bg_color = Palette.c("ink") if state == "normal" else Palette.c("ink").lerp(Palette.c("background"), 0.6)
		style.border_color = edge_color
		style.border_width_top = edge
		card.add_theme_stylebox_override(state, style)
	card.add_theme_stylebox_override("focus", UiStyle.slab(Palette.c("focus"), Color.TRANSPARENT, 0, 3, 6.0, UiStyle.SKEW * 0.3))
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side in ["left", "right", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 20)
	margin.add_theme_constant_override("margin_top", 12 + edge)
	card.add_child(margin)
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 10)
	margin.add_child(box)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 10)
	top.add_child(KeyCap.new(str(index + 1)))
	var kind_text := "Boss" if boss != "" else ("The hard way" if hard else "The usual floe")
	var kind_label := _caps(kind_text, edge_color)
	kind_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top.add_child(kind_label)
	box.add_child(top)
	var title: String = StageTable.BOSSES[boss]["name"] if boss != "" else FloeShape.label(plan["shape"])
	var name_label := _label(title, 26, Palette.c("text"))
	name_label.add_theme_font_size_override("font_size", 22)
	box.add_child(name_label)
	box.add_child(_creatures(plan["balls"], plan["kinds"], true))
	var features := _floe_features(plan, plan["shape"], plan.get("pools", 0), no_terrain)
	if boss == "" and plan["shape"] != FloeShape.OPEN and not features.is_empty():
		features.remove_at(0)  # the shape is the card's title
	if not features.is_empty():
		box.add_child(_label("  ·  ".join(features), 15, Palette.c("text_dim")))
	for id in plan.get("mutators", []):
		box.add_child(_caps(StageTable.MUTATORS[id]["name"], Palette.c("epic")))
	if plan.get("reward", "") == "pick":
		box.add_child(_caps("Reward  ·  +1 upgrade pick", Palette.c("good")))
	for child in box.get_children():
		child.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if child is Label:
			(child as Label).horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
			(child as Label).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			child.custom_minimum_size.x = 310
	return card


## The event between stages (Run.event): a trading post, a gamble or an elder. Esc moves on.
func show_event(run: Run) -> void:
	var box := _open(900)
	var leave := func() -> void: leave_pressed.emit()
	match run.event:
		"trader":
			box.add_child(_label("Trading post", 40, Palette.c("xp")))
			box.add_child(_label("A fishing camp trades upgrades for fish. You have %d fish." % run.fish, 18, Palette.c("text")))
			var row := HBoxContainer.new()
			row.alignment = BoxContainer.ALIGNMENT_CENTER
			row.add_theme_constant_override("separation", 22)
			for i in run.event_offer.size():
				var id := run.event_offer[i]
				var column := VBoxContainer.new()
				column.add_theme_constant_override("separation", 8)
				var price := Run.fish_price(id)
				var card := _card(Upgrades.find(id), run.stacks(id), i, "", Upgrades.change_text(id, run.stacks(id), run), run,
					func() -> void: trade_pressed.emit(i))
				card.set_meta("price", price)
				var afford := run.fish >= price
				if not afford:
					card.modulate = Color(1, 1, 1, 0.55)
				column.add_child(card)
				_cards.append(card)
				var price_label := _caps("%d fish%s" % [price, "" if afford else "  ·  too few"], Palette.c("good") if afford else Palette.c("text_dim"))
				column.add_child(price_label)
				row.add_child(column)
			box.add_child(row)
			_card_action = func(index: int) -> void: trade_pressed.emit(index)
		"gamble":
			box.add_child(_label("A gamble", 40, Palette.c("xp")))
			box.add_child(_label("A walrus offers an Epic upgrade for one of your mittens.", 18, Palette.c("text")))
			var row := HBoxContainer.new()
			row.alignment = BoxContainer.ALIGNMENT_CENTER
			row.add_theme_constant_override("separation", 22)
			var id := run.event_offer[0]
			var card := _card(Upgrades.find(id), run.stacks(id), 0, "", Upgrades.change_text(id, run.stacks(id), run), run,
				func() -> void: gamble_pressed.emit())
			_cards.append(card)
			row.add_child(card)
			box.add_child(row)
			var under := HBoxContainer.new()
			under.alignment = BoxContainer.ALIGNMENT_CENTER
			under.add_theme_constant_override("separation", 14)
			under.add_child(_caps("Costs a mitten", Palette.c("bad")))
			under.add_child(_mittens(run.lives, run.max_lives()))
			box.add_child(under)
			_card_action = func(_index: int) -> void: gamble_pressed.emit()
		"elder":
			box.add_child(_label("The elder", 40, Palette.c("xp")))
			box.add_child(_label("An old emperor will take back an upgrade you hold, and teach you a level's worth in return: you pick again.", 18, Palette.c("text")))
			var grid := GridContainer.new()
			grid.columns = 3
			grid.add_theme_constant_override("h_separation", 14)
			grid.add_theme_constant_override("v_separation", 10)
			for upgrade in Upgrades.ALL:
				var id: String = upgrade["id"]
				if not run.has(id):
					continue
				var owned := run.stacks(id)
				var button := _button(upgrade["name"] + ("  ×%d" % owned if owned > 1 else ""), elder_pressed.emit.bind(id), false, 270)
				button.set_meta("upgrade", id)
				grid.add_child(button)
			var center := CenterContainer.new()
			center.add_child(grid)
			box.add_child(center)
	box.add_child(_spacer(4))
	var leave_button := _button("Move on", leave)
	box.add_child(leave_button)
	_back_action = leave
	if not _cards.is_empty():
		_focus_later(_cards[0])
	else:
		var first: Control = null
		for node in box.find_children("*", "Button", true, false):
			first = node
			break
		_focus_later(first if first else leave_button)


func show_pick(run: Run) -> void:
	var box := _open(900)
	var title := "Upgrade" if run.pending_levels <= 1 else "Upgrade  ·  %d" % run.pending_levels
	box.add_child(_label(title, 40, Palette.c("xp")))
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 22)
	var held := run.actives()
	for i in run.offer.size():
		var replaces := ""
		var id := run.offer[i]
		if Upgrades.is_active(id) and not run.has(id) and held.size() >= run.active_slots():
			replaces = Upgrades.find(held[0])["name"]  # the oldest goes when the slots are full
		if Upgrades.is_evolution(id):
			var names: Array[String] = []
			for need in Upgrades.find(id)["needs"]:
				names.append(Upgrades.find(need)["name"])
			replaces = " and ".join(names)
		var column := VBoxContainer.new()
		column.add_theme_constant_override("separation", 8)
		var change := Upgrades.change_text(run.offer[i], run.stacks(run.offer[i]), run)
		var card := _card(Upgrades.find(run.offer[i]), run.stacks(run.offer[i]), i, replaces, change, run)
		column.add_child(card)
		_cards.append(card)
		if run.banishes_left > 0:
			var banish := _button("Banish", banish_pressed.emit.bind(i), false, 250)
			banish.custom_minimum_size.y = 36
			banish.set_meta("banish", run.offer[i])
			column.add_child(banish)
		row.add_child(column)
	box.add_child(row)
	if run.banishes_left > 0:
		box.add_child(_caps("Banish takes a card out of this run for good  ·  %d left  ·  B" % run.banishes_left))
	box.add_child(_spacer(4))
	var reroll := _button("Reroll  %d" % run.rerolls_left, reroll_pressed.emit)
	reroll.disabled = run.rerolls_left <= 0
	if reroll.disabled:
		reroll.focus_mode = Control.FOCUS_NONE
	box.add_child(reroll)
	if not _cards.is_empty():
		_focus_later(_cards[0])


## The end of a run. `rewards` (Progress.finish_run): the field notes it earned and what it
## unlocked.
func show_end(run: Run, victory: bool, best_score: int, new_best: bool, rewards := {}) -> void:
	# A victory's veil is light, like the title's: the colony is gathering behind it.
	var box := _open(560, 0.5 if victory else 0.85)
	box.add_child(_summary_caps("   ·   ".join(PackedStringArray([_stage_name(run.stage)] + _run_tags(run)))))
	if victory:
		box.add_child(_label("Iced in", 60, Palette.c("good")))
	else:
		box.add_child(_label("Out of mittens", 52, Palette.c("bad")))
	box.add_child(_label(Run.thousands(run.score), 40, Palette.c("text")))
	if new_best:
		box.add_child(_summary_caps("New best", Palette.c("xp")))
	elif best_score > 0:
		box.add_child(_summary_caps("Best  %s" % Run.thousands(best_score)))
	if rewards.get("notes", 0) > 0:
		box.add_child(_summary_caps("+%d field notes   ·   spend them at the camp" % rewards["notes"], Palette.c("good")))
	for unlocked in rewards.get("unlocked", []):
		box.add_child(_summary_caps("Unlocked   ·   " + unlocked, Palette.c("xp")))
	var seed_row := _seed_row(run)
	seed_row.add_child(_share_button(run, victory))
	box.add_child(seed_row)
	box.add_child(_spacer(8))
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 20)
	if victory:
		buttons.add_child(_button("Endless", endless_pressed.emit, true, 180))
	buttons.add_child(_button("Play again", again_pressed.emit, not victory, 180))
	if can_watch:
		buttons.add_child(_button("Watch replay", watch_pressed.emit, false, 190))
	buttons.add_child(_button("Title", title_pressed.emit, false, 180))
	box.add_child(buttons)
	_focus_first(buttons)


## The end of a one-floe mode. `result` (main.gd): cleared, walls; for a puzzle, its stars, the
## best before and whether this beat it.
func show_floe_result(run: Run, result: Dictionary) -> void:
	var box := _open(600)
	var cleared: bool = result["cleared"]
	var walls: int = result["walls"]
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 16)
	match run.mode:
		"puzzle":
			box.add_child(_summary_caps("Puzzle %d of %d   ·   %s" % [run.puzzle + 1, Puzzles.count(), Puzzles.puzzle_name(run.puzzle)]))
			box.add_child(_label("Huddled!" if cleared else "Out of mittens", 56, Palette.c("good") if cleared else Palette.c("bad")))
			var stars: int = result.get("stars", 0)
			box.add_child(StarRow.new(stars, 40.0))
			box.add_child(_summary_caps("%d of 3 stars   ·   walls %d   ·   par %d" % [stars, walls, Puzzles.par(run.puzzle)], Palette.c("xp") if stars > 0 else Color.TRANSPARENT))
			var best: Dictionary = result.get("best", {})
			if result.get("new_best", false):
				box.add_child(_summary_caps("New best", Palette.c("xp")))
			elif not best.is_empty():
				box.add_child(_summary_caps("Best  %d stars in %d walls" % [best["stars"], best["walls"]]))
			var next := run.puzzle + 1
			if cleared and next < Puzzles.count():
				buttons.add_child(_button("Next puzzle", puzzle_pressed.emit.bind(next), true, 200))
			buttons.add_child(_button("Retry", again_pressed.emit, not cleared or next >= Puzzles.count(), 160))
			buttons.add_child(_button("Puzzles", title_pressed.emit, false, 160))
		"custom":
			box.add_child(_summary_caps("Your floe   ·   test play"))
			box.add_child(_label("Huddled!" if cleared else "Out of mittens", 56, Palette.c("good") if cleared else Palette.c("bad")))
			var par := run.layout.par
			var line := "Walls %d" % walls + ("   ·   par %d" % par if par > 0 else "")
			if cleared and par > 0:
				line += "   ·   %d stars" % Puzzles.stars(par, walls)
			box.add_child(_summary_caps(line))
			buttons.add_child(_button("Back to editor", title_pressed.emit, true, 220))
			buttons.add_child(_button("Retry", again_pressed.emit, false, 160))
		"versus":
			var versus := run.versus
			var winner := versus.winner()
			box.add_child(_summary_caps("Hot-seat versus   ·   %d turns" % versus.turns))
			var headline := "A draw" if winner < 0 else "%s wins" % Versus.player_name(winner)
			box.add_child(_label(headline, 52, Palette.c("text") if winner < 0 else Palette.c("half_a" if winner == 0 else "half_b")))
			var scores := HBoxContainer.new()
			scores.alignment = BoxContainer.ALIGNMENT_CENTER
			scores.add_theme_constant_override("separation", 48)
			for player in 2:
				var column := VBoxContainer.new()
				column.add_child(_summary_caps(Versus.player_name(player), Palette.c("half_a" if player == 0 else "half_b")))
				column.add_child(_label(Run.thousands(versus.scores[player]), 36, Palette.c("half_a" if player == 0 else "half_b")))
				column.add_child(_summary_caps("walls %d   ·   broken %d" % [versus.walls[player], versus.breaks[player]]))
				scores.add_child(column)
			box.add_child(scores)
			buttons.add_child(_button("Rematch", versus_pressed.emit, true, 180))
			buttons.add_child(_button("Same floe", again_pressed.emit, false, 180))
			buttons.add_child(_button("Title", title_pressed.emit, false, 160))
	box.add_child(_spacer(8))
	box.add_child(buttons)
	_focus_first(buttons)


func show_pause(run: Run) -> void:
	var box := _open(480)
	box.add_child(_label("Paused", 44, Palette.c("text")))
	var where := _stage_name(run.stage) if run.is_endless_stage() else "Stage %d of %d" % [run.stage, run.stage_count()]
	match run.mode:
		"puzzle": where = "Puzzle %d  ·  %s   ·   walls %d  ·  par %d" % [run.puzzle + 1, Puzzles.puzzle_name(run.puzzle), run.board.walls_started, Puzzles.par(run.puzzle)]
		"custom": where = "Your floe   ·   walls %d" % run.board.walls_started
		"versus": where = "Versus   ·   %s %s   ·   %s %s" % [Versus.NAMES[0], Run.thousands(run.versus.scores[0]), Versus.NAMES[1], Run.thousands(run.versus.scores[1])]
	if run.is_one_floe():
		box.add_child(_caps(where))
	else:
		box.add_child(_caps("%s   ·   %s" % [where, Run.thousands(run.score)]))
	box.add_child(_spacer(6))
	box.add_child(_button("Resume", resume_pressed.emit, true))
	box.add_child(_button("Settings", settings_pressed.emit))
	box.add_child(_confirm_button("Restart floe" if run.is_one_floe() else "Restart run", "Restart?", restart_pressed.emit))
	var quit_text: String = {"puzzle": "Quit to puzzles", "custom": "Back to editor"}.get(run.mode, "Quit to title")
	box.add_child(_confirm_button(quit_text, "Quit?", title_pressed.emit))
	if not run.is_one_floe():
		box.add_child(_build_view(run))
		box.add_child(_seed_row(run))
	_back_action = resume_pressed.emit
	_focus_first(box)


## The upgrades held, two to a row, with their stacks; empty before the first pick.
func _build_view(run: Run) -> Control:
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 28)
	grid.add_theme_constant_override("v_separation", 4)
	for upgrade in Upgrades.ALL:
		var owned := run.stacks(upgrade["id"])
		if owned <= 0:
			continue
		var text: String = upgrade["name"] + ("  ×%d" % owned if owned > 1 else "")
		grid.add_child(_caps(text, _rarity_color(upgrade["rarity"])))
	var center := CenterContainer.new()
	center.add_child(grid)
	return center


## The run's seed, and a button that copies it to share.
func _seed_row(run: Run) -> Control:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 14)
	var label := _summary_caps("Seed  %d" % run.run_seed)
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(label)
	var copy := _button("Copy", func() -> void: pass, false, 90)
	copy.custom_minimum_size.y = 34
	copy.pressed.connect(func() -> void:
		DisplayServer.clipboard_set(str(run.run_seed))
		copy.text = "Copied")
	row.add_child(copy)
	return row


## Share card: draws the run's card (ShareCard, ShareCardView) and saves it, a download on the
## web; the button then says where it went.
func _share_button(run: Run, victory: bool) -> Button:
	var button := _button("Share card", func() -> void: pass, false, 170)
	button.custom_minimum_size.y = 34
	button.set_meta("share", true)
	button.pressed.connect(func() -> void:
		button.disabled = true
		button.text = "Drawing..."
		var image: Image = await ShareCardView.render(self, ShareCard.content(run, victory))
		var where := ShareCard.save(image, ShareCard.file_name(run))
		if not is_instance_valid(button):
			return
		button.disabled = false
		button.text = "Saved" if where != "" else "Couldn't save"
		button.tooltip_text = where
		last_share = where)
	return button


## Where the last share card went ("" before one is made), for the test state and the tour.
var last_share := ""


# --- The floe editor's panel -----------------------------------------------------------------------

## The floe editor's panel, docked at the right with the board beside it (no veil): the tools,
## the creature to place, the rules, what stops the floe being played, test play and share codes.
func show_editor(editor: Node) -> void:
	var box := _open_side(EDITOR_PANEL_WIDTH)
	box.add_child(_label("Floe editor", 26, Palette.c("text")))
	box.add_child(_panel_caps("Click paints  ·  right-click erases"))
	var status := _label("", 14, Palette.c("text_dim"))
	var group := ButtonGroup.new()
	var tools := {}
	var labels := {"igloo": "Igloo", "hole": "Hole", "erase": "Eraser", "creature": "Creature"}
	for id in FloeLayout.BRUSHES:
		labels[id] = FloeLayout.BRUSHES[id]["label"]
	# Each control that shows the floe's rules, to show them again when a code loads.
	var showers: Array[Callable] = []
	var name_field := LineEdit.new()
	var refresh := func() -> void:
		if tools.has(editor.tool):
			tools[editor.tool].set_pressed_no_signal(true)
		for show in showers:
			show.call()
		if name_field.text != editor.layout.name:
			name_field.text = editor.layout.name
		var problems: Array[String] = editor.layout.problems()
		var tool_name: String = labels.get(editor.tool, editor.tool)
		if editor.tool == "creature":
			tool_name = Ball.KIND_LABELS[editor.kind]
		if problems.is_empty():
			status.text = "%s.  Ready to test." % tool_name
			status.add_theme_color_override("font_color", Palette.c("good"))
		else:
			status.text = "%s.  %s" % [tool_name, problems[0]]
			status.add_theme_color_override("font_color", Palette.c("text_dim"))
	_editor_refresh = refresh
	if not editor.changed.is_connected(_on_editor_changed):
		editor.changed.connect(_on_editor_changed)
	# The tools, three to a row: ground, terrain, then the pieces.
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 5)
	grid.add_theme_constant_override("v_separation", 5)
	for id in ["ice", "snow", "sea", "pool", "slick", "drift", "thin", "fish", "igloo", "hole", "creature", "erase"]:
		var tool_button := _tool_button(labels[id], group)
		tool_button.set_meta("tool", id)
		tool_button.pressed.connect(func() -> void:
			editor.tool = id
			refresh.call())
		grid.add_child(tool_button)
		tools[id] = tool_button
	box.add_child(grid)
	box.add_child(_panel_caps("Creature  ·  Space turns it"))
	var creature_row := HBoxContainer.new()
	creature_row.add_theme_constant_override("separation", 5)
	var kind_labels: Array = []
	for kind in Ball.Kind.size():
		kind_labels.append(Ball.KIND_LABELS[kind])
	var kind_button := _stepper(creature_row, kind_labels, func() -> int: return editor.kind,
		func(index: int) -> void:
			editor.kind = index
			editor.tool = "creature"
			refresh.call())
	_compact(kind_button, 0)
	kind_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	kind_button.set_meta("setting", "kind")
	var brush_button := _stepper(creature_row, ["Brush 1", "Brush 3"], func() -> int: return 0 if editor.brush_size == 1 else 1,
		func(index: int) -> void: editor.brush_size = 1 if index == 0 else 3)
	_compact(brush_button, 100)
	brush_button.set_meta("setting", "brush")
	box.add_child(creature_row)
	box.add_child(_caps("Rules"))
	var rules := GridContainer.new()
	rules.columns = 2
	rules.add_theme_constant_override("h_separation", 5)
	rules.add_theme_constant_override("v_separation", 5)
	var limit_labels: Array = EDITOR_LIMITS.map(func(v: float) -> String: return "Limit " + Run.percent(v))
	showers.append(_rule_stepper(rules, "limit", limit_labels, func() -> int:
		var best := 0
		for i in EDITOR_LIMITS.size():
			if absf(EDITOR_LIMITS[i] - editor.layout.limit) < absf(EDITOR_LIMITS[best] - editor.layout.limit):
				best = i
		return best,
		func(index: int) -> void:
			editor.layout.limit = EDITOR_LIMITS[index]
			editor.rules_changed()))
	var speeds: Array = []
	for i in 11:
		speeds.append("Speed %.1f×" % (0.6 + 0.1 * i))
	showers.append(_rule_stepper(rules, "speed", speeds, func() -> int: return clampi(roundi((editor.layout.speed - 0.6) / 0.1), 0, 10),
		func(index: int) -> void:
			editor.layout.speed = snappedf(0.6 + 0.1 * index, 0.01)
			editor.rules_changed()))
	var mittens: Array = []
	for i in range(FloeLayout.LIVES_RANGE.x, FloeLayout.LIVES_RANGE.y + 1):
		mittens.append("Mittens %d" % i)
	showers.append(_rule_stepper(rules, "lives", mittens, func() -> int: return editor.layout.lives - FloeLayout.LIVES_RANGE.x,
		func(index: int) -> void:
			editor.layout.lives = FloeLayout.LIVES_RANGE.x + index
			editor.rules_changed()))
	var pars: Array = ["No par"]
	for i in range(1, FloeLayout.PAR_MAX + 1):
		pars.append("Par %d" % i)
	showers.append(_rule_stepper(rules, "par", pars, func() -> int: return editor.layout.par,
		func(index: int) -> void:
			editor.layout.par = index
			editor.rules_changed()))
	box.add_child(rules)
	name_field.placeholder_text = "Name your floe"
	name_field.max_length = FloeLayout.MAX_NAME
	name_field.text = editor.layout.name
	name_field.custom_minimum_size = Vector2(0, 36)
	name_field.add_theme_font_size_override("font_size", 16)
	name_field.set_meta("setting", "floe_name")
	name_field.text_changed.connect(func(text: String) -> void: editor.layout.name = text)
	box.add_child(name_field)
	box.add_child(status)
	var play_row := HBoxContainer.new()
	play_row.add_theme_constant_override("separation", 5)
	var test := _button("Test play", editor_test_pressed.emit, true, 0)
	test.custom_minimum_size.y = 44
	test.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	play_row.add_child(test)
	var back := func() -> void:
		Audio.play("ui_back")
		editor_closed.emit()
	var back_button := _small_button("Back", back, 128)
	back_button.custom_minimum_size.y = 44
	play_row.add_child(back_button)
	box.add_child(play_row)
	box.add_child(_caps("Share"))
	var code_field := LineEdit.new()
	code_field.placeholder_text = "Paste a floe code"
	code_field.custom_minimum_size = Vector2(0, 36)
	code_field.add_theme_font_size_override("font_size", 14)
	code_field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	code_field.set_meta("setting", "floe_code")
	var load := func() -> void:
		var floe := FloeLayout.from_code(code_field.text)
		if floe == null:
			Audio.play("blocked")
			status.text = "That isn't a floe code."
			status.add_theme_color_override("font_color", Palette.c("bad"))
			return
		Audio.play("ui_select")
		editor.load_layout(floe)
		refresh.call()
	code_field.text_submitted.connect(func(_text: String) -> void: load.call())
	var load_row := HBoxContainer.new()
	load_row.add_theme_constant_override("separation", 5)
	load_row.add_child(code_field)
	load_row.add_child(_small_button("Load", load, 90))
	box.add_child(load_row)
	var share_row := HBoxContainer.new()
	share_row.add_theme_constant_override("separation", 5)
	var copy := _small_button("Copy code", func() -> void: pass, 0)
	copy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	copy.pressed.connect(func() -> void:
		var code: String = editor.layout.to_code()
		DisplayServer.clipboard_set(code)
		code_field.text = code
		copy.text = "Copied")
	share_row.add_child(copy)
	var undo := _small_button("Undo", func() -> void: Audio.play("ui_back" if editor.undo() else "blocked"), 0)
	undo.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	share_row.add_child(undo)
	var clear := _confirm_button("Clear floe", "Clear?", func() -> void:
		editor.clear_floe()
		refresh.call())
	_compact(clear, 0)
	clear.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	share_row.add_child(clear)
	box.add_child(share_row)
	_back_action = back
	refresh.call()
	_focus_later(tools.get(editor.tool, tools["snow"]))


func _on_editor_changed() -> void:
	if _editor_refresh.is_valid() and _root.visible:
		_editor_refresh.call()


## Spaced capitals that wrap to the editor panel's width.
func _panel_caps(text: String) -> Label:
	var label := _caps(text)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return label


## A tool in the editor: one of a group, pressed while it's the one in use.
func _tool_button(text: String, group: ButtonGroup) -> Button:
	var button := _small_button(text, func() -> void: pass, 0)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.toggle_mode = true
	button.button_group = group
	return button


## A shorter button for the editor's panel.
func _small_button(text: String, action: Callable, width: float) -> Button:
	var button := _button(text, action, false, width)
	_compact(button, width)
	return button


## Shrinks a button to the editor panel's size.
static func _compact(button: Button, width: float) -> void:
	button.custom_minimum_size = Vector2(width, 34)
	button.add_theme_font_size_override("font_size", 14)
	# The panel's width sets the buttons', never the other way round.
	button.clip_text = true
	button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS


## One of the editor's rules, as a stepper in its grid. Returns what shows its value again.
func _rule_stepper(grid: GridContainer, key: String, labels: Array, get_index: Callable, set_index: Callable) -> Callable:
	var row := HBoxContainer.new()
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var button := _stepper(row, labels, get_index, set_index)
	_compact(button, 0)
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.set_meta("setting", key)
	grid.add_child(row)
	return func() -> void: button.text = labels[maxi(0, get_index.call())]


## Clears the screen for a panel docked at the right, with no veil: the field beside it stays
## clickable. Returns the panel's content box.
func _open_side(width: float) -> VBoxContainer:
	hide_all()
	_root.visible = true
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_opened_at = _clock
	var panel := ColorRect.new()
	panel.color = Color(Palette.c("veil"), 0.9)
	panel.anchor_left = 1.0
	panel.anchor_right = 1.0
	panel.anchor_bottom = 1.0
	panel.offset_left = -width
	_root.add_child(panel)
	var scroll := ScrollContainer.new()
	scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	panel.add_child(scroll)
	var margin := MarginContainer.new()
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 10)
	scroll.add_child(margin)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	margin.add_child(box)
	return box


## Two columns of settings (sound and pace on the left, how it looks and reads on the right), so
## the screen fits at 720 px tall; one column, scrolling, when larger text leaves no room for two.
func show_settings() -> void:
	var box := _open(1000, 0.9)
	box.add_theme_constant_override("separation", 10)
	box.add_child(_label("Settings", 36, Palette.c("text")))
	box.add_child(_spacer(4))
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 56)
	box.add_child(columns)
	var shown: Array[Dictionary] = []
	for entry in Settings.SCHEMA:
		if not entry.get("hidden", false):
			shown.append(entry)
	var first: Control = null
	var column_count := 2 if _room() >= SETTINGS_TWO_COLUMNS else 1
	var half := ceili(shown.size() / float(column_count))
	for c in column_count:
		var column := VBoxContainer.new()
		column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		column.add_theme_constant_override("separation", 10)
		columns.add_child(column)
		for i in range(c * half, mini(shown.size(), (c + 1) * half)):
			var control := _setting_row(column, shown[i])
			if first == null:
				first = control
	if not Settings.storage_ok:
		box.add_child(_label("This browser won't save settings.", 15, Palette.c("bad")))
	box.add_child(_spacer(6))
	box.add_child(_button("Back", _close_settings))
	_back_action = _close_settings
	_focus_later(first)


func _close_settings() -> void:
	Audio.play("ui_back")
	settings_closed.emit()


## One setting from the schema: a slider for a volume, a switch for an option.
func _setting_row(box: VBoxContainer, entry: Dictionary) -> Control:
	var key: String = entry["key"]
	var current: Variant = Settings.value(key)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 16)
	var name_label := _label(entry["label"], 18, Palette.c("text"))
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	name_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(name_label)
	box.add_child(row)
	if entry["default"] is float:
		name_label.size_flags_horizontal = Control.SIZE_FILL
		name_label.custom_minimum_size = Vector2(120, 0)
		var slider := HSlider.new()
		slider.set_meta("setting", key)
		slider.min_value = roundf(entry.get("min", 0.0) * 100.0)
		slider.max_value = 100
		slider.step = roundf(entry.get("step", 0.05) * 100.0)
		slider.value = roundf(current * 100.0)
		slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		slider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		slider.custom_minimum_size = Vector2(0, 28)
		var value_label := _label("%d" % roundi(current * 100.0), 18, Palette.c("text_dim"))
		value_label.custom_minimum_size = Vector2(44, 0)
		value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		value_label.autowrap_mode = TextServer.AUTOWRAP_OFF
		slider.value_changed.connect(func(v: float) -> void:
			value_label.text = "%d" % roundi(v)
			Settings.set_value(key, v / 100.0)
			Audio.play("ui_move"))
		_wire_sounds(slider, false)
		# The slider's own focus ring is faint, so its name lights up too.
		slider.focus_entered.connect(func() -> void: name_label.add_theme_color_override("font_color", Palette.c("xp")))
		slider.focus_exited.connect(func() -> void: name_label.add_theme_color_override("font_color", Palette.c("text")))
		row.add_child(slider)
		row.add_child(value_label)
		return slider
	if entry.has("options"):
		return _choice_row(row, entry)
	# An option: an On/Off switch on the right.
	var toggle := Button.new()
	toggle.set_meta("setting", key)
	toggle.toggle_mode = true
	toggle.button_pressed = current
	toggle.custom_minimum_size = Vector2(84, 36)
	toggle.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var show_state := func(on: bool) -> void:
		toggle.text = "On" if on else "Off"
		var color := Palette.c("good") if on else Palette.c("text_dim")
		for color_name in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
			toggle.add_theme_color_override(color_name, color)
	show_state.call(current)
	toggle.toggled.connect(func(on: bool) -> void:
		show_state.call(on)
		Settings.set_value(key, on)
		Audio.play("ui_select"))
	_wire_sounds(toggle, false)
	row.add_child(toggle)
	return toggle


## A choice: a stepper (_stepper) showing the chosen option's name. `on_change` runs after each step.
func _choice_row(row: HBoxContainer, entry: Dictionary, on_change := Callable()) -> Button:
	var key: String = entry["key"]
	var options: Array = entry["options"]
	var button := _stepper(row, entry["option_labels"], func() -> int: return options.find(Settings.value(key)),
		func(index: int) -> void:
			Settings.set_value(key, options[index])
			if on_change.is_valid():
				on_change.call())
	button.set_meta("setting", key)
	return button


## A value that steps through `labels`, between a ‹ button (back) and a › button (on), all three
## added to `row`: `get_index` says which is chosen, `set_index` chooses one. Returns the value's
## button, the one that takes focus: Left and Right (or a right-click) step it back and on, and
## clicking it or pressing Enter steps on. The arrows are for the pointer and never take focus, so
## keys and pads move between values as before. The caller sizes the value's button; the arrows
## follow its height, font size and horizontal sizing (_fit_stepper).
func _stepper(row: HBoxContainer, labels: Array, get_index: Callable, set_index: Callable) -> Button:
	var holder := HBoxContainer.new()
	holder.add_theme_constant_override("separation", STEPPER_GAP)
	holder.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var button := Button.new()
	button.custom_minimum_size = Vector2(200, 36)
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var show_value := func() -> void:
		button.text = labels[maxi(0, get_index.call())]
	var step := func(by: int) -> void:
		set_index.call(posmod(maxi(0, get_index.call()) + by, labels.size()))
		show_value.call()
		Audio.play("ui_select")
	show_value.call()
	var arrows: Array[Button] = []
	for by in [-1, 1]:
		var arrow := Button.new()
		arrow.text = "‹" if by < 0 else "›"
		arrow.focus_mode = Control.FOCUS_NONE
		arrow.size_flags_vertical = Control.SIZE_FILL
		arrow.custom_minimum_size = Vector2(STEPPER_ARROW, 0)
		arrow.tooltip_text = "Previous" if by < 0 else "Next"
		arrow.set_meta("step", by)
		arrow.pressed.connect(step.bind(by))
		arrows.append(arrow)
	holder.add_child(arrows[0])
	holder.add_child(button)
	holder.add_child(arrows[1])
	row.add_child(holder)
	_fit_stepper.call_deferred(holder, button, arrows)
	button.pressed.connect(step.bind(1))
	button.gui_input.connect(func(event: InputEvent) -> void:
		var by := 0
		if event.is_action_pressed("ui_left"):
			by = -1
		elif event.is_action_pressed("ui_right"):
			by = 1
		elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT:
			by = -1
		if by != 0:
			button.accept_event()
			step.call(by))
	_wire_sounds(button, false)
	return button


## Once the caller has sized a stepper's value button: the holder takes its horizontal sizing (so
## a value set to fill its row still does, arrows included), the arrows its font size and its
## setting key (for the test state), and compact arrows are narrower.
func _fit_stepper(holder: HBoxContainer, button: Button, arrows: Array[Button]) -> void:
	if not is_instance_valid(holder):
		return
	holder.size_flags_horizontal = button.size_flags_horizontal
	var compact := button.custom_minimum_size.y <= 34.0
	for arrow in arrows:
		if button.has_theme_font_size_override("font_size"):
			arrow.add_theme_font_size_override("font_size", button.get_theme_font_size("font_size"))
		if compact:
			# The button's own side margins would hold it wider than its arrow needs.
			arrow.custom_minimum_size.x = STEPPER_ARROW_COMPACT
			for style_name in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
				var style := arrow.get_theme_stylebox(style_name).duplicate() as StyleBox
				style.content_margin_left = 0.0
				style.content_margin_right = 0.0
				arrow.add_theme_stylebox_override(style_name, style)
		if button.has_meta("setting"):
			arrow.set_meta("setting_step", button.get_meta("setting"))


## "Stage 7", or "Endless 3" for stage 15.
static func _stage_name(number: int) -> String:
	if StageTable.is_endless(number):
		return "Endless %d" % (number - StageTable.count())
	return "Stage %d" % number


func _unhandled_input(event: InputEvent) -> void:
	if not _root.visible:
		return
	if event.is_action_pressed("ui_cancel") and _back_action.is_valid():
		get_viewport().set_input_as_handled()
		_back_action.call()
		return
	if _cards.is_empty() or not (event is InputEventKey and event.pressed and not event.echo):
		return
	var index := -1
	match event.keycode:
		KEY_1: index = 0
		KEY_2: index = 1
		KEY_3: index = 2
	if _card_action.is_valid():
		if index >= 0 and index < _cards.size():
			get_viewport().set_input_as_handled()
			_card_action.call(index)
		return
	match event.keycode:
		KEY_R:
			get_viewport().set_input_as_handled()
			Audio.play("ui_select")
			reroll_pressed.emit()
			return
		KEY_B:
			# Banishes the card with focus (or under its Banish button).
			get_viewport().set_input_as_handled()
			var focused := get_viewport().gui_get_focus_owner()
			for i in _cards.size():
				if focused and (focused == _cards[i] or _cards[i].get_parent().is_ancestor_of(focused)):
					banish_pressed.emit(i)
					return
			Audio.play("blocked")
			return
	if index >= 0 and index < _cards.size():
		get_viewport().set_input_as_handled()
		pick_pressed.emit(index)


## Clears the screen and lays a veil over the sea; returns the centred content box.
func _open(width: float, dim := 0.85) -> VBoxContainer:
	hide_all()
	_root.visible = true
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_opened_at = _clock
	var shade := ColorRect.new()
	shade.color = Color(Palette.c("veil"), dim)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(shade)
	# Centred in the window, scrolling if it's taller (large text on a small window).
	var scroll := ScrollContainer.new()
	scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	_root.add_child(scroll)
	var center := CenterContainer.new()
	center.custom_minimum_size = _root.size
	scroll.add_child(center)
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(minf(width, _room()), 0)
	box.add_theme_constant_override("separation", 14)
	center.add_child(box)
	return box


## The width a screen's content can take: the window in the root's units, less a margin.
func _room() -> float:
	return _root.size.x - 2.0 * ROOM_MARGIN


## Text; from 26 px up it's a heading, in capitals.
func _label(text: String, size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color(Palette.c("ink"), 0.5))
	label.add_theme_constant_override("outline_size", 4 if size < 26 else 8)
	if size >= 26:
		label.add_theme_font_override("font", UiStyle.heading())
		label.uppercase = true
	return label


## A small label in spaced capitals.
func _caps(text: String, color := Color.TRANSPARENT) -> Label:
	var label := _label(text, 13, Palette.c("text_dim") if color == Color.TRANSPARENT else color)
	label.uppercase = true
	label.autowrap_mode = TextServer.AUTOWRAP_OFF
	label.add_theme_font_override("font", UiStyle.caps())
	return label


## A line of a results screen (a stage cleared, a run's end, a floe's result): spaced capitals,
## larger and in the text colour, with a heavier outline, so they read over the sea through the
## veil (the dim teal of _caps was close to the water's).
func _summary_caps(text: String, color := Color.TRANSPARENT) -> Label:
	var label := _caps(text, Palette.c("text") if color == Color.TRANSPARENT else color)
	label.add_theme_font_size_override("font_size", SUMMARY_CAPS_SIZE)
	label.add_theme_color_override("font_outline_color", Color(Palette.c("ink"), 0.85))
	label.add_theme_constant_override("outline_size", 6)
	return label


## A row of mittens: `held` red ones, then empty ones up to `cap`.
func _mittens(held: int, cap: int) -> Control:
	var row := Control.new()
	var count := maxi(cap, held)
	row.custom_minimum_size = Vector2(count * 22.0, 22.0)
	row.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.draw.connect(func() -> void:
		for i in count:
			UiStyle.draw_mitten(row, Vector2(i * 22.0, 0.0), i < held, 22.0))
	return row


func _spacer(height: float) -> Control:
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, height)
	return spacer


## A button; `primary` (the screen's main way on) is filled in the beak's orange.
func _button(text: String, action: Callable, primary := false, width := 260.0) -> Button:
	var button := Button.new()
	button.text = text
	if primary:
		button.theme_type_variation = "PrimaryButton"
	button.custom_minimum_size = Vector2(width, 48)
	button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	button.pressed.connect(action)
	_wire_sounds(button, true)
	return button


## A button for something hard to undo: the first press arms it, a second press within
## CONFIRM_TIME acts. Moving focus away disarms it.
func _confirm_button(text: String, confirm_text: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(260, 48)
	button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var armed_at := [-100.0]
	var disarm := func() -> void:
		armed_at[0] = -100.0
		button.text = text
		button.remove_theme_color_override("font_color")
		button.remove_theme_color_override("font_focus_color")
		button.remove_theme_color_override("font_hover_color")
	button.pressed.connect(func() -> void:
		var now := _clock
		if now - armed_at[0] <= CONFIRM_TIME:
			action.call()
			return
		armed_at[0] = now
		button.text = confirm_text
		for color_name in ["font_color", "font_focus_color", "font_hover_color"]:
			button.add_theme_color_override(color_name, Palette.c("bad"))
		Audio.play("ui_back"))
	button.focus_exited.connect(disarm)
	_wire_sounds(button, false)
	return button


## Focus follows the pointer; focus changes tick; presses (if `press_sound`) chime.
func _wire_sounds(control: Control, press_sound: bool) -> void:
	control.mouse_entered.connect(func() -> void:
		if control.focus_mode != Control.FOCUS_NONE and not control.has_focus():
			control.grab_focus())
	control.focus_entered.connect(func() -> void:
		if _clock - _opened_at > QUIET_AFTER_OPEN:
			Audio.play("ui_move"))
	if press_sound and control is BaseButton:
		(control as BaseButton).pressed.connect(func() -> void: Audio.play("ui_select"))


## A rarity's colour: Common, Rare, Epic, Trade-off (the colour-blind palette's vermilion) and
## Legendary.
static func _rarity_color(rarity: int) -> Color:
	return Palette.c(["common", "rare", "epic", "trade", "legendary"][rarity])


## An upgrade as a leaning slab of ice: its key, name and what it does, how many are owned as
## pips, and what it replaces. Rarity shows as the colour and thickness of the top edge; a
## Trade-off, Legendary or Evolution card also names itself in a strip at the top, a trade-off
## states its cost on a line of its own, and a card names the held upgrades it pairs with.
func _card(upgrade: Dictionary, owned: int, index: int, replaces := "", change := "", run: Run = null, action := Callable()) -> Button:
	var card := Button.new()
	card.custom_minimum_size = Vector2(250, 230)
	card.set_meta("upgrade", upgrade["id"])
	if action.is_valid():
		card.pressed.connect(action)
	else:
		card.pressed.connect(func() -> void: pick_pressed.emit(index))
	_wire_sounds(card, false)
	var rarity: int = upgrade["rarity"]
	var rarity_color := _rarity_color(rarity)
	var edge: int = [3, 7, 11, 7, 11][rarity]
	for state in ["normal", "hover", "pressed", "hover_pressed"]:
		var style := StyleBoxFlat.new()
		style.skew = Vector2(UiStyle.SKEW * 0.3, 0)
		style.anti_aliasing = true
		style.bg_color = Palette.c("ink") if state == "normal" else Palette.c("ink").lerp(Palette.c("background"), 0.6)
		style.border_color = rarity_color
		style.border_width_top = edge
		card.add_theme_stylebox_override(state, style)
	card.add_theme_stylebox_override("focus", UiStyle.slab(Palette.c("focus"), Color.TRANSPARENT, 0, 3, 6.0, UiStyle.SKEW * 0.3))
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side in ["left", "right", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 20)
	margin.add_theme_constant_override("margin_top", 12 + edge)
	card.add_child(margin)
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 10)
	margin.add_child(box)
	var strip := ""
	match rarity:
		Upgrades.Rarity.TRADE: strip = "Trade-off"
		Upgrades.Rarity.LEGENDARY: strip = "Legendary"
	if upgrade.has("needs"):
		strip = "Evolution"
	if strip == "":
		box.add_child(KeyCap.new(str(index + 1)))
	else:
		var top := HBoxContainer.new()
		top.add_theme_constant_override("separation", 10)
		top.add_child(KeyCap.new(str(index + 1)))
		var strip_label := _caps(strip, rarity_color)
		strip_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		top.add_child(strip_label)
		box.add_child(top)
	var name_label := _label(upgrade["name"], 26, Palette.c("text"))
	name_label.add_theme_font_size_override("font_size", 20)
	box.add_child(name_label)
	box.add_child(_label(upgrade["text"], 16, Palette.c("text")))
	if upgrade.get("cost") is String:
		# A trade-off's price, marked as one in words as well as colour.
		box.add_child(_label("Cost: " + upgrade["cost"], 16, Palette.c("trade")))
	if run:
		var pairs: Array[String] = []
		for other in Upgrades.pairs_of(upgrade["id"]):
			if run.has(other):
				pairs.append(Upgrades.find(other)["name"])
		if not pairs.is_empty():
			box.add_child(_caps("Pairs with " + ", ".join(pairs), Palette.c("good")))
	if change != "":
		box.add_child(_label(change, 14, Palette.c("xp")))
	if upgrade["max"] > 1 and upgrade["max"] < 99:
		var pips := Control.new()
		var count: int = upgrade["max"]
		pips.custom_minimum_size = Vector2(count * 14.0, 10.0)
		pips.size_flags_vertical = Control.SIZE_SHRINK_END
		pips.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		pips.draw.connect(func() -> void: UiStyle.draw_pips(pips, Vector2.ZERO, owned, count, rarity_color))
		box.add_child(pips)
	if replaces != "":
		box.add_child(_caps("Replaces %s" % replaces, Palette.c("bad")))
	for child in box.get_children():
		child.mouse_filter = Control.MOUSE_FILTER_IGNORE
		if child is Label:
			# Long lines (an evolution's ingredients, a synergy) wrap inside the card.
			(child as Label).horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
			(child as Label).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			child.custom_minimum_size.x = 210
	return card


func _focus_first(container: Control) -> void:
	for child in container.get_children():
		if child is Button and child.focus_mode != Control.FOCUS_NONE:
			_focus_later(child)
			return


## Focuses a control at the end of the frame, unless another screen replaced it by then.
static func _focus_later(control: Control) -> void:
	if control == null:
		return
	var grab := func() -> void:
		if is_instance_valid(control) and control.is_inside_tree():
			control.grab_focus()
	grab.call_deferred()


## Buttons are leaning slabs of ice: see-through until focused, when they turn to snow with
## dark lettering. The main way on is the beak's orange.
func _make_theme() -> Theme:
	var theme := Theme.new()
	theme.default_font = UiStyle.body()
	theme.default_font_size = 18
	theme.set_font("font", "Button", UiStyle.heading())
	theme.set_font_size("font_size", "Button", 19)
	var ink := Palette.c("ink")
	var side := Palette.c("slab_side")
	var states := {"normal": Palette.c("slab"), "hover": Palette.c("slab"), "pressed": Color(Palette.c("text"), 0.25),
		"hover_pressed": Color(Palette.c("text"), 0.25), "disabled": Color(Palette.c("text"), 0.04)}
	for state in states:
		theme.set_stylebox(state, "Button", _button_box(states[state], side))
	# A switch that's on: a green-tinted slab, its "On" text green.
	var on := _button_box(Color(Palette.c("good"), 0.22), side)
	theme.set_stylebox("pressed", "Button", on)
	theme.set_stylebox("hover_pressed", "Button", on)
	# Focus: the slab turns to snow, lettering dark. Drawn under the text.
	theme.set_stylebox("focus", "Button", _button_box(Palette.c("focus"), Palette.c("filled_rim")))
	for color_name in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
		theme.set_color(color_name, "Button", Palette.c("text"))
	theme.set_color("font_focus_color", "Button", ink)
	theme.set_color("font_disabled_color", "Button", Color(Palette.c("text_dim"), 0.6))
	theme.set_type_variation("PrimaryButton", "Button")
	var xp := Palette.c("xp")
	for state in ["normal", "hover", "pressed", "hover_pressed"]:
		theme.set_stylebox(state, "PrimaryButton", _button_box(xp, xp.darkened(0.45)))
	for color_name in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color", "font_hover_pressed_color"]:
		theme.set_color(color_name, "PrimaryButton", ink)
	# Sliders: a thin dark groove, filled in orange, with a small snow block to drag.
	var track := UiStyle.slab(Color(ink, 0.6), Color.TRANSPARENT, 0).duplicate()
	track.content_margin_top = 3
	track.content_margin_bottom = 3
	theme.set_stylebox("slider", "HSlider", track)
	var fill := UiStyle.slab(xp, Color.TRANSPARENT, 0).duplicate()
	fill.content_margin_top = 3
	fill.content_margin_bottom = 3
	theme.set_stylebox("grabber_area", "HSlider", fill)
	theme.set_stylebox("grabber_area_highlight", "HSlider", fill)
	theme.set_stylebox("focus", "HSlider", UiStyle.slab(Color(Palette.c("focus"), 0.7), Color.TRANSPARENT, 0, 2, 4.0))
	var grabber := _grabber_texture()
	theme.set_icon("grabber", "HSlider", grabber)
	theme.set_icon("grabber_highlight", "HSlider", grabber)
	# Text fields (the seed): a dark slab, snow-edged while focused.
	theme.set_stylebox("normal", "LineEdit", _button_box(Color(ink, 0.7), side))
	theme.set_stylebox("focus", "LineEdit", _button_box(Color(0, 0, 0, 0), Palette.c("focus")))
	theme.set_font("font", "LineEdit", UiStyle.heading())
	theme.set_font_size("font_size", "LineEdit", 19)
	theme.set_color("font_color", "LineEdit", Palette.c("text"))
	theme.set_color("font_placeholder_color", "LineEdit", Color(Palette.c("text_dim"), 0.7))
	theme.set_color("caret_color", "LineEdit", Palette.c("xp"))
	return theme


func _button_box(fill: Color, side: Color) -> StyleBoxFlat:
	var style := UiStyle.slab(fill, side).duplicate()
	style.content_margin_left = 18
	style.content_margin_right = 18
	style.content_margin_top = 8
	style.content_margin_bottom = 8 + UiStyle.DEPTH
	return style


## The slider's handle: a small upright block of snow.
func _grabber_texture() -> Texture2D:
	var image := Image.create_empty(12, 20, false, Image.FORMAT_RGBA8)
	image.fill(Palette.c("text"))
	image.fill_rect(Rect2i(0, 16, 12, 4), Palette.c("filled_rim"))
	return ImageTexture.create_from_image(image)


## Every visible control a player can press or change, for the test state: its kind, text,
## rectangle in canvas pixels, and whether it's focused or disabled.
func controls() -> Array:
	var found: Array = []
	if _root.visible:
		_collect_controls(_root, found)
	return found


func _collect_controls(node: Node, found: Array) -> void:
	for child in node.get_children():
		if child is Control and not (child as Control).is_visible_in_tree():
			continue
		if child is BaseButton or child is Range or child is LineEdit:
			var control := child as Control
			var rect := control.get_global_rect()
			var entry := {"kind": control.get_class(), "rect": [roundi(rect.position.x), roundi(rect.position.y),
				roundi(rect.size.x), roundi(rect.size.y)], "focused": control.has_focus()}
			if child is Button:
				entry["text"] = (child as Button).text
			if control.has_meta("upgrade"):
				entry["upgrade"] = control.get_meta("upgrade")
			if control.has_meta("setting"):
				entry["setting"] = control.get_meta("setting")
			if control.has_meta("banish"):
				entry["banish"] = control.get_meta("banish")
			if control.has_meta("route"):
				entry["route"] = control.get_meta("route")
			if control.has_meta("price"):
				entry["price"] = control.get_meta("price")
			for meta in ["unlock", "bestiary", "leader", "puzzle", "tool", "share", "step", "setting_step"]:
				if control.has_meta(meta):
					entry[meta] = control.get_meta(meta)
			if child is LineEdit:
				entry["text"] = (child as LineEdit).text
			if child is BaseButton:
				entry["disabled"] = (child as BaseButton).disabled
			if child is BaseButton and (child as BaseButton).toggle_mode:
				entry["pressed"] = (child as BaseButton).button_pressed
			if child is Range:
				entry["value"] = (child as Range).value
			found.append(entry)
		_collect_controls(child, found)
