## Reusable, environment-local response to WorldClock time. The resource
## configures visuals only; it never advances time or writes save data.
class_name EnvironmentLightingProfile
extends Resource

## Sampled in fictional milliseconds, including the ambient-only fallback.
const VISUAL_STEP_MS := 2000

@export_group("Interior Ambient")
@export var night_ambient_modulate: Color = Color("6f7890")
@export var day_ambient_modulate: Color = Color("c5c5b5")
@export var sunset_ambient_modulate: Color = Color("bd9b8b")
@export_range(0.0, 1.0, 0.01) var sunset_ambient_weight: float = 0.45

@export_group("Brightness Calibration")
@export_range(0.0, 0.6, 0.01) var daylight_dimming := 0.44
@export_range(0.0, 0.4, 0.01) var night_dimming := 0.0
@export_range(0.0, 0.4, 0.01) var night_lift := 0.0


func interior_ambient(daylight: float, dawn: float, sunset: float, brightness: float) -> Color:
	var ambient := night_ambient_modulate.lerp(day_ambient_modulate, daylight)
	ambient = ambient.lerp(sunset_ambient_modulate,
		clampf(maxf(sunset, dawn * 0.6) * sunset_ambient_weight, 0.0, 1.0))
	return calibrate_ambient(ambient, daylight, maxf(dawn, sunset), brightness)


func calibrate_ambient(ambient: Color, daylight: float, twilight: float, brightness: float) -> Color:
	var day_weight := smoothstep(0.0, 1.0, maxf(daylight, twilight * 0.6))
	var baseline := SettingsData.DEFAULT_BRIGHTNESS
	var gain := 1.0
	if brightness < baseline:
		var reduction := pow((baseline - brightness) / baseline, 0.85)
		gain -= lerpf(night_dimming, daylight_dimming, day_weight) * reduction
	else:
		var increase := smoothstep(baseline, 1.0, brightness)
		gain += night_lift * (1.0 - day_weight) * increase
	return Color(ambient.r * gain, ambient.g * gain, ambient.b * gain, ambient.a)

@export_group("Sky")
@export var night_sky_top: Color = Color("101522")
@export var night_sky_bottom: Color = Color("293449")
@export var dawn_sky_top: Color = Color("59607b")
@export var dawn_sky_bottom: Color = Color("a47772")
@export var day_sky_top: Color = Color("617e9d")
@export var day_sky_bottom: Color = Color("a5b5bd")
@export var sunset_sky_top: Color = Color("3f4a68")
@export var sunset_sky_bottom: Color = Color("9a625f")
@export_range(0.0, 1.0, 0.01) var sky_visibility: float = 1.0

@export_group("Celestial Bodies")
## Degrees clockwise from the authored back-wall view. A source behind the wall casts no beam.
@export_range(-180.0, 180.0) var window_bearing_degrees: float = 0.0
@export var sunlight_color: Color = Color("f1d5a0")
@export var moonlight_color: Color = Color("c9d7e8")
@export_range(0.0, 1.0, 0.01) var celestial_opacity: float = 0.72

@export_group("Window Illumination")
@export var sunlight_window_tint: Color = Color("e9d7a8")
@export var moonlight_window_tint: Color = Color("b3c9e5")
@export_range(0.0, 1.0, 0.01) var max_window_light_alpha: float = 0.18

@export_group("Direct Light and Shadows")
@export var sunset_window_tint: Color = Color("d99b68")
@export_range(0.0, 1.0, 0.01) var sunlight_window_intensity: float = 0.24
@export_range(0.0, 1.0, 0.01) var sunset_window_intensity: float = 0.19
@export_range(0.0, 1.0, 0.01) var moonlight_window_intensity: float = 0.08
@export_range(0.30, 1.0, 0.01) var window_light_falloff_distance: float = 0.70
@export_range(0.02, 0.50, 0.01) var window_light_falloff_softness: float = 0.18
@export_range(0.0, 1.0, 0.01) var window_shadow_strength: float = 0.42
@export_range(0.002, 0.08, 0.001) var window_shadow_softness: float = 0.018
@export_group("Atmosphere and Finish")
@export_range(0.0, 1.0, 0.01) var window_atmosphere_strength: float = 0.07
@export_range(0.0, 1.0, 0.01) var window_dither_strength: float = 0.14

@export_group("Floor Material")
## Optional linear tangent-space floor detail: red points right, green into the room, blue up.
@export var floor_normal_map: Texture2D
@export_range(0.0, 1.0) var floor_normal_strength: float = 0.35
## Matte floor gets a broad grazing highlight only on directly illuminated pixels.
@export_range(0.0, 0.15) var floor_sheen: float = 0.025
