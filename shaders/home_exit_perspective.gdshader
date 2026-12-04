shader_type canvas_item;
render_mode unshaded;
#include "res://shaders/perspective_surface_lighting.gdshaderinc"
#include "res://shaders/home_exit_surfaces.gdshaderinc"

void fragment() {
	vec4 art = COLOR;
	if (ambient_only) {
		COLOR = vec4(art.rgb * ambient_color.rgb, art.a);
	} else {
		ExitSurface s = exit_surface(image_position, UV);
		COLOR = vec4(light_surface(art.rgb, s.position, s.normal, s.junction, float(s.floor_surface)), art.a);
	}
}
