#! /bin/bash
# SPDX-License-Identifier: MIT
# refresh the package metadata. usage: dist/run.sh pkg-refresh

# shellcheck disable=SC1091
source "$(dirname "$(readlink -f "$0")")/../lib.sh"
require-command tdnf

wait_for_cloud_init
retry 5 sudo tdnf -y -q makecache
