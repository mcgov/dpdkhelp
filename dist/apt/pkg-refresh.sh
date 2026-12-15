#! /bin/bash
# SPDX-License-Identifier: MIT
# refresh the package metadata. usage: dist/run.sh pkg-refresh
exec "$(dirname "$(readlink -f "$0")")/apt-retry.sh" update -y -q
