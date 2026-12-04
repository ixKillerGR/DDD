extends SceneTree

## Standalone integration test. Run with a disposable APPDATA and Godot --headless --script.
const Clock := preload("res://scripts/Global/WorldClock.gd")
const HomeScene := "res://scenes/Environments/Home/home.tscn"
var checks := 0
var failures := 0


func _init() -> void:
	ProjectSettings.set_setting("application/config/name", "HomeLightingTest")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://"))


func _initialize() -> void:
	call_deferred("_run")


func check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		push_error("LIGHTING TEST: " + label)


func _run() -> void:
	_check_clock()
	var home: Node2D = load(HomeScene).instantiate()
	var rig := Node2D.new()
	root.add_child(rig)
	rig.add_child(home)
	var room := get_first_node_in_group("home_room_art") as Sprite2D
	var renderer := room.get_node("../HomeWindowLightRenderer") as HomeWindowLightRenderer
	var controller: Node = room.get_node("../HomeTimeOfDay")
	var profile: EnvironmentLightingProfile = controller.lighting_profile
	var panes: Array[Rect2] = controller.PANE_TEXTURE_RECTS
	check(renderer.has_valid_resources(), "Home initialized through its normal entry point")
	var art := room.texture.get_image()
	var wrong_texels := 0
	for y in int(renderer.floor_line_y):
		for x in art.get_width():
			var transparent := art.get_pixel(x, y).a < 0.5
			var in_aperture := false
			for pane in panes:
				if pane.has_point(Vector2(x + 0.5, y + 0.5)):
					in_aperture = true
					break
			if transparent != in_aperture:
				wrong_texels += 1
	check(wrong_texels == 0, "six openings match every wall texel, including alpha-60 center panes")
	var sun_seen := false
	var moon_seen := false
	for minute in 1440:
		var sample := Clock.celestial_sample(minute / 1440.0, Vector2(500, 500), 0.0, controller._visible_sky)
		for opening in panes:
			if opening.has_point(sample.position) and sample.visibility > 0.2:
				if sample.sun:
					sun_seen = true
				else:
					moon_seen = true
	check(sun_seen and moon_seen, "both source paths cross real apertures during a full day")
	var original_room_material: Material = renderer._room_original_material
	rig.position = Vector2(-115, 32)
	rig.rotation = 0.27
	rig.scale = Vector2(1.25, 0.9)
	room.rotation = -0.43
	room.scale = Vector2(-1.25, 1.7)
	room.skew = 0.12
	room.flip_h = true
	room.flip_v = true
	room.offset = Vector2(7, -11)
	controller._align_sky()
	renderer._process(0.3)
	var pixel := Vector2(227, 370)
	var expected := room.to_global(room.get_rect().end - pixel)
	check(renderer._world_to_room(expected).is_equal_approx(pixel), "CPU affine maps world feet to source texel")
	var material := room.material as ShaderMaterial
	var row_x: Vector3 = material.get_shader_parameter("room_inverse_x")
	var row_y: Vector3 = material.get_shader_parameter("room_inverse_y")
	var world := Vector3(expected.x, expected.y, 1)
	check(Vector2(row_x.dot(world), row_y.dot(world)).is_equal_approx(pixel), "shader affine equals CPU on skewed mirrored child")
	var sky := controller.get_child(0) as Control
	check(sky.global_position.is_equal_approx(room.to_global(room.get_rect().end - panes[0].position)), "sky follows the same nested affine")
	var body := Node2D.new()
	var feet := Marker2D.new()
	feet.name = "LightFeet"
	feet.position = Vector2(2, 4)
	body.add_child(feet)
	var sprite := Sprite2D.new()
	body.add_child(sprite)
	root.add_child(body)
	body.add_to_group("home_light_receiver")
	body.global_position = expected - feet.position
	renderer._process(0.3)
	var applied := sprite.material as ShaderMaterial
	check(applied != null and applied.shader == renderer.lighting_shader, "marked receiver discovered")
	check((applied.get_shader_parameter("receiver_feet") as Vector2).is_equal_approx(pixel), "preferred marker sets receiver feet")
	var ambient := Color(0.8, 0.62, 0.6, 1)
	renderer.set_ambient(ambient)
	check(material.get_shader_parameter("ambient_color") == ambient and applied.get_shader_parameter("ambient_color") == ambient, "ambient reaches active room and body immediately")
	var flash := ShaderMaterial.new()
	flash.shader = Shader.new()
	flash.shader.code = "shader_type canvas_item; void fragment() { COLOR.rgb = mix(COLOR.rgb, vec3(1.0), 0.2); }"
	sprite.material = flash
	sprite.self_modulate = Color(0.62, 0.78, 0.84)
	var untinted := sprite.self_modulate
	renderer._process(0.1)
	var tinted := sprite.self_modulate
	renderer._process(0.1)
	check(sprite.material == flash and tinted != untinted and sprite.self_modulate == tinted, "late effect keeps material; tint does not accumulate")
	renderer.set_ambient(Color(0.31, 0.46, 0.53))
	check(sprite.self_modulate != tinted, "custom effect tint refreshes with ambient alone")
	body.global_position += Vector2(9000, 0)
	renderer._process(0.1)
	check(sprite.material == flash and sprite.self_modulate == untinted, "leaving restores authored modulation")
	body.global_position = expected - feet.position
	sprite.material = null
	renderer._process(0.3)
	check(sprite.material is ShaderMaterial, "return reattaches lighting")
	var inherit := Sprite2D.new()
	inherit.use_parent_material = true
	sprite.add_child(inherit)
	renderer._process(0.1)
	check(inherit.material == null and inherit.self_modulate == Color.WHITE, "inherited lighting avoids double tint")
	sprite.material = flash
	renderer._process(0.1)
	var replacement := Color(0.3, 0.4, 0.55)
	sprite.self_modulate = replacement
	renderer.clear_lighting()
	check(sprite.material == flash and sprite.self_modulate == replacement, "external override survives teardown")
	check(not renderer.has_valid_resources() and renderer.has_configured_resources(), "clear releases initialized resources")
	check(room.material == original_room_material, "Room material restored")
	var original_mask := renderer.window_mask_texture
	renderer.window_mask_texture = null
	check(not renderer.initialize(room, profile, panes), "missing mask rejected")
	var image := Image.create_empty(4, 4, false, Image.FORMAT_RGB8)
	renderer.window_mask_texture = ImageTexture.create_from_image(image)
	check(not renderer.initialize(room, profile, panes), "wrong-sized mask rejected")
	renderer.window_mask_texture = original_mask
	var malformed: Array[Rect2] = [Rect2(60, 100, -3, 9)]
	check(not renderer.initialize(room, profile, malformed), "negative pane rejected")
	malformed = [panes[0], panes[0]]
	check(not renderer.initialize(room, profile, malformed), "overlapping panes rejected")
	malformed = [Rect2(324, 400, 20, 10)]
	check(not renderer.initialize(room, profile, malformed), "off-wall pane rejected")
	malformed = [Rect2(219, 88, 30, 55)]
	check(not renderer.initialize(room, profile, malformed), "old center opening that includes frame pixels rejected")
	var saved_transform := room.transform
	room.transform = Transform2D(Vector2.ZERO, Vector2.DOWN, Vector2.ZERO)
	check(not renderer.initialize(room, profile, panes), "singular transform rejected")
	room.transform = saved_transform
	renderer.static_occluders = [AABB(Vector3(215, 332, 0), Vector3(28, 13, 42))]
	check(renderer.initialize(room, profile, panes), "valid recreation with prop box")
	renderer.apply_lighting(Vector2.DOWN, Color.WHITE, 1.0, 1.0, 0.5)
	check(renderer._occlusion(229, 150, 0, -1) > 0.95, "box blocks a floor ray behind the prop")
	check(renderer._occlusion(229, 150, 50, -1) < 0.01, "ray above box clears it")
	check(renderer._occlusion(300, 150, 0, -1) < 0.01, "lateral floor ray clears box")
	renderer.apply_lighting(Vector2.UP, Color.WHITE, 1.0, 1.0, 0.5)
	check(renderer.get_lighting_state().intensity == 0.0, "source behind window produces no direct light")
	renderer.apply_lighting(Vector2.RIGHT, Color.WHITE, 1.0, 1.0, 0.5)
	check(renderer.get_lighting_state().intensity == 0.0, "grazing ray is finite and inactive")
	renderer.apply_lighting(Vector2.DOWN, Color.WHITE, 1.0, 1.0, -0.5)
	check(renderer.get_lighting_state().intensity == 0.0, "source below horizon produces no direct light")
	renderer.apply_lighting(Vector2.DOWN, Color.WHITE, 1.0, 1.0)
	var extra: Array[Node2D] = []
	for i in 6:
		var other := Node2D.new()
		other.add_child(Sprite2D.new())
		root.add_child(other)
		other.add_to_group("home_light_receiver")
		other.global_position = HomeWindowLightRenderer.texture_to_world(room) * Vector2(130 + i * 10, 365) - renderer.fallback_feet_offset
		extra.append(other)
	renderer._process(0.3)
	check(renderer._caster_count == 4 and renderer._receivers.size() == 7, "overflow keeps seven receivers with four bounded dynamic shadow slots")
	var replacement_room := CanvasItemMaterial.new()
	room.material = replacement_room
	extra[0].free()
	renderer._process(0.3)
	check(renderer._receivers.size() == 6, "freed receiver removed")
	renderer.clear_lighting()
	check(room.material == replacement_room, "Room material replaced by gameplay survives clear")
	check(renderer.initialize(room, profile, panes), "room can start after external material change")
	renderer.apply_lighting(Vector2.DOWN, Color.WHITE, 1.0, 1.0)
	home.free()
	check(sprite.material == flash and sprite.self_modulate == replacement, "persistent body survives Home's exit")
	check(is_instance_valid(body), "persistent body still exists")
	for other in extra:
		if is_instance_valid(other):
			other.free()
	body.free()
	rig.free()
	print("HOME LIGHTING ", checks, " checks, ", failures, " failures")
	quit(int(failures > 0))


func _check_clock() -> void:
	for value: Variant in [NAN, INF, -INF, -1, 1.25, 9_007_199_254_740_992]:
		check(Clock.coerce_saved_time(value) == Clock.DEFAULT_START_TIME_MILLISECONDS, "reject malformed time " + str(value))
	for minute: int in [269,270,271,389,390,391,509,510,511,1019,1020,1021,1139,1140,1141,1199,1200,1201,1259,1260,1261,1439,0,1]:
		var progress := Clock.day_progress(minute * 60000)
		var following := Clock.day_progress((minute + 1) * 60000)
		var a := Clock.celestial_sample(progress, Vector2(500, 500))
		var b := Clock.celestial_sample(following, Vector2(500, 500))
		var light_a: Vector2 = a.direction * float(a.visibility)
		var light_b: Vector2 = b.direction * float(b.visibility)
		check(light_a.distance_to(light_b) < 0.08 and absf(Clock.daylight_factor(progress) - Clock.daylight_factor(following)) < 0.015 and absf(Clock.sunset_factor(progress) - Clock.sunset_factor(following)) < 0.03, "continuous lighting near minute " + str(minute))
	var away := Clock.celestial_sample(0.5, Vector2(500, 500), PI)
	check(away.visibility == 0.0, "oppositely oriented window rejects the noon source")
