extends TestSuite
## Huddle celebration: a locked huddle's creatures waddle into a sleeping pile inside their space.


func _ball(x: float, y: float, radius := Ball.DEFAULT_RADIUS) -> Ball:
	return Ball.new(Vector2(x, y), Vector2.ZERO, radius)


## A board whose left 11 columns are one locked huddle holding `balls` (the wall at x = 12 takes
## the empty right side).
func _locked_board(balls: Array[Ball]) -> Board:
	var board := Board.new(0.25)  # one creature's room (345) holds the 330 cells left of the wall
	for ball in balls:
		board.add_ball(ball)
	board.start_wall(Vector2i(12, 15), true)
	for i in int(5.0 / Board.STEP):
		board.step()
		if board.halves.is_empty():
			break
	return board


func test_pile_places_fit_their_space_and_keep_apart() -> void:
	var grid := Grid.new()
	var cells := PackedVector2Array()
	for y in range(5, 12):
		for x in range(4, 12):
			cells.append(Vector2(x, y))
	var balls: Array[Ball] = [_ball(5.5, 6.5), _ball(10.5, 10.5, 0.7), _ball(6.5, 10.5), _ball(9.5, 6.5, 0.26)]
	var spots := Huddle.pile(grid, cells, Vector2(8, 8.5), balls)
	check_equal(spots.size(), balls.size(), "a place each")
	for i in spots.size():
		check(not grid.circle_hits_filled(spots[i], balls[i].radius), "place %d is clear of snow" % i)
		check(cells.has(spots[i].floor()), "place %d is in the space" % i)
		check(spots[i].distance_to(Vector2(8, 8.5)) < 2.5, "place %d is near the middle" % i)
		for j in range(i + 1, spots.size()):
			check(spots[i].distance_to(spots[j]) >= (balls[i].radius + balls[j].radius) * Huddle.SNUG - 0.001, "places %d and %d keep apart" % [i, j])
	var reversed := cells.duplicate()
	reversed.reverse()
	check_equal(Huddle.pile(grid, reversed, Vector2(8, 8.5), balls), spots, "the same places whatever the cells' order")


func test_an_egg_keeps_its_place_in_the_pile() -> void:
	var grid := Grid.new()
	var cells := PackedVector2Array()
	for y in range(5, 12):
		for x in range(4, 12):
			cells.append(Vector2(x, y))
	var egg := Ball.of_kind(Ball.Kind.EGG, Vector2(5.5, 6.5), Vector2.ZERO, 0.0, Ball.DEFAULT_RADIUS)
	var balls: Array[Ball] = [_ball(10.5, 10.5), egg]
	var spots := Huddle.pile(grid, cells, Vector2(5.5, 6.5), balls)
	check_equal(spots[1], egg.position, "the egg stays put")
	check(spots[0].distance_to(spots[1]) >= (balls[0].radius + egg.radius) * Huddle.SNUG - 0.001, "the penguin settles beside it")


func test_a_locked_huddle_waddles_into_a_pile_and_sleeps() -> void:
	var balls: Array[Ball] = [_ball(2.5, 3.5), _ball(9.5, 26.5), _ball(3.5, 20.5)]
	var board := _locked_board(balls)
	check_equal(board.locked_count(), 3, "all three huddled")
	var region := board.pens[0].region
	for ball in balls:
		check(ball.pile_at.x >= 0.0, "a place in the pile")
		check_equal(board.regions.region_at(Vector2i(ball.pile_at.floor())), region, "the place is in its space")
	var start := balls[0].position
	for i in int(20.0 / Board.STEP):
		board.step()
		for ball in balls:
			check(not board.grid.circle_hits_filled(ball.position, ball.radius), "never into snow")
			if board.regions.region_at(ball.cell()) != region:
				check(false, "left its space at step %d" % i)
				return
	check(balls[0].position != start, "it waddled")
	for ball in balls:
		check(ball.settled, "asleep in the pile")
		check(ball.position.distance_to(ball.pile_at) < 0.01, "at its place")
	var spread := 0.0
	for a in balls:
		for b in balls:
			spread = maxf(spread, a.position.distance_to(b.position))
	check(spread < 3.0, "together: %.2f cells across" % spread)


func test_pile_state_is_copied_and_the_same_seed_piles_the_same() -> void:
	var a := _locked_board([_ball(2.5, 3.5), _ball(9.5, 26.5)] as Array[Ball])
	var b := _locked_board([_ball(2.5, 3.5), _ball(9.5, 26.5)] as Array[Ball])
	for i in int(1.0 / Board.STEP):
		a.step()
		b.step()
	for i in a.balls.size():
		check_equal(a.balls[i].position, b.balls[i].position, "same place, ball %d" % i)
	var twin := a.balls[0].copy()
	check_equal(twin.pile_at, a.balls[0].pile_at, "copy keeps the place")
	check_equal(twin.settled, a.balls[0].settled, "copy keeps sleep")
	check_equal(twin.pile_stuck, a.balls[0].pile_stuck, "copy keeps headway")


func test_a_space_that_unlocks_wakes_its_pile() -> void:
	var board := _locked_board([_ball(2.5, 3.5), _ball(9.5, 26.5)] as Array[Ball])
	var ball := board.balls[0]
	check(ball.in_pile(), "in the pile")
	var pen := Board.Pen.new()
	pen.locked = false
	pen.balls.append(ball)
	board._lock_pen(pen, -1, false)
	check(not ball.in_pile() and not ball.settled and ball.pile_at.x < 0.0, "woke and slides on")


## A wall dug inside a locked huddle toward the sleeping Old Bull: he wakes and shoves it as he
## would awake, and it never waits on him for ever (it did: asleep he never moved off, so it grew
## back into him again and again, and the balance bot's stage never ended).
func test_a_wall_into_a_sleeping_pile_wakes_it() -> void:
	var bull := Ball.of_kind(Ball.Kind.BULL, Vector2(5.5, 15.5), Vector2(1, 1))
	# And a penguin still free on the right, so the stage goes on.
	var board := _locked_board([bull, _ball(24.5, 15.5)] as Array[Ball])
	check(bull.locked and board.locked_count() == 1, "the Bull huddled, the penguin free")
	for i in int(20.0 / Board.STEP):
		board.step()
	check(bull.settled, "asleep in his pile")
	var row := int(bull.position.y)
	check(board.start_wall(Vector2i(10, row), false), "a wall started beside him in his space")
	var growing_for := 0.0
	for i in int(40.0 / Board.STEP):
		board.step()
		if board.halves.any(func(h: WallHalf) -> bool: return h.is_growing()):
			growing_for += Board.STEP
		else:
			break
	check(growing_for < 20.0, "the wall finished or broke: still growing after %.1f s" % growing_for)
	check(not bull.in_pile() or not bull.settled, "he woke")
