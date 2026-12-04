extends Area2D

var item: Dictionary
var artwork := Sprite2D.new()
var prompt := Label.new()
var reachable := false

func configure(data: Dictionary) -> void:
	item = data
	name = "ItemSpawn_" + str(data.stem)
	position = Vector2(data.approach[0],data.approach[1])
	collision_layer = 0
	collision_mask = 1
	monitorable = false
	var trigger := CollisionShape2D.new()
	var radius := CircleShape2D.new()
	radius.radius = 19
	trigger.shape = radius
	add_child(trigger)
	artwork.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	artwork.texture = preload("res://scripts/inventory/ItemCatalog.gd").artwork(data,"World")
	artwork.position = Vector2(data.point[0],data.point[1])-position
	# Draw after room artwork at world depth, but before Alex (GameRoot's
	# player follows WorldContainer in scene order). The pickup stays walkable.
	artwork.z_index = 0
	add_child(artwork)
	prompt.text = data.title
	prompt.modulate = Color("#ddd5bb")
	prompt.add_theme_font_size_override("font_size",12)
	prompt.add_theme_constant_override("outline_size",3)
	prompt.position = artwork.position + Vector2(-12,-28)
	prompt.z_index = 3
	prompt.hide()
	add_child(prompt)
	body_entered.connect(func(body: Node): 
		if body.is_in_group("player"):
			reachable = true
			prompt.show())
	body_exited.connect(func(body: Node):
		if body.is_in_group("player"):
			reachable = false
			prompt.hide())

func collected() -> void:
	var effect := CPUParticles2D.new()
	effect.position = position + artwork.position
	effect.z_index = 4
	effect.amount = 9
	effect.one_shot = true
	effect.lifetime = 0.38
	effect.explosiveness = 0.95
	effect.direction = Vector2.UP
	effect.spread = 55
	effect.gravity = Vector2(0,26)
	effect.initial_velocity_min = 13
	effect.initial_velocity_max = 27
	effect.color = Color("#d8cba5")
	effect.scale_amount_min = 1
	effect.scale_amount_max = 2
	effect.emitting = false
	get_parent().add_child(effect)
	effect.finished.connect(effect.queue_free)
	effect.emitting = true
	hide()
	queue_free()
