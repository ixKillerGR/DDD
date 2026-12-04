## Graphical test only. Reuses the production surface mapping, uniform binder
## and aperture/caster shader. Encodes the direct coefficient into two RGBA8
## channels so even contributions below one display code value can be measured.
extends RefCounted

const PROBE := """
shader_type canvas_item;
render_mode unshaded;
#include "res://shaders/perspective_surface_lighting.gdshaderinc"
#include "res://shaders/home_exit_surfaces.gdshaderinc"
uniform bool show_position = false;
void fragment() {
	ExitSurface s = exit_surface(image_position, UV);
	vec3 p = s.position;
	vec2 mask = texture(light_mask, vec2(p.x, floor_line_y+p.y) / room_texture_size).rg;
	float vis = 1.0 - cast_shadow(p.x, p.y, p.z, -1) * mask.g;
	float amount = light_intensity * surface_direct(p,s.normal,beam_falloff(p.y),mask,vis);
	float bits = round(clamp(amount,0.0,1.0)*65535.0);
	float category = door_receiver ? 4.0 : (s.floor_surface ? 2.0 :
			(p.z < baseboard_height_px*wall_units_per_pixel ? 3.0 : (s.normal.x < -0.5 ? 1.0 : 0.0)));
	COLOR = show_position ? vec4(p.x/500.0,p.y/289.0,p.z/64.0,1.0)
			: vec4(floor(bits/256.0), mod(bits,256.0),category,255.0)/255.0;
}
"""

static func run(tree: SceneTree, ui: Node, source: HomeWindowLightRenderer,
		profile: EnvironmentLightingProfile, output: String) -> bool:
	var vp := SubViewport.new()
	vp.size = Vector2i(209,118)
	vp.disable_3d = true
	vp.world_2d = World2D.new()
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	tree.root.add_child(vp)
	var env: Control = ui.perspective_environment.get_script().new()
	vp.add_child(env)
	env.scale = Vector2(vp.size) / ui.perspective_background.size
	var back := TextureRect.new()
	back.texture = ui.perspective_background.texture
	env.add_child(back)
	var door := ui.perspective_environment.get_node("DoorArtwork") as TextureRect
	var panel := TextureRect.new()
	panel.texture = door.texture
	panel.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	panel.position = door.position
	panel.size = door.size
	env.add_child(panel)
	var fixture := (ui.perspective_environment.material as ShaderMaterial).duplicate() as ShaderMaterial
	var test_shader := Shader.new()
	test_shader.code = PROBE
	fixture.shader = test_shader
	env.bind_lighting(fixture, source, profile)
	panel.set_instance_shader_parameter(&"door_receiver",true)
	var mat := env.material as ShaderMaterial
	mat.set_shader_parameter("show_position",true)
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var positions := vp.get_texture().get_image()
	var threshold := positions.get_pixel(63,99)
	var floor_front := positions.get_pixel(105,117)
	var left_wall := positions.get_pixel(1,42)
	var right_wall := positions.get_pixel(205,42)
	var okay := absf(threshold.r*500.0-434.0)<3 and absf(threshold.g*289.0-268.5)<3 \
			and absf(floor_front.g*289.0-212.0)<3 and floor_front.b==0.0 \
			and absf(left_wall.r*500.0-468.0)<3 and left_wall.r>right_wall.r and right_wall.b>0.3
	if not output.is_empty():
		positions.save_png(output.path_join("surface_positions.png"))
	mat.set_shader_parameter("show_position",false)
	var gs := tree.root.get_node("GameState")
	var maxima := PackedInt32Array([0,0,0,0,0])
	var seen := PackedInt32Array([0,0,0,0,0])
	var best_minute := PackedInt32Array([0,0,0,0,0])
	for minute in 1440:
		gs.adjust_debug_world_time(minute*60000-gs.world_time_milliseconds)
		await RenderingServer.frame_post_draw
		var frame := vp.get_texture().get_image()
		frame.convert(Image.FORMAT_RGBA8)
		var pixels := frame.get_data()
		for i in range(0,pixels.size(),4):
			var category := pixels[i+2]
			if category >= maxima.size():
				okay = false
				continue
			seen[category] = 1
			var direct := pixels[i]*256+pixels[i+1]
			if direct > maxima[category]:
				maxima[category] = direct
				best_minute[category] = minute
	print("Direct maxima / 65535 [wall, return, floor, skirting, door] ", maxima,
			" at minutes ",best_minute,"; surface mapping ",okay)
	# Positive control: relocate this test view under the center window at noon.
	# The production door calibration and the room material remain untouched.
	gs.adjust_debug_world_time(720*60000-gs.world_time_milliseconds)
	mat.set_shader_parameter("corner_room",Vector2(250,355))
	mat.set_shader_parameter("floor_front",Vector2(940.5,320))
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var control := vp.get_texture().get_image()
	control.convert(Image.FORMAT_RGBA8)
	if not output.is_empty():
		control.save_png(output.path_join("direct_positive_control.png"))
	var strongest := 0
	var data := control.get_data()
	for i in range(0,data.size(),4):
		strongest = maxi(strongest,data[i]*256+data[i+1])
	print("Relocated control direct = ",strongest/65535.0)
	okay = okay and seen.count(1)==5 and strongest > 8192 and maxima[0]==0 and maxima[4]==0
	vp.free()
	return okay
