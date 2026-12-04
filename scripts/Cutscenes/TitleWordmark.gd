class_name TitleWordmark
extends Label

## Draws the semantic title as individual glyphs. At convergence 1.0, glyph
## origins come directly from Cinzel's full-string prefix advances (including
## its word space and kerning). At 0.0, the same origins are spread over a
## viewport-relative opening span without changing their identity or order.

@export_range(0.0, 1.0, 0.01) var convergence: float = 1.0:
	set(value):
		convergence = clampf(value, 0.0, 1.0)
		queue_redraw()

@export_range(0.80, 0.86, 0.01) var opening_span_ratio: float = 0.83

@export_range(0.0, 0.3, 0.005) var glow_strength: float = 0.0:
	set(value):
		glow_strength = clampf(value, 0.0, 0.3)
		queue_redraw()


func get_natural_width(viewport_width: float = -1.0) -> float:
	var title_font: Font = get_theme_font("font")
	if viewport_width < 0.0:
		viewport_width = size.x
	var font_size: int = _effective_font_size(viewport_width)
	if title_font == null or font_size <= 0 or text.is_empty():
		return 0.0
	return title_font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size).x


func get_layout_width(viewport_width: float) -> float:
	var natural_width: float = get_natural_width(viewport_width)
	if natural_width <= 0.0:
		return 0.0
	var available_width: float = minf(maxf(viewport_width, 0.0), maxf(size.x, 0.0))
	var target_width: float = minf(maxf(viewport_width, 0.0) * clampf(opening_span_ratio, 0.80, 0.86), available_width)
	return lerpf(target_width, natural_width, clampf(convergence, 0.0, 1.0))


func get_extra_tracking(viewport_width: float) -> float:
	var gaps: int = _glyph_gap_count(text)
	if gaps <= 0:
		return 0.0
	return maxf(get_layout_width(viewport_width) - get_natural_width(viewport_width), 0.0) / float(gaps)


func _draw() -> void:
	var title_font: Font = get_theme_font("font")
	var viewport_width: float = get_viewport_rect().size.x
	var font_size: int = _effective_font_size(viewport_width)
	if title_font == null or font_size <= 0 or text.is_empty():
		return
	var natural_width: float = title_font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size).x
	var tracking_gaps: int = _glyph_gap_count(text)
	var target_width: float = minf(viewport_width * clampf(opening_span_ratio, 0.80, 0.86), minf(viewport_width, size.x))
	var extra_tracking: float = maxf(target_width - natural_width, 0.0) * (1.0 - convergence) / float(maxi(tracking_gaps, 1))
	var total_width: float = natural_width + extra_tracking * float(tracking_gaps)
	var x: float = (size.x - total_width) * 0.5
	var baseline: float = (size.y + title_font.get_ascent(font_size) - title_font.get_descent(font_size)) * 0.5
	var color := Color(0.933, 0.925, 0.902, modulate.a)
	var prefix := ""
	var gaps_used: int = 0
	var visible_glyphs: int = 0
	for index in text.length():
		var character: String = text.substr(index, 1)
		if character != " " and visible_glyphs > 0:
			gaps_used += 1
		var glyph_x: float = x + title_font.get_string_size(prefix, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size).x + extra_tracking * float(gaps_used)
		if character != " ":
			if glow_strength > 0.0:
				var glow_color := Color(0.96, 0.94, 0.89, glow_strength * modulate.a * 0.18)
				for glow_offset: Vector2 in [Vector2(-1.4, 0.0), Vector2(1.4, 0.0), Vector2(0.0, -1.4), Vector2(0.0, 1.4)]:
					draw_string(title_font, Vector2(glyph_x, baseline) + glow_offset, character, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size, glow_color)
			draw_string(title_font, Vector2(glyph_x, baseline), character, HORIZONTAL_ALIGNMENT_LEFT, -1.0, font_size, color)
			visible_glyphs += 1
		prefix += character


func _glyph_gap_count(value: String) -> int:
	var count: int = 0
	for index in value.length():
		if value.substr(index, 1) != " ":
			count += 1
	return maxi(count - 1, 0)


func _effective_font_size(viewport_width: float) -> int:
	var base_size: int = get_theme_font_size("font_size")
	var title_font: Font = get_theme_font("font")
	if title_font == null or base_size <= 0 or viewport_width <= 0.0:
		return base_size
	var available_width: float = minf(viewport_width, maxf(size.x, 0.0))
	if available_width <= 0.0:
		available_width = viewport_width
	var natural_width: float = title_font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, base_size).x
	var max_natural_width: float = available_width * 0.72
	if natural_width <= max_natural_width or natural_width <= 0.0:
		return base_size
	return maxi(1, floori(float(base_size) * max_natural_width / natural_width))
