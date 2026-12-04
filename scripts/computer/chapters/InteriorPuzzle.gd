extends Node2D
# Chapter-local state only. Campaign persistence remains in ChapterSession.
const Player := preload("res://scripts/computer/chapters/ChapterPlayer.gd")
const PLATE_TOLERANCE := 5.0
const OFF_COLOR := Color(0.55, 0.43, 0.25)
const ON_COLOR := Color(0.43, 0.68, 0.46)

@onready var crates: Array[CharacterBody2D] = [$Actors/CrateA, $Actors/CrateB]
@onready var plates: Array[Polygon2D] = [$PlateA, $PlateB]
@onready var gate_shape: CollisionShape2D = $PuzzleGate/CollisionShape2D
@onready var gate_art: Polygon2D = $PuzzleGate/Artwork
@onready var arrival: Marker2D = $Arrival
@onready var exit_marker: Marker2D = $Exit
var starts: Array[Vector2] = []
var occupied: Array[bool] = [false, false]
var locked: Array[bool] = [false, false]
var solved := false

func _ready() -> void:
	for crate in crates:
		starts.append(crate.position)

func push_crate(collision: KinematicCollision2D, axis: Vector2, delta: float) -> void:
	var index := crates.find(collision.get_collider())
	if index < 0 or locked[index]:
		return
	var direction := Vector2(signf(axis.x), 0) if absf(axis.x) > absf(axis.y) else Vector2(0, signf(axis.y))
	if direction.dot(collision.get_normal()) > -0.7:
		return
	var crate := crates[index]
	crate.move_and_collide(direction * 70.0 * delta)
	for i in plates.size():
		if occupied[i] or crate.global_position.distance_to(plates[i].global_position) > PLATE_TOLERANCE:
			continue
		# Either crate can operate either free plate. Seat it without bypassing walls.
		var correction := plates[i].global_position - crate.global_position
		if crate.move_and_collide(correction) != null:
			continue
		# Keep crate and plate occupancy separate: players may swap crates.
		_lock_crate(index, i)
		return

func _lock_crate(crate_index: int, plate_index: int) -> void:
	locked[crate_index] = true
	occupied[plate_index] = true
	plates[plate_index].color = ON_COLOR
	solved = occupied[0] and occupied[1]
	if solved:
		gate_shape.set_deferred("disabled", true)
		gate_art.hide()

func reset_puzzle(actor: Player) -> void:
	actor.stop()
	actor.position = arrival.position
	for i in crates.size():
		crates[i].position = starts[i]
		locked[i] = false
		occupied[i] = false
		plates[i].color = OFF_COLOR
	solved = false
	gate_shape.set_deferred("disabled", false)
	gate_art.show()

func plate_count() -> int:
	return int(occupied[0]) + int(occupied[1])

func at_exit(actor: CharacterBody2D) -> bool:
	var offset := (actor.global_position - exit_marker.global_position).abs()
	return solved and offset.x <= 26.0 and offset.y <= 28.0
