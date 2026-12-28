extends Node3D
## Drives a 24-hour sky, sun, moon, fog, exposure, and ambient light cycle.
## Hold [ or ] to scrub time. WeatherSystem supplies multipliers for fog/light.
## Press G to cycle the Graphics Quality preset: High / Medium / Low.

enum GraphicsQuality { HIGH, MEDIUM, LOW }
const QUALITY_NAMES: Array[String] = ["High", "Medium", "Low"]

signal quality_changed(quality_name: String)

@export_category("Time of Day")
@export_range(0.0, 24.0, 0.01) var start_hour: float = 15.25
@export_range(30.0, 7200.0, 1.0) var day_length_seconds: float = 600.0
@export_range(0.1, 12.0, 0.1) var scrub_hours_per_second: float = 2.5
@export var pause_cycle: bool = false

@export_category("Look")
@export_range(0.5, 2.0, 0.01) var exposure: float = 1.0
@export_range(0.5, 2.0, 0.01) var fog_baseline: float = 1.0

var quality_level: GraphicsQuality = GraphicsQuality.MEDIUM
var time_hours: float = 0.0
var daylight: float = 1.0
var night: float = 0.0
var golden: float = 0.0
var twilight: float = 0.0
var sun_elevation: float = 0.0
# Latest sun state shared with the ocean shader through WeatherSystem.gd.
var sun_light_dir: Vector3 = Vector3(0.35, 0.62, 0.40)
var sun_light_color: Color = Color(1.0, 0.92, 0.80)
var sun_light_energy: float = 1.4

var _sun: DirectionalLight3D = null
var _moon: DirectionalLight3D = null
var _world_env: WorldEnvironment = null
var _environment: Environment = null
var _sky_mat: ProceduralSkyMaterial = null
var _weather: Node = null
var _sky_stops: Array[Dictionary] = []


func _ready() -> void:
	add_to_group("time_of_day")
	time_hours = fposmod(start_hour, 24.0)
	_sun = get_node_or_null("Sun") as DirectionalLight3D
	_moon = get_node_or_null("Moon") as DirectionalLight3D
	_world_env = get_node_or_null("WorldEnvironment") as WorldEnvironment
	_weather = get_node_or_null("../Weather")
	_build_sky_stops()
	_build_environment()
	if _is_compat_renderer():
		quality_level = GraphicsQuality.LOW
	_apply_time_of_day()
	_apply_quality()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey:
		var key := event as InputEventKey
		if key.pressed and not key.echo and (key.physical_keycode == KEY_G or key.keycode == KEY_G):
			cycle_quality()


func cycle_quality() -> void:
	quality_level = ((int(quality_level) + 1) % 3) as GraphicsQuality
	_apply_time_of_day()
	quality_changed.emit(get_quality_name())
	print("Graphics quality: %s" % get_quality_name())


func get_quality_name() -> String:
	return QUALITY_NAMES[int(quality_level)]


func refresh_quality() -> void:
	_apply_quality()


static func _is_compat_renderer() -> bool:
	return RenderingServer.get_current_rendering_method() == "gl_compatibility"


func _apply_quality() -> void:
	if _environment == null:
		return
	var compat := _is_compat_renderer()
	var level := 2 if compat else int(quality_level)
	var grass_scale := 1.0
	var sun_distance := 240.0
	var moon_distance := 130.0
	if level == 0:
		_environment.sdfgi_enabled = true
		_environment.ssr_enabled = true
		_environment.volumetric_fog_enabled = true
		_environment.glow_enabled = true
		_environment.ssao_enabled = true
		_environment.sdfgi_cascades = 3
		_environment.sdfgi_min_cell_size = 0.4
		_environment.sdfgi_cascade0_distance = 28.0
		_environment.sdfgi_max_distance = 288.0
		_environment.sdfgi_energy = 0.9
		_environment.volumetric_fog_length = 120.0
		grass_scale = 1.0
		sun_distance = 240.0
		moon_distance = 130.0
	elif level == 1:
		_environment.sdfgi_enabled = true
		_environment.ssr_enabled = true
		_environment.volumetric_fog_enabled = true
		_environment.glow_enabled = true
		_environment.ssao_enabled = true
		_environment.sdfgi_cascades = 2
		_environment.sdfgi_min_cell_size = 0.45
		_environment.sdfgi_cascade0_distance = 32.0
		_environment.sdfgi_max_distance = 224.0
		_environment.sdfgi_energy = 0.85
		_environment.volumetric_fog_length = 110.0
		grass_scale = 0.50
		sun_distance = 160.0
		moon_distance = 95.0
	else:
		_environment.sdfgi_enabled = false
		_environment.ssr_enabled = false
		_environment.volumetric_fog_enabled = false
		_environment.glow_enabled = false
		_environment.ssao_enabled = false
		_environment.sdfgi_cascades = 2
		_environment.sdfgi_min_cell_size = 0.60
		_environment.sdfgi_cascade0_distance = 48.0
		_environment.sdfgi_max_distance = 192.0
		_environment.sdfgi_energy = 0.8
		grass_scale = 0.22
		sun_distance = 95.0
		moon_distance = 70.0
	if compat:
		# WebGL: one cheap shadow map, no post effects, thin grass.
		sun_distance = 78.0
		grass_scale = 0.12
		var vp := get_viewport()
		if vp != null:
			vp.msaa_3d = Viewport.MSAA_DISABLED
			vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
			vp.use_debanding = false
		RenderingServer.directional_shadow_atlas_set_size(1024, false)
	if _sun != null:
		_sun.shadow_enabled = true
		if compat:
			_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
		else:
			_sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
		_sun.directional_shadow_max_distance = sun_distance
		_sun.shadow_blur = 1.4 if compat else 1.0
	if _moon != null:
		_moon.shadow_enabled = not compat
		_moon.directional_shadow_max_distance = moon_distance
	var props := get_tree().get_first_node_in_group("props")
	if props != null and props.has_method("set_grass_density_scale"):
		props.call("set_grass_density_scale", grass_scale)


func _process(delta: float) -> void:
	var scrub := 0.0
	if Input.is_physical_key_pressed(KEY_BRACKETRIGHT):
		scrub += 1.0
	if Input.is_physical_key_pressed(KEY_BRACKETLEFT):
		scrub -= 1.0

	if not is_zero_approx(scrub):
		time_hours = fposmod(time_hours + scrub * scrub_hours_per_second * delta, 24.0)
	elif not pause_cycle and day_length_seconds > 0.0:
		time_hours = fposmod(time_hours + (24.0 / day_length_seconds) * delta, 24.0)

	_apply_time_of_day()


func _build_environment() -> void:
	if _world_env == null:
		push_error("TimeOfDayManager: WorldEnvironment child is missing.")
		return

	_environment = Environment.new()
	_sky_mat = ProceduralSkyMaterial.new()
	_sky_mat.sky_top_color = Color(0.18, 0.43, 0.77)
	_sky_mat.sky_horizon_color = Color(0.74, 0.84, 0.93)
	_sky_mat.sky_curve = 0.12
	_sky_mat.ground_bottom_color = Color(0.20, 0.17, 0.13)
	_sky_mat.ground_horizon_color = Color(0.74, 0.84, 0.93)
	_sky_mat.ground_curve = 0.08
	_sky_mat.sun_angle_max = 9.0
	_sky_mat.sun_curve = 0.08
	_sky_mat.use_debanding = true

	var sky := Sky.new()
	sky.sky_material = _sky_mat
	sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	sky.radiance_size = Sky.RADIANCE_SIZE_128

	# --- Core sky and ambient ------------------------------------------------
	_environment.background_mode = Environment.BG_SKY
	_environment.sky = sky
	_environment.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	_environment.ambient_light_sky_contribution = 0.55
	_environment.ambient_light_color = Color(0.52, 0.66, 0.86)
	_environment.ambient_light_energy = 0.8
	_environment.reflected_light_source = Environment.REFLECTION_SOURCE_SKY

	# --- Cinematic ACES tonemapping and color grading ------------------------
	_environment.tonemap_mode = Environment.TONE_MAPPER_ACES
	_environment.tonemap_exposure = exposure
	_environment.tonemap_white = 1.2
	_environment.adjustment_enabled = true
	_environment.adjustment_brightness = 1.0
	_environment.adjustment_contrast = 1.035
	_environment.adjustment_saturation = 1.0

	# --- Screen-space reflections -------------------------------------------
	_environment.ssr_enabled = true
	_environment.ssr_max_steps = 32
	_environment.ssr_fade_in = 0.15
	_environment.ssr_fade_out = 2.0
	_environment.ssr_depth_tolerance = 0.25

	# --- Screen-space ambient occlusion -------------------------------------
	_environment.ssao_enabled = true
	_environment.ssao_radius = 1.4
	_environment.ssao_intensity = 2.2
	_environment.ssao_power = 1.5
	_environment.ssao_detail = 0.5
	_environment.ssao_light_affect = 0.15

	# --- SDFGI global illumination ------------------------------------------
	_environment.sdfgi_enabled = true
	_environment.sdfgi_use_occlusion = true
	_environment.sdfgi_read_sky_light = true
	_environment.sdfgi_bounce_feedback = 0.55
	_environment.sdfgi_cascades = 4
	_environment.sdfgi_min_cell_size = 0.3
	_environment.sdfgi_cascade0_distance = 24.0
	_environment.sdfgi_max_distance = 384.0
	_environment.sdfgi_y_scale = Environment.SDFGI_Y_SCALE_100_PERCENT
	_environment.sdfgi_energy = 0.9
	_environment.sdfgi_normal_bias = 1.0
	_environment.sdfgi_probe_bias = 1.2

	# --- Bloom ---------------------------------------------------------------
	_environment.glow_enabled = true
	_environment.glow_intensity = 0.42
	_environment.glow_strength = 0.78
	_environment.glow_bloom = 0.075
	_environment.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	_environment.glow_hdr_threshold = 1.15
	_environment.glow_hdr_scale = 1.25

	# --- Depth fog and volumetric fog ---------------------------------------
	_environment.fog_enabled = true
	_environment.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	_environment.fog_light_color = Color(0.72, 0.80, 0.88)
	_environment.fog_light_energy = 0.6
	_environment.fog_sun_scatter = 0.25
	_environment.fog_density = 0.0006
	_environment.fog_aerial_perspective = 0.35
	_environment.fog_sky_affect = 0.35
	_environment.fog_height = 26.0
	_environment.fog_height_density = 0.02

	_environment.volumetric_fog_enabled = true
	_environment.volumetric_fog_density = 0.0035
	_environment.volumetric_fog_albedo = Color(0.86, 0.90, 0.96)
	_environment.volumetric_fog_emission = Color(0.0, 0.0, 0.0)
	_environment.volumetric_fog_emission_energy = 0.0
	_environment.volumetric_fog_anisotropy = 0.55
	_environment.volumetric_fog_length = 150.0
	_environment.volumetric_fog_detail_spread = 1.6
	_environment.volumetric_fog_gi_inject = 1.2
	_environment.volumetric_fog_ambient_inject = 0.2
	_environment.volumetric_fog_sky_affect = 0.35
	_environment.volumetric_fog_temporal_reprojection_enabled = true
	_environment.volumetric_fog_temporal_reprojection_amount = 0.9

	_world_env.environment = _environment


func _build_sky_stops() -> void:
	_sky_stops = [
		{
			"hour": 0.0,
			"top": Color(0.012, 0.028, 0.075),
			"horizon": Color(0.055, 0.095, 0.180),
			"ground": Color(0.015, 0.022, 0.040),
			"ground_horizon": Color(0.040, 0.065, 0.115),
			"fog": Color(0.040, 0.070, 0.130),
		},
		{
			"hour": 4.7,
			"top": Color(0.032, 0.065, 0.145),
			"horizon": Color(0.260, 0.190, 0.290),
			"ground": Color(0.035, 0.040, 0.065),
			"ground_horizon": Color(0.150, 0.130, 0.200),
			"fog": Color(0.190, 0.160, 0.230),
		},
		{
			"hour": 6.1,
			"top": Color(0.130, 0.250, 0.480),
			"horizon": Color(0.990, 0.520, 0.300),
			"ground": Color(0.200, 0.150, 0.130),
			"ground_horizon": Color(0.580, 0.340, 0.250),
			"fog": Color(0.850, 0.530, 0.360),
		},
		{
			"hour": 7.8,
			"top": Color(0.180, 0.400, 0.740),
			"horizon": Color(0.800, 0.800, 0.770),
			"ground": Color(0.300, 0.250, 0.200),
			"ground_horizon": Color(0.620, 0.630, 0.600),
			"fog": Color(0.740, 0.800, 0.860),
		},
		{
			"hour": 12.3,
			"top": Color(0.120, 0.350, 0.740),
			"horizon": Color(0.630, 0.790, 0.920),
			"ground": Color(0.330, 0.270, 0.210),
			"ground_horizon": Color(0.580, 0.720, 0.840),
			"fog": Color(0.620, 0.760, 0.900),
		},
		{
			"hour": 16.3,
			"top": Color(0.140, 0.360, 0.720),
			"horizon": Color(0.880, 0.770, 0.620),
			"ground": Color(0.330, 0.260, 0.200),
			"ground_horizon": Color(0.660, 0.600, 0.500),
			"fog": Color(0.820, 0.770, 0.690),
		},
		{
			"hour": 18.4,
			"top": Color(0.140, 0.220, 0.440),
			"horizon": Color(0.990, 0.460, 0.240),
			"ground": Color(0.190, 0.140, 0.140),
			"ground_horizon": Color(0.580, 0.310, 0.220),
			"fog": Color(0.820, 0.500, 0.330),
		},
		{
			"hour": 19.5,
			"top": Color(0.060, 0.100, 0.225),
			"horizon": Color(0.550, 0.280, 0.280),
			"ground": Color(0.060, 0.060, 0.090),
			"ground_horizon": Color(0.270, 0.170, 0.220),
			"fog": Color(0.380, 0.250, 0.290),
		},
		{
			"hour": 20.7,
			"top": Color(0.022, 0.048, 0.120),
			"horizon": Color(0.120, 0.140, 0.250),
			"ground": Color(0.028, 0.036, 0.060),
			"ground_horizon": Color(0.070, 0.090, 0.160),
			"fog": Color(0.095, 0.125, 0.210),
		},
		{
			"hour": 24.0,
			"top": Color(0.012, 0.028, 0.075),
			"horizon": Color(0.055, 0.095, 0.180),
			"ground": Color(0.015, 0.022, 0.040),
			"ground_horizon": Color(0.040, 0.065, 0.115),
			"fog": Color(0.040, 0.070, 0.130),
		},
	]


func _sample_sky(hour: float) -> Dictionary:
	var h := fposmod(hour, 24.0)
	for i in range(_sky_stops.size() - 1):
		var a: Dictionary = _sky_stops[i]
		var b: Dictionary = _sky_stops[i + 1]
		if h >= float(a["hour"]) and h <= float(b["hour"]):
			var span := maxf(float(b["hour"]) - float(a["hour"]), 0.001)
			var t := smoothstep(0.0, 1.0, (h - float(a["hour"])) / span)
			return {
				"top": (a["top"] as Color).lerp(b["top"] as Color, t),
				"horizon": (a["horizon"] as Color).lerp(b["horizon"] as Color, t),
				"ground": (a["ground"] as Color).lerp(b["ground"] as Color, t),
				"ground_horizon": (a["ground_horizon"] as Color).lerp(b["ground_horizon"] as Color, t),
				"fog": (a["fog"] as Color).lerp(b["fog"] as Color, t),
			}
	return _sky_stops[0]


func _weather_value(property_name: StringName, fallback: float) -> float:
	if _weather == null:
		return fallback
	var value: Variant = _weather.get(property_name)
	if typeof(value) == TYPE_FLOAT or typeof(value) == TYPE_INT:
		return float(value)
	return fallback


func _apply_time_of_day() -> void:
	var weather_light := clampf(_weather_value(&"weather_light_multiplier", 1.0), 0.2, 1.0)
	var weather_fog := clampf(_weather_value(&"weather_fog_multiplier", 1.0), 1.0, 12.0)
	var weather_sky := clampf(_weather_value(&"weather_sky_multiplier", 1.0), 0.2, 1.0)

	# Sun path: rises in the east (+X), peaks at noon, sets in the west (-X).
	var angle := (time_hours - 6.0) / 24.0 * TAU
	var tilt := 0.62
	var to_sun := Vector3(cos(angle), sin(angle) * cos(tilt), sin(angle) * sin(tilt)).normalized()
	sun_elevation = to_sun.y
	daylight = smoothstep(-0.08, 0.16, sun_elevation)
	night = 1.0 - smoothstep(-0.10, 0.08, sun_elevation)
	golden = smoothstep(-0.16, 0.02, sun_elevation) * (1.0 - smoothstep(0.05, 0.38, sun_elevation))
	twilight = smoothstep(-0.20, -0.04, sun_elevation) * (1.0 - smoothstep(-0.04, 0.18, sun_elevation))

	# Moon sits opposite the sun on a slightly different arc.
	var moon_angle := angle + PI
	var to_moon := Vector3(cos(moon_angle) * 0.92, sin(moon_angle) * cos(0.42), sin(moon_angle) * sin(0.42)).normalized()
	var moon_up := smoothstep(0.0, 0.15, to_moon.y)

	# --- Sun ---------------------------------------------------------------
	if _sun != null:
		var sun_visible := smoothstep(-0.095, -0.02, sun_elevation)
		_sun.visible = sun_visible > 0.002
		sun_light_energy = 0.0
		if _sun.visible:
			# Afterglow: keep the key light just above the horizon right after
			# sundown (and just before sunrise) so twilight stays readable.
			var to_sun_light := to_sun
			if sun_elevation < 0.035:
				var horizontal_light := Vector2(to_sun.x, to_sun.z)
				if horizontal_light.length_squared() < 0.0001:
					horizontal_light = Vector2(-1.0, 0.0)
				horizontal_light = horizontal_light.normalized() * sqrt(maxf(1.0 - 0.035 * 0.035, 0.0))
				to_sun_light = Vector3(horizontal_light.x, 0.035, horizontal_light.y).normalized()
			var sun_basis := Basis.looking_at(-to_sun_light, Vector3.UP)
			_sun.global_transform = Transform3D(sun_basis, to_sun_light * 80.0)
			var afterglow := 1.0 - smoothstep(-0.01, 0.04, sun_elevation)
			# Grazing sunlight needs stronger shadow bias to avoid shadow acne stripes.
			var low_sun := 1.0 - smoothstep(0.05, 0.30, sun_elevation)
			_sun.shadow_bias = lerpf(0.06, 0.25, low_sun)
			_sun.shadow_normal_bias = lerpf(1.2, 4.0, low_sun)
			var sun_energy: float = lerpf(0.95, 1.55, smoothstep(0.0, 0.65, sun_elevation)) * lerpf(1.0, 0.55, afterglow)
			_sun.light_energy = sun_visible * sun_energy * weather_light
			_sun.light_color = _sun_color(sun_elevation, weather_sky, afterglow)
			sun_light_dir = to_sun_light
			sun_light_color = _sun.light_color
			sun_light_energy = _sun.light_energy

	# --- Moon --------------------------------------------------------------
	if _moon != null:
		var moon_energy := moon_up * (1.0 - daylight) * 0.42 * weather_light
		_moon.visible = moon_energy > 0.004
		if _moon.visible:
			var moon_basis := Basis.looking_at(-to_moon, Vector3.UP)
			_moon.global_transform = Transform3D(moon_basis, to_moon * 80.0)
			_moon.light_energy = moon_energy
			_moon.light_color = Color(0.55, 0.68, 1.0).lerp(Color(0.70, 0.78, 0.94), 0.35)

	# --- Sky, ambient, fog --------------------------------------------------
	var sky: Dictionary = _sample_sky(time_hours)
	if _sky_mat != null:
		var top_color: Color = sky["top"]
		var horizon_color: Color = sky["horizon"]
		var ground_color: Color = sky["ground"]
		var ground_horizon: Color = sky["ground_horizon"]
		_sky_mat.sky_top_color = top_color
		_sky_mat.sky_horizon_color = horizon_color
		_sky_mat.ground_bottom_color = ground_color
		_sky_mat.ground_horizon_color = ground_horizon
		_sky_mat.sky_energy_multiplier = (lerpf(0.78, 0.95, daylight) + 0.16 * twilight) * (0.72 + 0.28 * weather_sky)
		_sky_mat.ground_energy_multiplier = 0.85
		_sky_mat.sun_angle_max = 9.0
		_sky_mat.sun_curve = 0.08

	if _environment != null:
		var fog_color: Color = (sky["fog"] as Color).lerp(Color(0.58, 0.63, 0.68), (1.0 - weather_light) * 0.35)
		# Twilight shifts toward cool blue-violet so sunsets keep readable shadows.
		fog_color = fog_color.lerp(Color(0.38, 0.39, 0.56), twilight * 0.38)

		var ambient_tint: Color = Color(0.52, 0.66, 0.86).lerp(Color(0.88, 0.71, 0.52), golden)
		ambient_tint = ambient_tint.lerp(Color(0.42, 0.46, 0.72), twilight * 0.75)
		ambient_tint = ambient_tint.lerp(Color(0.17, 0.24, 0.45), night)
		_environment.ambient_light_color = ambient_tint.lerp(Color(0.55, 0.60, 0.66), (1.0 - weather_light) * 0.4)
		_environment.ambient_light_energy = (lerpf(1.10, 0.55, daylight) + 0.85 * twilight) * (0.82 + 0.18 * weather_sky)
		_environment.tonemap_exposure = exposure * (lerpf(1.02, 1.0, daylight) + 0.16 * twilight + 0.08 * night)
		_environment.adjustment_contrast = 1.035 + 0.025 * golden + 0.012 * twilight
		var overcast := clampf(1.0 - weather_sky, 0.0, 1.0)
		var grade_saturation := 0.99 + 0.035 * daylight + 0.018 * golden - 0.055 * overcast - 0.045 * night
		_environment.adjustment_saturation = clampf(grade_saturation, 0.92, 1.06)
		_environment.glow_intensity = 0.38 + 0.10 * golden + 0.06 * (1.0 - daylight)

		_environment.fog_light_color = fog_color
		_environment.fog_light_energy = 0.42 + 0.14 * golden
		_environment.fog_sun_scatter = 0.25 + 0.22 * golden
		_environment.fog_density = (0.00030 + 0.00042 * golden + 0.00035 * night) * fog_baseline * weather_fog
		_environment.fog_aerial_perspective = 0.40
		_environment.fog_sky_affect = 0.35

		_environment.volumetric_fog_density = (0.0011 + 0.0019 * golden + 0.0018 * night) * fog_baseline * weather_fog
		_environment.volumetric_fog_albedo = fog_color.lerp(Color(0.88, 0.91, 0.95), 0.35)
		_environment.volumetric_fog_anisotropy = 0.50 + 0.14 * golden
		_environment.volumetric_fog_length = 150.0


func _sun_color(elevation: float, weather_sky: float, afterglow: float) -> Color:
	var low := Color(1.0, 0.48, 0.25).lerp(Color(1.0, 0.36, 0.22), afterglow * 0.5)
	var gold := Color(1.0, 0.80, 0.56)
	var high := Color(1.0, 0.96, 0.89)
	var color := low.lerp(gold, smoothstep(0.0, 0.18, elevation))
	color = color.lerp(high, smoothstep(0.18, 0.60, elevation))
	var overcast := Color(0.74, 0.80, 0.86)
	return color.lerp(overcast, clampf(1.0 - weather_sky, 0.0, 1.0) * 0.45)


func reset_to_start() -> void:
	time_hours = fposmod(start_hour, 24.0)
	_apply_time_of_day()


func set_quality_level(level: int) -> void:
	var clamped := clampi(level, 0, 2)
	if _is_compat_renderer():
		clamped = 2
	if int(quality_level) == clamped:
		return
	quality_level = clamped as GraphicsQuality
	_apply_time_of_day()
	_apply_quality()
	quality_changed.emit(get_quality_name())


func get_save_data() -> Dictionary:
	return {"time_hours": time_hours, "quality": int(quality_level)}


func apply_save_data(data: Dictionary) -> void:
	time_hours = fposmod(float(data.get("time_hours", time_hours)), 24.0)
	set_quality_level(int(data.get("quality", int(quality_level))))
	_apply_time_of_day()


## Sun and sky data for the ocean shader (u_sun_dir, u_sun_color, u_sun_intensity, u_sky_tint).
func get_water_sun_state() -> Dictionary:
	var horizon := Color(0.62, 0.78, 0.94)
	if _sky_mat != null:
		horizon = _sky_mat.sky_horizon_color
	return {
		"dir": sun_light_dir.normalized(),
		"color": sun_light_color,
		"intensity": clampf(sun_light_energy * 0.85, 0.0, 1.6),
		"sky": horizon.lerp(Color(0.62, 0.78, 0.94), 0.35),
	}


## HH:MM display string for the HUD.
func get_time_string() -> String:
	var total_minutes := int(floor(fposmod(time_hours, 24.0) * 60.0)) % 1440
	var hours := int(total_minutes / 60.0)
	var minutes := total_minutes % 60
	return "%02d:%02d" % [hours, minutes]
