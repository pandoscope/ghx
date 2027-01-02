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

# view_issue_of <remote-url>
# Runs `ghx issue view 1` in a repo with that remote and a mocked curl.
# Returns: $status and $output as set by `run`.
view_issue_of() {
    make_repo "$1"
    make_mock_curl
    export GHX_FORGEJO_TOKEN="sekrit-token-123"
    run "$GHX" issue view 1
}

# assert_only_request_to <url>
# Returns: 0 when ghx succeeded and the mocked curl got this URL and no other.
assert_only_request_to() {
    echo "status=$status output=$output"
    [ "$status" -eq 0 ]
    local requested
    requested="$(grep -E '^https?://' "$MOCK_CURL_ARGV_FILE")"
    echo "requested=$requested"
    [ "$requested" = "$1" ]
}

@test "forgejo: a user name that holds an @ in an http remote stays out of the API URL" {
    view_issue_of "http://frank@example.org:hunter2@git.example.com/frank/widgets.git"
    assert_only_request_to "https://git.example.com/api/v1/repos/frank/widgets/issues/1"
}

@test "forgejo: a password that holds an @ in an http remote stays out of the API URL" {
    view_issue_of "http://frank:hun@ter2@git.example.com/frank/widgets.git"
    assert_only_request_to "https://git.example.com/api/v1/repos/frank/widgets/issues/1"
}

@test "forgejo: a user name that holds an @ in an ssh remote stays out of the API URL" {
    view_issue_of "ssh://frank@example.org@git.example.com:2222/frank/widgets.git"
    assert_only_request_to "https://git.example.com/api/v1/repos/frank/widgets/issues/1"
}

@test "forgejo: an @ in the path of an ssh remote is no end of userinfo" {
    view_issue_of "ssh://git@git.example.com/frank/wid@gets.git"
    assert_only_request_to "https://git.example.com/api/v1/repos/frank/wid@gets/issues/1"
}

@test "forgejo: a user name that holds an @ in an scp remote stays out of the API URL" {
    view_issue_of "frank@example.org@git.example.com:frank/widgets.git"
    assert_only_request_to "https://git.example.com/api/v1/repos/frank/widgets/issues/1"
}

@test "forgejo: a user name before a bracketed scp host stays out of the API URL" {
    view_issue_of "frank@example.org@[::1]:frank/widgets.git"
    assert_only_request_to "https://[::1]/api/v1/repos/frank/widgets/issues/1"
}

@test "forgejo: userinfo inside the brackets of an scp remote stays out of the API URL" {
    view_issue_of "[frank:hun@ter2@git.example.com:2222]:frank/widgets.git"
    assert_only_request_to "https://git.example.com/api/v1/repos/frank/widgets/issues/1"
}

@test "forgejo: a user name with a colon in brackets stays out of the API URL" {
    view_issue_of "fr[an:k]@git.example.com:frank/widgets.git"
    assert_only_request_to "https://git.example.com/api/v1/repos/frank/widgets/issues/1"
}

@test "forgejo: an unclosed bracket in an scp user name does not hide the host" {
    view_issue_of "fr[ank@git.example.com:frank/widgets.git"
    assert_only_request_to "https://git.example.com/api/v1/repos/frank/widgets/issues/1"
}

@test "forgejo: an @ in the path of an scp remote is no end of userinfo" {
    view_issue_of "git.example.com:frank/wid@gets.git"
    assert_only_request_to "https://git.example.com/api/v1/repos/frank/wid@gets/issues/1"
}

# assert_no_host_exit
# Returns: 0 when ghx exited 4 with the no-host message, sent no request and
# printed neither the user name nor the password of the remote.
assert_no_host_exit() {
    echo "status=$status output=$output"
    [ "$status" -eq 4 ]
    [ ! -e "$MOCK_CURL_ARGV_FILE" ]
    [[ "$output" == *"names no host"* ]]
    [[ "$output" != *frank* ]]
    [[ "$output" != *hunter2* ]]
}

@test "forgejo: a file remote exits 4 without a request" {
    view_issue_of "file:///srv/git/frank/widgets.git"
    assert_no_host_exit
}

@test "forgejo: an http remote that names only a port exits 4 without a request" {
    view_issue_of "http://:3000/frank/widgets.git"
    assert_no_host_exit
}

@test "forgejo: an ssh remote that names only a port exits 4 without a request" {
    view_issue_of "ssh://:2222/frank/widgets.git"
    assert_no_host_exit
}

@test "forgejo: userinfo before a port and no host in an http remote exits 4 without a request" {
    view_issue_of "http://frank:hunter2@:3000/frank/widgets.git"
    assert_no_host_exit
}

@test "forgejo: a scheme with a digit or a capital is no host" {
    view_issue_of "s3:///frank/widgets.git"
    assert_no_host_exit
    git remote set-url origin "HTTP://:3000/frank/widgets.git"
    run "$GHX" issue view 1
    assert_no_host_exit
}

@test "forgejo: an https remote with a scheme in capitals keeps its port" {
    view_issue_of "HTTPS://git.example.com:3000/frank/widgets.git"
    assert_only_request_to "https://git.example.com:3000/api/v1/repos/frank/widgets/issues/1"
}

@test "forgejo: an scp remote that names no host exits 4 without a request" {
    view_issue_of "frank@:frank/widgets.git"
    assert_no_host_exit
}

@test "forgejo: a local path that holds an @ and a colon exits 4 without a request" {
    view_issue_of "/srv/frank@example.org:git/widgets.git"
    [ "$status" -eq 4 ]
    [ ! -e "$MOCK_CURL_ARGV_FILE" ]
}
