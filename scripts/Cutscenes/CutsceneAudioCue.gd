class_name CutsceneAudioCue
extends Resource

## One timed sound of a cutscene: content data for CutscenePresentation's
## audio timeline (the cutscene system's audio architecture is documented in
## res://Info/CutsceneSystem.md).
##
## A cue is scheduled on the cutscene's ABSOLUTE timeline, whose origin
## (t = 0) is the moment the first illustration transition begins (the first
## cutscene_cover() of the run) — never the moment the presentation scene is
## instantiated and never a menu button. A negative start_sec is a PRE-ROLL:
## the cue begins before that origin, and the presentation waits the needed
## pre-roll before starting the first transition, so the origin never shifts.
##
## Times use hundredths-of-a-second precision, exactly as authored
## (00:00:08:09 -> 8.09). Playback is scheduled by CutscenePresentation on an
## accumulated elapsed-time clock (never a chain of waits), so cue times
## cannot drift, and the whole schedule pauses and resumes with the tree.
##
## All cue players are created by the presentation and play on the Master
## bus: cutscene audio (illustration transitions, ambiences, stingers) is
## master-routed by design, not SFX.

## The sound to play. Its full source is played exactly as authored: the file
## is never stretched, shortened or otherwise modified.
@export var stream: AudioStream

## Playback start on the cutscene timeline, in seconds. Negative values
## pre-roll the cue before the first cutscene transition.
@export var start_sec: float = 0.0

## Playback level, in dB — the authored mixing level of the cue.
@export var volume_db: float = 0.0

## Amplitude-linear fade-in from silence, in seconds. 0 starts the cue at
## volume_db immediately.
@export var fade_in_sec: float = 0.0

## Scheduled end on the cutscene timeline, in seconds. The fade-out (if any)
## COMPLETES here and the player is stopped. A value that is not greater than
## start_sec means "no scheduled end": the whole source plays once (an
## "Entire Track" cue).
@export var end_sec: float = 0.0

## Length of the fade-out, in seconds, ending at end_sec. 0 hard-stops at
## end_sec (only choose that for a source that ends by itself anyway).
@export var fade_out_sec: float = 0.0

## Whether the source may loop. False (the default) plays the source exactly
## once; True keeps it running until its scheduled end, stop() or teardown.
## The flag is applied per cue instance (on a stream copy when it differs from
## the imported setting), so the imported asset is never modified.
@export var loop: bool = false
