# Sound provenance

Every audio file shipped in `res://sounds/` is **original and synthesized from mathematics**
(sine partials, filtered noise, envelopes) by the scripts in `tools/`. No recordings, samples,
sample packs or third-party files are used. Re-generate with:

    python tools/make_sounds.py
    python tools/make_sounds_phase2.py

Phase 2 audit: the prototype files `glass.ogg`, `crystal.ogg` and `throw.ogg` had no recorded origin
(`throw.ogg` even carried a third-party copyright tag). They were removed from the project and
quarantined outside it (`../quarantine/unverified_audio/`, see the README there). A unit test fails
if an `.ogg` appears in this folder or if a sound file is missing from the table below.

| file | generator | sha256 (first 16) |
|---|---|---|
| break_bloom.wav | tools/make_sounds_phase2.py | 4274588481d9cf3b |
| break_brass.wav | tools/make_sounds_phase2.py | 49dd2e0e2534df59 |
| break_ember.wav | tools/make_sounds_phase2.py | b2751540f0b2c81c |
| break_frost.wav | tools/make_sounds_phase2.py | 2153ec97fb6daa91 |
| break_obsidian.wav | tools/make_sounds_phase2.py | b0024a8e4e8defd4 |
| break_prism.wav | tools/make_sounds_phase2.py | bbd8e4612b0b0376 |
| break_resin.wav | tools/make_sounds_phase2.py | bedb25e8f857da54 |
| click_down.wav | tools/make_sounds.py | efa86bf724a021ab |
| click_up.wav | tools/make_sounds.py | c0639034300e625e |
| combo_reset.wav | tools/make_sounds.py | 2721120299919185 |
| combo_up.wav | tools/make_sounds.py | f9695b07e1255461 |
| crash.wav | tools/make_sounds.py | a99cba8fc649b4ca |
| explosion0.wav | tools/make_sounds.py | 04fd446642cfb2aa |
| explosion1.wav | tools/make_sounds.py | 76c0b577d11acb83 |
| explosion2.wav | tools/make_sounds.py | 05c738d6f401eade |
| gameover.wav | tools/make_sounds.py | b085b6743f5868c7 |
| hit_chip.wav | tools/make_sounds_phase2.py | 1d6140c8e6b85b0e |
| impact_spark.wav | tools/make_sounds_phase2.py | daffa80a62871f2f |
| launch_spark.wav | tools/make_sounds_phase2.py | 7bed48ec10fc27fe |
| pickup.wav | tools/make_sounds.py | b33236c49b1396b2 |
| rewind.wav | tools/make_sounds.py | fcbf95ca2a1a93e3 |
| slowmo.wav | tools/make_sounds.py | be6b06af273efec9 |
| streak0.wav | tools/make_sounds.py | ff4e8d81d842a71c |
| streak1.wav | tools/make_sounds.py | 9f0bc3b65e0398b8 |
| streak10.wav | tools/make_sounds.py | 14866999245d1ff1 |
| streak11.wav | tools/make_sounds.py | bd3d2da6253e0ca0 |
| streak2.wav | tools/make_sounds.py | 3fbb5d38ddc2d33d |
| streak3.wav | tools/make_sounds.py | f465fccc42f19fba |
| streak4.wav | tools/make_sounds.py | a9359bc8e18ad8fa |
| streak5.wav | tools/make_sounds.py | 547d882ed2b78527 |
| streak6.wav | tools/make_sounds.py | 0b6470d577c7884d |
| streak7.wav | tools/make_sounds.py | 81d3e8f2f90906a3 |
| streak8.wav | tools/make_sounds.py | 6153b851a790d4c3 |
| streak9.wav | tools/make_sounds.py | f9b6682455c7d6ba |
| transition.wav | tools/make_sounds.py | 54d4613403feedf0 |
| win.wav | tools/make_sounds.py | 3b8717cdde3b86f9 |
