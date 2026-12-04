extends TransitionEvent
class_name DialogueTransitionEvent

@export var dialogue_id: String = ""
@export var wait_until_finished: bool = true
@export var lines: Array[Dictionary] = []

func run(_trigger: Node, body: Node2D) -> void:
	if lines.is_empty():
		push_error("DialogueTransitionEvent '%s': lines is empty." % dialogue_id)
		return

	var current_scene := body.get_tree().current_scene if body != null else null
	if current_scene == null:
		push_error("DialogueTransitionEvent '%s': current scene is missing." % dialogue_id)
		return

	var choice_ui := InteractionChoicePresenter.show_lines(lines, body, current_scene)
	if choice_ui == null:
		return

	if wait_until_finished:
		await choice_ui.dialogue_finished
