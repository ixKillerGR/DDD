## Central, stateless rules for THE VEIL's fictional time of day.
##
## GameState owns the live value and persistence; this helper only converts the
## absolute integer representation into display and visual information.
class_name WorldClock
extends RefCounted

const MILLISECONDS_PER_SECOND: int = 1_000
const MILLISECONDS_PER_MINUTE: int = 60 * MILLISECONDS_PER_SECOND
const MILLISECONDS_PER_HOUR: int = 60 * MILLISECONDS_PER_MINUTE
const MILLISECONDS_PER_DAY: int = 24 * MILLISECONDS_PER_HOUR

## Four real seconds equal one fictional minute.
const FICTIONAL_MILLISECONDS_PER_REAL_SECOND: int = 15_000

## Day 1, 18:00. This is deliberately a fictional clock, never system time.
const DEFAULT_START_TIME_MILLISECONDS: int = 18 * MILLISECONDS_PER_HOUR

## Largest timestamp that survives the save file's JSON number round trip exactly.
const MAX_SAVED_TIME: int = 9_007_199_254_740_991

const DAWN_START_HOUR: float = 4.5
const SUNRISE_END_HOUR: float = 6.5
const SUNSET_START_HOUR: float = 17.0
const NIGHT_START_HOUR: float = 21.0


static func coerce_saved_time(value: Variant, fallback: int = DEFAULT_START_TIME_MILLISECONDS) -> int:
	if value is int:
		return int(value) if int(value) >= 0 and int(value) <= MAX_SAVED_TIME else fallback
	if value is float:
		var numeric_value: float = float(value)
		if is_finite(numeric_value) and numeric_value >= 0.0 and numeric_value <= MAX_SAVED_TIME and numeric_value == floor(numeric_value):
			return int(numeric_value)
	return fallback


static func day_number(time_milliseconds: int) -> int:
	return max(0, time_milliseconds) / MILLISECONDS_PER_DAY + 1


static func milliseconds_into_day(time_milliseconds: int) -> int:
	return posmod(max(0, time_milliseconds), MILLISECONDS_PER_DAY)


static func hour_24(time_milliseconds: int) -> int:
	return milliseconds_into_day(time_milliseconds) / MILLISECONDS_PER_HOUR


static func minute(time_milliseconds: int) -> int:
	return (milliseconds_into_day(time_milliseconds) % MILLISECONDS_PER_HOUR) / MILLISECONDS_PER_MINUTE


static func day_progress(time_milliseconds: int) -> float:
	return float(milliseconds_into_day(time_milliseconds)) / float(MILLISECONDS_PER_DAY)


static func format_time(time_milliseconds: int) -> String:
	return "%02d:%02d" % [hour_24(time_milliseconds), minute(time_milliseconds)]


static func format_day_and_time(time_milliseconds: int) -> String:
	return "DAY %d  %s" % [day_number(time_milliseconds), format_time(time_milliseconds)]


static func daylight_factor(progress: float) -> float:
	var dawn: float = _smooth_range(progress, DAWN_START_HOUR / 24.0, SUNRISE_END_HOUR / 24.0)
	var dusk: float = 1.0 - _smooth_range(progress, SUNSET_START_HOUR / 24.0, NIGHT_START_HOUR / 24.0)
	return clampf(dawn * dusk, 0.0, 1.0)


static func dawn_factor(progress: float) -> float:
	var rise: float = _smooth_range(progress, DAWN_START_HOUR / 24.0, SUNRISE_END_HOUR / 24.0)
	var fall: float = 1.0 - _smooth_range(progress, SUNRISE_END_HOUR / 24.0, (SUNRISE_END_HOUR + 2.0) / 24.0)
	return rise * fall


static func sunset_factor(progress: float) -> float:
	var rise: float = _smooth_range(progress, SUNSET_START_HOUR / 24.0, (SUNSET_START_HOUR + 2.0) / 24.0)
	var fall: float = 1.0 - _smooth_range(progress, (NIGHT_START_HOUR - 1.0) / 24.0, NIGHT_START_HOUR / 24.0)
	return rise * fall


static func night_factor(progress: float) -> float:
	return 1.0 - daylight_factor(progress)


## -1.0 means the sun is below the horizon. 0..1 is its arc across the sky.
static func sun_arc_progress(progress: float) -> float:
	var start: float = DAWN_START_HOUR / 24.0
	var end: float = NIGHT_START_HOUR / 24.0
	if progress < start or progress > end:
		return -1.0
	return inverse_lerp(start, end, progress)


## -1.0 means the moon is below the horizon. It crosses midnight naturally.
static func moon_arc_progress(progress: float) -> float:
	var start: float = NIGHT_START_HOUR / 24.0
	var duration: float = (DAWN_START_HOUR + 24.0 - NIGHT_START_HOUR) / 24.0
	var elapsed: float = fposmod(progress - start, 1.0)
	if elapsed > duration:
		return -1.0
	return elapsed / duration


static func celestial_arc_position(arc_progress: float, sky_size: Vector2, visible_sky: Vector2 = Vector2.ZERO) -> Vector2:
	var x: float = lerpf(12.0, maxf(12.0, sky_size.x - 12.0), clampf(arc_progress, 0.0, 1.0))
	var horizon_y: float = minf(sky_size.y - 12.0, sky_size.y * 0.72)
	var apex_y: float = maxf(10.0, sky_size.y * 0.10)
	if visible_sky.y > visible_sky.x:
		# Project the shared arc into the strip of sky visible from this room.
		horizon_y = lerpf(visible_sky.x, visible_sky.y, 0.90)
		apex_y = lerpf(visible_sky.x, visible_sky.y, 0.20)
	var arc_height: float = sin(clampf(arc_progress, 0.0, 1.0) * PI)
	return Vector2(x, lerpf(horizon_y, apex_y, arc_height))


static func _smooth_range(value: float, start: float, finish: float) -> float:
	return smoothstep(start, finish, clampf(value, start, finish))


## Home and other visual consumers may sample the same deterministic ephemeris.
## Bearing rotates the observing window about its vertical axis. In room space,
## +X is right, +Y enters the room, and elevation is above the ground plane.
static func celestial_sample(progress: float, sky_size: Vector2, bearing: float = 0.0,
		visible_sky: Vector2 = Vector2.ZERO) -> Dictionary:
	var sun_arc := sun_arc_progress(progress)
	var is_sun := sun_arc >= 0.0
	var arc := sun_arc if is_sun else moon_arc_progress(progress)
	var position := celestial_arc_position(arc, sky_size, visible_sky)
	var side := (sky_size.x * 0.5 - position.x) / maxf(sky_size.x * 0.5, 1.0)
	var incoming := Vector2(side, 1.0).normalized().rotated(-bearing)
	var visibility := smoothstep(0.0, 0.08, arc) * (1.0 - smoothstep(0.92, 1.0, arc))
	visibility *= smoothstep(0.02, 0.22, incoming.y)
	position.x = sky_size.x * (0.5 - 0.5 * incoming.x / maxf(0.02, incoming.y))
	return {
		"sun": is_sun, "position": position, "direction": incoming,
		"elevation": sin(PI * clampf(arc, 0.0, 1.0)), "visibility": visibility,
	}
