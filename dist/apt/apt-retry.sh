#! /bin/bash
# SPDX-License-Identifier: MIT
# author: mamcgove at microsoft aka @mcgov on github

# run apt-get with retries, for fresh VMs and throttled mirrors.
# - waits for cloud-init to finish, it runs apt on first boot and holds the dpkg lock
# - waits for the dpkg/apt locks instead of failing immediately (unattended-upgrades)
# - retries downloads inside apt, then retries the whole command with a backoff
# usage: apt-retry.sh <apt-get args...>    ex: apt-retry.sh install -y tcpdump
# env: APT_RETRY_ATTEMPTS (default 5), APT_LOCK_TIMEOUT seconds (default 600)

# shellcheck disable=SC1091
source "$(dirname "$(readlink -f "$0")")/../lib.sh"
require-command apt-get

LOCK_TIMEOUT="${APT_LOCK_TIMEOUT:-600}"
[[ $# -gt 0 ]] || die "usage: $0 <apt-get args...>"

DIST_LOCK_TIMEOUT="$LOCK_TIMEOUT" wait_for_cloud_init
retry "${APT_RETRY_ATTEMPTS:-5}" sudo DEBIAN_FRONTEND=noninteractive apt-get \
    -o DPkg::Lock::Timeout="$LOCK_TIMEOUT" -o Acquire::Retries=5 -o Acquire::http::Timeout=60 "$@"
