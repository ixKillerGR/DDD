# THE VEIL — Inventory and Item System

**Project:** THE VEIL  
**Godot project:** `C:\horror`  
**Specification folder:** `C:\horror\Contiunous Of The Game\Inventory And Items\`  
**This document:** `C:\horror\Contiunous Of The Game\Inventory And Items\Readme.md`  
**Existing inventory data script:** `C:\horror\scripts\Global\GameData\InventoryData.gd`  
**Inventory artwork:** `C:\horror\Assets\Textures\UI\Screens\Inventory\Inventory_horizontal.png`  
**Paper inspection reference:** `C:\horror\Contiunous Of The Game\Inventory And Items\Paper_Reference_1.png`  
**Two Brothers picture assets:** `C:\horror\Assets\Items\Pictures\Two Brothers\`  

**DOCUMENT STATUS: INVENTORY AND ITEM IMPLEMENTATION SPECIFICATION — NOT STANDALONE AUTHORIZATION TO MODIFY THE PROJECT**

This document defines the intended inventory, item pickup, item inspection, item discard, item placement, and inventory-persistence behaviour for THE VEIL. It is the authoritative reference for a separately authorized inventory implementation task. Reading this document does not authorize unrelated project modifications or a general project refactor.

The implementation must integrate with the actual project architecture. Inspect the current files and runtime behaviour before editing. This specification describes the required result; it does not prove that a particular node, script, autoload, save API, or input binding currently exists.

---

# 1. THE ACTUAL GOAL

Build a reliable, data-driven inventory and item foundation that can be expanded as THE VEIL develops.

The first implementation must provide:

- A bottom-screen inventory strip using the user's existing 13-slot artwork.
- An initially empty inventory when a genuinely new game starts.
- A smooth slide-up / slide-down animation toggled by **E**.
- World items placed deliberately at fixed, authored positions in the existing Home environments. Do not randomize their locations in this phase.
- Approximately **10 initial story-appropriate placeholder items** that can be collected.
- A separate world sprite and inventory sprite for each item.
- A proper inspection presentation for readable documents and high-quality pictures.
- A right-click slot menu containing **View** and **Discard**.
- One reusable pickup particle effect.
- Reliable saving and loading of inventory contents and item collection state, integrated with the project's existing save system.
- Clear asset IDs, item IDs, placement IDs, and documentation so the user can replace placeholder art and text without rebuilding the system.

This is a playable foundation, not a final content pass. The first ten items and their written contents are editable placeholders. They must fit the established story atmosphere without inventing major story canon.

## 1.1 What “equip” means in this phase

The immediate item workflow is **find → interact/pick up → add to inventory → view or discard**.

Do not invent an equipment screen, weapon system, crafting system, item-combination system, consumable-use system, or quick-use hotkeys. The phrase “equip the item” in this specification refers to collecting an item into the inventory unless an existing project feature clearly establishes a different meaning.

---

# 2. STRICT SCOPE BOUNDARIES

## 2.1 Work included in this inventory task

- Inspect the existing inventory data script and integrate with it.
- Inspect the project's save/load implementation and use its established persistence pathway.
- Inspect the current input map and player interaction architecture.
- Implement the inventory UI and its open/close animation.
- Implement the 13 inventory slots and their item presentation.
- Implement item definitions and stable item identity.
- Implement reusable world-item pickup behaviour.
- Implement the requested View and Discard slot actions.
- Implement the document and picture inspection presentation.
- Implement fixed world-item placements in valid, reachable Home locations.
- Create approximately ten initial placeholder item assets and content definitions.
- Implement the single reusable pickup particle effect.
- Integrate item acquisition and discard with the existing save/load system.
- Verify the relevant behaviours and document the exact implementation.

## 2.2 Explicitly out of scope

Do not use this task to redesign or rebuild:

- Alex's player controller, movement, animation, sprite, or camera.
- The entire Home scene, room artwork, room plan, or environment architecture.
- The separate Environment implementation task or its room-art replacement workflow.
- The visitor system, visitor roster, or Imposter logic.
- The computer interface, Windows XP desktop, applications, or Secret Game.
- The old-phone event, door events, cutscenes, dialogue, endings, or story progression.
- The day/night system, lighting, shaders, shadows, or audio architecture.
- The settings menu, objective system, or unrelated HUD components.
- A new global save manager, inventory manager, item manager, event bus, or other singleton unless inspection proves a narrowly scoped addition is unavoidable.
- Random item placement. That is a later feature, not part of this implementation.
- Any unrelated cleanup, renaming, refactoring, or deletion.

Do not change the existing save format or schema casually. The inventory must integrate with the current save architecture and its migration policy.

If an existing system blocks an inventory requirement, report the exact dependency and make only the smallest directly related compatibility change. Do not treat a dependency as permission for a broad rewrite.

---

# 3. INSPECT THE ACTUAL PROJECT BEFORE EDITING

The supplied `home.tscn` excerpt and user descriptions are context, not a complete project audit. Inspect the real files and current scene hierarchy.

At minimum, inspect:

1. `project.godot`, including viewport size, stretch settings, input actions, autoloads, and texture-filter conventions.
2. `scripts/Global/GameData/InventoryData.gd` in full.
3. The existing save/load owner, current save schema/version, serialization format, backup behaviour, migration code, and save-call conventions.
4. `GameState.gd` and any other state owner used by inventory, if present.
5. The player scene and controller only as needed to understand interaction and input routing. Do not modify the player controller as part of this task.
6. The existing interaction components and at least one working interactable scene/script. Reuse the current interaction system for world pickups.
7. The actual main HUD/UI hierarchy and existing modal UI conventions.
8. `scenes/Environments/Home/home.tscn` and the currently active room/environment nodes.
9. The current inventory PNG and its import settings.
10. `Paper_Reference_1.png` and the existing image assets in the `Two Brothers` folder, if present.
11. Existing resource, scene, script, and asset naming conventions.
12. Any current placeholder index or development documentation that is intended to track replaceable visuals.

Do not make assumptions about `InventoryData.gd` based on its filename. Determine whether it is an autoload, a data object, a resource, a static helper, or something else. Preserve its working public API and existing responsibilities wherever practical.

## 3.1 The existing inventory data file is the starting point

The existing file is:

`res://scripts/Global/GameData/InventoryData.gd`

It must be inspected and extended rather than blindly replaced. Do not create a competing inventory state owner if this file already owns that responsibility.

If it is currently unused or incomplete, integrate it using the project's established global-state conventions. Do not automatically register another autoload; first inspect the existing autoload list and current ownership model.

## 3.2 Existing project architecture takes priority

Examples in this document are implementation guidance, not permission to create duplicate systems. If the project already has a suitable item resource, UI scene, save transaction, interaction component, or visual-effects convention, reuse it.

Prefer a small number of understandable components over a manager-heavy architecture. A reusable `WorldItem` scene and a focused inventory UI are reasonable; a new framework of managers is not justified for ten static items.

---

# 4. INVENTORY ARTWORK AND VISUAL PRESENTATION

## 4.1 Existing inventory strip — preserve it

The supplied reference is the existing horizontal inventory image:

`res://Assets/Textures/UI/Screens/Inventory/Inventory_horizontal.png`

The uploaded preview was inspected and measures **1920 × 163 px**. Its visible design is:

- One full-width, flat dark-grey panel.
- **13** equal square empty slots in one horizontal row.
- Approximately **125 × 125 px** per slot.
- Approximately **19 px** vertical margin at the top and bottom.
- Approximately **19 px** horizontal spacing between slots.
- Approximate panel colour: `#303030`.
- Approximate slot colour: `#212121`.
- No visible borders, rounded corners, text, item icons, numbers, gradients, shadows, or decorative textures.

The measured slot start positions in the 1920 px reference are approximately:

`27, 171, 315, 459, 603, 747, 891, 1035, 1179, 1323, 1467, 1611, 1755`

Each slot is approximately 125 px wide. The image has a small left/right margin asymmetry; do not crop or redraw it merely to make those margins mathematically equal.

**Use this artwork as the panel background. Do not recreate it with a new theme or replace it with a different hotbar design.** Confirm that the actual project PNG matches the supplied preview before setting layout assumptions. The file in the project is authoritative if it differs from the uploaded preview; report any mismatch.

## 4.2 Layout and anchoring

- Display the inventory at the bottom of the game viewport, horizontally centred according to the existing UI/viewport rules.
- At the project's 1920 × 1080 reference resolution, preserve the supplied artwork's natural dimensions where possible.
- Respect the existing stretch and scaling configuration for other resolutions. Do not hard-code a layout that only works in one window size if the project already supports resizing or scaling.
- Use a `CanvasLayer` or the project's equivalent screen-space UI layer so the inventory does not move with the world camera and is not darkened by environment lighting.
- Keep item icons inside their slot bounds with deliberate inner padding. Do not let icons overlap adjacent slots.
- Keep the image and pixel-art item icons crisp. Inspect the existing texture filter settings; use nearest-neighbour filtering for pixel-art textures where consistent with the project.
- Do not introduce blurred fractional-pixel movement or non-integer resampling into pixel-art item icons. UI animation may move the full panel smoothly, but its final resting position and icon rendering must remain clean.

## 4.3 Slot contents

A slot may contain:

- The item's inventory sprite.
- A quantity indicator only when a stackable item actually requires it.
- A subtle, coherent hover/focus presentation when the player points at or navigates to the slot.

The initial 13-slot image contains no numbers or selection highlight. Do not permanently bake hotkey numbers or decorative borders into the source image. Do not add number keys, drag-and-drop, quick-use, or item-use behaviour unless the current project already requires it and it can be preserved without expanding this scope.

The first 10 items should be unique, non-stackable documents or picture-type objects. The data model may support future stackable items, but stack behaviour is not required for the initial content.

---

# 5. INVENTORY OPEN/CLOSE BEHAVIOUR

## 5.1 Initial state

- When a new game begins, all 13 slots are empty.
- The inventory strip begins hidden below the bottom edge of the viewport.
- The inventory must not contain test items, sample items, or automatically granted documents in a new game.
- World items are collected during play; they are not silently placed in the inventory at game start.
- Loading an existing save restores its actual inventory and collection state.

Do not confuse starting a new game with loading a saved game. The new-game reset must clear inventory state and collected-placement state through the existing save/game-state reset pathway.

## 5.2 E key

Pressing **E** toggles the inventory open or closed during normal gameplay.

Before implementing this, inspect the actual InputMap and interaction routing. The project may already use E for `Interact`. Do not allow a single key press to both open the inventory and activate a door, phone, or item interaction on the same frame.

Use one deliberate input-routing rule consistent with the existing project. If E currently serves as the contextual interaction key, give the active interaction system and inventory toggle an explicit, mutually exclusive priority rule. For example, an eligible contextual interaction may consume E; otherwise E toggles the inventory. Do not create two independent `_input` handlers that both react to E. Record the final input precedence in the implementation report.

The user-facing requirement remains that E opens and closes the inventory during ordinary gameplay when no higher-priority contextual interaction is being performed.

## 5.3 Animation

Opening:

1. The panel starts just below the viewport, hidden from view.
2. It slides upward into its final bottom-screen position.
3. Use a smooth, polished easing curve rather than a sudden visibility toggle.

Closing:

1. The panel slides down and out of the viewport.
2. It becomes hidden after the closing animation completes.

Use a short, responsive animation as a starting point (approximately 0.25–0.35 seconds), then tune it against the game's actual frame rate and UI feel. A cubic or similarly smooth ease-out/ease-in curve is appropriate. Do not make the animation slow enough to interfere with ordinary interaction.

Technical requirements:

- Use one controlled animation/tween owner for the panel.
- If the player presses E while the panel is moving, safely reverse or finish the current tween. Never start overlapping tweens that fight over the panel position.
- Track the open/closed/transitioning state explicitly.
- Do not accept slot clicks or context-menu input while the panel is fully hidden or not yet interactive.
- Ensure the panel cannot become stranded halfway off-screen after focus loss, scene change, or rapid repeated input.
- Respect the project's reduced-motion or UI animation settings if such a setting already exists.

## 5.4 Gameplay input and pause behaviour

Do not create a new global pause architecture for this feature. Inspect the project's existing modal UI convention and follow it.

At minimum, while the inventory UI is receiving pointer or keyboard input:

- UI input must not leak into player movement or world interactions.
- The player must not accidentally pick up an item or operate a door while trying to click a slot.
- E must close the inventory rather than also activating an in-world interaction.
- The inventory must close or be safely hidden when an incompatible modal interface, scene transition, or game-state change takes control.

Do not silently change the game's day/night progression or global simulation pause rules. If the current project pauses gameplay for equivalent modal UI, follow that behaviour; otherwise keep the inventory's behaviour consistent with existing HUD conventions and report it.

---

# 6. INVENTORY DATA MODEL

The inventory must be data-driven. UI nodes must display state; they must not become the authoritative storage of item ownership.

## 6.1 Stable identity

Keep these concepts separate:

- **Item definition ID:** identifies the type of item, such as `two_brothers_photo`.
- **Item instance ID:** identifies one acquired instance of that item.
- **World placement ID:** identifies one authored world pickup location, such as `home_living_room_newspaper_01`.
- **Slot index:** identifies the inventory position, from 0 through 12 in the current layout.

Use stable, lowercase, descriptive IDs. Do not use display names, translated text, node instance IDs, runtime memory addresses, or scene-tree order as persistent identity.

A world placement ID must remain stable if its sprite, position, or display name changes. This is how the save system knows that a particular authored pickup has already been collected.

## 6.2 Item definition versus acquired item instance

An item definition describes shared, mostly immutable content:

- Stable item ID.
- Display name.
- Item category/type (at minimum document or picture for the initial set).
- World sprite resource.
- Inventory sprite resource.
- Inspection presentation type.
- Inspection image resource, when the item is a picture.
- Inspection document ID or text data, when the item is readable text.
- Stackability and maximum stack size for future compatibility.
- Optional short description, only if used by the current UI.

An acquired item instance stores mutable ownership data:

- Stable instance ID.
- Item definition ID.
- Quantity, normally 1 for the initial items.
- Any genuinely necessary instance-specific state.

Do not duplicate all static item-definition fields in every save record. Save references by stable ID and resolve the definition through the project's item catalogue/resource conventions.

Use Godot `Resource` definitions, a small existing catalogue pattern, or the project's established data convention. Do not create several competing item databases. A custom `ItemDefinition` Resource is acceptable only if it fits the current architecture and provides a meaningful benefit.

## 6.3 Slot capacity

The current capacity is **13 slots**. This is intentional, not a mistake.

- Store the capacity in one authoritative configuration/constant or the existing inventory data owner.
- Do not scatter the number 13 through unrelated scripts.
- Keep the UI artwork, data model, and validation code consistent with the same capacity.
- Make a future capacity adjustment possible without rewriting the inventory system.
- Do not silently delete items if capacity is changed in a later update. Any valid items that do not fit must be preserved in a safe overflow/recovery representation or handled by a deliberate migration rule.

The initial 10 unique items fit in the 13 available slots. Empty slots remain genuinely empty.

## 6.4 Data operations

The inventory data owner should expose clear, validated operations appropriate to the existing project, such as:

- Try to add an item and report success/failure.
- Check whether a free slot exists.
- Read a slot safely.
- Remove/discard an item from a specified slot.
- Resolve an item definition by ID.
- Serialize the inventory state.
- Validate and restore inventory state.
- Reset inventory for a new game.

Do not allow the UI to directly edit internal arrays/dictionaries without validation. Do not use display text as an identifier.

An add operation must fail cleanly when the inventory is full. It must not overwrite the last slot, discard an existing item, or destroy the world pickup. A failed add leaves the world item in place and gives the player concise feedback.

---

# 7. WORLD ITEMS AND PICKUP INTERACTION

## 7.1 Reusable world item

Create or adapt one reusable world-item scene that can represent the initial ten items through item-definition data.

The scene should use the existing project conventions. A common arrangement may include:

- A valid `Area2D` root or another suitable existing interaction-object root.
- A `Sprite2D` for the world representation.
- A valid `CollisionShape2D` under its physics/area owner.
- The existing interaction component or prompt integration.
- A small script or component that holds the item definition ID and world placement ID.

This is an example, not a requirement to duplicate an existing interaction architecture. Inspect the current `InteractingComponents` scene and a working interactable first. Reuse its detection, prompts, collision layers, and interaction signal conventions wherever possible.

Do not attach a `CollisionShape2D` directly beneath an ordinary `Node2D` and assume that it provides physics detection. Collision shapes need a valid collision-object owner. Inspect collision layers and masks so the pickup is detected by the player but does not block movement unless there is an intentional physical reason.

## 7.2 Pickup flow

The pickup operation must behave as one logical transaction:

1. The player enters the valid interaction range.
2. The existing interaction system displays its normal pickup prompt.
3. The player activates the existing interaction action.
4. The world item asks the inventory data owner to add its item instance.
5. The inventory verifies capacity and validates the item ID.
6. If the add fails, the world item remains active and visible.
7. If the add succeeds, the collected placement is recorded in persistent game state.
8. The pickup effect plays at the world item's location.
9. The world item is removed/hidden only after successful acquisition has been committed to the in-memory authoritative state and included in the next safe save snapshot.
10. The UI refreshes from the inventory data model.

The exact implementation order may follow the existing save system, but it must prevent item duplication or loss. Inventory ownership and the collected-world-placement ledger must be saved in the same consistent snapshot.

Do not destroy the node first and attempt to add the item afterwards. Do not visually remove an item if the inventory rejected the pickup.

## 7.3 Full inventory behaviour

When all 13 slots are occupied:

- The player cannot collect another item.
- The world item stays in exactly the same position.
- Existing inventory contents remain unchanged.
- Display a brief, restrained message such as `Inventory full` using the project's existing feedback/UI convention.
- Do not force-discard an item or silently expand the inventory.

## 7.4 Collection persistence and duplicate prevention

Each authored placement has a unique stable placement ID.

On loading a save:

- If the placement ID is in the collected-placement ledger, do not spawn/show that original world pickup again.
- If the placement ID is not collected, the world pickup is available.
- Loading the same save multiple times must not add duplicate inventory instances.
- A collected item that was later discarded remains collected in the world; it does not respawn unless a future, explicit gameplay rule says otherwise.

Do not use the world node's current scene-tree index as a saved identifier.

---

# 8. ITEM PLACEMENT IN THE HOME ENVIRONMENTS

The user has not authored the final item `Marker2D` locations. Codex must create the initial fixed placements by inspecting the actual Home scene and its visible environment artwork.

**The first implementation uses deliberately chosen fixed locations. Do not randomize them.**

## 8.1 Placement requirements

Every pickup must:

- Be inside an environment that is actually part of the current playable Home scene.
- Be on a visible, plausible floor or furniture surface where a ground item can reasonably rest.
- Be reachable by Alex using the current movement and collision setup.
- Be outside walls and solid furniture collision.
- Be outside invalid/off-map areas and unfinished placeholder space that is not currently reachable gameplay.
- Be visible enough for the player to recognise and approach.
- Have a sensible interaction radius that does not overlap unrelated interactables.
- Have a valid collision/interaction owner.
- Be placed so its sprite does not obscure a door, phone, computer, bed, transition marker, or other important interactable.

Use the actual art and runtime scale, not guesses based only on raw texture coordinates.

## 8.2 Room bounds are not automatically walkable-floor proof

Inspect the parent and purpose of every relevant `CollisionShape2D` before using it as a placement boundary.

A large shape may be an `Area2D` detection region, a camera/zone region, a room footprint, or a solid physics body. These are not interchangeable. A `CollisionShape2D` beneath a plain `Node2D` may not participate in physics at all.

Do not assume that a point is safe merely because it lies inside a large rectangle. Check the actual room artwork, player-accessible floor, wall shapes, furniture blocking, collision layers/masks, and room transitions.

The player's valid walkable area is determined by the real environment and its working collisions, not by filling the room with one large solid collision shape.

## 8.3 Existing temporary room nodes

The provided Home scene contains provisional room groups and temporary environment nodes. The separate environment specification may later migrate or remove the old `PlaceHolders` hierarchy.

Therefore:

- Do not parent new item placements beneath an obsolete `PlaceHolders` grouping.
- Do not attach item data to temporary environment art nodes that are expected to be removed.
- Place items under the actual permanent room/environment structure identified during inspection.
- If a room is not yet a real, reachable environment, do not put an item there merely because a large provisional collision shape exists.
- Prefer the currently playable, visually valid Home locations. If the current build only has one fully implemented room, place the initial pickups in valid positions there rather than pretending unfinished rooms are ready.
- Keep room-specific placement IDs stable so items can be moved later without changing their identity.

The user explicitly permits Codex to choose the initial positions. Codex must record those positions and the parent node paths in its report so the user can move them later.

## 8.4 Placement representation

Use explicit, named, hand-authored placements. A `Marker2D` per item is a good option when it fits the current scene structure because it makes later manual repositioning straightforward.

Use descriptive names such as `ItemSpawn_Newspaper`, `ItemSpawn_TwoBrothersPhoto`, and so on. Keep the item definition ID and stable placement ID separate from the Marker2D node name.

A small scene-local grouping such as `Items/SpawnPoints` or the project's existing equivalent is acceptable. Do not add a global spawn manager for ten fixed items.

Do not build future randomization now. Keep the placement data easy to edit later, but do not add random seeds, weighted selection, per-save random position generation, or random respawn behaviour.

---

# 9. ITEM REPRESENTATIONS — THREE DISTINCT PRESENTATION STATES

Every initial item must have three conceptually separate representations.

## 9.1 World representation

This is the sprite visible in the environment before pickup.

- It must fit the room's existing 3/4 top-down presentation and pixel-art style.
- It must be legible at normal gameplay scale.
- It must have a sensible ground footprint and pivot/offset.
- It must not contain legible document paragraphs. Newspapers, letters, photographs, and similar papers may show small lines, blocks, or scribbles at world scale.
- It must not be a blank icon or an untextured programmer-art rectangle.
- It should be visually coherent with the existing `Room.png` and Alex's in-game sprite.

## 9.2 Inventory representation

This is a separate sprite used inside the inventory slot after pickup.

- Do not assume the world sprite is automatically the correct inventory icon.
- It should be composed for the square slot, with transparent padding where necessary.
- It must be recognisable at the actual displayed size.
- Paper/document items can use a clean pixel-art miniature with scribble-like marks rather than attempting to show readable text.
- Keep its centre, scale, and silhouette consistent across the inventory.
- Do not bake quantity numbers, names, slot borders, or hover states into the image.

## 9.3 Inspection representation

The inspection view depends on the item type:

**Picture item:** show the separate high-quality image resource, not the small pixel-art inventory sprite.

**Text/document item:** show an actual readable document layout with the item's unique text content. Do not enlarge the tiny scribbles from the world/inventory sprite and pretend that they are readable.

The inspected presentation should make the distinction between the small collectible object and the information revealed by examining it clear.

---

# 10. TWO BROTHERS PICTURE ITEM

The Two Brothers picture is the first explicitly defined high-quality picture inspection example.

The requested asset folder is:

`C:\horror\Assets\Items\Pictures\Two Brothers\`

Use these logical asset roles:

| Role | Filename | Purpose |
|---|---|---|
| World sprite | `Two_Brothers_World.png` | Small pixel-art photograph visible in the environment before pickup |
| Inventory sprite | `Two_Brothers_Item.png` | Separate pixel-art inventory icon after pickup |
| High-quality inspection image | `Two_Brothers_Item_Full.png` | Full-resolution picture shown when the player selects View |

The user explicitly specified `Two_Brothers_Item.png` for the pixel-art item representation and `Two_Brothers_Item_Full.png` for the actual higher-quality picture. The additional `Two_Brothers_World.png` separates the environment representation from the inventory representation as requested.

If the user has already supplied any of these assets, inspect and reuse the suitable file. Do not overwrite source art or silently replace a suitable existing image. If a required asset is missing, create a coherent placeholder asset and record its origin/status.

The high-quality image must be visibly clearer than the pixelated inventory sprite. It must not simply be the same low-resolution sprite enlarged with nearest-neighbour filtering.

The image content must respect the existing story information. Do not invent additional family members, definitive events, dates, or an explanation that the user has not established. The picture is a visual story object, not permission to rewrite the family backstory.

---

# 11. DOCUMENT AND NEWSPAPER INSPECTION

## 11.1 Reference image

Inspect this file before implementing the document viewer:

`C:\horror\Contiunous Of The Game\Inventory And Items\Paper_Reference_1.png`

Use it as the visual reference for the way a paper, newspaper, note, or similar item is presented during inspection. Match its relevant composition, paper treatment, margins, and general presentation while keeping the result coherent with THE VEIL.

Do not simply display the reference image as the viewer background unless it is explicitly intended to be the actual in-game paper. It is a design reference.

## 11.2 World and inventory appearance

At normal gameplay and inventory scale, written content should not be readable. The sprite should show small lines, blocks, folds, stains, or scribble-like marks appropriate to the paper item.

Do not try to render the full article or paragraph into a tiny pixel sprite. This would be visually noisy and unreadable.

## 11.3 Inspection appearance

When the player chooses **View** on a document:

- Hide the inventory strip and ordinary HUD elements that would compete with the document.
- Display the document in a dedicated inspection presentation.
- Use a dark overlay behind it, similar in function to the item inspection presentation in Resident Evil.
- Present the paper at a readable size with appropriate margins.
- Render actual text using Godot UI text controls, not text baked into a low-resolution pixel sprite.
- Use a distinct content record for each document ID.
- Preserve readable line spacing, headline hierarchy, and paragraph layout.
- Keep the document within the viewport at different supported window sizes.
- If a document is longer than the available reading area, use an appropriate scrollable reading region rather than clipping text.

The inspection screen must show the specific item's own content. It must not display the same generic text for every note.

## 11.4 Content ownership

Store document content in the item's data definition or the project's existing content-data pattern. Do not hard-code all text inside the viewer UI script.

The viewer should receive an item/document ID or resolved data object and render that content. This keeps writing editable without changing the UI code.

Use the project's supported font and text-rendering conventions. Do not introduce a random font family, decorative type treatment, or a different art direction without checking existing UI assets.

---

# 12. ITEM INSPECTION MODE

Inspection is a focused, modal presentation, not another inventory panel.

When the player selects **View**:

1. Confirm the selected slot contains a valid item.
2. Resolve its item definition.
3. Close/hide the inventory panel without deleting or changing the item.
4. Hide the normal HUD and any conflicting interaction prompt.
5. Display a dark overlay covering the viewport.
6. Display the correct picture or document inspection content in the centre/safe reading area.
7. Block player movement and world interaction while inspection is active.
8. Keep the item in its original inventory slot.

Closing inspection:

- Escape closes the inspection view.
- A clear existing-style close control may be provided if consistent with the game's UI.
- Do not let the close input also activate a world interaction.
- Restore the normal HUD and gameplay input state cleanly.
- Do not automatically reopen the inventory unless that is already the established UI convention; the safe default is to return to normal gameplay with the inventory closed.

The inspection view must be safe when opened and closed repeatedly. It must not leave the HUD hidden, input locked, a dark overlay visible, or the player unable to move after it closes.

Do not create separate inspection managers for pictures and documents. A focused inspection UI can select its presentation based on the item definition's inspection type.

---

# 13. RIGHT-CLICK SLOT MENU — VIEW AND DISCARD

Right-clicking an **occupied** inventory slot opens a small contextual menu with exactly these primary actions:

- **View**
- **Discard**

The menu must be visually consistent with the existing THE VEIL UI rather than a default unstyled debug menu.

## 13.1 Context-menu behaviour

- Right-click an occupied slot to open its menu.
- Right-click an empty slot: do nothing; do not show actions for a nonexistent item.
- Place the menu near the clicked slot, but clamp it inside the viewport.
- Do not allow the menu to open partly off-screen at the left or right edges.
- Clicking outside the menu closes it.
- Escape closes it.
- Reopening the menu on another slot must update the selected slot reference correctly.
- The menu must not act on a stale slot index after the inventory changes.
- Only one context menu may be open at once.

## 13.2 View action

Selecting View opens the inspection mode defined in Section 12. The item remains in the same slot and is not consumed.

## 13.3 Discard action

Discard is destructive: the selected item is removed from the inventory and is not automatically placed back into the world.

To prevent accidental permanent loss, choosing Discard should first present a small confirmation step using the existing dialogue/confirmation UI convention if one exists. The confirmation must identify the item and provide Cancel/Confirm. Do not remove the item before the player confirms.

On confirmation:

1. Validate that the selected slot still contains the intended item instance.
2. Remove only that instance from the inventory data model.
3. Mark the inventory state dirty and persist the change through the existing save system.
4. Refresh the affected slot.
5. Close the menu/confirmation UI.

On cancellation, leave the inventory unchanged.

Do not discard by slot index alone if the underlying item instance has changed since the context menu opened. Capture/validate the instance ID so the wrong item can never be removed by a stale menu callback.

A discarded item does not clear its original world placement from the collected ledger. This prevents the same original pickup from reappearing after a reload.

---

# 14. PICKUP VISUAL EFFECT

Create one reusable, attractive pickup effect for the initial implementation.

The user wants a visible particle effect when an item is collected. The initial version uses **one shared effect style** for all ten items. Later, individual items may receive their own effects, colours, density, angle, or behaviour.

Requirements:

- Play the effect at the world item's pickup position.
- Trigger it only after a successful inventory acquisition.
- Do not play it if the inventory is full or the add operation fails.
- Keep it brief and visually readable at the current camera scale.
- Match the game's restrained pixel-art presentation; avoid a large modern fantasy loot explosion.
- Use a modest particle count and short lifetime.
- Do not allocate a large particle system for every item while idle.
- Ensure the effect cleans itself up after completion.
- Avoid adding a new global particle/effect manager for this single effect.
- Use CPUParticles2D, GPUParticles2D, or the current project effect convention only after checking platform and visual requirements.

A small burst, glint, or a few rising particles is enough. The purpose is to confirm successful pickup, not to distract from the atmosphere.

The effect must be visually distinct from an item being discarded. Do not play the pickup effect when the player views or discards an inventory item.

---

# 15. INITIAL ITEM SET — APPROXIMATELY TEN PLACEHOLDERS

Create **10 initial item definitions**. They are temporary story/content placeholders and can be rewritten, replaced, moved, or removed later.

Use unique stable IDs. The following set is the recommended first pass; adapt only where a supplied existing asset or the actual scene makes a better equivalent obvious. Do not use it to establish new story canon.

| # | Stable item ID | Display name | Type | Inspection content / purpose |
|---:|---|---|---|---|
| 1 | `two_brothers_photo` | Two Brothers | Picture | The high-quality family photograph. Use `Two_Brothers_Item_Full.png` for inspection. Preserve the established two-brother visual concept; do not add unsupported backstory. |
| 2 | `newspaper_sunless_report` | Newspaper | Document | A short local newspaper clipping about the continuing absence of the sun. Keep it consistent with the opening premise and avoid inventing a definitive scientific explanation. |
| 3 | `weather_office_notice` | Weather Notice | Document | A formal, ordinary-looking weather or public notice that reflects the strange conditions without explaining the mystery. |
| 4 | `household_note_phone` | Household Note | Document | A brief everyday household note. Its wording should sound like a real person wrote it, not a generic horror monologue. |
| 5 | `electricity_statement` | Electricity Statement | Document | A mundane household statement or bill. Use fictional placeholder details only; do not use real personal information. |
| 6 | `folded_letter` | Folded Letter | Document | A personal, incomplete letter with restrained emotional ambiguity. Do not reveal the brother twist or establish who wrote it unless the existing project canon already confirms that. |
| 7 | `calendar_page` | Calendar Page | Document | A marked calendar page with a few handwritten marks. Avoid imposing a canonical date or changing the game's established day progression. |
| 8 | `shopping_receipt` | Shopping Receipt | Document | An ordinary receipt with believable household purchases and a unique readable layout. |
| 9 | `local_notice_clipping` | Local Notice | Document | A small clipped public notice that suits the setting. Keep its factual claims vague and non-canonical. |
| 10 | `handwritten_reminder` | Handwritten Reminder | Document | A short reminder in a distinct human voice. It may create unease through an ordinary inconsistency, but must not introduce a new major plot event. |

## 15.1 Writing and story constraints

- These ten pieces of content are placeholders, not locked story canon.
- Keep the atmosphere quiet, ordinary, uneasy, and specific to THE VEIL.
- Avoid exaggerated horror writing, generic ominous phrases, artificial exposition, and over-explaining the mystery.
- Do not reveal the identity or nature of an Imposter through an item unless the approved story already establishes that clue.
- Do not add new named characters, family members, deaths, exact dates, or relationships without evidence in the current project.
- Do not contradict the established sun-disappearance premise, Alex's family context, or the open-ended story direction.
- Each document ID must have its own title and actual readable body. Do not make ten IDs that all render the same sample paragraph.
- Use fictional addresses, account references, and names where required. Do not put real personal information into props.

The user will edit these texts later. Keep the content data separate from the viewer implementation.

## 15.2 Placement preferences

Choose the final positions by inspecting the current scene and artwork. The following are thematic placement preferences, not fixed coordinate instructions:

- The Two Brothers picture belongs somewhere plausible in Alex's home, preferably a personal area or a surface where a photograph would naturally be kept.
- The newspaper should be on a visible, accessible household surface.
- The household note may be near the phone or another believable message location, but must not overlap the phone interaction area.
- The electricity statement and reminder may be near a desk or household paperwork area, but must not block the computer interaction.
- The folded letter and calendar page should be placed only where the current room layout supports them.
- The receipt and weather notice should be placed on plausible accessible surfaces.

These are not instructions to put all ten items on one table. Distribute them sensibly across the genuinely implemented Home spaces. If a room is currently only an inaccessible placeholder, do not place an item there just to achieve an even room distribution.

---

# 16. ASSET CREATION AND ORGANIZATION

## 16.1 Inspect before creating

Inspect the existing asset folders and project conventions before adding any files. Reuse an existing suitable asset when possible. Do not overwrite or reorganize the user's source assets.

The first ten items need suitable world and inventory representations. The Two Brothers photograph additionally needs its high-quality inspection image. Documents need a paper/document inspection presentation with their text stored separately.

If suitable art does not exist, create attractive, coherent placeholders using the art-production tools actually available to the implementation agent. Do not leave blank textures, transparent stand-ins, unlabelled coloured squares, or crude programmer-art icons when a usable temporary design can reasonably be produced.

A placeholder is replaceable, not automatically ugly or unfinished. It may remain in the final game if the user likes it.

## 16.2 Visual compatibility

Check every new visual against:

- `Room.png` and the current Home environment art.
- Alex's current in-game sprite and its actual display scale.
- The project's three-quarter/top-down environment perspective.
- The current UI scale and 1920 × 1080 reference resolution.
- Existing pixel density, palette, outline treatment, transparency, and texture-filter conventions.

Do not combine unrelated pixel-art styles. Avoid anti-aliased edges where the existing assets use hard pixel boundaries. Do not enlarge a tiny sprite and call it a high-quality inspection image.

## 16.3 Suggested runtime organization

Follow the existing project structure first. If there is no suitable established organization, a possible arrangement is:

```text
C:\horror\Assets\Items\
    World\
        Two_Brothers_World.png
        Newspaper_World.png
        ...
    Inventory\
        Two_Brothers_Item.png
        Newspaper_Item.png
        ...
    Pictures\
        Two Brothers\
            Two_Brothers_World.png
            Two_Brothers_Item.png
            Two_Brothers_Item_Full.png
    Documents\
        Paper_Document_Base.png       # Only if the project needs a reusable paper visual
```

This is an example, not a command to create duplicate folders if the project already has a better convention. Keep each asset's role obvious from its filename.

## 16.4 Required asset metadata

For each item, document:

- Stable item ID.
- Display name and category.
- World sprite path and dimensions.
- Inventory sprite path and dimensions.
- Inspection type.
- Full inspection image path, if applicable.
- Document content ID/source, if applicable.
- Current status: `TEMPORARY`, `PARTIALLY_REPLACED`, or `FINAL`.
- World scene and node path where the item is placed.
- Placement ID and current position.
- Any collision, interaction, or sorting dependency.

Do not invent exact node paths in the documentation. Record them only after the actual nodes exist.

---

# 17. DEPTH, COLLISION, AND ITEM READABILITY

World items must render at the correct depth relative to Alex and nearby furniture.

- Reuse the project's current Y-sorting/depth-ordering method.
- Do not introduce a second independent sorting system.
- Set sprite offsets and pivots so paper objects rest on the floor/table surface rather than float.
- Keep the ground interaction/collision footprint separate from the decorative sprite bounds when needed.
- Do not let transparent parts of a sprite create oversized collision.
- Do not block the player's movement with the item pickup area.
- Do not put a pickup collision area over an unrelated interaction target.
- Ensure that the pickup prompt is readable and appears at a sensible position.

An item's detection area should be large enough for reliable interaction but small enough to avoid accidental pickup when the player approaches a nearby door, phone, bed, or computer.

The sprite should remain visually detectable against the floor without using a bright arcade-style outline that clashes with THE VEIL.

---

# 18. SAVING AND LOADING — DATA INTEGRITY IS A CORE REQUIREMENT

The inventory must be reliable across saving, closing the game, restarting, loading, and discarding items. Treat this as important gameplay state, not a cosmetic UI feature.

The existing project has a save/load architecture. Inspect it fully and integrate inventory state into that architecture. **Do not create a second independent save file or parallel save manager just for inventory unless the current architecture explicitly requires a separate file and the existing system provides a supported way to coordinate it.**

## 18.1 Save only stable gameplay data

Persist the minimum authoritative data needed to reproduce the state:

- Inventory data/schema version if the existing architecture supports subsystem versions.
- Slot capacity or the information needed to validate the current capacity.
- Slot assignments in their original order.
- Item definition IDs.
- Stable item instance IDs.
- Quantities for any stackable item.
- Collected world placement IDs.
- Any future item-specific mutable state that is genuinely required.

Do not serialize live Node references, scene-tree paths as the primary identity, Sprite2D nodes, Texture resources, Control nodes, Tween objects, open context menus, overlay visibility, or other transient UI state.

The item definitions and textures are project resources; saves should refer to them using stable IDs, not copy image data into the save file.

## 18.2 One consistent snapshot

Inventory ownership and the collected-placement ledger must be persisted as one consistent state snapshot through the existing save system.

This is essential to prevent two failure cases:

- The pickup is saved as collected but the inventory item is not saved, causing item loss.
- The inventory item is saved but the pickup is not recorded as collected, causing duplication after reload.

Pickup and discard are state mutations. They must mark the appropriate save state dirty and use the existing safe save pathway. Follow the project's current autosave/checkpoint policy, but do not rely only on a distant future save if that would allow a newly collected item to be lost on a normal exit or crash.

If the current architecture supports immediate safe saves, use that pathway after a successful pickup/discard. If it uses a controlled debounce or queued save, ensure the pending mutation is flushed at the established safe checkpoints and before normal shutdown. Do not add a timer-based save system without checking the current one.

## 18.3 Atomic save behaviour

Use the project's existing atomic-write implementation if one exists. If inspection shows that the current save pathway lacks basic protection, report that finding and make only the smallest necessary integration improvement approved by the task's scope.

The required integrity principles are:

- Do not overwrite the last known-good save with an incomplete serialization.
- Write a complete new snapshot before replacing the previous valid version.
- Flush and close the file using the project's established FileAccess conventions.
- Check write/serialization errors.
- Where supported by the existing save system, preserve a recoverable backup before replacing the primary save.
- Do not claim atomic replacement if the actual implementation merely writes directly over the only save file.
- Do not create many unbounded backups; follow the project's current retention policy.

Do not replace a mature existing save implementation with a new custom system just to satisfy this section. Verify and reuse the actual current implementation.

## 18.4 Safe loading and validation

Load into temporary validated data first. Do not partially overwrite the live inventory while parsing a malformed save.

Validate:

- Data types and required keys.
- Slot count and slot indices.
- Known item definition IDs.
- Instance IDs and duplicate instance IDs.
- Quantity values and maximum stack rules.
- Collected placement ID types and duplicates.
- Compatibility with the current save schema/version.

A malformed or incomplete inventory section must not crash the game or corrupt unrelated player progress. Follow the existing backup/recovery policy where a primary save is invalid.

Do not silently discard unknown item records during load. Preserve recoverable raw data or use the project's established compatibility/error-reporting mechanism so a future content definition or migration can restore it. Log a useful warning identifying the invalid record without dumping private or excessive save contents.

After validation succeeds, replace the active inventory state once. Loading the same save twice must not append duplicate items.

## 18.5 Versioning and migrations

Use the project's existing root save schema/version and migration sequence. Do not invent a competing root version number or bypass existing migrations.

If inventory-specific migration is useful, keep it subordinate to the project's save migration system.

A migration must be:

- Deterministic.
- Safe to execute once or repeatedly without duplicating items.
- Non-destructive to unrelated save fields.
- Able to preserve valid existing inventory items and placement state.
- Tested against at least one representative pre-inventory save or a generated legacy fixture.

Do not assume that every user's save contains the new inventory fields. Missing inventory data in an older valid save should be migrated to an empty inventory and empty collected-placement ledger without damaging the rest of the save.

## 18.6 New-game reset

When a new game is explicitly started:

- Clear the 13 inventory slots.
- Clear collected placement IDs for the new run.
- Clear any inventory overflow/recovery state that belongs only to the previous run.
- Ensure all initial authored world pickups are available again.
- Save/reset through the existing new-game/save lifecycle.

Do not perform this reset merely because a resource failed to load or because the inventory UI was recreated.

## 18.7 Discard persistence

After a confirmed discard, the item must remain absent after save and reload. The original world placement must also remain marked as collected so that the discarded item is not recreated at its original location.

Do not implement discard by deleting only the icon from the UI. The authoritative inventory data and saved state must change.

## 18.8 Save-failure behaviour

If an inventory mutation cannot be safely saved:

- Do not silently pretend the save succeeded.
- Preserve a consistent in-memory state.
- Do not delete the only recoverable world item before acquisition state is safely represented.
- Use the project's error-reporting/logging convention.
- Give the player a concise message only if the failure affects normal play and the current project has an appropriate feedback mechanism.
- Report the failure and the exact save path/API involved in the implementation report.

The precise rollback strategy must match the actual save architecture, but the system must never intentionally trade a recoverable item for an uncommitted inventory mutation.

---

# 19. ERROR HANDLING AND EDGE CASES

Handle the following deliberately:

- Inventory is empty and opened.
- Inventory is opened and closed repeatedly during the slide animation.
- The player presses E while near another interactable.
- The player tries to collect an item with all 13 slots full.
- A world item has an unknown/missing item definition.
- A world item has an invalid or duplicate placement ID.
- A save contains an unknown item ID.
- A save contains an invalid slot index or quantity.
- A save contains duplicate item instance IDs.
- The player opens a slot menu, then the underlying slot changes.
- The player chooses View on a document with a long body.
- The player chooses View on a picture whose full-resolution resource is missing.
- The player cancels a discard confirmation.
- The player confirms a discard and then reloads the save.
- The player changes scene while the inventory or inspection UI is open.
- The game loses window focus while an animation is playing.
- The project starts a new game after a previous save had collected items.

No error case should silently delete another item, duplicate a collected item, leave input permanently locked, or corrupt unrelated save data.

For missing visuals, use an explicit safe fallback and a clear development warning. Do not crash the game because an optional inspection image is missing, but do not silently claim the item is fully implemented either.

---

# 20. PERFORMANCE AND IMPLEMENTATION QUALITY

The initial content is only about ten items. Keep the implementation proportionate.

- One reusable world-item scene is preferred over ten unrelated scripts.
- One inventory UI should render all 13 slots from the authoritative data model.
- One inspection UI should support both pictures and documents.
- One shared pickup effect is sufficient for the first pass.
- Avoid per-frame disk reads or save serialization.
- Avoid rebuilding the entire UI tree every frame.
- Update slot visuals when the underlying inventory changes.
- Avoid unnecessary physics processing for items that do not need it.
- Avoid expensive particle counts and permanent particle emitters.
- Avoid adding autoloads or managers without a demonstrated architectural need.
- Keep resources cached through normal Godot resource loading; do not reload full-resolution item images on every frame or every hover.
- Keep code typed and use clear naming consistent with the existing GDScript style.
- Handle freed nodes, invalid references, and scene changes safely.

Do not optimize prematurely with a complicated pooling framework. The goal is clean, predictable implementation with minimal runtime overhead.

---

# 21. SUGGESTED IMPLEMENTATION COMPONENTS

These are logical responsibilities, not mandatory exact filenames. Inspect the project first and reuse its existing structures. Do not create duplicates if equivalents already exist.

| Responsibility | Possible implementation |
|---|---|
| Inventory state and operations | Extend `scripts/Global/GameData/InventoryData.gd` |
| Item metadata | Existing item resource/catalogue pattern, or a focused `ItemDefinition` resource if needed |
| World pickup | One reusable `WorldItem.tscn` with the existing interaction component |
| Inventory panel | One inventory UI scene/script using `Inventory_horizontal.png` |
| Slot rendering | Reusable slot scene/control or an existing slot component |
| Inspection presentation | One focused inspection UI supporting picture and document modes |
| Pickup visual | One reusable short-lived 2D particle/effect scene |
| Static placements | Authored marker/item instances under permanent Home room nodes |
| Persistence | Existing project save/load owner and migration pipeline |

Keep the system understandable. Do not create a new `InventoryManager`, `ItemManager`, `SaveManager`, `WorldItemManager`, `UIManager`, or `EventManager` just because those names sound organized. Add a component only where its responsibility is real and cannot be owned cleanly by an existing system.

---

# 22. REQUIRED IMPLEMENTATION ORDER

Follow this order to reduce rework and protect existing systems.

1. **Inspect the project.** Read the current inventory data script, save/load system, input map, player interaction flow, UI architecture, Home scene, item assets, and image references.
2. **Map dependencies.** Identify which existing system owns inventory state, which system owns saves, how interactables are activated, and how modal UI blocks input.
3. **Define the data contract.** Establish stable item IDs, instance IDs, placement IDs, slot representation, serialization fields, and validation rules. Integrate with `InventoryData.gd` rather than creating a parallel owner.
4. **Implement the data operations.** Add validated add/remove/read/reset/serialize/restore behaviour and confirm the save integration strategy before building the UI around it.
5. **Implement the inventory panel.** Use the existing 1920 × 163 artwork, 13 slots, correct anchoring, icon area, and smooth E toggle.
6. **Implement item definitions.** Create the ten initial data definitions with separate world, inventory, and inspection presentations.
7. **Implement world pickup.** Reuse the existing interaction architecture, add full-inventory handling, stable placement IDs, and duplicate protection.
8. **Create the initial assets.** Inspect existing art first, create only missing world/inventory/document/picture assets, and use `Paper_Reference_1.png` for the document inspection visual direction.
9. **Implement inspection.** Support high-resolution picture viewing and unique readable document content under a dark overlay.
10. **Implement slot actions.** Add right-click View/Discard, safe context-menu positioning, and discard confirmation.
11. **Implement the pickup effect.** Add one restrained reusable effect, triggered only after successful acquisition.
12. **Place the ten pickups.** Use fixed, named positions in currently playable Home spaces after checking room art, reachable floor, collisions, and interactable locations.
13. **Complete persistence.** Save inventory contents and collected placements consistently through the existing save system; test migrations, new-game reset, pickup, and discard.
14. **Run verification.** Test empty state, UI animation/input precedence, every pickup, View, Discard, full inventory, reload, and scene transitions.
15. **Document and checkpoint.** Update the existing placeholder index if one exists, record all asset/scene paths and positions, and provide the implementation report.

Do not begin unrelated work while implementing these steps.

---

# 23. REQUIRED VERIFICATION

A successful script parse is not proof that the inventory works. Perform the checks below and report exactly which were actually executed.

## 23.1 Project and asset checks

- All new scripts parse.
- All new scenes load.
- All referenced textures and resources exist.
- All item definitions resolve to valid asset paths.
- The inventory strip matches the expected 1920 × 163 reference or any discrepancy is documented.
- The 13 slot bounds align with the artwork at the target viewport.
- Pixel-art item textures use the correct filtering.
- Full-resolution picture inspection uses the separate high-quality resource.
- Document text is real UI text and remains readable.
- No unwanted placeholder resource, missing texture, or broken import remains.

## 23.2 Inventory UI checks

- A new game starts with all 13 slots empty.
- The panel is hidden at startup.
- E opens it with a smooth upward slide.
- E closes it with a smooth downward slide.
- Rapid repeated E input does not break the animation or leave the panel halfway visible.
- The panel remains fixed to the screen rather than following the world camera.
- World lighting does not darken the inventory strip.
- The panel and slot icons remain readable at the project's supported viewport sizes.
- Input does not leak into player interactions when the inventory UI is active.
- E does not trigger both inventory and another interaction on one press.

## 23.3 Pickup checks

For each of the ten items:

- It appears at its intended fixed location in the correct active room.
- Its placement is inside valid, reachable environment space.
- Alex can approach it without walking through a wall or solid prop.
- Its interaction prompt appears at the expected range.
- Its interaction uses the existing project convention.
- Successful pickup adds exactly one item to the inventory.
- The appropriate inventory sprite appears in one slot.
- The pickup effect plays once at the item's location.
- The world pickup is removed/hidden only after successful acquisition.
- The item remains collected after a save/reload.

Also verify that an item remains in the world when the inventory is full.

## 23.4 Inspection checks

- Right-clicking an occupied slot opens the View/Discard menu.
- Right-clicking an empty slot does not open an item menu.
- View opens the correct item.
- The inventory and ordinary HUD are hidden behind the inspection presentation.
- The dark overlay covers the viewport without obscuring the item.
- The Two Brothers picture displays `Two_Brothers_Item_Full.png`, not the low-resolution icon.
- Each document displays its own title and unique readable content.
- Long text remains accessible without clipping.
- Escape closes inspection and restores normal gameplay/HUD/input.
- Repeated inspection does not remove or duplicate items.

## 23.5 Discard checks

- The correct item is identified in the confirmation step.
- Cancel leaves the item in its original slot.
- Confirm removes only the intended item instance.
- The slot becomes empty and the UI refreshes.
- The discard is saved.
- After reload, the item remains absent and its original world placement remains collected.
- A stale context menu cannot discard a different item after a slot change.

## 23.6 Save/load checks

- A new game creates an empty inventory and an empty collected-placement ledger.
- Collecting an item persists both its inventory entry and its collected placement consistently.
- Reloading restores the same slot arrangement and item instance IDs.
- Reloading does not duplicate inventory items.
- Reloading does not respawn collected pickups.
- Discard persists across reload.
- Full-inventory rejection does not alter the save.
- Invalid inventory data does not corrupt unrelated save sections.
- A representative older save without inventory fields migrates to an empty inventory without losing existing progress.
- Repeated migration/load does not duplicate or delete items.
- The existing backup/recovery pathway works as intended, if the current save system provides one.
- Save failures are reported accurately and do not silently remove the only copy of an item.

## 23.7 Regression checks

Confirm that this task did not break:

- Player movement and collisions.
- Existing interaction prompts and interactions.
- Living-room phone interaction and phone event.
- Front door and room transitions.
- Physical computer interaction anchor.
- Bed interaction/sleep anchor.
- Existing HUD and other modal interfaces.
- Existing save/progression behaviour unrelated to inventory.
- Day/night progression and current environment lighting behaviour.

Do not modify these systems merely to make the inventory test easier. Report any pre-existing or newly discovered dependency separately.

## 23.8 Testing honesty

Report the difference between:

- Static inspection.
- Godot parse/import/headless checks.
- Scene-load checks.
- Automated tests.
- Actual manual gameplay testing.

Do not claim that the player collected every item in-game if only a headless parse check was performed. Do not claim save migration passed unless an actual old-format fixture or representative legacy save was tested.

---

# 24. DOCUMENTATION AND REPLACEMENT INDEX

Inspect the project for an existing central visual placeholder index. A likely location is:

`C:\horror\Development\PLACEHOLDER_INDEX.md`

If it exists, extend it with the inventory and item assets. Do not create a second competing placeholder registry.

For each initial item, record:

- Stable item ID and display name.
- Definition resource/data path.
- World sprite path.
- Inventory sprite path.
- Inspection image or document content ID.
- Actual in-world placement ID.
- Scene and exact node path.
- Current world position.
- Canvas dimensions, texture filtering, and scale where relevant.
- Status: `TEMPORARY`, `PARTIALLY_REPLACED`, or `FINAL`.
- Any collision or interaction dependency.

The user must be able to replace an image or rewrite a document later by changing its corresponding resource/data entry without rewriting the inventory UI or save code.

Do not store story text in the inventory UI scene if it can be owned by the item data definition. Do not hard-code texture paths across multiple scripts.

---

# 25. FUTURE EXTENSION — DESIGN FOR IT, DO NOT BUILD IT NOW

The system should be straightforward to expand later, but future requirements must not become current implementation scope.

Possible future work includes:

- Changing the slot count.
- Adding more item definitions.
- Adding stackable items and quantities.
- Adding item-specific pickup particles.
- Moving item placements as rooms receive final art.
- Adding authored or random placement modes.
- Adding item use/equip actions if the gameplay design requires them.
- Adding additional inspection formats.
- Adding more languages or alternate document text.

For this phase:

- Keep placement fixed and authored.
- Keep the initial capacity at 13.
- Use one pickup effect.
- Do not add randomization.
- Do not add item use, crafting, combining, or equipment mechanics.
- Do not build a universal item framework beyond what the current ten items and a sensible extension path require.

The aim is a clean, durable foundation, not speculative infrastructure.

---

# 26. REQUIRED IMPLEMENTATION REPORT

When a separate task authorizes the implementation, provide an evidence-based report containing:

1. **Scope completed:** inventory UI, data model, pickup, inspection, discard, persistence, and item content completed or deferred.
2. **Existing architecture reused:** actual inventory data owner, save/load API, input routing, interaction system, modal UI convention, and relevant autoloads.
3. **Files changed:** exact file paths for every created, modified, moved, or deleted file.
4. **Inventory artwork:** confirmed dimensions/import settings, anchoring, slot count, and animation behaviour.
5. **Data contract:** item IDs, instance IDs, placement IDs, capacity, and serialization fields.
6. **Initial item list:** ten item IDs, their types, and inspection presentation.
7. **Asset report:** exact source/runtime paths, dimensions, origin (existing/generated), filtering, and replacement status.
8. **World placement report:** every placement ID, room, exact scene/node path, position, and how its location was validated.
9. **Pickup effect:** scene/resource path and trigger conditions.
10. **Save integration:** existing save method used, schema/migration handling, transactional behaviour, and backup/recovery behaviour actually verified.
11. **Testing:** exact parser/import/headless/automated/manual checks executed and their results.
12. **Outstanding issues:** anything incomplete, uncertain, or requiring manual in-game validation.
13. **Scope protection:** confirm which unrelated systems were not modified.

Do not claim completion for features that are only represented by placeholder nodes or untested code. State clearly whether the ten world placements were actually tested in the running game.

---

# 27. FINAL IMPLEMENTATION RULE

Build the inventory and item system as a focused, integrated part of THE VEIL.

Preserve the user's 13-slot inventory artwork. Start every new game with an empty inventory. Let E toggle the panel with a smooth slide animation without causing double input with the existing interaction system. Use fixed, carefully validated world placements for approximately ten initial items. Give every item separate world and inventory sprites, and provide a proper readable inspection presentation for documents and a separate high-quality image presentation for pictures. Right-clicking an occupied slot must offer View and Discard. Successful pickups must produce one shared, restrained visual effect. Inventory contents and collected world placements must be persisted together through the existing save architecture with validation and safe migration.

Use the existing `InventoryData.gd` and actual project conventions as the starting point. Do not create duplicate managers or a parallel save system. Do not place items in inaccessible or unfinished placeholder environments. Do not randomize item positions in this phase. Do not rewrite the story, the house, the player, or unrelated systems to support the inventory.

The final result must be reliable, visually coherent, easy to edit, and ready to expand when the user adds more items and final artwork.

**THE VEIL — A world with no familiar answers.**
