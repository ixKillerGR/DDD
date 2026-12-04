extends SceneTree

## Isolated verification for save-v13 fictional world time. This main-loop
## redirects user:// before autoload creation, so it never touches the regular
## Horror profile.

const ISOLATED_PROFILE := "HorrorWorldClockTest"
const SAVE_PATH := "user://game_progress.save"
const BACKUP_PATH := "user://game_progress.backup"
const Clock := preload("res://scripts/Global/WorldClock.gd")
const QUIT_PROBE_TIME: int = Clock.DEFAULT_START_TIME_MILLISECONDS + 15000

var _tree: SceneTree
var _gs: Node
var _checks: int = 0
var _failures: int = 0


func _init() -> void:
	ProjectSettings.set_setting("application/config/name", ISOLATED_PROFILE)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://"))


func _initialize() -> void:
	call_deferred("_main_loop_entry")


func _main_loop_entry() -> void:
	var user_args: PackedStringArray = OS.get_cmdline_user_args()
	if "--visual-probe" in user_args:
		await _run_visual_probe()
		return
	if "--quit-probe" in user_args:
		_run_quit_probe(false)
		return
	if "--close-probe" in user_args:
		_run_quit_probe(true)
		return
	if "--discard-probe" in user_args:
		await _run_discard_probe()
		return
	var failures: int = await run_all(self)
	print("== world_clock_test: ", "PASS" if failures == 0 else "FAIL", " (", failures, " failures / ", _checks, " checks) ==")
	quit(1 if failures > 0 else 0)


## Invoked in its own process so GameState.request_quit() can genuinely end
## the SceneTree. The caller inspects the isolated profile after exit.
func _run_quit_probe(via_window_close: bool) -> void:
	_tree = self
	_remove_fixture_files()
	_gs = _tree.root.get_node_or_null("GameState")
	if _gs == null:
		push_error("world_clock_test quit probe: GameState autoload is unavailable.")
		quit(1)
		return
	_gs.load_game()
	_tree.paused = false
	_gs.set_gameplay_session_active(true)
	_gs.call("_advance_world_time", 1.0)
	if via_window_close:
		_gs.notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
		print("world_clock_test close probe dispatched window-close notification at ", _gs.world_time_milliseconds)
	else:
		var accepted: bool = _gs.request_quit()
		print("world_clock_test quit probe accepted=", accepted, " at ", _gs.world_time_milliseconds)


## Force a temporary write failure, then restore write access before the
## player chooses Exit Without Saving so a teardown retry would be observable.
func _run_discard_probe() -> void:
	_tree = self
	_remove_fixture_files()
	_gs = root.get_node("GameState")
	_gs.load_game()
	change_scene_to_file("res://scenes/game/game_root.tscn")
	await scene_changed
	await physics_frame
	_check(_gs.save_game(), "discard probe starts from a durable snapshot")
	var primary_hash := FileAccess.get_sha256(SAVE_PATH)
	var backup_hash := FileAccess.get_sha256(BACKUP_PATH)
	_gs.adjust_debug_world_time(123456)
	var stage := ProjectSettings.globalize_path(SAVE_PATH + ".tmp")
	if DirAccess.make_dir_absolute(stage) != OK:
		push_error("Discard probe could not create its temporary failure fixture.")
		quit(1)
		return
	var prompted: bool = not _gs.request_quit() and _gs._quit_prompt_active
	DirAccess.remove_absolute(stage)
	_check(prompted, "failed final save offers a choice")
	if prompted:
		_gs._status_ui.exit_without_saving_button.pressed.emit()
		current_scene.free()
		_check(FileAccess.get_sha256(SAVE_PATH) == primary_hash, "discard preserves the primary through teardown")
		_check(FileAccess.get_sha256(BACKUP_PATH) == backup_hash, "discard preserves the backup through teardown")
	print("== discard probe: ", _checks, " checks, ", _failures, " failures ==")
	quit(int(_failures > 0))


## Disposable graphical check for the Home compositor. This keeps the tree
## paused at the approved 18:00 default after Home has initialized, avoiding
## real-profile writes and a fast time-of-day transition during inspection.
func _run_visual_probe() -> void:
	_tree = self
	_gs = _tree.root.get_node_or_null("GameState")
	if _gs == null:
		push_error("world_clock_test visual probe: GameState autoload is unavailable.")
		quit(1)
		return
	_remove_fixture_files()
	_gs.load_game()
	var game_scene := load("res://scenes/game/game_root.tscn") as PackedScene
	if game_scene == null:
		push_error("world_clock_test visual probe: GameRoot scene could not load.")
		quit(1)
		return
	var game_root: Node = game_scene.instantiate()
	_tree.root.add_child(game_root)
	_tree.current_scene = game_root
	await _tree.process_frame
	await _tree.process_frame
	_tree.paused = true
	print("world_clock_test visual probe: Home initialized at ", Clock.format_time(_gs.world_time_milliseconds))
	await _tree.create_timer(60.0, true, false, true).timeout
	_tree.paused = false
	game_root.queue_free()
	await _tree.process_frame
	_remove_fixture_files()
	quit()


func run_all(tree: SceneTree) -> int:
	_tree = tree
	print("===== world_clock_test =====")
	print("isolated user://: ", ProjectSettings.globalize_path("user://"))
	_gs = _tree.root.get_node_or_null("GameState")
	_check(_gs != null, "GameState autoload present")
	if _gs == null:
		return _failures

	await _t1_clock_rules()
	await _t2_fresh_and_v12_migration()
	await _t3_valid_and_malformed_v13_values()
	await _t4_session_pause_save_and_hud()
	await _t5_home_scene_wiring()
	await _cleanup()
	return _failures


func _t1_clock_rules() -> void:
	_check(Clock.DEFAULT_START_TIME_MILLISECONDS == 64800000, "T1 approved Day 1 18:00 default")
	_check(Clock.FICTIONAL_MILLISECONDS_PER_REAL_SECOND == 15000, "T1 approved progression rate")
	_check(Clock.format_time(Clock.DEFAULT_START_TIME_MILLISECONDS) == "18:00", "T1 format start time")
	var midnight: int = Clock.MILLISECONDS_PER_DAY + 5000
	_check(Clock.day_number(midnight) == 2, "T1 midnight increments derived day")
	_check(Clock.format_time(midnight) == "00:00", "T1 midnight display rolls over")
	_check(Clock.sun_arc_progress(0.5) >= 0.0 and Clock.moon_arc_progress(0.5) < 0.0, "T1 celestial rules follow the shared day progress")


func _t2_fresh_and_v12_migration() -> void:
	_remove_fixture_files()
	_gs.load_game()
	_check(_gs.world_time_milliseconds == Clock.DEFAULT_START_TIME_MILLISECONDS, "T2 fresh profile defaults to Day 1 18:00")

	var legacy: Dictionary = _fixture(12, 123.0, null)
	_write_json(SAVE_PATH, legacy)
	_gs.load_game()
	_check(_gs.world_time_milliseconds == Clock.DEFAULT_START_TIME_MILLISECONDS, "T2 v12 migration gets the approved default")
	_check(is_equal_approx(_gs.gameplay_time_seconds, 123.0), "T2 v12 gameplay time remains independent")
	var migrated: Dictionary = _read_json(SAVE_PATH)
	var migrated_world: Dictionary = migrated.get("world_data", {})
	_check(int(migrated.get("version", -1)) == _gs.CURRENT_SAVE_VERSION, "T2 migration writes the current version")
	_check(int(migrated_world.get("world_time_milliseconds", -1)) == Clock.DEFAULT_START_TIME_MILLISECONDS, "T2 migrated world time persisted")


func _t3_valid_and_malformed_v13_values() -> void:
	_remove_fixture_files()
	_write_json(SAVE_PATH, _fixture(13, 456.0, 101234567))
	_gs.load_game()
	_check(_gs.world_time_milliseconds == 101234567, "T3 valid v13 time restores verbatim")
	_check(is_equal_approx(_gs.gameplay_time_seconds, 456.0), "T3 saved elapsed gameplay time remains unchanged")

	_write_json(SAVE_PATH, _fixture(13, 456.0, -7))
	_gs.load_game()
	_check(_gs.world_time_milliseconds == Clock.DEFAULT_START_TIME_MILLISECONDS, "T3 malformed negative time safely defaults")


func _t4_session_pause_save_and_hud() -> void:
	_remove_fixture_files()
	_gs.load_game()
	_tree.paused = false
	var start: int = _gs.world_time_milliseconds
	_gs.set_gameplay_session_active(true)
	_gs.call("_physics_process", 1.0)
	_check(_gs.world_time_milliseconds == start + 15000, "T4 one real second advances 15000 fictional ms")
	_gs.call("_physics_process", 3.0)
	_check(_gs.world_time_milliseconds == start + 60000, "T4 four real seconds advance one fictional minute")
	_gs.call("_on_autosave_timeout")
	var autosaved: Dictionary = _read_json(SAVE_PATH)
	_check(
		int(autosaved.get("world_data", {}).get("world_time_milliseconds", -1)) == start + 60000,
		"T4 periodic autosave persists the synchronized fictional minute"
	)

	_tree.paused = true
	_gs.call("_physics_process", 4.0)
	_check(_gs.world_time_milliseconds == start + 60000, "T4 paused tree freezes world time")
	_tree.paused = false
	_gs.set_gameplay_session_active(false)
	_gs.call("_physics_process", 4.0)
	_check(_gs.world_time_milliseconds == start + 60000, "T4 ended gameplay session freezes world time")
	var final_save: Dictionary = _read_json(SAVE_PATH)
	_check(
		int(final_save.get("world_data", {}).get("world_time_milliseconds", -1)) == start + 60000,
		"T4 session-end flush retains the latest time"
	)
	var saved_world: Dictionary = _read_json(SAVE_PATH).get("world_data", {})
	_check(int(saved_world.get("world_time_milliseconds", -1)) == start + 60000, "T4 latest runtime time is serialized")

	var hud_scene := load("res://scenes/ui/world_clock/WorldClockHud.tscn") as PackedScene
	var hud: CanvasLayer = hud_scene.instantiate() as CanvasLayer
	_tree.root.add_child(hud)
	await _tree.process_frame
	var label := hud.get_node_or_null("Root/Panel/Margin/TimeLabel") as Label
	_check(label != null and label.text == Clock.format_time(_gs.world_time_milliseconds), "T4 HUD reads authoritative world time")
	hud.queue_free()
	await _tree.process_frame


func _t5_home_scene_wiring() -> void:
	var home_scene := load("res://scenes/Environments/Home/home.tscn") as PackedScene
	_check(home_scene != null, "T5 Home scene resource loads")
	if home_scene == null:
		return
	var home: Node = home_scene.instantiate()
	_tree.root.add_child(home)
	await _tree.process_frame
	var room := home.get_node_or_null("📁 Environments/🛋️ LivingRoom/Room") as Sprite2D
	var controller: Node = home.get_node_or_null("📁 Environments/🛋️ LivingRoom/HomeTimeOfDay")
	var renderer: Node = home.get_node_or_null("📁 Environments/🛋️ LivingRoom/HomeWindowLightRenderer")
	_check(room != null and room.position == Vector2(597, 492), "T5 Room art transform remains authored")
	_check(controller != null, "T5 Home-local controller exists")
	_check(renderer != null, "T5 Home masked window-light renderer exists")
	if controller != null:
		_check(controller.get_children().filter(func(node: Node) -> bool: return String(node.name).begins_with("SkyPane_")).size() == 6, "T5 six clipped sky panes are created")
	if renderer != null:
		_check(bool(renderer.call("has_valid_resources")), "T5 renderer initializes mask and shader resources")
		var mask: Texture2D = renderer.get("window_mask_texture") as Texture2D
		var mask_image: Image = mask.get_image() if mask != null else null
		_check(
			mask_image != null and mask_image.get_size() == Vector2i(500, 500),
			"T5 lighting mask matches the Room texture dimensions"
		)
	if controller != null and renderer != null:
		var clock_before: int = _gs.world_time_milliseconds
		controller.call("_apply_world_time", 12 * Clock.MILLISECONDS_PER_HOUR)
		var day_state: Dictionary = renderer.call("get_lighting_state")
		controller.call("_apply_world_time", 2 * Clock.MILLISECONDS_PER_HOUR)
		var night_state: Dictionary = renderer.call("get_lighting_state")
		_check(float(day_state.get("intensity", 0.0)) > float(night_state.get("intensity", 1.0)), "T5 moonlight remains lower than daylight")
		_check(day_state.get("direction", Vector2.ZERO) is Vector2 and night_state.get("direction", Vector2.ZERO) is Vector2, "T5 celestial phases produce compositor directions")
		_check(_gs.world_time_milliseconds == clock_before, "T5 renderer does not advance or save world time")
		controller.call("_apply_world_time", clock_before)
	home.queue_free()
	await _tree.process_frame


func _cleanup() -> void:
	_tree.paused = false
	_gs.set_gameplay_session_active(false)
	_remove_fixture_files()


func _fixture(version: int, gameplay_time: float, world_time: Variant) -> Dictionary:
	var world: Dictionary = {"power_turned_on": true}
	if world_time != null:
		world["world_time_milliseconds"] = world_time
	return {
		"version": version,
		"player_data": {
			"player_position": {"x": 597.0, "y": 582.0},
			"player_position_saved": true,
			"player_name": "Clock Fixture",
			"current_zone_id": "environment_a",
			"current_environment_id": "home",
			"gameplay_time_seconds": gameplay_time,
		},
		"inventory_data": {},
		"story_data": {},
		"world_data": world,
	}


func _remove_fixture_files() -> void:
	for path in [SAVE_PATH, BACKUP_PATH, SAVE_PATH + ".tmp"]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)


func _write_json(path: String, data: Dictionary) -> void:
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(data, "\t"))
	file.close()


func _read_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	return parsed if parsed is Dictionary else {}


func _check(condition: bool, label: String) -> void:
	_checks += 1
	if condition:
		print("  ok   | ", label)
	else:
		_failures += 1
		print("  FAIL | ", label)
