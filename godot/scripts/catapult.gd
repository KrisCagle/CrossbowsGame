class_name Catapult
extends Node2D
## Visual-only catapult. Origin sits on the ground.

const PIVOT := Vector2(0, -78)
const LAUNCH := Vector2(0, -112)

var facing := 1
var team_color := Color.BLUE
## Current aim (launch velocity); zero means resting.
var aim := Vector2.ZERO


func launch_point() -> Vector2:
	return global_position + Vector2(LAUNCH.x * facing, LAUNCH.y)


func _draw() -> void:
	var wood := Color(0.55, 0.36, 0.18)
	var dark := Color(0.3, 0.2, 0.1)
	# frame
	draw_colored_polygon(PackedVector2Array([Vector2(-36, -26), Vector2(0, -84), Vector2(36, -26)]), wood.darkened(0.15))
	draw_rect(Rect2(-64, -30, 128, 16), wood)
	draw_rect(Rect2(-64, -30, 128, 16), dark, false, 2.0)
	for wx in [-42.0, 42.0]:
		draw_circle(Vector2(wx, -12), 14, dark)
		draw_circle(Vector2(wx, -12), 5, wood)
	# throwing arm
	var dir := Vector2(-facing, -0.55).normalized()
	if aim.length() > 1.0:
		dir = -aim.normalized()  # arm cocks back opposite the shot
	var tip := PIVOT + dir * 64.0
	draw_line(PIVOT - dir * 24.0, tip, wood.lightened(0.1), 9.0)
	draw_circle(tip, 13, dark)
	draw_circle(PIVOT, 6, Color(0.2, 0.2, 0.2))
	# team pennant
	var pole := Vector2(-56 * facing, -30)
	draw_line(pole, pole + Vector2(0, -60), dark, 3.0)
	draw_colored_polygon(PackedVector2Array([
		pole + Vector2(0, -60), pole + Vector2(30 * facing, -50), pole + Vector2(0, -40)]), team_color)
