extends RefCounted

const INK := Color("#172236")
const PAPER := Color("#ece9d8")
const BLUE := Color("#2264bd")

static func box(fill: Color, border := Color.TRANSPARENT, width := 0) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = fill
	style.border_color = border
	style.set_border_width_all(width)
	style.content_margin_left = 4
	style.content_margin_right = 4
	style.content_margin_top = 2
	style.content_margin_bottom = 2
	return style

static func button(caption: String, fill := PAPER, ink := INK) -> Button:
	var result := Button.new()
	result.pressed.connect(AudioManager.play_ui_click)
	result.text = caption
	result.add_theme_font_size_override("font_size", 13)
	for state: String in ["normal", "hover", "pressed", "hover_pressed"]:
		var color := fill
		if state == "hover":
			color = fill.lightened(0.1)
		elif state == "pressed" or state == "hover_pressed":
			color = fill.darkened(0.15)
		result.add_theme_stylebox_override(state, box(color, fill.darkened(0.28), 1))
		result.add_theme_color_override("font_color" if state == "normal" else "font_"+state+"_color", ink)
	return result

static func label(caption: String, color := INK, font_size := 13) -> Label:
	var label_node := Label.new()
	label_node.text = caption
	label_node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label_node.add_theme_color_override("font_color", color)
	label_node.add_theme_font_size_override("font_size", font_size)
	return label_node

static func place(parent: Control, child: Control, rect: Rect2) -> void:
	parent.add_child(child)
	child.position = rect.position
	child.size = rect.size
