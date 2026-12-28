extends CanvasLayer
## Final display-referred color grade for desktop and Compatibility renderers.
## HDR tone mapping and restrained bloom remain in the WorldEnvironment.

const SHADER_PATH := "res://shaders/post_fx.gdshader"
const VIGNETTE_STRENGTH := 0.20
const FILM_GRAIN := 0.03

var _rect: ColorRect = null
var _mat: ShaderMaterial = null
var _tod: Node = null
var _weather: Node = null
var _start_ms: int = 0
var _low_fps_time: float = 0.0


func _ready() -> void:
	layer = 5
	add_to_group("post_fx")
	var shader := load(SHADER_PATH) as Shader
	if shader == null:
		push_error("PostFX: post_fx.gdshader could not be loaded.")
		return
	_start_ms = Time.get_ticks_msec()
	_mat = ShaderMaterial.new()
	_mat.shader = shader
	_mat.set_shader_parameter("u_vignette", VIGNETTE_STRENGTH)
	_mat.set_shader_parameter("u_grain", FILM_GRAIN)
	_mat.set_shader_parameter("u_lens_dirt", 0.0)
	_mat.set_shader_parameter("u_time", 0.0)
	_mat.set_shader_parameter("u_golden", 0.0)
	_mat.set_shader_parameter("u_night", 0.0)
	_mat.set_shader_parameter("u_dawn", 0.0)
	_mat.set_shader_parameter("u_daylight", 1.0)
	_mat.set_shader_parameter("u_overcast", 0.0)
	_rect = ColorRect.new()
	_rect.name = "PostFXOverlay"
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rect.material = _mat
	_rect.color = Color(1.0, 1.0, 1.0, 1.0)
	add_child(_rect)
	_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _process(_delta: float) -> void:
	if _mat == null:
		return
	# Auto quality guard: if the frame rate stays low, drop this full-screen
	# copy so the game keeps running smoothly (the Environment grade remains).
	if Engine.get_frames_per_second() > 0.0 and Engine.get_frames_per_second() < 20.0:
		_low_fps_time += _delta
		if _low_fps_time > 3.0:
			set_process(false)
			visible = false
			return
	else:
		_low_fps_time = 0.0
	if _tod == null or not is_instance_valid(_tod):
		_tod = get_tree().get_first_node_in_group("time_of_day")
	if _weather == null or not is_instance_valid(_weather):
		_weather = get_tree().get_first_node_in_group("weather")
	_mat.set_shader_parameter("u_time", float(Time.get_ticks_msec() - _start_ms) / 1000.0)
	if _tod != null:
		var golden_value: Variant = _tod.get("golden")
		var night_value: Variant = _tod.get("night")
		var twilight_value: Variant = _tod.get("twilight")
		var daylight_value: Variant = _tod.get("daylight")
		_mat.set_shader_parameter("u_golden", float(golden_value) if golden_value != null else 0.0)
		_mat.set_shader_parameter("u_night", float(night_value) if night_value != null else 0.0)
		_mat.set_shader_parameter("u_dawn", float(twilight_value) if twilight_value != null else 0.0)
		_mat.set_shader_parameter("u_daylight", float(daylight_value) if daylight_value != null else 1.0)
	if _weather != null:
		var fog_value: Variant = _weather.get("fog_weight")
		var rain_value: Variant = _weather.get("rain_weight")
		var overcast := maxf(float(fog_value) if fog_value != null else 0.0, float(rain_value) if rain_value != null else 0.0)
		_mat.set_shader_parameter("u_overcast", overcast)
