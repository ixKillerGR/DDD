# THE VEIL · Home lighting upgrade

## A. Executive summary

Home's six pixel-art window openings now determine where sunlight and moonlight enter the room. During the day the sun can be seen through the left, center and right windows as its floor patches cross the room in the opposite direction. Alex receives light according to the height and position of each sprite pixel. Opaque prop volumes and standing characters can interrupt that same light.

The original center pane rectangles extended into opaque frame pixels. Measuring the source PNG identified four side panes at alpha 32 and two center panes at alpha 60. Both center openings are 26 × 45 pixels. A test now checks all 105,500 texels above the floor against the six rectangles.

On the installed Godot 4.7.1 stable build, the existing world-clock suite passed 33 checks and the new lighting suite passed 68. The median interval between rendered frames in the fixed noon scene was 1.664 ms originally and 0.662 ms after the upgrade. The comparison uses the actual Home scene and player at 1920 × 1080.

## B. Project files

| Full project path | Change and effect |
|---|---|
| `C:\horror\scripts\Global\WorldClock.gd` | Adds a stateless celestial sample with apparent position, inward direction, elevation and horizon visibility. Accepts an optional window bearing and vertical view range. Existing clock helpers retain their defaults. Save-time coercion accepts finite, nonnegative, whole timestamps within JSON's exact integer range. This validation applies to all save loads. |
| `C:\horror\scripts\Environments\Home\HomeTimeOfDay.gd` | Measures visual time from GameState, shares one celestial sample with the panes and renderer, aligns the sky to the Room sprite's affine frame, and defines the corrected apertures. Debug P/O previews select 02:00 and 08:00 locally. Releasing the key resumes the profile clock. |
| `C:\horror\scripts\Environments\Home\HomeWindowSkyPane.gd` | Draws a continuous gradient across window openings, clips one shared celestial path, caches each pane's deterministic stars and applies sunset tint to the glass. |
| `C:\horror\scripts\Environments\Home\HomeWindowLightRenderer.gd` | Validates art, mask, geometry and transform before attaching. Supplies shared projection slopes, manages dynamic and static caster data, caches receiver visuals, propagates ambient changes and restores owned material state. Its existing initialization and light application entry points remain available. |
| `C:\horror\shaders\home_window_lighting.gdshader` | Uses inverse room coordinates at vertices, pane-specific direct light, analytic shaft lengths, height-aware body lighting, directional rims, contact occlusion and explicit floor normals. Runs on the room and its registered character visuals. |
| `C:\horror\scripts\Environments\EnvironmentLightingProfile.gd` | Adds window orientation, optional floor normal texture, normal strength and matte sheen. These configure visual response locally. |
| `C:\horror\resources\Lighting\home_lighting_profile.tres` | Selects the floor detail texture and calibrates moonlight, beam reach, penumbra growth and scattering against Home captures. |
| `C:\horror\resources\Lighting\home_floor_normals.tres` | New 500 × 500 lossless normal texture, baked from the floor's existing dark mortar lines. Open faces, wall pixels and transparent cutouts retain flat normals. The material samples the texture explicitly with nearest filtering. |
| `C:\horror\tests\home_lighting_test.gd` | New isolated integration test for actual Home resources, release/re-entry, material changes, transformed rooms, clock boundaries, caster limits and invalid input. Includes a Godot-generated script UID. |
| `C:\horror\tests\home_lighting_capture.gd` | New repeatable graphical capture, blocking comparison and GPU timing probe. Its test prop exists only during the capture. Includes a Godot-generated script UID. |

The report, comparison images and original frame archive are under `C:\horror\Info\LightingReview\`. The directory's `.gdignore` excludes the evidence from game resource imports.

## C. Rendering and ownership

| Area | Implementation |
|---|---|
| Coordinates | CPU receiver placement, GPU vertices and sky placement share a texture-pixel frame. It accounts for the sprite rectangle, offset, flips and full ancestor transforms. Invalid initial transforms fail before inversion. The supported Room sprite uses one full texture. |
| Clock and source | GameState maintains the fictional timestamp. Home samples visual changes at 2,000 fictional milliseconds, about 7.5 updates per real second. Character motion still updates per rendered frame. The selected source's direction and elevation determine lateral ray displacement and height gain per unit floor depth. A source behind the window or below the horizon contributes zero direct light. |
| Direct projection | Rays intersect the six individual openings. The gaps between them interrupt direct illumination. Merged window bounds drive broad indirect light. The original mask's red channel limits where the floor receives light and green weights received shadows. The room alpha also excludes its cutout from character registration. |
| Static and dynamic shadows | The renderer accepts up to eight room-local opaque boxes. Position is left edge, near floor Y and base height. Size is width, footprint depth and height, all in art pixels. A ray intersects the footprint and vertical interval. Up to four standing bodies cast shaped shadows. Additional bodies can still receive lighting. Character shaders skip their own casting slot. |
| Characters and material ownership | A `LightFeet` marker takes precedence. The shipped Alex scene uses the bottom of its 20 × 8 collision rectangle. Native receiver sprites use per-pixel body height and silhouette direction. A gameplay-supplied material keeps ownership and receives a sampled whole-item tint. The renderer tracks the last tint it wrote and preserves an intervening gameplay change during release. |
| Ambient and materials | Profile ambient, room-depth darkening, wall occlusion, artistic vignette, contact shade, diffuse spill and direct illumination are separately weighted. Floor normals affect illuminated mortar edges. Matte sheen is restrained, character surfaces remain diffuse, and transparent glass preserves the visible sky. |
| Atmosphere | Each pane's projected light volume is intersected analytically with the view ray. This replaces the original 16-step march. Shafts use a midpoint visibility sample for blockers. Sparse art-grid dust appears only inside sufficiently lit shafts. |
| Runtime work | Group membership is refreshed on tree changes and periodically to catch group-only edits. Visual hierarchies are cached, per-frame motion updates feet, and caster arrays are uploaded when they change. The CPU tint is evaluated for custom-material receivers when the light or receiver state changes. |

## D. Tests and measurements

**Environment.** Godot `4.7.1.stable.official.a13da4feb`, Windows, D3D12 Forward+, NVIDIA GeForce GTX 1650. The capture loaded GameRoot, Home and Alex with an isolated test profile. It used a fixed 2× camera, 1920 × 1080 viewport, disabled VSync, a stopped animation frame and a fixed fictional time. The performance comparison held one character, six panes, one selected celestial source and zero furniture blockers on screen.

| Check | Result |
|---|---|
| Existing `world_clock_test.gd` | 33/33. Covers migration, persistence, session and pause behavior, HUD binding, pane creation and day/night ordering. |
| New `home_lighting_test.gd` | 68/68. Includes all 24 requested boundary minutes, midnight wrap, each celestial body's path through the apertures, non-finite save values and a window facing away from the source. |
| Resource and shader validation | Godot loaded the room, mask, profile, baked normals and shader. The three textures are 500 × 500. All 49 uniform names supplied by the renderer exist in the shader. All 32 explicit profile settings resolve, and every exported profile field has a consumer. The graphical driver rendered the production shader and seven diagnostic variants. |
| Ownership and transforms | Covered initialization, clear/reinitialization, material replacement, inherited material, tint updates, leaving/returning, node deletion, external modulation, and seven simultaneous receivers. CPU, shader and sky coordinates were checked against an independently calculated point after nested rotation, nonuniform scale, skew, negative scale, flips and sprite offset. |
| Invalid inputs | Expected rejection of missing or wrong-sized masks, overlapping or negative panes, off-wall rectangles, opaque frame overlap and singular transforms. |
| Rendered shadow | At noon, the same framebuffer pixel at (940, 750) measured 0.629 luminance with the prop's casting disabled and 0.281 enabled. The visible test prop and camera stayed fixed. These are image luminance values. |
| Visual inspection | Seven time-of-day pairs and character positions inside, at the edge, outside and behind a blocker. Captured artwork remained nearest-filtered. The new noon capture shows the source through the center window. |

**Frame timing.** After warm-up, 120 intervals between completed draw notifications were sampled. These are whole-frame observations of a stationary scene, including CPU submission and scheduling effects.

| 1920 × 1080 fixed noon scene | Median | 95th percentile |
|---|---:|---:|
| Original | 1.664 ms | 1.706 ms |
| Upgraded | 0.662 ms | 0.699 ms |

**GPU timing.** The final shader was additionally measured using Godot viewport GPU timestamps. Each diagnostic replaced one shader function with a neutral return in memory, warmed for 160 draws and measured 100 draws. Removing a function can also eliminate dependent work. The values below are whole-viewport medians and cannot be added as individual function costs.

| Shader variant | GPU median |
|---|---:|
| Full shader, first sample | 0.386 ms |
| Shaft integration disabled | 0.276 ms |
| Pane coverage disabled | 0.282 ms |
| Broad window coverage disabled | 0.326 ms |
| Directional casting disabled | 0.335 ms |
| Contact shade disabled | 0.344 ms |
| Window spill disabled | 0.322 ms |
| Room ambient variation disabled | 0.337 ms |
| Full shader, repeat | 0.352 ms |

## E. Limitations and baseline diagnostics

- The shipped furniture TileMapLayer has no placed cells and the phone prop's sprite nodes have no assigned textures. The shipped room therefore has zero furniture boxes. The visible block in the validation frames demonstrates the implemented casting path. Future furniture needs matching authored boxes.
- Static boxes and shaped standing bodies approximate solids. The solution does not derive arbitrary mesh geometry or animated silhouettes. The single midpoint used for shaft occlusion can miss thin partial blockers. A gameplay-owned shader receives one tint per visual item and can override vertex color in its own shader.
- The baked material describes the existing floor. Metal reflections, bespoke fabric maps and materials for hypothetical furniture were outside the visible scene. No full-screen bloom pass was added.
- GPU timings cover one machine, driver, room, camera and stationary character. A long-session memory soak, other GPUs and other rendering backends were not tested.
- The original and final project launches both reported an unresolved `LitManager` autoload UID and a `DoorKnockEvent` phone-node path error. They remain open. The isolated initial capture also logged a shader-cache file-write error. The final capture used a prepared cache directory and compiled and rendered successfully.

## F. Visual evidence

The time-of-day sheet uses identical crops from matched frames. The receiver sheet includes a test-only opaque prop and compares casting enabled and disabled. The ZIP contains all 21 original 1920 × 1080 PNGs. Numeric filenames are minutes after midnight.

- [Seven matched times](time-of-day.png)
- [Character movement and prop shadows](receivers.png)
- [Full-resolution frames](captures.zip)

## G. Scope

The changes are confined to Home rendering, the deterministic clock helper, local visual resources, test coverage and these review artifacts. GameState continues to own the live clock and v13 persistence. The original diffuse artwork, character animation assets, story, gameplay progression, global registration and dependency set were preserved. All automated test saves used disposable profiles.
