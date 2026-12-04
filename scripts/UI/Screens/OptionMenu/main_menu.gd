# res://scripts/UI/Screens/OptionMenu/main_menu.gd
extends Control

const SECRET_NAME := "Alex Brumby"

## Gameplay is entered through the persistent session host, not the
## environment: GameRoot loads the active environment and owns the reveal
## (readiness handshake — it calls TransitionScreen.fade_to_normal() once the
## environment, player and camera are ready). An ordinary NEW GAME plays the
## opening introduction first. Load/Continue only enters the session after a
## gameplay location has been saved; an interrupted opening resumes the intro.
const GAME_ROOT_SCENE_PATH := "res://scenes/game/game_root.tscn"
const INTRODUCTION_SCENE_PATH := "res://scenes/Cutscenes/Introduction/introduction.tscn"

# --- Intro tuning (short restrained fades, timed like the SettingsPanel
# --- open animation so the two screens read as one UI) ---
const INTRO_BG_FADE := 0.3
const INTRO_FADE_TIME := 0.24
const INTRO_TITLE_DELAY := 0.12
const INTRO_BUTTON_DELAY := 0.2
const INTRO_BUTTON_STAGGER := 0.05
const INTRO_LABEL_DELAY := 0.3
const MUSIC_FADE_IN_TIME := 2.0

# --- Panel transition tuning ---
const MENU_OUT_TIME := 0.2
const MENU_IN_TIME := 0.26
const NAME_ENTRY_OUT_TIME := 0.18
const SETTINGS_CLOSE_TIME := 0.2
const SETTINGS_FOCUS_DELAY := 0.32

# CanvasItem, not TextureRect: the art is meant to become an animated
# background or a video later, and this script only ever fades it in.
@onready var background_art: CanvasItem = $BackgroundArt
@onready var main_buttons: VBoxContainer = $MainButtons
@onready var title_label: Label = $MainButtons/TitleLabel
@onready var settings_panel: SettingsPanel = $SettingsPanel
@onready var name_entry: Control = $NameEntry

@onready var play_button: BaseButton = $MainButtons/Play
@onready var options_button: BaseButton = $MainButtons/Options
@onready var quit_button: BaseButton = $MainButtons/Quit
@onready var load_button: BaseButton = $MainButtons/Load

@onready var version_label: Label = $VersionLabel
@onready var copyright_label: Label = $CopyrightLabel

@onready var background_music: AudioStreamPlayer = $Background

var transition_in_progress: bool = false
var starting_game: bool = false
var quit_in_progress: bool = false
var name_entry_active: bool = false
var _intro_playing: bool = false

## Invisible end-of-cycle focus slot (see _update_focus_neighbors).
var _focus_gap: Control = null

# Music volume in dB, set from saved settings
var _music_volume_db: float = 0.0

var _intro_tween: Tween
var _menu_tween: Tween


func _ready() -> void:
	main_buttons.visible = true
	main_buttons.mouse_filter = Control.MOUSE_FILTER_STOP

	settings_panel.visible = false
	settings_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE

	name_entry.visible = false
	name_entry.mouse_filter = Control.MOUSE_FILTER_IGNORE

	# The selection gap: an invisible, zero-size focusable slot at the end of
	# the TAB cycle (added to the menu root, NOT the button column, so it can
	# never affect the column's layout). One TAB past QUIT focuses it - the
	# selection clears - and the next TAB wraps back to PLAY.
	_focus_gap = Control.new()
	_focus_gap.name = "FocusGap"
	_focus_gap.focus_mode = Control.FOCUS_ALL
	_focus_gap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_focus_gap)

	_connect_main_button(play_button, _on_play_pressed)
	_connect_main_button(options_button, _on_options_pressed)
	_connect_main_button(quit_button, _on_quit_pressed)
	_connect_main_button(load_button, _on_load_pressed)

	if not settings_panel.close_requested.is_connected(
		_on_settings_close_requested
	):
		settings_panel.close_requested.connect(
			_on_settings_close_requested
		)

	if not name_entry.name_confirmed.is_connected(_on_name_confirmed):
		name_entry.name_confirmed.connect(_on_name_confirmed)

	if not name_entry.reset_cancelled.is_connected(_on_reset_cancelled):
		name_entry.reset_cancelled.connect(_on_reset_cancelled)

	if not name_entry.reset_applied.is_connected(_on_reset_applied):
		name_entry.reset_applied.connect(_on_reset_applied)

	# Connect to GameState signals for save/load feedback
	if GameState.has_signal("save_failed"):
		GameState.save_failed.connect(_on_save_failed)
	if GameState.has_signal("loaded_from_backup"):
		GameState.loaded_from_backup.connect(_on_loaded_from_backup)

	_update_load_visibility()

	_apply_saved_audio_settings()

	_start_background_music()
	_play_intro()


# ============================================================
# INTRO SEQUENCE
# ============================================================

func _play_intro() -> void:
	_intro_playing = true
	_set_menu_buttons_enabled(false)

	if _intro_tween and _intro_tween.is_valid():
		_intro_tween.kill()

	# The screen fades up in two quick waves: the background first, then
	# the title, the column and the small print.
	background_art.modulate.a = 0.0
	title_label.modulate.a = 0.0
	version_label.modulate.a = 0.0
	copyright_label.modulate.a = 0.0

	var buttons := _get_visible_menu_buttons()
	for button: BaseButton in buttons:
		button.modulate.a = 0.0

	_intro_tween = create_tween().set_parallel(true)

	_intro_tween.tween_property(
		background_art, "modulate:a", 1.0, INTRO_BG_FADE
	).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)

	_intro_tween.tween_property(
		title_label, "modulate:a", 1.0, INTRO_FADE_TIME
	).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)\
		.set_delay(INTRO_TITLE_DELAY)

	for i in buttons.size():
		_intro_tween.tween_property(
			buttons[i], "modulate:a", 1.0, INTRO_FADE_TIME
		).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)\
			.set_delay(INTRO_BUTTON_DELAY + i * INTRO_BUTTON_STAGGER)

	for label: Label in [version_label, copyright_label]:
		_intro_tween.tween_property(
			label, "modulate:a", 1.0, INTRO_FADE_TIME
		).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)\
			.set_delay(INTRO_LABEL_DELAY)

	# Input stays locked until every fade has landed; only then does the
	# column enable itself. No button is auto-selected - a fresh TAB enters
	# the column at PLAY.
	_intro_tween.chain().tween_callback(func():
		_intro_playing = false
		_set_menu_buttons_enabled(true)
		_clear_focus_selection()
	)


# ============================================================
# MAIN BUTTON HANDLERS
# ============================================================

func _on_play_pressed() -> void:
	if (
		starting_game
		or transition_in_progress
		or name_entry_active
		or quit_in_progress
	):
		return

	_show_name_entry()


func _on_load_pressed() -> void:
	if (
		starting_game
		or transition_in_progress
		or name_entry_active
		or quit_in_progress
	):
		return

	# Reload game state from disk before starting
	if GameState.has_method("load_game"):
		GameState.load_game()

	_start_game(should_resume_opening_introduction())


func _on_quit_pressed() -> void:
	if (
		transition_in_progress
		or starting_game
		or quit_in_progress
	):
		return

	quit_in_progress = true
	quit_button.disabled = true
	_set_menu_buttons_enabled(false)

	# A blocked save (newer-version save being preserved, or unreadable save
	# files under protection) must never soft-lock this button (SAV-1). The
	# graceful-exit choreography below is skipped: GameState's guarded quit
	# explains the situation and offers quit-without-saving or cancel
	# instead of forcing an impossible save.
	if GameState.is_saving_blocked():
		GameState.request_quit()
		quit_in_progress = false
		quit_button.disabled = false
		_set_menu_buttons_enabled(true)
		return

	# Ensure dirty state is saved before quitting. save_game() is synchronous;
	# if its existing result reports a failure, keep the app open for a retry.
	# The persistence-feedback banner explains why saving failed, and the
	# window close request remains available with its exit-without-saving
	# choice, so the player is never trapped.
	if not GameState.save_if_dirty():
		quit_in_progress = false
		quit_button.disabled = false
		_set_menu_buttons_enabled(true)
		return

	# Graceful exit: ease the music down, take the screen to black,
	# then quit — instead of a hard cut.
	if background_music and background_music.playing:
		var music_tween := create_tween()
		music_tween.tween_property(
			background_music, "volume_db", -60.0, 0.6
		).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)

	if TransitionScreen and TransitionScreen.animation_player:
		TransitionScreen.fade_to_black()
		await get_tree().create_timer(0.8).timeout
	else:
		await get_tree().create_timer(0.3).timeout

	get_tree().quit()


func _on_options_pressed() -> void:
	_open_settings()


# ============================================================
# SETTINGS OPEN / CLOSE (fade hand-off)
# ============================================================

func _open_settings() -> void:
	if (
		transition_in_progress
		or starting_game
		or name_entry_active
		or _intro_playing
		or quit_in_progress
	):
		return

	transition_in_progress = true
	_set_menu_buttons_enabled(false)

	settings_panel.prepare_for_open()
	_fade_menu_buttons(0.0, MENU_OUT_TIME)

	await get_tree().create_timer(MENU_OUT_TIME + 0.08).timeout

	if starting_game or quit_in_progress:
		transition_in_progress = false
		return

	main_buttons.visible = false
	settings_panel.visible = true
	settings_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	settings_panel.play_open_animation()

	await get_tree().create_timer(SETTINGS_FOCUS_DELAY).timeout

	# No default selection: the panel opens with everything unselected.
	transition_in_progress = false
	_set_menu_buttons_enabled(true)


func _on_settings_close_requested() -> void:
	_close_settings()


func _close_settings() -> void:
	if transition_in_progress or starting_game:
		return

	transition_in_progress = true

	settings_panel.play_close_animation()
	await get_tree().create_timer(SETTINGS_CLOSE_TIME).timeout

	settings_panel.visible = false
	settings_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE

	main_buttons.visible = true
	main_buttons.mouse_filter = Control.MOUSE_FILTER_STOP
	main_buttons.modulate.a = 0.0
	_fade_menu_buttons(1.0, MENU_IN_TIME)

	await get_tree().create_timer(MENU_IN_TIME + 0.08).timeout

	transition_in_progress = false
	_clear_focus_selection()


## Fades the whole column as one block. Its container owns every child
## position, so no child may ever be tweened directly — that is what used
## to let the column drift after repeated Settings round trips.
func _fade_menu_buttons(target_alpha: float, duration: float) -> void:
	if _menu_tween and _menu_tween.is_valid():
		_menu_tween.kill()

	var fading_in := target_alpha > main_buttons.modulate.a

	_menu_tween = create_tween()
	_menu_tween.tween_property(
		main_buttons, "modulate:a", target_alpha, duration
	).set_trans(Tween.TRANS_SINE).set_ease(
		Tween.EASE_OUT if fading_in else Tween.EASE_IN
	)


# ============================================================
# NAME ENTRY FLOW
# ============================================================

func _show_name_entry() -> void:
	name_entry_active = true
	_set_menu_buttons_enabled(false)

	# Quick, quiet hand-off: the menu steps aside first.
	if main_buttons.visible:
		_fade_menu_buttons(0.0, NAME_ENTRY_OUT_TIME)
		await get_tree().create_timer(NAME_ENTRY_OUT_TIME).timeout

	main_buttons.visible = false
	main_buttons.modulate.a = 1.0
	main_buttons.mouse_filter = Control.MOUSE_FILTER_IGNORE

	name_entry.visible = true
	name_entry.mouse_filter = Control.MOUSE_FILTER_STOP

	if name_entry.has_method("start_entry_flow"):
		name_entry.start_entry_flow()
	elif name_entry.has_method("grab_name_focus"):
		name_entry.grab_name_focus()
	else:
		var input_control: Control = (
			name_entry.get_node_or_null("PanelBox/NameInput") as Control
		)

		if input_control:
			input_control.grab_focus()


func _on_name_confirmed(player_name: String) -> void:
	if not name_entry_active:
		return

	var trimmed: String = player_name.strip_edges()

	if trimmed.is_empty():
		return

	GameState.player_name = trimmed

	# Secret route trigger
	if trimmed == SECRET_NAME:
		GameState.is_secret_route = true

	name_entry_active = false
	name_entry.mouse_filter = Control.MOUSE_FILTER_IGNORE
	name_entry.visible = false

	_start_game(should_play_introduction(trimmed))


func _on_reset_cancelled() -> void:
	if not name_entry_active:
		return

	name_entry.visible = false
	name_entry.mouse_filter = Control.MOUSE_FILTER_IGNORE

	name_entry_active = false
	_set_menu_buttons_enabled(true)

	# Will remain visible since reset was cancelled.
	_update_load_visibility()
	_return_to_main_buttons()
	_clear_focus_selection()


func _on_reset_applied() -> void:
	if not name_entry_active:
		return

	name_entry.visible = false
	name_entry.mouse_filter = Control.MOUSE_FILTER_IGNORE

	name_entry_active = false
	_set_menu_buttons_enabled(true)

	# GameState.reset_progress() was called by NameEntry.gd — update the
	# column (Load disappears) while the menu is still hidden, then bring
	# it back.
	_update_load_visibility()
	_return_to_main_buttons()
	_clear_focus_selection()


func _return_to_main_buttons() -> void:
	main_buttons.visible = true
	main_buttons.mouse_filter = Control.MOUSE_FILTER_STOP
	main_buttons.modulate.a = 0.0
	_fade_menu_buttons(1.0, MENU_IN_TIME)


## Whether a new game with this (already normalized) name plays the opening
## introduction. The exact, case-sensitive name "Alex Brumby" bypasses it —
## no partial matching and no case folding; every other valid name plays it.
## The stored name was normalized by NameEntry before this point, and this
## comparison mirrors the secret-route trigger above without changing it.
func should_play_introduction(player_name: String) -> bool:
	return player_name != SECRET_NAME


## A name is saved before the opening presentation begins, so it cannot prove
## that the introduction finished. A saved gameplay location is first created
## only after the introduction hands off to GameRoot; until then Load/Continue
## must return to the opening instead of letting a quit/crash skip it.
func should_resume_opening_introduction() -> bool:
	return (
		not GameState.has_saved_player_position()
		and should_play_introduction(GameState.player_name)
	)


# ============================================================
# GAME START
# ============================================================

func _start_game(play_introduction: bool = false) -> void:
	if starting_game or transition_in_progress:
		return

	starting_game = true
	_set_menu_buttons_enabled(false)

	# Guard against missing TransitionScreen
	if not TransitionScreen or not TransitionScreen.animation_player:
		push_error("MainMenu: TransitionScreen or animation_player missing.")
		_restore_main_menu_after_failed_start()
		return

	# Fade the menu away under the transition for a cleaner exit.
	var menu_fade := create_tween()
	menu_fade.tween_property(main_buttons, "modulate:a", 0.0, 0.5)\
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	menu_fade.parallel().tween_property(version_label, "modulate:a", 0.0, 0.5)
	menu_fade.parallel().tween_property(copyright_label, "modulate:a", 0.0, 0.5)

	var music_tween: Tween = null

	if background_music and background_music.playing:
		music_tween = create_tween()

		music_tween.tween_property(
			background_music,
			"volume_db",
			-80.0,
			1.5
		).set_ease(
			Tween.EASE_OUT
		).set_trans(
			Tween.TRANS_SINE
		)

	if music_tween:
		await music_tween.finished

	if background_music:
		if background_music.playing:
			background_music.stop()

		background_music.volume_db = _music_volume_db

	TransitionScreen.fade_to_black()

	await TransitionScreen.on_transition_finished

	var target_scene_path: String = GAME_ROOT_SCENE_PATH
	if play_introduction:
		target_scene_path = INTRODUCTION_SCENE_PATH

	var error: Error = get_tree().change_scene_to_file(target_scene_path)

	if error != OK:
		push_error("MainMenu: Failed to load scene: " + target_scene_path)

		TransitionScreen.fade_to_normal()

		_restore_main_menu_after_failed_start()
	# Success: the screen stays black until GameRoot has loaded the
	# environment and initialized the player/camera; GameRoot owns the
	# fade_to_normal() reveal (see game_root.gd _reveal_when_ready()).


func _restore_main_menu_after_failed_start() -> void:
	# Hide name_entry if visible
	name_entry.visible = false
	name_entry.mouse_filter = Control.MOUSE_FILTER_IGNORE
	name_entry_active = false

	# Show main_buttons
	main_buttons.visible = true
	main_buttons.modulate.a = 1.0
	main_buttons.mouse_filter = Control.MOUSE_FILTER_STOP
	version_label.modulate.a = 1.0
	copyright_label.modulate.a = 1.0

	# Re-apply audio settings and start music
	_apply_saved_audio_settings()
	_start_background_music()

	# Reset state and re-enable buttons
	starting_game = false
	_set_menu_buttons_enabled(true)

	# Update load visibility based on current progress
	_update_load_visibility()

	_clear_focus_selection()


# ============================================================
# AUDIO
# ============================================================

func _apply_saved_audio_settings() -> void:
	if not is_instance_valid(SettingsManager):
		return

	if not is_instance_valid(AudioManager):
		return

	var master_volume: float = SettingsManager.get_master_volume()

	var sfx_volume: float = SettingsManager.get_sfx_volume()

	AudioManager.update_master_volume(master_volume)

	AudioManager.update_sfx_volume(sfx_volume)

	# Menu music plays on the Music bus (see main_menu.tscn Background),
	# so the master bus volume above controls it together with every other
	# sound. There is no separate music-volume setting yet — when one is
	# added, set AudioManager's Music bus here and in _start_background_music().


func _start_background_music() -> void:
	if not background_music or not background_music.stream:
		return

	if not background_music.playing:
		# Fade the music up with the intro instead of slamming in.
		background_music.volume_db = -32.0
		background_music.play()

		var music_tween := create_tween()
		music_tween.tween_property(
			background_music, "volume_db", _music_volume_db, MUSIC_FADE_IN_TIME
		).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	else:
		background_music.volume_db = _music_volume_db


# ============================================================
# LOAD BUTTON VISIBILITY
# ============================================================
# Load only appears when there is progress to continue. The column is a
# VBoxContainer, so hiding the button reflows everything around it by
# itself — there is nothing left to reposition.

func _update_load_visibility() -> void:
	load_button.visible = _has_saved_progress()
	_update_focus_neighbors()


func _has_saved_progress() -> bool:
	return GameState.has_progress()


# ============================================================
# FOCUS / NAVIGATION
# ============================================================

## Up/Down wrap through the visible items, and Load is skipped while it is
## hidden — the same wrap the pause menu wires for its three items.
func _update_focus_neighbors() -> void:
	load_button.focus_mode = (
		Control.FOCUS_ALL if load_button.visible else Control.FOCUS_NONE
	)

	# The cycle runs through the visible items, then the invisible selection
	# gap: one TAB past QUIT clears the selection, the next wraps to PLAY.
	var chain: Array[Control] = []
	for button: BaseButton in _get_visible_menu_buttons():
		chain.append(button)
	if _focus_gap != null:
		chain.append(_focus_gap)

	var count := chain.size()

	for i in count:
		var item: Control = chain[i]
		var above: Control = chain[(i - 1 + count) % count]
		var below: Control = chain[(i + 1) % count]
		item.focus_neighbor_top = item.get_path_to(above)
		item.focus_neighbor_bottom = item.get_path_to(below)
		item.focus_next = item.focus_neighbor_bottom
		item.focus_previous = item.focus_neighbor_top


## Drops any leftover selection. Nothing is ever auto-focused on open or on
## return from a submenu: the player picks a button themselves (mouse hover
## or click, or TAB - see _input for the from-nothing entry).
func _clear_focus_selection() -> void:
	var focus_owner := get_viewport().gui_get_focus_owner()
	if focus_owner != null and is_ancestor_of(focus_owner):
		focus_owner.release_focus()


## TAB with nothing selected enters the column explicitly: forward lands on
## PLAY, backward on the selection gap (mirroring the wrap). Without this
## the engine's from-null TAB search can land on controls behind the menu.
func _input(event: InputEvent) -> void:
	if (
		not main_buttons.visible
		or _intro_playing
		or transition_in_progress
		or starting_game
		or quit_in_progress
		or name_entry_active
	):
		return
	if not event.is_action_pressed("ui_focus_next") and not event.is_action_pressed("ui_focus_prev"):
		return
	if get_viewport().gui_get_focus_owner() != null:
		return

	var backwards := false
	if event is InputEventKey:
		if (event as InputEventKey).is_echo():
			return
		backwards = (event as InputEventKey).shift_pressed

	get_viewport().set_input_as_handled()
	if backwards:
		if _focus_gap != null:
			_focus_gap.grab_focus()
	else:
		play_button.grab_focus()


# ============================================================
# HELPERS
# ============================================================

func _connect_main_button(button: BaseButton, callback: Callable) -> void:
	if not button:
		return

	if is_instance_valid(AudioManager):
		if not button.pressed.is_connected(AudioManager.play_ui_click):
			button.pressed.connect(AudioManager.play_ui_click)

		if not button.mouse_entered.is_connected(_play_hover_sound):
			button.mouse_entered.connect(_play_hover_sound)

		if not button.focus_entered.is_connected(_play_hover_sound):
			button.focus_entered.connect(_play_hover_sound)

	if not button.pressed.is_connected(callback):
		button.pressed.connect(callback)


## Hover/focus feedback tone. Suppressed while the menu is animating or
## leaving, so the outro never chirps.
func _play_hover_sound() -> void:
	if (
		_intro_playing
		or starting_game
		or transition_in_progress
		or quit_in_progress
	):
		return

	if is_instance_valid(AudioManager):
		AudioManager.play_ui_hover()


func _get_visible_menu_buttons() -> Array[BaseButton]:
	var buttons: Array[BaseButton] = []
	for button: BaseButton in [
		play_button,
		load_button,
		options_button,
		quit_button
	]:
		if button != null and button.visible:
			buttons.append(button)
	return buttons


func _set_menu_buttons_enabled(enabled: bool) -> void:
	play_button.disabled = not enabled
	load_button.disabled = not enabled
	options_button.disabled = not enabled
	quit_button.disabled = not enabled

	main_buttons.mouse_filter = (
		Control.MOUSE_FILTER_STOP
		if enabled
		else Control.MOUSE_FILTER_IGNORE
	)

	settings_panel.mouse_filter = (
		Control.MOUSE_FILTER_STOP
		if enabled
		else Control.MOUSE_FILTER_IGNORE
	)


# --- GameState signal handlers for user feedback ---
func _on_save_failed(reason: String) -> void:
	# In a full UI, this could show a toast or notification.
	# For now, just log it.
	push_error("MainMenu: Save failed - " + reason)


func _on_loaded_from_backup() -> void:
	# Player progress was recovered from backup; inform them.
	push_warning("MainMenu: Progress loaded from backup.")
