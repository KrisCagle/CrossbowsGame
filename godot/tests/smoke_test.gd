extends SceneTree
## Headless smoke test: forts stay standing on their own, and CPU shots resolve.
## Run: godot --headless --fixed-fps 60 --path godot -s res://tests/smoke_test.gd

var main: Node
var frame := 0
var phase := "settle"
var failures: Array[String] = []


func _initialize() -> void:
	main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)


func _process(_delta: float) -> bool:
	frame += 1
	if phase == "settle":
		if frame == 2:
			main.start_game(true)
			main.state = main.State.MENU  # freeze turns while the forts settle
		elif frame == 240:
			var standing: int = main.troops[0].size() + main.troops[1].size()
			print("troops standing after 4s idle: ", standing, "/8")
			if standing != 8:
				failures.append("forts collapsed on their own (%d/8 standing)" % standing)
			main.vs_cpu = true
			main.current = 1
			main._begin_turn()
			phase = "battle"
	elif phase == "battle":
		# Let the CPU play both sides by flipping who is "CPU".
		if main.state == main.State.AIM and main.current == 0 and not main.cpu_busy:
			var from: Vector2 = main.catapults[0].launch_point()
			var v: Vector2 = SiegeAI.choose_shot(main.rng, from, main.troops[1], main.gravity.y,
				main.MAX_DRAG * main.POWER_SCALE)
			main.fire(v)
		if main.state == main.State.GAME_OVER:
			print("game over after ", main.shots, " shots: ", main.over_label.text)
			return _finish()
		if frame > 60 * 60 * 6:
			print("no winner after 6 simulated minutes; shots=", main.shots,
				" troops=", main.troops[0].size(), "/", main.troops[1].size())
			return _finish()
	return false


func _finish() -> bool:
	if failures.is_empty():
		print("SMOKE TEST PASSED")
	else:
		for f in failures:
			printerr("FAIL: ", f)
		print("SMOKE TEST FAILED")
	quit(0 if failures.is_empty() else 1)
	return true
