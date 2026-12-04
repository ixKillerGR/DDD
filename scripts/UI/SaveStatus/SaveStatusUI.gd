# res://scripts/UI/SaveStatus/SaveStatusUI.gd
extends CanvasLayer

## SaveStatusUI — the single player-facing persistence-feedback surface for
## The VEIL (save-system repair: SAV-1 / SAV-2).
##
## GameState (the only persistence AutoLoad) creates exactly one instance of
## this scene as its own child, so the surface exists in every context where
## persistence operations can happen: the Main Menu, gameplay, the Pause Menu
## (this layer processes while the tree is paused), scene transitions, and
## application shutdown. There is deliberately no second notification system
## and no additional AutoLoad.
##
## Two elements:
##   - Banner: a small bottom-center strip. Save failures and blocked-write
##     conditions stay visible while the condition persists and disappear once
##     a later save succeeds; backup recovery / archived-save notices are
##     one-shot and fade after a readable interval.
##   - Quit prompt: shown when the application is asked to close (window close
##     request or Main Menu Quit) and the final save failed or is blocked. It
##     offers retry / exit without saving / cancel; all policy (including the
##     actual quit) stays in GameState, this scene only presents the choice.
##
## The UI is a passive view: it subscribes to GameState's persistence signals
## and pulls GameState's read-only status getters. It never writes anything.

signal quit_prompt_retry_requested
signal quit_prompt_exit_without_saving
signal quit_prompt_cancelled

# --- Banner copy -------------------------------------------------------------
const TITLE_SAVE_FAILED := "PROGRESS NOT SAVED"
const MESSAGE_SAVE_FAILED := "The game could not write your progress to disk:\n%s\nAutosave keeps retrying."
const TITLE_BLOCKED_FUTURE := "SAVING DISABLED"
const MESSAGE_BLOCKED_FUTURE := "Your save was created by a newer version of the game. It has been preserved and not modified; this session's progress will not be saved."
const TITLE_BLOCKED_PROTECTED := "SAVE FILES PROTECTED"
const MESSAGE_BLOCKED_PROTECTED := "Your save files could not be read or safely archived. They have been left untouched, and saving is disabled so they cannot be overwritten."
const TITLE_SAVED := "PROGRESS SAVED"
const MESSAGE_SAVED := "The game can write your progress to disk again."

# --- Quit prompt copy --------------------------------------------------------
const DIALOG_TITLE_FAILED := "SAVE FAILED"
const MESSAGE_DIALOG_FAILED := "Your progress could not be saved:\n%s\n\nRetry saving, or exit without saving?"
const MESSAGE_DIALOG_FAILED_AGAIN := "Your progress still could not be saved:\n%s\n\nRetry saving, or exit without saving?"
const DIALOG_TITLE_BLOCKED := "SAVING DISABLED"
const MESSAGE_DIALOG_BLOCKED_FUTURE := "Your save belongs to a newer version of the game. It has been preserved and not modified.\n\nYou can quit safely — this session's progress will not be saved."
const MESSAGE_DIALOG_BLOCKED_PROTECTED := "Saving is disabled to protect save files that could not be read. No files have been modified.\n\nYou can quit safely — this session's progress will not be saved."

# --- Presentation tuning -----------------------------------------------------
const WARNING_COLOR := Color(0.85, 0.24, 0.2, 1.0)
const NOTICE_COLOR := Color(0.8, 0.64, 0.34, 1.0)
const FADE_IN_TIME := 0.35
const FADE_OUT_TIME := 0.6
const DIALOG_FADE_TIME := 0.15
## One-shot notices stay up long enough to actually be read.
const NOTICE_SECONDS := 9.0
const SAVED_NOTICE_SECONDS := 3.0

@onready var banner: Control = $Banner
@onready var banner_title: Label = $Banner/Panel/Margin/VBox/TitleLabel
@onready var banner_message: Label = $Banner/Panel/Margin/VBox/MessageLabel
@onready var quit_dialog: Control = $QuitDialog
@onready var dialog_title: Label = $QuitDialog/Center/Panel/Margin/VBox/TitleLabel
@onready var dialog_message: Label = $QuitDialog/Center/Panel/Margin/VBox/MessageLabel
@onready var retry_button: Button = $QuitDialog/Center/Panel/Margin/VBox/ButtonsRow/Retry
@onready var exit_without_saving_button: Button = $QuitDialog/Center/Panel/Margin/VBox/ButtonsRow/ExitWithoutSaving
@onready var cancel_button: Button = $QuitDialog/Center/Panel/Margin/VBox/ButtonsRow/Cancel

## The owning GameState AutoLoad (this scene is always its direct child).
## Duck-typed on purpose: this UI must not create a parse-time dependency on
## the GameState script.
var _gs: Node = null

## True while a persistent warning (save failure or blocked writes) is shown;
## only a successful save (or a resolved block) clears it.
var _warning_active: bool = false
var _persistent_title: String = ""
var _persistent_message: String = ""

## The last load notice this UI already announced, so pulling the status again
## never re-announces an old recovery notice.
var _last_load_notice: Dictionary = {}

## Invalidates pending one-shot hide callbacks when a newer message replaces
## the current one.
var _notice_generation: int = 0

var _banner_tween: Tween = null
var _dialog_tween: Tween = null


func _ready() -> void:
	banner.modulate.a = 0.0
	banner.visible = false
	quit_dialog.visible = false

	retry_button.pressed.connect(_on_retry_pressed)
	exit_without_saving_button.pressed.connect(_on_exit_without_saving_pressed)
	cancel_button.pressed.connect(_on_cancel_pressed)

	# Keyboard wrap: Retry -> Exit -> Cancel -> Retry. Cancel is the default
	# focus, matching the project's safe-default convention for destructive
	# choices.
	retry_button.focus_next = retry_button.get_path_to(exit_without_saving_button)
	retry_button.focus_previous = retry_button.get_path_to(cancel_button)
	exit_without_saving_button.focus_next = exit_without_saving_button.get_path_to(cancel_button)
	exit_without_saving_button.focus_previous = exit_without_saving_button.get_path_to(retry_button)
	cancel_button.focus_next = cancel_button.get_path_to(retry_button)
	cancel_button.focus_previous = cancel_button.get_path_to(exit_without_saving_button)

	_gs = get_parent()
	if _gs != null:
		if _gs.has_signal("save_failed"):
			_gs.save_failed.connect(_on_save_failed)
		if _gs.has_signal("save_succeeded"):
			_gs.save_succeeded.connect(_on_save_succeeded)
		if _gs.has_signal("loaded_from_backup"):
			_gs.loaded_from_backup.connect(_on_persistence_status_changed)
		if _gs.has_signal("load_failed"):
			_gs.load_failed.connect(_on_persistence_status_changed)

	# Pull whatever already happened (a boot-time load failure or recovery
	# precedes the first frame of the Main Menu).
	_refresh_from_game_state()


func _unhandled_input(event: InputEvent) -> void:
	if not quit_dialog.visible:
		return
	if not event.is_action_pressed("ui_cancel"):
		return
	if event.is_echo():
		return
	get_viewport().set_input_as_handled()
	_on_cancel_pressed()


# =============================================================================
# PUBLIC API (called by GameState only)
# =============================================================================

## Shows the quit-choice prompt. `blocked` selects the no-write variant
## (retry is not offered when writing is impossible); otherwise the prompt
## explains the failed save and offers retry / exit without saving / cancel.
func show_quit_prompt(reason: String, blocked: bool) -> void:
	retry_button.visible = not blocked
	if blocked:
		dialog_title.text = DIALOG_TITLE_BLOCKED
		dialog_message.text = _blocked_dialog_message()
	else:
		dialog_title.text = DIALOG_TITLE_FAILED
		dialog_message.text = MESSAGE_DIALOG_FAILED % reason

	quit_dialog.visible = true
	quit_dialog.modulate.a = 0.0
	if _dialog_tween and _dialog_tween.is_valid():
		_dialog_tween.kill()
	_dialog_tween = create_tween()
	_dialog_tween.tween_property(quit_dialog, "modulate:a", 1.0, DIALOG_FADE_TIME)\
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)

	cancel_button.grab_focus()


## Updates the prompt after a retry attempt failed again. Only meaningful on
## the non-blocked path.
func update_quit_prompt_failure(reason: String) -> void:
	if not quit_dialog.visible or not retry_button.visible:
		return
	dialog_message.text = MESSAGE_DIALOG_FAILED_AGAIN % reason


# =============================================================================
# STATE PULLING
# =============================================================================

## Recomputes what should currently be visible from GameState's read-only
## status. Priority: blocked writes > active save failure > one-shot load
## notice.
func _refresh_from_game_state() -> void:
	if _gs == null:
		return

	if _gs.has_method("is_saving_blocked") and _gs.is_saving_blocked():
		if _gs.has_method("is_save_blocked_by_newer_version") and _gs.is_save_blocked_by_newer_version():
			_show_persistent_warning(TITLE_BLOCKED_FUTURE, MESSAGE_BLOCKED_FUTURE)
		else:
			_show_persistent_warning(TITLE_BLOCKED_PROTECTED, MESSAGE_BLOCKED_PROTECTED)
		return

	var failure_reason: String = ""
	if _gs.has_method("get_last_save_failure_reason"):
		failure_reason = String(_gs.get_last_save_failure_reason())
	if not failure_reason.is_empty():
		_show_persistent_warning(TITLE_SAVE_FAILED, MESSAGE_SAVE_FAILED % failure_reason)
		return

	# Nothing is wrong right now; retire a stale warning and announce a
	# load notice if one has not been shown yet.
	if _warning_active:
		_clear_persistent_warning()

	_announce_load_notice_once()


func _announce_load_notice_once() -> void:
	if not _gs.has_method("get_load_notice"):
		return
	var notice: Dictionary = _gs.get_load_notice()
	if notice == _last_load_notice:
		return
	_last_load_notice = notice
	if notice.is_empty():
		return
	_show_notice(
		String(notice.get("title", "")),
		String(notice.get("message", "")),
		NOTICE_SECONDS
	)


# =============================================================================
# SIGNAL HANDLERS
# =============================================================================

func _on_save_failed(_reason: String) -> void:
	_refresh_from_game_state()


func _on_save_succeeded() -> void:
	# Only the transition out of a warning is announced: save_succeeded fires
	# on every autosave, and a "saved" toast each time would be noise.
	if _warning_active:
		_clear_persistent_warning()


func _on_persistence_status_changed(_reason: String = "") -> void:
	_refresh_from_game_state()


# =============================================================================
# BANNER
# =============================================================================

func _show_persistent_warning(title: String, message: String) -> void:
	_warning_active = true
	if _persistent_title == title and _persistent_message == message and banner.visible:
		# Identical warning already on screen — do not re-animate or re-announce.
		return
	_persistent_title = title
	_persistent_message = message
	_notice_generation += 1
	_set_banner_contents(title, message, WARNING_COLOR)
	_fade_banner_in()


func _clear_persistent_warning() -> void:
	_warning_active = false
	_persistent_title = ""
	_persistent_message = ""
	_set_banner_contents(TITLE_SAVED, MESSAGE_SAVED, NOTICE_COLOR)
	_fade_banner_in()
	_schedule_banner_hide(SAVED_NOTICE_SECONDS)


func _show_notice(title: String, message: String, seconds: float) -> void:
	if _warning_active:
		# A persistent warning outranks an informational notice.
		return
	_set_banner_contents(title, message, NOTICE_COLOR)
	_fade_banner_in()
	_schedule_banner_hide(seconds)


func _set_banner_contents(title: String, message: String, title_color: Color) -> void:
	banner_title.text = title
	banner_title.add_theme_color_override("font_color", title_color)
	banner_message.text = message


func _fade_banner_in() -> void:
	if _banner_tween and _banner_tween.is_valid():
		_banner_tween.kill()
	banner.visible = true
	_banner_tween = create_tween()
	_banner_tween.tween_property(banner, "modulate:a", 1.0, FADE_IN_TIME)\
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


func _fade_banner_out() -> void:
	if not banner.visible:
		return
	if _banner_tween and _banner_tween.is_valid():
		_banner_tween.kill()
	_banner_tween = create_tween()
	_banner_tween.tween_property(banner, "modulate:a", 0.0, FADE_OUT_TIME)\
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	_banner_tween.tween_callback(_hide_banner)


func _hide_banner() -> void:
	# Never hide a banner that became a warning (or a newer notice) while the
	# fade-out tween was running.
	if _warning_active:
		return
	banner.visible = false


func _schedule_banner_hide(seconds: float) -> void:
	_notice_generation += 1
	var generation: int = _notice_generation
	# process_always: the notice must also expire while the tree is paused.
	var timer: SceneTreeTimer = get_tree().create_timer(seconds, true)
	timer.timeout.connect(func() -> void:
		if generation == _notice_generation and not _warning_active:
			_fade_banner_out()
	)


# =============================================================================
# QUIT PROMPT
# =============================================================================

func _blocked_dialog_message() -> String:
	if _gs != null and _gs.has_method("is_save_blocked_by_newer_version") and _gs.is_save_blocked_by_newer_version():
		return MESSAGE_DIALOG_BLOCKED_FUTURE
	return MESSAGE_DIALOG_BLOCKED_PROTECTED


func _on_retry_pressed() -> void:
	# The prompt stays open: GameState either quits on a successful retry or
	# calls update_quit_prompt_failure().
	quit_prompt_retry_requested.emit()


func _on_exit_without_saving_pressed() -> void:
	quit_prompt_exit_without_saving.emit()


func _on_cancel_pressed() -> void:
	if not quit_dialog.visible:
		return
	_hide_quit_prompt()
	quit_prompt_cancelled.emit()


func _hide_quit_prompt() -> void:
	if _dialog_tween and _dialog_tween.is_valid():
		_dialog_tween.kill()
	_dialog_tween = create_tween()
	_dialog_tween.tween_property(quit_dialog, "modulate:a", 0.0, DIALOG_FADE_TIME)\
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	_dialog_tween.tween_callback(_finish_hide_quit_prompt)


func _finish_hide_quit_prompt() -> void:
	quit_dialog.visible = false
	quit_dialog.modulate.a = 1.0