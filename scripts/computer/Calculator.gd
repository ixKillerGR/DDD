extends VBoxContainer
const UI := preload("res://scripts/computer/DesktopStyle.gd")
var _screen := LineEdit.new()
var _accumulator := 0.0
var _pending := ""
var _replace := true

func _ready() -> void:
	_screen.editable = false
	_screen.alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_screen.text = "0"
	add_child(_screen)
	var grid := GridContainer.new()
	grid.columns = 4
	add_child(grid)
	for key: String in ["7","8","9","÷","4","5","6","×","1","2","3","−","0",".","=","+","C"]:
		var button := UI.button(key)
		button.custom_minimum_size = Vector2(43,24)
		button.pressed.connect(press_key.bind(key))
		grid.add_child(button)

func press_key(key: String) -> void:
	if key == "C":
		_accumulator = 0.0
		_pending = ""
		_replace = true
		_screen.text = "0"
		return
	if key.is_valid_int() or key == ".":
		if _replace:
			_screen.text = "0"
		_replace = false
		if key == "." and "." in _screen.text:
			return
		if _screen.text.length() < 13:
			_screen.text = key if _screen.text == "0" and key != "." else _screen.text+key
		return
	if _screen.text == "Error":
		return
	var current := _screen.text.to_float()
	if _pending.is_empty():
		_accumulator = current
	elif not _replace:
		match _pending:
			"+": _accumulator += current
			"−": _accumulator -= current
			"×": _accumulator *= current
			"÷":
				if current == 0.0:
					_screen.text = "Error"
					_pending = ""
					_replace = true
					return
				_accumulator /= current
	_screen.text = String.num(_accumulator, 10).trim_suffix(".0")
	_pending = "" if key == "=" else key
	_replace = true
