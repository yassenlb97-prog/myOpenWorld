extends Node3D
## One living NPC with a 24-hour schedule: work, evening gathering, night
## indoors, and optional patrol waypoints. Visuals use the rigged FBX characters
## in res://assets/characters (with a procedural fallback shape). NPCManager
## drives three LOD tiers: full detail within 60 m, throttled
## walking (about 6 Hz) from 60 to 180 m, and hidden/frozen beyond 180 m.

const CharacterVisual = preload("res://scripts/CharacterVisual.gd")

var npc_id: String = ""
var display_name: String = ""
var role: String = ""
var faction: String = ""
var archetype_id: String = ""
var is_major: bool = false
var settlement_id: String = ""
var lines: Array = []
var greeting: String = ""
var description: String = ""

var work_pos: Vector3 = Vector3.ZERO
var evening_pos: Vector3 = Vector3.ZERO
var home_pos: Vector3 = Vector3.ZERO
var move_speed: float = 1.65
var lod_distance: float = 60.0
var patrol_points: Array[Vector3] = []

var _terrain: Node = null
var _lod_near: bool = true
var _lod_tier: int = 0
var _lod_accumulator: float = 0.0
var _tiny_details: Array[Node3D] = []
var _patrol_index: int = 0
var _indoors: bool = false
var _state: String = ""
var _target: Vector3 = Vector3.ZERO
var _phase: float = 0.0
var _walk_time: float = 0.0
var _moving: bool = false
var _avatar: Node3D = null
var _left_arm: Node3D = null
var _right_arm: Node3D = null
var _left_leg: Node3D = null
var _right_leg: Node3D = null
var _fbx_character: bool = false
var _anim_player: AnimationPlayer = null
var _current_anim: String = ""
var _action_time: float = 0.0
var _action_cooldown: float = 0.0
var _is_soldier: bool = false
var _name_label: Label3D = null
var _faction_colors: Dictionary = {
	"ironward": Color(0.23, 0.33, 0.47),
	"hollowfang": Color(0.29, 0.18, 0.37),
	"stargazers": Color(0.17, 0.24, 0.44),
	"merchant_guild": Color(0.22, 0.38, 0.27),
	"": Color(0.42, 0.33, 0.22)
}


func setup(config: Dictionary) -> void:
	add_to_group("npc")
	npc_id = String(config.get("id", "npc"))
	display_name = String(config.get("display_name", "Traveler"))
	role = String(config.get("role", "Townsfolk"))
	faction = String(config.get("faction", ""))
	archetype_id = String(config.get("archetype_id", ""))
	is_major = bool(config.get("is_major", false))
	_is_soldier = CharacterVisual.is_soldier(archetype_id, role)
	settlement_id = String(config.get("settlement_id", ""))
	lines = config.get("lines", []) as Array
	greeting = String(config.get("greeting", ""))
	description = String(config.get("description", ""))
	patrol_points.clear()
	var patrol_value: Variant = config.get("patrol_points", [])
	if patrol_value is Array:
		for point in patrol_value as Array:
			if point is Vector3:
				patrol_points.append((point as Vector3) + Vector3(0.0, 0.0, 0.0))
	var work_value: Variant = config.get("work_pos", Vector3.ZERO)
	var evening_value: Variant = config.get("evening_pos", Vector3.ZERO)
	var home_value: Variant = config.get("home_pos", Vector3.ZERO)
	work_pos = work_value as Vector3
	evening_pos = evening_value as Vector3
	home_pos = home_value as Vector3
	_terrain = config.get("terrain", null) as Node
	_phase = float(config.get("phase", int(absf(float(hash(npc_id)))) % 628) / 100.0)
	global_position = work_pos
	_state = ""
	_build_visual()
	set_process(true)


func _build_visual() -> void:
	var base_color: Color = _faction_colors.get(faction, _faction_colors[""]) as Color
	var seed_value := float(absf(float(hash(npc_id))))
	var height_scale := 1.06 if is_major else (0.94 + fposmod(seed_value * 0.003, 0.10))
	var character_key := CharacterVisual.pick_npc_character(archetype_id, role, is_major, int(seed_value), npc_id)
	var fbx := CharacterVisual.create(character_key, 1.82 if is_major else 1.74)
	if fbx != null:
		_fbx_character = true
		_avatar = fbx
		_avatar.name = "Avatar"
		_avatar.scale = Vector3.ONE * height_scale
		add_child(_avatar)
		_anim_player = CharacterVisual.find_animation_player(fbx)
		_play_anim("idle", true)
		_build_name_label()
		return
	_build_procedural_visual(base_color, seed_value, height_scale)


func _build_procedural_visual(base_color: Color, seed_value: float, height_scale: float) -> void:
	var hue_shift := Color.from_hsv(fposmod(seed_value * 0.0007, 1.0), 0.35, 0.82)
	var tunic := base_color.lerp(hue_shift, 0.28)
	var trim := Color(0.80, 0.65, 0.30) if is_major else base_color.darkened(0.28)
	var skin := Color(0.83, 0.64, 0.48).lerp(Color(0.62, 0.45, 0.33), fposmod(seed_value * 0.013, 0.65))
	var trousers := Color(0.18, 0.17, 0.19)
	var boots := Color(0.15, 0.11, 0.08)

	var tunic_mat := _make_material(tunic, 0.88)
	var trim_mat := _make_material(trim, 0.62, 0.25 if is_major else 0.0)
	var skin_mat := _make_material(skin, 0.74)
	var trousers_mat := _make_material(trousers, 0.9)
	var boots_mat := _make_material(boots, 0.86)
	var dark_mat := _make_material(Color(0.08, 0.07, 0.06), 0.7)
	var hair_mat := _make_material(Color(0.22, 0.15, 0.10).lerp(Color(0.45, 0.34, 0.22), fposmod(seed_value * 0.017, 1.0)), 0.9)

	_avatar = Node3D.new()
	_avatar.name = "Avatar"
	_avatar.scale = Vector3.ONE * height_scale
	add_child(_avatar)

	_add_capsule(_avatar, "Torso", 0.25, 0.78, Vector3(0.0, 1.16, 0.0), tunic_mat)
	_add_capsule(_avatar, "Hips", 0.22, 0.36, Vector3(0.0, 0.84, 0.0), trousers_mat)
	_add_sphere(_avatar, "Head", 0.19, Vector3(0.0, 1.70, 0.0), skin_mat, 14)
	_tiny_details.append(_add_sphere(_avatar, "Nose", 0.035, Vector3(0.0, 1.68, -0.185), skin_mat, 8))
	_tiny_details.append(_add_sphere(_avatar, "EyeL", 0.022, Vector3(-0.07, 1.735, -0.172), dark_mat, 8))
	_tiny_details.append(_add_sphere(_avatar, "EyeR", 0.022, Vector3(0.07, 1.735, -0.172), dark_mat, 8))
	# Faction-colored shoulder mantle / scarf.
	_tiny_details.append(_add_capsule(_avatar, "Mantle", 0.285, 0.26, Vector3(0.0, 1.46, 0.0), trim_mat))
	if is_major:
		_tiny_details.append(_add_cylinder(_avatar, "HatBrim", 0.27, 0.30, 0.04, Vector3(0.0, 1.87, 0.0), trim_mat))
		_tiny_details.append(_add_cylinder(_avatar, "HatCrown", 0.15, 0.20, 0.17, Vector3(0.0, 1.95, 0.0), trim_mat))
		_tiny_details.append(_add_box(_avatar, "Tabard", Vector3(0.24, 0.52, 0.05), Vector3(0.0, 1.13, -0.245), trim_mat))
	else:
		_tiny_details.append(_add_sphere(_avatar, "Hair", 0.205, Vector3(0.0, 1.77, 0.045), hair_mat, 12))

	# Arms.
	_left_arm = Node3D.new()
	_left_arm.name = "LeftArm"
	_left_arm.position = Vector3(-0.335, 1.44, 0.0)
	_left_arm.rotation.z = -0.10
	_avatar.add_child(_left_arm)
	_add_capsule(_left_arm, "ArmMesh", 0.078, 0.56, Vector3(0.0, -0.27, 0.0), tunic_mat)
	_tiny_details.append(_add_sphere(_left_arm, "Hand", 0.072, Vector3(0.0, -0.56, 0.0), skin_mat, 8))
	_right_arm = Node3D.new()
	_right_arm.name = "RightArm"
	_right_arm.position = Vector3(0.335, 1.44, 0.0)
	_right_arm.rotation.z = 0.10
	_avatar.add_child(_right_arm)
	_add_capsule(_right_arm, "ArmMesh", 0.078, 0.56, Vector3(0.0, -0.27, 0.0), tunic_mat)
	_tiny_details.append(_add_sphere(_right_arm, "Hand", 0.072, Vector3(0.0, -0.56, 0.0), skin_mat, 8))

	# Legs and boots.
	_left_leg = Node3D.new()
	_left_leg.name = "LeftLeg"
	_left_leg.position = Vector3(-0.125, 0.82, 0.0)
	_avatar.add_child(_left_leg)
	_add_capsule(_left_leg, "LegMesh", 0.105, 0.68, Vector3(0.0, -0.34, 0.0), trousers_mat)
	_add_box(_left_leg, "Boot", Vector3(0.19, 0.17, 0.31), Vector3(0.0, -0.72, -0.05), boots_mat)
	_right_leg = Node3D.new()
	_right_leg.name = "RightLeg"
	_right_leg.position = Vector3(0.125, 0.82, 0.0)
	_avatar.add_child(_right_leg)
	_add_capsule(_right_leg, "LegMesh", 0.105, 0.68, Vector3(0.0, -0.34, 0.0), trousers_mat)
	_add_box(_right_leg, "Boot", Vector3(0.19, 0.17, 0.31), Vector3(0.0, -0.72, -0.05), boots_mat)
	_build_name_label()


func _build_name_label() -> void:
	_name_label = Label3D.new()
	_name_label.name = "NameLabel"
	_name_label.text = display_name
	_name_label.position = Vector3(0.0, 2.32, 0.0)
	_name_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_name_label.font_size = 26
	_name_label.outline_size = 8
	_name_label.pixel_size = 0.0052
	_name_label.modulate = Color(1.0, 0.90, 0.66) if is_major else Color(0.92, 0.95, 1.0, 0.86)
	_name_label.outline_modulate = Color(0.03, 0.04, 0.06, 0.9)
	_name_label.no_depth_test = false
	add_child(_name_label)


func _make_material(color: Color, roughness: float, metallic: float = 0.0) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	material.metallic = metallic
	return material


func _add_capsule(parent: Node3D, node_name: String, radius: float, height: float, at: Vector3, material: Material) -> MeshInstance3D:
	var mesh := CapsuleMesh.new()
	mesh.radius = radius
	mesh.height = height
	mesh.radial_segments = 10
	mesh.rings = 4
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = mesh
	instance.position = at
	instance.material_override = material
	parent.add_child(instance)
	return instance


func _add_sphere(parent: Node3D, node_name: String, radius: float, at: Vector3, material: Material, segments: int = 10) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = segments
	mesh.rings = maxi(segments / 2, 4)
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = mesh
	instance.position = at
	instance.material_override = material
	parent.add_child(instance)
	return instance


func _add_box(parent: Node3D, node_name: String, box_size: Vector3, at: Vector3, material: Material) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = box_size
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = mesh
	instance.position = at
	instance.material_override = material
	parent.add_child(instance)
	return instance


func _add_cylinder(parent: Node3D, node_name: String, top_radius: float, bottom_radius: float, height: float, at: Vector3, material: Material) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = top_radius
	mesh.bottom_radius = bottom_radius
	mesh.height = height
	mesh.radial_segments = 12
	mesh.rings = 1
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = mesh
	instance.position = at
	instance.material_override = material
	parent.add_child(instance)
	return instance


func set_lod_tier(tier: int) -> void:
	var clamped := clampi(tier, 0, 2)
	if clamped == _lod_tier:
		return
	_lod_tier = clamped
	_lod_near = clamped < 2
	_lod_accumulator = 0.0
	if clamped == 2:
		set_process(false)
		visible = false
		return
	set_process(true)
	var detailed := clamped == 0
	if _name_label != null:
		_name_label.visible = detailed
	for detail in _tiny_details:
		if detail != null:
			detail.visible = detailed
	visible = not _indoors


func set_lod_active(active: bool) -> void:
	set_lod_tier(0 if active else 2)


func get_lod_tier() -> int:
	return _lod_tier


func can_interact() -> bool:
	return _lod_tier == 0 and not _indoors and visible


func get_schedule_name() -> String:
	if _state == "night":
		return "Indoors"
	if _state == "evening":
		return "Evening"
	return "Work"


func _update_schedule(hour: float) -> void:
	var target_state := "work"
	if hour >= 21.5 or hour < 6.5:
		target_state = "night"
	elif hour >= 17.0:
		target_state = "evening"
	if target_state == _state:
		return
	_state = target_state
	if _state == "night":
		_indoors = false
		_target = home_pos
	elif _state == "evening":
		_indoors = false
		_target = evening_pos
	else:
		_indoors = false
		_target = work_pos


func _process(delta: float) -> void:
	if _lod_tier == 2:
		return
	var step := delta
	if _lod_tier == 1:
		_lod_accumulator += delta
		if _lod_accumulator < 0.16:
			return
		step = _lod_accumulator
		_lod_accumulator = 0.0
	var tod := get_tree().get_first_node_in_group("time_of_day")
	var hour := 12.0
	if tod != null:
		var value: Variant = tod.get("time_hours")
		if typeof(value) == TYPE_FLOAT or typeof(value) == TYPE_INT:
			hour = float(value)
	var was_indoor := _indoors
	_update_schedule(hour)
	if _state == "night" and _indoors:
		visible = false
		return
	if was_indoor and _state != "night":
		_indoors = false
	visible = true

	if _state == "work" and not patrol_points.is_empty():
		var waypoint := patrol_points[_patrol_index % patrol_points.size()]
		var waypoint_offset := Vector2(global_position.x - waypoint.x, global_position.z - waypoint.z)
		if waypoint_offset.length() < 0.7:
			_patrol_index = (_patrol_index + 1) % patrol_points.size()
		_target = patrol_points[_patrol_index % patrol_points.size()]

	var flat_target := Vector3(_target.x, global_position.y, _target.z)
	var to_target := flat_target - global_position
	var distance := to_target.length()
	_moving = distance > 0.30
	if _moving:
		var direction := to_target / distance
		global_position += direction * move_speed * step
		rotation.y = lerp_angle(rotation.y, atan2(direction.x, direction.z), 1.0 - exp(-7.0 * step))
		_walk_time += step * 7.2
	else:
		_walk_time += step * 1.2

	# Keep feet on the terrain.
	var ground_y := global_position.y
	if _terrain != null and _terrain.has_method("get_height_at"):
		ground_y = float(_terrain.call("get_height_at", global_position.x, global_position.z)) + 0.06
	global_position.y = lerpf(global_position.y, ground_y, 1.0 - exp(-10.0 * step))

	if _state == "night" and distance <= 0.45:
		_indoors = true
		visible = false
		return

	var swing := sin(_walk_time) * (0.55 if _moving else 0.0)
	var blend := 1.0 - exp(-12.0 * step)
	if _left_leg != null:
		_left_leg.rotation.x = lerpf(_left_leg.rotation.x, swing, blend)
	if _right_leg != null:
		_right_leg.rotation.x = lerpf(_right_leg.rotation.x, -swing, blend)
	if _left_arm != null:
		_left_arm.rotation.x = lerpf(_left_arm.rotation.x, -swing * 0.85, blend)
	if _right_arm != null:
		_right_arm.rotation.x = lerpf(_right_arm.rotation.x, swing * 0.85, blend)
	if _avatar != null:
		var bob := absf(sin(_walk_time)) * 0.025 if _moving else 0.0
		_avatar.position.y = lerpf(_avatar.position.y, bob, blend)
	if _fbx_character:
		_update_fbx_animation(step, distance, _moving)


## Picks the clip for the current moment. Guards, patrols, and soldiers drill
## with the sword-and-shield slash and take hit reactions; other townsfolk use
## the talk and taking-item clips as small idle gestures.
func _pick_action() -> String:
	if _is_soldier:
		return "attack" if randf() < 0.75 else "hit"
	if is_major or archetype_id == "tavern_patron" or archetype_id == "wanderer" or archetype_id == "merchant" or archetype_id == "market_vendor" or archetype_id == "noble_servant":
		return "talk"
	return "item"


func _update_fbx_animation(step: float, distance: float, moving: bool) -> void:
	if _anim_player == null:
		return
	_action_cooldown = maxf(_action_cooldown - step, 0.0)
	if _action_time > 0.0:
		_action_time -= step
		if _action_time > 0.0:
			return
	if _action_cooldown <= 0.0 and not moving and distance <= 0.6:
		var action := _pick_action()
		if action != "" and _anim_player.has_animation(action):
			var clip := _anim_player.get_animation(action)
			_action_time = clip.length if clip != null else 0.8
			_action_cooldown = _action_time + 5.0 + fposmod(float(absi(hash(npc_id)) % 60), 4.0)
			_play_anim(action, true)
			return
		_action_cooldown = 2.5
	_play_anim("walk" if moving else "idle")


func _play_anim(anim_name: String, restart: bool = false) -> void:
	if _anim_player == null or not _anim_player.has_animation(anim_name):
		return
	if _current_anim == anim_name and not restart and _anim_player.is_playing():
		return
	_current_anim = anim_name
	if restart:
		_anim_player.stop()
	_anim_player.play(anim_name, 0.15)
