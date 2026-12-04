extends RefCounted
const SOURCE := preload("res://resources/inventory/home_items.json")
static var by_id: Dictionary = {}
static func entries() -> Dictionary:
	if by_id.is_empty():
		for item: Dictionary in SOURCE.data:
			by_id[item.id] = item
	return by_id

static func artwork(item: Dictionary, suffix: String) -> Texture2D:
	return load("res://Assets/Textures/Items/%s/%s_%s.png" % [item.stem,item.stem,suffix]) as Texture2D
