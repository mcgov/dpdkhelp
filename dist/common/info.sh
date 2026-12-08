#! /bin/bash
# SPDX-License-Identifier: MIT
# author: mamcgove at microsoft aka @mcgov on github

# print the detected distro. usage: dist/run.sh info

# shellcheck disable=SC1091
source "$(dirname "$(readlink -f "$0")")/../lib.sh"

echo "name:    $DIST_NAME"
echo "id:      $DIST_ID"
echo "version: $DIST_VERSION (major $DIST_MAJOR)"
echo "family:  $DIST_FAMILY"
echo "kernel:  $(uname -r)"
