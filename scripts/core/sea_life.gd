class_name SeaLife
extends RefCounted
## The sea's wildlife timetable: when and where a whale breaches, where a pod of orcas swims past
## the floe, and when ice cracks somewhere far off. Scenery only (Sea shows it and plays its
## sounds); it's all worked out from the clock alone, so it never draws from a run's random
## numbers, and the same moment always shows the same sea.
##
## Places are in cells, as on the board: `size` is the floe's footprint (Sea.FLOE), and every spot
## is out in open water between NEAR and FAR cells off it.

## One breach at most every WHALE_PERIOD seconds, lasting WHALE_TIME; the whale is back under at
## u = 1, and its splash spreads until u = WHALE_DONE. It hits the water at u = WHALE_SPLASH.
const WHALE_PERIOD := 67.0
const WHALE_TIME := 3.2
const WHALE_DONE := 1.45
const WHALE_SPLASH := 0.6
## The whale's sound (Audio's "whale") rushes for this long before its splash.
const WHALE_SOUND_LEAD := 0.55
## How far the whale travels along its heading during a breach, in cells.
const WHALE_TRAVEL := 5.0
## A pod passes every ORCA_PERIOD seconds and is in sight for ORCA_TIME of them, swimming
## ORCA_SPEED cells a second along the floe's side; each fin surfaces and dives every ORCA_BREATH.
const ORCA_PERIOD := 43.0
const ORCA_TIME := 16.0
const ORCA_SPEED := 3.0
const ORCA_BREATH := 4.0
const ORCA_GAP := 1.8
## Ice cracks once in each CRACK_PERIOD, at a time of its own within it.
const CRACK_PERIOD := 29.0
const NEAR := 7.0
const FAR := 16.0


## The breach in progress at `now`, or {} for none: {u (0 to WHALE_DONE), at (cells, where it
## breaches), heading (unit), pass}. `salt` picks another spot for the same pass (Sea tries a few
## until one is clear of the pack ice).
static func whale(now: float, size: Vector2, salt := 0) -> Dictionary:
	var breach := whale_pass(floori(now / WHALE_PERIOD), size, salt)
	var u := (now - float(breach["start"])) / WHALE_TIME
	if u < 0.0 or u > WHALE_DONE:
		return {}
	breach["u"] = u
	return breach


## Breach number `index` (one each WHALE_PERIOD): {start (clock seconds), at, heading, pass}.
static func whale_pass(index: int, size: Vector2, salt := 0) -> Dictionary:
	var h := _hash(index, 11)
	var spot := _spot(_hash(index, 13 + salt * 101), size)
	return {"start": index * WHALE_PERIOD + _whale_offset(h), "at": spot[0],
		"heading": (spot[1] as Vector2).orthogonal() * (1.0 if h & 1 else -1.0), "pass": index}


static func _whale_offset(h: int) -> float:
	return float(h % 1000) / 1000.0 * (WHALE_PERIOD - WHALE_TIME * WHALE_DONE)


## The orca pod at `now`: [{at, heading, rise (0 under to 1 fully up)}], one per fin, or [] when
## none is in sight. The pod swims past a spot off the floe, along its side.
static func orcas(now: float, size: Vector2) -> Array[Dictionary]:
	var index := floori(now / ORCA_PERIOD)
	return pod_at(pod(index, size), now - index * ORCA_PERIOD)


## Pod number `index` (one each ORCA_PERIOD): {at (the spot it passes), heading, fins}.
static func pod(index: int, size: Vector2) -> Dictionary:
	var h := _hash(index, 29)
	var spot := _spot(h, size)
	return {"at": spot[0], "heading": (spot[1] as Vector2).orthogonal() * (1.0 if (h >> 3) & 1 else -1.0),
		"fins": 2 + (h >> 5) % 2}


## Where a pod's fins are `into` seconds into its pass ([] once it's out of sight).
static func pod_at(passing: Dictionary, into: float) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	if into < 0.0 or into > ORCA_TIME:
		return found
	var heading: Vector2 = passing["heading"]
	var lead: Vector2 = passing["at"] + heading * (into - ORCA_TIME * 0.5) * ORCA_SPEED
	# The pod fades in and out at the ends of its pass, so no fin pops up from nothing.
	var ends := smoothstep(0.0, 1.5, into) * (1.0 - smoothstep(ORCA_TIME - 1.5, ORCA_TIME, into))
	for j in int(passing["fins"]):
		var at := lead - heading * ORCA_GAP * j + heading.orthogonal() * (0.9 * j if j % 2 == 1 else -0.7 * j)
		var s := fposmod(into / ORCA_BREATH + j * 0.21, 1.0)
		var rise := smoothstep(0.0, 0.25, s) * (1.0 - smoothstep(0.7, 0.95, s)) * ends
		found.append({"at": at, "heading": heading, "rise": rise})
	return found


## The next sound due after the clock `after`: {time, name, pitch}. See sounds().
static func next_sound(after: float, whale_seen: bool) -> Dictionary:
	var span := CRACK_PERIOD
	while span < 4.0 * WHALE_PERIOD:
		var due := sounds(after, after + span, whale_seen)
		if not due.is_empty():
			return due[0]
		span *= 2.0
	return {"time": INF, "name": "", "pitch": 1.0}


## The sounds due in the clock span (from, to], in order: [{time, name, pitch}]. A far ice crack in each
## CRACK_PERIOD; the whale's sound before its splash, when `whale_seen` (it isn't, held still).
static func sounds(from: float, to: float, whale_seen: bool) -> Array[Dictionary]:
	var due: Array[Dictionary] = []
	if to <= from:
		return due
	for k in range(floori(from / CRACK_PERIOD), floori(to / CRACK_PERIOD) + 1):
		var h := _hash(k, 37)
		var at := (k + float(h % 1000) / 1000.0) * CRACK_PERIOD
		if at > from and at <= to:
			due.append({"time": at, "name": "ice_far", "pitch": 0.85 + float((h >> 10) % 100) / 400.0})
	if whale_seen:
		for k in range(floori(from / WHALE_PERIOD), floori(to / WHALE_PERIOD) + 1):
			var at := k * WHALE_PERIOD + _whale_offset(_hash(k, 11)) + WHALE_SPLASH * WHALE_TIME - WHALE_SOUND_LEAD
			if at > from and at <= to:
				due.append({"time": at, "name": "whale", "pitch": 1.0})
	due.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["time"] < b["time"])
	return due


## A spot out in the water from hash `h`: [at, out], where `out` is the unit direction from the
## floe's middle. It lies NEAR to FAR cells off the floe's footprint.
static func _spot(h: int, size: Vector2) -> Array:
	var out := Vector2.from_angle(float(h % 3600) / 3600.0 * TAU)
	var off := NEAR + float((h >> 12) % 1000) / 1000.0 * (FAR - NEAR)
	var half := size * 0.5
	# Where a line from the middle leaves the footprint, then `off` further on.
	var leave := minf(half.x / maxf(absf(out.x), 0.001), half.y / maxf(absf(out.y), 0.001))
	return [half + out * (leave + off), out]


static func _hash(index: int, salt: int) -> int:
	return absi(hash(index * 7919 + salt * 104729))
