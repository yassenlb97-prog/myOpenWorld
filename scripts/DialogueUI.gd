extends CanvasLayer
## Talk to nearby NPCs with E. Branching dialogue choices use keys 1 / 2 / 3
## (and 1-4 when choosing one of the four story endings). Esc closes the panel.
## Accepts quests from givers and completes them at the turn-in character.

const TEXT_MAIN := Color(0.96, 0.97, 1.0, 0.97)
const TEXT_DIM := Color(0.80, 0.86, 0.92, 0.80)
const ACCENT := Color(1.0, 0.80, 0.42, 1.0)
const PANEL_BG := Color(0.035, 0.048, 0.065, 0.93)
const PANEL_BORDER := Color(1.0, 0.82, 0.52, 0.30)

var is_dialogue_open: bool = false

var _narrative: Node = null
var _npc_manager: Node = null
var _player: Node = null
var _panel_root: Control = null
var _panel: PanelContainer = null
var _name_label: Label = null
var _role_label: Label = null
var _body_label: Label = null
var _hint_label: Label = null
var _choice_buttons: Array[Button] = []
var _choice_actions: Array = []
var _npc: Node3D = null
var _current_quest: Dictionary = {}


func _ready() -> void:
	layer = 20
	add_to_group("dialogue_ui")
	_resolve_references()
	_build_ui()


func _resolve_references() -> void:
	if _narrative == null or not is_instance_valid(_narrative):
		_narrative = get_tree().get_first_node_in_group("narrative")
	if _npc_manager == null or not is_instance_valid(_npc_manager):
		_npc_manager = get_tree().get_first_node_in_group("npc_manager")
	if _player == null or not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player")


func is_open_ui() -> bool:
	return is_dialogue_open


func _build_ui() -> void:
	_panel_root = Control.new()
	_panel_root.name = "DialogueRoot"
	_panel_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_panel_root)
	_panel_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	# Proximity prompt above the stamina bar.
	_hint_label = Label.new()
	_hint_label.name = "TalkPrompt"
	_hint_label.text = ""
	_hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hint_label.add_theme_font_size_override("font_size", 16)
	_hint_label.add_theme_color_override("font_color", ACCENT)
	_hint_label.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.85))
	_hint_label.add_theme_constant_override("outline_size", 6)
	_panel_root.add_child(_hint_label)
	_hint_label.anchor_left = 0.5
	_hint_label.anchor_right = 0.5
	_hint_label.anchor_top = 1.0
	_hint_label.anchor_bottom = 1.0
	_hint_label.offset_left = -260.0
	_hint_label.offset_right = 260.0
	_hint_label.offset_top = -114.0
	_hint_label.offset_bottom = -88.0
	_hint_label.visible = false

	_panel = PanelContainer.new()
	_panel.name = "DialoguePanel"
	_panel.add_theme_stylebox_override("panel", _panel_style(PANEL_BG, PANEL_BORDER, 12, 18))
	_panel_root.add_child(_panel)
	_panel.anchor_left = 0.5
	_panel.anchor_right = 0.5
	_panel.anchor_top = 1.0
	_panel.anchor_bottom = 1.0
	_panel.offset_left = -440.0
	_panel.offset_right = 440.0
	_panel.offset_top = -390.0
	_panel.offset_bottom = -88.0
	_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_panel.visible = false

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 7)
	_panel.add_child(column)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	column.add_child(header)
	_name_label = _make_label("Traveler", 23, ACCENT)
	_name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(_name_label)
	_role_label = _make_label("", 13, TEXT_DIM)
	_role_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_role_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	header.add_child(_role_label)

	var divider := ColorRect.new()
	divider.color = Color(1.0, 0.82, 0.52, 0.20)
	divider.custom_minimum_size = Vector2(0.0, 1.0)
	column.add_child(divider)

	_body_label = Label.new()
	_body_label.name = "DialogueBody"
	_body_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_body_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_body_label.custom_minimum_size = Vector2(0.0, 92.0)
	_body_label.add_theme_font_size_override("font_size", 16)
	_body_label.add_theme_color_override("font_color", TEXT_MAIN)
	_body_label.add_theme_constant_override("line_spacing", 3)
	column.add_child(_body_label)

	var choice_column := VBoxContainer.new()
	choice_column.name = "Choices"
	choice_column.add_theme_constant_override("separation", 5)
	column.add_child(choice_column)
	for i in range(4):
		var button := Button.new()
		button.name = "Choice%d" % (i + 1)
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		button.custom_minimum_size = Vector2(0.0, 32.0)
		button.focus_mode = Control.FOCUS_NONE
		button.mouse_filter = Control.MOUSE_FILTER_STOP
		button.add_theme_font_size_override("font_size", 15)
		button.add_theme_color_override("font_color", Color(0.95, 0.96, 0.99, 0.96))
		button.add_theme_color_override("font_hover_color", Color(1.0, 0.86, 0.52, 1.0))
		button.add_theme_color_override("font_pressed_color", Color(1.0, 0.80, 0.42, 1.0))
		button.add_theme_stylebox_override("normal", _panel_style(Color(0.09, 0.115, 0.15, 0.88), Color(1.0, 1.0, 1.0, 0.10), 7, 8))
		button.add_theme_stylebox_override("hover", _panel_style(Color(0.14, 0.17, 0.22, 0.95), Color(1.0, 0.82, 0.52, 0.55), 7, 8))
		button.add_theme_stylebox_override("pressed", _panel_style(Color(0.20, 0.22, 0.26, 0.98), Color(1.0, 0.82, 0.52, 0.70), 7, 8))
		button.visible = false
		button.pressed.connect(_on_choice_button.bind(i))
		choice_column.add_child(button)
		_choice_buttons.append(button)


func _make_label(text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label


func _panel_style(background: Color, border: Color, corner_radius: int, content_margin: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = background
	style.border_color = border
	style.set_border_width_all(1)
	style.set_corner_radius_all(corner_radius)
	style.content_margin_left = float(content_margin)
	style.content_margin_right = float(content_margin)
	style.content_margin_top = float(content_margin * 0.65)
	style.content_margin_bottom = float(content_margin * 0.65)
	return style


# =============================================================================
# Input and proximity prompt
# =============================================================================

func _unhandled_input(event: InputEvent) -> void:
	if not event is InputEventKey:
		return
	var key := event as InputEventKey
	if not key.pressed or key.echo:
		return
	var code := key.physical_keycode
	if code == 0:
		code = key.keycode
	if is_dialogue_open:
		if code == KEY_1 or key.keycode == KEY_1:
			_choose(0)
			get_viewport().set_input_as_handled()
		elif code == KEY_2 or key.keycode == KEY_2:
			_choose(1)
			get_viewport().set_input_as_handled()
		elif code == KEY_3 or key.keycode == KEY_3:
			_choose(2)
			get_viewport().set_input_as_handled()
		elif code == KEY_4 or key.keycode == KEY_4:
			_choose(3)
			get_viewport().set_input_as_handled()
		elif code == KEY_ESCAPE:
			_close_dialogue()
			get_viewport().set_input_as_handled()
		elif code == KEY_E:
			get_viewport().set_input_as_handled()
		return
	if code == KEY_E or key.keycode == KEY_E:
		if _other_overlay_open():
			return
		_try_talk()


func _other_overlay_open() -> bool:
	for group_name in ["quest_log_ui", "world_map_ui"]:
		var overlay := get_tree().get_first_node_in_group(group_name)
		if overlay != null and overlay.has_method("is_open_ui"):
			if bool(overlay.call("is_open_ui")):
				return true
	return false


func _process(_delta: float) -> void:
	if is_dialogue_open:
		_hint_label.visible = false
		return
	if _other_overlay_open():
		_hint_label.visible = false
		return
	_resolve_references()
	if _npc_manager == null or _player == null:
		_hint_label.visible = false
		return
	var origin: Vector3 = _player.global_position
	var nearby: Variant = _npc_manager.call("get_nearest_interactable", origin, 3.8)
	if nearby is Node3D:
		var npc := nearby as Node3D
		_hint_label.text = "[E]  Talk to %s" % _npc_text(npc, "display_name")
		_hint_label.visible = true
	else:
		_hint_label.visible = false


func _try_talk() -> void:
	_resolve_references()
	if _npc_manager == null or _player == null or _narrative == null:
		return
	var origin: Vector3 = _player.global_position
	var nearby: Variant = _npc_manager.call("get_nearest_interactable", origin, 3.8)
	if nearby is Node3D:
		_open_for(nearby as Node3D)


# =============================================================================
# Dialogue flow
# =============================================================================

func _npc_text(npc: Node3D, property_name: String) -> String:
	if npc == null:
		return ""
	var value: Variant = npc.get(property_name)
	if value == null:
		return ""
	return str(value)


func _set_header(npc: Node3D, fallback_name: String = "Traveler") -> void:
	var person_name := _npc_text(npc, "display_name")
	if person_name == "":
		person_name = fallback_name
	var role_text := _npc_text(npc, "role")
	var faction_id := _npc_text(npc, "faction")
	if faction_id != "" and _narrative != null:
		var faction_name := String(_narrative.call("get_faction_name", faction_id))
		if faction_name != "Unaffiliated":
			role_text = ("%s  ·  %s" % [role_text, faction_name]) if role_text != "" else faction_name
	_name_label.text = person_name
	_role_label.text = role_text


func _set_body(text: String) -> void:
	_body_label.text = text


func _set_choices(choices: Array) -> void:
	_choice_actions.clear()
	for i in range(_choice_buttons.size()):
		var button := _choice_buttons[i]
		if i < choices.size():
			var item: Variant = choices[i]
			if item is Dictionary:
				var entry := item as Dictionary
				var text := String(entry.get("text", "..."))
				button.text = "%d.  %s" % [i + 1, text]
				button.visible = true
				_choice_actions.append(entry.get("action", Callable()))
			else:
				button.visible = false
		else:
			button.visible = false


func _on_choice_button(index: int) -> void:
	_choose(index)


func _choose(index: int) -> void:
	if not is_dialogue_open:
		return
	if index < 0 or index >= _choice_actions.size():
		return
	var action: Variant = _choice_actions[index]
	if typeof(action) == TYPE_CALLABLE:
		var callback: Callable = action
		if callback.is_valid():
			callback.call()


func _open_for(npc: Node3D) -> void:
	_resolve_references()
	if _narrative == null or npc == null:
		return
	_npc = npc
	_is_open_state(true)
	_current_quest = {}
	var npc_id := _npc_text(npc, "npc_id")

	var turnin_value: Variant = _narrative.call("get_turnin_quest", npc_id)
	if turnin_value is Dictionary and not (turnin_value as Dictionary).is_empty():
		_begin_turnin(npc, turnin_value as Dictionary)
		return
	var offer_value: Variant = _narrative.call("get_offer_quest", npc_id)
	if offer_value is Dictionary and not (offer_value as Dictionary).is_empty():
		_begin_offer(npc, offer_value as Dictionary)
		return
	if npc.get("is_major") != null and bool(npc.get("is_major")):
		_show_major_menu(npc)
	else:
		_show_townsfolk_menu(npc)


func _is_open_state(value: bool) -> void:
	is_dialogue_open = value
	_panel.visible = value
	_hint_label.visible = false
	if value:
		_resolve_references()
		if _player != null:
			_player.set("input_locked", true)
	else:
		if _player != null:
			_player.set("input_locked", false)


func _close_dialogue() -> void:
	_is_open_state(false)
	_npc = null
	_current_quest = {}
	_choice_actions.clear()


func _reward_line(quest: Dictionary) -> String:
	var rewards_value: Variant = quest.get("rewards", {})
	var gold := 0
	var xp := 0
	if rewards_value is Dictionary:
		var rewards := rewards_value as Dictionary
		gold = int(rewards.get("gold", 0))
		xp = int(rewards.get("xp", 0))
	var rep := int(quest.get("reputation_reward", 0))
	var faction_id := String(quest.get("faction", ""))
	var reward_text := "Reward: %d gold, %d XP" % [gold, xp]
	if rep != 0 and faction_id != "":
		reward_text += ", +%d %s reputation" % [rep, String(_narrative.call("get_faction_name", faction_id))]
	return reward_text


func _objectives_text(quest: Dictionary) -> String:
	var lines: Array[String] = []
	var objectives_value: Variant = quest.get("objectives", [])
	if objectives_value is Array:
		for objective in (objectives_value as Array):
			lines.append("- " + String(objective))
	return "\n".join(lines)


func _quest_kind_line(quest: Dictionary) -> String:
	var quest_type := String(quest.get("type", "side")).capitalize()
	var act := int(quest.get("act", 1))
	if quest_type == "Main":
		return "Main Quest  ·  Act %d: %s  ·  %s" % [act, String(_narrative.call("get_act_title", act)), String(quest.get("title", ""))]
	return "%s Quest  ·  %s" % [quest_type, String(quest.get("title", ""))]


# --- Turn-in -----------------------------------------------------------------

func _begin_turnin(npc: Node3D, quest: Dictionary) -> void:
	_current_quest = quest
	_set_header(npc)
	var title := String(quest.get("title", "Quest"))
	var is_final := bool(quest.get("ending_choice", false))
	var body := _quest_kind_line(quest) + "\n\n"
	if is_final:
		body += "\"The Hollow Noon is here. The engine is open, and every faction waits to hear your voice. Before the bell rings, you must choose what Vaelora becomes.\""
	else:
		body += '"You made it. I knew you would see it through. Let us settle the matter of "%s"."' % title
	_set_body(body)
	_set_choices([
		{"text": "Complete: %s" % title, "action": _complete_turnin},
		{"text": "What does this mean?", "action": _show_turnin_details},
		{"text": "Not yet. I will return.", "action": _close_dialogue}
	])


func _show_turnin_details() -> void:
	if _current_quest.is_empty():
		return
	var quest := _current_quest
	var body := String(quest.get("summary", "")) + "\n\n" + _objectives_text(quest) + "\nTurn in to: " + String(quest.get("turn_in_name", "")) + "\n" + _reward_line(quest)
	_set_body(body)
	_set_choices([
		{"text": "Complete: %s" % String(quest.get("title", "Quest")), "action": _complete_turnin},
		{"text": "Back", "action": _back_to_turnin},
		{"text": "Not yet. I will return.", "action": _close_dialogue}
	])


func _back_to_turnin() -> void:
	if _npc != null and not _current_quest.is_empty():
		_begin_turnin(_npc, _current_quest)


func _complete_turnin() -> void:
	if _current_quest.is_empty() or _narrative == null:
		return
	var quest := _current_quest
	if bool(quest.get("ending_choice", false)):
		_show_ending_choices(quest)
		return
	var success := bool(_narrative.call("complete_quest", String(quest.get("id", ""))))
	if not success:
		_set_body("The quest could not be completed right now. Check your quest log with J.")
		_set_choices([{"text": "Continue", "action": _close_dialogue}])
		return
	var body := "Quest complete:  %s\n\n%s" % [String(quest.get("title", "Quest")), _reward_line(quest)]
	var next_id := String(quest.get("next", ""))
	if next_id != "":
		var next_quest_value: Variant = _narrative.call("get_quest", next_id)
		if next_quest_value is Dictionary and not (next_quest_value as Dictionary).is_empty():
			var next_quest := next_quest_value as Dictionary
			body += "\nNew main quest available: \"%s\" (Act %d). Speak with %s." % [String(next_quest.get("title", "")), int(next_quest.get("act", 1)), String(_narrative.call("get_character_name", String(next_quest.get("giver", ""))))]
	_set_body(body)
	_set_choices([
		{"text": "Continue", "action": _close_dialogue},
		{"text": "Open Quest Log (J) later", "action": _close_dialogue}
	])


func _show_ending_choices(quest: Dictionary) -> void:
	var endings_value: Variant = _narrative.call("get_endings")
	var choices: Array = []
	if endings_value is Array:
		var endings := endings_value as Array
		for i in range(mini(endings.size(), 4)):
			var item: Variant = endings[i]
			if item is Dictionary:
				var ending := item as Dictionary
				choices.append({
					"text": "%s - %s" % [String(ending.get("title", "Ending")), String(ending.get("summary", ""))],
					"action": _choose_ending.bind(String(ending.get("id", "")))
				})
	_set_body("The Hollow Noon waits. Choose the future of Vaelora:\n\n" + _quest_kind_line(quest))
	_set_choices(choices)


func _choose_ending(ending_id: String) -> void:
	if _current_quest.is_empty() or _narrative == null or ending_id == "":
		return
	var quest := _current_quest
	var success := bool(_narrative.call("complete_quest", String(quest.get("id", "")), ending_id))
	if not success:
		return
	var ending_value: Variant = _narrative.call("get_ending", ending_id)
	var ending: Dictionary = {}
	if ending_value is Dictionary:
		ending = ending_value as Dictionary
	var body := "ENDING:  %s\n\n%s" % [String(ending.get("title", "The Veil's Dawn")), String(ending.get("epilogue", "The Hollow Noon passes, and Vaelora changes forever."))]
	_set_body(body)
	_set_choices([
		{"text": "Return to Vaelora and keep exploring", "action": _close_dialogue},
		{"text": "Read the epilogue again", "action": _show_epilogue_again.bind(ending_id)}
	])


func _show_epilogue_again(ending_id: String) -> void:
	var ending_value: Variant = _narrative.call("get_ending", ending_id)
	var ending: Dictionary = {}
	if ending_value is Dictionary:
		ending = ending_value as Dictionary
	_set_body("ENDING:  %s\n\n%s" % [String(ending.get("title", "")), String(ending.get("epilogue", ""))])
	_set_choices([
		{"text": "Return to Vaelora and keep exploring", "action": _close_dialogue}
	])


# --- Offers -------------------------------------------------------------------

func _begin_offer(npc: Node3D, quest: Dictionary) -> void:
	_current_quest = quest
	_set_header(npc)
	var title := String(quest.get("title", "Quest"))
	var body := "%s\n\n%s\n\n%s" % [_quest_kind_line(quest), String(quest.get("summary", "")), _reward_line(quest)]
	_set_body(body)
	_set_choices([
		{"text": "Accept: %s" % title, "action": _accept_offer},
		{"text": "Tell me more.", "action": _show_offer_details},
		{"text": "Not now.", "action": _close_dialogue}
	])


func _show_offer_details() -> void:
	if _current_quest.is_empty():
		return
	var quest := _current_quest
	var giver_name := String(_narrative.call("get_character_name", String(quest.get("giver", ""))))
	var turn_in_name := String(_narrative.call("get_character_name", String(quest.get("turn_in", ""))))
	var faction_name := String(_narrative.call("get_faction_name", String(quest.get("faction", ""))))
	var body := _quest_kind_line(quest) + "\n\n" + String(quest.get("summary", "")) + "\n\nObjectives:\n" + _objectives_text(quest)
	body += "\n\nGiver: %s\nTurn in to: %s" % [giver_name, turn_in_name]
	if faction_name != "Unaffiliated":
		body += "\nFaction: %s (%s)" % [faction_name, String(_narrative.call("get_faction_rank", String(quest.get("faction", ""))))]
	body += "\n" + _reward_line(quest)
	_set_body(body)
	_set_choices([
		{"text": "Accept: %s" % String(quest.get("title", "Quest")), "action": _accept_offer},
		{"text": "Back", "action": _back_to_offer},
		{"text": "Not now.", "action": _close_dialogue}
	])


func _back_to_offer() -> void:
	if _npc != null and not _current_quest.is_empty():
		_begin_offer(_npc, _current_quest)


func _accept_offer() -> void:
	if _current_quest.is_empty() or _narrative == null:
		return
	var quest := _current_quest
	var success := bool(_narrative.call("accept_quest", String(quest.get("id", ""))))
	if not success:
		return
	var turn_in_name := String(_narrative.call("get_character_name", String(quest.get("turn_in", ""))))
	var body := "Quest accepted:  %s\n\nObjectives:\n%s\n\nTurn in to: %s" % [String(quest.get("title", "Quest")), _objectives_text(quest), turn_in_name]
	body += "\nOpen your quest log with J and the world map with M."
	_set_body(body)
	_set_choices([
		{"text": "I am on my way.", "action": _close_dialogue},
		{"text": "Farewell.", "action": _close_dialogue}
	])


# --- Major character menu -----------------------------------------------------

func _show_major_menu(npc: Node3D) -> void:
	_set_header(npc)
	var greeting := _npc_text(npc, "greeting")
	var description := _npc_text(npc, "description")
	var body := "\"Well met, wayfarer.\""
	if greeting != "":
		body = "\"%s\"" % greeting
	if description != "":
		body += "\n\n" + description
	_set_body(body)
	var faction_id := _npc_text(npc, "faction")
	var faction_choice := "Ask about your faction."
	if faction_id == "":
		faction_choice = "Ask about your work."
	elif _narrative != null:
		faction_choice = "Ask about the %s." % String(_narrative.call("get_faction_name", faction_id))
	_set_choices([
		{"text": "Ask about the Veilbreak.", "action": _show_lore},
		{"text": faction_choice, "action": _show_faction},
		{"text": "Farewell.", "action": _close_dialogue}
	])


func _show_lore() -> void:
	if _narrative == null:
		return
	var body := String(_narrative.call("get_story_lore")) + "\n\n" + String(_narrative.call("get_veilbreak_lore"))
	_set_body(body)
	_set_choices([
		{"text": "Back", "action": _resume_npc_menu},
		{"text": "Farewell.", "action": _close_dialogue}
	])


func _show_faction() -> void:
	if _narrative == null or _npc == null:
		return
	var faction_id := _npc_text(_npc, "faction")
	if faction_id == "":
		_set_body("%s keeps to no banner. %s" % [_npc_text(_npc, "display_name"), _npc_text(_npc, "description")])
	else:
		var faction_value: Variant = _narrative.call("get_faction", faction_id)
		var faction: Dictionary = {}
		if faction_value is Dictionary:
			faction = faction_value as Dictionary
		var body := "%s - \"%s\"\n\n%s\n\nGoal: %s\nYour standing: %s (%d)" % [
			String(faction.get("name", "")),
			String(faction.get("motto", "")),
			String(faction.get("description", "")),
			String(faction.get("goal", "")),
			String(_narrative.call("get_faction_rank", faction_id)),
			int(_narrative.call("get_reputation", faction_id))
		]
		_set_body(body)
	_set_choices([
		{"text": "Back", "action": _resume_npc_menu},
		{"text": "Farewell.", "action": _close_dialogue}
	])


func _resume_npc_menu() -> void:
	if _npc != null:
		_open_for(_npc)


# --- Townsfolk menu -----------------------------------------------------------

func _show_townsfolk_menu(npc: Node3D) -> void:
	_set_header(npc, "Townsfolk")
	var lines_value: Variant = npc.get("lines")
	var line := "The roads are restless today. Mind yourself out there."
	if lines_value is Array:
		var lines := lines_value as Array
		if not lines.is_empty():
			var index := int(absf(float(hash(_npc_text(npc, "npc_id"))))) % lines.size()
			line = String(lines[index])
	_set_body("\"%s\"" % line)
	_set_choices([
		{"text": "Any news?", "action": _show_rumor},
		{"text": "Who are you?", "action": _show_townsfolk_info},
		{"text": "Farewell.", "action": _close_dialogue}
	])


func _show_rumor() -> void:
	if _narrative == null:
		return
	var act := 1
	var marker_value: Variant = _narrative.call("get_marker_info")
	if marker_value is Dictionary:
		var marker := marker_value as Dictionary
		if bool(marker.get("has_marker", false)):
			var quest_value: Variant = _narrative.call("get_quest", String(marker.get("quest_id", "")))
			if quest_value is Dictionary:
				var quest := quest_value as Dictionary
				act = int(quest.get("act", 1))
	var body := "The road talk is all about you, wayfarer.\n\n" + String(_narrative.call("get_act_summary", act))
	_set_body(body)
	_set_choices([
		{"text": "Back", "action": _resume_npc_menu},
		{"text": "Farewell.", "action": _close_dialogue}
	])


func _show_townsfolk_info() -> void:
	if _npc == null:
		return
	var faction_id := _npc_text(_npc, "faction")
	var faction_text := "no faction"
	if _narrative != null and faction_id != "":
		faction_text = String(_narrative.call("get_faction_name", faction_id))
	var body := "%s is a %s of %s. They follow %s." % [
		_npc_text(_npc, "display_name"),
		_npc_text(_npc, "role"),
		Layout_pad_name(_npc_text(_npc, "settlement_id")),
		faction_text
	]
	_set_body(body)
	_set_choices([
		{"text": "Back", "action": _resume_npc_menu},
		{"text": "Farewell.", "action": _close_dialogue}
	])


func Layout_pad_name(pad_id: String) -> String:
	var pad: Dictionary = preload("res://scripts/WorldLayout.gd").get_pad(pad_id)
	if pad.is_empty():
		return "Vaelora"
	return String(pad.get("name", "Vaelora"))
