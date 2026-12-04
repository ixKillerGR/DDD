extends Node

const CLOCK_STEP_RATE := 9_000_000.0 # 150 fictional minutes per real second of held debug input.
const MAIN_MENU := "res://scenes/ui/Screens/MainMenu/main_menu.tscn"

var _reset_dialog: ConfirmationDialog
var _feedback: Label
var _feedback_timer: Timer
var _clock_adjustment := 0.0
var _reset_lock := &""


func _ready() -> void:
	if not OS.is_debug_build():
		queue_free()
		return
	var canvas := CanvasLayer.new()
	canvas.layer = 2
	add_child(canvas)
	_feedback = Label.new()
	_feedback.position = Vector2(24, 24)
	_feedback.hide()
	canvas.add_child(_feedback)
	_feedback_timer = Timer.new()
	_feedback_timer.one_shot = true
	_feedback_timer.timeout.connect(_feedback.hide)
	add_child(_feedback_timer)
	_reset_dialog = ConfirmationDialog.new()
	_reset_dialog.title = "Reset Game Progress"
	_reset_dialog.dialog_text = "Reset all current game progress and return to the title screen?"
	_reset_dialog.ok_button_text = "Reset Progress"
	_reset_dialog.confirmed.connect(_reset_progress)
	_reset_dialog.canceled.connect(_release_reset_lock)
	add_child(_reset_dialog)


func _physics_process(delta: float) -> void:
	if not _available():
		_clock_adjustment = 0.0
		return
	var direction := int(Input.is_action_pressed("debug_time_up")) - int(Input.is_action_pressed("debug_time_down"))
	if direction == 0:
		_clock_adjustment = 0.0
		return
	# Include the ordinary forward rate when reversing the clock.
	var rate := CLOCK_STEP_RATE
	if direction < 0:
		rate += WorldClock.FICTIONAL_MILLISECONDS_PER_REAL_SECOND
	_clock_adjustment += delta * direction * rate
	var whole := int(_clock_adjustment)
	GameState.adjust_debug_world_time(whole)
	_clock_adjustment -= whole


func _input(event: InputEvent) -> void:
	if not _available() or not event is InputEventKey or event.is_echo():
		return
	if event.is_action_pressed("debug_skip_event"):
		get_viewport().set_input_as_handled()
		for controller in get_tree().get_nodes_in_group("debug_skippable_event"):
			if controller.debug_skip_active_dialogue():
				return
		_show_feedback("No active event phase supports skipping.")
	elif event.is_action_pressed("debug_reset_game"):
		get_viewport().set_input_as_handled()
		if get_parent().is_interaction_blocked() or GameState.is_saving_blocked():
			_show_feedback("Reset unavailable while an interaction or save protection is active.")
			return
		_reset_dialog.popup_centered(Vector2i(470, 0))
		_reset_lock = get_parent().player.acquire_input_lock(&"debug_reset_confirmation")
		add_to_group("pause_blocker")
		_reset_dialog.get_cancel_button().grab_focus()


func _available() -> bool:
	return (
		OS.is_debug_build() and not _reset_dialog.visible and not get_tree().paused
		and not get_tree().has_group(&"house_input_modal")
		and GameState.is_gameplay_session_active()
		and not TransitionScreen.is_transitioning() and not TransitionScreen.is_cutscene_transitioning()
	)


func _reset_progress() -> void:
	_release_reset_lock()
	if get_parent().is_interaction_blocked() or GameState.is_saving_blocked():
		_show_feedback("Reset unavailable while an interaction or save protection is active.")
		return
	var saved := GameState.reset_progress()
	var error := get_tree().change_scene_to_file(MAIN_MENU)
	if error != OK:
		push_error("Debug reset: failed to return to Main Menu (%s)." % error_string(error))
	if not saved:
		push_warning("Debug reset: the reset is pending persistence. See the existing save-failure notice.")


func _show_feedback(message: String) -> void:
	_feedback.text = message
	_feedback.show()
	_feedback_timer.start(3.0)


func _release_reset_lock() -> void:
	if _reset_lock == &"":
		return
	if is_instance_valid(get_parent()) and is_instance_valid(get_parent().player):
		get_parent().player.release_input_lock(_reset_lock)
	_reset_lock = &""
	if is_in_group("pause_blocker"):
		remove_from_group("pause_blocker")


func _exit_tree() -> void:
	_release_reset_lock()
