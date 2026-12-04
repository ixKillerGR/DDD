extends CanvasLayer

# --- HUD (top-center, panel-backed) ---
@onready var root: Control = $Root
@onready var hud: Control = $Root/Hud
@onready var header_backing: Control = $Root/Hud/HeaderBacking
@onready var header_label: Label = $Root/Hud/HeaderBacking/HeaderLabel
@onready var objective_label: Label = $Root/Hud/ObjectiveLabel
@onready var type_cursor: ColorRect = $Root/Hud/TypeCursor

# --- Cinematic announcement nodes (big AAA-style title card) ---
@onready var announcement: Control = $Announcement
@onready var announcement_backdrop: TextureRect = $Announcement/Backdrop
@onready var announcement_vignette: ColorRect = $Announcement/Vignette
@onready var announcement_scanflash: ColorRect = $Announcement/ScanFlash
@onready var announcement_echo_scanflash: ColorRect = $Announcement/EchoScanFlash
@onready var announcement_letterbox_top: ColorRect = $Announcement/LetterboxTop
@onready var announcement_letterbox_bottom: ColorRect = $Announcement/LetterboxBottom
@onready var announcement_shake_root: Control = $Announcement/ShakeRoot
@onready var announcement_glow_burst: ColorRect = $Announcement/ShakeRoot/GlowBurst
@onready var announcement_kicker: Label = $Announcement/ShakeRoot/Kicker
@onready var announcement_title: Label = $Announcement/ShakeRoot/Title
@onready var announcement_title_ghost: Label = $Announcement/ShakeRoot/TitleGhost
@onready var announcement_line_left: ColorRect = $Announcement/ShakeRoot/LineLeft
@onready var announcement_line_right: ColorRect = $Announcement/ShakeRoot/LineRight
@onready var announcement_subtitle: Label = $Announcement/ShakeRoot/Subtitle

# --- Pause layout nodes (objective presentation inside the pause menu) ---
@onready var pause_layout: Control = $PauseLayout
@onready var pause_card: Panel = $PauseLayout/Card
@onready var pause_static: ColorRect = $PauseLayout/Card/StaticOverlay
@onready var pause_corners: Control = $PauseLayout/Card/Corners
@onready var pause_header_label: Label = $PauseLayout/Card/MarginContainer/VBoxContainer/HeaderLabel
@onready var pause_objective_label: Label = $PauseLayout/Card/MarginContainer/VBoxContainer/ObjectiveLabel

# --- SFX (all optional — every playback call is null/stream-guarded so the
# UI works silently and safely even before audio is authored/assigned). ---
@onready var sfx_typing: AudioStreamPlayer = $Sfx/SfxTyping
@onready var sfx_glitch: AudioStreamPlayer = $Sfx/SfxGlitch
@onready var sfx_announce_whoosh: AudioStreamPlayer = $Sfx/SfxAnnounceWhoosh
@onready var sfx_announce_stinger: AudioStreamPlayer = $Sfx/SfxAnnounceStinger
@onready var sfx_card_in: AudioStreamPlayer = $Sfx/SfxCardIn
@onready var sfx_card_out: AudioStreamPlayer = $Sfx/SfxCardOut
@onready var sfx_complete: AudioStreamPlayer = $Sfx/SfxComplete

## Drag-and-drop sound slots. Left unassigned = silent (never errors).
## Populate these in the Inspector once you have final audio assets.
@export_group("SFX Streams")
@export var stream_typing_blip: AudioStream
@export var stream_glitch_tick: AudioStream
@export var stream_announce_whoosh: AudioStream
@export var stream_announce_stinger: AudioStream
@export var stream_card_in: AudioStream
@export var stream_card_out: AudioStream
@export var stream_complete: AudioStream

## Typewriter blips fire on a stride, not on every character, so fast text
## doesn't turn into a machine-gun of overlapping one-shots.
const TYPING_BLIP_STRIDE := 2
## Random pitch wiggle per blip so the typewriter doesn't sound robotic.
const TYPING_BLIP_PITCH_RANGE := Vector2(0.92, 1.08)
const GLITCH_TICK_PITCH_RANGE := Vector2(0.85, 1.25)

const MAIN_MENU_PATH := "res://scenes/ui/Screens/MainMenu/main_menu.tscn"

# The pause menu finds this UI through this group to swap layouts.
const OBJECTIVE_UI_GROUP := "objective_ui"

# Glitch characters used for the typewriter "misfire" effect.
const GLITCH_CHARS := "!@#$%&*?/\\|<>01"

# How long (msec) a glitched character stays "wrong" before snapping back.
const GLITCH_HOLD_MSEC := 50
# How many times the text tint "breathes" red after a NEW objective shows up.
const UNEASE_CYCLES := 3

# --- Cinematic announcement tuning (AAA-style multi-stage choreography) ---
# Stage 1 — Letterbox + dim
const LETTERBOX_DURATION := 0.35
const LETTERBOX_HEIGHT_RATIO := 0.12  # % of viewport height per bar
const DIM_TARGET := 0.82
const DIM_DURATION := 0.38
# Stage 2 — Kicker entrance
const KICKER_SCALE_START := Vector2(0.7, 0.7)
const KICKER_DURATION := 0.28
# Stage 3 — Title slam (multi-stage)
const TITLE_OVERSHOOT_SCALE := Vector2(1.08, 1.08)
const TITLE_SLAM_DURATION := 0.18
const TITLE_SETTLE_DURATION := 0.35
# Stage 3b — Ghost aberration
const GHOST_MAX_OFFSET := 14.0
const GHOST_ALPHA_PEAK := 0.6
const GHOST_DURATION := 0.5
# Stage 3c — Glow burst (subtle dark-red atmospheric pulse behind title)
const GLOW_PEAK_ALPHA := 0.45
const GLOW_BURST_DURATION := 0.18
const GLOW_FADE_DURATION := 0.45
# Stage 3d — Scanlines
const SCANFLASH_DURATION := 0.25
const ECHO_SCANFLASH_DELAY := 0.06
# Stage 3e — Accent lines (sweep from center)
const LINE_SWEEP_DURATION := 0.45
const LINE_SWEEP_DELAY := 0.06
# Stage 3f — Jitter
const JITTER_STRENGTH := 8.0
const JITTER_DURATION := 0.5
# Stage 4 — Hold
const ANNOUNCE_HOLD_DURATION := 1.3
# Stage 5 — Release
const RELEASE_DURATION := 0.35
# Starting X-scale of the big title (collapses to 1.0 as it slams in).
const TITLE_START_SCALE_X := 1.6

# --- Hold-stage life ---
# Slow creep zoom on the whole card (Ken Burns drift) so the hold never
# reads as a frozen frame; runs exactly the hold's length so the release
# is never delayed by it.
const HOLD_CREEP_SCALE := 1.035
# A soft second chromatic-ghost pulse partway through the hold — a brief
# "signal interference" beat that keeps the frame uneasy (horror tone).
const HOLD_GHOST_PULSE_ALPHA := 0.28
const HOLD_GHOST_PULSE_AT := 0.35        # normalized time through the hold
const HOLD_GHOST_PULSE_IN := 0.15
const HOLD_GHOST_PULSE_OUT := 0.5
# --- Slam squash-and-stretch ---
# The title lands wide AND flat, then stretches past 1.0 vertically as it
# settles — classic cartoon-weight impact for the stamp-in.
const TITLE_START_SCALE_Y := 0.85
# --- Subtitle reveal ---
# The "— MISSION —" line types itself in letter by letter instead of a
# plain fade — grounds the card like a terminal writing its own header.
# Kept fast so it never becomes the longest parallel in stage 3 (which
# would delay the hold and stretch the whole cutscene).
const SUBTITLE_TYPE_SPEED := 40.0
# --- Impact punch ---
# A quick extra darkening of the backdrop right as the title lands, so the
# slam has a physical "weight" flash behind it.
const IMPACT_BACKDROP_PULSE := 0.72
const IMPACT_PULSE_IN := 0.07
const IMPACT_PULSE_OUT := 0.22
# --- Release stagger ---
# Content lifts away first; the letterbox bars follow a beat later so the
# exit reads as a deliberate sequence instead of a single cut.
const RELEASE_BARS_DELAY := 0.08

# --- HUD tuning (top-center) ---
const HUD_SLIDE := 16.0
const HUD_FADE_REMINDER := 0.3
const HUD_FADE_OUT := 0.25
const HUD_HIDE_FOR_PAUSE := 0.12
# Small delay before the HUD comes back after resume, so it doesn't fight
# the pause card's fade-out.
const HUD_RESTORE_DELAY := 0.12
const HUD_TEXT_PAD := 24.0
const HUD_MIN_FONT_SIZE := 12

# --- Pause layout tuning ---
const PAUSE_LAYOUT_FADE_IN := 0.28
const PAUSE_LAYOUT_FADE_OUT := 0.18
const PAUSE_LAYOUT_SLIDE := 14.0
# Pause card waits a beat AFTER the HUD fades out, so the swap reads as a
# deliberate sequence instead of a glitch.
const PAUSE_CARD_ENTER_DELAY := 0.12
const PAUSE_STATIC_ALPHA := 0.04
const PAUSE_BASE_FONT_SIZE := 22
const PAUSE_MIN_FONT_SIZE := 12
const PAUSE_CARD_MARGIN_X := 26.0
const PAUSE_CARD_MARGIN_Y := 16.0
const PAUSE_HEADER_HEIGHT := 20.0
const PAUSE_VBOX_SEPARATION := 8.0
# CanvasLayer layer used while paused, so the objective card draws ABOVE the
# pause menu no matter what order the two CanvasLayers live in the tree.
const PAUSE_LAYER := 90

# --- Scene transition tuning ---
# Small delay before the HUD comes back after a scene transition finishes,
# so the restore reads as a deliberate beat after the fade instead of
# fighting the last frames of the fade-in.
const HUD_RESTORE_AFTER_TRANSITION_DELAY := 0.1

var _last_scene_path: String = ""

# Source of truth for the objective text. The label NEVER feeds back into
# itself — that feedback loop is what garbled the text permanently.
var _full_text: String = ""
# 0 = no glitch pending. Restore happens deterministically in _process().
var _glitch_until_msec: int = 0

# True while the hide animation is running.
var _is_hiding: bool = false

# --- Pause layout state ---
var _pause_layout_active: bool = false
var _objective_layer_backup: int = -1

# --- Scene transition state ---
# True while the HUD is hidden because a TransitionScreen fade is in flight.
# Set when the transition starts (and only if the HUD was actually visible),
# cleared when the transition ends and the HUD has been restored.
var _hidden_for_transition: bool = false

# --- Font Scaling & Typing Variables ---
var base_font_size: int = 16
var current_shrink_level: int = 0
var _current_font_size: float = 16.0:
	set(val):
		_current_font_size = val
		if is_instance_valid(objective_label):
			objective_label.add_theme_font_size_override("font_size", int(round(val)))

var is_typing: bool = false
var type_tween: Tween
var font_tween: Tween
var visibility_tween: Tween
var idle_tween: Tween
var sting_tween: Tween
var cursor_tween: Tween
var border_tween: Tween
var announcement_tween: Tween
var pause_layout_tween: Tween
var pause_label_tween: Tween

# Text tint used by the limited "breathing" unease effect. Applied to
# hud.modulate so it multiplies the label font colors.
const COLOR_TEXT_CALM := Color(1, 1, 1, 1)
const COLOR_TEXT_UNEASE := Color(1.0, 0.45, 0.45, 1)


func _ready() -> void:
	# Must keep animating while the tree is paused, so the pause-menu
	# objective card can fade in/out while the game is paused.
	process_mode = Node.PROCESS_MODE_ALWAYS

	# The pause menu finds us through this group to swap layouts.
	add_to_group(OBJECTIVE_UI_GROUP)

	_assign_sfx_streams()

	root.modulate.a = 0.0
	root.visible = false
	base_font_size = objective_label.get_theme_font_size("font_size")
	_current_font_size = float(base_font_size)

	# Initial closed pose for the HUD.
	hud.position.y = -HUD_SLIDE
	hud.modulate = COLOR_TEXT_CALM

	# Announcement card starts hidden and fully reset.
	announcement.visible = false
	_capture_announcement_layout()
	_reset_announcement_nodes()

	# Pause layout starts hidden and fully reset.
	pause_layout.visible = false
	pause_layout.modulate.a = 0.0
	pause_layout.position = Vector2.ZERO
	pause_objective_label.text = ""
	if pause_static:
		pause_static.material.set_shader_parameter("alpha", 0.0)

	# Connect to GameState signal
	if not GameState.objective_changed.is_connected(_on_objective_changed):
		GameState.objective_changed.connect(_on_objective_changed)

	# Hide while a scene transition fades, restore when it fully ends —
	# the HUD must never pop mid-fade or mid-swap (see TransitionScreen).
	if not TransitionScreen.transition_started.is_connected(_on_transition_started):
		TransitionScreen.transition_started.connect(_on_transition_started)
	if not TransitionScreen.transition_ended.is_connected(_on_transition_ended):
		TransitionScreen.transition_ended.connect(_on_transition_ended)

	if get_tree().current_scene:
		_last_scene_path = get_tree().current_scene.scene_file_path
		_update_ui_based_on_scene()


func _assign_sfx_streams() -> void:
	# Wires exported stream slots to their players. Leaving a slot empty in
	# the Inspector is completely safe — playback calls check for a stream
	# before ever calling .play().
	if sfx_typing and stream_typing_blip:
		sfx_typing.stream = stream_typing_blip
	if sfx_glitch and stream_glitch_tick:
		sfx_glitch.stream = stream_glitch_tick
	if sfx_announce_whoosh and stream_announce_whoosh:
		sfx_announce_whoosh.stream = stream_announce_whoosh
	if sfx_announce_stinger and stream_announce_stinger:
		sfx_announce_stinger.stream = stream_announce_stinger
	if sfx_card_in and stream_card_in:
		sfx_card_in.stream = stream_card_in
	if sfx_card_out and stream_card_out:
		sfx_card_out.stream = stream_card_out
	if sfx_complete and stream_complete:
		sfx_complete.stream = stream_complete


func _play_sfx(player: AudioStreamPlayer, pitch_range: Vector2 = Vector2(1.0, 1.0)) -> void:
	if player == null or not is_instance_valid(player) or player.stream == null:
		return
	player.pitch_scale = randf_range(pitch_range.x, pitch_range.y)
	player.play()


func _process(_delta: float) -> void:
	var tree = get_tree()
	if tree and tree.current_scene:
		var current_path = tree.current_scene.scene_file_path
		if current_path != _last_scene_path:
			_last_scene_path = current_path
			_update_ui_based_on_scene()

	if pause_static and pause_static.visible:
		pause_static.material.set_shader_parameter("time_offset", Time.get_ticks_msec() / 1000.0)

	# Deterministic glitch-char restore — no awaits, no races.
	if _glitch_until_msec > 0 and Time.get_ticks_msec() >= _glitch_until_msec:
		_glitch_until_msec = 0
		if is_instance_valid(objective_label):
			objective_label.text = _full_text


func _update_ui_based_on_scene() -> void:
	# The scene changed under us (e.g. "Exit" from the pause menu). Drop any
	# pause-layout state instantly, then re-evaluate for the new scene.
	_force_clear_pause_layout()

	if _last_scene_path == MAIN_MENU_PATH:
		_hide_objective_animated()
	else:
		_on_objective_changed(GameState.current_objective_text)


func _on_objective_changed(text: String) -> void:
	if get_tree().current_scene and get_tree().current_scene.scene_file_path == MAIN_MENU_PATH:
		_hide_objective_animated()
		return

	# While the pause layout is up, the objective lives in the pause-menu
	# card, NOT the HUD. Updates are mirrored to the card; the HUD is
	# rebuilt on resume.
	if _pause_layout_active:
		_handle_objective_changed_while_paused(text)
		return

	if text == "":
		_hide_objective_animated()
		return

	# An objective is "new" ONLY if its announcement cutscene has never been
	# played in this save (persisted in GameState — survives restarts).
	var is_new_objective: bool = not GameState.has_seen_objective_cutscene(text)

	# Already presenting this exact objective? Keep the current animation
	# running — don't restart the typewriter, don't replay anything.
	if not is_new_objective and root.visible and not _is_hiding and _full_text == text:
		return

	# Stop any ongoing typing/font tweens
	if type_tween:
		type_tween.kill()
	if font_tween:
		font_tween.kill()
	# Cancel any pending glitch restore so it can't stomp the new text.
	_glitch_until_msec = 0

	if is_new_objective:
		# Persist IMMEDIATELY — before the card plays — so quitting or
		# loading mid-announcement can never make it replay.
		GameState.mark_objective_cutscene_seen(text)

	# Reset font size to base before typing starts
	current_shrink_level = 0
	_current_font_size = float(base_font_size)
	objective_label.add_theme_font_size_override("font_size", base_font_size)

	_full_text = text
	objective_label.text = text
	objective_label.visible_characters = 0

	# Dramatic flicker-in for new objectives; calm fade for reminders.
	_show_objective_animated(is_new_objective)

	# AAA-style cinematic title card — only for genuinely NEW objectives.
	if is_new_objective:
		_play_objective_announcement(text, "NEW OBJECTIVE")

	# Start typing effect (with glitch-flash on each new character)
	is_typing = true
	_show_cursor()
	type_tween = create_tween()
	var duration: float = max(0.5, text.length() * 0.05)
	type_tween.tween_method(_on_type_progress, 0, text.length(), duration)
	type_tween.finished.connect(_on_type_finished)


func _on_type_progress(char_count: int) -> void:
	objective_label.visible_characters = char_count
	_position_cursor()
	_on_type_step()
	_maybe_play_typing_blip(char_count)
	_glitch_flash_char()


func _maybe_play_typing_blip(char_count: int) -> void:
	if char_count <= 0:
		return
	if char_count % TYPING_BLIP_STRIDE != 0:
		return
	var idx: int = char_count - 1
	if idx < 0 or idx >= _full_text.length():
		return
	var ch: String = _full_text[idx]
	if ch == " " or ch == "\n":
		return
	_play_sfx(sfx_typing, TYPING_BLIP_PITCH_RANGE)


func _glitch_flash_char() -> void:
	if _glitch_until_msec > 0:
		return  # one misfire at a time
	if objective_label.visible_characters <= 0:
		return
	if randf() > 0.35:
		return  # only glitch some characters, not every one

	var idx: int = objective_label.visible_characters - 1
	if idx < 0 or idx >= _full_text.length():
		return

	var original_char: String = _full_text[idx]
	if original_char == " " or original_char == "\n":
		return

	var glitch_char: String = GLITCH_CHARS[randi() % GLITCH_CHARS.length()]
	objective_label.text = _full_text.substr(0, idx) + glitch_char + _full_text.substr(idx + 1)
	_glitch_until_msec = Time.get_ticks_msec() + GLITCH_HOLD_MSEC
	_play_sfx(sfx_glitch, GLITCH_TICK_PITCH_RANGE)


func _on_type_step() -> void:
	if not root.visible or not objective_label.visible:
		return

	var visible_text: String = _full_text.substr(
		0, clampi(objective_label.visible_characters, 0, _full_text.length())
	)
	if visible_text.is_empty():
		return

	var font: Font = objective_label.get_theme_font("font")
	var max_width: float = objective_label.size.x - (HUD_TEXT_PAD * 2.0)
	if max_width <= 0:
		return

	var measure_size: int = int(round(_current_font_size))
	var text_size: Vector2 = font.get_multiline_string_size(
		visible_text,
		objective_label.horizontal_alignment,
		max_width,
		measure_size
	)

	var line_height: float = font.get_height(measure_size)
	if line_height <= 0:
		return

	var visible_lines: int = max(1, int(round(text_size.y / line_height)))
	var desired_shrink: int = visible_lines - 1

	if desired_shrink > current_shrink_level:
		current_shrink_level = desired_shrink
		var target_size: int = max(HUD_MIN_FONT_SIZE, base_font_size - (current_shrink_level * 5))
		_adjust_font_size_to_target(target_size)


func _adjust_font_size_to_target(target_size: int) -> void:
	if int(round(_current_font_size)) == target_size:
		return

	if font_tween:
		font_tween.kill()

	font_tween = create_tween()
	font_tween.tween_property(self, "_current_font_size", float(target_size), 0.25)\
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


func _on_type_finished() -> void:
	is_typing = false
	_hide_cursor()
	_glitch_until_msec = 0
	# Guarantee a clean final state — full text, no leftover glitch chars.
	objective_label.text = _full_text
	objective_label.visible_characters = -1


# ============================================================
#  BLINKING CURSOR (typewriter caret)
# ============================================================

func _show_cursor() -> void:
	if not is_instance_valid(type_cursor):
		return
	type_cursor.visible = true
	_start_cursor_blink()


func _hide_cursor() -> void:
	if cursor_tween:
		cursor_tween.kill()
	if is_instance_valid(type_cursor):
		type_cursor.visible = false


func _start_cursor_blink() -> void:
	if cursor_tween:
		cursor_tween.kill()
	if not is_instance_valid(type_cursor):
		return

	cursor_tween = create_tween()
	cursor_tween.set_loops()
	cursor_tween.tween_property(type_cursor, "modulate:a", 1.0, 0.35)\
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	cursor_tween.tween_property(type_cursor, "modulate:a", 0.15, 0.35)\
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)


func _position_cursor() -> void:
	if not is_instance_valid(type_cursor) or not is_instance_valid(objective_label):
		return
	if not type_cursor.visible:
		return
	if _full_text.is_empty():
		type_cursor.visible = false
		return

	var font: Font = objective_label.get_theme_font("font")
	if font == null:
		return

	var font_size: int = int(round(_current_font_size))
	var visible_chars: int = clampi(objective_label.visible_characters, 0, _full_text.length())
	var visible_text: String = _full_text.substr(0, visible_chars)

	# Measure the last line of visible text to place the cursor after it.
	var last_newline: int = visible_text.rfind("\n")
	var last_line: String = visible_text.substr(last_newline + 1) if last_newline != -1 else visible_text

	var line_width: float = font.get_string_size(last_line, HORIZONTAL_ALIGNMENT_CENTER, font_size).x
	var total_width: float = objective_label.size.x
	var label_center_x: float = total_width / 2.0

	# Cursor X = center of label + half the last line's width + small gap
	var cursor_x: float = label_center_x + (line_width / 2.0) + 3.0

	# Count lines before the last to get cursor Y.
	var lines_before: int = visible_text.count("\n")
	var line_height: float = font.get_height(font_size)
	var cursor_size := Vector2(3.0, font_size)
	var cursor_y: float = float(lines_before) * line_height + (line_height - cursor_size.y) / 2.0

	type_cursor.position = Vector2(cursor_x, cursor_y)
	type_cursor.size = cursor_size


# ============================================================
#  HUD SHOW / HIDE (interruptible: always tweens from CURRENT
#  state to the target, never snaps to a "start pose")
# ============================================================

func _show_objective_animated(is_new: bool, delay: float = 0.0) -> void:
	_is_hiding = false
	if visibility_tween:
		visibility_tween.kill()
	if idle_tween:
		idle_tween.kill()
	if sting_tween:
		sting_tween.kill()

	# Only apply the "hidden start pose" if we're actually hidden. If we're
	# interrupting another animation mid-flight, we fade from wherever we
	# are — that's what makes rapid toggles look smooth instead of blinky.
	var start_hidden: bool = (not root.visible) or root.modulate.a < 0.05
	root.visible = true
	if start_hidden:
		root.modulate.a = 0.0
		hud.position.y = -HUD_SLIDE
		hud.scale = Vector2(0.96, 0.96)
		hud.pivot_offset = hud.size / 2.0

	visibility_tween = create_tween()

	if is_new:
		# --- Flicker-in: stuttering opacity pops before settling, like a
		# dying light / old monitor warming up, sliding + settling into
		# place with a tiny overshoot for physical weight.
		visibility_tween.tween_property(root, "modulate:a", 1.0, 0.04).set_delay(delay)
		visibility_tween.tween_property(root, "modulate:a", 0.15, 0.05)
		visibility_tween.tween_property(root, "modulate:a", 0.85, 0.05)
		visibility_tween.tween_property(root, "modulate:a", 0.3, 0.04)
		visibility_tween.parallel().tween_property(hud, "position:y", 0.0, 0.18)\
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT).set_delay(delay)
		visibility_tween.parallel().tween_property(hud, "scale", Vector2.ONE, 0.22)\
			.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT).set_delay(delay)
		# Heal any leftover red tint from a killed unease tween.
		visibility_tween.parallel().tween_property(hud, "modulate", COLOR_TEXT_CALM, 0.2)
		visibility_tween.tween_property(root, "modulate:a", 1.0, 0.16)\
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
		# Red text-tint breathing only ever follows a NEW objective.
		visibility_tween.finished.connect(_start_idle_unease)
	else:
		# --- Reminder: the player already saw this objective's cutscene.
		# The HUD just comes back up calmly — no flicker, no cutscene.
		visibility_tween.tween_property(root, "modulate:a", 1.0, HUD_FADE_REMINDER)\
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT).set_delay(delay)
		visibility_tween.parallel().tween_property(hud, "position:y", 0.0, HUD_FADE_REMINDER)\
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT).set_delay(delay)
		visibility_tween.parallel().tween_property(hud, "scale", Vector2.ONE, HUD_FADE_REMINDER)\
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT).set_delay(delay)
		visibility_tween.parallel().tween_property(hud, "modulate", COLOR_TEXT_CALM, 0.25)\
			.set_delay(delay)


func _start_idle_unease() -> void:
	if not root.visible:
		return
	if idle_tween:
		idle_tween.kill()

	# The text tint "breathes" red exactly UNEASE_CYCLES times after a new
	# objective appears, then settles back to calm for good until the
	# next new objective arrives.
	idle_tween = create_tween()
	idle_tween.set_loops(UNEASE_CYCLES)
	idle_tween.tween_property(hud, "modulate", COLOR_TEXT_UNEASE, 2.2)\
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	idle_tween.tween_property(hud, "modulate", COLOR_TEXT_CALM, 2.2)\
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	idle_tween.finished.connect(func():
		hud.modulate = COLOR_TEXT_CALM
		_stop_border_pulse()
	)

	# Subtle border pulse on the header backing, synced to the unease breath.
	_start_border_pulse()


func _start_border_pulse() -> void:
	if border_tween:
		border_tween.kill()
	if not is_instance_valid(header_backing):
		return

	border_tween = create_tween()
	border_tween.set_loops(UNEASE_CYCLES)
	# Pulse the backing's modulate slightly toward red and back.
	border_tween.tween_property(header_backing, "modulate", Color(0.85, 0.7, 0.7, 1.0), 2.2)\
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	border_tween.tween_property(header_backing, "modulate", Color.WHITE, 2.2)\
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	border_tween.finished.connect(func():
		header_backing.modulate = Color.WHITE
	)


func _stop_border_pulse() -> void:
	if border_tween:
		border_tween.kill()
	if is_instance_valid(header_backing):
		header_backing.modulate = Color.WHITE


func _hide_objective_animated() -> void:
	_cancel_announcement()

	if type_tween:
		type_tween.kill()
	if font_tween:
		font_tween.kill()
	is_typing = false
	_hide_cursor()
	_stop_border_pulse()
	_glitch_until_msec = 0

	if visibility_tween:
		visibility_tween.kill()
	if idle_tween:
		idle_tween.kill()

	if not root.visible:
		_is_hiding = false
		return

	_is_hiding = true

	visibility_tween = create_tween().set_parallel(true)
	visibility_tween.tween_property(root, "modulate:a", 0.0, HUD_FADE_OUT)\
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	visibility_tween.parallel().tween_property(hud, "position:y", -10.0, HUD_FADE_OUT)\
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	visibility_tween.parallel().tween_property(hud, "modulate", COLOR_TEXT_CALM, HUD_FADE_OUT)
	visibility_tween.finished.connect(func():
		root.visible = false
		_is_hiding = false
		hud.modulate = COLOR_TEXT_CALM
		hud.scale = Vector2.ONE
	)


func _play_completion_sting() -> void:
	# A quick heartbeat-style double-pulse on the HUD text before it
	# dismisses, giving objective completion some weight.
	if sting_tween:
		sting_tween.kill()
	if idle_tween:
		idle_tween.kill()

	hud.modulate = COLOR_TEXT_CALM
	hud.pivot_offset = hud.size / 2.0

	_play_sfx(sfx_complete)

	sting_tween = create_tween()
	sting_tween.tween_property(hud, "scale", Vector2(1.05, 1.05), 0.08)\
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	sting_tween.tween_property(hud, "scale", Vector2(1.0, 1.0), 0.1)\
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	sting_tween.tween_property(hud, "scale", Vector2(1.02, 1.02), 0.06)\
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	sting_tween.tween_property(hud, "scale", Vector2(1.0, 1.0), 0.08)\
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	# A soft green-ish "success" flash on the text tint, layered on top of
	# the scale pulse, so completion reads distinctly from the red unease.
	sting_tween.parallel().tween_property(hud, "modulate", Color(0.65, 1.0, 0.75, 1.0), 0.14)\
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	sting_tween.parallel().tween_property(hud, "modulate", COLOR_TEXT_CALM, 0.3).set_delay(0.14)
	await sting_tween.finished


# ============================================================
#  Cinematic objective announcement (AAA-style title card)
# ============================================================

func _capture_announcement_layout() -> void:
	announcement_title.pivot_offset = announcement_title.size / 2.0
	announcement_title_ghost.pivot_offset = announcement_title_ghost.size / 2.0
	announcement_kicker.pivot_offset = announcement_kicker.size / 2.0
	announcement_subtitle.pivot_offset = announcement_subtitle.size / 2.0
	announcement_glow_burst.pivot_offset = announcement_glow_burst.size / 2.0
	# ShakeRoot is full-rect, so its center IS the card's center — the
	# hold-stage creep zoom pushes in toward the title, not a corner.
	announcement_shake_root.pivot_offset = announcement_shake_root.size / 2.0
	# Accent lines pivot from center so they sweep outward symmetrically.
	announcement_line_left.pivot_offset = Vector2(
		announcement_line_left.size.x * 0.5,
		announcement_line_left.size.y * 0.5
	)
	announcement_line_right.pivot_offset = Vector2(
		announcement_line_right.size.x * 0.5,
		announcement_line_right.size.y * 0.5
	)


func _reset_announcement_nodes() -> void:
	announcement.modulate.a = 1.0
	announcement_shake_root.position = Vector2.ZERO
	# The hold-stage creep zoom scales this node — always reset it so a
	# cancelled card can never leave the next one zoomed-in.
	announcement_shake_root.scale = Vector2.ONE
	announcement_backdrop.modulate.a = 0.0
	announcement_kicker.modulate.a = 0.0
	announcement_kicker.scale = KICKER_SCALE_START
	announcement_title.modulate.a = 0.0
	# Squash-and-stretch start pose: wide AND flat, so the slam collapses X
	# while stretching Y past 1.0 — a stamp landing with cartoon weight.
	announcement_title.scale = Vector2(TITLE_START_SCALE_X, TITLE_START_SCALE_Y)
	announcement_title_ghost.self_modulate.a = 0.0
	announcement_title_ghost.scale = Vector2(TITLE_START_SCALE_X, TITLE_START_SCALE_Y)
	announcement_title_ghost.position = Vector2.ZERO
	announcement_subtitle.modulate.a = 0.0
	# NOTE: do NOT clear announcement_subtitle.text here. The announcement
	# sets its text BEFORE calling this reset — clearing it here wiped the
	# subtitle every time (the "MISSION" line was never actually visible).
	# The reset only owns visual state; content is set fresh per play.
	# The subtitle reveals via typewriter — start with nothing visible.
	announcement_subtitle.visible_characters = 0
	announcement_glow_burst.visible = false
	announcement_glow_burst.modulate.a = 0.0
	announcement_glow_burst.scale = Vector2(1.3, 1.0)
	announcement_line_left.scale = Vector2(0.0, 1.0)
	announcement_line_right.scale = Vector2(0.0, 1.0)
	announcement_vignette.material.set_shader_parameter("intensity", 0.0)
	announcement_vignette.material.set_shader_parameter("grain", 0.0)
	announcement_scanflash.material.set_shader_parameter("progress", -1.0)
	announcement_echo_scanflash.material.set_shader_parameter("progress", -1.0)
	# Letterbox bars start collapsed (zero height).
	announcement_letterbox_top.offset_bottom = 0.0
	announcement_letterbox_bottom.offset_top = 0.0


func _cancel_announcement() -> void:
	if announcement_tween:
		announcement_tween.kill()
	if is_instance_valid(announcement):
		announcement.visible = false
		_reset_announcement_nodes()
		# Ensure letterbox bars are fully retracted on cancel.
		if is_instance_valid(announcement_letterbox_top):
			announcement_letterbox_top.offset_bottom = 0.0
		if is_instance_valid(announcement_letterbox_bottom):
			announcement_letterbox_bottom.offset_top = 0.0
		# Belt-and-suspenders: force-hide the glow burst on cancel so it
		# can never outlive the cutscene.
		if is_instance_valid(announcement_glow_burst):
			announcement_glow_burst.visible = false


func _play_objective_announcement(title_text: String, kicker_text: String = "NEW OBJECTIVE") -> void:
	if title_text.is_empty():
		return

	if announcement_tween:
		announcement_tween.kill()

	_capture_announcement_layout()

	var kicker_display: String = _spaced_out(kicker_text)
	announcement_kicker.text = kicker_display
	announcement_title.text = title_text.to_upper()
	announcement_title_ghost.text = title_text.to_upper()
	# Subtitle: a short contextual line that grounds the announcement.
	announcement_subtitle.text = "—  M I S S I O N  —"

	var title_font_size: int = 42
	if title_text.length() > 48:
		title_font_size = 28
	elif title_text.length() > 28:
		title_font_size = 34
	announcement_title.add_theme_font_size_override("font_size", title_font_size)
	announcement_title_ghost.add_theme_font_size_override("font_size", title_font_size)

	# Compute letterbox bar heights based on viewport.
	var viewport_height := _get_viewport_height()
	var bar_height := viewport_height * LETTERBOX_HEIGHT_RATIO

	_reset_announcement_nodes()
	announcement.visible = true

	# ── WHOOSH (audio) ──────────────────────────────────────────────────
	_play_sfx(sfx_announce_whoosh)

	announcement_tween = create_tween()

	# ═════════════════════════════════════════════════════════════════════
	# STAGE 1 — LETTERBOX BARS + SCREEN DIM
	# Black cinematic bars slide in from top/bottom while the screen
	# darkens behind them. This frames the announcement like a film frame
	# and isolates the title from gameplay.
	# ═════════════════════════════════════════════════════════════════════
	announcement_tween.tween_property(announcement_letterbox_top, "offset_bottom", bar_height, LETTERBOX_DURATION)\
		.set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	announcement_tween.parallel().tween_property(announcement_letterbox_bottom, "offset_top", -bar_height, LETTERBOX_DURATION)\
		.set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	announcement_tween.parallel().tween_property(announcement_vignette.material, "shader_parameter/intensity", DIM_TARGET, DIM_DURATION)\
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	announcement_tween.parallel().tween_property(announcement_vignette.material, "shader_parameter/grain", 1.0, DIM_DURATION)
	announcement_tween.parallel().tween_property(announcement_backdrop, "modulate:a", 0.55, DIM_DURATION + 0.08)\
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)

	# ═════════════════════════════════════════════════════════════════════
	# STAGE 2 — KICKER ENTRANCE
	# The "N E W   O B J E C T I V E" label pops in with a back-ease
	# overshoot, drawing the eye to center before the title arrives.
	# ═════════════════════════════════════════════════════════════════════
	announcement_tween.tween_property(announcement_kicker, "modulate:a", 1.0, KICKER_DURATION)
	announcement_tween.parallel().tween_property(announcement_kicker, "scale", Vector2.ONE, KICKER_DURATION)\
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	# ═════════════════════════════════════════════════════════════════════
	# STAGE 3 — TITLE SLAM (multi-stage impact)
	# This is the centerpiece. It fires in rapid sequence:
	#   a) Stinger audio fires
	#   b) Glow burst flashes behind the title (expands → fades)
	#   c) Primary scanline sweeps down the screen
	#   d) Echo scanline follows ~60ms behind for a "trailing" feel
	#   e) Title slams in (overshoots past 1.0 → settles to 1.0)
	#   f) Ghost/chromatic-aberration copy splits off and fades
	#   g) Accent lines sweep outward from center
	#   h) Screen jitter decays
	#   i) Grain fades out as the signal "locks in"
	# ═════════════════════════════════════════════════════════════════════
	announcement_tween.tween_callback(func(): _play_sfx(sfx_announce_stinger))

	# Glow burst: a subtle dark-red pulse behind the title. Uses `visible`
	# as the authoritative on/off switch so that even if the tween is killed
	# mid-flash, the glow can never "stick" on screen.
	announcement_tween.tween_callback(func():
		announcement_glow_burst.visible = true
	)
	announcement_tween.tween_property(announcement_glow_burst, "modulate:a", GLOW_PEAK_ALPHA, GLOW_BURST_DURATION)\
		.set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	announcement_tween.parallel().tween_property(announcement_glow_burst, "scale", Vector2(1.0, 1.0), GLOW_BURST_DURATION)\
		.set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	announcement_tween.tween_property(announcement_glow_burst, "modulate:a", 0.0, GLOW_FADE_DURATION)\
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	announcement_tween.tween_callback(func():
		announcement_glow_burst.visible = false
	)

	# Scanlines: primary + echo. Both sweep down and are immediately reset
	# to -1.0 (off-screen) so the line never lingers at the bottom edge.
	announcement_tween.parallel().tween_property(announcement_scanflash.material, "shader_parameter/progress", 1.0, SCANFLASH_DURATION)\
		.set_trans(Tween.TRANS_LINEAR)
	announcement_tween.parallel().tween_property(
		announcement_echo_scanflash.material, "shader_parameter/progress", 1.0, SCANFLASH_DURATION
	).set_trans(Tween.TRANS_LINEAR).set_delay(ECHO_SCANFLASH_DELAY)
	# Reset both scanflashes as soon as the echo finishes its sweep.
	announcement_tween.tween_callback(func():
		announcement_scanflash.material.set_shader_parameter("progress", -1.0)
		announcement_echo_scanflash.material.set_shader_parameter("progress", -1.0)
	).set_delay(ECHO_SCANFLASH_DELAY)

	# Title: slams in with overshoot → settles.
	announcement_tween.parallel().tween_property(announcement_title, "modulate:a", 1.0, TITLE_SLAM_DURATION)
	announcement_tween.parallel().tween_property(announcement_title, "scale", TITLE_OVERSHOOT_SCALE, TITLE_SLAM_DURATION)\
		.set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	announcement_tween.parallel().tween_property(announcement_title, "scale", Vector2.ONE, TITLE_SETTLE_DURATION)\
		.set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT).set_delay(TITLE_SLAM_DURATION)

	# Ghost: chromatic-aberration copy that drifts and fades.
	announcement_tween.parallel().tween_property(announcement_title_ghost, "self_modulate:a", GHOST_ALPHA_PEAK, 0.08)
	announcement_tween.parallel().tween_property(announcement_title_ghost, "self_modulate:a", 0.0, GHOST_DURATION).set_delay(0.08)
	announcement_tween.parallel().tween_property(announcement_title_ghost, "scale", Vector2.ONE, TITLE_SETTLE_DURATION)\
		.set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)
	announcement_tween.parallel().tween_method(_on_announce_ghost_offset, 0.0, 1.0, GHOST_DURATION)

	# Jitter: screen shake that decays to stillness.
	announcement_tween.parallel().tween_method(_on_announce_jitter, 0.0, 1.0, JITTER_DURATION)

	# Impact punch: the backdrop flares a touch darker the instant the title
	# lands, then settles back — gives the slam physical weight without
	# competing with the (already dark-red) glow burst.
	announcement_tween.parallel().tween_property(announcement_backdrop, "modulate:a", IMPACT_BACKDROP_PULSE, IMPACT_PULSE_IN)
	announcement_tween.parallel().tween_property(announcement_backdrop, "modulate:a", 0.55, IMPACT_PULSE_OUT)\
		.set_delay(IMPACT_PULSE_IN)

	# Accent lines: sweep outward from center.
	announcement_tween.parallel().tween_property(announcement_line_left, "scale:x", 1.0, LINE_SWEEP_DURATION)\
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT).set_delay(LINE_SWEEP_DELAY)
	announcement_tween.parallel().tween_property(announcement_line_right, "scale:x", 1.0, LINE_SWEEP_DURATION)\
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT).set_delay(LINE_SWEEP_DELAY)

	# Subtitle: types itself in letter by letter after the lines appear —
	# reads like the terminal writing its own header, and gives the eye a
	# second micro-beat after the slam.
	announcement_tween.parallel().tween_property(
		announcement_subtitle, "visible_characters",
		announcement_subtitle.text.length(),
		maxf(0.35, announcement_subtitle.text.length() / SUBTITLE_TYPE_SPEED)
	).set_delay(0.25)
	announcement_tween.parallel().tween_property(announcement_subtitle, "modulate:a", 1.0, 0.2)\
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT).set_delay(0.25)

	# Grain fades as the signal "locks in."
	announcement_tween.parallel().tween_property(announcement_vignette.material, "shader_parameter/grain", 0.0, 0.5)\
		.set_delay(0.2)

	# ═════════════════════════════════════════════════════════════════════
	# STAGE 4 — HOLD (living frame)
	# The card stays on screen but never freezes: the vignette intensity
	# "breathes" (projector flicker), the whole card creeps very slowly
	# toward the viewer (Ken Burns drift), and a soft chromatic ghost pulse
	# breaks through partway through — a brief "bad signal" beat that keeps
	# the frame uneasy in horror-appropriate fashion.
	# ═════════════════════════════════════════════════════════════════════
	announcement_tween.tween_method(_on_hold_vignette_pulse, 0.0, 1.0, ANNOUNCE_HOLD_DURATION)\
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

	# Creep zoom: pushes in on the card for exactly the hold's duration, so
	# the release is never delayed by it.
	announcement_tween.parallel().tween_property(
		announcement_shake_root, "scale",
		Vector2(HOLD_CREEP_SCALE, HOLD_CREEP_SCALE), ANNOUNCE_HOLD_DURATION
	).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

	# Mid-hold ghost pulse: the chromatic copy flickers back for a beat and
	# tears away again — timed to end inside the hold.
	var ghost_pulse_delay: float = ANNOUNCE_HOLD_DURATION * HOLD_GHOST_PULSE_AT
	announcement_tween.parallel().tween_property(announcement_title_ghost, "self_modulate:a", HOLD_GHOST_PULSE_ALPHA, HOLD_GHOST_PULSE_IN)\
		.set_delay(ghost_pulse_delay)
	announcement_tween.parallel().tween_property(announcement_title_ghost, "self_modulate:a", 0.0, HOLD_GHOST_PULSE_OUT)\
		.set_delay(ghost_pulse_delay + HOLD_GHOST_PULSE_IN)
	announcement_tween.parallel().tween_method(_on_announce_ghost_offset, 0.0, 1.0, HOLD_GHOST_PULSE_OUT)\
		.set_delay(ghost_pulse_delay)

	# ═════════════════════════════════════════════════════════════════════
	# STAGE 5 — RELEASE
	# Content lifts away first; the letterbox bars follow a beat later so
	# the exit reads as a deliberate sequence instead of a single cut. The
	# card-out sound bookends the opening whoosh.
	# ═════════════════════════════════════════════════════════════════════
	announcement_tween.tween_callback(func(): _play_sfx(sfx_card_out))

	announcement_tween.tween_property(announcement_letterbox_top, "offset_bottom", 0.0, RELEASE_DURATION)\
		.set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_IN).set_delay(RELEASE_BARS_DELAY)
	announcement_tween.parallel().tween_property(announcement_letterbox_bottom, "offset_top", 0.0, RELEASE_DURATION)\
		.set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_IN).set_delay(RELEASE_BARS_DELAY)
	announcement_tween.parallel().tween_property(announcement_title, "modulate:a", 0.0, RELEASE_DURATION)
	announcement_tween.parallel().tween_property(announcement_title, "scale", Vector2(1.04, 1.04), RELEASE_DURATION)\
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	announcement_tween.parallel().tween_property(announcement_kicker, "modulate:a", 0.0, RELEASE_DURATION * 0.7)
	announcement_tween.parallel().tween_property(announcement_subtitle, "modulate:a", 0.0, RELEASE_DURATION * 0.6)
	announcement_tween.parallel().tween_property(announcement_backdrop, "modulate:a", 0.0, RELEASE_DURATION)\
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	# Safety: ensure glow burst is hidden even if its fade tween was killed.
	announcement_tween.parallel().tween_callback(func():
		announcement_glow_burst.visible = false
	)
	announcement_tween.parallel().tween_property(announcement_line_left, "scale:x", 0.0, RELEASE_DURATION * 0.7)\
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	announcement_tween.parallel().tween_property(announcement_line_right, "scale:x", 0.0, RELEASE_DURATION * 0.7)\
		.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	announcement_tween.tween_property(announcement_vignette.material, "shader_parameter/intensity", 0.0, RELEASE_DURATION)\
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	announcement_tween.tween_callback(func():
		announcement.visible = false
		_reset_announcement_nodes()
	)


func _spaced_out(text: String) -> String:
	# Turns "NEW OBJECTIVE" into "N E W   O B J E C T I V E" for a wide,
	# cinematic letter-spaced kicker without needing a custom font feature.
	var out: String = ""
	for i in text.length():
		var ch: String = text[i]
		out += ch
		if i < text.length() - 1:
			out += ("   " if ch == " " else " ")
	return out


func _on_announce_jitter(progress: float) -> void:
	var strength: float = JITTER_STRENGTH * (1.0 - progress)
	announcement_shake_root.position = Vector2(
		randf_range(-strength, strength),
		randf_range(-strength, strength) * 0.4
	)


func _on_announce_ghost_offset(progress: float) -> void:
	# The ghost copy drifts away from the main title on a red/cyan-esque
	# axis and collapses back in as the jitter settles — a cheap stand-in
	# for chromatic aberration that reads great at cutscene speed.
	var strength: float = GHOST_MAX_OFFSET * (1.0 - progress)
	announcement_title_ghost.position = Vector2(strength, 0.0)


func _on_hold_vignette_pulse(progress: float) -> void:
	# Subtle vignette breathing during the hold phase so the frame doesn't
	# feel frozen — a tiny 3% oscillation that mimics film flicker.
	var pulse: float = DIM_TARGET + sin(progress * TAU * 2.7) * 0.03
	announcement_vignette.material.set_shader_parameter("intensity", pulse)


func _get_viewport_height() -> float:
	if is_instance_valid(announcement) and announcement.get_viewport():
		return announcement.get_viewport().get_visible_rect().size.y
	return 1080.0  # fallback


# ============================================================
#  PAUSE LAYOUT (objective presentation inside the pause menu)
# ============================================================

## Called by the pause menu when the game is paused. Parks the top-center
## HUD quietly, then (after a short beat so the swap reads as a sequence)
## fades in the pause-menu "CURRENT OBJECTIVE" card. Idempotent.
func enter_pause_layout() -> void:
	if _pause_layout_active:
		return
	_pause_layout_active = true

	# The announcement cutscene doesn't make sense over a pause menu.
	_cancel_announcement()

	# Park the HUD quietly (typewriter, glitch restores, breathing...).
	_hide_hud_for_pause()

	# Draw above the pause menu regardless of CanvasLayer tree order.
	_set_layer_above_pause_menu()

	var text: String = GameState.current_objective_text
	if text == "":
		# Nothing to present — stay paused-layout-active so any objective
		# that arrives while paused is still handled correctly.
		pause_layout.visible = false
		return

	_update_pause_label(text)
	_show_pause_card(PAUSE_CARD_ENTER_DELAY)


## Called by the pause menu when the game resumes (restore_hud = true), or
## when it exits to another scene (restore_hud = false).
func exit_pause_layout(restore_hud: bool = true) -> void:
	if not _pause_layout_active:
		return
	_pause_layout_active = false

	if restore_hud:
		_restore_hud_after_pause()

	if pause_layout_tween:
		pause_layout_tween.kill()

	if not pause_layout.visible:
		_restore_objective_layer()
		return

	_play_sfx(sfx_card_out)

	pause_layout_tween = create_tween().set_parallel(true)
	pause_layout_tween.tween_property(pause_layout, "modulate:a", 0.0, PAUSE_LAYOUT_FADE_OUT)\
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	pause_layout_tween.parallel().tween_property(pause_layout, "position:y", -8.0, PAUSE_LAYOUT_FADE_OUT)\
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	pause_layout_tween.parallel().tween_property(pause_card, "scale", Vector2(0.98, 0.98), PAUSE_LAYOUT_FADE_OUT)\
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	if pause_static:
		pause_layout_tween.parallel().tween_property(
			pause_static.material, "shader_parameter/alpha", 0.0, PAUSE_LAYOUT_FADE_OUT
		)
	pause_layout_tween.finished.connect(func():
		pause_layout.visible = false
		pause_layout.position = Vector2.ZERO
		pause_layout.modulate.a = 0.0
		pause_card.scale = Vector2.ONE
		_restore_objective_layer()
	)


func _handle_objective_changed_while_paused(text: String) -> void:
	# NOTE: _full_text is intentionally NOT updated here. On resume,
	# _restore_hud_after_pause() compares it against the current objective
	# to tell "unchanged while paused" apart from "changed while paused".
	if text == "":
		_fade_pause_card_out()
		return

	_update_pause_label(text)
	_show_pause_card()


func _show_pause_card(delay: float = 0.0) -> void:
	if pause_layout_tween:
		pause_layout_tween.kill()

	pause_card.pivot_offset = pause_card.size / 2.0

	# Only apply the "hidden start pose" if actually hidden; otherwise we
	# retarget from the current values (spam-safe, no blinking).
	if not pause_layout.visible:
		pause_layout.visible = true
		pause_layout.modulate.a = 0.0
		pause_layout.position.y = PAUSE_LAYOUT_SLIDE
		pause_card.scale = Vector2(0.97, 0.97)
		if pause_static:
			pause_static.material.set_shader_parameter("alpha", 0.0)
		_play_sfx(sfx_card_in)

	pause_layout_tween = create_tween().set_parallel(true)
	pause_layout_tween.tween_property(pause_layout, "modulate:a", 1.0, PAUSE_LAYOUT_FADE_IN)\
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT).set_delay(delay)
	pause_layout_tween.parallel().tween_property(pause_layout, "position:y", 0.0, PAUSE_LAYOUT_FADE_IN)\
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT).set_delay(delay)
	pause_layout_tween.parallel().tween_property(pause_card, "scale", Vector2.ONE, PAUSE_LAYOUT_FADE_IN)\
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT).set_delay(delay)
	if pause_static:
		pause_layout_tween.parallel().tween_property(
			pause_static.material, "shader_parameter/alpha", PAUSE_STATIC_ALPHA, PAUSE_LAYOUT_FADE_IN
		).set_delay(delay)


func _fade_pause_card_out() -> void:
	if pause_layout_tween:
		pause_layout_tween.kill()
	if not pause_layout.visible:
		return

	pause_layout_tween = create_tween()
	pause_layout_tween.tween_property(pause_layout, "modulate:a", 0.0, 0.15)\
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	pause_layout_tween.finished.connect(func():
		pause_layout.visible = false
		pause_layout.position = Vector2.ZERO
	)


func _update_pause_label(text: String) -> void:
	_fit_pause_label_font(text)
	pause_objective_label.text = text

	# Tiny signal-flicker so a mid-pause objective change is noticeable.
	if pause_label_tween:
		pause_label_tween.kill()
	pause_label_tween = create_tween()
	pause_label_tween.tween_property(pause_objective_label, "modulate:a", 0.35, 0.08)
	pause_label_tween.tween_property(pause_objective_label, "modulate:a", 1.0, 0.18)


func _fit_pause_label_font(text: String) -> void:
	var font: Font = pause_objective_label.get_theme_font("font")
	if font == null or text.is_empty():
		pause_objective_label.add_theme_font_size_override("font_size", PAUSE_BASE_FONT_SIZE)
		return

	var card_size: Vector2 = pause_card.size
	var max_width: float = card_size.x - (PAUSE_CARD_MARGIN_X * 2.0)
	var max_height: float = (
		card_size.y
		- (PAUSE_CARD_MARGIN_Y * 2.0)
		- PAUSE_HEADER_HEIGHT
		- PAUSE_VBOX_SEPARATION
	)
	if max_width <= 0.0 or max_height <= 0.0:
		pause_objective_label.add_theme_font_size_override("font_size", PAUSE_BASE_FONT_SIZE)
		return

	var font_size: int = PAUSE_BASE_FONT_SIZE
	while font_size > PAUSE_MIN_FONT_SIZE:
		var text_size: Vector2 = font.get_multiline_string_size(
			text, HORIZONTAL_ALIGNMENT_CENTER, max_width, font_size
		)
		if text_size.y <= max_height:
			break
		font_size -= 2

	pause_objective_label.add_theme_font_size_override("font_size", font_size)


func _hide_hud_for_pause() -> void:
	if type_tween:
		type_tween.kill()
	if font_tween:
		font_tween.kill()
	if visibility_tween:
		visibility_tween.kill()
	if idle_tween:
		idle_tween.kill()
	is_typing = false
	_hide_cursor()
	_stop_border_pulse()
	_glitch_until_msec = 0

	# Snap the label back to the clean full text so no glitch char lingers.
	if is_instance_valid(objective_label):
		objective_label.text = _full_text

	if not root.visible:
		return

	# Quick, quiet fade (from current state). Runs while paused because
	# this node is PROCESS_MODE_ALWAYS.
	# NOTE: sting_tween is deliberately NOT killed — complete_objective()
	# awaits its natural finish; killing it would strand that coroutine.
	visibility_tween = create_tween()
	visibility_tween.tween_property(root, "modulate:a", 0.0, HUD_HIDE_FOR_PAUSE)\
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	visibility_tween.finished.connect(func():
		root.visible = false
		_is_hiding = false
	)


func _restore_hud_after_pause() -> void:
	var text: String = GameState.current_objective_text
	if text == "":
		return

	if _full_text == text:
		# Same objective as before the pause: bring the HUD back calmly,
		# full text instantly visible — no re-typing, no cutscene.
		objective_label.text = _full_text
		objective_label.visible_characters = -1
		is_typing = false
		_show_objective_animated(false, HUD_RESTORE_DELAY)
	else:
		# The objective changed while paused — run the normal flow so a
		# never-announced objective still gets its cinematic card.
		_on_objective_changed(text)


# ============================================================
#  SCENE TRANSITION VISIBILITY
# ============================================================
# While a TransitionScreen fade is in flight (door/zone transitions) the
# objective HUD hides behind the fade and only returns once the new scene
# has fully faded in. The HUD never pops mid-fade or mid-swap.

func _on_transition_started() -> void:
	# The pause layout owns the screen while paused — never fight it.
	# (Transitions block pausing, so this is belt-and-suspenders.)
	if _pause_layout_active:
		return

	# Only remember to restore later if the HUD was actually visible —
	# an already-hidden HUD (no objective, or just completed) stays hidden.
	_hidden_for_transition = root.visible
	if not _hidden_for_transition:
		return

	# The standard animated hide: cancels a mid-play announcement cutscene
	# (its seen-marker was already recorded, so it never replays), kills
	# typewriter/idle tweens, and fades the whole HUD out quickly — well
	# inside the 0.8 s fade-to-black that covers it.
	_hide_objective_animated()


func _on_transition_ended() -> void:
	if not _hidden_for_transition:
		return
	_hidden_for_transition = false

	var text: String = GameState.current_objective_text
	if text == "":
		return

	if _full_text == text:
		# Same objective as before the transition: bring the HUD back
		# calmly, full text instantly visible — no re-typing, no cutscene.
		objective_label.text = _full_text
		objective_label.visible_characters = -1
		is_typing = false
		_show_objective_animated(false, HUD_RESTORE_AFTER_TRANSITION_DELAY)
	else:
		# The objective changed during the transition — run the normal flow
		# so a never-announced objective still gets its cinematic card.
		_on_objective_changed(text)


func _force_clear_pause_layout() -> void:
	# Instant, animation-free teardown (scene changed under us).
	_pause_layout_active = false
	if pause_layout_tween:
		pause_layout_tween.kill()
	if is_instance_valid(pause_layout):
		pause_layout.visible = false
		pause_layout.position = Vector2.ZERO
		pause_layout.modulate.a = 0.0
	if is_instance_valid(pause_card):
		pause_card.scale = Vector2.ONE
	_restore_objective_layer()


func _set_layer_above_pause_menu() -> void:
	if _objective_layer_backup == -1:
		_objective_layer_backup = layer
	layer = PAUSE_LAYER


func _restore_objective_layer() -> void:
	if _objective_layer_backup != -1:
		layer = _objective_layer_backup
		_objective_layer_backup = -1


# Public helpers (used by other scripts)
func show_objective(text: String) -> void:
	GameState.set_objective_text(text)


func complete_objective(completed_text: String = "") -> void:
	if type_tween:
		type_tween.kill()
	is_typing = false
	_hide_cursor()
	_stop_border_pulse()
	_glitch_until_msec = 0

	if completed_text != "":
		_full_text = completed_text
		objective_label.text = completed_text
		objective_label.visible_characters = -1

	# NOTE: we deliberately do NOT clear the seen-marker here. The cinematic
	# plays at most once per unique objective text per save.
	var text_at_sting_start: String = GameState.current_objective_text

	# Heartbeat-pulse sting, then dismiss.
	await _play_completion_sting()

	# A NEW objective may have arrived while the sting was playing —
	# if so, leave it alone (it already re-showed itself).
	if GameState.current_objective_text == text_at_sting_start:
		_hide_objective_animated()
		GameState.set_objective_text("")


func hide_objective() -> void:
	_hide_objective_animated()
