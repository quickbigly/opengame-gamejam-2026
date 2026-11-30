extends TestSuite
## The 2.5D view's projection (scenes/game/iso_projection.gd): picking must invert drawing, and
## panning and zooming must keep the angle and stay over the field.

const WINDOW := Rect2(152, 60, 976, 652)


func _projection() -> IsoProjection:
	var iso := IsoProjection.new(48, 32)
	iso.fit(WINDOW)
	return iso


func test_the_fitted_field_fills_the_window() -> void:
	var iso := _projection()
	var box := iso.rect_to_screen(Rect2(0, 0, 48, 32), 0.0, IsoProjection.BORDER_HEIGHT)
	check(WINDOW.grow(1.0).encloses(box), "the field fits the window: %s" % box)
	check(box.size.x > WINDOW.size.x * 0.95 or box.size.y > WINDOW.size.y * 0.95, "and fills it one way: %s" % box)


func test_it_looks_from_the_corner() -> void:
	var iso := _projection()
	var top := iso.cell_to_screen(Vector2(0, 0))
	var right := iso.cell_to_screen(Vector2(48, 0))
	var left := iso.cell_to_screen(Vector2(0, 32))
	var bottom := iso.cell_to_screen(Vector2(48, 32))
	check(top.y < right.y and top.y < left.y and bottom.y > right.y and bottom.y > left.y, "a diamond: corner (0, 0) farthest, (48, 32) nearest")
	check(right.x > top.x and left.x < top.x, "x runs down-right, y down-left")
	# Isometric: both grid axes slope at the same angle, mirrored.
	var x_axis := iso.axis(false)
	var y_axis := iso.axis(true)
	check_near(x_axis.y, y_axis.y, "the axes slope alike")
	check_near(x_axis.x, -y_axis.x, "mirrored")
	check(iso.cell_to_screen(Vector2(5, 10), 0.5).y < iso.cell_to_screen(Vector2(5, 10)).y, "raised points draw higher")


func test_picking_inverts_drawing() -> void:
	var iso := _projection()
	for zoom in [1.0, 2.5]:
		iso.reset()
		iso.zoom_at(Vector2(500, 300), zoom)
		for cell in [Vector2(1.5, 1.5), Vector2(24, 16), Vector2(46.2, 30.7)]:
			var label := "zoom %s at %s" % [zoom, cell]
			check_near(iso.screen_to_cell(iso.cell_to_screen(cell)), cell, label)
			check_near(iso.screen_to_cell(iso.cell_to_screen(cell, 0.5), 0.5), cell, label + " raised")


func test_zoom_keeps_the_point_under_the_pointer() -> void:
	var iso := _projection()
	var at := Vector2(700, 300)
	var before := iso.screen_to_cell(at)
	iso.zoom_at(at, 2.0)
	check_near(iso.zoom(), 2.0, "zoomed in")
	check_near(iso.screen_to_cell(at), before, "same floor point under the pointer")
	iso.zoom_at(at, 100.0)
	check_near(iso.zoom(), IsoProjection.ZOOM_MAX, "zoom in is capped")
	iso.zoom_at(at, 0.001)
	check_near(iso.zoom(), IsoProjection.ZOOM_MIN, "zoom out is capped")


func test_pan_moves_the_floor_with_the_drag_and_stays_over_the_field() -> void:
	var iso := _projection()
	iso.zoom_at(WINDOW.get_center(), 2.0)
	var cell := Vector2(24, 16)
	var before := iso.cell_to_screen(cell)
	iso.pan(Vector2(30, -20))
	check_near(iso.cell_to_screen(cell), before + Vector2(30, -20), "the floor follows the drag")
	var basis_before := iso.basis
	for i in 50:
		iso.pan(Vector2(400, 400))
	check(iso.target.x >= 0.0 and iso.target.x <= 48.0 and iso.target.z >= 0.0 and iso.target.z <= 32.0, "the view stays over the field")
	check(iso.basis.is_equal_approx(basis_before), "the angle never changes")
	iso.reset()
	check_near(iso.zoom(), 1.0, "reset zoom")
	check_near(iso.cell_to_screen(Vector2(24, 16)), _projection().cell_to_screen(Vector2(24, 16)), "reset view")


func test_camera_centre_matches_the_projection() -> void:
	var iso := _projection()
	iso.zoom_at(Vector2(300, 500), 1.7)
	var camera := iso.camera_transform(Vector2(1280, 720))
	# The camera looks at the canvas centre: the point straight ahead of it lands there.
	var ahead := camera.origin - camera.basis.z * 60.0
	check_near(iso.to_screen(ahead), Vector2(640, 360), "camera centre")
