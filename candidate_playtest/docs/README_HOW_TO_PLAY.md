# Candidate playtest: how to start

This is an isolated test of the **Version 2 candidate** level generator. It is not the normal game.
The banner at the bottom of the screen stays visible for the whole run (magenta = candidate, green = Phase 3 baseline).

## Start (Windows PowerShell)

Open PowerShell and run one of these (all on one line).

Candidate, with the seed picker:

```powershell
& "G:\Ball Game\Godot_v4.3-stable_win64.exe\Godot_v4.3-stable_win64.exe" --path "G:\Ball Game\my-game" res://candidate_playtest/candidate_playtest.tscn
```

Candidate, directly with seed 21:

```powershell
& "G:\Ball Game\Godot_v4.3-stable_win64.exe\Godot_v4.3-stable_win64.exe" --path "G:\Ball Game\my-game" res://candidate_playtest/candidate_playtest.tscn -- --seed=21
```

Phase 3 baseline (same controls, production generator, fixed seed):

```powershell
& "G:\Ball Game\Godot_v4.3-stable_win64.exe\Godot_v4.3-stable_win64.exe" --path "G:\Ball Game\my-game" res://candidate_playtest/phase3_baseline.tscn -- --seed=21
```

The normal game is unchanged: run the project as usual (main scene `res://main.tscn`).

## Controls

| Action | How |
|---|---|
| Fire | left click (or touch) where you want the spark to go |
| Pause | the pause button, or Esc |
| Replay the same level | pause menu (or end screen) > Restart / Play again |
| Change seed | F2 (the current attempt is logged as abandoned) |
| Quit | close the window |

When a seed is given on the command line the game opens on its main menu; press Play.

## Where the results are

Each finished or abandoned attempt is written to
`%APPDATA%\Godot\app_userdata\Glass Rush\candidate_runs\`

- `runs.csv`: one row per attempt (opens in Excel)
- `run_<date>_<mode>_seed<N>_a<attempt>.json`: per-chamber shots, hits, misses, crashes, sparks on entry, and every crash with the nearest planned chunk

Open the folder:

```powershell
explorer "$env:APPDATA\Godot\app_userdata\Glass Rush\candidate_runs"
```

Logs are only written when an attempt ends or is left, never during play.

## Then
Follow `PLAYTEST_PROTOCOL.md` and fill one row of `results_template.csv` (or one copy of `run_sheet.md`) after each run.
