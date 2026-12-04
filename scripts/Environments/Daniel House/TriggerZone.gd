extends Area2D

## TriggerZone — temporary Area2D placeholder for future mission gameplay.
##
## PC_Task currently has no interaction behavior.
## The Area2D remains in the scene so it can later be repurposed as a mission
## interaction, potentially renamed/replaced by something such as:
##     1_Mission/Lights_Mission
##
## For now:
## - The interaction indicator appears while the player is inside the area.
## - Pressing the interaction key does nothing.
## - No dialogue, cutscene, objective, power change, save-state change,
##   camera movement, or other gameplay occurs.
##
## IMPORTANT:
## This script intentionally contains no future mission implementation.
## The mission system will be designed and implemented separately.


# ============================================================================
# INTERACTION INDICATOR
# ============================================================================

## Key text shown in the floating InteractionIndicator prompt.
@export var interaction_key: String = "E"

## Which visual presentation the prompt uses.
@export var indicator_type: InteractionIndicator.IndicatorType = (
	InteractionIndicator.IndicatorType.ENVIRONMENT
)

## World-space offset from this Area2D's origin where the prompt floats.
@export var indicator_offset: Vector2 = Vector2(0, -80)


# ============================================================================
# RESOURCES
# ============================================================================

## Preload the InteractionIndicator scene used by this placeholder.
const INTERACTION_INDICATOR_SCENE: PackedScene = preload(
	"res://scenes/ui/interaction/InteractionIndicator.tscn"
)


# ============================================================================
# STATE
# ============================================================================

var player_body: CharacterBody2D = null
var player_inside: bool = false

## Instanced floating interaction prompt.
var _indicator: InteractionIndicator = null


# ============================================================================
# LIFECYCLE
# ============================================================================

func _ready() -> void:
	if not body_entered.is_connected(_on_body_entered):
		body_entered.connect(_on_body_entered)

	if not body_exited.is_connected(_on_body_exited):
		body_exited.connect(_on_body_exited)

	_create_indicator()


# ============================================================================
# INTERACTION INDICATOR
# ============================================================================

func _create_indicator() -> void:
	# The InteractionIndicator handles its own world-space presentation.
	# This Area2D only provides the anchor position.
	_indicator = INTERACTION_INDICATOR_SCENE.instantiate()
	_indicator.world_offset = indicator_offset
	_indicator.indicator_type = indicator_type

	# Keep the indicator above the environment's visual layers.
	_indicator.z_index = 100

	add_child(_indicator)


func _show_indicator() -> void:
	if _indicator == null or not is_instance_valid(_indicator):
		return

	_indicator.show_indicator(interaction_key)


func _hide_indicator() -> void:
	if _indicator == null or not is_instance_valid(_indicator):
		return

	_indicator.hide_indicator()


# ============================================================================
# AREA SIGNALS
# ============================================================================

func _on_body_entered(body: Node2D) -> void:
	if not body is CharacterBody2D:
		return

	player_body = body as CharacterBody2D
	player_inside = true

	_show_indicator()


func _on_body_exited(body: Node2D) -> void:
	if body != player_body:
		return

	player_body = null
	player_inside = false

	_hide_indicator()
