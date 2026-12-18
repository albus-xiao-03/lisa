#!/bin/bash
# Read this script from the requested commit. Standard output is reserved for verified activation.
set -euo pipefail
umask 077
n=${1:-}
sha=${2:-}
if [[ $# != 2 || ! $n =~ ^[1-9][0-9]*$ || ! $sha =~ ^[0-9a-f]{40}$ ]]; then
    echo "Expected a positive try number and full lowercase commit." >&2
    exit 2
fi
# Hold the same shared home lock as lisa-verify from before the first ledger write.
exec 9<"$HOME"
/usr/bin/perl -MFcntl=:flock -e 'open(my $h, "<&=9") or die "Missing home descriptor\n"; flock($h, LOCK_SH|LOCK_NB) or die "Cleanup busy\n"'
for marker in "$HOME"/.lisa-x1-discard-*; do
    if [[ -e "$marker" || -L "$marker" ]]; then echo "Cleanup pending. See CLEANUP.md" >&2; exit 2; fi
done
main=$(pwd -P)
root=${LISA_X1_TRY_ROOT:-$HOME/LisaVerify/x1a3}
base=${LISA_X1_WORKTREE_ROOT:-$HOME}
home=${LISA_VERIFY_HOME:-$HOME/LisaVerify}
for path in "$root" "$base" "$home"; do
    [[ $path == /* && $path != *$'\n'* && $path != *$'\r'* ]] || exit 2
done
mkdir -p "$root"
[[ $(cd "$root" && pwd -P) == "$root" ]] || exit 2
id=$(od -An -N16 -tx1 /dev/urandom | tr -d ' \n')
[[ $id =~ ^[0-9a-f]{32}$ ]] || exit 2
ledger=$root/tries.jsonl
[[ ! -L $ledger && ( ! -e $ledger || -f $ledger ) ]] || exit 2
printf '{"invocation":"%s","try":"%s","commit":"%s","at":"%s","step":"start"}\n' \
    "$id" "$n" "$sha" "$(date -u +%Y-%m-%dT%H:%M:%SZ)" >>"$ledger"
folder=$root/try-$n
parent=$base/lisa-x1a3-try$n
work=$parent/worktree
owned=no
step=claim
fail_setup() {
    local status=$?
    trap - ERR
    set +e
    printf '{"invocation":"%s","try":"%s","step":"%s","status":"%s"}\n' "$id" "$n" "$step" "$status" >>"$ledger"
    echo "Try $n stopped at $step ($status). Preserve all files. Use x1-status from a trusted checkout." >&2
    if [[ $owned == yes ]]; then
        printf '%s %s\n' "$step" "$status" >"$folder/FAILED"
    fi
    exit "$status"
}
trap fail_setup ERR
set -C
mkdir -m 700 "$folder"
owned=yes
printf '%s\n' "$id" >"$folder/invocation"
step=worktree
{
    test "$(cd "$base" && pwd -P)" = "$base"
    mkdir -m 700 "$parent"
    git worktree add --detach "$work" "$sha"
} >"$folder/worktree.log" 2>&1
step=checkout
{
    cd "$work"
    test "$(pwd -P)" = "$work"
    test "$(git rev-parse --show-toplevel)" = "$work"
    test "$(git rev-parse HEAD)" = "$sha"
    status=$(git status --porcelain)
    test -z "$status"
} >"$folder/checkout.log" 2>&1
step=signing
{
    if [[ -f $main/Apps/Config/Signing.local.xcconfig ]]; then
        cat "$main/Apps/Config/Signing.local.xcconfig" >Apps/Config/Signing.local.xcconfig
    fi
} >"$folder/signing.log" 2>&1
cli=(swift run lisa-verify)
if [[ -n ${LISA_VERIFY_BIN:-} ]]; then
    echo "Warning: LISA_VERIFY_BIN overrides swift run lisa-verify for tests." >&2
    cli=("$LISA_VERIFY_BIN")
fi
step=run
{
    mkdir -p "$home"
    test "$(cd "$home" && pwd -P)" = "$home"
    printf '%s\n' "$work" >"$folder/worktree"
    printf '%s\n' "$home" >"$folder/harness-home"
    printf '%s\n' "${cli[*]}" >"$folder/cli"
    "${cli[@]}" run --mode device --session X1 --try "$folder" --run-id-file "$folder/run-id" --home "$home"
    read -r run <"$folder/run-id"
    test -n "$run"
} >"$folder/run.log" 2>&1
step=xcodegen
(cd Apps && xcodegen generate --spec project.yml) >"$folder/generate.log" 2>&1
step=record-generation
"${cli[@]}" record-generation "$run" --home "$home" >"$folder/record-generation.log" 2>&1
step=activation
quote() { printf "'%s'" "${1//\'/\'\\\'\'}"; }
printf 'cd %s || return 1\nRUN=%s\nTRY=%s\nexport LISA_VERIFY_HOME=%s\n' \
    "$(quote "$work")" "$(quote "$run")" "$(quote "$folder")" "$(quote "$home")" >"$folder/env.sh.pending"
printf '{"invocation":"%s","step":"ready","run":"%s"}\n' "$id" "$run" >>"$ledger"
activation=$("${cli[@]}" x1-status --try "$folder" --env-path 2>"$folder/activation.log")
test "$activation" = "$folder/env.sh"
printf '%s\n' "$activation"
