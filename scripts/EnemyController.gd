extends Node3D
## Wandering world enemy tied to data/enemies.json (name, level, hp). Shows a
## rigged FBX character: Mutant for beasts and storm anomalies, Skeleton Zombie
## for ruins, Warrok for raiders, Paladin for deserters. The player can attack
## it (PlayerController calls take_hit); it plays the hit clip and falls over
## when its HP reaches zero. It does not damage the player.

const CharacterVisual = preload("res://scripts/CharacterVisual.gd")

var enemy_id: String = ""
var enemy_type: String = "mutant"
var character_key: String = "mutant"
var display_name: String = "Enemy"
var level: int = 1
var max_hp: float = 60.0
var hp: float = 60.0
var move_speed: float = 1.35
var patrol_points: Array[Vector3] = []

var _terrain: Node = null
var _avatar: Node3D = null
var _anim_player: AnimationPlayer = null
var _current_anim: String = ""
var _action_time: float = 0.0
var _action_cooldown: float = 0.0
var _target: Vector3 = Vector3.ZERO
var _patrol_index: int = 0
var _moving: bool = false
var _name_label: Label3D = null
var _height: float = 1.85
var _dead: bool = false
var _dead_timer: float = 0.0
var _damaged: bool = false


func setup(config: Dictionary) -> void:
	add_to_group("enemy")
	enemy_id = String(config.get("id", "enemy"))
	enemy_type = String(config.get("enemy_type", "mutant"))
	character_key = String(config.get("character_key", enemy_type))
	if not CharacterVisual.CHARACTER_FILES.has(character_key):
		character_key = "mutant"
	display_name = String(config.get("display_name", "Enemy"))
	level = maxi(int(config.get("level", 1)), 1)
	max_hp = maxf(float(config.get("max_hp", 60.0)), 1.0)
	hp = max_hp
	move_speed = float(config.get("move_speed", 1.35))
	_terrain = config.get("terrain", null) as Node
	patrol_points.clear()
	var points_value: Variant = config.get("patrol_points", [])
	if points_value is Array:
		for point in points_value as Array:
			if point is Vector3:
				patrol_points.append(point as Vector3)
	if patrol_points.is_empty():
		patrol_points.append(global_position)
	global_position = patrol_points[0]
	_target = patrol_points[0]
	_build_visual()


func _build_visual() -> void:
	_height = float(CharacterVisual.ENEMY_HEIGHTS.get(character_key, 1.85))
	var fbx := CharacterVisual.create(character_key, _height)
	if fbx != null:
		_avatar = fbx
		_avatar.name = "Avatar"
		add_child(_avatar)
		_anim_player = CharacterVisual.find_animation_player(fbx)
		_play_anim("idle", true)
	else:
		_build_fallback(_height)
	_name_label = Label3D.new()
	_name_label.name = "NameLabel"
	_name_label.position = Vector3(0.0, _height + 0.35, 0.0)
	_name_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_name_label.font_size = 22
	_name_label.outline_size = 7
	_name_label.pixel_size = 0.005
	_name_label.modulate = Color(1.0, 0.55, 0.45, 0.92)
	_name_label.outline_modulate = Color(0.05, 0.02, 0.02, 0.9)
	add_child(_name_label)
	_update_label()


func _build_fallback(height: float) -> void:
	_avatar = Node3D.new()
	_avatar.name = "Avatar"
	add_child(_avatar)
	var body := MeshInstance3D.new()
	body.name = "Body"
	var capsule := CapsuleMesh.new()
	capsule.radius = height * 0.22
	capsule.height = height
	body.mesh = capsule
	body.position = Vector3(0.0, height * 0.5, 0.0)
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.30, 0.36, 0.24) if enemy_type != "deserters" else Color(0.45, 0.42, 0.40)
	material.roughness = 0.9
	body.material_override = material
	_avatar.add_child(body)


func _update_label() -> void:
	if _name_label == null:
		return
	if _damaged:
		_name_label.text = "%s  ·  Lv %d  ·  %d/%d HP" % [display_name, level, int(ceil(hp)), int(max_hp)]
	else:
		_name_label.text = "%s  ·  Lv %d" % [display_name, level]


## Called by the player's sword attack.
func take_hit(amount: float, _from_position: Vector3) -> void:
	if _dead:
		return
	hp = maxf(hp - maxf(amount, 0.0), 0.0)
	_damaged = true
	_update_label()
	_action_time = 0.0
	if hp <= 0.0:
		_die()
		return
	_action_cooldown = 2.2
	_action_time = 0.55
	_play_anim("hit", true)


func is_alive() -> bool:
	return not _dead


func _die() -> void:
	_dead = true
	_moving = false
	_dead_timer = 3.2
	if _name_label != null:
		_name_label.visible = false
	if _anim_player != null and _anim_player.has_animation("hit"):
		_play_anim("hit", true)


func _ground_height(x: float, z: float) -> float:
	var y := global_position.y
	if _terrain != null and _terrain.has_method("get_height_at"):
		y = float(_terrain.call("get_height_at", x, z)) + 0.06
	return y


func _process(delta: float) -> void:
	if _dead:
		_dead_timer -= delta
		rotation.x = lerp_angle(rotation.x, -PI * 0.5, 1.0 - exp(-6.0 * delta))
		global_position.y = lerpf(global_position.y, _ground_height(global_position.x, global_position.z), 1.0 - exp(-8.0 * delta))
		if _dead_timer <= 0.0:
			queue_free()
		return
	if patrol_points.is_empty():
		return
	var waypoint := patrol_points[_patrol_index % patrol_points.size()]
	var offset := Vector2(global_position.x - waypoint.x, global_position.z - waypoint.z)
	if offset.length() < 0.8:
		_patrol_index = (_patrol_index + 1) % patrol_points.size()
		_target = patrol_points[_patrol_index % patrol_points.size()]
	var flat_target := Vector3(_target.x, global_position.y, _target.z)
	var to_target := flat_target - global_position
	var distance := to_target.length()
	_moving = distance > 0.35
	if _moving:
		var direction := to_target / distance
		global_position += direction * move_speed * delta
		rotation.y = lerp_angle(rotation.y, atan2(direction.x, direction.z), 1.0 - exp(-6.0 * delta))
	global_position.y = lerpf(global_position.y, _ground_height(global_position.x, global_position.z), 1.0 - exp(-10.0 * delta))
	_update_animation(delta, distance)


func _update_animation(step: float, distance: float) -> void:
	if _anim_player == null:
		return
	_action_cooldown = maxf(_action_cooldown - step, 0.0)
	if _action_time > 0.0:
		_action_time -= step
		if _action_time > 0.0:
			return
	if _action_cooldown <= 0.0 and not _moving and distance <= 0.8:
		var action := "attack" if randf() < 0.65 else "hit"
		if _anim_player.has_animation(action):
			var clip := _anim_player.get_animation(action)
			_action_time = clip.length if clip != null else 0.8
			_action_cooldown = _action_time + 4.0 + fposmod(float(absi(hash(enemy_id)) % 40), 3.0)
			_play_anim(action, true)
			return
		_action_cooldown = 2.5
	_play_anim("walk" if _moving else "idle")


func _play_anim(anim_name: String, restart: bool = false) -> void:
	if _anim_player == null or not _anim_player.has_animation(anim_name):
		return
	if _current_anim == anim_name and not restart and _anim_player.is_playing():
		return
	_current_anim = anim_name
	if restart:
		_anim_player.stop()
	_anim_player.play(anim_name, 0.15)
