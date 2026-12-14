#!/bin/sh
# slimfit's test command (slimfit.toml): runs tests/run-tests.sh with every
# Python script it starts (bin/stall-guard, bin/stall-guard-hook,
# hooks/pretooluse.py, by shebang or by `python3 <file>`) under coverage.py,
# through a `python3` first on PATH, then writes into $SLIMFIT_OUT the JUnit
# report (one test per PASS/FAIL line of the suite) and the LCOV of the
# repo's scripts. Other `python3` calls (`-c`, `-`) run as they are.
set -u
root=$(cd "$(dirname "$0")/.." && pwd)
out=${SLIMFIT_OUT:?run by slimfit, which sets SLIMFIT_OUT}
uv venv --quiet "$out/venv" && uv pip install --quiet --python "$out/venv" coverage==7.18.0 || exit 1
py=$out/venv/bin/python

mkdir -p "$out/shim"
cat > "$out/coveragerc" <<EOF
[run]
parallel = true
sigterm = true
relative_files = true
include = $root/bin/*, $root/hooks/*
EOF
cat > "$out/shim/python3" <<EOF
#!/bin/sh
case "\${1-}" in -*|'') exec "$py" "\$@";; esac
[ -f "\$1" ] || exec "$py" "\$@"
exec "$py" -m coverage run --rcfile="$out/coveragerc" "\$@"
EOF
chmod +x "$out/shim/python3"

export COVERAGE_FILE="$out/.coverage" PYTHONDONTWRITEBYTECODE=1
PATH="$out/shim:$PATH" "$root/tests/run-tests.sh" > "$out/suite.log" 2>&1
rc=$?
cat "$out/suite.log"

cd "$root" || exit 1
"$py" -m coverage combine --quiet --rcfile="$out/coveragerc" "$out" >&2
"$py" -m coverage lcov --quiet --rcfile="$out/coveragerc" -o "$out/lcov.info" >&2
"$py" - "$out/suite.log" "$out/junit.xml" <<'JUNIT'
import re, sys
from xml.sax.saxutils import quoteattr, escape

cases = []
for line in open(sys.argv[1], encoding="utf-8", errors="replace"):
    m = re.match(r"(PASS|FAIL)  (.*)", line.rstrip("\n"))
    if not m:
        continue
    ok, rest = m.group(1) == "PASS", m.group(2)
    t = re.search(r" \((\d+)s, exit \d+\)$", rest)
    name = rest[: t.start()] if t else rest.split(" — ")[0].split(": ")[0]
    cases.append((name, ok, float(t.group(1)) if t else 0.0, rest))
fails = sum(not ok for _, ok, _, _ in cases)
with open(sys.argv[2], "w", encoding="utf-8") as f:
    f.write(f'<?xml version="1.0" encoding="UTF-8"?>\n<testsuites>\n'
            f'<testsuite name="run-tests" tests="{len(cases)}" failures="{fails}">\n')
    for name, ok, secs, rest in cases:
        f.write(f'<testcase classname="run-tests" name={quoteattr(name)} time="{secs}">')
        if not ok:
            f.write(f'<failure message={quoteattr(rest)}>{escape(rest)}</failure>')
        f.write("</testcase>\n")
    f.write("</testsuite>\n</testsuites>\n")
JUNIT
exit $rc
