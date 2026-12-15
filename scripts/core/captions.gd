class_name Captions
extends RefCounted
## Visual cues for sounds (Phase 7). Sound captions (a setting) put what a sound means into words
## at the bottom of the screen while it plays; edge cues point at a break or a huddle locking off
## the edge of a zoomed-in view, whatever the setting.
##
## A caption says what happened, not only what was heard ("Crack: a wall breaks"), so it reads on
## its own with the sound off. The interface's own clicks and the turn tick have none: what they
## mean is already on screen.

## Seconds a caption stays up after its sound last played, and the most shown at once (oldest go).
const LIFE := 2.4
const MOST := 3
## Seconds an edge cue shows, and how far inside the window's edge its marker sits, in pixels.
const EDGE_LIFE := 2.0
const EDGE_INSET := 34.0

## Each sound's caption ("" or missing: none). Voices are captioned from the creature's name.
const TEXT := {
	"wall_start": "Digging starts",
	"blocked": "Bump: you can't dig there",
	"snap": "Thump: a wall sets",
	"capture": "Whoomph: snow packs in",
	"break": "Crack: a wall breaks",
	"shield": "Thud: packed snow holds",
	"lock": "Chime: a huddle locks",
	"split": "Pop: a snowball splits",
	"freeze": "Fish bucket: everyone stops",
	"repel": "Foghorn: they scatter",
	"level_up": "Fanfare: level up",
	"clear": "Tune: stage clear",
	"game_over": "Low tune: out of mittens",
	"victory": "Fanfare: the colony is iced in",
	"near_miss": "Whoosh: a near miss",
	"combo": "Chime: combo",
	"whistle": "Whistle: they come to it",
	"blizzard": "Howling wind: blizzard",
	"goal": "Bell: goal met",
	"plop": "Plop: into a breathing hole",
	"leopard_warn": "Bubbles: the leopard seal is coming up",
	"leopard_surface": "Splash: the leopard seal surfaces",
	"crumble": "Crumbling ice",
	"fish": "Fish caught",
	"tether_snap": "Snap: a tether breaks",
	"wind": "Gust: the wind turns",
	"net": "Swish: a net",
	"ice_block": "Clunk: an ice block",
	"swap": "Whirr: swap",
	"rewind": "Rewind",
	"bull_push": "The Old Bull shoves",
	"storm_warn": "Thunder: the storm is coming",
	"storm_sink": "Rumble: the edge sinks",
	"ice_far": "Far-off ice cracks",
	"whale": "A whale breaches",
	"stinger": "Sting: the last huddle",
}
## The tension stem fading in: drums under the music while a creature is near a growing wall.
const TENSION := "Drums: a penguin is near your wall"


## What a sound means, in words, or "" for a sound with no caption.
static func text(sound_name: String) -> String:
	if sound_name.begins_with("voice_"):
		var kind := Ball.KIND_NAMES.find(sound_name.trim_prefix("voice_").capitalize())
		return "" if kind < 0 else "%s calls" % Ball.KIND_LABELS[kind]
	return TEXT.get(sound_name, "")


## Adds a caption to `shown` (each {text, t0, count}, oldest first) at time `now`: the same caption
## still up is refreshed and counted again, not repeated, and only the newest MOST stay.
static func add(shown: Array[Dictionary], caption: String, now: float) -> void:
	if caption == "":
		return
	for entry in shown:
		if entry["text"] == caption:
			entry["t0"] = now
			entry["count"] = int(entry["count"]) + 1
			shown.erase(entry)
			shown.append(entry)
			return
	shown.append({"text": caption, "t0": now, "count": 1})
	while shown.size() > MOST:
		shown.pop_front()


## The captions still up at `now`.
static func expire(shown: Array[Dictionary], now: float) -> Array[Dictionary]:
	return shown.filter(func(entry: Dictionary) -> bool: return now - float(entry["t0"]) < LIFE)


## How a caption reads: in brackets, with a count when it repeated ("[Chime: a huddle locks ×3]").
static func line(entry: Dictionary) -> String:
	var count := int(entry["count"])
	return "[%s%s]" % [entry["text"], "  ×%d" % count if count > 1 else ""]


## Where an edge cue's marker sits for a point `at` off `window` (both on the canvas), and which way
## it points: [marker, unit direction to the point]. Empty when the point is in view.
static func edge_marker(at: Vector2, window: Rect2) -> Array:
	var inside := window.grow(-EDGE_INSET)
	if window.has_point(at) or not inside.has_area():
		return []
	var centre := inside.get_center()
	var way := at - centre
	# Along the line from the window's centre to the point, as far as the inset box reaches.
	var reach := INF
	if absf(way.x) > 0.001:
		reach = minf(reach, (inside.size.x * 0.5) / absf(way.x))
	if absf(way.y) > 0.001:
		reach = minf(reach, (inside.size.y * 0.5) / absf(way.y))
	return [centre + way * minf(reach, 1.0), way.normalized()]
