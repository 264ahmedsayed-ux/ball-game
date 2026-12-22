# Music

`music_0.wav` ... `music_7.wav`: one seamless 4-bar loop per tempo tier (120 BPM, +12 per tier, up to 204 BPM).
Original and synthesized from sine/noise maths by `tools/make_music.py` (no samples or third-party audio).
Regenerate with `python tools/make_music.py`, then let Godot re-import. Keep BPM_BASE / BPM_STEP / TIERS in the
script in sync with `MUSIC_BPM_BASE`, `MUSIC_BPM_STEP` and `MUSIC_LEVELS` in `scripts/core/config.gd`.
`scripts/audio/music.gd` plays them (cross-fade on every level-up).
