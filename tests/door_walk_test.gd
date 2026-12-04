extends SceneTree

## Diagnostic: loads game_root.tscn (which loads home.tscn as the active
## environment and owns the persistent player as a session child), then
## simulates a REAL walk toward the Exit_Door doorway using
## Input.action_press (identical to the player pressing the key), and prints
## the player, door starter, and indicator state so we can see exactly
## whether the prompt appears during a genuine walk.
##
## Updated for the GameRoot architecture: the player belongs to the gameplay
## session (GameRoot), not to the Home environment.
##
## HOW TO RUN (isolated automatically):
##   Godot --headless --script res://tests/door_walk_test.gd
##
## DATA SAFETY: _init() redirects application/config/name to a disposable
## user-data profile BEFORE the engine adds the autoloads, so even the
## boot-time GameState load cannot read, migrate, or write the developer's
## real save. This was previously an `extends Node` scene test
## (res://tests/door_walk_test.tscn); a scene is instantiated AFTER the
## autoloads, which is too late for any isolation — see
## tests/diagnostic_scene_guard.gd.

const ISOLATED_PROFILE := "HorrorDoorWalkTest"

## Deliberately NOT preloaded: under `--script` runs the entry script compiles
## BEFORE the autoload identifiers exist, and a parse-time pull of
## game_root.gd (which references GameState/AudioManager) would poison the
## script cache for the whole run (see transition_signal_test.gd's note).
const GAME_ROOT_SCENE_PATH := "res://scenes/game/game_root.tscn"

## The player stands here and then genuinely WALKS down onto the Exit_Door's
## doorstep strip (world rect 723,454 .. 762,459; player-origin overlap band
## ~440.6 .. ~449.6). Walking in from just above the strip is what a real
## doorstep approach looks like.
const WALK_START_POSITION := Vector2(742.5, 433.0)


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

	# The exit door only presents its prompt once the opening mission is
	# complete (PhoneEvent + DoorKnockEvent); seed the documented milestones
	# so this diagnostic observes the normal post-mission door, exactly like
	# a player who finished the opening sequence.
	game_state.call("mark_intro_phone_call_done")
	game_state.call("mark_intro_door_conversation_done")

	var game_root: Node = (load(GAME_ROOT_SCENE_PATH) as PackedScene).instantiate()
	root.add_child(game_root)

	await process_frame
	await process_frame

	var player: Node2D = game_root.find_child("player", true, false) as Node2D
	print("TEST spawn pos: ", player.global_position, "  saved: ", game_state.player_position)

	var exit_door: Node = game_root.find_child("Exit_Door", true, false)
	var starter: Node = exit_door.get_node_or_null("InteractingComponents")
	var indicator: Node = starter.get_node_or_null("InteractionIndicator")
	var visual: Control = indicator.get_node("Visual") as Control
	var prompt: Node = exit_door.get("_prompt")
	print("TEST starter pos: ", (starter as Node2D).global_position)
	print("TEST door pos: ", (exit_door as Node2D).global_position)

	# Stand just above the doorstep strip, then genuinely walk down into it.
	player.global_position = WALK_START_POSITION

	# Simulate the player holding the "down" key for 1s.
	Input.action_press("down")
	for i in 10:
		await create_timer(0.1).timeout
		print(
			"TEST t=", (i + 1) * 0.1,
			" player=", player.global_position,
			" prompt_list_visible=", (prompt != null and prompt.call("is_showing")),
			" key_indicator_visible=", visual.visible,
			" prompt_pos=", (indicator as Node2D).global_position
		)
	Input.action_release("down")

	quit(0)
