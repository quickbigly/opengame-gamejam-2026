class_name Creature
extends Node3D
## One animal on the board as a real 3D model, so it reads right from every heading it
## slides or bounces at. Models are built from lit primitive shapes (ellipsoids, cones, a
## striped tube) baked into one vertex-coloured mesh per rigid part, cached per kind and shared
## by every creature of that kind: no image or model files, and one material per tint.
##
## Model space: +X is forward, +Y up, the feet stand on y = 0, and one unit is the ball's
## radius (the board scales the node by it). The board sets `position` and turns the node to
## face the ball's heading (`yaw`); `animate` moves the parts.

const NAVY := Color("#1f2a3c")
const DARK := Color("#131b28")
const WHITE := Color("#fbfdff")
const YELLOW := Color("#ffd25a")
const ORANGE := Color("#f5a524")
const EYE := Color("#0c1018")

## How fast a creature turns to a new heading, per second (exponential).
const TURN_RATE := 22.0
## A Drifter spins in its tube this fast, radians per second.
const SPIN_RATE := 2.6

var kind := Ball.Kind.BASIC
## Which ball this model shows: when the slot is given another ball it snaps to the new heading.
var ball: Ball
## Facing, radians about +Y (0 faces +X).
var yaw := 0.0

var _body: Node3D
var _flippers: Array[Node3D] = []
var _feet: Array[Node3D] = []
var _roll: Node3D
var _heads: Node3D
var _meshes: Array[MeshInstance3D] = []
var _tint := Color(-1, -1, -1)
var _roll_angle := 0.0
var _phase := 0.0

static var _mesh_cache := {}
static var _material_cache := {}


## A model for a kind of ball.
## `phase` offsets its animation, so a crowd doesn't move in step.
static func of_kind(ball_kind: Ball.Kind, phase := 0.0) -> Creature:
	var creature := Creature.new()
	creature.kind = ball_kind
	creature._phase = phase
	match ball_kind:
		Ball.Kind.BIG:
			creature._build_walrus()
		Ball.Kind.SPLITTER:
			creature._build_snowball()
		Ball.Kind.DRIFTER:
			creature._build_tuber()
		_:
			creature._build_bird(ball_kind == Ball.Kind.SWIFT)
	return creature


## Turns toward the ball's heading (or spins, for a Drifter). `snap` turns at once.
func face(heading: Vector2, dt: float, snap: bool) -> void:
	if kind == Ball.Kind.DRIFTER:
		# The tube spins the way its path curves, faster just after a bounce kicks it.
		var spin := ball.turn_rate / Ball.DRIFT_RATE if ball and ball.turn_rate != 0.0 else 1.0
		yaw = wrapf(yaw + dt * SPIN_RATE * spin, -PI, PI)
	elif heading != Vector2.ZERO:
		# Board (x, y) is world (x, z); a turn of `a` about +Y takes +X to (cos a, 0, -sin a).
		var target := atan2(-heading.y, heading.x)
		yaw = target if snap else lerp_angle(yaw, target, 1.0 - exp(-TURN_RATE * dt))
	rotation = Vector3(0.0, yaw, 0.0)


## Tints every part (locked and frozen creatures are drawn tinted).
func set_tint(tint: Color) -> void:
	if tint == _tint:
		return
	_tint = tint
	var material := _material(tint)
	for mesh in _meshes:
		mesh.material_override = material


## Moves the parts: a waddle, a galumph, a roll or a bob. `speed` is in model units per second;
## `still` holds the rest pose (frozen, or reduced motion). Each kind also shows its habit (from
## `ball`, when it has one): a penguin flattens onto its belly as it speeds up, a puffin crouches
## and hops, a walrus slumps nose down to rest. Reduced motion keeps the poses but not the bob.
func animate(now: float, dt: float, speed: float, still: bool) -> void:
	var t := now + _phase
	var pace := ball.pace if ball else 1.0
	match kind:
		Ball.Kind.BIG:
			# The galumph fades out as it slows to rest; resting, it lies nose down.
			var w := t * 5.0
			var move := 0.0 if still else pace
			var slump := (1.0 - pace) * -0.16
			_body.rotation = Vector3(0.0, 0.0, sin(w) * 0.07 * move + slump)
			_body.position.y = absf(sin(w)) * 0.1 * move
			for i in _flippers.size():
				var side := 1.0 if i == 0 else -1.0
				_flippers[i].rotation = Vector3(0.0, sin(w + i * PI) * 0.45 * side * move, 0.0)
		Ball.Kind.SPLITTER:
			if not still:
				_roll_angle = wrapf(_roll_angle + speed * dt / SNOW_RADIUS, 0.0, TAU)
			# Rolling forward turns the top toward +X: a negative turn about +Z.
			_roll.rotation = Vector3(0.0, 0.0, -_roll_angle)
			_heads.rotation = Vector3.ZERO if still else Vector3(sin(t * 7.0) * 0.08, 0.0, 0.0)
		Ball.Kind.DRIFTER:
			_body.position.y = 0.0 if still else sin(t * 4.0) * 0.06
			_body.rotation = Vector3.ZERO if still else Vector3(sin(t * 2.0) * 0.08, 0.0, cos(t * 2.0) * 0.08)
		_:
			var swift := kind == Ball.Kind.SWIFT
			var w := t * (17.0 if swift else 12.0)
			var flap := 0.0 if still else (absf(sin(w * 1.5)) * 0.7 if swift else sin(w) * 0.12)
			# Waddle: rock side to side, leaning into the slide, stepping with each rock. A penguin
			# leans further forward the faster it's sliding (pace 0.9 to 1.1).
			var lean := -0.14 if swift else -0.08 - maxf(0.0, pace - Ball.SLIDE_MIN) * 1.0
			_body.rotation = Vector3(0.0 if still else sin(w) * 0.13, 0.0, lean)
			_body.position.y = 0.0
			var hop := ball.hop_progress() if ball else -1.0
			var crouch := ball.crouch_progress() if ball else -1.0
			if hop >= 0.0:
				# In the air: up and down in an arc, wings beating, feet tucked.
				_body.position.y = sin(PI * hop) * 1.1
				flap = absf(sin(t * 40.0)) * 1.1 if not still else 0.9
			elif crouch >= 0.0:
				# Crouching to jump: sink and tip forward.
				_body.position.y = -sin(PI * 0.5 * crouch) * 0.22
				_body.rotation.z = lean - sin(PI * 0.5 * crouch) * 0.25
			for i in _feet.size():
				var lift := 0.0 if still or hop >= 0.0 or crouch >= 0.0 else maxf(0.0, sin(w + i * PI)) * 0.16
				_feet[i].position.y = lift + (_body.position.y if hop >= 0.0 else 0.0)
			for i in _flippers.size():
				var side := 1.0 if i == 0 else -1.0
				_flippers[i].rotation = Vector3(-side * (0.22 + flap), 0.0, 0.0)


# --- Rigs -------------------------------------------------------------------------------------

const SNOW_RADIUS := 1.15


## A penguin, or a puffin when `puffin`: body and head rock together; flippers and feet move.
func _build_bird(puffin: bool) -> void:
	var key := "puffin" if puffin else "penguin"
	_body = _node(self)
	_add_mesh(_body, _cached(key, func() -> ArrayMesh: return _bird_mesh(puffin)))
	var shoulder := Vector3(-0.05, 2.05, 0.86) if puffin else Vector3(-0.05, 2.2, 0.9)
	_add_flippers(_body, shoulder, puffin)
	var foot_mesh := _cached("bird_foot %s" % puffin, func() -> ArrayMesh:
		var color := Color("#f07a2a") if puffin else ORANGE
		return Builder.new().ellipsoid(Vector3(0.18, 0.08, 0.0), Vector3(0.42, 0.09, 0.24), color).mesh())
	for side in [1.0, -1.0]:
		var foot := _node(self, Vector3(0.22, 0.0, 0.36 * side))
		_add_mesh(foot, foot_mesh)
		_feet.append(foot)


func _add_flippers(parent: Node3D, shoulder: Vector3, puffin: bool) -> void:
	var length := 0.75 if puffin else 0.85
	var flipper_mesh := _cached("flipper %s" % puffin, func() -> ArrayMesh:
		return Builder.new().ellipsoid(Vector3(0.0, -length, 0.0), Vector3(0.3, length, 0.12), DARK).mesh())
	for side in [1.0, -1.0]:
		var flipper := _node(parent, Vector3(shoulder.x, shoulder.y, shoulder.z * side))
		_add_mesh(flipper, flipper_mesh)
		_flippers.append(flipper)


func _build_walrus() -> void:
	_body = _node(self)
	_add_mesh(_body, _cached("walrus", _walrus_mesh))
	var flipper_mesh := _cached("walrus_flipper", func() -> ArrayMesh:
		return Builder.new().ellipsoid(Vector3(0.1, 0.0, 0.22), Vector3(0.42, 0.09, 0.3), Color("#6b4532")).mesh())
	for side in [1.0, -1.0]:
		var flipper := _node(_body, Vector3(0.4, 0.12, 0.6 * side))
		flipper.scale.z = side
		_add_mesh(flipper, flipper_mesh)
		_flippers.append(flipper)


## Two chicks poking out of a rolling snowball.
func _build_snowball() -> void:
	_roll = _node(self, Vector3(0.0, SNOW_RADIUS, 0.0))
	_add_mesh(_roll, _cached("snowball", _snowball_mesh))
	_heads = _node(self, Vector3(0.0, SNOW_RADIUS, 0.0))
	_add_mesh(_heads, _cached("chicks", _chicks_mesh))


## A small penguin in a striped inner tube; the whole thing spins.
func _build_tuber() -> void:
	_add_mesh(self, _cached("tube", func() -> ArrayMesh:
		return Builder.new().striped_torus(Vector3(0.0, 0.42, 0.0), 1.05, 0.4, [Color("#e5484d"), Color("#ffffff")], 10).mesh()))
	_body = _node(self, Vector3.ZERO)
	_body.scale = Vector3.ONE * 0.72
	_add_mesh(_body, _cached("penguin", func() -> ArrayMesh: return _bird_mesh(false)))
	# Flippers spread out over the tube.
	_add_flippers(_body, Vector3(-0.05, 2.2, 0.9), false)
	_flippers[0].rotation.x = -0.95
	_flippers[1].rotation.x = 0.95


func _node(parent: Node3D, at := Vector3.ZERO) -> Node3D:
	var node := Node3D.new()
	node.position = at
	parent.add_child(node)
	return node


func _add_mesh(parent: Node3D, mesh: ArrayMesh) -> void:
	var instance := MeshInstance3D.new()
	instance.mesh = mesh
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(instance)
	_meshes.append(instance)


static func _cached(key: String, make: Callable) -> ArrayMesh:
	if not _mesh_cache.has(key):
		_mesh_cache[key] = make.call()
	return _mesh_cache[key]


static func _material(tint: Color) -> ShaderMaterial:
	var key := tint.to_html()
	if not _material_cache.has(key):
		_material_cache[key] = Materials.lit(tint, 0.75, 0.3)
	return _material_cache[key]


# --- Meshes -----------------------------------------------------------------------------------

## Body and head of a penguin (navy back, white belly, white eye patches) or a puffin (white
## face disc, big striped beak).
static func _bird_mesh(puffin: bool) -> ArrayMesh:
	var b := Builder.new()
	var body_centre := Vector3(0.0, 1.3, 0.0) if puffin else Vector3(0.0, 1.4, 0.0)
	var body_radii := Vector3(0.9, 1.22, 0.86) if puffin else Vector3(0.95, 1.36, 0.92)
	b.ellipsoid(body_centre, body_radii, func(d: Vector3) -> Color:
		return WHITE if d.x > 0.32 and d.y < 0.72 else NAVY)
	# Tail.
	b.cone(Vector3(-0.75, 0.45, 0.0), Vector3(-1.2, 0.12, 0.0), 0.26, 0.3, NAVY)
	if puffin:
		var head := Vector3(0.16, 2.72, 0.0)
		var r := 0.74
		b.ellipsoid(head, Vector3.ONE * r, func(d: Vector3) -> Color:
			return Color("#eef1f4") if d.x > 0.05 and d.y > -0.65 and d.y < 0.5 else NAVY)
		for side in [1.0, -1.0]:
			b.ellipsoid(head + Vector3(0.6, 0.2, 0.55 * side).normalized() * r * 0.97, Vector3.ONE * 0.11, EYE)
		# The beak: a tall flat wedge, yellow at the base, red-orange to the tip.
		var base := head + Vector3(r * 0.86, -0.08, 0.0)
		b.ellipsoid(base, Vector3(0.1, 0.3, 0.15), Color("#f5b324"))
		b.cone(base + Vector3(0.04, 0.0, 0.0), base + Vector3(0.62, -0.12, 0.0), 0.32, 0.13, Color("#e8562a"))
	else:
		var head := Vector3(0.18, 2.95, 0.0)
		var r := 0.78
		b.ellipsoid(head, Vector3.ONE * r, func(d: Vector3) -> Color:
			return WHITE if d.x > 0.22 and absf(d.z) > 0.22 and d.y > -0.4 and d.y < 0.5 else NAVY)
		for side in [1.0, -1.0]:
			b.ellipsoid(head + Vector3(0.66, 0.16, 0.5 * side).normalized() * r * 0.97, Vector3.ONE * 0.13, EYE)
			# Yellow neck patches.
			b.ellipsoid(Vector3(0.22, 2.32, 0.6 * side), Vector3(0.24, 0.16, 0.14), YELLOW)
		var base := head + Vector3(r * 0.85, -0.12, 0.0)
		b.cone(base, base + Vector3(0.58, -0.1, 0.0), 0.17, 0.15, ORANGE)
	return b.mesh()


static func _walrus_mesh() -> ArrayMesh:
	var b := Builder.new()
	var brown := Color("#86593f")
	b.ellipsoid(Vector3(-0.15, 0.62, 0.0), Vector3(1.2, 0.74, 0.95), func(d: Vector3) -> Color:
		return Color("#a0715a") if d.y < -0.35 else brown)
	# Rear flippers.
	for side in [1.0, -1.0]:
		b.ellipsoid(Vector3(-1.2, 0.1, 0.3 * side), Vector3(0.42, 0.08, 0.26), Color("#6b4532"), Basis(Vector3.UP, 0.35 * side))
	var head := Vector3(0.75, 1.12, 0.0)
	b.ellipsoid(head, Vector3(0.6, 0.58, 0.62), Color("#976750"))
	for side in [1.0, -1.0]:
		b.ellipsoid(head + Vector3(0.44, -0.18, 0.2 * side), Vector3(0.26, 0.24, 0.26), Color("#d4a382"))
		b.cone(head + Vector3(0.5, -0.32, 0.17 * side), head + Vector3(0.62, -0.95, 0.2 * side), 0.075, 0.075, Color("#fffaf0"))
		b.ellipsoid(head + Vector3(0.34, 0.22, 0.32 * side), Vector3.ONE * 0.08, EYE)
	b.ellipsoid(head + Vector3(0.68, -0.02, 0.0), Vector3(0.1, 0.07, 0.12), Color("#3f281f"))
	return b.mesh()


## The snowball, centred on the origin, with a blue zigzag band around its forward axis so its
## roll shows.
static func _snowball_mesh() -> ArrayMesh:
	var paint := func(d: Vector3) -> Color:
		var wave := 0.24 * sin(7.0 * atan2(d.y, d.z))
		return Color("#2f6f9e") if absf(d.x - wave) < 0.13 else Color("#f7fbfe")
	return Builder.new().ellipsoid(Vector3.ZERO, Vector3.ONE * SNOW_RADIUS, paint, Basis.IDENTITY, 18, 28).mesh()


## Two chick heads at the snowball's top, turned a little apart (origin at the ball's centre).
static func _chicks_mesh() -> ArrayMesh:
	var b := Builder.new()
	for side in [1.0, -1.0]:
		var turn := Basis(Vector3.UP, -0.55 * side)
		var head := Vector3(0.05, SNOW_RADIUS * 0.82, 0.42 * side)
		var r := 0.46
		var face := func(d: Vector3) -> Color:
			return WHITE if d.x > 0.3 and d.y > -0.5 and d.y < 0.5 else NAVY
		b.ellipsoid(head, Vector3.ONE * r, face, turn)
		for eye in [1.0, -1.0]:
			b.ellipsoid(head + turn * (Vector3(0.7, 0.2, 0.4 * eye).normalized() * r * 0.97), Vector3.ONE * 0.075, EYE)
		var base := head + turn * Vector3(r * 0.85, -0.08, 0.0)
		b.cone(base, base + turn * Vector3(0.34, -0.06, 0.0), 0.1, 0.09, ORANGE)
	return b.mesh()


## Collects shapes into one vertex-coloured triangle mesh.
class Builder:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()

	## An ellipsoid. `paint` is a Color, or a Callable taking the unit direction from the
	## centre (before scaling and turning) and giving a Color.
	func ellipsoid(centre: Vector3, radii: Vector3, paint: Variant, turn := Basis.IDENTITY, rings := 12, segments := 20) -> Builder:
		var start := verts.size()
		for i in rings + 1:
			var theta := PI * i / rings
			for j in segments + 1:
				var phi := TAU * j / segments
				var d := Vector3(sin(theta) * cos(phi), cos(theta), sin(theta) * sin(phi))
				verts.append(centre + turn * (d * radii))
				normals.append((turn * (d / radii)).normalized())
				colors.append(paint.call(d) if paint is Callable else paint)
		for i in rings:
			for j in segments:
				var a := start + i * (segments + 1) + j
				var c := a + segments + 1
				indices.append_array([a, a + 1, c, a + 1, c + 1, c])
		return self

	## A cone from an elliptical base (`up_radius` toward +Y, `side_radius` across) to a tip,
	## flat shaded.
	func cone(base: Vector3, tip: Vector3, up_radius: float, side_radius: float, color: Color, segments := 12) -> Builder:
		var axis := (tip - base).normalized()
		var reference := Vector3.UP if absf(axis.y) < 0.9 else Vector3.RIGHT
		var up := (reference - axis * reference.dot(axis)).normalized()
		var across := axis.cross(up)
		var rim: Array[Vector3] = []
		for j in segments:
			var a := TAU * j / segments
			rim.append(base + up * cos(a) * up_radius + across * sin(a) * side_radius)
		for j in segments:
			var p0 := rim[j]
			var p1 := rim[(j + 1) % segments]
			var n := (p1 - p0).cross(tip - p0).normalized()
			if n.dot((p0 + p1) * 0.5 - base) < 0.0:
				n = -n
			_triangle(tip, p0, p1, n, color)
			_triangle(base, p1, p0, -axis, color)
		return self

	## A tube ring around +Y with `stripes` alternating colours and hard edges between them.
	func striped_torus(centre: Vector3, major: float, minor: float, palette: Array, stripes: int, steps := 3, minor_segments := 12) -> Builder:
		for s in stripes:
			var start := verts.size()
			var color: Color = palette[s % palette.size()]
			for k in steps + 1:
				var u := TAU * (s + float(k) / steps) / stripes
				var ring := Vector3(cos(u), 0.0, sin(u))
				for j in minor_segments + 1:
					var v := TAU * j / minor_segments
					var n := ring * cos(v) + Vector3.UP * sin(v)
					verts.append(centre + ring * major + n * minor)
					normals.append(n)
					colors.append(color)
			for k in steps:
				for j in minor_segments:
					var a := start + k * (minor_segments + 1) + j
					var c := a + minor_segments + 1
					indices.append_array([a, a + 1, c, a + 1, c + 1, c])
		return self

	## A smooth patch: `point` takes (u, v), each 0 to 1, and gives a position. `paint` is a
	## Color, or a Callable taking (u, v) and giving a Color. Normals point away from
	## `away_from` (a point, checked at the patch's middle), or along du × dv when it's null;
	## `flip` turns them round after that. Where a side collapses to a point, `pole` is the normal.
	func surface(point: Callable, paint: Variant, u_steps := 4, v_steps := 4, away_from: Variant = null, flip := false, pole := Vector3.UP) -> Builder:
		var facing := 1.0
		if away_from is Vector3:
			var middle: Vector3 = point.call(0.5, 0.5)
			if _patch_normal(point, 0.5, 0.5, pole).dot(middle - away_from) < 0.0:
				facing = -1.0
		if flip:
			facing = -facing
		var start := verts.size()
		for i in v_steps + 1:
			var v := float(i) / v_steps
			for j in u_steps + 1:
				var u := float(j) / u_steps
				verts.append(point.call(u, v))
				normals.append(_patch_normal(point, u, v, pole * facing) * facing)
				colors.append(paint.call(u, v) if paint is Callable else paint)
		for i in v_steps:
			for j in u_steps:
				var a := start + i * (u_steps + 1) + j
				var c := a + u_steps + 1
				# The winding follows the normal, as the ellipsoid's does.
				if facing > 0.0:
					indices.append_array([a, a + 1, c, a + 1, c + 1, c])
				else:
					indices.append_array([a, c, a + 1, a + 1, c, c + 1])
		return self

	## A cylinder from `a` to `b` with flat caps.
	func cylinder(a: Vector3, b: Vector3, radius: float, color: Color, segments := 10) -> Builder:
		var axis := (b - a).normalized()
		var reference := Vector3.UP if absf(axis.y) < 0.9 else Vector3.RIGHT
		var side := axis.cross(reference).normalized()
		var up := side.cross(axis)
		var ring := func(u: float) -> Vector3: return side * cos(TAU * u) + up * sin(TAU * u)
		surface(func(u: float, v: float) -> Vector3: return a.lerp(b, v) + ring.call(u) * radius, color, segments, 1, (a + b) * 0.5)
		for end in [a, b]:
			surface(func(u: float, v: float) -> Vector3: return end + ring.call(u) * radius * (1.0 - v), color, segments, 1, (a + b) * 0.5, false, (end - (a + b) * 0.5).normalized())
		return self

	## A box, flat shaded, turned by `turn` about its centre.
	func box(centre: Vector3, size: Vector3, color: Color, turn := Basis.IDENTITY) -> Builder:
		var h := size * 0.5
		for axis in 3:
			for s in [-1.0, 1.0]:
				var n := Vector3.ZERO
				n[axis] = s
				var p := Vector3.ZERO
				var q := Vector3.ZERO
				p[(axis + 1) % 3] = 1.0
				q[(axis + 2) % 3] = 1.0
				var face := n * h
				var e1 := p * h
				var e2 := q * h
				var corners := [face - e1 - e2, face + e1 - e2, face + e1 + e2, face - e1 + e2]
				for k in 4:
					corners[k] = centre + turn * corners[k]
				_quad(corners[0], corners[1], corners[2], corners[3], turn * n, color)
		return self

	func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3, color: Color) -> void:
		# Same winding as the ellipsoid: (b - a) × (d - a) along the normal.
		if (b - a).cross(d - a).dot(n) < 0.0:
			var t := b
			b = d
			d = t
		_triangle(a, b, d, n, color)
		_triangle(b, c, d, n, color)

	func _patch_normal(point: Callable, u: float, v: float, pole: Vector3) -> Vector3:
		var e := 0.002
		var du: Vector3 = point.call(minf(u + e, 1.0), v) - point.call(maxf(u - e, 0.0), v)
		var dv: Vector3 = point.call(u, minf(v + e, 1.0)) - point.call(u, maxf(v - e, 0.0))
		var n := du.cross(dv)
		return pole if n.length_squared() < 1e-14 else n.normalized()

	func _triangle(a: Vector3, b: Vector3, c: Vector3, n: Vector3, color: Color) -> void:
		var start := verts.size()
		for p in [a, b, c]:
			verts.append(p)
			normals.append(n)
			colors.append(color)
		indices.append_array([start, start + 1, start + 2])

	func mesh() -> ArrayMesh:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_COLOR] = colors
		arrays[Mesh.ARRAY_INDEX] = indices
		var result := ArrayMesh.new()
		result.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		return result
