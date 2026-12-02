extends Node3D
## Every variant of the board's decor (igloos, flags, pines, polar bears, boulders), in rows on a
## slab of captured snow, seen through the game's camera angle and lights, close up and at the
## board's fitted zoom. Saves decor.png, decor_wind.png (the flags and bears a moment later),
## decor_far.png and close-ups to --out (default user://decor), then quits.
##   dev -Godot --path . res://scenes/dev/decor.tscn -- --out=C:/some/folder

## The rows, back to front: [kind, variant] for each.
const ROWS := [
	[[Decor.Kind.IGLOO, 0], [Decor.Kind.IGLOO, 1], [Decor.Kind.IGLOO, 2], [Decor.Kind.FLAG, 0], [Decor.Kind.FLAG, 1]],
	[[Decor.Kind.PINES, 0], [Decor.Kind.PINES, 1], [Decor.Kind.PINES, 2], [Decor.Kind.ROCKS, 0], [Decor.Kind.ROCKS, 1]],
	[[Decor.Kind.BEAR, 0], [Decor.Kind.BEAR, 1], [Decor.Kind.BEAR, 2]],
]
const SPACING := 3.2
## Between rows, front to back.
const ROW_SPACING := 4.4
## Fixed turns for the preview (as Decor.for_cell picks them from a cell): 0 shows a bear
## facing right, 32 facing left.
const BEAR_TURNS := [0, 32, 0]

var _out := "user://decor"
var _camera: Camera3D
## Name to decor, for the close-ups.
var _named := {}


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = arg.trim_prefix("--out=")
	DirAccess.make_dir_recursive_absolute(_out)
	var iso := IsoProjection.new()
	_camera = Camera3D.new()
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_camera.keep_aspect = Camera3D.KEEP_WIDTH
	_camera.far = 200.0
	_camera.basis = iso.basis
	add_child(_camera)
	var light := DirectionalLight3D.new()
	light.basis = Basis.looking_at(Vector3(-0.5, -1.0, 0.35).normalized())
	light.light_energy = 1.1
	add_child(light)
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Palette.c("background")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.7, 0.75, 0.9)
	environment.ambient_light_energy = 0.45
	var world := WorldEnvironment.new()
	world.environment = environment
	add_child(world)

	# A slab of snow like the board's filled cells, under the rows (which run across the screen).
	var across := Vector3(1.0, 0.0, -1.0).normalized()
	var toward := Vector3(1.0, 0.0, 1.0).normalized()
	var slab := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(5 * SPACING + 2.0, IsoProjection.BLOCK_HEIGHT, ROWS.size() * ROW_SPACING + 2.0)
	slab.mesh = box
	var material := StandardMaterial3D.new()
	material.albedo_color = Palette.c("filled")
	slab.material_override = material
	slab.basis = Basis(Vector3.UP, PI * 0.25)
	slab.position = Vector3(0.0, -IsoProjection.BLOCK_HEIGHT * 0.5, 0.0)
	add_child(slab)
	for r in ROWS.size():
		var row: Array = ROWS[r]
		for i in row.size():
			var item: Array = row[i]
			var kind: Decor.Kind = item[0]
			var variant: int = item[1]
			var decor := Decor.make(kind, variant, BEAR_TURNS[variant] if kind == Decor.Kind.BEAR else 0)
			decor.position = across * (i - (row.size() - 1) * 0.5) * SPACING + toward * (r - (ROWS.size() - 1) * 0.5) * ROW_SPACING
			add_child(decor)
			decor.animate(0.0, true)
			var name_ := "%s %d" % [Decor.Kind.find_key(kind).to_lower(), variant]
			_named[name_] = decor
			print("%s at %s" % [name_, decor.position])
	_capture.call_deferred()


func _capture() -> void:
	var wide := 5 * SPACING * 1.1
	# [file, camera size, wind time, what to look at (or null for the middle)]
	var shots := [["decor.png", wide, 0.3, null], ["decor_wind.png", wide, 2.4, null], ["decor_far.png", 48.0, 0.3, null],
		["decor_close.png", 4.2, 0.3, "igloo 2"], ["decor_close_bear.png", 4.2, 0.3, "bear 1"],
		["decor_close_bear_lying.png", 4.2, 0.3, "bear 2"], ["decor_close_pines.png", 4.2, 0.3, "pines 2"],
		["decor_close_rocks.png", 4.2, 0.3, "rocks 1"]]
	for shot in shots:
		_camera.size = shot[1]
		var look := Vector3(0.0, 0.4, 0.0)
		if shot[3] != null:
			var decor: Decor = _named[shot[3]]
			look = decor.position + Vector3(0.0, 0.5, 0.0)
		_camera.position = look + _camera.basis.z * 50.0
		Decor.set_wind(shot[2])
		for decor: Decor in _named.values():
			decor.animate(shot[2], shot[2] < 1.0)
		for i in 3:
			await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(_out.path_join(shot[0]))
		print("saved ", shot[0])
	get_tree().quit()
