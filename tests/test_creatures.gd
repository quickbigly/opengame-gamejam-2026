extends TestSuite
## Phase 2 creatures: their habits, how walls treat them and that the bot's copies keep them.


func _board() -> Board:
	return Board.new(0.2, 3, Grid.new())


func _steps(board: Board, seconds: float) -> void:
	for i in int(seconds / Board.STEP):
		board.step()


func test_every_kind_has_a_name_label_and_text() -> void:
	var count := Ball.Kind.size()
	check_equal(Ball.KIND_NAMES.size(), count, "names")
	check_equal(Ball.KIND_LABELS.size(), count, "labels")
	check_equal(Ball.KIND_TEXT.size(), count, "intro text")


func test_copy_keeps_the_new_state() -> void:
	var ball := Ball.of_kind(Ball.Kind.HOPPER, Vector2(5, 5), Vector2(1, 1))
	ball.netted = true
	ball.pair_id = 4
	ball.drowsy = true
	ball.hop_wait = 1.5
	ball.awake = true
	var twin := ball.copy()
	check(twin.netted and twin.drowsy and twin.awake, "flags copied")
	check_equal(twin.pair_id, 4, "pair id")
	check_near(twin.hop_wait, 1.5, "hop wait")


func test_skater_speeds_up_on_each_bounce_and_eases_back() -> void:
	var board := _board()
	var skater := Ball.of_kind(Ball.Kind.SKATER, Vector2(2.5, 16.5), Vector2(-1, 0.2))
	board.add_ball(skater)
	_steps(board, 0.3)
	check(skater.pace > 1.05, "faster after hitting the rim (%.2f)" % skater.pace)
	skater.pace = Ball.SKATE_MAX
	skater._bounced()
	check_near(skater.pace, Ball.SKATE_MAX, "capped")
	skater.velocity = Vector2(0.0, 0.0)
	for i in 400:
		skater._habit(board.grid, Board.STEP)
	check_near(skater.pace, 1.0, "eased back within 3 s", 0.01)


func test_shy_penguin_turns_away_from_the_pointer() -> void:
	var board := _board()
	var shy := Ball.of_kind(Ball.Kind.SHY, Vector2(20.5, 16.5), Vector2(1, 1))
	board.add_ball(shy)
	board.cursor = Vector2(23.5, 18.5)
	var away := (shy.position - board.cursor).normalized()
	var before := shy.velocity.normalized().dot(away)
	_steps(board, 0.25)
	check(shy.velocity.normalized().dot((shy.position - board.cursor).normalized()) > before, "turned away")
	var far := Ball.of_kind(Ball.Kind.SHY, Vector2(5.5, 5.5), Vector2(1, 1))
	var heading := far.velocity
	Board.interact([far] as Array[Ball], board.context(), Board.STEP)
	check(far.velocity.is_equal_approx(heading), "out of range: no turn")


func test_chick_bends_toward_a_digging_crew() -> void:
	var board := _board()
	var chick := Ball.of_kind(Ball.Kind.CHICK, Vector2(10.5, 10.5), Vector2(1, -1))
	board.add_ball(chick)
	check(board.start_wall(Vector2i(14, 14), true), "wall")
	var tip := Vector2(14.5, 14.5)
	var before := chick.velocity.normalized().dot((tip - chick.position).normalized())
	Board.interact(board.balls, board.context(), 0.2)
	check(chick.velocity.normalized().dot((tip - chick.position).normalized()) > before, "turned toward the crew")
	check(chick.radius < Ball.DEFAULT_RADIUS, "smaller than a penguin")


func test_emperor_draws_penguins() -> void:
	var board := _board()
	var emperor := Ball.of_kind(Ball.Kind.EMPEROR, Vector2(20.5, 16.5), Vector2(1, 1))
	var penguin := Ball.of_kind(Ball.Kind.BASIC, Vector2(15.5, 16.5), Vector2(-1, 1))
	var puffin := Ball.of_kind(Ball.Kind.SWIFT, Vector2(15.5, 18.5), Vector2(-1, 1))
	board.add_ball(emperor)
	board.add_ball(penguin)
	board.add_ball(puffin)
	var puffin_heading := puffin.velocity
	var before := penguin.velocity.normalized().dot((emperor.position - penguin.position).normalized())
	Board.interact(board.balls, board.context(), 0.5)
	check(penguin.velocity.normalized().dot((emperor.position - penguin.position).normalized()) > before, "penguin drawn")
	check(puffin.velocity.is_equal_approx(puffin_heading), "a puffin isn't a penguin")


func test_pair_spawns_together_and_the_tether_holds() -> void:
	var board := _board()
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	board.spawn_balls(2, rng, Ball.DEFAULT_SPEED, Ball.DEFAULT_RADIUS, [Ball.Kind.PAIR, Ball.Kind.PAIR])
	check_equal(board.balls.size(), 2, "two penguins")
	var a := board.balls[0]
	var b := board.balls[1]
	check(a.pair_id >= 0 and a.pair_id == b.pair_id, "one pair")
	check(a.position.distance_to(b.position) <= 4.5, "spawned side by side")
	var widest := 0.0
	for i in 2400:
		board.step()
		widest = maxf(widest, a.position.distance_to(b.position))
	check(widest < Board.TETHER + 1.0, "never far past the tether (%.2f)" % widest)


func test_a_wall_stops_short_of_the_tether() -> void:
	var board := _board()
	var a := Ball.new(Vector2(20.5, 10.5), Vector2.ZERO)
	var b := Ball.new(Vector2(20.5, 15.5), Vector2.ZERO)
	for ball in [a, b]:
		ball.kind = Ball.Kind.PAIR
		ball.pair_id = 0
		board.add_ball(ball)
	check_equal(board.start_blocker(Vector2i(20, 12)), "tether", "no wall starts on the tether")
	check(board.start_wall(Vector2i(10, 12), false), "a wall beside it")
	var stopped := false
	for i in 600:
		board.step()
		for event in board.take_events():
			if event["type"] == "half_stopped" and event["by"] == "tether":
				stopped = true
	check(stopped, "the half stopped at the tether")
	check(board.grid.is_open(Vector2i(20, 12)), "the tether's cell stays open")
	check(board.grid.is_filled(Vector2i(19, 12)), "the wall set up to it")
	check_equal(board.lives, 3, "no mitten lost")


func test_splitting_a_pair_snaps_the_tether() -> void:
	var board := _board()
	var a := Ball.new(Vector2(10.5, 16.5), Vector2.ZERO)
	var b := Ball.new(Vector2(14.5, 16.5), Vector2.ZERO)
	for ball in [a, b]:
		ball.kind = Ball.Kind.PAIR
		ball.pair_id = 0
		board.add_ball(ball)
	for y in range(1, board.grid.height - 1):
		board.grid.fill(Vector2i(12, y))
	board._capture(0)
	var snapped := false
	for event in board.take_events():
		if event["type"] == "tether_snapped":
			snapped = event["costs_life"]
	check(snapped, "snapped, costing a mitten")
	check_equal(board.lives, 2, "one mitten")
	check(a.pair_id < 0 and b.pair_id < 0 and a.kind == Ball.Kind.BASIC, "two plain penguins now")


func test_rockhopper_hops_a_thin_wall_but_not_a_thick_one() -> void:
	var board := _board()
	for y in range(1, board.grid.height - 1):
		board.grid.fill(Vector2i(20, y))
	var hopper := Ball.of_kind(Ball.Kind.HOPPER, Vector2(18.5, 16.5), Vector2(1, 0.01))
	board.add_ball(hopper)
	var hopped := false
	for i in 120:
		board.step()
		for event in board.take_events():
			if event["type"] == "rock_hop":
				hopped = true
		if hopped:
			break
	check(hopped and hopper.position.x > 21.0, "over the wall (%s)" % hopper.position)
	check(not hopper.overlaps_filled(board.grid, hopper.position), "landed on open ice")
	# Two cells thick: it bounces.
	for y in range(1, board.grid.height - 1):
		board.grid.fill(Vector2i(26, y))
		board.grid.fill(Vector2i(27, y))
	hopper.position = Vector2(24.5, 16.5)
	hopper.velocity = Vector2(10, 0.1)
	hopper.hop_wait = 0.0
	_steps(board, 0.5)
	check(hopper.position.x < 26.0, "stays on its side of a thick wall")


func test_rockhopper_never_hops_the_rim_or_out_of_a_huddle() -> void:
	var board := _board()
	var hopper := Ball.of_kind(Ball.Kind.HOPPER, Vector2(1.6, 16.5), Vector2(-1, 0.01))
	board.add_ball(hopper)
	_steps(board, 0.5)
	check(hopper.hops == 0, "the rim is too much")
	hopper.locked = true
	hopper.hop_wait = 0.0
	check(not hopper._try_hop(board.grid, Vector2i.LEFT), "huddled ones stay put")


func test_egg_never_moves_and_stops_a_wall() -> void:
	var board := _board()
	var egg := Ball.of_kind(Ball.Kind.EGG, Vector2(20.5, 16.5), Vector2(1, 1))
	board.add_ball(egg)
	var spot := egg.position
	check(board.start_wall(Vector2i(10, 16), false), "wall toward the egg")
	var stopped := false
	for i in 600:
		board.step()
		for event in board.take_events():
			if event["type"] == "half_stopped" and event["by"] == "egg":
				stopped = true
	check(stopped, "stopped at the egg")
	check(egg.position == spot, "the egg stayed put")
	check_equal(board.lives, 3, "no mitten lost")
	check(board.grid.is_filled(Vector2i(19, 16)) and board.grid.is_open(Vector2i(20, 16)), "set up to the egg")


func test_seal_sleeps_until_a_wall_sets_near_it() -> void:
	var board := _board()
	var seal := Ball.of_kind(Ball.Kind.SEAL, Vector2(20.5, 16.5), Vector2(1, 1))
	board.add_ball(seal)
	var spot := seal.position
	_steps(board, 1.0)
	check(seal.position == spot, "asleep")
	check(board.start_wall(Vector2i(23, 5), true), "a wall 2 cells off")
	var woke := false
	for i in 400:
		board.step()
		for event in board.take_events():
			if event["type"] == "seal_woke":
				woke = true
	check(woke, "woke")
	check(seal.position != spot, "charged")
	check(not seal.awake, "dozed off again after bumping into something")
	check_near(seal.weight, Ball.SEAL_WEIGHT, "counts as 1.5")


func test_krill_swarm_is_eight_quarter_penguins() -> void:
	var board := _board()
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	board.spawn_balls(2, rng, Ball.DEFAULT_SPEED, Ball.DEFAULT_RADIUS, [Ball.Kind.KRILL])
	check_equal(board.balls.size(), Ball.KRILL_COUNT + 1, "a swarm and a penguin")
	var weight := 0.0
	for ball in board.balls:
		if ball.kind == Ball.Kind.KRILL:
			weight += ball.weight
	check_near(weight, Ball.KRILL_COUNT * Ball.KRILL_WEIGHT, "two penguins' worth")
	_steps(board, 1.0)
	var a := board.balls[0].position
	var b := board.balls[4].position
	check(a.distance_to(b) > 3.0, "they spread out")


func test_stage_table_brings_in_every_new_kind() -> void:
	var seen := {}
	for stage in range(1, StageTable.count() + 13):
		for kind in StageTable.stage(stage)["kinds"]:
			seen[kind] = true
	for kind in [Ball.Kind.SKATER, Ball.Kind.SHY, Ball.Kind.CHICK, Ball.Kind.PAIR, Ball.Kind.HOPPER,
			Ball.Kind.EGG, Ball.Kind.EMPEROR, Ball.Kind.SEAL, Ball.Kind.KRILL]:
		check(seen.has(kind), "%s appears by Endless 12" % Ball.KIND_NAMES[kind])


func test_every_kind_has_art_and_a_voice() -> void:
	for kind in Ball.Kind.size():
		var art: Array = Sprites.for_kind(kind)
		check(Sprites.ART.has(art[0]), "%s has HUD art" % Ball.KIND_NAMES[kind])
		if kind >= Ball.Kind.SKATER:
			check(Audio.SOUNDS.has("voice_" + Ball.KIND_NAMES[kind].to_lower()), "%s has a voice" % Ball.KIND_NAMES[kind])


func test_a_lone_small_creature_gets_a_penguins_room() -> void:
	var board := _board()
	var krill := Ball.of_kind(Ball.Kind.KRILL, Vector2(10.5, 10.5), Vector2(1, 1))
	board.add_ball(krill)
	board.add_ball(Ball.of_kind(Ball.Kind.BIG, Vector2(40.5, 20.5), Vector2(1, 1)))
	for y in range(1, board.grid.height - 1):
		board.grid.fill(Vector2i(24, y))  # one each side
	board._update_pens()
	for pen in board.pens:
		if pen.balls.has(krill):
			check_near(pen.limit, board.pen_limit_cells(), "a krill alone gets one penguin's room")
	check_near(Board.room_weight(1.5), 1.5, "a walrus keeps its own")


## The pack ice bakes its riders from the arrays Creature.Builder keeps (Sea.Kept), never reading
## a mesh back from the GPU; the bake matches one made from the meshes themselves.
func test_a_bake_from_kept_arrays_matches_the_meshes() -> void:
	var root := Node3D.new()
	var penguin := Creature.of_kind(Ball.Kind.BASIC, 1.3)
	penguin.animate(0.0, 0.0, 0.0, true)
	penguin.position = Vector3(0.4, 0.2, -0.3)
	penguin.rotation.y = 0.7
	penguin.scale = Vector3.ONE * 0.24
	root.add_child(penguin)
	var reference := SurfaceTool.new()
	var stack: Array = [[root, Transform3D.IDENTITY]]
	var parts := 0
	while not stack.is_empty():
		var top: Array = stack.pop_back()
		for child in (top[0] as Node).get_children():
			var part := child as Node3D
			if part == null or not part.visible:
				continue
			var at: Transform3D = top[1] * part.transform
			var instance := part as MeshInstance3D
			if instance and instance.mesh:
				check(instance.mesh.has_meta(&"arrays"), "%s keeps its arrays" % instance.name)
				reference.append_from(instance.mesh, 0, at)
				parts += 1
			stack.append([part, at])
	check(parts > 1, "a penguin has parts to bake")
	var want := reference.commit().surface_get_arrays(0)
	var got := Sea._baked(root).surface_get_arrays(0)
	check_equal((got[Mesh.ARRAY_VERTEX] as PackedVector3Array).size(), (want[Mesh.ARRAY_VERTEX] as PackedVector3Array).size(), "as many vertices")
	check_equal(got[Mesh.ARRAY_VERTEX], want[Mesh.ARRAY_VERTEX], "in the same places")
	# The GPU copy keeps normals packed (octahedral), so they come back a little off; the kept
	# ones are exact.
	var worst := 0.0
	var got_normals: PackedVector3Array = got[Mesh.ARRAY_NORMAL]
	var want_normals: PackedVector3Array = want[Mesh.ARRAY_NORMAL]
	check_equal(got_normals.size(), want_normals.size(), "a normal each")
	for i in mini(got_normals.size(), want_normals.size()):
		worst = maxf(worst, got_normals[i].distance_to(want_normals[i]))
	check(worst < 0.01, "facing the same ways (worst %.4f apart)" % worst)
	check_equal(got[Mesh.ARRAY_COLOR], want[Mesh.ARRAY_COLOR], "the same colours")
	check_equal(got[Mesh.ARRAY_INDEX], want[Mesh.ARRAY_INDEX], "the same triangles")
	root.free()
