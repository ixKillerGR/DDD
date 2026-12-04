class_name CutsceneSlide
extends Resource

## One illustration of a cutscene and the narration shots displayed over it.
##
## Content data for CutscenePresentation: `animation` names one animation in
## the parent CutsceneData's SpriteFrames (today one frame per illustration;
## future frame animation is added to that same animation and then loops
## automatically), and `shots` holds the 1-2 narration blocks shown while
## the illustration remains on screen.

## Name of the animation in CutsceneData.sprite_frames this slide plays.
@export var animation: StringName = &""

## The narration shots of this illustration, in order. Each shot is one
## complete on-screen text block: it types in, holds for the reading
## duration and clears before the next shot or slide.
@export var shots: PackedStringArray = PackedStringArray()

## Additional end zoom relative to the cover-fit baseline. Kept deliberately
## small; pan is expressed as a viewport fraction and is clamped to the
## available overscan so no uncovered edges can appear.
@export_range(0.0, 0.0125, 0.001) var movement_zoom: float = 0.008

## The final center offset as a fraction of the viewport dimensions. Keep
## each axis at or below half movement_zoom to preserve coverage throughout
## the simultaneous move.
@export var movement_pan: Vector2 = Vector2.ZERO

## Duration of this illustration's single, continuous camera move.
@export_range(4.0, 30.0, 0.5) var movement_duration_sec: float = 14.0

## Per-slide strength for the reusable upper-image haze and film texture.
@export_range(0.0, 1.0, 0.05) var atmosphere_strength: float = 0.65

## Per-slide haze tint. The neutral cool default preserves existing cutscenes.
@export var atmosphere_tint: Color = Color(0.78, 0.81, 0.82, 1.0)
