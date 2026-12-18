class_name UiStyle
extends RefCounted
## The interface's look, shared by the menus (scenes/ui/screens.gd) and the HUD (field.gd): cut
## ice. Chakra Petch (a square face with clipped corners, SIL Open Font License, art/fonts) for
## all text; slanted slabs with a darker underside, like the snow blocks the crews dig, for
## buttons, keys and chips; no panels and no rounded corners. Text sits straight on the sea or
## on a veil over it. Colours come from Palette, so the colour-blind palette reaches all of it.

const BOLD := preload("res://art/fonts/ChakraPetch-Bold.ttf")
const SEMIBOLD := preload("res://art/fonts/ChakraPetch-SemiBold.ttf")
const MEDIUM := preload("res://art/fonts/ChakraPetch-Medium.ttf")

## How far a slab leans: its top edge sits this many pixels right of its bottom per pixel of
## height.
const SKEW := 0.25
## A slab's underside, in pixels.
const DEPTH := 4
## Keycaps: text size, height (underside included).
const KEY_SIZE := 12
const KEY_HEIGHT := 22.0

static var _fonts := {}
static var _boxes := {}


## Text: Chakra Petch Medium.
static func body() -> Font:
	return _variant(MEDIUM, 0)


## Text that must read at a glance over the sea (descriptions on the menus): Chakra Petch SemiBold.
static func body_bold() -> Font:
	return _variant(SEMIBOLD, 0)


## Headings and numbers: Chakra Petch Bold, a little spaced.
static func heading() -> Font:
	return _variant(BOLD, 1)


## Small spaced capitals ("STAGE", "BEST"): Chakra Petch SemiBold. The caller upper-cases the
## text (Label.uppercase, or String.to_upper()).
static func caps() -> Font:
	return _variant(SEMIBOLD, 2)


## Small spaced capitals on the menus, a weight up: Chakra Petch Bold.
static func caps_bold() -> Font:
	return _variant(BOLD, 2)


static func _variant(base: FontFile, spacing: int) -> Font:
	var key := "%s %d" % [base.resource_path, spacing]
	if not _fonts.has(key):
		var font := FontVariation.new()
		font.base_font = base
		font.spacing_glyph = spacing
		font.fallbacks = [ThemeDB.fallback_font]
		_fonts[key] = font
	return _fonts[key]


## A slab: a leaning face over a darker underside `depth` pixels deep. With `outline` > 0 it's
## only an outline that width (for focus rings), drawn `grow` pixels outside the slab.
static func slab(fill: Color, side := Color.TRANSPARENT, depth := DEPTH, outline := 0, grow := 0.0, skew := SKEW) -> StyleBoxFlat:
	var key := "%s %s %d %d %f %f" % [fill.to_html(), side.to_html(), depth, outline, grow, skew]
	if _boxes.has(key):
		return _boxes[key]
	if _boxes.size() > 512:  # fades make many one-off colours
		_boxes.clear()
	var style := StyleBoxFlat.new()
	style.skew = Vector2(skew, 0)
	style.anti_aliasing = true
	if outline > 0:
		style.draw_center = false
		style.border_color = fill
		style.set_border_width_all(outline)
		style.set_expand_margin_all(grow)
	else:
		style.bg_color = fill
		if side.a > 0.0 and depth > 0:
			style.border_color = side
			style.border_width_bottom = depth
	_boxes[key] = style
	return style


static func draw_slab(ci: CanvasItem, rect: Rect2, fill: Color, side := Color.TRANSPARENT, depth := DEPTH) -> void:
	ci.draw_style_box(slab(fill, side, depth), rect)


## Text with a thin dark edge, so it reads over the sea and over the ice alike.
static func draw_text(ci: CanvasItem, at: Vector2, text: String, font: Font, size: int, color: Color, width := -1.0, align := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	ci.draw_string_outline(font, at, text, align, width, size, 5, Color(Palette.c("ink"), 0.75 * color.a))
	ci.draw_string(font, at, text, align, width, size, color)


## A label in small spaced capitals, its baseline at `at`.
static func draw_caps(ci: CanvasItem, at: Vector2, text: String, color: Color, width := -1.0, align := HORIZONTAL_ALIGNMENT_LEFT, size := 11) -> void:
	draw_text(ci, at, text.to_upper(), caps(), size, color, width, align)


## How wide a keycap for `text` is.
static func key_width(text: String, size := KEY_SIZE) -> float:
	return maxf(KEY_HEIGHT + 4.0, heading().get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x + 16.0)


## A key as a small slab of dark ice with snow lettering (it reads over the sea and over the
## floe), its top-left at `at`; returns its width. An `accent` key is that colour, lettered dark.
static func draw_key(ci: CanvasItem, at: Vector2, text: String, alpha := 1.0, accent := Color.TRANSPARENT, size := KEY_SIZE) -> float:
	var width := key_width(text, size)
	var ink := Palette.c("ink")
	var face := Color(ink, 0.88) if accent == Color.TRANSPARENT else accent
	var side := Palette.c("text_dim") if accent == Color.TRANSPARENT else accent.darkened(0.45)
	ci.draw_style_box(slab(Color(face, face.a * alpha), Color(side, alpha), 3), Rect2(at, Vector2(width, KEY_HEIGHT)))
	var font := heading()
	var baseline := at.y + (KEY_HEIGHT - 3.0) * 0.5 + (font.get_ascent(size) - font.get_descent(size)) * 0.5
	var lettering := Palette.c("text") if accent == Color.TRANSPARENT else ink
	ci.draw_string(font, Vector2(at.x, baseline), text, HORIZONTAL_ALIGNMENT_CENTER, width, size, Color(lettering, alpha))
	return width


## Keys in a row with separators between them ("Esc" "/" "P"): `parts` alternates keys and the
## words between them, starting with a key. Returns the row's width.
static func draw_keys(ci: CanvasItem, at: Vector2, parts: Array, alpha := 1.0) -> float:
	var x := at.x
	for i in parts.size():
		if i % 2 == 0:
			x += draw_key(ci, Vector2(x, at.y), parts[i], alpha) + 5.0
		else:
			var word: String = parts[i]
			draw_text(ci, Vector2(x, at.y + 15.0), word, body(), 12, Color(Palette.c("text_dim"), alpha))
			x += body().get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x + 5.0
	return x - 5.0 - at.x


## A mitten, `size` pixels square with its top-left at `at`: red with a white cuff when held,
## an outline when not.
static func draw_mitten(ci: CanvasItem, at: Vector2, held: bool, size := 22.0) -> void:
	ci.draw_texture(Sprites.icon("mitten" if held else "mitten_empty", size), at)


## A row of pips (owned upgrade stacks, ability charge): `filled` solid leaning bars of `color`,
## then hollow ones up to `count`. Returns the row's width.
static func draw_pips(ci: CanvasItem, at: Vector2, filled: int, count: int, color: Color, pip := Vector2(10, 8), gap := 4.0) -> float:
	for i in count:
		var rect := Rect2(at + Vector2(i * (pip.x + gap), 0), pip)
		if i < filled:
			ci.draw_style_box(slab(color, Color.TRANSPARENT, 0, 0, 0.0, 0.5), rect)
		else:
			ci.draw_style_box(slab(Color(Palette.c("text_dim"), 0.6), Color.TRANSPARENT, 0, 1, 0.0, 0.5), rect)
	return count * (pip.x + gap) - gap
