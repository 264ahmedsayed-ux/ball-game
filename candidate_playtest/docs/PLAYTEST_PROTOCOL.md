# Human playtesting protocol: Ember Library Version 2 candidate

## Goal
Judge the actual feel of candidate levels before any runtime integration: fairness, readability, reaction
pressure, reward reachability, difficulty and enjoyment. Numbers from the automated tests do not answer these.

## Before you start
- Use a mouse on a desktop. This is **not** an Android test; touch feel and phone performance stay unverified.
- Sound on. Play in a window you keep in front (do not minimise it during a run).
- One run = one full level from 30 sparks. No practice mode, no teleport, nothing topped up.
- Do not judge a seed from one attempt: play each seed at least twice (the second is "with knowledge").

## Recommended seeds (candidate)

| Seed | Openers / features (from the plan) |
|---|---|
| 1 | split_walls opener, hush_pod_drift, two vault_obsidian_resin, spire_twin_mines |
| 2 | first_panes opener, resin_door, spinner arc, twin mines |
| 3 | bloom_glade opener, resin_door in Tide, pendulum_swing, slider_obsidian_run |
| 21 | split_walls + stagger_walls, obsidian_cache, mine_slider_weave |
| 22 | bloom_glade, resin_door, pendulum_swing, spire_pendulum_resin |
| 100 | split_walls, flank ring early, armoured_lane_single |
| 777 | split_walls + stagger_walls, obsidian_cache, spire_pendulum_resin |
| 12345 | bloom_glade + stagger_walls, slider_gate_pair, mine_picket |
| 3131940 | first_panes, stagger_walls, ember_chicane |
| 3372889 | first_panes, stagger_walls, ember_chicane, two armoured lanes |

Suggested first session (about 30 to 40 minutes): 21, 2, 3, 12345, 3131940, each twice.

## Comparing with Phase 3
1. Play `phase3_baseline.tscn` with seed 21 (or any seed) once or twice **first or last**, and alternate the order between
   sessions so learning does not favour one side.
2. A Phase 3 seed and a candidate seed with the same number are **different levels**; compare the experience, not the layout.
3. Compare across several runs: completion, sparks left, accuracy, crashes, and your 1 to 5 ratings.

## After every run, write down
1. **Completion or failure** (and where it ended).
2. **Remaining sparks** (end screen).
3. **Accuracy** (end screen: hits / shots).
4. **Crashes and missed shots** (end screen crashes; misses = shots - hits).
5. **Unfair or unclear obstacles**: what, roughly at which distance / chamber. "Unfair" = I could not have reacted or
   known; "unclear" = I did not understand what it was or what to do. The crash log gives the chunk id.
6. **Reaction-time pressure** per chamber, 1 (relaxed) to 5 (could not keep up).
7. **Optional rewards** (pods, blooms, spinners): could you realistically get them while staying safe? yes / some / no.
8. **Perceived difficulty** 1 to 5 and **enjoyment** 1 to 5.
9. Anything that felt repetitive (same chunk again and again) or surprisingly easy / hard.

## Reading the results
- A single crash is not a defect. Flag a chunk when two different runs report the same obstacle as unfair or unclear.
- Separate "I aimed badly" from "I could not have done it".
- Note any level that felt the same as another despite a different seed.
- Stop and report immediately if the banner turns red or a run is refused.
