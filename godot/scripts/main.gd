extends Node2D
## M1 prototype: one catapult per side, toppling forts, pass-and-play or vs CPU.

const FIELD_W := 1920.0
const GROUND_Y := 900.0
const MAX_DRAG := 300.0
const POWER_SCALE := 5.2
const MIN_SPEED := 220.0
const SETTLE_TIMEOUT := 8.0
const PREVIEW_TIME := 0.45
const TEAM_NAMES := ["Azure Keep", "Crimson Hold"]
const TEAM_COLORS := [Color(0.22, 0.46, 0.92), Color(0.86, 0.22, 0.2)]

enum State { MENU, AIM, RESOLVE, GAME_OVER }

var state := State.MENU
var current := 0
var vs_cpu := false
var troops: Array = [[], []]
var catapults: Array = []
var projectile: Projectile = null
var dragging := false
var drag_start := Vector2.ZERO
var drag_now := Vector2.ZERO
var resolve_time := 0.0
var calm_time := 0.0
var cpu_busy := false
var shots := 0
var world: Node2D
var overlay: Node2D
var rng := RandomNumberGenerator.new()
var gravity := Vector2(0, 980)

var turn_label: Label
var score_labels: Array = []
var menu_layer: Control
var over_layer: Control
var over_label: Label


func _ready() -> void:
	rng.randomize()
	gravity = ProjectSettings.get_setting("physics/2d/default_gravity") * \
		ProjectSettings.get_setting("physics/2d/default_gravity_vector")
	var cam := Camera2D.new()
	cam.position = Vector2(FIELD_W / 2, 540)
	add_child(cam)
	overlay = Node2D.new()
	overlay.z_index = 50
	overlay.draw.connect(_draw_overlay)
	add_child(overlay)
	_build_hud()
	_new_battle()
	_show_menu()


# ---------------------------------------------------------------- battle setup

func _new_battle() -> void:
	if world:
		world.queue_free()
	world = Node2D.new()
	add_child(world)
	troops = [[], []]
	catapults = []
	projectile = null
	dragging = false
	cpu_busy = false
	shots = 0
	_build_ground()
	for side in 2:
		_build_side(side)
	_update_scores()


func _x(side: int, d: float) -> float:
	return d if side == 0 else FIELD_W - d


func _build_ground() -> void:
	var pm := PhysicsMaterial.new()
	pm.friction = 1.0
	var ground := StaticBody2D.new()
	ground.physics_material_override = pm
	var cs := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = Vector2(8000, 600)
	cs.shape = rect
	cs.position = Vector2(FIELD_W / 2, GROUND_Y + 300)
	ground.add_child(cs)
	var grass := Polygon2D.new()
	grass.polygon = PackedVector2Array([Vector2(-3000, GROUND_Y), Vector2(5000, GROUND_Y),
		Vector2(5000, GROUND_Y + 600), Vector2(-3000, GROUND_Y + 600)])
	grass.color = Color(0.34, 0.55, 0.26)
	ground.add_child(grass)
	var dirt := Polygon2D.new()
	dirt.polygon = PackedVector2Array([Vector2(-3000, GROUND_Y + 24), Vector2(5000, GROUND_Y + 24),
		Vector2(5000, GROUND_Y + 600), Vector2(-3000, GROUND_Y + 600)])
	dirt.color = Color(0.45, 0.33, 0.21)
	ground.add_child(dirt)
	world.add_child(ground)

	var hill := StaticBody2D.new()
	hill.physics_material_override = pm
	var pts := PackedVector2Array([Vector2(800, GROUND_Y + 2), Vector2(900, GROUND_Y - 150),
		Vector2(1020, GROUND_Y - 150), Vector2(1120, GROUND_Y + 2)])
	var cp := CollisionPolygon2D.new()
	cp.polygon = pts
	hill.add_child(cp)
	var hv := Polygon2D.new()
	hv.polygon = pts
	hv.color = Color(0.4, 0.6, 0.3)
	hill.add_child(hv)
	world.add_child(hill)


func _build_side(side: int) -> void:
	var col: Color = TEAM_COLORS[side]
	var cat := Catapult.new()
	cat.facing = 1 if side == 0 else -1
	cat.team_color = col
	cat.position = Vector2(_x(side, 150), GROUND_Y)
	world.add_child(cat)
	catapults.append(cat)
	# Front stone wall.
	for i in 4:
		_add_block(side, 600, GROUND_Y - 23.5 - i * 46.5, Vector2(46, 46), "stone")
	# Outer wooden palisade.
	for i in 2:
		_add_block(side, 700, GROUND_Y - 30.5 - i * 60.5, Vector2(28, 60), "wood")
	# Keep: two pillars and a roof.
	_add_block(side, 395, GROUND_Y - 65.5, Vector2(24, 130), "stone")
	_add_block(side, 505, GROUND_Y - 65.5, Vector2(24, 130), "stone")
	_add_block(side, 450, GROUND_Y - 141.0, Vector2(150, 20), "wood")
	# Troops.
	_add_troop(side, 450, true, GROUND_Y - 30.5)
	_add_troop(side, 450, false, GROUND_Y - 151.5 - 25.0)
	_add_troop(side, 290, false, GROUND_Y - 25.5)
	_add_troop(side, 555, false, GROUND_Y - 25.5)


func _add_block(side: int, d: float, y: float, size: Vector2, kind: String) -> void:
	var b := Block.new().setup(size, kind)
	b.position = Vector2(_x(side, d), y)
	world.add_child(b)


func _add_troop(side: int, d: float, commander: bool, y: float) -> void:
	var t := Troop.new().setup(side, commander, TEAM_COLORS[side])
	t.position = Vector2(_x(side, d), y)
	t.knocked_out.connect(_on_troop_out)
	world.add_child(t)
	troops[side].append(t)


# ---------------------------------------------------------------- turn flow

func start_game(cpu: bool) -> void:
	vs_cpu = cpu
	_new_battle()
	menu_layer.visible = false
	over_layer.visible = false
	current = 0
	_begin_turn()


func _begin_turn() -> void:
	state = State.AIM
	cpu_busy = false
	for c in catapults:
		c.aim = Vector2.ZERO
		c.queue_redraw()
	if vs_cpu and current == 1:
		turn_label.text = "%s is aiming…" % TEAM_NAMES[current]
	else:
		turn_label.text = "%s — drag back & release to fire" % TEAM_NAMES[current]
	turn_label.add_theme_color_override("font_color", TEAM_COLORS[current].lightened(0.35))


func fire(v: Vector2) -> void:
	var p := Projectile.new()
	world.add_child(p)
	p.global_position = catapults[current].launch_point()
	p.linear_velocity = v
	projectile = p
	shots += 1
	var cat: Catapult = catapults[current]
	var recoil := func(k: float) -> void:
		cat.aim = -v * k
		cat.queue_redraw()
	var tw := create_tween()
	tw.tween_method(recoil, 1.0, 0.0, 0.25)
	_wake_all()
	dragging = false
	state = State.RESOLVE
	resolve_time = 0.0
	calm_time = 0.0
	turn_label.text = ""


func _process(delta: float) -> void:
	if state == State.AIM and vs_cpu and current == 1 and not cpu_busy:
		_cpu_turn()
	elif state == State.RESOLVE:
		_process_resolve(delta)
	overlay.queue_redraw()


func _process_resolve(delta: float) -> void:
	resolve_time += delta
	if is_instance_valid(projectile):
		var pp := projectile.global_position
		if pp.y > GROUND_Y + 400 or pp.x < -800 or pp.x > FIELD_W + 800:
			projectile.queue_free()
			projectile = null
	_check_troops()
	var moving := false
	for n in get_tree().get_nodes_in_group("pieces"):
		var b := n as RigidBody2D
		if b == null or b.is_queued_for_deletion() or b.sleeping:
			continue
		if b is Troop and (b as Troop).out:
			continue
		if b.linear_velocity.length() > 12.0 or absf(b.angular_velocity) > 0.3:
			moving = true
			break
	if is_instance_valid(projectile) and projectile.linear_velocity.length() > 12.0:
		moving = true
	calm_time = 0.0 if moving else calm_time + delta
	if (resolve_time > 1.0 and calm_time > 0.5) or resolve_time > SETTLE_TIMEOUT:
		_end_shot()


func _check_troops() -> void:
	for side in 2:
		for t in troops[side].duplicate():
			var tr: Troop = t
			if tr.out:
				continue
			var tilt := absf(wrapf(tr.rotation, -PI, PI))
			var p := tr.global_position
			if tilt > deg_to_rad(60):
				tr.knock_out("toppled")
			elif p.y > GROUND_Y + 60 or p.x < -150 or p.x > FIELD_W + 150:
				tr.knock_out("off the field")


func _on_troop_out(t: Troop) -> void:
	if OS.is_debug_build():
		print("[shot %d] %s %s out: %s" % [shots, TEAM_NAMES[t.side], "commander" if t.is_commander else "soldier", t.cause])
	troops[t.side].erase(t)
	_update_scores()
	_wake_all.call_deferred()


func _side_defeated(side: int) -> bool:
	for t in troops[side]:
		if t.is_commander and not t.out:
			return false
	return true  # commander gone (or no troops left)


func _end_shot() -> void:
	if is_instance_valid(projectile):
		var p := projectile
		var tw := p.create_tween()
		tw.tween_property(p, "modulate:a", 0.0, 0.3)
		tw.tween_callback(p.queue_free)
	projectile = null
	_check_troops()
	var enemy := 1 - current
	if _side_defeated(enemy) or troops[enemy].is_empty():
		_game_over(current)
	elif _side_defeated(current) or troops[current].is_empty():
		_game_over(enemy)
	else:
		current = enemy
		_begin_turn()


func _game_over(winner: int) -> void:
	state = State.GAME_OVER
	turn_label.text = ""
	over_label.text = "%s wins!" % TEAM_NAMES[winner]
	over_label.add_theme_color_override("font_color", TEAM_COLORS[winner].lightened(0.3))
	over_layer.visible = true


func _wake_all() -> void:
	for n in get_tree().get_nodes_in_group("pieces"):
		if n is RigidBody2D and not n.is_queued_for_deletion():
			(n as RigidBody2D).sleeping = false


# ---------------------------------------------------------------- input / aiming

func _drag_velocity() -> Vector2:
	return (drag_start - drag_now).limit_length(MAX_DRAG) * POWER_SCALE


func _unhandled_input(event: InputEvent) -> void:
	if state != State.AIM or (vs_cpu and current == 1):
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			dragging = true
			drag_start = get_global_mouse_position()
			drag_now = drag_start
		elif dragging:
			dragging = false
			var v := _drag_velocity()
			var cat: Catapult = catapults[current]
			if v.length() >= MIN_SPEED:
				fire(v)
			else:
				cat.aim = Vector2.ZERO
				cat.queue_redraw()
	elif event is InputEventMouseMotion and dragging:
		drag_now = get_global_mouse_position()
		var cat2: Catapult = catapults[current]
		cat2.aim = _drag_velocity()
		cat2.queue_redraw()


func _cpu_turn() -> void:
	cpu_busy = true
	var cat: Catapult = catapults[1]
	var v := SiegeAI.choose_shot(rng, cat.launch_point(), troops[0], gravity.y, MAX_DRAG * POWER_SCALE)
	var draw_back := func(k: float) -> void:
		cat.aim = v * k
		cat.queue_redraw()
	var release := func() -> void:
		if state == State.AIM and current == 1:
			fire(v)
	var tw := create_tween()
	tw.tween_interval(0.5)
	tw.tween_method(draw_back, 0.0, 1.0, 0.8)
	tw.tween_interval(0.3)
	tw.tween_callback(release)


func _draw_overlay() -> void:
	if state != State.AIM or not dragging:
		return
	var v := _drag_velocity()
	var p0: Vector2 = catapults[current].launch_point()
	overlay.draw_line(drag_start, drag_now, Color(1, 1, 1, 0.35), 4.0)
	overlay.draw_circle(drag_start, 12, Color(1, 1, 1, 0.35))
	if v.length() >= MIN_SPEED:
		var t := 0.0
		while t < PREVIEW_TIME:
			var p := p0 + v * t + 0.5 * gravity * t * t
			overlay.draw_circle(p, 7.0 - t * 8.0, Color(1, 1, 1, 0.9 - t))
			t += 0.04
	var pct := int(round(v.length() / (MAX_DRAG * POWER_SCALE) * 100.0))
	overlay.draw_string(ThemeDB.fallback_font, p0 + Vector2(-36, -40), "%d%%" % pct,
		HORIZONTAL_ALIGNMENT_LEFT, -1, 34, Color.WHITE)


# ---------------------------------------------------------------- background

func _draw() -> void:
	draw_rect(Rect2(-3000, -1000, 8000, GROUND_Y + 1000), Color(0.53, 0.75, 0.93))
	draw_rect(Rect2(-3000, 350, 8000, GROUND_Y - 350), Color(0.66, 0.83, 0.95))
	draw_circle(Vector2(1500, 170), 70, Color(1, 0.95, 0.7))
	var far := Color(0.55, 0.63, 0.75)
	draw_colored_polygon(PackedVector2Array([Vector2(-1000, GROUND_Y), Vector2(-300, 520), Vector2(250, 700),
		Vector2(700, 470), Vector2(1250, 690), Vector2(1700, 500), Vector2(2300, 720), Vector2(3000, 560),
		Vector2(3000, GROUND_Y)]), far)
	for c in [Vector2(300, 180), Vector2(1100, 120), Vector2(1800, 260)]:
		for o in [Vector2(-50, 10), Vector2(0, 0), Vector2(50, 10), Vector2(10, 25)]:
			draw_circle(c + o, 42, Color(1, 1, 1, 0.85))


# ---------------------------------------------------------------- HUD

func _label(parent: Control, text: String, size: int) -> Label:
	var l := Label.new()
	l.text = text
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	l.add_theme_constant_override("outline_size", 8)
	parent.add_child(l)
	return l


func _button(parent: Control, text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(560, 110)
	b.add_theme_font_size_override("font_size", 42)
	b.pressed.connect(cb)
	parent.add_child(b)
	return b


func _panel(parent: Control) -> VBoxContainer:
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.45)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	parent.add_child(dim)
	var panel := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.12, 0.13, 0.18, 0.95)
	sb.set_corner_radius_all(24)
	sb.set_content_margin_all(40)
	panel.add_theme_stylebox_override("panel", sb)
	panel.anchor_left = 0.5
	panel.anchor_right = 0.5
	panel.anchor_top = 0.5
	panel.anchor_bottom = 0.5
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	dim.add_child(panel)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 22)
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	panel.add_child(vb)
	return vb


func _build_hud() -> void:
	var hud := CanvasLayer.new()
	add_child(hud)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud.add_child(root)

	turn_label = _label(root, "", 44)
	turn_label.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	turn_label.offset_top = 90
	turn_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

	for side in 2:
		var l := _label(root, "", 36)
		l.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
		l.offset_top = 20
		l.offset_left = 40
		l.offset_right = -40
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if side == 0 else HORIZONTAL_ALIGNMENT_RIGHT
		l.add_theme_color_override("font_color", TEAM_COLORS[side].lightened(0.35))
		score_labels.append(l)

	var menu_btn := Button.new()
	menu_btn.text = "Menu"
	menu_btn.add_theme_font_size_override("font_size", 32)
	menu_btn.custom_minimum_size = Vector2(160, 80)
	menu_btn.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	menu_btn.offset_left = 30
	menu_btn.offset_top = -110
	menu_btn.offset_bottom = -30
	menu_btn.offset_right = 190
	menu_btn.pressed.connect(_show_menu)
	root.add_child(menu_btn)

	menu_layer = Control.new()
	menu_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	menu_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(menu_layer)
	var mv := _panel(menu_layer)
	var title := _label(mv, "SIEGE  ·  prototype", 64)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var help := _label(mv, "Drag back anywhere and release to fire your catapult.\n" +
		"Knock out the enemy commander (gold crown) to win.", 30)
	help.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_button(mv, "1 Player  vs  CPU", func() -> void: start_game(true))
	_button(mv, "2 Players  (pass & play)", func() -> void: start_game(false))

	over_layer = Control.new()
	over_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	over_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(over_layer)
	var ov := _panel(over_layer)
	over_label = _label(ov, "", 64)
	over_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_button(ov, "Play again", func() -> void: start_game(vs_cpu))
	_button(ov, "Main menu", _show_menu)
	over_layer.visible = false


func _show_menu() -> void:
	state = State.MENU
	dragging = false
	turn_label.text = ""
	over_layer.visible = false
	menu_layer.visible = true


func _update_scores() -> void:
	for side in 2:
		var n: int = troops[side].size()
		score_labels[side].text = "%s  ·  %d troop%s" % [TEAM_NAMES[side], n, "" if n == 1 else "s"]
