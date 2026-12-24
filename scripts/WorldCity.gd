extends Node3D
## Clean, decoupled world/city container.
## Character scenes can be added as siblings and positioned from SpawnPoints
## without changing Terrain, Water, City, Props, or Weather nodes.

class_name WorldCity

@export var city_radius: float = 500.0

var spawn_points: Array[Node3D] = []


func _ready() -> void:
	add_to_group("world_city")
	_collect_spawn_points()


func _collect_spawn_points() -> void:
	spawn_points.clear()
	var spawn_root := get_node_or_null("SpawnPoints")
	if spawn_root == null:
		return
	for child in spawn_root.get_children():
		if child is Node3D:
			spawn_points.append(child as Node3D)


func get_player_spawn() -> Transform3D:
	if spawn_points.is_empty():
		return global_transform
	return spawn_points[0].global_transform


func get_all_spawn_points() -> Array[Node3D]:
	return spawn_points.duplicate()