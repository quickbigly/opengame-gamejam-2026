extends TestSuite
## Meltwater pools: open ice where no wall can start, though walls grow across it.


func _finish_walls(board: Board, seconds := 5.0) -> void:
	for i in int(seconds / Board.STEP):
		board.step()
		if board.halves.is_empty() or board.state != Board.State.PLAYING:
			return


func _first_pool(grid: Grid) -> Vector2i:
	var cells := grid.pool_cells()
	return Vector2i(cells[0]) if not cells.is_empty() else Vector2i(-1, -1)


func test_no_pools_by_default() -> void:
	var grid := Grid.new()
	check(grid.pool_cells().is_empty(), "a plain grid has no meltwater")
	check(not grid.is_pool(Vector2i(24, 16)), "the middle is solid ice")


func test_pools_are_open_and_part_of_the_one_region() -> void:
	for shape in FloeShape.ALL:
		var plain := Grid.new(Grid.DEFAULT_WIDTH, Grid.DEFAULT_HEIGHT, shape)
		var grid := Grid.new(Grid.DEFAULT_WIDTH, Grid.DEFAULT_HEIGHT, shape, 4, 11)
		check_equal(grid.playable_area, plain.playable_area, "%s: pools take no playable area" % shape)
		check_equal(grid.find_regions().count(), 1, "%s: still one region" % shape)
		var cells := grid.pool_cells()
		check(cells.size() >= 4, "%s: at least one pool fits (%d cells)" % [shape, cells.size()])
		check(cells.size() < grid.playable_area * 0.2, "%s: pools leave most of the ice solid (%d)" % [shape, cells.size()])
		for cell in cells:
			check(grid.is_open(Vector2i(cell)) and grid.is_pool(Vector2i(cell)), "%s: pool cell %s is open" % [shape, cell])


func test_pools_keep_clear_of_filled_cells() -> void:
	for shape in FloeShape.ALL:
		for seed_value in 4:
			var grid := Grid.new(Grid.DEFAULT_WIDTH, Grid.DEFAULT_HEIGHT, shape, 5, seed_value)
			for cell in grid.pool_cells():
				for oy in range(-1, 2):
					for ox in range(-1, 2):
						var near := Vector2i(cell) + Vector2i(ox, oy)
						check(grid.is_open(near), "%s seed %d: pool at %s touches filled %s" % [shape, seed_value, cell, near])


func test_same_seed_same_pools() -> void:
	var a := Grid.new(Grid.DEFAULT_WIDTH, Grid.DEFAULT_HEIGHT, FloeShape.ISLE, 3, 5)
	var b := Grid.new(Grid.DEFAULT_WIDTH, Grid.DEFAULT_HEIGHT, FloeShape.ISLE, 3, 5)
	var c := Grid.new(Grid.DEFAULT_WIDTH, Grid.DEFAULT_HEIGHT, FloeShape.ISLE, 3, 6)
	check(a.pool_cells() == b.pool_cells(), "repeatable")
	check(a.pool_cells() != c.pool_cells(), "another seed, other pools")


func test_walls_cannot_start_on_a_pool() -> void:
	var board := Board.new(0.2, 3, Grid.new(Grid.DEFAULT_WIDTH, Grid.DEFAULT_HEIGHT, FloeShape.OPEN, 3, 2))
	var pool := _first_pool(board.grid)
	check(board.grid.in_bounds(pool), "has a pool")
	check_equal(board.start_blocker(pool), "pool", "blocked by meltwater")
	check(not board.start_wall(pool, false), "no wall starts there")
	check_equal(board.walls_started, 0, "nothing started")


func test_walls_grow_across_pools_and_captures_fill_them() -> void:
	var grid := Grid.new(Grid.DEFAULT_WIDTH, Grid.DEFAULT_HEIGHT, FloeShape.OPEN, 1, 3)
	var pool := _first_pool(grid)
	# Start on solid ice in the pool's column, beyond it, and wall the column.
	var start := Vector2i(pool.x, 1)
	while grid.is_pool(start):
		start.y += 1
	check(grid.is_open(start) and not grid.is_pool(start), "solid ice above the pool")
	var board := Board.new(0.2, 3, grid)
	var ball_x := 3.5 if pool.x > 24 else 44.5
	board.add_ball(Ball.new(Vector2(ball_x, 16.5), Vector2.ZERO))
	check(board.start_wall(start, true), "wall starts on solid ice")
	_finish_walls(board)
	check(grid.is_filled(pool), "the wall dug across the pool")
	check(not grid.is_pool(pool), "a filled pool is no longer meltwater")
	check(board.captured_cells > 0, "and captured the far side")
	var far := Vector2i(1 if pool.x < 24 else 46, 16)
	check(grid.is_filled(far), "the side without the penguin packed into snow")


func test_stage_table_pools() -> void:
	for number in range(1, 4):
		check_equal(StageTable.stage(number).get("pools", 0), 0, "stage %d: no meltwater" % number)
	var first := -1
	for number in range(1, 40):
		var pools: int = StageTable.stage(number).get("pools", -1)
		check(pools >= 0 and pools <= StageTable.ENDLESS_MAX_POOLS, "stage %d: a sane pool count" % number)
		if StageTable.first_pools(number):
			check_equal(first, -1, "only one stage is the first with pools")
			first = number
	check_equal(first, 4, "meltwater arrives on stage 4")


func test_run_builds_the_stage_pools() -> void:
	var run := Run.new(9)
	run.stage = 4
	var board := run.start_stage()
	check(not board.grid.pool_cells().is_empty(), "stage 4 has meltwater")
	run.stage = 5
	check(run.start_stage().grid.pool_cells().is_empty(), "stage 5 doesn't")
	run.pools_override = 2
	check(not run.start_stage().grid.pool_cells().is_empty(), "the override adds some")
