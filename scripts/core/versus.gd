class_name Versus
extends RefCounted
## Hot-seat versus: two players share one floe and take turns placing walls, the blue crew (player
## 0) first, then the orange crew (player 1). A turn is up to TURN_WALLS walls, except blue's
## first, which is one (the first cuts are the biggest); a wall that breaks ends a turn at once.
## Each player scores their own walls' captures (wall_points: the share of the open ice left that
## the wall packs, × the spaces packed at once). Breaks cost no mitten: losing the turn is the
## price. The match ends when every creature is huddled, and the higher score wins. The huddle
## limit is LIMIT_SCALE of the floe's, so a match runs to several turns each.
##
## Pure logic: feed it every board event (handle_event). A wall belongs to whoever's turn it was
## when it started, so it always scores for whoever dug it.

const PLAYERS := 2
const TURN_WALLS := 2
## The floe's huddle limit is scaled by this in a match (Run.pen_limit): more walls to dig.
const LIMIT_SCALE := 0.5
## What packing all the open ice that was left is worth.
const SHARE_POINTS := 1000
const NAMES: Array[String] = ["Blue crew", "Orange crew"]
## The floes a match is played on: stages of the table without a boss, one picked by the match's
## seed.
const FLOES: Array[int] = [2, 3, 5, 6, 7, 9, 10, 11]

## Whose turn it is (0 or 1) and how many walls they've started this turn.
var turn := 0
var walls_this_turn := 0
var scores: Array[int] = [0, 0]
## Walls each player has finished, and broken.
var walls: Array[int] = [0, 0]
var breaks: Array[int] = [0, 0]
## Turns taken so far (the first is 1).
var turns := 1
## Walls broken while digging: wall id -> true.
var _broken := {}
## Who started each wall still building: whoever's turn it was.
var _owner := {}
## What the last finished wall did, for the field: {player, points, ended_turn}.
var last := {}


func handle_event(event: Dictionary, board: Board) -> void:
	match event["type"]:
		"wall_started":
			walls_this_turn += 1
			_owner[event["wall_id"]] = turn
		"half_broken":
			if event.get("wall_id", -1) >= 0:
				_broken[event["wall_id"]] = true
		"wall_finished":
			if event.get("block", false):
				return
			var id: int = event["wall_id"]
			var player: int = _owner.get(id, turn)
			_owner.erase(id)
			var regions: int = event["regions"]
			var points := wall_points(int(event["cells"]), regions, board)
			scores[player] += points
			var broke := _broken.has(id)
			_broken.erase(id)
			if broke:
				breaks[player] += 1
			else:
				walls[player] += 1
			# A wall that sets in the next turn (dug before it) scores, but ends nobody's turn.
			var ends := player == turn and (broke or walls_this_turn >= turn_walls())
			last = {"player": player, "points": points, "ended_turn": ends, "broke": broke}
			if ends and board and board.state == Board.State.PLAYING:
				_next_turn()


## A wall's points: SHARE_POINTS for packing all the open ice that was left (so a late wall that
## packs half of what's left counts as much as an early one that packs half the floe), × the
## spaces packed at once.
static func wall_points(cells: int, regions: int, board: Board) -> int:
	var left := cells + (board.grid.open_count() if board else 0)
	return roundi(SHARE_POINTS * cells / float(maxi(left, 1))) * maxi(1, regions)


func _next_turn() -> void:
	turn = 1 - turn
	walls_this_turn = 0
	turns += 1


## The walls this turn has: one for the match's first, TURN_WALLS after.
func turn_walls() -> int:
	return 1 if turns == 1 else TURN_WALLS


## The walls the player whose turn it is may still start this turn.
func walls_left() -> int:
	return maxi(0, turn_walls() - walls_this_turn)


## The winner (0 or 1), or -1 for a draw.
func winner() -> int:
	if scores[0] == scores[1]:
		return -1
	return 0 if scores[0] > scores[1] else 1


## The stage-table floe a match with this seed is played on.
static func floe_stage(seed_value: int) -> int:
	var picker := RandomNumberGenerator.new()
	picker.seed = hash([seed_value, "versus floe"])
	return FLOES[picker.randi_range(0, FLOES.size() - 1)]


static func player_name(player: int) -> String:
	return NAMES[clampi(player, 0, PLAYERS - 1)]
