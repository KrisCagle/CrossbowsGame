class_name ChestPiece
extends CastlePiece
## The treasure. If an enemy stone touches it, the enemy plunders it and wins the battle.

var plundered_by := -1


func setup(p_side: int) -> ChestPiece:
	_base(p_side, "chest", 1.5)
	add_box_shape(Vector3(0.7, 0.42, 0.48))
	PieceUtil.add_mesh(self, PieceUtil.box(Vector3(0.7, 0.42, 0.48)), Color(0.5, 0.3, 0.12))
	PieceUtil.add_mesh(self, PieceUtil.box(Vector3(0.72, 0.06, 0.5)), Color(0.95, 0.78, 0.25), Vector3(0, 0.1, 0))
	PieceUtil.add_mesh(self, PieceUtil.box(Vector3(0.12, 0.14, 0.02)), Color(0.95, 0.78, 0.25), Vector3(0, 0.03, 0.25))
	half_height = 0.21
	footprint = 0.45
	enable_contacts()
	return self


func _on_body_entered(body: Node) -> void:
	if armed and plundered_by < 0 and body is Disc and (body as Disc).side != side:
		plundered_by = (body as Disc).side
		triggered.emit(self, "chest")
