class_name GatePiece
extends CastlePiece
## A gate arch with a raised drawbridge filling the opening. lower() swings the bridge down outward,
## opening a gap in the wall that stones and marching figures can pass through.

const POST := Vector3(0.36, 1.2, 0.36)
const GAP := 0.84
const BRIDGE := Vector3(0.08, 1.0, 0.8)

var lowered := false
var _bridge_shape: CollisionShape3D
var _bridge_mesh: MeshInstance3D
var _pivot := Vector3(0.12, -0.55, 0)


func setup(p_side: int, color: Color) -> GatePiece:
	_base(p_side, "gate", 4.0)
	var off := GAP / 2 + POST.z / 2
	var lintel := Vector3(POST.x, 0.26, GAP + POST.z * 2)
	add_box_shape(POST, Vector3(0, 0, -off))
	add_box_shape(POST, Vector3(0, 0, off))
	add_box_shape(lintel, Vector3(0, POST.y / 2 + 0.13, 0))
	PieceUtil.add_mesh(self, PieceUtil.box(POST), color, Vector3(0, 0, -off))
	PieceUtil.add_mesh(self, PieceUtil.box(POST), color, Vector3(0, 0, off))
	PieceUtil.add_mesh(self, PieceUtil.box(lintel), color.darkened(0.15), Vector3(0, POST.y / 2 + 0.13, 0))
	_bridge_shape = add_box_shape(BRIDGE)
	_bridge_mesh = PieceUtil.add_mesh(self, PieceUtil.box(BRIDGE), Color(0.45, 0.3, 0.16))
	for i in 3:
		PieceUtil.add_mesh(_bridge_mesh, PieceUtil.box(Vector3(0.1, 0.05, 0.82)), Color(0.25, 0.25, 0.27),
			Vector3(0, -0.35 + i * 0.35, 0))
	_set_bridge(0.0)
	half_height = POST.y / 2
	footprint = 0.9
	return self


func _set_bridge(t: float) -> void:
	var a := -PI / 2 * t
	var b := Basis(Vector3(0, 0, 1), a)
	var center := _pivot + b * Vector3(0, BRIDGE.y / 2, 0)
	_bridge_shape.transform = Transform3D(b, center)
	_bridge_mesh.transform = Transform3D(b, center)


func lower() -> void:
	if lowered:
		return
	lowered = true
	sleeping = false
	var tw := create_tween()
	tw.tween_method(_set_bridge, 0.0, 1.0, 0.7).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
