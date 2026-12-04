# transition_screen.gd (Autoload)
extends CanvasLayer

signal on_transition_finished   # emitted when fade-to-black completes
## Emitted the moment a transition begins (fade_to_black starts). Listeners
## that must not be visible during the fade (e.g. the objective HUD) hide
## on this signal.
signal transition_started
## Emitted when a transition fully completes (fade_to_normal finished and
## the screen is revealed). Listeners hidden for the transition restore now.
signal transition_ended
## Emitted whenever the CUTSCENE overlay reaches the idle (fully clear) state:
## a completed reveal, or a cutscene_reset(). Deliberately separate from the
## gameplay transition signals above — a cutscene pair never emits those.
## cutscene_wait_settled() awaits this.
signal cutscene_settled

## While a transition is in flight the pause menu must not open on top of
## the fade (see PauseMenu.PAUSE_BLOCKING_GROUP). Membership is kept in
## sync with the transition state below.
const PAUSE_BLOCKING_GROUP: StringName = &"pause_blocker"

## Animation names of the cutscene illustration transition (see the
## cutscene block at the bottom of this file).
const CUTSCENE_COVER_ANIMATION: StringName = &"cutscene_cover"
const CUTSCENE_REVEAL_ANIMATION: StringName = &"cutscene_reveal"

@onready var color_rect: ColorRect = $ColorRect
@onready var cutscene_dissolve: ColorRect = $CutsceneDissolve
@onready var animation_player: AnimationPlayer = $AnimationPlayer

var _transitioning: bool = false

## Cutscene illustration transition phase. Deliberately independent from
## _transitioning above: the two transition types must never interfere.
enum CutscenePhase { IDLE, COVERING, COVERED, REVEALING }
var _cutscene_phase: CutscenePhase = CutscenePhase.IDLE

# -----------------------------------------------------------------------------
# Single-presentation ownership (Stage C)
#
# Only ONE presentation may drive the cutscene overlay at a time. The owner
# acquires the system before its run starts and releases it when the run ends,
# stops, or is destroyed. While a cover/reveal pair started by that owner is
# still in flight the release is HELD until the pair settles: dropping the
# owner early would make the pair's completing reveal illegal and could strand
# the ink over the screen (a permanent overlay). cutscene_cover() and
# cutscene_reveal() refuse any caller that is not the owner, so a second
# presentation can never manipulate — or silently skip — another's overlay.
# -----------------------------------------------------------------------------
var _cutscene_owner: Object = null
var _cutscene_release_pending: bool = false
## Bumped when a cover starts and on every reset. A cover/reveal coroutine
## re-checks it after its animation wait; when a reset superseded it, it exits
## WITHOUT writing the phase, so an interrupted pair can never leave stale
## state or a permanent lock behind.
var _cutscene_pair_id: int = 0
## The wait currently gating the active pair, so a reset can resolve it
## immediately instead of leaving a stale 5 s wait (and a suspended coroutine)
## behind after teardown.
var _cutscene_wait: TransitionExecutor.SignalWait = null

func _ready():
	color_rect.visible = false
	animation_player.animation_finished.connect(_on_animation_finished)

func _on_animation_finished(anim_name: String):
	if anim_name == "fade_to_black":
		on_transition_finished.emit()   # signal that screen is black
	# Do NOT play fade_to_normal automatically – we do that manually later.

## True while a fade transition is in flight (from fade_to_black until
## fade_to_normal completes). Callers can guard re-entrancy with this.
func is_transitioning() -> bool:
	return _transitioning

# Call this to start fading to black
func fade_to_black():
	if _cutscene_phase != CutscenePhase.IDLE:
		push_error("TransitionScreen: fade_to_black() refused while the cutscene illustration transition is in flight.")
		return
	_transitioning = true
	add_to_group(PAUSE_BLOCKING_GROUP)
	transition_started.emit()
	color_rect.visible = true
	animation_player.play("fade_to_black")

# Call this after changing the scene to reveal the new scene
func fade_to_normal():
	if _cutscene_phase != CutscenePhase.IDLE:
		push_error("TransitionScreen: fade_to_normal() refused while the cutscene illustration transition is in flight.")
		return
	animation_player.play("fade_to_normal")

	# Bounded wait with self-heal (XSY-4): if the fade-in animation is ever
	# interrupted before finishing, animation_finished never fires. The
	# timeout below still hides the overlay, clears the transitioning state,
	# drops the pause blocker and emits transition_ended, so no caller can be
	# left suspended and the screen can never stay permanently black.
	# The wait matches on the animation name: it resolves on THIS animation's
	# own animation_finished emission (animation_finished carries the anim_name
	# StringName), and a different animation finishing — or a stale emission —
	# can never complete it early. SignalWait's handler accepts the signal's
	# argument; a zero-argument callback here was the fade-in stall bug.
	var wait := TransitionExecutor.SignalWait.new()
	wait.watch_matching(
		animation_player,
		&"animation_finished",
		&"fade_to_normal",
		TransitionExecutor.DEFAULT_SIGNAL_TIMEOUT_SEC,
		get_tree()
	)
	await wait.finished

	if wait.timed_out:
		push_error(
			"TransitionScreen: fade-in did not finish within %.1fs; forcing the screen back to normal." % TransitionExecutor.DEFAULT_SIGNAL_TIMEOUT_SEC
		)

	color_rect.visible = false
	_transitioning = false
	remove_from_group(PAUSE_BLOCKING_GROUP)
	transition_ended.emit()


# =============================================================================
# Cutscene illustration transition (a separate transition type)
#
# A soft ink/paper dissolve used BETWEEN illustrations inside a cutscene
# (and for a final move into darkness). It lives in this AutoLoad because
# this is the project's transition home, but it is deliberately separate
# from the gameplay fade: its own overlay (CutsceneDissolve), its own
# animations, its own phase state, and none of the gameplay transition
# signals. A cover/reveal pair can never overlap a gameplay fade: each side
# refuses to start while the other is in flight.
#
# Single-presentation ownership: a caller acquires_cutscene(self) before its
# first pair and release_cutscene(self) when done. cover/reveal refuse any
# caller that is not the live owner, so two presentations can never fight over
# the overlay. While the owner's pair is still in flight its release is held
# until the pair settles (see release_cutscene / _go_cutscene_idle).
#
# Usage (always as a pair, cover first):
#     if screen.acquire_cutscene(self):
#         await screen.cutscene_cover(self)    # screen fully covered
#         ...swap the illustration while it is hidden...
#         await screen.cutscene_reveal(self)   # screen revealed again
#         screen.release_cutscene(self)
# =============================================================================

## True while a cutscene cover/reveal pair is in flight.
func is_cutscene_transitioning() -> bool:
	return _cutscene_phase != CutscenePhase.IDLE


## True while the overlay is fully covered and waiting for its reveal (the
## COVERED phase). A caller that drove a cover uses this to decide whether the
## pair it started still exists before revealing: a reset (teardown of a
## superseded run) leaves the overlay idle, and a later run may already be
## revealing — in both cases an abandoned coroutine must not reveal again.
func is_cutscene_covered() -> bool:
	return _cutscene_phase == CutscenePhase.COVERED


## Awaitable: resolves once the cutscene overlay is idle (fully clear). If it
## is already idle this returns immediately, so a caller can await it
## unconditionally after adopting an in-flight pair.
func cutscene_wait_settled() -> void:
	if _cutscene_phase == CutscenePhase.IDLE:
		return
	await cutscene_settled


## Acquires the single-presentation ownership of the cutscene system. Returns
## true when the system is free (or already held by the same caller — a
## restarted presentation pointing at its own in-flight pair) and false when a
## different live owner holds it. A stale reference to a freed owner reads as
## free, so a leaked owner can never lock the system permanently.
func acquire_cutscene(owner_ref: Object) -> bool:
	if owner_ref == null:
		push_error("TransitionScreen: acquire_cutscene() needs a non-null owner.")
		return false
	if (
		_cutscene_owner != null
		and is_instance_valid(_cutscene_owner)
		and _cutscene_owner != owner_ref
	):
		return false
	_cutscene_owner = owner_ref
	_cutscene_release_pending = false
	return true


## Releases the ownership. While a pair started by this owner is still in
## flight the release is deferred until the pair settles (see
## _go_cutscene_idle): dropping the owner early would make the pair's own
## reveal illegal and could strand the ink over the screen.
func release_cutscene(owner_ref: Object) -> void:
	if _cutscene_owner != owner_ref:
		return
	if _cutscene_phase != CutscenePhase.IDLE:
		_cutscene_release_pending = true
		return
	_cutscene_owner = null
	_cutscene_release_pending = false


## The live owner of the cutscene system, or null when unowned (or the owner
## was freed).
func cutscene_owner() -> Object:
	if _cutscene_owner != null and is_instance_valid(_cutscene_owner):
		return _cutscene_owner
	return null


## Fades the cutscene overlay to full ink coverage. Await to hold the covered
## state, then call cutscene_reveal(). Refuses to start while any transition
## (of either type) is already in flight — the pair is sequential by design —
## and refuses a caller that does not own the cutscene system.
func cutscene_cover(owner_ref: Object) -> void:
	if _cutscene_phase != CutscenePhase.IDLE:
		push_error("TransitionScreen: cutscene_cover() called while a cutscene transition is already in flight; ignored.")
		return
	if _transitioning:
		push_error("TransitionScreen: cutscene_cover() refused while a gameplay transition is in flight.")
		return
	if not _is_cutscene_owner(owner_ref):
		push_error("TransitionScreen: cutscene_cover() refused for a caller that does not own the cutscene system.")
		return

	_cutscene_pair_id += 1
	var pair_id: int = _cutscene_pair_id
	_cutscene_phase = CutscenePhase.COVERING
	cutscene_dissolve.visible = true
	animation_player.play(CUTSCENE_COVER_ANIMATION)

	var wait := _start_cutscene_wait(CUTSCENE_COVER_ANIMATION)
	await wait.finished
	_clear_cutscene_wait(wait)

	# A reset (teardown) superseded this pair: leave the idle state it set and
	# do NOT write COVERED, so a freed owner can never re-lock the overlay.
	if pair_id != _cutscene_pair_id:
		return

	if wait.timed_out:
		push_error(
			"TransitionScreen: the cutscene cover did not finish within %.1fs; forcing full coverage." % TransitionExecutor.DEFAULT_SIGNAL_TIMEOUT_SEC
		)
		_set_cutscene_progress(1.0)

	_cutscene_phase = CutscenePhase.COVERED


## Recedes the ink coverage, revealing whatever is behind it. Always ends with
## the overlay hidden and its progress reset, so a stale overlay can never stay
## on screen. Only valid directly after cutscene_cover(), for the same owner.
func cutscene_reveal(owner_ref: Object) -> void:
	if _cutscene_phase != CutscenePhase.COVERED:
		push_error("TransitionScreen: cutscene_reveal() called without a completed cover; ignored.")
		return
	if not _is_cutscene_owner(owner_ref):
		push_error("TransitionScreen: cutscene_reveal() refused for a caller that does not own the cutscene system.")
		return

	var pair_id: int = _cutscene_pair_id
	_cutscene_phase = CutscenePhase.REVEALING
	animation_player.play(CUTSCENE_REVEAL_ANIMATION)

	var wait := _start_cutscene_wait(CUTSCENE_REVEAL_ANIMATION)
	await wait.finished
	_clear_cutscene_wait(wait)

	if pair_id != _cutscene_pair_id:
		return

	if wait.timed_out:
		push_error(
			"TransitionScreen: the cutscene reveal did not finish within %.1fs; forcing the overlay clear." % TransitionExecutor.DEFAULT_SIGNAL_TIMEOUT_SEC
		)

	_go_cutscene_idle()


## Recovery for a teardown between cover and reveal: force the cutscene overlay
## back to clear at once, cancelling the in-flight pair's wait so its coroutine
## resumes and exits rather than lingering. Safe to call at any time. When an
## owner is given and does not match the live owner it is refused, so a stale
## presentation can never reset another's overlay.
func cutscene_reset(owner_ref: Object = null) -> void:
	if owner_ref != null and not _is_cutscene_owner(owner_ref):
		push_error("TransitionScreen: cutscene_reset() refused for a caller that does not own the cutscene system.")
		return
	_cutscene_pair_id += 1
	if _cutscene_phase != CutscenePhase.IDLE:
		# No gameplay fade can be in flight here (the two transition types are
		# mutually exclusive), so stopping the shared AnimationPlayer cancels
		# only this cutscene animation.
		animation_player.stop()
	if _cutscene_wait != null:
		var wait: TransitionExecutor.SignalWait = _cutscene_wait
		_cutscene_wait = null
		wait.cancel()
	_go_cutscene_idle()


## Returns the overlay to the idle state, releases a deferred owner and
## notifies cutscene_wait_settled() waiters. The single place the idle state is
## entered, so the owner release and the settled signal can never fall out of
## sync.
func _go_cutscene_idle() -> void:
	_cutscene_phase = CutscenePhase.IDLE
	if cutscene_dissolve != null:
		cutscene_dissolve.visible = false
	_set_cutscene_progress(0.0)
	if _cutscene_release_pending:
		_cutscene_owner = null
		_cutscene_release_pending = false
	cutscene_settled.emit()


## Arms the matching wait for one cutscene animation and records it, so a reset
## can resolve it early instead of leaving a stale wait behind.
func _start_cutscene_wait(animation: StringName) -> TransitionExecutor.SignalWait:
	var wait := TransitionExecutor.SignalWait.new()
	wait.watch_matching(
		animation_player,
		&"animation_finished",
		animation,
		TransitionExecutor.DEFAULT_SIGNAL_TIMEOUT_SEC,
		get_tree()
	)
	_cutscene_wait = wait
	return wait


func _clear_cutscene_wait(wait: TransitionExecutor.SignalWait) -> void:
	if _cutscene_wait == wait:
		_cutscene_wait = null


func _is_cutscene_owner(owner_ref: Object) -> bool:
	return (
		owner_ref != null
		and _cutscene_owner != null
		and is_instance_valid(_cutscene_owner)
		and _cutscene_owner == owner_ref
	)


func _set_cutscene_progress(value: float) -> void:
	if cutscene_dissolve == null:
		return
	var material: ShaderMaterial = cutscene_dissolve.material as ShaderMaterial
	if material != null:
		material.set_shader_parameter(&"progress", value)
