# THE VEIL — VISITOR CHARACTERS & NPC ASSET WORKFLOW

**Project:** THE VEIL  
**Godot project:** `C:\horror`  
**Protected player character:** Alex Brumby  
**NPC sprite-sheet staging folder:** `C:\horror\Contiunous Of The Game\Characters\premade-npc-spritesheets\`  
**Original download folder:** `C:\Users\July\Downloads\premade-npc-spritesheets\`  
**Permanent character asset root:** `C:\horror\Assets\Sprites\Character\`  
**Document purpose:** Guidance for inspecting, selecting, organizing, implementing, and later replacing THE VEIL's visitor-character assets.

This README is a character-production reference. It does not authorize unrelated changes to the project. Follow the scope of the separate implementation request that accompanies it. Before changing anything, inspect the actual project and follow its existing architecture wherever it is sound.

---

# 0. SUBSYSTEM OWNERSHIP AND CROSS-SYSTEM INTEGRATION

This README owns visitor identities, character assets, dialogue/behaviour, nighttime scheduling, knock handling, admission/refusal, inside-house state, and the Imposter sleep consequence. It is not the implementation authority for the house layout, computer interface, inventory, or shared save/day-transition architecture.

Related authoritative specifications:

- `C:\horror\Contiunous Of The Game\TilesSpritesEnvironment\Readme.md` — physical room geometry, navigation, collisions and house-side interaction anchors.
- `C:\horror\Contiunous Of The Game\Computer\Readme.md` — computer session, Secret Game progression, daily entry/completion rules, Day 3 Human-admission check, and the shared sleep/day-transition integration contract in Section 10.4.
- `C:\horror\Contiunous Of The Game\Inventory And Items\Readme.md` — inventory, item interaction and inventory/inspection input ownership.

Read the applicable project instructions (including `AGENTS.md`, where present) and verify the actual implementation before editing. A separate task must explicitly authorize visitor work. The Environment → Computer checkpoint requirement remains unchanged; this document does not establish an additional mandatory phase order for independent NPC asset work.

Visitor work may supply the stable visitor facts and event interfaces consumed by the Computer subsystem. Do not implement the Computer subsystem or duplicate its progression checks. If a dependent subsystem is not implemented yet, document the missing contract and keep the independent work testable; do not invent production data or report an end-to-end integration as complete.

Use the existing authoritative owners for time, input, persistence and audio. Do not add competing managers, write to Alex's protected files, or modify room geometry or other subsystems merely to accommodate visitor work.

---

# 1. CORE REQUIREMENT

THE VEIL needs named, visually distinct visitors who arrive at Alex Brumby's house at night. Each visitor must have an individual identity, role, personality, appearance, dialogue, and movement style.

The project already has its playable character, **Alex Brumby**. Alex's existing artwork and implementation are protected. His sprite sheet is a visual and technical reference for the NPC art style and sheet conventions, not an asset to replace or modify.

## 1.1 Alex must remain untouched

Do not:

- Replace Alex's artwork with an NPC asset.
- Move, rename, recolour, crop, or overwrite Alex's existing files.
- Rebuild or restyle Alex's character scene.
- Change Alex's sprite dimensions, frame layout, palette, animation timing, pivot, collision, controller, or implementation without explicit authorization.
- Refactor Alex's scripts as part of NPC work.
- Use Alex as a test target for broad changes that are not required to make visitors work.

Inspect Alex only as a reference. You may read his existing assets and setup to understand the project's character conventions, but do not write to them.

---

# 2. NPC SPRITE-SHEET SOURCE FILES

The project contains twelve premade NPC sprite sheets. Treat them as a source library of candidate character artwork. They are intended to provide usable temporary visitor visuals that can later be edited or completely replaced by the user.

Expected staging files:

```text
C:\horror\Contiunous Of The Game\Characters\premade-npc-spritesheets\npc1.png
C:\horror\Contiunous Of The Game\Characters\premade-npc-spritesheets\npc2.png
C:\horror\Contiunous Of The Game\Characters\premade-npc-spritesheets\npc3.png
C:\horror\Contiunous Of The Game\Characters\premade-npc-spritesheets\npc4.png
C:\horror\Contiunous Of The Game\Characters\premade-npc-spritesheets\npc5.png
C:\horror\Contiunous Of The Game\Characters\premade-npc-spritesheets\npc6.png
C:\horror\Contiunous Of The Game\Characters\premade-npc-spritesheets\npc7.png
C:\horror\Contiunous Of The Game\Characters\premade-npc-spritesheets\npc8.png
C:\horror\Contiunous Of The Game\Characters\premade-npc-spritesheets\npc9.png
C:\horror\Contiunous Of The Game\Characters\premade-npc-spritesheets\npc10.png
C:\horror\Contiunous Of The Game\Characters\premade-npc-spritesheets\npc11.png
C:\horror\Contiunous Of The Game\Characters\premade-npc-spritesheets\npc12.png
```

The original download folder is:

```text
C:\Users\July\Downloads\premade-npc-spritesheets\
```

Use the project staging folder as the primary source when it exists. If it is missing or incomplete, inspect the original Downloads folder and report which source was used. Do not silently substitute unrelated files. The spelling `Contiunous Of The Game` above is the path supplied by the user; inspect the actual folder name rather than assuming it has been corrected.

## 2.1 Inspect all twelve sheets before selecting characters

Open and visually inspect every file from `npc1.png` through `npc12.png`. Do not select assets using filenames, file sizes, or assumptions alone.

For every sheet, determine and record:

- Image dimensions and format.
- Transparency/alpha information.
- Whether it contains one character, multiple characters, an atlas, tiles, or unrelated elements.
- Character silhouette, proportions, and on-screen scale.
- Pixel density and visual finish.
- Palette and shading style.
- Facing directions and animation rows.
- Frame boundaries and whether the sheet follows the expected 4-by-8 layout.
- Available animation sets and their actual content.
- Whether a complete character or only a coherent region can be extracted.
- Missing, duplicated, unfinished, or incompatible frames.
- Whether the asset is suitable for use as-is, suitable after a clean crop, or unsuitable.

Use visual previews or a contact sheet where useful. Metadata alone is not sufficient; inspect the actual artwork.

## 2.2 Selection quality rules

The user supplied these sheets because they are expected to be reasonably close to Alex's pixel-art style. Nevertheless, evaluate each one.

Compare:

- Pixel scale and apparent pixel size.
- Character height and proportions.
- Shared perspective.
- Palette compatibility with Alex and the environment.
- Outline weight and selout/shading treatment.
- Detail density and visual finish.
- Readability at the game's target display resolution.
- Whether the supplied frames support the intended character behaviour.

Do not blindly use all twelve sheets. Do not randomly combine unrelated images, tiles, body parts, or animation frames. Do not display an entire atlas as one character. If a sheet contains several pieces, isolate only a coherent character or animation sequence using the actual visible boundaries.

Do not use an asset merely to increase the visitor count. A smaller, coherent roster is better than a large roster of mismatched or poorly integrated characters.

If a sheet is unsuitable, reject it or reserve it as an unused source and explain why. If only part of it is suitable, record the exact region and frames used.

Do not aggressively recolour, resize, redraw, or distort a source sheet to force it into the project. Preserve each original source and document any derived edit.

## 2.3 Selection report

Record the result of inspecting all twelve files in a report or the character roster:

| Source sheet | Inspection | Decision | Selected character/region | Reason / issue |
|---|---|---|---|---|
| `npc1.png` | Required | Use / Partial / Reserve / Reject | Record result | Record reason |
| `npc2.png` | Required | Use / Partial / Reserve / Reject | Record result | Record reason |
| `npc3.png` | Required | Use / Partial / Reserve / Reject | Record result | Record reason |
| `npc4.png` | Required | Use / Partial / Reserve / Reject | Record result | Record reason |
| `npc5.png` | Required | Use / Partial / Reserve / Reject | Record result | Record reason |
| `npc6.png` | Required | Use / Partial / Reserve / Reject | Record result | Record reason |
| `npc7.png` | Required | Use / Partial / Reserve / Reject | Record result | Record reason |
| `npc8.png` | Required | Use / Partial / Reserve / Reject | Record result | Record reason |
| `npc9.png` | Required | Use / Partial / Reserve / Reject | Record result | Record reason |
| `npc10.png` | Required | Use / Partial / Reserve / Reject | Record result | Record reason |
| `npc11.png` | Required | Use / Partial / Reserve / Reject | Record result | Record reason |
| `npc12.png` | Required | Use / Partial / Reserve / Reject | Record result | Record reason |

Do not invent inspection results before opening the images.

---

# 3. ALEX'S SPRITE SHEET — SHARED NPC TECHNICAL REFERENCE

The user's `Player.md` analysis documents Alex's sprite sheet, `player_1.png`, and establishes the project's current character-art conventions. Use the following **technical conventions as the expected baseline for NPC sheets**. The NPC sheets are expected to follow the same general sheet rules and perspective, but inspect each source to confirm that its actual frames conform before importing or cropping it.

Alex's exact clothing and hair colours are **not** a mandatory palette for visitors. Visitors may have their own clothing colours and individual appearance. The skin palette is shared and should remain compatible with Alex's skin colours.

## 3.1 Expected sheet layout

| Property | Expected convention |
|---|---|
| Canvas | `256 × 512 px` |
| Aspect ratio | `1:2` |
| Grid | `4 columns × 8 rows` |
| Total frames | `32` |
| Cell size | `64 × 64 px` |
| Godot `Sprite2D` sheet settings | `hframes = 4`, `vframes = 8` |
| Texture filtering | Nearest-neighbour; preserve hard pixel edges |
| Background | Transparent |
| Alpha style | Hard/1-bit alpha expected; verify each sheet |
| Pivot/origin | Bottom-centre of the character's feet |
| Feet alignment | Feet should align with the bottom of the 64 × 64 frame (reference y = 63) |
| General character bounds | Approximately `28–35 px` wide and `47–50 px` tall per frame |
| Reference frame bounds | Alex top-left frame: `33 × 50 px` within its cell |
| Perspective | 3/4 top-down, showing the top of the head plus face and torso |
| Style | 16-bit-era RPG pixel art, chibi proportions |
| Outline | Avoid a solid black outline; form the silhouette with controlled dark shading/selout |
| Lighting | Top-front lighting, with hair/top highlights and shadows beneath the chin |

These dimensions are the expected NPC baseline, not permission to distort an asset that differs. If a particular sheet has a different canvas or frame arrangement, inspect and document it. Use the correct frame size and animation mapping for that sheet rather than forcing it into an incorrect grid.

## 3.2 Direction and row layout

The expected 4-column × 8-row layout follows this directional organization:

| Rows | Set | Facing direction |
|---|---|---|
| 1 | Set A | Down / front |
| 2 | Set A | Left |
| 3 | Set A | Up / back |
| 4 | Set A | Right |
| 5 | Set B | Down / front |
| 6 | Set B | Left |
| 7 | Set B | Up / back |
| 8 | Set B | Right |

Set A and Set B are two separate animation sets. Alex's sheet suggests a smaller movement/bob set and a stronger two-step movement set, but do not assume that every NPC sheet assigns the same semantic action to each set without checking the frames. Identify whether each set is idle, walk, run, or another action from the actual poses.

Rows 4 and 8 may be generated by mirroring rows 2 and 6 **only when the source frames are genuinely symmetrical/mirror-compatible**. Inspect the character and any directional details first. Do not use `flip_h` if it would reverse clothing details, hair parting, accessories, handedness, or other asymmetrical features incorrectly.

For Alex, the two sets are arranged as front/down, left, back/up, and right directions in rows 1–4 and 5–8 respectively. Use that as the reference mapping when an NPC sheet confirms the same layout.

## 3.3 Pivot and in-game positioning

The expected pivot is bottom-centre, with the feet touching the bottom of the frame. This supports consistent ground placement and sorting.

Alex's reference setup uses a `Sprite2D` with `hframes = 4`, `vframes = 8`, nearest filtering, and a vertical offset of `-32` so the feet align with the node origin. This is a useful starting reference for NPCs that use the same 64 × 64 cell layout.

Do not change Alex's settings. For NPCs, use the same convention only after confirming that the selected frames use the expected cell size and feet alignment.

A small feet-area collision shape is preferred over collision covering the entire visible sprite. Alex's reference uses approximately `20 × 12 px` around the feet. NPC collision dimensions may be adjusted to fit their actual body and movement, but keep the collision focused on the ground-contact area and avoid oversized collision boxes.

## 3.4 Shared skin colours — retain compatibility

The skin colours identified in Alex's finished reference frame are the shared skin reference for NPCs:

| Skin role | Hex |
|---|---|
| Main skin | `#DFB39E` |
| Mid skin shade | `#C79B8B` |
| Skin shadow | `#A37F72` |
| Deep skin shade | `#74574A` |
| Light skin highlight | `#E9B5A3` |

Use these colours as the shared skin-palette reference when editing or creating NPC art. If a supplied sprite already uses the corresponding skin colours, preserve them. Do not recolour the whole character to force a match.

**Do not impose Alex's clothing colours on visitors.** NPC clothing can have different colours and designs. Hair and other character-specific colours can also vary to preserve each visitor's identity. The objective is a coherent shared art style and compatible skin rendering, not identical outfits.

The full Alex colour table, per-colour pixel counts, unfinished-frame off-palette counts, and other pixel-statistics from `Player.md` are not required for NPC implementation. They describe Alex's individual artwork rather than universal NPC rules.

## 3.5 Godot import and animation setup

For a confirmed 4 × 8 NPC sheet using 64 × 64 cells:

- Use the existing project convention for `Sprite2D`/`AnimatedSprite2D` and animation resources.
- If using `Sprite2D` sheet slicing, set `hframes = 4` and `vframes = 8`.
- Use nearest filtering.
- Preserve transparency and avoid lossy import settings.
- Maintain the bottom-centre feet pivot.
- Keep animation frame references centralized in the relevant resource or character configuration rather than scattering numeric frame indices through scripts.
- Use the direction/row mapping above only after verifying the sheet.

Prefer the animation/resource approach already used by the project. Do not introduce a second animation architecture just for NPCs.

---

# 4. MOVING AND ORGANIZING SOURCE ASSETS

The NPC source files should be organized under:

```text
C:\horror\Assets\Sprites\Character\
```

Recommended permanent source archive:

```text
C:\horror\Assets\Sprites\Character\_SourceSheets\
    npc1.png
    npc2.png
    npc3.png
    npc4.png
    npc5.png
    npc6.png
    npc7.png
    npc8.png
    npc9.png
    npc10.png
    npc11.png
    npc12.png
```

Use a safe, verifiable transfer:

1. Inspect the actual staging folder and confirm which expected files exist.
2. Inspect the destination and detect any name conflicts before copying.
3. Create `_SourceSheets` if it does not exist and if folder creation is within the authorized task scope.
4. Copy the twelve original PNG files into `_SourceSheets` first.
5. Verify every copied file opens and matches its source (hash comparison is preferred where practical).
6. Preserve the original Downloads folder as an untouched backup.
7. Remove the staged copies from `Contiunous Of The Game\Characters\premade-npc-spritesheets\` only when the implementation request explicitly authorizes moving/cleaning that staging folder and after successful verification.
8. Never delete, rename, or reorganize unrelated files or parent folders.
9. Never overwrite a conflicting destination file silently. Compare both files and report/resolve the conflict safely.

The untouched source atlases belong in `_SourceSheets`. The game should use selected character-specific derived assets in each visitor's folder, not load raw source atlases directly at runtime unless a complete sheet is intentionally retained and documented.

Before including the supplied artwork in a commercial release, inspect any accompanying licence/readme or source information. If usage rights are missing or unclear, flag that issue; do not assume commercial redistribution is allowed.

---

# 5. INDIVIDUAL CHARACTER FOLDERS

Create an individual folder for every selected visitor under:

```text
C:\horror\Assets\Sprites\Character\
```

Use a filesystem-safe name derived from the character's full name, such as `FirstName_LastName`. Keep the correctly formatted full name in the character profile and dialogue.

Illustrative structure (names below are examples only, not assigned characters):

```text
C:\horror\Assets\Sprites\Character\
│
├── _SourceSheets\
│   ├── npc1.png
│   ├── npc2.png
│   └── ...
│
├── Ellen_Marlow\
│   ├── Ellen_Marlow_Spritesheet.png
│   ├── Ellen_Marlow_Portrait.png       (only if needed)
│   └── Character_Profile.md
│
├── Daniel_Hayes\
│   ├── Daniel_Hayes_Spritesheet.png
│   └── Character_Profile.md
│
└── [Other_Selected_Visitor]\
    ├── [Character]_Spritesheet.png
    └── Character_Profile.md
```

The actual character names must be selected deliberately after inspecting the sprites.

Keep executable scripts and reusable Godot scenes in the existing `Scenes` and `Scripts` architecture if that is how the project is organized. Do not put executable code inside the sprite asset directory merely to satisfy a folder example. Cross-reference each character's exact scene, script, and data-resource paths from the profile and central roster.

For every selected visitor, create or integrate:

- A dedicated reusable character scene (`.tscn`) in the appropriate existing scene directory.
- A character profile/data resource using the project's established data conventions.
- A sprite resource with named animations.
- Required interaction points, markers, and collision components.
- Shared visitor behaviour, with character-specific behaviour only where genuinely necessary.
- A documented link between the character asset folder, scene, scripts, data, and visitor registry.

Do not create twelve duplicate scripts containing identical logic. Prefer shared visitor behaviour with per-character configuration. Do not create unnecessary managers or a speculative general-purpose NPC framework.

---

# 6. EACH VISITOR MUST HAVE AN INDIVIDUAL IDENTITY

Treat each selected visitor as an individual character, not a generic sprite placed in the house.

Each character profile must document the following.

## 6.1 Identity

- Full first and last name.
- Stable internal character ID.
- Role/classification: `Human` or `Imposter`.
- Short background summary.
- Approximate age or age presentation only if useful and approved.
- Speech style and conversational temperament.

## 6.2 Personality

- Likes.
- Dislikes.
- General temperament.
- How they behave when questioned.
- How comfortable or uncomfortable they appear in Alex's house.
- Distinctive habits or mannerisms.

Likes and dislikes should help distinguish personality and dialogue. Do not invent complicated gameplay systems around them unless separately requested.

## 6.3 Gameplay behaviour

- First possible visit/day.
- Later return appearances, if any.
- Entry behaviour.
- Where they normally stand or sit.
- Whether they remain mostly still, move occasionally, or move frequently.
- How they react to dialogue and player decisions.
- Whether they are intended to leave before Alex sleeps.
- Their role in the night's danger, if applicable.

## 6.4 Visual assets

- Original source sheet filename (`npc1.png`–`npc12.png`).
- Whether the whole sheet or a cropped region was selected.
- Final selected asset filename.
- Exact asset path.
- Canvas and frame dimensions.
- Facing directions and animation rows.
- Available animation names and frame ranges.
- Any missing animation that currently uses a temporary substitute.
- Any intentional colour or visual edits made to the derived asset.

The AI may propose provisional names and character details to make the initial roster usable. Clearly mark invented character histories and unapproved story details as **PROVISIONAL**. Do not invent major family connections, central lore, or plot revelations for these visitors.

Do not assign a character's role solely from appearance. Human/Imposter classification is a deliberate story/gameplay decision and must be recorded. Keep the true internal classification separate from what Alex or the player knows about that character.

---

# 7. DIFFERENT VISITOR MOVEMENT STYLES AND BEHAVIOUR

Visitors should not all behave identically.

Some characters should remain relatively still. Others may move occasionally. A small number may be noticeably restless.

Example configurable movement profiles:

- `STATIONARY`: Mostly stays in one position. Uses idle/talking animations and moves only when entering or leaving, unless a specific event requires otherwise.
- `OCCASIONAL_MOVEMENT`: Sometimes changes position, turns, gestures, or briefly inspects a nearby area.
- `RESTLESS`: Moves more frequently within a small, intentional set of permitted positions or a defined movement area.

These are example labels; adapt them to the existing architecture.

Movement should look deliberate and character-specific, not like random wandering. A restless visitor must not walk through furniture, overlap the player, leave the intended room, or move continuously without a reason.

Per-character configuration should control movement profile, permitted positions/areas, movement frequency, pause duration, and appropriate reactions. Use existing movement and interaction systems where practical.

Every character should have a recognizable personality through dialogue, timing, movement, posture, and reactions—not merely a different sprite colour.

---

# 8. SPRITESHEET AND ANIMATION REQUIREMENTS

Inspect each selected sheet before configuring its animation resource. The expected baseline is the same 256 × 512 canvas, 4 columns × 8 rows, and 64 × 64 cell convention described in Section 3, but verify the actual file.

For every selected sprite sheet, document:

- Source image dimensions.
- Selected character region.
- Frame width and height.
- Number of frames.
- Direction and row mapping.
- Actual meaning of Set A and Set B.
- Playback speed.
- Looping or one-shot behaviour.
- Pivot/origin and feet alignment.
- Transparency/alpha.
- Texture filtering/import settings.

Use the actual compatible frames supplied by the source. Do not invent animation frames by slicing unrelated parts of the image.

Where an essential animation is missing, use a coherent temporary substitute and document it as temporary. Do not claim that an animation exists if it does not.

Possible common animation names:

- `idle`
- `talk`
- `enter`
- `leave`
- `turn`
- `walk`
- `sit`
- `react`

Not every visitor requires every animation. Add only what the character's behaviour needs.

Use stable named animation interfaces so a future custom sprite sheet can replace the temporary one without rewriting visitor logic. Gameplay code should request animations by name rather than rely on scattered hardcoded frame indices.

If an imported sheet has multiple characters or atlas regions, create a clean, character-specific derived asset. Preserve the original sheet in `_SourceSheets` and document the crop/selection.

---

# 9. VISITOR GAMEPLAY AND NIGHTTIME DANGER

Visitors arrive at Alex's house at night. The current design target is approximately five arrivals per night, with randomized intervals strictly inside the nighttime window.

For each visitor encounter:

1. The visitor knocks at the door.
2. Alex approaches/interacts with the door.
3. The visitor can provide their full name and take part in the available questioning/dialogue.
4. The player decides whether to let the visitor enter or refuse them.
5. If admitted, the visitor enters and remains tracked as inside the house until they leave or another explicitly designed event changes that state.
6. The game records the encounter and the player's decision for later consequences.

A refused visitor must not be treated as being inside the house.

## 9.0 Nighttime scheduling and pending decisions

Use the existing authoritative world clock and visitor scheduler. Approximately five arrivals per night is a design target, not permission to force arrivals outside the established nighttime window. Randomize intervals using the existing scheduling conventions; do not create a second clock or scheduler.

- Distinguish a scheduled arrival, an active unresolved knock, a resolved admission/refusal decision, and a visitor physically/logically inside the house.
- Each encounter needs a stable identity separate from the visitor's character ID, so repeat visits and duplicate callbacks cannot be confused.
- Keep an unresolved knock pending while the computer desktop or Secret Game is active. Do not force the computer closed, steal its input focus, automatically decide the encounter, or discard it because another visitor arrives.
- Preserve later scheduled arrivals according to the existing queue/scheduling policy. An unresolved first knock must not be overwritten. Exact queue limits and treatment of arrivals that cannot be presented before dawn remain subject to the existing approved rules; do not invent new overnight carryover or automatic refusal behaviour.
- Expose the actual pending-decision state to the Computer subsystem. Once today's chapter is complete, that subsystem owns the gate on new computer sessions, not the visitor scheduler.
- Audio is feedback, not the authoritative event. A missing knock sound must not prevent the encounter from being registered or resolved. Reuse AudioManager and leave missing streams unassigned.
- Verify first-night/new-game scheduling, save/load restoration and repeated interaction. A player must not need to restart the application for a scheduled knock to work.

See Computer README Sections 9 and 12 for the consumer-side computer and input rules.

## 9.1 Current Imposter sleep consequence

The current intended basic rule is:

**If Alex goes to sleep while at least one admitted Imposter is still inside the house, Alex dies.**

For the current implementation, this can use a simple death/game-over outcome. A chase, hiding, escape, or other survival sequence may be designed in a later task. Do not implement those future mechanics unless separately authorized.

Important state distinctions:

- An Imposter who knocks but is refused is not inside the house.
- An Imposter who is admitted is inside the house until properly removed or marked as having left.
- If an admitted Imposter leaves before Alex sleeps, it must no longer trigger the sleep consequence.
- An admitted Human must not trigger the Imposter death condition.
- If multiple visitors are present, the condition must detect whether any admitted Imposter remains inside.

Keep the current consequence isolated behind a clear sleep-resolution condition so a later chase/hide system can replace the simple death outcome without rewriting visitor identities, admission state, or the character system.

Do not add the future chase/hide mechanics now.

## 9.2 Persistent admission history and current occupancy

Maintain two distinct authoritative facts using the existing visitor state and save architecture:

| Fact | Meaning | Consumer |
|---|---|---|
| Admission history | A visitor of a verified registered classification was actually admitted on a given main-game day. | Day 3 Human-admission check |
| Current inside-house state | A previously admitted visitor is still inside and has not left or been removed by an authorized event. | Imposter sleep consequence |

Record the admission day, stable character/encounter identity, and registered classification as needed to evaluate historical admissions reliably. Preserve an admitted Human's historical record when that Human leaves, a room changes, or a visitor node is freed. Do not infer departure from scene-tree destruction. A refused Human, a pending knock, or an unanswered dialogue question is not an admission.

Record admission/refusal, occupancy and history changes consistently through the existing save owner. Repeated signals, loading a save twice, or returning to the Home scene must not duplicate visitors or admissions. Never treat an absent/unknown record as definitive proof of no Human admission in a legacy save; use the established migration policy and report any unrecoverable history explicitly. Do not fabricate admissions or silently change visitor classifications.

## 9.3 Shared sleep and day-transition contract

The existing sleep/day-transition owner is the single authority that commits sleep outcomes and day advancement. Visitor code provides the verified predicate “at least one admitted Imposter is still inside”; it must not independently start a competing game-over transition when the bed interaction fires.

Follow Computer README Section 10.4 for the ordered resolution contract. Its recommended integration order (introduced to resolve the previously unspecified precedence) is:

1. Resolve ordinary sleep eligibility, then evaluate today's Secret Game entry/completion requirements before committing actual sleep.
2. If never entered, route to `DAILY_SECRET_GAME_NOT_ENTERED`; if entered but incomplete, block advancement without creating another ending.
3. If sleep is eligible and committed, evaluate current Imposter occupancy. An admitted Imposter still inside causes the existing simple death/game-over outcome; do not advance the day.
4. Only a surviving Day 2 → Day 3 transition evaluates the historical Human-admission condition before granting Day 3 control. If no Human was admitted in Days 1–2, route to `NO_HUMAN_ADMITTED_BY_DAY_3`.

The Day 1 grace period applies only to the historical Human requirement, not to the Imposter sleep consequence or the daily Secret Game requirement. Do not count a Human's departure against historical admission, and do not allow historical Imposter admission alone to trigger death if that visitor already left.

Use one transition lock/guard, one committed outcome, and the existing safe save lifecycle. Repeated sleep requests, duplicate signals, scene changes and save/load must not trigger two terminal events, clear progression prematurely or grant control after failure. Preserve the existing approved pending-visitor sleep eligibility rules; if they are absent or ambiguous, report the dependency rather than automatically resolving a knock or inventing a new story rule.

This is a shared integration contract, not authorization to build the Secret Game or its failure scenes during NPC work. If a later explicit user instruction changes the ordering, update the authoritative Computer contract and this cross-reference together.

---

# 10. CHARACTER SCENES, SCRIPTS, AND DATA

Inspect the project's existing architecture before creating files. Use established systems where appropriate.

Each selected visitor must have a distinct reusable scene and character data/profile. Share common behaviour where possible while allowing per-character configuration.

Conceptual responsibilities:

- **Character scene:** Visual hierarchy, sprite/animation node, position markers, interaction/collision components.
- **Character profile/data:** Full name, role, likes, dislikes, temperament, movement profile, schedule, source asset, and narrative notes.
- **Shared visitor behaviour:** Door/entry/exit, conversation integration, state tracking, and configurable movement.
- **Optional character-specific logic:** Only for a visitor that genuinely requires a unique action or event.

These are responsibilities, not a demand to create new managers or frameworks. Reuse existing systems if the project already provides them.

Changing one visitor's sprite, profile, or animation must not accidentally change another visitor.

---

# 11. CHARACTER FOLDER, ROSTER, AND REPLACEMENT DOCUMENTATION

The character asset root is:

```text
C:\horror\Assets\Sprites\Character\
```

Every selected visitor gets an individual folder named after their full name, for example:

```text
C:\horror\Assets\Sprites\Character\Ellen_Marlow\
```

The folder should contain the selected character artwork and a character profile or concise asset README. The registry must link to the exact scene, script, and data-resource paths.

Maintain a central character/asset registry at a location consistent with the existing project architecture. A possible path is:

```text
C:\horror\Assets\Sprites\Character\CHARACTER_ROSTER.md
```

For every visitor, record:

- Full name and stable character ID.
- Human/Imposter role.
- Likes and dislikes.
- Personality and speech style.
- Movement profile and behavioural differences.
- First visit and return appearances.
- Source sprite-sheet filename.
- Selected/cropped source region.
- Final/active sprite asset path.
- Scene path and important node path.
- Script path, if character-specific.
- Profile/data resource path.
- Available animations and missing temporary animations.
- Frame dimensions, directions, pivot, and import settings.
- Replacement requirements and status.

The user will later replace or improve individual character artwork and animations. The registry must make each update easy to request by full name, character ID, asset filename, and exact path.

Example future request:

"I've finished Ellen Marlow's walking sprite sheet. The new file is at `[FILE PATH]`. Replace her temporary walking animation while keeping her current character scene, dialogue, identity, and movement behaviour."

The AI should identify the correct character and asset without searching unrelated files or changing other visitors.

---

# 12. REPLACEMENT WORKFLOW — UPDATE THE ASSET, NOT THE WHOLE CHARACTER

When the user supplies a finished asset for a visitor:

1. Identify the visitor by full name or stable character ID.
2. Locate the character folder and central registry entry.
3. Locate the current runtime asset and its scene/animation references.
4. Inspect the new file's dimensions, frame layout, transparency, directions, and animation content.
5. Check compatibility with the documented character asset contract.
6. Replace or remap only the relevant visual/animation resource.
7. Preserve the visitor's name, role, likes/dislikes, dialogue, schedule, movement profile, and state logic.
8. Update the registry with the new asset path, dimensions, animation information, and status.
9. Test the changed character in the relevant scene.
10. Report precisely what changed and what was tested.

Do not rebuild an entire character scene merely because a sprite sheet changed.

Do not silently change the character's role, dialogue, schedule, or personality when the user only supplied new artwork.

If the new asset uses a different layout, update the animation resource deliberately and test it. Do not force it into the old frame grid incorrectly.

Preserve the previous active asset in an archive or source history where practical so the change can be rolled back.

---

# 13. VISUAL QUALITY AND STYLE MATCHING

A placeholder is not permission to use ugly, random, or visually incompatible artwork.

The selected NPCs should look like they belong in the same game as Alex.

Evaluate:

- Pixel density.
- Shared skin palette.
- Individual clothing and hair colours.
- Character proportions.
- Sprite scale.
- 3/4 top-down perspective.
- Outline/shading style.
- Detail density.
- Frame alignment.
- Overall visual quality.

Preserve the individuality of clothing and hair colours. Do not recolour every visitor into Alex's navy outfit.

If multiple sheets contain useful characters, choose a roster with visual variety while preserving a coherent overall style.

Do not use every candidate merely to increase visitor count. Do not combine characters from unrelated styles without justification. Do not stretch a sprite sheet non-uniformly to make it fit. Do not use filtering that blurs pixel edges.

If a temporary adjustment is required, preserve the original and document the derived file and its modifications.

---

# 14. IMPLEMENTATION AND QUALITY-CONTROL EXPECTATIONS

Before creating or modifying visitor assets, inspect the actual Godot project and relevant existing character, interaction, dialogue, day/night, inventory, save, and environment systems.

Use existing project systems where appropriate. Do not invent unnecessary global managers or duplicate functionality that already exists.

Do not modify Alex or unrelated systems as collateral work. Do not assume a feature exists merely because this README describes the intended design. Verify the actual implementation.

After implementation, test at minimum:

- Each selected character scene opens successfully.
- Each sprite resource loads correctly.
- The correct character appears at the intended position and scale.
- Each available animation plays correctly.
- Direction changes use the correct rows or verified mirroring.
- Visitors can enter and leave without getting stuck.
- Movement remains inside the intended room/area.
- Dialogue uses the correct full name.
- Character data reports the correct role and personality.
- Admission/refusal state is tracked correctly.
- Sleeping with an admitted Imposter still inside triggers the current death outcome.
- Refusing an Imposter does not trigger that outcome.
- A Human does not trigger the Imposter death condition.
- Visitors who have left no longer count as inside.
- Alex's existing assets and behaviour remain unchanged.
- First-night knocks work in a genuinely new game; loading or restarting does not duplicate or suppress scheduled encounters.
- A pending knock survives computer use, another scheduled arrival and save/load according to the existing queue policy.
- A Human admitted on Day 1 or Day 2 still counts toward the Day 3 requirement after leaving; a refused Human does not count.
- When the Computer integration is available, verify the combined sleep cases in Computer README Section 15.5, including simultaneous Imposter occupancy and unmet Secret Game progression.
- Verify repeated callbacks and sleep requests cannot create duplicate admissions or multiple terminal outcomes.

Testing claims must be based on actual results. Do not claim untested animations, scenes, or visitor combinations work.

---

# 15. REQUIRED REPORTING WHEN NPC WORK IS IMPLEMENTED

When a separate implementation request authorizes NPC work, report:

1. **Source-sheet inspection:** Results for `npc1.png`–`npc12.png`, including which were selected, partially used, reserved, or rejected and why.
2. **Asset transfer:** Which source files were copied/moved, where originals were preserved, and whether hashes/verification matched.
3. **Character roster:** Full names, IDs, Human/Imposter classifications, likes/dislikes, personalities, and movement profiles.
4. **Folders and assets:** Exact character folders, sprite assets, derived crops, and source archive paths.
5. **Scenes, scripts, and data:** Exact files created or modified and their responsibilities.
6. **Sprite/animation mapping:** Selected frames, frame sizes, direction mapping, animation names, and temporary substitutes.
7. **Gameplay integration:** Entry, exit, dialogue, admission, inside-house tracking, and sleep consequence.
8. **Alex protection:** Explicit confirmation that Alex's files and behaviour were not modified.
9. **Testing:** Actual test commands/scenes and results, plus manual checks still required.
10. **Outstanding issues:** Missing animations, unsuitable sheets, unclear asset rights, or incomplete behaviours.
11. **Cross-system contract:** Actual visitor state/save owner, pending-knock interface, historical admission versus current occupancy, sleep-resolution integration, and any missing Computer or progression dependencies. Distinguish fixture tests from full runtime integration.

Do not report all twelve sheets as integrated if some were only inspected or rejected.

---

# 16. FINAL CHARACTER-DIRECTION PRINCIPLES

THE VEIL's visitors must feel like individual people, even when they are eventually understood to belong to a supernatural world.

They should not be interchangeable sprites with identical idle behaviour and generic dialogue.

Each selected visitor should have:

- A proper full name.
- A stable identity.
- A Human or Imposter role.
- Likes and dislikes.
- A recognizable personality.
- A distinct movement style where appropriate.
- Individual dialogue and reactions.
- A documented visual asset and animation contract.

The supplied NPC sheets are candidate assets and can serve as the initial visitor artwork. The user may edit them or replace them completely later.

Alex's sheet provides the shared technical and visual reference: expected sheet dimensions, frame grid, pixel scale, pivot, perspective, direction mapping, filtering, and skin palette. Alex's clothing palette is not a requirement for NPCs; visitors retain their own clothing colours and individual appearance.

The source sheets must be inspected rather than blindly used. Selected characters must be organized under `C:\horror\Assets\Sprites\Character\`, with one folder per full name, while source originals are preserved in `_SourceSheets`.

Every visitor must have a documented identity, scene, data, and visual resource. Future artwork and animation updates must not require rebuilding functioning gameplay systems.

**Alex Brumby is protected. Visitors are individually designed. Source sheets are inspected before use. The NPC sheets follow Alex's technical sprite conventions where confirmed. Shared skin colours remain compatible; clothing colours remain individual. Character assets live under `C:\horror\Assets\Sprites\Character\`.**
