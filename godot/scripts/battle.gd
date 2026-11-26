class_name Battle
extends Node3D
## One tabletop battle. Side 0 sits on the left (x < 0), side 1 on the right.
## Each turn a side rolls action dice and spends some of them:
## CATAPULT / CROSSBOW (fire from beside one of your figures), MARCH (move a figure), MEND (rebuild bricks).
## A side loses when its tower falls or all of its figures are down.

signal finished(winner: int)

const HALF_X := 13.0
const HALF_Z := 7.0
const WALL_X := 5.0
const CAT_ANGLE := 0.8727  # 50 degrees
const CAT_MAX_SPEED := 21.0
const XBOW_MAX_SPEED := 20.0
const XBOW_LOFT := 1.6
const BASE_MOVE := 3.5
const MAX_DRAG := 380.0
const MIN_POWER := 0.12
const SETTLE_TIMEOUT := 7.0
const TEAM_COLORS := [Color(0.2, 0.42, 0.9), Color(0.85, 0.2, 0.18)]

enum S { ROLLING, CHOOSE, PICK_FIGURE, AIM, PICK_DEST, RESOLVE, AI, OVER }

var armies: Array = []
var figures: Array = [[], []]
var bricks: Array = [[], []]
var towers: Array = [null, null]
var current := 0
var state := S.ROLLING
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

var cam: Camera3D
var launcher: Launcher
var preview: Array[MeshInstance3D] = []
var ring: MeshInstance3D

var hud_root: Control
var prompt_label: Label
var side_labels: Array = []
var dice_box: HBoxContainer
var reroll_btn: Button
var end_btn: Button
var cancel_btn: Button


func setup(p_armies: Array, seed_value: int) -> void:
	armies = p_armies
	rng.seed = seed_value


func _ready() -> void:
	gravity = float(ProjectSettings.get_setting("physics/3d/default_gravity"))
	_build_scene()
	for side in 2:
		_build_side(side)
	_build_hud()
	current = 0
	_later(0.8, _start_turn)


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

	# Table (collides) and felt mats (visual only).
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
		var mat := PieceUtil.add_mesh(self, PieceUtil.box(Vector3(9.5, 0.02, HALF_Z * 2 - 1.2)),
			TEAM_COLORS[side].lerp(Color(0.25, 0.4, 0.22), 0.75), Vector3(_x(side, -7.6), 0.01, 0))
		mat.name = "Mat%d" % side
	PieceUtil.add_mesh(self, PieceUtil.box(Vector3(0.08, 0.021, HALF_Z * 2 - 1.2)), Color(0.85, 0.8, 0.6),
		Vector3(0, 0.011, 0))

	launcher = Launcher.new()
	add_child(launcher)
	var dot_mat := StandardMaterial3D.new()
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


func _forward(side: int) -> Vector3:
	return Vector3(1, 0, 0) if side == 0 else Vector3(-1, 0, 0)


func _build_side(side: int) -> void:
	var a: Dictionary = armies[side]
	var col: Color = TEAM_COLORS[side]
	var t := Tower.new().setup(side, col, float(a["tower_mass"]))
	t.position = Vector3(_x(side, -11.0), Tower.HEIGHT / 2 + 0.01, -1.8)
	add_child(t)
	towers[side] = t

	_add_figure(side, true, Vector2(-9.2, 1.2))
	var spots := [Vector2(-7.0, -2.6), Vector2(-7.0, 0.2), Vector2(-7.0, 3.0), Vector2(-8.6, -0.8),
		Vector2(-8.6, 3.6), Vector2(-6.2, 1.6), Vector2(-6.2, -1.2)]
	for i in mini(int(a["warriors"]), spots.size()):
		_add_figure(side, false, spots[i])

	var brick_col := Color(0.47, 0.48, 0.5) if a["wall_kind"] == "stone" else Color(0.66, 0.46, 0.26)
	var n := int(a["wall_len"])
	var pitch := Brick.SIZE.z + 0.03
	for layer in int(a["wall_layers"]):
		var odd := layer % 2 == 1
		var count := n - 1 if odd else n
		for i in count:
			var z := (i - (count - 1) / 2.0) * pitch
			var b := Brick.new().setup(side, brick_col.darkened(0.06 * (i % 2)))
			b.position = Vector3(_x(side, -WALL_X), Brick.SIZE.y / 2 + 0.005 + layer * (Brick.SIZE.y + 0.005), z)
			add_child(b)
			b.home = b.global_transform
			bricks[side].append(b)


func _add_figure(side: int, general: bool, local: Vector2) -> void:
	var f := Figure.new().setup(side, general, TEAM_COLORS[side])
	f.position = Vector3(_x(side, local.x), f.standing_y(), local.y)
	add_child(f)
	figures[side].append(f)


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
	_set_prompt("%s — tap a die to use it (%d action%s left)" % [armies[current]["name"], actions_left,
		"" if actions_left == 1 else "s"])
	_refresh_hud()


func _use_die(i: int) -> void:
	if state != S.CHOOSE or i < 0 or i >= dice.size() or dice[i]["used"] or actions_left <= 0:
		return
	pending_die = i
	var face: String = dice[i]["face"]
	match face:
		Dice.CATAPULT, Dice.CROSSBOW:
			state = S.PICK_FIGURE
			_set_prompt("Tap one of your standing figures to fire the %s from" % face)
		Dice.MARCH:
			state = S.PICK_FIGURE
			_set_prompt("Tap a figure to march")
		Dice.MEND:
			var n := _do_mend(current)
			_set_prompt("Rebuilt %d brick%s" % [n, "" if n == 1 else "s"])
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

func _launch_point(face: String, fig: Figure) -> Vector3:
	var fwd := _forward(fig.side)
	var lateral := Vector3(0, 0, 0.6 if fig.global_position.z < 2.5 else -0.6)
	var p := fig.global_position - fwd * 0.45 + lateral
	p.y = 1.25 if face == Dice.CATAPULT else 0.55
	return p


func fire(fig: Figure, face: String, vel: Vector3) -> void:
	var a: Dictionary = armies[fig.side]
	var d := Disc.new().setup(float(a["ammo_mass"]))
	add_child(d)
	var p := _launch_point(face, fig)
	PieceUtil.teleport(d, Transform3D(Basis(), p))
	d.linear_velocity = vel
	launcher.show_at(face, p - Vector3(vel.x, 0, vel.z).normalized() * 0.4, Vector3(vel.x, 0, vel.z))
	launcher.fire_anim()
	shots += 1
	_hide_preview()
	_begin_resolve()


func march(fig: Figure, dest: Vector3) -> bool:
	if not _march_valid(fig, dest):
		return false
	PieceUtil.teleport(fig, Transform3D(Basis(), Vector3(dest.x, fig.standing_y(), dest.z)))
	ring.visible = false
	_begin_resolve()
	return true


func _move_range(side: int) -> float:
	return BASE_MOVE * float(armies[side]["move_mult"])


func _march_valid(fig: Figure, dest: Vector3) -> bool:
	var flat := Vector2(dest.x - fig.global_position.x, dest.z - fig.global_position.z)
	if flat.length() > _move_range(fig.side) + 0.01:
		return false
	var local_x := dest.x if fig.side == 0 else -dest.x
	if local_x > -1.0 or local_x < -HALF_X + 0.6 or absf(dest.z) > HALF_Z - 0.6:
		return false
	return _spot_clear(Vector3(dest.x, fig.standing_y(), dest.z), fig.radius + 0.05, fig.height, [fig.get_rid()])


func _spot_clear(center: Vector3, radius: float, height: float, exclude: Array) -> bool:
	var q := PhysicsShapeQueryParameters3D.new()
	var s := CylinderShape3D.new()
	s.radius = radius
	s.height = height - 0.05
	q.shape = s
	q.transform = Transform3D(Basis(), center + Vector3(0, 0.03, 0))
	q.exclude = exclude
	for hit in get_world_3d().direct_space_state.intersect_shape(q, 8):
		if hit["collider"] is RigidBody3D:
			return false
	return true


func _do_mend(side: int) -> int:
	var fixed := 0
	var list: Array = bricks[side].duplicate()
	list.sort_custom(func(a: Brick, b: Brick) -> bool: return a.home.origin.y < b.home.origin.y)
	for b in list:
		if fixed >= 2:
			break
		var br: Brick = b
		if not br.displaced():
			continue
		var q := PhysicsShapeQueryParameters3D.new()
		var s := BoxShape3D.new()
		s.size = Brick.SIZE - Vector3(0.06, 0.06, 0.06)
		q.shape = s
		q.transform = br.home
		q.exclude = [br.get_rid()]
		var blocked := false
		for hit in get_world_3d().direct_space_state.intersect_shape(q, 8):
			if hit["collider"] is RigidBody3D:
				blocked = true
		if blocked:
			continue
		PieceUtil.teleport(br, br.home)
		fixed += 1
	return fixed


# ================================================================= resolving

func _begin_resolve() -> void:
	state = S.RESOLVE
	resolve_time = 0.0
	calm_time = 0.0
	for n in get_tree().get_nodes_in_group("pieces"):
		(n as RigidBody3D).sleeping = false
	_refresh_hud()


func _physics_process(delta: float) -> void:
	if state != S.RESOLVE:
		return
	resolve_time += delta
	var moving := false
	for n in get_tree().get_nodes_in_group("pieces"):
		var b := n as RigidBody3D
		if b == null or b.freeze or b.is_queued_for_deletion():
			continue
		if b.global_position.y < -4.0:
			b.freeze = true  # fell off the table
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
	_refresh_sides()


func _after_action() -> void:
	_check_downs()
	if OS.is_debug_build() and pending_die >= 0:
		var downs := [0, 0]
		for side in 2:
			for f in figures[side]:
				if f.down:
					downs[side] += 1
		print("[turn %d] side %d used %s -> downs %s, bricks displaced %d/%d, towers %s/%s" % [turn_count, current,
			dice[pending_die]["face"], downs, _displaced_count(0), _displaced_count(1),
			(towers[0] as Tower).is_toppled(), (towers[1] as Tower).is_toppled()])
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


func _has_lost(side: int) -> bool:
	if (towers[side] as Tower).is_toppled():
		return true
	for f in figures[side]:
		if not f.down:
			return false
	return true


func _game_over(winner: int) -> void:
	state = S.OVER
	_hide_preview()
	var why := "tower fell" if (towers[1 - winner] as Tower).is_toppled() else "army routed"
	_set_prompt("%s wins! (%s's %s)" % [armies[winner]["name"], armies[1 - winner]["name"], why])
	_refresh_hud()
	_later(1.6, func() -> void: finished.emit(winner))


# ================================================================= input

func _ray_hit(screen_pos: Vector2) -> Dictionary:
	var from := cam.project_ray_origin(screen_pos)
	var to := from + cam.project_ray_normal(screen_pos) * 200.0
	return get_world_3d().direct_space_state.intersect_ray(PhysicsRayQueryParameters3D.create(from, to))


func _table_point(screen_pos: Vector2) -> Variant:
	var from := cam.project_ray_origin(screen_pos)
	var dir := cam.project_ray_normal(screen_pos)
	return Plane(Vector3.UP, 0.0).intersects_ray(from, dir)


func _figure_at(screen_pos: Vector2) -> Figure:
	var hit := _ray_hit(screen_pos)
	if hit.has("collider") and hit["collider"] is Figure:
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
	if armies.is_empty() or armies[current]["ai"]:
		return
	var pos := Vector2.ZERO
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		pos = event.position
		if event.pressed:
			_on_press(pos)
		else:
			_on_release(pos)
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
				_set_prompt("Tap where to march (inside the ring, on your side)")
			else:
				state = S.AIM
				launcher.show_at(face, _launch_point(face, f) - _forward(current) * 0.4, _forward(current))
				_set_prompt("Drag back anywhere and release to fire")
		S.AIM:
			aiming = true
			drag_start = pos
			drag_now = pos
		S.PICK_DEST:
			var p: Variant = _table_point(pos)
			if p == null or not march(selected, p):
				_set_prompt("Can't march there — stay inside the ring, on your side, in a clear spot")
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


func _update_preview() -> void:
	if state != S.AIM or selected == null:
		return
	var face: String = dice[pending_die]["face"]
	var v := _aim_velocity(face, current)
	if v == Vector3.ZERO:
		_hide_preview()
		return
	var p0 := _launch_point(face, selected)
	launcher.show_at(face, p0 - Vector3(v.x, 0, v.z).normalized() * 0.4, Vector3(v.x, 0, v.z))
	var span := (2.0 * v.y / gravity) * 0.45 if face == Dice.CATAPULT else 0.22
	for i in preview.size():
		var t := span * float(i + 1) / preview.size()
		var p := p0 + v * t + Vector3(0, -0.5 * gravity * t * t, 0)
		preview[i].global_position = p
		preview[i].visible = p.y > 0.0
	var pct := int(round(clampf((drag_now - drag_start).length() / MAX_DRAG, 0, 1) * 100))
	_set_prompt("Power %d%% — release to fire" % pct)


func _hide_preview() -> void:
	for d in preview:
		d.visible = false


func _on_cancel() -> void:
	if state in [S.PICK_FIGURE, S.AIM, S.PICK_DEST]:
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
			var v := _ai_catapult_velocity(fig)
			_ai_fire_after_aim(fig, face, v)
		Dice.CROSSBOW:
			_ai_fire_after_aim(shooter, face, _ai_crossbow_velocity(shooter))
		Dice.MARCH:
			if not _ai_march():
				_begin_resolve()  # nothing sensible to do; spend the die
		Dice.MEND:
			_do_mend(current)
			_begin_resolve()


func _ai_fire_after_aim(fig: Figure, face: String, v: Vector3) -> void:
	var p0 := _launch_point(face, fig)
	var flat := Vector3(v.x, 0, v.z)
	launcher.show_at(face, p0 - flat.normalized() * 0.4, flat)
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
	if r < 0.25:
		return towers[enemy]
	for f in alive:
		if f.is_general and r < 0.6:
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
		tp.y = 0.45
		var q := PhysicsRayQueryParameters3D.create(p0, tp)
		q.exclude = [fig.get_rid()]
		var hit := space.intersect_ray(q)
		if hit.is_empty():
			continue
		var col: Object = hit["collider"]
		var hit_side := -1
		if col is Figure or col is Brick or col is Tower:
			hit_side = col.side
		if hit_side == enemy:
			return tp
	return Vector3.INF


func _ai_march() -> bool:
	# Step a standing warrior forward past our own wall so it can use the crossbow.
	var fig := _ai_pick_figure(true)
	if fig == null or fig.is_general:
		for f in figures[current]:
			if not f.down and not f.is_general:
				fig = f
				break
	if fig == null:
		return false
	var r := _move_range(current)
	for attempt in 12:
		var local_x := clampf(-WALL_X + 1.2 + rng.randf() * 1.5, -HALF_X, -1.2)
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
	for b in bricks[side]:
		if (b as Brick).displaced():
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
	b.custom_minimum_size = Vector2(220, 96)
	b.add_theme_font_size_override("font_size", 34)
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
		var l := _label(hud_root, "", 34)
		l.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
		l.offset_top = 16
		l.offset_left = 36
		l.offset_right = -36
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if side == 0 else HORIZONTAL_ALIGNMENT_RIGHT
		l.add_theme_color_override("font_color", TEAM_COLORS[side].lightened(0.45))
		side_labels.append(l)

	prompt_label = _label(hud_root, "", 40)
	prompt_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	prompt_label.offset_top = 70
	prompt_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	var bar := HBoxContainer.new()
	bar.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	bar.offset_top = -150
	bar.offset_bottom = -24
	bar.offset_left = 24
	bar.offset_right = -24
	bar.alignment = BoxContainer.ALIGNMENT_CENTER
	bar.add_theme_constant_override("separation", 18)
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_root.add_child(bar)
	reroll_btn = _small_button("Reroll", _on_reroll)
	bar.add_child(reroll_btn)
	dice_box = HBoxContainer.new()
	dice_box.add_theme_constant_override("separation", 14)
	dice_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.add_child(dice_box)
	cancel_btn = _small_button("Cancel", _on_cancel)
	bar.add_child(cancel_btn)
	end_btn = _small_button("End turn", _on_end_turn)
	bar.add_child(end_btn)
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
	for c in dice_box.get_children():
		c.queue_free()
	for i in dice.size():
		var d: Dictionary = dice[i]
		var b := Button.new()
		b.custom_minimum_size = Vector2(190, 120)
		b.text = Dice.label(d["face"])
		b.add_theme_font_size_override("font_size", 28)
		b.add_theme_color_override("font_color", Color.WHITE)
		var col := Dice.color(d["face"])
		b.add_theme_stylebox_override("normal", _die_style(col))
		b.add_theme_stylebox_override("hover", _die_style(col.lightened(0.1)))
		b.add_theme_stylebox_override("pressed", _die_style(col.darkened(0.1)))
		b.add_theme_stylebox_override("disabled", _die_style(col.darkened(0.5)))
		var human: bool = not armies[current]["ai"]
		b.disabled = d["used"] or not human or state != S.CHOOSE or actions_left <= 0
		if i == pending_die:
			b.add_theme_stylebox_override("disabled", _die_style(col.lightened(0.25)))
			b.disabled = true
		if d["used"]:
			b.modulate = Color(1, 1, 1, 0.35)
		b.pressed.connect(_use_die.bind(i))
		dice_box.add_child(b)
	var human_turn: bool = not armies.is_empty() and not armies[current]["ai"]
	reroll_btn.text = "Reroll (%d)" % rerolls_left
	reroll_btn.disabled = not (human_turn and state == S.CHOOSE and rerolls_left > 0)
	end_btn.disabled = not (human_turn and state == S.CHOOSE)
	cancel_btn.visible = human_turn and state in [S.PICK_FIGURE, S.AIM, S.PICK_DEST]
	reroll_btn.visible = not cancel_btn.visible
	_refresh_sides()


func _refresh_sides() -> void:
	if side_labels.is_empty():
		return
	for side in 2:
		var up := 0
		for f in figures[side]:
			if not f.down:
				up += 1
		var gen := "general down" if _general_down(side) else "general up"
		side_labels[side].text = "%s%s\n%d/%d standing · %s" % ["> " if side == current else "",
			armies[side]["name"], up, figures[side].size(), gen]


func _set_prompt(t: String) -> void:
	if prompt_label:
		prompt_label.text = t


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
