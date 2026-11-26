class_name Block
extends CastlePiece
## Plain building blocks: brick, plank (a long beam to bridge gaps or make a parapet), turret (figures can stand on it).

const BRICK := Vector3(0.36, 0.45, 0.9)
const PLANK := Vector3(0.36, 0.16, 2.0)
const TURRET_R := 0.45
const TURRET_H := 1.3


func setup(p_side: int, p_kind: String, color: Color) -> Block:
	match p_kind:
		"plank":
			_base(p_side, p_kind, 0.7)
			add_box_shape(PLANK)
			PieceUtil.add_mesh(self, PieceUtil.box(PLANK), Color(0.6, 0.42, 0.24))
			half_height = PLANK.y / 2
			footprint = 1.0
		"turret":
			_base(p_side, p_kind, 2.5)
			add_cylinder_shape(TURRET_R, TURRET_H)
			PieceUtil.add_mesh(self, PieceUtil.cylinder(TURRET_R, TURRET_R * 1.08, TURRET_H, 16), color)
			PieceUtil.add_mesh(self, PieceUtil.cylinder(TURRET_R * 1.1, TURRET_R * 1.1, 0.08, 16), color.darkened(0.25),
				Vector3(0, TURRET_H / 2 - 0.04, 0))
			half_height = TURRET_H / 2
			footprint = TURRET_R
		_:
			_base(p_side, "brick", 0.8)
			add_box_shape(BRICK)
			PieceUtil.add_mesh(self, PieceUtil.box(BRICK), color)
			half_height = BRICK.y / 2
			footprint = 0.5
	return self


func mendable() -> bool:
	return kind == "brick" or kind == "plank"
