extends CharacterBody2D

@export var profile: Resource
var destination := Vector2.ZERO
var resting := false
var leaving := false
var _rest := 0.0
var _facing := "down"
var _entry_turn := Vector2.ZERO
var _using_entry := false
var _side := 1.0

func settle(target: Vector2, entering: bool) -> void:
	destination = target
	_using_entry = entering
	_entry_turn = Vector2(target.x,682)
	if not entering:
		global_position = target
	resting = not entering
	_rest = profile.pause_seconds
	_animate(false)

func exit_house(exit_point: Vector2) -> void:
	leaving = true
	resting = false
	_using_entry = true
	_entry_turn = Vector2(global_position.x,682)
	destination = exit_point
	# Departure has been committed. A departing guest must not trap Alex in a doorway.
	collision_layer = 0
	collision_mask = 0

func _physics_process(delta: float) -> void:
	if resting:
		_rest -= delta
		if _rest <= 0:
			_side *= -1
			_facing = "left" if _side < 0 else "down"
			_animate(false)
			_rest = profile.pause_seconds
		return
	var goal := _entry_turn if _using_entry else destination
	var step := goal - global_position
	if step.length() <= 2:
		if _using_entry:
			_using_entry = false
		elif leaving:
			queue_free()
		else:
			resting = true
			_animate(false)
		return
	velocity = step.normalized() * minf(profile.speed,step.length()/delta)
	move_and_slide()
	if absf(step.x) > absf(step.y):
		_facing = "right" if step.x > 0 else "left"
	else:
		_facing = "down" if step.y > 0 else "up"
	_animate(true)

func _animate(walking: bool) -> void:
	$Sprite.play(("walk_" if walking else "idle_") + _facing)
