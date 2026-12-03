extends Node3D
## The game's 3D board: the ice floor, filled cells as low snow blocks (the border and the
## floe shape's ridges a little taller and darker), growing walls with a
## crew digging at each tip, the creatures (Sprites) and decor on captured snow, under a
## fixed orthographic camera (see IsoProjection). It only reads the field's board and effects
## state; field.gd still steps the board and draws the HUD, meters, marks and effects on top.
## The creatures are 3D models (Creature) that turn to face the way they slide; the decor (Decor:
## igloos, flags, pines, polar bears, boulders) are 3D models too. The floe floats in a sea of
## pack ice (Sea): scenery around the board, never part of it.
## Design notes: docs/plan-iso.md.

const STRIPE_SHADER := """
shader_type spatial;
uniform vec4 color : source_color;
uniform vec4 stripe : source_color;
uniform vec2 dir;
uniform float scroll;
uniform float period = 0.4;
varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float s = fract((dot(world.xz, dir) - scroll) / period);
	vec3 c = color.rgb;
	if (s < 0.5) {
		c = mix(c, stripe.rgb, stripe.a);
	}
	ALBEDO = c;
	EMISSION = color.rgb * 0.35;
}
"""

## Stripes move outward this fast, in cells per second.
const STRIPE_SPEED := 0.9
## The lowest a growing wall stands, as a share of BLOCK_HEIGHT, when it has just started.
const HALF_START := 0.35

var field: Node2D

var _camera: Camera3D
var _environment: Environment
var _cells: MultiMeshInstance3D
var _cells_signature := ""
var _stripe_shader: Shader
var _halves: Array[MeshInstance3D] = []
var _crews: Array[Sprite3D] = []
var _balls: Array[Creature] = []
var _last_now := 0.0
var _shadows: Array[MeshInstance3D] = []
var _shadow_material: StandardMaterial3D
## Cell to the decor standing on it.
var _decor := {}
var _decor_key := ""
var _sea: Sea

## Creatures are modelled with the ball's radius as one unit, and drawn this much larger so
## they read at the fitted zoom (the shadow shows the true size).
const CREATURE_SIZE := 1.3
## Drawn heights, in cells.
const CREW_HEIGHT := 1.5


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
	var cell_material := StandardMaterial3D.new()
	cell_material.vertex_color_use_as_albedo = true
	cell_material.vertex_color_is_srgb = true
	box.material = cell_material
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.mesh = box
	_cells = MultiMeshInstance3D.new()
	_cells.multimesh = multimesh
	add_child(_cells)

	_stripe_shader = Shader.new()
	_stripe_shader.code = STRIPE_SHADER
	# A soft shadow on the ice under each creature pins it to the floor.
	_shadow_material = StandardMaterial3D.new()
	_shadow_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_shadow_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_shadow_material.albedo_texture = field._glow_texture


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
	_sync_decor(board)
	_sync_halves(board)
	_sync_balls(board)


## Every cell as one box in a MultiMesh: filled cells are blocks, open ones thin floor tiles
## (inset when the grid shows, so the flank's top shows between them as the grid's lines) and
## water nothing (scaled to nothing, so the sea shows through).
func _build_cells(board: Board) -> void:
	var grid := board.grid
	var regions := board.regions
	var multimesh := _cells.multimesh
	var count := grid.width * grid.height
	if multimesh.instance_count != count:
		multimesh.instance_count = count
	var now: float = field._now
	var reduced: bool = field._reduced()
	var show_grid: bool = Settings.value("show_grid")
	var inset := 0.92 if show_grid else 1.0

	var locked := {}
	for pen in board.pens:
		if field._shows_locked(pen.locked):
			locked[pen.region] = true
	var pulse := {}
	for p in field._pulses:
		var region := regions.region_at(p["cell"])
		if region != Grid.Regions.NONE:
			pulse[region] = maxf(pulse.get(region, 0.0), 1.0 - (now - p["t0"]) / field.LOCK_PULSE)

	var c_open := Palette.c("open")
	var c_pool := Palette.c("pool")
	var c_filled := Palette.c("filled")
	var c_border := Palette.c("filled").darkened(0.15)
	var c_pen := Palette.c("pen_locked")
	var c_sweep := Palette.c("filled_rim").lightened(0.2)
	var sweep: Dictionary = field._sweep
	var done: Array[Vector2i] = []
	var buffer := PackedFloat32Array()
	buffer.resize(count * 16)
	var i := 0
	for y in grid.height:
		for x in grid.width:
			var cell := Vector2i(x, y)
			# The border and the floe shape's ridges: filled from the start, never captured.
			var border := grid.is_fixed(cell)
			var height := IsoProjection.TILE_HEIGHT
			var side := inset
			var color := c_open
			if grid.is_filled(cell):
				height = IsoProjection.BORDER_HEIGHT if border else IsoProjection.BLOCK_HEIGHT
				side = 1.0
				color = c_border if border else c_filled
				if sweep.has(cell):
					var t: float = now - sweep[cell]
					var k: float = t / field.SWEEP_FADE
					if t < 0.0:
						height = IsoProjection.TILE_HEIGHT
						side = inset
						color = c_open
					elif k >= 1.0:
						done.append(cell)
					else:
						color = c_sweep.lerp(c_filled, k)
						if not reduced:
							# Captured space rises out of the floor.
							height = lerpf(IsoProjection.TILE_HEIGHT, height, 1.0 - pow(1.0 - k, 3.0))
			else:
				var region := regions.region_at(cell)
				if grid.is_pool(cell):
					color = c_pool
				if locked.has(region):
					color = c_pen.lerp(c_pen.lightened(0.45), pulse.get(region, 0.0))
					if grid.is_pool(cell):
						color = color.lerp(c_pool, 0.45)
			if grid.is_water(cell):
				side = 0.0
				height = 0.0
			var o := i * 16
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
			i += 1
	multimesh.buffer = buffer
	for cell in done:
		sweep.erase(cell)


func _sync_halves(board: Board) -> void:
	while _halves.size() < board.halves.size():
		var mesh := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = Vector3.ONE
		mesh.mesh = box
		var material := ShaderMaterial.new()
		material.shader = _stripe_shader
		mesh.material_override = material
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
		mesh.transform = Transform3D(Basis.from_scale(Vector3(rect.size.x, height, rect.size.y)),
			Vector3(rect.get_center().x, height * 0.5, rect.get_center().y))
		var material := mesh.material_override as ShaderMaterial
		material.set_shader_parameter("color", field._half_color(half))
		material.set_shader_parameter("stripe", Palette.c("stripe"))
		material.set_shader_parameter("dir", Vector2(half.direction))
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
		crew.texture = Sprites.texture("crew", field._half_color(half))
		crew.flip_h = _faces_left(Vector2(half.direction))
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
	var spots: Array[Vector2i] = []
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
			var decor := Decor.for_cell(cell)
			var top := IsoProjection.BORDER_HEIGHT if grid.is_fixed(cell) else IsoProjection.BLOCK_HEIGHT
			decor.position = Vector3(cell.x + 0.5, top, cell.y + 0.5)
			add_child(decor)
			_decor[cell] = decor


func _snow_around(grid: Grid, cell: Vector2i, reach: int) -> bool:
	for dy in range(-reach, reach + 1):
		for dx in range(-reach, reach + 1):
			var near := cell + Vector2i(dx, dy)
			if not grid.is_filled(near) or grid.is_water(near):
				return false
	return true


func _new_sprite() -> Sprite3D:
	var sprite := Sprite3D.new()
	sprite.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sprite.shaded = false
	sprite.alpha_cut = SpriteBase3D.ALPHA_CUT_OPAQUE_PREPASS
	sprite.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	add_child(sprite)
	return sprite


## Stands a sprite with its feet at `foot` (board space: x, height, y), `height` cells tall,
## drawn `lift` cells toward the camera.
func _place(sprite: Sprite3D, foot: Vector3, height: float, lift: float) -> void:
	var pixels := float(sprite.texture.get_height())
	sprite.pixel_size = height / pixels
	sprite.offset = Vector2(0.0, pixels * 0.5)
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
		if i >= _balls.size() or _balls[i].kind != ball.kind:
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
		var still := frozen or reduced
		creature.animate(now, dt, ball.velocity.length() / (ball.radius * CREATURE_SIZE), still)
		var locked: bool = field._shows_locked(ball.locked)
		var tint := Color(0.78, 0.95, 0.85) if locked else Color.WHITE
		if frozen:
			tint = tint * Color(0.72, 0.86, 1.0)
		creature.set_tint(tint)
		var r := ball.radius
		_shadows[i].transform = Transform3D(Basis.from_scale(Vector3.ONE * r * 2.8), Vector3(ball.position.x, IsoProjection.TILE_HEIGHT + 0.005, ball.position.y))
		(_shadows[i].material_override as StandardMaterial3D).albedo_color = Color(0.06, 0.18, 0.32, 0.22 if locked else 0.34)
