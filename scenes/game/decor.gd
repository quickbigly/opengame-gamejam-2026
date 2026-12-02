class_name Decor
extends Node3D
## Something standing on captured snow (an igloo, a flag, a stand of snowy pines, a polar bear
## or a few boulders), as a real 3D model built from lit shapes like the creatures
## (Creature.Builder): no image or model files. Igloos are laid in rings of rounded
## snow blocks over recessed joints, with an arched entrance tunnel, a drift round the base, a
## warm doorway and window (someone's home) and now and then a stack of spare blocks or a shovel.
## Flags stand on a snow cairn, their swallowtail cloth waving on the game clock. Pines stand
## alone or in twos and threes, snow on every tier. Polar bears stand (now and then with a cub)
## or lie in the snow, slowly turning their heads to sniff the air. Boulders wear snow caps.
##
## Model space: one unit is one cell, the snow's top is y = 0, and +X is forward (an igloo's
## door, the way a flag flies, where a bear faces). Meshes are cached per variant and shared. The board places
## each one (for_cell) and calls animate() every frame.

const SNOW := Color("#f6fafd")
## The captured blocks' colour (Palette "filled"), so drifts melt into the snow they stand on.
const SNOW_TOP := Color("#eef5fa")
const SNOW_SHADE := Color("#b9cfe0")
const ICE := Color("#cfe4f2")
const GROUT := Color("#93afc6")
const TUNNEL_DEEP := Color("#30475e")
const WOOD := Color("#6b4a2f")
const STEEL := Color("#9fb3c4")
const GOLD := Color("#f2c14e")
const GLOW_HOT := Color("#ffd98a")
const GLOW_WARM := Color("#f08a3c")

const DOME_RADIUS := 0.78
const DOME_HEIGHT := 0.7
const DOME_ROWS := 5
## The top of the last ring of blocks (radians of elevation); the key block caps the rest.
const DOME_TOP := PI * 0.5 * 0.84
## How far a block's face bulges past the dome, as a share of its radius.
const BULGE := 0.045
## The joint between blocks, in cells.
const JOINT := 0.03
## The entrance: a half-ellipse arch along +X, from the dome wall (the door) out to its mouth.
const TUNNEL_WIDTH := 0.3
const TUNNEL_HEIGHT := 0.36
## The door stands just outside the dome's blocks, so they never cover it.
const TUNNEL_DOOR := 0.84
const TUNNEL_END := 1.18
## Of the arch's radius, how much is open inside the blocks.
const TUNNEL_INNER := 0.76
## The window block's place round the dome (radians from the door) and its ring.
const WINDOW_ANGLE := 1.0
const WINDOW_ROW := 1

const POLE_HEIGHT := 1.35
const CLOTH_LENGTH := 0.78
const CLOTH_HEIGHT := 0.44
const CLOTH_NOTCH := 0.2
## The flag variants: cloth, stripe.
const FLAG_COLORS := [[Color("#e5484d"), Color("#fbfdff")], [Color("#ffd25a"), Color("#1f2a3c")]]

const PINE := Color("#2e6a55")
const PINE_DARK := Color("#1b4639")
const BARK := Color("#5a3d2a")
## The stands of pines: for each tree, where it stands and how tall it is.
const GROVES := [
	[[Vector3(0.0, 0.0, 0.0), 1.6]],
	[[Vector3(-0.28, 0.0, -0.32), 1.6], [Vector3(0.38, 0.0, 0.36), 1.15]],
	[[Vector3(-0.35, 0.0, -0.4), 1.7], [Vector3(0.5, 0.0, -0.05), 1.25], [Vector3(-0.15, 0.0, 0.55), 0.95]],
]

## Polar bear fur: creamier than the snow, so a bear reads against it.
const FUR := Color("#f5edd9")
const FUR_SHADE := Color("#cfc2a4")
const BEAR_DARK := Color("#1d1f26")
## Where a bear's head turns on its neck, standing and lying, and how it rests (radians, down).
const NECK_STANDING := Vector3(0.52, 0.47, 0.0)
const NECK_LYING := Vector3(0.52, 0.27, 0.0)
const HEAD_REST_STANDING := -0.3
const HEAD_REST_LYING := -0.12
const CUB_SIZE := 0.52
## Where the cub stands by its mother.
const CUB_AT := Vector3(0.3, 0.0, 0.46)

const ROCK := Color("#6f7e8e")
const ROCK_DARK := Color("#465363")
## The boulders: centre, radii, turn. Their bottoms are sunk into the snow (and its drift).
const BOULDERS := [
	[[Vector3(0.0, 0.06, 0.0), Vector3(0.48, 0.42, 0.38), 0.3], [Vector3(0.5, 0.02, 0.42), Vector3(0.22, 0.2, 0.2), 1.1]],
	[[Vector3(-0.25, 0.04, -0.15), Vector3(0.4, 0.36, 0.32), 2.0], [Vector3(0.38, 0.02, -0.2), Vector3(0.28, 0.26, 0.24), 0.6],
		[Vector3(0.1, 0.0, 0.42), Vector3(0.2, 0.17, 0.18), 1.4]],
]

## How long a new one takes to rise out of the snow, in seconds.
const POP_TIME := 0.5

const CLOTH_SHADER := """
shader_type spatial;
render_mode cull_disabled;
uniform float time;
uniform float cloth_length = 0.78;

float wave(float u, float t) {
	float p = t * 6.0 - u * 7.0;
	return u * (0.065 * sin(p) + 0.018 * sin(p * 2.3 + 1.0));
}

void vertex() {
	COLOR.rgb = mix(pow((COLOR.rgb + vec3(0.055)) * (1.0 / 1.055), vec3(2.4)), COLOR.rgb * (1.0 / 12.92), lessThan(COLOR.rgb, vec3(0.04045)));
	// Each flag waves in its own time, from where it stands.
	float t = time + MODEL_MATRIX[3].x * 0.37 + MODEL_MATRIX[3].z * 0.61;
	float u = clamp((VERTEX.x - 0.03) / cloth_length, 0.0, 1.0);
	float z = wave(u, t);
	float slope = (wave(u + 0.01, t) - wave(u - 0.01, t)) / (0.02 * cloth_length);
	VERTEX.z += z;
	// A rippling cloth reaches a little less far, and sags at the tip.
	VERTEX.x -= abs(z) * 0.4;
	VERTEX.y -= u * u * 0.025;
	NORMAL = normalize(NORMAL + vec3(-slope * NORMAL.z, 0.0, 0.0));
}

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.85;
	// The camera mostly sees the cloth's shaded side: a little light through the cloth keeps
	// its colour reading.
	EMISSION = COLOR.rgb * 0.3;
}
"""

enum Kind { IGLOO, FLAG, PINES, BEAR, ROCKS }

## How many variants each kind has.
const VARIANTS := {Kind.IGLOO: 3, Kind.FLAG: 2, Kind.PINES: 3, Kind.BEAR: 3, Kind.ROCKS: 2}
## How often each kind turns up, out of the total.
const WEIGHTS := {Kind.IGLOO: 6, Kind.FLAG: 3, Kind.PINES: 6, Kind.BEAR: 3, Kind.ROCKS: 2}

var kind := Kind.IGLOO
## Its full size; it pops up to this.
var size := 1.0

var _born := -1.0
## A bear's heads (a cub's too): [the neck it turns on, its resting tilt, its own time offset].
var _heads := []

static var _mesh_cache := {}
static var _lit: StandardMaterial3D
static var _glow: StandardMaterial3D
static var _cloth: ShaderMaterial


## The decor for a cell of snow, chosen by the cell so it stays the same.
static func for_cell(cell: Vector2i) -> Decor:
	var h := ((cell.x * 73856093) ^ (cell.y * 19349663) ^ 0x5bd1e995) & 0x7fffffff
	var total := 0
	for weight: int in WEIGHTS.values():
		total += weight
	var pick := (h >> 11) % total
	var chosen := Kind.IGLOO
	for k: Kind in WEIGHTS:
		if pick < int(WEIGHTS[k]):
			chosen = k
			break
		pick -= int(WEIGHTS[k])
	return make(chosen, (h >> 2) % int(VARIANTS[chosen]), h)


## One of a kind's variants, turned and sized by `h` (any number: the same one gives the same).
## Igloos turn their doors toward the camera, flags fly the way the wind blows, bears are seen
## from the side or three-quarters on.
static func make(of_kind: Kind, variant: int, h := 0) -> Decor:
	var decor := Decor.new()
	match of_kind:
		Kind.IGLOO:
			decor._build_igloo(variant)
			# The camera looks from +x, +z: turned between -π/2 and 0 the door faces it.
			decor.rotation.y = -PI * 0.25 + ((h >> 5) % 7 - 3) * 0.17
			decor.size = 0.9 + ((h >> 9) % 5) * 0.05
		Kind.FLAG:
			decor._build_flag(variant)
			decor.rotation.y = PI * 0.25 + ((h >> 4) % 5 - 2) * 0.07
		Kind.PINES:
			decor._build_pines(variant)
			decor.rotation.y = ((h >> 5) % 8) * TAU / 8.0
			decor.size = 0.92 + ((h >> 9) % 5) * 0.04
		Kind.BEAR:
			# Facing screen right is π/4, screen left -3π/4; each turned a little toward the camera.
			var right := (h >> 5) % 2 == 0
			var toward := 0.15 + ((h >> 6) % 4) * 0.12
			decor.rotation.y = PI * 0.25 - toward if right else -PI * 0.75 + toward
			decor._build_bear(variant, 1.0 if right else -1.0, float((h >> 8) % 97))
		Kind.ROCKS:
			decor._build_rocks(variant)
			decor.rotation.y = ((h >> 5) % 8) * TAU / 8.0
	decor.scale = Vector3.ONE * decor.size
	return decor


## Sets the wind's time for every flag: the game clock, or a still 0 for reduced motion.
static func set_wind(time: float) -> void:
	_cloth_material().set_shader_parameter("time", time)


## Pops up out of the snow the first time it's shown (at once under reduced motion).
func animate(now: float, reduced: bool) -> void:
	if _born < 0.0:
		_born = now
	var k := 1.0 if reduced else clampf((now - _born) / POP_TIME, 0.0, 1.0)
	# Ease out with a little overshoot, wider than tall on the way up.
	var c := 1.70158
	var e := 1.0 + (c + 1.0) * pow(k - 1.0, 3.0) + c * pow(k - 1.0, 2.0)
	var squash := 0.0 if k >= 1.0 else sin(k * PI) * 0.12
	scale = Vector3(1.0 + squash, 1.0 - squash, 1.0 + squash) * size * e
	for head: Array in _heads:
		var neck: Node3D = head[0]
		var t: float = now + float(head[2])
		var yaw := 0.0
		var nod := 0.0
		if not reduced:
			# Looking slowly about, now and then lifting the nose to sniff.
			yaw = 0.42 * sin(t * 0.43) + 0.1 * sin(t * 1.31 + 0.5)
			nod = 0.06 * sin(t * 0.77 + 1.0) + 0.16 * pow(maxf(0.0, sin(t * 0.29 + 2.0)), 6.0) * (0.8 + 0.2 * sin(t * 9.0))
		neck.rotation = Vector3(0.0, yaw, float(head[1]) + nod)


# --- Building ---------------------------------------------------------------------------------

func _build_igloo(extras: int) -> void:
	kind = Kind.IGLOO
	_add(_cached("igloo %d" % extras, func() -> ArrayMesh: return _igloo_mesh(extras)), _lit_material())
	_add(_cached("igloo glow", _igloo_glow_mesh), _glow_material())


func _build_flag(variant: int) -> void:
	kind = Kind.FLAG
	_add(_cached("flag", _flag_mesh), _lit_material())
	_add(_cached("cloth %d" % variant, func() -> ArrayMesh: return _cloth_mesh(variant)), _cloth_material())


func _build_pines(variant: int) -> void:
	kind = Kind.PINES
	_add(_cached("pines %d" % variant, func() -> ArrayMesh: return _pines_mesh(variant)), _lit_material())


func _build_rocks(variant: int) -> void:
	kind = Kind.ROCKS
	_add(_cached("rocks %d" % variant, func() -> ArrayMesh: return _rocks_mesh(variant)), _lit_material())


## Variant 0 stands, 1 stands with a cub at its side, 2 lies in the snow. The cub stands on
## the mother's `side` (+1 her left, along +Z; -1 her right), turned a little toward the camera.
func _build_bear(variant: int, side: float, time_offset: float) -> void:
	kind = Kind.BEAR
	var cub_at := CUB_AT * Vector3(1.0, 1.0, side) if variant == 1 else Vector3.INF
	_add(_cached("bear shade %s" % cub_at, func() -> ArrayMesh: return _bear_shade_mesh(cub_at)), _lit_material())
	_add_bear(self, variant == 2, time_offset)
	if variant == 1:
		var cub := Node3D.new()
		cub.position = cub_at
		cub.rotation.y = -0.45 * side
		cub.scale = Vector3.ONE * CUB_SIZE
		add_child(cub)
		_add_bear(cub, false, time_offset + 3.7)


## A bear's body under `parent`, and its head on a neck that turns.
func _add_bear(parent: Node3D, lying: bool, time_offset: float) -> void:
	_add(_cached("bear %s" % lying, func() -> ArrayMesh: return _bear_body_mesh(lying)), _lit_material(), parent)
	var neck := Node3D.new()
	neck.position = NECK_LYING if lying else NECK_STANDING
	parent.add_child(neck)
	_add(_cached("bear head", _bear_head_mesh), _lit_material(), neck)
	var rest := HEAD_REST_LYING if lying else HEAD_REST_STANDING
	neck.rotation.z = rest
	_heads.append([neck, rest, time_offset])


func _add(mesh: ArrayMesh, material: Material, parent: Node3D = null) -> void:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	(parent if parent else self).add_child(instance)


static func _cached(key: String, make: Callable) -> ArrayMesh:
	if not _mesh_cache.has(key):
		_mesh_cache[key] = make.call()
	return _mesh_cache[key]


## Lit like the snow blocks (the board's cells), so drifts and blocks match.
static func _lit_material() -> StandardMaterial3D:
	if _lit == null:
		_lit = StandardMaterial3D.new()
		_lit.vertex_color_use_as_albedo = true
		_lit.vertex_color_is_srgb = true
		_lit.cull_mode = BaseMaterial3D.CULL_DISABLED
	return _lit


## Light from inside: not shaded, so it glows the same whichever way the igloo is turned.
static func _glow_material() -> StandardMaterial3D:
	if _glow == null:
		_glow = StandardMaterial3D.new()
		_glow.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_glow.vertex_color_use_as_albedo = true
		_glow.vertex_color_is_srgb = true
		_glow.cull_mode = BaseMaterial3D.CULL_DISABLED
	return _glow


static func _cloth_material() -> ShaderMaterial:
	if _cloth == null:
		var shader := Shader.new()
		shader.code = CLOTH_SHADER
		_cloth = ShaderMaterial.new()
		_cloth.shader = shader
		_cloth.set_shader_parameter("cloth_length", CLOTH_LENGTH)
	return _cloth


## A small stable random number in 0..1 from two integers.
static func _noise(a: int, b: int) -> float:
	var h := ((a * 92821 + 17) ^ (b * 68917 + 5)) * 2654435761
	return float((h >> 16) & 0xffff) / 65535.0


## A snow block's colour: white to icy blue, varied block by block.
static func _block_color(a: int, b: int) -> Color:
	var n := _noise(a, b)
	return SNOW.lerp(ICE, n * 0.75) if n < 0.85 else SNOW.lerp(Color("#c3def0"), 0.7)


# --- Meshes -----------------------------------------------------------------------------------

## A point on the dome at elevation `theta` and turn `phi` (0 at the door), pushed out by `s`.
static func _dome(theta: float, phi: float, s := 1.0) -> Vector3:
	return Vector3(DOME_RADIUS * cos(theta) * cos(phi), DOME_HEIGHT * sin(theta), DOME_RADIUS * cos(theta) * sin(phi)) * s


## A point on the entrance arch at angle `a` (0 to π, over the top) and distance `x` out.
static func _arch(a: float, x: float, s := 1.0) -> Vector3:
	return Vector3(x, TUNNEL_HEIGHT * sin(a) * s, TUNNEL_WIDTH * cos(a) * s)


## How much a block bulges at (u, v) across its face: flat in the middle, rounded at the edges.
static func _pillow(u: float, v: float) -> float:
	return (1.0 - pow(2.0 * u - 1.0, 4.0)) * (1.0 - pow(2.0 * v - 1.0, 4.0))


## The dome's rings: for each, [low elevation, high elevation, blocks, first block's turn].
static func _rings() -> Array:
	var rings := []
	var row_angle := DOME_TOP / DOME_ROWS
	for row in DOME_ROWS:
		var ring := DOME_RADIUS * cos((row + 0.5) * row_angle)
		var n := maxi(5, roundi(TAU * ring / 0.34))
		rings.append([row * row_angle, (row + 1) * row_angle, n, TAU / n * 0.5 * (row % 2)])
	return rings


## Which block of its ring is the window.
static func _window_block() -> int:
	var ring: Array = _rings()[WINDOW_ROW]
	var step := TAU / int(ring[2])
	return posmod(roundi((WINDOW_ANGLE - float(ring[3])) / step - 0.5), int(ring[2]))


static func _igloo_mesh(extras: int) -> ArrayMesh:
	var b := Creature.Builder.new()
	var centre := Vector3.ZERO
	# The joints: a dome just under the blocks.
	b.ellipsoid(centre, Vector3(DOME_RADIUS, DOME_HEIGHT, DOME_RADIUS) * 0.975, GROUT, Basis.IDENTITY, 10, 28)

	# Rings of blocks, each ring's joints half a block round from the one below.
	var joint_theta := JOINT / ((DOME_RADIUS + DOME_HEIGHT) * 0.5)
	var window := _window_block()
	var rings := _rings()
	for row in DOME_ROWS:
		var ring: Array = rings[row]
		var t0: float = float(ring[0]) + (joint_theta * 0.5 if row > 0 else 0.0)
		var t1: float = float(ring[1]) - joint_theta * 0.5
		var n: int = ring[2]
		var step := TAU / n
		var joint_phi := JOINT / (DOME_RADIUS * cos((t0 + t1) * 0.5))
		for j in n:
			if row == WINDOW_ROW and j == window:
				continue
			var p0: float = float(ring[3]) + j * step + joint_phi * 0.5
			var p1: float = float(ring[3]) + (j + 1) * step - joint_phi * 0.5
			var color := _block_color(row, j)
			var shape := func(u: float, v: float) -> Vector3:
				return _dome(lerpf(t0, t1, v), lerpf(p0, p1, u), 1.0 + BULGE * _pillow(u, v))
			# Lower rings sit a little in the drift's shade.
			var paint := func(_u: float, v: float) -> Color:
				return color.darkened(0.1 * (1.0 - lerpf(t0, t1, v) / DOME_TOP))
			b.surface(shape, paint, 5, 3, centre)
	# The key block on top.
	var cap_from := DOME_TOP + joint_theta * 0.5
	var cap := func(u: float, v: float) -> Vector3:
		return _dome(lerpf(cap_from, PI * 0.5, v), TAU * u, 1.0 + BULGE * (1.0 - pow(1.0 - v, 4.0)))
	b.surface(cap, _block_color(9, 9), 16, 3, centre)

	_add_tunnel(b)
	_add_drift(b)
	match extras:
		1:
			_add_spare_blocks(b)
		2:
			_add_shovel(b)
	return b.mesh()


## The entrance: two rings of blocks over an arch, dark inside, with a drift along each side.
static func _add_tunnel(b: Creature.Builder) -> void:
	var start := DOME_RADIUS * 0.55
	var axis := Vector3(0.8, 0.0, 0.0)
	var grout := func(u: float, v: float) -> Vector3: return _arch(PI * u, lerpf(start, TUNNEL_END, v), 0.975)
	b.surface(grout, GROUT, 10, 2, axis)
	var bounds := [start, 0.99, TUNNEL_END]
	var joint := JOINT / ((TUNNEL_WIDTH + TUNNEL_HEIGHT) * 0.5)
	for r in 2:
		var x0: float = float(bounds[r]) + (JOINT * 0.5 if r > 0 else 0.0)
		var x1: float = float(bounds[r + 1]) - (JOINT * 0.5 if r == 0 else 0.0)
		var n := 4 + r
		for j in n:
			var a0 := PI * j / n + (joint * 0.5 if j > 0 else 0.0)
			var a1 := PI * (j + 1) / n - (joint * 0.5 if j < n - 1 else 0.0)
			var shape := func(u: float, v: float) -> Vector3:
				return _arch(lerpf(a0, a1, u), lerpf(x0, x1, v), 1.0 + BULGE * 1.4 * _pillow(u, v))
			b.surface(shape, _block_color(20 + r, j), 4, 3, axis)
	# The blocks' thickness round the mouth.
	var mouth := func(u: float, v: float) -> Vector3: return _arch(PI * u, TUNNEL_END + 0.004, lerpf(TUNNEL_INNER, 1.0, v))
	b.surface(mouth, _block_color(30, 1), 10, 1, Vector3(start, 0.0, 0.0))
	# The dark inside, deepening toward the door.
	var inside := func(u: float, v: float) -> Vector3: return _arch(PI * u, lerpf(TUNNEL_DOOR, TUNNEL_END, v), TUNNEL_INNER)
	var inside_paint := func(_u: float, v: float) -> Color: return TUNNEL_DEEP.lerp(SNOW_SHADE.darkened(0.15), v * v)
	b.surface(inside, inside_paint, 10, 3, axis, true)
	for side in [1.0, -1.0]:
		b.ellipsoid(Vector3(0.95, 0.0, TUNNEL_WIDTH * 1.15 * side), Vector3(0.32, 0.1, 0.13), SNOW_TOP, Basis(Vector3.UP, 0.1 * side), 8, 14)


## The drift round the base: deep in the shade of the wall, thinning out to the snow's top, and
## dug away in front of the door.
static func _add_drift(b: Creature.Builder) -> void:
	var shape := func(u: float, v: float) -> Vector3:
		var phi := TAU * u
		var r := lerpf(DOME_RADIUS * 0.92, DOME_RADIUS * 1.42, v) * (1.0 + 0.05 * sin(phi * 3.0 + 0.7) * v)
		var dug := smoothstep(0.38, 0.62, absf(wrapf(phi, -PI, PI)))
		return Vector3(r * cos(phi), 0.004 + 0.09 * pow(1.0 - v, 2.2) * dug, r * sin(phi))
	var paint := func(_u: float, v: float) -> Color: return SNOW_SHADE.lerp(SNOW_TOP, smoothstep(0.0, 0.55, v))
	b.surface(shape, paint, 40, 4, Vector3(0.0, -5.0, 0.0))


## Spare blocks stacked by the wall.
static func _add_spare_blocks(b: Creature.Builder) -> void:
	var at := Vector3(-0.12, 0.0, 1.0)
	var block := Vector3(0.3, 0.16, 0.19)
	b.ellipsoid(at, Vector3(0.48, 0.05, 0.24), SNOW_TOP, Basis.IDENTITY, 6, 14)
	# Icier than the dome's blocks, so their lit tops still read against the snow.
	b.box(at + Vector3(-0.17, 0.08, 0.0), block, ICE.darkened(0.04), Basis(Vector3.UP, 0.12))
	b.box(at + Vector3(0.16, 0.08, 0.02), block, ICE.darkened(0.1), Basis(Vector3.UP, -0.08))
	b.box(at + Vector3(0.0, 0.24, 0.0), block, ICE, Basis(Vector3.UP, 0.35))


## A shovel stuck in a heap of dug snow.
static func _add_shovel(b: Creature.Builder) -> void:
	var at := Vector3(0.45, 0.0, -1.0)
	var heap := func(d: Vector3) -> Color: return SNOW_TOP.lerp(SNOW_SHADE, maxf(0.0, -d.y) * 0.6)
	b.ellipsoid(at, Vector3(0.24, 0.13, 0.2), heap, Basis.IDENTITY, 8, 16)
	var lean := Basis(Vector3(1.0, 0.0, 0.3).normalized(), 0.32)
	var foot := at + Vector3(0.0, 0.06, 0.0)
	var grip := foot + lean * Vector3(0.0, 0.62, 0.0)
	b.box(foot + lean * Vector3(0.0, 0.04, 0.0), Vector3(0.17, 0.2, 0.025), STEEL, lean)
	b.cylinder(foot + lean * Vector3(0.0, 0.1, 0.0), grip, 0.022, WOOD, 8)
	b.cylinder(grip + lean * Vector3(-0.07, 0.0, 0.0), grip + lean * Vector3(0.07, 0.0, 0.0), 0.024, Color("#e5761a"), 8)


## The warm light inside: the door at the back of the tunnel, its glow on the tunnel floor, and
## the window block.
static func _igloo_glow_mesh() -> ArrayMesh:
	var b := Creature.Builder.new()
	var door := func(u: float, v: float) -> Vector3: return _arch(PI * u, TUNNEL_DOOR, TUNNEL_INNER * 0.92 * (1.0 - v))
	var door_paint := func(_u: float, v: float) -> Color: return GLOW_WARM.darkened(0.3).lerp(GLOW_HOT, v)
	b.surface(door, door_paint, 10, 3, Vector3.ZERO)
	var floor := func(u: float, v: float) -> Vector3:
		return Vector3(lerpf(TUNNEL_DOOR, TUNNEL_END - 0.02, v), 0.006, TUNNEL_WIDTH * TUNNEL_INNER * 0.98 * (2.0 * u - 1.0))
	var floor_paint := func(u: float, v: float) -> Color:
		var middle := 1.0 - pow(2.0 * u - 1.0, 2.0)
		return SNOW_SHADE.darkened(0.2).lerp(GLOW_WARM, (1.0 - v) * (1.0 - v) * middle * 0.9)
	b.surface(floor, floor_paint, 4, 4, Vector3(0.8, -1.0, 0.0))
	# The window: a pane of ice where a block would be, lit from inside, set in the joints.
	var ring: Array = _rings()[WINDOW_ROW]
	var step := TAU / int(ring[2])
	var p0: float = float(ring[3]) + _window_block() * step
	var inset_phi := JOINT * 2.0 / (DOME_RADIUS * cos((float(ring[0]) + float(ring[1])) * 0.5))
	var inset_theta := JOINT * 2.0 / ((DOME_RADIUS + DOME_HEIGHT) * 0.5)
	var t0: float = float(ring[0]) + inset_theta
	var t1: float = float(ring[1]) - inset_theta
	var pane := func(u: float, v: float) -> Vector3:
		return _dome(lerpf(t0, t1, v), lerpf(p0 + inset_phi, p0 + step - inset_phi, u), 0.995)
	var pane_paint := func(u: float, v: float) -> Color:
		return GLOW_WARM.lerp(GLOW_HOT, (1.0 - pow(2.0 * u - 1.0, 2.0)) * (1.0 - pow(2.0 * v - 1.0, 2.0)))
	b.surface(pane, pane_paint, 4, 3, Vector3.ZERO)
	return b.mesh()


## The pole on its cairn of packed snow, with a gold knob on top (the cloth is its own mesh).
static func _flag_mesh() -> ArrayMesh:
	var b := Creature.Builder.new()
	var drift := func(u: float, v: float) -> Vector3:
		var r := lerpf(0.18, 0.5, v)
		return Vector3(r * cos(TAU * u), 0.004 + 0.07 * pow(1.0 - v, 2.0), r * sin(TAU * u))
	var drift_paint := func(_u: float, v: float) -> Color: return SNOW_SHADE.lerp(SNOW_TOP, smoothstep(0.0, 0.6, v))
	b.surface(drift, drift_paint, 24, 3, Vector3(0.0, -5.0, 0.0))
	var shade := func(d: Vector3) -> Color: return SNOW_TOP.lerp(SNOW_SHADE, clampf(-d.y, 0.0, 1.0) * 0.7)
	b.ellipsoid(Vector3(0.0, 0.04, 0.0), Vector3(0.26, 0.14, 0.25), shade, Basis.IDENTITY, 8, 16)
	b.ellipsoid(Vector3(0.03, 0.19, -0.02), Vector3(0.17, 0.1, 0.16), shade, Basis(Vector3.UP, 0.6), 8, 14)
	b.ellipsoid(Vector3(-0.02, 0.29, 0.03), Vector3(0.1, 0.07, 0.1), shade, Basis.IDENTITY, 6, 12)
	b.cylinder(Vector3(0.0, 0.1, 0.0), Vector3(0.0, POLE_HEIGHT, 0.0), 0.026, WOOD, 8)
	b.ellipsoid(Vector3(0.0, POLE_HEIGHT + 0.035, 0.0), Vector3.ONE * 0.05, GOLD, Basis.IDENTITY, 6, 10)
	return b.mesh()


## A swallowtail flag in the XY plane, flying along +X from the pole, with a stripe along it
## (three strips, so the stripe's edges stay sharp).
static func _cloth_mesh(variant: int) -> ArrayMesh:
	var b := Creature.Builder.new()
	var colors: Array = FLAG_COLORS[variant]
	var top := POLE_HEIGHT - 0.04
	for band in [[0.0, 0.38, colors[0]], [0.38, 0.62, colors[1]], [0.62, 1.0, colors[0]]]:
		var v0: float = band[0]
		var v1: float = band[1]
		var shape := func(u: float, v: float) -> Vector3:
			var h := lerpf(v0, v1, v)
			var reach := CLOTH_LENGTH - CLOTH_NOTCH * (1.0 - absf(2.0 * h - 1.0))
			return Vector3(0.03 + u * reach, top - h * CLOTH_HEIGHT, 0.0)
		b.surface(shape, band[2], 12, 2, Vector3(0.3, top, -1.0))
	return b.mesh()


## A ring of drifted snow round something standing at `at`: deepest against it, thinning out to
## the snow's top.
static func _add_base_drift(b: Creature.Builder, at: Vector3, inner: float, outer: float, height: float) -> void:
	var drift := func(u: float, v: float) -> Vector3:
		var r := lerpf(inner, outer, v) * (1.0 + 0.06 * sin(TAU * u * 3.0 + at.x * 5.0) * v)
		return at + Vector3(r * cos(TAU * u), 0.004 + height * pow(1.0 - v, 2.0), r * sin(TAU * u))
	var paint := func(_u: float, v: float) -> Color: return SNOW_SHADE.lerp(SNOW_TOP, smoothstep(0.0, 0.6, v))
	b.surface(drift, paint, 24, 3, at + Vector3(0.0, -5.0, 0.0))


# --- Pines ------------------------------------------------------------------------------------

static func _pines_mesh(variant: int) -> ArrayMesh:
	var b := Creature.Builder.new()
	var trees: Array = GROVES[variant]
	for tree: Array in trees:
		_add_base_drift(b, tree[0], 0.06, 0.42 * float(tree[1]), 0.06 * float(tree[1]))
	for i in trees.size():
		var tree: Array = trees[i]
		_add_pine(b, tree[0], tree[1], variant * 5 + i)
	return b.mesh()


## A pine `height` tall: a short trunk under four drooping tiers of branches, each snow-capped
## on top and dark underneath.
static func _add_pine(b: Creature.Builder, at: Vector3, height: float, seed: int) -> void:
	b.cylinder(at + Vector3(0.0, -0.02, 0.0), at + Vector3(0.0, height * 0.32, 0.0), height * 0.045, BARK, 8)
	var branches := 7.0
	for k in 4:
		var base_y := height * (0.17 + k * 0.19)
		var tall := height * (0.36 - k * 0.035)
		var tip_y := base_y + tall
		var radius := height * (0.29 - k * 0.055)
		var twist := _noise(seed, k) * TAU
		var snow_line := 0.4 + 0.12 * _noise(seed, k + 7)
		var green := PINE.lerp(PINE_DARK, _noise(seed, k + 3) * 0.35)
		# Branch tips reach out and sag a little; between them the tier tucks in.
		var rim := func(phi: float, v: float) -> Vector3:
			var branch := 0.5 + 0.5 * cos(phi * branches)
			var r := radius * v * (0.86 + 0.18 * branch * v)
			var y := tip_y - tall * v - height * 0.04 * v * v * branch
			return at + Vector3(r * cos(phi), y, r * sin(phi))
		var skirt := func(u: float, v: float) -> Vector3: return rim.call(TAU * u + twist, v)
		var paint := func(u: float, v: float) -> Color:
			var phi := TAU * u + twist
			# Snow lies thickest on top and out along the branches.
			var edge := snow_line + 0.1 * sin(phi * 5.0 + k) + 0.12 * (0.5 + 0.5 * cos(phi * branches))
			return SNOW.lerp(green.lerp(PINE_DARK, v * 0.4), smoothstep(edge - 0.05, edge + 0.05, v))
		b.surface(skirt, paint, 35, 5, at + Vector3(0.0, base_y - tall, 0.0))
		var under := func(u: float, v: float) -> Vector3:
			var edge: Vector3 = rim.call(TAU * u + twist, 1.0)
			return edge.lerp(at + Vector3(0.0, base_y + tall * 0.3, 0.0), v)
		b.surface(under, PINE_DARK.darkened(0.25), 35, 1, at + Vector3(0.0, tip_y + 2.0, 0.0))


# --- Polar bears ------------------------------------------------------------------------------

## Fur, shaded toward the belly. Takes the unit direction from a part's centre.
static func _fur(d: Vector3) -> Color:
	return FUR_SHADE.lerp(FUR, smoothstep(-0.75, 0.35, d.y))


## A bear's body and legs (the head is its own mesh, on the neck), facing +X.
static func _bear_body_mesh(lying: bool) -> ArrayMesh:
	var b := Creature.Builder.new()
	var fur := func(d: Vector3) -> Color: return _fur(d)
	if lying:
		b.ellipsoid(Vector3(-0.05, 0.21, 0.0), Vector3(0.56, 0.21, 0.26), fur)
		b.ellipsoid(Vector3(0.22, 0.24, 0.0), Vector3(0.2, 0.18, 0.21), fur)
		b.ellipsoid(Vector3(0.43, 0.25, 0.0), Vector3(0.2, 0.12, 0.12), fur, Basis(Vector3.BACK, -0.1))
		for side in [1.0, -1.0]:
			# Forelegs stretched out in front, hind legs tucked along the flank.
			b.ellipsoid(Vector3(0.46, 0.065, 0.12 * side), Vector3(0.2, 0.065, 0.075), fur, Basis(Vector3.UP, -0.08 * side))
			b.ellipsoid(Vector3(0.64, 0.045, 0.13 * side), Vector3(0.085, 0.045, 0.08), FUR)
			b.ellipsoid(Vector3(-0.3, 0.1, 0.22 * side), Vector3(0.22, 0.1, 0.08), fur, Basis(Vector3.UP, 0.3 * side))
			b.ellipsoid(Vector3(-0.1, 0.05, 0.25 * side), Vector3(0.1, 0.045, 0.07), FUR)
		b.ellipsoid(Vector3(-0.54, 0.24, 0.0), Vector3.ONE * 0.05, fur)
		return b.mesh()
	b.ellipsoid(Vector3(-0.04, 0.47, 0.0), Vector3(0.52, 0.235, 0.215), fur)
	b.ellipsoid(Vector3(0.18, 0.5, 0.0), Vector3(0.24, 0.2, 0.2), fur)
	b.ellipsoid(Vector3(0.41, 0.49, 0.0), Vector3(0.21, 0.135, 0.125), fur, Basis(Vector3.BACK, -0.3))
	# Mid-stride: one foreleg and the other side's hind leg forward. [x, side, swing]
	for leg in [[0.24, 1.0, 0.12], [0.24, -1.0, -0.1], [-0.3, 1.0, -0.1], [-0.3, -1.0, 0.12]]:
		var x: float = leg[0]
		var z: float = 0.1 * float(leg[1])
		var swing: float = leg[2]
		var hip := Vector3(x, 0.4, z)
		var foot := Vector3(x + 0.42 * sin(swing), 0.04, z)
		var thick := 0.085 if x > 0.0 else 0.1
		b.ellipsoid(hip.lerp(foot, 0.5), Vector3(thick, hip.distance_to(foot) * 0.5 + 0.04, thick * 0.9), fur, Basis(Vector3.BACK, swing))
		b.ellipsoid(foot + Vector3(0.035, -0.005, 0.0), Vector3(0.1, 0.04, 0.075), FUR)
	b.ellipsoid(Vector3(-0.5, 0.52, 0.0), Vector3.ONE * 0.05, fur)
	return b.mesh()


## A bear's head, from the neck it turns on, looking along +X: a long skull, a narrow snout with
## a black nose, small dark eyes and round ears.
static func _bear_head_mesh() -> ArrayMesh:
	var b := Creature.Builder.new()
	var fur := func(d: Vector3) -> Color: return _fur(d)
	b.ellipsoid(Vector3(0.0, 0.0, 0.0), Vector3(0.1, 0.1, 0.1), fur)
	b.ellipsoid(Vector3(0.12, 0.01, 0.0), Vector3(0.15, 0.115, 0.11), fur)
	b.ellipsoid(Vector3(0.27, -0.03, 0.0), Vector3(0.11, 0.07, 0.068), fur)
	b.ellipsoid(Vector3(0.37, -0.015, 0.0), Vector3(0.028, 0.026, 0.036), BEAR_DARK)
	for side in [1.0, -1.0]:
		b.ellipsoid(Vector3(0.2, 0.05, 0.068 * side), Vector3.ONE * 0.019, BEAR_DARK)
		b.ellipsoid(Vector3(0.06, 0.105, 0.075 * side), Vector3(0.035, 0.038, 0.022), FUR, Basis(Vector3.BACK, 0.3))
	return b.mesh()


## The bear's soft shade on the snow, and its cub's at `cub_at` (Vector3.INF for none).
static func _bear_shade_mesh(cub_at: Vector3) -> ArrayMesh:
	var b := Creature.Builder.new()
	var patches := [[Vector3.ZERO, Vector2(0.72, 0.36)]]
	if cub_at.is_finite():
		patches.append([cub_at, Vector2(0.72, 0.36) * CUB_SIZE])
	for patch: Array in patches:
		var at: Vector3 = patch[0]
		var r: Vector2 = patch[1]
		var shade := func(u: float, v: float) -> Vector3: return at + Vector3(r.x * v * cos(TAU * u), 0.004, r.y * v * sin(TAU * u))
		var paint := func(_u: float, v: float) -> Color: return SNOW_SHADE.lerp(SNOW_TOP, smoothstep(0.2, 1.0, v))
		b.surface(shade, paint, 20, 3, at + Vector3(0.0, -5.0, 0.0))
	return b.mesh()


# --- Boulders ---------------------------------------------------------------------------------

static func _rocks_mesh(variant: int) -> ArrayMesh:
	var b := Creature.Builder.new()
	var boulders: Array = BOULDERS[variant]
	for rock: Array in boulders:
		var at: Vector3 = rock[0]
		var radii: Vector3 = rock[1]
		var reach := maxf(radii.x, radii.z)
		_add_base_drift(b, Vector3(at.x, 0.0, at.z), reach * 0.8, reach * 1.45, radii.y * 0.25)
	for i in boulders.size():
		var rock: Array = boulders[i]
		_add_boulder(b, rock[0], rock[1], rock[2], variant * 7 + i)
	return b.mesh()


## A lumpy boulder with snow on its top, sunk into the snow.
static func _add_boulder(b: Creature.Builder, at: Vector3, radii: Vector3, turn: float, seed: int) -> void:
	var turned := Basis(Vector3.UP, turn)
	var s := float(seed)
	var direction := func(u: float, v: float) -> Vector3:
		var theta := PI * v
		return Vector3(sin(theta) * cos(TAU * u), cos(theta), sin(theta) * sin(TAU * u))
	var shape := func(u: float, v: float) -> Vector3:
		var d: Vector3 = direction.call(u, v)
		var phi := TAU * u
		var lump := 1.0 + 0.1 * sin(phi * 3.0 + s) * sin(PI * v * 2.0) + 0.06 * sin(phi * 5.0 + v * 9.0 + s * 1.7) * sin(PI * v)
		# A flatter top, where the snow sits.
		d.y = minf(d.y, 0.86)
		return at + turned * (d * radii * lump)
	var paint := func(u: float, v: float) -> Color:
		var d: Vector3 = direction.call(u, v)
		var edge := 0.7 + 0.1 * sin(TAU * u * 4.0 + s) + 0.05 * sin(TAU * u * 9.0 + s * 3.0)
		var stone := ROCK.lerp(ROCK_DARK, clampf(0.6 - d.y, 0.0, 1.0) * 0.6 + _noise(seed, int(u * 6.0) + int(v * 5.0) * 7) * 0.2)
		return stone.lerp(SNOW, smoothstep(edge - 0.06, edge + 0.06, d.y))
	b.surface(shape, paint, 24, 14, at)
