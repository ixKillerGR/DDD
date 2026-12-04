## Home's visual response to the saved world clock and brightness calibration.
class_name HomeTimeOfDay
extends Node2D

const WorldClockRules := preload("res://scripts/Global/WorldClock.gd")
const SkyPaneScript := preload("res://scripts/Environments/Home/HomeWindowSkyPane.gd")

## Measured transparent openings in Room.png: the side pairs have alpha 32,
## the central pair alpha 60. Coordinates are texel edges, end exclusive.
## They drive both the visible sky and the shape of the projected light.
const PANE_TEXTURE_RECTS: Array[Rect2] = [
	Rect2(58, 113, 26, 35),
	Rect2(93, 113, 25, 35),
	Rect2(221, 92, 26, 45),
	Rect2(260, 92, 26, 45),
	Rect2(374, 113, 25, 35),
	Rect2(408, 113, 26, 35),
]

## Visual sampling interval, in fictional milliseconds (about 7.5 updates/real second).
const VISUAL_STEP_MS := EnvironmentLightingProfile.VISUAL_STEP_MS
var _visual_step: int = -1
var _last_brightness := SettingsData.DEFAULT_BRIGHTNESS
var _last_fallback := Color.WHITE
var _uses_fallback := false


@export var lighting_profile: EnvironmentLightingProfile
@export var room_art_path: NodePath = NodePath("../Room")
@export var window_light_renderer_path: NodePath = NodePath("../HomeWindowLightRenderer")
## Sideways floor travel per pixel of depth when the sun or moon is far to one side.
@export_range(0.0, 2.0) var max_beam_slant: float = 0.9

var _room_art: Sprite2D = null
var _room_original_modulate: Color = Color.WHITE
var _visible_sky := Vector2.ZERO
var _sky_panes: Array[HomeWindowSkyPane] = []
var _window_light_renderer: HomeWindowLightRenderer = null


func _ready() -> void:
	_room_art = get_node_or_null(room_art_path) as Sprite2D
	if _room_art == null:
		push_error("HomeTimeOfDay: room_art_path does not resolve to the living-room Room Sprite2D.")
		return
	if lighting_profile == null:
		push_error("HomeTimeOfDay: no EnvironmentLightingProfile is configured.")
		return

	_room_original_modulate = _room_art.modulate
	_align_sky()
	_build_clipped_sky_panes()
	var renderer := get_node_or_null(window_light_renderer_path) as HomeWindowLightRenderer
	if renderer == null:
		push_error("HomeTimeOfDay: window_light_renderer_path does not resolve to HomeWindowLightRenderer.")
	elif not renderer.initialize(_room_art, lighting_profile, PANE_TEXTURE_RECTS):
		push_error("HomeTimeOfDay: HomeWindowLightRenderer could not initialize.")
	else:
		_window_light_renderer = renderer
	if not GameState.world_time_changed.is_connected(_on_world_time_changed):
		GameState.world_time_changed.connect(_on_world_time_changed)
	SettingsManager.visuals_changed.connect(_refresh_brightness)
	_apply_world_time(GameState.world_time_milliseconds)


func _exit_tree() -> void:
	if _uses_fallback and is_instance_valid(_room_art) and _room_art.modulate == _last_fallback:
		_room_art.modulate = _room_original_modulate
	if is_instance_valid(_window_light_renderer):
		_window_light_renderer.clear_lighting()
	if is_instance_valid(GameState) and GameState.world_time_changed.is_connected(_on_world_time_changed):
		GameState.world_time_changed.disconnect(_on_world_time_changed)


func _build_clipped_sky_panes() -> void:
	var room_rect: Rect2 = _room_art.get_rect()
	var texture_size: Vector2 = room_rect.size
	var sky_bounds: Rect2 = PANE_TEXTURE_RECTS[0]
	for opening in PANE_TEXTURE_RECTS:
		sky_bounds = sky_bounds.merge(opening)
	_visible_sky = Vector2(sky_bounds.position.y - 10.0, sky_bounds.end.y + 10.0)
	for pane_rect in PANE_TEXTURE_RECTS:
		var pane := SkyPaneScript.new() as HomeWindowSkyPane
		pane.name = "SkyPane_%d_%d" % [int(pane_rect.position.x), int(pane_rect.position.y)]
		pane.z_as_relative = false
		pane.z_index = -1
		pane.position = pane_rect.position
		add_child(pane)
		pane.configure(pane_rect, texture_size, lighting_profile, _visible_sky)
		_sky_panes.append(pane)


func _on_world_time_changed(world_time_milliseconds: int) -> void:
	_apply_world_time(world_time_milliseconds)


func _refresh_brightness() -> void:
	if is_equal_approx(_last_brightness, SettingsManager.pending_settings.brightness):
		return
	_visual_step = -1
	_apply_world_time(GameState.world_time_milliseconds)


func _apply_world_time(world_time_milliseconds: int) -> void:
	if lighting_profile == null:
		return
	var visual_step := floori(float(world_time_milliseconds) / VISUAL_STEP_MS)
	if visual_step == _visual_step:
		return
	_visual_step = visual_step
	var progress: float = WorldClockRules.day_progress(world_time_milliseconds)
	var daylight: float = WorldClockRules.daylight_factor(progress)
	var dawn: float = WorldClockRules.dawn_factor(progress)
	var sunset: float = WorldClockRules.sunset_factor(progress)
	_last_brightness = SettingsManager.pending_settings.brightness
	var ambient := lighting_profile.interior_ambient(daylight, dawn, sunset, _last_brightness)
	var celestial := WorldClockRules.celestial_sample(progress, _room_art.get_rect().size,
			deg_to_rad(lighting_profile.window_bearing_degrees), _visible_sky)
	for pane in _sky_panes:
		if is_instance_valid(pane):
			pane.set_world_time_milliseconds(world_time_milliseconds, celestial)

	if is_instance_valid(_window_light_renderer):
		# The lighting shader applies ambient itself, so the sprite stays neutral.
		_window_light_renderer.set_ambient(ambient)
		_apply_window_lighting(celestial, daylight, dawn, sunset)
	elif is_instance_valid(_room_art):
		# Fallback when the renderer is unavailable: plain ambient tint.
		_last_fallback = _room_original_modulate * ambient
		_room_art.modulate = _last_fallback
		_uses_fallback = true


func _apply_window_lighting(body: Dictionary, daylight: float, dawn: float, sunset: float) -> void:
	var elevation: float = body.elevation
	var power := (1.0 - daylight) * lighting_profile.moonlight_window_intensity
	var tint := lighting_profile.moonlight_window_tint
	if body.sun:
		power = maxf(daylight, maxf(sunset, dawn * 0.7)) * lerpf(
			lighting_profile.sunlight_window_intensity, lighting_profile.sunset_window_intensity, sunset)
		var warmth := maxf(sunset, (1.0 - elevation) * (1.0 - elevation) * 0.7)
		tint = lighting_profile.sunlight_window_tint.lerp(lighting_profile.sunset_window_tint, warmth)
	var direction: Vector2 = body.direction
	direction.x *= max_beam_slant
	_window_light_renderer.apply_lighting(direction, tint, power * float(body.visibility),
		lighting_profile.window_shadow_strength, elevation)


func _align_sky() -> void:
	# The panes stay children of this controller. One common affine frame handles
	# centering, editor offsets, flipping, skew and animated ancestor transforms.
	var desired := HomeWindowLightRenderer.texture_to_world(_room_art)
	if desired.is_finite() and not global_transform.is_equal_approx(desired):
		global_transform = desired


func _process(_delta: float) -> void:
	if not is_instance_valid(_room_art):
		return
	_align_sky()
