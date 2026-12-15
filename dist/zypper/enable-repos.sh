#! /bin/bash
# SPDX-License-Identifier: MIT
# author: mamcgove at microsoft aka @mcgov on github

# sles 15: activate the modules with the build tools and -devel packages.
#   development tools (needs desktop applications) and packagehub
# sles 16 doesn't have modules, there's nothing to do.
# usage: dist/run.sh enable-repos

# shellcheck disable=SC1091
source "$(dirname "$(readlink -f "$0")")/../lib.sh"

[[ "$DIST_ID" == sles* ]] && [[ "$DIST_MAJOR" == "15" ]] || exit 0
require-command SUSEConnect

# SUSEConnect runs zypper, so wait for anything else holding the zypp lock (registration,
# guest agent extensions, first boot updates) instead of failing on it
function wait_for_zypp_lock() {
    local timeout="${DIST_LOCK_TIMEOUT:-600}" waited=0 pid
    while pid=$(cat /run/zypp.pid 2> /dev/null) && [[ -n "$pid" ]] && kill -0 "$pid" 2> /dev/null; do
        ((waited >= timeout)) && die "zypp is still locked by pid $pid ($(ps -o comm= -p "$pid")) after ${timeout}s"
        ((waited % 60 == 0)) && echo "waiting for the zypp lock held by pid $pid ($(ps -o comm= -p "$pid"))"
        sleep 5
        waited=$((waited + 5))
    done
}

wait_for_cloud_init
ARCH=$(uname -m)
for module in sle-module-desktop-applications sle-module-development-tools PackageHub; do
    product="$module/$DIST_VERSION/$ARCH"
    if sudo SUSEConnect --status-text 2> /dev/null | grep -A 3 -i "$module" | grep -qi 'Registered'; then
        echo "$module is already active"
        continue
    fi
    wait_for_zypp_lock
    retry 5 sudo SUSEConnect -p "$product" \
        || die "could not activate $product on $DIST_NAME, is the vm registered (payg image or SUSEConnect -r)?"
    echo "activated $product"
done
