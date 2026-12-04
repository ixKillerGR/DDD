class_name SettingsData
extends Resource

const CURRENT_SCHEMA_VERSION := 2

const DEFAULT_MASTER_VOLUME := 0.8
const DEFAULT_SFX_VOLUME := 0.8
const DEFAULT_MUSIC_VOLUME := 1.0
const DEFAULT_BRIGHTNESS := 0.8
const FRAME_LIMITS := [30, 60, 120, 144, 0]
const PLAYER_ACTIONS := ["up", "down", "left", "right", "Interact", "sprint"]
const DEBUG_ACTIONS := ["debug_time_up", "debug_time_down", "debug_skip_event", "debug_reset_game"]

enum WindowMode {
	WINDOWED = 0,
	BORDERLESS_FULLSCREEN = 1,
	EXCLUSIVE_FULLSCREEN = 2,
}

const DEFAULT_WINDOW_MODE := WindowMode.WINDOWED
const VALID_WINDOW_MODES := [
	WindowMode.WINDOWED,
	WindowMode.BORDERLESS_FULLSCREEN,
	WindowMode.EXCLUSIVE_FULLSCREEN,
]

## How the gameplay camera follows the player (see FollowCamera.gd). The
## values are persisted in settings.ini as stable ints and must never be
## reordered; a missing or invalid file value falls back to DEFAULT_CAMERA_MODE.
enum CameraMode {
	SMOOTH = 0,
	HARD_LOCK = 1,
}

const DEFAULT_CAMERA_MODE := CameraMode.SMOOTH
const VALID_CAMERA_MODES := [
	CameraMode.SMOOTH,
	CameraMode.HARD_LOCK,
]

@export var master_volume: float = DEFAULT_MASTER_VOLUME
@export var sfx_volume: float = DEFAULT_SFX_VOLUME
@export var window_mode: int = DEFAULT_WINDOW_MODE
@export var camera_mode: int = DEFAULT_CAMERA_MODE
@export var music_volume: float = DEFAULT_MUSIC_VOLUME
var resolution := Vector2i.ZERO # Use the current display size where applicable.
var vsync := true
var frame_limit := 0
var brightness := DEFAULT_BRIGHTNESS
var vignette := true
var film_grain := false
var keybinds: Dictionary = {}
var debug_keybinds: Dictionary = {}


static func create_default() -> SettingsData:
	return SettingsData.new()


func duplicate_data() -> SettingsData:
	var copy := SettingsData.new()
	copy.master_volume = master_volume
	copy.sfx_volume = sfx_volume
	copy.window_mode = window_mode
	copy.camera_mode = camera_mode
	copy.music_volume = music_volume
	copy.resolution = resolution
	copy.vsync = vsync
	copy.frame_limit = frame_limit
	copy.brightness = brightness
	copy.vignette = vignette
	copy.film_grain = film_grain
	copy.keybinds = keybinds.duplicate(true)
	copy.debug_keybinds = debug_keybinds.duplicate(true)
	return copy


func equals(other: SettingsData) -> bool:
	if other == null:
		return false

	return (
		is_equal_approx(master_volume, other.master_volume)
		and is_equal_approx(sfx_volume, other.sfx_volume)
		and window_mode == other.window_mode
		and camera_mode == other.camera_mode
		and is_equal_approx(music_volume, other.music_volume)
		and resolution == other.resolution
		and vsync == other.vsync
		and frame_limit == other.frame_limit
		and is_equal_approx(brightness, other.brightness)
		and vignette == other.vignette
		and film_grain == other.film_grain
		and keybinds == other.keybinds
		and debug_keybinds == other.debug_keybinds
	)


static func is_bindable_key(key: int) -> bool:
	return (
		key > 0 and key <= KEY_UNKNOWN and not OS.get_keycode_string(key).is_empty()
		and key not in [KEY_UNKNOWN, KEY_ESCAPE, KEY_TAB, KEY_BACKTAB, KEY_ENTER,
			KEY_KP_ENTER, KEY_SPACE, KEY_SHIFT, KEY_ALT, KEY_CTRL, KEY_META, KEY_X]
		and (key < KEY_0 or key > KEY_9)
	)


static func is_valid_window_mode(value: int) -> bool:
	return value in VALID_WINDOW_MODES


static func is_valid_camera_mode(value: int) -> bool:
	return value in VALID_CAMERA_MODES


static func window_mode_from_fullscreen(fullscreen: bool) -> int:
	return (
		WindowMode.BORDERLESS_FULLSCREEN
		if fullscreen
		else WindowMode.WINDOWED
	)
