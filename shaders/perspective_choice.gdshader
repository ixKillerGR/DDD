shader_type canvas_item;
render_mode unshaded;

uniform bool draw_shadow = false;
uniform vec2 outline[8];
uniform int point_count;
uniform vec2 draw_origin;
uniform vec2 draw_size;
uniform vec2 shadow_offset = vec2(-5.5, 1.25);
uniform float softness = 8.0;
uniform float spread = 2.0;
uniform float opacity = 0.16;

// xy is the top-left and zw is the bottom-right of the lettering in atlas pixels.
uniform vec4 text_bounds;
uniform vec2 glyph_cut;
varying vec4 tint;

// Distance to the nearest edge, with an even-odd test for the interior.
float distance_to_outline(vec2 point) {
	float distance_squared = 1e8;
	bool inside = false;
	vec2 previous = outline[point_count - 1];
	for (int i = 0; i < point_count; i++) {
		vec2 current = outline[i];
		vec2 edge = current - previous;
		vec2 local = point - previous;
		vec2 nearest = local - edge * clamp(dot(local, edge) / max(dot(edge, edge), 0.0001), 0.0, 1.0);
		distance_squared = min(distance_squared, dot(nearest, nearest));
		if ((current.y > point.y) != (previous.y > point.y)) {
			if (point.x < previous.x + edge.x * local.y / edge.y) {
				inside = !inside;
			}
		}
		previous = current;
	}
	return (inside ? -1.0 : 1.0) * sqrt(distance_squared);
}

float shadow_alpha(vec2 uv) {
	vec2 point = draw_origin + uv * draw_size - shadow_offset;
	float distance = distance_to_outline(point);
	return opacity * (1.0 - smoothstep(spread - softness, spread + softness, distance));
}

void vertex() {
	tint = COLOR;
}

void fragment() {
	if (draw_shadow) {
		COLOR = vec4(0.0, 0.0, 0.0, tint.a * shadow_alpha(UV));
	} else {
		vec2 point = draw_origin + UV * draw_size;
		float distance = distance_to_outline(point);
		float pixel_width = max(fwidth(distance), 0.001);
		float coverage = 1.0 - smoothstep(-0.5 * pixel_width, 0.5 * pixel_width, distance);
		vec2 sample_uv = point * TEXTURE_PIXEL_SIZE;
		if (point.y >= text_bounds.y && point.y < text_bounds.w && point.x < text_bounds.z) {
			float row = (point.y - text_bounds.y) / (text_bounds.w - text_bounds.y);
			if (point.x >= mix(glyph_cut.x, glyph_cut.y, row)) {
				// Sample clean fill from the same row. Substituting before
				// blending avoids a second layer and ghost letters mid-fade.
				sample_uv.x = (text_bounds.x - 0.5) * TEXTURE_PIXEL_SIZE.x;
			}
		}
		vec4 artwork = texture(TEXTURE, sample_uv);
		vec3 luma = vec3(0.2126, 0.7152, 0.0722);
		float value = dot(artwork.rgb, luma);
		// Muted plate and rim, with pale lettering derived from the baked ink.
		vec3 plate = mix(vec3(0.36, 0.32, 0.28), vec3(0.17, 0.15, 0.14), value);
		if (all(greaterThanEqual(point, text_bounds.xy)) && all(lessThan(point, text_bounds.zw))) {
			vec2 clean_uv = vec2((text_bounds.x - 0.5) * TEXTURE_PIXEL_SIZE.x, sample_uv.y);
			float fill = dot(texture(TEXTURE, clean_uv).rgb, luma);
			float ink = smoothstep(0.03, 0.33, fill - value);
			plate = mix(plate, vec3(0.95, 0.91, 0.83), ink);
		}
		COLOR = tint * vec4(plate, artwork.a);
		COLOR.a *= coverage;
	}
}
