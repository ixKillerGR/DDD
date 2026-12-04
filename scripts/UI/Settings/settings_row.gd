class_name SettingsRow
extends SettingsButton

## One Village-style settings row: a muted label on the left, and a value
## centered in a right-hand column flanked by "‹" / "›" arrows, with the
## thin fading divider authored underneath in the panel scene.
##
## Interaction contract:
##   - Keyboard/gamepad: Up/Down moves between rows (wired by SettingsPanel),
##     Left/Right steps the value (routed through the invisible focus
##     catchers below), Enter accepts the row (cycles CHOICE values).
##   - Mouse: the arrows click-step, the volume bar drags/scrubs, and a
##     CHOICE row cycles forward when clicked anywhere.
##   - Programmatic refreshes go through set_value_no_signal() and never
##     emit the committed signals (state refreshes are not player edits).

enum Mode {
	VOLUME,
	CHOICE,
}

## Emitted when the player changes the volume (arrows, bar drag, scrub).
signal volume_committed(value: float)
## Emitted when the player picks a CHOICE option. The payload is the
## option's stable id — never its list position.
signal choice_committed(id: int)

@export var row_label := ""
@export var mode: Mode = Mode.CHOICE
## CHOICE rows only: [{ "id": <stable value int>, "text": "<label>" }, ...].
## The id IS the setting value; list positions are never persisted.
@export var options: Array[Dictionary] = []
## VOLUME rows only: the value step (0.05 = 5% increments).
@export var step := 0.05

const VOLUME_MIN := 0.0
const VOLUME_MAX := 1.0
const ROW_HEIGHT := 46.0
const CONTENT_MARGIN := 18.0
const VALUE_LABEL_WIDTH := 150.0
const ARROW_WIDTH := 30.0
const VOLUME_BAR_WIDTH := 170.0
const LABEL_FONT_SIZE := 19
const VALUE_FONT_SIZE := 19
const ARROW_FONT_SIZE := 18
const ARROW_DIM_MODULATE := 0.35
const ARROW_TWEEN_TIME := 0.12
## VCR OSD Mono font used for settings rows
const FONT_WEIGHT_REGULAR := 400.0
const FONT_WEIGHT_MEDIUM := 500.0
const BASE_FONT := preload(
	"res://Assets/fonts/VCR_OSD_MONO_1.001.ttf"
)

# Font variations are shared by every row (built once, lazily).
static var _font_regular: FontVariation
static var _font_medium: FontVariation

var _label: Label
var _value_label: Label
var _left_arrow: Button
var _right_arrow: Button
var _volume_bar: VolumeBar
var _left_catcher: FocusCatcher
var _right_catcher: FocusCatcher
var _arrow_tween: Tween
var _volume := 1.0
var _choice_index := 0


func _build_content() -> void:
	custom_minimum_size.y = ROW_HEIGHT

	# The native Button body must be fully transparent; the shared
	# highlight overlay from SettingsButton provides all visuals.
	for state_name in [
		&"normal",
		&"hover",
		&"pressed",
		&"focus",
		&"disabled",
		&"hover_pressed",
	]:
		add_theme_stylebox_override(state_name, _get_empty_stylebox())

	var content := HBoxContainer.new()
	content.name = "Content"
	content.set_anchors_preset(Control.PRESET_FULL_RECT)
	content.offset_left = CONTENT_MARGIN
	content.offset_right = -CONTENT_MARGIN
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(content)

	_label = Label.new()
	_label.name = "RowLabel"
	_label.text = row_label
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.add_theme_font_override(&"font", _get_font(FONT_WEIGHT_REGULAR))
	_label.add_theme_font_size_override(&"font_size", LABEL_FONT_SIZE)
	_label.add_theme_color_override(&"font_color", FONT_COLOR)
	content.add_child(_label)

	# Focused rows read brighter, like the reference menu's focused row.
	focus_entered.connect(func() -> void:
		_label.add_theme_color_override(&"font_color", FONT_COLOR_BRIGHT))
	focus_exited.connect(func() -> void:
		_label.add_theme_color_override(&"font_color", FONT_COLOR))

	# Mouse hover feedback for the row body. The arrows request it
	# themselves (they occlude the row); the volume bar deliberately never
	# does - see the bar's construction below.
	mouse_entered.connect(_play_hover_sound)

	var spacer := Control.new()
	spacer.name = "Spacer"
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(spacer)

	if mode == Mode.VOLUME:
		_volume_bar = VolumeBar.new()
		_volume_bar.name = "VolumeBar"
		_volume_bar.custom_minimum_size = Vector2(VOLUME_BAR_WIDTH, 0.0)
		_volume_bar.value_changed.connect(_on_volume_bar_changed)
		# Deliberately NO hover blip on the bar itself: a slider is a drag
		# control, not a menu button. Entries onto it stay silent, and while
		# it is being dragged _play_hover_sound() stays silent too.
		content.add_child(_volume_bar)

	_left_arrow = _make_arrow("LeftArrow", -1)
	content.add_child(_left_arrow)

	_value_label = Label.new()
	_value_label.name = "ValueLabel"
	_value_label.custom_minimum_size = Vector2(VALUE_LABEL_WIDTH, 0.0)
	_value_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_value_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_value_label.add_theme_font_override(&"font", _get_font(FONT_WEIGHT_REGULAR))
	_value_label.add_theme_font_size_override(&"font_size", VALUE_FONT_SIZE)
	_value_label.add_theme_color_override(&"font_color", FONT_COLOR_BRIGHT)
	content.add_child(_value_label)

	_right_arrow = _make_arrow("RightArrow", 1)
	content.add_child(_right_arrow)

	# Enter/click on a CHOICE row cycles forward. VOLUME rows deliberately
	# have no accept action (the bar and arrows own the value).
	if mode == Mode.CHOICE:
		pressed.connect(_on_row_pressed)

	# Left/Right on the focused row must step the value instead of moving
	# focus. The engine's native ui_left/ui_right focus moves are routed to
	# invisible catchers that step the value and immediately bounce focus
	# back to the row (see FocusCatcher below).
	_left_catcher = FocusCatcher.new()
	_left_catcher.name = "LeftCatcher"
	_left_catcher.direction = -1
	_left_catcher.step_requested.connect(_on_catcher_step)
	add_child(_left_catcher)

	_right_catcher = FocusCatcher.new()
	_right_catcher.name = "RightCatcher"
	_right_catcher.direction = 1
	_right_catcher.step_requested.connect(_on_catcher_step)
	add_child(_right_catcher)

	focus_neighbor_left = get_path_to(_left_catcher)
	focus_neighbor_right = get_path_to(_right_catcher)

	_refresh_value_display()
	_refresh_arrow_states(true)


# ============================================================
# VALUE API (player edits vs. programmatic refreshes)
# ============================================================

## Player-driven step from the arrows, Enter/click, or keyboard Left/Right.
## Clamps at both ends (never wraps) and emits the committed signal only
## when the value actually changed.
func step_value(direction: int) -> void:
	if mode == Mode.VOLUME:
		var target := clampf(_volume + float(direction) * step, VOLUME_MIN, VOLUME_MAX)
		target = snappedf(target, step)
		if is_equal_approx(target, _volume):
			_refresh_arrow_states(false)
			return
		_volume = target
		_sync_volume_bar()
		_refresh_value_display()
		_refresh_arrow_states(false)
		volume_committed.emit(_volume)
		return

	var target_index := clampi(_choice_index + direction, 0, maxi(options.size() - 1, 0))
	if target_index == _choice_index:
		_refresh_arrow_states(false)
		return
	_choice_index = target_index
	_refresh_value_display()
	_refresh_arrow_states(false)
	choice_committed.emit(_get_choice_id())


## Programmatic state refresh: updates the row silently — never emits a
## committed signal, so loading settings can never mark them as modified.
func set_value_no_signal(value: float) -> void:
	if mode == Mode.VOLUME:
		_volume = clampf(value, VOLUME_MIN, VOLUME_MAX)
		_sync_volume_bar()
	else:
		var id := int(round(value))
		var index := _find_choice_index(id)
		if index < 0:
			push_warning(
				"SettingsRow: No option with id " + str(id) + " ('" + row_label + "')."
			)
			return
		_choice_index = index
	_refresh_value_display()
	_refresh_arrow_states(true)


## Current value: the raw float for VOLUME rows, the option's stable id
## (as float) for CHOICE rows.
func get_value() -> float:
	if mode == Mode.VOLUME:
		return _volume
	return float(_get_choice_id())


func get_choice_id() -> int:
	return _get_choice_id()


# ============================================================
# INTERNALS
# ============================================================

func _get_choice_id() -> int:
	if options.is_empty():
		return -1
	return int(options[_choice_index].get("id", -1))


func _find_choice_index(id: int) -> int:
	for i in options.size():
		if int(options[i].get("id", -1)) == id:
			return i
	return -1


func _refresh_value_display() -> void:
	if mode == Mode.VOLUME:
		_value_label.text = "%d%%" % int(round(_volume * 100.0))
	else:
		_value_label.text = str(options[_choice_index].get("text", ""))


func _sync_volume_bar() -> void:
	if _volume_bar:
		_volume_bar.set_value_no_signal(_volume)


func _refresh_arrow_states(instant := false) -> void:
	var at_left := false
	var at_right := false
	if mode == Mode.VOLUME:
		at_left = _volume <= VOLUME_MIN + 0.0001
		at_right = _volume >= VOLUME_MAX - 0.0001
	else:
		at_left = _choice_index <= 0
		at_right = _choice_index >= options.size() - 1

	# Arrows at a bound are dimmed and disabled: clicking them does nothing
	# and they visually drop out of the row.
	_left_arrow.disabled = at_left
	_right_arrow.disabled = at_right

	var left_alpha := ARROW_DIM_MODULATE if at_left else 1.0
	var right_alpha := ARROW_DIM_MODULATE if at_right else 1.0

	if instant:
		if _arrow_tween and _arrow_tween.is_valid():
			_arrow_tween.kill()
		_left_arrow.modulate.a = left_alpha
		_right_arrow.modulate.a = right_alpha
		return

	if _arrow_tween and _arrow_tween.is_valid():
		_arrow_tween.kill()

	_arrow_tween = create_tween().set_parallel(true)
	_arrow_tween.tween_property(_left_arrow, "modulate:a", left_alpha, ARROW_TWEEN_TIME)\
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_arrow_tween.tween_property(_right_arrow, "modulate:a", right_alpha, ARROW_TWEEN_TIME)\
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


func _make_arrow(arrow_name: String, direction: int) -> Button:
	var arrow := Button.new()
	arrow.name = arrow_name
	arrow.text = "‹" if direction < 0 else "›"
	arrow.flat = true
	arrow.focus_mode = Control.FOCUS_NONE
	arrow.custom_minimum_size = Vector2(ARROW_WIDTH, 0.0)
	for state_name in [
		&"normal",
		&"hover",
		&"pressed",
		&"focus",
		&"disabled",
		&"hover_pressed",
	]:
		arrow.add_theme_stylebox_override(state_name, _get_empty_stylebox())
	arrow.add_theme_font_override(&"font", _get_font(FONT_WEIGHT_MEDIUM))
	arrow.add_theme_font_size_override(&"font_size", ARROW_FONT_SIZE)
	for color_name in [
		&"font_color",
		&"font_hover_color",
		&"font_pressed_color",
		&"font_focus_color",
		&"font_disabled_color",
	]:
		arrow.add_theme_color_override(color_name, FONT_COLOR_BRIGHT)
	arrow.mouse_entered.connect(_play_hover_sound)
	arrow.pressed.connect(func() -> void:
		AudioManager.play_ui_click()
		step_value(direction))
	return arrow


func _on_row_pressed() -> void:
	AudioManager.play_ui_click()
	step_value(1)


## Overrides the shared hover blip: while the hover gate is down (panel
## opening under a resting cursor) every row-part hover stays silent, and
## while the volume bar is being dragged (the pointer can stray onto the row
## or an arrow mid-drag) using the slider must stay silent too. Ordinary
## row/arrow hovers are unaffected.
func _play_hover_sound() -> void:
	if not hover_enabled:
		return
	if _volume_bar != null and _volume_bar._dragging:
		return
	super()


func _on_catcher_step(direction: int) -> void:
	step_value(direction)
	if not has_focus():
		grab_focus()


func _on_volume_bar_changed(value: float) -> void:
	_volume = snappedf(clampf(value, VOLUME_MIN, VOLUME_MAX), step)
	_refresh_value_display()
	_refresh_arrow_states(false)
	volume_committed.emit(_volume)


static func _get_font(weight: float) -> FontVariation:
	var cache := _font_medium if weight > FONT_WEIGHT_REGULAR else _font_regular
	if cache == null:
		cache = FontVariation.new()
		cache.base_font = BASE_FONT
		cache.variation_opentype = {2003265652: weight}
		if weight > FONT_WEIGHT_REGULAR:
			_font_medium = cache
		else:
			_font_regular = cache
	return cache


# ============================================================
# INNER CONTROL CLASSES
# ============================================================

## Invisible focus sink. The row routes its ui_left/ui_right focus moves
## here; when one gains focus it reports the step and the row immediately
## takes focus back. This turns the engine's native left/right focus
## navigation into value stepping without overriding native Button input.
class FocusCatcher extends Control:

	signal step_requested(direction: int)

	var direction := 0

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		focus_mode = Control.FOCUS_ALL

	func _ready() -> void:
		focus_entered.connect(_on_focus_entered)

	func _on_focus_entered() -> void:
		step_requested.emit(direction)


## Minimal Village-style volume bar: a 2px muted track with a blood-red
## fill, while the whole control is a generous drag/scrub hit area. Built
## from two ColorRects instead of an HSlider because the native slider's
## grabber icon cannot be styled away.
class VolumeBar extends Control:

	signal value_changed(value: float)

	const TRACK_COLOR := Color(1, 1, 1, 0.12)
	const FILL_COLOR := Color(0.78, 0.2, 0.17, 0.95)
	const EDGE_INSET := 22.0

	var _ratio := 1.0
	var _dragging := false
	var _track: ColorRect
	var _fill: ColorRect

	func _init() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP
		mouse_default_cursor_shape = Control.CURSOR_HSIZE

	func _ready() -> void:
		_track = ColorRect.new()
		_track.name = "Track"
		_track.color = TRACK_COLOR
		_apply_vertical_anchors(_track, 0.0, 1.0)
		add_child(_track)

		_fill = ColorRect.new()
		_fill.name = "Fill"
		_fill.color = FILL_COLOR
		_apply_vertical_anchors(_fill, 0.0, _ratio)
		add_child(_fill)

	func set_value_no_signal(value: float) -> void:
		_ratio = clampf(value, 0.0, 1.0)
		_apply_ratio()

	func _apply_ratio() -> void:
		if _fill:
			_fill.anchor_right = _ratio
			_fill.offset_right = 0.0

	func _apply_vertical_anchors(rect: ColorRect, left: float, right: float) -> void:
		rect.anchor_left = left
		rect.anchor_right = right
		rect.anchor_top = 0.0
		rect.anchor_bottom = 1.0
		rect.offset_left = 0.0
		rect.offset_right = 0.0
		rect.offset_top = EDGE_INSET
		rect.offset_bottom = -EDGE_INSET

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
			_dragging = event.pressed
			if event.pressed:
				_set_ratio_from(event.position.x)
			accept_event()
		elif event is InputEventMouseMotion and _dragging:
			_set_ratio_from(event.position.x)
			accept_event()

	func _set_ratio_from(local_x: float) -> void:
		if size.x <= 0.0:
			return
		var new_ratio := clampf(local_x / size.x, 0.0, 1.0)
		if is_equal_approx(new_ratio, _ratio):
			return
		_ratio = new_ratio
		_apply_ratio()
		value_changed.emit(_ratio)
