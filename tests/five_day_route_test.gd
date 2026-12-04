extends SceneTree
const ChapterOneRoute := preload("res://tests/chapter_one_route.gd")
const ChapterTwoRoute := preload("res://tests/chapter_two_route.gd")
# Physical E inputs and real chapter/visitor/bed owners. Pre-positioning, the
# opening mission, fictional time and the four undecided objectives are fixtures.
var checks := 0
var failures := 0
var gs: Node
var game: Node
var player: CharacterBody2D

func _initialize() -> void:
	if not OS.get_environment("APPDATA").contains(".codex-runtime-verify"):
		quit(1)
		return
	run.call_deferred()

func check(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(what)

func frames(n: int) -> void:
	for i in n:
		await physics_frame

func check_dialogue_layout(ui: InteractionChoiceUI) -> void:
	check(ui.get_parent() is CanvasLayer and ui.get_canvas() != player.get_canvas(), "dialogue uses a screen-space canvas")
	check(ui.position.is_equal_approx(Vector2.ZERO) and ui.size.is_equal_approx(ui.get_viewport_rect().size), "dialogue fills the logical viewport")

func press(id: String) -> void:
	for down: bool in [true,false]:
		var e := InputEventAction.new()
		e.action = id
		e.pressed = down
		root.push_input(e,true)

func at(point: Vector2, zone: String) -> void:
	gs.set_current_zone(zone)
	player.global_position = point
	await frames(4)

func boot() -> void:
	game = load("res://scenes/game/game_root.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	player = game.get_node("player")
	await frames(4)

func run() -> void:
	gs = root.get_node("GameState")
	gs.reset_progress()
	gs.mark_intro_phone_call_done()
	gs.mark_intro_phone_call_finished()
	gs.mark_intro_door_conversation_done()
	await boot()
	for day in range(1,6):
		check(gs.campaign.day == day and not gs.campaign.entered, "new chapter day %d" % day)
		await at(Vector2(496,511),"environment_a")
		press("Interact")
		await frames(2)
		var access := game.get_node("ComputerAccess")
		if access.session == null:
			check(false,"physical desk day %d" % day)
			break
		access.session.desktop.open_app("veil")
		var chapter: Control = access.session.desktop.chapter
		if chapter == null:
			check(false,"playable chapter %d" % day)
			break
		if day == 1:
			press("ui_cancel")
			press("ui_cancel")
			await frames(3)
			press("Interact")
			await frames(2)
			access.session.desktop.open_app("veil")
			check(chapter == access.session.desktop.chapter,"live chapter survives leaving desk")
		if day == 1:
			check(await ChapterOneRoute.complete(self, chapter), "Chapter 1 traversed and completed via input")
		elif day == 2:
			check(await ChapterTwoRoute.complete(self, chapter), "Chapter 2 puzzle and exit via input")
		elif day < 5:
			check(chapter.resolve_objective(chapter.OBJECTIVES[day-1]),"fixture early objective")
		else:
			chapter.player.position = chapter.level.get_node("Entrance").position + Vector2(0,10)
			press("Interact")
			await frames(90)
			check(chapter.recognized,"final approach")
			press("Interact")
		check(gs.campaign.completed and access.session.desktop.chapter==null,"desktop after daily completion")
		press("ui_cancel")
		await frames(4)
		var now: int = gs.world_time_milliseconds
		gs.adjust_debug_world_time(21*WorldClock.MILLISECONDS_PER_HOUR-WorldClock.milliseconds_into_day(now)+1000)
		var visits = gs.campaign.visitors
		check(visits.schedule.size()==5,"night scheduled")
		if day == 1:
			# Reach one registered Human, declining earlier arrivals through the same door.
			for encounter in visits.schedule:
				gs.adjust_debug_world_time(maxi(60000,int(encounter.due)-gs.world_time_milliseconds+60000))
				await at(Vector2(781,733),"environment_a")
				press("Interact")
				await frames(2)
				var service := game.get_node("HomeVisitors")
				if not is_instance_valid(service.dialogue):
					check(false,"door dialogue via E")
					break
				check_dialogue_layout(service.dialogue)
				var is_human: bool = service.Registry.PEOPLE[encounter.id].classification=="Human"
				service.dialogue.choice_selected.emit(1 if is_human else 2,"")
				service.dialogue.close_dialogue()
				await frames(45)
				check(visits.history.has(encounter.key),"persistent actual door decision")
				if is_human:
					break
			check(visits.admitted_early_human(),"human in Day 1 history")
		var bed: Node2D = game.find_child("BedInteraction",true,false)
		await at(bed.get_node("Approach").global_position,"home.alex_bedroom")
		press("Interact")
		await frames(2)
		var cycle := game.get_node("HomeVisitors")
		if not is_instance_valid(cycle.dialogue):
			check(false,"bed via E")
			break
		check_dialogue_layout(cycle.dialogue)
		cycle.dialogue.choice_selected.emit(0,"Sleep")
		cycle.dialogue.close_dialogue()
		await frames(60)
		if day < 5:
			check(gs.campaign.day == day+1 and gs.campaign.endpoint=="","successful morning")
			game.free()
			gs.load_game()
			await boot()
			check(gs.campaign.day==day+1 and gs.campaign.visitors.admitted_early_human(),"actual reload retained history")
	check(gs.campaign.day==5 and gs.campaign.endpoint=="BRUMBY_RECOGNITION","no sixth day")
	print("RESULT five day route ",checks," checks ",failures," failures")
	game.free()
	quit(int(failures>0))
