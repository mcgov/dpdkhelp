#! /bin/bash
# SPDX-License-Identifier: MIT
# author: mamcgove at microsoft aka @mcgov on github

# install the packages needed to build rdma-core and dpdk, from dist/<family>/packages.sh:
#   BUILD_DEPS           required, fails if any can't be installed
#   OPTIONAL_BUILD_DEPS  one transaction per entry; space-separated packages are installed together
# usage: dist/run.sh install-build-deps
# runs, in order: enable-repos (if the family has it), pkg-refresh, pkg-install BUILD_DEPS,
# pkg-install OPTIONAL_BUILD_DEPS, ensure-python-tools (meson and pyelftools)

# shellcheck disable=SC1091
source "$(dirname "$(readlink -f "$0")")/../lib.sh"

PACKAGES_FILE="$DIST_DIR/$DIST_FAMILY/packages.sh"
require-file "$PACKAGES_FILE" "the package lists for $DIST_FAMILY"
# shellcheck disable=SC2034
declare -A PACKAGES
BUILD_DEPS=()
OPTIONAL_BUILD_DEPS=()
# shellcheck disable=SC1090
source "$PACKAGES_FILE"
[[ ${#BUILD_DEPS[@]} -gt 0 ]] || die "BUILD_DEPS is empty in $PACKAGES_FILE"

if [[ -f "$DIST_DIR/$DIST_FAMILY/enable-repos.sh" ]]; then
    "$DIST_DIR/run.sh" enable-repos || die "could not enable the package repos for $DIST_NAME"
fi
"$DIST_DIR/run.sh" pkg-refresh || die "could not refresh the package metadata on $DIST_NAME"
"$DIST_DIR/run.sh" pkg-install "${BUILD_DEPS[@]}" \
    || die "could not install the build dependencies on $DIST_NAME: ${BUILD_DEPS[*]}"
for entry in "${OPTIONAL_BUILD_DEPS[@]}"; do
    read -r -a pkgs <<< "$entry"
    PKG_RETRY_ATTEMPTS=1 "$DIST_DIR/run.sh" pkg-install "${pkgs[@]}" > /dev/null 2>&1 \
        || warn "optional build dependency '$entry' could not be installed on $DIST_NAME, continuing"
done
"$DIST_DIR/run.sh" ensure-python-tools || die "could not install meson and pyelftools on $DIST_NAME"
echo "installed the rdma-core and dpdk build dependencies on $DIST_NAME"
