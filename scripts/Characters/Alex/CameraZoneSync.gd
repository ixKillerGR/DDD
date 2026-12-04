extends Node
# =============================================================================
# CameraZoneSync
#
# Applies the current zone's camera limits to the Player Camera2D whenever
# GameState changes zones or finishes loading. Zone data comes from
# ZoneDefinition resources, not from this script.
# =============================================================================

@export var default_zone: ZoneDefinition

@onready var _camera: Camera2D = _find_camera()

func _ready() -> void:
	if _camera == null:
		push_error("CameraZoneSync: Could not find a Camera2D under the Player.")
		return

	# Inferring a zone can save immediately. Wait for GameRoot to accept the
	# saved environment before reading or repairing its camera zone.
	if GameState.is_gameplay_session_active():
		_on_session_started(true)
	else:
		GameState.gameplay_session_changed.connect(_on_session_started, CONNECT_ONE_SHOT)

func _on_session_started(active: bool) -> void:
	if not active:
		return
	GameState.zone_changed.connect(_on_zone_changed)

	if not GameState.current_zone_id.is_empty():
		_on_zone_changed(GameState.current_zone_id)
		return

	if GameState.has_saved_player_position():
		var inferred_zone := ZoneRegistry.find_zone_for_position(GameState.player_position)
		if inferred_zone != null:
			GameState.set_current_zone(inferred_zone.zone_id)
			return

	if default_zone != null:
		ZoneRegistry.apply_definition_to_camera(_camera, default_zone)
		GameState.set_current_zone(default_zone.zone_id)

func _on_zone_changed(zone_id: String) -> void:
	if zone_id.is_empty():
		return
	if _camera == null:
		return
	if not ZoneRegistry.apply_to_camera(_camera, zone_id) and GameState.has_saved_player_position():
		var inferred_zone := ZoneRegistry.find_zone_for_position(GameState.player_position)
		if inferred_zone != null:
			ZoneRegistry.apply_definition_to_camera(_camera, inferred_zone)
			GameState.set_current_zone(inferred_zone.zone_id)

## Looks for a Camera2D anywhere under the Player (parent of this node),
## not just a direct child, in case your scene nests it under a pivot or
## similar. Adjust the search root if your hierarchy differs.
func _find_camera() -> Camera2D:
	var root := get_parent()
	if root == null:
		return null
	if root.has_node("Camera2D"):
		return root.get_node("Camera2D") as Camera2D
	# Fallback: search all descendants.
	return _find_camera_recursive(root)

func _find_camera_recursive(node: Node) -> Camera2D:
	for child in node.get_children():
		if child is Camera2D:
			return child
		var found := _find_camera_recursive(child)
		if found != null:
			return found
	return null
