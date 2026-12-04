extends CanvasLayer
class_name InteractionPromptList
# =============================================================================
# InteractionPromptList
#
# Red Dead Redemption 2-style option list for interactables.
#
# Bottom-right of the screen, right-aligned, top to bottom:
#
#     LEAVE            [1]   <- one row per choice: the label, then its number key
#     STAY             [2]
#     ---------------------  <- divider, exactly as wide as the list
#     DOOR                   <- the thing you are standing next to
#
# How this differs from InteractionChoiceUI, on purpose:
#   * No dialogue box, no typewriter, no mouse. RDR2's model is "the options are
#     simply on screen while you stand here", not "open a menu".
#   * Nothing is locked. The player keeps walking, and walking out of the
#     interactable's range fades the list away instead of forcing a choice
#     (Door.gd drives show/hide from the interaction Area2D).
#   * Choices are picked with the number keys 1..9, which can never collide with
#     WASD / E / Esc, and a player's hands are not on the number row while moving.
#   * The pressed key lights up (see _press()), because a number key gives no
#     physical feedback the way a mouse click or a gamepad button does.
# =============================================================================

## Emitted when the player picks an option. `index` is 0-based, matching the
## order of the choices array the list was filled with.
signal choice_selected(index: int, text: String)

const FONT: FontFile = preload("res://Assets/fonts/Qager-zrlmw.ttf")

const OPTION_FONT_SIZE := 30
const KEY_FONT_SIZE := 24
const KEY_BOX_SIZE := 40.0
const KEY_GAP := 14.0

const TEXT_COLOR := Color(0.95, 0.92, 0.88, 1.0)
const OUTLINE_COLOR := Color(0.03, 0.02, 0.02, 0.9)
const OUTLINE_SIZE := 7

# Key cap: dark cap, light digit - the same reading as RDR2's button glyphs.
const KEY_BG := Color(0.05, 0.04, 0.04, 0.85)
const KEY_BORDER := Color(0.88, 0.85, 0.81, 0.7)
# Pressed: the cap inverts, and the option's label goes pure white. Inverted
# rather than merely brighter so it still reads instantly against the dark cap.
const KEY_BG_PRESSED := Color(0.93, 0.90, 0.86, 0.95)
const KEY_BORDER_PRESSED := Color(1.0, 1.0, 1.0, 1.0)
const KEY_DIGIT_PRESSED := Color(0.08, 0.07, 0.06, 1.0)
const OPTION_COLOR_PRESSED := Color(1.0, 1.0, 1.0, 1.0)

## Scale the pressed cap pops to. The invert on its own is easy to miss at cap
## size against a busy background; the pop is what makes a press unmissable.
const KEY_PRESS_POP := 1.18
const KEY_PRESS_POP_SEC := 0.16

## How long a pressed key stays lit before its option fires. The "confirm" option
## immediately fades the screen and teleports, so without this beat the highlight
## would never be visible at all.
const PRESS_FEEDBACK_SEC := 0.14

const FADE_IN_SEC := 0.20
const FADE_OUT_SEC := 0.15
const SLIDE_PX := 28.0

@onready var _root: Control = $Root
@onready var _block: Control = $Root/Block
@onready var _options: VBoxContainer = $Root/Block/Options
@onready var _target_label: Label = $Root/Block/TargetLabel

var _choices: Array[String] = []
var _key_boxes: Array[PanelContainer] = []
var _key_labels: Array[Label] = []
var _option_labels: Array[Label] = []
var _tween: Tween = null
var _press_locked := false


func _ready() -> void:
	_root.modulate.a = 0.0
	_root.visible = false


## Fills the list in and fades it in. Re-usable: calling it while the list is
## already up just re-fills it, so there is no flicker on re-entry.
func show_choices(choices: Array[String], target_name: String) -> void:
	_choices = choices.duplicate()
	_press_locked = false
	_rebuild_rows()
	_target_label.text = target_name.to_upper()
	_fit_block_width()
	_root.visible = true
	_animate(1.0)


## Fades out and stops listening for keys immediately (choices are cleared before
## the fade, so a key pressed during the fade-away cannot fire a stale option).
func hide_prompt() -> void:
	if _choices.is_empty() and not _root.visible:
		return
	_choices.clear()
	_animate(0.0)


func is_showing() -> bool:
	return _root.visible and _root.modulate.a > 0.01


# =============================================================================
# INPUT
# =============================================================================

func _unhandled_input(event: InputEvent) -> void:
	if _choices.is_empty() or not _root.visible or _press_locked:
		return
	var key_event := event as InputEventKey
	if key_event == null or not key_event.pressed or key_event.echo:
		return
	var index := _choice_index_for_key(key_event)
	if index < 0:
		return
	get_viewport().set_input_as_handled()
	_press(index)


## Lights the pressed key, holds it for a beat so the press is actually seen, then
## fires the option.
func _press(index: int) -> void:
	if _press_locked or index < 0 or index >= _choices.size():
		return
	_press_locked = true
	_highlight(index)
	AudioManager.play_ui_click()

	await get_tree().create_timer(PRESS_FEEDBACK_SEC).timeout

	# The list may have been hidden during the beat (walked away, door
	# transition): _choices is cleared by hide_prompt(), so this also serves as
	# the "was it cancelled?" check.
	if index < _choices.size():
		choice_selected.emit(index, _choices[index])


func _highlight(index: int) -> void:
	if index >= _key_boxes.size():
		return
	_key_boxes[index].add_theme_stylebox_override("panel", _make_key_style(true))
	if index < _key_labels.size():
		_key_labels[index].add_theme_color_override("font_color", KEY_DIGIT_PRESSED)
		# Outline in the cap's own colour while pressed: the normal dark outline
		# would rim the now-dark digit against the now-light cap and muddy it.
		_key_labels[index].add_theme_color_override("font_outline_color", KEY_BG_PRESSED)
	if index < _option_labels.size():
		_option_labels[index].add_theme_color_override("font_color", OPTION_COLOR_PRESSED)
	_pop_key_cap(_key_boxes[index])


func _pop_key_cap(box: PanelContainer) -> void:
	box.pivot_offset = box.size * 0.5
	var pop := create_tween()
	pop.tween_property(box, "scale", Vector2.ONE * KEY_PRESS_POP, KEY_PRESS_POP_SEC * 0.35) \
		.set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)
	pop.tween_property(box, "scale", Vector2.ONE, KEY_PRESS_POP_SEC) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


## The number row 1..9 and the numpad equivalents map to choices 0..8. A digit
## beyond the number of choices is ignored rather than clamped, so a stray key
## can never pick the wrong option.
##
## Physical keycode is preferred (the intent is the physical 1..9 row, matching
## how the project maps WASD), with the logical keycode as a fallback for
## synthetic events and non-QWERTY layouts.
func _choice_index_for_key(key_event: InputEventKey) -> int:
	var digit := _digit_from_keycode(key_event.physical_keycode)
	if digit < 1:
		digit = _digit_from_keycode(key_event.keycode)
	if digit < 1 or digit > _choices.size():
		return -1
	return digit - 1


func _digit_from_keycode(code: Key) -> int:
	if code >= KEY_1 and code <= KEY_9:
		return int(code) - int(KEY_1) + 1
	if code >= KEY_KP_1 and code <= KEY_KP_9:
		return int(code) - int(KEY_KP_1) + 1
	return -1


# =============================================================================
# CONSTRUCTION
# =============================================================================

func _rebuild_rows() -> void:
	for child in _options.get_children():
		_options.remove_child(child)
		child.queue_free()
	_key_boxes.clear()
	_key_labels.clear()
	_option_labels.clear()

	for i in _choices.size():
		_options.add_child(_make_row(i))


func _make_row(index: int) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_END
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", int(KEY_GAP))

	# Choice label: expands so it is pushed to the right, the key cap sits after
	# it - the same order as the button glyphs in RDR2's prompt.
	var name_label := Label.new()
	name_label.text = _choices[index].to_upper()
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_apply_text_style(name_label, OPTION_FONT_SIZE)
	row.add_child(name_label)
	_option_labels.append(name_label)

	var key_box := PanelContainer.new()
	key_box.custom_minimum_size = Vector2(KEY_BOX_SIZE, KEY_BOX_SIZE)
	key_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	key_box.add_theme_stylebox_override("panel", _make_key_style(false))

	var key_label := Label.new()
	key_label.text = str(index + 1)
	key_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	key_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	key_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_apply_text_style(key_label, KEY_FONT_SIZE)
	key_box.add_child(key_label)
	row.add_child(key_box)

	_key_boxes.append(key_box)
	_key_labels.append(key_label)
	return row


## The divider spans the whole list, so the list has to be exactly as wide as its
## widest row - otherwise the line runs out well past the text, which is what made
## the layout look wrong next to the reference. Measured from the font rather than
## read off the nodes, because freshly created Controls only get their real size
## after a layout pass.
func _fit_block_width() -> void:
	var widest := _measure(FONT, _target_label.text, _target_label.get_theme_font_size("font_size"))
	for choice in _choices:
		var row_width := _measure(FONT, choice.to_upper(), OPTION_FONT_SIZE) + KEY_GAP + KEY_BOX_SIZE
		widest = maxf(widest, row_width)
	_block.offset_left = _block.offset_right - ceilf(widest)


func _measure(font: Font, text: String, font_size: int) -> float:
	if text.is_empty():
		return 0.0
	return font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x


func _apply_text_style(label: Label, font_size: int) -> void:
	label.add_theme_font_override("font", FONT)
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", TEXT_COLOR)
	# Outline rather than a background panel: the prompt has to stay readable
	# over bright and dark parts of the world equally, like the reference.
	label.add_theme_color_override("font_outline_color", OUTLINE_COLOR)
	label.add_theme_constant_override("outline_size", OUTLINE_SIZE)


func _make_key_style(pressed: bool) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = KEY_BG_PRESSED if pressed else KEY_BG
	style.border_color = KEY_BORDER_PRESSED if pressed else KEY_BORDER
	style.set_border_width_all(2)
	style.set_corner_radius_all(3)
	return style


# =============================================================================
# ANIMATION
# =============================================================================

func _animate(to_alpha: float) -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()

	var showing := to_alpha > 0.5
	var duration := FADE_IN_SEC if showing else FADE_OUT_SEC

	_tween = create_tween().set_parallel(true)
	_tween.tween_property(_root, "modulate:a", to_alpha, duration)
	if showing:
		# Drifts in from the right, so it reads as sliding into the corner.
		_root.position.x = SLIDE_PX
		_tween.tween_property(_root, "position:x", 0.0, duration) \
			.set_trans(Tween.TRANS_QUINT).set_ease(Tween.EASE_OUT)
	else:
		_tween.tween_property(_root, "position:x", SLIDE_PX * 0.4, duration) \
			.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)

	# Parallel tween: only the callback is sequential, so it runs once the fade
	# has finished. Hiding the node afterwards keeps it out of the draw list.
	_tween.chain().tween_callback(
		func() -> void:
			if not showing:
				_root.visible = false
	)
