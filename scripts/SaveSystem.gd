extends RefCounted
## Small save / settings helper for ASHEN HORIZON.
## The save file lives in user://ashen_horizon_save.json and the settings live
## in user://ashen_horizon_settings.cfg.

const SAVE_PATH := "user://ashen_horizon_save.json"
const SETTINGS_PATH := "user://ashen_horizon_settings.cfg"
const SAVE_VERSION := 1
const DEFAULT_SETTINGS := {"mouse_sensitivity": 0.0024, "quality": 0}


static func has_save() -> bool:
	return not read_save().is_empty()


static func read_save() -> Dictionary:
	if not FileAccess.file_exists(SAVE_PATH):
		return {}
	var file := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if file == null:
		return {}
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if parsed is Dictionary:
		var data := parsed as Dictionary
		if int(data.get("version", 0)) == SAVE_VERSION:
			return data
	return {}


static func write_save(data: Dictionary) -> bool:
	var payload := data.duplicate(true)
	payload["version"] = SAVE_VERSION
	payload["saved_at"] = Time.get_datetime_string_from_system()
	payload["saved_unix"] = Time.get_unix_time_from_system()
	var file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if file == null:
		push_warning("SaveSystem: cannot write the save file.")
		return false
	file.store_string(JSON.stringify(payload, "\t"))
	return true


static func delete_save() -> void:
	if FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))


static func load_settings() -> Dictionary:
	var settings := DEFAULT_SETTINGS.duplicate(true)
	var config := ConfigFile.new()
	if config.load(SETTINGS_PATH) != OK:
		return settings
	settings["mouse_sensitivity"] = clampf(float(config.get_value("controls", "mouse_sensitivity", 0.0024)), 0.0006, 0.006)
	settings["quality"] = clampi(int(config.get_value("graphics", "quality", 0)), 0, 2)
	return settings


static func save_settings(settings: Dictionary) -> void:
	var config := ConfigFile.new()
	config.set_value("controls", "mouse_sensitivity", clampf(float(settings.get("mouse_sensitivity", 0.0024)), 0.0006, 0.006))
	config.set_value("graphics", "quality", clampi(int(settings.get("quality", 0)), 0, 2))
	config.save(SETTINGS_PATH)
