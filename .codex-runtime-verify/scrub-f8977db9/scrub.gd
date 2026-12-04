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
	var door := game.find_child("Exit_Door",true,false)
	check(settings.bind_key("debug_time_up",0,KEY_KP_ADD),"bind up")
	check(settings.bind_key("debug_time_down",0,KEY_KP_SUBTRACT),"bind down")
	for mode in ["room","door"]:
		var ui: Node
		if mode=="door":
			await door._open_door_view()
			ui=door._door_view_ui
			ui._reveal_perspective_choices()
			await create_timer(0.8).timeout
		gs.adjust_debug_world_time(5*3600000-gs.world_time_milliseconds)
		for direction: int in [1,-1]:
			await physics_frame
			var start: int=gs.world_time_milliseconds
			var mat: ShaderMaterial=room.material
			var before: Color=mat.get_shader_parameter("ambient_color")
			var old_tint: Color=ui.perspective_choices.modulate if ui else Color.WHITE
			var key:=InputEventKey.new()
			key.physical_keycode=KEY_KP_ADD if direction==1 else KEY_KP_SUBTRACT
			key.pressed=true
			Input.parse_input_event(key)
			Input.flush_buffered_events()
			for tick in 15:
				await physics_frame
			key.pressed=false
			Input.parse_input_event(key)
			Input.flush_buffered_events()
			var delta_ms: int=gs.world_time_milliseconds-start
			print(mode," ",direction," change ",delta_ms)
			var expected := 2253750 if direction==1 else -2250000
			check(absi(delta_ms-expected)<5,"held rate")
			check(before!=mat.get_shader_parameter("ambient_color"),"live room light")
			if ui:
				var view: ShaderMaterial=ui.perspective_environment.material
				for uniform in ["ambient_color","ray_shear","shadow_strength"]:
					check(view.get_shader_parameter(uniform)==mat.get_shader_parameter(uniform),uniform)
				check(door._door_view_open and ui.perspective_choices.visible and old_tint!=ui.perspective_choices.modulate and ui._perspective_outline.self_modulate==ui.perspective_choices.modulate,"open UI tint follows time")
	print("checks ",checks," failures ",failed)
	quit(int(failed!=0))
