extends SceneTree
var checks := 0
var failures := 0
var session: CanvasLayer
const ChapterOneRoute := preload("res://tests/chapter_one_route.gd")
const ChapterTwoRoute := preload("res://tests/chapter_two_route.gd")
var chapter_one_completions := 0
var chapter_one_cancels := 0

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
		if day == 1:
			check(initial.is_equal_approx(Vector2(45, 254)), "Chapter 1 arrival")
			check(chapter.field.get_camera_2d() != null and chapter.field.size == Vector2i(320, 240), "Chapter 1 camera and logical viewport")
			check(not gs.campaign.completed and not chapter._at_chapter_one_exit(), "not completed at arrival")
			check(not chapter.resolve_objective(&"somewhere_else_exit"), "distant direct completion rejected")
			action("Interact", true)
			action("Interact", false)
			check(not gs.campaign.completed, "distant interaction rejected")
			chapter.completed.connect(func(): chapter_one_completions += 1)
			chapter.return_requested.connect(func(): chapter_one_cancels += 1)
			await capture_chapter_one("arrival")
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
			check(chapter_one_cancels == 1 and chapter_one_completions == 0 and not gs.campaign.completed, "cancel does not complete")
			await exercise_chapter_one(chapter)
		if day == 2:
			check(not chapter.resolve_objective(&"interior_exit"), "unsolved interior cannot complete")
			await ChapterTwoRoute.reset(self)
			check(await ChapterOneRoute.walk_to(self, chapter, Vector2(40, 300)), "walk around lower crate")
			check(await ChapterOneRoute.walk_to(self, chapter, Vector2(40, 259)), "interior gate approach")
			await ChapterTwoRoute.push(self, "right", 120)
			check(p.position.x > 160 and p.position.x < 168 and not chapter.interior.solved, "locked gate blocks player")
			action("Interact", true)
			action("Interact", false)
			check(not gs.campaign.completed, "locked gate interaction does not complete")
			check(await ChapterTwoRoute.solve(self, chapter), "both crates seated and exit reached by input")
			check(chapter.interior.plate_count() == 2 and not gs.campaign.completed, "puzzle solved without automatic completion")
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
		elif day == 1:
			check(chapter._at_chapter_one_exit() and chapter.message.text == chapter.CHAPTER_ONE_EXIT_HINT, "exit hint at destination")
			# Use the physical E key, not a direct completion call.
			for down: bool in [true, false]:
				var key := InputEventKey.new()
				key.physical_keycode = KEY_E
				key.pressed = down
				root.push_input(key, true)
			check(chapter_one_completions == 1 and chapter.finished and p.velocity == Vector2.ZERO and not p.is_physics_processing(), "one completion stops gameplay")
			check(not chapter.resolve_objective(&"somewhere_else_exit") and chapter_one_completions == 1, "duplicate completion rejected")
			await capture_chapter_one("desktop")
		elif day == 2:
			action("Interact", true)
			action("Interact", false)
			check(gs.campaign.completed and chapter.finished, "interior exit completes through E")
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
	# Simulate process loss: destroy the live scene, then reload the durable save.
	# Every day must be recoverable without resetting any campaign fields.
	for day in range(1, 6):
		gs.campaign.load_from_data({"day":day, "history_known":true})
		session = load("res://scripts/computer/ComputerSession.gd").new()
		root.add_child(session)
		await process_frame
		session.desktop.open_app("veil")
		check(session.desktop.chapter != null and gs.campaign.entered, "entry before interruption %d" % day)
		if session.desktop.chapter == null:
			session.free()
			continue
		var saved_campaign: Dictionary = gs.campaign.to_save_data()
		check(gs.save_game(), "persist entered chapter for recovery %d" % day)
		session.free()
		# Also exercise actual primary-file damage on an explicitly isolated profile.
		if day == 3:
			var save_path := ProjectSettings.globalize_path(gs.SAVE_PATH)
			if save_path.contains(".codex-runtime-verify"):
				var damaged := FileAccess.open(gs.SAVE_PATH, FileAccess.WRITE)
				check(damaged != null, "isolated primary corruption fixture")
				if damaged != null:
					damaged.store_string("incomplete save")
					damaged.close()
			else:
				check(false, "refusing corruption fixture outside isolated profile")
		gs.load_game()
		await process_frame
		check(gs.campaign.to_save_data() == saved_campaign, "reload preserves campaign %d" % day)
		session = load("res://scripts/computer/ComputerSession.gd").new()
		root.add_child(session)
		await process_frame
		session.desktop.open_app("veil")
		var recovered: Control = session.desktop.chapter
		check(recovered != null, "interrupted chapter reopens %d" % day)
		if recovered != null:
			check(recovered.day == day and recovered.player.position.is_equal_approx(recovered.level.get_node("Arrival").position), "same chapter restarts at arrival %d" % day)
			check(gs.campaign.to_save_data() == saved_campaign, "restart does not mutate campaign %d" % day)
			session.desktop.open_app("veil")
			check(session.desktop.chapter == recovered, "no duplicate recovered chapter %d" % day)
			if day != 5:
				if day == 1:
					check(await ChapterOneRoute.complete(self, recovered), "recovered chapter 1 walked to exit")
				elif day == 2:
					check(await ChapterTwoRoute.complete(self, recovered), "recovered interior puzzle completed by input")
				else:
					check(recovered.resolve_objective(recovered.OBJECTIVES[day-1]), "recovered chapter completes %d" % day)
				check(gs.campaign.completed and not gs.campaign.complete(day), "completion remains single-use %d" % day)
			else:
				check(not recovered.resolve_objective(&"brumby_recognition"), "recovery cannot bypass final recognition")
				recovered.player.position = recovered.level.get_node("Entrance").position
				action("Interact", true)
				action("Interact", false)
				for i in 85:
					await physics_frame
				check(recovered.recognized, "recovered final recognition")
				if recovered.recognized:
					action("Interact", true)
					action("Interact", false)
					check(gs.campaign.completed, "recovered final chapter completes")
		session.free()
		await process_frame
	print("RESULT chapters ",checks," checks ",failures," failures")
	quit(int(failures > 0))

func capture_chapter_one(stage: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var path := OS.get_environment("APPDATA").path_join("chapter1_" + stage + ".png")
	check(root.get_texture().get_image().save_png(path) == OK, "monitor capture " + stage)

func exercise_chapter_one(chapter: Control) -> void:
	var p: CharacterBody2D = chapter.player
	check(await ChapterOneRoute.walk_to(self, chapter, Vector2(45, 254)), "return to arrival by input")
	for spec in [[ "right", Vector2.RIGHT, 2 ], [ "left", Vector2.LEFT, 1 ], [ "up", Vector2.UP, 3 ], [ "down", Vector2.DOWN, 0 ]]:
		var origin := p.position
		action(spec[0], true)
		for i in 12:
			await physics_frame
		action(spec[0], false)
		await physics_frame
		await physics_frame
		var displacement: Vector2 = p.position - origin
		var direction: Vector2 = spec[1]
		check(displacement.dot(direction) > 12.0 and absf(displacement.cross(direction)) < 1.0, "cardinal movement " + spec[0])
		check(p.sprite.frame == int(spec[2]) * 3 + 1, "idle direction " + spec[0])
		check(p.velocity == Vector2.ZERO, "release stops " + spec[0])
	var diagonal_origin := p.position
	action("right", true)
	action("up", true)
	for i in 12:
		await physics_frame
	action("right", false)
	action("up", false)
	await physics_frame
	var diagonal: Vector2 = p.position - diagonal_origin
	check(diagonal.x > 7.0 and diagonal.y < -7.0 and diagonal.length() < 19.5, "normalized diagonal")
	check(await ChapterOneRoute.walk_to(self, chapter, Vector2(45, 254)), "return after movement checks")
	check(await ChapterOneRoute.walk_to(self, chapter, Vector2(8, 254)), "left boundary approach")
	action("left", true)
	for i in 12:
		await physics_frame
	action("left", false)
	check(p.position.x >= 4.8 and p.position.x < 7.0, "left boundary")
	check(await ChapterOneRoute.walk_to(self, chapter, Vector2(8, 8)), "north edge reachable")
	action("up", true)
	for i in 12:
		await physics_frame
	action("up", false)
	check(p.position.y >= 4.8 and p.position.y < 7.0, "top boundary")
	check(await ChapterOneRoute.walk_to(self, chapter, Vector2(8, 424)), "south edge reachable")
	action("down", true)
	for i in 12:
		await physics_frame
	action("down", false)
	check(p.position.y <= 427.2 and p.position.y > 425.0, "bottom boundary")
	check(await ChapterOneRoute.walk_to(self, chapter, Vector2(8, 254)), "return through western clearing")
	check(await ChapterOneRoute.walk_to(self, chapter, Vector2(173, 254)), "approach tree from path")
	action("up", true)
	for i in 40:
		await physics_frame
	action("up", false)
	check(p.position.y >= 220.8 and p.position.y <= 224.0, "tree trunk physically blocks movement")
	await capture_chapter_one("trunk")
	check(await ChapterOneRoute.walk_to(self, chapter, Vector2(173, 254)), "walk back around trunk")
	check(await ChapterOneRoute.walk_to(self, chapter, Vector2(296, 254)), "western path traversed")
	check(await ChapterOneRoute.walk_to(self, chapter, Vector2(296, 136)), "bend traversed")
	await capture_chapter_one("bend")
	check(await ChapterOneRoute.walk_to(self, chapter, Vector2(676, 136)), "eastern path reaches exit")
	check(not chapter.finished, "arrival at exit does not auto-complete")
	check(await ChapterOneRoute.walk_to(self, chapter, Vector2(696, 136)), "east edge approach")
	action("right", true)
	for i in 12:
		await physics_frame
	action("right", false)
	check(p.position.x <= 699.2 and p.position.x > 697.0, "right boundary")
	# Reproduce the reported failure: remain at the far boundary, then move
	# to the lower paving edge. The old circular range rejected this point.
	check(await ChapterOneRoute.walk_to(self, chapter, Vector2(699, 156)), "far lower exit edge reachable")
	await physics_frame
	check(chapter._at_chapter_one_exit() and chapter.message.text == chapter.CHAPTER_ONE_EXIT_HINT, "prompt remains visible at far lower edge")
	check(await ChapterOneRoute.walk_to(self, chapter, Vector2(699, 116)), "far upper exit edge reachable")
	await physics_frame
	check(chapter._at_chapter_one_exit() and chapter.message.text == chapter.CHAPTER_ONE_EXIT_HINT, "prompt remains visible at far upper edge")
	check(not chapter.finished, "exit still requires deliberate interaction")
	await capture_chapter_one("exit")
