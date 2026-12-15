class_name Palette
extends RefCounted
## The game's colours. The colour-blind-safe palette (from the Okabe–Ito set) swaps the hues
## that carry meaning; state never reads by colour alone in either palette (stripes, outlines,
## icons and text carry it too). Settings sets `colorblind`.

## The open sea around an ice floe: light ice for open space, white snow for filled space, the
## two crews' parkas (blue and orange) for the wall halves, dark penguins. The interface is cut
## from the same ice: snow-white slabs and dark sea ink, with the beak's orange for the way on.
const DEFAULT := {
	"background": Color("0f4a57"),
	## The sunlight on the floe (the day arc tints it).
	"sun": Color("ffffff"),
	## The sea around the floe (Sea): paler near the floe, deeper far out, and its foam.
	"sea_near": Color("176a79"),
	"sea_far": Color("092f3a"),
	"foam": Color("e6f8ff"),
	"grid_line": Color("8fbfd6"),
	"open": Color("a9d6ea"),
	## Meltwater pools on the floe (open, but no wall starts there), and their ripples.
	"pool": Color("3d8fbf"),
	"pool_ripple": Color("e6f8ff", 0.55),
	## Breathing holes: open water through the ice, and the snow lip around each.
	"hole": Color("0d3a52"),
	"hole_rim": Color("f4fbff", 0.85),
	## Phase 2 terrain (each also has its own pattern: streaks, dimples, cracks, fish), drifting
	## bergs, the fault line, the leopard seal under the ice, a mated pair's tether and the net.
	"slick": Color("d7f3ff"),
	"drift": Color("f2f8fb"),
	"thin": Color("5e9fc6"),
	"thin_line": Color("1d4f6e"),
	"fish": Color("ff9e7a"),
	"berg": Color("cfeeff"),
	"crack": Color("0b2d40"),
	"leopard": Color("06212c", 0.45),
	"tether": Color("ffd25a"),
	## A Daily Floe's ghost: the day's best run's walls, faint on the ice (a violet no crew wears).
	"ghost": Color("8f7dff"),
	"net": Color("f5f9fc"),
	"fog": Color("0a2a33", 0.88),
	## Card strips: a trade-off's cost line (the colour-blind palette's vermilion in both) and
	## Legendary.
	"trade": Color("d55e00"),
	"legendary": Color("ffd25a"),
	"filled": Color("eef5fa"),
	"filled_rim": Color("6f97b5"),
	"pen_locked": Color("5fc48e"),
	"half_a": Color("2a74cc"),
	"half_b": Color("e5761a"),
	"stripe": Color("ffffff", 0.35),
	"ball": Color("1f2a3c"),
	"ball_mark": Color("f5f9fc"),
	"frozen": Color("5fb4ff"),
	"preview": Color("0a2a33", 0.2),
	"preview_blocked": Color("ff3b5c", 0.32),
	"text": Color("f3f8f9"),
	"text_dim": Color("93c1cb"),
	"good": Color("3ccf8e"),
	"bad": Color("ff4d5e"),
	"xp": Color("ffa424"),
	## Dark text on snow and orange, and the veil behind the menus.
	"ink": Color("082731"),
	"veil": Color("072b35"),
	## A slab of ice in the interface: its face and the darker underside it stands on.
	"slab": Color("ffffff", 0.1),
	"slab_side": Color("000000", 0.3),
	"focus": Color("ffffff"),
	"common": Color("d3e6ea"),
	"rare": Color("4fb3ff"),
	"epic": Color("c08cff"),
}

const COLORBLIND := {
	# A darker gold than the ice, so a locked huddle differs from open ice in lightness too (grey).
	"pen_locked": Color("b5a332"),
	"half_a": Color("0072b2"),
	"half_b": Color("e69f00"),
	"preview_blocked": Color("d55e00", 0.34),
	"good": Color("f0e442"),
	"bad": Color("d55e00"),
	"xp": Color("e69f00"),
	"rare": Color("56b4e9"),
	"epic": Color("cc79a7"),
	"tether": Color("f0e442"),
	"fish": Color("e69f00"),
	"legendary": Color("f0e442"),
}


## Endless biomes (StageTable.BIOMES) recolour the scenery only: the sea, its foam, the
## background and the floe's flank. Nothing that carries meaning changes, so contrast on the floe
## and both palettes hold. Pack ice is the default look.
const BIOMES := {
	"glacier": {
		"background": Color("1d3f52"),
		"sea_near": Color("2f6d80"),
		"sea_far": Color("10303f"),
		"foam": Color("f2fbff"),
		"grid_line": Color("a6cbe0"),
	},
	"aurora": {
		"background": Color("081a30"),
		"sea_near": Color("135a5c"),
		"sea_far": Color("050f24"),
		"foam": Color("d2ffe9"),
		"grid_line": Color("86c3cf"),
	},
}


## The day arc: the scenery's light over a run, from dawn at stage 1 through day and dusk into
## polar night, with the aurora over the last stage (Run.day_time). Each key is a time (0 dawn,
## 1 the aurora's night) and the scenery's colours then; between keys they blend. Like the biomes
## it recolours the scenery only, so nothing that carries meaning changes (test_presentation.gd
## checks the HUD's text and the floe against every key, in both palettes). DAY is the plain look
## (the title, menus and one-floe modes), and its key is DEFAULT's own colours.
const DAY := 0.3
const DAY_ARC := [
	[0.0, {
		"background": Color("2c4460"),
		"sea_near": Color("2d6577"),
		"sea_far": Color("182b45"),
		"foam": Color("ffeef0"),
		"grid_line": Color("b9c6dd"),
		"sun": Color("ffeedf"),
	}],
	[DAY, {
		"background": Color("0f4a57"),
		"sea_near": Color("176a79"),
		"sea_far": Color("092f3a"),
		"foam": Color("e6f8ff"),
		"grid_line": Color("8fbfd6"),
		"sun": Color("ffffff"),
	}],
	[0.7, {
		"background": Color("0d2d44"),
		"sea_near": Color("124b60"),
		"sea_far": Color("061a29"),
		"foam": Color("dcefff"),
		"grid_line": Color("8db0cc"),
		"sun": Color("e6edff"),
	}],
	[1.0, {
		"background": Color("081a30"),
		"sea_near": Color("135a5c"),
		"sea_far": Color("050f24"),
		"foam": Color("d2ffe9"),
		"grid_line": Color("86c3cf"),
		"sun": Color("dce8ff"),
	}],
]
## From this late in the day the aurora's ribbons show on the sea (Sea).
const AURORA_FROM := 0.95


static var colorblind := false:
	set(value):
		colorblind = value
		_resolved.clear()
## The Endless biome on show ("" for none): set by the game as each stage begins.
static var biome := "":
	set(value):
		biome = value
		_resolved.clear()
## The time in the day arc (set_day), and its colours.
static var day := DAY
static var _arc := arc_colors(DAY)
## Each colour as c() last worked it out, until the palette, biome or time of day changes (the
## board and HUD ask for hundreds a frame).
static var _resolved := {}


static func c(color_name: String) -> Color:
	var known: Variant = _resolved.get(color_name)
	if known != null:
		return known
	var found: Color
	if colorblind and COLORBLIND.has(color_name):
		found = COLORBLIND[color_name]
	elif biome != "" and BIOMES.has(biome) and BIOMES[biome].has(color_name):
		found = BIOMES[biome][color_name]
	elif _arc.has(color_name):
		found = _arc[color_name]
	else:
		found = DEFAULT[color_name]
	_resolved[color_name] = found
	return found


## Moves the scenery to a time in the day arc (0 dawn to 1 the aurora's night).
static func set_day(time: float) -> void:
	day = clampf(time, 0.0, 1.0)
	_arc = arc_colors(day)
	_resolved.clear()


## The day arc's colours at a time: the two keys either side, blended.
static func arc_colors(time: float) -> Dictionary:
	var t := clampf(time, 0.0, 1.0)
	for i in DAY_ARC.size() - 1:
		var from: Array = DAY_ARC[i]
		var to: Array = DAY_ARC[i + 1]
		if is_equal_approx(t, float(to[0])):
			return (to[1] as Dictionary).duplicate()
		if t <= float(to[0]):
			var k := (t - float(from[0])) / (float(to[0]) - float(from[0]))
			var blend := {}
			for key: String in from[1]:
				blend[key] = (from[1][key] as Color).lerp(to[1][key], k)
			return blend
	return (DAY_ARC[-1][1] as Dictionary).duplicate()


## Whether it's late enough in the day for the aurora.
static func aurora_out() -> bool:
	return biome == "aurora" or biome == "" and day >= AURORA_FROM


## WCAG contrast ratio of two colours (1 to 21).
static func contrast(a: Color, b: Color) -> float:
	var la := _luminance(a)
	var lb := _luminance(b)
	return (maxf(la, lb) + 0.05) / (minf(la, lb) + 0.05)


static func _luminance(color: Color) -> float:
	var linear := func(v: float) -> float: return v / 12.92 if v <= 0.04045 else pow((v + 0.055) / 1.055, 2.4)
	return 0.2126 * linear.call(color.r) + 0.7152 * linear.call(color.g) + 0.0722 * linear.call(color.b)
