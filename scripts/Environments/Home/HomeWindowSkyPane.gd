## One clipped piece of the Home living-room sky. HomeTimeOfDay gives each
## instance a texture-space pane rectangle; this node draws only inside it.
class_name HomeWindowSkyPane
extends Control

const WorldClockRules := preload("res://scripts/Global/WorldClock.gd")
const STAR_COUNT: int = 72
const STAR_SEED: int = 9137
const BAND_HEIGHT: int = 3

var _gradient_range := Vector2.ZERO
var _texture_pane_rect: Rect2
var _full_sky_size: Vector2 = Vector2(500.0, 500.0)
var _profile: EnvironmentLightingProfile
var _world_time_milliseconds: int = WorldClockRules.DEFAULT_START_TIME_MILLISECONDS
var _celestial: Dictionary = {}
var _stars: Array[Vector2] = []


func configure(
	texture_pane_rect: Rect2,
	full_sky_size: Vector2,
	profile: EnvironmentLightingProfile,
	gradient_range: Vector2 = Vector2.ZERO
) -> void:
	var geometry_changed := _texture_pane_rect != texture_pane_rect or _full_sky_size != full_sky_size
	_texture_pane_rect = texture_pane_rect
	_full_sky_size = full_sky_size
	_profile = profile
	_gradient_range = gradient_range if gradient_range.y > gradient_range.x else Vector2(0, full_sky_size.y)
	size = texture_pane_rect.size
	custom_minimum_size = texture_pane_rect.size
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if geometry_changed:
		_generate_stars_once()
	queue_redraw()


func set_world_time_milliseconds(value: int, celestial: Dictionary = {}) -> void:
	if _world_time_milliseconds == value and not _celestial.is_empty() and celestial == _celestial:
		return
	_world_time_milliseconds = value
	_celestial = celestial if not celestial.is_empty() else WorldClockRules.celestial_sample(
		WorldClockRules.day_progress(value), _full_sky_size, deg_to_rad(_profile.window_bearing_degrees), _gradient_range)
	queue_redraw()


func _draw() -> void:
	if _profile == null or _texture_pane_rect.size == Vector2.ZERO:
		return

	var progress: float = WorldClockRules.day_progress(_world_time_milliseconds)
	var day_amount: float = WorldClockRules.daylight_factor(progress)
	var dawn_amount: float = WorldClockRules.dawn_factor(progress)
	var sunset_amount: float = WorldClockRules.sunset_factor(progress)
	var night_amount: float = WorldClockRules.night_factor(progress)
	var colors: Dictionary = _sky_colors(day_amount, dawn_amount, sunset_amount)
	_draw_gradient(colors["top"], colors["bottom"])
	_draw_stars(night_amount)
	_draw_celestial_body()
	_draw_window_illumination(day_amount, night_amount, sunset_amount)


func _sky_colors(day_amount: float, dawn_amount: float, sunset_amount: float) -> Dictionary:
	var top: Color = _profile.night_sky_top.lerp(_profile.day_sky_top, day_amount)
	var bottom: Color = _profile.night_sky_bottom.lerp(_profile.day_sky_bottom, day_amount)
	top = top.lerp(_profile.dawn_sky_top, dawn_amount * (1.0 - day_amount * 0.45))
	bottom = bottom.lerp(_profile.dawn_sky_bottom, dawn_amount * (1.0 - day_amount * 0.35))
	top = top.lerp(_profile.sunset_sky_top, sunset_amount)
	bottom = bottom.lerp(_profile.sunset_sky_bottom, sunset_amount)
	return {"top": top, "bottom": bottom}


func _draw_gradient(top: Color, bottom: Color) -> void:
	# Clip the same horizontal bands to each opening, including partial end bands.
	var first_y := floori(_texture_pane_rect.position.y / BAND_HEIGHT) * BAND_HEIGHT
	for y in range(first_y, ceili(_texture_pane_rect.end.y), BAND_HEIGHT):
		var start := maxf(y, _texture_pane_rect.position.y)
		var end := minf(y + BAND_HEIGHT, _texture_pane_rect.end.y)
		var t := clampf(inverse_lerp(_gradient_range.x, _gradient_range.y, y + 0.5 * BAND_HEIGHT), 0.0, 1.0)
		var color := top.lerp(bottom, t)
		color.a = _profile.sky_visibility
		draw_rect(Rect2(0, start - _texture_pane_rect.position.y, size.x, end - start), color)


func _generate_stars_once() -> void:
	_stars.clear()
	var generator := RandomNumberGenerator.new()
	generator.seed = STAR_SEED
	for index in STAR_COUNT:
		var star := Vector2(generator.randf_range(6.0, _full_sky_size.x - 6.0),
				generator.randf_range(8.0, _full_sky_size.y * 0.46))
		if _texture_pane_rect.has_point(star):
			_stars.append(star)


func _draw_stars(night_amount: float) -> void:
	var alpha: float = clampf(night_amount * _profile.sky_visibility * 0.82, 0.0, 0.82)
	if alpha <= 0.01:
		return
	for star in _stars:
		var local_star: Vector2 = star - _texture_pane_rect.position
		var brightness: float = 0.70 if int(star.x + star.y) % 5 else 1.0
		draw_rect(Rect2(local_star.floor(), Vector2.ONE), Color(0.9, 0.93, 1.0, alpha * brightness))


func _draw_celestial_body() -> void:
	if _celestial.is_empty():
		return
	var is_sun: bool = _celestial.sun
	var tint := _profile.sunlight_color if is_sun else _profile.moonlight_color
	tint.a = _profile.celestial_opacity * float(_celestial.visibility) * _profile.sky_visibility
	var center: Vector2 = _celestial.position - _texture_pane_rect.position
	_draw_pixel_disc(center, 5 if is_sun else 4, tint)


func _draw_pixel_disc(center: Vector2, radius: int, color: Color) -> void:
	if color.a <= 0.0:
		return
	for y in range(-radius, radius + 1):
		for x in range(-radius, radius + 1):
			if x * x + y * y > radius * radius:
				continue
			var pixel: Vector2 = Vector2(floor(center.x) + x, floor(center.y) + y)
			if pixel.x < 0.0 or pixel.y < 0.0 or pixel.x >= size.x or pixel.y >= size.y:
				continue
			draw_rect(Rect2(pixel, Vector2.ONE), color)


func _draw_window_illumination(day_amount: float, night_amount: float, sunset_amount: float) -> void:
	var daylight: float = day_amount * _profile.max_window_light_alpha
	var moonlight: float = night_amount * _profile.max_window_light_alpha * 0.55
	var tint: Color = _profile.moonlight_window_tint.lerp(_profile.sunlight_window_tint, day_amount)
	tint = tint.lerp(_profile.sunset_window_tint, sunset_amount)
	tint.a = (daylight + moonlight) * _profile.sky_visibility
	if tint.a > 0.0:
		draw_rect(Rect2(Vector2.ZERO, size), tint)
