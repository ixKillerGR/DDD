## All artwork beneath this container shares a view-local lighting material.
## Interface siblings retain their own materials. No screen copy or extra viewport.
extends Control

signal interface_light_changed(tint: Color)

const Source := preload("res://scripts/Environments/EnvironmentLightProjection.gd")
const Clock := preload("res://scripts/Global/WorldClock.gd")

var _source: Source
var _profile: EnvironmentLightingProfile
var _view: ShaderMaterial
var _ambient_only := true
var _fallback_step := -1
var _receiver_flags: Dictionary[int, bool] = {}


func bind_lighting(calibration: ShaderMaterial, source: Source,
		profile: EnvironmentLightingProfile) -> void:
	_unbind()
	_profile = profile
	_source = source
	_view = calibration.duplicate() as ShaderMaterial
	material = _view
	for child in find_children("*", "CanvasItem", true, false):
		_bind_artwork(child)
	get_tree().node_added.connect(_bind_artwork)
	get_tree().node_removed.connect(_release_artwork)
	if is_instance_valid(_source):
		_source.projection_changed.connect(_on_projection_changed)
	else:
		push_warning("Perspective lighting source missing. Using the environment profile's clock-calibrated ambient.")
	set_notify_transform(true)
	_update_reference_frame()
	_on_projection_changed(Source.ProjectionChange.GEOMETRY)


func _bind_artwork(child: Node) -> void:
	if child is CanvasItem and is_ancestor_of(child):
		_receiver_flags[child.get_instance_id()] = child.use_parent_material
		child.use_parent_material = true


func _release_artwork(child: Node) -> void:
	var id := child.get_instance_id()
	if _receiver_flags.has(id):
		child.use_parent_material = _receiver_flags[id]
		_receiver_flags.erase(id)


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSFORM_CHANGED and _view != null:
		_update_reference_frame()


func _update_reference_frame() -> void:
	var frame := get_global_transform()
	if is_zero_approx(frame.determinant()):
		return
	var inverse := frame.affine_inverse()
	_view.set_shader_parameter("image_inverse_x", Vector3(inverse.x.x, inverse.y.x, inverse.origin.x))
	_view.set_shader_parameter("image_inverse_y", Vector3(inverse.x.y, inverse.y.y, inverse.origin.y))


func _on_projection_changed(change: Source.ProjectionChange) -> void:
	if not is_instance_valid(_source) or not _source.has_projection_sample():
		_ambient_only = true
		_view.set_shader_parameter("ambient_only", true)
		if not GameState.world_time_changed.is_connected(_on_fallback_time):
			GameState.world_time_changed.connect(_on_fallback_time)
			SettingsManager.visuals_changed.connect(_refresh_fallback)
		_refresh_fallback()
		return
	if _ambient_only or change == Source.ProjectionChange.GEOMETRY:
		_disconnect_fallback()
		_ambient_only = false
		_source.configure_projection(_view)
		_source.copy_projection_light(_view)
		_source.copy_perspective_casters(_view)
		_view.set_shader_parameter("ambient_only", false)
	elif change == Source.ProjectionChange.CASTERS:
		_source.copy_perspective_casters(_view)
		return
	elif change == Source.ProjectionChange.LIGHT:
		_source.copy_projection_light(_view)
	else:
		_source.copy_projection_ambient(_view)
	_publish_interface_light()


func _publish_interface_light() -> void:
	var ambient: Color = _view.get_shader_parameter("ambient_color")
	if not _ambient_only:
		var incident: Color = _view.get_shader_parameter("light_color")
		var intensity: float = _view.get_shader_parameter("light_intensity")
		ambient += incident * intensity * 0.10
	# Keep a floor under the lettering while retaining the room's chromatic shift.
	var tint := Color.WHITE.lerp(ambient.clamp(), 0.64)
	tint.a = 1.0
	interface_light_changed.emit(tint)


func _refresh_fallback() -> void:
	_fallback_step = -1
	_on_fallback_time(GameState.world_time_milliseconds)


func _on_fallback_time(time_ms: int) -> void:
	var step := floori(float(time_ms) / EnvironmentLightingProfile.VISUAL_STEP_MS)
	if step == _fallback_step:
		return
	_fallback_step = step
	var progress := Clock.day_progress(time_ms)
	var ambient := _profile.interior_ambient(Clock.daylight_factor(progress),
			Clock.dawn_factor(progress), Clock.sunset_factor(progress), SettingsManager.pending_settings.brightness)
	_view.set_shader_parameter("ambient_color", ambient)
	_publish_interface_light()


func _disconnect_fallback() -> void:
	if GameState.world_time_changed.is_connected(_on_fallback_time):
		GameState.world_time_changed.disconnect(_on_fallback_time)
		SettingsManager.visuals_changed.disconnect(_refresh_fallback)


func _unbind() -> void:
	if _view == null:
		return
	if is_instance_valid(_source) and _source.projection_changed.is_connected(_on_projection_changed):
		_source.projection_changed.disconnect(_on_projection_changed)
	_disconnect_fallback()
	get_tree().node_added.disconnect(_bind_artwork)
	get_tree().node_removed.disconnect(_release_artwork)
	for id: int in _receiver_flags.keys():
		var item := instance_from_id(id) as CanvasItem
		if item != null:
			_release_artwork(item)
	set_notify_transform(false)
	material = null
	_view = null
	_source = null
	_ambient_only = true


func _exit_tree() -> void:
	_unbind()
