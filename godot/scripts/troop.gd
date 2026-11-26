class_name Troop
extends RigidBody2D
## A soldier or commander. Knocked out by a hard hit, by tipping over, or by leaving the field.

signal knocked_out(troop: Troop)

var side := 0
var is_commander := false
var out := false
## Why this troop was knocked out (for debugging/balance logs).
var cause := ""
var size := Vector2(26, 50)
var team_color := Color.BLUE


func setup(p_side: int, p_commander: bool, p_color: Color) -> Troop:
	side = p_side
	is_commander = p_commander
	team_color = p_color
	if is_commander:
		size = Vector2(36, 60)
	var shape := RectangleShape2D.new()
	shape.size = size
	var cs := CollisionShape2D.new()
	cs.shape = shape
	add_child(cs)
	var pm := PhysicsMaterial.new()
	pm.friction = 1.0
	pm.bounce = 0.0
	physics_material_override = pm
	mass = 3.0 if is_commander else 1.0
	angular_damp = 1.0
	contact_monitor = true
	max_contacts_reported = 4
	body_entered.connect(_on_body_entered)
	add_to_group("pieces")
	return self


func _on_body_entered(body: Node) -> void:
	if out:
		return
	if body is Projectile and (body as Projectile).linear_velocity.length() > 150.0:
		knock_out("direct hit")
	elif body is Block and ((body as Block).linear_velocity - linear_velocity).length() > 420.0:
		knock_out("crushed")


func knock_out(why: String = "") -> void:
	if out:
		return
	out = true
	cause = why
	queue_redraw()
	knocked_out.emit(self)
	var tw := create_tween()
	tw.tween_interval(0.5)
	tw.tween_property(self, "modulate:a", 0.0, 0.8)
	tw.tween_callback(queue_free)


func _draw() -> void:
	var h := size.y
	var w := size.x
	var c := team_color if not out else Color(0.45, 0.45, 0.45)
	# body / tabard
	var body := Rect2(-w / 2, -h / 2 + h * 0.3, w, h * 0.7)
	draw_rect(body, c)
	draw_rect(Rect2(-w / 2, -h / 2 + h * 0.55, w, 4), c.darkened(0.4))
	draw_rect(body, c.darkened(0.5), false, 2.0)
	# head
	var head := Vector2(0, -h / 2 + h * 0.17)
	var hr := w * 0.36
	draw_circle(head, hr, Color(0.96, 0.8, 0.65))
	if is_commander:
		var gold := Color(1.0, 0.82, 0.2)
		var top := head.y - hr
		draw_colored_polygon(PackedVector2Array([
			Vector2(-hr, top + 2), Vector2(-hr, top - 10), Vector2(-hr * 0.5, top - 4),
			Vector2(0, top - 14), Vector2(hr * 0.5, top - 4), Vector2(hr, top - 10), Vector2(hr, top + 2),
		]), gold)
	else:
		draw_arc(head, hr, PI, TAU, 12, Color(0.5, 0.52, 0.56), 6.0)
	if out:
		var e := head + Vector2(-4, -2)
		draw_line(e + Vector2(-3, -3), e + Vector2(3, 3), Color.BLACK, 2)
		draw_line(e + Vector2(-3, 3), e + Vector2(3, -3), Color.BLACK, 2)
