#!/bin/sh
# The fast gate (factorium.toml): the guard and hook's tests, measured by
# slimfit (slimfit.toml), the release's dry run and its tests, and each
# document in its one home (docfit.toml).
set -eu
cd "$(dirname "$0")"
slimfit check
packaging/release-test.sh
packaging/release.sh dry
docfit check
