extends RefCounted
const Route := preload("res://tests/chapter_one_route.gd")

static func reset(tree: SceneTree) -> void:
	for pressed: bool in [true, false]:
		var key := InputEventKey.new()
		key.physical_keycode = KEY_R
		key.pressed = pressed
		tree.root.push_input(key, true)
	await tree.physics_frame
	await tree.physics_frame

static func push(tree: SceneTree, key: String, frames: int) -> void:
	Route.action(tree, key, true)
	for i in frames:
		await tree.physics_frame
	Route.action(tree, key, false)
	await tree.physics_frame
	await tree.physics_frame

static func solve(tree: SceneTree, chapter: Control) -> bool:
	# Start from a known puzzle state using the player's reset action.
	await reset(tree)
	for point: Vector2 in [Vector2(40, 300), Vector2(40, 194), Vector2(76, 194)]:
		if not await Route.walk_to(tree, chapter, point):
			return false
	await push(tree, "up", 100)
	if chapter.interior.plate_count() != 1 or chapter.interior.solved:
		return false
	# Locked crate remains on the first plate. Walk around the second.
	for point: Vector2 in [Vector2(40, 120), Vector2(40, 280), Vector2(45, 280)]:
		if not await Route.walk_to(tree, chapter, point):
			return false
	await push(tree, "right", 100)
	if not chapter.interior.solved or not chapter.interior.gate_shape.disabled:
		return false
	# Gate at (188,259), then the upper bend and eastern corridor.
	for point: Vector2 in [Vector2(109, 259), Vector2(300, 259), Vector2(300, 80), Vector2(465, 80), Vector2(465, 244), Vector2(650, 244)]:
		# Walk vertically first on the first leg to avoid the seated crate.
		if not await Route.walk_to(tree, chapter, point):
			return false
	return chapter.interior.at_exit(chapter.player)

static func complete(tree: SceneTree, chapter: Control) -> bool:
	if not await solve(tree, chapter):
		return false
	Route.action(tree, "Interact", true)
	Route.action(tree, "Interact", false)
	return tree.root.get_node("GameState").campaign.completed
