extends Node3D
## The game's 3D board: the ice floor, filled cells as low snow blocks (the border and the
## floe shape's ridges a little taller and darker), growing walls with a
## crew digging at each tip, the creatures (Creature) and decor on captured snow, under a
## fixed orthographic camera (see IsoProjection). It only reads the field's board and effects
## state; field.gd still steps the board and draws the HUD, meters, marks and effects on top.
## The creatures are 3D models (Creature) that turn to face the way they slide; the decor (Decor:
## igloos, flags, pines, polar bears, boulders) are 3D models too. The floe floats in a sea of
## pack ice (Sea): scenery around the board, never part of it.
## Every material comes from Materials' two shared shaders (see there for why).
## Design notes: docs/plan-iso.md.

## Stripes move outward this fast, in cells per second.
const STRIPE_SPEED := 0.9
## The lowest a growing wall stands, as a share of BLOCK_HEIGHT, when it has just started.
const HALF_START := 0.35

var field: Node2D

var _camera: Camera3D
var _environment: Environment
var _light: DirectionalLight3D
var _cells: MultiMeshInstance3D
var _cells_signature := []
var _cells_material: ShaderMaterial
## The cells' MultiMesh buffer at rest (see _build_cells), with what _animate_cells needs.
var _rest_buffer := PackedFloat32Array()
var _grid_width := 0
var _show_grid := 0.0
## The cells' data textures by uniform name, the grid layers they were made from, and each
## region's lock flag (Materials.LIT_SHADER reads them).
var _cell_textures := {}
var _layers: Array[PackedByteArray] = []
var _region_flags := PackedByteArray()
## Whether the last frame pulsed a pen (one more upload puts the flags back).
var _pulsed := false
## Whether the last frame animated cells (one more rebuild puts them back at rest).
var _animated := false
var _halves: Array[MeshInstance3D] = []
var _wall_box: BoxMesh
var _sprite_quad: QuadMesh
var _crew_key := ""
var _crews: Array[MeshInstance3D] = []
## Crews standing after their wall (cheering, slumped): field._crew_poses.
var _poses: Array[MeshInstance3D] = []
const POSE_POOL := 4
var _balls: Array[Creature] = []
## The leopard seal, made the first time a board has one: hidden under the ice (the field draws
## its shape there), its snout up through the hole as it warns, breaching as it surfaces.
var _leopard: Creature
var _last_now := 0.0
var _shadows: Array[MeshInstance3D] = []
var _shadow_material: ShaderMaterial
## Cell to the decor standing on it, and where decor should stand (some may be still to build).
var _decor := {}
var _decor_key := []
## Whether every decor spot has its piece (see _place_decor).
var _decor_done := false
var _decor_spots: Array[Vector2i] = []
## The cells decor may stand on, by the hash alone, for a grid of this size.
var _decor_candidates: Array[Vector2i] = []
var _decor_candidates_size := Vector2i.ZERO
var _sea: Sea
## Chunks of a broken wall: {pos, vel (Vector3), axis, spin, size, t0, life, color}.
var _shards: Array[Dictionary] = []
var _shard_mesh: MultiMeshInstance3D
var _shard_now := 0.0

## Creatures are modelled with the ball's radius as one unit, and drawn this much larger so
## they read at the fitted zoom (the shadow shows the true size).
const CREATURE_SIZE := 1.3
## Drawn heights, in cells.
const CREW_HEIGHT := 1.5
## Floats per cell in the cells' MultiMesh buffer: transform (12), colour (4), custom data (4).
const STRIDE := 20
## An igloo on a 2 × 2 igloo block (Grid), × the decor igloo's size.
const IGLOO_SIZE := 1.25
## Chunks of broken walls at once, at most; and how fast they fall, in cells per second squared.
const SHARDS_MAX := 90
const SHARD_GRAVITY := 22.0
## Growing walls made ready ahead (a crossbeam is four halves; co-op has two walls at once).
const WALL_POOL := 8
## A new wall's cells overshoot their height by up to this share (about a quarter at the peak).
const SNAP_OVERSHOOT := 0.6


## Builds every decor variant not built yet (see DECOR_WARM_USEC).
static func warm_decor() -> void:
	while Decor.warm_next():
		pass


## Decor variants are built ahead of need: a few milliseconds' worth a frame from the title on
## (building them all before the title held it up half a second on a slow laptop), and whatever
## is left all at once when a stage's board is shown, behind its intro (warm_decor()); one a
## frame alone still left some building in the first frames of play when the title and intro
## were skipped.
const DECOR_WARM_USEC := 4000


func _ready() -> void:
	_camera = Camera3D.new()
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_camera.keep_aspect = Camera3D.KEEP_WIDTH
	_camera.near = 0.1
	_camera.far = 200.0
	add_child(_camera)
	_camera.make_current()

	var light := DirectionalLight3D.new()
	_light = light
	# The camera sees each block's top and two sides (+x and +z). Light them three ways, as
	# isometric art does: tops brightest, +x sides half lit, +z sides in shade.
	light.basis = Basis.looking_at(Vector3(-0.5, -1.0, 0.35).normalized())
	light.light_energy = 1.1
	add_child(light)

	_environment = Environment.new()
	_environment.background_mode = Environment.BG_COLOR
	_environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_environment.ambient_light_color = Color(0.7, 0.75, 0.9)
	_environment.ambient_light_energy = 0.45
	var world := WorldEnvironment.new()
	world.environment = _environment
	add_child(world)

	_sea = Sea.new()
	add_child(_sea)

	var box := BoxMesh.new()
	box.size = Vector3.ONE
	_cells_material = Materials.cells()
	box.material = _cells_material
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.use_custom_data = true
	multimesh.mesh = box
	_cells = MultiMeshInstance3D.new()
	_cells.multimesh = multimesh
	add_child(_cells)

	# A soft shadow on the ice under each creature pins it to the floor.
	_shadow_material = Materials.picture(field._glow_texture)

	var chunk := BoxMesh.new()
	chunk.size = Vector3.ONE
	chunk.material = Materials.lit()
	var shard_multimesh := MultiMesh.new()
	shard_multimesh.transform_format = MultiMesh.TRANSFORM_3D
	shard_multimesh.use_colors = true
	shard_multimesh.mesh = chunk
	_shard_mesh = MultiMeshInstance3D.new()
	_shard_mesh.multimesh = shard_multimesh
	_shard_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Chunks fly anywhere over the board: never cull the set by its first frame's bounds.
	_shard_mesh.custom_aabb = AABB(Vector3(-10, -2, -10), Vector3(70, 20, 55))
	add_child(_shard_mesh)
	# Meshes for growing walls and their crews, made now: making them as a wall starts cost
	# the web build 8 ms that frame at the weak-laptop speed. More are made if ever needed.
	_grow_wall_pool(WALL_POOL)
	# And sprites for the crews' cheers and slumps, for the same reason.
	for i in POSE_POOL:
		var sprite := _new_sprite()
		sprite.visible = false
		_poses.append(sprite)


## Makes sure there's a wall mesh and a crew for `count` growing halves.
func _grow_wall_pool(count: int) -> void:
	while _halves.size() < count:
		var mesh := MeshInstance3D.new()
		if _wall_box == null:
			_wall_box = BoxMesh.new()
			_wall_box.size = Vector3.ONE
		mesh.mesh = _wall_box
		mesh.material_override = Materials.stripe()
		mesh.visible = false
		add_child(mesh)
		_halves.append(mesh)
	while _crews.size() < count:
		var crew := _new_sprite()
		crew.visible = false
		_crews.append(crew)


## Brings the 3D board up to date with the field. Called by the field each frame.
func sync() -> void:
	var started := Time.get_ticks_usec()
	while Time.get_ticks_usec() - started < DECOR_WARM_USEC and Decor.warm_next():
		pass
	var view: Vector2 = field.get_viewport_rect().size
	var iso: IsoProjection = field.iso
	_camera.size = view.x / iso.scale
	var transform := iso.camera_transform(view)
	# The field node shakes by moving; move the camera the opposite way so the board shakes with it.
	var shake: Vector2 = field.position
	transform.origin += -iso.basis.x * shake.x / iso.scale + iso.basis.y * shake.y / iso.scale
	_camera.transform = transform
	_environment.background_color = Palette.c("background")
	var sun := Palette.c("sun")
	if _light.light_color != sun:
		_light.light_color = sun
	# Each crew's picture in this palette and parka, drawn before it's needed: rasterising one as a
	# wall starts stalled that frame (6 ms on the web at the weak-laptop speed).
	var crew_key := "%s %s" % [Palette.colorblind, Sprites.parka]
	if crew_key != _crew_key:
		_crew_key = crew_key
		for crew in 2:
			for art in ["crew", "crew_cheer", "crew_slump"]:
				Sprites.texture(art, field._crew_color(crew))
	_sea.sounds = field.run != null and field.running and not field.menu_open
	_sea.sync(field._now, field._reduced(), iso.target)
	var board: Board = field.board
	visible = board != null
	if board == null:
		return
	_sea.set_floe(board.grid)
	_sea.set_weather(field.weather, board.wind if board.wind_on else Vector2.ZERO)
	var signature: Array = field._cells_signature()
	if signature != _cells_signature:
		_cells_signature = signature
		_build_cells(board)
		# The rest state reaches the GPU even when nothing animates.
		_animated = true
	_cells_material.set_shader_parameter("time", 0.0 if field._reduced() else field._now)
	_animate_cells()
	_sync_decor(board)
	_sync_halves(board)
	_sync_poses()
	_sync_balls(board)
	_sync_leopard(board)
	_sync_shards()


## Every cell as one box in a MultiMesh: filled cells are blocks, open ones floor tiles and water
## nothing (scaled to nothing, so the sea shows through). The vertex shader (Materials.LIT_SHADER,
## `cells`) works out each box from the grid itself, uploaded here as three small textures: the
## grid's layers, the region of each cell, and which regions are locked pens. It also draws grid
## lines on floor tiles, and a rim on each side where open space meets snow (green around a
## locked pen), as the flat view did. Runs only when the board changes; _animate_cells() moves what
## animates each frame. (This loop over every cell ran in GDScript before, and a capture's
## rebuild cost the web build 10 ms a frame at the weak-laptop speed.)
func _build_cells(board: Board) -> void:
	var grid := board.grid
	var w := grid.width
	var h := grid.height
	var count := w * h
	var multimesh := _cells.multimesh
	if multimesh.instance_count != count or _grid_width != w:
		multimesh.instance_count = count
		_grid_width = w
		# Each box stands at its cell; its size, colour and marks come from the shader.
		_rest_buffer = PackedFloat32Array()
		_rest_buffer.resize(count * STRIDE)
		for i in count:
			var o := i * STRIDE
			_rest_buffer[o] = 1.0
			_rest_buffer[o + 3] = i % w + 0.5
			_rest_buffer[o + 5] = 1.0
			_rest_buffer[o + 10] = 1.0
			_rest_buffer[o + 11] = i / w + 0.5
			for k in 4:
				_rest_buffer[o + 12 + k] = 1.0
		_cells.custom_aabb = AABB(Vector3(-1.0, -1.0, -1.0), Vector3(w + 2.0, 3.0, h + 2.0))
	var bytes := PackedByteArray()
	for layer in grid.layers():
		bytes.append_array(layer)
	_set_texture("cell_layers", Image.create_from_data(w, h * Grid.LAYER_COUNT, false, Image.FORMAT_R8, bytes))
	_set_texture("cell_labels", Image.create_from_data(w, h, false, Image.FORMAT_RGBA8, board.regions.labels.to_byte_array()))
	_region_flags = PackedByteArray()
	_region_flags.resize(maxi(1, board.regions.count()))
	for pen in board.pens:
		if field._shows_locked(pen.locked):
			_region_flags[pen.region] = 1
	_set_regions(_region_flags)
	_show_grid = 1.0 if Settings.value("show_grid") else 0.0
	var material := _cells_material
	material.set_shader_parameter("cell_size", Vector2i(w, h))
	material.set_shader_parameter("cell_grid", _show_grid)
	material.set_shader_parameter("top", Palette.c("grid_line"))
	material.set_shader_parameter("rim", Palette.c("filled_rim"))
	material.set_shader_parameter("rim_locked", Palette.c("good"))
	for key in ["slick", "drift", "thin", "thin_line", "fish"]:
		material.set_shader_parameter(key, Palette.c(key))
	material.set_shader_parameter("ripple", Palette.c("pool_ripple"))
	for key in ["open", "pool", "hole", "filled", "pen_locked", "berg"]:
		material.set_shader_parameter("c_" + key, Palette.c(key))
	material.set_shader_parameter("c_border", Palette.c("filled").darkened(0.15))
	_layers = grid.layers()


## Uploads one of the cells' data textures, reusing the texture when its size is the same.
func _set_texture(uniform: String, image: Image) -> void:
	var texture: ImageTexture = _cell_textures.get(uniform)
	if texture and texture.get_size() == Vector2(image.get_size()):
		texture.update(image)
		return
	texture = ImageTexture.create_from_image(image)
	_cell_textures[uniform] = texture
	_cells_material.set_shader_parameter(uniform, texture)


## Locked regions: 0 open, 1 locked, up to 255 for a lock pulse at its brightest.
func _set_regions(flags: PackedByteArray) -> void:
	_set_texture("cell_regions", Image.create_from_data(flags.size(), 1, false, Image.FORMAT_R8, flags))


## Moves what animates over the cells at rest, each frame while anything does: captured space
## rising out of the floor in the sweep's stagger (open floor until its turn), new walls snapping
## up past their height, and a locked pen's floor pulsing. Only those cells are touched: their
## instance custom data overrides what the shader works out (x: 1 height and colour, 2 height only;
## y: the height; z: grid lines), with the colour in the instance colour.
func _animate_cells() -> void:
	var animating: bool = not (field._sweep.is_empty() and field._pulses.is_empty() and field._snaps.is_empty())
	if not animating and not _animated:
		return
	_animated = animating
	var buffer := _rest_buffer.duplicate()
	var now: float = field._now
	var reduced: bool = field._reduced()
	var sweep: Dictionary = field._sweep
	var c_open := Palette.c("open")
	var c_filled := Palette.c("filled")
	var c_sweep := Palette.c("filled_rim").lightened(0.2)
	var done: Array[Vector2i] = []
	for cell: Vector2i in sweep:
		var o := (cell.y * _grid_width + cell.x) * STRIDE
		var t: float = now - float(sweep[cell])
		var k := t / float(field.SWEEP_FADE)
		if t < 0.0:
			_override(buffer, o, 1.0, IsoProjection.TILE_HEIGHT, c_open, _show_grid)
		elif k >= 1.0:
			done.append(cell)
		else:
			# Captured space rises out of the floor.
			var rest := IsoProjection.BLOCK_HEIGHT
			var height := rest if reduced else lerpf(IsoProjection.TILE_HEIGHT, rest, 1.0 - pow(1.0 - k, 3.0))
			_override(buffer, o, 1.0, height, c_sweep.lerp(c_filled, k), 0.0)
	for cell in done:
		sweep.erase(cell)
	if not reduced and not _layers.is_empty():
		var filled := _layers[0]
		var fixed := _layers[1]
		var berg := _layers[5]
		for snap: Dictionary in field._snaps:
			var k: float = clampf((now - float(snap["t0"])) / field.SNAP_TIME, 0.0, 1.0)
			var bump := 1.0 + SNAP_OVERSHOOT * sin(k * PI) * (1.0 - k)
			var rect := Rect2i(snap["cells"] as Rect2)
			for y in range(rect.position.y, rect.end.y):
				for x in range(rect.position.x, rect.end.x):
					var i := y * _grid_width + x
					# Only captured-height snow (not the rim, a ridge or a berg) snaps.
					if i >= 0 and i < filled.size() and filled[i] == Grid.FILLED and fixed[i] != Grid.FILLED and berg[i] == 0 \
							and buffer[i * STRIDE + 16] == 0.0:
						_override(buffer, i * STRIDE, 2.0, IsoProjection.BLOCK_HEIGHT * bump, Color.WHITE, 0.0)
	var flags := _region_flags
	var pulsing := false
	var labels: PackedInt32Array = field.board.regions.labels
	for p in field._pulses:
		var cell: Vector2i = p["cell"]
		var region := labels[cell.y * _grid_width + cell.x]
		if region >= 0 and region < flags.size() and flags[region] > 0:
			if not pulsing:
				flags = _region_flags.duplicate()
				pulsing = true
			var amount: float = 1.0 - (now - float(p["t0"])) / float(field.LOCK_PULSE)
			flags[region] = maxi(flags[region], 1 + roundi(clampf(amount, 0.0, 1.0) * 254.0))
	if pulsing or _pulsed:
		_set_regions(flags)
	_pulsed = pulsing
	_cells.multimesh.buffer = buffer


static func _override(buffer: PackedFloat32Array, o: int, mode: float, height: float, color: Color, grid_lines: float) -> void:
	buffer[o + 12] = color.r
	buffer[o + 13] = color.g
	buffer[o + 14] = color.b
	buffer[o + 16] = mode
	buffer[o + 17] = height
	buffer[o + 18] = grid_lines


## Breaks the half that stood on `rect` (in cells) into chunks of snow, with a few red ones
## for the lost mitten, that fly out from its middle and bounce on the ice.
func shatter(rect: Rect2, rng: RandomNumberGenerator) -> void:
	var count := clampi(int(rect.get_area() * 1.5), 10, 24)
	var centre := rect.get_center()
	var snow := Palette.c("filled")
	var bad := Palette.c("bad")
	for i in count:
		var at := rect.position + Vector2(rng.randf() * rect.size.x, rng.randf() * rect.size.y)
		var out := at - centre
		out = out.normalized() if out.length() > 0.01 else Vector2.from_angle(rng.randf() * TAU)
		var speed := rng.randf_range(1.5, 5.0)
		_shards.append({
			"pos": Vector3(at.x, rng.randf_range(0.2, 1.0) * IsoProjection.BLOCK_HEIGHT, at.y),
			"vel": Vector3(out.x * speed + rng.randf_range(-1.0, 1.0), rng.randf_range(4.0, 8.0),
				out.y * speed + rng.randf_range(-1.0, 1.0)),
			"axis": (Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1)) + Vector3(0, 0.01, 0)).normalized(),
			"spin": rng.randf_range(4.0, 12.0) * (1.0 if rng.randf() < 0.5 else -1.0),
			"size": rng.randf_range(0.15, 0.35),
			"t0": field._now,
			"life": rng.randf_range(0.7, 1.2),
			"color": bad if i % 3 == 0 else snow,
		})
	# The oldest go first when too many fly at once.
	if _shards.size() > SHARDS_MAX:
		_shards = _shards.slice(_shards.size() - SHARDS_MAX)


## Chunks in the air, for the test state (counted with the field's particles).
func shard_count() -> int:
	return _shards.size()


func _sync_shards() -> void:
	var now: float = field._now
	var dt := clampf(now - _shard_now, 0.0, 0.1)
	_shard_now = now
	if _shards.is_empty() and not _shard_mesh.visible:
		return
	_shards = _shards.filter(func(s: Dictionary) -> bool: return now - float(s["t0"]) < float(s["life"]))
	var multimesh := _shard_mesh.multimesh
	# A fixed set of instances, of which the live ones show: resizing the set each frame as chunks
	# land made the GPU buffer anew every frame.
	if multimesh.instance_count != SHARDS_MAX:
		multimesh.instance_count = SHARDS_MAX
	if multimesh.visible_instance_count != _shards.size():
		multimesh.visible_instance_count = _shards.size()
	_shard_mesh.visible = not _shards.is_empty()
	if _shards.is_empty():
		return
	for i in _shards.size():
		var shard := _shards[i]
		var vel: Vector3 = shard["vel"]
		var pos: Vector3 = shard["pos"]
		vel.y -= SHARD_GRAVITY * dt
		pos += vel * dt
		var size: float = shard["size"]
		var floor_y := IsoProjection.TILE_HEIGHT + size * 0.5
		if pos.y < floor_y and vel.y < 0.0:
			# A dull bounce on the ice.
			pos.y = floor_y
			vel = Vector3(vel.x * 0.55, -vel.y * 0.3, vel.z * 0.55)
		shard["vel"] = vel
		shard["pos"] = pos
		var k := (now - float(shard["t0"])) / float(shard["life"])
		var shrink := 1.0 if k < 0.6 else 1.0 - (k - 0.6) / 0.4
		var basis := Basis(shard["axis"] as Vector3, float(shard["spin"]) * (now - float(shard["t0"]))).scaled(Vector3.ONE * size * shrink)
		multimesh.set_instance_transform(i, Transform3D(basis, pos))
		multimesh.set_instance_color(i, shard["color"])


func _sync_halves(board: Board) -> void:
	_grow_wall_pool(board.halves.size())
	var scroll: float = 0.0 if field._reduced() else field._now * STRIPE_SPEED
	for i in _halves.size():
		var mesh := _halves[i]
		mesh.visible = i < board.halves.size()
		if not mesh.visible:
			continue
		var half := board.halves[i]
		var rect := half.rect()
		var target := maxf(half.target_length(board.grid), 0.01)
		var height := IsoProjection.BLOCK_HEIGHT * lerpf(HALF_START, 1.0, clampf(half.length / target, 0.0, 1.0))
		if half.is_diagonal():
			# A bar turned along its diagonal, from the origin's centre to the tip.
			var way := Vector2(half.direction).normalized()
			var reach := half.length * sqrt(2.0)
			var middle := Vector2(half.origin) + Vector2(0.5, 0.5) + way * reach * 0.5
			var turn := Basis(Vector3.UP, atan2(-way.y, way.x))
			mesh.transform = Transform3D(turn * Basis.from_scale(Vector3(reach + 0.9, height, 0.9)), Vector3(middle.x, height * 0.5, middle.y))
		else:
			mesh.transform = Transform3D(Basis.from_scale(Vector3(rect.size.x, height, rect.size.y)),
				Vector3(rect.get_center().x, height * 0.5, rect.get_center().y))
		var material := mesh.material_override as ShaderMaterial
		# Each material update costs on the web: the look is set only when it changes, the
		# stripes' scroll every frame.
		var look := [field._half_color(half), Palette.c("stripe"), half.direction]
		if mesh.get_meta("look", []) != look:
			mesh.set_meta("look", look)
			material.set_shader_parameter("albedo", look[0])
			material.set_shader_parameter("stripe", look[1])
			material.set_shader_parameter("dir", Vector2(half.direction).normalized())
		material.set_shader_parameter("scroll", scroll)
	_sync_crews(board)


## A crew member in the half's parka, digging at each growing tip.
func _sync_crews(board: Board) -> void:
	for i in _crews.size():
		var crew := _crews[i]
		crew.visible = i < board.halves.size() and board.halves[i].is_growing()
		if not crew.visible:
			continue
		var half := board.halves[i]
		var tip := Vector2(half.origin) + Vector2(0.5, 0.5) + Vector2(half.direction) * half.length
		var target := maxf(half.target_length(board.grid), 0.01)
		var height := IsoProjection.BLOCK_HEIGHT * lerpf(HALF_START, 1.0, clampf(half.length / target, 0.0, 1.0))
		var look := [field._half_color(half), half.direction, Sprites.parka]
		if crew.get_meta("look", []) != look:
			crew.set_meta("look", look)
			var material := crew.material_override as ShaderMaterial
			material.set_shader_parameter("picture", Sprites.texture("crew", look[0]))
			material.set_shader_parameter("flip", _faces_left(Vector2(half.direction)))
		var dig := 0.0 if field._reduced() else absf(sin(field._now * 10.0 + i)) * 0.06
		_place(crew, Vector3(tip.x, height + dig, tip.y), CREW_HEIGHT, 0.3)


## Crews after their wall: a cheer that jumps for joy, a slump that sags a little lower; both held
## still under reduced motion.
func _sync_poses() -> void:
	var poses: Array[Dictionary] = field._crew_poses
	while _poses.size() < poses.size():
		_poses.append(_new_sprite())
	var reduced: bool = field._reduced()
	for i in _poses.size():
		var sprite := _poses[i]
		sprite.visible = i < poses.size()
		if not sprite.visible:
			continue
		var pose := poses[i]
		var t: float = field._now - float(pose["t0"])
		var k := t / float(field.CREW_POSE_TIME)
		var lift := 0.0
		if not reduced:
			lift = absf(sin(t * 11.0)) * 0.35 * (1.0 - k) if pose["pose"] == "cheer" else -0.12 * minf(1.0, t * 3.0)
		# A material update costs on the web: the picture is set only when the pose changes.
		var look := [pose["pose"], pose["color"], Sprites.parka]
		if sprite.get_meta("look", []) != look:
			sprite.set_meta("look", look)
			var material := sprite.material_override as ShaderMaterial
			material.set_shader_parameter("picture", Sprites.texture("crew_" + str(pose["pose"]), pose["color"]))
			material.set_shader_parameter("flip", false)
		var at: Vector2 = pose["at"]
		# A cheer stands on the snow its wall set; a slump on the ice where its half broke.
		var ground := IsoProjection.BLOCK_HEIGHT if pose["pose"] == "cheer" else IsoProjection.TILE_HEIGHT
		_place(sprite, Vector3(at.x, ground + lift, at.y), CREW_HEIGHT, 0.3)


## Decor on captured snow (igloos, flags, pines, polar bears, boulders): on filled cells with
## snow all around (so they never stand next to open ice or water), spread out, chosen by the cell so
## they stay put. The spots are worked out
## again when the grid changes and no capture is still rising; a new one pops up out of the snow.
func _sync_decor(board: Board) -> void:
	_place_decor(board)
	var reduced: bool = field._reduced()
	Decor.set_wind(0.0 if reduced else field._now)
	for decor: Decor in _decor.values():
		decor.animate(field._now, reduced)


func _place_decor(board: Board) -> void:
	var grid := board.grid
	var key := [board.get_instance_id(), grid.open_count()]
	if key != _decor_key and field._sweep.is_empty():
		_decor_key = key
		_decor_spots = _decor_spots_for(grid)
		_decor_done = false
		for cell: Vector2i in _decor.keys():
			if cell not in _decor_spots:
				_decor[cell].queue_free()
				_decor.erase(cell)
	# One new piece a frame: a capture can bring several, and each is a few nodes to build. Once
	# every spot has its piece, nothing to do till the board changes.
	if _decor_done:
		return
	for cell in _decor_spots:
		if not _decor.has(cell):
			var decor: Decor
			if grid.is_igloo(cell):
				var h := ((cell.x * 73856093) ^ (cell.y * 19349663)) & 0x7fffffff
				decor = Decor.make(Decor.Kind.IGLOO, h % int(Decor.VARIANTS[Decor.Kind.IGLOO]), h)
				decor.scale = Vector3.ONE * IGLOO_SIZE
				decor.position = Vector3(cell.x + 1.0, IsoProjection.BLOCK_HEIGHT, cell.y + 1.0)
			else:
				decor = Decor.for_cell(cell)
				var top := IsoProjection.BORDER_HEIGHT if grid.is_fixed(cell) else IsoProjection.BLOCK_HEIGHT
				decor.position = Vector3(cell.x + 0.5, top, cell.y + 0.5)
			add_child(decor)
			_decor[cell] = decor
			return
	_decor_done = true


## Where decor stands: each igloo (Grid) at its block's top-left cell, centred on the 2 × 2 block,
## then cells chosen by a hash of the cell, with snow two cells all round, kept clear of the others.
func _decor_spots_for(grid: Grid) -> Array[Vector2i]:
	var spots: Array[Vector2i] = grid.igloos.duplicate()
	if _decor_candidates_size != Vector2i(grid.width, grid.height):
		_decor_candidates_size = Vector2i(grid.width, grid.height)
		_decor_candidates.clear()
		for y in range(3, grid.height - 3):
			for x in range(3, grid.width - 3):
				var spot_hash := ((x * 73856093) ^ (y * 19349663)) & 0x7fffffff
				if spot_hash % 19 == 0:
					_decor_candidates.append(Vector2i(x, y))
	var layers := grid.layers()
	var filled := layers[0]
	var water := layers[2]
	var berg := layers[5]
	var w := grid.width
	for cell in _decor_candidates:
		# Snow all round: filled, and not water or a drifting berg (which moves off).
		var clear := true
		for dy in range(-2, 3):
			var row := (cell.y + dy) * w + cell.x
			for dx in range(-2, 3):
				var i := row + dx
				if filled[i] != Grid.FILLED or water[i] == 1 or berg[i] == 1:
					clear = false
					break
			if not clear:
				break
		if not clear:
			continue
		var crowded := false
		for other in spots:
			if absi(other.x - cell.x) + absi(other.y - cell.y) < 6:
				crowded = true
				break
		if not crowded:
			spots.append(cell)
	return spots


## A picture that faces the camera (in the shader, so it shares the board's FLAT shader rather
## than compiling a Sprite3D's own), standing on its bottom edge.
func _new_sprite() -> MeshInstance3D:
	if _sprite_quad == null:
		_sprite_quad = QuadMesh.new()
		_sprite_quad.center_offset = Vector3(0.0, 0.5, 0.0)
	var sprite := MeshInstance3D.new()
	sprite.mesh = _sprite_quad
	sprite.material_override = Materials.picture(null, Color.WHITE, true)
	sprite.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(sprite)
	return sprite


## Stands a sprite with its feet at `foot` (board space: x, height, y), `height` cells tall,
## drawn `lift` cells toward the camera.
func _place(sprite: MeshInstance3D, foot: Vector3, height: float, lift: float) -> void:
	var texture: Texture2D = (sprite.material_override as ShaderMaterial).get_shader_parameter("picture")
	var aspect := float(texture.get_width()) / float(texture.get_height())
	sprite.scale = Vector3(height * aspect, height, 1.0)
	sprite.position = foot + _camera.transform.basis.z * lift


## Whether a heading on the board points left on screen.
func _faces_left(heading: Vector2) -> bool:
	return field.cell_to_screen(Vector2(10, 10) + heading).x < field.cell_to_screen(Vector2(10, 10)).x


func _sync_balls(board: Board) -> void:
	while _shadows.size() < board.balls.size():
		var shadow := MeshInstance3D.new()
		var plane := PlaneMesh.new()
		plane.size = Vector2.ONE
		shadow.mesh = plane
		shadow.material_override = _shadow_material.duplicate()
		add_child(shadow)
		_shadows.append(shadow)
	var now: float = field._now
	var dt := clampf(now - _last_now, 0.0, 0.1)
	_last_now = now
	var frozen := board.is_frozen()
	var reduced: bool = field._reduced()
	var contrast: bool = Settings.value("high_contrast")
	for i in _shadows.size():
		var shown := i < board.balls.size()
		_shadows[i].visible = shown
		if i < _balls.size():
			_balls[i].visible = shown
		if not shown:
			continue
		var ball := board.balls[i]
		# A slot whose ball changed kind (a Splitter burst, a new stage) gets the right model.
		if i >= _balls.size() or _balls[i].kind != ball.kind or _balls[i].dress != Creature.dress_key(ball.kind):
			var creature := Creature.of_kind(ball.kind, i * 1.7)
			add_child(creature)
			if i < _balls.size():
				_balls[i].queue_free()
				_balls[i] = creature
			else:
				_balls.append(creature)
		var creature := _balls[i]
		var fresh := creature.ball != ball
		creature.ball = ball
		creature.position = Vector3(ball.position.x, IsoProjection.TILE_HEIGHT, ball.position.y)
		creature.scale = Vector3.ONE * ball.radius * CREATURE_SIZE
		if ball.in_pile():
			# Huddled: it waddles to its place in the pile, then sleeps there.
			var to_pile := ball.pile_at - ball.position
			if ball.settled:
				creature.sleep(now, reduced)
			else:
				creature.face(to_pile, 0.0 if frozen else dt, fresh or reduced)
				creature.animate(now, dt, Ball.WADDLE_SPEED / (ball.radius * CREATURE_SIZE), frozen or reduced)
		else:
			creature.face(ball.velocity, 0.0 if frozen else dt, fresh or reduced)
			var still := frozen or reduced or ball.is_still()
			creature.animate(now, dt, ball.velocity.length() * ball.pace / (ball.radius * CREATURE_SIZE), still)
		creature.set_outline(contrast)
		var locked: bool = field._shows_locked(ball.locked)
		var tint := Color(0.78, 0.95, 0.85) if locked else Color.WHITE
		if frozen:
			tint = tint * Color(0.72, 0.86, 1.0)
		creature.set_tint(tint)
		var r := ball.radius * (1.25 if contrast else 1.0)
		_shadows[i].transform = Transform3D(Basis.from_scale(Vector3.ONE * r * 2.8), Vector3(ball.position.x, IsoProjection.TILE_HEIGHT + 0.005, ball.position.y))
		# A material update costs on the web: only when the shade changes. High contrast sets each
		# creature on a darker pool, so it stands off the ice.
		var shade := (0.22 if locked else 0.34) * (2.2 if contrast else 1.0)
		if _shadows[i].get_meta("shade", -1.0) != shade:
			_shadows[i].set_meta("shade", shade)
			(_shadows[i].material_override as ShaderMaterial).set_shader_parameter("albedo", Color(0.06, 0.18, 0.32, shade))


## The leopard seal out of the water. As it warns, its snout rises up through the hole, jaws
## parting; as it surfaces it breaches in an arc, nose first, jaws wide, and dives back down the
## same hole. Below the ice the floor hides it. Reduced motion holds the snout up instead.
const LEOPARD_SCALE := 1.0
## The pitch its snout pokes up at, radians (nose up).
const LEOPARD_PITCH := 1.3


func _sync_leopard(board: Board) -> void:
	var warning := board.leopard and board.state == Board.State.PLAYING and board.leopard_phase == "warning"
	var leap: float = field.leopard_leap()
	if not warning and leap < 0.0:
		if _leopard:
			_leopard.visible = false
		return
	if _leopard == null:
		_leopard = Creature.leopard()
		add_child(_leopard)
	_leopard.visible = true
	var hole := Vector2(board.leopard_cell) + Vector2(0.5, 0.5)
	# It comes up heading for the floe's middle (where it swims off to).
	var toward := Vector2(board.grid.width, board.grid.height) * 0.5 - hole
	var heading := toward.normalized() if toward.length() > 0.5 else Vector2.RIGHT
	var reduced: bool = field._reduced()
	var now: float = field._now
	var pitch := LEOPARD_PITCH
	var height: float
	# Heights and offsets below were set at scale 0.8; they grow with it.
	var size := LEOPARD_SCALE / 0.8
	var along := -0.8 * size
	var jaw: float
	if warning:
		var k := clampf(1.0 - board.leopard_timer / Board.LEOPARD_WARN, 0.0, 1.0)
		var rise := smoothstep(0.35, 1.0, k)
		height = lerpf(-2.2, -1.25, rise) * size + (0.0 if reduced else sin(now * 9.0) * 0.04 * rise)
		jaw = smoothstep(0.7, 1.0, k) * 0.6
	elif reduced:
		height = -1.25 * size
		jaw = 1.0
	else:
		pitch = lerpf(LEOPARD_PITCH, -LEOPARD_PITCH, leap)
		height = (lerpf(-1.25, -2.3, leap) + sin(PI * leap) * 2.8) * size
		along = lerpf(-0.8, 0.8, leap) * size
		# Jaws wide on the way up, snapping shut at the top.
		jaw = 1.0 - smoothstep(0.35, 0.55, leap) * 0.9
	var at := hole + heading * along
	var yaw := atan2(-heading.y, heading.x)
	var turn := Basis(Vector3.UP, yaw) * Basis(Vector3.BACK, pitch)
	_leopard.transform = Transform3D(turn.scaled(Vector3.ONE * LEOPARD_SCALE), Vector3(at.x, height, at.y))
	_leopard.leopard_pose(jaw, 0.0 if reduced else sin(now * 8.0) * 0.4)
	_leopard.set_outline(Settings.value("high_contrast"))
