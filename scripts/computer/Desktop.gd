extends Control
signal leave_requested
signal crt_changed(enabled: bool)
signal chapter_requested

const UI := preload("res://scripts/computer/DesktopStyle.gd")
const AppWindow := preload("res://scripts/computer/XPWindow.gd")
const Calculator := preload("res://scripts/computer/Calculator.gd")
const PaintCanvas := preload("res://scripts/computer/PaintCanvas.gd")
const WALLPAPER := preload("res://Assets/Textures/UI/Computer/Wallpaper.png")
const APPS := {
	"computer":"My Computer", "notepad":"Notepad", "calculator":"Calculator",
	"paint":"Paint", "bin":"Recycle Bin", "settings":"Control Panel", "veil":"The VEIL"
}
const ICON_DIR := "res://Assets/Textures/UI/Computer/Icons/"
var windows: Dictionary = {}
var _tasks: Dictionary = {}
var _shortcuts: Dictionary = {}
var _work := Control.new()
var _task_list := HBoxContainer.new()
var _menu := Panel.new()
var _clock: Label
var _active := ""
var _note := ""
var crt_enabled := true
var _last_minute := -1
var chapter: Control

func _ready() -> void:
	name = "Desktop"
	size = Vector2(640,480)
	var wallpaper := TextureRect.new()
	wallpaper.texture = WALLPAPER
	wallpaper.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	wallpaper.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	wallpaper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	UI.place(self,wallpaper,Rect2(0,0,640,480))
	var index := 0
	for id: String in APPS:
		var shortcut := Button.new()
		shortcut.name = "Shortcut_"+id
		shortcut.text = APPS[id]
		shortcut.icon = load(ICON_DIR+id+".png")
		shortcut.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		shortcut.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
		shortcut.flat = true
		shortcut.add_theme_font_size_override("font_size",12)
		shortcut.add_theme_color_override("font_color",Color.WHITE)
		shortcut.add_theme_constant_override("outline_size",3)
		shortcut.add_theme_color_override("font_outline_color",Color("#304361"))
		var column := floori(float(index)/6.0)
		UI.place(self,shortcut,Rect2(13+82*column,14+65*(index%6),80,57))
		shortcut.gui_input.connect(_on_icon_input.bind(id))
		_shortcuts[id] = shortcut
		index += 1
	_work.mouse_filter = MOUSE_FILTER_IGNORE
	UI.place(self,_work,Rect2(0,0,640,444))
	var bar := Panel.new()
	bar.add_theme_stylebox_override("panel",UI.box(Color("#245dc4"),Color("#4c8de2"),1))
	UI.place(self,bar,Rect2(0,444,640,36))
	var start := UI.button("  start  ",Color("#3e892e"),Color.WHITE)
	start.name = "Start"
	start.add_theme_font_size_override("font_size",17)
	UI.place(bar,start,Rect2(10,2,73,30))
	start.pressed.connect(func(): _menu.visible = not _menu.visible)
	UI.place(bar,_task_list,Rect2(88,4,452,26))
	_clock = UI.label("",Color.WHITE)
	_clock.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UI.place(bar,_clock,Rect2(548,2,70,29))
	GameState.world_time_changed.connect(_clock_changed)
	_clock_changed(GameState.world_time_milliseconds)
	_build_menu()

func _clock_changed(milliseconds: int) -> void:
	var minute := milliseconds / 60000
	if minute != _last_minute:
		_last_minute = minute
		_clock.text = WorldClock.format_time(milliseconds)

func _build_menu() -> void:
	_menu.name = "StartMenu"
	_menu.add_theme_stylebox_override("panel",UI.box(UI.PAPER,UI.BLUE,2))
	UI.place(self,_menu,Rect2(10,166,182,278))
	var header := UI.label("   Alex",Color.WHITE,17)
	var band := ColorRect.new()
	band.color = UI.BLUE
	UI.place(_menu,band,Rect2(2,2,178,32))
	UI.place(band,header,Rect2(2,0,150,30))
	var y := 38
	for id: String in APPS:
		var entry := UI.button(APPS[id])
		entry.icon = load(ICON_DIR+id+".png")
		entry.add_theme_constant_override("icon_max_width",18)
		entry.alignment = HORIZONTAL_ALIGNMENT_LEFT
		UI.place(_menu,entry,Rect2(5,y,172,24))
		entry.pressed.connect(open_app.bind(id))
		y += 25
	var leave := UI.button("Log off",UI.BLUE,Color.WHITE)
	UI.place(_menu,leave,Rect2(5,241,172,28))
	leave.pressed.connect(leave_requested.emit)
	_menu.hide()

func _on_icon_input(event: InputEvent,id: String) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed and event.double_click:
		open_app(id)
	elif event.is_action_pressed("ui_accept") and not event.is_echo():
		open_app(id)
		accept_event()

func _input(event: InputEvent) -> void:
	if chapter != null or not event is InputEventMouseButton or not event.pressed:
		return
	if _menu.visible and not _menu.get_global_rect().has_point(event.position) and event.position.y < 444:
		_menu.hide()
	if _menu.visible and _menu.get_global_rect().has_point(event.position):
		return
	var stack := _work.get_children()
	stack.reverse()
	for win: Control in stack:
		if win.visible and win.get_global_rect().has_point(event.position):
			_focus(str(win.name))
			return

func open_app(id: String) -> void:
	_menu.hide()
	if chapter != null or not APPS.has(id):
		return
	if id == "veil":
		chapter_requested.emit()
		return
	if windows.has(id):
		_focus(id)
		return
	var win := AppWindow.new()
	win.name = id
	var extent := Vector2(218,231) if id == "calculator" else Vector2(390,276)
	UI.place(_work,win,Rect2(Vector2(108,54)+Vector2(14,15)*(windows.size()%4),extent))
	win.setup(APPS[id])
	windows[id] = win
	win.close_requested.connect(close_app.bind(id))
	win.minimize_requested.connect(_minimize.bind(id))
	var tab := UI.button(APPS[id], Color("#3a79d4"),Color.WHITE)
	tab.clip_text = true
	tab.custom_minimum_size = Vector2(64,25)
	tab.pressed.connect(_task_pressed.bind(id))
	_task_list.add_child(tab)
	_tasks[id] = tab
	var body: Control = win.content
	match id:
		"computer":
			UI.place(body,UI.label("Installed programs"),Rect2(4,0,300,24))
			var i := 0
			for app: String in ["notepad","calculator","paint","settings","veil"]:
				var link := UI.button(APPS[app])
				link.icon = load(ICON_DIR+app+".png")
				link.add_theme_constant_override("icon_max_width",20)
				UI.place(body,link,Rect2(4+(i%2)*166,34+floori(i/2.0)*40,152,33))
				link.pressed.connect(open_app.bind(app))
				i += 1
		"notepad":
			var edit := TextEdit.new()
			edit.name = "Text"
			edit.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
			edit.add_theme_color_override("font_color",UI.INK)
			edit.add_theme_stylebox_override("normal",UI.box(Color.WHITE))
			edit.add_theme_font_size_override("font_size",14)
			edit.text = _note
			body.add_child(edit)
			edit.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			edit.text_changed.connect(func(): _note = edit.text)
		"calculator":
			body.add_child(Calculator.new())
		"paint":
			var canvas := PaintCanvas.new()
			UI.place(body,canvas,Rect2(2,37,369,192))
			var colors := [Color("#232827"),Color("#b73d32"),Color("#3069b0"),Color("#478448")]
			for i in colors.size():
				var swatch := UI.button("",colors[i])
				swatch.tooltip_text = ["Black","Red","Blue","Green"][i]
				UI.place(body,swatch,Rect2(3+32*i,2,28,25))
				swatch.pressed.connect(canvas.set.bind("ink",colors[i]))
			var clear := UI.button("Clear")
			UI.place(body,clear,Rect2(149,2,60,25))
			clear.pressed.connect(canvas.clear_page)
		"bin":
			UI.place(body,UI.label("Recycle Bin is empty."),Rect2(14,12,330,30))
			UI.place(body,UI.label("0 objects",Color("#566173"),12),Rect2(14,198,200,24))
		"settings":
			var toggle := CheckButton.new()
			toggle.text = "CRT grain and scanlines"
			toggle.button_pressed = crt_enabled
			toggle.add_theme_color_override("font_color",UI.INK)
			UI.place(body,toggle,Rect2(8,12,280,32))
			toggle.toggled.connect(_set_crt)
	_focus(id)
	if id == "notepad":
		body.get_node("Text").grab_focus()

func _set_crt(enabled: bool) -> void:
	crt_enabled = enabled
	crt_changed.emit(enabled)

func _task_pressed(id: String) -> void:
	if _active == id and windows[id].visible:
		_minimize(id)
	else:
		_focus(id)

func _focus(id: String) -> void:
	if windows.has(_active) and _active != id:
		windows[_active].set_active(false)
		var owner := get_viewport().gui_get_focus_owner()
		if owner and windows[_active].is_ancestor_of(owner):
			owner.release_focus()
	var win: Control = windows[id]
	win.show()
	_work.move_child(win,-1)
	win.set_active(true)
	_active = id

func _minimize(id: String) -> void:
	windows[id].hide()
	if _active == id:
		_focus_top()

func _focus_top() -> void:
	_active = ""
	var stack := _work.get_children()
	stack.reverse()
	for win: Control in stack:
		if win.visible and not win.is_queued_for_deletion():
			_focus(str(win.name))
			return

func close_app(id: String) -> void:
	if not windows.has(id):
		return
	var win: Control = windows[id]
	win.hide()
	win.queue_free()
	windows.erase(id)
	_tasks[id].queue_free()
	_tasks.erase(id)
	if _active == id:
		_focus_top()

func handle_cancel() -> bool:
	if chapter != null:
		return false
	if _menu.visible:
		_menu.hide()
	elif not _active.is_empty():
		close_app(_active)
	else:
		leave_requested.emit()
	return true
