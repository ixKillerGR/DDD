extends Node2D
# NOTE: was a StaticBody2D. The door is pure interaction now — the shape that
# used to live on this body was removed as unnecessary (no door sprite is drawn;
# the InteractionStarter's Area2D does the detection), and a shape-less
# CollisionObject2D only produced "this node has no shape" warnings in the editor.
# StaticBody2D extends Node2D, so nothing else about the door changes.


# ============================================================================
# DOOR INTERACTION
# ============================================================================

@export_category("Interaction")

@export var dialogue_lines: Array[String] = [
	"Do You Wanna Exit?"
]

## IMPORTANT: _on_choice_selected() below is index-based, not text-based.
## Index 0 MUST be the "confirm / leave" action and index 1 MUST be "stay".
## Reordering this array (e.g. swapping "Leave" and "Stay") silently
## inverts door behavior with no error — only the position matters, not
## the text shown to the player.
@export var choices: Array[String] = [
	"Leave",
	"Stay"
]

## How this interactable presents its options.
##   DIALOGUE    - the full dialogue box (InteractionChoiceUI): a spoken line,
##                 then choices; the player is locked in place while it is open.
##   PROMPT_LIST - the RDR2-style corner list (InteractionPromptList): the options
##                 sit in the bottom-right while the player stands in range, are
##                 picked with the number keys, and the player keeps walking.
##                 Leaving the area fades it away.
enum InteractionStyle {
	DIALOGUE,
	PROMPT_LIST,
}

@export var interaction_style: InteractionStyle = InteractionStyle.PROMPT_LIST

## Name shown under the divider of the prompt list: the thing you are standing
## next to ("CAMPFIRE" in Red Dead Redemption 2).
@export var interaction_label: String = "Door"

## Local-space position of the InteractingComponents child — the interaction
## anchor and range-circle center. Default matches Door.tscn (0, 234), which
## assumes the door's origin sits above its threshold (like Home's LivingRoom
## Exit_Door: origin in the room, doorway at origin + 234 * scale). Override
## per instance when the approach side differs (e.g. an origin ON the bottom
## wall uses (0, -234) so the anchor sits inside the room instead of behind
## the wall).
##
## The preset-range circle is CENTERED on this anchor, so this value alone
## decides where the interactable becomes reachable. If you shift the anchor
## to reposition the floating prompt, compensate `prompt_offset` by the same
## world-space amount — otherwise the whole interaction range moves with the
## anchor (that is how the Exit_Door once became interactive from the middle
## of the room).
@export var interaction_anchor_offset: Vector2 = Vector2(0, 234)

## World-space offset from the anchor where the "press E" prompt floats.
## Default matches the value authored on Door.tscn's starter. Override per
## instance for small rooms where -166 would float the prompt off the
## interactable. Keep it in step with `interaction_anchor_offset`: the range
## circle centers on the anchor while this offset places the prompt, and both
## must land on the threshold.
@export var prompt_offset: Vector2 = Vector2(0, -166)


# ============================================================================
# DOOR TRANSITION
# ============================================================================

@export_category("Transition")

@export var destination_zone: ZoneDefinition
@export_node_path("Marker2D") var destination_marker_path: NodePath
@export var fallback_destination_position: Vector2 = Vector2.ZERO
@export var use_fade: bool = true
@export var apply_camera_immediately: bool = true
@export var lock_player_input_during_transition: bool = true


# ============================================================================
# RESOURCES
# ============================================================================

const INTERACTION_CHOICE_UI_SCENE: PackedScene = preload(
	"res://scenes/ui/interaction/InteractionChoiceUI.tscn"
)

const INTERACTION_PROMPT_SCENE: PackedScene = preload(
	"res://scenes/ui/interaction/InteractionPromptList.tscn"
)


# ============================================================================
# NODES
# ============================================================================

@onready var interacting_components: InteractionStarter = $InteractingComponents

## The starter's Area2D. In PROMPT_LIST style this is what tells the door the
## player walked in or out, so the corner list can appear and fade away on its own.
@onready var _interact_range: Area2D = $InteractingComponents/InteractRange


# ============================================================================
# STATE
# ============================================================================

var _interaction_canvas_layer: CanvasLayer = null
var _interaction_choice_ui: InteractionChoiceUI = null
var _is_transitioning: bool = false
var _prompt: InteractionPromptList = null


# ============================================================================
# READY
# ============================================================================

func _ready() -> void:
	# Apply per-instance interaction layout. Property overrides on nested
	# children of an INSTANCED scene don't survive editor re-saves, so the
	# anchor and prompt placement are forwarded from these root-level
	# exports instead (root property overrides always survive).
	interacting_components.position = interaction_anchor_offset
	interacting_components.set_indicator_world_offset(prompt_offset)

	if not interacting_components.interacted.is_connected(
		_on_interacted
	):
		interacting_components.interacted.connect(
			_on_interacted
		)

	# _on_choice_selected() only defines behavior for index 0 (confirm/leave)
	# and index 1 (stay). Fewer than 2 choices means the "stay" case can
	# never be reached, which is very likely a content mistake.
	if choices.size() < 2:
		push_warning(
			"Door '%s': expected at least 2 choices (confirm + stay), found %d. Check the exported 'choices' array." % [name, choices.size()]
		)

	if interaction_style == InteractionStyle.PROMPT_LIST:
		_set_up_prompt_list()


# ============================================================================
# INTERACTION
# ============================================================================

func _on_interacted() -> void:
	# In PROMPT_LIST style the corner list *is* the interaction: the "E" press must
	# not also open the dialogue box on top of it.
	if interaction_style == InteractionStyle.PROMPT_LIST:
		return

	# Prevent opening the same interaction twice.
	if is_instance_valid(_interaction_choice_ui):
		return

	# Lock the InteractionStarter while the interaction is open.
	interacting_components.set_interaction_locked(true)

	# Create the screen-space interaction UI.
	_interaction_canvas_layer = CanvasLayer.new()
	_interaction_canvas_layer.name = "InteractionChoiceCanvasLayer"

	var current_scene := get_tree().current_scene

	if current_scene == null:
		interacting_components.set_interaction_locked(false)
		_interaction_canvas_layer = null
		return

	current_scene.add_child(_interaction_canvas_layer)

	# Create the generic interaction UI.
	_interaction_choice_ui = INTERACTION_CHOICE_UI_SCENE.instantiate()
	_interaction_canvas_layer.add_child(_interaction_choice_ui)

	# Find the player.
	var player := _find_player()

	if player == null:
		# InteractionChoiceUI silently skips locking player input/movement
		# when player is null, which would let the player walk around while
		# a dialogue box is open. Surface this loudly instead of letting it
		# fail silently in a shipped build.
		push_error(
			"Door '%s': could not find the player (no node in group 'player' and no node named 'player' found). Dialogue will open without locking player movement." % name
		)

	# Listen for the interaction finishing.
	_interaction_choice_ui.dialogue_finished.connect(
		_on_interaction_dialogue_finished,
		CONNECT_ONE_SHOT
	)

	# Listen for a choice being selected.
	_interaction_choice_ui.choice_selected.connect(
		_on_choice_selected
	)

	# Door owns dialogue_lines and choices.
	_interaction_choice_ui.start_dialogue(
		dialogue_lines,
		player,
		choices
	)


# ============================================================================
# CHOICE RESULT
# ============================================================================

func _on_choice_selected(
	choice_index: int,
	_choice_text: String
) -> void:
	match choice_index:
		0:
			# ----------------------------------------------------------------
			# CONFIRM (Enter / Leave — whichever this door represents)
			# ----------------------------------------------------------------
			_is_transitioning = true
			AudioManager.play_door_open()
			_run_door_transition()

		1:
			# ----------------------------------------------------------------
			# STAY
			# ----------------------------------------------------------------
			pass

		_:
			# Future choices can be added here.
			pass


# ============================================================================
# PROMPT LIST STYLE (Red Dead Redemption 2-style corner options)
# ============================================================================

## Wires the corner list: it appears when the player walks into the door's
## interaction Area2D and fades away when they leave. Nothing has to be pressed
## to open or dismiss it, and the player is never locked in place - walking away
## IS the way to decline.
func _set_up_prompt_list() -> void:
	# The floating "press E" box would be a second, competing prompt here, and E
	# is not how these options are picked.
	interacting_components.show_key_indicator = false

	_prompt = INTERACTION_PROMPT_SCENE.instantiate() as InteractionPromptList
	if _prompt == null:
		push_error("Door '%s': could not instantiate the interaction prompt scene." % name)
		return

	# Parented to the door so its lifetime follows the door's: it cannot leak into
	# another zone or outlive the interaction it belongs to.
	add_child(_prompt)
	_prompt.choice_selected.connect(_on_prompt_choice_selected)

	if not _interact_range.body_entered.is_connected(_on_range_body_entered):
		_interact_range.body_entered.connect(_on_range_body_entered)
	if not _interact_range.body_exited.is_connected(_on_range_body_exited):
		_interact_range.body_exited.connect(_on_range_body_exited)


func _on_range_body_entered(body: Node2D) -> void:
	if not body.is_in_group("player") or _is_transitioning or _prompt == null:
		return
	# Re-entering the area always brings the list back, which is what makes
	# walking away a valid way to change your mind.
	_prompt.show_choices(choices, interaction_label)


func _on_range_body_exited(body: Node2D) -> void:
	if not body.is_in_group("player") or _prompt == null:
		return
	_prompt.hide_prompt()


func _on_prompt_choice_selected(index: int, _text: String) -> void:
	if _is_transitioning:
		return

	match index:
		0:
			# CONFIRM (Leave / Enter) - the same transition path the dialogue
			# style uses, including its input lock and fade.
			_is_transitioning = true
			if _prompt != null:
				_prompt.hide_prompt()
			AudioManager.play_door_open()
			_run_door_transition()

		1:
			# STAY - acknowledge, close the list, stay put. Standing still keeps it
			# closed; walking out and back in is what re-opens it.
			# (The key press already clicked: InteractionPromptList owns the press
			# feedback, so playing a second click here would double up.)
			if _prompt != null:
				_prompt.hide_prompt()


# ============================================================================
# INTERACTION FINISHED
# ============================================================================

func _on_interaction_dialogue_finished() -> void:
	# Clean up UI regardless of transition state.
	if is_instance_valid(_interaction_canvas_layer):
		_interaction_canvas_layer.queue_free()

	_interaction_canvas_layer = null
	_interaction_choice_ui = null

	# If a transition is still running, keep the interaction locked.
	# The transition coroutine will release it when done.
	if _is_transitioning:
		return

	# Otherwise, unlock interaction normally.
	interacting_components.set_interaction_locked(false)


# ============================================================================
# DOOR TRANSITION
# ============================================================================

## A covered handoff may be supplied by an interaction that already owns the
## player lock. It removes its presentation under the same fade as the travel.
func _run_door_transition(on_covered: Callable = Callable()) -> void:
	var player := _find_player()
	if player == null:
		push_error("Door: player not found for transition.")
		_finish_transition()
		return

	var context_label: String = "Door '%s'" % name

	# Validate configuration.
	if not TransitionExecutor.validate_destination(
		context_label,
		self,
		destination_zone,
		destination_marker_path,
		fallback_destination_position
	):
		_finish_transition()
		return

	# Acquire input lock on player for the transition.
	var lock_owner: StringName = &""
	var has_covered_handoff := on_covered.is_valid()
	if lock_player_input_during_transition and not has_covered_handoff:
		lock_owner = TransitionExecutor.acquire_player_lock(
			player,
			StringName("door_transition_%s" % get_path())
		)

	# Fade to black.
	var fade_for_travel := use_fade or has_covered_handoff
	if fade_for_travel:
		await TransitionExecutor.fade_to_black(self, context_label)

	if has_covered_handoff:
		if not is_inside_tree():
			return
		on_covered.call()

	# Teleport player.
	var destination: Vector2 = TransitionExecutor.get_destination_position(
		self,
		destination_marker_path,
		fallback_destination_position
	)
	TransitionExecutor.teleport_player(player, destination, destination_zone, context_label)

	# Apply camera limits and snap.
	if apply_camera_immediately:
		await TransitionExecutor.apply_camera_limits_and_snap(
			player,
			destination_zone,
			context_label
		)

	# ── Hold in black ────────────────────────────────────────────────
	# The door-open SFX is 4.34 s. The transition (fade_to_black +
	# camera snap + this hold + fade_to_normal) completes at ≈ 2.6 s —
	# the door creak peaks during the hold and the player emerges into
	# the new zone as the sound begins to decay.
	# fade_to_black = 0.80 s, camera snap ≈ 0.02 s, hold = 0.80 s,
	# fade_to_normal = 1.00 s → total ≈ 2.62 s.
	const DOOR_HOLD_DURATION := 0.8
	await get_tree().create_timer(DOOR_HOLD_DURATION).timeout

	# Fade back in.
	if fade_for_travel:
		await TransitionExecutor.fade_to_normal(self)

	# Release player input lock.
	TransitionExecutor.release_player_lock(player, lock_owner)

	# Finish transition: release interaction lock and reset flag.
	_finish_transition()


func _finish_transition() -> void:
	_is_transitioning = false
	interacting_components.set_interaction_locked(false)


# Destination validation/resolution, input locking, fades, teleport and the
# camera snap are delegated to TransitionExecutor
# (res://scripts/transitions/TransitionExecutor.gd).


# ============================================================================
# PLAYER
# ============================================================================

func _find_player() -> Node:
	var player := get_tree().get_first_node_in_group("player")

	if player != null:
		return player

	var current_scene := get_tree().current_scene

	if current_scene != null:
		var named_player := current_scene.find_child(
			"player",
			true,
			false
		)

		if named_player != null:
			return named_player

	return null
