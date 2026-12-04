extends SceneTree

## Actual Home and player at fixed camera, time and animation frame. Run with a
## graphical driver, --windowed --resolution 1920x1080 --disable-vsync, and
## -- before or -- after. Outputs are outside the imported resource tree.
func _init() -> void:
	ProjectSettings.set_setting("application/config/name", "HomeLightingCapture")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://"))


func _initialize() -> void:
	call_deferred("_capture")


func _capture() -> void:
	var tag := "after"
	if "before" in OS.get_cmdline_user_args():
		tag = "before"
	var output := ProjectSettings.globalize_path("res://.godot/lighting-review/" + tag)
	DirAccess.make_dir_recursive_absolute(output)
	root.content_scale_size = Vector2i(1920, 1080)
	root.size = Vector2i(1920, 1080)
	var session: Node = load("res://scenes/game/game_root.tscn").instantiate()
	root.add_child(session)
	current_scene = session
	var room := get_first_node_in_group("home_room_art") as Sprite2D
	var controller: Node = room.get_node("../HomeTimeOfDay")
	var player := session.get_node("player") as Node2D
	root.get_node("GameState").set_gameplay_session_active(false)
	player.set_physics_process(false)
	player.global_position = room.to_global(room.get_rect().position + Vector2(235, 366))
	var sprite := player.get_node("AnimatedSprite2D") as AnimatedSprite2D
	sprite.stop()
	sprite.frame = 0
	var camera := Camera2D.new()
	root.add_child(camera)
	camera.position = room.global_position
	camera.zoom = Vector2(2, 2)
	camera.make_current()
	for minutes: int in [270, 390, 720, 1020, 1140, 1260, 0]:
		controller.call("_apply_world_time", minutes * 60000)
		await process_frame
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		var frame := root.get_texture().get_image()
		if frame == null or frame.save_png(output.path_join("%04d.png" % minutes)) != OK:
			push_error("Could not capture lighting frame")
			quit(1)
			return
	controller.call("_apply_world_time", 720 * 60000)
	for i in 20:
		await RenderingServer.frame_post_draw
	var times := PackedFloat64Array()
	var start := Time.get_ticks_usec()
	for i in 120:
		await RenderingServer.frame_post_draw
		var finish := Time.get_ticks_usec()
		times.append((finish - start) / 1000.0)
		start = finish
	times.sort()
	print("LIGHTING BENCH ", tag, " ", root.size, " adapter=", RenderingServer.get_video_adapter_name(), " method=", RenderingServer.get_current_rendering_method(), " median_ms=", times[60], " p95_ms=", times[113])
	if tag == "after":
		if not await _fixture(output, room, controller, player):
			quit(1)
			return
		if "--profile-lighting" in OS.get_cmdline_user_args():
			await _profile_shader(room)
	session.queue_free()
	await process_frame
	quit()



func _shot(output: String, label: String) -> Image:
	await process_frame
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	var frame := root.get_texture().get_image()
	if frame.save_png(output.path_join(label + ".png")) != OK:
		push_error("Could not save lighting capture: " + label)
		quit(1)
	return frame


func _fixture(output: String, room: Sprite2D, controller: Node, player: Node2D) -> bool:
	var renderer := room.get_node("../HomeWindowLightRenderer") as HomeWindowLightRenderer
	var frame := HomeWindowLightRenderer.texture_to_world(room)
	for sample: Array in [["inside", 245], ["edge", 258], ["outside", 308]]:
		player.global_position = frame * Vector2(sample[1], 356)
		await _shot(output, sample[0])
	player.global_position = frame * Vector2(244, 370)
	var clear := await _shot(output, "unblocked")
	# A visible test-only rectangular prop, 32x8 on the floor and 45 pixels tall.
	var box := AABB(Vector3(225, 325, 0), Vector3(32, 8, 45))
	renderer.static_occluders = [box]
	renderer.initialize(room, controller.lighting_profile, controller.PANE_TEXTURE_RECTS)
	controller._apply_world_time(721 * 60000)
	controller._apply_world_time(720 * 60000)
	var block := Node2D.new()
	room.get_parent().add_child(block)
	block.global_transform = frame
	var top := Polygon2D.new()
	top.polygon = PackedVector2Array([Vector2(225,280),Vector2(257,280),Vector2(257,288),Vector2(225,288)])
	top.color = Color("#575451")
	block.add_child(top)
	var front := Polygon2D.new()
	front.polygon = PackedVector2Array([Vector2(225,288),Vector2(257,288),Vector2(257,333),Vector2(225,333)])
	front.color = Color("#373437")
	block.add_child(front)
	var blocked := await _shot(output, "behind")
	# Use a second pair without the player covering floor or casting a shadow.
	player.global_position = frame * Vector2(315, 370)
	var blocked_floor := await _shot(output, "prop-shadow")
	var test_world := frame * Vector2(240, 355)
	var sample_pixel := Vector2i(root.canvas_transform * test_world)
	renderer.static_occluders = []
	renderer.initialize(room, controller.lighting_profile, controller.PANE_TEXTURE_RECTS)
	controller._apply_world_time(721 * 60000)
	controller._apply_world_time(720 * 60000)
	var clear_floor := await _shot(output, "prop-control")
	var dark := blocked_floor.get_pixelv(sample_pixel).get_luminance()
	var bright := clear_floor.get_pixelv(sample_pixel).get_luminance()
	print("GPU prop sample ", sample_pixel, " clear=", bright, " shadow=", dark)
	var casts_shadow := bright - dark >= 0.03 and blocked.get_data() != clear.get_data()
	if not casts_shadow:
		push_error("Rendered prop did not block the projected light")
	block.queue_free()
	player.global_position = frame * Vector2(235, 366)
	await process_frame
	return casts_shadow


## Whole-viewport GPU timestamps. Each ablation substitutes a neutral function
## result in memory. Differences include compiler elimination and do not add.
func _profile_shader(room: Sprite2D) -> void:
	var shader := (room.material as ShaderMaterial).shader
	var source := shader.code
	var include_path := "res://shaders/home_light_field.gdshaderinc"
	var original := source.replace('#include "%s"' % include_path, FileAccess.get_file_as_string(include_path))
	var viewport := root.get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(viewport, true)
	for label: String in ["full", "air_shaft", "pane_coverage", "window_coverage", "cast_shadow", "contact_shadow", "window_spill", "room_ambient", "full-repeat"]:
		if not label.begins_with("full"):
			var start := original.find(" " + label + "(")
			var left := original.find("{", start)
			var right := left + 1
			var depth := 1
			while depth > 0:
				match original[right]:
					"{": depth += 1
					"}": depth -= 1
				right += 1
			var neutral := "ambient_color.rgb" if label == "room_ambient" else "0.0"
			shader.code = original.left(left) + "{ return " + neutral + "; }" + original.substr(right)
		else:
			shader.code = original
		for i in 160:
			await RenderingServer.frame_post_draw
		var samples := PackedFloat64Array()
		for i in 100:
			await RenderingServer.frame_post_draw
			samples.append(RenderingServer.viewport_get_measured_render_time_gpu(viewport))
		samples.sort()
		print("GPU ABLATION ", label, " median_ms=", samples[50], " p95_ms=", samples[94])
	shader.code = source
