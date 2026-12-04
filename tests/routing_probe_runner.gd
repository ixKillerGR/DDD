extends SceneTree

## routing_probe_runner.gd — runs main_menu_routing_probe.gd under a
## DISPOSABLE user-data profile.
##
## main_menu_routing_probe.gd extends Node, so it is normally launched as a
## scene — which would run under the REAL profile. A Node cannot redirect the
## profile (its _init() runs after the autoloads already exist). This SceneTree
## wrapper sets application/config/name BEFORE the autoloads, then adds the
## probe as a child; the probe quits the process with its own 0/1 result.
##
## Usage: Godot --headless --script res://tests/routing_probe_runner.gd

const ISOLATED_PROFILE := "HorrorRoutingProbe"


func _init() -> void:
	ProjectSettings.set_setting("application/config/name", ISOLATED_PROFILE)


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://"))
	print("routing_probe_runner isolated user://: ", ProjectSettings.globalize_path("user://"))
	if not ProjectSettings.globalize_path("user://").contains(ISOLATED_PROFILE):
		push_error("routing_probe_runner: isolation failed; aborting before the probe runs.")
		quit(2)
		return
	var watchdog := create_timer(120.0)
	watchdog.timeout.connect(func():
		push_error("routing_probe_runner: WATCHDOG fired — aborting")
		quit(3)
	)
	var probe: Node = load("res://tests/main_menu_routing_probe.gd").new()
	root.add_child(probe)
	# The probe calls get_tree().quit() from _ready; this process ends there.