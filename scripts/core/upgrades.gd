class_name Upgrades
extends RefCounted
## The upgrade catalogue and how offers are rolled. Effects are applied by Run.

enum Rarity { COMMON, RARE, EPIC }

const RARITY_NAMES := ["Common", "Rare", "Epic"]
const RARITY_WEIGHTS := [60, 30, 10]

## max: how many times it can be taken. Actives ("active": true) share one slot: picking one
## replaces the one held. "cost" is how many walls an active takes to recharge.
const ALL: Array[Dictionary] = [
	# Walls
	{"id": "quick_build", "name": "Sharper Shovels", "rarity": Rarity.COMMON, "max": 5,
		"text": "Crews dig 20% faster."},
	{"id": "last_stretch", "name": "Final Push", "rarity": Rarity.RARE, "max": 1,
		"text": "A crew within 5 cells of finishing its half finishes at once."},
	{"id": "twin_crews", "name": "Night Shift", "rarity": Rarity.EPIC, "max": 1,
		"text": "A second pair of crews joins: two walls at once, and every crew digs 50% faster."},
	{"id": "hardened_tip", "name": "Packed Snow", "rarity": Rarity.RARE, "max": 1,
		"text": "Your walls shrug off the first 2 penguin bumps each stage."},
	{"id": "crossbeam", "name": "Snow Cross", "rarity": Rarity.EPIC, "max": 1,
		"text": "Hold Shift as you click to dig a + wall: four crews at once, 30% faster."},
	# Balls
	{"id": "thick_air", "name": "Slush", "rarity": Rarity.COMMON, "max": 5,
		"text": "Penguins slide 8% slower."},
	{"id": "shrink", "name": "Molting Season", "rarity": Rarity.COMMON, "max": 5,
		"text": "Penguins are 10% smaller."},
	{"id": "stun", "name": "Cold Snap", "rarity": Rarity.RARE, "max": 1,
		"text": "Penguins freeze for 1 s whenever a wall finishes (unless another is still being dug)."},
	# Squeeze
	{"id": "loose_fit", "name": "Roomy Huddles", "rarity": Rarity.COMMON, "max": 5,
		"text": "Huddle limit +8%."},
	{"id": "snug_reward", "name": "Warm Huddle", "rarity": Rarity.RARE, "max": 3,
		"text": "Huddle bonus ×2: tighter is warmer."},
	{"id": "auto_lock", "name": "Close Enough", "rarity": Rarity.EPIC, "max": 1,
		"text": "A space up to 35% over its limit huddles anyway."},
	# Score and XP
	{"id": "greed", "name": "Fish Tax", "rarity": Rarity.COMMON, "max": 5,
		"text": "+15% points."},
	{"id": "study", "name": "Field Notes", "rarity": Rarity.COMMON, "max": 5,
		"text": "+20% XP."},
	{"id": "chain", "name": "Avalanche", "rarity": Rarity.RARE, "max": 1,
		"text": "Combo multiplier +1."},
	{"id": "reroll", "name": "Second Look", "rarity": Rarity.COMMON, "max": 3,
		"text": "+1 reroll on every upgrade pick."},
	# Survival
	{"id": "spare", "name": "Spare Mittens", "rarity": Rarity.COMMON, "max": 99,
		"text": "+1 mitten now, and stage clears top you up to 1 more."},
	{"id": "second_wind", "name": "Hot Cocoa", "rarity": Rarity.RARE, "max": 1,
		"text": "+1 more mitten each time you clear a stage."},
	{"id": "close_call", "name": "Thin Ice", "rarity": Rarity.RARE, "max": 1,
		"text": "The first mitten you'd lose each stage is spared."},
	# Actives
	{"id": "freeze", "name": "Fish Bucket", "rarity": Rarity.RARE, "max": 1, "active": true, "cost": 6,
		"text": "Active, Q: every penguin stops to eat for 3 s. Refills after 6 walls."},
	{"id": "repel", "name": "Foghorn", "rarity": Rarity.RARE, "max": 1, "active": true, "cost": 3,
		"text": "Active, Q: every penguin turns to slide away from the pointer. Refills after 3 walls."},
]


static func find(id: String) -> Dictionary:
	for upgrade in ALL:
		if upgrade["id"] == id:
			return upgrade
	return {}


static func is_active(id: String) -> bool:
	return find(id).get("active", false)


## The active held among the owned upgrades, or "".
static func held_active(owned: Dictionary) -> String:
	for id in owned:
		if owned[id] > 0 and is_active(id):
			return id
	return ""


## Upgrades that can still be taken, given {id: stacks} already owned.

static func available(owned: Dictionary) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for upgrade in ALL:
		if owned.get(upgrade["id"], 0) < upgrade["max"]:
			result.append(upgrade)
	return result


## Up to `count` distinct upgrade ids, weighted by rarity.
static func roll(rng: RandomNumberGenerator, owned: Dictionary, count: int) -> Array[String]:
	var pool := available(owned)
	var picked: Array[String] = []
	while picked.size() < count and not pool.is_empty():
		var total := 0
		for upgrade in pool:
			total += RARITY_WEIGHTS[upgrade["rarity"]]
		var roll_at := rng.randi_range(0, total - 1)
		for i in pool.size():
			roll_at -= RARITY_WEIGHTS[pool[i]["rarity"]]
			if roll_at < 0:
				picked.append(pool[i]["id"])
				pool.remove_at(i)
				break
	return picked
