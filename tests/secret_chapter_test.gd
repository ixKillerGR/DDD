extends SceneTree
var checks := 0
var failures := 0
var session: CanvasLayer

func _initialize() -> void:
	if not OS.get_environment("APPDATA").contains(".codex-runtime-verify"):
		push_error("Isolated APPDATA required")
		quit(1)
		return
	run.call_deferred()

func check(ok: bool, description: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		push_error(description)

func action(id: String, pressed: bool) -> void:
	var event := InputEventAction.new()
	event.action = id
	event.pressed = pressed
	root.push_input(event,true)

func run() -> void:
	var gs := root.get_node("GameState")
	gs.reset_progress()
	for day in range(1,6):
		# Explicit day-start fixture until sleep and the early authored objectives exist.
		gs.campaign.load_from_data({"day":day, "history_known":true})
		session = load("res://scripts/computer/ComputerSession.gd").new()
		root.add_child(session)
		await process_frame
		check(not gs.campaign.entered, "desktop alone")
		session.desktop.open_app("veil")
		var chapter: Control = session.desktop.chapter
		if chapter == null:
			check(false,"chapter launch %d" % day)
			break
		check(gs.campaign.entered and not gs.campaign.completed,"successful playable entry")
		check(chapter.field.world_2d != root.world_2d,"isolated world")
		var p: CharacterBody2D = chapter.player
		var initial := p.position
		action("right",true)
		for i in 18:
			await physics_frame
		action("right",false)
		check(p.position.x > initial.x+12,"normal routed movement")
		check(p.sprite.frame / 3 == 2, "directional animation")
		var before: Vector2 = p.position
		action("ui_cancel",true)
		check(session.desktop.chapter == null,"return to desktop")
		for i in 4:
			await physics_frame
		check(p.position == before,"suspended simulation")
		check(chapter.field.render_target_update_mode == SubViewport.UPDATE_DISABLED, "suspended rendering disabled")
		session.desktop.open_app("veil")
		check(session.desktop.chapter == chapter,"same live chapter")
		check(chapter.field.render_target_update_mode == SubViewport.UPDATE_WHEN_VISIBLE, "resumed rendering enabled")
		check(not chapter.resolve_objective(&"unrelated"),"wrong objective rejected")
		if day == 1:
			p.position = Vector2(7,250)
			action("left",true)
			for i in 12:
				await physics_frame
			action("left",false)
			check(p.position.x >= 4.8, "walkable area respects bounds")
		if day == 2:
			p.position = Vector2(160,120)
			action("right",true)
			for i in 22:
				await physics_frame
			action("right",false)
			check(p.position.x < 168, "interior wall collision")
		if day == 3:
			check(chapter.watcher.position == chapter.level.get_node("WatcherStart").position,"distant watcher stays put")
		if day == 4:
			check(chapter.watcher.position.distance_to(chapter.level.get_node("WatcherStart").position) > 6,"pursuit advances")
		if DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
			check(chapter.field.get_texture().get_image().save_png(OS.get_environment("APPDATA").path_join("chapter%d.png" % day)) == OK,"frame capture")
		if day == 5:
			action("Interact",true)
			check(not chapter.final_approach and not chapter.resolve_objective(&"brumby_recognition"),"distant entrance and early recognition rejected")
			p.position = chapter.level.get_node("Entrance").position
			await physics_frame
			check(not chapter.final_approach,"door proximity alone")
			action("Interact",true)
			for i in 85:
				await physics_frame
			check(chapter.recognized and chapter.message.text == "...Is your last name... Brumby?", "voluntary recognition")
			action("Interact",true)
		else:
			check(chapter.resolve_objective(chapter.OBJECTIVES[day-1]),"fixture authored completion interface")
		check(session.desktop.chapter == null and gs.campaign.completed,"desktop after completion")
		session.desktop.open_app("veil")
		check(session.desktop.chapter == null, "no daily replay")
		check(session.chapter_notice.visible, "completion notice displayed")
		action("ui_accept", true)
		action("ui_accept", false)
		check(not session.chapter_notice.visible, "notice dismisses with confirm")
		var file := FileAccess.open(gs.SAVE_PATH,FileAccess.READ)
		var record: Dictionary = JSON.parse_string(file.get_as_text())
		file.close()
		check(record.story_data.campaign.completed and record.story_data.campaign.day == day,"atomic persisted completion")
		session.free()
		await process_frame
	# A saved entry without a live level must not lock the desktop or alter progression.
	gs.campaign.load_from_data({"day":1, "entered":true, "completed":false, "history_known":true})
	session = load("res://scripts/computer/ComputerSession.gd").new()
	root.add_child(session)
	await process_frame
	session.desktop.open_app("veil")
	check(session.chapter_notice.visible and session.desktop.chapter == null, "interrupted notice displayed")
	action("ui_cancel", true)
	action("ui_cancel", false)
	check(not session.chapter_notice.visible and gs.campaign.entered and not gs.campaign.completed, "notice dismisses without changing entry")
	session.free()
	print("RESULT chapters ",checks," checks ",failures," failures")
	quit(int(failures > 0))
