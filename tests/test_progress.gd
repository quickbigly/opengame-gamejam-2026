extends TestSuite
## Phase 4, between runs: save versions and migration, runs saved between stages, the bestiary,
## the difficulty ladder, expedition leaders, the unlock tree and field notes, and the wardrobe.

const TEST_SAVE := "user://test_progress_save.cfg"
const TEST_LOG := "user://test_progress_runs.jsonl"


## Points the save and the run log at scratch files (empty), and returns what they were.
func _scratch() -> Array:
	var before := [SaveFile.path, RunLog.path]
	SaveFile.path = TEST_SAVE
	RunLog.path = TEST_LOG
	for file in [TEST_SAVE, TEST_LOG]:
		if FileAccess.file_exists(file):
			DirAccess.remove_absolute(file)
	return before


func _restore(before: Array) -> void:
	for file in [TEST_SAVE, TEST_LOG]:
		if FileAccess.file_exists(file):
			DirAccess.remove_absolute(file)
	SaveFile.path = before[0]
	RunLog.path = before[1]


## A save as the game wrote it before Phase 4: no [meta], bests, the daily and settings.
func _write_old_save(with_bests: bool) -> void:
	var config := ConfigFile.new()
	config.set_value("settings", "music_volume", 0.35)
	config.set_value("settings", "colorblind", true)
	config.set_value("settings", "difficulty", "expedition")
	if with_bests:
		config.set_value("best", "score", 123456)
		config.set_value("best", "stage", 13)
		config.set_value("best_relaxed", "score", 4000)
		config.set_value("best_relaxed", "stage", 5)
		config.set_value("best_expedition", "score", 99000)
		config.set_value("best_expedition", "stage", 13)
		config.set_value("daily", "date", "2026-12-01")
		config.set_value("daily", "score", 777)
	config.save(TEST_SAVE)


# --- Save versions ------------------------------------------------------------------------------

func test_an_old_save_keeps_its_bests_and_settings() -> void:
	var before := _scratch()
	_write_old_save(true)
	var config := SaveFile.open()
	check_equal(SaveFile.version_of(config), SaveFile.VERSION, "migrated to the current version")
	check_equal(config.get_value("best", "score"), 123456, "Normal best kept")
	check_equal(config.get_value("best", "stage"), 13, "Normal best stage kept")
	check_equal(config.get_value("best_relaxed", "score"), 4000, "Relaxed best kept")
	check_equal(config.get_value("best_expedition", "score"), 99000, "Expedition best kept")
	check_equal(config.get_value("daily", "score"), 777, "daily best kept")
	check_near(config.get_value("settings", "music_volume"), 0.35, "a setting kept")
	check_equal(config.get_value("settings", "colorblind"), true, "another kept")
	var progress := Progress.read_from(config)
	check_equal(progress.unlocked.size(), Unlocks.NODES.size(), "a player from before keeps every upgrade, creature and floe")
	check(progress.milestone_met("win"), "and their win counts")
	check(progress.milestone_met("expedition"), "an Expedition win counts")
	check_equal(progress.ladder, 1, "and opens Expedition +1")
	# Written back: the file on disk is now version 1, and opening it again changes nothing.
	var again := ConfigFile.new()
	again.load(TEST_SAVE)
	check_equal(SaveFile.version_of(again), SaveFile.VERSION, "written back")
	check(not SaveFile.migrate(again), "nothing left to migrate")
	_restore(before)


func test_an_old_save_without_play_starts_the_tree_fresh() -> void:
	var before := _scratch()
	_write_old_save(false)
	var config := SaveFile.open()
	check(not config.has_section(Progress.SECTION), "no progress invented")
	check_equal(Progress.read_from(config).unlocked.size(), 0, "a new player's tree")
	check_near(config.get_value("settings", "music_volume"), 0.35, "settings kept")
	_restore(before)


func test_a_newer_save_is_never_written_down() -> void:
	var before := _scratch()
	var config := ConfigFile.new()
	config.set_value("meta", "version", SaveFile.VERSION + 3)
	config.set_value("best", "score", 5)
	config.save(TEST_SAVE)
	var opened := SaveFile.open()
	check_equal(SaveFile.version_of(opened), SaveFile.VERSION + 3, "version left as it is")
	SaveFile.store(opened)
	var on_disk := ConfigFile.new()
	on_disk.load(TEST_SAVE)
	check_equal(SaveFile.version_of(on_disk), SaveFile.VERSION + 3, "and never lowered")
	_restore(before)


func test_a_new_save_is_stamped() -> void:
	var before := _scratch()
	SaveFile.update(func(config: ConfigFile) -> void: config.set_value("settings", "tips", false))
	var config := ConfigFile.new()
	config.load(TEST_SAVE)
	check_equal(SaveFile.version_of(config), SaveFile.VERSION, "version written with the first save")
	_restore(before)


func test_settings_accept_the_ladder_rungs() -> void:
	check_equal(Settings.sanitize("difficulty", "expedition_3"), "expedition_3", "a rung")
	check_equal(Settings.sanitize("difficulty", "expedition_9"), "relaxed", "no such rung: the default")


# --- Runs saved between stages ------------------------------------------------------------------

## Plays the run's current stage with a bot; returns whether it was cleared.
func _play_stage(run: Run, seed_value: int) -> bool:
	var board := run.start_stage()
	var bot := Bot.new("expert", seed_value * 31 + run.stage)
	bot.begin(board)
	while board.state == Board.State.PLAYING and board.time < 300.0:
		board.step()
		for event in board.take_events():
			run.handle_event(event)
		bot.update()
	return board.state == Board.State.CLEARED


## Between two stages as a player would go: the event (a card bought or the gamble taken), every
## pick (a reroll first when there is one) and the hard route on odd stages. `reload` saves the
## run to a ConfigFile and plays on from a fresh copy after every step. Returns the run and every
## offer seen.
func _play_through(seed_value: int, stages: int, reload: bool) -> Array:
	var run := Run.new(seed_value)
	run.start_with_leader("digger")
	var offers: Array = []
	for i in stages:
		if not _play_stage(run, seed_value):
			break
		run.finish_stage()
		if reload:
			run = _reloaded(run)
		if run.event_due():
			run.open_event()
			if reload:
				run = _reloaded(run)
			offers.append(run.event_offer.duplicate())
			if run.event == "gamble":
				run.gamble()
			elif run.event == "trader":
				run.trade(0)
			run.close_event()
		while run.pending_levels > 0:
			run.open_offer()
			if reload:
				run = _reloaded(run)
			offers.append(run.offer.duplicate())
			if run.rerolls_left > 0:
				run.reroll()
				if reload:
					run = _reloaded(run)
				offers.append(run.offer.duplicate())
			if run.offer.is_empty():
				break
			run.pick(run.offer.size() - 1)
			if reload:
				run = _reloaded(run)
		run.advance(run.stage % 2)
		if reload:
			run = _reloaded(run)
	return [run, offers]


## A run written to a save file and read back, as main.gd's Continue does.
func _reloaded(run: Run) -> Run:
	var config := ConfigFile.new()
	config.set_value("run", "data", SaveFile.pack({"run": run.to_save(), "at": "between"}))
	var text := config.encode_to_text()
	var back := ConfigFile.new()
	back.parse(text)
	var copy := Run.from_save(SaveFile.unpack(back.get_value("run", "data"))["run"])
	check(copy != null, "the save reads back")
	return copy


func test_a_saved_run_plays_the_same_as_one_never_saved() -> void:
	var plain: Array = _play_through(21, 5, false)
	var saved: Array = _play_through(21, 5, true)
	var a: Run = plain[0]
	var b: Run = saved[0]
	check(a.stage >= 4, "the bot got a few stages in (stage %d)" % a.stage)
	check_equal(b.stage, a.stage, "same stage reached")
	check_equal(b.score, a.score, "same score")
	check_equal(b.upgrades, a.upgrades, "same upgrades")
	check_equal(b.upgrades.keys(), a.upgrades.keys(), "taken in the same order")
	check_equal(b.lives, a.lives, "same mittens")
	check_equal(b.fish, a.fish, "same fish")
	check_equal(saved[1], plain[1], "same offers, rerolls and events all the way")
	check_equal(b.rng.state, a.rng.state, "and the same random numbers to come")
	check_equal(b.summary(false)["stages"], a.summary(false)["stages"], "same stage history")


func test_an_open_offer_survives_the_save() -> void:
	var run := Run.new(8)
	run.pending_levels = 2
	run.open_offer()
	var copy := _reloaded(run)
	check_equal(copy.offer, run.offer, "the same cards on the table")
	check_equal(copy.rerolls_left, run.rerolls_left, "the same rerolls left")
	run.reroll()
	copy.reroll()
	check_equal(copy.offer, run.offer, "and a reroll deals the same new cards")


func test_a_save_from_another_version_is_dropped() -> void:
	var data := Run.new(3).to_save()
	data["version"] = Run.SAVE_VERSION + 1
	check(Run.from_save(data) == null, "not this version's")
	check(Run.from_save({}) == null, "nothing saved")


# --- Bestiary -----------------------------------------------------------------------------------

func test_a_stage_fills_the_bestiary() -> void:
	var progress := Progress.new()
	var run := Run.new(4)
	run.stage = 4
	run.start_stage()
	var fresh := progress.meet_stage(run)
	check(fresh.has(Bestiary.boss_id("bull")), "the Old Bull met")
	check(fresh.has(Bestiary.kind_id(Ball.Kind.SWIFT)), "a puffin met")
	check(fresh.has(Bestiary.hazard_id("slick")), "slick ice met")
	check(fresh.has(Bestiary.hazard_id("pools")), "meltwater met")
	check(not fresh.has(Bestiary.kind_id(Ball.Kind.BULL)), "the Bull is a boss entry, not a creature")
	check(progress.meet_stage(run).is_empty(), "nothing new the second time")
	check_equal(progress.met[Bestiary.hazard_id("slick")], 2, "but counted again")


func test_huddles_are_counted_by_kind() -> void:
	var board := Board.new(0.2, 3, Grid.new())
	board.spawn_balls(2, RandomNumberGenerator.new(), Ball.DEFAULT_SPEED, Ball.DEFAULT_RADIUS, [Ball.Kind.EGG])
	var locks: Array[Dictionary] = []
	# Wall the floe down until both huddle.
	for x in range(1, board.grid.width - 1):
		for y in range(1, board.grid.height - 1):
			var cell := Vector2i(x, y)
			var near := false
			for ball in board.balls:
				if ball.position.distance_to(Vector2(cell) + Vector2(0.5, 0.5)) < 4.0:
					near = true
			if not near and board.grid.is_open(cell):
				board.grid.fill(cell)
	board._update_pens()
	for event in board.take_events():
		if event["type"] == "pen_locked":
			locks.append(event)
	var kinds := []
	for event in locks:
		kinds.append_array(event["kinds"])
	check_equal(kinds.size(), 2, "both creatures reported as they huddle")
	var progress := Progress.new()
	for event in locks:
		progress.on_event(event)
	check_equal(progress.huddled.get(Bestiary.kind_id(Ball.Kind.EGG), 0), 1, "the egg counted")
	check_equal(progress.stats["huddled"], 2, "and the total")


# --- Field notes, milestones and the ladder -----------------------------------------------------

func _finished_run(cleared: int, goals: int, mode := "standard", key := "normal") -> Run:
	var run := Run.new(1, key, mode)
	for i in cleared:
		run.history.append({"stage": i + 1, "cleared": true})
	run.stage = cleared + 1
	run.goals_met = goals
	return run


func test_field_notes_per_run() -> void:
	check_equal(Progress.notes_for(_finished_run(5, 2), false), 7, "a stage cleared and a goal met: a note each")
	check_equal(Progress.notes_for(_finished_run(12, 4), true), 16 + Unlocks.WIN_NOTES, "a win pays more")
	check_equal(Progress.notes_for(_finished_run(5, 2, "zen"), false), 0, "Zen pays nothing")
	var progress := Progress.new()
	var zen := progress.finish_run(_finished_run(9, 3, "zen"), false)
	check_equal(zen["notes"], 0, "Zen earns no notes")
	check_equal(progress.stats["runs"], 0, "and isn't counted")


func test_endless_is_paid_only_for_what_it_adds() -> void:
	var progress := Progress.new()
	var run := _finished_run(12, 3)
	var won := progress.finish_run(run, true)
	check_equal(won["notes"], 15 + Unlocks.WIN_NOTES, "the win")
	run.history.append({"stage": 13, "cleared": true})
	run.history.append({"stage": 14, "cleared": false})
	run.stage = 14
	run.goals_met = 4
	var later := progress.finish_run(run, false)
	check_equal(later["notes"], 2, "one more stage and one more goal")
	check_equal(progress.stats["runs"], 1, "still one run")
	check_equal(progress.stats["wins"], 1, "and one win")
	check_equal(progress.stats["goals"], 4, "goals counted once")


func test_the_ladder_climbs_on_expedition_wins() -> void:
	var progress := Progress.new()
	check_equal(progress.difficulties().size(), 3, "Relaxed, Normal and Expedition to start")
	progress.finish_run(_finished_run(12, 0, "standard", "normal"), true)
	check_equal(progress.ladder, 0, "a Normal win opens no rung")
	progress.finish_run(_finished_run(12, 0, "standard", "expedition"), true)
	check_equal(progress.ladder, 1, "an Expedition win opens +1")
	check(progress.difficulties().has("expedition_1"), "now on the title")
	progress.finish_run(_finished_run(12, 0, "standard", "expedition_1"), true)
	check_equal(progress.ladder, 2, "+1 opens +2")
	progress.ladder = Progress.LADDER_TOP
	progress.finish_run(_finished_run(12, 0, "standard", "expedition_5"), true)
	check_equal(progress.ladder, Progress.LADDER_TOP, "+5 is the top")
	check(progress.milestone_met("ladder_5"), "and winning it is a milestone")


func test_each_rung_adds_its_rule() -> void:
	var base := Run.new(2, "expedition")
	base.stage = 6
	var rungs: Array[Run] = []
	for n in range(1, 6):
		var run := Run.new(2, "expedition_%d" % n)
		run.stage = 6
		rungs.append(run)
		check_equal(run.ascension, n, "parsed +%d" % n)
		check_equal(run.difficulty, "expedition", "still Expedition")
		check_equal(run.difficulty_label(), "Expedition +%d" % n, "named")
	check_near(rungs[0].pen_limit(), base.pen_limit() * Run.LADDER_LIMIT, "+1: tighter huddles")
	check_equal(rungs[1].lives, base.lives, "+2: the same mittens to start")
	check_equal(rungs[1].max_lives(), base.max_lives() - Run.LADDER_CAP, "but fewer at most")
	check_equal(rungs[2].pool_count(), base.pool_count() + Run.LADDER_POOLS, "+3: more pools")
	check_near(rungs[3].ball_speed(), base.ball_speed() * Run.LADDER_SPEED, "+4: faster creatures")
	check_equal(rungs[4].rerolls_per_offer(), base.rerolls_per_offer() - 1, "+5: one fewer reroll")
	check_near(rungs[4].pen_limit(), rungs[0].pen_limit(), "and every rung below")
	check_equal(Run.new(2, "normal_3").ascension, 0, "only Expedition climbs")
	check_equal(Run.new(2, "nonsense").difficulty, "normal", "an unknown key is Normal")


func test_milestones_unlock_leaders_and_the_wardrobe() -> void:
	var progress := Progress.new()
	check(progress.has_leader(Leaders.CREW), "the Crew from the start")
	check(not progress.has_leader("digger"), "Digger Mo waits for a win")
	check(not progress.has_item("igloo", "blue"), "so do blue igloos")
	var result := progress.finish_run(_finished_run(12, 0), true)
	check(progress.has_leader("digger"), "a win unlocks Digger Mo")
	check(result["unlocked"].has("Leader: Digger Mo"), "and the end screen says so")
	check(result["unlocked"].has("Igloos: Blue ice"), "with the blue igloos")
	check(result["unlocked"].has("Scarf: Striped neck warmer"), "and the first run's scarf")
	progress.leader = "angler"
	check_equal(progress.chosen_leader(), Leaders.CREW, "a locked leader can't lead")
	progress.stats["fish"] = 25
	check_equal(progress.chosen_leader(), "angler", "25 fish piles unlock Old Salt")
	progress.wardrobe["hat"] = "top_hat"
	check_equal(progress.worn("hat"), "none", "a locked hat isn't worn")
	progress.beaten[Bestiary.boss_id("bull")] = 1
	check_equal(progress.worn("hat"), "top_hat", "beating the Bull unlocks it")


func test_progress_reads_back_and_ignores_junk() -> void:
	var progress := Progress.new()
	progress.notes = 7
	progress.unlocked.assign(["old_tricks", "cousins"])
	progress.met = {"kind_basic": 3}
	progress.huddled = {"kind_basic": 40}
	progress.stats["fish"] = 9
	progress.ladder = 2
	progress.leader = "scout"
	progress.wardrobe["parka"] = "fur"
	var back := Progress.from_dict(progress.to_dict())
	check_equal(back.to_dict(), progress.to_dict(), "everything round-trips")
	var junk := Progress.from_dict({"notes": -4, "unlocked": ["nope", "old_tricks", "old_tricks"], "ladder": 40,
		"wardrobe": {"hat": "crown"}, "stats": "x", "met": [1]})
	check_equal(junk.notes, 0, "no negative notes")
	check_equal(junk.unlocked, ["old_tricks"] as Array[String], "unknown and repeated nodes dropped")
	check_equal(junk.ladder, Progress.LADDER_TOP, "ladder capped")
	check_equal(junk.wardrobe["hat"], "none", "an unknown hat dropped")


# --- The unlock tree ----------------------------------------------------------------------------

func test_every_upgrade_is_in_the_tree_once() -> void:
	var seen := {}
	for id in Unlocks.STARTING_UPGRADES:
		seen[id] = seen.get(id, 0) + 1
	for node in Unlocks.NODES:
		for id in node.get("upgrades", []):
			seen[id] = seen.get(id, 0) + 1
	for upgrade in Upgrades.ALL:
		check_equal(seen.get(upgrade["id"], 0), 1, "%s once" % upgrade["id"])
	check_equal(seen.size(), Upgrades.ALL.size(), "nothing that isn't an upgrade")
	check(Unlocks.STARTING_UPGRADES.size() < Upgrades.ALL.size(), "a new player's pool is smaller")
	var kinds := Unlocks.STARTING_KINDS.duplicate()
	var shapes := Unlocks.STARTING_SHAPES.duplicate()
	for node in Unlocks.NODES:
		kinds.append_array(node.get("kinds", []))
		shapes.append_array(node.get("shapes", []))
	for kind in StageTable.ENDLESS_KIND_CYCLE:
		check(kinds.has(kind), "%s can be unlocked" % Ball.KIND_NAMES[kind])
	for shape in FloeShape.ALL:
		check(shapes.has(shape), "%s can be unlocked" % shape)


func test_buying_goes_branch_by_branch() -> void:
	var progress := Progress.new()
	progress.notes = 4
	check(not progress.buy("new_actives"), "not before Old tricks")
	check(progress.buy("old_tricks"), "the branch's first")
	check_equal(progress.notes, 2, "paid for")
	check(not progress.buy("old_tricks"), "only once")
	check(not progress.buy("new_actives"), "too few notes for the next")
	check(progress.buy("cousins"), "another branch's first")
	check_equal(progress.notes, 0, "spent")


func test_locked_upgrades_are_never_offered() -> void:
	var progress := Progress.new()
	var run := Run.new(5)
	progress.apply_unlocks(run)
	check_equal(run.locked.size(), Upgrades.ALL.size() - Unlocks.STARTING_UPGRADES.size(), "everything past the first twenty")
	for i in 60:
		run.open_offer()
		for id in run.offer:
			check(Unlocks.STARTING_UPGRADES.has(id), "%s from the starting pool" % id)
	run.fish = 99
	run.stage = 3
	run.open_event()
	for id in run.event_offer:
		check(not run.locked.has(id), "the trading post too")
	progress.unlocked.assign(Unlocks.all_ids())
	var open := Run.new(5)
	progress.apply_unlocks(open)
	check(open.locked.is_empty(), "the whole tree: everything")


func test_only_standard_runs_use_the_tree() -> void:
	var progress := Progress.new()
	for mode in ["daily", "zen", "seeded"]:
		var run := Run.new(5, "normal", mode)
		progress.apply_unlocks(run)
		check(run.locked.is_empty() and run.locked_shapes.is_empty() and run.locked_kinds.is_empty(), mode + " has everything")


func test_locked_floes_and_creatures_stay_out_of_endless_and_the_hard_route() -> void:
	var progress := Progress.new()
	var run := Run.new(9)
	progress.apply_unlocks(run)
	for stage_number in range(2, 12):
		run.stage = stage_number - 1
		var options := run.routes()
		if options.size() > 1:
			check(not run.locked_shapes.has(options[1]["shape"]), "stage %d's hard route on an unlocked floe" % stage_number)
		check_equal(options[0]["shape"], StageTable.stage(stage_number)["shape"], "the table's own floe kept")
	run.endless = true
	for stage_number in range(13, 40):
		run.stage = stage_number
		run.route = 0
		var plan := run.plan()
		check(not run.locked_shapes.has(plan["shape"]), "Endless %d on an unlocked floe" % stage_number)
		var table_kinds: Array = StageTable.stage(StageTable.count())["kinds"]
		for i in range(table_kinds.size(), plan["kinds"].size()):
			check(not run.locked_kinds.has(plan["kinds"][i]), "Endless %d's new creatures unlocked" % stage_number)


# --- Leaders ------------------------------------------------------------------------------------

func test_leaders_bring_their_perk_and_quirk() -> void:
	var crew := Run.new(6)
	crew.start_with_leader(Leaders.CREW)
	crew.stage = 5
	check(crew.upgrades.is_empty(), "the Crew starts with nothing")
	var digger := Run.new(6)
	digger.start_with_leader("digger")
	digger.stage = 5
	check_equal(digger.stacks("quick_build"), 2, "Digger Mo: 2 Sharper Shovels")
	check_near(digger.pen_limit(), crew.pen_limit() * Leaders.DIGGER_LIMIT, "and tighter huddles")
	var angler := Run.new(6)
	angler.start_with_leader("angler")
	check(angler.has("freeze"), "Old Salt: a Fish Bucket")
	check_equal(angler.rerolls_per_offer(), crew.rerolls_per_offer() - 1, "and a reroll fewer")
	angler.handle_event({"type": "fish_caught", "piles": 2})
	check_equal(angler.fish, 4, "fish piles count twice")
	var scout := Run.new(6)
	scout.start_with_leader("scout")
	scout.stage = 5
	check(scout.has("survey"), "Scout Wren: Survey")
	check_equal(scout.banishes_left, Run.BANISHES + Leaders.SCOUT_BANISHES, "and more banishes")
	scout.open_offer()
	check_equal(scout.offer.size(), Leaders.SCOUT_OFFER, "but fewer cards")
	scout.reroll()
	check_equal(scout.offer.size(), Leaders.SCOUT_OFFER, "after a reroll too")
	var quartermaster := Run.new(6)
	quartermaster.start_with_leader("quartermaster")
	quartermaster.stage = 5
	check_equal(quartermaster.lives, crew.lives + 1, "Quartermaster Bo: a mitten more")
	check_equal(quartermaster.max_lives(), crew.max_lives() + 1, "and one more at most")
	check_near(quartermaster.point_multiplier(), crew.point_multiplier() * Leaders.QUARTERMASTER_POINTS, "and fewer points")
	check_equal(Run.new(6).summary(false)["leader"], Leaders.CREW, "the run log names the leader")


# --- Wardrobe -----------------------------------------------------------------------------------

func test_only_the_plain_penguin_dresses_up() -> void:
	var hat := Creature.hat
	var scarf := Creature.scarf
	Creature.hat = "none"
	Creature.scarf = "none"
	var plain := Creature.of_kind(Ball.Kind.BASIC)
	var shy := Creature.of_kind(Ball.Kind.SHY)
	var skater := Creature.of_kind(Ball.Kind.SKATER)
	Creature.hat = "top_hat"
	Creature.scarf = "knit"
	var dressed := Creature.of_kind(Ball.Kind.BASIC)
	var shy_after := Creature.of_kind(Ball.Kind.SHY)
	var skater_after := Creature.of_kind(Ball.Kind.SKATER)
	check_equal(dressed._meshes.size(), plain._meshes.size() + 2, "a hat and a scarf on the plain penguin")
	check_equal(shy_after._meshes.size(), shy._meshes.size(), "the shy penguin keeps its own hat only")
	check_equal(skater_after._meshes.size(), skater._meshes.size(), "the skater keeps its own scarf only")
	check_equal(shy_after.dress, "", "marked kinds never dress")
	check(dressed.dress != plain.dress, "a change of clothes rebuilds the plain penguin")
	for creature in [plain, shy, skater, dressed, shy_after, skater_after]:
		creature.free()
	Creature.hat = hat
	Creature.scarf = scarf
	for slot in Cosmetics.SLOTS:
		for item in Cosmetics.ITEMS[slot]:
			check(item["unlock"] == "" or Progress.MILESTONES.has(item["unlock"]), "%s unlocks by a real milestone" % item["id"])
		check(Cosmetics.ids(slot).has(Cosmetics.DEFAULTS[slot]), "%s has its default" % slot)
	for leader in Leaders.ALL:
		check(leader["unlock"] == "" or Progress.MILESTONES.has(leader["unlock"]), "%s unlocks by a real milestone" % leader["id"])
