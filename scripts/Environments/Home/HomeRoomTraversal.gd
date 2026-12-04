extends Node2D

## Alex's optional sprite-edge clamp is measured against the original living-room
## image. The other Home zones have their own geometry in different world coordinates.
const LIVING_ROOM := "environment_a"
## New solids and automatic thresholds can occupy formerly empty saved floor.
@export var restored_position_hazards: Array[CollisionShape2D]
@export var safe_living_room_spawn: Marker2D
var _player: PlayerController
var _original_clamp := false


func _ready() -> void:
	_player = get_tree().get_first_node_in_group(&"player") as PlayerController
	if _player == null:
		return
	_original_clamp = _player.clamp_sprite_to_room
	GameState.zone_changed.connect(_on_zone_changed)
	_on_zone_changed(GameState.current_zone_id)
	if GameState.is_gameplay_session_active():
		_check_restored_position(true)
	else:
		GameState.gameplay_session_changed.connect(_check_restored_position, CONNECT_ONE_SHOT)


func _on_zone_changed(zone: String) -> void:
	_player.clamp_sprite_to_room = _original_clamp and (zone.is_empty() or zone == LIVING_ROOM)


func _check_restored_position(active: bool) -> void:
	if not active or not GameState.has_saved_player_position():
		return
	if GameState.current_environment_id != "home" or GameState.current_zone_id != LIVING_ROOM:
		return
	var feet := _player.get_node("CollisionShape2D") as CollisionShape2D
	var footprint := feet.global_transform * feet.shape.get_rect()
	for hazard in restored_position_hazards:
		if footprint.intersects(hazard.global_transform * hazard.shape.get_rect()):
			_player.global_position = safe_living_room_spawn.global_position
			GameState.update_player_position(_player.global_position)
			return


func _exit_tree() -> void:
	if GameState.zone_changed.is_connected(_on_zone_changed):
		GameState.zone_changed.disconnect(_on_zone_changed)
	if GameState.gameplay_session_changed.is_connected(_check_restored_position):
		GameState.gameplay_session_changed.disconnect(_check_restored_position)
	if is_instance_valid(_player):
		_player.clamp_sprite_to_room = _original_clamp

