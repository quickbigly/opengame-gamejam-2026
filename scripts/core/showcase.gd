class_name Showcase
extends RefCounted
## The boards the menus stand over: the title's small floe, with three penguins sliding about on
## it, and the victory's colony, every kind of creature gathering under the aurora into one
## sleeping huddle (Huddle). Both are ordinary boards, stepped by the field like a stage, with no
## walls and nothing to win or lose.

const TITLE_PENGUINS := 3
## The title floe's huddle limit: three penguins' room is far more than the isle, so nothing
## locks and they slide on for ever.
const TITLE_LIMIT := 0.2
## The colony: one of each of these kinds, then penguins up to COLONY_SIZE, starting in a ring this
## far from the floe's middle (cells), each facing in.
const COLONY_KINDS: Array[int] = [Ball.Kind.EMPEROR, Ball.Kind.BIG, Ball.Kind.SWIFT, Ball.Kind.SKATER,
	Ball.Kind.SHY, Ball.Kind.CHICK, Ball.Kind.HOPPER, Ball.Kind.PAIR, Ball.Kind.SEAL, Ball.Kind.EGG]
const COLONY_SIZE := 16
const COLONY_RING := 9.0


## The title's floe: an isle in the sea with three penguins on it, placed by `seed_value`.
static func title_board(seed_value: int) -> Board:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var board := Board.new(TITLE_LIMIT, 3, Grid.new(Grid.DEFAULT_WIDTH, Grid.DEFAULT_HEIGHT, FloeShape.ISLE))
	board.spawn_balls(TITLE_PENGUINS, rng)
	return board


## The victory's colony on the isle: everyone in one space whose limit is the whole floe, so it
## locks at once and each waddles in to the pile. `gathered` starts them in it, asleep (reduced
## motion). The board's events (the lock, the clear) are already taken.
static func colony_board(gathered: bool) -> Board:
	var grid := Grid.new(Grid.DEFAULT_WIDTH, Grid.DEFAULT_HEIGHT, FloeShape.ISLE)
	var board := Board.new(1.0, 3, grid)
	var centre := Vector2(grid.width, grid.height) * 0.5
	var colony: Array[Ball] = []
	for i in COLONY_SIZE:
		var kind: Ball.Kind = COLONY_KINDS[i] if i < COLONY_KINDS.size() else Ball.Kind.BASIC
		var angle := TAU * i / COLONY_SIZE
		var at := centre
		# Each starts on the ring, nearer in where the isle is narrower; the egg (which can't
		# waddle) lies in the middle, and the colony gathers round it.
		var ring := 0.0 if kind == Ball.Kind.EGG else COLONY_RING
		while ring > 0.0:
			at = centre + Vector2(cos(angle), sin(angle) * 0.7) * ring
			if not grid.circle_hits_filled(at, Ball.DEFAULT_RADIUS * Ball.radius_scale(kind) + 0.2):
				break
			ring -= 0.5
		var ball := Ball.of_kind(kind, at, centre - at, Ball.DEFAULT_SPEED, Ball.DEFAULT_RADIUS)
		ball.pair_id = -1
		if kind == Ball.Kind.SEAL:
			ball.awake = false
		colony.append(ball)
	board.place_balls(colony)
	if gathered:
		for ball in board.balls:
			if ball.pile_at.x >= 0.0:
				ball.position = ball.pile_at
				ball.settled = true
	board.take_events()
	return board
