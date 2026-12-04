extends CanvasLayer

signal leave_requested
const Desktop := preload("res://scripts/computer/Desktop.gd")
const UI := preload("res://scripts/computer/DesktopStyle.gd")
const FRAME := preload("res://Assets/Textures/UI/Computer/Computer_Frame.png")
const CRT := preload("res://shaders/computer_crt.gdshader")
# Measured transparent aperture. The original alpha cuts out its curved corners.
const APERTURE := Rect2(262,304,1487,1125)
const DESKTOP_SIZE := Vector2i(640,480)
const CURVATURE := 0.025
var screen := SubViewport.new()
var desktop := Desktop.new()
var suspended_chapter: Control
var chapter_notice: ColorRect
var _notice_text: Label
var _notice_ok: Button
var _frame := TextureRect.new()
var _display := TextureRect.new()
var _surface := ColorRect.new()
var _mouse_capture := 0
var _crt := ShaderMaterial.new()
static var bezel_mask: BitMap

func _ready() -> void:
	layer = 75
	if bezel_mask == null:
		bezel_mask = BitMap.new()
		bezel_mask.create_from_image_alpha(FRAME.get_image(),0.5)
	add_to_group(&"pause_blocker")
	add_to_group(&"house_input_modal")
	screen.name = "ComputerViewport"
	screen.disable_3d = true
	screen.world_2d = World2D.new()
	screen.gui_embed_subwindows = true
	screen.size = DESKTOP_SIZE
	screen.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(screen)
	screen.add_child(desktop)
	desktop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	desktop.leave_requested.connect(leave_requested.emit)
	desktop.chapter_requested.connect(_launch_chapter)
	desktop.crt_changed.connect(func(enabled: bool): _crt.set_shader_parameter("strength",0.6 if enabled else 0.0))
	_surface.color = Color("#10100f")
	add_child(_surface)
	_surface.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_display.texture = screen.get_texture()
	_display.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_display.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_crt.shader = CRT
	_crt.set_shader_parameter("curvature",CURVATURE)
	_display.material = _crt
	_surface.add_child(_display)
	_frame.texture = FRAME
	_frame.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_surface.add_child(_frame)
	_surface.resized.connect(_layout)
	_layout()

func _launch_chapter() -> void:
	if desktop.chapter != null or (is_instance_valid(chapter_notice) and chapter_notice.visible):
		return
	if not GameState.campaign.endpoint.is_empty():
		return
	if GameState.campaign.completed:
		_notice("Today's chapter is complete.")
		return
	if GameState.is_saving_blocked():
		_notice("The chapter cannot be opened while saving is blocked.")
		return
	if suspended_chapter != null:
		desktop.chapter = suspended_chapter
		suspended_chapter.process_mode = Node.PROCESS_MODE_INHERIT
		suspended_chapter.field.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
		suspended_chapter.show()
		suspended_chapter = null
		return
	# An entered but incomplete chapter may outlive its runtime scene (quit,
	# crash or power loss). Rebuild the same day's level at its authored arrival.
	# Do not reset the entry ledger, replay completed days or write a second entry.
	var chapter := preload("res://scripts/computer/chapters/ChapterSession.gd").new()
	chapter.day = GameState.campaign.day
	desktop.add_child(chapter)
	if not GameState.campaign.entered and not GameState.commit_campaign(GameState.campaign.enter.bind(chapter.day)):
		chapter.hide()
		chapter.queue_free()
		_notice("The chapter could not be saved. Please try again.")
		return
	desktop.chapter = chapter
	chapter.return_requested.connect(_suspend_chapter)
	chapter.completed.connect(_finish_chapter)
	var focused := screen.gui_get_focus_owner()
	if focused:
		focused.release_focus()

func _notice(message: String) -> void:
	# Keep the modal inside the same 640x480 Control tree as the mapped CRT input.
	# Embedded Window popups can exceed the glass and intercept routed events.
	if not is_instance_valid(chapter_notice):
		chapter_notice = ColorRect.new()
		chapter_notice.name = "ChapterNotice"
		chapter_notice.color = Color(0, 0, 0, 0.35)
		chapter_notice.mouse_filter = Control.MOUSE_FILTER_STOP
		UI.place(desktop, chapter_notice, Rect2(Vector2.ZERO, Vector2(DESKTOP_SIZE)))
		var panel := Panel.new()
		panel.add_theme_stylebox_override("panel", UI.box(UI.PAPER, UI.BLUE, 2))
		UI.place(chapter_notice, panel, Rect2(100, 160, 440, 160))
		var title := UI.label("The VEIL", UI.INK, 16)
		title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		UI.place(panel, title, Rect2(12, 8, 416, 24))
		_notice_text = UI.label("", UI.INK, 14)
		_notice_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_notice_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_notice_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		UI.place(panel, _notice_text, Rect2(16, 36, 408, 76))
		_notice_ok = UI.button("OK")
		UI.place(panel, _notice_ok, Rect2(172, 120, 96, 28))
		_notice_ok.pressed.connect(_dismiss_notice)
	_notice_text.text = message
	chapter_notice.move_to_front()
	desktop.set_process_input(false)
	chapter_notice.show()
	_notice_ok.grab_focus()

func _dismiss_notice() -> void:
	if not is_instance_valid(chapter_notice):
		return
	_notice_ok.release_focus()
	chapter_notice.hide()
	desktop.set_process_input(true)

func _suspend_chapter() -> void:
	suspended_chapter = desktop.chapter
	suspended_chapter.hide()
	suspended_chapter.field.render_target_update_mode = SubViewport.UPDATE_DISABLED
	suspended_chapter.process_mode = Node.PROCESS_MODE_DISABLED
	desktop.chapter = null

func detach_live_chapter() -> Control:
	if desktop.chapter != null:
		desktop.chapter.player.stop()
		_suspend_chapter()
	var live := suspended_chapter
	suspended_chapter = null
	if live != null:
		live.return_requested.disconnect(_suspend_chapter)
		live.completed.disconnect(_finish_chapter)
	return live

func accept_live_chapter(live: Control) -> void:
	live.reparent(desktop,false)
	suspended_chapter = live
	live.return_requested.connect(_suspend_chapter)
	live.completed.connect(_finish_chapter)

func _finish_chapter() -> void:
	desktop.chapter.hide()
	desktop.chapter.queue_free()
	desktop.chapter = null

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and is_instance_valid(desktop) and is_instance_valid(desktop.chapter):
		desktop.chapter.player.stop()

func _layout() -> void:
	var factor := minf(_surface.size.x / FRAME.get_width(), _surface.size.y / FRAME.get_height())
	_frame.size = FRAME.get_size()*factor
	_frame.position = (_surface.size-_frame.size)*0.5
	_display.position = _frame.position + APERTURE.position*factor
	_display.size = APERTURE.size*factor

func map_pointer(point: Vector2) -> Vector2:
	var uv := (point-_display.position)/_display.size
	var p := 2.0*uv-Vector2.ONE
	return (uv+0.5*CURVATURE*p*Vector2(p.y*p.y,p.x*p.x))*Vector2(DESKTOP_SIZE)

func _input(event: InputEvent) -> void:
	if not is_visible() or is_queued_for_deletion():
		return
	var viewport := get_viewport()
	if event is InputEventMouse:
		var point: Vector2 = _surface.get_global_transform_with_canvas().affine_inverse()*event.position
		var in_glass := Rect2(_display.position,_display.size).has_point(point)
		if in_glass:
			var texel := Vector2i((point-_frame.position)/_frame.size*FRAME.get_size())
			in_glass = not bezel_mask.get_bitv(texel)
		var send := in_glass or _mouse_capture != 0
		if event is InputEventMouseButton and event.button_index <= MOUSE_BUTTON_MIDDLE:
			var bit: int = 1 << event.button_index
			if event.pressed and in_glass:
				_mouse_capture |= bit
			elif not event.pressed:
				_mouse_capture &= ~bit
		if send:
			var routed := event.duplicate() as InputEventMouse
			routed.position = map_pointer(point)
			routed.global_position = routed.position
			if routed is InputEventMouseMotion:
				routed.relative = routed.position-map_pointer(point-event.relative)
			screen.push_input(routed,true)
		else:
			screen.notify_mouse_exited()
	elif event is InputEventKey or event is InputEventAction or event is InputEventJoypadButton or event is InputEventJoypadMotion:
		if desktop.chapter != null:
			desktop.chapter.route(event)
		elif is_instance_valid(chapter_notice) and chapter_notice.visible:
			if not event.is_echo() and (event.is_action_pressed("ui_cancel") or event.is_action_pressed("ui_accept")):
				_dismiss_notice()
		elif event.is_action_pressed("ui_cancel") and desktop.handle_cancel():
			pass
		else:
			screen.push_input(event.duplicate(),true)
	else:
		return
	viewport.set_input_as_handled()
