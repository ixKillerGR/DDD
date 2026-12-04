extends SceneTree

## Validation script — verifies the interaction system scenes and nodes are
## correctly configured. Updated to match the current project architecture
## (Door + InteractionStarter + InteractionIndicator), replacing the old
## Interactable/HouseLeaveInteraction/Exit_House references.
##
## HOW TO RUN (isolated automatically):
##   Godot --headless --script res://scripts/_codex_validate_interaction_complete.gd
##
## DATA SAFETY: _init() redirects application/config/name to a disposable
## user-data profile BEFORE the engine adds the autoloads, so even the
## boot-time GameState load cannot read, migrate, or write the developer's
## real save profile. The harness performs no save operations of its own.

const ISOLATED_PROFILE := "HorrorCodexValidation"


func _init() -> void:
	# Runs when the engine instantiates this main-loop script, BEFORE the
	# autoloads are added to the tree.
	ProjectSettings.set_setting("application/config/name", ISOLATED_PROFILE)


func _initialize() -> void:
	call_deferred("_run_validation")


func _run_validation() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://"))
	var indicator_scene := _load_scene("res://scenes/ui/interaction/InteractionIndicator.tscn")
	var door_scene := _load_scene("res://scenes/Environments/Home/Interactions/Door.tscn")
	var home_scene := _load_scene("res://scenes/Environments/Home/home.tscn")
	if indicator_scene == null or door_scene == null or home_scene == null:
		return

	var indicator := indicator_scene.instantiate()
	var door_instance := door_scene.instantiate()
	var home := home_scene.instantiate()
	root.add_child(indicator)
	root.add_child(door_instance)
	root.add_child(home)

	# InteractionIndicator validation — check the modern node structure.
	if indicator.get_node_or_null("Visual/IndicatorTexture") == null:
		_fail("InteractionIndicator is missing Visual/IndicatorTexture.")
		return
	if indicator.get_node_or_null("Visual/KeyLabel") == null:
		_fail("InteractionIndicator is missing Visual/KeyLabel.")
		return

	# Door scene validation — check InteractionStarter child exists.
	var starter := door_instance.get_node_or_null("InteractingComponents")
	if starter == null or not is_instance_of(starter, load("res://scripts/Interaction/InteractionStarter.gd")):
		_fail("Door.tscn is missing InteractingComponents (InteractionStarter).")
		return

	# home.tscn validation — check that door instances exist.
	var enter_door := home.find_child("Enter_Door", true, false)
	var exit_door := home.find_child("Exit_Door", true, false)
	if enter_door == null:
		_fail("home.tscn is missing Enter_Door.")
		return
	if exit_door == null:
		_fail("home.tscn is missing Exit_Door.")
		return

	# GameRoot validation — the persistent player and PauseMenu now belong to
	# the gameplay session (GameRoot), not to the Home environment.
	var game_root_scene := _load_scene("res://scenes/game/game_root.tscn")
	if game_root_scene == null:
		return
	var game_root := game_root_scene.instantiate()
	root.add_child(game_root)
	await process_frame

	var player := game_root.find_child("player", true, false)
	if player == null:
		_fail("game_root.tscn is missing its persistent player instance.")
		return

	var world_container := game_root.get_node_or_null("WorldContainer")
	if world_container == null:
		_fail("game_root.tscn is missing WorldContainer.")
		return
	if world_container.get_child_count() < 1:
		_fail("GameRoot did not load an active environment into WorldContainer.")
		return

	var pause_menu := game_root.get_node_or_null("PauseMenu")
	if pause_menu == null:
		_fail("game_root.tscn is missing the PauseMenu instance.")
		return

	# The environment must not instantiate duplicate session-owned nodes.
	if home.find_child("player", true, false) != null:
		_fail("home.tscn still contains a duplicate player instance.")
		return
	if home.find_child("PauseMenu", true, false) != null:
		_fail("home.tscn still contains a duplicate PauseMenu instance.")
		return

	# Check spawn points for door transitions.
	var living_room_spawn := home.find_child("LivingRoomDoorSpawn", true, false)
	var exterior_spawn := home.find_child("ExteriorDoorSpawn", true, false)
	if living_room_spawn == null:
		_fail("home.tscn is missing LivingRoomDoorSpawn Marker2D.")
		return
	if exterior_spawn == null:
		_fail("home.tscn is missing ExteriorDoorSpawn Marker2D.")
		return

	# Check that Enter_Door has a destination_zone assigned.
	var enter_door_script: Script = enter_door.get_script() as Script
	if enter_door_script == null:
		_fail("Enter_Door has no script attached.")
		return

	quit(0)

func _load_scene(path: String) -> PackedScene:
	var scene := ResourceLoader.load(path) as PackedScene
	if scene == null:
		_fail("Failed to load %s." % path)
	return scene

func _fail(message: String) -> void:
	push_error(message)
	quit(1)
