class_name Cosmetics
extends RefCounted
## The wardrobe: how the colony looks, never how it plays. A hat and a scarf for the plain
## penguins, a parka for the crews and a skin for the igloos, each unlocked by a milestone
## (Progress) and chosen on the wardrobe screen.
##
## Readability comes first. Only the plain penguin wears a hat or a scarf: every other kind keeps
## the shape and mark that say what it is (the shy penguin's bobble hat, the skater's long red
## scarf with its flying tail, the mate's bow, the emperor's crown). No hat here is a bobble hat,
## and no scarf has a tail. A parka keeps its crew's colour, which says which wall half it digs:
## a parka changes only its trim and pattern. Igloo skins stay pale, so an igloo still reads as
## solid snow.

const SLOTS: Array[String] = ["hat", "scarf", "parka", "igloo"]
const SLOT_NAMES := {"hat": "Hat", "scarf": "Scarf", "parka": "Parka", "igloo": "Igloos"}

## Per slot, its items in order: id, name, the milestone that unlocks it ("" for always).
const ITEMS := {
	"hat": [
		{"id": "none", "name": "No hat", "unlock": ""},
		{"id": "top_hat", "name": "Top hat", "unlock": "bull"},
		{"id": "souwester", "name": "Sou'wester", "unlock": "daily_3"},
		{"id": "earmuffs", "name": "Earmuffs", "unlock": "huddle_300"},
	],
	"scarf": [
		{"id": "none", "name": "No scarf", "unlock": ""},
		{"id": "stripes", "name": "Striped neck warmer", "unlock": "first_run"},
		{"id": "knit", "name": "Knitted neck warmer", "unlock": "storm"},
	],
	"parka": [
		{"id": "classic", "name": "Classic", "unlock": ""},
		{"id": "striped", "name": "Striped", "unlock": "leopard"},
		{"id": "fur", "name": "Fur trim", "unlock": "expedition"},
		{"id": "patchwork", "name": "Patchwork", "unlock": "bestiary"},
	],
	"igloo": [
		{"id": "snow", "name": "Snow blocks", "unlock": ""},
		{"id": "blue", "name": "Blue ice", "unlock": "win"},
		{"id": "aurora", "name": "Aurora", "unlock": "endless_3"},
		{"id": "candy", "name": "Candy stripe", "unlock": "ladder_5"},
	],
}

## What each slot starts as.
const DEFAULTS := {"hat": "none", "scarf": "none", "parka": "classic", "igloo": "snow"}


static func find(slot: String, id: String) -> Dictionary:
	for item in ITEMS.get(slot, []):
		if item["id"] == id:
			return item
	return {}


static func ids(slot: String) -> Array[String]:
	var result: Array[String] = []
	for item in ITEMS.get(slot, []):
		result.append(item["id"])
	return result


## Whether a kind of creature can wear the hat and scarf (only the plain penguin).
static func dresses(kind: Ball.Kind) -> bool:
	return kind == Ball.Kind.BASIC
