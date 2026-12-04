extends Node

const MIN_VOLUME_DB := -80.0

const VOLUME_BUS_MAP := {
	"master_volume": "Master",
	"sfx_volume": "SFX",
	"music_volume": "Music",
}

var _missing_bus_names := {}


func _ready() -> void:
	verify_required_buses()


func verify_required_buses() -> void:
	_missing_bus_names.clear()

	for bus_name in VOLUME_BUS_MAP.values():
		if AudioServer.get_bus_index(bus_name) == -1:
			_missing_bus_names[bus_name] = true
			push_error(
				"AudioManager: Required audio bus is missing: "
				+ bus_name
			)


func apply_audio_settings(settings: SettingsData) -> void:
	if settings == null:
		push_error("AudioManager: Cannot apply null settings.")
		return

	for setting_name in VOLUME_BUS_MAP.keys():
		var bus_name: String = VOLUME_BUS_MAP[setting_name]
		var bus_id := AudioServer.get_bus_index(bus_name)

		if bus_id == -1:
			if not _missing_bus_names.has(bus_name):
				_missing_bus_names[bus_name] = true
				push_error(
					"AudioManager: Required audio bus is missing: "
					+ bus_name
				)
			continue

		_apply_volume(bus_id, float(settings.get(setting_name)))


func apply_audio_setting(
	settings: SettingsData,
	setting_name: String
) -> void:
	if settings == null:
		push_error("AudioManager: Cannot apply null settings.")
		return

	if not VOLUME_BUS_MAP.has(setting_name):
		push_error(
			"AudioManager: Unknown audio setting: "
			+ setting_name
		)
		return

	var bus_name: String = VOLUME_BUS_MAP[setting_name]
	var bus_id := AudioServer.get_bus_index(bus_name)

	if bus_id == -1:
		push_error(
			"AudioManager: Required audio bus is missing: "
			+ bus_name
		)
		return

	_apply_volume(bus_id, float(settings.get(setting_name)))


func _apply_volume(
	bus_id: int,
	linear_volume: float
) -> void:
	var clamped_volume := clampf(linear_volume, 0.0, 1.0)
	var volume_db := MIN_VOLUME_DB

	if clamped_volume > 0.0:
		volume_db = linear_to_db(clamped_volume)

	AudioServer.set_bus_volume_db(bus_id, volume_db)
