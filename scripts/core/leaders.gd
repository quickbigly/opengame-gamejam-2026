class_name Leaders
extends RefCounted
## Expedition leaders: who leads the run. The Crew is everyone's first and changes nothing; the
## other four each bring a perk and a quirk, and are unlocked by a milestone (Progress).
## Run.start_with_leader() gives the perk's starting upgrades; the rest are rules Run reads
## through has_leader(). A Daily floe is always led by the Crew, so everyone plays the same run.
##
## Measured on the balance bot like an upgrade (`dev -Balance --leader=id`): each should be a
## sidegrade, within a few points of the Crew's win rate (docs/balance-progress.md).

const CREW := "crew"
## Digger Mo's huddle limit and Quartermaster Bo's points.
const DIGGER_LIMIT := 0.92
const QUARTERMASTER_POINTS := 0.85
## Old Salt: each fish pile counts this many times at the trading post.
const ANGLER_FISH := 2
## Scout Wren: banishes on top of the run's own.
const SCOUT_BANISHES := 2
## Scout Wren travels light: cards on each pick (Run.OFFER_SIZE for everyone else).
const SCOUT_OFFER := 2

const ALL: Array[Dictionary] = [
	{"id": CREW, "name": "The Crew", "perk": "", "quirk": "", "unlock": "", "start": {}},
	{"id": "digger", "name": "Digger Mo", "unlock": "win", "start": {"quick_build": 2},
		"perk": "Starts with 2 Sharper Shovels.", "quirk": "Huddle limit −8%."},
	{"id": "angler", "name": "Old Salt", "unlock": "fish_25", "start": {"freeze": 1},
		"perk": "Starts with a Fish Bucket, and every fish pile counts twice at the trading post.",
		"quirk": "One fewer reroll on every pick."},
	{"id": "scout", "name": "Scout Wren", "unlock": "endless_3", "start": {"survey": 1, "long_handles": 1},
		"perk": "Starts with Survey and Long Handles, and 2 more banishes.", "quirk": "Picks from 2 cards, not 3."},
	{"id": "quartermaster", "name": "Quartermaster Bo", "unlock": "goals_15", "start": {"spare": 1},
		"perk": "Starts with Spare Mittens: one more mitten, and one more at most.", "quirk": "Points −15%."},
]


static func find(id: String) -> Dictionary:
	for leader in ALL:
		if leader["id"] == id:
			return leader
	return {}


static func ids() -> Array[String]:
	var result: Array[String] = []
	for leader in ALL:
		result.append(leader["id"])
	return result


## "Starts with 2 Sharper Shovels.  ·  Huddle limit −8%."
static func describe(id: String) -> String:
	var leader := find(id)
	if leader.is_empty() or leader["perk"] == "":
		return "No perk and no quirk."
	return "%s  ·  %s" % [leader["perk"], leader["quirk"]]
