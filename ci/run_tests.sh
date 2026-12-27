#!/usr/bin/env bash
# Runs the headless test suites and fails if any of them fails.  Usage: GODOT=/path/to/godot ci/run_tests.sh
set -u
cd "$(dirname "$0")/.."
export GODOT="${GODOT:-godot}" LOGS="${LOGS:-$(mktemp -d)}"

SUITES="phase4_planner_test phase4_planner_v2_test powerup_test rooms_test extras_test phase3_integration_test
determinism_test phase4_library_test records_test kinetic_test smoke_test pacing_verify rewarded_ad_test
endless_test checkpoint_test shield_integration_test unit_tests settings_test startup_test bounce_test
phase4_switch_test admob_ads_test streak_integration_test layout_fingerprint coach_test lives_test phase3_bot
max_ammo_test phase2_tests phase3_tests phase3_values_lock phase4_chunk_format_test level_model_test
shield_test streak_model_test"

run_suite() {
	local log="$LOGS/$1.log" code
	timeout 900 "$GODOT" --headless --path . -s "tests/$1.gd" > "$log" 2>&1; code=$?
	if [ $code -eq 0 ] && grep -qaE 'PASS|checks passed, 0 failed' "$log" && ! grep -qaE 'SCRIPT ERROR|Parse Error' "$log"; then
		echo "ok    $1"
	else
		echo "FAIL  $1 (exit $code)"; grep -aE 'FAIL|SCRIPT ERROR|Parse Error' "$log" | head -20; tail -5 "$log"
		touch "$LOGS/failed"
	fi
}
export -f run_suite

rm -f "$LOGS/failed"
echo $SUITES | tr ' ' '\n' | xargs -P "${JOBS:-4}" -I{} bash -c 'run_suite {}'
run_suite saved_game_test   # alone: the other suites clear the same save file
[ ! -e "$LOGS/failed" ]
