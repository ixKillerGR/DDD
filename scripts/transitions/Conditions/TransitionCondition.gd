extends Resource
class_name TransitionCondition

@export_multiline var rejection_message: String = ""

func is_met(_trigger: Node, _body: Node2D) -> bool:
	return true
