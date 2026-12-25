#!/usr/bin/env bats
# Forgejo verbs that take a label or milestone name the repository lacks:
# exit 1, print one error, send no write.

load test_helper

# The mock repository has the label "bug" (id 11) and the milestone "v1" (id 3).
setup() {
    common_setup
    make_repo "https://git.example.com/frank/widgets.git"
    make_mock_curl
    export GHX_FORGEJO_TOKEN="tkn"
    export MOCK_CURL_SCRIPT="$TEST_TMP/curl_script.sh"
    cat > "$MOCK_CURL_SCRIPT" <<'SCRIPT'
case "${!#}" in
    */repos/frank/widgets/labels) MOCK_CURL_STDOUT='[{"id":11,"name":"bug"}]' ;;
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
