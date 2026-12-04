extends Node

## Diagnostic scene-wrapper guard.
##
## The door-walk, indicator-door and transition-visual diagnostics are
## SceneTree main-loop harnesses (their scripts extend SceneTree). They
## redirect application/config/name to a disposable user-data profile inside
## _init(), which is the only point early enough — it runs before the engine
## adds the autoloads, so the boot-time GameState load can never touch the
## developer's real save.
##
## These wrapper scenes cannot provide that isolation: a scene is instantiated
## AFTER the autoloads have already loaded the real profile. Running one of
## the converted diagnostics as a scene is therefore refused here instead of
## executing anything against the real save profile.
##
## HOW TO RUN THE CONVERTED DIAGNOSTICS (isolated automatically):
##   Godot --headless --script res://tests/door_walk_test.gd
##   Godot --headless --script res://tests/indicator_door_test.gd
##   Godot --script res://tests/transition_visual_test.gd   (windowed: watch the reveal)


func _ready() -> void:
	push_error(
		(
			"Diagnostic scene wrapper is intentionally inert: running a "
			+ "diagnostic as a scene would load the real save profile before "
			+ "any isolation could apply. Run it as a main-loop script "
			+ "instead (see tests/diagnostic_scene_guard.gd)."
		)
	)
	print("REFUSED: this diagnostic must run with --script (see diagnostic_scene_guard.gd).")
	get_tree().quit(1)