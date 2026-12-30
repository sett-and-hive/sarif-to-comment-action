#!/usr/bin/env bats

setup() {
  load '../test_helper.sh'
  _test_helper
}

call_generate_marker() {
  # shellcheck disable=SC1091
  source "$PROJECT_ROOT/entrypoint.sh"
  generate_marker "$@"
}

@test "sourcing entrypoint.sh has no side effects" {
  local stdout_file="$TEST_TMPDIR/source-output"
  run bash -c '
    set +eu +o pipefail
    before_opts=$(set +o)
    source "$1" >"$2" 2>&1
    after_opts=$(set +o)
    output=$(<"$2")
    [ -z "$output" ] || { echo "unexpected output: $output" >&2; exit 1; }
    [ "$before_opts" = "$after_opts" ] || { echo "shell options changed" >&2; diff -u <(printf "%s\n" "$before_opts") <(printf "%s\n" "$after_opts") >&2; exit 1; }
  ' _ "$PROJECT_ROOT/entrypoint.sh" "$stdout_file"

  [ "$status" -eq 0 ]
  [ "$output" = "" ]
}

@test "sourcing entrypoint.sh does not overwrite caller main function" {
  run bash -c '
    main() { echo "caller-main"; }
    source "$1"
    main
  ' _ "$PROJECT_ROOT/entrypoint.sh"

  [ "$status" -eq 0 ]
  [ "$output" = "caller-main" ]
}

@test "generate_marker formats backend ID as a sticky HTML comment" {
  run call_generate_marker "backend"

  [ "$status" -eq 0 ]
  [ "$output" = "<!-- sarif-report-sticky-backend -->" ]
}

@test "generate_marker produces distinct markers for different IDs" {
  run call_generate_marker "frontend"
  [ "$status" -eq 0 ]
  local frontend_marker="$output"

  run call_generate_marker "backend"
  [ "$status" -eq 0 ]
  local backend_marker="$output"

  [ "$frontend_marker" = "<!-- sarif-report-sticky-frontend -->" ]
  [ "$backend_marker" = "<!-- sarif-report-sticky-backend -->" ]
  [ "$frontend_marker" != "$backend_marker" ]
}

@test "generate_marker preserves hyphens, underscores, and spaces" {
  run call_generate_marker "api-v2_scan"
  [ "$status" -eq 0 ]
  [ "$output" = "<!-- sarif-report-sticky-api-v2_scan -->" ]

  run call_generate_marker "Backend Scan"
  [ "$status" -eq 0 ]
  [ "$output" = "<!-- sarif-report-sticky-Backend Scan -->" ]
}

@test "generate_marker rejects IDs containing HTML comment terminator" {
  run call_generate_marker "backend-->injected"

  [ "$status" -ne 0 ]
  [[ $output == *"-->"* ]]
  [[ $output != *"<!-- sarif-report-sticky-"* ]]
}
