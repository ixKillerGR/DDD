extends SceneTree
func _init() -> void:
	ProjectSettings.set_setting("application/config/name","VeilHomeLegacyTest")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://"))
func _initialize() -> void: run.call_deferred()
func run() -> void:
	var gs := root.get_node("GameState")
	gs.reset_progress()
	for where: Vector2 in [Vector2(406,520),Vector2(496,481),Vector2(459,595),Vector2(788,660)]:
		gs.set_player_location_in_environment(where,"environment_a","home")
		var game: Node = load("res://scenes/game/game_root.tscn").instantiate()
		root.add_child(game)
		current_scene=game
		var player: CharacterBody2D=game.get_node("player")
		for i in 10: await physics_frame
		var pos:=player.global_position
		Input.action_press("down")
		for i in 30: await physics_frame
		Input.action_release("down")
		print("OLD ",where," boot ",pos," walk ",player.global_position," zone ",gs.current_zone_id)
		game.free()
		await process_frame
	quit()

