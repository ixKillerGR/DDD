extends Control

signal return_requested
signal completed
const Player := preload("res://scripts/computer/chapters/ChapterPlayer.gd")
const InteriorPuzzle := preload("res://scripts/computer/chapters/InteriorPuzzle.gd")
const LEVELS := [
	preload("res://scenes/computer/chapters/SomewhereElse.tscn"),
	preload("res://scenes/computer/chapters/TheInterior.tscn"),
	preload("res://scenes/computer/chapters/TheStreets.tscn"),
	preload("res://scenes/computer/chapters/ResidentialArea.tscn"),
	preload("res://scenes/computer/chapters/Home.tscn")
]
const TITLES := ["Somewhere Else", "The Interior", "The Streets", "The Residential Area", "Home"]
const OBJECTIVES := [&"somewhere_else_exit",&"interior_exit",&"streets_exit",&"residential_exit",&"brumby_recognition"]
const RECOGNITION := "...Is your last name... Brumby?"
const CHAPTER_ONE_EXIT_HALF_EXTENT := Vector2(36, 29)
const CHAPTER_ONE_GUIDANCE := "Somewhere Else  ·  Follow the path"
const CHAPTER_ONE_EXIT_HINT := "Press E to continue"
var day: int
var field := SubViewport.new()
var level: Node2D
var interior: InteriorPuzzle
var _interior_save_failed := false
var player := Player.new()
var watcher: Sprite2D
var message := Label.new()
var final_approach := false
var recognized := false
var finished := false
var _grid := AStarGrid2D.new()
var _route := PackedVector2Array()
var _repath := 0.0

func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	field.world_2d = World2D.new()
	field.disable_3d = true
	field.size = Vector2i(320,240)
	field.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	add_child(field)
	level = LEVELS[day-1].instantiate()
	field.add_child(level)
	player.position = level.get_node("Arrival").position
	level.get_node("Actors").add_child(player)
	if day == 2:
		interior = level as InteriorPuzzle
		player.push_callback = interior.push_crate
	var camera := Camera2D.new()
	camera.limit_left = 0
	camera.limit_top = 0
	camera.limit_right = 704
	camera.limit_bottom = 432
	player.add_child(camera)
	if day == 1:
		camera.make_current()
		camera.reset_smoothing()
		camera.force_update_scroll()
	var display := TextureRect.new()
	display.texture = field.get_texture()
	display.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	display.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(display)
	display.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	if day >= 3:
		watcher = Sprite2D.new()
		watcher.texture = preload("res://Assets/Textures/SecretGame/Watcher.png")
		watcher.offset.y = -18
		watcher.position = level.get_node("WatcherStart").position
		level.get_node("Actors").add_child(watcher)
	if day == 4:
		_build_navigation()
	message.mouse_filter = Control.MOUSE_FILTER_IGNORE
	message.add_theme_color_override("font_shadow_color", Color.BLACK)
	message.add_theme_constant_override("shadow_outline_size", 4)
	add_child(message)
	message.position = Vector2(14,8)
	message.text = CHAPTER_ONE_GUIDANCE if day == 1 else TITLES[day-1]
	var stream := AudioManager.get_chapter_ambience(day)
	if stream != null:
		var ambience := AudioStreamPlayer.new()
		ambience.stream = stream
		ambience.bus = AudioManager.MUSIC_BUS
		add_child(ambience)
		ambience.play()
		visibility_changed.connect(func(): ambience.stream_paused = not is_visible_in_tree())

func _build_navigation() -> void:
	_grid.region = Rect2i(0,0,44,27)
	_grid.cell_size = Vector2(16,16)
	_grid.offset = Vector2(8,8)
	_grid.diagonal_mode = AStarGrid2D.DIAGONAL_MODE_ONLY_IF_NO_OBSTACLES
	_grid.update()
	for shape: CollisionShape2D in level.get_node("Barriers").get_children():
		var extent: Vector2 = shape.shape.size
		var rect := Rect2(shape.position-extent/2,extent).grow(7)
		for x in range(maxi(0,floori(rect.position.x/16)),mini(44,ceili(rect.end.x/16))):
			for y in range(maxi(0,floori(rect.position.y/16)),mini(27,ceili(rect.end.y/16))):
				if rect.has_point(_grid.get_point_position(Vector2i(x,y))):
					_grid.set_point_solid(Vector2i(x,y))

func route(event: InputEvent) -> void:
	if finished:
		return
	if event.is_action_pressed("ui_cancel"):
		player.stop()
		return_requested.emit()
		return
	if final_approach:
		if recognized and event.is_action_pressed("Interact"):
			resolve_objective(&"brumby_recognition")
		return
	if day == 2:
		if event is InputEventKey and event.physical_keycode == KEY_R and event.pressed and not event.echo:
			_interior_save_failed = false
			interior.reset_puzzle(player)
			return
		if event.is_action_pressed("Interact"):
			if interior.at_exit(player):
				_interior_save_failed = not resolve_objective(&"interior_exit")
			return
	if day == 1 and event.is_action_pressed("Interact"):
		resolve_objective(&"somewhere_else_exit")
		return
	player.route(event)
	if day == 5 and event.is_action_pressed("Interact") and _at_door():
		player.stop()
		final_approach = true

func _at_chapter_one_exit() -> bool:
	var destination := level.get_node_or_null("Exit") as Marker2D
	if destination == null:
		return false
	# Cover the full terminal paving width and the eastern collision boundary.
	# A radial check left the corners and the far edge outside interaction range.
	var offset := (player.global_position - destination.global_position).abs()
	return offset.x <= CHAPTER_ONE_EXIT_HALF_EXTENT.x and offset.y <= CHAPTER_ONE_EXIT_HALF_EXTENT.y

func _at_door() -> bool:
	return player.position.distance_to(level.get_node("Entrance").position) <= 21

func _physics_process(delta: float) -> void:
	if finished:
		return
	if day == 1:
		var hint := CHAPTER_ONE_EXIT_HINT if _at_chapter_one_exit() else CHAPTER_ONE_GUIDANCE
		if message.text != hint:
			message.text = hint
		return
	if day == 2:
		var hint: String
		if interior.at_exit(player):
			hint = "Could not save. Press E to retry." if _interior_save_failed else "Press E to continue"
		else:
			_interior_save_failed = false
			hint = "Passage open  ·  Find the exit  ·  R: Reset" if interior.solved else "Push crates onto plates  %d/2  ·  R: Reset" % interior.plate_count()
		if message.text != hint:
			message.text = hint
		return
	if not is_instance_valid(watcher):
		return
	if day == 4:
		_pursue(delta)
	elif day == 5:
		if not final_approach:
			message.text = "Interact   ·   Front door" if _at_door() else TITLES[4]
		elif not recognized:
			watcher.position = watcher.position.move_toward(player.position, 62 * delta)
			if watcher.position.distance_to(player.position) <= 17:
				recognized = true
				message.text = RECOGNITION

func _pursue(delta: float) -> void:
	_repath -= delta
	if watcher.position.distance_to(player.position) <= 14:
		return
	if _repath <= 0:
		_repath = 0.35
		var start := Vector2i(watcher.position / 16)
		var goal := Vector2i(player.position / 16)
		if not _grid.is_point_solid(start) and not _grid.is_point_solid(goal):
			_route = _grid.get_point_path(start,goal)
			if _route.size() > 1:
				_route.remove_at(0)
	if not _route.is_empty():
		watcher.position = watcher.position.move_toward(_route[0], 53 * delta)
		if watcher.position.is_equal_approx(_route[0]):
			_route.remove_at(0)

# Only an authored chapter objective or the final conversation may call this.
func resolve_objective(objective: StringName) -> bool:
	if finished or objective != OBJECTIVES[day-1] or (day == 5 and not recognized):
		return false
	if day == 1 and (not is_visible_in_tree() or not can_process() or not _at_chapter_one_exit()):
		return false
	if day == 2 and (not is_visible_in_tree() or not can_process() or not interior.at_exit(player)):
		return false
	if not GameState.commit_campaign(GameState.campaign.complete.bind(day)):
		return false
	finished = true
	player.stop()
	player.set_physics_process(false)
	completed.emit()
	return true
