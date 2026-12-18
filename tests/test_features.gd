extends TestSuite
## Feature plan, phase 1: difficulty, Zen, the Daily Floe, near misses, stage goals, banish, and
## the new upgrades and actives (Long Handles, Overflow, Hot Streak, Mitten Insurance, Whistle,
## Blizzard).


func _events_of(events: Array[Dictionary], type: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for event in events:
		if event["type"] == type:
			result.append(event)
	return result


func _run_steps(board: Board, seconds: float) -> Array[Dictionary]:
	var events: Array[Dictionary] = []
	for i in int(seconds / Board.STEP):
		board.step()
		events.append_array(board.take_events())
	return events


func test_difficulty_scales_the_run() -> void:
	var normal := Run.new(7)
	var relaxed := Run.new(7, "relaxed")
	var hard := Run.new(7, "expedition")
	check_equal(normal.lives, Run.DIFFICULTIES["normal"]["lives"], "normal's mittens")
	check_equal(relaxed.lives, Run.DIFFICULTIES["relaxed"]["lives"], "relaxed's mittens")
	check_equal(hard.lives, Run.DIFFICULTIES["expedition"]["lives"], "expedition's mittens")
	check_equal(relaxed.max_lives(), Run.DIFFICULTIES["relaxed"]["cap"], "relaxed's cap")
	for run in [normal, relaxed, hard]:
		var numbers: Dictionary = Run.DIFFICULTIES[run.difficulty]
		var row: Dictionary = StageTable.table(run.difficulty)[0]
		check_near(run.pen_limit(), row["limit"] * numbers["limit"], run.difficulty + ": its tier's limit, scaled")
		check_near(run.ball_speed(), row["speed"] * numbers["speed"], run.difficulty + ": its tier's speed, scaled")
	check_equal(Run.new(7, "nonsense").difficulty, "normal", "unknown difficulty falls back to normal")
	check(relaxed.summary(false)["difficulty"] == "relaxed", "the summary records it")
	check_near(relaxed.start_stage().room_cap, 0.9, "relaxed caps a whole-floe huddle")
	check_near(normal.start_stage().room_cap, 0.0, "normal has no cap")


func test_no_stage_of_any_tier_starts_won() -> void:
	for tier in Run.DIFFICULTY_ORDER:
		for stage in range(1, StageTable.count() + 4):
			var run := Run.new(1003, tier)
			run.stage = stage
			var board := run.start_stage()
			board.step()
			check_equal(board.state, Board.State.PLAYING, "%s stage %d needs a wall" % [tier, stage])


func test_each_tier_plays_its_own_twelve_stages() -> void:
	for tier in Run.DIFFICULTY_ORDER:
		check_equal(StageTable.table(tier).size(), StageTable.count(), tier + " has twelve stages")
		var run := Run.new(3, tier)
		for stage in range(1, StageTable.count() + 1):
			run.stage = stage
			check_equal(run.ball_count(), StageTable.table(tier)[stage - 1]["balls"], "%s stage %d's creatures" % [tier, stage])
	check(StageTable.table("relaxed")[0]["balls"] < StageTable.table("expedition")[0]["balls"], "tier 1 starts gentler than tier 3")
	var bosses := []
	for row in StageTable.table("expedition"):
		bosses.append(row.get("boss", ""))
	check_equal(bosses[3], "bull", "tier 3's first boss")
	check_equal(bosses[7], "leopard", "tier 3's second")
	check_equal(bosses[11], "storm", "tier 3's last")


func test_zen_never_takes_a_mitten() -> void:
	var run := Run.new(3, "normal", "zen")
	run.start_stage()
	check(run.board.infinite_lives, "zen boards keep every mitten")
	var board := Board.new(0.2)
	board.infinite_lives = true
	board.add_ball(Ball.new(Vector2(12.5, 15.5), Vector2.ZERO))
	board.start_wall(Vector2i(12, 18), true)
	var events := _run_steps(board, 1.0)
	var broken := _events_of(events, "half_broken")
	check(not broken.is_empty(), "the wall still breaks")
	check(not broken.is_empty() and broken[0]["costs_life"], "and says it would have cost a mitten")
	check_equal(board.lives, Board.START_LIVES, "but no mitten goes")


func test_daily_seed_is_shared_by_date() -> void:
	check_equal(Run.daily_seed("2026-12-08"), Run.daily_seed("2026-12-08"), "same date, same seed")
	check(Run.daily_seed("2026-12-08") != Run.daily_seed("2026-12-09"), "next day, new seed")
	check(Run.daily_seed("2026-12-08") >= 0, "never negative")
	check_equal(Run.today().length(), 10, "today is YYYY-MM-DD")


func test_long_handles_start_dug_but_never_on_a_penguin() -> void:
	var board := Board.new(0.2)
	board.head_start = 2.0
	board.add_ball(Ball.new(Vector2(22.5, 16.5), Vector2.ZERO))
	check(board.start_wall(Vector2i(20, 16), false), "wall starts")
	var left: WallHalf = board.halves[0] if board.halves[0].direction == Vector2i.LEFT else board.halves[1]
	var right: WallHalf = board.halves[1] if left == board.halves[0] else board.halves[0]
	check_near(left.length, 2.0, "the open side starts 2 cells dug")
	check(right.length < 2.0, "the side with a penguin starts short of it")
	check(not board.balls[0].overlaps_rect(right.rect()), "and doesn't touch it")


func test_whistle_calls_every_penguin_in() -> void:
	var board := Board.new(0.2)
	board.add_ball(Ball.new(Vector2(10, 10), Vector2(10, 10)))
	board.add_ball(Ball.new(Vector2(30, 20), Vector2(-10, 10)))
	board.active = "whistle"
	board.active_cost = 3
	board.active_charge = 3
	check(board.use_active(Vector2(20, 15)), "fires when charged")
	check(board.balls[0].velocity.x > 0 and board.balls[0].velocity.y > 0, "the top-left one heads down-right, to the pointer")
	check(board.balls[1].velocity.x < 0 and board.balls[1].velocity.y < 0, "the bottom-right one heads up-left")
	check_near(board.freeze_left(), Board.WHISTLE_LISTEN, "they stop to listen first")
	check_equal(board.active_charge, 0, "and it needs refilling")


func test_blizzard_speeds_every_crew_for_a_while() -> void:
	var board := Board.new(0.2)
	board.active = "blizzard"
	board.active_cost = 5
	board.active_charge = 5
	var plain := board.current_wall_speed()
	board.use_active(Vector2(5, 5))
	check_near(board.current_wall_speed(), plain * Board.BLIZZARD_SPEED, "three times as fast")
	_run_steps(board, Board.BLIZZARD_TIME + 0.1)
	check_near(board.current_wall_speed(), plain, "then back to normal")


func test_a_close_pass_that_gets_away_is_a_near_miss() -> void:
	var board := Board.new(0.2)
	# Sliding down beside the column the wall grows in: 0.35 cells from its edge.
	board.add_ball(Ball.new(Vector2(11.3, 4.5), Vector2(0, 6)))
	board.start_wall(Vector2i(12, 16), true)
	var events := _run_steps(board, 2.0)
	check(_events_of(events, "half_broken").is_empty(), "no hit")
	check_equal(_events_of(events, "near_miss").size(), 1, "one near miss, reported once")


func test_a_hit_is_not_a_near_miss() -> void:
	var board := Board.new(0.2)
	board.add_ball(Ball.new(Vector2(12.5, 4.5), Vector2(0, 6)))
	board.start_wall(Vector2i(12, 16), true)
	var events := _run_steps(board, 2.0)
	check(not _events_of(events, "half_broken").is_empty(), "the penguin hits")
	check(_events_of(events, "near_miss").is_empty(), "and that's no near miss")


func test_a_far_pass_is_not_a_near_miss() -> void:
	var board := Board.new(0.2)
	board.add_ball(Ball.new(Vector2(9.5, 4.5), Vector2(0, 6)))
	board.start_wall(Vector2i(12, 16), true)
	check(_events_of(_run_steps(board, 2.0), "near_miss").is_empty(), "two cells off is not close")

func test_change_text_for_stacking_upgrades() -> void:
	check_equal(Upgrades.change_text("quick_build", 0), "Dig speed ×1.00 → ×1.20", "first stack")
	check_equal(Upgrades.change_text("greed", 2), "Points +30% → +45%", "third stack")
	check_equal(Upgrades.change_text("stun", 0), "", "nothing for one-offs")
	check_equal(Upgrades.change_text("spare", 0, Run.new(1, "relaxed")), "Mitten cap %d → %d" % [Run.DIFFICULTIES["relaxed"]["cap"], Run.DIFFICULTIES["relaxed"]["cap"] + 1], "uses the run's cap")


func test_the_catalogue_is_plain_passives() -> void:
	for upgrade in Upgrades.ALL:
		check(not upgrade.get("active", false), upgrade["id"] + " is no active")
		check(not upgrade.has("needs") and not upgrade.get("cost") is String, upgrade["id"] + " is no evolution or trade-off")
		check(upgrade["rarity"] <= Upgrades.Rarity.EPIC, upgrade["id"] + " is Common, Rare or Epic")
	for id in ["crossbeam", "freeze", "repel", "reroll", "insurance", "bounty", "two_slots"]:
		check(Upgrades.find(id).is_empty(), id + " is gone")
	var run := Run.new(2)
	run.upgrades["long_handles"] = 2
	run.start_stage()
	check_near(run.board.head_start, 4.0, "two stacks of Long Handles: 4 cells")


func test_igloos_are_solid_fixed_blocks() -> void:
	var plain := Grid.new(48, 32, FloeShape.OPEN, 0, 5)
	var grid := Grid.new(48, 32, FloeShape.OPEN, 0, 5, 3, 0)
	check_equal(grid.igloos.size(), 3, "three igloos")
	check_equal(grid.playable_area, plain.playable_area - 12, "each takes 4 cells off the play area")
	for origin in grid.igloos:
		for offset in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]:
			var cell: Vector2i = origin + offset
			check(grid.is_filled(cell) and grid.is_fixed(cell) and grid.is_igloo(cell), "solid, fixed and an igloo")
		check(grid.is_open(origin + Vector2i(-1, 0)) and grid.is_open(origin + Vector2i(2, 2)), "with open ice around")
	var run := Run.new(3)
	run.stage = 3
	run.start_stage()
	check_equal(run.board.grid.igloos.size(), StageTable.stage(3)["igloos"], "stage 3 has its igloos")


## A grid with one pair of breathing holes, and a ball sliding right onto the first one.
func _hole_board() -> Array:
	var grid := Grid.new(48, 32, FloeShape.OPEN, 0, 9, 0, 1)
	var pair: Array = grid.hole_pairs()[0]
	var board := Board.new(0.2, 3, grid)
	var a: Vector2i = pair[0]
	board.add_ball(Ball.new(Vector2(a) + Vector2(-1.0, 0.5), Vector2(6, 0)))
	return [board, pair[0], pair[1]]


func test_a_breathing_hole_leads_to_its_twin() -> void:
	var setup := _hole_board()
	var board: Board = setup[0]
	var b: Vector2i = setup[2]
	check(board.grid.is_hole(setup[1]) and board.grid.is_hole(b), "two holes")
	check(Vector2(setup[1]).distance_to(Vector2(b)) >= Grid.HOLE_PAIR_MIN, "far apart")
	var events := _run_steps(board, 0.3)
	var ball := board.balls[0]
	check_equal(_events_of(events, "dove").size(), 1, "one dive")
	check(ball.position.distance_to(Vector2(b) + Vector2(0.5, 0.5)) < 1.5, "it came up at the twin")
	check(ball.velocity.x > 0 and is_zero_approx(ball.velocity.y), "still heading the same way")
	var copy := ball.copy()
	check_equal(copy.hole, ball.hole, "a copy (the bot's prediction) knows which hole it's leaving")


func test_a_hole_in_another_region_goes_nowhere() -> void:
	var setup := _hole_board()
	var board: Board = setup[0]
	var a: Vector2i = setup[1]
	var b: Vector2i = setup[2]
	# A line of snow between the two holes, across the whole floe.
	if absi(a.x - b.x) >= absi(a.y - b.y):
		var x := (a.x + b.x) / 2
		for y in board.grid.height:
			board.grid.fill(Vector2i(x, y))
	else:
		var y := (a.y + b.y) / 2
		for x in board.grid.width:
			board.grid.fill(Vector2i(x, y))
	var events := _run_steps(board, 0.3)
	check(_events_of(events, "dove").is_empty(), "no dive")
	check(board.balls[0].position.distance_to(Vector2(a) + Vector2(0.5, 0.5)) < 2.0, "it slid on past the hole")
