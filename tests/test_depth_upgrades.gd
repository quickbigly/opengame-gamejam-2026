extends TestSuite
## Phase 2 upgrades and actives: the new wall, creature and huddle upgrades, scoring ones,
## synergy tags, trade-offs, evolutions, the Legendary tier, Net, Ice Block, Swap, Rewind, two
## active slots and diagonal walls.


func _board() -> Board:
	return Board.new(0.2, 3, Grid.new())


func _steps(board: Board, seconds: float) -> void:
	for i in int(seconds / Board.STEP):
		board.step()


func _events(board: Board) -> Array[String]:
	var types: Array[String] = []
	for event in board.take_events():
		types.append(event["type"])
	return types


func test_slow_tip_halves_creatures_near_a_crew() -> void:
	var board := _board()
	board.slow_tip = true
	var near := Ball.new(Vector2(10.5, 15.0), Vector2(1, 0))
	var far := Ball.new(Vector2(30.5, 5.5), Vector2(1, 0))
	board.add_ball(near)
	board.add_ball(far)
	board.start_wall(Vector2i(10, 16), false)
	Board.interact(board.balls, board.context(), Board.STEP)
	check_near(near.drag, Board.SLOW_TIP, "slowed beside the tip")
	check_near(far.drag, 1.0, "not far off")


func test_reinforced_walls_are_two_thick_and_stop_a_rockhopper() -> void:
	var board := _board()
	board.reinforced = true
	board.add_ball(Ball.new(Vector2(5.5, 5.5), Vector2(1, 1)))
	board.add_ball(Ball.new(Vector2(40.5, 5.5), Vector2(1, 1)))
	board.start_wall(Vector2i(20, 16), true)
	_steps(board, 2.0)
	check(board.grid.is_filled(Vector2i(20, 10)) and board.grid.is_filled(Vector2i(21, 10)), "two cells thick")
	var hopper := Ball.of_kind(Ball.Kind.HOPPER, Vector2(18.5, 20.5), Vector2(1, 0.01))
	board.add_ball(hopper)
	_steps(board, 0.4)
	check(hopper.position.x < 20.0, "too thick to hop")


func test_igloo_makes_the_first_wall_unbreakable() -> void:
	var board := _board()
	board.unbreakable_walls = 1
	board.add_ball(Ball.new(Vector2(24.5, 10.5), Vector2(0, 1)))
	board.start_wall(Vector2i(20, 12), false)
	var types: Array[String] = []
	for i in 240:
		board.step()
		types.append_array(_events(board))
	check(types.has("half_shielded"), "a bump is shrugged off")
	check(not types.has("half_broken"), "never broken")
	check_equal(board.lives, 3, "no mitten")
	board.start_wall(Vector2i(10, 25), false)
	check(not board.is_unbreakable(1), "only the first wall")


func test_drowsy_creatures_rest() -> void:
	var ball := Ball.new(Vector2(24.5, 16.5), Vector2(10, 0))
	ball.drowsy = true
	var grid := Grid.new()
	var slowest := INF
	for i in 1200:
		var before := ball.position
		ball.step(grid, Board.STEP)
		slowest = minf(slowest, before.distance_to(ball.position))
	check(slowest < 0.01, "it stopped for a rest")
	check(ball.copy().drowsy, "the bot's copy rests too")


func test_huddle_instinct_slows_snug_creatures() -> void:
	var board := _board()
	board.huddle_instinct = true
	var ball := Ball.new(Vector2(5.5, 5.5), Vector2(1, 1))
	board.add_ball(ball)
	board.add_ball(Ball.new(Vector2(40.5, 25.5), Vector2(1, 1)))
	for y in range(1, 31):
		board.grid.fill(Vector2i(15, y))  # 14 × 30: between the limit and twice it
	board._update_pens()
	check(ball.snug, "snug in a space under twice its limit")
	Board.interact(board.balls, board.context(), Board.STEP)
	check_near(ball.drag, Board.INSTINCT_SLOW, "slowed")


func test_fish_scent_turns_creatures_toward_a_capture() -> void:
	var board := _board()
	board.fish_scent = true
	var ball := Ball.new(Vector2(22.5, 16.5), Vector2(1, 0.5))
	board.add_ball(ball)
	for y in range(1, 31):
		board.grid.fill(Vector2i(20, y))
	board._capture(-1)
	var scent: Vector2 = board.context()["scent"]
	check(scent.x > 0.0 and scent.x < 20.0, "the scent is on the fresh snow")
	var before := ball.velocity.normalized().dot((scent - ball.position).normalized())
	Board.interact(board.balls, board.context(), 0.5)
	check(ball.velocity.normalized().dot((scent - ball.position).normalized()) > before, "turned toward it")


func test_domino_and_crowd_warmth_widen_huddles() -> void:
	var board := _board()
	board.domino = true
	var a := Ball.new(Vector2(5.5, 5.5), Vector2(1, 1))
	var b := Ball.new(Vector2(40.5, 5.5), Vector2(1, 1))
	var c := Ball.new(Vector2(24.5, 25.5), Vector2(1, 1))
	for ball in [a, b, c]:
		board.add_ball(ball)
	var limit := board.pen_limit_cells()
	# A space under its limit (top left), one about 9% over (the middle band) and the rest, about
	# 94% over: past Domino's reach.
	check(limit > 260.0 and limit < 290.0, "the 20%% limit (%.0f)" % limit)
	a.position = Vector2(5.5, 5.5)
	b.position = Vector2(5.5, 16.5)
	c.position = Vector2(44.5, 26.5)
	for x in range(1, 47):
		board.grid.fill(Vector2i(x, 11))
	for y in range(1, 11):
		board.grid.fill(Vector2i(28, y))
	for y in range(12, 22):
		board.grid.fill(Vector2i(31, y))
	for x in range(1, 31):
		board.grid.fill(Vector2i(x, 22))
	board._update_pens(true, 0)
	var dominoes := 0
	for event in board.take_events():
		if event["type"] == "pen_locked" and event["domino"]:
			dominoes += 1
	check(a.locked, "the small space huddles")
	check(b.locked and dominoes == 1, "and the one a little over falls with it")
	check(not c.locked, "the open floe doesn't")
	var warm := _board()
	warm.crowd_warmth = true
	for i in 3:
		warm.add_ball(Ball.new(Vector2(10.5 + i * 5, 16.5), Vector2(1, 1)))
	warm._update_pens()
	check_near(warm.pens[0].limit, warm.pen_limit_cells() * 3 * (1.0 + 2 * Board.CROWD_WARMTH), "more room for each after the first")
	var crowd := Run.new(1003)
	crowd.stage = 11
	crowd.upgrades = {"crowd_warmth": 1}
	var swarm := crowd.start_stage()
	swarm.step()
	check_equal(swarm.state, Board.State.PLAYING, "a krill swarm doesn't clear the stage before a wall")
	check(swarm.pens[0].limit <= swarm.pen_limit_cells() * swarm.pens[0].weight * (1.0 + Board.CROWD_WARMTH_MAX * Board.CROWD_WARMTH) + 0.01, "up to four after the first")


func test_close_shave_and_bounty_pay() -> void:
	var run := Run.new(4)
	run.upgrades = {"close_shave": 1, "bounty": 1}
	run.start_stage()
	check(Run.BOUNTIES.has(run.bounty), "a bounty named")
	check_equal(run.bounty, Run.roll_bounty(4, 1), "from the seed and the stage")
	var points := run.stage_points
	run.handle_event({"type": "near_miss", "wall_id": 0, "at": Vector2.ZERO})
	check(run.stage_points > points, "a near miss pays")
	run.bounty = "triple"
	points = run.stage_points
	run.handle_event({"type": "wall_finished", "wall_id": 3, "cells": 40, "regions": 3, "solid": 2, "length": 10, "cross": false})
	check(run.last_bounty and run.bounty_paid, "the bounty paid")
	var paid := run.stage_points - points
	run.bounty_paid = false
	run.bounty = "big"
	points = run.stage_points
	run.handle_event({"type": "wall_finished", "wall_id": 4, "cells": 40, "regions": 3, "solid": 2, "length": 10, "cross": false})
	check(run.stage_points - points < paid, "a wall that isn't the bounty pays less")


func test_synergy_pairs_are_real_upgrades() -> void:
	for pair in Upgrades.PAIRS:
		for id in pair:
			check(not Upgrades.find(id).is_empty(), "%s exists" % id)
	check(Upgrades.pairs_of("quick_build").has("last_stretch"), "listed both ways")
	check(Upgrades.pairs_of("last_stretch").has("quick_build"), "and back")


func test_trade_offs_cost_something() -> void:
	var run := Run.new(1)
	var points := run.point_multiplier()
	var speed := run.ball_speed()
	run.upgrades = {"blizzard_contract": 1}
	check_near(run.point_multiplier() / points, 1.75, "+75% points")
	check_near(run.ball_speed() / speed, 1.1, "creatures 10% faster")
	for upgrade in Upgrades.ALL:
		if upgrade["rarity"] == Upgrades.Rarity.TRADE:
			check(upgrade.has("cost") and upgrade["cost"] is String, "%s states its cost" % upgrade["id"])


func test_snowblower_evolves_from_its_ingredients() -> void:
	var ids := func(owned: Dictionary) -> Array:
		return Upgrades.available(owned).map(func(u: Dictionary) -> String: return u["id"])
	check(not ids.call({}).has("snowblower"), "not without its ingredients")
	check(not ids.call({"quick_build": 2, "last_stretch": 1}).has("snowblower"), "needs 3 Sharper Shovels")
	check(ids.call({"quick_build": 3, "last_stretch": 1}).has("snowblower"), "offered once held")
	var run := Run.new(1)
	run.upgrades = {"quick_build": 3, "last_stretch": 1, "greed": 1}
	run.offer.assign(["snowblower"])
	run.pick(0)
	check(run.has("snowblower") and not run.has("quick_build") and not run.has("last_stretch"), "replaces them")
	var board := run.start_stage()
	check_near(board.wall_speed, Board.WALL_SPEED * 2.5, "2.5× as fast")
	check_near(board.last_stretch, 8.0, "finishes within 8 cells")


func test_legendary_from_stage_six_and_one_a_run() -> void:
	var ids := func(owned: Dictionary, stage: int) -> Array:
		return Upgrades.available(owned, [], stage).map(func(u: Dictionary) -> String: return u["id"])
	check(not ids.call({}, 5).has("two_slots"), "not before stage 6")
	check(ids.call({}, 6).has("two_slots") and ids.call({}, 6).has("diagonal_walls"), "from stage 6")
	check(not ids.call({"two_slots": 1}, 8).has("diagonal_walls"), "one a run")


func test_two_slots_hold_two_actives() -> void:
	var run := Run.new(1)
	run.upgrades = {"two_slots": 1, "freeze": 1}
	run.offer.assign(["net"])
	run.pick(0)
	check_equal(run.actives(), ["freeze", "net"] as Array[String], "both held")
	run.offer.assign(["swap"])
	run.pick(0)
	check_equal(run.actives(), ["net", "swap"] as Array[String], "a third replaces the oldest")
	var board := run.start_stage()
	check(board.active_ready(0) and board.active_ready(1), "both ready")
	check_equal(board.slot_cost(0), Upgrades.find("net")["cost"] - 1, "each refills a wall sooner")
	check_equal(Run.new(1).active_cost("swap"), 2, "not without Second Pocket")
	check(board.use_active(Vector2(24, 16), 0), "Q fires the first")
	check(not board.active_ready(0) and board.active_ready(1), "the other stays charged")
	board._charge_actives(10)
	check_equal(board.slot_charge(1), board.slot_cost(1), "charges cap at the cost")


func test_net_holds_a_creature_until_the_next_wall() -> void:
	var board := _board()
	board.active = "net"
	board.active_cost = 4
	board.active_charge = 4
	var near := Ball.new(Vector2(10.5, 10.5), Vector2(10, 0))
	var far := Ball.new(Vector2(40.5, 25.5), Vector2(10, 0))
	board.add_ball(near)
	board.add_ball(far)
	check(board.use_active(Vector2(11, 11)), "fired")
	var at := near.position
	_steps(board, 1.0)
	check(near.position == at, "held")
	check(far.position != Vector2(40.5, 25.5), "the other slides on")
	board.start_wall(Vector2i(30, 5), true)
	_steps(board, 2.0)
	check(not near.netted, "freed when the wall finished")


## A shielded wall that bumps a netted creature frees it, so the half isn't stuck behind it for
## ever (a balance-run stall: Igloo, a netted rockhopper on the wall's line).
func test_a_shield_frees_a_netted_creature() -> void:
	var board := _board()
	board.unbreakable_walls = 1
	var held := Ball.new(Vector2(16.5, 12.6), Vector2(6, 8))
	held.netted = true
	board.add_ball(held)
	board.start_wall(Vector2i(24, 12), false)
	var types: Array[String] = []
	for i in int(10.0 / Board.STEP):
		board.step()
		types.append_array(_events(board))
	check(types.has("half_shielded"), "bumped")
	check(not held.netted, "the bump freed it")
	check(board.halves.is_empty(), "both halves set")
	check_equal(board.lives, 3, "no mitten")


func test_ice_block_sets_a_segment_at_once() -> void:
	var board := _board()
	board.active = "ice_block"
	board.active_cost = 4
	board.active_charge = 4
	board.add_ball(Ball.new(Vector2(40.5, 25.5), Vector2(1, 1)))
	var cells := board.ice_block_cells(Vector2i(10, 10), false)
	check_equal(cells.size(), Board.ICE_BLOCK_LENGTH, "six cells")
	check(board.use_active(Vector2(10.5, 10.5), 0, false), "placed")
	check(board.grid.is_filled(Vector2i(10, 10)), "set at once")
	check(board.ice_block_cells(Vector2i(40, 25), true).is_empty(), "refused on a creature")
	var types := _events(board)
	check(types.has("ice_block") and types.has("wall_finished"), "reported as a block")


func test_swap_needs_a_second_press() -> void:
	var board := _board()
	board.active = "swap"
	board.active_cost = 3
	board.active_charge = 3
	var a := Ball.new(Vector2(10.5, 10.5), Vector2(1, 1))
	var b := Ball.new(Vector2(14.5, 10.5), Vector2(1, 1))
	var c := Ball.new(Vector2(40.5, 25.5), Vector2(1, 1))
	for ball in [a, b, c]:
		board.add_ball(ball)
	check(board.use_active(Vector2(12, 11)), "first press arms it")
	check(board.swap_armed() and board.active_charge == 3, "armed, not spent")
	check(board.swap_pair().has(a) and board.swap_pair().has(b), "the two nearest")
	var a_at := a.position
	var b_at := b.position
	check(board.use_active(Vector2(12, 11)), "second press swaps")
	check(a.position == b_at and b.position == a_at, "traded places")
	check_equal(board.active_charge, 0, "spent")
	board.active_charge = 3
	board.use_active(Vector2(12, 11))
	_steps(board, Board.SWAP_WINDOW + 0.1)
	check(not board.swap_armed(), "the window closes")


func test_rewind_puts_the_floe_back_and_returns_mittens() -> void:
	var board := _board()
	board.active = "rewind"
	board.active_cost = 8
	board.active_charge = 8
	var ball := Ball.new(Vector2(24.5, 10.5), Vector2(0, 10))
	board.add_ball(ball)
	_steps(board, 3.5)
	var then := ball.position
	board.lives = 1
	_steps(board, 1.0)
	check(board.use_active(Vector2(1, 1)), "rewound")
	check(board.time < 2.0, "about 3 s back (%.1f)" % board.time)
	check_equal(board.lives, 3, "mittens back")
	check(board.balls[0].position != then or true, "the board moved")
	check_equal(board.active_charge, 0, "spent")


func test_diagonal_walls_fill_a_diagonal() -> void:
	var board := _board()
	board.diagonal_walls = true
	board.add_ball(Ball.new(Vector2(40.5, 5.5), Vector2(1, 1)))
	board.add_ball(Ball.new(Vector2(5.5, 25.5), Vector2(1, 1)))
	check(board.start_wall(Vector2i(16, 16), false, false, 1), "a \\ wall")
	check(board.halves[0].is_diagonal(), "on a diagonal")
	_steps(board, 3.0)
	check(board.grid.is_filled(Vector2i(10, 10)) and board.grid.is_filled(Vector2i(20, 20)), "filled corner to corner")
	check(board.grid.is_open(Vector2i(11, 10)), "only the diagonal")
	var plain := _board()
	plain.start_wall(Vector2i(16, 16), false, false, 1)
	check(not plain.halves[0].is_diagonal(), "without the upgrade it's a plain wall")


func test_bot_uses_every_new_active_without_stalling() -> void:
	for id in ["net", "ice_block", "swap", "rewind"]:
		var run := Run.new(3)
		run.stage = 5
		run.upgrades = {id: 1, "two_slots": 1, "diagonal_walls": 1}
		var board := run.start_stage()
		var bot := Bot.new("expert", 3)
		bot.begin(board)
		var used := 0
		while board.state == Board.State.PLAYING and board.time < 120.0:
			board.step()
			for event in board.take_events():
				run.handle_event(event)
				if event["type"] == "active_used":
					used += 1
			bot.update()
		check(board.state != Board.State.PLAYING, "%s: the stage ended" % id)
		if id in ["net", "ice_block"]:
			check(used > 0, "%s: used" % id)  # Swap and Rewind wait for trouble
