class_name Upgrades
extends RefCounted
## The upgrade catalogue and how offers are rolled. Effects are applied by Run.
##
## Rarities: Common, Rare and Epic as before; Trade-off cards carry a cost line ("cost") as well as
## the gain; Legendary cards turn up from LEGENDARY_STAGE, at most one a run. An evolution
## ("needs": {id: stacks}) joins the offer at Epic weight once every ingredient is held, and taking
## it replaces them. "pairs" lists upgrades it works well with: a card says so when one is held.

enum Rarity { COMMON, RARE, EPIC, TRADE, LEGENDARY }

const RARITY_NAMES := ["Common", "Rare", "Epic", "Trade-off", "Legendary"]
const RARITY_WEIGHTS := [60, 30, 10, 12, 2]
## Legendary cards are offered from this stage on.
const LEGENDARY_STAGE := 6

## max: how many times it can be taken. Actives ("active": true) share one slot (two with Second
## Pocket): picking one when the slots are full replaces the oldest. "cost" is how many walls an
## active takes to recharge.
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
		"text": "Hold Shift as you click (or hold a finger on the ice) to dig a + wall: four crews at once, 30% faster."},
	{"id": "long_handles", "name": "Long Handles", "rarity": Rarity.COMMON, "max": 2,
		"text": "Each crew starts 2 cells already dug, short of any penguin in the way."},
	{"id": "slow_tip", "name": "Slow Tip", "rarity": Rarity.RARE, "max": 1,
		"text": "Creatures within 3 cells of a digging crew slide at a third of their speed."},
	{"id": "reinforced", "name": "Reinforced", "rarity": Rarity.RARE, "max": 1,
		"text": "Crews dig 20% faster, and every wall sets two cells thick: too thick for a rockhopper to jump."},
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
	{"id": "huddle_instinct", "name": "Huddle Instinct", "rarity": Rarity.RARE, "max": 1,
		"text": "Creatures slide 30% slower in a space under twice its limit."},
	{"id": "fish_scent", "name": "Fish Scent", "rarity": Rarity.RARE, "max": 1,
		"text": "For 2 s after a capture, creatures nearby slow down and turn to sniff the fresh snow."},
	# Squeeze
	{"id": "loose_fit", "name": "Roomy Huddles", "rarity": Rarity.COMMON, "max": 5,
		"text": "Huddle limit +8%."},
	{"id": "snug_reward", "name": "Warm Huddle", "rarity": Rarity.RARE, "max": 3,
		"text": "Huddle bonus ×2: tighter is warmer."},
	{"id": "overflow", "name": "Overflow", "rarity": Rarity.COMMON, "max": 1,
		"text": "Every stage's huddle bonus counts twice as experience."},
	{"id": "auto_lock", "name": "Close Enough", "rarity": Rarity.EPIC, "max": 1,
		"text": "A space up to 35% over its limit huddles anyway."},
	{"id": "domino", "name": "Domino", "rarity": Rarity.EPIC, "max": 1,
		"text": "When a huddle locks, every other space up to 75% over its limit huddles too."},
	{"id": "crowd_warmth", "name": "Crowd Warmth", "rarity": Rarity.RARE, "max": 1,
		"text": "A shared huddle gets 15% more room for each creature after the first, up to 4."},
	# Score and XP
	{"id": "greed", "name": "Fish Tax", "rarity": Rarity.COMMON, "max": 5,
		"text": "+15% points."},
	{"id": "study", "name": "Field Notes", "rarity": Rarity.COMMON, "max": 5,
		"text": "+20% XP."},
	{"id": "chain", "name": "Avalanche", "rarity": Rarity.RARE, "max": 1,
		"text": "Combo multiplier +1."},
	{"id": "streak", "name": "Hot Streak", "rarity": Rarity.RARE, "max": 1,
		"text": "Each wall in a row that nothing knocks down scores +20% more, up to double. A knock resets it."},
	{"id": "reroll", "name": "Second Look", "rarity": Rarity.COMMON, "max": 3,
		"text": "+1 reroll on every upgrade pick."},
	{"id": "close_shave", "name": "Close Shave", "rarity": Rarity.COMMON, "max": 1,
		"text": "Every near miss pays 600 points."},
	{"id": "bounty", "name": "Bounty", "rarity": Rarity.RARE, "max": 1,
		"text": "Each stage names a kind of wall. Build one and its points are ×5."},
	{"id": "survey", "name": "Survey", "rarity": Rarity.RARE, "max": 1,
		"text": "While you aim, see where every creature slides in the next second."},
	# Survival
	{"id": "spare", "name": "Spare Mittens", "rarity": Rarity.COMMON, "max": 99,
		"text": "+1 mitten now, and stage clears top you up to 1 more."},
	{"id": "second_wind", "name": "Hot Cocoa", "rarity": Rarity.RARE, "max": 1,
		"text": "+1 more mitten each time you clear a stage."},
	{"id": "close_call", "name": "Thin Ice", "rarity": Rarity.RARE, "max": 1,
		"text": "The first mitten you'd lose each stage is spared."},
	{"id": "insurance", "name": "Mitten Insurance", "rarity": Rarity.COMMON, "max": 1,
		"text": "The first mitten you lose each stage pays out a bonus pick at the clear. Every one lost adds a reroll."},
	# Actives
	{"id": "freeze", "name": "Fish Bucket", "rarity": Rarity.RARE, "max": 1, "active": true, "cost": 6,
		"text": "Active, Q: every penguin stops to eat for 3 s. Refills after 6 walls."},
	{"id": "repel", "name": "Foghorn", "rarity": Rarity.RARE, "max": 1, "active": true, "cost": 3,
		"text": "Active, Q: every penguin turns to slide away from the pointer. Refills after 3 walls."},
	{"id": "whistle", "name": "Whistle", "rarity": Rarity.RARE, "max": 1, "active": true, "cost": 3,
		"text": "Active, Q: every penguin stops for 1.5 s to listen, then slides toward the pointer. Refills after 3 walls."},
	{"id": "blizzard", "name": "Blizzard", "rarity": Rarity.RARE, "max": 1, "active": true, "cost": 4,
		"text": "Active, Q: every crew digs three times as fast for 3 s. Refills after 4 walls."},
	{"id": "net", "name": "Net", "rarity": Rarity.RARE, "max": 1, "active": true, "cost": 3,
		"text": "Active, Q: the creature nearest the pointer stops until your next wall finishes. Refills after 3 walls."},
	{"id": "ice_block", "name": "Ice Block", "rarity": Rarity.RARE, "max": 1, "active": true, "cost": 2,
		"text": "Active, Q: sets 8 cells of snow at the pointer at once, the way your next wall would run. Refills after 2 walls."},
	{"id": "swap", "name": "Swap", "rarity": Rarity.RARE, "max": 1, "active": true, "cost": 2,
		"text": "Active, Q: picks the two creatures nearest the pointer; press again within 3 s and they trade places. Refills after 2 walls."},
	{"id": "rewind", "name": "Rewind", "rarity": Rarity.EPIC, "max": 1, "active": true, "cost": 8,
		"text": "Active, Q: puts the floe back 3 s, and any mitten lost since comes back. Refills after 8 walls."},
	# Trade-offs: a gain with a cost.
	{"id": "blizzard_contract", "name": "Blizzard Contract", "rarity": Rarity.TRADE, "max": 1,
		"text": "+75% points.", "cost": "Creatures slide 10% faster."},
	{"id": "heavy_shovels", "name": "Heavy Shovels", "rarity": Rarity.TRADE, "max": 1,
		"text": "Huddle limit +30%.", "cost": "Crews dig 15% slower."},
	# Evolutions: offered once their ingredients are held, and taking one replaces them.
	{"id": "snowblower", "name": "Snowblower", "rarity": Rarity.EPIC, "max": 1, "needs": {"quick_build": 3, "last_stretch": 1},
		"text": "Evolves 3 Sharper Shovels and Final Push: crews dig 2.5× as fast, and finish at once within 8 cells."},
	# Legendary: from stage 6, one a run.
	{"id": "two_slots", "name": "Second Pocket", "rarity": Rarity.LEGENDARY, "max": 1,
		"text": "Hold two actives at once (Q fires one, E the other), and each refills one wall sooner."},
	{"id": "diagonal_walls", "name": "Diagonal Walls", "rarity": Rarity.LEGENDARY, "max": 1,
		"text": "Turning also lays walls on the two diagonals."},
]

## Upgrades that work well together; a card names the ones you hold. Each pair is listed once.
const PAIRS: Array[Array] = [
	["quick_build", "last_stretch"], ["quick_build", "blizzard"], ["twin_crews", "crossbeam"],
	["long_handles", "last_stretch"], ["hardened_tip", "igloo"], ["hardened_tip", "reinforced"],
	["thick_air", "slow_tip"], ["thick_air", "drowsy"], ["shrink", "loose_fit"], ["stun", "freeze"],
	["loose_fit", "crowd_warmth"], ["loose_fit", "huddle_instinct"], ["auto_lock", "domino"],
	["snug_reward", "overflow"], ["study", "overflow"], ["greed", "blizzard_contract"],
	["chain", "bounty"], ["streak", "igloo"], ["spare", "second_wind"], ["close_call", "insurance"],
	["insurance", "rewind"], ["whistle", "fish_scent"], ["repel", "net"], ["close_shave", "slow_tip"],
	["ice_block", "heavy_shovels"], ["swap", "crowd_warmth"], ["survey", "twin_crews"],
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
		"reroll":
			return "Rerolls %d → %d" % [Run.BASE_REROLLS + n, Run.BASE_REROLLS + n + 1]
		"long_handles":
			return "Head start %d → %d cells" % [2 * n, 2 * (n + 1)]
		"spare":
			var cap := run.max_lives() if run else Run.MAX_LIVES + n
			return "Mitten cap %d → %d" % [cap, cap + 1]
	return ""
