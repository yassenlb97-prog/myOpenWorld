extends Node3D
## Smoothly blends Clear, Foggy, and Rain weather. Press T to cycle weather.
## Rain uses a GPU particle volume that follows the player. Wetness is passed
## to the terrain, foliage, and water shaders.

enum Weather { CLEAR, FOGGY, RAIN }

const WEATHER_NAMES: Array[String] = ["Clear", "Foggy", "Rain"]
const RAIN_COLOR := Color(0.72, 0.82, 0.96, 0.30)

signal weather_changed(weather_name: String)

@export_category("Weather")
@export var starting_weather: Weather = Weather.CLEAR
@export_range(1.0, 30.0, 0.5) var transition_seconds: float = 6.0
@export_range(500, 20000, 100) var rain_particles: int = 1800
@export var rain_follow_height: float = 13.0
## Shared wind direction (x, z) sent to the ocean and the foliage shaders.
@export var wind_direction: Vector2 = Vector2(0.82, 0.57)
@export var base_foam_width: float = 2.0

# Smoothed state for this frame. TimeOfDayManager and HUD read these values.
var current_weather: Weather = Weather.CLEAR
var clear_weight: float = 1.0
var fog_weight: float = 0.0
var rain_weight: float = 0.0
var weather_light_multiplier: float = 1.0
var weather_fog_multiplier: float = 1.0
var weather_sky_multiplier: float = 1.0
var wetness: float = 0.0

var _rain: GPUParticles3D = null
var _terrain_mat: ShaderMaterial = null
var _water_mat: ShaderMaterial = null
var _foliage_mats: Array[ShaderMaterial] = []
var _tod: Node = null
var _city: Node = null
var _start_ms: int = 0


func _ready() -> void:
	add_to_group("weather")
	current_weather = starting_weather
	clear_weight = 1.0 if current_weather == Weather.CLEAR else 0.0
	fog_weight = 1.0 if current_weather == Weather.FOGGY else 0.0
	rain_weight = 1.0 if current_weather == Weather.RAIN else 0.0
	_start_ms = Time.get_ticks_msec()
	_tod = get_node_or_null("../TimeOfDay")
	_city = get_node_or_null("../City")
	_build_rain_particles()
	_discover_materials()
	_update_derived_values()
	_push_shader_values()
	if _rain != null:
		_rain.emitting = rain_weight > 0.015
		_rain.amount_ratio = clampf(rain_weight, 0.0, 1.0)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var key := event as InputEventKey
		if key.pressed and not key.echo and (key.physical_keycode == KEY_T or key.keycode == KEY_T):
			cycle_weather()


func _process(delta: float) -> void:
	var step := delta / maxf(transition_seconds, 0.1)
	clear_weight = move_toward(clear_weight, 1.0 if current_weather == Weather.CLEAR else 0.0, step)
	fog_weight = move_toward(fog_weight, 1.0 if current_weather == Weather.FOGGY else 0.0, step)
	rain_weight = move_toward(rain_weight, 1.0 if current_weather == Weather.RAIN else 0.0, step)

	var target_wetness := 0.0
	if current_weather == Weather.RAIN:
		target_wetness = 1.0
	elif current_weather == Weather.FOGGY:
		target_wetness = 0.30
	wetness = move_toward(wetness, target_wetness, delta / maxf(transition_seconds * 1.6, 0.1))

	_update_derived_values()
	_push_shader_values()

	if _rain != null:
		_rain.emitting = rain_weight > 0.015
		_rain.amount_ratio = clampf(rain_weight, 0.0, 1.0)
		var player := get_tree().get_first_node_in_group("player") as Node3D
		if player != null:
			_rain.global_position = player.global_position + Vector3(0.0, rain_follow_height, 0.0)


func cycle_weather() -> void:
	current_weather = ((int(current_weather) + 1) % 3) as Weather
	weather_changed.emit(WEATHER_NAMES[int(current_weather)])


func get_weather_name() -> String:
	return WEATHER_NAMES[int(current_weather)]


func reset_to_start() -> void:
	current_weather = starting_weather
	clear_weight = 1.0 if current_weather == Weather.CLEAR else 0.0
	fog_weight = 1.0 if current_weather == Weather.FOGGY else 0.0
	rain_weight = 1.0 if current_weather == Weather.RAIN else 0.0
	wetness = 0.0
	_update_derived_values()
	_push_shader_values()
	if _rain != null:
		_rain.emitting = rain_weight > 0.015
		_rain.amount_ratio = clampf(rain_weight, 0.0, 1.0)
	weather_changed.emit(get_weather_name())


func get_save_data() -> Dictionary:
	return {"weather": int(current_weather)}


func apply_save_data(data: Dictionary) -> void:
	var weather_index := clampi(int(data.get("weather", int(current_weather))), 0, 2)
	current_weather = weather_index as Weather
	clear_weight = 1.0 if current_weather == Weather.CLEAR else 0.0
	fog_weight = 1.0 if current_weather == Weather.FOGGY else 0.0
	rain_weight = 1.0 if current_weather == Weather.RAIN else 0.0
	wetness = 1.0 if current_weather == Weather.RAIN else (0.30 if current_weather == Weather.FOGGY else 0.0)
	_update_derived_values()
	_push_shader_values()
	if _rain != null:
		_rain.emitting = rain_weight > 0.015
		_rain.amount_ratio = clampf(rain_weight, 0.0, 1.0)
	weather_changed.emit(get_weather_name())


func _update_derived_values() -> void:
	weather_light_multiplier = clampf(1.0 - 0.30 * fog_weight - 0.56 * rain_weight + 0.08 * fog_weight * rain_weight, 0.25, 1.0)
	weather_fog_multiplier = 1.0 + 3.6 * fog_weight + 2.4 * rain_weight
	weather_sky_multiplier = clampf(1.0 - 0.32 * fog_weight - 0.56 * rain_weight, 0.25, 1.0)


func _discover_materials() -> void:
	var terrain := get_node_or_null("../Terrain")
	if terrain != null:
		var mat: Variant = terrain.get("terrain_material")
		if mat is ShaderMaterial:
			_terrain_mat = mat

	var water := get_node_or_null("../Water") as MeshInstance3D
	if water != null:
		var water_mat := water.material_override as ShaderMaterial
		if water_mat != null:
			use_water_compat_shader_if_needed(water_mat)
			_water_mat = water_mat

	var props := get_node_or_null("../Props")
	if props != null:
		for child in props.get_children():
			if child is MultiMeshInstance3D:
				var mmi := child as MultiMeshInstance3D
				var mat := mmi.material_override as ShaderMaterial
				if mat != null and not _foliage_mats.has(mat):
					_foliage_mats.append(mat)


## The Web build runs on the Compatibility (WebGL 2) renderer. The depth
## texture that the desktop water shader reads is not reliable there, so the
## water turns solid white. Swap to the simpler shader on that renderer.
static func use_water_compat_shader_if_needed(water_mat: ShaderMaterial) -> void:
	if water_mat == null:
		return
	if RenderingServer.get_current_rendering_method() != "gl_compatibility":
		return
	var compat := load("res://shaders/water_compat.gdshader") as Shader
	if compat != null:
		water_mat.shader = compat


func _push_shader_values() -> void:
	# Shared animation clock and wind: the ocean and the foliage read these.
	var u_time := float(Time.get_ticks_msec() - _start_ms) / 1000.0
	var wind_dir := wind_direction.normalized() if wind_direction.length_squared() > 0.0001 else Vector2(0.82, 0.57)
	var foam_width := base_foam_width + rain_weight * 2.2 + wetness * 0.5
	# One shared gust curve drives wave height, foam streaks and tree sway.
	var gust := 0.84 + 0.16 * sin(u_time * 0.31) + 0.09 * sin(u_time * 0.73 + 1.3) + 0.05 * sin(u_time * 1.57 + 2.1) + rain_weight * 0.16 + fog_weight * 0.05

	if _terrain_mat != null:
		_terrain_mat.set_shader_parameter("wetness", wetness)
	if _water_mat != null:
		_water_mat.set_shader_parameter("u_time", u_time)
		_water_mat.set_shader_parameter("u_wind_dir", wind_dir)
		_water_mat.set_shader_parameter("wetness", wetness)
		_water_mat.set_shader_parameter("rain_amount", rain_weight)
		_water_mat.set_shader_parameter("foam_width", foam_width)
		_water_mat.set_shader_parameter("wave_strength", 1.0 + rain_weight * 0.35 + fog_weight * 0.06)
		_water_mat.set_shader_parameter("wave_speed", 1.0 + rain_weight * 0.22)
		_water_mat.set_shader_parameter("u_gust", gust)
		if _tod != null and _tod.has_method("get_water_sun_state"):
			var state: Dictionary = _tod.call("get_water_sun_state") as Dictionary
			_water_mat.set_shader_parameter("u_sun_dir", state.get("dir", Vector3(0.35, 0.62, 0.40)))
			_water_mat.set_shader_parameter("u_sun_color", state.get("color", Color(1.0, 0.86, 0.68)))
			_water_mat.set_shader_parameter("u_sun_intensity", float(state.get("intensity", 1.0)))
			_water_mat.set_shader_parameter("u_sky_tint", state.get("sky", Color(0.62, 0.78, 0.94)))
	for mat in _foliage_mats:
		if mat != null:
			mat.set_shader_parameter("wetness", wetness)
			mat.set_shader_parameter("u_time", u_time)
			mat.set_shader_parameter("u_wind_dir", wind_dir)
			mat.set_shader_parameter("u_gust", gust)
	if _city != null and _city.has_method("apply_weather_wetness"):
		_city.call("apply_weather_wetness", wetness, rain_weight)


func _build_rain_particles() -> void:
	_rain = GPUParticles3D.new()
	_rain.name = "RainParticles"
	_rain.amount = rain_particles
	_rain.lifetime = 1.35
	_rain.preprocess = 0.5
	_rain.explosiveness = 0.0
	_rain.randomness = 0.6
	_rain.local_coords = false
	_rain.fixed_fps = 0
	_rain.emitting = false
	_rain.amount_ratio = 0.0
	_rain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_rain.visibility_aabb = AABB(Vector3(-60.0, -55.0, -60.0), Vector3(120.0, 90.0, 120.0))
	_rain.extra_cull_margin = 64.0

	var process := ParticleProcessMaterial.new()
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	process.emission_box_extents = Vector3(24.0, 0.6, 24.0)
	process.direction = Vector3(0.13, -1.0, 0.06)
	process.spread = 4.0
	process.initial_velocity_min = 26.0
	process.initial_velocity_max = 34.0
	process.gravity = Vector3(0.0, -7.0, 0.0)
	process.scale_min = 0.55
	process.scale_max = 1.05
	process.color = Color(1.0, 1.0, 1.0, 1.0)
	_rain.process_material = process

	var streak := QuadMesh.new()
	streak.size = Vector2(0.014, 0.62)
	var streak_material := StandardMaterial3D.new()
	streak_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	streak_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	streak_material.albedo_color = RAIN_COLOR
	streak_material.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	streak_material.billboard_keep_scale = true
	streak_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	streak_material.disable_receive_shadows = true
	streak.material = streak_material
	_rain.draw_pass_1 = streak

	add_child(_rain)
	_rain.global_position = Vector3(0.0, 25.0, 0.0)
