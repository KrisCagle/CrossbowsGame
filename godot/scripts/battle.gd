class_name Battle
extends Node3D
## One tabletop battle. Side 0 sits on the left (x < 0), side 1 on the right.
##
## Phases:
##  1. SETUP: each side starts from a default fort and must also place every piece left in its tray.
##     Pieces can be moved, rotated, or returned to the tray.
##  2. Turns: roll action dice and spend some: CATAPULT / CROSSBOW (fire from beside one of your
##     figures, never further forward), MARCH (move a figure, it can climb onto turrets/walls), MEND.
##
## Chain reactions: an enemy stone striking a SHIELD lowers that side's drawbridges; POWDER KEGS
## explode (and can set each other off); a toppled BANNER gives the other side +1 die next turn.
## A side loses when its tower topples, all of its figures are down, or an enemy stone touches its TREASURE.

signal finished(winner: int)

const HALF_X := 13.0
const HALF_Z := 7.0
const CAT_ANGLE := 0.8727  # 50 degrees
const CAT_MAX_SPEED := 21.0
const XBOW_MAX_SPEED := 20.0
const XBOW_LOFT := 1.6
const BASE_MOVE := 3.5
const MAX_DRAG := 380.0
const MIN_POWER := 0.12
const SETTLE_TIMEOUT := 7.0
const KEG_RADIUS := 2.6
const TEAM_COLORS := [Color(0.2, 0.42, 0.9), Color(0.85, 0.2, 0.18)]

enum S { SETUP, ROLLING, CHOOSE, PICK_FIGURE, AIM, PICK_DEST, RESOLVE, AI, OVER }

var armies: Array = []
var figures: Array = [[], []]
var castle: Array = [[], []]  # CastlePiece per side
var towers: Array = [null, null]
var trays: Array = [{}, {}]
var bonus_dice := [0, 0]
var current := 0
var state := S.SETUP
var setup_side := 0
var dice: Array = []  # [{face, used}]
var rerolls_left := 0
var actions_left := 0
var pending_die := -1
var selected: Figure = null
var aiming := false
var drag_start := Vector2.ZERO
var drag_now := Vector2.ZERO
var resolve_time := 0.0
var calm_time := 0.0
var turn_count := 0
var shots := 0
var rng := RandomNumberGenerator.new()
var gravity := 25.0

# setup editing
var edit_piece: RigidBody3D = null
var place_kind := ""
var place_rot := 0.0

var cam: Camera3D
var launcher: Launcher
var preview: Array[MeshInstance3D] = []
var dot_mat: StandardMaterial3D
var ring: MeshInstance3D

var hud_root: Control
var prompt_label: Label
var event_label: Label
var side_labels: Array = []
var battle_bar: HBoxContainer
var dice_box: HBoxContainer
var reroll_btn: Button
var end_btn: Button
var cancel_btn: Button
var setup_bar: VBoxContainer
var tray_box: HBoxContainer
var rotate_btn: Button
var return_btn: Button
var ready_btn: Button


func setup(p_armies: Array, seed_value: int) -> void:
	armies = p_armies
	rng.seed = seed_value


func _ready() -> void:
	gravity = float(ProjectSettings.get_setting("physics/3d/default_gravity"))
	_build_scene()
	for side in 2:
		_build_side(side)
	_build_hud()
	_begin_setup(0)


# ================================================================= scene

func _build_scene() -> void:
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.16, 0.13, 0.12)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.75, 0.72, 0.68)
	e.ambient_light_energy = 0.55
	env.environment = e
	add_child(env)

	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-55, -30, 0)
	sun.light_energy = 0.9
	sun.shadow_enabled = true
	add_child(sun)

	cam = Camera3D.new()
	cam.fov = 42.0
	add_child(cam)
	cam.position = Vector3(0, 17.5, 15.5)
	cam.look_at(Vector3(0, 0, 0.6))

	var table := StaticBody3D.new()
	table.physics_material_override = PieceUtil.physics(0.7)
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(HALF_X * 2, 1.0, HALF_Z * 2)
	cs.shape = shape
	cs.position.y = -0.5
	table.add_child(cs)
	PieceUtil.add_mesh(table, PieceUtil.box(Vector3(HALF_X * 2, 1.0, HALF_Z * 2)), Color(0.45, 0.3, 0.18),
		Vector3(0, -0.5, 0))
	PieceUtil.add_mesh(table, PieceUtil.box(Vector3(HALF_X * 2 + 0.6, 0.9, HALF_Z * 2 + 0.6)),
		Color(0.33, 0.21, 0.12), Vector3(0, -0.56, 0))
	add_child(table)
	for side in 2:
		PieceUtil.add_mesh(self, PieceUtil.box(Vector3(11.5, 0.02, HALF_Z * 2 - 1.0)),
			TEAM_COLORS[side].lerp(Color(0.25, 0.4, 0.22), 0.75), Vector3(_x(side, -7.0), 0.01, 0))
	PieceUtil.add_mesh(self, PieceUtil.box(Vector3(0.08, 0.021, HALF_Z * 2 - 1.0)), Color(0.85, 0.8, 0.6),
		Vector3(0, 0.011, 0))

	launcher = Launcher.new()
	add_child(launcher)
	dot_mat = StandardMaterial3D.new()
	dot_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dot_mat.albedo_color = Color(1, 1, 1, 0.85)
	dot_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	for i in 22:
		var d := MeshInstance3D.new()
		d.mesh = PieceUtil.sphere(0.09)
		d.material_override = dot_mat
		d.visible = false
		add_child(d)
		preview.append(d)
	ring = MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.95
	tm.outer_radius = 1.0
	ring.mesh = tm
	var ring_mat := StandardMaterial3D.new()
	ring_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring_mat.albedo_color = Color(1, 1, 0.6)
	ring.material_override = ring_mat
	ring.visible = false
	add_child(ring)


## Converts a side-local x (negative = toward that side's back edge) to world x.
func _x(side: int, local_x: float) -> float:
	return local_x if side == 0 else -local_x


func _local_x(side: int, world_x: float) -> float:
	return world_x if side == 0 else -world_x


func _forward(side: int) -> Vector3:
	return Vector3(1, 0, 0) if side == 0 else Vector3(-1, 0, 0)


func _side_basis(side: int, rot: float) -> Basis:
	return Basis(Vector3.UP, rot + (0.0 if side == 0 else PI))


func _build_side(side: int) -> void:
	var a: Dictionary = armies[side]
	var col: Color = TEAM_COLORS[side]
	var t := Tower.new().setup(side, col, float(a["tower_mass"]))
	t.position = Vector3(_x(side, -11.0), Tower.HEIGHT / 2 + 0.01, -1.8)
	add_child(t)
	towers[side] = t

	var leftover := {}
	var layout := Fort.default_layout(a["supply"], int(a["warriors"]), leftover)
	trays[side] = leftover
	for p in layout["pieces"]:
		var piece := _new_piece(p["kind"], side)
		var lp: Vector3 = p["pos"]
		piece.transform = Transform3D(_side_basis(side, p["rot"]),
			Vector3(_x(side, lp.x), lp.y + piece.half_height + 0.005, lp.z))
		add_child(piece)
	for f in layout["figures"]:
		var lp: Vector3 = f["pos"]
		var fig := Figure.new().setup(side, f["general"], col)
		fig.position = Vector3(_x(side, lp.x), lp.y + fig.standing_y(), lp.z)
		add_child(fig)
		figures[side].append(fig)


func _new_piece(kind: String, side: int) -> CastlePiece:
	var piece := Fort.make_piece(kind, side, bool(armies[side]["stone"]), TEAM_COLORS[side])
	piece.triggered.connect(_on_piece_triggered)
	castle[side].append(piece)
	return piece


# ================================================================= setup phase

func _begin_setup(side: int) -> void:
	state = S.SETUP
	setup_side = side
	edit_piece = null
	place_kind = ""
	place_rot = 0.0
	if armies[side]["ai"]:
		_ai_setup(side)
		_finish_setup_side()
		return
	_set_prompt("%s: build your fort. Tap a piece to move it, or pick one from the tray." % armies[side]["name"])
	_refresh_hud()


func _finish_setup_side() -> void:
	edit_piece = null
	place_kind = ""
	ring.visible = false
	if setup_side == 0:
		_begin_setup(1)
		return
	# Both sides built: let everything settle, then arm traps and record wall positions for Mend.
	state = S.ROLLING
	_set_prompt("To battle!")
	_refresh_hud()
	_later(1.2, _start_battle)


func _start_battle() -> void:
	for side in 2:
		for p in castle[side]:
			var piece: CastlePiece = p
			piece.home = piece.global_transform
			piece.armed = true
	current = 0
	_start_turn()


func _tray_count(side: int) -> int:
	var n := 0
	for k in trays[side].keys():
		n += int(trays[side][k])
	return n


func _on_tray_pressed(kind: String) -> void:
	if state != S.SETUP or int(trays[setup_side].get(kind, 0)) <= 0:
		return
	edit_piece = null
	place_kind = kind
	ring.visible = false
	_set_prompt("Tap where to place the %s (on the table or on top of a piece, your side only)" % Fort.LABELS[kind])
	_refresh_hud()


func _on_rotate() -> void:
	if state != S.SETUP:
		return
	place_rot = fmod(place_rot + PI / 2, TAU)
	if edit_piece != null:
		var t := edit_piece.global_transform
		var b := Basis(Vector3.UP, PI / 2) * t.basis
		if _fits(edit_piece, Transform3D(b, t.origin), [edit_piece.get_rid()]):
			PieceUtil.teleport(edit_piece, Transform3D(b, t.origin))
		else:
			_set_prompt("No room to turn it here")


func _on_return() -> void:
	if state != S.SETUP or edit_piece == null or not (edit_piece is CastlePiece):
		return
	var piece: CastlePiece = edit_piece
	trays[setup_side][piece.kind] = int(trays[setup_side].get(piece.kind, 0)) + 1
	castle[setup_side].erase(piece)
	piece.queue_free()
	edit_piece = null
	ring.visible = false
	_wake_all()
	_set_prompt("Returned to the tray")
	_refresh_hud()


func _on_ready_pressed() -> void:
	if state != S.SETUP:
		return
	if _tray_count(setup_side) > 0:
		_set_prompt("Place every piece in your tray first (%d left)" % _tray_count(setup_side))
		return
	_finish_setup_side()


func _setup_press(pos: Vector2) -> void:
	var hit := _ray_hit(pos, [] if edit_piece == null else [edit_piece.get_rid()])
	if hit.is_empty():
		return
	var col: Object = hit["collider"]
	# Nothing in hand: tap one of your pieces to pick it up.
	if edit_piece == null and place_kind == "":
		if _is_own_movable(col):
			_select_for_edit(col)
		return
	var n: Vector3 = hit["normal"]
	if n.y < 0.6:
		_set_prompt("Place it on a flat surface")
		return
	var point: Vector3 = hit["position"]
	if not _in_own_half(setup_side, point, 0.5):
		_set_prompt("You can only build on your own side")
		return
	if place_kind != "":
		var piece := Fort.make_piece(place_kind, setup_side, bool(armies[setup_side]["stone"]), TEAM_COLORS[setup_side])
		var t := Transform3D(_side_basis(setup_side, place_rot), point + Vector3(0, piece.half_height + 0.02, 0))
		if not _fits(piece, t, []):
			piece.free()
			_set_prompt("No room there")
			return
		piece.triggered.connect(_on_piece_triggered)
		castle[setup_side].append(piece)
		piece.transform = t
		add_child(piece)
		trays[setup_side][place_kind] = int(trays[setup_side][place_kind]) - 1
		if int(trays[setup_side][place_kind]) <= 0:
			place_kind = ""
		var left := _tray_count(setup_side)
		_set_prompt("Placed. %d piece%s left in the tray" % [left, "" if left == 1 else "s"])
	else:
		var half := _half_height_of(edit_piece)
		var t2 := Transform3D(edit_piece.global_transform.basis, point + Vector3(0, half + 0.02, 0))
		if not _fits(edit_piece, t2, [edit_piece.get_rid()]):
			_set_prompt("No room there")
			return
		PieceUtil.teleport(edit_piece, t2)
		edit_piece = null
		ring.visible = false
		_set_prompt("Moved. Tap another piece, or Ready! when done")
	_wake_all()
	_refresh_hud()


func _is_own_movable(col: Object) -> bool:
	if col is CastlePiece or col is Figure or col is Tower:
		return col.side == setup_side
	return false


func _select_for_edit(body: RigidBody3D) -> void:
	edit_piece = body
	place_kind = ""
	var r := _footprint_of(body) + 0.25
	ring.scale = Vector3(r, 1, r)
	ring.global_position = Vector3(body.global_position.x, 0.04, body.global_position.z)
	ring.visible = true
	_set_prompt("Tap where to put it (or Deselect)")
	_refresh_hud()


func _half_height_of(body: RigidBody3D) -> float:
	if body is Figure:
		return (body as Figure).height / 2
	return float(body.get("half_height"))


func _footprint_of(body: RigidBody3D) -> float:
	if body is Figure:
		return (body as Figure).radius
	return float(body.get("footprint"))


func _in_own_half(side: int, p: Vector3, margin: float) -> bool:
	var lx := _local_x(side, p.x)
	return lx < -1.0 and lx > -HALF_X + margin and absf(p.z) < HALF_Z - margin


## True if `body`'s collision shapes would not overlap any other body at transform `t`.
func _fits(body: RigidBody3D, t: Transform3D, exclude: Array) -> bool:
	var space := get_world_3d().direct_space_state
	for c in body.get_children():
		var cs := c as CollisionShape3D
		if cs == null:
			continue
		var q := PhysicsShapeQueryParameters3D.new()
		q.shape = cs.shape
		q.transform = t * cs.transform
		q.exclude = exclude
		q.margin = -0.01
		for hit in space.intersect_shape(q, 4):
			if hit["collider"] is RigidBody3D:
				return false
	return true


func _ai_setup(side: int) -> void:
	# Default fort is already up; put any leftover tray pieces somewhere sensible at the back.
	for kind in trays[side].keys():
		while int(trays[side][kind]) > 0:
			var placed := false
			for attempt in 40:
				var lx := rng.randf_range(-12.3, -7.4)
				var z := rng.randf_range(-5.8, 5.8)
				if kind == "keg":
					lx = rng.randf_range(-12.4, -11.6)
					z = (1.0 if rng.randf() < 0.5 else -1.0) * rng.randf_range(4.8, 5.9)
				var piece := Fort.make_piece(kind, side, bool(armies[side]["stone"]), TEAM_COLORS[side])
				var t := Transform3D(_side_basis(side, 0.0), Vector3(_x(side, lx), piece.half_height + 0.02, z))
				if _fits(piece, t, []):
					piece.triggered.connect(_on_piece_triggered)
					castle[side].append(piece)
					piece.transform = t
					add_child(piece)
					placed = true
					break
				piece.free()
			trays[side][kind] = int(trays[side][kind]) - 1
			if not placed:
				break


# ================================================================= turn flow

func _start_turn() -> void:
	if state == S.OVER:
		return
	turn_count += 1
	var a: Dictionary = armies[current]
	actions_left = int(a["actions"])
	rerolls_left = int(a["rerolls"])
	var n := int(a["dice_count"])
	if _general_down(current):
		n = maxi(2, n - 1)
	n += bonus_dice[current]
	if bonus_dice[current] > 0:
		_event("%s: +%d bonus die from captured banners!" % [a["name"], bonus_dice[current]])
	bonus_dice[current] = 0
	dice = []
	for i in n:
		dice.append({"face": Dice.CATAPULT, "used": false})
	_roll_unused()


func _roll_unused() -> void:
	state = S.ROLLING
	var faces: Array = armies[current]["faces"]
	for d in dice:
		if not d["used"]:
			d["face"] = Dice.roll(rng, faces)
	_set_prompt("%s rolls the dice…" % armies[current]["name"])
	_animate_dice_roll()
	_later(0.7, _after_roll)


func _after_roll() -> void:
	if state == S.OVER:
		return
	if armies[current]["ai"]:
		state = S.AI
		_set_prompt("%s is plotting…" % armies[current]["name"])
		_refresh_hud()
		_later(0.6, _ai_step)
	else:
		_enter_choose()


func _enter_choose() -> void:
	state = S.CHOOSE
	pending_die = -1
	selected = null
	ring.visible = false
	launcher.visible = false
	_hide_preview()
	_set_prompt("%s: tap a die to use it (%d action%s left)" % [armies[current]["name"], actions_left,
		"" if actions_left == 1 else "s"])
	_refresh_hud()


func _use_die(i: int) -> void:
	if state != S.CHOOSE or i < 0 or i >= dice.size() or dice[i]["used"] or actions_left <= 0:
		return
	pending_die = i
	var face: String = dice[i]["face"]
	match face:
		Dice.CATAPULT:
			state = S.PICK_FIGURE
			_set_prompt("Tap one of your standing figures to fire the catapult from")
		Dice.CROSSBOW:
			state = S.PICK_FIGURE
			_set_prompt("Crossbows shoot LOW: pick a figure in front of your wall or up on a turret")
		Dice.MARCH:
			state = S.PICK_FIGURE
			_set_prompt("Tap a figure to march")
		Dice.MEND:
			var n := _do_mend(current)
			_set_prompt("Rebuilt %d piece%s" % [n, "" if n == 1 else "s"])
			_begin_resolve()
	_refresh_hud()


func _consume_die() -> void:
	if pending_die >= 0 and pending_die < dice.size():
		dice[pending_die]["used"] = true
	pending_die = -1
	actions_left -= 1
	var any_unused := false
	for d in dice:
		if not d["used"]:
			any_unused = true
	if actions_left <= 0 or not any_unused:
		_end_turn()
	elif armies[current]["ai"]:
		state = S.AI
		_refresh_hud()
		_later(0.5, _ai_step)
	else:
		_enter_choose()


func _end_turn() -> void:
	if state == S.OVER:
		return
	launcher.visible = false
	ring.visible = false
	_hide_preview()
	current = 1 - current
	_start_turn()


func _general_down(side: int) -> bool:
	for f in figures[side]:
		if f.is_general:
			return f.down
	return true


# ================================================================= actions

func _figure_base_y(fig: Figure) -> float:
	return fig.global_position.y - fig.height / 2


func _launch_point(face: String, fig: Figure) -> Vector3:
	var fwd := _forward(fig.side)
	var lateral := Vector3(0, 0, 0.6 if fig.global_position.z < 2.5 else -0.6)
	var p := fig.global_position - fwd * 0.45 + lateral
	p.y = _figure_base_y(fig) + (1.25 if face == Dice.CATAPULT else 0.55)
	return p


func _launcher_base(face: String, fig: Figure, dir: Vector3) -> Vector3:
	var p := _launch_point(face, fig) - dir.normalized() * 0.4
	p.y = _figure_base_y(fig)
	return p


func fire(fig: Figure, face: String, vel: Vector3) -> void:
	var a: Dictionary = armies[fig.side]
	var d := Disc.new().setup(float(a["ammo_mass"]))
	d.side = fig.side
	add_child(d)
	var p := _launch_point(face, fig)
	PieceUtil.teleport(d, Transform3D(Basis(), p))
	d.linear_velocity = vel
	var flat := Vector3(vel.x, 0, vel.z)
	launcher.show_at(face, _launcher_base(face, fig, flat), flat)
	launcher.fire_anim()
	shots += 1
	_hide_preview()
	_begin_resolve()


## Moves a figure so it stands on `surface` (a point on the table or on top of a piece).
func march(fig: Figure, surface: Vector3) -> bool:
	if not _march_valid(fig, surface):
		return false
	PieceUtil.teleport(fig, Transform3D(Basis(), surface + Vector3(0, fig.standing_y(), 0)))
	ring.visible = false
	_begin_resolve()
	return true


func _move_range(side: int) -> float:
	return BASE_MOVE * float(armies[side]["move_mult"])


func _march_valid(fig: Figure, surface: Vector3) -> bool:
	var flat := Vector2(surface.x - fig.global_position.x, surface.z - fig.global_position.z)
	if flat.length() > _move_range(fig.side) + 0.01:
		return false
	if not _in_own_half(fig.side, surface, 0.6):
		return false
	return _fits(fig, Transform3D(Basis(), surface + Vector3(0, fig.standing_y() + 0.01, 0)), [fig.get_rid()])


func _do_mend(side: int) -> int:
	var fixed := 0
	var list: Array = castle[side].filter(func(p: CastlePiece) -> bool:
		return is_instance_valid(p) and p.mendable() and p.displaced())
	list.sort_custom(func(a: CastlePiece, b: CastlePiece) -> bool: return a.home.origin.y < b.home.origin.y)
	for p in list:
		if fixed >= 2:
			break
		var piece: CastlePiece = p
		if not _fits(piece, piece.home, [piece.get_rid()]):
			continue
		PieceUtil.teleport(piece, piece.home)
		fixed += 1
	return fixed


# ================================================================= chain reactions

func _on_piece_triggered(piece: CastlePiece, what: String) -> void:
	match what:
		"shield":
			var lowered := false
			for p in castle[piece.side]:
				if p is GatePiece and is_instance_valid(p) and not p.lowered:
					p.lower()
					lowered = true
			if lowered:
				_event("Shield struck! %s's drawbridge drops!" % armies[piece.side]["name"])
			else:
				_event("Shield struck!")
		"keg":
			_explode.call_deferred(piece)
		"chest":
			_event("%s's treasure is plundered!" % armies[piece.side]["name"])


func _explode(keg: CastlePiece) -> void:
	if not is_instance_valid(keg):
		return
	var center := keg.global_position
	castle[keg.side].erase(keg)
	keg.remove_from_group("pieces")
	keg.queue_free()
	_event("BOOM! A powder keg explodes!")
	_flash(center)
	for n in get_tree().get_nodes_in_group("pieces"):
		var b := n as RigidBody3D
		if b == null or b == keg or b.freeze:
			continue
		var d := b.global_position - center
		var dist := d.length()
		if dist > KEG_RADIUS:
			continue
		var falloff := 1.0 - dist / KEG_RADIUS
		var dir := Vector3(d.x, 0, d.z).normalized() if Vector2(d.x, d.z).length() > 0.05 else Vector3.ZERO
		b.sleeping = false
		b.apply_central_impulse((dir * 7.0 + Vector3.UP * 4.0) * falloff * b.mass)
		b.apply_torque_impulse(Vector3(rng.randf_range(-1, 1), 0, rng.randf_range(-1, 1)) * falloff * b.mass)
		if b is KegPiece and b.armed and not b.exploded:
			var other: KegPiece = b
			_later(0.15, other.ignite)
	if state == S.RESOLVE:
		calm_time = 0.0


func _flash(at: Vector3) -> void:
	var light := OmniLight3D.new()
	light.light_color = Color(1, 0.7, 0.3)
	light.light_energy = 6.0
	light.omni_range = 6.0
	add_child(light)
	light.global_position = at + Vector3(0, 0.6, 0)
	var ball := MeshInstance3D.new()
	ball.mesh = PieceUtil.sphere(0.5)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(1, 0.75, 0.3, 0.8)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ball.material_override = m
	add_child(ball)
	ball.global_position = at
	var tw := create_tween().set_parallel(true)
	tw.tween_property(ball, "scale", Vector3.ONE * 5.0, 0.35)
	tw.tween_property(m, "albedo_color:a", 0.0, 0.35)
	tw.tween_property(light, "light_energy", 0.0, 0.5)
	tw.chain().tween_callback(ball.queue_free)
	tw.chain().tween_callback(light.queue_free)


# ================================================================= resolving

func _begin_resolve() -> void:
	state = S.RESOLVE
	resolve_time = 0.0
	calm_time = 0.0
	_wake_all()
	_refresh_hud()


func _wake_all() -> void:
	for n in get_tree().get_nodes_in_group("pieces"):
		(n as RigidBody3D).sleeping = false


func _physics_process(delta: float) -> void:
	for n in get_tree().get_nodes_in_group("pieces"):
		var b := n as RigidBody3D
		if b != null and not b.freeze and b.global_position.y < -4.0:
			b.freeze = true  # fell off the table
	if state != S.RESOLVE:
		return
	resolve_time += delta
	var moving := false
	for n in get_tree().get_nodes_in_group("pieces"):
		var b := n as RigidBody3D
		if b == null or b.freeze or b.is_queued_for_deletion():
			continue
		if not b.sleeping and (b.linear_velocity.length() > 0.2 or b.angular_velocity.length() > 0.6):
			moving = true
	_check_downs()
	calm_time = 0.0 if moving else calm_time + delta
	if (resolve_time > 0.6 and calm_time > 0.45) or resolve_time > SETTLE_TIMEOUT:
		_after_action()


func _check_downs() -> void:
	for side in 2:
		for f in figures[side]:
			var fig: Figure = f
			if not fig.down and fig.is_toppled():
				fig.mark_down()
		for p in castle[side]:
			if not is_instance_valid(p) or not p.armed:
				continue
			if p is FlagPiece and not p.fallen and p.is_toppled():
				p.fallen = true
				bonus_dice[1 - side] += 1
				_event("%s's banner falls! %s gets +1 die next turn" % [armies[side]["name"],
					armies[1 - side]["name"]])
			elif p is KegPiece and not p.exploded and p.is_toppled():
				p.ignite()
	_refresh_sides()


func _after_action() -> void:
	_check_downs()
	for d in get_tree().get_nodes_in_group("discs"):
		var disc: Disc = d
		disc.remove_from_group("pieces")
		disc.remove_from_group("discs")
		var tw := disc.create_tween()
		tw.tween_interval(0.3)
		tw.tween_property(disc, "scale", Vector3(0.01, 0.01, 0.01), 0.25)
		tw.tween_callback(disc.queue_free)
	launcher.visible = false
	var lost := [_has_lost(0), _has_lost(1)]
	if lost[0] or lost[1]:
		var winner := current if lost[1 - current] else 1 - current
		_game_over(winner)
		return
	state = S.CHOOSE  # placeholder so _consume_die can transition
	_consume_die()


func _chest_plundered(side: int) -> bool:
	for p in castle[side]:
		if p is ChestPiece and is_instance_valid(p) and p.plundered_by >= 0:
			return true
	return false


func _has_lost(side: int) -> bool:
	if (towers[side] as Tower).is_toppled() or _chest_plundered(side):
		return true
	for f in figures[side]:
		if not f.down:
			return false
	return true


func _game_over(winner: int) -> void:
	state = S.OVER
	_hide_preview()
	var loser := 1 - winner
	var why := "army routed"
	if (towers[loser] as Tower).is_toppled():
		why = "tower fell"
	elif _chest_plundered(loser):
		why = "treasure plundered"
	_set_prompt("%s wins! (%s's %s)" % [armies[winner]["name"], armies[loser]["name"], why])
	_refresh_hud()
	_later(1.6, func() -> void: finished.emit(winner))


# ================================================================= input

func _ray_hit(screen_pos: Vector2, exclude: Array = []) -> Dictionary:
	var from := cam.project_ray_origin(screen_pos)
	var to := from + cam.project_ray_normal(screen_pos) * 200.0
	var q := PhysicsRayQueryParameters3D.create(from, to)
	q.exclude = exclude
	return get_world_3d().direct_space_state.intersect_ray(q)


func _table_point(screen_pos: Vector2) -> Variant:
	var from := cam.project_ray_origin(screen_pos)
	var dir := cam.project_ray_normal(screen_pos)
	return Plane(Vector3.UP, 0.0).intersects_ray(from, dir)


func _figure_at(screen_pos: Vector2) -> Figure:
	var hit := _ray_hit(screen_pos)
	if hit.has("collider") and hit["collider"] is Figure and not hit["collider"].down:
		return hit["collider"]
	# Forgiving touch: nearest own standing figure to the table point.
	var p: Variant = _table_point(screen_pos)
	if p == null:
		return null
	var best: Figure = null
	var best_d := 0.9
	for f in figures[current]:
		var fig: Figure = f
		var d := Vector2(fig.global_position.x - p.x, fig.global_position.z - p.z).length()
		if d < best_d and not fig.down:
			best = fig
			best_d = d
	return best


func _unhandled_input(event: InputEvent) -> void:
	if armies.is_empty():
		return
	if state == S.SETUP:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
			_setup_press(event.position)
		return
	if armies[current]["ai"]:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_on_press(event.position)
		else:
			_on_release(event.position)
	elif event is InputEventMouseMotion and aiming:
		drag_now = event.position
		_update_preview()


func _on_press(pos: Vector2) -> void:
	match state:
		S.PICK_FIGURE:
			var f := _figure_at(pos)
			if f == null or f.side != current or f.down:
				_set_prompt("Pick one of YOUR standing figures")
				return
			selected = f
			var face: String = dice[pending_die]["face"]
			if face == Dice.MARCH:
				state = S.PICK_DEST
				var r := _move_range(current)
				ring.scale = Vector3(r, 1, r)
				ring.global_position = Vector3(f.global_position.x, 0.03, f.global_position.z)
				ring.visible = true
				_set_prompt("Tap where to march: inside the ring, on your side (it can climb onto turrets and walls)")
			else:
				state = S.AIM
				launcher.show_at(face, _launcher_base(face, f, _forward(current)), _forward(current))
				_set_prompt("Drag back anywhere and release to fire")
		S.AIM:
			aiming = true
			drag_start = pos
			drag_now = pos
		S.PICK_DEST:
			var hit := _ray_hit(pos, [selected.get_rid()])
			if hit.is_empty() or (hit["normal"] as Vector3).y < 0.6 or not march(selected, hit["position"]):
				_set_prompt("Can't march there. Stay inside the ring, on your side, in a clear spot")
				return
			_set_prompt("")


func _on_release(pos: Vector2) -> void:
	if state != S.AIM or not aiming:
		return
	aiming = false
	drag_now = pos
	var face: String = dice[pending_die]["face"]
	var v := _aim_velocity(face, current)
	if v == Vector3.ZERO:
		_hide_preview()
		_set_prompt("Pull back farther to fire")
		return
	fire(selected, face, v)


func _aim_velocity(face: String, side: int) -> Vector3:
	var d := drag_now - drag_start
	var power := clampf(d.length() / MAX_DRAG, 0.0, 1.0)
	if power < MIN_POWER:
		return Vector3.ZERO
	var right := cam.global_transform.basis.x
	right.y = 0
	right = right.normalized()
	var fwd := -cam.global_transform.basis.z
	fwd.y = 0
	fwd = fwd.normalized()
	var dir := (-right * d.x + fwd * d.y).normalized()
	if face == Dice.CATAPULT:
		var s := power * CAT_MAX_SPEED
		return dir * cos(CAT_ANGLE) * s + Vector3.UP * sin(CAT_ANGLE) * s
	var xs := power * XBOW_MAX_SPEED * float(armies[side]["xbow_mult"])
	return dir * xs + Vector3.UP * XBOW_LOFT


## True if a crossbow shot from p0 with velocity v would first hit one of `side`'s own pieces.
func _xbow_blocked(side: int, p0: Vector3, v: Vector3, exclude: Array) -> bool:
	var space := get_world_3d().direct_space_state
	var prev := p0
	var t := 0.0
	while t < 0.4:
		t += 0.04
		var p := p0 + v * t + Vector3(0, -0.5 * gravity * t * t, 0)
		var q := PhysicsRayQueryParameters3D.create(prev, p)
		q.exclude = exclude
		var hit := space.intersect_ray(q)
		if not hit.is_empty():
			var col: Object = hit["collider"]
			if col is CastlePiece or col is Figure or col is Tower:
				return col.side == side
			return false
		prev = p
	return false


func _update_preview() -> void:
	if state != S.AIM or selected == null:
		return
	var face: String = dice[pending_die]["face"]
	var v := _aim_velocity(face, current)
	if v == Vector3.ZERO:
		_hide_preview()
		return
	var p0 := _launch_point(face, selected)
	var flat := Vector3(v.x, 0, v.z)
	launcher.show_at(face, _launcher_base(face, selected, flat), flat)
	var span := (2.0 * v.y / gravity) * 0.45 if face == Dice.CATAPULT else 0.3
	var blocked := face == Dice.CROSSBOW and _xbow_blocked(current, p0, v, [selected.get_rid()])
	dot_mat.albedo_color = Color(1, 0.25, 0.2, 0.9) if blocked else Color(1, 1, 1, 0.85)
	for i in preview.size():
		var t := span * float(i + 1) / preview.size()
		var p := p0 + v * t + Vector3(0, -0.5 * gravity * t * t, 0)
		preview[i].global_position = p
		preview[i].visible = p.y > 0.0
	var pct := int(round(clampf((drag_now - drag_start).length() / MAX_DRAG, 0, 1) * 100))
	if blocked:
		_set_prompt("Power %d%%: BLOCKED by your own pieces! Cancel and march forward or climb a turret" % pct)
	else:
		_set_prompt("Power %d%%: release to fire" % pct)


func _hide_preview() -> void:
	for d in preview:
		d.visible = false


func _on_cancel() -> void:
	if state == S.SETUP:
		edit_piece = null
		place_kind = ""
		ring.visible = false
		_set_prompt("Tap a piece to move it, or pick one from the tray")
		_refresh_hud()
	elif state in [S.PICK_FIGURE, S.AIM, S.PICK_DEST]:
		aiming = false
		_enter_choose()


func _on_reroll() -> void:
	if state == S.CHOOSE and rerolls_left > 0:
		rerolls_left -= 1
		_roll_unused()


func _on_end_turn() -> void:
	if state == S.CHOOSE:
		_end_turn()


# ================================================================= AI

func _ai_step() -> void:
	if state != S.AI:
		return
	var best := -1
	var best_score := 0.0
	var shooter := _ai_clear_shooter()
	for i in dice.size():
		if dice[i]["used"]:
			continue
		var score := 0.0
		match dice[i]["face"]:
			Dice.CATAPULT: score = 10.0
			Dice.CROSSBOW: score = 9.0 if shooter != null else 0.0
			Dice.MARCH: score = 6.0 if shooter == null else 1.5
			Dice.MEND: score = 5.0 if _displaced_count(current) > 0 else 0.0
		if score > best_score:
			best_score = score
			best = i
	if best < 0:
		if rerolls_left > 0:
			rerolls_left -= 1
			_roll_unused()
		else:
			_end_turn()
		return
	pending_die = best
	_refresh_hud()
	var face: String = dice[best]["face"]
	match face:
		Dice.CATAPULT:
			var fig := _ai_pick_figure(false)
			_ai_fire_after_aim(fig, face, _ai_catapult_velocity(fig))
		Dice.CROSSBOW:
			_ai_fire_after_aim(shooter, face, _ai_crossbow_velocity(shooter))
		Dice.MARCH:
			if not _ai_march():
				_begin_resolve()  # nothing sensible to do; spend the die
		Dice.MEND:
			_do_mend(current)
			_begin_resolve()


func _ai_fire_after_aim(fig: Figure, face: String, v: Vector3) -> void:
	var flat := Vector3(v.x, 0, v.z)
	launcher.show_at(face, _launcher_base(face, fig, flat), flat)
	_set_prompt("%s fires the %s!" % [armies[current]["name"], face])
	_later(0.7, func() -> void:
		if state == S.AI and is_instance_valid(fig):
			fire(fig, face, v))


func _noise() -> float:
	return float(armies[current].get("ai_noise", 4.0))


func _ai_pick_figure(frontmost: bool) -> Figure:
	var best: Figure = null
	for f in figures[current]:
		var fig: Figure = f
		if fig.down:
			continue
		if best == null:
			best = fig
		elif frontmost == (fig.global_position.x * _forward(current).x > best.global_position.x * _forward(current).x):
			best = fig
	return best


func _ai_target() -> Node3D:
	var enemy := 1 - current
	var alive: Array = figures[enemy].filter(func(f: Figure) -> bool: return not f.down)
	var r := rng.randf()
	if r < 0.06:
		for p in castle[enemy]:
			if p is ChestPiece and is_instance_valid(p):
				return p
	if r < 0.16:
		for p in castle[enemy]:
			if p is ShieldPiece and is_instance_valid(p) and not p.spent:
				return p
	if r < 0.26:
		# A keg sitting close to enemy pieces is a juicy target.
		for p in castle[enemy]:
			if p is KegPiece and is_instance_valid(p) and not p.exploded:
				for f in alive:
					if f.global_position.distance_to(p.global_position) < KEG_RADIUS:
						return p
	if r < 0.45:
		return towers[enemy]
	for f in alive:
		if f.is_general and r < 0.72:
			return f
	if alive.is_empty():
		return towers[enemy]
	return alive[rng.randi() % alive.size()]


func _ai_catapult_velocity(fig: Figure) -> Vector3:
	var p0 := _launch_point(Dice.CATAPULT, fig)
	var target := _ai_target()
	var tp := target.global_position
	var flat := Vector3(tp.x - p0.x, 0, tp.z - p0.z)
	var dist := flat.length()
	var dir := flat.normalized().rotated(Vector3.UP, deg_to_rad(rng.randfn(0.0, _noise() * 0.4)))
	var drop := p0.y - (tp.y + 0.2)
	var c := cos(CAT_ANGLE)
	var denom := 2.0 * c * c * (drop + dist * tan(CAT_ANGLE))
	var s := CAT_MAX_SPEED if denom <= 0.0 else sqrt(gravity * dist * dist / denom)
	s = minf(s * (1.0 + rng.randfn(0.0, _noise() * 0.004)), CAT_MAX_SPEED)
	return dir * c * s + Vector3.UP * sin(CAT_ANGLE) * s


func _ai_crossbow_velocity(fig: Figure) -> Vector3:
	var p0 := _launch_point(Dice.CROSSBOW, fig)
	var target := _ai_line_target(fig)
	var flat := Vector3(target.x - p0.x, 0, target.z - p0.z).normalized()
	flat = flat.rotated(Vector3.UP, deg_to_rad(rng.randfn(0.0, _noise() * 0.3)))
	var s := XBOW_MAX_SPEED * float(armies[current]["xbow_mult"]) * clampf(0.85 + rng.randfn(0, 0.05), 0.6, 1.0)
	return flat * s + Vector3.UP * XBOW_LOFT


## A standing figure with a clear low line of fire at an enemy piece, or null.
func _ai_clear_shooter() -> Figure:
	for f in figures[current]:
		var fig: Figure = f
		if fig.down:
			continue
		if _ai_line_target(fig) != Vector3.INF:
			return fig
	return null


func _ai_line_target(fig: Figure) -> Vector3:
	var p0 := _launch_point(Dice.CROSSBOW, fig)
	var enemy := 1 - current
	var space := get_world_3d().direct_space_state
	for f in figures[enemy]:
		var target: Figure = f
		if target.down:
			continue
		var tp := target.global_position
		var q := PhysicsRayQueryParameters3D.create(p0, tp)
		q.exclude = [fig.get_rid()]
		var hit := space.intersect_ray(q)
		if hit.is_empty():
			continue
		var col: Object = hit["collider"]
		var hit_side := -1
		if col is Figure or col is CastlePiece or col is Tower:
			hit_side = col.side
		if hit_side == enemy:
			return tp
	return Vector3.INF


func _ai_march() -> bool:
	# Step a ground-level warrior forward past our own wall so it can use the crossbow.
	var fig: Figure = null
	for f in figures[current]:
		if not f.down and not f.is_general and _figure_base_y(f) < 0.3:
			fig = f
			break
	if fig == null:
		return false
	var r := _move_range(current)
	for attempt in 12:
		var local_x := clampf(Fort.WALL_X + 1.2 + rng.randf() * 1.5, -HALF_X, -1.2)
		var dest := Vector3(_x(current, local_x), 0, clampf(fig.global_position.z + rng.randf_range(-2, 2), -5.5, 5.5))
		var flat := Vector3(dest.x - fig.global_position.x, 0, dest.z - fig.global_position.z)
		if flat.length() > r:
			dest = fig.global_position + flat.normalized() * (r - 0.05)
			dest.y = 0
		if march(fig, dest):
			_set_prompt("%s marches a warrior forward" % armies[current]["name"])
			return true
	return false


func _displaced_count(side: int) -> int:
	var n := 0
	for p in castle[side]:
		if is_instance_valid(p) and p.mendable() and p.displaced():
			n += 1
	return n


# ================================================================= HUD

func _later(sec: float, cb: Callable) -> void:
	var tw := create_tween()
	tw.tween_interval(sec)
	tw.tween_callback(cb)


func _label(parent: Control, text: String, size: int) -> Label:
	var l := Label.new()
	l.text = text
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	l.add_theme_constant_override("outline_size", 8)
	parent.add_child(l)
	return l


func _small_button(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(200, 96)
	b.add_theme_font_size_override("font_size", 32)
	b.pressed.connect(cb)
	return b


func _build_hud() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	hud_root = Control.new()
	hud_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	hud_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(hud_root)

	for side in 2:
		var l := _label(hud_root, "", 32)
		l.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
		l.offset_top = 16
		l.offset_left = 36
		l.offset_right = -36
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if side == 0 else HORIZONTAL_ALIGNMENT_RIGHT
		l.add_theme_color_override("font_color", TEAM_COLORS[side].lightened(0.45))
		side_labels.append(l)

	prompt_label = _label(hud_root, "", 36)
	prompt_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	prompt_label.offset_top = 150
	prompt_label.offset_left = 200
	prompt_label.offset_right = -200
	prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	prompt_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART

	event_label = _label(hud_root, "", 52)
	event_label.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	event_label.offset_left = -900
	event_label.offset_right = 900
	event_label.offset_top = -160
	event_label.offset_bottom = -60
	event_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	event_label.add_theme_color_override("font_color", Color(1, 0.85, 0.4))
	event_label.modulate.a = 0.0

	# Battle bar: reroll, dice, cancel, end turn.
	battle_bar = HBoxContainer.new()
	battle_bar.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	battle_bar.offset_top = -150
	battle_bar.offset_bottom = -24
	battle_bar.offset_left = 24
	battle_bar.offset_right = -24
	battle_bar.alignment = BoxContainer.ALIGNMENT_CENTER
	battle_bar.add_theme_constant_override("separation", 18)
	battle_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_root.add_child(battle_bar)
	reroll_btn = _small_button("Reroll", _on_reroll)
	battle_bar.add_child(reroll_btn)
	dice_box = HBoxContainer.new()
	dice_box.add_theme_constant_override("separation", 14)
	dice_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	battle_bar.add_child(dice_box)
	cancel_btn = _small_button("Cancel", _on_cancel)
	battle_bar.add_child(cancel_btn)
	end_btn = _small_button("End turn", _on_end_turn)
	battle_bar.add_child(end_btn)

	# Setup bar: tray of pieces left to place, then rotate / return / ready.
	setup_bar = VBoxContainer.new()
	setup_bar.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	setup_bar.offset_top = -240
	setup_bar.offset_bottom = -20
	setup_bar.offset_left = 20
	setup_bar.offset_right = -20
	setup_bar.alignment = BoxContainer.ALIGNMENT_END
	setup_bar.add_theme_constant_override("separation", 12)
	setup_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_root.add_child(setup_bar)
	tray_box = HBoxContainer.new()
	tray_box.alignment = BoxContainer.ALIGNMENT_CENTER
	tray_box.add_theme_constant_override("separation", 12)
	tray_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	setup_bar.add_child(tray_box)
	var tools := HBoxContainer.new()
	tools.alignment = BoxContainer.ALIGNMENT_CENTER
	tools.add_theme_constant_override("separation", 18)
	tools.mouse_filter = Control.MOUSE_FILTER_IGNORE
	setup_bar.add_child(tools)
	rotate_btn = _small_button("Rotate", _on_rotate)
	tools.add_child(rotate_btn)
	return_btn = _small_button("To tray", _on_return)
	tools.add_child(return_btn)
	var deselect := _small_button("Deselect", _on_cancel)
	tools.add_child(deselect)
	ready_btn = _small_button("Ready!", _on_ready_pressed)
	ready_btn.custom_minimum_size = Vector2(260, 96)
	tools.add_child(ready_btn)
	_refresh_hud()


func _die_style(color: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = color
	sb.set_corner_radius_all(18)
	sb.set_border_width_all(4)
	sb.border_color = color.darkened(0.45)
	return sb


func _refresh_hud() -> void:
	if dice_box == null:
		return
	var in_setup := state == S.SETUP
	setup_bar.visible = in_setup and not armies[setup_side]["ai"]
	battle_bar.visible = not in_setup
	if in_setup:
		_refresh_tray()
		_refresh_sides()
		return
	for c in dice_box.get_children():
		c.queue_free()
	var human: bool = not armies[current]["ai"]
	for i in dice.size():
		var d: Dictionary = dice[i]
		var b := Button.new()
		b.custom_minimum_size = Vector2(180, 120)
		b.text = Dice.label(d["face"])
		b.add_theme_font_size_override("font_size", 26)
		b.add_theme_color_override("font_color", Color.WHITE)
		var col := Dice.color(d["face"])
		b.add_theme_stylebox_override("normal", _die_style(col))
		b.add_theme_stylebox_override("hover", _die_style(col.lightened(0.1)))
		b.add_theme_stylebox_override("pressed", _die_style(col.darkened(0.1)))
		b.add_theme_stylebox_override("disabled", _die_style(col.darkened(0.5)))
		b.disabled = d["used"] or not human or state != S.CHOOSE or actions_left <= 0
		if i == pending_die:
			b.add_theme_stylebox_override("disabled", _die_style(col.lightened(0.25)))
			b.disabled = true
		if d["used"]:
			b.modulate = Color(1, 1, 1, 0.35)
		b.pressed.connect(_use_die.bind(i))
		dice_box.add_child(b)
	reroll_btn.text = "Reroll (%d)" % rerolls_left
	reroll_btn.disabled = not (human and state == S.CHOOSE and rerolls_left > 0)
	end_btn.disabled = not (human and state == S.CHOOSE)
	cancel_btn.visible = human and state in [S.PICK_FIGURE, S.AIM, S.PICK_DEST]
	reroll_btn.visible = not cancel_btn.visible
	_refresh_sides()


func _refresh_tray() -> void:
	for c in tray_box.get_children():
		c.queue_free()
	var tray: Dictionary = trays[setup_side]
	var any := false
	for kind in Fort.KINDS:
		var n := int(tray.get(kind, 0))
		if n <= 0:
			continue
		any = true
		var b := Button.new()
		b.text = "%s x%d" % [Fort.LABELS[kind], n]
		b.custom_minimum_size = Vector2(170, 84)
		b.add_theme_font_size_override("font_size", 26)
		b.toggle_mode = true
		b.button_pressed = place_kind == kind
		b.pressed.connect(_on_tray_pressed.bind(kind))
		tray_box.add_child(b)
	if not any:
		var l := _label(tray_box, "Tray empty: tap Ready! when your fort looks good", 28)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rotate_btn.disabled = edit_piece == null and place_kind == ""
	return_btn.disabled = not (edit_piece is CastlePiece)
	ready_btn.disabled = any


func _refresh_sides() -> void:
	if side_labels.is_empty():
		return
	for side in 2:
		var up := 0
		for f in figures[side]:
			if not f.down:
				up += 1
		var gen := "general down" if _general_down(side) else "general up"
		var active := setup_side if state == S.SETUP else current
		side_labels[side].text = "%s%s\n%d/%d standing · %s" % ["> " if side == active else "",
			armies[side]["name"], up, figures[side].size(), gen]


func _set_prompt(t: String) -> void:
	if prompt_label:
		prompt_label.text = t


func _event(t: String) -> void:
	if DisplayServer.get_name() == "headless":
		print("[event] ", t)
	if event_label == null:
		return
	event_label.text = t
	var tw := event_label.create_tween()
	tw.tween_property(event_label, "modulate:a", 1.0, 0.15)
	tw.tween_interval(1.8)
	tw.tween_property(event_label, "modulate:a", 0.0, 0.5)


func _animate_dice_roll() -> void:
	var faces: Array = armies[current]["faces"]
	var final := dice.duplicate(true)
	var spin := func(_k: float) -> void:
		for i in dice.size():
			if not dice[i]["used"]:
				dice[i]["face"] = faces[randi() % faces.size()]
		_refresh_hud()
	var settle := func() -> void:
		dice = final
		_refresh_hud()
	var tw := create_tween()
	tw.tween_method(spin, 0.0, 1.0, 0.55)
	tw.tween_callback(settle)
