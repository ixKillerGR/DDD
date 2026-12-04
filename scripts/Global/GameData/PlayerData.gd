extends RefCounted
class_name PlayerData

## Persistent identity, saved location and the accumulated gameplay-time
## counter (save v12). This object is owned by GameState; callers should
## mutate through GameState's compatibility API so its signals and save
## timing stay coordinated.
##
## gameplay_time_seconds is the authoritative "how long has this save
## actually been played" value, in seconds. GameState's clock advances it
## only during an active, unpaused gameplay session (never while paused,
## never while the game is closed, never on the Main Menu) and marks the
## coordinated snapshot dirty through the usual `changed` notification, so
## the existing autosave batching owns the disk-write timing.
signal changed

var _position: Vector2 = Vector2.ZERO
var _position_saved: bool = false
var _player_name: String = ""
var _current_zone_id: String = ""
var _current_environment_id: String = ""
var _gameplay_time_seconds: float = 0.0

var position: Vector2:
	get:
		return _position

var position_saved: bool:
	get:
		return _position_saved

var player_name: String:
	get:
		return _player_name

var current_zone_id: String:
	get:
		return _current_zone_id

var current_environment_id: String:
	get:
		return _current_environment_id

## Accumulated gameplay time for this save, in seconds (save v12). Restored
## verbatim from the save, continues from the saved value, and resets to 0.0
## on New Game. Not a wall-clock timestamp: it only advances while the save
## is being actively played.
var gameplay_time_seconds: float:
	get:
		return _gameplay_time_seconds


## Updates an ordinary position property assignment. The caller controls
## whether an unchanged position should newly become a saved location.
func set_position(value: Vector2, mark_saved: bool = true) -> bool:
	var did_change: bool = _position != value
	var saved_flag_changed: bool = mark_saved and not _position_saved
	if not did_change and not saved_flag_changed:
		return false

	_position = value
	if mark_saved:
		_position_saved = true
	changed.emit()
	return true


## Sets position and zone as one persistent location change.
func set_location(value: Vector2, zone_id: String) -> bool:
	var did_change: bool = (
		_position != value
		or not _position_saved
		or _current_zone_id != zone_id
	)
	if not did_change:
		return false

	_position = value
	_position_saved = true
	_current_zone_id = zone_id
	changed.emit()
	return true


## Sets position, zone and environment identity as one persistent location
## snapshot. All three fields are updated before the single changed emission,
## so synchronous listeners never observe a mixed state.
func set_location_in_environment(value: Vector2, zone_id: String, environment_id: String) -> bool:
	var did_change: bool = (
		_position != value
		or not _position_saved
		or _current_zone_id != zone_id
		or _current_environment_id != environment_id
	)
	if not did_change:
		return false

	_position = value
	_position_saved = true
	_current_zone_id = zone_id
	_current_environment_id = environment_id
	changed.emit()
	return true


## Updates the environment identity alone (session start / environment
## selection). GameState.set_active_environment() is the public entry point.
func set_current_environment_id(environment_id: String) -> bool:
	if _current_environment_id == environment_id:
		return false
	_current_environment_id = environment_id
	changed.emit()
	return true


func set_player_name(value: String) -> bool:
	if _player_name == value:
		return false
	_player_name = value
	changed.emit()
	return true


func set_current_zone(zone_id: String) -> bool:
	if _current_zone_id == zone_id:
		return false
	_current_zone_id = zone_id
	changed.emit()
	return true


## Advances the accumulated gameplay time. Driven exclusively by GameState's
## gameplay clock (one physics tick of active, unpaused gameplay at a time);
## each advance notifies listeners through `changed`, which marks the
## coordinated snapshot dirty so the existing autosave batching — not this
## module — decides when a disk write happens.
func add_gameplay_time(seconds: float) -> bool:
	if seconds <= 0.0:
		return false
	_gameplay_time_seconds += seconds
	changed.emit()
	return true


func to_save_data() -> Dictionary:
	return {
		"player_position": {"x": _position.x, "y": _position.y},
		"player_position_saved": _position_saved,
		"player_name": _player_name,
		"current_zone_id": _current_zone_id,
		"current_environment_id": _current_environment_id,
		"gameplay_time_seconds": _gameplay_time_seconds,
	}


func load_from_data(data: Dictionary) -> void:
	var restored_position: Vector2 = Vector2.ZERO
	var restored_position_saved: bool = false
	var position_data: Variant = data.get("player_position", null)

	if position_data is Dictionary:
		var coordinates: Dictionary = position_data
		var x_value: Variant = coordinates.get("x", null)
		var y_value: Variant = coordinates.get("y", null)
		var x_is_number: bool = x_value is int or x_value is float
		var y_is_number: bool = y_value is int or y_value is float
		if x_is_number and y_is_number:
			restored_position = Vector2(float(x_value), float(y_value))
			var saved_value: Variant = data.get("player_position_saved", false)
			restored_position_saved = saved_value if saved_value is bool else false

	var name_value: Variant = data.get("player_name", "")
	var zone_value: Variant = data.get("current_zone_id", "")
	var environment_value: Variant = data.get("current_environment_id", "")
	var gameplay_time_value: Variant = data.get("gameplay_time_seconds", 0.0)

	# Legacy saves (through v11) have no recorded gameplay time — 0.0 is the
	# correct default; historical playtime is never invented.
	var restored_gameplay_time: float = 0.0
	if gameplay_time_value is int or gameplay_time_value is float:
		restored_gameplay_time = maxf(float(gameplay_time_value), 0.0)

	_position = restored_position
	_position_saved = restored_position_saved
	_player_name = name_value if name_value is String else ""
	_current_zone_id = zone_value if zone_value is String else ""
	_current_environment_id = environment_value if environment_value is String else ""
	_gameplay_time_seconds = restored_gameplay_time


func reset_to_defaults() -> void:
	_position = Vector2.ZERO
	_position_saved = false
	_player_name = ""
	_current_zone_id = ""
	_current_environment_id = ""
	_gameplay_time_seconds = 0.0
