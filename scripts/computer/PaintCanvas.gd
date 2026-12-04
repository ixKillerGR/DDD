extends Control
var ink := Color("#202126")
var _paper := Image.create_empty(320,180,false,Image.FORMAT_RGBA8)
var _texture: ImageTexture
var _last := Vector2i.ZERO
var _drawing := false
var _dirty := false

func _ready() -> void:
	mouse_filter = MOUSE_FILTER_STOP
	texture_filter = TEXTURE_FILTER_NEAREST
	_paper.fill(Color.WHITE)
	_texture = ImageTexture.create_from_image(_paper)
	set_process(false)

func clear_page() -> void:
	_paper.fill(Color.WHITE)
	_mark_changed()

func _draw() -> void:
	if _texture:
		draw_texture_rect(_texture,Rect2(Vector2.ZERO,size),false)

func _gui_input(event: InputEvent) -> void:
	if not event is InputEventMouse:
		return
	var point := Vector2i(event.position / size * Vector2(_paper.get_size())).clamp(Vector2i.ZERO,_paper.get_size()-Vector2i.ONE)
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_drawing = event.pressed
		_last = point
		if _drawing:
			_paper.set_pixelv(point,ink)
			_mark_changed()
	elif event is InputEventMouseMotion and _drawing:
		var distance := maxi(absi(point.x-_last.x),absi(point.y-_last.y))
		for i in range(1,distance+1):
			var at := Vector2(_last).lerp(Vector2(point),float(i)/distance).round()
			_paper.set_pixelv(Vector2i(at),ink)
		_last = point
		_mark_changed()
	accept_event()

func _mark_changed() -> void:
	_dirty = true
	set_process(true)

func _process(_delta: float) -> void:
	if _dirty:
		_texture.update(_paper)
		_dirty = false
		queue_redraw()
	set_process(false)
