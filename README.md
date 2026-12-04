# The VEIL — Global Game Data Architecture

**Document purpose:** The authoritative architecture guide for persistent gameplay data and save/load behavior in *The VEIL*.

**Scope:** Consult this guide for persistence-related work only. The root `AGENTS.md` and the developer's current task define execution and scope; historical reports or restrictions below are not new assignments. Implementation descriptions and test results must be checked against live source when relevant.

**Target location:** `C:\horror\scripts\Global\GameData\README.md`  
**Godot resource path:** `res://scripts/Global/GameData/README.md`  
**Central persistence script:** `C:\horror\scripts\Global\GameState.gd`  
**Godot resource path:** `res://scripts/Global/GameState.gd`

---

## 1. Read This Before Editing Game Data

Any AI agent or developer changing persistent data, save/load behavior, inventory persistence, player data, story progress, world state, or related architecture must read this document before editing code.

The goal is to let the developer request a feature in plain language without needing to identify the correct script manually. The agent is responsible for inspecting the project, finding the correct module, checking all relevant references, and making the smallest safe change.

**The developer should not need to know which file owns a feature before asking for it.** The agent must discover that from this guide and the actual project.

### Authority and conflict rules

Use these rules in order:

1. **Actual project files and runtime configuration establish what currently exists.** Inspect `project.godot`, the relevant scripts, scenes, resources, and call sites. Do not claim a planned module or method already exists when it does not.
2. **This README defines the intended architecture and editing rules.** It does not make unimplemented features magically available.
3. **The current task defines the permitted scope of work.** Do not use this document as permission to perform an unrelated refactor or implement future gameplay.
4. If the current implementation conflicts with this document, do not silently guess which behavior is correct. Explain the discrepancy, preserve existing behavior where possible, and update the architecture only as part of an explicitly authorized change.

A coding agent must never invent an API, autoload, script, resource, node path, save field, or gameplay mechanic to fill a gap.

---

## 2. Project Goals

The data architecture must support these priorities:

- **Easy to understand:** Each file has a clear and limited responsibility.
- **Easy for AI to navigate:** The agent can identify the owner of a data category without asking the developer to locate files.
- **One coordinated persistence system:** The game must not have several competing systems independently writing the same save.
- **Safe changes:** A change to inventory should not unnecessarily modify player-position, dialogue, camera, or unrelated systems.
- **Backward compatibility:** Existing saves and existing public `GameState` calls must not be broken by a data refactor.
- **Testability:** Save/load, migration, reset, and recovery behavior must be validated rather than assumed.
- **Future growth without premature complexity:** Add modules when a real responsibility requires them. Do not create systems merely because they might someday be useful.
- **Truthful reporting:** The agent must identify what it inspected and tested and must clearly report anything it could not verify.

No architecture can guarantee zero bugs. The objective is to reduce risks through clear ownership, small changes, validation, and regression testing.

---

## 3. Current Implemented State

The architecture described here is implemented in the current project. Planned future gameplay remains explicitly distinguished from existing data fields.

### Existing persistence coordinator

The project currently has:

- Script: `res://scripts/Global/GameState.gd`
- Current save version: `13`
- Primary save: `user://game_progress.save`
- Backup save: `user://game_progress.backup`
- A temporary-file and rename-based save process.
- Backup recovery when the primary save cannot be loaded.
- Autosaving of dirty data, with an interval currently set to 5 seconds by default.
- Persistent player position, current-zone state, the saved environment identity (since v10), the accumulated gameplay-time counter (since v12), and the independent fictional world clock (since v13).
- Existing signals, properties, and methods used by other systems.
- Existing save migration logic, including the version 7 objective-announcement marker behavior, the version 10 environment-identity backfill (approved Policy A: legacy saves acquire `"home"` only through that migration), the version 11 stranger-door conversation milestone (`intro_door_conversation_done`, which every supported legacy save <= v10 safely defaults to false), the version 12 fields (the accumulated gameplay clock and the stranger-door mission's persistent timing/state), and version 13's fictional world-clock field. Supported pre-v13 saves receive the documented Day 1, 18:00 default through WorldData validation; the compatible continuation of a legacy pending door mission is reconstructed by `DoorKnockEvent` at load (see section 10).
- A single player-facing persistence-feedback UI (`res://scenes/ui/save_status/SaveStatusUI.tscn`): one CanvasLayer scene created by `GameState` on first need (not an AutoLoad; no competing notification system) that reports save failures, backup recovery, unreadable-save protection and newer-version blocks in every context — Main Menu, gameplay, Pause Menu, transitions — and presents the quit-failure choice.
- A guarded application quit: `application/run/auto_accept_quit` is disabled; the window close request and the Main Menu Quit button route through `GameState.request_quit()`, which flushes pending progress and — when the final save fails or is blocked — offers retry / exit-without-saving / cancel instead of silently quitting on an uncommitted state.

`GameState.gd` remains the only persistence AutoLoad. It owns one ordinary `RefCounted` instance of each module; none of the modules is an AutoLoad.

### Target folder structure

```text
C:\horror\scripts\Global\
├── GameState.gd                  # Existing AutoLoad; central persistence coordinator
└── GameData\
    ├── README.md                 # This architecture guide
    ├── PlayerData.gd             # Focused data module
    ├── InventoryData.gd          # Focused data module
    ├── StoryData.gd              # Focused data module
    └── WorldData.gd               # Focused data module
```

Equivalent Godot paths:

```text
res://scripts/Global/GameState.gd
res://scripts/Global/GameData/README.md
res://scripts/Global/GameData/PlayerData.gd
res://scripts/Global/GameData/InventoryData.gd
res://scripts/Global/GameData/StoryData.gd
res://scripts/Global/GameData/WorldData.gd
```

All four modules exist and are integrated. InventoryData intentionally remains an empty documented placeholder.

---

## 4. Core Architectural Decision

### One persistence AutoLoad

Keep `GameState.gd` as the single AutoLoad responsible for coordinating persistent game data and the save/load lifecycle.

The existing AutoLoad name and its externally used API must remain compatible during migration. Do not rename or remove it just to make the architecture look cleaner.

### Four focused data modules

The data modules are ordinary `RefCounted` script objects managed by `GameState`, **not four additional AutoLoads**.

Preferred intended relationship:

```text
Gameplay systems and scenes
             |
             v
         GameState                 # One global entry point for persistent data
             |
      +------+------+-------+
      |      |      |       |
      v      v      v       v
    Player  Inventory Story  World  # Focused data modules
      \      |       |      /
       +-----+-------+-----+
                    |
                    v
       One coordinated save snapshot
                    |
                    v
     user://game_progress.save
     user://game_progress.backup
```

This is the implemented architecture. `GameState` owns one instance of each module and coordinates one save snapshot. Modules validate and serialize category data; they never perform save-file I/O.

Other existing AutoLoads in the project serve their own established purposes. This document does not authorize removing or redesigning them.

---

## 5. Data Ownership — Which Module Owns What?

### `PlayerData.gd` — player-specific persistent data

Currently owns the persistent player/location fields:

- `player_position` (`Vector2`, serialized as JSON `{x, y}`).
- `player_position_saved`.
- `player_name`.
- `current_zone_id` (the camera-zone id).
- `current_environment_id` (the logical environment id; added in save version 10 under approved Policy A — see section 10).
- `gameplay_time_seconds` (`float`; the accumulated gameplay-time counter, added in save version 12 — see section 10). It is playthrough profile data (how long this save has actually been played), which is why it lives here rather than in StoryData or WorldData.

Future player attributes require explicit design and approval.

Does not own:

- Inventory contents.
- Story decisions or ending logic.
- Camera zoom, movement animation, current input, temporary UI state, or other runtime-only state.
- The save file or backup files.

### `InventoryData.gd` — inventory state

**Current implementation:** placeholder only. It serializes to `{}`, accepts a dictionary without storing it, and has no item state or gameplay API. After approval, it may own stable item IDs, quantities, acquisition/removal state, and genuinely necessary item-specific state.

Does not own:

- Player coordinates or current zone.
- Item-definition/catalog resources.
- UI layout, drag-and-drop visuals, interaction animations, or scene-node references.
- The save file or backup files.

Save stable IDs and simple serializable values, not live `Node` references. Do not invent an inventory structure until the actual inventory system has been designed.

### `StoryData.gd` — persistent narrative progress

Currently owns `current_objective_text`, `objective_cutscene_seen_text` (the objective-announcement replay guard), `is_secret_route`, `intro_phone_call_done` (the opening-phone answered milestone, added in save version 9), `intro_phone_call_finished` (save version 12: the WHOLE opening conversation finished normally — the condition the door-knock countdown requires; deliberately separate from "answered"), `intro_door_conversation_done` (the stranger-at-the-door conversation milestone, added in save version 11; committed only after the full conversation finishes normally), and the door-knock pending state `intro_door_knock_at_playtime` + `intro_door_knock_triggered` (save version 12; reconstruction invariants are in section 10). Future narrative decisions, evidence-discovery, completed story milestones, or ending progress require explicit design. The announcement marker is not a general event registry.

Does not own:

- Dialogue UI display state or the active dialogue animation.
- The logic of every individual conversation.
- A newly invented mission framework.
- The save file or backup files.

A data module is not permission to create a full mission system. The existing `GameState.gd` contains an explicit restriction against implementing a future mission system or adding mission save data before its architecture has been designed and approved. That restriction remains in force.

### `WorldData.gd` — persistent world changes and fictional world time

Currently owns `power_turned_on` and `world_time_milliseconds` (save v13). The latter is an absolute integer count of fictional milliseconds since Day 1, 00:00; it is profile-owned and distinct from PlayerData's elapsed gameplay-time counter. GameState is its sole runtime driver, advances it only during an active unpaused gameplay session, and persists it through the existing coordinated autosave/quit path. New and legacy saves default to Day 1, 18:00 (`64,800,000`); offline time never advances.

Does not own:

- The player's position or inventory contents.
- Transient physics state, timers, particles, audio playback state, or scene-node instances.
- The save file or backup files.

Before moving an existing flag into this module, inspect all of its reads, writes, and signal listeners. Do not assign ownership based on a variable name alone.

### Avoid unnecessary duplication

Each persistent value must have one clear owner. Do not store the same authoritative value independently in two modules. If another system needs a value, expose a read method/property or signal rather than maintaining a second unsynchronized copy.

Do not add more data modules until there is a real category that cannot be kept clear and manageable within the existing four. If a fifth or later module eventually becomes necessary, document the reason and update this README.

---

## 6. Data Modules Are Not Gameplay Managers

The `*Data.gd` files are responsible for storing and validating data. They should not become giant gameplay managers.

For example:

- `InventoryData.gd` stores inventory state. A later inventory gameplay controller may handle pickup interactions, item use, or UI requests if the real implementation needs one.
- `StoryData.gd` stores approved persistent story progress. It does not need to execute every story scene.
- `WorldData.gd` stores persistent world changes. It does not control all environment nodes.
- `PlayerData.gd` stores persistent player information. It does not replace the player controller or Camera2D.

Do not create `StoryManager.gd`, `InventoryManager.gd`, `EndingManager.gd`, or other manager scripts solely to satisfy a naming pattern. Introduce such a controller only when there is a clear behavioral responsibility that warrants it.

Scene-specific interactions should normally remain owned by their relevant scenes/scripts. A phone interaction, for example, should not be moved into the persistent-data layer merely because the event changes progress.

**Relevant story boundary:** The opening sequence of *The VEIL* begins with the phone ringing; it does not begin with a visitor knocking at the door. The phone-ring event and its presentation belong to the appropriate scene/runtime interaction. Later visitors may knock, introduce themselves, and provide information the player can investigate. This context helps agents preserve the intended sequence, but it does not authorize implementing the phone sequence, visitor system, investigation system, or any other unrequested gameplay while editing data architecture.

### State-driven interactions and reusable Area2D points

The VEIL is intended to use a **small, deliberate set of interaction points whose behavior can change as the story progresses**. The project does not need a separate Area2D for every dialogue line, objective, or story outcome.

An existing `Area2D` can identify a physical interaction location and initiate an interaction. When the player activates that location again later, the result may be different because inventory, story progress, or world state has changed.

For example, the same home interaction point might:

- Display `"Hello."` the first time the player activates it.
- Display `"There you go."` after the player has completed a different event.
- Display a different response after the player escapes an Imposter's house and returns home.

These are illustrative story outcomes, not existing dialogue strings or events that should be implemented by reading this document alone. The implementation should use stable interaction/event identifiers and the project's approved story conditions; it must not depend on generic node names such as `Area2D_1` to represent narrative meaning.

For clarity, distinguish the **physical interaction point** from the **story fact** it can react to. A scene may contain a node with a convenient editor name, but that name is not a durable story identifier. Example identifiers for future design might include `screwdriver`, `vent_opened`, `escaped_imposter_house`, or `home_return_after_escape_seen`. These names are illustrative only: they are not proof that the corresponding state fields, API, or events exist. Choose and document final identifiers when the relevant gameplay is explicitly approved, and keep each fact in its single authoritative data owner.

#### Intended interaction flow

For a story-sensitive interaction, use this responsibility flow:

1. **Interaction point / local interaction script:** Detects or receives the player's interaction and identifies which physical interaction was activated. It should not become the owner of the entire story or save system.
2. **Story-resolution logic:** For branching or repeatable story points, a shared story coordinator (for example, a future `StoryManager.gd`, once explicitly designed and implemented) determines which event is eligible based on the current state. Simple local interactions may remain local when they do not need shared story decisions.
3. **Relevant data modules:** The resolver or interaction reads the necessary facts from the appropriate data owner. Inventory ownership comes from `InventoryData`; narrative progress comes from `StoryData`; persistent physical world changes come from `WorldData`.
4. **Interaction execution:** The scene/script runs the appropriate dialogue, choice, cutscene, or interaction. Do not record a successful outcome before the action has actually succeeded.
5. **Record the result:** Update only the data module that owns each fact. Other interactions can then read that fact and respond differently.
6. **Persistence:** The modules expose changes through their approved interfaces; `GameState` coordinates persistence. Interaction scripts and data modules must not independently write competing save files.

This flow describes the intended architecture. Do not invent `StoryManager.gd`, new methods, story flags, or a generic event registry as part of an unrelated task. Implement the story coordinator and its public contract only under an explicitly authorized story-progression task, after inspecting the actual project.

#### Example: screwdriver, vent, and a later door

This example defines how the modules should cooperate when the inventory and associated gameplay are eventually implemented. It is **documentation only**, not permission to create the inventory system, vent scene, cutscene, or door-unlocking mechanic now.

**Initial interaction:** The player activates the interaction point for a closed vent.

- The local interaction starts the appropriate interaction flow.
- The interaction checks `InventoryData` to find out whether the player owns the screwdriver, using the inventory API approved when that system is implemented. `screwdriver` is an example of a stable item ID, not an existing item/API declaration.
- If the player does not have a screwdriver, show the appropriate response (for example, `"I need something to open these screws."`) and leave the vent closed. Do not mark the vent as opened and do not grant progress merely because the player tried the interaction.
- If the player has a screwdriver, play the approved vent-opening sequence.
- Only after that sequence completes successfully should the persistent world fact that the vent is open—illustratively `vent_opened`—be recorded in `WorldData`.
- If opening the vent is also a meaningful narrative milestone, record a separate approved story event in `StoryData` only if that fact serves a distinct narrative purpose. Do not duplicate the vent's physical open/closed state in StoryData when WorldData is its authoritative owner.
- A later door interaction can inspect the authoritative vent state in `WorldData` and decide whether the door's own requirements are satisfied. The door should not rely on a transient node reference or assume that the vent is open just because an animation previously played.

The ownership split is intentional:

| Concern | Owner | Reason |
|---|---|---|
| Whether the player owns a screwdriver | `InventoryData.gd` | It is an inventory fact. |
| Whether the vent is physically open | `WorldData.gd` | It is a persistent world-state fact. |
| Whether a related narrative milestone has been completed | `StoryData.gd` | It is a story-progress fact, if that milestone needs to persist. |
| Running the vent interaction, dialogue, or cutscene | The relevant interaction/scene script | It is runtime gameplay behavior, not data storage. |
| Saving and restoring these facts | `GameState.gd` | It coordinates one persistent save system. |
| Deciding which branch of a larger story interaction should run | Future shared story-resolution logic, when approved | It prevents each physical interaction from independently reimplementing the same story rules. |

Do not automatically consume the screwdriver. Whether an item is reusable or consumed is a gameplay-design decision. The interaction must follow the explicitly approved rule.

**Success timing matters:** entering an Area2D or starting a cutscene is not, by itself, proof that the vent opened. If the player cancels, the scene changes, or the action fails before completion, do not record the successful world/story outcome unless the designed gameplay explicitly says otherwise.

#### Example: story progression across revisits

This example describes the intended pattern for a reusable interaction point. The dialogue strings and state identifiers below are examples, not implemented content or permission to add it now.

1. **First visit:** The player activates a home interaction point. If the opening interaction has not been completed, it can display a first response such as `"Hello."` and begin the authorized opening objective/event. Record only the approved persistent progress needed to prevent the opening beat from unintentionally restarting.
2. **Progress elsewhere:** The player interacts with another location or completes an approved action that changes the relevant story state. The first home interaction remains the same physical point; there is no need to add another Area2D solely because a later response will differ.
3. **Return after progress:** The player activates the same home interaction again. The interaction's story conditions now select a later response, such as `"There you go."`, instead of replaying the first response. The exact response and condition must come from the approved story design.
4. **Escape from an Imposter's house:** The player completes an escape and returns home. Only once the escape has actually succeeded should the approved progression fact—illustratively `escaped_imposter_house`—be recorded.
5. **Home after escape:** The same home interaction checks the saved/current progress and can select a new response, such as `"Oh, you escaped that man."` If this response is intended to happen only once, record its completion using an explicitly approved story identifier, illustratively `home_return_after_escape_seen`.

When several conditions could be true at once, define a clear order of precedence so the interaction selects the correct single response rather than running multiple story beats simultaneously. Later-stage events should not accidentally fall through to an earlier greeting or restart an already completed objective. Track objective-announcement history separately from general story events; do not repurpose objective-announcement fields as generic event flags.

The successful escape sequence records the approved story/world facts after the escape actually completes. The home interaction does not need a duplicate Area2D just for the new dialogue. The data records what happened; the authorized story-resolution logic determines what that means at the next interaction. A transition's destination spawn marker and scene-loading behavior remain the responsibility of the established transition system.

#### Guardrails for reusable interaction points

- Reuse an existing interaction point when it represents the same physical location or purpose; do not multiply Area2D nodes solely to represent different story stages.
- Give meaningful interaction points stable, descriptive identifiers through the project's established conventions. Do not encode story meaning in editor-generated node names alone.
- Do not make every Area2D a full story manager. It detects/initiates an interaction; shared story-resolution logic handles cross-event branching when appropriate.
- Conditions must have clear owners and meanings. Do not create several duplicate booleans for the same fact across PlayerData, InventoryData, StoryData, and WorldData. For the illustrative screwdriver example, inventory ownership belongs to InventoryData, `vent_opened` belongs to WorldData, and a separate `vent_opening_discovered` story milestone belongs to StoryData only if the narrative genuinely needs to track it separately.
- Do not automatically trigger major dialogue every frame or reopen a completed interaction while the player remains in the trigger. Respect existing interaction-input and re-arming conventions.
- A transition's destination spawn marker and scene-loading behavior are separate from story progress. Record story outcomes when the relevant event succeeds; let the established transition system handle changing environments and placing the player.
- Revisiting a location should resolve against saved/current progress so the story advances rather than unintentionally repeating completed content.

---

## 7. Module Implementation Contract

The four modules use this simple, consistent design.

### Module lifecycle

- Each data module should be an ordinary lightweight object (prefer `RefCounted` unless project inspection establishes a concrete reason for another type).
- `GameState` should instantiate and own one instance of each module.
- Do not add the modules as independent AutoLoads.
- Avoid global `class_name` registrations unless they provide a concrete benefit and are checked for name conflicts.
- Do not give modules independent scene lifetimes or require them to be attached to a scene tree.

### Common data API

Each module should provide equivalent methods with consistent names and behavior:

```gdscript
func to_save_data() -> Dictionary
func load_from_data(data: Dictionary) -> void
func reset_to_defaults() -> void
```

These methods are implemented by all four modules. GameState invokes them for grouped serialization, restoration, and coordinated reset.

Contract:

- `to_save_data()` returns a fresh, JSON-compatible `Dictionary` representing that module's persistent data.
- `load_from_data()` validates incoming values and safely defaults invalid or absent fields according to the approved migration/default policy.
- `reset_to_defaults()` resets that module's persistent data only; it must not independently write a save file or reset other modules.
- Modules must not call `FileAccess`, `DirAccess`, or otherwise perform save-file I/O.
- Modules must not independently call `GameState.save_game()` from arbitrary data setters. Mutation notification and immediate-versus-deferred save behavior must be coordinated by the approved `GameState` design.
- Modules must not call each other in circular dependency chains.
- The save coordinator must finish restoring all modules before exposing a fully loaded state to systems that react to load signals.

Use syntax and types compatible with the project's verified Godot version (target: Godot 4.7.1-stable).

### Serialization rules

JSON cannot represent every Godot type directly. Convert values such as `Vector2` into a documented dictionary or array of numeric values, validate types when loading, and reject or default malformed values safely.

Persist stable identifiers and simple values rather than live nodes, object references, scene instances, UI controls, or runtime-only objects.

Do not silently rename identifiers used in existing save files. Changes to stored key names or structure require a migration plan.

---

## 8. GameState Responsibilities

`GameState.gd` remains the coordinator for:

1. Owning the data-module instances.
2. Creating a coordinated snapshot of all persistent modules.
3. Writing one save file safely.
4. Maintaining the rolling backup and temporary-file behavior.
5. Loading and validating saved data.
6. Migrating supported older save versions.
7. Resetting all persistent modules through one coordinated New Game/reset operation.
8. Preserving and emitting the established public signals in a safe, deterministic order.
9. Managing dirty-state/autosave behavior without writing to disk every frame.
10. Maintaining compatibility with existing gameplay calls during migration.

GameState should not implement the details of inventory behavior, individual conversations, NPC logic, camera movement, or other unrelated gameplay mechanics.

### One coordinated save

All modules must be saved as one consistent snapshot through GameState. Do not create separate independent save files for player, inventory, story, and world data unless a future, explicitly approved requirement demonstrates that separate files are necessary.

The primary save and rolling backup must remain coordinated. A partial update where one module's save succeeds while another module's separate save fails is not the desired architecture.

### Autosave and explicit-save behavior

Preserve the existing project's save behavior during migration. In the current code, some properties save immediately while frequent player-position updates mark data dirty for autosaving. Do not casually make every per-frame update write to disk or change save timing without testing and approval.

The current `autosave_interval_sec` defaults to 5 seconds. Do not alter this default as part of an unrelated feature.

---

## 9. Existing GameState API Must Remain Compatible

The existing `GameState.gd` provides public properties, methods, and signals that may be used throughout the project. Before moving their backing fields, search the entire project for every reference.

Known public methods include:

```gdscript
save_game()
load_game()
reset_progress()   # returns bool: whether the reset was persisted (SAV-4 repair)
has_progress()
has_saved_player_position()
set_player_position(pos: Vector2)
set_player_location(pos: Vector2, zone_id: String)
set_player_location_in_environment(pos: Vector2, zone_id: String, environment_id: String)
set_active_environment(environment_id: String)
update_player_position(pos: Vector2)
set_player_name(value: String)
set_current_zone(zone_id: String)
set_objective_text(text: String)
set_power_on(value: bool)
has_seen_objective_cutscene(text: String)
mark_objective_cutscene_seen(text: String)
has_answered_intro_phone_call()
mark_intro_phone_call_done()
has_intro_phone_call_finished()
mark_intro_phone_call_finished()
has_intro_door_conversation_done()
mark_intro_door_conversation_done()
has_intro_door_knock_scheduled()
get_intro_door_knock_at()
schedule_intro_door_knock(knock_at_playtime: float)
has_intro_door_knock_triggered()
mark_intro_door_knock_triggered()
set_gameplay_session_active(active: bool)
request_quit()
is_saving_blocked()
is_save_blocked_by_newer_version()
get_last_save_failure_reason()
get_load_notice()
```

Known public properties include:

```gdscript
power_turned_on
current_objective_text
objective_cutscene_seen_text
player_position
player_name
is_secret_route
current_zone_id
current_environment_id
autosave_interval_sec
gameplay_time_seconds
world_time_milliseconds
```

Known signals include:

```gdscript
objective_changed(text: String)
power_turned_on_changed(value: bool)
player_position_changed(value: Vector2)
player_name_changed(value: String)
secret_route_changed(value: bool)
zone_changed(zone_id: String)
save_failed(reason: String)
save_succeeded
loaded_from_backup
load_failed(reason: String)
world_time_changed(world_time_milliseconds: int)
```

This list is based on the existing implementation supplied during architecture planning. **Always inspect the actual current script before modifying it, because the project may change after this document is written.**

During migration, existing property names, method signatures, signal meanings, and meaningful signal ordering should be preserved unless a separately approved task explicitly changes them. Where necessary, use compatibility getters, setters, and wrapper methods in `GameState.gd` that forward to the new module owners.

Do not force unrelated scripts to be rewritten solely to achieve the internal refactor.

Do not reuse objective-announcement state as a generic event flag.

---

## 10. Save Files, Versioning, and Migration

### Current save details

Current implemented save details:

```text
CURRENT_SAVE_VERSION = 13
Primary: user://game_progress.save
Backup:  user://game_progress.backup
Temp:    user://game_progress.save.tmp
Archive: user://save_archive/   (created only to preserve unusable save files before a fresh start; never written by the normal save paths)
```

The existing code writes JSON, stages the new contents in a temporary file, preserves a backup of the existing primary save when possible, and finalizes the new save with a rename operation. It also validates loaded data and attempts backup recovery where appropriate.

Preserve and test this behavior.

### Grouped schema (version 8 introduced grouping; version 9 adds the phone milestone; version 10 adds the environment identity; version 11 adds the stranger-door conversation milestone; version 12 adds the accumulated gameplay clock and the door-knock timing/state; version 13 adds fictional world time)

New saves use one JSON document with this structure:

```json
{
  "version": 13,
  "player_data": {
    "player_position": {"x": 0.0, "y": 0.0},
    "player_position_saved": false,
    "player_name": "",
    "current_zone_id": "",
    "current_environment_id": "",
    "gameplay_time_seconds": 0.0
  },
  "inventory_data": {},
  "story_data": {
    "current_objective_text": "",
    "objective_cutscene_seen_text": "",
    "is_secret_route": false,
    "intro_phone_call_done": false,
    "intro_phone_call_finished": false,
    "intro_door_conversation_done": false,
    "intro_door_knock_at_playtime": -1.0,
    "intro_door_knock_triggered": false
  },
  "world_data": {
    "power_turned_on": false,
    "world_time_milliseconds": 64800000
  }
}
```

The four `to_save_data()` methods produce these JSON-compatible sections; `inventory_data` remains `{}`.

### Version 7 and older flat-save migration

Version 7 top-level fields map to the appropriate modules, and the next successful save writes grouped version 13. Older supported flat versions follow the same mapping. Whenever a save from any supported version <= 9 (flat or grouped) is loaded, the version 10 migration backfills `player_data.current_environment_id` to `"home"` — that version-gated migration is the only place this legacy mapping ever happens; no other code path silently defaults the identity. The version 11 milestone `story_data.intro_door_conversation_done` needs no backfill step: every supported save through v10 defaults it to `false` in the module's own validation. The version 12 fields (`player_data.gameplay_time_seconds` and the three `story_data` door-knock fields) also default safely for saves through v11. Version 13 adds `world_data.world_time_milliseconds`: saves through v12 receive exactly Day 1, 18:00 (`64800000`) through WorldData validation, while non-negative integer v13 values are preserved verbatim. The existing migration then writes the validated v13 snapshot through GameState's atomic save path. Saves older than v7 retain the objective-announcement migration: a nonempty current objective with an empty announcement marker is backfilled as already announced. Modules validate their own fields; missing/malformed module dictionaries default safely. Invalid/missing position coordinates restore `Vector2.ZERO` and force the saved-position flag false. Unsupported future versions are rejected, not interpreted as current; a future primary is not replaced by an older backup or defaults, and save attempts remain blocked to prevent downgrade.

### Gameplay clock and the door-knock mission (save version 12)

The v12 fields implement one authoritative accumulated gameplay-time counter and persist the stranger-at-the-door mission, so a quit/reload continues the mission instead of restarting it.

**The gameplay clock** (`player_data.gameplay_time_seconds`, in seconds):

- Advanced by `GameState._physics_process`, one physics tick at a time, only while `GameState.set_gameplay_session_active(true)` is in effect (GameRoot sets this in `_ready` after a successful environment load, and clears it in `_exit_tree`) and the tree is not paused. It therefore never advances on the Main Menu, while paused, or while the game is closed; dialogue and cinematics (which lock player input but do not pause the tree) DO count as gameplay.
- Physics time is used deliberately: it is not a wall-clock timestamp (no `Time`/Unix values are ever stored), it stops with the paused tree by construction, and it matches the world simulation if `Engine.time_scale` is ever used (the project does not currently alter it).
- Each tick marks the coordinated snapshot dirty through the normal `changed` notification; the existing autosave batching (5 s) and explicit saves own disk-write timing — never a write per tick.
- **Window focus — explicit current policy:** gameplay time keeps accumulating while the application window is unfocused; there is no automatic focus-loss pause. This is a deliberate policy decision, not a defect, and it must be revisited together with the other global-pause interactions (dialogue, cinematics, audio, Pause Menu, environmental events) when the requirements for timed gameplay are finalized.
- Load restores the value verbatim and accumulation continues from it; `reset_progress()` (New Game) clears it to 0.0. Legacy saves through v11 default it to 0.0 — historical playtime was never recorded and is never invented.
- Shutdown paths (reworked by the SAV-1/SAV-2 repair): the Windows close request and the Main Menu Quit button both route through `GameState.request_quit()`, which flushes when the snapshot is dirty — which the clock guarantees while a session runs — and quits on success; a failed or blocked final save instead shows the SaveStatusUI prompt with retry / exit-without-saving / cancel while the app is still alive (exiting without saving performs no write, so the last valid primary and backup survive). The Pause Menu's Exit commits the player location (and with it the current gameplay time) via `set_player_location()`; when saving is blocked it skips the write and still returns to the Main Menu, never claiming the session was saved. A crash or kill can still lose progress after the last successful save; that limitation is accepted and documented.

**The fictional world clock** (`world_data.world_time_milliseconds`, save v13):

- GameState owns the only runtime value. It is an absolute integer count since Day 1, 00:00, so midnight increments the derived day without resetting the stored value.
- It advances at `15,000` fictional milliseconds per real second — one fictional minute per four real seconds, or a full day per 96 real minutes — only while GameRoot's gameplay session is active and the tree is unpaused. It is separate from, and never changes the meaning of, `gameplay_time_seconds`.
- GameState synchronizes the runtime value into WorldData at each fictional minute and immediately before every coordinated save or session end. The existing five-second dirty autosave, explicit save, atomic primary/backup write, and guarded quit path remain the only persistence mechanisms.
- Fresh and pre-v13 saves start at Day 1, 18:00 (`64800000`). Valid non-negative integer v13 values restore verbatim. No system-clock/offline progression is used. Invalid or missing values resolve to the documented default without corrupting the previous save.

**The door-knock mission** (`story_data.intro_phone_call_finished`, `intro_door_knock_at_playtime`, `intro_door_knock_triggered`; executed by `res://scripts/Environments/Daniel House/DoorKnockEvent.gd`):

- `intro_phone_call_finished` is recorded by `PhoneEvent` only when the WHOLE opening conversation finishes normally (`_on_call_finished`). The answered milestone (`intro_phone_call_done`) keeps its original meaning and is never reinterpreted; the countdown condition is the finished fact, not "answered".
- When the conversation finishes, `DoorKnockEvent` schedules the knock: `intro_door_knock_at_playtime = gameplay_time_seconds + knock_delay_sec` (the authored export, 20 s by default), persisted immediately.
- When the threshold is reached, `intro_door_knock_triggered` is written exactly once and the knock/interaction become active.
- `intro_door_conversation_done` (v11) is still committed ONLY after the conversation finishes normally — never on press, UI creation, or an interrupted dialogue.
- Reload reconstruction order (first match wins): completed milestone -> triggered -> scheduled threshold (resume the REMAINING time; if already elapsed, knock immediately) -> phone answered without a schedule -> compatibility repair -> otherwise locked before the phone.
- **Compatibility policy and unavoidable ambiguity:** an answered phone without a stored knock deadline can occur in legacy saves through v11 or when a current-version save is interrupted during the opening call. An answered milestone does not prove the full conversation finished. The documented compatibility repair records `intro_phone_call_finished`, schedules ONE fresh full countdown from the current gameplay time, and persists it. PhoneEvent suppresses replay once answered. This is intended to avoid a progression softlock; current end-to-end runtime behavior must be verified rather than guaranteed.
- **Interruption policy:** quitting during the stranger conversation never marks it complete (the milestone write happens only on normal completion); the reload lands in the triggered/knocking state, so the stranger can be interacted with again immediately, without waiting through the original countdown, and the conversation restarts from its beginning (no dialogue-line checkpointing exists and none is invented).
- **Knock-delay export changes:** the stored threshold is authoritative for an already-scheduled countdown; changing `knock_delay_sec` affects only countdowns scheduled after the change.
- **Audio is unchanged:** the knock stays a spatial child of `DoorKnockEvent`, repeats without overlapping playback, stops immediately on interaction, and is silent in the exterior zone.

### Backup recovery safety

When GameState loads from backup, a recovery guard prevents copying the known-corrupt primary over the valid backup. Recovered data is staged and atomically replaces the primary; the valid backup remains intact until that write succeeds. A failed recovery write does not clear the guard or claim success.
6. Preserve primary/backup recovery and atomic-save behavior.
7. Write the migrated format only after the migrated in-memory state has been validated.
8. Avoid adding unrelated gameplay flags or a future mission system as part of the migration.
9. Be tested against fresh saves, existing version 7 saves, malformed saves, backups, and interrupted/failed writes as far as the available test setup permits.

Never bump the save version simply because a script was moved to another file. Bump it when the serialized schema or required migration behavior changes.

### Save-failure feedback, write protection, and save archival (SAV-1..SAV-5 repair)

This subsection documents the controlled save-system repair. It was implemented under a task-specific no-runtime-testing restriction — code-level behavior, pending the repair report's runtime test plan. That historical restriction does not apply to later authorized implementation or validation tasks.

**Feedback and notifications (SAV-2).** `GameState` records the reason of its most recent failed save (`get_last_save_failure_reason()`), the load outcome, and the blocked-write condition. The single `SaveStatusUI` scene (created lazily as a child of GameState) surfaces them: a bottom-center banner that persists while saving is failing or blocked and clears with a short PROGRESS SAVED notice after a later successful save; one-shot notices for backup recovery and archived unreadable files (announced once per outcome value, never repeated); and the quit-failure prompt described below. Because the surface is owned by the persistence AutoLoad it works in the Main Menu, gameplay, the paused Pause Menu, transitions and shutdown; a boot-time load failure is pulled from `get_load_notice()` when the UI first appears (the boot load precedes every scene).

**Failed writes (SAV-2 / SAV-4 / SAV-5).** The save path is unchanged through staging and flush, then re-opens and re-parses the staged `.tmp` file with the same parser the loader uses — SAV-5 read-back: valid JSON document, exact current version, all four module sections — BEFORE the backup rotation touches the primary; a staged file that cannot be proven good fails the save with the existing save left untouched. `reset_progress()` returns whether the wipe was actually persisted and keeps the snapshot dirty after a failed write, so the autosave retry can still commit the player's New Game intent.

**Newer-version saves (SAV-1).** An unsupported future save is still never loaded, overwritten or archived; writes stay blocked. The block now has a read-only status API (`is_saving_blocked()`, `is_save_blocked_by_newer_version()`), is logged and reported once per block instead of on every attempt, and autosave skips it entirely (ordinary I/O failures keep their existing retry cadence). The Main Menu Quit button and the Pause Menu Exit button no longer require a successful write while blocked: Quit routes through `request_quit()` (explain, then quit-without-saving or cancel) and Pause Exit returns to the Main Menu without writing.

**Both sources unusable (SAV-3).** Every existing file's failure is classified (missing / access error / invalid contents / future version). Content-invalid files are archived under `user://save_archive/` as `<name>--<timestamp>.corrupt` (unique, verified, never touched by the normal save paths) before a fresh profile may write; files that merely could not be read (access/lock errors) are never archived and instead disable writing — the same protection applies when an archival attempt fails — so the originals cannot be overwritten. A future-version document is simply left completely alone.

**Quit and ALT+F4 (SAV-2 D).** `application/run/auto_accept_quit` is disabled, so the window close request is delivered to GameState (the documented desktop close-request lifecycle) instead of quitting automatically. `request_quit()` flushes a dirty snapshot and quits on success; on failure — or while blocked — it shows the SaveStatusUI prompt with retry / exit-without-saving / cancel. Exit-without-saving performs no write at all, so the last valid primary and backup files are preserved; a second close request cannot start a recursive loop.

**Stale temp files (SAV-6) — intentionally unchanged.** A stale `.tmp` file is ignored by the loader and replaced by the next save. Blind startup deletion was explicitly not added: multiple simultaneous game instances are possible, so no safe automatic cleanup could be proven.

**Transition safeguard (XSY-4) — context note.** Not persistence, recorded here for the repair: `ZoneTransition`'s fade waits are now bounded exactly like `TransitionExecutor`'s established 5-second timeout, and `TransitionScreen.fade_to_normal()` self-heals after that timeout (hides the overlay, clears the transitioning state, drops the pause blocker, emits `transition_ended`), so a dropped fade completion can neither suspend a transition nor leave the screen permanently black. The scripts' header comments are the detailed reference.

**Remaining limitations.** All of the above is source-level. Runtime behavior — the notifications in each context, ALT+F4 choices, archival under real I/O failures, read-back behavior — still requires execution with disposable profiles (see the repair report's Section 11 checklist). Deliberately not added: checksums, a transaction framework, multiple backup generations, or any second save writer.

### Save path location

The script files and the player's save files are deliberately different things:

- Architecture and source code belong in `res://scripts/Global/GameData/` and `res://scripts/Global/GameState.gd`.
- Runtime save files remain in the existing `user://` locations.

Do not put real player saves inside the project's source-code folder or commit user save files as game assets.

### Environment identity (approved Policy A — implemented in save version 10)

The schema stores the player's location as `player_position` plus two independent identifiers:

- `player_data.current_zone_id` — a globally unique **camera-zone** id (`environment_a` / `environment_b` today), consumed by `CameraZoneSync` / `ZoneRegistry`.
- `player_data.current_environment_id` — the stable logical **environment** id (`"home"` today), consumed by the gameplay session host (`res://scenes/game/game_root.tscn` + `res://scripts/game/game_root.gd`) to decide which environment scene to load.

Environment ids are lowercase snake_case, must match the keys of `GameRoot.ENVIRONMENT_SCENES`, are never file paths, and are never renamed once shipped. Zone ids stay globally unique forever; new zones should use namespaced ids (e.g. `home.living_room`) while the existing `environment_a` / `environment_b` ids remain frozen for save compatibility.

Rules (approved policy and latest documented implementation):

- **Legacy saves:** every supported save version <= 9 (flat or grouped) acquires `"home"` only through the version 10 migration in `GameState._migrate_if_needed()` — never a silent default anywhere else.
- **New profile default:** a genuinely new save stores an empty identity until the session commits its starting environment through `GameState.set_active_environment()` after a successful environment load.
- **Invalid-environment handling (Policy A):** GameRoot must reject an unregistered nonempty identity or an empty identity alongside a saved player location rather than silently falling back to Home. The approved policy is to preserve existing save data without recovery writes. The later accuracy audit identified a possible startup-write gap: `CameraZoneSync` can run before GameRoot validates environment identity and may save a default or inferred zone. The runtime impact remains unverified; do not claim an unconditional no-write guarantee. Investigate this only in a separately scoped task.
- **Local vs cross-environment update:** `set_player_location(pos, zone_id)` remains the local-teleport commit and preserves the stored environment identity; `set_player_location_in_environment(pos, zone_id, environment_id)` is the atomic combined commit (one module change, one save) reserved for cross-environment arrival, and its position/zone signals are emitted only after all three fields are updated so synchronous listeners never observe a mixed state.
- **Selection without leakage:** `set_active_environment(environment_id)` updates the identity and marks the snapshot dirty without forcing an immediate disk write; an empty id is rejected.

The cross-environment transition service itself — and any second loadable environment — is **not implemented**; it remains a separately authorized phase.

---

## 11. Reset and New Game Rules

A New Game/reset operation must reset all persistent data modules through one coordinated path in GameState.

It must not leave a mixed state in which, for example, the inventory is cleared but an old story decision or world-state flag remains unintentionally.

Follow the existing `reset_progress()` ordering and signal behavior unless an audited, tested migration establishes a necessary change. The existing implementation deliberately saves the reset state before emitting reset signals to reduce the risk of a listener immediately re-saving stale data. The SAV-4 repair keeps that ordering but makes the result honest: `reset_progress()` now returns whether the wipe was actually persisted; a failed write keeps the snapshot dirty for the autosave retry, is surfaced through the save-failure feedback, and is never presented as a successfully persisted New Game.

Do not use `reset_progress()` casually for testing, and never destroy a developer's real saved progress just to validate a feature. Use a disposable test profile or isolated test data when possible.

Transient runtime values—active tweens, temporary dialogue UI, current sound playback, camera animation progress, and similar values—should be reset by their owning runtime systems, not serialized merely because a New Game is starting.

---

## 12. Rules for Adding New Persistent Data

Before adding a new persistent field:

1. Determine which of the four modules owns it.
2. Search for an existing equivalent field to prevent duplicate sources of truth.
3. Determine whether it is genuinely persistent or only runtime state.
4. Define a stable key/identifier and a safe default.
5. Confirm how the value is serialized and validated.
6. Determine whether an old save needs a migration.
7. Check New Game/reset behavior.
8. Check whether existing signals or systems need to react to it.
9. Add tests or concrete validation steps.
10. Update this README if the ownership boundaries, public APIs, schema, or migration rules change.

### Explicit approval restriction

The current `GameState.gd` contains an explicit note prohibiting implementation of the future mission system or the addition of new mission save data before the mission architecture has been designed and explicitly approved.

This README does not cancel that restriction.

Do not add arbitrary mission data, generic mission registries, visitor outcomes, Imposter assignments, ending structures, or future event flags just because the data modules can accommodate them. Add only what the current authorized feature actually needs and what the approved architecture permits.

For a requested feature, the AI agent should select the appropriate module itself. It should not ask the developer to guess which script is responsible unless the project is genuinely ambiguous and the decision would materially change the design.

---

## 13. AI Agent Workflow — Mandatory

For every task touching persistent data or related architecture, the agent must:

### Before editing

1. Read the relevant sections of this README and any referenced persistence contracts needed for the current task. Read the complete guide for broad persistence, migration or recovery changes; unrelated UI or visual tasks do not require this guide.
2. Inspect `project.godot` to verify actual AutoLoad registrations and resource paths.
3. Inspect the current `GameState.gd` and the relevant data module(s); do not rely only on this document.
4. Search the project for every use of affected properties, methods, signals, save keys, resource paths, and scene references.
5. Identify which files actually exist and which are merely planned.
6. State a short implementation plan internally or in the work report, and choose the smallest safe change that satisfies the task.

### While editing

- Modify only files needed for the authorized task.
- Preserve unrelated functionality and public APIs.
- Do not invent methods, autoloads, scene nodes, resources, or save fields.
- Do not replace whole scripts when a smaller patch is sufficient.
- Do not remove code just because it appears obsolete without proving its references and obtaining authorization where required.
- Do not make unrelated save-format changes.
- Do not add an AutoLoad just to make a script easier to access.
- Do not create more manager/data scripts without a concrete ownership reason.
- If actual code contradicts the expected architecture, pause the risky change, document the conflict, and use the safest compatible approach within the task scope.

### After editing

- Check modified GDScript and scene/resource files for parse errors using the actual project's Godot setup (target: 4.7.1-stable) when available.
- Check resource paths, node paths, signal connections, and AutoLoad names.
- For save changes, test fresh save/load, existing-save compatibility, New Game/reset, backup recovery, and malformed-data handling where feasible.
- For modules, confirm the module does not write files directly and that GameState coordinates persistence.
- Run relevant runtime/regression checks; do not rely on reading code alone when a test can reasonably be performed.
- Report exact files changed, actual tests run, results, and unresolved limitations.
- Never state that a test passed unless it was actually run.

The developer wants AI agents to identify and update the correct files independently. Do not require the developer to read source code or manually name the file to edit when the request and this architecture make the responsibility discoverable.

A README cannot force every tool to discover itself automatically. The agent must be instructed in the task or project-level coding instructions to consult this document before work.

---

## 14. Testing and Quality Standard

The target is a professional, maintainable Steam-release project. The data system should be tested as a critical foundation because corruption or regression can affect an entire playthrough.

At minimum, validate the relevant cases whenever changing persistence:

- New game with no existing save.
- Normal save and load.
- Saved player position and current zone restored correctly.
- Autosave and explicit-save behavior preserved.
- Existing version 7 save loads without losing progress during migration.
- Missing or malformed optional fields safely default as designed.
- Corrupt primary save attempts backup recovery.
- Unsupported future save version is not silently overwritten/downgraded.
- New Game resets all intended modules consistently.
- Existing systems still receive their expected signals.
- Failed writes do not falsely report success.
- The game can continue working when optional UI listeners are absent.

Not every task requires rerunning every test, but every task must run checks proportionate to its risk. Save schema changes require broader validation than a comment-only change.

Do not claim the system is bug-free. Record the remaining risks and untested behavior accurately.

### Migration validation performed for the v8 implementation

Disposable unique `user://` paths were used for fixture tests; fixtures did not reuse the developer's primary save paths. Tested: fresh defaults; v7 flat-field migration and grouped v8 write; v6 objective-announcement backfill; v8 grouped-field restore/round-trip; malformed module and position defaults; corrupt primary plus valid backup recovery (backup bytes remained unchanged while recovered primary became v8); future-version primary with a valid older backup (both files remained unchanged and all writes were blocked); failed temporary-file open emitted `save_failed` and did not emit `save_succeeded`; coordinated location save emitted position/zone signals and saved once; frequent position updates only dirtied state; reset saved before reset signals. Validation ran with Godot 4.7.1; a Godot 4.5 executable was not available, so 4.5-specific execution remains unverified.

During editor validation startup, the active GameState AutoLoad also naturally migrated the developer's existing v7 save through its normal load path. The v8 primary was inspected and matched the prior valid fields; the rolling backup remains the original v7 document. It was not used as a disposable test fixture.

### Environment-identity (v10) validation performed for the Phase P1 implementation

`res://tests/environment_identity_test.gd` (112 checks, all passing) ran on Godot 4.7.1 against an isolated user-data profile (`HorrorEnvIdentityTest`). The isolation bootstrap redirects `application/config/name` in the main-loop script's `_init()`, so the boot-time GameState load ran against the disposable profile — never the developer's real save. The real save, backup, and settings files were SHA-256 + mtime fingerprinted before and after the run and were byte-unchanged; the developer's save therefore remains v9 until the updated build is next launched, at which point the normal v10 migration upgrades it (backup rotation included, as with the earlier v7 -> v8 upgrade).

Verified: fresh-profile defaults with no unintended writes; v6/v7/v8/v9 flat and grouped migration preserving every validated gameplay field, with the pre-v7 announcement backfill and the v9 intro-phone milestone intact; the v10 environment-identity backfill for every legacy version; v10 load and explicit-save round-trip; backup recovery during migration (valid backup left byte-identical, recovered primary rewritten as v10); future-version (99) load rejection with blocked writes and a byte-unchanged primary; malformed module data defaulting safely; an unchanged-v10 load performing no write (mtime and byte comparisons); atomic `set_player_location_in_environment()` updates whose synchronous position/zone listeners observe the fully updated zone and environment (no mixed state); empty-environment-id rejection on both new APIs; `set_active_environment()` marking dirty without an immediate disk write; reset clearing the identity; GameRoot starting Home for a new profile and committing the identity; GameRoot restoring Home at a saved position; and GameRoot failing loudly — loading nothing and writing nothing — for an unregistered identity and for an empty identity alongside a saved location.

The startup no-write result above describes that historical test configuration, not an unconditional current guarantee. See the Policy A startup-write limitation in section 10.

### Gameplay clock + door-knock timing (v12) validation

On 2026-11-29, the relevant main-loop harnesses ran on Godot 4.7.1 against isolated `user://` profiles. `res://tests/environment_identity_test.gd` passed **139/139** checks with current v13 migration expectations. `res://tests/door_knock_test.gd` completed **88/98** checks. At the time of that run, its ten failures were attributed to `DoorKnockEvent.phone_event_path` resolving to `../D`, which did not expose `PhoneEvent.intro_call_finished`. The later accuracy audit reported that Home now references the real phone node. This historical run remains 88/98; no fresh door-knock test result is established by that audit.

### World-clock (v13) validation performed for Stage B

`res://tests/world_clock_test.gd` passed **27/27** checks against its isolated profile: Day 1 18:00 defaults, the approved rate, day-rollover formatting, v12-to-v13 migration, malformed-value fallback, live session-only advancement, paused/inactive freeze, periodic autosave, session-end flush, HUD binding, and Home's six clipped panes. Manual visual and interaction testing remains appropriate before release.

### Save-system repair (SAV-1..SAV-5, XSY-4) validation — NOT YET RUN

The controlled save-system repair was implemented under a historical task-specific no-runtime-testing restriction: source-level inspection and static checks only, no engine execution. Changed or added: `GameState` (per-file failure classification, archival-before-fresh policy, blocked-write status API, guarded quit, staged-file read-back, honest reset result), `SaveStatusUI` (new feedback scene), the Main Menu quit path, the Pause Menu exit path, the Name Entry reset flow, `ZoneTransition` / `TransitionScreen` bounded fades, `project.godot` (`application/run/auto_accept_quit = false`), and the diagnostic harnesses noted below. Every behavior described in section 10's repair subsection remains runtime-unverified; execute the repair report's Section 11 checklist with disposable profiles (and fingerprint the real save profile before and after) before relying on it.

### Diagnostic profile isolation (SAV-7)

Diagnostics that ran as scenes could boot GameState against the developer's real save profile before any isolation could take effect — a scene is instantiated after the autoloads, which is too late for the `_init()` redirect. `tests/door_walk_test.gd`, `tests/indicator_door_test.gd` and `tests/transition_visual_test.gd` are now SceneTree main-loop harnesses whose `_init()` redirects `application/config/name` to a disposable profile before the autoloads are added (the same proven mechanism `environment_identity_test.gd` and `door_knock_test.gd` already use); run them with `--script`. Their former scene wrappers now refuse to execute and point at the harness instructions (`tests/diagnostic_scene_guard.gd`). `scripts/_codex_validate_interaction_complete.gd` received the same `_init()` isolation. None of these has been executed since conversion.


---

## 15. Scope and Change Control

This document defines the data architecture. It is not permission to perform a broad refactor whenever an unrelated feature is requested.

The following need an explicit, scoped task:

- Replacing or renaming the `GameState` AutoLoad.
- Changing the save file format or incrementing the save version.
- Adding new persistent gameplay systems or mission data.
- Changing existing save recovery or backup behavior.
- Adding/removing an AutoLoad.
- Moving a large set of existing properties or signals across modules.
- Removing a compatibility method or changing a public API.

Migration should be incremental and testable. A completed migration must update this README so that it reflects the actual code—not merely the intended design.

---

## 16. Quick Decision Guide for Future Requests

When the developer asks to add something, the agent should classify it automatically:

- **Player's saved coordinates/name/zone/environment identity:** `PlayerData.gd` (implemented; mutate through GameState's compatibility API — the environment identity additionally has its dedicated selection/commit APIs).
- **Item ownership, quantity, or item consumption:** `InventoryData.gd` (placeholder only; do not add gameplay without approval).
- **Objective, approved story event, narrative choice, or ending progress:** `StoryData.gd` (existing supported fields only; subject to the mission-system restriction).
- **Persistent door/switch/environment change:** `WorldData.gd` (existing persistent world fields only).
- **Save files, backups, loading, migrations, coordinated reset, and persistence signals:** `GameState.gd`.
- **A transient interaction, dialogue presentation, camera zoom, sound playback, or animation:** its existing scene/script or owning runtime system, not automatically a data module.
- **A reusable Area2D whose response changes as the story progresses:** the Area2D/local interaction initiates the interaction; use the appropriate data modules for facts and approved shared story-resolution logic for cross-event branching.

If a feature crosses categories, each module should own only its own data. GameState should coordinate the save snapshot. Runtime behavior should remain in the appropriate gameplay system.

Do not make the developer select the file. Inspect the project and determine it.

---

## 17. Definition of Done for the Data Architecture

The architecture is not considered implemented merely because the four module files exist.

It is complete only when:

- The actual project has the documented folder and scripts.
- `GameState.gd` owns and initializes the modules correctly.
- The modules have consistent serialization, load, and reset contracts.
- Only GameState coordinates disk writes and recovery.
- Existing public GameState references remain functional or have an explicitly approved replacement plan.
- Supported flat v7 and older saves continue to map into grouped data without losing validated progress; their next successful save writes current schema v13. The v7-and-earlier objective-announcement backfill is preserved.
- Saves from every supported version <= 9 (flat or grouped) acquire `current_environment_id == "home"` through the version 10 migration; saves at v10 and later keep their stored identity subject to existing validation, and an unregistered or missing identity fails the session loudly instead of loading Home.
- Grouped v8 saves remain loadable; if `intro_phone_call_done` is absent in a save through v8, it defaults to `false`. If `intro_door_conversation_done` is absent in a save through v10, it defaults to `false` (the version 11 milestone). If the v12 fields are absent in a save through v11, they default to `0.0` / `false` / not-scheduled / `false`, and a pending legacy door mission is continued by the documented `DoorKnockEvent` repair at load. If `world_time_milliseconds` is absent in a save through v12, it becomes the approved Day 1, 18:00 default during the v13 migration.
- New Game/reset clears the intended persistent state consistently.
- AutoLoad registration is verified in `project.godot`.
- Save/load and relevant regression tests are actually run and their results recorded.
- This README matches the final implementation and no longer describes implemented files as merely planned.

**Final principle:** Keep The VEIL's persistent data easy for the developer and AI agents to locate, easy to extend, and hard to break. Use one coordinated save system, clear data ownership, small targeted changes, documented migration rules, and real validation—without adding complexity that the game does not yet need.
