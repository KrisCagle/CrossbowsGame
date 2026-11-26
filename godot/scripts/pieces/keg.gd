class_name KegPiece
extends CastlePiece
## A powder keg. Explodes when struck hard (or knocked over), blasting nearby pieces and other kegs.

var exploded := false


func setup(p_side: int) -> KegPiece:
	_base(p_side, "keg", 0.6)
	add_cylinder_shape(0.3, 0.55)
	PieceUtil.add_mesh(self, PieceUtil.cylinder(0.27, 0.27, 0.55), Color(0.55, 0.2, 0.14))
	for y in [-0.18, 0.18]:
		PieceUtil.add_mesh(self, PieceUtil.cylinder(0.3, 0.3, 0.05), Color(0.2, 0.2, 0.22), Vector3(0, y, 0))
	PieceUtil.add_mesh(self, PieceUtil.box(Vector3(0.2, 0.12, 0.02)), Color(0.95, 0.9, 0.6), Vector3(0, 0, 0.28))
	half_height = 0.275
	footprint = 0.35
	enable_contacts()
	return self


func _on_body_entered(body: Node) -> void:
	if not armed or exploded:
		return
	var rb := body as RigidBody3D
	if rb == null:
		return
	if (rb.linear_velocity - linear_velocity).length() > 3.5 or body is Disc:
		ignite()


func ignite() -> void:
	if exploded or not armed:
		return
	exploded = true
	triggered.emit(self, "keg")
