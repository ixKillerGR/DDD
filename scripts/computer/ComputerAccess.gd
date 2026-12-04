extends Node
const Session := preload("res://scripts/computer/ComputerSession.gd")
const DESK := ^"📁 Environments/🛋️ LivingRoom/🚪 Interactions/Computer_Area"
var session: CanvasLayer
var _live_chapter: Control
var _player: PlayerController
var _token: StringName

func attach(home: Node, player: PlayerController) -> void:
	_player = player
	home.get_node(DESK).interacted.connect(open)

func open() -> void:
	if GameState.campaign.endpoint != "" or (GameState.campaign.completed and GameState.campaign.visitors.pending != ""):
		return
	if is_instance_valid(session) or _player.is_input_locked() or get_tree().paused:
		return
	if get_parent().is_interaction_blocked() or GameState.is_saving_blocked():
		return
	_token = _player.acquire_input_lock(&"home_computer")
	session = Session.new()
	session.name = "ComputerSession"
	add_child(session)
	if is_instance_valid(_live_chapter):
		if _live_chapter.day == GameState.campaign.day and not GameState.campaign.completed:
			session.accept_live_chapter(_live_chapter)
		else:
			_live_chapter.queue_free()
		_live_chapter = null
	session.leave_requested.connect(close)
	session.tree_exiting.connect(_release,CONNECT_ONE_SHOT)

func close() -> void:
	if is_instance_valid(session) and not session.is_queued_for_deletion():
		_live_chapter = session.detach_live_chapter()
		if _live_chapter != null:
			_live_chapter.reparent(self, false)
		session.queue_free()

func _release() -> void:
	if is_instance_valid(_player) and not _token.is_empty():
		_player.release_input_lock(_token)
	_token = &""
	session = null
