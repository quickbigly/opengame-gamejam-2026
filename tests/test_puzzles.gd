extends TestSuite
## Puzzle floes (Puzzles), the hand-made floes they're made of (FloeLayout, Grid.from_layout), the
## editor's painting and its share codes.


# --- The puzzles --------------------------------------------------------------------------------

func test_there_are_twenty_puzzles_with_their_own_ids() -> void:
	check_equal(Puzzles.count(), 20, "puzzle count")
	var ids := {}
	for index in Puzzles.count():
		ids[Puzzles.id(index)] = true
		check(Puzzles.puzzle_name(index) != "", "puzzle %d has a name" % index)
	check_equal(ids.size(), Puzzles.count(), "every puzzle has its own id")
	check_equal(Puzzles.id(17), "emperors_court", "ids drop apostrophes and spaces")


func test_every_puzzle_is_ready_to_play() -> void:
	for index in Puzzles.count():
		var floe := Puzzles.layout(index)
		check_equal(floe.problems(), [] as Array[String], "%s has nothing stopping play" % Puzzles.puzzle_name(index))
		check(floe.par > 0, "%s has a par" % Puzzles.puzzle_name(index))
		check(not floe.creatures.is_empty(), "%s has creatures" % Puzzles.puzzle_name(index))


## The gate: each puzzle's scripted solution clears it in par walls or fewer.
func test_every_puzzle_is_solvable_at_par() -> void:
	for index in Puzzles.count():
		var floe := Puzzles.layout(index)
		var solution: Array = Puzzles.ALL[index]["solution"]
		check_equal(solution.size(), floe.par, "%s: par is its solution's walls" % Puzzles.puzzle_name(index))
		var result := Puzzles.replay(floe, solution)
		check(result["cleared"], "%s: the solution clears it (%s)" % [Puzzles.puzzle_name(index), result])
		check(result["walls"] <= floe.par, "%s: in par walls or fewer (%d, par %d)" % [Puzzles.puzzle_name(index), result["walls"], floe.par])
		check_equal(result["refused"], 0, "%s: every wall of the solution starts" % Puzzles.puzzle_name(index))
		check_equal(Puzzles.stars(floe.par, result["walls"]), 3, "%s: three stars at par" % Puzzles.puzzle_name(index))


## The game plays a puzzle as the test does: the run's board takes the same solution to a clear.
func test_a_puzzle_run_plays_like_its_replay() -> void:
	for index in Puzzles.count():
		var run := Run.for_layout(Puzzles.layout(index), index)
		var result := Puzzles.replay_on(run.start_stage(), Puzzles.ALL[index]["solution"])
		check(result["cleared"] and result["walls"] <= Puzzles.par(index), "%s clears at par in a run (%s)" % [Puzzles.puzzle_name(index), result])


func test_replays_are_the_same_every_time() -> void:
	var floe := Puzzles.layout(5)
	var solution: Array = Puzzles.ALL[5]["solution"]
	var first := Puzzles.replay(floe, solution)
	var second := Puzzles.replay(Puzzles.layout(5), solution)
	check_equal(second, first, "the same solution plays out the same")


func test_no_walls_clears_nothing() -> void:
	var result := Puzzles.replay(Puzzles.layout(0), [])
	check(not result["cleared"], "a puzzle needs walls")
	check_equal(result["walls"], 0, "no walls started")


func test_stars() -> void:
	check_equal(Puzzles.stars(3, 2), 3, "under par")
	check_equal(Puzzles.stars(3, 3), 3, "at par")
	check_equal(Puzzles.stars(3, 3 + Puzzles.STAR_SLACK), 2, "within the slack")
	check_equal(Puzzles.stars(3, 4 + Puzzles.STAR_SLACK), 1, "any clear")
	check_equal(Puzzles.stars(3, 1, false), 0, "not cleared")
	var best := {Puzzles.id(0): {"stars": 3, "walls": 1}, Puzzles.id(4): {"stars": 2, "walls": 5}, "gone": {"stars": 3}}
	check_equal(Puzzles.total_stars(best), 5, "total stars count only the puzzles there are")


func test_a_puzzle_run_has_no_upgrades_and_one_floe() -> void:
	var run := Run.for_layout(Puzzles.layout(2), 2)
	check_equal(run.mode, "puzzle", "mode")
	check(run.is_one_floe(), "one floe")
	var board := run.start_stage()
	check_equal(board.balls.size(), Puzzles.layout(2).make_balls().size(), "the layout's creatures")
	check_equal(board.lives, Puzzles.layout(2).lives, "the layout's mittens")
	check(run.goal.is_empty(), "no goal")
	check_equal(run.plan()["shape"], "custom", "the layout's plan")
	check(Run.from_save(run.to_save()) == null, "a puzzle isn't saved to continue")


# --- Hand-made floes ------------------------------------------------------------------------------

func _rows_floe() -> FloeLayout:
	# 24 characters over 48 cells: each one a 2 × 2 block.
	var rows := []
	for y in 16:
		var row := ""
		for x in 24:
			if x == 12:
				row += "#"
			elif y == 4 and x == 4:
				row += "p"
			elif y == 4 and x == 18:
				row += "w"
			elif y == 10 and x == 6:
				row += "o"
			elif y == 12 and x == 16:
				row += "I"
			elif y == 2 and (x == 2 or x == 20):
				row += "@"
			else:
				row += "."
		rows.append(row)
	return FloeLayout.from_rows(rows, {"name": "Test", "limit": 0.2, "lives": 4, "par": 2, "headings": "35"})


func test_rows_make_a_floe() -> void:
	var floe := _rows_floe()
	check_equal(floe.width, Grid.DEFAULT_WIDTH, "width")
	check_equal(floe.ground_at(Vector2i(24, 10)), FloeLayout.SNOW, "the snow column")
	check_equal(floe.ground_at(Vector2i(25, 10)), FloeLayout.SNOW, "two cells wide")
	check_equal(floe.ground_at(Vector2i(0, 10)), FloeLayout.SEA, "the rim is sea")
	check_equal(floe.terrain_at(Vector2i(12, 20)), Grid.TERRAIN_POOL, "meltwater")
	check_equal(floe.creatures.size(), 2, "two creatures")
	check_equal(floe.creatures[0]["kind"], Ball.Kind.BASIC, "a penguin first")
	check_equal(floe.creatures[0]["at"], Vector2(9, 9), "at its block's middle")
	check_equal(floe.creatures[1]["heading"], 5, "headings in reading order")
	check_equal(floe.igloos, [Vector2i(32, 24)] as Array[Vector2i], "the igloo")
	check_equal(floe.holes.size(), 2, "two holes")
	check_equal([floe.name, floe.limit, floe.lives, floe.par], ["Test", 0.2, 4, 2], "the rules")


func test_a_layout_grid() -> void:
	var floe := _rows_floe()
	var grid := floe.make_grid()
	check(grid.is_filled(Vector2i(24, 10)), "snow is filled")
	check(grid.is_fixed(Vector2i(24, 10)), "and stays")
	check(grid.is_filled(Vector2i(0, 0)), "the rim")
	check(grid.is_open(Vector2i(9, 9)), "ice is open")
	check(grid.is_igloo(Vector2i(33, 25)), "the igloo")
	check(grid.is_pool(Vector2i(12, 20)), "the pool")
	check_equal(grid.hole_pairs().size(), 1, "the holes pair")
	check(grid.shape.begins_with("custom:"), "a shape of its own: %s" % grid.shape)
	check(grid.shape != Puzzles.layout(0).make_grid().shape, "another floe's shape differs")


func test_empty_rooms_are_filled() -> void:
	var floe := FloeLayout.new()
	for y in floe.height:
		floe.paint(Vector2i(24, y), "snow")
	floe.place_creature(Ball.Kind.BASIC, Vector2i(10, 10))
	var open := floe.make_grid(false).open_count()
	var grid := floe.make_grid()
	check(grid.is_open(Vector2i(10, 10)), "the creature's room is open")
	check(grid.is_filled(Vector2i(36, 10)), "the empty room is filled")
	check(grid.open_count() < open, "fewer open cells than unfilled (%d, %d)" % [grid.open_count(), open])
	check_equal(grid.playable_area, grid.open_count(), "the playable area is what's open")


func test_a_layout_board() -> void:
	var floe := _rows_floe()
	var board := floe.make_board()
	check_equal(board.balls.size(), 2, "both creatures")
	check_equal(board.lives, 4, "mittens")
	check_near(board.balls[0].position, Vector2(9, 9), "the penguin's start")
	check_near(board.balls[0].velocity.normalized(), FloeLayout.heading_vector(3), "its heading")
	check_equal(board.state, Board.State.PLAYING, "playing")


func test_krill_and_pairs_from_a_layout() -> void:
	var floe := FloeLayout.new()
	floe.place_creature(Ball.Kind.KRILL, Vector2i(10, 10))
	floe.place_creature(Ball.Kind.PAIR, Vector2i(30, 10))
	floe.place_creature(Ball.Kind.PAIR, Vector2i(30, 20))
	var balls := floe.make_balls()
	check_equal(balls.size(), Ball.KRILL_COUNT + 2, "a swarm and a pair")
	check_equal(balls[-1].pair_id, balls[-2].pair_id, "the pair are mates")
	check(balls[-1].pair_id >= 0, "with an id")


# --- The editor's painting ------------------------------------------------------------------------

func test_painting() -> void:
	var floe := FloeLayout.new()
	check(floe.paint(Vector2i(5, 5), "snow"), "snow")
	check(not floe.paint(Vector2i(5, 5), "snow"), "snow again changes nothing")
	check(not floe.paint(Vector2i(0, 5), "ice"), "the rim can't be painted")
	check(floe.paint(Vector2i(6, 5), "slick"), "slick")
	check_equal([floe.ground_at(Vector2i(6, 5)), floe.terrain_at(Vector2i(6, 5))], [FloeLayout.ICE, Grid.TERRAIN_SLICK], "slick is on ice")
	check(not floe.paint(Vector2i(6, 5), "lava"), "no such brush")
	floe.place_creature(Ball.Kind.BIG, Vector2i(8, 8), 2)
	check(floe.paint(Vector2i(8, 8), "sea"), "sea")
	check(floe.creatures.is_empty(), "takes the creature with it")


func test_pieces() -> void:
	var floe := FloeLayout.new()
	check(floe.place_igloo(Vector2i(10, 10)), "an igloo")
	check(not floe.place_igloo(Vector2i(46, 10)), "not over the rim")
	check(floe.place_hole(Vector2i(20, 20)), "a hole")
	check(not floe.place_hole(Vector2i(20, 20)), "not twice")
	check(floe.place_creature(Ball.Kind.SWIFT, Vector2i(30, 5), 9), "a creature")
	check_equal(floe.creatures[0]["heading"], 1, "headings wrap")
	check(floe.turn_creature(Vector2i(30, 5)), "turned")
	check_equal(floe.creatures[0]["heading"], 2, "to the next")
	check(floe.turn_creature(Vector2i(30, 5), -3), "turned back")
	check_equal(floe.creatures[0]["heading"], 7, "wrapping")
	check(not floe.turn_creature(Vector2i(31, 5)), "nothing to turn there")
	check(floe.remove_at(Vector2i(11, 11)), "the igloo goes")
	check(floe.igloos.is_empty(), "gone")
	check(floe.place_creature(Ball.Kind.BASIC, Vector2i(20, 20)), "a creature on the hole")
	check(floe.holes.is_empty(), "takes the hole's place")
	floe.paint(Vector2i(3, 3), "snow")
	floe.clear()
	check(floe.creatures.is_empty() and floe.holes.is_empty() and floe.igloos.is_empty(), "clear takes the pieces")
	check_equal(floe.ground_at(Vector2i(3, 3)), FloeLayout.ICE, "and the paint")


func test_problems() -> void:
	var floe := FloeLayout.new()
	check_equal(floe.problems().size(), 1, "no creatures is a problem")
	floe.place_creature(Ball.Kind.BASIC, Vector2i(10, 10))
	check_equal(floe.problems(), [] as Array[String], "one creature on an open floe is ready")
	floe.place_hole(Vector2i(30, 20))
	check_equal(floe.problems().size(), 1, "a hole on its own")
	floe.place_hole(Vector2i(35, 20))
	floe.place_creature(Ball.Kind.PAIR, Vector2i(20, 20))
	check_equal(floe.problems().size(), 1, "half a pair")
	floe.place_creature(Ball.Kind.PAIR, Vector2i(25, 25))
	check_equal(floe.problems(), [] as Array[String], "both mates")
	# Four rooms of a quarter each, a penguin in each: huddled already under a loose limit.
	var rooms := FloeLayout.new()
	for y in rooms.height:
		for x in [12, 24, 36]:
			rooms.paint(Vector2i(x, y), "snow")
	for x in [6, 18, 30, 42]:
		rooms.place_creature(Ball.Kind.BASIC, Vector2i(x, 16))
	check_equal(rooms.problems(), [] as Array[String], "a tight limit leaves work to do")
	rooms.limit = FloeLayout.LIMIT_RANGE.y
	var tiny := rooms
	check_equal(tiny.problems().size(), 1, "huddled before a wall: %s" % [tiny.problems()])


# --- Share codes ----------------------------------------------------------------------------------

func test_share_codes_round_trip() -> void:
	for index in Puzzles.count():
		var floe := Puzzles.layout(index)
		var code := floe.to_code()
		check(code.begins_with(FloeLayout.CODE_PREFIX), "the prefix")
		var back := FloeLayout.from_code(code)
		check(back != null and back.same_as(floe), "%s comes back the same" % Puzzles.puzzle_name(index))
		check(back != null and back.to_code() == code, "%s's code is stable" % Puzzles.puzzle_name(index))
	var custom := _rows_floe()
	custom.name = "Pingu's ünïcode floe ❄"
	custom.speed = 1.3
	custom.paint(Vector2i(40, 30), "fish")
	custom.place_creature(Ball.Kind.KRILL, Vector2i(40, 5), 6)
	var back := FloeLayout.from_code(custom.to_code())
	check(back != null and back.same_as(custom), "a painted floe comes back the same")
	check_equal(back.name if back else "", custom.name, "with its name")
	check_near(back.speed if back else 0.0, 1.3, "and its speed", 0.01)
	check(FloeLayout.from_code("  " + custom.to_code() + "\n") != null, "spaces around a pasted code don't matter")


func test_codes_are_short() -> void:
	var code := Puzzles.layout(17).to_code()
	check(code.length() < 600, "a puzzle's code fits a message (%d characters)" % code.length())


func test_garbage_codes_load_nothing() -> void:
	var good := Puzzles.layout(3).to_code()
	for code in ["", "ICED-", "hello", "ICED-!!!!", "ICED-AAAA", "ICED-" + Marshalls.raw_to_base64("not deflate".to_utf8_buffer()),
			good.substr(0, good.length() / 2), good.replace("ICED-", "BOXED-"), "ICED-" + "A".repeat(20000)]:
		check(FloeLayout.from_code(code) == null, "'%s' isn't a floe" % code.left(30))
	var typo := good.substr(0, 20) + ("B" if good[20] != "B" else "C") + good.substr(21)
	check(FloeLayout.from_code(typo) == null, "a mistyped code fails its checksum")
	# A valid stream with numbers out of range.
	var floe := Puzzles.layout(3)
	floe.lives = 99
	check(FloeLayout.from_code(floe.to_code()) == null, "mittens out of range")
	var wide := FloeLayout.new()
	wide.creatures.append({"kind": 99, "at": Vector2(5, 5), "heading": 0})
	check(FloeLayout.from_code(wide.to_code()) == null, "no such creature")


func test_copies_are_their_own() -> void:
	var floe := _rows_floe()
	var other := floe.copy()
	check(other.same_as(floe), "a copy is the same")
	other.paint(Vector2i(5, 5), "snow")
	other.creatures[0]["heading"] = 0
	check(not other.same_as(floe), "until it's changed")
	check_equal(floe.creatures[0]["heading"], 3, "the original keeps its own")
	check_equal(floe.ground_at(Vector2i(5, 5)), FloeLayout.ICE, "and its paint")
