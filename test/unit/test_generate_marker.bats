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
  run bash -c 'source "$1"' _ "$PROJECT_ROOT/entrypoint.sh"

  [ "$status" -eq 0 ]
  [ "$output" = "" ]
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
