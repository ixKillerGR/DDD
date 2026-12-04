extends SceneTree

## Focused checks for data-driven atmosphere settings and renderer wiring.
## This never starts GameRoot or reads/writes game save data.

const PROFILE_NAME := "HorrorAtmosphereModelTest"
var _checks: int = 0
var _failures: int = 0


func _init() -> void:
	ProjectSettings.set_setting("application/config/name", PROFILE_NAME)


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var slide := CutsceneSlide.new()
	_check(slide.atmosphere_tint == Color(0.78, 0.81, 0.82, 1.0), "CutsceneSlide retains a safe neutral tint default")

	var data := load("res://resources/Cutscenes/Introduction/introduction_data.tres") as CutsceneData
	var presentation_scene := load("res://scenes/Cutscenes/cutscene_presentation.tscn") as PackedScene
	var presentation := presentation_scene.instantiate() as CutscenePresentation
	presentation.data = data
	_check(bool(presentation.call("_validate_data")), "all authored Introduction tints and strengths validate")
	var invalid_data := data.duplicate(true) as CutsceneData
	var invalid_slide := invalid_data.slides[0].duplicate(true) as CutsceneSlide
	invalid_slide.atmosphere_tint = Color(1.01, 0.77, 0.75, 1.0)
	invalid_data.slides[0] = invalid_slide
	presentation.data = invalid_data
	_check(not bool(presentation.call("_validate_data")), "tint components above 1.0 are rejected")

	var presentation_instance := presentation_scene.instantiate() as CutscenePresentation
	var atmosphere := presentation_instance.get_node("Atmosphere") as ColorRect
	var dust: Node = presentation_instance.get_node("AtmosphericDust")
	_check(atmosphere.get_index() < dust.get_index(), "haze renders below dust")
	_check(dust.particle_count == 62 and dust.depth_layers_enabled, "Introduction uses the depth-layered 62-mote renderer")
	var shader := atmosphere.material as ShaderMaterial
	_check(shader.get_shader_parameter("film_grain_strength") == 0.0012, "grain uses its restrained authored level")

	var intro_scene := load("res://scenes/Cutscenes/Introduction/introduction.tscn") as PackedScene
	var intro := intro_scene.instantiate()
	var title_dust: Node = intro.get_node("TitleOverlay/AtmosphericDust")
	_check(title_dust.particle_count == 14 and not title_dust.depth_layers_enabled, "title dust keeps its original renderer and count")

	print("== atmosphere_model_test checks=%d failures=%d ==" % [_checks, _failures])
	intro.free()
	presentation_instance.free()
	presentation.free()
	await process_frame
	quit(1 if _failures > 0 else 0)


func _check(condition: bool, label: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		print("FAIL: %s" % label)
