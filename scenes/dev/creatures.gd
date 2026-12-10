extends Node3D
## A turntable of the board's 3D creatures: each kind in a row, facing eight headings, seen
## through the game's camera angle and lights. Saves creatures.png (and a few animation frames)
## to --out (default user://creatures), then quits.
##   dev -Godot --path . res://scenes/dev/creatures.tscn -- --out=C:/some/folder

const KINDS := [Ball.Kind.BASIC, Ball.Kind.SWIFT, Ball.Kind.BIG, Ball.Kind.SPLITTER, Ball.Kind.DRIFTER,
	Ball.Kind.SKATER, Ball.Kind.SHY, Ball.Kind.CHICK, Ball.Kind.PAIR, Ball.Kind.HOPPER, Ball.Kind.EGG,
	Ball.Kind.EMPEROR, Ball.Kind.SEAL, Ball.Kind.KRILL]
const HEADINGS := 8
const SPACING := 3.6

var _out := "user://creatures"
var _creatures: Array[Creature] = []


func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out = arg.trim_prefix("--out=")
	DirAccess.make_dir_recursive_absolute(_out)
	var iso := IsoProjection.new()
	var camera := Camera3D.new()
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	camera.keep_aspect = Camera3D.KEEP_WIDTH
	camera.size = HEADINGS * SPACING * 1.45
	var centre := Vector3((HEADINGS - 1) * SPACING * 0.5, 0.5, (KINDS.size() - 1) * SPACING * 0.5)
	camera.transform = Transform3D(iso.basis, centre + iso.basis.z * 50.0)
	camera.far = 200.0
	add_child(camera)
	var light := DirectionalLight3D.new()
	light.basis = Basis.looking_at(Vector3(-0.5, -1.0, 0.35).normalized())
	light.light_energy = 1.1
	add_child(light)
	var environment := Environment.new()
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Palette.c("open")
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.7, 0.75, 0.9)
	environment.ambient_light_energy = 0.45
	var world := WorldEnvironment.new()
	world.environment = environment
	add_child(world)
	# Rows of kinds along z, headings along x (rows run diagonally on screen, as on the board).
	for row in KINDS.size():
		for column in HEADINGS:
			var creature := Creature.of_kind(KINDS[row], column * 0.9)
			add_child(creature)
			creature.position = Vector3(column * SPACING, 0.0, row * SPACING)
			creature.scale = Vector3.ONE * 1.3
			var a := TAU * column / HEADINGS
			creature.face(Vector2(cos(a), sin(a)), 0.0, true)
			creature.set_tint(Color.WHITE)
			_creatures.append(creature)
	_capture.call_deferred()


func _capture() -> void:
	for frame in 4:
		for creature in _creatures:
			creature.animate(frame * 0.07, 0.07, 10.0 / 0.35, false)
		await RenderingServer.frame_post_draw
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var name := "creatures.png" if frame == 0 else "creatures_%d.png" % frame
		get_viewport().get_texture().get_image().save_png(_out.path_join(name))
		print("saved ", name)
	get_tree().quit()
