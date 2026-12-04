extends RefCounted

var day := 1
var entered := false
var completed := false
var history_known := true
var visitors := preload("res://scripts/Global/GameData/VisitorData.gd").new()
var endpoint := ""

func to_save_data() -> Dictionary:
	return {"day":day, "entered":entered, "completed":completed, "history_known":history_known, "visitors":visitors.to_save_data(),"endpoint":endpoint}

func load_from_data(data: Dictionary) -> void:
	var stored: Variant = data.get("day")
	day = int(stored) if (stored is int or stored is float) and stored == floor(stored) and stored >= 1 and stored <= 5 else 1
	entered = data.get("entered") is bool and data.entered
	completed = entered and data.get("completed") is bool and data.completed
	history_known = data.get("history_known") is bool and data.history_known
	var v: Variant = data.get("visitors",{})
	visitors.load_from_data(v if v is Dictionary else {})
	endpoint = data.get("endpoint","") if data.get("endpoint") in ["DAILY_SECRET_GAME_NOT_ENTERED","NO_HUMAN_ADMITTED_BY_DAY_3","IMPOSTER_SLEEP_DEATH","BRUMBY_RECOGNITION"] else ""

func enter(expected_day: int) -> bool:
	if day != expected_day or entered or completed or not endpoint.is_empty():
		return false
	entered = true
	return true

func complete(expected_day: int) -> bool:
	if day != expected_day or not entered or completed:
		return false
	completed = true
	return true

func resolve_sleep() -> bool:
	if endpoint != "" or visitors.pending != "":
		return false
	if not entered:
		endpoint = "DAILY_SECRET_GAME_NOT_ENTERED"
	elif not completed:
		return false
	elif visitors.imposter_inside():
		endpoint = "IMPOSTER_SLEEP_DEATH"
	elif day == 2 and not visitors.admitted_early_human():
		if not history_known:
			return false
		endpoint = "NO_HUMAN_ADMITTED_BY_DAY_3"
	elif day == 5:
		endpoint = "BRUMBY_RECOGNITION"
	else:
		day += 1
		entered = false
		completed = false
		visitors.schedule.clear()
	return true
