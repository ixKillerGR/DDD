extends CanvasLayer


# ============================================================
# SCENE PATHS
# ============================================================

const MAIN_MENU_SCENE_PATH := "res://scenes/ui/Screens/MainMenu/main_menu.tscn"


# ============================================================
# PAUSE BLOCKING
# ============================================================
# Any UI/system that puts itself in this group is telling the
# pause menu: "The player is currently inside an interaction/
# dialogue that must not be interrupted by the pause menu."
# ============================================================

const PAUSE_BLOCKING_GROUP: StringName = &"pause_blocker"


# ============================================================
# OBJECTIVE UI LAYOUT SWAP
# ============================================================
# The ObjectiveUI CanvasLayer registers itself in this group.
# While the game is paused it swaps its top-center HUD for a
# pause-menu "CURRENT OBJECTIVE" card, and swaps back on resume.
# ============================================================

const OBJECTIVE_UI_GROUP: StringName = &"objective_ui"


# ============================================================
# ANIMATION CONFIG
# ============================================================
# Design notes:
#   - NO awaits on tweens anywhere. A killed Tween never emits
#     `finished`, and `await tween.finished` would hang the
#     coroutine forever — that's how spamming inputs used to
#     wedge the menu. Everything here is driven by the
#     `finished` SIGNAL + callbacks instead.
#   - Every animation tweens FROM the current value TO the
#     target. Nothing is ever snapped back to a "start pose"
#     mid-flight, so reversing an animation mid-way just plays
#     back from wherever it currently is.
#   - The PAUSED title and the three items live in one
#     container-managed, screen-centered block, so nothing
#     here ever tweens a child's position — a container
#     would override it. Positional motion is gone entirely:
#     only modulate (and one tiny scale settle on the whole
#     content wrapper) is animated.
# ============================================================

# Minimum time between Escape-triggered pause/resume toggles.
const ESC_COOLDOWN_MSEC := 300

# Open/close animation (dim fade + staggered item fade).
const BG_FADE_DURATION := 0.3
const TITLE_FADE_DELAY := 0.04
const BUTTON_FADE_BASE_DELAY := 0.08
const BUTTON_STAGGER := 0.07
const BUTTON_OPEN_DURATION := 0.3
const BUTTON_CLOSE_DURATION := 0.16

# Tiny settle of the whole content wrapper, matching
# SettingsPanel's play_open_animation (0.985 -> 1.0).
const CONTENT_OPEN_SCALE := Vector2(0.985, 0.985)
const CONTENT_CLOSE_SCALE := Vector2(0.99, 0.99)
const CONTENT_OPEN_SETTLE_TIME := 0.3
const CONTENT_CLOSE_SETTLE_TIME := 0.2

# Settings transitions.
const SETTINGS_FADE := 0.18

# Exit fade.
const EXIT_FADE_DURATION := 0.2


# ============================================================
# NODES
# ============================================================

@onready var pause_menu_ui: Control = $PauseMenuUI
@onready var background_dim: ColorRect = $BackgroundDim

@onready var content_root: Control = $PauseMenuUI/ContentRoot
@onready var title_label: Label = $PauseMenuUI/ContentRoot/Layout/TitleLabel

@onready var resume_button: PauseMenuButton = \
	$PauseMenuUI/ContentRoot/Layout/ListRow/List/ResumeButton
@onready var options_button: PauseMenuButton = \
	$PauseMenuUI/ContentRoot/Layout/ListRow/List/OptionsButton
@onready var exit_button: PauseMenuButton = \
	$PauseMenuUI/ContentRoot/Layout/ListRow/List/ExitButton

@onready var settings_panel: SettingsPanel = $PauseMenuUI/SettingsPanel


# ============================================================
# STATE
# ============================================================

var is_paused: bool = false
var can_pause: bool = true
var changing_scene: bool = false

# What the menu is animating TOWARDS. This is the single source of truth
# for toggling — it flips instantly, while is_paused/tree.paused only
# settle when the close animation completes. That's what makes spamming
# Escape safe: a second toggle mid-animation just reverses direction.
var _menu_target_open: bool = false
var _menu_animating: bool = false

var _settings_open: bool = false
var _settings_animating: bool = false

var _last_toggle_msec: int = -1000000

var _buttons: Array[PauseMenuButton] = []

var _menu_tween: Tween = null
var _settings_tween: Tween = null


# ============================================================
# READY
# ============================================================

func _ready() -> void:
	# The environment scene instantiates this CanvasLayer with
	# visible = false — explicitly make it visible so pausing never
	# looks like a freeze.
	visible = true

	# Must keep processing while the game tree is paused.
	process_mode = Node.PROCESS_MODE_ALWAYS

	_buttons = [resume_button, options_button, exit_button]
	_wire_focus_chain()

	# Snap every element to the "closed" pose once; from now on all
	# animation is from-current -> target, never snapped again.
	_snap_closed_pose()
	pause_menu_ui.visible = false

	settings_panel.visible = false
	settings_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	settings_panel.modulate.a = 0.0

	_connect_pause_button(resume_button, _on_resume_button_pressed)
	_connect_pause_button(options_button, _on_options_button_pressed)
	_connect_pause_button(exit_button, _on_exit_button_pressed)

	if not settings_panel.close_requested.is_connected(_on_settings_close_requested):
		settings_panel.close_requested.connect(_on_settings_close_requested)

	get_tree().paused = false


## Vertical wrap-around navigation between the three items, mirroring the
## Settings category list (Up/Down and the focus next/previous chain).
func _wire_focus_chain() -> void:
	resume_button.focus_neighbor_top = resume_button.get_path_to(exit_button)
	resume_button.focus_neighbor_bottom = resume_button.get_path_to(options_button)
	options_button.focus_neighbor_top = options_button.get_path_to(resume_button)
	options_button.focus_neighbor_bottom = options_button.get_path_to(exit_button)
	exit_button.focus_neighbor_top = exit_button.get_path_to(options_button)
	exit_button.focus_neighbor_bottom = exit_button.get_path_to(resume_button)

	resume_button.focus_next = resume_button.get_path_to(options_button)
	options_button.focus_next = options_button.get_path_to(exit_button)
	exit_button.focus_next = exit_button.get_path_to(resume_button)
	resume_button.focus_previous = resume_button.get_path_to(exit_button)
	options_button.focus_previous = options_button.get_path_to(resume_button)
	exit_button.focus_previous = exit_button.get_path_to(options_button)


# ============================================================
# ESC / PAUSE INPUT
# ============================================================

func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed("ui_cancel"):
		return

	# Never allow Escape to affect the game while another blocking
	# state is active.
	if _is_pause_blocked():
		get_viewport().set_input_as_handled()
		return

	if not can_pause:
		return

	if changing_scene:
		return

	# Settings screen owns its own navigation (visible OR transitioning) —
	# don't consume the event, let SettingsPanel handle it.
	if settings_panel.visible or _settings_animating:
		return

	# Cooldown: rapid Escape spam just reverses direction at most every
	# ESC_COOLDOWN_MSEC. Reversals are smooth (from-current tweens), so
	# this is purely to stop machine-gun flip-flopping.
	if Time.get_ticks_msec() - _last_toggle_msec < ESC_COOLDOWN_MSEC:
		get_viewport().set_input_as_handled()
		return

	get_viewport().set_input_as_handled()

	if _menu_target_open:
		resume_game()
	else:
		pause_game()


# ============================================================
# PAUSE BLOCKING
# ============================================================

func _is_pause_blocked() -> bool:
	return get_tree().get_first_node_in_group(PAUSE_BLOCKING_GROUP) != null


# ============================================================
# PAUSE GAME
# ============================================================

func pause_game() -> void:
	if _menu_target_open:
		return
	if not can_pause or changing_scene:
		return
	if _is_pause_blocked():
		return

	_menu_target_open = true
	_last_toggle_msec = Time.get_ticks_msec()

	is_paused = true
	get_tree().paused = true

	# Swap the objective HUD for its pause-menu layout. The objective UI
	# also runs PROCESS_MODE_ALWAYS, so its card fades in while paused.
	_notify_objective_ui(true)

	# Freeze-proof the world "press [key]" prompt: it is a world-space
	# node, so a prompt that was clamped to a screen edge would sit on
	# top of the menu for the whole pause.
	_set_world_prompts_hidden(true)

	_animate_menu(true)


# ============================================================
# RESUME GAME
# ============================================================

func resume_game() -> void:
	if not _menu_target_open:
		return
	if not is_paused:
		return

	_menu_target_open = true  # (no-op, kept for clarity)
	_menu_target_open = false
	_last_toggle_msec = Time.get_ticks_msec()

	# Close settings instantly if somehow still open.
	if _settings_open or _settings_animating:
		_close_settings_instant()

	# Give the objective back to the normal HUD layout while the menu
	# animates out. Unpausing happens when the animation completes.
	_notify_objective_ui(false, true)

	_animate_menu(false)


# ============================================================
# MENU ANIMATION (open / close, fully interruptible)
# ============================================================

func _animate_menu(open: bool) -> void:
	if _menu_tween and _menu_tween.is_valid():
		_menu_tween.kill()

	_menu_animating = true
	pause_menu_ui.visible = true
	pause_menu_ui.modulate.a = 1.0

	# The tiny scale settle pivots on the container's center: the content
	# is centered on screen now, so it settles around its own middle.
	content_root.pivot_offset = content_root.size * 0.5

	var tw := create_tween().set_parallel(true)
	_menu_tween = tw

	# --- Dim: one flat 70% black layer, nothing else ---
	tw.tween_property(background_dim, "modulate:a", 1.0 if open else 0.0, BG_FADE_DURATION)\
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT if open else Tween.EASE_IN)

	# --- Content settle (modulate only; position is container-owned) ---
	tw.tween_property(
		content_root, "scale",
		Vector2.ONE if open else CONTENT_CLOSE_SCALE,
		CONTENT_OPEN_SETTLE_TIME if open else CONTENT_CLOSE_SETTLE_TIME
	).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT if open else Tween.EASE_IN)

	# --- PAUSED title + items: a short fade cascade ---
	tw.tween_property(title_label, "modulate:a", 1.0 if open else 0.0, BUTTON_OPEN_DURATION if open else BUTTON_CLOSE_DURATION)\
		.set_delay(TITLE_FADE_DELAY if open else 0.0)
	for i in _buttons.size():
		var button: PauseMenuButton = _buttons[i]
		var delay := (BUTTON_FADE_BASE_DELAY + i * BUTTON_STAGGER) if open else (i * 0.03)
		var duration := BUTTON_OPEN_DURATION if open else BUTTON_CLOSE_DURATION
		tw.tween_property(button, "modulate:a", 1.0 if open else 0.0, duration).set_delay(delay)

	# Fired only if this tween runs to completion (kills skip it), which
	# is exactly the "settled" moment we want.
	tw.finished.connect(_on_menu_animation_finished.bind(open))


func _on_menu_animation_finished(open: bool) -> void:
	_menu_animating = false

	if open:
		# No item is auto-selected on open: the player picks one themselves
		# (hover for the highlight, a click for the action, TAB/arrows for
		# the keyboard selection).
		pass
	else:
		pause_menu_ui.visible = false
		is_paused = false
		get_tree().paused = false
		# The world resumes — give it its prompts back.
		_set_world_prompts_hidden(false)


func _snap_closed_pose() -> void:
	background_dim.modulate.a = 0.0
	content_root.modulate.a = 1.0
	content_root.scale = CONTENT_OPEN_SCALE
	title_label.modulate.a = 0.0
	for button in _buttons:
		button.modulate.a = 0.0


# ============================================================
# BUTTON HANDLERS
# ============================================================

func _on_resume_button_pressed() -> void:
	if not _menu_target_open or changing_scene:
		return
	resume_game()


func _on_options_button_pressed() -> void:
	if not is_paused or changing_scene:
		return
	if _settings_open or _settings_animating or _menu_animating:
		return

	_settings_animating = true
	settings_panel.prepare_for_open()

	if _settings_tween and _settings_tween.is_valid():
		_settings_tween.kill()

	# Phase 1: the PAUSED title and the three items fade out together.
	# (No movement — the title never shifts anywhere.)
	_settings_tween = create_tween()
	_settings_tween.tween_property(content_root, "modulate:a", 0.0, SETTINGS_FADE)

	_settings_tween.finished.connect(func():
		_set_pause_buttons_visible(false)

		# Phase 2: fade the settings panel in, while its backdrop takes
		# over the pause menu's own dimming so the screen brightness
		# stays continuous instead of stacking two dark layers.
		settings_panel.visible = true
		settings_panel.modulate.a = 0.0
		settings_panel.mouse_filter = Control.MOUSE_FILTER_STOP

		_settings_tween = create_tween().set_parallel(true)
		_settings_tween.tween_property(settings_panel, "modulate:a", 1.0, SETTINGS_FADE)
		_settings_tween.tween_property(background_dim, "modulate:a", 0.0, SETTINGS_FADE)
		_settings_tween.finished.connect(func():
			# No default selection: the panel opens unselected here too.
			_settings_open = true
			_settings_animating = false
		)
	)


func _on_settings_close_requested() -> void:
	if not is_paused or changing_scene:
		return
	if not _settings_open or _settings_animating:
		return

	_settings_animating = true
	_settings_open = false

	if _settings_tween and _settings_tween.is_valid():
		_settings_tween.kill()

	# Phase 1: the settings panel fades out while the pause menu's
	# backdrop fades back in underneath it (same continuity in reverse).
	_settings_tween = create_tween().set_parallel(true)
	_settings_tween.tween_property(settings_panel, "modulate:a", 0.0, SETTINGS_FADE)
	_settings_tween.tween_property(background_dim, "modulate:a", 1.0, SETTINGS_FADE)

	_settings_tween.finished.connect(func():
		settings_panel.visible = false
		settings_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE

		# Phase 2: the pause title and items fade back in.
		_set_pause_buttons_visible(true)
		_settings_tween = create_tween()
		_settings_tween.tween_property(content_root, "modulate:a", 1.0, SETTINGS_FADE)
		_settings_tween.finished.connect(func():
			# Nothing is auto-selected after closing the settings - the
			# player picks an item themselves.
			_settings_animating = false
		)
	)


func _close_settings_instant() -> void:
	if _settings_tween and _settings_tween.is_valid():
		_settings_tween.kill()
	_settings_tween = null

	_settings_open = false
	_settings_animating = false

	settings_panel.visible = false
	settings_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	settings_panel.modulate.a = 0.0

	# Restore the standard open-menu pose that the interrupted tween was
	# heading towards (the menu itself is about to animate closed).
	background_dim.modulate.a = 1.0
	content_root.modulate.a = 1.0

	_set_pause_buttons_visible(true)


# ============================================================
# EXIT TO MAIN MENU
# ============================================================

func _save_active_player_location() -> bool:
	var current_scene: Node = get_tree().current_scene
	if current_scene == null:
		push_error("PauseMenu: cannot save location without an active gameplay scene.")
		return false

	var player: CharacterBody2D = get_tree().get_first_node_in_group("player") as CharacterBody2D
	if player == null:
		player = current_scene.find_child("player", true, false) as CharacterBody2D
	if player == null or not is_instance_valid(player) or not player.is_inside_tree():
		push_error("PauseMenu: cannot save location because the active player was not found.")
		return false

	var zone_id: String = GameState.current_zone_id
	var position_zone: ZoneDefinition = ZoneRegistry.find_zone_for_position(player.global_position)
	if position_zone != null:
		zone_id = position_zone.zone_id
	if zone_id.strip_edges().is_empty():
		push_error("PauseMenu: cannot save location because the current zone is unknown.")
		return false

	return GameState.set_player_location(player.global_position, zone_id)


func _on_exit_button_pressed() -> void:
	if changing_scene:
		return

	if not GameState.is_saving_blocked():
		# Capture the live transform while the gameplay scene and player
		# still exist. This is a synchronous checkpoint; on failure, stay
		# in the pause menu — an ordinary I/O failure must not silently
		# discard unsaved progress (SAV-1 F, unchanged behavior).
		if not _save_active_player_location():
			return
	# else: writing is blocked (newer-version save preserved / unreadable
	# files under protection). No write is attempted — nothing may overwrite
	# the protected save — but the player still leaves gameplay (SAV-1 E).
	# The persistent SAVING DISABLED banner already explains that this
	# session's progress is not being saved.

	changing_scene = true
	_menu_target_open = false
	_last_toggle_msec = Time.get_ticks_msec()

	if _settings_open or _settings_animating:
		_close_settings_instant()

	# Fade the pause-layout objective card out together with the menu —
	# WITHOUT restoring the HUD: we're leaving this scene.
	_notify_objective_ui(false, false)

	if _menu_tween and _menu_tween.is_valid():
		_menu_tween.kill()

	pause_menu_ui.visible = true
	_menu_tween = create_tween().set_parallel(true)
	_menu_tween.tween_property(background_dim, "modulate:a", 0.0, EXIT_FADE_DURATION)
	_menu_tween.tween_property(pause_menu_ui, "modulate:a", 0.0, EXIT_FADE_DURATION)
	_menu_tween.finished.connect(_finalize_exit)


func _finalize_exit() -> void:
	pause_menu_ui.visible = false
	pause_menu_ui.modulate.a = 1.0
	_snap_closed_pose()
	_menu_animating = false

	is_paused = false
	get_tree().paused = false

	var error := get_tree().change_scene_to_file(MAIN_MENU_SCENE_PATH)

	if error != OK:
		push_error("PauseMenu: Failed to load Main Menu scene: " + MAIN_MENU_SCENE_PATH)

		# Restore pause state if the scene change failed.
		is_paused = true
		_menu_target_open = true
		get_tree().paused = true

		# Bring the pause-layout objective card back — we're staying.
		_notify_objective_ui(true)

		pause_menu_ui.visible = true
		_animate_menu(true)

	changing_scene = false


# ============================================================
# HELPERS
# ============================================================

func _set_pause_buttons_visible(should_be_visible: bool) -> void:
	resume_button.visible = should_be_visible
	options_button.visible = should_be_visible
	exit_button.visible = should_be_visible


func set_pause_allowed(allowed: bool) -> void:
	can_pause = allowed


func _play_settings_feedback() -> void:
	# Audio feedback hook.
	pass


## Hover feedback for the menu items: one blip per entry. AudioManager owns
## the retrigger cooldown, so a fast sweep across the items cannot rattle.
func _play_hover_sound() -> void:
	AudioManager.play_ui_hover()


func _notify_objective_ui(enter_pause_layout: bool, restore_hud: bool = true) -> void:
	if not is_inside_tree():
		return

	var objective_ui := get_tree().get_first_node_in_group(OBJECTIVE_UI_GROUP)
	if objective_ui == null:
		return

	if enter_pause_layout:
		if objective_ui.has_method("enter_pause_layout"):
			objective_ui.enter_pause_layout()
	elif objective_ui.has_method("exit_pause_layout"):
		objective_ui.exit_pause_layout(restore_hud)


func _connect_pause_button(button: BaseButton, callback: Callable) -> void:
	if button == null:
		return

	if not button.pressed.is_connected(AudioManager.play_ui_click):
		button.pressed.connect(AudioManager.play_ui_click)

	if not button.pressed.is_connected(callback):
		button.pressed.connect(callback)

	# Mouse: hovering never grabs focus. It shows the hover highlight only
	# (PauseMenuButton); the keyboard selection stays where the player put
	# it, and a click activates exactly the item under the cursor.

	if is_instance_valid(AudioManager) and not button.mouse_entered.is_connected(_play_hover_sound):
		button.mouse_entered.connect(_play_hover_sound)


## The floating world "press [key]" prompts (InteractionIndicator) are
## world-space nodes: pausing freezes them mid-air, so a prompt clamped
## to a screen edge would sit on top of the menu (e.g. next to APPLY).
## Hiding the indicator nodes is fully reversible — a prompt that its own
## logic had already hidden stays hidden when the nodes become visible
## again, so nothing has to track per-prompt state.
func _set_world_prompts_hidden(hidden: bool) -> void:
	var current_scene := get_tree().current_scene
	if current_scene == null:
		return

	var indicators: Array[Node] = []
	_collect_interaction_indicators(current_scene, indicators)
	for indicator in indicators:
		indicator.visible = not hidden


func _collect_interaction_indicators(node: Node, out: Array[Node]) -> void:
	for child in node.get_children():
		if child is InteractionIndicator:
			out.append(child)
		_collect_interaction_indicators(child, out)