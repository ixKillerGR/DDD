extends Node
class_name ArrowBob

@export var axis: Vector2 = Vector2(1, 0)
@export var distance_px: float = 10.0
@export var leg_duration: float = 0.28

var _target: Control = null
var _base_position: Vector2
var _tween: Tween

func attach_to(target: Control) -> void:
	_target = target
	_base_position = target.position
	_start_loop()

func _start_loop() -> void:
	if _target == null:
		return
	if _tween != null and _tween.is_valid():
		_tween.kill()
	_tween = create_tween().set_loops()
	# Sine easing: velocity eases to zero at each extreme, so the bob
	# reads as a natural float instead of a linear metronome tick.
	_tween.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_tween.tween_property(_target, "position", _base_position + axis * distance_px, leg_duration)
	_tween.tween_property(_target, "position", _base_position, leg_duration)
	_tween.tween_property(_target, "position", _base_position - axis * distance_px, leg_duration)
	_tween.tween_property(_target, "position", _base_position, leg_duration)

func _exit_tree() -> void:
	if _tween != null and _tween.is_valid():
		_tween.kill()
