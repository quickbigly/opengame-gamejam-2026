class_name ShareCardView
extends SubViewport
## Draws a share card (ShareCard.content) off screen, once, and hands back its picture: render()
## adds one to the tree, waits for it to be drawn and frees it. Drawn in the menus' look: dark sea,
## the name in blocks of snow, slabs of ice for the readings and a tile per upgrade.

const MARGIN := 64.0
const TILE := Vector2(70, 70)
const TILE_GAP := 12.0

var content := {}
var _canvas := Control.new()


func _init(card: Dictionary = {}) -> void:
	content = card
	size = ShareCard.SIZE
	disable_3d = true
	transparent_bg = false
	render_target_update_mode = SubViewport.UPDATE_ONCE
	_canvas.size = Vector2(ShareCard.SIZE)
	_canvas.draw.connect(_draw_card)
	add_child(_canvas)


## The card's picture (an Image of ShareCard.SIZE), drawn under `parent`.
static func render(parent: Node, card: Dictionary) -> Image:
	var view := ShareCardView.new(card)
	parent.add_child(view)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var image := view.get_texture().get_image()
	view.queue_free()
	return image


func _draw_card() -> void:
	var ci := _canvas
	var card_size := Vector2(ShareCard.SIZE)
	# The sea: dark at the top, the near sea's teal below, with a few flakes.
	var top := Palette.c("background")
	var bottom := Palette.c("sea_near").darkened(0.35)
	ci.draw_polygon(PackedVector2Array([Vector2.ZERO, Vector2(card_size.x, 0), card_size, Vector2(0, card_size.y)]),
		PackedColorArray([top, top, bottom, bottom]))
	var flakes := RandomNumberGenerator.new()
	flakes.seed = hash(content.get("seed", ""))
	for i in 70:
		var at := Vector2(flakes.randf() * card_size.x, flakes.randf() * card_size.y)
		ci.draw_circle(at, flakes.randf_range(1.0, 2.6), Color(1, 1, 1, flakes.randf_range(0.15, 0.5)))
	_draw_name(ci, Vector2(MARGIN, MARGIN))

	var heading := UiStyle.heading()
	var victory: bool = content.get("victory", false)
	var headline: String = str(content.get("headline", "")).to_upper()
	var x := MARGIN
	ci.draw_string_outline(heading, Vector2(x, 228), headline, HORIZONTAL_ALIGNMENT_LEFT, -1, 54, 10, Palette.c("ink"))
	ci.draw_string(heading, Vector2(x, 228), headline, HORIZONTAL_ALIGNMENT_LEFT, -1, 54, Palette.c("good") if victory else Palette.c("bad"))
	var score: String = content.get("score", "0")
	ci.draw_string_outline(heading, Vector2(x, 318), score, HORIZONTAL_ALIGNMENT_LEFT, -1, 84, 12, Palette.c("ink"))
	ci.draw_string(heading, Vector2(x, 318), score, HORIZONTAL_ALIGNMENT_LEFT, -1, 84, Palette.c("text"))
	var about: Array[String] = [str(content.get("stage", ""))]
	for tag: String in content.get("tags", []):
		about.append(tag)
	UiStyle.draw_caps(ci, Vector2(x + 4, 360), "   ·   ".join(PackedStringArray(about)), Palette.c("xp"), -1, HORIZONTAL_ALIGNMENT_LEFT, 18)

	_draw_tiles(ci, Vector2(MARGIN, 404))

	var foot := card_size.y - 40.0
	UiStyle.draw_caps(ci, Vector2(MARGIN, foot), "%s   ·   play the same floes in Iced In" % content.get("seed", ""), Palette.c("text_dim"), -1, HORIZONTAL_ALIGNMENT_LEFT, 16)


## "ICED IN" in blocks of snow, as on the title (scenes/ui/screens.gd's Wordmark), "IN" in orange.
func _draw_name(ci: CanvasItem, at: Vector2) -> void:
	const LETTERS := {
		"C": [".####", "#....", "#....", "#....", ".####"],
		"E": ["#####", "#....", "####.", "#....", "#####"],
		"D": ["####.", "#...#", "#...#", "#...#", "####."],
		"I": ["###", ".#.", ".#.", ".#.", "###"],
		"N": ["#...#", "##..#", "#.#.#", "#..##", "#...#"],
		" ": ["..", "..", "..", "..", ".."],
	}
	const CELL := 13.0
	var column := 0
	var text := "ICED IN"
	for i in text.length():
		var rows: Array = LETTERS[text[i]]
		var orange := i >= 5
		var face := Palette.c("xp") if orange else Palette.c("filled")
		var side := face.darkened(0.45) if orange else Palette.c("filled_rim")
		for r in rows.size():
			var row: String = rows[r]
			for c in row.length():
				if row[c] != "#":
					continue
				var block := Rect2(at + Vector2((column + c) * CELL, r * CELL), Vector2(CELL - 2.0, CELL - 2.0))
				ci.draw_rect(Rect2(block.position + Vector2(0, 4), block.size), side)
				ci.draw_rect(block, face)
		column += rows[0].length() + 1


## The build: a tile per upgrade held, in rows, each a slab of dark ice with the upgrade's mark in
## its rarity's colour and a top edge as thick as the rarity is high (so rarity never reads by
## colour alone), and its stacks under the mark.
func _draw_tiles(ci: CanvasItem, at: Vector2) -> void:
	var upgrades: Array = content.get("upgrades", [])
	if upgrades.is_empty():
		UiStyle.draw_caps(ci, at + Vector2(4, 24), "No upgrades taken", Palette.c("text_dim"), -1, HORIZONTAL_ALIGNMENT_LEFT, 16)
		return
	var per_row := int((ShareCard.SIZE.x - 2.0 * MARGIN + TILE_GAP) / (TILE.x + TILE_GAP))
	var shown := mini(upgrades.size(), ShareCard.MOST_TILES)
	var more := upgrades.size() - shown
	if more > 0:
		shown -= 1
		more += 1
	var heading := UiStyle.heading()
	for i in shown + (1 if more > 0 else 0):
		var tile := Rect2(at + Vector2((i % per_row) * (TILE.x + TILE_GAP), (i / per_row) * (TILE.y + TILE_GAP)), TILE)
		ci.draw_rect(tile, Color(Palette.c("ink"), 0.85))
		if i >= shown:
			ci.draw_string(heading, Vector2(tile.position.x, tile.get_center().y + 8.0), "+%d" % more, HORIZONTAL_ALIGNMENT_CENTER, TILE.x, 24, Palette.c("text"))
			continue
		var upgrade: Dictionary = upgrades[i]
		var rarity: int = upgrade["rarity"]
		var color := Palette.c(["common", "rare", "epic", "trade", "legendary"][rarity])
		var edge: float = [3.0, 6.0, 9.0, 6.0, 9.0][rarity]
		ci.draw_rect(Rect2(tile.position, Vector2(TILE.x, edge)), color)
		ci.draw_string(heading, Vector2(tile.position.x, tile.position.y + 44.0), upgrade["mark"], HORIZONTAL_ALIGNMENT_CENTER, TILE.x, 28, color)
		if int(upgrade["stacks"]) > 1:
			ci.draw_string(UiStyle.caps(), Vector2(tile.position.x, tile.end.y - 8.0), "×%d" % upgrade["stacks"], HORIZONTAL_ALIGNMENT_CENTER, TILE.x, 14, Palette.c("text_dim"))
