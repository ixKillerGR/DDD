extends Control
class_name ButtonIndicator

@onready var key_label: Label = $KeyLabel

var _tween: Tween
var _bob: ArrowBob = null

func _ready() -> void:
	pivot_offset = size / 2.0

func play_pop_in(key_text: String) -> void:
	key_label.text = key_text
	visible = true
	if _tween != null and _tween.is_valid():
		_tween.kill()
	scale = Vector2.ZERO
	modulate.a = 0.0

	_tween = create_tween().set_parallel(true).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	_tween.tween_property(self, "scale", Vector2.ONE, 0.2)
	_tween.tween_property(self, "modulate:a", 1.0, 0.15)
	_tween.set_parallel(false)
	_tween.tween_callback(_start_bob)

func play_pop_out() -> void:
	_stop_bob()
	if _tween != null and _tween.is_valid():
		_tween.kill()

	_tween = create_tween().set_parallel(true).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_BACK)
	_tween.tween_property(self, "scale", Vector2.ZERO, 0.15)
	_tween.tween_property(self, "modulate:a", 0.0, 0.15)
	_tween.chain().tween_callback(func(): visible = false)

func _start_bob() -> void:
	if _bob == null:
		_bob = ArrowBob.new()
		_bob.axis = Vector2(0, 1)
		_bob.distance_px = 10.0
		_bob.leg_duration = 0.28
		add_child(_bob)
		_bob.attach_to(self)

func _stop_bob() -> void:
	if _bob != null and is_instance_valid(_bob):
		_bob.queue_free()
	_bob = null

func _exit_tree() -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_stop_bob()
