extends TestSuite
## The sea around the floe (scenes/game/sea.gd): scenery that must stay off the board.


func test_the_pack_ice_is_the_same_every_time() -> void:
	var a := Sea.layout()
	var b := Sea.layout()
	check(a.size() > 20, "there is pack ice (%d floes)" % a.size())
	check_equal(a.size(), b.size(), "same number of floes")
	for i in mini(a.size(), b.size()):
		check(a[i]["at"] == b[i]["at"] and a[i]["radius"] == b[i]["radius"], "floe %d is in the same place" % i)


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
