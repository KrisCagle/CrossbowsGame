class_name Dice
extends RefCounted
## Action dice. Each turn a side rolls its dice and spends some of them as actions.

const CATAPULT := "catapult"
const CROSSBOW := "crossbow"
const MARCH := "march"
const MEND := "mend"

const INFO := {
	"catapult": {"label": "CATAPULT", "short": "Lob a stone over walls", "color": Color(0.85, 0.47, 0.15)},
	"crossbow": {"label": "CROSSBOW", "short": "Fire a fast, low shot", "color": Color(0.16, 0.6, 0.62)},
	"march": {"label": "MARCH", "short": "Move one figure", "color": Color(0.3, 0.62, 0.25)},
	"mend": {"label": "MEND", "short": "Rebuild 2 fallen bricks", "color": Color(0.5, 0.44, 0.38)},
}


static func default_faces() -> Array:
	return [CATAPULT, CATAPULT, CROSSBOW, CROSSBOW, MARCH, MEND]


static func roll(rng: RandomNumberGenerator, faces: Array) -> String:
	return faces[rng.randi() % faces.size()]


static func label(face: String) -> String:
	return INFO[face]["label"]


static func color(face: String) -> Color:
	return INFO[face]["color"]
