extends SceneTree
## Draws the project icon and the loading splash (the game's name in cells, like the title
## screen's wordmark) to res://art/. Rerun after changing the palette or the letters.
##   dev -Godot --headless --path . --script res://scripts/dev/make_art.gd

const LETTERS := {
	"B": ["####.", "#...#", "####.", "#...#", "####."],
	"O": [".###.", "#...#", "#...#", "#...#", ".###."],
	"X": ["#...#", ".#.#.", "..#..", ".#.#.", "#...#"],
	"C": [".####", "#....", "#....", "#....", ".####"],
	"E": ["#####", "#....", "####.", "#....", "#####"],
	"D": ["####.", "#...#", "#...#", "#...#", "####."],
	"I": ["###", ".#.", ".#.", ".#.", "###"],
	"N": ["#...#", "##..#", "#.#.#", "#..##", "#...#"],
	" ": ["..", "..", "..", "..", ".."],
}


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://art"))
	_icon().save_png("res://art/icon.png")
	_splash().save_png("res://art/splash.png")
	print("wrote art/icon.png and art/splash.png")
	quit()


## An ice floe split by a blue and an orange wall half, a penguin huddled below and one
## sliding above.
func _icon() -> Image:
	var size := 128
	var image := Image.create_empty(size, size, false, Image.FORMAT_RGBA8)
	image.fill(Palette.c("background"))
	var rim := Palette.c("filled_rim")
	image.fill_rect(Rect2i(12, 12, 104, 104), rim)
	image.fill_rect(Rect2i(20, 20, 88, 88), Palette.c("open"))
	image.fill_rect(Rect2i(20, 60, 44, 8), Palette.c("half_a"))
	image.fill_rect(Rect2i(64, 60, 44, 8), Palette.c("half_b"))
	image.fill_rect(Rect2i(20, 68, 88, 40), Palette.c("pen_locked"))
	image.fill_rect(Rect2i(20, 104, 88, 4), Palette.c("good"))
	_sprite(image, "penguin", Rect2i(50, 70, 28, 34))
	_sprite(image, "penguin", Rect2i(34, 22, 28, 34))
	return image


## Draws one of the game's sprites into `area` of the image.
func _sprite(image: Image, art: String, area: Rect2i) -> void:
	var sprite := Sprites.texture(art).get_image()
	sprite.clear_mipmaps()
	sprite.resize(area.size.x, area.size.y, Image.INTERPOLATE_LANCZOS)
	sprite.convert(Image.FORMAT_RGBA8)
	image.blend_rect(sprite, Rect2i(Vector2i.ZERO, area.size), area.position)


func _splash() -> Image:
	var cell := 16
	var text := "ICED IN"
	var columns := 0
	for ch in text:
		columns += LETTERS[ch][0].length() + 1
	columns -= 1
	var pad := 24
	var image := Image.create_empty(columns * cell + pad * 2, 5 * cell + pad * 2, false, Image.FORMAT_RGBA8)
	image.fill(Palette.c("background"))
	var column := 0
	for ch in text:
		var rows: Array = LETTERS[ch]
		for r in rows.size():
			for c in rows[r].length():
				if rows[r][c] == "#":
					var x: int = column + c
					var color := Color("7fc3ea").lerp(Color.WHITE, float(x) / columns)
					image.fill_rect(Rect2i(pad + x * cell + 1, pad + r * cell + 1, cell - 2, cell - 2), color)
		column += rows[0].length() + 1
	# A box around "IN", in the beak's orange, as on the title screen.
	var box := Rect2i(pad + (columns - 9) * cell - 6, pad - 6, 9 * cell + 12, 5 * cell + 12)
	var orange := Palette.c("xp")
	image.fill_rect(Rect2i(box.position, Vector2i(box.size.x, 2)), orange)
	image.fill_rect(Rect2i(box.position + Vector2i(0, box.size.y - 2), Vector2i(box.size.x, 2)), orange)
	image.fill_rect(Rect2i(box.position, Vector2i(2, box.size.y)), orange)
	image.fill_rect(Rect2i(box.position + Vector2i(box.size.x - 2, 0), Vector2i(2, box.size.y)), orange)
	return image
