extends Node
## Autoload "Settings": the player's settings, from one schema. Each change is sanitised, saved
## to the [settings] section of the save (SaveFile) at once and applied live. Read once at boot,
## which also brings an older save up to date.

signal changed

const SECTION := "settings"

## One entry per setting, in the order the settings screen shows them. Volumes are 0 to 1; a
## number may set its own "min" and "step" (game speed). A choice lists its values in "options"
## and their names in "option_labels". "hidden" settings are remembered but never shown (the
## title's difficulty choice).
const SCHEMA: Array[Dictionary] = [
	{"key": "master_volume", "label": "Master", "default": 0.8},
	{"key": "music_volume", "label": "Music", "default": 0.5},
	{"key": "sfx_volume", "label": "Sound effects", "default": 0.8},
	# "all" rotates through every track in play; the others are Audio.PLAYLIST, in order.
	{"key": "music_track", "label": "Music track", "default": "all",
		"options": ["all", "waddle_parade", "aurora", "fishing_hole", "snowfall_waltz", "last_mitten"],
		"option_labels": ["Rotate all", "Waddle Parade", "Aurora", "Fishing Hole", "Snowfall Waltz", "Last Mitten"]},
	{"key": "game_speed", "label": "Game speed", "default": 1.0, "min": 0.6, "step": 0.1},
	{"key": "show_controls", "label": "Show controls", "default": true},
	{"key": "keyboard_cursor", "label": "Arrow keys aim", "default": false},
	{"key": "show_grid", "label": "Grid", "default": true},
	{"key": "reduced_motion", "label": "Reduced motion", "default": false},
	{"key": "colorblind", "label": "Colour-blind palette", "default": false},
	# Every creature outlined in ink, on a darker shadow, with its floor mark drawn bolder.
	{"key": "high_contrast", "label": "High-contrast creatures", "default": false},
	# Each sound that means something said in words at the bottom of the screen (Captions).
	{"key": "sound_captions", "label": "Sound captions", "default": false},
	{"key": "ui_scale", "label": "Text size", "default": "1.0", "options": ["1.0", "1.25", "1.5"],
		"option_labels": ["100%", "125%", "150%"]},
	# The title's difficulty: the ladder's rungs (expedition_1 to _5) show once Progress unlocks them.
	{"key": "difficulty", "label": "Difficulty", "default": "relaxed", "hidden": true,
		"options": ["relaxed", "normal", "expedition", "expedition_1", "expedition_2", "expedition_3", "expedition_4", "expedition_5"],
		"option_labels": ["Relaxed", "Normal", "Expedition", "Expedition +1", "Expedition +2", "Expedition +3", "Expedition +4", "Expedition +5"]},
]

var _values := {}
## False when the browser or OS refused to save; the settings screen says so.
var storage_ok := true


func _ready() -> void:
	reload()


## Reads every setting from the save (defaults for any missing) and applies them.
func reload() -> void:
	var config := SaveFile.open()
	var loaded := config.has_section(SECTION)
	for entry in SCHEMA:
		var key: String = entry["key"]
		var value: Variant = entry["default"]
		if loaded and config.has_section_key(SECTION, key):
			value = config.get_value(SECTION, key)
		elif key == "reduced_motion":
			value = _system_prefers_reduced_motion()
		elif key == "ui_scale" and small_screen():
			value = "1.5"  # a phone: the interface starts at its largest
		_values[key] = sanitize(key, value)
	apply()


func value(key: String) -> Variant:
	return _values.get(key, default_of(key))


func set_value(key: String, new_value: Variant) -> void:
	_values[key] = sanitize(key, new_value)
	_save()
	apply()
	changed.emit()


## A copy of every setting, for the test state.
func values() -> Dictionary:
	return _values.duplicate()


## A phone-sized touch screen (its short side under 600 CSS pixels), where the interface starts
## at 150%. Only the web build asks; the desktop build never is one.
static func small_screen() -> bool:
	if not OS.has_feature("web"):
		return false
	var short_side: Variant = JavaScriptBridge.eval("Math.min(screen.width, screen.height)", true)
	return DisplayServer.is_touchscreen_available() and (short_side is float or short_side is int) and float(short_side) < 600.0


func reduced_motion() -> bool:
	return value("reduced_motion")


## How much bigger the interface's text and HUD are drawn (Text size).
func ui_scale() -> float:
	return float(value("ui_scale"))


static func default_of(key: String) -> Variant:
	var entry := entry_of(key)
	return null if entry.is_empty() else entry["default"]


static func entry_of(key: String) -> Dictionary:
	for entry in SCHEMA:
		if entry["key"] == key:
			return entry
	return {}


## Coerces a saved or set value into the setting's type and range. Unknown keys give null.
static func sanitize(key: String, raw: Variant) -> Variant:
	var default: Variant = default_of(key)
	if default is bool:
		if raw is bool:
			return raw
		if raw is int or raw is float:
			return raw != 0
		return default
	if default is float:
		if raw is int or raw is float:
			var number := float(raw)
			var low: float = entry_of(key).get("min", 0.0)
			return default if is_nan(number) else clampf(number, low, 1.0)
		return default
	if default is String:
		return raw if raw is String and entry_of(key)["options"].has(raw) else default
	return default


func apply() -> void:
	Palette.colorblind = value("colorblind")
	_set_bus("Master", value("master_volume"))
	_set_bus("Music", value("music_volume"))
	_set_bus("SFX", value("sfx_volume"))


## A fixed trim on each bus, in dB, under the player's slider: heard in play, the effects were far
## too loud over the music and the music a little quiet (+3 dB was then a little too much).
const BUS_TRIM_DB := {"Music": 1.5, "SFX": -8.0}


func _set_bus(bus_name: String, level: float) -> void:
	var index := AudioServer.get_bus_index(bus_name)
	if index < 0:
		return
	AudioServer.set_bus_mute(index, level <= 0.001)
	AudioServer.set_bus_volume_db(index, linear_to_db(maxf(level, 0.001)) + BUS_TRIM_DB.get(bus_name, 0.0))


func _save() -> void:
	storage_ok = SaveFile.update(func(config: ConfigFile) -> void:
		for key in _values:
			config.set_value(SECTION, key, _values[key]))


static func _system_prefers_reduced_motion() -> bool:
	if not OS.has_feature("web"):
		return false
	var result: Variant = JavaScriptBridge.eval("window.matchMedia && window.matchMedia('(prefers-reduced-motion: reduce)').matches ? 1 : 0", true)
	# The web bridge hands a JS boolean back as a number, so compare as one (true == 1 is false).
	return (result is int or result is float) and result != 0
