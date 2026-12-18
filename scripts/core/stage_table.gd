class_name StageTable
extends RefCounted
## The run's stages: how many balls, which special kinds, how fast they go (× the base speed)
## how tight the pen limit is, the floe's shape (FloeShape) and how many meltwater pools it
## has (Grid: open ice no wall can start on), its igloos (solid 2 × 2 blocks) and its pairs of
## breathing holes (a penguin that slides onto one comes up out of the other).
## Past the last stage, Endless keeps adding balls and tightening the limit, and cycles through
## the shapes.
##
## "kinds" lists the special balls (Ball.Kind) among "balls"; the rest are Basic. Two PAIR
## entries are one mated pair; a KRILL entry is a whole swarm (Ball.KRILL_COUNT tiny ones).
##
## Phase 2 hazards (Grid and Board): "slick", "drift", "thin" and "fish" are patch counts, "berg"
## drifting bergs, "cracks" a fault line, "wind" a steady push, "leopard" a leopard seal under
## the breathing holes (a stage with one needs "holes").
##
## Phase 3: "mutators" lists MUTATORS ids, "boss" names one of BOSSES. Endless stages roll a
## mutator each from ENDLESS_MUTATORS_FROM, and every ENDLESS_BIOME_STAGES they move to the next
## biome (BIOMES): its look, music and hazard mix.
##
## Tiers: each difficulty (Run.DIFFICULTIES) is its own run of twelve stages, from its own table
## (TIERS): Relaxed's gentle one, Normal's (STAGES) and Expedition's hard one. Endless carries on
## from STAGES for every tier, with the tier's numbers on top.

const SWIFT := Ball.Kind.SWIFT
const BIG := Ball.Kind.BIG
const SPLITTER := Ball.Kind.SPLITTER
const DRIFTER := Ball.Kind.DRIFTER
const SKATER := Ball.Kind.SKATER
const SHY := Ball.Kind.SHY
const CHICK := Ball.Kind.CHICK
const PAIR := Ball.Kind.PAIR
const HOPPER := Ball.Kind.HOPPER
const EGG := Ball.Kind.EGG
const EMPEROR := Ball.Kind.EMPEROR
const SEAL := Ball.Kind.SEAL
const KRILL := Ball.Kind.KRILL
const BULL := Ball.Kind.BULL

const STAGES: Array[Dictionary] = [
	{"balls": 1, "limit": 0.20, "speed": 0.85, "kinds": [], "shape": FloeShape.OPEN, "pools": 0},
	{"balls": 2, "limit": 0.16, "speed": 0.9, "kinds": [EGG], "shape": FloeShape.OPEN, "pools": 0, "drift": 2},
	{"balls": 2, "limit": 0.12, "speed": 1.0, "kinds": [CHICK], "shape": FloeShape.CORNERS, "pools": 0, "igloos": 2, "fish": 2},
	{"balls": 5, "limit": 0.09, "speed": 1.1, "kinds": [BULL, SWIFT, CHICK], "shape": FloeShape.ISLE, "pools": 2, "slick": 2, "boss": "bull"},
	{"balls": 3, "limit": 0.10, "speed": 1.1, "kinds": [SWIFT, SHY], "shape": FloeShape.BAY, "pools": 0, "holes": 2, "fish": 1},
	{"balls": 4, "limit": 0.09, "speed": 1.15, "kinds": [BIG, SKATER], "shape": FloeShape.RAGGED, "pools": 3, "wind": true},
	{"balls": 4, "limit": 0.08, "speed": 1.2, "kinds": [SWIFT, BIG, PAIR, PAIR], "shape": FloeShape.NARROWS, "pools": 0, "igloos": 3, "thin": 3},
	{"balls": 6, "limit": 0.075, "speed": 1.3, "kinds": [SPLITTER, HOPPER, SWIFT], "shape": FloeShape.ROUND, "pools": 0, "holes": 4, "leopard": true, "boss": "leopard"},
	{"balls": 6, "limit": 0.085, "speed": 1.3, "kinds": [SWIFT, SPLITTER, EMPEROR], "shape": FloeShape.SERACS, "pools": 0, "igloos": 2, "berg": 1, "fish": 1},
	{"balls": 6, "limit": 0.08, "speed": 1.35, "kinds": [DRIFTER, SEAL], "shape": FloeShape.DIAMOND, "pools": 4, "cracks": true},
	{"balls": 7, "limit": 0.077, "speed": 1.4, "kinds": [BIG, DRIFTER, KRILL], "shape": FloeShape.CRESCENT, "pools": 3, "holes": 1, "slick": 2},
	{"balls": 8, "limit": 0.05, "speed": 1.5, "kinds": [SWIFT, BIG, SPLITTER, DRIFTER, HOPPER, SKATER], "shape": FloeShape.BERG, "pools": 4, "wind": true, "fish": 2, "drift": 2, "boss": "storm"},
]

## Tier 1 (Relaxed): a gentle twelve. One creature kind at a time, light hazards, and the Old
## Bull only at the end.
const RELAXED_STAGES: Array[Dictionary] = [
	{"balls": 1, "limit": 0.20, "speed": 0.8, "kinds": [], "shape": FloeShape.OPEN, "pools": 0},
	{"balls": 2, "limit": 0.18, "speed": 0.85, "kinds": [EGG], "shape": FloeShape.OPEN, "pools": 0},
	{"balls": 2, "limit": 0.16, "speed": 0.9, "kinds": [CHICK], "shape": FloeShape.CORNERS, "pools": 0, "igloos": 2},
	{"balls": 3, "limit": 0.14, "speed": 0.9, "kinds": [SWIFT], "shape": FloeShape.OPEN, "pools": 0, "drift": 2},
	{"balls": 3, "limit": 0.13, "speed": 0.95, "kinds": [BIG], "shape": FloeShape.BAY, "pools": 0, "fish": 2},
	{"balls": 3, "limit": 0.12, "speed": 1.0, "kinds": [SHY, CHICK], "shape": FloeShape.ISLE, "pools": 2},
	{"balls": 4, "limit": 0.11, "speed": 1.0, "kinds": [SWIFT, PAIR, PAIR], "shape": FloeShape.CORNERS, "pools": 0, "igloos": 2},
	{"balls": 4, "limit": 0.10, "speed": 1.05, "kinds": [BIG, SKATER], "shape": FloeShape.ROUND, "pools": 0, "slick": 2},
	{"balls": 4, "limit": 0.10, "speed": 1.05, "kinds": [SPLITTER], "shape": FloeShape.BAY, "pools": 0, "holes": 2, "fish": 1},
	{"balls": 5, "limit": 0.09, "speed": 1.1, "kinds": [DRIFTER, SWIFT], "shape": FloeShape.RAGGED, "pools": 2},
	{"balls": 5, "limit": 0.085, "speed": 1.1, "kinds": [EMPEROR, CHICK, CHICK], "shape": FloeShape.NARROWS, "pools": 0, "igloos": 2, "drift": 2},
	{"balls": 5, "limit": 0.08, "speed": 1.15, "kinds": [BULL, SWIFT, BIG], "shape": FloeShape.ISLE, "pools": 0, "boss": "bull"},
]

## Tier 3 (Expedition): the hard twelve. More creatures sooner, every hazard, and the three
## bosses on stages 4, 8 and 12.
const EXPEDITION_STAGES: Array[Dictionary] = [
	{"balls": 2, "limit": 0.15, "speed": 0.95, "kinds": [SWIFT], "shape": FloeShape.OPEN, "pools": 0, "drift": 2},
	{"balls": 3, "limit": 0.12, "speed": 1.05, "kinds": [SKATER], "shape": FloeShape.CORNERS, "pools": 0, "slick": 2},
	{"balls": 4, "limit": 0.10, "speed": 1.1, "kinds": [HOPPER, CHICK], "shape": FloeShape.ROUND, "pools": 2, "fish": 2},
	{"balls": 6, "limit": 0.08, "speed": 1.2, "kinds": [BULL, SWIFT, SKATER, CHICK], "shape": FloeShape.ISLE, "pools": 2, "slick": 2, "boss": "bull"},
	{"balls": 5, "limit": 0.08, "speed": 1.2, "kinds": [SEAL, SWIFT], "shape": FloeShape.NARROWS, "pools": 0, "igloos": 2, "thin": 3},
	{"balls": 5, "limit": 0.075, "speed": 1.25, "kinds": [SPLITTER, PAIR, PAIR], "shape": FloeShape.BAY, "pools": 0, "holes": 2, "wind": true},
	{"balls": 6, "limit": 0.07, "speed": 1.3, "kinds": [EMPEROR, DRIFTER, SHY], "shape": FloeShape.SERACS, "pools": 0, "berg": 1, "fish": 1},
	{"balls": 7, "limit": 0.06, "speed": 1.4, "kinds": [SPLITTER, HOPPER, SWIFT, SKATER], "shape": FloeShape.ROUND, "pools": 0, "holes": 4, "leopard": true, "boss": "leopard"},
	{"balls": 7, "limit": 0.08, "speed": 1.35, "kinds": [KRILL, BIG, SWIFT], "shape": FloeShape.CRESCENT, "pools": 3, "cracks": true},
	{"balls": 7, "limit": 0.072, "speed": 1.4, "kinds": [DRIFTER, SEAL, HOPPER], "shape": FloeShape.DIAMOND, "pools": 3, "wind": true, "slick": 2},
	{"balls": 8, "limit": 0.068, "speed": 1.45, "kinds": [BIG, KRILL, PAIR, PAIR], "shape": FloeShape.TWIN, "pools": 0, "holes": 2, "thin": 2, "drift": 2},
	{"balls": 9, "limit": 0.045, "speed": 1.55, "kinds": [SWIFT, BIG, SPLITTER, DRIFTER, HOPPER, SKATER, SEAL], "shape": FloeShape.BERG, "pools": 4, "wind": true, "fish": 2, "drift": 2, "boss": "storm"},
]

## Each tier's table, by difficulty key (Run.DIFFICULTIES).
const TIERS := {"relaxed": RELAXED_STAGES, "normal": STAGES, "expedition": EXPEDITION_STAGES}


## A tier's table: Normal's for an unknown one.
static func table(tier: String) -> Array[Dictionary]:
	return TIERS.get(tier, STAGES)


## The bosses: name, the win rule the intro gives, what they do and their own music (Audio).
const BOSSES := {
	"bull": {"name": "The Old Bull", "music": "boss_bull",
		"rule": "Huddle him with others if you like, but a huddle with him in it gets three penguins' room, however many join him.",
		"text": "A huge old walrus. He shoves a growing wall back a cell instead of breaking it, and rests twice as long."},
	"leopard": {"name": "The Leopard Seal", "music": "boss_leopard",
		"rule": "Huddle everyone, or seal every breathing hole to drive it off.",
		"text": "It hunts under a floe full of breathing holes and surfaces every 3 s, breaking any wall still digging within 4 cells."},
	"storm": {"name": "The Storm", "music": "boss_storm",
		"rule": "Huddle everyone before the storm takes the floe.",
		"text": "Every 3 walls the floe's outer ring flashes, then sinks: a wall still digging there breaks, and the room per penguin shrinks with the floe. It blows over after 3 rings."},
}

## Stage mutators: a name and what each does, for the intro and the route cards.
const MUTATORS := {
	"thaw": {"name": "Thaw", "text": "The meltwater pools spread a cell every 5 walls."},
	"blizzard": {"name": "Blizzard", "text": "Wind bends every creature's path, and turns every 4 walls."},
	"midnight": {"name": "Midnight", "text": "Dark: only the lantern at your pointer lights the floe."},
	"frenzy": {"name": "Feeding Frenzy", "text": "Creatures are 15% faster, and every point counts double."},
}
const MUTATOR_ORDER: Array[String] = ["thaw", "blizzard", "midnight", "frenzy"]
## Feeding Frenzy's creature speed and points.
const FRENZY_SPEED := 1.15
const FRENZY_POINTS := 2.0
## Endless stages roll a mutator each from this stage on.
const ENDLESS_MUTATORS_FROM := 14

## Endless biomes, in order, each lasting ENDLESS_BIOME_STAGES stages: a name, the music that plays
## (Audio), and the hazard mix it cycles through (one entry a stage, by the stage number). Pack ice
## is the Phase 2 Endless cycle, and the look of the run before Endless.
const ENDLESS_BIOME_STAGES := 6
const BIOME_ORDER: Array[String] = ["pack", "glacier", "aurora"]
const BIOMES := {
	"pack": {"name": "Pack ice", "music": "deep_floe", "hazards": [
		{"leopard": true, "cracks": true, "holes": 2}, {"slick": 2, "drift": 2}, {"wind": true, "fish": 2}, {"thin": 3, "berg": 1}]},
	"glacier": {"name": "Glacier front", "music": "last_mitten", "hazards": [
		{"cracks": true, "thin": 2}, {"berg": 2, "drift": 2}, {"wind": true, "thin": 3}, {"cracks": true, "berg": 1}]},
	"aurora": {"name": "Aurora field", "music": "aurora", "hazards": [
		{"leopard": true, "holes": 2, "fish": 2}, {"slick": 3}, {"leopard": true, "holes": 2, "wind": true}, {"slick": 2, "fish": 2}]},
}

## The weather a stage shows, scenery only (Sea): how much snow falls (a share of the most),
## whether it blows along the board's wind, and how thick the haze over the sea is (0 to 1). A
## plain stage has a light fall; wind (Blizzard, a windy floe) brings a heavy fall blown along it,
## and the Storm the heaviest; Midnight (fog) a thick haze and only a little snow; Thaw almost
## none. In order, so Thaw's melt beats a windy floe's snow and the fog's haze thins any fall.
const WEATHER_PLAIN := {"snow": 0.35, "windy": false, "haze": 0.0}
const WEATHER_WIND_SNOW := 0.8
const WEATHER_STORM_SNOW := 1.0
const WEATHER_FOG_SNOW := 0.2
const WEATHER_FOG_HAZE := 0.7
const WEATHER_THAW_SNOW := 0.08


static func weather(plan: Dictionary, mutators: Array) -> Dictionary:
	var found := WEATHER_PLAIN.duplicate()
	if plan.get("wind", false) or mutators.has("blizzard"):
		found["snow"] = WEATHER_WIND_SNOW
		found["windy"] = true
	if plan.get("boss", "") == "storm":
		found["snow"] = WEATHER_STORM_SNOW
	if plan.get("fog", false) or mutators.has("midnight"):
		found["snow"] = minf(found["snow"], WEATHER_FOG_SNOW)
		found["haze"] = WEATHER_FOG_HAZE
	if mutators.has("thaw"):
		found["snow"] = WEATHER_THAW_SNOW
	return found


## Every hazard key a stage can hold, for first_with and the intro.
const HAZARDS: Array[String] = ["slick", "drift", "fish", "thin", "wind", "berg", "leopard", "cracks"]

## Endless counts on from these, not from the Storm's own (tuned as a boss) numbers.
const ENDLESS_BASE := {"limit": 0.043, "speed": 1.45}
## Endless: each stage past the last tightens the limit by this factor, down to the floor.
const ENDLESS_SHRINK := 0.94
const ENDLESS_FLOOR := 0.025
const ENDLESS_MAX_BALLS := 10
const ENDLESS_SPEED_STEP := 0.02
const ENDLESS_MAX_SPEED := 1.6
## Endless: every other stage has meltwater, from 3 pools up to this many; the others have
## igloos, and every fourth breathing holes too.
const ENDLESS_MAX_POOLS := 5
const ENDLESS_MAX_IGLOOS := 4
const ENDLESS_KIND_CYCLE: Array[int] = [SWIFT, SKATER, BIG, SHY, SPLITTER, CHICK, DRIFTER, HOPPER, EMPEROR, SEAL]


## Stages in a run, before Endless.
static func count() -> int:
	return STAGES.size()


static func is_endless(number: int) -> bool:
	return number > STAGES.size()


## For `dev -Balance --stage=8:limit:0.06,balls:6`: stage number -> keys that replace the table's,
## to try a stage's tuning before setting it.
static var overrides := {}


## Stage numbers start at 1. Numbers past count() are Endless stages. With the run's seed (0 or
## more), an Endless stage from ENDLESS_MUTATORS_FROM rolls its mutator. `locks` (Unlocks, through
## Run) keeps "kinds" and "shapes" out of Endless's cycles; the stages before it never change.
## `tier` picks the table (TIERS) for the twelve stages before Endless.
static func stage(number: int, seed_value := -1, locks := {}, tier := "normal") -> Dictionary:
	if number <= STAGES.size():
		var rows := table(tier)
		if overrides.has(number):
			return rows[maxi(number, 1) - 1].merged(overrides[number], true)
		return rows[maxi(number, 1) - 1]
	var extra := number - STAGES.size()
	var last: Dictionary = STAGES[STAGES.size() - 1]
	var balls := mini(last["balls"] + (extra + 1) / 2, ENDLESS_MAX_BALLS)
	var kinds: Array = last["kinds"].duplicate()
	var cycle: Array = ENDLESS_KIND_CYCLE.filter(func(kind: int) -> bool: return not locks.get("kinds", []).has(kind))
	for i in extra / 2:
		kinds.append(cycle[i % cycle.size()])
	kinds.resize(mini(kinds.size(), balls))
	var shapes: Array = FloeShape.ALL.filter(func(shape: String) -> bool:
		return shape != FloeShape.OPEN and not locks.get("shapes", []).has(shape))
	var result := {
		"balls": balls,
		"limit": maxf(ENDLESS_BASE["limit"] * pow(ENDLESS_SHRINK, extra), ENDLESS_FLOOR),
		"speed": minf(ENDLESS_BASE["speed"] + ENDLESS_SPEED_STEP * extra, ENDLESS_MAX_SPEED),
		"kinds": kinds,
		# Every shape but the open floe, round and round.
		"shape": shapes[(extra - 1) % shapes.size()],
		"pools": mini(3 + extra / 4, ENDLESS_MAX_POOLS) if extra % 2 == 1 else 0,
		"igloos": mini(2 + extra / 8, ENDLESS_MAX_IGLOOS) if extra % 2 == 0 else 0,
		"holes": 0,
	}
	var mix: Array = BIOMES[biome(number)]["hazards"]
	result.merge(mix[extra % mix.size()], true)
	if seed_value >= 0 and number >= ENDLESS_MUTATORS_FROM:
		result["mutators"] = [roll_mutator(seed_value, number, result, "endless")]
	return result


## The Endless biome a stage is in ("pack", "glacier" or "aurora"), or "" before Endless.
static func biome(number: int) -> String:
	if not is_endless(number):
		return ""
	var extra := number - STAGES.size()
	return BIOME_ORDER[((extra - 1) / ENDLESS_BIOME_STAGES) % BIOME_ORDER.size()]


## The stage as a run plays it: its table row (for the tier), copied, with "route" 0. (The hard
## route of earlier builds is gone; "route" stays for replays and saves.)
static func variants(number: int, seed_value: int, locks := {}, tier := "normal") -> Array[Dictionary]:
	var main: Dictionary = stage(number, seed_value, locks, tier).duplicate(true)
	main["route"] = 0
	return [main]


## Whether a mutator suits a stage: Thaw needs meltwater, Blizzard a stage without wind, and none is
## rolled twice.
static func mutator_fits(id: String, plan: Dictionary) -> bool:
	if plan.get("mutators", []).has(id):
		return false
	match id:
		"thaw":
			return plan.get("pools", 0) > 0
		"blizzard":
			return not plan.get("wind", false)
		"midnight":
			return not plan.get("fog", false)
	return true


## A mutator that suits the stage, from the run's seed, the stage and what it's for ("endless",
## "endless").
static func roll_mutator(seed_value: int, number: int, plan: Dictionary, purpose: String) -> String:
	var fits: Array[String] = []
	for id in MUTATOR_ORDER:
		if mutator_fits(id, plan):
			fits.append(id)
	var picker := RandomNumberGenerator.new()
	picker.seed = hash([seed_value, number, purpose, "mutator"])
	return fits[picker.randi_range(0, fits.size() - 1)]


## Whether this stage is the first with meltwater pools.
static func first_pools(number: int) -> bool:
	return first_with(number, "pools")


## Whether this stage is the first with any of `key` ("pools", "igloos", "holes" or one of
## HAZARDS).
static func first_with(number: int, key: String) -> bool:
	if not stage(number).get(key, 0):
		return false
	for earlier in range(1, number):
		if stage(earlier).get(key, 0):
			return false
	return true


## The hazards that appear in this stage but in no earlier one.
static func new_hazards(number: int) -> Array[String]:
	var result: Array[String] = []
	for key in HAZARDS:
		if first_with(number, key):
			result.append(key)
	return result


## Kinds that appear in this stage but in no earlier one.
static func new_kinds(number: int) -> Array:
	var seen := {}
	for earlier in range(1, number):
		for kind in stage(earlier)["kinds"]:
			seen[kind] = true
	var result := []
	for kind in stage(number)["kinds"]:
		if not seen.has(kind) and not result.has(kind):
			result.append(kind)
	return result
