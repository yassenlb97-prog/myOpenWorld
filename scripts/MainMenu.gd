extends CanvasLayer
## ASHEN HORIZON — Upgraded cinematic main menu with Play (new game),
## Continue (load the save), Settings, Quit, live ember particles,
## atmospheric gradient backdrop, smooth UI transitions, and save management.

const SaveSystem = preload("res://scripts/SaveSystem.gd")
const CharacterVisual = preload("res://scripts/CharacterVisual.gd")
const IntroCutscene = preload("res://scripts/IntroCutscene.gd")

const AUTOSAVE_INTERVAL := 20.0
const FOOTER_TEXT := "W / A / S / D  Move   ·   Shift  Sprint   ·   Space  Jump   ·   LMB  Sword   ·   RMB  Block / Parry   ·   E  Talk   ·   F5  Save"
const FOOTER_MISSING_FBX := "Character models are not imported yet: open this project in the Godot editor once so the FBX files load."
const TITLE_TEXT := "ASHEN HORIZON"
const SUBTITLE_TEXT := "VAELORA  ·  AGE OF THE VEILBREAK"
const TITLE_COLOR := Color(0.97, 0.92, 0.82, 1.0)
const DIM_TEXT := Color(0.76, 0.82, 0.88, 0.82)
const ACCENT := Color(1.0, 0.72, 0.34, 1.0)
const GAMEPLAY_UI := ["HUD", "TutorialUI", "DialogueUI", "QuestLogUI", "WorldMapUI"]

var _settings: Dictionary = {"mouse_sensitivity": 0.0024, "quality": 0}
var _menu_root: Control = null
var _backdrop: TextureRect = null
var _ember_glow: TextureRect = null
var _embers: CPUParticles2D = null
var _main_panel: VBoxContainer = null
var _settings_panel: PanelContainer = null
var _title_label: Label = null
var _subtitle_label: Label = null
var _divider: TextureRect = null
var _play_button: Button = null
var _continue_button: Button = null
var _sensitivity_slider: HSlider = null
var _sensitivity_value: Label = null
var _quality_option: OptionButton = null
var _footer: Label = null
var _toast: Label = null
var _fade_overlay: ColorRect = null

var _toast_time: float = 0.0
var _autosave_timer: float = 0.0
var _pulse_time: float = 0.0
var _is_transitioning: bool = false
var _menu_buttons: Array[Button] = []


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 100
	get_tree().auto_accept_quit = false
	_settings = SaveSystem.load_settings()
	_build_ui()
	_apply_settings()
	_show_menu()


func _process(delta: float) -> void:
	if _toast != null and _toast_time > 0.0:
		_toast_time -= delta
		_toast.modulate.a = clampf(_toast_time / 0.6, 0.0, 1.0)

	# Subtle living ember pulse while the main menu is open.
	if _menu_root != null and _menu_root.visible:
		_pulse_time += delta
		if _ember_glow != null:
			_ember_glow.modulate.a = 0.78 + 0.22 * sin(_pulse_time * 1.15)
		if _title_label != null:
			var glow_a := 0.24 + 0.10 * sin(_pulse_time * 0.9)
			_title_label.add_theme_color_override("font_shadow_color", Color(1.0, 0.56, 0.18, glow_a))
		return

	if _is_transitioning:
		return

	_autosave_timer += delta
	if _autosave_timer >= AUTOSAVE_INTERVAL:
		_save_game(true)


func _unhandled_input(event: InputEvent) -> void:
	if _menu_root == null or _menu_root.visible or _is_transitioning:
		return
	if event is InputEventKey:
		var key := event as InputEventKey
		if key.pressed and not key.echo and (key.physical_keycode == KEY_F5 or key.keycode == KEY_F5):
			_save_game(false)
			get_viewport().set_input_as_handled()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		if _menu_root != null and not _menu_root.visible:
			SaveSystem.write_save(_collect_save_data())
		get_tree().quit()


# =============================================================================
# Menu actions
# =============================================================================

func _on_play_pressed() -> void:
	if _is_transitioning:
		return
	var narrative := get_tree().get_first_node_in_group("narrative")
	if narrative != null and narrative.has_method("reset_progress"):
		narrative.call("reset_progress")
	var player := get_tree().get_first_node_in_group("player")
	if player != null and player.has_method("reset_to_spawn"):
		player.call("reset_to_spawn")
	var tod := get_tree().get_first_node_in_group("time_of_day")
	if tod != null and tod.has_method("reset_to_start"):
		tod.call("reset_to_start")
	var weather := get_tree().get_first_node_in_group("weather")
	if weather != null and weather.has_method("reset_to_start"):
		weather.call("reset_to_start")
	var tutorial := get_tree().get_first_node_in_group("tutorial_ui")
	if tutorial != null and tutorial.has_method("reset_tutorial"):
		tutorial.call("reset_tutorial")
	_start_intro_transition()


func _on_continue_pressed() -> void:
	if _is_transitioning:
		return
	var data := SaveSystem.read_save()
	if data.is_empty():
		_continue_button.disabled = true
		return
	if not _apply_save_data(data):
		_continue_button.disabled = true
		_show_toast("Save file could not be loaded")
		return
	var tutorial := get_tree().get_first_node_in_group("tutorial_ui")
	if tutorial != null and tutorial.has_method("skip_tutorial"):
		tutorial.call("skip_tutorial")
	_start_gameplay_transition()


func _on_settings_pressed() -> void:
	if _is_transitioning:
		return
	_sensitivity_slider.set_value_no_signal(clampf(float(_settings.get("mouse_sensitivity", 0.0024)), 0.0006, 0.006))
	_quality_option.select(clampi(int(_settings.get("quality", 0)), 0, 2))
	_update_sensitivity_label()

	_settings_panel.visible = true
	_settings_panel.modulate.a = 0.0
	_settings_panel.scale = Vector2(0.96, 0.96)
	var tw := _ui_tween()
	tw.set_parallel(true)
	tw.tween_property(_main_panel, "modulate:a", 0.0, 0.18).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(_settings_panel, "modulate:a", 1.0, 0.24).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(_settings_panel, "scale", Vector2.ONE, 0.24).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.chain().tween_callback(func() -> void:
		_main_panel.visible = false
	)


func _on_settings_back_pressed() -> void:
	if _is_transitioning:
		return
	SaveSystem.save_settings(_settings)
	_main_panel.visible = true
	_main_panel.modulate.a = 0.0
	var tw := _ui_tween()
	tw.set_parallel(true)
	tw.tween_property(_settings_panel, "modulate:a", 0.0, 0.18).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(_main_panel, "modulate:a", 1.0, 0.24).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.chain().tween_callback(func() -> void:
		_settings_panel.visible = false
		_play_button.grab_focus()
	)


func _on_quit_pressed() -> void:
	get_tree().quit()


func _on_sensitivity_changed(value: float) -> void:
	var sensitivity := clampf(value, 0.0006, 0.006)
	_settings["mouse_sensitivity"] = sensitivity
	_update_sensitivity_label()
	var player := get_tree().get_first_node_in_group("player")
	if player != null and "mouse_sensitivity" in player:
		player.set("mouse_sensitivity", sensitivity)
	SaveSystem.save_settings(_settings)


func _on_quality_selected(index: int) -> void:
	_settings["quality"] = clampi(index, 0, 2)
	var tod := get_tree().get_first_node_in_group("time_of_day")
	if tod != null and tod.has_method("set_quality_level"):
		tod.call("set_quality_level", int(_settings["quality"]))
	SaveSystem.save_settings(_settings)


func _update_sensitivity_label() -> void:
	if _sensitivity_value != null:
		_sensitivity_value.text = "%.4f" % float(_settings.get("mouse_sensitivity", 0.0024))


func _apply_settings() -> void:
	var sensitivity := clampf(float(_settings.get("mouse_sensitivity", 0.0024)), 0.0006, 0.006)
	_settings["mouse_sensitivity"] = sensitivity
	var player := get_tree().get_first_node_in_group("player")
	if player != null and "mouse_sensitivity" in player:
		player.set("mouse_sensitivity", sensitivity)
	var quality := clampi(int(_settings.get("quality", 0)), 0, 2)
	_settings["quality"] = quality
	var tod := get_tree().get_first_node_in_group("time_of_day")
	if tod != null and tod.has_method("set_quality_level"):
		tod.call("set_quality_level", quality)


func _show_menu() -> void:
	Engine.time_scale = 1.0
	_is_transitioning = false
	_settings_panel.visible = false
	_main_panel.visible = true
	_main_panel.modulate.a = 1.0
	_menu_root.visible = true
	_menu_root.modulate.a = 1.0
	_fade_overlay.modulate.a = 0.0
	_fade_overlay.visible = false
	if _embers != null:
		_embers.emitting = true
	_continue_button.disabled = not SaveSystem.has_save()
	if _footer != null:
		if CharacterVisual.models_imported():
			_footer.text = FOOTER_TEXT
			_footer.add_theme_color_override("font_color", DIM_TEXT)
		else:
			_footer.text = FOOTER_MISSING_FBX
			_footer.add_theme_color_override("font_color", Color(1.0, 0.62, 0.42, 0.95))
	_set_gameplay_ui_visible(false)
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_play_button.grab_focus()
	_play_entrance_animation()


func _play_entrance_animation() -> void:
	_title_label.modulate.a = 0.0
	_subtitle_label.modulate.a = 0.0
	_divider.modulate.a = 0.0
	_footer.modulate.a = 0.0
	for btn in _menu_buttons:
		btn.modulate.a = 0.0

	var tw := _ui_tween()
	tw.set_parallel(true)
	tw.tween_property(_title_label, "modulate:a", 1.0, 0.65).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(_subtitle_label, "modulate:a", 1.0, 0.55).set_delay(0.18).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(_divider, "modulate:a", 1.0, 0.50).set_delay(0.28).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

	for i in range(_menu_buttons.size()):
		var btn := _menu_buttons[i]
		tw.tween_property(btn, "modulate:a", 1.0, 0.36).set_delay(0.32 + float(i) * 0.07).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

	tw.tween_property(_footer, "modulate:a", 1.0, 0.55).set_delay(0.62).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func _start_gameplay_transition() -> void:
	_is_transitioning = true
	_fade_overlay.visible = true
	_fade_overlay.modulate.a = 0.0
	if _embers != null:
		_embers.emitting = false

	var tw := _ui_tween()
	tw.set_parallel(true)
	tw.tween_property(_main_panel, "modulate:a", 0.0, 0.32).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	tw.tween_property(_footer, "modulate:a", 0.0, 0.25).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	tw.tween_property(_fade_overlay, "modulate:a", 0.85, 0.35).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(func() -> void:
		_start_gameplay()
		var reveal := _ui_tween()
		reveal.tween_property(_fade_overlay, "modulate:a", 0.0, 0.55).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		reveal.chain().tween_callback(func() -> void:
			_fade_overlay.visible = false
			_is_transitioning = false
		)
	)


func _start_intro_transition() -> void:
	_is_transitioning = true
	_fade_overlay.visible = true
	_fade_overlay.modulate.a = 0.0
	if _embers != null:
		_embers.emitting = false

	var tw := _ui_tween()
	tw.set_parallel(true)
	tw.tween_property(_menu_root, "modulate:a", 0.0, 0.35).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	tw.tween_property(_fade_overlay, "modulate:a", 1.0, 0.4).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(func() -> void:
		_menu_root.visible = false
		_fade_overlay.visible = false
		var intro := IntroCutscene.new()
		intro.finished.connect(_on_intro_finished)
		get_parent().add_child(intro)
		intro.start()
	)


func _on_intro_finished() -> void:
	_start_gameplay()


func _start_gameplay() -> void:
	_menu_root.visible = false
	_settings_panel.visible = false
	_set_gameplay_ui_visible(true)
	_autosave_timer = 0.0
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _set_gameplay_ui_visible(shown: bool) -> void:
	var parent := get_parent()
	if parent == null:
		return
	for ui_name in GAMEPLAY_UI:
		var node := parent.get_node_or_null(String(ui_name)) as CanvasLayer
		if node != null:
			node.visible = shown


func _ui_tween() -> Tween:
	var tw := create_tween()
	tw.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
	return tw


# =============================================================================
# Save / load
# =============================================================================

func _collect_save_data() -> Dictionary:
	var data := {"settings": _settings.duplicate(true)}
	var player := get_tree().get_first_node_in_group("player")
	if player != null and player.has_method("get_save_data"):
		data["player"] = player.call("get_save_data")
	var tod := get_tree().get_first_node_in_group("time_of_day")
	if tod != null and tod.has_method("get_save_data"):
		data["time_of_day"] = tod.call("get_save_data")
	var weather := get_tree().get_first_node_in_group("weather")
	if weather != null and weather.has_method("get_save_data"):
		data["weather"] = weather.call("get_save_data")
	var narrative := get_tree().get_first_node_in_group("narrative")
	if narrative != null and narrative.has_method("get_save_data"):
		data["narrative"] = narrative.call("get_save_data")
	return data


func _apply_save_data(data: Dictionary) -> bool:
	var applied_player := false
	var player := get_tree().get_first_node_in_group("player")
	var player_data: Variant = data.get("player", null)
	if player != null and player_data is Dictionary and player.has_method("apply_save_data"):
		player.call("apply_save_data", player_data as Dictionary)
		applied_player = true
	var tod := get_tree().get_first_node_in_group("time_of_day")
	var tod_data: Variant = data.get("time_of_day", null)
	if tod != null and tod_data is Dictionary and tod.has_method("apply_save_data"):
		tod.call("apply_save_data", tod_data as Dictionary)
	var weather := get_tree().get_first_node_in_group("weather")
	var weather_data: Variant = data.get("weather", null)
	if weather != null and weather_data is Dictionary and weather.has_method("apply_save_data"):
		weather.call("apply_save_data", weather_data as Dictionary)
	var narrative := get_tree().get_first_node_in_group("narrative")
	var narrative_data: Variant = data.get("narrative", null)
	if narrative != null and narrative_data is Dictionary and narrative.has_method("apply_save_data"):
		narrative.call("apply_save_data", narrative_data as Dictionary)
	var settings_data: Variant = data.get("settings", null)
	if settings_data is Dictionary:
		_settings["mouse_sensitivity"] = clampf(float((settings_data as Dictionary).get("mouse_sensitivity", _settings["mouse_sensitivity"])), 0.0006, 0.006)
		_settings["quality"] = clampi(int((settings_data as Dictionary).get("quality", _settings["quality"])), 0, 2)
		_apply_settings()
		SaveSystem.save_settings(_settings)
	return applied_player


func _save_game(silent: bool) -> void:
	if SaveSystem.write_save(_collect_save_data()):
		_autosave_timer = 0.0
		_show_toast("Autosaved" if silent else "Game saved")


func _show_toast(text: String) -> void:
	if _toast == null:
		return
	_toast.text = text
	_toast_time = 1.8
	_toast.modulate.a = 1.0


# =============================================================================
# UI construction
# =============================================================================

func _build_ui() -> void:
	_menu_root = Control.new()
	_menu_root.name = "MenuRoot"
	_menu_root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_menu_root)
	_menu_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	# 1) Soft radial atmospheric vignette — lets the live 3D open world breathe!
	_backdrop = TextureRect.new()
	_backdrop.name = "BackdropVignette"
	_backdrop.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_backdrop.stretch_mode = TextureRect.STRETCH_SCALE
	_backdrop.texture = _make_radial_gradient(
		Color(0.02, 0.035, 0.055, 0.32),
		Color(0.01, 0.018, 0.030, 0.84)
	)
	_backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_menu_root.add_child(_backdrop)
	_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	# 2) Smooth bottom ember gradient (replaces the harsh flat orange strip).
	_ember_glow = TextureRect.new()
	_ember_glow.name = "EmberGlow"
	_ember_glow.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_ember_glow.stretch_mode = TextureRect.STRETCH_SCALE
	_ember_glow.texture = _make_vertical_gradient(
		Color(0.75, 0.32, 0.08, 0.0),
		Color(0.85, 0.36, 0.10, 0.24)
	)
	_ember_glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_menu_root.add_child(_ember_glow)
	_ember_glow.anchor_left = 0.0
	_ember_glow.anchor_right = 1.0
	_ember_glow.anchor_top = 0.55
	_ember_glow.anchor_bottom = 1.0

	# 3) Floating rising ash / ember particles across the live menu.
	_embers = _make_ember_particles()
	_menu_root.add_child(_embers)

	# --- Main column --------------------------------------------------------
	_main_panel = VBoxContainer.new()
	_main_panel.name = "MainPanel"
	_main_panel.alignment = BoxContainer.ALIGNMENT_CENTER
	_main_panel.add_theme_constant_override("separation", 12)
	_menu_root.add_child(_main_panel)
	_main_panel.anchor_left = 0.0
	_main_panel.anchor_right = 1.0
	_main_panel.anchor_top = 0.0
	_main_panel.anchor_bottom = 1.0
	_main_panel.offset_left = 24.0
	_main_panel.offset_right = -24.0
	_main_panel.offset_top = 36.0
	_main_panel.offset_bottom = -48.0

	_title_label = Label.new()
	_title_label.name = "Title"
	_title_label.text = TITLE_TEXT
	_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_label.add_theme_font_size_override("font_size", 96)
	_title_label.add_theme_color_override("font_color", TITLE_COLOR)
	_title_label.add_theme_color_override("font_outline_color", Color(0.015, 0.02, 0.03, 0.92))
	_title_label.add_theme_constant_override("outline_size", 10)
	_title_label.add_theme_color_override("font_shadow_color", Color(1.0, 0.56, 0.18, 0.28))
	_title_label.add_theme_constant_override("shadow_offset_x", 0)
	_title_label.add_theme_constant_override("shadow_offset_y", 6)
	_title_label.add_theme_constant_override("shadow_outline_size", 20)
	_main_panel.add_child(_title_label)

	_subtitle_label = Label.new()
	_subtitle_label.name = "Subtitle"
	_subtitle_label.text = SUBTITLE_TEXT
	_subtitle_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_subtitle_label.add_theme_font_size_override("font_size", 19)
	_subtitle_label.add_theme_color_override("font_color", ACCENT)
	_subtitle_label.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.8))
	_subtitle_label.add_theme_constant_override("shadow_offset_x", 0)
	_subtitle_label.add_theme_constant_override("shadow_offset_y", 2)
	_main_panel.add_child(_subtitle_label)

	# Thin horizontal golden accent divider fading cleanly at both ends.
	_divider = TextureRect.new()
	_divider.name = "AccentDivider"
	_divider.custom_minimum_size = Vector2(360.0, 2.0)
	_divider.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_divider.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_divider.texture = _make_horizontal_divider_gradient(ACCENT)
	_divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_main_panel.add_child(_divider)

	var spacer_top := Control.new()
	spacer_top.custom_minimum_size = Vector2(0.0, 26.0)
	spacer_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_main_panel.add_child(spacer_top)

	_menu_buttons.clear()
	_play_button = _make_button("PLAY", _on_play_pressed, true)
	_play_button.name = "PlayButton"
	_main_panel.add_child(_play_button)
	_menu_buttons.append(_play_button)

	_continue_button = _make_button("CONTINUE", _on_continue_pressed, false)
	_continue_button.name = "ContinueButton"
	_main_panel.add_child(_continue_button)
	_menu_buttons.append(_continue_button)

	var settings_button := _make_button("SETTINGS", _on_settings_pressed, false)
	settings_button.name = "SettingsButton"
	_main_panel.add_child(settings_button)
	_menu_buttons.append(settings_button)

	var quit_button := _make_button("QUIT", _on_quit_pressed, false)
	quit_button.name = "QuitButton"
	_main_panel.add_child(quit_button)
	_menu_buttons.append(quit_button)

	# --- Footer hints -------------------------------------------------------
	_footer = Label.new()
	_footer.name = "Footer"
	_footer.text = FOOTER_TEXT
	_footer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_footer.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_footer.add_theme_font_size_override("font_size", 13)
	_footer.add_theme_color_override("font_color", DIM_TEXT)
	_footer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_menu_root.add_child(_footer)
	_footer.anchor_left = 0.0
	_footer.anchor_right = 1.0
	_footer.anchor_top = 1.0
	_footer.anchor_bottom = 1.0
	_footer.offset_left = 20.0
	_footer.offset_right = -20.0
	_footer.offset_top = -42.0
	_footer.offset_bottom = -14.0

	# --- Save toast (visible even during gameplay!) -------------------------
	_toast = Label.new()
	_toast.name = "Toast"
	_toast.text = ""
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.add_theme_font_size_override("font_size", 18)
	_toast.add_theme_color_override("font_color", ACCENT)
	_toast.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.85))
	_toast.add_theme_constant_override("outline_size", 5)
	_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_toast)
	_toast.anchor_left = 0.5
	_toast.anchor_right = 0.5
	_toast.anchor_top = 0.0
	_toast.anchor_bottom = 0.0
	_toast.offset_left = -260.0
	_toast.offset_right = 260.0
	_toast.offset_top = 26.0
	_toast.offset_bottom = 62.0

	_build_settings_panel()

	# --- Seamless transition fade overlay (topmost) -------------------------
	_fade_overlay = ColorRect.new()
	_fade_overlay.name = "TransitionFade"
	_fade_overlay.color = Color(0.015, 0.02, 0.03, 1.0)
	_fade_overlay.modulate.a = 0.0
	_fade_overlay.visible = false
	_fade_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_fade_overlay)
	_fade_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _build_settings_panel() -> void:
	_settings_panel = PanelContainer.new()
	_settings_panel.name = "SettingsPanel"
	_settings_panel.add_theme_stylebox_override("panel", _panel_style())
	_settings_panel.visible = false
	_settings_panel.pivot_offset = Vector2(300.0, 210.0)
	_menu_root.add_child(_settings_panel)
	_settings_panel.anchor_left = 0.5
	_settings_panel.anchor_right = 0.5
	_settings_panel.anchor_top = 0.5
	_settings_panel.anchor_bottom = 0.5
	_settings_panel.offset_left = -300.0
	_settings_panel.offset_right = 300.0
	_settings_panel.offset_top = -210.0
	_settings_panel.offset_bottom = 210.0
	_settings_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_settings_panel.grow_vertical = Control.GROW_DIRECTION_BOTH

	var box := VBoxContainer.new()
	box.name = "SettingsBox"
	box.add_theme_constant_override("separation", 16)
	_settings_panel.add_child(box)

	var heading := Label.new()
	heading.text = "SETTINGS"
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	heading.add_theme_font_size_override("font_size", 32)
	heading.add_theme_color_override("font_color", TITLE_COLOR)
	box.add_child(heading)

	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0.0, 6.0)
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(spacer)

	# Mouse sensitivity.
	var sensitivity_row := VBoxContainer.new()
	sensitivity_row.add_theme_constant_override("separation", 6)
	box.add_child(sensitivity_row)

	var sensitivity_header := HBoxContainer.new()
	sensitivity_row.add_child(sensitivity_header)

	var sensitivity_caption := Label.new()
	sensitivity_caption.text = "Mouse sensitivity"
	sensitivity_caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sensitivity_caption.add_theme_font_size_override("font_size", 18)
	sensitivity_caption.add_theme_color_override("font_color", DIM_TEXT)
	sensitivity_header.add_child(sensitivity_caption)

	_sensitivity_value = Label.new()
	_sensitivity_value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_sensitivity_value.add_theme_font_size_override("font_size", 18)
	_sensitivity_value.add_theme_color_override("font_color", ACCENT)
	sensitivity_header.add_child(_sensitivity_value)

	_sensitivity_slider = HSlider.new()
	_sensitivity_slider.name = "SensitivitySlider"
	_sensitivity_slider.min_value = 0.0006
	_sensitivity_slider.max_value = 0.006
	_sensitivity_slider.step = 0.0002
	_sensitivity_slider.custom_minimum_size = Vector2(0.0, 28.0)
	_sensitivity_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sensitivity_slider.value_changed.connect(_on_sensitivity_changed)
	sensitivity_row.add_child(_sensitivity_slider)

	# Graphics quality.
	var quality_row := VBoxContainer.new()
	quality_row.add_theme_constant_override("separation", 6)
	box.add_child(quality_row)

	var quality_caption := Label.new()
	quality_caption.text = "Graphics quality"
	quality_caption.add_theme_font_size_override("font_size", 18)
	quality_caption.add_theme_color_override("font_color", DIM_TEXT)
	quality_row.add_child(quality_caption)

	_quality_option = OptionButton.new()
	_quality_option.name = "QualityOption"
	_quality_option.add_item("High", 0)
	_quality_option.add_item("Medium", 1)
	_quality_option.add_item("Low", 2)
	_quality_option.custom_minimum_size = Vector2(0.0, 44.0)
	_quality_option.add_theme_font_size_override("font_size", 18)
	_quality_option.item_selected.connect(_on_quality_selected)
	quality_row.add_child(_quality_option)

	var info := Label.new()
	info.text = "Graphics quality also changes with the G key in game.\nAutosave writes every 20 seconds, and F5 saves at any time."
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.add_theme_font_size_override("font_size", 14)
	info.add_theme_color_override("font_color", Color(0.66, 0.73, 0.80, 0.72))
	box.add_child(info)

	var spacer_bottom := Control.new()
	spacer_bottom.custom_minimum_size = Vector2(0.0, 6.0)
	spacer_bottom.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spacer_bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(spacer_bottom)

	var back_button := _make_button("BACK", _on_settings_back_pressed, false)
	back_button.name = "BackButton"
	back_button.custom_minimum_size = Vector2(240.0, 48.0)
	back_button.pivot_offset = Vector2(120.0, 24.0)
	back_button.add_theme_font_size_override("font_size", 19)
	box.add_child(back_button)


func _make_button(text: String, on_pressed: Callable, is_primary: bool = false) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(340.0, 56.0)
	button.pivot_offset = Vector2(170.0, 28.0)
	button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	button.focus_mode = Control.FOCUS_ALL
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.add_theme_font_size_override("font_size", 22)
	button.add_theme_color_override("font_color", TITLE_COLOR)
	button.add_theme_color_override("font_hover_color", Color(1.0, 0.90, 0.70, 1.0))
	button.add_theme_color_override("font_pressed_color", ACCENT)
	button.add_theme_color_override("font_focus_color", Color(1.0, 0.90, 0.70, 1.0))
	button.add_theme_color_override("font_disabled_color", Color(0.55, 0.60, 0.66, 0.45))

	var normal := _button_style(
		Color(0.06, 0.09, 0.12, 0.72) if not is_primary else Color(0.24, 0.14, 0.06, 0.88),
		Color(1.0, 1.0, 1.0, 0.18) if not is_primary else Color(1.0, 0.72, 0.34, 0.90),
		2 if is_primary else 1
	)
	var hover := _button_style(
		Color(0.26, 0.16, 0.08, 0.92),
		Color(1.0, 0.78, 0.42, 0.98),
		2
	)
	var pressed := _button_style(
		Color(0.32, 0.19, 0.08, 0.96),
		Color(1.0, 0.82, 0.48, 1.0),
		2
	)
	var disabled := _button_style(
		Color(0.05, 0.07, 0.09, 0.45),
		Color(1.0, 1.0, 1.0, 0.08),
		1
	)

	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("focus", hover)
	button.add_theme_stylebox_override("pressed", pressed)
	button.add_theme_stylebox_override("disabled", disabled)

	button.pressed.connect(on_pressed)
	button.mouse_entered.connect(func() -> void:
		if button.disabled:
			return
		var tw := _ui_tween()
		tw.tween_property(button, "scale", Vector2(1.04, 1.04), 0.14).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	)
	button.mouse_exited.connect(func() -> void:
		var tw := _ui_tween()
		tw.tween_property(button, "scale", Vector2.ONE, 0.14).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	)
	return button


func _button_style(bg: Color, border: Color, border_width: int = 1) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(border_width)
	s.set_corner_radius_all(6)
	s.shadow_color = Color(0.0, 0.0, 0.0, 0.35)
	s.shadow_size = 8
	s.shadow_offset = Vector2(0, 3)
	s.content_margin_left = 20.0
	s.content_margin_right = 20.0
	s.content_margin_top = 10.0
	s.content_margin_bottom = 10.0
	return s


func _panel_style() -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = Color(0.04, 0.06, 0.09, 0.90)
	s.border_color = Color(1.0, 0.72, 0.34, 0.42)
	s.set_border_width_all(2)
	s.set_corner_radius_all(12)
	s.shadow_color = Color(0.0, 0.0, 0.0, 0.55)
	s.shadow_size = 22
	s.shadow_offset = Vector2(0, 8)
	s.content_margin_left = 34.0
	s.content_margin_right = 34.0
	s.content_margin_top = 28.0
	s.content_margin_bottom = 26.0
	return s


# =============================================================================
# Procedural visual textures (zero external asset dependencies)
# =============================================================================

func _make_radial_gradient(center_color: Color, edge_color: Color) -> GradientTexture2D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	g.colors = PackedColorArray([center_color, Color(edge_color.r, edge_color.g, edge_color.b, edge_color.a * 0.62), edge_color])
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.48)
	tex.fill_to = Vector2(1.0, 1.0)
	tex.width = 512
	tex.height = 512
	return tex


func _make_vertical_gradient(top_color: Color, bottom_color: Color) -> GradientTexture2D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 1.0])
	g.colors = PackedColorArray([top_color, bottom_color])
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.fill_from = Vector2(0.5, 0.0)
	tex.fill_to = Vector2(0.5, 1.0)
	tex.width = 16
	tex.height = 256
	return tex


func _make_horizontal_divider_gradient(color: Color) -> GradientTexture2D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
	g.colors = PackedColorArray([Color(color.r, color.g, color.b, 0.0), Color(color.r, color.g, color.b, 0.85), Color(color.r, color.g, color.b, 0.0)])
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.fill_from = Vector2(0.0, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.width = 256
	tex.height = 4
	return tex


func _make_ember_particles() -> CPUParticles2D:
	var p := CPUParticles2D.new()
	p.name = "EmberParticles"
	p.process_mode = Node.PROCESS_MODE_ALWAYS
	p.amount = 36
	p.lifetime = 5.5
	p.preprocess = 3.0
	p.position = Vector2(640.0, 740.0)
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	p.emission_rect_extents = Vector2(720.0, 20.0)
	p.direction = Vector2(0.18, -1.0)
	p.spread = 18.0
	p.gravity = Vector2(8.0, -14.0)
	p.initial_velocity_min = 24.0
	p.initial_velocity_max = 68.0
	p.scale_amount_min = 1.6
	p.scale_amount_max = 4.2
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.25, 0.75, 1.0])
	ramp.colors = PackedColorArray([
		Color(1.0, 0.75, 0.35, 0.0),
		Color(1.0, 0.68, 0.28, 0.75),
		Color(0.95, 0.42, 0.16, 0.45),
		Color(0.6, 0.25, 0.12, 0.0),
	])
	p.color_ramp = ramp
	return p
