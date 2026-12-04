extends Resource
class_name ZoneDefinition

@export var zone_id: String = ""
@export var display_name: String = ""
@export var camera_limit_left: int = 0
@export var camera_limit_top: int = 0
@export var camera_limit_right: int = 0
@export var camera_limit_bottom: int = 0

func is_valid_definition() -> bool:
	if zone_id.strip_edges().is_empty():
		push_error("ZoneDefinition: zone_id is empty.")
		return false
	if camera_limit_left >= camera_limit_right:
		push_error("ZoneDefinition '%s': left limit must be less than right limit." % zone_id)
		return false
	if camera_limit_top >= camera_limit_bottom:
		push_error("ZoneDefinition '%s': top limit must be less than bottom limit." % zone_id)
		return false
	return true

func apply_to_camera(camera: Camera2D) -> bool:
	if camera == null:
		push_error("ZoneDefinition '%s': camera is null." % zone_id)
		return false
	if not is_valid_definition():
		return false

	camera.limit_left = camera_limit_left
	camera.limit_top = camera_limit_top
	camera.limit_right = camera_limit_right
	camera.limit_bottom = camera_limit_bottom
	return true

func contains_world_position(world_position: Vector2) -> bool:
	return (
		world_position.x >= float(camera_limit_left)
		and world_position.x <= float(camera_limit_right)
		and world_position.y >= float(camera_limit_top)
		and world_position.y <= float(camera_limit_bottom)
	)
