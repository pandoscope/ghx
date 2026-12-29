#!/usr/bin/env bats
# Backend dispatch: remote host decides github (gh forward) vs forgejo (REST).

load test_helper

setup() { common_setup; }

@test "github remote forwards implemented verb to gh with identical args" {
    make_repo "https://github.com/pandoscope/ghx.git"
    make_mock_gh
    export MOCK_GH_STDOUT="issue list output"
    run "$GHX" issue list
    [ "$status" -eq 0 ]
    [ "$output" = "issue list output" ]
    [ "$(cat "$MOCK_GH_ARGV_FILE")" = "issue
list" ]
}

@test "github backend passes gh's exit code through" {
    make_repo "git@github.com:pandoscope/ghx.git"
    make_mock_gh
    export MOCK_GH_EXIT=7
    run "$GHX" issue list
    [ "$status" -eq 7 ]
}

@test "routed invocation logs backend, verb and decision" {
    make_repo "https://github.com/pandoscope/ghx.git"
    make_mock_gh
    run "$GHX" issue list
    local line
    line="$(tail -1 "$GHX_LOG_FILE")"
    echo "$line" | grep -qF "decision=routed"
    echo "$line" | grep -qF "backend=github"
    echo "$line" | grep -qF "verb=issue list"
}

@test "no git remote exits 4 with clear message" {
    make_repo
    run "$GHX" issue list
    [ "$status" -eq 4 ]
    echo "$output" | grep -qiF "remote"
}

@test "outside a git repo exits 4" {
    cd "$TEST_TMP"
    run "$GHX" issue list
    [ "$status" -eq 4 ]
}

@test "forgejo: the port of an ssh remote is not carried over to the API URL" {
    make_repo "ssh://git@git.example.com:2222/frank/widgets.git"
    make_mock_curl
    export GHX_FORGEJO_TOKEN="sekrit-token-123"
    run "$GHX" issue view 1
    [ "$status" -eq 0 ]
    grep -qxF "https://git.example.com/api/v1/repos/frank/widgets/issues/1" "$MOCK_CURL_ARGV_FILE"
}

@test "forgejo: requests go to the port that an https remote names" {
    make_repo "https://git.example.com:3000/frank/widgets.git"
    make_mock_curl
    export GHX_FORGEJO_TOKEN="sekrit-token-123"
    run "$GHX" issue view 1
    [ "$status" -eq 0 ]
    grep -qxF "https://git.example.com:3000/api/v1/repos/frank/widgets/issues/1" "$MOCK_CURL_ARGV_FILE"
}

@test "forgejo: userinfo of an https remote is left out, its port stays" {
    make_repo "https://frank:hunter2@git.example.com:3000/frank/widgets.git"
    make_mock_curl
    export GHX_FORGEJO_TOKEN="sekrit-token-123"
    run "$GHX" issue view 1
    [ "$status" -eq 0 ]
    grep -qxF "https://git.example.com:3000/api/v1/repos/frank/widgets/issues/1" "$MOCK_CURL_ARGV_FILE"
}

@test "forgejo: an https remote with an IPv6 address keeps its port" {
    make_repo "https://[::1]:3000/frank/widgets.git"
    make_mock_curl
    export GHX_FORGEJO_TOKEN="sekrit-token-123"
    run "$GHX" issue view 1
    [ "$status" -eq 0 ]
    grep -qxF "https://[::1]:3000/api/v1/repos/frank/widgets/issues/1" "$MOCK_CURL_ARGV_FILE"
}

@test "forgejo: a user name that holds an @ stays out of the API URL" {
    make_repo "https://frank@example.org:hunter2@git.example.com:3000/frank/widgets.git"
    make_mock_curl
    export GHX_FORGEJO_TOKEN="sekrit-token-123"
    run "$GHX" issue view 1
    [ "$status" -eq 0 ]
    grep -qxF "https://git.example.com:3000/api/v1/repos/frank/widgets/issues/1" "$MOCK_CURL_ARGV_FILE"
}

@test "forgejo: a password that holds an @ stays out of the API URL" {
    make_repo "https://frank:hun@ter2@git.example.com:3000/frank/widgets.git"
    make_mock_curl
    export GHX_FORGEJO_TOKEN="sekrit-token-123"
    run "$GHX" issue view 1
    [ "$status" -eq 0 ]
    grep -qxF "https://git.example.com:3000/api/v1/repos/frank/widgets/issues/1" "$MOCK_CURL_ARGV_FILE"
}

@test "forgejo: an https remote that names no host exits 4 without a request" {
    make_repo "https://frank:hunter2@/frank/widgets.git"
    make_mock_curl
    export GHX_FORGEJO_TOKEN="sekrit-token-123"
    run "$GHX" issue view 1
    [ "$status" -eq 4 ]
    [ ! -e "$MOCK_CURL_ARGV_FILE" ]
    [[ "$output" != *hunter2* ]]
}

@test "forgejo: an https remote that names only a port exits 4 without a request" {
    make_repo "https://:3000/frank/widgets.git"
    make_mock_curl
    export GHX_FORGEJO_TOKEN="sekrit-token-123"
    run "$GHX" issue view 1
    [ "$status" -eq 4 ]
    [ ! -e "$MOCK_CURL_ARGV_FILE" ]
}

@test "forgejo: userinfo before a port and no host exits 4 without a request" {
    make_repo "https://frank:hunter2@:3000/frank/widgets.git"
    make_mock_curl
    export GHX_FORGEJO_TOKEN="sekrit-token-123"
    run "$GHX" issue view 1
    [ "$status" -eq 4 ]
    [ ! -e "$MOCK_CURL_ARGV_FILE" ]
    [[ "$output" != *hunter2* ]]
}
