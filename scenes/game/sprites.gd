class_name Sprites
extends RefCounted
## The game's creature, crew and interface art, drawn as SVG and rasterised once at startup
## (Godot's SVG module ships in the web templates, so no image files are needed). Each sprite
## faces right; the board flips it to face the way it's moving. Designs match the penguin
## mockup: penguin (Basic), puffin (Swift), walrus (Big), snowball (Splitter), tuber (Drifter);
## Phase 2 adds the skater (scarf and blades), shy penguin (bobble hat), chick, mated penguin (a
## bow), rockhopper (crest), egg, emperor (crown), elephant seal and krill; Phase 3 the Old Bull
## (a scarred grey walrus with tusks to the ice).
## On the board the animals are 3D models (Creature); their sprites here are the HUD's icons.

## Rasterising scale: SVG units to texture pixels. High enough to stay sharp when zoomed in.
const SCALE := 4.0

## name: [svg body, viewBox width, viewBox height]
const ART := {
	"penguin": [
		'<ellipse cx="20" cy="29" rx="13" ry="15.5" fill="#1f2a3c"/><path d="M9 24Q2 32 7 39Q11 32 12.5 27Z" fill="#131b28"/><ellipse cx="22.5" cy="31.5" rx="8.5" ry="11.5" fill="#fbfdff"/><circle cx="20" cy="13" r="9" fill="#1f2a3c"/><ellipse cx="23.5" cy="14" rx="5" ry="5.5" fill="#fbfdff"/><ellipse cx="17" cy="21" rx="3.2" ry="2" fill="#ffd25a"/><circle cx="24.8" cy="12.8" r="1.7" fill="#1f2a3c"/><path d="M27.5 14.5L35 16.8L27.5 19Z" fill="#f5a524"/><ellipse cx="16" cy="45" rx="4.2" ry="2" fill="#f5a524"/><ellipse cx="25.5" cy="45" rx="4.2" ry="2" fill="#f5a524"/>',
		40, 48],
	"puffin": [
		'<ellipse cx="20" cy="30" rx="11" ry="13.5" fill="#1f2a3c"/><path d="M10 26Q4 33 8 39Q11 33 12.5 28Z" fill="#131b28"/><ellipse cx="22" cy="33" rx="7" ry="9.5" fill="#fbfdff"/><circle cx="21" cy="14" r="9" fill="#1f2a3c"/><ellipse cx="23" cy="14.5" rx="6.5" ry="6.5" fill="#eef1f4"/><circle cx="24.5" cy="13" r="1.7" fill="#1f2a3c"/><path d="M28.5 9.5L38 15L28.5 20.5Z" fill="#e8562a"/><path d="M28.5 12L32.5 14.3L32.5 15.7L28.5 18Z" fill="#f5b324"/><ellipse cx="16.5" cy="44.5" rx="4" ry="2" fill="#f07a2a"/><ellipse cx="25" cy="44.5" rx="4" ry="2" fill="#f07a2a"/>',
		40, 48],
	"walrus": [
		'<ellipse cx="36" cy="42" rx="31" ry="20" fill="#86593f"/><ellipse cx="38" cy="49" rx="22" ry="11" fill="#a0715a"/><ellipse cx="54" cy="24" rx="17" ry="15" fill="#976750"/><ellipse cx="22" cy="60" rx="11" ry="4.5" fill="#6b4532"/><ellipse cx="56" cy="61" rx="11" ry="4.5" fill="#6b4532"/><path d="M48 35L47 52L51.5 36Z" fill="#fffaf0"/><path d="M61 35L62 52L57.5 36Z" fill="#fffaf0"/><circle cx="50" cy="31" r="7" fill="#d4a382"/><circle cx="59" cy="31" r="7" fill="#d4a382"/><ellipse cx="54.5" cy="25.5" rx="3.8" ry="2.4" fill="#3f281f"/><circle cx="47" cy="17.5" r="1.9" fill="#2a1b15"/><circle cx="61" cy="17.5" r="1.9" fill="#2a1b15"/>',
		80, 66],
	"bull": [
		'<ellipse cx="36" cy="42" rx="31" ry="20" fill="#6e5546"/><ellipse cx="38" cy="49" rx="22" ry="11" fill="#8a7363"/><path d="M14 26Q24 18 34 24Q28 28 20 30Z" fill="#5e4639"/><ellipse cx="54" cy="24" rx="17" ry="15" fill="#7d6252"/><ellipse cx="22" cy="60" rx="11" ry="4.5" fill="#4f3a2e"/><ellipse cx="56" cy="61" rx="11" ry="4.5" fill="#4f3a2e"/><path d="M47 35L45 64L51.5 36Z" fill="#fff4dc"/><path d="M62 35L64 64L57.5 36Z" fill="#fff4dc"/><circle cx="50" cy="31" r="7" fill="#b9a191"/><circle cx="59" cy="31" r="7" fill="#b9a191"/><ellipse cx="54.5" cy="25.5" rx="3.8" ry="2.4" fill="#2e1d16"/><circle cx="47" cy="17.5" r="1.9" fill="#1d120d"/><circle cx="61" cy="17.5" r="1.9" fill="#1d120d"/><path d="M55 9L63 15" stroke="#d9b8a2" stroke-width="2" stroke-linecap="round"/>',
		80, 66],
	"snowball": [
		'<circle cx="14" cy="14" r="7.5" fill="#1f2a3c"/><ellipse cx="16" cy="14.5" rx="4" ry="4.5" fill="#fbfdff"/><circle cx="17" cy="13.5" r="1.3" fill="#1f2a3c"/><path d="M19.5 15L24 16.5L19.5 18Z" fill="#f5a524"/><circle cx="34" cy="12" r="7.5" fill="#1f2a3c"/><ellipse cx="32" cy="12.5" rx="4" ry="4.5" fill="#fbfdff"/><circle cx="31" cy="11.5" r="1.3" fill="#1f2a3c"/><path d="M28.5 13L24 14.5L28.5 16Z" fill="#f5a524"/><circle cx="24" cy="29" r="18" fill="#f7fbfe" stroke="#7fa6c2" stroke-width="1.5"/><path d="M10 37a18 18 0 0 0 28 0" fill="none" stroke="#d6e6f0" stroke-width="4" stroke-linecap="round"/><polyline points="7,30 13,27 18,32 24,27 30,32 35,27 41,30" fill="none" stroke="#2f6f9e" stroke-width="3" stroke-linejoin="round" stroke-linecap="round"/>',
		48, 48],
	"tuber": [
		'<path d="M4 36A20 8 0 0 1 44 36" fill="none" stroke="#e5484d" stroke-width="7"/><path d="M4 36A20 8 0 0 1 44 36" fill="none" stroke="#ffffff" stroke-width="7" stroke-dasharray="6 9"/><ellipse cx="24" cy="27" rx="10" ry="11" fill="#1f2a3c"/><ellipse cx="25.5" cy="29" rx="6" ry="8" fill="#fbfdff"/><circle cx="24" cy="13" r="8" fill="#1f2a3c"/><ellipse cx="27" cy="14" rx="4.5" ry="5" fill="#fbfdff"/><circle cx="28" cy="12.8" r="1.5" fill="#1f2a3c"/><path d="M30.5 14.5L37 16.5L30.5 18.5Z" fill="#f5a524"/><path d="M14.5 24Q9 28 8 33" stroke="#131b28" stroke-width="3.5" fill="none" stroke-linecap="round"/><path d="M33.5 24Q39 28 40 33" stroke="#131b28" stroke-width="3.5" fill="none" stroke-linecap="round"/><path d="M4 36A20 8 0 0 0 44 36" fill="none" stroke="#e5484d" stroke-width="7"/><path d="M4 36A20 8 0 0 0 44 36" fill="none" stroke="#ffffff" stroke-width="7" stroke-dasharray="6 9"/>',
		48, 46],
	"skater": [
		'<ellipse cx="20" cy="29" rx="13" ry="15.5" fill="#1f2a3c"/><path d="M9 24Q2 32 7 39Q11 32 12.5 27Z" fill="#131b28"/><ellipse cx="22.5" cy="31.5" rx="8.5" ry="11.5" fill="#fbfdff"/><circle cx="20" cy="13" r="9" fill="#1f2a3c"/><ellipse cx="23.5" cy="14" rx="5" ry="5.5" fill="#fbfdff"/><ellipse cx="17" cy="21" rx="3.2" ry="2" fill="#ffd25a"/><circle cx="24.8" cy="12.8" r="1.7" fill="#1f2a3c"/><path d="M27.5 14.5L35 16.8L27.5 19Z" fill="#f5a524"/><ellipse cx="16" cy="45" rx="4.2" ry="2" fill="#f5a524"/><ellipse cx="25.5" cy="45" rx="4.2" ry="2" fill="#f5a524"/><path d="M11 20Q20 25 29 20L29 23Q20 28 11 23Z" fill="#e5484d"/><path d="M12 22L7 30L10.5 31L14 23Z" fill="#e5484d"/><rect x="9" y="46.4" width="23" height="1.6" rx=".8" fill="#9fb3c4"/>',
		40, 48],
	"shy": [
		'<ellipse cx="20" cy="29" rx="13" ry="15.5" fill="#1f2a3c"/><path d="M9 24Q2 32 7 39Q11 32 12.5 27Z" fill="#131b28"/><ellipse cx="22.5" cy="31.5" rx="8.5" ry="11.5" fill="#fbfdff"/><circle cx="20" cy="13" r="9" fill="#1f2a3c"/><ellipse cx="23.5" cy="14" rx="5" ry="5.5" fill="#fbfdff"/><ellipse cx="17" cy="21" rx="3.2" ry="2" fill="#ffd25a"/><circle cx="24.8" cy="12.8" r="1.7" fill="#1f2a3c"/><path d="M27.5 14.5L35 16.8L27.5 19Z" fill="#f5a524"/><ellipse cx="16" cy="45" rx="4.2" ry="2" fill="#f5a524"/><ellipse cx="25.5" cy="45" rx="4.2" ry="2" fill="#f5a524"/><path d="M11 10Q20 -1 29 10Z" fill="#3fa7a0"/><rect x="10.5" y="8.5" width="19" height="3" rx="1.5" fill="#2c7f79"/><circle cx="20" cy="2.6" r="2.6" fill="#fbfdff"/><ellipse cx="27" cy="18" rx="2" ry="1.1" fill="#ff8fa3"/>',
		40, 48],
	"pair": [
		'<ellipse cx="20" cy="29" rx="13" ry="15.5" fill="#1f2a3c"/><path d="M9 24Q2 32 7 39Q11 32 12.5 27Z" fill="#131b28"/><ellipse cx="22.5" cy="31.5" rx="8.5" ry="11.5" fill="#fbfdff"/><circle cx="20" cy="13" r="9" fill="#1f2a3c"/><ellipse cx="23.5" cy="14" rx="5" ry="5.5" fill="#fbfdff"/><ellipse cx="17" cy="21" rx="3.2" ry="2" fill="#ffd25a"/><circle cx="24.8" cy="12.8" r="1.7" fill="#1f2a3c"/><path d="M27.5 14.5L35 16.8L27.5 19Z" fill="#f5a524"/><ellipse cx="16" cy="45" rx="4.2" ry="2" fill="#f5a524"/><ellipse cx="25.5" cy="45" rx="4.2" ry="2" fill="#f5a524"/><path d="M20 4.5L13 1L13 8Z" fill="#e5487f"/><path d="M20 4.5L27 1L27 8Z" fill="#e5487f"/><circle cx="20" cy="4.5" r="2" fill="#c2306a"/>',
		40, 48],
	"rockhopper": [
		'<ellipse cx="20" cy="29" rx="12" ry="14.5" fill="#1f2a3c"/><path d="M9 24Q2 32 7 39Q11 32 12.5 27Z" fill="#131b28"/><ellipse cx="22.5" cy="31.5" rx="8" ry="11" fill="#fbfdff"/><circle cx="20" cy="14" r="8.5" fill="#1f2a3c"/><path d="M23 10L9 3L14 8.5L6 8L14 12.5Z" fill="#ffd25a"/><circle cx="24.5" cy="13" r="1.8" fill="#e5484d"/><path d="M27.5 15L34 17L27.5 19Z" fill="#e8562a"/><ellipse cx="16" cy="45" rx="4" ry="2" fill="#f0a0b0"/><ellipse cx="25.5" cy="45" rx="4" ry="2" fill="#f0a0b0"/>',
		40, 48],
	"emperor": [
		'<g transform="translate(0 4)"><ellipse cx="20" cy="29" rx="13" ry="15.5" fill="#1f2a3c"/><path d="M9 24Q2 32 7 39Q11 32 12.5 27Z" fill="#131b28"/><ellipse cx="22.5" cy="31.5" rx="8.5" ry="11.5" fill="#fbfdff"/><circle cx="20" cy="13" r="9" fill="#1f2a3c"/><ellipse cx="23.5" cy="14" rx="5" ry="5.5" fill="#fbfdff"/><ellipse cx="17" cy="21" rx="3.2" ry="2" fill="#ffd25a"/><circle cx="24.8" cy="12.8" r="1.7" fill="#1f2a3c"/><path d="M27.5 14.5L35 16.8L27.5 19Z" fill="#f5a524"/><ellipse cx="16" cy="45" rx="4.2" ry="2" fill="#f5a524"/><ellipse cx="25.5" cy="45" rx="4.2" ry="2" fill="#f5a524"/><ellipse cx="14.5" cy="21" rx="4" ry="2.8" fill="#f5a524"/></g><path d="M13 8L13 2L16.5 5L20 0.5L23.5 5L27 2L27 8Z" fill="#ffd25a" stroke="#c98a12" stroke-width=".8"/>',
		40, 52],
	"chick": [
		'<ellipse cx="20" cy="31" rx="13" ry="13" fill="#a3acb6"/><ellipse cx="20" cy="31" rx="10" ry="10" fill="#b8c0c8"/><circle cx="21" cy="14" r="9" fill="#131b28"/><path d="M14 15Q21 26 28.5 15Q26 11 21 13Q16 11 14 15Z" fill="#fbfdff"/><circle cx="18" cy="15.5" r="1.4" fill="#131b28"/><circle cx="24.5" cy="15.5" r="1.4" fill="#131b28"/><path d="M29 15L33 16.5L29 18Z" fill="#131b28"/><ellipse cx="16" cy="44.5" rx="3.6" ry="1.8" fill="#5b636c"/><ellipse cx="25" cy="44.5" rx="3.6" ry="1.8" fill="#5b636c"/>',
		40, 48],
	"egg": [
		'<ellipse cx="24" cy="38" rx="21" ry="7" fill="#dfe9f2" stroke="#9fb6c8" stroke-width="1.5"/><ellipse cx="24" cy="23" rx="12" ry="16" fill="#f4ecd8" stroke="#c9b991" stroke-width="1.2"/><circle cx="20" cy="17" r="1.4" fill="#c9b991"/><circle cx="28" cy="25" r="1.1" fill="#c9b991"/><circle cx="22" cy="30" r="1" fill="#c9b991"/><path d="M6 37Q24 46 42 37" fill="none" stroke="#9fb6c8" stroke-width="2"/>',
		48, 46],
	"seal": [
		'<ellipse cx="34" cy="38" rx="30" ry="14" fill="#7d8791"/><ellipse cx="36" cy="44" rx="22" ry="7" fill="#a5adb5"/><ellipse cx="58" cy="28" rx="12" ry="11" fill="#8a949d"/><path d="M64 26Q76 28 72 40Q68 44 64 38Z" fill="#6a737c"/><circle cx="58" cy="24" r="1.8" fill="#131b28"/><ellipse cx="10" cy="48" rx="9" ry="3.5" fill="#5d666e"/><ellipse cx="44" cy="51" rx="8" ry="3" fill="#5d666e"/>',
		80, 56],
	"krill": [
		'<path d="M8 26Q10 12 24 11Q36 11 40 18L36 22Q30 20 24 21Q14 22 12 30Z" fill="#ff8a9a" stroke="#d9586d" stroke-width="1.2"/><path d="M18 14L17 22M24 12L24 21M30 12L30 20" stroke="#d9586d" stroke-width="1.2"/><circle cx="36" cy="15" r="1.6" fill="#131b28"/><path d="M40 16Q46 8 47 4M39 14Q43 6 42 2" fill="none" stroke="#d9586d" stroke-width="1"/><path d="M16 22L14 28M22 22L21 28M28 21L28 27" stroke="#d9586d" stroke-width="1"/>',
		48, 32],
	"crew": [
		'<path d="M22 6L25 30" stroke="#6b4a2f" stroke-width="2" stroke-linecap="round"/><path d="M21 29L29 29L27.5 36L22.5 36Z" fill="#9fb3c4"/><rect x="5" y="15" width="15" height="16" rx="5" fill="{c}"/><rect x="6" y="30" width="5" height="6" rx="1.5" fill="#2a2f3a"/><rect x="14" y="30" width="5" height="6" rx="1.5" fill="#2a2f3a"/><path d="M17 19L23 16" stroke="{c}" stroke-width="3.5" stroke-linecap="round"/><circle cx="12.5" cy="10" r="7" fill="{c}"/>{parka}<circle cx="13.5" cy="10.5" r="4.5" fill="#f1c9a2"/><circle cx="15" cy="10" r=".9" fill="#2a1b15"/>',
		30, 38],
	# The crew after a wall: cheering with the shovel held high on a capture, slumped over with it
	# dropped when a half breaks. Same figure and parka as "crew".
	"crew_cheer": [
		'<path d="M23.5 7L22 18" stroke="#6b4a2f" stroke-width="2" stroke-linecap="round"/><path d="M20 1L27.5 1L26.5 7L21 7Z" fill="#9fb3c4"/><rect x="5" y="15" width="15" height="16" rx="5" fill="{c}"/><rect x="6" y="30" width="5" height="6" rx="1.5" fill="#2a2f3a"/><rect x="14" y="30" width="5" height="6" rx="1.5" fill="#2a2f3a"/><path d="M7 19L3 8" stroke="{c}" stroke-width="3.5" stroke-linecap="round"/><path d="M18 19L22 12" stroke="{c}" stroke-width="3.5" stroke-linecap="round"/><circle cx="12.5" cy="10" r="7" fill="{c}"/>{parka}<circle cx="13.5" cy="10.5" r="4.5" fill="#f1c9a2"/><path d="M13.5 9.6q1.2-1.4 2.4 0" fill="none" stroke="#2a1b15" stroke-width=".9" stroke-linecap="round"/><path d="M13 12.6q1.6 1.4 3.2 0" fill="none" stroke="#2a1b15" stroke-width=".8" stroke-linecap="round"/>',
		30, 38],
	"crew_slump": [
		'<path d="M17 36L29 34.5" stroke="#6b4a2f" stroke-width="2" stroke-linecap="round"/><path d="M26 31.5L30 31L30 37L26.5 37Z" fill="#9fb3c4"/><g transform="rotate(24 12 36)"><rect x="5" y="15" width="15" height="16" rx="5" fill="{c}"/><rect x="6" y="30" width="5" height="6" rx="1.5" fill="#2a2f3a"/><rect x="14" y="30" width="5" height="6" rx="1.5" fill="#2a2f3a"/><path d="M17 19L19 27" stroke="{c}" stroke-width="3.5" stroke-linecap="round"/><circle cx="12.5" cy="10" r="7" fill="{c}"/>{parka}<circle cx="13.5" cy="10.5" r="4.5" fill="#f1c9a2"/><path d="M14 10.6h2" stroke="#2a1b15" stroke-width=".9" stroke-linecap="round"/></g>',
		30, 38],
	# Interface icons (UiStyle): a life, a life spent, a locked pen's padlock ({c}: its colour).
	"mitten": [
		'<path d="M6 20V11a5.5 5.5 0 0 1 11 0v3l1.8-2.2a1.8 1.8 0 0 1 2.8 2.2L17 20Z" fill="#e5484d"/><path d="M8.5 12.5a3 3 0 0 1 3-3" fill="none" stroke="#ff8a8e" stroke-width="1.4" stroke-linecap="round"/><rect x="5.5" y="19" width="12" height="3.5" rx="1" fill="#f3f6f9"/>',
		24, 24],
	"mitten_empty": [
		'<path d="M6 20V11a5.5 5.5 0 0 1 11 0v3l1.8-2.2a1.8 1.8 0 0 1 2.8 2.2L17 20Z" fill="none" stroke="#7fb0bb" stroke-opacity="0.7" stroke-width="1.4" stroke-linejoin="round"/><rect x="5.5" y="19" width="12" height="3.5" rx="1" fill="none" stroke="#7fb0bb" stroke-opacity="0.7" stroke-width="1.4"/>',
		24, 24],
	"lock": [
		'<path d="M8 11V8a4 4 0 0 1 8 0v3" fill="none" stroke="{c}" stroke-width="2.6" stroke-linecap="round"/><rect x="4.5" y="10.5" width="15" height="11" rx="2.5" fill="{c}" stroke="#082731" stroke-width="1.5"/><circle cx="12" cy="15.5" r="1.6" fill="#082731"/>',
		24, 24],
}

## The crews' parka from the wardrobe (Cosmetics): drawn over the crew's own colour, which never
## changes (it says which wall half the crew digs).
static var parka := "classic"
const PARKAS := {
	"classic": "",
	"striped": '<rect x="5" y="20" width="15" height="2.2" fill="#f3f6f9" fill-opacity=".85"/><rect x="5" y="25.5" width="15" height="2.2" fill="#f3f6f9" fill-opacity=".85"/>',
	"fur": '<circle cx="13.5" cy="10.5" r="5.4" fill="none" stroke="#f5edd9" stroke-width="2.4"/><rect x="5" y="27.5" width="15" height="3.5" rx="1.6" fill="#f5edd9"/>',
	"patchwork": '<rect x="6.5" y="17.5" width="6" height="5.5" rx="1" fill="#000" fill-opacity=".22"/><rect x="12.5" y="23.5" width="6" height="5.5" rx="1" fill="#fff" fill-opacity=".3"/><path d="M6.5 17.5h6v5.5h-6z M12.5 23.5h6v5.5h-6z" fill="none" stroke="#fff" stroke-opacity=".5" stroke-width=".6" stroke-dasharray="1 1"/>',
}

static var _cache := {}


## The named sprite as a mipmapped texture, rasterised on first use. `tint` fills the art's
## "{c}" placeholders (the crew's parka).
static func texture(art_name: String, tint := Color.WHITE) -> Texture2D:
	return _rasterise(art_name, tint, SCALE, true)


## The named sprite rasterised `height` pixels tall, for drawing at exactly that size in the
## interface (sharp without mipmaps).
static func icon(art_name: String, height: float, tint := Color.WHITE) -> Texture2D:
	return _rasterise(art_name, tint, height / float(ART[art_name][2]), false)


static func _rasterise(art_name: String, tint: Color, scale: float, mipmaps: bool) -> Texture2D:
	var key := "%s %s %.3f %s" % [art_name, tint.to_html(false), scale, parka if art_name.begins_with("crew") else ""]
	if _cache.has(key):
		return _cache[key]
	var art: Array = ART[art_name]
	var body: String = (art[0] as String).replace("{parka}", PARKAS.get(parka, "")).replace("{c}", "#" + tint.to_html(false))
	var svg := '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 %d %d" width="%d" height="%d">%s</svg>' % [art[1], art[2], art[1], art[2], body]
	var image := Image.new()
	var error := image.load_svg_from_string(svg, scale)
	if error != OK:
		push_error("Sprites: could not rasterise '%s' (error %d)" % [art_name, error])
		image = Image.create_empty(maxi(1, int(art[1] * scale)), maxi(1, int(art[2] * scale)), false, Image.FORMAT_RGBA8)
		image.fill(Color.MAGENTA)
	if mipmaps:
		image.generate_mipmaps()
	var result := ImageTexture.create_from_image(image)
	_cache[key] = result
	return result


## The art for a ball kind, and its drawn height as a multiple of the ball's radius. They're
## drawn larger than the ball so they read at the fitted zoom; the shadow shows the true size.
static func for_kind(kind: Ball.Kind) -> Array:
	match kind:
		Ball.Kind.SWIFT:
			return ["puffin", 4.6]
		Ball.Kind.BIG:
			return ["walrus", 3.0]
		Ball.Kind.SPLITTER:
			return ["snowball", 4.0]
		Ball.Kind.DRIFTER:
			return ["tuber", 4.4]
		Ball.Kind.SKATER:
			return ["skater", 4.6]
		Ball.Kind.SHY:
			return ["shy", 4.6]
		Ball.Kind.CHICK:
			return ["chick", 4.6]
		Ball.Kind.PAIR:
			return ["pair", 4.6]
		Ball.Kind.HOPPER:
			return ["rockhopper", 4.6]
		Ball.Kind.EGG:
			return ["egg", 3.2]
		Ball.Kind.EMPEROR:
			return ["emperor", 4.8]
		Ball.Kind.SEAL:
			return ["seal", 2.6]
		Ball.Kind.KRILL:
			return ["krill", 4.0]
		Ball.Kind.BULL:
			return ["bull", 3.0]
	return ["penguin", 4.6]
