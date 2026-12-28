extends CanvasLayer
## Procedural, renderer-independent story intro for a new game.

signal finished

const STORY_BEATS: Array[String] = [
	"Before the Veil broke, Vaelora burned beneath a quiet sky.",
	"Steel met shadow at the Ashen Gate. Kingdoms turned to ember and dust.",
	"When the war fell silent, only the remnants remembered the oath.",
	"Rise, wanderer. The horizon still smolders."
]

const OPEN_SECONDS := 0.65
const CLOSE_SECONDS := 0.8
const REVEAL_SECONDS := 0.85

var _root: Control
var _subtitle: Label
var _chapter: Label
var _skip_hint: Label
var _blackout: ColorRect
var _warm_glow: TextureRect
var _cool_glow: TextureRect
var _horizon: ColorRect
var _particle_layers: Array[CPUParticles2D] = []
var _active_tween: Tween
var _elapsed := 0.0
var _started := false
var _finishing := false


func _ready() -> void:
	layer = 110
	process_mode = Node.PROCESS_MODE_ALWAYS
	_build_cutscene()


func start() -> void:
	if _started:
		return
	_started = true
	_run_cutscene()


func _process(delta: float) -> void:
	_elapsed += delta
	if _warm_glow != null:
		var viewport_size := get_viewport().get_visible_rect().size
		_warm_glow.position = Vector2(sin(_elapsed * 0.17) * viewport_size.x * 0.018, cos(_elapsed * 0.21) * viewport_size.y * 0.012)
		_cool_glow.position = Vector2(cos(_elapsed * 0.13) * viewport_size.x * 0.014, sin(_elapsed * 0.19) * viewport_size.y * 0.01)
		_horizon.modulate.a = 0.72 + 0.12 * sin(_elapsed * 0.72) + 0.045 * sin(_elapsed * 2.3)


func _input(event: InputEvent) -> void:
	if not _started or _finishing:
		return
	var skip := false
	if event is InputEventKey:
		var key := event as InputEventKey
		skip = key.pressed and not key.echo and (key.keycode == KEY_SPACE or key.physical_keycode == KEY_SPACE)
	elif event is InputEventMouseButton:
		var button := event as InputEventMouseButton
		skip = button.pressed and button.button_index == MOUSE_BUTTON_LEFT
	if skip:
		get_viewport().set_input_as_handled()
		_finish_cutscene()


func _build_cutscene() -> void:
	_root = Control.new()
	_root.name = "CutsceneRoot"
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	var base := ColorRect.new()
	base.color = Color(0.012, 0.014, 0.025, 1.0)
	base.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(base)

	_cool_glow = _make_glow(
		"ColdSmoke",
		Vector2(0.22, 0.37),
		Color(0.1, 0.2, 0.42, 0.28),
		Color(0.1, 0.2, 0.42, 0.0)
	)
	_warm_glow = _make_glow(
		"DistantFirelight",
		Vector2(0.77, 0.66),
		Color(0.88, 0.2, 0.045, 0.31),
		Color(0.88, 0.2, 0.045, 0.0)
	)
	_horizon = ColorRect.new()
	_horizon.name = "BattlefieldHorizon"
	_horizon.color = Color(0.42, 0.085, 0.035, 0.26)
	_horizon.anchor_left = 0.0
	_horizon.anchor_top = 0.59
	_horizon.anchor_right = 1.0
	_horizon.anchor_bottom = 0.72
	_horizon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_horizon)

	_add_particle_layer("RisingSparks", 100, 19.0, 37.0, 0.48, 0.9, Color(1.0, 0.43, 0.12, 0.82), Color(1.0, 0.14, 0.04, 0.0))
	_add_particle_layer("FineAsh", 150, 8.0, 18.0, 0.17, 0.38, Color(0.78, 0.72, 0.63, 0.48), Color(0.42, 0.47, 0.55, 0.0))
	_add_particle_layer("NearEmbers", 42, 29.0, 53.0, 0.8, 1.45, Color(1.0, 0.68, 0.24, 0.88), Color(0.88, 0.18, 0.055, 0.0))

	_chapter = _make_label("VAELORA  ·  AGE OF THE VEILBREAK", 14, Color(0.88, 0.62, 0.38, 0.9))
	_chapter.anchor_left = 0.08
	_chapter.anchor_top = 0.105
	_chapter.anchor_right = 0.92
	_chapter.anchor_bottom = 0.16
	_chapter.add_theme_color_override("font_shadow_color", Color(0.9, 0.22, 0.08, 0.35))
	_chapter.add_theme_constant_override("shadow_offset_x", 0)
	_chapter.add_theme_constant_override("shadow_offset_y", 2)
	_root.add_child(_chapter)

	_subtitle = _make_label("", 26, Color(0.96, 0.92, 0.84, 0.98))
	_subtitle.anchor_left = 0.08
	_subtitle.anchor_top = 0.66
	_subtitle.anchor_right = 0.92
	_subtitle.anchor_bottom = 0.84
	_subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_subtitle.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.92))
	_subtitle.add_theme_constant_override("shadow_offset_x", 0)
	_subtitle.add_theme_constant_override("shadow_offset_y", 3)
	_root.add_child(_subtitle)

	_skip_hint = _make_label("SKIP  [SPACE / CLICK]", 12, Color(0.9, 0.84, 0.74, 0.7))
	_skip_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_skip_hint.anchor_left = 0.62
	_skip_hint.anchor_top = 0.91
	_skip_hint.anchor_right = 0.96
	_skip_hint.anchor_bottom = 0.97
	_root.add_child(_skip_hint)

	_blackout = ColorRect.new()
	_blackout.name = "CinematicFade"
	_blackout.color = Color.BLACK
	_blackout.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_blackout.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_blackout.modulate.a = 1.0
	_root.add_child(_blackout)

	_update_layout()
	get_viewport().size_changed.connect(_update_layout)
	_play_audio_hook("set_cutscene_ambience", [true])
	_play_audio_hook("play_sfx", ["chime", -20.0])


func _make_glow(node_name: String, center: Vector2, inner: Color, outer: Color) -> TextureRect:
	var gradient := Gradient.new()
	gradient.colors = PackedColorArray([inner, outer])
	gradient.offsets = PackedFloat32Array([0.0, 1.0])
	var texture := GradientTexture2D.new()
	texture.width = 256
	texture.height = 256
	texture.fill = GradientTexture2D.FILL_RADIAL
	texture.fill_from = center
	texture.fill_to = Vector2(center.x + 0.63, center.y)
	texture.gradient = gradient

	var glow := TextureRect.new()
	glow.name = node_name
	glow.texture = texture
	glow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	glow.stretch_mode = TextureRect.STRETCH_SCALE
	glow.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(glow)
	return glow


func _add_particle_layer(node_name: String, count: int, speed_min: float, speed_max: float, scale_min: float, scale_max: float, start_color: Color, end_color: Color) -> void:
	var size := get_viewport().get_visible_rect().size
	var particles := CPUParticles2D.new()
	particles.name = node_name
	particles.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	particles.emission_rect_extents = Vector2(size.x * 0.55, size.y * 0.6)
	particles.direction = Vector2(0.0, -1.0)
	particles.spread = 27.0
	particles.initial_velocity_min = speed_min
	particles.initial_velocity_max = speed_max
	particles.gravity = Vector2(0.0, -9.0)
	particles.scale_amount_min = scale_min
	particles.scale_amount_max = scale_max
	var color_ramp := Gradient.new()
	color_ramp.colors = PackedColorArray([start_color, end_color])
	color_ramp.offsets = PackedFloat32Array([0.0, 1.0])
	particles.color_ramp = color_ramp
	particles.amount = count
	particles.modulate.a = 0.62
	particles.lifetime = 7.0 if node_name == "FineAsh" else 4.8
	particles.position = get_viewport().get_visible_rect().size * 0.5
	particles.emitting = true
	particles.z_index = 2
	_root.add_child(particles)
	_particle_layers.append(particles)


func _make_label(text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return label


func _update_layout() -> void:
	if _particle_layers.is_empty():
		return
	var size := get_viewport().get_visible_rect().size
	for particles in _particle_layers:
		particles.position = size * 0.5
		particles.emission_rect_extents = Vector2(size.x * 0.55, size.y * 0.6)
	_subtitle.add_theme_font_size_override("font_size", clampi(int(size.x * 0.027), 17, 30))
	_skip_hint.add_theme_font_size_override("font_size", clampi(int(size.x * 0.012), 11, 15))


func _run_cutscene() -> void:
	await _fade_black(0.0, OPEN_SECONDS)
	for index in range(STORY_BEATS.size()):
		if _finishing:
			return
		_set_particle_intensity(index)
		_subtitle.text = STORY_BEATS[index]
		_subtitle.modulate.a = 0.0
		await _tween_property(_subtitle, "modulate:a", 1.0, 0.55, Tween.TRANS_CUBIC, Tween.EASE_OUT)
		await _wait(3.05)
		if _finishing:
			return
		await _tween_property(_subtitle, "modulate:a", 0.0, 0.65, Tween.TRANS_CUBIC, Tween.EASE_IN)
		if index == 1:
			await _flash()
	if not _finishing:
		_finish_cutscene()


func _set_particle_intensity(beat: int) -> void:
	var intensity := 0.58
	var particle_speed := 0.82
	if beat == 1:
		intensity = 1.0
		particle_speed = 1.35
	elif beat == 2:
		intensity = 0.76
		particle_speed = 1.05
	elif beat == 3:
		intensity = 0.38
		particle_speed = 0.68
	for particles in _particle_layers:
		var layer_factor := 0.75 if particles.name == "FineAsh" else 1.0
		var tween := _new_tween()
		tween.set_parallel(true)
		tween.tween_property(particles, "modulate:a", intensity * layer_factor, 0.75).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
		tween.tween_property(particles, "speed_scale", particle_speed, 0.75).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


func _flash() -> void:
	var flash := ColorRect.new()
	flash.color = Color(1.0, 0.35, 0.12, 1.0)
	flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	flash.modulate.a = 0.0
	_root.add_child(flash)
	var tween := _new_tween()
	tween.tween_property(flash, "modulate:a", 0.15, 0.08)
	tween.tween_property(flash, "modulate:a", 0.0, 0.42).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	await tween.finished
	flash.queue_free()


func _finish_cutscene() -> void:
	if _finishing:
		return
	_finishing = true
	if _active_tween != null and _active_tween.is_running():
		_active_tween.kill()
	_subtitle.modulate.a = 0.0
	for particles in _particle_layers:
		particles.emitting = false
	_play_audio_hook("set_cutscene_ambience", [false])
	await _fade_black(1.0, CLOSE_SECONDS)
	finished.emit()
	await _fade_black(0.0, REVEAL_SECONDS)
	queue_free()


func _fade_black(alpha: float, duration: float) -> void:
	_blackout.visible = true
	await _tween_property(_blackout, "modulate:a", alpha, duration, Tween.TRANS_CUBIC, Tween.EASE_IN_OUT)


func _wait(duration: float) -> void:
	var tween := _new_tween()
	tween.tween_interval(duration)
	await tween.finished


func _tween_property(target: Object, property: NodePath, value: Variant, duration: float, transition: Tween.TransitionType, ease: Tween.EaseType) -> void:
	_active_tween = _new_tween()
	_active_tween.tween_property(target, property, value, duration).set_trans(transition).set_ease(ease)
	await _active_tween.finished


func _new_tween() -> Tween:
	var tween := create_tween()
	tween.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	return tween


func _play_audio_hook(method_name: String, arguments: Array) -> void:
	var audio := get_tree().get_first_node_in_group("audio")
	if audio != null and audio.has_method(method_name):
		audio.callv(method_name, arguments)
