extends TestSuite
## Phase 6 presentation rules: the day arc and its contrast, weather, creature voices and the
## music's tension.


## Puts the palette back (static state shared by every suite): call at the end of each test.
func _reset() -> void:
	Palette.set_day(Palette.DAY)
	Palette.biome = ""
	Palette.colorblind = false


func test_the_day_runs_from_dawn_to_the_aurora() -> void:
	var run := Run.new(5, "normal")
	run.stage = 1
	check_near(run.day_time(), 0.0, "dawn on stage 1")
	run.stage = run.stage_count()
	check_near(run.day_time(), 1.0, "the aurora's night on the last stage")
	var middle := run.stage_count() / 2
	run.stage = middle
	check(run.day_time() > 0.0 and run.day_time() < 1.0, "between on stage %d" % middle)
	run.stage = run.stage_count() + 3
	check_near(run.day_time(), 1.0, "night through Endless")
	var puzzle := Run.for_layout(Puzzles.layout(0), 0)
	check_near(puzzle.day_time(), Palette.DAY, "a puzzle keeps the plain day")
	_reset()


func test_the_plain_day_is_the_default_look() -> void:
	Palette.set_day(Palette.DAY)
	for key: String in Palette.DAY_ARC[1][1]:
		check_equal(Palette.c(key), Palette.DEFAULT[key], key)
	_reset()


func test_the_arc_blends_between_its_keys_and_biomes_win() -> void:
	Palette.set_day(0.15)
	var dawn: Color = Palette.DAY_ARC[0][1]["sea_near"]
	var day: Color = Palette.DAY_ARC[1][1]["sea_near"]
	check(Palette.c("sea_near").is_equal_approx(dawn.lerp(day, 0.5)), "halfway from dawn to day")
	Palette.biome = "glacier"
	check_equal(Palette.c("sea_near"), Palette.BIOMES["glacier"]["sea_near"], "an Endless biome's own sea")
	Palette.biome = ""
	Palette.set_day(1.0)
	check(Palette.aurora_out(), "the aurora is out on the last stage")
	Palette.set_day(0.6)
	check(not Palette.aurora_out(), "not at dusk")
	_reset()


## The HUD's text over the sea, and the floe against the sea, at every key and between, in both
## palettes.
func test_contrast_holds_through_the_day() -> void:
	for blind in [false, true]:
		Palette.colorblind = blind
		for step in 11:
			Palette.set_day(step / 10.0)
			for sea in ["background", "sea_near", "sea_far"]:
				var ratio := Palette.contrast(Palette.c("text"), Palette.c(sea))
				check(ratio >= 4.5, "text on %s at %.1f (colour-blind %s): %.2f" % [sea, step / 10.0, blind, ratio])
				var dim := Palette.contrast(Palette.c("text_dim"), Palette.c(sea))
				check(dim >= 3.0, "dim text on %s at %.1f (colour-blind %s): %.2f" % [sea, step / 10.0, blind, dim])
			var floe := Palette.contrast(Palette.c("open"), Palette.c("sea_near"))
			check(floe >= 3.0, "the floe against the sea at %.1f: %.2f" % [step / 10.0, floe])
	_reset()


func test_weather_follows_the_stage() -> void:
	var plain := StageTable.weather({}, [])
	check_near(plain["snow"], StageTable.WEATHER_PLAIN["snow"], "a light fall")
	check(not plain["windy"] and plain["haze"] == 0.0, "still and clear")
	var blizzard := StageTable.weather({}, ["blizzard"])
	check(blizzard["windy"] and blizzard["snow"] > plain["snow"], "Blizzard: heavy, blown snow")
	check(StageTable.weather({"wind": true}, [])["windy"], "a windy floe blows the snow")
	var storm := StageTable.weather({"wind": true, "boss": "storm"}, [])
	check(storm["snow"] >= blizzard["snow"], "the Storm snows hardest")
	var midnight := StageTable.weather({}, ["midnight"])
	check(midnight["haze"] > 0.5 and midnight["snow"] < plain["snow"], "Midnight: haze and little snow")
	check(StageTable.weather({"fog": true}, [])["haze"] > 0.5, "a foggy plan is hazy too")
	var thaw := StageTable.weather({"wind": true}, ["thaw"])
	check(thaw["snow"] < 0.1, "Thaw: almost no snow")
	var run := Run.new(5, "normal")
	run.stage = 12
	var finale := StageTable.weather(run.plan(), run.mutators())
	check(finale["windy"] and finale["snow"] == StageTable.WEATHER_STORM_SNOW, "stage 12 is the Storm's weather")


func test_tension_when_a_creature_nears_a_growing_tip() -> void:
	var board := Board.new(0.2)
	var ball := Ball.new(Vector2(30.5, 15.5), Vector2.ZERO)
	board.add_ball(ball)
	check(not board.tension(), "no wall, no tension")
	board.start_wall(Vector2i(10, 15), true)
	board.step()
	check(not board.tension(), "far from the tips")
	var tip := Vector2(board.halves[0].origin) + Vector2(0.5, 0.5) + Vector2(board.halves[0].direction) * board.halves[0].length
	ball.position = tip + Vector2(Board.TENSION_CELLS + ball.radius - 0.05, 0.0)
	check(board.tension(), "just within 3 cells of a tip")
	ball.position = tip + Vector2(Board.TENSION_CELLS + ball.radius + 0.05, 0.0)
	check(not board.tension(), "just past 3 cells")
	ball.position = tip + Vector2(1.0, 0.0)
	ball.locked = true
	check(not board.tension(), "a huddled creature is no worry")


func test_voices_one_per_kind_rarest_two_panned() -> void:
	for kind in Ball.KIND_NAMES.size():
		check(FileAccess.file_exists("res://audio/%s.wav" % Voices.sound_for(kind)), "a voice for %s" % Ball.KIND_NAMES[kind])
		check(Audio.SOUNDS.has(Voices.sound_for(kind)), "Audio knows %s" % Voices.sound_for(kind))
	var balls: Array[Ball] = []
	for kind in [Ball.Kind.BASIC, Ball.Kind.SEAL, Ball.Kind.BASIC, Ball.Kind.SWIFT, Ball.Kind.EGG]:
		var ball := Ball.new(Vector2.ZERO, Vector2.ZERO)
		ball.kind = kind
		balls.append(ball)
	var speaking := Voices.speakers(balls)
	check_equal(speaking.size(), Voices.MAX_AT_ONCE, "two at most")
	check_equal([speaking[0].kind, speaking[1].kind], [Ball.Kind.SEAL, Ball.Kind.EGG], "the rarest two")
	check_near(Voices.pan(0.0, 1280.0), -Voices.PAN_WIDTH, "left edge")
	check_near(Voices.pan(640.0, 1280.0), 0.0, "middle")
	check_near(Voices.pan(1280.0, 1280.0), Voices.PAN_WIDTH, "right edge")


func test_showcase_boards() -> void:
	var title := Showcase.title_board(7)
	check_equal(title.balls.size(), Showcase.TITLE_PENGUINS, "three penguins on the title floe")
	check_equal(title.grid.shape, FloeShape.ISLE, "a small isle")
	check_equal(title.locked_count(), 0, "nothing huddles on the title")
	check_equal(Showcase.title_board(7).balls[0].position, title.balls[0].position, "the same seed, the same floe")
	var colony := Showcase.colony_board(false)
	check_equal(colony.balls.size(), Showcase.COLONY_SIZE, "the whole colony")
	check_equal(colony.locked_count(), colony.balls.size(), "all one huddle")
	check(colony.take_events().is_empty(), "its events are already taken")
	for i in int(15.0 / Board.STEP):
		colony.step()
	for ball in colony.balls:
		check(ball.settled, "%s asleep in the pile" % Ball.KIND_NAMES[ball.kind])
	var gathered := Showcase.colony_board(true)
	for ball in gathered.balls:
		check(ball.settled and ball.position == ball.pile_at, "reduced motion: %s starts in the pile" % Ball.KIND_NAMES[ball.kind])


func test_sea_life_keeps_to_open_water_on_the_clock() -> void:
	var size := Vector2(48, 32)
	var breaches := 0
	var pods := 0
	var cracks := 0
	var t := 0.0
	while t < 600.0:
		var breach := SeaLife.whale(t, size)
		check_equal(breach, SeaLife.whale(t, size), "the same moment, the same whale")
		if not breach.is_empty():
			breaches += 1
			check(Sea.clear_of_floe(breach["at"]) >= SeaLife.NEAR * 0.5, "the whale breaches off the floe")
		for fin in SeaLife.orcas(t, size):
			pods += 1
			var rise: float = fin["rise"]
			check(rise >= 0.0 and rise <= 1.0, "a fin's rise is 0 to 1")
		cracks += SeaLife.sounds(t, t + 0.5, false).size()
		t += 0.5
	check(breaches > 0, "a whale breaches in ten minutes")
	check(pods > 0, "orcas pass in ten minutes")
	check(cracks >= 20 and cracks <= 21, "one far crack each period (%d)" % cracks)
	# The whale's sound comes once a breach, and never while it's held still.
	var heard := 0
	var held := 0
	t = 0.0
	while t < 670.0:
		for due in SeaLife.sounds(t, t + 0.25, true):
			heard += 1 if due["name"] == "whale" else 0
		for due in SeaLife.sounds(t, t + 0.25, false):
			held += 1 if due["name"] == "whale" else 0
		t += 0.25
	check_equal(heard, 10, "a whale sound for each breach")
	check_equal(held, 0, "no whale sound held still")


func test_tension_and_the_stinger_in_audio() -> void:
	for loop_name in Audio.MUSIC_LEVELS:
		if loop_name != "menu":
			check(Audio.TENSION_LEVELS.has(loop_name), "%s has a tension stem" % loop_name)
			check(FileAccess.file_exists("res://audio/music_%s_tension.wav" % loop_name), "%s's stem is made" % loop_name)
	check(Audio.SOUNDS.has("stinger"), "the stinger")
	check(Audio.MUSIC_LEVELS.has(StageTable.BIOMES["pack"]["music"]), "Endless has its own track")
	check(not Audio.PLAYLIST.has("deep_floe"), "Endless's track stays out of the rotation")
