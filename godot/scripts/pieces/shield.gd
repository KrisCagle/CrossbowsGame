class_name ShieldPiece
extends CastlePiece
## A standing shield. When an enemy stone strikes it, it fires "shield" (the battle lowers this side's drawbridges).

var spent := false


func setup(p_side: int, color: Color) -> ShieldPiece:
	_base(p_side, "shield", 0.6)
	add_box_shape(Vector3(0.12, 0.8, 0.62))
	add_box_shape(Vector3(0.5, 0.06, 0.5), Vector3(0, -0.37, 0))  # foot so it stands
	PieceUtil.add_mesh(self, PieceUtil.box(Vector3(0.12, 0.8, 0.62)), color.darkened(0.1))
	PieceUtil.add_mesh(self, PieceUtil.box(Vector3(0.13, 0.5, 0.18)), Color(0.95, 0.85, 0.4))
	PieceUtil.add_mesh(self, PieceUtil.box(Vector3(0.13, 0.16, 0.42)), Color(0.95, 0.85, 0.4), Vector3(0, 0.08, 0))
	PieceUtil.add_mesh(self, PieceUtil.box(Vector3(0.5, 0.06, 0.5)), Color(0.35, 0.25, 0.15), Vector3(0, -0.37, 0))
	half_height = 0.4
	footprint = 0.4
	enable_contacts()
	return self


func _on_body_entered(body: Node) -> void:
	if not armed or spent:
		return
	if body is Disc and (body as Disc).side != side and (body as Disc).linear_velocity.length() > 3.0:
		spent = true
		triggered.emit(self, "shield")
