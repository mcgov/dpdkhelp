#! /bin/bash
# SPDX-License-Identifier: MIT
# author: mamcgove at microsoft aka @mcgov on github

# install the packages needed to build the kernel. usage: dist/run.sh install-kernel-build-deps

# shellcheck disable=SC1091
source "$(dirname "$(readlink -f "$0")")/../lib.sh"

"$DIST_DIR/run.sh" install-build-deps || exit 1
"$DIST_DIR/run.sh" pkg-install flex bison libssl-dev libelf-dev python3-pip dwarves libnuma-dev \
    libpcap-dev libdw-dev elfutils bc rsync || die "could not install the kernel build dependencies on $DIST_NAME"
