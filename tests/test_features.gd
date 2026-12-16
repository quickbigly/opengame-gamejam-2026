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
	check_equal(normal.lives, 3, "normal starts with 3 mittens")
	check_equal(relaxed.lives, 5, "relaxed starts with 5")
	check_equal(hard.lives, 2, "expedition starts with 2")
	check_equal(relaxed.max_lives(), 7, "relaxed tops up to 7")
	check_near(relaxed.pen_limit(), normal.pen_limit() * 3.0, "relaxed huddles are roomier")
	check_near(hard.pen_limit(), normal.pen_limit() * 0.9, "expedition huddles are tighter")
	check_near(relaxed.ball_speed(), normal.ball_speed() * 0.8, "relaxed penguins are slower")
	check_equal(Run.new(7, "nonsense").difficulty, "normal", "unknown difficulty falls back to normal")
	check(relaxed.summary(false)["difficulty"] == "relaxed", "the summary records it")
	check_near(relaxed.start_stage().room_cap, 0.9, "relaxed caps a whole-floe huddle")
	check_near(normal.start_stage().room_cap, 0.0, "normal has no cap")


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


func test_goals_come_from_the_seed_from_stage_two() -> void:
	check(StageGoals.roll(5, 1, 1).is_empty(), "no goal on stage 1")
	var goal := StageGoals.roll(5, 4, 3)
	check(not goal.is_empty(), "a goal on stage 4")
	check_equal(StageGoals.roll(5, 4, 3), goal, "the same seed and stage give the same goal")
	var ids := {}
	for seed_value in 40:
		ids[StageGoals.roll(seed_value, 3, 2)["id"]] = true
	check_equal(ids.size(), StageGoals.IDS.size(), "every kind of goal turns up")
	check_equal(StageGoals.roll(1, 6, 4).get("text", "") != "", true, "each goal has text")


func test_goal_checks() -> void:
	var walls := {"id": "few_walls", "target": 5}
	check(StageGoals.met(walls, 5, 2, 0, []), "five walls is within five")
	check(not StageGoals.met(walls, 6, 0, 0, []), "six isn't")
	check(StageGoals.met({"id": "no_loss"}, 9, 0, 0, []), "no mittens lost")
	check(not StageGoals.met({"id": "no_loss"}, 9, 1, 0, []), "one lost")
	check(StageGoals.met({"id": "combo"}, 9, 1, 2, []), "two spaces in one wall")
	var pen := Board.Pen.new()
	pen.area = 40
	pen.limit = 100.0
	check(StageGoals.met({"id": "snug"}, 9, 1, 1, [pen]), "a huddle at 40% of its limit")
	pen.area = 60
	check(not StageGoals.met({"id": "snug"}, 9, 1, 1, [pen]), "60% is too roomy")


func test_meeting_a_goal_pays_experience() -> void:
	var progress := []
	for with_goal in [false, true]:
		var run := Run.new(11)
		run.stage = 2
		run.start_stage()
		run.goal = {"id": "no_loss", "target": 0, "text": "Lose no mittens"} if with_goal else {}
		var breakdown := run.finish_stage()
		check_equal(breakdown["goal_met"], with_goal, "the breakdown says whether it was met")
		progress.append(run.level + run.xp / run.xp_needed())
	check(progress[1] - progress[0] > Run.GOAL_XP_SHARE * 0.8, "a share of a level more")
	var counted := Run.new(11)
	counted.stage = 2
	counted.start_stage()
	counted.goal = {"id": "no_loss", "target": 0, "text": "Lose no mittens"}
	counted.finish_stage()
	check_equal(counted.goals_met, 1, "the run counts it")
	check(counted.history[-1]["goal_met"], "and the history records it")


func test_banish_takes_an_upgrade_out_of_the_pool() -> void:
	var run := Run.new(21)
	run.open_offer()
	var gone := run.offer[0]
	check(run.banish(0), "banished")
	check(run.offer[0] != gone, "a new card took its place")
	var unique := {}
	for id in run.offer:
		unique[id] = true
	check_equal(unique.size(), run.offer.size(), "no card twice")
	for i in 60:
		run.open_offer()
		check(not run.offer.has(gone), "never offered again")
	check(run.banish(0), "a second banish")
	check(not run.banish(0), "but only two a run")


func test_hot_streak_grows_until_a_knock() -> void:
	var run := Run.new(4)
	run.upgrades["streak"] = 1
	run.start_stage()
	for id in 3:
		run.handle_event({"type": "wall_finished", "wall_id": id, "cells": 0, "regions": 0, "solid": 2})
	check_equal(run.streak, 3, "three walls in a row")
	check_near(run.streak_multiplier(), 1.0 + 2.0 * Run.STREAK_STEP, "the third scores two steps more")
	run.streak = 50
	check_near(run.streak_multiplier(), Run.STREAK_MAX, "up to the cap")
	run.streak = 3
	run.handle_event({"type": "half_broken", "wall_id": 3, "rect": Rect2(), "spared": false, "costs_life": true})
	run.handle_event({"type": "wall_finished", "wall_id": 3, "cells": 0, "regions": 0, "solid": 1})
	check_equal(run.streak, 0, "a knocked wall resets it and doesn't count")
	var plain := Run.new(4)
	plain.streak = 5
	check_near(plain.streak_multiplier(), 1.0, "no bonus without Hot Streak")


func test_mitten_insurance_pays_out() -> void:
	var run := Run.new(8)
	run.upgrades["insurance"] = 1
	run.start_stage()
	var picks := run.pending_levels
	for id in 2:
		run.handle_event({"type": "half_broken", "wall_id": id, "rect": Rect2(), "spared": false, "costs_life": true})
	check_equal(run.pending_levels, picks + 1, "a bonus pick for the stage's first mitten only")
	run.open_offer()
	check_equal(run.rerolls_left, Run.BASE_REROLLS + 2, "and a reroll for each")
	run.open_offer()
	check_equal(run.rerolls_left, Run.BASE_REROLLS, "only that once")


func test_overflow_counts_the_huddle_bonus_again() -> void:
	var xp := []
	for held in [false, true]:
		var run := Run.new(9)
		if held:
			run.upgrades["overflow"] = 1
		run.start_stage()
		run.board.pen_limit = 5.0  # huddles with far more room than they use: a big bonus
		run.board._update_pens()
		run.finish_stage()
		xp.append(run.xp + run.level * 100000.0)
	check(xp[1] > xp[0], "more experience with Overflow")


func test_change_text_for_stacking_upgrades() -> void:
	check_equal(Upgrades.change_text("quick_build", 0), "Dig speed ×1.00 → ×1.20", "first stack")
	check_equal(Upgrades.change_text("greed", 2), "Points +30% → +45%", "third stack")
	check_equal(Upgrades.change_text("stun", 0), "", "nothing for one-offs")
	check_equal(Upgrades.change_text("spare", 0, Run.new(1, "relaxed")), "Mitten cap 7 → 8", "uses the run's cap")


func test_new_upgrades_are_in_the_catalogue() -> void:
	for id in ["long_handles", "overflow", "streak", "insurance", "whistle", "blizzard"]:
		check(not Upgrades.find(id).is_empty(), id + " exists")
	check(Upgrades.is_active("whistle") and Upgrades.is_active("blizzard"), "two new actives")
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
