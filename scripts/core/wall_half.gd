class_name WallHalf
extends RefCounted
## One half of a wall. It grows from the centre of its origin cell in one direction until it
## meets a filled cell, then turns solid and fills the cells it covers (origin included).
## A diagonal half (Diagonal Walls) steps a cell across and a cell along at once; its length
## counts those steps. A half can be told to stop short (an egg, a mated pair's tether): it then
## sets as if the cell at `stop_reach` were filled.

enum State { GROWING, SOLID, BROKEN }

var wall_id: int
var origin: Vector2i
var direction: Vector2i
## Distance from the origin cell's centre to the tip, in cells (diagonal steps for a diagonal).
var length := 0.0
var state := State.GROWING
## Growth speed as a multiple of the board's wall speed (+ walls grow faster).
var speed := 1.0
## Seconds left in which ball hits are ignored, after a shield saved this half.
var grace := 0.0
## Cells it may reach, origin included, before it stops short; -1 for no limit.
var stop_reach := -1
## reach() as last worked out, and for which grid, grid version and stop: a half asks every step
## while it grows, and the answer only changes with the grid.
var _reach_key := []
var _reach := 0


func _init(id: int, start: Vector2i, dir: Vector2i) -> void:
	wall_id = id
	origin = start
	direction = dir


func copy() -> WallHalf:
	var twin := WallHalf.new(wall_id, origin, direction)
	twin.length = length
	twin.state = state
	twin.speed = speed
	twin.grace = grace
	twin.stop_reach = stop_reach
	return twin


func is_growing() -> bool:
	return state == State.GROWING


func is_diagonal() -> bool:
	return direction.x != 0 and direction.y != 0


## How many cells, origin included, lie between the origin and the first filled cell ahead (or
## where it was told to stop).
func reach(grid: Grid) -> int:
	var key := [grid.get_instance_id(), grid.version, stop_reach, origin, direction]
	if key == _reach_key:
		return _reach
	var n := 1
	while grid.is_open(origin + direction * n) and (stop_reach < 0 or n < stop_reach):
		n += 1
	_reach_key = key
	_reach = n
	return n


## The length at which the tip meets the first filled cell ahead.
func target_length(grid: Grid) -> float:
	return reach(grid) - 0.5


## The area the half covers: its whole origin cell plus everything out to the tip. For a diagonal,
## the box around its cells (boxes() has the cells themselves).
func rect() -> Rect2:
	var centre := Vector2(origin) + Vector2(0.5, 0.5)
	var tip := centre + Vector2(direction) * length
	if is_diagonal():
		var box := Rect2(origin, Vector2.ONE)
		for b in boxes():
			box = box.merge(b)
		return box
	var side := Vector2(absi(direction.y), absi(direction.x)) * 0.5
	return Rect2(origin, Vector2.ONE).expand(tip + side)


## What a ball can touch: the rect for a straight half; for a diagonal, each cell it has reached
## (a cell counts once the tip is past its near corner).
func boxes() -> Array[Rect2]:
	if not is_diagonal():
		return [rect()]
	var result: Array[Rect2] = [Rect2(origin, Vector2.ONE)]
	var i := 1
	while length >= i - 0.5:
		result.append(Rect2(origin + direction * i, Vector2.ONE))
		i += 1
	return result


## Whether a circle touches the half.
func touches(center: Vector2, radius: float) -> bool:
	if not is_diagonal():
		return Ball.circle_overlaps_rect(center, radius, rect())
	for box in boxes():
		if Ball.circle_overlaps_rect(center, radius, box):
			return true
	return false


## How far a circle's edge is from the half (negative when it overlaps).
func gap_to(center: Vector2, radius: float) -> float:
	if not is_diagonal():
		var box := rect()
		return center.distance_to(center.clamp(box.position, box.end)) - radius
	var best := INF
	for box in boxes():
		best = minf(best, center.distance_to(center.clamp(box.position, box.end)) - radius)
	return best


## The cells this half fills when it turns solid, given the grid at that moment.
func cells(grid: Grid) -> PackedVector2Array:
	var result := PackedVector2Array()
	for i in reach(grid):
		result.append(Vector2(origin + direction * i))
	return result


## The cell its far end meets (the filled cell past its last), given the grid at that moment.
func end_cell(grid: Grid) -> Vector2i:
	return origin + direction * reach(grid)


## Moves the tip forward. Returns true if it reached the first filled cell ahead.
## Within `snap` cells of the end, the tip jumps straight there.
func grow(grid: Grid, distance: float, snap := 0.0) -> bool:
	var target := target_length(grid)
	length = minf(length + distance, target)
	if target - length <= snap:
		length = target
	return length >= target
