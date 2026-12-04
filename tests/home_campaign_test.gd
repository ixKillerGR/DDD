extends SceneTree
const ChapterOneRoute := preload("res://tests/chapter_one_route.gd")
var checks := 0
var failures := 0
var gs: Node
var game: Node
var player: CharacterBody2D
var bag: CanvasLayer
var visitors: Node

func _initialize() -> void:
	if not OS.get_environment("APPDATA").contains(".codex-runtime-verify"):
		quit(1)
		return
	run.call_deferred()

func check(ok: bool, name_: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(name_)

func frames(n: int) -> void:
	for i in n:
		await physics_frame

func key(name_: String) -> void:
	for down: bool in [true,false]:
		var event := InputEventAction.new()
		event.action = name_
		event.pressed = down
		root.push_input(event,true)

func boot() -> void:
	game = load("res://scenes/game/game_root.tscn").instantiate()
	root.add_child(game)
	current_scene = game
	player = game.get_node("player")
	bag = game.get_node("HomeInventory")
	visitors = game.get_node("HomeVisitors")
	await frames(5)

func run() -> void:
	gs = root.get_node("GameState")
	gs.reset_progress()
	await boot()
	check(bag.pickups.size()==10 and gs.inventory.slots.count(null)==13,"new game contents")
	var zones := {"Kitchen":"home.kitchen","Bathroom":"home.bathroom","AlexBedroom":"home.alex_bedroom","Upstairs":"home.upstairs_hallway","LivingRoom":"environment_a"}
	for id: String in bag.pickups.keys():
		var point: Area2D = bag.pickups[id]
		gs.set_current_zone(zones[point.item.room])
		check(point.collision_layer == 0 and not point.has_node("FloorFootprint"), "pickup remains nonblocking: " + id)
		var art: Sprite2D = point.artwork
		check(art.z_index == player.get_node("AnimatedSprite2D").z_index and art.is_greater_than(game.get_node("WorldContainer")) and player.is_greater_than(art), "pickup draws before Alex: " + id)
		if id == "household_note_phone":
			var start := player.global_transform
			start.origin = art.global_position + Vector2(0, 30)
			check(not player.test_move(start, Vector2(0, -30)), "Alex can walk directly across household note")
		player.global_position = point.global_position+Vector2(0,12)
		await frames(6)
		check(point.reachable and point.overlaps_body(player),"actual body reaches "+id)
		key("Interact")
		await frames(3)
		check(gs.inventory.collected.has(point.item.placement) if is_instance_valid(point) else not bag.pickups.has(id),"single E collects "+id)
		check(not bag.panel_open,"pickup excludes panel "+id)
	gs.set_current_zone("environment_a")
	player.global_position = Vector2(597,582)
	await frames(5)
	key("Interact")
	await frames(21)
	check(bag.panel_open and player.is_input_locked(),"inventory owns E")
	if bag.panel_open:
		for i in 10:
			if gs.inventory.slots[i]==null:
				continue
			var click := InputEventMouseButton.new()
			click.button_index = MOUSE_BUTTON_RIGHT
			click.pressed = true
			click.position = bag.buttons[i].get_global_rect().get_center()
			root.push_input(click,true)
			check(bag._overlay != null,"slot menu %d" % i)
			bag._view()
			check(not bag.strip.visible and not root.get_node("ObjectiveUI").visible,"inspection %d" % i)
			if DisplayServer.get_name()!="headless" and i in [0,1]:
				await RenderingServer.frame_post_draw
				root.get_texture().get_image().save_png(OS.get_environment("APPDATA").path_join("inspect%d.png" % i))
			key("ui_cancel")
			await frames(21)
			check(not player.is_input_locked(),"inspection restores gameplay")
			key("Interact")
			await frames(21)
		bag._selected = 0
		if gs.inventory.slots[0] != null:
			bag._instance = gs.inventory.slots[0].instance
			bag._menu(true)
			bag._clear_overlay()
			check(gs.inventory.slots[0]!=null,"cancel discard")
			bag._discard()
			check(gs.inventory.slots[0]==null and gs.inventory.collected.size()==10,"discard keeps ledger")
		key("Interact")
		await frames(21)
	game.free()
	gs.load_game()
	await boot()
	check(bag.pickups.is_empty() and gs.inventory.slots.count(null)==4,"reload preserves holes and collected placements")
	var data := gs.inventory.to_save_data() as Dictionary
	for i in 13:
		if gs.inventory.slots[i]==null:
			gs.inventory.pickup("shopping_receipt","qa_%d" % i)
	check(not gs.inventory.pickup("shopping_receipt","qa_full") and not gs.inventory.collected.has("qa_full"),"full rejects without collecting")
	gs.inventory.load_from_data(data)
	gs.mark_intro_phone_call_done()
	gs.mark_intro_phone_call_finished()
	gs.mark_intro_door_conversation_done()
	gs.adjust_debug_world_time(4*3600000)
	var c = gs.campaign
	var v = c.visitors
	check(v.schedule.size()==5,"first night schedules five")
	var access := game.get_node("ComputerAccess")
	access.open()
	var now: int = gs.world_time_milliseconds
	var next: int = int(v.schedule[0].due) if not v.schedule.is_empty() else now
	gs.adjust_debug_world_time(maxi(1,next-now+60000))
	check(v.pending!="" and access.session!=null,"pending knock preserves desktop")
	var first_key: String = v.pending
	gs.adjust_debug_world_time(3600000)
	check(v.pending==first_key,"later arrival cannot overwrite knock")
	access.session.desktop.open_app("veil")
	check(access.session.desktop.chapter != null,"chapter launch during knock")
	if access.session.desktop.chapter != null:
		check(await ChapterOneRoute.complete(self, access.session.desktop.chapter), "Chapter 1 walked and completed during knock")
	access.close()
	await frames(3)
	access.open()
	check(access.session==null,"new computer session waits on knock")
	for i in 5:
		var e: Dictionary = v.current()
		if e.is_empty():
			if i >= v.schedule.size(): break
			gs.adjust_debug_world_time(maxi(60000,int(v.schedule[i].due)-int(gs.world_time_milliseconds)+60000))
			e = v.current()
		if e.is_empty(): break
		visitors._answer()
		var ui: Node = visitors.dialogue
		check(is_instance_valid(ui),"door offers decision")
		if not is_instance_valid(ui): break
		ui.choice_selected.emit(1,"Admit")
		ui.close_dialogue()
		await frames(50)
		check(v.inside.has(e.id) and v.history[e.key].admitted,"admitted "+str(e.id))
		var guest: Node = visitors.guests[e.id]
		check(guest.get_node("Sprite").sprite_frames.get_animation_names().size()==8,"eight named animations")
		check(guest.global_position.distance_to(visitors.ENTRY)>2,"guest enters on foot")
		gs.adjust_debug_world_time(60000)
	check(v.inside.size()==5,"five actual visitors")
	for guest: Node in visitors.guests.values():
		for facing: String in ["down","left","up","right"]:
			check(guest.get_node("Sprite").sprite_frames.get_frame_count("walk_"+facing)==4,"four authored walk frames "+facing)
	await frames(620)
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(OS.get_environment("APPDATA").path_join("visitors.png"))
	for id: String in visitors.guests:
		check(visitors.guests[id].resting,"settled "+id)
	check(v.admitted_early_human() and v.imposter_inside(),"distinct human history and imposter occupancy")
	var snapshot: Dictionary = c.to_save_data()
	c.entered = false
	c.completed = false
	check(c.resolve_sleep() and c.endpoint=="DAILY_SECRET_GAME_NOT_ENTERED","entry failure precedes imposter")
	c.load_from_data(snapshot)
	c.completed = false
	check(not c.resolve_sleep() and c.endpoint=="","incomplete is nonterminal")
	c.load_from_data(snapshot)
	check(c.resolve_sleep() and c.endpoint=="IMPOSTER_SLEEP_DEATH","imposter distinct sleep death")
	c.load_from_data(snapshot)
	for id: String in v.inside.keys():
		v.depart(id)
	check(v.admitted_early_human() and not v.imposter_inside(),"departure preserves history")
	check(gs.sleep_at_home() and c.day==2 and not c.entered,"actual morning transition")
	check(WorldClock.hour_24(gs.world_time_milliseconds)==6,"wake clock")
	c.load_from_data({"day":2,"entered":true,"completed":true,"history_known":true})
	check(c.resolve_sleep() and c.day==2 and c.endpoint=="NO_HUMAN_ADMITTED_BY_DAY_3","Day 3 distinct endpoint")
	check(not c.resolve_sleep(),"terminal cannot run twice")
	c.load_from_data({"day":2,"entered":true,"completed":true,"history_known":false})
	check(not c.resolve_sleep() and c.endpoint=="","unknown legacy admissions safe")
	gs.reset_progress()
	check(gs.inventory.collected.is_empty() and c.day==1 and c.visitors.history.is_empty(),"new game reset")
	print("RESULT house campaign ",checks," checks ",failures," failures")
	game.free()
	quit(int(failures>0))
