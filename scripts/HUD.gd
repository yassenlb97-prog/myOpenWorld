extends CanvasLayer
## Minimal HUD: scrolling compass, time/weather/FPS readout, auto-hiding
## stamina bar, and compact control hints. All UI is built in code.

const TEXT_MAIN := Color(0.95, 0.97, 1.0, 0.95)
const TEXT_DIM := Color(0.80, 0.86, 0.92, 0.76)
const ACCENT := Color(1.0, 0.78, 0.36, 1.0)


class CompassDisplay extends Control:
	const CARDINALS: Array[String] = ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]

	var heading_degrees: float = 0.0
	var _background: StyleBoxFlat = null

	func _init() -> void:
		custom_minimum_size = Vector2(240.0, 66.0)
		size = Vector2(240.0, 66.0)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		_background = StyleBoxFlat.new()
		_background.bg_color = Color(0.025, 0.035, 0.05, 0.56)
		_background.border_color = Color(1.0, 1.0, 1.0, 0.13)
		_background.set_border_width_all(1)
		_background.set_corner_radius_all(10)

	func set_heading(value: float) -> void:
		if absf(value - heading_degrees) > 0.03:
			heading_degrees = value
			queue_redraw()

	func _draw() -> void:
		draw_style_box(_background, Rect2(Vector2.ZERO, size))
		var font := ThemeDB.fallback_font
		var w := size.x
		var h := size.y
		var cx := w * 0.5
		var usable_half := w * 0.5 - 14.0
		var degrees_visible := 64.0

		var heading := fposmod(heading_degrees, 360.0)
		var first_tick := int(floor((heading - degrees_visible) / 15.0)) * 15
		for i in range(0, 11):
			var world_angle := first_tick + i * 15
			var delta := float(world_angle) - heading
			if absf(delta) > degrees_visible:
				continue
			var x := cx + (delta / degrees_visible) * usable_half
			var alpha := 1.0 - smoothstep(42.0, degrees_visible, absf(delta))
			var is_cardinal := posmod(world_angle, 45) == 0
			var tick_top := 25.0
			var tick_bottom := 33.0 if is_cardinal else 30.0
			draw_line(Vector2(x, tick_top), Vector2(x, tick_bottom), Color(0.86, 0.93, 1.0, alpha * 0.85), 1.5, true)
			if is_cardinal:
				var cardinal_index := int(floor(float(world_angle) / 45.0))
				var label: String = CARDINALS[posmod(cardinal_index, 8)]
				var font_size := 13 if label.length() == 1 else 11
				var text_size := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
				var text_color := ACCENT if label == "N" else Color(0.95, 0.97, 1.0, alpha)
				draw_string(font, Vector2(x - text_size.x * 0.5, 20.0), label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, text_color)

		# Fixed center pointer.
		var pointer := PackedVector2Array([
			Vector2(cx - 5.0, 42.0),
			Vector2(cx + 5.0, 42.0),
			Vector2(cx, 35.0),
		])
		draw_colored_polygon(pointer, ACCENT)

		# Numeric heading and cardinal name.
		var nearest_index := int(floor((heading + 22.5) / 45.0))
		var cardinal_name: String = CARDINALS[posmod(nearest_index, 8)]
		var degree_int := int(round(heading)) % 360
		var heading_text := "%s  %03d°" % [cardinal_name, degree_int]
		var heading_size := font.get_string_size(heading_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12)
		draw_string(font, Vector2(cx - heading_size.x * 0.5, h - 7.0), heading_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, TEXT_HINT_COLOR)


const TEXT_HINT_COLOR := Color(0.88, 0.93, 0.98, 0.86)

var _player: Node = null
var _time_manager: Node = null
var _weather: Node = null

var _compass: CompassDisplay = null
var _time_label: Label = null
var _weather_label: Label = null
var _fps_label: Label = null
var _stamina_root: Control = null
var _stamina_bar: ProgressBar = null
var _stamina_fill: StyleBoxFlat = null
var _stamina_caption: Label = null
var _hp_bar: ProgressBar = null
var _hp_fill: StyleBoxFlat = null
var _hp_caption: Label = null
var _xp_bar: ProgressBar = null
var _xp_fill: StyleBoxFlat = null
var _level_label: Label = null
var _gold_label: Label = null
var _vignette: ColorRect = null

var _stamina_alpha: float = 1.0
var _last_slow_update_ms: int = -10000


func _ready() -> void:
	layer = 10
	_build_ui()
	_resolve_references()


func _process(delta: float) -> void:
	if _player == null or _time_manager == null or _weather == null:
		_resolve_references()

	var now_ms := Time.get_ticks_msec()
	if now_ms - _last_slow_update_ms >= 150:
		_last_slow_update_ms = now_ms
		if _time_manager != null and _time_manager.has_method("get_time_string"):
			_time_label.text = str(_time_manager.call("get_time_string"))
		if _weather != null and _weather.has_method("get_weather_name"):
			_weather_label.text = str(_weather.call("get_weather_name"))
		var quality_text := "High"
		if _time_manager != null and _time_manager.has_method("get_quality_name"):
			quality_text = str(_time_manager.call("get_quality_name"))
		var fps_value := Engine.get_frames_per_second()
		var frame_ms := 1000.0 / maxf(fps_value, 1.0)
		var draw_calls := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
		var primitives := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
		var video_mem_mb := float(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_VIDEO_MEM_USED)) / (1024.0 * 1024.0)
		_fps_label.text = "%d FPS (%.1f ms)  ·  DC %d  ·  Tris %d  ·  VRAM %.0f MB  ·  Quality: %s" % [int(round(fps_value)), frame_ms, draw_calls, primitives, video_mem_mb, quality_text]

	if _player != null:
		if _player.has_method("get_camera_yaw"):
			var yaw := float(_player.call("get_camera_yaw"))
			_compass.set_heading(fposmod(-rad_to_deg(yaw), 360.0))

		var current_stamina := float(_player.get("stamina"))
		var max_stamina := float(_player.get("max_stamina"))
		var sprinting := bool(_player.get("is_sprinting"))
		var exhausted := bool(_player.get("is_exhausted"))
		var ratio := clampf(current_stamina / maxf(max_stamina, 1.0), 0.0, 1.0)

		_stamina_bar.max_value = max_stamina
		_stamina_bar.value = current_stamina
		if exhausted:
			_stamina_fill.bg_color = Color(0.90, 0.31, 0.22, 0.96)
			_stamina_caption.add_theme_color_override("font_color", Color(1.0, 0.62, 0.55, 0.95))
		elif ratio < 0.25:
			_stamina_fill.bg_color = Color(0.96, 0.58, 0.20, 0.96)
			_stamina_caption.add_theme_color_override("font_color", Color(1.0, 0.78, 0.50, 0.92))
		else:
			_stamina_fill.bg_color = Color(0.93, 0.76, 0.35, 0.96)
			_stamina_caption.add_theme_color_override("font_color", TEXT_DIM)

		var show_stamina := current_stamina < max_stamina - 0.5 or sprinting or exhausted
		var target_alpha := 1.0 if show_stamina else 0.0
		var fade_speed := 5.0 if show_stamina else 1.1
		_stamina_alpha = move_toward(_stamina_alpha, target_alpha, delta * fade_speed)
		_stamina_root.modulate.a = _stamina_alpha

		# Health, XP, level, gold, kills, and the hurt vignette.
		var current_hp_value: Variant = _player.get("hp")
		if current_hp_value != null:
			var current_hp := float(current_hp_value)
			var max_hp_value := maxf(float(_player.get("max_hp")), 1.0)
			var hp_ratio := clampf(current_hp / max_hp_value, 0.0, 1.0)
			_hp_bar.max_value = max_hp_value
			_hp_bar.value = current_hp
			if hp_ratio < 0.3:
				_hp_fill.bg_color = Color(0.92, 0.24, 0.20, 0.96)
			else:
				_hp_fill.bg_color = Color(0.42, 0.78, 0.50, 0.96)
			if bool(_player.get("is_blocking")):
				_hp_caption.text = "HP  %d / %d   ·   BLOCKING" % [int(ceil(current_hp)), int(ceil(max_hp_value))]
			else:
				_hp_caption.text = "HP  %d / %d" % [int(ceil(current_hp)), int(ceil(max_hp_value))]
			var p_level := int(_player.get("level"))
			var p_xp := int(_player.get("xp"))
			var xp_needed := 100
			if _player.has_method("xp_to_next"):
				xp_needed = maxi(int(_player.call("xp_to_next")), 1)
			_xp_bar.max_value = xp_needed
			_xp_bar.value = p_xp
			_level_label.text = "Level %d  ·  %d / %d XP" % [p_level, p_xp, xp_needed]
			_gold_label.text = "%d gold  ·  %d kills" % [int(_player.get("gold")), int(_player.get("kills"))]
			_vignette.color = Color(0.62, 0.05, 0.03, clampf(float(_player.get("hurt_flash")), 0.0, 1.0) * 0.35)


func _resolve_references() -> void:
	if _player == null:
		_player = get_tree().get_first_node_in_group("player")
	if _time_manager == null:
		_time_manager = get_tree().get_first_node_in_group("time_of_day")
	if _weather == null:
		_weather = get_tree().get_first_node_in_group("weather")


# =============================================================================
# UI construction
# =============================================================================

func _build_ui() -> void:
	var root := Control.new()
	root.name = "HUDRoot"
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	# --- Damage vignette (behind the HUD) ------------------------------------
	_vignette = ColorRect.new()
	_vignette.name = "HurtVignette"
	_vignette.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vignette.color = Color(0.62, 0.05, 0.03, 0.0)
	root.add_child(_vignette)
	_vignette.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	# --- Compass (top-left) --------------------------------------------------
	_compass = CompassDisplay.new()
	_compass.name = "Compass"
	_compass.position = Vector2(16.0, 16.0)
	root.add_child(_compass)

	# --- Vitals (top-left, under the compass) --------------------------------
	var vitals_panel := PanelContainer.new()
	vitals_panel.name = "VitalsPanel"
	vitals_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vitals_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.025, 0.035, 0.05, 0.58), Color(1.0, 1.0, 1.0, 0.13), 10, 10))
	root.add_child(vitals_panel)
	vitals_panel.offset_left = 16.0
	vitals_panel.offset_top = 90.0
	vitals_panel.offset_right = 316.0
	vitals_panel.offset_bottom = 168.0
	vitals_panel.grow_vertical = Control.GROW_DIRECTION_END

	var vitals_box := VBoxContainer.new()
	vitals_box.add_theme_constant_override("separation", 4)
	vitals_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vitals_panel.add_child(vitals_box)

	var vitals_header := HBoxContainer.new()
	vitals_header.add_theme_constant_override("separation", 8)
	vitals_header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vitals_box.add_child(vitals_header)

	_level_label = _make_label("Level 1  ·  0 / 100 XP", 14, Color(1.0, 0.92, 0.78, 0.98))
	_level_label.name = "LevelLabel"
	_level_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vitals_header.add_child(_level_label)

	_gold_label = _make_label("0 gold  ·  0 kills", 12, TEXT_DIM)
	_gold_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	vitals_header.add_child(_gold_label)

	_hp_caption = _make_label("HP  100 / 100", 11, TEXT_DIM)
	_hp_caption.name = "HPCaption"
	vitals_box.add_child(_hp_caption)

	_hp_bar = ProgressBar.new()
	_hp_bar.name = "HPBar"
	_hp_bar.min_value = 0.0
	_hp_bar.max_value = 100.0
	_hp_bar.value = 100.0
	_hp_bar.show_percentage = false
	_hp_bar.custom_minimum_size = Vector2(280.0, 12.0)
	_hp_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var hp_background := StyleBoxFlat.new()
	hp_background.bg_color = Color(0.0, 0.0, 0.0, 0.50)
	hp_background.border_color = Color(1.0, 1.0, 1.0, 0.14)
	hp_background.set_border_width_all(1)
	hp_background.set_corner_radius_all(6)
	_hp_bar.add_theme_stylebox_override("background", hp_background)
	_hp_fill = StyleBoxFlat.new()
	_hp_fill.bg_color = Color(0.42, 0.78, 0.50, 0.96)
	_hp_fill.set_corner_radius_all(6)
	_hp_bar.add_theme_stylebox_override("fill", _hp_fill)
	vitals_box.add_child(_hp_bar)

	_xp_bar = ProgressBar.new()
	_xp_bar.name = "XPBar"
	_xp_bar.min_value = 0.0
	_xp_bar.max_value = 100.0
	_xp_bar.value = 0.0
	_xp_bar.show_percentage = false
	_xp_bar.custom_minimum_size = Vector2(280.0, 6.0)
	_xp_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var xp_background := StyleBoxFlat.new()
	xp_background.bg_color = Color(0.0, 0.0, 0.0, 0.45)
	xp_background.set_corner_radius_all(3)
	_xp_bar.add_theme_stylebox_override("background", xp_background)
	_xp_fill = StyleBoxFlat.new()
	_xp_fill.bg_color = Color(0.95, 0.78, 0.38, 0.95)
	_xp_fill.set_corner_radius_all(3)
	_xp_bar.add_theme_stylebox_override("fill", _xp_fill)
	vitals_box.add_child(_xp_bar)

	# --- Status readout (top-right) -----------------------------------------
	var status_panel := PanelContainer.new()
	status_panel.name = "StatusPanel"
	status_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	status_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.025, 0.035, 0.05, 0.58), Color(1.0, 1.0, 1.0, 0.13), 10, 12))
	root.add_child(status_panel)
	status_panel.anchor_left = 1.0
	status_panel.anchor_right = 1.0
	status_panel.anchor_top = 0.0
	status_panel.anchor_bottom = 0.0
	status_panel.offset_left = -266.0
	status_panel.offset_right = -16.0
	status_panel.offset_top = 16.0
	status_panel.offset_bottom = 16.0
	status_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	status_panel.grow_vertical = Control.GROW_DIRECTION_END

	var status_box := VBoxContainer.new()
	status_box.add_theme_constant_override("separation", 3)
	status_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	status_panel.add_child(status_box)

	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 10)
	top_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	status_box.add_child(top_row)

	_time_label = _make_label("--:--", 27, Color(1.0, 0.95, 0.86, 0.98))
	_time_label.name = "TimeLabel"
	_time_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_row.add_child(_time_label)

	_weather_label = _make_label("Clear", 15, Color(0.80, 0.90, 0.98, 0.95))
	_weather_label.name = "WeatherLabel"
	_weather_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_weather_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_weather_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	top_row.add_child(_weather_label)

	_fps_label = _make_label("-- FPS", 12, TEXT_DIM)
	_fps_label.name = "FpsLabel"
	status_box.add_child(_fps_label)

	# --- Auto-hiding stamina bar (bottom-center) -----------------------------
	_stamina_root = Control.new()
	_stamina_root.name = "StaminaRoot"
	_stamina_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_stamina_root)
	_stamina_root.anchor_left = 0.5
	_stamina_root.anchor_right = 0.5
	_stamina_root.anchor_top = 1.0
	_stamina_root.anchor_bottom = 1.0
	_stamina_root.offset_left = -150.0
	_stamina_root.offset_right = 150.0
	_stamina_root.offset_top = -130.0
	_stamina_root.offset_bottom = -90.0

	var stamina_box := VBoxContainer.new()
	stamina_box.add_theme_constant_override("separation", 4)
	stamina_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stamina_root.add_child(stamina_box)
	stamina_box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_stamina_caption = _make_label("STAMINA", 11, TEXT_DIM)
	_stamina_caption.name = "StaminaCaption"
	stamina_box.add_child(_stamina_caption)

	_stamina_bar = ProgressBar.new()
	_stamina_bar.name = "StaminaBar"
	_stamina_bar.min_value = 0.0
	_stamina_bar.max_value = 100.0
	_stamina_bar.value = 100.0
	_stamina_bar.show_percentage = false
	_stamina_bar.custom_minimum_size = Vector2(300.0, 11.0)
	_stamina_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var background_style := StyleBoxFlat.new()
	background_style.bg_color = Color(0.0, 0.0, 0.0, 0.50)
	background_style.border_color = Color(1.0, 1.0, 1.0, 0.14)
	background_style.set_border_width_all(1)
	background_style.set_corner_radius_all(6)
	_stamina_bar.add_theme_stylebox_override("background", background_style)

	_stamina_fill = StyleBoxFlat.new()
	_stamina_fill.bg_color = Color(0.93, 0.76, 0.35, 0.96)
	_stamina_fill.set_corner_radius_all(6)
	_stamina_bar.add_theme_stylebox_override("fill", _stamina_fill)
	stamina_box.add_child(_stamina_bar)

	# --- Compact control hints (bottom-left) ---------------------------------
	var hints_panel := PanelContainer.new()
	hints_panel.name = "HintsPanel"
	hints_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hints_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.02, 0.03, 0.045, 0.44), Color(1.0, 1.0, 1.0, 0.08), 8, 10))
	root.add_child(hints_panel)
	hints_panel.anchor_left = 0.0
	hints_panel.anchor_right = 0.0
	hints_panel.anchor_top = 1.0
	hints_panel.anchor_bottom = 1.0
	hints_panel.offset_left = 16.0
	hints_panel.offset_right = 16.0
	hints_panel.offset_top = -16.0
	hints_panel.offset_bottom = -16.0
	hints_panel.grow_horizontal = Control.GROW_DIRECTION_END
	hints_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN

	var hints := _make_label(
		"W  Forward   S  Back   A / D  Left / Right   Shift  Sprint   Space  Jump   C  Crouch   Click  Sword   Right Click  Block / Parry   Wheel  Zoom   V  Camera\nE  Talk   J  Quests   M  Map   F  Torch   T  Weather   G  Quality   [ ]  Time   F5  Save   Esc  Mouse",
		12, TEXT_HINT_COLOR
	)
	hints.name = "HintsLabel"
	hints.add_theme_constant_override("line_spacing", 2)
	hints_panel.add_child(hints)


func _make_label(text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.55))
	label.add_theme_constant_override("shadow_offset_x", 1)
	label.add_theme_constant_override("shadow_offset_y", 1)
	return label


func _panel_style(background: Color, border: Color, corner_radius: int, content_margin: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = background
	style.border_color = border
	style.set_border_width_all(1)
	style.set_corner_radius_all(corner_radius)
	style.content_margin_left = float(content_margin)
	style.content_margin_right = float(content_margin)
	style.content_margin_top = float(content_margin)
	style.content_margin_bottom = float(content_margin)
	return style
