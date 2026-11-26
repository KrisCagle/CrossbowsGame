class_name Tower
extends RigidBody3D
## The keep tower. If it falls, its side loses.

const RADIUS := 0.6
const HEIGHT := 2.4

var side := 0
var half_height := HEIGHT / 2
var footprint := RADIUS


func setup(p_side: int, color: Color, p_mass: float) -> Tower:
	side = p_side
	var cs := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = RADIUS
	shape.height = HEIGHT
	cs.shape = shape
	add_child(cs)
	mass = p_mass
	physics_material_override = PieceUtil.physics(0.8)
	add_to_group("pieces")
	var stone := Color(0.5, 0.49, 0.47)
	PieceUtil.add_mesh(self, PieceUtil.cylinder(RADIUS, RADIUS, HEIGHT, 20), stone)
	for i in 6:
		var a := TAU * i / 6.0
		var crenel := PieceUtil.add_mesh(self, PieceUtil.box(Vector3(0.28, 0.25, 0.18)), stone.darkened(0.1),
			Vector3(cos(a) * RADIUS * 0.85, HEIGHT / 2 + 0.12, sin(a) * RADIUS * 0.85))
		crenel.rotation.y = -a
	PieceUtil.add_mesh(self, PieceUtil.cylinder(0.025, 0.025, 0.9), Color(0.3, 0.22, 0.15),
		Vector3(0, HEIGHT / 2 + 0.45, 0))
	PieceUtil.add_mesh(self, PieceUtil.box(Vector3(0.45, 0.28, 0.03)), color,
		Vector3(0.24, HEIGHT / 2 + 0.75, 0))
	PieceUtil.add_mesh(self, PieceUtil.box(Vector3(0.36, 0.06, 0.36)), Color(0.15, 0.12, 0.1),
		Vector3(0, -HEIGHT / 2 + 0.6, RADIUS - 0.1))  # door
	return self


func is_toppled() -> bool:
	return global_transform.basis.y.dot(Vector3.UP) < 0.6 or global_position.y < -1.0
