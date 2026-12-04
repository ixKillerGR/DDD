extends Node2D

## DoorKnockEvent — Home-owned "stranger at the door" story mission.
##
## Placed under Home's 🎬 EventTriggers (LivingRoom) next to ☎️ Phone. Owns
## the whole mission lifecycle; the physical interaction stays on the existing
## LivingRoom Exit_Door (HomeExitDoor.gd), which this controller drives —
## no second door, no second Area2D, no global manager.
##
## MISSION SEQUENCE
##     PhoneEvent.intro_call_finished (full conversation finished)
##         │  (a reload reconstructs from the persisted schedule/state
##         │   instead — see RELOAD RECONSTRUCTION below)
##         ▼
##     WAITING_TO_KNOCK     configurable countdown (default 20 s) on the
##         │                gameplay clock; exit locked and silent
##         ▼
##     KNOCKING             knock recording repeats from the Exit_Door's
##         │                actual position; the door's existing interaction
##         │                range + indicator become available; Interact
##         │                stops the knock
##         ▼
##     CONVERSATION_ACTIVE  cinematic letterbox conversation (same
##         │                InteractionChoiceUI the phone call uses); the
##         │                milestone is committed ONLY when the dialogue
##         │                finishes normally
##         ▼
##     COMPLETED            normal Leave/Stay interaction restored; knocks
##                          and conversation never replay
##
## RELOAD RECONSTRUCTION (the event never relies on a signal from a previous
## session — after the scene is ready it re-reads the persisted facts in a
## fixed order; the FIRST matching rule wins. All timing is expressed in
## accumulated gameplay seconds, PlayerData.gameplay_time_seconds, driven by
## GameState — never wall-clock time, so closed/paused time never counts):
##   1. door conversation done      -> COMPLETED. The milestone takes
##      precedence over every pending timing/state field; nothing replays.
##   2. knock already triggered     -> KNOCKING immediately: the knock
##      repeats and the stranger interaction is available at once. This
##      survives a quit during the knock loop, between repeats, or during
##      the stranger conversation.
##   3. knock scheduled             -> WAITING_TO_KNOCK with the REMAINING
##      time (knock_at - current gameplay time); if the threshold has
##      already elapsed it enters KNOCKING at once.
##   4. phone answered, no schedule -> compatibility repair (see
##      _repair_intro_door_mission): the conversation-finished fact is
##      recorded and one fresh full countdown is scheduled and persisted.
##      Deterministic; prevents a softlock for legacy saves (<= v11) and
##      saves written after answering but before the call finished.
##   5. otherwise                   -> LOCKED_BEFORE_PHONE, waiting for the
##      live PhoneEvent.intro_call_finished signal.
##
## PERSISTENCE (StoryData; see the GameData README for the save contract):
##   - intro_door_knock_at_playtime is written when the countdown is
##     scheduled (only ever after the full phone conversation finished).
##   - intro_door_knock_triggered is written exactly once, when KNOCKING is
##     entered; independent of the threshold, so an already-knocking door
##     never returns to a fresh countdown.
##   - intro_door_conversation_done (pre-existing, v11) is committed ONLY
##     after the conversation finishes normally — never on press, never on
##     UI creation, never on an interrupted dialogue.
##   - New Game / reset clears all of it through the coordinated modules.
##
## INTERACTION: the door emits story_interaction_pressed (HomeExitDoor) and
## this controller connects its handler to that signal during initialization
## — a deliberate Interact press is the only way the conversation starts;
## proximity alone never triggers it.
##
## FAILURE RECOVERY: a press with no player / no usable UI returns the event
## to KNOCKING (recoverable, exit still locked); a conversation destroyed
## before its normal completion also returns to KNOCKING (the knock was
## already triggered and stays triggered), never to a fresh countdown.
## Nothing is ever saved as completed unless the whole conversation
## finished normally.
##
## AUDIO: one AudioStreamPlayer2D child, positioned from the Exit_Door's
## actual global transform. Distance attenuation is driven by this script
## (piecewise-linear loudness converted to dB), and the exterior zone is
## fully silent. The recording repeats through a finished-signal -> gap ->
## replay cycle; playback instances never overlap. No wall muffling is
## simulated for the knock (distance attenuation + zone silence only).

# ============================================================================
# REUSABLE STATE MACHINE
# ============================================================================

enum DoorKnockState {
	LOCKED_BEFORE_PHONE,
	WAITING_TO_KNOCK,
	KNOCKING,
	CONVERSATION_ACTIVE,
	COMPLETED,
}

# ============================================================================
# TUNING
# ============================================================================

@export_category("Event Timing")

## Countdown (seconds) between the finished phone conversation and the knock.
@export var knock_delay_sec: float = 20.0

## Pause (seconds) between knock-pattern replays. 0 repeats the recording
## back-to-back (still never overlapping); the supplied recording is a single
## knock pattern, so a short breath between patterns keeps it feeling like a
## person knocking.
@export_range(0.0, 10.0, 0.1) var knock_repeat_gap_sec: float = 1.0

@export_category("Knock Loudness")

## Volume (dB) at full nearby loudness — the "100%" reference level.
@export var knock_volume_db: float = -3.0

## Distance (px) within which the knock plays at full nearby loudness.
@export var near_distance: float = 25.0

## Distance (px) at which the knock reaches far_volume_linear — about the
## far side of the LivingRoom (~290 px from the door).
@export var far_distance: float = 290.0

## Linear amplitude (0.0-1.0) reached at far_distance — 5-10% by design,
## applied via a proper dB conversion, not as a raw dB value.
@export_range(0.05, 1.0, 0.05) var far_volume_linear: float = 0.08

## Distance (px) at which the knock fades to silence.
@export var cutoff_distance: float = 5000.0

## Exponential smoothing rate (1/s) for gain changes (e.g. zone switches).
@export_range(1.0, 20.0, 0.5) var acoustic_transition_speed: float = 6.0

@export_category("References")

## The LivingRoom Exit_Door (must use HomeExitDoor.gd).
@export_node_path("Node2D") var exit_door_path: NodePath

## The ☎️ Phone node (PhoneEvent.gd).
@export_node_path("Node2D") var phone_event_path: NodePath

# ============================================================================
# CONSTANTS
# ============================================================================

## The unidentified stranger's speaker label — exact, per narrative direction.
const STRANGER_LABEL := "???"

## Sentinel (gameplay seconds) meaning "no knock threshold is known".
## Gameplay time starts at 0.0 for a new save, so a valid threshold is
## always >= 0.0.
const KNOCK_UNSCHEDULED := -1.0

## Fallback protagonist label if GameState.player_name is empty (narrative
## canon protagonist: Alex Brumby). Mirrors PhoneEvent.
const PROTAGONIST_FALLBACK_NAME := "Alex"

## Camera-zone id of Home's exterior (see PhoneEvent / ZoneDefinition).
const EXTERIOR_ZONE_ID := "environment_b"

## The phone signal this mission waits for, emitted only after the WHOLE
## opening conversation finishes (never on ringing/answering/first line).
const PHONE_FINISHED_SIGNAL: StringName = &"intro_call_finished"

const INTERACTION_CHOICE_UI_SCENE: PackedScene = preload(
	"res://scenes/ui/interaction/InteractionChoiceUI.tscn"
)

# ============================================================================
# NODES
# ============================================================================

## Spatial knock source. Positioned from the Exit_Door's actual global
## transform at (re)start — never a hardcoded second door position.
@onready var knock_audio: AudioStreamPlayer2D = $KnockAudio

## One-shot gap between knock-pattern replays (pauses with the game like every
## default Timer).
@onready var knock_repeat_delay: Timer = $KnockRepeatDelay

# ============================================================================
# STATE
# ============================================================================

var _state: DoorKnockState = DoorKnockState.LOCKED_BEFORE_PHONE

## Gameplay-clock second (GameState.gameplay_time_seconds) at which the
## knock becomes eligible while WAITING_TO_KNOCK. Mirrors the persisted
## threshold exactly; set only by _enter_waiting_to_knock().
var _knock_at: float = KNOCK_UNSCHEDULED

## The real Exit_Door, resolved from exit_door_path after scene ready.
var _door: HomeExitDoor = null

## The live stranger-conversation UI host (created by _on_story_interaction_pressed).
var _dialogue_canvas_layer: CanvasLayer = null
var _dialogue_ui: InteractionChoiceUI = null

## True once the conversation reached its normal, successful end.
var _dialogue_finished_seen: bool = false

## Smoothed linear gain applied to knock_audio.volume_db while knocking.
var _current_gain: float = 0.0

# ============================================================================
# LIFECYCLE
# ============================================================================

func _ready() -> void:
	if OS.is_debug_build():
		add_to_group("debug_skippable_event")
	_configure_knock_audio()
	_configure_timers()

	# DoorKnockEvent._ready runs BEFORE Exit_Door._ready (EventTriggers is
	# earlier in the tree than Interactions), and the door's own base setup
	# only exists after that. Initialize deferred, once the whole scene is
	# ready; until then the door keeps its locked default.
	call_deferred("_initialize_after_scene_ready")

func _physics_process(delta: float) -> void:
	# Countdown: eligible the moment the gameplay clock reaches the persisted
	# threshold. ONE mechanism — the same clock the threshold was computed
	# from is the one that is saved, so a reload can never restart or drift
	# the countdown. Pausing stops both the clock and this check, so paused
	# time is never consumed.
	if _state == DoorKnockState.WAITING_TO_KNOCK:
		if GameState.gameplay_time_seconds >= _knock_at:
			_enter_knocking()
		return

	if _state != DoorKnockState.KNOCKING:
		return

	if knock_audio == null or not knock_audio.playing:
		return

	var player := _find_player()
	if player == null:
		return

	var distance: float = knock_audio.global_position.distance_to(player.global_position)
	var target_gain: float = _distance_gain(distance) * _zone_gain_linear()

	var smoothing: float = 1.0 - exp(-acoustic_transition_speed * delta)
	_current_gain = lerpf(_current_gain, target_gain, smoothing)

	knock_audio.volume_db = (
		knock_volume_db + linear_to_db(maxf(_current_gain, 0.0001))
	)

func _exit_tree() -> void:
	# Home unload: the audio player and timers are children of this node and
	# are freed with it. Stop them explicitly so no playback can survive its
	# intended scene even for a frame.
	_stop_knock_loop()

# ============================================================================
# INITIALIZATION (deferred: runs once the whole Home scene is ready)
# ============================================================================

func _initialize_after_scene_ready() -> void:
	_door = _resolve_exit_door()
	if _door == null:
		# Loud failure already reported with the exact path; nothing is
		# started and the door keeps its locked default. No save is touched.
		return

	# The deliberate Interact press path: HomeExitDoor emits
	# story_interaction_pressed for a press during the story override; this
	# is where the mission listens for it. Guarded so the connection can
	# never be doubled. (Godot drops the connection automatically when
	# either node is freed on Home unload.)
	if not _door.story_interaction_pressed.is_connected(_on_story_interaction_pressed):
		_door.story_interaction_pressed.connect(_on_story_interaction_pressed)

	# Fixed reconstruction order — the first matching rule wins (see the
	# class docstring). Loading never recreates starting conditions: it
	# observes the persisted facts and only writes when a documented
	# transition actually happens.
	if GameState.has_intro_door_conversation_done():
		_enter_completed_state()
	elif GameState.has_intro_door_knock_triggered():
		# The knock was already active: it starts knocking again at once and
		# the interaction is available without replaying any countdown.
		_enter_knocking()
	elif GameState.has_intro_door_knock_scheduled():
		_enter_waiting_to_knock(GameState.get_intro_door_knock_at())
	elif GameState.has_answered_intro_phone_call():
		# Answered but never scheduled (legacy save through v11, or a save
		# written after answering but before the call finished). The
		# documented compatibility repair continues the mission.
		_repair_intro_door_mission()
	else:
		_enter_locked_before_phone()

## Deterministic compatibility policy for a save whose phone milestone is
## answered but whose door mission has no recorded schedule. The historical
## countdown progress is unknowable and the phone call can never re-run
## (PhoneEvent suppresses itself once answered), so this is the only
## softlock-free continuation: the conversation-finished fact is recorded
## and ONE fresh full countdown starts from the current gameplay time —
## persisted at that moment, so from then on the mission resumes exactly
## like any other save. See the GameData README for the documented
## ambiguity of pre-v12 saves.
func _repair_intro_door_mission() -> void:
	GameState.mark_intro_phone_call_finished()
	var knock_at: float = GameState.gameplay_time_seconds + maxf(knock_delay_sec, 0.0)
	GameState.schedule_intro_door_knock(knock_at)
	_enter_waiting_to_knock(knock_at)

## Resolves the real Exit_Door and verifies it actually uses HomeExitDoor.gd,
## reporting the exact invalid path/reference instead of substituting
## anything. Never falls back to the Exterior Enter_Door.
func _resolve_exit_door() -> HomeExitDoor:
	if exit_door_path.is_empty():
		push_error(
			"DoorKnockEvent: exit_door_path is not set; the door-knock mission cannot start."
		)
		return null

	var node: Node = get_node_or_null(exit_door_path)
	if not (node is HomeExitDoor):
		push_error(
			"DoorKnockEvent: exit_door_path '%s' does not resolve to a HomeExitDoor (found: %s). The LivingRoom Exit_Door must use HomeExitDoor.gd."
			% [str(exit_door_path), str(node)]
		)
		return null

	return node as HomeExitDoor

# ============================================================================
# STATE — LOCKED BEFORE PHONE
# ============================================================================

func _enter_locked_before_phone() -> void:
	_state = DoorKnockState.LOCKED_BEFORE_PHONE
	_door.end_story_interaction()
	_door.set_mission_locked(true)

	var phone := _resolve_phone_event()
	if phone == null:
		return

	if not phone.is_connected(
		PHONE_FINISHED_SIGNAL, _on_phone_conversation_finished
	):
		phone.connect(PHONE_FINISHED_SIGNAL, _on_phone_conversation_finished)

## The ☎️ Phone node, verified to expose the full-conversation-finished
## signal. Reports the exact path/reference when something is wrong.
func _resolve_phone_event() -> Node:
	if phone_event_path.is_empty():
		push_error(
			"DoorKnockEvent: phone_event_path is not set; the countdown cannot start from the live phone conversation (a saved answered milestone is still honored)."
		)
		return null

	var node: Node = get_node_or_null(phone_event_path)
	if node == null:
		push_error(
			"DoorKnockEvent: phone_event_path '%s' does not resolve to the PhoneEvent node."
			% str(phone_event_path)
		)
		return null

	if not node.has_signal(PHONE_FINISHED_SIGNAL):
		push_error(
			"DoorKnockEvent: '%s' has no '%s' signal; the countdown cannot start from the live phone conversation."
			% [str(phone_event_path), str(PHONE_FINISHED_SIGNAL)]
		)
		return null

	return node

func _on_phone_conversation_finished() -> void:
	if _state != DoorKnockState.LOCKED_BEFORE_PHONE:
		return

	# The full conversation finished (the signal's contract). Persist the
	# trigger threshold immediately so a quit/reload resumes the countdown
	# with its remaining time instead of restarting it. The
	# conversation-finished fact itself is recorded by PhoneEvent, which
	# owns the signal; DoorKnockEvent only schedules.
	var knock_at: float = GameState.gameplay_time_seconds + maxf(knock_delay_sec, 0.0)
	GameState.schedule_intro_door_knock(knock_at)
	_enter_waiting_to_knock(knock_at)

# ============================================================================
# STATE — WAITING TO KNOCK
# ============================================================================

## Enters the waiting phase pinned to an absolute gameplay-clock threshold.
## The countdown itself runs in _physics_process against the SAME clock the
## threshold is computed from; nothing is re-armed on load, so a reload can
## never restart a partially elapsed countdown.
func _enter_waiting_to_knock(knock_at: float) -> void:
	_state = DoorKnockState.WAITING_TO_KNOCK

	if knock_at < 0.0:
		# Defensive only: every caller passes a validated threshold. Report
		# and schedule a fresh full countdown rather than entering a waiting
		# state that could never expire.
		push_error(
			"DoorKnockEvent: invalid knock threshold (%f); scheduling a fresh full countdown instead." % knock_at
		)
		knock_at = GameState.gameplay_time_seconds + maxf(knock_delay_sec, 0.0)
		GameState.schedule_intro_door_knock(knock_at)

	_knock_at = knock_at

	# The exit stays locked and silent while waiting; the stranger
	# interaction is not available yet.
	_door.end_story_interaction()
	_door.set_mission_locked(true)

	_stop_knock_loop()

	# Zero-delay edge (knock_delay_sec == 0) and reloads whose threshold has
	# already elapsed become knocking immediately; otherwise the per-tick
	# check in _physics_process fires when the clock reaches the threshold.
	if GameState.gameplay_time_seconds >= _knock_at:
		_enter_knocking()

# ============================================================================
# STATE — KNOCKING
# ============================================================================

func _enter_knocking() -> void:
	_state = DoorKnockState.KNOCKING

	# Persist the "triggered" fact before the presentation changes: from this
	# moment the mission survives a reload as KNOCKING even if the stored
	# threshold is already in the past. Idempotent — reconstructing an
	# already-triggered mission writes nothing.
	GameState.mark_intro_door_knock_triggered()

	# Story interaction on: the corner prompt list is suppressed, the shared
	# "press E" indicator becomes available (including for a player already
	# standing in range), and a deliberate press emits the story signal.
	_door.begin_story_interaction()

	_start_knock_loop()

# ============================================================================
# KNOCK AUDIO
# ============================================================================

func _configure_knock_audio() -> void:
	if knock_audio == null:
		push_error("DoorKnockEvent: KnockAudio (AudioStreamPlayer2D) child is missing.")
		return

	if not is_instance_valid(AudioManager):
		push_error("DoorKnockEvent: AudioManager is unavailable; the door knock cannot be configured.")
		return

	var stream: AudioStream = AudioManager.get_door_knock_stream()
	if stream == null:
		push_error("DoorKnockEvent: AudioManager has no registered door-knock stream; the door cannot knock (the mission itself stays recoverable).")
		return

	knock_audio.stream = stream

	# Distance attenuation is driven by this script (see _distance_gain) so
	# the loudness curve is an exact, tunable design target; the node's own
	# built-in distance attenuation is therefore disabled. The recording's
	# imported loop=false is intentional: replay is chained through the
	# finished signal so two recordings can never overlap.
	knock_audio.attenuation = 0.0
	knock_audio.bus = &"SFX"
	knock_audio.volume_db = knock_volume_db

	if not knock_audio.finished.is_connected(_on_knock_playback_finished):
		knock_audio.finished.connect(_on_knock_playback_finished)

func _configure_timers() -> void:
	# The countdown is no longer a Timer: it runs on the persisted gameplay
	# clock (see _physics_process). The only timer left is the knock-pattern
	# replay gap.
	if knock_repeat_delay == null:
		push_error("DoorKnockEvent: KnockRepeatDelay (Timer) child is missing.")
	else:
		knock_repeat_delay.one_shot = true
		if not knock_repeat_delay.timeout.is_connected(_on_knock_repeat_timeout):
			knock_repeat_delay.timeout.connect(_on_knock_repeat_timeout)

func _start_knock_loop() -> void:
	if knock_audio == null or knock_audio.stream == null:
		# _configure_knock_audio already reported the missing stream once;
		# the mission stays interactable (silent knocking) and recoverable.
		return

	_position_audio_at_door()

	# Snap the starting gain to the current geometry (no fade-in from zero);
	# smoothing only applies to changes while already playing.
	_current_gain = _distance_gain(
		knock_audio.global_position.distance_to(_listener_position())
	) * _zone_gain_linear()
	knock_audio.volume_db = (
		knock_volume_db + linear_to_db(maxf(_current_gain, 0.0001))
	)

	knock_audio.play()

func _stop_knock_loop() -> void:
	if knock_repeat_delay != null:
		knock_repeat_delay.stop()
	if knock_audio != null:
		knock_audio.stop()

func _on_knock_playback_finished() -> void:
	if _state != DoorKnockState.KNOCKING:
		return

	if knock_repeat_gap_sec <= 0.0:
		_replay_knock()
		return

	knock_repeat_delay.wait_time = knock_repeat_gap_sec
	knock_repeat_delay.start()

func _on_knock_repeat_timeout() -> void:
	if _state != DoorKnockState.KNOCKING:
		return
	_replay_knock()

func _replay_knock() -> void:
	if knock_audio == null or knock_audio.stream == null:
		return
	# Replay only when nothing is playing: chained replays can never overlap.
	if knock_audio.playing:
		return
	knock_audio.play()

## The knock comes from the door's ACTUAL current position, never a
## hardcoded copy that could go stale if the door is moved.
func _position_audio_at_door() -> void:
	if knock_audio == null or _door == null:
		return
	knock_audio.global_position = _door.global_position

# ============================================================================
# STATE — CONVERSATION
# ============================================================================

func _on_story_interaction_pressed() -> void:
	if _state != DoorKnockState.KNOCKING:
		return

	# The press ends the knocking immediately: stop the recording and any
	# pending repeat, and lock the story interaction so no second press can
	# reach the door while the conversation is active.
	_stop_knock_loop()
	_door.set_story_interaction_enabled(false)

	var player := _find_player()
	if player == null:
		push_error("DoorKnockEvent: could not find the player; the stranger conversation was skipped and the door mission stays incomplete.")
		_recover_press_failure()
		return

	var current_scene: Node = get_tree().current_scene
	if current_scene == null:
		push_error("DoorKnockEvent: no current scene to host the conversation UI; the door mission stays incomplete.")
		_recover_press_failure()
		return

	_dialogue_canvas_layer = CanvasLayer.new()
	_dialogue_canvas_layer.name = "DoorKnockConversationCanvasLayer"
	current_scene.add_child(_dialogue_canvas_layer)

	_dialogue_ui = INTERACTION_CHOICE_UI_SCENE.instantiate() as InteractionChoiceUI
	if _dialogue_ui == null:
		push_error("DoorKnockEvent: could not instantiate the InteractionChoiceUI scene; the door mission stays incomplete and recoverable.")
		_discard_dialogue_host()
		_recover_press_failure()
		return

	_dialogue_canvas_layer.add_child(_dialogue_ui)

	# One-shot against THIS instance's signal: InteractionChoiceUI emits
	# dialogue_finished exactly once, only from its successful close path
	# (right before freeing itself). tree_exiting is watched separately so an
	# UNEXPECTED destruction can never be mistaken for completion.
	_dialogue_finished_seen = false
	_dialogue_ui.dialogue_finished.connect(
		_on_stranger_dialogue_finished, CONNECT_ONE_SHOT
	)
	_dialogue_ui.tree_exiting.connect(_on_dialogue_tree_exiting)

	_state = DoorKnockState.CONVERSATION_ACTIVE

	# No choices: the conversation is a pure cinematic-typewriter beat in the
	# same letterbox presentation the opening phone call uses.
	var no_choices: Array[String] = []
	_dialogue_ui.start_dialogue(
		_build_stranger_lines(),
		player,
		no_choices,
		InteractionChoiceUI.DialoguePresentationMode.CINEMATIC_LETTERBOX
	)

func debug_skip_active_dialogue() -> bool:
	if not OS.is_debug_build() or _state != DoorKnockState.CONVERSATION_ACTIVE or not is_instance_valid(_dialogue_ui):
		return false
	_dialogue_ui.close_dialogue()
	return true


func _on_stranger_dialogue_finished() -> void:
	if _state != DoorKnockState.CONVERSATION_ACTIVE:
		return

	_dialogue_finished_seen = true
	_discard_dialogue_host()

	# The milestone is committed ONLY here — after the full conversation
	# reached its normal end — through the established GameState API. A failed
	# disk write is reported by GameState (save_failed / push_error) and
	# leaves its dirty snapshot queued for the autosave retry, exactly like
	# the opening phone milestone.
	GameState.mark_intro_door_conversation_done()

	_enter_completed_state()

func _on_dialogue_tree_exiting() -> void:
	if _dialogue_finished_seen:
		return
	if _state != DoorKnockState.CONVERSATION_ACTIVE:
		return

	# Freed WITHOUT a normal completion (an external queue_free or a scene
	# swap): the mission must not be marked complete. Deferred so the whole
	# exit settles first; a Home unload takes this controller with it, and the
	# in-tree guard then skips recovery entirely.
	call_deferred("_recover_interrupted_conversation")

func _recover_interrupted_conversation() -> void:
	if _state != DoorKnockState.CONVERSATION_ACTIVE:
		return
	if not is_inside_tree():
		return

	# Deterministic interruption policy (matches the reload reconstruction):
	# the knock was already triggered and that fact is persisted, so the
	# event returns to KNOCKING — the stranger knocks again and can be
	# interacted with immediately, without replaying the original countdown.
	# The conversation restarts from its beginning (no line checkpointing
	# exists and none is invented here).
	push_warning(
		"DoorKnockEvent: the stranger conversation was interrupted before completing; returning to the knocking state."
	)
	_discard_dialogue_host()
	_enter_knocking()

## Recoverable pending state after a failed interaction attempt: back to
## KNOCKING with the interaction re-enabled and the knock loop restarted.
func _recover_press_failure() -> void:
	_state = DoorKnockState.KNOCKING
	_door.set_story_interaction_enabled(true)
	_start_knock_loop()

func _discard_dialogue_host() -> void:
	if is_instance_valid(_dialogue_canvas_layer):
		_dialogue_canvas_layer.queue_free()
	_dialogue_canvas_layer = null
	_dialogue_ui = null

# ============================================================================
# STATE — COMPLETED
# ============================================================================

func _enter_completed_state() -> void:
	_state = DoorKnockState.COMPLETED

	_stop_knock_loop()

	# Normal Leave/Stay interaction returns; the exit unlocks only because
	# both milestones are now complete. The pending timing/state fields are
	# deliberately left as saved: the completed milestone takes precedence
	# over them in every reconstruction rule, so the messiest interruption
	# can never resurrect a knock or a countdown after completion.
	_door.end_story_interaction()
	_door.set_mission_locked(false)

# ============================================================================
# DIALOGUE CONTENT
# ============================================================================

## The stranger-at-the-door conversation. Canon: strangers may arrive seeking
## shelter or inviting Alex to visit them; not every stranger is an Imposter;
## clues must be checked, never treated as absolute proof; the stranger stays
## unidentified. The protagonist label follows the project's persisted player
## identity (GameState.player_name), mirroring PhoneEvent.
func _build_stranger_lines() -> Array:
	var protagonist: String = GameState.player_name
	if protagonist.strip_edges().is_empty():
		protagonist = PROTAGONIST_FALLBACK_NAME

	var lines: Array = [
		{"speaker": STRANGER_LABEL, "text": "Hello? Is someone in there?"},
		{"speaker": protagonist, "text": "Who's asking?"},
		{"speaker": STRANGER_LABEL, "text": "Someone who'd rather not stay out here."},
		{"speaker": protagonist, "text": "Do I know you?"},
		{"speaker": STRANGER_LABEL, "text": "No. And I don't expect you to open the door just because I knocked."},
		{"speaker": protagonist, "text": "Then what do you want?"},
		{"speaker": STRANGER_LABEL, "text": "To tell you something before the others start coming."},
		{"speaker": protagonist, "text": "Others?"},
		{"speaker": STRANGER_LABEL, "text": "People looking for somewhere to stay. Some might ask you to visit them instead."},
		{"speaker": protagonist, "text": "Why would I trust any of them?"},
		{"speaker": STRANGER_LABEL, "text": "You shouldn't. Not without knowing who you're talking to."},
		{"speaker": protagonist, "text": "And how am I supposed to know?"},
		{"speaker": STRANGER_LABEL, "text": "Ask their names. Ask what they do. Listen to what they tell you."},
		{"speaker": protagonist, "text": "That doesn't prove anything."},
		{"speaker": STRANGER_LABEL, "text": "No. But a lie has a way of falling apart when you check it."},
		{"speaker": protagonist, "text": "Check it where?"},
		{"speaker": STRANGER_LABEL, "text": "Whatever you have. Records. Newspapers. That computer of yours."},
		{"speaker": protagonist, "text": "You know what's in my house?"},
		{"speaker": STRANGER_LABEL, "text": "..."},
		{"speaker": protagonist, "text": "Answer me."},
		{"speaker": STRANGER_LABEL, "text": "Look closely at people, too. Sometimes something isn't quite right."},
		{"speaker": protagonist, "text": "What do you mean?"},
		{"speaker": STRANGER_LABEL, "text": "A detail they missed. Something they said. Something that doesn't belong."},
		{"speaker": protagonist, "text": "You're talking about those things, aren't you?"},
		{"speaker": STRANGER_LABEL, "text": "Call them what you want."},
		{"speaker": protagonist, "text": "And you're expecting me to believe you're different?"},
		{"speaker": STRANGER_LABEL, "text": "I haven't asked you to believe me."},
		{"speaker": protagonist, "text": "Then tell me your name."},
		{"speaker": STRANGER_LABEL, "text": "Not tonight."},
		{"speaker": protagonist, "text": "That's convenient."},
		{"speaker": STRANGER_LABEL, "text": "Keep your door closed until you're sure."},
		{"speaker": protagonist, "text": "Sure of what?"},
		{"speaker": STRANGER_LABEL, "text": "Who you're letting in."},
		{"speaker": protagonist, "text": "Wait—"},
		{"speaker": STRANGER_LABEL, "text": "And Alex?"},
		{"speaker": protagonist, "text": "..."},
		{"speaker": STRANGER_LABEL, "text": "Try not to be alone."},
	]

	return lines

# ============================================================================
# SPATIAL AUDIO MATH
# ============================================================================

## Piecewise-linear loudness curve (linear amplitude, converted to dB by the
## caller):
##   d <= near ................. 100% of nearby loudness
##   near .. far ................ eases to far_volume_linear (8%)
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

## Zone gain multiplier — the extension point for room-specific acoustics.
## Today the only special case is the exterior: the knock must be completely
## silent outside the house even where distance attenuation alone would leave
## it faintly audible. Future interior rooms (Kitchen, Upstairs, Bathroom)
## add their own gain/filtering here once those zones exist; no other code
## needs to change. No room identifier is invented, no bus is modified, and
## no wall blocking is simulated (distance attenuation + zone gain only).
func _zone_gain_linear() -> float:
	if GameState.current_zone_id == EXTERIOR_ZONE_ID:
		return 0.0
	return 1.0

func _listener_position() -> Vector2:
	var player := _find_player()
	if player == null:
		return knock_audio.global_position
	return player.global_position

# ============================================================================
# PLAYER
# ============================================================================

## Same lookup convention as Door.gd / PhoneEvent.gd: group "player" first,
## then a named node search under the current scene.
func _find_player() -> CharacterBody2D:
	var player := get_tree().get_first_node_in_group("player") as CharacterBody2D
	if player != null:
		return player

	var current_scene: Node = get_tree().current_scene
	if current_scene != null:
		var named_player := current_scene.find_child("player", true, false) as CharacterBody2D
		if named_player != null:
			return named_player

	return null
