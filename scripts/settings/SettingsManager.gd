# SettingsManager.gd – improved version with AudioManager safety and no double audio init
extends Node

signal pending_changed
signal settings_saved
signal settings_save_failed
signal settings_discarded
signal camera_mode_changed(camera_mode: int)
signal visuals_changed
signal keybinds_changed

const AUDIO_SETTING_MASTER_VOLUME := "master_volume"
const AUDIO_SETTING_SFX_VOLUME := "sfx_volume"
const AUDIO_SETTING_MUSIC_VOLUME := "music_volume"

const MASTER_BUS := "Master"
const SFX_BUS := "SFX"
const MUSIC_BUS := "Music"

var saved_settings: SettingsData = SettingsData.create_default()
var pending_settings: SettingsData = SettingsData.create_default()
var persistence_path := SettingsPersistence.SETTINGS_PATH
var _default_keys: Dictionary = {}


func _ready() -> void:
	for action in SettingsData.PLAYER_ACTIONS:
		if InputMap.has_action(action):
			var keys: Array[int] = []
			for event in InputMap.action_get_events(action):
				if event is InputEventKey and event.physical_keycode != 0:
					keys.append(event.physical_keycode)
			_default_keys[action] = keys
	if OS.is_debug_build():
		for action in SettingsData.DEBUG_ACTIONS:
			if not InputMap.has_action(action):
				InputMap.add_action(action)
			_default_keys[action] = []
	load_settings()
	# Apply both display AND audio settings on startup.
	# AudioManager._ready() runs BEFORE us (autoload order) and can only read
	# defaults at that point. Now that we've loaded the saved values from disk,
	# push them to the audio buses so the player hears their saved volume,
	# not the factory defaults.
	_apply_display_settings()
	_apply_audio_settings()
	_apply_keybinds()


func load_settings() -> void:
	saved_settings = SettingsPersistence.load_settings(persistence_path)
	_repair_bindings(saved_settings)
	pending_settings = saved_settings.duplicate_data()


func get_master_volume() -> float:
	return pending_settings.master_volume


func get_sfx_volume() -> float:
	return pending_settings.sfx_volume


func get_window_mode() -> int:
	return pending_settings.window_mode


# NOTE: This derivation may be ambiguous if multiple fullscreen-like modes exist.
# For a cleaner approach, consider adding a "fullscreen" boolean to SettingsData.
func get_fullscreen() -> bool:
	return pending_settings.window_mode != SettingsData.WindowMode.WINDOWED

func get_music_volume() -> float:
	return pending_settings.music_volume

func set_music_volume(value: float) -> void:
	pending_settings.music_volume = clampf(value, 0.0, 1.0)
	_apply_audio_volume(MUSIC_BUS, value)
	pending_changed.emit()


func get_camera_mode() -> int:
	return pending_settings.camera_mode


func set_master_volume(value: float) -> void:
	pending_settings.master_volume = clampf(value, 0.0, 1.0)
	_apply_audio_volume(MASTER_BUS, value)
	pending_changed.emit()


func set_sfx_volume(value: float) -> void:
	pending_settings.sfx_volume = clampf(value, 0.0, 1.0)
	_apply_audio_volume(SFX_BUS, value)
	pending_changed.emit()


func set_window_mode(window_mode: int) -> void:
	if not SettingsData.is_valid_window_mode(window_mode):
		push_error("SettingsManager: Invalid window mode: " + str(window_mode))
		return

	pending_settings.window_mode = window_mode
	DisplayManager.apply_window_mode(pending_settings.window_mode)
	pending_changed.emit()


func set_fullscreen(value: bool) -> void:
	set_window_mode(SettingsData.window_mode_from_fullscreen(value))


func set_camera_mode(camera_mode: int) -> void:
	if not SettingsData.is_valid_camera_mode(camera_mode):
		push_error("SettingsManager: Invalid camera mode: " + str(camera_mode))
		return

	pending_settings.camera_mode = camera_mode
	_apply_camera_settings()
	pending_changed.emit()


func save_settings() -> bool:
	var data_to_save := pending_settings.duplicate_data()

	if not SettingsPersistence.save_settings(data_to_save, persistence_path):
		settings_save_failed.emit()
		return false

	saved_settings = data_to_save.duplicate_data()
	pending_settings = data_to_save.duplicate_data()
	settings_saved.emit()
	return true


func discard_changes() -> void:
	pending_settings = saved_settings.duplicate_data()
	apply_current_settings()
	settings_discarded.emit()
	pending_changed.emit()


func apply_current_settings() -> void:
	_apply_audio_settings()
	_apply_display_settings()
	_apply_camera_settings()
	_apply_keybinds()
	visuals_changed.emit()


func has_unsaved_changes() -> bool:
	return not pending_settings.equals(saved_settings)


func restore_defaults() -> void:
	pending_settings = SettingsData.create_default()
	_apply_audio_settings()
	_apply_camera_settings()
	_apply_keybinds()
	DisplayManager.apply_presentation_timing(pending_settings)
	visuals_changed.emit()
	pending_changed.emit()


func stage_display(mode: int, resolution: Vector2i) -> void:
	pending_settings.window_mode = mode
	pending_settings.resolution = resolution
	pending_changed.emit()


func set_video_setting(setting: StringName, value: Variant) -> void:
	match setting:
		&"vsync": pending_settings.vsync = value
		&"frame_limit": pending_settings.frame_limit = value
		&"brightness": pending_settings.brightness = clampf(value, 0.0, 1.0)
		&"vignette": pending_settings.vignette = value
		&"film_grain": pending_settings.film_grain = value
		_: return
	if setting in [&"vsync", &"frame_limit"]:
		DisplayManager.apply_presentation_timing(pending_settings)
	else:
		visuals_changed.emit()
	pending_changed.emit()


func configurable_actions() -> Array:
	return _default_keys.keys()


func key_label(physical_key: int) -> String:
	if DisplayServer.get_name() != "headless":
		var reported := DisplayServer.keyboard_get_keycode_from_physical(physical_key)
		if reported != 0:
			return OS.get_keycode_string(reported)
	return OS.get_keycode_string(physical_key)


func binding_keys(action: String, data: SettingsData = null) -> Array:
	if not _default_keys.has(action):
		return []
	if data == null:
		data = pending_settings
	var overrides := data.debug_keybinds if action in SettingsData.DEBUG_ACTIONS else data.keybinds
	return overrides.get(action, _default_keys[action]).duplicate()


func conflicting_action(action: String, key: int) -> String:
	for other: String in _default_keys:
		if other != action and key in binding_keys(other):
			return other
	return ""


func bind_key(action: String, index: int, key: int, replace_conflict := false) -> bool:
	if not _default_keys.has(action) or not SettingsData.is_bindable_key(key):
		return false
	var keys := binding_keys(action)
	if index < 0 or index > keys.size() or (index == keys.size() and not keys.is_empty()):
		return false
	if key in keys:
		return true
	var other := conflicting_action(action, key)
	if not other.is_empty():
		var other_keys := binding_keys(other)
		var displaced: int = keys[index] if index < keys.size() else 0
		if not replace_conflict or (other_keys.size() == 1 and displaced == 0 and other not in SettingsData.DEBUG_ACTIONS):
			return false
		var other_index := other_keys.find(key)
		if other_keys.size() == 1 and other not in SettingsData.DEBUG_ACTIONS:
			other_keys[other_index] = displaced
		else:
			other_keys.remove_at(other_index)
		_store_keys(other, other_keys)
	if keys.is_empty():
		keys.append(key)
	else:
		keys[index] = key
	_store_keys(action, keys)
	_apply_keybinds()
	pending_changed.emit()
	return true


func clear_debug_binding(action: String) -> void:
	if OS.is_debug_build() and action in SettingsData.DEBUG_ACTIONS:
		pending_settings.debug_keybinds.erase(action)
		_apply_keybinds()
		pending_changed.emit()


func _store_keys(action: String, keys: Array) -> void:
	var overrides := pending_settings.debug_keybinds if action in SettingsData.DEBUG_ACTIONS else pending_settings.keybinds
	if keys == _default_keys[action]:
		overrides.erase(action)
	else:
		overrides[action] = keys


func _repair_bindings(data: SettingsData) -> void:
	var taken: Dictionary = {}
	# Recheck after falling back because a restored default can collide
	# with another override. Leave unrelated overrides intact.
	while true:
		taken.clear()
		var conflicting_overrides: Dictionary = {}
		for action in SettingsData.PLAYER_ACTIONS:
			for key in binding_keys(action, data):
				if taken.has(key):
					if data.keybinds.has(action):
						conflicting_overrides[action] = true
					if data.keybinds.has(taken[key]):
						conflicting_overrides[taken[key]] = true
				taken[key] = action
		if conflicting_overrides.is_empty():
			break
		for action in conflicting_overrides:
			data.keybinds.erase(action)
	for action in SettingsData.DEBUG_ACTIONS:
		for key in binding_keys(action, data):
			if taken.has(key):
				data.debug_keybinds.erase(action)
			else:
				taken[key] = true


func _apply_keybinds() -> void:
	for action: String in _default_keys:
		for event in InputMap.action_get_events(action):
			if event is InputEventKey and event.physical_keycode != 0:
				InputMap.action_erase_event(action, event)
		for key in binding_keys(action):
			var event := InputEventKey.new()
			event.physical_keycode = key
			InputMap.action_add_event(action, event)
	keybinds_changed.emit()


# ------------------------------------------------------------------
# Internal helpers
# ------------------------------------------------------------------

func _apply_audio_settings() -> void:
	_apply_audio_volume(MASTER_BUS, pending_settings.master_volume)
	_apply_audio_volume(SFX_BUS, pending_settings.sfx_volume)
	_apply_audio_volume(MUSIC_BUS, pending_settings.music_volume)


func _apply_audio_volume(bus_name: String, linear_value: float) -> void:
	if not is_instance_valid(AudioManager):
		return
	if bus_name == MASTER_BUS and AudioManager.has_method("update_master_volume"):
		AudioManager.update_master_volume(linear_value)
	elif bus_name == SFX_BUS and AudioManager.has_method("update_sfx_volume"):
		AudioManager.update_sfx_volume(linear_value)
	elif bus_name == MUSIC_BUS and AudioManager.has_method("update_music_volume"):
		AudioManager.update_music_volume(linear_value)


func _apply_display_settings() -> void:
	if not pending_settings:
		return
	# Assumes DisplayManager handles display-specific application.
	DisplayManager.apply_display_settings(pending_settings)


## Broadcasts the current camera mode so live cameras (FollowCamera) can switch
## immediately. Emitted for the settings screen's live preview (set_camera_mode)
## and again whenever pending settings are re-applied (discard_changes /
## apply_current_settings), so the running camera and the pending setting can
## never disagree. FollowCamera also reads get_camera_mode() once at startup for
## cameras created before any change is made.
func _apply_camera_settings() -> void:
	camera_mode_changed.emit(pending_settings.camera_mode)
