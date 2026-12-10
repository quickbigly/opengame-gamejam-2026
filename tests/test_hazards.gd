extends TestSuite
## Phase 2 terrain and hazards: the terrain layer, slick ice, drifts, fish, thin ice, wind, bergs,
## cracks and the leopard seal, plus Board snapshots.


func _board(grid: Grid = null) -> Board:
	return Board.new(0.2, 3, grid if grid else Grid.new())


func _steps(board: Board, seconds: float) -> void:
	for i in int(seconds / Board.STEP):
		board.step()


func _events_of(board: Board, seconds: float, type: String) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	for i in int(seconds / Board.STEP):
		board.step()
		for event in board.take_events():
			if event["type"] == type:
				found.append(event)
	return found


## Paints a terrain kind over a block of cells (tests only; Grid places it by seed in play).
func _paint(grid: Grid, kind: int, rect: Rect2i) -> void:
	var layer: PackedByteArray = grid.layers()[3]
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			grid._terrain[grid.index_of(Vector2i(x, y))] = kind
	grid.version += 1


func test_terrain_is_placed_by_seed_and_leaves_old_layouts_alone() -> void:
	var plain := Grid.new(48, 32, FloeShape.ISLE, 2, 77, 2, 1)
	var hazards := {"slick": 2, "drift": 2, "thin": 1, "fish": 2}
	var a := Grid.new(48, 32, FloeShape.ISLE, 2, 77, 2, 1, hazards)
	var b := Grid.new(48, 32, FloeShape.ISLE, 2, 77, 2, 1, hazards)
	check_equal(a.layers()[3], b.layers()[3], "same seed, same terrain")
	check_equal(a.layers()[0], plain.layers()[0], "the cells are the old layout's")
	check_equal(a.pool_cells(), plain.pool_cells(), "and so are the pools")
	for kind in [Grid.TERRAIN_SLICK, Grid.TERRAIN_DRIFT, Grid.TERRAIN_THIN, Grid.TERRAIN_FISH]:
		check(a.has_terrain(kind), "terrain %d placed" % kind)
		for c in a.terrain_cells(kind):
			check(a.is_open(Vector2i(c)), "terrain %d on open ice" % kind)
	var other := Grid.new(48, 32, FloeShape.ISLE, 2, 78, 2, 1, hazards)
	check(other.layers()[3] != a.layers()[3], "another seed, other patches")


func test_slick_and_drift_change_the_slide() -> void:
	var grid := Grid.new()
	_paint(grid, Grid.TERRAIN_SLICK, Rect2i(1, 1, 20, 30))
	_paint(grid, Grid.TERRAIN_DRIFT, Rect2i(27, 1, 20, 30))
	check_near(grid.slide_factor(grid.index_of(Vector2i(5, 5))), 1.3, "slick")
	check_near(grid.slide_factor(grid.index_of(Vector2i(30, 5))), 0.7, "drift")
	check_near(grid.slide_factor(grid.index_of(Vector2i(24, 5))), 1.0, "plain ice")
	var plain_grid := Grid.new()
	var plain := Ball.new(Vector2(10.5, 16.5), Vector2(1, 0))
	var fast := Ball.new(Vector2(10.5, 16.5), Vector2(1, 0))
	var slow := Ball.new(Vector2(35.5, 16.5), Vector2(1, 0))
	plain.step(plain_grid, 0.1)
	fast.step(grid, 0.1)
	slow.step(grid, 0.1)
	var base := plain.position.x - 10.5
	check_near((fast.position.x - 10.5) / base, 1.3, "1.3× on slick ice")
	check_near((slow.position.x - 35.5) / base, 0.7, "0.7× in a drift")


func test_walls_dig_faster_through_drifts() -> void:
	var plain := _board()
	var drifted := Grid.new()
	_paint(drifted, Grid.TERRAIN_DRIFT, Rect2i(1, 1, 46, 30))
	var drift := _board(drifted)
	plain.start_wall(Vector2i(24, 16), false)
	drift.start_wall(Vector2i(24, 16), false)
	for i in 30:
		plain.step()
		drift.step()
	check_near(drift.halves[0].length / plain.halves[0].length, Board.DRIFT_DIG, "1.5× as far", 0.05)


func test_fish_caught_by_a_capture_charge_actives_and_pay_xp() -> void:
	var run := Run.new(1)
	run.upgrades = {"freeze": 1}
	var board := run.start_stage()
	board.active_charge = 0
	_paint(board.grid, Grid.TERRAIN_FISH, Rect2i(40, 10, 2, 2))
	_paint(board.grid, Grid.TERRAIN_FISH, Rect2i(40, 20, 2, 2))
	board.balls[0].position = Vector2(10.5, 16.5)
	var xp := run.xp
	for y in range(1, board.grid.height - 1):
		board.grid.fill(Vector2i(30, y))
	board._capture(0)
	var caught := 0
	for event in board.take_events():
		run.handle_event(event)
		if event["type"] == "fish_caught":
			caught = event["piles"]
	check_equal(caught, 2, "two piles")
	check_equal(board.active_charge, 2, "a charge each")
	check(run.xp > xp, "experience paid")
	check(not board.grid.has_terrain(Grid.TERRAIN_FISH), "eaten")


func test_a_wall_on_thin_ice_crumbles_unless_anchored() -> void:
	var grid := Grid.new()
	_paint(grid, Grid.TERRAIN_THIN, Rect2i(20, 1, 3, 30))
	for y in range(1, 31):
		grid.fill(Vector2i(19, y))
		grid.fill(Vector2i(23, y))
	var board := _board(grid.copy())
	for y in range(1, 31):
		board.grid.fill(Vector2i(22, y))  # an earlier wall, itself on thin ice
	board.add_ball(Ball.new(Vector2(5.5, 20.5), Vector2(1, 1)))
	board.add_ball(Ball.new(Vector2(40.5, 20.5), Vector2(-1, 1)))
	board.add_ball(Ball.new(Vector2(20.5, 20.5), Vector2(0, 1)))
	check(board.start_wall(Vector2i(21, 8), false), "a wall across the thin ice")
	var cracking := _events_of(board, 1.0, "wall_cracking")
	check_equal(cracking.size(), 1, "one end meets thin ice: it cracks")
	check(board.grid.is_filled(Vector2i(21, 8)), "still standing")
	var crumbled := _events_of(board, Board.CRUMBLE_TIME + 0.1, "wall_crumbled")
	check_equal(crumbled.size(), 1, "and crumbles")
	check(board.grid.is_open(Vector2i(21, 8)), "open ice again")
	# Both ends on snow that isn't thin: it holds.
	var held := _board(grid.copy())
	held.add_ball(Ball.new(Vector2(5.5, 20.5), Vector2(1, 1)))
	held.add_ball(Ball.new(Vector2(40.5, 20.5), Vector2(-1, 1)))
	held.add_ball(Ball.new(Vector2(21.5, 20.5), Vector2(0, 1)))
	check(held.start_wall(Vector2i(21, 8), false), "the same wall, anchored")
	check(_events_of(held, 2.0, "wall_cracking").is_empty(), "anchored at both ends, it holds")


func test_wind_bends_headings_and_turns_every_four_walls() -> void:
	var board := _board()
	board.hazard_seed = 5
	board.start_wind()
	check(board.wind_on and board.wind.length() > 0.99, "a wind")
	var ball := Ball.new(Vector2(24.5, 16.5), -board.wind.rotated(0.5))
	board.add_ball(ball)
	var before := ball.velocity.normalized().dot(board.wind)
	Board.interact(board.balls, board.context(), 0.5)
	check(ball.velocity.normalized().dot(board.wind) > before, "bent downwind")
	var first := board.wind
	var turned := 0
	for i in Board.WIND_WALLS:
		board._after_wall(i, {"wall_cells": PackedVector2Array(), "solid": 1, "halves": 2, "ends": []})
		for event in board.take_events():
			if event["type"] == "wind_changed":
				turned += 1
	check_equal(turned, 1, "turned once in four walls")
	check(not board.wind.is_equal_approx(first), "to a new direction")


func test_bergs_drift_bounce_and_stop_walls() -> void:
	var grid := Grid.new(48, 32, FloeShape.OPEN, 0, 3, 0, 0, {"berg": 1})
	check_equal(grid.bergs.size(), 1, "a berg")
	var start := grid.bergs[0]
	check(grid.is_filled(start.position + Vector2i.ONE), "it's solid")
	var board := _board(grid)
	_steps(board, 3.05)
	var now := board.grid.bergs[0]
	check(now.position != start.position, "it drifted")
	check_equal(absi(now.position.x - start.position.x), 3, "a cell a second")
	check(board.grid.is_open(start.position) or now.has_point(start.position), "and left open ice behind")
	_steps(board, 60.0)
	check(board.grid.bergs.size() == 1, "still drifting a minute later")
	var area := board.grid.open_count()
	check_equal(area, Grid.new(48, 32).open_count() - Grid.BERG_SIZE * Grid.BERG_SIZE, "filled only where it sits")


func test_cracks_grow_with_walls_and_a_side_sinks() -> void:
	var grid := Grid.new(48, 32, FloeShape.OPEN, 0, 11, 0, 0, {"cracks": true})
	check(grid.fault.size() > 10, "a fault line planned")
	var board := _board(grid)
	board.add_ball(Ball.new(Vector2(grid.fault[0]) + Vector2(0.5, 0.5) + Vector2(0, 0), Vector2(1, 1)))
	var steps := 0
	var sank := false
	while not board.grid.fault_complete() and steps < 40:
		board._after_wall(steps, {"wall_cells": PackedVector2Array(), "solid": 1, "halves": 2, "ends": []})
		for event in board.take_events():
			if event["type"] == "floe_sank":
				sank = true
		steps += 1
	check(board.grid.fault_complete(), "the fault crossed the floe")
	check_equal(steps, ceili(float(grid.fault.size()) / Board.FAULT_STEP), "3 cells a wall")
	check(sank, "an empty side sank")
	check(board.grid.open_count() < Grid.new().open_count() * 0.9, "the floe shrank")
	check_near(board.pen_limit_cells(), Grid.new().playable_area * 0.2, "the limit is a share of the original floe", 0.5)


func test_leopard_warns_then_breaks_walls_near_its_hole() -> void:
	var grid := Grid.new(48, 32, FloeShape.OPEN, 0, 4, 0, 1)
	var board := _board(grid)
	board.leopard = true
	board.leopard_timer = Board.LEOPARD_WARN + 0.05
	var warnings := _events_of(board, 0.2, "leopard_warning")
	check_equal(warnings.size(), 1, "bubbles first")
	var hole: Vector2i = warnings[0]["cell"]
	check(board.grid.is_hole(hole), "at a breathing hole")
	var start := hole + Vector2i(2, 0) if board.grid.is_open(hole + Vector2i(2, 0)) else hole - Vector2i(2, 0)
	board.leopard_timer = 0.05
	check(board.start_wall(start, true), "a wall beside the hole")
	var broken := false
	var surfaced := false
	for i in int(Board.LEOPARD_WARN / Board.STEP) + 10:
		board.step()
		for event in board.take_events():
			surfaced = surfaced or event["type"] == "leopard_surfaced"
			broken = broken or event["type"] == "half_broken"
		if surfaced:
			break
	check(surfaced, "it surfaced")
	check(broken, "and broke the wall")
	check_equal(board.lives, 2, "a mitten")
	check(board.leopard_position().x >= 0.0, "it has a place under the ice")


func test_snapshot_and_restore_put_the_board_back() -> void:
	var run := Run.new(8)
	run.stage = 6
	var board := run.start_stage()
	board.start_wall(Vector2i(24, 16), true)
	_steps(board, 0.5)
	var snap := board.snapshot()
	var positions := []
	for ball in board.balls:
		positions.append(ball.position)
	var open := board.grid.open_count()
	var time := board.time
	var version := board.grid.version
	_steps(board, 2.0)
	board.restore(snap)
	check_near(board.time, time, "time")
	check_equal(board.grid.open_count(), open, "grid")
	check(board.grid.version > version, "the grid version moved on")
	for i in positions.size():
		check(board.balls[i].position.is_equal_approx(positions[i]), "ball %d" % i)
	# Replaying from a snapshot is deterministic.
	_steps(board, 1.0)
	var after := board.balls[0].position
	board.restore(snap)
	_steps(board, 1.0)
	check(board.balls[0].position.is_equal_approx(after), "same again")


func test_run_places_the_stage_hazards() -> void:
	for number in range(1, StageTable.count() + 9):
		var run := Run.new(2)
		run.stage = number
		var plan := run.plan()
		var board := run.start_stage()
		check_equal(board.leopard, plan.get("leopard", false), "stage %d leopard" % number)
		check_equal(board.wind_on, plan.get("wind", false) or run.has_mutator("blizzard"), "stage %d wind" % number)
		if plan.get("leopard", false):
			check(plan.get("holes", 0) > 0, "stage %d: the leopard needs holes" % number)
		if plan.get("berg", 0) > 0:
			check(board.grid.bergs.size() > 0, "stage %d has a berg" % number)
		if plan.get("cracks", false):
			check(not board.grid.fault.is_empty(), "stage %d has a fault" % number)
	var first: Array[String] = StageTable.new_hazards(2)
	check_equal(first, ["drift"] as Array[String], "drifts arrive on stage 2")


func test_no_terrain_assist_clears_hazards() -> void:
	var run := Run.new(2)
	run.no_terrain = "all"
	run.stage = 9
	var board := run.start_stage()
	check(not board.leopard, "no leopard")
	run.stage = 10
	board = run.start_stage()
	check(board.grid.fault.is_empty(), "no fault")
	Run.no_terrain = ""  # a static: leave it as found
