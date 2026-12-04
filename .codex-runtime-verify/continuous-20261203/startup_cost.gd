extends SceneTree
func _initialize() -> void:
	run.call_deferred()
func run() -> void:
	var game: Node = load("res://scenes/game/game_root.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	await physics_frame
	var door := "res://Assets/Textures/UI/Computer/Computer_Frame.png"
	var map := "res://scenes/computer/chapters/Home.tscn"
	print("HOUSE COST frame=",ResourceLoader.has_cached(door)," last_map=",ResourceLoader.has_cached(map)," static_bytes=",int(Performance.get_monitor(Performance.MEMORY_STATIC)))
	game.free()
	quit()
