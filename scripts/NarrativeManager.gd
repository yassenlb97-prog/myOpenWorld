extends Node
## Loads the Vaelora JSON files and tracks the 5-act story: quest states,
## world flags, faction reputation, active main quest, and endings.

const Layout = preload("res://scripts/WorldLayout.gd")
const STORY_PATH := "res://data/story_bible.json"
const CHARACTERS_PATH := "res://data/characters.json"
const FACTIONS_PATH := "res://data/factions.json"
const QUESTS_PATH := "res://data/quests.json"
const ENEMIES_PATH := "res://data/enemies.json"

signal quest_state_changed
signal reputation_changed(faction_id: String, value: int)
signal narrative_ready

var story_bible: Dictionary = {}
var characters: Dictionary = {}
var factions: Dictionary = {}
var quests_data: Dictionary = {}
var enemies_data: Dictionary = {}

var active_main_id: String = ""
var current_act: int = 1
var ending_id: String = ""
var game_completed: bool = false

var _quest_index: Dictionary = {}
var _character_index: Dictionary = {}
var _faction_index: Dictionary = {}
var _faction_order: Array[String] = []
var _main_order: Array[String] = []
var _side_order: Array[String] = []
var _faction_quest_order: Array[String] = []
var _quest_states: Dictionary = {}
var _flags: Dictionary = {}
var _reputation: Dictionary = {}
var _load_errors: Array[String] = []


func _ready() -> void:
	add_to_group("narrative")
	_load_all()
	_init_state()
	print("NarrativeManager: loaded %d main, %d side, %d faction quests, %d endings, %d major characters, %d factions, %d enemies" % [_main_order.size(), _side_order.size(), _faction_quest_order.size(), get_endings().size(), _character_index.size(), _faction_order.size(), _enemy_count()])
	narrative_ready.emit()


# =============================================================================
# Loading
# =============================================================================

func _load_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		_load_errors.append("Missing file: " + path)
		push_error("NarrativeManager: missing file " + path)
		return {}
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		_load_errors.append("Cannot open: " + path)
		return {}
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if not parsed is Dictionary:
		_load_errors.append("Invalid JSON: " + path)
		push_error("NarrativeManager: invalid JSON in " + path)
		return {}
	return parsed as Dictionary


func _load_all() -> void:
	story_bible = _load_json(STORY_PATH)
	characters = _load_json(CHARACTERS_PATH)
	factions = _load_json(FACTIONS_PATH)
	quests_data = _load_json(QUESTS_PATH)
	enemies_data = _load_json(ENEMIES_PATH)

	var majors_value: Variant = characters.get("major_characters", [])
	if majors_value is Array:
		for item in (majors_value as Array):
			if item is Dictionary:
				var character := item as Dictionary
				_character_index[String(character.get("id", ""))] = character

	_faction_order.clear()
	var factions_value: Variant = factions.get("factions", [])
	if factions_value is Array:
		for item in (factions_value as Array):
			if item is Dictionary:
				var faction := item as Dictionary
				var faction_id := String(faction.get("id", ""))
				if faction_id != "":
					_faction_index[faction_id] = faction
					_faction_order.append(faction_id)
					_reputation[faction_id] = 0

	_quest_index.clear()
	_main_order.clear()
	_side_order.clear()
	_faction_quest_order.clear()
	_index_quest_group("main_quests", _main_order)
	_index_quest_group("side_quests", _side_order)
	_index_quest_group("faction_quests", _faction_quest_order)


func _index_quest_group(group_name: String, into: Array[String]) -> void:
	var group_value: Variant = quests_data.get(group_name, [])
	if not group_value is Array:
		return
	for item in (group_value as Array):
		if not item is Dictionary:
			continue
		var quest := item as Dictionary
		var quest_id := String(quest.get("id", ""))
		if quest_id == "":
			continue
		_quest_index[quest_id] = quest
		into.append(quest_id)


func _init_state() -> void:
	_quest_states.clear()
	for quest_id in _quest_index.keys():
		_quest_states[String(quest_id)] = "locked"
	if not _main_order.is_empty():
		_quest_states[_main_order[0]] = "available"
	for quest_id in _side_order:
		var side_quest := get_quest(quest_id)
		_quest_states[quest_id] = "available" if int(side_quest.get("act_required", 1)) <= 1 else "locked"
	for quest_id in _faction_quest_order:
		var faction_quest := get_quest(quest_id)
		_quest_states[quest_id] = "available" if int(faction_quest.get("act_required", 1)) <= 1 else "locked"
	_unlock_for_act(1)


func _unlock_for_act(act: int) -> void:
	current_act = maxi(current_act, act)
	var pool: Array[String] = []
	pool.append_array(_side_order)
	pool.append_array(_faction_quest_order)
	for quest_id in pool:
		if String(_quest_states.get(quest_id, "locked")) != "locked":
			continue
		var quest := get_quest(quest_id)
		if int(quest.get("act_required", 1)) <= current_act:
			_quest_states[quest_id] = "available"


func _enemy_count() -> int:
	var enemies_value: Variant = enemies_data.get("enemies", [])
	if enemies_value is Array:
		return (enemies_value as Array).size()
	return 0


# =============================================================================
# Quest lookups and state
# =============================================================================

func get_quest(quest_id: String) -> Dictionary:
	if _quest_index.has(quest_id):
		return _quest_index[quest_id] as Dictionary
	return {}


func get_quest_state(quest_id: String) -> String:
	return String(_quest_states.get(quest_id, "locked"))


func get_quest_views(quest_ids: Array[String], state_filter: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for quest_id in quest_ids:
		if get_quest_state(quest_id) == state_filter:
			result.append(_quest_view(get_quest(quest_id)))
	return result


func get_active_quests() -> Array[Dictionary]:
	var ids: Array[String] = []
	ids.append_array(_main_order)
	ids.append_array(_side_order)
	ids.append_array(_faction_quest_order)
	return get_quest_views(ids, "active")


func get_completed_quests() -> Array[Dictionary]:
	var ids: Array[String] = []
	ids.append_array(_main_order)
	ids.append_array(_side_order)
	ids.append_array(_faction_quest_order)
	return get_quest_views(ids, "completed")


func get_available_quests() -> Array[Dictionary]:
	var ids: Array[String] = []
	ids.append_array(_main_order)
	ids.append_array(_side_order)
	ids.append_array(_faction_quest_order)
	return get_quest_views(ids, "available")


func _quest_view(quest: Dictionary) -> Dictionary:
	var view := quest.duplicate(true) as Dictionary
	var quest_id := String(quest.get("id", ""))
	view["state"] = get_quest_state(quest_id)
	view["giver_name"] = get_character_name(String(quest.get("giver", "")))
	view["turn_in_name"] = get_character_name(String(quest.get("turn_in", "")))
	view["faction_name"] = get_faction_name(String(quest.get("faction", "")))
	view["act_title"] = get_act_title(int(quest.get("act", 1)))
	return view


func accept_quest(quest_id: String) -> bool:
	var quest := get_quest(quest_id)
	if quest.is_empty() or get_quest_state(quest_id) != "available":
		return false
	_quest_states[quest_id] = "active"
	if String(quest.get("type", "")) == "main":
		active_main_id = quest_id
		_unlock_for_act(int(quest.get("act", current_act)))
	quest_state_changed.emit()
	return true


func complete_quest(quest_id: String, chosen_ending: String = "") -> bool:
	var quest := get_quest(quest_id)
	if quest.is_empty() or get_quest_state(quest_id) != "active":
		return false
	var is_final := bool(quest.get("ending_choice", false))
	if is_final and chosen_ending == "":
		return false
	_quest_states[quest_id] = "completed"
	_flags["completed_" + quest_id] = true

	var faction_id := String(quest.get("faction", ""))
	var reward := int(quest.get("reputation_reward", 0))
	if faction_id != "" and _reputation.has(faction_id) and reward != 0:
		var new_value := clampi(int(_reputation[faction_id]) + reward, -100, 100)
		_reputation[faction_id] = new_value
		reputation_changed.emit(faction_id, new_value)

	if is_final:
		ending_id = chosen_ending
		_flags["ending_" + chosen_ending] = true
		game_completed = true
	else:
		var next_id := String(quest.get("next", ""))
		if next_id != "" and _quest_states.has(next_id):
			_quest_states[next_id] = "available"
			var next_quest := get_quest(next_id)
			_unlock_for_act(int(next_quest.get("act", current_act)))
	if active_main_id == quest_id:
		active_main_id = ""
	quest_state_changed.emit()
	return true


## Available quest this NPC can offer (main first, then side, then faction).
func get_offer_quest(npc_id: String) -> Dictionary:
	for quest_id in _main_order:
		if get_quest_state(quest_id) == "available":
			var main_quest := get_quest(quest_id)
			if String(main_quest.get("giver", "")) == npc_id:
				return main_quest
	for quest_id in _side_order:
		if get_quest_state(quest_id) == "available":
			var side_quest := get_quest(quest_id)
			if String(side_quest.get("giver", "")) == npc_id:
				return side_quest
	for quest_id in _faction_quest_order:
		if get_quest_state(quest_id) == "available":
			var faction_quest := get_quest(quest_id)
			if String(faction_quest.get("giver", "")) == npc_id:
				return faction_quest
	return {}


## Active quest this NPC can accept a turn-in for.
func get_turnin_quest(npc_id: String) -> Dictionary:
	if active_main_id != "":
		var main_quest := get_quest(active_main_id)
		if not main_quest.is_empty() and String(main_quest.get("turn_in", "")) == npc_id:
			return main_quest
	var pool: Array[String] = []
	pool.append_array(_side_order)
	pool.append_array(_faction_quest_order)
	for quest_id in pool:
		if get_quest_state(quest_id) == "active":
			var quest := get_quest(quest_id)
			if String(quest.get("turn_in", "")) == npc_id:
				return quest
	return {}


func has_available_main() -> bool:
	for quest_id in _main_order:
		if get_quest_state(quest_id) == "available":
			return true
	return false


func get_available_main_quest() -> Dictionary:
	for quest_id in _main_order:
		if get_quest_state(quest_id) == "available":
			return get_quest(quest_id)
	return {}


func get_main_progress() -> Dictionary:
	var completed := 0
	for quest_id in _main_order:
		if get_quest_state(quest_id) == "completed":
			completed += 1
	return {"completed": completed, "total": _main_order.size(), "act": current_act, "act_title": get_act_title(current_act)}


func get_marker_info() -> Dictionary:
	# Prefer the active main quest, then the available main quest, then any
	# active side/faction quest. The map draws a beacon at the target NPC.
	if active_main_id != "":
		var main_quest := get_quest(active_main_id)
		return {
			"has_marker": true,
			"quest_id": active_main_id,
			"title": String(main_quest.get("title", "")),
			"npc_id": String(main_quest.get("turn_in", "")),
			"kind": "turn_in",
			"color": Color(1.0, 0.78, 0.36)
		}
	for quest_id in _main_order:
		if get_quest_state(quest_id) == "available":
			var available_main := get_quest(quest_id)
			return {
				"has_marker": true,
				"quest_id": quest_id,
				"title": String(available_main.get("title", "")),
				"npc_id": String(available_main.get("giver", "")),
				"kind": "giver",
				"color": Color(1.0, 0.78, 0.36)
			}
	var pool: Array[String] = []
	pool.append_array(_side_order)
	pool.append_array(_faction_quest_order)
	for quest_id in pool:
		if get_quest_state(quest_id) == "active":
			var quest := get_quest(quest_id)
			return {
				"has_marker": true,
				"quest_id": quest_id,
				"title": String(quest.get("title", "")),
				"npc_id": String(quest.get("turn_in", "")),
				"kind": "turn_in",
				"color": Color(0.55, 0.85, 1.0)
			}
	return {"has_marker": false}


# =============================================================================
# Factions, characters, lore, endings
# =============================================================================

func get_character(character_id: String) -> Dictionary:
	if _character_index.has(character_id):
		return _character_index[character_id] as Dictionary
	return {}


func get_character_name(character_id: String) -> String:
	var character := get_character(character_id)
	if character.is_empty():
		return character_id.capitalize()
	return String(character.get("name", character_id))


func get_faction(faction_id: String) -> Dictionary:
	if _faction_index.has(faction_id):
		return _faction_index[faction_id] as Dictionary
	return {}


func get_faction_name(faction_id: String) -> String:
	var faction := get_faction(faction_id)
	if faction.is_empty():
		return "Unaffiliated"
	return String(faction.get("name", faction_id.capitalize()))


func get_reputation(faction_id: String) -> int:
	return int(_reputation.get(faction_id, 0))


func get_faction_rank(faction_id: String) -> String:
	var value := get_reputation(faction_id)
	if value >= 60:
		return "Revered"
	if value >= 25:
		return "Honored"
	if value >= 0:
		return "Neutral"
	if value > -25:
		return "Wary"
	return "Hostile"


func get_faction_standings() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for faction_id in _faction_order:
		var faction := get_faction(faction_id)
		var value := get_reputation(faction_id)
		result.append({
			"id": faction_id,
			"name": String(faction.get("name", faction_id)),
			"motto": String(faction.get("motto", "")),
			"color": String(faction.get("color", "#ffffff")),
			"reputation": value,
			"rank": get_faction_rank(faction_id),
			"description": String(faction.get("description", "")),
			"goal": String(faction.get("goal", ""))
		})
	return result


func get_act_title(act: int) -> String:
	var acts_value: Variant = story_bible.get("acts", [])
	if acts_value is Array:
		for item in (acts_value as Array):
			if item is Dictionary:
				var entry := item as Dictionary
				if int(entry.get("act", 0)) == act:
					return String(entry.get("title", ""))
	return "The Veilbreak"


func get_act_summary(act: int) -> String:
	var acts_value: Variant = story_bible.get("acts", [])
	if acts_value is Array:
		for item in (acts_value as Array):
			if item is Dictionary:
				var entry := item as Dictionary
				if int(entry.get("act", 0)) == act:
					return String(entry.get("summary", ""))
	return ""


func get_story_lore() -> String:
	return String(story_bible.get("lore", "Vaelora is torn between four powers."))


func get_veilbreak_lore() -> String:
	var veil_value: Variant = story_bible.get("the_veilbreak", {})
	if veil_value is Dictionary:
		var veil := veil_value as Dictionary
		return "%s Cause: %s Aftermath: %s" % [String(veil.get("current_omen", "")), String(veil.get("cause", "")), String(veil.get("aftermath", ""))]
	return ""


func get_endings() -> Array:
	var endings_value: Variant = quests_data.get("endings", [])
	if endings_value is Array:
		return endings_value as Array
	return []


func get_ending(ending_id: String) -> Dictionary:
	for item in get_endings():
		if item is Dictionary:
			var ending := item as Dictionary
			if String(ending.get("id", "")) == ending_id:
				return ending
	return {}


func get_flag(flag_name: String) -> bool:
	return bool(_flags.get(flag_name, false))


func set_flag(flag_name: String, value: bool = true) -> void:
	_flags[flag_name] = value


# =============================================================================
# Save / load support
# =============================================================================

func reset_progress() -> void:
	active_main_id = ""
	current_act = 1
	ending_id = ""
	game_completed = false
	_flags.clear()
	for faction_id in _reputation.keys():
		_reputation[faction_id] = 0
	_init_state()
	quest_state_changed.emit()


func get_save_data() -> Dictionary:
	return {
		"quest_states": _quest_states.duplicate(true),
		"flags": _flags.duplicate(true),
		"reputation": _reputation.duplicate(true),
		"active_main_id": active_main_id,
		"current_act": current_act,
		"ending_id": ending_id,
		"game_completed": game_completed
	}


func apply_save_data(data: Dictionary) -> void:
	var quest_states_value: Variant = data.get("quest_states", null)
	if quest_states_value is Dictionary:
		var saved_states := quest_states_value as Dictionary
		for quest_id in _quest_states.keys():
			if saved_states.has(quest_id):
				_quest_states[quest_id] = String(saved_states[quest_id])
	var flags_value: Variant = data.get("flags", null)
	if flags_value is Dictionary:
		_flags = (flags_value as Dictionary).duplicate(true)
	var reputation_value: Variant = data.get("reputation", null)
	if reputation_value is Dictionary:
		var saved_reputation := reputation_value as Dictionary
		for faction_id in _reputation.keys():
			if saved_reputation.has(faction_id):
				_reputation[faction_id] = clampi(int(saved_reputation[faction_id]), -100, 100)
	active_main_id = String(data.get("active_main_id", ""))
	current_act = maxi(int(data.get("current_act", 1)), 1)
	ending_id = String(data.get("ending_id", ""))
	game_completed = bool(data.get("game_completed", false))
	quest_state_changed.emit()


func get_summary() -> Dictionary:
	return {
		"main": _main_order.size(),
		"side": _side_order.size(),
		"faction": _faction_quest_order.size(),
		"endings": get_endings().size(),
		"total_quests": _main_order.size() + _side_order.size() + _faction_quest_order.size(),
		"major_characters": _character_index.size(),
		"factions": _faction_order.size(),
		"enemies": _enemy_count(),
		"load_errors": _load_errors.size()
	}
