extends RefCounted
const Registry := preload("res://scripts/visitors/VisitorRegistry.gd")
const Clock := preload("res://scripts/Global/WorldClock.gd")
var schedule: Array[Dictionary] = []
var history: Dictionary = {}
var inside: Dictionary = {}
var pending := ""

func to_save_data() -> Dictionary:
	return {"schedule":schedule.duplicate(true),"history":history.duplicate(true),"inside":inside.duplicate(),"pending":pending}

func load_from_data(data: Dictionary) -> void:
	schedule.clear()
	history.clear()
	inside.clear()
	pending = ""
	var records: Variant = data.get("history",{})
	if records is Dictionary:
		for key in records:
			var r: Variant = records[key]
			if r is Dictionary and _valid_identity(key,r) and typeof(r.get("admitted")) == TYPE_BOOL and r.get("classification") in ["Human","Imposter"]:
				history[key] = r.duplicate()
	var occupants: Variant = data.get("inside",{})
	if occupants is Dictionary:
		for id in occupants:
			var key: Variant = occupants[id]
			if key is String and history.has(key) and history[key].id == id and history[key].admitted:
				inside[id] = key
	var events: Variant = data.get("schedule",[])
	if events is Array:
		var seen := {}
		for e in events:
			if e is Dictionary and _valid_identity(e.get("key"),e) and not seen.has(e.key) and (e.get("due") is int or e.get("due") is float) and e.due >= 0:
				schedule.append(e.duplicate())
				seen[e.key] = true
				if data.get("pending") == e.key and not history.has(e.key):
					pending = e.key

func _valid_identity(key: Variant, r: Dictionary) -> bool:
	if not key is String or not Registry.PEOPLE.has(r.get("id")) or not (r.get("day") is int or r.get("day") is float):
		return false
	var d := int(r.day)
	if r.day != d or d < 1 or d > 5:
		return false
	for slot in 5:
		if key == "%d-%d" % [d,slot]:
			return true
	return false

static func is_night(time: int) -> bool:
	var minute := Clock.milliseconds_into_day(time) / Clock.MILLISECONDS_PER_MINUTE
	return minute >= Clock.NIGHT_START_HOUR * 60 or minute < Clock.DAWN_START_HOUR * 60

func plan(day: int, now: int) -> bool:
	if not schedule.is_empty() or not is_night(now):
		return false
	var base := now - Clock.milliseconds_into_day(now) + int(Clock.NIGHT_START_HOUR)*Clock.MILLISECONDS_PER_HOUR
	if base > now:
		base -= Clock.MILLISECONDS_PER_DAY
	var roster := Registry.PEOPLE.keys()
	roster.shuffle()
	for i in roster.size():
		var due := base + (i*90+randi_range(1,80))*Clock.MILLISECONDS_PER_MINUTE
		schedule.append({"day":day,"key":"%d-%d" % [day,i],"id":roster[i],"due":due})
	return true

func next_due(now: int) -> String:
	if not pending.is_empty() or not is_night(now):
		return ""
	for e in schedule:
		var due: int = int(e.due)
		var since_dawn := posmod(due - int(Clock.DAWN_START_HOUR * Clock.MILLISECONDS_PER_HOUR), Clock.MILLISECONDS_PER_DAY)
		if due <= now and now < due + Clock.MILLISECONDS_PER_DAY - since_dawn and not history.has(e.key) and not inside.has(e.id):
			return e.key
	return ""

func register_knock(now: int, key: String) -> bool:
	if key.is_empty() or next_due(now) != key:
		return false
	pending = key
	return true

func current() -> Dictionary:
	for e in schedule:
		if e.key == pending:
			return e
	return {}

func decide(key: String, admit: bool) -> bool:
	var e := current()
	if key != pending or e.is_empty() or history.has(key) or inside.has(e.id):
		return false
	var profile: Resource = Registry.PEOPLE[e.id]
	history[key] = {"id":e.id,"day":e.day,"classification":profile.classification,"admitted":admit}
	if admit:
		inside[e.id] = key
	pending = ""
	return true

func depart(id: String) -> bool:
	return inside.erase(id)

func imposter_inside() -> bool:
	for key: String in inside.values():
		if history[key].classification == "Imposter":
			return true
	return false

func admitted_early_human() -> bool:
	for e: Dictionary in history.values():
		if e.day <= 2 and e.admitted and e.classification == "Human":
			return true
	return false
