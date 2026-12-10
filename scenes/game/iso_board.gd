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
var _cells: MultiMeshInstance3D
var _cells_signature := ""
var _cells_material: ShaderMaterial
## The cells' MultiMesh buffer at rest (see _build_cells), with what _animate_cells needs.
var _rest_buffer := PackedFloat32Array()
var _grid_width := 0
var _show_grid := 0.0
## Locked region to its cells' indices, for the lock pulse; 1 per index for meltwater.
var _locked_cells := {}
var _pools := PackedByteArray()
## Whether the last frame animated cells (one more rebuild puts them back at rest).
var _animated := false
var _halves: Array[MeshInstance3D] = []
var _crews: Array[MeshInstance3D] = []
var _balls: Array[Creature] = []
var _last_now := 0.0
var _shadows: Array[MeshInstance3D] = []
var _shadow_material: ShaderMaterial
## Cell to the decor standing on it.
var _decor := {}
var _decor_key := ""
## Whether every decor variant's meshes are built (one a frame from the title on).
var _decor_warm := false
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
## A new wall's cells overshoot their height by up to this share (about a quarter at the peak).
const SNAP_OVERSHOOT := 0.6


func _ready() -> void:
	_camera = Camera3D.new()
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_camera.keep_aspect = Camera3D.KEEP_WIDTH
	_camera.near = 0.1
	_camera.far = 200.0
	add_child(_camera)
	_camera.make_current()

	var light := DirectionalLight3D.new()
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


## Brings the 3D board up to date with the field. Called by the field each frame.
func sync() -> void:
	var view: Vector2 = field.get_viewport_rect().size
	var iso: IsoProjection = field.iso
	_camera.size = view.x / iso.scale
	var transform := iso.camera_transform(view)
	# The field node shakes by moving; move the camera the opposite way so the board shakes with it.
	var shake: Vector2 = field.position
	transform.origin += -iso.basis.x * shake.x / iso.scale + iso.basis.y * shake.y / iso.scale
	_camera.transform = transform
	_environment.background_color = Palette.c("background")
	_sea.sync(field._now, field._reduced(), iso.target)
	var board: Board = field.board
	visible = board != null
	if board == null:
		return
	_sea.set_floe(board.grid)
	var signature: String = field._cells_signature()
	if signature != _cells_signature:
		_cells_signature = signature
		_build_cells(board)
		# The rest state reaches the GPU even when nothing animates.
		_animated = true
	_animate_cells()
	if not _decor_warm:
		_decor_warm = not Decor.warm_next()
	_sync_decor(board)
	_sync_halves(board)
	_sync_balls(board)
	_sync_shards()


## Every cell as one box in a MultiMesh, at rest: filled cells are blocks, open ones floor tiles
## and water nothing (scaled to nothing, so the sea shows through). Each instance's custom data
## tells the shader (Materials.LIT_SHADER) which floor tiles draw grid lines, and which of their
## sides draw a rim where open space meets snow (green around a locked pen), as the flat view
## did. Runs only when the board changes; _animate_cells() moves what animates each frame.
func _build_cells(board: Board) -> void:
	var grid := board.grid
	var w := grid.width
	var count := w * grid.height
	var multimesh := _cells.multimesh
	if multimesh.instance_count != count:
		multimesh.instance_count = count
	var layers := grid.layers()
	var filled := layers[0]
	var fixed := layers[1]
	var water := layers[2]
	var terrain := layers[3]
	var igloo := layers[4]
	var berg := layers[5]
	var labels := board.regions.labels
	var show_grid := 1.0 if Settings.value("show_grid") else 0.0
	_cells_material.set_shader_parameter("top", Palette.c("grid_line"))
	_cells_material.set_shader_parameter("rim", Palette.c("filled_rim"))
	_cells_material.set_shader_parameter("rim_locked", Palette.c("good"))
	for key in ["slick", "drift", "thin", "thin_line", "fish"]:
		_cells_material.set_shader_parameter(key, Palette.c(key))

	var locked := {}
	for pen in board.pens:
		if field._shows_locked(pen.locked):
			locked[pen.region] = true
	_locked_cells.clear()
	_pools.resize(count)
	for i in count:
		_pools[i] = 1 if terrain[i] == Grid.TERRAIN_POOL else 0
	var c_open := Palette.c("open")
	var c_pool := Palette.c("pool")
	var c_hole := Palette.c("hole")
	var c_filled := Palette.c("filled")
	var c_border := Palette.c("filled").darkened(0.15)
	var c_pen := Palette.c("pen_locked")
	var c_berg := Palette.c("berg")
	var buffer := PackedFloat32Array()
	buffer.resize(count * STRIDE)
	for i in count:
		var x := i % w
		var y := i / w
		var height := IsoProjection.TILE_HEIGHT
		var side := 1.0
		var color := c_open
		var rims := 0
		var in_pen := 0.0
		var ground := 0.0
		if water[i] == 1:
			side = 0.0
			height = 0.0
		elif filled[i] == Grid.FILLED:
			# The border and the floe shape's ridges: filled from the start, never captured. An
			# igloo stands on a block of snow as high as captured snow.
			var border := fixed[i] == Grid.FILLED and igloo[i] == 0
			height = IsoProjection.BORDER_HEIGHT if border else IsoProjection.BLOCK_HEIGHT
			color = c_border if border else c_filled
			if berg[i] == 1:
				# A drifting berg: taller than snow, glassy blue-white.
				height = IsoProjection.BORDER_HEIGHT * 1.25
				color = c_berg
		else:
			ground = terrain[i] if terrain[i] > Grid.TERRAIN_POOL and terrain[i] < Grid.TERRAIN_HOLE else 0.0
			if _pools[i] == 1:
				color = c_pool
			elif grid.is_hole(Vector2i(x, y)):
				color = c_hole
			var region := labels[i]
			if locked.has(region):
				in_pen = 1.0
				color = c_pen.lerp(c_pool, 0.45) if _pools[i] == 1 else c_pen
				if not _locked_cells.has(region):
					_locked_cells[region] = PackedInt32Array()
				(_locked_cells[region] as PackedInt32Array).append(i)
			# Rims face snow: filled neighbours that aren't water (the grid's edge is border).
			if x > 0 and filled[i - 1] == Grid.FILLED and water[i - 1] == 0:
				rims |= 1
			if x < w - 1 and filled[i + 1] == Grid.FILLED and water[i + 1] == 0:
				rims |= 2
			if y > 0 and filled[i - w] == Grid.FILLED and water[i - w] == 0:
				rims |= 4
			if y < grid.height - 1 and filled[i + w] == Grid.FILLED and water[i + w] == 0:
				rims |= 8
		var o := i * STRIDE
		buffer[o] = side
		buffer[o + 3] = x + 0.5
		buffer[o + 5] = height
		buffer[o + 7] = height * 0.5
		buffer[o + 10] = side
		buffer[o + 11] = y + 0.5
		buffer[o + 12] = color.r
		buffer[o + 13] = color.g
		buffer[o + 14] = color.b
		buffer[o + 15] = 1.0
		buffer[o + 16] = rims
		buffer[o + 17] = in_pen
		buffer[o + 18] = show_grid if height == IsoProjection.TILE_HEIGHT else 0.0
		buffer[o + 19] = ground
	_rest_buffer = buffer
	_grid_width = w
	_show_grid = show_grid


## Moves what animates over the cells at rest, each frame while anything does: captured space
## rising out of the floor in the sweep's stagger (open floor until its turn), new walls snapping
## up past their height, and a locked pen's floor pulsing. Only those cells are touched.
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
		var rest := buffer[o + 5]
		if t < 0.0:
			_set_cell(buffer, o, IsoProjection.TILE_HEIGHT, c_open)
			buffer[o + 18] = _show_grid
		elif k >= 1.0:
			done.append(cell)
		else:
			# Captured space rises out of the floor.
			var height := rest if reduced else lerpf(IsoProjection.TILE_HEIGHT, rest, 1.0 - pow(1.0 - k, 3.0))
			_set_cell(buffer, o, height, c_sweep.lerp(c_filled, k))
	for cell in done:
		sweep.erase(cell)
	if not reduced:
		for snap: Dictionary in field._snaps:
			var k: float = clampf((now - float(snap["t0"])) / field.SNAP_TIME, 0.0, 1.0)
			var bump := 1.0 + SNAP_OVERSHOOT * sin(k * PI) * (1.0 - k)
			var rect := Rect2i(snap["cells"] as Rect2)
			for y in range(rect.position.y, rect.end.y):
				for x in range(rect.position.x, rect.end.x):
					var o := (y * _grid_width + x) * STRIDE
					if absf(buffer[o + 5] - IsoProjection.BLOCK_HEIGHT) < 0.001:
						_set_height(buffer, o, IsoProjection.BLOCK_HEIGHT * bump)
	var pulse := {}
	var labels: PackedInt32Array = field.board.regions.labels
	for p in field._pulses:
		var cell: Vector2i = p["cell"]
		var region := labels[cell.y * _grid_width + cell.x]
		if _locked_cells.has(region):
			pulse[region] = maxf(pulse.get(region, 0.0), 1.0 - (now - p["t0"]) / field.LOCK_PULSE)
	var c_pen := Palette.c("pen_locked")
	var c_pool := Palette.c("pool")
	for region: int in pulse:
		var color := c_pen.lerp(c_pen.lightened(0.45), pulse[region])
		var pool_color := color.lerp(c_pool, 0.45)
		for i in (_locked_cells[region] as PackedInt32Array):
			var c := pool_color if _pools[i] == 1 else color
			var o := i * STRIDE
			buffer[o + 12] = c.r
			buffer[o + 13] = c.g
			buffer[o + 14] = c.b
	_cells.multimesh.buffer = buffer


static func _set_height(buffer: PackedFloat32Array, o: int, height: float) -> void:
	buffer[o + 5] = height
	buffer[o + 7] = height * 0.5


static func _set_cell(buffer: PackedFloat32Array, o: int, height: float, color: Color) -> void:
	_set_height(buffer, o, height)
	buffer[o + 12] = color.r
	buffer[o + 13] = color.g
	buffer[o + 14] = color.b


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
	_shards = _shards.filter(func(s: Dictionary) -> bool: return now - float(s["t0"]) < float(s["life"]))
	var multimesh := _shard_mesh.multimesh
	multimesh.instance_count = _shards.size()
	_shard_mesh.visible = not _shards.is_empty()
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
	while _halves.size() < board.halves.size():
		var mesh := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3.ONE
		mesh.mesh = box
		mesh.material_override = Materials.stripe()
		add_child(mesh)
		_halves.append(mesh)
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
		material.set_shader_parameter("albedo", field._half_color(half))
		material.set_shader_parameter("stripe", Palette.c("stripe"))
		material.set_shader_parameter("dir", Vector2(half.direction).normalized())
		material.set_shader_parameter("scroll", scroll)
	_sync_crews(board)


## A crew member in the half's parka, digging at each growing tip.
func _sync_crews(board: Board) -> void:
	while _crews.size() < board.halves.size():
		_crews.append(_new_sprite())
	for i in _crews.size():
		var crew := _crews[i]
		crew.visible = i < board.halves.size() and board.halves[i].is_growing()
		if not crew.visible:
			continue
		var half := board.halves[i]
		var tip := Vector2(half.origin) + Vector2(0.5, 0.5) + Vector2(half.direction) * half.length
		var target := maxf(half.target_length(board.grid), 0.01)
		var height := IsoProjection.BLOCK_HEIGHT * lerpf(HALF_START, 1.0, clampf(half.length / target, 0.0, 1.0))
		var material := crew.material_override as ShaderMaterial
		material.set_shader_parameter("picture", Sprites.texture("crew", field._half_color(half)))
		material.set_shader_parameter("flip", _faces_left(Vector2(half.direction)))
		var dig := 0.0 if field._reduced() else absf(sin(field._now * 10.0 + i)) * 0.06
		_place(crew, Vector3(tip.x, height + dig, tip.y), CREW_HEIGHT, 0.3)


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
	var key := "%d %d" % [board.get_instance_id(), grid.open_count()]
	if key == _decor_key or not field._sweep.is_empty():
		return
	_decor_key = key
	# Each igloo (Grid) stands at its block's top-left cell, centred on the 2 × 2 block; other
	# decor keeps clear of them.
	var spots: Array[Vector2i] = grid.igloos.duplicate()
	for y in range(3, grid.height - 3):
		for x in range(3, grid.width - 3):
			var spot_hash := ((x * 73856093) ^ (y * 19349663)) & 0x7fffffff
			if spot_hash % 19 != 0:
				continue
			var cell := Vector2i(x, y)
			if not _snow_around(grid, cell, 2):
				continue
			var crowded := false
			for other in spots:
				if absi(other.x - x) + absi(other.y - y) < 6:
					crowded = true
					break
			if not crowded:
				spots.append(cell)
	for cell: Vector2i in _decor.keys():
		if cell not in spots:
			_decor[cell].queue_free()
			_decor.erase(cell)
	for cell in spots:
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


func _snow_around(grid: Grid, cell: Vector2i, reach: int) -> bool:
	for dy in range(-reach, reach + 1):
		for dx in range(-reach, reach + 1):
			var near := cell + Vector2i(dx, dy)
			if not grid.is_filled(near) or grid.is_water(near) or grid.is_berg(near):
				return false  # never on a drifting berg, which moves off
	return true


## A picture that faces the camera (in the shader, so it shares the board's FLAT shader rather
## than compiling a Sprite3D's own), standing on its bottom edge.
func _new_sprite() -> MeshInstance3D:
	var quad := QuadMesh.new()
	quad.center_offset = Vector3(0.0, 0.5, 0.0)
	var sprite := MeshInstance3D.new()
	sprite.mesh = quad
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
		creature.face(ball.velocity, 0.0 if frozen else dt, fresh or reduced)
		var still := frozen or reduced or ball.is_still()
		creature.animate(now, dt, ball.velocity.length() * ball.pace / (ball.radius * CREATURE_SIZE), still)
		var locked: bool = field._shows_locked(ball.locked)
		var tint := Color(0.78, 0.95, 0.85) if locked else Color.WHITE
		if frozen:
			tint = tint * Color(0.72, 0.86, 1.0)
		creature.set_tint(tint)
		var r := ball.radius
		_shadows[i].transform = Transform3D(Basis.from_scale(Vector3.ONE * r * 2.8), Vector3(ball.position.x, IsoProjection.TILE_HEIGHT + 0.005, ball.position.y))
		(_shadows[i].material_override as ShaderMaterial).set_shader_parameter("albedo", Color(0.06, 0.18, 0.32, 0.22 if locked else 0.34))
