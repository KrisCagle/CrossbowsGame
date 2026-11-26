class_name Block
extends RigidBody2D
## A fort building piece. Wood is light; stone is heavy.

var size := Vector2(50, 50)
var kind := "wood"
var fill := Color.GRAY


func setup(p_size: Vector2, p_kind: String) -> Block:
	size = p_size
	kind = p_kind
	var shape := RectangleShape2D.new()
	shape.size = size
	var cs := CollisionShape2D.new()
	cs.shape = shape
	add_child(cs)
	var pm := PhysicsMaterial.new()
	pm.friction = 0.9
	pm.bounce = 0.0
	physics_material_override = pm
	var area := size.x * size.y / 2500.0
	if kind == "stone":
		mass = area * 3.0
		fill = Color(0.58, 0.59, 0.63)
	else:
		mass = area * 1.0
		fill = Color(0.66, 0.45, 0.24)
	angular_damp = 1.0
	add_to_group("pieces")
	return self


func _draw() -> void:
	var r := Rect2(-size / 2.0, size)
	draw_rect(r, fill)
	if kind == "stone":
		draw_line(Vector2(-size.x / 2, 0), Vector2(size.x / 2, 0), fill.darkened(0.25), 2.0)
		draw_line(Vector2(0, -size.y / 2), Vector2(0, 0), fill.darkened(0.25), 2.0)
	else:
		var step := 10.0
		var y := -size.y / 2 + step
		while y < size.y / 2:
			draw_line(Vector2(-size.x / 2 + 3, y), Vector2(size.x / 2 - 3, y), fill.darkened(0.15), 1.0)
			y += step
	draw_rect(r, fill.darkened(0.5), false, 3.0)
