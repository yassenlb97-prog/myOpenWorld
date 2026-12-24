extends RefCounted
## Small save / settings helper for ASHEN HORIZON.
## The save file lives in user://ashen_horizon_save.json and the settings live
## in user://ashen_horizon_settings.cfg.
## Saves are written to a temporary file first, the previous good save is kept
## as .bak, and read_save() falls back to the backup when the main file is
## missing or damaged.

const SAVE_PATH := "user://ashen_horizon_save.json"
const BACKUP_PATH := "user://ashen_horizon_save.json.bak"
const SETTINGS_PATH := "user://ashen_horizon_settings.cfg"
const SAVE_VERSION := 1
const DEFAULT_SETTINGS := {"mouse_sensitivity": 0.0024, "quality": 0}


static func has_save() -> bool:
	return not read_save().is_empty()


static func read_save() -> Dictionary:
	var data := _read_save_file(SAVE_PATH)
	if data.is_empty():
		data = _read_save_file(BACKUP_PATH)
	return data


static func _read_save_file(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var file := FileAccess.open(path, FileAccess.READ)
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
	var text := JSON.stringify(payload, "\t")
	var tmp_path := SAVE_PATH + ".tmp"
	var file := FileAccess.open(tmp_path, FileAccess.WRITE)
	if file == null:
		push_warning("SaveSystem: cannot write the temp save file, trying the main path.")
		return _write_direct(text)
	file.store_string(text)
	file.close()
	var abs_save := ProjectSettings.globalize_path(SAVE_PATH)
	var abs_tmp := ProjectSettings.globalize_path(tmp_path)
	var abs_backup := ProjectSettings.globalize_path(BACKUP_PATH)
	if FileAccess.file_exists(SAVE_PATH):
		DirAccess.copy_absolute(abs_save, abs_backup)
	var err := DirAccess.rename_absolute(abs_tmp, abs_save)
	if err != OK:
		push_warning("SaveSystem: atomic rename failed, writing the main path directly.")
		return _write_direct(text)
	return true


static func _write_direct(text: String) -> bool:
	var file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if file == null:
		push_warning("SaveSystem: cannot write the save file.")
		return false
	file.store_string(text)
	file.close()
	return true


static func delete_save() -> void:
	for path in [SAVE_PATH, BACKUP_PATH, SAVE_PATH + ".tmp"]:
		if FileAccess.file_exists(String(path)):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(String(path)))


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
