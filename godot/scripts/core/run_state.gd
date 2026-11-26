class_name RunState
extends RefCounted
## One roguelite run: the player's army, its upgrades, and progress through the battles.

const BATTLES := [
	{"name": "Bandit Stockade", "warriors": 3, "stone": false, "tower_mass": 5.0, "ai_noise": 6.0, "dice_count": 3,
		"supply": {"brick": 8, "plank": 1, "turret": 1, "gate": 1, "shield": 1, "flag": 2, "keg": 1, "chest": 1}},
	{"name": "Goblin Redoubt", "warriors": 4, "stone": false, "tower_mass": 6.0, "ai_noise": 4.5, "dice_count": 3,
		"supply": {"brick": 14, "plank": 2, "turret": 2, "gate": 1, "shield": 2, "flag": 3, "keg": 2, "chest": 1}},
	{"name": "The Iron Bastion", "warriors": 5, "stone": true, "tower_mass": 8.0, "ai_noise": 3.0, "dice_count": 4,
		"boss": true,
		"supply": {"brick": 22, "plank": 2, "turret": 2, "gate": 1, "shield": 2, "flag": 3, "keg": 1, "chest": 1}},
]

const REWARDS := {
	"war_drum": {"title": "War Drum", "text": "Roll +1 action die every turn."},
	"lucky_charm": {"title": "Lucky Charm", "text": "+1 reroll every turn."},
	"heavy_stones": {"title": "Heavy Stones", "text": "Your ammo is 60% heavier."},
	"steel_bolts": {"title": "Steel Bolts", "text": "Crossbow shots fly 30% faster."},
	"forced_march": {"title": "Forced March", "text": "Figures march 60% farther."},
	"masons": {"title": "Master Masons", "text": "+6 bricks for your fort."},
	"engineer": {"title": "Siege Engineer", "text": "+1 turret and +1 plank to build with."},
	"alchemist": {"title": "Alchemist", "text": "+1 powder keg (careful where you put it)."},
	"bannermen": {"title": "Bannermen", "text": "+2 banners and +1 shield."},
	"reinforcements": {"title": "Reinforcements", "text": "+1 warrior in every battle."},
	"loaded_die": {"title": "Loaded Die", "text": "Your MEND face becomes CATAPULT."},
	"drill_sergeant": {"title": "Drill Sergeant", "text": "Your MARCH face becomes CROSSBOW."},
	"third_hand": {"title": "Field Marshal", "text": "Spend 3 dice per turn instead of 2."},
}

var battle_index := 0
var taken: Array = []
var player := {
	"name": "Azure Keep", "warriors": 4, "stone": true, "supply": Fort.default_supply(),
	"tower_mass": 6.0, "dice_count": 3, "actions": 2, "rerolls": 1, "faces": Dice.default_faces(),
	"ammo_mass": 1.0, "xbow_mult": 1.0, "move_mult": 1.0, "ai": false,
}


func current_battle() -> Dictionary:
	return BATTLES[battle_index]


func is_last_battle() -> bool:
	return battle_index >= BATTLES.size() - 1


func enemy_army() -> Dictionary:
	var b: Dictionary = current_battle()
	return {
		"name": b["name"], "warriors": b["warriors"], "stone": b["stone"], "supply": b["supply"].duplicate(),
		"tower_mass": b["tower_mass"],
		"dice_count": b["dice_count"], "actions": 2, "rerolls": 1, "faces": Dice.default_faces(),
		"ammo_mass": 1.0, "xbow_mult": 1.0, "move_mult": 1.0, "ai": true, "ai_noise": b["ai_noise"],
	}


## Three distinct reward choices the player hasn't already taken (some can stack).
func offer(rng: RandomNumberGenerator) -> Array:
	var stackable := ["war_drum", "lucky_charm", "heavy_stones", "reinforcements", "masons", "engineer",
		"alchemist", "bannermen"]
	var pool: Array = []
	for id in REWARDS.keys():
		if id in stackable or not (id in taken):
			pool.append(id)
	if "third_hand" in pool and rng.randf() < 0.6:
		pool.erase("third_hand")  # rare
	var picks: Array = []
	while picks.size() < 3 and not pool.is_empty():
		var id: String = pool[rng.randi() % pool.size()]
		pool.erase(id)
		picks.append(id)
	return picks


func apply(id: String) -> void:
	taken.append(id)
	match id:
		"war_drum": player["dice_count"] += 1
		"lucky_charm": player["rerolls"] += 1
		"heavy_stones": player["ammo_mass"] *= 1.6
		"steel_bolts": player["xbow_mult"] *= 1.3
		"forced_march": player["move_mult"] *= 1.6
		"masons": _add_supply("brick", 6)
		"engineer":
			_add_supply("turret", 1)
			_add_supply("plank", 1)
		"alchemist": _add_supply("keg", 1)
		"bannermen":
			_add_supply("flag", 2)
			_add_supply("shield", 1)
		"reinforcements": player["warriors"] = mini(player["warriors"] + 1, 7)
		"loaded_die": _swap_face(Dice.MEND, Dice.CATAPULT)
		"drill_sergeant": _swap_face(Dice.MARCH, Dice.CROSSBOW)
		"third_hand": player["actions"] = 3


func _add_supply(kind: String, n: int) -> void:
	var sup: Dictionary = player["supply"]
	sup[kind] = int(sup.get(kind, 0)) + n


func _swap_face(from: String, to: String) -> void:
	var faces: Array = player["faces"]
	var i := faces.find(from)
	if i >= 0:
		faces[i] = to


static func skirmish_army(name: String) -> Dictionary:
	return {
		"name": name, "warriors": 4, "stone": true, "supply": Fort.default_supply(),
		"tower_mass": 6.0, "dice_count": 3, "actions": 2, "rerolls": 1, "faces": Dice.default_faces(),
		"ammo_mass": 1.0, "xbow_mult": 1.0, "move_mult": 1.0, "ai": false,
	}
