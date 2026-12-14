#!/bin/sh
# The fast gate (factorium.toml): the guard and hook's tests, the release's
# dry run and its tests, and each document in its one home (docfit.toml).
set -eu
cd "$(dirname "$0")"
tests/run-tests.sh
packaging/release-test.sh
packaging/release.sh dry
docfit check
