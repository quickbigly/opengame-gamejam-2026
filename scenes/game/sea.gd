class_name Sea
extends Node3D
## The sea around the floe (iso_board.gd): open water full of pack ice. The water is paler
## near the floe, with light shifting through it and foam lapping at every edge; small floes
## drift and bob, some with seals or penguins resting on them; fish schools pass under the
## surface; gulls cross overhead with their shadows on the water; snow falls; now and then a whale
## breaches, a pod of orcas swims past and ice cracks far off (SeaLife's timetable). It is scenery
## only: nothing here touches the board's rules, the picking or the HUD.
##
## The layout is seeded, so the same floes are always in the same places. Motion runs on the
## field's effect clock. Reduced motion holds the water, ice and fish still, and stops the
## gulls, the snow, the whale and the orcas.
##
## World space as in IsoProjection: x along the grid's columns, z along its rows, one unit a
## cell, the floe's floor at y = 0.
##
## The floe follows the board's outline (set_floe): its icy flank stands under every cell that
## isn't water, and the water's paleness and foam are measured from that outline (a distance
## field, worked out once per shape). The pack ice keeps clear of the whole rectangle, so it
## stays put whatever the shape.

## The water's surface: the floe stands this far out of it.
const LEVEL := -0.5
## The floe's footprint, in cells.
const FLOE := Vector2(48, 32)
## The shore distance field reaches this far past the footprint, in cells: past it, the water
## is as far from the floe as the colour ever shows.
const SHORE_MARGIN := 48
## How far the water plane reaches from the floe's centre, each way.
const WATER_REACH := 220.0

## Pack ice is scattered over this rect (cells) and keeps MARGIN clear of the floe, drift included.
const SPREAD := Rect2(-64, -64, 176, 160)
const MARGIN := 2.0
## One floe per this many square cells of sea, at most; the layout gives up after FLOE_TRIES.
const SEA_PER_FLOE := 120.0
const FLOE_TRIES := 2000
const FLOE_RADIUS := Vector2(1.1, 4.6)
## How far a floe drifts from its home (cells, along x and z), and how wide its foam skirt is.
const DRIFT := Vector2(0.7, 0.45)
## The floes move in this many turns (see sync()).
const FLOE_SLICES := 10
const SKIRT := 1.0
const LAYOUT_SEED := 20261202
## The layout's bucket size (see layout()): more than twice the widest floe's reach plus the
## widest gap between floes.
const LAYOUT_BUCKET := 20.0

const SEAL_SIZE := 1.0
const PENGUIN_SIZE := 0.24

## Gulls fly this high (cells) and fast (cells a second), a flock every period on each route.
const GULL_HEIGHT := 6.5
const GULL_SPEED := 6.5
const GULL_PATH := 130.0
const GULL_PERIODS := [23.0, 37.0]
const GULL_SIZE := 1.4

## Fish schools: [centre, radii, seconds per loop (negative: the other way round), fish].
const SCHOOLS := [
	[Vector2(24, 16), Vector2(32, 24), 70.0, 9],
	[Vector2(-13, 13), Vector2(7, 4.5), 26.0, 7],
	[Vector2(61, 22), Vector2(5.5, 8.0), -31.0, 7],
]
const FISH_SIZE := Vector2(1.4, 0.62)

const SNOW_AMOUNT := 700
## How snow falls with no wind, and how far sideways a strong wind blows it for each cell it falls.
const SNOW_FALL := Vector3(0.24, -0.96, 0.1)
const SNOW_BLOW := 1.3
## How far a thick haze (StageTable.weather) pulls the sea toward the fog's colour, far and near.
const HAZE_FAR := 0.75
const HAZE_NEAR := 0.35
const SNOW_LIFETIME := 9.0
const SNOW_HEIGHT := 12.0
## How far across the square of falling snow is, centred on what the camera looks at.
const SNOW_BOX := 110.0

const ICE_TOP := Color("#dcedf5")
const ICE_RIM := Color("#b9d7e5")
const ICE_SIDE := Color("#7fb0c6")
const SEAL := Color("#7b8794")
const SEAL_LIGHT := Color("#a3adb8")
const SEAL_DARK := Color("#5d6773")
const GULL_WHITE := Color("#f6f9fb")
const GULL_GREY := Color("#c3ced8")
const GULL_TIP := Color("#2a2f3a")
const BEAK := Color("#f2c14e")
const EYE := Color("#0c1018")
## The glacier front's cliffs (how far behind the floe they stand, and their ice) and the aurora's
## ribbons.
const GLACIER_GAP := 12.0
const GLACIER_FACE := Color("#cfe6f2")
const GLACIER_DEEP := Color("#6fa6c8")
const GLACIER_SNOW := Color("#f7fbfd")
const AURORA_GREEN := Color("#6dffb8")
const AURORA_VIOLET := Color("#b78cff")
const WHALE_BACK := Color("#3b4656")
const WHALE_BELLY := Color("#c7d1da")
const ORCA_BLACK := Color("#15181f")
const ORCA_WHITE := Color("#eef3f6")
## The whale's splash: how wide it spreads (cells) and how long it lasts (seconds).
const SPLASH_SIZE := 7.0
const SPLASH_TIME := 1.4
## Room a whale or a fin keeps from the pack ice, in cells; the pack ice is bucketed in squares
## of ICE_BUCKET cells so that check stays cheap.
const LIFE_ROOM := 3.0
const ICE_BUCKET := 8.0

## Shore distance fields by grid shape and size, made once each.
static var _shores := {}

## Each floe: {node, home (Vector2), yaw, phase, speed (Vector2), seals: [[neck, phase]]}.
var _floes: Array[Dictionary] = []
var _water: MeshInstance3D
var _water_material: ShaderMaterial
var _skirt_material: ShaderMaterial
var _fish: MultiMeshInstance3D
## Per route: [{body, wings: [Node3D, Node3D], shadow}].
var _gulls: Array = []
var _snow: MultiMeshInstance3D
var _snow_material: ShaderMaterial
var _flank: MultiMeshInstance3D
var _flank_material: ShaderMaterial
## The board's grid the floe follows (null: the plain rectangle).
var _grid: Grid
var _floe_key := ""


## The weather (StageTable.weather) and the board's wind (cells; zero when still).
var _weather := StageTable.WEATHER_PLAIN.duplicate()
var _wind := Vector2.ZERO
var _fall := Vector3.ZERO
## What the water's colours were last set for (see sync).
var _look := []
## Which schools of fish move this frame (see _sync_fish).
var _fish_turn := 0
## Which half of the floes sync() moves this frame.
var _parity := 0
## The Endless biome shown (Palette.biome): the glacier front's ice cliffs behind the floe, the
## aurora field's glowing ribbons on the water; pack ice is the plain sea. Built on first use.
var _biome := ""
var _glacier: Node3D
var _aurora: Node3D
var _aurora_materials: Array[ShaderMaterial] = []
## Sea life (SeaLife): the whale and its splash, the orcas' fins, the pack ice by bucket
## (Vector2i to [[home, reach]]), and the clock the last sounds were checked at.
var _whale: Node3D
var _splash: MeshInstance3D
var _splash_material: ShaderMaterial
var _fins: Array[Node3D] = []
var _ice_buckets := {}
var _heard_at := -1.0
## The breach and pod of the current passes (SeaLife), worked out once a pass; the next sound due.
var _whale_index := -999999
var _breach := {}
var _pod_index := -999999
var _pod := {}
var _next_sound := {}
var _sound_seen := true
## Whether sea life may be heard (in play, not the title or a menu); set by IsoBoard.
var sounds := false


func _ready() -> void:
	_build_water()
	_build_floe_base()
	# No set_floe() here: the board's own grid comes with the first sync (IsoBoard), and the sea
	# isn't seen before it; shaping the plain rectangle first cost the web build's load 190 ms at
	# the weak-laptop speed, thrown away on the title's first frame.
	_skirt_material = Materials.skirt()
	for floe in layout():
		_add_floe(floe)
	_build_fish()
	_build_gulls()
	_build_snow()
	_build_life()


## Moves everything to the clock `now`; `target` is the floor point the camera is centred on.
func sync(now: float, reduced: bool, target: Vector3) -> void:
	var t := 0.0 if reduced else now
	var haze: float = _weather["haze"]
	# The colours change only with the palette, the time of day and the weather: each material
	# update costs on the web, so they're set only then.
	var look := [Palette.colorblind, Palette.biome, Palette.day, haze]
	if look != _look:
		_look = look
		var fog := Color(Palette.c("fog"), 1.0)
		_water_material.set_shader_parameter("near", Palette.c("sea_near").lerp(fog, haze * HAZE_NEAR))
		_water_material.set_shader_parameter("far", Palette.c("sea_far").lerp(fog, haze * HAZE_FAR))
		_water_material.set_shader_parameter("foam", Palette.c("foam"))
		_flank_material.set_shader_parameter("top", Palette.c("grid_line"))
		_skirt_material.set_shader_parameter("foam", Color(Palette.c("foam"), 0.8))
	_water_material.set_shader_parameter("time", t)
	_skirt_material.set_shader_parameter("time", t)
	# Pack ice drifts slowly (a tenth of a cell a second at most): a tenth of the floes move each
	# frame, in turn, so each moves a fraction of a pixel at a time even at 30 frames a second.
	# With 200 floes this loop was over a millisecond a frame on the web at the weak-laptop speed.
	# Held still (reduced motion), every floe goes straight to its place.
	_parity = (_parity + 1) % FLOE_SLICES
	for i in range(0 if reduced else _parity, _floes.size(), 1 if reduced else FLOE_SLICES):
		var floe: Dictionary = _floes[i]
		var node: Node3D = floe["node"]
		var p: float = floe["phase"]
		var speed: Vector2 = floe["speed"]
		var home: Vector2 = floe["home"]
		node.position = Vector3(home.x + sin(t * speed.x + p) * DRIFT.x, LEVEL + sin(t * 0.9 + p) * 0.025,
			home.y + cos(t * speed.y + p * 1.7) * DRIFT.y)
		node.rotation.y = float(floe["yaw"]) + sin(t * 0.05 + p) * 0.06
		for seal: Array in floe["seals"]:
			var lift := pow(maxf(0.0, sin(t * 0.3 + float(seal[1]))), 4.0)
			(seal[0] as Node3D).rotation.z = 0.08 + 0.45 * lift
	set_biome(Palette.biome if Palette.biome != "" else ("aurora" if Palette.aurora_out() else ""))
	if _aurora and _aurora.visible:
		# The ribbons breathe slowly (one a frame, in turn, which is plenty for so slow a
		# breath); held at their middle brightness under reduced motion.
		var i := _parity % _aurora_materials.size()
		var color: Color = AURORA_GREEN if i != 1 else AURORA_VIOLET
		color.a = 0.5 + (0.0 if reduced else 0.18 * sin(now * 0.4 + i * 1.3))
		_aurora_materials[i].set_shader_parameter("albedo", color)
	_sync_fish(t)
	_sync_gulls(now, reduced)
	_sync_life(now, reduced)
	_snow.visible = not reduced
	_snow_material.set_shader_parameter("time", t)
	_snow_material.set_shader_parameter("fall_centre", Vector2(target.x, target.z))


## Sets the weather: how many flakes fall, which way they blow, how hazy the sea is.
func set_weather(weather: Dictionary, wind: Vector2) -> void:
	_weather = weather
	_wind = wind if weather.get("windy", false) else Vector2.ZERO
	var flakes := int(SNOW_AMOUNT * clampf(float(weather.get("snow", 0.0)), 0.0, 1.0))
	if _snow.multimesh.visible_instance_count != flakes:
		_snow.multimesh.visible_instance_count = flakes
	var blow := _wind.normalized() * SNOW_BLOW if _wind != Vector2.ZERO else Vector2.ZERO
	var fall := SNOW_FALL + Vector3(blow.x, 0.0, blow.y)
	if fall != _fall:
		_fall = fall
		_snow_material.set_shader_parameter("fall_dir", fall)


# --- Biomes -----------------------------------------------------------------------------------

## Shows a biome's scenery ("", "pack", "glacier" or "aurora"). The glacier's cliffs stand where
## some pack floes drift, so those hide while it shows.
func set_biome(id: String) -> void:
	if id == _biome:
		return
	_biome = id
	if id == "glacier" and _glacier == null:
		_build_glacier()
	if id == "aurora" and _aurora == null:
		_build_aurora()
	if _glacier:
		_glacier.visible = id == "glacier"
	if _aurora:
		_aurora.visible = id == "aurora"
	for floe in _floes:
		var home: Vector2 = floe["home"]
		(floe["node"] as Node3D).visible = id != "glacier" or not _behind_floe(home, 6.0)


## Whether a sea point is in the band behind the floe (its far sides, low x or low z), within
## `margin` of where the glacier stands.
static func _behind_floe(at: Vector2, margin: float) -> bool:
	return at.x < -GLACIER_GAP + margin or at.y < -GLACIER_GAP + margin


## The glacier front: a wall of ice cliffs along the floe's far sides, jagged and banded.
func _build_glacier() -> void:
	_glacier = Node3D.new()
	add_child(_glacier)
	var mesh := MeshInstance3D.new()
	mesh.mesh = _cached("glacier", func() -> ArrayMesh:
		var b := Creature.Builder.new()
		var rng := RandomNumberGenerator.new()
		rng.seed = LAYOUT_SEED + 7
		for side in 2:
			var along := -70.0
			while along < 110.0:
				var w := rng.randf_range(3.0, 7.0)
				var h := rng.randf_range(4.0, 10.0)
				var deep := rng.randf_range(4.0, 7.0)
				var at := along + w * 0.5
				var out := -GLACIER_GAP - deep * 0.5 - rng.randf_range(0.0, 2.5)
				var centre := Vector3(at, LEVEL + h * 0.5, out) if side == 0 else Vector3(out, LEVEL + h * 0.5, at)
				var size := Vector3(w, h, deep) if side == 0 else Vector3(deep, h, w)
				b.box(centre, size, GLACIER_FACE.lerp(GLACIER_DEEP, rng.randf() * 0.5))
				# A snow cap and a blue band of old ice on each block.
				b.box(centre + Vector3(0.0, h * 0.5 + 0.25, 0.0), size * Vector3(0.95, 0.0, 0.95) + Vector3(0.0, 0.5, 0.0), GLACIER_SNOW)
				b.box(centre - Vector3(0.0, h * 0.2, 0.0), size * Vector3(1.02, 0.12, 1.02), GLACIER_DEEP)
				along += w + rng.randf_range(-0.6, 0.4)
		return b.mesh())
	mesh.material_override = _lit_material()
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_glacier.add_child(mesh)


## The aurora field: long ribbons of green and violet light lying on the water round the floe.
func _build_aurora() -> void:
	_aurora = Node3D.new()
	add_child(_aurora)
	var gradient := Gradient.new()
	gradient.set_color(0, Color(1, 1, 1, 0))
	gradient.set_color(1, Color(1, 1, 1, 0))
	gradient.add_point(0.5, Color(1, 1, 1, 1))
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.fill_from = Vector2(0.0, 0.0)
	texture.fill_to = Vector2(0.0, 1.0)
	texture.width = 4
	texture.height = 64
	var ribbons := [[AURORA_GREEN, 9.0, 0.0], [AURORA_VIOLET, 15.0, 1.7], [AURORA_GREEN, 22.0, 3.1]]
	for ribbon in ribbons:
		var material := Materials.picture(texture, Color(ribbon[0], 0.5))
		_aurora_materials.append(material)
		var mesh := MeshInstance3D.new()
		mesh.mesh = _ribbon_mesh(ribbon[1], ribbon[2])
		mesh.material_override = material
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_aurora.add_child(mesh)


## One ribbon: a band about 3 cells wide that winds round the floe `away` cells out; its UV.y runs
## across it, for the soft-edged texture.
static func _ribbon_mesh(away: float, phase: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var centre := FLOE * 0.5
	var steps := 96
	var points: Array[Vector3] = []
	var outs: Array[Vector3] = []
	for i in steps + 1:
		var a := TAU * i / steps
		var r := Vector2(FLOE.x * 0.5 + away, FLOE.y * 0.5 + away) * (1.0 + 0.08 * sin(a * 3.0 + phase))
		var p := centre + Vector2(cos(a), sin(a)) * r
		var n := Vector2(cos(a), sin(a))
		var width := 1.5 + 0.8 * sin(a * 5.0 + phase * 2.0)
		points.append(Vector3(p.x, LEVEL + 0.04, p.y))
		outs.append(Vector3(n.x, 0.0, n.y) * width)
	for i in steps:
		var a0 := points[i] - outs[i]
		var a1 := points[i] + outs[i]
		var b0 := points[i + 1] - outs[i + 1]
		var b1 := points[i + 1] + outs[i + 1]
		for v in [[a0, 0.0], [a1, 1.0], [b1, 1.0], [a0, 0.0], [b1, 1.0], [b0, 0.0]]:
			st.set_uv(Vector2(0.5, v[1]))
			st.add_vertex(v[0])
	return st.commit()


# --- Layout -----------------------------------------------------------------------------------

## Where the pack ice goes: [{at (Vector2), radius, shape, yaw, phase, speed, riders}], the same
## every time. `riders` is "seals", "penguins" or "".
static func layout() -> Array[Dictionary]:
	var rng := RandomNumberGenerator.new()
	rng.seed = LAYOUT_SEED
	var target := int((SPREAD.get_area() - FLOE.x * FLOE.y) / SEA_PER_FLOE)
	var floes: Array[Dictionary] = []
	# Floes placed so far by bucket, LAYOUT_BUCKET cells square: two floes can only crowd each
	# other from neighbouring buckets (the widest reach twice, plus the widest gap, is less than a
	# bucket), so a try looks at those alone. Checking every floe cost the web build's load about
	# 180 ms at the weak-laptop speed; the layout is the same.
	var buckets := {}
	for i in FLOE_TRIES:
		if floes.size() >= target:
			break
		var radius := lerpf(FLOE_RADIUS.x, FLOE_RADIUS.y, pow(rng.randf(), 1.8))
		var at := Vector2(rng.randf_range(SPREAD.position.x, SPREAD.end.x), rng.randf_range(SPREAD.position.y, SPREAD.end.y))
		if clear_of_floe(at) < reach(radius) + MARGIN:
			continue
		var gap := rng.randf_range(1.0, 5.0)
		var crowded := false
		var bucket := Vector2i((at / LAYOUT_BUCKET).floor())
		for dy in range(-1, 2):
			for dx in range(-1, 2):
				for other: Dictionary in buckets.get(bucket + Vector2i(dx, dy), []):
					if (other["at"] as Vector2).distance_to(at) < reach(radius) + reach(float(other["radius"])) + gap:
						crowded = true
						break
				if crowded:
					break
			if crowded:
				break
		if crowded:
			continue
		var riders := ""
		var roll := rng.randf()
		if radius >= 1.9 and roll < 0.4:
			riders = "seals"
		elif radius >= 2.1 and roll < 0.7:
			riders = "penguins"
		var placed := {"at": at, "radius": radius, "shape": rng.randi() % 1000, "yaw": rng.randf() * TAU,
			"phase": rng.randf() * TAU, "speed": Vector2(rng.randf_range(0.05, 0.11), rng.randf_range(0.04, 0.09)),
			"riders": riders}
		floes.append(placed)
		if not buckets.has(bucket):
			buckets[bucket] = []
		(buckets[bucket] as Array).append(placed)
	return floes


## How far a floe of `radius` reaches from its home: its widest outline, its foam and its drift.
static func reach(radius: float) -> float:
	return radius * 1.2 + SKIRT + DRIFT.x


## A point's distance from the floe's footprint (0 on or inside it).
static func clear_of_floe(at: Vector2) -> float:
	return at.distance_to(Vector2(clampf(at.x, 0.0, FLOE.x), clampf(at.y, 0.0, FLOE.y)))


# --- The water and the floe's flank -----------------------------------------------------------

func _build_water() -> void:
	_water = MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE * WATER_REACH * 2.0
	_water.mesh = plane
	_water.position = Vector3(FLOE.x * 0.5, LEVEL, FLOE.y * 0.5)
	_water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_water_material = Materials.water()
	_water_material.set_shader_parameter("floe", FLOE)
	_water.material_override = _water_material
	add_child(_water)


## The floe's icy flank, from the floor down into the water: one box per cell, set by set_floe.
## Its top shows between the floor tiles as the grid's lines.
func _build_floe_base() -> void:
	var box := BoxMesh.new()
	box.size = Vector3.ONE
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = box
	_flank_material = Materials.flank(Palette.c("grid_line"), ICE_SIDE.lightened(0.1))
	_flank = MultiMeshInstance3D.new()
	_flank.multimesh = multimesh
	_flank.material_override = _flank_material
	_flank.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_flank)


## Shapes the floe to a board's grid: the flank under every cell that isn't water, and the
## water's shore. null is the plain rectangle. Cheap when the shape hasn't changed.
func set_floe(grid: Grid) -> void:
	if grid == null:
		grid = Grid.new(int(FLOE.x), int(FLOE.y))
	_grid = grid
	var key := "%s %d %d %d" % [grid.shape, grid.width, grid.height, grid.water_version]
	if key == _floe_key:
		return
	_floe_key = key
	# Written as the whole buffer: setting the boxes one by one read it back from the GPU first
	# on the web.
	var buffer := flank_buffer(grid)
	var multimesh := _flank.multimesh
	multimesh.instance_count = buffer.size() / 12
	multimesh.buffer = buffer
	_water_material.set_shader_parameter("shore", shore_texture(grid))
	_water_material.set_shader_parameter("shore_rect", Vector4(-SHORE_MARGIN, -SHORE_MARGIN,
		grid.width + SHORE_MARGIN * 2, grid.height + SHORE_MARGIN * 2))


## The flank's MultiMesh buffer: a box under every cell that isn't water, from just above the
## floor (where the grid lines show) down into the water, scaled 1.012 high with its centre 0.504
## down; each box its transform's three rows (basis row, then origin), as MultiMesh.buffer has it.
static func flank_buffer(grid: Grid) -> PackedFloat32Array:
	var buffer := PackedFloat32Array()
	for y in grid.height:
		for x in grid.width:
			if not grid.is_water(Vector2i(x, y)):
				buffer.append_array([1.0, 0.0, 0.0, x + 0.5, 0.0, 1.012, 0.0, -0.504, 0.0, 0.0, 1.0, y + 0.5])
	return buffer


## Whether a point on the board (cells) is on the floe rather than in the water.
func on_floe(at: Vector2) -> bool:
	if _grid == null:
		return clear_of_floe(at) == 0.0
	return not _grid.is_water(Vector2i(floori(at.x), floori(at.y)))


## How far each cell around the grid is from the floe, in cells (0 or less on it), one texel a
## cell with SHORE_MARGIN cells all round. Cached by shape and size.
static func shore_texture(grid: Grid) -> ImageTexture:
	var key := "%s %d %d %d" % [grid.shape, grid.width, grid.height, grid.water_version]
	if _shores.has(key):
		return _shores[key]
	var w := grid.width + SHORE_MARGIN * 2
	var h := grid.height + SHORE_MARGIN * 2
	var far := 1e20
	var squared := PackedFloat64Array()
	squared.resize(w * h)
	for y in h:
		for x in w:
			var on := not grid.is_water(Vector2i(x - SHORE_MARGIN, y - SHORE_MARGIN))
			squared[y * w + x] = 0.0 if on else far
	# Exact squared distance between cell centres, a row pass then a column pass.
	var line := PackedFloat64Array()
	for y in h:
		line.resize(w)
		for x in w:
			line[x] = squared[y * w + x]
		line = _distance_1d(line)
		for x in w:
			squared[y * w + x] = line[x]
	for x in w:
		line.resize(h)
		for y in h:
			line[y] = squared[y * w + x]
		line = _distance_1d(line)
		for y in h:
			squared[y * w + x] = line[y]
	var image := Image.create_empty(w, h, false, Image.FORMAT_RH)
	for y in h:
		for x in w:
			# Centre to centre, less half a cell: about the distance from the floe's edge. The
			# floe's own cells read -0.5, so the edge between them interpolates to 0.
			image.set_pixel(x, y, Color(sqrt(squared[y * w + x]) - 0.5, 0.0, 0.0))
	var texture := ImageTexture.create_from_image(image)
	_shores[key] = texture
	return texture


## One-dimensional squared distance transform (Felzenszwalb and Huttenlocher): for each index,
## the least of f[q] + (index − q)² over q.
static func _distance_1d(f: PackedFloat64Array) -> PackedFloat64Array:
	var n := f.size()
	var result := PackedFloat64Array()
	result.resize(n)
	var hull := PackedInt32Array()
	hull.resize(n)
	var bounds := PackedFloat64Array()
	bounds.resize(n + 1)
	var k := 0
	bounds[0] = -INF
	bounds[1] = INF
	for q in range(1, n):
		var s := ((f[q] + q * q) - (f[hull[k]] + hull[k] * hull[k])) / (2.0 * q - 2.0 * hull[k])
		while s <= bounds[k]:
			k -= 1
			s = ((f[q] + q * q) - (f[hull[k]] + hull[k] * hull[k])) / (2.0 * q - 2.0 * hull[k])
		k += 1
		hull[k] = q
		bounds[k] = s
		bounds[k + 1] = INF
	k = 0
	for q in n:
		while bounds[k + 1] < q:
			k += 1
		result[q] = (q - hull[k]) * (q - hull[k]) + f[hull[k]]
	return result


# --- Pack ice ---------------------------------------------------------------------------------

## One surface's arrays (as Creature.Builder keeps them on its meshes) as a Mesh that SurfaceTool
## can append from, so a bake never reads a mesh back from the GPU: on the web each read stalls
## the pipeline, and the pack ice's bakes took about 540 ms of the weak laptop's load.
class Kept extends Mesh:
	var arrays: Array

	func _init(surface_arrays: Array) -> void:
		arrays = surface_arrays

	func _get_surface_count() -> int:
		return 1

	func _surface_get_array_len(_index: int) -> int:
		return (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()

	func _surface_get_array_index_len(_index: int) -> int:
		return (arrays[Mesh.ARRAY_INDEX] as PackedInt32Array).size() if arrays[Mesh.ARRAY_INDEX] != null else 0

	func _surface_get_arrays(_index: int) -> Array:
		return arrays

	func _surface_get_blend_shape_arrays(_index: int) -> Array[Array]:
		return []

	func _surface_get_lods(_index: int) -> Dictionary:
		return {}

	func _surface_get_format(_index: int) -> int:
		var format := Mesh.ARRAY_FORMAT_VERTEX
		if arrays[Mesh.ARRAY_NORMAL] != null:
			format |= Mesh.ARRAY_FORMAT_NORMAL
		if arrays[Mesh.ARRAY_COLOR] != null:
			format |= Mesh.ARRAY_FORMAT_COLOR
		if arrays[Mesh.ARRAY_TEX_UV] != null:
			format |= Mesh.ARRAY_FORMAT_TEX_UV
		if arrays[Mesh.ARRAY_INDEX] != null:
			format |= Mesh.ARRAY_FORMAT_INDEX
		return format

	func _surface_get_primitive_type(_index: int) -> int:
		return Mesh.PRIMITIVE_TRIANGLES

	func _surface_set_material(_index: int, _material: Material) -> void:
		pass

	func _surface_get_material(_index: int) -> Material:
		return null

	func _get_blend_shape_count() -> int:
		return 0

	func _get_blend_shape_name(_index: int) -> StringName:
		return &""

	func _set_blend_shape_name(_index: int, _name: StringName) -> void:
		pass

	func _get_aabb() -> AABB:
		return AABB()


## The visible meshes under `root` as one mesh, in root's space (all made by Creature.Builder,
## so they share one vertex format).
static func _baked(root: Node3D) -> ArrayMesh:
	var tool := SurfaceTool.new()
	var stack: Array = [[root, Transform3D.IDENTITY]]
	while not stack.is_empty():
		var top: Array = stack.pop_back()
		for child in (top[0] as Node).get_children():
			var part := child as Node3D
			if part == null or not part.visible:
				continue
			var at: Transform3D = top[1] * part.transform
			var instance := part as MeshInstance3D
			if instance and instance.mesh:
				var kept: Variant = instance.mesh.get_meta(&"arrays", null)
				if kept != null:
					tool.append_from(Kept.new(kept), 0, at)
				else:
					for surface in instance.mesh.get_surface_count():
						tool.append_from(instance.mesh, surface, at)
			stack.append([part, at])
	return tool.commit()


func _add_floe(floe: Dictionary) -> void:
	var node := Node3D.new()
	add_child(node)
	var radius: float = floe["radius"]
	var outline := _outline(int(floe["shape"]), radius)
	# What doesn't move on the floe (the ice, the seals' bodies, the penguins, who stand still)
	# is gathered here and baked into one mesh: a penguin alone is five meshes, and drawn apart the
	# riders were most of the scene's draws.
	var still := Node3D.new()
	var ice := MeshInstance3D.new()
	ice.mesh = _ice_mesh(outline, 0.14 + radius * 0.04)
	still.add_child(ice)
	var skirt := MeshInstance3D.new()
	skirt.mesh = _skirt_mesh(outline, float(floe["phase"]) / TAU)
	skirt.material_override = _skirt_material
	skirt.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.add_child(skirt)
	var top := 0.14 + radius * 0.04
	var seals := []
	var rng := RandomNumberGenerator.new()
	rng.seed = int(floe["shape"]) * 7 + 3
	match floe["riders"]:
		"seals":
			var count := 1 if radius < 2.8 else 1 + rng.randi() % 2
			for i in count:
				var seal := _seal()
				seal.position = Vector3((i - (count - 1) * 0.5) * radius * 0.5, top, rng.randf_range(-0.2, 0.2) * radius)
				seal.rotation.y = rng.randf_range(-0.6, 0.6) + (PI if i == 1 else 0.0)
				seal.scale = Vector3.ONE * SEAL_SIZE
				node.add_child(seal)
				var body: Node3D = seal.get_child(0)
				seal.remove_child(body)
				body.transform = seal.transform * body.transform
				still.add_child(body)
				seals.append([seal.get_child(0), rng.randf() * TAU])
		"penguins":
			var count := 2 + rng.randi() % 3
			for i in count:
				var penguin := Creature.of_kind(Ball.Kind.BASIC, i * 1.3)
				penguin.set_tint(Color.WHITE)
				penguin.animate(0.0, 0.0, 0.0, true)
				var a := TAU * i / count + rng.randf_range(-0.3, 0.3)
				penguin.position = Vector3(cos(a), 0.0, sin(a)) * radius * 0.28 + Vector3(0.0, top, 0.0)
				penguin.rotation.y = rng.randf() * TAU
				penguin.scale = Vector3.ONE * PENGUIN_SIZE
				still.add_child(penguin)
	var baked := MeshInstance3D.new()
	baked.mesh = _baked(still)
	baked.material_override = _lit_material()
	baked.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.add_child(baked)
	still.free()
	_floes.append({"node": node, "home": floe["at"], "radius": floe["radius"], "yaw": floe["yaw"], "phase": floe["phase"],
		"speed": floe["speed"], "seals": seals})


## A floe's outline: a lumpy, somewhat long shape, `radius` across, around the origin.
static func _outline(shape: int, radius: float) -> PackedVector2Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = shape * 7919 + 1
	var points := 11
	var stretch := rng.randf_range(0.62, 0.92)
	var outline := PackedVector2Array()
	for i in points:
		var a := TAU * (i + rng.randf_range(-0.25, 0.25)) / points
		var r := radius * rng.randf_range(0.8, 1.15)
		outline.append(Vector2(cos(a) * r, sin(a) * r * stretch))
	return outline


## The floe: a flat top `height` above the water, a pale rim and its flank down under the water.
static func _ice_mesh(outline: PackedVector2Array, height: float) -> ArrayMesh:
	var b := Creature.Builder.new()
	var n := outline.size()
	for i in n:
		var p := outline[i]
		var q := outline[(i + 1) % n]
		b._triangle(Vector3(0.0, height, 0.0), Vector3(p.x, height, p.y), Vector3(q.x, height, q.y), Vector3.UP, ICE_TOP)
		var out := Vector3(q.y - p.y, 0.0, p.x - q.x).normalized()
		if out.dot(Vector3(p.x + q.x, 0.0, p.y + q.y)) < 0.0:
			out = -out
		var rim := height - 0.1
		b._quad(Vector3(p.x, height, p.y), Vector3(q.x, height, q.y), Vector3(q.x, rim, q.y), Vector3(p.x, rim, p.y), out, ICE_RIM)
		b._quad(Vector3(p.x, rim, p.y), Vector3(q.x, rim, q.y), Vector3(q.x, -0.8, q.y), Vector3(p.x, -0.8, p.y), out, ICE_SIDE)
	return b.mesh()


## The foam around a floe, on the water, from its outline out SKIRT cells.
static func _skirt_mesh(outline: PackedVector2Array, phase: float) -> ArrayMesh:
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	var n := outline.size()
	for i in n:
		var p := outline[i]
		var out := p.normalized() * SKIRT
		verts.append(Vector3(p.x, 0.012, p.y))
		verts.append(Vector3(p.x + out.x, 0.012, p.y + out.y))
		uvs.append(Vector2(0.0, phase))
		uvs.append(Vector2(1.0, phase))
		var a := i * 2
		var c := ((i + 1) % n) * 2
		indices.append_array([a, a + 1, c, a + 1, c + 1, c])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## A seal lying on the ice, +x forward; child 1 is the neck its head lifts on.
func _seal() -> Node3D:
	var seal := Node3D.new()
	var body := MeshInstance3D.new()
	body.mesh = _cached("seal body", _seal_body_mesh)
	body.material_override = _lit_material()
	seal.add_child(body)
	var neck := Node3D.new()
	neck.position = Vector3(0.62, 0.36, 0.0)
	seal.add_child(neck)
	var head := MeshInstance3D.new()
	head.mesh = _cached("seal head", _seal_head_mesh)
	head.material_override = _lit_material()
	neck.add_child(head)
	return seal


static func _seal_body_mesh() -> ArrayMesh:
	var b := Creature.Builder.new()
	b.ellipsoid(Vector3(0.0, 0.27, 0.0), Vector3(0.85, 0.28, 0.34), func(d: Vector3) -> Color:
		return SEAL_LIGHT if d.y < -0.3 else SEAL)
	for spot in [Vector3(-0.2, 0.52, 0.1), Vector3(0.25, 0.5, -0.12), Vector3(-0.45, 0.45, -0.1)]:
		b.ellipsoid(spot, Vector3(0.09, 0.03, 0.07), SEAL_DARK)
	for side in [1.0, -1.0]:
		b.cone(Vector3(-0.75, 0.2, 0.08 * side), Vector3(-1.2, 0.12, 0.26 * side), 0.07, 0.13, SEAL_DARK)
		b.ellipsoid(Vector3(0.35, 0.08, 0.33 * side), Vector3(0.18, 0.04, 0.08), SEAL_DARK)
	return b.mesh()


static func _seal_head_mesh() -> ArrayMesh:
	var b := Creature.Builder.new()
	b.ellipsoid(Vector3(0.18, 0.04, 0.0), Vector3(0.28, 0.24, 0.25), SEAL)
	b.ellipsoid(Vector3(0.42, -0.02, 0.0), Vector3(0.13, 0.1, 0.12), SEAL_LIGHT)
	b.ellipsoid(Vector3(0.54, 0.0, 0.0), Vector3(0.04, 0.03, 0.05), EYE)
	for side in [1.0, -1.0]:
		b.ellipsoid(Vector3(0.32, 0.12, 0.15 * side), Vector3.ONE * 0.04, EYE)
	return b.mesh()


# --- Fish -------------------------------------------------------------------------------------

func _build_fish() -> void:
	var total := 0
	for school: Array in SCHOOLS:
		total += int(school[3])
	var plane := PlaneMesh.new()
	plane.size = FISH_SIZE
	plane.material = Materials.fish(Color("#03161e", 0.55))
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = plane
	multimesh.instance_count = total
	_fish = MultiMeshInstance3D.new()
	_fish.multimesh = multimesh
	_fish.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Fish swim all over the sea: never cull the whole set by its first frame's bounds.
	_fish.custom_aabb = AABB(Vector3(-100, -2, -100), Vector3(250, 4, 250))
	add_child(_fish)


func _sync_fish(t: float) -> void:
	# The first school one frame, the other two the next: dim shapes under the water, they move
	# well enough at half the rate, and it halves their cost.
	_fish_turn = 1 - _fish_turn
	var i := 0
	for n in SCHOOLS.size():
		var school: Array = SCHOOLS[n]
		if (n == 0) != (_fish_turn == 0) and t != 0.0:
			i += int(school[3])
			continue
		var centre: Vector2 = school[0]
		var radii: Vector2 = school[1]
		var turn := TAU / float(school[2])
		for j in int(school[3]):
			# Each fish trails the one ahead along the loop, a little to one side.
			var a := t * turn - j * 0.55 / radii.length() * signf(turn)
			var along := Vector2(-sin(a) * radii.x, cos(a) * radii.y) * signf(turn)
			var at := centre + Vector2(cos(a) * radii.x, sin(a) * radii.y)
			var side := along.normalized().orthogonal() * (((j * 37) % 5 - 2) * 0.26 + sin(t * 1.3 + j) * 0.1)
			at += side
			var yaw := atan2(-along.y, along.x)
			_fish.multimesh.set_instance_transform(i, Transform3D(Basis(Vector3.UP, yaw), Vector3(at.x, LEVEL + 0.006, at.y)))
			i += 1


# --- Gulls ------------------------------------------------------------------------------------

func _build_gulls() -> void:
	for route in GULL_PERIODS.size():
		var flock := []
		for j in 3:
			var body := Node3D.new()
			var mesh := MeshInstance3D.new()
			mesh.mesh = _cached("gull body", _gull_body_mesh)
			mesh.material_override = _lit_material()
			body.add_child(mesh)
			var wings: Array[Node3D] = []
			for side in [1.0, -1.0]:
				var wing := Node3D.new()
				wing.position = Vector3(0.02, 0.04, 0.08 * side)
				var wing_mesh := MeshInstance3D.new()
				wing_mesh.mesh = _cached("gull wing %s" % side, func() -> ArrayMesh: return _gull_wing_mesh(side))
				wing_mesh.material_override = _lit_material()
				wing.add_child(wing_mesh)
				body.add_child(wing)
				wings.append(wing)
			body.scale = Vector3.ONE * GULL_SIZE
			add_child(body)
			var shadow := MeshInstance3D.new()
			var plane := PlaneMesh.new()
			plane.size = Vector2(1.6, 0.8) * GULL_SIZE
			shadow.mesh = plane
			shadow.material_override = _shadow_material()
			add_child(shadow)
			flock.append({"body": body, "wings": wings, "shadow": shadow})
		_gulls.append(flock)


func _sync_gulls(now: float, reduced: bool) -> void:
	for route in _gulls.size():
		var period: float = GULL_PERIODS[route]
		var pass_index := floori(now / period)
		var into := now - pass_index * period
		# Each pass picks its own heading, side and flock size from its number.
		var h := absi(hash(pass_index * 31 + route * 7))
		var heading := Vector2.from_angle((h % 360) * TAU / 360.0)
		var offset := ((h >> 9) % 41 - 20) * 1.0
		var count := 1 + (h >> 4) % 3
		var centre := FLOE * 0.5 + heading.orthogonal() * offset
		var lead := centre + heading * (into * GULL_SPEED - GULL_PATH * 0.5)
		var flock: Array = _gulls[route]
		for j in flock.size():
			var gull: Dictionary = flock[j]
			var shown := not reduced and j < count and into * GULL_SPEED < GULL_PATH
			var body: Node3D = gull["body"]
			var shadow: MeshInstance3D = gull["shadow"]
			body.visible = shown
			shadow.visible = shown
			if not shown:
				continue
			var at := lead - heading * 1.6 * j + heading.orthogonal() * 1.3 * j * (1.0 if j % 2 == 1 else -1.0)
			var yaw := atan2(-heading.y, heading.x)
			body.position = Vector3(at.x, GULL_HEIGHT + sin(now * 0.8 + j) * 0.3, at.y)
			body.rotation = Vector3(0.0, yaw, 0.0)
			# Flapping now and then, gliding in between.
			var beat := smoothstep(0.2, 0.6, sin(now * 0.6 + j * 1.7 + route))
			var flap := sin(now * 9.0 + j) * 0.55 * beat + 0.12
			var wings: Array[Node3D] = gull["wings"]
			wings[0].rotation.x = -flap
			wings[1].rotation.x = flap
			var floor_y := 0.02 if on_floe(at) else LEVEL + 0.02
			shadow.position = Vector3(at.x, floor_y, at.y)
			shadow.rotation.y = yaw


static func _gull_body_mesh() -> ArrayMesh:
	var b := Creature.Builder.new()
	b.ellipsoid(Vector3.ZERO, Vector3(0.32, 0.12, 0.12), GULL_WHITE)
	b.ellipsoid(Vector3(0.32, 0.06, 0.0), Vector3.ONE * 0.11, GULL_WHITE)
	b.cone(Vector3(0.4, 0.05, 0.0), Vector3(0.56, 0.03, 0.0), 0.04, 0.035, BEAK)
	b.cone(Vector3(-0.25, 0.02, 0.0), Vector3(-0.5, 0.03, 0.0), 0.05, 0.1, GULL_GREY)
	for side in [1.0, -1.0]:
		b.ellipsoid(Vector3(0.38, 0.1, 0.07 * side), Vector3.ONE * 0.025, EYE)
	return b.mesh()


## One wing reaching out along z toward `side`, from its root at the origin.
static func _gull_wing_mesh(side: float) -> ArrayMesh:
	var b := Creature.Builder.new()
	b.ellipsoid(Vector3(-0.03, 0.0, 0.48 * side), Vector3(0.17, 0.025, 0.48), func(d: Vector3) -> Color:
		return GULL_TIP if d.z * side > 0.72 else GULL_GREY)
	return b.mesh()


# --- Whale and orcas --------------------------------------------------------------------------

func _build_life() -> void:
	for floe in _floes:
		var home: Vector2 = floe["home"]
		var key := Vector2i((home / ICE_BUCKET).floor())
		if not _ice_buckets.has(key):
			_ice_buckets[key] = []
		_ice_buckets[key].append([home, reach(float(floe["radius"]))])
	_whale = Node3D.new()
	var body := MeshInstance3D.new()
	body.mesh = _cached("whale", _whale_mesh)
	body.material_override = _lit_material()
	_whale.add_child(body)
	_whale.visible = false
	add_child(_whale)
	_splash = MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2.ONE
	_splash.mesh = plane
	_splash_material = Materials.picture(_soft_dot(), Color(1, 1, 1, 0))
	_splash.material_override = _splash_material
	_splash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_splash.visible = false
	add_child(_splash)
	for i in 3:
		var fin := Node3D.new()
		var mesh := MeshInstance3D.new()
		mesh.mesh = _cached("orca", _orca_mesh)
		mesh.material_override = _lit_material()
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		fin.add_child(mesh)
		fin.visible = false
		add_child(fin)
		_fins.append(fin)


## How far `at` is from the nearest pack floe's reach (capped at LIFE_ROOM * 2), and 0 inside the
## glacier's band while it shows.
func _open_water(at: Vector2) -> float:
	if _biome == "glacier" and _behind_floe(at, 4.0):
		return 0.0
	var best := LIFE_ROOM * 2.0
	var key := Vector2i((at / ICE_BUCKET).floor())
	for dx in range(-1, 2):
		for dy in range(-1, 2):
			for ice: Array in _ice_buckets.get(key + Vector2i(dx, dy), []):
				best = minf(best, maxf(0.0, (ice[0] as Vector2).distance_to(at) - float(ice[1])))
	return best


func _sync_life(now: float, reduced: bool) -> void:
	# The whale: once a pass, the first of a few spots that's clear of the pack ice (none, and it
	# stays under).
	var index := floori(now / SeaLife.WHALE_PERIOD)
	if index != _whale_index:
		_whale_index = index
		_breach = {}
		for salt in 4:
			var tried := SeaLife.whale_pass(index, FLOE, salt)
			if _open_water(tried["at"]) >= LIFE_ROOM:
				_breach = tried
				break
	var u := -1.0
	if not reduced and not _breach.is_empty():
		u = (now - float(_breach["start"])) / SeaLife.WHALE_TIME
	var breaching := u >= 0.0 and u <= SeaLife.WHALE_DONE
	_whale.visible = breaching and u <= 1.0
	_splash.visible = false
	if breaching:
		var heading: Vector2 = _breach["heading"]
		var at: Vector2 = _breach["at"] + heading * (minf(u, 1.0) - 0.5) * SeaLife.WHALE_TRAVEL
		if _whale.visible:
			# Nose up out of the water, over in an arc, and back in nose first.
			var yaw := atan2(-heading.y, heading.x)
			_whale.position = Vector3(at.x, LEVEL - 2.4 + 4.8 * sin(PI * u), at.y)
			_whale.basis = Basis(Vector3.UP, yaw) * Basis(Vector3.BACK, lerpf(1.2, -0.9, u))
		var since := (u - SeaLife.WHALE_SPLASH) * SeaLife.WHALE_TIME
		if since >= 0.0 and since <= SPLASH_TIME:
			var k := since / SPLASH_TIME
			_splash.visible = true
			_splash.position = Vector3(at.x, LEVEL + 0.03, at.y)
			_splash.scale = Vector3.ONE * lerpf(2.0, SPLASH_SIZE, sqrt(k))
			_splash_material.set_shader_parameter("albedo", Color(1, 1, 1, 0.85 * (1.0 - k)))
	# The orcas: each fin rises and dives; one near the pack ice stays under.
	var pod_index := floori(now / SeaLife.ORCA_PERIOD)
	if pod_index != _pod_index:
		_pod_index = pod_index
		_pod = SeaLife.pod(pod_index, FLOE)
	var into := now - pod_index * SeaLife.ORCA_PERIOD
	var fins: Array[Dictionary] = []
	if not reduced and into <= SeaLife.ORCA_TIME:
		fins = SeaLife.pod_at(_pod, into)
	for i in _fins.size():
		var fin := _fins[i]
		var rise := 0.0
		if i < fins.size():
			var at: Vector2 = fins[i]["at"]
			rise = float(fins[i]["rise"])
			if rise > 0.05:
				rise *= clampf(_open_water(at) / LIFE_ROOM, 0.0, 1.0)
			var heading: Vector2 = fins[i]["heading"]
			fin.position = Vector3(at.x, LEVEL - 1.1 + rise * 1.1, at.y)
			fin.rotation.y = atan2(-heading.y, heading.x)
		fin.visible = rise > 0.05
	# Sounds: far ice cracking, and the whale's splash when it shows. The next one due is worked
	# out ahead, and again whenever the clock jumps or the sea goes quiet and back.
	var seen := not reduced
	if not sounds:
		_next_sound = {}
	elif _next_sound.is_empty() or seen != _sound_seen or now < _heard_at or now - _heard_at >= 1.0:
		_sound_seen = seen
		_next_sound = SeaLife.next_sound(now, seen)
	elif now >= float(_next_sound["time"]):
		var due := _next_sound
		_next_sound = SeaLife.next_sound(now, seen)
		if due["name"] != "whale" or breaching:
			Audio.play(due["name"], due["pitch"])
	_heard_at = now


## A humpback, nose along +x: a long dark body with a pale belly, long white flippers and flukes.
static func _whale_mesh() -> ArrayMesh:
	var b := Creature.Builder.new()
	b.ellipsoid(Vector3.ZERO, Vector3(2.6, 0.75, 0.8), func(d: Vector3) -> Color:
		return WHALE_BELLY if d.y < -0.35 and d.x > -0.4 else WHALE_BACK)
	b.ellipsoid(Vector3(-2.3, 0.05, 0.0), Vector3(0.6, 0.3, 0.35), WHALE_BACK)
	b.ellipsoid(Vector3(-2.9, 0.1, 0.0), Vector3(0.32, 0.06, 1.0), WHALE_BACK)
	b.ellipsoid(Vector3(1.4, 0.2, 0.0), Vector3(0.6, 0.35, 0.55), WHALE_BACK)
	for side in [1.0, -1.0]:
		b.ellipsoid(Vector3(0.7, -0.35, 0.95 * side), Vector3(0.35, 0.07, 0.9), WHALE_BELLY,
			Basis(Vector3.UP, 0.5 * side))
		b.ellipsoid(Vector3(2.0, 0.15, 0.5 * side), Vector3.ONE * 0.06, EYE)
	return b.mesh()


## An orca's back at the surface, nose along +x: a tall black fin, the curve of its back and the
## white patch by its eye.
static func _orca_mesh() -> ArrayMesh:
	var b := Creature.Builder.new()
	b.ellipsoid(Vector3(0.0, -0.3, 0.0), Vector3(1.3, 0.32, 0.45), ORCA_BLACK)
	b.cone(Vector3(0.0, -0.1, 0.0), Vector3(-0.35, 1.1, 0.0), 0.4, 0.07, ORCA_BLACK)
	for side in [1.0, -1.0]:
		b.ellipsoid(Vector3(0.85, -0.2, 0.36 * side), Vector3(0.22, 0.07, 0.06), ORCA_WHITE)
	return b.mesh()


# --- Snow -------------------------------------------------------------------------------------

## Snow falling over the board and the sea around it, moved by the GPU: a MultiMesh of flakes
## that Materials.snowfall() places from the clock (a CPUParticles3D of 700 cost the web build
## about 2 ms a frame).
func _build_snow() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = LAYOUT_SEED + 1
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * 0.18
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_custom_data = true
	multimesh.mesh = quad
	multimesh.instance_count = SNOW_AMOUNT
	for i in SNOW_AMOUNT:
		multimesh.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * rng.randf_range(0.6, 1.5)), Vector3.ZERO))
		# Where it starts (x, z), its phase, and its speed in cells a second.
		multimesh.set_instance_custom_data(i, Color(rng.randf(), rng.randf(), rng.randf(), rng.randf_range(1.3, 2.1)))
	_snow_material = Materials.snowfall(_soft_dot(), Color(1.0, 1.0, 1.0, 0.9))
	_snow_material.set_shader_parameter("fall_height", SNOW_HEIGHT)
	_snow_material.set_shader_parameter("fall_life", SNOW_LIFETIME)
	_snow_material.set_shader_parameter("fall_size", SNOW_BOX)
	quad.material = _snow_material
	_snow = MultiMeshInstance3D.new()
	_snow.multimesh = multimesh
	_snow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# The flakes are placed by the shader, anywhere around the camera's target: never culled.
	_snow.custom_aabb = AABB(Vector3(-1000, -100, -1000), Vector3(2000, 200, 2000))
	add_child(_snow)


# --- Shared -----------------------------------------------------------------------------------

static var _mesh_cache := {}
static var _lit: ShaderMaterial
static var _shadow: ShaderMaterial
static var _dot: GradientTexture2D


static func _cached(key: String, make: Callable) -> ArrayMesh:
	if not _mesh_cache.has(key):
		_mesh_cache[key] = make.call()
	return _mesh_cache[key]


## Lit like the board's snow, by the board's light.
static func _lit_material() -> ShaderMaterial:
	if _lit == null:
		_lit = Materials.lit(Color.WHITE, 0.9)
	return _lit


static func _shadow_material() -> ShaderMaterial:
	if _shadow == null:
		_shadow = Materials.picture(_soft_dot(), Color(0.02, 0.1, 0.14, 0.28))
	return _shadow


static func _soft_dot() -> GradientTexture2D:
	if _dot == null:
		var gradient := Gradient.new()
		gradient.set_color(0, Color(1, 1, 1, 1))
		gradient.set_color(1, Color(1, 1, 1, 0))
		gradient.add_point(0.5, Color(1, 1, 1, 0.8))
		_dot = GradientTexture2D.new()
		_dot.gradient = gradient
		_dot.fill = GradientTexture2D.FILL_RADIAL
		_dot.fill_from = Vector2(0.5, 0.5)
		_dot.fill_to = Vector2(1.0, 0.5)
		_dot.width = 32
		_dot.height = 32
	return _dot
