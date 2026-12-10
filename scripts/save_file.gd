class_name SaveFile
extends RefCounted
## user://save.cfg, the one file everything between runs lives in, and its versions.
##
## Sections: [meta] version; [settings] (Settings); [best], [best_<difficulty>] and [daily]
## (main.gd's best scores); [progress] (Progress: the bestiary, field notes and unlocks, the
## difficulty ladder, the leader and wardrobe chosen); [run] (a run saved between stages, packed:
## pack()).
##
## Every load goes through open(), which migrates an older file up to VERSION, one step at a
## time, and writes it back. A file from a newer build is read as it is and never rewritten
## down. A save written before versions existed has no [meta] section: it is version 0.

const VERSION := 1
const META := "meta"

## Where the file lives. Tests and the screenshot tour point it elsewhere, so they never touch a
## player's save.
static var path := "user://save.cfg"


## The save as a ConfigFile, migrated to VERSION (empty, at VERSION, when there is none yet).
static func open() -> ConfigFile:
	var config := ConfigFile.new()
	if config.load(path) != OK:
		config = ConfigFile.new()
		config.set_value(META, "version", VERSION)
		return config
	if migrate(config):
		store(config)
	return config


## The file's version: 0 for a save from before versions.
static func version_of(config: ConfigFile) -> int:
	return int(config.get_value(META, "version", 0))


## Brings a loaded save up to VERSION. Returns whether anything changed.
static func migrate(config: ConfigFile) -> bool:
	var from := version_of(config)
	if from >= VERSION:
		return false
	if from < 1:
		_to_1(config)
	config.set_value(META, "version", VERSION)
	return true


## Writes the save (stamped with VERSION unless it came from a newer build). Returns whether it
## was written.
static func store(config: ConfigFile) -> bool:
	if version_of(config) < VERSION:
		config.set_value(META, "version", VERSION)
	return config.save(path) == OK


## Reads, changes and writes the save in one go: `change` gets the ConfigFile.
static func update(change: Callable) -> bool:
	var config := open()
	change.call(config)
	return store(config)


## A value packed into one line of text, exactly: a saved run's numbers (experience, times) come
## back to the last bit, and its dictionaries in their order. ConfigFile's own text rounds floats
## and sorts keys.
static func pack(value: Variant) -> String:
	return Marshalls.variant_to_base64(value)


## What pack() packed, or null for anything else.
static func unpack(text: Variant) -> Variant:
	if not text is String or text == "":
		return null
	return Marshalls.base64_to_variant(text)


## Version 1 (Phase 4) adds [progress]. A player who already has a best score or a run in the
## log played before there was an unlock tree, with every upgrade, creature and floe in the
## pool: they keep all of it, and wins already on record count toward the milestones and the
## difficulty ladder. Best scores and settings stay exactly as they were.
static func _to_1(config: ConfigFile) -> void:
	if config.has_section(Progress.SECTION):
		return
	var played := false
	var best_stage := 0
	var won := {}
	for difficulty in Run.DIFFICULTY_ORDER:
		var section := "best" if difficulty == "normal" else "best_" + difficulty
		if config.has_section(section):
			played = true
			var stage := int(config.get_value(section, "stage", 0))
			best_stage = maxi(best_stage, stage)
			if stage > StageTable.count():
				won[difficulty] = 1
	if config.has_section("daily") or not RunLog.recent(1).is_empty():
		played = true
	if not played:
		return
	var progress := Progress.new()
	progress.unlocked.assign(Unlocks.all_ids())
	progress.stats["best_stage"] = best_stage
	for difficulty in won:
		progress.wins[difficulty] = won[difficulty]
		progress.stats["wins"] = int(progress.stats["wins"]) + 1
	if won.has("expedition"):
		progress.ladder = 1
	progress.write_to(config)
