#! /bin/bash
# SPDX-License-Identifier: MIT
# author: mamcgove at microsoft aka @mcgov on github

# stop the host firewall so test traffic isn't dropped. handles ufw, firewalld and the iptables service.
# usage: dist/run.sh disable-firewall

# shellcheck disable=SC1091
source "$(dirname "$(readlink -f "$0")")/../lib.sh"

if command -v ufw > /dev/null 2>&1; then
    sudo ufw disable > /dev/null || die "could not disable ufw"
    echo "disabled ufw"
fi
if command -v systemctl > /dev/null 2>&1; then
    for service in firewalld iptables ip6tables nftables; do
        if systemctl is-active --quiet "$service"; then
            sudo systemctl stop "$service" || die "could not stop $service"
            echo "stopped $service"
        fi
    done
fi
# rules may be loaded without a service, open the default policies and flush them
if command -v iptables > /dev/null 2>&1; then
    for policy in INPUT FORWARD OUTPUT; do
        sudo iptables -P "$policy" ACCEPT 2> /dev/null
    done
    sudo iptables -F 2> /dev/null
fi
exit 0
