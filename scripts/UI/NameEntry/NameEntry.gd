# res://scripts/UI/NameEntry/NameEntry.gd
extends Control

# Village-style name-entry screen (same family as the main menu, Settings
# and the pause menu: styled Panel, Roboto Condensed Italic type, fading
# divider, flat SettingsButton actions - no baked art).
#
# Two modes:
#   NAME  - "who are you?" panel (no saved progress)
#   RESET - "erase your progress?" dialog (saved progress found)
#
# Public API consumed by MainMenu (unchanged):
#   start_entry_flow()           - entry point, picks the mode
#   grab_name_focus()            - legacy fallback
#   name_confirmed(player_name)  - emitted AFTER the exit animation
#   reset_cancelled              - emitted AFTER the exit animation
#   reset_applied                - emitted AFTER the exit animation
#                                  (GameState.reset_progress() has
#                                  already run by then, exactly as
#                                  MainMenu's handler expects)
#
# ESC backs out of either panel. From the NAME panel it reuses
# `reset_cancelled`, which MainMenu already handles as a generic
# "leave the name entry and return to the menu" signal.
#
# Name rules: letters (any language), digits, space, apostrophe, period and
# hyphen. Anything else is removed live as the player types. Spaces are
# trimmed and collapsed, and at least one letter or digit is required.
#
# While the screen is open the Backdrop swallows mouse clicks, so the menu
# behind it cannot be clicked by accident.
#
# Scene nodes are looked up by scene-unique name (%Name), so you can move
# them around in the editor without touching this script.
#
# SFX slots (AudioStreamPlayer nodes under %SFX, all on the "SFX"
# bus). Drop .ogg streams onto them in the editor; anything left
# empty simply stays silent.
#   OpenSound         - name panel entrance
#   CloseSound        - any exit (confirm / cancel / ESC)
#   TypeSound         - per-keystroke tick (pitch-jittered, throttled)
#   ConfirmSound      - name accepted
#   ErrorSound        - rejected name (falls back to AudioManager)
#   ResetOpenSound    - reset dialog entrance
#   ResetConfirmSound - the wipe is applied (signal-death collapse)
#   HoverSound        - button hover (falls back to AudioManager)
#   ClickSound        - button click (falls back to AudioManager)

signal name_confirmed(player_name: String)
signal reset_cancelled
signal reset_applied

# ============================================================
# TUNING
# ============================================================

# --- Copy (wrapped in tr() where shown, so translations can be added later;
#     with no translation the English text is used as-is) ---
const SECRET_NAME := "alex brumby"  # compared in lowercase
const FLAVOR_TEXT := "Name Your Character"
const HINT_NAME := "PRESS ENTER TO CONFIRM - ESC TO GO BACK"
const HINT_RESET := "ESC TO GO BACK"
const ERROR_EMPTY := "A NAME IS REQUIRED"
const ERROR_NO_LETTERS := "USE AT LEAST ONE LETTER OR NUMBER"
const ERROR_INVALID_CHARS := "LETTERS, NUMBERS, SPACE AND ' . - ONLY"
const ERROR_BLOCKED := "THAT NAME IS NOT AVAILABLE"

# --- Name rules ---
const MIN_NAME_LENGTH := 1
const MAX_NAME_LENGTH := 16
## Lowercase names that cannot be chosen. Empty by default.
const BLOCKED_NAMES: Array[String] = []
# Everything NOT matched here is removed while typing: letters, combining
# marks, digits, space, apostrophe, period, hyphen.
const NAME_DISALLOWED_PATTERN := "[^\\p{L}\\p{M}\\p{N} '.\\-]"
const NAME_LETTER_OR_DIGIT_PATTERN := "[\\p{L}\\p{N}]"

# --- Colors (house tones; the accent is the one shared red) ---
const HINT_DIM_COLOR := Color(0.42, 0.42, 0.4, 1)
const HINT_ERROR_COLOR := SettingsButton.ACCENT_COLOR
const COUNT_DIM_COLOR := Color(0.42, 0.42, 0.4, 1)
const COUNT_FULL_COLOR := SettingsButton.ACCENT_COLOR
const PANEL_FLASH_COLOR := Color(1.0, 0.55, 0.52, 1)

# --- Entrance ---
const BACKDROP_TIME := 0.32
const BACKDROP_ALPHA := 0.7
const PANEL_IN_TIME := 0.34
const PANEL_IN_SCALE := 0.94
const RESET_IN_SCALE := 0.92
const TITLE_DELAY := 0.12
const LINE_DELAY := 0.18
const ELEMENT_DELAY := 0.22
const CONFIRM_DELAY := 0.3
const CONFIRM_RISE := 16.0
const LINE_DRAW_TIME := 0.28
const HINT_DELAY := 0.3
const HINT_IN_TIME := 0.22
const FLOW_READY_TIME := 0.65

# --- Reset dialog entrance ---
const RESET_COPY_DELAY := 0.14
const RESET_COPY_STAGGER := 0.06
const RESET_LINE_DELAY := 0.2
const RESET_BUTTONS_DELAY := 0.3
const RESET_BUTTONS_STAGGER := 0.1
const RESET_BUTTON_IN_TIME := 0.24

# --- Typewriter flavor line ---
const FLAVOR_DELAY := 0.35
const TYPE_SECONDS_PER_CHAR := 0.032

# --- Typing tick ---
const TYPE_SOUND_MIN_GAP := 0.04
const TYPE_PITCH_MIN := 0.94
const TYPE_PITCH_MAX := 1.08

# --- Exit ---
const EXIT_TIME := 0.26
const EXIT_SCALE := 0.965
const EXIT_ELEMENT_TIME := 0.16

# --- Error feedback ---
const SHAKE_STEP := 0.045
const SHAKE_OFFSETS: Array[float] = [12.0, -9.0, 6.0, -3.0, 0.0]
const ERROR_HOLD := 1.6
## Shorter message-only notice (no shake), e.g. "that character isn't allowed".
const NOTICE_HOLD := 1.4

# --- Confirm readiness (dim until there is something to submit) ---
const CONFIRM_DIM_ALPHA := 0.45
const CONFIRM_READY_TIME := 0.18

# --- Reset "signal death" (played when the wipe is confirmed) ---
# The dialog dies like a powered-down tube: one hard blink, the picture
# collapses to a thin red line, the line drains out. No shake, no bloom -
# quick and mechanical, like pulling a plug.
const DEATH_BLINK_TIME := 0.04
const DEATH_COLLAPSE_TIME := 0.09
const DEATH_COLLAPSE_SCALE_Y := 0.012
const DEATH_BACKDROP_TIME := 0.07
const DEATH_BACKDROP_ALPHA := 0.95
const DEATH_LINE_IN_TIME := 0.05
const DEATH_LINE_HOLD := 0.06
const DEATH_LINE_OUT_TIME := 0.06

# ============================================================
# STATE
# ============================================================

enum Mode { NONE, NAME, RESET }

@onready var backdrop: ColorRect = %Backdrop
@onready var panel_box: Panel = %PanelBox
@onready var title_label: Label = %TitleLabel
@onready var title_line: Control = %TitleLine
@onready var flavor_label: Label = %FlavorLabel
@onready var name_input: LineEdit = %NameInput
@onready var char_count: Label = %CharCount
@onready var confirm_button: SettingsButton = %ConfirmButton
@onready var hint_label: Label = %HintLabel
@onready var game_reset: Control = %GameReset
@onready var reset_box: Panel = %ResetBox
@onready var reset_title: Label = %ResetTitle
@onready var reset_line: Control = %ResetLine
@onready var reset_message: Label = %ResetMessage
@onready var reset_warning: Label = %ResetWarning
@onready var apply_button: SettingsButton = %Apply
@onready var cancel_button: SettingsButton = %Cancel
@onready var collapse_line: ColorRect = %CollapseLine

# --- Optional SFX (all on the "SFX" bus) ---
@onready var open_sound: AudioStreamPlayer = %OpenSound
@onready var close_sound: AudioStreamPlayer = %CloseSound
@onready var type_sound: AudioStreamPlayer = %TypeSound
@onready var confirm_sound: AudioStreamPlayer = %ConfirmSound
@onready var error_sound: AudioStreamPlayer = %ErrorSound
@onready var reset_open_sound: AudioStreamPlayer = %ResetOpenSound
@onready var reset_confirm_sound: AudioStreamPlayer = %ResetConfirmSound
@onready var hover_sound: AudioStreamPlayer = %HoverSound
@onready var click_sound: AudioStreamPlayer = %ClickSound

var _mode: Mode = Mode.NONE
var _active: bool = false      # true from start_entry_flow() until an exit signal fires
var _animating: bool = false   # entrance still playing
var _closing: bool = false     # exit already started
var _error_showing: bool = false
var _flow_id: int = 0          # invalidates stale coroutines when a new flow starts
var _last_cancel_frame: int = -1
var _last_type_sound_time: float = -1000.0
var _layout_snapshotted: bool = false

var _name_filter: RegEx
var _letter_or_digit_check: RegEx

# --- FX / animation state ---
var _flow_tween: Tween
var _exit_tween: Tween
var _type_tween: Tween
var _error_tween: Tween
var _shake_tween: Tween
var _flash_tween: Tween
var _confirm_tween: Tween
var _count_tween: Tween
var _death_tween: Tween

# --- Layout snapshots (taken once, after the first layout pass) ---
var _confirm_home_y: float = 0.0
var _input_base_x: float = 0.0


# ============================================================
# LIFECYCLE
# ============================================================

func _ready() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	# One source of truth for the limit (the scene value is only a default).
	name_input.max_length = MAX_NAME_LENGTH

	_build_name_regexes()
	_bind_center_pivots()
	_connect_controls()
	_configure_focus()

	_reset_poses()
	_hide_all_modes()
	_set_input_blocking(false)

	# Container children only know their final size after the first
	# layout pass, so home positions are finalized one frame later (and
	# retried when a flow starts if that pass was not ready yet).
	_snapshot_layout.call_deferred()


func _notification(what: int) -> void:
	# If another script hides the screen mid-flow, stop animating for nothing
	# and release the mouse block.
	if what == NOTIFICATION_VISIBILITY_CHANGED and not visible and _active:
		_flow_id += 1
		_kill_all_tweens()
		_end_flow()


func _input(event: InputEvent) -> void:
	# While the RESET dialog is open with nothing selected yet, TAB
	# (Shift+TAB) is the explicit way in: the first (last) button of the
	# CANCEL <-> APPLY chain takes focus.
	if not visible or not _active or _mode != Mode.RESET or _closing:
		return
	if get_viewport().gui_get_focus_owner() != null:
		return
	var is_next := event.is_action_pressed("ui_focus_next")
	var is_prev := event.is_action_pressed("ui_focus_prev")
	if not is_next and not is_prev:
		return
	get_viewport().set_input_as_handled()
	# Shift+Tab matches BOTH focus actions (key matching ignores the shift
	# modifier), so the physical Shift decides the direction.
	var backwards := is_prev
	if event is InputEventKey:
		backwards = (event as InputEventKey).shift_pressed
	if backwards:
		apply_button.grab_focus()
	else:
		cancel_button.grab_focus()


func _unhandled_input(event: InputEvent) -> void:
	# Only swallow ESC while this screen is actually in use; otherwise the
	# key belongs to whatever is underneath.
	if not visible or not _active:
		return

	if not event.is_action_pressed("ui_cancel") or event.is_echo():
		return

	get_viewport().set_input_as_handled()

	var current_frame := Engine.get_process_frames()
	if _last_cancel_frame == current_frame:
		return
	_last_cancel_frame = current_frame

	if _animating or _closing:
		return

	# ESC backs out of whichever panel is open.
	_back_out()


# ============================================================
# PUBLIC API (MainMenu)
# ============================================================

func start_entry_flow() -> void:
	_kill_all_tweens()

	# A new flow invalidates any coroutine still waiting from an older one.
	_flow_id += 1
	var flow_id := _flow_id

	visible = true
	_active = true
	_closing = false
	_animating = true
	_error_showing = false
	_set_input_blocking(true)

	_reset_poses()
	name_input.text = ""
	_refresh_char_count()

	_mode = Mode.RESET if GameState.has_progress() else Mode.NAME
	_show_mode_nodes()
	_snapshot_layout()

	if _mode == Mode.RESET:
		_set_hint(HINT_RESET, HINT_DIM_COLOR)
		_play_sfx(reset_open_sound)
		_animate_reset_in()
	else:
		_set_hint(HINT_NAME, HINT_DIM_COLOR)
		_play_sfx(open_sound)
		_animate_name_in()

	await get_tree().create_timer(FLOW_READY_TIME).timeout

	if flow_id != _flow_id or _closing:
		return

	_animating = false

	if _mode == Mode.RESET:
		# Deliberately NO default focus on either button: the dialog opens
		# with nothing selected so the player picks a target themselves -
		# hover a button, or TAB into the CANCEL <-> APPLY chain (it wraps,
		# so keyboard focus stays inside the dialog). ESC still backs out.
		var focus_owner := get_viewport().gui_get_focus_owner()
		if focus_owner:
			focus_owner.release_focus()
	else:
		name_input.grab_focus()
		_update_confirm_readiness()


func grab_name_focus() -> void:
	# Legacy fallback - MainMenu only calls this when
	# start_entry_flow() is unavailable.
	if _active and _mode == Mode.NAME and not _closing and not _animating:
		name_input.grab_focus()


# ============================================================
# TWEEN HELPERS
# ============================================================

func _fade(
		tween: Tween,
		node: CanvasItem,
		to_alpha: float,
		time: float,
		delay: float = 0.0,
		trans: Tween.TransitionType = Tween.TRANS_SINE,
		easing: Tween.EaseType = Tween.EASE_OUT
) -> void:
	tween.tween_property(node, "modulate:a", to_alpha, time)\
		.set_trans(trans).set_ease(easing).set_delay(delay)


# ============================================================
# ENTRANCES
# ============================================================

func _animate_name_in() -> void:
	var tween := create_tween().set_parallel(true)
	_flow_tween = tween

	_fade(tween, backdrop, BACKDROP_ALPHA, BACKDROP_TIME)

	# The panel materializes with a soft overshoot, like the
	# SettingsPanel opening.
	_fade(tween, panel_box, 1.0, PANEL_IN_TIME)
	tween.tween_property(panel_box, "scale", Vector2.ONE, PANEL_IN_TIME)\
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	# Title, then the divider sweeps open from its centre.
	_fade(tween, title_label, 1.0, 0.26, TITLE_DELAY)
	tween.tween_property(title_line, "scale:x", 1.0, LINE_DRAW_TIME)\
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)\
		.set_delay(LINE_DELAY)

	# Input field wakes up.
	_fade(tween, name_input, 1.0, 0.28, ELEMENT_DELAY)

	# Confirm button rises into place at the bottom of the panel. It fades
	# in straight to its dimmed "nothing typed yet" level so it doesn't
	# flash bright and then dim when the entrance ends.
	_fade(tween, confirm_button, CONFIRM_DIM_ALPHA, 0.28, CONFIRM_DELAY)
	if _layout_snapshotted:
		confirm_button.position.y = _confirm_home_y + CONFIRM_RISE
		tween.tween_property(confirm_button, "position:y", _confirm_home_y, 0.34)\
			.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)\
			.set_delay(CONFIRM_DELAY)

	_fade(tween, hint_label, 1.0, HINT_IN_TIME, HINT_DELAY)

	_play_flavor_reveal()


func _animate_reset_in() -> void:
	var tween := create_tween().set_parallel(true)
	_flow_tween = tween

	# One shared backdrop level, like the Settings panel.
	_fade(tween, backdrop, BACKDROP_ALPHA, BACKDROP_TIME)

	# The warning lands heavy, like something set down on a table.
	_fade(tween, reset_box, 1.0, PANEL_IN_TIME)
	tween.tween_property(reset_box, "scale", Vector2.ONE, PANEL_IN_TIME + 0.06)\
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	# Copy settles in from the top down.
	_fade(tween, reset_title, 1.0, 0.26, RESET_COPY_DELAY)
	tween.tween_property(reset_line, "scale:x", 1.0, LINE_DRAW_TIME)\
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)\
		.set_delay(RESET_LINE_DELAY)
	_fade(tween, reset_message, 1.0, 0.28, RESET_COPY_DELAY + RESET_COPY_STAGGER)
	_fade(tween, reset_warning, 1.0, 0.3, RESET_COPY_DELAY + RESET_COPY_STAGGER * 2.0)

	# Buttons fade in one after another - APPLY lands last so the eye
	# finishes on the dangerous choice. Their highlight is the shared
	# SettingsButton treatment.
	var buttons: Array[SettingsButton] = [cancel_button, apply_button]
	for index in buttons.size():
		var delay := RESET_BUTTONS_DELAY + index * RESET_BUTTONS_STAGGER
		_fade(tween, buttons[index], 1.0, RESET_BUTTON_IN_TIME, delay)

	_fade(tween, hint_label, 1.0, HINT_IN_TIME, HINT_DELAY)


func _play_flavor_reveal() -> void:
	# Typewriter flavor line inside the panel.
	flavor_label.text = tr(FLAVOR_TEXT)
	flavor_label.visible_ratio = 0.0

	_type_tween = create_tween()
	_type_tween.tween_interval(FLAVOR_DELAY)
	_fade(_type_tween, flavor_label, 1.0, 0.25)
	_type_tween.tween_property(
		flavor_label, "visible_ratio", 1.0,
		flavor_label.text.length() * TYPE_SECONDS_PER_CHAR
	).set_trans(Tween.TRANS_LINEAR)


# ============================================================
# EXIT SEQUENCE
# ============================================================

func _play_exit_sequence() -> void:
	_kill_all_tweens()
	_play_sfx(close_sound)

	var focus_owner := get_viewport().gui_get_focus_owner()
	if focus_owner:
		focus_owner.release_focus()

	var tween := create_tween().set_parallel(true)
	_exit_tween = tween

	_fade(tween, backdrop, 0.0, EXIT_TIME + 0.06, 0.0, Tween.TRANS_SINE, Tween.EASE_IN)

	var fade_nodes: Array[CanvasItem] = []
	var box: Panel
	if _mode == Mode.RESET:
		fade_nodes.append_array([
			apply_button, cancel_button, hint_label,
			reset_title, reset_message, reset_warning,
		])
		box = reset_box
	else:
		fade_nodes.append_array([
			title_label, title_line, flavor_label, name_input,
			char_count, confirm_button, hint_label,
		])
		box = panel_box

	for node in fade_nodes:
		tween.tween_property(node, "modulate:a", 0.0, EXIT_ELEMENT_TIME)

	_fade(tween, box, 0.0, EXIT_TIME, 0.0, Tween.TRANS_SINE, Tween.EASE_IN)
	tween.tween_property(box, "scale", Vector2(EXIT_SCALE, EXIT_SCALE), EXIT_TIME)\
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)

	await tween.finished


## Called right before an exit signal fires: the screen is done, stop eating
## ESC and clicks.
func _end_flow() -> void:
	_active = false
	_animating = false
	_mode = Mode.NONE
	_set_input_blocking(false)


## While the screen is open, the full-screen backdrop swallows clicks so the
## menu underneath cannot be pressed. Released again when the flow ends.
func _set_input_blocking(blocking: bool) -> void:
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP if blocking else Control.MOUSE_FILTER_IGNORE


# ============================================================
# INPUT / BUTTON HANDLERS
# ============================================================

func _on_name_input_submitted(_text: String) -> void:
	_submit_name()


func _on_confirm_pressed() -> void:
	_submit_name()


func _submit_name() -> void:
	if not _active or _animating or _closing:
		return
	if _mode != Mode.NAME:
		return

	var candidate := _normalize_name(name_input.text)

	var problem := _validate_name(candidate)
	if not problem.is_empty():
		_show_error(problem)
		return

	# Secret route trigger (case-insensitive).
	GameState.is_secret_route = candidate.to_lower() == SECRET_NAME

	_play_sfx(confirm_sound)

	_closing = true
	var flow_id := _flow_id
	await _play_exit_sequence()
	if flow_id != _flow_id:
		return

	_end_flow()
	name_confirmed.emit(candidate)


func _on_apply_pressed() -> void:
	if not _active or _animating or _closing:
		return
	if _mode != Mode.RESET:
		return

	_closing = true
	var flow_id := _flow_id

	# MainMenu's handler expects the reset to have happened already. The
	# in-memory reset always completes; when the wipe could NOT be written to
	# disk (SAV-4), reset_progress() keeps the snapshot dirty for the autosave
	# retry and GameState's persistence feedback tells the player - the flow
	# below never claims the reset was persisted, it only continues from the
	# in-memory state the player just confirmed.
	GameState.reset_progress()

	_play_sfx(reset_confirm_sound)

	# The dialog dies (blink, then collapse), then the screen gives way.
	await _play_reset_signal_death()
	if flow_id != _flow_id:
		return
	await _play_exit_sequence()
	if flow_id != _flow_id:
		return

	_end_flow()
	reset_applied.emit()


func _on_cancel_pressed() -> void:
	if not _active or _animating or _closing:
		return
	if _mode != Mode.RESET:
		return

	_back_out()


func _back_out() -> void:
	if _closing:
		return
	_closing = true
	var flow_id := _flow_id
	await _play_exit_sequence()
	if flow_id != _flow_id:
		return

	_end_flow()
	reset_cancelled.emit()


## Keeps typing alive: if a stray click leaves the field without focus and
## nothing else in the panel took it, give it straight back.
func _on_name_input_focus_exited() -> void:
	if not _active or _closing or _mode != Mode.NAME:
		return
	await get_tree().process_frame
	if not _active or _closing or _animating or _mode != Mode.NAME or not visible:
		return
	if get_viewport().gui_get_focus_owner() == null:
		name_input.grab_focus()


# ============================================================
# NAME RULES
# ============================================================

func _build_name_regexes() -> void:
	_name_filter = RegEx.new()
	if _name_filter.compile(NAME_DISALLOWED_PATTERN) != OK:
		push_warning("NameEntry: could not compile the name filter; falling back to control-character stripping.")
		_name_filter = null

	_letter_or_digit_check = RegEx.new()
	if _letter_or_digit_check.compile(NAME_LETTER_OR_DIGIT_PATTERN) != OK:
		push_warning("NameEntry: could not compile the letter/digit check; skipping it.")
		_letter_or_digit_check = null


## Removes disallowed characters only (no trimming).
func _remove_disallowed(text: String) -> String:
	if _name_filter != null:
		return _name_filter.sub(text, "", true)

	var kept := ""
	for i in text.length():
		var code := text.unicode_at(i)
		if code >= 32 and code != 127:
			kept += text[i]
	return kept


## Live-typing cleanup: filter, no leading space, no double spaces.
func _clean_name_text(text: String) -> String:
	var cleaned := _remove_disallowed(text).lstrip(" ")
	while cleaned.contains("  "):
		cleaned = cleaned.replace("  ", " ")
	return cleaned


## Final form that gets saved: trimmed, single spaces.
func _normalize_name(raw: String) -> String:
	var candidate := _remove_disallowed(raw).strip_edges()
	while candidate.contains("  "):
		candidate = candidate.replace("  ", " ")
	return candidate


## Returns an error message, or "" when the name is acceptable.
func _validate_name(candidate: String) -> String:
	if candidate.length() < MIN_NAME_LENGTH:
		return ERROR_EMPTY
	if _letter_or_digit_check != null and _letter_or_digit_check.search(candidate) == null:
		return ERROR_NO_LETTERS
	if candidate.to_lower() in BLOCKED_NAMES:
		return ERROR_BLOCKED
	return ""


# ============================================================
# RESET "SIGNAL DEATH"
# ============================================================

func _play_reset_signal_death() -> void:
	if _death_tween and _death_tween.is_valid():
		_death_tween.kill()

	_death_tween = create_tween()

	# 1) One hard blink - a single frame of signal loss.
	_death_tween.tween_property(reset_box, "modulate:a", 0.0, DEATH_BLINK_TIME)
	_death_tween.tween_property(reset_box, "modulate:a", 1.0, DEATH_BLINK_TIME)

	# 2) The picture collapses to a line while the room drops to black
	#    and the line wakes up - the tube loses power all at once. These
	#    run together; chain() makes the group start AFTER the blink.
	_death_tween.set_parallel(true)
	_death_tween.chain().tween_property(reset_box, "scale:y", DEATH_COLLAPSE_SCALE_Y, DEATH_COLLAPSE_TIME)\
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_death_tween.tween_property(reset_box, "modulate:a", 0.0, DEATH_COLLAPSE_TIME + 0.03)
	_death_tween.tween_property(backdrop, "modulate:a", DEATH_BACKDROP_ALPHA, DEATH_BACKDROP_TIME)\
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	_death_tween.tween_property(collapse_line, "modulate:a", 1.0, DEATH_LINE_IN_TIME)\
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)

	# 3) The line hangs for a breath, then drains out (back to sequential).
	_death_tween.set_parallel(false)
	_death_tween.tween_interval(DEATH_LINE_HOLD)
	_death_tween.tween_property(collapse_line, "modulate:a", 0.0, DEATH_LINE_OUT_TIME)\
		.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)

	await _death_tween.finished


# ============================================================
# LIVE TEXT FEEDBACK
# ============================================================

func _on_name_input_text_changed(new_text: String) -> void:
	# 1) Clean what was typed or pasted, keeping the caret where it belongs.
	var cleaned := _clean_name_text(new_text)
	var had_invalid_characters := _remove_disallowed(new_text).length() != new_text.length()
	if cleaned != new_text:
		var caret_prefix := new_text.substr(0, name_input.caret_column)
		var new_caret := _clean_name_text(caret_prefix).length()
		name_input.text = cleaned
		name_input.caret_column = clampi(new_caret, 0, cleaned.length())

	_play_type_sound()
	_refresh_char_count()
	_update_confirm_readiness()

	# 2) Typing clears any stale error message...
	if _error_showing and not _closing:
		if _error_tween and _error_tween.is_valid():
			_error_tween.kill()
		_error_showing = false
		_set_hint(HINT_NAME, HINT_DIM_COLOR, true)

	# 3) ...unless a character was just rejected, which gets its own notice.
	if had_invalid_characters and not _closing:
		_show_notice(ERROR_INVALID_CHARS)


func _refresh_char_count() -> void:
	var current := name_input.text.length()
	char_count.text = "%d / %d" % [current, MAX_NAME_LENGTH]
	char_count.add_theme_color_override(
		"font_color",
		COUNT_FULL_COLOR if current >= MAX_NAME_LENGTH else COUNT_DIM_COLOR
	)

	if _count_tween and _count_tween.is_valid():
		_count_tween.kill()
	_count_tween = create_tween()
	_count_tween.tween_property(
		char_count, "modulate:a",
		1.0 if current > 0 else 0.0, 0.18
	)


func _update_confirm_readiness() -> void:
	if _animating or _closing:
		return

	# The confirm button "wakes up" once there is something to submit.
	var has_text := not name_input.text.strip_edges().is_empty()
	if _confirm_tween and _confirm_tween.is_valid():
		_confirm_tween.kill()
	_confirm_tween = create_tween()
	_confirm_tween.tween_property(
		confirm_button, "modulate:a",
		1.0 if has_text else CONFIRM_DIM_ALPHA, CONFIRM_READY_TIME
	).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


# ============================================================
# ERROR / NOTICE FEEDBACK
# ============================================================

## Full rejection: sound, red hint, field shake, panel flash.
func _show_error(message: String) -> void:
	_error_showing = true
	_play_error_sound()

	_set_hint(message, HINT_ERROR_COLOR, true)

	# Shake the field.
	if _shake_tween and _shake_tween.is_valid():
		_shake_tween.kill()
	if _layout_snapshotted:
		name_input.position.x = _input_base_x
		_shake_tween = create_tween()
		for offset in SHAKE_OFFSETS:
			_shake_tween.tween_property(
				name_input, "position:x", _input_base_x + offset, SHAKE_STEP
			).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)

	# Briefly bleed the panel red.
	if _flash_tween and _flash_tween.is_valid():
		_flash_tween.kill()
	panel_box.self_modulate = PANEL_FLASH_COLOR
	_flash_tween = create_tween()
	_flash_tween.tween_property(panel_box, "self_modulate", Color.WHITE, 0.5)\
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)

	_schedule_hint_restore(ERROR_HOLD)

	if name_input.is_visible_in_tree():
		name_input.grab_focus()


## Light touch: just the red hint text for a moment, no shake or flash.
func _show_notice(message: String) -> void:
	_error_showing = true
	_set_hint(message, HINT_ERROR_COLOR, true)
	_schedule_hint_restore(NOTICE_HOLD)


func _schedule_hint_restore(hold: float) -> void:
	if _error_tween and _error_tween.is_valid():
		_error_tween.kill()
	_error_tween = create_tween()
	_error_tween.tween_interval(hold)
	_error_tween.tween_callback(_restore_hint_after_error)


func _restore_hint_after_error() -> void:
	_error_showing = false
	if _closing or _mode != Mode.NAME:
		return
	_set_hint(HINT_NAME, HINT_DIM_COLOR, true)


# ============================================================
# SOUND HELPERS
# ============================================================

func _play_sfx(player: AudioStreamPlayer) -> void:
	# Every SFX node is optional: silent until a stream is assigned.
	if player and player.stream:
		player.play()


func _play_error_sound() -> void:
	if error_sound and error_sound.stream:
		error_sound.play()
	elif is_instance_valid(AudioManager):
		if AudioManager.has_method("play_ui_error"):
			AudioManager.play_ui_error()
		elif AudioManager.has_method("play_ui_deny"):
			AudioManager.play_ui_deny()


func _play_hover_sound() -> void:
	if _animating or _closing:
		return
	if hover_sound and hover_sound.stream:
		hover_sound.play()
	elif is_instance_valid(AudioManager) and AudioManager.has_method("play_ui_hover"):
		AudioManager.play_ui_hover()


func _play_type_sound() -> void:
	if not (type_sound and type_sound.stream):
		return

	var now := Time.get_ticks_msec() / 1000.0
	if now - _last_type_sound_time < TYPE_SOUND_MIN_GAP:
		return
	_last_type_sound_time = now

	# Slight pitch jitter keeps rapid typing from sounding mechanical.
	type_sound.pitch_scale = randf_range(TYPE_PITCH_MIN, TYPE_PITCH_MAX)
	type_sound.play()


# ============================================================
# BUTTON FEEDBACK (hover sound; highlight comes from SettingsButton)
# ============================================================

func _connect_action_button(button: BaseButton, callback: Callable) -> void:
	# Click sound: local node when a stream is assigned, otherwise
	# the shared AudioManager UI click.
	if click_sound and click_sound.stream:
		if not button.pressed.is_connected(click_sound.play):
			button.pressed.connect(click_sound.play)
	elif is_instance_valid(AudioManager):
		if not button.pressed.is_connected(AudioManager.play_ui_click):
			button.pressed.connect(AudioManager.play_ui_click)

	if not button.pressed.is_connected(callback):
		button.pressed.connect(callback)

	if not button.mouse_entered.is_connected(_play_hover_sound):
		button.mouse_entered.connect(_play_hover_sound)
	if not button.focus_entered.is_connected(_play_hover_sound):
		button.focus_entered.connect(_play_hover_sound)


# ============================================================
# WIRING / FOCUS
# ============================================================

func _connect_controls() -> void:
	if not name_input.text_submitted.is_connected(_on_name_input_submitted):
		name_input.text_submitted.connect(_on_name_input_submitted)

	if not name_input.text_changed.is_connected(_on_name_input_text_changed):
		name_input.text_changed.connect(_on_name_input_text_changed)

	if not name_input.focus_exited.is_connected(_on_name_input_focus_exited):
		name_input.focus_exited.connect(_on_name_input_focus_exited)

	_connect_action_button(confirm_button, _on_confirm_pressed)
	_connect_action_button(apply_button, _on_apply_pressed)
	_connect_action_button(cancel_button, _on_cancel_pressed)


func _configure_focus() -> void:
	name_input.focus_mode = Control.FOCUS_ALL
	confirm_button.focus_mode = Control.FOCUS_ALL
	apply_button.focus_mode = Control.FOCUS_ALL
	cancel_button.focus_mode = Control.FOCUS_ALL

	# NAME panel: field <-> confirm button.
	_link_focus_pair(name_input, confirm_button, true)

	# RESET panel: CANCEL <-> APPLY (wraps, so focus stays inside the dialog).
	_link_focus_pair(apply_button, cancel_button, false)


## Makes two controls each other's only neighbor/next/previous.
## vertical = up/down neighbors, otherwise left/right.
func _link_focus_pair(first: Control, second: Control, vertical: bool) -> void:
	var to_second := first.get_path_to(second)
	var to_first := second.get_path_to(first)

	first.focus_next = to_second
	first.focus_previous = to_second
	second.focus_next = to_first
	second.focus_previous = to_first

	if vertical:
		first.focus_neighbor_top = to_second
		first.focus_neighbor_bottom = to_second
		second.focus_neighbor_top = to_first
		second.focus_neighbor_bottom = to_first
	else:
		first.focus_neighbor_left = to_second
		first.focus_neighbor_right = to_second
		second.focus_neighbor_left = to_first
		second.focus_neighbor_right = to_first


# ============================================================
# POSE MANAGEMENT
# ============================================================

## Scale animations grow from the middle of each control, even when the
## control is resized (window changes, container layout finishing late).
func _bind_center_pivots() -> void:
	for control: Control in [panel_box, reset_box, title_line, reset_line]:
		_center_pivot(control)
		control.resized.connect(_center_pivot.bind(control))


func _center_pivot(control: Control) -> void:
	control.pivot_offset = control.size * 0.5


func _snapshot_layout() -> void:
	# Container children only know their final size after the first
	# layout pass, so the "home" positions are snapshotted here.
	# Idempotent; the snapshots only count once.
	if _layout_snapshotted or not is_instance_valid(panel_box):
		return
	if panel_box.size.x <= 0.0:
		return
	_confirm_home_y = confirm_button.position.y
	_input_base_x = name_input.position.x
	_layout_snapshotted = true


func _reset_poses() -> void:
	backdrop.modulate.a = 0.0

	# Name panel pose.
	panel_box.modulate.a = 0.0
	panel_box.self_modulate = Color.WHITE
	panel_box.scale = Vector2(PANEL_IN_SCALE, PANEL_IN_SCALE)

	title_label.modulate.a = 0.0
	title_line.modulate.a = 1.0
	title_line.scale = Vector2(0.0, 1.0)

	flavor_label.modulate.a = 0.0
	flavor_label.visible_ratio = 0.0

	name_input.modulate.a = 0.0
	if _layout_snapshotted:
		name_input.position.x = _input_base_x

	char_count.modulate.a = 0.0

	confirm_button.modulate.a = 0.0
	if _layout_snapshotted:
		confirm_button.position.y = _confirm_home_y

	hint_label.modulate.a = 0.0

	# Reset dialog pose.
	reset_box.modulate.a = 0.0
	reset_box.self_modulate = Color.WHITE
	reset_box.scale = Vector2(RESET_IN_SCALE, RESET_IN_SCALE)

	reset_title.modulate.a = 0.0
	reset_line.scale = Vector2(0.0, 1.0)
	reset_message.modulate.a = 0.0
	reset_warning.modulate.a = 0.0

	apply_button.modulate.a = 0.0
	cancel_button.modulate.a = 0.0
	collapse_line.modulate.a = 0.0


func _hide_all_modes() -> void:
	panel_box.visible = false
	game_reset.visible = false
	hint_label.visible = false


func _show_mode_nodes() -> void:
	hint_label.visible = true

	if _mode == Mode.RESET:
		panel_box.visible = false
		game_reset.visible = true
	else:
		panel_box.visible = true
		game_reset.visible = false


func _set_hint(message: String, color: Color, force_visible := false) -> void:
	hint_label.text = tr(message)
	hint_label.add_theme_color_override("font_color", color)
	if force_visible:
		hint_label.modulate.a = 1.0


func _kill_all_tweens() -> void:
	for tween: Tween in [
		_flow_tween,
		_exit_tween,
		_type_tween,
		_error_tween,
		_shake_tween,
		_flash_tween,
		_confirm_tween,
		_count_tween,
		_death_tween,
	]:
		if tween and tween.is_valid():
			tween.kill()