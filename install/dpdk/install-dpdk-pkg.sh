#! /bin/bash
# SPDX-License-Identifier: MIT
# author: mamcgove at microsoft aka @mcgov on github

# install the distro's dpdk development package
exec "$(dirname "$(dirname "$(dirname "$(readlink -f "$0")")")")/dist/run.sh" install dpdk-dev
