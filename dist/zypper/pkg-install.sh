#! /bin/bash
# SPDX-License-Identifier: MIT
# install native packages with retries. usage: dist/run.sh pkg-install <package> [package...]

# shellcheck disable=SC1091
source "$(dirname "$(readlink -f "$0")")/../lib.sh"
require-command zypper
[[ $# -gt 0 ]] || die "usage: $0 <package> [package...]"

wait_for_cloud_init
# zypper waits this long for the zypp lock (ex: held by a guest agent extension)
export ZYPP_LOCK_TIMEOUT="${DIST_LOCK_TIMEOUT:-600}"
# a dependency conflict won't resolve by retrying either
pkg_retry "not found in package names|No provider of|not installable providers" \
    sudo -E zypper --non-interactive --quiet install --no-recommends "$@"
