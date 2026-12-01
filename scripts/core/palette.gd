class_name Palette
extends RefCounted
## The game's colours. The colour-blind-safe palette (from the Okabe–Ito set) swaps the hues
## that carry meaning; state never reads by colour alone in either palette (stripes, outlines,
## icons and text carry it too). Settings sets `colorblind`.

## Polar night around an ice floe: light ice for open space, white snow for filled space, the
## two crews' parkas (blue and orange) for the wall halves, dark penguins.
const DEFAULT := {
	"background": Color("10203a"),
	"background_glow": Color("1f3a63"),
	"grid_line": Color("8fbfd6"),
	"open": Color("a9d6ea"),
	"filled": Color("eef5fa"),
	"filled_rim": Color("6f97b5"),
	"pen_locked": Color("8fdcb4"),
	"half_a": Color("2a74cc"),
	"half_b": Color("e5761a"),
	"stripe": Color("ffffff", 0.35),
	"ball": Color("1f2a3c"),
	"ball_mark": Color("f5f9fc"),
	"ball_locked": Color("1d6b4a"),
	"frozen": Color("5fb4ff"),
	"preview": Color("10203a", 0.2),
	"preview_blocked": Color("ff3b5c", 0.32),
	"text": Color("eef5fb"),
	"text_dim": Color("a9c0d6"),
	"good": Color("3ccf8e"),
	"bad": Color("ff3b5c"),
	"xp": Color("f5a524"),
	"panel": Color("172b4a"),
	"panel_edge": Color("2d4669"),
	"button": Color("22395c"),
	"button_hover": Color("2f4a73"),
	"focus": Color("9fd3f0"),
	"common": Color("a9c0d6"),
	"rare": Color("4f9be8"),
	"epic": Color("a77bf3"),
}

const COLORBLIND := {
	"pen_locked": Color("efe7a4"),
	"half_a": Color("0072b2"),
	"half_b": Color("e69f00"),
	"ball_locked": Color("5a4b00"),
	"preview_blocked": Color("d55e00", 0.34),
	"good": Color("f0e442"),
	"bad": Color("d55e00"),
	"xp": Color("e69f00"),
	"focus": Color("56b4e9"),
	"rare": Color("56b4e9"),
	"epic": Color("cc79a7"),
}


static var colorblind := false


static func c(color_name: String) -> Color:
	if colorblind and COLORBLIND.has(color_name):
		return COLORBLIND[color_name]
	return DEFAULT[color_name]
