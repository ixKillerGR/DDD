extends RefCounted
class_name ZoneRegistry

const ZONE_RESOURCE_DIR := "res://resources/Zones"

static var _zones_by_id: Dictionary = {}
static var _loaded: bool = false

static func get_zone(zone_id: String) -> ZoneDefinition:
	_ensure_loaded()
	if zone_id.strip_edges().is_empty():
		push_error("ZoneRegistry: requested zone id is empty.")
		return null
	if not _zones_by_id.has(zone_id):
		push_error("ZoneRegistry: unknown zone_id '%s'. Add a ZoneDefinition .tres under %s." % [zone_id, ZONE_RESOURCE_DIR])
		return null
	return _zones_by_id[zone_id] as ZoneDefinition

static func get_all_zones() -> Array[ZoneDefinition]:
	_ensure_loaded()
	var zones: Array[ZoneDefinition] = []
	for zone: Variant in _zones_by_id.values():
		zones.append(zone as ZoneDefinition)
	return zones

static func apply_to_camera(camera: Camera2D, zone_id: String) -> bool:
	var zone := get_zone(zone_id)
	if zone == null:
		return false
	return zone.apply_to_camera(camera)

static func apply_definition_to_camera(camera: Camera2D, zone: ZoneDefinition) -> bool:
	if zone == null:
		push_error("ZoneRegistry: zone definition is null.")
		return false
	return zone.apply_to_camera(camera)

static func find_zone_for_position(world_position: Vector2) -> ZoneDefinition:
	_ensure_loaded()
	for zone: Variant in _zones_by_id.values():
		var definition := zone as ZoneDefinition
		if definition != null and definition.contains_world_position(world_position):
			return definition
	return null

static func reload() -> void:
	_zones_by_id.clear()
	_loaded = false
	_ensure_loaded()

static func _ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true

	_load_zone_dir(ZONE_RESOURCE_DIR)

static func _load_zone_dir(dir_path: String) -> void:
	# ResourceLoader exposes authored filenames even when an export remaps .tres.
	for entry in ResourceLoader.list_directory(dir_path):
		if entry.begins_with("."):
			continue

		var path := dir_path.path_join(entry)
		if entry.ends_with("/"):
			_load_zone_dir(path.trim_suffix("/"))
			continue

		if not entry.ends_with(".tres") and not entry.ends_with(".res"):
			continue

		var resource := load(path)
		var zone := resource as ZoneDefinition
		if zone == null:
			continue
		if not zone.is_valid_definition():
			continue
		if _zones_by_id.has(zone.zone_id):
			push_error("ZoneRegistry: duplicate zone_id '%s' in %s." % [zone.zone_id, path])
			continue

		_zones_by_id[zone.zone_id] = zone
