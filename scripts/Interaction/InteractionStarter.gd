extends Node2D
class_name InteractionStarter

signal interacted

@export var interact_key: Key = KEY_E
@export var indicator_offset: Vector2 = Vector2(0, -80)

## Which shared visual category this interactable presents as. Every
## category draws from the same InteractionIndicator system (see that
## script) — this only selects which look and motion it uses.
@export var indicator_type: InteractionIndicator.IndicatorType = InteractionIndicator.IndicatorType.DEFAULT

## Optional. Leave empty for almost every interactable — it inherits
## whatever `indicator_type` above looks like. Only assign a resource here
## if THIS ONE interactable needs a bespoke size/motion/texture that
## differs from the shared style (an unusually large door, a tiny prop).
@export var indicator_style_override: IndicatorStyleData = null

@export var indicator_scene: PackedScene = preload("res://scenes/ui/interaction/InteractionIndicator.tscn")

## Desired interact reach in WORLD units (camera space), independent of this
## interactable's own scale. The InteractRange Area2D is a child that inherits
## the interactable's scale (doors are placed at ~0.25-0.31), so a fixed circle
## radius in the shared scene would be drastically shrunk/ballooned per
## instance. This keeps the prompt reach consistent everywhere.
@export var interact_range_world_radius: float = 38.0

## Set false by interactables that draw their own prompt (the Door's PROMPT_LIST
## style), so the floating "press E" box does not compete with it. The range
## detection itself is unaffected - only the indicator is suppressed.
@export var show_key_indicator: bool = true

@onready var interact_range: Area2D = $InteractRange

var _indicator: InteractionIndicator = null
var _player_in_range: bool = false

# NEW: A flag to prevent the indicator from reappearing during dialogue
var _is_locked: bool = false

func _ready() -> void:
	interact_range.body_entered.connect(_on_body_entered)
	interact_range.body_exited.connect(_on_body_exited)

	# Normalize the InteractRange circle to a consistent WORLD-space reach.
	# The Area2D inherits this interactable's scale, so expand the circle by
	# the inverse scale. The shape is duplicated so the shared scene resource
	# is never mutated across all door/trigger instances.
	var range_shape: CollisionShape2D = interact_range.get_node_or_null("CollisionShape2D")
	if range_shape != null and range_shape.shape is CircleShape2D:
		var circle: CircleShape2D = (range_shape.shape as CircleShape2D).duplicate()
		var parent_scale: float = maxf(interact_range.global_scale.x, 0.0001)
		circle.radius = interact_range_world_radius / parent_scale
		range_shape.shape = circle

	_indicator = indicator_scene.instantiate()
	_indicator.world_offset = indicator_offset
	_indicator.indicator_type = indicator_type
	_indicator.style_override = indicator_style_override
	# Draw above room tiles and characters so the prompt can never be
	# occluded (same approach TriggerZone uses for its indicators).
	_indicator.z_index = 100
	add_child(_indicator)
	SettingsManager.keybinds_changed.connect(_refresh_indicator_key)


func _refresh_indicator_key() -> void:
	_indicator.key_label.text = _get_interact_display_key()

func _unhandled_input(event: InputEvent) -> void:
	if not _player_in_range:
		return
	# Use the "Interact" action so key remapping works consistently across
	# every interactable (TriggerZone, Doors, etc.). The exported `interact_key`
	# is now informational / fallback only; the action map is the source of
	# truth for which physical key triggers interaction.
	if not event.is_action_pressed("Interact") or event.is_echo():
		return
	get_viewport().set_input_as_handled()
	_trigger_interaction()

func _on_body_entered(body: Node2D) -> void:
	if not body.is_in_group("player"):
		return
		
	_player_in_range = true
	
	# Only show the indicator if we are not locked in a dialogue, and only if this
	# interactable wants the floating "press E" box at all.
	if not _is_locked and show_key_indicator:
		_indicator.show_indicator(_get_interact_display_key())

func _on_body_exited(body: Node2D) -> void:
	if not body.is_in_group("player"):
		return
		
	_player_in_range = false
	_indicator.hide_indicator()

func _trigger_interaction() -> void:
	interacted.emit()

## Re-points the floating prompt's world-space offset. Used by Door.gd when
## an instance overrides prompt placement via its own `prompt_offset` export
## (the indicator is already instanced by the time Door._ready runs, so a
## plain assignment to `indicator_offset` alone would come too late).
func set_indicator_world_offset(offset: Vector2) -> void:
	indicator_offset = offset
	if _indicator != null and is_instance_valid(_indicator):
		_indicator.world_offset = offset

# ------------------------------------------------------------
# NEW: Call this from Door.gd to lock/unlock the interaction
# ------------------------------------------------------------
func set_interaction_locked(locked: bool) -> void:
	_is_locked = locked
	
	if locked:
		# We set this to false so the player CANNOT trigger the interaction
		# again by spamming E. They must walk out and walk back in.
		_player_in_range = false
		# Hide the visual indicator immediately
		if _indicator != null:
			_indicator.hide_indicator()
	else:
		# Re-sync against the player's ACTUAL physical overlap instead of
		# leaving _player_in_range stuck at false.
		#
		# Area2D only fires body_entered/body_exited on real enter/exit
		# transitions. If the player never physically left this Area2D
		# while it was locked (the common case: e.g. choosing "Stay" on a
		# Door, or closing a text-only interaction while still standing
		# next to it), no such transition will ever happen, and without
		# this re-sync the interactable would silently stay dead - no
		# indicator, no "E" response - until the player walked away and
		# back in for no in-fiction reason.
		_player_in_range = _is_player_overlapping()
		if _player_in_range and _indicator != null and show_key_indicator:
			_indicator.show_indicator(_get_interact_display_key())

## Returns the display string for the key currently mapped to the "Interact"
## action. Reads from the InputMap so it stays correct after remapping,
## unlike the exported `interact_key` which is a fixed physical key.
func _get_interact_display_key() -> String:
	var events: Array[InputEvent] = InputMap.action_get_events("Interact")
	for event in events:
		if event is InputEventKey:
			if event.physical_keycode != 0:
				return SettingsManager.key_label(event.physical_keycode)
			return OS.get_keycode_string(event.keycode)
	# Fallback: use the exported key (still shows something useful).
	return SettingsManager.key_label(interact_key)


func _is_player_overlapping() -> bool:
	for body: Node2D in interact_range.get_overlapping_bodies():
		if body.is_in_group("player"):
			return true
	return false
