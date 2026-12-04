extends SceneTree

## Disposable visual/performance harness for the V5.1 atmosphere correction.
## It uses the production presentation, cover/reveal transitions, artwork,
## shader and camera tween, with only narration and audio cues suppressed.

const PROFILE_NAME := "HorrorAtmosphereReview"
const OUTPUT_RELATIVE := "res://tests/atmosphere-correction-captures-1920x1080"
const TARGET_SIZE := Vector2i(1920, 1080)
const SAMPLE_TIMES := [1.0, 5.0, 9.0, 13.0]

var _presentation: CutscenePresentation
var _output_path: String


func _init() -> void:
	ProjectSettings.set_setting("application/config/name", PROFILE_NAME)


func _initialize() -> void:
	call_deferred("_run_review")


func _run_review() -> void:
	var window := root as Window
	window.mode = Window.MODE_WINDOWED
	window.size = TARGET_SIZE
	await process_frame
	await process_frame
	if root.get_visible_rect().size != Vector2(TARGET_SIZE):
		push_error("Atmosphere review capture requires a 1920x1080 viewport; got %s." % root.get_visible_rect().size)
		quit(1)
		return

	_output_path = ProjectSettings.globalize_path(OUTPUT_RELATIVE)
	var dir_error := DirAccess.make_dir_recursive_absolute(_output_path)
	if dir_error != OK and dir_error != ERR_ALREADY_EXISTS:
		push_error("Could not create atmosphere review output folder.")
		quit(1)
		return

	var master_bus := AudioServer.get_bus_index("Master")
	if master_bus >= 0:
		AudioServer.set_bus_mute(master_bus, true)
	var base_data := load("res://resources/Cutscenes/Introduction/introduction_data.tres") as CutsceneData
	var presentation_scene := load("res://scenes/Cutscenes/cutscene_presentation.tscn") as PackedScene
	_presentation = presentation_scene.instantiate() as CutscenePresentation
	_presentation.get_node("Narration").visible = false
	root.add_child(_presentation)
	await process_frame
	print("[atmosphere_review] viewport=%s output=%s" % [root.get_visible_rect().size, _output_path])

	var review_data := base_data.duplicate(true) as CutsceneData
	var review_slides: Array[CutsceneSlide] = []
	for source_slide in base_data.slides:
		var review_slide := source_slide.duplicate(true) as CutsceneSlide
		review_slide.shots = PackedStringArray(["Review frame."])
		review_slides.append(review_slide)
	review_data.slides = review_slides
	review_data.audio_cues.clear()
	review_data.reading_duration_sec = 14.5
	review_data.typewriter_sec_per_char = 0.0
	_presentation.data = review_data
	_presentation.call("start")
	for slide_index in review_data.slides.size():
		var deadline := Time.get_ticks_msec() + 12000
		while (
			int(_presentation.get("_slide_index")) != slide_index
			or not _presentation.get_node("Illustration").visible
			or _is_transitioning()
		) and Time.get_ticks_msec() < deadline:
			await process_frame
		if Time.get_ticks_msec() >= deadline:
			push_error("Slide %02d did not settle before the capture deadline." % (slide_index + 1))
			quit(1)
			return
		var slide_start_usec := Time.get_ticks_usec()
		for moment in SAMPLE_TIMES:
			while float(Time.get_ticks_usec() - slide_start_usec) / 1000000.0 < moment:
				await process_frame
			var movement_tween := _presentation.get("_movement_tween") as Tween
			if movement_tween != null and movement_tween.is_running():
				movement_tween.pause()
			await _capture("slide_%02d_t%02d_on.png" % [slide_index + 1, int(moment)])
			var atmosphere: CanvasItem = _presentation.get_node("Atmosphere")
			var dust: CanvasItem = _presentation.get_node("AtmosphericDust")
			atmosphere.visible = false
			dust.visible = false
			await _capture("slide_%02d_t%02d_off.png" % [slide_index + 1, int(moment)])
			atmosphere.visible = true
			dust.visible = true
			if movement_tween != null and movement_tween.is_running():
				movement_tween.play()
		print("[atmosphere_review] captured slide %02d at 1, 5, 9, 13s" % (slide_index + 1))

	_presentation.call("stop")
	await _capture_haze_debug()
	await _measure_performance()
	await _capture_title_after()
	print("[atmosphere_review] completed")
	quit(0)


func _is_transitioning() -> bool:
	var screen := root.get_node_or_null("TransitionScreen")
	return screen != null and screen.has_method("is_cutscene_transitioning") and bool(screen.call("is_cutscene_transitioning"))


func _capture_haze_debug() -> void:
	_presentation.get_node("Illustration").visible = false
	_presentation.get_node("Narration").visible = false
	var dust: CanvasItem = _presentation.get_node("AtmosphericDust")
	dust.visible = false
	var backdrop: ColorRect = _presentation.get_node("Backdrop")
	var atmosphere: ColorRect = _presentation.get_node("Atmosphere")
	var material := atmosphere.material as ShaderMaterial
	atmosphere.visible = true
	material.set_shader_parameter("atmosphere_strength", 1.0)
	material.set_shader_parameter("atmosphere_tint", Color(0.72, 0.78, 0.76, 1.0))
	material.set_shader_parameter("debug_haze_only", true)
	for setting in [{"name": "mid_grey", "color": Color(0.5, 0.5, 0.5, 1.0)}, {"name": "black", "color": Color.BLACK}]:
		backdrop.color = setting.color
		await _capture("haze_debug_%s.png" % setting.name)
	material.set_shader_parameter("debug_haze_only", false)


func _measure_performance() -> void:
	var atmosphere: CanvasItem = _presentation.get_node("Atmosphere")
	var dust: CanvasItem = _presentation.get_node("AtmosphericDust")
	var atmosphere_material := (atmosphere as ColorRect).material as ShaderMaterial
	atmosphere_material.set_shader_parameter("atmosphere_strength", 1.0)
	dust.set("effect_strength", 1.0)
	var results: Dictionary = {}
	var movement_tween := _presentation.get("_movement_tween") as Tween
	if movement_tween != null and movement_tween.is_running():
		movement_tween.pause()
	for enabled in [true, false]:
		atmosphere.visible = enabled
		dust.visible = enabled
		for _warmup in 90:
			await process_frame
		var frame_times: Array[float] = []
		var draw_calls: Array[float] = []
		var previous_usec := Time.get_ticks_usec()
		for _sample in 180:
			await process_frame
			var current_usec := Time.get_ticks_usec()
			frame_times.append(float(current_usec - previous_usec) / 1000.0)
			previous_usec = current_usec
			draw_calls.append(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
		results["on" if enabled else "off"] = {
			"frame_ms_mean": _mean(frame_times),
			"draw_calls_mean": _mean(draw_calls),
		}
	print("[atmosphere_review] performance on=%s off=%s" % [results.on, results.off])
	var report := FileAccess.open(_output_path.path_join("performance.txt"), FileAccess.WRITE)
	if report != null:
		report.store_line("1920x1080 frame interval comparison; Godot 4.7.1; averaged over 180 rendered frames after 90 warmup frames. Frame intervals use monotonic wall time between rendered process frames; draw calls use the Godot rendering monitor.")
		report.store_line("on: %s" % [results.on])
		report.store_line("off: %s" % [results.off])
		report.close()


func _mean(values: Array[float]) -> float:
	if values.is_empty():
		return 0.0
	var total := 0.0
	for value in values:
		total += value
	return total / float(values.size())


func _capture_title_after() -> void:
	var intro_scene := load("res://scenes/Cutscenes/Introduction/introduction.tscn") as PackedScene
	var intro := intro_scene.instantiate()
	var fast_data := (load("res://resources/Cutscenes/Introduction/introduction_data.tres") as CutsceneData).duplicate(true) as CutsceneData
	fast_data.reading_duration_sec = 0.08
	fast_data.typewriter_sec_per_char = 0.001
	intro.destination_scene_path = ""
	intro.title_fade_in_sec = 0.2
	intro.title_convergence_sec = 0.5
	intro.title_line_delay_sec = 0.2
	intro.subtitle_fade_in_sec = 0.2
	intro.title_hold_sec = 120.0
	intro.get_node("CutscenePresentation").data = fast_data
	root.add_child(intro)
	var title: Node = intro.get_node("TitleOverlay/TitleLabel")
	var deadline := Time.get_ticks_msec() + 60000
	while (not intro.get_node("TitleOverlay").visible or float(title.get("convergence")) < 0.999) and Time.get_ticks_msec() < deadline:
		await process_frame
	if Time.get_ticks_msec() >= deadline:
		push_error("Introduction title did not reach its final state before the capture deadline.")
		return
	await create_timer(0.9).timeout
	await _capture("title_final_after.png")
	print("[atmosphere_review] captured unchanged final title state")


func _capture(filename: String) -> void:
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var save_error := image.save_png(_output_path.path_join(filename))
	if save_error != OK:
		push_error("Could not save capture %s (error %d)." % [filename, save_error])
