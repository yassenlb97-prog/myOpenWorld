extends Node3D
## Spawns 12 wandering enemies from data/enemies.json in the wilds around
## Pinewatch. Each one keeps the enemy's real name, level, and HP, and shows a
## rigged FBX character: Mutant for beasts, Skeleton Zombie for storm
## anomalies, Warrok for raiders, and Paladin for deserters.

const Layout = preload("res://scripts/WorldLayout.gd")
const EnemyControllerScript = preload("res://scripts/EnemyController.gd")
const CharacterVisual = preload("res://scripts/CharacterVisual.gd")
const ENEMIES_PATH := "res://data/enemies.json"

const ENEMY_SPAWNS: Array[Dictionary] = [
	{"enemy": "grey_wolf", "pos": Vector2(225.0, -95.0), "radius": 10.0},
	{"enemy": "storm_wolf", "pos": Vector2(170.0, -125.0), "radius": 8.0},
	{"enemy": "mist_wolf", "pos": Vector2(212.0, -140.0), "radius": 8.0},
	{"enemy": "iron_deserter", "pos": Vector2(188.0, -152.0), "radius": 7.0},
	{"enemy": "lake_bear", "pos": Vector2(-92.0, 10.0), "radius": 8.0},
	{"enemy": "dock_pirate", "pos": Vector2(-122.0, 64.0), "radius": 8.0},
	{"enemy": "watch_deserter", "pos": Vector2(-235.0, -140.0), "radius": 7.0},
	{"enemy": "hollow_deserter", "pos": Vector2(-190.0, -182.0), "radius": 8.0},
	{"enemy": "spark_wisp", "pos": Vector2(-175.0, -140.0), "radius": 7.0},
	{"enemy": "veil_gale", "pos": Vector2(30.0, -150.0), "radius": 10.0},
	{"enemy": "wolf_raider", "pos": Vector2(255.0, 40.0), "radius": 10.0},
	{"enemy": "canyon_raider", "pos": Vector2(-60.0, 140.0), "radius": 10.0}
]

var _terrain: Node = null
var _definitions: Dictionary = {}
var enemies: Array = []


func _ready() -> void:
	add_to_group("enemy_manager")
	_terrain = get_node_or_null("../Terrain")
	_load_definitions()
	for i in range(ENEMY_SPAWNS.size()):
		var spawn: Dictionary = ENEMY_SPAWNS[i]
		var enemy_key := String(spawn.get("enemy", ""))
		var definition: Dictionary = _definitions.get(enemy_key, {}) as Dictionary
		if definition.is_empty():
			push_warning("EnemyManager: enemy id not found in enemies.json: " + enemy_key)
			continue
		var center: Vector2 = spawn.get("pos", Vector2.ZERO) as Vector2
		var radius := float(spawn.get("radius", 8.0))
		var category := String(definition.get("category", ""))
		var enemy_level := maxi(int(definition.get("level", 1)), 1)
		var points: Array[Vector3] = []
		for p in range(4):
			var angle := TAU * float(p) / 4.0 + float(i) * 0.7
			points.append(_ground(center.x + cos(angle) * radius, center.y + sin(angle) * radius))
		var config := {
			"id": enemy_key,
			"enemy_type": category,
			"character_key": _character_for(category),
			"display_name": String(definition.get("name", enemy_key.capitalize())),
			"level": enemy_level,
			"max_hp": float(definition.get("hp", 60)),
			"damage": float(definition.get("damage", 8)),
			"xp_reward": enemy_level * 18 + 25,
			"gold_reward": enemy_level * 4 + 6,
			"move_speed": 1.9 if category == "wolves" else 1.3,
			"patrol_points": points,
			"terrain": _terrain
		}
		var enemy := EnemyControllerScript.new() as Node3D
		enemy.name = "Enemy_" + enemy_key
		add_child(enemy)
		enemy.call("setup", config)
		enemies.append(enemy)
	print("EnemyManager: spawned %d enemies from data/enemies.json (FBX visuals loaded: %d, fallback: %d)" % [enemies.size(), CharacterVisual.fbx_instances, CharacterVisual.fallback_instances])


func _load_definitions() -> void:
	_definitions.clear()
	if not FileAccess.file_exists(ENEMIES_PATH):
		push_error("EnemyManager: missing " + ENEMIES_PATH)
		return
	var file := FileAccess.open(ENEMIES_PATH, FileAccess.READ)
	if file == null:
		return
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if not parsed is Dictionary:
		return
	var list_value: Variant = (parsed as Dictionary).get("enemies", [])
	if list_value is Array:
		for item in list_value as Array:
			if item is Dictionary:
				var entry := item as Dictionary
				var enemy_id := String(entry.get("id", ""))
				if enemy_id != "":
					_definitions[enemy_id] = entry


func _character_for(category: String) -> String:
	match category:
		"raiders":
			return "warrok"
		"deserters":
			return "paladin"
		"storm_anomalies":
			return "skeleton"
		_:
			return "mutant"


func _ground(x: float, z: float) -> Vector3:
	var y := Layout.get_pad_height("pinewatch")
	if _terrain != null and _terrain.has_method("get_height_at"):
		y = float(_terrain.call("get_height_at", x, z))
	return Vector3(x, y + 0.06, z)
