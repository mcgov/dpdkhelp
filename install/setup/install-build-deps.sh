#! /bin/bash
# SPDX-License-Identifier: MIT
# author: mamcgove at microsoft aka @mcgov on github

# install the packages needed to build rdma-core and dpdk on any supported distro, see dist/README.md
exec "$(dirname "$(dirname "$(dirname "$(readlink -f "$0")")")")/dist/run.sh" install-build-deps "$@"
