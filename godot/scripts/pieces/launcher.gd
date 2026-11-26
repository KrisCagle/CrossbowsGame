class_name Launcher
extends Node3D
## Visual-only crossbow / catapult placed beside the firing figure.

var _xbow: Node3D
var _cat: Node3D
var _arm: Node3D


func _init() -> void:
	var wood := Color(0.5, 0.33, 0.17)
	_xbow = Node3D.new()
	add_child(_xbow)
	PieceUtil.add_mesh(_xbow, PieceUtil.box(Vector3(0.9, 0.12, 0.14)), wood, Vector3(0, 0.45, 0))
	PieceUtil.add_mesh(_xbow, PieceUtil.box(Vector3(0.08, 0.1, 0.9)), wood.darkened(0.2), Vector3(0.35, 0.45, 0))
	PieceUtil.add_mesh(_xbow, PieceUtil.box(Vector3(0.1, 0.45, 0.1)), wood, Vector3(-0.1, 0.22, 0))
	_cat = Node3D.new()
	add_child(_cat)
	PieceUtil.add_mesh(_cat, PieceUtil.box(Vector3(0.9, 0.14, 0.6)), wood, Vector3(0, 0.12, 0))
	PieceUtil.add_mesh(_cat, PieceUtil.box(Vector3(0.12, 0.5, 0.5)), wood.darkened(0.15), Vector3(0.1, 0.4, 0))
	_arm = Node3D.new()
	_arm.position = Vector3(0.1, 0.6, 0)
	_cat.add_child(_arm)
	PieceUtil.add_mesh(_arm, PieceUtil.box(Vector3(0.9, 0.08, 0.1)), wood.lightened(0.1), Vector3(-0.4, 0, 0))
	PieceUtil.add_mesh(_arm, PieceUtil.cylinder(0.14, 0.1, 0.1), wood.darkened(0.3), Vector3(-0.85, 0.06, 0))
	visible = false


## Shows the launcher with its base at `pos` (y = the surface it stands on), facing horizontal direction `dir`.
func show_at(kind: String, pos: Vector3, dir: Vector3) -> void:
	visible = true
	_xbow.visible = kind == "crossbow"
	_cat.visible = kind == "catapult"
	global_position = pos
	if dir.length() > 0.01:
		rotation.y = atan2(-dir.z, dir.x)
	_arm.rotation.z = 0.0


func fire_anim() -> void:
	if _cat.visible:
		var tw := create_tween()
		tw.tween_property(_arm, "rotation:z", -1.6, 0.12)
		tw.tween_property(_arm, "rotation:z", 0.0, 0.4)
