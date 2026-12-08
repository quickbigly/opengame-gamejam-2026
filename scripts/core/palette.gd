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
	"pen_locked": Color("efe7a4"),
	"half_a": Color("0072b2"),
	"half_b": Color("e69f00"),
	"preview_blocked": Color("d55e00", 0.34),
	"good": Color("f0e442"),
	"bad": Color("d55e00"),
	"xp": Color("e69f00"),
	"rare": Color("56b4e9"),
	"epic": Color("cc79a7"),
}


static var colorblind := false


static func c(color_name: String) -> Color:
	if colorblind and COLORBLIND.has(color_name):
		return COLORBLIND[color_name]
	return DEFAULT[color_name]
