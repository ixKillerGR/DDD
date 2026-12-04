extends SceneTree

## Visual test for the TransitionScreen black opacity fade. Instantiates
## home.tscn behind the transition, then runs one full cycle (fade to black ->
## hold -> reveal).
##
## HOW TO RUN (isolated automatically):
##   Smoke run:   Godot --headless --script res://tests/transition_visual_test.gd
##   Visual run:  Godot --script res://tests/transition_visual_test.gd
##                (opens a window — watch the reveal happen live)
##
## DATA SAFETY: _init() redirects application/config/name to a disposable
## user-data profile BEFORE the engine adds the autoloads, so even the
## boot-time GameState load cannot read, migrate, or write the developer's
## real save. This was previously an `extends Node` scene test
## (res://tests/transition_visual_test.tscn); a scene is instantiated AFTER
## the autoloads, which is too late for any isolation — see
## tests/diagnostic_scene_guard.gd.

const ISOLATED_PROFILE := "HorrorTransitionVisualTest"

## Deliberately NOT preloaded: under `--script` runs the entry script compiles
## BEFORE the autoload identifiers exist, and a parse-time pull of home.tscn's
## scripts (which reference GameState/AudioManager) would poison the script
## cache for the whole run (see transition_signal_test.gd's note).
const HOME_SCENE_PATH := "res://scenes/Environments/Home/home.tscn"


func _init() -> void:
	# Runs when the engine instantiates this main-loop script, BEFORE the
	# autoloads are added to the tree.
	ProjectSettings.set_setting("application/config/name", ISOLATED_PROFILE)


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://"))

	var screen: Node = root.get_node_or_null("TransitionScreen")
	if screen == null:
		print("TEST: TransitionScreen autoload missing")
		quit(1)
		return

	var home: Node = (load(HOME_SCENE_PATH) as PackedScene).instantiate()
	root.add_child(home)

	# Let the room render for a moment first.
	await create_timer(0.6).timeout

	screen.call("fade_to_black")
	await screen.on_transition_finished
	print("TEST: fully dissolved")

	# Hold the full dissolve briefly.
	await create_timer(0.7).timeout

	screen.call("fade_to_normal")
	# Report mid-reveal (~0.5 s into the 1.0 s reveal).
	await create_timer(0.5).timeout
	print("TEST: mid-reveal, transitioning=", screen.call("is_transitioning"))

	quit(0)
