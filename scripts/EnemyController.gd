extends Node3D
## Wandering world enemy tied to data/enemies.json (name, level, hp, damage).
## Patrols its spawn area, chases the player inside its aggro range, telegraphs
## every attack with a bright name plate and a 0.55 s wind-up, then calls
## PlayerController.take_damage (which can block or parry). A parry staggers the
## enemy. The player's sword calls take_hit; kills grant XP and gold.

const CharacterVisual = preload("res://scripts/CharacterVisual.gd")
const AGGRO_RANGE := 11.0
const LEASH_RANGE := 26.0
const ATTACK_RANGE := 2.3
const WINDUP_TIME := 0.55
const RECOVER_TIME := 0.8
const STAGGER_HIT_TIME := 0.35
const PARRY_STAGGER_TIME := 2.0

var enemy_id: String = ""
var enemy_type: String = "mutant"
var character_key: String = "mutant"
var display_name: String = "Enemy"
var level: int = 1
var max_hp: float = 60.0
var hp: float = 60.0
var damage: float = 8.0
var xp_reward: int = 25
var gold_reward: int = 6
var move_speed: float = 1.35
var patrol_points: Array[Vector3] = []

var _terrain: Node = null
var _avatar: Node3D = null
var _anim_player: AnimationPlayer = null
var _current_anim: String = ""
var _target: Vector3 = Vector3.ZERO
var _patrol_index: int = 0
var _moving: bool = false
var _name_label: Label3D = null
var _height: float = 1.85
var _dead: bool = false
var _dead_timer: float = 0.0
var _damaged: bool = false
var _aggro: bool = false
var _windup: float = 0.0
var _recover: float = 0.0
var _stagger: float = 0.0
var _knockback: Vector3 = Vector3.ZERO
var _player: Node3D = null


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
	damage = maxf(float(config.get("damage", 8.0)), 1.0)
	xp_reward = maxi(int(config.get("xp_reward", 25)), 1)
	gold_reward = maxi(int(config.get("gold_reward", 6)), 0)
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
	if _name_label == null or _dead:
		return
	var prefix := "!"
	var text := "%s  ·  Lv %d" % [display_name, level]
	if _damaged:
		text = "%s  ·  Lv %d  ·  %d/%d HP" % [display_name, level, int(ceil(hp)), int(max_hp)]
	if _windup > 0.0:
		_name_label.text = "%s  %s" % [text, prefix]
		_name_label.modulate = Color(1.0, 0.88, 0.35, 1.0)
		_name_label.outline_modulate = Color(0.25, 0.10, 0.02, 0.95)
	else:
		_name_label.text = text
		_name_label.modulate = Color(1.0, 0.55, 0.45, 0.92)
		_name_label.outline_modulate = Color(0.05, 0.02, 0.02, 0.9)


## Called by the player's sword attack.
func take_hit(amount: float, from_position: Vector3) -> void:
	if _dead:
		return
	hp = maxf(hp - maxf(amount, 0.0), 0.0)
	_damaged = true
	_aggro = true
	_windup = 0.0
	_recover = 0.0
	if hp <= 0.0:
		_die()
		return
	var away := global_position - from_position
	away.y = 0.0
	if away.length() > 0.01:
		_knockback = away.normalized() * 4.5
	_stagger = STAGGER_HIT_TIME
	_play_anim("hit", true)
	_update_label()


func is_alive() -> bool:
	return not _dead


func _die() -> void:
	_dead = true
	_moving = false
	_dead_timer = 3.2
	_windup = 0.0
	if _name_label != null:
		_name_label.visible = false
	_play_anim("hit", true)
	_play_sound("enemy_die", -5.0)
	var target := _resolve_player()
	if target != null and target.has_method("grant_kill_rewards"):
		target.call("grant_kill_rewards", display_name, xp_reward, gold_reward)


func _resolve_player() -> Node3D:
	if _player == null or not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player") as Node3D
	return _player


func _play_sound(sound_name: String, volume_db: float = -7.0) -> void:
	var audio := get_tree().get_first_node_in_group("audio")
	if audio != null and audio.has_method("play_sfx"):
		audio.call("play_sfx", sound_name, volume_db)


func _ground_height(x: float, z: float) -> float:
	var y := global_position.y
	if _terrain != null and _terrain.has_method("get_height_at"):
		y = float(_terrain.call("get_height_at", x, z)) + 0.06
	return y


func _settle_on_ground(delta: float) -> void:
	global_position.y = lerpf(global_position.y, _ground_height(global_position.x, global_position.z), 1.0 - exp(-10.0 * delta))


func _apply_knockback(delta: float) -> void:
	if _knockback.length_squared() < 0.01:
		_knockback = Vector3.ZERO
		return
	global_position += _knockback * delta
	_knockback = _knockback.move_toward(Vector3.ZERO, 22.0 * delta)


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

	var target := _resolve_player()
	var player_alive := target != null and is_instance_valid(target) and float(target.get("hp")) > 0.0
	var to_player := Vector3.ZERO
	var distance := 9999.0
	if player_alive:
		to_player = target.global_position - global_position
		to_player.y = 0.0
		distance = to_player.length()

	# Staggered by a hit or a parry: cannot act, open to a counter attack.
	if _stagger > 0.0:
		_stagger = maxf(_stagger - delta, 0.0)
		_apply_knockback(delta)
		_settle_on_ground(delta)
		_play_anim("idle" if _stagger <= 0.15 else "hit")
		if _stagger <= 0.0:
			_update_label()
		return

	# Wind-up: the attack lands when the timer runs out.
	if _windup > 0.0:
		_windup -= delta
		if distance < 6.0 and distance > 0.01:
			rotation.y = lerp_angle(rotation.y, atan2(to_player.x, to_player.z), 1.0 - exp(-10.0 * delta))
		_apply_knockback(delta)
		_settle_on_ground(delta)
		if _windup <= 0.0:
			_finish_attack(distance)
		return

	# Recovery after an attack: a clear opening for the player.
	if _recover > 0.0:
		_recover = maxf(_recover - delta, 0.0)
		_apply_knockback(delta)
		_settle_on_ground(delta)
		_play_anim("idle")
		return

	if player_alive:
		if distance <= AGGRO_RANGE:
			_aggro = true
		elif distance > LEASH_RANGE:
			_aggro = false

	if _aggro and player_alive:
		if distance <= ATTACK_RANGE:
			_begin_attack(to_player, distance)
			return
		_chase_player(to_player, distance, delta)
		return

	_patrol(delta)


func _patrol(delta: float) -> void:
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
	_apply_knockback(delta)
	_settle_on_ground(delta)
	_play_anim("walk" if _moving else "idle")


func _chase_player(to_player: Vector3, distance: float, delta: float) -> void:
	_moving = true
	var direction := to_player / maxf(distance, 0.001)
	var chase_speed := move_speed * 1.75
	global_position += direction * chase_speed * delta
	rotation.y = lerp_angle(rotation.y, atan2(direction.x, direction.z), 1.0 - exp(-8.0 * delta))
	_apply_knockback(delta)
	_settle_on_ground(delta)
	_play_anim("run" if chase_speed > 2.0 else "walk")


func _begin_attack(to_player: Vector3, distance: float) -> void:
	_windup = WINDUP_TIME
	_moving = false
	if distance > 0.01:
		rotation.y = atan2(to_player.x, to_player.z)
	_play_anim("attack", true)
	_update_label()
	_play_sound("swing", -14.0)


func _finish_attack(distance: float) -> void:
	_update_label()
	var target := _resolve_player()
	if target == null or not is_instance_valid(target):
		_recover = RECOVER_TIME
		return
	if distance <= ATTACK_RANGE + 0.8 and target.has_method("take_damage"):
		var result := int(target.call("take_damage", damage, global_position))
		if result == 2:
			# Parried: the enemy is stunned and open to a counter attack.
			_stagger = PARRY_STAGGER_TIME
			_aggro = true
			_play_anim("hit", true)
			_update_label()
			return
	_recover = RECOVER_TIME


func _play_anim(anim_name: String, restart: bool = false) -> void:
	if _anim_player == null or not _anim_player.has_animation(anim_name):
		return
	if _current_anim == anim_name and not restart and _anim_player.is_playing():
		return
	_current_anim = anim_name
	if restart:
		_anim_player.stop()
	_anim_player.play(anim_name, 0.15)
