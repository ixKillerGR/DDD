extends RefCounted
class_name WorldData

const WorldClockRules := preload("res://scripts/Global/WorldClock.gd")

## Persistent world state. World time is profile-owned, absolute fictional
## milliseconds since Day 1 00:00; GameState is its sole runtime driver.
signal changed

var _power_turned_on: bool = false
var _world_time_milliseconds: int = WorldClockRules.DEFAULT_START_TIME_MILLISECONDS

var power_turned_on: bool:
	get:
		return _power_turned_on


var world_time_milliseconds: int:
	get:
		return _world_time_milliseconds


func set_power_turned_on(value: bool) -> bool:
	if _power_turned_on == value:
		return false
	_power_turned_on = value
	changed.emit()
	return true


func set_world_time_milliseconds(value: int) -> bool:
	if value < 0 or _world_time_milliseconds == value:
		return false
	_world_time_milliseconds = value
	changed.emit()
	return true


func to_save_data() -> Dictionary:
	return {
		"power_turned_on": _power_turned_on,
		"world_time_milliseconds": _world_time_milliseconds,
	}


func load_from_data(data: Dictionary) -> void:
	var value: Variant = data.get("power_turned_on", false)
	_power_turned_on = value if value is bool else false
	_world_time_milliseconds = WorldClockRules.coerce_saved_time(
		data.get("world_time_milliseconds", null)
	)


func reset_to_defaults() -> void:
	_power_turned_on = false
	_world_time_milliseconds = WorldClockRules.DEFAULT_START_TIME_MILLISECONDS
