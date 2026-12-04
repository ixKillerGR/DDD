class_name CutscenePresentation
extends Control

## CutscenePresentation — THE VEIL's reusable cinematic illustration player.
##
## Presentation vs. content: this scene owns HOW a cutscene is presented
## (illustration playback through an AnimatedSprite2D, typewriter narration,
## the configurable reading holds, the writing sound, the ink transitions
## between illustrations). WHAT is presented — the illustrations, the
## narration text and the timings — is supplied as a CutsceneData resource
## by the calling cutscene scene. Future cutscenes reuse this node unchanged
## with a different CutsceneData.
##
## One shot's contract:
##   shot begins -> typewriter reveal (+ writing sound) -> sound stops ->
##   reading hold -> label clears -> next shot or slide. The reading hold
##   always starts AFTER the reveal completed, and nothing can skip it:
##   this presentation reads no input at all.
##
## Every slide — the first one too — goes through TransitionScreen's cutscene
## transition pair (cutscene_cover() -> swap while covered ->
## cutscene_reveal()), so an illustration is never replaced abruptly (a first
## slide can never pop in) and the ink overlay can never be left standing.
## A slide's narration may only begin once the pair has SETTLED — including a
## pair an earlier run left in flight (see _transition_to_slide) — so a
## restarted run can never reveal narration, or start the writing sound, under
## the still-covered screen.
##
## SINGLE-PRESENTATION OWNERSHIP: this scene acquires the cutscene system
## through TransitionScreen before starting and releases it when the run ends,
## stops, is destroyed, or its in-flight pair settles. While another
## presentation owns the system, start() is rejected with StartResult.BUSY and
## this scene touches nothing: no illustration, no narration, no audio, no
## overlay.
##
## CLOCK AND PAUSE: every wait in this file is tree-pausable (timers use
## process_always = false, tweens are node-bound), and AudioStreamPlayer
## pauses and resumes its own playback with the tree (engine behavior,
## verified: stream_paused reads true and playing reads false while paused),
## so a paused tree freezes the reveal, the writing sound, the reading hold
## and the slide transitions together and they resume together. The
## presentation itself keeps the default pausable process mode: it is part of
## the cutscene, not of the transition safety net. The one extra guard is a
## reveal that STARTS while the tree is already paused (see _start_writing).
##
## CUTSCENE AUDIO TIMELINE: the CutsceneData's audio cues (CutsceneAudioCue)
## play on an ABSOLUTE timeline whose origin is the first illustration
## transition of the run. The timeline is an accumulated elapsed-time clock
## advanced by _process (never a chain of waits, so cue times cannot drift),
## and it freezes with the paused tree exactly like every other cutscene
## clock. A cue with a negative start is a PRE-ROLL cue: the presentation
## starts it immediately and waits the most negative offset BEFORE the first
## transition, so the origin is always the real first cutscene_cover(). Cue
## players are created for the run under Audio/Cues, always on the Master bus
## (cutscene audio is master-routed by design), and are stopped and freed
## when their cue ends, on stop(), on teardown, or on a restart. A rejected
## (BUSY) or failed (INVALID_DATA) run arms nothing. The timeline keeps
## running when the illustration run completes, so a cue that legitimately
## spans a host's ending (the introduction's ambience runs under the title
## card) finishes cleanly; stop() and teardown stop every cue instantly —
## the same policy as the writing sound.
##
## ILLUSTRATION MOVEMENT: each slide has a data-driven move from its cover-fit
## baseline to a restrained zoom/pan endpoint. It continues across that
## slide's narration shots, never loops, and resets under the next transition
## cover. One node-bound tween owns both scale and position.
##
## RUN GENERATION: start() takes a generation token and every resume point of
## that run verifies it; stop() (or a newer start()) invalidates older
## coroutines, so stop()-then-start() can never leave two runs writing to the
## same label, sound or slide state.
##
## COMPLETION CONTRACT: start() returns a StartResult. presentation_finished is
## emitted for every ACCEPTED run — completed (COMPLETED) or ended early
## because the content was invalid (INVALID_DATA; reported loudly through
## push_error, with no partial presentation). A run rejected as BUSY (already
## running, or owned by another presentation) touches nothing and emits
## nothing; an interrupted run (stop(), or a newer start()) emits nothing and
## resolves its own start() with CANCELLED. A caller that awaits start()'s
## result is therefore never stranded, and presentation_finished keeps its
## exact-once meaning for accepted runs.

signal presentation_finished

## Outcome of start(). COMPLETED = ran to the end; CANCELLED = stop() (or a
## newer start()) ended it early; INVALID_DATA = the CutsceneData failed
## validation and nothing ran; BUSY = already running, or another presentation
## owns the cutscene system.
enum StartResult { COMPLETED, CANCELLED, INVALID_DATA, BUSY }

## Label fades around each shot (the reveal itself is the typewriter tween).
const LABEL_FADE_IN_SEC := 0.18
const LABEL_FADE_OUT_SEC := 0.2
## Fallbacks used when CutsceneData leaves a timing unset.
const DEFAULT_READING_DURATION_SEC := 7.0
const DEFAULT_TYPEWRITER_SEC_PER_CHAR := 0.032
## Smallest reveal duration a shot may use (a degenerate timing must never
## flash a shot in and out within the same frame).
const MIN_REVEAL_SEC := 0.05
## Soft landing for the writing sound when a reveal ends: a very short
## volume ramp avoids a click on the cut sample without being audible as a
## fade. stop() and teardown keep the instant hard stop.
const WRITING_STOP_FADE_SEC := 0.07
const WRITING_STOP_FADE_DB := -40.0

## Cutscene audio cues (CutsceneAudioCue): cue players live under Audio/Cues
## and always play on the Master bus — cutscene audio is master-routed by
## design (see Info/CutsceneSystem.md).
const CUE_BUS: StringName = &"Master"
## Hard-silence floor for cue fades (volume_db has no -inf).
const CUE_MIN_DB := -80.0

@export var data: CutsceneData

@onready var illustration: AnimatedSprite2D = $Illustration
@onready var atmosphere: ColorRect = $Atmosphere
@onready var atmospheric_dust: Control = $AtmosphericDust
@onready var shot_label: Label = $Narration/ShotLabel
@onready var writing_player: AudioStreamPlayer = $Audio/Writing
@onready var _cue_container: Node = $Audio/Cues

var _running: bool = false
var _slide_index: int = -1
var _shot_index: int = -1
var _shot_reveal_active: bool = false
var _cutscene_screen: Node = null
var _label_tween: Tween
var _reveal_tween: Tween
## Run-generation token: start() captures the current value and every resume
## point of that run compares it, so stop() (or a newer start()) makes stale
## coroutines exit instead of racing the current run.
var _run_generation: int = 0
var _writing_base_db: float = 0.0
var _writing_stop_tween: Tween
## One slide-owned movement tween, killed and rebuilt per slide or resize.
var _movement_tween: Tween
var _active_slide: CutsceneSlide
## Audio-timeline state (see the header). The clock is advanced by _process
## and the schedule is a flat list of per-cue runtimes, so nothing can drift
## or accumulate between runs.
var _cue_timeline_active: bool = false
var _cue_elapsed: float = 0.0
var _cue_preroll_sec: float = 0.0
var _cue_runtimes: Array = []


func _ready() -> void:
	# The illustration must keep covering the viewport when the window or
	# the stretch canvas changes size.
	get_viewport().size_changed.connect(_resize_illustration)
	shot_label.text = ""
	shot_label.modulate.a = 0.0
	illustration.visible = false
	if writing_player != null:
		_writing_base_db = writing_player.volume_db
		writing_player.finished.connect(_on_writing_finished)


## Advances the cutscene audio timeline's clock. Deliberately the ONLY driver
## of cue scheduling and cue fades: an accumulated per-frame delta cannot
## drift (unlike chained waits), and because a paused tree skips this method
## the whole audio timeline — scheduling AND fades — freezes with the rest of
## the cutscene and resumes together with it (the cue players pause with the
## tree in the same way).
func _process(delta: float) -> void:
	if not _cue_timeline_active:
		return
	_cue_elapsed += delta
	_update_audio_timeline()


func _exit_tree() -> void:
	# The writing sound must never survive the presentation scene. This
	# instance is being destroyed, so it can no longer drive an in-flight
	# pair: force the overlay back to clear and give up ownership, or the ink
	# would be stranded over the screen forever. The audio timeline and the
	# illustration movement tween is stopped for the same reason: no cutscene sound or
	# tween may outlive the scene, and a stopped timeline cannot fire again.
	_running = false
	_run_generation += 1
	_stop_writing()
	_stop_audio_timeline()
	_kill_movement_tween()
	var screen: Node = _resolve_transition_screen()
	if screen == null:
		return
	# Only the live owner may reset or release: a non-owner must never touch
	# another presentation's overlay, and an already-released instance has
	# nothing to give back.
	if not (screen.has_method("cutscene_owner") and screen.cutscene_owner() == self):
		return
	if screen.has_method("is_cutscene_transitioning") and bool(screen.is_cutscene_transitioning()):
		if screen.has_method("cutscene_reset"):
			screen.cutscene_reset(self)
	if screen.has_method("release_cutscene"):
		screen.release_cutscene(self)


## True while a presentation run is in progress.
func is_running() -> bool:
	return _running


## The TransitionScreen autoload, resolved through the project's absolute
## node-path convention (never the AutoLoad identifier, so this scene also
## loads inside the --script test harnesses). Null when it is absent.
func _resolve_transition_screen() -> Node:
	return get_node_or_null("/root/TransitionScreen")


## Starts the presentation. Awaitable: `await presentation.start()` resolves
## with a StartResult when the whole sequence ends (completed, cancelled, or
## invalid content). BUSY is returned without touching anything when this
## instance is already running or another presentation owns the cutscene
## system.
func start() -> StartResult:
	if _running:
		push_error("CutscenePresentation: start() called while a presentation is already running; ignored.")
		return StartResult.BUSY
	if not _validate_data():
		# Nothing was started (see _validate_data): stop anything stray,
		# release ownership if somehow held, report through the completion
		# signal a caller may be awaiting, and tell the caller why.
		_stop_writing()
		var stale_screen: Node = _resolve_transition_screen()
		if stale_screen != null and stale_screen.has_method("release_cutscene"):
			stale_screen.release_cutscene(self)
		presentation_finished.emit()
		return StartResult.INVALID_DATA

	var screen: Node = _resolve_transition_screen()
	# Only one presentation may own the cutscene system. Rejection is clean:
	# nothing below this point runs, so no illustration, narration, audio or
	# overlay is touched.
	if screen != null and screen.has_method("acquire_cutscene"):
		if not bool(screen.acquire_cutscene(self)):
			push_error("CutscenePresentation: start() rejected — another presentation owns the cutscene system.")
			return StartResult.BUSY
	_cutscene_screen = screen

	_running = true
	_run_generation += 1
	var generation: int = _run_generation
	atmosphere.visible = true
	atmospheric_dust.visible = true
	illustration.sprite_frames = data.sprite_frames

	# The audio timeline is armed only now (a rejected or invalid run never
	# reaches this point, so it arms nothing), and its pre-roll is awaited
	# BEFORE the first transition: cues with a negative start play during the
	# pre-roll and the first cutscene_cover() then defines the timeline
	# origin t = 0 exactly.
	_arm_audio_timeline()
	if _cue_preroll_sec > 0.0:
		await _await_audio_timeline_elapsed(_cue_preroll_sec)
		if not _is_current_run(generation):
			return StartResult.CANCELLED

	for index in data.slides.size():
		var slide: CutsceneSlide = data.slides[index]
		_slide_index = index
		# Every slide — the first one too — arrives through the cutscene
		# transition pair, so the illustration never pops in. This returns
		# only once the screen has settled, so narration never types under ink.
		await _transition_to_slide(slide, generation)
		if not _is_current_run(generation):
			return StartResult.CANCELLED

		for shot_index in slide.shots.size():
			_shot_index = shot_index
			await _play_shot(slide.shots[shot_index], generation)
			if not _is_current_run(generation):
				return StartResult.CANCELLED

	if not _is_current_run(generation):
		return StartResult.CANCELLED
	_running = false
	_release_cutscene_ownership()
	presentation_finished.emit()
	return StartResult.COMPLETED


## Stops an in-flight presentation: tweens killed, writing sound stopped,
## illustration and narration cleared. An interrupted run does NOT emit
## presentation_finished. Safe to call at any time. Ownership is released —
## or, when this presentation's pair is still in flight, held until it settles
## — so a later start() (on this instance or another) can proceed, and the
## in-flight pair is left to complete rather than being cancelled from under a
## restart.
func stop() -> void:
	_running = false
	# Invalidate every coroutine of the stopped run: they resume on their
	# pending awaits, see the generation mismatch and exit without touching
	# the next run or emitting presentation_finished.
	_run_generation += 1
	_shot_reveal_active = false
	_kill_label_tween()
	_kill_reveal_tween()
	_kill_movement_tween()
	_stop_writing()
	_stop_audio_timeline()
	shot_label.text = ""
	shot_label.visible_ratio = 0.0
	shot_label.modulate.a = 0.0
	illustration.stop()
	illustration.visible = false
	atmosphere.visible = false
	atmospheric_dust.visible = false
	_release_cutscene_ownership()


## Hands the cutscene system back to TransitionScreen. A no-op when this
## instance holds no ownership; the release is deferred by TransitionScreen
## itself while this presentation's pair is still in flight.
func _release_cutscene_ownership() -> void:
	var screen: Node = _cutscene_screen
	if screen == null or not is_instance_valid(screen):
		return
	if screen.has_method("release_cutscene"):
		screen.release_cutscene(self)


## Clears the illustration and narration while the screen is covered by a
## cutscene transition — the move into darkness before a title card. The
## movement tween ends with the illustration it belonged to.
func clear_illustration() -> void:
	_kill_movement_tween()
	illustration.stop()
	illustration.visible = false
	atmosphere.visible = false
	atmospheric_dust.visible = false
	shot_label.text = ""
	shot_label.modulate.a = 0.0


# =============================================================================
# Sequence internals
# =============================================================================

## Brings one slide onto the screen through the cutscene transition pair and
## returns only once the screen has SETTLED (fully revealed or idle), so the
## caller may begin narration without ever typing under the ink.
##
## When an earlier run of THIS presentation left a pair in flight (stop() then
## an immediate start() during a cover or a reveal), that pair still has one
## owner and completes on its own; this run swaps its illustration under the
## existing coverage (so it never pops) and then WAITS for the pair to settle
## before returning — it never starts a second, overlapping pair.
func _transition_to_slide(slide: CutsceneSlide, generation: int) -> void:
	var screen: Node = _cutscene_screen
	if screen == null or not is_instance_valid(screen):
		screen = _resolve_transition_screen()
		_cutscene_screen = screen
	if (
		screen == null
		or not screen.has_method("cutscene_cover")
		or not screen.has_method("cutscene_reveal")
	):
		push_error("CutscenePresentation: the TransitionScreen cutscene transition API is unavailable; replacing the illustration directly.")
		_show_slide(slide)
		return

	# An in-flight pair (from an earlier run of this presentation) is ours to
	# wait on: swap under its coverage, then let it settle before any
	# narration. This is the fix for the stop()->start()-during-cover race.
	if screen.has_method("is_cutscene_transitioning") and bool(screen.is_cutscene_transitioning()):
		_show_slide(slide)
		if screen.has_method("cutscene_wait_settled"):
			await screen.cutscene_wait_settled()
		return

	# One swipe per incoming-illustration transition, played at the moment the
	# transition begins (its cover). Never on the reveal — that would play it
	# twice for one transition — never for an adopted in-flight pair above
	# (its own transition already played it) and never for the degraded
	# no-transition fallback (that is not an illustration transition).
	_play_image_swipe()
	await screen.cutscene_cover(self)
	# The swap happens while the screen is fully covered. Even when the run
	# was stopped meanwhile the reveal below still runs, so the ink overlay
	# can never remain over the screen.
	if _is_current_run(generation):
		_show_slide(slide)
	# Reveal only the pair this cover actually completed. A reset that
	# superseded this cover (a freed teardown) leaves the overlay idle, and a
	# later run may already be revealing — revealing again would be a misuse.
	if screen.has_method("is_cutscene_covered") and bool(screen.is_cutscene_covered()):
		await screen.cutscene_reveal(self)


func _play_shot(text: String, generation: int) -> void:
	if not _is_current_run(generation):
		return

	# The label always lays out the complete text (line breaks come from the
	# data); visible_ratio only reveals glyphs at their final laid-out
	# positions, so the typewriter can never reflow the text while it types.
	shot_label.text = text
	shot_label.visible_ratio = 0.0
	shot_label.modulate.a = 0.0
	_kill_label_tween()
	_label_tween = create_tween()
	_label_tween.tween_property(shot_label, "modulate:a", 1.0, LABEL_FADE_IN_SEC)\
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)

	_start_writing()

	var reveal_sec: float = maxf(text.length() * _typewriter_sec_per_char(), MIN_REVEAL_SEC)
	_kill_reveal_tween()
	_reveal_tween = create_tween()
	_reveal_tween.tween_property(shot_label, "visible_ratio", 1.0, reveal_sec)\
		.set_trans(Tween.TRANS_LINEAR)

	# The awaited clock is a pausable timer, not the tween: stop() kills the
	# tween mid-reveal (a killed tween would strand this coroutine forever),
	# while the timer shares the cutscene's pause clock — a paused tree
	# freezes the tween and this wait together and resumes both together.
	await get_tree().create_timer(reveal_sec, false).timeout
	if not _is_current_run(generation):
		return
	# The writing sound accompanies exactly the reveal and stops here (a very
	# short ramp avoids a click on the cut clip).
	_stop_writing(true)

	# The reading hold begins only now — after the whole shot is visible.
	await get_tree().create_timer(_reading_duration_sec(), false).timeout
	if not _is_current_run(generation):
		return

	_kill_label_tween()
	_label_tween = create_tween()
	_label_tween.tween_property(shot_label, "modulate:a", 0.0, LABEL_FADE_OUT_SEC)\
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	await get_tree().create_timer(LABEL_FADE_OUT_SEC, false).timeout


func _show_slide(slide: CutsceneSlide) -> void:
	_active_slide = slide
	atmosphere.visible = true
	atmospheric_dust.visible = true
	atmospheric_dust.set("effect_strength", slide.atmosphere_strength)
	if atmosphere.material is ShaderMaterial:
		var atmosphere_shader: ShaderMaterial = atmosphere.material as ShaderMaterial
		atmosphere_shader.set_shader_parameter("atmosphere_strength", slide.atmosphere_strength)
		atmosphere_shader.set_shader_parameter("atmosphere_tint", slide.atmosphere_tint)
	illustration.visible = true
	illustration.animation = slide.animation
	illustration.play()
	_resize_illustration()


## Recomputes the cover-fit baseline, then starts the current slide's one
## zoom/pan tween. Killing the old tween first prevents stale transforms or
## accumulated drift after a slide change or viewport resize.
func _resize_illustration() -> void:
	_kill_movement_tween()
	if illustration.sprite_frames == null:
		return
	var frame_texture: Texture2D = illustration.sprite_frames.get_frame_texture(illustration.animation, 0)
	if frame_texture == null:
		return
	var viewport_size: Vector2 = get_viewport_rect().size
	if viewport_size.x <= 0.0 or viewport_size.y <= 0.0:
		return
	illustration.position = viewport_size * 0.5
	var texture_size := Vector2(float(frame_texture.get_width()), float(frame_texture.get_height()))
	if texture_size.x <= 0.0 or texture_size.y <= 0.0:
		return
	var cover_scale: float = maxf(viewport_size.x / texture_size.x, viewport_size.y / texture_size.y)
	illustration.scale = Vector2(cover_scale, cover_scale)
	_start_movement_tween(viewport_size, cover_scale, _active_slide)


# =============================================================================
# Writing sound
# =============================================================================

func _start_writing() -> void:
	if writing_player == null or writing_player.stream == null:
		return
	_shot_reveal_active = true
	_kill_writing_stop_tween()
	# One player only, restarted per shot: copies of the writing sound can
	# never overlap. The volume is always restored before playing.
	writing_player.stop()
	writing_player.volume_db = _writing_base_db
	writing_player.play()
	if get_tree() != null and get_tree().paused:
		# Edge: a reveal that STARTS while the tree is already paused (the
		# engine's automatic pause applies on the pause transition, not to a
		# fresh play()). The sound belongs to the reveal, so it waits paused
		# with it.
		writing_player.stream_paused = true


## Stops the writing sound. soft = true ends a normally completed reveal with
## a very short volume ramp (no click on the cut sample); every other path
## (stop(), teardown, restart) stops instantly.
func _stop_writing(soft: bool = false) -> void:
	_shot_reveal_active = false
	if writing_player == null:
		return
	writing_player.stream_paused = false
	if not writing_player.playing:
		return
	if soft:
		_kill_writing_stop_tween()
		_writing_stop_tween = create_tween()
		_writing_stop_tween.tween_property(
			writing_player, "volume_db", WRITING_STOP_FADE_DB, WRITING_STOP_FADE_SEC
		).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
		_writing_stop_tween.tween_callback(_on_writing_stop_fade_finished)
		return
	_kill_writing_stop_tween()
	writing_player.stop()
	writing_player.volume_db = _writing_base_db


func _on_writing_stop_fade_finished() -> void:
	if writing_player == null:
		return
	writing_player.stop()
	writing_player.volume_db = _writing_base_db


## If a future reveal is longer than writing.ogg itself, the clip is
## retriggered when it ends so the sound stays audible for the whole reveal
## (the same single player is reused, so overlap is impossible).
func _on_writing_finished() -> void:
	if _shot_reveal_active and _running and writing_player != null:
		writing_player.play()


# =============================================================================
# Cutscene audio timeline (CutsceneAudioCue)
#
# The cues of the current run, scheduled on the absolute cutscene timeline
# (origin = the first illustration transition) and driven by the elapsed
# clock in _process. One AudioStreamPlayer per cue instance lives under
# Audio/Cues while that cue plays; it is stopped and freed when the cue ends,
# so players can never accumulate, and stop()/teardown clear the whole list.
# =============================================================================

## One cue of the current run and its runtime state. An inner class, so the
## schedule is a flat list without any manager object.
class _CueRuntime extends RefCounted:
	var cue: CutsceneAudioCue = null
	var index: int = -1
	var start_elapsed: float = 0.0
	var end_elapsed: float = 0.0
	var has_end: bool = false
	var player: AudioStreamPlayer = null
	var done: bool = false


## Arms the run's audio timeline: any leftover cue players from an earlier run
## are stopped and freed first (a restart never doubles audio), the pre-roll
## is derived from the most negative cue start, and cues already due at
## elapsed 0 (the pre-roll cues) start in this frame — exactly the pre-roll
## before the first transition, never at the transition itself.
func _arm_audio_timeline() -> void:
	_stop_audio_timeline()
	if data == null or data.audio_cues.is_empty() or _cue_container == null:
		return
	var earliest: float = 0.0
	for cue: CutsceneAudioCue in data.audio_cues:
		if cue.start_sec < earliest:
			earliest = cue.start_sec
	_cue_preroll_sec = maxf(0.0, -earliest)
	var index: int = 0
	for cue: CutsceneAudioCue in data.audio_cues:
		var runtime := _CueRuntime.new()
		runtime.cue = cue
		runtime.index = index
		runtime.start_elapsed = _cue_preroll_sec + cue.start_sec
		runtime.has_end = cue.end_sec > cue.start_sec
		runtime.end_elapsed = _cue_preroll_sec + cue.end_sec
		_cue_runtimes.append(runtime)
		index += 1
	_cue_elapsed = 0.0
	_cue_timeline_active = true
	_update_audio_timeline()


## Waits until the timeline's elapsed clock reaches `target`. Polls process
## frames (which pass even while paused) against the same pausable clock the
## cues are scheduled on, so the pre-roll can never fall out of step with the
## cue times; a stopped timeline (stop() during the pre-roll) ends the wait
## immediately and the caller's run-generation guard cancels the run.
func _await_audio_timeline_elapsed(target: float) -> void:
	while _cue_timeline_active and _cue_elapsed < target:
		await get_tree().process_frame


## Advances every cue: starts the ones that are due, drives their fade-in /
## fade-out volumes from the timeline clock, stops the ones whose scheduled
## end arrived, and deactivates the timeline when no cue is left.
func _update_audio_timeline() -> void:
	var remaining: bool = false
	for runtime: _CueRuntime in _cue_runtimes:
		if runtime.done:
			continue
		if runtime.player == null:
			if _cue_elapsed + 0.0001 >= runtime.start_elapsed:
				_start_cue(runtime)
			else:
				remaining = true
				continue
		if runtime.player == null:
			continue
		_apply_cue_volume(runtime)
		if runtime.has_end and _cue_elapsed >= runtime.end_elapsed:
			_finish_cue(runtime)
			continue
		remaining = true
	if not remaining:
		# Every cue finished (or was skipped): the schedule is over. Players
		# were already freed per cue; only the schedule state is cleared here.
		_cue_timeline_active = false
		_cue_runtimes.clear()
		_cue_elapsed = 0.0


## Creates and starts the player of one due cue. The player is created for
## this run only (never reused across runs, never duplicated), plays on the
## Master bus, and starts at the correct point of its fade (silence for a
## fade-in cue), so starting it can never click.
func _start_cue(runtime: _CueRuntime) -> void:
	var cue: CutsceneAudioCue = runtime.cue
	var stream: AudioStream = _cue_stream(cue)
	if stream == null:
		push_error("CutscenePresentation: audio cue %d has no AudioStream; the cue is skipped." % runtime.index)
		runtime.done = true
		return
	var player := AudioStreamPlayer.new()
	player.name = "Cue%d" % runtime.index
	player.bus = CUE_BUS
	player.stream = stream
	player.volume_db = _cue_db(cue.volume_db, 0.0 if cue.fade_in_sec > 0.0 else 1.0)
	_cue_container.add_child(player)
	player.finished.connect(_on_cue_player_finished.bind(runtime))
	runtime.player = player
	player.play()
	if get_tree() != null and get_tree().paused:
		# Edge (the same the writing sound guards): a cue whose moment arrives
		# while the tree is already paused must wait paused with it — the
		# engine's automatic pause applies on the pause transition, not to a
		# fresh play().
		player.stream_paused = true


## The cue's stream with the cue's loop permission applied. The imported
## resource is never modified: a mismatch is resolved on a copy (a shallow
## duplicate, so the decoded audio is shared, not duplicated), and two cues
## using the same file with different loop settings cannot interfere.
func _cue_stream(cue: CutsceneAudioCue) -> AudioStream:
	var stream: AudioStream = cue.stream
	if stream == null:
		return null
	var current: Variant = stream.get("loop")
	if not (current is bool):
		return stream
	if bool(current) == cue.loop:
		return stream
	var copy: AudioStream = stream.duplicate() as AudioStream
	if copy == null:
		return stream
	copy.set("loop", cue.loop)
	return copy


## Applies a cue's fade-in / fade-out volume for the current elapsed time.
## Fades are amplitude-linear ramps driven by the timeline clock itself, so
## they cannot click, overshoot, or fall out of step when the tree pauses.
func _apply_cue_volume(runtime: _CueRuntime) -> void:
	var cue: CutsceneAudioCue = runtime.cue
	var amplitude: float = 1.0
	if cue.fade_in_sec > 0.0:
		amplitude = minf(amplitude, clampf((_cue_elapsed - runtime.start_elapsed) / cue.fade_in_sec, 0.0, 1.0))
	if runtime.has_end and cue.fade_out_sec > 0.0:
		amplitude = minf(amplitude, clampf((runtime.end_elapsed - _cue_elapsed) / cue.fade_out_sec, 0.0, 1.0))
	runtime.player.volume_db = _cue_db(cue.volume_db, amplitude)


## A cue's playback level for a fade amplitude: the authored level scaled by
## the amplitude, floored at hard silence.
func _cue_db(base_db: float, amplitude: float) -> float:
	if amplitude <= 0.0:
		return CUE_MIN_DB
	return maxf(base_db + linear_to_db(amplitude), CUE_MIN_DB)


## A non-looping stream reaching its natural end means the cue is over: its
## player is stopped and freed. Looping streams never finish while playing.
func _on_cue_player_finished(runtime: _CueRuntime) -> void:
	if runtime.done:
		return
	_finish_cue(runtime)


func _finish_cue(runtime: _CueRuntime) -> void:
	if runtime.player != null and is_instance_valid(runtime.player):
		runtime.player.stop()
		runtime.player.queue_free()
	runtime.player = null
	runtime.done = true


## Stops and frees the whole audio timeline: used by stop(), by a restart (the
## arming of a new run) and by teardown, and also when the last cue of a run
## finished naturally. Cue players are stopped INSTANTLY here — interruption
## and teardown never fade, the same policy as the writing sound. Nothing may
## survive under Audio/Cues.
func _stop_audio_timeline() -> void:
	_cue_timeline_active = false
	_cue_elapsed = 0.0
	_cue_preroll_sec = 0.0
	for runtime: _CueRuntime in _cue_runtimes:
		if runtime.player != null and is_instance_valid(runtime.player):
			runtime.player.stop()
			runtime.player.queue_free()
		runtime.player = null
		runtime.done = true
	_cue_runtimes.clear()
	if _cue_container == null:
		return
	for child in _cue_container.get_children():
		if child is AudioStreamPlayer:
			var stray: AudioStreamPlayer = child
			stray.stop()
			stray.queue_free()


## Plays the global image-swipe sound through the existing AudioManager
## (AudioManager owns the player; it is Master-routed like all cutscene
## audio). The presentation — never TransitionScreen, never a menu button —
## decides when: exactly once per incoming-illustration transition, at the
## moment that transition's cover begins. A missing AudioManager is a silent
## no-op, so the presentation also runs in harnesses without the autoload.
func _play_image_swipe() -> void:
	var audio_manager: Node = get_node_or_null("/root/AudioManager")
	if audio_manager == null or not audio_manager.has_method("play_image_swipe"):
		return
	audio_manager.play_image_swipe()


# =============================================================================
# Illustration movement (a reusable presentation feature)
#
# Each slide moves once from its cover-fit baseline to its authored endpoint.
# Pan is capped against the overscan created by zoom, including during the
# tween, so no uncovered edges can appear at an intermediate frame.
# =============================================================================

func _start_movement_tween(viewport_size: Vector2, base_scale: float, slide: CutsceneSlide) -> void:
	if not is_inside_tree() or slide == null:
		return
	var zoom: float = clampf(slide.movement_zoom, 0.0, 0.0125)
	var pan := Vector2(
		clampf(slide.movement_pan.x, -zoom * 0.5, zoom * 0.5),
		clampf(slide.movement_pan.y, -zoom * 0.5, zoom * 0.5)
	)
	var atmosphere := get_node_or_null("Atmosphere") as ColorRect
	if atmosphere != null and atmosphere.material is ShaderMaterial:
		(atmosphere.material as ShaderMaterial).set_shader_parameter("atmosphere_strength", slide.atmosphere_strength)
	_movement_tween = create_tween()
	_movement_tween.set_parallel(true)
	_movement_tween.tween_property(illustration, "scale", Vector2.ONE * base_scale * (1.0 + zoom), slide.movement_duration_sec)\
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_movement_tween.tween_property(illustration, "position", viewport_size * (Vector2(0.5, 0.5) + pan), slide.movement_duration_sec)\
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


func _kill_movement_tween() -> void:
	if _movement_tween != null and _movement_tween.is_valid():
		_movement_tween.kill()


# =============================================================================
# Data helpers and guards
# =============================================================================

## Validates the whole CutsceneData BEFORE anything starts. Any problem is
## reported with its exact location and returns false, so start() never begins
## a partial presentation over broken content. The checks mirror what the run
## loop needs: a SpriteFrames with real textures, at least one slide, and every
## slide naming an existing non-empty animation and carrying one or two
## non-empty narration shots.
func _validate_data() -> bool:
	if data == null:
		push_error("CutscenePresentation: no CutsceneData assigned; nothing to present.")
		return false
	if data.sprite_frames == null:
		push_error("CutscenePresentation: the CutsceneData has no SpriteFrames; nothing to present.")
		return false
	if data.slides.is_empty():
		push_error("CutscenePresentation: the CutsceneData has no slides; nothing to present.")
		return false
	if not is_finite(data.reading_duration_sec) or data.reading_duration_sec < 0.0:
		push_error(
			"CutscenePresentation: reading_duration_sec must be finite and non-negative (got %s)." % data.reading_duration_sec
		)
		return false
	if not is_finite(data.typewriter_sec_per_char):
		push_error(
			"CutscenePresentation: typewriter_sec_per_char must be finite (got %s)." % data.typewriter_sec_per_char
		)
		return false
	for index in data.slides.size():
		var slide: CutsceneSlide = data.slides[index]
		if slide == null:
			push_error("CutscenePresentation: slide %d is null." % index)
			return false
		if (
			not is_finite(slide.movement_zoom)
			or slide.movement_zoom < 0.0
			or slide.movement_zoom > 0.0125
			or not is_finite(slide.movement_pan.x)
			or not is_finite(slide.movement_pan.y)
			or not is_finite(slide.movement_duration_sec)
			or slide.movement_duration_sec <= 0.0
			or not is_finite(slide.atmosphere_strength)
			or slide.atmosphere_strength < 0.0
			or slide.atmosphere_strength > 1.0
			or not is_finite(slide.atmosphere_tint.r)
			or not is_finite(slide.atmosphere_tint.g)
			or not is_finite(slide.atmosphere_tint.b)
			or not is_finite(slide.atmosphere_tint.a)
			or slide.atmosphere_tint.r < 0.0
			or slide.atmosphere_tint.r > 1.0
			or slide.atmosphere_tint.g < 0.0
			or slide.atmosphere_tint.g > 1.0
			or slide.atmosphere_tint.b < 0.0
			or slide.atmosphere_tint.b > 1.0
			or slide.atmosphere_tint.a < 0.0
			or slide.atmosphere_tint.a > 1.0
		):
			push_error("CutscenePresentation: slide %d has invalid movement or atmosphere settings." % index)
			return false
		if slide.animation == &"":
			push_error("CutscenePresentation: slide %d has no animation name." % index)
			return false
		if not data.sprite_frames.has_animation(slide.animation):
			push_error(
				"CutscenePresentation: slide %d names animation '%s', which is not in the SpriteFrames." % [index, slide.animation]
			)
			return false
		if data.sprite_frames.get_frame_count(slide.animation) <= 0:
			push_error(
				"CutscenePresentation: animation '%s' (slide %d) has no frames." % [slide.animation, index]
			)
			return false
		if data.sprite_frames.get_frame_texture(slide.animation, 0) == null:
			push_error(
				"CutscenePresentation: animation '%s' (slide %d) frame 0 has no texture." % [slide.animation, index]
			)
			return false
		if slide.shots.is_empty() or slide.shots.size() > 2:
			push_error(
				"CutscenePresentation: slide %d must carry one or two narration shots (got %d)." % [index, slide.shots.size()]
			)
			return false
		for shot_index in slide.shots.size():
			if slide.shots[shot_index].strip_edges().is_empty():
				push_error("CutscenePresentation: slide %d shot %d is empty." % [index, shot_index])
				return false
	for index in data.audio_cues.size():
		var cue: CutsceneAudioCue = data.audio_cues[index]
		if cue == null:
			push_error("CutscenePresentation: audio cue %d is null." % index)
			return false
		if cue.stream == null:
			push_error("CutscenePresentation: audio cue %d has no AudioStream." % index)
			return false
		if (
			not is_finite(cue.start_sec)
			or not is_finite(cue.volume_db)
			or not is_finite(cue.fade_in_sec)
			or not is_finite(cue.fade_out_sec)
			or not is_finite(cue.end_sec)
		):
			push_error("CutscenePresentation: audio cue %d has a non-finite time or level." % index)
			return false
		if cue.fade_in_sec < 0.0 or cue.fade_out_sec < 0.0:
			push_error("CutscenePresentation: audio cue %d has a negative fade duration." % index)
			return false
	return true


func _typewriter_sec_per_char() -> float:
	if data != null and data.typewriter_sec_per_char > 0.0:
		return data.typewriter_sec_per_char
	return DEFAULT_TYPEWRITER_SEC_PER_CHAR


func _reading_duration_sec() -> float:
	if data != null and data.reading_duration_sec >= 0.0:
		return data.reading_duration_sec
	return DEFAULT_READING_DURATION_SEC


func _kill_label_tween() -> void:
	if _label_tween != null and _label_tween.is_valid():
		_label_tween.kill()


func _kill_reveal_tween() -> void:
	if _reveal_tween != null and _reveal_tween.is_valid():
		_reveal_tween.kill()


func _kill_writing_stop_tween() -> void:
	if _writing_stop_tween != null and _writing_stop_tween.is_valid():
		_writing_stop_tween.kill()


## True while the given run generation is the presentation's current,
## running one.
func _is_current_run(generation: int) -> bool:
	return _running and generation == _run_generation
