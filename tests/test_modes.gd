extends TestSuite
## Phase 5's modes in Run: the Weekly challenge (ISO weeks, the week's seed and mutators),
## hot-seat versus (Versus) and co-op's two crews on one board.


func _play(run: Run, bots: Array, cap := 240.0) -> Board:
	var board := run.board
	for bot in bots:
		bot.begin(board)
	while board.state == Board.State.PLAYING and board.time < cap:
		board.step()
		for event in board.take_events():
			run.handle_event(event)
		for bot in bots:
			bot.update()
		for event in board.take_events():
			run.handle_event(event)
	return board


# --- The Weekly challenge -------------------------------------------------------------------------

func test_iso_weeks() -> void:
	check_equal(Run.iso_week("2026-12-10"), "2026-W50", "a Thursday")
	check_equal(Run.iso_week("2026-12-07"), "2026-W50", "its Monday")
	check_equal(Run.iso_week("2026-12-13"), "2026-W50", "its Sunday")
	check_equal(Run.iso_week("2026-12-14"), "2026-W51", "the next Monday")
	check_equal(Run.iso_week("2026-01-01"), "2026-W01", "1 January 2026 was a Thursday")
	check_equal(Run.iso_week("2021-01-03"), "2020-W53", "early January can be last year's week")
	check_equal(Run.iso_week("2024-12-30"), "2025-W01", "late December can be next year's")
	check_equal(Run.iso_week("nonsense"), "", "not a date")
	check(Run.this_week().begins_with(Run.today().left(4)) or Run.this_week() != "", "this week has a key")


func test_the_week_sets_the_seed_and_mutators() -> void:
	check_equal(Run.weekly_seed("2026-W50"), Run.weekly_seed("2026-W50"), "the same week, the same seed")
	check(Run.weekly_seed("2026-W50") != Run.weekly_seed("2026-W51"), "a new week, a new seed")
	var seen := {}
	for week in 30:
		var key := "2026-W%02d" % (week + 1)
		var mutators := Run.weekly_mutators(key)
		check_equal(mutators.size(), Run.WEEKLY_MUTATORS, "%s has two mutators" % key)
		check(mutators[0] != mutators[1], "%s: two different ones" % key)
		check(StageTable.MUTATOR_ORDER.find(mutators[0]) < StageTable.MUTATOR_ORDER.find(mutators[1]), "in the table's order")
		check_equal(Run.weekly_mutators(key), mutators, "%s: the same every time" % key)
		seen[str(mutators)] = true
	check(seen.size() >= 4, "the weeks vary their mutators (%d pairs)" % seen.size())


func test_a_weekly_run_puts_its_mutators_on_every_floe_they_suit() -> void:
	var run := Run.for_week("2026-W50")
	check_equal(run.mode, "weekly", "mode")
	check_equal(run.run_seed, Run.weekly_seed("2026-W50"), "the week's seed")
	for stage in range(1, StageTable.count() + 1):
		run.stage = stage
		var plan := run.plan()
		var mutators: Array = plan.get("mutators", [])
		for id in run.run_mutators:
			var bare := StageTable.variants(stage, run.run_seed, {})[0]
			if not bare.get("mutators", []).has(id) and StageTable.mutator_fits(id, bare):
				check(mutators.has(id), "stage %d has %s" % [stage, id])
		check_equal(mutators.size(), _as_set(mutators).size(), "stage %d: no mutator twice" % stage)
	run.stage = 1
	var bare_routes := StageTable.variants(2, run.run_seed, {})
	var routes := run.routes()
	for i in routes.size():
		for id in run.run_mutators:
			if StageTable.mutator_fits(id, bare_routes[i]):
				check(routes[i]["mutators"].has(id), "route %d to stage 2 has %s" % [i, id])


func _as_set(list: Array) -> Dictionary:
	var set := {}
	for item in list:
		set[item] = true
	return set


func test_a_weekly_run_saves_its_week() -> void:
	var run := Run.for_week("2026-W50")
	run.start_stage()
	var back := Run.from_save(run.to_save())
	check(back != null, "it saves to continue")
	check_equal(back.week, "2026-W50", "the week")
	check_equal(back.run_mutators, run.run_mutators, "the mutators")
	check_equal(back.plan(), run.plan(), "the same floe")
	check_equal(run.summary(false).get("week", ""), "2026-W50", "the history keeps the week")


func test_the_bot_plays_a_weekly_floe() -> void:
	var run := Run.for_week("2026-W50")
	run.start_stage()
	var board := _play(run, [Bot.new("expert", 3)])
	check(board.state != Board.State.PLAYING, "the bot finishes the floe (%.0f s, %d%% filled)" % [board.time, 100 * board.grid.filled_fraction()])


# --- Hot-seat versus ------------------------------------------------------------------------------

func _versus(seed_value := 11) -> Run:
	var run := Run.new(seed_value, "normal", "versus")
	run.stage = Versus.floe_stage(seed_value)
	run.start_stage()
	return run


func test_versus_is_one_floe_and_spares_mittens() -> void:
	var run := _versus()
	check(run.versus != null, "versus keeps score")
	check(run.is_one_floe(), "one floe")
	check(run.board.infinite_lives, "breaks cost no mitten")
	check(Versus.FLOES.has(run.stage), "a floe from the list")
	check_equal(Versus.floe_stage(11), Versus.floe_stage(11), "the seed picks the floe")
	check(Run.from_save(run.to_save()) == null, "a match isn't saved to continue")


func _wall(versus: Versus, board: Board, id: int, cells := 10, regions := 1, broke := false) -> void:
	versus.handle_event({"type": "wall_started", "wall_id": id}, board)
	if broke:
		versus.handle_event({"type": "half_broken", "wall_id": id}, board)
	versus.handle_event({"type": "wall_finished", "wall_id": id, "cells": cells, "regions": regions}, board)


func test_versus_turns() -> void:
	var versus := Versus.new()
	var board := _versus().board
	check_equal(versus.walls_left(), 1, "blue's first turn is one wall")
	_wall(versus, board, 0)
	check_equal(versus.turn, 1, "then it's orange's")
	check_equal(versus.scores, [Versus.wall_points(10, 1, board), 0] as Array[int], "blue scored")
	check_equal(versus.walls_left(), Versus.TURN_WALLS, "orange has a full turn")
	_wall(versus, board, 1)
	check_equal(versus.turn, 1, "still orange's, one wall left")
	_wall(versus, board, 2)
	check_equal(versus.turn, 0, "two walls end a turn")
	_wall(versus, board, 3, 4, 2, true)
	check_equal(versus.turn, 1, "a broken wall ends the turn at once")
	check_equal(versus.scores[0], Versus.wall_points(10, 1, board) + Versus.wall_points(4, 2, board), "blue still scores what the broken wall packed")
	check_equal(versus.breaks, [1, 0] as Array[int], "and it counts as a break")
	check(versus.last["broke"] and versus.last["ended_turn"], "the field hears why the turn ended")
	check_equal(versus.turns, 4, "four turns so far")


func test_wall_points_weigh_what_was_left() -> void:
	var board := _versus().board
	var open := board.grid.open_count()
	check_equal(Versus.wall_points(open, 1, board), Versus.SHARE_POINTS / 2, "packing half of what was left")
	check_equal(Versus.wall_points(open, 3, board), Versus.SHARE_POINTS / 2 * 3, "× the spaces packed at once")
	check_equal(Versus.wall_points(0, 1, board), 0, "nothing packed")


func test_a_wall_scores_for_whoever_started_it() -> void:
	var versus := Versus.new()
	var board := _versus().board
	_wall(versus, board, 0)
	versus.handle_event({"type": "wall_started", "wall_id": 1}, board)
	versus.handle_event({"type": "wall_started", "wall_id": 2}, board)
	versus.handle_event({"type": "wall_finished", "wall_id": 1, "cells": 10, "regions": 1}, board)
	check_equal(versus.turn, 0, "orange's two walls are dug: blue's turn")
	versus.handle_event({"type": "wall_finished", "wall_id": 2, "cells": 10, "regions": 1}, board)
	check_equal(versus.scores[1], 2 * Versus.wall_points(10, 1, board), "the wall that set in blue's turn is orange's")
	check_equal(versus.turn, 0, "and doesn't end blue's turn")
	var before := versus.scores.duplicate()
	versus.handle_event({"type": "wall_finished", "wall_id": 99, "cells": 5, "block": true, "regions": 1}, board)
	check_equal(versus.scores, before, "an Ice Block scores nobody")


func test_winners() -> void:
	var versus := Versus.new()
	check_equal(versus.winner(), -1, "a draw")
	versus.scores[1] = 10
	check_equal(versus.winner(), 1, "orange")
	versus.scores[0] = 20
	check_equal(versus.winner(), 0, "blue")
	check_equal(Versus.player_name(1), "Orange crew", "names")


func test_the_bot_plays_a_versus_match() -> void:
	var run := _versus(4)
	var bot := Bot.new("expert", 9)
	var board := _play(run, [bot])
	check_equal(board.state, Board.State.CLEARED, "the match ends with everyone huddled (%.0f s)" % board.time)
	check(run.versus.turns > 1, "turns pass (%d)" % run.versus.turns)
	check(run.versus.scores[0] > 0 and run.versus.scores[1] > 0, "both crews score: %s" % [run.versus.scores])
	check_equal(board.lives, run.lives, "no mittens lost")


# --- Co-op ----------------------------------------------------------------------------------------

func test_each_crew_has_its_own_wall() -> void:
	var run := Run.new(5, "normal", "coop")
	var board := run.start_stage()
	check_equal(board.crews, 2, "two crews")
	board.balls.clear()
	board.place_balls([Ball.new(Vector2(5.5, 5.5), Vector2.ZERO), Ball.new(Vector2(40.5, 25.5), Vector2.ZERO)] as Array[Ball])
	check(board.start_wall(Vector2i(20, 16), true, false, 0, 0), "blue digs")
	check(board.crew_busy(0), "blue is busy")
	check(not board.crew_busy(1), "orange isn't")
	check(not board.can_start_wall(Vector2i(30, 10), 0), "blue can't start another")
	check(board.can_start_wall(Vector2i(30, 10), 1), "orange can")
	check(board.start_wall(Vector2i(30, 10), false, false, 0, 1), "orange digs")
	check_equal(board.crew_walls_building(1), 1, "orange's wall")
	check_equal(board.walls_building(), 2, "two walls at once")
	check_equal(board.wall_crew(1), 1, "the second wall is orange's")
	var back := Board.new(0.1, 3, board.grid.copy())
	back.restore(board.snapshot())
	check_equal(back.wall_crew(1), 1, "a snapshot keeps whose wall it is")


func test_one_crew_keeps_the_old_rule() -> void:
	var board := Run.new(5).start_stage()
	check_equal(board.crews, 1, "one crew")
	board.balls.clear()
	board.place_balls([Ball.new(Vector2(5.5, 5.5), Vector2.ZERO)] as Array[Ball])
	board.start_wall(Vector2i(20, 16), true)
	check(board.crew_busy(1), "any crew is busy while a wall builds")


func test_the_bots_play_coop() -> void:
	var run := Run.new(8, "normal", "coop")
	run.start_stage()
	var blue := Bot.new("average", 1)
	var orange := Bot.new("average", 2)
	orange.crew = 1
	var board := _play(run, [blue, orange])
	var crews := {}
	for id in board.walls_started:
		crews[board.wall_crew(id)] = true
	check(board.state != Board.State.PLAYING, "two bots finish the floe")
	check_equal(crews.size(), 2, "both crews dig")


func test_placing_balls_together_never_clears_early() -> void:
	var board := Run.new(1).start_stage()
	board.balls.clear()
	var few: Array[Ball] = []
	for i in 3:
		few.append(Ball.new(Vector2(10.5 + 10 * i, 10.5), Vector2.RIGHT))
	board.place_balls(few)
	check_equal(board.balls.size(), 3, "all three")
	check_equal(board.state, Board.State.PLAYING, "still playing")
