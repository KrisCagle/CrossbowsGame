class_name Fort
extends RefCounted
## Builds pieces and the starting fort layout for a side. Positions are side-local:
## x is negative toward the side's back edge (the battle mirrors x for side 1).

const KINDS := ["brick", "plank", "turret", "gate", "shield", "flag", "keg", "chest"]
const LABELS := {
	"brick": "Brick", "plank": "Plank", "turret": "Turret", "gate": "Gate", "shield": "Shield",
	"flag": "Banner", "keg": "Powder keg", "chest": "Treasure",
}
const WALL_X := -5.0

static func default_supply() -> Dictionary:
	return {"brick": 14, "plank": 2, "turret": 2, "gate": 1, "shield": 2, "flag": 3, "keg": 1, "chest": 1}


static func make_piece(kind: String, side: int, stone: bool, team: Color) -> CastlePiece:
	var stone_col := Color(0.47, 0.48, 0.5) if stone else Color(0.66, 0.46, 0.26)
	match kind:
		"plank", "turret", "brick":
			return Block.new().setup(side, kind, stone_col)
		"gate":
			return GatePiece.new().setup(side, stone_col.darkened(0.08))
		"shield":
			return ShieldPiece.new().setup(side, team)
		"flag":
			return FlagPiece.new().setup(side, team)
		"keg":
			return KegPiece.new().setup(side)
		"chest":
			return ChestPiece.new().setup(side)
	return null


## Returns [{kind, pos: Vector3 (side-local, bottom resting height in y), rot: float}] and leaves
## unplaced counts in `leftover`.
static func default_layout(supply: Dictionary, warriors: int, leftover: Dictionary) -> Dictionary:
	var left := supply.duplicate()
	var pieces: Array = []
	var figs: Array = []  # {general: bool, pos: Vector3}
	var take := func(kind: String) -> bool:
		if int(left.get(kind, 0)) <= 0:
			return false
		left[kind] = int(left[kind]) - 1
		return true

	var has_gate: bool = take.call("gate")
	if has_gate:
		pieces.append({"kind": "gate", "pos": Vector3(WALL_X, 0, 0), "rot": 0.0})
	# Wall slots, bottom layer first; gap in the middle for the gate.
	var layer := 0
	while int(left.get("brick", 0)) > 0 and layer < 4:
		var odd := layer % 2 == 1
		var zs: Array = []
		var start := 1.8 if odd else 1.35
		var count := 3 if odd else 4
		if not has_gate:
			if odd:
				zs.append_array([-0.45, 0.45])
			else:
				zs.append(0.0)
				start = 0.93
		for k in count:
			zs.append(start + 0.93 * k)
			zs.append(-(start + 0.93 * k))
		for z in zs:
			if not take.call("brick"):
				break
			pieces.append({"kind": "brick", "pos": Vector3(WALL_X, layer * 0.455, z), "rot": 0.0})
		layer += 1
	if take.call("chest"):
		pieces.append({"kind": "chest", "pos": Vector3(-11.1, 0, 0.9), "rot": 0.0})
	var turret_spots := [Vector3(-6.3, 0, -4.6), Vector3(-6.3, 0, 4.6)]
	var turrets: Array = []
	for spot in turret_spots:
		if take.call("turret"):
			pieces.append({"kind": "turret", "pos": spot, "rot": 0.0})
			turrets.append(spot)
	for z in [-1.4, 1.4]:
		if take.call("shield"):
			pieces.append({"kind": "shield", "pos": Vector3(-4.2, 0, z), "rot": 0.0})
	for spot in [Vector3(-4.3, 0, -3.6), Vector3(-4.3, 0, 3.6), Vector3(-12.0, 0, -4.0)]:
		if take.call("flag"):
			pieces.append({"kind": "flag", "pos": spot, "rot": 0.0})

	figs.append({"general": true, "pos": Vector3(-9.2, 0, 1.2)})
	var spots: Array = [Vector3(-7.0, 0, -2.6), Vector3(-7.0, 0, 0.2), Vector3(-7.0, 0, 3.0),
		Vector3(-8.6, 0, -0.8), Vector3(-8.6, 0, 3.6), Vector3(-6.2, 0, 1.6), Vector3(-8.0, 0, -3.8)]
	# The first warriors stand on top of the turrets so they can shoot over the wall.
	var w := 0
	for t in turrets:
		if w >= warriors:
			break
		figs.append({"general": false, "pos": t + Vector3(0, Block.TURRET_H, 0)})
		w += 1
	var si := 0
	while w < warriors and si < spots.size():
		figs.append({"general": false, "pos": spots[si]})
		si += 1
		w += 1
	for k in left.keys():
		leftover[k] = left[k]
	return {"pieces": pieces, "figures": figs}
