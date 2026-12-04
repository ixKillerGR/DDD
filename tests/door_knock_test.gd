extends SceneTree

## door_knock_test.gd — Home door-knock mission verification harness (save v13).
##
## VERIFIED SCOPE (Home door-knock mission + the persistent gameplay-time /
## countdown fixes; save v12 = accumulated gameplay clock + persistent
## door-knock timing/state):
##   - Scene structure: 🚪 DoorKnockEvent under LivingRoom 🎬 EventTriggers
##     with KnockAudio / KnockRepeatDelay children; the LivingRoom Exit_Door
##     actually uses HomeExitDoor.gd and exposes its story_interaction_pressed
##     signal; both exported NodePaths resolve to the real nodes; PhoneEvent
##     exposes the intro_call_finished signal; the countdown default is 20 s.
##   - Save fields: gameplay_time_seconds, intro_phone_call_finished,
##     intro_door_knock_at_playtime and intro_door_knock_triggered default
##     safely for legacy saves, persist, survive reloads, and are cleared by
##     reset (New Game).
##   - Live mission flow (booted GameRoot + Home under the isolated profile):
##       phone incomplete        -> LOCKED_BEFORE_PHONE; exit locked; no
##                                  countdown; interaction disabled
##       intro_call_finished     -> WAITING_TO_KNOCK; the knock threshold is
##                                  scheduled from the gameplay clock and
##                                  persisted; exit still locked
##       countdown elapsed       -> KNOCKING; the triggered fact is persisted;
##                                  story interaction enabled; the
##                                  already-in-range player is re-synced (no
##                                  body_entered re-fire needed)
##       deliberate press        -> knock stops; conversation opens in
##                                  cinematic letterbox; repeat presses cannot
##                                  open a second conversation; milestone NOT
##                                  yet saved
##       dialogue closes         -> milestone committed; exit unlocked; normal
##                                  inspection interaction restored for the
##                                  current overlap
##       reload, legacy pending  -> documented repair: ONE fresh countdown is
##                                  scheduled, persisted, and WAITING begins
##       reload, mid-countdown   -> resumes with the REMAINING time (the
##                                  original threshold is kept verbatim)
##       reload while knocking   -> KNOCKING immediately, no countdown
##       reload, door complete   -> COMPLETED; no knock state; normal door
##
## HOW TO RUN
##   A. Standalone (recommended):
##        Godot --headless --script res://tests/door_knock_test.gd
##      Exit code 0 = all checks passed; 1 = at least one failure.
##   B. From a wrapping SceneTree script (used by automated agents):
##        var runner: Object = load("res://tests/door_knock_test.gd").new()
##        var failures: int = await runner.run_all(self)
##
## DATA SAFETY: _init() redirects application/config/name to a disposable
## user-data profile BEFORE the engine adds the autoloads, so even the
## boot-time GameState load cannot read the developer's real save. Every
## fixture is written inside the isolated profile only; this script never
## opens a save path that is not under its isolated user:// directory.
##
## STATUS: runs under the isolated profile. Keep this harness free of
## parse-time references to project classes (HomeExitDoor, InteractionChoiceUI,
## ...): the entry script compiles before the autoload identifiers exist, and
## such a reference poisons the whole run (the documented --script trap).
## Enum values and script identity are therefore read dynamically from the
## loaded script (see _knock_state / _dialog_mode).

const ISOLATED_PROFILE := "HorrorDoorKnockTest"
## These must match GameState.SAVE_PATH / GameState.BACKUP_PATH.
const SAVE_PATH := "user://game_progress.save"
const BACKUP_PATH := "user://game_progress.backup"

## Player origin at the center of the LivingRoom Exit_Door interaction rectangle.
const DOOR_PLAYER_POSITION := Vector2(781, 735)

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
	print("== door_knock_test: ", verdict, " (", failures, " failures / ", _checks, " checks) ==")
	quit(1 if failures > 0 else 0)


## Wrapper entry. Returns the number of failed checks.
func run_all(tree: SceneTree) -> int:
	_tree = tree
	print("===== door_knock_test (Home door-knock mission, save v13) ", Time.get_datetime_string_from_system(), " =====")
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

	await _t1_scene_structure()
	await _t2_milestone_persistence()
	await _t3_mission_flow_locked_to_knocking()
	await _t4_conversation_to_completion()
	await _t5_reload_reconstruction()
	await _t6_cleanup()

	print("== checks: ", _checks, "  failures: ", _failures, " ==")
	return _failures


# =============================================================================
# T1 — Home scene mission wiring (static structure)
# =============================================================================
func _t1_scene_structure() -> void:
	print("T1 Home scene mission wiring")
	var packed: PackedScene = load("res://scenes/Environments/Home/home.tscn") as PackedScene
	_check(packed != null, "T1 Home scene loads")
	if packed == null:
		return

	var home: Node = packed.instantiate()

	var event: Node = home.get_node_or_null(
		"📁 Environments/🛋️ LivingRoom/🎬 EventTriggers/🚪 DoorKnockEvent"
	)
	_check(event != null, "T1 DoorKnockEvent exists under LivingRoom 🎬 EventTriggers")

	var door: Node = home.get_node_or_null(
		"📁 Environments/🛋️ LivingRoom/🚪 Interactions/Exit_Door"
	)
	_check(door != null, "T1 LivingRoom Exit_Door exists")

	var phone: Node = home.get_node_or_null(
		"📁 Environments/🛋️ LivingRoom/🎬 EventTriggers/☎️ Phone"
	)
	_check(phone != null, "T1 ☎️ Phone node exists")

	if event != null:
		var event_script: Script = event.get_script()
		_check(
			event_script != null
			and String(event_script.resource_path).ends_with("DoorKnockEvent.gd"),
			"T1 DoorKnockEvent.gd is attached"
		)
		_check(event.get_node_or_null("KnockAudio") is AudioStreamPlayer2D, "T1 KnockAudio is an AudioStreamPlayer2D")
		_check(event.get_node_or_null("KnockRepeatDelay") is Timer, "T1 KnockRepeatDelay is a Timer")
		_check(is_equal_approx(float(event.knock_delay_sec), 20.0), "T1 countdown default is 20.0 seconds")

		var resolved_door: Node = null
		if not event.exit_door_path.is_empty():
			resolved_door = event.get_node_or_null(event.exit_door_path)
		_check(
			resolved_door != null and resolved_door == door,
			"T1 exit_door_path resolves to the real LivingRoom Exit_Door"
		)
		var door_script: Script = resolved_door.get_script() as Script
		_check(
			door_script != null
			and String(door_script.resource_path).ends_with("HomeExitDoor.gd")
			and resolved_door.has_signal("story_interaction_pressed"),
			"T1 the Exit_Door uses HomeExitDoor.gd and exposes story_interaction_pressed"
		)

		var resolved_phone: Node = null
		if not event.phone_event_path.is_empty():
			resolved_phone = event.get_node_or_null(event.phone_event_path)
		_check(
			resolved_phone != null and resolved_phone == phone,
			"T1 phone_event_path resolves to the real ☎️ Phone node"
		)

	if phone != null:
		_check(phone.has_signal("intro_call_finished"), "T1 PhoneEvent exposes the intro_call_finished signal")

	home.free()


# =============================================================================
# T2 — milestone + knock timing + gameplay-time serialization
# (v10 -> v13 migration, mark, reload, reset)
# =============================================================================
func _t2_milestone_persistence() -> void:
	print("T2 door/knock/phone-finished/gameplay-time serialization")
	_remove_fixture_files()
	_write_json(SAVE_PATH, _door_fixture(10, true, null, DOOR_PLAYER_POSITION))
	_gs.load_game()
	_check(_gs.has_answered_intro_phone_call(), "T2 phone milestone loaded from the v10 fixture")
	_check(not _gs.has_intro_door_conversation_done(), "T2 door milestone defaults false for a v10 save")
	_check(not _gs.has_intro_phone_call_finished(), "T2 conversation-finished fact defaults false for a v10 save")
	_check(not _gs.has_intro_door_knock_scheduled(), "T2 knock schedule defaults to unscheduled for a v10 save")
	_check(not _gs.has_intro_door_knock_triggered(), "T2 knock triggered defaults false for a v10 save")
	_check(is_equal_approx(_gs.gameplay_time_seconds, 0.0), "T2 gameplay time defaults to 0.0 for a legacy save")
	_check(int(_read_json(SAVE_PATH).get("version", -1)) == 13, "T2 v10 save rewritten as grouped v13")

	_check(_gs.mark_intro_door_conversation_done(), "T2 mark commits through save_game")
	_check(_gs.has_intro_door_conversation_done(), "T2 milestone set in memory")
	_check(_gs.mark_intro_phone_call_finished(), "T2 conversation-finished fact commits through save_game")
	_check(_gs.schedule_intro_door_knock(120.0), "T2 knock schedule commits through save_game")
	_check(_gs.mark_intro_door_knock_triggered(), "T2 knock-triggered fact commits through save_game")
	var story: Dictionary = _read_json(SAVE_PATH).get("story_data", {})
	_check(bool(story.get("intro_door_conversation_done", false)), "T2 door milestone persisted in the v13 file")
	_check(bool(story.get("intro_phone_call_finished", false)), "T2 conversation-finished fact persisted in the v13 file")
	_check(
		is_equal_approx(float(story.get("intro_door_knock_at_playtime", -1.0)), 120.0),
		"T2 knock threshold persisted in the v13 file"
	)
	_check(bool(story.get("intro_door_knock_triggered", false)), "T2 knock-triggered fact persisted in the v13 file")

	# Gameplay time round-trip (the live clock itself is exercised in T3/T5).
	_gs._player_data.add_gameplay_time(1200.0)
	_check(_gs.save_game(), "T2 gameplay-time snapshot saves")
	var player_section: Dictionary = _read_json(SAVE_PATH).get("player_data", {})
	_check(
		is_equal_approx(float(player_section.get("gameplay_time_seconds", -1.0)), 1200.0),
		"T2 gameplay time persisted in the v13 file"
	)

	_gs.load_game()
	_check(_gs.has_intro_door_conversation_done(), "T2 milestone survives a reload")
	_check(is_equal_approx(_gs.get_intro_door_knock_at(), 120.0), "T2 knock threshold survives a reload")
	_check(_gs.has_intro_door_knock_triggered(), "T2 knock-triggered fact survives a reload")
	_check(is_equal_approx(_gs.gameplay_time_seconds, 1200.0), "T2 gameplay time survives a reload (~1200 s)")

	_gs.reset_progress()
	_check(not _gs.has_intro_door_conversation_done(), "T2 reset (New Game) clears the milestone")
	_check(not _gs.has_intro_phone_call_finished(), "T2 reset clears the conversation-finished fact")
	_check(
		not _gs.has_intro_door_knock_scheduled() and not _gs.has_intro_door_knock_triggered(),
		"T2 reset clears the pending knock timing/state"
	)
	_check(is_equal_approx(_gs.gameplay_time_seconds, 0.0), "T2 reset clears the gameplay time")


# =============================================================================
# T3 — live flow: locked before phone -> phone finished -> knocking
# =============================================================================
func _t3_mission_flow_locked_to_knocking() -> void:
	print("T3 live flow: LOCKED_BEFORE_PHONE -> WAITING_TO_KNOCK -> KNOCKING")
	_remove_fixture_files()
	# Phone NOT answered: a genuinely fresh mission profile.
	_write_json(SAVE_PATH, _door_fixture(10, false, null, DOOR_PLAYER_POSITION))
	_gs.load_game()

	var game_root: Node = await _boot_game_root_with_fast_knock()
	var event: Node = game_root.find_child("🚪 DoorKnockEvent", true, false)
	var door: Node = game_root.find_child("Exit_Door", true, false)
	var phone: Node = game_root.find_child("☎️ Phone", true, false)
	_check(event != null and door != null and phone != null, "T3 mission nodes exist at runtime")
	if event == null or door == null or phone == null:
		await _free_game_root(game_root)
		return

	# --- Locked before the phone conversation ------------------------------
	_check(
		int(event.get("_state")) == _knock_state(event, "LOCKED_BEFORE_PHONE"),
		"T3 starts in LOCKED_BEFORE_PHONE"
	)
	_check(bool(door._mission_locked), "T3 exit is locked before the phone mission")
	_check(not _gs.has_intro_door_knock_scheduled(), "T3 no knock countdown is scheduled before the phone conversation finishes")
	_check(not door._story_mode, "T3 no story interaction before the knock")
	_check(
		door._prompt == null or not door._prompt.is_showing(),
		"T3 locked door shows no choice prompt"
	)

	# --- Full phone conversation finishes (the live signal) ----------------
	_gs.mark_intro_phone_call_done()
	phone._on_call_finished()
	_check(
		int(event.get("_state")) == _knock_state(event, "WAITING_TO_KNOCK"),
		"T3 intro_call_finished starts WAITING_TO_KNOCK"
	)
	_check(
		_gs.has_intro_door_knock_scheduled(),
		"T3 the knock threshold is persisted the moment the call finishes"
	)
	_check(
		not _gs.has_intro_door_knock_triggered(),
		"T3 the knock is not yet triggered while waiting"
	)
	_check(
		float(event.get("_knock_at")) > _gs.gameplay_time_seconds
		and float(event.get("_knock_at")) <= _gs.gameplay_time_seconds + 0.2,
		"T3 the threshold lies ahead on the gameplay clock (configured delay)"
	)
	_check(bool(door._mission_locked), "T3 exit stays locked while waiting")
	_check(
		door._prompt == null or not door._prompt.is_showing(),
		"T3 no choice prompt while waiting"
	)

	# --- Countdown expires -> KNOCKING -------------------------------------
	await _tree.create_timer(0.45).timeout
	_check(
		int(event.get("_state")) == _knock_state(event, "KNOCKING"),
		"T3 countdown expiry enters KNOCKING"
	)
	_check(
		_gs.has_intro_door_knock_triggered(),
		"T3 the triggered fact is persisted on entering KNOCKING"
	)
	_check(bool(door._story_mode) and bool(door._story_pressable), "T3 story interaction enabled while knocking")
	_check(
		bool(door.interacting_components._player_in_range),
		"T3 the already-in-range player is re-synced without body_entered"
	)
	_check(
		door._prompt == null or not door._prompt.is_showing(),
		"T3 no choice prompt while knocking"
	)

	await _free_game_root(game_root)


# =============================================================================
# T4 — live flow: deliberate press -> cinematic conversation -> completion
# =============================================================================
func _t4_conversation_to_completion() -> void:
	print("T4 deliberate press -> cinematic conversation -> completion + unlock")
	_remove_fixture_files()
	_write_json(SAVE_PATH, _door_fixture(10, true, null, DOOR_PLAYER_POSITION))
	_gs.load_game()

	var game_root: Node = await _boot_game_root_with_fast_knock()
	var event: Node = game_root.find_child("🚪 DoorKnockEvent", true, false)
	var door: Node = game_root.find_child("Exit_Door", true, false)
	if event == null or door == null:
		_check(false, "T4 mission nodes exist at runtime")
		await _free_game_root(game_root)
		return

	# Reloaded with the phone done but nothing scheduled (v10 fixture): the
	# documented compatibility repair schedules ONE fresh countdown and
	# records the conversation-finished fact.
	_check(
		int(event.get("_state")) == _knock_state(event, "WAITING_TO_KNOCK"),
		"T4 reload with phone complete + door pending enters WAITING_TO_KNOCK (repair)"
	)
	_check(
		_gs.has_intro_phone_call_finished(),
		"T4 the repair records the conversation-finished condition"
	)
	_check(
		_gs.has_intro_door_knock_scheduled(),
		"T4 the repaired countdown is persisted"
	)

	await _tree.create_timer(0.45).timeout
	_check(
		int(event.get("_state")) == _knock_state(event, "KNOCKING"),
		"T4 knocking begins after the restarted countdown"
	)

	# --- The starter's deliberate press reaches the door -------------------
	# This exercises the full press chain: InteractionStarter.interacted ->
	# HomeExitDoor._on_interacted -> story_interaction_pressed ->
	# DoorKnockEvent._on_story_interaction_pressed (the door-to-controller
	# connection that the door-interaction fix restored).
	door.interacting_components.interacted.emit()
	_check(
		int(event.get("_state")) == _knock_state(event, "CONVERSATION_ACTIVE"),
		"T4 a deliberate press opens the conversation"
	)
	_check(not bool(door._story_pressable), "T4 door interaction is locked during the conversation")
	_check(event.knock_audio != null and not event.knock_audio.playing, "T4 the knock stops on the press")
	_check(event._dialogue_ui != null, "T4 the conversation UI exists")
	if event._dialogue_ui != null:
		_check(
			int(event._dialogue_ui._presentation_mode)
			== _dialog_mode(event._dialogue_ui, "CINEMATIC_LETTERBOX"),
			"T4 the conversation uses the cinematic letterbox presentation"
		)
	_check(not _gs.has_intro_door_conversation_done(), "T4 milestone NOT saved while the conversation is open")

	# --- A repeat press cannot open a second conversation ------------------
	var ui_before: Object = event._dialogue_ui
	door.interacting_components.interacted.emit()
	_check(event._dialogue_ui == ui_before, "T4 a repeat press cannot open a second conversation")

	# --- The conversation finishes normally --------------------------------
	event._dialogue_ui.close_dialogue()
	await _tree.create_timer(0.7).timeout

	_check(_gs.has_intro_door_conversation_done(), "T4 milestone committed after normal completion")
	_check(
		int(event.get("_state")) == _knock_state(event, "COMPLETED"),
		"T4 event reaches COMPLETED"
	)
	_check(not bool(door._mission_locked), "T4 the exit unlocks after both missions complete")
	_check(not bool(door._story_mode), "T4 the story override ends after completion")
	_check(
		door.interacting_components.show_key_indicator == false,
		"T4 the floating key indicator stays hidden"
	)
	_check(
		not door.interacting_components._is_locked and door.interacting_components._player_in_range,
		"T4 door inspection is available for the current overlap"
	)
	var story: Dictionary = _read_json(SAVE_PATH).get("story_data", {})
	_check(bool(story.get("intro_door_conversation_done", false)), "T4 milestone persisted in the save file")

	await _free_game_root(game_root)


# =============================================================================
# T5 — reload reconstruction (remaining time, triggered state, completion)
# =============================================================================
func _t5_reload_reconstruction() -> void:
	print("T5 reload reconstruction")

	# Case A: legacy pending (v10 fixture, phone answered, no schedule) ->
	# the documented repair: ONE fresh full countdown, recorded and persisted.
	_remove_fixture_files()
	_write_json(SAVE_PATH, _door_fixture(10, true, null, DOOR_PLAYER_POSITION))
	_gs.load_game()
	var game_root: Node = await _boot_game_root()
	var event: Node = game_root.find_child("🚪 DoorKnockEvent", true, false)
	_check(event != null, "T5A mission node exists at runtime")
	if event != null:
		_check(
			int(event.get("_state")) == _knock_state(event, "WAITING_TO_KNOCK"),
			"T5A a legacy pending mission enters WAITING_TO_KNOCK"
		)
		_check(
			_gs.has_intro_phone_call_finished(),
			"T5A the repair records the conversation-finished fact"
		)
		var remaining: float = _gs.get_intro_door_knock_at() - _gs.gameplay_time_seconds
		_check(
			_gs.has_intro_door_knock_scheduled()
			and remaining > 19.0 and remaining <= 20.0,
			"T5A the repaired countdown uses the authored 20-second delay and is persisted"
		)
	await _free_game_root(game_root)

	# Case B: both missions complete -> COMPLETED; no knock state; normal door.
	_remove_fixture_files()
	_write_json(SAVE_PATH, _door_fixture(11, true, true, DOOR_PLAYER_POSITION))
	_gs.load_game()
	game_root = await _boot_game_root()
	event = game_root.find_child("🚪 DoorKnockEvent", true, false)
	var door: Node = game_root.find_child("Exit_Door", true, false)
	_check(event != null and door != null, "T5B mission nodes exist at runtime")
	if event != null and door != null:
		_check(
			int(event.get("_state")) == _knock_state(event, "COMPLETED"),
			"T5B a completed door mission loads as COMPLETED"
		)
		_check(not event.knock_audio.playing, "T5B no knock audio after completion")
		_check(not _gs.has_intro_door_knock_triggered(), "T5B a completed mission has no pending knock state")
		_check(not bool(door._mission_locked), "T5B the exit is unlocked")
		_check(
			not door.interacting_components._is_locked,
			"T5B door inspection is available on load"
		)
	await _free_game_root(game_root)

	# Case C: current-schema save written mid-countdown -> the ORIGINAL
	# threshold is kept and the remaining time resumes (never restarts).
	_remove_fixture_files()
	var resume_fixture: Dictionary = _door_fixture(12, true, false, DOOR_PLAYER_POSITION)
	resume_fixture["player_data"]["gameplay_time_seconds"] = 100.0
	resume_fixture["story_data"]["intro_phone_call_finished"] = true
	resume_fixture["story_data"]["intro_door_knock_at_playtime"] = 105.0
	_write_json(SAVE_PATH, resume_fixture)
	_gs.load_game()
	_check(is_equal_approx(_gs.gameplay_time_seconds, 100.0), "T5C saved gameplay time restored (~100 s)")
	game_root = await _boot_game_root()
	event = game_root.find_child("🚪 DoorKnockEvent", true, false)
	_check(event != null, "T5C mission node exists at runtime")
	if event != null:
		_check(
			int(event.get("_state")) == _knock_state(event, "WAITING_TO_KNOCK"),
			"T5C a mid-countdown reload waits (it does not knock early)"
		)
		_check(
			is_equal_approx(float(event.get("_knock_at")), 105.0),
			"T5C the ORIGINAL threshold is kept — the countdown resumes, never restarts"
		)
		_check(
			_gs.gameplay_time_seconds >= 100.0 and _gs.gameplay_time_seconds < 105.0,
			"T5C the gameplay clock continued from the saved value"
		)
	await _free_game_root(game_root)

	# Case D: current-schema save written while the knock was already active ->
	# the door is knocking again immediately, with no countdown at all.
	_remove_fixture_files()
	var triggered_fixture: Dictionary = _door_fixture(12, true, false, DOOR_PLAYER_POSITION)
	triggered_fixture["player_data"]["gameplay_time_seconds"] = 250.0
	triggered_fixture["story_data"]["intro_phone_call_finished"] = true
	triggered_fixture["story_data"]["intro_door_knock_at_playtime"] = 220.0
	triggered_fixture["story_data"]["intro_door_knock_triggered"] = true
	_write_json(SAVE_PATH, triggered_fixture)
	_gs.load_game()
	game_root = await _boot_game_root()
	event = game_root.find_child("🚪 DoorKnockEvent", true, false)
	door = game_root.find_child("Exit_Door", true, false)
	_check(event != null and door != null, "T5D mission nodes exist at runtime")
	if event != null and door != null:
		_check(
			int(event.get("_state")) == _knock_state(event, "KNOCKING"),
			"T5D an already-triggered knock returns immediately on reload (no countdown)"
		)
		_check(_gs.has_intro_door_knock_triggered(), "T5D the triggered fact stays set")
		_check(
			bool(door._story_mode) and bool(door._story_pressable),
			"T5D the story interaction is immediately available again"
		)
	await _free_game_root(game_root)

	# Case E: threshold already elapsed but the triggered fact is missing
	# (the interruption the trigger flag exists to survive) -> still knocks
	# immediately, never a fresh countdown.
	_remove_fixture_files()
	var elapsed_fixture: Dictionary = _door_fixture(12, true, false, DOOR_PLAYER_POSITION)
	elapsed_fixture["player_data"]["gameplay_time_seconds"] = 300.0
	elapsed_fixture["story_data"]["intro_phone_call_finished"] = true
	elapsed_fixture["story_data"]["intro_door_knock_at_playtime"] = 290.0
	_write_json(SAVE_PATH, elapsed_fixture)
	_gs.load_game()
	game_root = await _boot_game_root()
	event = game_root.find_child("🚪 DoorKnockEvent", true, false)
	_check(event != null, "T5E mission node exists at runtime")
	if event != null:
		_check(
			int(event.get("_state")) == _knock_state(event, "KNOCKING"),
			"T5E an elapsed threshold knocks immediately even without the triggered flag"
		)
		_check(
			_gs.has_intro_door_knock_triggered(),
			"T5E the reconstruction persists the triggered fact from that moment on"
		)
	await _free_game_root(game_root)


# =============================================================================
# T6 — cleanup
# =============================================================================
func _t6_cleanup() -> void:
	print("T6 cleanup")
	_remove_fixture_files()
	_check(
		not FileAccess.file_exists(SAVE_PATH)
		and not FileAccess.file_exists(BACKUP_PATH)
		and not FileAccess.file_exists(SAVE_PATH + ".tmp"),
		"T6 fixture files removed from the isolated profile"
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


## Reads a DoorKnockState enum value from the event's script constants, so the
## test never hardcodes private integer literals.
func _knock_state(event: Node, state_name: String) -> int:
	var script: GDScript = event.get_script() as GDScript
	if script == null:
		return -999
	var constants: Dictionary = script.get_script_constant_map()
	var states: Variant = constants.get("DoorKnockState", {})
	if states is Dictionary:
		return int((states as Dictionary).get(state_name, -999))
	return -999


## Reads a DialoguePresentationMode enum value from the UI instance's own
## script constants. Deliberately dynamic: a parse-time reference to
## InteractionChoiceUI would pull its script in while the entry script
## compiles (before the autoload identifiers exist) and poison the whole run
## with "Identifier not found: AudioManager" (the --script compile trap).
func _dialog_mode(ui: Node, mode_name: String) -> int:
	var script: GDScript = ui.get_script() as GDScript
	if script == null:
		return -999
	var constants: Dictionary = script.get_script_constant_map()
	var modes: Variant = constants.get("DialoguePresentationMode", {})
	if modes is Dictionary:
		return int((modes as Dictionary).get(mode_name, -999))
	return -999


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


func _read_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	var text: String = file.get_as_text()
	file.close()
	var parsed: Variant = JSON.parse_string(text)
	return parsed if parsed is Dictionary else {}


## Builds a grouped fixture. Pass door_done == null for the historical shape
## (no intro_door_conversation_done key; expected for versions <= 10), or a
## bool for a v11+ shape. The v12 keys (gameplay_time_seconds,
## intro_phone_call_finished, intro_door_knock_at_playtime,
## intro_door_knock_triggered) are intentionally absent — a fixture built
## here is legacy-shaped by default, and the v12 cases add those keys to the
## returned dictionaries explicitly.
func _door_fixture(version: int, phone_done: bool, door_done: Variant, position: Vector2) -> Dictionary:
	var story: Dictionary = {
		"current_objective_text": "",
		"objective_cutscene_seen_text": "",
		"is_secret_route": false,
		"intro_phone_call_done": phone_done,
	}
	if door_done != null:
		story["intro_door_conversation_done"] = bool(door_done)
	return {
		"version": version,
		"player_data": {
			"player_position": {"x": position.x, "y": position.y},
			"player_position_saved": true,
			"player_name": "",
			"current_zone_id": "environment_a",
			"current_environment_id": "home",
		},
		"inventory_data": {},
		"story_data": story,
		"world_data": {"power_turned_on": false},
	}


## Boots GameRoot with Home loaded (mirrors environment_identity_test).
func _boot_game_root() -> Node:
	var packed: PackedScene = load("res://scenes/game/game_root.tscn") as PackedScene
	var game_root: Node = packed.instantiate()
	_tree.root.add_child(game_root)
	_tree.current_scene = game_root
	await _frames(3)
	return game_root


## Boots GameRoot and shrinks the knock countdown before DoorKnockEvent's
## deferred initialization flush, so the full live flow fits the test's
## wall-clock budget. The authored 20-second default is asserted separately
## (T1 statically, T5A through the real initialization path).
func _boot_game_root_with_fast_knock() -> Node:
	var packed: PackedScene = load("res://scenes/game/game_root.tscn") as PackedScene
	var game_root: Node = packed.instantiate()
	_tree.root.add_child(game_root)
	_tree.current_scene = game_root

	var event: Node = game_root.find_child("🚪 DoorKnockEvent", true, false)
	if event != null:
		event.knock_delay_sec = 0.2
		event.knock_repeat_gap_sec = 0.05

	await _frames(3)
	return game_root


func _free_game_root(game_root: Node) -> void:
	if _tree.current_scene == game_root:
		_tree.current_scene = null
	game_root.queue_free()
	await _frames(3)
