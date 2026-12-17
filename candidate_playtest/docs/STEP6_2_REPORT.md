# Phase 4 Step 6.2: candidate playtest environment, report

Status: implemented and tested with **automated** tests. **No human has played it yet, and nothing was run on Android.**
No production file changed. Step 7 and runtime integration were not started.

## Implemented (all inside `candidate_playtest/`)

| File | What it is |
|---|---|
| `candidate_playtest.tscn`, `candidate_playtest.gd` | wrapper scene: real `main.tscn` + candidate level, seed picker, banner, integrity check, read-only logger |
| `phase3_baseline.tscn` | same wrapper on the unchanged Phase 3 generator with a fixed seed |
| `docs/README_HOW_TO_PLAY.md` | launch commands, controls, where results go |
| `docs/PLAYTEST_PROTOCOL.md` | protocol, seed list, Phase 3 comparison |
| `docs/results_template.csv`, `docs/run_sheet.md` | results templates |
| `tests/cp_headless_test.gd`, `tests/cp_windowed_test.gd` | automated tests |
| `evidence/` | screenshots, test outputs, regression logs |
| `manifest_before_step6_2.sha256` | hashes of all 218 project files taken before any work |

## How it works
`main.tscn` builds itself normally. The wrapper then sets `World.generator_version` to 0 (Phase 3 only spawns rows when it is
Phase 3), removes the rows made for the menu, and spawns the planned obstacles with the game's own `ObstacleField.spawn()`.
`main._process` runs unmodified, so camera, controls, collisions, projectiles, HUD, pause, restart, win and lose are the real ones.
Spawn integrity is checked (count, duplicates, extras, position, dropped spawns); any problem refuses the run with the exact reason.

## Tested

| Test | Result |
|---|---|
| Candidate headless tests | 73/0 PASS |
| Candidate windowed tests (real window, real input events, automated aimer) | 31/0 PASS, two consecutive runs |
| Existing headless suites (12) | all PASS (unit 310, phase3 239, values 50, switch 39, format 497, library 8126, planner 1002, planner v2 108, integration, smoke, determinism, pacing) |
| Layout fingerprints (current, legacy_25) | 0 of 8 seeds changed, both |
| Existing windowed suites (phase2, phase3 visual, fragment visibility, landscape, visual validation) | all PASS, 0 issues (Phase 3 layouts) |
| Project files outside `candidate_playtest/` | 0 changed, 0 added, 0 removed vs the baseline manifest |
| Production references to planner / candidate / playtest | none |

The logger costs about 20 to 30 microseconds per frame (headless measurement); game state is identical with logging on or off over 1500 frames.

## Problems found and fixed during the work
1. **Pause fidelity (real bug).** `main` inherited the wrapper's "always process" mode, so effects kept animating while paused.
   It is now pausable as in production, with a test.
2. **Seed picker was mostly off screen** although the first test passed. Fixed, and the test now checks every control is on screen.
3. Two windowed test runs failed on screenshot timing (the game kept running during capture, a consequence of bug 1 and of a
   window that may not have been drawing). After the fix, two consecutive runs passed.
4. The refusal screen listed too many lines; it now shows six and a count.

## Unverified / limitations
- **Human playtesting: not done.** The automated aimer says nothing about feel, fairness, readability or enjoyment.
- **Android / touch: not done.** There is no export preset; this is a desktop test.
- The automated aimer runs in real time, so its results vary between runs; keep the window visible while testing.
- The "coverage" windowed run topped up sparks from the test harness only, to reach all four chambers. The environment itself never does.
- The wrapper relies on `World.generator_version`, `World.field` and `ObstacleField.spawn()`; a production refactor could break it (the tests would fail).
- All candidate obstacles are spawned at the start (Phase 3 spawns as you approach). Behaviour is the same, but the frame cost differs; it was not measured on mobile.
- Crash logs name the **nearest planned** mandatory or hazard obstacle, not a confirmed collision partner.
- A Phase 3 seed and a candidate seed with the same number are different levels.
- A run started from the command line opens on the game's main menu (press Play).
