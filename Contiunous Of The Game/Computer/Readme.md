# THE VEIL — COMPUTER, WINDOWS XP INTERFACE & SECRET GAME

**Project:** THE VEIL  
**Godot project:** `C:\horror`  
**Subsystem:** Alex's in-world computer and the playable game called **The VEIL**  
**Source documentation location:** `C:\horror\Contiunous Of The Game\Computer\Readme.md`  
**Computer UI source assets:** `C:\horror\Contiunous Of The Game\Computer\Assets\Computer_UI\`  
**Secret Game source assets:** `C:\horror\Contiunous Of The Game\Computer\Assets\Secret_Game\`

**DOCUMENT STATUS: COMPUTER-SUBSYSTEM DESIGN AND IMPLEMENTATION REFERENCE — NOT AN IMPLEMENTATION REQUEST**

This README defines the intended computer experience, its visual direction, supplied asset sources, the five-day Secret Game progression, its relationship with nighttime visitors, and the required technical safeguards.

This document is a reference for a separately authorized implementation task. **It does not, by itself, authorize Codex/Astra to modify the Godot project, move assets, create scenes, write scripts, restructure folders, or change gameplay.** The separate task must define the implementation scope.

The computer is an important part of THE VEIL, not a decorative menu. It must feel like a believable early-2000s personal computer while providing access to a second, directly playable reality.

---

# 0. SUBSYSTEM OWNERSHIP, DEPENDENCIES & IMPLEMENTATION HANDOFF

This computer subsystem is coordinated with the Home Environments specification:

`C:\horror\Contiunous Of The Game\TilesSpritesEnvironment\Readme.md`

That document and this document have separate, authoritative responsibilities. **Do not merge them, duplicate their implementation instructions, or allow one subsystem to silently take ownership of the other.**

## 0.1 Ownership boundary

| Responsibility | Authoritative specification | What this Computer README may do |
|---|---|---|
| Home room artwork and room layout | `TilesSpritesEnvironment\Readme.md` | Treat room appearance and layout as existing environment context; do not rebuild it. |
| Physical computer placement, furniture artwork, world position, room collision, and the house-side interaction anchor | `TilesSpritesEnvironment\Readme.md` | Consume the verified interaction anchor and connect the computer interface to it. Do not recreate or relocate it. |
| Kitchen, bathroom, bedroom, hallway, stairs, room boundaries, and room-to-room transitions | `TilesSpritesEnvironment\Readme.md` | Do not modify these systems. |
| Windows XP desktop, computer screen content, windows, applications, and computer-specific input focus | This `Computer\Readme.md` | Own and implement these only when separately authorized. |
| `Computer_Frame.png`, `Wallpaper.png`, and the CRT treatment | This `Computer\Readme.md` | Own their inspection, runtime integration, display composition, and validation. |
| Secret Game scenes, five chapters, chapter assets, and computer-game progression | This `Computer\Readme.md` | Own these only within the separately authorized Computer task. |
| Visitor scheduling, visitor identities, door knocking, admission/refusal, and visitor character behaviour | The existing Visitor/Characters systems and their authoritative specifications | Integrate with their existing state/events. Do not create a duplicate visitor system. |
| Shared save system, GameState, AudioManager, and other existing project-wide services | Their existing project implementation and authoritative project conventions | Extend only where a verified computer requirement needs a minimal, compatible integration. |

The physical computer is an object in Alex's home, but its monitor UI and the game displayed inside it are a separate subsystem. The environment task owns where the computer exists in the house and how the player reaches its interaction anchor. This document owns what happens after that existing interaction opens the computer.

The companion `C:\horror\Contiunous Of The Game\Characters\Readme.md` owns visitor identities, scheduling, encounter decisions, admission history, current occupancy and the Imposter sleep predicate. This Computer README owns daily chapter progression and its two deferred failure reasons. Section 10.4 defines the shared ordering contract for the existing sleep/day-transition owner; neither subsystem may independently commit competing outcomes.

The `Inventory And Items\Readme.md` owns inventory/inspection interaction and its E-key behaviour. Computer work consumes the existing modal input architecture and must not redesign inventory. Follow `AGENTS.md` and applicable project instructions, where present, before modifying anything.

## 0.2 Environment phase is a prerequisite

The intended preparation/implementation sequence is:

1. Complete the Home Environments task using `TilesSpritesEnvironment\Readme.md`.
2. Verify the room layout, navigation, collisions, room transitions, and preservation/migration of all required house-side interaction anchors.
3. Record the final physical computer interaction anchor's actual scene/node path and confirm it still works.
4. Save and report a clear Environment completion checkpoint.
5. Only then begin the Computer implementation using this README as its authoritative subsystem specification.

**Do not begin Computer implementation while the Environment task is incomplete or its checkpoint is unverified.** If the Environment task is interrupted by a context/token limit, stop at a safe checkpoint, report completed and remaining work, and resume that same Environment task later. Do not switch to Computer merely because the Environment work paused.

Completion of the Environment phase does not automatically authorize Computer implementation. The user must provide a separate explicit implementation instruction, unless a future prompt explicitly authorizes both phases in sequence. Even when both phases are authorized, the Computer phase must not start until the Environment checkpoint passes.

## 0.3 Safe integration with the completed environment

When the Computer task begins:

- Inspect the completed Home scene and use the actual, current computer interaction anchor path recorded after the Environment phase.
- Do not assume that the old `LivingRoom/PlaceHolders/Computer_Area` path still exists; the Environment task is expected to migrate required functionality out of the obsolete `PlaceHolders` grouping.
- Do not recreate the physical computer sprite, furniture, room collision, interaction area, or positioning if the environment already provides them.
- Do not reopen or redo the Environment task's room layout, room art, stairs, bathroom, kitchen, bedroom, hallway, or lighting work.
- If the computer anchor is missing or broken, stop and report the exact dependency. Make only a minimal compatibility correction if it is clearly within the Computer task's authorized scope; otherwise request a separate Environment correction.
- Preserve the Environment task's verified checkpoint. Any necessary change to a shared Home scene must be narrowly scoped, explained, and regression-tested.

This dependency boundary prevents the Computer and Environment READMEs from giving Codex competing instructions about the same house nodes.

---

# 1. PURPOSE AND CORE DIRECTION

Alex's computer has two connected parts:

1. **The Windows XP-style desktop:** The computer interface used by Alex inside his house. It contains a wallpaper, desktop icons, windows, a taskbar, a Start menu, and a small collection of ordinary computer applications.
2. **The Secret Game — `The VEIL`:** A custom desktop application that launches the separate playable reality. It has five levels, with one level assigned to each of the five main-game days.

The two parts must feel like one coherent computer. The Secret Game should open inside the computer's visible display area, not appear as an unrelated full-screen transition that forgets the monitor frame and its visual treatment.

The intended experience is an ordinary early-2000s Windows XP computer that gradually becomes one of the most important parts of the horror story.

## 1.1 Non-negotiable principles

- Preserve Alex Brumby's existing player character and its implementation. Computer work must not modify Alex's sprite, character scene, controller, animation setup, or unrelated gameplay behaviour.
- Inspect the actual Godot project and its existing computer, UI, input, save, and scene architecture before changing anything.
- Respect the subsystem ownership and Environment prerequisite in Section 0. Do not duplicate or redo work owned by `TilesSpritesEnvironment\Readme.md`.
- Temporary computer and Secret Game visuals must be clear, coherent, and visually suitable for actual gameplay. Temporary means replaceable, not crude or unfinished-looking; an asset may remain permanently if the user likes its quality.
- Use the supplied source assets selectively. Inspect the actual images; do not assume that every file is suitable or that every atlas should be used in full.
- Build a complete, visually considered interface. A large blank rectangle, an empty desktop, or a few unrelated icons is not an acceptable finished placeholder.
- Use `Wallpaper.png` as the intended desktop wallpaper. It is a selected asset, not a request to invent a different generic wallpaper.
- Use `Computer_Frame.png` as the monitor/television frame, with the actual desktop or Secret Game image displayed in its screen opening.
- Apply the intended subtle CRT/television treatment to the active screen content while preserving readability and accurate interaction.
- Keep the Windows XP desktop and the Secret Game logically separate, but integrate them through a stable computer-screen presentation.
- Implement only the single primary five-day gameplay route described here. Do not add alternate story routes, multiple endings, extra cutscenes, secret branches, or unapproved narrative content.
- Keep future ending and failure content behind clearly named, replaceable endpoints. Do not build those future scenes now.
- Do not invent story facts, visitor records, computer documents, passwords, emails, or character relationships that have not been approved.
- Do not make broad refactors or add managers/autoloads/frameworks without evidence that the existing architecture requires them.
- Do not claim the result is bug-free. Perform and report concrete tests, and identify anything that still requires manual validation.

---

# 2. THE COMPUTER'S PLACE IN THE GAME

The computer is located in Alex's actual house. It is an in-world object that the player approaches and interacts with through the existing interaction system. Its physical placement, visible furniture/object artwork, room collision, and house-side interaction anchor belong to the Home Environments subsystem defined in `C:\horror\Contiunous Of The Game\TilesSpritesEnvironment\Readme.md`. This Computer specification begins at the handoff from that existing interaction: it governs the computer session, monitor display, desktop, applications, and Secret Game.

When Alex uses the computer, the player sees the computer interface within the monitor's display area. The computer interface should have its own input focus and navigation state. Closing or exiting the computer must return control to the existing house gameplay without changing Alex's underlying movement, camera, or interaction implementation unnecessarily.

## 2.1 Two presentation layers

The monitor presentation should be composed in a controlled order:

1. **Computer screen content:** Windows XP desktop, an application window, or the Secret Game viewport.
2. **Screen treatment:** Subtle curved-screen distortion, film grain, scanlines, and restrained edge shading applied to the visible display content.
3. **Computer frame:** `Computer_Frame.png`, drawn above the display content so that the monitor bezel and casing remain visible.

The screen content must fit the actual transparent/display opening inside `Computer_Frame.png`. Inspect the PNG's dimensions, alpha channel, visible border, and exact screen aperture before deciding the display rectangle. Do not guess the aperture coordinates or stretch the screen until it merely fills the image.

The frame itself must not be distorted by the CRT shader. The effect belongs to the active screen image, not the outer monitor artwork.

## 2.2 Opening and closing the computer

- Use the project's existing interaction convention and input actions.
- Opening the computer must establish computer input focus and prevent house movement inputs from accidentally controlling Alex underneath the interface.
- Closing the computer must release that focus and restore the previous house control state cleanly.
- Prevent duplicate computer windows, duplicate UI instances, stuck input locks, and situations where both the house and computer game respond to the same input.
- Handle scene changes, save/load, and interrupted interactions using the existing project architecture.
- Do not invent a new global computer manager if a scene-local controller or existing UI architecture is sufficient.
- Check the authoritative computer-session availability and chapter state before opening/launching. Reject duplicate or disallowed requests without changing the current input owner.
- Use Section 7.5 for unfinished-chapter interruptions and Section 9.2 for post-completion session gating.

---

# 3. SOURCE ASSET LIBRARIES

The following folders are source/staging libraries supplied for the computer work. They are not automatically the final runtime directories.

## 3.1 Windows XP / Computer UI source folder

Source directory:

```text
C:\horror\Contiunous Of The Game\Computer\Assets\Computer_UI\
```

Known files:

```text
Computer_Frame.png
Wallpaper.png
Reference_1.png
Reference_2.png
Reference_3.png
```

Their intended roles are different:

| File                 | Intended role                                                                                             | Runtime use                                                                                             |
| -------------------- | --------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------- |
| `Computer_Frame.png` | Actual monitor/television frame artwork. The computer screen must be rendered inside its display opening. | Yes. Promote into the active project asset structure after inspecting it.                               |
| `Wallpaper.png`      | The intended Windows XP desktop wallpaper.                                                                | Yes. This is the selected wallpaper and must be used, not replaced by an arbitrary generated wallpaper. |
| `Reference_1.png`    | Visual reference for the Windows XP computer/interface direction.                                         | No. Reference only.                                                                                     |
| `Reference_2.png`    | Visual reference for the Windows XP computer/interface direction.                                         | No. Reference only.                                                                                     |
| `Reference_3.png`    | Visual reference for the Windows XP computer/interface direction.                                         | No. Reference only.                                                                                     |

Inspect all three reference images visually before building the interface. Use them to understand the intended desktop composition, windows, taskbar, icons, colours, and period-appropriate UI details. They are references, not screen backgrounds to display in the finished game.

### Wallpaper requirement

`Wallpaper.png` is the intended desktop background. It should be promoted from the staging folder into the real Godot project's active runtime asset structure. A suitable destination, if it matches the existing project conventions, is:

```text
C:\horror\Assets\UI\Computer\Wallpaper.png
```

Inspect the existing `C:\horror\Assets` structure first. If the project already uses a different consistent UI asset location, follow that structure and record the actual destination. Do not create a duplicate parallel asset directory merely to match this example.

Preserve the source image without destructive cropping, repainting, palette changes, or compression. Configure its display scaling to preserve the intended composition and aspect ratio. If cropping or fitting is necessary, make that a non-destructive display/layout decision rather than modifying the source PNG.

### Computer frame requirement

`Computer_Frame.png` is also intended to be used by the actual game. Promote it into the active project asset structure after verifying the screen aperture and its transparency. A suitable destination, if consistent with the project, is:

```text
C:\horror\Assets\UI\Computer\Computer_Frame.png
```

The frame must visually sit above the desktop/game screen. The screen image must appear behind the frame and remain contained within the monitor opening. Do not flatten the desktop, screen effects, and frame into one image; they need to remain independently controllable.

### Safe asset transfer

- Inspect the source files and record their dimensions, formats, alpha properties, and relevant visual characteristics before integration.
- Promote the two runtime assets (`Wallpaper.png` and `Computer_Frame.png`) into the main project using a controlled copy/move operation consistent with the actual folder conventions.
- Verify the promoted assets import and display correctly before removing or archiving any staging copy.
- Do not delete the only copy of a source asset.
- Keep `Reference_1.png`, `Reference_2.png`, and `Reference_3.png` as reference-only material. Do not put them in the active runtime scene as wallpaper or decoration.
- Update all resource references if an asset path changes. Never leave scenes pointing at the old staging path.
- Record provenance and verify commercial-use/redistribution rights for supplied or derived assets (including wallpaper, interface imagery and tile libraries) before a commercial release. Flag unclear rights separately; do not assume a reference image or supplied file grants permission to redistribute it. Do not replace selected assets without approval.

## 3.2 Secret Game source folder

Source directory:

```text
C:\horror\Contiunous Of The Game\Computer\Assets\Secret_Game\
```

Known files and folders supplied so far:

```text
Wall_Variations.png
Wall_Variations.png.import
Walls.png
Walls.png.import
Water_tiles.png
Water_tiles.png.import
Alchemy\
Anvil\
Bonfire\
Buildings\
Cooking Station\
Environment\
Furnace\
Sawmill\
Workbench\
Dungeon_Tiles.png
Dungeon_Tiles.png.import
Floors_Tiles.png
Floors_Tiles.png.import
Interior_Props_01.png
Interior_Props_01.png.import
Interior_Walls_01.png
Interior_Walls_01.png.import
Props.png
Props.png.import
Roofs.png
Roofs.png.import
Shadows.aseprite
Shadows.png
Shadows.png.import
Wall_Tiles.png
Wall_Tiles.png.import
```

This is an asset library, not a requirement to use every asset. More assets may be added to this source directory later. Codex/Astra must inspect the directory recursively when an implementation task authorizes work, rather than assuming this list is complete.

### Required asset inspection

For every potentially useful image, spritesheet, tilesheet, or subfolder:

- Open and visually inspect the actual artwork.
- Identify what the image contains and which individual elements are usable.
- Determine canvas dimensions, tile/frame dimensions where applicable, transparency, palette, intended perspective, and likely use.
- Determine whether the image is a complete atlas, a collection of independent objects, a tile palette, an animation sheet, or a finished single asset.
- Identify whether only selected regions or individual elements should be extracted and used.
- Check whether assets from different files genuinely match in scale, palette, outline treatment, perspective, and lighting before combining them.
- Record the source filename and the exact selected region/tile/frame when extracting only part of an atlas.
- Prefer coherent, deliberate environment construction over placing random objects merely to use more of the supplied files.

Some sheets may contain a number of unrelated tiles. If one tile, object, wall segment, roof piece, shadow, or prop is useful, extract/use that element alone where technically appropriate. Do not display an entire atlas as a single in-game image if the game needs individual tile elements.

### Specific source-file notes

- `Wall_Variations.png`, `Walls.png`, `Wall_Tiles.png`, and `Interior_Walls_01.png` may contain overlapping categories of wall artwork. Inspect them and select the best-fitting assets; do not automatically use duplicate or conflicting wall sets together.
- `Floors_Tiles.png`, `Dungeon_Tiles.png`, and `Water_tiles.png` should be inspected for their tile size, edge connectivity, transparency, and compatibility before constructing levels.
- `Interior_Props_01.png` and `Props.png` should be treated as prop atlases until individual elements have been identified.
- `Roofs.png` and `Buildings/` may contain pieces that are useful for exterior or residential environments. Verify perspective and scale before combining them.
- `Shadows.aseprite` and `Shadows.png` may represent an editable source and an exported/runtime version. Inspect both and determine their relationship. Do not duplicate the same shadow content in the scene.
- The `Alchemy`, `Anvil`, `Bonfire`, `Buildings`, `Cooking Station`, `Environment`, `Furnace`, `Sawmill`, and `Workbench` folders must be inspected individually. Their names alone do not prove that their contents belong in a particular chapter.

### Godot `.import` sidecars

Files ending in `.import` are Godot import metadata associated with source assets; they are not separate artwork and must not be treated as textures or game objects.

- Do not edit or rename `.import` files casually.
- Do not copy a `.import` sidecar as though it were a PNG.
- When an image is moved into the Godot project, allow the project's Godot version to import it and create/update metadata as required.
- Preserve existing import settings when they are correct; otherwise document the reason for changing them.
- Do not manually manipulate Godot's generated `.godot` cache as part of routine asset placement.

### Runtime promotion of Secret Game assets

Only selected assets needed by the actual levels should be promoted into the main project's runtime asset structure. A suitable destination, if it matches existing conventions, is:

```text
C:\horror\Assets\ComputerGame\
```

If the project already has a suitable computer-game or environment asset directory, extend that rather than creating a duplicate. Keep a clear relationship between each runtime asset and its original source file. Preserve source originals until the promoted resource has been imported and verified.

Do not move the entire source library blindly. Do not leave runtime scenes dependent on a temporary staging directory if the intended production workflow is to keep active assets under `C:\horror\Assets`.

---

# 4. WINDOWS XP DESKTOP — VISUAL AND FUNCTIONAL REQUIREMENTS

The computer should evoke a familiar early-2000s Windows XP desktop. It should not look like a modern flat web dashboard with a Windows wallpaper pasted behind it.

Use the provided reference images as the primary visual guide. The interface should be coherent across the desktop, Start menu, taskbar, app icons, application windows, title bars, buttons, dialog boxes, and window controls.

## 4.1 Desktop composition

The desktop should include, where supported by the reference direction and actual design:

- `Wallpaper.png` as the desktop background.
- A period-appropriate desktop icon layout.
- A Windows XP-inspired taskbar.
- A Start button and functional Start menu.
- A system tray/clock area if it fits the reference layout.
- Consistent desktop icon labels and selection states.
- Application windows with coherent title bars, borders, controls, and content areas.
- Sensible focus and layering when more than one application window is open.

Do not copy the references as a single flattened screenshot. Build the interface from functional UI elements so applications can open, close, and display their own content.

## 4.2 Period-appropriate visual language

Aim for a recognizably early-2000s Windows XP look:

- Familiar blue/green XP-era visual language where consistent with the provided references.
- Desktop icons and application shortcuts with period-appropriate proportions.
- Window title bars, buttons, borders, and taskbar styling that belong to the same visual system.
- Clear readable text and sensible spacing.
- No modern mobile-style rounded cards, oversized contemporary typography, or unrelated minimalist dashboard styling.
- Avoid turning the desktop into a parody. It should initially feel like an ordinary computer Alex might actually use.

The exact desktop composition and theme details must be based on the supplied reference images and the visual assets, not guesses made from the phrase "Windows XP" alone.

## 4.3 The desktop must be usable

The desktop is not just a background image. Its main interactions must work:

- Desktop icons can be selected and opened through the intended mouse/keyboard interactions.
- Application windows open in the correct screen area.
- Window close controls work.
- Focus and z-order behave predictably.
- The taskbar and Start menu controls work if implemented.
- Closing the computer exits cleanly back to the house.
- The player cannot accidentally control Alex while typing or clicking inside the computer.
- Keyboard input goes to the focused computer application and not to the house or the Secret Game underneath it.

Do not add complex desktop behaviours that have no purpose. Prioritize a convincing, reliable desktop over unnecessary operating-system simulation.

---

# 5. CRT / OLD TELEVISION SCREEN PRESENTATION

The computer's screen should not appear perfectly flat, crystal-clear, and modern. It should have a subtle early-2000s CRT/television character that makes the display feel like it is being viewed through an actual monitor.

The desired treatment is cinematic and restrained: the player should notice the screen quality, but it must remain comfortable to look at and easy to use.

## 5.1 Required visual characteristics

Use a combination of the following, tuned carefully:

- **Subtle screen curvature/barrel distortion:** The centre should remain readable while the far left, right, top, and bottom edges bend or stretch slightly in a convex CRT-like way. The effect should be visible on close inspection, not an exaggerated fisheye lens.
- **Fine film grain/noise:** A restrained, natural-looking grain over the active display. It should not resemble large random television static.
- **Subtle scanlines:** Fine horizontal line structure, low in contrast and intensity.
- **Gentle edge shading/vignette:** Slight darkening toward the display edges if it supports the monitor look.
- **Controlled brightness/contrast:** Keep the desktop and game readable. Avoid crushed blacks, blown highlights, or muddy colours.
- **Optional extremely restrained colour separation/glow:** Only if it improves the monitor look and does not soften important pixel-art edges or text.

Do not add constant heavy static, severe flicker, strong chromatic aberration, strong blur, aggressive warping, or a distracting animated overlay. The screen should not look damaged unless a specific approved story event requires it.

## 5.2 Effect scope and layering

- Apply the CRT treatment to the visible screen content: wallpaper, desktop icons, windows, and Secret Game output.
- Do not apply the effect to the outer `Computer_Frame.png` artwork.
- Do not distort the bezel or casing.
- Keep the active screen output clipped to the monitor's display aperture.
- Make the screen effect reusable so the desktop and Secret Game share the same monitor presentation.
- Keep effect parameters centralized and understandable. Do not duplicate separate, inconsistent CRT shaders for every application.
- Do not introduce a global post-processing effect that changes the rest of Alex's house.

## 5.3 Input accuracy

Visual distortion must not make clicking unreliable. The implementation must account for the mapping between the visible distorted screen and the underlying UI coordinates, or otherwise choose a presentation method that leaves interaction coordinates accurate.

Test icon clicks, window controls, text input, and Secret Game controls near the screen edges as well as in the centre. The player must not need to click a visibly displaced location to activate an item.

## 5.4 Performance and readability

- Prefer a lightweight CanvasItem/screen shader or another approach compatible with the existing rendering architecture.
- Avoid expensive multi-pass effects when a single restrained pass is sufficient.
- Ensure grain/scanline movement does not cause visual noise that hides text.
- Keep pixel-art content sharp enough to read; do not use smoothing that undermines the source artwork.
- Test the actual frame, screen size, project stretch mode, and target resolution before choosing shader values.
- The effect must not reduce performance or introduce visual artifacts during desktop use or Secret Game gameplay.

---

# 6. WINDOWS XP APPLICATIONS AND DESKTOP CONTENT

The desktop should contain a small, useful collection of ordinary computer applications. Their purpose is to make the computer feel lived-in and give the player more to interact with, without turning the computer into a collection of unrelated minigames.

The following are appropriate initial candidates. Inspect the current project before creating any of them; reuse existing work and do not create duplicates.

| Application                  | Intended role                                                                                   | Minimum expected behaviour                                                                                                                   |
| ---------------------------- | ----------------------------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------- |
| **My Computer**              | A familiar XP-style entry point to the computer's local contents.                               | Opens a coherent file/folder window. Only show files and folders that actually exist in the authored in-game computer data.                  |
| **Calculator**               | A basic utility application.                                                                    | Performs ordinary arithmetic reliably and displays input/results correctly.                                                                  |
| **Notepad**                  | A simple text editor.                                                                           | Allows the player to type, view, and edit text. Persistence should follow the existing save/data design; do not invent story notes.          |
| **Paint**                    | A lightweight drawing utility, if it can be implemented without distracting from the main game. | Provides a simple canvas and a few basic drawing/clear actions; do not build a full art program.                                             |
| **Recycle Bin**              | A recognizable XP desktop element.                                                              | Opens a plausible window. Do not invent deleted story files or destructive file operations.                                                  |
| **Control Panel / Settings** | A small system-settings window if useful.                                                       | Only expose settings that actually work and are safe to change. Do not duplicate the game's existing SettingsPanel or settings architecture. |
| **The VEIL**                 | The custom Secret Game application.                                                             | Launches the current day's playable chapter as defined in Section 7.                                                                         |

Additional standard XP-style utilities may be considered only when they add meaningful atmosphere or gameplay and can be implemented safely. Do not add filler icons that open empty windows. Avoid implementing a full internet browser or real external internet access. Any in-world network, records, or story-search application must use authored local content and must not browse the real internet.

## 6.1 Application implementation standards

- Each application should have a clear name, icon, purpose, and stable launch identifier.
- Shared window behaviour should be reused instead of copied into every app.
- Each app must have a clear close/exit path.
- Closing an app must not close the entire computer or change the main-game day.
- Input focus must be handled correctly.
- A utility should be genuinely functional at the scope promised; a clickable icon that opens a blank panel is not enough.
- Avoid overengineering. Implement a small, polished set before adding more.
- Do not create invented personal documents, emails, photographs, records, passwords, or narrative clues without approval.

## 6.2 Do not let generic applications distract from the story

The ordinary utilities establish familiarity and make the computer feel authentic. The Secret Game remains the central story-related application. Do not allow unrelated minigames or elaborate software simulations to consume the development scope needed for the five playable chapters.

---

# 7. THE VEIL — THE SECRET GAME APPLICATION

The desktop must contain a custom application named exactly:

**The VEIL**

The icon should be a **capital `V` on a dark background**. It should be visually distinctive, restrained, and consistent with the game's psychological-horror identity. Do not use a random generic game icon or a bright cheerful design.

The icon must be an actual usable asset with a semantic filename, an exact runtime path, and a documented replacement entry. A suitable logical ID is `secret_game_desktop_icon`.

## 7.1 Launch behaviour

- Clicking/double-clicking the `The VEIL` desktop icon using the chosen interaction convention launches the Secret Game.
- The Secret Game appears inside the computer monitor's active display area and inherits the same subtle CRT screen treatment.
- The computer frame remains visible around the display.
- The Secret Game uses its own gameplay scene/state, camera, character control, level logic, and environment. It must not take over or modify Alex's house controller.
- Input is routed exclusively to the active Secret Game while it is running.
- Returning from the Secret Game restores the desktop state cleanly.
- The game must not launch multiple copies of the same chapter if the icon is clicked repeatedly.

## 7.2 One chapter per day

The Secret Game has five levels, one assigned to each main-game day:

| Main-game day | Secret Game chapter | Chapter title            | High-level purpose                                                                                                          |
| ------------- | ------------------- | ------------------------ | --------------------------------------------------------------------------------------------------------------------------- |
| Day 1         | Chapter 1           | **Somewhere Else**       | Introduce the second reality and its basic exploration. No major monster encounter yet.                                     |
| Day 2         | Chapter 2           | **The Interior**         | Explore an enclosed environment and introduce environmental obstacles/puzzles.                                              |
| Day 3         | Chapter 3           | **The Streets**          | Explore streets/buildings and introduce the monster at a distance. It initially observes rather than immediately attacking. |
| Day 4         | Chapter 4           | **The Residential Area** | Reach a more familiar residential environment; the monster begins pursuing the player.                                      |
| Day 5         | Chapter 5           | **Home**                 | Reach the house that resembles Alex's home and approach the final encounter.                                                |

Only the chapter assigned to the current day should be available. Do not let the player skip directly to later chapters, replay a completed chapter to bypass progression, or launch several chapters in one day.

Track these as separate progression facts using the existing save architecture:

- Whether the Secret Game was entered on the current day.
- Whether the current day's chapter was completed.
- Which chapter/day is currently available.

Do not treat opening the Windows XP desktop as equivalent to entering the Secret Game. The required daily entry is launching `The VEIL` itself.

## 7.3 Completing a level

When the player reaches the actual completion condition for the current chapter:

1. Complete the level through its authored in-game exit/ending condition.
2. Stop the chapter's active gameplay and prevent further character movement.
3. Mark that day's chapter as completed exactly once.
4. Exit the Secret Game and return to the Windows XP desktop presentation.
5. Keep the completed chapter from launching again during the same day.
6. Return control to the main-house flow only through the existing computer exit/visitor progression rules.

Do not mark a level complete merely because the player entered the scene, opened a menu, reached an arbitrary screen edge, or triggered a generic UI button. The level must have a defined completion condition. If a chapter's exact objective has not yet been designed, create a clearly isolated completion hook and record it as pending rather than inventing a story objective.

## 7.4 Main-game/Secret Game separation

The Secret Game is a game displayed by Alex's computer. Keep the technical boundaries clear:

- It has its own player character and controller.
- It has its own level scenes and progression.
- It has its own camera and environment interactions.
- Its pause/exit/completion states do not corrupt the main game's day/night clock.
- It must not change Alex's actual position or animation state.
- It must not create a second copy of global systems such as GameState, AudioManager, or SettingsManager.
- Save the chapter/day state using the existing save system; do not create a conflicting parallel save file or duplicate progression manager.

The exact Secret Game character/controller implementation must be inspected and built within the existing project conventions. Do not assume that Alex's sprite or controller should be reused as the playable character inside the computer game.

## 7.5 Unfinished chapter exit and restoration

Daily entry and completion are mandatory persistent progression facts, but the precise player-facing exit/re-entry policy of an unfinished chapter remains unapproved (Section 18).

- Record entry only when the current day's Secret Game chapter has successfully entered its playable state; opening the desktop or a failed launch does not count.
- Preserve the current day/chapter identity and entered/completed facts on exit, pause, interruption, save/load or scene teardown. An unfinished chapter remains incomplete and eligible only according to the approved launch/exit policy.
- Do not choose between restarting the chapter, resuming from a checkpoint or restoring the exact in-level state without an existing approved contract or explicit user direction.
- If the existing project already has an approved compatible mechanism, reuse and document it. Otherwise provide a minimal isolated lifecycle/restore hook, preserve the authoritative progression facts, and report the unresolved exit/re-entry behaviour. Do not mark the chapter or this feature fully complete solely because the hook exists.
- Interrupted or rejected launches must not duplicate instances, consume a chapter, lose input focus or advance the day. The normal exit path after successful completion remains mandatory and is not subject to this unresolved decision.

---

# 8. SECRET GAME ART AND ENVIRONMENT CONSTRUCTION

Use the supplied `Secret_Game` library as the source of candidate environment, tile, building, wall, floor, water, shadow, and prop assets.

The goal is a coherent playable pixel-art environment, not a demonstration that every supplied asset was used.

## 8.1 Visual selection rules

For each chapter:

- Select assets that support the chapter's intended environment and mood.
- Compare tile size, pixel density, palette, outline style, perspective, lighting, and object scale before combining assets.
- Reuse only appropriate elements from a sheet. Crop/extract individual elements when necessary and document the source region.
- Do not place unrelated crafting stations, buildings, props, or tiles simply because they exist in the library.
- Avoid visibly repeated patterns where they would make the environment look artificial; use variations only when they genuinely match.
- Keep collision shapes and gameplay geometry separate from decorative artwork.
- Ensure that walls, floors, doors, props, shadows, and obstacles align correctly at runtime.
- Do not distort pixel art by arbitrary non-integer scaling or smoothing.
- Preserve transparency and intended layering.
- Do not flatten a tile atlas into a background if the environment needs independently usable tiles.

## 8.2 Chapter environment direction

The following describes the established narrative direction, not a fully finalized map layout:

### Chapter 1 — Somewhere Else

An unfamiliar environment that teaches movement and exploration. The player needs a clear route forward, readable obstacles, and an atmosphere of uncertainty. There is no major active monster encounter at this stage. Do not add a full combat system.

### Chapter 2 — The Interior

An enclosed environment with rooms, corridors, objects, and an environmental obstacle or puzzle. A subtle visual marking may resemble something encountered in Alex's house, but the connection must not be explicitly explained.

### Chapter 3 — The Streets

An outdoor street/building environment. The monster is first seen at a distance and observes the player. Do not turn this first sighting into an immediate full chase unless the approved chapter progression specifically reaches that event.

### Chapter 4 — The Residential Area

A residential environment that begins to feel familiar. The monster actively pursues the player. The level must support readable escape routes and fair, testable chase behaviour.

### Chapter 5 — Home

The final environment progressively resembles Alex's actual house. Use recognizable architecture and visual details, but allow the player to identify the connection through exploration. The player must personally control movement toward the entrance and choose to approach/enter the house. Do not replace this with an automatic explanatory cutscene.

Do not invent specific maps, puzzles, props, or story clues beyond what is needed to implement an approved level. Record unresolved environment details rather than treating assumptions as established canon.

## 8.3 Replacement-ready environment assets

Any promoted or newly created temporary visual asset must have:

- A semantic filename.
- A stable logical asset ID.
- An exact active project path.
- Its source path, if derived from the supplied staging library.
- Dimensions and tile/frame specifications.
- Filtering/import settings.
- Scene and node references.
- A description of its role.
- A replacement procedure.

Keep environment art independent from movement, collision, objective, camera, and level progression logic. The user must be able to replace a wall tile, floor set, prop, building, or shadow without rebuilding the level controller.

Update the project's central visual asset index if one exists. If the project does not have one and the implementation scope authorizes documentation, use or create the established `PLACEHOLDER_INDEX.md` rather than inventing an unconnected second index.

---

# 9. NIGHTTIME VISITOR INTERACTION WHILE USING THE COMPUTER

The computer can be used at night. A visitor knocking on Alex's front door must not automatically make the computer unavailable or force the player out of the current computer screen.

This is an intentional gameplay rule.

## 9.1 A knock can happen while the computer is open

- Nighttime visitor events may occur while Alex is using the Windows XP desktop or playing `The VEIL`.
- The knock event must be registered and remain pending until the player handles it.
- Do not force an automatic full-screen door cutscene or immediately seize control from the computer player.
- Do not silently discard the knock because the computer is open.
- Do not allow a second visitor event to overwrite an unresolved first knock. Queue/schedule events using the existing visitor system's rules.
- The player may continue interacting with the computer during the knock, then choose to close/leave it and handle the visitor through the normal house interaction.
- The visitor decision remains an actual admission/refusal decision. Do not auto-accept or auto-decline.

The intended feeling is that Alex is using the computer while someone is physically knocking at his door. The player can hear/notice the event and decide when to respond.

## 9.2 After the Secret Game level is completed

When a chapter is completed, the Secret Game exits to the Windows XP desktop. The chapter is marked complete and cannot be relaunched that day.

The computer/visitor flow must then respect the pending knock:

- If a visitor is currently knocking and awaiting a decision, the player must accept or decline that visitor before the computer becomes available for another session.
- After the visitor decision is resolved, the Windows XP interface may be used again if the existing night progression allows it, but the completed `The VEIL` chapter remains locked for the rest of that day.
- If there is no active visitor knock to resolve and no visitor interaction is pending, the player should proceed through the existing night flow toward sleep. Do not invent extra computer loops or allow the completed chapter to be replayed as a substitute for sleeping.
- Sleeping/day advancement must still pass the daily progression checks in Section 10.

Keep two different concepts separate in code/state: **the computer session's availability** and **whether today's Secret Game chapter has already been completed**. Resolving a visitor may restore desktop access; it must not reset the chapter-completed flag.

If the existing project has a different but equivalent door/visitor state model, adapt this rule to that architecture without creating a parallel visitor manager.

## 9.3 Session availability contract and event ownership

A pending knock alone must not forcibly close an already active desktop or Secret Game session. A completed chapter returns to the existing desktop session exactly once, even if a knock is pending. The post-completion restriction applies to opening a **new** computer session after leaving that desktop, not to forcibly ejecting the player from the current one.

| Current condition | Required behaviour |
|---|---|
| Chapter not completed; knock occurs during an active session | Keep the session active and record the knock in the existing visitor system. |
| Chapter completed while a knock is pending | Return to the desktop; keep the knock pending and block a new computer session after exit until the pending decision is resolved. |
| Pending decision resolved | Reevaluate availability using the existing night-flow policy and any other outstanding decision; do not clear the chapter-completed flag. |
| Chapter completed and no decision pending | Continue the existing night flow toward sleep; do not add new computer loops or automatically put Alex to sleep. |
| Attempt to launch a completed chapter | Reject it for the remainder of that main-game day, regardless of desktop availability. |

Use the actual visitor state/events, not audio playback, a timer local to the computer, or a UI flag as evidence of a pending knock. Observe authoritative state after load and on opening/closing the computer. Do not create a parallel visitor queue. The Characters README owns encounter identity, scheduling, occupancy and admission history. If those interfaces are missing, report the dependency and test only the independent computer behaviour or explicit test fixtures until the real integration exists.

---

# 10. REQUIRED DAILY PROGRESSION AND DEFERRED FAILURE ENDPOINTS

The current production scope is one primary five-day gameplay line. The player is expected to enter and complete the assigned Secret Game chapter on each day as part of that route.

Do not build alternate narrative routes or fully authored game-over endings in this task. Two progression failures have been identified, but their final events/cutscenes are deliberately deferred to a later prompt.

## 10.1 Daily Secret Game requirement

The player must enter `The VEIL` during every one of the five days:

- Day 1: Chapter 1.
- Day 2: Chapter 2.
- Day 3: Chapter 3.
- Day 4: Chapter 4.
- Day 5: Chapter 5.

Opening the computer desktop alone does **not** satisfy this requirement. The player must launch the Secret Game application.

Track at least:

- `secret_game_entered_today` (or an equivalent project-convention name).
- `secret_game_level_completed_today` (or an equivalent project-convention name).
- The day/chapter associated with the entry and completion.

Reset the daily flags only at the correct day transition, after verifying the previous day's requirement. Persist them through the existing save system so loading cannot accidentally bypass a daily chapter or mark one complete twice.

### If the player never enters The VEIL during a day

If the player attempts to end that day/sleep/advance without ever entering `The VEIL`, trigger a **deferred failure endpoint**. This endpoint is only a placeholder integration point for a later task.

For this task:

- Do not create an elaborate alternate cutscene.
- Do not create a separate multi-ending system.
- Do not invent dialogue, a monster attack, a jumpscare, or new story explanations.
- Do not generate sound effects or fake audio to support it.
- Do not implement the future alternate events the user intends to design in a later prompt.
- Keep the failure route isolated behind a clearly named method/state/scene hook, with the reason recorded (for example, `DAILY_SECRET_GAME_NOT_ENTERED`).
- Use a minimal, neutral in-game placeholder terminal state if the existing architecture requires a visible endpoint. Keep it replaceable.
- Do not call `get_tree().quit()` merely to simulate this outcome during development. Do not forcibly close the Godot editor or terminate the operating-system process. The game should enter its own controlled end/failure state.

### If the player entered but did not complete the level

Entering and completing are separate facts. Do not mark a chapter complete just because it was launched.

The intended primary route requires that the day's chapter be completed before advancing to the next day. Do not silently advance to the next day's chapter while the current one is incomplete. Preserve the current day/chapter and its authoritative progression facts through the existing save architecture. Restore playable chapter state only according to an approved exit/re-entry policy (Section 7.5); restart versus checkpoint versus exact-state restoration is not decided here. Do not invent a new alternate ending for an incomplete level; keep this as controlled progression, not a second story route.

## 10.2 Human-presence requirement at the start of Day 3

The first day is a grace period. It is acceptable for Alex to have no Human visitor admitted during Day 1.

However, if Alex reaches the morning of **Day 3** without having admitted a single visitor classified as `Human` into his home during the first two days—meaning the home has had no admitted Humans and any admitted visitors are only `Imposter` characters—the game must reach a deferred failure endpoint.

The check must occur at the Day 3 wake/day-start transition, after the first two days' visitor decisions have been recorded and before normal Day 3 control is given to the player.

Implementation requirements:

- Use the visitor's actual registered classification (`Human` or `Imposter`), not the player's suspicion, dialogue choice, or visual appearance.
- Count a Human only if the visitor was actually admitted into the house. A visitor who was refused does not count as having been in the home.
- Persist enough admission history to evaluate Days 1 and 2 even if temporary visitor scene instances have been freed.
- Do not trigger this failure at the end of Day 1.
- Do not trigger it merely because Day 1 had no Human visitor.
- At the Day 3 check, if no Human has been admitted during Days 1–2 and the accepted/admitted visitor history is empty or Imposter-only, invoke the deferred failure endpoint.
- Do not add a jumpscare, attack animation, special sound effect, or fully written alternate cutscene. Those are intentionally deferred because the required assets and events are not ready.
- Record the reason separately (for example, `NO_HUMAN_ADMITTED_BY_DAY_3`) so a future prompt can develop the appropriate event without rewriting the progression check.

This is a progression safeguard, not permission to invent the deeper lore explaining why the condition matters.

## 10.3 Shared placeholder endpoint, separate reasons

The two failure conditions may temporarily route to one minimal placeholder terminal scene/state, but their reason identifiers and trigger conditions must remain separate:

- `DAILY_SECRET_GAME_NOT_ENTERED`
- `NO_HUMAN_ADMITTED_BY_DAY_3`

This lets a later authorized task add different events, cutscenes, or endings for each circumstance without reconstructing the condition checks.

Do not design or implement multiple full endings now. The only requirement is that both conditions are reliably detected and reach a controlled, replaceable endpoint without jumpscares or missing-audio errors.

## 10.4 Shared sleep-resolution and day-transition ordering

The Characters README independently requires Alex to die if he actually goes to sleep while an admitted Imposter remains inside the house. The daily Secret Game checks concern an attempt to end the day; the Imposter consequence concerns actual sleep; the Human-admission check concerns the start of Day 3. They are not interchangeable failure events.

The following is the **recommended integration ordering introduced by this documentation revision** to resolve the previously unspecified simultaneous-condition precedence. It does not add a story branch. Use it for implementation unless an explicit user-approved rule supersedes it; document any such change in both specifications.

The existing authoritative sleep/day-transition owner must coordinate the following sequence:

1. Check ordinary sleep eligibility using the established bed/night/modal/visitor rules. Do not invent a new rule for pending knocks, automatically decide a visitor encounter or discard a pending event. If the existing rules are unresolved, report that dependency.
2. For an eligible request to end a day, evaluate the current day's Secret Game entry and completion facts before committing sleep. If never entered, invoke `DAILY_SECRET_GAME_NOT_ENTERED` once. If entered but incomplete, reject advancement and preserve the chapter facts; do not invoke a terminal failure merely for incompletion.
3. If the daily chapter requirement passes and actual sleep is committed, evaluate the visitor subsystem's authoritative current occupancy. At least one admitted Imposter still inside causes the existing simple death/game-over outcome. Do not advance the day. An Imposter who left or was refused does not count.
4. If sleep is survived and the transition is Day 2 → Day 3, evaluate the authoritative Days 1–2 Human admission history before normal Day 3 control is granted. If no Human was actually admitted, invoke `NO_HUMAN_ADMITTED_BY_DAY_3` once. A Human who was admitted and later left still counts. No historical Human check occurs at the Day 1 → Day 2 transition.
5. Commit normal day advancement and reset daily flags only through the established progression lifecycle after applicable checks pass. On Day 5, preserve the approved final-story endpoint and do not create Day 6 or additional chapters.

| Eligible end-of-day request | Current Imposter inside | Expected resolution |
|---|---|---|
| Chapter never entered | Either | `DAILY_SECRET_GAME_NOT_ENTERED`; no actual sleep or advancement |
| Chapter entered, incomplete | Either | Advancement blocked; no actual sleep or new ending |
| Chapter completed | Yes | Existing Imposter sleep death; no day advancement |
| Chapter completed | No | Normal transition, subject to the Day 3 historical check and established final-day flow |

Day 3 historical check applies only if the player survives and reaches that transition. The Day 1 grace period does not exempt Alex from the Secret Game requirement or Imposter sleep death. Preserve a separate reason for each deferred Computer failure; do not collapse the Imposter consequence into either of those reasons.

### Shared state and consistency

- Use a single existing sleep/day-transition owner, one guarded transition and one committed outcome. Do not create a second sleep handler or global progression manager.
- Obtain visitor facts from the existing visitor state/registry, not the computer UI or visitor node existence. Current inside-house state and historical admission are distinct.
- Persist day/chapter identity, entry/completion, visitor decisions/history/occupancy, and committed progression outcomes through the existing consistent save lifecycle as applicable. Validate restored data before enabling progression. Prevent duplicate callbacks, repeated sleep interactions, or reloads from firing the same terminal outcome twice.
- Do not invent historical admissions or infer zero admissions from missing legacy-save fields. Use the approved migration/recovery policy; if history cannot be reconstructed, report the limitation and do not silently treat unknown history as a confirmed failure.
- Preserve the last known valid state on failed save/transition according to the existing recovery policy. Do not grant normal Day 3 control before the Day 3 check passes.
- If an actual visitor or sleep integration is not yet available, document the missing dependency and test the independent predicates using explicit fixtures. Do not create a production substitute visitor system or claim complete integrated verification.

---

# 11. MAIN STORY BOUNDARIES — WHAT THIS COMPUTER TASK MUST NOT EXPAND

The computer supports the established five-day story, but this README does not authorize Codex/Astra to finish every unresolved narrative system.

For the current computer implementation scope:

- Build the single five-chapter Secret Game progression.
- Support the main route through the five days.
- Preserve the established gradual resemblance between the computer-game house and Alex's actual house.
- Preserve the final Brumby recognition as an established story beat, but do not invent additional explanation around it.
- Do not add the hidden `Alex Brumby` secret-name branch or the extended reunion ending unless a later task explicitly authorizes it.
- Do not add the censored-corpse reveal.
- Do not reconcile the old six-ending/Seventh Day ideas in this task.
- Do not create additional routes based on whether the player used a particular generic desktop application.
- Do not invent a creator/origin for the computer game.
- Do not decide the definitive metaphysics of the death world, Humans, or Imposters.
- Do not invent new visitor identities, family history, dialogue, or death records just to populate a computer application.

Keep story-specific content in a format that can be expanded later. Clearly distinguish approved content from placeholders and unresolved design questions.

---

# 12. TECHNICAL ARCHITECTURE AND INPUT REQUIREMENTS

Before implementation, inspect the actual project files and verify what already exists. This README describes intended behaviour; it does not prove that a computer scene, application framework, player controller, save field, or game-state variable already exists.

Inspect, where relevant:

- The completed Home scene's verified physical computer interaction anchor and its current scene/node path (consume it; do not recreate the house-side anchor).
- Existing computer session/open-close scene and scripts, if already present.
- Existing computer UI scenes and scripts.
- Existing screen/frame image resources.
- Existing UI navigation, input focus, and pause logic.
- Existing player interaction and house input handling.
- Existing day/night clock and day transition logic.
- Existing visitor scheduling and admission/refusal logic.
- Existing save/load implementation and current schema.
- Existing Secret Game scenes, if any.
- Existing asset import/filter settings.
- Existing autoloads and shared managers.

## 12.1 Keep the systems separated by responsibility

The implementation should have clear boundaries between:

- In-world computer interaction/open/close.
- Windows XP desktop presentation.
- Shared application-window behaviour.
- Individual desktop applications.
- CRT/screen rendering treatment.
- Secret Game launch/exit and chapter progression.
- Secret Game player/controller and individual levels.
- Day progression and visitor gating.

These boundaries do not necessarily require separate global managers. Prefer ordinary scenes/resources/scripts or existing architecture where sufficient.

## 12.2 Input and focus safeguards

- Only the active layer receives input.
- When the computer is open, house movement and interaction input must not leak through.
- When an application text field is focused, typing must not trigger house or Secret Game actions.
- When the Secret Game is active, its movement/interact controls must not also activate desktop icons or windows.
- When returning to the desktop, clear stale movement/interaction inputs so a held key does not move the game character unexpectedly.
- When closing the computer, restore Alex's normal controls exactly once.
- Handle the player pausing, closing, changing focus, or loading a save without leaving the game stuck in a non-interactive state.
- Use the existing modal input owner. While the computer owns focus, E and other house/inventory actions must not leak through; text entry and Secret Game controls belong only to their active layer. Do not add competing global input handlers.
- The Inventory README owns E precedence: when inventory is already open and owns input, E closes it rather than activating a world interaction; in ordinary house gameplay with inventory closed, an eligible higher-priority contextual interaction may consume E, otherwise it toggles inventory. Incompatible modal states follow existing routing. Do not change the InputMap or inventory implementation as collateral Computer work.
- Keep input focus distinct from simulation pause. A computer session must not suppress otherwise eligible nighttime knock events; do not alter global pause semantics or create a second world clock. Reuse the existing clock and scheduling architecture, and report any verified blocking dependency.

## 12.3 Home Environment integration boundary

- The Environment phase owns the physical computer's location in the room, physical artwork/furniture, house collision, approach/interact area, and the marker/anchor used to open it.
- The Computer phase owns the computer UI/session that appears after the existing interaction is activated: monitor screen composition, desktop, application windows, CRT display effect, Secret Game, and computer-specific input routing.
- Use the final node path recorded by the completed Environment phase. Do not hardcode or assume the former `PlaceHolders/Computer_Area` path.
- Do not alter room art, furniture placement, room bounds, stairs, transitions, lighting, or other Home environment details as part of Computer implementation.
- If the existing physical computer interaction anchor cannot be found or does not work, report the exact failure and stop rather than silently creating a second anchor.
- A narrowly scoped connection from the existing house interaction to the Computer session is permitted when required by the authorized Computer task. Keep the integration point stable and document its actual path.

## 12.4 Resource and scene safeguards

- Prefer stable resource references under the main project asset tree.
- Do not leave production scenes dependent on `C:\horror\Contiunous Of The Game\...` staging paths once assets have been promoted.
- Do not duplicate assets in multiple active runtime folders without a specific reason.
- Do not rename existing scenes/resources without a verified need.
- Do not overwrite existing scripts or scenes blindly. Inspect and make the smallest safe changes.
- Keep screen frame, wallpaper, desktop controls, window content, and Secret Game render output independently replaceable.
- Keep Secret Game environment visuals separate from its collision and objective logic.
- Preserve save-data compatibility. If a save schema change is actually necessary, explain it, use the project's migration/convention, and verify old saves remain readable.

---

# 13. PLACEHOLDER AND ASSET REPLACEMENT WORKFLOW

The computer should be functional and visually convincing before every final asset is complete. A placeholder must perform its intended role; it should not default to an empty rectangle, a blank screen, or random art.

**Selected-asset exception:** `Wallpaper.png` and `Computer_Frame.png` are user-selected intended runtime assets, not generic placeholders. This specific requirement overrides any broader master-brief or asset-index rule allowing temporary computer wallpaper/frame artwork. Do not replace, regenerate or destructively edit either asset. If either is missing or unusable, report the exact technical issue and request explicit approval before using an alternative. Independent work may continue without claiming that the selected-asset integration is complete. Record their actual status in the existing asset registry; do not mark an asset temporary merely because it is replaceable.

## 13.1 Semantic names and stable IDs

Use descriptive filenames and stable logical IDs. Examples:

| Asset                    | Suggested logical ID                   | Suggested runtime filename                    |
| ------------------------ | -------------------------------------- | --------------------------------------------- |
| Monitor frame            | `computer_frame`                       | `Computer_Frame.png`                          |
| Desktop wallpaper        | `computer_wallpaper`                   | `Wallpaper.png`                               |
| Secret Game desktop icon | `secret_game_desktop_icon`             | `The_VEIL_Icon.png`                           |
| Shared CRT treatment     | `computer_crt_screen_effect`           | Godot shader/resource with a descriptive name |
| Chapter 1 environment    | `computer_game_chapter_01_environment` | Name based on actual selected assets          |
| Chapter 2 environment    | `computer_game_chapter_02_environment` | Name based on actual selected assets          |
| Chapter 3 environment    | `computer_game_chapter_03_environment` | Name based on actual selected assets          |
| Chapter 4 environment    | `computer_game_chapter_04_environment` | Name based on actual selected assets          |
| Chapter 5 environment    | `computer_game_chapter_05_environment` | Name based on actual selected assets          |

These are naming examples. Follow existing project conventions where they are already consistent.

## 13.2 Documentation record

For every promoted or created computer/Secret Game visual asset, record:

- Logical ID.
- Current filename.
- Exact active path.
- Original source path.
- Purpose.
- Scene path.
- Exact node path.
- Dimensions and aspect ratio.
- Frame/tile layout, if applicable.
- Filtering and import settings.
- Display size, scale, and position where relevant.
- Shader/material dependency, if any.
- Related application, level, or gameplay event.
- Dependencies.
- Temporary/final status.
- Replacement procedure.

Use the existing `PLACEHOLDER_INDEX.md` if it exists. Update it when authorized. Do not create a second competing visual asset registry solely for the computer.

## 13.3 Preserve source files and avoid destructive processing

- Keep original reference and source artwork intact.
- Do not overwrite the source atlas after extracting a tile.
- Store extracted runtime elements in a clearly named active asset location and record their source coordinates/file.
- Archive replaced temporary assets only when it is useful and consistent with the project workflow.
- Do not add duplicate active copies that cause ambiguity about which file is used at runtime.
- Do not alter the provided `Wallpaper.png` or `Computer_Frame.png` destructively.

---

# 14. AUDIO AND SOUND BEHAVIOUR

Computer audio must follow the project's overall audio production rules.

**Use the existing AudioManager. Do not create a second AudioManager or bypass the current audio architecture.** Inspect its existing players, methods, buses, and routing before connecting any computer sound.

The user will supply actual audio files later. Until then:

- Do not generate fake, silent, empty, corrupted, or unrelated audio files.
- Do not assign arbitrary audio just to make an interaction appear complete.
- Leave unprovided sound streams unassigned.
- Ensure an unassigned stream is safely ignored and produces no runtime error or repeated warning spam.
- Document expected future sound media in the existing `AUDIO_ASSET_INDEX.md`, if that registry exists or its creation is authorized.

Possible future computer-related sound slots, only where useful and not already provided by the existing AudioManager:

| Suggested logical sound                              | Intended sound                             | Trigger/behaviour                                                          |
| ---------------------------------------------------- | ------------------------------------------ | -------------------------------------------------------------------------- |
| `computer_power_on`                                  | Subtle CRT monitor/computer startup sound. | Only if the computer visibly powers on/off in the actual design.           |
| `computer_power_off`                                 | Appropriate shutdown sound.                | Only if the computer powers down.                                          |
| `computer_ui_click`                                  | Restrained mouse/button click.             | UI interactions where sound is useful; avoid a click on every minor hover. |
| `computer_typing`                                    | Quiet keyboard typing.                     | Actual text-entry interactions only.                                       |
| `computer_hum`                                       | Very quiet computer/monitor hum.           | While the computer is on, if used by the final mix.                        |
| `computer_clock_glitch`                              | Subtle brief electrical/digital artefact.  | Only during an approved rare clock anomaly; optional.                      |
| `computer_game_ambience_chapter_01` ... `chapter_05` | Chapter-specific ambience.                 | Only the currently active chapter's ambience should play.                  |
| `computer_game_interact`                             | Restrained interaction feedback.           | Secret Game object interaction, if useful.                                 |

These are possible slots, not a demand to create one player per sound. Reuse the existing manager's playback methods/player pool where appropriate. Do not create permanent per-NPC players for shared sound types. Do not add an unapproved scare sting or jumpscare sound.

If an audio slot is added, record the actual node path/slot identifier, purpose, trigger, expected sound, current bus, playback behaviour, overlap requirements, future filename, and `MEDIA_MISSING`/`ASSIGNED` status. Never invent an AudioManager node path in documentation before it exists.

---

# 15. TESTING AND QUALITY CONTROL

The user expects careful, low-regression work. The implementation must be tested in the actual Godot project, not considered complete merely because scripts were written or a scene file was created.

No AI can honestly guarantee that a non-trivial integration contains zero bugs. The requirement is to reduce avoidable defects through inspection, small scoped changes, repeatable checks, and truthful reporting.

## 15.1 Before changes

- Verify the actual project path and Godot version.
- Verify that the Environment phase has a completed, tested handoff checkpoint and that the physical computer interaction anchor exists at its documented current path. If this prerequisite is not met, do not begin Computer implementation.
- Inspect the existing computer and relevant related systems.
- Check whether the supplied assets exist and can be opened.
- Inspect the image dimensions, alpha channels, tilesheets, and references.
- Identify existing asset/index/documentation conventions.
- Confirm which files are currently in use before moving or replacing anything.
- Record the baseline behaviour that must remain unchanged.

## 15.2 Asset/import checks

- All promoted images import without errors.
- The wallpaper is the correct supplied `Wallpaper.png`.
- The frame is the correct supplied `Computer_Frame.png`.
- The desktop display fits inside the actual frame aperture.
- The reference images are not accidentally loaded as runtime wallpaper.
- No missing resource paths remain after asset promotion.
- `.import` metadata is handled by Godot correctly.
- Tilesheets use correct tile/frame dimensions and nearest-neighbour filtering where appropriate.
- Pixel art is not blurred, stretched inconsistently, or accidentally resampled.

## 15.3 Computer UI checks

- The computer opens and closes through the existing in-world interaction.
- The monitor frame and display content are layered correctly.
- The wallpaper displays with the intended composition.
- The CRT treatment is subtle and readable.
- The screen effect does not distort the frame.
- Clicking near all screen edges activates the expected UI element.
- Desktop icons open the right application.
- Windows open, receive focus, and close correctly.
- Calculator arithmetic works for normal inputs and edge cases such as division by zero.
- Notepad input and persistence behave according to the implemented design.
- No app opens an empty or broken window while being reported as functional.
- Closing the computer restores house controls.
- No input is sent to two layers at once.

## 15.4 Secret Game checks

- The correct chapter is available for each day.
- Later chapters cannot be launched early.
- A completed chapter cannot be replayed to bypass daily progression.
- The Secret Game opens inside the monitor screen and uses the same screen treatment.
- Its player controls do not move Alex in the house.
- Its camera, collision, interactions, and exits work.
- Environment tiles align and collisions match visible geometry.
- Chapter transitions and completion conditions work.
- Completing a chapter returns to the XP desktop exactly once.
- The chapter completion flag persists correctly through save/load.
- The active chapter's visual/audio state does not leak into another chapter.

## 15.5 Night visitor and progression checks

Test at minimum:

1. Open the computer during daytime.
2. Open the computer at night before a knock.
3. Trigger a knock while the desktop is open.
4. Trigger a knock while the Secret Game is active.
5. Verify the knock is not discarded and the computer is not forcibly interrupted.
6. Close/leave the computer and handle the visitor through the normal admission/refusal interaction.
7. Complete a Secret Game chapter while a knock is pending and verify the level exits to the desktop and the pending visitor decision remains intact.
8. Verify computer availability follows the post-completion rule in Section 9 without resetting the completed chapter.
9. Verify the player cannot sleep/advance past a day without satisfying the required daily chapter progression.
10. Verify that not entering `The VEIL` before the end-of-day check reaches only the named deferred failure endpoint.
11. Verify no Human admitted during Days 1–2 reaches the Day 3 failure check, while Day 1 alone remains a grace period.
12. Verify an admitted Human during the first two days prevents the no-Human failure condition.
13. Verify both failure reasons remain distinct in state/logging even if they currently share one placeholder terminal screen.
14. Test every row of the sleep-resolution matrix in Section 10.4, including an admitted Imposter with no chapter entry and with an incomplete chapter; verify one outcome and no accidental day advancement.
15. Test an admitted Imposter who left before sleep, a refused Imposter, a Human-only occupancy and multiple admitted visitors.
16. Test the Day 1 grace period, an admitted Human who left before Day 3, a refused Human, and no Human in Days 1–2 after a surviving Day 2 sleep.
17. Test repeated sleep requests, duplicated completion/visitor signals, save/load near a transition and a failed save according to the actual architecture; verify no duplicate terminal event or premature flag reset.
18. Test chapter completion with and without a pending visitor, a new computer session blocked until the applicable decision is resolved, and the completed chapter remaining locked after desktop access returns.
19. Test unsuccessful chapter launch, interrupted unfinished chapter and modal input isolation, including E while the computer is focused. Test actual exit/re-entry behaviour only when its approved policy exists.
20. Test first-night knock delivery in a new game without restarting, including missing/unassigned knock media, and verify later arrivals cannot overwrite an unresolved first encounter.

If a prerequisite subsystem is missing, clearly mark dependent runtime checks as blocked. Test available independent logic with explicit fixtures and report those results separately from actual integrated gameplay.

## 15.6 Regression checks

- Alex's sprite, scene, controller, animation, and movement remain unchanged.
- Existing house movement/interactions work after closing the computer.
- The computer still opens from the verified house-side interaction anchor created/preserved by the Environment phase.
- No Home room artwork, room geometry, collision, transition marker, stair placement, or lighting resource was changed as collateral Computer work.
- Existing visitor scheduling and admission/refusal work outside the computer.
- Existing day/night time remains correct; CRT effects and Secret Game time do not alter it.
- Existing save/load remains compatible or a documented migration is tested if a schema change is necessary.
- Existing AudioManager and audio routing are not duplicated or broken.
- No unexpected project-wide settings, input-map, rendering, or autoload changes were made.

Run appropriate Godot import/parser/headless checks and open/run the relevant scenes in the editor. A parser check alone is not sufficient. Report exact commands and actual results. Clearly distinguish automated tests from manual runtime checks that remain outstanding.

---

# 16. EXPECTED IMPLEMENTATION REPORT

When a separate task authorizes implementation, the final report must be concise, specific, and evidence-based. Include:

1. **Scope completed:** What was implemented and what was deliberately deferred.
2. **Files changed:** Exact paths for created, modified, moved, archived, or deleted files.
3. **Source assets inspected:** Which Computer_UI and Secret_Game files were inspected and which were selected/rejected, with reasons.
4. **Asset integration:** Exact runtime paths for `Wallpaper.png`, `Computer_Frame.png`, the Secret Game icon, and selected level assets.
5. **Visual setup:** Actual frame aperture/display coordinates, display resolution/scale, CRT effect settings, filtering, and relevant node paths.
6. **Applications:** Which desktop apps are functional and what each one supports. Do not list planned apps as complete.
7. **Progression:** Day-to-chapter mapping, daily entry/completion flags, knock interaction behaviour, Day 3 Human-presence check, and deferred failure endpoint identifiers.
8. **Save/load:** Whether the current save system was extended and which compatibility checks were performed.
9. **Testing:** Actual import/parser/runtime tests, test cases performed, results, and any failures.
10. **Outstanding work:** Missing content, unresolved design decisions, and manual tests still needed.
11. **Regression protection:** Evidence that Alex, house controls, visitor logic, day/night progression, save data, and AudioManager were preserved.
12. **Environment handoff:** The verified physical computer interaction anchor path consumed by the Computer subsystem, and confirmation that no Home environment work was duplicated or modified.
13. **Cross-system integration:** Actual visitor and sleep/day-transition owners, pending-knock and occupancy/history interfaces, ordered sleep outcomes, modal input isolation, and combined-case test evidence. Identify any dependency that prevents end-to-end verification.
14. **Unresolved policies:** Explicitly identify unfinished-chapter exit/re-entry, any missing pending-visitor sleep eligibility or legacy-history migration policy, and any other design decision that remains unapproved.

Do not claim that an application is functional if it is only a visual mock-up. Do not claim an asset was moved if it was only referenced from the staging directory. Do not claim a chapter is complete if it only opens. Do not claim testing passed if the relevant scene was never run.

---

# 17. IMPLEMENTATION SCOPE SUMMARY

When a later task explicitly authorizes this work, and only after the Environment phase has passed the handoff gate in Section 0, the computer implementation should proceed in this order:

0. **Verify prerequisite:** Confirm the Environment README task is complete, its navigation/collision/transition checks passed, and the physical computer interaction anchor's current scene/node path is documented. If not, stop and report the missing prerequisite; do not redo Environment work inside this task.
1. Inspect the existing project and the supplied Computer_UI/Secret_Game source folders, including the completed environment's current computer interaction anchor.
2. Inspect `Reference_1.png`, `Reference_2.png`, and `Reference_3.png`; identify the intended Windows XP visual direction.
3. Inspect `Computer_Frame.png` and `Wallpaper.png`; measure the actual frame aperture and promote both assets to stable runtime paths.
4. Build the layered monitor presentation: desktop/game output, restrained CRT treatment, and frame overlay.
5. Build the coherent Windows XP desktop and a small set of working utility applications.
6. Add the `The VEIL` desktop icon with the dark-background `V` design.
7. Select and integrate only visually compatible Secret Game assets. Build the five chapter scenes and keep their visuals replaceable.
8. Connect one chapter to each main-game day and implement the completion/return-to-desktop behaviour.
9. Integrate nighttime knock handling without forcing the computer closed.
10. Add the daily Secret Game and Day 3 Human-presence progression checks, each routed to its own deferred failure reason and a minimal replaceable endpoint.
11. Test the UI, all chapters, visitor interaction, save/load, input focus, and regressions.
12. Update the existing asset documentation/indexes and provide the required evidence-based report.

Do not expand the task into alternate endings, the hidden-name brother reunion, the censored-corpse reveal, additional visitor storylines, or unrelated house systems.

---

# 18. UNRESOLVED DETAILS THAT MUST NOT BE INVENTED

The following are not finalized by this README and must not be silently decided by Codex/Astra:

- The precise map layouts, room counts, puzzle solutions, and objectives for each Secret Game chapter.
- The exact Secret Game playable character's final artwork and identity.
- The detailed nature of the monster's attacks beyond the approved distant appearance and later pursuit.
- The exact computer-game exit/close behaviour if the player attempts to quit a chapter before completion, including restart versus checkpoint versus exact-state restoration. Follow Section 7.5.
- Any pending-visitor sleep eligibility policy that is not already established in the actual project, and any legacy-save history recovery policy that cannot be resolved through existing approved migrations. The ordered sleep checks themselves are specified in Section 10.4.
- Whether the generic Windows XP utilities contain additional story clues; do not add them without approval.
- The contents of My Computer, Recycle Bin, Notepad documents, or any records not explicitly authored.
- Any real internet/network functionality.
- The final visual intensity and numerical shader values for the CRT effect; tune against the supplied frame and actual display.
- The exact timing/queue limits for nighttime visitor arrivals; follow the existing visitor design and implementation.
- The final physical computer interaction anchor path; obtain it from the completed Environment handoff and inspect the actual scene rather than assuming an old placeholder path.
- The final events, cutscenes, and endings for the two deferred failure conditions.
- The hidden `Alex Brumby` secret ending and how it interacts with the corpse reveal.
- The old six-ending and Seventh Day concepts.

When one of these details blocks implementation, use a clearly documented, minimal placeholder or report the exact decision required. Do not fill gaps with invented canon or a large speculative system.

---

# 19. FINAL COMPUTER DESIGN GOAL

Alex's computer should initially feel like a normal early-2000s Windows XP machine: familiar wallpaper, desktop icons, useful applications, ordinary windows, and a believable monitor display. The provided `Computer_Frame.png` and `Wallpaper.png` are intended assets and should be integrated into the real project.

The monitor should have a subtle CRT character: slight curved-screen distortion around the edges, fine grain, restrained scanlines, and gentle edge shading. The look should be cinematic without making the screen difficult to read or interact with.

The desktop application **The VEIL**, represented by a capital `V` on a dark icon, launches a separate playable game built selectively from the supplied Secret_Game asset library. Each of the five main-game days has one corresponding chapter. The player can use the computer at night even when someone is knocking, but the knock must remain pending and the visitor must still be handled normally. Completing the day's chapter exits the Secret Game, marks it complete, and prevents replay that day.

The daily Secret Game requirement and the Day 3 Human-presence requirement must be checked reliably. Their eventual alternate events and endings are deliberately deferred; for now, each condition needs only a distinct, replaceable failure hook and a minimal safe terminal state. No jumpscare or invented audio is required.

The interface, screen effects, applications, Secret Game levels, assets, and progression should be modular enough that the user can replace artwork or expand an individual chapter later without rebuilding unrelated systems.

The Computer subsystem must consume the completed Home Environment foundation rather than rebuild it. The Environment README owns the physical computer's room placement and interaction anchor; this README owns the computer experience after that anchor is activated. Computer implementation begins only after the Environment checkpoint is verified and the user separately authorizes the Computer task (unless a future prompt explicitly authorizes both phases in sequence).

**The computer should feel like a real part of Alex's world, while the game inside it gradually becomes impossible to separate from that world.**

**THE VEIL — A world with no familiar answers.**
