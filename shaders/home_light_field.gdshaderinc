// Shared Home light field in Room texture units (X, depth from floor_line_y, height).

const int MAX_PANES = 8;
const int MAX_WINDOWS = 4;
const int MAX_CASTERS = 4;
const int MAX_STATIC_CASTERS = 8;

// Red: surface receives direct window light. Green: surface receives cast
// shadows. The mask shares Room.png's texture-space UVs.
uniform sampler2D light_mask : filter_nearest, repeat_disable;

// --- Room geometry (set by the renderer) ---
uniform vec2 room_texture_size = vec2(500.0, 500.0);

uniform float floor_line_y = 211.0;
// Rectangles in wall space: (left x, right x, bottom height, top height).
uniform vec4 panes[8];
uniform int pane_count = 0;
uniform vec4 windows[4];
uniform int window_count = 0;
// Standing bodies: (feet x, feet depth, half width, body height).
uniform vec4 casters[4];
uniform int caster_count = 0;

// Room-local opaque boxes. XY bounds are floor coordinates; levels are base/top height.
uniform vec4 static_rects[8];
uniform vec2 static_levels[8];
uniform int static_count = 0;

// --- Sun / moon state (driven by the world clock) ---
// Horizontal travel of the light on the floor: (sideways, away from the wall).
uniform float ray_shear = 0.0;
// Height the ray gains per floor pixel toward the sky. Low sun = small value.
uniform float light_rise = 0.7;
uniform vec4 light_color : source_color = vec4(1.0, 0.86, 0.62, 1.0);
uniform float light_intensity : hint_range(0.0, 1.0) = 0.0;
uniform vec4 ambient_color : source_color = vec4(0.5, 0.5, 0.55, 1.0);

// --- Look ---
uniform float beam_gain : hint_range(0.0, 5.0) = 2.2;
uniform float beam_bloom : hint_range(0.0, 0.5) = 0.06;
// Faint light joining the wall base to the sharp patch.
uniform float beam_trail_strength : hint_range(0.0, 1.0) = 0.24;
uniform float falloff_distance : hint_range(0.2, 1.0) = 0.72;
uniform float falloff_softness : hint_range(0.02, 0.50) = 0.18;
uniform float penumbra_base : hint_range(0.0, 8.0) = 1.4;
uniform float penumbra_growth : hint_range(0.0, 0.08) = 0.022;
uniform float shadow_strength : hint_range(0.0, 1.0) = 0.8;
uniform float contact_shadow_strength : hint_range(0.0, 1.0) = 0.4;
uniform float atmosphere_strength : hint_range(0.0, 1.0) = 0.09;
uniform float dust_strength : hint_range(0.0, 1.0) = 0.35;
uniform float bounce_strength : hint_range(0.0, 1.0) = 0.22;
uniform float window_glow_strength : hint_range(0.0, 2.0) = 0.65;
uniform float window_glow_radius : hint_range(2.0, 80.0) = 20.0;
uniform float ambient_depth_falloff : hint_range(0.0, 1.0) = 0.22;
uniform float vignette_strength : hint_range(0.0, 1.0) = 0.45;
uniform float wall_occlusion_strength : hint_range(0.0, 1.0) = 0.35;

float soft_band(float value, float low, float high, float softness) {
	float s = max(softness, 0.01);
	return smoothstep(low - s, low + s, value) * (1.0 - smoothstep(high - s, high + s, value));
}


// Follow a ray from a point in the room back toward the sky and return where it
// crosses the window wall, as (wall x, wall height).
vec2 wall_hit(float x, float depth, float height) {
	return vec2(x - depth * ray_shear, height + depth * light_rise);
}


float pane_coverage(vec2 hit, float softness) {
	float coverage = 0.0;
	for (int i = 0; i < min(pane_count, MAX_PANES); i++) {
		vec4 pane = panes[i];
		coverage = max(coverage, soft_band(hit.x, pane.x, pane.y, softness)
				* soft_band(hit.y, pane.z, pane.w, softness * light_rise));
	}
	return min(coverage, 1.0);
}


// A very blurred projection of the whole windows: light scattered off the floor.
float window_coverage(vec2 hit, float softness) {
	float coverage = 0.0;
	for (int i = 0; i < min(window_count, MAX_WINDOWS); i++) {
		vec4 window_rect = windows[i];
		coverage += soft_band(hit.x, window_rect.x, window_rect.y, softness)
				* soft_band(hit.y, window_rect.z, window_rect.w, softness * light_rise);
	}
	return min(coverage, 1.0);
}


float beam_falloff(float depth) {
	float floor_depth = max(room_texture_size.y - floor_line_y, 1.0);
	float reach = max(falloff_distance * floor_depth, 1.0);
	float softness = max(falloff_softness * floor_depth, 1.0);
	float end_fade = 1.0 - smoothstep(reach - softness, reach + softness, depth);
	return end_fade * mix(1.0, 0.55, clamp(depth / reach, 0.0, 1.0));
}


float direct_light_on_floor(float x, float depth) {
	float softness = penumbra_base + depth * penumbra_growth;
	return pane_coverage(wall_hit(x, depth, 0.0), softness) * beam_falloff(depth);
}


// The soft tongue of light that leads from under each window into its patch.
float beam_trail(float x, float depth) {
	float trail = 0.0;
	for (int i = 0; i < min(window_count, MAX_WINDOWS); i++) {
		vec4 window_rect = windows[i];
		float patch_start = window_rect.z / max(light_rise, 0.05);
		float lateral = soft_band(x - depth * ray_shear, window_rect.x, window_rect.y,
				5.0 + depth * 0.07);
		float along = smoothstep(-0.25 * patch_start, patch_start, depth)
				* (1.0 - smoothstep(patch_start - 6.0, patch_start + 14.0, depth));
		trail = max(trail, lateral * along);
	}
	return trail * beam_falloff(depth);
}


// Is the ray from this floor pixel to the sky blocked by a standing body?
float cast_shadow(float x, float depth, float height, int skip_slot) {
	float shadow = 0.0;
	for (int i = 0; i < min(caster_count, MAX_CASTERS); i++) {
		if (i == skip_slot) { continue; }
		vec4 body = casters[i];
		float behind = depth - body.y;
		if (behind > -1.0) {
			float ray_height = height + behind * light_rise;
			float ray_x = x - behind * ray_shear;
			float softness = 0.8 + max(behind, 0.0) * penumbra_growth * 1.5;
			float level = ray_height / max(body.w, 1.0);
			// Narrow legs, wider torso, rounded head.
			float width = body.z * mix(0.72, 1.0, smoothstep(0.14, 0.34, level));
			width *= 1.0 - 0.45 * smoothstep(0.82, 1.0, level);
			float side = 1.0 - smoothstep(width - softness, width + softness, abs(ray_x - body.x));
			float top = 1.0 - smoothstep(0.90, 1.04, level);
			shadow = max(shadow, side * top * smoothstep(-1.0, 2.0, behind));
		}
	}
	// Intersect the ray's available depth interval with the box's vertical slab.
	for (int i = 0; i < min(static_count, MAX_STATIC_CASTERS); i++) {
		vec4 box = static_rects[i];
		vec2 levels = static_levels[i];
		float near_t = max(0.0, max(depth - box.w, (levels.x - height) / light_rise));
		float far_t = min(depth - box.y, (levels.y - height) / light_rise);
		if (far_t < near_t) { continue; }
		vec2 travel = ray_shear * vec2(near_t, far_t);
		float s = penumbra_base + near_t * penumbra_growth;
		shadow = max(shadow, soft_band(x, box.x + min(travel.x, travel.y),
				box.z + max(travel.x, travel.y), s));
	}
	return shadow;
}


// Soft grounding shadow under the feet, present even without a beam.
float contact_shadow(float x, float depth) {
	float shadow = 0.0;
	for (int i = 0; i < min(caster_count, MAX_CASTERS); i++) {
		vec4 body = casters[i];
		vec2 radius = vec2(body.z * 0.90, body.z * 0.24);
		float distance_ratio = length((vec2(x, depth) - body.xy) / max(radius, vec2(0.5)));
		shadow = max(shadow, exp(-3.0 * distance_ratio * distance_ratio));
	}
	for (int i = 0; i < min(static_count, MAX_STATIC_CASTERS); i++) {
		vec4 box = static_rects[i];
		vec2 p = vec2(x, depth);
		vec2 delta = p - clamp(p, box.xy, box.zw);
		shadow = max(shadow, exp(-dot(delta, delta) / 7.0) / (1.0 + static_levels[i].x));
	}
	return shadow;
}

// Diffuse sky light around the openings and onto the floor right below them.
float window_spill(vec2 pixel) {
	float spill = 0.0;
	float height = floor_line_y - pixel.y;
	for (int i = 0; i < min(window_count, MAX_WINDOWS); i++) {
		vec4 window_rect = windows[i];
		if (height >= 0.0) {
			vec2 centre = vec2(window_rect.x + window_rect.y, window_rect.z + window_rect.w) * 0.5;
			vec2 half_size = vec2(window_rect.y - window_rect.x, window_rect.w - window_rect.z) * 0.5;
			// Grow to the outer frame so the halo sits on the plaster around it.
			vec2 outside = max(abs(vec2(pixel.x, height) - centre) - half_size - vec2(8.0), vec2(0.0));
			spill += exp(-length(outside) / window_glow_radius);
		} else {
			float centre_x = (window_rect.x + window_rect.y) * 0.5;
			float spread = (window_rect.y - window_rect.x) * 0.55 - height * 0.45;
			float lateral = (pixel.x - centre_x) / max(spread, 1.0);
			spill += exp(-lateral * lateral) * exp(height / 55.0) * 0.45;
		}
	}
	return min(spill, 1.0);
}


vec3 room_ambient(vec2 pixel) {
	float depth = pixel.y - floor_line_y;
	float occlusion = 1.0;
	if (depth >= 0.0) {
		occlusion *= 1.0 - ambient_depth_falloff * smoothstep(30.0, 270.0, depth);
		occlusion *= 1.0 - wall_occlusion_strength * (1.0 - smoothstep(0.0, 18.0, depth));
	} else {
		occlusion *= 1.0 - wall_occlusion_strength * smoothstep(120.0, 210.0, -depth);
		occlusion *= 1.0 - wall_occlusion_strength * 0.6 * (1.0 - smoothstep(0.0, 34.0, -depth - 12.0));
	}
	vec2 uv = pixel / room_texture_size;
	float side = smoothstep(0.50, 1.05, abs(uv.x - 0.5) * 2.0);
	float lower = smoothstep(0.72, 1.0, uv.y);
	occlusion *= 1.0 - vignette_strength * clamp(side + lower * 0.7, 0.0, 1.0);
	return ambient_color.rgb * occlusion;
}


// Compress very bright results so a lit sprite keeps its colour instead of clipping to white.
vec3 soft_shoulder(vec3 color) {
	vec3 over = max(color - vec3(0.8), vec3(0.0));
	return color - over + over / (vec3(1.0) + over * 3.0);
}
