#!/usr/bin/env bats

setup() {
  load '../test_helper.sh'
  _test_helper

  FAKE_BIN_DIR="$TEST_TMPDIR/fake-bin"
  mkdir -p "$FAKE_BIN_DIR"
  export FAKE_BIN_DIR
  export PATH="$FAKE_BIN_DIR:$PATH"
}

install_fake_gh() {
  local script_body="$1"
  cat >"$FAKE_BIN_DIR/gh" <<EOF
#!/usr/bin/env bash
$script_body
EOF
  chmod +x "$FAKE_BIN_DIR/gh"
}

call_find_comment_id() {
  # shellcheck disable=SC1091
  source "$PROJECT_ROOT/entrypoint.sh"
  find_comment_id "$@"
}

@test "find_comment_id queries paginated PR comments endpoint with gh api" {
  local args_file="$TEST_TMPDIR/gh-args"
  install_fake_gh "printf '%s\n' \"\$@\" >\"$args_file\"
printf '[]\n'"

  run call_find_comment_id "sett-and-hive" "sarif-to-comment-action" "42" "<!-- sarif-report-sticky-backend -->"

  [ "$status" -eq 0 ]
  [ "$output" = "" ]
  [ "$(cat "$args_file")" = "$(printf 'api\n--paginate\nrepos/sett-and-hive/sarif-to-comment-action/issues/42/comments')" ]
}

@test "find_comment_id returns numeric ID when marker is present regardless of author" {
  install_fake_gh 'cat <<JSON
[
  {"id": 101, "user": {"login": "octocat"}, "body": "Unrelated comment"},
  {"id": 202, "user": {"login": "enterprise-bot"}, "body": "## Report\n<!-- sarif-report-sticky-backend -->"}
]
JSON'

  run call_find_comment_id "sett-and-hive" "sarif-to-comment-action" "42" "<!-- sarif-report-sticky-backend -->"

  [ "$status" -eq 0 ]
  [ "$output" = "202" ]
}

@test "find_comment_id returns empty string when no comment matches the marker" {
  install_fake_gh 'cat <<JSON
[
  {"id": 101, "body": "Regular review comment"},
  {"id": 202, "body": "## Report\n<!-- sarif-report-sticky-frontend -->"}
]
JSON'

  run call_find_comment_id "sett-and-hive" "sarif-to-comment-action" "42" "<!-- sarif-report-sticky-backend -->"

  [ "$status" -eq 0 ]
  [ "$output" = "" ]
}

@test "find_comment_id returns empty string when comment list is empty" {
  install_fake_gh "printf '[]\n'"

  run call_find_comment_id "sett-and-hive" "sarif-to-comment-action" "42" "<!-- sarif-report-sticky-backend -->"

  [ "$status" -eq 0 ]
  [ "$output" = "" ]
}

@test "find_comment_id ignores comments with null body" {
  install_fake_gh 'cat <<JSON
[
  {"id": 101, "body": null},
  {"id": 303, "body": "Found\n<!-- sarif-report-sticky-backend -->"}
]
JSON'

  run call_find_comment_id "sett-and-hive" "sarif-to-comment-action" "42" "<!-- sarif-report-sticky-backend -->"

  [ "$status" -eq 0 ]
  [ "$output" = "303" ]
}

@test "find_comment_id returns the first matching ID when multiple comments match" {
  install_fake_gh 'cat <<JSON
[
  {"id": 404, "body": "First\n<!-- sarif-report-sticky-backend -->"},
  {"id": 505, "body": "Second\n<!-- sarif-report-sticky-backend -->"}
]
JSON'

  run call_find_comment_id "sett-and-hive" "sarif-to-comment-action" "42" "<!-- sarif-report-sticky-backend -->"

  [ "$status" -eq 0 ]
  [ "$output" = "404" ]
}

@test "find_comment_id finds a match across paginated JSON arrays" {
  install_fake_gh 'cat <<JSON
[
  {"id": 101, "body": "Page 1 comment"}
]
[
  {"id": 606, "body": "Page 2\n<!-- sarif-report-sticky-backend -->"}
]
JSON'

  run call_find_comment_id "sett-and-hive" "sarif-to-comment-action" "42" "<!-- sarif-report-sticky-backend -->"

  [ "$status" -eq 0 ]
  [ "$output" = "606" ]
}

@test "find_comment_id treats marker characters literally without jq injection" {
  install_fake_gh 'cat <<JSON
[
  {"id": 707, "body": "Marker <!-- sarif-report-sticky-a\"b -->"}
]
JSON'

  run call_find_comment_id "sett-and-hive" "sarif-to-comment-action" "42" '<!-- sarif-report-sticky-a"b -->'

  [ "$status" -eq 0 ]
  [ "$output" = "707" ]
}

@test "find_comment_id fails when gh api fails even without pipefail" {
  install_fake_gh 'echo "gh: HTTP 500" >&2; exit 1'

  run bash -c '
    set +o pipefail
    source "$1"
    find_comment_id "sett-and-hive" "sarif-to-comment-action" "42" "<!-- sarif-report-sticky-backend -->"
  ' _ "$PROJECT_ROOT/entrypoint.sh"

  [ "$status" -eq 1 ]
  [[ $output == *"gh: HTTP 500"* ]]
}

@test "find_comment_id fails when gh api returns invalid JSON" {
  install_fake_gh "printf 'not-valid-json\n'"

  run call_find_comment_id "sett-and-hive" "sarif-to-comment-action" "42" "<!-- sarif-report-sticky-backend -->"

  [ "$status" -ne 0 ]
  [ "$status" -ne 127 ]
  [[ $output == *"jq:"* ]]
}
