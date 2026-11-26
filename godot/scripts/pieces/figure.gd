class_name Figure
extends RigidBody3D
## A warrior or general. "Down" once it tips over or falls off the table.

var side := 0
var is_general := false
var down := false
var radius := 0.22
var height := 0.9
var _body_mat: StandardMaterial3D


func setup(p_side: int, general: bool, color: Color) -> Figure:
	side = p_side
	is_general = general
	if general:
		radius = 0.27
		height = 1.15
	var cs := CollisionShape3D.new()
	var shape := CylinderShape3D.new()
	shape.radius = radius
	shape.height = height
	cs.shape = shape
	add_child(cs)
	mass = 0.6 if general else 0.4
	physics_material_override = PieceUtil.physics(0.6)
	angular_damp = 0.5
	add_to_group("pieces")
	# Visuals: base, tabard body, head, helmet or crown.
	var base_h := 0.08
	PieceUtil.add_mesh(self, PieceUtil.cylinder(radius, radius, base_h), color.darkened(0.35),
		Vector3(0, -height / 2 + base_h / 2, 0))
	var body_h := height * 0.62
	var body := PieceUtil.add_mesh(self, PieceUtil.cylinder(radius * 0.7, radius * 0.95, body_h), color,
		Vector3(0, -height / 2 + base_h + body_h / 2, 0))
	_body_mat = body.material_override
	var head_r := radius * 0.62
	var head_y := -height / 2 + base_h + body_h + head_r * 0.9
	PieceUtil.add_mesh(self, PieceUtil.sphere(head_r), Color(0.95, 0.8, 0.66), Vector3(0, head_y, 0))
	if general:
		var gold := Color(1.0, 0.8, 0.2)
		PieceUtil.add_mesh(self, PieceUtil.cylinder(head_r * 0.95, head_r * 0.85, 0.12), gold,
			Vector3(0, head_y + head_r * 0.85, 0))
		for i in 5:
			var a := TAU * i / 5.0
			PieceUtil.add_mesh(self, PieceUtil.box(Vector3(0.05, 0.1, 0.05)), gold,
				Vector3(cos(a) * head_r * 0.85, head_y + head_r * 0.85 + 0.1, sin(a) * head_r * 0.85))
	else:
		PieceUtil.add_mesh(self, PieceUtil.cylinder(0.0, head_r * 1.15, head_r * 1.2), Color(0.6, 0.62, 0.66),
			Vector3(0, head_y + head_r * 0.75, 0))
	return self


func standing_y() -> float:
	return height / 2.0 + 0.01


func is_toppled() -> bool:
	return global_transform.basis.y.dot(Vector3.UP) < 0.5 or global_position.y < -1.0


func mark_down() -> void:
	if down:
		return
	down = true
	_body_mat.albedo_color = _body_mat.albedo_color.darkened(0.55)
