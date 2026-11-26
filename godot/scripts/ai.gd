class_name SiegeAI
extends RefCounted
## Picks a shot for a computer player using an analytic ballistic arc plus aim noise.

## Returns a launch velocity aimed at one of the enemy troops.
static func choose_shot(rng: RandomNumberGenerator, from: Vector2, targets: Array, gravity: float,
		max_speed: float, aim_noise_deg: float = 3.5, power_noise: float = 0.06) -> Vector2:
	var alive: Array = targets.filter(func(t): return is_instance_valid(t) and not t.out)
	if alive.is_empty():
		return Vector2(-0.7, -0.7) * max_speed
	var target: Troop = alive[rng.randi() % alive.size()]
	for t in alive:
		if t.is_commander and rng.randf() < 0.45:
			target = t
	var tp: Vector2 = target.position + Vector2(0, -10)
	var dx := absf(tp.x - from.x)
	var dy := tp.y - from.y  # screen space: positive is down
	var options: Array[Vector2] = []  # (angle, speed)
	for deg in range(25, 76):
		var th := deg_to_rad(float(deg))
		var denom := 2.0 * cos(th) * cos(th) * (dy + dx * tan(th))
		if denom <= 0.0:
			continue
		var s := sqrt(gravity * dx * dx / denom)
		if s < max_speed * 0.98:
			options.append(Vector2(th, s))
	var dir_x := signf(tp.x - from.x)
	if options.is_empty():
		return Vector2(dir_x * cos(PI / 4), -sin(PI / 4)) * max_speed
	# Favour higher lobs so shots drop over walls.
	options.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x > b.x)
	var pick: Vector2 = options[rng.randi_range(0, (options.size() - 1) / 2)]
	var th2 := pick.x + deg_to_rad(rng.randfn(0.0, aim_noise_deg))
	var s2 := pick.y * (1.0 + rng.randfn(0.0, power_noise))
	return Vector2(dir_x * cos(th2), -sin(th2)) * minf(s2, max_speed)
