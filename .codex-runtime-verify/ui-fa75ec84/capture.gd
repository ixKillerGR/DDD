extends SceneTree

## Render paired frames through the real door fade. Invoke with a fresh APPDATA,
## --windowed --disable-vsync --script and an optional absolute output folder after --.
const MINUTES := [0, 120, 269, 270, 271, 356, 390, 480, 510, 720, 1019, 1020, 1021, 1140, 1200, 1260, 1271, 1439, 1440]

func _init() -> void:
	ProjectSettings.set_setting("application/config/name", "VeilDoorLightingCapture")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://"))


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var output := ProjectSettings.globalize_path("user://captures")
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		output = args[0]
	if DirAccess.make_dir_recursive_absolute(output) != OK or DisplayServer.get_name() == "headless":
		push_error("Door lighting capture needs a graphical driver and a writable output directory.")
		quit(1)
		return
	var gs := root.get_node("GameState")
	gs.reset_progress()
	gs.mark_intro_phone_call_done()
	gs.mark_intro_phone_call_finished()
	gs.mark_intro_door_conversation_done()
	gs.set_player_location_in_environment(Vector2(781, 716), "environment_a", "home")
	var session: Node = load("res://scenes/game/game_root.tscn").instantiate()
	root.add_child(session)
	current_scene = session
	var room := get_first_node_in_group("home_room_art") as Sprite2D
	var door := session.find_child("Exit_Door", true, false)
	var player := session.get_node("player") as Node2D
	await process_frame
	gs.set_physics_process(false) # Freeze normal ticks, keep GameState's debug adjustment active.
	player.set_physics_process(false)
	var camera := Camera2D.new()
	root.add_child(camera)
	camera.position = room.global_position
	camera.zoom = Vector2(2, 2)
	camera.make_current()
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920,1080)
	root.content_scale_size = root.size
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	var failed := false
	await door._open_door_view()
	var ui = door._door_view_ui
	ui._reveal_perspective_choices()
	await create_timer(1.0).timeout
	for minute: int in [720, 0]:
		gs.adjust_debug_world_time(minute * 60000 - gs.world_time_milliseconds)
		await process_frame
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		var frame := root.get_texture().get_image()
		frame.resize(960,540,Image.INTERPOLATE_LANCZOS)
		failed = failed or frame.save_png(output.path_join("%d.png" % minute)) != OK
		print("time ", minute, " interface tint ", ui.perspective_choices.modulate)
	var at_close: int = gs.world_time_milliseconds
	await door._close_door_view()
	failed = failed or gs.world_time_milliseconds != at_close or door._door_view_open
	print("CAPTURE ", "FAIL" if failed else "PASS", " ", output)
	session.queue_free()
	await process_frame
	quit(int(failed))

