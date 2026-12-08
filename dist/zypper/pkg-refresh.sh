#! /bin/bash
# SPDX-License-Identifier: MIT
# refresh the package metadata. usage: dist/run.sh pkg-refresh

# shellcheck disable=SC1091
source "$(dirname "$(readlink -f "$0")")/../lib.sh"
require-command zypper

wait_for_cloud_init
export ZYPP_LOCK_TIMEOUT="${DIST_LOCK_TIMEOUT:-600}"
retry 5 sudo -E zypper --non-interactive --gpg-auto-import-keys --quiet refresh
