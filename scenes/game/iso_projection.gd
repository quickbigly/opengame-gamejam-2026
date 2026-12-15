class_name IsoProjection
extends RefCounted
## The game's camera as plain math, so field.gd can place its 2D drawing over the 3D board
## and turn the pointer back into a cell without a Camera3D (it also works headless).
##
## World space: x along the grid's columns, z along its rows (cell (x, y) is the floor square
## from (x, 0, y) to (x + 1, 0, y + 1)), y up. The camera is orthographic and isometric: it looks
## at the field from its bottom-right corner, turned 45° and pitched down 35.26°, and that angle
## never changes. The player pans (moves `target`, the floor point the view is centred on) and
## zooms (`scale`, canvas pixels per world unit). `target` lands on `anchor` (canvas pixels).

## Heights in cells: filled cells, the border, growing walls at full height, open floor tiles.
const BLOCK_HEIGHT := 0.6
const BORDER_HEIGHT := 0.8
const TILE_HEIGHT := 0.01

## True isometric: the angle at which the three axes foreshorten equally.
const PITCH_DEG := 35.264
const YAW_DEG := 45.0
## How far the player can zoom, as multiples of the fitted scale.
const ZOOM_MIN := 0.75
const ZOOM_MAX := 3.0

var pitch_deg := PITCH_DEG
var yaw_deg := YAW_DEG
## Canvas pixels per world unit.
var scale := 20.0:
	set(value):
		scale = value
		_stale = true
## Where `target` sits on the canvas.
var anchor := Vector2(640, 384):
	set(value):
		anchor = value
		_stale = true
## The floor point the view is centred on, in world units.
var target := Vector3(24, 0, 16):
	set(value):
		target = value
		_stale = true
var basis := Basis():
	set(value):
		basis = value
		_stale = true

# The projection is affine: the canvas point of the world origin and the canvas step for one
# world unit along x, y and z, worked out again only after the view changes. The overlays
# project thousands of points a frame, and this is the cheapest way to do it in GDScript.
var _stale := true
var _origin := Vector2.ZERO
var _step_x := Vector2.ZERO
var _step_y := Vector2.ZERO
var _step_z := Vector2.ZERO

var _size := Vector2(48, 32)
var _fit_scale := 20.0
var _fit_anchor := Vector2(640, 384)


func _init(grid_width := 48, grid_height := 32) -> void:
	_size = Vector2(grid_width, grid_height)
	target = centre()
	update()


func update() -> void:
	basis = Basis.from_euler(Vector3(-deg_to_rad(pitch_deg), deg_to_rad(yaw_deg), 0.0), EULER_ORDER_YXZ)


## The centre of the floor, in world units.
func centre() -> Vector3:
	return Vector3(_size.x * 0.5, 0.0, _size.y * 0.5)


func _refresh() -> void:
	_stale = false
	_step_x = scale * Vector2(basis.x.x, -basis.y.x)
	_step_y = scale * Vector2(basis.x.y, -basis.y.y)
	_step_z = scale * Vector2(basis.x.z, -basis.y.z)
	_origin = anchor - (_step_x * target.x + _step_y * target.y + _step_z * target.z)


## A point in world space, on the canvas.
func to_screen(world: Vector3) -> Vector2:
	if _stale:
		_refresh()
	return _origin + _step_x * world.x + _step_y * world.y + _step_z * world.z


## A point on the floor (in cells), raised `height` cells, on the canvas.
func cell_to_screen(cells: Vector2, height := 0.0) -> Vector2:
	if _stale:
		_refresh()
	return _origin + _step_x * cells.x + _step_y * height + _step_z * cells.y


## The canvas map of the floor raised `height` cells: cell (x, y) lands at the transform of
## Vector2(x, y). With draw_set_transform_matrix, shapes can be drawn in cells.
func floor_transform(height := 0.0) -> Transform2D:
	if _stale:
		_refresh()
	return Transform2D(_step_x, _step_z, _origin + _step_y * height)


## The point on the plane `height` cells above the floor under a canvas point, in cells.
func screen_to_cell(point: Vector2, height := 0.0) -> Vector2:
	var a := (point.x - anchor.x) / scale
	var b := -(point.y - anchor.y) / scale
	var on_plane := target + basis.x * a + basis.y * b
	var forward := -basis.z
	var t := (height - on_plane.y) / forward.y
	var hit := on_plane + forward * t
	return Vector2(hit.x, hit.z)


## Where a Camera3D must sit (with this basis) so its view matches to_screen() on a canvas of
## `view` pixels, looking from `distance` world units back.
func camera_transform(view: Vector2, distance := 80.0) -> Transform3D:
	var middle := view * 0.5
	var a := (middle.x - anchor.x) / scale
	var b := -(middle.y - anchor.y) / scale
	var origin := target + basis.x * a + basis.y * b + basis.z * distance
	return Transform3D(basis, origin)


## The canvas bounding box of a floor rect (in cells) raised from `low` to `high` cells.
func rect_to_screen(rect: Rect2, low := 0.0, high := 0.0) -> Rect2:
	var box := Rect2(cell_to_screen(rect.position, low), Vector2.ZERO)
	for corner in [rect.position, Vector2(rect.end.x, rect.position.y), Vector2(rect.position.x, rect.end.y), rect.end]:
		box = box.expand(cell_to_screen(corner, low))
		if high != low:
			box = box.expand(cell_to_screen(corner, high))
	return box


## A floor rect's four corners on the canvas, in order around it, raised `height` cells.
func rect_polygon(rect: Rect2, height := 0.0) -> PackedVector2Array:
	return PackedVector2Array([cell_to_screen(rect.position, height), cell_to_screen(Vector2(rect.end.x, rect.position.y), height),
		cell_to_screen(rect.end, height), cell_to_screen(Vector2(rect.position.x, rect.end.y), height)])


## The canvas direction one cell along x (or along y, `vertical`) points.
func axis(vertical: bool) -> Vector2:
	var step := Vector2(0, 1) if vertical else Vector2(1, 0)
	return (cell_to_screen(step) - cell_to_screen(Vector2.ZERO)).normalized()


## Zooms and centres the whole field, border included, inside `area` (canvas pixels), and
## remembers that as the view reset() returns to.
func fit(area: Rect2) -> void:
	target = centre()
	scale = 1.0
	anchor = Vector2.ZERO
	var box := rect_to_screen(Rect2(Vector2.ZERO, _size), 0.0, BORDER_HEIGHT)
	scale = minf(area.size.x / box.size.x, area.size.y / box.size.y) * 0.98
	anchor = area.get_center() - box.get_center() * scale
	_fit_scale = scale
	_fit_anchor = anchor


## Back to the fitted view.
func reset() -> void:
	target = centre()
	scale = _fit_scale
	anchor = _fit_anchor


## Zoom as a multiple of the fitted scale.
func zoom() -> float:
	return scale / _fit_scale


## Zooms by `factor`, keeping the floor point under canvas point `at` where it is.
func zoom_at(at: Vector2, factor: float) -> void:
	var before := screen_to_cell(at)
	scale = clampf(scale * factor, _fit_scale * ZOOM_MIN, _fit_scale * ZOOM_MAX)
	var after := screen_to_cell(at)
	target += Vector3(before.x - after.x, 0.0, before.y - after.y)
	_clamp_target()


## Moves the view so the floor slides `delta` canvas pixels (a drag moves the floor with it).
func pan(delta: Vector2) -> void:
	var shift := screen_to_cell(anchor - delta) - screen_to_cell(anchor)
	target += Vector3(shift.x, 0.0, shift.y)
	_clamp_target()


## Keeps the centre of the view over the field.
func _clamp_target() -> void:
	target = Vector3(clampf(target.x, 0.0, _size.x), target.y, clampf(target.z, 0.0, _size.y))
