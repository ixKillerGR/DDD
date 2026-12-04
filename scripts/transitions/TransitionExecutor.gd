class_name TransitionExecutor
extends RefCounted

# =============================================================================
# TransitionExecutor
#
# Stateless transition-execution primitives shared by callers that run a
# move-the-player transition sequence (currently the Home Door interaction).
# This centralizes the sequence that used to be embedded in Door.gd and
# duplicated in ZoneTransition.gd: destination validation and resolution,
# player input locking, the guarded fades around the teleport, and the camera
# limits + snap.
#
# Ownership and boundaries:
#   - Plain utility class, not an AutoLoad, not a node, not a singleton (the
#     same convention ZoneRegistry uses). It keeps no state; every function
#     is static and receives its context from the caller.
#   - It does NOT decide which environment should load. Environment selection
#     stays with GameRoot; no environment id appears in this file.
#   - Caller-specific pacing stays with the caller (e.g. the door's
#     "hold in black" duration is not a generic execution step).
#
# Autoload access note: GDScript cannot resolve AutoLoad identifiers inside
# static functions, so autoloads are looked up through the project's existing
# absolute node-path convention (/root/TransitionScreen, /root/GameState) —
# the same lookup the callers already used.
#
# Fade soft-lock protection: TransitionScreen is an external AutoLoad. If its
# on_transition_finished signal is ever delayed, dropped, or never fires (an
# interrupted fade, two callers racing on the same autoload, etc.), a plain
# `await` would hang the caller forever — and the player's input lock is
# already acquired by that point, so the game would be permanently soft-
# locked. fade_to_black() bounds the wait and continues loudly on timeout.
# =============================================================================

## How long fade_to_black() waits for TransitionScreen's
## on_transition_finished signal before continuing anyway.
const DEFAULT_SIGNAL_TIMEOUT_SEC: float = 5.0


## One-shot awaitable that resolves when either the watched signal fires or
## the timeout elapses. A dedicated object (rather than lambdas) because
## GDScript lambda captures are value copies, so callbacks cannot share plain
## local state.
##
## The handler accepts a single optional argument, so the same helper can wait
## on plain signals (on_transition_finished, transition_ended) AND on
## AnimationMixer's animation_finished(anim_name: StringName). The original
## zero-parameter handler made that one emission fail ("Method expected 0
## argument(s), but called with 1"), which left fade_to_normal() waiting until
## its 5-second safety timeout healed it — never fix this by hand-connecting a
## differently-signatured variant; the handler must stay argument-tolerant.
class SignalWait:
	signal finished

	var timed_out: bool = false
	var _resolved: bool = false
	var _target: Object = null
	var _signal_name: StringName = &""
	var _filter_enabled: bool = false
	var _expected_argument: Variant = null

	## Resolves when the watched signal fires (whatever arguments it carries)
	## or the timeout elapses. Use watch_matching() when the signal carries a
	## first argument that must identify one specific firing.
	func watch(target: Object, signal_name: StringName, timeout_sec: float, tree: SceneTree) -> void:
		_start(target, signal_name, timeout_sec, tree, false, null)

	## Like watch(), but only a firing whose first argument equals
	## expected_argument resolves the wait — e.g.
	## watch_matching(player, &"animation_finished", &"fade_to_normal", ...).
	## Firings for anything else are ignored and the wait keeps listening, so
	## an unrelated animation finishing can never complete this wait.
	func watch_matching(target: Object, signal_name: StringName, expected_argument: Variant, timeout_sec: float, tree: SceneTree) -> void:
		_start(target, signal_name, timeout_sec, tree, true, expected_argument)

	func _start(target: Object, signal_name: StringName, timeout_sec: float, tree: SceneTree, filter_enabled: bool, expected_argument: Variant) -> void:
		_target = target
		_signal_name = signal_name
		_filter_enabled = filter_enabled
		_expected_argument = expected_argument

		# CONNECT_ONE_SHOT only while unfiltered: a filtered wait must survive
		# firings for other animations, so its connection is dropped explicitly
		# on resolve instead of being consumed by the first emission.
		var flags: int = CONNECT_ONE_SHOT if not filter_enabled else 0
		target.connect(signal_name, _on_target_fired, flags)
		# process_always = false: the safety timeout shares the tree's pause
		# clock. The timeout exists for a genuinely dropped signal in a
		# RUNNING tree; while the tree is paused (a deliberate user state in
		# which every fade and animation also freezes) it must not fire and
		# "heal" a transition that resuming would have completed normally.
		var timer: SceneTreeTimer = tree.create_timer(timeout_sec, false)
		timer.timeout.connect(_on_timeout, CONNECT_ONE_SHOT)

	## Resolves the wait at once, for a caller tearing down the very thing it
	## was waiting on (TransitionScreen forcing the cutscene overlay idle on a
	## reset). The awaiting coroutine resumes exactly as on a genuine firing
	## (timed_out stays false) and its own post-await guards decide what to do,
	## so nothing is left suspended and no 5 s timer lingers. A no-op once the
	## wait has already resolved.
	func cancel() -> void:
		if _resolved:
			return
		_resolved = true
		_disconnect_target()
		finished.emit()

	func _on_target_fired(argument: Variant = null) -> void:
		if _resolved:
			return
		if _filter_enabled and argument != _expected_argument:
			# A different animation/source fired — keep waiting for ours.
			return
		_resolved = true
		_disconnect_target()
		finished.emit()

	func _on_timeout() -> void:
		if _resolved:
			return
		_resolved = true
		timed_out = true
		_disconnect_target()
		finished.emit()

	## Drops the target connection once the wait resolves (no-op for the
	## unfiltered path, whose one-shot connection is already consumed).
	## Without this, a filtered wait resolved by its timeout would keep a
	## listener on the target signal for the object's remaining lifetime.
	func _disconnect_target() -> void:
		if _target != null and is_instance_valid(_target) and _target.is_connected(_signal_name, _on_target_fired):
			_target.disconnect(_signal_name, _on_target_fired)


## Validates a transition destination request: the zone must exist and be
## valid, and there must be either a resolvable marker node or a non-zero
## fallback position. Reports failures loudly and returns false without
## changing anything, so an invalid request always fails safely.
static func validate_destination(
	context_label: String,
	host: Node,
	zone: ZoneDefinition,
	marker_path: NodePath,
	fallback_position: Vector2
) -> bool:
	if zone == null or not zone.is_valid_definition():
		push_error("%s: destination_zone is not assigned or invalid." % context_label)
		return false
	if _get_destination_marker(host, marker_path) == null and fallback_position == Vector2.ZERO:
		push_error("%s: set destination_marker_path or fallback_destination_position." % context_label)
		return false
	return true


## Resolves the world position a transition should arrive at: the marker
## node when the path resolves, otherwise the configured fallback.
static func get_destination_position(host: Node, marker_path: NodePath, fallback_position: Vector2) -> Vector2:
	var marker: Marker2D = _get_destination_marker(host, marker_path)
	if marker != null:
		return marker.global_position
	return fallback_position


## Acquires the player's input lock for a transition and returns the lock
## owner key. Returns an empty key when the player cannot lock, matching the
## callers' previous has_method() guard.
static func acquire_player_lock(player: Node, lock_key: StringName) -> StringName:
	if player == null or not player.has_method("acquire_input_lock"):
		return &""
	var acquired: Variant = player.acquire_input_lock(lock_key)
	if acquired == null:
		return &""
	return StringName(acquired)


## Releases a lock previously acquired through acquire_player_lock(). An
## empty owner (never acquired) is a silent no-op, so callers can release
## unconditionally on their cleanup path.
static func release_player_lock(player: Node, lock_owner: StringName) -> void:
	if player == null or String(lock_owner).is_empty():
		return
	if player.has_method("release_input_lock"):
		player.release_input_lock(lock_owner)


## Moves the player to the destination and commits the new position + zone
## through GameState's existing atomic save. The player must be inside the
## scene tree.
static func teleport_player(player: Node, destination: Vector2, zone: ZoneDefinition, context_label: String) -> void:
	player.global_position = destination

	var game_state: Node = player.get_node_or_null("/root/GameState")
	if game_state == null:
		push_error("%s: GameState autoload is missing; the new location was not saved." % context_label)
		return
	game_state.set_player_location(destination, zone.zone_id)


## Applies the destination zone's camera limits and forces the camera to snap
## to them immediately (reset_smoothing + align), then waits one physics frame
## so the engine commits the snapped position before any fade-in starts.
## Without the snap, a smoothing camera visibly eases/drags into place right
## as the screen is revealed again.
static func apply_camera_limits_and_snap(player: Node, zone: ZoneDefinition, context_label: String) -> void:
	var camera: Camera2D = player.get_node_or_null("Camera2D") as Camera2D
	if camera == null:
		push_error("%s: Player Camera2D child was not found." % context_label)
		return

	ZoneRegistry.apply_definition_to_camera(camera, zone)
	camera.reset_smoothing()
	camera.align()
	await player.get_tree().physics_frame


## Timeout-guarded fade to black. When TransitionScreen is missing, reports
## loudly and continues — teleporting without a fade is safer than failing
## the whole transition; the same applies on timeout, to avoid a permanent
## soft-lock.
static func fade_to_black(host: Node, context_label: String, timeout_sec: float = DEFAULT_SIGNAL_TIMEOUT_SEC) -> void:
	var screen: Node = host.get_node_or_null("/root/TransitionScreen")
	if screen == null:
		push_error("%s: TransitionScreen autoload is missing; teleporting without fade." % context_label)
		return

	screen.fade_to_black()

	var wait := SignalWait.new()
	wait.watch(screen, &"on_transition_finished", timeout_sec, host.get_tree())
	await wait.finished

	if wait.timed_out:
		push_error("%s: timed out after %.1fs waiting for a TransitionScreen signal; continuing anyway to avoid a permanent soft-lock." % [context_label, timeout_sec])


## Fades the screen back in. A missing TransitionScreen is a silent no-op
## here (there is nothing to reveal). Unlike fade_to_black(), this awaits
## TransitionScreen's own coroutine directly rather than a signal, so it
## deliberately inherits that call's timing (and any risk of it hanging).
static func fade_to_normal(host: Node) -> void:
	var screen: Node = host.get_node_or_null("/root/TransitionScreen")
	if screen == null:
		return
	await screen.fade_to_normal()


## Marker lookup shared by validation and position resolution.
static func _get_destination_marker(host: Node, marker_path: NodePath) -> Marker2D:
	if marker_path.is_empty():
		return null
	return host.get_node_or_null(marker_path) as Marker2D