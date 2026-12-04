class_name CutsceneData
extends Resource

## Reusable cutscene content: the illustrations (as an AnimatedSprite2D
## frame set), the narration sequence and the presentation timings.
##
## CutscenePresentation consumes this resource unchanged, so a future
## cutscene is a new CutsceneData (+ its SpriteFrames) rather than new
## presentation code. The introduction this resource set currently carries
## is res://resources/Cutscenes/Introduction/introduction_data.tres.

## The frame set whose animations hold the illustrations. One animation per
## illustration; start with a single frame and add frames later without
## touching any presentation code — the animation loops while its slide is
## active and continues through every shot of that illustration.
@export var sprite_frames: SpriteFrames

## The ordered slides of the cutscene.
@export var slides: Array[CutsceneSlide] = []

## The cutscene's timed sounds (see CutsceneAudioCue and
## res://Info/CutsceneSystem.md). Each cue is scheduled on the cutscene's
## absolute timeline, whose origin is the first illustration transition; the
## reusable presentation plays and manages them (Master bus, pre-roll,
## fades, cleanup), so a future cutscene defines its audio HERE rather than
## with waits in code.
@export var audio_cues: Array[CutsceneAudioCue] = []

## How long a fully revealed narration shot stays on screen (seconds) before
## the presentation advances. The hold always starts AFTER the typewriter
## reveal completes. Defaults to the introduction's seven seconds; future
## cutscenes may choose their own timing.
@export var reading_duration_sec: float = 7.0

## Typewriter speed in seconds per character. Zero or negative falls back to
## the presentation's own default.
@export var typewriter_sec_per_char: float = 0.032
