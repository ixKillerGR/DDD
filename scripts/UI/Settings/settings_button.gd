class_name SettingsButton
extends Button

## The Village-style flat control shared by the whole Settings UI.
##
## The native Button body stays fully transparent (its styleboxes are emptied
## by the panel scene). The focus/hover highlight is built here instead and
## tweened in and out so every selection change animates instead of snapping.
## Two border styles share the same structure (translucent fill + edges):
##   - FADE_EDGES: soft top/bottom lines that fade out at the ends, plus a
##     left-to-right fading fill — used by the wide elements (category list
##     items and settings rows), where it matches the reference menu.
##   - FULL_BOX: a closed 1px border on all four sides with a small corner
##     radius and an even fill — used by the compact buttons (BACK / APPLY /
##     DISCARD / CANCEL) so their box reads as a finished rectangle.

## How the highlight box is drawn (see the class doc for the two looks).
enum BorderStyle {
	## Soft top/bottom lines with fading ends (categories, rows).
	FADE_EDGES,
	## Closed 1px border on all four sides, even fill (compact buttons).
	FULL_BOX,
}

## Blood-red accent shared by the Settings UI: the title, the save error
## and the APPLY "unsaved changes" attention state all use this one tone.
## Keep in sync with the literal colors authored in SettingsPanel.tscn.
const ACCENT_COLOR := Color(0.78, 0.2, 0.17)
## Resting text tone for Settings buttons.
const FONT_COLOR := Color(0.62, 0.62, 0.6, 1.0)
## Focused/hovered text tone for Settings buttons.
const FONT_COLOR_BRIGHT := Color(0.93, 0.93, 0.91, 1.0)

const HIGHLIGHT_IN_TIME := 0.12
const HIGHLIGHT_OUT_TIME := 0.18
const HOVER_ALPHA := 0.55
const FULL_ALPHA := 1.0
const PERSISTENT_ALPHA := 0.85
const ATTENTION_ALPHA := 0.65
const ATTENTION_TIME := 0.25

## --- FULL_BOX (compact buttons) look: CLOSED 1px border on all four sides
## at one consistent low opacity, with the same small corner radius as the
## unsaved-changes dialog box, so the box reads as a finished rectangle
## instead of a strip whose ends fade away. Tune the whole compact-button
## outline from this single alpha. ---
const BOX_BORDER_ALPHA := 0.2
const BOX_BORDER_COLOR := Color(1, 1, 1, BOX_BORDER_ALPHA)
const BOX_BORDER_WIDTH := 1
const BOX_CORNER_RADIUS := 2
## APPLY's "unsaved changes" attention state tints the closed border faintly
## blood-red so the state still reads as part of the same button.
const BOX_BORDER_ATTENTION_COLOR := Color(0.82, 0.3, 0.26, 0.55)
## Even, gentle top-to-bottom fill: it stays present all the way to the
## left and right edges (no horizontal fade-out).
const BOX_FILL_TOP_ALPHA := 0.13
const BOX_FILL_BOTTOM_ALPHA := 0.08

# The overlay textures and the flat stylebox are identical for every
# instance, so they are built once and shared (reusable style resources
# instead of per-node copies).
static var _fill_texture: GradientTexture2D
static var _box_fill_texture: GradientTexture2D
static var _line_texture: GradientTexture2D
static var _empty_stylebox: StyleBoxEmpty

var _highlight: Control
var _highlight_tween: Tween
var _color_tween: Tween
var _border_tween: Tween
## FULL_BOX only: the per-instance border stylebox (its border_color is
## tweened by the attention state, so it can never be shared).
var _box_border_style: StyleBoxFlat
var _persistent := false
var _attention := false
var _hovered := false
## When false, mouse hover is ignored entirely (visual and audio): set while
## the panel opens under a resting cursor so a control shown beneath the
## pointer cannot light up a hover look the player never performed. The first
## real mouse motion re-arms it — see SettingsPanel._set_hover_armed.
var hover_enabled := true

## Highlight border style; see the class doc. Compact buttons opt into
## FULL_BOX from the panel scene.
@export var border_style: BorderStyle = BorderStyle.FADE_EDGES

## Optional thin blood-red line on the leading edge of the highlight box —
## used by the selected category so the red accent marks the active item
## without tinting the neutral Village-style highlight.
@export var accent_left_edge := false


func _ready() -> void:
	focus_mode = Control.FOCUS_ALL
	_build_highlight()
	focus_entered.connect(_on_highlight_state_changed)
	focus_exited.connect(_on_highlight_state_changed)
	mouse_entered.connect(_on_highlight_state_changed)
	mouse_exited.connect(_on_highlight_state_changed)
	# Hook for subclasses (SettingsRow) to add their inner content after the
	# shared highlight wiring, without overriding _ready().
	_build_content()
	_refresh_highlight(true)


## Virtual: subclasses build their inner content here (base has none).
func _build_content() -> void:
	pass


## Hover feedback shared by the Settings-family controls: requests the UI
## hover blip from the throttled AudioManager API. Deliberately NOT wired
## from _ready: NameEntry drives its own hover audio for the same button
## class, so each owner wires this where it wants it (SettingsPanel for
## the compact buttons and categories, SettingsRow for the row and its
## occluding parts).
func _play_hover_sound() -> void:
	if is_instance_valid(AudioManager):
		AudioManager.play_ui_hover()


## Keeps the translucent box shown while the button is not focused. Used by
## the currently selected category in the left list.
func set_persistent_highlight(active: bool) -> void:
	if _persistent == active:
		return
	_persistent = active
	_refresh_highlight(false)


## Draws attention (APPLY with unsaved changes): keeps a dim box and tweens
## the resting text color toward the blood-red accent.
func set_attention(active: bool) -> void:
	if _attention == active:
		return
	_attention = active
	_refresh_highlight(false)

	if _color_tween and _color_tween.is_valid():
		_color_tween.kill()

	_color_tween = create_tween()
	_color_tween.tween_method(
		func(color: Color) -> void: add_theme_color_override(&"font_color", color),
		get_theme_color(&"font_color"),
		ACCENT_COLOR if active else FONT_COLOR,
		ATTENTION_TIME
	).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)

	# FULL_BOX buttons tint their closed border as well, so the attention
	# state reads as part of the same button rather than a separate effect.
	if _box_border_style:
		if _border_tween and _border_tween.is_valid():
			_border_tween.kill()
		_border_tween = create_tween()
		_border_tween.tween_property(
			_box_border_style,
			"border_color",
			BOX_BORDER_ATTENTION_COLOR if active else BOX_BORDER_COLOR,
			ATTENTION_TIME
		).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


func _on_highlight_state_changed() -> void:
	_hovered = hover_enabled and is_hovered()
	_refresh_highlight(false)


## Re-evaluates the hover state on demand. Re-arming hover cannot rely on an
## enter/exit event: the control already lies under the (previously ignored)
## resting pointer, so the panel asks it to re-check directly.
func refresh_hover_state() -> void:
	_on_highlight_state_changed()


func _refresh_highlight(instant := false) -> void:
	var target := 0.0
	if has_focus():
		target = FULL_ALPHA
	elif _persistent:
		target = PERSISTENT_ALPHA
	elif _attention:
		target = ATTENTION_ALPHA
	elif _hovered:
		target = HOVER_ALPHA

	if instant:
		if _highlight_tween and _highlight_tween.is_valid():
			_highlight_tween.kill()
		_highlight.modulate.a = target
		return

	var current := _highlight.modulate.a
	if is_equal_approx(current, target):
		return

	if _highlight_tween and _highlight_tween.is_valid():
		_highlight_tween.kill()

	var duration := HIGHLIGHT_IN_TIME if target > current else HIGHLIGHT_OUT_TIME
	_highlight_tween = create_tween()
	_highlight_tween.tween_property(_highlight, "modulate:a", target, duration)\
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


func _build_highlight() -> void:
	_highlight = Control.new()
	_highlight.name = "Highlight"
	_highlight.set_anchors_preset(Control.PRESET_FULL_RECT)
	_highlight.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Behind the parent's own drawing, so the translucent fill never washes
	# over the button's text (rows draw their own child labels on top anyway).
	_highlight.show_behind_parent = true
	add_child(_highlight)

	var fill := TextureRect.new()
	fill.name = "Fill"
	fill.set_anchors_preset(Control.PRESET_FULL_RECT)
	fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fill.stretch_mode = TextureRect.STRETCH_SCALE
	# The fill must ALWAYS hug the button rect: with the default KEEP_SIZE
	# the fill texture's own height (64 px) clamps the fill taller than a
	# compact button and bleeds below it whenever the highlight is visible.
	fill.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	if border_style == BorderStyle.FULL_BOX:
		fill.texture = _get_box_fill_texture()
		# Keep the even fill just inside the closed border.
		fill.offset_left = BOX_BORDER_WIDTH
		fill.offset_top = BOX_BORDER_WIDTH
		fill.offset_right = -BOX_BORDER_WIDTH
		fill.offset_bottom = -BOX_BORDER_WIDTH
	else:
		fill.texture = _get_fill_texture()
	_highlight.add_child(fill)

	if border_style == BorderStyle.FULL_BOX:
		_build_box_border()
	else:
		_build_fade_edge_lines()

	if accent_left_edge:
		var accent := ColorRect.new()
		accent.name = "AccentEdge"
		accent.mouse_filter = Control.MOUSE_FILTER_IGNORE
		accent.color = ACCENT_COLOR
		accent.anchor_left = 0.0
		accent.anchor_right = 0.0
		accent.anchor_top = 0.0
		accent.anchor_bottom = 1.0
		accent.offset_left = 0.0
		accent.offset_right = 2.0
		accent.offset_top = 0.0
		accent.offset_bottom = 0.0
		_highlight.add_child(accent)


## Village-style wide-element edges: bright 1px lines only on the top and
## bottom, fading out toward both ends.
func _build_fade_edge_lines() -> void:
	var top_line := _make_edge_line("TopLine")
	top_line.anchor_left = 0.0
	top_line.anchor_right = 1.0
	top_line.anchor_top = 0.0
	top_line.anchor_bottom = 0.0
	top_line.offset_left = 0.0
	top_line.offset_top = 0.0
	top_line.offset_right = 0.0
	top_line.offset_bottom = 1.0
	_highlight.add_child(top_line)

	var bottom_line := _make_edge_line("BottomLine")
	bottom_line.anchor_left = 0.0
	bottom_line.anchor_right = 1.0
	bottom_line.anchor_top = 1.0
	bottom_line.anchor_bottom = 1.0
	bottom_line.offset_left = 0.0
	bottom_line.offset_top = -1.0
	bottom_line.offset_right = 0.0
	bottom_line.offset_bottom = 0.0
	_highlight.add_child(bottom_line)


## Closed outline for compact buttons: 1px on all four sides at one shared
## low opacity, 2px corner radius — the same treatment as the dialog box.
func _build_box_border() -> void:
	_box_border_style = StyleBoxFlat.new()
	_box_border_style.bg_color = Color(0, 0, 0, 0)
	_box_border_style.border_color = BOX_BORDER_COLOR
	_box_border_style.set_border_width_all(BOX_BORDER_WIDTH)
	_box_border_style.set_corner_radius_all(BOX_CORNER_RADIUS)

	var border := Panel.new()
	border.name = "BoxBorder"
	border.set_anchors_preset(Control.PRESET_FULL_RECT)
	border.mouse_filter = Control.MOUSE_FILTER_IGNORE
	border.add_theme_stylebox_override(&"panel", _box_border_style)
	_highlight.add_child(border)


func _make_edge_line(line_name: String) -> TextureRect:
	var line := TextureRect.new()
	line.name = line_name
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	line.texture = _get_line_texture()
	line.stretch_mode = TextureRect.STRETCH_SCALE
	return line


## Even top-to-bottom translucent fill for the FULL_BOX style: present at
## every edge of the button, so nothing looks cut off on the left and right.
static func _get_box_fill_texture() -> GradientTexture2D:
	if _box_fill_texture == null:
		var gradient := Gradient.new()
		gradient.set_offset(0, 0.0)
		gradient.set_offset(1, 1.0)
		gradient.set_color(0, Color(1, 1, 1, BOX_FILL_TOP_ALPHA))
		gradient.set_color(1, Color(1, 1, 1, BOX_FILL_BOTTOM_ALPHA))
		_box_fill_texture = GradientTexture2D.new()
		_box_fill_texture.gradient = gradient
		_box_fill_texture.fill_from = Vector2(0.5, 0.0)
		_box_fill_texture.fill_to = Vector2(0.5, 1.0)
		_box_fill_texture.width = 4
		_box_fill_texture.height = 64
	return _box_fill_texture


## Translucent fill: strongest on the left, dissolving toward the right —
## the same directional fade as the selected box in the reference menu.
static func _get_fill_texture() -> GradientTexture2D:
	if _fill_texture == null:
		var gradient := Gradient.new()
		gradient.set_offset(0, 0.0)
		gradient.set_offset(1, 1.0)
		gradient.set_color(0, Color(1, 1, 1, 0.13))
		gradient.set_color(1, Color(1, 1, 1, 0.02))
		_fill_texture = GradientTexture2D.new()
		_fill_texture.gradient = gradient
		_fill_texture.fill_from = Vector2(0.0, 0.5)
		_fill_texture.fill_to = Vector2(1.0, 0.5)
		_fill_texture.width = 128
		_fill_texture.height = 4
	return _fill_texture


## The crisp 1px edge lines: bright in the middle, fading out at both ends.
static func _get_line_texture() -> GradientTexture2D:
	if _line_texture == null:
		var gradient := Gradient.new()
		gradient.set_offset(0, 0.0)
		gradient.set_offset(1, 0.18)
		gradient.set_color(0, Color(1, 1, 1, 0.0))
		gradient.set_color(1, Color(1, 1, 1, 0.45))
		gradient.add_point(0.82, Color(1, 1, 1, 0.45))
		gradient.add_point(1.0, Color(1, 1, 1, 0.0))
		_line_texture = GradientTexture2D.new()
		_line_texture.gradient = gradient
		_line_texture.fill_from = Vector2(0.0, 0.5)
		_line_texture.fill_to = Vector2(1.0, 0.5)
		_line_texture.width = 128
		_line_texture.height = 1
	return _line_texture


## Fully transparent stylebox used to blank out the native Button body
## (rows and code-built children reuse it).
static func _get_empty_stylebox() -> StyleBoxEmpty:
	if _empty_stylebox == null:
		_empty_stylebox = StyleBoxEmpty.new()
	return _empty_stylebox
