# Auto-Resolved project notes

Reference moved out of `AGENTS.md`. Where the two disagree, `AGENTS.md` wins.

Auto-Resolved is a 2D, browser-playable Godot game: a side-on cutaway of a multi-floor office where the player is a junior IT worker keeping the building running with PATCH, a newly released and overconfident AI assistant. Each job is a run; PATCH's upgrades carry from job to job.

Read before working:

- `docs/GAME_DESIGN.md`: the game design document. Respect its pillars.
- `docs/IMPLEMENTATION_GUIDE.md`: the decisions that adjust the GDD (multi-floor building, elevator, career of jobs), the architecture, and the milestone plan. With the code, it is the reference for what is built and what comes next.

`docs/` carries a `.gdignore`: Godot does not import it and the export excludes it. Keep design notes, reference images (`docs/reference/`) and captures there.

## Product invariants

- The office is the main screen: a side-on cutaway of the whole building, floors stacked around an elevator. Keep the HUD small and contextual; the building stays visible.
- Every job generates its building from its company archetype and seed: floor count, width, elevator position, room layout and palette. The same job always gives the same building, and no two archetypes share a look.
- People change floors only by the elevator (and later stairs). Nothing teleports between floors.
- The player can always move, including while panels are open. Movement never depends on tickets, PATCH or the clock.
- A job ends only when the player quits or is fired. Quitting is always possible and is a positive progression step, not a failure.
- PATCH is one continuous character across jobs. Its upgrades are bought with points at the end of a job and persist; buildings, staff, tickets and local automations reset.
- Every AI execution has a nonzero, calculated, displayed (as a range) chance to backfire. Backfires come from the approved action's own pool and are recoverable; never a silent, unapproved destructive action.
- Better companies pay more and are harder: bigger buildings, more staff, new issue types.
- The room, prop, archetype, issue, action, backfire and upgrade catalogs stay bounded to implemented effects.

## Project engineering

- **Compatibility** renderer (required for the Web export). Base resolution 1920x1080, `canvas_items` stretch, `expand` aspect. Mouse and touch must both work; nothing essential on hover alone. A gamepad reaches every screen: `scripts/ui/pad_focus.gd` switches focus on for the top layer only while the pad is in use, so Space and E stay "use" for keyboard players.
- UI text is ASCII only: the web build's default font lacks arrows, bullets and similar glyphs.
- Layers: `scripts/core/` (catalog loading and validation), `scripts/sim/` (RefCounted rules and state: jobs, building plans, the elevator, and later the office simulation), `scripts/world/` (Node2D views and the player), `scripts/ui/` (CanvasLayer HUD and panels). Sim code never touches nodes; views read sim state and send commands.
- Per-job randomness forks from the job seed with `Det.fork(seed, "<stream>")`, one stream per system, so adding draws to one system never reshuffles another.
- Data lives in `data/` with `schema_version`, validated at startup by `scripts/core/catalog.gd` (catalogs and every balance number the code reads). Add a new catalog's validation there before using it.
- World coordinates: floor `f` stands on y = `-f * floor_height`; x runs 0..width across the building interior. Feet are at a node's origin.
- The shared WebHatchery Godot toolkit (`../godot_toolkit`) is linked in as `res://addons/hatchery/` by `..\godot_toolkit\tools\Link-Toolkit.ps1 -ProjectDir .` (a junction, ignored by Git). Auto-Resolved uses `Balance`, `JsonIO`, `DataRules`, `Det`, `Palette`/`UiKit`, and the check and capture runners. Reach for `JsonSave`, `SettingsStore`, `SettingsPanel`, `KeyBindings`, `ScreenSwitcher`, `Synth` and `VoicePool` before writing that plumbing. Change toolkit code in `../godot_toolkit` under its own AGENTS.md.
- Analytics: the toolkit's `telemetry/signals_client.gd` (see `GODOT_TOOLKIT.md`), started in `main.gd`'s `_ready`, sends anonymous play stats to Hatchery Signals (`apps/game_analytics`, live at `https://webhatchery.au/game_analytics`, the same endpoint for local, preview and production builds; the source is tagged per build). Config and the build's intake key are in `data/analytics.json`; the key is the one registered for `auto_resolved` on the portal's Games page (`https://webhatchery.au/game_analytics/games`); rotating it there means rebuilding with the new key. Each job is a run: `career_flow.gd` sends `run_started` when a job is taken from the board and `run_ended` at the exit interview (quit or fired) or when a new career replaces one mid-job (abandoned), built by `scripts/run_report.gd` from catalogue ids, counts and flags only, never free text (no company names). Milestones (`milestone_once`) are in `main.gd` and `career_flow.gd`. Reporting is off headless, in capture tours, with `--no-save`/`--no-analytics`, and when the player switches off "Share anonymous play stats" (Settings, Display).
- Removing or copying this project must not follow the `addons/hatchery` junction: delete the junction itself first (`cmd /c rmdir addons\hatchery`), never recursively through it.

## Project checks

- Headless checks: `tools/sim_checks.gd` running `tools/checks/checks_*.gd` (data, building generation, elevator). The project owner has asked for no new tests; do not add check modules unless asked.
- Screenshot tour: `tools/capture.gd` in parts (`--only=career|buildings|day|patch|menus|pad|touch`): every archetype close and overview plus its smallest and largest staff roll, a ride, a day from arrival to evening, PATCH proposals and a forced incident, the menus, the career screens with a save round trip, every screen driven by gamepad buttons alone, and the day and PATCH by touch taps alone. Run it silent (`--audio-driver Dummy`). Shots are written flat to `docs/verification/`. Look at the images after any visual change. The career parts use a throwaway career with saving switched off.
- Balancing: `tools/headcount_report.gd` prints staff per archetype over many seeds (keep each tier inside the guide's table) and plays the smallest and largest roll through the morning: lift queue, longest wait, people late, desk-less floors (`-- --staff-only` skips that). `tools/day_report.gd` runs a day per archetype with a stand-in player fixing by hand and prints tickets opened, fixed and left over: the left-over number is how much a day needs PATCH (tier 1 should leave several). Its second policy (`-- --policy=patch`) plays three judged days with a careful player approving PATCH and prints open tickets, backfires and management's verdicts: no archetype should end in a firing.
- Analytics: `tools/analytics_check.gd` checks `data/analytics.json`, that milestone names are snake_case, and that job reports from scripted careers pass the portal's shape rules (seconds; `-- --endpoint=http://127.0.0.1:<port>/events` also sends a batch to a local server and expects 202; never point it at the live portal).
- Commands are in README.md. Exports and headless tooling use the standard (non-mono) editor at `C:\Program Files\Godot\Godot_v4.7.2-stable_win64_console.exe`, or `GODOT_EXE`.

## Commit voice

Commit lines describe what changed as it is felt in the office, by the player or by PATCH.

```
The elevator now waits for whoever is still walking to it (elevator dwell)
PATCH offers to restart the printer every morning (printer automation)
```

## Publishing

Publishing (`publish.ps1`, `publish-itch.ps1`) requires separate authorisation. `.\publish.ps1 -BuildOnly` (export only, no deploy) is fine for verification. Both are the shared templates from `../godot_toolkit/templates/`; the work lives in `../godot_toolkit/publishing/Publisher.ps1`.
