extends SceneTree

## main_menu_e2e_test.gd — end-to-end integration harness for THE VEIL's
## name-gated new-game routing, driven through the REAL MainMenu.
##
## Unlike the static main_menu_routing_probe (which only reads the rule and
## the source text), this harness instantiates the real main_menu.tscn, opens
## its real name entry, delivers the real name_confirmed signal, and lets the
## real _start_game() run its fades and change_scene_to_file() — then asserts
## which scene actually became current.
##
## VERIFIED SCOPE:
##   A — a normal new game plays the Introduction: the Introduction scene
##       becomes current, its real presentation is present AND starts, the
##       confirmed name reached GameState, and GameRoot was never loaded.
##   B — the exact, case-sensitive name "Alex Brumby" bypasses the
##       Introduction and goes straight to GameRoot, and the Introduction is
##       never loaded.
##   C — the case-sensitive introduction rule (real menu method) alongside the
##       independent, case-INSENSITIVE legacy secret flag (driven through the
##       real NameEntry): the two rules disagree on "alex brumby" on purpose.
##   D - Continue resumes the opening for a name-only save and returns an
##       established gameplay location to GameRoot.
##   E — a duplicate confirmation cannot trigger a second scene change.
##
## HOW TO RUN
##   A. Standalone (recommended):
##        Godot --headless --script res://tests/main_menu_e2e_test.gd
##      Exit code 0 = all checks passed; 1 = at least one failure.
##   B. From a wrapping SceneTree script (used by automated agents):
##        var runner: Object = load("res://tests/main_menu_e2e_test.gd").new()
##        var failures: int = await runner.run_all(self)
##
## DATA SAFETY: _init() redirects application/config/name to a DISPOSABLE
## profile BEFORE the engine adds the autoloads, so every save this harness
## writes (the menu sets player_name, GameRoot autosaves) lands only in the
## throwaway user:// directory — never the developer's real profile. It boots
## real gameplay sessions, so it must only ever be run under that isolation.
##
## STATUS: keep this harness free of parse-time references to project classes
## (the Godot 4.7 --script entry-script compile-order trap): scene paths are
## loaded lazily and autoloads are resolved through node lookups.

const ISOLATED_PROFILE := "HorrorMainMenuE2E"

const MENU_SCENE_PATH := "res://scenes/ui/Screens/MainMenu/main_menu.tscn"
const INTRO_PATH := "res://scenes/Cutscenes/Introduction/introduction.tscn"
const GAME_ROOT_PATH := "res://scenes/game/game_root.tscn"

## The exact, case-sensitive introduction bypass name.
const BYPASS_NAME := "Alex Brumby"

var _tree: SceneTree
var _checks: int = 0
var _failures: int = 0
## Every distinct current_scene path observed while waiting for a scene change,
## so a test can assert a scene was NEVER loaded.
var _observed_paths: Array[String] = []


func _init() -> void:
	# Runs when the engine instantiates this main-loop script, BEFORE the
	# autoloads are added to the tree.
	ProjectSettings.set_setting("application/config/name", ISOLATED_PROFILE)


func _initialize() -> void:
	call_deferred("_main_loop_entry")


func _main_loop_entry() -> void:
	var watchdog := create_timer(240.0)
	watchdog.timeout.connect(func():
		push_error("main_menu_e2e_test: WATCHDOG fired — aborting")
		quit(3)
	)
	var failures: int = await run_all(self)
	var verdict: String = "PASS" if failures == 0 else "FAIL"
	print("== main_menu_e2e_test: ", verdict, " (", failures, " failures / ", _checks, " checks) ==")
	quit(1 if failures > 0 else 0)


## Wrapper entry. Returns the number of failed checks.
func run_all(tree: SceneTree) -> int:
	_tree = tree
	print("===== main_menu_e2e_test ", Time.get_datetime_string_from_system(), " =====")
	print("isolated user://: ", ProjectSettings.globalize_path("user://"))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://"))
	_check(
		ProjectSettings.globalize_path("user://").contains(ISOLATED_PROFILE),
		"bootstrap isolation: user:// is the disposable profile"
	)

	await _t_a_normal_player()
	await _t_b_exact_bypass()
	await _t_c_case_rules()
	await _t_d_continue()
	await _t_e_duplicate_confirmation()

	# Final cleanup of whatever scene the last test left current.
	if _tree.current_scene != null and is_instance_valid(_tree.current_scene):
		_tree.current_scene.queue_free()
		await _tree.process_frame

	print("== checks: ", _checks, "  failures: ", _failures, " ==")
	return _failures


# =============================================================================
# A — a normal new game plays the Introduction
# =============================================================================
func _t_a_normal_player() -> void:
	print("E2E A normal player")
	_reset_isolated_saves()
	_observed_paths.clear()
	var menu: Node = await _spawn_menu()
	_check(menu != null, "A the real MainMenu instantiates and loads")
	if menu == null:
		return

	var opened: bool = await _open_name_entry(menu)
	_check(opened, "A pressing PLAY opens the real name entry")

	# Deliver the confirmation exactly as NameEntry does.
	menu.name_entry.name_confirmed.emit("Tester")

	var selected: bool = await _wait_for_scene(INTRO_PATH, 15.0)
	_check(selected, "A a normal new game selects the Introduction scene")
	_check(not _observed_paths.has(GAME_ROOT_PATH), "A the Introduction route never loaded GameRoot")

	var intro: Node = _tree.current_scene
	if intro != null and is_instance_valid(intro) and intro.scene_file_path == INTRO_PATH:
		# Never hand off to gameplay in the test.
		intro.destination_scene_path = ""
		_check(intro.get_node_or_null("CutscenePresentation") != null, "A the Introduction carries its real presentation")
		var presentation: Node = intro.get_node_or_null("CutscenePresentation")
		var started: bool = await _wait_until(func(): return presentation != null and presentation.is_running(), 8.0)
		_check(started, "A the Introduction presentation actually starts")

	var game_state: Node = _tree.root.get_node_or_null("GameState")
	_check(game_state != null and String(game_state.player_name) == "Tester", "A the confirmed name reached GameState")

	menu.queue_free()
	await _tree.process_frame


# =============================================================================
# B — the exact name bypasses the Introduction and goes to GameRoot
# =============================================================================
func _t_b_exact_bypass() -> void:
	print("E2E B exact Alex Brumby bypass")
	await _clear_current_scene()
	_reset_isolated_saves()
	_observed_paths.clear()
	var menu: Node = await _spawn_menu()
	if menu == null:
		_check(false, "B the menu loads")
		return

	var opened: bool = await _open_name_entry(menu)
	_check(opened, "B pressing PLAY opens the real name entry")
	menu.name_entry.name_confirmed.emit(BYPASS_NAME)

	var reached_game: bool = await _wait_for_scene(GAME_ROOT_PATH, 20.0)
	_check(reached_game, "B the exact name goes straight to GameRoot")
	_check(not _observed_paths.has(INTRO_PATH), "B the Introduction was never instantiated")

	var game_state: Node = _tree.root.get_node_or_null("GameState")
	_check(game_state != null and String(game_state.player_name) == BYPASS_NAME, "B the bypass name reached GameState")
	_check(game_state != null and bool(game_state.is_secret_route), "B the exact name also sets the legacy secret flag")

	menu.queue_free()
	await _tree.process_frame


# =============================================================================
# C — case rules and the independent legacy secret flag
# =============================================================================
func _t_c_case_rules() -> void:
	print("E2E C case rules and the legacy secret flag")
	await _clear_current_scene()
	# A fresh profile (no saved progress) so the name entry opens in NAME mode.
	_reset_isolated_saves()
	var menu: Node = await _spawn_menu()
	if menu == null:
		_check(false, "C the menu loads")
		return

	# The case-sensitive introduction rule, through the real menu method.
	_check(not menu.should_play_introduction(BYPASS_NAME), "C exact 'Alex Brumby' bypasses the introduction")
	for name in ["alex brumby", "Alex brumby", "ALEX BRUMBY", "Alex Brumby Jr", "Alex"]:
		_check(
			menu.should_play_introduction(name),
			"C '%s' still plays the introduction (case-sensitive rule)" % name
		)

	# The independent, case-INSENSITIVE legacy secret flag, driven through the
	# real NameEntry. Its scene change is suppressed for this isolated check.
	var game_state: Node = _tree.root.get_node_or_null("GameState")
	if game_state == null:
		_check(false, "C GameState present")
		menu.queue_free()
		return
	game_state.is_secret_route = false

	var opened: bool = await _open_name_entry(menu)
	_check(opened, "C name entry opened for the legacy-flag check")
	var ready := await _wait_until(func(): return not bool(menu.name_entry._animating), 5.0)
	_check(ready, "C the name entry finished its entrance")

	var handler := Callable(menu, "_on_name_confirmed")
	if menu.name_entry.name_confirmed.is_connected(handler):
		menu.name_entry.name_confirmed.disconnect(handler)

	menu.name_entry.name_input.text = "alex brumby"
	menu.name_entry._submit_name()
	var flag_set: bool = await _wait_until(func(): return bool(game_state.is_secret_route), 5.0)
	_check(flag_set, "C the legacy secret flag is case-insensitive (lowercase sets it)")
	_check(
		menu.should_play_introduction("alex brumby"),
		"C the same lowercase name still plays the introduction — the two rules are independent"
	)

	if not menu.name_entry.name_confirmed.is_connected(handler):
		menu.name_entry.name_confirmed.connect(handler)
	game_state.is_secret_route = false
	menu.queue_free()
	await _tree.process_frame


# =============================================================================
# D — Continue/Load goes straight to GameRoot
# =============================================================================
func _t_d_continue() -> void:
	print("E2E D continue / load")
	await _clear_current_scene()
	_reset_isolated_saves()
	var game_state: Node = _tree.root.get_node_or_null("GameState")
	if game_state == null:
		_check(false, "D GameState present")
		return
	# A name alone is saved before the opening finishes.
	game_state.player_name = "Existing"
	game_state.load_game()

	_observed_paths.clear()
	var menu: Node = await _spawn_menu()
	if menu == null:
		_check(false, "D the menu loads")
		return
	menu._on_load_pressed()
	_check(await _wait_for_scene(INTRO_PATH, 20.0), "D Load resumes an interrupted opening")
	menu.queue_free()
	await _clear_current_scene()
	game_state.set_player_location_in_environment(Vector2(650, 582), "environment_a", "home")
	_observed_paths.clear()
	menu = await _spawn_menu()
	menu._on_load_pressed()
	var reached_game: bool = await _wait_for_scene(GAME_ROOT_PATH, 20.0)
	_check(reached_game, "D Load goes straight to GameRoot")
	_check(not _observed_paths.has(INTRO_PATH), "D Load never replays the Introduction")
	menu.queue_free()
	await _tree.process_frame


# =============================================================================
# E — a duplicate confirmation cannot trigger a second scene change
# =============================================================================
func _t_e_duplicate_confirmation() -> void:
	print("E2E E duplicate confirmation")
	await _clear_current_scene()
	_reset_isolated_saves()
	_observed_paths.clear()
	var menu: Node = await _spawn_menu()
	if menu == null:
		_check(false, "E the menu loads")
		return
	var opened: bool = await _open_name_entry(menu)
	_check(opened, "E name entry opened")

	menu.name_entry.name_confirmed.emit("Tester")
	await _tree.process_frame
	_check(not bool(menu.name_entry_active), "E the first confirmation leaves name entry")
	_check(bool(menu.starting_game), "E the menu reports the game as starting")

	# A duplicate confirmation (a double-press) must be ignored.
	menu.name_entry.name_confirmed.emit("Tester")
	await _tree.process_frame

	var reached_intro: bool = await _wait_for_scene(INTRO_PATH, 15.0)
	_check(reached_intro, "E the game starts once")
	var intro: Node = _tree.current_scene
	var first_id: int = 0
	if intro != null and is_instance_valid(intro) and intro.scene_file_path == INTRO_PATH:
		intro.destination_scene_path = ""
		first_id = intro.get_instance_id()
	# If a second start had slipped through, current_scene would have been
	# replaced by a new Introduction instance within this window.
	await _tree.create_timer(1.5).timeout
	_check(
		first_id != 0 and _tree.current_scene != null and is_instance_valid(_tree.current_scene)
		and _tree.current_scene.get_instance_id() == first_id,
		"E no second scene change occurred (the duplicate was ignored)"
	)
	menu.queue_free()
	await _tree.process_frame


# =============================================================================
# Helpers
# =============================================================================

func _spawn_menu() -> Node:
	var scene: PackedScene = load(MENU_SCENE_PATH)
	if scene == null:
		return null
	var menu: Node = scene.instantiate()
	_tree.root.add_child(menu)
	await _tree.process_frame
	await _tree.process_frame
	return menu


## Presses PLAY through the real handler and waits for the real name entry to
## be visible. Returns false if it never opened.
func _open_name_entry(menu: Node) -> bool:
	menu._on_play_pressed()
	return await _wait_until(
		func(): return bool(menu.name_entry_active) and menu.name_entry.visible,
		6.0
	)


## Frees whatever scene a previous test left current (the harness adds menus as
## root children, so a leftover current scene would otherwise be observed by
## the next test's scene recording) and clears the SceneTree's reference.
func _clear_current_scene() -> void:
	var current: Node = _tree.current_scene
	if current != null and is_instance_valid(current):
		current.queue_free()
	_tree.current_scene = null
	await _tree.process_frame
	await _tree.process_frame


func _current_scene_path() -> String:
	var current: Node = _tree.current_scene
	if current == null or not is_instance_valid(current):
		return ""
	return current.scene_file_path


## Polls until the current scene is the given path, recording every distinct
## scene path it observes along the way (so a test can prove another scene was
## never loaded).
func _wait_for_scene(path: String, timeout_sec: float) -> bool:
	var deadline: int = Time.get_ticks_msec() + int(timeout_sec * 1000.0)
	while Time.get_ticks_msec() < deadline:
		var current: String = _current_scene_path()
		if not current.is_empty() and not _observed_paths.has(current):
			_observed_paths.append(current)
		if current == path:
			return true
		await _tree.create_timer(0.03).timeout
	return _current_scene_path() == path


func _wait_until(predicate: Callable, timeout_sec: float) -> bool:
	var deadline: int = Time.get_ticks_msec() + int(timeout_sec * 1000.0)
	while Time.get_ticks_msec() < deadline:
		if predicate.call():
			return true
		await _tree.create_timer(0.03).timeout
	return bool(predicate.call())


## Clears the isolated profile's saves and reloads fresh defaults, so a save
## left by an earlier test cannot change this session's starting state. Paths
## must match GameState.SAVE_PATH / BACKUP_PATH; the _init() redirect
## guarantees this only ever touches the isolated profile.
func _reset_isolated_saves() -> void:
	for path: String in [
		"user://game_progress.save",
		"user://game_progress.backup",
		"user://game_progress.save.tmp",
	]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
	var game_state: Node = _tree.root.get_node_or_null("GameState")
	if game_state != null and game_state.has_method("load_game"):
		game_state.load_game()


func _check(condition: bool, label: String) -> void:
	_checks += 1
	if condition:
		return
	_failures += 1
	print("FAIL: ", label)
