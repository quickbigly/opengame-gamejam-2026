extends TestSuite
## Floe shapes: stages that start as something other than a rectangle.


func _finish_walls(board: Board, seconds := 5.0) -> void:
	for i in int(seconds / Board.STEP):
		board.step()
		if board.halves.is_empty() or board.state != Board.State.PLAYING:
			return


func test_every_shape_leaves_one_open_area() -> void:
	for shape in FloeShape.ALL:
		var grid := Grid.new(Grid.DEFAULT_WIDTH, Grid.DEFAULT_HEIGHT, shape)
		var regions := grid.find_regions()
		check_equal(regions.count(), 1, "%s: one region" % shape)
		check_equal(grid.open_count(), grid.playable_area, "%s: the playable area is the open area" % shape)
		var full := (grid.width - 2) * (grid.height - 2)
		if shape == FloeShape.OPEN:
			check_equal(grid.playable_area, full, "the open floe is the whole interior")
		else:
			check(grid.playable_area < full, "%s: cuts something" % shape)
			# Ridges take a little of the rectangle; a new outline can take more.
			var least := 0.5 if shape in FloeShape.OUTLINES else 0.7
			check(grid.playable_area >= full * least, "%s: keeps at least %d%% (%d of %d)" % [shape, least * 100, grid.playable_area, full])
		check_near(grid.filled_fraction(), 0.0, "%s: nothing captured yet" % shape)


func test_outlines_have_water_behind_a_rim() -> void:
	for shape in FloeShape.ALL:
		var grid := Grid.new(Grid.DEFAULT_WIDTH, Grid.DEFAULT_HEIGHT, shape)
		var water := 0
		var touching := 0
		for y in grid.height:
			for x in grid.width:
				var cell := Vector2i(x, y)
				if grid.is_water(cell):
					water += 1
					check(grid.is_filled(cell) and grid.is_fixed(cell), "%s: water at %s is filled" % [shape, cell])
				elif grid.is_open(cell):
					for oy in range(-1, 2):
						for ox in range(-1, 2):
							if grid.is_water(cell + Vector2i(ox, oy)):
								touching += 1
		if shape in FloeShape.OUTLINES:
			check(water > 0, "%s: has water" % shape)
		else:
			check_equal(water, 0, "%s: no water inside the rectangle" % shape)
		check_equal(touching, 0, "%s: open ice touching water, even at a corner" % shape)


func test_ridges_are_fixed_and_captures_are_not() -> void:
	var grid := Grid.new(Grid.DEFAULT_WIDTH, Grid.DEFAULT_HEIGHT, FloeShape.CORNERS)
	check(grid.is_fixed(Vector2i(0, 0)), "the border is fixed")
	check(grid.is_fixed(Vector2i(1, 1)) and grid.is_filled(Vector2i(1, 1)), "a cut corner is a filled ridge")
	check(not grid.is_fixed(Vector2i(24, 16)) and grid.is_open(Vector2i(24, 16)), "the middle is open")
	grid.fill(Vector2i(24, 16))
	check(not grid.is_fixed(Vector2i(24, 16)), "a captured cell isn't fixed")
	check(grid.is_fixed(Vector2i(-1, 5)), "past the edge counts as fixed")


func test_unknown_shapes_are_open() -> void:
	var grid := Grid.new(Grid.DEFAULT_WIDTH, Grid.DEFAULT_HEIGHT, "nope")
	check_equal(grid.playable_area, (grid.width - 2) * (grid.height - 2), "whole interior")
	check(not FloeShape.is_shape("nope"), "not a shape")
	check_equal(FloeShape.label("nope"), FloeShape.label(FloeShape.OPEN), "labelled as open")


func test_shapes_scale_with_the_grid() -> void:
	for shape in FloeShape.ALL:
		var grid := Grid.new(30, 20, shape)
		check_equal(grid.find_regions().count(), 1, "%s at 30 × 20: one region" % shape)


func test_balls_spawn_on_open_ice_in_every_shape() -> void:
	var kinds := [Ball.Kind.BIG, Ball.Kind.BIG, Ball.Kind.SWIFT, Ball.Kind.SPLITTER]
	for shape in FloeShape.ALL:
		for seed_value in 5:
			var rng := RandomNumberGenerator.new()
			rng.seed = seed_value
			var board := Board.new(0.05, 3, Grid.new(Grid.DEFAULT_WIDTH, Grid.DEFAULT_HEIGHT, shape))
			board.spawn_balls(10, rng, Ball.DEFAULT_SPEED, Ball.DEFAULT_RADIUS, kinds)
			for ball in board.balls:
				check(not ball.overlaps_filled(board.grid, ball.position), "%s seed %d: ball at %s clear of the ridges" % [shape, seed_value, ball.position])


func test_spawn_falls_back_when_probes_miss() -> void:
	# A floe with one open cell: random probes almost never find it.
	var grid := Grid.new(40, 40)
	for y in range(1, 39):
		for x in range(1, 39):
			if Vector2i(x, y) != Vector2i(30, 7):
				grid.fill(Vector2i(x, y))
	var board := Board.new(0.5, 3, grid)
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	board.spawn_balls(1, rng)
	check_near(board.balls[0].position, Vector2(30.5, 7.5), "found the one open cell")


func test_walls_stop_at_the_shore() -> void:
	var board := Board.new(0.2, 3, Grid.new(Grid.DEFAULT_WIDTH, Grid.DEFAULT_HEIGHT, FloeShape.DIAMOND))
	board.add_ball(Ball.new(Vector2(24.5, 16.5), Vector2.ZERO))
	check(board.grid.is_water(Vector2i(1, 1)), "the diamond's corner is water")
	check(board.start_wall(Vector2i(24, 10), false), "wall starts")
	_finish_walls(board)
	var reach := 24
	while board.grid.is_filled(Vector2i(reach + 1, 10)) and not board.grid.is_fixed(Vector2i(reach + 1, 10)):
		reach += 1
	check(board.grid.is_fixed(Vector2i(reach + 1, 10)) and not board.grid.is_water(Vector2i(reach + 1, 10)), "the wall ran into the rim")
	check(board.captured_cells > 0, "and cut off the top of the diamond")


func test_walls_stop_at_the_iceberg() -> void:
	var board := Board.new(0.2, 3, Grid.new(Grid.DEFAULT_WIDTH, Grid.DEFAULT_HEIGHT, FloeShape.BERG))
	board.add_ball(Ball.new(Vector2(5.5, 5.5), Vector2.ZERO))
	var berg_edge := 10  # the last open cell west of the berg, on row 15
	while board.grid.is_open(Vector2i(berg_edge + 1, 15)):
		berg_edge += 1
	check(berg_edge < 24, "the berg is in the middle")
	check(board.start_wall(Vector2i(10, 15), false), "wall starts")
	_finish_walls(board)
	check(board.grid.is_filled(Vector2i(berg_edge, 15)), "the wall reached the berg")
	check(board.grid.is_open(Vector2i(40, 15)), "and stopped there")
	check_equal(board.captured_cells, 0, "a wall from the border to the berg captures nothing")


func test_one_wall_closes_the_narrows() -> void:
	var board := Board.new(0.2, 3, Grid.new(Grid.DEFAULT_WIDTH, Grid.DEFAULT_HEIGHT, FloeShape.NARROWS))
	board.add_ball(Ball.new(Vector2(5.5, 15.5), Vector2.ZERO))
	check(board.grid.is_fixed(Vector2i(23, 2)), "a wedge comes down from the top")
	check(board.start_wall(Vector2i(23, 15), true), "wall starts in the gap")
	_finish_walls(board)
	check(board.grid.is_filled(Vector2i(40, 15)), "the empty lobe was captured")
	check(board.grid.is_open(Vector2i(10, 15)), "the ball's lobe wasn't")


func test_stage_table_shapes() -> void:
	check_equal(StageTable.stage(1)["shape"], FloeShape.OPEN, "stage 1 is the open floe")
	check_equal(StageTable.stage(2)["shape"], FloeShape.OPEN, "and so is stage 2")
	var shaped := {}
	for number in range(1, 30):
		var shape: String = StageTable.stage(number)["shape"]
		check(FloeShape.is_shape(shape), "stage %d: a real shape" % number)
		if StageTable.is_endless(number):
			check(shape != FloeShape.OPEN, "Endless %d: shaped" % number)
		shaped[shape] = true
	check_equal(shaped.size(), FloeShape.ALL.size(), "every shape gets played")


func test_run_builds_the_stage_shape() -> void:
	var run := Run.new(1)
	run.stage = 5
	check_equal(run.start_stage().grid.shape, StageTable.stage(5)["shape"], "stage 5's shape")
	run.finish_stage()
	check_equal(run.history[0]["shape"], StageTable.stage(5)["shape"], "recorded in the history")
	run.shape_override = FloeShape.SERACS
	check_equal(run.start_stage().grid.shape, FloeShape.SERACS, "the override wins")
