extends "res://scripts/Environments/Daniel House/Interactions/Door.gd"
class_name HomeExitDoor

## HomeExitDoor — the LivingRoom Exit_Door.
##
## Normal unlocked interaction:
##   - The player presses the existing Interact action (E by default) while
##     inside the door's existing interaction range.
##   - No interaction indicator or corner choice list is displayed.
##   - The shared fade reveals the door. Clicking it reveals EXIT and STAY.
##   - Click-away and Escape clear selection before backing out. X fades straight back to gameplay.
##   - EXIT uses the existing gated door transition to the Exterior.
##
## Existing mission/story behavior is retained. During the knock-event story
## override, Interact emits story_interaction_pressed instead of opening Door.png.
## The mission lock still prevents normal door-view entry until it is released.

signal story_interaction_pressed


# ============================================================================
# DOOR VIEW CONFIGURATION
# ============================================================================

const DOOR_VIEW_BACKGROUND := preload("res://Assets/Textures/Environments/Home/Room/3D Interaction/Door/Door.png")
const DOOR_VIEW_OBJECT := preload("res://Assets/Textures/Environments/Home/Room/3D Interaction/Door/Door_Object.png")
const DOOR_LIGHTING := preload("res://resources/Lighting/home_exit_perspective.tres")
const HOME_LIGHTING_PROFILE := preload("res://resources/Lighting/home_lighting_profile.tres")
@export_node_path("HomeTimeOfDay") var lighting_controller_path := ^"../../HomeTimeOfDay"

const DOOR_VIEW_OPTIONS := preload("res://Assets/Textures/Environments/Home/Room/3D Interaction/Door/Options.png")

const DOOR_VIEW_CONTEXT: String = "Home exit door inspection"
const DOOR_VIEW_OBJECT_ORIGIN := Vector2(291.0, 88.0)
# At the texture's aspect ratio, this places the door base at background y = 811.
const DOOR_VIEW_OBJECT_WIDTH := 426.6453125
# The visible EXIT border starts at (51, 14) in Options.png.
const DOOR_VIEW_OPTIONS_ORIGIN := Vector2(680.0, 119.0)
const DOOR_VIEW_OPTIONS_SHADOW_OFFSET := Vector2(-2.0, 1.0)
const DOOR_VIEW_OPTIONS_SHADOW_OPACITY := 0.08
# Visible border contours in Options.png, excluding its faint shadow pixels.
const EXIT_CHOICE_REGION := [
	Vector2(51.0, 21.0), Vector2(235.0, 14.0),
	Vector2(235.0, 94.0), Vector2(51.0, 87.0),
]
const STAY_CHOICE_REGION := [
	Vector2(51.0, 111.5), Vector2(235.0, 105.0),
	Vector2(235.0, 185.0), Vector2(51.0, 178.5),
]

# Letter masks and reveal edges in the original Options.png atlas.
const EXIT_TEXT_BOUNDS := Rect2(110, 36, 54, 34)
const STAY_TEXT_BOUNDS := Rect2(110, 126, 54, 35)
const EXIT_GLYPH_CUTS := [
	Vector2(124, 124), Vector2(139, 139), Vector2(144, 144), Vector2(164, 164),
]
const STAY_GLYPH_CUTS := [
	Vector2(124, 124), Vector2(138, 134), Vector2(147, 151), Vector2(164, 164),
]

# Hand-placed deviations from the door's edge in the original artwork-local pixels.
const DOOR_SELECTION_OUTLINE_REFERENCE_SIZE := Vector2(507.0, 860.0)
const DOOR_SELECTION_OUTLINE := [
	Vector2(-0.9, -0.6), Vector2(36, -1.2), Vector2(89, -0.5),
	Vector2(149, -1.6), Vector2(235, -0.8), Vector2(311, -1.3),
	Vector2(395, -0.4), Vector2(456, -1.5), Vector2(507.7, -0.6),
	Vector2(508.6, 64), Vector2(507.3, 149), Vector2(508.1, 247),
	Vector2(507.4, 338), Vector2(508.7, 451), Vector2(507.2, 550),
	Vector2(508.1, 659), Vector2(507.5, 773), Vector2(507.8, 860.1),
	Vector2(438, 859.9), Vector2(373, 861.1), Vector2(298, 860.4),
	Vector2(204, 859.8), Vector2(106, 860.8), Vector2(44, 859.9),
	Vector2(-0.7, 860.2), Vector2(-1.5, 787), Vector2(-0.6, 702),
	Vector2(-1.7, 603), Vector2(-0.8, 515), Vector2(-1.9, 406),
	Vector2(-0.5, 329), Vector2(-1.1, 234), Vector2(-0.4, 119),
	Vector2(-1.6, 47),
]


# ============================================================================
# INDICATOR / INTERACTION RANGE CONFIGURATION
# ============================================================================

## Kept for compatibility with the existing shared interaction component.
## The indicator is intentionally hidden for the current implementation.
@export var story_indicator_type: InteractionIndicator.IndicatorType = InteractionIndicator.IndicatorType.PASSAGE

## Interaction rectangle in WORLD units (room coordinates: top-left + size).
## The existing E interaction remains range-based; only its visual indicator
## is hidden. The rectangle is applied to the shared InteractingComponents area.
@export var interact_range_world_rect: Rect2 = Rect2(747, 728, 68, 14)

## A future story sequence can temporarily disallow the direct X shortcut.
@export var allow_perspective_quick_exit := true


# ============================================================================
# MISSION STATE
# ============================================================================

## The exit remains locked until DoorKnockEvent supplies the real progression
## state. This preserves the existing phone/door mission gate.
var _mission_locked: bool = true

## True while the story interaction override owns the door's Interact press.
var _story_mode: bool = false

## True only while the story controller allows a story-interaction press.
var _story_pressable: bool = false


# ============================================================================
# DOOR VIEW STATE
# ============================================================================

var _door_view_open: bool = false
var _door_view_canvas_layer: CanvasLayer = null
var _door_view_ui: InteractionChoiceUI = null
var _door_view_screen: Node = null
var _hidden_objective_hud: CanvasLayer = null
var _door_view_player: Node2D = null
var _door_view_saved_player_position: Vector2 = Vector2.ZERO
var _door_view_lock_owner: StringName = &""

# ============================================================================
# ENTER TREE
# ============================================================================

func _enter_tree() -> void:
	# The base Door.gd creates its corner choice list only in PROMPT_LIST mode.
	# Use DIALOGUE mode to prevent that list from being created. This subclass
	# handles the Interact signal itself, so no dialogue UI is opened either.
	interaction_style = InteractionStyle.DIALOGUE

	# The child starter exists before its _ready() runs. Configure it here so
	# its floating key indicator is never shown, while its E interaction still
	# works normally inside the authored interaction range.
	var starter: InteractionStarter = get_node_or_null("InteractingComponents") as InteractionStarter
	if starter != null:
		starter.indicator_type = story_indicator_type
		starter.show_key_indicator = false
		_apply_interact_range_rect(starter)


## Replaces the shared circle range with the same explicit threshold strip
## used by the existing HomeExitDoor implementation.
func _apply_interact_range_rect(starter: InteractionStarter) -> void:
	var area: Area2D = starter.get_node_or_null("InteractRange") as Area2D
	var shape_node: CollisionShape2D = null
	if area != null:
		shape_node = area.get_node_or_null("CollisionShape2D") as CollisionShape2D
	if shape_node == null:
		return

	var door_scale: float = maxf(area.global_scale.x, 0.0001)
	var rect := RectangleShape2D.new()
	rect.size = interact_range_world_rect.size / door_scale
	shape_node.shape = rect
	shape_node.position = (
		interact_range_world_rect.position + interact_range_world_rect.size * 0.5
		- area.global_position
	) / door_scale


func _ready() -> void:
	# Preserve the shared Door setup: positions the interaction anchor and
	# connects InteractingComponents.interacted to this subclass's override.
	super._ready()
	set_process_input(false)

	# The door begins locked until DoorKnockEvent restores progression state.
	_apply_locked_presentation()


# ============================================================================
# NORMAL INTERACTION — E
# ============================================================================

func _on_interacted() -> void:
	# The opening knock-event story interaction has priority over normal use.
	if _story_mode:
		if _story_pressable:
			story_interaction_pressed.emit()
		return

	# Do not open the view while the mission gate is closed, while another
	# transition is running, or while the image is already displayed.
	if _mission_locked or _is_transitioning or _door_view_open:
		return

	_open_door_view()


## Assembles the full composition while the existing fade covers gameplay.
func _open_door_view() -> void:
	var screen := get_node_or_null("/root/TransitionScreen")
	if screen == null or screen.is_transitioning() or screen.is_cutscene_transitioning():
		return
	if get_tree().get_first_node_in_group(InteractionChoiceUI.PAUSE_BLOCKING_GROUP) != null:
		return

	var player := _find_player() as Node2D
	if player == null:
		push_error("HomeExitDoor: player is missing.")
		return

	_door_view_lock_owner = TransitionExecutor.acquire_player_lock(
		player,
		StringName("home_exit_door_view_%s" % get_path())
	)
	if _door_view_lock_owner == &"":
		push_error("HomeExitDoor: the player input lock could not be acquired.")
		return

	_door_view_screen = screen
	_door_view_player = player
	_door_view_saved_player_position = player.global_position
	_is_transitioning = true
	set_process_input(true)
	interacting_components.set_interaction_locked(true)

	await TransitionExecutor.fade_to_black(self, DOOR_VIEW_CONTEXT)
	if not is_inside_tree():
		return
	_door_view_open = _create_door_view_overlay()
	await TransitionExecutor.fade_to_normal(self)
	if not is_inside_tree():
		return

	_is_transitioning = false
	if not _door_view_open:
		_finish_door_view()
		return

	_door_view_ui.enable_perspective_object_input()


func _create_door_view_overlay() -> bool:
	var canvas_layer := CanvasLayer.new()
	canvas_layer.name = "HomeExitDoorViewCanvasLayer"
	# TransitionScreen is on layer 1. Layer 0 draws this view over the world
	# while keeping the shared fade above the composition.
	canvas_layer.layer = 0
	add_child(canvas_layer)
	_door_view_canvas_layer = canvas_layer

	var choice_ui := INTERACTION_CHOICE_UI_SCENE.instantiate() as InteractionChoiceUI
	canvas_layer.add_child(choice_ui)
	_door_view_ui = choice_ui
	if not choice_ui.start_perspective_interaction(
		DOOR_VIEW_BACKGROUND,
		DOOR_VIEW_OPTIONS,
		DOOR_VIEW_OPTIONS_ORIGIN,
		["EXIT", "STAY"],
		[PackedVector2Array(EXIT_CHOICE_REGION), PackedVector2Array(STAY_CHOICE_REGION)],
		[EXIT_TEXT_BOUNDS, STAY_TEXT_BOUNDS],
		[PackedVector2Array(EXIT_GLYPH_CUTS), PackedVector2Array(STAY_GLYPH_CUTS)],
		DOOR_VIEW_OPTIONS_SHADOW_OFFSET,
		DOOR_VIEW_OPTIONS_SHADOW_OPACITY
	):
		push_error("HomeExitDoor: could not open perspective choices.")
		_hide_door_view()
		return false

	choice_ui.perspective_background.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	var door_size := DOOR_VIEW_OBJECT.get_size() * (
		DOOR_VIEW_OBJECT_WIDTH / DOOR_VIEW_OBJECT.get_width()
	)
	var door_artwork := choice_ui.add_perspective_artwork(
		DOOR_VIEW_OBJECT, Rect2(DOOR_VIEW_OBJECT_ORIGIN, door_size)
	)
	door_artwork.name = "DoorArtwork"
	var controller := get_node_or_null(lighting_controller_path) as HomeTimeOfDay
	var source: HomeWindowLightRenderer
	var profile: EnvironmentLightingProfile = HOME_LIGHTING_PROFILE
	if controller != null:
		source = controller.get_node_or_null(controller.window_light_renderer_path) as HomeWindowLightRenderer
		if controller.lighting_profile != null:
			profile = controller.lighting_profile
	var environment := choice_ui.perspective_environment
	environment.bind_lighting(DOOR_LIGHTING, source, profile)
	var view_material := environment.material as ShaderMaterial
	view_material.set_shader_parameter("frame_rect", Vector4(DOOR_VIEW_OBJECT_ORIGIN.x,
			DOOR_VIEW_OBJECT_ORIGIN.y, door_size.x, door_size.y))
	door_artwork.set_instance_shader_parameter(&"door_receiver", true)
	var outline_scale := door_size / DOOR_SELECTION_OUTLINE_REFERENCE_SIZE
	var outline := PackedVector2Array()
	for point: Vector2 in DOOR_SELECTION_OUTLINE:
		outline.append(point * outline_scale)
	choice_ui.set_perspective_selectable_object(door_artwork, outline)
	choice_ui.choice_selected.connect(_on_door_view_choice)
	choice_ui.perspective_close_requested.connect(_close_door_view)

	# The objective layer can re-show its HUD on transition_ended. Hide only
	# its canvas during inspection and let its normal state updates continue.
	var objective_hud := get_node_or_null("/root/ObjectiveUI") as CanvasLayer
	if objective_hud != null and objective_hud.visible:
		_hidden_objective_hud = objective_hud
		objective_hud.hide()
	return true


func _on_door_view_choice(index: int, _text: String) -> void:
	if index == 0 and not _mission_locked and not _story_mode:
		_exit_from_door_view()
	else:
		_close_door_view()


func _input(event: InputEvent) -> void:
	# During a fade the composition may not be mounted to consume mouse input.
	if _is_transitioning and event is InputEventMouse:
		get_viewport().set_input_as_handled()
	elif event is InputEventKey and (
		event.keycode in [KEY_X, KEY_ESCAPE] or event.physical_keycode in [KEY_X, KEY_ESCAPE]
	):
		# Consume Escape before PauseMenu's unhandled-input stage. Echoes
		# cannot cancel the view or pause the game once the view has closed.
		get_viewport().set_input_as_handled()
		if event.pressed and not event.echo and _door_view_open and not _is_transitioning:
			if event.keycode == KEY_ESCAPE or event.physical_keycode == KEY_ESCAPE:
				_door_view_ui.back_from_perspective()
			elif allow_perspective_quick_exit:
				_close_door_view()


func _begin_door_view_close() -> bool:
	if not _door_view_open or _is_transitioning:
		return false

	_is_transitioning = true
	_door_view_ui.disable_perspective_input()
	return true


func _close_door_view() -> void:
	if not _begin_door_view_close():
		return

	await TransitionExecutor.fade_to_black(self, DOOR_VIEW_CONTEXT)
	if not is_inside_tree():
		return
	_hide_door_view()
	if is_instance_valid(_door_view_player):
		_door_view_player.global_position = _door_view_saved_player_position
	await TransitionExecutor.fade_to_normal(self)
	if is_inside_tree():
		_finish_door_view()


func _exit_from_door_view() -> void:
	if not _begin_door_view_close():
		return

	AudioManager.play_door_open()
	await _run_door_transition(_hide_door_view)
	if not is_inside_tree():
		return
	if _door_view_open:
		# The shared transition rejected the destination before fading.
		_is_transitioning = false
		await _close_door_view()
		return

	_finish_door_view()


func _hide_door_view() -> void:
	_door_view_open = false
	if is_instance_valid(_door_view_ui):
		_door_view_ui.close_dialogue()
	_door_view_ui = null
	if is_instance_valid(_door_view_canvas_layer):
		_door_view_canvas_layer.visible = false
		_door_view_canvas_layer.queue_free()
	_door_view_canvas_layer = null
	_restore_objective_hud()


func _restore_objective_hud() -> void:
	if is_instance_valid(_hidden_objective_hud):
		_hidden_objective_hud.show()
	_hidden_objective_hud = null


func _finish_door_view() -> void:
	set_process_input(false)
	_release_door_view_player_lock()
	_restore_interaction_lock_after_view()
	_door_view_screen = null
	_is_transitioning = false


func _exit_tree() -> void:
	var screen := _door_view_screen
	if _is_transitioning and is_instance_valid(screen) and screen.is_transitioning():
		var animation := screen.get_node_or_null("AnimationPlayer") as AnimationPlayer
		if animation != null and animation.current_animation != &"fade_to_normal":
			# The door can disappear while its fade is still covering the screen.
			screen.fade_to_normal.call_deferred()
	set_process_input(false)
	if is_instance_valid(_door_view_canvas_layer):
		_door_view_canvas_layer.queue_free()
	_door_view_canvas_layer = null
	_door_view_ui = null
	_door_view_open = false
	_door_view_screen = null
	_is_transitioning = false
	_release_door_view_player_lock()
	_restore_objective_hud()


func _release_door_view_player_lock() -> void:
	if is_instance_valid(_door_view_player) and _door_view_lock_owner != &"":
		TransitionExecutor.release_player_lock(
			_door_view_player,
			_door_view_lock_owner
		)

	_door_view_lock_owner = &""
	_door_view_player = null


## Restore the starter's lock according to the current mission/story state.
## This avoids accidentally unlocking the door if progression changed while
## the view was open.
func _restore_interaction_lock_after_view() -> void:
	if _story_mode:
		interacting_components.set_interaction_locked(not _story_pressable)
	elif _mission_locked:
		interacting_components.set_interaction_locked(true)
	else:
		interacting_components.set_interaction_locked(false)


# ============================================================================
# MISSION LOCK — EXISTING STORY GATE
# ============================================================================

## Called by DoorKnockEvent with the real progression state:
## locked == not (phone_mission_complete and door_mission_complete).
func set_mission_locked(locked: bool) -> void:
	_mission_locked = locked

	# The story override owns interaction presentation until it ends.
	if _story_mode:
		return

	if locked:
		_apply_locked_presentation()
	else:
		_restore_prompt_for_current_overlap()


func is_mission_locked() -> bool:
	return _mission_locked


# ============================================================================
# STORY INTERACTION OVERRIDE — EXISTING DOOR-KNOCK EVENT
# ============================================================================

## Enables the knock-mission interaction. The indicator remains hidden as
## requested; the player can still press the existing Interact action (E).
func begin_story_interaction() -> void:
	if _story_mode:
		set_story_interaction_enabled(true)
		return

	_story_mode = true
	interacting_components.show_key_indicator = false

	if _prompt != null:
		_prompt.hide_prompt()

	set_story_interaction_enabled(true)


## Enables/disables story presses. Disabled during the cinematic conversation
## or recovery; the existing starter lock ignores Interact during those states.
func set_story_interaction_enabled(enabled: bool) -> void:
	if not _story_mode:
		return

	_story_pressable = enabled
	interacting_components.set_interaction_locked(not enabled)


## Leaves the story override and restores the current mission-lock state.
func end_story_interaction() -> void:
	if not _story_mode:
		return

	_story_mode = false
	_story_pressable = false
	interacting_components.set_interaction_locked(true)
	interacting_components.show_key_indicator = false

	if _mission_locked:
		_apply_locked_presentation()
	else:
		_restore_prompt_for_current_overlap()


func is_story_interaction_active() -> bool:
	return _story_mode


# ============================================================================
# BASE DOOR OVERRIDES — KEEP MISSION LOCK AUTHORITATIVE
# ============================================================================

## The normal unlocked interaction is handled by _open_door_view(). During
## story mode, Interact emits story_interaction_pressed. Never open the base
## dialogue or prompt-list UI from this door.


## These methods remain as defensive gates if another system calls the base
## door choice/transition paths directly.
func _on_choice_selected(choice_index: int, choice_text: String) -> void:
	if _mission_locked and choice_index == 0:
		_report_blocked_transition("dialogue confirm")
		return

	super._on_choice_selected(choice_index, choice_text)


func _on_prompt_choice_selected(index: int, text: String) -> void:
	if _mission_locked and index == 0:
		_report_blocked_transition("prompt-list choice")
		return

	super._on_prompt_choice_selected(index, text)


## Applies the existing mission gate to the EXIT choice and direct callers.
func _run_door_transition(on_covered: Callable = Callable()) -> void:
	if _mission_locked or _story_mode:
		_report_blocked_transition("transition entry")
		return

	await super._run_door_transition(on_covered)


# ============================================================================
# LOCKED / OVERLAP HELPERS
# ============================================================================

func _apply_locked_presentation() -> void:
	interacting_components.set_interaction_locked(true)
	interacting_components.show_key_indicator = false

	if _prompt != null:
		_prompt.hide_prompt()


## The old prompt-list scene is not created in this implementation because
## interaction_style is DIALOGUE. Keep this method so existing mission-state
## calls continue to unlock the starter safely when the mission completes.
func _restore_prompt_for_current_overlap() -> void:
	if _story_mode or _mission_locked:
		return

	interacting_components.show_key_indicator = false
	interacting_components.set_interaction_locked(false)


func _player_is_overlapping() -> bool:
	if _interact_range == null:
		return false

	for body: Node2D in _interact_range.get_overlapping_bodies():
		if body.is_in_group("player"):
			return true

	return false


func _report_blocked_transition(source: String) -> void:
	push_warning(
		"HomeExitDoor '%s': transition blocked (%s) — the opening phone call and the stranger conversation are not both complete." % [name, source]
	)
