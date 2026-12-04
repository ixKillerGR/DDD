extends Panel
const UI := preload("res://scripts/computer/DesktopStyle.gd")
signal close_requested
signal minimize_requested

var content := Control.new()
var title_bar := Panel.new()
var _dragging := false
var _drag_offset := Vector2.ZERO

func setup(caption: String) -> void:
	add_theme_stylebox_override("panel",UI.box(UI.PAPER, UI.BLUE, 3))
	UI.place(self, title_bar, Rect2(3,3,size.x-6,24))
	set_active(true)
	title_bar.gui_input.connect(_on_title_input)
	UI.place(title_bar,UI.label(caption,Color.WHITE,14),Rect2(7,0,size.x-80,23))
	for action: String in ["Minimize","Close"]:
		var closing := action == "Close"
		var control := UI.button("×" if closing else "–", Color("#bd482c") if closing else UI.BLUE, Color.WHITE)
		control.tooltip_text = action
		control.name = action
		UI.place(title_bar,control,Rect2(size.x-(31 if closing else 54),1,21,21))
		if closing:
			control.pressed.connect(close_requested.emit)
		else:
			control.pressed.connect(minimize_requested.emit)
	UI.place(self, content, Rect2(8,32,size.x-16,size.y-39))

func set_active(active: bool) -> void:
	title_bar.add_theme_stylebox_override("panel",UI.box(UI.BLUE if active else Color("#788eb3")))

func _on_title_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_dragging = event.pressed
		_drag_offset = get_global_mouse_position() - position
	elif event is InputEventMouseMotion and _dragging:
		var available := get_parent_area_size() - size
		position = (get_global_mouse_position() - _drag_offset).clamp(Vector2(8,9),available.max(Vector2(8,9)))
