class_name PauseMenuButton
extends Button

## Centered-menu counterpart of SettingsButton, used by the pause menu only.
##
## The Settings panel keeps the left-aligned Village highlight (a fill fading
## left-to-right with one red line on the leading edge). Around centered text
## that shape reads lopsided, so this style is horizontally SYMMETRIC instead:
## a translucent bar — with 1px hairlines along its top and bottom edges —
## that fades out toward both ends identically, plus two mirrored red markers,
## one on each side of the label.
##
## The highlight is drawn by an inner Control kept behind the button's own
## rendering (`show_behind_parent`), the same technique SettingsButton uses,
## so the translucent bar can never wash over the text. All gradients are
## built from per-vertex colors on draw_polygon quads — deliberately no
## GradientTexture2D anywhere near this button, so no banding can appear.
##
## One float (`_highlight`, 0..1) drives the whole highlight; focus changes
## tween it, and a held button scales only the bar's alpha.

## Blood-red accent shared with the rest of the menu UI.
const ACCENT_COLOR := Color(0.78, 0.2, 0.17)

## Fade-in when the button gains focus, fade-out when it loses focus.
const HIGHLIGHT_IN_TIME := 0.12
const HIGHLIGHT_OUT_TIME := 0.18

## Alpha of the bar over its flat middle section.
const BAR_MID_ALPHA := 0.10
## Fraction of the width each symmetric fade of the bar/hairlines covers.
const BAR_FADE_STOP := 0.25
## Alpha of the top/bottom hairlines at their brightest point.
const LINE_MID_ALPHA := 0.18
## While the button is held down, the bar brightens by this factor.
const PRESSED_BAR_MULTIPLIER := 1.4

## Highlight level while only hovered (focus uses the full 1.0). Hover shows
## the bare bar; the red selection markers stay exclusive to focus.
const HOVER_HIGHLIGHT := 0.5

## The mirrored red markers: short vertical dashes this far outside the
## measured text box, so they can never touch or overlap the label.
const MARKER_GAP := 18.0
const MARKER_SIZE := Vector2(2.0, 14.0)

var _highlight := 0.0
var _highlight_tween: Tween
var _highlight_draw: _SymmetricHighlight
var _hovered := false

static var _empty_stylebox: StyleBoxEmpty


func _ready() -> void:
	focus_mode = Control.FOCUS_ALL
	mouse_filter = Control.MOUSE_FILTER_STOP
	flat = true
	_clear_native_styleboxes()

	_highlight_draw = _SymmetricHighlight.new()
	_highlight_draw.name = "Highlight"
	_highlight_draw.button = self
	_highlight_draw.set_anchors_preset(Control.PRESET_FULL_RECT)
	_highlight_draw.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Behind the button's own drawing, so the label always stays crisp on
	# top of the translucent bar.
	_highlight_draw.show_behind_parent = true
	add_child(_highlight_draw)
	_highlight_draw.resized.connect(_highlight_draw.queue_redraw)

	focus_entered.connect(_refresh_highlight)
	focus_exited.connect(_refresh_highlight)
	mouse_entered.connect(_on_hover_changed)
	mouse_exited.connect(_on_hover_changed)
	button_down.connect(_request_redraw)
	button_up.connect(_request_redraw)
	_highlight = 0.0


## Hover is presentation only: it never grabs focus. Focus (TAB/keyboard) is
## the actual selection and keeps the full highlight plus the red markers; a
## mere mouse hover shows the bare bar.
func _on_hover_changed() -> void:
	_hovered = is_hovered()
	_refresh_highlight()


## Tweens the highlight toward its focus/hover state. Never awaited — a
## killed tween is simply replaced, the same interruptible pattern as the
## rest of the menu code. Runs while the tree is paused because the pause
## menu (and therefore this button) is PROCESS_MODE_ALWAYS.
func _refresh_highlight() -> void:
	var target := 0.0
	if not disabled:
		if has_focus():
			target = 1.0
		elif _hovered:
			target = HOVER_HIGHLIGHT

	if _highlight_tween and _highlight_tween.is_valid():
		_highlight_tween.kill()

	if is_equal_approx(_highlight, target):
		return

	var duration := HIGHLIGHT_IN_TIME if target > _highlight else HIGHLIGHT_OUT_TIME
	_highlight_tween = create_tween()
	_highlight_tween.tween_method(_set_highlight, _highlight, target, duration)\
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


func _set_highlight(value: float) -> void:
	_highlight = value
	_request_redraw()


## For state that does not flow through _highlight itself: the held-down bar
## boost and size changes (the draw math depends on the rect).
func _request_redraw() -> void:
	if _highlight_draw:
		_highlight_draw.queue_redraw()


## Blanks out every native Button stylebox: only the custom highlight draws,
## and zero margins keep the centered label exactly on the center line.
func _clear_native_styleboxes() -> void:
	var empty := _get_empty_stylebox()
	for style_name: StringName in [&"normal", &"hover", &"pressed", &"hover_pressed", &"disabled", &"focus"]:
		add_theme_stylebox_override(style_name, empty)


static func _get_empty_stylebox() -> StyleBoxEmpty:
	if _empty_stylebox == null:
		_empty_stylebox = StyleBoxEmpty.new()
	return _empty_stylebox


## The actual drawing, called from the child's _draw() during the child's
## own draw notification — so every draw_* lands on the `canvas` child, which
## sits behind the button's own rendering thanks to `show_behind_parent`.
## Runs on the button so the shared constants stay in one scope.
func _paint_highlight(canvas: Control) -> void:
	if disabled or _highlight <= 0.004:
		return
	if canvas.size.x <= 4.0 or canvas.size.y <= 2.0:
		return

	var bar_alpha := BAR_MID_ALPHA * _highlight
	if is_pressed():
		bar_alpha *= PRESSED_BAR_MULTIPLIER
	var line_alpha := LINE_MID_ALPHA * _highlight

	# --- Bar: flat middle, symmetric fades toward both ends ---
	var fade := canvas.size.x * BAR_FADE_STOP
	_draw_strip(canvas, 0.0, fade, 0.0, canvas.size.y, Color(1, 1, 1, 0.0), Color(1, 1, 1, bar_alpha))
	canvas.draw_rect(Rect2(fade, 0.0, canvas.size.x - fade * 2.0, canvas.size.y), Color(1, 1, 1, bar_alpha))
	_draw_strip(canvas, canvas.size.x - fade, canvas.size.x, 0.0, canvas.size.y, Color(1, 1, 1, bar_alpha), Color(1, 1, 1, 0.0))

	# --- Hairlines along the bar's top and bottom edges, same symmetric fade ---
	for line_y: float in [0.0, canvas.size.y - 1.0]:
		_draw_strip(canvas, 0.0, fade, line_y, line_y + 1.0, Color(1, 1, 1, 0.0), Color(1, 1, 1, line_alpha))
		canvas.draw_rect(Rect2(fade, line_y, canvas.size.x - fade * 2.0, 1.0), Color(1, 1, 1, line_alpha))
		_draw_strip(canvas, canvas.size.x - fade, canvas.size.x, line_y, line_y + 1.0, Color(1, 1, 1, line_alpha), Color(1, 1, 1, 0.0))

	# --- Mirrored red markers, one on each side of the measured label.
	# They mark the KEYBOARD selection: a merely hovered button shows the
	# bare bar instead. ---
	var marker_alpha := _highlight if has_focus() else 0.0
	if marker_alpha <= 0.004:
		return
	var font := get_theme_font(&"font")
	if font == null:
		return
	var font_size := get_theme_font_size(&"font_size")
	var text_width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_CENTER, -1.0, font_size).x
	var marker_y := (canvas.size.y - MARKER_SIZE.y) * 0.5
	var marker_color := Color(ACCENT_COLOR, marker_alpha)
	canvas.draw_rect(
		Rect2(canvas.size.x * 0.5 - text_width * 0.5 - MARKER_GAP - MARKER_SIZE.x, marker_y, MARKER_SIZE.x, MARKER_SIZE.y),
		marker_color
	)
	canvas.draw_rect(
		Rect2(canvas.size.x * 0.5 + text_width * 0.5 + MARKER_GAP, marker_y, MARKER_SIZE.x, MARKER_SIZE.y),
		marker_color
	)


## Horizontal gradient quad built from per-vertex colors — no textures, so
## this cannot band no matter the viewport size.
func _draw_strip(canvas: Control, from_x: float, to_x: float, from_y: float, to_y: float, from_color: Color, to_color: Color) -> void:
	var points := PackedVector2Array([
		Vector2(from_x, from_y),
		Vector2(to_x, from_y),
		Vector2(to_x, to_y),
		Vector2(from_x, to_y),
	])
	var colors := PackedColorArray([from_color, to_color, to_color, from_color])
	canvas.draw_polygon(points, colors)


## Draws the symmetric highlight behind the button's own label.
class _SymmetricHighlight:
	extends Control

	## Assigned right after .new() — the button whose state is drawn here.
	var button: PauseMenuButton

	func _draw() -> void:
		button._paint_highlight(self)