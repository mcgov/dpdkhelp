#! /bin/bash
# SPDX-License-Identifier: MIT
# author: mamcgove at microsoft aka @mcgov on github

# install the packages needed to build rdma-core and dpdk.
# on apt this is 'apt-get build-dep dpdk rdma-core' (needs deb-src) plus BUILD_DEPS from packages.sh.
# usage: dist/run.sh install-build-deps

# shellcheck disable=SC1091
source "$(dirname "$(readlink -f "$0")")/../lib.sh"
SCRIPT_DIR="$(dirname "$(readlink -f "$0")")"

"$DIST_DIR/run.sh" enable-repos || die "could not enable deb-src repos on $DIST_NAME"
"$SCRIPT_DIR/apt-retry.sh" -y -q build-dep dpdk rdma-core \
    || die "'apt-get build-dep dpdk rdma-core' failed on $DIST_NAME"
# the common verb installs BUILD_DEPS and checks meson/pyelftools
exec bash "$DIST_DIR/common/install-build-deps.sh"
