extends SceneTree

## Standalone GameRoot integration. Run with disposable APPDATA. Graphical runs
## also exercise the active framebuffer and optional --sweep minute-by-minute probe.
var failed := 0
var checks := 0


func _init() -> void:
	ProjectSettings.set_setting("application/config/name", "VeilPerspectiveLightingTest")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://"))


func _initialize() -> void:
	run.call_deferred()


func check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failed += 1
		push_error("Perspective lighting test: "+label)


func run() -> void:
	var gs := root.get_node("GameState")
	var settings := root.get_node("SettingsManager")
	gs.reset_progress()
	gs.mark_intro_phone_call_done()
	gs.mark_intro_phone_call_finished()
	gs.mark_intro_door_conversation_done()
	gs.set_player_location_in_environment(Vector2(781,716), "environment_a","home")
	var game: Node = load("res://scenes/game/game_root.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	var room := get_first_node_in_group("home_room_art") as Sprite2D
	var source: Node = room.get_node("../HomeWindowLightRenderer")
	var controller: Node = room.get_node("../HomeTimeOfDay")
	var door := game.find_child("Exit_Door",true,false)
	var world_to_tex := HomeWindowLightRenderer.texture_to_world(room).affine_inverse()
	var threshold: Rect2 = door.interact_range_world_rect
	check((world_to_tex*threshold.position).is_equal_approx(Vector2(400,486))
			and (world_to_tex*threshold.end).is_equal_approx(Vector2(468,500)), "art-space doorway strip")
	var room_material := room.material as ShaderMaterial
	var connections: int = source.projection_changed.get_connections().size()
	var screen := root.get_node("TransitionScreen")
	gs.set_physics_process(false)
	gs.adjust_debug_world_time(720*60000-gs.world_time_milliseconds)
	var fixed_time: int = gs.world_time_milliseconds
	var player := game.get_node("player") as Node2D
	var origin := player.global_position
	Engine.time_scale = 3.0
	await door._open_door_view()
	var ui: Node = door._door_view_ui
	if ui == null:
		check(false,"door opened through normal fade")
		quit(1)
		return
	var env: Control = ui.perspective_environment
	var mat := env.material as ShaderMaterial
	var panel := env.get_node("DoorArtwork") as TextureRect
	check(gs.world_time_milliseconds==fixed_time and player.is_input_locked(),"open preserves clock and holds input")
	check(mat!=room_material and not mat.get_shader_parameter("ambient_only"),"independent lit material at reveal")
	check(ui.perspective_background.use_parent_material and panel.use_parent_material
			and panel.get_instance_shader_parameter("door_receiver"),"background and framed door receivers")
	check(ui.perspective_background.texture_filter==CanvasItem.TEXTURE_FILTER_LINEAR,"local background filtering")
	check(not env.is_ancestor_of(ui._perspective_outline) and not env.is_ancestor_of(ui.perspective_choices)
			and door._door_view_canvas_layer.layer<screen.layer,"interface receivers stay separate from artwork and below transitions")
	for minute: int in [0,120,270,390,480,720,1020,1140,1260,1439,1440]:
		gs.adjust_debug_world_time(minute*60000-gs.world_time_milliseconds)
		var same := true
		for key in ["ambient_color","light_color","light_intensity","ray_shear","light_rise",
				"shadow_strength","panes","windows","penumbra_growth","falloff_distance","static_rects"]:
			same = same and mat.get_shader_parameter(key)==room_material.get_shader_parameter(key)
		check(same,"same room uniforms at minute %d" % minute)
	var before: int = gs.world_time_milliseconds
	gs.call("_physics_process",1.0)
	check(gs.world_time_milliseconds==before+15000 and mat.get_shader_parameter("light_rise")
			==room_material.get_shader_parameter("light_rise"),"live clock advances under the modal")
	paused = true
	gs.call("_physics_process",1.0)
	check(gs.world_time_milliseconds==before+15000,"paused tree freezes clock")
	paused = false
	gs.adjust_debug_world_time(720*60000-gs.world_time_milliseconds)
	var brightness: float = settings.pending_settings.brightness
	var neutral: Color = mat.get_shader_parameter("ambient_color")
	settings.set_video_setting(&"brightness",0.0)
	var dimmed: Color = mat.get_shader_parameter("ambient_color")
	check(dimmed.r<neutral.r and dimmed==room_material.get_shader_parameter("ambient_color")
			and env.modulate==Color.WHITE and panel.modulate==Color.WHITE,"brightness calibration applied once")
	settings.set_video_setting(&"brightness",brightness)
	check(mat.get_shader_parameter("ambient_color")==neutral,"calibration restoration")
	var npc := Node2D.new()
	root.add_child(npc)
	npc.add_to_group("home_light_receiver")
	npc.global_position = world_to_tex.affine_inverse()*Vector2(415,460)-source.fallback_feet_offset
	source._process(0.3)
	check(mat.get_shader_parameter("caster_count")==1,"non-player caster only")
	var casters: PackedVector4Array = mat.get_shader_parameter("casters")
	npc.global_position.x += 10.0
	source._process(0.01)
	var moved: PackedVector4Array = mat.get_shader_parameter("casters")
	check(is_equal_approx(moved[0].x-casters[0].x,10.0)
			and mat.get_shader_parameter("ambient_color")==neutral,"moving caster update without clock change")
	npc.free()
	source._process(0.3)
	check(mat.get_shader_parameter("caster_count")==0,"released caster disappears")

	if DisplayServer.get_name()!="headless":
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		Engine.max_fps = 0
		await check_artwork(ui, gs)
		if "--sweep" in OS.get_cmdline_user_args():
			var output := ProjectSettings.globalize_path("user://diagnostics")
			DirAccess.make_dir_recursive_absolute(output)
			var sweep: Script = load("res://tests/perspective_lighting_sweep.gd")
			check(await sweep.run(self,ui,source,controller.lighting_profile,output),"24-hour direct projection and positive control")

	# Exercise a missing source without mutating the live Home renderer.
	env.bind_lighting(door.DOOR_LIGHTING,null,controller.lighting_profile)
	gs.adjust_debug_world_time(120*60000-gs.world_time_milliseconds)
	check(env.material.get_shader_parameter("ambient_only") and env.material.get_shader_parameter("ambient_color")
			==room_material.get_shader_parameter("ambient_color"),"fallback follows calibrated nighttime ambient")
	env.bind_lighting(door.DOOR_LIGHTING,source,controller.lighting_profile)
	check(source.projection_changed.get_connections().size()==connections+1,"rebind owns exactly one connection")
	before = gs.world_time_milliseconds
	await door._close_door_view()
	await process_frame
	check(source.projection_changed.get_connections().size()==connections and room.material==room_material,
			"close releases only view resources")
	check(gs.world_time_milliseconds==before and player.global_position==origin
			and not player.is_input_locked() and root.get_node("ObjectiveUI").visible,"STAY restores session state")
	await door._open_door_view()
	check(door._door_view_ui.perspective_environment.material!=mat,"fresh material on re-entry")
	game.free()
	await process_frame
	check(root.get_node("ObjectiveUI").visible and get_first_node_in_group("pause_blocker")==null,
			"scene removal with active view restores HUD and modal ownership")
	print("PERSPECTIVE LIGHTING ",checks," checks, ",failed," failures")
	quit(int(failed>0))


func check_artwork(ui: Node, gs: Node) -> void:
	var holder := Node2D.new()
	ui.perspective_environment.add_child(holder)
	var test_item := ColorRect.new()
	test_item.color = Color("46423c") # Same albedo as the uniform painted wall.
	test_item.position = Vector2(1030,330)
	test_item.size = Vector2(45,45)
	holder.add_child(test_item)
	var point := test_item.position+test_item.size*0.5
	var noon := 0.0
	var night := 0.0
	for size: Vector2i in [Vector2i(1920,1080),Vector2i(1366,768),Vector2i(1080,810)]:
		root.mode = Window.MODE_WINDOWED
		root.size = size
		await process_frame
		for minute in [720,120]:
			gs.adjust_debug_world_time(minute*60000-gs.world_time_milliseconds)
			test_item.hide()
			var background := await read_pixel(ui,point)
			test_item.show()
			var prop := await read_pixel(ui,point)
			check(absf(prop.get_luminance()-background.get_luminance())<0.012,
					"new nested prop matches wall at %s, minute %d" % [size,minute])
			if minute==720:
				noon = prop.get_luminance()
			else:
				night = prop.get_luminance()
		check(night>0.01 and noon>night*1.5,"readable dark surface and distinct noon at %s" % size)
	holder.free()
	ui._reveal_perspective_choices()
	await ui._perspective_reveal.finished
	var outline: Line2D = ui._perspective_outline
	check(outline.global_transform.is_equal_approx(ui._perspective_object.get_global_transform())
			and outline.modulate.a==1.0,"selection contour follows the scaled physical door")
	var option_fill := Vector2(746,164)
	var night_fill := await read_pixel(ui,option_fill)
	var night_tint: Color = ui.perspective_choices.modulate
	gs.adjust_debug_world_time(720*60000-gs.world_time_milliseconds)
	var noon_fill := await read_pixel(ui,option_fill)
	check(noon_fill.get_luminance() > night_fill.get_luminance() and night_fill.get_luminance() > 0.05,
			"visible option artwork brightens from night to noon")
	check(night_tint != ui.perspective_choices.modulate and outline.self_modulate == ui.perspective_choices.modulate,
			"selection outline follows the live option tint")
	var destination := ProjectSettings.globalize_path("user://diagnostics")
	DirAccess.make_dir_recursive_absolute(destination)
	root.get_texture().get_image().save_png(destination.path_join("selection_4x3.png"))


func read_pixel(ui: Node, point: Vector2) -> Color:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var canvas: Vector2 = ui.perspective_composition.get_global_transform_with_canvas()*point
	return image.get_pixelv(Vector2i(canvas*Vector2(image.get_size())/root.get_visible_rect().size))
