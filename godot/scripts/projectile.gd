class_name Projectile
extends RigidBody2D
## A catapult stone.

const RADIUS := 16.0


func _init() -> void:
	var shape := CircleShape2D.new()
	shape.radius = RADIUS
	var cs := CollisionShape2D.new()
	cs.shape = shape
	add_child(cs)
	mass = 8.0
	continuous_cd = RigidBody2D.CCD_MODE_CAST_SHAPE
	linear_damp_mode = RigidBody2D.DAMP_MODE_REPLACE
	linear_damp = 0.0
	var pm := PhysicsMaterial.new()
	pm.friction = 0.6
	pm.bounce = 0.15
	physics_material_override = pm


func _draw() -> void:
	draw_circle(Vector2.ZERO, RADIUS, Color(0.36, 0.34, 0.31))
	draw_circle(Vector2(-5, -5), RADIUS * 0.35, Color(0.55, 0.52, 0.48))
	draw_arc(Vector2.ZERO, RADIUS, 0, TAU, 20, Color(0.15, 0.14, 0.13), 2.0)
