extends SceneTree
var failures := 0
var checks := 0
var game: Node
var session: CanvasLayer

func _init() -> void:
	if not ProjectSettings.globalize_path("user://").contains("/.codex-runtime-verify/"):
		ProjectSettings.set_setting("application/config/name","VeilComputerTest")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://"))

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, description: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(description)

func action(key: String) -> void:
	for pressed: bool in [true,false]:
		var event := InputEventAction.new()
		event.action = key
		event.pressed = pressed
		root.push_input(event,true)

func click(target: Control, twice := false) -> void:
	var destination := target.get_global_rect().get_center()
	var display: TextureRect = session._display
	var point := display.position + destination / Vector2(session.DESKTOP_SIZE) * display.size
	for i in 5:
		point += (destination-session.map_pointer(point))/Vector2(session.DESKTOP_SIZE)*display.size
	for pushed: bool in [true,false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.pressed = pushed
		event.double_click = twice and pushed
		event.position = point
		event.global_position = point
		root.push_input(event,true)
	await process_frame

func run() -> void:
	var gs := root.get_node("GameState")
	gs.reset_progress()
	game = load("res://scenes/game/game_root.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	var player: CharacterBody2D = game.get_node("player")
	player.global_position = Vector2(496,511)
	for i in 5:
		await physics_frame
	action("Interact")
	await process_frame
	var access := game.get_node("ComputerAccess")
	session = access.session
	check(is_instance_valid(session),"desk input opens session")
	if session == null:
		quit(1)
		return
	check(player.is_input_locked(),"modal owns Alex")
	access.open()
	check(access.get_child_count()==1,"one session")
	var desktop: Control = session.desktop
	await click(desktop._shortcuts.notepad,true)
	check(desktop.windows.has("notepad"),"curved display left-edge desktop shortcut")
	if desktop.windows.has("notepad"):
		var input: TextEdit = desktop.windows.notepad.content.get_node("Text")
		var key := InputEventKey.new()
		key.keycode = KEY_A
		key.unicode = 97
		key.pressed = true
		root.push_input(key,true)
		check(input.text=="a","text goes to focused editor")
	for id: String in ["computer","calculator","paint","bin","settings"]:
		desktop.open_app(id)
		check(desktop.windows.has(id),"open "+id)
	desktop._focus("paint")
	var canvas: Control = desktop.windows.paint.content.get_child(0)
	var blank: PackedByteArray = canvas._paper.get_data()
	await click(canvas)
	check(canvas._paper.get_data() != blank, "Paint records ink through the curved display")
	canvas.clear_page()
	check(canvas._paper.get_data() == blank,"Paint clears its bitmap")
	await click(desktop.windows.paint.title_bar.get_node("Minimize"))
	check(not desktop.windows.paint.visible and desktop._active != "paint","minimizing transfers focus")
	await click(desktop._tasks.paint)
	check(desktop.windows.paint.visible and desktop._active == "paint","taskbar restores window and focus")
	var calc: Node = desktop.windows.calculator.content.get_child(0)
	for key: String in ["4","×","5","="]:
		calc.press_key(key)
	check(calc._screen.text=="20","calculator multiplication")
	for key: String in ["÷","0","="]:
		calc.press_key(key)
	check(calc._screen.text=="Error","calculator division by zero")
	desktop._focus("settings")
	await click(desktop.windows.settings.title_bar.get_node("Close"))
	check(not desktop.windows.has("settings"),"mapped title-bar close")
	for id: String in desktop.windows.keys():
		desktop.close_app(id)
	await process_frame
	await click(desktop.find_child("Start",true,false))
	check(desktop._menu.visible,"Start menu at curved screen edge")
	action("ui_cancel")
	check(not desktop._menu.visible and is_instance_valid(session),"escape dismisses menu first")
	if DisplayServer.get_name()!="headless":
		await RenderingServer.frame_post_draw
		var im := root.get_texture().get_image()
		check(im.save_png(OS.get_environment("APPDATA").path_join("desktop.png"))==OK,"desktop framebuffer")
	action("ui_cancel")
	await process_frame
	await process_frame
	check(not player.is_input_locked() and access.session==null,"logoff restores house controls")
	print("RESULT computer ",checks," checks ",failures," failures")
	game.free()
	quit(int(failures>0))
