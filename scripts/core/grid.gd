class_name Grid
extends RefCounted
## The field as a grid of open and filled cells. Pure logic: no nodes, so it tests headless.
##
## Cells are addressed by Vector2i(x, y), with (0, 0) at the top left. The outermost ring of
## cells is the border and starts filled, as do the ridges of the floe's shape (FloeShape). A
## shape with another outline leaves water outside it, and the border (the rim) follows the
## outline instead. Water is filled too, so to the rules it is just more border.
## Meltwater pools are patches of open ice too slushy to stand on: balls cross them and they
## count in regions and pens like any open cell, and walls grow across them, but no wall can
## start on one. Captured, a pool fills with snow like the ice around it.
## Regions are 4-connected groups of open cells, so two
## filled cells that touch only at a corner still separate the open cells beside them.

const OPEN := 0
const FILLED := 1

const DEFAULT_WIDTH := 48
const DEFAULT_HEIGHT := 32

## Meltwater pools: each an oval this many cells across (x and y radii, before wobble)...
const POOL_RADIUS_X := Vector2(2.4, 4.2)
const POOL_RADIUS_Y := Vector2(1.8, 3.0)
## ...with at least this much open ice between it and anything filled, or another pool.
const POOL_CLEARANCE := 2.0

const _NEIGHBOURS: Array[Vector2i] = [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]

var width: int
var height: int
## Open cells when the grid was made: the area that pen limits are a percent of.
var playable_area: int
## The floe's shape (a FloeShape id).
var shape: String

var _cells := PackedByteArray()
## FILLED for cells filled from the start: the rim, the shape's ridges and the water.
var _fixed := PackedByteArray()
## 1 for water: cells off the floe that don't touch it.
var _water := PackedByteArray()
## 1 for meltwater: open ice where no wall can start.
var _pool := PackedByteArray()
var _open_count: int


## `pool_count` meltwater pools are placed on open ice, by `pool_seed` (the same seed and shape
## give the same pools). Fewer fit on a crowded floe.
func _init(grid_width := DEFAULT_WIDTH, grid_height := DEFAULT_HEIGHT, floe_shape := FloeShape.OPEN, pool_count := 0, pool_seed := 0) -> void:
	assert(grid_width >= 3 and grid_height >= 3, "a grid needs room for a border and one open cell")
	width = grid_width
	height = grid_height
	shape = floe_shape
	var count := width * height
	# Ice and ridges: the floe inside its outline. Everything else is rim or water.
	var land := PackedByteArray()
	land.resize(count)
	var ridge := PackedByteArray()
	ridge.resize(count)
	for y in range(1, height - 1):
		for x in range(1, width - 1):
			var kind := FloeShape.cell_kind(shape, Vector2i(x, y), width, height)
			if kind != FloeShape.SEA:
				land[y * width + x] = 1
				ridge[y * width + x] = 1 if kind == FloeShape.RIDGE else 0
	_cells.resize(count)
	_water.resize(count)
	_open_count = 0
	for y in height:
		for x in width:
			var index := y * width + x
			if land[index] == 1:
				_cells[index] = FILLED if ridge[index] == 1 else OPEN
				if ridge[index] == 0:
					_open_count += 1
				continue
			# Off the floe: the rim if it touches the floe, even at a corner; else water.
			_cells[index] = FILLED
			var shore := false
			for oy in range(maxi(y - 1, 0), mini(y + 2, height)):
				for ox in range(maxi(x - 1, 0), mini(x + 2, width)):
					if land[oy * width + ox] == 1:
						shore = true
			_water[index] = 0 if shore else 1
	assert(_open_count > 0, "the shape leaves no open cell")
	# A pocket cut off from the main floe (a thin tip, a corner of a broken edge) is snow from
	# the start: otherwise the first wall would capture it for free.
	var regions := find_regions()
	if regions.count() > 1:
		var main := 0
		for id in regions.count():
			if regions.area(id) > regions.area(main):
				main = id
		for index in count:
			var region := regions.labels[index]
			if region != Grid.Regions.NONE and region != main:
				_cells[index] = FILLED
				_open_count -= 1
	_fixed = _cells.duplicate()
	playable_area = _open_count
	_pool.resize(count)
	if pool_count > 0:
		_place_pools(pool_count, pool_seed)


## Lays up to `count` lumpy oval pools on open ice, each clear of everything filled and of each
## other by POOL_CLEARANCE, so there is always solid ice around a pool to start a wall from.
func _place_pools(count: int, pool_seed: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([shape, width, height, pool_seed])
	var placed: Array[Dictionary] = []
	for attempt in 60 * count:
		if placed.size() >= count:
			break
		var radius := Vector2(rng.randf_range(POOL_RADIUS_X.x, POOL_RADIUS_X.y), rng.randf_range(POOL_RADIUS_Y.x, POOL_RADIUS_Y.y))
		if rng.randf() < 0.3:
			radius = Vector2(radius.y, radius.x)  # now and then, a tall one
		var reach := maxf(radius.x, radius.y)
		var at := Vector2(rng.randf_range(reach + 2.0, width - reach - 2.0), rng.randf_range(reach + 2.0, height - reach - 2.0))
		var clear := true
		for other in placed:
			if at.distance_to(other["at"]) < reach + float(other["reach"]) + POOL_CLEARANCE * 2.0:
				clear = false
				break
		var cells: Array[int] = []
		var phase := rng.randf() * TAU
		var x0 := floori(at.x - reach - POOL_CLEARANCE)
		var y0 := floori(at.y - reach - POOL_CLEARANCE)
		for y in range(y0, ceili(at.y + reach + POOL_CLEARANCE) + 1):
			if not clear:
				break
			for x in range(x0, ceili(at.x + reach + POOL_CLEARANCE) + 1):
				var offset := (Vector2(x, y) + Vector2(0.5, 0.5) - at) / radius
				var angle := offset.angle()
				var edge := 1.0 + 0.12 * sin(3.0 * angle + phase) + 0.07 * sin(5.0 * angle + phase * 1.7)
				var inside := offset.length() <= edge
				# The pool, grown by the clearance, must lie on open ice.
				var grown := offset.length() <= edge + POOL_CLEARANCE / minf(radius.x, radius.y)
				if grown and is_filled(Vector2i(x, y)):
					clear = false
					break
				if inside:
					cells.append(index_of(Vector2i(x, y)))
		if not clear or cells.size() < 4:
			continue
		for index in cells:
			_pool[index] = 1
		placed.append({"at": at, "reach": reach})


func in_bounds(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < width and cell.y < height


## Out-of-bounds cells count as filled, so callers can probe past the border safely.
func is_filled(cell: Vector2i) -> bool:
	return not in_bounds(cell) or _cells[index_of(cell)] == FILLED


func is_open(cell: Vector2i) -> bool:
	return not is_filled(cell)


## Filled from the start: the rim, a ridge of the floe's shape or water, never captured space.
## Out-of-bounds cells count as fixed.
func is_fixed(cell: Vector2i) -> bool:
	return not in_bounds(cell) or _fixed[index_of(cell)] == FILLED


## Water off the floe's outline (never next to the floe: the rim is). Out of bounds is water.
func is_water(cell: Vector2i) -> bool:
	return not in_bounds(cell) or _water[index_of(cell)] == 1


## Open meltwater: no wall can start here. A captured pool is snow, no longer a pool.
func is_pool(cell: Vector2i) -> bool:
	return in_bounds(cell) and _pool[index_of(cell)] == 1 and _cells[index_of(cell)] == OPEN


## Every meltwater cell, open or since captured.
func pool_cells() -> PackedVector2Array:
	var result := PackedVector2Array()
	for index in _pool.size():
		if _pool[index] == 1:
			result.append(Vector2(cell_of(index)))
	return result


## Fills one cell. Returns true if it was open.
func fill(cell: Vector2i) -> bool:
	if is_filled(cell):
		return false
	_cells[index_of(cell)] = FILLED
	_open_count -= 1
	return true


## Fills every open cell in the list. Returns how many were open.
func fill_cells(cells: PackedVector2Array) -> int:
	var filled := 0
	for cell in cells:
		if fill(Vector2i(cell)):
			filled += 1
	return filled


func open_count() -> int:
	return _open_count


## The raw layers by index_of(), for code that walks every cell often (the 3D board): cells
## (OPEN or FILLED), fixed (FILLED where filled from the start), water and pool (1 where set).
## Read only: they share storage with the grid until it changes.
func layers() -> Array[PackedByteArray]:
	return [_cells, _fixed, _water, _pool]


func filled_fraction() -> float:
	return 1.0 - float(_open_count) / float(playable_area)


func index_of(cell: Vector2i) -> int:
	return cell.y * width + cell.x


func cell_of(index: int) -> Vector2i:
	return Vector2i(index % width, index / width)


## Labels every open cell with the id of its region (4-connected flood fill).
## It runs on every wall that sets, so it works on plain indices: the border is always filled
## and nothing ever opens a cell, so an open cell's four neighbours are always on the grid.
func find_regions() -> Regions:
	var regions := Regions.new(self)
	var labels := regions.labels  # local copy (packed arrays copy on write); stored back below
	var areas := PackedInt32Array()
	var cells := _cells
	var w := width
	var stack := PackedInt32Array()
	stack.resize(cells.size())
	for start in cells.size():
		if cells[start] == FILLED or labels[start] != Regions.NONE:
			continue
		var id := areas.size()
		var area := 0
		labels[start] = id
		stack[0] = start
		var top := 1
		while top > 0:
			top -= 1
			var index := stack[top]
			area += 1
			var next := index + 1
			if cells[next] == OPEN and labels[next] == Regions.NONE:
				labels[next] = id
				stack[top] = next
				top += 1
			next = index - 1
			if cells[next] == OPEN and labels[next] == Regions.NONE:
				labels[next] = id
				stack[top] = next
				top += 1
			next = index + w
			if cells[next] == OPEN and labels[next] == Regions.NONE:
				labels[next] = id
				stack[top] = next
				top += 1
			next = index - w
			if cells[next] == OPEN and labels[next] == Regions.NONE:
				labels[next] = id
				stack[top] = next
				top += 1
		areas.append(area)
	regions.labels = labels
	regions.areas = areas
	return regions


## A snapshot of the grid's regions. It goes stale as soon as the grid changes.
class Regions extends RefCounted:
	const NONE := -1

	## Region id per cell, by Grid.index_of(); NONE for filled cells.
	var labels := PackedInt32Array()
	## Open cells per region, by region id.
	var areas := PackedInt32Array()

	var _grid: Grid

	func _init(grid: Grid) -> void:
		_grid = grid
		labels.resize(grid.width * grid.height)
		labels.fill(NONE)

	func count() -> int:
		return areas.size()

	## The region holding this cell, or NONE if it's filled or out of bounds.
	func region_at(cell: Vector2i) -> int:
		if not _grid.in_bounds(cell):
			return NONE
		return labels[_grid.index_of(cell)]

	func area(id: int) -> int:
		return areas[id]

	func cells(id: int) -> PackedVector2Array:
		var result := PackedVector2Array()
		for index in labels.size():
			if labels[index] == id:
				result.append(Vector2(_grid.cell_of(index)))
		return result
