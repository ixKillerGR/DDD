# res://scripts/Global/CameraZones.gd
extends Node
class_name CameraZones
# =============================================================================
# CameraZones
#
# Compatibility wrapper for older project code that called
# CameraZones.apply_to_camera(). The actual single source of truth now lives
# in ZoneDefinition .tres resources under res://resources/Zones.
# =============================================================================

static func apply_to_camera(camera: Camera2D, zone_id: String) -> bool:
	return ZoneRegistry.apply_to_camera(camera, zone_id)
