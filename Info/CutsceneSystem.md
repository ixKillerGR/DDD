# THE VEIL — Cutscene System

Reusable, data-driven cutscene presentation for THE VEIL (Godot **4.7.1**).
This document is the authoritative guide to the cutscene architecture: how it
works, how to author new cutscenes, and its known limits. It is written to
survive ordinary Godot editor saves (the `;`-prefixed comments inside `.tscn`
files are helpful but NOT the documentation — the editor strips them).

> **Correction of an earlier claim.** A previous report stated that
> `main_menu.tscn` "cannot be instantiated headlessly". That is **false**. The
> real MainMenu — and any scene — instantiates fine inside a custom
> **main-loop** harness (`extends SceneTree`), which is how
> `res://tests/main_menu_e2e_test.gd` drives the full name-confirmation flow.
> The narrower limitation is only that autoload identifiers are unavailable in
> the `--script` **entry-script compile phase**; that is why the harnesses
> resolve autoloads through node paths (`/root/TransitionScreen`) instead of the
> `TransitionScreen` identifier.

---

## 1. Architecture

```
                 ┌─────────────────────────────┐
 content  ──────▶│ CutsceneData  (Resource)    │  sprite_frames
 (authored)      │   ├─ slides: [CutsceneSlide]│  reading_duration_sec
                 │   ├─ audio_cues: [Cue]      │  typewriter_sec_per_char
                 │   └─ typewriter_sec_per_char│
                 └──────────────┬──────────────┘
                                │ assigned to
                                ▼
                 ┌─────────────────────────────┐        ┌──────────────────────────┐
 system  ──────▶ │ CutscenePresentation (Control)│──────▶│ TransitionScreen (autoload)│
 (reused)        │   AnimatedSprite2D           │ owner │   cutscene_cover/reveal   │
                 │   Narration/ShotLabel        │ pair  │   cutscene_acquire/release│
                 │   Atmosphere (shader)        │      │   cutscene_settled        │
                 │   Audio/Writing (Master bus) │      └──────────────────────────┘
                 │   Audio/Cues (Master bus,    │──────▶┌──────────────────────────┐
                 │     one player per cue)      │ swipe │ AudioManager (autoload)  │
                 └─────────────────────────────┘       │   Cutscenes/ImageSwipe   │
                                                       │   Ambience/Exterior      │
                                                       └──────────────────────────┘
                                ▲
                                │ reuses (content only)
                 ┌──────────────┴──────────────┐
 scene    ──────▶│ Introduction (Control)       │  runs the presentation, dissolves
 (content)       │   + TitleOverlay (title card)│  to darkness, shows the title,
                 └──────────────────────────────┘  hands off to GameRoot
```

Two cutscenes share the same **presentation**; only the **content** (a
`CutsceneData` + its `SpriteFrames`) differs. No cutscene-specific code is
written for a new cutscene unless it needs a distinct host scene like the
Introduction (title card, hand-off, cursor policy).

Files:

| File | Role |
|---|---|
| `res://scripts/Cutscenes/CutsceneSlide.gd` | one illustration + its 1–2 narration shots (`class_name CutsceneSlide`) |
| `res://scripts/Cutscenes/CutsceneData.gd` | the whole cutscene: the frame set + the ordered slides + the timed audio cues + timings (`class_name CutsceneData`) |
| `res://scripts/Cutscenes/CutsceneAudioCue.gd` | one timed sound on the cutscene timeline (`class_name CutsceneAudioCue`, §12) |
| `res://scripts/Cutscenes/CutscenePresentation.gd` | the reusable player (`class_name CutscenePresentation`) |
| `res://scenes/Cutscenes/cutscene_presentation.tscn` | the presentation node tree (Backdrop, Illustration, Atmosphere, Narration, Audio) |
| `res://scripts/Cutscenes/Introduction/Introduction.gd` + `res://scenes/Cutscenes/Introduction/introduction.tscn` | the opening cutscene host (title card, hand-off, cursor) |
| `res://resources/Cutscenes/Introduction/introduction_data.tres` | the introduction content (slides + narration + its five audio cues) |
| `res://resources/Cutscenes/Introduction/introduction_frames.tres` | **the one authoritative** SpriteFrames for the introduction |
| `res://scripts/Global/transition_screen.gd` | the project's transition autoLoad, which also owns the cutscene ink overlay |
| `res://scripts/Global/audio_manager.gd` (+ `scenes/Global/audio_manager.tscn`) | the global audio AutoLoad: owns the cutscene image swipe and the exterior ambience (§14) |

---

## 2. Component responsibilities

### CutsceneSlide (Resource)
One illustration and the narration shown over it.
- `animation: StringName` — the name of an animation in the parent
  `CutsceneData.sprite_frames`.
- `shots: PackedStringArray` — one or two complete narration blocks, in order.

### CutsceneData (Resource)
The whole cutscene.
- `sprite_frames: SpriteFrames` — the illustrations. **Assign the external
  `.tres`, never embed a copy.**
- `slides: Array[CutsceneSlide]` — the ordered slides.
- `audio_cues: Array[CutsceneAudioCue]` — the cutscene's timed sounds (§12).
  A new cutscene defines its audio here, never with waits in code.
- `reading_duration_sec: float` — how long a fully revealed shot holds (the
  introduction uses `7.0`).
- `typewriter_sec_per_char: float` — reveal speed (the introduction uses
  `0.032`).

### CutscenePresentation (Control)
Owns HOW a cutscene is presented, never WHAT it says. Per shot:
typewriter reveal (+ writing sound) → sound stops → reading hold → label fades
out → next shot or slide. Every slide (the first included) arrives through the
`TransitionScreen` ink pair, so an illustration is never replaced abruptly.
The reading hold always begins AFTER the reveal completes, and the
presentation reads **no input at all** — it cannot be skipped.

Public API:
```gdscript
signal presentation_finished                  # accepted runs only, exactly once
enum StartResult { COMPLETED, CANCELLED, INVALID_DATA, BUSY }
@export var data: CutsceneData
func start() -> StartResult                    # awaitable; see §5/§15
func stop() -> void
func is_running() -> bool
func clear_illustration() -> void              # move into darkness before a title
```

---

## 3. TransitionScreen cutscene API

The cutscene ink dissolve is a **separate transition type** inside the existing
`TransitionScreen` autoLoad: its own overlay (`CutsceneDissolve`), its own
animations (`cutscene_cover`, `cutscene_reveal`), its own phase state, and none
of the gameplay transition signals. It can never overlap a gameplay fade — each
side refuses while the other is in flight.

```gdscript
# Ownership (see §4)
func acquire_cutscene(owner_ref: Object) -> bool
func release_cutscene(owner_ref: Object) -> void
func cutscene_owner() -> Object

# The pair (owner-validated; always cover first)
func cutscene_cover(owner_ref: Object) -> void
func cutscene_reveal(owner_ref: Object) -> void

# Inspection / settlement
func is_cutscene_transitioning() -> bool
func is_cutscene_covered() -> bool
func cutscene_wait_settled() -> void          # awaitable; resolves when idle
signal cutscene_settled

# Recovery (always safe)
func cutscene_reset(owner_ref: Object = null) -> void
```

`cutscene_reset()` forces the overlay clear, cancels the in-flight pair's wait
(so its coroutine resumes and exits instead of lingering), bumps the pair id so
a stale coroutine cannot write `COVERED`, releases a deferred owner, and emits
`cutscene_settled`. When an `owner_ref` is given and does not match the live
owner it is refused, so a stale presentation can never reset another's overlay.

---

## 4. Presentation ownership (single-presentation rule)

Only **one** presentation may own the cutscene system (and thus the overlay) at
a time. This is enforced, not assumed.

- `start()` calls `TransitionScreen.acquire_cutscene(self)` before touching
  anything. If another live owner holds it, `start()` returns
  `StartResult.BUSY` and the presentation touches **nothing** — no illustration,
  no narration, no audio, no overlay (a clear diagnostic is logged).
- The owner is released when the run completes, when `stop()` is called, when
  the node leaves the scene tree, or when a run fails validation.
- While a pair the owner started is still in flight, its release is **held**
  until the pair settles: dropping the owner early would make the pair's own
  reveal illegal and could strand the ink over the screen permanently.
- A stale reference to a freed owner reads as "free", so a leaked owner can
  never lock the system.
- `cutscene_cover()` / `cutscene_reveal()` refuse any caller that is not the
  live owner.

---

## 5. Single-presentation limitation (and interruption behaviour)

This is the documented limit: **cutscenes do not run concurrently.** When a
second presentation calls `start()` while another owns the system, it is
rejected with `StartResult.BUSY`; it does not queue, wait, or silently continue
without transitions. Once the owner releases the system, another presentation
may start normally.

`stop()` during a transition is handled without an artificial delay:
- The interrupted pair is **not cancelled** from under a restart. The stopped
  run's coroutine still completes the reveal (the overlay can never be left
  standing), and the owner is released when the pair settles.
- If a new run starts while that pair is still in flight, it adopts the existing
  coverage: it swaps its illustration **under** the cover (so it cannot pop) and
  then **waits for the pair to settle** (`cutscene_wait_settled()`) before any
  narration or writing audio begins. No narration is ever typed under the ink.
- If the presentation is destroyed mid-pair (a scene change), `_exit_tree`
  resets the overlay and releases ownership, so no stale lock or stranded ink
  survives.

`start()` may be called again after completion; a duplicate `start()` on a
running instance returns `BUSY` without creating a second coroutine, audio, or
completion signal.

---

## 6. Creating a future cutscene

1. **Create the frame set** (see §7): a `SpriteFrames` resource, one animation
   per illustration, named exactly as each slide's `animation`.
2. **Create the data**: a new `CutsceneData` `.tres`. Set `sprite_frames`,
   `reading_duration_sec`, `typewriter_sec_per_char`, and add one `CutsceneSlide`
   per illustration with its `animation` and its `shots`.
3. **Add a host scene** only if the cutscene needs something beyond the
   presentation (a title card, a hand-off to gameplay, a special cursor) — copy
   the shape of `introduction.tscn`. Otherwise instantiate
   `cutscene_presentation.tscn`, assign the `data`, add it to the tree, and
   `await presentation.start()`.
4. **Read nothing from input** — cutscenes are non-skippable by design.

Do not add a `CutsceneManager`. The presentation + `TransitionScreen` are the
whole system.

---

## 7. Creating and assigning SpriteFrames

- Create the `SpriteFrames` `.tres` (e.g. with the editor's "New SpriteFrames"
  in the FileSystem dock), then add one animation per illustration.
- Add the illustration texture as the animation's frame. Set `loop = true` and a
  `speed` (the introduction uses `8.0`; with a single frame the value is
  cosmetic).
- Assign that **same** resource to `CutsceneData.sprite_frames` **by reference**.
  A `.tres` references it externally:
  ```
  [ext_resource type="SpriteFrames" path="res://resources/Cutscenes/.../frames.tres" id="3_frames"]
  ...
  sprite_frames = ExtResource("3_frames")
  ```
- **One source of truth.** Do not embed a duplicate `SpriteFrames` sub-resource
  inside the `CutsceneData` — if you do, later frame additions to the external
  file would be silently ignored. (Stage C removed exactly such a duplicate from
  `introduction_data.tres`.)

---

## 8. Adding future animation frames

The image handler is an `AnimatedSprite2D` on purpose. Today each animation has
one frame; to animate an illustration later:

1. Export the new frames (`01_the_world_outside_f1.png`, `_f2.png`, …).
2. Open the **authoritative** `SpriteFrames` `.tres` and add the frames to that
   illustration's existing animation, in order.
3. Save. That is all.

No presentation code changes are needed: the `AnimatedSprite2D` loops the
animation's frames for as long as the slide is on screen and continues across
every shot of that illustration. `CutscenePresentation._resize_illustration()`
uses frame 0's texture for the cover-fit scale, so keep every frame of one
animation the same size.

---

## 9. Editing narration

Narration lives **only** in the `CutsceneData` resource — never in the scripts.

- Open `res://resources/Cutscenes/Introduction/introduction_data.tres`.
- Edit each slide's `shots` entries.
- The introduction must keep **six slides and nine shots**.
- A manual line break inside a shot is allowed but keep it to **at most one per
  shot**, never leading or trailing (the presentation lays the whole text out
  once and reveals glyphs in place, so a break may appear anywhere, but the
  tests enforce the layout rule).

---

## 10. Timing configuration

- `CutsceneData.reading_duration_sec` — the hold after a full reveal
  (introduction: `7.0`).
- `CutsceneData.typewriter_sec_per_char` — reveal speed (introduction: `0.032`).
- `CutscenePresentation` constants — label fade in/out, the minimum reveal
  guard, and the writing-stop ramp.

---

## 11. Writing audio behaviour

- One `AudioStreamPlayer` (`Audio/Writing`) plays `writing.ogg` on the
  **Master** bus (all cutscene audio is master-routed; §12). It starts with
  the reveal and stops when the shot is fully revealed, so the reading hold is
  silent. A single player is reused per shot, so overlap is impossible.
- A normally completed reveal ends with a very short volume ramp (−40 dB over
  0.07 s) to avoid a click; `stop()`, teardown and restarts stop it instantly.
- If a future reveal is longer than `writing.ogg`, the clip is retriggered when
  it ends so the sound stays audible for the whole reveal.

---

## 12. Cutscene audio cues (the timed audio timeline)

A cutscene's timed sounds are **data**, not code: `CutsceneData.audio_cues`
holds `CutsceneAudioCue` resources, and `CutscenePresentation` plays and
manages them for every cutscene built on it.

```gdscript
# res://scripts/Cutscenes/CutsceneAudioCue.gd (class_name CutsceneAudioCue)
@export var stream: AudioStream          # played exactly as authored, never trimmed
@export var start_sec: float = 0.0       # on the cutscene timeline; negative = pre-roll
@export var volume_db: float = 0.0       # the authored mixing level
@export var fade_in_sec: float = 0.0     # amplitude-linear fade from silence
@export var end_sec: float = 0.0         # the fade-out COMPLETES here, then the player stops
@export var fade_out_sec: float = 0.0    # length of the fade-out that ends at end_sec
@export var loop: bool = false           # may the source loop (applied per cue instance)
```

**The timeline origin.** Every cue time is absolute, in hundredths-of-a-second
(`00:00:08:09` → `8.09`), measured from **t = 0 = the first illustration
transition of the run** — the presentation's first `cutscene_cover()`. Not the
moment the scene is instantiated, and never a menu button.

**Pre-roll.** A cue with a negative `start_sec` begins before that origin. The
presentation starts those cues immediately and waits the most negative offset
**before** the first transition, so a pre-roll shifts the visuals, never the
origin. (The introduction's Amb1 starts at −2.0 s: 2 s of dark, with the
ambience already playing, before the first image.) A cutscene with no negative
starts has no pre-roll at all.

**Scheduling.** One per-frame elapsed clock (`_process`) drives everything:
cue starts, fade progress and scheduled ends are all computed from elapsed
time, so nothing drifts and nothing depends on a chain of waits. The clock is
pausable — a paused tree freezes cue firing, cue fades and cue playback
together with the rest of the cutscene, and resumes them together.

**Players.** One `AudioStreamPlayer` per cue instance is created for the run
under `Audio/Cues`, **on the Master bus**. A cue whose `loop` differs from the
imported setting gets a *copy* of the stream with the flag applied — the
imported asset is never modified. Players stop and free themselves when their
cue ends (its scheduled end, or its whole source playing out), and on
`stop()`, teardown, or the arming of a new run (a restart never doubles
audio). A run rejected as `BUSY`, or one that fails validation, arms nothing.

**The tail.** The cue timeline deliberately keeps running when the
illustration run completes: a cue that legitimately spans a host's ending
(the introduction's Amb2 ambience runs under the title card and the hand-off
fade) finishes by itself. `stop()` and teardown stop every cue instantly —
the same policy as the writing sound. A cue's schedule must therefore end
*before* its host destroys the presentation: see the documented Amb2
adjustment in §20.

**Authoring a new cutscene's audio.** Add `CutsceneAudioCue` sub-resources to
that cutscene's `CutsceneData` `.tres`; never add waits or player nodes to
code. `res://resources/Cutscenes/Introduction/introduction_data.tres` is the
worked example (five sounds, six cue entries — the knock plays twice).

---

## 13. Illustration movement and atmosphere

Each `CutsceneSlide` provides a small data-driven camera move to the reusable
`CutscenePresentation`:

- `movement_zoom` is the fractional scale increase from the cover-fit
  baseline, clamped to **0–1.25%**. `movement_pan` is a viewport fraction for
  the final center offset. Each axis is clamped to at most half the zoom
  amount, keeping the full viewport covered throughout the simultaneous move.
- `movement_duration_sec` controls a single Sine-in/out tween, normally
  **14–18 s**. Both scale and position share the same tween and stop at their
  endpoint; there is no repeated zoom cycle. The move persists through every
  narration shot on the same slide.
- Slide changes happen under the existing TransitionScreen cover. The old
  tween is killed, the new illustration is reset to its cover-fit center, and
  the next slide's movement begins without transform accumulation. A viewport
  resize recomputes the baseline and restarts that slide's move.
- Future cutscenes inherit this behavior automatically. Authors can tune
  `movement_zoom`, `movement_pan`, `movement_duration_sec`, and
  `atmosphere_strength` on each `CutsceneSlide`; defaults are a subtle 0.8%
  zoom over 14 s, centered pan, and 0.65 atmosphere strength.

The Introduction's authored shot paths remain individually tuned:

| Illustration | Zoom | Pan | Duration |
| --- | ---: | ---: | ---: |
| 01 — The World Outside | 0.8% | centered | 14 s |
| 02 — The People Outside | 1.0% | right 0.2% | 18 s |
| 03 — The Faces on the Page | 1.0% | centered | 18 s |
| 04 — The Two Brothers | 0.9% | left 0.15%, down 0.05% | 16 s |
| 05 — Someone Is Home | 0.7% | centered | 14 s |
| 06 — The Doors | 1.0% | centered | 18 s |

The reusable `Atmosphere` shader remains below narration. It retains the
existing vignette, shadow wash, and center lift. Its haze is a broad, low-alpha
veil modulated by two independently drifting three-octave fBm fields. Each
field is domain-warped by another pair of three-octave fields; time changes the
warp and layer coordinates slowly, so wisps evolve instead of only translating.
There is no cloud threshold: the combined density varies continuously, and its
top-to-bottom mask fades from the top edge to 35% of the image with a small
noise-driven irregularity. Noise work is skipped below 43% of the image. The
peak haze parameter is 0.18 before per-slide scaling. Its density has a broad
0.80 baseline and a 0.55 floor; the time-varying domain deformation has a
roughly 26–35 s cycle, so its shape changes over one illustration without
forming a sequence of isolated clouds.

The haze uses a per-slide pale tint and the existing CanvasItem alpha-mix
blend. The tint lift was chosen over a white screen/additive blend because it
keeps dark-sky contrast and avoids clipping warm highlights; a nonlinear
soft-light blend was also rejected because it adds contrast changes unrelated
to atmospheric scatter. Triangular dither is applied to the low-alpha haze
output to reduce dark-gradient banding. Fine neutral luminance grain is
reseeded at 18 steps per second with a maximum amplitude of 0.0012 before
slide scaling. The slide strength controls haze, grain, and dust together.

| Introduction illustration | `atmosphere_strength` | `atmosphere_tint` |
| --- | ---: | --- |
| 01 — The World Outside | 0.85 | `Color(0.68, 0.77, 0.75, 1)` |
| 02 — The People Outside | 0.70 | `Color(0.68, 0.77, 0.75, 1)` |
| 03 — The Faces on the Page | 0.36 | `Color(0.80, 0.76, 0.68, 1)` |
| 04 — The Two Brothers | 0.35 | `Color(0.69, 0.77, 0.75, 1)` |
| 05 — Someone Is Home | 0.24 | `Color(0.69, 0.77, 0.75, 1)` |
| 06 — The Doors | 0.30 | `Color(0.81, 0.75, 0.66, 1)` |

`CutsceneSlide.atmosphere_tint` defaults to the existing cool pale neutral
`Color(0.78, 0.81, 0.82, 1)`. Slides 3 and 6 use warmer neutrals; slides 3,
5, and 6 use substantially lower strengths to protect the notebook and warm
focal areas. Strength and tint are assigned
inside `_show_slide`, after `cutscene_cover()` has covered the screen.

The Introduction's one `AtmosphericDust` CanvasItem draws 62 cached radial
sprites: 36 far motes at 1–1.5 px, 20 mid motes at 1.5–2.5 px, and 6 near
out-of-focus motes at 5–10 px. Their maximum pre-slide alpha scales are 0.20,
0.48, and 0.18 of the 0.14 base cap, respectively. Motes concentrate in the
upper 40%, then fade in density by 42% of the image. Each uses a varied slow
drift, sway, lifetime, offset fade, and at most 7.5% brightness shimmer. The
single soft radial texture is generated once; there are no per-mote nodes or
per-frame allocations. The title dust keeps its authored 14-mote disc path and
uses `depth_layers_enabled = false`.

`stop()` and the Introduction's covered end-of-illustration cleanup hide both
reusable atmosphere layers before the title card; restarting a slide restores
them under the transition cover. The visual review harness is
`res://tests/atmosphere_review_capture.gd`; its 1920×1080 frames and performance
report are saved under `tests/atmosphere-correction-captures-1920x1080/`.
`stop()` and the Introduction's covered end-of-illustration cleanup hide both
reusable atmosphere layers before the title card; restarting a slide restores
them under the transition cover.

## 13.1 Introduction title reveal

The Introduction's `TitleOverlay` keeps the exact text `THE VEIL` in a real
Godot Label and draws it with the supplied
`res://Assets/fonts/Cinzel-VariableFont_wght.ttf` at variable weight **500**.
`TitleWordmark` measures the full word and each prefix with that font. Its
opening state distributes the seven glyphs over **83% of the available
viewport width** (about 1,594 px, with 8.5% side margins at 1920×1080). Extra
tracking is calculated from the difference between that span and Cinzel's
natural width, divided across the six glyph gaps; no literal spaces are added.
The title converges over **2.6 s** with Sine-in/out easing. Each glyph retains
its measured prefix advance and natural word space, so the final state uses
Cinzel's natural advances and kerning and stays centered. Font size and opening
span adapt to narrower viewports. Four low-alpha, 1.4 px offset draws provide
a restrained glow below the crisp title glyphs.

Fourteen slow, low-opacity dust motes use the same `AtmosphericDust` renderer on a
separate title layer (alpha cap 0.07, 0.75–1.45 px radii, spread through 18–82% of the screen).
The title and dust fade in together; after convergence, the existing tagline
fades in after 0.2 s over 0.7 s. The completed composition holds for 1.75 s.
The total title sequence remains about 5.25 s; the title audio cue table and
gameplay hand-off are unchanged.

The live visual harness `res://tests/cutscene_visual_test.tscn` saves runtime
captures under `tests/visual-captures-1920x1080/`,
`tests/visual-captures-1280x720/` and `tests/visual-captures-1920x1440/`:
all six illustrated shots with active effects, original/effected comparison
frames for slides 01 and 03, and the opening, middle and final title states.
These are visual evidence from the production Introduction and presentation
scenes, not separate mockups.

---

## 14. AudioManager: the image-swipe sound and the exterior ambience

Both are AudioManager-owned (persistent autoload) players in
`res://scenes/Global/audio_manager.tscn`, both **Master-routed**.

### 14.1 Image swipe (cutscene illustration transitions)

- Player: `AudioManager/Cutscenes/ImageSwipe` (`Image_Swipe.ogg`).
- Trigger: `CutscenePresentation` calls `AudioManager.play_image_swipe()` the
  moment an incoming-illustration transition BEGINS (its cover) — exactly once
  per transition, never again for the reveal phase, never for an adopted
  in-flight pair, never for the degraded no-transition fallback, never for
  gameplay fades or recovery/reset operations, and never from the Main Menu's
  New Game button.
- `CutscenePresentation` resolves the autoload through `/root/AudioManager`
  and no-ops when it is missing, so harnesses without the autoload still run.

### 14.2 Exterior ambience (outside the house)

- Player: `AudioManager/Ambience/Exterior` (`amb1_ext.ogg`), with the engine's
  own stream loop enabled at runtime on a copy (a seamless loop — never a
  timer restarting playback that would leave a gap), and
  `PROCESS_MODE_ALWAYS` so the ambience keeps sounding while the Pause Menu
  pauses the tree.
- **Location source: GameState, never a guessed Area2D.** The ambience plays
  exactly while a gameplay session is active (`gameplay_session_changed`, the
  same flag the gameplay clock uses) AND the player's zone
  (`GameState.current_zone_id` / `zone_changed`, which fires on every teleport
  and on load) is an exterior zone (`AudioManager.EXTERIOR_ZONE_IDS` —
  `environment_b` is Home's Exterior, `environment_a` the LivingRoom). The
  session gate means it can never play on the Main Menu or in a cutscene scene
  even when the loaded save's zone happens to be an exterior one.
- Fades: 1 s amplitude-linear in/out (configurable through the AudioManager
  exports). A fade always continues from the current amplitude, so an exit →
  quick re-entry reverses cleanly without stopping or restarting the player;
  entering the house fades out and then STOPS the player — never left looping
  silently in the background.
- Repeated enter/exit never creates duplicate players; a session that starts
  while the save is already outside restores the ambience; the fade ramp
  freezes with the AudioManager's own (pausable) processing and resumes after
  unpausing, while the player itself never stops or restarts on pause.
- This is deliberately NOT the general ambience system sketched in the
  comments of `scripts/Global/audio_manager.gd` (no scheduler, categories,
  track pool or event/cutscene suppression); that remains future,
  unauthorized work.

---

## 15. Pause behaviour

The presentation keeps the **default pausable process mode**: it is part of the
cutscene, not of the transition safety net. Every wait is tree-pausable (timers
use `process_always = false`; tweens are node-bound), and `AudioStreamPlayer`
pauses and resumes its own playback with the tree. So a paused tree freezes the
reveal, the writing sound, the reading hold and the slide transitions **together**
and resumes them together.

The `TransitionExecutor.SignalWait` timeout is also pausable (Stage B change,
kept in Stage C): while paused it does not fire and a paused transition is never
force-completed; the remaining timeout runs after unpausing. Its two safeguards
are unchanged when unpaused — a dropped signal still times out, and a
never-arriving signal still times out.

---

## 16. New-game integration (and the Exact Alex Brumby bypass)

```
NEW GAME ─▶ Name Entry ─┬─ exact "Alex Brumby" ─▶ GameRoot (directly)
                        └─ any other valid name ─▶ Introduction ─▶ title ─▶ GameRoot
CONTINUE / LOAD ────────────────────────────────▶ GameRoot
```

- `MainMenu.should_play_introduction(name)` returns
  `name != "Alex Brumby"` — a **case-sensitive, exact** comparison against the
  **already-normalized** name. Space-normalized variants
  (`"Alex  Brumby"`, `" Alex Brumby"`, `"Alex Brumby "`) normalize to the exact
  name and bypass; `"alex brumby"`, `"Alex brumby"`, `"ALEX BRUMBY"`,
  `"Alex Brumby Jr"` and `"Alex"` all play the introduction.
- The legacy `is_secret_route` flag uses a **separate, case-insensitive**
  comparison (`"alex brumby".to_lower() == "alex brumby"`) inside
  `NameEntry.gd`. **The two rules are intentionally different and must not be
  unified.** For the exact name both fire; for a lowercase name the flag is set
  but the introduction still plays.
- `is_secret_route` currently has no gameplay consumer — it is written, emitted
  via `secret_route_changed`, persisted, and round-tripped by tests. It becomes
  behaviourally significant only when a secret-ending consumer is added.

## 17. Continue / Load behaviour

Load calls `GameState.load_game()` then `_start_game()` with no introduction
argument, so it goes **straight to GameRoot** and never replays the
introduction. Quitting during the introduction writes only the confirmed name
(and other progress); the introduction itself saves nothing, so Continue after
a mid-introduction quit loads Home normally.

---

## 18. Testing

Run every suite with the project's Godot 4.7.1 executable. All suites redirect
`application/config/name` to a disposable profile in `_init()` **before the
autoloads load** (see §19).

| Suite | What it covers |
|---|---|
| `res://tests/cutscene_test.gd` | T1 content integrity; T2/T2b presentation + `stop()`; T3 transition pair + gameplay-fade regression; T4 introduction end-to-end + hand-off; T5 pause semantics; T6 run-generation race; **T7 cover-phase interruption** (all phases + free-during-transition); **T8 ownership** (concurrency, recovery, cancellation, destruction, duplicate start); **T9 resource integrity + title content/font**; **T10 illustration cover-fit scaling**; **T11 audio config/lifecycle (Master bus)**; **T12 cleanup + non-skippable**; **T13 slide-owned zoom/pan** (all six configurations, continuity across narration, pause, coverage, stop); **T14 cutscene audio cues** (the introduction's six-cue table, the derived 2 s pre-roll, absolute cue times, smooth scheduled fade-out, whole-track cues, overlap, no restart on a slide change, Master routing, pause/resume, the tail, cleanup, BUSY/INVALID arming nothing); **T15 image swipe** (one play per incoming transition, never on the reveal, never on gameplay fades or resets) |
| `res://tests/exterior_ambience_test.gd` | the AudioManager exterior ambience: player config + Master routing + seamless loop, session/zone wiring (outside plays, inside stops, no session is silent, restore-at-session-start), smooth 1 s fades, mid-fade reversal without restart, no duplicate players, pause behaviour, cleanup |
| `res://tests/transition_signal_test.gd` | `SignalWait` unit behaviour, `TransitionScreen` fades, full door transitions, **T4 pausable-timeout behaviour** |
| `res://tests/door_knock_test.gd` | the Home door-knock mission (uses the shared fade helpers) |
| `res://tests/main_menu_e2e_test.gd` | **real MainMenu** end-to-end: normal player → Introduction; exact Alex Brumby → GameRoot; case rules + legacy flag; Continue → GameRoot; duplicate confirmation |
| `res://tests/routing_probe_runner.gd` | runs `main_menu_routing_probe.gd` under a disposable profile (the probe `extends Node`, so it cannot redirect the profile itself) |

Run form (headless, one suite per process):

```
Godot_v4.7.1-stable_win64.exe --headless --script res://tests/cutscene_test.gd
```

Exit code `0` = all checks passed. `cutscene_test` intentionally prints exactly
NINE misuse error lines — T3 (5: reveal-without-cover, a cover from a
non-owner, a duplicate cover, a gameplay fade during the pair, a cover during a
gameplay fade), T8 (2: a BUSY rejection and a duplicate `start()`) and T14 (2:
a cue without a stream, and a BUSY rejection); those are expected, not
failures.

Visual harness: `res://tests/cutscene_visual_test.tscn` runs the real
introduction with shortened pacing (empty `destination_scene_path`, so it stops
on the title card) and prints a `[cutscene_visual] t=…` timeline for targeted
screenshots.

---

## 19. Disposable-profile requirement (data safety)

**Never** run gameplay-reaching tests against the developer's real profile
(`%APPDATA%\Godot\app_userdata\Horror`). Every test that can reach GameRoot or
write a save must:

1. Set `ProjectSettings.set_setting("application/config/name", "<UniqueTest>")`
   in `_init()` — **before** the autoloads are added (only works from a
   `SceneTree` main-loop script; a `Node` scene script runs too late).
2. Verify `ProjectSettings.globalize_path("user://")` contains the test name
   before any write.
3. Clear its own `user://` save fixtures at the start for determinism.

After running tests, verify the real profile's files are byte-unchanged. See
`res://AGENTS.md` and the GameData README for the established pattern.

---

## 20. Known limitations

- **One presentation at a time** (§5). A second concurrent `start()` is rejected
  as `BUSY`; there is no request queue.
- **Non-skippable** by design: the presentation declares no input handler.
- **`BUSY` emits no `presentation_finished`.** `start()` returns the result
  instead; only accepted runs (`COMPLETED`, or `INVALID_DATA` which aborts
  immediately) emit the completion signal.
- **Illustration cover-fit uses frame 0** of the current animation. Frames added
  later must match that size.
- **Rendering is not verified at every resolution.** The cover-fit math is
  unit-tested (T10) rather than rendered; the layout is authored for 1920×1080.
- **Fonts.** The main Introduction wordmark uses the supplied Cinzel variable
  font at weight 500. The tagline and narration retain Roboto Condensed Italic.
  The separate `The Veil.webp` reference mentioned in the visual brief was not
  present in the supplied attachments during this update; the written style
  direction was used.
- **Visual limits.** The headless cutscene suite checks title content/font
  configuration and movement lifecycle, but it does not render-sample every
  viewport. Use the live visual harness to judge glow, grain, and atmosphere
  on the target display before tuning those artistic values further.
- **Audio is verified by state, not by ear** in headless runs (stream type, bus,
  play-during-reveal, silent-hold, position advance, fade ramps, stop/restart,
  cue arming/timing/cleanup) — see T11/T14 and the exterior-ambience suite.
  Nobody has listened to the mix; only the routing, timing and state are
  verified.
- **Amb2's requested ending (00:01:39:50 = 99.50 s) is not carried.** The
  introduction hands off to gameplay with `TransitionExecutor.fade_to_black`
  and the scene — including presentation-owned cue players — is freed at that
  hand-off, which the authored pacing puts at ≈98.43 s. Keeping 99.50 would
  cut the file at full level mid-cutscene (its fade could not even start
  before teardown), so the 1 s fade-out is aligned to teardown instead:
  97.40 → 98.40. This is the documented 0.33-s-class adjustment (the recorded
  visual cutscene end is 99.17 s; 98.40 is ≈0.77 s earlier than that, ≈1.10 s
  earlier than the requested 99.50). Do not restore 99.50 without changing the
  hand-off.
- **"Entire Track" cues outlast their recorded intervals** (reported, never
  silently trimmed): Crow's imported length is 6.7164 s against a 5.77 s
  interval (+0.95 s); each door knock is 6.3269 s against ~2 s intervals, and
  because both playbacks use the whole source they overlap for ~2 s (two
  independent players, by design); The_Veil is 4.6827 s against a 4.47 s
  interval (+0.21 s).

---

## 21. Transition noise and shader precision

The original V5.2 diagnosis found that the former cutscene fBm shader used a
`sin(dot(...))` hash over screen-scaled coordinates. On Forward+ D3D12 it
produced fixed axis-aligned patches in isolation captures. Replacing that hash
with a bounded `fract`-based hash removed the straight patches. The current
cutscene mask still uses that bounded hash on small UV-space lattice values;
canvas shaders must not use sine-based hashes with large coordinate inputs.
The atmosphere retains its own bounded hash and grain-time wrapping.

## 22. Transition presentation

### Gameplay fade

Gameplay continues to use the independent `ColorRect` and
`ShaderMaterial_dissolve`. The former shader hardcoded black, so
`ColorRect.color` did not affect its output. The shader now eases progress with
`smoothstep` and uses an explicit charcoal-green tint (`0.020, 0.026,
0.024`). The `fade_to_black` and `fade_to_normal` AnimationPlayer durations
remain 0.8 s and 1.0 s. `TransitionScreen.gd`, its signals, pause blocker,
scene handoff, timeout recovery, and public APIs were not changed.

### Cutscene organic dissolve

The independent `CutsceneDissolve` full-screen `ColorRect` uses a stable,
procedural, domain-warped mask. Two low-frequency value-noise fields warp the
UV domain; a three-octave fBm field supplies broad flow and a higher-frequency
value-noise layer adds restrained wisps. That field is added to a diagonal
screen-space sweep, so the cover advances as one connected front rather than
separate blobs. The cover and reveal animate the same mask in opposite
progress directions. No time-varying random input is used, so the pattern
stays fixed throughout each pair.

`progress` is expanded by the soft threshold so zero is fully clear and one
is fully covered with no holes. At full coverage the reveal starts with the
same pattern, avoiding a jump. The default ink is `Color(0.020, 0.026, 0.024)`;
a muted charcoal-green edge tint (`Color(0.060, 0.078, 0.070)`) is blended in
subtly at the moving boundary. The shader defaults are `pattern_scale=5.0`,
`warp_strength=0.22`, `edge_softness=0.12`, and `edge_strength=0.16`. Its
six value-noise evaluations in total (two warp fields, three fBm octaves, and one detail sample) stay bounded to this one
overlay; it has no screen-texture copy, generated texture, extra node, or
per-transition allocation. The existing 0.5 s cover and 0.55 s reveal tracks,
phase machine, ownership, mutual exclusion, waits, and reset recovery remain
unchanged.

### Visual and performance verification

Windowed Forward+ captures from Godot 4.7.1 on an NVIDIA GeForce GTX 1650 are
saved under `Visual_Review/Transition_V2/captures-1920x1080/` and
`Visual_Review/Transition_V2/captures-1280x800/`. Each folder contains cover
start/mid/near-complete/full, reveal start/mid/near-complete/clear, and gameplay
fade/reveal stages. Both the 1920×1080 target and a non-16:9 1280×800 window
were visually inspected.

An uncapped one-second frame-count comparison on the static illustration
capture scene measured 2219 FPS (0.45 ms/frame) with the cutscene overlay
hidden and 1037 FPS (0.96 ms/frame) with the mask visible at 1920×1080. At
1280×800 it measured 2775 FPS (0.36 ms/frame) off and 1584 FPS (0.63 ms/frame)
on. These are approximate whole-frame timings for the capture harness, not
isolated GPU timestamps or full-game benchmarks.

`cutscene_test.gd` passed 303 checks, `transition_signal_test.gd` passed 58,
`door_knock_test.gd` passed 98, and `main_menu_e2e_test.gd` passed 30. The
transition tests ran under their built-in disposable user-data profiles; the
real `Horror` profile save/settings fingerprint was identical before and
after. The live GPU runs still log Godot's `_save_to_cache` `f.is_null()`
shader-cache diagnostic, but both shaders render and the new mask has no
screen-aligned block pattern in the captures. Only Forward+ on this GPU was
visually checked; other GPU vendors and the Compatibility renderer remain
unverified.