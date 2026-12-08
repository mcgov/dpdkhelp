#! /bin/bash
# SPDX-License-Identifier: MIT
# author: mamcgove at microsoft aka @mcgov on github

# install the packages needed to build the kernel. usage: dist/run.sh install-kernel-build-deps

# shellcheck disable=SC1091
source "$(dirname "$(readlink -f "$0")")/../lib.sh"

"$DIST_DIR/run.sh" install-build-deps || exit 1
retry 3 sudo dnf -y -q groupinstall "Development Tools" \
    || die "could not install the 'Development Tools' group on $DIST_NAME"
"$DIST_DIR/run.sh" pkg-install flex bison openssl-devel elfutils-devel dwarves bc rsync perl unzip \
    valgrind python3-devel python3-docutils dos2unix psmisc libmnl-devel libbpf-devel \
    "kernel-devel-$(uname -r)" kernel-headers kernel-modules-extra \
    || die "could not install the kernel build dependencies on $DIST_NAME"
