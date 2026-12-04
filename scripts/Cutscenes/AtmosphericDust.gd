extends Control

## Reusable dust layer. Introduction uses a cached soft sprite and three depth
## groups in this single CanvasItem. The title keeps its original restrained
## disc renderer through `depth_layers_enabled = false`.

@export_range(4, 80, 1) var particle_count: int = 24
@export_range(0.0, 1.0, 0.01) var region_top: float = 0.02
@export_range(0.0, 1.0, 0.01) var region_bottom: float = 0.28
@export_range(0.25, 2.5, 0.05) var min_radius: float = 0.8
@export_range(0.25, 2.5, 0.05) var max_radius: float = 1.8
@export_range(0.0, 0.3, 0.005) var max_opacity: float = 0.15
@export_range(8.0, 40.0, 1.0) var particle_lifetime_sec: float = 27.0
@export_range(0.0, 1.0, 0.05) var effect_strength: float = 1.0
@export var depth_layers_enabled: bool = false

var _elapsed: float = 0.0
var _motes: Array[Dictionary] = []
var _soft_dot_texture: Texture2D


func _ready() -> void:
	if depth_layers_enabled:
		_soft_dot_texture = _make_soft_dot_texture()
		_build_motes()


func _process(delta: float) -> void:
	_elapsed += delta
	if visible and effect_strength > 0.001:
		queue_redraw()


func _draw() -> void:
	if depth_layers_enabled:
		_draw_depth_motes()
	else:
		_draw_legacy_motes()


func _draw_legacy_motes() -> void:
	# Keep the title card renderer unchanged; its authored count, size, and
	# upper-title placement remain independent of the Introduction atmosphere.
	var area_height: float = size.y * maxf(region_bottom - region_top, 0.0)
	if size.x <= 0.0 or area_height <= 0.0:
		return
	for index in particle_count:
		var seed_a: float = _unit_hash(float(index) * 17.31 + 4.7)
		var seed_b: float = _unit_hash(float(index) * 29.17 + 1.9)
		var lifetime: float = particle_lifetime_sec * lerpf(0.72, 1.38, _unit_hash(float(index) * 13.7 + 6.1))
		var phase: float = fposmod(_elapsed / maxf(lifetime, 0.1) + seed_a, 1.0)
		var edge_fade: float = smoothstep(0.0, 0.18, phase) * (1.0 - smoothstep(0.82, 1.0, phase))
		var drift_speed: float = lerpf(0.025, 0.085, _unit_hash(float(index) * 7.71 + 3.2))
		var sway: float = sin(_elapsed * lerpf(0.08, 0.19, seed_b) + seed_a * TAU)
		var x: float = fposmod(seed_b * size.x + phase * size.x * drift_speed + sway * size.x * 0.008, size.x)
		var y_phase: float = fposmod(seed_a + phase * lerpf(0.08, 0.24, _unit_hash(float(index) * 5.91 + 2.8)) + sway * 0.035, 1.0)
		var y: float = size.y * region_top + area_height * y_phase
		var radius: float = lerpf(min_radius, max_radius, _unit_hash(float(index) * 9.13 + 2.4))
		var alpha: float = max_opacity * effect_strength * edge_fade * (0.42 + 0.58 * seed_b)
		draw_circle(Vector2(x, y), radius, Color(0.9, 0.91, 0.9, alpha))


func _draw_depth_motes() -> void:
	if _soft_dot_texture == null or size.x <= 0.0 or size.y <= 0.0:
		return
	for mote in _motes:
		var life: float = float(mote.life)
		var phase: float = fposmod(_elapsed / life + float(mote.phase), 1.0)
		var fade_in: float = smoothstep(0.025, 0.19, phase)
		var fade_out: float = 1.0 - smoothstep(0.81, 0.975, phase)
		var sway: float = sin(_elapsed * float(mote.sway_rate) + float(mote.phase) * TAU)
		var x: float = clampf((float(mote.x) + phase * float(mote.drift_x) + sway * float(mote.sway_x)) * size.x, 0.0, size.x)
		var y: float = clampf((float(mote.y) + phase * float(mote.drift_y) + sway * float(mote.sway_y)) * size.y, region_top * size.y, region_bottom * size.y)
		var vertical_fade: float = 1.0 - smoothstep(0.26, 0.42, y / size.y)
		var shimmer: float = 0.925 + 0.075 * sin(_elapsed * float(mote.shimmer_rate) + float(mote.shimmer_phase))
		var alpha: float = max_opacity * effect_strength * float(mote.alpha_scale) * fade_in * fade_out * vertical_fade * shimmer
		var mote_size: float = float(mote.size)
		var rect := Rect2(Vector2(x, y) - Vector2.ONE * mote_size * 0.5, Vector2.ONE * mote_size)
		draw_texture_rect(_soft_dot_texture, rect, false, Color(0.78, 0.83, 0.82, alpha))


func _build_motes() -> void:
	_motes.clear()
	var far_count: int = roundi(float(particle_count) * 0.58)
	var near_count: int = mini(6, roundi(float(particle_count) * 0.10))
	for index in particle_count:
		var seed_a: float = _unit_hash(float(index) * 17.31 + 4.7)
		var seed_b: float = _unit_hash(float(index) * 29.17 + 1.9)
		var seed_c: float = _unit_hash(float(index) * 13.7 + 6.1)
		var layer: int = 0 if index < far_count else (2 if index >= particle_count - near_count else 1)
		var mote_size: float
		var alpha_scale: float
		var speed_scale: float
		match layer:
			0:
				mote_size = lerpf(1.0, 1.5, seed_a)
				alpha_scale = 0.20
				speed_scale = 0.35
			1:
				mote_size = lerpf(maxf(min_radius, 1.5), maxf(max_radius, 2.5), seed_a)
				alpha_scale = 0.48
				speed_scale = 0.68
			_:
				mote_size = lerpf(5.0, 10.0, seed_a)
				alpha_scale = 0.18
				speed_scale = 1.0
		var life: float = particle_lifetime_sec * lerpf(0.74, 1.34, seed_c)
		_motes.append({
			"x": lerpf(0.04, 0.96, seed_b),
			"y": lerpf(region_top + 0.015, region_bottom - 0.035, pow(seed_a, 1.65)),
			"size": mote_size,
			"alpha_scale": alpha_scale,
			"drift_x": lerpf(0.008, 0.026, _unit_hash(float(index) * 7.71 + 3.2)) * speed_scale,
			"drift_y": lerpf(-0.008, 0.008, _unit_hash(float(index) * 5.91 + 2.8)) * speed_scale,
			"sway_rate": lerpf(0.07, 0.16, seed_b),
			"sway_x": lerpf(0.001, 0.005, seed_c),
			"sway_y": lerpf(0.001, 0.004, seed_a),
			"life": life,
			"phase": _unit_hash(float(index) * 23.4 + 8.1),
			"shimmer_rate": lerpf(0.16, 0.32, seed_b),
			"shimmer_phase": seed_c * TAU,
		})


func _make_soft_dot_texture() -> Texture2D:
	const SIDE := 32
	var image := Image.create(SIDE, SIDE, false, Image.FORMAT_RGBA8)
	var center := Vector2(SIDE - 1, SIDE - 1) * 0.5
	for y in SIDE:
		for x in SIDE:
			var distance: float = Vector2(x, y).distance_to(center) / (SIDE * 0.5)
			var alpha: float = 1.0 - smoothstep(0.20, 1.0, distance)
			image.set_pixel(x, y, Color(1.0, 1.0, 1.0, alpha))
	return ImageTexture.create_from_image(image)


func _unit_hash(value: float) -> float:
	return fposmod(sin(value * 127.1) * 43758.5453, 1.0)
