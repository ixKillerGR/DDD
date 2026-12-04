class_name SettingsPersistence
extends RefCounted

const SETTINGS_PATH := "user://settings.ini"
const BACKUP_SUFFIX := ".bak"
const TEMP_SUFFIX := ".tmp"

const SECTION_SETTINGS := "settings"
const SECTION_AUDIO := "audio"
const SECTION_DISPLAY := "display"
const SECTION_CAMERA := "camera"

const KEY_VERSION := "version"
const KEY_MASTER_VOLUME := "master_volume"
const KEY_SFX_VOLUME := "sfx_volume"
const KEY_WINDOW_MODE := "window_mode"
const KEY_FULLSCREEN := "fullscreen"
const KEY_CAMERA_MODE := "camera_mode"
const KEY_MUSIC_VOLUME := "music_volume"


static func load_settings(
	path: String = SETTINGS_PATH
) -> SettingsData:

	var primary: Dictionary = _load_config(path)

	var primary_error: Error = primary["error"]

	if primary_error == ERR_FILE_NOT_FOUND:
		return _load_backup_or_default(
			path,
			"primary missing"
		)

	if primary_error != OK:
		push_error(
			"SettingsPersistence: Failed to load primary settings. Error code: "
			+ str(primary_error)
		)

		return _load_backup_or_default(
			path,
			"primary unreadable"
		)

	var primary_config: ConfigFile = primary["config"]

	var primary_data: SettingsData = _data_from_config(
		primary_config,
		"primary settings"
	)

	if primary_data == null:
		return _load_backup_or_default(
			path,
			"primary schema invalid"
		)

	return primary_data


static func save_settings(
	data: SettingsData,
	path: String = SETTINGS_PATH
) -> bool:

	if data == null:
		push_error(
			"SettingsPersistence: Cannot save null settings data."
		)

		return false

	var can_rotate_primary := false
	for candidate in [path, _backup_path(path)]:
		var existing := _load_config(candidate)
		if existing["error"] == OK:
			var existing_config: ConfigFile = existing["config"]
			var version: Variant = existing_config.get_value(SECTION_SETTINGS, KEY_VERSION, 1)
			if (version is int or version is float) and version > SettingsData.CURRENT_SCHEMA_VERSION:
				return false
			if candidate == path:
				can_rotate_primary = _data_from_config(existing_config, "existing primary") != null

	var temp_path: String = _temp_path(path)
	var backup_path: String = _backup_path(path)

	var config: ConfigFile = _config_from_data(data)

	var save_error: Error = config.save(temp_path)

	if save_error != OK:
		push_error(
			"SettingsPersistence: Failed to write temporary settings file. Error code: "
			+ str(save_error)
		)

		return false

	var verify: Dictionary = _load_config(temp_path)

	if verify["error"] != OK:
		push_error(
			"SettingsPersistence: Temporary settings file failed verification load. Error code: "
			+ str(verify["error"])
		)

		_delete_file(temp_path)

		return false

	var verified_config: ConfigFile = verify["config"]

	var verified_data: SettingsData = _data_from_config(
		verified_config,
		"temporary settings verification"
	)

	if (
		verified_data == null
		or not verified_data.equals(data)
	):
		push_error(
			"SettingsPersistence: Temporary settings file did not round-trip cleanly."
		)

		_delete_file(temp_path)

		return false

	var base_dir: String = path.get_base_dir()
	var file_name: String = path.get_file()
	var temp_file_name: String = temp_path.get_file()
	var backup_file_name: String = backup_path.get_file()

	var dir: DirAccess = DirAccess.open(base_dir)

	if dir == null:
		push_error(
			"SettingsPersistence: Cannot open settings directory: "
			+ base_dir
		)

		_delete_file(temp_path)

		return false

	# A missing or unreadable primary can be the reason we loaded the
	# backup. Keep that recovery copy until a valid primary can replace it.
	if can_rotate_primary:

		var backup_error: Error = dir.rename(
			file_name,
			backup_file_name
		)

		if backup_error != OK:
			push_error(
				"SettingsPersistence: Failed to create settings backup. Error code: "
				+ str(backup_error)
			)

			_delete_file(temp_path)

			return false

	var replace_error: Error = dir.rename(
		temp_file_name,
		file_name
	)

	if replace_error != OK:

		push_error(
			"SettingsPersistence: Failed to replace settings file. Error code: "
			+ str(replace_error)
		)

		if (
			can_rotate_primary
			and not FileAccess.file_exists(path)
			and FileAccess.file_exists(backup_path)
		):
			dir.rename(
				backup_file_name,
				file_name
			)

		_delete_file(temp_path)

		return false

	var final_verify: Dictionary = _load_config(
		path
	)

	if final_verify["error"] != OK:
		push_error(
			"SettingsPersistence: Final settings file failed verification load. Error code: "
			+ str(final_verify["error"])
		)

		return false

	var final_config: ConfigFile = (
		final_verify["config"]
	)

	var final_data: SettingsData = _data_from_config(
		final_config,
		"final settings"
	)

	if (
		final_data == null
		or not final_data.equals(data)
	):
		push_error(
			"SettingsPersistence: Final settings file verification failed."
		)

		return false

	return true


static func _load_backup_or_default(
	path: String,
	reason: String
) -> SettingsData:

	var backup_path: String = _backup_path(path)

	var backup: Dictionary = _load_config(
		backup_path
	)

	if backup["error"] == OK:

		var backup_config: ConfigFile = (
			backup["config"]
		)

		var backup_data: SettingsData = _data_from_config(
			backup_config,
			"backup settings"
		)

		if backup_data != null:
			push_warning(
				"SettingsPersistence: Loaded backup settings because "
				+ reason
				+ "."
			)

			return backup_data

		push_error(
			"SettingsPersistence: Backup settings schema is invalid."
		)

	elif backup["error"] != ERR_FILE_NOT_FOUND:

		push_error(
			"SettingsPersistence: Failed to load backup settings. Error code: "
			+ str(backup["error"])
		)

	return SettingsData.create_default()


static func _load_config(
	path: String
) -> Dictionary:

	var config: ConfigFile = ConfigFile.new()

	var error: Error = config.load(
		path
	)

	return {
		"config": config,
		"error": error
	}


static func _data_from_config(
	config: ConfigFile,
	source_label: String
) -> SettingsData:

	var raw: Dictionary = _read_raw_values(
		config
	)

	var schema_version: int = _schema_version_from_raw(
		raw,
		source_label
	)

	if schema_version == -1:
		return null

	var migrated: Dictionary = _migrate_raw_values(
		raw,
		schema_version
	)

	return _validate_migrated_values(
		migrated,
		source_label
	)


static func _read_raw_values(
	config: ConfigFile
) -> Dictionary:

	var raw: Dictionary = {}

	for section: String in config.get_sections():

		raw[section] = {}

		var section_data: Dictionary = {}

		for key: String in config.get_section_keys(
			section
		):
			section_data[key] = config.get_value(
				section,
				key
			)

		raw[section] = section_data

	return raw


static func _schema_version_from_raw(
	raw: Dictionary,
	source_label: String
) -> int:

	if not raw.has(SECTION_SETTINGS):
		return SettingsData.CURRENT_SCHEMA_VERSION

	var settings_section: Dictionary = (
		raw[SECTION_SETTINGS]
	)

	if not settings_section.has(KEY_VERSION):
		return SettingsData.CURRENT_SCHEMA_VERSION

	var version_value: Variant = (
		settings_section[KEY_VERSION]
	)

	if (
		typeof(version_value) != TYPE_INT
		and typeof(version_value) != TYPE_FLOAT
	):
		push_error(
			"SettingsPersistence: Invalid schema version in "
			+ source_label
			+ "."
		)

		return -1

	var version: int = int(
		version_value
	)

	if (
		version < 1
		or version > SettingsData.CURRENT_SCHEMA_VERSION
	):
		push_error(
			"SettingsPersistence: Unsupported schema version "
			+ str(version)
			+ " in "
			+ source_label
			+ "."
		)

		return -1

	return version


static func _migrate_raw_values(
	raw: Dictionary,
	_schema_version: int
) -> Dictionary:

	var migrated: Dictionary = raw.duplicate(
		true
	)

	if not migrated.has(SECTION_DISPLAY):
		migrated[SECTION_DISPLAY] = {}

	var display_section: Dictionary = (
		migrated[SECTION_DISPLAY]
	)

	if (
		not display_section.has(KEY_WINDOW_MODE)
		and display_section.has(KEY_FULLSCREEN)
		and typeof(
			display_section[KEY_FULLSCREEN]
		) == TYPE_BOOL
	):
		display_section[KEY_WINDOW_MODE] = (
			SettingsData.window_mode_from_fullscreen(
				display_section[KEY_FULLSCREEN]
			)
		)

	return migrated


static func _validate_migrated_values(
	migrated: Dictionary,
	source_label: String
) -> SettingsData:

	var data: SettingsData = (
		SettingsData.create_default()
	)

	var audio_section: Dictionary = {}

	if (
		migrated.has(SECTION_AUDIO)
		and typeof(
			migrated[SECTION_AUDIO]
		) == TYPE_DICTIONARY
	):
		audio_section = migrated[SECTION_AUDIO]

	data.master_volume = _validated_float(
		audio_section,
		KEY_MASTER_VOLUME,
		SettingsData.DEFAULT_MASTER_VOLUME,
		source_label
	)

	data.sfx_volume = _validated_float(
		audio_section,
		KEY_SFX_VOLUME,
		SettingsData.DEFAULT_SFX_VOLUME,
		source_label
	)

	data.music_volume = _validated_float(
		audio_section,
		KEY_MUSIC_VOLUME,
		SettingsData.DEFAULT_MUSIC_VOLUME,
		source_label
	)

	var display_section: Dictionary = {}

	if (
		migrated.has(SECTION_DISPLAY)
		and typeof(
			migrated[SECTION_DISPLAY]
		) == TYPE_DICTIONARY
	):
		display_section = migrated[SECTION_DISPLAY]

	data.window_mode = _validated_window_mode(
		display_section,
		source_label
	)

	var camera_section: Dictionary = {}

	if (
		migrated.has(SECTION_CAMERA)
		and typeof(
			migrated[SECTION_CAMERA]
		) == TYPE_DICTIONARY
	):
		camera_section = migrated[SECTION_CAMERA]

	data.camera_mode = _validated_camera_mode(
		camera_section,
		source_label
	)

	var resolution: Variant = display_section.get("resolution", Vector2i.ZERO)
	if resolution is Vector2i and resolution.x >= 640 and resolution.y >= 360:
		data.resolution = resolution
	var limit: Variant = display_section.get("frame_limit", 0)
	if limit is int and limit in SettingsData.FRAME_LIMITS:
		data.frame_limit = limit
	var vsync: Variant = display_section.get("vsync", true)
	if vsync is bool:
		data.vsync = vsync
	var visuals: Dictionary = migrated.get("visuals", {})
	var brightness: Variant = visuals.get("brightness", SettingsData.DEFAULT_BRIGHTNESS)
	if (brightness is float or brightness is int) and is_finite(float(brightness)):
		data.brightness = clampf(float(brightness), 0.0, 1.0)
	var vignette: Variant = visuals.get("vignette", true)
	var grain: Variant = visuals.get("film_grain", false)
	if vignette is bool:
		data.vignette = vignette
	if grain is bool:
		data.film_grain = grain
	data.keybinds = _read_bindings(migrated.get("keybinds", {}), SettingsData.PLAYER_ACTIONS, false)
	if OS.is_debug_build():
		data.debug_keybinds = _read_bindings(migrated.get("debug_keybinds", {}), SettingsData.DEBUG_ACTIONS, true)
	return data


static func _read_bindings(section: Dictionary, actions: Array, debug: bool) -> Dictionary:
	var result: Dictionary = {}
	for action in actions:
		var keys: Variant = section.get(action)
		if not keys is Array or keys.size() < 1 or keys.size() > (1 if debug else 8):
			continue
		var clean: Array[int] = []
		for key in keys:
			if key is int and SettingsData.is_bindable_key(key) and key not in clean:
				clean.append(key)
		if not clean.is_empty():
			result[action] = clean
	return result


static func _validated_float(
	section: Dictionary,
	key: String,
	default_value: float,
	source_label: String
) -> float:

	if not section.has(key):
		return default_value

	var value: Variant = section[key]

	if (
		typeof(value) != TYPE_INT
		and typeof(value) != TYPE_FLOAT
	):
		push_warning(
			"SettingsPersistence: Invalid numeric value for "
			+ key
			+ " in "
			+ source_label
			+ "; using default."
		)

		return default_value

	return clampf(
		float(value),
		0.0,
		1.0
	)


static func _validated_window_mode(
	section: Dictionary,
	source_label: String
) -> int:

	if not section.has(KEY_WINDOW_MODE):
		return SettingsData.DEFAULT_WINDOW_MODE

	var value: Variant = section[KEY_WINDOW_MODE]

	if (
		typeof(value) != TYPE_INT
		and typeof(value) != TYPE_FLOAT
	):
		push_warning(
			"SettingsPersistence: Invalid window_mode type in "
			+ source_label
			+ "; using default."
		)

		return SettingsData.DEFAULT_WINDOW_MODE

	var window_mode: int = int(
		value
	)

	if not SettingsData.is_valid_window_mode(
		window_mode
	):
		push_warning(
			"SettingsPersistence: Invalid window_mode value in "
			+ source_label
			+ "; using default."
		)

		return SettingsData.DEFAULT_WINDOW_MODE

	return window_mode


## Validates the camera mode exactly like window_mode: a missing key (older
## settings files predating this setting), a wrong type, or an unknown value
## all fall back to the default (SMOOTH) with a warning — never an error that
## could block the rest of the settings from loading.
static func _validated_camera_mode(
	section: Dictionary,
	source_label: String
) -> int:

	if not section.has(KEY_CAMERA_MODE):
		return SettingsData.DEFAULT_CAMERA_MODE

	var value: Variant = section[KEY_CAMERA_MODE]

	if (
		typeof(value) != TYPE_INT
		and typeof(value) != TYPE_FLOAT
	):
		push_warning(
			"SettingsPersistence: Invalid camera_mode type in "
			+ source_label
			+ "; using default."
		)

		return SettingsData.DEFAULT_CAMERA_MODE

	var camera_mode: int = int(
		value
	)

	if not SettingsData.is_valid_camera_mode(
		camera_mode
	):
		push_warning(
			"SettingsPersistence: Invalid camera_mode value in "
			+ source_label
			+ "; using default."
		)

		return SettingsData.DEFAULT_CAMERA_MODE

	return camera_mode


static func _config_from_data(
	data: SettingsData
) -> ConfigFile:

	var config: ConfigFile = ConfigFile.new()

	config.set_value(
		SECTION_SETTINGS,
		KEY_VERSION,
		SettingsData.CURRENT_SCHEMA_VERSION
	)

	config.set_value(
		SECTION_AUDIO,
		KEY_MASTER_VOLUME,
		data.master_volume
	)

	config.set_value(
		SECTION_AUDIO,
		KEY_SFX_VOLUME,
		data.sfx_volume
	)

	config.set_value(
		SECTION_AUDIO,
		KEY_MUSIC_VOLUME,
		data.music_volume
	)

	config.set_value(
		SECTION_DISPLAY,
		KEY_WINDOW_MODE,
		data.window_mode
	)

	config.set_value(
		SECTION_CAMERA,
		KEY_CAMERA_MODE,
		data.camera_mode
	)

	config.set_value(SECTION_DISPLAY, "resolution", data.resolution)
	config.set_value(SECTION_DISPLAY, "vsync", data.vsync)
	config.set_value(SECTION_DISPLAY, "frame_limit", data.frame_limit)
	config.set_value("visuals", "brightness", data.brightness)
	config.set_value("visuals", "vignette", data.vignette)
	config.set_value("visuals", "film_grain", data.film_grain)
	for action in data.keybinds:
		config.set_value("keybinds", action, data.keybinds[action])
	if OS.is_debug_build():
		for action in data.debug_keybinds:
			config.set_value("debug_keybinds", action, data.debug_keybinds[action])
	return config


static func _backup_path(
	path: String
) -> String:
	return path + BACKUP_SUFFIX


static func _temp_path(
	path: String
) -> String:
	return path + TEMP_SUFFIX


static func _delete_file(
	path: String
) -> void:

	if not FileAccess.file_exists(path):
		return

	var dir: DirAccess = DirAccess.open(
		path.get_base_dir()
	)

	if dir:
		dir.remove(
			path.get_file()
		)
