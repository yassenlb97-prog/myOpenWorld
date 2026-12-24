extends CanvasLayer
## ASHEN HORIZON main menu with Play (new game), Continue (load the save),
## Settings, and Quit. It also runs the save system: autosave every 20 seconds
## while playing, quick save on F5, and save on window close.

const SaveSystem = preload("res://scripts/SaveSystem.gd")
const CharacterVisual = preload("res://scripts/CharacterVisual.gd")

const AUTOSAVE_INTERVAL := 20.0
const FOOTER_TEXT := "W  Forward   S  Back   A / D  Left / Right   Shift  Sprint   Space  Jump   Click  Sword   Right Click  Block / Parry   E  Talk   F5  Save   ·   Autosave is on"
const FOOTER_MISSING_FBX := "Character models are not imported yet: open this project in the Godot editor once so the FBX files load."
const TITLE_TEXT := "ASHEN HORIZON"
const SUBTITLE_TEXT := "VAELORA  ·  AGE OF THE VEILBREAK"
const TITLE_COLOR := Color(0.96, 0.91, 0.80, 1.0)
const DIM_TEXT := Color(0.76, 0.83, 0.90, 0.86)
const ACCENT := Color(1.0, 0.72, 0.36, 1.0)
const GAMEPLAY_UI := ["HUD", "TutorialUI", "DialogueUI", "QuestLogUI", "WorldMapUI"]

var _settings: Dictionary = {"mouse_sensitivity": 0.0024, "quality": 0}
var _menu_root: Control = null
var _main_panel: VBoxContainer = null
var _settings_panel: PanelContainer = null
var _play_button: Button = null
var _continue_button: Button = null
var _sensitivity_slider: HSlider = null
var _sensitivity_value: Label = null
var _quality_option: OptionButton = null
var _footer: Label = null
var _toast: Label = null
var _toast_time: float = 0.0
var _autosave_timer: float = 0.0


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
	if _menu_root == null or _menu_root.visible:
		return
	_autosave_timer += delta
	if _autosave_timer >= AUTOSAVE_INTERVAL:
		_save_game(true)


func _unhandled_input(event: InputEvent) -> void:
	if _menu_root == null or _menu_root.visible:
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
	_start_gameplay()


func _on_continue_pressed() -> void:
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
	_start_gameplay()


func _on_settings_pressed() -> void:
	_main_panel.visible = false
	_settings_panel.visible = true
	_sensitivity_slider.set_value_no_signal(clampf(float(_settings.get("mouse_sensitivity", 0.0024)), 0.0006, 0.006))
	_quality_option.select(clampi(int(_settings.get("quality", 0)), 0, 2))
	_update_sensitivity_label()


func _on_settings_back_pressed() -> void:
	SaveSystem.save_settings(_settings)
	_settings_panel.visible = false
	_main_panel.visible = true
	_play_button.grab_focus()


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
	_settings_panel.visible = false
	_main_panel.visible = true
	_menu_root.visible = true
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

	var background := ColorRect.new()
	background.name = "Background"
	background.color = Color(0.03, 0.045, 0.065, 0.78)
	_menu_root.add_child(background)
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	# Bottom ember glow strip.
	var glow := ColorRect.new()
	glow.name = "EmberGlow"
	glow.color = Color(0.65, 0.30, 0.10, 0.16)
	glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_menu_root.add_child(glow)
	glow.anchor_left = 0.0
	glow.anchor_right = 1.0
	glow.anchor_top = 1.0
	glow.anchor_bottom = 1.0
	glow.offset_top = -150.0
	glow.offset_bottom = 0.0

	# --- Main column --------------------------------------------------------
	_main_panel = VBoxContainer.new()
	_main_panel.name = "MainPanel"
	_main_panel.alignment = BoxContainer.ALIGNMENT_CENTER
	_main_panel.add_theme_constant_override("separation", 14)
	_menu_root.add_child(_main_panel)
	_main_panel.anchor_left = 0.0
	_main_panel.anchor_right = 1.0
	_main_panel.anchor_top = 0.0
	_main_panel.anchor_bottom = 1.0
	_main_panel.offset_top = 40.0
	_main_panel.offset_bottom = -40.0

	var title := Label.new()
	title.name = "Title"
	title.text = TITLE_TEXT
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 108)
	title.add_theme_color_override("font_color", TITLE_COLOR)
	title.add_theme_color_override("font_outline_color", Color(0.02, 0.025, 0.035, 0.95))
	title.add_theme_constant_override("outline_size", 12)
	title.add_theme_color_override("font_shadow_color", Color(1.0, 0.55, 0.20, 0.28))
	title.add_theme_constant_override("shadow_offset_x", 0)
	title.add_theme_constant_override("shadow_offset_y", 6)
	title.add_theme_constant_override("shadow_outline_size", 18)
	_main_panel.add_child(title)

	var subtitle := Label.new()
	subtitle.name = "Subtitle"
	subtitle.text = SUBTITLE_TEXT
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.add_theme_font_size_override("font_size", 22)
	subtitle.add_theme_color_override("font_color", ACCENT)
	subtitle.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.7))
	subtitle.add_theme_constant_override("shadow_offset_x", 1)
	subtitle.add_theme_constant_override("shadow_offset_y", 2)
	_main_panel.add_child(subtitle)

	var spacer_top := Control.new()
	spacer_top.custom_minimum_size = Vector2(0.0, 34.0)
	spacer_top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_main_panel.add_child(spacer_top)

	_play_button = _make_button("PLAY", _on_play_pressed, true)
	_play_button.name = "PlayButton"
	_main_panel.add_child(_play_button)

	_continue_button = _make_button("CONTINUE", _on_continue_pressed, false)
	_continue_button.name = "ContinueButton"
	_main_panel.add_child(_continue_button)

	var settings_button := _make_button("SETTINGS", _on_settings_pressed, false)
	settings_button.name = "SettingsButton"
	_main_panel.add_child(settings_button)

	var quit_button := _make_button("QUIT", _on_quit_pressed, false)
	quit_button.name = "QuitButton"
	_main_panel.add_child(quit_button)

	# --- Footer hints -------------------------------------------------------
	var footer := Label.new()
	footer.name = "Footer"
	footer.text = FOOTER_TEXT
	footer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	footer.add_theme_font_size_override("font_size", 14)
	footer.add_theme_color_override("font_color", DIM_TEXT)
	footer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_menu_root.add_child(footer)
	footer.anchor_left = 0.0
	footer.anchor_right = 1.0
	footer.anchor_top = 1.0
	footer.anchor_bottom = 1.0
	footer.offset_top = -44.0
	footer.offset_bottom = -16.0
	_footer = footer

	# --- Save toast ---------------------------------------------------------
	_toast = Label.new()
	_toast.name = "Toast"
	_toast.text = ""
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.add_theme_font_size_override("font_size", 20)
	_toast.add_theme_color_override("font_color", ACCENT)
	_toast.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.85))
	_toast.add_theme_constant_override("outline_size", 6)
	_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_menu_root.add_child(_toast)
	_toast.anchor_left = 0.5
	_toast.anchor_right = 0.5
	_toast.anchor_top = 0.0
	_toast.anchor_bottom = 0.0
	_toast.offset_left = -260.0
	_toast.offset_right = 260.0
	_toast.offset_top = 30.0
	_toast.offset_bottom = 70.0

	_build_settings_panel()


func _build_settings_panel() -> void:
	_settings_panel = PanelContainer.new()
	_settings_panel.name = "SettingsPanel"
	_settings_panel.add_theme_stylebox_override("panel", _panel_style())
	_settings_panel.visible = false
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
	heading.add_theme_font_size_override("font_size", 34)
	heading.add_theme_color_override("font_color", TITLE_COLOR)
	box.add_child(heading)

	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0.0, 8.0)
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
	sensitivity_caption.add_theme_font_size_override("font_size", 19)
	sensitivity_caption.add_theme_color_override("font_color", DIM_TEXT)
	sensitivity_header.add_child(sensitivity_caption)

	_sensitivity_value = Label.new()
	_sensitivity_value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_sensitivity_value.add_theme_font_size_override("font_size", 19)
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
	quality_caption.add_theme_font_size_override("font_size", 19)
	quality_caption.add_theme_color_override("font_color", DIM_TEXT)
	quality_row.add_child(quality_caption)

	_quality_option = OptionButton.new()
	_quality_option.name = "QualityOption"
	_quality_option.add_item("High", 0)
	_quality_option.add_item("Medium", 1)
	_quality_option.add_item("Low", 2)
	_quality_option.custom_minimum_size = Vector2(0.0, 44.0)
	_quality_option.add_theme_font_size_override("font_size", 19)
	_quality_option.item_selected.connect(_on_quality_selected)
	quality_row.add_child(_quality_option)

	var info := Label.new()
	info.text = "Graphics quality also changes with the G key in game.\nAutosave writes every 20 seconds, and F5 saves at any time."
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.add_theme_font_size_override("font_size", 15)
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
	back_button.add_theme_font_size_override("font_size", 20)
	box.add_child(back_button)


func _make_button(text: String, on_pressed: Callable, is_primary: bool = false) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(340.0, 56.0)
	button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	button.focus_mode = Control.FOCUS_ALL
	button.add_theme_font_size_override("font_size", 24)
	button.add_theme_color_override("font_color", TITLE_COLOR)
	button.add_theme_color_override("font_hover_color", Color(1.0, 0.88, 0.66, 1.0))
	button.add_theme_color_override("font_pressed_color", Color(1.0, 0.72, 0.36, 1.0))
	button.add_theme_color_override("font_focus_color", Color(1.0, 0.88, 0.66, 1.0))
	button.add_theme_color_override("font_disabled_color", Color(0.55, 0.60, 0.66, 0.55))
	var normal := _button_style(
		Color(0.07, 0.10, 0.13, 0.90) if not is_primary else Color(0.20, 0.13, 0.07, 0.94),
		Color(1.0, 1.0, 1.0, 0.16) if not is_primary else Color(1.0, 0.72, 0.36, 0.85)
	)
	var hover := _button_style(Color(0.20, 0.14, 0.08, 0.96), Color(1.0, 0.74, 0.38, 0.95))
	var pressed := _button_style(Color(0.30, 0.19, 0.09, 0.98), Color(1.0, 0.82, 0.50, 1.0))
	var disabled := _button_style(Color(0.05, 0.06, 0.075, 0.60), Color(1.0, 1.0, 1.0, 0.06))
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", pressed)
	button.add_theme_stylebox_override("focus", hover)
	button.add_theme_stylebox_override("disabled", disabled)
	if on_pressed.is_valid():
		button.pressed.connect(on_pressed)
	return button


func _button_style(background: Color, border: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = background
	style.border_color = border
	style.set_border_width_all(1)
	style.set_corner_radius_all(6)
	style.content_margin_left = 20.0
	style.content_margin_right = 20.0
	style.content_margin_top = 10.0
	style.content_margin_bottom = 10.0
	return style


func _panel_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.035, 0.05, 0.07, 0.95)
	style.border_color = Color(1.0, 0.72, 0.36, 0.40)
	style.set_border_width_all(1)
	style.set_corner_radius_all(10)
	style.content_margin_left = 34.0
	style.content_margin_right = 34.0
	style.content_margin_top = 26.0
	style.content_margin_bottom = 26.0
	return style
