#! /bin/bash
# SPDX-License-Identifier: MIT
# install native packages with retries. usage: dist/run.sh pkg-install <package> [package...]

# shellcheck disable=SC1091
source "$(dirname "$(readlink -f "$0")")/../lib.sh"
require-command dnf
[[ $# -gt 0 ]] || die "usage: $0 <package> [package...]"

wait_for_cloud_init
pkg_retry 'No match for argument|Unable to find a match' \
    sudo dnf -y -q --setopt=retries=10 install "$@"
