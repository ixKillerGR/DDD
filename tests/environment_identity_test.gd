extends SceneTree

## environment_identity_test.gd — Stage B / Phase P1 verification harness.
##
## VERIFIED SCOPE (save schemas v10/v11/v12/v13; v10 = approved "Policy A"
## environment identity, v11 = stranger-door conversation milestone,
## v12 = accumulated gameplay clock + door-knock timing/state; v13 = world time):
##   - PlayerData.current_environment_id: defaults, serialization, restore,
##     reset.
##   - GameState migrations: legacy v6/v7/v8/v9 saves acquire "home"; every
##     legacy save (<= v11) defaults the v11 door milestone and the v12
##     gameplay-time / knock fields safely; the v7-and-earlier announcement
##     backfill is preserved; gameplay data
##     is preserved field by field; migrated saves rewrite as the current grouped schema.
##   - GameState APIs: read-only current_environment_id,
##     set_active_environment(), set_player_location_in_environment()
##     (atomic commit, consistent signals), legacy set_player_location(),
##     the v11 has_/mark_intro_door_conversation_done() accessors, and the
##     v12 gameplay-clock / knock accessors (defaults exercised here; the
##     full mission flow is covered by door_knock_test.gd).
##   - GameRoot startup selection: new profile -> Home; saved "home" ->
##     Home at the saved position; unregistered id -> loud failure; empty id
##     alongside a saved location -> loud failure; failures never write.
##   - Backup recovery during migration, future-version lockout, malformed
##     module data, reset (New Game), and no-write loads of an unchanged
##     current-version save.
##
## HOW TO RUN
##   A. Standalone (recommended):
##        Godot --headless --script res://tests/environment_identity_test.gd
##      Exit code 0 = all checks passed; 1 = at least one failure.
##   B. From a wrapping SceneTree script (used by automated agents):
##        var runner: Object = load("res://tests/environment_identity_test.gd").new()
##        var failures: int = await runner.run_all(self)
##
## DATA SAFETY: _init() redirects application/config/name to a disposable
## user-data profile BEFORE the engine adds the autoloads, so even the
## boot-time GameState load cannot read the developer's real save. Every
## fixture is written inside the isolated profile only; this script never
## opens a save path that is not under its isolated user:// directory.
## (The isolation behavior was proven by a standalone probe run against the
## unmodified project before this file was added.)

const ISOLATED_PROFILE := "HorrorEnvIdentityTest"
## These must match GameState.SAVE_PATH / GameState.BACKUP_PATH.
const SAVE_PATH := "user://game_progress.save"
const BACKUP_PATH := "user://game_progress.backup"

var _tree: SceneTree
var _gs: Node
var _checks: int = 0
var _failures: int = 0


func _init() -> void:
	# Runs when the engine instantiates this main-loop script, BEFORE the
	# autoloads are added to the tree.
	ProjectSettings.set_setting("application/config/name", ISOLATED_PROFILE)


func _initialize() -> void:
	call_deferred("_main_loop_entry")


## Standalone entry (main-loop mode).
func _main_loop_entry() -> void:
	var failures: int = await run_all(self)
	var verdict: String = "PASS" if failures == 0 else "FAIL"
	print("== environment_identity_test: ", verdict, " (", failures, " failures / ", _checks, " checks) ==")
	quit(1 if failures > 0 else 0)


## Wrapper entry. Returns the number of failed checks.
func run_all(tree: SceneTree) -> int:
	_tree = tree
	print("===== environment_identity_test (Stage B / Phase P1) ", Time.get_datetime_string_from_system(), " =====")
	print("isolated user://: ", ProjectSettings.globalize_path("user://"))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://"))

	_gs = _tree.root.get_node_or_null("GameState")
	_check(_gs != null, "GameState autoload present")
	if _gs == null:
		return _failures

	# Bootstrap isolation: the autoload's boot load must have used the isolated
	# profile (fresh defaults), never the developer's real save.
	_check(
		_gs.current_zone_id == "" and _gs.player_name == "" and not _gs.has_saved_player_position(),
		"bootstrap isolation: GameState boot-loaded fresh defaults from the isolated profile"
	)

	await _t1_fresh_defaults()
	await _t2_migrate_v6_flat()
	await _t3_migrate_v7_flat()
	await _t4_migrate_v8_grouped()
	await _t5_migrate_v9_grouped()
	await _t6_v10_to_v11_migration_and_round_trip()
	await _t7_backup_recovery_during_migration()
	await _t8_future_version_lockout()
	await _t9_invalid_module_data()
	await _t10_no_write_on_unchanged_current_load()
	await _t11_location_apis_and_signal_consistency()
	await _t12_reset_behavior()
	await _t13_game_root_new_profile()
	await _t14_game_root_home_restore()
	await _t15_game_root_anomalies()
	await _t16_door_milestone_accessors()
	await _t17_cleanup()

	print("== checks: ", _checks, "  failures: ", _failures, " ==")
	return _failures


# =============================================================================
# T1 — fresh profile defaults
# =============================================================================
func _t1_fresh_defaults() -> void:
	print("T1 fresh profile defaults")
	_remove_fixture_files()
	_gs.load_game()
	_check(not _gs.has_saved_player_position(), "T1 position not saved")
	_check(_gs.player_position == Vector2.ZERO, "T1 position defaults to ZERO")
	_check(_gs.player_name == "", "T1 name empty")
	_check(_gs.current_zone_id == "", "T1 camera zone empty")
	_check(_gs.current_environment_id == "", "T1 environment identity empty")
	_check(is_equal_approx(_gs.gameplay_time_seconds, 0.0), "T1 gameplay time defaults to 0.0")
	_check(_gs.world_time_milliseconds == 64800000, "T1 world time defaults to Day 1 18:00")
	_check(not _gs.has_progress(), "T1 has_progress() false")
	_check(not FileAccess.file_exists(SAVE_PATH), "T1 load with no file wrote nothing")


# =============================================================================
# T2 — v6 flat save migration
# =============================================================================
func _t2_migrate_v6_flat() -> void:
	print("T2 v6 flat save migration")
	_remove_fixture_files()
	_write_json(
		SAVE_PATH,
		{
			"version": 6,
			"player_position": {"x": 10.0, "y": 20.0},
			"player_position_saved": true,
			"player_name": "V6Player",
			"current_zone_id": "environment_b",
			# Obsolete field the current build no longer reads; must load safely.
			"pc_cutscene_done": true,
			"current_objective_text": "find the keys",
			"objective_cutscene_seen_text": "",
			"is_secret_route": false,
			"power_turned_on": false,
		}
	)
	_gs.load_game()
	_check(_gs.player_name == "V6Player", "T2 name preserved")
	_check(_gs.player_position == Vector2(10.0, 20.0), "T2 position preserved")
	_check(_gs.has_saved_player_position(), "T2 saved-position flag preserved")
	_check(_gs.current_zone_id == "environment_b", "T2 camera zone preserved")
	_check(_gs.current_objective_text == "find the keys", "T2 objective preserved")
	_check(_gs.has_seen_objective_cutscene("find the keys"), "T2 pre-v7 announcement backfill preserved")
	_check(not _gs.has_answered_intro_phone_call(), "T2 intro milestone defaults false for v6")
	_check(not _gs.has_intro_door_conversation_done(), "T2 door milestone defaults false for v6")
	_check(_gs.current_environment_id == "home", "T2 environment identity backfilled to home")
	var doc: Dictionary = _read_json(SAVE_PATH)
	_check(int(doc.get("version", -1)) == _gs.CURRENT_SAVE_VERSION, "T2 rewritten as the current grouped schema")
	var player_section: Dictionary = doc.get("player_data", {})
	_check(String(player_section.get("current_environment_id", "")) == "home", "T2 identity persisted in file")


# =============================================================================
# T3 — v7 flat save migration (marker must NOT be backfilled)
# =============================================================================
func _t3_migrate_v7_flat() -> void:
	print("T3 v7 flat save migration")
	_remove_fixture_files()
	_write_json(
		SAVE_PATH,
		{
			"version": 7,
			"player_position": {"x": 1.0, "y": 2.0},
			"player_position_saved": true,
			"player_name": "V7Player",
			"current_zone_id": "environment_a",
			# Obsolete field the current build no longer reads; must load safely.
			"pc_cutscene_done": false,
			"current_objective_text": "legacy objective",
			"objective_cutscene_seen_text": "",
			"is_secret_route": false,
			"power_turned_on": true,
		}
	)
	_gs.load_game()
	_check(_gs.player_name == "V7Player", "T3 name preserved")
	_check(_gs.current_objective_text == "legacy objective", "T3 objective preserved")
	_check(not _gs.has_seen_objective_cutscene("legacy objective"), "T3 v7+ marker NOT backfilled")
	_check(_gs.power_turned_on, "T3 power preserved")
	_check(_gs.current_environment_id == "home", "T3 environment identity backfilled to home")
	_check(int(_read_json(SAVE_PATH).get("version", -1)) == _gs.CURRENT_SAVE_VERSION, "T3 rewritten as the current grouped schema")


# =============================================================================
# T4 — v8 grouped save migration
# =============================================================================
func _t4_migrate_v8_grouped() -> void:
	print("T4 v8 grouped save migration")
	_remove_fixture_files()
	var fixture: Dictionary = _grouped_fixture(8, null, true, Vector2(30.0, 40.0))
	fixture["player_data"]["player_name"] = "V8Player"
	fixture["story_data"]["is_secret_route"] = true
	fixture["story_data"].erase("intro_phone_call_done")
	_write_json(SAVE_PATH, fixture)
	_gs.load_game()
	_check(_gs.player_name == "V8Player", "T4 name preserved")
	_check(_gs.player_position == Vector2(30.0, 40.0), "T4 position preserved")
	_check(_gs.current_zone_id == "environment_a", "T4 camera zone preserved")
	_check(_gs.is_secret_route, "T4 secret route preserved")
	_check(_gs.power_turned_on, "T4 power preserved")
	_check(_gs.current_objective_text == "fixture objective", "T4 objective preserved")
	_check(not _gs.has_answered_intro_phone_call(), "T4 intro milestone defaults false for v8")
	_check(not _gs.has_intro_door_conversation_done(), "T4 door milestone defaults false for v8")
	_check(not _gs.has_intro_phone_call_finished(), "T4 conversation-finished fact defaults false for v8")
	_check(not _gs.has_intro_door_knock_scheduled(), "T4 knock schedule defaults to unscheduled for v8")
	_check(_gs.current_environment_id == "home", "T4 environment identity backfilled to home")
	_check(int(_read_json(SAVE_PATH).get("version", -1)) == _gs.CURRENT_SAVE_VERSION, "T4 rewritten as the current grouped schema")


# =============================================================================
# T5 — v9 grouped save migration
# =============================================================================
func _t5_migrate_v9_grouped() -> void:
	print("T5 v9 grouped save migration")
	_remove_fixture_files()
	var fixture: Dictionary = _grouped_fixture(9, null, true, Vector2(7.0, 8.0))
	fixture["player_data"]["player_name"] = "V9Player"
	fixture["player_data"]["current_zone_id"] = "environment_b"
	_write_json(SAVE_PATH, fixture)
	_gs.load_game()
	_check(_gs.player_name == "V9Player", "T5 name preserved")
	_check(_gs.player_position == Vector2(7.0, 8.0), "T5 position preserved")
	_check(_gs.current_zone_id == "environment_b", "T5 camera zone preserved")
	_check(_gs.current_objective_text == "fixture objective", "T5 objective preserved")
	_check(_gs.has_seen_objective_cutscene("fixture objective"), "T5 announcement marker preserved")
	_check(_gs.has_answered_intro_phone_call(), "T5 intro milestone preserved (v9)")
	_check(not _gs.has_intro_door_conversation_done(), "T5 door milestone defaults false for v9")
	_check(_gs.power_turned_on, "T5 power preserved")
	_check(_gs.current_environment_id == "home", "T5 environment identity backfilled to home")
	var doc: Dictionary = _read_json(SAVE_PATH)
	_check(int(doc.get("version", -1)) == _gs.CURRENT_SAVE_VERSION, "T5 rewritten as the current grouped schema")
	var story_section: Dictionary = doc.get("story_data", {})
	_check(bool(story_section.get("intro_phone_call_done", false)), "T5 intro milestone persisted in file")
	_check(not bool(story_section.get("intro_door_conversation_done", true)), "T5 door milestone persisted false in file")
	_check(not bool(story_section.get("intro_phone_call_finished", true)), "T5 conversation-finished fact persisted false in file")
	_check(not bool(story_section.get("intro_door_knock_triggered", true)), "T5 knock-triggered fact persisted false in file")


# =============================================================================
# T6 — v10 grouped save migrates to v13 (including v11/v12 fields) + round-trip
# =============================================================================
func _t6_v10_to_v11_migration_and_round_trip() -> void:
	print("T6 v10 save migrates to v13 + explicit save round-trip")
	_remove_fixture_files()
	var fixture: Dictionary = _grouped_fixture(10, "home", true, Vector2(50.0, 60.0))
	fixture["player_data"]["player_name"] = "V10Player"
	fixture["player_data"]["current_zone_id"] = "environment_b"
	_write_json(SAVE_PATH, fixture)
	_gs.load_game()
	_check(_gs.current_environment_id == "home", "T6 identity preserved verbatim through the migration")
	_check(_gs.player_name == "V10Player", "T6 name loaded")
	_check(_gs.player_position == Vector2(50.0, 60.0), "T6 position loaded")
	_check(_gs.current_zone_id == "environment_b", "T6 camera zone loaded")
	_check(_gs.has_answered_intro_phone_call(), "T6 intro milestone loaded")
	_check(not _gs.has_intro_door_conversation_done(), "T6 door milestone defaults false for v10")
	_check(not _gs.has_intro_phone_call_finished(), "T6 conversation-finished fact defaults false for v10")
	_check(not _gs.has_intro_door_knock_scheduled(), "T6 knock schedule defaults to unscheduled for v10")
	_check(not _gs.has_intro_door_knock_triggered(), "T6 knock triggered defaults false for v10")
	_check(is_equal_approx(_gs.gameplay_time_seconds, 0.0), "T6 gameplay time defaults to 0.0 for v10")
	_check(int(_read_json(SAVE_PATH).get("version", -1)) == _gs.CURRENT_SAVE_VERSION, "T6 v10 rewritten as the current grouped schema")
	_check(_gs.save_game(), "T6 explicit save succeeds")
	_gs.load_game()
	_check(_gs.current_environment_id == "home", "T6 identity survives round-trip")
	_check(_gs.player_name == "V10Player", "T6 name survives round-trip")
	_check(_gs.player_position == Vector2(50.0, 60.0), "T6 position survives round-trip")
	_check(_gs.current_zone_id == "environment_b", "T6 camera zone survives round-trip")
	_check(_gs.has_answered_intro_phone_call(), "T6 intro milestone survives round-trip")
	_check(not _gs.has_intro_door_conversation_done(), "T6 door milestone survives round-trip (false)")


# =============================================================================
# T7 — backup recovery during migration (corrupt primary + valid v9 backup)
# =============================================================================
func _t7_backup_recovery_during_migration() -> void:
	print("T7 backup recovery during migration")
	_remove_fixture_files()
	_write_text(SAVE_PATH, "{ this is not valid json ")
	var backup_fixture: Dictionary = _grouped_fixture(9, null, true, Vector2(5.0, 6.0))
	backup_fixture["player_data"]["player_name"] = "FromBackup"
	_write_json(BACKUP_PATH, backup_fixture)
	var backup_bytes_before: String = _read_text(BACKUP_PATH)
	var primary_bytes_before: String = _read_text(SAVE_PATH)
	var saw_backup: Dictionary = {"value": false}
	_gs.loaded_from_backup.connect(func() -> void: saw_backup["value"] = true, CONNECT_ONE_SHOT)
	_gs.load_game()
	await _frames(2)
	_check(bool(saw_backup["value"]), "T7 loaded_from_backup emitted")
	_check(_gs.player_name == "FromBackup", "T7 data restored from backup")
	_check(_gs.current_environment_id == "home", "T7 recovered v9 backup acquires home")
	_check(not _gs.has_intro_door_conversation_done(), "T7 door milestone defaults false from the v9 backup")
	_check(int(_read_json(SAVE_PATH).get("version", -1)) == _gs.CURRENT_SAVE_VERSION, "T7 recovered primary rewritten in the current schema")
	_check(_read_text(BACKUP_PATH) == backup_bytes_before, "T7 valid backup left byte-identical")
	_check(_read_text(SAVE_PATH) != primary_bytes_before, "T7 corrupt primary was replaced")


# =============================================================================
# T8 — future-version lockout
# =============================================================================
func _t8_future_version_lockout() -> void:
	print("T8 future-version lockout")
	_remove_fixture_files()
	_write_json(SAVE_PATH, {"version": 99, "player_data": {}})
	var before: String = _read_text(SAVE_PATH)
	_gs.load_game()
	_check(not _gs.save_game(), "T8 save blocked for future-version save")
	await _frames(1)
	_check(_read_text(SAVE_PATH) == before, "T8 future primary byte-unchanged")
	_check(_gs.current_environment_id == "", "T8 identity stays default (no migration write)")


# =============================================================================
# T9 — malformed module data
# =============================================================================
func _t9_invalid_module_data() -> void:
	print("T9 malformed module data defaults safely")
	_remove_fixture_files()
	_write_json(
		SAVE_PATH,
		{"version": 9, "player_data": "nope", "story_data": 42, "world_data": [], "inventory_data": 7}
	)
	_gs.load_game()
	_check(_gs.player_name == "" and _gs.player_position == Vector2.ZERO, "T9 malformed player section defaults")
	_check(_gs.current_objective_text == "" and _gs.objective_cutscene_seen_text == "", "T9 malformed story section defaults")
	_check(not _gs.power_turned_on, "T9 malformed world section defaults")
	_check(_gs.current_environment_id == "home", "T9 malformed v9 module still maps to home")
	_check(not _gs.has_intro_door_conversation_done(), "T9 malformed story module defaults the door milestone")
	_check(int(_read_json(SAVE_PATH).get("version", -1)) == _gs.CURRENT_SAVE_VERSION, "T9 rewritten as the current grouped schema")


# =============================================================================
# T10 — unchanged current-version load performs no write
# =============================================================================
func _t10_no_write_on_unchanged_current_load() -> void:
	print("T10 unchanged current-version load performs no write")
	_remove_fixture_files()
	var fixture: Dictionary = _grouped_fixture(_gs.CURRENT_SAVE_VERSION, "home", true, Vector2(11.0, 12.0))
	fixture["story_data"]["intro_door_conversation_done"] = true
	_write_json(SAVE_PATH, fixture)
	var mtime_before: int = FileAccess.get_modified_time(SAVE_PATH)
	var bytes_before: String = _read_text(SAVE_PATH)
	# Sleep past a whole-second boundary so a write would change mtime.
	await _tree.create_timer(1.2).timeout
	_gs.load_game()
	_check(_gs.has_intro_door_conversation_done(), "T10 door milestone loads from a current save")
	_check(not _gs._dirty, "T10 load leaves the snapshot clean")
	_check(_gs.save_if_dirty() and not FileAccess.file_exists(BACKUP_PATH), "T10 clean quit flush skips backup rotation")
	await _tree.create_timer(0.3).timeout
	_check(FileAccess.get_modified_time(SAVE_PATH) == mtime_before, "T10 mtime unchanged")
	_check(_read_text(SAVE_PATH) == bytes_before, "T10 bytes unchanged (content-level proof)")


# =============================================================================
# T11 — location APIs + synchronous signal consistency
# =============================================================================
func _t11_location_apis_and_signal_consistency() -> void:
	print("T11 location APIs + signal consistency")
	_remove_fixture_files()
	_gs.load_game()

	_check(_gs.set_active_environment("home"), "T11 set_active_environment reports change")
	_check(_gs.current_environment_id == "home", "T11 identity updated in memory")
	_check(not FileAccess.file_exists(SAVE_PATH), "T11 set_active_environment did not force a disk write")
	_check(_gs._dirty, "T11 set_active_environment marked the snapshot dirty")

	var probe: Dictionary = {
		"pos_saw_zone": "<unset>",
		"pos_saw_env": "<unset>",
		"zone_saw_pos": Vector2(-1.0, -1.0),
		"zone_saw_env": "<unset>",
	}
	var pos_listener := func(_value: Vector2) -> void:
		probe["pos_saw_zone"] = _gs.current_zone_id
		probe["pos_saw_env"] = _gs.current_environment_id
	var zone_listener := func(_value: String) -> void:
		probe["zone_saw_pos"] = _gs.player_position
		probe["zone_saw_env"] = _gs.current_environment_id
	_gs.player_position_changed.connect(pos_listener)
	_gs.zone_changed.connect(zone_listener)

	_check(
		_gs.set_player_location_in_environment(Vector2(123.0, 456.0), "environment_b", "home"),
		"T11 combined location update saves"
	)
	_check(
		String(probe["pos_saw_zone"]) == "environment_b" and String(probe["pos_saw_env"]) == "home",
		"T11 position listener observed NEW zone+env (no mixed state)"
	)
	_check(
		probe["zone_saw_pos"] == Vector2(123.0, 456.0) and String(probe["zone_saw_env"]) == "home",
		"T11 zone listener observed NEW position+env (no mixed state)"
	)
	_gs.player_position_changed.disconnect(pos_listener)
	_gs.zone_changed.disconnect(zone_listener)
	_check(
		_gs.player_position == Vector2(123.0, 456.0)
		and _gs.current_zone_id == "environment_b"
		and _gs.current_environment_id == "home",
		"T11 committed state correct after combined update"
	)
	var player_section: Dictionary = _read_json(SAVE_PATH).get("player_data", {})
	_check(
		String(player_section.get("current_environment_id", "")) == "home",
		"T11 identity persisted by the same save"
	)

	_check(
		not _gs.set_player_location_in_environment(Vector2(1.0, 1.0), "environment_a", ""),
		"T11 empty environment id is refused"
	)
	_check(
		_gs.player_position == Vector2(123.0, 456.0) and _gs.current_zone_id == "environment_b",
		"T11 refused call left state untouched"
	)
	_check(not _gs.set_active_environment(""), "T11 set_active_environment rejects empty id")

	_check(
		_gs.set_player_location(Vector2(9.0, 10.0), "environment_a"),
		"T11 legacy set_player_location still saves"
	)
	_check(_gs.current_environment_id == "home", "T11 legacy location save preserves the stored identity")


# =============================================================================
# T12 — reset (New Game) behavior
# =============================================================================
func _t12_reset_behavior() -> void:
	print("T12 reset clears environment identity")
	_remove_fixture_files()
	var fixture: Dictionary = _grouped_fixture(10, "home", true, Vector2(20.0, 30.0))
	fixture["player_data"]["player_name"] = "ResetMe"
	_write_json(SAVE_PATH, fixture)
	_gs.load_game()
	_check(_gs.current_environment_id == "home", "T12 pre-reset identity loaded")
	_gs.reset_progress()
	_check(_gs.current_environment_id == "", "T12 reset clears identity")
	_check(not _gs.has_intro_door_conversation_done(), "T12 reset clears the door milestone")
	_check(
		is_equal_approx(_gs.gameplay_time_seconds, 0.0)
		and not _gs.has_intro_phone_call_finished()
		and not _gs.has_intro_door_knock_scheduled()
		and not _gs.has_intro_door_knock_triggered(),
		"T12 reset clears the v12 gameplay-time and knock facts"
	)
	_check(_gs.player_name == "" and not _gs.has_saved_player_position(), "T12 reset clears progress")
	_check(not _gs.has_progress(), "T12 has_progress() false after reset")
	var doc: Dictionary = _read_json(SAVE_PATH)
	var player_section: Dictionary = doc.get("player_data", {})
	_check(
		int(doc.get("version", -1)) == _gs.CURRENT_SAVE_VERSION and String(player_section.get("current_environment_id", "x")) == "",
		"T12 reset file is current with an empty identity"
	)
	_gs.load_game()
	_check(_gs.current_environment_id == "", "T12 empty identity persists for a new profile")


# =============================================================================
# T13 — GameRoot: new profile boots Home and commits the identity
# =============================================================================
func _t13_game_root_new_profile() -> void:
	print("T13 GameRoot new profile boots Home and commits identity")
	_remove_fixture_files()
	_gs.load_game()
	_check(not _gs.has_saved_player_position(), "T13 fresh profile loads with no saved position")
	var game_root: Node = await _boot_game_root()
	_check(game_root.get_node("WorldContainer").get_child_count() == 1, "T13 exactly one environment loaded")
	_check(String(game_root.active_environment_id) == "home", "T13 runtime identity is home")
	_check(_gs.current_environment_id == "home", "T13 GameState identity committed to home")
	# NOTE: once the player runs, its established (pre-existing)
	# update_player_position() behavior marks the position saved as a dirty
	# snapshot that autosave later flushes together with the committed
	# environment identity — that runtime path is not what T13 verifies.
	await _free_game_root(game_root)


# =============================================================================
# T14 — GameRoot: saved "home" restores Home at the saved position
# =============================================================================
func _t14_game_root_home_restore() -> void:
	print("T14 GameRoot restores Home at the saved position")
	_remove_fixture_files()
	# Use a known walkable point. The former point overlapped authored Home
	# collision geometry and physics correctly pushed the player out before this
	# assertion could observe the restored location.
	var fixture: Dictionary = _grouped_fixture(10, "home", true, Vector2(650.0, 582.0))
	fixture["player_data"]["player_name"] = "RestoreMe"
	_write_json(SAVE_PATH, fixture)
	_gs.load_game()
	var game_root: Node = await _boot_game_root()
	_check(game_root.get_node("WorldContainer").get_child_count() == 1, "T14 exactly one environment loaded")
	_check(String(game_root.active_environment_id) == "home", "T14 runtime identity is home")
	_check(_gs.current_environment_id == "home", "T14 GameState identity still home (no-op commit)")
	var player: Node2D = game_root.find_child("player", true, false) as Node2D
	_check(player != null, "T14 persistent player present")
	if player != null:
		_check(
			player.global_position.distance_to(Vector2(650.0, 582.0)) < 0.5,
			"T14 player restored at the saved position"
		)
	await _free_game_root(game_root)


# =============================================================================
# T15 — GameRoot: anomalous identities fail loudly and never write
# =============================================================================
func _t15_game_root_anomalies() -> void:
	print("T15 GameRoot fails loudly on anomalous identities (save must stay untouched)")

	for environment_id: String in ["", "street1"]:
		_remove_fixture_files()
		var fixture := _grouped_fixture(13, environment_id, true, Vector2(650, 400))
		fixture["player_data"]["current_zone_id"] = ""
		_write_json(SAVE_PATH, fixture)
		_write_json(BACKUP_PATH, _grouped_fixture(13, "home", true, Vector2(650, 582)))
		var before := _read_text(SAVE_PATH)
		var backup_before := _read_text(BACKUP_PATH)
		_gs.load_game()
		var packed: PackedScene = load("res://scenes/game/game_root.tscn")
		var game_root := packed.instantiate()
		_tree.root.add_child(game_root)
		_tree.current_scene = game_root
		_check(game_root.get_node("WorldContainer").get_child_count() == 0, "T15 no environment loaded")
		_check(not _gs.is_gameplay_session_active(), "T15 rejected session stays inactive")
		await _frames(4)
		_check(_gs.current_environment_id == environment_id and _gs.current_zone_id == "", "T15 location unchanged")
		_check(_read_text(SAVE_PATH) == before, "T15 primary byte-unchanged")
		_check(_read_text(BACKUP_PATH) == backup_before, "T15 backup byte-unchanged")
		var menu := _tree.current_scene
		_check(menu != null and menu.scene_file_path == "res://scenes/ui/Screens/MainMenu/main_menu.tscn", "T15 returned to menu")
		if menu != null:
			await _free_game_root(menu)


# =============================================================================
# T16 — door-conversation milestone accessors (save schema v11 milestone)
# =============================================================================
func _t16_door_milestone_accessors() -> void:
	print("T16 door milestone accessors + persistence")
	_remove_fixture_files()
	_gs.load_game()
	_check(not _gs.has_intro_door_conversation_done(), "T16 milestone starts false")
	_check(_gs.mark_intro_door_conversation_done(), "T16 mark commits through save_game")
	_check(_gs.has_intro_door_conversation_done(), "T16 milestone set in memory")
	var doc: Dictionary = _read_json(SAVE_PATH)
	var story_section: Dictionary = doc.get("story_data", {})
	_check(
		int(doc.get("version", -1)) == _gs.CURRENT_SAVE_VERSION
		and bool(story_section.get("intro_door_conversation_done", false)),
		"T16 milestone persisted in the current file"
	)
	_check(_gs.mark_intro_door_conversation_done(), "T16 duplicate mark is a safe no-op success")
	_gs.load_game()
	_check(_gs.has_intro_door_conversation_done(), "T16 milestone survives reload")
	_gs.reset_progress()
	_check(not _gs.has_intro_door_conversation_done(), "T16 reset clears the milestone")


# =============================================================================
# T17 — cleanup
# =============================================================================
func _t17_cleanup() -> void:
	print("T17 cleanup")
	_remove_fixture_files()
	_check(
		not FileAccess.file_exists(SAVE_PATH)
		and not FileAccess.file_exists(BACKUP_PATH)
		and not FileAccess.file_exists(SAVE_PATH + ".tmp"),
		"T17 fixture files removed from the isolated profile"
	)


# =============================================================================
# Helpers
# =============================================================================
func _check(condition: bool, label: String) -> bool:
	_checks += 1
	if condition:
		print("  ok   | ", label)
	else:
		_failures += 1
		print("  FAIL | ", label)
	return condition


func _frames(count: int) -> void:
	for i in count:
		await _tree.process_frame


func _remove_fixture_files() -> void:
	for path in [SAVE_PATH, BACKUP_PATH, SAVE_PATH + ".tmp"]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)


func _write_text(path: String, text: String) -> void:
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()


func _write_json(path: String, data: Dictionary) -> void:
	_write_text(path, JSON.stringify(data, "\t"))


func _read_text(path: String) -> String:
	if not FileAccess.file_exists(path):
		return ""
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	var text: String = file.get_as_text()
	file.close()
	return text


func _read_json(path: String) -> Dictionary:
	var parsed: Variant = JSON.parse_string(_read_text(path))
	return parsed if parsed is Dictionary else {}


## Builds a grouped v8/v9/v10/v11 fixture. Pass environment_id == null to
## omit the current_environment_id key entirely (the historical shape). The
## v11 intro_door_conversation_done key is not included here; tests that need
## it set it explicitly, and older versions must not contain it.
func _grouped_fixture(version: int, environment_id: Variant, position_saved: bool, position: Vector2) -> Dictionary:
	var player_data: Dictionary = {
		"player_position": {"x": position.x, "y": position.y},
		"player_position_saved": position_saved,
		"player_name": "FixturePlayer",
		"current_zone_id": "environment_a",
	}
	if environment_id != null:
		player_data["current_environment_id"] = String(environment_id)
	return {
		"version": version,
		"player_data": player_data,
		"inventory_data": {},
		"story_data": {
			# Obsolete field the current build no longer reads; must load safely.
			"pc_cutscene_done": true,
			"current_objective_text": "fixture objective",
			"objective_cutscene_seen_text": "fixture objective",
			"is_secret_route": false,
			"intro_phone_call_done": true,
		},
		"world_data": {"power_turned_on": true},
	}


func _boot_game_root() -> Node:
	var packed: PackedScene = load("res://scenes/game/game_root.tscn") as PackedScene
	var game_root: Node = packed.instantiate()
	_tree.root.add_child(game_root)
	_tree.current_scene = game_root
	await _frames(3)
	return game_root


func _free_game_root(game_root: Node) -> void:
	if _tree.current_scene == game_root:
		_tree.current_scene = null
	game_root.queue_free()
	await _frames(3)
