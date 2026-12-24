#!/usr/bin/env bash
# Runs every test in this folder headless and fails if any of them fails.
#
# The tests use assert(). In Godot a failed assert only aborts the function it
# is in: the script carries on, prints "All ... tests passed!" and exits 0. So
# neither the exit code nor that line can be trusted on their own — this runner
# also fails a test that logged a script error, never reached its "passed"
# line, or hung.
#
# Usage:  tests/run_tests.sh [name ...]      e.g.  tests/run_tests.sh test_hud
# Godot:  $GODOT, else `godot` on PATH, else the macOS app bundle.

set -u

TESTS_DIR="$(cd "$(dirname "$0")" && pwd)"
PROJECT_DIR="$(dirname "$TESTS_DIR")"
TIMEOUT_SECONDS="${TEST_TIMEOUT:-120}"

GODOT_BIN="${GODOT:-}"
if [ -z "$GODOT_BIN" ]; then
	if command -v godot >/dev/null 2>&1; then
		GODOT_BIN="godot"
	elif [ -x "/Applications/Godot.app/Contents/MacOS/Godot" ]; then
		GODOT_BIN="/Applications/Godot.app/Contents/MacOS/Godot"
	else
		echo "Godot not found: set GODOT=/path/to/godot" >&2
		exit 2
	fi
fi

if [ "$#" -gt 0 ]; then
	names=("$@")
else
	names=()
	for script in "$TESTS_DIR"/test_*.gd; do
		names+=("$(basename "$script" .gd)")
	done
fi

log="$(mktemp)"
trap 'rm -f "$log"' EXIT
failed=()

for name in "${names[@]}"; do
	name="${name%.gd}"
	name="${name%.tscn}"
	# A test with a scene runs as that scene; one without is a SceneTree script.
	if [ -f "$TESTS_DIR/$name.tscn" ]; then
		target=("res://tests/$name.tscn")
	elif [ -f "$TESTS_DIR/$name.gd" ]; then
		target=(-s "res://tests/$name.gd")
	else
		echo "FAIL  $name (no such test)"
		failed+=("$name")
		continue
	fi

	# perl's alarm stands in for `timeout`, which macOS does not ship.
	perl -e 'alarm shift; exec @ARGV' "$TIMEOUT_SECONDS" \
		"$GODOT_BIN" --headless --path "$PROJECT_DIR" "${target[@]}" >"$log" 2>&1
	status=$?

	reason=""
	if [ "$status" -eq 142 ]; then
		reason="timed out after ${TIMEOUT_SECONDS}s"
	elif [ "$status" -ne 0 ]; then
		reason="exit code $status"
	elif grep -q "SCRIPT ERROR" "$log"; then
		reason="script error"
	elif ! grep -q "^All .* passed" "$log"; then
		reason="never reached its \"passed\" line"
	fi

	if [ -n "$reason" ]; then
		echo "FAIL  $name ($reason)"
		grep -v "^$" "$log" | grep -v "^Godot Engine" | sed 's/^/      /'
		failed+=("$name")
	else
		echo "ok    $name ($(grep -c "PASS" "$log") checks)"
	fi
done

echo
if [ "${#failed[@]}" -gt 0 ]; then
	echo "${#failed[@]} of ${#names[@]} failed: ${failed[*]}"
	exit 1
fi
echo "All ${#names[@]} test files passed."
