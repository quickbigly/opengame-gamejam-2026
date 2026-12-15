extends TestSuite
## Phase 7, reach: high-contrast creatures, visual cues for sounds (Captions), the share card
## (ShareCard), replays and ghosts (Replay) and touch (Gestures).


func test_the_reach_settings_start_off() -> void:
	for key in ["high_contrast", "sound_captions"]:
		var entry := Settings.entry_of(key)
		check(not entry.is_empty(), "%s is in the settings" % key)
		check_equal(Settings.default_of(key), false, "%s starts off" % key)
		check(not entry.get("hidden", false), "%s is on the settings screen" % key)


func test_a_creature_wears_an_outline_only_in_high_contrast() -> void:
	var creature := Creature.of_kind(Ball.Kind.BASIC)
	var meshes := creature.find_children("*", "MeshInstance3D", true, false)
	check(not meshes.is_empty(), "a penguin has parts")
	for mesh: MeshInstance3D in meshes:
		check(mesh.material_overlay == null, "no outline by default")
	creature.set_outline(true)
	for mesh: MeshInstance3D in meshes:
		check(mesh.material_overlay != null, "every part outlined")
	check_equal((meshes[0] as MeshInstance3D).material_overlay.get_shader_parameter("mode"), Materials.Lit.OUTLINE, "drawn by the shared lit shader's outline mode, not a new shader")
	creature.set_outline(false)
	for mesh: MeshInstance3D in meshes:
		check(mesh.material_overlay == null, "and off again")
	creature.free()


## Every effect a stage can play says what it means; only the interface's own clicks don't.
func test_every_play_sound_has_a_caption() -> void:
	var silent := ["ui_move", "ui_select", "ui_back", "turn", "pick", "banish"]
	for sound_name: String in Audio.SOUNDS:
		var caption := Captions.text(sound_name)
		if sound_name in silent:
			check_equal(caption, "", "%s is an interface click" % sound_name)
		else:
			check(caption != "", "%s has a caption" % sound_name)
	check_equal(Captions.text("voice_big"), "Walrus calls", "a voice names its creature")
	check_equal(Captions.text("voice_bull"), "The Old Bull calls", "and the Old Bull's")
	check_equal(Captions.text("no_such_sound"), "", "an unknown sound has none")


func test_captions_repeat_as_a_count_and_keep_the_newest() -> void:
	var shown: Array[Dictionary] = []
	Captions.add(shown, "Chime: a huddle locks", 0.0)
	Captions.add(shown, "Thump: a wall sets", 0.1)
	Captions.add(shown, "Chime: a huddle locks", 0.2)
	check_equal(shown.size(), 2, "a repeat counts, not a new line")
	check_equal(Captions.line(shown[-1]), "[Chime: a huddle locks  ×2]", "the repeat moves to the newest line, counted")
	for i in Captions.MOST + 2:
		Captions.add(shown, "Line %d" % i, 1.0)
	check_equal(shown.size(), Captions.MOST, "at most %d lines" % Captions.MOST)
	check_equal(shown[-1]["text"], "Line %d" % (Captions.MOST + 1), "the newest kept")
	Captions.add(shown, "", 1.0)
	check_equal(shown.size(), Captions.MOST, "an empty caption adds nothing")
	check_equal(Captions.expire(shown, 1.0 + Captions.LIFE - 0.01).size(), Captions.MOST, "still up just before LIFE")
	check(Captions.expire(shown, 1.0 + Captions.LIFE).is_empty(), "gone after LIFE")


func test_an_edge_cue_points_at_what_is_off_the_view() -> void:
	var window := Rect2(0, 0, 1280, 720)
	check(Captions.edge_marker(Vector2(600, 300), window).is_empty(), "nothing for a point in view")
	var right := Captions.edge_marker(Vector2(3000, 360), window)
	check_near(right[0], Vector2(1280 - Captions.EDGE_INSET, 360), "at the right edge, level with it")
	check_near(right[1], Vector2.RIGHT, "pointing right")
	var corner := Captions.edge_marker(Vector2(-2000, -2000), window)
	var inside := window.grow(-Captions.EDGE_INSET)
	check(inside.grow(0.01).has_point(corner[0]), "inside the inset: %s" % corner[0])
	check(corner[1].x < 0.0 and corner[1].y < 0.0, "pointing up and left")
	var above := Captions.edge_marker(Vector2(640, -10), window)
	check_near(above[0], Vector2(640, Captions.EDGE_INSET), "just above: on the top edge")


func test_the_share_card_shows_the_run() -> void:
	var run := Run.new(4242, "expedition", "daily")
	run.stage = 7
	run.score = 12340
	run.upgrades = {"quick_build": 2, "crossbeam": 1}
	var card := ShareCard.content(run, false)
	check_equal(card["headline"], "Out of mittens", "a loss")
	check_equal(card["score"], "12,340", "the score, in thousands")
	check_equal(card["stage"], "Reached Stage 7 of %d" % run.stage_count(), "the stage reached")
	check(card["tags"].has("Daily floe") and card["tags"].has(run.difficulty_label()), "the mode and difficulty: %s" % [card["tags"]])
	check_equal(card["seed"], "Seed 4242", "the seed, to play the same floes")
	var ids: Array = card["upgrades"].map(func(u: Dictionary) -> String: return u["id"])
	check_equal(ids, ["quick_build", "crossbeam"], "a tile per upgrade held, in the catalogue's order")
	check_equal(card["upgrades"][0]["stacks"], 2, "with its stacks")
	check_equal(ShareCard.content(run, true)["headline"], "Victory", "a win")
	run.stage = run.stage_count() + 2
	check_equal(ShareCard.content(run, true)["stage"], "Won  ·  reached Endless 2", "Endless stages by their own count")


func test_upgrade_marks_and_card_files() -> void:
	check_equal(ShareCard.mark("Sharper Shovels"), "SS", "two words: their first letters")
	check_equal(ShareCard.mark("Blizzard"), "Bl", "one word: its first two letters")
	check_equal(ShareCard.mark("Snow-Cross"), "SC", "a hyphen splits words")
	for upgrade in Upgrades.ALL:
		var upgrade_mark := ShareCard.mark(upgrade["name"])
		check(upgrade_mark.length() == 2, "%s has a two-letter mark: %s" % [upgrade["name"], upgrade_mark])
	var run := Run.new(77)
	run.score = 5000
	var name := ShareCard.file_name(run)
	check_equal(name, "iced-in-seed-77-score-5000.png", "named by seed and score")
	check(name.is_valid_filename(), "a safe file name")


# --- Replays and ghosts -----------------------------------------------------------------------------

## Plays a run's current stage with a bot, recording it into `replay`; returns the board.
func _record_stage(run: Run, replay: Replay, tier: String, seed_value: int) -> Board:
	replay.begin_stage(run)
	var board := run.start_stage()
	Replay.record(board)
	var bot := Bot.new(tier, seed_value)
	bot.begin(board)
	while board.state == Board.State.PLAYING and board.time < 240.0:
		board.step()
		for event in board.take_events():
			run.handle_event(event)
			replay.note_event(event, board)
		bot.update()
	replay.end_stage(board)
	return board


## Plays a replay's stage back into a board built again from its start; returns [run, board].
func _play_back(replay: Replay, index: int) -> Array:
	var built := replay.build_stage(index)
	var run: Run = built[0]
	var board: Board = built[1]
	var player := Replay.Player.new(replay.stages[index]["inputs"])
	while board.steps < int(replay.stages[index]["steps"]):
		player.feed(board)
		board.step()
		for event in board.take_events():
			run.handle_event(event)
	return [run, board]


func test_a_replay_plays_each_stage_again_exactly() -> void:
	# Stage 5 has a shy penguin (the pointer steers it), 8 the leopard seal, 10 cracks; actives too.
	for case in [[5, "average", 11], [8, "expert", 12], [10, "expert", 13], [3, "novice", 14]]:
		var run := Run.new(case[2] * 101)
		run.stage = case[0]
		run.upgrades = {"freeze": 1, "quick_build": 1}
		var replay := Replay.for_run(run)
		var played := _record_stage(run, replay, case[1], case[2])
		var label := "stage %d" % case[0]
		check(not replay.stages[0]["inputs"].is_empty(), "%s: inputs were logged" % label)
		var back := _play_back(replay, 0)
		var board: Board = back[1]
		check_equal(board.state, played.state, label + ": same ending")
		check_equal(board.time, played.time, label + ": same time")
		check_equal(board.lives, played.lives, label + ": same mittens")
		check_equal(board.walls_started, played.walls_started, label + ": same walls")
		check_equal((back[0] as Run).score, run.score, label + ": same score")
		check_equal(board.grid.open_count(), played.grid.open_count(), label + ": same snow")
		for i in mini(board.balls.size(), played.balls.size()):
			check_equal(board.balls[i].position, played.balls[i].position, label + ": creature %d in the same place" % i)


func test_the_pointer_is_logged_only_while_a_shy_penguin_heeds_it() -> void:
	var run := Run.new(3)
	run.stage = 1
	var board := run.start_stage()
	Replay.record(board)
	for i in 10:
		board.cursor = Vector2(i, i)
		board.step()
	check(board.inputs.is_empty(), "no shy penguin on stage 1: the pointer isn't logged")
	run.stage = 5
	board = run.start_stage()
	Replay.record(board)
	board.cursor = Vector2(4, 4)
	board.step()
	board.step()
	board.cursor = Vector2(5, 4)
	board.step()
	check_equal(board.inputs, [["cursor", 0, 4.0, 4.0], ["cursor", 2, 5.0, 4.0]], "logged on stage 5, once a move")


func test_a_replay_keeps_through_a_file() -> void:
	var run := Run.new(909, "normal", "daily")
	run.stage = 2
	var replay := Replay.for_run(run)
	_record_stage(run, replay, "average", 4)
	replay.finish(run, false)
	var path := "user://test_replay.bin"
	check(replay.store(path), "written")
	var back := Replay.load_from(path)
	DirAccess.remove_absolute(path)
	check(back != null, "read back")
	check_equal(back.to_dict(), replay.to_dict(), "every number to the last bit")
	check(Replay.from_dict({"version": Replay.VERSION + 1, "stages": []}) == null, "another version is dropped")
	check(Replay.from_dict("junk") == null, "and junk")
	check(Replay.load_from("user://no_such_replay.bin") == null, "and a missing file")


func test_a_ghost_shows_the_walls_set_so_far_on_the_same_floe() -> void:
	var run := Run.new(515, "normal", "daily")
	run.stage = 2
	var replay := Replay.for_run(run)
	var board := _record_stage(run, replay, "expert", 6)
	var walls: Array = replay.stages[0]["walls"]
	check(not walls.is_empty(), "the halves that set are kept")
	var halfway := int(walls[walls.size() / 2][0])
	var early := replay.ghost_walls(2, run.route, halfway)
	check(early.size() > 0 and early.size() < walls.size() or walls.size() == 1, "by halfway, only the walls set by then")
	check_equal(replay.ghost_walls(2, run.route, board.steps).size(), walls.size(), "by the end, all of them")
	check(replay.ghost_walls(3, run.route, board.steps).is_empty(), "nothing on another stage")
	check(replay.ghost_walls(2, 1 - run.route, board.steps).is_empty(), "nor on the other route's floe")
	check(replay.is_ghost_for(Run.today()), "today's Daily Floe")
	check(not replay.is_ghost_for("2000-01-01"), "not another day's")


# --- Touch ----------------------------------------------------------------------------------------

func _types(actions: Array) -> Array:
	return actions.map(func(a: Dictionary) -> String: return a["type"])


func test_a_finger_that_lifts_where_it_landed_is_a_tap() -> void:
	var g := Gestures.new()
	check(g.touch(0, Vector2(100, 100), true, 0.0).is_empty(), "nothing yet as it lands")
	check(g.pressing(), "pressing: the wall's preview follows it")
	check(g.drag(0, Vector2(106, 104), 0.05).is_empty(), "a wobble inside the slop is still a press")
	var lifted := g.touch(0, Vector2(106, 104), false, 0.2)
	check_equal(_types(lifted), ["tap"], "a tap")
	check_equal(lifted[0]["at"], Vector2(106, 104), "where it lifted")
	check_equal(g.mode, "", "and nothing left down")


func test_a_held_finger_is_a_long_press_only_when_on() -> void:
	var g := Gestures.new()
	g.touch(0, Vector2(50, 60), true, 0.0)
	check(g.update(Gestures.LONG_PRESS + 0.1).is_empty(), "without Snow Cross, holding does nothing")
	check_equal(_types(g.touch(0, Vector2(50, 60), false, 1.0)), ["tap"], "and lifting is still a tap")
	g.long_press_on = true
	g.touch(0, Vector2(50, 60), true, 2.0)
	check(g.update(2.0 + Gestures.LONG_PRESS * 0.5).is_empty(), "not halfway")
	check_near(g.press_progress(2.0 + Gestures.LONG_PRESS * 0.5), 0.5, "the ring is half closed", 0.01)
	var held := g.update(2.0 + Gestures.LONG_PRESS)
	check_equal(_types(held), ["long_press"], "held long enough: a long press")
	check(g.update(3.0).is_empty(), "once")
	check(g.touch(0, Vector2(50, 60), false, 3.1).is_empty(), "and lifting after it digs nothing more")


func test_a_finger_that_moves_drags_the_view_and_never_taps() -> void:
	var g := Gestures.new()
	g.touch(0, Vector2(100, 100), true, 0.0)
	var moved := g.drag(0, Vector2(130, 100), 0.1)
	check_equal(_types(moved), ["pan"], "past the slop it pans")
	check_equal(moved[0]["by"], Vector2(30, 0), "by all of the way from where it landed")
	check_equal(g.drag(0, Vector2(130, 90), 0.2)[0]["by"], Vector2(0, -10), "then by each move")
	check(not g.pressing(), "no preview while dragging")
	check(g.touch(0, Vector2(130, 90), false, 0.3).is_empty(), "and lifting digs nothing")


func test_two_fingers_pinch_to_zoom_and_never_tap() -> void:
	var g := Gestures.new()
	g.touch(0, Vector2(100, 100), true, 0.0)
	g.touch(1, Vector2(200, 100), true, 0.05)
	check_equal(g.mode, "pinch", "a second finger: a pinch")
	var spread := g.drag(1, Vector2(300, 100), 0.1)
	var zoom: Array = spread.filter(func(a: Dictionary) -> bool: return a["type"] == "zoom")
	check_equal(zoom.size(), 1, "spreading zooms")
	check_near(zoom[0]["factor"], 2.0, "by how far the fingers spread")
	check_equal(zoom[0]["at"], Vector2(200, 100), "about their middle")
	check(g.touch(1, Vector2(300, 100), false, 0.2).is_empty(), "one lifting is no tap")
	check_equal(g.mode, "pan", "the other carries on dragging")
	check_equal(_types(g.drag(0, Vector2(110, 100), 0.3)), ["pan"], "and drags the view")
	check(g.touch(0, Vector2(110, 100), false, 0.4).is_empty(), "nor is the last one lifting")
	check_equal(g.mode, "", "all up")


func test_a_cancelled_touch_leaves_no_finger_down() -> void:
	var g := Gestures.new()
	g.long_press_on = true
	g.touch(0, Vector2(10, 10), true, 0.0)
	g.touch(1, Vector2(40, 10), true, 0.0)
	g.cancel()
	check_equal(g.fingers(), 0, "every finger gone")
	check(g.update(5.0).is_empty(), "no long press from a finger that's gone")
	check(g.touch(0, Vector2(10, 10), false, 5.0).is_empty(), "and its late end does nothing")
	g.touch(3, Vector2(10, 10), true, 6.0)
	check_equal(_types(g.touch(3, Vector2(10, 10), false, 6.1)), ["tap"], "the next finger taps as usual")


func test_a_third_finger_is_ignored() -> void:
	var g := Gestures.new()
	g.touch(0, Vector2(0, 0), true, 0.0)
	g.touch(1, Vector2(100, 0), true, 0.0)
	g.touch(2, Vector2(50, 50), true, 0.0)
	check_equal(g.fingers(), 2, "two at most")
	check(g.drag(2, Vector2(80, 80), 0.1).is_empty(), "the third moves nothing")


func test_touch_tips_say_tap() -> void:
	var tutorial := Tutorial.new(1)
	check(tutorial.text(false).begins_with("Click"), "with a mouse: click")
	check(tutorial.text(true).begins_with("Tap"), "with touch: tap")
	tutorial.on_event("wall_started")
	check(tutorial.text(true).contains("Turn button"), "the Turn button turns")
	check(tutorial.text(false).contains("Space"), "Space turns")
