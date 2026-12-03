extends CanvasLayer
## The menu screens, built in code: title, stage intro, stage clear, upgrade pick, end of run,
## pause and settings. One screen shows at a time over the field, straight on a veil over the
## sea (no panels; see UiStyle). Mouse, or arrows and Enter; Esc goes back where there's
## somewhere to go back to. Exactly one control has focus, and the pointer moves it. Focus
## changes and presses make a sound.

signal start_pressed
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

## Seconds a destructive button stays armed for its confirming second press.
const CONFIRM_TIME := 3.0
## Focus sounds are skipped this soon after a screen opens (its first focus is automatic).
const QUIET_AFTER_OPEN := 0.15

var _root: Control
var _cards: Array[Button] = []
## What Esc does on the current screen, if anything.
var _back_action := Callable()
var _opened_at := 0.0
## Seconds of engine time (never the wall clock, so `--write-movie` films it true).
var _clock := 0.0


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
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(_root)
	_apply_theme()
	Settings.changed.connect(_apply_theme)
	hide_all()


func _process(delta: float) -> void:
	_clock += delta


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
	_root.visible = false


func show_title(best_score: int, best_stage: int) -> void:
	var box := _open(560, 0.5)
	box.add_child(Wordmark.new())
	if best_score > 0:
		box.add_child(_caps("Best  %s   ·   %s" % [Run.thousands(best_score), _stage_name(best_stage)], Palette.c("xp")))
	box.add_child(_spacer(10))
	box.add_child(_button("Start run", start_pressed.emit, true))
	box.add_child(_button("Settings", settings_pressed.emit))
	_focus_first(box)


func show_intro(run: Run) -> void:
	var box := _open(560)
	box.add_child(_caps(_stage_name(run.stage) if run.is_endless_stage() else "Stage %d of %d" % [run.stage, run.stage_count()]))
	var floe: Array[String] = []
	if run.floe_shape() != FloeShape.OPEN:
		floe.append(FloeShape.label(run.floe_shape()))
	if run.pool_count() > 0:
		floe.append("meltwater" if not floe.is_empty() else "Meltwater")
	if not floe.is_empty():
		box.add_child(_label("  ·  ".join(floe), 17, Palette.c("text_dim")))
	box.add_child(_creatures(run))
	for kind in StageTable.new_kinds(run.stage):
		box.add_child(_new_line(Ball.KIND_TEXT[kind]))
	if StageTable.first_pools(run.stage):
		box.add_child(_new_line("Meltwater pools: too slushy to start a wall on, but walls dig straight across them."))
	box.add_child(_spacer(6))
	box.add_child(_button("Start stage", begin_pressed.emit, true))
	_focus_first(box)


## A "New" tag and what's new beside it, for the stage intro.
func _new_line(what: String) -> Control:
	var line := HBoxContainer.new()
	line.alignment = BoxContainer.ALIGNMENT_CENTER
	line.add_theme_constant_override("separation", 10)
	var tag := _caps("New", Palette.c("xp"))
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


## Who's on the ice this stage: each kind's picture and how many.
func _creatures(run: Run) -> Control:
	var counts := {}
	var kinds_list: Array = run.ball_kinds()
	for i in run.ball_count():
		var kind: int = kinds_list[i] if i < kinds_list.size() else Ball.Kind.BASIC
		counts[kind] = counts.get(kind, 0) + 1
	var kinds := counts.keys()
	kinds.sort()
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 28)
	for kind in kinds:
		var item := HBoxContainer.new()
		item.add_theme_constant_override("separation", 6)
		var picture := TextureRect.new()
		var texture := Sprites.icon(Sprites.for_kind(kind)[0], 56.0)
		if texture.get_width() > 64:
			texture = Sprites.icon(Sprites.for_kind(kind)[0], 56.0 * 64.0 / texture.get_width())
		picture.texture = texture
		picture.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
		picture.custom_minimum_size = Vector2(texture.get_width(), 60)
		picture.tooltip_text = Ball.KIND_LABELS[kind]
		item.add_child(picture)
		var count := _label("×%d" % counts[kind], 34, Palette.c("text"))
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
	box.add_child(_spacer(8))
	if run.pending_levels > 0:
		box.add_child(_button("Pick upgrade", continue_pressed.emit, true))
	else:
		box.add_child(_button("Next stage", continue_pressed.emit, true))
	_focus_first(box)


func show_pick(run: Run) -> void:
	var box := _open(900)
	var title := "Upgrade" if run.pending_levels <= 1 else "Upgrade  ·  %d" % run.pending_levels
	box.add_child(_label(title, 40, Palette.c("xp")))
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 22)
	var held := run.active()
	for i in run.offer.size():
		var replaces := ""
		if Upgrades.is_active(run.offer[i]) and held != "" and held != run.offer[i]:
			replaces = Upgrades.find(held)["name"]
		var card := _card(Upgrades.find(run.offer[i]), run.stacks(run.offer[i]), i, replaces)
		row.add_child(card)
		_cards.append(card)
	box.add_child(row)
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
	box.add_child(_caps(_stage_name(run.stage)))
	if victory:
		box.add_child(_label("Iced in", 60, Palette.c("good")))
	else:
		box.add_child(_label("Out of mittens", 52, Palette.c("bad")))
	box.add_child(_label(Run.thousands(run.score), 40, Palette.c("text")))
	if new_best:
		box.add_child(_caps("New best", Palette.c("xp")))
	else:
		box.add_child(_caps("Best  %s" % Run.thousands(best_score)))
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
	_back_action = resume_pressed.emit
	_focus_first(box)


func show_settings() -> void:
	var box := _open(520, 0.9)
	box.add_theme_constant_override("separation", 10)
	box.add_child(_label("Settings", 36, Palette.c("text")))
	box.add_child(_spacer(4))
	var first: Control = null
	for entry in Settings.SCHEMA:
		var control := _setting_row(box, entry)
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
		slider.min_value = 0
		slider.max_value = 100
		slider.step = 5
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
## Left and Right (or a right-click) step back and forward.
func _choice_row(row: HBoxContainer, entry: Dictionary) -> Button:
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
		KEY_R:
			get_viewport().set_input_as_handled()
			Audio.play("ui_select")
			reroll_pressed.emit()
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
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(center)
	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(width, 0)
	box.add_theme_constant_override("separation", 14)
	center.add_child(box)
	return box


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


## An upgrade as a leaning slab of ice: its key, name and what it does, how many are owned as
## pips, and what it replaces. Rarity shows as the colour and thickness of the top edge.
func _card(upgrade: Dictionary, owned: int, index: int, replaces := "") -> Button:
	var card := Button.new()
	card.custom_minimum_size = Vector2(250, 210)
	card.set_meta("upgrade", upgrade["id"])
	card.pressed.connect(func() -> void: pick_pressed.emit(index))
	_wire_sounds(card, false)
	var rarity: int = upgrade["rarity"]
	var rarity_color := Palette.c(["common", "rare", "epic"][rarity])
	for state in ["normal", "hover", "pressed", "hover_pressed"]:
		var style := StyleBoxFlat.new()
		style.skew = Vector2(UiStyle.SKEW * 0.3, 0)
		style.anti_aliasing = true
		style.bg_color = Palette.c("ink") if state == "normal" else Palette.c("ink").lerp(Palette.c("background"), 0.6)
		style.border_color = rarity_color
		style.border_width_top = 3 + 4 * rarity
		card.add_theme_stylebox_override(state, style)
	card.add_theme_stylebox_override("focus", UiStyle.slab(Palette.c("focus"), Color.TRANSPARENT, 0, 3, 6.0, UiStyle.SKEW * 0.3))
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for side in ["left", "right", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 20)
	margin.add_theme_constant_override("margin_top", 20 + 4 * rarity)
	card.add_child(margin)
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 10)
	margin.add_child(box)
	box.add_child(KeyCap.new(str(index + 1)))
	var name_label := _label(upgrade["name"], 26, Palette.c("text"))
	name_label.add_theme_font_size_override("font_size", 20)
	box.add_child(name_label)
	box.add_child(_label(upgrade["text"], 16, Palette.c("text")))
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
			(child as Label).horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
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
		if child is BaseButton or child is Range:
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
			if child is BaseButton:
				entry["disabled"] = (child as BaseButton).disabled
			if child is BaseButton and (child as BaseButton).toggle_mode:
				entry["pressed"] = (child as BaseButton).button_pressed
			if child is Range:
				entry["value"] = (child as Range).value
			found.append(entry)
		_collect_controls(child, found)
