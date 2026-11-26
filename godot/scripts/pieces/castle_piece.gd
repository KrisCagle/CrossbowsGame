class_name CastlePiece
extends RigidBody3D
## Base for everything a side builds with. Subclasses add shapes, visuals and triggers.
## `armed` is false during fort setup so traps don't go off while building.

signal triggered(piece: CastlePiece, what: String)

var side := 0
var kind := ""
var armed := false
var home := Transform3D()
## Half the piece's height, used to rest it on a surface when placing.
var half_height := 0.25
## Rough footprint radius, used for "is there room here?" checks.
var footprint := 0.4


func _base(p_side: int, p_kind: String, p_mass: float, friction: float = 0.8) -> void:
	side = p_side
	kind = p_kind
	mass = p_mass
	physics_material_override = PieceUtil.physics(friction)
	add_to_group("pieces")
	add_to_group("castle")


func add_box_shape(size: Vector3, pos: Vector3 = Vector3.ZERO) -> CollisionShape3D:
	var cs := CollisionShape3D.new()
	var s := BoxShape3D.new()
	s.size = size
	cs.shape = s
	cs.position = pos
	add_child(cs)
	return cs


func add_cylinder_shape(r: float, h: float, pos: Vector3 = Vector3.ZERO) -> CollisionShape3D:
	var cs := CollisionShape3D.new()
	var s := CylinderShape3D.new()
	s.radius = r
	s.height = h
	cs.shape = s
	cs.position = pos
	add_child(cs)
	return cs


func displaced() -> bool:
	return global_position.distance_to(home.origin) > 0.2 or \
		global_transform.basis.y.dot(Vector3.UP) < 0.95


func is_toppled() -> bool:
	return global_transform.basis.y.dot(Vector3.UP) < 0.5 or global_position.y < -1.0


## Whether Mend can rebuild this piece.
func mendable() -> bool:
	return false


func enable_contacts() -> void:
	contact_monitor = true
	max_contacts_reported = 6
	body_entered.connect(_on_body_entered)


func _on_body_entered(_body: Node) -> void:
	pass
