extends RefCounted
class_name InteractionChoicePresenter

## Small shared bridge for transition resources that need the project's
## InteractionChoiceUI. The UI instance owns the dialogue lifecycle and player
## lock; its CanvasLayer is freed when the UI emits dialogue_finished.
const INTERACTION_CHOICE_UI_SCENE: PackedScene = preload(
	"res://scenes/ui/interaction/InteractionChoiceUI.tscn"
)


static func show_lines(
	lines: Array,
	player: Node,
	parent: Node
) -> InteractionChoiceUI:
	if parent == null or not is_instance_valid(parent):
		push_error("InteractionChoicePresenter: parent is missing or invalid.")
		return null

	var canvas_layer := CanvasLayer.new()
	canvas_layer.name = "InteractionChoiceCanvasLayer"
	parent.add_child(canvas_layer)

	var choice_ui := INTERACTION_CHOICE_UI_SCENE.instantiate() as InteractionChoiceUI
	if choice_ui == null:
		canvas_layer.queue_free()
		push_error("InteractionChoicePresenter: failed to instantiate InteractionChoiceUI.")
		return null

	canvas_layer.add_child(choice_ui)
	choice_ui.dialogue_finished.connect(canvas_layer.queue_free, CONNECT_ONE_SHOT)
	choice_ui.start_dialogue(lines, player)
	return choice_ui
