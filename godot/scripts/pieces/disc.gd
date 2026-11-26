class_name Disc
extends RigidBody3D
## Ammo: a flat stone disc fired by a crossbow or catapult.

var radius := 0.25
## Which side fired this stone.
var side := 0


func setup(heavy_mult: float) -> Disc:
	radius = 0.25 * (1.0 + (heavy_mult - 1.0) * 0.4)
	var cs := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = radius
	shape.height = 0.14
	cs.shape = shape
	add_child(cs)
	mass = 1.0 * heavy_mult
	continuous_cd = true
	# No air drag, so flight matches the aim preview and the AI's ballistic math.
	linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	linear_damp = 0.0
	physics_material_override = PieceUtil.physics(0.4, 0.1)
	PieceUtil.add_mesh(self, PieceUtil.cylinder(radius, radius, 0.14, 20), Color(0.3, 0.28, 0.26))
	PieceUtil.add_mesh(self, PieceUtil.cylinder(radius * 0.6, radius * 0.6, 0.145, 20), Color(0.45, 0.42, 0.38))
	add_to_group("pieces")
	add_to_group("discs")
	return self
