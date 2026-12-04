extends SceneTree

## Runs through GameRoot with a profile selected before autoload initialization.
## Godot --headless --fixed-fps 60 --script res://tests/home_environment_test.gd
const GAME := "res://scenes/game/game_root.tscn"
const DIRECTIONS := [&"left", &"right", &"up", &"down"]
var game: Node
var player: CharacterBody2D
var state: Node
var checks := 0
var failures := 0
var presses := 0
var transitions := 0


func _init() -> void:
	ProjectSettings.set_setting("application/config/name", "VeilHomeEnvironmentTest")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://"))


func _initialize() -> void:
	run.call_deferred()


func check(value: bool, message: String) -> void:
	checks += 1
	if not value:
		failures += 1
		push_error("HOME FOUNDATION: " + message)


func frames(count: int) -> void:
	for tick in count:
		await physics_frame


func boot() -> void:
	game = load(GAME).instantiate()
	root.add_child(game)
	current_scene = game
	player = game.get_node("player")
	await frames(4)


func run() -> void:
	state = root.get_node("GameState")
	state.reset_progress()
	await boot()
	var living := get_first_node_in_group("home_room_art").get_parent() as Node2D
	var kitchen := living.get_parent().get_node("🍳 Kitchen") as Node2D
	var hall := living.get_parent().get_node("🪜 Upstairs") as Node2D
	var bath := living.get_parent().get_node("🚿 Bathroom") as Node2D
	var bed := living.get_parent().get_node("AlexBedroom") as Node2D
	var home := living.get_parent().get_parent()
	check(home.find_child("PlaceHolders",true,false)==null,"obsolete hierarchy removed")
	var valid_shapes := true
	for shape: CollisionShape2D in home.find_children("*","CollisionShape2D",true,false):
		valid_shapes = valid_shapes and shape.shape != null and shape.get_parent() is CollisionObject2D
	check(valid_shapes,"every Home collision shape has a shape and physics owner")
	check(state.current_zone_id == "environment_a" and state.current_environment_id == "home", "new game boots in living room")
	await walk_to(Vector2(597, 537))
	await walk_to(Vector2(496, 537))
	await walk_to(Vector2(496, 511))
	await use_anchor(living.find_child("Computer_Area", true, false))
	await bump("up", Vector2(496, 502), "desk")
	await walk_to(Vector2(496, 565))
	await walk_to(Vector2(795, 565))
	await cross(living.get_node("ToKitchen"), "right")
	await verify_room(kitchen, ["Counter","Refrigerator"])
	await walk_to(kitchen.to_global(Vector2(48,312)))
	await cross(kitchen.get_node("ToLivingRoom"), "left")
	await walk_to(Vector2(799, 596))
	await walk_to(Vector2(489, 596))
	await bump("left",Vector2(476,596),"downstairs stair side rail")
	check(state.current_zone_id=="environment_a","walking into the stair side does not transfer floors")
	await walk_to(Vector2(476, 630))
	await walk_to(Vector2(407, 630))
	await cross(living.get_node("ToUpstairs"), "up")
	await walk_to(hall.to_global(Vector2(140,416)))
	await walk_to(hall.to_global(Vector2(140,450)))
	await bump("left",hall.to_global(Vector2(122,450)),"upstairs stair side rail")
	check(state.current_zone_id=="home.upstairs_hallway","upper side rail guards the stair opening")
	await walk_to(hall.to_global(Vector2(122,400)))
	await verify_room(hall, ["Console"])
	await walk_to(hall.to_global(Vector2(45,319)))
	await cross(hall.get_node("ToBedroom"), "up")
	await verify_room(bed, ["Bookcase","Nightstand","Bed"])
	await walk_to(bed.to_global(Vector2(438,320)))
	await walk_to(bed.get_node("BedInteraction/Approach").global_position)
	await use_anchor(bed.get_node("BedInteraction"))
	await walk_to(bed.to_global(Vector2(438,336)))
	await walk_to(bed.to_global(Vector2(43,336)))
	await cross(bed.get_node("ToHallway"), "down")
	await walk_to(hall.to_global(Vector2(45,311)))
	await walk_to(hall.to_global(Vector2(432,311)))
	await cross(hall.get_node("ToBathroom"), "up")
	await verify_room(bath, ["Tub","Toilet","Basin"])
	await walk_to(bath.to_global(Vector2(435,331)))
	await cross(bath.get_node("ToHallway"), "down")
	await walk_to(hall.to_global(Vector2(432,322)))
	await walk_to(hall.to_global(Vector2(59,322)))
	await cross(hall.get_node("ToLivingRoom"), "down")
	check(transitions == 8, "all eight interior crossings completed")
	await check_legacy_interactions(living)
	await check_reload()
	await check_older_living_room_positions()
	print("HOME ENVIRONMENT ",checks," checks, ",failures," failures")
	for action: StringName in DIRECTIONS:
		Input.action_release(action)
	game.free()
	await process_frame
	quit(int(failures > 0))


func walk_to(target: Vector2) -> void:
	# Tests use clear, axis-aligned waypoints and the actual movement controller.
	for axis in 2:
		var difference := target[axis] - player.global_position[axis]
		if absf(difference) < 3.0:
			continue
		var direction: StringName = DIRECTIONS[axis*2 + int(difference > 0)]
		Input.action_press(direction)
		for tick in 280:
			if (target[axis] - player.global_position[axis]) * signf(difference) <= 2.6:
				break
			await physics_frame
		Input.action_release(direction)
		await frames(5)
	check(player.global_position.distance_to(target) < 8, "walk to %s, actual %s" % [target,player.global_position])


func cross(trigger: Area2D, action: StringName) -> void:
	var marker := trigger.get_node(trigger.destination_marker_path) as Marker2D
	var expected: String = trigger.destination_zone.zone_id
	var before := transitions
	trigger.transition_finished.connect(_count_transition, CONNECT_ONE_SHOT)
	Input.action_press(action)
	for tick in 180:
		await physics_frame
		if player.is_input_locked():
			break
	Input.action_release(action)
	check(player.is_input_locked(), "%s acquired travel lock" % trigger.get_path())
	for tick in 480:
		await physics_frame
		if transitions > before:
			break
	await frames(4)
	check(transitions == before+1 and not player.is_input_locked(), "travel completes once and releases control")
	check(state.current_zone_id == expected and state.current_environment_id == "home","saved destination zone "+expected)
	check(player.global_position.distance_to(marker.global_position)<1, "arrives at "+str(marker.get_path()))
	check(not overlap_solid(player.global_position), "clear arrival footprint in "+expected)
	var camera := player.get_node("Camera2D") as Camera2D
	check(camera.limit_left == trigger.destination_zone.camera_limit_left and camera.limit_bottom == trigger.destination_zone.camera_limit_bottom, "camera limits on arrival in "+expected)
	print("ROUTE ",trigger.name," -> ",expected," at ",player.global_position)


func _count_transition(_body: Node2D) -> void:
	transitions += 1


func overlap_solid(feet: Vector2) -> bool:
	var body_shape := player.get_node("CollisionShape2D") as CollisionShape2D
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = body_shape.shape
	query.transform = Transform2D(0,feet + body_shape.position)
	query.collision_mask = player.collision_mask
	query.exclude = [player.get_rid()]
	return not player.get_world_2d().direct_space_state.intersect_shape(query,1).is_empty()


func bump(direction: StringName, expected: Vector2, label: String) -> void:
	Input.action_press(direction)
	await frames(30)
	Input.action_release(direction)
	await frames(3)
	check(player.global_position.distance_to(expected)<7 and not overlap_solid(player.global_position), label+" stops Alex at its visible footprint, actual "+str(player.global_position))


func verify_room(room: Node2D, props: Array) -> void:
	var bg := room.get_node("Background") as Sprite2D
	check(bg.texture.get_size()==Vector2(500,500) and bg.texture_filter==CanvasItem.TEXTURE_FILTER_NEAREST,room.name+" artwork")
	# Approach each wall-side fixture from a continuous clear cross-room path.
	await walk_to(Vector2(player.global_position.x,room.global_position.y+319))
	for prop_name: String in props:
		var shape := room.get_node(prop_name+"/Footprint") as CollisionShape2D
		var box := shape.shape.get_rect()
		var front := shape.to_global(Vector2(0,box.end.y)) + Vector2(0,8)
		await walk_to(Vector2(front.x,room.global_position.y+319))
		await walk_to(front+Vector2(0,12))
		await bump("up",front,prop_name)
		await walk_to(Vector2(front.x,room.global_position.y+319))
	# Probe the entire perimeter with Alex's live physics shape, including corners.
	var sealed := true
	for x in range(0,501,8):
		sealed = sealed and overlap_solid(room.to_global(Vector2(x,208))) and overlap_solid(room.to_global(Vector2(x,485)))
	for y in range(210,481,8):
		sealed = sealed and overlap_solid(room.to_global(Vector2(0,y))) and overlap_solid(room.to_global(Vector2(500,y)))
	check(sealed, room.name+" has a continuous solid perimeter")


func press_interact() -> void:
	var event := InputEventAction.new()
	event.action = &"Interact"
	event.pressed = true
	root.push_input(event,true)
	event = event.duplicate()
	event.pressed = false
	root.push_input(event,true)
	await frames(2)


func use_anchor(anchor: Node) -> void:
	var before := presses
	anchor.interacted.connect(func(): presses += 1, CONNECT_ONE_SHOT)
	check(anchor.get_node("InteractRange").overlaps_body(player),"reachable "+str(anchor.get_path()))
	await press_interact()
	check(presses == before+1, "Interact emitted once at "+str(anchor.get_path()))
	if anchor.name == "Computer_Area":
		game.get_node("ComputerAccess").close()
	elif anchor.name == "BedInteraction":
		var ui: Node = game.get_node("HomeVisitors").dialogue
		if is_instance_valid(ui):
			ui.close_dialogue()
	await frames(45)


func check_legacy_interactions(living: Node2D) -> void:
	var phone := living.find_child("* Phone",true,false)
	await walk_to(Vector2(607,622))
	await walk_to(Vector2(815,622))
	await walk_to(Vector2(815,485))
	check(phone.get_node("InteractingComponents/InteractRange").overlaps_body(player),"old phone reachable on foot")
	await press_interact()
	check(is_instance_valid(phone._choice_ui),"ringing phone opens its existing choice")
	if is_instance_valid(phone._choice_ui):
		await frames(60)
		phone._choice_ui.choice_selected.emit(1,"No")
		phone._choice_ui.dialogue_finished.emit()
	await frames(45)
	# Use the same milestone fixture as the existing post-mission door tests.
	state.mark_intro_phone_call_done()
	state.mark_intro_phone_call_finished()
	state.mark_intro_door_conversation_done()
	game.free()
	await process_frame
	await boot()
	var exit_door := game.find_child("Exit_Door",true,false)
	await walk_to(Vector2(781,512))
	await walk_to(Vector2(781,733))
	await press_interact()
	await frames(140)
	check(is_instance_valid(exit_door._door_view_ui),"living-room exit opens its perspective view from the doorstep")
	if is_instance_valid(exit_door._door_view_ui):
		exit_door._on_door_view_choice(0,"EXIT")
		await frames(280)
	check(state.current_zone_id=="environment_b" and player.global_position.distance_to(Vector2(1046,3939))<2,"existing EXIT choice uses exterior spawn")
	var enter_door := game.find_child("Enter_Door",true,false)
	var starter := enter_door.get_node("InteractingComponents") as Node2D
	await walk_to(starter.global_position)
	check(enter_door._prompt.is_showing(),"exterior approach displays the numbered entry choices")
	var confirm := InputEventKey.new()
	confirm.physical_keycode = KEY_1
	confirm.keycode = KEY_1
	confirm.pressed = true
	root.push_input(confirm,true)
	await frames(260)
	check(state.current_zone_id=="environment_a" and player.global_position.distance_to(Vector2(597,582))<2,"exterior ENTER restores living-room spawn")


func check_reload() -> void:
	var destinations := { "home.kitchen": Vector2(4751,-2140), "home.bathroom": Vector2(2707,-2130),
		"home.alex_bedroom": Vector2(640,-2135), "home.upstairs_hallway": Vector2(620,-333) }
	for zone: String in destinations:
		state.set_player_location_in_environment(destinations[zone],zone,"home")
		game.free()
		await process_frame
		state.load_game()
		await boot()
		check(state.current_zone_id==zone and player.global_position.distance_to(destinations[zone])<1 and not overlap_solid(player.global_position),"reload Home in "+zone)


func check_older_living_room_positions() -> void:
	var safe := Vector2(597,582)
	for saved: Vector2 in [Vector2(406,520),Vector2(496,481),Vector2(459,595),
			Vector2(407,590),Vector2(826,563),Vector2(788,660)]:
		state.set_player_location_in_environment(saved,"environment_a","home")
		game.free()
		await process_frame
		state.load_game()
		await boot()
		var expected := saved if saved == Vector2(788,660) else safe
		check(player.global_position.distance_to(expected)<1 and not player.is_input_locked()
				and not overlap_solid(player.global_position), "restore former living-room floor at "+str(saved))
		check(state.current_zone_id=="environment_a" and state.player_position==player.global_position,
				"restored position and Home state agree")

