extends CanvasLayer
## Press M to toggle the world map. Shows the island, Mist Lake, roads, the
## five Pinewatch districts (inset), the three outer settlements, the player's
## arrow, and a pulsing beacon for the active / next story quest.

const ACCENT := Color(1.0, 0.80, 0.42, 1.0)
const TEXT_DIM := Color(0.80, 0.86, 0.92, 0.82)
const PANEL_BG := Color(0.028, 0.040, 0.058, 0.95)
const PANEL_BORDER := Color(1.0, 0.82, 0.52, 0.28)

var is_open: bool = false
var _narrative: Node = null
var _npc_manager: Node = null
var _player: Node = null
var _tod: Node = null
var _root: Control = null
var _canvas: MapCanvas = null
var _subtitle_label: Label = null


class MapCanvas extends Control:
	const Layout = preload("res://scripts/WorldLayout.gd")

	var player_pos: Vector2 = Vector2(14.0, 26.0)
	var player_yaw: float = 0.0
	var marker_active: bool = false
	var marker_pos: Vector2 = Vector2.ZERO
	var marker_title: String = ""
	var marker_kind: String = ""
	var marker_color: Color = Color(1.0, 0.78, 0.36)
	var has_player: bool = false
	var pulse: float = 0.0
	var _background: StyleBoxFlat = null
	var _inset_background: StyleBoxFlat = null

	func _init() -> void:
		custom_minimum_size = Vector2(640.0, 600.0)
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		size_flags_vertical = Control.SIZE_EXPAND_FILL
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		_background = StyleBoxFlat.new()
		_background.bg_color = Color(0.035, 0.055, 0.075, 0.96)
		_background.border_color = Color(0.55, 0.70, 0.82, 0.28)
		_background.set_border_width_all(1)
		_background.set_corner_radius_all(12)
		_inset_background = StyleBoxFlat.new()
		_inset_background.bg_color = Color(0.025, 0.036, 0.050, 0.95)
		_inset_background.border_color = Color(1.0, 0.82, 0.52, 0.35)
		_inset_background.set_border_width_all(1)
		_inset_background.set_corner_radius_all(9)

	func _map_rect() -> Rect2:
		var side := minf(size.x - 20.0, size.y - 20.0)
		var origin := Vector2((size.x - side) * 0.5, (size.y - side) * 0.5)
		return Rect2(origin, Vector2(side, side))

	func _to_map(world_xz: Vector2, map_rect: Rect2, pad: float = 10.0) -> Vector2:
		var inner := map_rect.size.x - pad * 2.0
		return Vector2(
			map_rect.position.x + pad + (world_xz.x + Layout.WORLD_HALF) / (Layout.WORLD_HALF * 2.0) * inner,
			map_rect.position.y + pad + (world_xz.y + Layout.WORLD_HALF) / (Layout.WORLD_HALF * 2.0) * inner
		)

	func _meters_to_pixels(meters: float, map_rect: Rect2, pad: float = 10.0) -> float:
		return meters / (Layout.WORLD_HALF * 2.0) * (map_rect.size.x - pad * 2.0)

	func _draw_label(font: Font, text: String, center: Vector2, font_size: int, color: Color, clamp_rect: Rect2 = Rect2()) -> void:
		var text_size := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
		var pos := center - Vector2(text_size.x * 0.5, 0.0)
		if clamp_rect.size.x > 0.0:
			pos.x = clampf(pos.x, clamp_rect.position.x + 4.0, clamp_rect.end.x - text_size.x - 4.0)
		draw_string(font, pos + Vector2(1.0, 1.0), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color(0.0, 0.0, 0.0, 0.85))
		draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)

	func _draw() -> void:
		draw_style_box(_background, Rect2(Vector2.ZERO, size))
		var map_rect := _map_rect()
		var center := map_rect.position + map_rect.size * 0.5
		var half_inner := map_rect.size.x * 0.5 - 10.0
		var font := ThemeDB.fallback_font

		# Sea, island, mountain ring and Mist Lake.
		draw_rect(map_rect, Color(0.045, 0.085, 0.125, 1.0), true)
		draw_circle(center, half_inner * 0.93, Color(0.12, 0.19, 0.13, 1.0))
		draw_circle(center, half_inner * 0.88, Color(0.25, 0.25, 0.25, 1.0))
		draw_circle(center, half_inner * 0.80, Color(0.56, 0.60, 0.65, 1.0))
		draw_circle(center, half_inner * 0.72, Color(0.27, 0.27, 0.26, 1.0))
		draw_circle(center, half_inner * 0.52, Color(0.13, 0.20, 0.12, 1.0))
		# A few soft biome patches.
		draw_circle(_to_map(Vector2(192.0, -122.0), map_rect), half_inner * 0.075, Color(0.36, 0.20, 0.12, 0.55))
		draw_circle(_to_map(Layout.LAKE_CENTER, map_rect), _meters_to_pixels(44.0, map_rect), Color(0.13, 0.36, 0.46, 1.0))
		draw_arc(_to_map(Layout.LAKE_CENTER, map_rect), _meters_to_pixels(44.0, map_rect), 0.0, TAU, 40, Color(0.45, 0.70, 0.80, 0.55), 1.5, true)

		# Dirt roads.
		for road in Layout.ROADS:
			var points: Array = road
			var packed := PackedVector2Array()
			for p in points:
				packed.append(_to_map(p as Vector2, map_rect))
			if packed.size() >= 2:
				draw_polyline(packed, Color(0.68, 0.51, 0.31, 0.9), 2.0, true)

		# Pinewatch Citadel wall and courtyards.
		var city_map := _to_map(Layout.CITY_CENTER, map_rect)
		var city_radius := _meters_to_pixels(Layout.OUTER_WALL_RADIUS, map_rect)
		draw_circle(city_map, city_radius, Color(0.16, 0.15, 0.13, 0.92))
		draw_arc(city_map, city_radius, 0.0, TAU, 40, Color(0.92, 0.80, 0.56, 0.95), 2.0, true)
		var inner_radius := _meters_to_pixels(Layout.CITY_WALL_RADIUS, map_rect)
		draw_arc(city_map, inner_radius, 0.0, TAU, 36, Color(0.62, 0.54, 0.40, 0.75), 1.2, true)
		# City spine lanes.
		draw_line(city_map + Vector2(-city_radius, 0.0), city_map + Vector2(city_radius, 0.0), Color(0.55, 0.44, 0.29, 0.8), 1.4, true)
		draw_line(city_map + Vector2(0.0, -city_radius), city_map + Vector2(0.0, city_radius), Color(0.55, 0.44, 0.29, 0.8), 1.4, true)

		# Settlements and labels.
		for pad in Layout.PADS:
			var pad_center: Vector2 = pad["center"]
			var pos := _to_map(pad_center, map_rect)
			var pad_id := String(pad["id"])
			var label := String(pad["name"])
			if pad_id == "pinewatch":
				_draw_star(pos, 7.5, Color(1.0, 0.84, 0.48, 1.0))
				_draw_label(font, label, pos + Vector2(0.0, -22.0), 14, Color(1.0, 0.88, 0.62, 1.0), map_rect)
				_draw_label(font, "7 districts", pos + Vector2(0.0, 14.0), 11, Color(0.88, 0.86, 0.78, 0.80), map_rect)
			elif pad_id == "mistlake":
				_draw_diamond(pos, 6.0, Color(0.55, 0.82, 0.92, 1.0))
				_draw_label(font, label, pos + Vector2(0.0, 20.0), 13, Color(0.86, 0.94, 1.0, 0.95), map_rect)
			elif pad_id == "cinder":
				_draw_diamond(pos, 6.0, Color(0.95, 0.55, 0.30, 1.0))
				_draw_label(font, label, pos + Vector2(0.0, -18.0), 13, Color(1.0, 0.86, 0.72, 0.95), map_rect)
			else:
				_draw_diamond(pos, 6.0, Color(0.82, 0.86, 0.96, 1.0))
				_draw_label(font, label, pos + Vector2(0.0, -18.0), 13, Color(0.90, 0.93, 1.0, 0.95), map_rect)

		_draw_label(font, "Mist Lake", _to_map(Layout.LAKE_CENTER, map_rect) + Vector2(0.0, _meters_to_pixels(44.0, map_rect) + 15.0), 12, Color(0.66, 0.86, 0.95, 0.88), map_rect)

		# Compass.
		var north_pos := map_rect.position + Vector2(30.0, 32.0)
		draw_line(north_pos + Vector2(0.0, 9.0), north_pos + Vector2(0.0, -11.0), Color(1.0, 0.86, 0.56, 0.9), 2.0, true)
		draw_colored_polygon(PackedVector2Array([north_pos + Vector2(0.0, -15.0), north_pos + Vector2(-5.0, -5.0), north_pos + Vector2(5.0, -5.0)]), Color(1.0, 0.86, 0.56, 0.95))
		_draw_label(font, "N", north_pos + Vector2(0.0, -27.0), 12, Color(1.0, 0.9, 0.66, 0.95))

		# Active quest beacon and the line from the player to it.
		if marker_active:
			var mpos := _to_map(marker_pos, map_rect)
			if has_player:
				var ppos_line := _to_map(player_pos, map_rect)
				draw_line(ppos_line, mpos, Color(marker_color.r, marker_color.g, marker_color.b, 0.28), 1.3, true)
			var ring_radius := 11.0 + 3.0 * (0.5 + 0.5 * sin(pulse * 3.2))
			draw_circle(mpos, ring_radius + 6.0, Color(marker_color.r, marker_color.g, marker_color.b, 0.16))
			draw_arc(mpos, ring_radius, 0.0, TAU, 28, marker_color, 2.4, true)
			draw_circle(mpos, 8.0, marker_color)
			var mark_text := "!" if marker_kind != "turn_in" else "?"
			var mark_size := font.get_string_size(mark_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13)
			draw_string(font, mpos - Vector2(mark_size.x * 0.5, -5.0), mark_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.10, 0.07, 0.03, 1.0))
			var beacon_label := marker_title
			if beacon_label.length() > 30:
				beacon_label = beacon_label.substr(0, 28) + ".."
			var label_y := mpos.y - 26.0
			if label_y < map_rect.position.y + 16.0:
				label_y = mpos.y + 34.0
			_draw_label(font, beacon_label, Vector2(mpos.x, label_y), 11, marker_color, map_rect)

		# Player arrow, oriented by the camera yaw.
		if has_player:
			var ppos := _to_map(player_pos, map_rect)
			var forward := Vector2(-sin(player_yaw), -cos(player_yaw))
			var side := Vector2(-forward.y, forward.x)
			var tip := ppos + forward * 11.0
			var back := ppos - forward * 6.0
			var arrow := PackedVector2Array([tip, back + side * 6.0, back - side * 6.0])
			draw_circle(ppos, 15.0, Color(0.45, 0.85, 1.0, 0.14))
			draw_colored_polygon(arrow, Color(0.72, 0.94, 1.0, 1.0))
			var outline := PackedVector2Array([tip, back + side * 6.0, back - side * 6.0, tip])
			draw_polyline(outline, Color(0.02, 0.06, 0.10, 0.95), 2.0, true)
			_draw_label(font, "You", ppos + Vector2(0.0, 22.0), 11, Color(0.80, 0.95, 1.0, 0.95), map_rect)

		_draw_city_inset(font, map_rect)
		_draw_label(font, "Vaelora", map_rect.position + Vector2(22.0, map_rect.size.y - 30.0), 18, Color(0.92, 0.94, 0.96, 0.64))

	func _draw_city_inset(font: Font, map_rect: Rect2) -> void:
		var inset_size := Vector2(356.0, 262.0)
		var inset := Rect2(map_rect.end - inset_size - Vector2(10.0, 10.0), inset_size)
		draw_style_box(_inset_background, inset)
		draw_string(font, inset.position + Vector2(12.0, 21.0), "PINEWATCH CITADEL DISTRICTS", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(1.0, 0.86, 0.58, 0.95))
		var city_center := inset.position + Vector2(94.0, 142.0)
		var city_radius := 82.0
		draw_circle(city_center, city_radius, Color(0.12, 0.115, 0.10, 0.96))
		draw_arc(city_center, city_radius, 0.0, TAU, 44, Color(0.92, 0.80, 0.56, 0.95), 2.2, true)
		# Lanes and gates.
		draw_line(city_center + Vector2(-city_radius, 0.0), city_center + Vector2(city_radius, 0.0), Color(0.52, 0.42, 0.28, 0.85), 1.5, true)
		draw_line(city_center + Vector2(0.0, -city_radius), city_center + Vector2(0.0, city_radius), Color(0.52, 0.42, 0.28, 0.85), 1.5, true)
		draw_circle(city_center + Vector2(city_radius, 0.0), 3.5, Color(1.0, 0.80, 0.42, 1.0))
		draw_circle(city_center + Vector2(-city_radius, 0.0), 3.5, Color(1.0, 0.80, 0.42, 1.0))
		# Keep square and the four watchtowers.
		draw_rect(Rect2(city_center - Vector2(10.0, 8.0), Vector2(20.0, 16.0)), Color(0.50, 0.47, 0.42, 1.0), true)
		for dx in [-14.0, 14.0]:
			for dz in [-12.0, 12.0]:
				draw_circle(city_center + Vector2(float(dx), float(dz)), 2.6, Color(0.95, 0.82, 0.54, 1.0))
		var scale_px := city_radius / Layout.OUTER_WALL_RADIUS
		for i in range(Layout.CITY_DISTRICTS.size()):
			var district: Dictionary = Layout.CITY_DISTRICTS[i]
			var offset: Vector2 = district["offset"]
			var dot_pos := city_center + offset * scale_px
			draw_circle(dot_pos, 3.4, Color(0.72, 0.90, 1.0, 1.0))
			var entry_y := inset.position.y + 52.0 + float(i) * 28.0
			draw_circle(Vector2(inset.position.x + 188.0, entry_y - 4.0), 3.2, Color(0.72, 0.90, 1.0, 1.0))
			draw_string(font, Vector2(inset.position.x + 198.0, entry_y), String(district["name"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.90, 0.93, 0.97, 0.95))
			if String(district["name"]).length() > 0:
				var line_end_x := inset.position.x + 180.0
				draw_line(dot_pos, Vector2(line_end_x, entry_y - 4.0), Color(0.72, 0.90, 1.0, 0.28), 1.0, true)

	func _draw_diamond(pos: Vector2, radius: float, color: Color) -> void:
		var diamond := PackedVector2Array([
			pos + Vector2(0.0, -radius), pos + Vector2(radius, 0.0),
			pos + Vector2(0.0, radius), pos + Vector2(-radius, 0.0)
		])
		draw_colored_polygon(diamond, color)
		draw_polyline(PackedVector2Array([diamond[0], diamond[1], diamond[2], diamond[3], diamond[0]]), Color(0.02, 0.04, 0.06, 0.9), 1.2, true)

	func _draw_star(pos: Vector2, outer: float, color: Color) -> void:
		var points := PackedVector2Array()
		for i in range(10):
			var angle := -PI * 0.5 + TAU * float(i) / 10.0
			var radius := outer if i % 2 == 0 else outer * 0.46
			points.append(pos + Vector2(cos(angle), sin(angle)) * radius)
		draw_colored_polygon(points, color)
		var outline := PackedVector2Array()
		for p in points:
			outline.append(p)
		outline.append(points[0])
		draw_polyline(outline, Color(0.08, 0.06, 0.03, 0.95), 1.2, true)


func _ready() -> void:
	layer = 18
	add_to_group("world_map_ui")
	_resolve_refs()
	_build_ui()
	_root.visible = false


func _resolve_refs() -> void:
	if _narrative == null or not is_instance_valid(_narrative):
		_narrative = get_tree().get_first_node_in_group("narrative")
	if _npc_manager == null or not is_instance_valid(_npc_manager):
		_npc_manager = get_tree().get_first_node_in_group("npc_manager")
	if _player == null or not is_instance_valid(_player):
		_player = get_tree().get_first_node_in_group("player")
	if _tod == null or not is_instance_valid(_tod):
		_tod = get_tree().get_first_node_in_group("time_of_day")


func is_open_ui() -> bool:
	return is_open


func _build_ui() -> void:
	_root = Control.new()
	_root.name = "WorldMapRoot"
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var dim := ColorRect.new()
	dim.color = Color(0.01, 0.015, 0.025, 0.52)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(dim)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var panel := PanelContainer.new()
	panel.name = "WorldMapPanel"
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override("panel", _panel_style(PANEL_BG, PANEL_BORDER, 14, 18))
	_root.add_child(panel)
	panel.anchor_left = 0.5
	panel.anchor_right = 0.5
	panel.anchor_top = 0.5
	panel.anchor_bottom = 0.5
	panel.offset_left = -390.0
	panel.offset_right = 390.0
	panel.offset_top = -372.0
	panel.offset_bottom = 372.0
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(column)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(header)
	var title := _make_label("WORLD MAP  ·  VAELORA", 23, ACCENT)
	header.add_child(title)
	_subtitle_label = _make_label("", 13, TEXT_DIM)
	_subtitle_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_subtitle_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	header.add_child(_subtitle_label)
	var close_hint := _make_label("M / Esc  Close", 13, TEXT_DIM)
	close_hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	header.add_child(close_hint)

	_canvas = MapCanvas.new()
	_canvas.name = "MapCanvas"
	column.add_child(_canvas)

	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 18)
	footer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(footer)
	footer.add_child(_make_label("(*)  Pinewatch Citadel (7 districts)", 12, Color(1.0, 0.86, 0.58, 0.9)))
	footer.add_child(_make_label("<>  Outer settlements", 12, Color(0.74, 0.86, 0.96, 0.88)))
	footer.add_child(_make_label("^  You", 12, Color(0.72, 0.94, 1.0, 0.95)))
	footer.add_child(_make_label("(@)  Quest beacon (! start / ? turn in)", 12, Color(1.0, 0.80, 0.42, 0.92)))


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
	style.content_margin_top = float(content_margin * 0.75)
	style.content_margin_bottom = float(content_margin * 0.75)
	return style


func _unhandled_input(event: InputEvent) -> void:
	if not event is InputEventKey:
		return
	var key := event as InputEventKey
	if not key.pressed or key.echo:
		return
	var code := key.physical_keycode
	if code == 0:
		code = key.keycode
	if code != KEY_M and key.keycode != KEY_M and code != KEY_ESCAPE:
		return
	if _dialogue_open():
		return
	if is_open:
		close_ui()
		get_viewport().set_input_as_handled()
	elif code == KEY_M or key.keycode == KEY_M:
		var log_ui := get_tree().get_first_node_in_group("quest_log_ui")
		if log_ui != null and log_ui.has_method("close_ui") and bool(log_ui.call("is_open_ui")):
			log_ui.call("close_ui")
		open_ui()
		get_viewport().set_input_as_handled()


func _dialogue_open() -> bool:
	var dialogue := get_tree().get_first_node_in_group("dialogue_ui")
	return dialogue != null and dialogue.has_method("is_open_ui") and bool(dialogue.call("is_open_ui"))


func open_ui() -> void:
	_resolve_refs()
	is_open = true
	_root.visible = true
	_process(0.0)


func close_ui() -> void:
	is_open = false
	if _root != null:
		_root.visible = false


func _process(delta: float) -> void:
	if not is_open or _canvas == null:
		return
	_resolve_refs()
	_canvas.pulse += delta
	_canvas.has_player = false
	if _player != null:
		var position_value: Variant = _player.get("global_position")
		if position_value is Vector3:
			var p3 := position_value as Vector3
			_canvas.player_pos = Vector2(p3.x, p3.z)
			_canvas.has_player = true
		if _player.has_method("get_camera_yaw"):
			_canvas.player_yaw = float(_player.call("get_camera_yaw"))

	_canvas.marker_active = false
	var hour := 12.0
	var act := 1
	var act_title := ""
	if _tod != null:
		var hour_value: Variant = _tod.get("time_hours")
		if typeof(hour_value) == TYPE_FLOAT or typeof(hour_value) == TYPE_INT:
			hour = float(hour_value)
	if _narrative != null:
		var progress_value: Variant = _narrative.call("get_main_progress")
		if progress_value is Dictionary:
			var progress := progress_value as Dictionary
			act = int(progress.get("act", 1))
			act_title = String(progress.get("act_title", ""))
		var marker_value: Variant = _narrative.call("get_marker_info")
		if marker_value is Dictionary:
			var marker := marker_value as Dictionary
			if bool(marker.get("has_marker", false)):
				_canvas.marker_active = true
				_canvas.marker_title = String(marker.get("title", ""))
				_canvas.marker_kind = String(marker.get("kind", "giver"))
				var color_value: Variant = marker.get("color")
				if color_value is Color:
					_canvas.marker_color = color_value as Color
				var npc_id := String(marker.get("npc_id", ""))
				if _npc_manager != null:
					var pos_value: Variant = _npc_manager.call("get_npc_position", npc_id)
					if pos_value is Vector3:
						var npc_pos := pos_value as Vector3
						_canvas.marker_pos = Vector2(npc_pos.x, npc_pos.z)
	if _subtitle_label != null:
		_subtitle_label.text = "Act %d: %s   ·   %02d:%02d" % [act, act_title, int(floor(hour)) % 24, int(floor(fposmod(hour, 1.0) * 60.0))]
	_canvas.queue_redraw()
