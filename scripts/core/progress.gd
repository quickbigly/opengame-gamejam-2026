class_name Progress
extends RefCounted
## What carries over between runs: the bestiary (what's been met and how often), lifetime stats,
## field notes and the unlock tree (Unlocks), the difficulty ladder, milestones, and the leader
## and wardrobe chosen. Kept in save.cfg's [progress] section (SaveFile).
##
## main.gd tells it what happens: meet_stage() as each stage starts, on_event() for the board's
## events, stage_cleared() at each clear and finish_run() when a run ends, which pays the run's
## field notes and reports what it unlocked. Staged and test runs record nothing; a Zen run fills
## the bestiary but earns no notes and no milestones.

const SECTION := "progress"
## Expedition +1 to +5 (Run.LADDER).
const LADDER_TOP := 5

## Milestones: what unlocks the leaders (Leaders), the wardrobe (Cosmetics) and nothing else.
## Each is worked out from the stats, so none is stored.
const MILESTONES := {
	"first_run": "Finish a run",
	"bull": "Beat the Old Bull",
	"leopard": "Beat the Leopard Seal",
	"storm": "Beat the Storm",
	"win": "Win a run",
	"endless_3": "Reach Endless 3",
	"goals_15": "Meet 15 stage goals",
	"fish_25": "Catch 25 fish piles",
	"huddle_300": "Huddle 300 creatures",
	"daily_3": "Play 3 Daily floes",
	"bestiary": "Meet every creature",
	"expedition": "Win at Expedition",
	"ladder_5": "Win at Expedition +5",
}

## Field notes to spend, and earned in all.
var notes := 0
var notes_earned := 0
## Unlock tree node ids bought (Unlocks.NODES).
var unlocked: Array[String] = []
## Bestiary: id -> stages met in; creature id -> creatures huddled; boss id -> times beaten.
var met := {}
var huddled := {}
var beaten := {}
## Lifetime: finished runs (not Zen), wins, the furthest stage, goals met, fish piles caught,
## creatures huddled and Daily floes finished.
var stats := {"runs": 0, "wins": 0, "best_stage": 0, "goals": 0, "fish": 0, "huddled": 0, "dailies": 0}
## Wins by difficulty key (Run.difficulty_key(): "normal", "expedition_2"...).
var wins := {}
## The highest Expedition +N unlocked (0: none yet).
var ladder := 0
var leader := Leaders.CREW
var wardrobe := Cosmetics.DEFAULTS.duplicate()


# --- Recording ----------------------------------------------------------------------------------

## A stage starts: everything on it counts as met. Returns the ids met for the first time.
func meet_stage(run: Run) -> Array[String]:
	var kinds: Array = []
	if run.board:
		for ball in run.board.balls:
			kinds.append(ball.kind)
	else:
		kinds = run.ball_kinds()
	var fresh: Array[String] = []
	for id in Bestiary.on_stage(run.plan(), kinds, run.pool_count()):
		if not met.has(id):
			fresh.append(id)
		met[id] = int(met.get(id, 0)) + 1
	return fresh


## A board event: huddled creatures (pen_locked lists their kinds) and fish piles caught.
func on_event(event: Dictionary) -> void:
	match event["type"]:
		"pen_locked":
			for kind in event.get("kinds", []):
				var id := Bestiary.kind_id(kind) if kind != Ball.Kind.BULL else Bestiary.boss_id("bull")
				huddled[id] = int(huddled.get(id, 0)) + 1
				stats["huddled"] = int(stats["huddled"]) + 1
		"fish_caught":
			stats["fish"] = int(stats["fish"]) + int(event["piles"])


## A stage is cleared: a boss on it is beaten.
func stage_cleared(run: Run) -> void:
	if run.boss() != "":
		var id := Bestiary.boss_id(run.boss())
		beaten[id] = int(beaten.get(id, 0)) + 1


## The field notes a run earns: one per stage cleared and per goal met, and WIN_NOTES for a win.
static func notes_for(run: Run, victory: bool) -> int:
	if run.is_zen():
		return 0
	var cleared := 0
	for entry in run.history:
		if entry.get("cleared", false):
			cleared += 1
	return cleared + run.goals_met + (Unlocks.WIN_NOTES if victory else 0)


## A run is over: lost, or won (it may go on into Endless and end again later; only what's new
## since then counts the second time). Pays its field notes, counts it, and climbs the ladder on
## an Expedition win. Returns {notes, unlocked: [what it unlocked, as words]}.
func finish_run(run: Run, victory: bool) -> Dictionary:
	if run.is_zen():
		return {"notes": 0, "unlocked": []}
	var before := _unlocked_names()
	var first := run.paid.is_empty()
	var won: bool = victory or run.paid.get("won", false)
	var total := notes_for(run, won)
	var earned := maxi(0, total - int(run.paid.get("notes", 0)))
	notes += earned
	notes_earned += earned
	if first:
		stats["runs"] = int(stats["runs"]) + 1
		if run.mode == "daily":
			stats["dailies"] = int(stats["dailies"]) + 1
	stats["best_stage"] = maxi(int(stats["best_stage"]), run.stage)
	stats["goals"] = int(stats["goals"]) + maxi(0, run.goals_met - int(run.paid.get("goals", 0)))
	if victory and not run.paid.get("won", false):
		stats["wins"] = int(stats["wins"]) + 1
		var key := run.difficulty_key()
		wins[key] = int(wins.get(key, 0)) + 1
		if run.difficulty == "expedition":
			ladder = clampi(maxi(ladder, run.ascension + 1), 0, LADDER_TOP)
	run.paid = {"notes": total, "goals": run.goals_met, "won": won}
	var fresh: Array[String] = []
	for name in _unlocked_names():
		if not before.has(name):
			fresh.append(name)
	return {"notes": earned, "unlocked": fresh}


# --- Milestones, unlocks and choices ------------------------------------------------------------

func milestone_met(id: String) -> bool:
	match id:
		"":
			return true
		"first_run":
			return int(stats["runs"]) >= 1
		"bull", "leopard", "storm":
			return int(beaten.get(Bestiary.boss_id(id), 0)) > 0
		"win":
			return int(stats["wins"]) >= 1
		"endless_3":
			return int(stats["best_stage"]) >= StageTable.count() + 3
		"goals_15":
			return int(stats["goals"]) >= 15
		"fish_25":
			return int(stats["fish"]) >= 25
		"huddle_300":
			return int(stats["huddled"]) >= 300
		"daily_3":
			return int(stats["dailies"]) >= 3
		"bestiary":
			for kind in Bestiary.KIND_ORDER:
				if not met.has(Bestiary.kind_id(kind)):
					return false
			return true
		"expedition":
			for key in wins:
				if (key as String).begins_with("expedition"):
					return true
			return false
		"ladder_5":
			return int(wins.get("expedition_%d" % LADDER_TOP, 0)) > 0
	return false


## How far along a milestone is, as "12 / 25", or "" for one that's simply met or not.
func milestone_progress(id: String) -> String:
	match id:
		"goals_15":
			return "%d / 15" % mini(int(stats["goals"]), 15)
		"fish_25":
			return "%d / 25" % mini(int(stats["fish"]), 25)
		"huddle_300":
			return "%d / 300" % mini(int(stats["huddled"]), 300)
		"daily_3":
			return "%d / 3" % mini(int(stats["dailies"]), 3)
		"bestiary":
			var count := 0
			for kind in Bestiary.KIND_ORDER:
				if met.has(Bestiary.kind_id(kind)):
					count += 1
			return "%d / %d" % [count, Bestiary.KIND_ORDER.size()]
	return ""


func has_leader(id: String) -> bool:
	var leader_entry := Leaders.find(id)
	return not leader_entry.is_empty() and milestone_met(leader_entry["unlock"])


func has_item(slot: String, id: String) -> bool:
	var item := Cosmetics.find(slot, id)
	return not item.is_empty() and milestone_met(item["unlock"])


## The difficulty keys open to choose: Relaxed, Normal, Expedition and its unlocked +N.
func difficulties() -> Array[String]:
	var result: Array[String] = Run.DIFFICULTY_ORDER.duplicate()
	for n in range(1, ladder + 1):
		result.append("expedition_%d" % n)
	return result


## The leader to lead a run: the one chosen, if still unlocked, else the Crew.
func chosen_leader() -> String:
	return leader if has_leader(leader) else Leaders.CREW


## The item worn in a slot: the one chosen, if unlocked, else the slot's default.
func worn(slot: String) -> String:
	var id: String = wardrobe.get(slot, Cosmetics.DEFAULTS[slot])
	return id if has_item(slot, id) else Cosmetics.DEFAULTS[slot]


## Buys an unlock tree node: it must be next in its branch and affordable.
func buy(id: String) -> bool:
	if not Unlocks.is_next(id, unlocked) or notes < int(Unlocks.find(id)["cost"]):
		return false
	notes -= int(Unlocks.find(id)["cost"])
	unlocked.append(id)
	return true


## Sets a standard run's pool from the unlock tree (other modes keep everything).
func apply_unlocks(run: Run) -> void:
	if run.mode != "standard":
		return
	run.locked = Unlocks.locked_upgrades(unlocked)
	run.locked_kinds = Unlocks.locked_kinds(unlocked)
	run.locked_shapes = Unlocks.locked_shapes(unlocked)


## Every leader, item and ladder rung unlocked so far, as words ("Digger Mo", "Top hat",
## "Expedition +2"), to tell what a run just unlocked.
func _unlocked_names() -> Array[String]:
	var result: Array[String] = []
	for leader_entry in Leaders.ALL:
		if leader_entry["unlock"] != "" and has_leader(leader_entry["id"]):
			result.append("Leader: " + leader_entry["name"])
	for slot in Cosmetics.SLOTS:
		for item in Cosmetics.ITEMS[slot]:
			if item["unlock"] != "" and has_item(slot, item["id"]):
				result.append("%s: %s" % [Cosmetics.SLOT_NAMES[slot], item["name"]])
	for n in range(1, ladder + 1):
		result.append("Expedition +%d" % n)
	return result


# --- Saving -------------------------------------------------------------------------------------

func to_dict() -> Dictionary:
	return {"notes": notes, "notes_earned": notes_earned, "unlocked": unlocked.duplicate(), "met": met.duplicate(),
		"huddled": huddled.duplicate(), "beaten": beaten.duplicate(), "stats": stats.duplicate(),
		"wins": wins.duplicate(), "ladder": ladder, "leader": leader, "wardrobe": wardrobe.duplicate()}


## Reads what to_dict() wrote, keeping defaults for anything missing or of the wrong type.
static func from_dict(data: Dictionary) -> Progress:
	var progress := Progress.new()
	progress.notes = maxi(0, int(data.get("notes", 0)))
	progress.notes_earned = maxi(0, int(data.get("notes_earned", 0)))
	for id in data.get("unlocked", []):
		if not Unlocks.find(str(id)).is_empty() and not progress.unlocked.has(str(id)):
			progress.unlocked.append(str(id))
	for field in ["met", "huddled", "beaten", "wins"]:
		var value: Variant = data.get(field, {})
		if value is Dictionary:
			var target: Dictionary = progress.get(field)
			for key in value:
				target[str(key)] = maxi(0, int(value[key]))
	var saved_stats: Variant = data.get("stats", {})
	if saved_stats is Dictionary:
		for key in progress.stats:
			progress.stats[key] = maxi(0, int(saved_stats.get(key, 0)))
	progress.ladder = clampi(int(data.get("ladder", 0)), 0, LADDER_TOP)
	progress.leader = str(data.get("leader", Leaders.CREW))
	var saved_wardrobe: Variant = data.get("wardrobe", {})
	if saved_wardrobe is Dictionary:
		for slot in Cosmetics.SLOTS:
			if saved_wardrobe.has(slot) and Cosmetics.ids(slot).has(str(saved_wardrobe[slot])):
				progress.wardrobe[slot] = str(saved_wardrobe[slot])
	return progress


func write_to(config: ConfigFile) -> void:
	config.set_value(SECTION, "data", to_dict())


static func read_from(config: ConfigFile) -> Progress:
	var data: Variant = config.get_value(SECTION, "data", {})
	return from_dict(data if data is Dictionary else {})
