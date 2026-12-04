extends CanvasLayer

## Persistent GameRoot HUD. It only formats GameState's authoritative value;
## it does not maintain a second clock or process independently.
@onready var time_label: Label = $Root/Panel/Margin/TimeLabel

var _last_displayed_time: String = ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	if not GameState.world_time_changed.is_connected(_on_world_time_changed):
		GameState.world_time_changed.connect(_on_world_time_changed)
	_on_world_time_changed(GameState.world_time_milliseconds)


func _exit_tree() -> void:
	if is_instance_valid(GameState) and GameState.world_time_changed.is_connected(_on_world_time_changed):
		GameState.world_time_changed.disconnect(_on_world_time_changed)


func _on_world_time_changed(world_time_milliseconds: int) -> void:
	var formatted_time: String = WorldClock.format_time(world_time_milliseconds)
	if formatted_time == _last_displayed_time:
		return
	_last_displayed_time = formatted_time
	time_label.text = formatted_time
