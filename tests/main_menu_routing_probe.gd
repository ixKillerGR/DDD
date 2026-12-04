extends Node

## main_menu_routing_probe.gd — LIVE verification probe (test-only, not part
## of the game).
##
## Verifies THE VEIL's name-gated new-game routing against the real menu scene
## and script WITHOUT interacting with the menu: nothing here presses PLAY,
## confirms a name, loads, saves or changes scenes, so the probe never writes
## user data and is safe to run against the real profile.
##
## Run it in the editor: tests/main_menu_routing_probe.tscn
## It prints "PROBE" lines and quits with exit code 0 (pass) or 1 (fail).

var _checks: int = 0
var _failures: int = 0


func _ready() -> void:
	print("===== main_menu_routing_probe =====")
	var menu_scene: PackedScene = load("res://scenes/ui/Screens/MainMenu/main_menu.tscn")
	if menu_scene == null:
		_fail("[setup] main_menu.tscn must load")
		_finish()
		return
	var menu: Control = menu_scene.instantiate()
	add_child(menu)
	await get_tree().process_frame

	# 1. Constants: the introduction path must exist and be the real scene.
	var intro_path: String = ""
	var constants: Dictionary = menu.get_script().get_script_constant_map()
	if constants.has("INTRODUCTION_SCENE_PATH"):
		intro_path = String(constants["INTRODUCTION_SCENE_PATH"])
	_check(
		intro_path == "res://scenes/Cutscenes/Introduction/introduction.tscn",
		"[const] INTRODUCTION_SCENE_PATH is the introduction scene (got: %s)" % intro_path
	)
	_check(ResourceLoader.exists(intro_path), "[const] the introduction scene file exists")

	# 2. The exact-bypass decision: only the exact, case-sensitive name skips
	#    the introduction; every other valid name plays it.
	_check(not menu.should_play_introduction("Alex Brumby"), "[bypass] exact 'Alex Brumby' plays NO introduction")
	_check(menu.should_play_introduction("Tester"), "[bypass] an ordinary name plays the introduction")
	_check(menu.should_play_introduction("alex brumby"), "[bypass] lowercase is NOT the bypass (case-sensitive)")
	_check(menu.should_play_introduction("Alex brumby"), "[bypass] partial case is NOT the bypass")
	_check(menu.should_play_introduction("Alex  Brumby"), "[bypass] altered spacing is NOT the bypass")
	_check(menu.should_play_introduction("Alex Brumby Jr"), "[bypass] a longer name is NOT the bypass")
	_check(menu.should_play_introduction("Alex"), "[bypass] a prefix is NOT the bypass")

	# 3. The call-site wiring: the confirmed name routes through the helper,
	#    and the secret flag compares with the exact same rule.
	var source: String = FileAccess.get_file_as_string("res://scripts/UI/Screens/OptionMenu/main_menu.gd")
	_check(
		source.contains("_start_game(should_play_introduction(trimmed))"),
		"[wiring] _on_name_confirmed calls _start_game(should_play_introduction(trimmed))"
	)
	_check(
		source.contains("return player_name != SECRET_NAME"),
		"[wiring] the helper is the exact case-sensitive comparison"
	)
	_check(
		source.contains("const SECRET_NAME := \"Alex Brumby\""),
		"[wiring] SECRET_NAME is exactly 'Alex Brumby'"
	)
	_check(
		source.contains("target_scene_path = INTRODUCTION_SCENE_PATH"),
		"[wiring] the start target can select the introduction"
	)

	_finish()


func _check(ok: bool, label: String) -> void:
	_checks += 1
	if ok:
		print("  ok   | ", label)
	else:
		_failures += 1
		print("  FAIL | ", label)


func _fail(label: String) -> void:
	_checks += 1
	_failures += 1
	print("  FAIL | ", label)


func _finish() -> void:
	print("== probe checks: %d failures: %d ==" % [_checks, _failures])
	print("== main_menu_routing_probe: %s ==" % ("PASS" if _failures == 0 else "FAIL"))
	get_tree().quit(0 if _failures == 0 else 1)