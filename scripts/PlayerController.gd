extends CharacterBody3D
## Third-person explorer controller with standard camera-relative controls:
## W = forward, S = back, A / D = strafe left / right, Shift = sprint, Space =
## jump, C = crouch. Also has coyote time, jump buffering, sprint stamina, an
## orbit spring-arm camera, and a toggleable headlamp.

@export_category("Movement")
@export var walk_speed: float = 4.9
@export var sprint_speed: float = 8.5
@export var crouch_speed: float = 2.7
@export var ground_acceleration: float = 24.0
@export var ground_deceleration: float = 30.0
@export var air_acceleration: float = 7.5
@export var jump_velocity: float = 6.1
@export var gravity: float = 18.0
@export_range(0.05, 0.5, 0.01) var coyote_time: float = 0.12
@export_range(0.05, 0.5, 0.01) var jump_buffer_time: float = 0.12
@export var turn_speed: float = 12.0

@export_category("Camera")
@export var mouse_sensitivity: float = 0.0024
@export var default_camera_pitch: float = -0.24
@export_range(-1.45, 0.0, 0.01) var min_pitch: float = -1.15
@export_range(0.0, 1.2, 0.01) var max_pitch: float = 0.55
@export var camera_distance: float = 5.6
@export var camera_height: float = 1.65
@export var crouch_camera_height: float = 1.08
@export var base_fov: float = 68.0
@export var sprint_fov: float = 75.0
@export var camera_smoothing: float = 14.0
@export var start_camera_yaw_degrees: float = 39.0

@export_category("Stamina")
@export var max_stamina: float = 100.0
@export var stamina_drain: float = 17.0
@export var stamina_regen: float = 24.0
@export var stamina_regen_delay: float = 0.65

@export_category("Body")
@export var stand_body_height: float = 1.8
@export var crouch_body_height: float = 1.15

# Public state for HUD and weather.
var stamina: float = 100.0
var is_sprinting: bool = false
var is_exhausted: bool = false
var headlamp_on: bool = false
var input_locked: bool = false
var camera_yaw: float = 0.0
var camera_pitch: float = -0.24

# Public combat / progression state for HUD, enemies, and save files.
var max_hp: float = 100.0
var hp: float = 100.0
var hurt_flash: float = 0.0
var is_blocking: bool = false
var block_count: int = 0
var parry_count: int = 0
var level: int = 1
var xp: int = 0
var gold: int = 0
var kills: int = 0

var _crouching: bool = false
var _coyote_timer: float = 0.0
var _jump_buffer: float = 0.0
var _stamina_hold: float = 0.0
var _step_time: float = 0.0
var _visual_speed: float = 0.0
var _target_avatar_yaw: float = 0.0
var _current_fov: float = 68.0
var _current_cam_height: float = 1.65
var _spawn_position: Vector3 = Vector3.ZERO
var _spawn_yaw: float = 0.0
var _terrain: Node = null
var _water_level: float = 0.0
var _collision_capsule: CapsuleShape3D = null

@onready var _collision: CollisionShape3D = $CollisionShape3D
@onready var _avatar: Node3D = $Avatar
@onready var _camera_pivot: Node3D = $CameraPivot
@onready var _spring_arm: SpringArm3D = $CameraPivot/SpringArm3D
@onready var _camera: Camera3D = $CameraPivot/SpringArm3D/Camera3D
@onready var _headlamp: SpotLight3D = $Headlamp

const CharacterVisual = preload("res://scripts/CharacterVisual.gd")

var _left_arm: Node3D = null
var _right_arm: Node3D = null
var _left_leg: Node3D = null
var _right_leg: Node3D = null
var _fbx_character: bool = false
var _anim_player: AnimationPlayer = null
var _current_anim: String = ""
var _attack_time: float = 0.0
var _attack_cooldown: float = 0.0
var _attack_hit_done: bool = false
var _block_time: float = 0.0
var _last_hurt_ms: int = -100000
var _shake: float = 0.0
var _hitstop_until_ms: int = 0

const PARRY_WINDOW := 0.22

# Quick-switch camera presets (V): third person, low shore view, aerial view.
enum CameraMode { THIRD_PERSON, SHORE, AERIAL }
var camera_mode: CameraMode = CameraMode.THIRD_PERSON
const CAMERA_MODE_NAMES: Array[String] = ["Third Person", "Shore", "Aerial"]


func _ready() -> void:
	add_to_group("player")
	stamina = max_stamina
	_collision_capsule = _collision.shape as CapsuleShape3D
	if _collision_capsule != null:
		_collision_capsule.height = stand_body_height
		_collision.position.y = stand_body_height * 0.5

	_terrain = get_node_or_null("../Terrain")
	var spawn_xz := Vector2(14.0, 26.0)
	if _terrain != null and _terrain.has_method("get_spawn_xz"):
		spawn_xz = _terrain.call("get_spawn_xz") as Vector2
	var spawn_y := 9.5
	if _terrain != null and _terrain.has_method("get_height_at"):
		spawn_y = float(_terrain.call("get_height_at", spawn_xz.x, spawn_xz.y))
		_water_level = float(_terrain.call("get_water_level"))

	_spawn_position = Vector3(spawn_xz.x, spawn_y + stand_body_height * 0.5 + 0.08, spawn_xz.y)
	global_position = _spawn_position
	_spawn_yaw = deg_to_rad(start_camera_yaw_degrees)
	camera_yaw = _spawn_yaw
	camera_pitch = default_camera_pitch
	_target_avatar_yaw = _spawn_yaw
	_avatar.rotation.y = _spawn_yaw

	_camera_pivot.rotation = Vector3(0.0, camera_yaw, 0.0)
	_current_cam_height = camera_height
	_camera_pivot.position.y = _current_cam_height
	_spring_arm.rotation.x = camera_pitch
	_spring_arm.spring_length = camera_distance
	_spring_arm.margin = 0.2

	_current_fov = base_fov
	_camera.fov = base_fov
	_camera.current = true
	# Keep depth of field off on the Web renderer to protect the frame rate.
	if _camera.attributes != null and RenderingServer.get_current_rendering_method() == "gl_compatibility":
		_camera.attributes.dof_blur_far_enabled = false
		_camera.attributes.dof_blur_near_enabled = false

	_setup_avatar()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion:
		var motion := event as InputEventMouseMotion
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			camera_yaw -= motion.relative.x * mouse_sensitivity
			# Mouse down looks down: the camera moves higher on the spring arm.
			camera_pitch = clampf(camera_pitch - motion.relative.y * mouse_sensitivity, min_pitch, max_pitch)
	elif event is InputEventMouseButton:
		var button := event as InputEventMouseButton
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			if button.pressed and button.button_index == MOUSE_BUTTON_LEFT:
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
				get_viewport().set_input_as_handled()
			return
		if button.button_index == MOUSE_BUTTON_LEFT:
			if button.pressed and not input_locked:
				_start_attack()
				get_viewport().set_input_as_handled()
		elif button.button_index == MOUSE_BUTTON_RIGHT:
			if input_locked:
				return
			if button.pressed:
				_start_block()
			else:
				_stop_block()
		elif button.pressed and button.button_index == MOUSE_BUTTON_WHEEL_UP:
			camera_distance = clampf(camera_distance - 0.5, 3.4, 9.0)
		elif button.pressed and button.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			camera_distance = clampf(camera_distance + 0.5, 3.4, 9.0)
	elif event is InputEventKey:
		var key := event as InputEventKey
		if not key.pressed or key.echo:
			return
		if key.keycode == KEY_ESCAPE or key.physical_keycode == KEY_ESCAPE:
			if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
				Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			else:
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		elif (key.physical_keycode == KEY_V or key.keycode == KEY_V) and not input_locked:
			_cycle_camera_mode()
		elif (key.physical_keycode == KEY_SPACE or key.keycode == KEY_SPACE) and not input_locked:
			_jump_buffer = jump_buffer_time
		elif key.physical_keycode == KEY_F or key.keycode == KEY_F:
			_toggle_headlamp()


func _physics_process(delta: float) -> void:
	var grounded := is_on_floor()
	if grounded:
		_coyote_timer = coyote_time
	else:
		_coyote_timer = maxf(_coyote_timer - delta, 0.0)
	_jump_buffer = maxf(_jump_buffer - delta, 0.0)

	var wants_crouch := Input.is_physical_key_pressed(KEY_C)
	_set_crouching(wants_crouch)

	# Standard camera-relative movement input: W forward, S back, A / D strafe.
	# Arrow keys work too. X axis = left/right, Y axis = back (+1) / forward (-1).
	var input := Vector2.ZERO
	if not input_locked:
		if Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP):
			input.y -= 1.0
		if Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN):
			input.y += 1.0
		if Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT):
			input.x -= 1.0
		if Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT):
			input.x += 1.0
	if input.length_squared() > 1.0:
		input = input.normalized()

	# Forward is the flat direction the camera looks in. Right is 90 degrees to it.
	var yaw := _camera_pivot.rotation.y
	var forward := Vector3(-sin(yaw), 0.0, -cos(yaw))
	var right := Vector3(cos(yaw), 0.0, -sin(yaw))
	var direction := forward * -input.y + right * input.x
	if direction.length_squared() > 1.0:
		direction = direction.normalized()
	var has_input := direction.length_squared() > 0.001

	# Sprint with Shift (while moving, not crouching, not exhausted).
	if is_exhausted and stamina >= max_stamina * 0.22:
		is_exhausted = false
	var wants_sprint := Input.is_physical_key_pressed(KEY_SHIFT) and has_input and not _crouching and not is_exhausted
	is_sprinting = wants_sprint
	if is_sprinting:
		stamina = maxf(stamina - stamina_drain * delta, 0.0)
		_stamina_hold = stamina_regen_delay
		if stamina <= 0.01:
			is_exhausted = true
			is_sprinting = false
	else:
		_stamina_hold = maxf(_stamina_hold - delta, 0.0)
		if _stamina_hold <= 0.0:
			stamina = minf(stamina + stamina_regen * delta, max_stamina)

	var target_speed := walk_speed
	if _crouching:
		target_speed = crouch_speed
	elif is_sprinting:
		target_speed = sprint_speed
	elif is_exhausted:
		target_speed = walk_speed * 0.82
	if is_blocking:
		target_speed = minf(target_speed, walk_speed * 0.6)
	var target_horizontal := direction * target_speed if has_input else Vector3.ZERO

	var horizontal := Vector3(velocity.x, 0.0, velocity.z)
	if has_input:
		var acceleration := ground_acceleration if grounded else air_acceleration
		horizontal = horizontal.move_toward(target_horizontal, acceleration * delta)
	else:
		var deceleration := ground_deceleration if grounded else air_acceleration * 0.35
		horizontal = horizontal.move_toward(Vector3.ZERO, deceleration * delta)
	velocity.x = horizontal.x
	velocity.z = horizontal.z

	# Jump with buffer and coyote time.
	if _jump_buffer > 0.0 and _coyote_timer > 0.0 and not _crouching:
		velocity.y = jump_velocity
		_jump_buffer = 0.0
		_coyote_timer = 0.0
		grounded = false
	if grounded:
		velocity.y = -2.0
	else:
		velocity.y -= gravity * delta

	move_and_slide()

	# Sword attack timing: the hit lands partway through the swing.
	_attack_cooldown = maxf(_attack_cooldown - delta, 0.0)
	if _attack_time > 0.0:
		_attack_time = maxf(_attack_time - delta, 0.0)
		if not _attack_hit_done and _attack_time <= 0.42:
			_attack_hit_done = true
			_apply_attack_hit()

	# Stay inside the playable island and recover from deep water.
	global_position.x = clampf(global_position.x, -506.0, 506.0)
	global_position.z = clampf(global_position.z, -506.0, 506.0)
	if global_position.y < _water_level - 2.2 or global_position.y < -60.0:
		_respawn()


func _process(delta: float) -> void:
	# Release a short hit-stop freeze once its real-time window has passed.
	if _hitstop_until_ms > 0 and Time.get_ticks_msec() >= _hitstop_until_ms:
		_hitstop_until_ms = 0
		Engine.time_scale = 1.0

	# Combat feedback timers and slow out-of-combat health regeneration.
	if is_blocking:
		_block_time += delta
	hurt_flash = maxf(hurt_flash - delta * 1.9, 0.0)
	if hp > 0.0 and hp < max_hp and Time.get_ticks_msec() - _last_hurt_ms > 6000:
		hp = minf(hp + 4.0 * delta, max_hp)

	# Camera orbit and smooth height / FOV changes.
	_camera_pivot.rotation.y = camera_yaw
	var target_height := crouch_camera_height if _crouching else camera_height
	if camera_mode == CameraMode.SHORE:
		target_height = 0.85 if not _crouching else 0.70
	elif camera_mode == CameraMode.AERIAL:
		target_height = 6.5
	_current_cam_height = lerpf(_current_cam_height, target_height, 1.0 - exp(-camera_smoothing * delta))
	_camera_pivot.position.y = _current_cam_height
	_spring_arm.rotation.x = camera_pitch
	_spring_arm.spring_length = camera_distance

	# Short camera shake on hits, blocks, and parries.
	_shake = maxf(_shake - delta * 3.4, 0.0)
	if _shake > 0.001:
		_camera.h_offset = randf_range(-1.0, 1.0) * _shake * 0.14
		_camera.v_offset = randf_range(-1.0, 1.0) * _shake * 0.14
	else:
		_camera.h_offset = 0.0
		_camera.v_offset = 0.0

	var target_fov := sprint_fov if (is_sprinting and is_on_floor()) else base_fov
	if _crouching:
		target_fov = base_fov - 4.0
	_current_fov = lerpf(_current_fov, target_fov, 1.0 - exp(-7.0 * delta))
	_camera.fov = _current_fov

	# Headlamp sits at the explorer's head and follows the camera aim.
	if _headlamp.visible:
		var head_position := global_position + Vector3(0.0, _current_cam_height + 0.10, 0.0)
		_headlamp.global_transform = Transform3D(_camera.global_transform.basis, head_position)

	_update_avatar(delta)


func get_camera_yaw() -> float:
	return camera_yaw


func get_stamina_ratio() -> float:
	return clampf(stamina / maxf(max_stamina, 1.0), 0.0, 1.0)


func _set_crouching(value: bool) -> void:
	if value == _crouching:
		return
	_crouching = value
	if _collision_capsule != null:
		var target_height := crouch_body_height if _crouching else stand_body_height
		_collision_capsule.height = target_height
		_collision.position.y = target_height * 0.5


func _cycle_camera_mode() -> void:
	camera_mode = ((int(camera_mode) + 1) % 3) as CameraMode
	match camera_mode:
		CameraMode.THIRD_PERSON:
			camera_distance = 5.6
			camera_pitch = default_camera_pitch
		CameraMode.SHORE:
			# Low, wide shot close to the water line.
			camera_distance = 8.4
			camera_pitch = -0.05
		CameraMode.AERIAL:
			# High wide shot for sightseeing.
			camera_distance = 21.0
			camera_pitch = -0.82
	var tutorial := get_tree().get_first_node_in_group("tutorial_ui")
	if tutorial != null and tutorial.has_method("show_toast"):
		tutorial.call("show_toast", "Camera: %s  -  press V to switch" % CAMERA_MODE_NAMES[int(camera_mode)])


func _toggle_headlamp() -> void:
	headlamp_on = not headlamp_on
	_headlamp.visible = headlamp_on


func _respawn() -> void:
	velocity = Vector3.ZERO
	_attack_time = 0.0
	_attack_cooldown = 0.0
	_attack_hit_done = false
	is_blocking = false
	_block_time = 0.0
	hp = max_hp
	global_position = _spawn_position
	camera_yaw = _spawn_yaw
	camera_pitch = default_camera_pitch
	_target_avatar_yaw = _spawn_yaw
	_avatar.rotation.y = _spawn_yaw
	_coyote_timer = 0.0
	_jump_buffer = 0.0


# =============================================================================
# Procedural explorer avatar
# =============================================================================

func _setup_avatar() -> void:
	# Prefer the rigged FBX paladin. Fall back to the procedural shape when the
	# FBX is not imported yet.
	var fbx := CharacterVisual.create("paladin", 1.84, true)
	if fbx != null:
		_avatar.add_child(fbx)
		_fbx_character = true
		_anim_player = CharacterVisual.find_animation_player(fbx)
		_play_anim("idle", true)
		return
	_setup_procedural_avatar()


func _setup_procedural_avatar() -> void:
	var jacket := _make_material(Color(0.78, 0.36, 0.13), 0.82)
	var jacket_dark := _make_material(Color(0.56, 0.24, 0.09), 0.85)
	var pants := _make_material(Color(0.12, 0.17, 0.27), 0.88)
	var skin := _make_material(Color(0.83, 0.62, 0.46), 0.72)
	var boots := _make_material(Color(0.16, 0.115, 0.08), 0.82)
	var hat := _make_material(Color(0.31, 0.23, 0.15), 0.86)
	var pack := _make_material(Color(0.28, 0.34, 0.22), 0.90)
	var roll := _make_material(Color(0.64, 0.53, 0.35), 0.92)
	var eye := _make_material(Color(0.06, 0.05, 0.045), 0.5)

	# Torso, hips, head.
	_add_capsule(_avatar, "Torso", 0.27, 0.86, Vector3(0.0, 1.22, 0.0), jacket)
	_add_capsule(_avatar, "Hips", 0.235, 0.40, Vector3(0.0, 0.89, 0.0), pants)
	_add_cylinder(_avatar, "Neck", 0.095, 0.105, 0.16, Vector3(0.0, 1.62, 0.0), skin)
	_add_sphere(_avatar, "Head", 0.205, Vector3(0.0, 1.79, 0.0), skin)
	_add_sphere(_avatar, "Nose", 0.042, Vector3(0.0, 1.77, -0.20), skin)
	_add_sphere(_avatar, "EyeL", 0.024, Vector3(-0.075, 1.825, -0.19), eye)
	_add_sphere(_avatar, "EyeR", 0.024, Vector3(0.075, 1.825, -0.19), eye)
	_add_capsule(_avatar, "Scarf", 0.145, 0.16, Vector3(0.0, 1.61, 0.0), jacket_dark)

	# Wide-brim explorer hat.
	_add_cylinder(_avatar, "HatBrim", 0.30, 0.335, 0.045, Vector3(0.0, 1.945, 0.0), hat)
	_add_cylinder(_avatar, "HatCrown", 0.175, 0.225, 0.19, Vector3(0.0, 2.04, 0.0), hat)
	_add_cylinder(_avatar, "HatBand", 0.228, 0.232, 0.045, Vector3(0.0, 1.985, 0.0), jacket_dark)

	# Backpack and bedroll on the back (+Z is behind the explorer).
	_add_box(_avatar, "Backpack", Vector3(0.42, 0.50, 0.23), Vector3(0.0, 1.27, 0.32), pack)
	_add_box(_avatar, "BackpackPocket", Vector3(0.30, 0.20, 0.08), Vector3(0.0, 1.16, 0.455), pack)
	var bedroll := _add_cylinder(_avatar, "Bedroll", 0.075, 0.075, 0.52, Vector3(0.0, 1.60, 0.36), roll)
	bedroll.rotation.z = PI * 0.5

	# Arms: pivot nodes let the limbs swing while walking.
	_left_arm = _add_limb_pivot("LeftArm", Vector3(-0.355, 1.50, 0.0), -0.11)
	_add_capsule(_left_arm, "ArmMesh", 0.085, 0.58, Vector3(0.0, -0.275, 0.0), jacket)
	_add_sphere(_left_arm, "Hand", 0.078, Vector3(0.0, -0.575, 0.0), skin)
	_right_arm = _add_limb_pivot("RightArm", Vector3(0.355, 1.50, 0.0), 0.11)
	_add_capsule(_right_arm, "ArmMesh", 0.085, 0.58, Vector3(0.0, -0.275, 0.0), jacket)
	_add_sphere(_right_arm, "Hand", 0.078, Vector3(0.0, -0.575, 0.0), skin)

	# Legs and boots.
	_left_leg = _add_limb_pivot("LeftLeg", Vector3(-0.14, 0.88, 0.0), 0.0)
	_add_capsule(_left_leg, "LegMesh", 0.115, 0.74, Vector3(0.0, -0.37, 0.0), pants)
	_add_box(_left_leg, "Boot", Vector3(0.21, 0.18, 0.34), Vector3(0.0, -0.78, -0.055), boots)
	_right_leg = _add_limb_pivot("RightLeg", Vector3(0.14, 0.88, 0.0), 0.0)
	_add_capsule(_right_leg, "LegMesh", 0.115, 0.74, Vector3(0.0, -0.37, 0.0), pants)
	_add_box(_right_leg, "Boot", Vector3(0.21, 0.18, 0.34), Vector3(0.0, -0.78, -0.055), boots)


func _make_material(color: Color, roughness: float, metallic: float = 0.0) -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	material.metallic = metallic
	return material


func _add_limb_pivot(pivot_name: String, pivot_position: Vector3, side_tilt: float) -> Node3D:
	var pivot := Node3D.new()
	pivot.name = pivot_name
	pivot.position = pivot_position
	pivot.rotation.z = side_tilt
	_avatar.add_child(pivot)
	return pivot


func _add_capsule(parent: Node3D, node_name: String, radius: float, height: float, at: Vector3, material: Material) -> MeshInstance3D:
	var mesh := CapsuleMesh.new()
	mesh.radius = radius
	mesh.height = height
	mesh.radial_segments = 20
	mesh.rings = 6
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = mesh
	instance.position = at
	instance.material_override = material
	parent.add_child(instance)
	return instance


func _add_sphere(parent: Node3D, node_name: String, radius: float, at: Vector3, material: Material) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = 24
	mesh.rings = 12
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
	mesh.radial_segments = 20
	mesh.rings = 1
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = mesh
	instance.position = at
	instance.material_override = material
	parent.add_child(instance)
	return instance


func _update_avatar(delta: float) -> void:
	var horizontal_speed := Vector2(velocity.x, velocity.z).length()
	_visual_speed = lerpf(_visual_speed, horizontal_speed, 1.0 - exp(-10.0 * delta))

	if horizontal_speed > 0.35:
		_target_avatar_yaw = atan2(-velocity.x, -velocity.z)
	_avatar.rotation.y = lerp_angle(_avatar.rotation.y, _target_avatar_yaw, 1.0 - exp(-turn_speed * delta))

	# Smooth crouch squash. Feet stay on the ground.
	var target_scale_y := 0.72 if _crouching else 1.0
	var avatar_scale := _avatar.scale
	avatar_scale.y = lerpf(avatar_scale.y, target_scale_y, 1.0 - exp(-13.0 * delta))
	_avatar.scale = avatar_scale

	if _fbx_character:
		_update_fbx_animation()
		return

	var moving_ratio := clampf(_visual_speed / sprint_speed, 0.0, 1.0)
	var walking_ratio := clampf(_visual_speed / walk_speed, 0.0, 1.15)
	var grounded := is_on_floor()
	if grounded and _visual_speed > 0.3:
		_step_time += delta * (5.5 + _visual_speed * 1.15)
	else:
		_step_time += delta * 1.2

	var swing := sin(_step_time) * (0.26 + 0.56 * moving_ratio) * walking_ratio * (1.0 if grounded else 0.25)
	var blend := 1.0 - exp(-14.0 * delta)
	if _left_leg != null:
		_left_leg.rotation.x = lerpf(_left_leg.rotation.x, swing, blend)
	if _right_leg != null:
		_right_leg.rotation.x = lerpf(_right_leg.rotation.x, -swing, blend)
	if _left_arm != null:
		_left_arm.rotation.x = lerpf(_left_arm.rotation.x, -swing * 0.8, blend)
	if _right_arm != null:
		_right_arm.rotation.x = lerpf(_right_arm.rotation.x, swing * 0.8, blend)

	var bob := absf(sin(_step_time)) * 0.035 * walking_ratio * (1.0 if grounded else 0.0)
	_avatar.position.y = lerpf(_avatar.position.y, bob, blend)


func _update_fbx_animation() -> void:
	if _anim_player == null:
		return
	if _attack_time > 0.0:
		return
	var wanted := "idle"
	if _visual_speed > 0.35:
		wanted = "run" if (_visual_speed > (walk_speed + sprint_speed) * 0.5 or is_sprinting) else "walk"
	_play_anim(wanted)


func _play_anim(anim_name: String, restart: bool = false) -> void:
	if _anim_player == null or not _anim_player.has_animation(anim_name):
		return
	if _current_anim == anim_name and not restart and _anim_player.is_playing():
		return
	_current_anim = anim_name
	if restart:
		_anim_player.stop()
	_anim_player.play(anim_name, 0.18)


# =============================================================================
# Save / load support
# =============================================================================

func _exit_tree() -> void:
	if Engine.time_scale < 0.99:
		Engine.time_scale = 1.0


func get_save_data() -> Dictionary:
	return {
		"position": [global_position.x, global_position.y, global_position.z],
		"camera_yaw": camera_yaw,
		"camera_pitch": camera_pitch,
		"stamina": stamina,
		"hp": hp,
		"max_hp": max_hp,
		"level": level,
		"xp": xp,
		"gold": gold,
		"kills": kills,
		"camera_distance": camera_distance
	}


func apply_save_data(data: Dictionary) -> void:
	var pos_value: Variant = data.get("position", null)
	if pos_value is Array and (pos_value as Array).size() == 3:
		var pos := pos_value as Array
		global_position = Vector3(float(pos[0]), float(pos[1]), float(pos[2]))
		_spawn_position = global_position
	velocity = Vector3.ZERO
	camera_yaw = float(data.get("camera_yaw", camera_yaw))
	camera_pitch = clampf(float(data.get("camera_pitch", camera_pitch)), min_pitch, max_pitch)
	_target_avatar_yaw = camera_yaw
	_avatar.rotation.y = camera_yaw
	_camera_pivot.rotation.y = camera_yaw
	stamina = clampf(float(data.get("stamina", max_stamina)), 0.0, max_stamina)
	is_exhausted = false
	is_sprinting = false
	_attack_time = 0.0
	_attack_cooldown = 0.0
	_attack_hit_done = false
	max_hp = maxf(float(data.get("max_hp", 100.0)), 1.0)
	hp = clampf(float(data.get("hp", max_hp)), 1.0, max_hp)
	level = maxi(int(data.get("level", 1)), 1)
	xp = maxi(int(data.get("xp", 0)), 0)
	gold = maxi(int(data.get("gold", 0)), 0)
	kills = maxi(int(data.get("kills", 0)), 0)
	camera_distance = clampf(float(data.get("camera_distance", 5.6)), 3.4, 9.0)
	is_blocking = false
	hurt_flash = 0.0


func reset_to_spawn() -> void:
	stamina = max_stamina
	is_exhausted = false
	is_sprinting = false
	_crouching = false
	max_hp = 100.0
	hp = max_hp
	level = 1
	xp = 0
	gold = 0
	kills = 0
	block_count = 0
	parry_count = 0
	is_blocking = false
	hurt_flash = 0.0
	camera_distance = 5.6
	_avatar.scale = Vector3.ONE
	_respawn()


# =============================================================================
# Sword attack
# =============================================================================

func _start_attack() -> void:
	if _attack_cooldown > 0.0 or input_locked or get_tree().paused:
		return
	_attack_cooldown = 0.62
	_attack_time = 0.56
	_attack_hit_done = false
	is_blocking = false
	_play_anim("attack", true)
	_play_sfx("swing", -8.0)


func _start_block() -> void:
	if get_tree().paused or _attack_time > 0.0:
		return
	is_blocking = true
	_block_time = 0.0
	block_count += 1
	_target_avatar_yaw = camera_yaw
	_avatar.rotation.y = camera_yaw


func _stop_block() -> void:
	is_blocking = false


## Called by enemies. Returns 0 for a normal hit, 1 for a block, 2 for a parry.
func take_damage(amount: float, from_position: Vector3) -> int:
	if get_tree().paused or hp <= 0.0:
		return 0
	if is_blocking:
		var to_attacker := from_position - global_position
		to_attacker.y = 0.0
		var facing := Vector3(-sin(_avatar.rotation.y), 0.0, -cos(_avatar.rotation.y))
		if to_attacker.length() > 0.01 and facing.dot(to_attacker.normalized()) > 0.05:
			if _block_time <= PARRY_WINDOW:
				parry_count += 1
				_shake = maxf(_shake, 0.55)
				_play_sfx("block", -3.0)
				_spawn_floating_text("PARRY", Color(1.0, 0.90, 0.45), global_position + Vector3(0.0, 2.2, 0.0))
				return 2
			amount *= 0.25
			_shake = maxf(_shake, 0.25)
			_play_sfx("block", -8.0)
			_spawn_floating_text("Blocked", Color(0.75, 0.85, 1.0), global_position + Vector3(0.0, 2.2, 0.0))
			hp = maxf(hp - amount, 1.0)
			_last_hurt_ms = Time.get_ticks_msec()
			hurt_flash = maxf(hurt_flash, 0.35)
			return 1
	hp = maxf(hp - amount, 0.0)
	_last_hurt_ms = Time.get_ticks_msec()
	hurt_flash = 1.0
	_shake = maxf(_shake, 0.6)
	_play_sfx("hurt", -4.0)
	_spawn_floating_text("-%d" % int(round(amount)), Color(1.0, 0.42, 0.36), global_position + Vector3(0.0, 2.1, 0.0))
	if hp <= 0.0:
		_defeat()
	return 0


func _defeat() -> void:
	_spawn_floating_text("You fell...", Color(1.0, 0.55, 0.45), global_position + Vector3(0.0, 2.4, 0.0))
	_notify_toast("You fell. The wayfarer wakes at the camp.")
	_respawn()


func xp_to_next() -> int:
	return 100 + (level - 1) * 85


func grant_kill_rewards(enemy_name: String, xp_gain: int, gold_gain: int) -> void:
	kills += 1
	gold += gold_gain
	xp += xp_gain
	_spawn_floating_text("+%d XP  +%d Gold" % [xp_gain, gold_gain], Color(1.0, 0.86, 0.45), global_position + Vector3(0.0, 2.35, 0.0))
	var leveled := false
	while true:
		var need := xp_to_next()
		if xp < need:
			break
		xp -= need
		level += 1
		max_hp += 10.0
		hp = max_hp
		leveled = true
	if leveled:
		_play_sfx("chime", -3.0)
		_spawn_floating_text("LEVEL UP  ·  Lv %d" % level, Color(1.0, 0.92, 0.55), global_position + Vector3(0.0, 2.85, 0.0))
		_notify_toast("Level up! You are now level %d." % level)


## Hits living enemies in a short cone in front of the player.
func _apply_attack_hit() -> void:
	var facing := Vector3(-sin(_avatar.rotation.y), 0.0, -cos(_avatar.rotation.y)).normalized()
	var damage := 34.0
	var hits := 0
	for node in get_tree().get_nodes_in_group("enemy"):
		var enemy := node as Node3D
		if enemy == null or not is_instance_valid(enemy):
			continue
		var to_enemy := enemy.global_position - global_position
		to_enemy.y = 0.0
		var distance := to_enemy.length()
		if distance > 2.9:
			continue
		if distance > 0.35 and facing.dot(to_enemy / distance) < 0.35:
			continue
		if enemy.has_method("take_hit"):
			enemy.call("take_hit", damage, global_position)
			hits += 1
			_spawn_floating_text("%d" % int(damage), Color(1.0, 0.95, 0.82), enemy.global_position + Vector3(0.0, 1.9, 0.0))
	if hits > 0:
		_play_sfx("hit", -3.0)
		_shake = maxf(_shake, 0.35)
		_hitstop_until_ms = Time.get_ticks_msec() + 55
		Engine.time_scale = 0.08


func _spawn_floating_text(text: String, color: Color, world_pos: Vector3) -> void:
	var label := Label3D.new()
	label.text = text
	label.font_size = 48
	label.outline_size = 12
	label.pixel_size = 0.0022
	label.fixed_size = true
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.modulate = color
	label.outline_modulate = Color(0.03, 0.02, 0.02, 0.95)
	var host: Node = get_parent()
	if host == null:
		host = self
	host.add_child(label)
	label.global_position = world_pos
	var tween := label.create_tween()
	tween.set_parallel(true)
	tween.tween_property(label, "global_position", world_pos + Vector3(0.0, 1.1, 0.0), 0.75).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(label, "modulate:a", 0.0, 0.75).set_ease(Tween.EASE_IN)
	tween.tween_property(label, "outline_modulate:a", 0.0, 0.75)
	tween.chain().tween_callback(label.queue_free)


func _play_sfx(sound_name: String, volume_db: float = -7.0) -> void:
	var audio := get_tree().get_first_node_in_group("audio")
	if audio != null and audio.has_method("play_sfx"):
		audio.call("play_sfx", sound_name, volume_db)


func _notify_toast(text: String) -> void:
	var ui := get_tree().get_first_node_in_group("tutorial_ui")
	if ui != null and ui.has_method("show_toast"):
		ui.call("show_toast", text)
