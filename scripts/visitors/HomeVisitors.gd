extends CanvasLayer

# Keep dialogue controls in viewport space, independent of the gameplay camera.

const Registry := preload("res://scripts/visitors/VisitorRegistry.gd")
const Dialogue := preload("res://scenes/ui/interaction/InteractionChoiceUI.tscn")
const ENTRY := Vector2(781,706)
const PLACES := [Vector2(530,630), Vector2(578,607), Vector2(627,647), Vector2(668,604), Vector2(709,645)]
var player: PlayerController
var door: Node
var living: Node2D
var guests := {}
var dialogue: InteractionChoiceUI
var knock := AudioStreamPlayer2D.new()
var _displayed := ""
var _minute := -1
var _terminal := false

func attach(home: Node, actor: PlayerController) -> void:
	player = actor
	door = home.find_child("Exit_Door",true,false)
	living = door.get_parent().get_parent()
	door.story_interaction_pressed.connect(_answer)
	home.find_child("BedInteraction",true,false).interacted.connect(_bed)
	living.add_child(knock)
	knock.global_position = ENTRY
	knock.stream = AudioManager.get_door_knock_stream()
	knock.bus = &"SFX"
	for id: String in GameState.campaign.visitors.inside:
		_spawn(id,false)
	GameState.world_time_changed.connect(_clock)
	_clock.call_deferred(GameState.world_time_milliseconds)
	if GameState.campaign.endpoint != "":
		_show_endpoint.call_deferred()

func _clock(now: int) -> void:
	if GameState.campaign.endpoint != "" or not GameState.has_intro_door_conversation_done() or not GameState.is_gameplay_session_active():
		return
	var minute: int = now / WorldClock.MILLISECONDS_PER_MINUTE
	if minute == _minute:
		return
	_minute = minute
	var visits := GameState.campaign.visitors
	if visits.is_night(now):
		if visits.schedule.is_empty():
			GameState.commit_campaign(visits.plan.bind(GameState.campaign.day,now))
		var next := visits.next_due(now)
		if next != "":
			GameState.commit_campaign(visits.register_knock.bind(now,next))
	_refresh_door()

func _refresh_door() -> void:
	var current := GameState.campaign.visitors.pending
	if current == _displayed:
		return
	_displayed = current
	if current == "":
		door.end_story_interaction()
		knock.stop()
	else:
		door.begin_story_interaction()
		if knock.stream != null:
			knock.play()

func _available() -> bool:
	return not _terminal and not is_instance_valid(dialogue) and not player.is_input_locked() and not get_tree().paused and not get_parent().is_interaction_blocked()

func _talk(line: String, speaker: String, choices: Array[String], selected: Callable = Callable()) -> void:
	dialogue = Dialogue.instantiate()
	add_child(dialogue)
	if selected.is_valid():
		dialogue.choice_selected.connect(func(index: int, _text: String): selected.call(index),CONNECT_ONE_SHOT)
	dialogue.start_dialogue([{"speaker":speaker,"text":line}],player,choices)

func _answer() -> void:
	if _available():
		_conversation(false)

func _conversation(questioned: bool) -> void:
	var e := GameState.campaign.visitors.current()
	if e.is_empty():
		return
	var p: Resource = Registry.PEOPLE[e.id]
	var options: Array[String] = ["Admit","Refuse"]
	if not questioned:
		options.push_front("Ask about the walk")
	_talk(p.answer if questioned else p.greeting,p.full_name,options,func(index: int):
		if not questioned and index == 0:
			dialogue.tree_exited.connect(_conversation.bind(true),CONNECT_ONE_SHOT | CONNECT_DEFERRED)
			return
		var admit := index == (0 if questioned else 1)
		if GameState.commit_campaign(GameState.campaign.visitors.decide.bind(e.key,admit)):
			_refresh_door()
			if admit:
				_spawn(e.id,true))

func _spawn(id: String, entering: bool) -> void:
	var scene := load("res://scenes/visitors/%s.tscn" % id) as PackedScene
	var guest := scene.instantiate() as CharacterBody2D
	living.add_child(guest)
	guest.global_position = ENTRY
	var slot := Registry.PEOPLE.keys().find(id)
	guest.settle(PLACES[slot],entering)
	guests[id] = guest

func _unhandled_input(event: InputEvent) -> void:
	if not event.is_action_pressed("Interact") or event.is_echo() or not _available():
		return
	for id: String in guests:
		var guest: CharacterBody2D = guests[id]
		if guest.resting and guest.global_position.distance_to(player.global_position) <= 39:
			get_viewport().set_input_as_handled()
			var p: Resource = Registry.PEOPLE[id]
			_talk(p.answer,p.full_name,["Stay","Ask to leave"],func(index: int):
				if index == 1 and GameState.commit_campaign(GameState.campaign.visitors.depart.bind(id)):
					guests.erase(id)
					guest.exit_house(ENTRY))
			return

func _bed() -> void:
	if not _available():
		return
	if not GameState.campaign.visitors.is_night(GameState.world_time_milliseconds):
		_talk("It's too early to sleep.", "", [])
		return
	if GameState.campaign.visitors.pending != "":
		_talk("Someone is still at the door.", "", [])
		return
	_talk("Go to sleep?", "", ["Sleep","Stay awake"],func(index: int):
		if index == 0:
			dialogue.tree_exited.connect(_sleep,CONNECT_ONE_SHOT | CONNECT_DEFERRED))

func _sleep() -> void:
	if not is_inside_tree():
		return
	if GameState.sleep_at_home():
		if GameState.campaign.endpoint != "":
			_show_endpoint()
	elif GameState.campaign.entered and not GameState.campaign.completed:
		_talk("I haven't finished the game yet.", "", [])
	else:
		_talk("Sleep is unavailable.", "", [])

func _show_endpoint() -> void:
	if _terminal:
		return
	_terminal = true
	player.acquire_input_lock(&"campaign_endpoint")
	add_to_group(&"house_input_modal")
	add_to_group(&"pause_blocker")
	var title := "Game over" if GameState.campaign.endpoint == "IMPOSTER_SLEEP_DEATH" else "End of current story"
	_talk(title, "", ["Main menu"],func(_index: int): get_parent().call_deferred("_return_to_main_menu"))

func _exit_tree() -> void:
	if _terminal and is_instance_valid(player):
		player.release_input_lock(&"campaign_endpoint")
