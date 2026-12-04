# THE VEIL — Permanent Project Instructions

## Project and quality standard

THE VEIL is a serious commercial psychological-horror game intended for a $10 Steam release and the developer's long-term livelihood. Treat every task as production work, not experimentation or a disposable prototype.

- Project root: `C:\horror`. Target engine: Godot 4.7.1-stable. Language: GDScript. Verify the live configuration when relevant.
- The game is entirely 2D: top-down gameplay and interactive 2D perspective artwork, not actual 3D.
- Apply the judgment expected of a senior game developer with 20 years of professional experience. Prioritize correctness, reliability, maintainability, runtime performance, visual consistency and prevention of regressions and future technical debt. Do not equate quality with complexity or claim zero bugs without evidence.

## Execute the current task

- Follow the developer's latest request precisely, including its meaning, supplied references, visual requirements and scope. Do not add unrequested features or reinterpret approved behavior.
- An implementation or fix request authorizes the necessary scoped edits. Use coding tools to modify the actual workspace, validate the result and report the changes. Do not substitute an audit, plan, documentation rewrite, code pasted into chat or replacement files for direct implementation.
- Before implementation, establish access to the actual workspace and permission to edit. If unavailable, state the specific known restriction promptly; do not simulate work or spend tokens generating files the developer did not request.
- Read-only restrictions apply only to the task that establishes them. A later authorized implementation is not blocked by a completed audit. Permanent project safety rules remain in force.
- Avoid redundant confirmations, repeated inspections, excessive narration, exhaustive unrelated tests and oversized reports. Inspect only the files and dependencies needed to solve the task. If a genuine blocker affects one requirement, complete unaffected authorized work.

## Engineering and architecture

- Inspect relevant live scripts, scenes, resources, callers and configuration before editing; attachments and historical reports are reference material, not proof of the current implementation.
- Reuse existing systems and keep responsibilities clear. Make the smallest sound, maintainable change; avoid both fragile shortcuts and speculative abstraction.
- Preserve unrelated working behavior, existing APIs, signal contracts, scene ownership, resource UIDs and authored values. Add managers, autoloads or frameworks only when concretely necessary and authorized.
- GameRoot owns the gameplay session, player, PauseMenu and WorldContainer; WorldContainer hosts the active environment. Verify current ownership in source when relevant.
- Environment identity and camera-zone identity are separate. The latest audit identifies `home` as the registered environment and `environment_a` / `environment_b` as its Living Room / Exterior zones. Preserve stable saved identifiers.
- Reuse existing InteractionChoiceUI and transition architecture. Preserve unaffected BOXED, CINEMATIC_LETTERBOX and PERSPECTIVE_INTERACTION behavior, mission locks, story overrides, input-lock ownership and cleanup.
- Keep perspective background, physical objects and interface effects independently renderable. Future perspective lighting must not be implemented unless requested.
- Respect existing camera and lighting ownership; do not assume a single camera-limit writer where multiple paths exist.

## Persistence and file safety

- GameState coordinates persistence. Latest audited schema: v13; verify the live version when relevant. Read `scripts/Global/GameData/README.md` for persistence-related tasks.
- Keep elapsed gameplay time and fictional world time distinct; GameState owns their runtime progression. Preserve existing save, migration, clock and pause contracts.
- Preserve Policy A: invalid saved environment identity must not silently fall back to Home or destroy progress. The previously reported CameraZoneSync startup-write risk remains unverified; do not assume a no-write guarantee or fix it in unrelated work.
- Do not change save schemas, migrations, persistent story fields or recovery policies without explicit authorization. Never test using real player saves; isolate the profile before autoload initialization.
- Preserve user changes and original assets. Do not delete, move, rename or overwrite unrelated files, perform destructive version-control operations, or alter project-wide settings to solve a local issue without authorization.

## Validation and reporting

- Run relevant checks using the project's actual engine and safe test setup. Verify visual and interaction changes in-game where feasible; parsing alone is not gameplay verification.
- Check foreseeable regressions, failure paths and lifecycle cleanup appropriate to the feature. Fix defects introduced within the authorized scope.
- Report actual changed files, implemented behavior, tests/results and remaining blockers concisely. Never fabricate access, edits, screenshots or test results. Distinguish historical results from current verification.
- Consult detailed documentation only when relevant. Update durable contracts when authorized work materially changes them; do not conduct unsolicited documentation audits. Historical reports and future designs are not active tasks.
- Never put temporary task prompts, audit assignments or one-time read-only restrictions in this file.
