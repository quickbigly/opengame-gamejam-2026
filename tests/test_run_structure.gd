extends TestSuite
## Phase 3, run structure: stage mutators, routes between stages, events, the three bosses and
## Endless biomes.


func _board(grid: Grid = null) -> Board:
	return Board.new(0.2, 3, grid if grid else Grid.new())


func _events_of(board: Board, seconds: float, type: String) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	for i in int(seconds / Board.STEP):
		board.step()
		for event in board.take_events():
			if event["type"] == type:
				found.append(event)
	return found


## Tells a run to play a plan of our own for its current stage (as if StageTable had rolled it).
func _with_plan(run: Run, changes: Dictionary) -> void:
	var plan := StageTable.stage(run.stage).duplicate(true)
	plan.merge(changes, true)
	run._plan = plan
	run._plan_key = [run.stage, run.route]


func _finish_wall(board: Board, id: int) -> void:
	board._after_wall(id, {"wall_cells": PackedVector2Array(), "solid": 1, "halves": 2, "ends": []})


# --- Mutators -----------------------------------------------------------------------------------

func test_mutators_change_the_stage() -> void:
	var plain := Run.new(4)
	plain.stage = 5
	var frenzy := Run.new(4)
	frenzy.stage = 5
	_with_plan(frenzy, {"mutators": ["frenzy"]})
	check_near(frenzy.ball_speed(), plain.ball_speed() * StageTable.FRENZY_SPEED, "Feeding Frenzy: faster creatures")
	check_near(frenzy.xp_multiplier(), plain.xp_multiplier() * StageTable.FRENZY_XP, "and double experience")
	var dark := Run.new(4)
	dark.stage = 5
	_with_plan(dark, {"mutators": ["midnight"]})
	check(dark.start_stage().fog, "Midnight: fog")
	check(not plain.start_stage().fog, "no fog without it")
	var windy := Run.new(4)
	windy.stage = 5
	_with_plan(windy, {"mutators": ["blizzard"]})
	check(windy.start_stage().wind_on, "Blizzard: wind")
	var thaw := Run.new(4)
	thaw.stage = 6
	_with_plan(thaw, {"mutators": ["thaw"]})
	check(thaw.start_stage().thaw, "Thaw: the board thaws")


func test_thaw_spreads_the_pools_every_five_walls() -> void:
	var grid := Grid.new(48, 32, FloeShape.OPEN, 2, 5)
	var before := grid.pool_cells().size()
	check(before > 0, "pools to thaw")
	var board := _board(grid)
	board.thaw = true
	var thawed: Array[Dictionary] = []
	for i in Board.THAW_WALLS:
		_finish_wall(board, i)
		for event in board.take_events():
			if event["type"] == "pools_thawed":
				thawed.append(event)
	check_equal(thawed.size(), 1, "once in five walls")
	var after := board.grid.pool_cells().size()
	check(after > before, "the pools grew")
	check_equal(after - before, (thawed[0]["cells"] as PackedVector2Array).size(), "by the cells it reported")
	for c in thawed[0]["cells"]:
		check(board.grid.is_pool(Vector2i(c)), "each new cell is open meltwater")


func test_mutators_suit_their_stage() -> void:
	check(not StageTable.mutator_fits("thaw", {"pools": 0}), "no thaw without meltwater")
	check(StageTable.mutator_fits("thaw", {"pools": 2}), "thaw with it")
	check(not StageTable.mutator_fits("blizzard", {"wind": true}), "no blizzard on a windy stage")
	check(not StageTable.mutator_fits("frenzy", {"mutators": ["frenzy"]}), "never twice")


func test_endless_rolls_a_mutator_from_stage_14() -> void:
	check(not StageTable.stage(13, 77).has("mutators"), "not on the first Endless stage")
	for number in range(StageTable.ENDLESS_MUTATORS_FROM, StageTable.ENDLESS_MUTATORS_FROM + 12):
		var plan := StageTable.stage(number, 77)
		check_equal(plan.get("mutators", []).size(), 1, "stage %d rolls one" % number)
		var id: String = plan["mutators"][0]
		check(StageTable.MUTATOR_ORDER.has(id), "a real mutator")
		if id == "thaw":
			check(plan["pools"] > 0, "thaw only with meltwater")
		check_equal(StageTable.stage(number, 77)["mutators"], plan["mutators"], "the same seed rolls the same")
	check(not StageTable.stage(20).has("mutators"), "without a seed, the table's own stage")


# --- Routes -------------------------------------------------------------------------------------

func test_each_stage_but_a_boss_has_two_routes() -> void:
	for number in range(2, StageTable.count() + 4):
		var options := StageTable.variants(number, 31)
		if StageTable.stage(number).has("boss"):
			check_equal(options.size(), 1, "stage %d: the boss's floe only" % number)
			continue
		check_equal(options.size(), 2, "stage %d: two routes" % number)
		var easy: Dictionary = options[0]
		var hard: Dictionary = options[1]
		check_equal(easy["shape"], StageTable.stage(number)["shape"], "the first is the table's floe")
		check(hard["shape"] != easy["shape"] and hard["shape"] != FloeShape.OPEN, "the hard way is another shape")
		check_equal(hard["mutators"].size(), easy.get("mutators", []).size() + 1, "with one more mutator")
		check_equal(hard["reward"], "pick", "and pays a pick")
		check_equal(StageTable.variants(number, 31), options, "the same seed gives the same routes")
	check_equal(StageTable.variants(4, 31)[0]["boss"], "bull", "stage 4: the Old Bull")
	check_equal(StageTable.variants(8, 31)[0]["boss"], "leopard", "stage 8: the Leopard Seal")
	check_equal(StageTable.variants(12, 31)[0]["boss"], "storm", "stage 12: the Storm")


func test_the_hard_route_pays_an_extra_pick() -> void:
	var easy := Run.new(12)
	easy.stage = 5
	easy.start_stage()
	var easy_breakdown := easy.finish_stage()
	var hard := Run.new(12)
	hard.stage = 5
	hard.route = 1
	hard.start_stage()
	check_equal(hard.board.grid.shape, StageTable.variants(5, 12)[1]["shape"], "the hard floe is played")
	var hard_breakdown := hard.finish_stage()
	check_equal(hard.pending_levels, easy.pending_levels + 1, "one more pick")
	check(hard_breakdown["route_pick"] and not easy_breakdown["route_pick"], "the clear says so")
	check_equal(hard.history[0]["route"], 1, "recorded")


func test_advance_takes_a_route() -> void:
	var run := Run.new(3)
	run.stage = 4
	check_equal(run.routes().size(), 2, "after the Old Bull, two ways on")
	run.advance(1)
	check_equal(run.stage, 5, "the next stage")
	check_equal(run.route, 1, "the hard way")
	check_equal(run.plan()["reward"], "pick", "its plan")
	run.advance()
	check_equal(run.route, 0, "the usual floe by default")


# --- Events -------------------------------------------------------------------------------------

func test_an_event_every_third_stage() -> void:
	var run := Run.new(5)
	for number in range(1, StageTable.count() + 1):
		run.stage = number
		check_equal(run.event_due(), number % 3 == 0 and number != StageTable.count(), "stage %d" % number)
	run.stage = 6
	var state := run.rng.state
	run.open_event()
	check(Run.EVENTS.has(run.event), "an event opens")
	check_equal(run.rng.state, state, "it never draws from the run's own numbers")
	run.close_event()
	check_equal(run.event, "", "and closes")
	check(not run.event_due(), "once a stage")
	run.endless = true
	run.stage = 15
	check(run.event_due(), "Endless has them too")


func test_events_are_chosen_by_seed() -> void:
	var kinds := {}
	for seed_value in 30:
		var a := Run.new(seed_value)
		a.stage = 3
		a.upgrades = {"quick_build": 1}
		a.open_event()
		var b := Run.new(seed_value)
		b.stage = 3
		b.upgrades = {"quick_build": 1}
		b.open_event()
		check_equal(a.event, b.event, "seed %d: the same event" % seed_value)
		check_equal(a.event_offer, b.event_offer, "and offer")
		kinds[a.event] = true
	check_equal(kinds.size(), 3, "every kind turns up")


func test_trading_post_sells_for_fish() -> void:
	var run := Run.new(9)
	run.stage = 3
	run.event = ""
	run.lives = 1  # no gamble
	run.upgrades = {}
	run.open_event()
	check_equal(run.event, "trader", "only the trading post fits")
	check_equal(run.event_offer.size(), Run.TRADER_CARDS, "three cards")
	check(not run.trade(0), "no fish, no sale")
	run.fish = 5
	var id := run.event_offer[0]
	var price := Run.fish_price(id)
	check(run.trade(0), "a sale")
	check_equal(run.fish, 5 - price, "paid in fish")
	check(run.has(id), "the upgrade is held")
	check_equal(run.event, "", "the event is over")
	check_equal(run.events[0]["took"], id, "recorded")


func test_fish_piles_count_toward_trading() -> void:
	var run := Run.new(2)
	run.start_stage()
	run.handle_event({"type": "fish_caught", "piles": 2, "at": Vector2.ZERO})
	check_equal(run.fish, 2, "two piles, two fish")


func test_gamble_trades_a_mitten_for_an_epic() -> void:
	var run := Run.new(4)
	run.stage = 6
	run.lives = 3
	run.upgrades = {}
	run.event = "gamble"
	run.event_offer = [run._gamble_prize()]
	run.events.append({"stage": 6, "kind": "gamble", "took": ""})
	var id := run.event_offer[0]
	check_equal(Upgrades.find(id)["rarity"], Upgrades.Rarity.EPIC, "an Epic")
	check(run.gamble(), "taken")
	check_equal(run.lives, 2, "a mitten paid")
	check(run.has(id), "the Epic held")
	run.lives = 1
	check(not run.available_events().has("gamble"), "never for the last mitten")


func test_elder_takes_an_upgrade_back_for_a_level() -> void:
	var run := Run.new(4)
	run.stage = 3
	run.upgrades = {"quick_build": 2}
	run.event = "elder"
	run.events.append({"stage": 3, "kind": "elder", "took": ""})
	check(not run.consult_elder("greed"), "only what you hold")
	var level := run.level
	check(run.consult_elder("quick_build"), "given up")
	check_equal(run.stacks("quick_build"), 1, "one stack")
	check_equal(run.level, level + 1, "a level's experience")
	check(run.pending_levels >= 1, "so a pick")
	var none := Run.new(4)
	none.stage = 3
	check(not none.available_events().has("elder"), "no elder with nothing to give")


# --- Bosses -------------------------------------------------------------------------------------

func test_the_old_bull() -> void:
	var bull := Ball.of_kind(Ball.Kind.BULL, Vector2(10, 10), Vector2(1, 1))
	check_equal(bull.weight, Ball.BULL_WEIGHT, "counts as 3")
	check_near(bull.radius, Ball.DEFAULT_RADIUS * Ball.BULL_RADIUS, "huge")
	var still := 0
	var walrus_still := 0
	var t := 0.0
	while t < 200.0:
		if Ball.rest_pace(t, Ball.BULL_REST) == 0.0:
			still += 1
		if Ball.rest_pace(t) == 0.0:
			walrus_still += 1
		t += 0.01
	check(still > walrus_still * 1.6, "he rests about twice as long")
	var penguin := Ball.new(Vector2.ZERO, Vector2.ZERO)
	var shared: Array[Ball] = [bull, penguin]
	check(Board.has_bull(shared), "he's in there")
	check_near(Board.room_for(Ball.BULL_WEIGHT + 1.0, true), Ball.BULL_WEIGHT, "sharing, they get his room only")
	check_near(Board.room_for(2.0, false), 2.0, "penguins get theirs")


func test_the_old_bull_wont_share() -> void:
	var board := Board.new(0.25, 3, Grid.new())
	board.add_ball(Ball.of_kind(Ball.Kind.BULL, Vector2(10.5, 10.5), Vector2(1, 1)))
	board.add_ball(Ball.new(Vector2(30.5, 16.5), Vector2(1, 1)))
	board._update_pens()
	check_equal(board.pens.size(), 1, "one space")
	check_near(board.pens[0].limit, board.pen_limit_cells() * Ball.BULL_WEIGHT, "his room only, not four penguins'")
	check(not board.pens[0].locked, "so the whole floe doesn't lock")
	var penguins := Board.new(0.25, 3, Grid.new())
	for i in 4:
		penguins.add_ball(Ball.new(Vector2(10.5 + i * 5, 16.5), Vector2(1, 1)))
	penguins._update_pens()
	check(penguins.pens[0].locked, "four penguins' room does")


func test_the_old_bull_shoves_walls_back() -> void:
	var board := _board()
	var bull := Ball.of_kind(Ball.Kind.BULL, Vector2(30.5, 16.5), Vector2(-1, 0))
	board.add_ball(bull)
	check(board.start_wall(Vector2i(20, 16), false), "a wall toward him")
	var pushed := false
	var broken := false
	for i in 240:
		board.step()
		for event in board.take_events():
			pushed = pushed or event["type"] == "bull_pushed"
			broken = broken or event["type"] == "half_broken"
		if pushed:
			break
	check(pushed, "he shoved it")
	check(not broken, "it didn't break")
	check_equal(board.lives, 3, "no mitten lost")


func test_the_leopard_seal_leaves_when_its_holes_are_sealed() -> void:
	var grid := Grid.new(48, 32, FloeShape.OPEN, 0, 4, 0, 2)
	var board := _board(grid)
	board.add_ball(Ball.new(Vector2(24.5, 16.5), Vector2(1, 1)))
	board.leopard = true
	board.boss = "leopard"
	board.leopard_every = Board.BOSS_LEOPARD_EVERY
	for pair in grid.hole_pairs():
		for cell: Vector2i in pair:
			grid.fill(cell)
	board.leopard_timer = Board.LEOPARD_WARN + 0.05
	var left := _events_of(board, 0.2, "leopard_left")
	check_equal(left.size(), 1, "it leaves")
	check(not board.leopard, "gone")
	check_equal(board.state, Board.State.CLEARED, "and the boss stage is won")


func test_the_leopard_boss_surfaces_more_often() -> void:
	var run := Run.new(6)
	run.stage = 8
	var board := run.start_stage()
	check_equal(board.boss, "leopard", "the boss")
	check(board.leopard, "a leopard seal")
	check_near(board.leopard_every, Board.BOSS_LEOPARD_EVERY, "more often")
	check(board.grid.hole_pairs().size() >= 3, "a floe full of breathing holes")


func test_the_storm_sinks_the_outer_ring() -> void:
	var board := _board()
	board.boss = "storm"
	var sitter := Ball.new(Vector2(1.5, 16.5), Vector2.ZERO)
	board.add_ball(sitter)
	board.add_ball(Ball.new(Vector2(24.5, 16.5), Vector2(1, 1)))
	var room := board.pen_limit_cells()
	var open := board.grid.open_count()
	var warned: Array[Dictionary] = []
	for i in Board.STORM_WALLS:
		_finish_wall(board, i)
		for event in board.take_events():
			if event["type"] == "storm_warning":
				warned.append(event)
	check_equal(warned.size(), 1, "it warns after its walls")
	var ring: PackedVector2Array = warned[0]["cells"]
	check_equal(ring.size(), 2 * 46 + 2 * 30 - 4, "the whole outer ring")
	check(board.start_wall(Vector2i(20, 1), false), "a wall dug along the edge")
	board.storm_at = board.time + 0.05
	var sank := _events_of(board, 0.5, "storm_sank")
	check_equal(sank.size(), 1, "it sinks")
	check(board.grid.is_off(Vector2i(10, 1)), "the ring is sea")
	check(not board.grid.is_off(Vector2i(1, 16)), "but not where a penguin stands")
	check_equal(board.lives, 2, "the wall in the ring broke: a mitten")
	check(board.grid.open_count() < open - 100, "the floe shrank")
	check_near(board.pen_limit_cells(), room * (board.grid.playable_area - sank[0]["cells"].size()) / board.grid.playable_area, "the room shrinks with the floe")
	check(board.storm_at < 0.0 and board.storm_cells.is_empty(), "the warning is over")
	check_equal(board.storm_rings, 1, "one ring down")
	board.storm_rings = Board.STORM_RINGS
	check_equal(board.storm_walls_left(), -1, "after three it blows over")
	for i in Board.STORM_WALLS:
		_finish_wall(board, 10 + i)
	check(board.storm_at < 0.0, "and warns no more")
	var next := board.grid.outer_ring()
	check(not next.has(Vector2(10, 1)) and next.has(Vector2(10, 2)), "the next ring is the next one in")


func test_a_huddle_made_before_the_storm_stays_made() -> void:
	var board := Board.new(0.25, 3, Grid.new())
	board.boss = "storm"
	for i in 4:
		board.add_ball(Ball.new(Vector2(10.5 + i * 5, 16.5), Vector2(1, 1)))
	board.add_ball(Ball.new(Vector2(40.5, 16.5), Vector2(1, 1)))
	board.grid.fill_cells(PackedVector2Array(range(1, 31).map(func(y: int) -> Vector2: return Vector2(30, y))))
	board._update_pens()
	var big: Board.Pen = board.pens[0] if board.pens[0].balls.size() == 4 else board.pens[1]
	check(big.locked, "four penguins huddled")
	board.storm_sunk = 800
	board._update_pens(false)
	big = board.pens[0] if board.pens[0].balls.size() == 4 else board.pens[1]
	check(big.area > big.limit, "over today's smaller room")
	check(big.locked, "but still made")


func test_storm_and_thaw_survive_a_snapshot() -> void:
	var board := _board(Grid.new(48, 32, FloeShape.OPEN, 2, 5))
	board.boss = "storm"
	board.thaw = true
	board.add_ball(Ball.new(Vector2(24.5, 16.5), Vector2(1, 1)))
	for i in Board.STORM_WALLS:
		_finish_wall(board, i)
	var snap := board.snapshot()
	var at := board.storm_at
	board.restore(snap)
	check_near(board.storm_at, at, "the warning")
	check_equal(board.storm_cells.size(), snap["storm"][1].size(), "its ring")
	check_equal(board._walls_for_thaw, Board.STORM_WALLS, "the thaw's count")
	board.storm_sunk = 90
	board.restore(board.snapshot())
	check_equal(board.storm_sunk, 90, "what it sank")


func test_boss_stages_in_the_run() -> void:
	for number in [4, 8, 12]:
		var run := Run.new(3)
		run.stage = number
		var board := run.start_stage()
		check(board.boss != "", "stage %d has its boss" % number)
		check(StageTable.BOSSES[board.boss].has("music"), "with music")
		check(ResourceLoader.exists("res://audio/music_%s.wav" % StageTable.BOSSES[board.boss]["music"]), "that exists")
	var run := Run.new(3)
	run.stage = 4
	var board := run.start_stage()
	var bulls := board.balls.filter(func(b: Ball) -> bool: return b.kind == Ball.Kind.BULL)
	check_equal(bulls.size(), 1, "the Old Bull is on stage 4")


# --- Biomes -------------------------------------------------------------------------------------

func test_endless_biomes_change_every_six_stages() -> void:
	var count := StageTable.count()
	check_equal(StageTable.biome(count), "", "no biome before Endless")
	check_equal(StageTable.biome(count + 1), "pack", "pack ice first")
	check_equal(StageTable.biome(count + 6), "pack", "for six stages")
	check_equal(StageTable.biome(count + 7), "glacier", "then the glacier front")
	check_equal(StageTable.biome(count + 13), "aurora", "then the aurora field")
	check_equal(StageTable.biome(count + 19), "pack", "and round again")
	var glacier := StageTable.stage(count + 8)
	var mix: Array = StageTable.BIOMES["glacier"]["hazards"]
	for key in mix[8 % mix.size()]:
		check_equal(glacier.get(key), mix[8 % mix.size()][key], "the glacier's own hazards: %s" % key)
	for number in range(count + 1, count + 25):
		var plan := StageTable.stage(number, 5)
		if plan.get("leopard", false):
			check(plan.get("holes", 0) > 0, "stage %d: the leopard has holes" % number)
		check(not plan.has("boss"), "no boss in Endless")


func test_biomes_recolour_the_scenery_only() -> void:
	var sea := Palette.c("sea_near")
	var locked := Palette.c("pen_locked")
	Palette.biome = "aurora"
	check(Palette.c("sea_near") != sea, "the sea changes")
	check_equal(Palette.c("pen_locked"), locked, "meaning doesn't")
	for biome in Palette.BIOMES:
		for key in Palette.BIOMES[biome]:
			check(key in ["background", "sea_near", "sea_far", "foam", "grid_line"], "%s only recolours scenery (%s)" % [biome, key])
	Palette.biome = ""
	check_equal(Palette.c("sea_near"), sea, "and back")
