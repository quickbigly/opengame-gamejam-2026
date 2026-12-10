class_name RunLog
extends RefCounted
## The local run log: one JSON line per finished run (Run.summary() plus the date, whether it was
## staged, where it came from and the build), in user://runs.jsonl. `dev -Balance --real` reads it
## too, and the title's Run history page shows the latest.

## Tests point it elsewhere.
static var path := "user://runs.jsonl"


static func append(entry: Dictionary) -> void:
	var file := FileAccess.open(path, FileAccess.READ_WRITE) if FileAccess.file_exists(path) else FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return
	file.seek_end()
	file.store_line(JSON.stringify(entry))


## The latest `count` runs a player played, newest first: no staged starts and no test runs.
static func recent(count: int) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	if not FileAccess.file_exists(path):
		return found
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return found
	var lines := file.get_as_text().split("\n", false)
	for i in range(lines.size() - 1, -1, -1):
		var entry: Variant = JSON.parse_string(lines[i])
		if not entry is Dictionary:
			continue
		if entry.get("staged", false) or entry.get("source", "human") != "human":
			continue
		found.append(entry)
		if found.size() >= count:
			break
	return found


## One line for the history page: "Dec 8  ·  Normal  ·  Stage 9  ·  12,340  ·  7 upgrades".
static func describe(entry: Dictionary) -> String:
	var parts: Array[String] = []
	var date: String = str(entry.get("date", "")).substr(0, 10)
	if date.length() == 10:
		var months := ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
		parts.append("%s %d" % [months[clampi(date.substr(5, 2).to_int() - 1, 0, 11)], date.substr(8, 2).to_int()])
	var mode: String = entry.get("mode", "standard")
	parts.append({"daily": "Daily", "zen": "Zen", "seeded": "Seeded"}.get(mode, ""))
	parts.append(Run.DIFFICULTIES.get(entry.get("difficulty", "normal"), Run.DIFFICULTIES["normal"])["label"])
	var stage := int(entry.get("stage", 1))
	if entry.get("victory", false) and not entry.get("endless", false):
		parts.append("Won")
	elif StageTable.is_endless(stage):
		parts.append("Endless %d" % (stage - StageTable.count()))
	else:
		parts.append("Stage %d" % stage)
	parts.append(Run.thousands(int(entry.get("score", 0))))
	var upgrades: Dictionary = entry.get("upgrades", {})
	var count := 0
	for id in upgrades:
		count += int(upgrades[id])
	parts.append("%d upgrade%s" % [count, "" if count == 1 else "s"])
	return "  ·  ".join(parts.filter(func(p: String) -> bool: return p != ""))
