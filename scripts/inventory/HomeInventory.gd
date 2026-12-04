extends CanvasLayer

const Catalog := preload("res://scripts/inventory/ItemCatalog.gd")
const Pickup := preload("res://scripts/inventory/WorldPickup.gd")
const STRIP := preload("res://Assets/Textures/UI/Screens/Inventory/Inventory_horizontal.png")
var player: PlayerController
var pickups := {}
var surface := Control.new()
var strip := TextureRect.new()
var buttons: Array[TextureButton] = []
var panel_open := false
var _token: StringName
var _tween: Tween
var _overlay: Control
var _hud_hidden := false
var _selected := -1
var _instance := ""
var _toast := Label.new()
var _toast_tween: Tween

func attach(home: Node, actor: PlayerController) -> void:
	player = actor
	layer = 81
	var living := home.find_child("Computer_Area",true,false).get_parent().get_parent() as Node2D
	for data: Dictionary in Catalog.entries().values():
		if GameState.inventory.collected.has(data.placement):
			continue
		var room: Node2D = living if data.room == "LivingRoom" else home.find_child("*"+data.room,true,false)
		var point := Pickup.new()
		point.configure(data)
		room.add_child(point)
		pickups[data.id] = point
	add_child(surface)
	surface.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	surface.mouse_filter = Control.MOUSE_FILTER_IGNORE
	surface.add_child(strip)
	strip.texture = STRIP
	strip.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	strip.mouse_filter = Control.MOUSE_FILTER_STOP
	for i in InventoryData.CAPACITY:
		var slot := TextureButton.new()
		slot.ignore_texture_size = true
		slot.stretch_mode = TextureButton.STRETCH_KEEP_ASPECT_CENTERED
		slot.focus_mode = Control.FOCUS_NONE
		slot.gui_input.connect(_slot_input.bind(i))
		strip.add_child(slot)
		buttons.append(slot)
	strip.hide()
	_toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.add_theme_constant_override("outline_size",4)
	surface.add_child(_toast)
	_toast.hide()
	surface.resized.connect(_layout)
	_layout()

func _layout() -> void:
	if is_instance_valid(_tween):
		_tween.kill()
	var w := minf(surface.size.x, 1440)
	strip.size = Vector2(w,w*163/1920)
	strip.position = Vector2((surface.size.x-w)/2,surface.size.y-(strip.size.y if panel_open else 0.0))
	for i in buttons.size():
		var cell := Rect2(25+i*144,16,125,130)
		buttons[i].position = cell.position*w/1920
		buttons[i].size = cell.size*w/1920
	_toast.position = Vector2(0,surface.size.y*0.74)
	_toast.size.x = surface.size.x
	if not panel_open and _token != &"":
		_release()

func _notice(text: String) -> void:
	if _toast_tween:
		_toast_tween.kill()
	_toast.text = text
	_toast.modulate.a = 1
	_toast.show()
	_toast_tween = create_tween()
	_toast_tween.tween_interval(1.1)
	_toast_tween.tween_property(_toast,"modulate:a",0.0,0.25)
	_toast_tween.tween_callback(_toast.hide)

# GameRoot calls this only after all contextual world interactions have declined E.
func use() -> void:
	if player.is_input_locked() or get_parent().is_interaction_blocked() or get_tree().paused:
		return
	var nearest: Area2D
	var distance := INF
	for p: Area2D in pickups.values():
		if p.reachable and not p.is_queued_for_deletion():
			var d := p.global_position.distance_squared_to(player.global_position)
			if d < distance:
				nearest = p
				distance = d
	if nearest != null:
		var data: Dictionary = nearest.item
		if GameState.commit_inventory(GameState.inventory.pickup.bind(data.id,data.placement)):
			pickups.erase(data.id)
			nearest.collected()
			_notice(data.title)
		else:
			_notice("Inventory full" if GameState.inventory.slots.find(null) < 0 else "Could not collect item")
		return
	_toggle(true)

func _toggle(open: bool) -> void:
	if _tween:
		_tween.kill()
	panel_open = open
	if open:
		if _token == &"":
			_token = player.acquire_input_lock(&"inventory")
			add_to_group(&"house_input_modal")
			add_to_group(&"pause_blocker")
		surface.mouse_filter = Control.MOUSE_FILTER_STOP
		_refresh()
		strip.show()
	_tween = create_tween().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_tween.tween_property(strip,"position:y",surface.size.y-(strip.size.y if open else 0.0),0.28)
	if not open:
		_tween.tween_callback(_release)

func _release() -> void:
	strip.hide()
	surface.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if _token != &"" and is_instance_valid(player):
		player.release_input_lock(_token)
	_token = &""
	if is_in_group(&"pause_blocker"):
		remove_from_group(&"pause_blocker")
		remove_from_group(&"house_input_modal")

func _refresh() -> void:
	for i in buttons.size():
		var slot: Variant = GameState.inventory.slots[i]
		buttons[i].texture_normal = Catalog.artwork(Catalog.entries()[slot.item],"Item") if slot != null else null
		buttons[i].tooltip_text = Catalog.entries()[slot.item].title if slot != null else ""

func _input(event: InputEvent) -> void:
	if _token == &"" or not (event is InputEventKey or event is InputEventAction or event is InputEventJoypadButton or event is InputEventJoypadMotion):
		return
	if event.is_action_pressed("ui_cancel") and not event.is_echo():
		if _overlay != null:
			var viewing := _hud_hidden or not strip.visible
			_clear_overlay()
			if viewing:
				_toggle(false)
		else:
			_toggle(false)
	elif event.is_action_pressed("Interact") and not event.is_echo() and _overlay == null:
		_toggle(not panel_open)
	get_viewport().set_input_as_handled()

func _slot_input(event: InputEvent, index: int) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and event.pressed and GameState.inventory.slots[index] != null:
		buttons[index].accept_event()
		_selected = index
		_instance = GameState.inventory.slots[index].instance
		_menu(false)

func _clear_overlay() -> void:
	if _overlay:
		_overlay.hide()
		_overlay.queue_free()
		_overlay = null
	if _hud_hidden:
		ObjectiveUI.show()
		_hud_hidden = false
	if panel_open:
		strip.show()

func _backdrop(color: Color) -> ColorRect:
	_clear_overlay()
	var panel := ColorRect.new()
	panel.color = color
	surface.add_child(panel)
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay = panel
	return panel

func _button(box: VBoxContainer, title: String, execute: Callable) -> void:
	var btn := Button.new()
	btn.text = title
	btn.pressed.connect(execute)
	box.add_child(btn)

func _menu(confirm: bool) -> void:
	var panel := _backdrop(Color(0,0,0,0.28))
	panel.gui_input.connect(func(e: InputEvent):
		if e is InputEventMouseButton and e.pressed:
			_clear_overlay())
	var box := VBoxContainer.new()
	panel.add_child(box)
	box.size.x = 170
	box.position = Vector2(clampf(strip.position.x+buttons[_selected].position.x,0,surface.size.x-175),maxf(0,strip.position.y-115))
	if confirm:
		var question := Label.new()
		question.text = "Discard this item?"
		box.add_child(question)
		_button(box,"Keep",_clear_overlay)
		_button(box,"Discard",_discard)
	else:
		_button(box,"View",_view)
		_button(box,"Discard",_menu.bind(true))

func _discard() -> void:
	if not GameState.commit_inventory(GameState.inventory.discard.bind(_selected,_instance)):
		_notice("Could not discard item")
	_clear_overlay()
	_refresh()

func _view() -> void:
	var row: Variant = GameState.inventory.slots[_selected]
	if row == null or row.instance != _instance:
		_clear_overlay()
		return
	var data: Dictionary = Catalog.entries()[row.item]
	var backdrop := _backdrop(Color(0.055,0.051,0.045,0.96))
	strip.hide()
	_hud_hidden = ObjectiveUI.visible
	ObjectiveUI.hide()
	if data.id == "two_brothers_photo":
		var picture := TextureRect.new()
		picture.texture = Catalog.artwork(data,"Item_Full")
		picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		backdrop.add_child(picture)
		picture.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		picture.offset_top = 42
		picture.offset_bottom = -46
	else:
		var paper := ColorRect.new()
		paper.color = Color("#d1caba")
		backdrop.add_child(paper)
		paper.anchor_left = 0.19
		paper.anchor_right = 0.81
		paper.anchor_top = 0.13
		paper.anchor_bottom = 0.85
		var text := RichTextLabel.new()
		text.text = (data.heading if data.heading != "" else data.title) + "\n\n" + data.body
		text.add_theme_color_override("default_color",Color("#292822"))
		text.add_theme_font_size_override("normal_font_size",22)
		paper.add_child(text)
		text.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		text.offset_left = 30
		text.offset_right = -30
		text.offset_top = 24
		text.offset_bottom = -20
	var hint := Label.new()
	hint.text = "Esc   Close"
	backdrop.add_child(hint)
	hint.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	hint.offset_top = -38

func _exit_tree() -> void:
	if _hud_hidden and is_instance_valid(ObjectiveUI):
		ObjectiveUI.show()
	if _token != &"" and is_instance_valid(player):
		player.release_input_lock(_token)
