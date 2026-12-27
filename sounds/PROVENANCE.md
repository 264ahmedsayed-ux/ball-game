# Sound provenance

Every audio file shipped in `res://sounds/` is free to use commercially, with no credit required:

- **Kenney**: made by Kenney (https://kenney.nl), **CC0 1.0** (each pack includes the licence text).
  Converted to mono 16-bit wav, silence trimmed, and set close to the loudness of the sound it replaced.
  Packs: [Digital Audio](https://kenney.nl/assets/digital-audio), [Impact Sounds](https://kenney.nl/assets/impact-sounds),
  [Interface Sounds](https://kenney.nl/assets/interface-sounds). Downloaded 2026-12-27 from the copy at
  https://github.com/mge372585-png/kenney-audio-packs.
- **tools/*.py**: original, synthesized from mathematics by that script. The game does not play these at the moment.
  Running the scripts again overwrites the Kenney sounds.

Phase 2 audit: the prototype files `glass.ogg`, `crystal.ogg` and `throw.ogg` had no recorded origin
(`throw.ogg` even carried a third-party copyright tag). They were removed from the project and
quarantined outside it (`../quarantine/unverified_audio/`, see the README there). A unit test fails
if an `.ogg` appears in this folder or if a sound file is missing from the table below.

| file | origin | sha256 (first 16) |
|---|---|---|
| break_bloom.wav | Kenney Interface Sounds, drop_002 | 79d60839ce9a51db |
| break_brass.wav | Kenney Impact Sounds, impactBell_heavy_000 | ec787511e2b439e5 |
| break_ember.wav | Kenney Impact Sounds, impactPunch_heavy_000 | 4c6030a9268bc340 |
| break_frost.wav | Kenney Impact Sounds, impactGlass_medium_000 | 0f68dae9f25850d2 |
| break_obsidian.wav | Kenney Impact Sounds, impactMining_003 | 0e3604ec192ba2e2 |
| break_prism.wav | Kenney Impact Sounds, impactGlass_medium_002 | 5585f3d440c1e76e |
| break_resin.wav | Kenney Impact Sounds, impactSoft_heavy_000 | 084fa50390631e3e |
| click_down.wav | tools/make_sounds.py | efa86bf724a021ab |
| click_up.wav | tools/make_sounds.py | c0639034300e625e |
| combo_reset.wav | Kenney Digital Audio, phaserDown3 | 9f96aacc65b4686f |
| combo_up.wav | Kenney Digital Audio, phaserUp5 | 09b6d0a3e073b769 |
| crash.wav | Kenney Digital Audio, spaceTrash4 | 329b6e37e1404092 |
| explosion0.wav | tools/make_sounds.py | 04fd446642cfb2aa |
| explosion1.wav | tools/make_sounds.py | 76c0b577d11acb83 |
| explosion2.wav | tools/make_sounds.py | 05c738d6f401eade |
| gameover.wav | Kenney Digital Audio, zapThreeToneDown | 377e7d2fa186167b |
| hit_chip.wav | Kenney Impact Sounds, impactTin_medium_000 | fa9b83ef165316d2 |
| impact_spark.wav | Kenney Impact Sounds, impactGlass_light_000 | 294d2693d9b71008 |
| launch_spark.wav | Kenney Digital Audio, laser1 | aebaa32be9011214 |
| pickup.wav | tools/make_sounds.py | b33236c49b1396b2 |
| rewind.wav | tools/make_sounds.py | fcbf95ca2a1a93e3 |
| slowmo.wav | tools/make_sounds.py | be6b06af273efec9 |
| streak0.wav | Kenney Interface Sounds, glass_001 (retuned) | 7850dbdfc3a8565d |
| streak1.wav | Kenney Interface Sounds, glass_001 (retuned) | 5a049c92a4ac1c61 |
| streak10.wav | Kenney Interface Sounds, glass_001 (retuned) | 0f933cde60d0ffcb |
| streak11.wav | Kenney Interface Sounds, glass_001 (retuned) | 38dca14921135ea3 |
| streak2.wav | Kenney Interface Sounds, glass_001 (retuned) | 7f5b5629f07f80e1 |
| streak3.wav | Kenney Interface Sounds, glass_001 (retuned) | ea2c82b86c889dea |
| streak4.wav | Kenney Interface Sounds, glass_001 (retuned) | e3413ba601eacdd8 |
| streak5.wav | Kenney Interface Sounds, glass_001 (retuned) | f0f55205e7370d37 |
| streak6.wav | Kenney Interface Sounds, glass_001 (retuned) | 8b62e8e2c9e4daf7 |
| streak7.wav | Kenney Interface Sounds, glass_001 (retuned) | 2daade6ea8bbc5f4 |
| streak8.wav | Kenney Interface Sounds, glass_001 (retuned) | 48207469111eacae |
| streak9.wav | Kenney Interface Sounds, glass_001 (retuned) | e80c48633263fb40 |
| transition.wav | tools/make_sounds.py | 54d4613403feedf0 |
| win.wav | Kenney Digital Audio, zapThreeToneUp | fae4eb17ee0ab19c |
