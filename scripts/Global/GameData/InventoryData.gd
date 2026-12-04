extends RefCounted
class_name InventoryData

const Catalog := preload("res://scripts/inventory/ItemCatalog.gd")
const CAPACITY := 13
var slots: Array = []
var collected: Dictionary = {}

func _init() -> void:
	reset_to_defaults()

func reset_to_defaults() -> void:
	slots.clear()
	slots.resize(CAPACITY)
	collected.clear()

func to_save_data() -> Dictionary:
	return {"slots":slots.duplicate(true),"collected":collected.duplicate()}

func load_from_data(data: Dictionary) -> void:
	reset_to_defaults()
	var ledger: Variant = data.get("collected")
	if ledger is Dictionary:
		for placement in ledger:
			if placement is String and placement != "" and Catalog.entries().has(ledger[placement]):
				collected[placement] = ledger[placement]
	var saved: Variant = data.get("slots")
	if not saved is Array:
		return
	var seen := {}
	for i in mini(saved.size(),CAPACITY):
		var row: Variant = saved[i]
		if not row is Dictionary or not Catalog.entries().has(row.get("item")):
			continue
		var placement: Variant = row.get("placement")
		if not placement is String or placement == "" or seen.has(placement):
			continue
		if row.get("instance") != "pickup__"+placement or (collected.has(placement) and collected[placement] != row.item):
			continue
		seen[placement] = true
		collected[placement] = row.item
		slots[i] = {"instance":"pickup__"+placement,"item":row.item,"placement":placement}

func pickup(id: String, placement: String) -> bool:
	if not Catalog.entries().has(id) or collected.has(placement) or placement == "":
		return false
	var first := slots.find(null)
	if first < 0:
		return false
	slots[first] = {"item":id,"placement":placement,"instance":"pickup__"+placement}
	collected[placement] = id
	return true

func discard(index: int, expected_instance: String) -> bool:
	if index < 0 or index >= CAPACITY or slots[index] == null or slots[index].instance != expected_instance:
		return false
	slots[index] = null
	return true
