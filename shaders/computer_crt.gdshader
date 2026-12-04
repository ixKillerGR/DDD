shader_type canvas_item;
render_mode unshaded;
uniform float curvature = 0.025;
uniform float strength : hint_range(0.0, 1.0) = 0.6;

void fragment(){
	vec2 p = UV * 2.0 - 1.0;
	vec2 q = UV + 0.5 * curvature * p * vec2(p.y*p.y, p.x*p.x);
	vec3 rgb = texture(TEXTURE, clamp(q, vec2(0.0), vec2(1.0))).rgb;
	float lines = 0.5 + 0.5*cos(q.y * 480.0 * 6.283185);
	float grain = fract(sin(dot(floor(q * vec2(640.0,480.0)), vec2(12.9898,78.233)) + floor(TIME*11.0))*43758.5453)-0.5;
	rgb *= 1.0 - strength*(0.036*lines + 0.055*dot(p,p));
	COLOR = vec4(rgb + grain*0.009*strength, 1.0);
}
