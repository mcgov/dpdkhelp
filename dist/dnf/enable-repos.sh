#! /bin/bash
# SPDX-License-Identifier: MIT
# author: mamcgove at microsoft aka @mcgov on github

# enable the CodeReady Builder repo, it has the -devel packages and build tools.
# the repo id depends on the distro:
#   rhel (azure rhui):  codeready-builder-for-rhel-<N>-<arch>-rhui-rpms
#   almalinux, rocky:   crb
#   oracle linux:       ol<N>_codeready_builder
# usage: dist/run.sh enable-repos

# shellcheck disable=SC1091
source "$(dirname "$(readlink -f "$0")")/../lib.sh"
require-command dnf

wait_for_cloud_init
ALL_REPOS=$(dnf repolist --all -q 2> /dev/null | awk 'NR > 1 { print $1 }')
CRB_REPOS=$(grep -E '^crb$|codeready' <<< "$ALL_REPOS" | grep -vE 'debug|source|srpm')
# images on extended update support channels need the matching eus repo
if dnf repolist --enabled -q 2> /dev/null | grep -q -- '-eus-'; then
    CRB_REPOS=$(grep -- '-eus-' <<< "$CRB_REPOS")
else
    CRB_REPOS=$(grep -v -- '-eus-' <<< "$CRB_REPOS")
fi
[[ -n "$CRB_REPOS" ]] || die "could not find the CodeReady Builder (crb) repo on $DIST_NAME. repos:" $ALL_REPOS

if ! command -v dnf > /dev/null || ! dnf config-manager --help > /dev/null 2>&1; then
    "$DIST_DIR/run.sh" pkg-install dnf-plugins-core || die "could not install dnf-plugins-core for 'dnf config-manager'"
fi
for repo in $CRB_REPOS; do
    sudo dnf config-manager --set-enabled "$repo" || die "could not enable repo $repo on $DIST_NAME"
    echo "enabled repo $repo"
done
