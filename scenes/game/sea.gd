class_name Sea
extends Node3D
## The sea around the floe (iso_board.gd): open water full of pack ice. The water is paler
## near the floe, with light shifting through it and foam lapping at every edge; small floes
## drift and bob, some with seals or penguins resting on them; fish schools pass under the
## surface; gulls cross overhead with their shadows on the water; snow falls. It is scenery
## only: nothing here touches the board's rules, the picking or the HUD.
##
## The layout is seeded, so the same floes are always in the same places. Motion runs on the
## field's effect clock. Reduced motion holds the water, ice and fish still, and stops the
## gulls and the snow.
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
const SKIRT := 1.0
const LAYOUT_SEED := 20261202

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
const SNOW_LIFETIME := 9.0
const SNOW_HEIGHT := 12.0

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

const WATER_SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
uniform vec4 near : source_color;
uniform vec4 far : source_color;
uniform vec4 foam : source_color;
uniform vec2 floe = vec2(48.0, 32.0);
uniform float time;
// Distance from the floe's outline in cells, one texel a cell, over shore_rect (x, z, w, h).
uniform sampler2D shore : filter_linear, repeat_disable;
uniform vec4 shore_rect;
varying vec3 world;

void vertex() {
	world = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

// Distance from the floe's edge, out into the water.
float edge(vec2 p) {
	vec2 uv = (p - shore_rect.xy) / shore_rect.zw;
	if (uv.x > 0.0 && uv.y > 0.0 && uv.x < 1.0 && uv.y < 1.0) {
		return texture(shore, uv).r;
	}
	// Past the field: the footprint's rectangle is near enough (it's all far water there).
	vec2 h = floe * 0.5;
	vec2 d = abs(p - h) - h;
	return length(max(d, 0.0)) + min(max(d.x, d.y), 0.0);
}

float ring(float d, float phase) {
	float k = fract(time / 5.0 + phase);
	return (1.0 - smoothstep(0.0, 0.2, abs(d - 0.15 - k * 1.8))) * (1.0 - k);
}

void fragment() {
	vec2 p = world.xz;
	float d = max(edge(p), 0.0);
	vec3 c = mix(near.rgb, far.rgb, smoothstep(2.0, 46.0, d));
	// The floe's ice under the water shows as a pale band around it.
	c = mix(c, foam.rgb, 0.2 * exp(-d / 1.3));
	// Light shifting through the water.
	float k = sin(p.x * 0.55 + time * 0.35 + sin(p.y * 0.4 + time * 0.2) * 1.8)
		* sin(p.y * 0.6 - time * 0.28 + sin(p.x * 0.3 - time * 0.1) * 1.5);
	c += vec3(0.55, 0.85, 0.9) * 0.03 * smoothstep(0.45, 1.0, k);
	// Foam where the water meets the floe, and laps spreading out from it.
	float line = 1.0 - smoothstep(0.0, 0.35, d);
	float laps = ring(d, 0.0) + ring(d, 0.5);
	c = mix(c, foam.rgb, clamp(line * 0.75 + laps * 0.4, 0.0, 1.0));
	ALBEDO = c;
}
"""

## A small floe's foam: UV.x runs from the ice (0) out to the skirt's edge (1), UV.y is the
## floe's own phase, so laps don't move in step.
const SKIRT_SHADER := """
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;
uniform vec4 foam : source_color;
uniform float time;

void fragment() {
	float d = UV.x;
	float k = fract(time / 4.5 + UV.y);
	float ring = (1.0 - smoothstep(0.0, 0.14, abs(d - 0.08 - k * 0.8))) * (1.0 - k);
	float a = (1.0 - smoothstep(0.0, 0.22, d)) * 0.7 + ring * 0.4 + (1.0 - d) * 0.14;
	ALBEDO = foam.rgb;
	ALPHA = foam.a * clamp(a, 0.0, 1.0);
}
"""

## A fish's dark shape seen through the water: head toward +x (UV.x 1), a forked tail at UV.x 0.
const FISH_SHADER := """
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;
uniform vec4 color : source_color;

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float body = 1.0 - smoothstep(0.82, 1.0, length(vec2((p.x - 0.15) / 0.62, p.y / 0.44)));
	float tail = step(p.x, -0.42) * step(abs(p.y), (-0.42 - p.x) * 1.3 + 0.05);
	ALBEDO = color.rgb;
	ALPHA = color.a * max(body, tail);
}
"""

## The floe's flank: ice-blue sides into the water and, on top, the colour that shows between
## the floor tiles as the grid's lines.
const FLANK_SHADER := """
shader_type spatial;
uniform vec4 top : source_color;
uniform vec4 side : source_color;
varying float up;

void vertex() {
	up = NORMAL.y;
}

void fragment() {
	ALBEDO = up > 0.5 ? top.rgb : side.rgb;
	ROUGHNESS = 0.9;
}
"""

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
var _snow: CPUParticles3D
var _flank: MultiMeshInstance3D
var _flank_material: ShaderMaterial
## The board's grid the floe follows (null: the plain rectangle).
var _grid: Grid
var _floe_key := ""


func _ready() -> void:
	_build_water()
	_build_floe_base()
	set_floe(null)
	_skirt_material = ShaderMaterial.new()
	_skirt_material.shader = _shader(SKIRT_SHADER)
	for floe in layout():
		_add_floe(floe)
	_build_fish()
	_build_gulls()
	_build_snow()


## Moves everything to the clock `now`; `target` is the floor point the camera is centred on.
func sync(now: float, reduced: bool, target: Vector3) -> void:
	var t := 0.0 if reduced else now
	_water_material.set_shader_parameter("near", Palette.c("sea_near"))
	_water_material.set_shader_parameter("far", Palette.c("sea_far"))
	_water_material.set_shader_parameter("foam", Palette.c("foam"))
	_water_material.set_shader_parameter("time", t)
	_flank_material.set_shader_parameter("top", Palette.c("grid_line"))
	_skirt_material.set_shader_parameter("foam", Color(Palette.c("foam"), 0.8))
	_skirt_material.set_shader_parameter("time", t)
	for floe in _floes:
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
	_sync_fish(t)
	_sync_gulls(now, reduced)
	_snow.visible = not reduced
	# Particles need a place in the world: none to emit outside the tree (as in the tests).
	if _snow.is_inside_tree():
		_snow.emitting = not reduced
		_snow.position = Vector3(target.x, SNOW_HEIGHT, target.z)


# --- Layout -----------------------------------------------------------------------------------

## Where the pack ice goes: [{at (Vector2), radius, shape, yaw, phase, speed, riders}], the same
## every time. `riders` is "seals", "penguins" or "".
static func layout() -> Array[Dictionary]:
	var rng := RandomNumberGenerator.new()
	rng.seed = LAYOUT_SEED
	var target := int((SPREAD.get_area() - FLOE.x * FLOE.y) / SEA_PER_FLOE)
	var floes: Array[Dictionary] = []
	for i in FLOE_TRIES:
		if floes.size() >= target:
			break
		var radius := lerpf(FLOE_RADIUS.x, FLOE_RADIUS.y, pow(rng.randf(), 1.8))
		var at := Vector2(rng.randf_range(SPREAD.position.x, SPREAD.end.x), rng.randf_range(SPREAD.position.y, SPREAD.end.y))
		if clear_of_floe(at) < reach(radius) + MARGIN:
			continue
		var gap := rng.randf_range(1.0, 5.0)
		var crowded := false
		for other in floes:
			if (other["at"] as Vector2).distance_to(at) < reach(radius) + reach(float(other["radius"])) + gap:
				crowded = true
				break
		if crowded:
			continue
		var riders := ""
		var roll := rng.randf()
		if radius >= 1.9 and roll < 0.4:
			riders = "seals"
		elif radius >= 2.1 and roll < 0.7:
			riders = "penguins"
		floes.append({"at": at, "radius": radius, "shape": rng.randi() % 1000, "yaw": rng.randf() * TAU,
			"phase": rng.randf() * TAU, "speed": Vector2(rng.randf_range(0.05, 0.11), rng.randf_range(0.04, 0.09)),
			"riders": riders})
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
	_water_material = ShaderMaterial.new()
	_water_material.shader = _shader(WATER_SHADER)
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
	_flank_material = ShaderMaterial.new()
	_flank_material.shader = _shader(FLANK_SHADER)
	_flank_material.set_shader_parameter("side", ICE_SIDE.lightened(0.1))
	_flank_material.set_shader_parameter("top", Palette.c("grid_line"))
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
	var key := "%s %d %d" % [grid.shape, grid.width, grid.height]
	if key == _floe_key:
		return
	_floe_key = key
	var transforms: Array[Transform3D] = []
	for y in grid.height:
		for x in grid.width:
			if not grid.is_water(Vector2i(x, y)):
				# From just above the floor (where the grid lines show) down into the water.
				transforms.append(Transform3D(Basis.from_scale(Vector3(1.0, 1.012, 1.0)), Vector3(x + 0.5, -0.504, y + 0.5)))
	var multimesh := _flank.multimesh
	multimesh.instance_count = transforms.size()
	for i in transforms.size():
		multimesh.set_instance_transform(i, transforms[i])
	_water_material.set_shader_parameter("shore", shore_texture(grid))
	_water_material.set_shader_parameter("shore_rect", Vector4(-SHORE_MARGIN, -SHORE_MARGIN,
		grid.width + SHORE_MARGIN * 2, grid.height + SHORE_MARGIN * 2))


## Whether a point on the board (cells) is on the floe rather than in the water.
func on_floe(at: Vector2) -> bool:
	if _grid == null:
		return clear_of_floe(at) == 0.0
	return not _grid.is_water(Vector2i(floori(at.x), floori(at.y)))


## How far each cell around the grid is from the floe, in cells (0 or less on it), one texel a
## cell with SHORE_MARGIN cells all round. Cached by shape and size.
static func shore_texture(grid: Grid) -> ImageTexture:
	var key := "%s %d %d" % [grid.shape, grid.width, grid.height]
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

func _add_floe(floe: Dictionary) -> void:
	var node := Node3D.new()
	add_child(node)
	var radius: float = floe["radius"]
	var outline := _outline(int(floe["shape"]), radius)
	var ice := MeshInstance3D.new()
	ice.mesh = _ice_mesh(outline, 0.14 + radius * 0.04)
	ice.material_override = _lit_material()
	ice.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.add_child(ice)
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
				seals.append([seal.get_child(1), rng.randf() * TAU])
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
				node.add_child(penguin)
	_floes.append({"node": node, "home": floe["at"], "yaw": floe["yaw"], "phase": floe["phase"],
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
	var material := ShaderMaterial.new()
	material.shader = _shader(FISH_SHADER)
	material.set_shader_parameter("color", Color("#03161e", 0.55))
	plane.material = material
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
	var i := 0
	for school: Array in SCHOOLS:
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


# --- Snow -------------------------------------------------------------------------------------

func _build_snow() -> void:
	_snow = CPUParticles3D.new()
	_snow.amount = SNOW_AMOUNT
	_snow.lifetime = SNOW_LIFETIME
	_snow.preprocess = SNOW_LIFETIME
	_snow.local_coords = false
	_snow.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_snow.emission_box_extents = Vector3(55.0, 0.5, 55.0)
	_snow.direction = Vector3(0.25, -1.0, 0.1)
	_snow.spread = 10.0
	_snow.gravity = Vector3.ZERO
	_snow.initial_velocity_min = 1.3
	_snow.initial_velocity_max = 2.1
	_snow.scale_amount_min = 0.6
	_snow.scale_amount_max = 1.5
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * 0.18
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.albedo_texture = _soft_dot()
	material.albedo_color = Color(1.0, 1.0, 1.0, 0.9)
	quad.material = material
	_snow.mesh = quad
	_snow.position = Vector3(FLOE.x * 0.5, SNOW_HEIGHT, FLOE.y * 0.5)
	add_child(_snow)


# --- Shared -----------------------------------------------------------------------------------

static var _mesh_cache := {}
static var _lit: StandardMaterial3D
static var _shadow: StandardMaterial3D
static var _dot: GradientTexture2D
static var _shaders := {}


static func _cached(key: String, make: Callable) -> ArrayMesh:
	if not _mesh_cache.has(key):
		_mesh_cache[key] = make.call()
	return _mesh_cache[key]


static func _shader(code: String) -> Shader:
	if not _shaders.has(code):
		var shader := Shader.new()
		shader.code = code
		_shaders[code] = shader
	return _shaders[code]


## Lit like the board's snow, by the board's light.
static func _lit_material() -> StandardMaterial3D:
	if _lit == null:
		_lit = StandardMaterial3D.new()
		_lit.vertex_color_use_as_albedo = true
		_lit.vertex_color_is_srgb = true
		_lit.roughness = 0.9
		_lit.cull_mode = BaseMaterial3D.CULL_DISABLED
	return _lit


static func _shadow_material() -> StandardMaterial3D:
	if _shadow == null:
		_shadow = StandardMaterial3D.new()
		_shadow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_shadow.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_shadow.albedo_texture = _soft_dot()
		_shadow.albedo_color = Color(0.02, 0.1, 0.14, 0.28)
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
