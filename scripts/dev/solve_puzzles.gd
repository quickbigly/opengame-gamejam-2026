extends SceneTree
## The puzzle solver: plays each puzzle floe (Puzzles) with the bot on many seeds, and reports how
## often each tier clears it, in how many walls, and the shortest clear as a solution to paste
## into Puzzles.ALL (walls as [board step, x, y, vertical]). Each solution is replayed before
## it's reported, so what it prints is proven.
##   dev -Puzzles                     every puzzle, 40 seeds per tier
##   dev -Puzzles --only=3,7 --seeds=200 --tiers=expert

const STAGE_CAP := 240.0

var _seeds := 40
var _only: Array[int] = []
var _tiers: Array[String] = ["average", "expert"]


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		var parts := arg.trim_prefix("--").split("=")
		match parts[0]:
			"seeds": _seeds = parts[1].to_int()
			"only":
				for id in parts[1].split(","):
					_only.append(id.to_int())
			"tiers": _tiers.assign(parts[1].split(","))
	for index in Puzzles.count():
		if not _only.is_empty() and not _only.has(index):
			continue
		_solve(index)
	quit()


func _solve(index: int) -> void:
	var floe := Puzzles.layout(index)
	var problems := floe.problems()
	if not problems.is_empty():
		print("%2d %-22s PROBLEM: %s" % [index, Puzzles.puzzle_name(index), " ".join(problems)])
		return
	var best: Array = []
	var best_walls := 999
	var report: Array[String] = []
	for tier in _tiers:
		var clears := 0
		var walls_total := 0
		var lives_lost := 0
		for s in _seeds:
			var result := _play(floe, tier, s * 7919 + 13)
			if result["cleared"]:
				clears += 1
				walls_total += result["walls"]
				lives_lost += floe.lives - int(result["lives"])
				if result["walls"] < best_walls:
					var check := Puzzles.replay(floe, result["moves"])
					if check["cleared"] and check["walls"] == result["walls"]:
						best_walls = result["walls"]
						best = result["moves"]
		report.append("%s %d%% in %.1f walls (%.1f mittens lost)" % [tier, 100 * clears / _seeds,
			walls_total / float(maxi(clears, 1)), lives_lost / float(maxi(clears, 1))])
	print("%2d %-22s par %d, best %s   %s" % [index, Puzzles.puzzle_name(index), floe.par,
		str(best_walls) if best_walls < 999 else "-", "  ".join(report)])
	if not best.is_empty():
		print("   \"solution\": %s," % JSON.stringify(best))


func _play(floe: FloeLayout, tier: String, seed_value: int) -> Dictionary:
	var board := floe.make_board()
	var bot := Bot.new(tier, seed_value)
	bot.begin(board)
	var steps := 0
	var moves: Array = []
	while board.state == Board.State.PLAYING and board.time < STAGE_CAP:
		board.step()
		steps += 1
		board.take_events()
		bot.update()
		board.cursor = Vector2(-1, -1)
		for event in board.take_events():
			if event["type"] == "wall_started":
				var cell: Vector2i = event["cell"]
				moves.append([steps, cell.x, cell.y, 1 if event["vertical"] else 0])
	return {"cleared": board.state == Board.State.CLEARED, "walls": board.walls_started, "lives": board.lives, "moves": moves}
