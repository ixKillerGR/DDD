#include "res://shaders/home_light_field.gdshaderinc"

// Supplied by PerspectiveEnvironment. Physical artwork may be individually
// transformed, scaled or filtered; the projection is in authored image pixels.
uniform vec3 image_inverse_x = vec3(1, 0, 0);
uniform vec3 image_inverse_y = vec3(0, 1, 0);
uniform bool ambient_only = true;
varying vec2 image_position;

void vertex() {
	vec3 world = vec3((MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy, 1.0);
	image_position = vec2(dot(image_inverse_x, world), dot(image_inverse_y, world));
}

// The floor is the reference diffuse receiver in the top-down rendering.
float surface_direct(vec3 p, vec3 n, float reach, vec2 mask, float visibility) {
	vec3 to_source = normalize(vec3(-ray_shear, -1.0, light_rise));
	float facing = max(dot(n, to_source), 0.0);
	float softness = penumbra_base + p.y * penumbra_growth;
	return pane_coverage(wall_hit(p.x, p.y, p.z), softness) * reach * mask.r
			* facing / max(to_source.z, 0.05) * mix(1.0, visibility, shadow_strength);
}

// X, depth, height in Room texels. Normal uses the same right-handed basis.
vec3 light_surface(vec3 albedo, vec3 p, vec3 n, float junction, float floor_weight) {
	vec2 foot = vec2(p.x, floor_line_y + p.y);
	vec2 mask = texture(light_mask, foot / room_texture_size).rg;
	vec3 ambient = room_ambient(foot);
	float contact = contact_shadow(p.x, p.y) * mask.g * exp(-p.z * 0.5);
	float openness = 1.0 - max(junction, contact) * contact_shadow_strength;
	float direct = 0.0;
	float diffuse = 0.0;
	if (light_intensity > 0.001) {
		float reach = beam_falloff(p.y);
		float visibility = 1.0 - cast_shadow(p.x, p.y, p.z, -1) * mask.g;
		if (reach > 0.0) {
			direct = surface_direct(p, n, reach, mask, visibility);
			diffuse = window_coverage(wall_hit(p.x, p.y, 0.0), 38.0) * reach * bounce_strength;
			diffuse += beam_trail(p.x, p.y) * beam_trail_strength * floor_weight;
		}
		// The existing floor spill is a diffuse secondary source. Its fill
		// decays up a standing surface rather than moving the window nearer.
		diffuse += window_spill(foot) * window_glow_strength;
		diffuse *= exp(-p.z / 55.0) * mask.r * visibility;
	}
	vec3 incident = light_color.rgb * light_intensity;
	return soft_shoulder(albedo * (ambient + incident * (direct * beam_gain + diffuse)) * openness
			+ incident * direct * beam_bloom);
}
