extends Node2D

## PhoneEvent — THE VEIL opening telephone event.
##
## Lifecycle (the answered milestone is persisted by GameState):
##     WAITING ──(RingDelay timeout, ~8 s after scene entry)──▶ RINGING
##     RINGING ──(deliberate Interact press in the interaction area)──▶ CHOICE_OPEN
##     CHOICE_OPEN ──(No)──▶ RINGING       (re-arms after exit + re-enter + a new press)
##     CHOICE_OPEN ──(Yes)──▶ IN_CALL ──(dialogue ends)──▶ COMPLETED
##
## Interaction arming:
##     Player proximity, the floating "press E" prompt and the Interact press
##     itself are owned by the shared InteractionStarter / InteractionIndicator
##     system through the InteractingComponents child (the same shared
##     InteractingComponents.tscn every Door instances). This script only
##     decides WHEN the phone is eligible: the starter stays locked in every
##     state except RINGING, so entering the interaction area merely reveals
##     the prompt — the interaction begins solely on a deliberate Interact
##     press (see _on_interacted).
##
## The node replaces the old placeholder TV trigger (TriggerZone.gd). The
## original interaction centre (≈ (491, 342) in world space) is preserved:
## it is where the audio emitter lives and where the InteractingComponents
## child is anchored. The root is a plain Node2D — the Area2D collision shape
## it used to carry was removed as redundant once the shared interaction
## component owned player detection (its only consumers were the old body
## handlers). The interaction reach lives on InteractingComponents:
## interact_range_world_radius = 19.924873, the exact original authored reach
## (circle radius 14.814032 × 1.345 collision-shape scale).
##
## Spatial audio:
##   - A single AudioStreamPlayer2D (PhoneRing) at the phone's physical point.
##   - Euclidean 2D distance attenuation is driven by this script: full loudness
##     next to the phone, about 10% amplitude near the living-room RightWall.
##   - Wall occlusion is checked only in the exterior zone, after the player
##     exits through a door. A physics ray against RoomBounds is throttled to
##     ~10 checks/s; a dedicated PhoneRing bus adds the muffled low-pass and gain
##     reduction without filtering any shared audio bus.
##
## PERSISTENCE:
##   GameState stores two dedicated facts in StoryData:
##     - intro_phone_call_done (save v9): committed when the player selects
##       Yes. It stops the opening phone event from restarting after a
##       save/load or scene reload.
##     - intro_phone_call_finished (save v12): committed only when the WHOLE
##       conversation has finished normally (from _on_call_finished). This is
##       the required "conversation completion condition" for the door-knock
##       countdown — answered alone is never enough. The runtime
##       `intro_call_finished` signal is its live counterpart, fired exactly
##       once at the same moment, and is what Home's door-knock mission
##       (DoorKnockEvent) listens for.

# ============================================================================
# SIGNALS
# ============================================================================

## Emitted exactly once per successful phone conversation — after the full
## opening call dialogue finishes and its UI closes normally. It does NOT fire
## when the phone starts ringing, when the player chooses Yes, when the
## ringtone stops, or when the first line begins. Home's DoorKnockEvent
## listens for this to schedule the knock countdown; the same completion is
## persisted (intro_phone_call_finished, save v12) so later sessions
## reconstruct from saved data instead of replaying anything.
signal intro_call_finished

# ============================================================================
# STATE
# ============================================================================

enum PhoneState { WAITING, RINGING, CHOICE_OPEN, IN_CALL, COMPLETED }

# ============================================================================
# TUNING
# ============================================================================

@export_category("Ring Timing")

## Delay (seconds) after the scene loads before the phone starts ringing.
@export var ring_start_delay_sec: float = 8.0

@export_category("Ring Loudness")

## Volume (dB) at full nearby loudness — the "100%" reference level.
@export var ring_volume_db: float = -3.0

## Distance (px) within which the ring plays at full nearby loudness.
@export var near_distance: float = 25.0

## Distance (px) from the phone to the RightWall approach point (~289 px).
## The ring reaches far_volume_linear at this distance.
@export var far_distance: float = 290.0

## Linear amplitude (0.0–1.0) reached at far_distance — about 10% near the
## room's RightWall. Applied via a proper dB conversion, not as a dB value.
@export_range(0.05, 1.0, 0.05) var far_volume_linear: float = 0.1

## Distance (px) at which the ring fades to silence. Long enough for the
## distant exterior spawn to still hear a very faint, wall-muffled ringtone.
@export var cutoff_distance: float = 5000.0

@export_category("Wall Occlusion")

## Physics layers that block sound. Layer 1 = "world" (RoomBounds walls).
@export_flags_2d_physics var occlusion_collision_mask: int = 1

## Extra gain reduction (dB) while a wall separates listener and phone.
@export_range(-24.0, 0.0, 1.0) var occlusion_gain_db: float = -6.0

## Low-pass cutoff (Hz) while obstructed — the muffled "other room" sound.
@export_range(200.0, 8000.0, 50.0) var occluded_cutoff_hz: float = 800.0

## Low-pass cutoff (Hz) while clear (effectively no filtering).
@export_range(2000.0, 20000.0, 100.0) var clear_cutoff_hz: float = 16000.0

## Exponential smoothing rate (1/s) for filter/gain transitions. ~6 gives
## roughly a 0.4 s door-crossing transition with no popping.
@export_range(1.0, 20.0, 0.5) var acoustic_transition_speed: float = 6.0

## Seconds between obstruction raycasts (cheap; no per-frame queries).
@export_range(0.05, 0.5, 0.05) var occlusion_check_interval_sec: float = 0.1

@export_category("Camera")

## Zoom-in multiplier applied to the camera's CURRENT zoom while the
## interaction and call are active.
@export_range(1.1, 2.0, 0.05) var camera_zoom_factor: float = 1.35

## Duration (s) of the zoom in/out tweens.
@export_range(0.15, 1.0, 0.05) var camera_transition_duration: float = 0.45

@export_category("Interaction")

## Speakerless question shown by the existing InteractionChoiceUI.
@export var choice_question: String = "Would you like to answer?"
@export var choice_yes: String = "Yes"
@export var choice_no: String = "No"

# ============================================================================
# CONSTANTS
# ============================================================================

## The anonymous caller's speaker label — exact, per narrative direction.
const CALLER_LABEL := "???"

## Fallback protagonist label if GameState.player_name is empty.
## Narrative canon protagonist: Alex Brumby.
const PROTAGONIST_FALLBACK_NAME := "Alex"

## Dedicated audio bus for the ringtone (created at runtime, never a file
## change): PhoneRing -> SFX -> Master, so the SFX volume slider still applies
## and no shared bus carries the phone's low-pass filter.
const PHONE_BUS_NAME := "PhoneRing"
const SFX_BUS_NAME := "SFX"
const EXTERIOR_ZONE_ID := "environment_b"

const INTERACTION_CHOICE_UI_SCENE: PackedScene = preload(
	"res://scenes/ui/interaction/InteractionChoiceUI.tscn"
)

# ============================================================================
# NODES
# ============================================================================

@onready var ring_player: AudioStreamPlayer2D = $PhoneRing
@onready var ring_delay: Timer = $RingDelay

## Shared interactable component (InteractionStarter + its InteractRange
## Area2D, and the shared InteractionIndicator it instances): owns player
## proximity detection, the floating prompt and the Interact press handling.
@onready var interacting_components: InteractionStarter = $InteractingComponents

## The starter's InteractRange, cached after wiring. Used by the "No" re-arm
## to verify the player's actual overlap when a decline resolves.
var _interact_range: Area2D = null

# ============================================================================
# EVENT STATE (local presentation state; answer milestone is persisted in GameState)
# ============================================================================

var _state: PhoneState = PhoneState.WAITING

## True between a declined interaction ("No" or an unexpected close) and the
## player physically leaving the interaction area: the starter stays locked
## for the whole window, so the ringing phone re-arms only on exit + re-enter
## plus a fresh deliberate Interact press.
var _awaiting_player_exit_to_rearm: bool = false

# ============================================================================
# CAMERA STATE
# ============================================================================

var _camera: Camera2D = null
var _original_camera_zoom: Vector2 = Vector2.ZERO
var _zoom_saved: bool = false
var _camera_tween: Tween = null

# ============================================================================
# CHOICE UI STATE
# ============================================================================

var _choice_canvas_layer: CanvasLayer = null
var _choice_ui: InteractionChoiceUI = null

# ============================================================================
# CALL STATE
# ============================================================================

## Second InteractionChoiceUI instance that plays the conversation itself.
var _call_ui: InteractionChoiceUI = null

# ============================================================================
# AUDIO STATE
# ============================================================================

var _phone_bus_idx: int = -1
var _low_pass: AudioEffectLowPassFilter = null
var _occluded: bool = false
var _occlusion_timer: float = 0.0
var _current_cutoff_hz: float = 16000.0
var _current_occlusion_db: float = 0.0

# ============================================================================
# LIFECYCLE
# ============================================================================

func _ready() -> void:
	if OS.is_debug_build():
		add_to_group("debug_skippable_event")
	_ensure_phone_bus()
	_configure_ring_player()
	_wire_interaction_components()

	# The interaction starts LOCKED in every non-ringing state: while WAITING
	# the prompt must not exist yet, and a persisted COMPLETED milestone keeps
	# the phone permanently unavailable in this playthrough.
	_lock_interaction()

	# GameState is an autoload and loads its save in _ready before the active
	# scene enters the tree, so this startup decision sees the loaded milestone.
	if GameState.has_answered_intro_phone_call():
		_state = PhoneState.COMPLETED
		if ring_delay != null:
			ring_delay.stop()
		if ring_player != null:
			ring_player.stop()
	else:
		_configure_ring_delay()

func _exit_tree() -> void:
	# The camera may still be tweening a zoom this controller started; tweens
	# created via create_tween() die with the node, but the camera itself is
	# freed together with the scene anyway (it is a child of the player).
	_kill_camera_tween()

func _physics_process(delta: float) -> void:
	if _state == PhoneState.WAITING or _state == PhoneState.COMPLETED:
		return

	if not ring_player.playing:
		return

	var player := _find_player()
	if player == null:
		return

	var emitter_position: Vector2 = ring_player.global_position
	var listener_position: Vector2 = player.global_position
	var distance := emitter_position.distance_to(listener_position)

	# Interior walls do not occlude a phone inside its own room. Enable the
	# wall filter only after the exterior door changes the persisted zone.
	if GameState.current_zone_id == EXTERIOR_ZONE_ID:
		_occlusion_timer -= delta
		if _occlusion_timer <= 0.0:
			_occlusion_timer = occlusion_check_interval_sec
			_occluded = _is_occluded(emitter_position, player)
	else:
		_occluded = false
		_occlusion_timer = 0.0

	# Smooth acoustic transitions — no instant switches, no popping.
	var target_cutoff: float = (
		occluded_cutoff_hz if _occluded else clear_cutoff_hz
	)
	var target_occlusion_db: float = occlusion_gain_db if _occluded else 0.0

	var smoothing: float = 1.0 - exp(-acoustic_transition_speed * delta)
	_current_cutoff_hz = lerpf(_current_cutoff_hz, target_cutoff, smoothing)
	_current_occlusion_db = lerpf(
		_current_occlusion_db, target_occlusion_db, smoothing
	)

	if _low_pass != null:
		_low_pass.cutoff_hz = _current_cutoff_hz

	var linear_gain: float = _distance_gain(distance)
	ring_player.volume_db = (
		ring_volume_db
		+ linear_to_db(maxf(linear_gain, 0.0001))
		+ _current_occlusion_db
	)

# ============================================================================
# AUDIO SETUP
# ============================================================================

## Creates (once per session) the dedicated PhoneRing bus with a low-pass
## effect, routed through SFX so the existing SFX volume setting applies.
func _ensure_phone_bus() -> void:
	var bus_index: int = AudioServer.get_bus_index(PHONE_BUS_NAME)

	if bus_index == -1:
		AudioServer.add_bus()
		bus_index = AudioServer.bus_count - 1
		AudioServer.set_bus_name(bus_index, PHONE_BUS_NAME)
		AudioServer.set_bus_send(bus_index, SFX_BUS_NAME)

	_phone_bus_idx = bus_index

	if AudioServer.get_bus_effect_count(bus_index) == 0:
		var filter := AudioEffectLowPassFilter.new()
		filter.cutoff_hz = clear_cutoff_hz
		AudioServer.add_bus_effect(bus_index, filter)

	_low_pass = AudioServer.get_bus_effect(bus_index, 0) as AudioEffectLowPassFilter
	_current_cutoff_hz = clear_cutoff_hz

func _configure_ring_player() -> void:
	if ring_player == null:
		push_error("PhoneEvent: PhoneRing (AudioStreamPlayer2D) child is missing.")
		return

	# The sound resource is centrally registered by AudioManager; this event
	# keeps ownership of timing, spatial playback, and interaction progression.
	if not is_instance_valid(AudioManager):
		push_error("PhoneEvent: AudioManager is unavailable; phone ring cannot be configured.")
		return
	var stream: AudioStream = AudioManager.get_old_phone_ring_stream()
	if stream == null:
		push_error("PhoneEvent: AudioManager has no registered old phone ring stream.")
		return
	ring_player.stream = stream

	# Loop the supplied ringtone recording (which contains its own natural
	# pause between rings) until answered. The imported OGG has loop=false,
	# so this is set at runtime — this stream is dedicated to the phone event.
	if "loop" in stream:
		stream.set("loop", true)

	# Distance attenuation is driven by this script (see _distance_gain) so
	# the loudness curve is an exact, tunable design target; the node's own
	# built-in distance attenuation is therefore disabled.
	ring_player.attenuation = 0.0
	ring_player.bus = PHONE_BUS_NAME
	ring_player.volume_db = ring_volume_db

func _configure_ring_delay() -> void:
	if ring_delay == null:
		push_error("PhoneEvent: RingDelay (Timer) child is missing.")
		return

	ring_delay.one_shot = true
	ring_delay.wait_time = maxf(ring_start_delay_sec, 0.0)

	if not ring_delay.timeout.is_connected(_on_ring_delay_timeout):
		ring_delay.timeout.connect(_on_ring_delay_timeout)

	# One non-blocking one-shot timer — no polling, no second playback
	# instance can ever be created by it.
	ring_delay.start()

# ============================================================================
# RINGING
# ============================================================================

func _on_ring_delay_timeout() -> void:
	if _state != PhoneState.WAITING:
		return

	_state = PhoneState.RINGING

	# Make the interaction eligible from this moment: if the player is already
	# inside the interaction area, the shared prompt appears immediately (the
	# starter re-syncs against the current overlap when it is unlocked);
	# otherwise it appears on the next entry. Either way, NOTHING starts
	# automatically — the interaction begins only on a deliberate Interact
	# press (see _on_interacted).
	_unlock_interaction()

	if ring_player == null or ring_player.stream == null:
		push_error("PhoneEvent: ring stream missing; the phone cannot ring.")
		return

	ring_player.play()

# ============================================================================
# INTERACTION STARTER (shared "press E" prompt + Interact input)
# ============================================================================

## Wires the shared InteractionStarter child. The starter owns player
## proximity detection, the floating prompt and the Interact press handling;
## this script only gates its availability (_lock_interaction /
## _unlock_interaction) and reacts to a confirmed press.
func _wire_interaction_components() -> void:
	if interacting_components == null:
		push_error(
			"PhoneEvent: InteractingComponents (InteractionStarter) child is missing; the phone can ring but can never be answered."
		)
		return

	if not interacting_components.interacted.is_connected(_on_interacted):
		interacting_components.interacted.connect(_on_interacted)

	# The starter's InteractRange is the interaction-proximity source of
	# truth for this phone (the phone root carries no collision shape of its
	# own). Its body_exited is observed for the "No" re-arm.
	_interact_range = interacting_components.interact_range
	if _interact_range != null and not _interact_range.body_exited.is_connected(
		_on_interact_range_body_exited
	):
		_interact_range.body_exited.connect(_on_interact_range_body_exited)

## The player pressed Interact while inside the interaction area — the
## starter only emits this for a deliberate Interact press. The phone answers
## ONLY while ringing; _begin_interaction() ignores any other emission.
func _on_interacted() -> void:
	_begin_interaction()

## The player left the interaction area. When an interaction was declined,
## this is what re-arms the phone: the ring continues, the prompt appears
## again on the next entry, and a fresh deliberate Interact press is needed.
func _on_interact_range_body_exited(body: Node2D) -> void:
	if not body.is_in_group("player"):
		return

	if _awaiting_player_exit_to_rearm:
		_awaiting_player_exit_to_rearm = false
		_unlock_interaction()

## Re-arm bookkeeping after a declined interaction. The phone must not re-arm
## while the player stays put — walking out and back in is required. If the
## player is unexpectedly already outside when the decline resolves (no exit
## event will ever arrive for them), re-arm immediately instead of waiting
## for an exit that cannot happen.
func _await_player_exit_to_rearm() -> void:
	if not _is_player_overlapping():
		_unlock_interaction()
		return

	_awaiting_player_exit_to_rearm = true

## True while the player currently overlaps the starter's interaction area.
func _is_player_overlapping() -> bool:
	if _interact_range == null:
		return false

	for body: Node2D in _interact_range.get_overlapping_bodies():
		if body.is_in_group("player"):
			return true

	return false

## Hides the prompt and makes the interaction ineligible: the starter stops
## showing the indicator and ignores Interact presses until unlocked again.
func _lock_interaction() -> void:
	if interacting_components != null:
		interacting_components.set_interaction_locked(true)

## Makes the interaction eligible again. The starter re-syncs against the
## player's actual overlap: if the player is already inside the area the
## prompt appears immediately, but nothing starts without an Interact press.
func _unlock_interaction() -> void:
	if interacting_components != null:
		interacting_components.set_interaction_locked(false)

# ============================================================================
# INTERACTION (CHOICE OPEN)
# ============================================================================

func _begin_interaction() -> void:
	# Called only from _on_interacted() — i.e. only after a deliberate Interact
	# press inside the interaction area. The state check turns any stray
	# emission in another state into a no-op and, together with the guard
	# below, prevents a second interaction from ever stacking on one running.
	if _state != PhoneState.RINGING:
		return

	# Never open a second interaction on top of one already running (this
	# also covers the conversation UI, which lives in _call_ui).
	if is_instance_valid(_choice_ui) or is_instance_valid(_call_ui):
		return

	var player := _find_player()
	if player == null:
		push_error("PhoneEvent: could not find the player; phone interaction skipped.")
		return

	# The interaction is starting: hide the prompt and refuse further Interact
	# presses until it is deliberately re-armed (see the "No" path), and clear
	# any pending re-arm wait — a fresh interaction supersedes it.
	_awaiting_player_exit_to_rearm = false
	_lock_interaction()

	_state = PhoneState.CHOICE_OPEN

	_zoom_camera_in()

	# Same CanvasLayer pattern Door.gd uses for its interaction UIs.
	_choice_canvas_layer = CanvasLayer.new()
	_choice_canvas_layer.name = "PhoneChoiceCanvasLayer"

	var current_scene := get_tree().current_scene
	if current_scene == null:
		_choice_canvas_layer = null
		_state = PhoneState.RINGING
		_restore_camera()
		return

	current_scene.add_child(_choice_canvas_layer)

	_choice_ui = INTERACTION_CHOICE_UI_SCENE.instantiate()
	_choice_canvas_layer.add_child(_choice_ui)

	_choice_ui.choice_selected.connect(_on_choice_selected)
	_choice_ui.dialogue_finished.connect(_on_choice_finished)

	# Speakerless line (empty speaker hides the speaker box), then the
	# Yes/No choices. The UI locks the player's input while open.
	var lines: Array = [
		{"speaker": "", "text": choice_question}
	]
	var options: Array[String] = [choice_yes, choice_no]

	_choice_ui.start_dialogue(lines, player, options)

func _on_choice_selected(choice_index: int, _choice_text: String) -> void:
	# Index 0 is the confirm action (Yes), mirroring Door.gd's convention.
	if choice_index == 0:
		_answer_call()
	# Index 1 (No): nothing to do here — the UI closes itself and
	# _on_choice_finished() restores the camera and keeps ringing.

func _on_choice_finished() -> void:
	_cleanup_choice_ui()

	match _state:
		PhoneState.CHOICE_OPEN:
			# "No" (or an unexpected close): keep ringing. The interaction
			# stays locked until the player physically leaves the area, so a
			# new attempt requires walking out and back in AND a fresh
			# deliberate Interact press (_on_interact_range_body_exited).
			_state = PhoneState.RINGING
			_await_player_exit_to_rearm()
			_restore_camera()

		PhoneState.IN_CALL:
			# The choice UI has finished closing — start the call.
			_run_call()

		_:
			pass

func _cleanup_choice_ui() -> void:
	if is_instance_valid(_choice_canvas_layer):
		_choice_canvas_layer.queue_free()

	_choice_canvas_layer = null
	_choice_ui = null

# ============================================================================
# ANSWERING / CALL
# ============================================================================

func _answer_call() -> void:
	if _state != PhoneState.CHOICE_OPEN:
		return

	_state = PhoneState.IN_CALL

	# The ringtone stops the moment the call is answered and never returns.
	ring_player.stop()

	# Answering is the persistent milestone; the save is synchronous. A failed
	# write is reported by GameState and leaves its dirty state available to retry.
	# The call UI continues regardless of the disk-write result.
	GameState.mark_intro_phone_call_done()

	# Player input stays locked without a gap: the choice UI holds its lock
	# until it finishes closing, and _run_call() — triggered by that very
	# close — opens the conversation UI, which locks the player again from
	# the same call stack (InteractionChoiceUI._lock_player).

func _run_call() -> void:
	var player := _find_player()
	if player == null:
		push_error(
			"PhoneEvent: could not find the player; completing the phone event to avoid a soft-lock."
		)
		_complete_call()
		return

	var lines := _build_call_lines()

	# The conversation is the same existing interaction UI the rest of the
	# game relies on — a second InteractionChoiceUI instance with speaker
	# labels ("???" / the protagonist) but no choice options, so it plays
	# as a pure typewriter conversation.
	_choice_canvas_layer = CanvasLayer.new()
	_choice_canvas_layer.name = "PhoneCallCanvasLayer"

	var current_scene := get_tree().current_scene
	if current_scene == null:
		_choice_canvas_layer = null
		_complete_call()
		return

	current_scene.add_child(_choice_canvas_layer)

	_call_ui = INTERACTION_CHOICE_UI_SCENE.instantiate()
	_choice_canvas_layer.add_child(_call_ui)

	# One-shot against THIS instance's signal: the UI emits dialogue_finished
	# exactly once, from _finish_close(), right before freeing itself.
	_call_ui.dialogue_finished.connect(_on_call_finished, CONNECT_ONE_SHOT)

	# No choices — this call uses the cinematic letterbox subtitle presentation.
	var no_choices: Array[String] = []
	_call_ui.start_dialogue(
		lines,
		player,
		no_choices,
		InteractionChoiceUI.DialoguePresentationMode.CINEMATIC_LETTERBOX
	)

func debug_skip_active_dialogue() -> bool:
	if not OS.is_debug_build() or _state != PhoneState.IN_CALL or not is_instance_valid(_call_ui):
		return false
	_call_ui.close_dialogue()
	return true


func _on_call_finished() -> void:
	if is_instance_valid(_choice_canvas_layer):
		_choice_canvas_layer.queue_free()

	_choice_canvas_layer = null
	_call_ui = null

	_complete_call()

	# Persist the conversation-finished condition BEFORE the signal fires
	# (save v12): the door-knock countdown may only begin from the completed
	# conversation, never from the answered milestone alone. Idempotent; a
	# failed write is reported by GameState and stays queued for the autosave
	# retry, exactly like the answered milestone.
	GameState.mark_intro_phone_call_finished()

	# The full opening conversation has finished normally — this handler runs
	# from InteractionChoiceUI.dialogue_finished, which the UI emits exactly
	# once from its successful close path, right before freeing itself. This is
	# the single authoritative "the whole call is done" moment for listeners
	# such as Home's DoorKnockEvent.
	intro_call_finished.emit()

func _complete_call() -> void:
	# Terminal for this playthrough: the starter is already locked (since the
	# interaction began) and is never unlocked again.
	_state = PhoneState.COMPLETED
	_restore_camera()

# ============================================================================
# DIALOGUE CONTENT
# ============================================================================

## The opening anonymous call. The caller is "???"; the protagonist uses the
## project's persisted player identity (GameState.player_name). Introduces
## the investigation/trust philosophy WITHOUT explaining the deeper story.
func _build_call_lines() -> Array:
	var protagonist: String = GameState.player_name
	if protagonist.strip_edges().is_empty():
		protagonist = PROTAGONIST_FALLBACK_NAME

	var lines: Array = [
		{"speaker": CALLER_LABEL, "text": "Took you long enough."},
		{"speaker": protagonist, "text": "Hello? Who is this?"},
		{"speaker": CALLER_LABEL, "text": "Someone trying to keep you alive."},
		{"speaker": protagonist, "text": "What?"},
		{"speaker": CALLER_LABEL, "text": "Listen carefully. People are going to come looking for you."},
		{"speaker": protagonist, "text": "What people?"},
		{"speaker": CALLER_LABEL, "text": "Some will need help. Others will offer it. They'll tell you their names, where they work, where they live. They'll have stories. Good ones, sometimes."},
		{"speaker": protagonist, "text": "And?"},
		{"speaker": CALLER_LABEL, "text": "And you shouldn't believe everything you're told."},
		{"speaker": protagonist, "text": "You called me just to tell me that?"},
		{"speaker": CALLER_LABEL, "text": "No. I'm telling you to check."},
		{"speaker": protagonist, "text": "Check what?"},
		{"speaker": CALLER_LABEL, "text": "Their stories. Their names. Their jobs. If someone tells you they work somewhere, see if that place even exists."},
		{"speaker": protagonist, "text": "How am I supposed to do that?"},
		{"speaker": CALLER_LABEL, "text": "You've got a computer, don't you? Use it. Look through records. Read the news. Pay attention to dates."},
		{"speaker": protagonist, "text": "Why would anyone lie about something like that?"},
		{"speaker": CALLER_LABEL, "text": "Because sometimes the person standing in front of you isn't what they appear to be."},
		{"speaker": protagonist, "text": "What is that supposed to mean?"},
		{"speaker": CALLER_LABEL, "text": "A face can look familiar. A voice can sound perfectly normal. But sometimes... something doesn't fit."},
		{"speaker": protagonist, "text": "Like what?"},
		{"speaker": CALLER_LABEL, "text": "A detail in their story. Something about their body. Something they shouldn't know."},
		{"speaker": protagonist, "text": "You're not making any sense."},
		{"speaker": CALLER_LABEL, "text": "You will understand."},
		{"speaker": protagonist, "text": "And what if they're telling the truth?"},
		{"speaker": CALLER_LABEL, "text": "Then you might have found someone worth trusting."},
		{"speaker": CALLER_LABEL, "text": "Don't make the mistake of thinking everyone is your enemy."},
		{"speaker": protagonist, "text": "So what am I supposed to do?"},
		{"speaker": CALLER_LABEL, "text": "Pay attention. Ask questions. Don't visit someone just because they invited you."},
		{"speaker": protagonist, "text": "What happens if I trust the wrong person?"},
		{"speaker": CALLER_LABEL, "text": "You may not get another chance to reconsider."},
		{"speaker": protagonist, "text": "Who are you?"},
		{"speaker": CALLER_LABEL, "text": "One last thing."},
		{"speaker": protagonist, "text": "What?"},
		{"speaker": CALLER_LABEL, "text": "Being alone isn't always as safe as it feels."},
		{"speaker": protagonist, "text": "Wait. What does that mean?"},
		{"speaker": CALLER_LABEL, "text": "Be careful, Alex."},
		{"speaker": protagonist, "text": "How do you know my name?"},
		# The call disconnects — speakerless beat, no narration label.
		{"speaker": "", "text": "(The call goes dead.)"},
	]

	return lines

# ============================================================================
# CAMERA
# ============================================================================

func _zoom_camera_in() -> void:
	var camera := _get_camera()
	if camera == null:
		push_warning(
			"PhoneEvent: no Camera2D found under the player; interaction proceeds without the cinematic zoom."
		)
		return

	# Save the camera's original zoom before the first modification; never
	# assume it is Vector2.ONE. The limits and follow behaviour are NOT
	# touched — FollowCamera keeps driving position as usual.
	if not _zoom_saved:
		_original_camera_zoom = camera.zoom
		_zoom_saved = true

	_kill_camera_tween()
	_camera_tween = create_tween()
	_camera_tween.tween_property(
		camera, "zoom",
		_original_camera_zoom * camera_zoom_factor,
		camera_transition_duration
	).set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)

func _restore_camera() -> void:
	if not _zoom_saved:
		return

	var camera := _get_camera()
	if camera == null:
		return

	_kill_camera_tween()
	_camera_tween = create_tween()
	_camera_tween.tween_property(
		camera, "zoom",
		_original_camera_zoom,
		camera_transition_duration
	).set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)

func _kill_camera_tween() -> void:
	if _camera_tween != null and _camera_tween.is_valid():
		_camera_tween.kill()

	_camera_tween = null

func _get_camera() -> Camera2D:
	if _camera != null and is_instance_valid(_camera):
		return _camera

	var player := _find_player()
	if player == null:
		return null

	var camera: Camera2D = player.get_node_or_null("Camera2D") as Camera2D
	if camera == null:
		camera = _find_camera_recursive(player)

	_camera = camera
	return camera

func _find_camera_recursive(root_node: Node) -> Camera2D:
	for child in root_node.get_children():
		if child is Camera2D:
			return child as Camera2D

		var found: Camera2D = _find_camera_recursive(child)
		if found != null:
			return found

	return null

# ============================================================================
# SPATIAL AUDIO MATH
# ============================================================================

## Piecewise-linear loudness curve (linear amplitude, converted to dB by the
## caller):
##   d <= near ................. 100% of nearby loudness
##   near .. far ................ eases to far_volume_linear (default 40%)
##   far .. cutoff .............. eases on toward silence
##   d >= cutoff ................ silent
## Continuous at every boundary, so there are no abrupt jumps anywhere.
func _distance_gain(distance: float) -> float:
	if distance <= near_distance:
		return 1.0

	if distance >= cutoff_distance:
		return 0.0

	if distance <= far_distance:
		var span: float = maxf(far_distance - near_distance, 1.0)
		return lerpf(1.0, far_volume_linear, (distance - near_distance) / span)

	var fade_span: float = maxf(cutoff_distance - far_distance, 1.0)
	return lerpf(
		far_volume_linear,
		0.0,
		(distance - far_distance) / fade_span
	)

## True when a wall (world-layer physics body) lies between the phone and
## the listener. The player is excluded so the ray never reports the listener
## itself; areas are not hit by body raycasts.
func _is_occluded(emitter_position: Vector2, listener: Node2D) -> bool:
	var exclude: Array[RID] = []
	var collision_object := listener as CollisionObject2D
	if collision_object != null:
		exclude.append(collision_object.get_rid())

	var query := PhysicsRayQueryParameters2D.create(
		emitter_position,
		listener.global_position,
		occlusion_collision_mask,
		exclude
	)

	var hit := get_world_2d().direct_space_state.intersect_ray(query)
	return not hit.is_empty()

# ============================================================================
# PLAYER
# ============================================================================

## Same lookup convention as Door.gd: group "player" first, then a named
## node search under the current scene.
func _find_player() -> CharacterBody2D:
	var player := get_tree().get_first_node_in_group("player") as CharacterBody2D
	if player != null:
		return player

	var current_scene := get_tree().current_scene
	if current_scene != null:
		var named_player := current_scene.find_child("player", true, false) as CharacterBody2D
		if named_player != null:
			return named_player

	return null
