extends CanvasLayer
## Guided onboarding, the always-on objective tracker, and small toast
## messages. The tutorial makes the player do each action once (move, sprint,
## jump, block, talk) and gets out of the way after that.

const TEXT_MAIN := Color(0.96, 0.97, 1.0, 0.97)
const TEXT_DIM := Color(0.80, 0.86, 0.92, 0.82)
const ACCENT := Color(1.0, 0.80, 0.42, 1.0)

const STEPS: Array[Dictionary] = [
	{"id": "move", "text": "Move  ·  W A S D"},
	{"id": "sprint", "text": "Hold Shift while moving to sprint"},
	{"id": "jump", "text": "Press Space to jump"},
	{"id": "block", "text": "Hold Right Mouse to block  ·  tap it just before a hit to parry"},
	{"id": "talk", "text": "Find Elder Sable Morrow in Mistlake Village and press E to talk"}
]

var _player: Node = null
var _narrative: Node = null
var _dialogue: Node = null
var _tutorial_panel: PanelContainer = null
var _tutorial_label: Label = null
var _tutorial_step_label: Label = null
var _objective_panel: PanelContainer = null
var _objective_label: Label = null
var _toast_label: Label = null
var _toast_time: float = 0.0
var _step_index: int = 0
var _tutorial_active: bool = true
var _update_accum: float = 0.0
var _last_objective: String = ""


func _ready() -> void:
	layer = 12
	add_to_group("tutorial_ui")
	_build_ui()
	_refresh_tutorial_prompt()


func reset_tutorial() -> void:
	_step_index = 0
	_tutorial_active = true
	_tutorial_panel.visible = true
	_objective_panel.visible = false
	_refresh_tutorial_prompt()


func skip_tutorial() -> void:
	_finish_tutorial(false)


func show_toast(text: String) -> void:
	if _toast_label == null:
		return
	_toast_label.text = text
	_toast_label.modulate.a = 1.0
	_toast_time = 2.6


func _process(delta: float) -> void:
	if _toast_time > 0.0:
		_toast_time -= delta
		_toast_label.modulate.a = clampf(_toast_time / 0.6, 0.0, 1.0)
	_update_accum += delta
	if _update_accum < 0.12:
		return
	_update_accum = 0.0
	_resolve_references()
	_update_objective()
	if _tutorial_active:
		_check_tutorial_step()


func _resolve_references() -> void:
	if _player == null or not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player")
	if _narrative == null or not is_instance_valid(_narrative):
		_narrative = get_tree().get_first_node_in_group("narrative")
	if _dialogue == null or not is_instance_valid(_dialogue):
		_dialogue = get_tree().get_first_node_in_group("dialogue_ui")


func _check_tutorial_step() -> void:
	if _step_index >= STEPS.size() or _player == null:
		return
	var step: Dictionary = STEPS[_step_index]
	if _step_done(String(step.get("id", ""))):
		_step_index += 1
		_play_ui_sound()
		if _step_index >= STEPS.size():
			_finish_tutorial(true)
		else:
			_refresh_tutorial_prompt()


func _step_done(step_id: String) -> bool:
	match step_id:
		"move":
			var velocity: Variant = _player.get("velocity")
			if velocity is Vector3:
				var v := velocity as Vector3
				return Vector2(v.x, v.z).length() > 1.4
			return false
		"sprint":
			return bool(_player.get("is_sprinting"))
		"jump":
			var jump_velocity: Variant = _player.get("velocity")
			if jump_velocity is Vector3:
				return (jump_velocity as Vector3).y > 1.0
			return false
		"block":
			return int(_player.get("block_count")) > 0
		"talk":
			return _dialogue != null and bool(_dialogue.call("is_open_ui"))
	return true


func _finish_tutorial(show_message: bool) -> void:
	_tutorial_active = false
	_step_index = STEPS.size()
	_tutorial_panel.visible = false
	_objective_panel.visible = true
	if show_message:
		_play_ui_sound()
		show_toast("Tutorial complete  ·  follow the objective, press M for the map")


func _refresh_tutorial_prompt() -> void:
	if _tutorial_panel == null:
		return
	if _step_index >= STEPS.size() or not _tutorial_active:
		_tutorial_panel.visible = false
		return
	_tutorial_panel.visible = true
	_tutorial_step_label.text = "STEP %d / %d" % [_step_index + 1, STEPS.size()]
	_tutorial_label.text = String(STEPS[_step_index].get("text", ""))


func _update_objective() -> void:
	if _objective_label == null:
		return
	var text := ""
	if _narrative != null:
		if bool(_narrative.get("game_completed")):
			text = "The Veil's Dawn is complete  —  the realm remembers your choice."
		else:
			var active_id := String(_narrative.get("active_main_id"))
			if active_id != "":
				var quest: Dictionary = _narrative.call("get_quest", active_id) as Dictionary
				var title := String(quest.get("title", ""))
				var objectives: Variant = quest.get("objectives", [])
				if objectives is Array and not (objectives as Array).is_empty():
					text = "%s  —  %s" % [title, String((objectives as Array)[0])]
				else:
					text = title
			else:
				var available: Dictionary = _narrative.call("get_available_main_quest") as Dictionary
				if not available.is_empty():
					var giver_name := String(_narrative.call("get_character_name", String(available.get("giver", ""))))
					text = "Find %s and accept  \"%s\"" % [giver_name, String(available.get("title", ""))]
				else:
					text = "Explore the realm of Vaelora"
	if not _tutorial_active:
		_objective_panel.visible = true
	if text != _last_objective:
		_last_objective = text
		_objective_label.text = text


func _play_ui_sound() -> void:
	var audio := get_tree().get_first_node_in_group("audio")
	if audio != null and audio.has_method("play_sfx"):
		audio.call("play_sfx", "chime", -10.0)


# =============================================================================
# UI construction
# =============================================================================

func _build_ui() -> void:
	var root := Control.new()
	root.name = "TutorialRoot"
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	# --- Tutorial prompt (top-center) ----------------------------------------
	_tutorial_panel = PanelContainer.new()
	_tutorial_panel.name = "TutorialPanel"
	_tutorial_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tutorial_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.03, 0.04, 0.06, 0.74), Color(1.0, 0.74, 0.38, 0.45), 10, 14))
	root.add_child(_tutorial_panel)
	_tutorial_panel.anchor_left = 0.5
	_tutorial_panel.anchor_right = 0.5
	_tutorial_panel.anchor_top = 0.0
	_tutorial_panel.anchor_bottom = 0.0
	_tutorial_panel.offset_left = -340.0
	_tutorial_panel.offset_right = 340.0
	_tutorial_panel.offset_top = 24.0
	_tutorial_panel.offset_bottom = 88.0
	_tutorial_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH

	var tutorial_box := VBoxContainer.new()
	tutorial_box.add_theme_constant_override("separation", 3)
	tutorial_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tutorial_panel.add_child(tutorial_box)

	_tutorial_step_label = _make_label("STEP 1 / 5", 11, ACCENT)
	_tutorial_step_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tutorial_box.add_child(_tutorial_step_label)

	_tutorial_label = _make_label("", 19, TEXT_MAIN)
	_tutorial_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_tutorial_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tutorial_box.add_child(_tutorial_label)

	# --- Objective tracker (top-center, below the prompt) --------------------
	_objective_panel = PanelContainer.new()
	_objective_panel.name = "ObjectivePanel"
	_objective_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_objective_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.025, 0.035, 0.05, 0.58), Color(1.0, 1.0, 1.0, 0.12), 8, 10))
	_objective_panel.visible = false
	root.add_child(_objective_panel)
	_objective_panel.anchor_left = 0.5
	_objective_panel.anchor_right = 0.5
	_objective_panel.anchor_top = 0.0
	_objective_panel.anchor_bottom = 0.0
	_objective_panel.offset_left = -380.0
	_objective_panel.offset_right = 380.0
	_objective_panel.offset_top = 18.0
	_objective_panel.offset_bottom = 72.0
	_objective_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH

	var objective_box := VBoxContainer.new()
	objective_box.add_theme_constant_override("separation", 2)
	objective_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_objective_panel.add_child(objective_box)

	var objective_caption := _make_label("OBJECTIVE", 11, ACCENT)
	objective_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	objective_box.add_child(objective_caption)

	_objective_label = _make_label("", 16, TEXT_MAIN)
	_objective_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_objective_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	objective_box.add_child(_objective_label)

	# --- Toast messages (center, upper third) --------------------------------
	_toast_label = _make_label("", 18, Color(1.0, 0.88, 0.56, 1.0))
	_toast_label.name = "ToastLabel"
	_toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast_label.modulate.a = 0.0
	root.add_child(_toast_label)
	_toast_label.anchor_left = 0.5
	_toast_label.anchor_right = 0.5
	_toast_label.anchor_top = 0.0
	_toast_label.anchor_bottom = 0.0
	_toast_label.offset_left = -340.0
	_toast_label.offset_right = 340.0
	_toast_label.offset_top = 110.0
	_toast_label.offset_bottom = 150.0
	_toast_label.grow_horizontal = Control.GROW_DIRECTION_BOTH


func _make_label(text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.65))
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
