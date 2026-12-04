extends TransitionCondition
class_name GameStateBoolCondition

@export var property_name: StringName = &""
@export var expected_value: bool = true

func is_met(_trigger: Node, _body: Node2D) -> bool:
	if String(property_name).is_empty():
		push_error("GameStateBoolCondition: property_name is empty.")
		return false

	var actual: Variant = GameState.get(String(property_name))
	if not (actual is bool):
		push_error("GameStateBoolCondition: GameState.%s is not a bool or does not exist." % String(property_name))
		return false

	return bool(actual) == expected_value
