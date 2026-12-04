shader_type canvas_item;
render_mode unshaded;

// Home window lighting. Sun and moon light is PROJECTED through the real window
// panes into a small 3D model of the room, so the patch on the floor, the frame
// shadows, the shaft in the air and the character shadows all come from the
// same geometry.
//
//   x      = room texture pixels, left to right
//   depth  = floor pixels measured away from the back wall (y - floor_line_y)
//   height = pixels above the floor
//
// One shader, two surfaces. HomeWindowLightRenderer assigns it to the Room
// sprite (SURFACE_ROOM) and to character sprites (SURFACE_STANDING).

#include "res://shaders/home_light_field.gdshaderinc"

const int SURFACE_ROOM = 0;
const int SURFACE_STANDING = 1;
uniform int surface_mode = 0;

uniform vec3 room_inverse_x = vec3(1.0, 0.0, 0.0);
uniform vec3 room_inverse_y = vec3(0.0, 1.0, 0.0);
uniform int receiver_slot = -1;
uniform sampler2D floor_normals : filter_nearest, repeat_disable;
uniform bool has_floor_normals = false;
uniform float normal_strength = 0.35;
uniform float floor_sheen = 0.025;
// SURFACE_STANDING only: this body's feet in room texture pixels.
uniform vec2 receiver_feet = vec2(250.0, 300.0);
// SURFACE_STANDING only: body height in room texture pixels (fades light up the body).
uniform float receiver_height = 46.0;

// How strongly the whole body picks up the beam, not just its silhouette edge.
uniform float character_front_fill : hint_range(0.0, 1.0) = 0.9;
uniform float character_rim_strength : hint_range(0.0, 2.0) = 0.4;
// Lowest ambient a body can be darkened to (fraction of the room ambient colour).
uniform float character_min_ambient : hint_range(0.0, 1.0) = 0.2;
// Blends up to 20% of the lit floor into the body response.
uniform float character_floor_follow : hint_range(0.0, 1.0) = 0.65;
// Art pixels over which light fades in as a body reaches the edge of a beam.
uniform float character_edge_softness : hint_range(0.0, 8.0) = 2.5;
// Overall strength of beam, bounce and glow light on characters (ambient is untouched).
uniform float character_light_scale : hint_range(0.0, 1.5) = 0.77;
uniform float dither_strength : hint_range(0.0, 1.0) = 0.14;

varying vec2 room_position;


void vertex() {
	vec2 world = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
	room_position = vec2(dot(room_inverse_x, vec3(world, 1.0)), dot(room_inverse_y, vec3(world, 1.0)));
}


float hash_21(vec2 p) {
	vec3 q = fract(vec3(p.xyx) * 0.1031);
	q += dot(q, q.yzx + 33.33);
	return fract((q.x + q.y) * q.z);
}


// 4x4 ordered dither in the 0..1 range, aligned to the art-pixel grid.
float bayer_4(vec2 pixel) {
	ivec2 p = ivec2(mod(pixel, 4.0));
	const float values[16] = {
		0.0, 8.0, 2.0, 10.0,
		12.0, 4.0, 14.0, 6.0,
		3.0, 11.0, 1.0, 9.0,
		15.0, 7.0, 13.0, 5.0
	};
	return (values[p.y * 4 + p.x] + 0.5) / 16.0;
}





// Integrate the length of the view ray inside each aperture's extruded prism.
// Along the view ray at height h, depth = screen_depth + h. Both wall-hit
// coordinates are linear in h, so two slab intersections replace a ray march.
float air_shaft(vec2 pixel) {
	float d = pixel.y - floor_line_y;
	float total = 0.0;
	float slope = 1.0 + light_rise;
	for (int i = 0; i < min(pane_count, MAX_PANES); i++) {
		vec4 pane = panes[i];
		float lo = max(max(0.0, -d), (pane.z - d * light_rise) / slope);
		float hi = (pane.w - d * light_rise) / slope;
		float origin_x = pixel.x - d * ray_shear;
		if (abs(ray_shear) > 0.0001) {
			vec2 ends = (vec2(origin_x) - pane.xy) / ray_shear;
			lo = max(lo, min(ends.x, ends.y));
			hi = min(hi, max(ends.x, ends.y));
		} else if (origin_x < pane.x || origin_x >= pane.y) {
			continue;
		}
		if (hi <= lo) { continue; }
		float h = 0.5 * (lo + hi);
		float visibility = 1.0 - cast_shadow(pixel.x, d + h, h, -1);
		total += (hi - lo) * beam_falloff(d + h) * visibility;
	}
	return 1.0 - exp(-total / 52.0);
}


// Slow single-pixel motes, only visible where the shaft is.
float dust_motes(vec2 pixel, float time) {
	vec2 drifted = pixel + vec2(sin(time * 0.17 + pixel.y * 0.031) * 5.0, -time * 2.2);
	vec2 cell = floor(drifted / 11.0);
	float seed = hash_21(cell);
	vec2 mote = floor(vec2(hash_21(cell + 17.3), hash_21(cell + 41.9)) * 11.0);
	vec2 local = floor(mod(drifted, 11.0));
	float on_mote = 1.0 - step(0.5, length(local - mote));
	float twinkle = 0.5 + 0.5 * sin(time * (0.6 + seed) + seed * 40.0);
	return on_mote * step(0.62, seed) * twinkle;
}


void fragment() {
	vec4 surface = COLOR;
	vec2 pixel = floor(room_position) + 0.5;
	float jitter = bayer_4(floor(room_position));
	float shaft = 0.0;
	float motes = 0.0;
	if (surface_mode == SURFACE_ROOM && surface.a > 0.5 && light_intensity > 0.001 && atmosphere_strength > 0.0) {
		shaft = air_shaft(pixel);
		if (shaft > 0.10 && dust_strength > 0.0) {
			motes = dust_motes(pixel, TIME) * smoothstep(0.10, 0.55, shaft);
		}
	}
	vec3 air = light_color.rgb * light_intensity
			* atmosphere_strength * (shaft + motes * dust_strength * 0.35);

	if (surface_mode == SURFACE_STANDING) {
		float feet_depth = max(receiver_feet.y - floor_line_y, 0.0);
		float height = clamp(receiver_feet.y - pixel.y, 0.0, receiver_height);
		vec2 feet_pixel = vec2(pixel.x, max(receiver_feet.y, floor_line_y));
		// Same "does this floor receive window light" mask the room uses.
		float feet_mask = texture(light_mask, (receiver_feet - vec2(0.0, 1.0)) / room_texture_size).r;
		float falloff = beam_falloff(feet_depth);

		// Intersect each opaque body pixel at its own height. A weak floor fill
		// softens the terminator; nearby characters and prop boxes share this ray.
		float softness = penumbra_base + feet_depth * penumbra_growth + character_edge_softness;
		float at_feet = pane_coverage(wall_hit(pixel.x, feet_depth, 0.0), softness);
		float at_body = pane_coverage(wall_hit(pixel.x, feet_depth, height), softness);
		float visibility = 1.0 - cast_shadow(pixel.x, feet_depth, height, receiver_slot) * shadow_strength;
		float body_light = mix(at_body, at_feet, character_floor_follow * 0.20)
				* falloff * visibility * feet_mask * light_intensity;


		// Convert the window-facing direction to sprite UVs using the local
		// Jacobian. Animated/flipped atlas frames keep their lit edge oriented.
		vec2 dx = dFdx(room_position), dy = dFdy(room_position);
		float det = dx.x * dy.y - dy.x * dx.y;
		vec2 du = dFdx(UV), dv = dFdy(UV);
		vec2 to_source = vec2(-ray_shear, -light_rise);
		vec2 uv_step = sign(det) * (to_source.x * (du * dy.y - dv * dx.y)
				+ to_source.y * (dv * dx.x - du * dy.x)) / TEXTURE_PIXEL_SIZE;
		uv_step /= max(max(abs(uv_step.x), abs(uv_step.y)), 0.000001);
		float rim = (1.0 - step(0.5, texture(TEXTURE, UV + round(uv_step) * TEXTURE_PIXEL_SIZE).a))
				* step(0.5, surface.a);


		// Ambient is the room's own ambient at the feet (depth, wall and vignette
		// occlusion), so a body in shadow is exactly as dark as the floor around it.
		vec3 ambient = max(room_ambient(feet_pixel), ambient_color.rgb * character_min_ambient);
		float scattered = window_coverage(wall_hit(pixel.x, feet_depth, 0.0), 38.0)
				* falloff * feet_mask;
		float spill = window_spill(feet_pixel) * window_glow_strength;

		vec3 incoming = light_color.rgb * character_light_scale * (
				body_light * beam_gain * (character_front_fill + rim * character_rim_strength)
				+ (scattered * bounce_strength + spill) * visibility * light_intensity);
		vec3 lit = surface.rgb * (ambient + incoming)
				+ light_color.rgb * character_light_scale * body_light
						* (beam_bloom + rim * character_rim_strength * 0.18);
		COLOR = vec4(soft_shoulder(max(lit, vec3(0.0))), surface.a);
	} else if (surface.a > 0.5) {
		// Window glass and the area outside the walls are nearly transparent in
		// Room.png and are left untouched so the sky panes stay clean.
		vec2 mask = texture(light_mask, pixel / room_texture_size).rg;
		float depth = pixel.y - floor_line_y;
		float direct = 0.0;
		float scattered = 0.0;
		float grounding = 0.0;
		float visibility = 1.0;
		if (depth >= 0.0) {
			grounding = contact_shadow(pixel.x, depth) * mask.g;
			if (light_intensity > 0.001) {
				direct = direct_light_on_floor(pixel.x, depth) * mask.r;
				visibility = 1.0 - cast_shadow(pixel.x, depth, 0.0, -1) * mask.g;
				direct *= mix(1.0, visibility, shadow_strength);
				scattered = window_coverage(wall_hit(pixel.x, depth, 0.0), 38.0)
						* beam_falloff(depth) * mask.r;
			}
		}
		float spill = window_spill(pixel) * window_glow_strength;
		if (depth >= 0.0) {
			spill = (spill + beam_trail(pixel.x, depth) * beam_trail_strength) * mask.r;
		}
		float highlight = 0.0;
		if (direct > 0.001 && has_floor_normals) {
			vec3 detail = texture(floor_normals, pixel / room_texture_size).rgb * 2.0 - 1.0;
			vec3 normal = normalize(vec3(detail.xy * normal_strength, max(detail.z, 0.1)));
			vec3 toward_light = normalize(vec3(-ray_shear, -1.0, light_rise));
			float diffuse = max(dot(normal, toward_light), 0.0);
			direct *= clamp(diffuse / max(toward_light.z, 0.05), 0.55, 1.35);
			vec3 half_vector = normalize(toward_light + normalize(vec3(0.0, 1.0, 1.0)));
			highlight = floor_sheen * pow(max(dot(normal, half_vector), 0.0), 12.0) * direct;
		}
		vec3 ambient = room_ambient(pixel) * (1.0 - grounding * contact_shadow_strength);
		vec3 incoming = light_color.rgb * light_intensity
				* (direct * beam_gain + (scattered * bounce_strength + spill) * visibility);
		vec3 lit = surface.rgb * (ambient + incoming * (1.0 - grounding * contact_shadow_strength))
				+ light_color.rgb * light_intensity * (direct * beam_bloom + highlight)
				+ air;
		lit += (jitter - 0.5) * dither_strength * 0.05;
		COLOR = vec4(soft_shoulder(max(lit, vec3(0.0))), surface.a);
	}
}
