extends TransitionEvent
class_name PromptTransitionEvent

@export_multiline var text: String = ""
@export var duration: float = 2.0

func run(_trigger: Node, body: Node2D) -> void:
	if text.strip_edges().is_empty():
		push_error("PromptTransitionEvent: text is empty.")
		return

	var current_scene := body.get_tree().current_scene if body != null else null
	if current_scene == null:
		push_error("PromptTransitionEvent: current scene is missing.")
		return

	var prompt_lines: Array = [{"speaker": "", "text": text}]
	var choice_ui := InteractionChoicePresenter.show_lines(
		prompt_lines,
		body,
		current_scene
	)
	if choice_ui == null:
		return

	# The retired system used a transient floating prompt. Use the approved
	# InteractionChoiceUI presentation instead and preserve its auto-dismiss
	# duration; the UI still supports manual advance before the timeout.
	if duration > 0.0:
		var dismiss_timer := body.get_tree().create_timer(duration)
		dismiss_timer.timeout.connect(choice_ui.close_dialogue, CONNECT_ONE_SHOT)

	await choice_ui.dialogue_finished
