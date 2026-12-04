extends Node
## Central audio resource registry and playback service for The VEIL.
## Gameplay systems decide when to request audio; this node does not own story
## events, cutscenes, interactions, or scene progression.

const MASTER_BUS: StringName = &"Master"
const MUSIC_BUS: StringName = &"Music"
const SFX_BUS: StringName = &"SFX"

## Optional chapter beds, ordered by story day. Inspectors may assign real
## looping streams independently. The chapter instance owns playback lifetime.
@export var chapter_ambience: Array[AudioStream] = [null, null, null, null, null]

func get_chapter_ambience(day: int) -> AudioStream:
	if day < 1 or day > chapter_ambience.size():
		return null
	return chapter_ambience[day-1]

## Register reusable audio resources here. The phone ring and the door knock
## are exposed as streams so their Home-owned AudioStreamPlayer2D nodes can
## retain spatial attenuation behavior. Event timing stays scene-owned.
const SOUND_LIBRARY: Dictionary = {
	&"ui_click": preload("res://Assets/audio/ui/click.mp3"),
	&"ui_hover": preload("res://Assets/audio/ui/button_hover.ogg"),
	&"door_open": preload("res://Assets/audio/Environments/House/door_open.ogg"),
	&"old_phone_ring": preload("res://Assets/audio/Environments/House/old_phone_ring.ogg"),
	&"door_knock": preload("res://Assets/audio/Environments/House/door_knock.ogg"),
	&"manager_dialogue": preload("res://Assets/audio/dialogue/manager.mp3"),
	&"daniel_dialogue": preload("res://Assets/audio/dialogue/daniel.mp3"),
	# AudioManager-owned playback: the cutscene image swipe (triggered by
	# CutscenePresentation, never by a menu button) and the exterior ambience
	# (started/stopped from GameState's zone + gameplay-session state).
	&"image_swipe": preload("res://Assets/audio/Cutscenes/Image_Swipe.ogg"),
	&"exterior_ambience": preload("res://Assets/audio/Environments/Exterior/amb1_ext.ogg"),
}

## ZoneDefinition ids whose zone means "the player is outside the house":
## environment_b is Home's House Exterior camera zone (environment_a is the
## LivingRoom). The player's location is read from the existing authoritative
## state — GameState.current_zone_id / zone_changed — never guessed from a new
## Area2D. The environment_a / environment_b ids are frozen for save
## compatibility (see ZoneRegistry).
const EXTERIOR_ZONE_IDS: Array[String] = ["environment_b"]

## Hard-silence floor for the ambience fades (volume_db has no -inf).
const AMBIENCE_SILENCE_DB := -80.0

## Minimum interval (milliseconds) between hover-sound triggers. Sweeping
## the mouse across buttons re-enters controls every few frames; without
## this the shared player would restart the clip nonstop (a constant
## rattle). A single hover on a single button still always blips once.
const HOVER_RETRIGGER_COOLDOWN_MS := 140

## Interval (seconds) between character voice retriggers while a typewriter
## line is being displayed. InteractionChoiceUI starts/stops this loop.
@export_range(0.05, 2.0, 0.05) var npc_audio_interval: float = 0.35

## Exterior ambience (the continuous outdoor loop): fade times and level.
## Both fades are amplitude-linear and reverse cleanly from the current
## volume when the player re-enters the house while a fade is in flight.
@export_range(0.05, 5.0, 0.05) var exterior_ambience_fade_in_sec: float = 1.0
@export_range(0.05, 5.0, 0.05) var exterior_ambience_fade_out_sec: float = 1.0
@export_range(-80.0, 6.0, 0.1) var exterior_ambience_volume_db: float = 0.0

@onready var _event_music_player: AudioStreamPlayer = _get_player("EventMusicPlayer")
@onready var _ui_click_player: AudioStreamPlayer = _get_player("SFX/UI_Click")
@onready var _ui_hover_player: AudioStreamPlayer = _get_player("SFX/UI_Hover")
@onready var _door_open_player: AudioStreamPlayer = _get_player("SFX/DoorOpen")
@onready var _manager_dialogue_player: AudioStreamPlayer = _get_player("Characters/Manager")
@onready var _daniel_dialogue_player: AudioStreamPlayer = _get_player("Characters/Daniel")
@onready var _image_swipe_player: AudioStreamPlayer = _get_player("Cutscenes/ImageSwipe")
@onready var _exterior_ambience_player: AudioStreamPlayer = _get_player("Ambience/Exterior")

var _current_npc_player: AudioStreamPlayer = null
var _npc_audio_timer: float = 0.0
var _last_hover_sound_msec: int = -1000000

## Exterior-ambience state. _on mirrors the authoritative location state;
## _amplitude is the current fade position (0..1) so a reversal always
## continues from the volume actually playing, never from 0 or 1.
var _exterior_ambience_on: bool = false
var _exterior_ambience_amplitude: float = 0.0
var _game_state: Node = null


func _ready() -> void:
	_validate_bus(MASTER_BUS)
	_validate_bus(MUSIC_BUS)
	_validate_bus(SFX_BUS)

	_assign_registered_stream(_ui_click_player, &"ui_click", SFX_BUS)
	_assign_registered_stream(_ui_hover_player, &"ui_hover", SFX_BUS)
	_assign_registered_stream(_door_open_player, &"door_open", SFX_BUS)
	_assign_registered_stream(_manager_dialogue_player, &"manager_dialogue", SFX_BUS)
	_assign_registered_stream(_daniel_dialogue_player, &"daniel_dialogue", SFX_BUS)
	# Cutscene audio is master-routed by design: the image swipe and the
	# exterior ambience never use the SFX bus.
	_assign_registered_stream(_image_swipe_player, &"image_swipe", MASTER_BUS)
	_assign_registered_stream(_exterior_ambience_player, &"exterior_ambience", MASTER_BUS)
	_prepare_exterior_ambience_stream()
	_set_player_bus(_event_music_player, MUSIC_BUS)
	_apply_volumes_from_settings()
	# Deferred: GameState is declared AFTER this AutoLoad in project.godot, so
	# it does not exist yet while this _ready runs.
	_setup_exterior_ambience.call_deferred()


func _process(delta: float) -> void:
	_update_exterior_ambience(delta)

	if not is_instance_valid(_current_npc_player):
		_current_npc_player = null
		_npc_audio_timer = 0.0
		return

	if _current_npc_player.stream == null:
		stop_npc_dialogue()
		return

	_npc_audio_timer -= delta
	if _npc_audio_timer <= 0.0:
		_current_npc_player.play()
		_npc_audio_timer = maxf(npc_audio_interval, 0.05)


# -----------------------------------------------------------------------------
# Volume settings API — values are linear amplitudes in the range 0..1.
# -----------------------------------------------------------------------------
func update_master_volume(linear_value: float) -> void:
	_set_bus_volume(MASTER_BUS, linear_value)


func update_sfx_volume(linear_value: float) -> void:
	_set_bus_volume(SFX_BUS, linear_value)

func update_music_volume(linear_value: float) -> void:
	_set_bus_volume(MUSIC_BUS, linear_value)


# -----------------------------------------------------------------------------
# Reusable SFX API.
# -----------------------------------------------------------------------------
func play_ui_click() -> void:
	_play_player(_ui_click_player)


func play_ui_hover() -> void:
	var now_msec := Time.get_ticks_msec()
	if now_msec - _last_hover_sound_msec < HOVER_RETRIGGER_COOLDOWN_MS:
		return
	_last_hover_sound_msec = now_msec
	_play_player(_ui_hover_player)


func play_door_open() -> void:
	_play_player(_door_open_player)


## Returns the centrally registered phone-ring stream for spatial playback by
## the existing PhoneEvent AudioStreamPlayer2D. Event timing stays scene-owned.
func get_old_phone_ring_stream() -> AudioStream:
	return SOUND_LIBRARY[&"old_phone_ring"] as AudioStream


## Returns the centrally registered door-knock stream for spatial playback by
## the Home-owned DoorKnockEvent AudioStreamPlayer2D. Event timing (the
## repeat/cancel lifecycle) stays scene-owned.
func get_door_knock_stream() -> AudioStream:
	return SOUND_LIBRARY[&"door_knock"] as AudioStream


## Returns the centrally registered exterior-ambience stream (the outdoor
## loop). The AudioManager's own player may hold a looping COPY of it (see
## _prepare_exterior_ambience_stream) — the decoded audio is the same file.
func get_exterior_ambience_stream() -> AudioStream:
	return SOUND_LIBRARY[&"exterior_ambience"] as AudioStream


# -----------------------------------------------------------------------------
# Cutscene audio + exterior ambience (IMPLEMENTED — see Info/CutsceneSystem.md)
# -----------------------------------------------------------------------------

## Plays the cutscene image-swipe sound: one transition's worth, triggered by
## CutscenePresentation the moment an incoming-illustration transition begins
## (never by the Main Menu's New Game button and never for a gameplay fade).
## Master-routed like all cutscene audio.
func play_image_swipe() -> void:
	_play_player(_image_swipe_player)


## Exterior ambience control API. `outside` is the authoritative location
## fact; the fade machinery below never restarts a fade in progress, so rapid
## enter/exit switches reverse from the current volume.
func set_exterior_ambience_active(outside: bool) -> void:
	if outside == _exterior_ambience_on:
		return
	_exterior_ambience_on = outside
	if outside:
		_resume_exterior_ambience_player()


# -----------------------------------------------------------------------------
# Character dialogue audio API.
# -----------------------------------------------------------------------------
## Re-triggers the selected speaker's existing voice clip at npc_audio_interval
## while the dialogue typewriter is active. Calling with an unknown speaker
## safely stops any previous speaker.
func play_npc_dialogue(speaker: String) -> void:
	stop_npc_dialogue()

	match speaker:
		"Daniel":
			_current_npc_player = _daniel_dialogue_player
		"Manager":
			_current_npc_player = _manager_dialogue_player
		_:
			return

	if not is_instance_valid(_current_npc_player) or _current_npc_player.stream == null:
		_current_npc_player = null
		return

	_current_npc_player.play()
	_npc_audio_timer = maxf(npc_audio_interval, 0.05)


## Stops retriggering and immediately silences both supported character clips.
func stop_npc_dialogue() -> void:
	_current_npc_player = null
	_npc_audio_timer = 0.0

	if is_instance_valid(_manager_dialogue_player):
		_manager_dialogue_player.stop()
	if is_instance_valid(_daniel_dialogue_player):
		_daniel_dialogue_player.stop()


# -----------------------------------------------------------------------------
# Event music API. This is distinct from the future ambience system below.
# -----------------------------------------------------------------------------
## Starts/replaces the current event track on the Music bus. A null stream is
## treated as a stop request, so a previous track cannot continue accidentally.
func play_event_music(event_track: AudioStream) -> void:
	if not is_instance_valid(_event_music_player):
		push_error("AudioManager: EventMusicPlayer is missing or has the wrong type.")
		return

	_event_music_player.stop()
	_event_music_player.stream = null
	if event_track == null:
		return

	_event_music_player.stream = event_track
	_event_music_player.play()


## Stops and clears the current event track. Safe to call repeatedly.
func stop_event_music() -> void:
	if not is_instance_valid(_event_music_player):
		return
	_event_music_player.stop()
	_event_music_player.stream = null


# -----------------------------------------------------------------------------
# Future GENERAL ambience architecture — COMMENTS ONLY; NOT IMPLEMENTED.
# SCOPE NOTE: the EXTERIOR ambience (see EXTERIOR_ZONE_IDS and the exterior
# ambience section above) IS implemented — one location-driven outdoor loop
# controlled entirely by this AudioManager from GameState's zone + gameplay-
# session state, with a seamless engine loop and 1 s amplitude fades whose
# player deliberately keeps playing while the Pause Menu pauses the tree.
# That is NOT the general ambience system described below: there is still no
# randomized-track scheduler, track library, category selector or player pool.
# Do not add behavior from this specification without a separately authorized
# task that inspects and approves the relevant event/cutscene/location systems.
# -----------------------------------------------------------------------------
# Ambience as a GENERAL system is a separate environmental layer, not event
# music and not a substitute for the removed, unused random-music prototype.
# It is intended only for eligible ordinary exploration. (The implemented
# exterior ambience above is deliberately narrower — see the scope note.)
# The general system still has no ambience playback manager, ambience track
# library, scheduler, category selector, ambience player pool, fade system,
# event/cutscene suppression, or pause-safe scheduling in this project.
#
# A. Event/cutscene restriction (absolute): ambience must never be audible
# underneath any active event or cutscene, whether that event has event music
# or not. Event/cutscene state and ambience eligibility are separate concerns;
# event music playback must not be used as the sole suppression signal. If an
# event/cutscene starts during ambience, fade the ambience out smoothly and
# subtly. When the event/cutscene ends, do not automatically resume ambience
# until the future eligibility rules confirm ordinary exploration is allowed.
# Do not invent a story-event manager or a cutscene-state API here; future
# integration points remain undecided pending inspection and approval.
#
# B. Ordinary inspections: inspecting a note or ordinary object during free
# exploration does not automatically suppress ambience. If an inspection
# triggers an event or cutscene, that event/cutscene must suppress ambience.
# Future rules must distinguish an ordinary inspection from an event rather
# than treating every interaction as the same gameplay state.
#
# C. Quiet randomized interval: a separately authorized scheduler must wait a
# randomized 30-120 seconds of silence AFTER one ambience track finishes before
# starting the next. This interval is not measured start-to-start. A new track
# must not begin during an event/cutscene. Future design must define how
# ineligible time affects the schedule and avoid overlapping timers or an
# unintended immediate restart when eligibility returns.
#
# D. Explicit categories: future ambience tracks belong to explicit categories
# (for example, Mysterious contains only tracks authored for that type). Select
# only from the currently eligible category; do not mix all tracks globally.
# Add categories only when the project has a real need.
#
# E. Category selection: environment and approved story context may eventually
# determine the eligible category. One future authority must choose it; scenes
# must not run competing ambience schedules. Do not invent final category names,
# location mappings, story flags, or an ambience-state manager in this task.
# Cross-environment ownership — whether an ambience layer survives a change of
# environment, and which system owns that decision — must be deliberately
# considered when ambience development is authorized; the current GameRoot
# environment-loading path does not define it. AudioManager remains responsible
# for its existing audio resources and playback facilities; the lifecycle and
# timing of a particular scene's or session's environmental events stay with
# that scene/session's owner.
#
# F. Pause Menu: eligible ambience must continue while the Pause Menu is open.
# Future work must inspect SceneTree.paused, audio-node process_mode, scheduler,
# active fades, and the actual PauseMenu. Pausing must not stop ambience or
# reset its schedule. Do not indiscriminately make character chatter or every
# other audio subsystem ignore pause; each subsystem needs its own pause rules.
# This behavior requires runtime testing when ambience is authorized.
#
# G. Fades/priority: interruption fades must be smooth and subtle. Event/cutscene
# restrictions apply even without event music. Prevent ambience restarting
# during a restricted state and avoid competing fades leaving an incorrect gain.
# Event music may accompany an event but never decides ambience eligibility.
#
# H. Explicitly unimplemented: ambience playback management; the 30-120-second
# quiet-gap scheduler; category storage and selection; location/story category
# rules; event/cutscene suppression; ambience fade-out/fade-in; and pause-safe
# ambience playback/scheduling. These requirements are documentation only.


# -----------------------------------------------------------------------------
# Exterior ambience internals (location-driven; see the section above)
# -----------------------------------------------------------------------------

## Connects to the authoritative location state — GameState's zone identity
## (zone_changed fires on every teleport AND on load) and the gameplay-session
## boundary — then applies the current state. Deferred from _ready because
## GameState is added after this AutoLoad. Idempotent.
func _setup_exterior_ambience() -> void:
	_game_state = get_node_or_null("/root/GameState")
	if _game_state == null:
		push_error("AudioManager: GameState is missing; the exterior ambience cannot follow the player's location.")
		return
	if not _game_state.zone_changed.is_connected(_on_zone_changed):
		_game_state.zone_changed.connect(_on_zone_changed)
	if (
		_game_state.has_signal("gameplay_session_changed")
		and not _game_state.gameplay_session_changed.is_connected(_on_gameplay_session_changed)
	):
		_game_state.gameplay_session_changed.connect(_on_gameplay_session_changed)
	_refresh_exterior_ambience()


func _on_zone_changed(_zone_id: String) -> void:
	_refresh_exterior_ambience()


func _on_gameplay_session_changed(_active: bool) -> void:
	_refresh_exterior_ambience()


## Applies the authoritative location state: the exterior ambience plays
## exactly while a gameplay session is active AND the player's zone is an
## exterior zone. Idempotent — a repeated signal never restarts anything, and
## sessions gate it so the ambience can never play on the Main Menu or in a
## cutscene scene, where no player exists, even when the loaded save's zone
## happens to be an exterior one.
func _refresh_exterior_ambience() -> void:
	if _game_state == null:
		return
	var session_active: bool = false
	if _game_state.has_method("is_gameplay_session_active"):
		session_active = bool(_game_state.is_gameplay_session_active())
	var zone_id: String = ""
	var zone_value: Variant = _game_state.get("current_zone_id")
	if zone_value is String:
		zone_id = zone_value
	set_exterior_ambience_active(session_active and EXTERIOR_ZONE_IDS.has(zone_id))


## Starts (or resumes) the ambience player WITHOUT resetting an in-flight
## fade: it plays from the amplitude the fade currently sits at, so an
## immediate re-entry continues from the volume that was actually audible.
func _resume_exterior_ambience_player() -> void:
	if not is_instance_valid(_exterior_ambience_player):
		return
	if _exterior_ambience_player.playing:
		return
	_exterior_ambience_player.volume_db = _ambience_volume_db(_exterior_ambience_amplitude)
	_exterior_ambience_player.play()


## Per-frame fade ramp, driven by this node's own (pausable) processing: moves
## the amplitude toward the current target at the configured fade rate — from
## wherever it currently is, so a reversal is clean — writes the level, and
## stops the player once a completed fade-out reaches silence (never left
## looping silently in the background). While the tree is paused this update
## freezes while the player itself is PROCESS_MODE_ALWAYS: the ambience keeps
## sounding — it does not stop or restart — and the fade resumes from the same
## amplitude after unpausing.
func _update_exterior_ambience(delta: float) -> void:
	if not is_instance_valid(_exterior_ambience_player):
		return
	var target: float = 1.0 if _exterior_ambience_on else 0.0
	# Exact comparison, deliberately: is_equal_approx would stop the ramp an
	# epsilon short of its target, and a fade-out frozen just above zero would
	# leave the player running silently forever (its stop() is keyed on the
	# amplitude reaching exactly 0). move_toward lands exactly on the target.
	if _exterior_ambience_amplitude == target:
		return
	var fade_sec: float = (
		exterior_ambience_fade_in_sec if target > _exterior_ambience_amplitude
		else exterior_ambience_fade_out_sec
	)
	_exterior_ambience_amplitude = move_toward(_exterior_ambience_amplitude, target, delta / maxf(fade_sec, 0.01))
	_exterior_ambience_player.volume_db = _ambience_volume_db(_exterior_ambience_amplitude)
	if _exterior_ambience_amplitude <= 0.0 and not _exterior_ambience_on:
		_exterior_ambience_player.stop()


## The player's level for a fade amplitude: the authored level scaled by the
## amplitude, floored at hard silence.
func _ambience_volume_db(amplitude: float) -> float:
	if amplitude <= 0.0:
		return AMBIENCE_SILENCE_DB
	return maxf(exterior_ambience_volume_db + linear_to_db(amplitude), AMBIENCE_SILENCE_DB)


## The exterior loop must repeat seamlessly, so the stream's own loop is
## enabled — the ENGINE loops the source itself and no timer restarts playback
## (a timer restart is what would leave a gap). Applied to a copy when the
## imported setting differs, so the imported resource and its .import settings
## stay untouched.
func _prepare_exterior_ambience_stream() -> void:
	if not is_instance_valid(_exterior_ambience_player):
		return
	var stream: AudioStream = _exterior_ambience_player.stream
	if stream == null:
		return
	var current: Variant = stream.get("loop")
	if not (current is bool):
		push_error("AudioManager: the exterior ambience stream does not expose a 'loop' property; it cannot be made seamless.")
		return
	if bool(current):
		return
	var copy: AudioStream = stream.duplicate() as AudioStream
	if copy == null:
		return
	copy.set("loop", true)
	_exterior_ambience_player.stream = copy


# -----------------------------------------------------------------------------
# Internal helpers.
# -----------------------------------------------------------------------------
func _get_player(node_path: String) -> AudioStreamPlayer:
	var node: Node = get_node_or_null(NodePath(node_path))
	if node == null:
		push_error("AudioManager: Required AudioStreamPlayer '%s' is missing." % node_path)
		return null
	if not node is AudioStreamPlayer:
		push_error("AudioManager: '%s' must be an AudioStreamPlayer." % node_path)
		return null
	return node as AudioStreamPlayer


func _assign_registered_stream(
	player: AudioStreamPlayer,
	sound_id: StringName,
	bus_name: StringName
) -> void:
	if not is_instance_valid(player):
		return
	var stream: Variant = SOUND_LIBRARY.get(sound_id, null)
	if not stream is AudioStream:
		push_error("AudioManager: No registered AudioStream for '%s'." % String(sound_id))
		return
	player.stream = stream as AudioStream
	_set_player_bus(player, bus_name)


func _set_player_bus(player: AudioStreamPlayer, bus_name: StringName) -> void:
	if not is_instance_valid(player):
		return
	if AudioServer.get_bus_index(bus_name) == -1:
		push_error("AudioManager: Audio bus '%s' is missing." % String(bus_name))
		player.bus = MASTER_BUS
		return
	player.bus = bus_name


func _validate_bus(bus_name: StringName) -> void:
	if AudioServer.get_bus_index(bus_name) == -1:
		push_error("AudioManager: Required audio bus '%s' is missing." % String(bus_name))


func _play_player(player: AudioStreamPlayer) -> void:
	if not is_instance_valid(player):
		return
	if player.stream == null:
		push_warning("AudioManager: Requested sound has no AudioStream assigned.")
		return
	player.play()


func _set_bus_volume(bus_name: StringName, linear_value: float) -> void:
	var bus_index: int = AudioServer.get_bus_index(bus_name)
	if bus_index == -1:
		push_warning("AudioManager: Cannot set volume; bus '%s' does not exist." % String(bus_name))
		return

	var safe_linear_value: float = clampf(linear_value, 0.0, 1.0)
	var volume_db: float = linear_to_db(safe_linear_value) if safe_linear_value > 0.0 else -80.0
	AudioServer.set_bus_volume_db(bus_index, volume_db)


func _apply_volumes_from_settings() -> void:
	if not is_instance_valid(SettingsManager):
		return
	if SettingsManager.has_method("get_master_volume"):
		update_master_volume(float(SettingsManager.get_master_volume()))
	if SettingsManager.has_method("get_sfx_volume"):
		update_sfx_volume(float(SettingsManager.get_sfx_volume()))
