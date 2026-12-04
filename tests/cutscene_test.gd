extends SceneTree

## cutscene_test.gd — verification harness for the reusable cutscene system,
## the introduction content and the TransitionScreen cutscene transition.
##
## SCOPE:
##   T1 — content integrity: the six illustrations load; the SpriteFrames
##        resource holds the six one-frame looping animations; the
##        CutsceneData resource carries the exact narration of the design
##        spec (verbatim strings, order, 1-2 shots per slide, 7 s reading
##        hold, 0.032 s/char typewriter).
##   T2 — presentation behaviour with a synthetic fast CutsceneData: shot
##        order, typewriter reveal through visible_ratio, the writing sound
##        starting with the reveal and stopping once the shot is revealed
##        (silent during the reading hold), the slide change running the
##        cutscene transition pair, presentation_finished exactly once, and
##        stop() interrupting cleanly without a completion signal.
##   T3 — the cutscene transition pair: clean cover/reveal cycle (state,
##        overlay visibility, shader progress); misuse refusals; the
##        gameplay fade regression cycle; mutual non-interference between
##        the two transition types.
##   T4 — introduction end-to-end with injected fast pacing: presentation ->
##        ink into darkness -> title card -> hand-off to game_root via
##        change_scene_to_file (with the completed reveal on the other side
##        and no leftover ink), plus the cursor-state bookkeeping.
##   T5 — pause semantics: one shared clock — the typewriter reveal, the
##        writing sound, the reading hold and the cutscene transition pair
##        all freeze while the tree is paused and resume together.
##   T6 — run-generation race: stop() followed by an immediate start(); the
##        stale run can never emit, play or advance the live one.
##   T7 — cover-phase interruption: stop()/start() across every phase
##        (early/late cover, revealing, reading hold, repeated, after
##        completion, and freeing the owner mid-transition). The restart must
##        WAIT for the in-flight pair to settle: no narration, no audio under
##        the cover, no stranded overlay, no permanent lock.
##   T8 — single-presentation ownership: concurrent instances (rejection),
##        recovery, cancellation, destruction and duplicate start.
##   T9 — resource integrity: the ONE authoritative SpriteFrames, slide
##        correspondence, frame/texture validity, no embedded duplicate; plus
##        the real title/subtitle content.
##   T10 — illustration cover-fit: two aspect ratios across three viewport
##        sizes (fully covers, aspect preserved, centred, exactly one axis
##        matched) and safe no-ops for null/empty SpriteFrames.
##   T11 — audio configuration and lifecycle: the OGG stream, Master bus,
##        single player, play-during-reveal / silent-hold, a non-vacuous
##        position advance, and stop/restart cleanliness.
##   T12 — cleanup and non-skippable: no input handler is declared and a storm
##        of keyboard/mouse/gamepad input cannot shorten the run; stop() leaves
##        audio, illustration, overlay, ownership and signals clean.
##   T13 — each of the six slides has a configured movement path
##        restrained zoom and pan; movement continues across narration,
##        remains covered, pauses, and stops cleanly.
##   T14 — cutscene audio cues: the introduction's six-cue table (paths,
##        times, volumes, fades, the derived pre-roll and the teardown-aligned
##        Amb2 end), then runtime behaviour on a synthetic timeline —
##        pre-roll before the first transition, absolute cue times, a smooth
##        fade-out to a scheduled end, whole-track cues never cut, overlap,
##        no restart on the illustration change, Master routing, pause/re-
##        sume of the timeline, the tail past the run, cleanup on stop() and
##        teardown, and BUSY/INVALID arming nothing.
##   T15 — the AudioManager image-swipe sound: Master-routed and silent at
##        rest; one play per incoming-illustration transition (first
##        included, never a second one for the reveal); gameplay fades and
##        raw covers/resets never trigger it.
##
## EXPECTED STDERR: the deliberate misuse checks push exactly NINE error
## lines and they are not failures:
##   T3 (5): reveal-without-cover, cover from a non-owner, duplicate cover,
##           fade_to_black during the pair, cover during a gameplay fade.
##   T8 (2): a second presentation's start() rejected as BUSY, and a duplicate
##           start() on a running instance.
##   T14 (2): an audio cue without a stream (data validation), and a BUSY
##           rejection while another presentation owns the system.
## Any other error line is a failure.
##
## HOW TO RUN
##   A. Standalone (recommended):
##        Godot --headless --script res://tests/cutscene_test.gd
##      Exit code 0 = all checks passed; 1 = at least one failure.
##   B. From a wrapping SceneTree script (used by automated agents):
##        var runner: Object = load("res://tests/cutscene_test.gd").new()
##        var failures: int = await runner.run_all(self)
##
## DATA SAFETY: _init() redirects application/config/name to a disposable
## user-data profile BEFORE the engine adds the autoloads. Scene paths are
## lazily loaded and autoloads are resolved through node lookups (the Godot
## 4.7 --script entry-script compile-order trap — see camera_mode_test.gd).

const ISOLATED_PROFILE := "HorrorCutsceneTest"

const GAME_ROOT_SCENE_PATH := "res://scenes/game/game_root.tscn"
const PRESENTATION_SCENE_PATH := "res://scenes/Cutscenes/cutscene_presentation.tscn"
const INTRODUCTION_SCENE_PATH := "res://scenes/Cutscenes/Introduction/introduction.tscn"
const FRAMES_PATH := "res://resources/Cutscenes/Introduction/introduction_frames.tres"
const DATA_PATH := "res://resources/Cutscenes/Introduction/introduction_data.tres"
const IMAGE_DIR := "res://Assets/Cutscenes/Introduction/Images"

const ILLUSTRATION_IDS: Array[String] = [
	"01_the_world_outside",
	"02_the_people_outside",
	"03_the_faces_on_the_page",
	"04_the_two_brothers",
	"05_someone_is_home",
	"06_the_doors",
]

var _tree: SceneTree
var _screen: Node
var _checks: int = 0
var _failures: int = 0

# T2 counters (members because GDScript lambdas capture locals by value).
var _finished_count: int = 0
var _stop_finished_count: int = 0

# T3 counters.
var _t_started: int = 0
var _t_black: int = 0
var _t_ended: int = 0


func _init() -> void:
	# Runs when the engine instantiates this main-loop script, BEFORE the
	# autoloads are added to the tree.
	ProjectSettings.set_setting("application/config/name", ISOLATED_PROFILE)


func _initialize() -> void:
	call_deferred("_main_loop_entry")


## Standalone entry (main-loop mode).
func _main_loop_entry() -> void:
	var watchdog := create_timer(240.0)
	watchdog.timeout.connect(func():
		push_error("cutscene_test: WATCHDOG fired — aborting")
		quit(3)
	)
	var failures: int = await run_all(self)
	var verdict: String = "PASS" if failures == 0 else "FAIL"
	print("== cutscene_test: ", verdict, " (", failures, " failures / ", _checks, " checks) ==")
	quit(1 if failures > 0 else 0)


## Wrapper entry. Returns the number of failed checks.
func run_all(tree: SceneTree) -> int:
	_tree = tree
	print("===== cutscene_test ", Time.get_datetime_string_from_system(), " =====")
	print("isolated user://: ", ProjectSettings.globalize_path("user://"))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://"))

	_check(
		ProjectSettings.globalize_path("user://").contains(ISOLATED_PROFILE),
		"bootstrap isolation: user:// is the disposable profile"
	)

	await _t1_content_integrity()
	await _t2_presentation_behaviour()
	await _t2b_stop_semantics()
	await _t3_cutscene_transition()
	await _t4_introduction_flow()
	await _t5_pause_semantics()
	await _t6_run_generation_race()
	await _t7_cover_phase_interruption()
	await _t8_ownership_concurrency()
	await _t9_resource_integrity()
	await _t10_illustration_scaling()
	await _t11_audio_configuration()
	await _t12_cleanup_and_non_skippable()
	await _t13_illustration_movement()
	await _t14_cutscene_audio_cues()
	await _t15_image_swipe()

	print("== checks: ", _checks, "  failures: ", _failures, " ==")
	return _failures


# =============================================================================
# T1 — content integrity
# =============================================================================
func _t1_content_integrity() -> void:
	print("T1 content integrity")
	var frames: SpriteFrames = load(FRAMES_PATH)
	_check(frames != null, "T1 SpriteFrames resource loads")
	var data = load(DATA_PATH)
	_check(data != null, "T1 CutsceneData resource loads")
	if frames == null or data == null:
		return

	for id in ILLUSTRATION_IDS:
		var animation := StringName(id)
		_check(frames.has_animation(animation), "T1 animation '%s' exists" % id)
		if frames.has_animation(animation):
			_check(frames.get_frame_count(animation) == 1, "T1 animation '%s' holds exactly one frame today" % id)
			_check(frames.get_animation_loop(animation), "T1 animation '%s' loops" % id)
		var tex: Texture2D = load("%s/%s.png" % [IMAGE_DIR, id])
		_check(tex != null, "T1 illustration '%s' loads" % id)

	_check(data.slides.size() == 6, "T1 the data has six slides")
	if data.slides.size() != 6:
		return
	_check(data.reading_duration_sec == 7.0, "T1 reading duration is the designed 7.0 s")
	_check(absf(data.typewriter_sec_per_char - 0.032) < 0.0001, "T1 typewriter speed is 0.032 s/char")

	var expected := [
		["01_the_world_outside", ["It has been a while since anyone saw the sun."]],
		["02_the_people_outside", ["The streets weren't empty. People still stood\noutside the houses, sometimes for hours."]],
		["03_the_faces_on_the_page", [
			"I asked about the people I'd seen. Nobody told the same story.",
			"Somebody had to be lying. After a while,\nI wasn't sure I could trust my own memory, either.",
		]],
		["04_the_two_brothers", [
			"Still, I remember there being two of us.",
			"Sometimes I still turn around to tell him something.",
		]],
		["05_someone_is_home", ["I saw two people sitting together in one house.\nNext door, someone had died alone."]],
		["06_the_doors", [
			"One man held the door shut with all his strength.\nSomething on the other side kept pushing.",
			"They looked almost human, but moved like\nsomething that should have stayed dead.",
		]],
	]

	var narration_ok := true
	for i in expected.size():
		var slide = data.slides[i]
		if String(slide.animation) != String(expected[i][0]):
			narration_ok = false
			print("  slide ", i, " animation mismatch: ", slide.animation, " != ", expected[i][0])
			continue
		var exp_shots: Array = expected[i][1]
		if slide.shots.size() != exp_shots.size():
			narration_ok = false
			print("  slide ", i, " shot count mismatch: ", slide.shots.size(), " != ", exp_shots.size())
			continue
		for j in exp_shots.size():
			if slide.shots[j] != exp_shots[j]:
				narration_ok = false
				print("  slide ", i, " shot ", j, " text mismatch:")
				print("    got:      |", slide.shots[j], "|")
				print("    expected: |", exp_shots[j], "|")
	_check(narration_ok, "T1 exact narration: animations, order and verbatim shot text (with the data line breaks)")

	# The original spec text, character for character: the manual line breaks
	# in the data are the ONLY allowed difference (a break is a space that
	# became a newline).
	var spec_text: Array[String] = [
		"It has been a while since anyone saw the sun.",
		"The streets weren't empty. People still stood outside the houses, sometimes for hours.",
		"I asked about the people I'd seen. Nobody told the same story.",
		"Somebody had to be lying. After a while, I wasn't sure I could trust my own memory, either.",
		"Still, I remember there being two of us.",
		"Sometimes I still turn around to tell him something.",
		"I saw two people sitting together in one house. Next door, someone had died alone.",
		"One man held the door shut with all his strength. Something on the other side kept pushing.",
		"They looked almost human, but moved like something that should have stayed dead.",
	]
	var flat_shots: Array[String] = []
	var breaks_ok := true
	for slide in data.slides:
		for shot: String in slide.shots:
			flat_shots.append(shot.replace("\n", " "))
			if shot.begins_with("\n") or shot.ends_with("\n") or shot.count("\n") > 1:
				breaks_ok = false
				print("  shot with an invalid break layout: |", shot, "|")
	_check(flat_shots == spec_text, "T1 the narration text is the spec, character for character (line breaks only)")
	_check(breaks_ok, "T1 every manual line break sits inside the text (at most one, never leading or trailing)")

	var counts_ok := true
	for slide in data.slides:
		if slide.shots.size() < 1 or slide.shots.size() > 2:
			counts_ok = false
	_check(counts_ok, "T1 every slide carries one or two shots (never more)")


# =============================================================================
# T2 — presentation behaviour (synthetic fast CutsceneData)
# =============================================================================
func _t2_presentation_behaviour() -> void:
	print("T2 presentation behaviour")
	var scene: PackedScene = load(PRESENTATION_SCENE_PATH)
	_check(scene != null, "T2 presentation scene loads")
	if scene == null:
		return

	var presentation: Node = scene.instantiate()
	_tree.root.add_child(presentation)
	await _tree.process_frame

	var fast = _build_fast_data([
		["01_the_world_outside", ["AAAAAAAAAA"]],
		["02_the_people_outside", ["BB"]],
	])
	presentation.data = fast

	_finished_count = 0
	presentation.presentation_finished.connect(_on_presentation_finished)

	var player: AudioStreamPlayer = presentation.get_node("Audio/Writing")
	var label: Label = presentation.get_node("Narration/ShotLabel")
	_screen = _tree.root.get_node_or_null("TransitionScreen")

	var reveal_active_seen := false
	var slow_silence_seen := false
	var second_shot_seen := false
	var transition_seen := false
	var start_ms: int = Time.get_ticks_msec()

	presentation.start()
	var deadline: int = start_ms + 12000
	while _finished_count == 0 and Time.get_ticks_msec() < deadline:
		if player.playing and label.visible_ratio > 0.0 and label.visible_ratio < 1.0:
			reveal_active_seen = true
		if label.text == "AAAAAAAAAA" and label.visible_ratio >= 1.0 and not player.playing:
			slow_silence_seen = true
		if label.text == "BB":
			second_shot_seen = true
		if _screen != null and _screen.is_cutscene_transitioning():
			transition_seen = true
		await _tree.process_frame

	var total_ms: int = Time.get_ticks_msec() - start_ms
	_check(_finished_count == 1, "T2 presentation_finished emitted exactly once")
	_check(reveal_active_seen, "T2 the writing sound runs during a typewriter reveal")
	_check(slow_silence_seen, "T2 the writing sound is stopped once the shot is fully revealed (silent hold window seen)")
	_check(second_shot_seen, "T2 the second shot was displayed")
	_check(transition_seen, "T2 the slide change ran the cutscene transition pair")
	_check(
		total_ms > 2200 and total_ms < 9000,
		"T2 total runtime reflects reveals + holds + one transition (%d ms)" % total_ms
	)
	_check(not presentation.is_running(), "T2 the run reports itself finished")

	presentation.queue_free()
	await _tree.process_frame


# =============================================================================
# T2b — stop() semantics
# =============================================================================
func _t2b_stop_semantics() -> void:
	print("T2b stop() semantics")
	var scene: PackedScene = load(PRESENTATION_SCENE_PATH)
	var presentation: Node = scene.instantiate()
	_tree.root.add_child(presentation)
	await _tree.process_frame

	# 100 characters at 0.02 s/char = a 2 s reveal, long enough to interrupt.
	var long_text := "AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA"
	presentation.data = _build_fast_data([["03_the_faces_on_the_page", [long_text]]])

	_stop_finished_count = 0
	presentation.presentation_finished.connect(_on_stop_finished)
	var player: AudioStreamPlayer = presentation.get_node("Audio/Writing")

	presentation.start()
	var label: Label = presentation.get_node("Narration/ShotLabel")
	# Slide 0 now arrives through the cutscene transition pair first (cover +
	# reveal), so wait for the long reveal to be genuinely mid-flight before
	# interrupting.
	var in_reveal := await _wait_until(
		func(): return player.playing and label.visible_ratio > 0.0 and label.visible_ratio < 1.0,
		5.0
	)
	_check(in_reveal, "T2b the reveal was mid-flight when stop() ran")
	_check(player.playing, "T2b the writing sound was running before stop()")

	presentation.stop()
	await _tree.process_frame
	_check(not presentation.is_running(), "T2b stop() clears the running state")
	_check(not player.playing, "T2b stop() silences the writing sound")
	_check(String(label.text).is_empty(), "T2b stop() clears the narration text")

	await _tree.create_timer(1.2).timeout
	_check(_stop_finished_count == 0, "T2b an interrupted run never emits presentation_finished")
	_check(not player.playing, "T2b the writing sound stays silent after the interrupt")

	presentation.queue_free()
	await _tree.process_frame


# =============================================================================
# T3 — the cutscene transition pair + gameplay fade regression
# =============================================================================
func _t3_cutscene_transition() -> void:
	print("T3 cutscene transition pair")
	_screen = _tree.root.get_node_or_null("TransitionScreen")
	_check(_screen != null, "T3 TransitionScreen autoload present")
	if _screen == null:
		return
	_check(_screen.has_method("cutscene_cover") and _screen.has_method("cutscene_reveal"), "T3 cutscene transition API present")

	var dissolve: ColorRect = _screen.cutscene_dissolve
	_check(dissolve != null, "T3 CutsceneDissolve overlay node present")
	if dissolve == null:
		return
	_check(not dissolve.visible, "T3 the overlay is hidden at rest")
	_check(not _screen.is_cutscene_transitioning(), "T3 no cutscene transition at rest")
	var dissolve_material := dissolve.material as ShaderMaterial
	var dissolve_shader: Shader = dissolve_material.shader if dissolve_material != null else null
	_check(dissolve_shader != null and dissolve_shader.code.contains("organic_mask") and dissolve_shader.code.contains("fbm("), "T3 cutscene shader uses a coherent organic fBm mask")
	_check(dissolve_shader != null and not dissolve_shader.code.contains("sin("), "T3 transition hash avoids large-argument sine precision risk")

	# Single-presentation ownership: a caller acquires before its first pair.
	# A throwaway owner node keeps a real presentation out of this test.
	var owner_node := Node.new()
	owner_node.name = "T3Owner"
	_tree.root.add_child(owner_node)
	_check(_screen.acquire_cutscene(owner_node), "T3 a caller can acquire the cutscene system")
	_check(not _screen.acquire_cutscene(_tree), "T3 a second caller is refused while the first owns it")
	_check(_screen.cutscene_owner() == owner_node, "T3 the acquired owner is reported")

	_screen.transition_started.connect(_on_t_started)
	_screen.on_transition_finished.connect(_on_t_black)
	_screen.transition_ended.connect(_on_t_ended)

	# Misuse: reveal without a cover (one expected error).
	_screen.cutscene_reveal(owner_node)
	await _tree.process_frame
	_check(
		not _screen.is_cutscene_transitioning() and not dissolve.visible,
		"T3 reveal-without-cover is refused with the state untouched"
	)

	# Misuse: a cover from a caller that does not own the system (one expected error).
	_screen.cutscene_cover(_tree)
	await _tree.process_frame
	_check(
		not _screen.is_cutscene_transitioning() and not dissolve.visible,
		"T3 cover from a non-owner is refused with the state untouched"
	)

	# Clean pair.
	var started0: int = _t_started
	var black0: int = _t_black
	var ended0: int = _t_ended
	await _screen.cutscene_cover(owner_node)
	_check(dissolve.visible and _screen.is_cutscene_transitioning(), "T3 cover shows the ink overlay and marks the pair active")
	_check(is_equal_approx(_cutscene_progress(), 1.0), "T3 cover reached the exact full-coverage endpoint")

	# Misuse: duplicate cover + a gameplay fade while covered (two expected errors).
	_screen.cutscene_cover(owner_node)
	_screen.fade_to_black()
	await _tree.process_frame
	_check(not _screen.is_transitioning(), "T3 fade_to_black during the pair is refused (no gameplay state change)")
	_check(_screen.is_cutscene_transitioning() and dissolve.visible, "T3 duplicate cover is refused; the pair is unchanged")

	await _screen.cutscene_reveal(owner_node)
	_check(not dissolve.visible and not _screen.is_cutscene_transitioning(), "T3 reveal ends with the overlay hidden and the pair idle")
	_check(is_zero_approx(_cutscene_progress()), "T3 shader progress is reset to the exact fully clear endpoint")
	_check(
		_t_started == started0 and _t_black == black0 and _t_ended == ended0,
		"T3 the cutscene pair never emits gameplay transition signals"
	)

	# Gameplay fade regression: the original cycle still works unchanged.
	var cycle_a_start: int = Time.get_ticks_msec()
	_screen.fade_to_black()
	var black_a: bool = await _wait_until(func(): return _t_black > black0, 3.0)
	var black_a_ms: int = Time.get_ticks_msec() - cycle_a_start
	_check(black_a and black_a_ms < 2000, "T3 gameplay fade_to_black still animation-driven (%d ms)" % black_a_ms)
	await _screen.fade_to_normal()
	_check(_t_ended == ended0 + 1, "T3 gameplay reveal still emits transition_ended exactly once")
	_check(not _screen.is_transitioning() and not _screen.color_rect.visible, "T3 gameplay state fully restored after the fade")

	# Misuse: cutscene_cover during a gameplay fade (one expected error).
	var black1: int = _t_black
	_screen.fade_to_black()
	_screen.cutscene_cover(owner_node)
	_check(not _screen.is_cutscene_transitioning() and not dissolve.visible, "T3 cutscene_cover during a gameplay fade is refused; overlay untouched")
	var black_b: bool = await _wait_until(func(): return _t_black > black1, 3.0)
	_check(black_b, "T3 the gameplay fade still completed on its own animation")
	await _screen.fade_to_normal()
	_check(_t_ended == ended0 + 2, "T3 second gameplay cycle also emits transition_ended exactly once")
	_check(_cutscene_progress() < 0.001, "T3 cutscene overlay progress untouched by the gameplay fades")

	# Release ownership so later tests can acquire it, and prove the free/busy
	# transitions of the ownership system itself.
	_check(_screen.cutscene_owner() == owner_node, "T3 the original owner still holds the system")
	_screen.release_cutscene(owner_node)
	_check(_screen.cutscene_owner() == null, "T3 releasing ownership frees the system")
	_check(_screen.acquire_cutscene(_tree), "T3 a freed system can be acquired by another caller")
	_screen.release_cutscene(_tree)
	owner_node.queue_free()
	await _tree.process_frame


# =============================================================================
# T4 — introduction end-to-end (fast injection) up to the game_root hand-off
# =============================================================================
func _t4_introduction_flow() -> void:
	print("T4 introduction flow")
	_remove_isolated_save_fixtures()
	var game_state: Node = _tree.root.get_node_or_null("GameState")
	if game_state != null and game_state.has_method("load_game"):
		game_state.load_game()

	var intro_scene: PackedScene = load(INTRODUCTION_SCENE_PATH)
	_check(intro_scene != null, "T4 introduction scene loads")
	if intro_scene == null:
		return

	var intro: Control = intro_scene.instantiate()
	# Inject fast pacing BEFORE the deferred _run fires (same frame as
	# add_child below, via the scene's documented override points).
	var presentation: Node = intro.get_node("CutscenePresentation")
	presentation.data = _build_fast_data([
		["04_the_two_brothers", ["Fast one."]],
		["05_someone_is_home", ["Fast two."]],
	])
	intro.title_fade_in_sec = 0.05
	intro.title_line_delay_sec = 0.02
	intro.subtitle_fade_in_sec = 0.05
	intro.title_hold_sec = 0.1

	var title_overlay: Control = intro.get_node("TitleOverlay")
	_tree.root.add_child(intro)
	await _tree.process_frame
	_check(intro._cursor_hidden, "T4 the cursor is hidden while the introduction runs")

	var saw_title := false
	var handed_off := false
	var deadline: int = Time.get_ticks_msec() + 25000
	while Time.get_ticks_msec() < deadline:
		if title_overlay.visible:
			saw_title = true
		var current: Node = _tree.current_scene
		if current != null and current.scene_file_path == GAME_ROOT_SCENE_PATH:
			handed_off = true
			break
		await _tree.create_timer(0.05).timeout

	_check(saw_title, "T4 the title card was shown before the hand-off")
	_check(handed_off, "T4 the introduction handed off to game_root.tscn")

	# The hand-off must complete the reveal on the other side: GameRoot owns
	# fade_to_normal, so the gameplay black overlay and the cutscene ink must
	# both end fully down — no stuck black screen, no leftover ink overlay.
	var revealed := await _wait_until(
		func(): return (
			not _screen.is_transitioning()
			and not _screen.color_rect.visible
			and not _screen.cutscene_dissolve.visible
		),
		8.0
	)
	_check(revealed, "T4 GameRoot completed the reveal after the hand-off (no stuck black screen, no leftover ink)")

	# The cursor-restore path (normally driven by _exit_tree).
	intro._restore_cursor()
	_check(not intro._cursor_hidden, "T4 the cursor-restore path flips the hidden state back")

	intro.queue_free()
	if _tree.current_scene != null:
		_tree.current_scene.queue_free()
	await _tree.create_timer(1.6).timeout
	await _tree.process_frame


# =============================================================================
# T5 — pause semantics: one shared clock for reveal, sound, hold, transitions
# =============================================================================
func _t5_pause_semantics() -> void:
	print("T5 pause semantics")
	_screen = _tree.root.get_node_or_null("TransitionScreen")
	var scene: PackedScene = load(PRESENTATION_SCENE_PATH)
	var presentation: Node = scene.instantiate()
	_tree.root.add_child(presentation)
	await _tree.process_frame

	var long_text := "AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA"
	presentation.data = _build_fast_data([["03_the_faces_on_the_page", [long_text]]])
	var player: AudioStreamPlayer = presentation.get_node("Audio/Writing")
	var label: Label = presentation.get_node("Narration/ShotLabel")
	_finished_count = 0
	presentation.presentation_finished.connect(_on_presentation_finished)

	presentation.start()
	var in_reveal := await _wait_until(
		func(): return player.playing and label.visible_ratio > 0.0 and label.visible_ratio < 0.8,
		6.0
	)
	_check(in_reveal, "T5 the reveal reaches mid-flight (after the first-slide pair)")

	# Pause: the reveal tween, the awaited clock and the sound must all stop
	# together. The suite's own real-time wait keeps running (its timer is
	# process_always = true), so wall time genuinely passes here.
	_tree.paused = true
	var ratio_at_pause: float = label.visible_ratio
	var position_at_pause: float = player.get_playback_position()
	await _tree.create_timer(0.8).timeout
	var position_after_wait: float = player.get_playback_position()
	_check(
		is_equal_approx(label.visible_ratio, ratio_at_pause),
		"T5 a paused tree freezes the typewriter reveal (%.4f -> %.4f over 0.8 s of wall time)" % [ratio_at_pause, label.visible_ratio]
	)
	_check(
		absf(position_after_wait - position_at_pause) < 0.05,
		"T5 the paused sound's playback position does not advance (%.3f -> %.3f)" % [position_at_pause, position_after_wait]
	)
	_check(_finished_count == 0, "T5 nothing completes while the tree is paused")
	_check(
		player.stream_paused and not player.playing,
		"T5 the writing sound is held paused with the reveal (stream_paused; playing reads false while paused)"
	)

	_tree.paused = false
	await _tree.process_frame
	_check(
		not player.stream_paused and player.playing,
		"T5 the writing sound resumes with the reveal after unpausing"
	)
	var revealed := await _wait_until(func(): return label.visible_ratio >= 1.0, 6.0)
	_check(revealed, "T5 the reveal completes after unpausing")

	# Pause again DURING THE READING HOLD: the hold must not elapse and the
	# run must not complete while the tree is paused.
	_tree.paused = true
	await _tree.create_timer(0.6).timeout
	_check(_finished_count == 0, "T5 the reading hold does not elapse while the tree is paused")
	_tree.paused = false
	await _tree.process_frame

	# The reading hold must still begin only after the FULL reveal: measured
	# from the unpause (the hold had barely started before the pause),
	# completion needs the whole hold (0.4 s in the fast data) plus the
	# label fade-out (0.2 s).
	var reveal_done_ms: int = Time.get_ticks_msec()
	var finished := await _wait_until(func(): return _finished_count == 1, 10.0)
	var after_reveal_ms: int = Time.get_ticks_msec() - reveal_done_ms
	_check(finished, "T5 the run completes after unpausing")
	_check(
		after_reveal_ms >= 400,
		"T5 the reading hold still runs its full length after the reveal (%d ms of hold + fade after unpausing)" % after_reveal_ms
	)

	# The cutscene transition shares the same pause clock: a cover started
	# while paused must not complete (not even its safety timeout), and it
	# must complete once the tree resumes. A dedicated owner drives the pair.
	var cover_owner := Node.new()
	cover_owner.name = "T5CoverOwner"
	_tree.root.add_child(cover_owner)
	_check(_screen.acquire_cutscene(cover_owner), "T5 the pause test can acquire the cutscene system")

	_tree.paused = true
	var cover_state := {"done": false}
	var cover_runner := func() -> void:
		await _screen.cutscene_cover(cover_owner)
		cover_state["done"] = true
	cover_runner.call()
	await _tree.create_timer(1.2).timeout
	_check(not bool(cover_state["done"]), "T5 a cutscene cover does not complete while the tree is paused")
	_check(_screen.is_cutscene_transitioning(), "T5 the cover pair stays active while paused")
	_tree.paused = false
	var cover_done := await _wait_until(func(): return bool(cover_state["done"]), 4.0)
	_check(cover_done, "T5 the cover completes once the tree resumes")
	await _screen.cutscene_reveal(cover_owner)
	_check(
		not _screen.is_cutscene_transitioning() and not _screen.cutscene_dissolve.visible,
		"T5 the pair ends cleanly after unpausing"
	)
	_screen.release_cutscene(cover_owner)
	_check(_screen.cutscene_owner() == null, "T5 the pause test released the cutscene system")
	cover_owner.queue_free()

	presentation.queue_free()
	await _tree.process_frame


# =============================================================================
# T6 — stop() then an immediate start(): the stale run must fully die
# =============================================================================
func _t6_run_generation_race() -> void:
	print("T6 run-generation race")
	var scene: PackedScene = load(PRESENTATION_SCENE_PATH)
	var presentation: Node = scene.instantiate()
	_tree.root.add_child(presentation)
	await _tree.process_frame

	var long_text := "AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA"
	presentation.data = _build_fast_data([["03_the_faces_on_the_page", [long_text]]])
	var player: AudioStreamPlayer = presentation.get_node("Audio/Writing")
	var label: Label = presentation.get_node("Narration/ShotLabel")
	_finished_count = 0
	presentation.presentation_finished.connect(_on_presentation_finished)

	presentation.start()
	var in_reveal := await _wait_until(
		func(): return player.playing and label.visible_ratio > 0.0,
		6.0
	)
	_check(in_reveal, "T6 the first run reached its reveal")

	# Interrupt mid-reveal and start again immediately: the stale coroutine
	# (still waiting on its reveal timer) must resume, see the generation
	# mismatch and exit without emitting or touching the new run.
	presentation.stop()
	presentation.start()
	var second_finished := await _wait_until(func(): return _finished_count == 1, 12.0)
	_check(second_finished, "T6 the second run completes")
	_check(_finished_count == 1, "T6 presentation_finished fired exactly once across the interruption")

	# Give the stale coroutine's pending timer ample time to fire; nothing
	# more may complete or play.
	await _tree.create_timer(1.5).timeout
	_check(_finished_count == 1, "T6 no duplicate completion after the stale timer fired")
	_check(not player.playing, "T6 no stray writing sound survives the interruption")
	_check(not presentation.is_running(), "T6 the presentation reports finished, not running")

	presentation.queue_free()
	await _tree.process_frame


# =============================================================================
# T7 — cover-phase interruption (the stop() -> start() race across all phases)
# =============================================================================
func _t7_cover_phase_interruption() -> void:
	print("T7 cover-phase interruption")
	var scene: PackedScene = load(PRESENTATION_SCENE_PATH)
	_check(scene != null, "T7 presentation scene loads")
	if scene == null:
		return
	_screen = _tree.root.get_node_or_null("TransitionScreen")
	if _screen == null:
		_check(false, "T7 TransitionScreen present")
		return
	var long_text := "AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA"

	# --- Scenarios 1 + 3: stop during EARLY covering, restart immediately, and
	# --- prove the new narration/sound can never begin under the cover.
	var p: Node = _spawn_presentation(scene, long_text)
	var label: Label = p.get_node("Narration/ShotLabel")
	var player: AudioStreamPlayer = p.get_node("Audio/Writing")
	_finished_count = 0
	p.presentation_finished.connect(_on_presentation_finished)

	p.start()
	var early_cover := await _wait_until(
		func(): return _screen.is_cutscene_transitioning() and _cutscene_progress() > 0.05 and _cutscene_progress() < 0.9,
		3.0
	)
	_check(early_cover, "T7 s1: the first run was mid-cover when stop() ran")
	p.stop()
	await _tree.process_frame
	_check(not p.is_running(), "T7 s1: stop() clears the running state")
	_check(String(label.text).is_empty(), "T7 s1: stop() clears the narration text")
	_check(not player.playing, "T7 s1: stop() silences the writing sound")

	var t_restart: int = Time.get_ticks_msec()
	p.start()
	var typing_under_cover := false
	var audio_under_cover := false
	var settled_after_ms: int = -1
	var deadline: int = Time.get_ticks_msec() + 15000
	while _finished_count == 0 and Time.get_ticks_msec() < deadline:
		if bool(_screen.is_cutscene_transitioning()):
			if not String(label.text).is_empty() and label.visible_ratio > 0.0:
				typing_under_cover = true
			if player.playing:
				audio_under_cover = true
		elif settled_after_ms < 0:
			settled_after_ms = Time.get_ticks_msec() - t_restart
		await _tree.process_frame
	_check(_finished_count == 1, "T7 s3: the restarted run completed exactly once")
	_check(not typing_under_cover, "T7 s3: the new narration never types while the transition is covering")
	_check(not audio_under_cover, "T7 s3: the new writing sound never plays while the transition is covering")
	_check(settled_after_ms > 0, "T7 s3: the transition settled before the run finished (%d ms)" % settled_after_ms)
	_check(not _screen.is_cutscene_transitioning(), "T7 s3: the overlay ended idle")
	_check(not _screen.cutscene_dissolve.visible, "T7 s3: no ink left standing")
	_check(_screen.cutscene_owner() == null, "T7 s3: ownership released after completion")
	p.queue_free()
	await _tree.process_frame

	# --- Scenario 2: stop near the END of covering. The abandoned pair must
	# --- still settle, and the deferred owner must be released when it does.
	var p2: Node = _spawn_presentation(scene, long_text)
	p2.start()
	var late_cover := await _wait_until(
		func(): return _screen.is_cutscene_transitioning() and _cutscene_progress() > 0.9,
		3.0
	)
	_check(late_cover, "T7 s2: the run reached the end of covering")
	p2.stop()
	var settled2 := await _wait_until(func(): return not _screen.is_cutscene_transitioning(), 4.0)
	_check(settled2 and not _screen.cutscene_dissolve.visible, "T7 s2: the abandoned pair still settles to a clear overlay")
	_check(_cutscene_progress() < 0.001, "T7 s2: the shader progress was reset")
	_check(_screen.cutscene_owner() == null, "T7 s2: the deferred owner was released once the pair settled")
	p2.queue_free()
	await _tree.process_frame

	# --- Scenario 4: stop during REVEALING.
	var p3: Node = _spawn_presentation(scene, long_text)
	p3.start()
	var revealing := await _wait_until(
		func(): return _screen.is_cutscene_transitioning() and _screen.animation_player.current_animation == "cutscene_reveal",
		3.0
	)
	_check(revealing, "T7 s4: the run reached the revealing phase")
	p3.stop()
	var settled4 := await _wait_until(func(): return not _screen.is_cutscene_transitioning(), 4.0)
	_check(settled4 and not _screen.cutscene_dissolve.visible, "T7 s4: stopping during the reveal settles to a clear overlay")
	_check(_screen.cutscene_owner() == null, "T7 s4: ownership released after settling")
	p3.queue_free()
	await _tree.process_frame

	# --- Scenario 5: stop during the READING HOLD (no pair in flight).
	var p4: Node = _spawn_presentation(scene, long_text)
	var label4: Label = p4.get_node("Narration/ShotLabel")
	var player4: AudioStreamPlayer = p4.get_node("Audio/Writing")
	p4.start()
	# The label's visible_ratio defaults to 1.0 while its text is still empty,
	# so the hold detector must also require that a shot has actually started.
	var hold := await _wait_until(
		func(): return not String(label4.text).is_empty() and label4.visible_ratio >= 1.0 and not player4.playing,
		8.0
	)
	_check(hold, "T7 s5: the run reached the reading hold")
	_check(not _screen.is_cutscene_transitioning(), "T7 s5: no pair is in flight during the hold")
	p4.stop()
	await _tree.process_frame
	_check(String(label4.text).is_empty(), "T7 s5: the hold's text was cleared")
	_check(_screen.cutscene_owner() == null, "T7 s5: ownership released immediately (no pair in flight)")
	p4.queue_free()
	await _tree.process_frame

	# --- Scenario 6: stop repeatedly.
	var p5: Node = _spawn_presentation(scene, long_text)
	p5.start()
	await _tree.process_frame
	for i in 6:
		p5.stop()
		p5.start()
		await _tree.create_timer(0.05).timeout
	var settled6 := await _wait_until(func(): return not _screen.is_cutscene_transitioning(), 6.0)
	_check(settled6, "T7 s6: repeated stop()/start() leaves no stranded overlay")
	p5.stop()
	p5.queue_free()
	await _tree.process_frame
	var clean6 := await _wait_until(
		func(): return not _screen.is_cutscene_transitioning() and _screen.cutscene_owner() == null,
		6.0
	)
	_check(clean6 and not _screen.cutscene_dissolve.visible, "T7 s6: the overlay and ownership are clean after the storm")

	# --- Scenario 7: restart after completion.
	var p6: Node = _spawn_presentation(scene, long_text)
	_finished_count = 0
	p6.presentation_finished.connect(_on_presentation_finished)
	p6.start()
	var done7 := await _wait_until(func(): return _finished_count == 1, 12.0)
	_check(done7, "T7 s7: the first run completed")
	_finished_count = 0
	p6.start()
	var done7b := await _wait_until(func(): return _finished_count == 1, 12.0)
	_check(done7b, "T7 s7: the presentation can run again after completion")
	_check(_screen.cutscene_owner() == null, "T7 s7: ownership released after the second run")
	p6.queue_free()
	await _tree.process_frame

	# --- Scenario 8: free the presentation during a transition.
	var p7: Node = _spawn_presentation(scene, long_text)
	p7.start()
	var covering8 := await _wait_until(
		func(): return _screen.is_cutscene_transitioning() and _cutscene_progress() > 0.1,
		3.0
	)
	_check(covering8, "T7 s8: the run was mid-transition when the node was freed")
	p7.queue_free()
	await _tree.process_frame
	await _tree.process_frame
	_check(not _screen.is_cutscene_transitioning(), "T7 s8: freeing the owner leaves no pair in flight")
	_check(not _screen.cutscene_dissolve.visible and _cutscene_progress() < 0.001, "T7 s8: no ink stranded after the owner was freed")
	_check(_screen.cutscene_owner() == null, "T7 s8: no stale owner lock survives the free")


# =============================================================================
# T8 — single-presentation ownership (concurrency, recovery, cancellation,
#      destruction, duplicate start)
# =============================================================================
func _t8_ownership_concurrency() -> void:
	print("T8 ownership concurrency")
	var scene: PackedScene = load(PRESENTATION_SCENE_PATH)
	_screen = _tree.root.get_node_or_null("TransitionScreen")
	if _screen == null:
		_check(false, "T8 TransitionScreen present")
		return
	var text_a := "AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA"

	# --- A. Concurrent instances: A runs, B is rejected and touches nothing.
	var a: Node = _spawn_presentation(scene, text_a)
	var b: Node = _spawn_presentation(scene, text_a)
	var label_b: Label = b.get_node("Narration/ShotLabel")
	var player_b: AudioStreamPlayer = b.get_node("Audio/Writing")
	var illustration_b: AnimatedSprite2D = b.get_node("Illustration")
	_finished_count = 0
	a.presentation_finished.connect(_on_presentation_finished)
	b.presentation_finished.connect(_on_presentation_finished)

	a.start()
	var a_started := await _wait_until(func(): return bool(_screen.is_cutscene_transitioning()), 3.0)
	_check(a_started, "T8 A: A acquired the system and started")
	_check(_screen.cutscene_owner() == a, "T8 A: A is the reported owner")

	var b_result: int = await b.start()
	_check(b_result == CutscenePresentation.StartResult.BUSY, "T8 A: B's start() returns BUSY (got %d)" % b_result)
	_check(not b.is_running(), "T8 A: B never reports itself running")
	_check(
		String(label_b.text).is_empty() and not player_b.playing and not illustration_b.visible,
		"T8 A: B touched no text, audio or illustration"
	)
	_check(_screen.cutscene_owner() == a, "T8 A: A still owns the system after B's rejection")
	var a_done := await _wait_until(func(): return _finished_count == 1, 12.0)
	_check(a_done, "T8 A: A completed normally despite the rejected B")
	await _tree.create_timer(0.3).timeout
	_check(_finished_count == 1, "T8 A: only A emitted completion (the rejected B emitted nothing)")
	_check(_screen.cutscene_owner() == null, "T8 A: A released ownership when it finished")

	# --- B. Ownership recovery: B can now start.
	_finished_count = 0
	b.start()
	var b_runs := await _wait_until(func(): return _screen.cutscene_owner() == b, 3.0)
	_check(b_runs, "T8 B: B can start once A released the system")
	var b_done := await _wait_until(func(): return _finished_count == 1 and _screen.cutscene_owner() == null, 12.0)
	_check(b_done, "T8 B: B completed and released ownership")
	a.queue_free()
	b.queue_free()
	await _tree.process_frame

	# --- C. Cancellation: stop mid-transition, then another can start.
	var c_a: Node = _spawn_presentation(scene, text_a)
	c_a.start()
	await _wait_until(func(): return bool(_screen.is_cutscene_transitioning()), 3.0)
	c_a.stop()
	var recovered := await _wait_until(
		func(): return not _screen.is_cutscene_transitioning() and _screen.cutscene_owner() == null,
		5.0
	)
	_check(recovered, "T8 C: stopping A mid-transition settles and releases ownership")
	var c_b: Node = _spawn_presentation(scene, text_a)
	c_b.start()
	var c_b_runs := await _wait_until(func(): return _screen.cutscene_owner() == c_b, 3.0)
	_check(c_b_runs, "T8 C: a later presentation can start after the cancelled transition settled")
	c_b.stop()
	c_a.queue_free()
	c_b.queue_free()
	await _tree.process_frame
	await _wait_until(func(): return not _screen.is_cutscene_transitioning(), 5.0)

	# --- D. Destruction: free the owner mid-run.
	var d_a: Node = _spawn_presentation(scene, text_a)
	d_a.start()
	await _wait_until(func(): return bool(_screen.is_cutscene_transitioning()), 3.0)
	d_a.queue_free()
	await _tree.process_frame
	await _tree.process_frame
	_check(
		not _screen.is_cutscene_transitioning() and _screen.cutscene_owner() == null and not _screen.cutscene_dissolve.visible,
		"T8 D: freeing the owner leaves no pair, no lock and no stranded overlay"
	)
	var d_b: Node = _spawn_presentation(scene, text_a)
	d_b.start()
	var d_b_runs := await _wait_until(func(): return _screen.cutscene_owner() == d_b, 3.0)
	_check(d_b_runs, "T8 D: a new presentation can start after the owner was destroyed")
	d_b.stop()
	d_b.queue_free()
	await _tree.process_frame

	# --- E. Duplicate start on one instance.
	var e: Node = _spawn_presentation(scene, text_a)
	_finished_count = 0
	e.presentation_finished.connect(_on_presentation_finished)
	e.start()
	await _tree.process_frame
	var duplicate: int = await e.start()
	_check(duplicate == CutscenePresentation.StartResult.BUSY, "T8 E: a duplicate start() on a running instance returns BUSY (got %d)" % duplicate)
	var first_done := await _wait_until(func(): return _finished_count == 1, 12.0)
	_check(first_done, "T8 E: the accepted run still completes")
	await _tree.create_timer(0.4).timeout
	_check(_finished_count == 1, "T8 E: no duplicate completion from the rejected start")
	_check(not (e.get_node("Audio/Writing") as AudioStreamPlayer).playing, "T8 E: no stray audio after the run")
	e.queue_free()
	await _tree.process_frame


# =============================================================================
# T9 — resource integrity (single authoritative SpriteFrames) + title content
# =============================================================================
func _t9_resource_integrity() -> void:
	print("T9 resource integrity and title content")
	var frames: SpriteFrames = load(FRAMES_PATH)
	var data = load(DATA_PATH)
	_check(data != null and data.sprite_frames != null, "T9 the CutsceneData exposes a SpriteFrames")
	if data == null or data.sprite_frames == null:
		return
	_check(
		data.sprite_frames.resource_path == FRAMES_PATH,
		"T9 the data uses the external introduction_frames.tres as its single source of truth (got: %s)" % data.sprite_frames.resource_path
	)

	var names_ok := frames != null and frames.get_animation_names().size() == 6
	for id in ILLUSTRATION_IDS:
		if frames == null or not frames.has_animation(StringName(id)):
			names_ok = false
	_check(names_ok, "T9 the authoritative SpriteFrames holds exactly the six named animations")

	var slide_map_ok := true
	for slide in data.slides:
		if not frames.has_animation(slide.animation):
			slide_map_ok = false
	_check(slide_map_ok, "T9 every slide's animation name exists in the authoritative resource")

	var frames_ok := true
	for id in ILLUSTRATION_IDS:
		var anim := StringName(id)
		if frames.get_frame_count(anim) != 1 or frames.get_frame_texture(anim, 0) == null:
			frames_ok = false
	_check(frames_ok, "T9 each animation currently holds exactly one frame with a valid texture")

	var raw := FileAccess.get_file_as_string(DATA_PATH)
	_check(not raw.contains("SubResource(\"SpriteFrames"), "T9 the data resource embeds no duplicate SpriteFrames")
	_check(raw.contains("introduction_frames.tres"), "T9 the data resource references the external SpriteFrames file")
	_check(not raw.contains("Assets/Cutscenes/Introduction/Images/"), "T9 the data resource declares no redundant illustration textures")

	var intro_scene: PackedScene = load(INTRODUCTION_SCENE_PATH)
	_check(intro_scene != null, "T9 the introduction scene loads")
	if intro_scene != null:
		var intro: Node = intro_scene.instantiate()
		var title_label: Label = intro.get_node_or_null("TitleOverlay/TitleLabel")
		var subtitle_label: Label = intro.get_node_or_null("TitleOverlay/SubtitleLabel")
		_check(title_label != null and title_label.text == "THE VEIL", "T9 the title label reads 'THE VEIL'")
		if title_label is TitleWordmark:
			var wordmark: TitleWordmark = title_label as TitleWordmark
			var title_font: FontVariation = title_label.get_theme_font("font") as FontVariation
			_check(title_font != null and title_font.base_font.resource_path.ends_with("Cinzel-VariableFont_wght.ttf"), "T9 the wordmark uses the supplied Cinzel variable font")
			_check(title_font != null and is_equal_approx(float(title_font.variation_opentype.get(2003265652, -1.0)), 500.0), "T9 the wordmark selects the variable font's 500 weight")
			wordmark.size = Vector2(1600.0, 180.0)
			wordmark.opening_span_ratio = 0.83
			wordmark.convergence = 0.0
			var opening_1920: float = wordmark.get_layout_width(1920.0)
			var opening_1280: float = wordmark.get_layout_width(1280.0)
			_check(is_equal_approx(opening_1920 / 1920.0, 0.83), "T9 opening glyph span fills 83% at 1920-wide resolution")
			_check(is_equal_approx(opening_1280 / 1280.0, 0.83), "T9 opening glyph span scales proportionally at 1280-wide resolution")
			var opening_800: float = wordmark.get_layout_width(800.0)
			_check(opening_800 <= 800.0 and opening_800 / 800.0 <= 0.86, "T9 opening glyph span stays within the viewport at smaller widths")
			wordmark.convergence = 0.5
			var middle_width: float = wordmark.get_layout_width(1920.0)
			_check(middle_width < opening_1920 and middle_width > wordmark.get_natural_width(), "T9 the middle title state continuously narrows toward the natural wordmark")
			wordmark.convergence = 1.0
			_check(is_equal_approx(wordmark.get_layout_width(1920.0), wordmark.get_natural_width()), "T9 final title uses Cinzel's measured natural width")
		else:
			_check(false, "T9 the title label uses the animated TitleWordmark renderer")
		_check(subtitle_label != null and subtitle_label.text == "A world with no familiar answers.", "T9 the subtitle label reads the designed line")
		intro.free()


# =============================================================================
# T10 — illustration cover-fit scaling
# =============================================================================
func _t10_illustration_scaling() -> void:
	print("T10 illustration scaling")
	var scene: PackedScene = load(PRESENTATION_SCENE_PATH)
	var wide := _placeholder_texture(400, 100)
	var tall := _placeholder_texture(100, 400)
	var frames := SpriteFrames.new()
	frames.add_animation(&"wide")
	frames.add_frame(&"wide", wide)
	frames.add_animation(&"tall")
	frames.add_frame(&"tall", tall)

	var sizes: Array[Vector2i] = [Vector2i(1920, 1080), Vector2i(1280, 720), Vector2i(800, 1200)]
	for viewport_size: Vector2i in sizes:
		var vp := SubViewport.new()
		vp.size = viewport_size
		_tree.root.add_child(vp)
		var p: Node = scene.instantiate()
		vp.add_child(p)
		await _tree.process_frame
		for entry in [["wide", wide], ["tall", tall]]:
			var anim_name: String = entry[0]
			var tex: Texture2D = entry[1]
			p.illustration.sprite_frames = frames
			p.illustration.animation = StringName(anim_name)
			p._resize_illustration()
			var scale: Vector2 = p.illustration.scale
			var tex_size := Vector2(float(tex.get_width()), float(tex.get_height()))
			var drawn: Vector2 = tex_size * scale
			var label := "%s @ %s" % [anim_name, viewport_size]
			_check(is_equal_approx(scale.x, scale.y), "T10 %s: aspect preserved (uniform scale)" % label)
			_check(
				drawn.x >= float(viewport_size.x) - 0.01 and drawn.y >= float(viewport_size.y) - 0.01,
				"T10 %s: viewport fully covered (%.1f x %.1f)" % [label, drawn.x, drawn.y]
			)
			_check(
				is_equal_approx(drawn.x, float(viewport_size.x)) or is_equal_approx(drawn.y, float(viewport_size.y)),
				"T10 %s: cover fit — exactly one axis matches the viewport (no over-stretch)" % label
			)
			_check(
				p.illustration.position.is_equal_approx(Vector2(viewport_size) * 0.5),
				"T10 %s: illustration centred" % label
			)
		# Invalid content: safe no-ops that never move the transform.
		var before: Vector2 = p.illustration.scale
		p.illustration.sprite_frames = null
		p._resize_illustration()
		_check(p.illustration.scale == before, "T10 %s: a null SpriteFrames is a safe no-op" % [viewport_size])
		var empty := SpriteFrames.new()
		empty.add_animation(&"empty")
		p.illustration.sprite_frames = empty
		p.illustration.animation = &"empty"
		p._resize_illustration()
		_check(p.illustration.scale == before, "T10 %s: an empty animation is a safe no-op" % [viewport_size])
		vp.queue_free()
		await _tree.process_frame

	# --- A multi-frame animation (a future illustration upgrade) runs through
	# --- the UNCHANGED presentation: the AnimatedSprite2D advances its frames
	# --- while the slide is on screen and the run completes normally.
	var multi := SpriteFrames.new()
	multi.add_animation(&"multi")
	multi.set_animation_speed(&"multi", 10.0)
	for i in 3:
		multi.add_frame(&"multi", _placeholder_texture(64, 64))
	var slide_script: GDScript = load("res://scripts/Cutscenes/CutsceneSlide.gd")
	var data_script: GDScript = load("res://scripts/Cutscenes/CutsceneData.gd")
	var multi_data: Resource = data_script.new()
	multi_data.sprite_frames = multi
	multi_data.reading_duration_sec = 0.3
	multi_data.typewriter_sec_per_char = 0.01
	var multi_slide: Resource = slide_script.new()
	multi_slide.animation = &"multi"
	multi_slide.shots = PackedStringArray(["multi frame test"])
	multi_data.slides.append(multi_slide)

	var p: Node = scene.instantiate()
	_tree.root.add_child(p)
	p.data = multi_data
	_finished_count = 0
	p.presentation_finished.connect(_on_presentation_finished)
	p.start()
	var frame_advanced: bool = await _wait_until(
		func(): return (p.get_node("Illustration") as AnimatedSprite2D).frame >= 1,
		6.0
	)
	_check(frame_advanced, "T10 a multi-frame animation advances through the unchanged presentation")
	var multi_done: bool = await _wait_until(func(): return _finished_count == 1, 12.0)
	_check(multi_done, "T10 the run completes with a multi-frame animation")
	p.queue_free()
	await _tree.process_frame
	await _wait_until(func(): return not _screen.is_cutscene_transitioning(), 6.0)


# =============================================================================
# T11 — audio configuration and lifecycle
# =============================================================================
func _t11_audio_configuration() -> void:
	print("T11 audio configuration")
	var scene: PackedScene = load(PRESENTATION_SCENE_PATH)
	_screen = _tree.root.get_node_or_null("TransitionScreen")
	var free_owner := await _wait_until(func(): return _screen == null or _screen.cutscene_owner() == null, 5.0)
	_check(free_owner, "T11 the cutscene system is free before the audio test")
	var long_text := "AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA"
	var p: Node = _spawn_presentation(scene, long_text)
	var player: AudioStreamPlayer = p.get_node("Audio/Writing")
	var label: Label = p.get_node("Narration/ShotLabel")

	_check(player.stream != null, "T11 the writing stream loads")
	_check(player.stream is AudioStreamOggVorbis, "T11 the writing sound is an OGG stream")
	_check(player.bus == &"Master", "T11 the writing player targets the Master bus (got '%s')" % player.bus)

	var player_count: int = 0
	for child in p.get_node("Audio").get_children():
		if child is AudioStreamPlayer:
			player_count += 1
	_check(player_count == 1, "T11 exactly one writing AudioStreamPlayer (overlap is impossible)")

	_finished_count = 0
	p.presentation_finished.connect(_on_presentation_finished)
	p.start()
	var playing_during_reveal := false
	var silent_during_hold := false
	var position_advanced := false
	var saw_playing := false
	var last_position: float = 0.0
	var deadline: int = Time.get_ticks_msec() + 14000
	while _finished_count == 0 and Time.get_ticks_msec() < deadline:
		if player.playing:
			saw_playing = true
			var pos: float = player.get_playback_position()
			if pos > last_position + 0.0001:
				position_advanced = true
			last_position = pos
			if label.visible_ratio > 0.0 and label.visible_ratio < 1.0:
				playing_during_reveal = true
		elif saw_playing and label.visible_ratio >= 1.0:
			silent_during_hold = true
		await _tree.process_frame
	_check(playing_during_reveal, "T11 audio plays while the text reveals")
	_check(silent_during_hold, "T11 audio is silent once the reveal completed (during the reading hold)")
	_check(position_advanced, "T11 the playback position genuinely advances (a non-vacuous check)")
	_check(_finished_count == 1, "T11 the run completed")
	_check(not player.playing, "T11 no audio continues after completion")

	# Stop and restart must handle the single player cleanly.
	p.start()
	await _wait_until(func(): return player.playing, 6.0)
	p.stop()
	await _tree.process_frame
	_check(not player.playing, "T11 stop() ends the audio")
	p.start()
	var restarted_audio := await _wait_until(func(): return player.playing, 6.0)
	_check(restarted_audio, "T11 a restart plays the audio again (no leaked or stuck player)")
	p.stop()
	p.queue_free()
	await _tree.process_frame
	await _wait_until(func(): return not _screen.is_cutscene_transitioning(), 6.0)


# =============================================================================
# T12 — cleanup and non-skippable behaviour
# =============================================================================
func _t12_cleanup_and_non_skippable() -> void:
	print("T12 cleanup and non-skippable")
	var scene: PackedScene = load(PRESENTATION_SCENE_PATH)
	_screen = _tree.root.get_node_or_null("TransitionScreen")
	var free_owner := await _wait_until(func(): return _screen == null or _screen.cutscene_owner() == null, 5.0)
	_check(free_owner, "T12 the cutscene system is free before this test")
	var long_text := "AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA"

	# --- Non-skippable: the presentation declares no input handler, and
	# --- constant keyboard/mouse/gamepad input cannot shorten the sequence.
	var p: Node = _spawn_presentation(scene, long_text)
	var script: Script = p.get_script()
	var handler_names: Array[String] = [
		"_input", "_unhandled_input", "_unhandled_key_input", "_gui_input", "_input_event", "_shortcut_input",
	]
	var declared: Array[String] = []
	for method in script.get_script_method_list():
		if String(method["name"]) in handler_names:
			declared.append(String(method["name"]))
	_check(declared.is_empty(), "T12 the presentation declares no input handler (non-skippable by construction): %s" % str(declared))

	_finished_count = 0
	p.presentation_finished.connect(_on_presentation_finished)
	var t0: int = Time.get_ticks_msec()
	p.start()
	var injected: int = 0
	var deadline: int = Time.get_ticks_msec() + 14000
	while _finished_count == 0 and Time.get_ticks_msec() < deadline:
		_inject_advance_inputs()
		injected += 1
		await _tree.process_frame
	var total_ms: int = Time.get_ticks_msec() - t0
	_check(_finished_count == 1, "T12 the run completed under constant input")
	_check(injected > 10, "T12 input was actually delivered during the run (%d bursts)" % injected)
	_check(
		total_ms > 3000,
		"T12 input cannot skip the sequence (ran %d ms — at least the pair + full reveal + hold)" % total_ms
	)
	p.queue_free()
	await _tree.process_frame

	# --- Cleanup on stop(): ownership, overlay, audio, illustration, signals.
	var p2: Node = _spawn_presentation(scene, long_text)
	var player2: AudioStreamPlayer = p2.get_node("Audio/Writing")
	var label2: Label = p2.get_node("Narration/ShotLabel")
	var art2: AnimatedSprite2D = p2.get_node("Illustration")
	_finished_count = 0
	p2.presentation_finished.connect(_on_presentation_finished)
	p2.start()
	await _wait_until(func(): return bool(_screen.is_cutscene_transitioning()), 3.0)
	p2.stop()
	await _tree.process_frame
	_check(not p2.is_running(), "T12 stop(): the run reports not running")
	_check(not player2.playing, "T12 stop(): the audio stopped")
	_check(String(label2.text).is_empty(), "T12 stop(): the narration cleared")
	_check(not art2.visible, "T12 stop(): the illustration hidden")
	_check(_finished_count == 0, "T12 stop(): an interrupted run emits no completion")
	var clean2 := await _wait_until(
		func(): return not _screen.is_cutscene_transitioning() and _screen.cutscene_owner() == null,
		6.0
	)
	_check(clean2, "T12 stop(): the overlay and ownership end clean")
	_check(not _screen.cutscene_dissolve.visible and _cutscene_progress() < 0.001, "T12 stop(): no ink left and progress reset")
	p2.queue_free()
	await _tree.process_frame


# =============================================================================
# T13 — slide-owned cinematic movement
func _t13_illustration_movement() -> void:
	print("T13 illustration movement")
	var authored: CutsceneData = load(DATA_PATH)
	var config_ok := authored != null and authored.slides.size() == 6
	var varied_paths := false
	if config_ok:
		var first_slide: CutsceneSlide = authored.slides[0]
		for slide: CutsceneSlide in authored.slides:
			config_ok = config_ok and slide.movement_zoom >= 0.0 and slide.movement_zoom <= 0.0125
			config_ok = config_ok and absf(slide.movement_pan.x) <= slide.movement_zoom * 0.5
			config_ok = config_ok and absf(slide.movement_pan.y) <= slide.movement_zoom * 0.5
			varied_paths = varied_paths or not is_equal_approx(slide.movement_zoom, first_slide.movement_zoom) or not slide.movement_pan.is_equal_approx(first_slide.movement_pan)
	_check(config_ok, "T13 every Introduction slide has restrained zoom and pan that preserve viewport coverage")
	_check(varied_paths, "T13 the six images use individualized movement paths")

	var scene: PackedScene = load(PRESENTATION_SCENE_PATH)
	var source_frames: SpriteFrames = load(FRAMES_PATH)
	var animation := &"01_the_world_outside"
	var slide_script: GDScript = load("res://scripts/Cutscenes/CutsceneSlide.gd")
	var data_script: GDScript = load("res://scripts/Cutscenes/CutsceneData.gd")
	var sample_data: Resource = data_script.new()
	sample_data.sprite_frames = source_frames
	sample_data.reading_duration_sec = 0.15
	sample_data.typewriter_sec_per_char = 0.01
	var sample_slide: Resource = slide_script.new()
	sample_slide.animation = animation
	sample_slide.shots = PackedStringArray(["first shot", "second shot"])
	sample_slide.movement_zoom = 0.01
	sample_slide.movement_pan = Vector2(0.002, 0.0)
	sample_slide.movement_duration_sec = 4.0
	sample_data.slides.append(sample_slide)

	var p: Node = scene.instantiate()
	_tree.root.add_child(p)
	p.data = sample_data
	var art: AnimatedSprite2D = p.get_node("Illustration")
	p.start()
	var shown := await _wait_until(func(): return art.visible and p._slide_index == 0 and p._shot_index == 0, 6.0)
	_check(shown, "T13 the first slide reaches its narration with movement active")
	if shown:
		var movement: Tween = p._movement_tween
		_check(p.get_node("Atmosphere").visible and p.get_node("AtmosphericDust").visible, "T13 reusable atmospheric layers are active with the illustration")
		var dust_layer: Control = p.get_node("AtmosphericDust") as Control
		var atmosphere_material: ShaderMaterial = (p.get_node("Atmosphere") as ColorRect).material as ShaderMaterial
		_check(dust_layer.get("particle_count") >= 20 and dust_layer.get("max_opacity") >= 0.14, "T13 the active dust layer has a visible, varied particle population")
		_check(is_equal_approx(float(dust_layer.get("effect_strength")), float(sample_slide.get("atmosphere_strength"))), "T13 dust intensity follows the active slide's authored atmosphere setting")
		_check(atmosphere_material != null and float(atmosphere_material.get_shader_parameter("upper_haze_strength")) >= 0.15, "T13 the reusable shader carries the pale upper-mist layer")
		var start_scale: float = art.scale.x
		var start_position: Vector2 = art.position
		var second_shot := await _wait_until(func(): return p._shot_index == 1, 4.0)
		_check(second_shot and p._movement_tween == movement, "T13 movement continues across narration shots without restarting")
		await _tree.create_timer(0.7).timeout
		_check(art.scale.x > start_scale and art.position.x > start_position.x, "T13 zoom and lateral drift advance smoothly toward the slide endpoint")
		var viewport: Vector2 = p.get_viewport_rect().size
		var texture: Texture2D = source_frames.get_frame_texture(animation, 0)
		var rendered: Vector2 = Vector2(texture.get_width(), texture.get_height()) * art.scale
		_check(rendered.x >= viewport.x - 0.01 and rendered.y >= viewport.y - 0.01, "T13 the viewport remains covered during zoom and pan")
		_tree.paused = true
		var frozen_scale: float = art.scale.x
		var frozen_position: Vector2 = art.position
		await _tree.create_timer(0.25).timeout
		_check(is_equal_approx(art.scale.x, frozen_scale) and art.position.is_equal_approx(frozen_position), "T13 pausing freezes the slide movement")
		_tree.paused = false
		p.stop()
		_check(not p.get_node("Atmosphere").visible and not p.get_node("AtmosphericDust").visible, "T13 stop() clears the illustration atmosphere")
		var stopped_scale: Vector2 = art.scale
		var stopped_position: Vector2 = art.position
		await _tree.create_timer(0.2).timeout
		_check(art.scale.is_equal_approx(stopped_scale) and art.position.is_equal_approx(stopped_position), "T13 stop() ends both movement tracks")
	p.queue_free()
	await _tree.process_frame
	await _wait_until(func(): return not _screen.is_cutscene_transitioning(), 6.0)

# T14 — cutscene audio cues: the data-driven audio timeline
# =============================================================================
func _t14_cutscene_audio_cues() -> void:
	print("T14 cutscene audio cues")

	# --- A. The introduction's cue table (from the real data resource).
	var data: Resource = load(DATA_PATH)
	var cues: Array = data.get("audio_cues")
	_check(cues.size() == 6, "T14 the introduction declares six cues (five sounds; the knock plays twice)")
	if cues.size() != 6:
		return
	var expected: Array = [
		# file, start, volume, fade_in, fade_out, end
		["Amb1.ogg", -2.0, -1.0, 0.0, 2.5, 24.68],
		["Amb2.ogg", 8.09, -14.0, 1.0, 1.0, 98.4],
		["Crow.ogg", 16.41, -10.6, 0.0, 0.0, 0.0],
		["door_knock.ogg", 70.14, -24.7, 0.0, 0.0, 0.0],
		["door_knock.ogg", 74.48, -24.7, 0.0, 0.0, 0.0],
		["The_Veil.ogg", 90.95, -13.2, 0.0, 0.0, 0.0],
	]
	for i in cues.size():
		var cue: CutsceneAudioCue = cues[i]
		var want: Array = expected[i]
		var file_ok: bool = cue.stream != null and String(cue.stream.resource_path).get_file() == String(want[0])
		var values_ok: bool = (
			is_equal_approx(cue.start_sec, float(want[1]))
			and is_equal_approx(cue.volume_db, float(want[2]))
			and is_equal_approx(cue.fade_in_sec, float(want[3]))
			and is_equal_approx(cue.fade_out_sec, float(want[4]))
			and is_equal_approx(cue.end_sec, float(want[5]))
		)
		_check(file_ok and values_ok, "T14 cue %d matches the recorded timeline (%s start=%.2f vol=%.1f fin=%.1f fout=%.1f end=%.2f)" % [i, want[0], cue.start_sec, cue.volume_db, cue.fade_in_sec, cue.fade_out_sec, cue.end_sec])
	_check(not cues[2].loop and not cues[3].loop and not cues[4].loop, "T14 the bird and the knocks never loop")
	_check(is_equal_approx(cues[0].end_sec - cues[0].fade_out_sec, 22.18), "T14 Amb1's fade-out begins at 00:00:22:18 and runs 2.5 s to 24.68")
	_check(is_equal_approx(cues[0].start_sec, -2.0), "T14 Amb1 pre-rolls 2 s before the first transition (its negative start)")
	_check(is_equal_approx(cues[1].end_sec, 98.4) and cues[1].end_sec < 99.5, "T14 Amb2's fade is aligned to the cutscene teardown (98.40, not the unsupportable 99.50)")
	_check(is_equal_approx(cues[1].end_sec - cues[1].fade_out_sec, 97.4), "T14 Amb2's 1 s fade-out runs 97.40 -> 98.40")

	# --- A2. The REAL data's timeline arms correctly (one-frame probe): the
	# introduction's own presentation derives its 2 s pre-roll and already has
	# Amb1 playing, on Master, at its authored level.
	_screen = _tree.root.get_node_or_null("TransitionScreen")
	var real_scene: PackedScene = load(PRESENTATION_SCENE_PATH)
	var real_node: Node = real_scene.instantiate()
	_tree.root.add_child(real_node)
	await _tree.process_frame
	real_node.data = data
	real_node.start()
	_check(is_equal_approx(float(real_node._cue_preroll_sec), 2.0), "T14 the real introduction derives its 2.0 s pre-roll from Amb1's negative start")
	var real_cue_player: AudioStreamPlayer = _cue_player(real_node, 0)
	_check(
		real_cue_player != null
		and real_cue_player.stream != null
		and String(real_cue_player.stream.resource_path).get_file() == "Amb1.ogg",
		"T14 the real pre-roll cue (Amb1) is armed and playing"
	)
	_check(
		real_cue_player != null and real_cue_player.bus == &"Master" and is_equal_approx(real_cue_player.volume_db, -1.0),
		"T14 Amb1 plays on the Master bus at its authored -1.0 dB"
	)
	# stop() DURING the pre-roll: the run cancels, the cue is freed, nothing
	# keeps playing.
	real_node.stop()
	await _tree.process_frame
	_check(_count_cue_players(real_node) == 0 and not bool(real_node._cue_timeline_active), "T14 stop() during the pre-roll cancels the run and frees the pre-roll cue")
	real_node.queue_free()
	await _tree.process_frame
	await _wait_until(func(): return not _screen.is_cutscene_transitioning() and _screen.cutscene_owner() == null, 6.0)

	# --- B. Runtime behaviour on a synthetic timeline (fast pacing).
	var scene: PackedScene = load(PRESENTATION_SCENE_PATH)
	_screen = _tree.root.get_node_or_null("TransitionScreen")
	var free_owner := await _wait_until(func(): return _screen == null or _screen.cutscene_owner() == null, 5.0)
	_check(free_owner, "T14 the cutscene system is free before the timeline test")
	var long_text := "AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA"
	var cue_specs: Array = [
		# path, start, volume, fade_in, fade_out, end, loop
		["res://Assets/Cutscenes/Introduction/Audio/Amb1.ogg", -1.0, -1.0, 0.0, 0.5, 2.5, false],
		["res://Assets/Cutscenes/Introduction/Audio/Crow.ogg", 1.0, -10.6, 0.0, 0.0, 0.0, false],
		["res://Assets/Cutscenes/Introduction/Audio/The_Veil.ogg", 4.5, -13.2, 0.0, 0.0, 0.0, false],
		["res://Assets/audio/Environments/Exterior/amb1_ext.ogg", 0.5, 0.0, 0.0, 0.0, 0.0, true],
	]
	var p: Node = scene.instantiate()
	_tree.root.add_child(p)
	p.data = _build_cued_data(cue_specs, [["03_the_faces_on_the_page", [long_text]], ["01_the_world_outside", [long_text]]])
	p.data.reading_duration_sec = 0.6
	_finished_count = 0
	p.presentation_finished.connect(_on_presentation_finished)
	await _tree.process_frame

	var t_start: int = Time.get_ticks_msec()
	p.start()
	_check(is_equal_approx(float(p._cue_preroll_sec), 1.0), "T14 the pre-roll is derived from the most negative cue start (1.0 s)")
	var cue_a_player: AudioStreamPlayer = _cue_player(p, 0)
	_check(cue_a_player != null and cue_a_player.playing, "T14 the pre-roll cue is already playing when start() arms the timeline")
	if cue_a_player != null:
		_check(cue_a_player.get_playback_position() < 0.5, "T14 the pre-roll cue plays from the source's beginning")

	# The first transition must wait out the pre-roll, and the pre-roll cue
	# must already be genuinely playing by then (never started AT the
	# transition).
	var transition_at: int = -1
	var position_at_transition: float = -1.0
	var deadline: int = Time.get_ticks_msec() + 4000
	while Time.get_ticks_msec() < deadline:
		if bool(_screen.is_cutscene_transitioning()):
			transition_at = Time.get_ticks_msec() - t_start
			if cue_a_player != null:
				position_at_transition = cue_a_player.get_playback_position()
			break
		await _tree.process_frame
	_check(transition_at >= 900 and transition_at <= 1400, "T14 the first transition waited out the pre-roll (%d ms after start(); ~1000 expected)" % transition_at)
	_check(position_at_transition >= 0.8, "T14 the pre-roll cue did NOT start at the transition — it was already %.2f s in" % position_at_transition)

	# --- Sampling loop: the whole synthetic timeline (~8.7 s + a 0.7 s pause).
	var cue_a_full_ok := false
	var cue_a_fade_mid_ok := false
	var cue_a_ended_ok := false
	var bus_ok := true
	var cue_b_before_slide: float = -1.0
	var cue_b_after_slide: float = -1.0
	var slide_change_seen := false
	var slide_change_at: int = 0
	var cue_c_elapsed: float = -1.0
	var cue_c_volume_ok := false
	var cue_d_loop_ok := false
	var overlap_ok := false
	var pause_done := false
	var pause_ok := true
	var tail_ok := false
	var deadline2: int = Time.get_ticks_msec() + 20000
	while Time.get_ticks_msec() < deadline2:
		var elapsed: float = float(p._cue_elapsed)
		for child in (p.get_node("Audio/Cues") as Node).get_children():
			var cue_player: AudioStreamPlayer = child as AudioStreamPlayer
			if cue_player != null and cue_player.bus != &"Master":
				bus_ok = false
		var player_a: AudioStreamPlayer = _cue_player(p, 0)
		if player_a != null and elapsed >= 1.6 and elapsed <= 2.8 and absf(player_a.volume_db - -1.0) < 0.01:
			cue_a_full_ok = true
		if player_a != null and elapsed >= 3.2 and elapsed <= 3.45 and player_a.volume_db > -25.0 and player_a.volume_db < -6.0:
			cue_a_fade_mid_ok = true
		if elapsed > 3.7 and _cue_done(p, 0):
			cue_a_ended_ok = true
		var player_b: AudioStreamPlayer = _cue_player(p, 1)
		if player_b != null and player_b.playing:
			if p._slide_index == 0:
				cue_b_before_slide = player_b.get_playback_position()
			else:
				# Capture the "after" position a quarter of a second past the
				# first sighting of the new slide, so the comparison spans the
				# switch instead of two adjacent frames.
				if not slide_change_seen:
					slide_change_seen = true
					slide_change_at = Time.get_ticks_msec()
				elif cue_b_after_slide < 0.0 and Time.get_ticks_msec() - slide_change_at >= 250:
					cue_b_after_slide = player_b.get_playback_position()
		var player_c: AudioStreamPlayer = _cue_player(p, 2)
		if player_c != null and cue_c_elapsed < 0.0:
			cue_c_elapsed = elapsed
			cue_c_volume_ok = absf(player_c.volume_db - -13.2) < 0.01
		var player_d: AudioStreamPlayer = _cue_player(p, 3)
		if player_d != null and player_d.playing:
			var loop_value: Variant = player_d.stream.get("loop")
			if loop_value is bool and bool(loop_value):
				cue_d_loop_ok = true
		if elapsed >= 5.7 and elapsed <= 6.6:
			var playing_now: int = 0
			for index in 4:
				var pl: AudioStreamPlayer = _cue_player(p, index)
				if pl != null and pl.playing:
					playing_now += 1
			if playing_now >= 2:
				overlap_ok = true
		if not pause_done and elapsed >= 4.6:
			# Pause mid-timeline: the clock, the players and cue FIRE times all
			# freeze; a cue due during the pause must not start under it.
			pause_done = true
			_tree.paused = true
			var elapsed_at_pause: float = float(p._cue_elapsed)
			var pos_b_at_pause: float = player_b.get_playback_position() if player_b != null else -1.0
			await _tree.create_timer(0.7).timeout
			if not is_equal_approx(float(p._cue_elapsed), elapsed_at_pause):
				pause_ok = false
			if _cue_player(p, 2) != null:
				pause_ok = false
			if player_b != null and absf(player_b.get_playback_position() - pos_b_at_pause) > 0.05:
				pause_ok = false
			if player_b != null and (not player_b.stream_paused or player_b.playing):
				pause_ok = false
			_tree.paused = false
			await _tree.process_frame
			if player_b != null and not player_b.playing:
				pause_ok = false
		if _finished_count == 1 and elapsed < 9.4:
			var player_c_tail: AudioStreamPlayer = _cue_player(p, 2)
			if player_c_tail != null and player_c_tail.playing:
				tail_ok = true
		if _finished_count == 1 and elapsed > 9.4:
			break
		await _tree.process_frame
	_check(bus_ok, "T14 every cue player is Master-routed")
	_check(cue_a_full_ok, "T14 a cue plays at its authored volume before its fade (Amb1 at -1.0 dB)")
	_check(cue_a_fade_mid_ok, "T14 the fade-out is a smooth ramp (a mid-fade sample sits between full and silent)")
	_check(cue_a_ended_ok, "T14 a scheduled end stops the cue exactly at its end time")
	_check(cue_b_before_slide > 0.0 and cue_b_after_slide > cue_b_before_slide and cue_b_after_slide > 2.4, "T14 a cue does not restart when the illustration changes (%.2f s -> %.2f s across the slide)" % [cue_b_before_slide, cue_b_after_slide])
	_check(cue_c_elapsed > 0.0 and absf(cue_c_elapsed - 5.5) < 0.15, "T14 a later cue starts at its absolute timeline time (%.2f vs 5.50)" % cue_c_elapsed)
	_check(cue_c_volume_ok, "T14 a cue without a fade starts at its authored volume (-13.2 dB)")
	_check(cue_d_loop_ok, "T14 a loop-permitted cue loops its stream (loop true on the player's copy)")
	_check(overlap_ok, "T14 overlapping cues play simultaneously (independent players)")
	_check(pause_done and pause_ok, "T14 pause freezes the clock, the players and cue firing; unpause resumes")
	_check(tail_ok, "T14 the timeline keeps running past the illustration run (the tail reaches the title phase)")

	# --- Cleanup on stop() and teardown.
	p.stop()
	await _tree.process_frame
	_check(_count_cue_players(p) == 0, "T14 stop() frees every cue player")
	_check(not bool(p._cue_timeline_active), "T14 stop() ends the cue timeline")
	p.queue_free()
	await _tree.process_frame

	var p2: Node = scene.instantiate()
	_tree.root.add_child(p2)
	p2.data = _build_cued_data([cue_specs[3]], [["03_the_faces_on_the_page", [long_text]]])
	p2.data.reading_duration_sec = 5.0
	p2.start()
	var armed := await _wait_until(func(): return _cue_player(p2, 0) != null and _cue_player(p2, 0).playing, 5.0)
	_check(armed, "T14 the teardown probe has a cue playing")
	_tree.root.remove_child(p2)
	await _tree.process_frame
	_check(_count_cue_players(p2) == 0, "T14 teardown (leaving the tree) frees every cue player")
	_check(not bool(p2._cue_timeline_active), "T14 teardown ends the cue timeline")
	p2.free()
	await _tree.process_frame
	await _wait_until(func(): return not _screen.is_cutscene_transitioning() and _screen.cutscene_owner() == null, 6.0)

	# --- C. A rejected (BUSY) or invalid run arms nothing.
	var holder: Node = _spawn_presentation(scene, long_text)
	holder.start()
	await _wait_until(func(): return bool(_screen.is_cutscene_transitioning()), 3.0)
	var busy_node: Node = scene.instantiate()
	_tree.root.add_child(busy_node)
	await _tree.process_frame
	busy_node.data = _build_cued_data(cue_specs, [["03_the_faces_on_the_page", [long_text]]])
	var busy_result: int = await busy_node.start()
	_check(busy_result == CutscenePresentation.StartResult.BUSY, "T14 BUSY: the second presentation is rejected (got %d)" % busy_result)
	_check(not bool(busy_node._cue_timeline_active) and _count_cue_players(busy_node) == 0, "T14 BUSY: the rejected run armed no cue audio")
	busy_node.queue_free()
	holder.stop()
	holder.queue_free()
	await _tree.process_frame
	await _wait_until(func(): return not _screen.is_cutscene_transitioning() and _screen.cutscene_owner() == null, 6.0)

	var invalid_node: Node = scene.instantiate()
	_tree.root.add_child(invalid_node)
	await _tree.process_frame
	invalid_node.data = _build_cued_data([["", 1.0, 0.0, 0.0, 0.0, 0.0, false]], [["03_the_faces_on_the_page", [long_text]]])
	var invalid_result: int = await invalid_node.start()
	_check(invalid_result == CutscenePresentation.StartResult.INVALID_DATA, "T14 INVALID: a cue without a stream is rejected (got %d)" % invalid_result)
	_check(not bool(invalid_node._cue_timeline_active) and _count_cue_players(invalid_node) == 0, "T14 INVALID: the failed run armed no cue audio")
	invalid_node.queue_free()
	await _tree.process_frame


# =============================================================================
# T15 — the AudioManager image-swipe sound on illustration transitions
# =============================================================================
func _t15_image_swipe() -> void:
	print("T15 image swipe")
	var audio_manager: Node = _tree.root.get_node_or_null("AudioManager")
	_check(audio_manager != null, "T15 the AudioManager autoload is present")
	if audio_manager == null:
		return
	var swipe: AudioStreamPlayer = audio_manager.get_node_or_null("Cutscenes/ImageSwipe") as AudioStreamPlayer
	_check(swipe != null, "T15 the AudioManager scene owns the ImageSwipe player")
	if swipe == null:
		return
	_check(swipe.bus == &"Master", "T15 the swipe player is Master-routed (got '%s')" % swipe.bus)
	_check(swipe.stream != null and String(swipe.stream.resource_path).get_file() == "Image_Swipe.ogg", "T15 the swipe player carries Image_Swipe.ogg")
	_check(audio_manager.has_method("play_image_swipe"), "T15 AudioManager exposes the play_image_swipe() API")
	swipe.stop()
	await _tree.process_frame
	_check(not swipe.playing, "T15 the swipe is silent at rest")

	var scene: PackedScene = load(PRESENTATION_SCENE_PATH)
	_screen = _tree.root.get_node_or_null("TransitionScreen")
	var free_owner := await _wait_until(func(): return _screen == null or _screen.cutscene_owner() == null, 5.0)
	_check(free_owner, "T15 the cutscene system is free before the swipe test")

	# --- A. Gameplay fades never trigger the swipe.
	var watcher_a := {"played": false}
	var watch_a := func() -> void:
		var deadline: int = Time.get_ticks_msec() + 3000
		while Time.get_ticks_msec() < deadline:
			if swipe.playing:
				watcher_a["played"] = true
			await _tree.process_frame
	watch_a.call()
	_screen.fade_to_black()
	await _screen.fade_to_normal()
	await _tree.create_timer(0.6).timeout
	_check(not bool(watcher_a["played"]), "T15 a gameplay fade (fade_to_black/normal) never triggers the swipe")

	# --- B. One swipe per incoming-illustration transition (the first too).
	var long_text := "AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA"
	var p: Node = scene.instantiate()
	_tree.root.add_child(p)
	p.data = _build_fast_data([["03_the_faces_on_the_page", [long_text]], ["01_the_world_outside", [long_text]]])
	p.data.reading_duration_sec = 0.6
	_finished_count = 0
	p.presentation_finished.connect(_on_presentation_finished)
	await _tree.process_frame
	var plays := {"count": 0}
	var was_playing := false
	var watch_b := func() -> void:
		var deadline: int = Time.get_ticks_msec() + 12000
		while Time.get_ticks_msec() < deadline:
			if swipe.playing and not was_playing:
				plays["count"] = int(plays["count"]) + 1
			was_playing = swipe.playing
			await _tree.process_frame
	watch_b.call()
	p.start()
	var started := await _wait_until(func(): return swipe.playing, 4.0)
	_check(started, "T15 the first incoming illustration triggers the swipe")
	var saw_transitioning := false
	var settled_position: float = -1.0
	var deadline: int = Time.get_ticks_msec() + 5000
	while Time.get_ticks_msec() < deadline:
		if bool(_screen.is_cutscene_transitioning()):
			saw_transitioning = true
		elif saw_transitioning:
			settled_position = swipe.get_playback_position()
			break
		await _tree.process_frame
	_check(int(plays["count"]) == 1, "T15 the first transition played the swipe exactly once (got %d)" % int(plays["count"]))
	_check(settled_position >= 0.9, "T15 the reveal phase did NOT restart it (%.2f s at the settle; the pair is 1.05 s)" % settled_position)
	var second := await _wait_until(func(): return int(plays["count"]) >= 2, 8.0)
	_check(second, "T15 the second incoming illustration triggers the swipe again")
	var done := await _wait_until(func(): return _finished_count == 1, 12.0)
	_check(done, "T15 the run completed")
	await _tree.create_timer(0.3).timeout
	_check(int(plays["count"]) == 2, "T15 exactly two swipes for two incoming transitions (got %d)" % int(plays["count"]))

	# --- C. Recovery/reset is not an incoming-illustration transition.
	var owner_node := Node.new()
	owner_node.name = "T15CoverOwner"
	_tree.root.add_child(owner_node)
	_check(_screen.acquire_cutscene(owner_node), "T15 a raw owner can acquire the cutscene system")
	var count_before: int = int(plays["count"])
	var cover_runner := func() -> void:
		await _screen.cutscene_cover(owner_node)
	cover_runner.call()
	await _wait_until(func(): return bool(_screen.is_cutscene_transitioning()), 3.0)
	_screen.cutscene_reset(owner_node)
	await _tree.create_timer(0.4).timeout
	_screen.release_cutscene(owner_node)
	owner_node.queue_free()
	await _tree.process_frame
	_check(int(plays["count"]) == count_before, "T15 a raw cover/recovery reset never plays the swipe")

	await _wait_until(func(): return not swipe.playing, 3.0)
	_check(not swipe.playing, "T15 the swipe is a one-shot that ends by itself (no loop)")
	p.queue_free()
	await _tree.process_frame
	await _wait_until(func(): return not _screen.is_cutscene_transitioning(), 6.0)


# =============================================================================
# Helpers
# =============================================================================

## Instantiates the presentation scene under the tree root with a synthetic
## one-slide fast CutsceneData (so a single long shot is easy to interrupt).
func _spawn_presentation(scene: PackedScene, text: String) -> Node:
	var p: Node = scene.instantiate()
	_tree.root.add_child(p)
	p.data = _build_fast_data([["03_the_faces_on_the_page", [text]]])
	return p


## A texture of a given size with no image data — enough for the cover-fit math
## (get_width/get_height), and cheap to build. Uses PlaceholderTexture2D so no
## asset or import is involved.
func _placeholder_texture(width: int, height: int) -> Texture2D:
	var tex := PlaceholderTexture2D.new()
	tex.size = Vector2(float(width), float(height))
	return tex


## Fires one burst of "advance" input of every kind through the real input
## pipeline, so a presentation that read input could not hide it.
func _inject_advance_inputs() -> void:
	for pressed in [true, false]:
		var action := InputEventAction.new()
		action.action = &"ui_accept"
		action.pressed = pressed
		Input.parse_input_event(action)

		var key := InputEventKey.new()
		key.physical_keycode = KEY_SPACE
		key.pressed = pressed
		Input.parse_input_event(key)

		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.position = Vector2(100, 100)
		click.pressed = pressed
		Input.parse_input_event(click)

		var pad := InputEventJoypadButton.new()
		pad.button_index = JOY_BUTTON_A
		pad.pressed = pressed
		Input.parse_input_event(pad)


## Builds a synthetic fast CutsceneData for runtime tests:
## specs = [[animation_name, [shot, ...]], ...]
func _build_fast_data(specs: Array) -> Resource:
	var slide_script: GDScript = load("res://scripts/Cutscenes/CutsceneSlide.gd")
	var data_script: GDScript = load("res://scripts/Cutscenes/CutsceneData.gd")
	var data = data_script.new()
	data.sprite_frames = load(FRAMES_PATH)
	data.reading_duration_sec = 0.4
	data.typewriter_sec_per_char = 0.02
	for spec in specs:
		var slide = slide_script.new()
		slide.animation = StringName(spec[0])
		var shots := PackedStringArray()
		for text in spec[1]:
			shots.append(text)
		slide.shots = shots
		data.slides.append(slide)
	return data


## Builds a synthetic CutsceneData with audio cues (the runtime cue tests).
## specs: [[stream_path, start, volume_db, fade_in, fade_out, end, loop], ...]
func _build_cued_data(cue_specs: Array, slide_specs: Array) -> Resource:
	var data: Resource = _build_fast_data(slide_specs)
	var cue_script: GDScript = load("res://scripts/Cutscenes/CutsceneAudioCue.gd")
	for spec in cue_specs:
		var cue: Variant = cue_script.new()
		var stream_path: String = String(spec[0])
		cue.stream = load(stream_path) if not stream_path.is_empty() else null
		cue.start_sec = float(spec[1])
		cue.volume_db = float(spec[2])
		cue.fade_in_sec = float(spec[3])
		cue.fade_out_sec = float(spec[4])
		cue.end_sec = float(spec[5])
		cue.loop = bool(spec[6])
		data.audio_cues.append(cue)
	return data


## The cue's live AudioStreamPlayer, or null while the cue has none (not yet
## due, finished, or never armed).
func _cue_player(p: Node, index: int) -> AudioStreamPlayer:
	for runtime in p._cue_runtimes:
		if int(runtime.index) == index:
			return runtime.player as AudioStreamPlayer
	return null


## True once the cue has finished (its scheduled end arrived or its whole
## source played out).
func _cue_done(p: Node, index: int) -> bool:
	for runtime in p._cue_runtimes:
		if int(runtime.index) == index:
			return bool(runtime.done)
	return false


## The number of AudioStreamPlayer children under the presentation's cue
## container (0 once every cue has been cleaned up).
func _count_cue_players(p: Node) -> int:
	var container: Node = p.get_node_or_null("Audio/Cues")
	if container == null:
		return -1
	var count: int = 0
	for child in container.get_children():
		if child is AudioStreamPlayer:
			count += 1
	return count


## The cover-fit scale for a texture in a viewport (mirrors the presentation's
## own calculation, re-derived here so the test is an independent check).
func _cover_scale(tex: Texture2D, viewport: Vector2) -> float:
	return maxf(viewport.x / float(tex.get_width()), viewport.y / float(tex.get_height()))


func _cutscene_progress() -> float:
	var dissolve: ColorRect = _screen.cutscene_dissolve
	var material: ShaderMaterial = dissolve.material as ShaderMaterial
	if material == null:
		return -1.0
	return float(material.get_shader_parameter(&"progress"))


## Polls a predicate until it is true or the timeout elapses.
func _wait_until(predicate: Callable, timeout_sec: float) -> bool:
	var deadline: int = Time.get_ticks_msec() + int(timeout_sec * 1000.0)
	while Time.get_ticks_msec() < deadline:
		if predicate.call():
			return true
		await _tree.create_timer(0.03).timeout
	return bool(predicate.call())


func _on_presentation_finished() -> void:
	_finished_count += 1


func _on_stop_finished() -> void:
	_stop_finished_count += 1


func _on_t_started() -> void:
	_t_started += 1


func _on_t_black() -> void:
	_t_black += 1


func _on_t_ended() -> void:
	_t_ended += 1


func _check(condition: bool, label: String) -> void:
	_checks += 1
	if condition:
		return
	_failures += 1
	print("FAIL: ", label)


## Removes the isolated profile's save fixtures so a previous run cannot
## leak into this one (paths must match GameState.SAVE_PATH / BACKUP_PATH;
## the _init() redirect guarantees this only touches the isolated profile).
func _remove_isolated_save_fixtures() -> void:
	for path: String in [
		"user://game_progress.save",
		"user://game_progress.backup",
		"user://game_progress.save.tmp",
	]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
