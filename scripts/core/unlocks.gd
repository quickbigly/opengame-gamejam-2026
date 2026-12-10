class_name Unlocks
extends RefCounted
## The unlock tree: what field notes buy. Three branches, each bought in order: upgrades join the
## offer pool, creatures join Endless's mix of special creatures, and floes join the shapes the
## hard route and Endless draw from. The twelve stages before Endless always play their own floes
## and creatures, whatever is unlocked.
##
## A new player starts with STARTING_UPGRADES (the game's first twenty), STARTING_KINDS and
## STARTING_SHAPES. Only standard runs use the tree: a Daily floe, a seed and a Zen run always
## have everything, so a seed plays the same for everyone.
##
## Field notes: one per stage cleared and per stage goal met, and WIN_NOTES more for a win
## (Progress.notes_for). Every node costs TOTAL_COST between them: about five runs for a
## player who reaches stage 7 or 8 (docs/balance-progress.md).

const WIN_NOTES := 3

const STARTING_UPGRADES: Array[String] = ["quick_build", "last_stretch", "twin_crews", "hardened_tip",
	"crossbeam", "thick_air", "shrink", "stun", "loose_fit", "snug_reward", "auto_lock", "greed", "study",
	"chain", "reroll", "spare", "second_wind", "close_call", "freeze", "repel"]
const STARTING_KINDS: Array[int] = [Ball.Kind.SWIFT, Ball.Kind.BIG, Ball.Kind.SPLITTER, Ball.Kind.DRIFTER]
const STARTING_SHAPES: Array[String] = [FloeShape.OPEN, FloeShape.CORNERS, FloeShape.ISLE, FloeShape.BAY]

const BRANCHES: Array[String] = ["upgrades", "creatures", "floes"]
const BRANCH_NAMES := {"upgrades": "Upgrades", "creatures": "Creatures", "floes": "Floes"}

## Each node: its id, branch, name, cost in field notes, and what it adds ("upgrades" ids,
## "kinds" Ball.Kind values or "shapes" FloeShape ids). A branch's nodes are bought in this order.
const NODES: Array[Dictionary] = [
	{"id": "old_tricks", "branch": "upgrades", "name": "Old tricks", "cost": 2,
		"upgrades": ["long_handles", "overflow", "insurance", "streak"]},
	{"id": "new_actives", "branch": "upgrades", "name": "New actives", "cost": 3,
		"upgrades": ["whistle", "blizzard", "net", "ice_block"]},
	{"id": "field_craft", "branch": "upgrades", "name": "Field craft", "cost": 4,
		"upgrades": ["slow_tip", "reinforced", "drowsy", "huddle_instinct", "igloo", "crowd_warmth"]},
	{"id": "big_plays", "branch": "upgrades", "name": "Big plays", "cost": 5,
		"upgrades": ["domino", "close_shave", "survey", "fish_scent", "bounty", "swap"]},
	{"id": "hard_bargains", "branch": "upgrades", "name": "Hard bargains", "cost": 6,
		"upgrades": ["blizzard_contract", "heavy_shovels", "snowblower", "rewind"]},
	{"id": "legends", "branch": "upgrades", "name": "Legends", "cost": 8,
		"upgrades": ["two_slots", "diagonal_walls"]},
	{"id": "cousins", "branch": "creatures", "name": "Penguin cousins", "cost": 2,
		"kinds": [Ball.Kind.SKATER, Ball.Kind.SHY]},
	{"id": "little_ones", "branch": "creatures", "name": "Little ones", "cost": 3,
		"kinds": [Ball.Kind.CHICK, Ball.Kind.HOPPER]},
	{"id": "big_company", "branch": "creatures", "name": "Big company", "cost": 4,
		"kinds": [Ball.Kind.EMPEROR, Ball.Kind.SEAL]},
	{"id": "broken_floes", "branch": "floes", "name": "Broken floes", "cost": 2,
		"shapes": [FloeShape.RAGGED, FloeShape.TWIN, FloeShape.NARROWS]},
	{"id": "round_floes", "branch": "floes", "name": "Round floes", "cost": 3,
		"shapes": [FloeShape.ROUND, FloeShape.CRESCENT, FloeShape.CROSS]},
	{"id": "far_floes", "branch": "floes", "name": "Far floes", "cost": 4,
		"shapes": [FloeShape.BERG, FloeShape.DIAMOND, FloeShape.SERACS]},
]


static func find(id: String) -> Dictionary:
	for node in NODES:
		if node["id"] == id:
			return node
	return {}


static func all_ids() -> Array[String]:
	var result: Array[String] = []
	for node in NODES:
		result.append(node["id"])
	return result


static func total_cost() -> int:
	var total := 0
	for node in NODES:
		total += int(node["cost"])
	return total


static func branch_nodes(branch: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for node in NODES:
		if node["branch"] == branch:
			result.append(node)
	return result


## The branch's next node to buy, or {} once it's all bought.
static func next_in(branch: String, unlocked: Array) -> Dictionary:
	for node in branch_nodes(branch):
		if not unlocked.has(node["id"]):
			return node
	return {}


## Whether a node is the next in its branch (so it can be bought, given the notes).
static func is_next(id: String, unlocked: Array) -> bool:
	var node := find(id)
	return not node.is_empty() and next_in(node["branch"], unlocked).get("id", "") == id


## Upgrade ids still locked out of the offer pool.
static func locked_upgrades(unlocked: Array) -> Array[String]:
	var result: Array[String] = []
	for node in NODES:
		if not unlocked.has(node["id"]):
			for id in node.get("upgrades", []):
				result.append(id)
	return result


## Ball.Kind values still kept out of Endless's mix.
static func locked_kinds(unlocked: Array) -> Array[int]:
	var result: Array[int] = []
	for node in NODES:
		if not unlocked.has(node["id"]):
			for kind in node.get("kinds", []):
				result.append(kind)
	return result


## Floe shapes still kept out of the hard route and Endless.
static func locked_shapes(unlocked: Array) -> Array[String]:
	var result: Array[String] = []
	for node in NODES:
		if not unlocked.has(node["id"]):
			for shape in node.get("shapes", []):
				result.append(shape)
	return result


## What a node adds, as words: "Long Handles, Overflow, …", "Speed skater, Shy penguin".
static func describe(node: Dictionary) -> String:
	var names: Array[String] = []
	for id in node.get("upgrades", []):
		names.append(Upgrades.find(id)["name"])
	for kind in node.get("kinds", []):
		names.append(Ball.KIND_LABELS[kind])
	for shape in node.get("shapes", []):
		names.append(FloeShape.label(shape))
	return ", ".join(names)
