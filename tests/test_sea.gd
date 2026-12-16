extends TestSuite
## The sea around the floe (scenes/game/sea.gd): scenery that must stay off the board.


func test_the_pack_ice_is_the_same_every_time() -> void:
	var a := Sea.layout()
	var b := Sea.layout()
	check(a.size() > 20, "there is pack ice (%d floes)" % a.size())
	check_equal(a.size(), b.size(), "same number of floes")
	for i in mini(a.size(), b.size()):
		check(a[i]["at"] == b[i]["at"] and a[i]["radius"] == b[i]["radius"], "floe %d is in the same place" % i)


## The layout checks crowding by bucket; it places every floe where checking them all would.
func test_the_bucketed_layout_matches_checking_every_floe() -> void:
	check(Sea.reach(Sea.FLOE_RADIUS.y) * 2.0 + 5.0 < Sea.LAYOUT_BUCKET, "a bucket is wider than any crowding")
	var rng := RandomNumberGenerator.new()
	rng.seed = Sea.LAYOUT_SEED
	var target := int((Sea.SPREAD.get_area() - Sea.FLOE.x * Sea.FLOE.y) / Sea.SEA_PER_FLOE)
	var want: Array[Vector2] = []
	var radii: Array[float] = []
	for i in Sea.FLOE_TRIES:
		if want.size() >= target:
			break
		var radius := lerpf(Sea.FLOE_RADIUS.x, Sea.FLOE_RADIUS.y, pow(rng.randf(), 1.8))
		var at := Vector2(rng.randf_range(Sea.SPREAD.position.x, Sea.SPREAD.end.x), rng.randf_range(Sea.SPREAD.position.y, Sea.SPREAD.end.y))
		if Sea.clear_of_floe(at) < Sea.reach(radius) + Sea.MARGIN:
			continue
		var gap := rng.randf_range(1.0, 5.0)
		var crowded := false
		for j in want.size():
			if want[j].distance_to(at) < Sea.reach(radius) + Sea.reach(radii[j]) + gap:
				crowded = true
				break
		if crowded:
			continue
		rng.randf()  # the riders' roll
		want.append(at)
		radii.append(radius)
		rng.randi()  # the shape
		for k in 4:  # yaw, phase and speed (two)
			rng.randf()
	var got := Sea.layout()
	check_equal(got.size(), want.size(), "as many floes")
	for i in mini(got.size(), want.size()):
		if got[i]["at"] != want[i]:
			check(false, "floe %d is where checking every floe puts it" % i)
			break


func test_pack_ice_keeps_clear_of_the_floe_and_itself() -> void:
	var floes := Sea.layout()
	for i in floes.size():
		var at: Vector2 = floes[i]["at"]
		var reach := Sea.reach(floes[i]["radius"])
		check(Sea.clear_of_floe(at) >= reach + Sea.MARGIN, "floe %d at %s drifts clear of the board" % [i, at])
		for j in range(i + 1, floes.size()):
			var other: Vector2 = floes[j]["at"]
			check(at.distance_to(other) >= reach + Sea.reach(floes[j]["radius"]), "floes %d and %d never touch" % [i, j])


func test_some_floes_carry_seals_and_penguins() -> void:
	var riders := {}
	for floe in Sea.layout():
		riders[floe["riders"]] = true
	check(riders.has("seals"), "some floes have seals")
	check(riders.has("penguins"), "some floes have penguins")


func test_reduced_motion_holds_the_sea_still() -> void:
	var sea := Sea.new()
	sea._ready()
	sea.sync(3.0, true, Vector3(24, 0, 16))
	var before: Array[Vector3] = []
	for floe in sea._floes:
		before.append((floe["node"] as Node3D).position)
	sea.sync(40.0, true, Vector3(24, 0, 16))
	var moved := 0
	for i in sea._floes.size():
		if (sea._floes[i]["node"] as Node3D).position != before[i]:
			moved += 1
	check_equal(moved, 0, "floes that moved under reduced motion")
	for flock: Array in sea._gulls:
		for gull: Dictionary in flock:
			check(not (gull["body"] as Node3D).visible, "no gulls fly under reduced motion")
	check(not sea._snow.visible, "no snow falls under reduced motion")
	sea.sync(40.0, false, Vector3(24, 0, 16))
	check(sea._snow.visible, "snow falls otherwise")
	sea.free()


func test_the_shore_follows_the_floe() -> void:
	var grid := Grid.new(Grid.DEFAULT_WIDTH, Grid.DEFAULT_HEIGHT, FloeShape.DIAMOND)
	var image := Sea.shore_texture(grid).get_image()
	var m := Sea.SHORE_MARGIN
	check(image.get_pixel(m + 24, m + 16).r < 0.0, "the middle of the floe is on it")
	check(image.get_pixel(m + 1, m + 1).r > 3.0, "the diamond's corner is out in the water")
	check(image.get_pixel(0, 0).r > 40.0, "the edge of the field is far out")
	var square := Sea.shore_texture(Grid.new()).get_image()
	check_near(square.get_pixel(m - 3, m + 16).r, 2.5, "three cells off the rectangle's left edge", 0.01)
	check(Sea.shore_texture(grid) == Sea.shore_texture(Grid.new(48, 32, FloeShape.DIAMOND)), "made once per shape")


func test_the_flank_follows_the_floe() -> void:
	var sea := Sea.new()
	sea._ready()
	sea.set_floe(null)
	var full := sea._flank.multimesh.instance_count
	check_equal(full, 48 * 32, "the rectangle: a box per cell")
	var grid := Grid.new(Grid.DEFAULT_WIDTH, Grid.DEFAULT_HEIGHT, FloeShape.ISLE)
	sea.set_floe(grid)
	check(sea._flank.multimesh.instance_count < full, "the isle: none under the water")
	check(not sea.on_floe(Vector2(0.5, 0.5)), "a corner of the isle's field is water")
	check(sea.on_floe(Vector2(24, 16)), "its middle is ice")
	# The buffer, box by box (the headless renderer keeps none to read back).
	var buffer := Sea.flank_buffer(grid)
	check_equal(buffer.size(), sea._flank.multimesh.instance_count * 12, "twelve floats a box")
	var middle := -1
	for i in buffer.size() / 12:
		if buffer[i * 12 + 3] == 24.5 and buffer[i * 12 + 11] == 16.5:
			middle = i
	check(middle >= 0, "a box under the middle cell")
	if middle >= 0:
		var t := Transform3D(Basis.from_scale(Vector3(1.0, 1.012, 1.0)), Vector3(24.5, -0.504, 16.5))
		var want := PackedFloat32Array([t.basis.x.x, t.basis.y.x, t.basis.z.x, t.origin.x, t.basis.x.y, t.basis.y.y, t.basis.z.y, t.origin.y,
			t.basis.x.z, t.basis.y.z, t.basis.z.z, t.origin.z])
		check_equal(buffer.slice(middle * 12, middle * 12 + 12), want, "from just above the floor down into the water, rows as MultiMesh.buffer has them")
	sea.free()
