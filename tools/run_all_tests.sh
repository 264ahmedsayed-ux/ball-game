#!/usr/bin/env bash
# Full regression: usage  tools/run_all_tests.sh <out_dir>
# Writes one log per suite into <out_dir>/logs and a summary line per suite to <out_dir>/summary.txt
G="G:/Ball Game/Godot_v4.3-stable_win64.exe/Godot_v4.3-stable_win64_console.exe"
O="$1"; mkdir -p "$O/logs" "$O/shots" "$O/gameplay"; : > "$O/summary.txt"
sum() { echo "$1" | tee -a "$O/summary.txt"; }
for t in unit_tests phase2_tests phase3_tests phase3_integration_test phase3_bot smoke_test determinism_test layout_fingerprint pacing_verify phase3_values_lock; do
  [ -f tests/$t.gd ] || continue
  timeout 300 "$G" --headless --path . -s tests/$t.gd 2>&1 | grep -vE "^$|Parameter \"m\" is null|mesh_get_surface_count" > "$O/logs/${t}_headless.txt"
  sum "headless $t: $(grep -E 'checks passed|PASS|FAIL|passed' "$O/logs/${t}_headless.txt" | tr '\n' ' ' | cut -c1-200)"
done
timeout 300 "$G" --headless --path . -s tests/layout_fingerprint.gd -- --legacy 2>&1 | grep -vE "^$|Parameter \"m\" is null|mesh_get_surface_count" > "$O/logs/layout_fingerprint_phase2_2.txt"
sum "headless layout_fingerprint --legacy (Phase 2.2 layouts reproduced by profile legacy_25): $(grep -E 'LAYOUT_FINGERPRINT' "$O/logs/layout_fingerprint_phase2_2.txt")"
timeout 300 "$G" --path . -s tests/unit_tests.gd 2>&1 | grep -vE "^$" > "$O/logs/unit_tests_windowed.txt"
sum "windowed unit_tests: $(grep -E 'checks passed|UNIT_TESTS' "$O/logs/unit_tests_windowed.txt" | tr '\n' ' ')"
timeout 300 "$G" --path . -s tests/phase2_visual_tests.gd -- "$O/shots" 2>&1 | grep -vE "^$" > "$O/logs/phase2_visual_tests.txt"
timeout 300 "$G" --path . -s tests/phase3_visual_tests.gd -- "$O/shots" 2>&1 | grep -vE "^$" > "$O/logs/phase3_visual_tests.txt"
sum "windowed phase3_visual_tests: $(grep -E 'checks passed|PHASE3_VISUAL' "$O/logs/phase3_visual_tests.txt" | tr '\n' ' ')"
mkdir -p "$O/shots_fragments" "$O/shots_identity"
timeout 300 "$G" --path . -s tests/phase3_fragment_visibility.gd -- "$O/shots_fragments" --assert 2>&1 | grep -vE "^$" > "$O/logs/phase3_fragment_visibility.txt"
sum "windowed phase3_fragment_visibility: $(grep -E 'FRAGMENT_VISIBILITY' "$O/logs/phase3_fragment_visibility.txt" | tr '\n' ' ')"
timeout 400 "$G" --path . -s tests/phase3_identity_tests.gd -- "$O/shots_identity" 2>&1 | grep -vE "^$" > "$O/logs/phase3_identity_tests.txt"
sum "windowed phase3_identity_tests: $(grep -E 'IDENTITY' "$O/logs/phase3_identity_tests.txt" | tr '\n' ' ')"
timeout 300 "$G" --path . -s tests/draw_discrepancy.gd 2>&1 | grep -vE "^$" > "$O/logs/draw_discrepancy.txt"
sum "draw_discrepancy (informational): $(grep -E '^---' "$O/logs/draw_discrepancy.txt" | cut -c1-110 | tr '\n' '|')"
sum "windowed phase2_visual_tests: $(grep -E 'checks passed|PHASE2_VISUAL' "$O/logs/phase2_visual_tests.txt" | tr '\n' ' ')"
timeout 300 "$G" --path . -s tests/memory_probe.gd -- "$O/logs/memory.txt" 2>&1 | grep "^run" | cut -c1-190 > "$O/logs/memory_summary.txt"
sum "memory_probe: first/last: $(head -1 "$O/logs/memory_summary.txt" | cut -c1-150) || $(tail -1 "$O/logs/memory_summary.txt" | cut -c1-150)"
timeout 300 "$G" --path . -s tests/drawcall_probe.gd 2>&1 | grep -vE "^$" > "$O/logs/drawcall_probe.txt"
sum "drawcall_probe: $(grep -E 'total draws' "$O/logs/drawcall_probe.txt") | $(grep 'HUD canvas' "$O/logs/drawcall_probe.txt" | tr -s ' ')"
timeout 600 "$G" --path . -s tests/landscape_validation.gd -- "$O/shots" 2>&1 | grep -vE "^$" > "$O/logs/landscape_validation.txt"
sum "landscape_validation: $(grep summary "$O/logs/landscape_validation.txt")"
timeout 600 "$G" --path . -s tests/visual_validation.gd -- "$O/gameplay" 2>&1 | grep -vE "^$" > "$O/logs/visual_validation.txt"
sum "visual_validation: $(grep -E '^== ' "$O/logs/visual_validation.txt" | tail -1) | $(grep -E 'draw calls last frame' "$O/logs/visual_validation.txt") | $(grep -E '^fps' "$O/logs/visual_validation.txt")"
sum "project.godot: $(grep -E 'viewport_width|viewport_height|orientation|stretch/mode|stretch/aspect' project.godot | tr '\n' ' ')"
