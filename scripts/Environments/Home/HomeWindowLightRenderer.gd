## Home-owned window lighting. HomeTimeOfDay supplies the phase-derived state;
## this node never reads or advances world time itself.
##
## It applies one projection shader to the Room sprite and to every standing
## body in `receiver_groups`, and restores their original materials when the
## lighting is cleared or the environment is freed (the player outlives Home).
##
## A character sprite that already owns a material (hit flash, outline, ...) cannot
## take the projection shader. Those sprites are lit by a per-frame tint instead,
## computed here with the same maths, so they still brighten in a beam and darken in
## shadow using a spatially averaged approximation of the per-pixel result.
class_name HomeWindowLightRenderer
extends "res://scripts/Environments/EnvironmentLightProjection.gd"

const SURFACE_ROOM: int = 0
const SURFACE_STANDING: int = 1
const MAX_PANES: int = 8
const MAX_WINDOWS: int = 4
const MAX_CASTERS: int = 4
const MAX_STATIC_CASTERS := 8
## Optional Marker2D child of a character that marks exactly where it stands.
const FEET_MARKER_NAME: NodePath = ^"LightFeet"

## Mirrors of shader defaults that the renderer does not push as uniforms.
const PENUMBRA_BASE: float = 1.4
const WINDOW_GLOW_RADIUS: float = 20.0
## Tint-fallback sampling: columns (in half widths) and heights (fraction of body).
const TINT_SAMPLE_COLUMNS: Array[float] = [-1.0, 0.0, 1.0]
const TINT_SAMPLE_LEVELS: Array[float] = [0.1, 0.45, 0.8]
const TINT_MAX: float = 1.6

@export var window_mask_texture: Texture2D
@export var lighting_shader: Shader

@export_group("Room geometry")
## Room.png row where the skirting board meets the floor.
@export var floor_line_y: float = 211.0

## Rectangles only merge for diffuse spill; direct light always uses individual panes.
@export_range(0.0, 20.0) var mullion_merge_gap: float = 14.0
## Opaque prop boxes in Room texture pixels. Position = (left, near Y, base height);
## size = (width, footprint depth, height). Author only where a visible prop exists.
@export var static_occluders: Array[AABB] = []

@export_group("Sun and moon angle")
## Ray height gained per floor pixel. Small = long beam reaching into the room.
@export_range(0.2, 2.0) var rise_near_horizon: float = 0.34
## Large = short, steep patch close to the window wall.
@export_range(0.2, 3.0) var rise_at_peak: float = 0.72

@export_group("Beam look")
@export_range(0.0, 5.0) var beam_gain: float = 2.2
@export_range(0.0, 0.5) var beam_bloom: float = 0.025
@export_range(0.0, 1.0) var beam_trail_strength: float = 0.24
@export_range(0.0, 1.0) var dust_strength: float = 0.35
@export_range(0.0, 1.0) var bounce_strength: float = 0.22
@export_range(0.0, 2.0) var window_glow_strength: float = 0.32

@export_group("Room shadows")
@export_range(0.0, 1.0) var contact_shadow_strength: float = 0.4
@export_range(0.0, 1.0) var ambient_depth_falloff: float = 0.22
@export_range(0.0, 1.0) var vignette_strength: float = 0.22
@export_range(0.0, 1.0) var wall_occlusion_strength: float = 0.35

@export_group("Characters")
@export var receiver_groups: Array[StringName] = [&"player", &"home_light_receiver"]
## Body size in Room.png pixels; shapes the shadow that is cast on the floor and
## how light fades up the body.
@export var character_height: float = 46.0
@export var character_half_width: float = 11.0
## Used only when a character has no LightFeet marker and no CollisionShape2D.
@export var fallback_feet_offset: Vector2 = Vector2(0.0, 24.0)
## How strongly the whole sprite (not just its edge) picks up a beam.
@export_range(0.0, 1.0) var character_front_fill: float = 0.9
@export_range(0.0, 2.0) var character_rim_strength: float = 0.25
## Darkest a sprite can get, as a fraction of the room ambient. Lower = deeper shadow.
@export_range(0.0, 1.0) var character_min_ambient: float = 0.2
## Strength of a small fill from the illuminated floor (at most 20% of body light).
@export_range(0.0, 1.0) var character_floor_follow: float = 0.65
## Art pixels over which light fades in as a sprite reaches the edge of a beam.
@export_range(0.0, 8.0) var character_edge_softness: float = 2.5
## Overall strength of beam, bounce and glow light on characters (ambient is untouched).
## 1.0 = the previous, brighter look.
@export_range(0.0, 1.5) var character_light_scale: float = 0.77

var _world_to_tex := Transform2D.IDENTITY
var _texture_frame := Transform2D.IDENTITY
var _roster: Array[Node2D] = []
var _anchors: Dictionary = {}
var _roster_due: float = 0.0
var _caster_data := PackedVector4Array()
var _caster_count := 0
var _player_caster_bits := 0
var _static_rects := PackedVector4Array()
var _static_levels := PackedVector2Array()
var _light_revision := 0
var _room_art: Sprite2D = null
var _profile: EnvironmentLightingProfile = null
var _room_material: ShaderMaterial = null
var _room_original_material: Material = null
var _room_attached: bool = false
var _lighting_state: Dictionary = {}
var _ambient: Color = Color.WHITE
var _panes := PackedVector4Array()
var _windows := PackedVector4Array()
var _pane_count: int = 0
var _window_count: int = 0
## Cached once at initialization. The room alpha excludes the bottom cutout.
var _mask_image: Image = null
var _room_image: Image = null
var _next_casters := PackedVector4Array()
var _static_count := 0
## Shared CPU/GPU ray slopes, computed once per light sample.
var _tint_shear: float = 0.0
var _tint_rise: float = 0.7
## Active body ID to its material, cached visuals and fallback tint.
var _receivers: Dictionary = {}


func initialize(
	room_art: Sprite2D,
	profile: EnvironmentLightingProfile,
	pane_texture_rects: Array[Rect2] = []
) -> bool:
	clear_lighting()
	if not is_instance_valid(room_art) or profile == null or not has_configured_resources():
		push_warning("Home lighting needs Room, profile, mask and shader.")
		return false
	if room_art.texture == null or room_art.use_parent_material or room_art.region_enabled or room_art.hframes != 1 or room_art.vframes != 1:
		push_warning("Home lighting requires a full-texture Room sprite.")
		return false
	var declares_room_inverse := false
	for uniform in lighting_shader.get_shader_uniform_list():
		if uniform.name == &"room_inverse_x" and uniform.type == TYPE_VECTOR3:
			declares_room_inverse = true
			break
	if not declares_room_inverse:
		push_warning("Home lighting shader lacks its canvas room-space interface.")
		return false
	var size := room_art.texture.get_size()
	if size != window_mask_texture.get_size() or floor_line_y <= 0.0 or floor_line_y >= size.y:
		push_warning("Home lighting mask or floor line does not match Room.")
		return false
	if profile.floor_normal_map != null and profile.floor_normal_map.get_size() != size:
		push_warning("Home floor normals must match Room dimensions.")
		return false
	var frame := texture_to_world(room_art)
	if not frame.is_finite() or is_zero_approx(frame.determinant()):
		push_warning("Home lighting cannot invert the Room transform.")
		return false
	if not _build_window_geometry(pane_texture_rects, size) or not _build_static_geometry(size):
		push_warning("Home lighting aperture or occluder geometry is invalid.")
		return false
	_cache_mask_image()
	if _mask_image == null:
		push_warning("Home lighting mask pixels are unavailable.")
		return false
	_room_image = room_art.texture.get_image()
	if _room_image == null or (_room_image.is_compressed() and _room_image.decompress() != OK):
		return false
	for rect in pane_texture_rects:
		for y in range(floori(rect.position.y), ceili(rect.end.y)):
			for x in range(floori(rect.position.x), ceili(rect.end.x)):
				if _room_image.get_pixel(x, y).a >= 0.5 or _mask_image.get_pixel(x, y).r > 0.0:
					push_warning("Home lighting pane overlaps opaque art or the floor-light mask.")
					clear_lighting()
					return false
	_room_art = room_art
	_profile = profile
	_texture_frame = frame
	_world_to_tex = frame.affine_inverse()
	_room_material = _create_material(SURFACE_ROOM)
	_caster_data.resize(MAX_CASTERS)
	_next_casters.resize(MAX_CASTERS)
	_attach_room()
	_roster_due = 0.0
	if is_inside_tree() and not get_tree().node_added.is_connected(_on_tree_change):
		get_tree().node_added.connect(_on_tree_change)
		get_tree().node_removed.connect(_on_tree_removed)
	projection_changed.emit(ProjectionChange.GEOMETRY)
	return true


## Maps full texture pixels (origin at the upper-left edge) to canvas world coordinates.
static func texture_to_world(room: Sprite2D) -> Transform2D:
	var rect := room.get_rect()
	var x := -1.0 if room.flip_h else 1.0
	var y := -1.0 if room.flip_v else 1.0
	var origin := rect.position + Vector2(rect.size.x if room.flip_h else 0.0, rect.size.y if room.flip_v else 0.0)
	return room.global_transform * Transform2D(Vector2(x, 0), Vector2(0, y), origin)


func apply_lighting(
	light_direction: Vector2,
	light_color: Color,
	intensity: float,
	shadow_strength: float,
	elevation: float = 0.5
) -> void:
	if _room_material == null or not is_instance_valid(_room_art):
		return
	if not is_finite(elevation) or not is_finite(intensity) or not is_finite(shadow_strength):
		elevation = 0.0
		intensity = 0.0
		shadow_strength = 0.0
	var normalized_direction: Vector2 = light_direction.normalized()
	if not normalized_direction.is_finite() or normalized_direction.y <= 0.02 or elevation < 0.0:
		intensity = 0.0
		normalized_direction = Vector2.DOWN
	_tint_shear = clampf(normalized_direction.x / maxf(normalized_direction.y, 0.02), -4.0, 4.0)
	_tint_rise = clampf(lerpf(rise_near_horizon, rise_at_peak, clampf(elevation, 0.0, 1.0)) / maxf(normalized_direction.y, 0.02), 0.05, 4.0)
	_light_revision += 1
	_lighting_state = {
		"direction": normalized_direction,
		"color": light_color,
		"intensity": clampf(intensity, 0.0, 1.0),
		"shadow_strength": clampf(shadow_strength, 0.0, 1.0),
		"elevation": clampf(elevation, 0.0, 1.0),
		"ambient": _ambient,
	}
	_attach_room()
	_push_light_state(_room_material)
	for record: Dictionary in _receivers.values():
		_push_light_state(record["material"])
	if _roster_due <= 0.0 and is_inside_tree():
		_refresh_roster()
		_sync_receivers()
	projection_changed.emit(ProjectionChange.LIGHT)


## Colour of the light that reaches surfaces without a direct beam.
func set_ambient(ambient: Color) -> void:
	if _ambient == ambient:
		return
	_ambient = ambient
	_light_revision += 1
	if _room_material != null:
		_room_material.set_shader_parameter("ambient_color", ambient)
	for record: Dictionary in _receivers.values():
		record.material.set_shader_parameter("ambient_color", ambient)
		if not _lighting_state.is_empty():
			_update_items(record)
	if not _lighting_state.is_empty():
		_lighting_state["ambient"] = ambient
	projection_changed.emit(ProjectionChange.AMBIENT)


func clear_lighting() -> void:
	for id: int in _receivers.keys():
		_release_receiver(id)
	if _room_attached and is_instance_valid(_room_art) and _room_art.material == _room_material:
		_room_art.material = _room_original_material
	_room_attached = false
	_room_original_material = null
	_lighting_state.clear()
	_room_art = null
	_room_material = null
	_profile = null
	_mask_image = null
	_room_image = null
	_roster.clear()
	_anchors.clear()
	_caster_count = 0
	_player_caster_bits = 0
	_caster_data = PackedVector4Array()
	_ambient = Color.WHITE
	if is_inside_tree() and get_tree().node_added.is_connected(_on_tree_change):
		get_tree().node_added.disconnect(_on_tree_change)
		get_tree().node_removed.disconnect(_on_tree_removed)
	projection_changed.emit(ProjectionChange.GEOMETRY)


func get_lighting_state() -> Dictionary:
	return _lighting_state.duplicate(true)


func has_configured_resources() -> bool:
	return window_mask_texture != null and lighting_shader != null and lighting_shader.get_mode() == Shader.MODE_CANVAS_ITEM and not lighting_shader.code.is_empty()


func has_valid_resources() -> bool:
	return has_configured_resources() and _room_attached and is_instance_valid(_room_art) and _room_material != null


func _process(delta: float) -> void:
	if _lighting_state.is_empty():
		return
	_roster_due -= delta
	if _roster_due <= 0.0:
		_refresh_roster()
	_sync_receivers()


func _refresh_roster() -> void:
	_roster.clear()
	_anchors.clear()
	for group in receiver_groups:
		for member in get_tree().get_nodes_in_group(group):
			if member is Node2D and not _roster.has(member):
				_roster.append(member)
				_anchors[member.get_instance_id()] = _find_anchor(member)
	# Group membership can also be changed without adding/removing a node.
	_roster_due = 0.25


func _on_tree_change(node: Node) -> void:
	# Unrelated UI/viewport nodes do not invalidate the lighting receiver roster.
	# The periodic refresh still discovers membership changes after insertion.
	if node is Node2D:
		for group in receiver_groups:
			if node.is_in_group(group):
				_roster_due = 0.0
				break
	var ancestor: Node = node
	while ancestor != null:
		if _receivers.has(ancestor.get_instance_id()):
			_receivers[ancestor.get_instance_id()].dirty = true
			_roster_due = 0.0
			break
		ancestor = ancestor.get_parent()


func _on_tree_removed(node: Node) -> void:
	_on_tree_change(node)
	var id := node.get_instance_id()
	if _receivers.has(id):
		_release_receiver(id)
	elif node is CanvasItem:
		for record: Dictionary in _receivers.values():
			if record["items"].has(id):
				_restore_item(record["items"][id], record.material)
				record["items"].erase(id)


func _exit_tree() -> void:
	clear_lighting()


func _attach_room() -> void:
	if _room_attached:
		return
	_room_original_material = _room_art.material
	_room_art.material = _room_material
	_room_attached = true


func _build_window_geometry(rects: Array[Rect2], size: Vector2) -> bool:
	if rects.is_empty() or rects.size() > MAX_PANES:
		return false
	var bounds := Rect2(0, 0, size.x, floor_line_y)
	for i in rects.size():
		var rect := rects[i]
		if not rect.is_finite() or not rect.has_area() or not bounds.encloses(rect):
			return false
		for j in i:
			if rect.intersects(rects[j]):
				return false
	var sorted_rects: Array[Rect2] = rects.duplicate()
	sorted_rects.sort_custom(func(a: Rect2, b: Rect2) -> bool: return a.position.x < b.position.x)

	var merged: Array[Rect2] = []
	for rect in sorted_rects:
		if not merged.is_empty():
			var last: Rect2 = merged[merged.size() - 1]
			var same_row: bool = absf(last.position.y - rect.position.y) < 1.0
			if same_row and absf(last.end.y - rect.end.y) < 1.0 and rect.position.x - last.end.x <= mullion_merge_gap:
				merged[merged.size() - 1] = last.merge(rect)
				continue
		merged.append(rect)

	if sorted_rects.size() > MAX_PANES or merged.size() > MAX_WINDOWS:
		return false
	_pane_count = mini(sorted_rects.size(), MAX_PANES)
	_window_count = mini(merged.size(), MAX_WINDOWS)
	_panes = _to_wall_space(sorted_rects, MAX_PANES)
	_windows = _to_wall_space(merged, MAX_WINDOWS)
	return true


func _build_static_geometry(size: Vector2) -> bool:
	if static_occluders.size() > MAX_STATIC_CASTERS:
		return false
	_static_count = static_occluders.size()
	_static_rects.resize(MAX_STATIC_CASTERS)
	_static_levels.resize(MAX_STATIC_CASTERS)
	for i in _static_count:
		var box := static_occluders[i]
		if not box.is_finite() or not box.has_volume() or box.position.x < 0.0 or box.end.x > size.x:
			return false
		if box.position.y < floor_line_y or box.end.y > size.y or box.position.z < 0.0:
			return false
		_static_rects[i] = Vector4(box.position.x, box.position.y - floor_line_y, box.end.x, box.end.y - floor_line_y)
		_static_levels[i] = Vector2(box.position.z, box.end.z)
	return true


## Texture rects become (left, right, bottom height, top height).
func _to_wall_space(rects: Array[Rect2], capacity: int) -> PackedVector4Array:
	var result := PackedVector4Array()
	result.resize(capacity)
	for index in mini(rects.size(), capacity):
		var rect: Rect2 = rects[index]
		result[index] = Vector4(
			rect.position.x,
			rect.end.x,
			floor_line_y - rect.end.y,
			floor_line_y - rect.position.y
		)
	return result


## Cache pixel data once so gameplay-material fallback samples avoid GPU readback.
func _cache_mask_image() -> void:
	_mask_image = null
	if window_mask_texture == null:
		return
	var image: Image = window_mask_texture.get_image()
	if image == null or image.is_empty():
		return
	if image.is_compressed():
		if image.decompress() != OK:
			return
	_mask_image = image


func _create_material(surface_mode: int) -> ShaderMaterial:
	var shader_material := ShaderMaterial.new()
	shader_material.shader = lighting_shader
	shader_material.set_shader_parameter("surface_mode", surface_mode)
	configure_projection(shader_material)
	var parameters := {
		"receiver_height": character_height,
		"character_front_fill": character_front_fill,
		"character_rim_strength": character_rim_strength,
		"character_min_ambient": character_min_ambient,
		"character_floor_follow": character_floor_follow,
		"character_edge_softness": character_edge_softness,
		"character_light_scale": character_light_scale,
		"has_floor_normals": _profile.floor_normal_map != null,
		"floor_normals": _profile.floor_normal_map,
		"normal_strength": _profile.floor_normal_strength,
		"floor_sheen": _profile.floor_sheen,
	}
	for key: String in parameters:
		shader_material.set_shader_parameter(key, parameters[key])
	_push_room_transform(shader_material)
	return shader_material


## Copy uniforms to a consumer-owned material that includes home_light_field.
## No caller receives the Room material or writable renderer arrays.
func configure_projection(target: ShaderMaterial) -> void:
	if _profile == null or not is_instance_valid(_room_art):
		return
	var parameters := {
		"static_rects": _static_rects,
		"static_levels": _static_levels,
		"static_count": _static_count,
		"ambient_color": _ambient,
		"light_mask": window_mask_texture,
		"room_texture_size": _room_art.get_rect().size,
		"floor_line_y": floor_line_y,
		"panes": _panes,
		"pane_count": _pane_count,
		"windows": _windows,
		"window_count": _window_count,
		"beam_gain": beam_gain,
		"beam_bloom": beam_bloom,
		"beam_trail_strength": beam_trail_strength,
		"falloff_distance": _profile.window_light_falloff_distance,
		"falloff_softness": _profile.window_light_falloff_softness,
		"penumbra_growth": _profile.window_shadow_softness,
		"atmosphere_strength": _profile.window_atmosphere_strength,
		"dither_strength": _profile.window_dither_strength,
		"dust_strength": dust_strength,
		"bounce_strength": bounce_strength,
		"window_glow_strength": window_glow_strength,
		"contact_shadow_strength": contact_shadow_strength,
		"ambient_depth_falloff": ambient_depth_falloff,
		"vignette_strength": vignette_strength,
		"wall_occlusion_strength": wall_occlusion_strength,
	}
	for key: String in parameters:
		target.set_shader_parameter(key, parameters[key])


func has_projection_sample() -> bool:
	return _room_attached and not _lighting_state.is_empty()


func copy_projection_light(target: ShaderMaterial) -> void:
	_push_light_state(target)


func copy_projection_ambient(target: ShaderMaterial) -> void:
	target.set_shader_parameter("ambient_color", _ambient)


func copy_perspective_casters(target: ShaderMaterial) -> void:
	if _player_caster_bits == 0:
		_push_casters(target)
		return
	var visible_casters := PackedVector4Array()
	for slot in _caster_count:
		if (_player_caster_bits & (1 << slot)) == 0:
			visible_casters.append(_caster_data[slot])
	var count := visible_casters.size()
	visible_casters.resize(MAX_CASTERS)
	target.set_shader_parameter("casters", visible_casters)
	target.set_shader_parameter("caster_count", count)


func _push_room_transform(shader_material: ShaderMaterial) -> void:
	shader_material.set_shader_parameter("room_inverse_x", Vector3(_world_to_tex.x.x, _world_to_tex.y.x, _world_to_tex.origin.x))
	shader_material.set_shader_parameter("room_inverse_y", Vector3(_world_to_tex.x.y, _world_to_tex.y.y, _world_to_tex.origin.y))


func _push_light_state(shader_material: ShaderMaterial) -> void:
	if _lighting_state.is_empty():
		return
	shader_material.set_shader_parameter("ray_shear", _tint_shear)
	shader_material.set_shader_parameter("light_color", _lighting_state["color"])
	shader_material.set_shader_parameter("light_intensity", _lighting_state["intensity"])
	shader_material.set_shader_parameter("shadow_strength", _lighting_state["shadow_strength"])
	shader_material.set_shader_parameter("light_rise", _tint_rise)
	shader_material.set_shader_parameter("ambient_color", _ambient)


## Tracks characters that enter or leave Home and feeds their foot positions to
## the shader. Runs every frame because bodies move independently of the clock.
func _sync_receivers() -> void:
	if not is_inside_tree() or not is_instance_valid(_room_art):
		return
	var frame := texture_to_world(_room_art)
	if not frame.is_finite() or is_zero_approx(frame.determinant()):
		for id: int in _receivers.keys():
			_release_receiver(id)
		return
	if frame != _texture_frame:
		_texture_frame = frame
		_world_to_tex = frame.affine_inverse()
		_push_room_transform(_room_material)
		for record: Dictionary in _receivers.values():
			_push_room_transform(record.material)
	var bounds := Rect2(Vector2.ZERO, _room_art.texture.get_size())
	_next_casters.fill(Vector4.ZERO)
	var count := 0
	var player_bits := 0
	for record: Dictionary in _receivers.values():
		record.present = false
	for body in _roster:
		if not is_instance_valid(body) or not body.is_inside_tree() or not body.is_visible_in_tree():
			continue
		var id := body.get_instance_id()
		var feet := _world_to_room(_feet_world_position(body, _anchors.get(id)))
		if not bounds.has_point(feet) or feet.y < floor_line_y:
			continue
		if _room_image.get_pixelv(Vector2i(feet)).a < 0.5:
			continue
		var record: Dictionary = _receivers.get(id, {})
		if record.is_empty():
			record = _register(body)
		if record.dirty:
			_refresh_visuals(body, record)
		record.present = true
		if record.feet != feet:
			record.feet = feet
			record.material.set_shader_parameter("receiver_feet", feet)
			record.revision = -1
		var slot := count if count < MAX_CASTERS else -1
		if slot != int(record.slot):
			record.slot = slot
			record.material.set_shader_parameter("receiver_slot", slot)
		if slot >= 0:
			if body.is_in_group(&"player"):
				player_bits |= 1 << count
			_next_casters[count] = Vector4(feet.x, feet.y - floor_line_y, character_half_width, character_height)
			count += 1
	var changed := _next_casters != _caster_data or count != _caster_count
	if changed:
		var previous := _caster_data
		_caster_data = _next_casters
		_next_casters = previous
		_caster_count = count
		_light_revision += 1
		_push_casters(_room_material)
	if changed or player_bits != _player_caster_bits:
		_player_caster_bits = player_bits
		projection_changed.emit(ProjectionChange.CASTERS)
	for id: int in _receivers.keys():
		var record: Dictionary = _receivers[id]
		if not record.present:
			_release_receiver(id)
			continue
		if changed or not record.casters_initialized:
			_push_casters(record.material)
			record.casters_initialized = true
		_update_items(record)


func _push_casters(material: ShaderMaterial) -> void:
	material.set_shader_parameter("casters", _caster_data)
	material.set_shader_parameter("caster_count", _caster_count)


func _register(body: Node2D) -> Dictionary:
	var material := _create_material(SURFACE_STANDING)
	_push_light_state(material)
	var record := {"material": material, "items": {}, "dirty": true,
		"feet": Vector2.INF, "present": false, "slot": -2, "casters_initialized": false,
		"revision": -1, "tint": Color.WHITE}
	_receivers[body.get_instance_id()] = record
	return record


func _find_anchor(body: Node2D) -> Node2D:
	var anchor := body.get_node_or_null(FEET_MARKER_NAME) as Node2D
	if anchor == null:
		for child in body.get_children():
			if child is CollisionShape2D and child.shape != null and not child.disabled:
				anchor = child
				break
	return anchor


func _refresh_visuals(body: Node2D, record: Dictionary) -> void:
	for saved: Dictionary in record["items"].values():
		saved.present = false
	_collect_visuals(body, record["items"])
	for id: int in record["items"].keys():
		var saved: Dictionary = record["items"][id]
		if not saved.present:
			_restore_item(saved, record.material)
			record["items"].erase(id)
	record.dirty = false


func _collect_visuals(node: Node, items: Dictionary) -> void:
	# The player's authored ground-shadow polygon is a floor decoration.
	if node is Sprite2D or node is AnimatedSprite2D or (node is Polygon2D and node.name != &"Shadow"):
		var id := node.get_instance_id()
		if not items.has(id):
			items[id] = {"item": node, "base": node.self_modulate, "last": Color.WHITE, "tinted": false}
		items[id].present = true
	for child in node.get_children():
		_collect_visuals(child, items)


func _update_items(record: Dictionary) -> void:
	for saved: Dictionary in record["items"].values():
		if not is_instance_valid(saved.item):
			continue
		var item: CanvasItem = saved.item
		if not item.use_parent_material and item.material == null:
			item.material = record.material
		if _material_owner(item).material == record.material:
			_release_tint(item, saved)
			continue
		if int(record.revision) != _light_revision:
			record.tint = _tint_for_feet(record.feet, record.slot)
			record.revision = _light_revision
		if not saved.tinted or item.self_modulate != saved.last:
			saved.base = item.self_modulate
		var tinted: Color = saved.base * record.tint
		if item.self_modulate != tinted:
			item.self_modulate = tinted
		saved.last = tinted
		saved.tinted = true


func _material_owner(item: CanvasItem) -> CanvasItem:
	var current := item
	while current.use_parent_material and current.get_parent() is CanvasItem:
		current = current.get_parent()
	return current


func _release_tint(item: CanvasItem, saved: Dictionary) -> void:
	if saved.tinted and item.self_modulate == saved.last:
		item.self_modulate = saved.base
	saved.tinted = false


func _restore_item(saved: Dictionary, material: ShaderMaterial) -> void:
	if not is_instance_valid(saved.item):
		return
	var item: CanvasItem = saved.item
	if item.material == material:
		item.material = null
	_release_tint(item, saved)


func _release_receiver(id: int) -> void:
	var record: Dictionary = _receivers[id]
	for saved: Dictionary in record["items"].values():
		_restore_item(saved, record.material)
	_receivers.erase(id)


func _feet_world_position(body: Node2D, anchor: Node2D) -> Vector2:
	if is_instance_valid(anchor):
		if anchor is CollisionShape2D and anchor.shape != null and not anchor.disabled:
			var bounds: Rect2 = anchor.shape.get_rect()
			return anchor.to_global(Vector2(bounds.get_center().x, bounds.end.y))
		if not anchor is CollisionShape2D:
			return anchor.global_position
	return body.to_global(fallback_feet_offset)


func _world_to_room(world_position: Vector2) -> Vector2:
	return _world_to_tex * world_position


# ---------------------------------------------------------------------------
# CPU copy of the shader's character lighting, used for the tint fallback.
# Keep these in step with SURFACE_STANDING in home_window_lighting.gdshader.
# ---------------------------------------------------------------------------

## The light multiplier a body standing at `feet` (room texture pixels) receives.
## Averages a few columns and heights across the body, because one tint has to
## stand in for what the shader does per pixel.
func _tint_for_feet(feet: Vector2, slot: int) -> Color:
	var intensity: float = _lighting_state["intensity"]
	var light_color: Color = _lighting_state["color"]

	var feet_depth: float = maxf(feet.y - floor_line_y, 0.0)
	var feet_mask: float = _mask_at(feet - Vector2(0.0, 1.0))
	var falloff: float = _beam_falloff(feet_depth)
	var floor_softness: float = (
		PENUMBRA_BASE + feet_depth * _profile.window_shadow_softness + character_edge_softness
	)

	# Sample the light volume at three heights and horizontal offsets.
	var direct_sum: float = 0.0
	var samples: int = 0
	for column: float in TINT_SAMPLE_COLUMNS:
		var x: float = feet.x + column * character_half_width
		var at_feet: float = _pane_coverage(_wall_hit(x, feet_depth, 0.0), floor_softness)
		for level: float in TINT_SAMPLE_LEVELS:
			var height := level * character_height
			var at_body := _pane_coverage(_wall_hit(x, feet_depth, height), floor_softness)
			var visibility := 1.0 - _occlusion(x, feet_depth, height, slot) * float(_lighting_state.shadow_strength)
			direct_sum += lerpf(at_body, at_feet, character_floor_follow * 0.2) * falloff * visibility
			samples += 1

	var body_light: float = direct_sum / float(maxi(samples, 1)) * feet_mask * intensity

	var feet_pixel := Vector2(feet.x, maxf(feet.y, floor_line_y))
	var room_ambient: Color = _tint_room_ambient(feet_pixel)
	var floor_ambient := Color(
		maxf(room_ambient.r, _ambient.r * character_min_ambient),
		maxf(room_ambient.g, _ambient.g * character_min_ambient),
		maxf(room_ambient.b, _ambient.b * character_min_ambient),
		1.0
	)
	var scattered: float = _window_coverage(_wall_hit(feet.x, feet_depth, 0.0), 38.0) * falloff * feet_mask
	var spill: float = _window_spill(feet_pixel) * window_glow_strength
	var visibility := 1.0 - _occlusion(feet.x, feet_depth, character_height * 0.5, slot) * float(_lighting_state.shadow_strength)
	var incoming: float = character_light_scale * (
		body_light * beam_gain * character_front_fill
		+ (scattered * bounce_strength + spill) * intensity * visibility
	)
	return Color(
		clampf(floor_ambient.r + light_color.r * incoming, 0.0, TINT_MAX),
		clampf(floor_ambient.g + light_color.g * incoming, 0.0, TINT_MAX),
		clampf(floor_ambient.b + light_color.b * incoming, 0.0, TINT_MAX),
		1.0
	)


## CPU fallback for gameplay-owned materials. Only sampled when light or feet change.
func _occlusion(x: float, depth: float, height: float, slot: int) -> float:
	var shadow := 0.0
	for i in _caster_count:
		var body := _caster_data[i]
		var behind := depth - body.y
		if i == slot or behind <= 0.0:
			continue
		var level := (height + behind * _tint_rise) / maxf(body.w, 1.0)
		var width := body.z * lerpf(0.72, 1.0, smoothstep(0.14, 0.34, level))
		width *= 1.0 - 0.45 * smoothstep(0.82, 1.0, level)
		var softness := 0.8 + behind * _profile.window_shadow_softness * 1.5
		var dx := absf(x - behind * _tint_shear - body.x)
		shadow = maxf(shadow, (1.0 - smoothstep(width - softness, width + softness, dx))
				* (1.0 - smoothstep(0.90, 1.04, level)) * smoothstep(-1.0, 2.0, behind))
	for i in _static_count:
		var rect := _static_rects[i]
		var levels := _static_levels[i]
		var near_t := maxf(0.0, maxf(depth - rect.w, (levels.x - height) / _tint_rise))
		var far_t := minf(depth - rect.y, (levels.y - height) / _tint_rise)
		if far_t < near_t:
			continue
		var a := near_t * _tint_shear
		var b := far_t * _tint_shear
		shadow = maxf(shadow, _soft_band(x, rect.x + minf(a,b), rect.z + maxf(a,b),
				PENUMBRA_BASE + near_t * _profile.window_shadow_softness))
	return shadow


func _mask_at(room_pixel: Vector2) -> float:
	if _mask_image == null:
		return 1.0
	var room_size: Vector2 = _room_art.get_rect().size
	var x: int = clampi(int(room_pixel.x / room_size.x * _mask_image.get_width()), 0, _mask_image.get_width() - 1)
	var y: int = clampi(int(room_pixel.y / room_size.y * _mask_image.get_height()), 0, _mask_image.get_height() - 1)
	return _mask_image.get_pixel(x, y).r


func _wall_hit(x: float, depth: float, height: float) -> Vector2:
	return Vector2(x - depth * _tint_shear, height + depth * _tint_rise)


func _soft_band(value: float, low: float, high: float, softness: float) -> float:
	var s: float = maxf(softness, 0.01)
	return smoothstep(low - s, low + s, value) * (1.0 - smoothstep(high - s, high + s, value))


func _pane_coverage(hit: Vector2, softness: float) -> float:
	var coverage: float = 0.0
	for i in _pane_count:
		var pane: Vector4 = _panes[i]
		coverage = maxf(coverage, _soft_band(hit.x, pane.x, pane.y, softness)
				* _soft_band(hit.y, pane.z, pane.w, softness * _tint_rise))
	return minf(coverage, 1.0)


func _window_coverage(hit: Vector2, softness: float) -> float:
	var coverage: float = 0.0
	for i in _window_count:
		var window_rect: Vector4 = _windows[i]
		coverage += _soft_band(hit.x, window_rect.x, window_rect.y, softness) \
				* _soft_band(hit.y, window_rect.z, window_rect.w, softness * _tint_rise)
	return minf(coverage, 1.0)


func _beam_falloff(depth: float) -> float:
	var room_height: float = _room_art.get_rect().size.y - floor_line_y
	var reach: float = maxf(_profile.window_light_falloff_distance * room_height, 1.0)
	var softness: float = maxf(_profile.window_light_falloff_softness * room_height, 1.0)
	var end_fade: float = 1.0 - smoothstep(reach - softness, reach + softness, depth)
	return end_fade * lerpf(1.0, 0.55, clampf(depth / reach, 0.0, 1.0))





func _window_spill(pixel: Vector2) -> float:
	var spill: float = 0.0
	var height: float = floor_line_y - pixel.y
	for i in _window_count:
		var window_rect: Vector4 = _windows[i]
		if height >= 0.0:
			var centre := Vector2(window_rect.x + window_rect.y, window_rect.z + window_rect.w) * 0.5
			var half_size := Vector2(window_rect.y - window_rect.x, window_rect.w - window_rect.z) * 0.5
			var outside := Vector2(
				maxf(absf(pixel.x - centre.x) - half_size.x - 8.0, 0.0),
				maxf(absf(height - centre.y) - half_size.y - 8.0, 0.0)
			)
			spill += exp(-outside.length() / WINDOW_GLOW_RADIUS)
		else:
			var centre_x: float = (window_rect.x + window_rect.y) * 0.5
			var spread: float = (window_rect.y - window_rect.x) * 0.55 - height * 0.45
			var lateral: float = (pixel.x - centre_x) / maxf(spread, 1.0)
			spill += exp(-lateral * lateral) * exp(height / 55.0) * 0.45
	return minf(spill, 1.0)


## Room ambient on the floor at `pixel`: depth, skirting and vignette occlusion.
func _tint_room_ambient(pixel: Vector2) -> Color:
	var room_size: Vector2 = _room_art.get_rect().size
	var depth: float = maxf(pixel.y - floor_line_y, 0.0)
	var occlusion: float = 1.0
	occlusion *= 1.0 - ambient_depth_falloff * smoothstep(30.0, 270.0, depth)
	occlusion *= 1.0 - wall_occlusion_strength * (1.0 - smoothstep(0.0, 18.0, depth))
	var uv: Vector2 = pixel / room_size
	var side: float = smoothstep(0.50, 1.05, absf(uv.x - 0.5) * 2.0)
	var lower: float = smoothstep(0.72, 1.0, uv.y)
	occlusion *= 1.0 - vignette_strength * clampf(side + lower * 0.7, 0.0, 1.0)
	return Color(_ambient.r * occlusion, _ambient.g * occlusion, _ambient.b * occlusion, 1.0)
