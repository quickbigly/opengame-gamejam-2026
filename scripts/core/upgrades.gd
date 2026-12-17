class_name Upgrades
extends RefCounted
## The upgrade catalogue and how offers are rolled. Effects are applied by Run.
##
## The game is casual: one pick of three cards every Run.UPGRADE_EVERY stages, and every card is
## a plain passive (no actives, keys to hold, trade-offs or evolutions). Rarities: Common, Rare and
## Epic. (TRADE and LEGENDARY stay in the enum for the code that reads them, with no cards.) "pairs"
## lists upgrades a card works well with: a card says so when one is held.

enum Rarity { COMMON, RARE, EPIC, TRADE, LEGENDARY }

const RARITY_NAMES := ["Common", "Rare", "Epic", "Trade-off", "Legendary"]
const RARITY_WEIGHTS := [60, 30, 10, 12, 2]
## Legendary cards are offered from this stage on.
const LEGENDARY_STAGE := 6

## max: how many times it can be taken.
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
	{"id": "long_handles", "name": "Long Handles", "rarity": Rarity.COMMON, "max": 2,
		"text": "Each crew starts 2 cells already dug, short of any penguin in the way."},
	{"id": "slow_tip", "name": "Slow Tip", "rarity": Rarity.RARE, "max": 1,
		"text": "Creatures within 3 cells of a digging crew slide at a third of their speed."},
	{"id": "igloo", "name": "Igloo", "rarity": Rarity.RARE, "max": 1,
		"text": "Your first wall each stage can't be broken: creatures bounce off it."},
	# Balls
	{"id": "thick_air", "name": "Slush", "rarity": Rarity.COMMON, "max": 5,
		"text": "Penguins slide 8% slower."},
	{"id": "shrink", "name": "Molting Season", "rarity": Rarity.COMMON, "max": 5,
		"text": "Penguins are 10% smaller."},
	{"id": "stun", "name": "Cold Snap", "rarity": Rarity.RARE, "max": 1,
		"text": "Penguins freeze for 1 s whenever a wall finishes (unless another is still being dug)."},
	{"id": "drowsy", "name": "Drowsy", "rarity": Rarity.COMMON, "max": 1,
		"text": "Every creature stops for a rest now and then, as a walrus does."},
	# Squeeze
	{"id": "loose_fit", "name": "Roomy Huddles", "rarity": Rarity.COMMON, "max": 5,
		"text": "Huddle limit +8%."},
	{"id": "snug_reward", "name": "Warm Huddle", "rarity": Rarity.RARE, "max": 3,
		"text": "Huddle bonus ×2: tighter is warmer."},
	{"id": "auto_lock", "name": "Close Enough", "rarity": Rarity.EPIC, "max": 1,
		"text": "A space up to 35% over its limit huddles anyway."},
	# Score
	{"id": "greed", "name": "Fish Tax", "rarity": Rarity.COMMON, "max": 5,
		"text": "+15% points."},
	{"id": "chain", "name": "Avalanche", "rarity": Rarity.RARE, "max": 1,
		"text": "Combo multiplier +1."},
	# Survival
	{"id": "spare", "name": "Spare Mittens", "rarity": Rarity.COMMON, "max": 99,
		"text": "+1 mitten now, and stage clears top you up to 1 more."},
	{"id": "second_wind", "name": "Hot Cocoa", "rarity": Rarity.RARE, "max": 1,
		"text": "+1 more mitten each time you clear a stage."},
	{"id": "close_call", "name": "Thin Ice", "rarity": Rarity.RARE, "max": 1,
		"text": "The first mitten you'd lose each stage is spared."},
]

## Upgrades that work well together; a card names the ones you hold. Each pair is listed once.
const PAIRS: Array[Array] = [
	["quick_build", "last_stretch"], ["long_handles", "last_stretch"], ["hardened_tip", "igloo"],
	["thick_air", "slow_tip"], ["thick_air", "drowsy"], ["shrink", "loose_fit"], ["loose_fit", "auto_lock"],
	["spare", "second_wind"], ["close_call", "hardened_tip"], ["stun", "twin_crews"],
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


## Every held active, in the order they were taken.
static func held_actives(owned: Dictionary) -> Array[String]:
	var result: Array[String] = []
	for id in owned:
		if owned[id] > 0 and is_active(id):
			result.append(id)
	return result


static func is_legendary(id: String) -> bool:
	return find(id).get("rarity", -1) == Rarity.LEGENDARY


static func is_evolution(id: String) -> bool:
	return find(id).has("needs")


## The ids an upgrade pairs well with.
static func pairs_of(id: String) -> Array[String]:
	var result: Array[String] = []
	for pair in PAIRS:
		if pair[0] == id:
			result.append(pair[1])
		elif pair[1] == id:
			result.append(pair[0])
	return result


## Upgrades that can still be taken, given {id: stacks} already owned, leaving out `excluded`
## ids (banished ones, or cards already on the table). Evolutions only with their ingredients
## held; Legendary only from LEGENDARY_STAGE and while none is held.
static func available(owned: Dictionary, excluded: Array = [], stage := 1) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var legendary_held := false
	for id in owned:
		if owned[id] > 0 and is_legendary(id):
			legendary_held = true
	for upgrade in ALL:
		if owned.get(upgrade["id"], 0) >= upgrade["max"] or excluded.has(upgrade["id"]):
			continue
		if upgrade.has("needs"):
			var ready := true
			for need in upgrade["needs"]:
				if owned.get(need, 0) < upgrade["needs"][need]:
					ready = false
			if not ready:
				continue
		if upgrade["rarity"] == Rarity.LEGENDARY and (stage < LEGENDARY_STAGE or legendary_held):
			continue
		result.append(upgrade)
	return result


## Up to `count` distinct upgrade ids, weighted by rarity.
static func roll(rng: RandomNumberGenerator, owned: Dictionary, count: int, excluded: Array = [], stage := 1) -> Array[String]:
	var pool := available(owned, excluded, stage)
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


## What one more stack would change, as "before → after", for upgrades that stack; "" for the
## rest (their text says it all). `run` gives the numbers that depend on the run.
static func change_text(id: String, owned: int, run: Run = null) -> String:
	var n := owned
	match id:
		"quick_build":
			return "Dig speed ×%.2f → ×%.2f" % [pow(1.2, n), pow(1.2, n + 1)]
		"thick_air":
			return "Penguin speed %d%% → %d%%" % [roundi(100 * pow(0.92, n)), roundi(100 * pow(0.92, n + 1))]
		"shrink":
			return "Penguin size %d%% → %d%%" % [roundi(100 * pow(0.9, n)), roundi(100 * pow(0.9, n + 1))]
		"loose_fit":
			return "Huddle limit +%d%% → +%d%%" % [roundi(100 * (pow(1.08, n) - 1)), roundi(100 * (pow(1.08, n + 1) - 1))]
		"snug_reward":
			return "Huddle bonus ×%d → ×%d" % [roundi(pow(2, n)), roundi(pow(2, n + 1))]
		"greed":
			return "Points +%d%% → +%d%%" % [15 * n, 15 * (n + 1)]
		"study":
			return "Experience +%d%% → +%d%%" % [20 * n, 20 * (n + 1)]
		"long_handles":
			return "Head start %d → %d cells" % [2 * n, 2 * (n + 1)]
		"spare":
			var cap := run.max_lives() if run else Run.MAX_LIVES + n
			return "Mitten cap %d → %d" % [cap, cap + 1]
	return ""
