extends Node2D
## The floe editor's board: paints a FloeLayout on the field and shows it as it will play. The
## panel beside it (screens.gd's show_editor) picks the tool and the rules; this node takes the
## pointer over the board.
##
## Left button paints (drag to paint a stroke) or places a piece; right button takes away the
## piece under the pointer, or paints ice where there's none. With the creature tool, clicking a
## creature turns it instead of placing another; Space turns the next one. Ctrl+Z undoes a stroke.
## The field shows the floe as a still board (no pockets filled, nothing moving); this node draws
## each creature's heading, the breathing holes' pairings and the brush on top.

## The panel listens to know when to say what's wrong with the floe.
signal changed

## Strokes kept for undo.
const UNDO_DEPTH := 40
## The board leaves this much of the canvas's right side to the panel (at 100% text size).
const PANEL_WIDTH := 400.0

var field: Node2D
var layout := FloeLayout.new()
## A FloeLayout brush id, or "igloo", "hole", "creature" or "erase".
var tool := "snow"
var kind: int = Ball.Kind.BASIC
var heading := FloeLayout.DEFAULT_HEADING
## The brush's width in cells (1 or 3).
var brush_size := 1
var active := false

var _undo: Array[FloeLayout] = []
var _stroke := 0  # 0: none, 1: painting, 2: taking away
var _last_cell := Vector2i(-1, -1)
var _hover := Vector2i(-1, -1)
var _dirty := false


func open(floe: FloeLayout) -> void:
	layout = floe
	_undo.clear()
	active = true
	visible = true
	_fit()
	_rebuild()


func close() -> void:
	active = false
	visible = false
	_stroke = 0


## Replaces the floe (a share code loaded), keeping the old one for undo.
func load_layout(floe: FloeLayout) -> void:
	_remember()
	layout = floe
	_rebuild()


## Back to an open floe (undo brings the old one back).
func clear_floe() -> void:
	_remember()
	layout.clear()
	_rebuild()


func undo() -> bool:
	if _undo.is_empty():
		return false
	layout = _undo.pop_back()
	_rebuild()
	return true


func can_undo() -> bool:
	return not _undo.is_empty()


## A rule changed in the panel: the board shows it.
func rules_changed() -> void:
	_rebuild()


func _remember() -> void:
	_undo.append(layout.copy())
	if _undo.size() > UNDO_DEPTH:
		_undo.pop_front()


## Fits the board to the canvas left of the panel.
func _fit() -> void:
	var view: Vector2 = get_viewport_rect().size
	var panel := PANEL_WIDTH * Settings.ui_scale()
	field.fit_to(Rect2(16, 16, maxf(view.x - panel - 32.0, 200.0), view.y - 32.0))


## Shows the floe on the field as a still board.
func _rebuild() -> void:
	_dirty = false
	var board := Board.new(layout.limit, layout.lives, layout.make_grid(false))
	board.place_balls(layout.make_balls())
	field.show_board(board, null)
	field.running = false
	field.input_enabled = false
	changed.emit()
	queue_redraw()


func _process(_delta: float) -> void:
	if not active:
		return
	if _dirty:
		_rebuild()
	var under: Vector2i = field.cell_under(get_viewport().get_mouse_position())
	if under != _hover:
		_hover = under
		queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if not active:
		return
	if event is InputEventMouseButton:
		var cell: Vector2i = field.cell_under(event.position)
		if event.pressed and (event.button_index == MOUSE_BUTTON_LEFT or event.button_index == MOUSE_BUTTON_RIGHT):
			get_viewport().set_input_as_handled()
			_remember()
			_stroke = 1 if event.button_index == MOUSE_BUTTON_LEFT else 2
			_apply(cell, true)
		elif not event.pressed and _stroke != 0 and (event.button_index == MOUSE_BUTTON_LEFT or event.button_index == MOUSE_BUTTON_RIGHT):
			_stroke = 0
			if not _undo.is_empty() and _undo.back().same_as(layout):
				_undo.pop_back()  # the stroke changed nothing: nothing to undo
	elif event is InputEventMouseMotion and _stroke != 0:
		var cell: Vector2i = field.cell_under(event.position)
		if cell != _last_cell and (tool in FloeLayout.BRUSHES or _stroke == 2):
			_apply(cell, false)
	elif event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_SPACE:
			get_viewport().set_input_as_handled()
			heading = posmod(heading + (-1 if event.shift_pressed else 1), FloeLayout.HEADINGS)
			Audio.play("turn")
			changed.emit()
			queue_redraw()
		elif event.keycode == KEY_Z and (event.ctrl_pressed or event.meta_pressed):
			get_viewport().set_input_as_handled()
			Audio.play("ui_back" if undo() else "blocked")


## What the tool does at a cell: on the press (`first`) or dragged over it. Returns whether the
## floe changed.
func _apply(cell: Vector2i, first: bool) -> bool:
	_last_cell = cell
	if not layout.is_inside(cell):
		return false
	var changed_any := false
	if _stroke == 2:
		changed_any = layout.remove_at(cell)
		if not changed_any:
			changed_any = _paint_brush(cell, "ice")
	elif tool in FloeLayout.BRUSHES:
		changed_any = _paint_brush(cell, tool)
	elif first:
		match tool:
			"igloo":
				changed_any = layout.place_igloo(cell)
			"hole":
				changed_any = layout.place_hole(cell)
			"erase":
				changed_any = layout.remove_at(cell)
			"creature":
				changed_any = layout.turn_creature(cell) or layout.place_creature(kind, cell, heading)
		Audio.play("snap" if changed_any else "blocked", 1.1, -6.0)
	if changed_any:
		_dirty = true
	return changed_any


func _paint_brush(centre: Vector2i, brush: String) -> bool:
	var changed_any := false
	var reach := brush_size / 2
	for dy in range(-reach, reach + 1):
		for dx in range(-reach, reach + 1):
			changed_any = layout.paint(centre + Vector2i(dx, dy), brush) or changed_any
	return changed_any


func _draw() -> void:
	if not active:
		return
	var text_color := Palette.c("text")
	# Each creature's heading: an arrow from its middle.
	for creature in layout.creatures:
		_arrow(creature["at"], int(creature["heading"]), text_color, 1.6)
	# Holes: a line to each one's partner; one with none is ringed in red.
	for i in layout.holes.size():
		var at := Vector2(layout.holes[i]) + Vector2(0.5, 0.5)
		if i % 2 == 1:
			var from := Vector2(layout.holes[i - 1]) + Vector2(0.5, 0.5)
			_dashed(field.cell_to_screen(from), field.cell_to_screen(at), Color(Palette.c("hole_rim"), 0.8))
		elif i == layout.holes.size() - 1:
			draw_arc(field.cell_to_screen(at), 12.0, 0.0, TAU, 20, Palette.c("bad"), 2.5)
	# The brush, or where the piece would go, and the next creature's heading.
	if layout.is_inside(_hover):
		var size := Vector2.ONE * (brush_size if tool in FloeLayout.BRUSHES else (2 if tool == "igloo" else 1))
		var top_left := Vector2(_hover) - (Vector2.ONE * (brush_size / 2) if tool in FloeLayout.BRUSHES else Vector2.ZERO)
		var corners := PackedVector2Array()
		for corner in [top_left, top_left + Vector2(size.x, 0), top_left + size, top_left + Vector2(0, size.y), top_left]:
			corners.append(field.cell_to_screen(corner))
		for i in 4:
			draw_line(corners[i], corners[i + 1], Palette.c("xp"), 2.0)
		if tool == "creature":
			_arrow(Vector2(_hover) + Vector2(0.5, 0.5), heading, Palette.c("xp"), 1.6)


## An arrow from a point (cells) the way a heading points, `length` cells long.
func _arrow(at: Vector2, way: int, color: Color, length: float) -> void:
	var from: Vector2 = field.cell_to_screen(at)
	var to: Vector2 = field.cell_to_screen(at + FloeLayout.heading_vector(way) * length)
	var dir := (to - from).normalized()
	draw_line(from, to, Color(Palette.c("ink"), 0.6), 5.0)
	draw_line(from, to, color, 2.5)
	draw_line(to, to - dir.rotated(0.5) * 8.0, color, 2.5)
	draw_line(to, to - dir.rotated(-0.5) * 8.0, color, 2.5)


func _dashed(a: Vector2, b: Vector2, color: Color) -> void:
	var length := a.distance_to(b)
	var steps := maxi(1, int(length / 10.0))
	for i in range(0, steps, 2):
		draw_line(a.lerp(b, float(i) / steps), a.lerp(b, minf(1.0, float(i + 1) / steps)), color, 2.0)


## What a test needs to know.
func state() -> Dictionary:
	return {"tool": tool, "kind": Ball.KIND_NAMES[kind], "heading": heading, "brush": brush_size,
		"creatures": layout.creatures.size(), "holes": layout.holes.size(), "igloos": layout.igloos.size(),
		"problems": layout.problems(), "undo": _undo.size()}
