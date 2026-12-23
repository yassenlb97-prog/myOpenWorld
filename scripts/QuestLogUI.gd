extends CanvasLayer
## Press J to open the Quest Log. Shows the current act, active and completed
## quests, and the four faction standings. Press J or Esc to close.

const ACCENT := Color(1.0, 0.80, 0.42, 1.0)
const TEXT_MAIN := Color(0.95, 0.97, 1.0, 0.95)
const TEXT_DIM := Color(0.78, 0.84, 0.92, 0.78)
const PANEL_BG := Color(0.028, 0.040, 0.058, 0.95)
const PANEL_BORDER := Color(1.0, 0.82, 0.52, 0.28)

var is_open: bool = false
var _narrative: Node = null
var _root: Control = null
var _header_label: Label = null
var _act_label: Label = null
var _active_list: VBoxContainer = null
var _completed_list: VBoxContainer = null
var _faction_list: VBoxContainer = null
var _signals_connected: bool = false


func _ready() -> void:
	layer = 18
	add_to_group("quest_log_ui")
	_resolve_narrative()
	_build_ui()
	_root.visible = false


func _resolve_narrative() -> void:
	if _narrative == null or not is_instance_valid(_narrative):
		_narrative = get_tree().get_first_node_in_group("narrative")
	if _narrative != null and not _signals_connected:
		if _narrative.has_signal("quest_state_changed"):
			_narrative.connect("quest_state_changed", Callable(self, "_on_narrative_changed"))
		if _narrative.has_signal("reputation_changed"):
			_narrative.connect("reputation_changed", Callable(self, "_on_reputation_changed"))
		_signals_connected = true


func is_open_ui() -> bool:
	return is_open


func _build_ui() -> void:
	_root = Control.new()
	_root.name = "QuestLogRoot"
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var dim := ColorRect.new()
	dim.color = Color(0.01, 0.015, 0.025, 0.52)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var panel := PanelContainer.new()
	panel.name = "QuestLogPanel"
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override("panel", _panel_style(PANEL_BG, PANEL_BORDER, 14, 22))
	_root.add_child(panel)
	panel.anchor_left = 0.5
	panel.anchor_right = 0.5
	panel.anchor_top = 0.5
	panel.anchor_bottom = 0.5
	panel.offset_left = -470.0
	panel.offset_right = 470.0
	panel.offset_top = -340.0
	panel.offset_bottom = 340.0
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(column)

	# Header row.
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 14)
	header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(header)
	_header_label = _make_label("QUEST LOG", 26, ACCENT)
	header.add_child(_header_label)
	_act_label = _make_label("", 14, TEXT_DIM)
	_act_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_act_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	header.add_child(_act_label)
	var close_hint := _make_label("J / Esc  Close", 13, TEXT_DIM)
	close_hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	header.add_child(close_hint)

	column.add_child(_divider())

	# Two columns: quests on the left, factions on the right.
	var content := HBoxContainer.new()
	content.add_theme_constant_override("separation", 20)
	content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(content)

	var left_scroll := ScrollContainer.new()
	left_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	left_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left_scroll.custom_minimum_size = Vector2(520.0, 0.0)
	left_scroll.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(left_scroll)

	var left_column := VBoxContainer.new()
	left_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left_column.add_theme_constant_override("separation", 7)
	left_column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left_scroll.add_child(left_column)

	left_column.add_child(_make_label("ACTIVE QUESTS", 15, Color(1.0, 0.90, 0.72, 0.95)))
	_active_list = VBoxContainer.new()
	_active_list.add_theme_constant_override("separation", 8)
	_active_list.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left_column.add_child(_active_list)

	left_column.add_child(_spacer(8))
	left_column.add_child(_divider())
	left_column.add_child(_spacer(4))
	left_column.add_child(_make_label("COMPLETED QUESTS", 15, Color(0.74, 0.86, 0.80, 0.95)))
	_completed_list = VBoxContainer.new()
	_completed_list.add_theme_constant_override("separation", 5)
	_completed_list.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left_column.add_child(_completed_list)

	var right_scroll := ScrollContainer.new()
	right_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	right_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	right_scroll.custom_minimum_size = Vector2(330.0, 0.0)
	right_scroll.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(right_scroll)

	var right_column := VBoxContainer.new()
	right_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right_column.add_theme_constant_override("separation", 8)
	right_column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	right_scroll.add_child(right_column)

	right_column.add_child(_make_label("FACTION STANDINGS", 15, Color(1.0, 0.90, 0.72, 0.95)))
	_faction_list = VBoxContainer.new()
	_faction_list.add_theme_constant_override("separation", 10)
	_faction_list.mouse_filter = Control.MOUSE_FILTER_IGNORE
	right_column.add_child(_faction_list)

	var footer := _make_label("Complete quests for NPCs to earn reputation. Main quests unlock the next act.", 12, Color(0.72, 0.78, 0.86, 0.65))
	footer.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(footer)


func _make_label(text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label


func _divider() -> ColorRect:
	var divider := ColorRect.new()
	divider.color = Color(1.0, 0.82, 0.52, 0.18)
	divider.custom_minimum_size = Vector2(0.0, 1.0)
	divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return divider


func _spacer(height: float) -> Control:
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0.0, height)
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return spacer


func _panel_style(background: Color, border: Color, corner_radius: int, content_margin: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = background
	style.border_color = border
	style.set_border_width_all(1)
	style.set_corner_radius_all(corner_radius)
	style.content_margin_left = float(content_margin)
	style.content_margin_right = float(content_margin)
	style.content_margin_top = float(content_margin * 0.75)
	style.content_margin_bottom = float(content_margin * 0.75)
	return style


func _clear_children(container: Node) -> void:
	for child in container.get_children():
		child.queue_free()


func _wrap_label(text: String, font_size: int, color: Color) -> Label:
	var label := _make_label(text, font_size, color)
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.add_theme_constant_override("line_spacing", 2)
	return label


func _unhandled_input(event: InputEvent) -> void:
	if not event is InputEventKey:
		return
	var key := event as InputEventKey
	if not key.pressed or key.echo:
		return
	var code := key.physical_keycode
	if code == 0:
		code = key.keycode
	if code != KEY_J and key.keycode != KEY_J and code != KEY_ESCAPE:
		return
	if _dialogue_open():
		return
	if is_open:
		close_ui()
		get_viewport().set_input_as_handled()
	elif code == KEY_J or key.keycode == KEY_J:
		var map := get_tree().get_first_node_in_group("world_map_ui")
		if map != null and map.has_method("close_ui") and bool(map.call("is_open_ui")):
			map.call("close_ui")
		open_ui()
		get_viewport().set_input_as_handled()


func _dialogue_open() -> bool:
	var dialogue := get_tree().get_first_node_in_group("dialogue_ui")
	return dialogue != null and dialogue.has_method("is_open_ui") and bool(dialogue.call("is_open_ui"))


func open_ui() -> void:
	_resolve_narrative()
	is_open = true
	_root.visible = true
	_refresh()


func close_ui() -> void:
	is_open = false
	if _root != null:
		_root.visible = false


func _on_narrative_changed() -> void:
	if is_open:
		_refresh()


func _on_reputation_changed(_faction_id: String, _value: int) -> void:
	if is_open:
		_refresh()


func _refresh() -> void:
	if _narrative == null or _active_list == null:
		return
	var progress_value: Variant = _narrative.call("get_main_progress")
	var progress: Dictionary = {}
	if progress_value is Dictionary:
		progress = progress_value as Dictionary
	_act_label.text = "Act %d: %s   ·   Main story %d / %d" % [
		int(progress.get("act", 1)),
		String(progress.get("act_title", "")),
		int(progress.get("completed", 0)),
		int(progress.get("total", 21))
	]

	_clear_children(_active_list)
	_clear_children(_completed_list)
	_clear_children(_faction_list)

	var active_value: Variant = _narrative.call("get_active_quests")
	var active: Array = []
	if active_value is Array:
		active = active_value as Array
	if active.is_empty():
		var marker_value: Variant = _narrative.call("get_marker_info")
		var hint_text := "No active quests. Open the map with M and follow the gold beacon to start a story quest."
		if marker_value is Dictionary:
			var marker := marker_value as Dictionary
			if bool(marker.get("has_marker", false)):
				var kind := "Turn in" if String(marker.get("kind", "")) == "turn_in" else "Speak with"
				var npc_name := String(_narrative.call("get_character_name", String(marker.get("npc_id", ""))))
				hint_text = "No active quests.\nNext: %s %s for \"%s\" (see M)." % [kind, npc_name, String(marker.get("title", ""))]
		_active_list.add_child(_wrap_label(hint_text, 14, TEXT_DIM))
	else:
		for item in active:
			if item is Dictionary:
				_add_active_entry(item as Dictionary)

	var completed_value: Variant = _narrative.call("get_completed_quests")
	var completed: Array = []
	if completed_value is Array:
		completed = completed_value as Array
	if completed.is_empty():
		_completed_list.add_child(_wrap_label("Nothing completed yet. Vaelora is waiting.", 13, Color(0.72, 0.78, 0.86, 0.6)))
	else:
		for item in completed:
			if item is Dictionary:
				var view := item as Dictionary
				var type_mark := "Main" if String(view.get("type", "")) == "main" else String(view.get("type", "side")).capitalize()
				if type_mark == "Main":
					_completed_list.add_child(_wrap_label("Done  ·  [Act %d]  %s" % [int(view.get("act", 1)), String(view.get("title", ""))], 13, Color(0.88, 0.90, 0.86, 0.90)))
				else:
					_completed_list.add_child(_wrap_label("Done  ·  [%s]  %s" % [type_mark, String(view.get("title", ""))], 13, Color(0.76, 0.82, 0.80, 0.82)))

	var factions_value: Variant = _narrative.call("get_faction_standings")
	var standings: Array = []
	if factions_value is Array:
		standings = factions_value as Array
	for item in standings:
		if item is Dictionary:
			_add_faction_entry(item as Dictionary)
	_add_reputation_notes()


func _add_active_entry(view: Dictionary) -> void:
	var title_color := ACCENT if String(view.get("type", "")) == "main" else Color(0.78, 0.90, 1.0, 0.95)
	var title := String(view.get("title", "Quest"))
	var type_mark := "MAIN" if String(view.get("type", "")) == "main" else String(view.get("type", "side")).to_upper()
	_active_list.add_child(_wrap_label("%s  ·  %s" % [type_mark, title], 16, title_color))
	var meta := "Act %d: %s   ·   Turn in to %s" % [int(view.get("act", 1)), String(view.get("act_title", "")), String(view.get("turn_in_name", ""))]
	_active_list.add_child(_wrap_label(meta, 12, TEXT_DIM))
	_active_list.add_child(_wrap_label(String(view.get("summary", "")), 13, TEXT_MAIN))
	var objective_lines: Array[String] = []
	var objectives_value: Variant = view.get("objectives", [])
	if objectives_value is Array:
		for objective in (objectives_value as Array):
			objective_lines.append("  - " + String(objective))
	if not objective_lines.is_empty():
		_active_list.add_child(_wrap_label("Objectives:\n" + "\n".join(objective_lines), 13, Color(0.86, 0.90, 0.94, 0.90)))
	var rewards_value: Variant = view.get("rewards", {})
	var gold := 0
	var xp := 0
	if rewards_value is Dictionary:
		var rewards := rewards_value as Dictionary
		gold = int(rewards.get("gold", 0))
		xp = int(rewards.get("xp", 0))
	var reward_text := "Reward: %d gold, %d XP" % [gold, xp]
	var rep := int(view.get("reputation_reward", 0))
	var faction_name := String(view.get("faction_name", "Unaffiliated"))
	if rep != 0 and faction_name != "Unaffiliated":
		reward_text += ", +%d %s" % [rep, faction_name]
	_active_list.add_child(_wrap_label(reward_text, 12, Color(1.0, 0.84, 0.58, 0.78)))
	_active_list.add_child(_spacer(2))
	_active_list.add_child(_divider())


func _add_faction_entry(standing: Dictionary) -> void:
	var color_hex := String(standing.get("color", "#ffffff"))
	var faction_color := Color.from_string(color_hex, Color(0.85, 0.85, 0.85))
	var title := "%s   ·   %s" % [String(standing.get("name", "")), String(standing.get("rank", "Neutral"))]
	_faction_list.add_child(_wrap_label(title, 15, faction_color))
	var rep := int(standing.get("reputation", 0))
	_faction_list.add_child(_wrap_label("Reputation: %+d   ·   \"%s\"" % [rep, String(standing.get("motto", ""))], 12, TEXT_DIM))
	_faction_list.add_child(_wrap_label(String(standing.get("description", "")), 12, TEXT_MAIN))
	_faction_list.add_child(_wrap_label("Goal: " + String(standing.get("goal", "")), 12, Color(0.82, 0.86, 0.92, 0.75)))
	_faction_list.add_child(_divider())


func _add_reputation_notes() -> void:
	_faction_list.add_child(_wrap_label("Ranks: Hostile < Wary < Neutral < Honored < Revered. Faction quests raise standing; the story ending also depends on your choices.", 12, Color(0.72, 0.78, 0.86, 0.62)))
