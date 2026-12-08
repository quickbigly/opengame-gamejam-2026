class_name StageGoals
extends RefCounted
## Optional stage goals: from stage 2 each stage names one, and meeting it pays bonus
## experience at the clear (Run.GOAL_XP_SHARE). A goal is rolled from the run's seed and the
## stage number (never from the run's own RNG, so a seed's upgrade offers stay the same), and
## checked when the stage clears.
##
## A goal: {id, target, text}. Run keeps the stage's numbers the checks need (see Run.goal_met()).

const FIRST_STAGE := 2
const IDS: Array[String] = ["few_walls", "no_loss", "combo", "snug"]


## The goal for a stage, or {} for a stage without one.
static func roll(run_seed: int, stage: int, balls: int) -> Dictionary:
	if stage < FIRST_STAGE:
		return {}
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([run_seed, stage, "goal"])
	var id: String = IDS[rng.randi_range(0, IDS.size() - 1)]
	var target := 0
	if id == "few_walls":
		target = maxi(3, balls + 2)
	return {"id": id, "target": target, "text": text_of(id, target)}


static func text_of(id: String, target: int) -> String:
	match id:
		"few_walls":
			return "Clear in %d walls or fewer" % target
		"no_loss":
			return "Lose no mittens"
		"combo":
			return "Pack two spaces with one wall"
		"snug":
			return "Leave a huddle at half its limit or less"
	return ""


## Whether the goal was met, given the stage's walls started, mittens lost, the most spaces one
## wall packed, and the pens at the clear.
static func met(goal: Dictionary, walls: int, lives_lost: int, best_regions: int, pens: Array) -> bool:
	match goal.get("id", ""):
		"few_walls":
			return walls <= goal["target"]
		"no_loss":
			return lives_lost == 0
		"combo":
			return best_regions >= 2
		"snug":
			for pen in pens:
				if pen.area <= pen.limit * 0.5:
					return true
	return false
