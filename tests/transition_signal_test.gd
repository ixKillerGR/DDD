extends SceneTree

## transition_signal_test.gd — verification harness for the two reported
## runtime errors:
##   A) emit_signalp: "Error calling from signal 'animation_finished' to
##      callable: 'RefCounted::_on_target_fired': Method expected 0
##      argument(s), but called with 1."
##   B) transition_screen.gd: "fade-in did not finish within 5.0s" pushed from
##      the timeout recovery path.
##
## Root cause under test: TransitionExecutor.SignalWait's handler took zero
## arguments, so its wait on animation_finished(anim_name: StringName) could
## never resolve — the emission itself failed (A), and every fade-in then
## healed via the 5-second safety timeout (B).
##
## VERIFIED SCOPE:
##   T1 — SignalWait unit behaviour: zero-argument signals resolve (and the
##        late timeout is a no-op); an argument-filtered wait ignores other
##        firings and resolves on its own; both resolve via timeout when
##        nothing arrives; firings after resolution never re-fire.
##   T2 — TransitionScreen: fade_to_black resolves on its animation; the
##        fade-in resolves on ITS OWN animation in ~1 s; state restoration
##        (overlay hidden, transitioning cleared, pause blocker dropped,
##        shader progress 0); two consecutive cycles with exactly one
##        transition_ended each; a 5.5 s quiet window proving a completed
##        fade-in never triggers the timeout callback; an interrupted fade-in
##        heals through the timeout exactly once.
##   T3 - Full door transitions end to end: click EXIT in the perspective
##        view, then use the exterior door's numbered prompt. Each trip runs
##        one fade cycle with exactly-once signals, zone/position changes,
##        released input locks and the screen normal.
##
## EXPECTED STDERR: the interrupted-fade-in test deliberately pushes ONE
## "fade-in did not finish within 5.0s" error (its recovery path under test).
## Zero "Method expected 0 argument(s)" lines must appear anywhere.
##
## HOW TO RUN
##   A. Standalone (recommended):
##        Godot --headless --script res://tests/transition_signal_test.gd
##      Exit code 0 = all checks passed; 1 = at least one failure.
##   B. From a wrapping SceneTree script (used by automated agents):
##        var runner: Object = load("res://tests/transition_signal_test.gd").new()
##        var failures: int = await runner.run_all(self)
##
## DATA SAFETY: _init() redirects application/config/name to a disposable
## user-data profile BEFORE the engine adds the autoloads. Scene paths are
## lazily loaded and autoloads are resolved through node lookups (the Godot
## 4.7 --script entry-script compile-order trap — see camera_mode_test.gd for
## the full explanation).

const ISOLATED_PROFILE := "HorrorTransitionSignalTest"

const GAME_ROOT_SCENE_PATH := "res://scenes/game/game_root.tscn"

var _tree: SceneTree
var _screen: Node
var _checks: int = 0
var _failures: int = 0

var _started_count: int = 0
var _black_count: int = 0
var _ended_count: int = 0

# T1 SignalWait unit-test counters (members because GDScript lambdas capture
# locals by value — the same constraint SignalWait itself documents).
var _t1_zero_hits: int = 0
var _t1_filtered_hits: int = 0
var _t1_timeout_hits: int = 0
var _t1_filtered_timeout_hits: int = 0

# T4 pause-behaviour counter.
var _t4_hits: int = 0


class Emitter:
	extends Node

	signal zero_arg
	signal one_arg(value: StringName)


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
		push_error("transition_signal_test: WATCHDOG fired — aborting")
		quit(3)
	)
	var failures: int = await run_all(self)
	var verdict: String = "PASS" if failures == 0 else "FAIL"
	print("== transition_signal_test: ", verdict, " (", failures, " failures / ", _checks, " checks) ==")
	quit(1 if failures > 0 else 0)


## Wrapper entry. Returns the number of failed checks.
func run_all(tree: SceneTree) -> int:
	_tree = tree
	print("===== transition_signal_test ", Time.get_datetime_string_from_system(), " =====")
	print("isolated user://: ", ProjectSettings.globalize_path("user://"))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://"))

	_check(
		ProjectSettings.globalize_path("user://").contains(ISOLATED_PROFILE),
		"bootstrap isolation: user:// is the disposable profile"
	)

	await _t1_signal_wait_unit()
	await _t2_transition_screen()
	await _t3_door_transitions()
	await _t4_signal_wait_pause()

	print("== checks: ", _checks, "  failures: ", _failures, " ==")
	return _failures


# =============================================================================
# T4 — SignalWait pause behaviour (the pausable-timeout correction)
# =============================================================================
func _t4_signal_wait_pause() -> void:
	print("T4 SignalWait pause behaviour")
	var emitter := Emitter.new()
	emitter.name = "T4Emitter"
	_tree.root.add_child(emitter)

	# 1. Unpaused: a signal resolves the wait normally (no spurious timeout).
	var w1 := TransitionExecutor.SignalWait.new()
	w1.watch(emitter, &"zero_arg", 2.0, _tree)
	emitter.zero_arg.emit()
	await _tree.process_frame
	_check(not w1.timed_out, "T4 an unpaused wait resolves on its signal, not the timeout")

	# 2. Unpaused: an unresolved wait still times out (the dropped-signal guard).
	var w2 := TransitionExecutor.SignalWait.new()
	w2.watch(emitter, &"zero_arg", 0.3, _tree)
	var timed_out: bool = await _wait_until(func(): return w2.timed_out, 3.0)
	_check(timed_out, "T4 an unpaused wait still times out when the signal never comes")

	# 3. Paused: the timeout must NOT fire while the tree is paused, even after
	#    more wall time than the timeout itself.
	_t4_hits = 0
	var w3 := TransitionExecutor.SignalWait.new()
	w3.finished.connect(_on_t4_finished)
	w3.watch(emitter, &"zero_arg", 0.5, _tree)
	_tree.paused = true
	await _tree.create_timer(1.2).timeout
	_check(
		_t4_hits == 0 and not w3.timed_out,
		"T4 a paused tree freezes the timeout (1.2 s of wall time past a 0.5 s wait)"
	)
	_check(not w3.finished.get_connections().is_empty(), "T4 the wait is still armed (not resolved) while paused")

	# 4. Unpause: the remaining timeout resumes and heals exactly once.
	_tree.paused = false
	var healed: bool = await _wait_until(func(): return w3.timed_out, 3.0)
	_check(healed and _t4_hits == 1, "T4 the timeout resumes after unpausing and fires exactly once")

	# 5. The real gameplay fade still works with the same pausable helper.
	_screen = _tree.root.get_node_or_null("TransitionScreen")
	_check(_screen != null, "T4 TransitionScreen present")
	if _screen != null:
		var black_before: int = _black_count
		var ended_before: int = _ended_count
		_screen.fade_to_black()
		var black_ok: bool = await _wait_until(func(): return _black_count > black_before, 3.0)
		await _screen.fade_to_normal()
		_check(
			black_ok and _ended_count == ended_before + 1
			and not _screen.is_transitioning() and not _screen.color_rect.visible,
			"T4 the gameplay fade still completes normally with the pausable timer"
		)

	emitter.queue_free()
	await _tree.process_frame


func _on_t4_finished() -> void:
	_t4_hits += 1


# =============================================================================
# T1 — SignalWait unit behaviour
# =============================================================================
func _t1_signal_wait_unit() -> void:
	print("T1 SignalWait unit behaviour")
	var emitter := Emitter.new()
	_tree.root.add_child(emitter)

	# Zero-argument signal resolves the wait; the already-armed timeout that
	# fires afterwards must be a harmless no-op.
	var wait_zero := TransitionExecutor.SignalWait.new()
	wait_zero.finished.connect(func(): _t1_zero_hits += 1)
	wait_zero.watch(emitter, &"zero_arg", 0.4, _tree)
	emitter.zero_arg.emit()
	await _tree.process_frame
	_check(_t1_zero_hits == 1, "T1 zero-argument signal resolves watch()")
	await _tree.create_timer(0.7).timeout
	_check(
		_t1_zero_hits == 1 and not wait_zero.timed_out,
		"T1 late timeout after a signal resolution is a no-op"
	)

	# Argument-filtered wait: other firings are ignored, its own resolves it.
	var wait_filtered := TransitionExecutor.SignalWait.new()
	wait_filtered.finished.connect(func(): _t1_filtered_hits += 1)
	wait_filtered.watch_matching(emitter, &"one_arg", &"expected", 2.0, _tree)
	emitter.one_arg.emit(&"unrelated")
	await _tree.process_frame
	_check(_t1_filtered_hits == 0, "T1 mismatched firing does not resolve a filtered wait")
	emitter.one_arg.emit(&"expected")
	await _tree.process_frame
	_check(
		_t1_filtered_hits == 1 and not wait_filtered.timed_out,
		"T1 matching firing resolves the filtered wait"
	)

	# Timeout path: nothing arrives, the wait resolves with timed_out = true,
	# and a later firing must not re-emit.
	var wait_timeout := TransitionExecutor.SignalWait.new()
	wait_timeout.finished.connect(func(): _t1_timeout_hits += 1)
	wait_timeout.watch(emitter, &"zero_arg", 0.3, _tree)
	await wait_timeout.finished
	_check(wait_timeout.timed_out, "T1 unresolved wait times out with timed_out=true")
	emitter.zero_arg.emit()
	await _tree.process_frame
	_check(_t1_timeout_hits == 1, "T1 firing after a timeout does not re-fire the wait")

	# Filtered timeout: mismatches alone never resolve it; the timeout heals
	# once, and a late MATCHING firing afterwards is inert.
	var wait_filtered_timeout := TransitionExecutor.SignalWait.new()
	wait_filtered_timeout.finished.connect(func(): _t1_filtered_timeout_hits += 1)
	wait_filtered_timeout.watch_matching(emitter, &"one_arg", &"expected", 0.3, _tree)
	emitter.one_arg.emit(&"other")
	await wait_filtered_timeout.finished
	_check(
		wait_filtered_timeout.timed_out and _t1_filtered_timeout_hits == 1,
		"T1 filtered wait whose firing never comes times out exactly once"
	)
	emitter.one_arg.emit(&"expected")
	await _tree.process_frame
	_check(
		_t1_filtered_timeout_hits == 1,
		"T1 late matching firing after a filtered timeout does not re-fire"
	)

	emitter.queue_free()
	await _tree.process_frame


# =============================================================================
# T2 — TransitionScreen fade cycles
# =============================================================================
func _t2_transition_screen() -> void:
	print("T2 TransitionScreen fade cycles")
	_screen = _tree.root.get_node_or_null("TransitionScreen")
	_check(_screen != null, "T2 TransitionScreen autoload present")
	if _screen == null:
		return

	_screen.connect(&"transition_started", _on_screen_transition_started)
	_screen.connect(&"on_transition_finished", _on_screen_black_finished)
	_screen.connect(&"transition_ended", _on_screen_transition_ended)

	# --- Cycle 1: explicit mid-fade state checks, then both halves timed.
	var black_before: int = _black_count
	var ended_before: int = _ended_count
	var black_start: int = Time.get_ticks_msec()
	_screen.fade_to_black()
	_check(
		_screen.is_transitioning() and _screen.is_in_group(&"pause_blocker"),
		"T2 fade_to_black sets the transitioning state and pause blocker"
	)
	var black_ok: bool = await _wait_until(func(): return _black_count > black_before, 3.0)
	var black_ms: int = Time.get_ticks_msec() - black_start
	_check(
		black_ok and _black_count == black_before + 1,
		"T2 fade_to_black completes on its animation_finished"
	)
	_check(black_ms < 2000, "T2 fade-out took %d ms (animation-driven, not a timeout)" % black_ms)
	_check(is_equal_approx(_shader_progress(), 1.0), "T2 gameplay fade reaches the exact opaque endpoint")

	var reveal_start: int = Time.get_ticks_msec()
	await _screen.fade_to_normal()
	var reveal_ms: int = Time.get_ticks_msec() - reveal_start
	print("T2 cycle 1 timings: fade_out=%d ms fade_in=%d ms" % [black_ms, reveal_ms])
	_check(
		_ended_count == ended_before + 1,
		"T2 reveal emits transition_ended exactly once"
	)
	_check(
		reveal_ms < 2500,
		"T2 fade-in took %d ms — resolves on its own animation_finished, not the 5 s timeout" % reveal_ms
	)
	_check(not _screen.is_transitioning(), "T2 transitioning state cleared after reveal")
	_check(not _screen.is_in_group(&"pause_blocker"), "T2 pause blocker released after reveal")
	_check(not _screen.color_rect.visible, "T2 overlay hidden after reveal")
	_check(is_zero_approx(_shader_progress()), "T2 shader progress returns to the exact fully clear endpoint")

	# --- Cycle 2: a completed transition directly followed by another one.
	var cycle2: Dictionary = await _run_fade_cycle()
	print(
		"T2 cycle 2 timings: fade_out=%d ms fade_in=%d ms" %
		[cycle2["black_ms"], cycle2["reveal_ms"]]
	)
	_check(
		cycle2["black_ok"] and cycle2["black_ms"] < 2000,
		"T2 consecutive fade-out on its animation (%d ms)" % cycle2["black_ms"]
	)
	_check(
		cycle2["reveal_ms"] < 2500 and cycle2["ended_delta"] == 1,
		"T2 consecutive fade-in in one cycle (%d ms), one transition_ended" % cycle2["reveal_ms"]
	)
	_check(
		not _screen.is_transitioning() and not _screen.color_rect.visible,
		"T2 screen normal after the consecutive cycle"
	)

	# --- Quiet window: a COMPLETED fade-in must not trigger the timeout.
	var quiet_started: int = _started_count
	var quiet_black: int = _black_count
	var quiet_ended: int = _ended_count
	await _tree.create_timer(5.5).timeout
	_check(
		_started_count == quiet_started
		and _black_count == quiet_black
		and _ended_count == quiet_ended,
		"T2 no stale timeout activity in the 5.5 s after completion"
	)
	_check(
		not _screen.is_transitioning() and not _screen.color_rect.visible,
		"T2 screen still normal after the quiet window"
	)

	# --- Interrupted fade-in: the expected animation is replaced, so its
	# finish never arrives. The timeout must heal exactly once and restore
	# every piece of visible/input state (the ONE deliberate error in stderr).
	var interrupted_before: int = _black_count
	_screen.fade_to_black()
	await _wait_until(func(): return _black_count > interrupted_before, 3.0)

	var interrupt_ended_before: int = _ended_count
	var heal_start: int = Time.get_ticks_msec()
	_screen.fade_to_normal()
	_screen.animation_player.play("fade_to_black")  # replaces the fade-in mid-flight
	var healed: bool = await _wait_until(func(): return _ended_count > interrupt_ended_before, 8.0)
	var heal_ms: int = Time.get_ticks_msec() - heal_start
	print("T2 interrupted fade-in healed after %d ms" % heal_ms)
	_check(
		healed and _ended_count == interrupt_ended_before + 1,
		"T2 interrupted fade-in still completes transition_ended exactly once"
	)
	_check(
		heal_ms >= 3800 and heal_ms <= 8000,
		"T2 interrupted fade-in heals via the timeout path (%d ms)" % heal_ms
	)
	_check(
		not _screen.is_transitioning()
		and not _screen.is_in_group(&"pause_blocker")
		and not _screen.color_rect.visible,
		"T2 healed state fully restored after the interruption"
	)


## One complete fade-out + fade-in cycle with timing counters.
func _run_fade_cycle() -> Dictionary:
	var black_before: int = _black_count
	var ended_before: int = _ended_count
	var t0: int = Time.get_ticks_msec()
	_screen.fade_to_black()
	var black_ok: bool = await _wait_until(func(): return _black_count > black_before, 3.0)
	var black_ms: int = Time.get_ticks_msec() - t0
	var t1: int = Time.get_ticks_msec()
	await _screen.fade_to_normal()
	var reveal_ms: int = Time.get_ticks_msec() - t1
	return {
		"black_ok": black_ok,
		"black_ms": black_ms,
		"reveal_ms": reveal_ms,
		"ended_delta": _ended_count - ended_before,
	}


# =============================================================================
# T3 — Full door transitions end to end
# =============================================================================
func _t3_door_transitions() -> void:
	print("T3 door transitions end to end")

	var game_state: Node = _tree.root.get_node_or_null("GameState")
	_check(game_state != null, "T3 GameState autoload present")
	if game_state == null:
		return

	# Deterministic starting point: the isolated user:// profile persists
	# between runs, and a save left behind by a previous run (for example a
	# position already inside the door's doorstep strip) would change what
	# this session boots with. Clear the fixture saves and reload — fresh
	# defaults — before seeding the completed mission progression.
	_remove_isolated_save_fixtures()
	game_state.load_game()

	# Legitimately complete the opening mission progression BEFORE the session
	# boots: DoorKnockEvent reconstructs the COMPLETED state from the saved
	# milestones, which is what unlocks the exit door — the real progression
	# path, not a debug bypass.
	game_state.mark_intro_phone_call_done()
	game_state.mark_intro_door_conversation_done()

	var game_root: Node = (load(GAME_ROOT_SCENE_PATH) as PackedScene).instantiate()
	_tree.root.add_child(game_root)
	await _tree.process_frame
	await _tree.process_frame

	var player: Node2D = game_root.find_child("player", true, false) as Node2D
	var exit_door: Node = game_root.find_child("Exit_Door", true, false)
	var enter_door: Node = game_root.find_child("Enter_Door", true, false)
	_check(
		player != null and exit_door != null and enter_door != null,
		"T3 session player and both doors present"
	)
	if player == null or exit_door == null or enter_door == null:
		game_root.queue_free()
		return

	var unlocked: bool = await _wait_until(
		func(): return exit_door.is_mission_locked() == false,
		3.0
	)
	_check(unlocked, "T3 Exit_Door gate open via the completed-progression reconstruction")

	# --- Pass 1: Exit_Door -> Exterior.
	var exit_view := await _open_exit_view(exit_door, player)
	if exit_view == null:
		game_root.queue_free()
		await _tree.process_frame
		return

	var before_zone: String = String(game_state.current_zone_id)
	var before_position: Vector2 = player.global_position
	var started_before: int = _started_count
	var ended_before: int = _ended_count
	var exit_button: Node2D = exit_view.perspective_choices.get_node("Choice1")
	var composition_transform: Transform2D = exit_view.perspective_composition.get_global_transform()
	var exit_center: Vector2 = composition_transform.affine_inverse() * exit_button.global_position
	var door_ms: int = await _time_door_transition(exit_door, _click_perspective.bind(exit_view, exit_center))
	print("T3 exit door transition: %d ms" % door_ms)
	_check(door_ms > 1500, "T3 exit door ran a full fade cycle (%d ms)" % door_ms)
	_check(
		door_ms < 5500,
		"T3 exit door completed well under the 5 s guard (%d ms; the stall added ~5000 ms)" % door_ms
	)
	_check(_started_count == started_before + 1, "T3 exit door emitted transition_started exactly once")
	_check(_ended_count == ended_before + 1, "T3 exit door emitted transition_ended exactly once")
	_check(
		String(game_state.current_zone_id) != before_zone,
		"T3 zone changed on exit (%s -> %s)" % [before_zone, String(game_state.current_zone_id)]
	)
	_check(
		player.global_position.distance_to(before_position) > 100.0,
		"T3 player teleported to the exterior spawn"
	)
	_check(
		not _screen.is_transitioning() and not _screen.color_rect.visible,
		"T3 screen normal after the exit"
	)
	_check(int(player.get_input_lock_count()) == 0, "T3 no input lock left after the exit")

	# --- Pass 2: Enter_Door -> LivingRoom (completion followed by another
	# full transition).
	var exterior_zone: String = String(game_state.current_zone_id)
	var started_before2: int = _started_count
	var ended_before2: int = _ended_count
	# The room-art clamp is independent of this test and can pull the live
	# player's x back into the room's bounds while approaching outdoors.
	player.set("clamp_sprite_to_room", false)
	var door_ms2: int = await _drive_door(enter_door, player)
	print("T3 enter door transition: %d ms" % door_ms2)
	_check(
		door_ms2 > 1500 and door_ms2 < 5500,
		"T3 enter door ran one full fade cycle under the guard (%d ms)" % door_ms2
	)
	_check(_started_count == started_before2 + 1, "T3 enter door emitted transition_started exactly once")
	_check(_ended_count == ended_before2 + 1, "T3 enter door emitted transition_ended exactly once")
	_check(
		String(game_state.current_zone_id) == "environment_a",
		"T3 back in the living room zone (%s -> %s)" % [exterior_zone, String(game_state.current_zone_id)]
	)
	_check(
		not _screen.is_transitioning() and not _screen.color_rect.visible,
		"T3 screen normal after the re-entry"
	)
	_check(int(player.get_input_lock_count()) == 0, "T3 no input lock left after the re-entry")

	game_root.queue_free()
	await _tree.process_frame


func _open_exit_view(door: Node, player: Node2D) -> Node:
	var range_rect: Rect2 = door.interact_range_world_rect
	player.global_position = Vector2(range_rect.get_center().x, range_rect.end.y - 7.0)
	var in_range := await _wait_until(func(): return door.interacting_components._player_in_range, 3.0)
	_check(in_range, "T3 player is in the exit door's interaction range")
	if not in_range:
		return null

	_inject_key(KEY_E)
	var opened := await _wait_until(
		func(): return is_instance_valid(door._door_view_ui) and not door._is_transitioning,
		5.0
	)
	_check(opened, "T3 E opens the perspective view")
	if not opened:
		return null

	var view: Node = door._door_view_ui
	_check(not view.perspective_choices.visible, "T3 exit choices start hidden")
	_click_perspective(view, Vector2(520, 420))
	var choices_ready := await _wait_until(func(): return view._choices_input_enabled, 3.0)
	_check(choices_ready, "T3 clicking the door enables its choices after the reveal")
	return view if choices_ready else null


func _click_perspective(view: Node, reference_position: Vector2) -> void:
	var position: Vector2 = view.perspective_composition.get_global_transform_with_canvas() * reference_position
	var motion := InputEventMouseMotion.new()
	motion.position = position
	motion.global_position = position
	_tree.root.push_input(motion, true)
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = position
		event.global_position = position
		event.pressed = pressed
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
		_tree.root.push_input(event, true)


## The wait requires a prompt that still HAS its choices: a prompt that was
## just hidden is still "showing" while it fades, and a key pressed into that
## window is dropped by the input handler.
func _drive_door(door: Node, player: Node2D) -> int:
	player.global_position = door.interacting_components.global_position

	var showing: bool = await _wait_until(
		func(): return _prompt_ready(door),
		3.0
	)
	_check(showing, "T3 prompt list appears at '%s'" % door.name)
	if not showing:
		return -1

	return await _time_door_transition(door, _inject_key.bind(KEY_1))


func _time_door_transition(door: Node, activate: Callable) -> int:
	var t0: int = Time.get_ticks_msec()
	activate.call()
	var started: bool = await _wait_until(func(): return door._is_transitioning, 3.0)
	_check(started, "T3 door '%s' transition started" % door.name)
	if not started:
		return -1
	var finished: bool = await _wait_until(func(): return not door._is_transitioning, 12.0)
	_check(finished, "T3 door '%s' transition finished" % door.name)
	if not finished:
		return -1
	return Time.get_ticks_msec() - t0


# =============================================================================
# Helpers
# =============================================================================

func _check(condition: bool, label: String) -> void:
	_checks += 1
	if condition:
		return
	_failures += 1
	print("FAIL: ", label)


func _on_screen_transition_started() -> void:
	_started_count += 1


func _on_screen_black_finished() -> void:
	_black_count += 1


func _on_screen_transition_ended() -> void:
	_ended_count += 1


func _shader_progress() -> float:
	var mat: ShaderMaterial = _screen.color_rect.material as ShaderMaterial
	if mat == null:
		return 0.0
	return absf(float(mat.get_shader_parameter(&"progress")))


func _inject_key(code: Key) -> void:
	for pressed in [true, false]:
		var event := InputEventKey.new()
		event.physical_keycode = code
		event.keycode = code
		event.pressed = pressed
		_tree.root.push_input(event, true)


## Polls a predicate until it is true or the timeout elapses (approximate,
## like every SceneTreeTimer-based wait in this project's test harnesses).
func _wait_until(predicate: Callable, timeout_sec: float) -> bool:
	var deadline: int = Time.get_ticks_msec() + int(timeout_sec * 1000.0)
	while Time.get_ticks_msec() < deadline:
		if predicate.call():
			return true
		await _tree.create_timer(0.03).timeout
	return bool(predicate.call())


## True when the door's option list is up with its choices populated. The
## choices check matters: a prompt that is fading out is still "showing"
## while its choice array has already been cleared, and keys pressed in that
## window are ignored.
func _prompt_ready(door: Node) -> bool:
	if door._prompt == null:
		return false
	if door._prompt._choices.is_empty():
		return false
	return door._prompt.is_showing()


## Removes the isolated profile's save fixtures. This suite boots gameplay
## sessions, so a save left by a previous run must not leak into this one;
## paths must match GameState.SAVE_PATH / BACKUP_PATH (the caller's _init()
## redirect guarantees this only ever touches the isolated profile).
func _remove_isolated_save_fixtures() -> void:
	for path: String in [
		"user://game_progress.save",
		"user://game_progress.backup",
		"user://game_progress.save.tmp",
	]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
