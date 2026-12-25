#!/usr/bin/env bats
# Forgejo verbs that take a label or milestone name the repository lacks:
# exit 1, print one error, send no write.

load test_helper

# The mock repository has the labels "bug" (id 11), "docs" (id 12) and
# "ci" (id 13), and the milestone "v1" (id 3).
setup() {
    common_setup
    make_repo "https://git.example.com/frank/widgets.git"
    make_mock_curl
    export GHX_FORGEJO_TOKEN="tkn"
    export MOCK_CURL_SCRIPT="$TEST_TMP/curl_script.sh"
    cat > "$MOCK_CURL_SCRIPT" <<'SCRIPT'
case "${!#}" in
    */repos/frank/widgets/labels) MOCK_CURL_STDOUT='[{"id":11,"name":"bug"},{"id":12,"name":"docs"},{"id":13,"name":"ci"}]' ;;
    */repos/frank/widgets/milestones) MOCK_CURL_STDOUT='[{"id":3,"title":"v1"}]' ;;
esac
SCRIPT
}

# assert_stopped <message>
# Passes when the last `run` exited 1, printed only <message>, and no
# POST, PATCH or DELETE reached the API.
assert_stopped() {
    [ "$status" -eq 1 ] || { echo "status=$status output=$output"; return 1; }
    [ "$output" = "$1" ] || { echo "output=$output"; return 1; }
    if grep -xE 'POST|PATCH|DELETE' "$MOCK_CURL_ARGV_FILE"; then
        cat "$MOCK_CURL_ARGV_FILE"
        return 1
    fi
}

@test "issue edit --add-label with a missing label stops before any write" {
    run "$GHX" issue edit 5 --add-label no-such-label
    assert_stopped "ghx: label not found on repo: name=no-such-label"
}

@test "pr edit --add-label with a missing label stops before any write" {
    run "$GHX" pr edit 5 --add-label no-such-label
    assert_stopped "ghx: label not found on repo: name=no-such-label"
}

@test "a stopped edit is logged with its exit code" {
    run "$GHX" issue edit 5 --add-label no-such-label
    tail -1 "$GHX_LOG_FILE" | grep -qF $'decision=routed\texit=1'
}

@test "pr edit with a missing label requests no reviewer" {
    run "$GHX" pr edit 5 --add-label no-such-label --add-reviewer alice
    assert_stopped "ghx: label not found on repo: name=no-such-label"
}

@test "issue edit --milestone with a missing milestone stops before any write" {
    run "$GHX" issue edit 5 --milestone no-such-milestone
    assert_stopped "ghx: milestone not found on repo: title=no-such-milestone"
}

@test "pr edit --milestone with a missing milestone stops before any write" {
    run "$GHX" pr edit 5 --milestone no-such-milestone
    assert_stopped "ghx: milestone not found on repo: title=no-such-milestone"
}

@test "issue edit --remove-label with a missing label stops before any write" {
    run "$GHX" issue edit 5 --remove-label no-such-label
    assert_stopped "ghx: label not found on repo: name=no-such-label"
}

@test "pr edit --remove-label with a missing label stops before any write" {
    run "$GHX" pr edit 5 --remove-label no-such-label
    assert_stopped "ghx: label not found on repo: name=no-such-label"
}

@test "an edit whose names all exist sends one write per change" {
    run "$GHX" issue edit 5 --add-label bug --remove-label docs --remove-label ci --milestone v1
    [ "$status" -eq 0 ]
    [ -z "$output" ]
    [ "$(grep -cxE 'POST|PATCH|DELETE' "$MOCK_CURL_ARGV_FILE")" -eq 4 ]
    grep -qxF '{"labels":[11]}' "$MOCK_CURL_ARGV_FILE"
    grep -qF '/issues/5/labels/12' "$MOCK_CURL_ARGV_FILE"
    grep -qF '/issues/5/labels/13' "$MOCK_CURL_ARGV_FILE"
    grep -qxF '{"milestone":3}' "$MOCK_CURL_ARGV_FILE"
}

@test "an edit with a missing name writes none of its other changes" {
    run "$GHX" issue edit 5 --add-label bug --remove-label no-such-label
    assert_stopped "ghx: label not found on repo: name=no-such-label"
    run "$GHX" issue edit 5 --remove-label docs --remove-label no-such-label
    assert_stopped "ghx: label not found on repo: name=no-such-label"
    run "$GHX" pr edit 5 --add-label bug --add-assignee alice --milestone no-such-milestone
    assert_stopped "ghx: milestone not found on repo: title=no-such-milestone"
}

@test "issue create with a missing label or milestone posts nothing" {
    run "$GHX" issue create --title t --label no-such-label
    assert_stopped "ghx: label not found on repo: name=no-such-label"
    run "$GHX" issue create --title t --milestone no-such-milestone
    assert_stopped "ghx: milestone not found on repo: title=no-such-milestone"
}

@test "a failed name lookup prints only the API error" {
    export MOCK_CURL_HTTP_CODE=403
    echo "MOCK_CURL_STDOUT='{\"message\":\"token lacks scope\"}'" >> "$MOCK_CURL_SCRIPT"
    run "$GHX" issue edit 5 --add-label bug
    assert_stopped "ghx: forgejo API error 403 on GET repos/frank/widgets/labels: token lacks scope"
    run "$GHX" issue edit 5 --milestone v1
    assert_stopped "ghx: forgejo API error 403 on GET repos/frank/widgets/milestones: token lacks scope"
}
