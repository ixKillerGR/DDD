extends SceneTree

## camera_mode_test.gd — verification harness for the Settings "CAMERA MODE"
## feature (SettingsData.CameraMode: SMOOTH / HARD_LOCK).
##
## VERIFIED SCOPE:
##   T1 — SettingsPersistence: default is SMOOTH; [camera] round-trips through
##        save/load; legacy files without the key load as SMOOTH without losing
##        any other setting; wrong-type and unknown values fall back to SMOOTH;
##        the schema version is unchanged (additive, backward compatible).
##   T2 — SettingsManager: get/set_camera_mode, camera_mode_changed emission on
##        preview and discard, invalid values rejected without side effects,
##        save/reload ("restart") persistence, discard restores the saved mode.
##   T3 — FollowCamera (synthetic, deterministic manual stepping): SMOOTH eases
##        frame-rate independently and converges; HARD_LOCK is a much stiffer
##        damped follow (bounded lag, damped start, no look-ahead, zero
##        offset); switching modes anchors instantly in either direction;
##        teleports and negative world coordinates behave; the engine's own
##        smoothing stays disabled.
##   T4 — Real gameplay session (game_root.tscn): the camera created by the
##        session comes up in the saved mode, keeps its zone limits/zoom, tracks
##        tightly (damped, bounded lag) in HARD_LOCK, responds live to
##        set_camera_mode, converges in SMOOTH and snaps (never glides) after
##        GameState.set_player_location.
##   T5 — SettingsPanel scene: CAMERA MODE row exists with the authored
##        stepper options (stable CameraMode ids, never positions), loads
##        the pending mode without emitting a commit signal, previews on
##        stepping, restores on discard/apply flows, ESC keeps its existing
##        behavior, focus chain and layout are intact.
##
## HOW TO RUN
##   A. Standalone (recommended):
##        Godot --headless --script res://tests/camera_mode_test.gd
##      Exit code 0 = all checks passed; 1 = at least one failure.
##   B. From a wrapping SceneTree script (used by automated agents):
##        var runner: Object = load("res://tests/camera_mode_test.gd").new()
##        var failures: int = await runner.run_all(self)
##
## DATA SAFETY: _init() redirects application/config/name to a disposable
## user-data profile BEFORE the engine adds the autoloads, so even the
## boot-time GameState/SettingsManager loads cannot read, migrate, or write the
## developer's real save or settings. All fixtures are written under the
## isolated user:// directory; the manager's persistence_path is redirected so
## even the isolated profile's settings.ini is never touched by a save.

const ISOLATED_PROFILE := "HorrorCameraModeTest"

## Isolated fixture paths (never the real "user://settings.ini").
const PERSIST_FIXTURE_PATH := "user://camera_mode_persist_test.ini"
const MANAGER_FIXTURE_PATH := "user://camera_mode_manager_test.ini"

## Scene/script paths are deliberately NOT preloaded. Under `--script` runs the
## entry script compiles BEFORE autoload identifiers exist (Godot 4.7), and any
## parse-time pull of a script that references an autoload (game_root.gd,
## player.gd, FollowCamera.gd, SettingsPanel.gd, ...) would poison the script
## cache and break every later load. Loading lazily inside the tests keeps the
## documented standalone invocation working — the same reason
## TransitionExecutor resolves autoloads through node lookups.
const GAME_ROOT_SCENE_PATH := "res://scenes/game/game_root.tscn"
const PANEL_SCENE_PATH := "res://scenes/ui/settings/SettingsPanel.tscn"
const FOLLOW_CAMERA_SCRIPT_PATH := "res://scripts/Characters/Alex/FollowCamera.gd"

## The player camera's gameplay zoom (player.tscn) — defines the art-pixel grid
## the camera quantizes to: grid = 1 / zoom world units.
const CAMERA_ZOOM := 6.5

var _tree: SceneTree
var _sm: Node
var _checks: int = 0
var _failures: int = 0

var _camera_mode_events: Array[int] = []
var _close_requests: int = 0

var _synthetic_host: CharacterBody2D = null


func _init() -> void:
	# Runs when the engine instantiates this main-loop script, BEFORE the
	# autoloads are added to the tree.
	ProjectSettings.set_setting("application/config/name", ISOLATED_PROFILE)


func _initialize() -> void:
	call_deferred("_main_loop_entry")


## Standalone entry (main-loop mode).
func _main_loop_entry() -> void:
	var watchdog := create_timer(180.0)
	watchdog.timeout.connect(func():
		push_error("camera_mode_test: WATCHDOG fired — aborting")
		quit(3)
	)
	var failures: int = await run_all(self)
	var verdict: String = "PASS" if failures == 0 else "FAIL"
	print("== camera_mode_test: ", verdict, " (", failures, " failures / ", _checks, " checks) ==")
	quit(1 if failures > 0 else 0)


## Wrapper entry. Returns the number of failed checks.
func run_all(tree: SceneTree) -> int:
	_tree = tree
	print("===== camera_mode_test ", Time.get_datetime_string_from_system(), " =====")
	print("isolated user://: ", ProjectSettings.globalize_path("user://"))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://"))

	_check(
		ProjectSettings.globalize_path("user://").contains(ISOLATED_PROFILE),
		"bootstrap isolation: user:// is the disposable profile"
	)

	_sm = _tree.root.get_node_or_null("SettingsManager")
	_check(_sm != null, "SettingsManager autoload present")
	if _sm == null:
		return _failures

	_sm.connect(&"camera_mode_changed", _on_camera_mode_changed)

	await _t1_persistence()
	await _t2_manager()
	await _t3_synthetic_follow_camera()
	await _t4_real_session_camera()
	await _t5_settings_panel()
	await _t6_cleanup()

	print("== checks: ", _checks, "  failures: ", _failures, " ==")
	return _failures


# =============================================================================
# T1 — SettingsPersistence ([camera] section)
# =============================================================================
func _t1_persistence() -> void:
	print("T1 persistence round-trip / legacy / invalid values")
	_remove_settings_files(PERSIST_FIXTURE_PATH)

	var fresh: SettingsData = SettingsData.create_default()
	_check(
		fresh.camera_mode == SettingsData.CameraMode.SMOOTH,
		"T1 default camera mode is SMOOTH"
	)
	var copy: SettingsData = fresh.duplicate_data()
	copy.camera_mode = SettingsData.CameraMode.HARD_LOCK
	_check(
		not fresh.equals(copy) and fresh.camera_mode == SettingsData.CameraMode.SMOOTH,
		"T1 duplicate_data copies camera_mode without touching the source"
	)

	# Full round trip with the new field set.
	var data: SettingsData = SettingsData.create_default()
	data.master_volume = 0.3
	data.sfx_volume = 0.7
	data.window_mode = SettingsData.WindowMode.WINDOWED
	data.camera_mode = SettingsData.CameraMode.HARD_LOCK
	_check(
		SettingsPersistence.save_settings(data, PERSIST_FIXTURE_PATH),
		"T1 save_settings succeeds with camera_mode set"
	)
	var loaded: SettingsData = SettingsPersistence.load_settings(PERSIST_FIXTURE_PATH)
	_check(
		loaded.camera_mode == SettingsData.CameraMode.HARD_LOCK,
		"T1 camera_mode round-trips as HARD_LOCK"
	)
	_check(loaded.equals(data), "T1 all fields round-trip (equals)")

	# Saving after recovery must leave the last readable backup intact.
	var backup_path := PERSIST_FIXTURE_PATH + ".bak"
	for missing_primary in [true, false]:
		DirAccess.copy_absolute(PERSIST_FIXTURE_PATH, backup_path)
		var backup_hash := FileAccess.get_sha256(backup_path)
		if missing_primary:
			DirAccess.remove_absolute(PERSIST_FIXTURE_PATH)
		else:
			var broken := FileAccess.open(PERSIST_FIXTURE_PATH, FileAccess.WRITE)
			broken.store_string("[unterminated")
			broken.close()
		_check(SettingsPersistence.load_settings(PERSIST_FIXTURE_PATH).equals(data), "T1 recovery loads the valid backup")
		_check(SettingsPersistence.save_settings(data, PERSIST_FIXTURE_PATH), "T1 recovered settings save successfully")
		_check(FileAccess.get_sha256(backup_path) == backup_hash, "T1 recovery preserves the previous settings backup")

	var cfg := ConfigFile.new()
	_check(cfg.load(PERSIST_FIXTURE_PATH) == OK, "T1 saved file re-reads")
	_check(
		int(cfg.get_value("camera", "camera_mode", -99)) == SettingsData.CameraMode.HARD_LOCK,
		"T1 file carries [camera] camera_mode=1"
	)
	_check(
		int(cfg.get_value("settings", "version", -99)) == SettingsData.CURRENT_SCHEMA_VERSION,
		"T1 schema version stays 1 (additive change)"
	)

	# Legacy file: exactly the developer's real settings.ini shape (no [camera]).
	_write_config(
		PERSIST_FIXTURE_PATH,
		{
			"settings": {"version": 1},
			"audio": {"master_volume": 0.3, "sfx_volume": 0.7},
			"display": {"window_mode": 1},
		}
	)
	var legacy: SettingsData = SettingsPersistence.load_settings(PERSIST_FIXTURE_PATH)
	_check(
		legacy.camera_mode == SettingsData.CameraMode.SMOOTH,
		"T1 legacy file without [camera] loads SMOOTH"
	)
	_check(
		is_equal_approx(legacy.master_volume, 0.3)
		and is_equal_approx(legacy.sfx_volume, 0.7)
		and legacy.window_mode == 1,
		"T1 legacy audio/display settings preserved exactly"
	)

	# Invalid values and wrong types must never block the rest from loading.
	_write_config(
		PERSIST_FIXTURE_PATH,
		{
			"settings": {"version": 1},
			"audio": {"master_volume": 0.5},
			"camera": {"camera_mode": "banana"},
		}
	)
	var invalid_string: SettingsData = SettingsPersistence.load_settings(PERSIST_FIXTURE_PATH)
	_check(
		invalid_string.camera_mode == SettingsData.CameraMode.SMOOTH
		and is_equal_approx(invalid_string.master_volume, 0.5),
		"T1 string camera_mode falls back to SMOOTH, audio survives"
	)

	_write_config(
		PERSIST_FIXTURE_PATH,
		{
			"settings": {"version": 1},
			"camera": {"camera_mode": 99},
		}
	)
	_check(
		SettingsPersistence.load_settings(PERSIST_FIXTURE_PATH).camera_mode
		== SettingsData.CameraMode.SMOOTH,
		"T1 unknown int camera_mode falls back to SMOOTH"
	)

	_write_config(
		PERSIST_FIXTURE_PATH,
		{
			"settings": {"version": 1},
			"camera": {"camera_mode": -3},
		}
	)
	_check(
		SettingsPersistence.load_settings(PERSIST_FIXTURE_PATH).camera_mode
		== SettingsData.CameraMode.SMOOTH,
		"T1 negative camera_mode falls back to SMOOTH"
	)

	_write_config(
		PERSIST_FIXTURE_PATH,
		{
			"settings": {"version": 1},
			"camera": {},
		}
	)
	_check(
		SettingsPersistence.load_settings(PERSIST_FIXTURE_PATH).camera_mode
		== SettingsData.CameraMode.SMOOTH,
		"T1 empty [camera] section falls back to SMOOTH"
	)

	_write_config(
		PERSIST_FIXTURE_PATH,
		{
			"settings": {"version": 1},
			"camera": {"camera_mode": 1.0},
		}
	)
	_check(
		SettingsPersistence.load_settings(PERSIST_FIXTURE_PATH).camera_mode
		== SettingsData.CameraMode.HARD_LOCK,
		"T1 float 1.0 accepted as HARD_LOCK (mirrors window_mode handling)"
	)


# =============================================================================
# T2 — SettingsManager preview / discard / save / restart
# =============================================================================
func _t2_manager() -> void:
	print("T2 SettingsManager camera mode APIs")
	_sm.persistence_path = MANAGER_FIXTURE_PATH
	_remove_settings_files(MANAGER_FIXTURE_PATH)
	_sm.load_settings()

	_check(
		int(_sm.get_camera_mode()) == SettingsData.CameraMode.SMOOTH,
		"T2 manager loads default SMOOTH"
	)
	_check(not _sm.has_unsaved_changes(), "T2 fresh load has no unsaved changes")

	_camera_mode_events.clear()
	_sm.set_camera_mode(SettingsData.CameraMode.HARD_LOCK)
	_check(
		_camera_mode_events == [SettingsData.CameraMode.HARD_LOCK],
		"T2 preview emits camera_mode_changed(1)"
	)
	_check(
		int(_sm.get_camera_mode()) == SettingsData.CameraMode.HARD_LOCK,
		"T2 pending camera mode updated"
	)
	_check(_sm.has_unsaved_changes(), "T2 preview marks unsaved changes")

	_camera_mode_events.clear()
	_sm.discard_changes()
	_check(
		_camera_mode_events == [SettingsData.CameraMode.SMOOTH],
		"T2 discard re-emits the saved mode (0) to live cameras"
	)
	_check(
		int(_sm.get_camera_mode()) == SettingsData.CameraMode.SMOOTH
		and not _sm.has_unsaved_changes(),
		"T2 discard restores SMOOTH and clears unsaved state"
	)

	_camera_mode_events.clear()
	_sm.set_camera_mode(9)
	_check(
		int(_sm.get_camera_mode()) == SettingsData.CameraMode.SMOOTH
		and _camera_mode_events.is_empty(),
		"T2 invalid mode rejected loudly with no side effects"
	)

	_sm.set_camera_mode(SettingsData.CameraMode.HARD_LOCK)
	_check(_sm.save_settings(), "T2 save_settings persists HARD_LOCK")
	_check(not _sm.has_unsaved_changes(), "T2 saved state is clean")
	_check(
		SettingsPersistence.load_settings(MANAGER_FIXTURE_PATH).camera_mode
		== SettingsData.CameraMode.HARD_LOCK,
		"T2 isolated settings file holds HARD_LOCK"
	)

	# Simulated restart: reload from disk.
	_sm.load_settings()
	_check(
		int(_sm.get_camera_mode()) == SettingsData.CameraMode.HARD_LOCK,
		"T2 restart keeps HARD_LOCK"
	)

	_sm.set_camera_mode(SettingsData.CameraMode.SMOOTH)
	_sm.discard_changes()
	_check(
		int(_sm.get_camera_mode()) == SettingsData.CameraMode.HARD_LOCK,
		"T2 discard after restart returns to the saved HARD_LOCK"
	)


# =============================================================================
# T3 — FollowCamera behaviour (synthetic, deterministic stepping)
# =============================================================================
func _t3_synthetic_follow_camera() -> void:
	print("T3 FollowCamera SMOOTH / HARD_LOCK behaviour")
	var grid: float = 1.0 / CAMERA_ZOOM
	var step: float = 1.0 / 60.0

	# A camera created while HARD_LOCK is selected must come up in HARD_LOCK —
	# this is the "new camera obtains the selected setting" path.
	_sm.set_camera_mode(SettingsData.CameraMode.HARD_LOCK)
	var camera: Camera2D = _make_synthetic_camera()
	_check(camera != null, "T3 synthetic FollowCamera instantiated")
	if camera == null:
		return
	_check(
		camera.get_camera_mode() == SettingsData.CameraMode.HARD_LOCK,
		"T3 new camera starts in the selected mode (HARD_LOCK)"
	)
	_check(not camera.position_smoothing_enabled, "T3 engine smoothing stays disabled")

	# ---- SMOOTH: easing, lag, look-ahead, convergence ----
	_sm.set_camera_mode(SettingsData.CameraMode.SMOOTH)
	_check(
		camera.get_camera_mode() == SettingsData.CameraMode.SMOOTH,
		"T3 live mode switch reaches the camera via the settings signal"
	)

	_synthetic_host.global_position = Vector2(500.0, 500.0)
	_synthetic_host.velocity = Vector2.ZERO
	camera._physics_process(step)
	_check(
		camera.global_position.is_equal_approx(Vector2(500.0, 500.0)),
		"T3 SMOOTH first step anchors to the player"
	)

	# Walk right at 300 units/s (5 units / physics step) for 0.5 s.
	for i in 30:
		_synthetic_host.global_position.x += 5.0
		_synthetic_host.velocity = Vector2(300.0, 0.0)
		camera._physics_process(step)
	var walk_lag: float = camera.global_position.distance_to(_synthetic_host.global_position)
	_check(
		walk_lag > 40.0 and walk_lag < 90.0,
		"T3 SMOOTH lags behind a steady walk (measured %.2f, analytic ~64.9)" % walk_lag
	)
	_check(
		camera.offset.length() > 5.0,
		"T3 SMOOTH look-ahead engages while moving (offset %.2f)" % camera.offset.length()
	)

	# Stop: the camera must converge onto the player. The per-frame pixel-grid
	# quantization leaves a small pre-existing resting dead zone: the ease step
	# (w * distance) stops escaping the current grid cell once distance drops
	# below ~0.5*grid/w ≈ 1.2 world units (≈8 screen px at zoom 6.5), which is
	# the same behavior the camera had before the mode split.
	_synthetic_host.velocity = Vector2.ZERO
	for i in 120:
		camera._physics_process(step)
	var stop_lag: float = camera.global_position.distance_to(_synthetic_host.global_position)
	_check(stop_lag < 2.0, "T3 SMOOTH converges after stopping (%.4f)" % stop_lag)
	_check(camera.offset.length() < 2.0, "T3 SMOOTH look-ahead decays when stopped")

	# Frame-rate independence: the same 0.25 s of easing, subdivided 15 vs 60
# times, must land on the same position (and on the analytic exp result).
# A frame-dependent implementation (fixed-weight lerp) would land ~16 units
# apart here, so the 1.0-unit tolerance is a sharp discriminator.
	var analytic: float = 200.0 - 100.0 * exp(-1.0)
	_synthetic_host.velocity = Vector2.ZERO
	_synthetic_host.global_position = Vector2(100.0, 100.0)
	camera._on_player_teleported(Vector2(100.0, 100.0))
	camera._physics_process(step)
	_synthetic_host.global_position = Vector2(200.0, 100.0)
	for i in 15:
		camera._physics_process(step)
	var pos_60: Vector2 = camera.global_position
	_synthetic_host.global_position = Vector2(100.0, 100.0)
	camera._on_player_teleported(Vector2(100.0, 100.0))
	camera._physics_process(step)
	_synthetic_host.global_position = Vector2(200.0, 100.0)
	for i in 60:
		camera._physics_process(step * 0.25)
	var pos_240: Vector2 = camera.global_position
	_check(
		absf(pos_60.x - analytic) < 1.0 and absf(pos_240.x - analytic) < 1.0,
		"T3 SMOOTH easing is frame-rate independent (15x1/60: %.4f, 60x1/240: %.4f, analytic %.4f)" % [pos_60.x, pos_240.x, analytic]
	)
	_check(
		absf(pos_60.x - pos_240.x) < 1.0,
		"T3 SMOOTH subdivision invariance (delta %.4f)" % absf(pos_60.x - pos_240.x)
	)

	# ---- HARD_LOCK: stiff damped tracking, offset-free ----
	_sm.set_camera_mode(SettingsData.CameraMode.HARD_LOCK)
	_check(
		camera.get_camera_mode() == SettingsData.CameraMode.HARD_LOCK,
		"T3 switch to HARD_LOCK reaches the camera"
	)

	# The switch itself anchors: one step brings the camera exactly onto the
	# player, so no SMOOTH debt can survive the mode change.
	_synthetic_host.velocity = Vector2.ZERO
	camera._physics_process(step)
	var switched: float = camera.global_position.distance_to(_synthetic_host.global_position)
	_check(
		switched < grid,
		"T3 HARD_LOCK anchors on the switch (%.4f)" % switched
	)

	# Damped start: the first step of a walk from rest covers only a fraction
	# of the player's own 5-unit step, then ramps up — the camera no longer
	# mirrors the player's velocity 1:1 from the very first frame.
	var before: Vector2 = camera.global_position
	_synthetic_host.global_position.x += 5.0
	_synthetic_host.velocity = Vector2(300.0, 0.0)
	camera._physics_process(step)
	var first_step: float = camera.global_position.x - before.x
	var after_first: Vector2 = camera.global_position
	_synthetic_host.global_position.x += 5.0
	camera._physics_process(step)
	var second_step: float = camera.global_position.x - after_first.x
	_check(
		first_step < 2.5 and second_step > first_step,
		"T3 HARD_LOCK starts damped (first step %.2f, then %.2f, of 5.0)" % [first_step, second_step]
	)

	# Steady walk: the lag stays small and bounded (analytic ~14.3 units at
	# 300 u/s with the 18/s rate) and stays dramatically tighter than
	# SMOOTH's ~65 units measured above.
	for i in 30:
		_synthetic_host.global_position.x += 5.0
		camera._physics_process(step)
	var lock_lag: float = camera.global_position.distance_to(_synthetic_host.global_position)
	_check(
		lock_lag > 8.0 and lock_lag < 28.0,
		"T3 HARD_LOCK keeps a tight bounded lag while walking (measured %.2f, analytic ~14.3)" % lock_lag
	)
	_check(
		camera.offset == Vector2.ZERO,
		"T3 HARD_LOCK carries no look-ahead offset"
	)

	# Stop: the camera settles onto the player (same small grid-quantization
	# dead zone as SMOOTH).
	_synthetic_host.velocity = Vector2.ZERO
	for i in 120:
		camera._physics_process(step)
	var lock_stop: float = camera.global_position.distance_to(_synthetic_host.global_position)
	_check(
		lock_stop < 1.5,
		"T3 HARD_LOCK converges after stopping (%.4f)" % lock_stop
	)

	# ---- Residual state: no smoothing survives a switch into HARD_LOCK ----
	_sm.set_camera_mode(SettingsData.CameraMode.SMOOTH)
	for i in 20:
		_synthetic_host.global_position.x += 5.0
		_synthetic_host.velocity = Vector2(300.0, 0.0)
		camera._physics_process(step)
	var smooth_lag: float = camera.global_position.distance_to(_synthetic_host.global_position)
	_check(smooth_lag > 20.0, "T3 smooth lag re-built before switch (%.2f)" % smooth_lag)
	_sm.set_camera_mode(SettingsData.CameraMode.HARD_LOCK)
	_synthetic_host.global_position.x += 5.0
	camera._physics_process(step)
	var after_switch: float = camera.global_position.distance_to(_synthetic_host.global_position)
	_check(
		after_switch < grid,
		"T3 HARD_LOCK drops all residual smoothing in one step (%.4f)" % after_switch
	)

	# ---- Switching back to SMOOTH resumes from the player, never stale debt ----
	_sm.set_camera_mode(SettingsData.CameraMode.SMOOTH)
	_synthetic_host.global_position.x += 5.0
	camera._physics_process(step)
	var reanchor: float = camera.global_position.distance_to(_synthetic_host.global_position)
	_check(
		reanchor < grid,
		"T3 SMOOTH re-anchors on switch-back (%.4f)" % reanchor
	)
	for i in 20:
		_synthetic_host.global_position.x += 5.0
		camera._physics_process(step)
	_check(
		camera.global_position.distance_to(_synthetic_host.global_position) > 20.0,
		"T3 SMOOTH easing resumes normally after the round trip"
	)

	# ---- Teleport: snap, never glide ----
	_synthetic_host.global_position += Vector2(5000.0, 0.0)
	_synthetic_host.velocity = Vector2.ZERO
	camera._physics_process(step)
	var teleport_dist: float = camera.global_position.distance_to(_synthetic_host.global_position)
	_check(
		teleport_dist < grid,
		"T3 SMOOTH snaps across a teleport (%.4f)" % teleport_dist
	)

	# ---- Negative world coordinates, HARD_LOCK quantization ----
	_sm.set_camera_mode(SettingsData.CameraMode.HARD_LOCK)
	var negative_pos := Vector2(-1234.567, -876.543)
	_synthetic_host.global_position = negative_pos
	_synthetic_host.velocity = Vector2.ZERO
	camera._physics_process(step)
	var negative_expected: Vector2 = negative_pos.snapped(Vector2(grid, grid))
	_check(
		camera.global_position.is_equal_approx(negative_expected),
		"T3 HARD_LOCK handles negative coordinates (%s)" % str(camera.global_position)
	)
	_check(
		not negative_expected.is_equal_approx(negative_pos),
		"T3 quantization actually moved the non-grid position"
	)

	_synthetic_host.queue_free()
	_synthetic_host = null
	await _tree.process_frame
	_check(true, "T3 synthetic camera cleaned up")


# =============================================================================
# T4 — Real gameplay session (game_root.tscn)
# =============================================================================
func _t4_real_session_camera() -> void:
	print("T4 real session camera (game_root.tscn)")

	_sm.set_camera_mode(SettingsData.CameraMode.HARD_LOCK)

	var game_root: Node = (load(GAME_ROOT_SCENE_PATH) as PackedScene).instantiate()
	_tree.root.add_child(game_root)
	await _tree.process_frame
	await _tree.process_frame

	var player: Node2D = game_root.find_child("player", true, false) as Node2D
	_check(player != null, "T4 session player present")
	if player == null:
		game_root.queue_free()
		return

	var camera: Camera2D = player.get_node_or_null("Camera2D") as Camera2D
	_check(
		camera != null and camera.has_method("get_camera_mode"),
		"T4 player camera is a FollowCamera"
	)
	if camera == null:
		game_root.queue_free()
		return

	_check(
		camera.get_camera_mode() == SettingsData.CameraMode.HARD_LOCK,
		"T4 session starts in the saved HARD_LOCK mode"
	)
	_check(not camera.position_smoothing_enabled, "T4 engine smoothing disabled in session")
	var home_zone := ZoneRegistry.get_zone("environment_a")
	_check(
		home_zone != null
		and camera.limit_left == home_zone.camera_limit_left
		and camera.limit_top == home_zone.camera_limit_top
		and camera.limit_right == home_zone.camera_limit_right
		and camera.limit_bottom == home_zone.camera_limit_bottom,
		"T4 zone limits applied unchanged (%d/%d/%d/%d)" % [camera.limit_left, camera.limit_top, camera.limit_right, camera.limit_bottom]
	)
	var room_zoom := camera.zoom
	var grid: float = 1.0 / room_zoom.x

	# Tight damped tracking inside the zone, at two positions: the camera
	# converges onto (and stays with) the player, without ever carrying an
	# offset. 40 physics frames is far past the 18/s settle time (~0.5 s).
	for target: Vector2 in [Vector2(615.0, 420.0), Vector2(622.0, 419.5)]:
		player.global_position = target
		for i in 40:
			await _tree.physics_frame
		var expected: Vector2 = _expected_camera_center(camera, target, grid)
		_check(
			camera.global_position.distance_to(expected) < 1.0,
			"T4 HARD_LOCK converges tightly on the player at %s (camera %s, lag %.4f)" % [str(target), str(camera.global_position), camera.global_position.distance_to(expected)]
		)
	_check(camera.offset == Vector2.ZERO, "T4 HARD_LOCK offset-free in session")

	# Live switch to SMOOTH; camera converges on the stationary player (2.0
	# tolerance = the grid-quantization resting dead zone, ≈1.2 units max).
	_sm.set_camera_mode(SettingsData.CameraMode.SMOOTH)
	await _tree.create_timer(0.4).timeout
	_check(camera.zoom.is_equal_approx(room_zoom), "T4 camera mode switch preserves authored room zoom")
	var converged: Vector2 = _expected_camera_center(camera, player.global_position, grid)
	_check(
		camera.global_position.distance_to(converged) < 2.0,
		"T4 SMOOTH converges in the session (%.4f)" % camera.global_position.distance_to(converged)
	)

	# GameState.set_player_location (the door/teleport path, < snap distance)
	# must snap the camera within the next physics frames, never glide.
	# Resolved via node lookup: autoload identifiers are not visible to an
	# entry script's first compile pass under --script on Godot 4.7 (the same
	# reason this harness must not reference them directly anywhere).
	var game_state: Node = _tree.root.get_node_or_null("GameState")
	_check(game_state != null, "T4 GameState autoload present")
	var teleport_target: Vector2 = player.global_position + Vector2(-8.0, 0.0)
	player.global_position = teleport_target
	game_state.set_player_location(teleport_target, String(game_state.current_zone_id))
	await _tree.physics_frame
	await _tree.physics_frame
	var teleport_expected: Vector2 = _expected_camera_center(camera, teleport_target, grid)
	_check(
		camera.global_position.distance_to(teleport_expected) < grid,
		"T4 teleport snaps instead of gliding (%.4f)" % camera.global_position.distance_to(teleport_expected)
	)

	game_root.queue_free()
	await _tree.process_frame
	_check(true, "T4 session cleaned up")


# =============================================================================
# T5 — SettingsPanel scene (UI)
# =============================================================================
func _t5_settings_panel() -> void:
	print("T5 settings panel integration")
	_sm.persistence_path = MANAGER_FIXTURE_PATH
	_remove_settings_files(MANAGER_FIXTURE_PATH)
	_sm.load_settings()
	_sm.set_camera_mode(SettingsData.CameraMode.HARD_LOCK)
	_check(_sm.save_settings(), "T5 setup: saved HARD_LOCK")

	var panel: Control = (load(PANEL_SCENE_PATH) as PackedScene).instantiate() as Control
	_tree.root.add_child(panel)
	await _tree.process_frame
	panel.visible = true
	panel.connect(&"close_requested", _on_panel_close_requested)
	panel.prepare_for_open()
	await _tree.process_frame
	await _tree.process_frame

	# The CAMERA MODE row is a Village-style stepper: its authored options
	# must carry the stable CameraMode ids, never positional assumptions.
	var camera_row: Control = panel.camera_row
	_check(camera_row != null, "T5 CAMERA MODE stepper row present")
	if camera_row == null:
		panel.queue_free()
		return
	var camera_options: Array = camera_row.options
	_check(
		camera_options[0]["text"] == "SMOOTH" and camera_options[1]["text"] == "HARD LOCK",
		"T5 stepper options are SMOOTH / HARD LOCK"
	)
	_check(
		int(camera_options[0]["id"]) == SettingsData.CameraMode.SMOOTH
		and int(camera_options[1]["id"]) == SettingsData.CameraMode.HARD_LOCK,
		"T5 stepper option ids are the stable camera mode values"
	)
	_check(
		int(camera_row.get_value()) == SettingsData.CameraMode.HARD_LOCK,
		"T5 stepper shows the saved HARD_LOCK after load"
	)
	_check(
		not _sm.has_unsaved_changes(),
		"T5 loading settings into the UI did not mark them modified"
	)

	# Programmatic refresh must not emit a player-edit signal.
	var emissions: Array[int] = []
	camera_row.choice_committed.connect(func(id: int): emissions.append(id))
	panel._load_settings_into_ui()
	_check(
		emissions.is_empty(),
		"T5 programmatic camera-mode refresh is signal-free"
	)

	# Player steps to SMOOTH: preview + unsaved, not yet saved.
	_close_requests = 0
	camera_row.step_value(-1)
	_check(
		int(camera_row.get_value()) == SettingsData.CameraMode.SMOOTH,
		"T5 stepping reaches SMOOTH"
	)
	_check(
		int(_sm.get_camera_mode()) == SettingsData.CameraMode.SMOOTH,
		"T5 step stages SMOOTH in pending settings (live preview path)"
	)
	_check(
		_sm.has_unsaved_changes() and _camera_mode_events.back() == SettingsData.CameraMode.SMOOTH,
		"T5 preview marks unsaved and reached the live-mode signal"
	)
	# Steppers clamp at the bounds; they never wrap.
	camera_row.step_value(-1)
	_check(
		int(camera_row.get_value()) == SettingsData.CameraMode.SMOOTH,
		"T5 stepping past SMOOTH clamps instead of wrapping"
	)

	# BACK with unsaved changes must open the existing dialog; CANCEL keeps
	# the previewed value and only closes the dialog.
	panel.back_button.pressed.emit()
	_check(panel.unsaved_settings.visible, "T5 BACK with unsaved changes shows the dialog")
	panel.cancel_button.pressed.emit()
	await _tree.create_timer(0.3).timeout
	_check(
		not panel.unsaved_settings.visible
		and int(_sm.get_camera_mode()) == SettingsData.CameraMode.SMOOTH,
		"T5 CANCEL closes only the dialog and retains the preview"
	)
	_check(_close_requests == 0, "T5 no close while the preview is retained")

	# DISCARD restores the saved mode everywhere: pending, UI, live signal.
	_camera_mode_events.clear()
	panel.discard_button.pressed.emit()
	_check(
		int(_sm.get_camera_mode()) == SettingsData.CameraMode.HARD_LOCK,
		"T5 DISCARD restores the saved HARD_LOCK in pending settings"
	)
	_check(
		int(camera_row.get_value()) == SettingsData.CameraMode.HARD_LOCK,
		"T5 DISCARD restores the stepper value"
	)
	_check(
		_camera_mode_events == [SettingsData.CameraMode.HARD_LOCK],
		"T5 DISCARD pushes the restored mode to live cameras"
	)
	_check(not _sm.has_unsaved_changes(), "T5 DISCARD leaves a clean state")
	_check(_close_requests == 1, "T5 DISCARD closes the panel through close_requested")

	# APPLY saves the previewed value; a reload ("restart") keeps it.
	_close_requests = 0
	camera_row.step_value(-1)
	panel.apply_button.pressed.emit()
	_check(
		int(_sm.get_camera_mode()) == SettingsData.CameraMode.SMOOTH
		and not _sm.has_unsaved_changes(),
		"T5 APPLY commits the previewed SMOOTH"
	)
	_check(
		SettingsPersistence.load_settings(MANAGER_FIXTURE_PATH).camera_mode
		== SettingsData.CameraMode.SMOOTH,
		"T5 APPLY wrote SMOOTH to the settings file"
	)
	_check(_close_requests == 1, "T5 APPLY closes the panel")
	_sm.load_settings()
	_check(
		int(_sm.get_camera_mode()) == SettingsData.CameraMode.SMOOTH,
		"T5 restart keeps the applied SMOOTH"
	)

	# ESC keeps the established SettingsPanel behavior (acts as Back).
	_close_requests = 0
	_inject_escape()
	await _tree.process_frame
	await _tree.process_frame
	_check(
		_close_requests == 1,
		"T5 ESC acts as BACK when no unsaved changes exist (%d)" % _close_requests
	)

	# ESC while the unsaved-changes dialog is showing cancels the dialog
	# first (the dialog keeps its priority over "go back"). After APPLY the
	# stepper sits on SMOOTH, so stepping UP reaches HARD_LOCK.
	camera_row.step_value(1)
	_check(_sm.has_unsaved_changes(), "T5 pre-dialog state has unsaved changes")
	panel.back_button.pressed.emit()
	_check(panel.unsaved_settings.visible, "T5 BACK re-opens the unsaved dialog")
	_inject_escape()
	await _tree.create_timer(0.2).timeout
	_check(
		not panel.unsaved_settings.visible,
		"T5 ESC cancels the open unsaved dialog"
	)
	_check(_close_requests == 1, "T5 ESC on the dialog does not close the panel")
	# Normalize the state for teardown (discard the pending preview).
	_sm.discard_changes()
	panel.queue_free()
	await _tree.process_frame
	_check(true, "T5 panel cleaned up")

	# Focus chain, category switching and layout on a fresh instance.
	var panel2: Control = (load(PANEL_SCENE_PATH) as PackedScene).instantiate() as Control
	_tree.root.add_child(panel2)
	await _tree.process_frame
	panel2.visible = true
	await _tree.process_frame

	var master_row2: Control = panel2.master_row
	var sfx_row2: Control = panel2.sfx_row
	var camera_row2: Control = panel2.camera_row
	var fullscreen_row2: Control = panel2.fullscreen_row
	var categories2: Array = panel2.categories
	var back2: Control = panel2.back_button
	var apply2: Control = panel2.apply_button

	# Vertical chain inside the AUDIO category (the default selection).
	_check(
		master_row2.focus_neighbor_bottom == master_row2.get_path_to(sfx_row2),
		"T5 MASTER VOLUME down targets SFX VOLUME"
	)
	_check(
		sfx_row2.focus_neighbor_top == sfx_row2.get_path_to(master_row2),
		"T5 SFX up targets MASTER VOLUME"
	)
	_check(
		sfx_row2.focus_neighbor_bottom == sfx_row2.get_path_to(panel2.music_row)
		and panel2.music_row.focus_neighbor_bottom == panel2.music_row.get_path_to(back2),
		"T5 SFX down reaches MUSIC and MUSIC down reaches BACK"
	)
	# Focusing a category selects it and re-wires the visible rows. The old
	# group is hidden synchronously; the new one fades in over ~0.16 s.
	categories2[1].grab_focus()
	await _tree.create_timer(0.25).timeout
	_check(
		camera_row2.is_visible_in_tree() and not master_row2.is_visible_in_tree(),
		"T5 focusing CAMERA shows only its rows"
	)
	_check(
		camera_row2.focus_neighbor_top == camera_row2.get_path_to(categories2[1]),
		"T5 CAMERA row up targets the CAMERA category"
	)
	_check(
		camera_row2.focus_neighbor_bottom == camera_row2.get_path_to(back2),
		"T5 CAMERA row down targets BACK"
	)
	# Left/Right on a row must step the value, not move focus: the native
	# focus moves are routed to the row's invisible catchers.
	_check(
		camera_row2.get_node(camera_row2.focus_neighbor_left).name == "LeftCatcher",
		"T5 row left neighbor is its focus catcher"
	)
	_check(
		camera_row2.get_node(camera_row2.focus_neighbor_right).name == "RightCatcher",
		"T5 row right neighbor is its focus catcher"
	)

	var focus_ok: bool = true
	var focusables: Array = [
		master_row2,
		sfx_row2,
		camera_row2,
		fullscreen_row2,
		back2,
		apply2,
		panel2.discard_button,
		panel2.cancel_button,
	]
	for category: Control in categories2:
		focusables.append(category)
	for control: Control in focusables:
		if control.focus_mode != Control.FOCUS_ALL:
			focus_ok = false
	_check(focus_ok, "T5 all panel controls keep FOCUS_ALL")

	# Volume rows step and stay on the 5% grid.
	var master_before: float = float(master_row2.get_value())
	master_row2.step_value(-1)
	_check(
		is_equal_approx(float(master_row2.get_value()), master_before - 0.05),
		"T5 MASTER VOLUME steps by 5%"
	)
	master_row2.set_value_no_signal(master_before)

	# Layout: the visible rows stack in order and nothing clips.
	var content_rect: Rect2 = panel2.content_root.get_global_rect()
	var camera_rect: Rect2 = camera_row2.get_global_rect()
	_check(
		content_rect.encloses(camera_rect),
		"T5 camera row inside the content rect %s / %s" % [str(content_rect), str(camera_rect)]
	)
	_check(
		camera_rect.size.x > 150.0 and camera_rect.size.y >= 34.0,
		"T5 camera row usable size %s" % str(camera_rect.size)
	)
	var bottom_bar: Control = panel2.get_node("ContentRoot/Layout/Body/RowsColumn/BottomBar")
	_check(
		bottom_bar.get_global_rect().end.y <= content_rect.end.y,
		"T5 buttons row not clipped below the content"
	)
	_check(
		camera_row2.get_global_rect().size.y >= 30.0,
		"T5 camera row has real height %.1f" % camera_row2.get_global_rect().size.y
	)

	panel2.queue_free()
	await _tree.process_frame


# =============================================================================
# T6 — cleanup + isolation hygiene
# =============================================================================
func _t6_cleanup() -> void:
	print("T6 cleanup")
	_sm.persistence_path = SettingsPersistence.SETTINGS_PATH
	_remove_settings_files(MANAGER_FIXTURE_PATH)
	_remove_settings_files(PERSIST_FIXTURE_PATH)
	_check(
		not FileAccess.file_exists(MANAGER_FIXTURE_PATH)
		and not FileAccess.file_exists(PERSIST_FIXTURE_PATH),
		"T6 fixture files removed"
	)
	_check(
		not FileAccess.file_exists(SettingsPersistence.SETTINGS_PATH),
		"T6 isolated settings.ini untouched by this test"
	)


# =============================================================================
# Helpers
# =============================================================================

func _check(condition: bool, label: String) -> void:
	_checks += 1
	if condition:
		return
	_failures += 1
	print("FAIL: ", label)


func _on_camera_mode_changed(camera_mode: int) -> void:
	_camera_mode_events.append(camera_mode)


func _on_panel_close_requested() -> void:
	_close_requests += 1


## Builds a standalone CharacterBody2D + FollowCamera pair with wide limits so
## the follow math can be measured without zone clamping, and disables engine
## stepping so every step in the test is deterministic and explicit.
func _make_synthetic_camera() -> Camera2D:
	_synthetic_host = CharacterBody2D.new()
	_tree.root.add_child(_synthetic_host)

	var follow_script: GDScript = load(FOLLOW_CAMERA_SCRIPT_PATH) as GDScript
	if follow_script == null or not follow_script.can_instantiate():
		push_error("camera_mode_test: FollowCamera script could not be compiled/instantiated")
		return null
	var camera: Camera2D = follow_script.new() as Camera2D
	if camera == null:
		push_error("camera_mode_test: FollowCamera instance has the wrong type")
		return null
	camera.zoom = Vector2(CAMERA_ZOOM, CAMERA_ZOOM)
	camera.limit_left = -100000
	camera.limit_top = -100000
	camera.limit_right = 100000
	camera.limit_bottom = 100000
	_synthetic_host.add_child(camera)
	camera.set_physics_process(false)
	return camera


## The camera target the real FollowCamera must arrive at for a player position:
## clamp to limits -> snap to the art-pixel grid -> re-clamp (its own helpers).
func _expected_camera_center(camera: Camera2D, position: Vector2, grid: float) -> Vector2:
	var expected: Vector2 = camera._clamp_center_to_limits(position)
	return camera._clamp_center_to_limits(expected.snapped(Vector2(grid, grid)))


func _inject_escape() -> void:
	var press := InputEventKey.new()
	press.physical_keycode = KEY_ESCAPE
	press.pressed = true
	Input.parse_input_event(press)
	var release := InputEventKey.new()
	release.physical_keycode = KEY_ESCAPE
	release.pressed = false
	Input.parse_input_event(release)


func _write_config(path: String, values: Dictionary) -> void:
	var config := ConfigFile.new()
	for section: String in values.keys():
		var section_values: Dictionary = values[section]
		for key: String in section_values.keys():
			config.set_value(section, key, section_values[key])
	var error: Error = config.save(path)
	_check(error == OK, "fixture written: " + path)


func _remove_settings_files(path: String) -> void:
	for suffix: String in ["", ".bak", ".tmp"]:
		var file_path: String = path + suffix
		if FileAccess.file_exists(file_path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(file_path))
