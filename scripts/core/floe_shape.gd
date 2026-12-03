class_name FloeShape
extends RefCounted
## The shape of a stage's floe. Pure logic, like Grid. Each cell inside the border is one of:
##   ICE    open floor to play on
##   RIDGE  a snow ridge: filled from the start, so walls stop against it like the border
##   SEA    open water outside the floe's outline. Grid rings the floe with a snow rim (the
##          border, following the outline) and leaves the rest as water.
## OPEN, the plain rectangle, is all ice. Ridge shapes keep the rectangle's outline and raise
## ridges inside it; outline shapes give the floe another silhouette.
##
## Every shape leaves one 4-connected open area, so nothing is captured before the first wall.
## Pen limits are a fraction of the open area (Grid.playable_area), so a smaller floe has
## smaller pens, not tighter ones.
##
## Shapes are measured from the grid's centre in cells, so they scale with the grid's size.

const ICE := 0
const RIDGE := 1
const SEA := 2

const OPEN := "open"
# Ridges inside the rectangle.
const CORNERS := "corners"
const ROUND := "round"
const BAY := "bay"
const BERG := "berg"
const NARROWS := "narrows"
const CROSS := "cross"
const SERACS := "seracs"
# Other outlines, with water around them.
const ISLE := "isle"
const DIAMOND := "diamond"
const TWIN := "twin"
const CRESCENT := "crescent"
const RAGGED := "ragged"

## Every shape, in the order Endless cycles through them (OPEN first, and skipped there).
const ALL: Array[String] = [
	OPEN, CORNERS, ISLE, BAY, RAGGED, BERG, TWIN, ROUND, NARROWS, DIAMOND, CROSS, CRESCENT, SERACS,
]

## Shapes with another outline than the rectangle, and water around them.
const OUTLINES: Array[String] = [ISLE, DIAMOND, TWIN, CRESCENT, RAGGED]

## What players see on the stage intro.
const LABELS := {
	OPEN: "Open floe",
	CORNERS: "Cut corners",
	ROUND: "Round floe",
	BAY: "The bay",
	BERG: "Iceberg",
	NARROWS: "The narrows",
	CROSS: "Crossroads",
	SERACS: "Seracs",
	ISLE: "Ice isle",
	DIAMOND: "Diamond",
	TWIN: "Twin floes",
	CRESCENT: "Crescent",
	RAGGED: "Broken floe",
}

## Seracs: pillars of 2 × 2 cells, centred at these fractions of the grid.
const SERAC_SPOTS: Array[Vector2] = [
	Vector2(0.27, 0.3), Vector2(0.73, 0.3), Vector2(0.5, 0.5), Vector2(0.27, 0.7), Vector2(0.73, 0.7),
]


static func label(shape: String) -> String:
	return LABELS.get(shape, LABELS[OPEN])


static func is_shape(shape: String) -> bool:
	return LABELS.has(shape)


## Whether a cell inside the border starts as a ridge in this shape.
static func is_ridge(shape: String, cell: Vector2i, width: int, height: int) -> bool:
	return cell_kind(shape, cell, width, height) == RIDGE


## What a cell inside the border is in this shape: ICE, RIDGE or SEA. Unknown shapes are OPEN.
static func cell_kind(shape: String, cell: Vector2i, width: int, height: int) -> int:
	# Offset from the centre of the grid to the centre of the cell, in cells.
	var sx := cell.x + 0.5 - width * 0.5
	var sy := cell.y + 0.5 - height * 0.5
	var dx := absf(sx)
	var dy := absf(sy)
	# Half the open interior, in cells (the border takes one cell each side).
	var hx := width * 0.5 - 1.0
	var hy := height * 0.5 - 1.0
	match shape:
		CORNERS:
			# An octagon: each corner cut off along a diagonal, about a quarter of the short side.
			return RIDGE if dx + dy > hx + hy - hy * 0.55 else ICE
		ROUND:
			# An ellipse a little wider than the interior, so the sides stay straight mid-way.
			var ex := dx / (hx * 1.12)
			var ey := dy / (hy * 1.12)
			return RIDGE if ex * ex + ey * ey > 1.0 else ICE
		BAY:
			# The top-right quarter or so is gone: an L-shaped floe.
			return RIDGE if cell.x + 0.5 > width * 0.6 and cell.y + 0.5 < height * 0.42 else ICE
		BERG:
			# A rounded iceberg frozen into the middle: the floe is a ring around it.
			var bx := dx / (hx * 0.3)
			var by := dy / (hy * 0.3)
			return RIDGE if bx * bx + by * by < 1.0 else ICE
		NARROWS:
			# Two wedges from the top and bottom edges pinch the floe into two lobes joined by
			# a gap about 0.4 × the half-height tall.
			return RIDGE if dy > hy * 0.22 + dx * 1.5 else ICE
		CROSS:
			# A plus: each corner loses a rectangle.
			return RIDGE if dx > hx * 0.48 and dy > hy * 0.6 else ICE
		SERACS:
			for spot in SERAC_SPOTS:
				var at := Vector2i(roundi(spot.x * width), roundi(spot.y * height))
				if cell.x >= at.x - 1 and cell.x <= at.x and cell.y >= at.y - 1 and cell.y <= at.y:
					return RIDGE
			return ICE
		ISLE:
			# A lumpy oval: an ellipse whose radius swells and dips around it.
			var angle := atan2(sy / hy, sx / hx)
			var reach := 0.97 + 0.07 * sin(3.0 * angle + 0.6) + 0.04 * sin(5.0 * angle + 2.1)
			return SEA if Vector2(sx / hx, sy / hy).length() > reach else ICE
		DIAMOND:
			# A rhombus with its points blunted where they meet the rectangle.
			return SEA if dx / hx + dy / hy > 1.15 else ICE
		TWIN:
			# Two round floes side by side, frozen together through a neck.
			var lobe := Vector2((dx - hx * 0.5) / (hx * 0.52), sy / (hy * 0.98))
			var neck := dx < hx * 0.5 and dy < hy * 0.32
			return ICE if lobe.length() <= 1.0 or neck else SEA
		CRESCENT:
			# An oval with a round bite out of its right side.
			var body := Vector2(sx / (hx * 1.03), sy / (hy * 1.03))
			var bite := Vector2((sx - hx * 0.62) / (hx * 0.6), sy / (hy * 0.62))
			return ICE if body.length() <= 1.0 and bite.length() > 1.0 else SEA
		RAGGED:
			# The rectangle with its edges broken off unevenly, up to 4 cells deep.
			var from_left := cell.x - 1
			var from_right := width - 2 - cell.x
			var from_top := cell.y - 1
			var from_bottom := height - 2 - cell.y
			if from_top < _ragged_depth(cell.x, 0.0) or from_bottom < _ragged_depth(cell.x, 1.7) \
					or from_left < _ragged_depth(cell.y, 3.1) or from_right < _ragged_depth(cell.y, 4.6):
				return SEA
			return ICE
	return ICE


## How far a broken edge bites in at position `along` it, in whole cells (0 to 4).
static func _ragged_depth(along: int, phase: float) -> int:
	var wave := 1.4 + 1.3 * sin(along * 0.53 + phase) + 0.9 * sin(along * 1.31 + phase * 2.0)
	return clampi(floori(wave), 0, 4)
