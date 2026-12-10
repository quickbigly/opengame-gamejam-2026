extends CanvasLayer
## The menu screens, built in code: title, modes, run history, stage intro, stage clear, the
## event between stages, upgrade pick, the route to the next floe, end of run, pause and settings. One screen shows at a time over the field, straight on a veil over the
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

## Seconds a destructive button stays armed for its confirming second press.
const CONFIRM_TIME := 3.0
## Focus sounds are skipped this soon after a screen opens (its first focus is automatic).
const QUIET_AFTER_OPEN := 0.15
## Space kept clear at each side of a screen's content, and the room settings need for two columns.
const ROOM_MARGIN := 24.0
const SETTINGS_TWO_COLUMNS := 1000.0

var _root: Control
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


func _ready() -> void:
	_root = Control.new()
	add_child(_root)
	_apply_theme()
	Settings.changed.connect(_apply_theme)
	hide_all()
	_fit_root()


func _process(delta: float) -> void:
	_clock += delta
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

func _apply_theme() -> void:
	_root.theme = _make_theme()


func is_open() -> bool:
	return _root.visible


func hide_all() -> void:
	for child in _root.get_children():
		_root.remove_child(child)
		child.queue_free()
	_cards.clear()
	_back_action = Callable()
	_card_action = Callable()
	_root.visible = false


## The title. `bests`: per difficulty id, {score, stage}; "daily": {date, score} for today.
func show_title(bests: Dictionary) -> void:
	_title_bests = bests
	var box := _open(560, 0.5)
	box.add_child(Wordmark.new())
	var best_label := _caps("", Palette.c("xp"))
	box.add_child(best_label)
	var show_best := func() -> void:
		var best: Dictionary = bests.get(Settings.value("difficulty"), {})
		var score: int = best.get("score", 0)
		best_label.text = "Best  %s   ·   %s" % [Run.thousands(score), _stage_name(best.get("stage", 1))] if score > 0 else ""
	show_best.call()
	box.add_child(_spacer(10))
	box.add_child(_button("Start run", start_pressed.emit, true))
	var difficulty := HBoxContainer.new()
	difficulty.alignment = BoxContainer.ALIGNMENT_CENTER
	var choice := _choice_row(difficulty, Settings.entry_of("difficulty"), show_best)
	choice.custom_minimum_size = Vector2(260, 48)
	box.add_child(difficulty)
	var daily: Dictionary = bests.get("daily", {})
	var daily_text := "Daily floe"
	if daily.get("score", 0) > 0:
		daily_text += "  ·  %s" % Run.thousands(daily["score"])
	box.add_child(_button(daily_text, daily_pressed.emit))
	box.add_child(_button("More modes", show_modes))
	box.add_child(_button("Settings", settings_pressed.emit))
	_focus_first(box)


## Zen, a seed of your own, and the run history.
func show_modes() -> void:
	var box := _open(520)
	box.add_child(_label("Modes", 40, Palette.c("text")))
	box.add_child(_spacer(4))
	box.add_child(_button("Zen run", zen_pressed.emit))
	box.add_child(_caps("No mittens lost, and no best score"))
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
	box.add_child(_button("Run history", show_history))
	box.add_child(_button("Back", _back_to_title))
	_back_action = _back_to_title
	_focus_first(box)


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
	box.add_child(_button("Back", back))
	_back_action = back
	_focus_first(box)


## What each Phase 2 hazard does, for its first stage's intro.
const HAZARD_TEXT := {
	"slick": "Slick ice (glinting streaks): creatures slide 30% faster across it.",
	"drift": "Snowdrifts (dimpled snow): creatures slow to 70% in them, and walls dig through 50% faster.",
	"fish": "Fish piles: capture one for bonus experience and an active charge.",
	"thin": "Thin ice (cracked): a wall across it crumbles 3 s after it sets, unless both its ends meet solid snow.",
	"wind": "Wind: it bends every creature's path the way it blows, and turns every 4 walls.",
	"berg": "A drifting berg: a block of ice that slides a cell a second and stops walls like snow.",
	"leopard": "A leopard seal circles under the ice. Bubbles and a \"!\" at a breathing hole: it surfaces there in 1.5 s and breaks any wall being dug nearby.",
	"cracks": "A fault line: every wall cracks it further. When it crosses the floe, the side with no creatures sinks.",
}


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
		box.add_child(_new_line("Meltwater pools: too slushy to start a wall on, but walls dig straight across them."))
	if StageTable.first_with(run.stage, "igloos"):
		box.add_child(_new_line("Igloos: solid snow. Walls stop against them, like the floe's edge."))
	if StageTable.first_with(run.stage, "holes"):
		box.add_child(_new_line("Breathing holes: a penguin that slides onto one pops up out of its twin, if the twin is in the same space."))
	if run.no_terrain != "all":
		for hazard in StageTable.new_hazards(run.stage):
			box.add_child(_new_line(HAZARD_TEXT[hazard]))
	if not run.goal.is_empty():
		box.add_child(_tag_line("Goal", run.goal["text"] + ": bonus experience.", Palette.c("good")))
	box.add_child(_spacer(6))
	box.add_child(_button("Start stage", begin_pressed.emit, true))
	_focus_first(box)


## How the run differs from a plain one, for headings: its mode and difficulty.
static func _run_tags(run: Run) -> Array[String]:
	var tags: Array[String] = []
	match run.mode:
		"daily": tags.append("Daily floe")
		"zen": tags.append("Zen")
		"seeded": tags.append("Seed %d" % run.run_seed)
	if run.difficulty != "normal":
		tags.append(run.tuning()["label"])
	return tags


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
	box.add_child(_caps(("%s cleared" % _stage_name(run.stage)), Palette.c("good")))
	box.add_child(_label("+%s" % Run.thousands(breakdown["total"]), 64, Palette.c("xp")))
	var under := HBoxContainer.new()
	under.alignment = BoxContainer.ALIGNMENT_CENTER
	under.add_theme_constant_override("separation", 18)
	under.add_child(_caps("Score  %s" % Run.thousands(run.score)))
	under.add_child(_mittens(run.lives, run.max_lives()))
	box.add_child(under)
	if breakdown.get("goal", "") != "":
		if breakdown["goal_met"]:
			box.add_child(_caps("Goal met  ·  %s  ·  bonus experience" % breakdown["goal"], Palette.c("good")))
			Audio.play("goal")
		else:
			box.add_child(_caps("Goal missed  ·  %s" % breakdown["goal"]))
	if breakdown.get("route_pick", false):
		box.add_child(_caps("The hard way  ·  an extra upgrade pick", Palette.c("good")))
	if run.boss() != "":
		box.add_child(_caps("%s beaten" % StageTable.BOSSES[run.boss()]["name"], Palette.c("xp")))
	box.add_child(_spacer(8))
	if run.event_due():
		box.add_child(_button("Something on the ice", continue_pressed.emit, true))
	elif run.pending_levels > 0:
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


func show_end(run: Run, victory: bool, best_score: int, new_best: bool) -> void:
	var box := _open(560)
	box.add_child(_caps("   ·   ".join(PackedStringArray([_stage_name(run.stage)] + _run_tags(run)))))
	if victory:
		box.add_child(_label("Iced in", 60, Palette.c("good")))
	else:
		box.add_child(_label("Out of mittens", 52, Palette.c("bad")))
	box.add_child(_label(Run.thousands(run.score), 40, Palette.c("text")))
	if new_best:
		box.add_child(_caps("New best", Palette.c("xp")))
	elif best_score > 0:
		box.add_child(_caps("Best  %s" % Run.thousands(best_score)))
	box.add_child(_seed_row(run))
	box.add_child(_spacer(8))
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 20)
	if victory:
		buttons.add_child(_button("Endless", endless_pressed.emit, true, 180))
	buttons.add_child(_button("Play again", again_pressed.emit, not victory, 180))
	buttons.add_child(_button("Title", title_pressed.emit, false, 180))
	box.add_child(buttons)
	_focus_first(buttons)


func show_pause(run: Run) -> void:
	var box := _open(480)
	box.add_child(_label("Paused", 44, Palette.c("text")))
	var where := _stage_name(run.stage) if run.is_endless_stage() else "Stage %d of %d" % [run.stage, run.stage_count()]
	box.add_child(_caps("%s   ·   %s" % [where, Run.thousands(run.score)]))
	box.add_child(_spacer(6))
	box.add_child(_button("Resume", resume_pressed.emit, true))
	box.add_child(_button("Settings", settings_pressed.emit))
	box.add_child(_confirm_button("Restart run", "Restart?", restart_pressed.emit))
	box.add_child(_confirm_button("Quit to title", "Quit?", title_pressed.emit))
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
	var label := _caps("Seed  %d" % run.run_seed)
	label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(label)
	var copy := _button("Copy", func() -> void: pass, false, 90)
	copy.custom_minimum_size.y = 34
	copy.pressed.connect(func() -> void:
		DisplayServer.clipboard_set(str(run.run_seed))
		copy.text = "Copied")
	row.add_child(copy)
	return row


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


## A choice: a button showing "‹ name ›". Clicking it or pressing Enter steps to the next value;
## Left and Right (or a right-click) step back and forward. `on_change` runs after each step.
func _choice_row(row: HBoxContainer, entry: Dictionary, on_change := Callable()) -> Button:
	var key: String = entry["key"]
	var options: Array = entry["options"]
	var labels: Array = entry["option_labels"]
	var button := Button.new()
	button.set_meta("setting", key)
	button.custom_minimum_size = Vector2(200, 36)
	button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var show_value := func() -> void:
		button.text = "‹  %s  ›" % labels[options.find(Settings.value(key))]
	var step := func(by: int) -> void:
		var index := options.find(Settings.value(key))
		Settings.set_value(key, options[posmod(index + by, options.size())])
		show_value.call()
		if on_change.is_valid():
			on_change.call()
		Audio.play("ui_select")
	show_value.call()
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
	row.add_child(button)
	return button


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
	var image := Image.create(12, 20, false, Image.FORMAT_RGBA8)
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
