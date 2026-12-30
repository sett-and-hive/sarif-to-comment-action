#!/bin/bash

# entrypoint.sh API
# $1 - sarif-file
# $2 - token
# $3 - repository
# $4 - branch
# $5 - pr-number
# $6 - title
# $7 - show-rule-details
# $8 - dry-run
# $9 - odc-sarif
# ${10} - simple

generate_marker() {
  local id="$1"
  if [[ $id == *"-->"* ]]; then
    printf 'ERROR: marker ID must not contain -->\n' >&2
    return 1
  fi
  printf '<!-- sarif-report-sticky-%s -->\n' "$id"
}

find_comment_id() {
  local owner="$1"
  local repo="$2"
  local pr_number="$3"
  local marker="$4"
  local comments_json
  local comment_ids

  comments_json=$(gh api --paginate "repos/${owner}/${repo}/issues/${pr_number}/comments") || return $?
  comment_ids=$(printf '%s\n' "$comments_json" | jq -r --arg marker "$marker" '.[] | select((.body // "") | contains($marker)) | .id') || return $?

  if [ -n "$comment_ids" ]; then
    printf '%s\n' "${comment_ids%%$'\n'*}"
  fi
}

fix_odc_sarif() {
  ord_sarif="$SARIF_FILE"
  mod_sarif=$(mktemp "/tmp/SARIF_FILE.XXXXXX.mod") || exit 5
  jq '.runs[].tool.driver.rules[] |= . + {"defaultConfiguration": { "level": "error"}}' "$ord_sarif" >"$mod_sarif"
  SARIF_FILE="$mod_sarif"
}

test_if_file_exists() {
  if ! test -f "$SARIF_FILE"; then
    echo "ERROR: No SARIF file found at $SARIF_FILE"
    exit 2
  fi
}

test_if_json_is_valid() {
  if ! jq -e . "$SARIF_FILE" >/dev/null; then
    echo "ERROR: Bad JSON in $SARIF_FILE"
    exit 3
  fi
}

test_if_sarif_has_runs() {
  str=$(jq -e '.runs[].tool.driver.rules[]' "$SARIF_FILE")
  if [ ${#str} = 0 ]; then
    echo "ERROR: Bad SARIF format in $SARIF_FILE"
    exit 4
  fi
}

generate_report() {
  local sarif_file="$1"
  local token="$2"
  local comment_url="$3"
  local owner="$4"
  local repo="$5"
  local branch="$6"
  local title="$7"
  local show_rule_details="$8"
  local dry_run=true
  local simple="$9"

  "$SARIF_TO_COMMENT" \
    --dryRun "$dry_run" \
    --token "$token" \
    --commentUrl "$comment_url" \
    --sarifContentOwner "$owner" \
    --sarifContentRepo "$repo" \
    --sarifContentBranch "$branch" \
    --title "$title" \
    --ruleDetails "$show_rule_details" \
    --simple "$simple" \
    "$sarif_file"
}

if [[ ${BASH_SOURCE[0]} == "$0" ]]; then
  set -o pipefail
  set -eu

  main() {
    SARIF_FILE=$1
    TOKEN=$2
    REPOSITORY=$3
    BRANCH=$4
    PR_NUMBER=$5
    TITLE=$6
    SHOW_RULE_DETAILS=$7
    ODC_SARIF=$9
    SIMPLE=${10}

    OWNER=$(echo "$REPOSITORY" | awk -F[/] '{print $1}')
    REPO=$(echo "$REPOSITORY" | awk -F[/] '{print $2}')
    URL="https://github.com/$REPOSITORY/pull/$PR_NUMBER"

    # Isolate npm completely from /github/home (GitHub overrides HOME to /github/home)
    # Use a throwaway home and cache inside the container filesystem.
    export HOME=/tmp/npm-home
    export npm_config_cache="$HOME/.npm"

    mkdir -p "$npm_config_cache"
    chmod 700 "$HOME" "$npm_config_cache" || true

    # Test for bad JSON here
    test_if_file_exists "$SARIF_FILE"
    test_if_json_is_valid "$SARIF_FILE"
    test_if_sarif_has_runs "$SARIF_FILE"

    if [ "$ODC_SARIF" == "true" ]; then
      fix_odc_sarif
    fi

    if [ -x /usr/local/bin/sarif-to-comment ]; then
      SARIF_TO_COMMENT=/usr/local/bin/sarif-to-comment
    elif [ -x ./node_modules/.bin/sarif-to-comment ]; then
      SARIF_TO_COMMENT=./node_modules/.bin/sarif-to-comment
    else
      echo "ERROR: sarif-to-comment executable was not installed"
      exit 6
    fi

    echo "Capturing report..."
    if REPORT_CONTENT=$(generate_report \
      "$SARIF_FILE" \
      "$TOKEN" \
      "$URL" \
      "$OWNER" \
      "$REPO" \
      "$BRANCH" \
      "$TITLE" \
      "$SHOW_RULE_DETAILS" \
      "$SIMPLE"); then
      RC=0
    else
      RC=$?
    fi
    printf '%s\n' "$REPORT_CONTENT"
    #echo "output={$RC}" >>"$GITHUB_OUTPUT"
    echo "RC = $RC"
    exit "$RC"
  }

  main "$@"
fi
