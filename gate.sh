#!/bin/sh
# The fast gate (factorium.toml): the guard and hook's tests, measured by
# slimfit (slimfit.toml), the release's dry run and its tests, each document
# in its one home (docfit.toml), and each promise tied to its check
# (truefit.toml).
set -eu
cd "$(dirname "$0")"
slimfit check
packaging/release-test.sh
packaging/release.sh dry
docfit check
truefit check
