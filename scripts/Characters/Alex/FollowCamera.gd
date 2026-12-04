extends Camera2D
class_name FollowCamera
# =============================================================================
# FollowCamera
#
# Owns the camera's position, in one of the two player-selectable modes stored
# in the "camera_mode" setting (SettingsData.CameraMode):
#
#   * SMOOTH (default) — loose cinematic exponential ease toward the player
#     (frame-rate independent) with look-ahead and teleport snapping; lags
#     well behind a full-speed walk on purpose.
#   * HARD_LOCK — the same frame-rate independent ease at a much stiffer rate
#     (hard_lock_speed) with NO look-ahead: the player stays all but centred
#     (bounded lag, ~14 units at full speed) while every direction change is
#     damped instead of mirrored 1:1 — instant 1:1 mirroring is what made this
#     mode read as sharp and mechanical.
#
# Both modes anchor (never glide) on a teleport and on a mode switch: the
# follow state of the mode being left is dropped, so nothing from SMOOTH can
# survive a switch into HARD_LOCK, or the other way around.
#
# Both modes end in the same rendering step: the camera is quantized to the
# artwork's pixel grid so the world moves in whole art-pixel blocks instead of
# sliding sub-pixel and making the art shimmer. That is a rendering concern,
# not a follow behaviour, so it is identical in both modes.
#
# Why SMOOTH does not use Camera2D's built-in position smoothing (and why the
# custom ease exists at all):
#
# Godot's built-in smoothing interpolates toward the UNCLAMPED target and only
# clamps what it *draws*. While the view is pinned on a limit — which is most of
# a walk in a room whose view already fills the zone, like the bedroom: 322 units
# of room, 295 units of view — the hidden smoothing state keeps chasing the player
# and builds up a lag debt of velocity * (1 / speed), about 34 units at 300
# units/s. The frame the player moves back inside the legal range, that debt is
# released at once: the camera goes from standing still to full speed in a single
# frame, a ~30 px lurch that reads exactly like a small teleport.
#
# Clamping the smoothing STATE inside the limits removes the debt, so the camera
# always accelerates out of a clamp instead of bursting out of it.
#
# Everything the camera does lives here:
#   * follow     — both modes: exponential ease (frame-rate independent);
#                  HARD_LOCK uses a much stiffer rate and no look-ahead; both
#                  anchor on a teleport and on a mode switch
#   * limits     — the follow ease state is held inside limit_left/top/right/
#                  bottom; both modes clamp the final target to the limits
#   * look-ahead — SMOOTH only; leads into the direction of travel, only as
#                  far as the limits actually leave room for
#   * teleports  — snap instead of gliding across the level
#   * mode       — set_camera_mode(), driven by SettingsManager's
#                  camera_mode_changed signal; no polling, no second config
# =============================================================================

## How quickly the camera closes on the player. This is an exponential rate
## (1/seconds): 10 means ~63% of the remaining distance is covered every 0.1 s.
## Lower is looser and more cinematic — and in a small room, where the limits
## leave the camera only ~27 units of travel, a slower follow is what turns its
## slide across that range from a quick snap into a long glide.
@export var follow_speed: float = 4.0

## HARD_LOCK's ease rate (1/seconds). Much stiffer than follow_speed, so the
## player stays tightly centred (bounded lag of about speed / hard_lock_speed:
## ~14 units at the 300 unit/s walk, versus SMOOTH's ~70), while every
## direction change is still DAMPED instead of mirrored 1:1. Raise for an
## even harder lock, lower for more give.
@export var hard_lock_speed: float = 18.0

## How far ahead of the player the camera leads at full speed, in world units.
## 0 disables look-ahead.
@export var look_ahead_distance: float = 16.0

## How quickly the lead catches up with the direction of travel. Kept slower
## than follow_speed on purpose: the lead should drift in and out, so a change
## of direction is a swing rather than a snap.
@export var look_ahead_speed: float = 3.5

## The speed at which look_ahead_distance is applied in full. Left at 0, the
## player's own `max_speed` is read, so tuning movement never desyncs the camera.
@export var reference_speed: float = 0.0

## A single-frame jump further than this is treated as a teleport (door, zone
## change, save load) and snapped to instead of eased across.
@export var teleport_snap_distance: float = 250.0

## How many screen pixels one art pixel covers in this game's artwork. The camera
## is quantized to this grid so the world moves in whole art-pixel steps instead
## of sliding sub-pixel and making the art shimmer. The art is baked to display
## 1 screen pixel per art pixel at the gameplay zoom, so this is 1. See
## _physics_process().
@export var game_pixel_screen_pixels: float = 1.0

const FALLBACK_REFERENCE_SPEED: float = 300.0

## Home's room art is the authority for the fixed pixel-art framing. The
## group keeps this opt-in: exterior/cutscene zones retain their existing
## camera behavior.
const HOME_ROOM_ART_GROUP: StringName = &"home_room_art"
const HOME_ROOM_ZONE_ID: StringName = &"environment_a"

## The follow mode currently in force (SettingsData.CameraMode). Owned by
## SettingsManager — the single source of truth — and only ever changed through
## set_camera_mode() (initial read in _ready, live previews via the
## camera_mode_changed signal).
var _camera_mode: int = SettingsData.DEFAULT_CAMERA_MODE

var _body: CharacterBody2D = null
var _center: Vector2 = Vector2.ZERO
var _lead: Vector2 = Vector2.ZERO
var _snap_next_frame: bool = true
var _home_room_zoom: Vector2 = Vector2.ZERO


func _ready() -> void:
	# Single source of truth: the camera position is driven from _physics_process
	# below. If position smoothing were left enabled the two systems would fight
	# and the lag-debt lurch would come back.
	position_smoothing_enabled = false

	_body = get_parent() as CharacterBody2D
	if _body == null:
		push_warning("FollowCamera: parent is not a CharacterBody2D — follow disabled.")
		return

	if reference_speed <= 0.0:
		var body_max_speed: Variant = _body.get("max_speed")
		if body_max_speed is float or body_max_speed is int:
			reference_speed = float(body_max_speed)
		else:
			reference_speed = FALLBACK_REFERENCE_SPEED

	# Teleports announce themselves through GameState.set_player_location().
	if not GameState.player_position_changed.is_connected(_on_player_teleported):
		GameState.player_position_changed.connect(_on_player_teleported)
	if not GameState.zone_changed.is_connected(_on_zone_changed):
		GameState.zone_changed.connect(_on_zone_changed)

	# The follow mode is owned by SettingsManager (the single settings source).
	# Subscribe first, then read the current value: previews, discards and the
	# saved mode all arrive through this one path, and the camera never has to
	# poll or keep a second copy of the setting.
	if is_instance_valid(SettingsManager):
		if not SettingsManager.camera_mode_changed.is_connected(_on_camera_mode_changed):
			SettingsManager.camera_mode_changed.connect(_on_camera_mode_changed)
		set_camera_mode(SettingsManager.get_camera_mode())


## Runs on the physics step, not the render frame, on purpose. The player only
## moves at the physics rate, so easing the camera at the render rate samples a
## position that is stale for part of the frame: the two rates beat against each
## other and the camera's speed wobbles a few percent every few frames (visible
## as a faint shimmer on high-refresh displays). Easing once per physics step
## keeps the camera in lock step with the player's own motion. HARD_LOCK reads
## the player's position in the same step, so the two never disagree either.
func _physics_process(delta: float) -> void:
	if _body == null:
		return

	if _frame_home_room():
		return

	var body_position: Vector2 = _body.global_position

	if _snap_next_frame or _center.distance_to(body_position) > teleport_snap_distance:
		# A jump this large cannot be walked — treat it as a teleport, or this
		# is the first step after a mode switch / load: anchor directly to the
		# player instead of gliding in from wherever the camera was. Both modes
		# anchor here, so no easing state survives a switch.
		_center = body_position
		_lead = Vector2.ZERO
		_snap_next_frame = false
	elif _camera_mode == SettingsData.CameraMode.HARD_LOCK:
		# Tight damped tracking: the same frame-rate independent ease as
		# SMOOTH, at a much stiffer rate. The player stays tightly centred
		# (bounded lag of about speed / hard_lock_speed), but the camera eases
		# into and out of direction changes instead of mirroring the player's
		# velocity 1:1 — instant mirroring is what read as a sharp, mechanical
		# screen flip. No look-ahead: sitting on the player is this mode's
		# identity, so the lead stays zero.
		var lock_weight: float = 1.0 - exp(-hard_lock_speed * delta)
		_center = _center.lerp(body_position, lock_weight)
		_lead = Vector2.ZERO
	else:
		var follow_weight: float = 1.0 - exp(-follow_speed * delta)
		_center = _center.lerp(body_position, follow_weight)

	# Hold the ease state inside the limits: this is the fix for the lurch.
	_center = _clamp_center_to_limits(_center)

	if _camera_mode == SettingsData.CameraMode.SMOOTH:
		var body_velocity: Vector2 = _body.velocity
		var speed_ratio: float = clampf(
			body_velocity.length() / maxf(reference_speed, 1.0), 0.0, 1.0
		)
		var lead_target: Vector2 = body_velocity.normalized() * look_ahead_distance * speed_ratio
		var lead_weight: float = 1.0 - exp(-look_ahead_speed * delta)
		_lead = _clamp_offset_to_limits(_center, _lead.lerp(lead_target, lead_weight))

	# Pixel-perfect motion: put the camera on the artwork's pixel grid. The world
	# is drawn snapped to whole screen pixels, so a camera sliding at sub-pixel
	# precision makes the art's pixel blocks change phase every frame — the whole
	# room crawls and shimmers while you walk. Quantizing the camera to one art
	# pixel (= game_pixel_screen_pixels screen pixels) makes the world move in
	# exact whole-block steps. Re-clamped afterwards so the view can never leave
	# the zone, even by a fraction of a pixel. Both follow modes share this
	# rendering step; it is what makes HARD_LOCK pixel-aligned as well.
	var grid: float = game_pixel_screen_pixels / maxf(zoom.x, 0.0001)
	_center = _clamp_center_to_limits(_center.snapped(Vector2(grid, grid)))
	_lead = _lead.snapped(Vector2(grid, grid))

	global_position = _center
	offset = _lead


## Keeps the complete Home room stationary when its 500px art rect fits in the
## viewport. The rect, limits, centre and integer zoom all come from the live
## Room Sprite2D transform/texture, so moving or replacing the art cannot leave
## a second set of camera coordinates behind.
func _frame_home_room() -> bool:
	if GameState.current_zone_id != HOME_ROOM_ZONE_ID:
		return false

	var room: Sprite2D = get_tree().get_first_node_in_group(HOME_ROOM_ART_GROUP) as Sprite2D
	if room == null or room.texture == null:
		return false

	var local_rect: Rect2 = room.get_rect()
	if local_rect.size.x <= 0.0 or local_rect.size.y <= 0.0:
		return false

	var top_left: Vector2 = room.to_global(local_rect.position)
	var bottom_right: Vector2 = room.to_global(local_rect.end)
	var room_rect := Rect2(top_left, bottom_right - top_left).abs()
	var viewport_size: Vector2 = get_viewport().get_visible_rect().size
	if viewport_size.x <= 0.0 or viewport_size.y <= 0.0:
		return false

	var integer_zoom: int = maxi(
		1,
		floori(minf(
			viewport_size.x / room_rect.size.x,
			viewport_size.y / room_rect.size.y
		))
	)
	var target_zoom := Vector2(integer_zoom, integer_zoom)
	# Do not continuously reassign an unchanged zoom: PhoneEvent owns its
	# temporary cinematic zoom tween and restores the saved value itself.
	if _home_room_zoom != target_zoom:
		zoom = target_zoom
		_home_room_zoom = target_zoom

	limit_left = floori(room_rect.position.x)
	limit_top = floori(room_rect.position.y)
	limit_right = ceili(room_rect.end.x)
	limit_bottom = ceili(room_rect.end.y)
	# A fitting room is a composed static shot. If the room later exceeds the
	# viewport on either axis, leave the limits in place and return to the
	# normal clamped follow path below instead of pinning part of it off-screen.
	var room_screen_size: Vector2 = room_rect.size * target_zoom
	if room_screen_size.x > viewport_size.x or room_screen_size.y > viewport_size.y:
		return false

	_center = room_rect.get_center().round()
	_lead = Vector2.ZERO
	global_position = _center
	offset = Vector2.ZERO
	return true


## Applies a camera mode chosen through the settings system. Invalid values are
## rejected loudly; re-selecting the mode that is already active is a no-op.
## Follow state belonging to the mode being left is dropped here — the lead is
## zeroed and the snap flag re-anchors the next physics step to the player — so
## no residual smoothing or looking-ahead can survive a switch in either
## direction.
func set_camera_mode(camera_mode: int) -> void:
	if not SettingsData.is_valid_camera_mode(camera_mode):
		push_error("FollowCamera: Invalid camera mode: " + str(camera_mode))
		return

	if camera_mode == _camera_mode:
		return

	_camera_mode = camera_mode
	_lead = Vector2.ZERO
	_snap_next_frame = true


func get_camera_mode() -> int:
	return _camera_mode


func _on_camera_mode_changed(camera_mode: int) -> void:
	set_camera_mode(camera_mode)


func _on_zone_changed(_zone_id: String) -> void:
	# Reapply Home's integer zoom after returning from another camera zone.
	_home_room_zoom = Vector2.ZERO


func _on_player_teleported(_new_position: Vector2) -> void:
	_snap_next_frame = true


func _half_view() -> Vector2:
	return get_viewport_rect().size * 0.5 / zoom


## Keeps a screen centre inside the limits. If the view is larger than the limits
## on an axis the legal range is empty, so the limit box is centred instead —
## there is no legal position, and that at least frames the zone symmetrically.
func _clamp_center_to_limits(center: Vector2) -> Vector2:
	var half: Vector2 = _half_view()
	return Vector2(
		_clamp_axis(center.x, float(limit_left), float(limit_right), half.x),
		_clamp_axis(center.y, float(limit_top), float(limit_bottom), half.y),
	)


func _clamp_axis(value: float, min_limit: float, max_limit: float, half: float) -> float:
	var low: float = min_limit + half
	var high: float = max_limit - half
	if low > high:
		return (min_limit + max_limit) * 0.5
	return clampf(value, low, high)


## Legal look-ahead around a given (already clamped) centre. Keeping the lead
## relative to that centre is what stops it walking the view past a zone's walls:
## `offset` is applied AFTER Camera2D clamps the view, so an offset camera really
## can "go past the limits" (the docs say so outright).
func _clamp_offset_to_limits(base_center: Vector2, candidate: Vector2) -> Vector2:
	var half: Vector2 = _half_view()
	return Vector2(
		_clamp_offset_axis(
			candidate.x,
			float(limit_left) + half.x - base_center.x,
			float(limit_right) - half.x - base_center.x
		),
		_clamp_offset_axis(
			candidate.y,
			float(limit_top) + half.y - base_center.y,
			float(limit_bottom) - half.y - base_center.y
		),
	)


func _clamp_offset_axis(value: float, low: float, high: float) -> float:
	if low > high:
		return 0.0
	return clampf(value, low, high)
