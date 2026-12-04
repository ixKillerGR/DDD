extends SceneTree

## exterior_ambience_test.gd — verification harness for AudioManager's
## location-driven exterior ambience (Home's outdoor loop).
##
## SCOPE:
##   A — configuration: the AudioManager-owned player exists (Ambience/Exterior),
##       is Master-routed, carries amb1_ext.ogg, loops the stream itself (a
##       seamless engine loop, no timer restart) and is silent at boot;
##       unrelated players keep their established buses; the AudioManager wired
##       itself to GameState.
##   B — location wiring: the ambience follows GameState's authoritative state
##       (current_zone_id / zone_changed) but ONLY while a gameplay session is
##       active (gameplay_session_changed): outside -> playing with a smooth
##       fade-in; inside -> smooth fade-out, then stopped (never left playing
##       silently); no session -> never playing (the Main Menu / cutscene
##       case); a session that starts while the save is already outside
##       restores it.
##   C — robustness: an exit -> re-entry during a fade reverses from the current
##       volume without stopping or restarting the player; repeated toggles
##       never create duplicate players; a paused tree keeps the ambience
##       sounding (the player is PROCESS_MODE_ALWAYS) and does not reset it.
##   D — cleanup: the ambience ends stopped, single, with the tree unpaused.
##
## DATA SAFETY: _init() redirects application/config/name to a disposable
## user-data profile BEFORE the engine adds the autoloads; the zone changes
## this suite performs save only inside that profile. Autoloads are resolved
## through node lookups (the Godot 4.7 --script entry-script compile trap: no
## parse-time pull of scripts that reference autoload identifiers).
##
## HOW TO RUN
##   Godot --headless --script res://tests/exterior_ambience_test.gd
## Exit code 0 = all checks passed; 1 = at least one failure.

const ISOLATED_PROFILE := "HorrorExteriorAmbienceTest"

const EXTERIOR_ZONE := "environment_b"
const INTERIOR_ZONE := "environment_a"

var _tree: SceneTree
var _checks: int = 0
var _failures: int = 0
var _player: AudioStreamPlayer = null
var _audio_manager: Node = null
var _game_state: Node = null


func _init() -> void:
	# Runs when the engine instantiates this main-loop script, BEFORE the
	# autoloads are added to the tree.
	ProjectSettings.set_setting("application/config/name", ISOLATED_PROFILE)


func _initialize() -> void:
	call_deferred("_main_loop_entry")


## Standalone entry (main-loop mode).
func _main_loop_entry() -> void:
	var watchdog := create_timer(120.0)
	watchdog.timeout.connect(func():
		push_error("exterior_ambience_test: WATCHDOG fired — aborting")
		quit(3)
	)
	var failures: int = await run_all(self)
	var verdict: String = "PASS" if failures == 0 else "FAIL"
	print("== exterior_ambience_test: ", verdict, " (", failures, " failures / ", _checks, " checks) ==")
	quit(1 if failures > 0 else 0)


## Wrapper entry. Returns the number of failed checks.
func run_all(tree: SceneTree) -> int:
	_tree = tree
	print("===== exterior_ambience_test ", Time.get_datetime_string_from_system(), " =====")
	print("isolated user://: ", ProjectSettings.globalize_path("user://"))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://"))

	_check(
		ProjectSettings.globalize_path("user://").contains(ISOLATED_PROFILE),
		"bootstrap isolation: user:// is the disposable profile"
	)
	_remove_isolated_save_fixtures()

	await _a_configuration()
	await _b_location_wiring()
	await _c_robustness()
	await _d_cleanup()

	print("== checks: ", _checks, "  failures: ", _failures, " ==")
	return _failures


# =============================================================================
# A — configuration
# =============================================================================
func _a_configuration() -> void:
	print("A configuration")
	_audio_manager = _tree.root.get_node_or_null("AudioManager")
	_game_state = _tree.root.get_node_or_null("GameState")
	_check(_audio_manager != null, "A the AudioManager autoload is present")
	_check(_game_state != null, "A the GameState autoload is present")
	if _audio_manager == null or _game_state == null:
		return

	_player = _audio_manager.get_node_or_null("Ambience/Exterior") as AudioStreamPlayer
	_check(_player != null, "A the AudioManager scene owns the Ambience/Exterior player")
	if _player == null:
		return
	_check(_player.bus == &"Master", "A the exterior ambience is Master-routed (got '%s')" % _player.bus)
	var registered: AudioStream = _audio_manager.get_exterior_ambience_stream()
	_check(
		registered != null and String(registered.resource_path).get_file() == "amb1_ext.ogg",
		"A the registered exterior ambience resolves to amb1_ext.ogg"
	)
	_check(
		_player.stream != null and registered != null and is_equal_approx(_player.stream.get_length(), registered.get_length()),
		"A the player carries that same imported audio (same stream length)"
	)
	var loop_value: Variant = _player.stream.get("loop") if _player.stream != null else null
	_check(
		loop_value is bool and bool(loop_value),
		"A the stream loops itself (a seamless engine loop, no timer restarting playback)"
	)
	_check(
		_player.process_mode == Node.PROCESS_MODE_ALWAYS,
		"A the player keeps sounding while the tree is paused (PROCESS_MODE_ALWAYS)"
	)
	_check(not _player.playing, "A the ambience is silent at boot (no session, no exterior zone)")
	_check(
		_audio_manager.has_method("set_exterior_ambience_active") and _audio_manager.has_method("play_image_swipe"),
		"A the AudioManager exposes the new audio APIs"
	)

	# Unrelated players keep their established buses (nothing was re-routed).
	var door_open: AudioStreamPlayer = _audio_manager.get_node_or_null("SFX/DoorOpen") as AudioStreamPlayer
	var music: AudioStreamPlayer = _audio_manager.get_node_or_null("EventMusicPlayer") as AudioStreamPlayer
	_check(door_open != null and door_open.bus == &"SFX", "A unrelated SFX routing is unchanged (DoorOpen stays on SFX)")
	_check(music != null and music.bus == &"Music", "A event music stays on the Music bus")

	# The deferred GameState wiring (AudioManager loads before GameState).
	var wired := await _wait_until(func(): return _audio_manager.get("_game_state") != null, 3.0)
	_check(wired, "A AudioManager wired itself to GameState's zone + session state")


# =============================================================================
# B — location wiring (zone + gameplay session)
# =============================================================================
func _b_location_wiring() -> void:
	print("B location wiring")
	if _player == null or _audio_manager == null or _game_state == null:
		_check(false, "B prerequisites present")
		return

	# A clean baseline: no session, no zone.
	_game_state.set_gameplay_session_active(false)
	_game_state.set_current_zone("")
	await _tree.process_frame
	await _tree.process_frame
	_check(not _player.playing, "B no session and no zone -> silent")

	# A zone alone (no session) never starts it: the Main Menu / cutscene case.
	_game_state.set_current_zone(EXTERIOR_ZONE)
	await _tree.create_timer(0.4).timeout
	_check(not _player.playing, "B an exterior zone without a gameplay session stays silent (the Main Menu has no player)")

	# A session alone (inside the house) never starts it.
	_game_state.set_current_zone(INTERIOR_ZONE)
	_game_state.set_gameplay_session_active(true)
	await _tree.create_timer(0.4).timeout
	_check(not _player.playing, "B an active session inside the house stays silent")

	# Outside + session -> playing, faded in (never an abrupt start).
	_game_state.set_current_zone(EXTERIOR_ZONE)
	var started := await _wait_until(func(): return _player.playing, 2.0)
	_check(started, "B the ambience starts when the zone becomes an exterior one during a session")
	await _tree.create_timer(0.25).timeout
	var early_db: float = _player.volume_db
	_check(early_db < -0.5, "B the fade-in is smooth: below full level early (%.1f dB)" % early_db)
	var full := await _wait_until(func(): return float(_audio_manager.get("_exterior_ambience_amplitude")) == 1.0, 3.0)
	_check(full, "B the fade-in settles at full amplitude")
	_check(absf(_player.volume_db) < 0.01, "B the authored level is reached (~0 dB, got %.2f dB)" % _player.volume_db)

	# Entering the house -> a smooth fade-out, then a real stop.
	_game_state.set_current_zone(INTERIOR_ZONE)
	await _tree.create_timer(0.3).timeout
	_check(_player.playing and _player.volume_db < -0.5, "B entering the house fades smoothly from the full volume")
	var stopped := await _wait_until(func(): return not _player.playing, 3.0)
	_check(stopped, "B the ambience stops once the fade-out completed")
	_check(_player.volume_db <= -79.0, "B the stopped player was left at hard silence (never silently looping)")

	# A session that starts while the save is already outside restores the
	# ambience (Continue, or entering Home through a scene transition).
	_game_state.set_gameplay_session_active(false)
	var faded_out := await _wait_until(func(): return not _player.playing, 3.0)
	_check(faded_out, "B ending the session (no player exists) fades the ambience out and stops it")
	_game_state.set_current_zone(EXTERIOR_ZONE)
	await _tree.create_timer(0.3).timeout
	_check(not _player.playing, "B still silent while no session runs, even with an exterior zone")
	_game_state.set_gameplay_session_active(true)
	var restored := await _wait_until(func(): return _player.playing, 2.0)
	_check(restored, "B a session that starts already outside restores the ambience")
	await _wait_until(func(): return absf(_player.volume_db) < 0.2, 3.0)


# =============================================================================
# C — robustness (reversal, duplicates, pause)
# =============================================================================
func _c_robustness() -> void:
	print("C robustness")
	if _player == null or _audio_manager == null or _game_state == null:
		_check(false, "C prerequisites present")
		return

	# Rapid reversal: exit -> immediately re-enter mid-fade.
	_check(_player.playing, "C the ambience is playing before the reversal probe")
	_game_state.set_current_zone(INTERIOR_ZONE)
	await _tree.create_timer(0.25).timeout
	var mid_db: float = _player.volume_db
	_game_state.set_current_zone(EXTERIOR_ZONE)
	await _tree.process_frame
	_check(_player.playing, "C a mid-fade re-entry never stops or restarts the player")
	await _tree.create_timer(0.25).timeout
	_check(
		_player.volume_db > mid_db,
		"C the fade reverses from the current volume (%.1f -> %.1f dB)" % [mid_db, _player.volume_db]
	)
	var back_full := await _wait_until(func(): return absf(_player.volume_db) < 0.2, 3.0)
	_check(back_full, "C the reversed fade completes at full again")

	# Repeated enter/exit: no duplicate players, no stuck state.
	for i in 6:
		_game_state.set_current_zone(INTERIOR_ZONE if i % 2 == 0 else EXTERIOR_ZONE)
		await _tree.create_timer(0.12).timeout
	var duplicates: int = _count_ambience_players()
	_check(duplicates == 1, "C repeated enter/exit never creates duplicate players (found %d)" % duplicates)
	var settled := await _wait_until(
		func(): return String(_game_state.current_zone_id) == EXTERIOR_ZONE and _player.playing and absf(_player.volume_db) < 0.2,
		4.0
	)
	_check(settled, "C the ambience is back to full and playing after the toggle storm")

	# Pause: the ambience keeps sounding and is never stopped or reset.
	var position_before: float = _player.get_playback_position()
	_tree.paused = true
	await _tree.create_timer(0.5).timeout
	_check(_player.playing, "C a paused tree does not stop the exterior ambience (it keeps sounding)")
	var position_after: float = _player.get_playback_position()
	_check(
		position_after > position_before,
		"C its playback genuinely advances while paused (%.3f -> %.3f s)" % [position_before, position_after]
	)
	_tree.paused = false
	await _tree.process_frame
	_check(_player.playing, "C it keeps playing after unpausing (no restart gap)")


# =============================================================================
# D — cleanup
# =============================================================================
func _d_cleanup() -> void:
	print("D cleanup")
	if _player == null or _audio_manager == null or _game_state == null:
		_check(false, "D prerequisites present")
		return
	_game_state.set_current_zone(INTERIOR_ZONE)
	var stopped := await _wait_until(func(): return not _player.playing, 3.0)
	_check(stopped, "D the ambience ends stopped after entering the house")
	_check(_count_ambience_players() == 1, "D exactly one ambience player exists at the end")
	_check(not _tree.paused, "D the tree is left unpaused")
	_game_state.set_gameplay_session_active(false)


# =============================================================================
# Helpers
# =============================================================================

## The number of AudioStreamPlayer children under AudioManager's Ambience node.
func _count_ambience_players() -> int:
	var container: Node = _audio_manager.get_node_or_null("Ambience")
	if container == null:
		return -1
	var count: int = 0
	for child in container.get_children():
		if child is AudioStreamPlayer:
			count += 1
	return count


## A safe default-level check tolerance: "full" means within 0.2 dB of 0.0.
func _wait_until(predicate: Callable, timeout_sec: float) -> bool:
	var deadline: int = Time.get_ticks_msec() + int(timeout_sec * 1000.0)
	while Time.get_ticks_msec() < deadline:
		if predicate.call():
			return true
		await _tree.create_timer(0.03).timeout
	return bool(predicate.call())


func _check(condition: bool, label: String) -> void:
	_checks += 1
	if condition:
		return
	_failures += 1
	print("FAIL: ", label)


## Removes the isolated profile's save fixtures so a previous run cannot leak
## into this one (the _init() redirect guarantees this only touches the
## isolated profile).
func _remove_isolated_save_fixtures() -> void:
	for path: String in [
		"user://game_progress.save",
		"user://game_progress.backup",
		"user://game_progress.save.tmp",
	]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)