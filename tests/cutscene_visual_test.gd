extends Control

## cutscene_visual_test.gd — LIVE visual harness for the introduction (NOT
## part of the game; test-only).
##
## Runs the real introduction scene with shortened reading holds and title
## pacing so the whole sequence can be screenshot-verified in about 25
## seconds instead of the authored ~95. Everything else is the production
## path: the real presentation scene, the real SpriteFrames/data resources
## (duplicated, timings only), the real cutscene transitions, the real
## title card. `destination_scene_path` is emptied so the sequence stops on
## the title card instead of handing off to gameplay.
##
## It prints a timeline to the output log ("[cutscene_visual] t=…") so a
## screenshot run can target a specific slide/shot/moment by duration.
##
## Usage: run tests/cutscene_visual_test.tscn in the editor.

const READING_SEC := 0.45
const TYPEWRITER_SEC_PER_CHAR := 0.02

var _intro: Control = null
var _last_shot_key: String = ""
var _title_reported: bool = false
var _captured_slides: Dictionary = {}
var _captured_title_states: Dictionary = {}
var _capture_directory: String = ""


func _ready() -> void:
	var viewport_size: Vector2 = get_viewport_rect().size
	_capture_directory = "res://tests/visual-captures-%dx%d" % [roundi(viewport_size.x), roundi(viewport_size.y)]
	print("[cutscene_visual] harness ready — reading=%.2fs typewriter=%.3fs/char" % [READING_SEC, TYPEWRITER_SEC_PER_CHAR])
	var scene: PackedScene = load("res://scenes/Cutscenes/Introduction/introduction.tscn")
	_intro = scene.instantiate()
	if _intro == null:
		push_error("cutscene_visual_test: could not instantiate the introduction.")
		return

	# Shortened pacing through the scene's documented override points.
	var real_data = load("res://resources/Cutscenes/Introduction/introduction_data.tres")
	var fast_data = real_data.duplicate()
	fast_data.reading_duration_sec = READING_SEC
	fast_data.typewriter_sec_per_char = TYPEWRITER_SEC_PER_CHAR
	var presentation: Node = _intro.get_node("CutscenePresentation")
	presentation.data = fast_data

	_intro.destination_scene_path = ""
	_intro.title_fade_in_sec = 0.5
	_intro.title_line_delay_sec = 0.3
	_intro.subtitle_fade_in_sec = 0.4
	_intro.title_hold_sec = 100000.0

	add_child(_intro)


func _process(_delta: float) -> void:
	if _intro == null or not is_instance_valid(_intro):
		return
	var presentation: Node = _intro.get_node_or_null("CutscenePresentation")
	if presentation != null:
		var key: String = "%d-%d" % [int(presentation._slide_index), int(presentation._shot_index)]
		if key != _last_shot_key:
			_last_shot_key = key
			var slide_index: int = int(presentation._slide_index)
			print("[cutscene_visual] t=%.2fs slide=%d shot=%d" % [Time.get_ticks_msec() / 1000.0, slide_index, int(presentation._shot_index)])
			if slide_index >= 0 and not _captured_slides.has(slide_index):
				_captured_slides[slide_index] = true
				_capture_slide(slide_index)
	var overlay: Control = _intro.get_node_or_null("TitleOverlay")
	if overlay != null and overlay.visible and not _title_reported:
		_title_reported = true
		print("[cutscene_visual] t=%.2fs title card visible" % (Time.get_ticks_msec() / 1000.0))
	if overlay != null and overlay.visible:
		var title: TitleWordmark = _intro.get_node("TitleOverlay/TitleLabel") as TitleWordmark
		if title != null:
			if title.convergence <= 0.02 and not _captured_title_states.has("opening"):
				_captured_title_states["opening"] = true
				_capture_title("title_opening.png", 0.25)
			elif title.convergence >= 0.47 and title.convergence <= 0.53 and not _captured_title_states.has("middle"):
				_captured_title_states["middle"] = true
				_capture_title("title_middle.png", 0.0)
			elif title.convergence >= 0.999 and not _captured_title_states.has("final"):
				_captured_title_states["final"] = true
				_capture_title("title_final.png", 0.9)


func _capture_slide(slide_index: int) -> void:
	await get_tree().create_timer(0.8, false).timeout
	var presentation: Node = _intro.get_node_or_null("CutscenePresentation")
	if presentation == null or int(presentation._slide_index) != slide_index or not presentation.get_node("Illustration").visible:
		return
	var transition_screen: Node = get_node_or_null("/root/TransitionScreen")
	var transition_deadline: int = Time.get_ticks_msec() + 8000
	while transition_screen != null and transition_screen.has_method("is_cutscene_transitioning") and bool(transition_screen.is_cutscene_transitioning()) and Time.get_ticks_msec() < transition_deadline:
		await get_tree().process_frame
	if transition_screen != null and transition_screen.has_method("is_cutscene_transitioning") and bool(transition_screen.is_cutscene_transitioning()):
		push_error("cutscene_visual_test: transition did not settle before the illustration capture.")
		return
	await get_tree().create_timer(0.25, false).timeout
	var filename := "slide_%02d_playback.png" % (slide_index + 1)
	if slide_index == 0 or slide_index == 2:
		var atmosphere: CanvasItem = presentation.get_node("Atmosphere") as CanvasItem
		var dust: CanvasItem = presentation.get_node("AtmosphericDust") as CanvasItem
		var narration: CanvasItem = presentation.get_node("Narration") as CanvasItem
		var previous_atmosphere: bool = atmosphere.visible
		var previous_dust: bool = dust.visible
		var previous_narration: bool = narration.visible
		atmosphere.visible = false
		dust.visible = false
		narration.visible = false
		await _save_capture("slide_%02d_original.png" % (slide_index + 1))
		atmosphere.visible = previous_atmosphere
		dust.visible = previous_dust
		await _save_capture("slide_%02d_atmosphere.png" % (slide_index + 1))
		narration.visible = previous_narration
	await _save_capture(filename)
	print("[cutscene_visual] captured slide %02d" % (slide_index + 1))


func _capture_title(filename: String, delay_sec: float) -> void:
	if delay_sec > 0.0:
		await get_tree().create_timer(delay_sec, false).timeout
	await _save_capture(filename)
	print("[cutscene_visual] captured %s" % filename)


func _save_capture(filename: String) -> void:
	await RenderingServer.frame_post_draw
	var absolute_directory: String = ProjectSettings.globalize_path(_capture_directory)
	var directory_error: Error = DirAccess.make_dir_recursive_absolute(absolute_directory)
	if directory_error != OK and directory_error != ERR_ALREADY_EXISTS:
		push_error("cutscene_visual_test: could not create the visual capture directory.")
		return
	var image: Image = get_viewport().get_texture().get_image()
	var save_error: Error = image.save_png(absolute_directory.path_join(filename))
	if save_error != OK:
		push_error("cutscene_visual_test: could not save visual capture '%s'." % filename)
