#! /bin/bash
# SPDX-License-Identifier: MIT
# install native packages with retries. usage: dist/run.sh pkg-install <package> [package...]

# shellcheck disable=SC1091
source "$(dirname "$(readlink -f "$0")")/../lib.sh"
require-command tdnf
[[ $# -gt 0 ]] || die "usage: $0 <package> [package...]"

wait_for_cloud_init
pkg_retry 'No matching packages|Error\(1011\)' sudo tdnf -y -q install "$@"
