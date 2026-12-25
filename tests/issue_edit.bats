#!/usr/bin/env bats
# issue edit is metadata-only: exact flag allowlist, everything else rejected.

load test_helper

setup() { common_setup; }

curl_argv() { cat "$MOCK_CURL_ARGV_FILE"; }
curl_arg_after() { awk -v f="$1" '$0==f{getline; print; exit}' "$MOCK_CURL_ARGV_FILE"; }
fj_repo() {
    make_repo "https://git.example.com/frank/widgets.git"
    make_mock_curl
    export GHX_FORGEJO_TOKEN="tkn"
}

# Answers each lookup with its own body: the repo has the label "bug" and
# the milestone "v1", and the issue has no assignee. Call after fj_repo.
script_repo_lookups() {
    cat > "$TEST_TMP/lookups.sh" <<'SCRIPT'
case "${!#}" in
    */labels) MOCK_CURL_STDOUT='[{"id":11,"name":"bug"}]' ;;
    */milestones) MOCK_CURL_STDOUT='[{"id":3,"title":"v1"}]' ;;
    *) MOCK_CURL_STDOUT='{"assignees":[]}' ;;
esac
SCRIPT
    export MOCK_CURL_SCRIPT="$TEST_TMP/lookups.sh"
}

@test "github: allowed edit flags forward to gh" {
    make_repo "https://github.com/frank/widgets.git"
    make_mock_gh
    run "$GHX" issue edit 5 --add-label bug --remove-assignee alice --milestone v1
    [ "$status" -eq 0 ]
    [ "$(cat "$MOCK_GH_ARGV_FILE")" = "issue
edit
5
--add-label
bug
--remove-assignee
alice
--milestone
v1" ]
}

@test "github: --title is rejected with exit 3, gh never invoked" {
    make_repo "https://github.com/frank/widgets.git"
    make_mock_gh
    run "$GHX" issue edit 5 --title "new title"
    [ "$status" -eq 3 ]
    [ ! -f "$MOCK_GH_ARGV_FILE" ]
}

@test "every excluded edit flag is rejected on both verbs" {
    make_repo "https://github.com/frank/widgets.git"
    make_mock_gh
    for flag in --title --body --body-file --add-project --add-sub-issue --add-blocking --parent --type; do
        run "$GHX" issue edit 5 "$flag" x
        [ "$status" -eq 3 ]
        run "$GHX" pr edit 5 "$flag" x
        [ "$status" -eq 3 ]
    done
}

@test "forgejo: --add-label posts to the labels endpoint" {
    fj_repo
    export MOCK_CURL_STDOUT='[{"id":11,"name":"bug"}]'
    run "$GHX" issue edit 5 --add-label bug
    [ "$status" -eq 0 ]
    curl_argv | grep -qF "/api/v1/repos/frank/widgets/issues/5/labels"
    curl_argv | grep -qF "POST"
}

@test "forgejo: --remove-label deletes from the labels endpoint" {
    fj_repo
    export MOCK_CURL_STDOUT='[{"id":11,"name":"bug"}]'
    run "$GHX" issue edit 5 --remove-label bug
    [ "$status" -eq 0 ]
    curl_argv | grep -qF "/api/v1/repos/frank/widgets/issues/5/labels/11"
    curl_argv | grep -qF "DELETE"
}

@test "forgejo: assignee changes PATCH only the assignees field" {
    fj_repo
    export MOCK_CURL_STDOUT='{"assignees":[{"login":"bob"}]}'
    run "$GHX" issue edit 5 --add-assignee alice
    [ "$status" -eq 0 ]
    curl_argv | grep -qF "PATCH"
    local payload
    payload="$(curl_arg_after --data)"
    [ "$(echo "$payload" | jq -c 'keys')" = '["assignees"]' ]
    echo "$payload" | jq -e '.assignees | index("alice")' >/dev/null
    echo "$payload" | jq -e '.assignees | index("bob")' >/dev/null
}

@test "forgejo: --remove-milestone PATCHes milestone null-out" {
    fj_repo
    run "$GHX" issue edit 5 --remove-milestone
    [ "$status" -eq 0 ]
    curl_argv | grep -qF "PATCH"
    [ "$(curl_arg_after --data | jq -c .)" = '{"milestone":0}' ]
}

@test "forgejo: issue edit --add-label with a missing label stops the edit" {
    fj_repo
    export MOCK_CURL_STDOUT='[{"id":11,"name":"bug"}]'
    assert_stops_with "ghx: label not found on repo: name=no-such-label" \
        issue edit 5 --add-label no-such-label
}

@test "forgejo: pr edit --add-label with a missing label stops the edit" {
    fj_repo
    export MOCK_CURL_STDOUT='[{"id":11,"name":"bug"}]'
    assert_stops_with "ghx: label not found on repo: name=no-such-label" \
        pr edit 5 --add-label no-such-label
}

@test "forgejo: issue edit --remove-label with a missing label stops the edit" {
    fj_repo
    export MOCK_CURL_STDOUT='[{"id":11,"name":"bug"}]'
    assert_stops_with "ghx: label not found on repo: name=no-such-label" \
        issue edit 5 --remove-label no-such-label
}

@test "forgejo: pr edit --remove-label with a missing label stops the edit" {
    fj_repo
    export MOCK_CURL_STDOUT='[{"id":11,"name":"bug"}]'
    assert_stops_with "ghx: label not found on repo: name=no-such-label" \
        pr edit 5 --remove-label no-such-label
}

@test "forgejo: issue edit --milestone with a missing title stops the edit" {
    fj_repo
    export MOCK_CURL_STDOUT='[{"id":3,"title":"v1"}]'
    assert_stops_with "ghx: milestone not found on repo: title=no-such-milestone" \
        issue edit 5 --milestone no-such-milestone
}

@test "forgejo: pr edit --milestone with a missing title stops the edit" {
    fj_repo
    export MOCK_CURL_STDOUT='[{"id":3,"title":"v1"}]'
    assert_stops_with "ghx: milestone not found on repo: title=no-such-milestone" \
        pr edit 5 --milestone no-such-milestone
}

@test "forgejo: issue edit with a missing milestone adds no label" {
    fj_repo
    script_repo_lookups
    assert_stops_with "ghx: milestone not found on repo: title=v2" \
        issue edit 5 --add-label bug --milestone v2
}

@test "forgejo: issue edit with a missing --remove-label adds no label" {
    fj_repo
    script_repo_lookups
    assert_stops_with "ghx: label not found on repo: name=no-such-label" \
        issue edit 5 --add-label bug --remove-label no-such-label
}

@test "forgejo: issue edit with a missing milestone changes no assignee" {
    fj_repo
    script_repo_lookups
    assert_stops_with "ghx: milestone not found on repo: title=v2" \
        issue edit 5 --add-assignee alice --milestone v2
}

@test "forgejo: pr edit with a missing milestone writes neither label nor reviewer" {
    fj_repo
    script_repo_lookups
    assert_stops_with "ghx: milestone not found on repo: title=v2" \
        pr edit 5 --add-label bug --add-reviewer alice --milestone v2
}

@test "forgejo: a failed label lookup reports the API error, not a missing label" {
    fj_repo
    export MOCK_CURL_HTTP_CODE=500
    export MOCK_CURL_STDOUT='{"message":"boom"}'
    assert_stops_with "ghx: forgejo API error 500 on GET repos/frank/widgets/labels: boom" \
        issue edit 5 --add-label bug
}

@test "forgejo: a failed milestone lookup reports the API error, not a missing milestone" {
    fj_repo
    export MOCK_CURL_HTTP_CODE=500
    export MOCK_CURL_STDOUT='{"message":"boom"}'
    assert_stops_with "ghx: forgejo API error 500 on GET repos/frank/widgets/milestones: boom" \
        issue edit 5 --milestone v1
}
