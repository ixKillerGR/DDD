extends CharacterBody2D

const SHEET := preload("res://Assets/Textures/SecretGame/RaincoatWalker.png")
const ACTIONS := [&"left", &"right", &"up", &"down"]
var held := Vector4.ZERO
var sprite := Sprite2D.new()
var stride := 0.0
var facing := 0
# Assigned only by Chapter 2; all other chapters retain normal collision behavior.
var push_callback: Callable

func _ready() -> void:
	collision_layer = 2
	collision_mask = 1
	var foot := CollisionShape2D.new()
	var footprint := CircleShape2D.new()
	footprint.radius = 5
	foot.shape = footprint
	add_child(foot)
	sprite.texture = SHEET
	sprite.hframes = 3
	sprite.vframes = 4
	sprite.position.y = -14
	add_child(sprite)
	sprite.frame = 1

func route(event: InputEvent) -> void:
	for i in ACTIONS.size():
		if event.is_action(ACTIONS[i]):
			held[i] = event.get_action_strength(ACTIONS[i])

func stop() -> void:
	held = Vector4.ZERO
	velocity = Vector2.ZERO

func _physics_process(delta: float) -> void:
	var axis := Vector2(held.y-held.x, held.w-held.z).limit_length(1)
	velocity = axis * 83.0
	move_and_slide()
	if push_callback.is_valid() and axis != Vector2.ZERO:
		for i in get_slide_collision_count():
			push_callback.call(get_slide_collision(i), axis, delta)
	if axis != Vector2.ZERO:
		if absf(axis.x) > absf(axis.y):
			facing = 1 if axis.x < 0 else 2
		else:
			facing = 3 if axis.y < 0 else 0
		stride += get_real_velocity().length() * delta / 7.5
		sprite.frame = 3*facing + [1,0,1,2][int(stride)%4]
	else:
		sprite.frame = 3*facing + 1
