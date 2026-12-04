extends SceneTree

## Test harness for the interaction indicator at the Exit_Door in the Home
## environment. Loads game_root.tscn (which loads home.tscn as the active
## environment and owns the persistent player as a session child),
## teleports the player into the door's interaction range, then prints the
## indicator's live state (visibility, scale, size, position) so a run can
## verify zoom compensation end-to-end.
##
## Updated for the GameRoot architecture: the player belongs to the gameplay
## session (GameRoot), not to the Home environment.
##
## HOW TO RUN (isolated automatically):
##   Godot --headless --script res://tests/indicator_door_test.gd
##
## DATA SAFETY: _init() redirects application/config/name to a disposable
## user-data profile BEFORE the engine adds the autoloads, so even the
## boot-time GameState load cannot read, migrate, or write the developer's
## real save. This was previously an `extends Node` scene test
## (res://tests/indicator_door_test.tscn); a scene is instantiated AFTER the
## autoloads, which is too late for any isolation — see
## tests/diagnostic_scene_guard.gd.

const ISOLATED_PROFILE := "HorrorIndicatorDoorTest"

## Deliberately NOT preloaded: under `--script` runs the entry script compiles
## BEFORE the autoload identifiers exist, and a parse-time pull of
## game_root.gd (which references GameState/AudioManager) would poison the
## script cache for the whole run (see transition_signal_test.gd's note).
const GAME_ROOT_SCENE_PATH := "res://scenes/game/game_root.tscn"

## The Exit_Door's current interaction zone is an explicit world rect
## (723,454 .. 762,459) across the LivingRoom doorway; its player-origin
## overlap band is ~y 440.6 .. ~449.6 at this x. This spot stands the player
## squarely on the doorstep strip.
const DOOR_APPROACH_POSITION: Vector2 = Vector2(742.5, 445.0)


func _init() -> void:
	# Runs when the engine instantiates this main-loop script, BEFORE the
	# autoloads are added to the tree.
	ProjectSettings.set_setting("application/config/name", ISOLATED_PROFILE)


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://"))

	var game_state: Node = root.get_node_or_null("GameState")
	if game_state == null:
		print("TEST: GameState autoload missing")
		quit(1)
		return

	# The exit door presents its normal interaction only once the opening
	# mission is complete; seed the documented milestones (the real
	# progression path) so this diagnostic observes the post-mission door.
	game_state.call("mark_intro_phone_call_done")
	game_state.call("mark_intro_door_conversation_done")

	var game_root: Node = (load(GAME_ROOT_SCENE_PATH) as PackedScene).instantiate()
	root.add_child(game_root)

	# Let the scene (player, camera, indicators) finish _ready first.
	await process_frame
	await process_frame

	var player: Node2D = game_root.find_child("player", true, false) as Node2D
	if player == null:
		print("TEST: player not found")
		quit(0)
		return

	player.global_position = DOOR_APPROACH_POSITION

	# Give the Area2D a physics frame to register the overlap and the
	# indicator's entrance tween a moment to finish.
	await create_timer(0.8).timeout

	var camera: Camera2D = player.get_node_or_null("Camera2D") as Camera2D
	if camera != null:
		print("TEST camera zoom: ", camera.zoom)

	var exit_door: Node = game_root.find_child("Exit_Door", true, false)
	if exit_door == null:
		print("TEST: Exit_Door not found")
		quit(0)
		return

	var starter: Node = exit_door.get_node_or_null("InteractingComponents")
	if starter == null:
		print("TEST: InteractingComponents not found on Exit_Door")
		quit(0)
		return

	var indicator: Node = starter.get_node_or_null("InteractionIndicator")
	if indicator == null:
		print("TEST: InteractionIndicator not instanced on the starter")
		quit(0)
		return

	var visual: Control = indicator.get_node_or_null("Visual") as Control
	var prompt: Node = exit_door.get("_prompt")
	print("TEST player position: ", player.global_position)
	print("TEST indicator node scale: ", (indicator as Node2D).scale)
	print("TEST indicator global position: ", (indicator as Node2D).global_position)
	print("TEST visual visible: ", visual.visible)
	print("TEST visual size (screen px): ", visual.size)
	print("TEST visual scale: ", visual.scale)
	# PROMPT_LIST-style doors draw the corner options list instead of the
	# floating key indicator; report which surface is actually presenting.
	print("TEST prompt_list present: ", prompt != null)
	if prompt != null:
		print("TEST prompt_list visible: ", prompt.call("is_showing"))

	quit(0)
