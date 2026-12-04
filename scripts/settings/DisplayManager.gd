extends Node

const WINDOW_SIZES := [
	Vector2i(960, 540), Vector2i(1280, 720), Vector2i(1366, 768),
	Vector2i(1600, 900), Vector2i(1920, 1080), Vector2i(2560, 1440), Vector2i(3840, 2160),
]

func available_resolutions(mode: int) -> Array[Vector2i]:
	var screen := DisplayServer.window_get_current_screen()
	var desktop := DisplayServer.screen_get_size(screen)
	var sizes: Array[Vector2i] = []
	if mode == SettingsData.WindowMode.WINDOWED:
		# Leave room for the OS window decorations.
		var area := DisplayServer.screen_get_usable_rect(screen).size - Vector2i(48, 64)
		for candidate in WINDOW_SIZES:
			if candidate.x <= area.x and candidate.y <= area.y:
				sizes.append(candidate)
		if sizes.is_empty() and area.x >= 640 and area.y >= 360:
			sizes.append(Vector2i(640, 360))
	elif desktop.x > 0 and desktop.y > 0:
		sizes.append(desktop)
	return sizes


func window_snapshot() -> Dictionary:
	return {
		"mode": DisplayServer.window_get_mode(), "size": DisplayServer.window_get_size(),
		"position": DisplayServer.window_get_position(), "screen": DisplayServer.window_get_current_screen(),
	}


func restore_window(snapshot: Dictionary) -> void:
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_current_screen(snapshot.screen)
	if snapshot.mode == DisplayServer.WINDOW_MODE_WINDOWED:
		var area := DisplayServer.screen_get_usable_rect()
		var size: Vector2i = snapshot.size
		DisplayServer.window_set_size(size)
		DisplayServer.window_set_position(snapshot.position if area.has_point(snapshot.position) else area.position)
	else:
		DisplayServer.window_set_mode(snapshot.mode)


func window_matches(settings: SettingsData) -> bool:
	return (
		DisplayServer.window_get_mode() == _server_mode(settings.window_mode)
		and (settings.window_mode != SettingsData.WindowMode.WINDOWED
			or settings.resolution == Vector2i.ZERO
			or DisplayServer.window_get_size() == settings.resolution)
	)


func apply_display_settings(settings: SettingsData) -> void:
	if settings == null:
		push_error("DisplayManager: Cannot apply null settings.")
		return

	apply_window_mode(settings.window_mode)
	if settings.window_mode == SettingsData.WindowMode.WINDOWED and settings.resolution != Vector2i.ZERO:
		var sizes := available_resolutions(settings.window_mode)
		if not sizes.is_empty():
			var size: Vector2i = settings.resolution if settings.resolution in sizes else sizes.back()
			DisplayServer.window_set_size(size)
			var area := DisplayServer.screen_get_usable_rect()
			DisplayServer.window_set_position(area.position + (area.size - size) / 2)
	apply_presentation_timing(settings)


func apply_presentation_timing(settings: SettingsData) -> void:
	DisplayServer.window_set_vsync_mode(
		DisplayServer.VSYNC_ENABLED if settings.vsync else DisplayServer.VSYNC_DISABLED
	)
	Engine.max_fps = settings.frame_limit


func apply_window_mode(window_mode: int) -> void:
	if not SettingsData.is_valid_window_mode(window_mode):
		push_error(
			"DisplayManager: Invalid window mode: "
			+ str(window_mode)
		)
		return

	DisplayServer.window_set_mode(_server_mode(window_mode))


func _server_mode(window_mode: int) -> DisplayServer.WindowMode:
	match window_mode:
		SettingsData.WindowMode.WINDOWED:
			return DisplayServer.WINDOW_MODE_WINDOWED
		SettingsData.WindowMode.BORDERLESS_FULLSCREEN:
			return DisplayServer.WINDOW_MODE_FULLSCREEN
		SettingsData.WindowMode.EXCLUSIVE_FULLSCREEN:
			return DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN
	return DisplayServer.WINDOW_MODE_WINDOWED
