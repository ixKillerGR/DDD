class_name SettingsPanel
extends Control

## Full-screen, Village-style Settings menu: dimmed backdrop, large title
## top-left, a vertical category list on the left, and the selected
## category's rows ("‹ value ›" steppers with thin dividers) on the right.
## The translucent gradient highlight used by every selectable lives in
## SettingsButton/SettingsRow.

signal close_requested
signal interaction_feedback_requested

const SAVE_ERROR_MESSAGE := "Settings could not be saved."

# --- Animation tuning (short, subtle fades; the pause menu keeps its own
# --- root-modulate fade, which composes cleanly with these) ---
const OPEN_TIME := 0.28
const CLOSE_TIME := 0.2
const BACKDROP_ALPHA := 0.70
const DIALOG_TIME := 0.22
const CONTENT_OPEN_SCALE := Vector2(0.985, 0.985)
const CONTENT_CLOSE_SCALE := Vector2(0.99, 0.99)
const ROWS_FADE_IN_TIME := 0.16
const SAVE_ERROR_FADE_TIME := 0.2

# --- Left category list indices (list order is part of the layout) ---
const CATEGORY_AUDIO := 0
const CATEGORY_CAMERA := 1
const CATEGORY_DISPLAY := 2
const CATEGORY_KEYBINDS := 3
const DISPLAY_CONFIRM_SECONDS := 15
const BINDING_LABELS := {
	"up": "Move Up", "down": "Move Down", "left": "Move Left", "right": "Move Right",
	"Interact": "Interact", "sprint": "Sprint", "debug_time_up": "Time Change UP (+)",
	"debug_time_down": "Time Change DOWN (-)", "debug_skip_event": "Skip An Event",
	"debug_reset_game": "Reset The Game",
}

@onready var backdrop: ColorRect = $Backdrop
@onready var content_root: Control = $ContentRoot
@onready var save_error_label: Label = \
	$ContentRoot/Layout/Body/RowsColumn/BottomBar/SaveErrorLabel

@onready var audio_category: SettingsButton = \
	$ContentRoot/Layout/Body/CategoryColumn/AudioCategory
@onready var camera_category: SettingsButton = \
	$ContentRoot/Layout/Body/CategoryColumn/CameraCategory
@onready var display_category: SettingsButton = \
	$ContentRoot/Layout/Body/CategoryColumn/DisplayCategory
@onready var categories: Array[SettingsButton] = [
	audio_category,
	camera_category,
	display_category,
]

@onready var master_row: SettingsRow = \
	$ContentRoot/Layout/Body/RowsColumn/AudioRows/MasterRow
@onready var sfx_row: SettingsRow = \
	$ContentRoot/Layout/Body/RowsColumn/AudioRows/SfxRow
@onready var music_row: SettingsRow = \
	$ContentRoot/Layout/Body/RowsColumn/AudioRows/MusicRow
@onready var camera_row: SettingsRow = \
	$ContentRoot/Layout/Body/RowsColumn/CameraRows/CameraRow
@onready var fullscreen_row: SettingsRow = \
	$ContentRoot/Layout/Body/RowsColumn/DisplayRows/FullscreenRow
@onready var rows_by_category: Array[Array] = [
	[master_row, sfx_row, music_row],
	[camera_row],
	[fullscreen_row],
]
@onready var row_groups: Array[Control] = [
	$ContentRoot/Layout/Body/RowsColumn/AudioRows,
	$ContentRoot/Layout/Body/RowsColumn/CameraRows,
	$ContentRoot/Layout/Body/RowsColumn/DisplayRows,
]

@onready var back_button: SettingsButton = \
	$ContentRoot/Layout/Body/RowsColumn/BottomBar/BackButton
@onready var apply_button: SettingsButton = \
	$ContentRoot/Layout/Body/RowsColumn/BottomBar/ApplyButton

@onready var unsaved_settings: Control = $UnsavedDialog
@onready var unsaved_box: Control = $UnsavedDialog/DialogBox
@onready var discard_button: SettingsButton = \
	$UnsavedDialog/DialogBox/Margin/VBox/ButtonsRow/DiscardButton
@onready var cancel_button: SettingsButton = \
	$UnsavedDialog/DialogBox/Margin/VBox/ButtonsRow/CancelButton

var _selected_category := CATEGORY_AUDIO
## Mouse-hover gate: while the panel opens under a resting cursor, no control
## may light up its hover look (or blip) until the mouse actually moves — a
## control shown beneath a pointer the player never moved must not look picked.
var _mouse_hover_armed := false
var _last_cancel_frame := -1

var _open_tween: Tween
var _close_tween: Tween
var _dialog_tween: Tween
var _error_tween: Tween
var _rows_tween: Tween
var _video_rows: Dictionary = {}
var _resolutions: Array[Vector2i] = []
var _binding_rows: Array[Dictionary] = []
var _key_status: Label
var _capturing: Dictionary = {}
var _binding_confirm: ConfirmationDialog
var _display_confirm: ConfirmationDialog
var _display_timer: Timer
var _previous_window: Dictionary = {}


func _ready() -> void:
	visible = false
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	_hide_unsaved_settings(true)
	_hide_save_error()
	_build_extra_controls()
	_connect_controls()
	_configure_dialog_focus()
	_select_category(CATEGORY_AUDIO)
	_enforce_single_visible_group()
	_load_settings_into_ui()


func _input(event: InputEvent) -> void:
	if visible and not _previous_window.is_empty() and not _display_confirm.visible:
		get_viewport().set_input_as_handled()
		return
	if visible and not _capturing.is_empty() and not _binding_confirm.visible:
		get_viewport().set_input_as_handled()
		if event is InputEventKey and event.pressed and not event.echo:
			_capture_binding(event)
		return
	# Hover feedback stays dormant through the open animation; the first real
	# mouse motion arms it and re-derives the hover state from the pointer.
	if visible and not _mouse_hover_armed and event is InputEventMouseMotion:
		_set_hover_armed(true)

	# While the unsaved-changes dialog is open with nothing selected yet,
	# TAB (Shift+TAB) is the explicit way in: the first (last) dialog
	# button takes focus. Without this the engine's default TAB fallback
	# would focus the first focusable control in the tree - a category
	# behind the dialog.
	if not visible or not unsaved_settings.visible:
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
		cancel_button.grab_focus()
	else:
		discard_button.grab_focus()


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return

	if not event.is_action_pressed("ui_cancel") or event.is_echo():
		return

	get_viewport().set_input_as_handled()

	var current_frame := Engine.get_process_frames()
	if _last_cancel_frame == current_frame:
		return

	_last_cancel_frame = current_frame

	if unsaved_settings.visible:
		_on_cancel_pressed()
	else:
		_on_back_pressed()


# ============================================================
# OPEN / CLOSE (used by the main menu; the pause menu keeps its
# own root-modulate fade, which composes cleanly with these)
# ============================================================

func prepare_for_open() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	_capturing.clear()
	_key_status.text = ""

	if _open_tween and _open_tween.is_valid():
		_open_tween.kill()
	if _close_tween and _close_tween.is_valid():
		_close_tween.kill()

	_reset_open_pose()
	_hide_unsaved_settings(true)
	_hide_save_error()
	apply_button.set_attention(false)
	_set_hover_armed(false)

	# A switch that was interrupted by closing the panel must not keep
	# fading: kill the crossfade and re-assert the single-visible-group
	# invariant before selecting the default category again.
	if _rows_tween and _rows_tween.is_valid():
		_rows_tween.kill()
	_select_category(CATEGORY_AUDIO)
	_enforce_single_visible_group()
	_load_settings_into_ui()


func play_open_animation() -> void:
	if _open_tween and _open_tween.is_valid():
		_open_tween.kill()

	# Pivot on the left edge: the slight scale-up reads as a subtle
	# settle-in from the left, matching the full-screen layout.
	content_root.pivot_offset = Vector2(0.0, content_root.size.y * 0.5)
	backdrop.modulate.a = 0.0
	content_root.modulate.a = 0.0
	content_root.scale = CONTENT_OPEN_SCALE

	_open_tween = create_tween().set_parallel(true)
	_open_tween.tween_property(backdrop, "modulate:a", BACKDROP_ALPHA, OPEN_TIME)\
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_open_tween.tween_property(content_root, "modulate:a", 1.0, OPEN_TIME)\
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_open_tween.tween_property(content_root, "scale", Vector2.ONE, OPEN_TIME)\
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


func play_close_animation() -> void:
	if _open_tween and _open_tween.is_valid():
		_open_tween.kill()
	if _close_tween and _close_tween.is_valid():
		_close_tween.kill()

	_close_tween = create_tween().set_parallel(true)
	_close_tween.tween_property(content_root, "modulate:a", 0.0, CLOSE_TIME)\
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	_close_tween.tween_property(content_root, "scale", CONTENT_CLOSE_SCALE, CLOSE_TIME)\
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	_close_tween.tween_property(backdrop, "modulate:a", 0.0, CLOSE_TIME)\
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)


func _reset_open_pose() -> void:
	# The backdrop is the panel's own dimmer (authored brush at
	# BACKDROP_ALPHA): it must be visible whenever the panel opens, no matter
	# what the scene file says — a hidden backdrop leaves the game world
	# fully lit behind the settings (verified live from the pause menu).
	backdrop.visible = true
	backdrop.modulate.a = BACKDROP_ALPHA
	content_root.modulate.a = 1.0
	content_root.scale = Vector2.ONE


# ============================================================
# CONTROL WIRING
# ============================================================

func _connect_controls() -> void:
	_connect_button(back_button, _on_back_pressed)
	_connect_button(apply_button, _on_apply_pressed)
	_connect_button(discard_button, _on_discard_pressed)
	_connect_button(cancel_button, _on_cancel_pressed)

	master_row.volume_committed.connect(_on_master_volume_committed)
	sfx_row.volume_committed.connect(_on_sfx_volume_committed)
	music_row.volume_committed.connect(_on_music_volume_committed)
	camera_row.choice_committed.connect(_on_camera_mode_committed)
	fullscreen_row.choice_committed.connect(_on_fullscreen_committed)

	# Categories: keyboard focus selects (the selection follows the cursor,
	# like the reference menu), pressing plays the click sound and enters
	# the rows.
	for i in categories.size():
		categories[i].focus_entered.connect(_on_category_focused.bind(i))
		categories[i].pressed.connect(_on_category_pressed.bind(i))
		if not categories[i].mouse_entered.is_connected(_play_hover_sound):
			categories[i].mouse_entered.connect(_play_hover_sound)


func _connect_button(
	button: BaseButton,
	callback: Callable
) -> void:
	if not button:
		return

	if not button.pressed.is_connected(AudioManager.play_ui_click):
		button.pressed.connect(AudioManager.play_ui_click)

	if not button.mouse_entered.is_connected(_play_hover_sound):
		button.mouse_entered.connect(_play_hover_sound)

	if not button.pressed.is_connected(callback):
		button.pressed.connect(callback)


## Hover blip for the panel's own controls. Rows (and the row parts that
## occlude them: volume bars, arrows) wire this themselves in SettingsRow;
## the shared AudioManager cooldown keeps rapid sweeps from rattling. Silent
## while the hover gate is down (see _set_hover_armed).
func _play_hover_sound() -> void:
	if not _mouse_hover_armed:
		return
	if is_instance_valid(AudioManager):
		AudioManager.play_ui_hover()


# ============================================================
# CATEGORY SELECTION (left list) + FOCUS CHAIN
# ============================================================

func _on_category_focused(index: int) -> void:
	_select_category(index)


func _on_category_pressed(index: int) -> void:
	AudioManager.play_ui_click()

	# Clicking a category only selects it — it must never focus one of its
	# rows. The full selection look belongs to keyboard navigation (TAB and
	# the arrow keys) alone; a row left looking "picked" by a mouse click is
	# a selection the player never made.
	_select_category(index)


func _select_category(index: int) -> void:
	if index == _selected_category and row_groups[index].visible:
		categories[index].set_persistent_highlight(true)
		_refresh_focus_neighbors()
		return

	_selected_category = index

	for i in categories.size():
		categories[i].set_persistent_highlight(i == index)

	if _rows_tween and _rows_tween.is_valid():
		_rows_tween.kill()

	# Hard invariant first, synchronously: every row group except the
	# selected one is hidden and reset before anything fades, so an
	# interrupted crossfade can never leave stale rows on screen. Only the
	# selected group then fades in from 0 — there is no fade-out of the
	# previous group whose completion could be skipped.
	_enforce_single_visible_group()

	# A row focused by the keyboard must never keep focus while its group is
	# hidden; drop the selection instead of moving it into the new group —
	# switching categories must not select a row by itself.
	var focus_owner: Control = get_viewport().gui_get_focus_owner()
	if focus_owner is SettingsRow and not focus_owner.is_visible_in_tree():
		focus_owner.release_focus()

	var next_group := row_groups[index]
	next_group.modulate.a = 0.0

	_rows_tween = create_tween()
	_rows_tween.tween_property(next_group, "modulate:a", 1.0, ROWS_FADE_IN_TIME)\
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_rows_tween.tween_callback(_on_rows_fade_in_finished)

	_refresh_focus_neighbors()


## Hard invariant: exactly the selected category's row group is visible;
## every other one is hidden with its modulate reset to full alpha. Called
## before each fade-in, at the end of each fade-in, in _ready() and in
## prepare_for_open(), so the state self-heals no matter how a switch was
## interrupted.
func _enforce_single_visible_group() -> void:
	for i in row_groups.size():
		var group := row_groups[i]
		group.visible = i == _selected_category
		group.modulate.a = 1.0


## End of a category crossfade: re-assert the single-visible-group invariant
## (self-healing after an interrupted switch).
func _on_rows_fade_in_finished() -> void:
	_enforce_single_visible_group()


## Arms/disarms mouse-hover feedback across the whole panel at once. On open
## it is disarmed, so a control that happens to lie under a resting cursor
## can never light up its hover look (visual or audio) through the open
## animation. The first real mouse motion arms it and re-derives the hover
## state from the actual pointer position.
func _set_hover_armed(armed: bool) -> void:
	_mouse_hover_armed = armed
	for button in _hover_controls():
		button.hover_enabled = armed
		button.refresh_hover_state()


## Every hover-sensitive control in the panel (categories, all row groups and
## the compact buttons).
func _hover_controls() -> Array[SettingsButton]:
	var controls: Array[SettingsButton] = []
	controls.append_array(categories)
	for group: Array in rows_by_category:
		for row: SettingsButton in group:
			controls.append(row)
	controls.append(back_button)
	controls.append(apply_button)
	controls.append(discard_button)
	controls.append(cancel_button)
	return controls


func _current_rows() -> Array[SettingsButton]:
	var rows: Array[SettingsButton] = []
	var group: Array = rows_by_category[_selected_category]
	for row in group:
		if row.visible and not row.disabled:
			rows.append(row)
	return rows


## Focus chain (no dead ends, wraps vertically like the old panel):
##   categories: AUDIO -> CAMERA -> DISPLAY -> (first row of selection)
##   rows: the first row's Up goes back to the selected category,
##         the last row's Down goes to BACK
##   BACK <-> APPLY, and both wrap up to the AUDIO category.
func _refresh_focus_neighbors() -> void:
	var rows := _current_rows()

	for i in rows.size():
		var row := rows[i]
		var top_target: Control = (
			categories[_selected_category] if i == 0 else rows[i - 1]
		)
		var bottom_target: Control = (
			back_button if i == rows.size() - 1 else rows[i + 1]
		)
		row.focus_neighbor_top = row.get_path_to(top_target)
		row.focus_neighbor_bottom = row.get_path_to(bottom_target)
		row.focus_next = row.get_path_to(bottom_target)
		row.focus_previous = row.get_path_to(top_target)

	for i in categories.size():
		var category := categories[i]
		var top_target: Control = (
			apply_button if i == 0 else categories[i - 1]
		)
		var bottom_target: Control
		if i == categories.size() - 1:
			bottom_target = rows[0] if not rows.is_empty() else back_button
		else:
			bottom_target = categories[i + 1]
		category.focus_neighbor_top = category.get_path_to(top_target)
		category.focus_neighbor_bottom = category.get_path_to(bottom_target)
		category.focus_neighbor_right = category.get_path_to(
			rows[0] if not rows.is_empty() else back_button
		)
		category.focus_next = category.get_path_to(bottom_target)
		category.focus_previous = category.get_path_to(top_target)

	var rows_top_target: Control = (
		rows[rows.size() - 1] if not rows.is_empty()
		else categories[_selected_category]
	)
	back_button.focus_neighbor_top = back_button.get_path_to(rows_top_target)
	apply_button.focus_neighbor_top = apply_button.get_path_to(rows_top_target)
	back_button.focus_neighbor_right = back_button.get_path_to(apply_button)
	apply_button.focus_neighbor_left = apply_button.get_path_to(back_button)
	back_button.focus_neighbor_bottom = back_button.get_path_to(categories[CATEGORY_AUDIO])
	apply_button.focus_neighbor_bottom = apply_button.get_path_to(categories[CATEGORY_AUDIO])
	back_button.focus_next = back_button.get_path_to(apply_button)
	apply_button.focus_next = apply_button.get_path_to(categories[CATEGORY_AUDIO])
	categories[CATEGORY_AUDIO].focus_previous = categories[CATEGORY_AUDIO]\
		.get_path_to(apply_button)


## The unsaved-changes dialog is modal: its two buttons only reach each
## other, so keyboard focus can never escape behind the dialog.
func _configure_dialog_focus() -> void:
	discard_button.focus_neighbor_right = discard_button.get_path_to(cancel_button)
	cancel_button.focus_neighbor_left = cancel_button.get_path_to(discard_button)
	discard_button.focus_neighbor_bottom = discard_button.get_path_to(cancel_button)
	cancel_button.focus_neighbor_top = cancel_button.get_path_to(discard_button)
	discard_button.focus_neighbor_top = discard_button.get_path_to(cancel_button)
	cancel_button.focus_neighbor_bottom = cancel_button.get_path_to(discard_button)
	discard_button.focus_next = discard_button.get_path_to(cancel_button)
	cancel_button.focus_next = cancel_button.get_path_to(discard_button)
	discard_button.focus_previous = discard_button.get_path_to(cancel_button)
	cancel_button.focus_previous = cancel_button.get_path_to(discard_button)


# ============================================================
# SETTINGS STATE <-> UI
# ============================================================

func _load_settings_into_ui() -> void:
	if not is_instance_valid(SettingsManager):
		return
	master_row.set_value_no_signal(SettingsManager.get_master_volume())
	sfx_row.set_value_no_signal(SettingsManager.get_sfx_volume())
	music_row.set_value_no_signal(SettingsManager.get_music_volume())
	camera_row.set_value_no_signal(SettingsManager.get_camera_mode())
	var settings := SettingsManager.pending_settings
	fullscreen_row.set_value_no_signal(settings.window_mode)
	_refresh_resolutions()
	for key in _video_rows:
		if key != "resolution":
			var value: Variant = settings.get(key)
			_video_rows[key].set_value_no_signal(int(value) if value is bool else value)
	_refresh_binding_labels()
	_refresh_focus_neighbors()


func _on_master_volume_committed(value: float) -> void:
	_hide_save_error()
	if not is_instance_valid(SettingsManager):
		return
	SettingsManager.set_master_volume(value)
	_update_apply_highlight()


func _on_sfx_volume_committed(value: float) -> void:
	_hide_save_error()
	if not is_instance_valid(SettingsManager):
		return
	SettingsManager.set_sfx_volume(value)
	_update_apply_highlight()


func _on_music_volume_committed(value: float) -> void:
	_hide_save_error()
	if not is_instance_valid(SettingsManager):
		return
	SettingsManager.set_music_volume(value)
	_update_apply_highlight()


func _on_fullscreen_committed(id: int) -> void:
	_hide_save_error()
	if not is_instance_valid(SettingsManager):
		return
	SettingsManager.stage_display(id, SettingsManager.pending_settings.resolution)
	_refresh_resolutions()
	_update_apply_highlight()


func _on_camera_mode_committed(id: int) -> void:
	_hide_save_error()
	if not is_instance_valid(SettingsManager):
		return

	# The option's stable id is the camera mode value — never its position
	# in the list — so reordering or relabeling the options cannot change
	# what the setting does.
	if not SettingsData.is_valid_camera_mode(id):
		push_error(
			"SettingsPanel: Unknown camera mode id: " + str(id)
		)
		return

	# set_camera_mode applies the choice to the live camera immediately (the
	# preview) while only staging it in pending_settings until APPLY.
	SettingsManager.set_camera_mode(id)
	_update_apply_highlight()


# ============================================================
# BUTTON HANDLERS
# ============================================================

func _on_back_pressed() -> void:
	if not visible:
		return

	interaction_feedback_requested.emit()

	if not is_instance_valid(SettingsManager):
		return

	_hide_save_error()  # clear any stale error before showing unsaved dialog

	if SettingsManager.has_unsaved_changes():
		_show_unsaved_settings()
		return

	_hide_unsaved_settings()
	close_requested.emit()


func _exit_tree() -> void:
	if not _previous_window.is_empty() and is_instance_valid(DisplayManager):
		DisplayManager.restore_window(_previous_window)


func _on_apply_pressed() -> void:
	if not visible:
		return

	interaction_feedback_requested.emit()

	if not is_instance_valid(SettingsManager):
		return

	var pending := SettingsManager.pending_settings
	var saved := SettingsManager.saved_settings
	if (
		DisplayServer.get_name() != "headless"
		and not DisplayManager.window_matches(pending)
		and (pending.window_mode != saved.window_mode or pending.resolution != saved.resolution)
	):
		_preview_display_changes()
		return
	_commit_settings()


func _commit_settings() -> bool:
	if not SettingsManager.save_settings():
		push_error("SettingsPanel: Settings could not be saved.")
		_show_save_error()
		return false

	_hide_save_error()
	_hide_unsaved_settings()
	apply_button.set_attention(false)
	close_requested.emit()
	return true


func _build_extra_controls() -> void:
	camera_category.text = "GAMEPLAY"
	display_category.text = "VIDEO"
	fullscreen_row.row_label = "DISPLAY MODE"
	# The existing row has already built its label by the time the panel is ready.
	fullscreen_row._label.text = fullscreen_row.row_label
	fullscreen_row.options = _choices([0, 1, 2], ["WINDOWED", "BORDERLESS", "FULLSCREEN"])
	var video := row_groups[CATEGORY_DISPLAY]
	_add_heading(video, "DISPLAY", 0)
	_add_video_row(video, "resolution", "RESOLUTION", _choices([0], ["AUTO"]))
	_add_video_row(video, "vsync", "V-SYNC", _choices([0, 1], ["OFF", "ON"]))
	_add_video_row(video, "frame_limit", "FRAME RATE LIMIT", _choices(SettingsData.FRAME_LIMITS, ["30", "60", "120", "144", "UNLIMITED"]))
	_add_heading(video, "BRIGHTNESS")
	_add_video_row(video, "brightness", "BRIGHTNESS", [])
	_add_heading(video, "VISUAL EFFECTS")
	_add_video_row(video, "vignette", "VIGNETTE", _choices([0, 1], ["OFF", "ON"]))
	_add_video_row(video, "film_grain", "FILM GRAIN", _choices([0, 1], ["OFF", "ON"]))
	_build_binding_controls()
	_display_confirm = ConfirmationDialog.new()
	_apply_confirmation_theme(_display_confirm)
	_display_confirm.title = "Confirm Display Changes"
	_display_confirm.ok_button_text = "Keep Changes"
	_display_confirm.cancel_button_text = "Revert"
	_display_confirm.confirmed.connect(_keep_display_changes)
	_display_confirm.canceled.connect(_revert_display_changes)
	add_child(_display_confirm)
	_display_timer = Timer.new()
	_display_timer.process_mode = Node.PROCESS_MODE_ALWAYS
	_display_timer.ignore_time_scale = true
	_display_timer.wait_time = 1.0
	_display_timer.timeout.connect(_update_display_countdown)
	add_child(_display_timer)


func _choices(ids: Array, labels: Array) -> Array[Dictionary]:
	var options: Array[Dictionary] = []
	for index in ids.size():
		options.append({"id": ids[index], "text": labels[index]})
	return options


func _apply_confirmation_theme(dialog: ConfirmationDialog) -> void:
	var dialog_theme := Theme.new()
	dialog_theme.default_font = display_category.get_theme_font("font")
	dialog_theme.default_font_size = 18
	dialog.theme = dialog_theme


func _add_heading(parent: Control, title: String, index := -1) -> Label:
	var label := Label.new()
	label.text = title
	label.add_theme_font_override("font", display_category.get_theme_font("font"))
	label.add_theme_font_size_override("font_size", 17)
	label.modulate = Color(0.78, 0.62, 0.60)
	parent.add_child(label)
	if index >= 0:
		parent.move_child(label, index)
	return label


func _add_video_row(parent: Control, key: String, label: String, options: Array[Dictionary]) -> void:
	var row := SettingsRow.new()
	row.name = key.capitalize().replace(" ", "") + "Row"
	row.row_label = label
	row.options = options
	if key == "brightness":
		row.mode = SettingsRow.Mode.VOLUME
		row.step = 0.01
		row.volume_committed.connect(_change_video_setting.bind(key))
	else:
		row.choice_committed.connect(_change_video_setting.bind(key))
	parent.add_child(row)
	rows_by_category[CATEGORY_DISPLAY].append(row)
	_video_rows[key] = row


func _change_video_setting(value: Variant, key: String) -> void:
	if key == "resolution":
		var size := Vector2i.ZERO if int(value) == 0 else _resolutions[int(value) - 1]
		SettingsManager.stage_display(SettingsManager.pending_settings.window_mode, size)
	else:
		SettingsManager.set_video_setting(key, value != 0 if key in ["vsync", "vignette", "film_grain"] else value)
	_update_apply_highlight()


func _refresh_resolutions() -> void:
	var settings := SettingsManager.pending_settings
	var row: SettingsRow = _video_rows["resolution"]
	_resolutions = DisplayManager.available_resolutions(settings.window_mode)
	row.disabled = settings.window_mode != SettingsData.WindowMode.WINDOWED or _resolutions.is_empty()
	if row.disabled:
		var label := "NATIVE"
		if not _resolutions.is_empty():
			label = "%d × %d" % [_resolutions[0].x, _resolutions[0].y]
		row.options = _choices([0], [label])
	else:
		row.options = _choices([0], ["CURRENT"])
		for index in _resolutions.size():
			var size := _resolutions[index]
			row.options.append({"id": index + 1, "text": "%d × %d" % [size.x, size.y]})
	row.set_value_no_signal(float(_resolutions.find(settings.resolution) + 1) if not row.disabled else 0.0)


var _display_deadline := 0


func _preview_display_changes() -> void:
	if not _previous_window.is_empty():
		return
	_previous_window = DisplayManager.window_snapshot()
	DisplayManager.apply_display_settings(SettingsManager.pending_settings)
	await get_tree().create_timer(0.25, true, false, true).timeout
	if not is_visible_in_tree():
		_revert_display_changes()
		return
	if not DisplayManager.window_matches(SettingsManager.pending_settings):
		_revert_display_changes()
		_show_save_error()
		return
	_display_deadline = Time.get_ticks_msec() + DISPLAY_CONFIRM_SECONDS * 1000
	_update_display_countdown()
	_display_timer.start()
	_display_confirm.popup_centered(Vector2i(420, 0))
	_display_confirm.get_cancel_button().grab_focus()


func _update_display_countdown() -> void:
	var seconds := ceili((_display_deadline - Time.get_ticks_msec()) / 1000.0)
	if seconds <= 0:
		_revert_display_changes()
	else:
		_display_confirm.dialog_text = "Keep these display changes?\nReverting in %d s." % seconds


func _keep_display_changes() -> void:
	_display_timer.stop()
	if _previous_window.is_empty():
		return
	if _commit_settings():
		_previous_window.clear()
	else:
		_revert_display_changes()


func _revert_display_changes() -> void:
	if _previous_window.is_empty():
		return
	_display_timer.stop()
	_display_confirm.hide()
	DisplayManager.restore_window(_previous_window)
	_previous_window.clear()
	var saved := SettingsManager.saved_settings
	SettingsManager.stage_display(saved.window_mode, saved.resolution)
	_load_settings_into_ui()
	_update_apply_highlight()


func _build_binding_controls() -> void:
	var category := SettingsButton.new()
	category.name = "KeybindsCategory"
	category.text = "KEYBINDS"
	category.alignment = HORIZONTAL_ALIGNMENT_LEFT
	category.accent_left_edge = true
	category.add_theme_font_override("font", display_category.get_theme_font("font"))
	category.add_theme_font_size_override("font_size", 21)
	for state in ["normal", "pressed", "hover", "hover_pressed", "focus", "disabled"]:
		category.add_theme_stylebox_override(state, display_category.get_theme_stylebox(state))
	display_category.get_parent().add_child(category)
	categories.append(category)
	var group := VBoxContainer.new()
	group.name = "KeybindsRows"
	group.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var scroll := ScrollContainer.new()
	scroll.follow_focus = true
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var parent := fullscreen_row.get_parent().get_parent()
	parent.add_child(group)
	parent.move_child(group, row_groups[CATEGORY_DISPLAY].get_index() + 1)
	group.add_child(scroll)
	row_groups.append(group)
	rows_by_category.append([])
	var content := VBoxContainer.new()
	content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(content)
	var restore := _add_binding_button(content, "RESTORE ALL SETTINGS DEFAULTS")
	restore.pressed.connect(_restore_factory_settings)
	_key_status = _add_heading(group, "")
	_key_status.custom_minimum_size.y = 24
	for action: String in SettingsManager.configurable_actions():
		if action == SettingsData.DEBUG_ACTIONS[0]:
			_add_heading(content, "DEBUG KEYS")
		var defaults := SettingsManager.binding_keys(action, SettingsData.create_default())
		for slot in maxi(1, defaults.size()):
			var row := _add_binding_button(content, "")
			_binding_rows.append({"action": action, "slot": slot, "button": row})
			row.pressed.connect(_begin_binding.bind(action, slot, row))
	_binding_confirm = ConfirmationDialog.new()
	_apply_confirmation_theme(_binding_confirm)
	_binding_confirm.title = "Key Already Assigned"
	_binding_confirm.ok_button_text = "Resolve Conflict"
	add_child(_binding_confirm)
	_binding_confirm.confirmed.connect(_confirm_binding_conflict)
	_binding_confirm.canceled.connect(_cancel_binding)


func _add_binding_button(parent: Control, title: String) -> SettingsButton:
	var row := SettingsButton.new()
	row.text = title
	row.alignment = HORIZONTAL_ALIGNMENT_LEFT
	row.custom_minimum_size.y = 42
	row.add_theme_font_override("font", display_category.get_theme_font("font"))
	row.add_theme_font_size_override("font_size", 19)
	parent.add_child(row)
	row.pressed.connect(AudioManager.play_ui_click)
	row.mouse_entered.connect(_play_hover_sound)
	rows_by_category[CATEGORY_KEYBINDS].append(row)
	return row


func _restore_factory_settings() -> void:
	SettingsManager.restore_defaults()
	_load_settings_into_ui()
	_key_status.text = "DEFAULTS READY TO APPLY"
	_update_apply_highlight()


func _refresh_binding_labels() -> void:
	for binding in _binding_rows:
		var keys: Array = SettingsManager.binding_keys(binding.action)
		var row: SettingsButton = binding.button
		var debug: bool = binding.action in SettingsData.DEBUG_ACTIONS
		row.visible = binding.slot < keys.size() or binding.slot == 0
		var key_name := "UNASSIGNED"
		if binding.slot < keys.size():
			key_name = SettingsManager.key_label(keys[binding.slot])
		var suffix := " (ALT)" if binding.slot > 0 else ""
		row.text = "%s%s    %s" % [BINDING_LABELS[binding.action], suffix, key_name]
		if debug and binding.slot < keys.size():
			row.text += "    [DELETE TO CLEAR]"


func _begin_binding(action: String, slot: int, row: SettingsButton) -> void:
	_capturing = {"action": action, "slot": slot, "row": row}
	_key_status.text = "PRESS A KEY   •   ESC TO CANCEL"


func _capture_binding(event: InputEventKey) -> void:
	var key := event.physical_keycode
	if key == KEY_ESCAPE or event.keycode == KEY_ESCAPE:
		_cancel_binding()
		return
	if key == KEY_DELETE and _capturing.action in SettingsData.DEBUG_ACTIONS:
		SettingsManager.clear_debug_binding(_capturing.action)
		_finish_binding()
		return
	if not SettingsData.is_bindable_key(key) or event.shift_pressed or event.ctrl_pressed or event.alt_pressed or event.meta_pressed:
		_key_status.text = "KEY RESERVED OR UNSUPPORTED   •   ESC TO CANCEL"
		return
	var other := SettingsManager.conflicting_action(_capturing.action, key)
	if other.is_empty():
		if SettingsManager.bind_key(_capturing.action, _capturing.slot, key):
			_finish_binding()
		return
	_capturing.key = key
	_binding_confirm.dialog_text = "This key is assigned to %s. Replace that binding? A required sole binding will be swapped if possible." % BINDING_LABELS[other]
	_binding_confirm.popup_centered(Vector2i(450, 0))
	_binding_confirm.get_cancel_button().grab_focus()


func _confirm_binding_conflict() -> void:
	if SettingsManager.bind_key(_capturing.action, _capturing.slot, _capturing.key, true):
		_finish_binding()
	else:
		_cancel_binding()
		_key_status.text = "REPLACEMENT WOULD LEAVE AN ACTION WITHOUT A KEY"


func _finish_binding() -> void:
	_cancel_binding()
	_refresh_binding_labels()
	_refresh_focus_neighbors()
	_update_apply_highlight()


func _cancel_binding() -> void:
	if _capturing.has("row") and is_instance_valid(_capturing.row):
		_capturing.row.grab_focus()
	_capturing.clear()
	_key_status.text = ""


func _on_discard_pressed() -> void:
	if not visible:
		return

	interaction_feedback_requested.emit()

	if not is_instance_valid(SettingsManager):
		return

	SettingsManager.discard_changes()
	_load_settings_into_ui()
	_hide_save_error()
	_hide_unsaved_settings()
	apply_button.set_attention(false)
	close_requested.emit()


func _on_cancel_pressed() -> void:
	if not visible:
		return

	interaction_feedback_requested.emit()
	_hide_unsaved_settings()

	if back_button and back_button.is_visible_in_tree():
		back_button.grab_focus()


# ============================================================
# APPLY HIGHLIGHT (draws attention when there are unsaved changes)
# ============================================================

func _update_apply_highlight() -> void:
	if not is_instance_valid(SettingsManager):
		return
	apply_button.set_attention(SettingsManager.has_unsaved_changes())


# ============================================================
# UNSAVED CHANGES DIALOG
# ============================================================

func _show_unsaved_settings() -> void:
	# Clear any stale save error before showing the dialog
	_hide_save_error()

	if _dialog_tween and _dialog_tween.is_valid():
		_dialog_tween.kill()

	unsaved_settings.visible = true
	unsaved_settings.mouse_filter = Control.MOUSE_FILTER_STOP

	unsaved_box.pivot_offset = unsaved_box.size / 2.0
	unsaved_box.modulate.a = 0.0
	unsaved_box.scale = Vector2(0.92, 0.92)

	_dialog_tween = create_tween().set_parallel(true)
	_dialog_tween.tween_property(unsaved_box, "modulate:a", 1.0, DIALOG_TIME)\
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_dialog_tween.tween_property(unsaved_box, "scale", Vector2.ONE, DIALOG_TIME)\
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	# Deliberately NO default focus on either button: the dialog opens with
	# nothing selected so the player picks a target themselves - hover a
	# button, or TAB into the DISCARD <-> CANCEL chain (it wraps, so
	# keyboard focus can never escape behind the dialog). ESC still cancels.
	var focus_owner := get_viewport().gui_get_focus_owner()
	if focus_owner and is_ancestor_of(focus_owner):
		focus_owner.release_focus()


func _hide_unsaved_settings(instant := false) -> void:
	if _dialog_tween and _dialog_tween.is_valid():
		_dialog_tween.kill()

	unsaved_settings.mouse_filter = Control.MOUSE_FILTER_IGNORE

	if instant or not unsaved_settings.visible:
		unsaved_settings.visible = false
		unsaved_box.modulate.a = 1.0
		unsaved_box.scale = Vector2.ONE
	else:
		_dialog_tween = create_tween()
		_dialog_tween.tween_property(unsaved_box, "modulate:a", 0.0, 0.12)\
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
		_dialog_tween.tween_callback(func():
			unsaved_settings.visible = false
			unsaved_box.modulate.a = 1.0
			unsaved_box.scale = Vector2.ONE
		)


# ============================================================
# SAVE ERROR
# ============================================================

func _show_save_error() -> void:
	save_error_label.text = SAVE_ERROR_MESSAGE
	save_error_label.modulate.a = 0.0
	save_error_label.visible = true

	if _error_tween and _error_tween.is_valid():
		_error_tween.kill()

	_error_tween = create_tween()
	_error_tween.tween_property(save_error_label, "modulate:a", 1.0, SAVE_ERROR_FADE_TIME)

	if apply_button and apply_button.is_visible_in_tree():
		apply_button.grab_focus()


func _hide_save_error() -> void:
	save_error_label.visible = false
