class_name Huddle
extends RefCounted
## Where a locked huddle's creatures settle: a pile near the middle of their space. Once a space
## locks, each creature in it waddles to its place in the pile (Ball.WADDLE_SPEED) and falls
## asleep there; Board assigns the places when it measures the pens. Every place is inside the
## space's own cells with the creature clear of snow, so a pile never reaches past its space.

## How close two creatures in a pile sit: their centres this share of their two radii apart (a
## pile overlaps a little).
const SNUG := 0.8
## Places are tried on a lattice this many cells apart, inside the space's cells.
const LATTICE := 0.5


## Each ball's place in the pile, in the order given: the free lattice points nearest `centre`
## where it fits clear of snow and of the places already taken (bigger creatures choose first).
## `cells` are the space's cells. A ball that fits nowhere keeps its own position.
static func pile(grid: Grid, cells: PackedVector2Array, centre: Vector2, balls: Array[Ball]) -> PackedVector2Array:
	# Each point as (distance² to the centre, y, x): a native sort puts the nearest first, ties by
	# row and then column, so the order never depends on the cells' order.
	var keyed: Array[Vector3] = []
	var steps := int(round(1.0 / LATTICE))
	for c in cells:
		for j in steps:
			for i in steps:
				var at := c + Vector2((i + 0.5) * LATTICE, (j + 0.5) * LATTICE)
				keyed.append(Vector3(at.distance_squared_to(centre), at.y, at.x))
	keyed.sort()
	var points := PackedVector2Array()
	points.resize(keyed.size())
	for i in keyed.size():
		points[i] = Vector2(keyed[i].z, keyed[i].y)
	# A creature that never moves (an egg) keeps its place and is placed first; then the bigger
	# choose first.
	var by_size := range(balls.size())
	by_size.sort_custom(func(a: int, b: int) -> bool:
		if balls[a].is_still() != balls[b].is_still():
			return balls[a].is_still()
		if balls[a].radius != balls[b].radius:
			return balls[a].radius > balls[b].radius
		return a < b)
	var spots := PackedVector2Array()
	spots.resize(balls.size())
	var placed: Array[int] = []
	for index in by_size:
		var ball := balls[index]
		var spot := ball.position
		var first_fit := Vector2(-1, -1)
		for at in (PackedVector2Array() if ball.is_still() else points):
			if grid.circle_hits_filled(at, ball.radius):
				continue
			if first_fit.x < 0.0:
				first_fit = at
			var clear := true
			for other in placed:
				if at.distance_to(spots[other]) < (ball.radius + balls[other].radius) * SNUG:
					clear = false
					break
			if clear:
				spot = at
				first_fit = Vector2(-1, -1)
				break
		if first_fit.x >= 0.0:
			spot = first_fit  # no room apart: it squeezes in on top of the nearest
		spots[index] = spot
		placed.append(index)
	return spots
