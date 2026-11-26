extends Node
## Menus and the roguelite run: battle -> pick a reward -> next battle -> boss.

var run: RunState
var battle: Battle
var mode := "run"  # "run" or "skirmish"
var rng := RandomNumberGenerator.new()
var layer: CanvasLayer
var screen: Control


func _ready() -> void:
	rng.randomize()
	layer = CanvasLayer.new()
	layer.layer = 10
	add_child(layer)
	_show_title()


# ---------------------------------------------------------------- flow

func start_run() -> void:
	mode = "run"
	run = RunState.new()
	_start_battle()


func start_skirmish() -> void:
	mode = "skirmish"
	run = null
	_start_battle()


func _start_battle() -> void:
	_clear_screen()
	if battle:
		battle.queue_free()
	battle = Battle.new()
	var armies: Array
	if mode == "run":
		armies = [run.player.duplicate(true), run.enemy_army()]
	else:
		armies = [RunState.skirmish_army("Azure Keep"), RunState.skirmish_army("Crimson Hold")]
	battle.setup(armies, rng.randi())
	battle.finished.connect(_on_battle_finished)
	add_child(battle)
	_add_menu_button()


func _on_battle_finished(winner: int) -> void:
	if mode == "skirmish":
		var names := ["Azure Keep", "Crimson Hold"]
		_show_message("%s wins the skirmish!" % names[winner], [
			["Play again", start_skirmish], ["Main menu", _show_title]])
		return
	if winner != 0:
		_show_message("Your keep has fallen.\nThe run ends at %s (battle %d of %d)." % [
			run.current_battle()["name"], run.battle_index + 1, RunState.BATTLES.size()],
			[["New run", start_run], ["Main menu", _show_title]])
		return
	if run.is_last_battle():
		_show_message("VICTORY!\nThe Iron Bastion has fallen.\nUpgrades: %s" % _taken_text(),
			[["New run", start_run], ["Main menu", _show_title]])
		return
	_show_rewards()


func _show_rewards() -> void:
	var box := _panel("Victory at %s!\nChoose a spoil of war:" % run.current_battle()["name"])
	for id in run.offer(rng):
		var r: Dictionary = RunState.REWARDS[id]
		var b := _button(box, "%s\n%s" % [r["title"], r["text"]], func() -> void:
			run.apply(id)
			run.battle_index += 1
			_show_next_battle())
		b.custom_minimum_size = Vector2(900, 130)
		b.add_theme_font_size_override("font_size", 34)


func _show_next_battle() -> void:
	var b: Dictionary = run.current_battle()
	var box := _panel("Battle %d of %d: %s%s" % [run.battle_index + 1, RunState.BATTLES.size(), b["name"],
		"  (BOSS)" if b.get("boss", false) else ""])
	var sup: Dictionary = b["supply"]
	_text(box, "Enemy: %d warriors + general, %d %s bricks, %d powder keg%s.\nYour upgrades: %s" % [
		b["warriors"], sup["brick"], "stone" if b["stone"] else "wooden", sup["keg"], "" if sup["keg"] == 1 else "s",
		_taken_text()], 30)
	_button(box, "To battle!", _start_battle)


func _taken_text() -> String:
	if run == null or run.taken.is_empty():
		return "none yet"
	var names: Array = []
	for id in run.taken:
		names.append(RunState.REWARDS[id]["title"])
	return ", ".join(names)


# ---------------------------------------------------------------- screens

func _show_title() -> void:
	if battle:
		battle.queue_free()
		battle = null
	var box := _panel("SIEGE  ·  Dice & Stone")
	_text(box, "Build your fort, then roll action dice to fire catapults and crossbows,\n" +
		"march warriors and mend walls. Strike shields to drop drawbridges, blow up powder kegs,\n" +
		"topple banners for bonus dice. Win by toppling the enemy tower, knocking down every\n" +
		"enemy figure, or hitting their treasure chest.", 28)
	_button(box, "Start a Run  (vs CPU)", start_run)
	_button(box, "Skirmish  (2 players, pass & play)", start_skirmish)
	_text(box, "Prototype v0.3", 24)


func _show_message(msg: String, buttons: Array) -> void:
	var box := _panel(msg)
	for pair in buttons:
		_button(box, pair[0], pair[1])


func _add_menu_button() -> void:
	var b := Button.new()
	b.text = "Menu"
	b.add_theme_font_size_override("font_size", 28)
	b.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
	b.position = Vector2(36, 112)
	b.custom_minimum_size = Vector2(130, 64)
	b.pressed.connect(func() -> void:
		_show_message("Leave this battle?", [["Keep fighting", _clear_screen], ["Quit to menu", _show_title]]))
	screen = Control.new()
	screen.set_anchors_preset(Control.PRESET_FULL_RECT)
	screen.mouse_filter = Control.MOUSE_FILTER_IGNORE
	screen.add_child(b)
	layer.add_child(screen)


func _clear_screen() -> void:
	for c in layer.get_children():
		c.queue_free()
	screen = null
	if battle and is_instance_valid(battle) and not battle.is_queued_for_deletion():
		_add_menu_button_deferred.call_deferred()


func _add_menu_button_deferred() -> void:
	if screen == null and battle:
		_add_menu_button()


func _panel(title: String) -> VBoxContainer:
	for c in layer.get_children():
		c.queue_free()
	screen = null
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.55)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	layer.add_child(dim)
	var panel := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.13, 0.11, 0.1, 0.96)
	sb.border_color = Color(0.75, 0.6, 0.3)
	sb.set_border_width_all(4)
	sb.set_corner_radius_all(24)
	sb.set_content_margin_all(44)
	panel.add_theme_stylebox_override("panel", sb)
	for a in ["anchor_left", "anchor_right", "anchor_top", "anchor_bottom"]:
		panel.set(a, 0.5)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	dim.add_child(panel)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 22)
	panel.add_child(vb)
	var t := _text(vb, title, 52)
	t.add_theme_color_override("font_color", Color(1.0, 0.86, 0.55))
	return vb


func _text(parent: Control, s: String, size: int) -> Label:
	var l := Label.new()
	l.text = s
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", size)
	parent.add_child(l)
	return l


func _button(parent: Control, text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(760, 110)
	b.add_theme_font_size_override("font_size", 40)
	b.pressed.connect(cb)
	parent.add_child(b)
	return b
