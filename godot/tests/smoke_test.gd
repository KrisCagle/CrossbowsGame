extends SceneTree
## Headless smoke test for the tabletop battle.
## 1. Forts and figures stay standing on their own.
## 2. An AI-vs-AI battle (using run armies) plays to a winner.
## Run: godot --headless --fixed-fps 60 --path godot -s res://tests/smoke_test.gd

var battle: Battle
var frame := 0
var failures: Array[String] = []
var winner := -1
var max_frames := 60 * 60 * 8


func _initialize() -> void:
	var run := RunState.new()
	var p: Dictionary = run.player.duplicate(true)
	p["ai"] = true
	p["ai_noise"] = 4.0
	run.battle_index = 1
	battle = Battle.new()
	battle.setup([p, run.enemy_army()], int(Time.get_unix_time_from_system()))
	battle.finished.connect(func(w: int) -> void: winner = w)
	root.add_child(battle)  # both sides are AI, so setup is automatic and the battle starts after ~1.2s


func _process(_delta: float) -> bool:
	frame += 1
	if frame == 66:
		# Forts have had ~1s to settle and no shot has been fired yet.
		var down := 0
		for side in 2:
			for f in battle.figures[side]:
				if f.is_toppled():
					down += 1
			if battle.towers[side].is_toppled():
				failures.append("tower %d fell on its own" % side)
			for p in battle.castle[side]:
				if is_instance_valid(p) and p.is_toppled():
					failures.append("side %d %s fell over on its own at %s" % [side, p.kind, p.global_position])
			if battle._tray_count(side) > 0:
				failures.append("side %d has unplaced tray pieces" % side)
		print("figures toppled after setup: ", down, "; pieces per side: ", battle.castle[0].size(), "/", battle.castle[1].size())
		if down > 0:
			failures.append("%d figures fell over on their own" % down)
	if winner >= 0:
		print("battle over after %d turns, %d shots: winner side %d (%s)" % [battle.turn_count, battle.shots,
			winner, battle.armies[winner]["name"]])
		return _finish()
	if frame > max_frames:
		print("no winner after 8 simulated minutes: turns=%d shots=%d" % [battle.turn_count, battle.shots])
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
