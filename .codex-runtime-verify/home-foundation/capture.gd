extends SceneTree

func _init() -> void:
	ProjectSettings.set_setting("application/config/name", "VeilHomeArtReview")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://"))

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var gs := root.get_node("GameState")
	gs.reset_progress()
	gs.mark_intro_phone_call_done()
	gs.mark_intro_phone_call_finished()
	gs.mark_intro_door_conversation_done()
	gs.set_player_location_in_environment(Vector2(597, 582), "environment_a", "home")
	var game: Node = load("res://scenes/game/game_root.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	var player := game.get_node("player") as CharacterBody2D
	gs.adjust_debug_world_time(720*60000-gs.world_time_milliseconds)
	var points := {"environment_a":Vector2(597,582),"home.kitchen":Vector2(4901,-2165),
		"home.bathroom":Vector2(2867,-2165),"home.alex_bedroom":Vector2(640,-2165),"home.upstairs_hallway":Vector2(636,-363)}
	for id: String in points:
		player.global_position = points[id]
		gs.set_player_location(player.global_position,id)
		for frame in 10:
			await physics_frame
		await RenderingServer.frame_post_draw
		var im := root.get_texture().get_image()
		print("FRAME ",id," ",im.get_size()," center ",player.get_node("Camera2D").get_screen_center_position())
		im.save_png("res://.codex-runtime-verify/home-foundation/"+id+".png")
	game.free()
	quit()

