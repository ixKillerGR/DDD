extends SceneTree

## Launches the real-time visual harness with its own disposable Godot profile.
## Capture frames are written by cutscene_visual_test.gd under tests/visual-captures.

const ISOLATED_PROFILE := "HorrorCutsceneVisualCapture"
const CAPTURE_TIMEOUT_SEC := 60.0


func _init() -> void:
	ProjectSettings.set_setting("application/config/name", ISOLATED_PROFILE)


func _initialize() -> void:
	call_deferred("_launch_capture_scene")


func _launch_capture_scene() -> void:
	var viewport_size: Vector2 = root.get_visible_rect().size
	var capture_directory: String = "res://tests/visual-captures-%dx%d" % [roundi(viewport_size.x), roundi(viewport_size.y)]
	capture_directory = ProjectSettings.globalize_path(capture_directory)
	var previous_captures: DirAccess = DirAccess.open(capture_directory)
	if previous_captures != null:
		for filename: String in previous_captures.get_files():
			if filename.ends_with(".png"):
				DirAccess.remove_absolute(capture_directory.path_join(filename))
	var harness: PackedScene = load("res://tests/cutscene_visual_test.tscn")
	if harness == null:
		push_error("cutscene_visual_capture: visual harness could not be loaded.")
		quit(1)
		return
	var visual_test: Node = harness.instantiate()
	root.add_child(visual_test)
	var deadline: int = Time.get_ticks_msec() + int(CAPTURE_TIMEOUT_SEC * 1000.0)
	while Time.get_ticks_msec() < deadline:
		if FileAccess.file_exists("res://tests/visual-captures-%dx%d/title_final.png" % [roundi(viewport_size.x), roundi(viewport_size.y)]):
			print("[cutscene_visual_capture] all title and slide captures were written")
			visual_test.queue_free()
			await process_frame
			quit()
			return
		await process_frame
	push_error("cutscene_visual_capture: timed out before the final title capture.")
	quit(1)
