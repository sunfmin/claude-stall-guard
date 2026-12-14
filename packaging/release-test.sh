#!/bin/sh
# Tests packaging/release.sh's dry run: the desc check and the agent marker.
# Each case runs a copy of the script in a tree of its own, so a skill can be
# added without touching the repo.
set -eu
here=$(cd "$(dirname "$0")" && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
fail=0

tree() {
    rm -rf "$work/t"
    mkdir -p "$work/t/packaging"
    cp "$here/release.sh" "$work/t/packaging/"
}

# refuses <desc> <what the refusal names>
refuses() {
    tree
    if out=$("$work/t/packaging/release.sh" dry "$1" 2>&1); then
        echo "FAIL: dry passed the desc '$1'"
        fail=1
    elif ! printf '%s' "$out" | grep -qF "$2"; then
        echo "FAIL: dry refused '$1' without naming '$2': $out"
        fail=1
    else
        echo "ok: refuses '$1'"
    fi
}

refuses "" "empty"
refuses "Keeps an agent's tool sharp and keeps on going and going and going and going on and on and on" "over 80"
refuses "claude-stall-guard kills hangs" "tool's name"
refuses "The x binary: parses a command" "binary"
refuses "Parses a command and runs it" "parses a command"
refuses "Kills hangs fast." "period"

tree
formula=$work/t/dist/claude-stall-guard.rb
"$work/t/packaging/release.sh" dry >/dev/null
want="  desc \"$(sed -n 's/^DESC="\(.*\)"$/\1/p' "$here/release.sh")\""
if grep -qxF "$want" "$formula" && [ "$(grep -c '# audience: agent' "$formula")" = 0 ]; then
    echo "ok: the default desc passes, without the agent marker"
else
    echo "FAIL: the dry run's formula is not the default desc without a marker:"
    cat "$formula"
    fail=1
fi

mkdir -p "$work/t/skills/claude-stall-guard"
printf -- '---\nname: x\ndescription: "Use when a command hangs"\n---\n' >"$work/t/skills/claude-stall-guard/SKILL.md"
"$work/t/packaging/release.sh" dry >/dev/null
if grep -qxF '  # audience: agent' "$formula" && grep -qxF '  # agent-when: Use when a command hangs' "$formula"; then
    echo "ok: a skill gives the agent marker"
else
    echo "FAIL: a skill gave no agent marker:"
    cat "$formula"
    fail=1
fi

printf -- '---\nname: x\ndescription: Hangs\n---\n' >"$work/t/skills/claude-stall-guard/SKILL.md"
if "$work/t/packaging/release.sh" dry >/dev/null 2>&1; then
    echo "FAIL: dry passed a skill description not beginning 'Use when'"
    fail=1
else
    echo "ok: refuses a skill description not beginning 'Use when'"
fi
exit $fail
