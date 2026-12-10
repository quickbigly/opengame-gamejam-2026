class_name Bestiary
extends RefCounted
## Everything a player can meet on the ice, for the bestiary page: every creature (huddled count),
## every kind of terrain and hazard (stages met) and every boss (times beaten). An entry stays
## hidden until it's first met (Progress.meet_stage).
##
## Ids: "kind_<name>" (Ball.KIND_NAMES, lower case), "hazard_<key>" (a stage plan's key:
## StageTable.HAZARDS, and "pools", "igloos", "holes") and "boss_<id>" (StageTable.BOSSES).

## What each kind of terrain and hazard does: for its first stage's intro and the bestiary.
const HAZARD_TEXT := {
	"pools": "Meltwater pools: too slushy to start a wall on, but walls dig straight across them.",
	"igloos": "Igloos: solid snow. Walls stop against them, like the floe's edge.",
	"holes": "Breathing holes: a penguin that slides onto one pops up out of its twin, if the twin is in the same space.",
	"slick": "Slick ice (glinting streaks): creatures slide 30% faster across it.",
	"drift": "Snowdrifts (dimpled snow): creatures slow to 70% in them, and walls dig through 50% faster.",
	"fish": "Fish piles: capture one for bonus experience and an active charge.",
	"thin": "Thin ice (cracked): a wall across it crumbles 3 s after it sets, unless both its ends meet solid snow.",
	"wind": "Wind: it bends every creature's path the way it blows, and turns every 4 walls.",
	"berg": "A drifting berg: a block of ice that slides a cell a second and stops walls like snow.",
	"leopard": "A leopard seal circles under the ice. Bubbles and a \"!\" at a breathing hole: it surfaces there in 1.5 s and breaks any wall being dug nearby.",
	"cracks": "A fault line: every wall cracks it further. When it crosses the floe, the side with no creatures sinks.",
}
const HAZARD_NAMES := {
	"pools": "Meltwater", "igloos": "Igloos", "holes": "Breathing holes", "slick": "Slick ice",
	"drift": "Snowdrifts", "fish": "Fish piles", "thin": "Thin ice", "wind": "Wind",
	"berg": "Drifting berg", "leopard": "Leopard seal", "cracks": "Fault line",
}
const HAZARD_ORDER: Array[String] = ["pools", "igloos", "holes", "drift", "fish", "slick", "wind", "thin",
	"leopard", "berg", "cracks"]

## Creatures in the order a run meets them (the Old Bull is a boss entry).
const KIND_ORDER: Array[int] = [Ball.Kind.BASIC, Ball.Kind.EGG, Ball.Kind.CHICK, Ball.Kind.SWIFT,
	Ball.Kind.SHY, Ball.Kind.BIG, Ball.Kind.SKATER, Ball.Kind.PAIR, Ball.Kind.SPLITTER, Ball.Kind.HOPPER,
	Ball.Kind.EMPEROR, Ball.Kind.DRIFTER, Ball.Kind.SEAL, Ball.Kind.KRILL]
const BOSS_ORDER: Array[String] = ["bull", "leopard", "storm"]


static func kind_id(kind: int) -> String:
	return "kind_" + (Ball.KIND_NAMES[kind] as String).to_lower()


static func hazard_id(key: String) -> String:
	return "hazard_" + key


static func boss_id(boss: String) -> String:
	return "boss_" + boss


## Every entry in page order: {id, group ("creature", "hazard" or "boss"), name, text, and "kind"
## for a creature or the Old Bull}.
static func entries() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for kind in KIND_ORDER:
		result.append({"id": kind_id(kind), "group": "creature", "name": Ball.KIND_LABELS[kind],
			"text": Ball.KIND_TEXT[kind], "kind": kind})
	for key in HAZARD_ORDER:
		result.append({"id": hazard_id(key), "group": "hazard", "name": HAZARD_NAMES[key], "text": HAZARD_TEXT[key]})
	for boss in BOSS_ORDER:
		var entry := {"id": boss_id(boss), "group": "boss", "name": StageTable.BOSSES[boss]["name"],
			"text": "%s %s" % [StageTable.BOSSES[boss]["text"], StageTable.BOSSES[boss]["rule"]]}
		if boss == "bull":
			entry["kind"] = Ball.Kind.BULL
		result.append(entry)
	return result


## The entry ids a stage puts on the ice: its creatures (from the board as spawned), its terrain
## and hazards, and its boss. `plan` is the stage's plan; `pools` its meltwater pool count.
static func on_stage(plan: Dictionary, kinds: Array, pools: int) -> Array[String]:
	var result: Array[String] = []
	for kind in kinds:
		if kind == Ball.Kind.BULL:
			continue  # the boss entry
		var id := kind_id(kind)
		if not result.has(id):
			result.append(id)
	if pools > 0:
		result.append(hazard_id("pools"))
	for key in HAZARD_ORDER:
		if key != "pools" and plan.get(key, 0):
			result.append(hazard_id(key))
	if plan.get("boss", "") != "":
		result.append(boss_id(plan["boss"]))
	return result
