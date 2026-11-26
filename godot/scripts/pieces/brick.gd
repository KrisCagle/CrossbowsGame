class_name Brick
extends RigidBody3D
## A wall brick. Remembers where it was built so Mend can put it back.

const SIZE := Vector3(0.36, 0.45, 0.9)

var side := 0
var home := Transform3D()


func setup(p_side: int, color: Color) -> Brick:
	side = p_side
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = SIZE
	cs.shape = shape
	add_child(cs)
	mass = 0.8
	physics_material_override = PieceUtil.physics(0.8)
	PieceUtil.add_mesh(self, PieceUtil.box(SIZE), color)
	add_to_group("pieces")
	return self


func displaced() -> bool:
	return global_position.distance_to(home.origin) > 0.2 or \
		global_transform.basis.y.dot(Vector3.UP) < 0.95
