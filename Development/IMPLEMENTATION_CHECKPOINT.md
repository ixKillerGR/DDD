# THE VEIL — Home Environment checkpoint

**Priority A complete · 10 of 10 authorized requirements verified · Godot 4.7.1-stable · 2026-12-03**

The kitchen, bathroom, Alex’s bedroom and upstairs hallway are playable rooms within the registered `home` environment. The physical computer and bed anchors are ready for their owning systems to connect. The Environment prerequisite for the separately authorized Computer phase has passed.

Scope and authority come from the Priority A implementation request, the master brief, root `AGENTS.md` and `Contiunous Of The Game/TilesSpritesEnvironment/Readme.md`. The working directory was `C:\horror`, without a Git checkout. The original Home scene had SHA-256 `7E22B4AF6528C3D96FCCA1FB85457E20A49DA8317904B2BDDF196416817DB81C`. The verified integrated scene has SHA-256 `78AE56F13BEE062A75E23754176C86862C425D269CD5F9AF74B87E79ABA79BFE`.

## Acceptance record

| ID | Environment requirement | Status | Evidence |
|---|---|---|---|
| A1 | Establish baseline, sources and layout | VERIFIED | The designated source folder was empty. Four copies of the living-room image and the old placement markers established room centers, desk and bed intent, and stair handedness. Baseline lighting, knock and environment identity suites passed before migration. |
| A2 | Present distinct, replaceable artwork at Alex’s scale | VERIFIED | All 17 runtime PNGs resolve through their scenes. Checked dimensions, alpha, nearest filtering and the rendered rooms. Reviewed actual arrival frames from the Forward+ renderer. |
| A3 | Walk the kitchen and respect its fixtures | VERIFIED | Walked in and out of its left doorway, traversed the open floor, contacted the counter and refrigerator, and probed the perimeter with Alex’s collision shape. |
| A4 | Walk the bathroom and respect its fixtures | VERIFIED | Entered and returned to the hall. Approached the tub, toilet and basin on foot, checked their blocking faces and probed the perimeter. |
| A5 | Walk the bedroom and reach the bed | VERIFIED | Entered and returned to the hall. Checked the bookcase, nightstand, bed and perimeter. Interacted from the bedside approach. |
| A6 | Align stairs, rails and hallway | VERIFIED | Both ends are on the left. Walking into either side rail stopped Alex on that floor. Both stair approaches and the clear route between hall doors passed. |
| A7 | Verify all four paired routes | VERIFIED | Eight actual walk-in crossings. Each changed the saved zone, landed at the paired marker with clear feet, set camera limits, acquired and released the travel lock, and completed once. The graphical probe checked cover and reveal on all eight. |
| A8 | Migrate anchors, remove obsolete proxies and verify references | VERIFIED | Migration run with proxies disabled passed 149 assertions. Final runtime check found no `PlaceHolders` descendant and every Home collision shape had a valid shape and physics owner. Both reachable anchors emitted `interacted` once on input. The active scripts, scenes, resources and shaders contain zero references to the old grouping. |
| A9 | Preserve existing Home behavior and saved positions | VERIFIED | The old phone opened, the perspective EXIT choice reached the exterior, and exterior entry returned to the usual marker. Reloads in all four interiors, six living-room restore fixtures, and the six related regression suites passed. |
| A10 | Provide the handoff | VERIFIED | Integrated paths, source regions, geometry, replacement instructions and validation results are recorded below. |

Implemented but unverified **0** · Blocked **0** · Deferred within Priority A **0**. All 17 art assets have the separate status `TEMPORARY`. Final art direction remains the developer’s choice.

## Runtime scenes and interaction handoff

The scene entry point is `res://scenes/Environments/Home/home.tscn`. The location prefix below is the exact path under the gameplay scene, including the authored icons.

```text
GameRoot/WorldContainer/🏠 Home/📁 Environments/
```

| Room | Node under that prefix | Scene under `res://scenes/Environments/Home/` | Zone | World top-left of 500 × 500 artwork |
|---|---|---|---|---|
| Living room | `🛋️ LivingRoom` | `home.tscn` | `environment_a` | (347, 242) |
| Kitchen | `🍳 Kitchen` | `Rooms/Kitchen.tscn` | `home.kitchen` | (4651, −2469) |
| Bathroom | `🚿 Bathroom` | `Rooms/Bathroom.tscn` | `home.bathroom` | (2617, −2469) |
| Alex’s bedroom | `AlexBedroom` | `Rooms/AlexBedroom.tscn` | `home.alex_bedroom` | (390, −2469) |
| Upstairs hallway | `🪜 Upstairs` | `Rooms/Upstairs.tscn` | `home.upstairs_hallway` | (386, −667) |

**Computer.** `GameRoot/WorldContainer/🏠 Home/📁 Environments/🛋️ LivingRoom/🚪 Interactions/Computer_Area`. Connect to its existing `interacted()` signal. Its `InteractRange` has radius 44 around world (496, 483). Its child marker `Place` is at world (496, 511). Alex can approach the desk there and press Interact.

**Bed.** `GameRoot/WorldContainer/🏠 Home/📁 Environments/AlexBedroom/BedInteraction`. The same signal fires from the bedside. Its `InteractRange` has radius 46 around room-local (438, 236). Its `Approach` marker is at (438, 270). The physical blocker lives separately at `Bed/Footprint`.

The old `Computer_Area` and `Bed` had position and shape clues but no executable desktop or sleep callback. Their permanent replacements instance `res://scenes/Interaction/InteractingComponents.tscn`. The old `Kitchen`, `Bathroom`, `Alex_Bedroom`, `Upstairs_HallWay` and `Upstairs` proxies supplied layout and route information before removal. The existing top-level kitchen, bathroom and upstairs nodes retain their identities. Bedroom has its own room instance.

## Geometry, travel and save compatibility

Each new room owns `Bounds/North`, `South`, `West` and `East` under its `Bounds` static body. Their inside edges are y=210, y=480, x=12 and x=488. Fixtures block at their bases. Walk-in trigger shapes sit in front of the visible exit, with arrival markers inside the destination clear of its return trigger.

Each endpoint below names an Area2D with an `Entrance` shape and a sibling marker named `Arrive_<endpoint>`. A crossing lands at the listed marker on the opposite side. Coordinates are local to the owning room node. The living-room node has a world origin of (0, 0).

| Connection | First endpoint, trigger center → arrival marker | Paired endpoint, trigger center → arrival marker |
|---|---|---|
| Living room ↔ kitchen | `ToKitchen` (837, 563) → (799, 563) | `ToLivingRoom` (9, 312) → (49, 312) |
| Living room ↔ upstairs hallway | `ToUpstairs` (407, 590) → (407, 629) | `ToLivingRoom` (59, 450) → (59, 416) |
| Upstairs hallway ↔ bedroom | `ToBedroom` (45, 216) → (45, 251) | `ToHallway` (43, 473) → (43, 444) |
| Upstairs hallway ↔ bathroom | `ToBathroom` (432, 216) → (432, 251) | `ToHallway` (435, 473) → (435, 444) |

The 12-pixel-wide kitchen thresholds follow the visible side doors. The stair mouths are 83 and 82 pixels wide. Hall doors use 51 × 10 triggers and their reverse sides use 52 × 10. The kitchen’s living-room threshold moved inward from the provisional x≈859 clue to x=837 so Alex can enter it before reaching the existing edge. The lower stair mouth remains close to the provisional (404, 591) clue.

`res://scripts/Environments/Home/HomeRoomTraversal.gd` scopes Alex’s existing horizontal sprite clamp to the living room and restores the authored setting on Home teardown. It also checks the saved living-room footprint at gameplay startup against the new stair flight, two rails, desk and two automatic entrances. Overlaps use the existing `📍 SpawnPoints/LivingRoomDoorSpawn` at (597, 582). The reload test exercised the flight, a rail, desk and both entrance areas, plus a clear saved position at (788, 660) that retained its exact coordinates. Four interior reloads restored their own saved positions. Environment identity and persistence continue through the existing GameState and zone contracts.

Each new zone uses `res://resources/Zones/<zone ID>.tres` and bounds derived from its artwork. Travel uses the existing `ZoneTransition`, camera handling and transition screen. The exterior remains zone `environment_b` within `home`.

## Art and replacement index

No central placeholder index was present. This table is the Environment replacement record. All asset paths below start at `res://Assets/Textures/Environments/Home/`. Each filename stem is its logical asset ID. The room table supplies the owner scene and exact room node. Each sprite is drawn top-left at scale (1, 1), with nearest filtering and one source pixel per world unit before camera scaling. Each canvas is listed width × height, preserving its aspect ratio. The four backgrounds are opaque. All other entries have transparent pixels.

The selected existing sources are `Tiles/TopDownHouse_FurnitureState2.png` (208 × 288), `Tiles/HouseTile_Draft.png` (3436 × 1830) and the living-room reference `Room/Room.png` (500 × 500). The source column gives cropped rectangles as (x, y, width, height). Furniture was scaled and palette-matched for the three-quarter top-down view. The pictures come from the draft sheet at (1034, 878, 121, 137).

| Runtime PNG | Canvas | Display node within room | Top-left in room artwork | Source and geometry to review on replacement |
|---|---|---|---|---|
| `Kitchen/Kitchen_Background.png` | 500 × 500 | `Background` | (0, 0) | Authored shell with floor sampled from Room.png, left sill, rug, kitchen details and draft-sheet picture. Review bounds, side door, camera and fixtures. |
| `Kitchen/Kitchen_Counter.png` | 222 × 84 | `Counter/Artwork` | (81, 163) | Furniture sheet (65, 193, 30, 42) and (96, 193, 80, 42). `Counter/Footprint` 219 × 37. |
| `Kitchen/Kitchen_Refrigerator.png` | 54 × 120 | `Refrigerator/Artwork` | (319, 127) | Furniture sheet (34, 196, 27, 60). `Refrigerator/Footprint` 50 × 37. |
| `Bathroom/Bathroom_Background.png` | 500 × 500 | `Background` | (0, 0) | Authored tiled shell, mirror, towel, rug and threshold. Review bounds, lower-right exit, camera and fixtures. |
| `Bathroom/Bathroom_Tub.png` | 116 × 64 | `Tub/Artwork` | (35, 186) | Furniture sheet (82, 264, 42, 23). `Tub/Footprint` 108 × 37. |
| `Bathroom/Bathroom_Toilet.png` | 30 × 58 | `Toilet/Artwork` | (225, 185) | Furniture sheet (128, 257, 16, 31). `Toilet/Footprint` 23 × 31. |
| `Bathroom/Bathroom_Basin.png` | 44 × 66 | `Basin/Artwork` | (345, 175) | Furniture sheet (23, 258, 19, 29). `Basin/Footprint` 23 × 30. |
| `Bedroom/Alex_Bedroom_Background.png` | 500 × 500 | `Background` | (0, 0) | Authored paneling, boards, rug, lower-left threshold and draft-sheet picture. Review bounds, camera, bed reach and doorway. |
| `Bedroom/Bedroom_Bookcase.png` | 56 × 93 | `Bookcase/Artwork` | (40, 148) | Draft sheet (993, 116, 360, 602). `Bookcase/Footprint` 55 × 31. |
| `Bedroom/Bedroom_Nightstand.png` | 43 × 48 | `Nightstand/Artwork` | (309, 192) | Draft sheet (2247, 933, 220, 314) and authored lamp. `Nightstand/Footprint` 37 × 32. |
| `Bedroom/Bedroom_Bed.png` | 121 × 79 | `Bed/Artwork` | (367, 178) | Authored bed and bedding. `Bed/Footprint` 117 × 46 and `BedInteraction/Approach`. |
| `UpstairsHallway/Upstairs_Hallway_Background.png` | 500 × 500 | `Background` | (0, 0) | Authored paneling, boards, rug, two back-wall doors and draft-sheet pictures. Review bounds, camera, both doors and stair mouth. |
| `UpstairsHallway/Hallway_Console.png` | 85 × 54 | `Console/Artwork` | (245, 183) | Draft sheet (2741, 1408, 468, 299). `Console/Footprint` 82 × 27. |
| `UpstairsHallway/Hallway_Stairs.png` | 106 × 51 | `StairsDown/Artwork` | (6, 432) | Authored descending stair mouth. `Bounds/LeftStairRail`, `Bounds/RightStairRail` and `ToLivingRoom`. |
| `Room/LivingRoom_Stairs.png` | 119 × 208 | `Room/Stairs` | (0, 154) | Authored ascending stair. `🧱 RoomBounds/StairFlight`, `StairLeftRail`, `StairRightRail` and `ToUpstairs`. |
| `Room/Computer_Desk.png` | 76 × 76 | `Room/Desk` | (122, 177) | Draft sheet (1755, 897, 392, 351) with authored CRT and keyboard. `🧱 RoomBounds/DeskFootprint` 76 × 41 and `🚪 Interactions/Computer_Area`. |
| `Room/LivingRoom_Kitchen_Threshold.png` | 21 × 82 | `Room/KitchenThreshold` | (479, 279) | Authored side-door sill. Review `ToKitchen/Entrance` and the return marker. |

For a same-layout replacement, preserve the runtime path, alpha and scale, then inspect the sprite beside Alex. If the footprint or entrance moves, adjust the listed room geometry, the paired marker and any affected camera limits. Check old-position recovery when changing a living-room hazard. Rerun the affected walk, collision and reload cases. Source artwork remains available separately.

## Verification and next phase

Runtime testing used the installed Godot 4.7.1-stable console binary, the live project and a unique disposable Windows profile per process. `APPDATA` and `LOCALAPPDATA` were set before Godot started. Each suite below ran as `Godot --headless --path C:/horror --log-file <test-log> --script res://tests/<script>.gd`. Home environment and exterior ambience also used `--max-fps 120` with real-time playback.

| Script | Checks | Failures |
|---|---:|---:|
| `home_environment_test` | 160 | 0 |
| `home_lighting_test` | 68 | 0 |
| `perspective_lighting_test` | 30 | 0 |
| `door_knock_test` | 98 | 0 |
| `environment_identity_test` | 144 | 0 |
| `camera_mode_test` | 125 | 0 |
| `exterior_ambience_test` | 39 | 0 |
| **Total** | **664** | **0** |

The separate graphical run used `Godot --path C:/horror --windowed --resolution 1280x720 --rendering-driver d3d12 --fixed-fps 60 --log-file <test-log> --script <probe>/home_route_frames.gd`. The probe ran the same movement suite and added 32 checks for transition state, rendered cover, completed reveal and framebuffer capture. All **192** passed, including the repeated 160. Eight 1264 × 681 arrival frames were saved. All eight teleports sampled a uniformly dark central play area with the fade at 1.0 while Alex was locked. Reviewed room artwork and arrival placement in the rendered frames. This was scripted gameplay through GameRoot with visual inspection.

The first graphical harness changed the profile name after renderer startup and logged shader-cache write errors. The final run kept the engine’s profile name stable inside the isolated directory and produced no runtime errors or warnings. The camera and ambience test processes separately reported resources still in use on shutdown. Their assertions passed. The earlier full-project editor import also reported missing LimboAI demo types and textures under `res://demo/`. The five Home scenes resolve their external resources and load through GameRoot. Project-wide demo repair is outside this checkpoint.

**Scope and handoff.** Environment production work is confined to the five Home scenes, four zone resources, HomeRoomTraversal, 17 textures with their import metadata, the Home environment test and this checkpoint. The continuation updated this checkpoint after confirming the live migration. No asset is blocking the house-side handoff. Desktop behavior, sleep outcomes, final art approval and final room lighting belong to their respective later tasks. The next production unit, upon separate Computer authorization, is to read `Contiunous Of The Game/Computer/Readme.md` and bind its entry flow to the verified computer anchor.

**Recovery.** The original Home scene snapshot is identified by the baseline hash above. Room geometry, artwork and zone IDs form a single integration. A standalone rollback of the Home scene would orphan the new rooms and could strand saves that reference their zones. Keep those identifiers and a tested return route available when revising the layout.

## Continuous implementation authorization

The full implementation request supersedes the earlier separate-authorization handoff. Priority A above is historical and preserved. The master supplied as `Prompt(1).md` has 1,265 lines. Its full text and all four live specialist READMEs were read for this continuation. The live Home hash matches the verified checkpoint. The recovery archive at `C:\horror\.codex-runtime-verify\continuous-20261203\before.zip` contains the pre-change scripts, scenes, resources, shaders, tests, Development records, project configuration and project instructions. Its SHA-256 is `3DF784CE5CC1A9C7F41A04C8B44F3DD8BD0193C40FB4EA15CF00F6D3B48C1EC8`. Restore affected files selectively and retain subsequent user edits. Original source graphics stay in place.

### Remaining authorized work

The following 29 work units include the detailed acceptance cases in their owning README and master brief sections 0–20. Completion counts are by work unit. Chapter gameplay foundations and pending objective design are recorded separately within their units.

| Unit | Acceptance scope | Status |
|---|---|---|
| P1.1 | Desk session, single instance, input ownership and teardown | VERIFIED |
| P1.2 | Selected frame and wallpaper, aperture clipping, shared CRT and pointer mapping | VERIFIED |
| P1.3 | Desktop icons, keyboard selection, Start, taskbar, tray clock, window focus and closing | IMPLEMENTED_UNVERIFIED |
| P1.4 | My Computer, Calculator, Notepad, Paint, Recycle Bin and working local display settings | IMPLEMENTED_UNVERIFIED |
| P1.5 | The VEIL icon, chapter launch and post-completion session availability | IMPLEMENTED_UNVERIFIED |
| P2.1 | Recursive source inspection, region selection and independent character/controller/camera | VERIFIED |
| P2.2 | Somewhere Else navigation and authored completion hook | IMPLEMENTED_UNVERIFIED |
| P2.3 | The Interior navigation, obstacle and authored completion hook | IMPLEMENTED_UNVERIFIED |
| P2.4 | The Streets, distant observation and authored completion hook | BLOCKED |
| P2.5 | The Residential Area, fair pursuit and authored completion hook | BLOCKED |
| P2.6 | Home, voluntary approach, encounter and recognition | VERIFIED |
| P2.7 | Daily entry, completion, return, save/load and unfinished-session restoration policy | IN_PROGRESS |
| P3.1 | Inspect twelve sheets, select a subset, stable directories, per-character visual and roster records | IMPLEMENTED_UNVERIFIED |
| P3.2 | Identity, classification, movement, animation, feet, collision and editable dialogue | IMPLEMENTED_UNVERIFIED |
| P3.3 | Night scheduling, pending knock, decisions, entry, departure, occupancy and persisted history | IMPLEMENTED_UNVERIFIED |
| P4.1 | 13 slots, E input priority, animation, HUD and modal restoration | IMPLEMENTED_UNVERIFIED |
| P4.2 | Ten definitions, distinct sprites, inspectable art and documents, fixed reachable placements | IMPLEMENTED_UNVERIFIED |
| P4.3 | Atomic pickup, full rejection, particles, View, Discard and confirmation | IMPLEMENTED_UNVERIFIED |
| P4.4 | Compatible inventory persistence, collected placement tracking, reloading and validation | IMPLEMENTED_UNVERIFIED |
| P5.1 | Sleep ownership, night eligibility, pending decisions, current occupancy and separate historical admissions | IMPLEMENTED_UNVERIFIED |
| P5.2 | Ordered daily entry failure, incomplete block, Imposter death, Day 3 history and terminal state | IMPLEMENTED_UNVERIFIED |
| P5.3 | Computer/visitors/clock/door/inventory integration including reload and outstanding decisions | IN_PROGRESS |
| P6.1 | Five-day story, editable approved beats, revisit home and Brumby recognition | IN_PROGRESS |
| P6.2 | Track unresolved chapter goals, lore, visitor timing details and deferred endings without implementing rejected concepts | NOT_STARTED |
| P7.1 | Review art in game, independent replacement records, missing-asset contracts and release provenance | IN_PROGRESS |
| P7.2 | Existing AudioManager routing, real media and optional unassigned slots indexed | IN_PROGRESS |
| P8.1 | Load/import, input, event lifecycle, navigation, graphical checks, persistence and regressions | IN_PROGRESS |
| P8.2 | Investigate demo-import and shutdown diagnostics, measure runtime before optimization | NOT_STARTED |
| P8.3 | Integrated five-day verification distinguishing fixtures and actual player-facing completion | NOT_STARTED |

The owner specifications reserve the exact early chapter objectives, interruption/re-entry policy, several narrative details and post-recognition endings for design decisions. The vent puzzle, photographic transformation, secret-name route, reunion, corpse reveal, six-ending scheme and Seventh Day remain deferred. Rights to the supplied images and tile libraries have not been established by the source folders. The next unit starts at the verified desk anchor.

#### Desk and desktop

Home baseline rerun passed 160/160. GameRoot now attaches ComputerAccess to the existing desk. ComputerSession renders a 640 × 480 SubViewport behind the byte-identical 2014 × 1920 monitor frame. Its 735 × 410 wallpaper uses an aspect-preserving cover. Pointer routing uses the shader’s UV transformation and the frame’s alpha mask. Desktop, XPWindow, Calculator, PaintCanvas, DesktopStyle, the CRT shader and seven original icons are separate resources. `tests/computer_session_test.gd` passed 17/17 through GameRoot with D3D12 and framebuffer inspection. Six utilities are implemented. Paint strokes, all focus/resize cases and chapter availability still need explicit coverage. Exact active paths are `scripts/computer/`, `shaders/computer_crt.gdshader`, `Assets/Textures/UI/Computer/`, `scripts/game/game_root.gd` and `scripts/game/gameplay_debug_controls.gd`. Next unit is the separate Secret Game player and daily lifecycle.

#### Five chapter environments and save v14

GameState saves daily entry and completion through StoryData/CampaignData. The separated chapter viewport, controller, five authored maps, source crops and monster silhouette live in `scripts/computer/chapters/`, `scenes/computer/chapters/` and `Assets/Textures/SecretGame/`. `ComputerSession.gd` launches the actual day and freezes the live instance on return to the desktop. Across teardown the approved restore policy is still pending. Early authored objectives remain BLOCKED, with distinct completion hooks. `tests/secret_chapter_test.gd` passed 76/76 using D3D12 in `chapter-qa3`. Five frames were reviewed. Day selection and chapters 1–4 completion used fixtures. Day 5 exercised the front door, voluntary approach and recognition. Next action is to integrate the selected night visitors and registry.

#### Visitors, items and sleep wired for integration testing

All twelve NPC originals were copied and hash-checked in `Assets/Sprites/Character/_SourceSheets`. Five provisional profiles use sheets 1, 3, 4, 8 and 10. Individual profiles, named SpriteFrames and scenes are under `Assets/Sprites/Character`, `resources/visitors`, `scenes/visitors` and `scripts/visitors`. `VisitorData.gd` separates scheduled, pending, historical and present guests. `HomeVisitors.gd` uses the established door, AudioManager, boxed dialogue and bed. `GameState.sleep_at_home` coordinates the campaign and fiction clock in the same save. Unresolved overnight policy preserves outstanding knocks and holds sleep while one is pending. The inventory is hosted by GameRoot using InventoryData, `scripts/inventory`, `resources/inventory/home_items.json` and 21 item textures. Test all ten normal pickups, HUD and reload behavior next.


### P2.2 — Chapter 1 repair (2026-12-04)
Source implementation only; **not runtime verified**. Map remains 704 × 432, arrival (45,254), independent 320 × 240 viewport displayed at 640 × 480, camera limits (0,0)–(704,432). Paving sections meet along a shared texture phase: west (0,224,320,48), bend (272,160,48,64), east (272,112,432,48). Nine canopy/trunk pairs relocated together away from the route. All 28 trunk shapes remain 10 × 8 and four world barriers retained. Static geometry review: 28 paired tree positions, no canopy rectangle intersecting paving, minimum 25 logical pixels clearance between intended route center and expanded trunk obstacles (player radius 5). Exit marker (676,136), directional paving glyph, 22-pixel radius and proximity hint; Interact commits existing somewhere_else_exit through GameState. No automatic completion on arrival. No new/replaced images; existing grass, paving, tree and 32 × 32 RaincoatWalker frames inspected from repository PNGs and import settings. Existing chapter movement and restoration policy unchanged. Tests: secret_chapter_test.gd, five_day_route_test.gd, home_campaign_test.gd now exercise Chapter 1 via routed movement/Interact, with test-only chapter_one_route.gd. Computer session regression remains relevant. No Godot executable or local Windows workspace was available; parser, headless and graphical checks not run, zero captures produced/inspected, actual check counts and failures unknown. Prior historical passes are not evidence for this revision. Keep P2.2 unverified pending runtime checks; no Chapter 2–5 work unit promoted.

### P2.2 follow-up — eastern exit coverage
Developer screenshot showed a player at the eastern end with the initial guidance still visible. The previous radius-22 test excluded reachable eastern paving corners. Exit eligibility now uses marker-relative half extents (36,29), covering x=640–712, y=107–165, including all reachable terminal paving (x<=699, y=112–160). Directional glyph moved inward to (660,136); proximity prompt explicitly says Press E to continue. Test now walks to both far-edge corners and sends physical E without returning to the marker center. Static containment verified; runtime acceptance remains pending. No changes to completion transaction or other chapters.

### P2.3 — Interior pressure-plate puzzle
Two pushable crates reuse Crate.png; two visible floor plates latch when seated, opening the first corridor gate. R resets only the live puzzle and player to Arrival; completed chapters remain locked and interrupted chapters follow the established restart/resume policy. The existing eastern route leads to Exit (650,250), where E commits interior_exit only after both plates are occupied. Controlled CharacterBody2D crate motion uses swept collision, rather than uncontrolled rigid-body impulses. ChapterPlayer push callback assigned solely for Day 2. No new assets, save fields, global inputs or managers. Tests updated to walk and push using routed input; Godot execution and graphical verification unavailable, so P2.3 remains IMPLEMENTED_UNVERIFIED.
