class_name StageTable
extends RefCounted
## The run's stages: how many balls, which special kinds, how fast they go (× the base speed)
## how tight the pen limit is, the floe's shape (FloeShape) and how many meltwater pools it
## has (Grid: open ice no wall can start on).
## Past the last stage, Endless keeps adding balls and tightening the limit, and cycles through
## the shapes.
##
## "kinds" lists the special balls (Ball.Kind) among "balls"; the rest are Basic.

const SWIFT := Ball.Kind.SWIFT
const BIG := Ball.Kind.BIG
const SPLITTER := Ball.Kind.SPLITTER
const DRIFTER := Ball.Kind.DRIFTER

const STAGES: Array[Dictionary] = [
	{"balls": 1, "limit": 0.20, "speed": 0.85, "kinds": [], "shape": FloeShape.OPEN, "pools": 0},
	{"balls": 2, "limit": 0.16, "speed": 0.9, "kinds": [], "shape": FloeShape.OPEN, "pools": 0},
	{"balls": 2, "limit": 0.12, "speed": 1.0, "kinds": [], "shape": FloeShape.CORNERS, "pools": 0},
	{"balls": 3, "limit": 0.11, "speed": 1.05, "kinds": [SWIFT], "shape": FloeShape.ISLE, "pools": 2},
	{"balls": 3, "limit": 0.10, "speed": 1.1, "kinds": [SWIFT], "shape": FloeShape.BAY, "pools": 0},
	{"balls": 4, "limit": 0.09, "speed": 1.15, "kinds": [BIG], "shape": FloeShape.RAGGED, "pools": 3},
	{"balls": 4, "limit": 0.08, "speed": 1.2, "kinds": [SWIFT, BIG], "shape": FloeShape.NARROWS, "pools": 0},
	{"balls": 5, "limit": 0.07, "speed": 1.25, "kinds": [SPLITTER], "shape": FloeShape.TWIN, "pools": 3},
	{"balls": 6, "limit": 0.065, "speed": 1.3, "kinds": [SWIFT, SPLITTER], "shape": FloeShape.SERACS, "pools": 0},
	{"balls": 6, "limit": 0.06, "speed": 1.35, "kinds": [DRIFTER], "shape": FloeShape.DIAMOND, "pools": 4},
	{"balls": 7, "limit": 0.055, "speed": 1.4, "kinds": [BIG, DRIFTER], "shape": FloeShape.CRESCENT, "pools": 3},
	{"balls": 8, "limit": 0.05, "speed": 1.45, "kinds": [SWIFT, BIG, SPLITTER, DRIFTER], "shape": FloeShape.BERG, "pools": 4},
]

## Endless: each stage past the last tightens the limit by this factor, down to the floor.
const ENDLESS_SHRINK := 0.94
const ENDLESS_FLOOR := 0.025
const ENDLESS_MAX_BALLS := 10
const ENDLESS_SPEED_STEP := 0.02
const ENDLESS_MAX_SPEED := 1.6
## Endless: every other stage has meltwater, from 3 pools up to this many.
const ENDLESS_MAX_POOLS := 5
const ENDLESS_KIND_CYCLE: Array[int] = [SWIFT, BIG, SPLITTER, DRIFTER]


## Stages in a run, before Endless.
static func count() -> int:
	return STAGES.size()


static func is_endless(number: int) -> bool:
	return number > STAGES.size()


## Stage numbers start at 1. Numbers past count() are Endless stages.
static func stage(number: int) -> Dictionary:
	if number <= STAGES.size():
		return STAGES[maxi(number, 1) - 1]
	var extra := number - STAGES.size()
	var last: Dictionary = STAGES[STAGES.size() - 1]
	var balls := mini(last["balls"] + (extra + 1) / 2, ENDLESS_MAX_BALLS)
	var kinds: Array = last["kinds"].duplicate()
	for i in extra / 2:
		kinds.append(ENDLESS_KIND_CYCLE[i % ENDLESS_KIND_CYCLE.size()])
	kinds.resize(mini(kinds.size(), balls))
	return {
		"balls": balls,
		"limit": maxf(last["limit"] * pow(ENDLESS_SHRINK, extra), ENDLESS_FLOOR),
		"speed": minf(last["speed"] + ENDLESS_SPEED_STEP * extra, ENDLESS_MAX_SPEED),
		"kinds": kinds,
		# Every shape but the open floe, round and round.
		"shape": FloeShape.ALL[1 + (extra - 1) % (FloeShape.ALL.size() - 1)],
		"pools": mini(3 + extra / 4, ENDLESS_MAX_POOLS) if extra % 2 == 1 else 0,
	}


## Whether this stage is the first with meltwater pools.
static func first_pools(number: int) -> bool:
	if stage(number).get("pools", 0) == 0:
		return false
	for earlier in range(1, number):
		if stage(earlier).get("pools", 0) > 0:
			return false
	return true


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
