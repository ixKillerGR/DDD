# THE VEIL — HOME ENVIRONMENTS & ENVIRONMENT-ASSET WORKFLOW

**Project:** THE VEIL  
**Godot project:** `C:\horror`  
**Preparation/source folder:** `C:\horror\Contiunous Of The Game\TilesSpritesEnvironment`  
**User-supplied environment asset library:** `C:\horror\Contiunous Of The Game\TilesSpritesEnvironment\Assets`  
**Main existing scene to inspect:** `C:\horror\scenes\Environments\Home\home.tscn`  
**Existing living-room artwork:** `res://Assets/Textures/Environments/Home/Room/Room.png`  
**Separate computer specification:** `C:\horror\Contiunous Of The Game\Computer\Readme.md`

**DOCUMENT STATUS: ENVIRONMENT IMPLEMENTATION SPECIFICATION — NOT STANDALONE AUTHORIZATION TO MODIFY THE PROJECT**

This document explains the intended environment foundation for THE VEIL. It is a reference for a separate, explicitly authorized implementation task. It does not authorize unrelated changes or a general project refactor.

The objective is to complete the functional environment skeleton using attractive, coherent, replaceable environment artwork. Do not delay the playable foundation until the user has completed final room artwork. Equally, do not treat “placeholder” as permission to use crude, ugly, random, or visually incompatible graphics.

---

# 1. THE ACTUAL GOAL

THE VEIL is being developed **skeleton first**. The immediate goal is to establish the rooms, their usable visual environments, their scene organization, their walkable spaces, their blocking geometry, and their transitions. Final artwork, advanced lighting, shaders, and visual polish will be handled later, after the user has completed the house environments.

The user has already created the main Home scene and placed temporary nodes for several areas. Those nodes are valuable implementation clues. Inspect and understand them before making changes; do not discard them and invent a new house layout.

The intended result of this task is:

- The existing living room remains the known visual and technical reference.
- The kitchen has its own usable temporary environment.
- The bathroom has its own usable temporary environment.
- Alex's bedroom has its own usable temporary environment.
- The upstairs hallway/landing has its own usable temporary environment.
- The upstairs/stair area is understood and represented according to its actual role in the current scene.
- The player can move through the house using the existing transition points and sensible room connections.
- Furniture and other solid objects block the player where appropriate.
- Room boundaries prevent the player from leaving the intended walkable area without blocking the room interior.
- All temporary environment artwork is replaceable independently of the gameplay and transition logic.
- The obsolete `PlaceHolders` grouping and its temporary visual proxies are removed after their useful information and any still-needed functional nodes have been migrated safely.

This task is **not** a request to finish the final art for the house. The user may replace any temporary room image later, or keep it if it already looks good enough.

---

# 2. STRICT SCOPE BOUNDARIES

## 2.1 Work that belongs to this environment task

- Inspect the existing Home scene and its environment-related resources.
- Inspect the existing `Room.png` and use it as the primary environment-style reference.
- Inspect the current player sprite and its in-game scale as a character/environment proportion reference. The player's existing files and implementation are read-only.
- Inspect the user's environment source library recursively.
- Select suitable environment assets, extracting individual elements from atlases where appropriate.
- Create attractive temporary room artwork only where the source library does not provide suitable material.
- Integrate the room artwork into the existing Home scene structure.
- Reconcile the temporary room nodes with the real environment nodes already present in the scene.
- Set up and verify room bounds, object-blocking collisions, and room transition triggers/markers.
- Remove the obsolete `PlaceHolders` parent and its temporary visuals once required functionality has been moved safely.
- Maintain or update the project's existing visual placeholder index, if one exists.
- Test the house navigation and room scenes affected by the task.

## 2.2 Explicitly out of scope

**Do not spend time or tokens on advanced graphics that will have to be redone after the final environment images arrive.** In particular, do not implement or redesign:

- Environment lighting upgrades.
- New lighting shaders.
- Shadow shaders or shadow-rendering systems.
- Window-light effects or new window-light masks.
- Day/night environment post-processing.
- Advanced ambient occlusion, global illumination, or other visual effects.
- Final environmental polish, grading, or cinematic filters.
- A new global environment manager or a new environment framework.
- A redesign of the existing lighting architecture.

The project already contains home lighting resources. Inspect them only as needed to avoid breaking dependencies. **Leave the existing lighting profile, lighting scripts, shader, mask, and lighting behaviour unchanged.** Do not tune them for temporary images. The user will revisit graphics and lighting after all house environment artwork is finished.

Also do not use this task to redesign or rebuild:

- Alex's character, sprites, movement controller, or animation system.
- The existing main UI.
- The inventory system.
- The visitor system or visitor character roster.
- The computer interface, Windows XP desktop, CRT presentation, applications, Secret Game, or computer progression.
- The AudioManager or audio slots.
- Cutscenes, endings, or story canon.
- Save/load architecture or the five-day progression.

The physical computer interaction anchor inside the house is the one narrow environment-side dependency that must be preserved when the obsolete `PlaceHolders` hierarchy is removed. Its location, interaction area, and any required scene references belong to the Home environment. Preserve or migrate that anchor only; do not implement the computer subsystem itself here.

If one of these other systems blocks a room transition, report the exact dependency and make only the smallest necessary, directly related compatibility correction. Do not use it as permission for a broader rewrite.

## 2.3 Computer subsystem ownership and authoritative reference

The computer has its own authoritative implementation document:

`C:\horror\Contiunous Of The Game\Computer\Readme.md`

That document exclusively governs:

- `Computer_Frame.png` and the computer's screen presentation.
- The Windows XP-style desktop, wallpaper, taskbar, Start menu, icons, and application windows.
- CRT/television effects and their screen-only rendering.
- Desktop applications, including the `The VEIL` application.
- The Secret Game, its five chapters, chapter assets, controller, levels, and completion behaviour.
- Computer input focus, opening/closing the interface, and computer/visitor progression rules.

**Do not copy those requirements into this environment task, reinterpret them, or implement them here.** If the two documents appear to overlap, use this ownership rule:

- This Environment README owns the physical house space, room artwork, room geometry, collisions, room transitions, and the physical access point/interaction anchor for the computer.
- The Computer README owns everything that happens inside the computer interface and the Secret Game.

When migrating `LivingRoom/PlaceHolders/Computer_Area`, preserve the physical interaction point and its required collision/marker/reference structure in the appropriate permanent Home-scene location. Do not create or modify the desktop UI, screen/frame artwork, CRT shader, computer application scenes, Secret Game scenes, computer scripts, or computer progression during environment work.

### Sequential handoff rule

The intended order is **Environments first, Computer second**. The tasks must not be mixed or worked on in parallel.

1. Complete the environment scope in this document first.
2. Verify the rooms, room transitions, stair alignment, collision behaviour, preserved house interactions, and removal of the obsolete `PlaceHolders` grouping.
3. Save/checkpoint the completed environment work and provide its implementation report.
4. Only after the environment phase is complete and verified may the Computer phase begin, using `Computer\Readme.md` as its separate and authoritative specification.

The README itself does not authorize the Computer phase. A separate implementation prompt must explicitly authorize that next phase. If a single orchestration prompt explicitly authorizes both phases in sequence, Codex may proceed to the Computer phase only after the Environment checkpoint passes. It must never begin computer implementation while environment work is incomplete or failing verification.

If context, token budget, time, or another execution limit is reached during the Environment phase, stop at a safe checkpoint and report what is complete, incomplete, tested, and remaining. Do not start the Computer phase early. If the Environment phase is complete but the Computer phase cannot safely be started, leave the completed environment work intact and stop; it can be continued in a separate task without repeating or rebuilding it.

---

# 3. EXISTING PROJECT AND SCENE — INSPECT BEFORE EDITING

The main scene supplied by the user is:

`C:\horror\scenes\Environments\Home\home.tscn`

The current living-room texture is:

`res://Assets/Textures/Environments/Home/Room/Room.png`

The scene snippet supplied by the user shows the following important structure and resources:

- Exterior artwork using `res://Assets/Textures/Environments/Exterior/House.png`.
- Living-room artwork using `Room.png`.
- An existing furniture/tiles texture at `res://Assets/Textures/Environments/Home/Tiles/TopDownHouse_FurnitureState2.png`.
- Existing exterior and living-room door interactions.
- Existing zone resources and spawn markers.
- Existing phone event and old-phone scene.
- Existing day/night and home-window-lighting nodes/resources.
- A `Tiles/TileMapLayer` under the living room.
- `RoomBounds` and a number of collision shapes.
- A `PlaceHolders` node containing provisional areas for the physical computer interaction point, kitchen, bathroom, bedroom, upstairs hallway, upstairs/stairs, and bed.
- Separate top-level environment nodes named `Kitchen`, `Upstairs`, and `Bathroom`.

The computer-related node shown in this excerpt is only the physical in-world access anchor. Its interface and Secret Game are governed exclusively by `C:\horror\Contiunous Of The Game\Computer\Readme.md`.
- Existing transition marker nodes and collision shapes for the kitchen, bedroom, and upstairs hallway.

This is a partial scene excerpt, not proof that every node is currently valid or used at runtime. Inspect the actual scene, attached scripts, referenced resources, collision-object parents, and node-path dependencies before deciding what can safely be reused, moved, renamed, or removed.

## 3.1 Do not replace the living room blindly

`Room.png` is the existing living-room artwork and the main visual reference for new house environments. Do not replace it merely to make all rooms look newly generated.

Inspect its actual pixel dimensions, transparency, framing, perspective, palette, and in-game display scale. Compare new room artwork against the existing living room and Alex's in-game sprite.

Preserve the existing exterior `House.png`, garden artwork, phone setup, door interactions, zones, and unrelated living-room systems unless a specific environment integration issue requires a narrowly scoped change.

## 3.2 Existing top-level environment nodes

The scene already contains top-level nodes named `Kitchen`, `Upstairs`, and `Bathroom`. Determine whether these are intended destination environments, legacy nodes, or incomplete scene containers. Reuse and complete the correct existing nodes rather than creating duplicate rooms with competing names.

The temporary room groups under `LivingRoom/PlaceHolders` may contain the only current placement clues for those environments. Use those positions and dimensions as initial design evidence, not as unquestionable final geometry.

---

# 4. THE USER'S ENVIRONMENT SOURCE LIBRARY

The user will create and populate:

`C:\horror\Contiunous Of The Game\TilesSpritesEnvironment\Assets`

Treat this directory as a **source library**. The user may add more files later. Inspect it recursively at implementation time; do not assume the folder contains only the assets currently known.

Potential source material includes:

- Room backgrounds.
- Furniture sprites and furniture sheets.
- Individual props.
- Floor and wall tiles.
- Doors, windows, stairs, and architectural details.
- Bathroom fixtures.
- Kitchen fixtures and cabinets.
- Bedroom furniture.
- Hallway decorations.
- Lighting-independent environment details.
- Aseprite files and exported PNGs.
- Sprite atlases containing multiple usable elements.

## 4.1 Asset selection rules

Do not blindly import or scatter every image into the rooms. For each candidate asset:

1. Open and inspect the actual image. Do not judge by filename alone.
2. Identify whether it is a complete room, a tilesheet, a sprite atlas, a single prop, a reference image, or an editable source file.
3. Inspect its canvas size, actual opaque bounds, frame/tile dimensions, transparency, palette, and pixel density.
4. Check that its perspective and scale suit the existing house and player.
5. Decide which specific room or function it supports.
6. If it is an atlas, select and extract only the appropriate elements. Preserve pixel boundaries and transparency; do not crop through neighbouring sprites.
7. Check the extracted asset in the actual scene at game scale before using it.
8. Do not combine unrelated art styles, perspectives, outlines, or pixel densities simply because the files are available.

Use only the parts that genuinely fit. A smaller, coherent selection is better than filling a room with mismatched decorations.

## 4.2 Source preservation and runtime copies

Do not destroy, overwrite, or reorganize the user's source library. Keep original source files intact.

When an asset is selected for the game, copy or export the required runtime version into the established project asset structure. Follow the project's existing naming and directory conventions after inspecting them.

A possible runtime organization, only if it matches the existing project conventions, is:

```text
C:\horror\Assets\Textures\Environments\Home\
    Room\
        Room.png                         # Existing living room; preserve
    Kitchen\
        Kitchen_Background.png           # Temporary runtime background
        Props\                           # Only if the project uses this pattern
    Bathroom\
        Bathroom_Background.png          # Temporary runtime background
        Props\
    Bedroom\
        Alex_Bedroom_Background.png      # Temporary runtime background
        Props\
    UpstairsHallway\
        Upstairs_Hallway_Background.png  # Temporary runtime background
        Props\
```

This is an example, not an instruction to create redundant folders or move existing resources. Reconcile it with the actual project structure.

Use semantic filenames. Do not use names such as `image1.png`, `temp.png`, `room_new2.png`, or `final_final.png`.

---

# 5. IF THE SOURCE LIBRARY DOES NOT CONTAIN WHAT IS NEEDED

If no suitable existing asset can provide a room or required visual element, create a **properly designed temporary asset** using the image-generation or art-production capabilities actually available to the implementation agent.

The placeholder must be visually coherent and usable in-game. It must not be a blank image, coloured rectangle, crude silhouette, random collection of unrelated sprites, or default programmer-art substitute when proper artwork can reasonably be produced.

Create assets that serve the room's real purpose. Examples include:

- A complete temporary kitchen environment with a coherent floor plan, cabinets, counter, sink, cooker or other appropriate fixtures.
- A complete temporary bathroom with a sensible layout and recognisable bathroom fixtures.
- A complete temporary bedroom with a bed, bedside furniture, and clear movement space.
- A complete temporary upstairs hallway with stairs, doors, and a clear route between connected rooms.

These are temporary visual designs, not new story or gameplay decisions. Do not invent hidden rooms, new story clues, or important narrative props without approval.

## 5.1 Visual compatibility requirements

All new artwork must be checked against:

- The existing `Room.png` living-room artwork.
- Alex's existing sprite as displayed in the game.
- The project's established camera and viewport scale.
- Existing house tile and furniture artwork where suitable.
- The project's pixel-art presentation and texture filtering.

Use the existing art as the authority. Do not impose a different style because a generated image looks attractive in isolation.

The house uses a 3/4 top-down environment presentation. New backgrounds, furniture, and props must use a compatible view and believable object orientation. Respect the existing pixel density and grid conventions found in the actual assets. Do not resize pixel art with smooth filtering, introduce anti-aliased edges into hard-edged pixel artwork, or add arbitrary outlines absent from the reference style.

Use nearest-neighbour filtering for pixel-art textures unless the existing project explicitly establishes a different setting for a particular resource.

## 5.2 Inspect generated artwork before integration

Generated images are not automatically correct. Before adding one to the project, verify:

- Correct canvas dimensions and aspect ratio for the intended room footprint.
- Correct perspective and orientation.
- Consistent pixel scale and visible detail size.
- No accidental text, watermarks, signatures, borders, or unwanted UI.
- No malformed furniture, duplicated objects, broken perspective, or ambiguous doorways.
- No unwanted opaque background where transparent sprites are required.
- No alpha fringes or anti-aliased edges that clash with the existing pixel art.
- Adequate walkable space for Alex at the actual in-game scale.
- Clear room entrances and plausible object placement.
- Good visual readability at the normal game camera zoom.

Do not integrate an obviously defective generated asset just to complete the task. Correct it, use a suitable source-library alternative, or report the specific limitation.

A placeholder may be kept permanently if the user likes its quality. “Placeholder” means replaceable, not necessarily destined for replacement.

---

# 6. ROOMS AND SPATIAL INTENT

Use the existing scene nodes and the user's supplied placement clues. Do not invent a new house plan. The following describes the expected functional relationships; inspect the actual node hierarchy and confirm exact destinations before implementation.

## 6.1 Living room

**Status:** Existing artwork and room foundation.

- Keep `Room.png` as the current living-room background.
- Preserve its existing room placement and composition unless the actual scene proves an integration correction is necessary.
- Preserve the existing phone, front-door interaction, computer-area interaction, living-room boundaries, event triggers, and day/night nodes.
- Keep the route to the kitchen sensible and visibly connected to the kitchen transition.
- The stair opening/staircase leading upstairs must appear on the intended side of the living-room layout, using the supplied scene clues and current design rather than arbitrary placement.
- Do not add new furniture that blocks a required path or overlaps the player interaction areas.

The living room is the baseline for judging the visual scale and style of the other rooms.

## 6.2 Kitchen

**Current scene clue:** `LivingRoom/PlaceHolders/Kitchen`, with a temporary environment sprite, environment collision shape, placement marker, and transition markers. There is also a top-level `Environments/Kitchen` node.

- Inspect both locations and establish which node is the real destination environment.
- Preserve the intended connection from the living room to the kitchen.
- Keep the entry/exit point close to the actual doorway shown in the room artwork.
- Make sure the player arrives inside the kitchen on a clear walkable position, not inside a counter, wall, cabinet, or collision boundary.
- Place counters, sink, cooker, cabinets, table, and other props only where the room layout supports them.
- Keep a reasonable walking route through the room.
- Do not add unnecessary interactive kitchen systems; this task is environment foundation only.

## 6.3 Bathroom

**Current scene clue:** `LivingRoom/PlaceHolders/Bathroom`, with a temporary environment sprite, environment collision shape, and placement marker. There is also a top-level `Environments/Bathroom` node. The upstairs hallway has transition markers intended for entering/leaving the bathroom.

- Establish the real bathroom destination using the existing scene hierarchy.
- Connect it to the upstairs hallway at the intended doorway.
- Use a recognisable, coherent bathroom layout with suitable fixtures.
- Keep the entry/exit landing clear of the sink, toilet, bathtub/shower, and other solid props.
- Do not place the bathroom doorway at an arbitrary location that makes the hallway connection visually or spatially implausible.

## 6.4 Alex's bedroom

**Current scene clue:** `LivingRoom/PlaceHolders/Alex_Bedroom`, with a temporary environment sprite, environment collision shape, placement marker, and transition markers. The upstairs hallway contains the matching transition markers.

- Create a distinct, recognisable bedroom environment.
- Keep the bed in a sensible position and preserve the existing bed-interaction purpose and marker.
- Maintain usable walking space around the bed and toward the doorway.
- Preserve the connection to the upstairs hallway.
- The bed's visual asset and its blocking collision must remain separate from the interaction area used to sleep/interact.
- Do not implement new sleeping, day progression, or ending logic as part of the environment task.

## 6.5 Upstairs hallway

**Current scene clue:** `LivingRoom/PlaceHolders/Upstairs_HallWay`, with a temporary environment sprite, environment collision shape, placement marker, and transition markers for the stairs, bathroom, and bedroom. The top-level `Environments/Upstairs` node may represent the upstairs destination/landing and must be inspected.

The hallway must connect the stairs, bedroom, and bathroom in a way that makes physical and visual sense.

- The stairs-down location must match the staircase position at the living-room end.
- The bathroom entrance must correspond to the hallway's bathroom transition.
- The bedroom entrance must correspond to the bedroom transition.
- Do not put the stairs-down opening on the opposite side merely because it is convenient to position a marker there.
- Preserve a clear corridor between the stairs and the room entrances.

**The user's explicit layout warning:** the stairs-down opening in the upstairs hallway must not be placed on the right side when the intended layout puts it on the left. The player must not feel that the stairs or room transitions are on the wrong side of the house.

## 6.6 Stairs and upstairs landing

The supplied scene has an `Upstairs` node under the temporary grouping and a separate top-level `Environments/Upstairs` node. Determine what each is intended to represent before changing anything.

The user provided these schematic spatial cues:

```text
Living room:
+--------------------------------+
| [Stairs Up]                    |
|                                |
|                                |
+--------------------------------+

Upstairs hallway:
+--------------------------------+
|                                |
|                                |
| [Stairs Down]                  |
+--------------------------------+
```

These are relative layout reminders, not exact pixel measurements. Use the real room art and scene coordinates to locate the openings. The upstairs and downstairs stair positions must form a believable connected route. Do not mirror, rotate, or shift the staircase to the opposite side without a clear reason supported by the existing layout.

---

# 7. ROOM SIZE, CANVAS, WORLD POSITION, AND PLAYER SCALE

Correct proportions matter more than arbitrary matching numbers.

Before creating or integrating room art, inspect:

- Actual dimensions of `Room.png`.
- Actual dimensions and opaque bounds of all selected source images.
- Room sprite positions and scales in `home.tscn`.
- Camera zoom and visible world-space area.
- The player's rendered frame dimensions and in-game scale.
- Tile dimensions and TileMapLayer configuration.
- Existing collision extents and their world positions.
- Existing room entry/exit marker positions.

Do not guess at dimensions or assume a source image is designed for the same scale as the living room.

## 7.1 Room art and collision dimensions

The current temporary `CollisionShape2D` dimensions are only provisional guides. The user understands that the final room images may have different widths, heights, and framing, and that the collision geometry and transition markers can be adjusted later when final artwork is supplied.

For this temporary environment pass:

- Use the existing footprint, positions, and sizes as initial guides.
- Choose artwork whose visible layout fits those approximate footprints without distortion.
- Keep room scale consistent with Alex and the living room.
- If a source asset has a different aspect ratio, choose a sensible display scale or create a correctly composed asset; do not stretch it arbitrarily.
- Do not treat temporary shape dimensions as permanent technical contracts.
- Record actual dimensions and scales so a future final-art replacement can update geometry deliberately.

## 7.2 When a room's final artwork is supplied later

The user may later provide a replacement background with completely different dimensions.

The future replacement task may need to update:

- Background sprite dimensions and scale.
- Room bounds.
- Perimeter wall collision.
- Object-blocking collision shapes.
- Transition trigger positions and sizes.
- Spawn positions.
- Object and interaction positions.
- Any camera limits or room-specific framing, if present.

Do not hard-code the current temporary image dimensions into unrelated scripts. Keep visual resource references and gameplay geometry understandable and separately editable.

Do not attempt to create a universal automatic collision-generation system as part of this task. A future replacement can be handled as a controlled, room-specific update.

---

# 8. COLLISION AND NAVIGATION RULES

The collision shapes in the supplied scene serve different purposes. Inspect each one and preserve its intended role. Do not treat every `CollisionShape2D` as the same type of collision.

At minimum, distinguish the following:

## 8.1 Room boundary / environment bounds

A shape may represent the room footprint, a room detection region, a camera/zone boundary, or another environment-wide purpose. Inspect its parent node and any scripts using it.

Do not convert an environment-wide detection/bounds shape into a solid obstacle that fills the room. The player must be able to walk around inside the environment.

The actual walkable space should be constrained by the room's perimeter and architecture, not by a large solid rectangle placed over the entire floor.

## 8.2 Solid object blocking

Furniture and large props that should stop Alex need correctly positioned and sized blocking collision.

Examples:

- Bed frame.
- Wardrobe.
- Kitchen counters and cabinets.
- Bathroom fixtures where appropriate.
- Large tables or other solid furniture.
- Wall segments and architectural obstructions.

Place collision around the physical footprint that blocks the player, not around the entire decorative sprite if the sprite contains transparent pixels or an elevated visual portion.

For top-down/3/4 environments, align collision to the object's ground footprint. Avoid blocking the character too early because of the tall visual part of a cabinet, bed headboard, or other object.

## 8.3 Interaction areas

An interaction area is not automatically a solid obstacle. Keep the player's ability to interact with a bed, door, computer, or other object separate from the collision that prevents walking through its physical body.

Preserve existing interaction components and markers. Do not make an object impossible to interact with by placing its blocking collision over the only valid approach position.

## 8.4 Room transitions

Transition triggers should activate when the player enters the intended doorway/stair area, not when the player is merely near the room or walking through an unrelated region.

Verify that each trigger is attached to a suitable collision object/area in the actual scene. Godot collision shapes must have a valid collision-object parent and configured collision layers/masks. A `CollisionShape2D` parented directly under an ordinary `Node2D` may not provide working physics detection; inspect the actual hierarchy and scripts rather than assuming it is active.

Do not silently leave ignored or invalid collision shapes in place while claiming navigation is complete.

## 8.5 Collision quality

- No player clipping through solid furniture.
- No invisible walls across normal walking routes.
- No gaps that let the player leave the room unintentionally.
- No collision extending beyond the visible room boundary without a reason.
- No collision that blocks a door or transition trigger.
- No collision that makes an intended approach point unreachable.
- Collision extents should be appropriate to Alex's current body footprint.
- Use simple shapes where practical; do not create excessive per-pixel collision.

---

# 9. TRANSITION POINTS — PRESERVE THE HOUSE'S SPATIAL LOGIC

The existing transition markers are important clues. The user created them to represent where the player should enter and leave each room.

A `Marker2D` identifies a position. A nearby collision shape may identify the trigger region the player enters to activate the transition. Keep these roles distinct.

## 9.1 Required transition relationships

Inspect and verify the real connections represented by the current scene. Based on the supplied excerpt, the intended relationships include:

- Living room ↔ Kitchen.
- Living room ↔ Upstairs stairs/landing.
- Upstairs hallway ↔ Downstairs stairs/landing.
- Upstairs hallway ↔ Bathroom.
- Upstairs hallway ↔ Alex's bedroom.

Do not invent additional room connections unless they already exist in the project or the user approves them.

## 9.2 Matching pairs

For every two-way room connection:

1. Identify the trigger on the source side.
2. Identify the destination spawn marker.
3. Confirm the trigger is positioned over the actual visible doorway or stair opening.
4. Confirm the destination marker places Alex just inside the destination room.
5. Confirm Alex faces or moves into the room rather than spawning inside a wall/object.
6. Confirm the reverse transition returns him to a sensible position near the corresponding entrance.
7. Check the player's collision footprint at both ends.

The two markers do not have to share the same numerical coordinates because rooms may use different origins and scales. They must correspond spatially and visually.

## 9.3 Stairs must make sense as a pair

The living-room stairs-up and upstairs-hallway stairs-down must represent the same physical staircase. Their locations must align in the house's implied floor plan.

The upstairs hallway stairs-down must not be arbitrarily positioned on the right side if the supplied intended layout places it on the left. A transition that technically teleports the player but visually suggests the stairs are somewhere else is not acceptable.

## 9.4 Position changes are permitted

The user explicitly permits Codex to adjust existing collision-shape positions, sizes, markers, and provisional room positions if they are wrong or clearly inconsistent.

Make those adjustments only after understanding the intended layout. Do not preserve a bad placement just because it already exists, but do not move a working point arbitrarily.

Record notable changes and the reason for them in the final report.

---

# 10. THE `PlaceHolders` NODE — MIGRATE, THEN REMOVE

The user explicitly wants the temporary `PlaceHolders` Node2D grouping removed completely after the actual environment structure has been established.

The relevant current path is:

`Home/Environments/LivingRoom/PlaceHolders`

It currently contains provisional nodes such as:

- `Computer_Area`
- `Kitchen`
- `Bathroom`
- `Alex_Bedroom`
- `Upstairs_HallWay`
- `Upstairs`
- `Bed`

These are **implementation clues**, not a permanent environment hierarchy.

## 10.1 Required migration procedure

Before deleting the parent:

1. Inspect every child and descendant.
2. Determine whether it is temporary artwork, a placeholder room sprite, a room footprint, a transition trigger, a spawn marker, an interaction area, a collision shape, or an actual gameplay dependency.
3. Find every script, scene, resource, signal, exported `NodePath`, group lookup, and animation track that references the old node paths.
4. Recreate or move every still-needed functional node into its correct permanent room/interaction structure.
5. Update references to the new paths.
6. Test every affected interaction and transition.
7. Confirm no required computer, bed, sleep, or other interaction was removed with the temporary grouping.
8. Only then delete the obsolete `PlaceHolders` parent and its remaining temporary contents.

## 10.2 Do not delete working gameplay anchors

Some nodes under `PlaceHolders` may be only visual clues, but others may currently hold a useful interaction position or collision shape. For example, `Computer_Area` and `Bed` may have gameplay-related dependencies.

For `Computer_Area`, preserve only the physical house-side interaction/approach anchor and any required collision or marker. Do not create, refactor, or modify the computer UI or Secret Game. Those are owned by `C:\horror\Contiunous Of The Game\Computer\Readme.md` and belong to the later Computer phase.

Do not delete those dependencies just because they happen to be children of `PlaceHolders`. Move them to the proper permanent location and update references first.

The final intended state is:

- No obsolete `PlaceHolders` node remains.
- No temporary `Room.png` copies remain as fake kitchen/bathroom/bedroom/hallway visuals.
- The real room nodes own their own artwork, boundaries, props, interactions, and transitions.
- Required computer and bed interactions still work.
- There are no broken `NodePath` references or missing-node errors.

Do not simply delete `PlaceHolders` and hope that Godot repairs the project.

---

# 11. TEMPORARY ASSET NAMING AND REPLACEMENT

Every temporary room image or extracted sprite needs a stable, descriptive identity. A placeholder is temporary because it can be replaced, not because it should look unfinished.

Suggested names (adapt to existing project conventions):

| Asset                       | Suggested filename                |
| --------------------------- | --------------------------------- |
| Kitchen room background     | `Kitchen_Background.png`          |
| Bathroom room background    | `Bathroom_Background.png`         |
| Alex's bedroom background   | `Alex_Bedroom_Background.png`     |
| Upstairs hallway background | `Upstairs_Hallway_Background.png` |
| Kitchen cabinet sprite      | `Kitchen_Cabinet.png`             |
| Kitchen counter sprite      | `Kitchen_Counter.png`             |
| Bathroom sink sprite        | `Bathroom_Sink.png`               |
| Bathroom bathtub sprite     | `Bathroom_Bathtub.png`            |
| Bedroom bed sprite          | `Bedroom_Bed.png`                 |
| Hallway stair sprite        | `Upstairs_Stairs.png`             |

These are examples, not a requirement to split every room into dozens of files. If a room is best represented by one composed background and a small number of independent foreground props, use that. Keep elements separate when they need independent interaction, collision, animation, or later replacement.

## 11.1 Stable runtime paths

Where practical, use stable runtime paths so a future image can replace the placeholder without rewriting scripts or rebuilding the room scene.

Do not scatter paths through scripts. Use the scene/resource references already established in Godot.

If the user supplies a replacement asset at a different path later, update the one relevant resource reference and preserve the scene's behaviour.

## 11.2 Replacement contract

For every room background and important prop, document:

- Logical asset ID.
- Current filename and exact path.
- Whether it came from the user's source library or was generated.
- Room/scene using it.
- Exact node path displaying it.
- Canvas dimensions and aspect ratio.
- Display scale and position.
- Texture filtering and transparency.
- Intended perspective and approximate pixel density.
- Related collision or interaction dependencies.
- Which geometry is expected to be reviewed if the image dimensions/layout change.
- Current status: `TEMPORARY`, `PARTIALLY_REPLACED`, or `FINAL`.

The user must be able to say, for example:

> "I've finished `Bathroom_Background.png`. Replace the temporary bathroom image with the file at this path."

Codex should then update that room's image and review only the geometry that depends on its changed layout.

## 11.3 Do not force replacement

If the user decides that a temporary room or prop looks good enough, it can remain in the game. Do not schedule unnecessary rework just because its index status says temporary.

---

# 12. PLACEHOLDER INDEX AND ENVIRONMENT DOCUMENTATION

Use the project's existing central visual placeholder index if one already exists. Prefer extending it rather than creating a duplicate registry.

The likely central location is:

`C:\horror\Development\PLACEHOLDER_INDEX.md`

If that index exists, add the environment assets and their exact scene/node references. If it does not exist, follow the project's current documentation conventions and report the missing registry rather than creating a second competing system.

For each environment asset, include the replacement contract from Section 11.2.

Also document important room geometry separately or in the same existing index:

- Room boundary nodes.
- Solid prop collision nodes.
- Interaction areas.
- Entry/exit triggers.
- Spawn markers.
- The paired transition on the other side.

Never invent an exact node path in documentation. Record the path only after the node exists in the actual scene.

---

# 13. TECHNICAL IMPLEMENTATION RULES

- Inspect the actual project before editing; this document is not a substitute for source inspection.
- Reuse existing scenes, scripts, zones, TileMaps, and transition logic where they work.
- Do not create a new room manager, transition manager, environment manager, or global singleton merely to organize these rooms.
- Do not duplicate the existing zone/transition system.
- Do not rename working nodes solely for aesthetic consistency.
- Do not change unrelated scene paths.
- Do not modify Alex's player scene or controller.
- Do not change the existing living-room artwork or rebuild the existing room unless required by a verified integration issue.
- Do not remove the phone, door, computer, bed, or other gameplay interactions while removing `PlaceHolders`.
- Keep artwork separate from interaction logic and collision wherever practical.
- Keep object sprites independent when they require their own interaction, collision, depth ordering, or future animation.
- Use Y-sorting or the existing depth-ordering method where required by the actual project. Do not introduce a second sorting system.
- Preserve existing texture import settings unless a specific asset requires a verified correction.
- Use nearest filtering for pixel-art assets unless the established project convention says otherwise.
- Check image aspect ratios; do not distort artwork to force-fit a room.
- Do not create duplicate copies of the same runtime asset under multiple folders.
- Do not leave unused temporary room sprites or duplicate room backgrounds after migration.
- Avoid unnecessary per-pixel or overly complex collision geometry.
- Ensure all collision shapes are attached to valid physics/area nodes and use appropriate collision layers and masks.
- Preserve scene UIDs and resource references where possible. Let Godot update resource metadata through its normal import workflow rather than hand-editing generated import data unnecessarily.
- Do not edit `.import` files blindly. Inspect Godot's import settings and regenerate/import resources through the normal editor or headless import process when required.

If the current project architecture conflicts with an example in this document, the verified working project architecture takes priority. Explain any necessary deviation in the final report.

---

# 14. REQUIRED VERIFICATION

A scene that saves without syntax errors is not automatically a working environment. Verify the actual house navigation.

## 14.1 Asset verification

For every selected or generated image:

- Confirm the file exists at the recorded path.
- Confirm Godot imports it successfully.
- Confirm expected dimensions and transparency.
- Confirm nearest filtering or the correct project-specific filtering.
- Confirm it displays at the intended size and position.
- Confirm it looks coherent beside the living room and Alex's sprite.
- Confirm no unwanted stretching, blur, seams, or missing atlas regions.

## 14.2 Navigation verification

Test each available room connection in both directions:

- Living room to kitchen and back.
- Living room to upstairs/stairs and back.
- Stairs/upstairs hallway to downstairs and back.
- Upstairs hallway to bathroom and back.
- Upstairs hallway to Alex's bedroom and back.

For each connection, verify:

- The trigger activates only at the intended entrance.
- Alex spawns at the correct destination marker.
- The player is not placed inside an obstacle or outside the walkable area.
- The reverse transition works.
- The stairs visually match between floors.
- No route is on the wrong side of the room.
- There is no visible or functional teleport glitch.

## 14.3 Collision verification

Walk around every room and check:

- Alex cannot walk through solid furniture or walls.
- Alex can walk through all intended open floor areas.
- Furniture collision matches the ground footprint.
- Doorways and stair openings remain passable.
- Interaction areas remain reachable.
- Room edges do not allow accidental escape.
- There are no invisible collision walls or unexpectedly blocked routes.

## 14.4 Regression verification

Confirm that the environment work did not break:

- The exterior-to-living-room transition.
- The living-room exit door.
- The old-phone scene and phone event.
- The physical computer interaction anchor remains reachable and its existing reference is valid. This is an environment regression check only; do not test or modify the computer desktop/Secret Game subsystem here.
- The bed interaction/sleep anchor.
- Existing room time-of-day scripts and lighting resources (without changing their visual behaviour).
- Existing zone/spawn-point behaviour.
- Existing save/progression behaviour, if room changes touch it.

Confirm that `PlaceHolders` has been removed only after all required dependencies were migrated and tested.

## 14.5 Error checks

Run the project's appropriate Godot editor/import/headless checks and inspect the affected scenes in the editor/runtime when available. Check for:

- Parse errors.
- Missing resources.
- Invalid node paths.
- Invalid collision-shape ownership.
- Broken signals.
- Missing scripts.
- Orphaned or unused temporary assets.
- Runtime errors when entering/exiting rooms.

Report exactly which checks were actually run. Do not claim manual gameplay testing if only a headless parse/import check was performed.

---

# 15. IMPLEMENTATION ORDER FOR THE SEPARATE AUTHORIZED TASK

Use this order to avoid rework:

1. **Inspect:** Open `home.tscn`, its scripts/resources, all relevant room nodes, the current living-room texture, player scale, camera settings, and the source asset library.
2. **Map the current layout:** Record current room origins, temporary room footprints, transitions, markers, and collision shapes. Identify duplicate/legacy nodes.
3. **Audit assets:** Produce a concise selection list of suitable source images and extracted sprites. Identify missing room artwork.
4. **Prepare visual placeholders:** Use selected existing assets first. Generate/create only the missing visuals. Keep the rooms visually coherent and readable.
5. **Integrate rooms:** Complete the correct existing Kitchen, Bathroom, Bedroom, and Upstairs Hallway structures. Preserve the living room.
6. **Align geometry:** Adjust room bounds, object blocking, triggers, and spawn markers to the actual temporary artwork and intended room layout.
7. **Migrate functional nodes:** Move still-needed physical computer access, bed, interaction anchors, and other dependencies out of the obsolete `PlaceHolders` hierarchy. For the computer, migrate only the physical house-side access anchor; do not implement the computer subsystem.
8. **Remove obsolete grouping:** Delete `PlaceHolders` and remaining temporary proxy content only after references are migrated and verified.
9. **Test:** Verify all room transitions, stair alignment, collisions, and existing house interactions, including that the physical computer access anchor remains intact.
10. **Document and checkpoint:** Update the existing placeholder index and report exact paths, specifications, changed geometry, and test evidence. Save the completed environment state before any next subsystem begins.

Do not spend time polishing lighting or shaders in this sequence. That work is deliberately deferred until the user has completed all house environment artwork.

## 15.1 Handoff to the Computer subsystem — separate phase

After the Environment phase has passed its verification, the next subsystem in the intended production sequence is the Computer subsystem. Its specification is maintained separately at:

`C:\horror\Contiunous Of The Game\Computer\Readme.md`

The Computer README is the sole authority for implementation of the Windows XP desktop, monitor/screen presentation, CRT shader, applications, Secret Game, computer input handling, and computer progression. Do not reproduce or partially implement those features as part of this Environment task.

Before the Computer phase starts, confirm that:

- The Home scene loads without new errors.
- The obsolete `PlaceHolders` grouping has been removed safely.
- The physical computer interaction anchor still works from the house.
- The environment's room transitions and collisions pass the required checks.
- The environment changes are saved and documented.

Then stop and report the Environment checkpoint. The Computer phase may begin only when a separate implementation request explicitly authorizes it (or when a single orchestration prompt explicitly authorizes both phases in sequence). If execution limits interrupt work, stop at the last safe checkpoint; do not rush into the next phase or leave half-applied changes.

---

# 16. REQUIRED IMPLEMENTATION REPORT

When a separate task authorizes implementation, provide a concise, evidence-based report containing:

1. **Scope completed:** Which rooms and environment systems were completed; what was deferred.
2. **Source assets selected:** Exact source paths and which assets/regions were used. Identify any generated artwork separately.
3. **New runtime assets:** Exact filenames, project paths, dimensions, scales, filtering, and room/node placement.
4. **Scene changes:** Exact scene paths and nodes created, modified, moved, renamed, or deleted.
5. **Geometry changes:** Room boundary, furniture collision, transition trigger, spawn marker, and stair-location changes, with reasons.
6. **Placeholder migration:** Which children/dependencies were migrated out of `PlaceHolders`, how references were updated, and confirmation that the obsolete parent was removed.
7. **Documentation:** Placeholder index entries added or updated.
8. **Testing:** Exact Godot checks and in-game navigation/collision tests performed, with results.
9. **Outstanding issues:** Missing assets, uncertain node purposes, or checks that still require manual validation.
10. **Scope protection:** Confirm that lighting/shaders, Alex, UI, inventory, visitors, the computer interface/Secret Game, audio, cutscenes, and unrelated systems were not modified. The only permitted computer-related environment change is preservation/migration of the physical house-side computer interaction anchor; report that exact change separately.
11. **Phase checkpoint:** State whether the Environment phase is fully verified and ready for the separately authorized Computer phase. Do not claim or begin Computer work in this report.

Do not claim a room is finished if it has only a background sprite and untested placeholder collision. Do not claim transitions work if only their markers were created.

---

# 17. FINAL ENVIRONMENT PRODUCTION RULE

**Build the house's functional environment foundation now. Do not wait for final room artwork, and do not turn this task into a graphics-polish project.**

Use the user's existing Home scene and temporary nodes as a map of intended room placement and navigation. Inspect the supplied asset library, select only suitable art, and create visually coherent temporary room artwork where necessary. Make room boundaries, object collision, interaction areas, and transitions work with the current placeholders while keeping them easy to adjust when the user supplies final images.

The `PlaceHolders` grouping is temporary scaffolding. Migrate any still-needed gameplay nodes and references, including the physical computer access anchor and bed-related functionality, then remove that grouping completely.

The stairs and room connections must make physical sense. The player should never feel that the house layout is inconsistent or that a transition sends them to the wrong side of a room.

Do not implement lighting or shadow upgrades until every house environment has its final artwork and the user explicitly authorizes that graphics pass.

Do not implement the Windows XP desktop or Secret Game during this environment phase. Preserve only the physical computer interaction anchor required by the house. After the environment phase is complete, saved, and verified, the separate Computer phase can be started under `C:\horror\Contiunous Of The Game\Computer\Readme.md` when explicitly authorized.

A placeholder is allowed to remain in the finished game if it looks good enough. Its purpose is to keep development moving without forcing the user to finish artwork before gameplay can progress.

**THE VEIL — A world with no familiar answers.**
