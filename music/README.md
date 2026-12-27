# Music

`scripts/audio/music.gd` shuffles these tracks at random. All are listed as **CC0 1.0** (free for commercial use, no
credit required). They are unmodified copies, downloaded 2026-12-27 from the `zuujis-cc0` GitHub collection of
OpenGameArt music (repository number in the table).

| file | title | author | OpenGameArt page | repository | sha256 (first 16) |
|---|---|---|---|---|---|
| cyber_anxiety.ogg | Cyber Anxiety | Holizna | https://opengameart.org/content/retro-wave-collection | opengameart-music-23 | 8a9642e7337b3911 |
| imaginary_dystopia.ogg | Imaginary Dystopia | Spring Spring | https://opengameart.org/content/imaginary-dystopia | opengameart-music-64 | a12132b5aa1f73bf |
| circuit_veil.mp3 | Circuit Veil | cinameng | https://opengameart.org/content/circuit-veil | opengameart-music-13 | eb1a27b1801dc5f0 |
| menace.ogg | Menace Synth Track | killerfishred | https://opengameart.org/content/menace-synth-track | opengameart-music-75 | 673191df79a7e6c4 |
| cyber_runner.ogg | Cyber Runner Music | ansimuz | https://opengameart.org/content/cyber-runner-music | opengameart-music-47 | 2cf1ceb63bdcd989 |
| fast_pulse.ogg | Fast Pulse | oglsdl | https://opengameart.org/content/fast-pulse | opengameart-music-74 | 40a90c03e009a891 |
| cyber_core.ogg | Cyber Core | oglsdl | https://opengameart.org/content/cyber-core | opengameart-music-3 | 1437f57957764dca |
| hyperpulse_generator.ogg | Hyperpulse Generator | oglsdl | https://opengameart.org/content/hyperpulse-generator | opengameart-music-18 | 83857dd9e1275d34 |

To add a track, put the file here and add it to `TRACKS` in `music.gd` with its loudness gain and end point.
`tools/make_music.py` generated the earlier synthesized loops; the game no longer uses them.
