# THE VEIL — Historical Transition and Camera Architecture Notes

> **Status:** Historical implementation record and tutorials, not a current task or authoritative live setup guide. The original report below is retained for reference. Verify actual source paths, APIs, scene ownership and behavior before reusing its examples.

## Current context from the later accuracy audit and subsequent development

- GameRoot owns the gameplay session and active environment slot. Home (`home`) is the registered environment identified by the audit; `environment_a` and `environment_b` are its Living Room and Exterior camera zones, not separate loadable environments. The generic local zone-transition tutorial below does not establish a complete cross-environment travel system.
- ZoneDefinition resources store authored limits, but the later audit identified multiple runtime limit writers: CameraZoneSync, TransitionExecutor and FollowCamera (including room-art-derived limits). ZoneTransition also retains its generic travel flow. Inspect the relevant live path rather than assuming exclusive ownership.
- DialogueUI references below are historical. The retained legacy scene was not found in active use by the audit; current dialogue/choice presentation uses InteractionChoiceUI. The Home exit perspective view was subsequently extended with EXIT/STAY choices; verify the current implementation before changing it. The Exterior entry uses the established local travel flow. Do not recreate the old door prompt or replace the current perspective interaction based on these tutorials.
- The latest audited save schema is v13. Consult `res://scripts/Global/GameData/README.md` for current persistence policy, including the potential CameraZoneSync startup-write gap. Use isolated profiles for testing.
- These notes do not authorize implementation, refactoring or audits outside the current task. Historical paths and examples are deliberately preserved; verify live casing and resource references.

---

# What was wrong (historical report)


The old transition setup mixed three jobs into each doorway script: moving the player, changing camera limits, and saving progress. `ExitOutside.gd` and `EnterHouse.gd` each hardcoded destination positions and camera bounds, so every new door would have needed another custom script or another copy of the same numbers.

The live reload bug was wiring, not just data. `GameState.gd` already saved `current_zone_id` and emitted `zone_changed`, and `CameraZoneSync.gd` already existed to listen for that signal, but the actual `Player.tscn` did not have a `CameraZoneSync` node attached. After a restart the player position could load into the exterior while the camera kept whatever limits were baked into the player camera scene.

The old `CameraZones.gd` dictionary was also not scalable. A shared script full of numeric bounds is hard for a designer to tune, easy to mistype, and risky once the game has many zones.

# What changed (historical)

- `res://Scripts/Zones/ZoneDefinition.gd`: new `Resource` type for one zone. This is where a zone id, display name, and camera limit numbers live.
- `res://Resources/Zones/environment_a.tres`: zone data for the house living room. It preserves the existing saved id `environment_a` for compatibility.
- `res://Resources/Zones/environment_b.tres`: zone data for the house exterior. It preserves the existing saved id `environment_b` for compatibility.
- `res://Scripts/Zones/ZoneRegistry.gd`: loads all zone resources under `res://Resources/Zones` and applies them to cameras by id.
- `res://Scripts/Global/CameraZones.gd`: kept only as a compatibility wrapper. It no longer owns a hardcoded dictionary.
- `res://Scripts/Transitions/ZoneTransition.gd`: new reusable `Area2D` transition script. It handles player filtering, conditions, optional events, fade, teleport, camera update, and save.
- `res://Scripts/Transitions/Conditions/TransitionCondition.gd`: base resource for pluggable transition gates.
- `res://Scripts/Transitions/Conditions/GameStateBoolCondition.gd`: condition resource that checks a bool property on `GameState`, for example `power_turned_on`.
- `res://Resources/Transitions/Conditions/power_turned_on_required.tres`: example condition resource for a powered door.
- `res://Scripts/Transitions/Events/TransitionEvent.gd`: base resource for pluggable pre/post/rejection events.
- `res://Scripts/Transitions/Events/DialogueTransitionEvent.gd`: event resource that uses the existing `DialogueUI` autoload.
- `res://Scripts/Transitions/Events/PromptTransitionEvent.gd`: event resource that shows a prompt through the existing `DialogueUI`.
- `res://Resources/Transitions/Events/example_locked_prompt.tres`: example rejection prompt resource.
- `res://Scripts/Global/GameState.gd`: added `set_player_location(pos, zone_id)` so a teleport saves position and zone together through the existing atomic save system.
- `res://Scripts/Characters/Daniel/CameraZoneSync.gd`: now reads zone resources through `ZoneRegistry`, supports a default zone, and can infer a missing zone from a saved position for older saves.
- `res://Scenes/Characters/Daniel/player.tscn`: added the missing `CameraZoneSync` child, assigned the default zone resource, added the player group, and removed baked camera limits from the camera node.
- `res://Scenes/Environments/Home/home.tscn`: converted the house and outside doorway areas to `ZoneTransition.gd`, assigned destination zone resources, added spawn marker nodes, and removed the old direct signal connections for those two transitions.
- Removed obsolete doorway scripts and stale temporary scene files: `ExitOutside.gd`, `EnterHouse.gd`, their `.uid` files, and old `home.tscn*.tmp` files.

I chose individual `.tres` zone resources because they scale cleanly to 50+ zones: each environment owns its own data file, artists can tune numbers in the Inspector, and no one has to edit a shared script dictionary to add a new area. I did not add a new autoload for zones, so there is no new autoload/class_name collision. `ZoneRegistry` is a plain global class, not a singleton.

The save format did not change. `current_zone_id` already existed at save version 6, so there was no version bump. For older saves that have a position but no zone id, `CameraZoneSync` tries to infer the zone from the saved position and then saves the inferred zone id.

# System architecture overview (historical)

Camera limits are defined and edited only in `ZoneDefinition` resources under `res://Resources/Zones`. For the current example, edit `environment_a.tres` and `environment_b.tres`. Do not put camera limits in `EnterHouse.gd`, `ExitOutside.gd`, `ZoneTransition.gd`, or `CameraZoneSync.gd`.

Teleport flow:

1. The player enters an `Area2D` with `ZoneTransition.gd`.
2. The trigger checks the body is the player by group or fallback node name.
3. Each assigned `TransitionCondition` resource runs. If one fails, the trigger emits `condition_rejected` and runs rejection events or the condition's rejection message.
4. The trigger emits `transition_started`, then runs any assigned pre-transition events. `DialogueTransitionEvent` uses the existing `DialogueUI`.
5. If `use_fade` is on, the trigger calls the existing `TransitionScreen` autoload and waits until the screen is black.
6. The player is moved to the assigned destination marker or fallback position.
7. `GameState.set_player_location()` saves the new position and destination zone id together.
8. Camera limits are applied from the destination `ZoneDefinition`. `CameraZoneSync` also listens to `GameState.zone_changed`, so the camera is restored after load.
9. The trigger emits `after_teleport`, runs post-transition events, fades back in, and emits `transition_finished`.
10. On the next game load, `GameState` emits `player_position_changed` and `zone_changed`; the player moves to the saved position and `CameraZoneSync` reapplies that saved zone's limits.

# Historical tutorial: creating a simple local teleport (no events)

Example: House to Backyard.

1. In the FileSystem dock, open `res://Resources/Zones`.
2. Right-click the folder and choose `New Resource`.
3. Pick `ZoneDefinition`, then save it as `house_backyard.tres`.
4. Select `house_backyard.tres` and fill in the Inspector:
   - `Zone Id`: `house_backyard`
   - `Display Name`: `House Backyard`
   - `Camera Limit Left`, `Camera Limit Top`, `Camera Limit Right`, `Camera Limit Bottom`: enter the real camera bounds for that area.
5. Open the environment scene that contains the doorway.
6. Add a `Marker2D` where the player should appear after teleporting. Name it `BackyardSpawn`.
7. Add an `Area2D` for the doorway trigger, or select an existing doorway `Area2D`.
8. Add a `CollisionShape2D` under the `Area2D` and size it to cover the doorway.
9. Attach `res://Scripts/Transitions/ZoneTransition.gd` to the `Area2D`.
10. In the Inspector on the `Area2D`, set:
    - `Destination/ destination_zone`: `house_backyard.tres`
    - `Destination/ destination_marker_path`: the `BackyardSpawn` marker
    - `Flow/ use_fade`: on if you want the fade, off for instant movement.
11. Make sure the player scene still has the `player` group and a child named `Camera2D`.
12. Run the scene and walk into the trigger. The player should fade, move to `BackyardSpawn`, save `house_backyard`, and get the backyard camera limits.

# Historical tutorial: teleport with custom events or conditions

Example: a door stays locked until `GameState.power_turned_on` is true, then plays dialogue before teleporting.

1. Create or reuse a destination `ZoneDefinition` in `res://Resources/Zones`.
2. Create the doorway `Area2D`, collision shape, and destination `Marker2D` as in the simple teleport tutorial.
3. Attach `res://Scripts/Transitions/ZoneTransition.gd` to the doorway `Area2D`.
4. In the Inspector, assign `destination_zone` and `destination_marker_path`.
5. In the FileSystem dock, open `res://Resources/Transitions/Conditions`.
6. Use the existing `power_turned_on_required.tres`, or right-click and choose `New Resource`, then pick `GameStateBoolCondition`.
7. For a new condition resource, fill in:
   - `Property Name`: `power_turned_on`
   - `Expected Value`: on
   - `Rejection Message`: `The door will not open without power.`
8. Select the doorway `Area2D`.
9. In `Conditions And Events/ conditions`, add one array element and assign the condition resource.
10. To add a locked prompt instead of using only the condition message, add a `PromptTransitionEvent` resource to `rejection_events`.
11. To add pre-teleport dialogue, create a `DialogueTransitionEvent` resource and fill:
    - `Dialogue Id`: a unique id, such as `backyard_warning`
    - `Wait Until Finished`: on
    - `Lines`: dictionaries with the same shape used by the existing `DialogueUI`, for example `{"speaker": "Daniel", "text": "I should not go out there."}`
12. Assign that dialogue resource in `pre_transition_events`.
13. Run the scene. When power is off, the rejection response runs. When power is on, the dialogue runs first, then the fade and teleport happen.

For one-off custom logic without editing shared scripts, connect the `before_teleport`, `after_teleport`, `transition_started`, `condition_rejected`, or `transition_finished` signals from that doorway instance to a local scene script. If you need script inheritance instead, subclass `ZoneTransition` and override `_can_transition()`, `_before_teleport()`, `_after_teleport()`, or `_on_transition_rejected()`.

# Historical example: adding zones (not a complete cross-environment implementation)

1. Create a zone resource in `res://Resources/Zones`, for example `forest_path.tres`.
2. Set `Zone Id` to a stable id such as `forest_path`. Do not reuse an existing id.
3. Set `Display Name` to a readable name such as `Forest Path`.
4. Set the four camera limits to the exact bounds the camera is allowed to show.
5. Save the resource.
6. In the environment scene, add one or more destination `Marker2D` nodes for spawn points.
7. Add `Area2D` transition triggers where needed and attach `ZoneTransition.gd`.
8. Assign the destination zone resource and marker on each trigger.
9. Test every route both directions. If A to B to A restores the old camera limits, the zone ids and resources are wired correctly.

# Historical troubleshooting

- Error says `destination_zone is not assigned`: select the doorway `Area2D` and assign a `ZoneDefinition` resource in the Inspector.
- Error says `set destination_marker_path or fallback_destination_position`: assign a `Marker2D` spawn point, or set a non-zero fallback position.
- Error says `unknown zone_id`: the saved zone id or trigger zone id does not exist under `res://Resources/Zones`.
- Camera does not move to the right bounds after loading: open `res://Scenes/Characters/Daniel/player.tscn` and confirm it has a child node named `CameraZoneSync` with `default_zone` assigned.
- Error says `Player Camera2D child was not found`: the player scene must keep a child named exactly `Camera2D`, or every script that expects that name must be updated together.
- Door does nothing: make sure the player body is in the `player` group or still named `player`, and make sure the `Area2D` has a collision shape.
- Locked door always rejects: check the condition resource's `Property Name` exactly matches a bool property on `GameState`, for example `power_turned_on`.
- Dialogue event does not start: check the `Lines` array matches the existing `DialogueUI` format and that no other dialogue is already active when the trigger fires.
- Fade does not happen: confirm `TransitionScreen` is still listed in `project.godot` under `[autoload]`.
- Old saves without `current_zone_id`: the sync script will try to infer a zone from the saved position. If the position is outside all zone bounds, assign a correct zone by entering a transition once or adjust the relevant zone resource bounds.

