# Auto-Resolved: agent TODO

Use the windowed capture tour and the existing reports for career verification. The M0
headless suite stays limited to its original scope.

## Next agent tasks for Steam

- [ ] Resume PATCH's career from disk. The career tour disables file writes. Use a
  disposable profile, take a job, finish a day, exit through the interview and buy one
  PATCH upgrade. Close the process at the job board, relaunch and accept the next job.
  Compare the upgrade, points and job history across the restart and verify that the new
  office starts with fresh tickets.

- [ ] Launch the Windows export outside the checkout. Use `publish.ps1 -BuildOnly -Windows`,
  extract the Windows package into an empty folder and drive the title, lift, PATCH desk
  and Quit with scripted input. Disable analytics for this run. Record the build hash,
  exit status and any missing-resource errors in `docs/IMPLEMENTATION_GUIDE.md`.

## Rules that still hold

- Nothing in `scripts/sim/` touches the scene tree, `Time` or global
  randomness. Catalogs hold only what the code implements.
- UI and drawn text stay ASCII for the web font.
- Files stay under 800 lines (`patch_desk.gd` is the largest at 502). See
  `AGENTS.md`.
