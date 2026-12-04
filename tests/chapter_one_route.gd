extends RefCounted
# Test-only driver: actual routed input and physics frames, never position writes.
static func action(tree: SceneTree, id: String, pressed: bool) -> void:
	var event := InputEventAction.new()
	event.action = id
	event.pressed = pressed
	tree.root.push_input(event, true)

static func walk_to(tree: SceneTree, chapter: Control, target: Vector2) -> bool:
	var actor: CharacterBody2D = chapter.player
	for axis in range(2):
		var distance: float = target[axis] - actor.position[axis]
		if absf(distance) <= 2.0:
			continue
		var key: String = ("right" if distance > 0 else "left") if axis == 0 else ("down" if distance > 0 else "up")
		action(tree, key, true)
		for frame in range(600):
			await tree.physics_frame
			if not is_instance_valid(actor) or absf(target[axis] - actor.position[axis]) <= 2.0:
				break
			if (target[axis] - actor.position[axis]) * distance < 0.0:
				break
		action(tree, key, false)
		await tree.physics_frame
		if not is_instance_valid(actor) or absf(target[axis] - actor.position[axis]) > 3.5:
			return false
	return actor.position.distance_to(target) <= 5.0

static func reach_exit(tree: SceneTree, chapter: Control) -> bool:
	for target: Vector2 in [Vector2(296, 254), Vector2(296, 136), Vector2(676, 136)]:
		if not await walk_to(tree, chapter, target):
			return false
	return true

static func complete(tree: SceneTree, chapter: Control) -> bool:
	if not await reach_exit(tree, chapter):
		return false
	action(tree, "Interact", true)
	action(tree, "Interact", false)
	return tree.root.get_node("GameState").campaign.completed
