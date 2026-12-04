class_name PlayerController
extends CharacterBody2D
## Top-down horror player controller.
##
## Features: walk / sneak / sprint with stamina and exhaustion, weighty
## acceleration with sharper turns, direction hysteresis (no diagonal animation
## flicker), distance-based footsteps, stealth noise events, speed modifiers,
## knockback, scripted cutscene walking, and the same input-lock API as before.
##
## Optional Input Map actions (the script works without them):
##   "sprint"  (e.g. Shift)
##   "sneak"   (e.g. Ctrl or C)
##
## Optional animations (falls back to walk_* when missing):
##   idle_<dir>, walk_<dir>, run_<dir>, sneak_<dir>   (dir: up/down/left/right)
##
## Room art clamp: if a Sprite2D in the group set by `room_art_group` exists,
## the player's visible art is kept inside that sprite's rectangle. The room
## floor layout used for the shadow check is read from optional metadata on that
## Room node (Inspector > Metadata), falling back to the home room values:
##   floor_top (211), main_floor_bottom (480),
##   exit_notch_left (400), exit_notch_width (68)

enum MovementState { IDLE, SNEAK, WALK, SPRINT }
enum Facing { DOWN, LEFT, UP, RIGHT }

signal input_lock_changed(locked: bool, lock_count: int)
signal movement_state_changed(new_state: MovementState, old_state: MovementState)
signal stamina_changed(current: float, maximum: float)
signal exhausted_changed(is_exhausted: bool)
signal facing_changed(new_facing: StringName)
## Fire audio / dust from this. loudness is 0..1.
signal footstep(surface: StringName, world_position: Vector2, loudness: float)
## Enemies can listen to this for stealth. radius is in pixels.
signal noise_emitted(world_position: Vector2, radius: float)
## Emitted when walk_to() arrives (reached = true) or gives up / is cancelled.
signal scripted_move_finished(reached: bool)

const ANIM_IDLE: StringName = &"idle"
const ANIM_WALK: StringName = &"walk"
const ANIM_RUN: StringName = &"run"
const ANIM_SNEAK: StringName = &"sneak"

## Order matches the Facing enum.
const FACING_SUFFIX: Array[StringName] = [&"down", &"left", &"up", &"right"]
const FACING_VECTORS: Array[Vector2] = [Vector2.DOWN, Vector2.LEFT, Vector2.UP, Vector2.RIGHT]

# Defaults for the home room (Room.png, 500 x 500). Overridable via Room metadata.
const HOME_FLOOR_TOP: float = 211.0
const HOME_MAIN_FLOOR_BOTTOM: float = 480.0
const HOME_EXIT_NOTCH_LEFT: float = 400.0
const HOME_EXIT_NOTCH_WIDTH: float = 68.0

## Used only if the real extent cannot be measured from the SpriteFrames.
## Measured from the current sheet: widest frame is 21 px each side of the pivot.
const FALLBACK_SPRITE_EXTENT: float = 21.0

const ROOM_RETRY_INTERVAL: float = 0.5
const SCRIPTED_ARRIVE_DISTANCE: float = 2.0
const SCRIPTED_STUCK_TIMEOUT: float = 0.75

# --- Speeds ---
@export_group("Speeds")
@export var sneak_speed: float = 100.0
@export var walk_speed: float = 150.0
@export var sprint_speed: float = 200.0
@export_range(0.3, 1.0) var exhausted_speed_multiplier: float = 0.75

# --- Handling ---
@export_group("Handling")
@export var acceleration: float = 1800.0   # units/sec^2 while speeding up
@export var friction: float = 2400.0       # units/sec^2 while stopping or slowing down
@export var turn_boost: float = 2.2        # extra acceleration when changing direction sharply
@export var moving_threshold: float = 8.0  # below this speed the player counts as standing still

# --- Stamina ---
@export_group("Stamina")
@export var max_stamina: float = 100.0
@export var sprint_drain_per_sec: float = 22.0
@export var stamina_regen_per_sec: float = 16.0
@export var stamina_regen_delay: float = 1.0
@export_range(0.0, 1.0) var exhaust_recover_ratio: float = 0.35

# --- Footsteps and noise ---
@export_group("Footsteps and Noise")
@export var sneak_stride: float = 30.0     # pixels travelled per step
@export var walk_stride: float = 42.0
@export var sprint_stride: float = 56.0
@export var sneak_noise_radius: float = 40.0
@export var walk_noise_radius: float = 140.0
@export var sprint_noise_radius: float = 320.0

# --- Room art clamp and shadow ---
@export_group("Room")
@export var room_art_group: StringName = &"home_room_art"
## Keep every visible sprite pixel inside the room art rectangle.
@export var clamp_sprite_to_room: bool = true
## Empty art pixels kept between the widest frame and the room edge.
@export var sprite_edge_margin: float = 1.0
## When no room is found (other scenes) keep the pixel shadow hidden.
@export var hide_shadow_without_room: bool = true

@export_group("Debug")
@export var debug_draw: bool = false

# Nodes are found by name so they work whether or not they sit inside "Visuals".
@onready var visuals: Node2D = get_node_or_null("Visuals") as Node2D
@onready var shadow: Polygon2D = find_child("Shadow", true, false) as Polygon2D
@onready var animated_sprite: AnimatedSprite2D = find_child("AnimatedSprite2D", true, false) as AnimatedSprite2D

# Last non-zero input direction, handy for interaction rays and aiming.
var last_direction: Vector2 = Vector2.DOWN
## Set this from floor areas ("wood", "stone", "carpet"...) to switch footstep sounds.
var current_surface: StringName = &"default"

var _state: MovementState = MovementState.IDLE
var _facing: Facing = Facing.DOWN
var _stamina: float = 0.0
var _last_emitted_stamina: float = -1.0
var _regen_timer: float = 0.0
var _exhausted: bool = false
var _stride_progress: float = 0.0
var _current_anim_base: StringName = &""
var _speed_modifiers: Dictionary = {}
var _animation_name_cache: Dictionary = {}

var _input_lock_counts: Dictionary = {}
var _next_input_lock_id: int = 0

# Scripted (cutscene) walking, works while input is locked.
var _scripted_active: bool = false
var _scripted_target: Vector2 = Vector2.ZERO
var _scripted_speed: float = 0.0
var _scripted_stuck_time: float = 0.0

# Pixel snapping of the visuals when there is no "Visuals" wrapper node.
var _sprite_base_position: Vector2 = Vector2.ZERO
var _shadow_base_position: Vector2 = Vector2.ZERO

# Measured once from the SpriteFrames: how far the art reaches from the pivot.
var _sprite_left_extent: float = FALLBACK_SPRITE_EXTENT
var _sprite_right_extent: float = FALLBACK_SPRITE_EXTENT

# Cached room data.
var _room: Sprite2D = null
var _room_retry_timer: float = 0.0
var _floor_top: float = HOME_FLOOR_TOP
var _main_floor_bottom: float = HOME_MAIN_FLOOR_BOTTOM
var _exit_notch_left: float = HOME_EXIT_NOTCH_LEFT
var _exit_notch_width: float = HOME_EXIT_NOTCH_WIDTH
var _shadow_local_bounds: Rect2 = Rect2()
var _shadow_dirty: bool = true
var _last_shadow_check_position: Vector2 = Vector2.INF

var _debug_was_drawing: bool = false


func _ready() -> void:
	# Top-down games should use floating mode: no floor/ceiling logic, clean wall sliding.
	motion_mode = CharacterBody2D.MOTION_MODE_FLOATING

	_stamina = max_stamina
	_emit_stamina()

	if animated_sprite != null:
		_sprite_base_position = animated_sprite.position
	if shadow != null:
		_shadow_base_position = shadow.position
		_shadow_local_bounds = _compute_shadow_local_bounds()
	_compute_sprite_extents()

	if not GameState.player_position_changed.is_connected(_on_position_changed):
		GameState.player_position_changed.connect(_on_position_changed)

	if GameState.has_saved_player_position():
		global_position = GameState.player_position
		_sync_visual_position()

	_refresh_room()
	_update_shadow_visibility(true)


func _physics_process(delta: float) -> void:
	_refresh_room(delta)

	var direction := _read_input_direction()
	if direction != Vector2.ZERO:
		last_direction = direction

	_set_state(_resolve_state(direction))
	_update_stamina(delta, _state == MovementState.SPRINT)
	_update_velocity(direction, delta)

	# Physics body keeps sub-pixel precision; only the visuals get snapped below.
	move_and_slide()
	_keep_sprite_inside_room()
	_update_scripted_move(delta)
	_update_facing_from_motion()

	_update_footsteps(delta)
	_update_animation()
	_update_shadow_visibility()
	_sync_visual_position()
	_sync_game_state()

	if debug_draw or _debug_was_drawing:
		queue_redraw()
		_debug_was_drawing = debug_draw


func _draw() -> void:
	if not debug_draw:
		return
	var radius := get_noise_radius()
	if radius > 0.0:
		draw_arc(Vector2.ZERO, radius, 0.0, TAU, 48, Color(1.0, 0.3, 0.3, 0.6), 1.0)
	draw_line(Vector2.ZERO, FACING_VECTORS[_facing] * 18.0, Color(0.3, 1.0, 0.4, 0.9), 1.0)


# ------------------------------------------------------------------ Input / state

func _read_input_direction() -> Vector2:
	if _scripted_active:
		var to_target := _scripted_target - global_position
		if to_target.length() <= SCRIPTED_ARRIVE_DISTANCE:
			return Vector2.ZERO
		return to_target.normalized()
	if is_input_locked():
		return Vector2.ZERO
	return Input.get_vector(&"left", &"right", &"up", &"down")


func _is_action_pressed(action: StringName) -> bool:
	return InputMap.has_action(action) and Input.is_action_pressed(action)


func _resolve_state(direction: Vector2) -> MovementState:
	if direction == Vector2.ZERO:
		return MovementState.IDLE
	if _scripted_active:
		return MovementState.WALK
	if _is_action_pressed(&"sneak"):
		return MovementState.SNEAK
	if _is_action_pressed(&"sprint") and not _exhausted and _stamina > 0.0:
		return MovementState.SPRINT
	return MovementState.WALK


func _set_state(new_state: MovementState) -> void:
	if new_state == _state:
		return
	var old_state := _state
	_state = new_state
	movement_state_changed.emit(new_state, old_state)


func _get_target_speed(state: MovementState) -> float:
	if _scripted_active:
		return _scripted_speed
	var speed := walk_speed
	match state:
		MovementState.SNEAK:
			speed = sneak_speed
		MovementState.SPRINT:
			speed = sprint_speed
		MovementState.WALK:
			if _exhausted:
				speed = walk_speed * exhausted_speed_multiplier
	return speed * _get_speed_multiplier()


func _update_velocity(direction: Vector2, delta: float) -> void:
	var target_velocity := direction * _get_target_speed(_state)
	var rate := friction

	if direction != Vector2.ZERO:
		var align := 1.0
		if velocity.length_squared() > 1.0:
			align = velocity.normalized().dot(direction.normalized())

		if velocity.length() > target_velocity.length() + 1.0 and align > 0.0:
			# Same heading but too fast (let go of sprint, entered mud): ease down.
			rate = friction
		else:
			# Speeding up, with a stronger pull when turning sharply or reversing.
			rate = acceleration * lerpf(turn_boost, 1.0, clampf(align * 0.5 + 0.5, 0.0, 1.0))

	velocity = velocity.move_toward(target_velocity, rate * delta)


# ------------------------------------------------------------------ Facing

# Keeps the current facing unless the other axis clearly dominates,
# so diagonal movement doesn't flicker between left/up animations.
func _update_facing(direction: Vector2) -> void:
	var ax := absf(direction.x)
	var ay := absf(direction.y)
	var margin := 1.2
	var facing_horizontal := _facing == Facing.LEFT or _facing == Facing.RIGHT
	var want_horizontal: bool
	if facing_horizontal:
		want_horizontal = ax * margin >= ay
	else:
		want_horizontal = ax > ay * margin

	if want_horizontal:
		_set_facing(Facing.RIGHT if direction.x > 0.0 else Facing.LEFT)
	else:
		_set_facing(Facing.UP if direction.y < 0.0 else Facing.DOWN)


## Facing follows the movement that actually happened, not an axis currently
## blocked by RoomBounds. Holding Down against the bottom edge while moving
## Right therefore displays the right-facing animation instead of down.
func _update_facing_from_motion() -> void:
	var actual_motion := get_real_velocity()
	# Physics contact recovery can report a tiny opposite-direction velocity
	# while the body is resting against a wall. It is not player movement and
	# must not flip an idle pose (e.g. idle_down to idle_up at the bottom edge).
	if actual_motion.length() <= moving_threshold:
		return
	_update_facing(actual_motion)


func _set_facing(new_facing: Facing) -> void:
	if new_facing == _facing:
		return
	_facing = new_facing
	facing_changed.emit(FACING_SUFFIX[_facing])


## "down", "left", "up" or "right". For cutscenes, door arrivals and saves.
func set_facing(facing_name: StringName) -> void:
	var index := FACING_SUFFIX.find(facing_name)
	if index < 0:
		push_warning("Player: unknown facing '%s'." % String(facing_name))
		return
	_set_facing(index as Facing)
	_refresh_idle_pose()


## Face toward a direction vector (largest axis wins, no hysteresis).
func face_towards(direction: Vector2) -> void:
	if direction == Vector2.ZERO:
		return
	if absf(direction.x) >= absf(direction.y):
		_set_facing(Facing.RIGHT if direction.x > 0.0 else Facing.LEFT)
	else:
		_set_facing(Facing.DOWN if direction.y > 0.0 else Facing.UP)
	_refresh_idle_pose()


func get_facing() -> StringName:
	return FACING_SUFFIX[_facing]


func get_facing_vector() -> Vector2:
	return FACING_VECTORS[_facing]


func _refresh_idle_pose() -> void:
	if get_real_velocity().length() <= moving_threshold:
		_set_idle_visual_state()


# ------------------------------------------------------------------ Stamina

func _update_stamina(delta: float, sprinting: bool) -> void:
	if sprinting:
		_stamina = maxf(_stamina - sprint_drain_per_sec * delta, 0.0)
		_regen_timer = stamina_regen_delay
		if _stamina <= 0.0:
			_set_exhausted(true)
	else:
		if _regen_timer > 0.0:
			_regen_timer -= delta
		else:
			_stamina = minf(_stamina + stamina_regen_per_sec * delta, max_stamina)
		if _exhausted and _stamina >= max_stamina * exhaust_recover_ratio:
			_set_exhausted(false)

	_emit_stamina()


func _set_exhausted(value: bool) -> void:
	if _exhausted == value:
		return
	_exhausted = value
	exhausted_changed.emit(_exhausted)


func _emit_stamina() -> void:
	if absf(_stamina - _last_emitted_stamina) >= 0.1:
		_last_emitted_stamina = _stamina
		stamina_changed.emit(_stamina, max_stamina)


func get_stamina_ratio() -> float:
	return _stamina / maxf(max_stamina, 0.001)


func is_exhausted() -> bool:
	return _exhausted


func is_sprinting() -> bool:
	return _state == MovementState.SPRINT


func get_movement_state() -> MovementState:
	return _state


# ------------------------------------------------------------------ Footsteps / noise

func _get_stride() -> float:
	match _state:
		MovementState.SNEAK:
			return sneak_stride
		MovementState.SPRINT:
			return sprint_stride
	return walk_stride


func get_noise_radius() -> float:
	match _state:
		MovementState.SNEAK:
			return sneak_noise_radius
		MovementState.WALK:
			return walk_noise_radius
		MovementState.SPRINT:
			return sprint_noise_radius
	return 0.0


func _update_footsteps(delta: float) -> void:
	var speed := get_real_velocity().length()
	if _state == MovementState.IDLE or speed < moving_threshold:
		# Start half a stride in, so the first step lands soon after moving off.
		_stride_progress = _get_stride() * 0.5
		return

	_stride_progress += speed * delta
	var stride := _get_stride()
	if _stride_progress >= stride:
		_stride_progress -= stride
		var loudness := 0.3
		if _state == MovementState.WALK:
			loudness = 0.6
		elif _state == MovementState.SPRINT:
			loudness = 1.0
		footstep.emit(current_surface, global_position, loudness)
		var radius := get_noise_radius()
		if radius > 0.0:
			noise_emitted.emit(global_position, radius)


func set_surface(surface: StringName) -> void:
	current_surface = surface


# ------------------------------------------------------------------ Modifiers / knockback / teleport

## Slow zones, injuries, etc. Use a unique id per source, 1.0 = normal speed.
func set_speed_modifier(modifier_id: StringName, multiplier: float) -> void:
	_speed_modifiers[modifier_id] = maxf(multiplier, 0.0)


func clear_speed_modifier(modifier_id: StringName) -> void:
	_speed_modifiers.erase(modifier_id)


func _get_speed_multiplier() -> float:
	var total := 1.0
	for value: Variant in _speed_modifiers.values():
		total *= float(value)
	return total


## One-shot push (enemy hit, explosion). Friction bleeds it off naturally.
func apply_knockback(impulse: Vector2) -> void:
	velocity += impulse


func teleport_to(new_position: Vector2) -> void:
	cancel_walk_to()
	global_position = new_position
	velocity = Vector2.ZERO
	_stride_progress = 0.0
	_shadow_dirty = true
	_sync_visual_position()


# ------------------------------------------------------------------ Scripted walking (cutscenes)

## Walks to a world position even while input is locked. Await it:
##   var arrived: bool = await player.walk_to(Vector2(250, 340))
## Returns false if the walk was cancelled or the player got stuck on something.
## speed <= 0 uses walk_speed.
func walk_to(target: Vector2, speed: float = 0.0) -> bool:
	if _scripted_active:
		_finish_scripted_move(false)
	_scripted_target = target
	_scripted_speed = speed if speed > 0.0 else walk_speed
	_scripted_stuck_time = 0.0
	_scripted_active = true
	var reached: bool = await scripted_move_finished
	return reached


func cancel_walk_to() -> void:
	_finish_scripted_move(false)


func is_walking_to_target() -> bool:
	return _scripted_active


func _update_scripted_move(delta: float) -> void:
	if not _scripted_active:
		return

	var arrive_distance := maxf(SCRIPTED_ARRIVE_DISTANCE, _scripted_speed * delta)
	if global_position.distance_to(_scripted_target) <= arrive_distance:
		global_position = _scripted_target
		_finish_scripted_move(true)
		return

	if get_real_velocity().length() < moving_threshold:
		_scripted_stuck_time += delta
		if _scripted_stuck_time >= SCRIPTED_STUCK_TIMEOUT:
			_finish_scripted_move(false)
	else:
		_scripted_stuck_time = 0.0


func _finish_scripted_move(reached: bool) -> void:
	if not _scripted_active:
		return
	_scripted_active = false
	velocity = Vector2.ZERO
	scripted_move_finished.emit(reached)


# ------------------------------------------------------------------ Input locks (same API as before)

func acquire_input_lock(lock_owner: StringName = &"") -> StringName:
	var resolved_owner := lock_owner
	if String(resolved_owner).is_empty():
		_next_input_lock_id += 1
		resolved_owner = StringName("player_input_lock_%d" % _next_input_lock_id)

	var was_locked := is_input_locked()
	var current_count := int(_input_lock_counts.get(resolved_owner, 0))
	_input_lock_counts[resolved_owner] = current_count + 1

	_stop_movement_immediately()

	if not was_locked:
		input_lock_changed.emit(true, get_input_lock_count())

	return resolved_owner


func release_input_lock(lock_owner: StringName) -> void:
	if String(lock_owner).is_empty():
		push_error("Player: release_input_lock called with an empty lock owner.")
		return

	if not _input_lock_counts.has(lock_owner):
		push_error("Player: release_input_lock called for unknown owner '%s'." % String(lock_owner))
		return

	var current_count := int(_input_lock_counts[lock_owner])
	if current_count <= 1:
		_input_lock_counts.erase(lock_owner)
	else:
		_input_lock_counts[lock_owner] = current_count - 1

	_stop_movement_immediately()

	if not is_input_locked():
		input_lock_changed.emit(false, 0)


func is_input_locked() -> bool:
	return get_input_lock_count() > 0


func is_movement_locked() -> bool:
	return is_input_locked()


func get_input_lock_count() -> int:
	var total := 0
	for count: Variant in _input_lock_counts.values():
		total += int(count)
	return total


func _stop_movement_immediately() -> void:
	# Intentional hard stop: dialogue and cutscene locks shouldn't let the player drift.
	velocity = Vector2.ZERO
	_stride_progress = 0.0
	_set_state(MovementState.IDLE)
	_set_idle_visual_state()


func _set_idle_visual_state() -> void:
	if animated_sprite == null or animated_sprite.sprite_frames == null:
		return
	_play_animation(ANIM_IDLE, 1.0)


# ------------------------------------------------------------------ Animation

## Builds "<base>_<facing>" once per base and reuses it, so no strings are
## created while playing.
func _get_animation_name(base: StringName, facing: Facing) -> StringName:
	var names: Array = _animation_name_cache.get(base, [])
	if names.is_empty():
		for suffix: StringName in FACING_SUFFIX:
			names.append(StringName("%s_%s" % [String(base), String(suffix)]))
		_animation_name_cache[base] = names
	return StringName(names[facing])


func _has_animation(animation_name: StringName) -> bool:
	return (
		animated_sprite != null
		and animated_sprite.sprite_frames != null
		and animated_sprite.sprite_frames.has_animation(animation_name)
	)


func _update_animation() -> void:
	if animated_sprite == null or animated_sprite.sprite_frames == null:
		return

	var speed := get_real_velocity().length()
	if speed <= moving_threshold:
		_play_animation(ANIM_IDLE, 1.0)
		return

	var base: StringName = ANIM_WALK
	var reference_speed := walk_speed
	match _state:
		MovementState.SNEAK:
			if _has_animation(_get_animation_name(ANIM_SNEAK, _facing)):
				base = ANIM_SNEAK
				reference_speed = sneak_speed
		MovementState.SPRINT:
			if _has_animation(_get_animation_name(ANIM_RUN, _facing)):
				base = ANIM_RUN
				reference_speed = sprint_speed

	# Animation speed follows real movement speed so feet never slide.
	_play_animation(base, clampf(speed / maxf(reference_speed, 1.0), 0.6, 1.8))


func _play_animation(base: StringName, speed_scale: float) -> void:
	var animation_name := _get_animation_name(base, _facing)
	if not _has_animation(animation_name):
		return

	animated_sprite.speed_scale = speed_scale
	if animated_sprite.animation == animation_name and animated_sprite.is_playing():
		return

	# Keep the walk cycle phase when only the facing changes, to avoid a visible hitch.
	var keep_phase := base == _current_anim_base and animated_sprite.is_playing()
	var old_frame := animated_sprite.frame
	var old_progress := animated_sprite.frame_progress

	animated_sprite.play(animation_name)
	_current_anim_base = base

	if keep_phase and old_frame < animated_sprite.sprite_frames.get_frame_count(animation_name):
		animated_sprite.set_frame_and_progress(old_frame, old_progress)


# ------------------------------------------------------------------ Room art clamp / shadow

## Finds the room sprite once and caches it. When none exists (other scenes) the
## lookup is retried only every ROOM_RETRY_INTERVAL seconds, not every frame.
func _refresh_room(delta: float = 0.0) -> void:
	if _room != null and is_instance_valid(_room) and _room.is_inside_tree():
		return

	_room = null
	_room_retry_timer -= delta
	if _room_retry_timer > 0.0:
		return
	_room_retry_timer = ROOM_RETRY_INTERVAL

	var candidate := get_tree().get_first_node_in_group(room_art_group) as Sprite2D
	if candidate == null or candidate.texture == null:
		return

	_room = candidate
	_read_room_layout()
	_shadow_dirty = true


func _read_room_layout() -> void:
	_floor_top = float(_room.get_meta(&"floor_top", HOME_FLOOR_TOP))
	_main_floor_bottom = float(_room.get_meta(&"main_floor_bottom", HOME_MAIN_FLOOR_BOTTOM))
	_exit_notch_left = float(_room.get_meta(&"exit_notch_left", HOME_EXIT_NOTCH_LEFT))
	_exit_notch_width = float(_room.get_meta(&"exit_notch_width", HOME_EXIT_NOTCH_WIDTH))


## Measures how far the art really reaches left and right of the pivot across
## every frame of every animation. Call again if you swap the SpriteFrames.
func _compute_sprite_extents() -> void:
	_sprite_left_extent = FALLBACK_SPRITE_EXTENT
	_sprite_right_extent = FALLBACK_SPRITE_EXTENT
	if animated_sprite == null or animated_sprite.sprite_frames == null:
		return

	var frames: SpriteFrames = animated_sprite.sprite_frames
	var sprite_x := animated_sprite.position.x + animated_sprite.offset.x
	var min_x := INF
	var max_x := -INF

	for animation_name: String in frames.get_animation_names():
		var anim := StringName(animation_name)
		for frame_index: int in frames.get_frame_count(anim):
			var texture: Texture2D = frames.get_frame_texture(anim, frame_index)
			if texture == null:
				continue
			var image: Image = texture.get_image()
			if image == null or image.is_empty():
				continue
			if image.is_compressed():
				image.decompress()
			var used: Rect2i = image.get_used_rect()
			if used.size.x <= 0:
				continue
			var half_width := float(image.get_width()) * 0.5 if animated_sprite.centered else 0.0
			min_x = minf(min_x, float(used.position.x) - half_width + sprite_x)
			max_x = maxf(max_x, float(used.end.x) - half_width + sprite_x)

	if min_x < INF and max_x > -INF:
		_sprite_left_extent = maxf(-min_x, 0.0)
		_sprite_right_extent = maxf(max_x, 0.0)


## RoomBounds correctly constrain the feet, but the player art is wider than
## that small feet collider. Clamp only the horizontal pivot against the room's
## real rect so no visible sprite pixel can enter the black exterior.
func _keep_sprite_inside_room() -> void:
	if not clamp_sprite_to_room or _room == null:
		return

	var room_local_rect := _room.get_rect()
	var room_top_left := _room.to_global(room_local_rect.position)
	var room_bottom_right := _room.to_global(room_local_rect.end)
	var minimum_x := minf(room_top_left.x, room_bottom_right.x) + _sprite_left_extent + sprite_edge_margin
	var maximum_x := maxf(room_top_left.x, room_bottom_right.x) - _sprite_right_extent - sprite_edge_margin
	if minimum_x <= maximum_x:
		global_position.x = clampf(global_position.x, minimum_x, maximum_x)


## The room ends abruptly at black. Keep the opaque pixel shadow entirely on
## painted floor, rather than letting a clipped-looking piece draw in the void.
## Only recalculated when the player moved or the room changed.
func _update_shadow_visibility(force: bool = false) -> void:
	if shadow == null:
		return

	if _room == null:
		shadow.visible = not hide_shadow_without_room
		return

	if not force and not _shadow_dirty and global_position.is_equal_approx(_last_shadow_check_position):
		return
	_last_shadow_check_position = global_position
	_shadow_dirty = false

	var room_texture_origin := _room.get_rect().position
	var top_left := _room.to_local(shadow.to_global(_shadow_local_bounds.position)) - room_texture_origin
	var bottom_right := _room.to_local(shadow.to_global(_shadow_local_bounds.end)) - room_texture_origin
	var footprint := Rect2(top_left, bottom_right - top_left).abs()
	var texture_size: Vector2 = _room.texture.get_size()
	var main_floor := Rect2(
		0.0,
		_floor_top,
		texture_size.x,
		_main_floor_bottom - _floor_top
	)
	var exit_notch := Rect2(
		_exit_notch_left,
		_main_floor_bottom,
		_exit_notch_width,
		texture_size.y - _main_floor_bottom
	)

	shadow.visible = (
		main_floor.encloses(footprint)
		or exit_notch.encloses(footprint)
	)


func _compute_shadow_local_bounds() -> Rect2:
	var bounds := Rect2(Vector2.ZERO, Vector2.ZERO)
	if shadow == null:
		return bounds
	for point: Vector2 in shadow.polygon:
		bounds = bounds.expand(point)
	return bounds


# ------------------------------------------------------------------ Visuals / state sync / saving

func _sync_visual_position() -> void:
	# Snap only the visuals for crisp pixel art; the body keeps sub-pixel precision.
	var snapped_position := global_position.round()
	if visuals != null:
		# Optional wrapper node: move it as a whole.
		visuals.global_position = snapped_position
		return

	# No wrapper in the scene: shift the sprite and shadow by the rounding error
	# instead, so existing node paths such as $AnimatedSprite2D keep working.
	var snap_offset := snapped_position - global_position
	if animated_sprite != null:
		animated_sprite.position = _sprite_base_position + snap_offset
	if shadow != null:
		shadow.position = _shadow_base_position + snap_offset


func _sync_game_state() -> void:
	if global_position != GameState.player_position:
		GameState.update_player_position(global_position)


func _on_position_changed(new_position: Vector2) -> void:
	# Ignore echoes of our own updates; treat real changes (load, warp) as a teleport.
	if new_position.is_equal_approx(global_position):
		return
	cancel_walk_to()
	global_position = new_position
	velocity = Vector2.ZERO
	_shadow_dirty = true
	_sync_visual_position()


## Small dictionary for the save system (position is already handled by GameState).
func get_save_data() -> Dictionary:
	return {
		"facing": String(get_facing()),
		"stamina": _stamina,
		"exhausted": _exhausted,
	}


func apply_save_data(data: Dictionary) -> void:
	if data.has("facing"):
		set_facing(StringName(str(data["facing"])))
	if data.has("stamina"):
		_stamina = clampf(float(data["stamina"]), 0.0, max_stamina)
		_emit_stamina()
	if data.has("exhausted"):
		_set_exhausted(bool(data["exhausted"]))
