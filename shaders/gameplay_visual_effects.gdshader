shader_type canvas_item;
render_mode unshaded;

uniform bool vignette_enabled = true;
uniform bool grain_enabled = false;

void fragment() {
	float shade = 0.0;
	if (vignette_enabled) {
		vec2 centered = abs(UV * 2.0 - 1.0);
		float distance = length(centered * vec2(0.85, 0.75));
		shade = 0.18 * smoothstep(0.50, 1.10, distance);
	}
	float grain = 0.0;
	if (grain_enabled) {
		// Fixed reference-sized cells keep the pattern stable at different
		// resolutions. A static pattern avoids flicker on pixel art.
		vec2 cell = floor(UV * vec2(960.0, 540.0));
		grain = fract(52.9829189 * fract(dot(cell, vec2(0.06711056, 0.00583715)))) - 0.5;
	}
	float noise_opacity = abs(grain) * 0.038;
	float opacity = shade + noise_opacity * (1.0 - shade);
	float tone = max(sign(grain), 0.0) * noise_opacity * (1.0 - shade) / max(opacity, 0.0001);
	COLOR = vec4(vec3(tone), opacity);
}
