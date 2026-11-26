class_name FlagPiece
extends CastlePiece
## A banner. Knocking an enemy banner over earns the attacker a bonus die.

var fallen := false


func setup(p_side: int, color: Color) -> FlagPiece:
	_base(p_side, "flag", 0.25)
	add_cylinder_shape(0.22, 0.06, Vector3(0, -0.52, 0))
	add_cylinder_shape(0.04, 1.0)
	PieceUtil.add_mesh(self, PieceUtil.cylinder(0.22, 0.22, 0.06), Color(0.3, 0.22, 0.14), Vector3(0, -0.52, 0))
	PieceUtil.add_mesh(self, PieceUtil.cylinder(0.03, 0.03, 1.0), Color(0.35, 0.25, 0.15))
	PieceUtil.add_mesh(self, PieceUtil.box(Vector3(0.45, 0.3, 0.02)), color, Vector3(0.24, 0.32, 0))
	half_height = 0.55
	footprint = 0.3
	return self
