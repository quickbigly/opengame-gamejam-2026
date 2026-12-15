class_name ShareCard
extends RefCounted
## The share card (Phase 7): a picture of a finished run to post, made on the end screen. It shows
## the result, the score, the stage reached, how the run was played (mode, difficulty, leader),
## the build as a tile per upgrade (its mark, its rarity, its stacks) and the seed, so a friend can
## play the same floes. ShareCardView draws it; on the web it downloads as a PNG.

## The picture's size: the common size for a link preview.
const SIZE := Vector2i(1200, 630)
## Upgrade tiles: at most this many fit (two rows); past it the last tile says how many more.
const MOST_TILES := 24


## Everything the card shows, as text and numbers: {headline, victory, score, stage, tags,
## upgrades: [{id, name, mark, rarity, stacks}], seed, file}.
static func content(run: Run, victory: bool) -> Dictionary:
	var upgrades: Array[Dictionary] = []
	for upgrade in Upgrades.ALL:
		var stacks := run.stacks(upgrade["id"])
		if stacks > 0:
			upgrades.append({"id": upgrade["id"], "name": upgrade["name"], "mark": mark(upgrade["name"]),
				"rarity": upgrade["rarity"], "stacks": stacks})
	var stage := "Endless %d" % (run.stage - run.stage_count()) if StageTable.is_endless(run.stage) else "Stage %d of %d" % [run.stage, run.stage_count()]
	return {
		"headline": "Victory" if victory else "Out of mittens",
		"victory": victory,
		"score": Run.thousands(run.score),
		"stage": ("Won  ·  reached " if victory else "Reached ") + stage,
		"tags": tags(run),
		"upgrades": upgrades,
		"seed": "Seed %d" % run.run_seed,
		"file": file_name(run),
	}


## How a run differs from a plain one: its mode, its difficulty if not Normal, and its leader.
static func tags(run: Run) -> Array[String]:
	var found: Array[String] = []
	match run.mode:
		"daily": found.append("Daily floe")
		"weekly": found.append("Weekly challenge")
		"coop": found.append("Co-op")
		"zen": found.append("Zen")
		"seeded": found.append("Seed %d" % run.run_seed)
	if run.difficulty_key() != "normal":
		found.append(run.difficulty_label())
	if run.leader != Leaders.CREW:
		found.append(Leaders.find(run.leader)["name"])
	return found


## An upgrade's mark on its tile: the first letters of its first two words ("Sharper Shovels" is
## "SS"), or the first two letters of a one-word name ("Blizzard" is "Bl").
static func mark(upgrade_name: String) -> String:
	var words := upgrade_name.replace("-", " ").split(" ", false)
	if words.is_empty():
		return "?"
	if words.size() == 1:
		return words[0].substr(0, 2).capitalize()
	return (words[0].substr(0, 1) + words[1].substr(0, 1)).to_upper()


## The file a card saves as: the game, the seed and the score, safe on every system.
static func file_name(run: Run) -> String:
	return "iced-in-seed-%d-score-%d.png" % [run.run_seed, run.score]


## Saves a card's picture: a download on the web (where it lands in the browser's downloads), else a
## file under user://share. Returns where it went, for the button to say, or "" if it failed.
static func save(image: Image, name: String) -> String:
	if image == null or image.is_empty():
		return ""
	if OS.has_feature("web"):
		JavaScriptBridge.download_buffer(image.save_png_to_buffer(), name, "image/png")
		return "Downloaded"
	DirAccess.make_dir_recursive_absolute("user://share")
	var path := "user://share".path_join(name)
	if image.save_png(path) != OK:
		return ""
	return ProjectSettings.globalize_path(path)
