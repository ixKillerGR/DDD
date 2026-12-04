extends RefCounted
class_name StoryData

## Persistent narrative progress only. This module stores state; it does not
## execute story events or implement a story/mission manager.
##
## Approved opening-sequence milestones (one authoritative field each):
##   - intro_phone_call_done (save v9): the opening phone call was answered.
##   - intro_phone_call_finished (save v12): the WHOLE opening conversation
##     finished normally. Deliberately separate from the answered milestone,
##     which is committed at answer time: the door-knock countdown must begin
##     only from the completed conversation, never merely from "answered".
##   - intro_door_conversation_done (save v11): the stranger-at-the-door
##     conversation finished normally.
##
## Door-knock pending event state (save v12, the stranger-at-the-door mission):
##   - intro_door_knock_at_playtime: the accumulated game-play second
##     (PlayerData.gameplay_time_seconds) at which the knock becomes
##     eligible, or KNOCK_NOT_SCHEDULED while no countdown is scheduled.
##     Written when the countdown is scheduled; a reload resumes on the
##     REMAINING time instead of restarting the countdown.
##   - intro_door_knock_triggered: the knock actually became active. Written
##     exactly once, when KNOCKING is entered, and survives reloads
##     independently of the countdown.
## Invariants (enforced by DoorKnockEvent, the only writer):
##   - completed conversation => completed milestone takes precedence over
##     every pending timing/state field;
##   - triggered implies scheduled on every save written by a current build;
##   - none of these fields ever store wall-clock timestamps.
##
## Future approved data may include completed narrative milestones, decisions
## that affect later scenes, evidence-discovery progress, and ending-related
## progress once those systems are designed. Do not add speculative fields.
## The objective announcement marker below is specifically an announcement
## replay guard, not a general story-event registry.
signal changed
var campaign := preload("res://scripts/Global/GameData/CampaignData.gd").new()

## Sentinel for intro_door_knock_at_playtime meaning "no countdown is
## scheduled". Gameplay time starts at 0.0 for a new save, so a valid
## threshold is always >= 0.0.
const KNOCK_NOT_SCHEDULED := -1.0

var _current_objective_text: String = ""
var _objective_cutscene_seen_text: String = ""
var _is_secret_route: bool = false
var _intro_phone_call_done: bool = false
var _intro_phone_call_finished: bool = false
var _intro_door_conversation_done: bool = false
var _intro_door_knock_at_playtime: float = KNOCK_NOT_SCHEDULED
var _intro_door_knock_triggered: bool = false

var current_objective_text: String:
	get:
		return _current_objective_text

var objective_cutscene_seen_text: String:
	get:
		return _objective_cutscene_seen_text

var is_secret_route: bool:
	get:
		return _is_secret_route

var intro_phone_call_done: bool:
	get:
		return _intro_phone_call_done

var intro_door_conversation_done: bool:
	get:
		return _intro_door_conversation_done

## True once the whole opening phone conversation finished normally (save
## v12). Answered-but-unfinished saves read false until the door mission's
## documented compatibility repair resolves them at load.
var intro_phone_call_finished: bool:
	get:
		return _intro_phone_call_finished

## The gameplay-clock second at which the door knock becomes eligible, or
## KNOCK_NOT_SCHEDULED. See the field notes at the top of this file.
var intro_door_knock_at_playtime: float:
	get:
		return _intro_door_knock_at_playtime

## True while a knock countdown is scheduled (a valid threshold is stored).
func has_intro_door_knock_schedule() -> bool:
	return _intro_door_knock_at_playtime >= 0.0

## True once the knock became active (save v12).
var intro_door_knock_triggered: bool:
	get:
		return _intro_door_knock_triggered


func set_current_objective_text(value: String) -> bool:
	if _current_objective_text == value:
		return false
	_current_objective_text = value
	changed.emit()
	return true


func set_objective_cutscene_seen_text(value: String) -> bool:
	if _objective_cutscene_seen_text == value:
		return false
	_objective_cutscene_seen_text = value
	changed.emit()
	return true


func set_is_secret_route(value: bool) -> bool:
	if _is_secret_route == value:
		return false
	_is_secret_route = value
	changed.emit()
	return true


func set_intro_phone_call_done(value: bool) -> bool:
	if _intro_phone_call_done == value:
		return false
	_intro_phone_call_done = value
	changed.emit()
	return true


func set_intro_door_conversation_done(value: bool) -> bool:
	if _intro_door_conversation_done == value:
		return false
	_intro_door_conversation_done = value
	changed.emit()
	return true


func set_intro_phone_call_finished(value: bool) -> bool:
	if _intro_phone_call_finished == value:
		return false
	_intro_phone_call_finished = value
	changed.emit()
	return true


## Stores the knock threshold. Callers must pass a value >= 0.0; the sentinel
## KNOCK_NOT_SCHEDULED is only ever produced by load validation.
func set_intro_door_knock_at_playtime(value: float) -> bool:
	if _intro_door_knock_at_playtime == value:
		return false
	_intro_door_knock_at_playtime = value
	changed.emit()
	return true


func set_intro_door_knock_triggered(value: bool) -> bool:
	if _intro_door_knock_triggered == value:
		return false
	_intro_door_knock_triggered = value
	changed.emit()
	return true


func to_save_data() -> Dictionary:
	return {
		"campaign": campaign.to_save_data(),
		"current_objective_text": _current_objective_text,
		"objective_cutscene_seen_text": _objective_cutscene_seen_text,
		"is_secret_route": _is_secret_route,
		"intro_phone_call_done": _intro_phone_call_done,
		"intro_phone_call_finished": _intro_phone_call_finished,
		"intro_door_conversation_done": _intro_door_conversation_done,
		"intro_door_knock_at_playtime": _intro_door_knock_at_playtime,
		"intro_door_knock_triggered": _intro_door_knock_triggered,
	}


func load_from_data(data: Dictionary) -> void:
	var campaign_section: Variant = data.get("campaign", {})
	campaign.load_from_data(campaign_section if campaign_section is Dictionary else {})
	var objective_value: Variant = data.get("current_objective_text", "")
	var announcement_value: Variant = data.get("objective_cutscene_seen_text", "")
	var secret_value: Variant = data.get("is_secret_route", false)
	var phone_call_value: Variant = data.get("intro_phone_call_done", false)
	var phone_finished_value: Variant = data.get("intro_phone_call_finished", false)
	var door_conversation_value: Variant = data.get("intro_door_conversation_done", false)
	var knock_at_value: Variant = data.get("intro_door_knock_at_playtime", KNOCK_NOT_SCHEDULED)
	var knock_triggered_value: Variant = data.get("intro_door_knock_triggered", false)

	_current_objective_text = objective_value if objective_value is String else ""
	_objective_cutscene_seen_text = announcement_value if announcement_value is String else ""
	_is_secret_route = secret_value if secret_value is bool else false
	_intro_phone_call_done = phone_call_value if phone_call_value is bool else false
	_intro_phone_call_finished = phone_finished_value if phone_finished_value is bool else false
	_intro_door_conversation_done = door_conversation_value if door_conversation_value is bool else false
	_intro_door_knock_triggered = knock_triggered_value if knock_triggered_value is bool else false

	# Legacy saves (through v11) have no scheduled knock: the sentinel is the
	# correct default. A malformed or negative threshold is treated as "not
	# scheduled" rather than trusted.
	if (knock_at_value is int or knock_at_value is float) and float(knock_at_value) >= 0.0:
		_intro_door_knock_at_playtime = float(knock_at_value)
	else:
		_intro_door_knock_at_playtime = KNOCK_NOT_SCHEDULED


func reset_to_defaults() -> void:
	campaign.load_from_data({"history_known":true})
	_current_objective_text = ""
	_objective_cutscene_seen_text = ""
	_is_secret_route = false
	_intro_phone_call_done = false
	_intro_phone_call_finished = false
	_intro_door_conversation_done = false
	_intro_door_knock_at_playtime = KNOCK_NOT_SCHEDULED
	_intro_door_knock_triggered = false
