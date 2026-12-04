extends Control

## The VEIL opening introduction — the first concrete cutscene built on the
## reusable CutscenePresentation system.
##
## Responsibilities (content, not architecture):
##   - runs the presentation (illustrations + narration) between the Main
##     Menu's black fade and the ending;
##   - moves the finished presentation into darkness and shows the title card;
##   - hands off to the gameplay session (GameRoot) through the established
##     black-fade + readiness-reveal handshake;
##   - hides the mouse cursor while the introduction plays and restores the
##     previous mode on every exit path.
##
## The exact-name bypass deliberately does NOT live here: MainMenu decides
## whether this scene is entered at all (see should_play_introduction()), so
## a bypassed player never loads, flashes or runs the introduction.
##
## Autoload access: TransitionScreen is resolved through the project's
## absolute node-path convention (/root/TransitionScreen), like GameRoot —
## never through the AutoLoad identifier — so this scene also loads inside
## the project's --script test harnesses (the Godot 4.7 entry-compile trap).

const GAME_ROOT_SCENE_PATH := "res://scenes/game/game_root.tscn"
const MAIN_MENU_SCENE_PATH := "res://scenes/ui/Screens/MainMenu/main_menu.tscn"

## Scene this introduction hands off to after the title card. Defaults to
## the standard gameplay entry; an empty path ends the presentation after
## the title without changing scenes (used by the visual test harness).
@export_file("*.tscn") var destination_scene_path: String = GAME_ROOT_SCENE_PATH

# Title-card pacing (exports so the visual test harness can shorten them).
@export var title_fade_in_sec: float = 0.9
@export var title_convergence_sec: float = 2.6
@export_range(0.80, 0.86, 0.01) var title_opening_span_ratio: float = 0.83
@export var title_glow_strength: float = 0.12
@export var title_line_delay_sec: float = 0.2
@export var subtitle_fade_in_sec: float = 0.7
@export var title_hold_sec: float = 1.75

@onready var presentation: CutscenePresentation = $CutscenePresentation
@onready var title_overlay: Control = $TitleOverlay
@onready var title_label: TitleWordmark = $TitleOverlay/TitleLabel
@onready var subtitle_label: Label = $TitleOverlay/SubtitleLabel
@onready var title_dust: Control = $TitleOverlay/AtmosphericDust

var _previous_mouse_mode: Input.MouseMode = Input.MOUSE_MODE_VISIBLE
var _cursor_hidden: bool = false
var _mid_cutscene_transition: bool = false
var _transition_screen: Node = null


func _ready() -> void:
	_transition_screen = get_node_or_null("/root/TransitionScreen")
	title_overlay.visible = false
	subtitle_label.modulate.a = 0.0
	_hide_cursor()
	# Deferred so a caller (the visual harness / test suite) can override
	# the timings and content in the same frame before the flow starts.
	_run.call_deferred()


func _exit_tree() -> void:
	# Every exit path (normal hand-off, failure, application shutdown) must
	# give the cursor back and must not leave an ink overlay standing.
	_restore_cursor()
	if _transition_screen != null and is_instance_valid(_transition_screen):
		# Only the live owner may reset or release, so the introduction never
		# touches an overlay a presentation still holds.
		if _screen_has_method(&"cutscene_owner") and _transition_screen.cutscene_owner() == self:
			if _mid_cutscene_transition and _screen_has_method(&"cutscene_reset"):
				_transition_screen.cutscene_reset(self)
			if _screen_has_method(&"release_cutscene"):
				_transition_screen.release_cutscene(self)


func _run() -> void:
	if _screen_has_method(&"is_transitioning") and bool(_transition_screen.is_transitioning()):
		# The Main Menu left the screen black. Complete that reveal FIRST
		# (the same handshake GameRoot uses) and only then start the
		# presentation, whose first slide now arrives through the cutscene
		# transition pair — so the first illustration emerges through the
		# ink instead of popping in, and the narration can never begin
		# before the image is visible.
		if _screen_has_method(&"fade_to_normal"):
			await _transition_screen.fade_to_normal()

	var result: int = await presentation.start()

	# Only a presentation that ran to its natural end is followed by the
	# darkness transition and the title card. CANCELLED (the run was
	# interrupted — e.g. the scene is being torn down, which a teardown reset
	# can surface synchronously), INVALID_DATA or BUSY all end the flow here,
	# so a destroyed or rejected scene never starts the title sequence.
	if result != CutscenePresentation.StartResult.COMPLETED or not is_inside_tree():
		return

	await _play_into_darkness()
	await _play_title_card()

	if destination_scene_path.is_empty():
		return

	# The standard gameplay fade (timeout-guarded by TransitionExecutor, the
	# established door/transition helper); GameRoot owns the reveal on the
	# other side of the scene change.
	await TransitionExecutor.fade_to_black(self, "Introduction")

	var error: Error = get_tree().change_scene_to_file(destination_scene_path)
	if error != OK:
		push_error("Introduction: failed to load the destination scene '%s'." % destination_scene_path)
		_return_to_main_menu()


## The final illustration dissolves into darkness through the same cutscene
## transition pair used between illustrations, with the illustration and the
## narration cleared while the ink covers the screen.
func _play_into_darkness() -> void:
	if _screen_has_method(&"cutscene_cover") and _screen_has_method(&"cutscene_reveal"):
		# The presentation has finished and released the cutscene system, so
		# the introduction takes ownership for its own final pair. Refusing to
		# acquire means someone else is mid-transition: clear without a pair
		# rather than fight over the overlay.
		if _screen_has_method(&"acquire_cutscene") and not bool(_transition_screen.acquire_cutscene(self)):
			var holder: String = "<unknown>"
			if _screen_has_method(&"cutscene_owner"):
				holder = str(_transition_screen.cutscene_owner())
			push_error("Introduction: could not acquire the cutscene transition (held by %s); clearing without a transition." % holder)
			presentation.clear_illustration()
			return
		_mid_cutscene_transition = true
		await _transition_screen.cutscene_cover(self)
		presentation.clear_illustration()
		await _transition_screen.cutscene_reveal(self)
		_mid_cutscene_transition = false
		if _screen_has_method(&"release_cutscene"):
			_transition_screen.release_cutscene(self)
	else:
		push_error("Introduction: the cutscene transition API is unavailable; clearing without a transition.")
		presentation.clear_illustration()


func _play_title_card() -> void:
	title_overlay.visible = true
	title_overlay.modulate.a = 0.0
	title_label.opening_span_ratio = title_opening_span_ratio
	title_label.convergence = 0.0
	title_label.glow_strength = 0.0
	subtitle_label.modulate.a = 0.0
	title_dust.modulate.a = 0.0
	var tween: Tween = create_tween()
	tween.tween_property(title_overlay, "modulate:a", 1.0, title_fade_in_sec)\
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(title_label, "convergence", 1.0, title_convergence_sec)\
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.parallel().tween_property(title_label, "glow_strength", title_glow_strength, title_convergence_sec)\
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.parallel().tween_property(title_dust, "modulate:a", 1.0, title_fade_in_sec * 1.8)\
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tween.tween_property(subtitle_label, "modulate:a", 1.0, subtitle_fade_in_sec)\
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)\
		.set_delay(title_line_delay_sec)
	await tween.finished
	await get_tree().create_timer(title_hold_sec, false).timeout


func _hide_cursor() -> void:
	_previous_mouse_mode = Input.get_mouse_mode()
	_cursor_hidden = true
	Input.set_mouse_mode(Input.MOUSE_MODE_HIDDEN)


func _restore_cursor() -> void:
	if not _cursor_hidden:
		return
	_cursor_hidden = false
	Input.set_mouse_mode(_previous_mouse_mode)


func _screen_has_method(method_name: StringName) -> bool:
	return (
		_transition_screen != null
		and is_instance_valid(_transition_screen)
		and _transition_screen.has_method(method_name)
	)


func _return_to_main_menu() -> void:
	if _screen_has_method(&"fade_to_normal"):
		_transition_screen.fade_to_normal()
	var error: Error = get_tree().change_scene_to_file(MAIN_MENU_SCENE_PATH)
	if error != OK:
		push_error("Introduction: failed to return to the Main Menu.")
