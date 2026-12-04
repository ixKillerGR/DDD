extends Area2D
class_name ZoneTransition

signal transition_started(body: Node2D)
signal condition_rejected(body: Node2D, condition: TransitionCondition)
signal before_teleport(body: Node2D, destination_zone: ZoneDefinition)
signal after_teleport(body: Node2D, destination_zone: ZoneDefinition)
signal transition_finished(body: Node2D)

@export_group("Player Filter")
@export var player_group: StringName = &"player"
@export var fallback_player_node_name: StringName = &"player"

@export_group("Destination")
@export var destination_zone: ZoneDefinition
@export_node_path("Marker2D") var destination_marker_path: NodePath
@export var fallback_destination_position: Vector2 = Vector2.ZERO

@export_group("Flow")
@export var enabled: bool = true
## When true (default — matches every existing zone door/edge in the game
## that doesn't use an interaction prompt), simply walking into this
## Area2D starts the transition automatically. This is the original,
## always-on behavior and nothing about it changes for those doors.
##
## Set this to FALSE for a ZoneTransition that must only ever fire when
## something else calls trigger() explicitly — e.g. a door gated behind an
## Interactable + Leave/Stay prompt. This is enforced here in script, not
## by a scene-file "Monitoring" checkbox, so it can't be silently missed
## the way it was for Exit_House in home.tscn: an Interactable and options
## UI were added in front of that door, but the ZoneTransition itself kept
## reacting to plain body_entered contact and teleported the player before
## they ever pressed the interact key or chose "Leave."
@export var auto_trigger_on_collision: bool = true
@export var use_fade: bool = true
@export var apply_camera_immediately: bool = true
## While true, the triggering body's input is locked (via
## acquire_input_lock/release_input_lock, if the body supports them) for the
## ENTIRE transition sequence — from the moment conditions pass to the
## moment fade-in and every post-transition event have finished. Turn off
## only for a transition that should deliberately never block input (rare).
@export var lock_player_input_during_transition: bool = true

@export_group("Conditions And Events")
@export var conditions: Array[TransitionCondition] = []
@export var pre_transition_events: Array[TransitionEvent] = []
@export var rejection_events: Array[TransitionEvent] = []
@export var post_transition_events: Array[TransitionEvent] = []

var _busy: bool = false

func _ready() -> void:
	if not body_entered.is_connected(_on_body_entered):
		body_entered.connect(_on_body_entered)

func _on_body_entered(body: Node2D) -> void:
	# This is the automatic, walk-into-it path only. A ZoneTransition
	# configured with auto_trigger_on_collision = false (e.g. Exit_House,
	# once you set this on it in the Inspector) will simply ignore plain
	# contact here — the only way it can fire is through trigger() below.
	if not auto_trigger_on_collision:
		return
	_attempt_transition(body)

## Public entry point so other systems (e.g. HouseLeaveInteraction) can
## manually trigger this transition for a body that is already standing
## inside this Area2D, without needing to go through the automatic
## collision path above. Unlike _on_body_entered, this always attempts the
## transition regardless of auto_trigger_on_collision — that flag only
## controls whether plain contact counts as a trigger, not whether this
## ZoneTransition can be triggered at all.
func trigger(body: Node2D) -> void:
	_attempt_transition(body)

func _attempt_transition(body: Node2D) -> void:
	if _busy or not enabled:
		return
	if not _is_player_body(body):
		return
	_run_transition(body)

func _run_transition(body: Node2D) -> void:
	_busy = true

	if not _validate_configuration():
		_busy = false
		return

	var failed_condition := _get_failed_condition(body)
	if failed_condition != null:
		condition_rejected.emit(body, failed_condition)
		await _on_transition_rejected(body, failed_condition)
		_busy = false
		return

	if not _can_transition(body):
		_busy = false
		return

	# Lock player input for the full duration of the transition. Uses this
	# ZoneTransition instance's own name as the lock owner key so the lock
	# is uniquely attributable (visible via Player.get_input_lock_count()
	# debugging) and so release_input_lock() below always targets exactly
	# the lock this instance acquired — never someone else's.
	var lock_owner: StringName = &""
	var input_lock_acquired := false
	if lock_player_input_during_transition and body.has_method("acquire_input_lock"):
		lock_owner = body.acquire_input_lock(StringName("zone_transition_%s" % get_path()))
		input_lock_acquired = true

	transition_started.emit(body)

	for event: TransitionEvent in pre_transition_events:
		if event != null:
			await event.run(self, body)

	before_teleport.emit(body, destination_zone)
	await _before_teleport(body)

	if use_fade:
		await _fade_to_black()

	var destination := _get_destination_position()
	body.global_position = destination

	GameState.set_player_location(destination, destination_zone.zone_id)

	# Camera repositioning happens here, entirely while the screen is black.
	# This is the section that actually caused the harsh yank: changing a
	# Camera2D's limits or letting it drift toward a new target position does
	# NOT move it instantly on screen if position_smoothing_enabled is true —
	# it eases over several frames. Previously we applied limits and then
	# went straight into _fade_to_normal(), so the reveal happened mid-ease
	# and the camera visibly snapped/dragged into place right as the player
	# saw the new area — the "yank."
	#
	# Fix: apply the limits, force the camera to re-align to its target
	# immediately (reset_smoothing), and give the engine one physics frame
	# to actually process that reposition — all before any fade-in starts.
	if apply_camera_immediately:
		await _apply_camera_limits_and_snap(body)

	after_teleport.emit(body, destination_zone)
	await _after_teleport(body)

	for event: TransitionEvent in post_transition_events:
		if event != null:
			await event.run(self, body)

	if use_fade:
		await _fade_to_normal()

	transition_finished.emit(body)

	# Release LAST, after fade-in and every post-transition event have
	# finished, so the player can't move while still visually mid-fade or
	# mid-event. Guaranteed to run on this path; see _run_transition's
	# earlier returns above — none of them can acquire a lock without
	# reaching this release, since the lock is only acquired after every
	# early-return check (_validate_configuration, condition, _can_transition)
	# has already passed.
	if input_lock_acquired and body.has_method("release_input_lock"):
		body.release_input_lock(lock_owner)

	_busy = false

func _is_player_body(body: Node2D) -> bool:
	if body == null:
		return false
	if not String(player_group).is_empty() and body.is_in_group(player_group):
		return true
	return not String(fallback_player_node_name).is_empty() and body.name == fallback_player_node_name

func _validate_configuration() -> bool:
	if destination_zone == null:
		push_error("ZoneTransition '%s': destination_zone is not assigned." % name)
		return false
	if not destination_zone.is_valid_definition():
		return false
	if _get_destination_marker() == null and fallback_destination_position == Vector2.ZERO:
		push_error("ZoneTransition '%s': set destination_marker_path or fallback_destination_position." % name)
		return false
	return true

func _get_failed_condition(body: Node2D) -> TransitionCondition:
	for condition: TransitionCondition in conditions:
		if condition == null:
			continue
		if not condition.is_met(self, body):
			return condition
	return null

func _get_destination_marker() -> Marker2D:
	if destination_marker_path.is_empty():
		return null
	return get_node_or_null(destination_marker_path) as Marker2D

func _get_destination_position() -> Vector2:
	var marker := _get_destination_marker()
	if marker != null:
		return marker.global_position
	return fallback_destination_position

func _apply_camera_limits_and_snap(body: Node2D) -> void:
	var camera := body.get_node_or_null("Camera2D") as Camera2D
	if camera == null:
		push_error("ZoneTransition '%s': Player Camera2D child was not found." % name)
		return

	ZoneRegistry.apply_definition_to_camera(camera, destination_zone)

	# Force the camera to jump straight to its target instead of easing.
	# reset_smoothing() tells Godot "don't interpolate the next update,
	# just go" — this is the actual fix for the yank. Without this call the
	# camera still eases toward align_to_position over the next N frames,
	# and that ease becomes visible the moment fade_to_normal reveals it.
	camera.reset_smoothing()
	camera.align()

	# Wait one physics frame so the engine actually commits the snapped
	# position before we touch the fade. Without this the fade-in can start
	# in the same frame the limits/position changed, before Camera2D's
	# internal transform has updated — same visible-yank symptom, just from
	# a one-frame race instead of the smoothing ease.
	await body.get_tree().physics_frame

## Timeout-guarded fades (XSY-4). Both waits are bounded the same way
## TransitionExecutor bounds its black fade: if a completion signal never
## arrives (interrupted fade, dropped signal), the transition continues with
## a loud error instead of suspending this coroutine forever. The teleport
## below therefore always happens exactly once, the input lock acquired for
## the transition is always released at the end of _run_transition(), and a
## timed-out fade cannot leave the screen permanently black —
## TransitionScreen.fade_to_normal() self-heals its own overlay state.
func _fade_to_black() -> void:
	await TransitionExecutor.fade_to_black(self, "ZoneTransition '%s'" % name)

func _fade_to_normal() -> void:
	var screen: Node = get_node_or_null("/root/TransitionScreen")
	if screen == null:
		# Preserve the previous silent no-op: there is nothing to reveal.
		return
	screen.fade_to_normal()

	var wait := TransitionExecutor.SignalWait.new()
	wait.watch(screen, &"transition_ended", TransitionExecutor.DEFAULT_SIGNAL_TIMEOUT_SEC, get_tree())
	await wait.finished

	if wait.timed_out:
		push_error(
			"ZoneTransition '%s': fade-in did not finish within %.1fs; continuing so the player is never left locked." % [name, TransitionExecutor.DEFAULT_SIGNAL_TIMEOUT_SEC]
		)

func _can_transition(_body: Node2D) -> bool:
	return true

func _before_teleport(_body: Node2D) -> void:
	pass

func _after_teleport(_body: Node2D) -> void:
	pass

func _on_transition_rejected(body: Node2D, condition: TransitionCondition) -> void:
	if rejection_events.is_empty() and condition != null and not condition.rejection_message.strip_edges().is_empty():
		# Route the rejection message through the project's sole interaction UI.
		var current_scene := get_tree().current_scene
		if current_scene != null:
			var lines: Array = [{"speaker": "", "text": condition.rejection_message}]
			var choice_ui := InteractionChoicePresenter.show_lines(lines, body, current_scene)
			if choice_ui != null:
				await choice_ui.dialogue_finished
		return

	for event: TransitionEvent in rejection_events:
		if event != null:
			await event.run(self, body)
