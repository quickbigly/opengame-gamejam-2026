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
## Igloos are solid 2 × 2 blocks on open ice: filled from the start, like the rim, so walls stop
## against them and they never count as captured.
## Breathing holes come in pairs on open ice. A ball whose centre comes onto one comes out of
## its partner, heading the same way, if the partner is open ice in the same region (so a ball
## never leaves its pen). Walls grow across a hole and fill it like any open cell.
## Regions are 4-connected groups of open cells, so two
## filled cells that touch only at a corner still separate the open cells beside them.
##
## The terrain layer holds one byte per cell (TERRAIN_*): meltwater, slick ice, snowdrifts, thin
## ice, fish piles and breathing holes. Each is laid in patches on open ice by its own seed, after
## the pools, igloos and holes, so adding a hazard never moves those. Terrain stays put when a
## cell fills (a wall on thin ice is still on thin ice). Drifting bergs are filled 3 × 3 blocks
## that Board moves a cell at a time; a fault line (cracks) is a path across the floe that Board
## extends, and the floe beyond it can sink into the sea (water, like the rim).
##
## A hand-made floe (a puzzle, or one from the editor) is laid out cell by cell instead, by
## from_layout: its sea, snow, terrain and pieces exactly as drawn, with no seeds.

const OPEN := 0
const FILLED := 1

## Terrain, one byte per cell. A cell has one kind at most.
const TERRAIN_NONE := 0
const TERRAIN_POOL := 1
const TERRAIN_SLICK := 2
const TERRAIN_DRIFT := 3
const TERRAIN_THIN := 4
const TERRAIN_FISH := 5
const TERRAIN_HOLE := 6
## Patches of each hazard: radius range (cells, before wobble) and open ice kept around them.
const PATCHES := {
	TERRAIN_SLICK: {"radius": Vector2(2.2, 4.0), "clearance": 1.0, "key": "slick"},
	TERRAIN_DRIFT: {"radius": Vector2(2.0, 3.6), "clearance": 1.0, "key": "drift"},
	TERRAIN_THIN: {"radius": Vector2(2.4, 4.4), "clearance": 1.0, "key": "thin"},
	TERRAIN_FISH: {"radius": Vector2(0.9, 1.3), "clearance": 2.0, "key": "fish"},
}
## A drifting berg's size, in cells, and the open ice kept around it when it's placed.
const BERG_SIZE := 3
const BERG_CLEARANCE := 2

const DEFAULT_WIDTH := 48
const DEFAULT_HEIGHT := 32

## Meltwater pools: each an oval this many cells across (x and y radii, before wobble)...
const POOL_RADIUS_X := Vector2(2.4, 4.2)
const POOL_RADIUS_Y := Vector2(1.8, 3.0)
## ...with at least this much open ice between it and anything filled, or another pool.
const POOL_CLEARANCE := 2.0
## Open ice kept around an igloo, and around a breathing hole (no pool, igloo or snow).
const IGLOO_CLEARANCE := 3
const HOLE_CLEARANCE := 2
## A hole's partner is at least this far away (cells), and holes keep this far apart.
const HOLE_PAIR_MIN := 12.0
const HOLE_SPACING := 6.0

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
## 1 for every cell off the floe: the rim, the water, and cells since sunk (a fault, the Storm).
var _off := PackedByteArray()
## TERRAIN_* per cell (meltwater is TERRAIN_POOL: open ice where no wall can start).
var _terrain := PackedByteArray()
## 1 for cells a drifting berg stands on now (they are FILLED, not fixed).
var _berg := PackedByteArray()
## The drifting bergs' top-left cells and size (Board moves them).
var bergs: Array[Rect2i] = []
## The fault line (cracks): every cell of its path across the floe, in order, and how many of them
## have cracked so far. Empty when the floe has none.
var fault: Array[Vector2i] = []
var fault_progress := 0
## Counts every change to the cells (a fill, a re-opened cell, a berg's move, a sinking), so
## caches can tell the grid changed even when the open count didn't.
var version := 0
## Counts changes to the water (the floe's outline), for the sea around it.
var water_version := 0
## 1 for igloo cells (they are FILLED and fixed too).
var _igloo := PackedByteArray()
## The top-left cells of the igloos.
var igloos: Array[Vector2i] = []
## Breathing holes: cell index -> its partner's cell index.
var _hole_partner := {}
## Holes whose partner is open ice in the same region, as of grid version _links_at.
var _hole_linked := {}
var _links_at := -1
var _open_count: int


## `pool_count` meltwater pools, `igloo_count` igloos and `hole_pairs` pairs of breathing holes
## are placed on open ice, by `pool_seed` (the same seed and shape give the same layout). Fewer
## fit on a crowded floe.
## `hazards` adds Phase 2 terrain by count: "slick", "drift", "thin" and "fish" patches, "berg"
## drifting bergs and "cracks" (true: a fault line), each placed by its own seed from `pool_seed`.
func _init(grid_width := DEFAULT_WIDTH, grid_height := DEFAULT_HEIGHT, floe_shape := FloeShape.OPEN, pool_count := 0, pool_seed := 0, igloo_count := 0, hole_pairs := 0, hazards := {}) -> void:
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
	_build(land, ridge)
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
	_igloo.resize(count)
	if igloo_count > 0:
		_place_igloos(igloo_count, pool_seed)
	_fixed = _cells.duplicate()
	playable_area = _open_count
	_terrain.resize(count)
	_berg.resize(count)
	if pool_count > 0:
		_place_pools(pool_count, pool_seed)
	if hole_pairs > 0:
		_place_holes(hole_pairs, pool_seed)
	for kind in [TERRAIN_SLICK, TERRAIN_DRIFT, TERRAIN_THIN, TERRAIN_FISH]:
		var amount: int = hazards.get(PATCHES[kind]["key"], 0)
		if amount > 0:
			_place_patches(kind, amount, pool_seed)
	if hazards.get("berg", 0) > 0:
		_place_bergs(hazards["berg"], pool_seed)
	if hazards.get("cracks", false):
		_plan_fault(pool_seed)


## The cell layers from land (1: on the floe) and ridge (1: snow on it), by index. The grid's
## outer ring must be off the floe. Off the floe, a cell touching it (even at a corner) is the rim,
## the rest water.
func _build(land: PackedByteArray, ridge: PackedByteArray) -> void:
	var count := width * height
	_cells.resize(count)
	_water.resize(count)
	_off.resize(count)
	_open_count = 0
	for y in height:
		for x in width:
			var index := y * width + x
			if land[index] == 1:
				_cells[index] = FILLED if ridge[index] == 1 else OPEN
				if ridge[index] == 0:
					_open_count += 1
				continue
			_cells[index] = FILLED
			_off[index] = 1
			var shore := false
			for oy in range(maxi(y - 1, 0), mini(y + 2, height)):
				for ox in range(maxi(x - 1, 0), mini(x + 2, width)):
					if land[oy * width + ox] == 1:
						shore = true
			_water[index] = 0 if shore else 1


## The board loader: a grid laid out cell by cell from a hand-made floe (FloeLayout: a puzzle, or
## one from the editor) instead of a shape and seeds. Its igloos and breathing holes go exactly
## where the layout puts them (an igloo only on four open cells; holes pair in the order listed,
## each pair only if both are on open ice). With `fill_empty`, every open space no creature starts
## in is snow from the start, as a shape's cut-off pockets are (else the first wall would pack it
## for free); the editor shows its floe without that.
static func from_layout(layout: FloeLayout, fill_empty := true) -> Grid:
	var grid := Grid.new(3, 3)
	grid.width = layout.width
	grid.height = layout.height
	grid.shape = "custom:%d" % absi(hash(layout.ground))
	var count := grid.width * grid.height
	var land := PackedByteArray()
	land.resize(count)
	var ridge := PackedByteArray()
	ridge.resize(count)
	for y in range(1, grid.height - 1):
		for x in range(1, grid.width - 1):
			var index := y * grid.width + x
			var ground := layout.ground[index]
			if ground != FloeLayout.SEA:
				land[index] = 1
				ridge[index] = 1 if ground == FloeLayout.SNOW else 0
	grid._build(land, ridge)
	grid._igloo = PackedByteArray()
	grid._igloo.resize(count)
	grid.igloos.clear()
	for at in layout.igloos:
		var fits := true
		for dy in 2:
			for dx in 2:
				if grid.is_filled(at + Vector2i(dx, dy)):
					fits = false
		if not fits:
			continue
		for dy in 2:
			for dx in 2:
				var index := grid.index_of(at + Vector2i(dx, dy))
				grid._cells[index] = FILLED
				grid._igloo[index] = 1
				grid._open_count -= 1
		grid.igloos.append(at)
	if fill_empty:
		var regions := grid.find_regions()
		var occupied := {}
		for creature in layout.creatures:
			var region := regions.region_at(Vector2i((creature["at"] as Vector2).floor()))
			if region != Grid.Regions.NONE:
				occupied[region] = true
		if not occupied.is_empty():
			for index in count:
				var region := regions.labels[index]
				if region != Grid.Regions.NONE and not occupied.has(region):
					grid._cells[index] = FILLED
					grid._open_count -= 1
	grid._fixed = grid._cells.duplicate()
	grid.playable_area = grid._open_count
	grid._terrain = PackedByteArray()
	grid._terrain.resize(count)
	for index in count:
		if grid._cells[index] == OPEN and layout.terrain[index] != TERRAIN_HOLE:
			grid._terrain[index] = layout.terrain[index]
	grid._berg = PackedByteArray()
	grid._berg.resize(count)
	grid._hole_partner = {}
	for i in range(0, layout.holes.size() - 1, 2):
		var a := layout.holes[i]
		var b := layout.holes[i + 1]
		if grid.is_filled(a) or grid.is_filled(b) or a == b:
			continue
		grid._hole_partner[grid.index_of(a)] = grid.index_of(b)
		grid._hole_partner[grid.index_of(b)] = grid.index_of(a)
		grid._terrain[grid.index_of(a)] = TERRAIN_HOLE
		grid._terrain[grid.index_of(b)] = TERRAIN_HOLE
	grid._links_at = -1
	return grid


## Sets up to `count` igloos, each with IGLOO_CLEARANCE of open ice around it, so walls can
## still be started between an igloo and anything else.
func _place_igloos(count: int, igloo_seed: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([shape, width, height, igloo_seed, "igloo"])
	for attempt in 60 * count:
		if igloos.size() >= count:
			break
		var at := Vector2i(rng.randi_range(2, width - 4), rng.randi_range(2, height - 4))
		if not _open_around(Rect2i(at, Vector2i(2, 2)), IGLOO_CLEARANCE, false):
			continue
		for dy in 2:
			for dx in 2:
				var index := index_of(at + Vector2i(dx, dy))
				_cells[index] = FILLED
				_igloo[index] = 1
				_open_count -= 1
		igloos.append(at)


## Lays up to `pairs` pairs of breathing holes, each hole HOLE_CLEARANCE inside open ice (no
## pool), HOLE_SPACING from other holes and HOLE_PAIR_MIN from its partner.
func _place_holes(pairs: int, hole_seed: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([shape, width, height, hole_seed, "holes"])
	var placed := 0
	for attempt in 80 * pairs:
		if placed >= pairs:
			break
		var a := Vector2i(rng.randi_range(2, width - 3), rng.randi_range(2, height - 3))
		var b := Vector2i(rng.randi_range(2, width - 3), rng.randi_range(2, height - 3))
		if Vector2(a).distance_to(Vector2(b)) < HOLE_PAIR_MIN:
			continue
		if not _hole_fits(a) or not _hole_fits(b):
			continue
		_hole_partner[index_of(a)] = index_of(b)
		_hole_partner[index_of(b)] = index_of(a)
		_terrain[index_of(a)] = TERRAIN_HOLE
		_terrain[index_of(b)] = TERRAIN_HOLE
		placed += 1
	_links_at = -1


func _hole_fits(cell: Vector2i) -> bool:
	if not _open_around(Rect2i(cell, Vector2i.ONE), HOLE_CLEARANCE, true):
		return false
	for index in _hole_partner:
		if Vector2(cell_of(index)).distance_to(Vector2(cell)) < HOLE_SPACING:
			return false
	return true


## Whether every cell of `rect` grown by `margin` is open ice (and, with no_terrain, bare ice).
func _open_around(rect: Rect2i, margin: int, no_terrain: bool) -> bool:
	for y in range(rect.position.y - margin, rect.end.y + margin):
		for x in range(rect.position.x - margin, rect.end.x + margin):
			var cell := Vector2i(x, y)
			if is_filled(cell) or (no_terrain and _terrain[index_of(cell)] != TERRAIN_NONE):
				return false
	return true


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
			_terrain[index] = TERRAIN_POOL
		placed.append({"at": at, "reach": reach})


## Lays up to `count` lumpy patches of one hazard on bare open ice (no other terrain), each with
## its clearance of open ice. Its own seed, so other terrain never moves it.
func _place_patches(kind: int, count: int, patch_seed: int) -> void:
	var spec: Dictionary = PATCHES[kind]
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([shape, width, height, patch_seed, spec["key"]])
	var radii: Vector2 = spec["radius"]
	var clearance: float = spec["clearance"]
	var placed := 0
	for attempt in 60 * count:
		if placed >= count:
			break
		var radius := Vector2(rng.randf_range(radii.x, radii.y), rng.randf_range(radii.x, radii.y))
		var reach := maxf(radius.x, radius.y)
		var at := Vector2(rng.randf_range(reach + 2.0, width - reach - 2.0), rng.randf_range(reach + 2.0, height - reach - 2.0))
		var phase := rng.randf() * TAU
		var cells: Array[int] = []
		var clear := true
		for y in range(floori(at.y - reach - clearance), ceili(at.y + reach + clearance) + 1):
			if not clear:
				break
			for x in range(floori(at.x - reach - clearance), ceili(at.x + reach + clearance) + 1):
				var cell := Vector2i(x, y)
				var offset := (Vector2(x, y) + Vector2(0.5, 0.5) - at) / radius
				var edge := 1.0 + 0.15 * sin(3.0 * offset.angle() + phase)
				var grown := offset.length() <= edge + clearance / minf(radius.x, radius.y)
				if grown and (is_filled(cell) or _terrain[index_of(cell)] != TERRAIN_NONE):
					clear = false
					break
				if offset.length() <= edge:
					cells.append(index_of(cell))
		if not clear or cells.size() < 2:
			continue
		for index in cells:
			_terrain[index] = kind
		placed += 1


## Places up to `count` drifting bergs (BERG_SIZE square, filled) on open ice with room around
## them. Board moves them.
func _place_bergs(count: int, berg_seed: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([shape, width, height, berg_seed, "berg"])
	for attempt in 60 * count:
		if bergs.size() >= count:
			break
		var at := Vector2i(rng.randi_range(3, width - 3 - BERG_SIZE), rng.randi_range(3, height - 3 - BERG_SIZE))
		var rect := Rect2i(at, Vector2i(BERG_SIZE, BERG_SIZE))
		if not _open_around(rect, BERG_CLEARANCE, true):
			continue
		_set_berg(rect, true)
		bergs.append(rect)


## Plans the fault line: a path down (or across) the floe from rim to rim through its middle
## third, jogging a cell sideways now and then. Only cells of the floe are on it.
func _plan_fault(fault_seed: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([shape, width, height, fault_seed, "fault"])
	var down := rng.randf() < 0.5
	var along := height if down else width
	var across := width if down else height
	var lane := rng.randi_range(across / 3, across * 2 / 3)
	var path: Array[Vector2i] = []
	var next_jog := rng.randi_range(3, 6)
	for step in range(1, along - 1):
		var cell := Vector2i(lane, step) if down else Vector2i(step, lane)
		if not is_water(cell) and not (is_fixed(cell) and _touches_water(cell)):
			path.append(cell)
		next_jog -= 1
		if next_jog <= 0:
			next_jog = rng.randi_range(3, 6)
			var shift := 1 if rng.randf() < 0.5 else -1
			lane = clampi(lane + shift, across / 4, across * 3 / 4)
			var side := Vector2i(lane, step) if down else Vector2i(step, lane)
			if not is_water(side) and not (is_fixed(side) and _touches_water(side)):
				path.append(side)
	# Keep the run from the first open cell to the last: rim to rim across the ice.
	var first := -1
	var last := -1
	for i in path.size():
		if is_open(path[i]):
			if first < 0:
				first = i
			last = i
	if first >= 0:
		fault = path.slice(first, last + 1)


func _touches_water(cell: Vector2i) -> bool:
	for n in _NEIGHBOURS:
		if is_water(cell + n):
			return true
	return false


func in_bounds(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < width and cell.y < height


## Whether a circle overlaps any filled cell (out of bounds counts as filled). Ball.overlaps_filled
## in one call: every creature asks this twice a step, so it reads the cells directly. The math is
## Ball.circle_overlaps_rect's, step for step, so results are the same to the bit.
func circle_hits_filled(at: Vector2, r: float) -> bool:
	var x0 := floori(at.x - r)
	var x1 := floori(at.x + r)
	var y0 := floori(at.y - r)
	var y1 := floori(at.y + r)
	var rr := r * r
	for y in range(y0, y1 + 1):
		var row := y * width
		var inside_y := y >= 0 and y < height
		for x in range(x0, x1 + 1):
			if inside_y and x >= 0 and x < width and _cells[row + x] != FILLED:
				continue
			var corner := Vector2(x, y)
			if at.distance_squared_to(at.clamp(corner, corner + Vector2.ONE)) < rr:
				return true
	return false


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
	return in_bounds(cell) and _terrain[index_of(cell)] == TERRAIN_POOL and _cells[index_of(cell)] == OPEN


## The cell's terrain (TERRAIN_*), open or filled. Out of bounds is TERRAIN_NONE.
func terrain_at(cell: Vector2i) -> int:
	return _terrain[index_of(cell)] if in_bounds(cell) else TERRAIN_NONE


## Thin ice, open or under a wall.
func is_thin(cell: Vector2i) -> bool:
	return terrain_at(cell) == TERRAIN_THIN


## How fast a creature slides on this cell: faster on slick ice, slower in drifts.
func slide_factor(index: int) -> float:
	match _terrain[index]:
		TERRAIN_SLICK:
			return 1.3
		TERRAIN_DRIFT:
			return 0.7
	return 1.0


## Whether the grid has any terrain of this kind (open or not).
func has_terrain(kind: int) -> bool:
	return _terrain.has(kind)


## Every cell of a terrain kind, open or since filled.
func terrain_cells(kind: int) -> PackedVector2Array:
	var result := PackedVector2Array()
	for index in _terrain.size():
		if _terrain[index] == kind:
			result.append(Vector2(cell_of(index)))
	return result


## Takes a cell's terrain away (a fish pile once eaten).
func clear_terrain(cell: Vector2i) -> void:
	if in_bounds(cell):
		_terrain[index_of(cell)] = TERRAIN_NONE


## A drifting berg's cell (filled while the berg stands on it).
func is_berg(cell: Vector2i) -> bool:
	return in_bounds(cell) and _berg[index_of(cell)] == 1


## Moves a drifting berg from `from` to `to` (same size): its old cells open, its new ones fill.
## The open count stays the same.
func move_berg(index: int, to: Rect2i) -> void:
	_set_berg(bergs[index], false)
	_set_berg(to, true)
	bergs[index] = to
	version += 1


## A berg that can't move any more (snow on every side) becomes part of the snow.
func freeze_berg(index: int) -> void:
	var rect := bergs[index]
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			_berg[index_of(Vector2i(x, y))] = 0
	bergs.remove_at(index)
	version += 1


func _set_berg(rect: Rect2i, on: bool) -> void:
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			var index := index_of(Vector2i(x, y))
			_berg[index] = 1 if on else 0
			if on and _cells[index] == OPEN:
				_cells[index] = FILLED
				_open_count -= 1
			elif not on and _cells[index] == FILLED:
				_cells[index] = OPEN
				_open_count += 1


## Whether a cell is on the cracked part of the fault line.
func is_cracked(cell: Vector2i) -> bool:
	return fault.find(cell) in range(fault_progress)


## The fault cells cracked so far.
func cracked_cells() -> Array[Vector2i]:
	return fault.slice(0, fault_progress)


## Cracks the fault `cells` further. Returns true once it reaches the far rim.
func extend_fault(cells: int) -> bool:
	fault_progress = mini(fault.size(), fault_progress + cells)
	return fault_complete()


func fault_complete() -> bool:
	return not fault.is_empty() and fault_progress >= fault.size()


## Sinks open cells into the sea: they become water, filled and fixed like the rim.
func sink(cells: PackedVector2Array) -> void:
	for cell in cells:
		var index := index_of(Vector2i(cell))
		if _cells[index] == OPEN:
			_open_count -= 1
		_cells[index] = FILLED
		_fixed[index] = FILLED
		_water[index] = 1
		_off[index] = 1
		_terrain[index] = TERRAIN_NONE
	version += 1
	water_version += 1


## Whether a cell is off the floe: the rim, the water or sunk. Out of bounds is off.
func is_off(cell: Vector2i) -> bool:
	return not in_bounds(cell) or _off[index_of(cell)] == 1


## The floe's outer ring (the Storm takes it): every cell of the floe, open or snow, beside a cell
## off it. Never an igloo or a drifting berg.
func outer_ring() -> PackedVector2Array:
	# By index, not through is_off for each neighbour: that took the web build 13 ms as the
	# Storm's warning started.
	var result := PackedVector2Array()
	var off := _off
	var w := width
	var h := height
	for y in h:
		for x in w:
			var index := y * w + x
			if off[index] == 1 or _igloo[index] == 1 or _berg[index] == 1:
				continue
			if x == 0 or y == 0 or x == w - 1 or y == h - 1 \
					or off[index + 1] == 1 or off[index - 1] == 1 or off[index + w] == 1 or off[index - w] == 1:
				result.append(Vector2(x, y))
	return result


## Thaw: every open meltwater pool spreads a cell onto the bare open ice around it (4-neighbours),
## except cells in `blocked` (Vector2i -> true: under a creature or a growing wall). Returns the new
## pool cells.
func grow_pools(blocked: Dictionary) -> PackedVector2Array:
	var grown := PackedVector2Array()
	var seen := {}
	for index in _terrain.size():
		if _terrain[index] != TERRAIN_POOL or _cells[index] != OPEN:
			continue
		var cell := cell_of(index)
		for n in _NEIGHBOURS:
			var next := cell + n
			if seen.has(next) or blocked.has(next) or not is_open(next):
				continue
			var at := index_of(next)
			if _terrain[at] != TERRAIN_NONE:
				continue
			seen[next] = true
			grown.append(Vector2(next))
	for c in grown:
		_terrain[index_of(Vector2i(c))] = TERRAIN_POOL
	if not grown.is_empty():
		version += 1
	return grown


## An igloo cell: solid snow from the start, drawn with an igloo on it.
func is_igloo(cell: Vector2i) -> bool:
	return in_bounds(cell) and _igloo[index_of(cell)] == 1


## An open breathing hole (a filled one is gone).
func is_hole(cell: Vector2i) -> bool:
	return in_bounds(cell) and _hole_partner.has(index_of(cell)) and _cells[index_of(cell)] == OPEN


func has_holes() -> bool:
	return not _hole_partner.is_empty()


## Every breathing hole's cell, open or since filled, with its partner's: [[a, b], ...], each
## pair once.
func hole_pairs() -> Array[Array]:
	var result: Array[Array] = []
	for index: int in _hole_partner:
		if index < _hole_partner[index]:
			result.append([cell_of(index), cell_of(_hole_partner[index])])
	return result


## Where a ball on the hole at `index` comes out: its partner's index, or -1 if that cell isn't a
## hole, or its partner is filled or in another region.
func hole_exit(index: int) -> int:
	if not _hole_partner.has(index):
		return -1
	if _links_at != version:
		_link_holes()
	return _hole_partner[index] if _hole_linked.has(index) else -1


## Which holes lead somewhere: both ends open and in one region. Redone when the grid changes.
func _link_holes() -> void:
	_links_at = version
	_hole_linked.clear()
	var labels := find_regions().labels
	for index: int in _hole_partner:
		var other: int = _hole_partner[index]
		if _cells[index] == OPEN and _cells[other] == OPEN and labels[index] == labels[other]:
			_hole_linked[index] = true


## Every meltwater cell, open or since captured.
func pool_cells() -> PackedVector2Array:
	return terrain_cells(TERRAIN_POOL)


## Fills one cell. Returns true if it was open.
func fill(cell: Vector2i) -> bool:
	if is_filled(cell):
		return false
	_cells[index_of(cell)] = FILLED
	_open_count -= 1
	version += 1
	return true


## Opens a filled cell again (a wall on thin ice crumbling). Never the rim, a ridge, water, an
## igloo or a berg. Returns true if it opened.
func unfill(cell: Vector2i) -> bool:
	if not in_bounds(cell) or is_open(cell) or is_fixed(cell) or is_berg(cell):
		return false
	_cells[index_of(cell)] = OPEN
	_open_count += 1
	version += 1
	return true


## A full copy: every layer, the holes, the bergs and the fault (Board.snapshot).
func copy() -> Grid:
	var twin := Grid.new(3, 3)
	twin.width = width
	twin.height = height
	twin.playable_area = playable_area
	twin.shape = shape
	twin._cells = _cells.duplicate()
	twin._fixed = _fixed.duplicate()
	twin._water = _water.duplicate()
	twin._off = _off.duplicate()
	twin._terrain = _terrain.duplicate()
	twin._igloo = _igloo.duplicate()
	twin._berg = _berg.duplicate()
	twin.igloos = igloos.duplicate()
	twin.bergs = bergs.duplicate()
	twin.fault = fault.duplicate()
	twin.fault_progress = fault_progress
	twin._hole_partner = _hole_partner.duplicate()
	twin._open_count = _open_count
	twin.version = version
	twin.water_version = water_version
	return twin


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
## (OPEN or FILLED), fixed (FILLED where filled from the start), water, terrain (TERRAIN_*), igloo
## and berg (1 where set). Read only: they share storage with the grid until it changes.
## How many layers layers() returns.
const LAYER_COUNT := 6


func layers() -> Array[PackedByteArray]:
	return [_cells, _fixed, _water, _terrain, _igloo, _berg]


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
