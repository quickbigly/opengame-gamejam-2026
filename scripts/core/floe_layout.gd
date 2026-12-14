class_name FloeLayout
extends RefCounted
## A hand-made floe, cell by cell: what a puzzle floe (Puzzles) is and what the floe editor paints.
## Pure logic, like Grid, which builds a board's grid from one (Grid.from_layout).
##
## Each cell has a ground (ICE, SNOW or SEA) and, on ice, a terrain (Grid.TERRAIN_*: meltwater,
## slick ice, drifts, thin ice, fish). Igloos are 2 × 2 blocks by their top-left cell; breathing
## holes pair up in the order they're listed (first with second, third with fourth...).
## Creatures start where they're put (a cell centre in the editor), heading one of eight ways
## (HEADINGS). Two mated-pair entries are one pair, in order; a krill entry is a whole swarm. The
## grid's outer ring is always sea (the rim), as on every floe.
##
## Its rules: the huddle limit per creature (a share of the open ice, as a stage's), the creatures'
## speed (× the base speed), the mittens and the par in walls (0 for none). A share code (to_code,
## from_code) is all of it, compressed, in base64.

const ICE := 0
const SNOW := 1
const SEA := 2

## Headings: index i is i × 45° clockwise from east on the grid (y grows downward), so 1 is
## down-right, a penguin's usual diagonal.
const HEADINGS := 8
const DEFAULT_HEADING := 1

## What the editor and the share code allow.
const MAX_CREATURES := 24
const MAX_IGLOOS := 12
const MAX_HOLES := 12
const MAX_NAME := 40
const LIMIT_RANGE := Vector2(0.03, 0.35)
const SPEED_RANGE := Vector2(0.6, 1.6)
const LIVES_RANGE := Vector2i(1, 7)
const PAR_MAX := 30

const CODE_PREFIX := "ICED-"
const CODE_VERSION := 1

## The editor's brushes: ground, and terrain (painting terrain makes the cell ice).
const BRUSHES := {
	"ice": {"ground": ICE, "terrain": Grid.TERRAIN_NONE, "label": "Ice"},
	"snow": {"ground": SNOW, "terrain": Grid.TERRAIN_NONE, "label": "Snow"},
	"sea": {"ground": SEA, "terrain": Grid.TERRAIN_NONE, "label": "Sea"},
	"pool": {"ground": ICE, "terrain": Grid.TERRAIN_POOL, "label": "Meltwater"},
	"slick": {"ground": ICE, "terrain": Grid.TERRAIN_SLICK, "label": "Slick ice"},
	"drift": {"ground": ICE, "terrain": Grid.TERRAIN_DRIFT, "label": "Drift"},
	"thin": {"ground": ICE, "terrain": Grid.TERRAIN_THIN, "label": "Thin ice"},
	"fish": {"ground": ICE, "terrain": Grid.TERRAIN_FISH, "label": "Fish"},
}
const BRUSH_ORDER: Array[String] = ["ice", "snow", "sea", "pool", "slick", "drift", "thin", "fish"]

## Hand-made rows (from_rows): one character per block of cells.
const ROW_GROUND := {"~": SEA, ".": ICE, "#": SNOW}
const ROW_TERRAIN := {"o": Grid.TERRAIN_POOL, "/": Grid.TERRAIN_SLICK, ":": Grid.TERRAIN_DRIFT,
	"-": Grid.TERRAIN_THIN, "f": Grid.TERRAIN_FISH}
const ROW_CREATURES := {"p": Ball.Kind.BASIC, "u": Ball.Kind.SWIFT, "w": Ball.Kind.BIG, "s": Ball.Kind.SPLITTER,
	"t": Ball.Kind.DRIFTER, "k": Ball.Kind.SKATER, "y": Ball.Kind.SHY, "c": Ball.Kind.CHICK, "m": Ball.Kind.PAIR,
	"r": Ball.Kind.HOPPER, "e": Ball.Kind.EGG, "E": Ball.Kind.EMPEROR, "S": Ball.Kind.SEAL, "K": Ball.Kind.KRILL,
	"B": Ball.Kind.BULL}

var width := Grid.DEFAULT_WIDTH
var height := Grid.DEFAULT_HEIGHT
## Per cell, by index (y × width + x): ICE, SNOW or SEA, and its terrain.
var ground := PackedByteArray()
var terrain := PackedByteArray()
var igloos: Array[Vector2i] = []
var holes: Array[Vector2i] = []
## {kind: Ball.Kind, at: Vector2 (cells), heading: 0..7}
var creatures: Array[Dictionary] = []
var name := ""
var limit := 0.12
var speed := 1.0
var lives := 3
var par := 0


## An open floe: all ice inside the rim.
func _init(grid_width := Grid.DEFAULT_WIDTH, grid_height := Grid.DEFAULT_HEIGHT) -> void:
	width = grid_width
	height = grid_height
	ground.resize(width * height)
	terrain.resize(width * height)
	for y in height:
		for x in width:
			if _on_rim(Vector2i(x, y)):
				ground[y * width + x] = SEA


func _on_rim(cell: Vector2i) -> bool:
	return cell.x <= 0 or cell.y <= 0 or cell.x >= width - 1 or cell.y >= height - 1


## Whether a cell is inside the rim (the only cells that can be painted).
func is_inside(cell: Vector2i) -> bool:
	return not _on_rim(cell)


func index_of(cell: Vector2i) -> int:
	return cell.y * width + cell.x


func ground_at(cell: Vector2i) -> int:
	return ground[index_of(cell)] if cell.x >= 0 and cell.y >= 0 and cell.x < width and cell.y < height else SEA


func terrain_at(cell: Vector2i) -> int:
	return terrain[index_of(cell)] if is_inside(cell) else Grid.TERRAIN_NONE


## A unit vector for a heading index.
static func heading_vector(heading: int) -> Vector2:
	return Vector2.from_angle(posmod(heading, HEADINGS) * TAU / HEADINGS)


# --- Hand-made floes ------------------------------------------------------------------------------

## A floe from rows of characters, each one a square block of cells (the grid's width over the
## row's length: 24 characters across a 48-cell grid makes 2 × 2 blocks). Ground: "~" sea, "."
## ice, "#" snow; terrain on ice: "o" meltwater, "/" slick, ":" drift, "-" thin, "f" fish; "I" an
## igloo on the block; "@" a breathing hole at the block's middle (they pair in reading order); a
## creature letter (ROW_CREATURES) one starting at the block's middle on ice. `rules` may give
## name, limit, speed, lives, par, and headings: a digit per creature in reading order (default
## DEFAULT_HEADING).
static func from_rows(rows: Array, rules := {}) -> FloeLayout:
	var layout := FloeLayout.new()
	var scale := layout.width / str(rows[0]).length()
	var headings: String = rules.get("headings", "")
	for by in rows.size():
		var row: String = rows[by]
		for bx in row.length():
			var ch := row[bx]
			var top_left := Vector2i(bx, by) * scale
			var middle := Vector2(top_left) + Vector2.ONE * scale * 0.5
			var block_ground: int = ROW_GROUND.get(ch, ICE)
			var block_terrain: int = ROW_TERRAIN.get(ch, Grid.TERRAIN_NONE)
			for dy in scale:
				for dx in scale:
					var cell := top_left + Vector2i(dx, dy)
					if layout.is_inside(cell):
						layout.ground[layout.index_of(cell)] = block_ground
						layout.terrain[layout.index_of(cell)] = block_terrain
			if ch == "I":
				layout.igloos.append(top_left)
			elif ch == "@":
				layout.holes.append(Vector2i(middle.floor()))
			elif ROW_CREATURES.has(ch):
				var n := layout.creatures.size()
				var heading := headings[n].to_int() if n < headings.length() else DEFAULT_HEADING
				layout.creatures.append({"kind": ROW_CREATURES[ch], "at": middle, "heading": heading})
	layout.name = rules.get("name", "")
	layout.limit = rules.get("limit", layout.limit)
	layout.speed = rules.get("speed", layout.speed)
	layout.lives = rules.get("lives", layout.lives)
	layout.par = rules.get("par", 0)
	return layout


# --- Painting (the editor) ------------------------------------------------------------------------

## Paints one cell with a brush (BRUSHES). Snow or sea takes away anything on the cell: an igloo
## over it, a hole or a creature. Returns whether anything changed.
func paint(cell: Vector2i, brush: String) -> bool:
	if not is_inside(cell) or not BRUSHES.has(brush):
		return false
	var spec: Dictionary = BRUSHES[brush]
	var index := index_of(cell)
	var changed: bool = ground[index] != spec["ground"] or terrain[index] != spec["terrain"]
	ground[index] = spec["ground"]
	terrain[index] = spec["terrain"]
	if spec["ground"] != ICE or spec["terrain"] != Grid.TERRAIN_NONE:
		changed = _clear_pieces(Rect2i(cell, Vector2i.ONE), spec["ground"] != ICE) or changed
	return changed


## Puts an igloo with its top-left at `cell`: the four cells become bare ice under it, and whatever
## stood there goes. False if it doesn't fit inside the rim or there are MAX_IGLOOS already.
func place_igloo(cell: Vector2i) -> bool:
	var rect := Rect2i(cell, Vector2i(2, 2))
	if not is_inside(cell) or not is_inside(rect.end - Vector2i.ONE) or igloos.size() >= MAX_IGLOOS:
		return false
	_clear_pieces(rect, true)
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			ground[index_of(Vector2i(x, y))] = ICE
			terrain[index_of(Vector2i(x, y))] = Grid.TERRAIN_NONE
	igloos.append(cell)
	return true


## Puts a breathing hole on a cell of bare ice (it pairs with the next one placed).
func place_hole(cell: Vector2i) -> bool:
	if not is_inside(cell) or holes.size() >= MAX_HOLES or holes.has(cell):
		return false
	_clear_pieces(Rect2i(cell, Vector2i.ONE), true)
	ground[index_of(cell)] = ICE
	terrain[index_of(cell)] = Grid.TERRAIN_NONE
	holes.append(cell)
	return true


## Puts a creature at a cell's centre, on ice (anything else there goes first).
func place_creature(kind: int, cell: Vector2i, heading := DEFAULT_HEADING) -> bool:
	if not is_inside(cell) or kind < 0 or kind >= Ball.Kind.size() or creatures.size() >= MAX_CREATURES:
		return false
	_clear_pieces(Rect2i(cell, Vector2i.ONE), true)
	if ground[index_of(cell)] != ICE:
		ground[index_of(cell)] = ICE
	creatures.append({"kind": kind, "at": Vector2(cell) + Vector2(0.5, 0.5), "heading": posmod(heading, HEADINGS)})
	return true


## Takes away what's at a cell: a creature on it, else a hole, else an igloo over it.
func remove_at(cell: Vector2i) -> bool:
	return _clear_pieces(Rect2i(cell, Vector2i.ONE), true)


## Turns the creature on a cell to the next heading. False if there's none there.
func turn_creature(cell: Vector2i, by := 1) -> bool:
	for creature in creatures:
		if Vector2i((creature["at"] as Vector2).floor()) == cell:
			creature["heading"] = posmod(int(creature["heading"]) + by, HEADINGS)
			return true
	return false


## Removes pieces on `rect`: creatures, and if `all`, holes and igloos too.
func _clear_pieces(rect: Rect2i, all: bool) -> bool:
	var changed := false
	for i in range(creatures.size() - 1, -1, -1):
		if rect.has_point(Vector2i((creatures[i]["at"] as Vector2).floor())):
			creatures.remove_at(i)
			changed = true
	if not all:
		return changed
	for i in range(holes.size() - 1, -1, -1):
		if rect.has_point(holes[i]):
			holes.remove_at(i)
			changed = true
	for i in range(igloos.size() - 1, -1, -1):
		if Rect2i(igloos[i], Vector2i(2, 2)).intersects(rect):
			igloos.remove_at(i)
			changed = true
	return changed


## Back to an open floe with no pieces (the rules stay).
func clear() -> void:
	for index in ground.size():
		ground[index] = SEA if _on_rim(Vector2i(index % width, index / width)) else ICE
		terrain[index] = Grid.TERRAIN_NONE
	igloos.clear()
	holes.clear()
	creatures.clear()


# --- Playing it -----------------------------------------------------------------------------------

## A stage plan, as StageTable gives (Run reads it): the creatures, limit and speed.
func plan() -> Dictionary:
	var kinds := []
	for creature in creatures:
		kinds.append(creature["kind"])
	return {"balls": creatures.size(), "limit": limit, "speed": speed, "kinds": kinds, "shape": "custom", "pools": 0}


func make_grid(fill_empty := true) -> Grid:
	return Grid.from_layout(self, fill_empty)


## The creatures, made at their starts with the stage's speed and base radius.
func make_balls(base_speed := Ball.DEFAULT_SPEED, radius := Ball.DEFAULT_RADIUS) -> Array[Ball]:
	var made: Array[Ball] = []
	var mate := -1
	for i in creatures.size():
		var creature := creatures[i]
		var kind: Ball.Kind = creature["kind"]
		var at: Vector2 = creature["at"]
		var heading := heading_vector(creature["heading"])
		match kind:
			Ball.Kind.KRILL:
				for k in Ball.KRILL_COUNT:
					made.append(Ball.of_kind(kind, at, heading.rotated(k * TAU / Ball.KRILL_COUNT), base_speed, radius))
			Ball.Kind.PAIR:
				var ball := Ball.of_kind(kind, at, heading, base_speed, radius)
				if mate < 0:
					mate = i
					ball.pair_id = i
				else:
					ball.pair_id = mate
					mate = -1
				made.append(ball)
			_:
				made.append(Ball.of_kind(kind, at, heading, base_speed, radius))
	return made


## A board to play: the grid, the creatures, the limit and the mittens (at the base speed × the
## layout's, unless `base_speed` says otherwise).
func make_board(base_speed := -1.0) -> Board:
	var board := Board.new(limit, lives, make_grid())
	board.place_balls(make_balls(Ball.DEFAULT_SPEED * speed if base_speed < 0.0 else base_speed))
	return board


## What stops this floe being played, in words; empty when it's ready.
func problems() -> Array[String]:
	var found: Array[String] = []
	if creatures.is_empty():
		found.append("Put at least one creature on the ice.")
		return found
	var grid := make_grid()
	if grid.open_count() <= 0:
		found.append("There's no open ice.")
		return found
	var pairs := 0
	for creature in creatures:
		var kind: Ball.Kind = creature["kind"]
		var at: Vector2 = creature["at"]
		var probe := Ball.of_kind(kind, at, Vector2.RIGHT)
		if grid.is_filled(Vector2i(at.floor())) or probe.overlaps_filled(grid, at):
			found.append("A %s is stuck in snow: give it room." % Ball.KIND_LABELS[kind].to_lower())
			break
		if kind == Ball.Kind.PAIR:
			pairs += 1
	if pairs % 2 == 1:
		found.append("A mated pair needs both penguins.")
	if holes.size() % 2 == 1:
		found.append("A breathing hole needs a partner.")
	if found.is_empty() and make_board().state == Board.State.CLEARED:
		found.append("Everyone is huddled before a wall is dug: a tighter limit, or more ice.")
	return found


# --- Share codes ----------------------------------------------------------------------------------

## The floe as a share code: "ICED-" and the whole layout, compressed, with a checksum after it,
## in base64.
func to_code() -> String:
	var out := StreamPeerBuffer.new()
	out.put_u8(CODE_VERSION)
	out.put_u8(width)
	out.put_u8(height)
	for index in ground.size():
		out.put_u8(ground[index] * 8 + terrain[index])
	out.put_u8(igloos.size())
	for at in igloos:
		out.put_u8(at.x)
		out.put_u8(at.y)
	out.put_u8(holes.size())
	for at in holes:
		out.put_u8(at.x)
		out.put_u8(at.y)
	out.put_u8(creatures.size())
	for creature in creatures:
		var at: Vector2 = creature["at"]
		out.put_u8(int(creature["kind"]))
		out.put_u16(roundi(at.x * 16.0))
		out.put_u16(roundi(at.y * 16.0))
		out.put_u8(int(creature["heading"]))
	out.put_u16(roundi(limit * 1000.0))
	out.put_u8(roundi(speed * 20.0))
	out.put_u8(lives)
	out.put_u8(par)
	var name_bytes := name.substr(0, MAX_NAME).to_utf8_buffer()
	out.put_u8(name_bytes.size())
	out.put_data(name_bytes)
	var packed := out.data_array.compress(FileAccess.COMPRESSION_DEFLATE)
	var sum := _checksum(packed)
	for shift in [24, 16, 8, 0]:
		packed.append((sum >> shift) & 0xFF)
	return CODE_PREFIX + Marshalls.raw_to_base64(packed)


## FNV-1a, 32 bits: a pasted code that's cut short or mistyped fails it before it's unpacked.
static func _checksum(bytes: PackedByteArray) -> int:
	var sum := 0x811c9dc5
	for byte in bytes:
		sum = ((sum ^ byte) * 0x01000193) & 0xFFFFFFFF
	return sum


## Whether text is well-formed base64 (Marshalls reports an engine error on anything else).
static func _is_base64(text: String) -> bool:
	if text.is_empty() or text.length() % 4 != 0:
		return false
	var padding := text.length() - text.rstrip("=").length()
	if padding > 2:
		return false
	for ch in text.rstrip("="):
		if not (ch in "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"):
			return false
	return true


## A floe from a share code, or null if the code isn't one (anything pasted is checked, never
## trusted: sizes, kinds, places and rules must all be in range).
static func from_code(code: String) -> FloeLayout:
	var text := code.strip_edges().replace(" ", "").replace("\n", "")
	if not text.begins_with(CODE_PREFIX):
		return null
	text = text.substr(CODE_PREFIX.length())
	if text.length() > 20000 or not _is_base64(text):
		return null
	var bytes := Marshalls.base64_to_raw(text)
	if bytes.size() < 7:
		return null
	var packed := bytes.slice(0, bytes.size() - 4)
	var sum := 0
	for i in range(bytes.size() - 4, bytes.size()):
		sum = (sum << 8) | bytes[i]
	if sum != _checksum(packed):
		return null
	var raw := packed.decompress_dynamic(65536, FileAccess.COMPRESSION_DEFLATE)
	if raw.is_empty():
		return null
	var reader := _Reader.new(raw)
	if reader.u8() != CODE_VERSION:
		return null
	var w := reader.u8()
	var h := reader.u8()
	if w != Grid.DEFAULT_WIDTH or h != Grid.DEFAULT_HEIGHT or reader.left() < w * h:
		return null
	var layout := FloeLayout.new(w, h)
	for index in w * h:
		var value := reader.u8()
		var cell_ground := value / 8
		var cell_terrain := value % 8
		if cell_ground > SEA or cell_terrain > Grid.TERRAIN_FISH:
			return null
		if layout.is_inside(Vector2i(index % w, index / w)):
			layout.ground[index] = cell_ground
			layout.terrain[index] = cell_terrain if cell_ground == ICE else Grid.TERRAIN_NONE
	var count := reader.u8()
	if count > MAX_IGLOOS:
		return null
	for i in count:
		var at := Vector2i(reader.u8(), reader.u8())
		if not layout.is_inside(at) or not layout.is_inside(at + Vector2i.ONE):
			return null
		layout.igloos.append(at)
	count = reader.u8()
	if count > MAX_HOLES:
		return null
	for i in count:
		var at := Vector2i(reader.u8(), reader.u8())
		if not layout.is_inside(at):
			return null
		layout.holes.append(at)
	count = reader.u8()
	if count > MAX_CREATURES:
		return null
	for i in count:
		var kind := reader.u8()
		var at := Vector2(reader.u16(), reader.u16()) / 16.0
		var heading := reader.u8()
		if kind >= Ball.Kind.size() or heading >= HEADINGS or not layout.is_inside(Vector2i(at.floor())):
			return null
		layout.creatures.append({"kind": kind, "at": at, "heading": heading})
	layout.limit = reader.u16() / 1000.0
	layout.speed = reader.u8() / 20.0
	layout.lives = reader.u8()
	layout.par = reader.u8()
	var name_length := reader.u8()
	layout.name = reader.bytes(name_length).get_string_from_utf8().substr(0, MAX_NAME)
	if not reader.ok:
		return null
	if layout.limit < LIMIT_RANGE.x - 0.0005 or layout.limit > LIMIT_RANGE.y + 0.0005 \
			or layout.speed < SPEED_RANGE.x - 0.001 or layout.speed > SPEED_RANGE.y + 0.001 \
			or layout.lives < LIVES_RANGE.x or layout.lives > LIVES_RANGE.y or layout.par > PAR_MAX:
		return null
	return layout


## Whether two layouts are the same floe with the same rules.
func same_as(other: FloeLayout) -> bool:
	return other != null and ground == other.ground and terrain == other.terrain and igloos == other.igloos \
		and holes == other.holes and str(creatures) == str(other.creatures) and name == other.name \
		and is_equal_approx(limit, other.limit) and is_equal_approx(speed, other.speed) \
		and lives == other.lives and par == other.par


func copy() -> FloeLayout:
	var twin := FloeLayout.new(width, height)
	twin.ground = ground.duplicate()
	twin.terrain = terrain.duplicate()
	twin.igloos = igloos.duplicate()
	twin.holes = holes.duplicate()
	twin.creatures = creatures.duplicate(true)
	twin.name = name
	twin.limit = limit
	twin.speed = speed
	twin.lives = lives
	twin.par = par
	return twin


## Reads a share code's bytes without ever reading past the end (ok turns false instead).
class _Reader extends RefCounted:
	var ok := true
	var _data: PackedByteArray
	var _at := 0

	func _init(data: PackedByteArray) -> void:
		_data = data

	func left() -> int:
		return _data.size() - _at

	func u8() -> int:
		if _at + 1 > _data.size():
			ok = false
			return 0
		_at += 1
		return _data[_at - 1]

	func u16() -> int:
		if _at + 2 > _data.size():
			ok = false
			return 0
		_at += 2
		return _data.decode_u16(_at - 2)

	func bytes(count: int) -> PackedByteArray:
		if _at + count > _data.size():
			ok = false
			return PackedByteArray()
		_at += count
		return _data.slice(_at - count, _at)
