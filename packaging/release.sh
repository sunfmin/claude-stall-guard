#!/bin/sh
# One version of claude-stall-guard: the formula sunfmin/tap's
# Formula/claude-stall-guard.rb, built from the tag's source archive on GitHub.
# This script is the one place the formula's text is written from; its desc is
# DESC below. factorium.toml's [cut] runs `cut`.
#
#   release.sh dry [<desc>]   write dist/claude-stall-guard.rb (placeholder url
#                             and sha256), publishing nothing; <desc> tries
#                             another desc in place of DESC
#   release.sh cut <vX.Y.Z>   push the tag on HEAD, write the formula from the
#                             tag's archive, and push it to the tap
#
# A desc is refused, naming the rule, when it is empty, over 80 characters
# (Homebrew's cap), starts with the tool's name, says `binary` or `parses a
# command`, or ends with a period. The formula carries `# audience: agent` and
# `# agent-when: <the skill's description>` exactly when the repo holds
# skills/claude-stall-guard/SKILL.md; that description must begin `Use when`.
set -eu
cd "$(dirname "$0")/.."

NAME=claude-stall-guard
DESC="Kills genuine Claude Code hangs fast, keeping evidence of where it was blocked"
REPO=sunfmin/claude-stall-guard
TAP=sunfmin/homebrew-tap
SKILL=skills/$NAME/SKILL.md
DIST=${DIST:-dist}

usage() {
    echo "usage: release.sh dry [<desc>] | cut <vX.Y.Z>" >&2
    exit 2
}

refuse() {
    echo "release: refused: $*" >&2
    exit 1
}

# check_desc <desc>: the desc keeps the standard, or the release is refused.
check_desc() {
    [ -n "$1" ] || refuse "the desc is empty"
    chars=$(printf '%s' "$1" | LC_ALL=en_US.UTF-8 wc -m | tr -d ' ')
    [ "$chars" -le 80 ] || refuse "the desc is $chars characters, over 80: $1"
    lower=$(printf '%s' "$1" | tr '[:upper:]' '[:lower:]')
    case "$lower" in "$NAME"*) refuse "the desc starts with the tool's name: $1" ;; esac
    case "$lower" in *binary*) refuse "the desc says 'binary': $1" ;; esac
    case "$lower" in *"parses a command"*) refuse "the desc says 'parses a command': $1" ;; esac
    case "$1" in *.) refuse "the desc ends with a period: $1" ;; esac
}

# audience: the formula's agent lines, from the skill when the repo holds one.
audience() {
    [ -f "$SKILL" ] || return 0
    when=$(awk 'NR == 1 && $0 == "---" { fm = 1; next }
        fm && $0 == "---" { exit }
        fm && sub(/^description:[[:space:]]*/, "") { gsub(/^"|"$/, ""); print; exit }' "$SKILL")
    case "$when" in "Use when"*) ;; *) refuse "$SKILL's description does not begin 'Use when': $when" ;; esac
    printf '  # audience: agent\n  # agent-when: %s\n' "$when"
}

# formula <desc> <url> <sha256> <file>: the formula, checked by ruby.
formula() {
    check_desc "$1"
    marker=$(audience)
    {
        echo "class ClaudeStallGuard < Formula"
        [ -z "$marker" ] || echo "$marker"
        cat <<FORMULA
  desc "$1"
  homepage "https://github.com/$REPO"
  url "$2"
  sha256 "$3"
  license "MIT"

  def install
    # Keep bin/ and hooks/ side by side: the hook locates the guard (and
    # stall-guard-hook locates the hook) via their own relative paths, so the
    # pair stays version-matched.
    libexec.install "bin", "hooks"
    bin.install_symlink libexec/"bin/stall-guard", libexec/"bin/stall-guard-hook"
  end

  def caveats
    <<~EOS
      To enable the Claude Code hook globally (merges one PreToolUse entry
      into ~/.claude/settings.json; timestamped backup, other settings
      untouched):

        stall-guard-hook enable

      Disable with \`stall-guard-hook disable\`. New Claude Code sessions pick
      the change up; restart sessions that are already running.
    EOS
  end

  test do
    assert_match "hello-brew", shell_output("#{bin}/stall-guard -c 'echo hello-brew'")
  end
end
FORMULA
    } >"$4"
    ruby -c "$4" >/dev/null
}

check_tag() {
    printf '%s' "$1" | grep -Eqx 'v[0-9]+\.[0-9]+\.[0-9]+' || usage
}

# end_cut, on the cut's exit: a tag it pushed is taken away unless the tap got
# the formula, so a failed cut leaves origin as it found it.
end_cut() {
    [ "$pushed" != yes ] || git push --quiet origin ":refs/tags/$tag" || true
    rm -rf "$work"
}

case "${1:-}" in
dry)
    [ $# -le 2 ] || usage
    mkdir -p "$DIST"
    [ $# -eq 2 ] && desc=$2 || desc=$DESC
    formula "$desc" "https://github.com/$REPO/archive/refs/tags/v0.0.0.tar.gz" \
        0000000000000000000000000000000000000000000000000000000000000000 "$DIST/$NAME.rb"
    echo "release: dry ok ($DIST/$NAME.rb)"
    exit 0
    ;;
cut) [ $# -eq 2 ] || usage ;;
*) usage ;;
esac

tag=$2
check_tag "$tag"
check_desc "$DESC"
pushed=
work=$(mktemp -d)
trap end_cut EXIT

head=$(git rev-parse HEAD)
# An annotated tag's peeled line (^{}) comes after it: the last line is the commit.
there=$(git ls-remote origin "refs/tags/$tag" "refs/tags/$tag^{}" | tail -n1 | cut -f1)
if [ -z "$there" ]; then
    git push --quiet origin "$head:refs/tags/$tag"
    pushed=yes
elif [ "$there" != "$head" ]; then
    refuse "origin's $tag is on $there, not HEAD ($head)"
fi

url=https://github.com/$REPO/archive/refs/tags/$tag.tar.gz
curl -fsSL --retry 5 --retry-all-errors --max-time 120 -o "$work/src.tar.gz" "$url" ||
    refuse "$url cannot be downloaded"
sha=$(shasum -a 256 "$work/src.tar.gz" | cut -d' ' -f1)
formula "$DESC" "$url" "$sha" "$work/$NAME.rb"

gh repo clone "$TAP" "$work/tap" -- --quiet --depth 1
# Another tool's release may push meanwhile: each try starts again from main.
for i in 1 2 3 4 5; do
    git -C "$work/tap" fetch --quiet --depth 1 origin main
    git -C "$work/tap" reset --quiet --hard origin/main
    cp "$work/$NAME.rb" "$work/tap/Formula/$NAME.rb"
    readme=$work/tap/.github/workflows/readme.sh
    [ ! -x "$readme" ] || "$readme" write "$work/tap"
    git -C "$work/tap" add -A Formula README.md
    if git -C "$work/tap" diff --cached --quiet; then
        echo "release: the tap's formula is $NAME $tag already"
        pushed=
        exit 0
    fi
    git -C "$work/tap" commit --quiet -m "$NAME ${tag#v}"
    if git -C "$work/tap" push --quiet origin HEAD:main; then
        pushed=
        echo "release: published $NAME $tag to $TAP"
        exit 0
    fi
    sleep $((i * 3))
done
refuse "could not push Formula/$NAME.rb to $TAP"
